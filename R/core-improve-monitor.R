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
#' proportions with a Wald interval, or a Newcombe interval when
#' `pass_interval` asks for one), the mean cost per run and the mean
#' denials per run (Welch intervals). A metric drifted when its interval
#' leaves out zero.
#'
#' An interval can have no width: the Wald interval when every run of each
#' window passed or every run failed, a Welch interval when the value is the
#' same for every run of each window. Such an interval is the change itself,
#' so it leaves out zero whenever the two windows differ, and the metric
#' drifted: all passing then all failing is a drift, and so is a constant
#' cost that became another constant cost.
#'
#' A zero-width interval claims more certainty than a few runs can give: two
#' known costs of 0.1 followed by two of 0.2 give the interval 0.1 to 0.1.
#' So a zero-width interval counts as a drift only when each window has at
#' least `min_known` known (non-missing) values of the metric. With fewer,
#' the metric is not marked as drifted, no proposal is drafted from it, and
#' it is listed in `undecided` and named in the printed report: the monitor
#' could not judge it. The table still shows the change and the interval as
#' computed. `min_known` applies to zero-width intervals only; an interval
#' with width already reflects how many values it was built from. For the
#' pass rate, `pass_interval = "newcombe"` gives an interval that keeps its
#' width at 0 and 1, so it never needs the floor.
#'
#' A metric can have no interval at all: the pass rate when a window has no
#' known outcome, the cost or the denials when a window has fewer than two
#' known values. Such a metric keeps its row in the table, with `NA` for the
#' interval, is not marked as drifted, and is listed in `undecided` and
#' named in the printed report: the monitor could not compare the windows.
#'
#' With `mode = "report"` the result says what drifted. With
#' `mode = "propose"` it also drafts, for each drift, a hypothesis to test
#' with [hr_propose()] and [hr_gate()]: the runs it saw were not randomised,
#' so they can suggest an experiment but not justify a change. With
#' `mode = "off"` it does nothing. There is no mode that applies a change;
#' `"apply"` is refused.
#'
#' @param runs A data frame of runs, oldest first, with `passed` or
#'   `correct` (`passed` is used when both are there), and optionally
#'   `spent_usd` and `denials`. Columns are found by their exact name. The
#'   outcome column is logical, or the numbers 0 and 1, or the text `TRUE`
#'   and `FALSE`; `NA` is a run with no known outcome. Anything else, such
#'   as `"pass"` and `"fail"` or a partial score between 0 and 1, is refused
#'   (class `gr_bad_setting`): turn it into `TRUE` and `FALSE` first.
#'   `spent_usd` and `denials` are numbers; a value that is not a number is
#'   refused the same way. An infinite or negative value is counted as
#'   unknown, like `NA`, with a warning that says how many.
#' @param window How many runs each window holds, a whole number of 2 or more.
#'   `runs` needs at least twice as many rows, 40 at the default. Fewer is an
#'   error of class `gr_bad_setting`.
#' @param mode `"report"`, `"propose"` or `"off"`. When not given, the
#'   `improve.mode` of `config`, or `"report"` without one.
#' @param conf The confidence level of the intervals, a number strictly
#'   between 0 and 1.
#' @param config A run configuration from [hr_config()], or `NULL`. Its
#'   `improve.mode` sets `mode` when `mode` is not given. That setting is
#'   `"off"` by default, so with a configuration that does not set it
#'   `hr_monitor()` returns `NULL` and reports nothing. Give `mode` to get a
#'   report.
#' @param pass_interval The interval for the change in pass rate: `"wald"`
#'   (the default), or `"newcombe"`, the hybrid score interval built from the
#'   Wilson interval of each window (Newcombe 1998, method 10), which does
#'   not collapse to a point when a pass rate is 0 or 1.
#' @param min_known The fewest known (non-missing) values each window must
#'   have before a zero-width interval may count as a drift: a whole number
#'   of at least 1, or `NULL` (the default) for the floor that matches
#'   `conf`. That floor is the smallest count `n` at which two constant
#'   windows of `n` values that differ are significant at level `1 - conf`
#'   under an exact two-sided permutation test, whose p-value is
#'   `2 / choose(2 * n, n)` (for the pass rate this is Fisher's exact test of
#'   all passing against all failing): 3 at `conf = 0.9`, 4 at 0.95, 5 at
#'   0.99. It is chosen so that a zero-width interval is not trusted where
#'   an exact test at the same level would not reject. `min_known = 1` lets
#'   every zero-width interval count. The cost and denial metrics need two
#'   known values in each window to have an interval at all, whatever
#'   `min_known` is.
#' @return An object of class `hr_monitor`: a list with `table` (one row per
#'   metric: `metric`, `before`, `recent`, `change`, `lower`, `upper`,
#'   `drifted`), `drifted` (the metrics that drifted), `undecided` (the
#'   metrics that were not judged: a zero-width interval that leaves out
#'   zero but has fewer than `min_known` known values in a window, or no
#'   interval at all because a window has too few known values),
#'   `min_known` (the floor used), `proposals` (under `"propose"`, a data
#'   frame of `metric` and `hypothesis`), `mode` and `window`.
#'   `NULL`, invisibly, under `"off"`.
#' @references
#' Newcombe, R. G. (1998). Interval estimation for the difference between
#' independent proportions: comparison of eleven methods. *Statistics in
#' Medicine*, 17(8), 873-890.
#' \doi{10.1002/(SICI)1097-0258(19980430)17:8<873::AID-SIM779>3.0.CO;2-I}
#' @seealso [hr_propose()], [hr_gate()], [hr_drift_check()] for drift of a
#'   frozen benchmark,
#'   `vignette("experiments")`, section "Watching for drift"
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
                       config = NULL, pass_interval = c("wald", "newcombe"), min_known = NULL) {
  plain_args()
  pass_interval <- match.arg(pass_interval)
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
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  if (!is.data.frame(runs)) gr_abort("`runs` must be a data frame of runs.", class = "gr_bad_setting")
  # Columns are read by their exact name: `$` matches the start of a name,
  # so `passed_tests` would be taken for a missing `passed`.
  pass_col <- intersect(c("passed", "correct"), names(runs))
  if (!length(pass_col)) {
    gr_abort("`runs` needs a `passed` or `correct` column.", class = "gr_bad_setting")
  }
  pass_col <- pass_col[[1]]
  p <- monitor_outcome(runs[[pass_col]], pass_col)
  if (!is.numeric(window) || length(window) != 1L || is.na(window) || window < 2 ||
      window != round(window)) {
    gr_abort("`window` must be a whole number of at least 2.", class = "gr_bad_setting")
  }
  # Compared as a double: a window past the integer range is NA as an integer.
  if (nrow(runs) < 2 * window) {
    gr_abort(sprintf("The monitor needs %.0f runs for two windows of %.0f; there are %d.",
                     2 * window, window, nrow(runs)), class = "gr_bad_setting")
  }
  window <- as.integer(window)
  if (!is.numeric(conf) || length(conf) != 1L || is.na(conf) || conf <= 0 || conf >= 1) {
    gr_abort("`conf` must be a number strictly between 0 and 1.", class = "gr_bad_setting")
  }
  if (is.null(min_known)) {
    min_known <- monitor_min_known(conf)
  } else if (!is.numeric(min_known) || length(min_known) != 1L || is.na(min_known) ||
             min_known < 1 || min_known != round(min_known)) {
    gr_abort("`min_known` must be a whole number of at least 1, or NULL for the floor that matches `conf`.",
             class = "gr_bad_setting")
  }
  min_known <- as.integer(min(min_known, .Machine$integer.max))
  n <- nrow(runs)
  recent <- seq.int(n - window + 1L, n)
  before <- seq.int(n - 2L * window + 1L, n - window)
  z <- stats::qnorm(1 - (1 - conf) / 2)
  rows <- list()
  pb <- mean(p[before], na.rm = TRUE)
  pr <- mean(p[recent], na.rm = TRUE)
  nb <- sum(!is.na(p[before]))
  nr <- sum(!is.na(p[recent]))
  if (pass_interval == "newcombe") {
    wb <- monitor_wilson(pb, nb, z)
    wr <- monitor_wilson(pr, nr, z)
    rows[[1]] <- monitor_row("pass_rate", pb, pr,
                             lower = (pr - pb) - sqrt((pr - wr[[1]])^2 + (wb[[2]] - pb)^2),
                             upper = (pr - pb) + sqrt((wr[[2]] - pr)^2 + (pb - wb[[1]])^2),
                             known = min(nb, nr), min_known = min_known)
  } else {
    se <- sqrt(pb * (1 - pb) / nb + pr * (1 - pr) / nr)
    rows[[1]] <- monitor_row("pass_rate", pb, pr, (pr - pb) - z * se, (pr - pb) + z * se,
                             known = min(nb, nr), min_known = min_known)
  }
  welch <- function(nm, col) {
    v <- monitor_number(runs[[col]], col)
    a <- v[before][!is.na(v[before])]
    b <- v[recent][!is.na(v[recent])]
    # Too few known values for a variance: the row stays, with no interval,
    # so the metric is reported as not judged and not as free of drift.
    if (length(a) < 2L || length(b) < 2L) {
      return(monitor_row(nm, if (length(a)) mean(a) else NA_real_,
                         if (length(b)) mean(b) else NA_real_, NA_real_, NA_real_))
    }
    se <- sqrt(stats::var(a) / length(a) + stats::var(b) / length(b))
    df <- if (se > 0) se^4 / ((stats::var(a) / length(a))^2 / (length(a) - 1) +
                                (stats::var(b) / length(b))^2 / (length(b) - 1)) else Inf
    q <- if (is.finite(df)) stats::qt(1 - (1 - conf) / 2, df) else z
    monitor_row(nm, mean(a), mean(b), (mean(b) - mean(a)) - q * se, (mean(b) - mean(a)) + q * se,
                known = min(length(a), length(b)), min_known = min_known)
  }
  if ("spent_usd" %in% names(runs)) rows[[length(rows) + 1L]] <- welch("usd_per_run", "spent_usd")
  if ("denials" %in% names(runs)) rows[[length(rows) + 1L]] <- welch("denials_per_run", "denials")
  tab <- do.call(rbind, Filter(Negate(is.null), rows))
  drifted <- tab$metric[tab$drifted]
  undecided <- tab$metric[tab$undecided]
  tab$undecided <- NULL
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
                 window = window, undecided = undecided, min_known = min_known),
            class = "hr_monitor")
}

#' The outcome column as TRUE, FALSE and NA.
#'
#' A logical column is taken as it is. Numbers must be 0 or 1, and text must
#' read as TRUE or FALSE. Anything else is refused: as.logical() would turn
#' "pass" and "fail" into NA, a window with no known outcome, and a partial
#' score of 0.4 into TRUE, and the monitor would then report no drift for
#' runs that did drift.
#' @noRd
monitor_outcome <- function(v, col) {
  refuse <- function(why) {
    gr_abort(sprintf(paste("The `%s` column of `runs` must be logical, or 0 and 1, or the text",
                           "TRUE and FALSE; %s. Turn it into TRUE and FALSE first."), col, why),
             class = "gr_bad_setting")
  }
  v <- plain_int64(v)
  if (is.factor(v)) v <- as.character(v)
  if (is.logical(v)) return(as.vector(v))
  if (is.numeric(v)) {
    if (any(!is.na(v) & !v %in% c(0, 1))) {
      refuse(sprintf("it is %s with values other than 0 and 1", class(v)[1]))
    }
    return(as.logical(v))
  }
  if (is.character(v)) {
    out <- as.logical(trimws(v))
    odd <- unique(v[!is.na(v) & is.na(out)])
    if (length(odd)) {
      refuse(sprintf("it is text with value(s) such as %s",
                     paste(sprintf("\"%s\"", utils::head(odd, 3L)), collapse = ", ")))
    }
    return(out)
  }
  refuse(sprintf("it is of class %s", class(v)[1]))
}

#' A cost or count column as numbers. Text that reads as a number is
#' taken as that number, and a factor by its labels, not its codes. A value
#' that is not a number is refused: dropped in silence, it would leave the
#' metric out of the report as if the column were not there. An infinite
#' or negative value becomes unknown, with a warning that says how many.
#' @noRd
monitor_number <- function(v, col) {
  if (is.factor(v)) v <- as.character(v)
  if (is.numeric(v) || is.logical(v)) {
    out <- as.numeric(v)
  } else {
    out <- if (is.character(v)) suppressWarnings(as.numeric(v)) else NULL
    if (is.null(out) || any(!is.na(v) & !trimws(v) %in% c("", "NA") & is.na(out))) {
      gr_abort(sprintf("The `%s` column of `runs` must hold numbers; it is of class %s.",
                       col, class(v)[1]), class = "gr_bad_setting")
    }
  }
  # An infinite value has no mean and no variance to compare.
  odd <- is.infinite(out)
  if (any(odd)) {
    gr_warn(sprintf("The `%s` column of `runs` has %d infinite value(s); counted as unknown.",
                    col, sum(odd)))
    out[odd] <- NA_real_
  }
  # No run costs less than nothing: hr_experiment() takes a negative cost as
  # one the runner does not know.
  below <- !is.na(out) & out < 0
  if (any(below)) {
    gr_warn(sprintf("The `%s` column of `runs` has %d negative value(s); counted as unknown.",
                    col, sum(below)))
    out[below] <- NA_real_
  }
  out
}

#' One metric's row: the two means, the change and its interval.
#'
#' The metric drifted when the interval leaves out zero. That holds for an
#' interval with no width too (two windows, each constant): it is the change
#' itself, so the metric drifted when the windows differ. Two constants that
#' differ only by rounding in their means are the same constant. An interval
#' that could not be computed is no drift and no finding of no drift: the
#' metric is `undecided`.
#'
#' A zero-width interval is trusted only when the smaller window has at
#' least `min_known` known values (`known` is that smaller count). With
#' fewer, a change that would have been a drift is `undecided` instead: not
#' a drift, and not a finding of no drift either. The caller takes the
#' `undecided` column off the table.
#' @noRd
monitor_row <- function(metric, before, recent, lower, upper, known = Inf, min_known = 1L) {
  change <- recent - before
  computed <- is.finite(lower) && is.finite(upper)
  point <- computed && lower == upper
  rounding <- point && abs(change) <= 8 * .Machine$double.eps * max(abs(before), abs(recent))
  out <- computed && !rounding && (lower > 0 || upper < 0)
  thin <- point && !(known >= min_known)
  data.frame(metric = metric, before = before, recent = recent, change = change,
             lower = lower, upper = upper,
             drifted = out && !thin, undecided = !computed || (out && thin),
             stringsAsFactors = FALSE)
}

#' The default floor of known values a window for a zero-width interval.
#'
#' The smallest `n` at which two constant windows of `n` values that differ
#' are significant at `1 - conf` under an exact two-sided permutation test:
#' of the `choose(2n, n)` ways to split the pooled values into two windows,
#' two are as extreme as the one seen, so the p-value is `2 / choose(2n, n)`.
#' @noRd
monitor_min_known <- function(conf) {
  # The small tolerance keeps 2 / 20 at conf = 0.9 from failing on rounding
  # in `1 - conf`.
  n <- 1L
  while (2 / choose(2 * n, n) > (1 - conf) * (1 + 1e-9)) n <- n + 1L
  n
}

#' The Wilson score interval of a proportion `p` of `n`, at quantile `z`.
#' @noRd
monitor_wilson <- function(p, n, z) {
  if (!is.finite(p) || n < 1L) return(c(NA_real_, NA_real_))
  mid <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  c(max(0, mid - half), min(1, mid + half))
}

#' @export
print.hr_monitor <- function(x, ...) {
  cat(sprintf("<hr_monitor> %s, two windows of %d runs: %s\n", x$mode, x$window,
              if (length(x$drifted)) paste("drifted:", paste(x$drifted, collapse = ", "))
              else "no drift"))
  # An undecided metric with no interval had too few known values to
  # compare; one with an interval had a zero-width interval under the floor.
  bare <- x$table$metric[!is.finite(x$table$lower) | !is.finite(x$table$upper)]
  none <- intersect(x$undecided, bare)
  thin <- setdiff(x$undecided, bare)
  if (length(thin)) {
    cat(sprintf("not judged, too few known values (fewer than %d in a window): %s\n",
                x$min_known, paste(thin, collapse = ", ")))
  }
  if (length(none)) {
    cat(sprintf("not judged, a window has too few known values to compare: %s\n",
                paste(none, collapse = ", ")))
  }
  print(x$table, row.names = FALSE, digits = 3)
  invisible(x)
}
