# core-transport-script.R: an offline client that plays a script of replies,
# one per request, and checks each request against what the script expects.

#' The fields a turn of a script may set.
#' @noRd
.hr_script_fields <- c("reply", "status", "usage", "match", "expect", "absent", "tool_calls")

#' An offline client that plays a script of replies, turn by turn
#'
#' `hr_script_client()` answers the requests it is sent with the replies of
#' `script`, in order: the first request gets the first turn's reply, the
#' second the second's. Each turn can also say what its request must hold.
#' A request that breaks a turn's expectations stops the run with an error of
#' class `hr_script_mismatch` that names the turn, or, with
#' `on_mismatch = "collect"`, the client records the problem in `$expect_failures()` and
#' answers as scripted. Use it to test a multi-turn exchange, such as an
#' [hr_conversation()], offline: that the third request still carries the
#' pinned requirement, or that a masked turn is not in it.
#'
#' A turn of `script` is one string, the reply, or a list with any of these
#' fields:
#' \describe{
#'   \item{`reply`}{The reply, one string; `"mock answer"` by default.}
#'   \item{`status`}{An HTTP status from 100 to 599; 200 by default. Any
#'     status outside 200 to 299 gives a failed result with that status,
#'     marked retryable for the statuses the HTTP transport retries, as
#'     [hr_mock_client()] does with a vector of statuses.}
#'   \item{`tool_calls`}{Tools the reply asks to have run: a list of calls,
#'     each a list with `id`, `name` and `arguments` (JSON text or a list),
#'     as [hr_call()] returns them. With it, `reply` may be `""`.}
#'   \item{`usage`}{A list with any of `input`, `output` and `cached_input`,
#'     the token counts the reply reports, as a provider would. A count left
#'     out is counted locally.}
#'   \item{`match`}{A regular expression (Perl syntax) the latest user
#'     message must match.}
#'   \item{`expect`}{Strings the request must hold, in this order: each is
#'     looked for as fixed text in the message that held the one before it,
#'     or in a later message.}
#'   \item{`absent`}{Strings no message of the request may hold, as fixed
#'     text.}
#' }
#' The client checks each request that reaches it. A request answered by an
#' [hr_cache_client()] cache never reaches it and takes no turn.
#'
#' A request past the last turn gets `fallback`'s reply. With
#' `fallback = NULL` it is a mismatch: an error, or with
#' `on_mismatch = "collect"` a failed result.
#'
#' The client registers `"mock-model"` as [hr_mock_client()] does, and
#' records every request it answers in `$calls()`.
#'
#' @param script A list with one element per request, in order: a string,
#'   the reply, or a list of the fields in Details.
#' @param fallback `NULL` (the default), or a function of
#'   `(messages, params)` that answers the requests past the end of
#'   `script`, as an [hr_mock_client()] handler does.
#' @param on_mismatch `"error"` (the default) to stop with an error of
#'   class `hr_script_mismatch` at the first request that breaks its turn's
#'   expectations, or `"collect"` to record the problem in
#'   `$expect_failures()` and answer as scripted.
#' @return An object of class `hr_script_client`, a [hr_mock_client()] with
#'   three more functions: `$expect_failures()` returns a data frame with one
#'   row per problem found, with `turn` (the request's place in the script)
#'   and `problem`; `$remaining()` returns how many turns of the script have
#'   not been played; `$reset()` starts the script again and clears the
#'   calls and the problems. The error of class `hr_script_mismatch` carries
#'   `turn` and `problems`.
#' @seealso [hr_mock_client()], [hr_conversation()], [hr_say()],
#'   `vignette("context")`, section "Masking old turns"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_script_client(list(
#'   "Noted: every figure in euros.",
#'   list(reply = "Revenue was 4.2 million euros.",
#'        expect = c("every figure in euros", "What was revenue?")),
#'   list(reply = "It rose by 0.3 million euros.", match = "change",
#'        absent = "dollars")
#' ))
#' conv <- hr_conversation(cl)
#' hr_say(conv, "Report every figure in euros.")$text
#' hr_say(conv, "What was revenue?")$text
#' hr_say(conv, "And the change from 2023?")$text
#' cl$remaining()
#'
#' # A request that breaks its turn's expectations stops the run.
#' strict <- hr_script_client(list(list(reply = "Yes.", expect = "euros")))
#' err <- tryCatch(hr_call(strict, "Is revenue up?"), hr_script_mismatch = function(e) e)
#' conditionMessage(err)
#'
#' # Or the problems are collected, and the reply goes out as scripted.
#' loose <- hr_script_client(list(list(reply = "Yes.", expect = "euros")),
#'                           on_mismatch = "collect")
#' hr_call(loose, "Is revenue up?")$text
#' loose$expect_failures()
hr_script_client <- function(script, fallback = NULL, on_mismatch = c("error", "collect")) {
  if (!is.list(script) || is.object(script)) {
    gr_abort("`script` must be a list with one element per request.", class = "gr_bad_setting")
  }
  script <- lapply(seq_along(script), function(i) script_turn(script[[i]], i))
  if (!is.null(fallback) && !is.function(fallback)) {
    gr_abort("`fallback` must be NULL or a function of (messages, params).",
             class = "gr_bad_setting")
  }
  if (identical(on_mismatch, c("error", "collect"))) on_mismatch <- "error"
  if (!is.character(on_mismatch) || length(on_mismatch) != 1L || is.na(on_mismatch) ||
      !on_mismatch %in% c("error", "collect")) {
    gr_abort("`on_mismatch` must be \"error\" or \"collect\".", class = "gr_bad_setting")
  }
  state <- new.env(parent = emptyenv())
  state$script <- script
  state$fallback <- fallback
  state$on_mismatch <- on_mismatch
  state$turn <- 0L
  state$failures <- script_failures()
  handler <- function(messages, params) script_reply(state, messages, params)
  client <- hr_mock_client(handler)
  mock_reset <- client$reset
  client$.script <- state
  client$expect_failures <- function() state$failures
  client$remaining <- function() max(0L, length(state$script) - state$turn)
  client$reset <- function() {
    mock_reset()
    state$turn <- 0L
    state$failures <- script_failures()
    invisible(NULL)
  }
  class(client) <- c("hr_script_client", class(client))
  client
}

#' One turn of a script, checked and given its defaults.
#' @noRd
script_turn <- function(x, i) {
  bad <- function(msg) {
    gr_abort(sprintf("Turn %d of `script`: %s", i, msg), class = "gr_bad_setting")
  }
  if (is.character(x) && length(x) == 1L && !is.na(x)) x <- list(reply = x)
  if (!is.list(x) || is.object(x)) bad("must be one string, the reply, or a list of fields.")
  if (length(x) && (is.null(names(x)) || any(!nzchar(names(x))))) bad("every field must be named.")
  odd <- setdiff(names(x), .hr_script_fields)
  if (length(odd)) {
    bad(sprintf("unknown field(s) %s; a turn may set %s.",
                paste0("`", odd, "`", collapse = ", "),
                paste0("`", .hr_script_fields, "`", collapse = ", ")))
  }
  if (anyDuplicated(names(x))) bad("each field may be given once.")
  reply <- x$reply %||% "mock answer"
  if (!is.character(reply) || length(reply) != 1L || is.na(reply)) {
    bad("`reply` must be one string.")
  }
  status <- x$status %||% 200L
  if (!is.numeric(status) || length(status) != 1L || is.na(status) ||
      status != round(status) || status < 100 || status > 599) {
    bad("`status` must be one HTTP status code from 100 to 599.")
  }
  usage <- x$usage
  if (!is.null(usage)) {
    ok <- is.list(usage) && length(usage) && !is.null(names(usage)) &&
      all(names(usage) %in% c("input", "output", "cached_input")) && !anyDuplicated(names(usage)) &&
      all(vapply(usage, function(v) is.numeric(v) && length(v) == 1L && !is.na(v) && v >= 0,
                 logical(1)))
    if (!ok) bad("`usage` must be a list of `input`, `output` and `cached_input` token counts, each once.")
  }
  if (!is.null(x$match)) {
    if (!is_one_text(x$match)) bad("`match` must be one regular expression.")
    ok <- tryCatch({ grepl(x$match, "", perl = TRUE); TRUE }, error = function(e) FALSE,
                   warning = function(w) FALSE)
    if (!ok) bad(sprintf("`match` is not a valid regular expression: \"%s\".", x$match))
  }
  for (f in c("expect", "absent")) {
    v <- x[[f]]
    if (!is.null(v) && (!is.character(v) || !length(v) || anyNA(v) || any(!nzchar(v)))) {
      bad(sprintf("`%s` must be a character vector of non-empty strings.", f))
    }
  }
  calls <- tryCatch(tool_call_records(x$tool_calls), error = function(e) {
    bad(paste0("`tool_calls` must be a list of calls with `id`, `name` and `arguments`: ",
               conditionMessage(e)))
  })
  out <- list(reply = reply, status = as.integer(status), usage = usage, match = x$match,
              expect = x$expect, absent = x$absent)
  # Only on a turn that has some, so a turn without is what it always was.
  if (!is.null(calls)) out$tool_calls <- calls
  out
}

#' The empty table of problems a script client has found.
#' @noRd
script_failures <- function(turn = integer(0), problem = character(0)) {
  data.frame(turn = as.integer(turn), problem = as.character(problem), stringsAsFactors = FALSE)
}

#' The text of one message, for the checks: a string as it is, a list of
#' content parts as the text of each part joined by newlines. A part's type
#' label, an image's URL or data and any other field are not text.
#' @noRd
script_message_text <- function(m) {
  content <- m$content
  if (!is.list(content)) return(paste(as.character(content), collapse = "\n"))
  parts <- vapply(content, function(p) {
    if (is.list(p)) as_chr1(p$text, "") else paste(as.character(p), collapse = "\n")
  }, character(1))
  paste(parts[nzchar(parts)], collapse = "\n")
}

#' What a request breaks of a turn's expectations: one string per problem,
#' none when it meets them all.
#' @noRd
script_problems <- function(turn, messages) {
  texts <- vapply(messages, script_message_text, character(1))
  roles <- vapply(messages, function(m) as_chr1(m$role, ""), character(1))
  out <- character(0)
  if (!is.null(turn$match)) {
    users <- which(roles == "user")
    last <- if (length(users)) texts[users[length(users)]] else ""
    if (!grepl(turn$match, last, perl = TRUE)) {
      out <- c(out, sprintf("the latest user message does not match \"%s\"", turn$match))
    }
  }
  from <- 1L
  for (s in turn$expect) {
    hit <- if (from <= length(texts)) which(grepl(s, texts[from:length(texts)], fixed = TRUE))
    if (length(hit)) {
      from <- from + hit[1L] - 1L
    } else if (any(grepl(s, texts, fixed = TRUE))) {
      out <- c(out, sprintf(paste0("\"%s\" is in the request, but not in message %d or ",
                                   "after it, where the text expected before it is"), s, from))
    } else {
      out <- c(out, sprintf("\"%s\" is not in the request", s))
    }
  }
  for (s in turn$absent) {
    at <- which(grepl(s, texts, fixed = TRUE))
    if (length(at)) {
      out <- c(out, sprintf("\"%s\" is in message %s, and should not be in the request", s,
                            paste(at, collapse = ", ")))
    }
  }
  out
}

#' The reply a script client gives its current turn.
#' @noRd
script_reply <- function(state, messages, params) {
  i <- state$turn
  if (i > length(state$script)) {
    if (is.function(state$fallback)) return(state$fallback(messages, params))
    return(gr_result(FALSE, error = sprintf(
      "The script has %d turn(s), and request %d has no reply.", length(state$script), i)))
  }
  turn <- state$script[[i]]
  if (turn$status < 200L || turn$status > 299L) {
    return(gr_result(FALSE, error = sprintf("HTTP %d from the script client, turn %d",
                                            turn$status, i),
                     status = turn$status, retryable = turn$status %in% .retryable_status))
  }
  if (!is.null(turn$tool_calls)) {
    return(gr_result(TRUE, text = turn$reply, usage = turn$usage %||% list(input = 0L, output = 0L),
                     finish_reason = "tool_calls", tool_calls = turn$tool_calls))
  }
  if (is.null(turn$usage)) return(turn$reply)
  gr_result(TRUE, text = turn$reply, usage = turn$usage)
}

#' Send one request to a script client: move to the next turn, check the
#' request against it, and answer. A mismatch raises here, outside the
#' handler, since a handler's errors become failed results.
#' @rawNamespace S3method(client_send, hr_script_client)
#' @noRd
client_send.hr_script_client <- function(client, req) {
  state <- client$.script
  state$turn <- state$turn + 1L
  i <- state$turn
  n <- length(state$script)
  problems <- if (i <= n) {
    script_problems(state$script[[i]], req$messages)
  } else if (!is.function(state$fallback)) {
    sprintf("the script has %d turn(s) and no fallback", n)
  } else {
    character(0)
  }
  if (length(problems)) {
    state$failures <- rbind(state$failures, script_failures(rep(i, length(problems)), problems))
    if (identical(state$on_mismatch, "error")) {
      gr_abort(sprintf("Turn %d of the script: %s.", i, paste(problems, collapse = "; ")),
               class = "hr_script_mismatch", turn = i, problems = problems)
    }
  }
  client_send.gr_backend_client(client, req)
}
