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
#' @section No variation between clusters:
#' When the standard error is zero, most often because both arms pass every
#' task, a t interval has no width and would pass any margin from two tasks.
#' The gate then uses an exact bound that depends on how many clusters there
#' are (`interval` is `"exact"`, and `notes` says so). A task's difference is
#' never below -1, so the mean difference is at least minus the share of
#' clusters in which the new arm is worse; the lower end is minus the
#' one-sided Clopper-Pearson upper bound on that share, at the level of one
#' end of the interval, and the upper end is the same bound on the share in
#' which it is better. With no cluster worse the lower end is
#' `-(1 - ((1 - conf) / 2)^(1 / C))`: at `conf = 0.95` a margin of 0.10
#' needs 36 clusters and a margin of 0.05 needs 72. Fewer fail, with a
#' reason that says more tasks are needed.
#'
#' The same bound is a floor under the t interval (`min_width = "exact"`,
#' the default). A cluster-robust t interval that rests on one or two
#' clusters that differ is narrower than the data can support, and without
#' the floor a result with one task worse could pass on fewer clusters than
#' a result with none worse (31 clusters with one task worse passed a margin
#' of 0.10 where 35 all tied fail). So the half-width of the t interval is
#' never less than `1 - ((1 - conf) / 2)^(1 / C)`, the half-width the gate
#' gives to a result with no variation on the same `C` clusters. When the
#' floor is the wider of the two, `interval` is `"t, widened"` and `notes`
#' says so; the ends are kept within -1 and 1. The floor uses only `conf`
#' and the number of clusters. With differences of -1, 0 and 1 it binds only
#' when about three clusters or fewer differ; with several seeds a task the
#' differences are smaller and it can bind on ordinary data too. In effect
#' a proposal whose estimate is not above zero needs the same number of
#' clusters for its margin as a result with no variation: 36 for 0.10 and
#' 72 for 0.05 at `conf = 0.95`. `min_width = "none"` keeps the plain t
#' interval, to measure what the floor costs; `notes` then says when the
#' floor would have been wider.
#'
#' @section What the gate refuses:
#' The gate refuses, with an error, a proposal whose content changed since
#' it was made (`hr_proposal_changed`), an experiment with a run that started
#' before the proposal was registered (`hr_registration_after_scoring`), one
#' that uses a task the change was found on (`hr_gate_not_heldout`), and one
#' that spent more than the proposal allowed (`hr_gate_over_budget`).
#'
#' A run whose `spent_usd` is missing, not a number or negative does not say
#' what it cost, and a table with no `spent_usd` column, or one whose column
#' is neither numbers nor text, says it for no run. A factor is read by its
#' labels. A `spent_usd` of `Inf` is refused as over the budget.
#' Such a run is never counted as free in silence: the known spend is still
#' held against `max_usd`, the gate still decides, with `budget_checked`
#' `FALSE`, the count in `spend_unknown` and a line in `notes`, and
#' [hr_signoff()] carries `budget_checked` into the signature. When the
#' contrast asks that the new arm cost less (`cost_test = TRUE`) and either
#' arm has such a run, the gate fails: the cost per run is not known for
#' every run, so the arms' costs cannot be compared.
#'
#' Each run's `started` stamp is read as ISO 8601 with its UTC offset, such
#' as `-0600` (one with no offset as UTC), as a date-time, or, when it is a
#' number, as seconds since 1970 in UTC. A stamp with no fraction of a
#' second, as [hr_experiment()] writes them, says only which second the run
#' started in, so it is compared with the second the proposal was registered
#' in: a run in the same second is accepted. A number or date-time with no
#' fractional part is likewise taken as cut to the second, while text with a
#' written fraction, even `.000`, claims that precision and is compared
#' exactly. A stamp that is present but
#' cannot be read is refused (`hr_gate_started_unreadable`), since the check
#' cannot be made on it. Runs with no stamp, or no `started` column, cannot
#' be checked: the gate still decides, with `registration_checked` `FALSE`,
#' the count in `runs_unstamped` and a line in `notes`, and [hr_signoff()]
#' carries `registration_checked` into the signature.
#'
#' @param proposal An [hr_propose()] proposal.
#' @param experiment The gate's experiment: its result, its runs or its
#'   folder, with both arms of the contrast.
#' @param conf The confidence level of the interval.
#' @param min_width The least half-width of the t interval: `"exact"` (the
#'   default), the half-width of the exact bound for no variation on the
#'   same clusters, or `"none"`. See "No variation between clusters". A
#'   result with no variation uses the exact bound whatever this is.
#' @return An object of class `hr_gate`: a list with `verdict` (`"pass"` or
#'   `"fail"`), `reasons` (why it failed), `estimate`, `lower`, `upper`, `min_width`,
#'   `interval` (`"t"`, `"t, widened"` or `"exact"`), `tasks`, `clusters`, `margin`, `cost`
#'   (mean cost per run of each arm, over the runs that say what they cost;
#'   `NA` for an arm with none), `spent_usd` (the sum over the same runs),
#'   `budget_checked` (whether every run said what it cost, so the spend
#'   could be held against the proposal's `max_usd`), `spend_unknown` (how
#'   many did not), `registration_checked` (whether every
#'   run carried a start time that could be compared with the proposal's),
#'   `runs_unstamped`, `notes`, `proposal_hash` and `hash`.
#' @seealso [hr_propose()], [hr_signoff()]
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 search_tasks = "s1", max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 40), task = rep(paste0("h", 1:40), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40))
#' g <- hr_gate(p, runs)
#' g
#' hr_signoff(g, by = "A. Person")
hr_gate <- function(proposal, experiment, conf = 0.95, min_width = c("exact", "none")) {
  min_width <- match.arg(min_width)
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
  unstamped <- improve_check_registered(runs$started, proposal$registered_at, nrow(runs))
  reused <- intersect(unique(runs$task), proposal$search_tasks)
  if (length(reused)) {
    gr_abort(sprintf("The experiment uses %d task(s) the change was found on: %s.",
                     length(reused), improve_list(reused)),
             class = c("hr_gate_not_heldout", "gr_bad_setting"))
  }
  # A cost that is missing, not finite or negative is unknown (the rule
  # hr_experiment() uses for its own budget). It is not counted as 0 in
  # silence: the known spend is held against the budget, and the result says
  # that the budget could not be checked.
  # A factor is read by its labels, not its level codes; a column that is
  # neither numbers nor text (a logical, a list) says nothing about cost.
  raw <- runs$spent_usd
  if (is.factor(raw)) raw <- as.character(raw)
  usd <- if (is.numeric(raw) || is.character(raw)) suppressWarnings(as.numeric(raw)) else rep(NA_real_, nrow(runs))
  if (length(usd) != nrow(runs)) usd <- rep(NA_real_, nrow(runs))
  # An infinite spend is not unknown: it is more than any budget allows.
  if (any(is.infinite(usd) & usd > 0)) {
    gr_abort("A run's `spent_usd` is infinite, more than the proposal allowed.",
             class = c("hr_gate_over_budget", "gr_bad_setting"))
  }
  unknown <- !is.finite(usd) | usd < 0
  usd[unknown] <- NA_real_
  spend_unknown <- sum(unknown)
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
  tail <- (1 - conf) / 2
  tq <- stats::qt(1 - tail, df = C - 1)
  # The half-width of the t interval is never below the half-width the gate
  # gives to data with no variation on the same clusters (the exact bound at
  # no cluster worse): a t interval resting on one or two discordant clusters
  # would otherwise pass where the same clusters all tied fail.
  floor_w <- 1 - tail^(1 / C)
  narrow <- floor_w > tq * se
  half <- if (min_width == "exact") max(tq * se, floor_w) else tq * se
  lower <- max(-1, est - half)
  upper <- min(1, est + half)
  notes <- character(0)
  # A standard error of zero (up to rounding) is no evidence of certainty: the
  # interval is then an exact bound on the share of clusters with a worse, and
  # with a better, task, which depends on how many clusters there are.
  tol <- sqrt(.Machine$double.eps)
  exact <- !(se > tol)
  if (exact) {
    bound <- function(x) if (x >= C) 1 else stats::qbeta(1 - tail, x + 1, C - x)
    lower <- -bound(length(unique(cl[d < -tol])))
    upper <- bound(length(unique(cl[d > tol])))
    notes <- c(notes, sprintf(paste0("the difference does not vary between clusters, so the ",
                                     "interval is an exact bound on %d cluster(s), not a t interval"), C))
  }
  widened <- !exact && narrow && min_width == "exact"
  if (widened) {
    notes <- c(notes, sprintf(paste0("the t interval is narrower than the exact bound for no variation ",
                                     "on %d cluster(s), so its half-width is that bound, %s"),
                              C, format(round(floor_w, 4))))
  } else if (!exact && narrow) {
    notes <- c(notes, sprintf(paste0("the t interval is narrower than the exact bound for no variation ",
                                     "on %d cluster(s), %s, and with min_width = \"none\" it was ",
                                     "not widened"), C, format(round(floor_w, 4))))
  }
  if (unstamped > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) carry no start time, so the gate could not ",
                                     "check that they were made after the proposal was registered"),
                              unstamped, nrow(runs)))
  }
  if (spend_unknown > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) do not say what they cost, so the gate could ",
                                     "not check the proposal's budget"), spend_unknown, nrow(runs)))
  }
  arm_cost <- function(arm) {
    x <- usd[runs$arm == arm & !unknown]
    if (length(x)) mean(x) else NA_real_
  }
  cost <- c(new = arm_cost(ct$new), reference = arm_cost(ct$reference))
  cost_unknown <- any(unknown[runs$arm %in% c(ct$new, ct$reference)])
  reasons <- character(0)
  if (!(lower > -ct$margin)) {
    reasons <- c(reasons, sprintf("the lower end of the interval, %s, is not above minus the margin, %s%s",
                                  format(round(lower, 4)), format(-ct$margin),
                                  if (exact) sprintf(paste0(": the difference does not vary between ",
                                                            "clusters, and %d cluster(s) are too few to ",
                                                            "bound it; more tasks are needed"), C)
                                  else if (widened) sprintf(paste0(": the interval is no narrower than ",
                                                                   "the exact bound for no variation on ",
                                                                   "%d cluster(s); more tasks are needed"), C)
                                  else ""))
  }
  if (isTRUE(ct$cost_test)) {
    known <- is.finite(cost[["new"]]) && is.finite(cost[["reference"]])
    # An arm with a run of unknown cost has no cost per run to compare: a mean
    # over the runs that happen to say theirs could pass a dearer arm.
    if (cost_unknown) reasons <- c(reasons, "the cost per run is not known for every run")
    if ((known && !(cost[["new"]] < cost[["reference"]])) || (!known && !cost_unknown)) {
      reasons <- c(reasons, "the new arm did not cost less per run")
    }
  }
  out <- list(verdict = if (length(reasons)) "fail" else "pass", reasons = reasons,
              estimate = est, lower = lower, upper = upper, conf = conf, min_width = min_width,
              interval = if (exact) "exact" else if (widened) "t, widened" else "t", tasks = n,
              clusters = C, margin = ct$margin, cost = cost, spent_usd = spent,
              budget_checked = spend_unknown == 0L, spend_unknown = spend_unknown,
              registration_checked = unstamped == 0L, runs_unstamped = unstamped, notes = notes,
              proposal = proposal$name, proposal_hash = proposal$hash,
              decided_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  out$hash <- hr_hash(out)
  structure(out, class = "hr_gate")
}

#' Refuse runs that started before the proposal was registered, and count
#' the runs that cannot be checked. `started` is the runs' column (NULL when
#' there is none), `registered_at` the proposal's stamp and `n` the number
#' of runs. A stamp with no fraction of a second was cut to its second, so
#' it is before the registration only when its second is before the
#' registration's second; one with a fraction is compared exactly. A stamp
#' that is present and cannot be read is an error, not a pass. Returns the
#' number of runs with no stamp.
#' @noRd
improve_check_registered <- function(started, registered_at, n) {
  reg <- as.numeric(improve_parse_time(registered_at))
  if (length(reg) != 1L || is.na(reg)) {
    gr_abort("The proposal's `registered_at` cannot be read as a time; register it again.",
             class = "gr_bad_setting")
  }
  if (is.null(started)) return(as.integer(n))
  if (is.factor(started)) started <- as.character(started)
  blank <- is.na(started)
  if (is.character(started)) blank <- blank | !nzchar(trimws(started))
  secs <- if (is.character(started) || is.numeric(started) || inherits(started, "POSIXt")) {
    as.numeric(improve_parse_time(started))
  } else rep(NA_real_, length(started))
  bad <- !blank & !is.finite(secs)
  if (any(bad)) {
    gr_abort(sprintf(paste0("The `started` time of %d run(s) cannot be read (%s), so the gate cannot ",
                            "check that they were made after the proposal was registered. Give ISO ",
                            "8601 stamps such as 2026-12-14T10:00:00Z, date-times, or seconds ",
                            "since 1970."),
                     sum(bad), improve_list(unique(as.character(started[bad])))),
             class = c("hr_gate_started_unreadable", "gr_bad_setting"))
  }
  whole <- !blank & secs == floor(secs)
  if (is.character(started)) whole <- whole & !grepl(":[0-9]{2}[.][0-9]", started)
  before <- !blank & ifelse(whole, secs < floor(reg), secs < reg)
  if (any(before)) {
    gr_abort(paste("A run of the experiment started before the proposal was registered;",
                   "a gate decides only on runs made after it."),
             class = c("hr_registration_after_scoring", "gr_bad_setting"))
  }
  sum(blank)
}

#' Parse time stamps to UTC. ISO 8601: "2026-12-14T10:00:00Z", with an
#' offset such as "-0600" or "+05:30" (as hr_experiment() writes the start
#' of each run, in local time), or with none, read as UTC. A number is
#' seconds since 1970 in UTC. NA where a stamp does not parse.
#' @noRd
improve_parse_time <- function(x) {
  if (inherits(x, "POSIXt")) {
    return(as.POSIXct(as.numeric(as.POSIXct(x)), origin = "1970-01-01", tz = "UTC"))
  }
  if (is.numeric(x)) return(as.POSIXct(as.numeric(x), origin = "1970-01-01", tz = "UTC"))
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
  if (length(x$notes)) cat(paste0("  note: ", x$notes), sep = "\n")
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
#'   `proposal_hash`, `gate_hash`, `registration_checked` (from the gate:
#'   `FALSE` when some run carried no start time, so the gate could not check
#'   it was made after the proposal was registered), `budget_checked` (from
#'   the gate: `FALSE` when some run did not say what it cost, so the gate
#'   could not check the proposal's budget), `by`, `note`, `signed_at` and
#'   `hash`.
#' @seealso [hr_gate()], [hr_propose()]
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 40), task = rep(paste0("h", 1:40), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40))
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
              registration_checked = isTRUE(gate$registration_checked),
              budget_checked = isTRUE(gate$budget_checked),
              by = by, note = as_chr1(note, ""),
              signed_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  out$hash <- hr_hash(out)
  structure(out, class = "hr_signoff")
}

#' @export
print.hr_signoff <- function(x, ...) {
  cat(sprintf("<hr_signoff> %s, signed by %s at %s\n  gate %s\n", x$proposal, x$by,
              x$signed_at, substr(x$gate_hash, 1, 12)))
  if (!isTRUE(x$registration_checked)) {
    cat("  note: the gate could not check that every run was made after the proposal was registered\n")
  }
  if (!isTRUE(x$budget_checked)) {
    cat("  note: the gate could not check the proposal's budget, since not every run says what it cost\n")
  }
  invisible(x)
}
