# core-transport-mock.R: a client that answers offline, for tests and examples.

#' A deterministic offline client for tests, demos and dry runs
#'
#' `handler` receives `(messages, params)` and returns either a string or a
#' `gr_result`. Every call is recorded in `$calls()`, so a test can assert on
#' the exact prompts a strategy produced and show that two reading strategies
#' differ.
#'
#' The mock registers two model ids
#' (`"mock-model"`, `"mock-embed"`) in the session's model registry the first
#' time it is called, so they appear in [hr_models()] afterwards. Its default
#' handler returns plain text, so readers that need JSON-schema output
#' (`rerank`, `iterative`) take their documented degraded path unless your
#' handler returns valid JSON for those prompts. [hr_embed()] uses its
#' `embed_handler` unless `hr_options(embedder =)` names a registered embedder
#' (see the `embedder` argument of [hr_embed()]), reporting
#' `embedding_source = "api"`, so an offline run gets semantic-shaped vectors
#' rather than the lexical fallback. [hr_embed()] still catches a mock embed
#' handler that fails or returns the wrong number of rows, and falls back as it
#' does for any other.
#'
#' `mode` makes the mock misbehave the way a provider can, so you can test how
#' your code copes offline. It changes chat replies only; embeddings are left
#' as they are.
#' \describe{
#'   \item{`"bad_json"`}{Every reply is a JSON object cut off part way, so a
#'     request with a JSON schema gets a reply that does not parse.}
#'   \item{`"refuse"`}{Every reply is empty, which [hr_call()] reports as a
#'     failed result with `finish_reason = "empty"`. A refusal from a
#'     provider has `finish_reason = "refusal"`.}
#'   \item{`"at_cap"`}{Every reply is the handler's, marked as cut off at the
#'     output cap (`finish_reason = "length"`) and billed at the full cap. A
#'     failed [gr_result] from the handler comes back as it is.}
#'   \item{`"overflow"`}{The first request fails with status 400 and the body
#'     OpenAI sends for a prompt longer than the model's context window, which
#'     [hr_call()] reports with class `hr_context_overflow`. Every request
#'     after it gets the handler's reply, so a retry with a smaller prompt
#'     (see `on_overflow` in [hr_options()]) succeeds. `$reset()` makes the
#'     next request fail again.}
#'   \item{A vector of HTTP status codes}{Call `i` gets the `i`-th status, and
#'     every call after the last gets the last one. A status from 200 to 299
#'     gives the handler's reply; any other gives a failed result with that
#'     status, marked retryable for the statuses the HTTP transport retries
#'     (408, 409, 425, 429, 500, 502, 503, 504 and 529). The mock does
#'     not retry, so each status is one call. `$reset()` starts the sequence
#'     again.}
#' }
#'
#' @param handler A fixed reply string, or a function of `(messages, params)` returning a string or a
#'   [gr_result].
#' @param embed_handler Function of `(texts, params)` returning a numeric matrix
#'   with one row per input.
#' @param mode `NULL` (the default) for replies as the handler gives them, or
#'   one of `"bad_json"`, `"refuse"`, `"at_cap"` and `"overflow"`, or a
#'   vector of HTTP status codes such as `c(429, 500, 200)`. See Details.
#' @return An object of class `gr_client`. `$calls()` returns a list with one
#'   element per chat request, each with `messages`, `params`, `result` and
#'   `label`. `$embeds()` returns one per embedding request, each with `texts`
#'   and `model`. `$reset()` clears both, and starts a `mode` sequence again.
#' @seealso [hr_client()], [hr_call()], [gr_result], [gr_example()] for a
#'   document to run against, [hr_script_client()] for a script of replies
#'   checked request by request,
#'   `vignette("core")`, section "A stand-in: `hr_mock_client()`"
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "mock answer")
#' hr_call(cl, list(list(role = "user", content = "hi")))$text
#'
#' # `$calls()` is how you prove two reading strategies differ: it records the
#' # exact prompts each one sent.
#' cl$reset()
#' ch <- gr_segment(gr_example(), list(method = "paragraph", max_tokens = 150))
#' invisible(gr_read(ch, "What was revenue?", cl, "skim"))
#' table(vapply(cl$calls(), function(x) x$label, character(1)))
#'
#' # A provider that is rate limited, then fails, then answers.
#' flaky <- hr_mock_client(mode = c(429, 500, 200))
#' vapply(1:3, function(i) hr_call(flaky, "hi")$ok, logical(1))
hr_mock_client <- function(handler = NULL, embed_handler = NULL, mode = NULL) {
  mode <- mock_mode(mode)
  if (is.character(handler) && length(handler) == 1L && !is.na(handler)) {
    reply <- handler
    handler <- function(messages, params) reply
  }
  if (!is.null(handler) && !is.function(handler)) {
    gr_abort("Give a reply string or a function of (messages, params).", class = "gr_bad_setting")
  }
  if (!is.null(embed_handler) && !is.function(embed_handler)) {
    gr_abort("Give embed_handler a function of (texts, params).", class = "gr_bad_setting")
  }
  # Registered so the mock does not trip the unknown-model warning on every call.
  if (is.null(hr_state$models[["mock-model"]])) {
    hr_register_model("mock-model", context_window = 128000L, max_output = 16384L,
                      input_usd = 0, output_usd = 0)
    hr_register_model("mock-embed", context_window = 8191L, max_output = 0L,
                      input_usd = 0, output_usd = 0, kind = "embedding", dimensions = 64L)
  }
  log <- new.env(parent = emptyenv())
  log$calls <- list()
  log$embeds <- list()
  handler <- handler %||% function(messages, params) "mock answer"
  if (!is.null(mode)) {
    log$mode_calls <- 0L
    handler <- mock_mode_handler(handler, mode, log)
  }
  embed_handler <- embed_handler %||% function(texts, params) {
    # Deterministic, content-derived pseudo-embeddings. Unlike the old
    # `set.seed(nchar(text)); runif(768)`, these depend on the *characters*, so
    # two different texts of equal length do not collide, and no global RNG is
    # touched.
    t(vapply(texts, function(tx) {
      b <- utf8ToInt(enc2utf8(as_chr1(tx, " ")))
      v <- numeric(64)
      for (i in seq_along(b)) v[(b[i] %% 64L) + 1L] <- v[(b[i] %% 64L) + 1L] + 1
      n <- sqrt(sum(v^2)); if (n == 0) v else v / n
    }, numeric(64), USE.NAMES = FALSE))
  }
  client <- structure(list(
    model = "mock-model", api = "mock", base_url = "mock://", embedding_model = "mock-embed",
    max_retries = 0L, retry_pause_base = 0, timeout = 1, extra_body = list(),
    # See hr_backend_client() for why a closure-backed client carries an id.
    .client_id = gr_new_id("mock"),
    handler = handler, embed_handler = embed_handler, .log = log,
    calls  = function() log$calls,
    embeds = function() log$embeds,
    reset  = function() {
      log$calls <- list()
      log$embeds <- list()
      if (!is.null(log$mode_calls)) log$mode_calls <- 0L
      invisible(NULL)
    }
  ), class = c("gr_mock_client", "gr_client"))
  # Only a client given a mode carries one, so a default mock has the fields
  # it always had.
  if (!is.null(mode)) client$mode <- mode
  client
}

#' Check a mock's `mode`: NULL, one of the named modes, or HTTP status codes
#' as whole numbers from 100 to 599.
#' @noRd
mock_mode <- function(mode) {
  if (is.null(mode)) return(NULL)
  named <- c("bad_json", "refuse", "at_cap", "overflow")
  if (is.character(mode) && length(mode) == 1L && !is.na(mode) && mode %in% named) return(mode)
  if (is.numeric(mode) && length(mode) && !anyNA(mode) && all(mode == round(mode)) &&
      all(mode >= 100 & mode <= 599)) {
    return(as.integer(mode))
  }
  gr_abort(sprintf(paste0("`mode` must be NULL, one of %s, or a vector of HTTP status codes ",
                          "from 100 to 599, such as c(429, 500, 200)."),
                   paste0("\"", named, "\"", collapse = ", ")),
           class = "gr_bad_setting")
}

#' The error body OpenAI returns for a prompt longer than the model's window,
#' which the mock's "overflow" mode sends.
#' @noRd
.gr_mock_overflow_body <- paste0(
  "{\"error\": {\"message\": \"This model's maximum context length is 128000 tokens. ",
  "However, your messages resulted in 130000 tokens. Please reduce the length of the ",
  "messages.\", \"type\": \"invalid_request_error\", \"param\": \"messages\", ",
  "\"code\": \"context_length_exceeded\"}}")

#' The handler a mock with a mode calls: `handler` wrapped so that its reply
#' is broken the way `mode` says. `log$mode_calls` counts the calls, for a
#' status sequence.
#' @noRd
mock_mode_handler <- function(handler, mode, log) {
  force(handler)
  force(mode)
  function(messages, params) {
    log$mode_calls <- log$mode_calls + 1L
    if (is.numeric(mode)) {
      status <- mode[min(log$mode_calls, length(mode))]
      if (status < 200L || status > 299L) {
        return(gr_result(FALSE, error = sprintf("HTTP %d from the mock client", status),
                         status = status, retryable = status %in% .retryable_status))
      }
      return(handler(messages, params))
    }
    switch(mode,
      bad_json = "{\"answer\": \"Revenue was 45.2 million",
      refuse = "",
      overflow = if (log$mode_calls == 1L) {
        gr_result(FALSE, status = 400L, retryable = FALSE, error = sprintf(
          "HTTP 400 from the mock client: %s", .gr_mock_overflow_body))
      } else handler(messages, params),
      at_cap = {
        out <- handler(messages, params)
        # A failed reply stays failed: only a reply can be cut off at the cap.
        if (inherits(out, "gr_result") && !isTRUE(out$ok)) return(out)
        if (!inherits(out, "gr_result")) out <- gr_result(TRUE, text = as_chr1(out, ""))
        cap <- as_int1(params$max_output, NA_integer_)
        output <- if (!is.na(cap)) cap else
          sum(hr_count_tokens(reply_counted_text(out$text, out[["tool_calls", exact = TRUE]])))
        # Changed in place, so its tool calls and thinking come along.
        out$finish_reason <- "length"
        out$usage <- usage_record(as_int1(params$prompt_tokens, 0L), output, local_provenance())
        out
      })
  }
}
