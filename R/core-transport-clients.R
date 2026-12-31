# core-transport-clients.R: the HTTP client and the API key it uses.

#' Resolve the API key
#'
#' Finds the key for the OpenAI-style APIs (`api = "responses"` or `"chat"` in
#' [hr_client()]): `key`, then the `harnessr.api_key` option, then the
#' environment variable `OPENAI_API_KEY`. Never prints or logs the key. A client
#' with `api = "messages"` (Claude) reads `ANTHROPIC_API_KEY` in place of
#' `OPENAI_API_KEY`. `hr_api_key()` does not read that variable, so it can
#' report no key when a Claude client would find one.
#'
#' Spaces and line endings around the key are dropped, so a key read from a
#' file with `readLines()` or `readChar()` works as written. A key with a
#' control character inside it (a line break in the middle, say) is refused
#' with a `gr_auth_error`: sent as it is, it would end the `Authorization`
#' header and start another one, and every request would fail as a transport
#' error that never mentions the key.
#'
#' @param key Optional explicit key.
#' @return The key string. Raises a `gr_auth_error` if none is found, or if the
#'   key contains a control character.
#'
#' @section No key set:
#' A run that would have to send a request without a key stops with a
#' `gr_auth_error` that says how to set one. [answer_document()],
#' [gr_read_many()] and [gr_compare()] check before reading the document, so a
#' missing key does not first cost an OCR pass; everything else stops at the
#' first request. A client that sends its credential in `headers`, a mock, a
#' backend or replay client, and a client with a response cache attached are not
#' affected.
#' @seealso [hr_client()],
#'   `vignette("core")`, section "API keys and options"
#' @export
#' @examples
#' # Resolution order: explicit argument, then the option, then the env var.
#' previous <- Sys.getenv("OPENAI_API_KEY", unset = NA)
#' Sys.setenv(OPENAI_API_KEY = "sk-example")
#' hr_api_key()
#' hr_api_key("sk-explicit-wins")
#'
#' # With no key set it says so. A run stops the same way, before its first
#' # request; see the section above.
#' Sys.unsetenv("OPENAI_API_KEY")
#' tryCatch(hr_api_key(), gr_auth_error = function(e) conditionMessage(e))
#'
#' # Restore. Sys.setenv(x = NA) would leave the variable set to "NA", not unset.
#' if (!is.na(previous)) Sys.setenv(OPENAI_API_KEY = previous)
hr_api_key <- function(key = NULL) {
  k <- api_key_value(key)
  if (!nzchar(k)) {
    gr_abort(paste0("No API key. Set OPENAI_API_KEY, or options(harnessr.api_key = '...'), ",
                    "or pass `api_key` to hr_client()."), class = "gr_auth_error")
  }
  k
}

#' The key hr_api_key() resolves, or "" when there is none.
#'
#' Separate from hr_api_key() so request_headers() can tell "no key" (fine when
#' the client sends its own headers) from "a key that cannot be sent", which is
#' raised from here and must reach the caller. It used to be pasted into the
#' Authorization header unchecked, although normalise_headers() refuses a
#' control character in any other header value: a key with "\r\n" inside
#' injected a header of its own, and the trailing newline readChar() leaves on
#' a key file corrupted the request, which then failed as a retried transport
#' error ("Server returned nothing") that never mentioned the key.
#' @noRd
api_key_value <- function(key = NULL) {
  # A blank key that was given is no key, and never another account's: with
  # `api_key = Sys.getenv("GATEWAY_KEY")` unset, the variable's key went to
  # the gateway.
  k <- trimws(as_chr1(key %||% getOption("harnessr.api_key", "")))
  if (is.null(key) && !nzchar(k)) k <- trimws(as_chr1(Sys.getenv("OPENAI_API_KEY")))
  if (grepl("[[:cntrl:]]", k)) {
    # Never the value: an error message is the one place a credential is
    # guaranteed to be printed.
    gr_abort(paste0("The API key contains a control character. A line break inside a key is ",
                    "usually a stray line ending from the file or environment variable it was ",
                    "read from; check OPENAI_API_KEY, options(harnessr.api_key =) and the ",
                    "`api_key` passed to hr_client()."),
             class = c("gr_bad_key", "gr_auth_error"))
  }
  k
}

#' Stop a run that has no credential to send.
#'
#' A missing key is not a failed request: every request would fail the same way.
#' Recording it as one per call turned a first run without a key into an answer
#' of "NOT_IN_DOCUMENT" marked partial, which reads as "the document does not
#' say", with the reason only inside the trace.
#' @noRd
no_credentials_error <- function(client) {
  messages <- identical(client$api, "messages")
  var <- if (messages) "ANTHROPIC_API_KEY" else "OPENAI_API_KEY"
  gr_abort(paste0(
    "No API key found, so no request can be sent. harnessr reads the key from the ",
    var, " environment variable", if (messages) " for a client with api = \"messages\"",
    ": add the line ", var, "=<your key> to your ",
    ".Renviron file (file.edit(\"~/.Renviron\") opens it), restart R, and check with ",
    if (messages) "print() of the client" else "hr_api_key()",
    ". An empty `api_key` given to hr_client(), as Sys.getenv() returns for a ",
    "variable that is not set, is not replaced by it. To practise without a key, pass ",
    "`client = hr_mock_client(...)`. A ",
    "gateway that authenticates another way needs `headers` in hr_client()."),
    class = "gr_auth_error")
}

#' Stop before any work when a run could not send a single request.
#'
#' Only for a client that sends HTTP requests itself: mock, backend and replay
#' clients authenticate some other way or not at all. A client with a response
#' cache attached is let through, because the requests it makes may all be
#' answered from the cache; the first one that is not stops the run there, in
#' http_call(). Called by the entry points before ingestion, so a missing key
#' does not first cost an OCR pass over a long scan.
#' @noRd
stop_if_no_credentials <- function(client) {
  if (!inherits(client, "gr_client") ||
      inherits(client, c("gr_mock_client", "gr_backend_client", "gr_replay_client")) ||
      inherits(client[[".cache", exact = TRUE]], "gr_cache")) {
    return(invisible(TRUE))
  }
  if (is.null(request_headers(client))) no_credentials_error(client)
  invisible(TRUE)
}

#' Construct a model client
#'
#' Each client is a value you pass to [hr_call()], so a Shiny app can serve two
#' users with two keys in one R process. `Sys.setenv(OPENAI_API_KEY = ...)`
#' sets the key for the whole process, so one user's requests would be billed
#' to the other user's key.
#'
#' @param model Default chat model id. Left out, it is the `model` option, which
#'   starts as an OpenAI model: with `api = "messages"` name a Claude model here
#'   or in each call. A request for a model of the other provider is refused
#'   before it is sent.
#' @param api `"responses"` (default), `"chat"`, or `"messages"` for
#'   Anthropic's Messages API (see the section below).
#' @param api_key Optional key; resolved lazily at call time if omitted. An
#'   empty string is no key and is not replaced by the option or the
#'   environment variable: the run stops with a `gr_auth_error`, unless
#'   `headers` carries the credential.
#' @param base_url API base, for proxies and compatible endpoints.
#' @param embedding_model Default embedding model id.
#' @param max_retries,retry_pause_base How many times to try a transient failure
#'   again (0 to 10), and the base of the pause between tries in seconds (0 to
#'   60). The longest pause doubles with each try, up to 60 seconds, and each
#'   pause is a random time between half of it and all of it. A wait the server
#'   asks for replaces the pause. `NULL` takes [hr_options()]: 4 and 2 unless you
#'   changed them. A value outside the range is moved to its nearest end without
#'   a warning.
#' @param timeout Seconds one request may take, 1 to 3600. `NULL` takes
#'   `hr_options("request_timeout")`, 120 unless you changed it. A value outside
#'   the range is moved to its nearest end without a warning.
#' @param extra_body Named list merged into every request body: an object is
#'   merged field by field, the entries of an array (such as `tools`) are
#'   added after those the request already has, and any other value replaces
#'   the one there. An array is a list without names, a vector of any length
#'   but one, a vector in `I()`, or the rows of a matrix or a data frame, so
#'   `stop = c("X", "Y")` is added to and `stop = "X"` replaces. A field given
#'   twice is refused. A reasoning effort set here
#'   (`list(reasoning = list(effort = "low"))`) is the client's default; the
#'   `effort` setting of [gr_read_spec()] replaces it for the calls it covers.
#'   Extra fields cannot replace or remove the selected
#'   model. Use the client's `model` argument or pass `model` to [hr_call()].
#'   If you override the output limit, the final request must contain one
#'   positive whole number in the field for that API. Chat accepts either
#'   `max_tokens` or `max_completion_tokens`. Responses uses `max_output_tokens`
#'   and Messages uses `max_tokens`. The governor checks the final limit.
#' @param headers Named character vector of extra HTTP headers, for endpoints
#'   that do not authenticate with a bearer token. Defaults to the `api_headers`
#'   option. `NA` as a value suppresses a header, which is how you drop the
#'   automatic `Authorization`.
#' @param prompt_cache For `api = "messages"`: how long the provider keeps
#'   the prompt cache, `"5m"` (default), `"1h"`, or `"none"` to mark nothing.
#'   Ignored by the other APIs, whose providers cache without being asked.
#' @param cache_marks For `api = "messages"`: `"both"` (default) asks the
#'   cache to hold the tools and system prompt and the conversation so far;
#'   `"prefix"` the tools and system prompt alone, for requests whose
#'   conversation does not come back.
#' @section Anthropic's Messages API:
#' `api = "messages"` sends requests to Anthropic's own API
#' (`https://api.anthropic.com/v1/messages` unless `base_url` says
#' otherwise), with the key in `x-api-key` (from `api_key`, the
#' `harnessr.api_key` option or `ANTHROPIC_API_KEY`) and the API version in
#' `anthropic-version`. Use it for Claude, rather than Anthropic's
#' OpenAI-compatible endpoint, because only this API caches prompts: each
#' request marks the end of its system prompt and tools and the end of its
#' conversation, so a request that repeats an earlier one's beginning pays
#' a tenth of the input price or less for it. In a coding agent, where every
#' step resends the whole conversation, that is most of the cost. The
#' tokens read from and written to the cache are reported in each step's
#' usage and priced with `cached_input_usd` and `cache_write_usd`
#' ([hr_register_model()]). Without a `cache_write_usd` the tokens written are
#' priced at 1.25 times the input price, the five-minute rate, and the first
#' request that writes some warns (class `hr_cache_write_price`). Register
#' the rate of a one-hour cache, which is higher. An account whose key is not tied to a
#' workspace also needs `headers = c("anthropic-workspace-id" = ...)`.
#' The API version used refuses `temperature`, so none is sent.
#' @section Endpoints behind a company gateway:
#' `base_url` alone is enough when the gateway uses the OpenAI request shape and
#' takes `Authorization: Bearer`. Most corporate gateways need more, and
#' `headers` supplies it: Azure OpenAI authenticates with `api-key`, API
#' Management adds a subscription key, and many gateways require a cost-centre
#' or correlation id.
#'
#' Two rules apply. A header you name replaces the automatic
#' `Authorization` rather than joining it, matched without regard to case; and
#' naming any header at all makes the API key optional, because harnessr cannot
#' tell which of your headers is the credential. A gateway with its own scheme
#' therefore needs no `OPENAI_API_KEY`:
#'
#' ```r
#' hr_client(
#'   base_url = "https://gateway.example.com/openai/v1", api = "chat",
#'   headers  = c("api-key" = Sys.getenv("GATEWAY_KEY"), Authorization = NA))
#' ```
#'
#' Headers carry credentials and routing metadata, so harnessr leaves them out
#' of the [hr_cache()] key, as it leaves out `api_key`.
#' A rotating bearer or a per-request correlation id would otherwise make
#' every cache lookup miss. If a header changes *which* model answers, give that
#' client its own `base_url` or `model` so the cache can tell them apart.
#'
#' A redirect to another host is not followed, since the request would take
#' its key header and its text there: the call fails and names the address. A
#' 307 or 308 within the same scheme, host and port is followed, and so is
#' one from `http` to `https` on the same host.
#' @details
#' **One provider's key never goes to another.** With no `base_url`, a Claude
#' model needs `api = "messages"`, and an OpenAI model one of the other two.
#' A client whose `model` and `api` disagree is refused with class
#' `hr_provider_mismatch`. A client with its own `base_url` (a gateway), or a
#' session whose `api_base` option names one, is not checked.
#' @return An object of class `gr_client`: a list of the settings above.
#'   Constructing one makes no request and does not require a key. harnessr
#'   looks the key up when it sends a request: `api_key`, then the
#'   `harnessr.api_key` option, then `OPENAI_API_KEY`, or `ANTHROPIC_API_KEY`
#'   for `api = "messages"`.
#' @seealso [hr_call()] to use it, [hr_mock_client()] to work offline,
#'   [hr_cache_client()] to make repeat calls free, [hr_replay_client()] to
#'   re-run a recorded run, [hr_api_key()] to look up an OpenAI-style key,
#'   [hr_options()] for the defaults, [gr_result] for what a call returns,
#'   `vignette("core")`, section "An HTTP provider: `hr_client()`"
#' @export
#' @examples
#' # Two clients with two keys in one R process, as a Shiny app serving two
#' # users needs.
#' a <- hr_client(model = "gpt-4o",  api_key = "sk-user-a")
#' b <- hr_client(model = "gpt-4.1", api_key = "sk-user-b", timeout = 30)
#' vapply(list(a = a, b = b), function(cl) cl$model, character(1))
#'
#' # The model's context window and output cap.
#' unlist(hr_model_info(a$model)[c("context_window", "max_output")])
#'
#' # A mock client needs no key.
#' hr_call(hr_mock_client(function(m, p) "hi there"), "hello")$text
#'
#' \dontrun{
#' # Not run: it calls a paid API and needs a key.
#' cl <- hr_client(model = "gpt-5.6-terra")
#' hr_call(cl, list(list(role = "user", content = "Say hi.")), max_output = 20)
#' }
hr_client <- function(model = NULL, api = NULL, api_key = NULL, base_url = NULL,
                      embedding_model = NULL, max_retries = NULL,
                      retry_pause_base = NULL, timeout = NULL, extra_body = list(),
                      headers = NULL, prompt_cache = c("5m", "1h", "none"),
                      cache_marks = c("both", "prefix")) {
  plain_args(skip = "extra_body")
  extra_body <- body_values(extra_body)
  api <- match.arg(as_chr1(api %||% hr_options("api")), c("responses", "chat", "messages"))
  prompt_cache <- match.arg(prompt_cache)
  cache_marks <- match.arg(cache_marks)
  check_client_provider(model, api, base_url)
  refuse_repeats(extra_body, "in `extra_body`", deep = TRUE)
  out <- structure(list(
    model            = as_chr1(model %||% hr_options("model")),
    api              = api,
    api_key          = api_key,          # may be NULL -> resolved at call time
    base_url         = sub("/+$", "", as_chr1(base_url %||% (if (identical(api, "messages"))
                         .hr_anthropic_base else hr_options("api_base")))),
    prompt_cache     = prompt_cache,
    embedding_model  = as_chr1(embedding_model %||% hr_options("embedding_model")),
    max_retries      = as.integer(clamp(max_retries %||% hr_options("max_retries"), 0, 10)),
    retry_pause_base = clamp(retry_pause_base %||% hr_options("retry_pause_base"), 0, 60),
    timeout          = clamp(timeout %||% hr_options("request_timeout"), 1, 3600),
    extra_body       = extra_body,
    # Normalised here rather than at call time so a malformed header set is a
    # construction error, next to the typo, instead of a transport error four
    # function calls away from it.
    headers          = if (is.null(headers)) {
      # Named for what the user would have to edit: a malformed set inherited
      # from the option is not a problem with the `headers` argument, and being
      # told it is sends them to the wrong line.
      normalise_headers(hr_options("api_headers"), arg = "api_headers option")
    } else normalise_headers(headers)
  ), class = "gr_client")
  # Kept only when it is not the default, so other clients are as they were.
  if (!identical(cache_marks, "both")) out$cache_marks <- cache_marks
  out
}

#' The hash of a client's `extra_body` as a list of one, or NULL without one.
#' Its fields go into every request and change the reply, so they are part of
#' what tells two clients apart. They may hold something private.
#' @noRd
client_extra_hash <- function(client) {
  extra <- client[["extra_body", exact = TRUE]]
  if (length(extra)) list(extra_body = hr_hash(extra))
}

#' Refuse a client whose key would go to another provider than its model's:
#' a Claude model on the OpenAI root, or an OpenAI model on Anthropic's.
#'
#' Only the two built-in roots are judged. A `base_url`, or an `api_base`
#' option pointed elsewhere, is a gateway, which may serve any model. A
#' Messages client given no model keeps the session's default model without
#' complaint, since its calls may name their own. When one does not, the request
#' is refused before it is sent (check_request_provider()).
#' @noRd
check_client_provider <- function(model, api, base_url) {
  if (!is.null(base_url)) return(invisible(NULL))
  messages <- identical(api, "messages")
  if (messages && is.null(model)) return(invisible(NULL))
  if (!messages && !identical(sub("/+$", "", as_chr1(hr_options("api_base"), "")),
                              .hr_openai_base)) {
    return(invisible(NULL))
  }
  refuse_provider(as_chr1(model %||% hr_options("model"), ""), messages)
}

#' check_client_provider() for the model of one request, at the address it is
#' about to go to: a call may name another model than its client's, or none.
#' @noRd
check_request_provider <- function(client, model) {
  messages <- identical(client$api, "messages")
  if (!identical(client$base_url, if (messages) .hr_anthropic_base else .hr_openai_base)) {
    return(invisible(NULL))
  }
  refuse_provider(as_chr1(model, ""), messages)
}

#' @noRd
refuse_provider <- function(id, messages) {
  family <- model_family(id)
  if (identical(family, "anthropic") && !messages) {
    gr_abort(sprintf(paste0("Model '%s' is Anthropic's, and this client would send its requests, ",
                            "with the key, to OpenAI. Add api = \"messages\", or give the ",
                            "`base_url` of the gateway that serves it."), id),
             class = c("hr_provider_mismatch", "gr_bad_setting"))
  }
  if (identical(family, "openai") && messages) {
    gr_abort(sprintf(paste0("Model '%s' is OpenAI's, and this client would send its requests, ",
                            "with the key, to Anthropic. Name a Claude model with `model`, use api = ",
                            "\"responses\" or \"chat\", or give the `base_url` of the gateway that serves it."), id),
             class = c("hr_provider_mismatch", "gr_bad_setting"))
  }
  invisible(NULL)
}

# OpenAI's API root, the default of the `api_base` option.
.hr_openai_base <- "https://api.openai.com/v1"

# Without a method, a client printed at the console as a plain list, so
# `cl` echoed `api_key` in full, and would now echo every header value
# too. Both are credentials. Names are shown because they are what you need to
# see to debug a gateway; values never are, nor a user name and password in
# the address.
#' @export
print.gr_client <- function(x, ...) {
  cat(sprintf("<gr_client> model=%s api=%s base_url=%s\n",
              as_chr1(x$model, "?"), as_chr1(x$api, "?"), report_url(as_chr1(x$base_url, "?"))))
  key <- if (identical(x$api, "messages")) {
    tryCatch({ k <- messages_key_value(x$api_key); if (nzchar(k)) k },
             gr_bad_key = function(e) NA, error = function(e) NULL)
  } else tryCatch(hr_api_key(x$api_key), gr_bad_key = function(e) NA,
                  error = function(e) NULL)
  hdr <- normalise_headers(x$headers)
  cat(sprintf("  auth: %s%s\n",
              if (is.null(key)) "no key resolved"
              else if (identical(key, NA)) "key refused (it contains a control character)"
              else if (identical(x$api, "messages")) "x-api-key (hidden)"
              else "bearer key (hidden)",
              if (length(hdr)) {
                sprintf(", %d extra header(s), values hidden: %s",
                        length(hdr), paste(names(hdr), collapse = ", "))
              } else ""))
  cat(sprintf("  embeddings=%s timeout=%gs retries=%d cache=%s\n",
              as_chr1(x$embedding_model, "?"), x$timeout, x$max_retries,
              if (inherits(x$.cache, "gr_cache")) "attached" else "none"))
  invisible(x)
}
