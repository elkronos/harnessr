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
#' `hr_rerun_differs`). Every other arm with the reference's hash is a rerun
#' too: it is outside the family, and a note names it.
#'
#' The design MDD comes from [hr_mdd()] with the scored tasks as items, their
#' clusters and how much those differ in size (`cv`), one-sided alpha `(1 - conf) / 2`, power 0.8 and Holm over the
#' comparisons other than the rerun (one comparison with `adjust = "none"`).
#' The variance it is given (as `p_disc`) is that of the quantity the
#' interval is on: with `mdd_from = "tasks"` (the default) the mean square
#' of each task's difference in solved share over its seeds, in the column
#' `diff_var` (at least one differing pair's worth). With one seed that is
#' the share of tasks on which the arms differ; with several seeds and
#' run-to-run noise it is smaller, as the seeds average the noise out. The
#' column `p_disc` stays the share of task and seed pairs on which the two
#' arms' outcomes differ. `mdd_from = "runs"` gives that share to
#' [hr_mdd()] instead, as before: the MDD of a design with one seed per
#' task, too large for this one by up to the square root of the seeds.
#' Clustered tasks (more than one per cluster) need `icc`: without it there
#' is no MDD, no comparison is called equivalent, and a note says so.
#'
#' @param x An [hr_experiment()] or [hr_experiment_read()] result.
#' @param reference The name of the reference arm.
#' @param rerun The name of the rerun arm. `NULL`, the default, takes the
#'   arm with the reference's own hash, when there is one, and says so in
#'   a warning (class `hr_no_rerun`).
#' @param margin The equivalence margin, a share in (0, 1): 0.05 for cheap
#'   components, 0.10 at laptop scale. Left out, a comparison registered with
#'   `hr_experiment(contrasts = )` is read at its registered margin and any
#'   other at 0.10. Given, it holds for every comparison; one registered at
#'   another margin is then not the registered test, so its `registered` is
#'   `FALSE` and a note names both margins.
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
#'   `notes`. `capped = "drop"` changes what happens when it is not given.
#' @param adjust How the labels and the MDD allow for several arms:
#'   `"bonferroni"` (the default) takes the comparisons other than the rerun
#'   as one family, `"none"` takes each comparison on its own. See "The
#'   family" above.
#' @param mdd_from The variance the design MDD rests on: `"tasks"` (the
#'   default) is that of each task's difference in solved share over its
#'   seeds, the quantity the interval is on; `"runs"` is the share of task
#'   and seed pairs that differ, the earlier behaviour. See the design MDD
#'   above.
#' @param compare_at `"run"` (the default) compares one run with one run.
#'   `"usd"` and `"tokens"` add `matched`: the arms at equal spend, for a
#'   method that costs more than the one it is compared with. On each task
#'   both arms get the same budget; an arm makes as many of its recorded
#'   runs as fit at their mean cost on that task, at least one, and all of them
#'   when they cost nothing and the budget is above 0; it stops at the
#'   first it accepts and is scored on that one. As the mean decides, a try
#'   can cost more than the budget on one task and less on another; `matched`
#'   has the mean `budget`, `spent` and `reference_spent`, and a note counts
#'   the tasks that went over. It takes several seeds for the cheaper arm to
#'   use what the dearer one spends. Seeds are used in order, in full tries:
#'   of 5 seeds at 2 runs a try the fifth is not used, and a note says so.
#' @param at The budget of a task for `compare_at`, in US dollars or tokens.
#'   `NULL` is what one run of the dearer arm costs on that task.
#' @param accept The name of a logical column that says a run looked good
#'   from what the run itself could see. `NULL` accepts a run that passed. The
#'   coding agent's results also tell a run that failed only hidden tests,
#'   which is accepted too, so the hidden tests choose nothing. Other runners'
#'   results say only whether the answer was right, and an arm that may stop
#'   at its first right answer is scored on the best of its runs. When that
#'   changed a score (the runs of a try were not all right or all wrong), the row
#'   of `matched` keeps its estimate, has `gold_picked` `TRUE` and no
#'   interval, and a warning (class `hr_accept_correct`) and a note say so:
#'   it is what the cheaper arm could reach if it knew which run was right.
#'   Name a column to get a fair comparison, or give `accept = "correct"` when
#'   a run can see its own result, as with a test it runs itself.
#' @param outcome Names of logged number or `TRUE`/`FALSE` columns to compare
#'   as well, such as `"steps"` or `"spent_usd"`, or `NULL`. A task with a run
#'   that lacks the number is left out of that comparison, and a note counts
#'   it. A `TRUE`/`FALSE` or 0/1 column is a share, whose interval is never
#'   narrower than the number of tasks allows. Any other number gets a plain
#'   t interval, which has no width when every task shows the same difference.
#' @param by A column to break the results down by, such as `"family"`,
#'   `"size"` or `"split"`, which a task's own fields of those names fill.
#' @param capped What to do with runs a cap stopped (status `"budget"`):
#'   `"as_scored"` (the default) leaves their scores, `"drop"` leaves out
#'   their task and seed under every arm, `"wrong"` counts them as not
#'   solved. [hr_gate()] takes the same choice. The report needs the same
#'   seeds on every task, so `"drop"` takes more than that one pair: when
#'   `balance` is not given, the whole task goes, and the other tasks keep
#'   their seeds. When leaving out the seeds of the capped runs keeps more
#'   runs, as when a cap stopped most tasks on one seed, those seeds go
#'   instead.
#'   Tasks that hit a cap are often the hard ones, so what is left can be an
#'   easier set.
#' @param acted Whether to read the runs' traces for the settings each arm
#'   changed, and say in how many runs they did anything. `FALSE` skips the
#'   reading, which takes a while for many long runs. No score, interval or
#'   label depends on it.
#' @param ... Ignored.
#' @return An object of class `hr_experiment_report`, a list with
#'   \describe{
#'     \item{`comparisons`}{One row per arm other than the reference: `arm`,
#'       `reference`, `rerun` (whether it is a rerun of the reference), `estimate`,
#'       `lower`, `upper`, `p_disc`, `mdd`, `margin`, `margin_below_mdd`,
#'       `label`, `usd_per_solved` of the arm and `reference_usd_per_solved`
#'       (`Inf` when the arm cost something and solved nothing, `NA` when its
#'       cost is not known; [as_json()] writes these as the string `"Inf"`
#'       and as `null`), and
#'       `lower_family`, `upper_family` (the interval the label is read
#'       from), `family` (the number of comparisons it allows for) and
#'       `diff_var` (the variance the MDD rests on).}
#'     \item{`rerun`}{`flip_rate` and `estimate` of the rerun against the
#'       reference, or `NULL`.}
#'     \item{`caps`}{One row per arm: `runs`, `capped` (runs a cap stopped)
#'       and `capped_by`, `caps_off_runs` and `caps_off` (runs with a cap
#'       off or unable to act, and which), and `usd_cap_unenforced` (runs
#'       whose dollar cap could not act, as the model has no price). Scores
#'       do not depend on it; `notes` says it in words.}
#'     \item{`metrics`}{[hr_experiment_metrics()] of the runs compared.}
#'     \item{`report`}{The [hr_report()] behind it.}
#'     \item{`notes`}{What was left out and why, and how to read the labels.}
#'     \item{`acted`}{For arms made with [hr_config()], one row per arm and
#'       setting it changed: `runs` read, `acted_runs`, the same two for the
#'       reference, and `result`: `"acted"`, `"never acted"` (in no run of
#'       either arm, since a setting switched off shows in the reference's)
#'       or `"cannot tell"` (no recorded event shows it, or a trace is
#'       missing). `NULL` for other arms. `comparisons$never_acted` is `TRUE`
#'       for an arm none of whose changes ever acted: its result says nothing
#'       about them.}
#'     \item{`matched`, `outcomes`, `groups`}{The tables `compare_at`,
#'       `outcome` and `by` ask for, or `NULL`. With contrasts registered on
#'       the experiment, `comparisons` also has `registered` (whether the row
#'       is a registered comparison at its registered margin),
#'       `registered_after_runs` and `registered_margin`.}
#'   }
#' @seealso [hr_experiment()], [hr_report()], [hr_mdd()],
#'   `vignette("experiments")`, section "Reading an experiment"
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
                                 adjust = c("bonferroni", "none"),
                                 mdd_from = c("tasks", "runs"),
                                 compare_at = c("run", "usd", "tokens"), at = NULL,
                                 accept = NULL, outcome = NULL, by = NULL,
                                 capped = c("as_scored", "drop", "wrong"), acted = TRUE) {
  plain_args(amounts = outcome)
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  margin_given <- !missing(margin)
  balance_given <- !missing(balance)
  compare_at <- match.arg(compare_at)
  capped <- match.arg(capped)
  if (!isTRUE(acted) && !isFALSE(acted)) {
    gr_abort("`acted` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.null(at)) check_positive(at, "at")
  if (is.data.frame(x) && "status" %in% names(x)) {
    kept <- exp_capped_apply(x, capped)
    # A task that lost one seed would cost every other task that seed, so the
    # task goes, unless leaving out the seeds keeps more of the work: when a
    # cap stopped nearly every task on one seed, only that seed should go.
    whole <- if (!balance_given) kept$df$task %in% kept$tasks
    if (any(whole) && !all(whole) &&
        sum(!x$task %in% kept$tasks) >= sum(!x$seed %in% kept$seeds)) {
      kept$df <- kept$df[!whole, , drop = FALSE]
      kept$note <- c(kept$note, sprintf(paste0(
        "The other %d run(s) of those %d task(s) were left out too, so that the rest keep all ",
        "their seeds (balance = \"seeds\" leaves out the seeds instead). Tasks that hit a cap ",
        "are often the hard ones, so the tasks compared may be easier than the whole set."),
        sum(whole), length(kept$tasks)))
    }
    # `[` drops the attributes the notes below read.
    for (nm in c("manifest", "dir")) attr(kept$df, nm) <- attr(x, nm)
    x <- kept$df
    capped_note <- kept$note
  } else capped_note <- character(0)
  if (!is.character(adjust) || !length(adjust) || anyNA(adjust) ||
      !adjust[1L] %in% c("bonferroni", "none")) {
    gr_abort("`adjust` must be \"bonferroni\" or \"none\".", class = "gr_bad_setting")
  }
  adjust <- adjust[1L]
  if (!is.character(mdd_from) || !length(mdd_from) || anyNA(mdd_from) ||
      !mdd_from[1L] %in% c("tasks", "runs")) {
    gr_abort("`mdd_from` must be \"tasks\" or \"runs\".", class = "gr_bad_setting")
  }
  mdd_from <- mdd_from[1L]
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
  notes <- c(attr(bench, "notes"), capped_note)
  hashes <- tapply(as.character(x$arm_hash), x$arm, function(h) h[1])
  # An arm with the reference's own hash is its rerun, named or not.
  same <- setdiff(arms[which(hashes[arms] == hashes[[reference]])], reference)
  if (is.null(rerun)) {
    if (length(same)) {
      rerun <- same[1L]
      said <- sprintf("Arm '%s' repeats the reference, so it is read as the rerun.", rerun)
      gr_warn(paste("`rerun` was not given.", said), class = "hr_no_rerun")
      notes <- c(notes, said)
    }
  }
  mixed <- attr(x, "manifest")[["changes"]]
  if (length(mixed)) {
    notes <- c(notes, sprintf("The setup changed %d time(s) during the experiment (%s).",
                              length(mixed),
                              paste(unlist(lapply(mixed, function(m) m[["what"]])),
                                    collapse = "; ")))
  }
  if (is.null(rerun)) {
    gr_warn(paste0("The experiment has no rerun arm: without the reference run again, a ",
                   "difference cannot be told from rerun noise."), class = "hr_no_rerun")
    notes <- c(notes, "No rerun arm: differences are not set beside rerun noise.")
  } else if (!exp_same_arm(hashes, attr(x, "manifest"), rerun, reference)) {
    gr_warn(sprintf(paste0("The rerun arm '%s' has another configuration than '%s' ",
                           "(its hash differs), so it does not measure rerun noise."),
                    rerun, reference), class = "hr_rerun_differs")
    notes <- c(notes, "The rerun arm's configuration differs from the reference's.")
  }
  # All of them are the reference again: none is a comparison of the study. The
  # flips are counted on the one in `rerun`.
  reruns <- union(rerun, same)
  if (length(more <- setdiff(same, rerun))) {
    notes <- c(notes, sprintf(paste0("%s repeat%s the reference too, so %s outside the family; ",
                                     "the rerun noise is that of '%s'."),
                              paste(more, collapse = ", "), if (length(more) == 1L) "s" else "",
                              if (length(more) == 1L) "it is" else "they are", rerun))
  }
  others <- setdiff(arms, reference)
  reg <- attr(x, "manifest")[["contrasts"]]
  at_reg <- match(others, vapply(reg, function(r) {
    if (identical(r[["reference"]], reference)) r[["new"]] else NA_character_
  }, ""))
  reg_margin <- vapply(at_reg, function(i) {
    if (is.na(i)) NA_real_ else as_num1(reg[[i]][["margin"]])
  }, 0)
  margins <- stats::setNames(rep(margin, length(others)), others)
  if (!margin_given) margins[!is.na(reg_margin)] <- reg_margin[!is.na(reg_margin)]
  pairs <- cbind(others, rep(reference, length(others)))
  rpt <- hr_report(bench, contrasts = pairs, B = B, conf = conf, seed = seed,
                   min_runs = min_runs)
  # A task no run could score is in no interval, so it is not counted in the
  # design either: a table holds a task with every score or with none.
  scored <- bench[!is.na(bench$correct), , drop = FALSE]
  items <- unique(scored$item)
  I <- length(items)
  clusters <- scored$cluster[match(items, scored$item)]
  C <- length(unique(clusters))
  # Each item's mean outcome over seeds, per arm.
  item_mean <- function(a) {
    d <- scored[scored$arm == a, , drop = FALSE]
    tapply(as.numeric(d$correct), d$item, mean)[items]
  }
  ref_mean <- item_mean(reference)
  n_family <- max(1L, length(setdiff(others, reruns)))
  # The family the labels and the MDD allow for. The MDD's Holm level is
  # alpha / k one-sided, so the interval a label is read from is taken at
  # the matching two-sided level, 1 - (1 - conf) / k. A rerun is outside
  # the family: its comparison measures noise and is read at `conf`.
  k_family <- if (identical(adjust, "none")) 1L else n_family
  conf_family <- 1 - (1 - conf) / k_family
  fam <- NULL
  if (k_family > 1L && !isTRUE(rpt$descriptive)) {
    fam_pairs <- pairs[!pairs[, 1L] %in% reruns, , drop = FALSE]
    # The same table, so what it warns of was said by the report above.
    fam <- suppressWarnings(hr_report(bench, contrasts = fam_pairs, B = B, conf = conf_family,
                                      seed = seed, min_runs = min_runs))$contrasts
  }
  # Why a comparison has no MDD, kept for the notes.
  mdd_errors <- character(0)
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
    is_rerun <- a %in% reruns
    kf <- if (is_rerun) 1L else k_family
    lo_f <- lo
    up_f <- up
    if (kf > 1L) {
      j <- if (is.null(fam)) integer(0) else which(fam$arm1 == a & fam$arm2 == reference)
      lo_f <- if (length(j)) fam$lower[j] else NA_real_
      up_f <- if (length(j)) fam$upper[j] else NA_real_
    }
    pa <- scored[scored$arm == a, c("item", "run", "correct")]
    pr <- scored[scored$arm == reference, c("item", "run", "correct")]
    pm <- merge(pa, pr, by = c("item", "run"))
    p_disc <- mean(pm$correct.x != pm$correct.y, na.rm = TRUE)
    # The interval is on each task's mean over its seeds, so the MDD takes
    # the variance of that difference, not of one run's. With one seed the
    # two are the same. The floor, for the MDD alone, is one differing pair:
    # 1 / seeds in one task, squared, over the tasks.
    d_task <- tapply(as.numeric(pm$correct.x) - as.numeric(pm$correct.y),
                     as.character(pm$item), mean, na.rm = TRUE)
    diff_var <- if (identical(mdd_from, "runs")) max(p_disc, 1 / nrow(pm)) else
      min(1, max(mean(d_task^2, na.rm = TRUE), I / nrow(pm)^2, na.rm = TRUE))
    mdd <- tryCatch(hr_mdd(I, n_clusters = if (C < I) C else NULL, icc = icc,
                           p_disc = diff_var, cv = exp_cluster_cv(clusters), alpha = (1 - conf) / 2,
                           n_contrasts = kf)$mdd,
                    error = function(e) {
                      mdd_errors <<- c(mdd_errors, conditionMessage(e))
                      NA_real_
                    })
    margin <- margins[[a]]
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
               upper_family = up_f, family = kf, diff_var = diff_var,
               stringsAsFactors = FALSE)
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
  for (m in unique(comp$margin[comp$margin_below_mdd])) {
    at_m <- comp$margin_below_mdd & comp$margin == m
    notes <- c(notes, sprintf(paste0(
      "At %d task(s) the smallest difference the design detects is %s points, above the ",
      "%s-point margin%s, so no comparison is called equivalent: \"not detected\" there means ",
      "the experiment is too small to tell, not that the arms are alike."), I,
      format(round(100 * min(comp$mdd[at_m]), 1)), format(100 * m),
      if (length(unique(comp$margin)) > 1L) {
        sprintf(" of %s", paste(comp$arm[at_m], collapse = ", "))
      } else ""))
  }
  if (anyNA(comp$mdd)) {
    why <- if (C < I && is.null(icc)) {
      sprintf(paste0("the %d task(s) sit in %d cluster(s) and `icc` was not given; give ",
                     "`icc`, the intra-cluster correlation of the paired difference"), I, C)
    } else {
      paste(unique(mdd_errors), collapse = " ")
    }
    notes <- c(notes, sprintf(paste0(
      "No design MDD for %d comparison(s): %s. Without an MDD no comparison is called ",
      "equivalent: \"not detected\" there does not mean the arms are alike."),
      sum(is.na(comp$mdd)), why))
  }
  if (identical(mdd_from, "runs")) {
    notes <- c(notes, paste0(
      "mdd_from = \"runs\": the MDD is that of a design with one seed per task. With ",
      "several seeds it is larger than the smallest difference this design detects."))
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
  caps <- exp_caps(keep)
  matched <- NULL
  if (!identical(compare_at, "run")) {
    sees <- exp_sees_itself(keep, attr(x, "manifest")[["runner"]])
    m <- exp_matched(keep, others, reference, compare_at, accept, at, conf,
                     gold = is.null(accept) && !sees)
    matched <- m$table
    notes <- c(notes, m$notes, sprintf(paste0(
      "At equal %s: on each task both arms get the same budget, and an arm whose runs cost less ",
      "makes more of them, stopping at the first it accepts (%s). The intervals are each ",
      "comparison's own."), if (identical(compare_at, "usd")) "dollars" else "tokens",
      if (!is.null(accept)) sprintf("one with `%s` TRUE", accept)
      else if (sees) "a run that passed the tests it could see" else "a run scored correct"))
    if (any(matched$gold_picked)) {
      said <- sprintf(paste0(
        "At equal spend the correct answers picked the run for %s: these results do not say ",
        "which runs looked good to the run itself, so an arm with several runs stops at its ",
        "first right one. Its score is the best it could reach, not what it would reach, and ",
        "gets no interval. Name a column a run could see with `accept`, or give ",
        "`accept = \"correct\"` if a run can see its own result."),
        paste(matched$arm[matched$gold_picked], collapse = ", "))
      gr_warn(said, class = "hr_accept_correct")
      notes <- c(notes, said)
    }
  }
  outcomes <- if (!is.null(outcome)) {
    do.call(rbind, lapply(outcome, function(o) {
      exp_outcome_table(keep, others, reference, o, conf)
    }))
  }
  for (i in which(outcomes$tasks < length(unique(keep$task)))) {
    notes <- c(notes, sprintf(paste0("%s: %d of %d task(s) were left out of the comparison of ",
                                     "`%s`, since one of their runs has no value for it."),
                              outcomes$arm[i], length(unique(keep$task)) - outcomes$tasks[i],
                              length(unique(keep$task)), outcomes$outcome[i]))
  }
  groups <- if (!is.null(by)) exp_group_table(keep, others, reference, by)
  if (!is.null(groups)) {
    notes <- c(notes, sprintf(paste0("The results by %s have no intervals: they say where to look ",
                                     "next, not what holds."), by))
  }
  if (length(reg)) {
    comp$registered <- !is.na(at_reg)
    comp$registered_after_runs <- vapply(at_reg, function(i) {
      if (is.na(i)) NA else isTRUE(reg[[i]][["after_runs"]])
    }, NA)
    extra <- comp$arm[!comp$registered & !comp$rerun]
    late <- comp$arm[comp$registered_after_runs %in% TRUE]
    if (length(extra)) {
      notes <- c(notes, sprintf("Not registered before the study, so exploratory: %s.",
                                paste(extra, collapse = ", ")))
    }
    if (length(late)) {
      notes <- c(notes, sprintf("Registered only after results existed: %s.",
                                paste(late, collapse = ", ")))
    }
    comp$registered_margin <- reg_margin
    # The registered test is the pair at its margin, so a row read at
    # another margin is not it.
    moved <- which(!is.na(reg_margin) & abs(comp$margin - reg_margin) > 1e-9)
    comp$registered[moved] <- FALSE
    for (i in moved) {
      notes <- c(notes, sprintf(paste0(
        "%s was registered at a margin of %s points and is read here at %s, so this is not the ",
        "registered test. Leave `margin` out to use the registered one."), comp$arm[i],
        format(100 * reg_margin[i]), format(100 * comp$margin[i])))
    }
  }
  notes <- c(notes, exp_caps_notes(caps, capped))
  did <- if (acted) exp_acted(keep, attr(x, "manifest")[["arm_settings"]], setdiff(others, reruns), reference)
  if (!is.null(did)) {
    comp$never_acted <- vapply(comp$arm, function(a) {
      r <- did$result[did$arm == a]
      if (length(r)) all(r == "never acted") else NA
    }, NA, USE.NAMES = FALSE)
    notes <- c(notes, exp_acted_notes(did))
  }
  structure(list(comparisons = comp, rerun = rr, caps = caps, metrics = hr_experiment_metrics(keep),
                 report = rpt, notes = unique(c(notes, rpt$notes)), matched = matched,
                 outcomes = outcomes, groups = groups, acted = did),
            class = "hr_experiment_report")
}

#' Whether two arms of an experiment have one configuration: by the hashes the
#' runs are recorded under, or by the one an earlier version gave them both,
#' when it made one of the two and the manifest has it for the other.
#' @noRd
exp_same_arm <- function(hashes, manifest, a, b) {
  known <- function(arm) c(hashes[[arm]], unlist(manifest[["arm_hashes_before"]][[arm]]))
  hashes[[a]] %in% known(b) || hashes[[b]] %in% known(a)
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
                if (is.na(r$mdd)) "-" else sprintf("%.1f", 100 * r$mdd),
                if (identical(r$label, "equivalent within margin")) {
                  sprintf("%s of %s points", r$label, format(100 * r$margin))
                } else r$label,
                if (r$rerun) " (rerun)" else if (isTRUE(r$never_acted)) " (never acted)" else ""))
  }
  d <- x[["acted"]]
  for (i in which(d$result == "acted")) {
    cat(sprintf("  %-18s %s acted in %d of %d run(s), %d of %d under the reference\n", d$arm[i],
                d$setting[i], d$acted_runs[i], d$runs[i], d$reference_acted_runs[i],
                d$reference_runs[i]))
  }
  m <- x[["matched"]]
  for (i in seq_len(NROW(m))) {
    cat(sprintf("  %-18s %s points [%s, %s] at equal %s (%s against %s run(s) a task)%s\n",
                m$arm[i], pp(m$estimate[i]), pp(m$lower[i]), pp(m$upper[i]),
                if (identical(m$unit[i], "usd")) "dollars" else m$unit[i],
                format(round(m$runs[i], 1)), format(round(m$reference_runs[i], 1)),
                if (isTRUE(m[["gold_picked"]][i])) {
                  ", the run picked by the correct answers: not a fair comparison"
                } else ""))
  }
  o <- x[["outcomes"]]
  for (i in seq_len(NROW(o))) {
    f <- function(v) format(signif(v, 4))
    cat(sprintf("  %-18s %s: %s against %s, difference %s [%s, %s]\n", o$arm[i], o$outcome[i],
                f(o$mean[i]), f(o$reference_mean[i]), f(o$estimate[i]), f(o$lower[i]),
                f(o$upper[i])))
  }
  g <- x[["groups"]]
  for (i in seq_len(NROW(g))) {
    cat(sprintf("  %-18s %s %s: %s points on %d task(s)\n", g$arm[i], g$by[i], g$group[i],
                pp(g$estimate[i]), g$tasks[i]))
  }
  for (n in x$notes) cat(paste(strwrap(n, exdent = 2, prefix = "  "), collapse = "\n"), "\n")
  invisible(x)
}
