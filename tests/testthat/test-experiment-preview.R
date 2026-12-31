# test-experiment-preview.R: what a study would cost and detect, and the pilot
# that measures the two numbers a design needs. No model is called.

preview_tasks <- function(n = 20) {
  stats::setNames(lapply(seq_len(n), function(i) list(k = i)), sprintf("t%02d", seq_len(n)))
}

test_that("the worst case is runs times cap, and is infinite without one", {
  arms <- list(ref = hr_config("automated", budget.max_usd = 2),
               new = hr_config("automated", budget.max_usd = 0.5))
  p <- hr_experiment_preview(arms, preview_tasks(10), seeds = 1:3)
  expect_identical(p$runs, 60L)
  expect_equal(p$arms$worst_usd, c(60, 15))
  expect_equal(p$worst_usd, 75)
  expect_true(is.na(p$expected_usd))
  expect_true(is.na(p$mdd))
  # `run_usd` tightens an arm's cap and never raises it.
  expect_equal(hr_experiment_preview(arms, preview_tasks(10), seeds = 1:3,
                                     run_usd = 1)$arms$run_cap_usd, c(1, 0.5))
  # The budget is set beside the worst case, not in place of it.
  b <- hr_experiment_preview(arms, preview_tasks(10), seeds = 1:3, max_usd = 5)
  expect_equal(b$worst_usd, 75)
  expect_match(b$notes, "above `max_usd`", all = FALSE)
  open <- hr_experiment_preview(list(a = list(x = 1), b = list(x = 2)), preview_tasks(3))
  expect_identical(open$worst_usd, Inf)
  expect_match(open$notes, "no worst case", all = FALSE)
  expect_output(print(open), "no limit")
})

test_that("a pilot gives cost, noise and the detectable difference", {
  tasks <- preview_tasks()
  # Arm b costs three times as much. Odd seeds of a disagree with even ones.
  runner <- function(arm, task, seed, run_dir) {
    list(correct = if (arm$name == "a") seed %% 2 == 1 else TRUE, spent_usd = arm$usd)
  }
  arms <- list(a = list(name = "a", usd = 0.01), b = list(name = "b", usd = 0.03))
  set.seed(99)
  before <- .Random.seed
  dir <- withr::local_tempdir()
  pilot <- hr_experiment_pilot(arms, tasks, runner, file.path(dir, "p"), max_usd = 1)
  expect_identical(.Random.seed, before)
  expect_length(pilot$tasks, 4L)
  expect_equal(pilot$arms$usd_per_run, c(0.01, 0.03))
  expect_equal(pilot$arms$flip_rate, c(1, 0))
  expect_equal(pilot$p_disc, 0.5)
  expect_gt(pilot$p_disc_upper, 0.5)
  expect_equal(pilot$spent_usd, 8 * 0.01 + 8 * 0.03)
  # The draw is the same for the same seed.
  again <- hr_experiment_pilot(arms, tasks, runner, file.path(dir, "p2"), max_usd = 1)
  expect_identical(again$tasks, pilot$tasks)
  p <- hr_experiment_preview(arms, tasks, seeds = 1:2, run_usd = 0.05, pilot = pilot)
  expect_equal(p$expected_usd, 40 * 0.01 + 40 * 0.03)
  expect_equal(p$worst_usd, 80 * 0.05)
  expect_equal(p$mdd, hr_mdd(20, p_disc = 0.5)$mdd)
  expect_output(print(pilot), "two runs disagree")
})

test_that("a pilot whose runs all agree designs with the bound, not with zero", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.01)
  pilot <- hr_experiment_pilot(list(a = 1, b = 2), preview_tasks(), runner,
                               withr::local_tempdir(), max_usd = 1)
  expect_identical(pilot$p_disc, 0)
  expect_equal(pilot$p_disc_design, stats::qbeta(0.95, 1, 4))
})

test_that("a pilot needs a budget and a folder of its own", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  expect_error(hr_experiment_pilot(list(a = 1), preview_tasks(), runner, tempfile()),
               class = "gr_bad_setting")
  dir <- withr::local_tempdir()
  hr_experiment(list(a = 1), list(other = list(k = 1)), runner, dir, seeds = 1)
  expect_error(hr_experiment_pilot(list(a = 1), preview_tasks(), runner, dir, max_usd = 1),
               "folder of its own", class = "gr_bad_setting")
})

two_arms <- list(a = list(name = "a"), b = list(name = "b"))
quiet_pilot <- function(...) suppressWarnings(hr_experiment_pilot(...))

test_that("the bound counts the tasks that could have disagreed", {
  # b is scored on k of the 10 tasks.
  scored_on <- function(k) function(arm, task, seed, run_dir) {
    list(correct = if (arm$name == "b" && task$k > k) NA else TRUE, spent_usd = 0.01)
  }
  for (k in c(10, 5, 1)) {
    p <- quiet_pilot(two_arms, preview_tasks(10), scored_on(k), withr::local_tempdir(),
                     max_usd = 5, n_tasks = 10, seeds = 1)
    expect_equal(p$p_disc_upper, 1 - 0.05^(1 / k))
    expect_equal(p$p_disc_design, 1 - 0.05^(1 / k))
  }
  # One arm: only a task with two runs can disagree with itself.
  one <- quiet_pilot(two_arms["a"], preview_tasks(10), function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 1)
  }, withr::local_tempdir(), max_usd = 12, n_tasks = 10)
  expect_equal(one$p_disc_upper, 1 - 0.05^(1 / 2))
})

test_that("a pilot reports the seeds and tasks of this call", {
  dir <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    list(correct = arm$name == "a" || seed > 2, spent_usd = if (seed > 2) 1 else 0.01)
  }
  hr_experiment_pilot(two_arms, preview_tasks(4), runner, dir, max_usd = 100, seeds = 1:4)
  p <- hr_experiment_pilot(two_arms, preview_tasks(4), runner, dir, max_usd = 100, seeds = 1:2)
  expect_identical(p$arms$runs, c(8L, 8L))
  expect_equal(p$arms$usd_per_run, c(0.01, 0.01))
  expect_equal(p$p_disc, 1)
  # The folder's spend is the folder's.
  expect_equal(p$spent_usd, 16 * 1.01)
  # A budget that stopped it: only the tasks that ran are listed.
  short <- quiet_pilot(two_arms, preview_tasks(4), function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 1)
  }, withr::local_tempdir(), max_usd = 3)
  expect_identical(short$tasks, c("t01", "t02"))
  expect_output(print(short), "2 task\\(s\\)")
})

test_that("a pilot run of unknown cost is counted at the most it can have cost", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = if (arm$name == "b" && task$k == 1) NA else 0.2)
  }
  pilot <- function(run_usd) quiet_pilot(two_arms, preview_tasks(4), runner,
                                         withr::local_tempdir(.local_envir = parent.frame()),
                                         max_usd = 1000, run_usd = run_usd)
  p <- pilot(3)
  expect_equal(p$arms$usd_unknown, c(0, 2))
  expect_equal(p$arms$usd_per_run, c(0.2, 0.2))
  expect_equal(p$arms$usd_per_run_max, c(0.2, 3))
  expect_equal(p$usd_per_run_max, 3)
  expect_output(print(p), "2 run\\(s\\) of unknown cost not counted")
  v <- hr_experiment_preview(two_arms, preview_tasks(4), seeds = 1:2, run_usd = 3, pilot = p)
  expect_match(v$notes, "of b leaves out 2 of its 8 pilot run\\(s\\)", all = FALSE)
  # Without a bound the most is not known.
  no_cost <- quiet_pilot(two_arms, preview_tasks(2), function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = if (arm$name == "b") NA else 0.2)
  }, withr::local_tempdir(), max_usd = 50, run_usd = 1, n_tasks = 2)
  v <- hr_experiment_preview(two_arms, preview_tasks(4), pilot = no_cost)
  expect_match(v$notes, "all 4 pilot run\\(s\\) of b is unknown", all = FALSE)
  # A pilot from an earlier version has no such count.
  p$arms$usd_unknown <- NULL
  expect_false(any(grepl("leaves out", hr_experiment_preview(two_arms, preview_tasks(4),
                                                             pilot = p)$notes)))
})

test_that("the preview refuses what the experiment refuses", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.01)
  tasks <- preview_tasks(3)
  same <- list(a = list(x = 1), b = list(x = 1))
  spaced <- stats::setNames(two_arms, c("a b", "c"))
  tagged <- list(t1 = list(tags = "R;Mac"))
  bad <- list(list(two_arms, tasks, seeds = 1.5), list(two_arms, tasks, seeds = Inf),
              list(two_arms, tasks, seeds = 1, workers = 0.25),
              list(two_arms, tasks, seeds = 1, workers = 5),
              list(two_arms, tasks, seeds = 1, reruns = "b"), list(same, tasks, seeds = 1),
              list(spaced, tasks, seeds = 1), list(two_arms, tagged, seeds = 1))
  for (args in bad) {
    expect_error(do.call(hr_experiment_preview, args), class = "gr_bad_setting")
    expect_error(do.call(hr_experiment, c(args, list(runner = runner, dir = tempfile("no-")))),
                 class = "gr_bad_setting")
  }
  expect_identical(hr_experiment_preview(same, tasks, seeds = 1, reruns = "b")$runs, 6L)
})

test_that("an arm held to one configuration is priced at its cap", {
  cfg <- hr_config("automated", budget.max_usd = 2)
  p <- hr_experiment_preview(list(ref = cfg, edited = ag_edits_arm(cfg)), preview_tasks(3),
                             seeds = 1:2)
  expect_equal(p$arms$run_cap_usd, c(2, 2))
  expect_equal(p$worst_usd, 24)
  expect_false(any(grepl("No limit", p$notes)))
  # An ordinary hr_arm() names no configuration, so it has no cap.
  open <- hr_experiment_preview(list(x = hr_arm("x", function(item, ctx) "y")), preview_tasks(3))
  expect_identical(open$worst_usd, Inf)
})

test_that("the detectable difference counts clusters of unequal size", {
  arms <- list(a = list(x = 1), b = list(x = 2))
  mdd <- function(cluster) {
    tasks <- stats::setNames(lapply(cluster, function(k) list(cluster = k)), paste0("t", seq_along(cluster)))
    hr_experiment_preview(arms, tasks, icc = 0.2, p_disc = 0.3)$mdd
  }
  sizes <- c(6, 1, 1, 1, 1, 1, 1)
  cv <- sqrt(mean((sizes - mean(sizes))^2)) / mean(sizes)
  expect_equal(mdd(paste0("r", c(rep(1, 6), 2:7))),
               hr_mdd(12, n_clusters = 7, icc = 0.2, p_disc = 0.3, cv = cv)$mdd)
  expect_identical(mdd(paste0("r", rep(1:6, each = 2))),
                   hr_mdd(12, n_clusters = 6, icc = 0.2, p_disc = 0.3)$mdd)
})

test_that("a rerun named twice is one rerun", {
  arms <- list(a = list(x = 1), b = list(x = 1), c = list(x = 2), d = list(x = 3))
  look <- function(reruns) {
    hr_experiment_preview(arms, preview_tasks(40), reruns = reruns, p_disc = 0.2)[c("comparisons", "mdd")]
  }
  expect_identical(look("b")$comparisons, 2L)
  expect_identical(look(c("b", "b")), look("b"))
})

test_that("small and large amounts of money are printed in plain digits", {
  runner <- function(arm, task, seed) list(score = 1, usd = 0.00005)
  dir <- withr::local_tempdir()
  pilot <- hr_experiment_pilot(list(a = 1, b = 2), preview_tasks(), runner, file.path(dir, "p"), max_usd = 1)
  pilot$spent_usd <- 0.0001
  pilot$arms$usd_per_run <- 0.0001
  text <- paste(utils::capture.output(print(pilot)), collapse = "\n")
  expect_match(text, ", 0.0001 US dollars spent", fixed = TRUE)
  expect_match(text, "run(s), 0.0001 US dollars and", fixed = TRUE)
  expect_false(grepl("e-0", text, fixed = TRUE))
  design <- structure(list(new = list(name = "a"), reference = list(name = "b"), margin = 0.1, hypothesis = "h",
                           n_tasks = 1L, seeds = 1L, runs = 2, cost_usd = 0.00002, max_usd = 100000,
                           runnable = TRUE),
                      class = "hr_study_design")
  text <- paste(utils::capture.output(print(design)), collapse = "\n")
  expect_match(text, "up to 0.00002 US dollars (budget 100000)", fixed = TRUE)
})
