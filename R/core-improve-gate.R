# core-improve-gate.R: stage 2 of self-improvement. A change is proposed and
# registered before it is tested, tested on tasks it was not found on, and
# adopted only when a person signs off.
#
# A gain found while searching for a change is usually larger than the gain
# on tasks the search never saw, so the gate looks only at held-out tasks.
# The proposal fixes its contrast, its margin and its budget before any run
# of the gate's experiment starts, and the gate refuses an experiment that
# began before the proposal was registered, one that reuses a search task,
# and one that spent more than the proposal allowed. Nothing here changes a
# default: a passed gate is a result for a person to sign, and a signature is
# a record, not an action.

#' Propose a change, registered before it is tested
#'
#' `hr_propose()` records a proposed change as a contrast between two arms
#' (see [hr_contrast()]), with the tasks it was found on, so [hr_gate()] can
#' keep them out, and the most its test may spend. The proposal is hashed
#' and time-stamped when it is made; [hr_gate()] refuses one whose content
#' changed since, and an experiment that started before it.
#'
#' @param name A short name for the proposal.
#' @param contrast An [hr_contrast()]: the arm with the change (`new`), the
#'   arm without it (`reference`), the margin, and whether `new` must also
#'   be cheaper.
#' @param change What the change is: a named list of the settings the new
#'   arm changes, or a string describing it.
#' @param hypothesis One sentence: what the change should do, and why.
#' @param search_tasks The ids of the tasks the change was found or tuned
#'   on. The gate's experiment may not use any of them.
#' @param max_usd The most the gate's experiment may spend, in US dollars.
#' @return An object of class `hr_proposal`: a list of the arguments with
#'   `registered_at` (UTC) and `hash`.
#' @seealso [hr_gate()], [hr_signoff()], [hr_findings()]
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("shorter-prompt", hr_contrast("short", "reference", margin = 0.05),
#'                 change = list(prompt = "short"),
#'                 hypothesis = "A shorter system prompt costs less and passes as often.",
#'                 search_tasks = c("t1", "t2"), max_usd = 20)
#' p
hr_propose <- function(name, contrast, change, hypothesis, search_tasks = character(0),
                       max_usd) {
  if (!is_nonblank(name)) gr_abort("`name` must be a non-empty string.", class = "gr_bad_setting")
  if (!inherits(contrast, "hr_contrast")) {
    gr_abort("`contrast` must come from hr_contrast().", class = "gr_bad_setting")
  }
  if (!(is.list(change) && length(change) && !is.null(names(change))) && !is_nonblank(change)) {
    gr_abort("`change` must be a named list of settings or a description.",
             class = "gr_bad_setting")
  }
  if (!is_nonblank(hypothesis)) {
    gr_abort("`hypothesis` must say what the change should do.", class = "gr_bad_setting")
  }
  if (!is.character(search_tasks) || anyNA(search_tasks)) {
    gr_abort("`search_tasks` must be a character vector of task ids.", class = "gr_bad_setting")
  }
  if (missing(max_usd) || !is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) ||
      max_usd <= 0 || !is.finite(max_usd)) {
    gr_abort("`max_usd` must be one positive, finite number of US dollars.",
             class = "gr_bad_setting")
  }
  p <- list(name = name, contrast = unclass(contrast), change = change,
            hypothesis = hypothesis, search_tasks = sort(unique(search_tasks)),
            max_usd = max_usd,
            registered_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  p$hash <- proposal_hash(p)
  structure(p, class = "hr_proposal")
}

#' The hash of a proposal's content, everything but the hash itself.
#' @noRd
proposal_hash <- function(p) {
  p <- unclass(p)
  p$hash <- NULL
  hr_hash(p)
}

#' @export
print.hr_proposal <- function(x, ...) {
  cat(sprintf("<hr_proposal> %s: %s vs %s, margin %s%s\n", x$name, x$contrast$new,
              x$contrast$reference, format(x$contrast$margin),
              if (isTRUE(x$contrast$cost_test)) ", and cheaper" else ""))
  cat(sprintf("  %s\n  registered %s, at most %s US dollars, %d search task(s) held out\n",
              x$hypothesis, x$registered_at, format(x$max_usd), length(x$search_tasks)))
  invisible(x)
}

#' Decide a proposal on held-out tasks
#'
#' `hr_gate()` tests a [hr_propose()] proposal on an experiment run after it
#' was registered, on tasks it was not found on. For each task it takes the
#' mean result of each arm over the seeds, and the difference, new minus
#' reference; the mean difference has a cluster-robust standard error over
#' the tasks' clusters (each task its own cluster when the runs record
#' none), with a t interval on C - 1 degrees of freedom. The proposal passes
#' when the lower end of the interval is above minus the margin, and, when
#' its contrast asks for it, when the new arm also cost less per run.
#'
#' The gate refuses, with an error, a proposal whose content changed since
#' it was made (`hr_proposal_changed`), an experiment with a run that started
#' before the proposal was registered (`hr_registration_after_scoring`;
#' each run's `started` stamp is read with its UTC offset, such as `-0600`,
#' and one with no offset as UTC), one
#' that uses a task the change was found on (`hr_gate_not_heldout`), and one
#' that spent more than the proposal allowed (`hr_gate_over_budget`).
#'
#' @param proposal An [hr_propose()] proposal.
#' @param experiment The gate's experiment: its result, its runs or its
#'   folder, with both arms of the contrast.
#' @param conf The confidence level of the interval.
#' @return An object of class `hr_gate`: a list with `verdict` (`"pass"` or
#'   `"fail"`), `reasons` (why it failed), `estimate`, `lower`, `upper`,
#'   `tasks`, `clusters`, `margin`, `cost` (mean cost per run of each arm),
#'   `proposal_hash` and `hash`.
#' @seealso [hr_propose()], [hr_signoff()]
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 search_tasks = "s1", max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 6), task = rep(paste0("h", 1:6), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 6))
#' g <- hr_gate(p, runs)
#' g
#' hr_signoff(g, by = "A. Person")
hr_gate <- function(proposal, experiment, conf = 0.95) {
  if (!inherits(proposal, "hr_proposal")) {
    gr_abort("`proposal` must come from hr_propose().", class = "gr_bad_setting")
  }
  if (!identical(proposal_hash(proposal), proposal$hash)) {
    gr_abort("The proposal changed after it was registered; register it again.",
             class = c("hr_proposal_changed", "gr_bad_setting"))
  }
  if (!is.numeric(conf) || length(conf) != 1L || is.na(conf) || conf <= 0.5 || conf >= 1) {
    gr_abort("`conf` must be a number in (0.5, 1).", class = "gr_bad_setting")
  }
  runs <- improve_runs(experiment)
  ct <- proposal$contrast
  missing_arms <- setdiff(c(ct$new, ct$reference), runs$arm)
  if (length(missing_arms)) {
    gr_abort(sprintf("The experiment has no runs of arm(s) %s.", paste(missing_arms, collapse = ", ")),
             class = "gr_bad_setting")
  }
  runs <- runs[runs$arm %in% c(ct$new, ct$reference), , drop = FALSE]
  reg <- improve_parse_time(proposal$registered_at)
  if (!is.null(runs$started)) {
    started <- improve_parse_time(runs$started)
    if (any(!is.na(started) & started < reg)) {
      gr_abort(paste("A run of the experiment started before the proposal was registered;",
                     "a gate decides only on runs made after it."),
               class = c("hr_registration_after_scoring", "gr_bad_setting"))
    }
  }
  reused <- intersect(unique(runs$task), proposal$search_tasks)
  if (length(reused)) {
    gr_abort(sprintf("The experiment uses %d task(s) the change was found on: %s.",
                     length(reused), improve_list(reused)),
             class = c("hr_gate_not_heldout", "gr_bad_setting"))
  }
  usd <- suppressWarnings(as.numeric(runs$spent_usd))
  spent <- sum(usd, na.rm = TRUE)
  if (spent > proposal$max_usd + 1e-9) {
    gr_abort(sprintf("The experiment spent %s US dollars, more than the %s the proposal allowed.",
                     format(signif(spent, 4)), format(proposal$max_usd)),
             class = c("hr_gate_over_budget", "gr_bad_setting"))
  }
  scored <- runs[!is.na(runs$correct), , drop = FALSE]
  scored$correct <- as.numeric(as.logical(scored$correct))
  by_task <- function(arm) tapply(scored$correct[scored$arm == arm], scored$task[scored$arm == arm], mean)
  a <- by_task(ct$new)
  b <- by_task(ct$reference)
  tasks <- intersect(names(a), names(b))
  if (length(tasks) < 2L) {
    gr_abort("The gate needs at least two tasks scored under both arms.", class = "gr_bad_setting")
  }
  d <- unname(a[tasks] - b[tasks])
  cl <- if (!is.null(scored$cluster)) {
    vapply(tasks, function(t) as.character(scored$cluster[scored$task == t][1]), character(1))
  } else tasks
  cl[is.na(cl)] <- tasks[is.na(cl)]
  est <- mean(d)
  n <- length(d)
  C <- length(unique(cl))
  if (C < 2L) gr_abort("The gate needs tasks from at least two clusters.", class = "gr_bad_setting")
  s <- rowsum(d - est, cl)
  se <- sqrt(sum(s^2) / n^2 * C / (C - 1))
  tq <- stats::qt(1 - (1 - conf) / 2, df = C - 1)
  lower <- est - tq * se
  upper <- est + tq * se
  cost <- c(new = mean(usd[runs$arm == ct$new], na.rm = TRUE),
            reference = mean(usd[runs$arm == ct$reference], na.rm = TRUE))
  reasons <- character(0)
  if (!(lower > -ct$margin)) {
    reasons <- c(reasons, sprintf("the lower end of the interval, %s, is not above minus the margin, %s",
                                  format(round(lower, 4)), format(-ct$margin)))
  }
  if (isTRUE(ct$cost_test) && !(is.finite(cost[["new"]]) && is.finite(cost[["reference"]]) &&
                                cost[["new"]] < cost[["reference"]])) {
    reasons <- c(reasons, "the new arm did not cost less per run")
  }
  out <- list(verdict = if (length(reasons)) "fail" else "pass", reasons = reasons,
              estimate = est, lower = lower, upper = upper, conf = conf, tasks = n,
              clusters = C, margin = ct$margin, cost = cost, spent_usd = spent,
              proposal = proposal$name, proposal_hash = proposal$hash,
              decided_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  out$hash <- hr_hash(out)
  structure(out, class = "hr_gate")
}

#' Parse ISO 8601 time stamps to UTC: "2026-12-14T10:00:00Z", with an
#' offset such as "-0600" or "+05:30" (as hr_experiment() writes the start
#' of each run, in local time), or with none, read as UTC. NA where a stamp
#' does not parse.
#' @noRd
improve_parse_time <- function(x) {
  if (inherits(x, "POSIXt")) {
    return(as.POSIXct(as.numeric(as.POSIXct(x)), origin = "1970-01-01", tz = "UTC"))
  }
  x <- trimws(as.character(x))
  rx <- paste0("^([0-9]{4}-[0-9]{2}-[0-9]{2})[T ]([0-9]{2}:[0-9]{2}:[0-9]{2}(?:[.][0-9]+)?)",
               "\\s*(Z|[+-][0-9]{2}:?[0-9]{2})?$")
  m <- regmatches(x, regexec(rx, x, perl = TRUE))
  secs <- vapply(m, function(p) {
    if (length(p) != 4L) return(NA_real_)
    t <- as.numeric(as.POSIXct(paste(p[2], p[3]), format = "%Y-%m-%d %H:%M:%OS", tz = "UTC"))
    off <- p[4]
    if (is.na(off) || !nzchar(off) || identical(off, "Z")) return(t)
    d <- gsub(":", "", substring(off, 2), fixed = TRUE)
    mins <- as.numeric(substr(d, 1, 2)) * 60 + as.numeric(substr(d, 3, 4))
    t - (if (startsWith(off, "-")) -1 else 1) * mins * 60
  }, numeric(1))
  as.POSIXct(secs, origin = "1970-01-01", tz = "UTC")
}

#' @export
print.hr_gate <- function(x, ...) {
  cat(sprintf("<hr_gate> %s: %s\n", x$proposal, toupper(x$verdict)))
  cat(sprintf("  new minus reference %+.3f, %g%% interval [%+.3f, %+.3f], margin %s; %d task(s), %d cluster(s)\n",
              x$estimate, 100 * x$conf, x$lower, x$upper, format(x$margin), x$tasks, x$clusters))
  if (length(x$reasons)) cat(paste0("  failed: ", x$reasons), sep = "\n")
  invisible(x)
}

#' Sign off a passed gate
#'
#' `hr_signoff()` records that a person read a passed [hr_gate()] and accepts
#' its change. It is a record, not an action: it changes no setting and no
#' default. A failed gate cannot be signed (an error of class
#' `hr_gate_failed`), nor can a gate whose content changed since it was
#' decided.
#'
#' @param gate A passed [hr_gate()].
#' @param by Who signs: a person's name.
#' @param note Anything the person wants kept with the signature.
#' @return An object of class `hr_signoff`: a list with `proposal`,
#'   `proposal_hash`, `gate_hash`, `by`, `note`, `signed_at` and `hash`.
#' @seealso [hr_gate()], [hr_propose()]
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 6), task = rep(paste0("h", 1:6), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 6))
#' hr_signoff(hr_gate(p, runs), by = "A. Person", note = "Read the runs.")
hr_signoff <- function(gate, by, note = "") {
  if (!inherits(gate, "hr_gate")) gr_abort("`gate` must come from hr_gate().", class = "gr_bad_setting")
  g <- unclass(gate)
  h <- g$hash
  g$hash <- NULL
  if (!identical(hr_hash(g), h)) {
    gr_abort("The gate changed after it was decided.", class = c("hr_gate_changed", "gr_bad_setting"))
  }
  if (!identical(gate$verdict, "pass")) {
    gr_abort(sprintf("A failed gate cannot be signed off: %s.", paste(gate$reasons, collapse = "; ")),
             class = c("hr_gate_failed", "gr_bad_setting"))
  }
  if (!is_nonblank(by)) gr_abort("`by` must name the person who signs.", class = "gr_bad_setting")
  out <- list(proposal = gate$proposal, proposal_hash = gate$proposal_hash, gate_hash = h,
              by = by, note = as_chr1(note, ""),
              signed_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  out$hash <- hr_hash(out)
  structure(out, class = "hr_signoff")
}

#' @export
print.hr_signoff <- function(x, ...) {
  cat(sprintf("<hr_signoff> %s, signed by %s at %s\n  gate %s\n", x$proposal, x$by,
              x$signed_at, substr(x$gate_hash, 1, 12)))
  invisible(x)
}
