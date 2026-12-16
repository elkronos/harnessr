# core-bench-experiment-report.R: what an experiment shows, in three words.
#
# Reruns of one configuration flip about as many tasks as swapping the
# harness does, and a laptop-sized task set has little power. So a report
# that says "arm B scored 4 points higher" says nothing until it is set
# beside the rerun arm (the reference run again under another name) and
# beside the smallest difference the design could detect. Each comparison
# here is labelled detected, equivalent within the margin, or not detected,
# from hr_report()'s interval and hr_mdd()'s design MDD, and an equivalence
# claim at a margin finer than the MDD is refused. With several arms the
# labels and the MDD share one family: the interval a label is read from is
# widened to the level the MDD is computed at.

#' Report an experiment against a reference arm and a rerun
#'
#' Compares every arm of an [hr_experiment()] with the `reference` arm, on
#' the tasks and seeds every arm finished, through [hr_report()], and labels
#' each comparison:
#' \describe{
#'   \item{`"detected: better"` / `"detected: worse"`}{The family interval
#'     of the difference in solved share leaves out 0.}
#'   \item{`"equivalent within margin"`}{The family interval lies inside
#'     (-`margin`, `margin`) and `margin` is at least the design MDD.}
#'   \item{`"not detected"`}{Neither. When `margin` is below the design MDD
#'     the row says so: at this many tasks an equivalence claim at that
#'     margin would say more than the tasks hold, so it is never made.}
#'   \item{`"descriptive only"`}{Fewer than `min_runs` seeds, or one
#'     cluster: no interval.}
#' }
#'
#' **The family.** With `adjust = "bonferroni"` (the default) the
#' comparisons other than the rerun are one family of k, and a label is read
#' from the family interval: the interval of [hr_report()] at level
#' 1 - (1 - `conf`) / k, in `lower_family` and `upper_family`. That is the
#' Bonferroni level, the one Holm's procedure applies in the worst case and
#' the one the design MDD below is computed at, so the chance that any of
#' the k labels says detected when no arm differs from the reference is at
#' most 1 - `conf`. `lower` and `upper` stay the interval of each comparison
#' on its own, at `conf`; with one comparison, and for the rerun, the two
#' intervals are the same. `print()` shows the family interval, the one the
#' label beside it was read from. With `adjust = "none"` every label is read from
#' the interval at `conf` and the MDD is that of one comparison: each label
#' then holds for its own comparison only, a note says so, and with several
#' arms the chance that some label says detected by chance alone is above
#' 1 - `conf`.
#'
#' The `rerun` arm is the reference's configuration run again under another
#' name. Its comparison with the reference measures rerun noise: the report
#' gives the share of task and seed pairs whose outcome flipped between the
#' two, and a difference no larger than the rerun's is read as noise. An
#' experiment without a rerun arm warns (class `hr_no_rerun`), and a rerun
#' arm whose hash differs from the reference's warns (class
#' `hr_rerun_differs`).
#'
#' The design MDD comes from [hr_mdd()] with the tasks as items, their
#' clusters, the share of task and seed pairs on which the two arms'
#' outcomes differ as `p_disc` (at least one pair's worth), one-sided alpha `(1 - conf) /
#' 2`, power 0.8 and Holm over the comparisons other than the rerun (one
#' comparison with `adjust = "none"`).
#' Clustered tasks (more than one per cluster) need `icc`.
#'
#' @param x An [hr_experiment()] or [hr_experiment_read()] result.
#' @param reference The name of the reference arm.
#' @param rerun The name of the rerun arm, or `NULL`.
#' @param margin The equivalence margin, a share in (0, 1): 0.05 for cheap
#'   components, 0.10 at laptop scale.
#' @param icc The intra-cluster correlation for [hr_mdd()], needed only when
#'   some cluster holds more than one task.
#' @param conf The confidence level.
#' @param B Bootstrap resamples for [hr_report()].
#' @param seed The seed of the resamples.
#' @param min_runs The fewest seeds for intervals, as in [hr_report()].
#' @param balance What gives way when the tasks do not all have the same
#'   seeds, as after a budget stop inside a seed: `"seeds"` (the default)
#'   leaves out the seeds some task lacks, `"tasks"` the tasks that lack
#'   some seed. Passed to [hr_experiment_bench()]; what was left out is in
#'   `notes`.
#' @param adjust How the labels and the MDD allow for several arms:
#'   `"bonferroni"` (the default) takes the comparisons other than the rerun
#'   as one family, `"none"` takes each comparison on its own. See "The
#'   family" above.
#' @param ... Ignored.
#' @return An object of class `hr_experiment_report`, a list with
#'   \describe{
#'     \item{`comparisons`}{One row per arm other than the reference: `arm`,
#'       `reference`, `rerun` (whether it is the rerun arm), `estimate`,
#'       `lower`, `upper`, `p_disc`, `mdd`, `margin`, `margin_below_mdd`,
#'       `label`, `usd_per_solved` of the arm and of the reference, and
#'       `lower_family`, `upper_family` (the interval the label is read
#'       from) and `family` (the number of comparisons it allows for).}
#'     \item{`rerun`}{`flip_rate` and `estimate` of the rerun against the
#'       reference, or `NULL`.}
#'     \item{`metrics`}{[hr_experiment_metrics()] of the runs compared.}
#'     \item{`report`}{The [hr_report()] behind it.}
#'     \item{`notes`}{What was left out and why, and how to read the labels.}
#'   }
#' @seealso [hr_experiment()], [hr_report()], [hr_mdd()]
#' @family harness
#' @export
#' @examples
#' set.seed(1)
#' tasks <- stats::setNames(lapply(1:20, function(i) list(p = runif(1))), paste0("t", 1:20))
#' runner <- function(arm, task, seed, run_dir) {
#'   list(correct = stats::runif(1) < min(1, task$p + arm$lift), spent_usd = 0.01)
#' }
#' arms <- list(ref = list(lift = 0), ref_rerun = list(lift = 0, again = TRUE),
#'              better = list(lift = 0.4))
#' ex <- hr_experiment(arms, tasks, runner, tempfile("exp-"), seeds = 1:5)
#' rpt <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200))
#' rpt
hr_experiment_report <- function(x, reference, rerun = NULL, margin = 0.10, icc = NULL,
                                 conf = 0.95, B = 2000, seed = 1, min_runs = 5L,
                                 balance = c("seeds", "tasks"),
                                 adjust = c("bonferroni", "none")) {
  if (!is.character(adjust) || !length(adjust) || anyNA(adjust) ||
      !adjust[1L] %in% c("bonferroni", "none")) {
    gr_abort("`adjust` must be \"bonferroni\" or \"none\".", class = "gr_bad_setting")
  }
  adjust <- adjust[1L]
  bench <- hr_experiment_bench(x, balance = balance)
  arms <- unique(bench$arm)
  one <- function(v, what) {
    if (!is.character(v) || length(v) != 1L || is.na(v) || !v %in% arms) {
      gr_abort(sprintf("`%s` must name one arm of the experiment (%s).", what,
                       paste(arms, collapse = ", ")), class = "gr_bad_setting")
    }
  }
  one(reference, "reference")
  if (!is.null(rerun)) {
    one(rerun, "rerun")
    if (identical(rerun, reference)) {
      gr_abort("`rerun` must be another arm than `reference`.", class = "gr_bad_setting")
    }
  }
  if (!is.numeric(margin) || length(margin) != 1L || is.na(margin) || margin <= 0 ||
      margin >= 1) {
    gr_abort("`margin` must be one share in (0, 1).", class = "gr_bad_setting")
  }
  if (length(arms) < 2L) gr_abort("An experiment report needs two arms or more.",
                                   class = "gr_bad_setting")
  notes <- attr(bench, "notes")
  hashes <- tapply(as.character(x$arm_hash), x$arm, function(h) h[1])
  if (is.null(rerun)) {
    gr_warn(paste0("The experiment has no rerun arm: without the reference run again, a ",
                   "difference cannot be told from rerun noise."), class = "hr_no_rerun")
    notes <- c(notes, "No rerun arm: differences are not set beside rerun noise.")
  } else if (!identical(unname(hashes[[rerun]]), unname(hashes[[reference]]))) {
    gr_warn(sprintf(paste0("The rerun arm '%s' has another configuration than '%s' ",
                           "(its hash differs), so it does not measure rerun noise."),
                    rerun, reference), class = "hr_rerun_differs")
    notes <- c(notes, "The rerun arm's configuration differs from the reference's.")
  }
  others <- setdiff(arms, reference)
  pairs <- cbind(others, rep(reference, length(others)))
  rpt <- hr_report(bench, contrasts = pairs, B = B, conf = conf, seed = seed,
                   min_runs = min_runs)
  items <- unique(bench$item)
  I <- length(items)
  clusters <- unique(bench$cluster)
  C <- length(clusters)
  # Each item's mean outcome over seeds, per arm.
  item_mean <- function(a) {
    d <- bench[bench$arm == a, , drop = FALSE]
    tapply(as.numeric(d$correct), d$item, mean)[items]
  }
  ref_mean <- item_mean(reference)
  n_family <- max(1L, length(setdiff(others, rerun)))
  # The family the labels and the MDD allow for. The MDD's Holm level is
  # alpha / k one-sided, so the interval a label is read from is taken at
  # the matching two-sided level, 1 - (1 - conf) / k. The rerun is outside
  # the family: its comparison measures noise and is read at `conf`.
  k_family <- if (identical(adjust, "none")) 1L else n_family
  conf_family <- 1 - (1 - conf) / k_family
  fam <- NULL
  if (k_family > 1L && !isTRUE(rpt$descriptive)) {
    fam_pairs <- pairs[!pairs[, 1L] %in% rerun, , drop = FALSE]
    # The same table, so what it warns of was said by the report above.
    fam <- suppressWarnings(hr_report(bench, contrasts = fam_pairs, B = B, conf = conf_family,
                                      seed = seed, min_runs = min_runs))$contrasts
  }
  cost <- rpt$cost
  usd_solved <- function(a) {
    if (is.null(cost) || !"usd_per_correct" %in% names(cost)) return(NA_real_)
    v <- cost$usd_per_correct[match(a, cost$arm %||% rpt$arms)]
    if (!length(v)) NA_real_ else as.numeric(v)
  }
  rows <- lapply(others, function(a) {
    k <- which(rpt$contrasts$arm1 == a & rpt$contrasts$arm2 == reference)
    est <- if (length(k)) rpt$contrasts$estimate[k] else
      mean(item_mean(a) - ref_mean, na.rm = TRUE)
    lo <- if (length(k)) rpt$contrasts$lower[k] else NA_real_
    up <- if (length(k)) rpt$contrasts$upper[k] else NA_real_
    is_rerun <- identical(a, rerun)
    kf <- if (is_rerun) 1L else k_family
    lo_f <- lo
    up_f <- up
    if (kf > 1L) {
      j <- if (is.null(fam)) integer(0) else which(fam$arm1 == a & fam$arm2 == reference)
      lo_f <- if (length(j)) fam$lower[j] else NA_real_
      up_f <- if (length(j)) fam$upper[j] else NA_real_
    }
    pa <- bench[bench$arm == a, c("item", "run", "correct")]
    pr <- bench[bench$arm == reference, c("item", "run", "correct")]
    pm <- merge(pa, pr, by = c("item", "run"))
    p_disc <- max(mean(pm$correct.x != pm$correct.y, na.rm = TRUE), 1 / nrow(pm))
    mdd <- tryCatch(hr_mdd(I, n_clusters = if (C < I) C else NULL, icc = icc, p_disc = p_disc,
                           alpha = (1 - conf) / 2,
                           n_contrasts = kf)$mdd,
                    error = function(e) NA_real_)
    below <- !is.na(mdd) && margin < mdd
    label <- if (is.na(lo_f) || is.na(up_f) || isTRUE(rpt$descriptive)) "descriptive only"
             else if (lo_f > 0) "detected: better"
             else if (up_f < 0) "detected: worse"
             else if (!below && !is.na(mdd) && lo_f > -margin && up_f < margin) "equivalent within margin"
             else "not detected"
    data.frame(arm = a, reference = reference, rerun = is_rerun, estimate = est,
               lower = lo, upper = up, p_disc = p_disc, mdd = mdd, margin = margin,
               margin_below_mdd = below, label = label, usd_per_solved = usd_solved(a),
               reference_usd_per_solved = usd_solved(reference), lower_family = lo_f,
               upper_family = up_f, family = kf, stringsAsFactors = FALSE)
  })
  comp <- do.call(rbind, rows)
  rownames(comp) <- NULL
  pct <- function(v) format(round(100 * v, 2))
  if (k_family > 1L) {
    notes <- c(notes, sprintf(paste0(
      "The %d comparisons other than the rerun are one family: each label is read from the ",
      "interval at level %s%% (lower_family, upper_family), Bonferroni over the family and ",
      "the level the MDD is computed at. print() shows that family interval; the interval of ",
      "each comparison on its own, at %s%%, is in lower and upper, and one of those that ",
      "leaves out 0 can still be \"not detected\" or \"equivalent within margin\"."),
      k_family, pct(conf_family), pct(conf)))
  } else if (n_family > 1L) {
    notes <- c(notes, sprintf(paste0(
      "adjust = \"none\": each label and MDD is for its own comparison at %s%%. Over the %d ",
      "comparisons other than the rerun, the chance that some label says detected when no ",
      "arm differs is above %s%%."), pct(conf), n_family, pct(1 - conf)))
  }
  if (any(comp$margin_below_mdd)) {
    notes <- c(notes, sprintf(paste0(
      "At %d task(s) the smallest difference the design detects is %s points, above the ",
      "%s-point margin, so no comparison is called equivalent: \"not detected\" there means ",
      "the experiment is too small to tell, not that the arms are alike."), I,
      format(round(100 * min(comp$mdd[comp$margin_below_mdd]), 1)), format(100 * margin)))
  }
  rr <- NULL
  if (!is.null(rerun)) {
    a <- bench[bench$arm == reference, c("item", "run", "correct")]
    b <- bench[bench$arm == rerun, c("item", "run", "correct")]
    m <- merge(a, b, by = c("item", "run"))
    flip <- mean(m$correct.x != m$correct.y, na.rm = TRUE)
    rr <- list(flip_rate = flip, estimate = comp$estimate[comp$arm == rerun])
    notes <- c(notes, sprintf(paste0("The rerun flipped %.0f%% of task and seed pairs; a ",
                                     "difference no larger than the rerun's (%+.1f points) is ",
                                     "noise."), 100 * flip, 100 * rr$estimate))
  }
  keep <- x[x$arm %in% arms & paste(x$task, x$seed) %in% paste(bench$item, bench$run), ,
            drop = FALSE]
  structure(list(comparisons = comp, rerun = rr, metrics = hr_experiment_metrics(keep),
                 report = rpt, notes = unique(c(notes, rpt$notes))),
            class = "hr_experiment_report")
}

#' @rdname hr_experiment_report
#' @export
print.hr_experiment_report <- function(x, ...) {
  cmp <- x$comparisons
  cat(sprintf("<hr_experiment_report> %d arm(s) against '%s', %d task(s), %d seed(s)\n",
              nrow(cmp), cmp$reference[1], x$report$n_items, as.integer(x$report$runs)))
  pp <- function(v) ifelse(is.na(v), "   -", sprintf("%+5.1f", 100 * v))
  # The interval shown is the one the label beside it was read from: the
  # family interval where the row has one (a report built before those
  # columns existed has only the comparison's own).
  has_family <- !is.null(cmp$lower_family) && !is.null(cmp$upper_family)
  for (i in seq_len(nrow(cmp))) {
    r <- cmp[i, ]
    lo <- if (has_family) r$lower_family else r$lower
    up <- if (has_family) r$upper_family else r$upper
    cat(sprintf("  %-18s %s points [%s, %s]  MDD %s  %s%s\n", r$arm, pp(r$estimate),
                pp(lo), pp(up),
                if (is.na(r$mdd)) "-" else sprintf("%.1f", 100 * r$mdd), r$label,
                if (r$rerun) " (rerun)" else ""))
  }
  for (n in x$notes) cat(paste(strwrap(n, exdent = 2, prefix = "  "), collapse = "\n"), "\n")
  invisible(x)
}
