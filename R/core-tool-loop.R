# core-tool-loop.R: a small loop that lets a model call read-only tools.
#
# The core returns a model's tool calls and never runs them (see
# core-transport-tools.R); the coding agent runs its own, under its policy
# and sandbox. Reading a document with tools needs less than that: tools
# that only read, a few steps, and caps. hr_tool_loop() offers the tools,
# runs each call the model makes, hands the result back, and stops when the
# model answers or a cap is reached. It runs only tools marked read-only: a
# tool that may change anything belongs to a run with a sandbox and a
# policy, which this loop does not have.

#' A tool with the function that runs it
#'
#' `hr_tool_fn()` pairs a tool definition with the R function that answers
#' a call to it, for [hr_tool_loop()]. The function takes the call's
#' arguments as a named list and returns text for the model; an error it
#' raises is handed back to the model as the call's result, not raised.
#'
#' @param tool The tool's definition, from [hr_tool()].
#' @param fn A function of one argument, the call's arguments as a named
#'   list, that returns a string. A whole number that R's numbers cannot hold
#'   exactly, such as an id of 17 digits or more, comes as text with every
#'   digit the model wrote, and so does an array with one in it.
#' @param read_only Whether the tool only reads. [hr_tool_loop()] refuses a
#'   tool that is not. `TRUE` by default; say `FALSE` for a tool that writes
#'   files, runs commands or sends anything, so that no loop runs it.
#' @return An object of class `hr_tool_fn`: a list with `tool`, `fn` and
#'   `read_only`.
#' @seealso [hr_tool_loop()], [hr_tool()],
#'   `vignette("core")`, section "Tool calls"
#' @family harness
#' @export
#' @examples
#' hr_tool_fn(hr_tool("clock", "The current time."), function(args) format(Sys.time()))
hr_tool_fn <- function(tool, fn, read_only = TRUE) {
  if (!inherits(tool, "hr_tool")) {
    gr_abort("`tool` must be a tool definition from hr_tool().", class = "gr_bad_setting")
  }
  if (!is.function(fn) || length(formals(fn)) < 1L) {
    gr_abort("`fn` must be a function of the call's arguments.", class = "gr_bad_setting")
  }
  if (!is.logical(read_only) || length(read_only) != 1L || is.na(read_only)) {
    gr_abort("`read_only` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  structure(list(tool = tool, fn = fn, read_only = read_only), class = "hr_tool_fn")
}

#' @export
print.hr_tool_fn <- function(x, ...) {
  cat(sprintf("<hr_tool_fn> %s%s\n", x$tool$name, if (x$read_only) " (read-only)" else ""))
  invisible(x)
}

#' Let a model call read-only tools until it answers
#'
#' `hr_tool_loop()` sends `messages` with the tools offered, runs each tool
#' call the reply asks for, adds the results to the conversation and asks
#' again, until the model replies without a tool call or a cap is reached.
#' It is the small loop a reader or a check needs; the coding agent has its
#' own, with a sandbox and a policy.
#'
#' Only read-only tools run here: a tool made with `read_only = FALSE` is
#' refused with an error of class `gr_bad_setting` before anything is sent.
#' A call to a tool that was not offered, a call whose arguments are not a
#' JSON object, and a tool that raises an error each get their error as the
#' call's result, so the model can correct itself; none of them stops the
#' loop. A result longer than `max_result_chars` is cut, and says so. A
#' result with bytes that are not valid UTF-8 is converted before it is
#' handed back.
#'
#' Three caps stop the loop, each on by default: `max_steps` model requests,
#' `max_usd` US dollars and `max_tokens` tokens, counted from when the loop
#' starts. The dollar cap needs a registered price (see `max_usd`).
#' The dollar and token caps are added to the trace's governor while
#' the loop runs, so a request that would pass them is refused before it is
#' sent, and the trace records the refusal as for any request; the loop then
#' stops. The trace's other limits hold as well: those of its governor, or
#' on a trace without one the session's, from [hr_options()], as they are
#' when the loop starts. For a loop held only by its own caps, give it a
#' trace whose governor sets the others to `Inf`. Each tool call is recorded
#' as a `"tool"` event and a cap reached as a `"cap"` event (see
#' [hr_trace_event()]).
#'
#' @param client A client.
#' @param messages The conversation to start from: a list of messages with
#'   `role` and `content`.
#' @param tools A list of tools from [hr_tool_fn()], or one tool.
#' @param model The model, or `NULL` for the client's.
#' @param max_steps The most model requests the loop makes.
#' @param max_usd The most the loop may spend, in US dollars. It holds only for
#'   a model with a registered price. The built-in models have none, so set the
#'   prices with [hr_register_model()] first. Without a price harnessr sends the
#'   requests, with a warning of class `hr_unpriced_model`, and the loop stops
#'   at `max_steps`, `max_tokens` or another limit of the trace. With
#'   `hr_options(allow_unpriced = FALSE)` it refuses them.
#' @param max_tokens The most tokens, prompt and reply, the loop may use.
#' @param max_output The output cap of each request, or `NULL` for the default.
#'   The dollar and token caps count every request at this cap before it is
#'   sent, so set it, for example to 2000. With `NULL`, a model with a large
#'   maximum output can pass `max_usd` on the first request, and the loop then
#'   stops with `"cost"` after 0 steps.
#' @param max_result_chars The longest tool result handed back to the model.
#' @param trace A `gr_trace` to record into, or `NULL` for a new one.
#' @param label The label of the requests; each is `<label>.<step>`.
#' @param effort Reasoning effort for every request of the loop, or `NULL`
#'   (the default) to send none; the same values as `effort` in [hr_call()],
#'   including a map named by label prefix, which matches `<label>.<step>`.
#' @param temperature The sampling temperature of every request of the loop,
#'   or `NULL` (the default) for the session's, as in [hr_call()], which also
#'   drops it for a model that takes none.
#' @param continue_cut Whether to ask once for the rest of a reply that was
#'   cut off at the output cap, and return the two joined. When the
#'   model calls tools before it is done, what it writes beside each call is
#'   part of the joined text. `FALSE` by default: the loop stops with
#'   `"cut_off"`.
#' @return A list of class `hr_tool_loop`:
#'   \describe{
#'     \item{`text`}{The model's last reply, `""` when it gave none. When
#'       `stop` names a cap or an error, that is what the model wrote beside
#'       its last tool call, not an answer.}
#'     \item{`stop`}{Why the loop ended: `"answered"`, `"cut_off"` (the
#'       reply ended at the output cap, or the provider ended it early, so
#'       `text` is not all of it),
#'       `"steps"`, `"cost"`,
#'       `"tokens"`, another limit of the trace's governor, or `"error"` when
#'       a request failed.}
#'     \item{`steps`}{The model requests made.}
#'     \item{`calls`}{A data frame with one row per tool call: `step`,
#'       `name`, `arguments` (as the model wrote them), `ok` and `chars` (of
#'       the result).}
#'     \item{`messages`}{The conversation as it ended.}
#'     \item{`error`}{The failed request's error, or `NA`.}
#'     \item{`trace`}{The trace.}
#'   }
#' @seealso [hr_tool_fn()], [hr_tool()], [hr_call()], [hr_governor()],
#'   `vignette("core")`, section "Tool calls"
#' @family harness
#' @export
#' @examples
#' add <- hr_tool_fn(
#'   hr_tool("add", "Add two numbers.",
#'           list(type = "object",
#'                properties = list(a = list(type = "number"), b = list(type = "number")),
#'                required = list("a", "b"))),
#'   function(args) as.character(args$a + args$b))
#' cl <- hr_script_client(list(
#'   list(reply = "", tool_calls = list(list(id = "c1", name = "add",
#'                                           arguments = '{"a": 2, "b": 3}'))),
#'   "The sum is 5."))
#' out <- hr_tool_loop(cl, list(list(role = "user", content = "What is 2 + 3?")), add,
#'                     model = "mock-model")
#' out$text
#' out$calls
hr_tool_loop <- function(client, messages, tools, model = NULL, max_steps = 8L, max_usd = 0.5,
                         max_tokens = 200000, max_output = NULL, max_result_chars = 8000L,
                         trace = NULL, label = "tool_loop", effort = NULL,
                         temperature = NULL, continue_cut = FALSE) {
  plain_args()
  if (!is.logical(continue_cut) || length(continue_cut) != 1L || is.na(continue_cut)) {
    gr_abort("`continue_cut` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  effort <- check_effort(effort)
  if (inherits(tools, "hr_tool_fn")) tools <- list(tools)
  if (!is.list(tools) || !length(tools) || !all(vapply(tools, inherits, logical(1), "hr_tool_fn"))) {
    gr_abort("`tools` must be a list of tools made with hr_tool_fn().", class = "gr_bad_setting")
  }
  writes <- vapply(tools, function(t) !isTRUE(t$read_only), logical(1))
  if (any(writes)) {
    gr_abort(sprintf(paste0("hr_tool_loop() runs read-only tools only; '%s' is not read-only. ",
                            "A tool that changes anything needs a sandbox and a policy."),
                     tools[[which(writes)[1]]]$tool$name),
             class = "gr_bad_setting")
  }
  defs <- check_tools(lapply(tools, `[[`, "tool"))
  handlers <- stats::setNames(lapply(tools, `[[`, "fn"),
                              vapply(defs, function(t) t$name, character(1)))
  check_count <- function(x, nm, whole = TRUE) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x <= 0 || !is.finite(x) ||
        (whole && x != round(x))) {
      gr_abort(sprintf("`%s` must be one positive, finite %s.", nm,
                       if (whole) "whole number" else "number"), class = "gr_bad_setting")
    }
    x
  }
  # Past the integer range a limit is held at the largest integer: as.integer()
  # would make it NA.
  max_steps <- as.integer(min(check_count(max_steps, "max_steps"), .Machine$integer.max))
  # A caller within the package may say what set them (governor_set_by()).
  by <- c(max_cost_usd = attr(max_usd, "set_by", exact = TRUE) %||% "`max_usd` of hr_tool_loop()",
          max_tokens_total = attr(max_tokens, "set_by", exact = TRUE) %||% "`max_tokens` of hr_tool_loop()")
  max_usd <- as.numeric(check_count(max_usd, "max_usd", whole = FALSE))
  max_tokens <- as.numeric(check_count(max_tokens, "max_tokens"))
  max_result_chars <- as.integer(min(check_count(max_result_chars, "max_result_chars"), .Machine$integer.max))
  if (!is.list(messages) || !length(messages)) {
    gr_abort("`messages` must be a non-empty list of messages.", class = "gr_bad_setting")
  }
  if (is.null(trace)) trace <- hr_trace(purpose = "tool loop")
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace(), or NULL.", class = "gr_bad_setting")
  }
  label <- as_chr1(label, "tool_loop")

  # The loop's own dollar and token caps, counted from now, held to with the
  # trace's own limits while the loop runs. A trace without a governor is
  # held to the session's limits, so those are the base here too: a base
  # without limits switched the session's caps off for the loop.
  old_gov <- trace[["governor"]]
  base <- trace_governor(trace)
  local <- base
  # The run's dollar reserve is held out of the run's limit by `base`. The
  # loop's own cap has none.
  local$reserve_usd <- NULL
  local$max_cost_usd <- budget_spent(trace) + max_usd
  local$max_tokens_total <- tokens_used(trace) + max_tokens
  local <- governor_set_by(local, by)
  trace_writable(trace)
  trace$governor <- governor_tighter(base, local)
  on.exit({
    trace_writable(trace)
    trace$governor <- old_gov
  }, add = TRUE)

  calls_log <- list()
  step <- 0L
  text <- ""
  stop_reason <- NA_character_
  error <- NA_character_
  # A reply cut off and continued is one reply. `begun` is what the model
  # wrote of it before `text`. From the first cut (`joined`) to the end of the
  # loop, every turn adds to it, with or without a tool call. `asked` is TRUE
  # from the request for the rest until a tool call is made.
  begun <- ""
  joined <- FALSE
  asked <- FALSE
  repeat {
    if (step >= max_steps) {
      stop_reason <- "steps"
      hr_trace_event(trace, "cap", limit = "steps", value = step)
      break
    }
    step <- step + 1L
    res <- hr_call(client, messages, model = model, max_output = max_output, tools = defs,
                   trace = trace, label = sprintf("%s.%d", label, step), effort = effort,
                   temperature = temperature)
    if (!isTRUE(res$ok)) {
      if (is_refused(res)) {
        stop_reason <- as_chr1(res$refusal$limit, "budget")
        hr_trace_event(trace, "cap", limit = stop_reason, value = step - 1L)
      } else {
        stop_reason <- "error"
        error <- as_chr1(res$error, "the request failed")
      }
      step <- step - is_refused(res)
      break
    }
    if (joined) begun <- paste0(begun, text)
    text <- as_chr1(res$text, "")
    calls <- res$tool_calls
    msg <- list(role = "assistant", content = text)
    if (length(calls)) msg$tool_calls <- calls
    msg$thinking <- res[["thinking", exact = TRUE]]
    messages <- c(messages, list(msg))
    if (!length(calls)) {
      cut <- identical(as_chr1(res$finish_reason, ""), "length")
      if (cut && continue_cut && !asked) {
        begun <- paste0(begun, text)
        text <- ""
        joined <- TRUE
        asked <- TRUE
        hr_trace_event(trace, "guard", guard = "truncated", outcome = "continued")
        messages <- c(messages, list(list(role = "user", content = paste(
          "Your reply was cut off at the output limit. Continue from where it stopped."))))
        next
      }
      cut <- isTRUE(res$incomplete)
      stop_reason <- if (cut) "cut_off" else "answered"
      if (cut) hr_trace_event(trace, "guard", guard = "truncated", outcome = "stopped")
      break
    }
    asked <- FALSE
    for (call in calls) {
      started <- Sys.time()
      hr_progress(paste("tool", as_chr1(call$name, "?")), event = "start")
      out <- tool_loop_run(call, handlers, max_result_chars)
      hr_trace_event(trace, "tool", name = call$name, call_id = call$id,
                     status = if (out$ok) "ok" else "error", observation = out$text,
                     seconds = round(as.numeric(difftime(Sys.time(), started, units = "secs")), 3))
      calls_log[[length(calls_log) + 1L]] <- data.frame(
        step = step, name = as_chr1(call$name, NA_character_),
        arguments = as_chr1(call$arguments, NA_character_), ok = out$ok,
        chars = nchar(out$text), stringsAsFactors = FALSE)
      messages <- c(messages, list(list(role = "tool", tool_call_id = call$id,
                                        content = out$text)))
    }
  }
  # The start of a continued reply goes back in front, also when the rest
  # never came.
  text <- paste0(begun, text)
  if (asked && !stop_reason %in% c("answered", "error")) stop_reason <- "cut_off"
  calls_df <- if (length(calls_log)) do.call(rbind, calls_log) else
    data.frame(step = integer(0), name = character(0), arguments = character(0),
               ok = logical(0), chars = integer(0), stringsAsFactors = FALSE)
  structure(list(text = text, stop = stop_reason, steps = step, calls = calls_df,
                 messages = messages, error = error, trace = trace),
            class = "hr_tool_loop")
}

#' Run one tool call: the result text and whether it ran. An unknown tool,
#' arguments that are not a JSON object, and an error in the tool come back
#' as text for the model. So does a result that cannot be made into text.
#' The text is valid UTF-8 whatever the tool or the model wrote, since the
#' loop counts its characters and sends it on.
#' @noRd
tool_loop_run <- function(call, handlers, max_chars) {
  out <- tryCatch(tool_loop_run1(call, handlers, max_chars), error = function(e) {
    list(ok = FALSE, text = paste("Error: the tool's result could not be read as text:",
                                  tool_loop_text(conditionMessage(e))))
  })
  out$text <- tool_loop_text(out$text)
  out
}

#' One string of valid UTF-8. Valid text is returned as it is; other bytes
#' are converted by to_utf8().
#' @noRd
tool_loop_text <- function(x) {
  x <- paste(with_plain_numbers(as.character(x)), collapse = "\n")
  if (is.na(x) || !validUTF8(x)) to_utf8(x) else mark_utf8(x)
}

#' @noRd
tool_loop_run1 <- function(call, handlers, max_chars) {
  name <- tool_loop_text(as_chr1(call$name, ""))
  fn <- if (nzchar(name)) handlers[[name]]
  if (is.null(fn)) {
    return(list(ok = FALSE, text = sprintf("Error: there is no tool named '%s'. The tools are: %s.",
                                           name, paste(names(handlers), collapse = ", "))))
  }
  raw <- trimws(as_chr1(call$arguments, "{}"))
  if (!nzchar(raw)) raw <- "{}"
  args <- tryCatch(jsonlite::parse_json(json_quote_big(raw), simplifyVector = TRUE),
                   error = function(e) NULL)
  if (!startsWith(raw, "{") || !is.list(args) || (length(args) && is.null(names(args)))) {
    return(list(ok = FALSE, text = "Error: the arguments must be a JSON object."))
  }
  if (anyDuplicated(names(args))) {
    return(list(ok = FALSE, text = "Error: give each argument once; one was given twice."))
  }
  out <- tryCatch(plain_values(fn(args)), error = function(e) structure(conditionMessage(e), class = "tool_error"))
  if (inherits(out, "tool_error")) {
    return(list(ok = FALSE, text = paste("Error:", tool_loop_text(unclass(out)))))
  }
  text <- tool_loop_text(out)
  if (nchar(text) > max_chars) {
    text <- paste0(substr(text, 1L, max_chars),
                   sprintf("\n[cut: the result had %d characters; %d are shown]", nchar(text), max_chars))
  }
  list(ok = TRUE, text = text)
}

#' @export
print.hr_tool_loop <- function(x, ...) {
  cat(sprintf("<hr_tool_loop> %s after %d step(s), %d tool call(s)\n", x$stop, x$steps,
              nrow(x$calls)))
  if (nzchar(x$text)) cat(x$text, "\n", sep = "")
  invisible(x)
}
