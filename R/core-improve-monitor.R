# core-improve-monitor.R: a drift monitor that reports and proposes, and
# never applies.
#
# It compares a recent window of runs with the window before it: the pass
# rate, the cost per run and the denials per run. Runs over time are not
# randomised between configurations, so a drift it finds can start an
# experiment, as a proposal for hr_propose() and hr_gate(), but cannot by
# itself justify a change. There is no mode that applies one.

#' Watch runs for drift: report, or propose an experiment
#'
#' `hr_monitor()` compares the last `window` runs with the `window` runs
#' before them, in the order given: the pass rate (a difference of two
#' proportions with a Wald interval), the mean cost per run and the mean
#' denials per run (Welch intervals). A metric drifted when its interval
#' leaves out zero.
#'
#' With `mode = "report"` the result says what drifted. With
#' `mode = "propose"` it also drafts, for each drift, a hypothesis to test
#' with [hr_propose()] and [hr_gate()]: the runs it saw were not randomised,
#' so they can suggest an experiment but not justify a change. With
#' `mode = "off"` it does nothing. There is no mode that applies a change;
#' `"apply"` is refused.
#'
#' @param runs A data frame of runs, oldest first, with `passed` (logical)
#'   or `correct`, and optionally `spent_usd` and `denials`.
#' @param window How many runs each window holds.
#' @param mode `"report"`, `"propose"` or `"off"`. When not given, the
#'   `improve.mode` of `config`, or `"report"` without one.
#' @param conf The confidence level of the intervals.
#' @param config A run configuration from [hr_config()], or `NULL`. Its
#'   `improve.mode` sets `mode` when `mode` is not given.
#' @return An object of class `hr_monitor`: a list with `table` (one row per
#'   metric: `metric`, `before`, `recent`, `change`, `lower`, `upper`,
#'   `drifted`), `drifted` (the metrics that drifted), `proposals` (under
#'   `"propose"`, a data frame of `metric` and `hypothesis`) and `mode`.
#'   `NULL`, invisibly, under `"off"`.
#' @seealso [hr_propose()], [hr_gate()], [hr_drift_check()] for drift of a
#'   frozen benchmark
#' @family harness
#' @export
#' @examples
#' runs <- data.frame(passed = c(rep(TRUE, 18), FALSE, FALSE, rep(c(TRUE, FALSE), 10)),
#'                    spent_usd = c(rep(0.1, 20), rep(0.2, 20)))
#' hr_monitor(runs, window = 20)
#'
#' # The mode a run configuration sets.
#' hr_monitor(runs, window = 20, config = hr_config(improve.mode = "propose"))$proposals
hr_monitor <- function(runs, window = 20L, mode = c("report", "propose", "off"), conf = 0.95,
                       config = NULL) {
  if (!is.null(config)) {
    config_check(config)
    if (missing(mode)) mode <- config$values[["improve.mode"]] %||% "off"
  }
  if (identical(mode, "apply")) {
    gr_abort("The monitor never applies a change: use \"report\" or \"propose\".",
             class = "gr_bad_setting")
  }
  mode <- match.arg(mode)
  if (mode == "off") return(invisible(NULL))
  if (!is.data.frame(runs)) gr_abort("`runs` must be a data frame of runs.", class = "gr_bad_setting")
  pass <- if (!is.null(runs$passed)) runs$passed else runs$correct
  if (is.null(pass)) gr_abort("`runs` needs a `passed` or `correct` column.", class = "gr_bad_setting")
  if (!is.numeric(window) || length(window) != 1L || is.na(window) || window < 2 ||
      window != round(window)) {
    gr_abort("`window` must be a whole number of at least 2.", class = "gr_bad_setting")
  }
  window <- as.integer(window)
  if (nrow(runs) < 2L * window) {
    gr_abort(sprintf("The monitor needs %d runs for two windows of %d; there are %d.",
                     2L * window, window, nrow(runs)), class = "gr_bad_setting")
  }
  n <- nrow(runs)
  recent <- seq.int(n - window + 1L, n)
  before <- seq.int(n - 2L * window + 1L, n - window)
  z <- stats::qnorm(1 - (1 - conf) / 2)
  rows <- list()
  p <- as.logical(pass)
  pb <- mean(p[before], na.rm = TRUE)
  pr <- mean(p[recent], na.rm = TRUE)
  se <- sqrt(pb * (1 - pb) / sum(!is.na(p[before])) + pr * (1 - pr) / sum(!is.na(p[recent])))
  rows[[1]] <- monitor_row("pass_rate", pb, pr, se, z)
  welch <- function(nm, v) {
    v <- suppressWarnings(as.numeric(v))
    a <- v[before][!is.na(v[before])]
    b <- v[recent][!is.na(v[recent])]
    if (length(a) < 2L || length(b) < 2L) return(NULL)
    se <- sqrt(stats::var(a) / length(a) + stats::var(b) / length(b))
    df <- if (se > 0) se^4 / ((stats::var(a) / length(a))^2 / (length(a) - 1) +
                                (stats::var(b) / length(b))^2 / (length(b) - 1)) else Inf
    q <- if (is.finite(df)) stats::qt(1 - (1 - conf) / 2, df) else z
    monitor_row(nm, mean(a), mean(b), se, q)
  }
  if (!is.null(runs$spent_usd)) rows[[length(rows) + 1L]] <- welch("usd_per_run", runs$spent_usd)
  if (!is.null(runs$denials)) rows[[length(rows) + 1L]] <- welch("denials_per_run", runs$denials)
  tab <- do.call(rbind, Filter(Negate(is.null), rows))
  drifted <- tab$metric[tab$drifted]
  proposals <- NULL
  if (mode == "propose") {
    say <- c(pass_rate = "the pass rate", usd_per_run = "the cost per run",
             denials_per_run = "the denials per run")
    proposals <- data.frame(
      metric = drifted,
      hypothesis = vapply(drifted, function(m) {
        r <- tab[tab$metric == m, ]
        sprintf(paste("Over the last %d runs %s moved from %s to %s. Test, on held-out tasks,",
                      "whether the configuration of the recent runs differs from the earlier one."),
                window, say[[m]], format(signif(r$before, 3)), format(signif(r$recent, 3)))
      }, character(1)), stringsAsFactors = FALSE, row.names = NULL)
  }
  structure(list(table = tab, drifted = drifted, proposals = proposals, mode = mode,
                 window = window), class = "hr_monitor")
}

#' One metric's row: the two means, the change and its interval.
#' @noRd
monitor_row <- function(metric, before, recent, se, q) {
  change <- recent - before
  data.frame(metric = metric, before = before, recent = recent, change = change,
             lower = change - q * se, upper = change + q * se,
             drifted = is.finite(se) && se > 0 && (change - q * se > 0 || change + q * se < 0),
             stringsAsFactors = FALSE)
}

#' @export
print.hr_monitor <- function(x, ...) {
  cat(sprintf("<hr_monitor> %s, two windows of %d runs: %s\n", x$mode, x$window,
              if (length(x$drifted)) paste("drifted:", paste(x$drifted, collapse = ", "))
              else "no drift"))
  print(x$table, row.names = FALSE, digits = 3)
  invisible(x)
}
