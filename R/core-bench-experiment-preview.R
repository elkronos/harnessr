# core-bench-experiment-preview.R: what a study would cost and could show,
# before it is run, and a small pilot that measures the two numbers a design
# needs: the cost of a run and how often runs disagree.

#' What an experiment would cost, and what it could detect
#'
#' `hr_experiment_preview()` takes the arms, tasks and seeds you would give
#' [hr_experiment()] and says, without a model call and without writing
#' anything, how many runs that is, the most it can cost, what it is
#' expected to cost and take, and the smallest difference it can detect.
#'
#' The worst case is the runs times the most one run may cost: `run_usd`, or
#' else the arm's own cap (`budget.max_usd`) when the arm is an
#' [hr_config()], or is held as a whole to the configuration in its `config`
#' field, as `ag_edits_arm()` and `ag_swarm_arm()` are. It is always shown.
#' When a run has no limit in dollars it is `Inf`, and the preview says so. `max_usd`, the budget of the whole
#' experiment, is set beside it and not mixed into it.
#'
#' The expected cost, the time and the detectable difference need numbers
#' only runs can give, so they are `NA` without a `pilot`. The detectable
#' difference is [hr_mdd()]'s, at power 0.8, for `length(arms)` less the
#' reference and its reruns comparisons, with one run per task: more seeds
#' lower it by an amount the pilot is too small to say. Clusters of unequal
#' size raise it, by the sizes the tasks have. The expected cost
#' rests on the pilot runs whose cost is known, and a note counts the others.
#'
#' @param arms,tasks,seeds,max_usd,run_usd,workers As in [hr_experiment()],
#'   and held to the same checks.
#' @param reruns Names of arms that repeat another, as in [hr_experiment()],
#'   which must be given for every such arm. They cost money and are not
#'   counted as comparisons.
#' @param pilot An [hr_experiment_pilot()] result, or `NULL`.
#' @param p_disc The share of tasks on which two arms disagree, in place of
#'   the pilot's.
#' @param icc The intra-cluster correlation for [hr_mdd()], needed only when
#'   some cluster holds more than one task.
#' @param x An `hr_experiment_preview`.
#' @param ... Ignored.
#' @return An object of class `hr_experiment_preview`, a list with `arms`
#'   (one row per arm: `runs`, `run_cap_usd`, `worst_usd`, `expected_usd`,
#'   `expected_seconds`), the totals `runs`, `worst_usd`, `expected_usd` and
#'   `expected_seconds` (divided by `workers`), `max_usd`, `tasks`,
#'   `clusters`, `seeds`, `comparisons`, `p_disc`, `mdd` and `notes`.
#' @seealso [hr_experiment()], [hr_design_study()], [hr_mdd()],
#'   `vignette("experiments")`, section "Before you spend"
#' @family harness
#' @export
#' @examples
#' arms <- list(ref = hr_config("automated"),
#'              short = hr_config("automated", budget.max_steps = 20))
#' tasks <- list(a = list(p = 0.5), b = list(p = 0.9))
#' hr_experiment_preview(arms, tasks, seeds = 1:3)
hr_experiment_preview <- function(arms, tasks, seeds = 1:5, max_usd = NULL, run_usd = NULL,
                                  workers = 1L, reruns = NULL, pilot = NULL, p_disc = NULL,
                                  icc = NULL) {
  plain_args()
  exp_check_arms(arms)
  exp_check_design(seeds, max_usd, run_usd, workers)
  if (!is.null(pilot) && !inherits(pilot, "hr_experiment_pilot")) {
    gr_abort("`pilot` must come from hr_experiment_pilot().", class = "gr_bad_setting")
  }
  tasks <- exp_tasks(tasks)
  exp_check_run_usd(run_usd, names(tasks))
  exp_check_repeats(arms, tasks)
  exp_check_clusters(tasks)
  exp_check_tags(tasks)
  exp_check_case(names(arms), names(tasks))
  exp_check_reruns(vapply(arms, exp_arm_hash, character(1)), reruns)
  n <- length(tasks)
  per_arm <- n * length(seeds)
  # The cap of a run of each task, a column for each arm.
  given <- exp_run_usd(run_usd, names(tasks)) %||% Inf
  cap <- vapply(arms, function(a) {
    # An arm built on one configuration is held to it as a whole.
    cfg <- if (inherits(a, "hr_arm")) a[["config"]] else a
    own <- if (inherits(cfg, "hr_config")) as_num1(cfg$values[["budget.max_usd"]], Inf) else Inf
    pmin(rep_len(given, max(n, 1L)), own)
  }, numeric(max(n, 1L)))
  cap <- matrix(cap, ncol = length(arms))
  known <- function(col) {
    vapply(names(arms), function(a) {
      i <- match(a, pilot$arms$arm)
      if (is.null(pilot) || is.na(i)) NA_real_ else pilot$arms[[col]][i]
    }, 0)
  }
  by_arm <- data.frame(arm = names(arms), runs = per_arm, run_cap_usd = apply(cap, 2L, max),
                       worst_usd = if (length(run_usd) > 1L) colSums(cap) * length(seeds) else
                         cap[1L, ] * per_arm,
                       expected_usd = unname(known("usd_per_run") * per_arm),
                       expected_seconds = unname(known("seconds_per_run") * per_arm),
                       stringsAsFactors = FALSE)
  notes <- character(0)
  open <- by_arm$arm[!is.finite(by_arm$worst_usd)]
  if (length(open)) {
    notes <- c(notes, sprintf(paste0("No limit on what one run may cost in %s, so there is no ",
                                     "worst case. Give `run_usd` or set `budget.max_usd`."),
                              paste(open, collapse = ", ")))
  }
  worst <- sum(by_arm$worst_usd)
  if (!is.null(max_usd) && worst > max_usd) {
    notes <- c(notes, sprintf(paste0("The worst case is above `max_usd`: the budget of %s US ",
                                     "dollars could stop the experiment before every run is made."),
                              exp_usd_text(max_usd)))
  }
  if (is.null(pilot)) {
    notes <- c(notes, paste("No pilot, so the expected cost and time are not known;",
                            "hr_experiment_pilot() measures them."))
  } else if (length(miss <- setdiff(names(arms), pilot$arms$arm))) {
    notes <- c(notes, sprintf("The pilot did not run arm(s) %s, so the totals are not known.",
                              paste(miss, collapse = ", ")))
  }
  # A pilot saved by an earlier version does not count them.
  no_cost <- pilot$arms[["usd_unknown"]]
  for (i in which(no_cost > 0L & pilot$arms$arm %in% names(arms))) {
    r <- pilot$arms[i, ]
    notes <- c(notes, if (is.na(r$usd_per_run)) {
      sprintf(paste0("The cost of all %d pilot run(s) of %s is unknown, so its expected cost ",
                     "is not known."), r$runs, r$arm)
    } else {
      sprintf(paste0("The expected cost of %s leaves out %d of its %d pilot run(s), whose cost ",
                     "is unknown: the true cost may be higher."), r$arm, no_cost[i], r$runs)
    })
  }
  p <- p_disc %||% pilot$p_disc_design %||% NA_real_
  in_cluster <- vapply(names(tasks), function(id) {
    exp_cluster_or_task(exp_task_field(tasks[[id]], "cluster") %||% id, id)
  }, "")
  clusters <- length(unique(in_cluster))
  k <- max(1L, length(arms) - 1L - length(unique(reruns)))
  mdd <- NA_real_
  if (length(arms) < 2L) {
    notes <- c(notes, "One arm: nothing is compared.")
  } else if (is.na(p)) {
    notes <- c(notes, "The detectable difference needs a pilot or `p_disc`.")
  } else {
    mdd <- tryCatch(hr_mdd(n, n_clusters = if (clusters < n) clusters, icc = icc, p_disc = p,
                           cv = exp_cluster_cv(in_cluster), n_contrasts = k)$mdd,
                    error = function(e) {
                      notes <<- c(notes, paste("No detectable difference:", conditionMessage(e)))
                      NA_real_
                    })
  }
  structure(list(arms = by_arm, runs = sum(by_arm$runs), worst_usd = worst,
                 expected_usd = sum(by_arm$expected_usd),
                 expected_seconds = sum(by_arm$expected_seconds) / workers, max_usd = max_usd,
                 tasks = n, clusters = clusters, seeds = length(seeds), comparisons = k,
                 p_disc = p, mdd = mdd, notes = notes), class = "hr_experiment_preview")
}

#' How much clusters differ in size, for hr_mdd(): the coefficient of
#' variation of the tasks per cluster, 0 when all have as many. `cluster` is
#' the cluster of each task. The deviation is that of these clusters, not an
#' estimate for others (n, not n - 1), as the correction (cv^2 + 1) x m needs
#' to give the mean size of the cluster a task is in.
#' @noRd
exp_cluster_cv <- function(cluster) {
  n <- tabulate(match(cluster, unique(cluster)))
  if (length(unique(n)) < 2L) return(0)
  sqrt(mean((n - mean(n))^2)) / mean(n)
}

#' @rdname hr_experiment_preview
#' @export
print.hr_experiment_preview <- function(x, ...) {
  usd <- function(v) if (is.na(v)) "not known" else if (!is.finite(v)) "no limit" else
    paste(exp_usd_text(round(v, 2), nsmall = 2), "US dollars")
  cat(sprintf("<hr_experiment_preview> %d run(s): %d arm(s), %d task(s), %d seed(s)\n",
              x$runs, nrow(x$arms), x$tasks, x$seeds))
  cat(sprintf("  At most:   %s%s\n", usd(x$worst_usd),
              if (is.null(x$max_usd)) "" else sprintf(" (budget %s)", usd(x$max_usd))))
  cat(sprintf("  Expected:  %s\n", usd(x$expected_usd)))
  cat(sprintf("  Time:      %s\n", if (is.na(x$expected_seconds)) "not known" else
    sprintf("%s hours", format(round(x$expected_seconds / 3600, 2)))))
  cat(sprintf("  Smallest difference it can detect: %s\n",
              if (is.na(x$mdd)) "not known" else sprintf("%.1f points", 100 * x$mdd)))
  for (n in x$notes) cat(paste(strwrap(n, exdent = 2, prefix = "  "), collapse = "\n"), "\n")
  invisible(x)
}

#' A small pilot of an experiment
#'
#' `hr_experiment_pilot()` runs a few of an experiment's tasks under each
#' arm, in a folder of its own, and measures what a design needs: what a run
#' costs, how long it takes and how often two runs of one task disagree.
#' Pass the result to [hr_experiment_preview()], or its `usd_per_run_max` and
#' `p_disc_design` to [hr_design_study()] as `run_usd` and `p_disc`.
#'
#' The tasks are drawn at random with `task_seed`, and the session's own
#' random numbers are left as they were. A pilot spends money, so `max_usd`
#' has no default.
#'
#' A pilot is for cost and noise. Its few tasks say nothing reliable about
#' which arm is better, so it reports no comparison. When a change is chosen
#' by looking at them, name them as the `search_tasks` of [hr_propose()].
#'
#' When `dir` already holds this pilot, the figures come from the runs of the
#' `arms`, tasks and `seeds` asked for; `spent_usd` is what the folder cost
#' in all.
#'
#' A run whose cost is unknown is left out of `usd_per_run` and counted in
#' `usd_unknown`. In `usd_per_run_max` it counts as `run_usd`, the most it can
#' have cost; without `run_usd` the maximum is `NA`.
#'
#' @param arms,tasks,runner,seeds,max_usd,run_usd As in [hr_experiment()].
#'   Two seeds or more are needed to see how often runs disagree.
#' @param dir The pilot's folder: not the experiment's.
#' @param n_tasks How many tasks to run.
#' @param task_seed The seed of the draw of tasks.
#' @param x An `hr_experiment_pilot`.
#' @param ... For `hr_experiment_pilot()`, further arguments of
#'   [hr_experiment()], such as `workers`; ignored by `print()`.
#' @return An object of class `hr_experiment_pilot`, a list with `arms` (one
#'   row per arm: `runs`, `usd_per_run`, `usd_per_run_max`,
#'   `seconds_per_run`, `flip_rate`, the chance that two runs of one task
#'   disagree, and `usd_unknown`), `p_disc` (the largest share of task and
#'   seed pairs on which an arm disagrees with the first), `p_disc_upper`
#'   (its upper 95% bound over the tasks on which both arms were scored, the
#'   largest over the arms), `p_disc_design` (`p_disc`, or the bound when no pair
#'   disagreed), `usd_per_run_max`, `tasks` (the ids run), `spent_usd` and
#'   `experiment` (the [hr_experiment()] behind it).
#' @seealso [hr_experiment_preview()], [hr_design_study()],
#'   `vignette("experiments")`, section "Before you spend"
#' @family harness
#' @export
#' @examples
#' tasks <- stats::setNames(lapply(1:20, function(i) list(p = i / 20)), paste0("t", 1:20))
#' runner <- function(arm, task, seed, run_dir) {
#'   list(correct = (seed * 7 + 20 * task$p) %% 3 > arm$bar, spent_usd = 0.02)
#' }
#' pilot <- hr_experiment_pilot(list(a = list(bar = 0), b = list(bar = 1)), tasks, runner,
#'                              tempfile("pilot-"), max_usd = 1)
#' pilot
hr_experiment_pilot <- function(arms, tasks, runner, dir, max_usd, n_tasks = 4L, seeds = 1:2,
                                run_usd = NULL, task_seed = 1L, ...) {
  # hr_experiment() converts the tasks, and knows their earlier hashes.
  plain_args(skip = "tasks")
  if (missing(max_usd) || is.null(max_usd)) {
    gr_abort("A pilot needs a budget: give `max_usd`.", class = "gr_bad_setting")
  }
  check_positive(max_usd, "max_usd")
  check_positive(n_tasks, "n_tasks")
  check_whole(n_tasks, "n_tasks")
  tasks <- exp_tasks(tasks)
  if (file.exists(file.path(dir, "experiment.json"))) {
    was <- hr_experiment_read(dir)
    if (length(setdiff(was$task, names(tasks)))) {
      gr_abort("`dir` holds another experiment; give the pilot a folder of its own.",
               class = "gr_bad_setting")
    }
  }
  exp_check_run_usd(run_usd, names(tasks))
  pick <- with_private_rng(task_seed, sample(names(tasks), min(n_tasks, length(tasks))))
  ex <- hr_experiment(arms, tasks[sort(pick, method = "radix")], runner, dir, seeds = seeds,
                      max_usd = max_usd, run_usd = run_usd, ...)
  df <- as.data.frame(unclass(ex), stringsAsFactors = FALSE)
  df <- df[df$task %in% pick & df$arm %in% names(arms) & df$seed %in% seeds, , drop = FALSE]
  mean_na <- function(v) if (all(is.na(v))) NA_real_ else mean(v, na.rm = TRUE)
  # Exact bound with the tasks as trials: runs of one task are not
  # independent looks. `n` counts the tasks that could have disagreed.
  bound <- function(p, n) {
    if (is.na(p) || !n) NA_real_ else if (p >= 1) 1 else stats::qbeta(0.95, p * n + 1, n - p * n)
  }
  rows <- do.call(rbind, lapply(names(arms), function(a) {
    d <- df[df$arm == a, , drop = FALSE]
    cost <- exp_known_usd(d)
    usd <- cost$usd[cost$known]
    # The chance that two different runs of a task disagree, over the tasks.
    flips <- vapply(split(d$correct, d$task), function(v) {
      v <- v[!is.na(v)]
      m <- length(v)
      if (m < 2L) NA_real_ else 2 * sum(v) * sum(!v) / (m * (m - 1))
    }, 0)
    data.frame(arm = a, runs = nrow(d), usd_per_run = mean_na(usd),
               usd_per_run_max = if (all(cost$known)) {
                 if (length(usd)) max(usd) else NA_real_
               } else max(usd, exp_run_usd(run_usd, d$task[!cost$known]) %||% NA_real_),
               seconds_per_run = mean_na(d$seconds), flip_rate = mean_na(flips),
               usd_unknown = sum(!cost$known), flip_tasks = sum(!is.na(flips)),
               stringsAsFactors = FALSE)
  }))
  against <- lapply(names(arms)[-1L], function(a) {
    m <- merge(df[df$arm == names(arms)[1L], c("task", "seed", "correct")],
               df[df$arm == a, c("task", "seed", "correct")], by = c("task", "seed"))
    m[!is.na(m$correct.x) & !is.na(m$correct.y), , drop = FALSE]
  })
  share <- vapply(against, function(m) mean_na(m$correct.x != m$correct.y), 0)
  paired <- !is.na(share)
  p <- if (any(paired)) max(share[paired]) else mean_na(rows$flip_rate)
  # Each comparison is bounded over its own tasks: an arm scored on few of
  # them can hide more than the one with the largest share.
  uppers <- if (any(paired)) {
    mapply(bound, share[paired], vapply(against[paired], function(m) length(unique(m$task)), 0L))
  } else mapply(bound, rows$flip_rate, rows$flip_tasks)
  upper <- if (is.na(p)) NA_real_ else max(uppers, na.rm = TRUE)
  rows$flip_tasks <- NULL
  structure(list(arms = rows, p_disc = p, p_disc_upper = upper,
                 p_disc_design = if (is.na(p)) NA_real_ else if (p > 0) p else upper,
                 usd_per_run_max = suppressWarnings(mean_na(max(rows$usd_per_run_max, na.rm = FALSE))),
                 tasks = sort(unique(df$task), method = "radix"), spent_usd = attr(ex, "spent_usd"),
                 experiment = ex), class = "hr_experiment_pilot")
}

#' @rdname hr_experiment_pilot
#' @export
print.hr_experiment_pilot <- function(x, ...) {
  cat(sprintf("<hr_experiment_pilot> %d task(s), %s US dollars spent\n", length(x$tasks),
              exp_usd_text(round(x$spent_usd, 4))))
  f <- function(v, d) ifelse(is.na(v), "-", exp_usd_text(round(v, d)))
  for (i in seq_len(nrow(x$arms))) {
    r <- x$arms[i, ]
    no_cost <- r[["usd_unknown"]] %||% 0L
    cat(sprintf("  %-18s %d run(s), %s US dollars and %s seconds a run, two runs disagree %s%%%s\n",
                r$arm, r$runs, f(r$usd_per_run, 4), f(r$seconds_per_run, 1),
                f(100 * r$flip_rate, 0),
                if (no_cost > 0L) sprintf(", %d run(s) of unknown cost not counted", no_cost)
                else ""))
  }
  if (!is.na(x$p_disc)) {
    cat(sprintf("  Arms disagree on %s%% of pairs, at most %s%% (95%% bound).\n",
                f(100 * x$p_disc, 0), f(100 * x$p_disc_upper, 0)))
  }
  invisible(x)
}
