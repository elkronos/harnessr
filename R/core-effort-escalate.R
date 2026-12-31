# core-effort-escalate.R: reasoning effort that starts low and is raised for
# the next stage when something went wrong in the last one.
#
# A static map (core-effort-static.R) fixes each stage's effort before the run.
# An escalation policy starts every stage at its base effort and watches what
# the run records: a cut, a reply that is not the JSON asked for, a reply the
# caller names as a sign of trouble, an event the caller reports. At the next
# stage boundary, if one of the triggers fired, that stage is sent at the
# raised effort, once per run unless more raises are allowed. Effort changes
# only at a stage boundary, never part way through a stage, so the requests of
# one stage share an effort (and a provider's prompt cache). Each raise is
# written to the trace, and so is whether the raised stage fired the same
# triggers again.
#
# Nothing here is used unless a policy is passed as a call's `effort`, so a
# run without one records nothing new.

.hr_escalate_triggers <- c("truncated", "parse_failure", "schema_failure", "verify_failed",
                           "not_in_document", "unclear", "disagreement")

#' Reply finish reasons that mean the reply stopped at its cap.
#' @noRd
.hr_cut_off_finish <- c("length", "max_tokens", "max_output_tokens", "incomplete")

#' Raise reasoning effort for the next stage when a trigger fires
#'
#' A policy for a call's `effort` ([hr_call()]) or a read's `effort_mode`
#' ([gr_read_spec()]). Every stage starts at `base` (one level, or a map named
#' by call stem, resolved as a static effort is). When a trigger in `on`
#' fired during a stage, the next stage is sent at `to`. The stage after a
#' raised one goes back to `base` unless a trigger fired in the raised stage
#' too and a raise is left: at most `max_escalations` raises happen in one
#' run (one trace), so at the default of 1 it always goes back. A stage is a call label up to its second dot, with a
#' merge level (`.level2`), a summary level (`.L2`) and a judge's order
#' (`.o2`) left off, so `map.answer` and `reduce` are stages and
#' `reduce.level1` belongs to `reduce`.
#'
#' harnessr detects three triggers itself: `"truncated"` (a `"truncate"`
#' step of the trace, or a reply cut off at its output cap; a cut made while
#' a stage packs its requests belongs to that stage, including one made
#' before its first request),
#' `"parse_failure"` (a reply to one of harnessr's own structured requests,
#' such as `ctx$call_json()` in a benchmark arm, a judge or a document reader,
#' that is not JSON) and
#' `"schema_failure"` (one that does not fit the schema). [hr_call()] with a
#' `schema` does not parse its reply, so it fires neither: check the reply
#' and report it with [hr_effort_event()]. `replies` names
#' replies that are triggers: a named character vector from trigger to the
#' text a reply starts with, such as `c(not_in_document = "NOT_IN_DOCUMENT")`;
#' such a trigger fires when every request of the stage replied with it.
#' Other triggers (`"verify_failed"`, `"unclear"`, `"disagreement"`, or any
#' name of your own that you list in `on`) fire when the caller reports them
#' with [hr_effort_event()].
#'
#' The policy keeps its state on the run's trace, so a call without a trace
#' goes out at `base`. Each raise writes an `"effort.escalate"` step naming the triggers,
#' the stage they fired in and the stage raised; when the raised stage ends,
#' an `"effort.resolve"` step records whether it fired the same triggers again.
#' [hr_effort_log()] returns both as a table.
#'
#' @param base The starting effort: one level, or a character vector named
#'   by call stem.
#' @param to The raised effort, one level.
#' @param on The triggers that raise the next stage. The default is all of
#'   `"truncated"`, `"parse_failure"`, `"schema_failure"`, `"verify_failed"`,
#'   `"not_in_document"`, `"unclear"` and `"disagreement"`, plus the names in
#'   `replies`. List a trigger of your own here if you report it with
#'   [hr_effort_event()]. When you give `on`, a name in `replies` that it leaves
#'   out never raises a stage, and a warning says so.
#' @param max_escalations The most raises in one run: a whole number, 0 or
#'   more, or `Inf` for no limit.
#' @param replies `NULL`, or a named character vector from trigger name to
#'   the text a reply that signals it starts with.
#' @param x An `hr_effort_escalate`.
#' @param ... Ignored.
#' @return An object of class `hr_effort_escalate`.
#' @seealso [hr_effort_event()], [hr_effort_log()], [hr_effort_check()],
#'   [gr_read_spec()] for `effort_mode`,
#'   `vignette("effort")`, section "Effort that rises only when needed"
#' @family harness
#' @export
#' @examples
#' pol <- hr_effort_escalate(base = "low", to = "high",
#'                           replies = c(not_in_document = "NOT_IN_DOCUMENT"))
#' pol
#'
#' # A first stage that found nothing raises the second.
#' cl <- hr_mock_client(function(m, p) {
#'   if (identical(p$effort, "low") && grepl("first", m[[1]]$content)) {
#'     return("NOT_IN_DOCUMENT")
#'   }
#'   paste("done at", p$effort)
#' })
#' tr <- hr_trace()
#' hr_call(cl, "first step", model = "gpt-5.6-luna", trace = tr, label = "plan.draft",
#'         effort = pol)$text
#' hr_call(cl, "second step", model = "gpt-5.6-luna", trace = tr, label = "plan.final",
#'         effort = pol)$text
#' hr_effort_log(tr)
hr_effort_escalate <- function(base = "low", to = "high", on = .hr_escalate_triggers,
                               max_escalations = 1L, replies = NULL) {
  plain_args()
  base <- check_effort(base, "base")
  if (is.null(base)) gr_abort("`base` must be an effort.", class = "gr_bad_setting")
  if (!is.character(to) || length(to) != 1L || is.na(to) || !nzchar(trimws(to))) {
    gr_abort("`to` must be one effort level, such as \"high\".", class = "gr_bad_setting")
  }
  check_effort(to, "to")
  if (!is.character(on) || !length(on) || anyNA(on) || !all(nzchar(trimws(on)))) {
    gr_abort("`on` must name one or more triggers.", class = "gr_bad_setting")
  }
  ok <- is.numeric(max_escalations) && length(max_escalations) == 1L &&
    !is.na(max_escalations) && max_escalations >= 0 && max_escalations == round(max_escalations)
  if (!ok) gr_abort("`max_escalations` must be one whole number, 0 or more.",
                    class = "gr_bad_setting")
  if (!is.null(replies)) {
    rn <- names(replies)
    if (!is.character(replies) || anyNA(replies) || is.null(rn) || any(!nzchar(rn)) ||
        any(!nzchar(replies))) {
      gr_abort("`replies` must be a character vector of reply texts named by trigger.",
               class = "gr_bad_setting")
    }
    if (missing(on)) on <- c(on, rn)
    idle <- setdiff(rn, on)
    if (length(idle)) {
      gr_warn(sprintf("`replies` names %s, which `on` leaves out, so such a reply never raises a stage.",
                      paste0("'", idle, "'", collapse = ", ")), class = "hr_effort_reply_unused")
    }
  }
  # Inf means no limit, and a count above the integer range cannot be an
  # integer: both stay doubles, so the count is never NA.
  if (max_escalations <= .Machine$integer.max) max_escalations <- as.integer(max_escalations)
  structure(list(base = base, to = to, on = unique(on), max_escalations = max_escalations,
                 replies = replies), class = "hr_effort_escalate")
}

#' @rdname hr_effort_escalate
#' @export
print.hr_effort_escalate <- function(x, ...) {
  kn <- names(x$base) %||% rep("", length(x$base))
  base <- ifelse(nzchar(kn), paste0(kn, " = ", x$base), unname(x$base))
  cat("<hr_effort_escalate>\n")
  most <- if (is.finite(x$max_escalations)) {
    sprintf("at most %s time(s) a run", format(x$max_escalations, scientific = FALSE))
  } else {
    "with no limit on raises in a run"
  }
  cat(sprintf("  base: %s; raised to %s for the next stage, %s\n",
              paste(base, collapse = ", "), x$to, most))
  cat(sprintf("  on:   %s\n", paste(x$on, collapse = ", ")))
  invisible(x)
}

#' The stage a call label belongs to: up to its second dot, with a merge
#' level, a summary level or a judge's order left off.
#' @noRd
effort_stage <- function(label) {
  label <- sub("\\.(level[0-9]+|L[0-9]+|o[0-9]+)$", "", as_chr1(label, "call"))
  parts <- strsplit(label, ".", fixed = TRUE)[[1]]
  paste(utils::head(parts, 2L), collapse = ".")
}

#' The escalation state of a trace, made on first use.
#' @noRd
effort_state <- function(trace) {
  st <- get0("effort_state", envir = trace, inherits = FALSE)
  if (is.environment(st)) return(st)
  st <- effort_state_new(trace)
  trace_writable(trace)
  assign("effort_state", st, envir = trace)
  st
}

#' The state an escalation policy starts from on a trace that has none.
#' @noRd
effort_state_new <- function(trace) {
  st <- new.env(parent = emptyenv())
  st$stage <- NULL
  st$from <- length(trace$steps) + 1L
  # Cuts are counted from the trace's start: a cut made while the first stage
  # packed its first request belongs to that stage.
  st$cut_from <- 1L
  # Requests already on the trace were sent before the policy saw one: by a
  # batch whose items each had a trace of their own (gr_lapply()), folded in
  # since. They are the stage before this one, from the trace's start.
  reqs <- Filter(function(s) !identical(s$kind, "local") && !identical(s$kind, "embedding"),
                 trace$steps)
  if (length(reqs)) {
    st$stage <- effort_stage(reqs[[length(reqs)]]$label)
    st$from <- 1L
  }
  # The run's raised level, which a trace may be given in its meta.
  st$raised <- !is.null(trace$meta[["effort_raised", exact = TRUE]])
  st$raised_for <- character(0)
  st$escalations <- 0L
  st$calls <- 0L
  st$log <- list()
  # An item of a parallel batch: where the run stood when the batch was sent
  # (effort_handoff()), which its first request is decided from.
  handed <- trace$meta[["effort_batch", exact = TRUE]]
  if (!is.null(handed)) st$handed <- handed
  st
}

#' Where a run stands in its escalation, for the items of a parallel batch,
#' each of which has a trace of its own: the stage the run is in, whether it
#' is raised, every trigger that fired in it, and the raises made so far.
#' Reads the trace and changes nothing. The policy is not known here, so
#' which triggers count is for the item to say.
#' @noRd
effort_handoff <- function(trace) {
  st <- get0("effort_state", envir = trace, inherits = FALSE)
  if (!is.environment(st)) st <- effort_state_new(trace)
  # A batch made inside an item that has sent nothing yet.
  if (is.null(st$stage) && !is.null(st$handed)) return(st$handed)
  fired <- effort_fired(trace, st$from, list(replies = st$replies), st$cut_from %||% st$from)
  list(stage = st$stage, raised = isTRUE(st$raised), fired = as.character(fired),
       escalations = st$escalations)
}

#' The meta an item of a parallel batch starts from: the run's, with where
#' the run stands in its escalation.
#' @noRd
batch_meta <- function(trace) {
  if (!inherits(trace, "gr_trace")) return(list())
  meta <- trace$meta
  meta$effort_batch <- effort_handoff(trace)
  meta
}

#' An item's first request, decided as the run would have decided it: in the
#' run's own stage nothing moves, and a new stage is raised when a trigger
#' fired in the run's and a raise is left. The raise is the run's, logged
#' there by effort_batch_stage(), so nothing is logged on the item's trace.
#' @noRd
effort_take_handoff <- function(st, policy, stage) {
  h <- st$handed
  st$escalations <- h$escalations
  if (is.null(h$stage) || identical(stage, h$stage)) {
    st$raised <- isTRUE(h$raised)
  } else {
    st$raised <- length(intersect(h$fired, policy$on)) > 0L &&
      h$escalations < policy$max_escalations
    if (st$raised) st$escalations <- st$escalations + 1L
  }
  # For the run, once the batch is back.
  st$batch <- list(stage = stage, policy = policy)
  invisible(NULL)
}

#' Move a run across the stage boundary a parallel batch made, before the
#' batch's steps are folded in: the raise is settled and logged on the run
#' once, however many items the batch had, and the batch's requests count
#' towards its stage. `children` are the traces about to be folded in; with
#' no escalation policy on any of them nothing changes.
#' @noRd
effort_batch_stage <- function(trace, children) {
  if (!inherits(trace, "gr_trace")) return(invisible(NULL))
  kids <- Filter(function(k) !is.null(k$batch), lapply(children, function(child) {
    if (inherits(child, "gr_trace")) get0("effort_state", envir = child, inherits = FALSE)
  }))
  if (!length(kids)) return(invisible(NULL))
  st <- effort_state(trace)
  stages <- vapply(kids, function(k) k$batch$stage, character(1))
  # The items decided with the replies the run's state held (effort_handoff()).
  policy <- kids[[1L]]$batch$policy
  replies <- policy$replies
  policy["replies"] <- list(st$replies)
  if (is.null(st$stage)) {
    st$stage <- stages[[1L]]
  } else if (!all(stages == st$stage)) {
    effort_boundary(st, policy, stages[stages != st$stage][[1L]], trace)
  }
  st$replies <- replies
  st$calls <- st$calls + sum(vapply(kids, function(k) {
    if (identical(k$stage, k$batch$stage)) k$calls else 1L
  }, integer(1)))
  invisible(NULL)
}

#' The escalation state of a trace as plain fields, for hr_trace_save(), or
#' NULL when no escalation policy sent a request on the trace. Lists stay
#' arrays at every length, so effort_state_from_json() reads one shape.
#' @noRd
effort_state_list <- function(trace) {
  st <- get0("effort_state", envir = trace, inherits = FALSE)
  if (!is.environment(st)) return(NULL)
  list(stage = st$stage, from = st$from, cut_from = st$cut_from, raised = isTRUE(st$raised),
       raised_for = I(as.character(st$raised_for)), escalations = st$escalations,
       calls = st$calls, replies = if (length(st$replies)) as.list(st$replies),
       log = lapply(st$log, function(r) {
         list(after = r$after, stage = r$stage, triggers = r$triggers, to = r$to,
              resolved = r$resolved, calls = r$calls)
       }))
}

#' The fields of a saved escalation state and the JSON type each must have,
#' as .hr_trace_types.
#' @noRd
.hr_effort_state_types <- c(stage = "string", from = "count", cut_from = "count",
                            raised = "flag", raised_for = "array", escalations = "count",
                            calls = "count", replies = "object", log = "array")

#' An escalation state read from a saved trace, as the environment the
#' policy kept, or NULL. A field that is missing reads as the policy's
#' starting value.
#' @noRd
effort_state_from_json <- function(x) {
  if (is.null(x)) return(NULL)
  check_json_types(x, .hr_effort_state_types, "effort_state$")
  strings <- function(v, where) {
    if (!all(vapply(v, function(s) is.character(s) && length(s) == 1L, logical(1)))) {
      gr_abort(sprintf("The trace's `effort_state$%s` must hold strings.", where),
               class = "gr_replay_unreadable")
    }
    vapply(v, identity, character(1), USE.NAMES = FALSE)
  }
  st <- new.env(parent = emptyenv())
  st$stage <- x[["stage"]]
  st$from <- as_int1(x[["from"]], 1L)
  st$cut_from <- as_int1(x[["cut_from"]], 1L)
  st$raised <- isTRUE(x[["raised"]])
  st$raised_for <- strings(x[["raised_for"]] %||% list(), "raised_for")
  st$escalations <- as_int1(x[["escalations"]], 0L)
  st$calls <- as_int1(x[["calls"]], 0L)
  rep <- x[["replies"]]
  st$replies <- if (length(rep)) stats::setNames(strings(rep, "replies"), names(rep))
  st$log <- effort_rows_from_json(x[["log"]], "effort_state$log")
  st
}

#' The raises of a saved trace, each as the policy logged it. `where` names
#' the field for an error.
#' @noRd
effort_rows_from_json <- function(x, where) {
  lapply(seq_along(x), function(i) {
    r <- x[[i]]
    if (!json_type_ok(r, "object") || is.null(r)) {
      gr_abort(sprintf("The trace's `%s[[%d]]` must be a set of named fields.", where, i),
               class = "gr_replay_unreadable")
    }
    check_json_types(r, c(after = "string", stage = "string", triggers = "string", to = "string",
                          resolved = "flag", calls = "count", before = "count"),
                     sprintf("%s[[%d]]$", where, i))
    row <- list(after = as_chr1(r[["after"]], NA_character_),
                stage = as_chr1(r[["stage"]], NA_character_),
                triggers = as_chr1(r[["triggers"]], ""), to = as_chr1(r[["to"]], NA_character_),
                resolved = if (is.null(r[["resolved"]])) NA else r[["resolved"]],
                calls = as_int1(r[["calls"]], NA_integer_))
    if (!is.null(r[["before"]])) row$before <- as_int1(r[["before"]], 0L)
    row
  })
}

#' Keep the raises of a trace on the one it is folded into, settled, and
#' apart from that trace's own state, which decides its later stages.
#' `before` is how many raises of its own the trace had made by then.
#' @noRd
effort_fold <- function(parent, child) {
  log <- hr_effort_log(child)
  if (!nrow(log)) return(invisible(NULL))
  st <- get0("effort_state", envir = parent, inherits = FALSE)
  own <- if (is.environment(st)) length(st$log) else 0L
  parent$effort_folded <- c(parent$effort_folded, lapply(seq_len(nrow(log)), function(i) {
    c(as.list(log[i, c("after", "stage", "triggers", "to", "resolved", "calls")]),
      list(before = own))
  }))
  invisible(NULL)
}

#' The triggers that fired in a stage. Requests and reported events count
#' from step `from` on. A cut belongs to the stage whose request it was made
#' for: it counts from `cut_from` up to the stage's last request, and a cut
#' after that request was made while the next stage packed its first one.
#' Returns the triggers with attribute `"cut_to"`, the last step counted for
#' cuts, and `"sent"`, the requests on the trace that belong to `stage`. A
#' policy with no `on` gives every trigger that fired.
#' @noRd
effort_fired <- function(trace, from, policy, cut_from = from, stage = NULL) {
  steps <- trace$steps
  n <- length(steps)
  is_req <- vapply(steps, function(s) !identical(s$kind, "local") &&
                     !identical(s$kind, "embedding"), logical(1))
  last_req <- if (from <= n) which(is_req & seq_len(n) >= from) else integer(0)
  cut_to <- if (length(last_req)) max(last_req) else from - 1L
  fired <- character(0)
  reqs <- list()
  lo <- min(from, cut_from)
  for (i in seq_len(max(n - lo + 1L, 0L)) + lo - 1L) {
    s <- steps[[i]]
    lab <- as_chr1(s$label, "")
    if (identical(s$kind, "local")) {
      if (identical(lab, "truncate") && i >= cut_from && i <= cut_to) {
        fired <- c(fired, "truncated")
      }
      if (identical(lab, "effort.event") && i >= from) {
        fired <- c(fired, as_chr1(s$detail$event, ""))
      }
      next
    }
    if (i < from) next
    if (identical(s$kind, "embedding")) next
    reqs[[length(reqs) + 1L]] <- s
    if (tolower(as_chr1(s$finish_reason, "")) %in% .hr_cut_off_finish) {
      fired <- c(fired, "truncated")
    }
  }
  rep <- policy$replies
  if (length(rep) && length(reqs)) {
    texts <- trimws(vapply(reqs, function(s) as_chr1(s[["response", exact = TRUE]], ""), character(1)))
    for (k in seq_along(rep)) {
      if (all(startsWith(texts, rep[[k]]))) fired <- c(fired, names(rep)[k])
    }
  }
  fired <- unique(fired[nzchar(fired)])
  sent <- sum(vapply(reqs, function(s) identical(effort_stage(s$label), stage), logical(1)))
  structure(if (is.null(policy$on)) fired else intersect(fired, policy$on), cut_to = cut_to, sent = sent)
}

#' The effort one call goes out with under an escalation policy, moving the
#' trace's state across a stage boundary first when the call starts a new
#' stage.
#' @noRd
escalate_effort <- function(policy, label, trace) {
  if (!inherits(trace, "gr_trace")) return(effort_for(policy$base, label))
  st <- effort_state(trace)
  st$replies <- policy$replies
  stage <- effort_stage(label)
  if (is.null(st$stage)) {
    st$stage <- stage
    if (!is.null(st$handed)) effort_take_handoff(st, policy, stage)
  } else if (!identical(stage, st$stage)) {
    effort_boundary(st, policy, stage, trace)
  }
  st$calls <- st$calls + 1L
  if (isTRUE(st$raised)) policy$to else effort_for(policy$base, label)
}

#' A stage boundary: settle the raise that ended, then raise the next stage
#' when a trigger fired in the one that ended.
#' @noRd
effort_boundary <- function(st, policy, stage, trace) {
  trace_writable(trace)
  fired <- effort_fired(trace, st$from, policy, st$cut_from %||% st$from, st$stage)
  cut_to <- attr(fired, "cut_to")
  # A request a cap refused was counted when its effort was chosen and is not
  # on the trace.
  calls <- min(st$calls, attr(fired, "sent"))
  fired <- as.character(fired)
  if (isTRUE(st$raised) && length(st$log)) {
    k <- length(st$log)
    again <- intersect(st$raised_for, fired)
    # With nothing sent raised, no trigger could fire again: not known.
    resolved <- if (calls > 0L) !length(again) else NA
    st$log[[k]]$resolved <- resolved
    st$log[[k]]$calls <- calls
    trace_note(trace, "effort.resolve", list(stage = st$stage, triggers = st$raised_for,
                                             resolved = resolved, calls = calls))
  }
  raise <- length(fired) > 0L && st$escalations < policy$max_escalations
  if (raise) {
    st$escalations <- st$escalations + 1L
    st$raised <- TRUE
    st$raised_for <- fired
    st$log[[length(st$log) + 1L]] <- list(after = st$stage, stage = stage,
                                          triggers = paste(fired, collapse = ", "),
                                          to = policy$to, resolved = NA, calls = NA_integer_)
    trace_note(trace, "effort.escalate", list(after = st$stage, stage = stage, triggers = fired,
                                              to = policy$to))
    trace$meta$effort_raised <- policy$to
  } else {
    st$raised <- FALSE
    st$raised_for <- character(0)
    if (!is.null(trace$meta[["effort_raised", exact = TRUE]])) trace$meta$effort_raised <- NULL
  }
  st$stage <- stage
  st$calls <- 0L
  # The cuts after the ended stage's last request were made for this one.
  st$cut_from <- cut_to + 1L
  st$from <- length(trace$steps) + 1L
  invisible(NULL)
}

#' Report a trigger for an effort escalation
#'
#' `hr_effort_event()` records an event a caller detects, such as a quotation that failed
#' verification (`"verify_failed"`), a decision left `"unclear"` or members
#' that disagree (`"disagreement"`), as an `"effort.event"` step of the
#' trace. An [hr_effort_escalate()] policy reads it at the next stage
#' boundary. Nothing is written unless an escalation policy has already sent
#' a request on this trace, so a run without one records nothing new.
#'
#' @param trace A `gr_trace`, or `NULL`.
#' @param event The trigger's name, one string.
#' @param ... Further detail for the step, each name given once.
#' @return `TRUE` when the event was recorded, invisibly.
#' @seealso [hr_effort_escalate()], [hr_effort_log()],
#'   `vignette("effort")`, section "Reporting a trigger: `hr_effort_event()`"
#' @family harness
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) paste("effort:", p$effort))
#' pol <- hr_effort_escalate(base = "low", to = "high")
#' tr <- hr_trace()
#' hr_call(cl, "draft", model = "gpt-5.6-luna", trace = tr, label = "plan.draft",
#'         effort = pol)$text
#' hr_effort_event(tr, "disagreement")   # your own check failed
#' hr_call(cl, "final", model = "gpt-5.6-luna", trace = tr, label = "plan.final",
#'         effort = pol)$text
hr_effort_event <- function(trace, event, ...) {
  if (!is.character(event) || length(event) != 1L || is.na(event) || !nzchar(event)) {
    gr_abort("`event` must be one trigger name.", class = "gr_bad_setting")
  }
  trace_writable(trace)
  refuse_repeats(list(...), "in the event")
  if (!inherits(trace, "gr_trace") ||
      !is.environment(get0("effort_state", envir = trace, inherits = FALSE))) {
    return(invisible(FALSE))
  }
  trace_note(trace, "effort.event", c(list(event = event), plain_values(list(...))))
  invisible(TRUE)
}

#' The effort raises of a run
#'
#' One row per raise an [hr_effort_escalate()] policy made on a trace: `after`
#' (the stage the triggers fired in), `stage` (the stage sent raised),
#' `triggers`, `to` (the raised effort), `calls` (the requests the raised
#' stage sent; one that a cap refused is not counted) and `resolved` (whether
#' the raised stage fired none of the same triggers, `NA` when it sent no
#' request). `hr_effort_log()` settles a raise in the run's last stage from
#' the trace as it stands now. A trace that others were folded into, as a
#' corpus run's holds the trace of each document, lists their raises too.
#'
#' @param trace A `gr_trace`.
#' @return A data frame, with no rows when nothing was raised.
#' @seealso [hr_effort_escalate()], [hr_effort_check()],
#'   `vignette("effort")`, section "The log: `hr_effort_log()`"
#' @family harness
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) paste("effort:", p$effort))
#' pol <- hr_effort_escalate(base = "low", to = "high")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "draft", model = "gpt-5.6-luna", trace = tr, label = "plan.draft",
#'                   effort = pol))
#' hr_effort_event(tr, "disagreement")
#' invisible(hr_call(cl, "final", model = "gpt-5.6-luna", trace = tr, label = "plan.final",
#'                   effort = pol))
#' hr_effort_log(tr)
hr_effort_log <- function(trace) {
  empty <- data.frame(after = character(0), stage = character(0), triggers = character(0),
                      to = character(0), calls = integer(0), resolved = logical(0),
                      stringsAsFactors = FALSE)
  if (!inherits(trace, "gr_trace")) return(empty)
  st <- get0("effort_state", envir = trace, inherits = FALSE)
  log <- if (is.environment(st)) st$log
  folded <- get0("effort_folded", envir = trace, inherits = FALSE)
  if (!length(log) && !length(folded)) return(empty)
  k <- length(log)
  if (k && is.na(log[[k]]$resolved) && isTRUE(st$raised)) {
    # The run ended in the raised stage: settle it from what it recorded.
    # By the names the state holds, since a name may hold the ", " they are
    # joined with. A saved state without them has the joined text alone.
    on <- if (length(st$raised_for)) st$raised_for else {
      strsplit(log[[k]]$triggers, ", ", fixed = TRUE)[[1]]
    }
    pol <- list(on = on, replies = st$replies)
    fired <- effort_fired(trace, st$from, pol, st$cut_from %||% st$from, st$stage)
    calls <- min(st$calls, attr(fired, "sent"))
    log[[k]]$resolved <- if (calls > 0L) !length(intersect(on, as.character(fired))) else NA
    log[[k]]$calls <- calls
  }
  if (length(folded)) {
    # Each folded raise after the run's own raises made before it was folded in.
    before <- vapply(folded, function(r) as_int1(r$before, 0L), integer(1))
    log <- c(log, folded)[order(c(seq_len(k), before + 0.5))]
  }
  data.frame(after = vapply(log, function(r) r$after, ""),
             stage = vapply(log, function(r) r$stage, ""),
             triggers = vapply(log, function(r) r$triggers, ""),
             to = vapply(log, function(r) r$to, ""),
             calls = vapply(log, function(r) as_int1(r$calls, NA_integer_), integer(1)),
             resolved = vapply(log, function(r) as.logical(r$resolved), logical(1)),
             stringsAsFactors = FALSE)
}
