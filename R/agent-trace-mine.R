# agent-trace-mine.R: what one recorded agent run did, read from its trace
# alone: compactions and what they cut, repeated work, the largest turns,
# streaks of failures, and three surprises a person would want flagged. It
# reads only what the model was shown (visible test results, never hidden
# ones) and makes no model calls.

#' Phrases in a final message that claim the work is done. One vector, so a
#' change to it is one change.
#' @noRd
.ag_success_phrases <- c(
  "all tests pass", "all the tests pass", "tests now pass", "tests are passing",
  "tests pass now", "the fix is complete", "the bug is fixed", "this fixes the",
  "successfully fixed", "the issue is resolved", "the issue has been resolved",
  "the task is complete", "everything passes")

#' The steps of a trace in order: model requests and typed events.
#' @noRd
ag_mine_steps <- function(trace) {
  Filter(is.list, trace$steps %ag||% list())
}

#' The tool call each item answers, or NULL for an item that answers none.
#'
#' A provider may use a call id again in a later reply, so an id alone does
#' not name a call. The items are walked in order and an id stands for the
#' call of the latest reply that made it; calls of one reply that share an id
#' are answered in the order they were made. `made(item)` gives the calls an
#' item makes, `answers(item)` the id it answers.
#' @noRd
ag_pair_calls <- function(items, made, answers) {
  open <- list()
  out <- vector("list", length(items))
  for (i in seq_along(items)) {
    calls <- made(items[[i]]) %ag||% list()
    ids <- vapply(calls, function(cl) as.character(cl$id %ag||% ""), character(1))
    for (id in unique(ids[nzchar(ids)])) open[[id]] <- calls[ids == id]
    id <- as.character(answers(items[[i]]) %ag||% "")
    if (!nzchar(id) || is.null(open[[id]])) next
    out[[i]] <- open[[id]][[1L]]
    if (length(open[[id]]) > 1L) open[[id]] <- open[[id]][-1L]
  }
  out
}

#' The call behind each tool event of a trace's steps, in the steps' order;
#' NULL for any other step and for an event whose call is not on the trace.
#' @noRd
ag_step_calls <- function(steps) {
  ag_pair_calls(steps, function(s) if (is.list(s)) s$tool_calls, function(s) {
    if (is.list(s) && is.list(s$detail) && identical(as.character(s$detail$event %ag||% ""), "tool")) {
      s$detail$call_id
    }
  })
}

#' Which result each row of `cut` (from hr_context_removed()) took out, as a
#' key into `keys`, those of the tool events: NA for a row with no call id.
#'
#' An id with one result is its own key. When results share an id, the row's
#' text tells which one it is. A text none of them has is the stub of one
#' cut before. A row with no text is a result that was in no request yet, so
#' one newer than the last of the requests (`asked`, their steps).
#' @noRd
ag_mine_cut_keys <- function(cut, ids, keys, steps, texts, asked) {
  lf <- function(x) gsub("\r\n", "\n", x, fixed = TRUE)
  out <- as.character(cut$call_id)
  out[!nzchar(out)] <- NA_character_
  taken <- integer(0)
  for (i in which(out %in% ids[duplicated(ids)])) {
    all <- which(ids == out[i] & (is.na(steps) | is.na(cut$step[i]) | steps < cut$step[i]))
    if (!length(all)) next
    left <- setdiff(all, taken)
    same <- if (!is.na(cut$text[i])) left[lf(texts[left]) == lf(cut$text[i])] else {
      last <- max(0L, asked[which(asked < cut$step[i])])
      c(left[which(steps[left] > last)], left)
    }
    hit <- c(same, intersect(all, taken), all)[1L]
    taken <- union(taken, hit)
    out[i] <- keys[hit]
  }
  out
}

#' Whether a step is a typed event of the given type.
#' @noRd
ag_mine_is_event <- function(s, type) {
  identical(as.character(s$label %ag||% ""), paste0("event.", type))
}

#' Whether a step is a model request.
#' @noRd
ag_mine_is_request <- function(s) {
  is.list(s$prompt) && length(s$prompt) && is.null(s$kind)
}

#' The actions a compaction records for a message that left the context, as
#' hr_context_removed() names them.
#' @noRd
.ag_cut_actions <- c("stubbed", "removed", "summarised")

#' Path-like tokens and identifiers in a text: what a later step could need
#' from a result that was cut.
#' @noRd
ag_mine_names <- function(text) {
  text <- paste(text, collapse = "\n")
  if (!nzchar(text)) return(character(0))
  paths <- regmatches(text, gregexpr("[A-Za-z0-9_.-]*[A-Za-z0-9_-]/[A-Za-z0-9_./-]+|[A-Za-z0-9_-]+\\.[A-Za-z]{1,5}\\b",
                                     text, perl = TRUE))[[1]]
  words <- regmatches(text, gregexpr("\\b[A-Za-z_][A-Za-z0-9_]{5,}\\b", text, perl = TRUE))[[1]]
  ids <- words[grepl("_", words, fixed = TRUE) | grepl("[a-z][A-Z]", words, perl = TRUE)]
  unique(c(paths[nchar(paths) >= 3L], ids))
}

#' A failed tool event: a status other than ok, or a test run that did not
#' pass.
#' @noRd
ag_mine_failed <- function(d) {
  status <- as.character(d$status %ag||% "ok")
  if (!identical(status, "ok")) return(TRUE)
  identical(as.character(d$name %ag||% ""), "run_tests") &&
    !startsWith(as.character(d$observation %ag||% ""), "Tests: pass")
}

#' Runs of 2 or more TRUE values in a logical vector, as positions.
#' @noRd
ag_mine_streaks <- function(x) {
  r <- rle(as.logical(x))
  ends <- cumsum(r$lengths)
  starts <- ends - r$lengths + 1L
  keep <- r$values & r$lengths >= 2L
  data.frame(start = starts[keep], end = ends[keep], length = r$lengths[keep])
}

#' What a recorded agent run did
#'
#' `ag_trace_mine()` reads one agent run's trace and reports what it did and
#' where it went wrong: how often the context was compacted, how much of
#' what compaction cut was mentioned again later, repeated tool results and
#' calls, the largest turns, whether the run neared its budget, streaks of
#' failures, and three surprises. It reads the trace alone and calls no
#' model. Test results are the visible ones the model was shown; hidden
#' test results are never read.
#'
#' `recall_need` is an upper bound. A cut result counts as needed when a
#' file path or identifier in it (a word of 6 or more characters with an
#' underscore or an inner capital letter) appears in a later reply or tool
#' call. Mentioning a name is not proof the cut text was needed: the model
#' may have known it from elsewhere.
#'
#' A result counts as cut once, at the first compaction that took it out,
#' however many later compactions touched it again. The summary a compaction
#' writes is not a later reply: a name in it does not make a result needed.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()], as
#'   [ag_run()] writes it.
#' @param cut_actions Which recorded actions of [hr_context_removed()] count
#'   as a tool result cut from the context: any of `"stubbed"`, `"removed"`
#'   and `"summarised"` (folded into a summary). The default is all three.
#'   `c("stubbed", "removed")` leaves out results folded into a summary, as
#'   earlier versions did.
#' @return A list:
#' \describe{
#'   \item{`compactions`}{`count`, and `steps`, the steps they happened at.}
#'   \item{`recall_need`}{`cut`, the tool results compaction stubbed,
#'     removed or folded into a summary, `needed`, those whose paths or identifiers a later reply or
#'     call mentioned, and `share`, `needed` over `cut` (`NA` when nothing
#'     was cut).}
#'   \item{`duplicates`}{A data frame with two rows, told apart by `tools`
#'     (`"view"` and `"other"`): `results`, `duplicates` (results whose text,
#'     with white space made one space, an earlier result had), `tokens`,
#'     `duplicate_tokens` and `share`.}
#'   \item{`repeated_steps`}{A data frame of successful tool calls that
#'     repeat an earlier one with the same name and arguments: `step`,
#'     `name`, `first_step`, and `visible`, whether no compaction had cut
#'     the earlier result by then. A call whose request is not on the
#'     trace is no repeat, since its arguments are not known.}
#'   \item{`largest_turn`}{`tool_result` (its `step`, `name` and
#'     `tokens`), `reply` (its `step` and output `tokens`), and
#'     `after_compaction`, the tokens each compaction left.}
#'   \item{`near_budget`}{Whether the near-budget guard fired.}
#'   \item{`failure_streaks`}{A data frame of 2 or more consecutive failed
#'     tool calls, including `run_tests`. Tests from the repair loop do
#'     not count toward a streak. Columns are `from_step`, `to_step` and
#'     `length`.}
#'   \item{`has_visible_tests`}{Whether the run had visible tests: a
#'     `run_tests` call or a visible repair round.}
#'   \item{`surprises`}{A data frame of `kind`, `step` and `detail`.
#'     `regression`: a visible repair round passed fewer tests than an
#'     earlier one. `repeat_failure`: the same call, by name and arguments,
#'     failed twice in a row. `claimed_success`: the final reply claims
#'     success and the last visible test result did not pass.}
#' }
#' @seealso [ag_diagnose()] for a folder of runs, [ag_report()] and
#'   [hr_trace_html()] for the page of one run, [hr_context_removed()],
#'   [hr_context_replay()],
#'   `vignette("agent")`, section "One run in detail"
#' @family agent
#' @export
#' @examples
#' tr <- hr_trace()
#' hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
#'                observation = "Tests: fail. 2 of 5 failed.")
#' hr_trace_event(tr, "tool", name = "run_tests", call_id = "c2", status = "ok",
#'                observation = "Tests: fail. 2 of 5 failed.")
#' m <- ag_trace_mine(tr)
#' m$failure_streaks
#' m$has_visible_tests
ag_trace_mine <- function(trace, cut_actions = c("stubbed", "removed", "summarised")) {
  ag_plain_args()
  if (!inherits(trace, "gr_trace")) {
    ag_abort("`trace` must be a trace from hr_trace() or hr_trace_read().", "gr_bad_setting")
  }
  if (!is.character(cut_actions) || !length(cut_actions) || anyNA(cut_actions) ||
      !all(cut_actions %in% .ag_cut_actions)) {
    ag_abort(paste0("`cut_actions` must be one or more of: ",
                    paste0('"', .ag_cut_actions, '"', collapse = ", "), "."), "gr_bad_setting")
  }
  steps <- ag_mine_steps(trace)
  step_no <- function(s) as.integer(s$step %ag||% NA_integer_)
  num <- function(x) { x <- suppressWarnings(as.numeric(x %ag||% NA)); if (length(x)) x[1] else NA_real_ }

  # Tool events, each with the call it answers.
  is_tool <- vapply(steps, ag_mine_is_event, logical(1), type = "tool")
  tools <- steps[is_tool]
  tcall <- ag_step_calls(steps)[is_tool]
  tdet <- lapply(tools, function(s) s$detail %ag||% list())
  tname <- vapply(tdet, function(d) as.character(d$name %ag||% ""), character(1))
  tstep <- vapply(tools, step_no, integer(1))
  obs <- vapply(tdet, function(d) as.character(d$observation %ag||% ""), character(1))
  # A result is known by its call id, and by its place too when ids repeat.
  tid <- vapply(tdet, function(d) as.character(d$call_id %ag||% ""), character(1))
  tkey <- ifelse(tid %in% tid[duplicated(tid)] & nzchar(tid),
                 paste(tid, seq_along(tid), sep = "\r"), tid)

  # Compactions.
  comp <- Filter(function(s) ag_mine_is_event(s, "compaction"), steps)
  comp_steps <- vapply(comp, step_no, integer(1))
  after <- vapply(comp, function(s) num(s$detail$tokens_after), numeric(1))

  # What compaction cut, and when each call's result was first cut.
  removed <- hr_context_removed(trace)
  cut <- removed[removed$role %in% "tool" & removed$action %in% cut_actions, , drop = FALSE]
  # One row per result: a result stubbed at one compaction and folded into a
  # summary at a later one is recorded twice, the second time with the
  # stub's text. The first row has the text the model lost.
  asked <- vapply(Filter(ag_mine_is_request, steps), step_no, integer(1))
  cut_key <- ag_mine_cut_keys(cut, tid, tkey, tstep, obs, asked[!is.na(asked)])
  first <- is.na(cut_key) | !duplicated(cut_key)
  cut <- cut[first, , drop = FALSE]
  cut_key <- cut_key[first]
  cut_at <- list()
  for (i in which(!is.na(cut_key))) cut_at[[cut_key[i]]] <- cut$step[i]
  # The agent's own requests. A summary, or the review of a call it asked for,
  # is on the same trace and is not a reply of the agent.
  reqs <- steps[ag_diag_own_requests(steps) & vapply(steps, ag_mine_is_request, NA)]
  # Later mentions: replies and tool-call arguments, by step.
  said <- lapply(reqs, function(s) {
    args <- vapply(s$tool_calls %ag||% list(),
                   function(cl) as.character(cl$arguments %ag||% ""), character(1))
    list(step = step_no(s), text = paste(c(as.character(s$response %ag||% ""), args),
                                         collapse = "\n"))
  })
  needed <- 0L
  for (i in seq_len(nrow(cut))) {
    nm <- ag_mine_names(cut$text[i])
    if (!length(nm) || is.na(cut$step[i])) next
    later <- paste(vapply(Filter(function(x) isTRUE(x$step > cut$step[i]), said),
                          function(x) x$text, character(1)), collapse = "\n")
    if (nzchar(later) && any(vapply(nm, function(n) grepl(n, later, fixed = TRUE), logical(1)))) {
      needed <- needed + 1L
    }
  }

  # Results the model was shown before.
  norm <- gsub("[[:space:]]+", " ", trimws(obs))
  tok <- if (length(norm)) {
    vapply(norm, function(t) as.numeric(sum(hr_count_tokens(t))), numeric(1), USE.NAMES = FALSE)
  } else numeric(0)
  dup <- duplicated(norm) & nzchar(norm)
  dup_row <- function(lab, keep) {
    t <- sum(tok[keep])
    data.frame(tools = lab, results = sum(keep), duplicates = sum(dup & keep), tokens = t,
               duplicate_tokens = sum(tok[dup & keep]),
               share = if (t > 0) sum(tok[dup & keep]) / t else NA_real_,
               stringsAsFactors = FALSE)
  }
  duplicates <- rbind(dup_row("view", tname == "view"), dup_row("other", tname != "view"))

  # Repeated successful calls, and whether the first result was still there.
  failed <- vapply(tdet, ag_mine_failed, logical(1))
  keys <- paste(tname, vapply(tcall, function(cl) as.character(cl$arguments %ag||% ""),
                              character(1)), sep = "\r")
  # Nothing says what a call that is not on the trace was given, so it equals no other.
  unknown <- vapply(tcall, is.null, NA)
  keys[unknown] <- paste(keys[unknown], which(unknown), sep = "\r")
  rep_rows <- list()
  first_seen <- list()
  first_id <- list()
  for (i in seq_along(tdet)) {
    if (failed[i]) next
    k <- keys[i]
    if (!is.null(first_seen[[k]])) {
      id <- first_id[[k]]
      gone <- !is.null(cut_at[[id]]) && cut_at[[id]] < tstep[i]
      rep_rows[[length(rep_rows) + 1L]] <- data.frame(step = tstep[i], name = tname[i],
                                                      first_step = first_seen[[k]],
                                                      visible = !gone, stringsAsFactors = FALSE)
    } else {
      first_seen[[k]] <- tstep[i]
      first_id[[k]] <- tkey[i]
    }
  }
  repeated <- if (length(rep_rows)) do.call(rbind, rep_rows) else {
    data.frame(step = integer(0), name = character(0), first_step = integer(0),
               visible = logical(0))
  }

  # Largest turns.
  big <- if (length(tok)) which.max(tok) else integer(0)
  out_tok <- vapply(reqs, function(s) num(s$tokens$output), numeric(1))
  big_reply <- if (length(out_tok) && any(!is.na(out_tok))) which.max(out_tok) else integer(0)
  largest <- list(
    tool_result = if (length(big)) list(step = tstep[big], name = tname[big], tokens = tok[big])
                  else list(step = NA_integer_, name = NA_character_, tokens = NA_real_),
    reply = if (length(big_reply)) list(step = step_no(reqs[[big_reply]]),
                                        tokens = out_tok[big_reply])
            else list(step = NA_integer_, tokens = NA_real_),
    after_compaction = after)

  # Guards and repair rounds.
  guards <- Filter(function(s) ag_mine_is_event(s, "guard"), steps)
  near <- any(vapply(guards, function(s) identical(as.character(s$detail$guard %ag||% ""),
                                                   "near_budget"), logical(1)))
  repairs <- Filter(function(s) ag_mine_is_event(s, "repair"), steps)
  vis <- Filter(function(s) {
    d <- s$detail %ag||% list()
    !isTRUE(d$hidden) && as.character(d$outcome %ag||% "") %in% c("passed", "failed")
  }, repairs)

  # Failure streaks count tool calls, including run_tests.
  streak_pos <- ag_mine_streaks(failed)
  streaks <- data.frame(from_step = tstep[streak_pos$start], to_step = tstep[streak_pos$end],
                        length = streak_pos$length)
  tests_seen <- any(tname == "run_tests") || length(vis) > 0L

  # Surprises.
  sur <- list()
  add <- function(kind, step, detail) {
    sur[[length(sur) + 1L]] <<- data.frame(kind = kind, step = as.integer(step), detail = detail,
                                           stringsAsFactors = FALSE)
  }
  best <- NA_real_
  for (s in vis) {
    p <- num(s$detail$tests_passed)
    if (is.na(p)) next
    if (!is.na(best) && p < best) {
      add("regression", step_no(s),
          sprintf("Round %s passed %d tests; an earlier round passed %d.",
                  as.character(s$detail$round %ag||% "?"), as.integer(p), as.integer(best)))
    }
    best <- max(best, p, na.rm = TRUE)
  }
  for (i in seq_along(tdet)[-1]) {
    if (failed[i] && failed[i - 1L] && identical(keys[i], keys[i - 1L])) {
      add("repeat_failure", tstep[i], sprintf("`%s` failed twice in a row with the same arguments.",
                                              tname[i]))
    }
  }
  final <- if (length(reqs)) tolower(as.character(reqs[[length(reqs)]]$response %ag||% "")) else ""
  claims <- nzchar(final) && any(vapply(.ag_success_phrases, function(p) grepl(p, final, fixed = TRUE),
                                        logical(1)))
  last_visible <- NA
  test_events <- which(tname == "run_tests")
  last_tool_test <- if (length(test_events)) max(test_events) else NA_integer_
  last_repair <- if (length(vis)) vis[[length(vis)]] else NULL
  # The later of the last visible gate round and the last test run decides.
  if (!is.null(last_repair) &&
      (is.na(last_tool_test) || step_no(last_repair) > tstep[last_tool_test])) {
    last_visible <- identical(as.character(last_repair$detail$outcome), "passed")
  } else if (!is.na(last_tool_test)) {
    last_visible <- !failed[last_tool_test]
  }
  if (claims && identical(last_visible, FALSE)) {
    add("claimed_success", step_no(reqs[[length(reqs)]]),
        "The final reply claims success; the last visible test result did not pass.")
  }
  surprises <- if (length(sur)) do.call(rbind, sur) else {
    data.frame(kind = character(0), step = integer(0), detail = character(0))
  }

  list(compactions = list(count = length(comp), steps = comp_steps),
       recall_need = list(cut = nrow(cut), needed = needed,
                          share = if (nrow(cut)) needed / nrow(cut) else NA_real_),
       duplicates = duplicates, repeated_steps = repeated, largest_turn = largest,
       near_budget = near, failure_streaks = streaks, has_visible_tests = tests_seen,
       surprises = surprises)
}
