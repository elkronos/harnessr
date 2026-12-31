# core-context-strategy.R: the context strategy kind, and the constraints
# restated after compaction.
#
# A strategy decides what a request carries once the history grows past a
# share of the window. It takes a list of messages and returns the messages to
# send, with the decisions it made as events for the trace. It never changes
# what the caller stores: the full history stays with the caller, and the
# strategy runs again on it before each request.
#
# Three strategies work on any list of messages, tool messages included:
# "none" sends everything; "clear_tool_outputs" replaces old tool results with
# a stub that keeps the call's id; "clear_then_summary" clears first, then
# folds the oldest messages into one summary written by a model. The harness
# owns the trigger, a share of the budget the caller gives, not the model.
#
# A conversation (hr_conversation()) condenses through this kind too. Its
# modes keep their names and their own packers, which keep masks and
# summaries across requests; each is the `conversation` method of a strategy
# (.hr_condense_strategy).
#
# Constraints are the rules that must hold all run long, such as "never edit
# tests/". After a strategy changes the messages, they are restated in one
# message at the end, where a model attends most, so compaction cannot fold
# them away.

#' The strategy each condense mode of a conversation runs through.
#' @noRd
.hr_condense_strategy <- c(none = "none", mask = "clear_tool_outputs", summary = "summary",
                           mask_then_summary = "clear_then_summary")

#' The first words of a cleared tool result and of a restated constraints
#' message, by which a strategy knows its own work.
#' @noRd
.hr_cleared_prefix <- "[Tool output cleared"
.hr_constraints_prefix <- "Constraints that still hold:"
.hr_summary_prefix <- "Summary of earlier work:"
.hr_snapshot_prefix <- "State of the work so far:"
.hr_snapshot_close <- paste0("An older result above may be stale; these were the latest calls ",
                             "when this was written.")

#' Constraints a run must keep
#'
#' `hr_constraints()` holds the hard rules of a run, such as "Never edit
#' files under tests/". A context strategy restates them in one message at
#' the end of the request each time it cuts or summarises the history, so the
#' rules a model was given at the start are still in front of it after
#' compaction.
#'
#' @param ... Constraints, each one string. Character vectors are flattened.
#' @return An object of class `hr_constraints`: a character vector.
#' @seealso [hr_context_apply()],
#'   `vignette("context")`, section "Context strategies"
#' @family harness
#' @export
#' @examples
#' hr_constraints("Never edit files under tests/.", "Run the tests before you finish.")
hr_constraints <- function(...) {
  x <- unlist(list(...), use.names = FALSE)
  if (!is.null(x) && (!is.character(x) || anyNA(x) || !all(nzchar(trimws(x))))) {
    gr_abort("Each constraint must be a non-empty string.", class = "gr_bad_setting")
  }
  structure(mark_utf8(as.character(x)), class = "hr_constraints")
}

#' @export
print.hr_constraints <- function(x, ...) {
  cat(sprintf("<hr_constraints> %d\n", length(x)))
  if (length(x)) cat(paste0("- ", unclass(x), "\n"), sep = "")
  invisible(x)
}

#' Apply a context strategy to the messages of a request
#'
#' `hr_context_apply()` runs a registered context strategy on a list of
#' messages and returns what the next request should carry. The messages
#' given are not changed; keep the full history and apply the strategy again
#' before each request.
#'
#' Nothing happens below the trigger: a strategy acts only when the messages
#' pass `trigger` of `budget` tokens, and then cuts until they are at or under
#' `keep` of it, or nothing more may be cut. The system message and the last
#' `recent` messages are never cut, and a tool result stays with the call it
#' answers.
#'
#' \describe{
#'   \item{`"none"`}{Sends every message as it is.}
#'   \item{`"clear_tool_outputs"`}{Replaces the oldest tool results with a
#'     stub that names the call's id and the tokens left out. The call and
#'     its id stay, so the model can ask for the output again.}
#'   \item{`"clear_then_summary"`}{Clears tool outputs first. If the messages
#'     are still over `keep`, the oldest are folded into one summary message
#'     written by `client`. The trigger is decided once, on the messages
#'     given: clearing that brings them under `trigger` but not under `keep`
#'     does not stop the fold. The summary is used only when it is complete
#'     and shorter than the messages it replaces. Without a client, or when
#'     the summary request fails, is cut off at the output cap
#'     (`summary_max_output`, or the client's own) or comes back no shorter,
#'     it stops after clearing and says so in an event with choice
#'     `"summary_skipped"` and the `reason`. With a `trace`, a summary that
#'     was paid for and not used is logged once as a `"guard"` event, and no
#'     other is asked for until the part to fold is a quarter larger.}
#'   \item{`"state_snapshot"`}{Clears first the tool results a later call
#'     made stale. A result is stale when a later call is the same call
#'     again (the same tool with the same arguments), when the call named a
#'     file in its `path` argument and a later call of a tool in
#'     `write_tools` names the same file. A test run (a call of a tool in
#'     `test_tools`) is stale only when the same test run, with the same
#'     arguments, came later: a later run of other tests does not replace
#'     it. Two reads of one file with different arguments, such as two line
#'     ranges, are both kept, and so are two test runs with different
#'     arguments. Then, if the messages are still over `keep`, the
#'     oldest results go as in `"clear_tool_outputs"`. Last, one user
#'     message (source `"snapshot"`) states the current state: each file the
#'     calls touched, with the last call that did, and the start of the last
#'     test run's result, read before anything is cleared. When that result
#'     was already cleared at an earlier request, the line is carried over
#'     from the snapshot written then, or says that the result was cleared.
#'     A snapshot from an earlier request is replaced.}
#' }
#'
#' When the messages change and `constraints` holds any, one user message at
#' the end restates them. A restatement from an earlier request is dropped
#' first, so there is only ever one.
#'
#' @param strategy The name of a registered context strategy.
#' @param messages A list of messages, as [hr_call()] takes them. A message
#'   may carry a `source`, one string naming where its text came from (such
#'   as `"task"` or `"tool:bash"`); it is kept here, never sent. A summary a
#'   strategy writes has source `"summary"`, a restatement `"constraints"`.
#' @param budget The tokens a request may carry: the model's context window
#'   less its output cap. The trigger and keep shares are of this.
#' @param trigger The share of `budget` past which the strategy acts.
#' @param keep The share of `budget` it cuts down to. At most `trigger`.
#' @param recent The newest messages that are never cut.
#' @param constraints An [hr_constraints()] object, or `NULL`.
#' @param client A client, for strategies that ask a model to summarise.
#' @param model The model whose tokenizer counts the messages.
#' @param trace A trace the summary request, and a compaction event when the
#'   messages changed (see [hr_trace_event()]), are recorded in, or `NULL`.
#' @param summary_model The model that writes a summary, or `NULL` for the
#'   client's own.
#' @param summary_max_output `NULL` (the default) for the client's output
#'   cap, or the most tokens the summary request of `"clear_then_summary"`
#'   may write. A summary cut off at the cap is not used.
#' @param test_tools The names of the tools whose calls are test runs, for
#'   `"state_snapshot"`. `"run_tests"` by default, the coding agent's tool.
#'   A name must match in full. `character(0)` for none.
#' @param write_tools The names of the tools that change the file their
#'   `path` argument names, for `"state_snapshot"`: a call of one makes the
#'   earlier results on that file stale. `c("edit", "create")` by default,
#'   the coding agent's tools. `character(0)` for none.
#' @param summary_effort The reasoning effort the summary request asks for,
#'   as [hr_call()] takes it, or `NULL` (the default) for none.
#' @param summary_prompt The instructions of the summary request, or `NULL`
#'   (the default) for the ones that ship.
#' @return A list with `messages`, the messages to send; `changed`, whether
#'   any were cut; `tokens_before` and `tokens_after`; `events`, a list of
#'   the decisions made, each a list with `point` ("compaction"), `choice`,
#'   and the numbers behind it; and `changes`, one list for each message
#'   given that is gone or whose text changed: its `index`, `role`, `source`,
#'   `call_id`, `tokens`, the `sha256` of its text (with CRLF line ends
#'   read as LF), and `action`
#'   (`"removed"`, `"stubbed"` or `"summarised"`). The compaction event on
#'   `trace` carries the same `changes`, with `request_ref`, the label of the
#'   last request recorded before it, whose prompt held them in full; read
#'   their text back with [hr_context_removed()].
#' @seealso [hr_constraints()], [hr_register()], [hr_conversation()] for a
#'   conversation that condenses its own history,
#'   `vignette("context")`, section "Context strategies"
#' @family harness
#' @export
#' @examples
#' msgs <- list(
#'   list(role = "user", content = "Fix the bug."),
#'   list(role = "assistant", content = "",
#'        tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
#'   list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
#'   list(role = "assistant", content = "Found it."))
#' out <- hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1,
#'                         constraints = hr_constraints("Never edit tests/."))
#' out$messages[[3]]$content
#' out$messages[[5]]$content
hr_context_apply <- function(strategy, messages, budget, trigger = 0.7, keep = 0.5,
                             recent = 4L, constraints = NULL, client = NULL, model = NULL,
                             trace = NULL, summary_model = NULL, summary_max_output = NULL,
                             test_tools = "run_tests", write_tools = c("edit", "create"),
                             summary_effort = NULL, summary_prompt = NULL) {
  plain_args()
  if (!is_nonblank(strategy)) {
    gr_abort("`strategy` must be a context strategy's name.", class = "gr_bad_setting")
  }
  entry <- registry_get("context_strategy", strategy)
  if (!is.function(entry$fn)) {
    gr_abort(sprintf("Context strategy '%s' works on conversations only.", strategy),
             class = "gr_bad_setting")
  }
  messages <- normalise_messages(messages, keep_source = TRUE)
  ctx <- context_ctx(budget, trigger, keep, recent, constraints, client, model, trace)
  if (!is.null(summary_model) && !is_nonblank(summary_model)) {
    gr_abort("`summary_model` must be one model name, or NULL.", class = "gr_bad_setting")
  }
  ctx$summary_model <- summary_model
  if (!is.null(summary_max_output) &&
      (!is.numeric(summary_max_output) || length(summary_max_output) != 1L ||
       is.na(summary_max_output) || summary_max_output < 1 ||
       summary_max_output != round(summary_max_output) ||
       summary_max_output > .Machine$integer.max)) {
    gr_abort("`summary_max_output` must be NULL or one whole number of 1 or more.",
             class = "gr_bad_setting")
  }
  ctx$summary_effort <- summary_effort
  if (!is.null(summary_prompt) && !is_nonblank(summary_prompt)) {
    gr_abort("`summary_prompt` must be one non-empty string, or NULL.", class = "gr_bad_setting")
  }
  ctx$summary_prompt <- summary_prompt
  ctx$summary_max_output <- if (is.null(summary_max_output)) NULL else as.integer(summary_max_output)
  if (!is.character(test_tools) || anyNA(test_tools)) {
    gr_abort("`test_tools` must be a character vector of tool names.", class = "gr_bad_setting")
  }
  if (!is.character(write_tools) || anyNA(write_tools)) {
    gr_abort("`write_tools` must be a character vector of tool names.", class = "gr_bad_setting")
  }
  ctx$test_tools <- test_tools
  ctx$write_tools <- write_tools
  # The request whose prompt holds these messages in full, found before a
  # strategy's own summary request is recorded.
  req <- trace_last_request(trace)
  out <- context_run(entry$fn, strategy, messages, ctx)
  # A change is recorded on the trace as a compaction event: what changed and
  # where its text is. The text is not copied here; hr_context_removed()
  # reads it back from the stored prompts.
  if (out$changed && inherits(trace, "gr_trace")) {
    hr_trace_event(trace, "compaction", strategy = strategy,
                   tokens_before = out$tokens_before, tokens_after = out$tokens_after,
                   choices = vapply(out$events, function(e) e$choice, character(1)),
                   sources = context_sources_text(out$messages),
                   changes = out$changes, changed = length(out$changes),
                   tokens_changed = sum(vapply(out$changes, function(ch) as_int1(ch$tokens, NA_integer_), 1L)),
                   request_ref = req$label, request_step = req$step)
  }
  out
}

#' What compaction took out of a run's messages, with its text
#'
#' `hr_context_removed()` lists each message that a context strategy removed,
#' cut to a stub or folded into a summary during a run, and reads its full
#' text back from the prompts the trace stored. A compaction event records
#' what changed (see [hr_context_apply()]) but not the text itself: the text
#' is already in the prompt of an earlier request, and is found there by its
#' role, its call id and the SHA-256 of its text. The hash is of the text
#' with CRLF line ends read as LF, the form a store keeps, so a run read
#' back with [hr_store_get()] finds the same text as the run itself.
#'
#' A trace from a store created with `content = "none"` keeps no text and no
#' step labels, so nothing can be read back: the result has no rows.
#'
#' @param trace A trace from [hr_trace()], or one read back with
#'   [hr_trace_read()].
#' @param event `NULL` (the default) for every compaction event, or the step
#'   numbers of some of them.
#' @return A data frame with one row for each changed message: `step`, the
#'   compaction event's step; `request_ref`, the label of the last request
#'   before it; `index`, the message's place in the list the strategy was
#'   given; `role`; `source`; `call_id` (`NA` for a message that is not a
#'   tool result); `tokens`; `action` (`"removed"`, `"stubbed"` or
#'   `"summarised"`); `found`, whether its text was found with a matching
#'   hash; `why_missing`, `NA` when found, else `"no_request"` (no earlier
#'   request holds a message with that hash); and `text`, the full text, `NA`
#'   when not found.
#' @seealso [hr_context_apply()], [hr_trace_events()],
#'   `vignette("observe")`, section "What did each module change?"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' msgs <- list(
#'   list(role = "user", content = "Fix the bug."),
#'   list(role = "assistant", content = "",
#'        tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
#'   list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
#'   list(role = "assistant", content = "Found it."))
#' hr_call(hr_mock_client("Done."), msgs, trace = tr, label = "step.1")
#' out <- hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr)
#' gone <- hr_context_removed(tr)
#' gone[, c("step", "request_ref", "call_id", "action", "found")]
#' nchar(gone$text)
hr_context_removed <- function(trace, event = NULL) {
  plain_args()
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  if (!is.null(event) && (!is.numeric(event) || anyNA(event))) {
    gr_abort("`event` must be NULL or step numbers.", class = "gr_bad_setting")
  }
  empty <- data.frame(step = integer(0), request_ref = character(0), index = integer(0),
                      role = character(0), source = character(0), call_id = character(0),
                      tokens = integer(0), action = character(0), found = logical(0),
                      why_missing = character(0), text = character(0), stringsAsFactors = FALSE)
  steps <- trace$steps %||% list()
  is_req <- vapply(steps, function(s) {
    is.list(s) && !is.null(s[["prompt", exact = TRUE]]) && is.null(s[["kind", exact = TRUE]])
  }, logical(1))
  # Hashes of each request's prompt, worked out once and only when needed.
  # A change records the hash of its text with LF line ends, the form a
  # store keeps; a trace recorded before that holds the hash of the text as
  # sent. Both are worked out, the second only for text with CRLF.
  hashes <- list()
  prompt_hashes <- function(i) {
    key <- as.character(i)
    if (is.null(hashes[[key]])) {
      sha <- function(x) digest::digest(x, algo = "sha256", serialize = FALSE)
      hashes[[key]] <<- lapply(steps[[i]]$prompt, function(m) {
        raw <- as_chr1(m$content, "")
        lf <- gsub("\r\n", "\n", raw, fixed = TRUE, useBytes = TRUE)
        if (identical(lf, raw)) sha(raw) else c(sha(lf), sha(raw))
      })
    }
    hashes[[key]]
  }
  rows <- list()
  for (i in seq_along(steps)) {
    s <- steps[[i]]
    if (!is.list(s) || !identical(s[["label", exact = TRUE]], "event.compaction")) next
    st <- as_int1(s$step, i)
    if (!is.null(event) && !st %in% event) next
    d <- s$detail %||% list()
    for (ch in d$changes %||% list()) {
      sha <- as_chr1(ch$sha256, NA_character_)
      role <- as_chr1(ch$role, NA_character_)
      id <- as_chr1(ch$call_id, NA_character_)
      text <- NA_character_
      for (j in rev(which(is_req[seq_len(i - 1L)]))) {
        hit <- which(vapply(prompt_hashes(j), function(h) sha %in% h, logical(1)))
        for (h in hit) {
          m <- steps[[j]]$prompt[[h]]
          if (!identical(as_chr1(m$role, NA_character_), role)) next
          if (!is.na(id) && !identical(as_chr1(m$tool_call_id, NA_character_), id)) next
          text <- as_chr1(m$content, "")
          break
        }
        if (!is.na(text)) break
      }
      rows[[length(rows) + 1L]] <- data.frame(
        step = st, request_ref = as_chr1(d$request_ref, NA_character_),
        index = as_int1(ch$index, NA_integer_), role = role,
        source = as_chr1(ch$source, NA_character_), call_id = id,
        tokens = as_int1(ch$tokens, NA_integer_), action = as_chr1(ch$action, NA_character_),
        found = !is.na(text), why_missing = if (is.na(text)) "no_request" else NA_character_,
        text = text, stringsAsFactors = FALSE)
    }
  }
  if (!length(rows)) return(empty)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

#' The source tags of messages, counted, as one line: "task 1, tool:bash 3".
#' A message with no tag counts as its role.
#' @noRd
context_sources_text <- function(messages) {
  src <- vapply(messages, function(m) as_chr1(m$source, as_chr1(m$role, "user")), character(1))
  if (!length(src)) return("")
  n <- table(factor(src, levels = unique(src)))
  paste(sprintf("%s %d", names(n), as.integer(n)), collapse = ", ")
}

#' The settings of a strategy run, checked, as one list.
#' @noRd
context_ctx <- function(budget, trigger, keep, recent, constraints, client, model, trace) {
  share <- function(x) is.numeric(x) && length(x) == 1L && !is.na(x) && x > 0 && x <= 1
  if (!is.numeric(budget) || length(budget) != 1L || is.na(budget) || !is.finite(budget) ||
      budget < 1) {
    gr_abort("`budget` must be one positive number of tokens.", class = "gr_bad_setting")
  }
  if (!share(trigger)) gr_abort("`trigger` must be one number above 0 and at most 1.",
                                class = "gr_bad_setting")
  if (!share(keep) || keep > trigger) {
    gr_abort("`keep` must be one number above 0 and at most `trigger`.", class = "gr_bad_setting")
  }
  if (!is.numeric(recent) || length(recent) != 1L || is.na(recent) || recent < 0 ||
      recent != round(recent)) {
    gr_abort("`recent` must be one whole number of 0 or more.", class = "gr_bad_setting")
  }
  if (!is.null(constraints) && !inherits(constraints, "hr_constraints")) {
    constraints <- do.call(hr_constraints, as.list(constraints))
  }
  # A number past the integer range, `recent = Inf` among them, is held at the
  # largest integer: as.integer() would make it NA.
  whole <- function(x) as.integer(min(x, .Machine$integer.max))
  # `counts` holds the token count of each text counted in this run, so a
  # message is tokenised once however often its tokens are asked for.
  counts <- new.env(parent = emptyenv())
  counts$text <- character(0)
  counts$n <- integer(0)
  # The tool names are the defaults of hr_context_apply(), which sets its own.
  list(budget = whole(floor(budget)), trigger = as.numeric(trigger),
       keep = as.numeric(keep), recent = whole(recent), constraints = constraints,
       client = client, model = model, trace = trace,
       test_tools = "run_tests", write_tools = c("edit", "create"), counts = counts)
}

#' Run one strategy function and finish its result: drop a stale constraints
#' message first, restate the constraints when the messages changed, and
#' count the tokens before and after.
#' @noRd
context_run <- function(fn, name, messages, ctx) {
  stale <- context_is_constraints(messages, ctx$constraints)
  base <- messages[!stale]
  before <- context_tokens(base, ctx$model, ctx$counts)
  out <- plain_values(fn(base, ctx))
  if (!is.list(out) || !is.list(out$messages)) {
    gr_abort(sprintf("Context strategy '%s' did not return a list with `messages`.", name),
             class = "gr_bad_setting")
  }
  msgs <- out$messages
  events <- out$events %||% list()
  changed <- !identical(msgs, base)
  if (length(ctx$constraints) && (changed || any(stale))) {
    msgs <- c(msgs, list(list(role = "user", content = context_constraints_text(ctx$constraints),
                              source = "constraints")))
    if (changed) {
      events[[length(events) + 1L]] <- list(point = "compaction", choice = "restate_constraints",
                                            constraints = length(ctx$constraints))
    }
  }
  changes <- if (!changed) list() else if (is.list(out$changes)) out$changes else {
    context_changes(base, out$messages, ctx$model, ctx$counts)
  }
  # Thinking after a changed message is no longer valid (see
  # thinking_drop_changed()); compared with the messages as given.
  if (!identical(msgs, messages)) {
    kept <- thinking_drop_changed(msgs, messages)
    msgs <- kept$messages
    if (kept$n > 0L) {
      events[[length(events) + 1L]] <- list(point = "compaction", choice = "thinking_dropped",
                                            messages = kept$n)
    }
  }
  # Nothing changed and nothing added: the count before is the count after.
  after <- if (identical(msgs, base)) before else context_tokens(msgs, ctx$model, ctx$counts)
  list(messages = msgs, changed = changed, tokens_before = before,
       tokens_after = after, events = events, changes = changes)
}

#' The actions a change to a message is recorded as, and their codes: a
#' store that keeps numbers only keeps the code.
#' @noRd
.hr_change_actions <- c(removed = 1L, stubbed = 2L, summarised = 3L)

#' What a strategy changed: one record for each message given that is gone
#' from its output or whose text changed. A tool result is matched by its
#' call id, and by its place among the results of that id when the id
#' repeats; any other message by its role and text. Messages that went when
#' a summary came are recorded as summarised.
#' @noRd
context_changes <- function(before, after, model, counts = NULL) {
  text <- function(m) as_chr1(m$content, "")
  call_id <- function(m) as_chr1(m[["tool_call_id", exact = TRUE]], NA_character_)
  # A message is known by its role, its text and the calls it makes.
  key <- function(m) paste(as_chr1(m$role, ""), message_count_text(m), sep = "\r")
  after_ids <- vapply(after, call_id, character(1))
  after_keys <- vapply(after, key, character(1))
  before_keys <- vapply(before, key, character(1))
  summarised <- any(vapply(after, function(m) identical(m$source, "summary"), logical(1))) &&
    !any(vapply(before, function(m) identical(m$source, "summary") &&
                  key(m) %in% after_keys, logical(1)))
  # An untouched message that is not a tool result is matched once, so two
  # equal messages of which one went are told apart: the older one went.
  is_result <- vapply(before, function(m) identical(m$role, "tool"), logical(1))
  before_ids <- vapply(before, call_id, character(1))
  before_ids[!is_result] <- NA_character_
  left <- table(after_keys[is.na(after_ids)])
  kept <- rep(FALSE, length(before))
  for (k in unique(before_keys[is.na(before_ids)])) {
    b <- which(is.na(before_ids) & before_keys == k)
    n <- if (is.na(left[k])) 0L else min(length(b), as.integer(left[k]))
    kept[rev(b)[seq_len(n)]] <- TRUE
  }
  # A tool result is matched to the result of the same id after. When an id
  # repeats, the results of that id are paired in order from the newest
  # back: a strategy cuts the oldest first, so those are the ones gone.
  pair <- rep(NA_integer_, length(before))
  for (id in unique(before_ids[!is.na(before_ids)])) {
    b <- which(before_ids == id)
    a <- which(!is.na(after_ids) & after_ids == id)
    gone <- max(0L, length(b) - length(a))
    pair[b] <- c(rep(NA_integer_, gone), a)[seq_along(b)]
  }
  out <- list()
  for (i in seq_along(before)) {
    m <- before[[i]]
    id <- call_id(m)
    action <- if (!is.na(id) && identical(m$role, "tool")) {
      j <- pair[[i]]
      if (is.na(j)) "removed" else if (identical(text(after[[j]]), text(m))) NA else "stubbed"
    } else {
      if (kept[[i]]) NA else "removed"
    }
    if (is.na(action)) next
    if (identical(action, "removed") && summarised) action <- "summarised"
    out[[length(out) + 1L]] <- list(
      index = i, role = as_chr1(m$role, "user"),
      source = as_chr1(m[["source", exact = TRUE]], as_chr1(m$role, "user")),
      call_id = id, tokens = context_tokens(list(m), model, counts),
      # The hash of the text with LF line ends, the form a store keeps, so
      # the text is found in a run read back from a store too.
      sha256 = digest::digest(gsub("\r\n", "\n", text(m), fixed = TRUE, useBytes = TRUE),
                              algo = "sha256", serialize = FALSE),
      action = action, action_code = .hr_change_actions[[action]])
  }
  out
}

#' The label and step number of the last request a trace recorded, or NA.
#' @noRd
trace_last_request <- function(trace) {
  steps <- if (inherits(trace, "gr_trace")) trace$steps %||% list() else list()
  for (i in rev(seq_along(steps))) {
    s <- steps[[i]]
    if (is.list(s) && !is.null(s[["prompt", exact = TRUE]]) && is.null(s[["kind", exact = TRUE]])) {
      return(list(label = as_chr1(s$label, NA_character_), step = as_int1(s$step, i)))
    }
  }
  list(label = NA_character_, step = NA_integer_)
}

#' Whether each message is a restatement of the constraints, which is taken
#' out and written again at the end.
#'
#' The package marks its own with a source. Messages rebuilt from a recording
#' carry none, so one of those is known by its form, and only while there are
#' constraints to write again: known by its opening words alone, a person's
#' own message was dropped.
#' @noRd
context_is_constraints <- function(messages, constraints = NULL) {
  vapply(messages, function(m) {
    if (!identical(m$role, "user")) return(FALSE)
    if (!is.null(m[["source", exact = TRUE]])) return(identical(m$source, "constraints"))
    length(constraints) > 0L && context_constraints_form(as_chr1(m$content, ""), constraints)
  }, logical(1))
}

#' Whether a text has the form of a restatement: the opening line, then
#' nothing but items; or exactly what these constraints are written as.
#' @noRd
context_constraints_form <- function(text, constraints = NULL) {
  if (!startsWith(text, paste0(.hr_constraints_prefix, "\n- "))) return(FALSE)
  if (length(constraints) && identical(text, context_constraints_text(constraints))) return(TRUE)
  all(startsWith(strsplit(text, "\n", fixed = TRUE)[[1]][-1], "- "))
}

#' Whether each message is a snapshot written at an earlier request, which is
#' taken out and written again at the end. Told as context_is_constraints()
#' tells a restatement: by its source, or without one by its whole form, so
#' that a person's own message with the same opening words is kept.
#' @noRd
context_is_snapshot <- function(messages) {
  vapply(messages, function(m) {
    if (!identical(m$role, "user")) return(FALSE)
    if (!is.null(m[["source", exact = TRUE]])) return(identical(m$source, "snapshot"))
    context_snapshot_form(as_chr1(m$content, ""))
  }, logical(1))
}

#' Whether a text has the form of a snapshot: the opening line, then items,
#' then the closing line.
#' @noRd
context_snapshot_form <- function(text) {
  startsWith(text, paste0(.hr_snapshot_prefix, "\n- ")) && endsWith(text, .hr_snapshot_close)
}

#' The text of the constraints message.
#' @noRd
context_constraints_text <- function(constraints) {
  paste0(.hr_constraints_prefix, "\n", paste0("- ", unclass(constraints), collapse = "\n"))
}

#' The tokens of a list of messages, content and tool call arguments.
#' `counts` is the `counts` of a run's settings, or NULL: a text counted
#' before in the same run is not tokenised again.
#' @noRd
context_tokens <- function(messages, model, counts = NULL) {
  if (!length(messages)) return(0L)
  text <- vapply(messages, message_count_text, character(1))
  # Without the counts of a run (context_ctx()), every text is counted anew.
  if (!is.environment(counts) || anyNA(text)) {
    return(as.integer(sum(hr_count_tokens(text, model = model)) + thinking_tokens(messages)))
  }
  at <- match(text, counts$text)
  if (anyNA(at)) {
    new <- unique(text[is.na(at)])
    n <- hr_count_tokens(new, model = model)
    counts$text <- c(counts$text, new)
    counts$n <- c(counts$n, n)
    at <- match(text, counts$text)
  }
  as.integer(sum(counts$n[at]) + thinking_tokens(messages))
}

#' The indexes of the messages a strategy may cut: not a system message, not
#' among the last `recent`.
#' @noRd
context_cuttable <- function(messages, recent) {
  n <- length(messages)
  ok <- vapply(messages, function(m) !m$role %in% c("system", "developer"), logical(1))
  if (recent > 0L) ok[seq.int(max(1L, n - recent + 1L), n)] <- FALSE
  ok
}

#' The "none" strategy.
#' @noRd
context_none <- function(messages, ctx) list(messages = messages, events = list())

#' The "clear_tool_outputs" strategy: past the trigger, the oldest tool
#' results become stubs that keep their call id, until the messages are at or
#' under the keep share.
#' @noRd
context_clear_tool_outputs <- function(messages, ctx) {
  total <- context_tokens(messages, ctx$model, ctx$counts)
  if (total <= ctx$trigger * ctx$budget) return(list(messages = messages, events = list()))
  cuttable <- context_cuttable(messages, ctx$recent)
  cleared <- character(0)
  saved <- 0L
  for (i in which(cuttable)) {
    if (total <= ctx$keep * ctx$budget) break
    m <- messages[[i]]
    if (!identical(m$role, "tool") || startsWith(m$content, .hr_cleared_prefix)) next
    full <- context_tokens(list(m), ctx$model, ctx$counts)
    stub <- sprintf("%s: the result of call %s, %d tokens, was left out to save room. Call the tool again to see it.]",
                    .hr_cleared_prefix, m$tool_call_id, full)
    stub_tokens <- context_tokens(list(list(role = "tool", content = stub)), ctx$model, ctx$counts)
    if (stub_tokens >= full) next
    messages[[i]]$content <- stub
    total <- total - full + stub_tokens
    saved <- saved + full - stub_tokens
    cleared <- c(cleared, m$tool_call_id)
  }
  events <- if (length(cleared)) {
    list(list(point = "compaction", choice = "clear_tool_outputs", cleared = cleared,
              tokens_saved = saved, tokens_after = total, budget = ctx$budget,
              trigger = ctx$trigger, keep = ctx$keep))
  } else {
    list(list(point = "compaction", choice = "nothing_to_clear", tokens_after = total,
              budget = ctx$budget, trigger = ctx$trigger))
  }
  list(messages = messages, events = events)
}

#' What a tool call is, for telling a stale result: `path`, the file its
#' `path` argument names, or NA; `sig`, the tool's name with its arguments
#' in a fixed order, equal for two calls only when both are equal; `tests`,
#' whether the tool is one of `test_tools`; and `writes`, whether it is one
#' of `write_tools`. A test run names no file.
#' @noRd
context_call_key <- function(call, test_tools = "run_tests", write_tools = c("edit", "create")) {
  name <- as_chr1(call$name, "")
  # Marked first: in a C locale parse_json() reads a path with no encoding
  # mark as codes such as <c3>.
  raw <- mark_utf8(as_chr1(call$arguments, "{}"))
  # Two long ids that one double stands for are two different calls.
  args <- tryCatch(jsonlite::parse_json(json_quote_big(raw, "number "), simplifyVector = FALSE),
                   error = function(e) NULL)
  p <- if (is.list(args)) args[["path", exact = TRUE]] else NULL
  path <- if (is.character(p) && length(p) == 1L && !is.na(p) && nzchar(p)) p else NA_character_
  # Arguments that do not parse are compared as the text they came as.
  canon <- if (is.null(args)) trimws(raw) else {
    if (is.list(args) && !is.null(names(args))) args <- args[order(names(args))]
    as.character(jsonlite::toJSON(args, auto_unbox = TRUE, null = "null", digits = NA))
  }
  tests <- name %in% test_tools
  list(path = if (tests) NA_character_ else path, sig = paste(name, canon, sep = "\r"),
       tests = tests, writes = name %in% write_tools)
}

#' The "state_snapshot" strategy: past the trigger, clear the tool results a
#' later call made stale (the same call again, a later change to the same
#' file, or the same test run again), then the oldest results while still over the
#' keep share, and end with one message that states where the work stands.
#' @noRd
context_state_snapshot <- function(messages, ctx) {
  is_snap <- context_is_snapshot(messages)
  total <- context_tokens(messages[!is_snap], ctx$model, ctx$counts)
  if (total <= ctx$trigger * ctx$budget) return(list(messages = messages, events = list()))
  # The snapshot of an earlier request: the only place the start of a test
  # result is still written once that result was cleared.
  prior <- if (any(is_snap)) as_chr1(messages[[max(which(is_snap))]]$content, "") else ""
  messages <- messages[!is_snap]
  test_tools <- ctx$test_tools %||% "run_tests"
  write_tools <- ctx$write_tools %||% c("edit", "create")
  # Every call in order: id, tool, the file it names, what kind of call.
  calls <- list()
  call_at <- integer(0)
  for (i in seq_along(messages)) {
    for (cl in messages[[i]][["tool_calls", exact = TRUE]] %||% list()) {
      calls[[length(calls) + 1L]] <- c(list(id = as_chr1(cl$id, ""), name = as_chr1(cl$name, "")),
                                       context_call_key(cl, test_tools, write_tools))
      call_at <- c(call_at, i)
    }
  }
  result_at <- vapply(messages, function(m) {
    if (identical(m$role, "tool")) as_chr1(m$tool_call_id, "") else ""
  }, character(1))
  paths <- vapply(calls, function(cl) cl$path, character(1))
  sigs <- vapply(calls, function(cl) cl$sig, character(1))
  tests <- vapply(calls, function(cl) cl$tests, logical(1))
  writes <- vapply(calls, function(cl) cl$writes, logical(1))
  ids <- vapply(calls, function(cl) cl$id, character(1))
  # The message that holds each call's result, or NA. An id used once is
  # looked up as it is. When calls share an id, each takes the first result
  # of that id that follows it, comes before the next message calling with
  # that id, and no earlier call took.
  result_of <- match(ids, result_at)
  for (id in unique(ids[duplicated(ids)])) {
    taken <- integer(0)
    for (k in which(ids == id)) {
      later <- call_at[ids == id & call_at > call_at[[k]]]
      end <- if (length(later)) min(later) else length(messages) + 1L
      at <- which(result_at == id)
      at <- setdiff(at[at > call_at[[k]] & at < end], taken)
      result_of[[k]] <- if (length(at)) at[[1L]] else NA_integer_
      taken <- c(taken, result_of[[k]])
    }
  }
  # The messages as given: the snapshot reads the last test run's result
  # from these, before either clearing pass can replace it with a stub.
  given <- messages
  cuttable <- context_cuttable(messages, ctx$recent)
  stale <- character(0)
  saved <- 0L
  for (k in seq_along(calls)) {
    after <- seq_along(calls) > k
    # The first later call that makes this one's result stale, and why.
    why <- rep(NA_character_, length(calls))
    why[after & sigs == sigs[[k]]] <- "same"
    if (!is.na(paths[[k]])) why[after & writes & !is.na(paths) & paths == paths[[k]]] <- "file"
    # A test run is replaced only by the same test run made again: a later
    # run with other arguments (another file, another filter) says nothing
    # about this one's result.
    if (tests[[k]]) why[after & tests & sigs == sigs[[k]]] <- "tests"
    j <- which(!is.na(why))
    if (!length(j)) next
    j <- j[[1L]]
    i <- result_of[[k]]
    if (is.na(i) || !cuttable[[i]] || startsWith(messages[[i]]$content, .hr_cleared_prefix)) next
    full <- context_tokens(list(messages[[i]]), ctx$model, ctx$counts)
    reason <- switch(why[[j]],
                     tests = sprintf("call %s on (tests) came later", ids[[j]]),
                     file = sprintf("call %s on %s came later", ids[[j]], paths[[k]]),
                     sprintf("call %s made the same call again later", ids[[j]]))
    stub <- sprintf("%s: the result of call %s, %d tokens, was left out: %s.]",
                    .hr_cleared_prefix, ids[[k]], full, reason)
    stub_tokens <- context_tokens(list(list(role = "tool", content = stub)), ctx$model, ctx$counts)
    if (stub_tokens >= full) next
    messages[[i]]$content <- stub
    saved <- saved + full - stub_tokens
    stale <- c(stale, ids[[k]])
  }
  events <- list()
  if (length(stale)) {
    events[[1L]] <- list(point = "compaction", choice = "clear_stale_outputs", cleared = stale,
                         tokens_saved = saved, budget = ctx$budget, trigger = ctx$trigger)
  }
  # Still over the keep share: clear the oldest results, as clear_tool_outputs.
  rest <- context_clear_tool_outputs(messages, utils::modifyList(ctx, list(trigger = ctx$keep)))
  messages <- rest$messages
  events <- c(events, Filter(function(e) !identical(e$choice, "nothing_to_clear"), rest$events))
  snap <- context_snapshot_text(calls, paths, given, result_at, tests = tests, prior = prior,
                                result_of = result_of)
  if (!is.null(snap)) {
    messages <- c(messages, list(list(role = "user", content = snap, source = "snapshot")))
    events[[length(events) + 1L]] <- list(point = "compaction", choice = "state_snapshot",
                                          files = sum(!is.na(paths)))
  }
  list(messages = messages, events = events)
}

#' The text of the state snapshot: each file the calls touched with the
#' last call on it, and the first lines of the last test run's result.
#' `keys` is the file each call names (NA for none), `tests` whether each
#' call is a test run, and `messages` the messages before anything was
#' cleared at this request. A test result that an earlier request already
#' cleared is quoted from `prior`, the snapshot written then, when that
#' names the same call; otherwise the line says the result was cleared.
#' `result_of` is the message that holds each call's result, or NULL to
#' look each up by its id. NULL when the calls touched nothing.
#' @noRd
context_snapshot_text <- function(calls, keys, messages, result_at,
                                  tests = rep(FALSE, length(calls)), prior = "",
                                  result_of = NULL) {
  files <- unique(keys[!is.na(keys)])
  lines <- character(0)
  for (f in files) {
    k <- max(which(keys == f))
    lines <- c(lines, sprintf("- %s: last %s, call %s.", f, calls[[k]]$name, calls[[k]]$id))
  }
  if (any(tests)) {
    k <- max(which(tests))
    lead <- sprintf("- Last test run, call %s: ", calls[[k]]$id)
    i <- if (is.null(result_of)) match(calls[[k]]$id, result_at) else result_of[[k]]
    out <- if (is.na(i)) "no result yet" else {
      content <- as_chr1(messages[[i]]$content, "")
      if (startsWith(content, .hr_cleared_prefix)) {
        old <- strsplit(prior, "\n", fixed = TRUE)[[1]]
        old <- old[startsWith(old, lead)]
        kept <- if (length(old)) substring(old[[1L]], nchar(lead) + 1L) else ""
        if (nzchar(kept) && !startsWith(kept, .hr_cleared_prefix)) kept
        else "its result was cleared earlier; run the tests again to see it."
      } else {
        paste(utils::head(strsplit(content, "\n")[[1]], 3L), collapse = " / ")
      }
    }
    lines <- c(lines, paste0(lead, out))
  }
  if (!length(lines)) return(NULL)
  paste0(.hr_snapshot_prefix, "\n", paste(lines, collapse = "\n"),
         "\n", .hr_snapshot_close)
}

#' The "clear_then_summary" strategy: clear tool outputs, and if the messages
#' are still over the keep share, fold the oldest cuttable run into one
#' summary. The trigger is decided once, on the messages given. The run ends
#' before a tool result whose call it would leave behind, so no tool result
#' is ever sent without its call. A summary that is cut off, or no shorter
#' than the run it would replace, is not used.
#' @noRd
context_clear_then_summary <- function(messages, ctx) {
  # Decided on the messages given: clearing that brings them under the
  # trigger but leaves them over the keep share must not stop the fold.
  if (context_tokens(messages, ctx$model, ctx$counts) <= ctx$trigger * ctx$budget) {
    return(list(messages = messages, events = list()))
  }
  first <- context_clear_tool_outputs(messages, ctx)
  messages <- first$messages
  events <- first$events
  total <- context_tokens(messages, ctx$model, ctx$counts)
  if (total <= ctx$keep * ctx$budget) return(list(messages = messages, events = events))
  cuttable <- context_cuttable(messages, ctx$recent)
  idx <- which(cuttable)
  # Only a leading run of cuttable messages, after any system messages.
  start <- idx[1]
  if (is.na(start)) return(list(messages = messages, events = events))
  run <- start
  while (run[length(run)] + 1L <= length(messages) && cuttable[run[length(run)] + 1L]) {
    run <- c(run, run[length(run)] + 1L)
  }
  # Do not leave a tool result after the run without the call it answers.
  while (length(run) && run[length(run)] < length(messages) &&
         identical(messages[[run[length(run)] + 1L]]$role, "tool")) {
    run <- run[-length(run)]
  }
  if (length(run) < 2L) {
    events[[length(events) + 1L]] <- list(point = "compaction", choice = "summary_skipped",
                                          reason = "too few messages to fold")
    return(list(messages = messages, events = events))
  }
  if (is.null(ctx$client)) {
    events[[length(events) + 1L]] <- list(point = "compaction", choice = "summary_skipped",
                                          reason = "no client to write the summary")
    return(list(messages = messages, events = events))
  }
  folded <- messages[run]
  folded_tokens <- context_tokens(folded, ctx$model, ctx$counts)
  # A summary of this part was paid for and not used: asking again at every
  # request would pay again for the same answer.
  refused <- context_summary_rejected(ctx$trace)
  if (!is.null(refused) && folded_tokens < .hr_summary_regrow * refused) {
    events[[length(events) + 1L]] <- list(
      point = "compaction", choice = "summary_skipped",
      reason = "an earlier summary of this part was not used, and it has grown little since")
    return(list(messages = messages, events = events))
  }
  text <- paste(vapply(folded, function(m) {
    calls <- m[["tool_calls", exact = TRUE]]
    paste0(toupper(m$role), ": ", m$content,
           if (!is.null(calls)) paste0("\n(called ", paste(vapply(calls, function(cl) {
             sprintf("%s %s %s", cl$name, cl$id, cl$arguments)
           }, character(1)), collapse = "; "), ")") else "")
  }, character(1)), collapse = "\n\n")
  res <- hr_call(ctx$client, list(
    list(role = "system", content = ctx$summary_prompt %||% paste0(
      "Summarise this part of a coding session for the agent that continues it. Keep ",
      "every file path, decision, error message and open question. Plain text.")),
    list(role = "user", content = text)), model = ctx$summary_model,
    max_output = ctx$summary_max_output, trace = ctx$trace, label = "context.summary",
    effort = ctx$summary_effort)
  skip <- function(reason, ..., outcome = "rejected") {
    if (inherits(ctx$trace, "gr_trace")) {
      hr_trace_event(ctx$trace, "guard", guard = "summary", outcome = outcome, reason = reason,
                     folded_tokens = folded_tokens)
    }
    events[[length(events) + 1L]] <- list(point = "compaction", choice = "summary_skipped",
                                          reason = reason, ...)
    list(messages = messages, events = events)
  }
  if (!isTRUE(res$ok) || !nzchar(trimws(res$text))) {
    return(skip("the summary request failed", outcome = "failed"))
  }
  # A summary cut off at the output cap has lost its end: not used, as in a
  # conversation's summaries.
  if (identical(as_chr1(res$finish_reason, ""), "length")) {
    return(skip("the summary was cut off at the output cap"))
  }
  if (isTRUE(res$incomplete)) return(skip("the provider ended the summary early"))
  summary <- list(role = "user", content = paste0(.hr_summary_prefix, "\n", res$text),
                  source = "summary")
  summary_tokens <- context_tokens(list(summary), ctx$model, ctx$counts)
  if (summary_tokens >= folded_tokens) {
    return(skip("the summary is no shorter than the messages it replaces",
                summary_tokens = summary_tokens, folded_tokens = folded_tokens))
  }
  out <- c(messages[seq_len(run[1] - 1L)], list(summary),
           messages[seq.int(run[length(run)] + 1L, length.out = length(messages) - run[length(run)])])
  after <- context_tokens(out, ctx$model, ctx$counts)
  events[[length(events) + 1L]] <- list(point = "compaction", choice = "summary",
                                        messages_folded = length(run),
                                        tokens_before = total, tokens_after = after,
                                        budget = ctx$budget)
  list(messages = out, events = events)
}

# How much larger, in tokens, the part to fold must be than one whose summary
# was rejected before another summary is asked for. Each request of an agent
# adds a little to it, so "larger at all" would ask at every request.
.hr_summary_regrow <- 1.25

#' The tokens of the folded part whose summary was last rejected on this
#' trace, or NULL when none was, or one has been used since.
#' @noRd
context_summary_rejected <- function(trace) {
  if (!inherits(trace, "gr_trace")) return(NULL)
  for (s in rev(trace$steps)) {
    d <- s[["detail", exact = TRUE]]
    if (identical(s$label, "event.compaction") && "summary" %in% unlist(d$choices)) return(NULL)
    if (identical(s$label, "event.guard") && identical(d$guard, "summary") &&
        identical(d$outcome, "rejected")) {
      return(as_num1(d$folded_tokens, 0))
    }
  }
  NULL
}

#' The `set` of the context strategy kind. `fn` is a function of
#' (messages, ctx) returning list(messages, events), or NULL for a strategy
#' that only a conversation runs; `conversation` is a conversation packer.
#' @noRd
register_context_strategy <- function(name, fn, ..., description = "", calls = NULL,
                                      version = NULL, contract = NA_character_,
                                      conversation = NULL) {
  if (!is_nonblank(name)) gr_abort("A context strategy's name must be a non-empty string.",
                                   class = "gr_bad_setting")
  if (...length()) {
    gr_abort(sprintf("A context strategy takes no settings of its own: got %s.",
                     paste(names(list(...)), collapse = ", ")), class = "gr_bad_setting")
  }
  if (!is.null(fn) && (!is.function(fn) || length(formals(fn)) < 2L)) {
    gr_abort("A context strategy must be a function of (messages, ctx).",
             class = "gr_bad_setting")
  }
  if (is.null(fn) && is.null(conversation)) {
    gr_abort("A context strategy needs `fn`.", class = "gr_bad_setting")
  }
  if (!is.null(conversation) && !is.function(conversation)) {
    gr_abort("`conversation` must be a function.", class = "gr_bad_setting")
  }
  if (!is.character(description) || length(description) != 1L || is.na(description)) {
    gr_abort("`description` must be one string.", class = "gr_bad_setting")
  }
  entry <- list(name = name, fn = fn, description = description,
                calls = unique(calls %||% character(0)),
                messages = !is.null(fn), conversations = !is.null(conversation),
                conversation = conversation,
                version = version, contract = as_chr1(contract, NA_character_),
                code = module_code(list(fn, conversation), contract))
  registry_set("context_strategies", name, entry, state = hr_state)
}

#' The messages a strategy's conformance check runs on: a history well over
#' its trigger, with two tool exchanges and a constraint to restate.
#' @noRd
context_control_messages <- function() {
  long <- paste(rep("line of output that goes on", 80), collapse = "\n")
  list(list(role = "system", content = "You fix bugs."),
       list(role = "user", content = "Fix the failing test."),
       list(role = "assistant", content = "",
            tool_calls = list(list(id = "c1", name = "read_file", arguments = "{\"path\":\"a.R\"}"))),
       list(role = "tool", tool_call_id = "c1", content = long),
       list(role = "assistant", content = "",
            tool_calls = list(list(id = "c2", name = "run_tests", arguments = "{}"))),
       list(role = "tool", tool_call_id = "c2", content = long),
       list(role = "assistant", content = "The test fails on line 3."))
}

#' The rules a context strategy's conformance check applies.
#' @noRd
context_rules <- function(input) {
  ids_in <- function(msgs, what) {
    unlist(lapply(msgs, function(m) {
      if (what == "result") m[["tool_call_id", exact = TRUE]]
      else vapply(m[["tool_calls", exact = TRUE]] %||% list(), function(cl) cl$id, "")
    }), use.names = FALSE)
  }
  list(
    returns_messages = function(out) {
      ok <- is.list(out) && is.list(out$messages) && length(out$messages) > 0L &&
        all(vapply(out$messages, function(m) is.list(m) && is_nonblank(m$role), logical(1)))
      list(ok = ok, detail = if (ok) "" else "no list of messages came back")
    },
    events_shape = function(out) {
      ok <- is.list(out$events) && all(vapply(out$events, function(e) {
        is.list(e) && is_nonblank(e$point) && is_nonblank(e$choice)
      }, logical(1)))
      list(ok = ok, detail = if (ok) "" else "an event lacks `point` or `choice`")
    },
    results_have_calls = function(out) {
      orphans <- setdiff(ids_in(out$messages, "result"), ids_in(out$messages, "call"))
      list(ok = !length(orphans),
           detail = if (length(orphans)) paste("tool results without their call:",
                                               paste(orphans, collapse = ", ")) else "")
    },
    keeps_system = function(out) {
      sys_in <- Filter(function(m) identical(m$role, "system"), input)
      sys_out <- Filter(function(m) identical(m$role, "system"), out$messages)
      list(ok = identical(sys_in, sys_out), detail = "")
    },
    restates_constraints = function(out) {
      if (!isTRUE(out$changed)) {
        return(list(ok = NA, detail = "not checked: the strategy changed nothing"))
      }
      last <- out$messages[[length(out$messages)]]
      list(ok = startsWith(as_chr1(last$content, ""), .hr_constraints_prefix), detail = "")
    })
}

#' The `check` of the context strategy kind: run the strategy on the control
#' messages, or on `input`, under a small budget and one constraint.
#' @noRd
check_context_strategy <- function(name, client = NULL, input = NULL, ...) {
  entry <- registry_get("context_strategy", name)
  if (!is.function(entry$fn)) {
    gr_abort(sprintf("Context strategy '%s' works on conversations only and has no check.", name),
             class = "gr_bad_setting")
  }
  msgs <- normalise_messages(input %||% context_control_messages())
  ctx <- context_ctx(budget = 400, trigger = 0.7, keep = 0.5, recent = 1L,
                     constraints = hr_constraints("Never edit files under tests/."),
                     client = client, model = NULL, trace = NULL)
  hr_check_module(entry$fn, function() context_run(entry$fn, name, msgs, ctx),
                  rules = context_rules(msgs), kind = "context_strategy", name = name)
}

#' Register the built-in strategies, run by .onLoad(). The conversation
#' packers are the conversation's own, unchanged (conversation_pack()).
#' @noRd
register_builtin_context_strategies <- function() {
  register_context_strategy("none", context_none,
                            description = "Sends every message as it is.",
                            conversation = conversation_pack_none)
  register_context_strategy("clear_tool_outputs", context_clear_tool_outputs,
                            description = "Replaces old tool results with stubs that keep their call id.",
                            conversation = mask_pack)
  register_context_strategy("clear_then_summary", context_clear_then_summary,
                            description = "Clears old tool results, then folds the oldest messages into a summary.",
                            conversation = summary_pack)
  register_context_strategy("state_snapshot", context_state_snapshot,
                            description = "Clears tool results a later call made stale, then states the current state in one message.")
  register_context_strategy("summary", NULL,
                            description = paste("For hr_conversation(condense = \"summary\") only, not a",
                                                "value of context.strategy: folds runs of old turns into summaries."),
                            conversation = summary_pack)
  invisible(NULL)
}
