# test-experiment-report.R: comparisons on synthetic experiments whose true
# effects are known. A large effect is detected, a rerun is not, and a
# margin below the design MDD never yields an equivalence claim.

synthetic <- function(lift, n_tasks = 40, seeds = 1:5, seed = 7, rerun_same = TRUE) {
  set.seed(seed)
  tasks <- stats::setNames(lapply(seq_len(n_tasks), function(i) list(p = stats::runif(1, 0.2, 0.8))),
                           paste0("t", seq_len(n_tasks)))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = stats::runif(1) < min(1, task$p + arm$lift), spent_usd = arm$usd,
         status = "done")
  }
  arms <- list(ref = list(lift = 0, usd = 0.02),
               ref_rerun = if (rerun_same) list(lift = 0, usd = 0.02) else list(lift = 0, usd = 0.03),
               new = list(lift = lift, usd = 0.01))
  hr_experiment(arms, tasks, runner, withr::local_tempdir(.local_envir = parent.frame()),
                seeds = seeds, reruns = if (rerun_same) "ref_rerun")
}

test_that("a large effect is detected and the rerun is not", {
  ex <- synthetic(lift = 0.5)
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200)
  expect_s3_class(rpt, "hr_experiment_report")
  cmp <- rpt$comparisons
  expect_identical(cmp$label[cmp$arm == "new"], "detected: better")
  expect_false(startsWith(cmp$label[cmp$arm == "ref_rerun"], "detected"))
  expect_true(cmp$rerun[cmp$arm == "ref_rerun"])
  expect_gt(rpt$rerun$flip_rate, 0)
  expect_match(rpt$notes, "rerun flipped", all = FALSE)
  # Cost per solved task comes from the report.
  expect_lt(cmp$usd_per_solved[cmp$arm == "new"], cmp$reference_usd_per_solved[1])
  expect_output(print(rpt), "detected: better")
})

test_that("a margin below the design MDD is never called equivalent", {
  ex <- synthetic(lift = 0, n_tasks = 20)
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", margin = 0.05, B = 200)
  cmp <- rpt$comparisons
  expect_true(all(cmp$margin_below_mdd))
  expect_false(any(cmp$label == "equivalent within margin"))
  expect_match(rpt$notes, "too small to tell", all = FALSE)
})

test_that("a wide margin above the MDD can show equivalence", {
  ex <- synthetic(lift = 0, n_tasks = 120, seed = 3)
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", margin = 0.4, B = 200)
  cmp <- rpt$comparisons
  expect_false(any(cmp$margin_below_mdd))
  expect_true(any(cmp$label == "equivalent within margin"))
})

test_that("a missing or different rerun arm warns", {
  ex <- synthetic(lift = 0.2, n_tasks = 10)
  expect_warning(hr_experiment_report(ex, "ref", B = 200), class = "hr_no_rerun")
  ex2 <- synthetic(lift = 0.2, n_tasks = 10, rerun_same = FALSE)
  expect_warning(hr_experiment_report(ex2, "ref", rerun = "ref_rerun", B = 200),
                 class = "hr_rerun_differs")
})

test_that("fewer seeds than min_runs give a descriptive report", {
  ex <- synthetic(lift = 0.3, n_tasks = 10, seeds = 1:2)
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200)
  expect_true(all(rpt$comparisons$label == "descriptive only"))
})

test_that("bad arguments are refused", {
  ex <- synthetic(lift = 0.3, n_tasks = 5, seeds = 1:2)
  expect_error(hr_experiment_report(ex, "nope"), class = "gr_bad_setting")
  expect_error(hr_experiment_report(ex, "ref", rerun = "ref"), class = "gr_bad_setting")
  expect_error(hr_experiment_report(ex, "ref", rerun = "ref_rerun", margin = 2),
               class = "gr_bad_setting")
})

test_that("balance reaches the table behind the report", {
  ex <- synthetic(lift = 0.3, n_tasks = 6, seeds = 1:5)
  # As after a budget stop inside seed 5: only t1 and t2 have it.
  cut <- ex[!(ex$seed == 5 & !ex$task %in% c("t1", "t2")), ]
  by_seeds <- hr_experiment_report(cut, "ref", rerun = "ref_rerun", B = 100)
  expect_identical(by_seeds$report$n_items, 6L)
  expect_identical(as.integer(by_seeds$report$runs), 4L)
  expect_match(by_seeds$notes, "seed\\(s\\) that not every task has", all = FALSE)
  expect_identical(sum(by_seeds$metrics$runs), 72L)
  by_tasks <- hr_experiment_report(cut, "ref", rerun = "ref_rerun", B = 100, balance = "tasks")
  expect_identical(by_tasks$report$n_items, 2L)
  expect_identical(as.integer(by_tasks$report$runs), 5L)
  expect_match(by_tasks$notes, "task\\(s\\) that lack some seed", all = FALSE)
  expect_identical(sum(by_tasks$metrics$runs), 30L)
  # The default is "seeds".
  expect_identical(hr_experiment_report(cut, "ref", rerun = "ref_rerun", B = 100,
                                        balance = "seeds")$comparisons, by_seeds$comparisons)
  expect_error(hr_experiment_report(cut, "ref", rerun = "ref_rerun", balance = "most"),
               class = "gr_bad_setting")
})
