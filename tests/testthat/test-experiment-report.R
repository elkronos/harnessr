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

# A runner whose outcome is written in the task: `task$a` and `task$b` hold
# each arm's result per seed.
scripted_study <- function(tasks, usd = c(a = 0.01, b = 0.02), seeds = 1:2, extra = NULL, ...) {
  runner <- function(arm, task, seed, run_dir) {
    c(list(correct = task[[arm$name]][seed], spent_usd = usd[[arm$name]],
           tokens_in = 1000 * usd[[arm$name]], tokens_out = 0), extra)
  }
  hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                withr::local_tempdir(.local_envir = parent.frame()), seeds = seeds, ...)
}
quiet_report <- function(...) suppressWarnings(hr_experiment_report(..., B = 100))

test_that("at equal spend the cheaper arm gets the runs the dearer one pays for", {
  # `a` costs half as much and solves on its second run where it fails the
  # first; `b` always solves. Run by run b leads; at equal dollars they tie.
  tasks <- stats::setNames(lapply(1:6, function(i) {
    list(a = c(i > 3, TRUE), b = c(TRUE, TRUE))
  }), paste0("t", 1:6))
  ex <- scripted_study(tasks)
  r <- quiet_report(ex, "a", compare_at = "usd")
  expect_equal(r$comparisons$estimate, 0.25)
  expect_equal(r$matched$estimate, 0)
  expect_equal(r$matched$reference_runs, 2)
  expect_equal(r$matched$runs, 1)
  # Accepting stops the spend: three tasks are done after one run.
  expect_equal(r$matched$reference_spent, 0.015)
  expect_equal(quiet_report(ex, "a", compare_at = "tokens")$matched$estimate, 0)
  # A smaller budget pays for one run of each, and the second seed repeats it.
  expect_equal(quiet_report(ex, "a", compare_at = "usd", at = 0.01)$matched$estimate, 0.25)
  expect_output(print(r), "at equal dollars")
  expect_null(quiet_report(ex, "a")$matched)
})

test_that("hidden tests do not choose the run at equal spend", {
  # Every run of `a` looked good to itself and failed only the hidden tests on
  # seed 1, so the second run is never made.
  tasks <- stats::setNames(lapply(1:4, function(i) list(a = c(FALSE, TRUE), b = c(TRUE, TRUE))),
                           paste0("t", 1:4))
  seen <- scripted_study(tasks, extra = list(failure_kind = "tests_failed:hidden_only"))
  blind <- scripted_study(tasks, extra = list(failure_kind = "tests_failed"))
  expect_equal(quiet_report(seen, "a", compare_at = "usd")$matched$estimate, 1)
  expect_equal(quiet_report(blind, "a", compare_at = "usd")$matched$estimate, 0)
})

test_that("a logged number can be the outcome, and results break down by group", {
  tasks <- stats::setNames(lapply(1:6, function(i) {
    list(a = c(TRUE, TRUE), b = c(i > 3, i > 3), family = if (i > 3) "bugfix" else "feature")
  }), paste0("t", 1:6))
  ex <- scripted_study(tasks)
  expect_identical(sort(unique(ex$family)), c("bugfix", "feature"))
  r <- quiet_report(ex, "a", outcome = "spent_usd", by = "family")
  expect_equal(r$outcomes$estimate, 0.01)
  expect_equal(r$groups$estimate, c(0, -1))
  expect_error(quiet_report(ex, "a", outcome = "arm_hash"), class = "gr_bad_setting")
  expect_error(quiet_report(ex, "a", by = "nope"), class = "gr_bad_setting")
})

test_that("the report and the gate treat capped runs by the same rule", {
  tasks <- stats::setNames(lapply(1:12, function(i) list(i = i)), paste0("t", 1:12))
  runner <- function(arm, task, seed, run_dir) {
    hit <- arm$name == "b" && task$i <= 2
    list(correct = TRUE, spent_usd = 0.01, status = if (hit) "budget" else "passed")
  }
  arms <- list(a = list(name = "a"), b = list(name = "b"))
  p <- hr_propose("caps", hr_contrast("b", "a", margin = 0.9, cost_test = FALSE), "a change",
                  "no loss", search_tasks = "elsewhere", max_usd = 5)
  Sys.sleep(1.1)
  ex <- hr_experiment(arms, tasks, runner, withr::local_tempdir(), seeds = 1)
  est <- function(capped) quiet_report(ex, "a", capped = capped)$comparisons$estimate
  gate <- function(capped) hr_gate(p, ex, capped = capped)
  expect_equal(c(est("as_scored"), est("drop"), est("wrong")), c(0, 0, -2 / 12))
  expect_equal(gate("wrong")$estimate, -2 / 12)
  expect_equal(gate("drop")$tasks, 10L)
  expect_identical(gate("as_scored")$tasks, 12L)
  expect_identical(gate("drop")$verdict, "pass")
  # Left alone, the gate is as it was: a capped run fails it.
  g <- hr_gate(p, ex)
  expect_identical(g$verdict, "fail")
  expect_false("capped" %in% names(g))
})

test_that("arms rotate, and registered contrasts are told from the others", {
  tasks <- stats::setNames(lapply(1:3, function(i) list(i = i)), paste0("t", 1:3))
  order <- character(0)
  runner <- function(arm, task, seed, run_dir) {
    order <<- c(order, arm$name)
    list(correct = TRUE)
  }
  arms <- list(a = list(name = "a"), b = list(name = "b"), c = list(name = "c"))
  dir <- withr::local_tempdir()
  hr_experiment(arms, tasks, runner, dir, seeds = 1, arm_order = "rotate",
                contrasts = hr_contrast("b", "a", margin = 0.1))
  first <- order[c(1, 4, 7)]
  expect_setequal(first, c("a", "b", "c"))
  expect_setequal(order[1:3], c("a", "b", "c"))
  # One added once results exist is kept, and said to be late.
  ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:2,
                      contrasts = hr_contrast("c", "a", margin = 0.1))
  cmp <- quiet_report(ex, "a")$comparisons
  expect_identical(cmp$registered, c(TRUE, TRUE))
  expect_identical(cmp$registered_after_runs, c(FALSE, TRUE))
  expect_error(hr_experiment(arms, tasks, runner, dir, seeds = 1,
                             contrasts = hr_contrast("b", "a", margin = 0.3)),
               class = "hr_experiment_changed")
  expect_error(hr_experiment(arms, tasks, runner, withr::local_tempdir(), seeds = 1,
                             contrasts = hr_contrast("zz", "a", margin = 0.3)),
               class = "gr_bad_setting")
})
