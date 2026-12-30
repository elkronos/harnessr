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

# ---- what the report may not claim ----------------------------------------

coin_study <- function(p = 0.5, n = 60, usd = c(a = 0.03, b = 0.01), seeds = 1:6, ...) {
  set.seed(11)
  tasks <- stats::setNames(lapply(seq_len(n), function(i) list(i = i)), paste0("t", seq_len(n)))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = stats::runif(1) < p, spent_usd = usd[[arm$name]], fine = TRUE)
  }
  hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                withr::local_tempdir(.local_envir = parent.frame()), seeds = seeds, ...)
}

test_that("equal spend says so when the correct answers picked the run", {
  ex <- coin_study()
  expect_warning(
    r <- withCallingHandlers(hr_experiment_report(ex, "a", B = 100, compare_at = "usd"),
                             hr_no_rerun = function(w) invokeRestart("muffleWarning")),
    class = "hr_accept_correct")
  expect_true(r$matched$gold_picked)
  expect_true(is.na(r$matched$lower) && is.na(r$matched$upper))
  expect_match(r$notes, "correct answers picked the run for b", all = FALSE)
  expect_false(any(grepl("tests it could see", r$notes)))
  expect_output(print(r), "picked by the correct answers")
  # What a run could see tells these runs apart in nothing: no difference.
  own <- quiet_report(ex, "a", compare_at = "usd", accept = "fine")
  expect_false(own$matched$gold_picked)
  expect_lt(own$matched$lower, 0)
  expect_gt(own$matched$upper, 0)
  expect_match(own$notes, "one with `fine` TRUE", all = FALSE)
  # Asked for by name, the score is what the run itself can see.
  named <- quiet_report(ex, "a", compare_at = "usd", accept = "correct")
  expect_false(is.na(named$matched$lower))
  expect_equal(named$matched$estimate, r$matched$estimate)
  # One run each leaves nothing to pick.
  same <- quiet_report(coin_study(usd = c(a = 0.01, b = 0.01)), "a", compare_at = "usd")
  expect_false(same$matched$gold_picked)
  expect_false(is.na(same$matched$lower))
})

test_that("a coding agent's results pick the run by its visible tests", {
  tasks <- stats::setNames(lapply(1:4, function(i) list(a = c(FALSE, TRUE), b = c(TRUE, TRUE))),
                           paste0("t", 1:4))
  for (kind in c("hidden_only", "never_ran", "bash_only")) {
    r <- quiet_report(scripted_study(tasks, extra = list(
      failure_kind = paste0("tests_failed:", kind))), "a", compare_at = "usd")
    # No visible test failed the first run, so it is the one that counts.
    expect_equal(r$matched$estimate, 1)
    expect_false(r$matched$gold_picked)
  }
  # The runner's own record says it too, when every run passed.
  passed <- scripted_study(stats::setNames(lapply(1:4, function(i) {
    list(a = c(TRUE, TRUE), b = c(TRUE, TRUE))
  }), paste0("t", 1:4)))
  mf <- attr(passed, "manifest")
  mf$runner <- list(kind = "coding agent")
  attr(passed, "manifest") <- mf
  expect_false(quiet_report(passed, "a", compare_at = "usd")$matched$gold_picked)
})

test_that("a registered margin is the one the report reads", {
  tasks <- stats::setNames(lapply(1:200, function(i) list(i = i)), paste0("t", 1:200))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = task$i %% 10 != (if (arm$name == "a") 0 else 1), spent_usd = 0.01)
  }
  ex <- hr_experiment(list(a = list(name = "a"), b = list(name = "b"), c = list(name = "c")),
                      tasks, runner, withr::local_tempdir(), seeds = 1:5,
                      contrasts = hr_contrast("b", "a", margin = 0.01))
  r <- quiet_report(ex, "a")
  cmp <- r$comparisons
  expect_equal(cmp$margin, c(0.01, 0.10))
  expect_identical(cmp$label[1], "not detected")
  expect_identical(cmp$registered, c(TRUE, FALSE))
  expect_equal(cmp$registered_margin, c(0.01, NA))
  expect_match(r$notes, "above the 1-point margin of b,", all = FALSE)
  # Another margin is used as asked, and is not the registered test.
  wide <- quiet_report(ex, "a", margin = 0.49)
  expect_identical(wide$comparisons$label[1], "equivalent within margin")
  expect_false(wide$comparisons$registered[1])
  expect_match(wide$notes, "b was registered at a margin of 1 points and is read here at 49",
               all = FALSE)
  expect_match(wide$notes, "exploratory: c\\.", all = FALSE)
  expect_output(print(wide), "within margin of 49 points")
  same <- quiet_report(ex, "a", margin = 0.01)
  expect_true(same$comparisons$registered[1])
  expect_false(any(grepl("not the registered test", same$notes)))
})

test_that("an amount in dollars gets an interval that does not depend on the unit", {
  tasks <- stats::setNames(lapply(1:20, function(i) list(i = i)), paste0("t", 1:20))
  runner <- function(arm, task, seed, run_dir) {
    usd <- 0.002 + arm$more + 0.0001 * ((task$i * 7 + arm$k) %% 5)
    list(correct = TRUE, spent_usd = usd, cents = 100 * usd, seen = task$i > arm$k,
         flag = as.integer(task$i > arm$k))
  }
  ex <- hr_experiment(list(a = list(more = 0, k = 0), b = list(more = 0.002, k = 19)), tasks,
                      runner, withr::local_tempdir(), seeds = 1:2)
  o <- quiet_report(ex, "a", outcome = c("spent_usd", "cents", "seen", "flag"))$outcomes
  expect_equal(100 * o$lower[1], o$lower[2])
  expect_equal(100 * o$upper[1], o$upper[2])
  expect_gt(o$lower[1], 0)
  # A share keeps its floor, and its interval stays a share.
  expect_equal(o$estimate[3:4], c(-0.95, -0.95))
  expect_equal(o$lower[3:4], c(-1, -1))
  expect_gt(o$upper[3], -0.95 + 0.1)
  # Free runs are no share either.
  free <- quiet_report(scripted_study(list(t1 = list(a = TRUE, b = TRUE),
                                           t2 = list(a = TRUE, b = TRUE)),
                                      usd = c(a = 0, b = 0), seeds = 1), "a",
                       outcome = "spent_usd")$outcomes
  expect_equal(c(free$lower, free$upper), c(0, 0))
})

test_that("the interval at equal spend stays within -1 and 1", {
  tasks <- stats::setNames(lapply(1:4, function(i) list(a = c(TRUE, TRUE), b = c(i == 1, FALSE))),
                           paste0("t", 1:4))
  m <- quiet_report(scripted_study(tasks, usd = c(a = 0.01, b = 0.01)), "a",
                    compare_at = "usd")$matched
  expect_gte(m$lower, -1)
  expect_lte(m$upper, 1)
})

test_that("a task without a value for the outcome is counted in the notes", {
  ex <- scripted_study(stats::setNames(lapply(1:6, function(i) {
    list(a = c(TRUE, TRUE), b = c(TRUE, TRUE))
  }), paste0("t", 1:6)), extra = list(steps = 3))
  expect_false(any(grepl("left out of the comparison", quiet_report(ex, "a", outcome = "steps")$notes)))
  ex$steps[ex$task == "t2" & ex$arm == "b" & ex$seed == 1] <- NA
  r <- quiet_report(ex, "a", outcome = "steps")
  expect_identical(r$outcomes$tasks, 5L)
  expect_match(r$notes, "b: 1 of 6 task\\(s\\) were left out of the comparison of `steps`", all = FALSE)
})

test_that("dropping one capped run costs its task, not everyone's seed", {
  tasks <- stats::setNames(lapply(1:24, function(i) list(i = i)), paste0("t", 1:24))
  runner <- function(arm, task, seed, run_dir) {
    hit <- arm$name == "b" && task$i <= 5 && seed == task$i
    list(correct = arm$name == "a", spent_usd = 0.01, status = if (hit) "budget" else "done")
  }
  ex <- hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                      withr::local_tempdir(), seeds = 1:5)
  # Five capped runs on five seeds: nothing would be left by seeds.
  r <- quiet_report(ex, "a", capped = "drop")
  expect_identical(r$report$n_items, 19L)
  expect_identical(as.integer(r$report$runs), 5L)
  expect_identical(r$comparisons$label, "detected: worse")
  expect_match(r$notes, "other 40 run\\(s\\) of those 5 task\\(s\\)", all = FALSE)
  expect_error(quiet_report(ex, "a", capped = "drop", balance = "seeds"), class = "hr_bad_bench")
  # A budget that stopped inside seed 5 as well still costs only that seed.
  cut <- ex[!(ex$seed == 5 & ex$task %in% paste0("t", 10:24)), ]
  r <- quiet_report(cut, "a", capped = "drop")
  expect_identical(r$report$n_items, 19L)
  expect_identical(as.integer(r$report$runs), 4L)
  # Every task capped on one seed: that seed goes.
  all5 <- ex
  all5$status <- ifelse(all5$seed == 5, "budget", "done")
  r <- quiet_report(all5, "a", capped = "drop")
  expect_identical(c(r$report$n_items, as.integer(r$report$runs)), c(24L, 4L))
})

test_that("the caps note agrees with what was done with capped runs", {
  tasks <- stats::setNames(lapply(1:6, function(i) list(i = i)), paste0("t", 1:6))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 0.01,
         status = if (arm$name == "b" && task$i == 1) "budget" else "passed")
  }
  ex <- hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                      withr::local_tempdir(), seeds = 1)
  wrong <- quiet_report(ex, "a", capped = "wrong")$notes
  expect_match(wrong, "counted as not solved", all = FALSE)
  expect_match(wrong, "Arm b: a cap stopped 1 of 6 run\\(s\\), so part", all = FALSE)
  expect_false(any(grepl("scored on what they had done", wrong)))
  expect_match(quiet_report(ex, "a")$notes, "scored on what they had done", all = FALSE)
  # A caller that does not say what it did gets the sentence it got before.
  caps <- harnessr:::exp_caps(ex)
  expect_match(harnessr:::exp_caps_notes(caps), "scored on what they had done")
  expect_identical(harnessr:::exp_caps_notes(caps, "drop"), "Arm b: a cap stopped 1 of 6 run(s).")
})

test_that("equal spend says where a try went over the budget and which seeds it left", {
  tasks <- stats::setNames(lapply(1:4, function(i) list(i = i)), paste0("t", 1:4))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = FALSE, spent_usd = if (arm$name == "a") 2 else c(1.6, 1.3, 0.1, 1, 1)[seed])
  }
  ex <- hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                      withr::local_tempdir(), seeds = 1:5)
  r <- quiet_report(ex, "a", compare_at = "usd", accept = "correct")
  expect_match(r$notes, "b: runs are admitted by an arm's mean cost .* 4 of 4 task\\(s\\)", all = FALSE)
  expect_match(r$notes, "b: 4 run\\(s\\) on 4 task\\(s\\) were not used", all = FALSE)
  even <- quiet_report(scripted_study(stats::setNames(lapply(1:3, function(i) {
    list(a = c(TRUE, TRUE), b = c(TRUE, TRUE))
  }), paste0("t", 1:3))), "a", compare_at = "usd", accept = "correct")
  expect_false(any(grepl("admitted by|not used", even$notes)))
})

test_that("dropping capped runs leaves out the seed when that keeps more runs", {
  tasks <- stats::setNames(lapply(1:12, function(i) list(i = i)), paste0("t", 1:12))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = arm$name == "a", spent_usd = 0.01,
         status = if (arm$name == "b" && task$i > 1 && seed == 6) "budget" else "done")
  }
  ex <- hr_experiment(list(a = list(name = "a"), b = list(name = "b")), tasks, runner,
                      withr::local_tempdir(), seeds = 1:6)
  # Eleven of twelve tasks hit the cap on one seed: by task one would be left.
  r <- quiet_report(ex, "a", capped = "drop")
  expect_identical(c(r$report$n_items, as.integer(r$report$runs)), c(12L, 5L))
  expect_identical(r$comparisons$label, "detected: worse")
  expect_false(any(grepl("were left out too", r$notes)))
})

test_that("equal spend keeps its interval when the correct answers picked nothing", {
  # Every run of a task gives the same answer, so any of them scores the same.
  same <- stats::setNames(lapply(1:12, function(i) {
    list(a = rep(i %% 2 == 0, 2), b = rep(i %% 3 == 0, 2))
  }), paste0("t", 1:12))
  ex <- scripted_study(same)
  r <- quiet_report(ex, "a", compare_at = "usd")$matched
  expect_equal(c(r$runs, r$reference_runs), c(1, 2))
  expect_false(r$gold_picked)
  expect_equal(r, quiet_report(ex, "a", compare_at = "usd", accept = "correct")$matched)
  expect_false(is.na(r$lower))
  same$t1$a <- c(FALSE, TRUE)
  r <- quiet_report(scripted_study(same), "a", compare_at = "usd")$matched
  expect_true(r$gold_picked && is.na(r$lower))
})

# Two arms that differ on some seeds of some tasks; `more` tasks have no
# score, and `cluster` gives each task's cluster.
uneven_study <- function(n = 12, more = 0, cluster = NULL) {
  tasks <- lapply(seq_len(n + more), function(i) {
    c(list(i = i), if (!is.null(cluster)) list(cluster = cluster[i]))
  })
  runner <- function(arm, task, seed, run_dir) {
    list(correct = if (task$i > n) NA else (task$i + (arm$name == "b") * seed) %% 3 > 0)
  }
  hr_experiment(list(a = list(name = "a"), b = list(name = "b")),
                stats::setNames(tasks, paste0("t", seq_along(tasks))), runner,
                withr::local_tempdir(.local_envir = parent.frame()), seeds = 1:5)
}

test_that("tasks with no score do not make the design look larger", {
  few <- quiet_report(uneven_study(), "a", margin = 0.3)$comparisons
  more <- quiet_report(uneven_study(more = 36), "a", margin = 0.3)
  expect_identical(more$report$n_items, 12L)
  expect_equal(more$comparisons[names(few)], few)
  # The clusters are those of the scored tasks, too.
  cl <- paste0("r", c(rep(1:6, each = 2), 7:42))
  few <- quiet_report(uneven_study(cluster = cl), "a", icc = 0.1)$comparisons
  more <- quiet_report(uneven_study(more = 36, cluster = cl), "a", icc = 0.1)$comparisons
  expect_equal(more, few)
})

test_that("the MDD of a report counts clusters of unequal size", {
  mdd <- function(cluster) {
    r <- quiet_report(uneven_study(cluster = cluster), "a", icc = 0.2)$comparisons
    c(r$mdd, r$diff_var)
  }
  uneven <- mdd(paste0("r", c(rep(1, 6), 2:7)))
  sizes <- c(6, 1, 1, 1, 1, 1, 1)
  cv <- sqrt(mean((sizes - mean(sizes))^2)) / mean(sizes)
  expect_equal(uneven[1], hr_mdd(12, n_clusters = 7, icc = 0.2, p_disc = uneven[2], cv = cv)$mdd)
  even <- mdd(paste0("r", rep(1:6, each = 2)))
  expect_identical(even[1], hr_mdd(12, n_clusters = 6, icc = 0.2, p_disc = even[2])$mdd)
})

test_that("as_json() writes an infinite cost per solved task the same in both tables of a report", {
  tasks <- stats::setNames(lapply(1:6, function(i) list(a = rep(FALSE, 2), b = rep(FALSE, 2))),
                           paste0("t", 1:6))
  r <- quiet_report(scripted_study(tasks), "a")
  expect_identical(c(r$comparisons$usd_per_solved, r$comparisons$reference_usd_per_solved), c(Inf, Inf))
  got <- jsonlite::fromJSON(as_json(r), simplifyVector = FALSE)
  expect_identical(got$comparisons[[1]]$usd_per_solved, "Inf")
  expect_identical(got$comparisons[[1]]$reference_usd_per_solved, "Inf")
  expect_identical(got$report$cost[[1]]$usd_per_correct, "Inf")
  # The same inside a list, and for the table on its own.
  got <- jsonlite::fromJSON(as_json(list(report = r)), simplifyVector = FALSE)$report
  expect_identical(got$comparisons[[1]]$usd_per_solved, "Inf")
  got <- jsonlite::fromJSON(as_json(r$comparisons), simplifyVector = FALSE)
  expect_identical(got[[1]]$usd_per_solved, "Inf")

  # A finite cost stays a number, and an unknown one is null.
  for (i in 1:3) tasks[[i]]$b <- c(TRUE, TRUE)
  r <- quiet_report(scripted_study(tasks), "a")
  got <- jsonlite::fromJSON(as_json(r), simplifyVector = FALSE)$comparisons[[1]]
  expect_equal(got$usd_per_solved, 0.04)
  expect_identical(got$reference_usd_per_solved, "Inf")
  r <- quiet_report(scripted_study(tasks, usd = c(a = NA, b = NA)), "a")
  expect_true(is.na(r$comparisons$usd_per_solved))
  got <- jsonlite::fromJSON(as_json(r), simplifyVector = FALSE)$comparisons[[1]]
  expect_true("usd_per_solved" %in% names(got))
  expect_null(got$usd_per_solved)
})

test_that("at equal spend an arm whose runs are free gets all of its runs", {
  tasks <- stats::setNames(lapply(1:6, function(i) {
    list(a = rep(TRUE, 5), b = c(rep(FALSE, 4), TRUE))
  }), paste0("t", 1:6))
  match_at <- function(usd, ...) {
    ex <- scripted_study(tasks, usd = usd, seeds = 1:5)
    quiet_report(ex, "a", compare_at = "usd", accept = "correct", ...)
  }
  free <- match_at(c(a = 1, b = 0))
  expect_equal(free$matched$runs, 5)
  expect_equal(free$matched$reference_runs, 1)
  expect_equal(free$matched$solved, 1)
  expect_equal(free$matched[c("runs", "solved", "estimate")],
               match_at(c(a = 1, b = 1e-6))$matched[c("runs", "solved", "estimate")])
  expect_false(any(grepl("fewer seeds", free$notes)))
  # Two free arms have no budget to compare at, so it is one run each.
  both <- match_at(c(a = 0, b = 0))$matched
  expect_equal(c(both$runs, both$reference_runs), c(1, 1))
  expect_equal(match_at(c(a = 0, b = 0), at = 1)$matched$runs, 5)
})
