# core-transport-call.R: the single place that talks to a model API.
#
# WHY THIS FILE EXISTS
# `process_api_call()` had five separate defects that leaked into every caller:
#
#   1. It returned a bare `NULL` on transport failure and `character(0)` when
#      the API returned `content: null`. Callers wrote `if (!nzchar(x))`, which
#      is `NA` for `character(0)`: an "argument is not interpretable as
#      logical" crash *after* the money was spent. Other callers ran `sapply()`
#      over responses; one NULL turned the result into a list, `nzchar()` then
#      deparsed it, and the literal string "NULL" was spliced into the next
#      prompt as if it were document content.
#   2. It warned on HTTP 400 and then called `httr::stop_for_status()` anyway,
#      so the documented "returns NULL on failure" contract was false and a
#      single bad chunk aborted a whole multi-mode run.
#   3. It shipped `max_tokens` equal to the model's full output limit with no
#      regard for prompt length, guaranteeing 400s on long prompts.
#   4. It carried a branch (`if (!inherits(response, "response")) status <- 200`)
#      that existed only so the test fakes would work. Test convenience had
#      shaped production code.
#   5. `gsub("\n+", " ", result)` flattened every answer, destroying lists,
#      tables and code blocks unconditionally.
#
# The replacement returns a typed `gr_result` that is *always* safe to index,
# distinguishes retryable from terminal failures, preserves formatting, and
# never itself calls `stop()` for an API-side error. The caller decides.

#' The result of one model call
#' @noRd
gr_result <- function(ok, text = "", error = NULL, status = NA_integer_,
                      usage = list(input = 0L, output = 0L), model = NA_character_,
                      finish_reason = NA_character_, retryable = FALSE, raw = NULL,
                      cached = FALSE, served_model = NA_character_,
                      response_id = NA_character_, fingerprint = NA_character_,
                      attempts = NA_integer_, tool_calls = NULL, thinking = NULL) {
  res <- structure(list(
    ok = isTRUE(ok),
    # ALWAYS character(1); never NULL/character(0). And always LABELLED: bytes
    # arrive correct but unmarked from plenty of sources, and an unmarked string
    # is at the mercy of the session locale the moment anything serialises,
    # compares or counts characters in it. mark_utf8() labels, it does not
    # convert, so this cannot corrupt a response the way enc2utf8() would.
    # Bytes that are not UTF-8 at all are replaced first; see repair_utf8().
    text = mark_utf8(repair_utf8(as_chr1(text))),
    error = error,
    status = status,
    usage = usage,
    model = model,
    # One spelling for a reply cut off at the output cap, whoever sent it; see
    # normalise_finish_reason().
    finish_reason = normalise_finish_reason(finish_reason),
    retryable = isTRUE(retryable),
    raw = raw,
    # TRUE when the response came from a cache or a recording rather than the
    # network. `usage` still reports the real token counts of the original call,
    # so the trace can say how big the prompt was; `cached` is what stops those
    # tokens from being counted as money spent this run.
    cached = isTRUE(cached),
    # What the provider says about the reply it sent: the model that actually
    # answered (an alias such as "gpt-4o" is served by a dated snapshot), the
    # response id and the system fingerprint. `model` stays the model asked
    # for, since that is what pricing, the cache key and a replay look up.
    served_model = as_chr1(served_model, NA_character_),
    response_id = as_chr1(response_id, NA_character_),
    fingerprint = as_chr1(fingerprint, NA_character_),
    # Requests sent for this reply, retries included: 0 for a reply served
    # from a cache or a recording, NA when the transport does not say.
    attempts = as_int1(attempts, NA_integer_)
  ), class = "gr_result")
  # The tools the model asked to have run, only on a reply that asks for some,
  # so every other result has the fields it always had.
  calls <- tool_call_records(tool_calls)
  if (!is.null(calls)) res$tool_calls <- calls
  # Only on a reply that is not whole, for the same reason.
  if (res$ok && finish_incomplete(res$finish_reason)) res$incomplete <- TRUE
  if (!is.null(thinking)) res$thinking <- thinking_record(thinking)
  res
}

#' Replace the bytes of a model's text that are not UTF-8, so no regex fails on
#' it.
#'
#' A reply is UTF-8 by contract, but jsonlite decodes a lone low-surrogate
#' escape ("\udc00", half of a split emoji) into the bytes ED B0 80, which
#' validUTF8() rejects. The first trimws() or gsub() on that text then stopped
#' with "input string 1 is invalid UTF-8" in parse_response(), outside every
#' handler, so a paid call vanished from the trace and one chunk's reply failed
#' the whole document. The bytes are replaced with U+FFFD, the character that
#' means "something was here that could not be read", rather than reinterpreted
#' in some other encoding as to_utf8() does for documents: a model reply that is
#' not UTF-8 is damaged, not Latin-1. Encoded surrogates are replaced by
#' pattern first, because the platform iconv() on macOS lets them through.
#' Costs one validUTF8() pass when there is nothing to repair.
#' @noRd
repair_utf8 <- function(x) {
  if (!length(x) || !is.character(x)) return(x)
  bad <- which(!is.na(x) & !validUTF8(x))
  if (!length(bad)) return(x)
  # Both made from their bytes. In a C locale iconv() writes a U+FFFD that is
  # marked as UTF-8 as "<U+FFFD>", and R warns as it loads a function with
  # such text in it. The pattern is \xed[\xa0-\xbf][\x80-\xbf].
  fffd <- rawToChar(as.raw(c(0xef, 0xbf, 0xbd)))
  half <- rawToChar(as.raw(c(0xed, 0x5b, 0xa0, 0x2d, 0xbf, 0x5d, 0x5b, 0x80, 0x2d, 0xbf, 0x5d)))
  y <- gsub(half, fffd, x[bad], useBytes = TRUE)
  y <- iconv(y, "UTF-8", "UTF-8", sub = fffd)
  # iconv() gives NA only when it cannot convert at all; drop what is left
  # then, as to_utf8()'s last resort does.
  gone <- is.na(y) | !validUTF8(y)
  if (any(gone)) {
    y[gone] <- iconv(x[bad][gone], "UTF-8", "ASCII", sub = "")
    y[is.na(y)] <- ""
  }
  x[bad] <- y
  mark_utf8(x)
}

#' The same repair for every string in a parsed JSON value, keeping its shape.
#' @noRd
repair_utf8_deep <- function(x) {
  if (is.character(x)) {
    x[] <- repair_utf8(as.vector(x))
    return(x)
  }
  if (is.list(x) && length(x)) x[] <- lapply(x, repair_utf8_deep)
  x
}

#' The provider spellings of "the reply was cut off at the output cap".
#'
#' Chat Completions says `length`; the Responses API sets `status` to
#' `incomplete` with `incomplete_details.reason` `max_output_tokens`; Anthropic
#' says `max_tokens`, Gemini `MAX_TOKENS`, and ellmer normalises to `max_tokens`
#' or `context_window`. Callers checked for `length` alone, so on the default
#' Responses API and on every ellmer provider a cut-off reply looked complete:
#' `gr_synthesise()` kept a revision that ended mid-sentence. `incomplete` with
#' no reason given is read as cut off too: the provider itself says the reply
#' is not whole, and treating it as complete is the direction that misleads.
#' @noRd
.gr_truncation_reasons <- c("length", "max_tokens", "max_output_tokens", "incomplete",
                            "context_window", "model_context_window_exceeded")

#' The provider spellings of "the reply ended before it was finished" for a
#' reason other than the output cap.
#'
#' The text up to there is real and the call is `ok`, but it is not the whole
#' answer: a content filter stopped it (Chat Completions and ellmer
#' `content_filter`, Azure and Bedrock's own names, Gemini's `SAFETY` and the
#' reasons beside it), the server failed or was stopped part way (`error`,
#' vLLM's `abort`, a Responses API status of `failed`, `cancelled`,
#' `in_progress` or `queued`), or the provider paused a long turn
#' (`pause_turn`). A list of what is incomplete, not of what is complete, so
#' the stop reason of a server not known here still reads as a finished reply.
#' @noRd
.hr_unfinished_reasons <- c("content_filter", "content_filtered", "guardrail_intervened",
                            "safety", "recitation", "blocklist", "prohibited_content", "spii",
                            "error", "abort", "aborted", "failed", "cancelled", "canceled",
                            "in_progress", "queued", "expired", "pause_turn",
                            "insufficient_system_resource", "model_length", "refusal")

#' Whether a finish reason says the reply is not whole: cut off at the output
#' cap or ended early for another reason. The one place this is decided;
#' gr_result() writes the answer on the reply as `incomplete`.
#' @noRd
finish_incomplete <- function(x) {
  x <- normalise_finish_reason(x)
  !is.na(x) && (identical(x, "length") || tolower(x) %in% .hr_unfinished_reasons)
}

#' Warn, once for each model and reason in a session, that a provider ended a
#' reply before it was finished. Not for one cut off at the output cap, which
#' has its own spelling and is the caller's own setting.
#' @noRd
unfinished_reply_warn <- function(res, model) {
  if (!isTRUE(res$incomplete) || identical(res$finish_reason, "length")) return(invisible(FALSE))
  model <- as_chr1(model, "")
  reason <- substr(as_chr1(res$finish_reason), 1L, 40L)
  if (!unfinished_reply_first(model, reason)) return(invisible(FALSE))
  gr_warn(sprintf(paste0(
    "A reply of model '%s' ended before it was finished (finish reason '%s'). Its text is kept, ",
    "marked `incomplete`, and is not written to a cache; an answer made from it is partial. ",
    "Shown once for each model and reason this session."), model, reason),
    class = "hr_reply_incomplete", model = model, finish_reason = reason)
  invisible(TRUE)
}

#' @noRd
unfinished_reply_first <- function(model, reason) {
  seen <- hr_state$unfinished_warned %||% character(0)
  id <- paste(model, reason, sep = "\r")
  if (id %in% seen) return(FALSE)
  hr_state$unfinished_warned <- c(seen, id)
  TRUE
}

#' @noRd
normalise_finish_reason <- function(x) {
  x <- as_chr1(x, NA_character_)
  if (!is.na(x) && tolower(x) %in% .gr_truncation_reasons) "length" else x
}

#' @export
print.gr_result <- function(x, ...) {
  cat(sprintf("<gr_result> ok=%s model=%s in=%s out=%s%s%s%s\n",
              x$ok, as_chr1(x$model, "?"), x$usage$input %||% 0, x$usage$output %||% 0,
              if (isTRUE(x$cached)) " cached" else "",
              if (identical(x$finish_reason, "length")) " truncated" else "",
              if (!x$ok) paste0(" error=", report_url_text(as_chr1(x$error))) else ""))
  if (nzchar(x$text)) cat(substr(x$text, 1, 400), if (nchar(x$text) > 400) " ..." else "", "\n")
  invisible(x)
}

#' Call a model
#'
#' Sends one request to a model and returns its reply. `hr_call()` checks the
#' request against the run's spending and call limits first. A paid API bills
#' each request sent.
#'
#' @param client A `gr_client`.
#' @param messages A list of `list(role=, content=)` items, or a single string,
#'   which is wrapped as one user message. `role` may be `"system"`,
#'   `"developer"`, `"user"` or `"assistant"`.
#' @param model Overrides the client default.
#' @param max_output Maximum completion tokens. Clamped to the model's limit
#'   and to what the context window leaves after the prompt. A value
#'   that is not a single number (`NA`, text) warns and uses the model's limit,
#'   as `NULL` does. For a reasoning model (see [hr_model_info()]) the cap an
#'   API request carries also bounds the model's hidden reasoning, so a small
#'   cap is sent as at least 2048 tokens (within the model's limit and the
#'   context window); otherwise the reasoning can use all of it and the reply
#'   come back empty. The API then no longer holds the reply to the smaller
#'   cap, and the provider bills the extra tokens if the model uses them.
#' @param temperature Sampling temperature, or `NULL` (the default) for
#'   `hr_options("temperature")`. `hr_call()` drops it for a model registered
#'   with `supports_temperature = FALSE` (see [hr_register_model()] and
#'   [hr_model_info()]): that flag alone decides, so a reasoning model
#'   registered with `supports_temperature = TRUE` is sent the temperature.
#'   A temperature given here and dropped for that reason is warned about
#'   once per model in a session (class `hr_temperature_dropped`); the session
#'   default is dropped without a warning. On the Messages API
#'   (`api = "messages"` in [hr_client()]), which takes none, the
#'   trace records it as `unsent_temperature` in the step's `params`, and
#'   `params_sent` has no temperature. An [hr_mock_client()],
#'   [hr_backend_client()] or [hr_ellmer_client()] handler finds in
#'   `params$temperature` the temperature an HTTP request would carry, so
#'   `NULL` when it would carry none. On the Messages API the temperature is
#'   left out of the [hr_cache()] key, so requests that differ only by it share
#'   an entry; the [hr_replay_client()] key keeps it.
#' @param schema Optional JSON Schema (as a list) requesting structured output.
#' @param schema_name Name for the schema.
#' @param trace Optional `gr_trace` to record this call into. The limits of a
#'   run (`max_calls`, `max_cost_usd` and the others, see [hr_governor()]) are
#'   counted over the calls of one trace. With `NULL`, the default, each call is
#'   checked by itself, so a loop of calls has no total limit: make one
#'   [hr_trace()] before the loop and pass it to every call.
#' @param label Short label for the trace entry.
#' @param ... Extra top-level body fields, each given once. They are merged
#'   into the request as the client's `extra_body` is (see [hr_client()]): the
#'   entries of an array are added after those there, whether you write it as
#'   `list("X")`, `c("X", "Y")` or `I("X")`, and one bare value replaces.
#' @param effort Reasoning effort for this call, or `NULL` (the default) to
#'   send none. One string, or a character vector named by label prefix,
#'   resolved against `label` as [gr_read_spec()] describes. Sent only when
#'   `model` is a reasoning model (see [hr_model_info()]), as `reasoning =
#'   {effort}` on the Responses API, `reasoning_effort` on Chat Completions
#'   and `output_config = {effort}` on the Messages API;
#'   an [hr_mock_client()] or [hr_backend_client()] handler finds it in
#'   `params$effort`. Must be named in full, since it follows `...`. It may
#'   also be an [hr_effort_escalate()] policy, which sends the call at its
#'   base effort, or raised when a trigger fired in the stage before this
#'   call's; the trace carries the policy's state, so pass `trace` as well.
#' @param draw_index Which draw of a sampled request this is: 0 (the default)
#'   for an ordinary call, or 1, 2, ... for repeated draws of the same request.
#'   Above 0 it is part of the [hr_cache()] key, so N identical calls with
#'   draw indexes 1 to N are N cached replies rather than one reply N times,
#'   and an [hr_replay_client()] answers draw k with the k-th recorded reply to
#'   the request. An [hr_mock_client()] or [hr_backend_client()] handler finds
#'   it in `params$draw_index`, and the trace records it in the step's
#'   `params`; at 0 neither carries it, so an unsampled call is unchanged.
#'   Must be named in full, since it follows `...`.
#' @param closing `TRUE` for a run's closing request, such as the final
#'   answer after rounds of reading, which may spend the calls and dollars a
#'   governor holds back with `reserve_calls` and `reserve_usd` (see
#'   [hr_governor()]). `FALSE` (the default) for any other request, which is
#'   refused once it would reach into them. The request, the trace and the
#'   cache and replay keys stay as they are. Must be named in full, since it
#'   follows `...`.
#' @param tools Tools the model may ask to call: a list of [hr_tool()]
#'   definitions, or one. `NULL` (the default) offers none, and the request
#'   and its keys are what they were before tools existed. A model that asks
#'   for tools returns them in the result's `tool_calls`, each with `id`,
#'   `name` and `arguments` (the JSON text it wrote). `hr_call()` does not run
#'   them; [hr_tool_loop()] does, for tools made with [hr_tool_fn()]. To
#'   answer yourself, send the conversation back with the assistant message carrying
#'   `tool_calls` and one message per call with role `"tool"`, its
#'   `tool_call_id` and the result as `content`. When the result also has
#'   `thinking` (a Messages API reply from a model that reasoned first), copy
#'   it unchanged to the assistant message, or the model loses that
#'   reasoning. Drop it from every message after one you edit. A client that cannot send
#'   tools refuses such a request with an error of class
#'   `hr_tools_unsupported`. Must be named in full, since it follows `...`.
#' @return A [gr_result]. **Never** `NULL`; `$text` is always a single string,
#'   `""` on failure. A successful HTTP call that returned no text (a refusal, a
#'   content filter) is reported as `ok = FALSE`, so an empty completion is never
#'   passed downstream as evidence. `$cached` is `TRUE` when the response came
#'   from an [hr_cache()] or an [hr_replay_client()] instead of the network.
#'   A reply cut off at the output cap keeps `ok = TRUE`, since its text is what
#'   the model wrote, but always carries `finish_reason = "length"`, whatever the
#'   provider called it (`"max_tokens"`, `"MAX_TOKENS"`, a Responses API status
#'   of `"incomplete"`). A reply the provider ended early for another reason (a
#'   content filter, an error part way, a turn it paused) is `ok = TRUE` too and
#'   keeps the provider's `finish_reason`, with a warning of class
#'   `hr_reply_incomplete` once for each model and reason in a session. Both
#'   carry `incomplete = TRUE`: check for it wherever a complete reply matters.
#'   Such a reply is not written to an [hr_cache()].
#'   `$served_model`, `$response_id` and `$fingerprint` are what the provider
#'   said about its reply (`NA` where it said nothing; `$model` stays the model
#'   asked for), and `$attempts` is how many requests were sent for it,
#'   retries included, 0 for a reply from a cache or a recording.
#'   From [hr_client()], `$maybe_billed_attempts` is how many of those
#'   requests ended in a transport error after the request may have reached
#'   the provider (a timeout, a dropped connection), and so may have been
#'   billed with no usage reported. `$usage$input` holds one prompt, counted
#'   locally, for each of them that no reported usage stands for, so a
#'   spending limit sees them; the usage is then marked counted or estimated.
#'   `hr_call()` does not send a request that would pass one of the run's
#'   limits (see [hr_governor()]). It signals a condition of class
#'   `hr_budget_refused` and returns `ok = FALSE`, `$refused = TRUE`, an
#'   `$error` naming the limit and the condition in `$refusal`. The trace
#'   gets no step for it.
#'
#'   A request the provider refuses because its prompt is longer than the
#'   model's context window (a 400, 413 or 422 whose error body says so in one of
#'   the phrasings providers use, such as `context_length_exceeded`, "maximum
#'   context length" or "prompt is too long") comes back as a failed result
#'   with the same error text and `$error_class = "hr_context_overflow"`, and
#'   `$overflow` holds `estimate_tokens`, the local count of the prompt,
#'   `context_window`, the window registered for the model, and the HTTP
#'   `status`. The trace step
#'   records the same in its `overflow` field, and a condition of class
#'   `hr_context_overflow` is signalled. `hr_call()` names a refusal the same
#'   way when it arrives as an error from [hr_ellmer_client()] or
#'   [hr_backend_client()] whose message carries httr2's "HTTP 400" or "HTTP
#'   413" and one of those phrasings. A 400 with any other body is left as
#'   it was. `hr_options(on_overflow =)` can retry such a request once with a
#'   smaller prompt your own function makes; see [hr_options()]. A replay
#'   retries a recorded refusal only where the recorded run did.
#' @seealso [hr_client()], [hr_mock_client()], [gr_result], [hr_budget()],
#'   [hr_cache_client()], [hr_replay_client()],
#'   `vignette("core")`, section "A first call"
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "The answer is 42.")
#' res <- hr_call(cl, "What is the answer?")
#' c(ok = res$ok, text = res$text)
#'
#' # A failed call still returns a usable object.
#' bad <- hr_call(hr_mock_client(function(m, p) stop("network down")), "hi")
#' c(ok = bad$ok, text = sprintf("<%s>", bad$text), error = bad$error)
#'
#' # A reasoning effort reaches a reasoning model, and the handler sees it.
#' seen <- hr_mock_client(function(m, p) {
#'   paste("effort:", if (is.null(p$effort)) "none" else p$effort)
#' })
#' hr_call(seen, "hi", model = "gpt-5.6-luna", effort = "low")$text
#' hr_call(seen, "hi", model = "gpt-4o", effort = "low")$text   # not a reasoning model
#'
#' # Draws of one request, each cached under its own key.
#' n <- 0
#' sampler <- hr_mock_client(function(m, p) { n <<- n + 1; paste("draw", n) })
#' sampler <- hr_cache_client(sampler, hr_cache(file.path(tempdir(), "harnessr-draws")))
#' vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")
#' vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")  # cached
hr_call <- function(client, messages, model = NULL, max_output = NULL,
                    temperature = NULL, schema = NULL, schema_name = "result",
                    trace = NULL, label = "call", ..., effort = NULL, draw_index = 0L,
                    closing = FALSE, tools = NULL) {
  plain_args(skip = "schema")
  # Checked here too, so the error names the function the user called.
  if (!inherits(client, "gr_client")) gr_abort("`client` must come from hr_client() or hr_mock_client().")
  check_trace(trace)
  trace_writable(trace)
  # After `...`, so it is matched only by its full name: `...` is the request
  # body's own fields, and a field a gateway happens to call `eff` must still
  # go to the gateway.
  model_call(client, messages, model = model, max_output = max_output,
             temperature = check_temperature(temperature), schema = schema,
             schema_name = schema_name,
             trace = trace, label = label, extra = list(...), effort = check_effort(effort),
             tools = check_tools(tools),
             draw_index = check_draw_index(draw_index), closing = check_closing(closing))
}

#' A request's `closing` flag, checked: TRUE or FALSE.
#' @noRd
check_closing <- function(closing) {
  if (!is.logical(closing) || length(closing) != 1L || is.na(closing)) {
    gr_abort("`closing` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  closing
}

#' A `trace` argument, checked: a trace from hr_trace(), or NULL.
#'
#' Anything else used to be ignored without a word: nothing was recorded, and
#' each call was checked against a fresh default governor, so the run's caps
#' never added up.
#' @noRd
check_trace <- function(trace) {
  if (!is.null(trace) && !inherits(trace, "gr_trace")) {
    gr_abort("`trace` must come from hr_trace(), or be NULL.", class = "gr_bad_setting")
  }
  invisible(trace)
}

#' A call's `temperature`, checked: NULL, or one finite number of 0 or more.
#'
#' A value that is not one went into the request as given: a vector as a JSON
#' array, NA as null, which a provider reads as its default while the trace
#' kept the value asked for.
#' @noRd
check_temperature <- function(temperature) {
  if (is.null(temperature)) return(NULL)
  ok <- is.numeric(temperature) && length(temperature) == 1L && !is.na(temperature) &&
    is.finite(temperature) && temperature >= 0
  if (!ok) {
    gr_abort("`temperature` must be one number of 0 or more, or NULL for the default.",
             class = "gr_bad_setting")
  }
  temperature
}

#' A draw index as one non-negative integer, or a classed error.
#' @noRd
check_draw_index <- function(draw_index) {
  ok <- is.numeric(draw_index) && length(draw_index) == 1L && !is.na(draw_index) &&
    is.finite(draw_index) && draw_index >= 0 && draw_index == round(draw_index) &&
    draw_index <= .Machine$integer.max
  if (!ok) {
    gr_abort(paste0("`draw_index` must be one whole number, 0 for an ordinary call or 1, 2, ... ",
                    "for the draws of a sampled request."),
             class = "gr_bad_setting")
  }
  as.integer(draw_index)
}

#' hr_call(), with a test a reply must pass before it is cached.
#'
#' `accept` is a function of the reply text. The cache wrote every reply with
#' ok = TRUE, but for a schema call gr_call_json() parses afterwards, and a
#' reply cut off mid-JSON is a failure to every reader of it. Caching it turned
#' a one-off glitch into a permanent failure that re-running could not clear,
#' the one thing the cache promises never to do. So the caller that knows what
#' a usable reply is says so, and a stored reply that fails the same test (one
#' written before this existed) is asked again rather than replayed.
#' @noRd
model_call <- function(client, messages, model = NULL, max_output = NULL,
                       temperature = NULL, schema = NULL, schema_name = "result",
                       trace = NULL, label = "call", extra = list(), accept = NULL,
                       effort = NULL, draw_index = 0L, closing = FALSE,
                       overflow_retry = FALSE, tools = NULL) {
  if (!inherits(client, "gr_client")) gr_abort("`client` must come from hr_client() or hr_mock_client().")
  # Before anything is sent: a trace read back from a file takes no requests,
  # and a value that is no trace is refused, not ignored.
  check_trace(trace)
  trace_writable(trace)
  extra <- body_values(extra)
  # A handler is given the schema and the tools with a long 64-bit integer in
  # its own class. The request, its keys and its hashes have it as digits.
  given <- list(schema = body_values(schema, digits = FALSE), tools = tools)
  schema <- body_values(schema)
  if (!is.null(tools)) tools <- lapply(tools, function(t) {
    t["parameters"] <- list(body_values(t[["parameters", exact = TRUE]]))
    t
  })
  refuse_repeats(schema, "in `schema`", deep = TRUE)
  refuse_repeats(extra, "in the request's extra fields (`...`)", deep = TRUE)
  messages <- normalise_messages(messages)
  model <- as_chr1(model %||% client$model)
  # A request with tools, or with tool messages, goes only to a client that
  # sends them: sent without, the model would answer a different question.
  if (request_has_tools(messages, tools) && !client_sends_tools(client)) {
    gr_abort(paste0("This client cannot send tools or tool messages, so the request was not ",
                    "sent. Use a client that supports tool calls."),
             class = c("hr_tools_unsupported", "gr_bad_setting"))
  }
  # Under hr_options(secret_guard = TRUE), a request that carries the value
  # of a credential variable is refused before it is sent.
  if (isTRUE(hr_options("secret_guard"))) {
    outbound_secret_check(messages, tools, schema, if (!is.null(schema)) schema_name,
                          list(client$extra_body, extra))
  }
  info <- hr_model_info(model)

  # Counted in the model's own encoding where the tokenizer has one (tiktoken).
  prompt_tokens <- sum(hr_count_tokens(vapply(messages, message_count_text, character(1)),
                                       model = model)) + thinking_tokens(messages)
  # A cap that cannot be read is the model's cap, as NULL is. clamp() maps NA
  # to its floor, so max_output = NA (a spec field left unset, text that is
  # not a number) sent every request capped at ONE token (below the
  # Responses API's minimum of 16, so a 400), with no word about the setting.
  # hr_budget() was fixed for the same thing in `reserve_output`.
  if (!is.null(max_output) &&
      !(length(max_output) == 1L && (is.numeric(max_output) || is.character(max_output)) &&
        !is.na(suppressWarnings(as.numeric(max_output))))) {
    gr_warn("`max_output` must be a single number of tokens; using the model's limit.",
            class = "gr_bad_setting")
    max_output <- NULL
  }
  # The cap as asked, for a replay key worked out for another model.
  asked_cap <- max_output
  # The tool definitions are sent with the prompt and take room in the window
  # as it does, so the cap is held to what is left after them too.
  # `prompt_tokens` stays the count of the message text: it is what a handler
  # is given and the trace keeps.
  tool_tokens <- tool_definition_tokens(tools, model)
  max_output <- call_cap(max_output, info, prompt_tokens + tool_tokens)

  if (max_output <= 0L) {
    res <- gr_result(FALSE, error = sprintf(
      paste0("Prompt is %d tokens%s but '%s' has a %d-token context window, leaving no room for a ",
             "reply. Segment more aggressively (lower `max_tokens` on the segmenter) or use a ",
             "larger-context model."),
      prompt_tokens,
      if (tool_tokens > 0) {
        sprintf(" (and its tool definitions about %s more)",
                format(tool_tokens, scientific = FALSE))
      } else "",
      model, info$context_window), status = 0L, model = model,
      usage = usage_record(0L, 0L, "counted"), attempts = 0L)
    trace_record(trace, label, messages, res, params = list(model = model), seconds = 0)
    return(res)
  }

  # The temperature a handler is given and the trace keeps is the one an
  # HTTP request would carry: the caller's, else the session's
  # hr_options(temperature), and none for a model that takes none. A handler
  # used to get the caller's value alone, so a session temperature never
  # reached a mock, backend or ellmer handler, and the handler of a model
  # that takes none was given a temperature its request would not carry. The keys
  # are worked out from `temperature` as asked, as before.
  # A Messages request carries none at all (see messages_request_body()).
  temperature_sent <- call_temperature(temperature, info)
  # A temperature the caller gave and the model's profile drops is said so,
  # once per model: a comparison meant to run at temperature 0 would
  # otherwise run at the provider's default with nothing to show it but an
  # empty `params_sent$temperature`.
  if (!is.null(temperature) && is.null(temperature_sent)) {
    temperature_dropped_warn(model, temperature)
  }
  unsent_temperature <- if (identical(client$api, "messages")) temperature_sent
  if (!is.null(unsent_temperature)) temperature_sent <- NULL
  params <- list(model = model, max_output = max_output, temperature = temperature_sent,
                 schema = given$schema, schema_name = schema_name, prompt_tokens = prompt_tokens)
  # Resolved for this call's label here, where the label is the one the trace
  # records, and added only when there is one to send: params is what a
  # handler is given and what the trace keeps, and a NULL entry would change
  # both for every run that never asked for an effort.
  # The setting itself goes on to a replay, which must not let this session's
  # registry decide what the recording session sent (replay_lookup()).
  # An escalation policy resolves to one level for this call, moving the
  # trace's state across a stage boundary first (core-effort-escalate.R). The
  # level is what the replay key and a replay see, as a static map's is.
  if (inherits(effort, "hr_effort_escalate")) effort <- escalate_effort(effort, label, trace)
  effort_map <- effort
  effort <- effort_to_send(effort, label, info)
  if (!is.null(effort)) params$effort <- effort
  # Added only above 0, as the effort is only when there is one: an unsampled
  # call gives a handler and the trace exactly the params it always did.
  draw_index <- as_int1(draw_index, 0L)
  # A run whose requests are made deep inside a reader cannot pass the index
  # to each of them, so the run's trace can carry it instead (gr_arm() sets it
  # on the trace of each benchmark run). An index given to the call wins.
  if (draw_index == 0L) draw_index <- trace_draw_index(trace)
  if (draw_index > 0L) params$draw_index <- draw_index
  # The tools offered, for a handler to see; only when there are some.
  if (!is.null(tools)) params$tools <- given$tools
  # Whose draw it is, when the trace says (hr_benchmark() names the arm), so
  # a replay hands each arm its own recorded replies. Kept out of `params`,
  # and out of the cache and replay keys.
  draw_scope <- if (draw_index > 0L) trace_draw_scope(trace)

  # One dispatch, one exit, one trace entry. The mock and HTTP paths each used
  # to `return()` after recording their own trace entry, so every feature that
  # had to sit between the request and the response (caching, replay) would
  # have had to be written twice and kept in step by hand.
  req <- list(messages = messages, model = model, max_output = max_output,
              temperature = temperature, schema = schema, schema_name = schema_name,
              info = info, params = params, label = label, extra = extra,
              accept = accept, effort_map = effort_map, draw_index = draw_index,
              draw_scope = draw_scope, asked_cap = asked_cap, tools = tools,
              tool_tokens = tool_tokens)
  # The replay key of this call, recorded on its step so a replay of the trace
  # looks it up by the same key (see replay_lookup()).
  rkey <- request_replay_key(req, model, params$effort)
  # What the request carries once every default is resolved, worked out from
  # the same function that builds it. `params` stays what the caller asked for
  # and a handler is given, which a replay reads; this is the record of what
  # went out, and is kept out of every key.
  sent <- client_sent_params(client, req)
  # The governor sees the request before the client does. What holds whoever
  # answers (the call count, the output ceiling, the allowed models) is
  # checked here; what only a paid request can pass (the spending limit, a
  # model with no price) is checked by the client's dispatch once a cache has
  # missed, through `admit`. A refused request is not sent and is no step.
  gate <- governor_request(client, req, sent)
  # Kept out of `req`, `params` and every key: it changes only which limit
  # the governor holds the request to.
  if (isTRUE(closing)) gate$closing <- TRUE
  refusal <- governor_check(trace, gate, "call")
  if (is.null(refusal)) {
    # An item of a parallel batch notes what it may owe before each attempt,
    # for a batch that ends before it returns (see worker_item()).
    in_flight <- if (inherits(trace, "gr_trace")) trace[["in_flight", exact = TRUE]]
    admitted <- function(no, attempts) {
      if (is.null(no) && is.function(in_flight)) {
        in_flight(list(label = as_chr1(label), model = model, open = TRUE, attempts = attempts,
                       tokens = step_tokens(interrupted_usage(req, sent, attempts)),
                       started_utc = utc_stamp(started)))
      }
      no
    }
    req$admit <- function() admitted(governor_check(trace, gate, "send"), 1L)
    if (!is.null(gate$worst_write_usd) && !is.na(gate$worst_write_usd)) {
      req$admit_write <- function() {
        governor_check(trace, utils::modifyList(gate, list(worst_usd = gate$worst_write_usd,
                                                           cache_writes = TRUE)), "send")
      }
    }
    req$admit_retry <- function(owed = 0L, wait = 0) {
      admitted(retry_check(trace, gate, req, owed, wait), as_int1(owed, 0L) + 1L)
    }
    req$time_left <- function() run_time_left(trace)
    # An interrupt leaves by a jump, past the record of this request below.
    # It may have been received and billed, so it is written down first.
    req$flight <- new.env(parent = emptyenv())
    watch_request(trace, label)
    started <- Sys.time()
    res <- withCallingHandlers(client_dispatch(client, req), interrupt = function(c) {
      record_interrupted(trace, client, req, params, label, messages, sent, started, rkey)
    })
    ended <- Sys.time()
  } else {
    res <- refused_result(refusal, model)
  }
  if (is_refused(res)) {
    governor_refuse(trace, res$refusal)
    return(res)
  }
  # A reply a replay found by the old key, or repeated, is recorded without
  # a replay key, so a replay of this trace is not exact where this one was
  # not (see replay_lookup()).
  if (isTRUE(res[["unkeyed", exact = TRUE]])) {
    rkey <- NA_character_
    res$unkeyed <- NULL
  }
  # A replay hands back the record of what the recorded call sent.
  if (!is.null(res[["params_sent", exact = TRUE]])) {
    sent <- res$params_sent
    res$params_sent <- NULL
  }
  # An ellmer chat is handed the effort only so that it can say it does not
  # send it (hr_ellmer_client()). Recorded as `effort`, the trace, its
  # `effort` column and the audit report said every request ran at an effort
  # none of them carried. So the step keeps it as the effort the call asked
  # for, under its own name, as does a replay of such a step. The handler's
  # params, the cache key and the replay key are left as they were.
  if (!is.null(params$effort) &&
      (!client_sends_effort(client) || isTRUE(res[["unsent_effort", exact = TRUE]]))) {
    params$unsent_effort <- params$effort
    params$effort <- NULL
    if (is.list(sent)) sent$effort <- NA_character_
  }
  # A temperature the Messages API was not sent, kept under its own name as
  # an unsent effort is, so the step shows it was asked for and not sent.
  if (!is.null(unsent_temperature)) params$unsent_temperature <- unsent_temperature
  # A provider's refusal of a prompt longer than the model's window is named,
  # and the step keeps the local count and the window beside it.
  overflow <- NULL
  if (is_context_overflow(res)) {
    # The status too: a step does not keep one, and a replay of the step needs
    # it to name the refusal again (see replay_lookup()).
    overflow <- list(estimate_tokens = as_num1(prompt_tokens, NA_real_),
                     context_window = as_num1(info$context_window, NA_real_),
                     status = overflow_status(res, overflow_statuses()))
    res$status <- overflow$status
    res$error_class <- "hr_context_overflow"
    res$overflow <- overflow
  }
  if (isTRUE(overflow_retry)) res$overflow_retry <- TRUE
  # A retry the governor refused inside the transport (see retry_check()).
  # The step is recorded first, with what its attempts are charged, and the
  # refusal after it, so the refusal's record of the spend includes them.
  retry_refusal <- res[["retry_refusal", exact = TRUE]]
  res$retry_refusal <- NULL
  if (!is.null(retry_refusal)) res$retry_refused <- as_chr1(retry_refusal$limit, NA_character_)
  # A replayed refusal says whether the recorded run retried it (see
  # replay_lookup()). Kept off the result and the trace.
  replayed_retry <- res[["overflow_retried", exact = TRUE]]
  res$overflow_retried <- NULL
  trace_record(trace, label, messages, res, params,
               seconds = as.numeric(difftime(ended, started, units = "secs")),
               sent = sent, started = started, ended = ended, replay_key = rkey,
               draw_scope = draw_scope, overflow = overflow,
               overflow_retry = overflow_retry)
  if (!is.null(retry_refusal)) governor_refuse(trace, retry_refusal)
  # After the step is recorded, so a warning made an error loses no paid call.
  if (!isTRUE(res$cached)) messages_warn_5m_price(client, model, res$usage, trace)
  unfinished_reply_warn(res, model)
  if (is.null(overflow)) return(res)
  signalCondition(structure(class = c("hr_context_overflow", "condition"), list(
    message = as_chr1(res$error, "context overflow"), call = NULL, label = label, model = model,
    status = res$status, estimate_tokens = overflow$estimate_tokens,
    context_window = overflow$context_window)))
  if (isTRUE(overflow_retry)) return(res)
  # A replay retries where the recorded run did and nowhere else, so the
  # replaying session's on_overflow cannot send a prompt the recording never
  # held. A recorded retry with no function here to rebuild its prompt is a
  # replay that has left the recorded run.
  if (is.logical(replayed_retry)) {
    if (!isTRUE(replayed_retry)) return(res)
    if (!is.function(hr_options("on_overflow"))) {
      if (!isTRUE(client[["strict", exact = TRUE]])) return(res)
      gr_abort(sprintf(paste0(
        "The recorded run retried the '%s' request the provider refused as too long, ",
        "with an on_overflow function, and this session has none. Set ",
        "hr_options(on_overflow =) as the recorded run did to replay it."), label),
        class = "gr_replay_miss")
    }
  }
  smaller <- overflow_refit(messages, label, model, overflow, res)
  if (is.null(smaller)) return(res)
  # One retry, as a request like any other: the governor checks it, the trace
  # records it, and it is never retried again.
  model_call(client, smaller, model = model, max_output = asked_cap, temperature = temperature,
             schema = given$schema, schema_name = schema_name, trace = trace, label = label,
             extra = extra, accept = accept, effort = effort_map, draw_index = draw_index,
             closing = closing, overflow_retry = TRUE, tools = given$tools)
}

#' Phrasings providers put in the error body of a request whose prompt is
#' longer than the model's context window. Matched without regard to case,
#' and only on a 400, 413 or 422 (.hr_overflow_statuses), so a rate limit's
#' "too many tokens per minute" (a 429) is not one.
#'
#' - "context_length_exceeded": OpenAI's and Azure OpenAI's error code.
#' - "maximum context length": OpenAI's message ("This model's maximum
#'   context length is ..."), also sent by vLLM and other OpenAI-compatible
#'   servers.
#' - "prompt is too long": Anthropic ("prompt is too long: N tokens > M
#'   maximum").
#' - "exceeds the maximum number of tokens": Google Gemini ("The input token
#'   count (N) exceeds the maximum number of tokens allowed (M)").
#' - "input is too long": Amazon Bedrock ("Input is too long for requested
#'   model").
#' - "exceeds the available context size": llama.cpp's server.
#' - "reduce the length of the messages": Groq and other OpenAI-compatible
#'   servers.
#' - "too many tokens": the generic wording several gateways use.
#' - "exceeds maximum input length": servers that say "Requested input length
#'   N exceeds maximum input length M".
#' - "tokens + `max_new_tokens` must be": Hugging Face TGI ("`inputs` tokens +
#'   `max_new_tokens` must be <= N"), which answers with a 422.
#' @noRd
.hr_overflow_phrases <- c("context_length_exceeded", "maximum context length",
                          "prompt is too long", "exceeds the maximum number of tokens",
                          "input is too long", "exceeds the available context size",
                          "reduce the length of the messages", "too many tokens",
                          "exceeds maximum input length",
                          "tokens + `max_new_tokens` must be")

# The statuses a context-overflow refusal comes with. 422 is what Hugging
# Face TGI and other validating servers send.
.hr_overflow_statuses <- c(400L, 413L, 422L)

#' Phrases or statuses that add to the built-in list: the session option of
#' that name (`overflow_phrases`, `overflow_status`), for a server whose
#' wording or status the list does not know. Read from the whole option
#' list, so a session without the option adds nothing. It only adds.
#' @noRd
overflow_extra <- function(name) {
  opts <- tryCatch(hr_options(), error = function(e) NULL)
  if (is.list(opts)) unlist(opts[[name, exact = TRUE]], use.names = FALSE)
}

#' The statuses an overflow refusal may come with in this session.
#' @noRd
overflow_statuses <- function() {
  more <- suppressWarnings(as.integer(overflow_extra("overflow_status")))
  c(.hr_overflow_statuses, more[!is.na(more)])
}

#' Whether a failed result is a provider refusing a prompt longer than the
#' model's window. Three ways to be one:
#'
#' - a status in .hr_overflow_statuses whose error names it in one of
#'   .hr_overflow_phrases. A bare 400 is not one. overflow_extra() adds
#'   wordings and statuses for a server the built-in lists do not know;
#' - a handler that knows its failure is one said so (overflow_marked());
#' - a replay of a step recorded as one (it carries `overflow_retried`), so
#'   a replay does not depend on this session's lists.
#' @noRd
is_context_overflow <- function(res) {
  if (!is.list(res) || isTRUE(res$ok) || isTRUE(res[["refused", exact = TRUE]])) return(FALSE)
  if (overflow_marked(res) || is.logical(res[["overflow_retried", exact = TRUE]])) return(TRUE)
  statuses <- overflow_statuses()
  status <- overflow_status(res, statuses)
  if (is.na(status) || !status %in% statuses) return(FALSE)
  err <- tolower(as_chr1(res$error, ""))
  phrases <- as.character(overflow_extra("overflow_phrases"))
  phrases <- c(.hr_overflow_phrases, tolower(phrases[!is.na(phrases) & nzchar(phrases)]))
  any(vapply(phrases, grepl, logical(1), x = err, fixed = TRUE))
}

#' Whether a failed result says itself that it is a context overflow: a
#' handler's result with `overflow = TRUE` or `error_class =
#' "hr_context_overflow"`, or a condition of class `hr_context_overflow` a
#' handler raised. handler_result() keeps the mark as `error_class`.
#' @noRd
overflow_marked <- function(out) {
  if (inherits(out, "condition")) return(inherits(out, "hr_context_overflow"))
  is.list(out) && (isTRUE(out[["overflow", exact = TRUE]]) ||
                     "hr_context_overflow" %in% out[["error_class", exact = TRUE]])
}

#' The HTTP status of a failed result: its `status`, or for a handler that
#' raised (an hr_ellmer_client() or hr_backend_client() whose request httr2
#' refused) the status httr2 put in the message, "HTTP 400 Bad Request". NA
#' when neither says, or when the message's status is not one of `statuses`.
#' @noRd
overflow_status <- function(res, statuses = .hr_overflow_statuses) {
  status <- as_int1(res$status, NA_integer_)
  if (!is.na(status)) return(status)
  m <- regmatches(as_chr1(res$error, ""),
                  regexec("(?:^|[^0-9A-Za-z])HTTP ([0-9]{3})(?:[^0-9]|$)",
                          as_chr1(res$error, ""), perl = TRUE))[[1]]
  if (length(m) == 2L && as.integer(m[2]) %in% statuses) as.integer(m[2]) else NA_integer_
}

#' The smaller prompt the caller's `on_overflow` function gives for an
#' overflowed request, normalised, or NULL when there is no function, it
#' fails, or it gives nothing.
#' @noRd
overflow_refit <- function(messages, label, model, overflow, res) {
  fn <- hr_options("on_overflow")
  if (!is.function(fn)) return(NULL)
  info <- list(label = label, model = model, estimate_tokens = overflow$estimate_tokens,
               context_window = overflow$context_window, error = as_chr1(res$error, ""))
  out <- tryCatch(fn(messages, info), error = function(e) {
    gr_warn(sprintf("The on_overflow function failed for the '%s' request, so it was not retried: %s",
                    label, conditionMessage(e)), class = "hr_overflow_refit_failed")
    NULL
  })
  if (is.null(out)) return(NULL)
  tryCatch(normalise_messages(out), error = function(e) {
    gr_warn(sprintf(paste0("The on_overflow function returned no messages hr_call() can send for ",
                           "the '%s' request, so it was not retried."), label),
            class = "hr_overflow_refit_failed")
    NULL
  })
}

#' What the governor is told about a prepared request: its model and label, the
#' most prompt tokens it can be billed for (see governor_input_tokens()), and
#' the output cap it goes out with. That is the cap the
#' request carries (for a reasoning model over HTTP the raised one), or for a
#' replay the cap an HTTP request would have carried. A mock makes no paid
#' request, so its model needs no price. A replay costs nothing unless its
#' recording was stopped by the spending limit, in which case each request
#' counts what it would cost here, so the replay is refused where the
#' recording was. An ellmer chat answers, and is billed, as the model it was
#' built with whatever the request names, so that is the model checked.
#' @noRd
governor_request <- function(client, req, sent) {
  cap <- if (is.list(sent)) as_num1(sent$max_output, NA_real_) else NA_real_
  if (is.na(cap)) {
    cap <- reasoning_output_cap(req$max_output, req$info, request_window_tokens(req))
  }
  prompt <- governor_input_tokens(client, req)
  model <- req$model
  if (inherits(client, "gr_ellmer_client")) {
    built <- as_chr1(client[["model", exact = TRUE]], "")
    if (nzchar(built)) model <- built
  }
  out <- list(model = model, label = req$label, input_tokens = prompt, output_tokens = cap,
              unpriced_ok = inherits(client, "gr_mock_client"))
  if (messages_may_write_cache(client, req$extra)) out$cache_writes <- TRUE
  if (inherits(client, "gr_replay_client")) {
    worst <- if (isTRUE(client[[".replay_costs", exact = TRUE]])) {
      worst_case_usd(model, prompt, cap)
    } else 0
    # What the request the recording was stopped at was held to; see
    # client_dispatch.gr_replay_client().
    if (isTRUE(client[[".cache_writes", exact = TRUE]])) {
      out$worst_write_usd <- worst_case_usd(model, prompt, cap, TRUE)
    }
    out$worst_usd <- if (is.na(worst)) 0 else worst
  }
  out
}

#' Check a retry of a request already sent against the governor.
#'
#' A request is admitted once, for one prompt and its reply. An attempt that
#' ends in a timeout may still have been received and billed, and each one is
#' charged a prompt when the call returns (client_send.gr_client()), so a
#' retry is a new request on top of spend the trace does not show yet. `owed`
#' is how many attempts so far may have been billed; their prompts, and a
#' reply at the output cap for each, are added to what the next attempt can cost, and the sum is held to the spending
#' limit and the token ceiling. The limits of the "call" stage are asked
#' again too, the time limit among them, and a retry whose pause (`wait`, in
#' seconds) would end past the time limit is refused before the pause, not
#' after it. Returns NULL when the retry may go, or the refusal condition.
#' @noRd
retry_check <- function(trace, gate, req, owed = 0L, wait = 0) {
  owed <- max(as_num1(owed, 0), 0)
  if (owed > 0) {
    # Count each earlier attempt as client_send.gr_client() will charge it,
    # including the tools and schema. An embedding batch has only prompt_tokens.
    gate$input_tokens <- as_num1(gate$input_tokens, 0) +
      owed * request_sent_tokens(req, schema = TRUE)
    gate$owed_output <- owed * as_num1(gate$output_tokens, 0)
  }
  refusal <- governor_check(trace, gate, "both")
  if (!is.null(refusal)) return(refusal)
  wait <- as_num1(wait, 0)
  gov <- trace_governor(trace)
  lim <- finite_limit(gov$max_wall_clock_s)
  if (wait <= 0 || is.null(lim) || !inherits(trace, "gr_trace") ||
      !inherits(trace$started, "POSIXct")) {
    return(NULL)
  }
  took <- as.numeric(difftime(Sys.time(), trace$started, units = "secs"))
  if (took + wait < lim) return(NULL)
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  label <- as_chr1(gate$label, "call")
  num <- function(v) format(round(v, 1), scientific = FALSE)
  structure(class = c("hr_budget_refused", "condition"), list(
    message = sprintf(paste0(
      "time limit reached: the pause of %s seconds before retrying the '%s' request would ",
      "end past the time the run may last (it has lasted %s seconds), so it was not ",
      "retried; raise max_wall_clock_s"), num(wait), label, num(max(took, 0))),
    call = NULL, limit = "wall_clock", label = label,
    model = as_chr1(gate$model, "unknown"), worst_usd = NA_real_))
}

#' The most prompt tokens a request can be billed for.
#'
#' The trace counts the text of the messages, but a provider bills for more:
#' a few tokens of framing per message and for the reply, the JSON schema a
#' structured call sends, the definitions of the tools it offers, and any
#' extra body fields. The governor checked the
#' message count alone while the spend was charged on the provider's figure,
#' so a run whose replies reached their cap ended above its limit. So the
#' schema, the tool definitions and the extra fields are counted as JSON, each
#' message is given
#' `.gr_message_overhead` tokens and the reply `.gr_reply_overhead`, and the
#' sum is raised by `safety_margin`, the slack the context budget already
#' leaves for tokenizer error. It is a bound on what a tokenizer can count,
#' not a promise about what a provider reports.
#'
#' The tool definitions are counted for every client, a mock included: a
#' handler is given them, and the bound is of the request, not of who answers.
#' @noRd
governor_input_tokens <- function(client, req) {
  counted <- as_num1(req$params$prompt_tokens, 0)
  json_tokens <- function(x) json_token_count(x, req$model)
  # Counted once in model_call(); worked out here for a request built by hand.
  tool_tokens <- req[["tool_tokens", exact = TRUE]] %||%
    tool_definition_tokens(req$tools, req$model)
  schema <- if (!is.null(req$schema)) list(name = req$schema_name, schema = req$schema)
  # Only an HTTP client puts the extra body fields on the request; a handler
  # is never given them.
  extra <- if (!inherits(client, c("gr_backend_client", "gr_mock_client", "gr_replay_client"))) {
    merge_body(client$extra_body %||% list(), req$extra)
  }
  framing <- .gr_message_overhead * length(req$messages) + .gr_reply_overhead
  margin <- as_num1(hr_options("safety_margin"), 0.1)
  ceiling((counted + framing + json_tokens(schema) + as_num1(tool_tokens, 0) +
             json_tokens(extra)) * (1 + max(margin, 0)))
}

#' The tokens of `x` written as JSON, as a request body carries it; 0 for
#' NULL or an empty list.
#' @noRd
json_token_count <- function(x, model) {
  if (is.null(x) || (is.list(x) && !length(x))) return(0L)
  json <- part_json(x)
  as.integer(sum(hr_count_tokens(as.character(json), model = model)))
}

#' A part of a request as JSON, to count its tokens or to hash it.
#' @noRd
part_json <- function(x) {
  if (has_json_integer(x)) return(with_json_integers(x, part_json))
  jsonlite::toJSON(label_utf8_deep(x), auto_unbox = TRUE, digits = NA, null = "null", na = "null")
}

#' The tokens of a request's tool definitions, which a provider bills as
#' prompt and which take room in the context window: counted as the JSON a
#' request body carries. 0 without tools.
#'
#' The form counted is the Chat Completions one, which wraps each definition
#' the most, with the two things the Messages form can add to it: the empty
#' schema it writes for a tool without `parameters`, and the prompt-cache mark
#' messages_request_body() puts on the last tool when there is no system
#' prompt, counted in its longer, one-hour spelling. So the count is not below
#' the count of what any of the three bodies build_request_body() writes
#' sends, whichever client and cache setting the request goes out with.
#' @noRd
tool_definition_tokens <- function(tools, model) {
  if (!length(tools)) return(0L)
  defs <- lapply(tools, function(t) {
    schema <- t$parameters %||% list(type = "object",
                                     properties = stats::setNames(list(), character(0)))
    list(type = "function", `function` = list(name = t$name, description = t$description,
                                            parameters = schema))
  })
  defs[[length(defs)]]$cache_control <- list(type = "ephemeral", ttl = "1h")
  json_token_count(defs, model)
}

#' The tokens a prepared request is billed as prompt, for a reply whose
#' provider reported no input count: the message text and the tool
#' definitions, and with `schema = TRUE` the output schema, each sent with
#' the request. `params$prompt_tokens` alone is the message text, which left
#' the definitions out of every estimated input of a tool loop.
#'
#' An HTTP request counts the schema, which its body carries. A handler's
#' does not: what a handler does with the schema is its own business, and
#' its input stays the figure every recorded run of a schema call has.
#' @noRd
request_sent_tokens <- function(req, schema = FALSE) {
  schema <- if (isTRUE(schema) && !is.null(req$schema)) {
    list(name = req$schema_name, schema = req$schema)
  }
  tool_tokens <- req[["tool_tokens", exact = TRUE]] %||%
    tool_definition_tokens(req$tools, req$model)
  as.integer(ceiling(as_num1(req$params$prompt_tokens, 0) + as_num1(tool_tokens, 0) +
                       json_token_count(schema, req$model)))
}

#' What a reply's output is counted from when no output count was reported:
#' its text and, for each tool call, the name and arguments the model wrote.
#' A reply that only asks for tools has no text.
#' @noRd
reply_counted_text <- function(text, calls) {
  text <- as_chr1(text)
  if (!length(calls)) return(text)
  one <- function(cl) paste(as_chr1(cl$name, ""), as_chr1(cl$arguments, ""))
  paste(c(text, vapply(calls, one, character(1))), collapse = "\n")
}

#' The prompt-side tokens of a prepared request that the output cap is held
#' clear of in the context window: the message text and the tool definitions.
#' @noRd
request_window_tokens <- function(req) {
  as_num1(req$params$prompt_tokens, 0) + as_num1(req[["tool_tokens", exact = TRUE]], 0)
}

# Tokens a chat provider adds to each message for its role and delimiters, and
# to prime the reply. OpenAI documents 3 and 3 for its chat models; one more
# per message covers a `name` field.
.gr_message_overhead <- 4
.gr_reply_overhead <- 3

#' The output cap a call is made with: the one asked for, or the model's, held
#' to the model's limit and to what the context window leaves after the prompt.
#' Zero or less when the prompt leaves no room. `prompt_tokens` is everything
#' the cap is held clear of: model_call() passes the message text plus the
#' tool definitions (tool_definition_tokens()).
#' @noRd
call_cap <- function(max_output, info, prompt_tokens) {
  cap <- as.integer(clamp(max_output %||% info$max_output, 1, info$max_output))
  headroom <- info$context_window - prompt_tokens - 32L
  if (headroom < cap) cap <- as.integer(max(headroom, 0L))
  cap
}

#' The temperature a request carries: the one asked for or the session
#' default, and none for a model that does not take one.
#' @noRd
call_temperature <- function(temperature, info) {
  temperature <- temperature %||% hr_options("temperature")
  if (!model_takes_temperature(info)) NULL else temperature
}

#' Warn, once a session for each model, that a temperature the caller gave
#' was not sent because the model is registered as taking none.
#'
#' Only for a temperature given in the call: the session default
#' (`hr_options("temperature")`) is dropped quietly, as it always was, since
#' it is set for every model at once. The condition has class
#' `hr_temperature_dropped`, so a caller that asks for a temperature "where
#' the model takes one" can muffle it.
#' @noRd
temperature_dropped_warn <- function(model, temperature) {
  model <- as_chr1(model, "")
  if (!temperature_dropped_first(model)) return(invisible(FALSE))
  msg <- sprintf(paste0(
    "temperature = %s was not sent to model '%s': it is registered with ",
    "supports_temperature = FALSE, so its requests carry no temperature and the reply is ",
    "sampled at the provider's default. If the model does take one, register it with ",
    "hr_register_model(\"%s\", supports_temperature = TRUE). Shown once per model this ",
    "session."), format(as_num1(temperature, NA_real_)), model, model)
  gr_warn(msg, class = "hr_temperature_dropped", model = model)
  invisible(TRUE)
}

#' Whether this is the first dropped-temperature warning for a model this
#' session, noting that it is given now.
#' @noRd
temperature_dropped_first <- function(model) {
  seen <- hr_state$temperature_dropped_warned %||% character(0)
  if (model %in% seen) return(FALSE)
  hr_state$temperature_dropped_warned <- c(seen, model)
  TRUE
}

#' Evaluate a call of the package's own that asks for a temperature, without
#' the warning about a temperature that was dropped.
#'
#' Steps of the package that fix `temperature = 0` (the entailment check, the
#' study design step, the synthesis repair) ask for it "where the model takes
#' one". The person never set that temperature, so a warning about it would
#' tell them nothing they can act on. Only the class `hr_temperature_dropped`
#' is muffled; every other warning passes. The once per model record is put
#' back as it was for the model, so a later `hr_call()` in which the person
#' gives a temperature for the same model still warns.
#' @noRd
quiet_temperature_drop <- function(expr) {
  withCallingHandlers(expr, hr_temperature_dropped = function(w) {
    model <- as_chr1(w$model, "")
    hr_state$temperature_dropped_warned <-
      setdiff(hr_state$temperature_dropped_warned %||% character(0), model)
    invokeRestart("muffleWarning")
  })
}

#' The harnessr-replay-v2 key of a prepared request, for `model` at `effort`.
#'
#' The temperature is resolved under `model`'s profile, as a call that asked
#' for it would have been (replay_lookup() also tries the recording's other
#' models). `sent_effort = TRUE` is for an effort this session's registry would
#' not send but the recording may have: a model that was sent an effort was a
#' reasoning model there, and so was sent no temperature.
#'
#' The cap is the one the call asked for, before it is held to the model's
#' limit and context window. Those come from the model's profile, which can
#' differ between the session that recorded a run and the one replaying it
#' (a gateway model registered in one and not the other), and the model id is
#' already in the key.
#' @noRd
request_replay_key <- function(req, model, effort, sent_effort = FALSE) {
  info <- if (identical(model, req$model)) req$info
          else tryCatch(suppressWarnings(hr_model_info(model)), error = function(e) NULL)
  if (is.null(info)) return(NA_character_)
  temperature <- if (isTRUE(sent_effort)) NULL else call_temperature(req$temperature, info)
  replay_key(req$messages, model, effort, temperature = temperature, max_output = req$asked_cap,
             schema = req$schema, schema_name = req$schema_name, tools = req$tools,
             extra = req$extra)
}

#' The address a prepared request goes to.
#'
#' An internal S3 generic over the client's class. `req` is the request
#' model_call() prepared: `messages`, `model`, `max_output`, `temperature`,
#' `schema`, `schema_name`, `info` (the model profile), `params` (what a
#' handler is given and the trace keeps), `label`, `extra` (top level body
#' fields), `accept` and `effort_map` (the effort setting before it was
#' resolved for this label).
#'
#' The methods are registered in NAMESPACE, as S3 methods should be, so the
#' generics dispatch the same way wherever they are called from. None of them
#' is exported.
#'
#' Order matters. A replay client never reaches the network at all, so it has
#' its own method. Every other client goes through the `gr_client` method,
#' which consults an attached cache before the request is issued and writes it
#' only after the request succeeds; client_send() then issues the request for
#' that client's class. A failure is a property of the moment, not of the
#' request, and caching one would make a transient blip permanent. `accept`,
#' when given, is the caller's test of a usable reply (see model_call()).
#' @rawNamespace S3method(client_dispatch, gr_replay_client)
#' @rawNamespace S3method(client_dispatch, gr_client)
#' @rawNamespace S3method(client_send, gr_client)
#' @rawNamespace S3method(client_send, gr_backend_client)
#' @rawNamespace S3method(client_send, gr_mock_client)
#' @rawNamespace S3method(client_sends_effort, gr_client)
#' @rawNamespace S3method(client_sends_effort, gr_ellmer_client)
#' @rawNamespace S3method(client_sent_params, gr_client)
#' @rawNamespace S3method(client_sent_params, gr_backend_client)
#' @rawNamespace S3method(client_sent_params, gr_mock_client)
#' @rawNamespace S3method(client_sent_params, gr_replay_client)
#' @noRd
client_dispatch <- function(client, req) UseMethod("client_dispatch")

#' @noRd
client_dispatch.gr_replay_client <- function(client, req) {
  refusal <- if (is.function(req$admit)) req$admit()
  if (!is.null(refusal)) return(refused_result(refusal, req$model))
  if (!is.function(req$admit_write)) return(replay_lookup(client, req))
  missed <- length(client$.idx$misses)
  # The recording was stopped at a request held to an assumed cache-write
  # rate, and does not say which of its requests were. One it has a reply to
  # was let through; one it has none to may be the one that was refused.
  res <- tryCatch(replay_lookup(client, req), gr_replay_miss = identity,
                  hr_replay_exhausted = identity)
  # Without `strict` a miss is a result, and shows in the count alone.
  if (inherits(res, "error") || length(client$.idx$misses) > missed) {
    refusal <- req$admit_write()
    if (!is.null(refusal)) {
      client$.idx$misses <- utils::head(client$.idx$misses, missed)
      return(refused_result(refusal, req$model))
    }
    if (inherits(res, "error")) stop(res)
  }
  res
}

#' @noRd
client_dispatch.gr_client <- function(client, req) {
  # Resolved BEFORE the key, not after. `temperature` arrives NULL whenever the
  # caller did not name one, and build_request_body() then filled it from
  # hr_options("temperature"), after cache_key() had already hashed the NULL.
  # So two runs that sent different temperatures to the API computed the same
  # key: a temperature sweep through one cache directory explored nothing and
  # reported the first sample's answer for every setting. The reasoning-model
  # drop moves here for the mirror-image reason: the body does not carry a
  # temperature for those models, so the key must not vary with one.
  temperature <- call_temperature(req$temperature, req$info)
  req["temperature"] <- list(temperature)
  # The Messages API is sent no temperature (messages_request_body()), so
  # two Messages requests that differ only by one are the same request, and
  # share a cache entry. Other APIs key as before.
  key_temperature <- if (!identical(client$api, "messages")) temperature

  accept <- req$accept
  cache <- client$.cache
  key <- NULL
  usable <- function(r) is.null(accept) || isTRUE(tryCatch(accept(r$text), error = function(e) FALSE))
  if (inherits(cache, "gr_cache")) {
    draw <- as_int1(req$draw_index, 0L)
    key <- cache_key(client, req$messages, req$model, req$max_output, key_temperature,
                     req$schema, req$schema_name, req$extra, effort = req$params$effort,
                     draw_index = draw, tools = req$tools)
    # The key this request had before harnessr-cache-v3, for an entry written
    # then. Only for draw 0: there were no draws, so every old entry is one.
    # A function, so the second hash is paid only when the new key misses.
    # Never for a request with tools: the old key did not see them, so it
    # would hand such a request the reply to the same text without them.
    legacy <- if (draw == 0L && !request_has_tools(req$messages, req$tools)) function() {
      legacy_cache_key_v2(client, req$messages, req$model, req$max_output, key_temperature,
                          req$schema, req$schema_name, req$extra, effort = req$params$effort)
    }
    hit <- cache_get(cache, key, legacy)
    if (!is.null(hit) && (!usable(hit) || isTRUE(hit$incomplete))) {
      # Stored before the caller's test existed, or before a reply that is
      # not whole was kept out. Asked again, and written below under the new
      # key if the new reply passes.
      cache_unhit(cache, hit)
      hit <- NULL
    }
    if (!is.null(hit)) {
      attr(hit, "legacy_key") <- NULL
      # Nothing was sent for it this time.
      hit$attempts <- 0L
      return(hit)
    }
  }

  # Past the cache, so about to be sent. Under hr_options(offline_only) the
  # request is refused first: checked after the spending limit, a request to
  # an unpriced model warned that its price was unknown and was then refused
  # anyway. Then the spending limit and the unpriced rule are checked, and a
  # request either refuses is not sent.
  offline_refuse(client, req$model)
  refusal <- if (is.function(req$admit)) req$admit()
  if (!is.null(refusal)) return(refused_result(refusal, req$model))
  res <- client_send(client, req)
  # What the reply itself used, when an attempt before it was charged too
  # (client_send.gr_client()). The entry keeps the reply's own size: a later
  # hit has no lost attempt of its own to report.
  entry <- res
  if (!is.null(res[["reply_usage", exact = TRUE]])) {
    entry$usage <- res$reply_usage
    entry$reply_usage <- NULL
    res$reply_usage <- NULL
  }

  # A reply cut off at the cap, or ended early by a content filter or an
  # error (finish_incomplete()), is not stored either. It is an incomplete
  # answer, and caching it made the cut permanent: every later run replayed
  # the same half sentence instead of asking again.
  # Nor is a reply the caller has said it cannot use: a schema reply that does
  # not parse is as much a failure as a timeout.
  if (inherits(cache, "gr_cache") && isTRUE(res$ok) &&
      !isTRUE(res$incomplete) && usable(res)) {
    cache_put(cache, key, entry)
  }
  res
}

#' Issue one request that the cache did not answer.
#'
#' An internal S3 generic. `req` is the request client_dispatch() was given,
#' with `temperature` already resolved. The `gr_client` method is the HTTP
#' transport; the `gr_backend_client` method serves every client whose answer
#' comes from an R function (hr_mock_client(), hr_backend_client() and so
#' hr_ellmer_client()).
#' @noRd
client_send <- function(client, req) UseMethod("client_send")

#' Refuse a request that would reach a model while hr_options(offline_only)
#' is on. Mock and replay clients answer from R and are never refused.
#'
#' The option is set by hand or by a coding-agent run with an offline
#' client, so the message names the option, not the run.
#' @noRd
offline_refuse <- function(client, model = NULL) {
  if (!isTRUE(hr_options("offline_only"))) return(invisible(NULL))
  if (inherits(client, c("gr_mock_client", "gr_replay_client"))) return(invisible(NULL))
  model <- as_chr1(model %||% client$model, "")
  gr_abort(paste0("hr_options(offline_only = TRUE) is on, so a request",
                  if (nzchar(model)) sprintf(" to model '%s'", model),
                  " was refused before it was sent: while it is on, only mock, script and ",
                  "replay clients answer. A coding-agent run with an offline client turns it ",
                  "on, so a client inside the run cannot reach a model. To reach one, use a ",
                  "real client outside such a run, or set hr_options(offline_only = FALSE)."),
           class = c("hr_offline_only", "gr_bad_setting"))
}

#' @noRd
client_send.gr_client <- function(client, req) {
  offline_refuse(client, req$model)
  check_request_provider(client, req$model)
  # Retries are checked against the run's limits (retry_check()). A client
  # whose `gate_retries` field was set to FALSE by hand retries as before,
  # unchecked, so the earlier behaviour can be measured again.
  # The check rides on this copy of the client, not in a new argument, so
  # the call of http_call() keeps its three arguments.
  if (!identical(client[["gate_retries", exact = TRUE]], FALSE)) {
    client[[".admit_retry"]] <- req$admit_retry
  }
  client[[".time_left"]] <- req$time_left
  client[[".flight"]] <- req$flight
  body <- request_body(client, req)
  out <- http_call(client, request_url(client), body)
  # The model asked for, which pricing and the trace key on. The one the
  # provider says answered is kept apart, in `served_model`.
  out$model <- req$model
  # A reply without `usage` is counted here: the whole request as its input,
  # and the tool calls with the text as its output, as handler_result() does.
  sent_tokens <- request_sent_tokens(req, schema = TRUE)
  out$usage <- settle_usage(out$usage, sent_tokens,
                            reply_counted_text(out$text, out[["tool_calls", exact = TRUE]]))
  reply_usage <- out$usage
  # http_call() says how many attempts may have been billed that the usage
  # above does not stand for (a timeout before a good reply, each timeout
  # after the first of a call that failed). Each is charged one prompt here,
  # where the prompt's size is known, so a spending limit never sees less
  # than was sent. Part of the figure is then a local count, and the record
  # says so. Once charged nothing is owed, so the field is not passed on.
  owed <- as_int1(out$prompts_owed, 0L)
  if (!is.na(owed) && owed > 0L) {
    out$usage$input <- out$usage$input + owed * sent_tokens
    out$usage$provenance <- weaker_provenance(out$usage$provenance, local_provenance())
  }
  out$prompts_owed <- NULL
  # A reply that may have been written and billed but never came back is
  # charged at the output cap the request was sent with, the most it can have
  # cost.
  unread <- as_int1(out$outputs_owed, 0L)
  if (!is.na(unread) && unread > 0L) {
    out$usage$output <- out$usage$output + unread * request_output_cap(req, body_output_cap(body))
    out$usage$provenance <- weaker_provenance(out$usage$provenance, local_provenance())
  }
  out$outputs_owed <- NULL
  if (isTRUE(out$ok) && !identical(out$usage, reply_usage)) out$reply_usage <- reply_usage
  out
}

#' The output limit a request body carries, under whichever name its API uses.
#' @noRd
body_output_cap <- function(body) {
  body[["max_output_tokens", exact = TRUE]] %||%
    body[["max_completion_tokens", exact = TRUE]] %||% body[["max_tokens", exact = TRUE]]
}

#' The output cap a request goes out with, as whole tokens. `sent` is the cap
#' of the request as sent, which a field the caller added through
#' `extra_body` or `...` can have replaced; without it the cap is worked out
#' from what the call asked for.
#' @noRd
request_output_cap <- function(req, sent = NULL) {
  cap <- as_num1(sent, NA_real_)
  if (is.na(cap)) {
    cap <- as_num1(reasoning_output_cap(req$max_output, req$info, request_window_tokens(req)), 0)
  }
  if (is.finite(cap) && cap > 0) as.integer(min(cap, .Machine$integer.max)) else 0L
}

#' The seconds a run has left before its time limit, or NULL with no limit.
#' @noRd
run_time_left <- function(trace) {
  lim <- finite_limit(trace_governor(trace)$max_wall_clock_s)
  if (is.null(lim) || !inherits(trace, "gr_trace") || !inherits(trace$started, "POSIXct")) {
    return(NULL)
  }
  max(0, lim - as.numeric(difftime(Sys.time(), trace$started, units = "secs")))
}

#' Record a request an interrupt cut off, at the most it can have cost: its
#' prompt and a reply at the output cap, for each attempt that may have been
#' billed. Nothing is recorded when nothing had been sent, so an interrupt
#' during a cache lookup adds no step.
#' @noRd
record_interrupted <- function(trace, client, req, params, label, messages, sent, started, rkey) {
  n <- as_int1(req$flight$owed, 0L) + isTRUE(req$flight$open)
  if (n < 1L) return(invisible(NULL))
  # Not twice, should the interrupt be signalled again on its way out.
  req$flight$open <- FALSE
  req$flight$owed <- 0L
  res <- gr_result(FALSE, model = req$model, usage = interrupted_usage(req, sent, n),
                   attempts = n, error = paste0(
    "The request was interrupted. It may have been billed, so it is counted at its prompt and ",
    "its full output cap."))
  ended <- Sys.time()
  tryCatch(trace_record(trace, label, messages, res, params,
                        seconds = as.numeric(difftime(ended, started, units = "secs")),
                        sent = sent, started = started, ended = ended, replay_key = rkey),
           error = function(e) NULL)
  invisible(NULL)
}

#' The most `n` attempts of a request can have used: its prompt and a reply at
#' the output cap for each.
#' @noRd
interrupted_usage <- function(req, sent, n) {
  cap <- request_output_cap(req, if (is.list(sent)) sent$max_output)
  usage_record(n * request_sent_tokens(req, schema = TRUE), n * cap, local_provenance())
}

#' The body an HTTP client sends for a prepared request.
#'
#' One function for the request and for the record of it (client_sent_params()),
#' so the two cannot drift apart.
#' @noRd
request_body <- function(client, req) {
  info <- req$info
  build_request_body(client, req$messages, req$model,
                     reasoning_output_cap(req$max_output, info, request_window_tokens(req)),
                     req$temperature, req$schema, req$schema_name, info, req$extra,
                     effort = req$params$effort, tools = req$tools)
}

#' @noRd
request_url <- function(client) {
  paste0(client$base_url,
         if (identical(client$api, "responses")) "/responses"
         else if (identical(client$api, "messages")) "/messages" else "/chat/completions")
}

#' What a request carries once every default is resolved.
#'
#' An internal S3 generic. The trace used to record the caller's values: a
#' temperature left NULL that the request filled from hr_options(), and the cap
#' the caller asked for where a reasoning model was sent a larger one. This is
#' read from the request itself: for the HTTP client from the body
#' request_body() builds, for a closure client from the params its handler is
#' given. A schema and the extra body fields are kept as hashes of their JSON,
#' since the trace already holds enough to rebuild neither and both can be
#' large. `NA` marks a field the request does not carry.
#' @noRd
client_sent_params <- function(client, req) UseMethod("client_sent_params")

#' @noRd
client_sent_params.gr_client <- function(client, req) {
  body <- request_body(client, req)
  responses <- identical(client$api, "responses")
  oc <- body[["output_config", exact = TRUE]]
  schema <- if (responses) body[["text", exact = TRUE]][["format", exact = TRUE]]
            else if (identical(client$api, "messages")) {
              if (is.list(oc) && is.list(oc[["format", exact = TRUE]])) {
                c(list(name = req$schema_name %||% "result"), oc[["format", exact = TRUE]])
              }
            }
            else body[["response_format", exact = TRUE]][["json_schema", exact = TRUE]]
  effort <- if (responses) body[["reasoning", exact = TRUE]][["effort", exact = TRUE]]
            else if (identical(client$api, "messages")) {
              if (is.list(oc)) oc[["effort", exact = TRUE]]
            }
            else body[["reasoning_effort", exact = TRUE]]
  cap <- body_output_cap(body)
  extra <- merge_body(client$extra_body %||% list(), req$extra)
  out <- sent_params(model = body[["model", exact = TRUE]], api = client$api,
                     base_url = client$base_url, max_output = cap,
                     temperature = body[["temperature", exact = TRUE]], effort = effort,
                     schema_name = if (is.list(schema)) schema[["name", exact = TRUE]],
                     schema = if (is.list(schema)) schema[["schema", exact = TRUE]], extra = extra)
  # The hash does not say whose the fields are, and a replay has to know: see
  # replay_order_plain().
  if (length(extra) && !length(req$extra)) out$extra_body_from <- "client"
  out
}

#' @noRd
client_sent_params.gr_backend_client <- function(client, req) {
  # The handler is given `params` and the messages, nothing else: no extra
  # body fields reach it. Its temperature is resolved as an HTTP request's
  # is (model_call()), so this is what the handler was given.
  p <- req$params
  sent_params(model = p$model, api = client$api, base_url = client$base_url,
              max_output = p$max_output, temperature = p$temperature, effort = p$effort,
              schema_name = if (!is.null(p$schema)) p$schema_name, schema = req$schema,
              extra = NULL)
}

#' @noRd
client_sent_params.gr_mock_client <- client_sent_params.gr_backend_client

#' @noRd
client_sent_params.gr_replay_client <- function(client, req) NULL

#' The record client_sent_params() returns, with a fixed set of fields. The
#' address is kept without its credentials: the record goes into the trace.
#' @noRd
sent_params <- function(model, api, base_url, max_output, temperature, effort, schema_name,
                        schema, extra) {
  list(model = as_chr1(model, NA_character_),
       api = as_chr1(api, NA_character_),
       base_url = stored_url(as_chr1(base_url, NA_character_)),
       max_output = as_int1(max_output, NA_integer_),
       temperature = as_num1(temperature, NA_real_),
       effort = as_chr1(effort, NA_character_),
       schema_name = as_chr1(schema_name, NA_character_),
       schema_hash = json_sha256(schema),
       extra_body_hash = json_sha256(extra))
}

#' SHA-256 of a value's JSON, or NA for nothing.
#'
#' The JSON is written as the request body is (auto_unbox, every digit), so
#' the hash of a schema recorded here is the hash of the schema the body held.
#' @noRd
json_sha256 <- function(x) {
  if (is.null(x) || (is.list(x) && !length(x))) return(NA_character_)
  json <- part_json(x)
  digest::digest(charToRaw(enc2utf8(as.character(json))), algo = "sha256", serialize = FALSE)
}

#' Run a closure client's handler and normalise whatever it returned.
#'
#' One method for the mock and the backend, deliberately: a backend is a
#' stranger's function, and every caller downstream relies on invariants it has
#' never heard of. Sharing `handler_result()` is what stops the two paths from
#' drifting. The mock's method is this same function, and an ellmer client is a
#' backend client, so it gets it by inheritance.
#' @noRd
client_send.gr_backend_client <- function(client, req) {
  offline_refuse(client, req$model)
  params <- req$params
  if (is.environment(req$flight)) req$flight$open <- TRUE
  out <- tryCatch(client$handler(req$messages, params), error = function(e) e)
  # The input a handler does not report is the request's: its tool
  # definitions with the message text.
  res <- handler_result(out, req$model, request_sent_tokens(req))
  if (is.na(res$attempts)) res$attempts <- 1L
  client$.log$calls <- c(client$.log$calls, list(list(messages = req$messages, params = params,
                                                      result = res, label = req$label)))
  res
}

#' @noRd
client_send.gr_mock_client <- client_send.gr_backend_client

#' Whether a client puts the call's reasoning effort on the request it sends.
#'
#' An internal S3 generic. An ellmer chat is handed the effort only so that it
#' can say it does not send it; model_call() then traces it as `unsent_effort`.
#' @noRd
client_sends_effort <- function(client) UseMethod("client_sends_effort")

#' @noRd
client_sends_effort.gr_client <- function(client) TRUE

#' @noRd
client_sends_effort.gr_ellmer_client <- function(client) FALSE

#' The output cap a request to a reasoning model is sent with.
#'
#' On the Responses API `max_output_tokens`, and on Chat Completions
#' `max_completion_tokens`, bound the reasoning tokens as well as the reply, and
#' a reasoning model at its default effort can spend a few hundred to a couple
#' of thousand of them before it writes a word. The package's short structured
#' calls ask for 90 to 200 tokens (a chunk's context line, a relevance score, a
#' conflict resolution), so on the default model all of the cap could go on
#' reasoning: the reply came back "incomplete" with no text, context headers
#' were silently dropped and rerank reported that the endpoint might not
#' support JSON schema. Every one of those calls was billed. Such a request is sent
#' with room for the reasoning (at least `hr_options("reasoning_floor")` tokens,
#' 2048 by default, within
#' the model's limit and what the context window leaves after the prompt). A cap
#' at or above that is sent as it is. Only the HTTP request changes: the cache
#' key, the trace and a mock or backend handler see the cap the caller asked
#' for.
#' @noRd
reasoning_output_cap <- function(max_output, info, prompt_tokens) {
  max_output <- as.integer(max_output)
  floor_cap <- reasoning_floor()
  if (!isTRUE(info$reasoning) || max_output >= floor_cap) return(max_output)
  room <- min(as_num1(info$max_output, floor_cap),
              as_num1(info$context_window, 0) - as_num1(prompt_tokens, 0) - 32)
  as.integer(max(max_output, min(floor_cap, room)))
}

#' The least output cap a reasoning model is sent: `hr_options("reasoning_floor")`,
#' 2048 unless set; see reasoning_output_cap().
#' @noRd
reasoning_floor <- function() as_num1(hr_options("reasoning_floor"), 2048)

#' Token usage the trace can trust.
#'
#' Unknown is not zero. When the provider's figure for a call is missing or not
#' a number, count locally instead: the prompt was measured before it was sent
#' and the reply is in hand. This package's tokenizer is deliberately biased to
#' over-count, so the substitute errs towards charging too much rather than too
#' little. `ellmer_usage()` follows the same rule, and it now covers the HTTP
#' path and a handler-built result that left `usage` out. A figure the
#' provider did report is kept as reported, including a genuine zero.
#'
#' The record says which it is (see usage_record()), and keeps the reasoning
#' and cached-input counts the provider reported. Both are parts of `output`
#' and `input`, not additions to them.
#' @noRd
settle_usage <- function(usage, prompt_tokens, text) {
  num <- function(v) {
    v <- suppressWarnings(as.numeric(int64_numbers(v)))
    if (length(v) != 1L || is.na(v) || !is.finite(v) || v < 0) NA_integer_ else as.integer(v)
  }
  get <- function(nm) if (is.list(usage)) usage[[nm, exact = TRUE]] else NULL
  inp <- num(get("input"))
  out <- num(get("output"))
  given <- as_chr1(get("provenance"), NA_character_)
  if (!given %in% .gr_usage_provenance) given <- "reported"
  prov <- if (is.na(inp) || is.na(out)) weaker_provenance(given, local_provenance()) else given
  usage_record(input  = if (is.na(inp)) as_int1(prompt_tokens, 0L) else inp,
               output = if (is.na(out)) sum(hr_count_tokens(as_chr1(text))) else out,
               provenance = prov,
               reasoning = num(get("reasoning")), cached_input = num(get("cached_input")),
               cache_write = num(get("cache_write")),
               convention = as_chr1(get("convention"), NA_character_))
}

#' Where a usage figure came from, from most to least exact: the provider
#' reported it, it was counted locally with the model's own tokenizer, or it
#' was estimated by a heuristic one.
#' @noRd
.gr_usage_provenance <- c("reported", "counted", "estimated")

#' @noRd
weaker_provenance <- function(a, b) {
  .gr_usage_provenance[max(match(c(a, b), .gr_usage_provenance), na.rm = TRUE)]
}

#' What a count made here is: "counted" with tiktoken, which encodes as the
#' OpenAI models do, and "estimated" with any other tokenizer, a function
#' registered under that name included.
#' @noRd
local_provenance <- function() {
  own <- is.null(hr_state$tokenizers[["tiktoken", exact = TRUE]])
  if (own && identical(hr_options("tokenizer"), "tiktoken")) "counted" else "estimated"
}

#' One usage record, its fields always in this order.
#'
#' `reasoning` and `cached_input` are present only when the provider reported
#' them, so a reply without them keeps the shape it always had. `provenance`
#' is one of .gr_usage_provenance, or NA for a record written before it was
#' kept (an old cache entry or recording).
#' @noRd
usage_record <- function(input, output, provenance = NA_character_,
                         reasoning = NA_integer_, cached_input = NA_integer_,
                         cache_write = NA_integer_, convention = NA_character_) {
  u <- list(input = input, output = output)
  if (!is.na(as_int1(reasoning, NA_integer_))) u$reasoning <- as_int1(reasoning)
  if (!is.na(as_int1(cached_input, NA_integer_))) u$cached_input <- as_int1(cached_input)
  if (!is.na(as_int1(cache_write, NA_integer_))) u$cache_write <- as_int1(cache_write)
  # How the provider reported the cache, when it was not the usual way: kept
  # only then, so a reply reported as usual records what it always did.
  if (!is.na(as_chr1(convention, NA_character_))) u$convention <- as_chr1(convention)
  u$provenance <- as_chr1(provenance, NA_character_)
  u
}

#' Turn whatever a handler returned into a lawful `gr_result`.
#' @noRd
handler_result <- function(out, model, prompt_tokens) {
  if (inherits(out, "gr_result")) {
    # Re-normalise: a hand-built gr_result from a user handler can violate the
    # character(1) contract that every caller downstream relies on.
    txt <- repair_utf8(as_chr1(out$text))
    # gr_result()'s default usage is 0 in and 0 out with no provenance. On a
    # reply that has text, that is a handler that said nothing about tokens,
    # not a provider that reported none, so it is counted here instead.
    usage <- out$usage
    calls <- out[["tool_calls", exact = TRUE]]
    # A reply that only asks for tools has no text; its arguments are what the
    # model wrote, and are counted as its output when the handler says nothing.
    counted <- reply_counted_text(txt, calls)
    # A reply with neither text nor calls is no answer, whoever built it: the
    # rule a handler's "" is held to below.
    if (isTRUE(out$ok) && !length(calls) && !nzchar(trimws(txt))) {
      out$ok <- FALSE
      txt <- ""
      if (is.null(out$error)) out$error <- "empty completion"
      if (is.na(as_chr1(out$finish_reason, NA_character_))) out$finish_reason <- "empty"
    }
    if (is.list(usage) && is.null(usage$provenance) && nzchar(counted) &&
        identical(as_int1(usage$input, NA_integer_), 0L) &&
        identical(as_int1(usage$output, NA_integer_), 0L)) {
      usage <- NULL
    }
    res <- gr_result(out$ok, text = txt, error = out$error,
                     status = out$status %||% NA_integer_,
                     usage = settle_usage(usage, prompt_tokens, counted),
                     # A result built with gr_result() and no `model` carries
                     # NA, not NULL, so `%||%` kept it: the trace then priced
                     # the call as model "unknown" and added nothing to
                     # spent_usd, however many tokens it reported.
                     model = if (nzchar(as_chr1(out$model, ""))) as_chr1(out$model) else model,
                     finish_reason = out$finish_reason %||% NA_character_,
                     retryable = isTRUE(out$retryable), raw = out$raw,
                     cached = isTRUE(out$cached),
                     served_model = out[["served_model", exact = TRUE]] %||% NA_character_,
                     response_id = out[["response_id", exact = TRUE]] %||% NA_character_,
                     fingerprint = out[["fingerprint", exact = TRUE]] %||% NA_character_,
                     attempts = out[["attempts", exact = TRUE]] %||% NA_integer_,
                     tool_calls = calls, thinking = out[["thinking", exact = TRUE]])
    # A handler that knows its failure is a context overflow says so, and
    # the mark is kept for is_context_overflow().
    if (!res$ok && overflow_marked(out)) res$error_class <- "hr_context_overflow"
    return(res)
  }
  if (inherits(out, "condition")) {
    # The handler was handed the prompt and then raised. Whether a provider
    # billed it first is not knowable from here, and for ellmer it usually did:
    # chat_structured() raises when it cannot parse the JSON the model sent
    # back, after the paid round trip. Recording 0 tokens made that spend
    # invisible to max_cost_usd, so the prompt is charged. That direction keeps
    # a spending limit honest, as settle_usage() does. The reply's
    # tokens are unknown and not charged. (The ellmer adapter no longer raises
    # for a reply it could not read: it returns the failure with the tokens
    # ellmer recorded for the turn, and raises only when there was no turn.)
    res <- gr_result(FALSE, error = repair_utf8(conditionMessage(out)), model = model,
                     usage = usage_record(as_int1(prompt_tokens, 0L), 0L, local_provenance()))
    if (overflow_marked(out)) res$error_class <- "hr_context_overflow"
    return(res)
  }
  {
    # A handler that returns "" is the mock's version of the API returning
    # `content: null`: a refusal, a content filter, a tool-call response. The
    # real client reports that as ok = FALSE, and `gr_result`'s documented
    # invariant says so. Reporting it as a successful empty answer here made
    # the mock disagree with production on the one case readers most need to
    # handle, and made the invariant untestable offline.
    txt <- repair_utf8(as_chr1(out))
    if (!nzchar(trimws(txt))) {
      gr_result(FALSE, text = "", error = "empty completion", model = model,
                finish_reason = "empty",
                usage = usage_record(prompt_tokens, 0L, local_provenance()))
    } else {
      gr_result(TRUE, text = txt, model = model,
                usage = usage_record(prompt_tokens, sum(hr_count_tokens(txt)),
                                     local_provenance()))
    }
  }
}

#' Call a model and parse a JSON-schema response into a list
#'
#' A reply is usable only if it parses to an object that meets `schema` (see
#' json_reply()); one that does not comes back with `ok = FALSE` and the
#' reason in `problem`, and is not cached. `own_scalars` is for a caller that
#' reads each scalar value itself (see schema_problem()).
#' @noRd
gr_call_json <- function(client, messages, schema, schema_name = "result",
                         allow_empty = FALSE, own_scalars = FALSE, ...) {
  # The same test decides what is cached, so a reply this function would call
  # a failure is never stored as a success (see model_call()).
  read <- function(txt) json_reply(txt, body_values(schema), allow_empty, own_scalars)
  accept <- function(txt) read(txt)$ok
  # hr_call()'s own arguments, so `...` is matched exactly as it was.
  send <- function(client, messages, model = NULL, max_output = NULL, temperature = NULL,
                   schema = NULL, schema_name = "result", trace = NULL, label = "call", ...,
                   effort = NULL, draw_index = 0L, closing = FALSE) {
    plain_args(skip = "schema")
    model_call(client, messages, model = model, max_output = max_output,
               temperature = check_temperature(temperature), schema = schema,
               schema_name = schema_name,
               trace = trace, label = label, extra = list(...), accept = accept,
               effort = effort, draw_index = check_draw_index(draw_index),
               closing = check_closing(closing))
  }
  res <- send(client, messages, schema = schema, schema_name = schema_name, ...)
  if (!res$ok) return(list(ok = FALSE, value = NULL, result = res, problem = NULL))
  out <- read(res$text)
  # Under an escalation policy a reply that is not the JSON asked for is a
  # trigger for the next stage.
  a <- list(...)
  if (!out$ok && inherits(a[["effort", exact = TRUE]], "hr_effort_escalate")) {
    hr_effort_event(a[["trace", exact = TRUE]],
                    if (identical(out$problem, "not JSON")) "parse_failure" else "schema_failure",
                    label = as_chr1(a[["label", exact = TRUE]], "call"))
  }
  list(ok = out$ok, value = out$value, result = res, problem = out$problem)
}
