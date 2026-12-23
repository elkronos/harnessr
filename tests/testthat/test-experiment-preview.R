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
