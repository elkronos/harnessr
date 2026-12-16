# hr_gate(): runs with no score, unmatched tasks and seeds, and runs that
# ended in an error or a budget stop.

fix2_proposal <- function(margin = 0.1) {
  hr_propose("short", hr_contrast("short", "long", margin = margin, cost_test = FALSE),
             change = list(prompt = "short"), hypothesis = "As good.", search_tasks = "s1",
             max_usd = 50)
}

fix2_runs <- function(n, new, ref, status_new = "passed", status_ref = "passed") {
  tasks <- paste0("h", seq_len(n))
  rbind(data.frame(arm = "long", task = tasks, correct = ref, status = status_ref, spent_usd = 0.01,
                   stringsAsFactors = FALSE),
        data.frame(arm = "short", task = tasks, correct = new, status = status_new, spent_usd = 0.01,
                   stringsAsFactors = FALSE))
}

test_that("a new arm scored on part of the tasks does not pass in silence", {
  p <- fix2_proposal()
  runs <- fix2_runs(100, new = c(rep(TRUE, 40), rep(NA, 60)), ref = TRUE)
  g <- hr_gate(p, runs)
  expect_identical(g$verdict, "fail")
  expect_match(g$reasons, "not scored on the same tasks", all = FALSE)
  expect_match(g$notes, "60 of 200 run\\(s\\) have no score", all = FALSE)
  expect_identical(g$runs_unscored, 60L)
  expect_identical(g$tasks_dropped, 60L)
  expect_identical(g$pairs_dropped, 60L)
  expect_identical(g$tasks, 40L)
  expect_false(g$coverage_checked)
  expect_error(hr_signoff(g, by = "A. Person"), class = "hr_gate_failed")

  # The caller may decide on the tasks both arms were scored on, on purpose.
  d <- hr_gate(p, runs, unscored = "drop")
  expect_identical(d$verdict, "pass")
  expect_identical(d$tasks, 40L)
  expect_identical(d$tasks_dropped, 60L)
  expect_false(d$coverage_checked)
  expect_match(d$notes, "60 task\\(s\\) not scored under both arms were left out, of 100", all = FALSE)
  s <- hr_signoff(d, by = "A. Person")
  expect_false(s$coverage_checked)
  expect_match(capture.output(print(s)), "left out", all = FALSE)

  # The earlier behaviour is still there, and now says what it left out.
  u <- hr_gate(p, runs, unscored = "unmatched")
  expect_identical(u$verdict, "pass")
  expect_identical(u$estimate, d$estimate)
  expect_identical(u$lower, d$lower)
  expect_identical(u$runs_unscored, 60L)
  expect_match(u$notes, "have no score", all = FALSE)
})

test_that("full coverage is recorded, and changes no result", {
  p <- fix2_proposal()
  g <- hr_gate(p, fix2_runs(40, new = TRUE, ref = TRUE))
  expect_identical(g$verdict, "pass")
  expect_true(g$coverage_checked)
  expect_identical(c(g$runs_unscored, g$runs_errored, g$pairs_dropped, g$tasks_dropped, g$tasks_uneven),
                   rep(0L, 5))
  expect_false(any(grepl("no score|error", g$notes)))
  s <- hr_signoff(g, by = "A. Person")
  expect_true(s$coverage_checked)
  expect_false(any(grepl("left out", capture.output(print(s)))))
  old <- hr_gate(p, fix2_runs(40, new = TRUE, ref = TRUE), unscored = "unmatched", errors = "count_wrong")
  expect_identical(old[c("verdict", "estimate", "lower", "upper", "tasks")],
                   g[c("verdict", "estimate", "lower", "upper", "tasks")])
})

test_that("a task one arm has no run of is counted as left out", {
  p <- fix2_proposal()
  runs <- fix2_runs(50, new = TRUE, ref = TRUE)
  runs <- runs[!(runs$arm == "short" & runs$task %in% paste0("h", 41:50)), ]
  g <- hr_gate(p, runs)
  expect_identical(g$verdict, "fail")
  expect_identical(g$runs_unscored, 0L)
  expect_identical(g$tasks_dropped, 10L)
  expect_identical(hr_gate(p, runs, unscored = "drop")$verdict, "pass")
})

test_that("the arms are compared on the same seeds", {
  p <- fix2_proposal()
  tasks <- paste0("h", 1:40)
  grid <- expand.grid(task = tasks, seed = 1:2, arm = c("long", "short"), stringsAsFactors = FALSE)
  grid$correct <- TRUE
  grid$spent_usd <- 0.01
  # The reference arm fails seed 2 everywhere; the new arm has no score there.
  grid$correct[grid$arm == "long" & grid$seed == 2] <- FALSE
  grid$correct[grid$arm == "short" & grid$seed == 2] <- NA
  g <- hr_gate(p, grid)
  expect_identical(g$verdict, "fail")
  expect_equal(g$estimate, 0)
  expect_identical(g$pairs_dropped, 40L)
  expect_identical(g$tasks_dropped, 0L)
  expect_match(g$notes, "40 task and seed pair\\(s\\) not scored under both arms", all = FALSE)
  d <- hr_gate(p, grid, unscored = "drop")
  expect_equal(d$estimate, 0)
  expect_identical(d$verdict, "pass")
  # Unmatched, the new arm's mean is over seed 1 only: the old +0.5.
  u <- hr_gate(p, grid, unscored = "unmatched")
  expect_equal(u$estimate, 0.5)
  expect_identical(u$tasks_uneven, 40L)
  expect_match(u$notes, "not scored on the same runs", all = FALSE)
  expect_false(u$coverage_checked)
})

test_that("runs that ended in an error are not paired zeros", {
  p <- fix2_proposal(margin = 0.2)
  runs <- fix2_runs(40, new = c(rep(FALSE, 3), rep(TRUE, 7), rep(FALSE, 30)),
                    ref = c(rep(TRUE, 10), rep(FALSE, 30)),
                    status_new = c(rep("failed", 3), rep("passed", 7), rep("error", 30)),
                    status_ref = c(rep("passed", 10), rep("error", 30)))
  ran <- hr_gate(p, runs[runs$status != "error", ])
  g <- hr_gate(p, runs)
  expect_identical(g$verdict, "fail")
  expect_match(g$reasons, "60 run\\(s\\) ended in an error or a budget stop", all = FALSE)
  expect_identical(g$runs_errored, 60L)
  expect_identical(g$tasks, 10L)
  expect_identical(g$tasks_dropped, 30L)
  expect_equal(g$estimate, ran$estimate)
  expect_equal(g$lower, ran$lower)
  expect_false(g$coverage_checked)

  d <- hr_gate(p, runs, errors = "drop")
  expect_identical(d$verdict, "fail")
  expect_length(d$reasons, 1L)
  expect_equal(d$estimate, -0.3)
  expect_match(d$notes, "their 30 task\\(s\\) were left out", all = FALSE)

  # Counting them as wrong is the earlier result, with a note.
  w <- hr_gate(p, runs, errors = "count_wrong")
  expect_identical(w$verdict, "pass")
  expect_equal(w$estimate, -0.075)
  expect_identical(w$tasks, 40L)
  expect_match(w$notes, "counted as wrong", all = FALSE)
  expect_false(w$coverage_checked)
  expect_false(hr_signoff(w, by = "A. Person")$coverage_checked)
})

test_that("errors = \"drop\" does not trip the unscored rule, and budget stops count", {
  p <- fix2_proposal()
  runs <- fix2_runs(50, new = c(rep(TRUE, 40), rep(NA, 10)), ref = TRUE,
                    status_new = c(rep("passed", 40), rep("budget", 10)))
  expect_identical(hr_gate(p, runs)$verdict, "fail")
  d <- hr_gate(p, runs, errors = "drop")
  expect_identical(d$verdict, "pass")
  expect_identical(d$runs_errored, 10L)
  expect_identical(d$runs_unscored, 0L)
  expect_identical(d$tasks, 40L)
  # A budget stop with no score counts as wrong only when asked.
  w <- hr_gate(p, runs, errors = "count_wrong")
  expect_identical(w$tasks, 50L)
  expect_equal(w$estimate, -0.2)
  expect_identical(w$verdict, "fail")
})

test_that("end to end, a runner that raises fails the gate", {
  p <- fix2_proposal(margin = 0.2)
  Sys.sleep(1.1)
  tasks <- stats::setNames(lapply(1:40, function(i) list(i = i)), sprintf("h%02d", 1:40))
  runner <- function(arm, task, seed, run_dir) {
    if (task$i > 10) stop("provider unavailable")
    list(correct = if (arm$name == "short") task$i > 3 else TRUE, spent_usd = 0.01)
  }
  dir <- withr::local_tempdir()
  ex <- suppressWarnings(hr_experiment(list(short = list(name = "short"), long = list(name = "long")),
                                       tasks, runner, dir, seeds = 1L))
  g <- hr_gate(p, ex)
  expect_identical(g$verdict, "fail")
  expect_identical(g$runs_errored, 60L)
  expect_equal(g$estimate, -0.3)
  expect_match(g$notes, "30 task and seed pair\\(s\\) were left out, and 30 of 40 task", all = FALSE)
})

test_that("too few tasks left says why, and the new arguments are checked", {
  p <- fix2_proposal()
  runs <- fix2_runs(10, new = c(TRUE, rep(NA, 9)), ref = TRUE)
  expect_error(hr_gate(p, runs), "1 of 10 task\\(s\\) are left", class = "gr_bad_setting")
  full <- fix2_runs(40, new = TRUE, ref = TRUE)
  expect_error(hr_gate(p, full, unscored = "ignore"))
  expect_error(hr_gate(p, full, errors = "ignore"))
  expect_identical(names(formals(hr_gate))[1:4], c("proposal", "experiment", "conf", "min_width"))
})

test_that("an experiment the budget stopped does not pass on the tasks it reached", {
  p <- fix2_proposal()
  Sys.sleep(1.1)
  tasks <- stats::setNames(lapply(1:100, function(i) list(i = i)), sprintf("h%03d", 1:100))
  # The new arm is wrong on the last 60 tasks; the budget stops the run first.
  runner <- function(arm, task, seed, run_dir) {
    list(correct = if (arm$name == "short") task$i <= 40 else TRUE, spent_usd = 0.01)
  }
  dir <- tempfile("fix2-gate-")
  ex <- suppressWarnings(hr_experiment(list(short = list(name = "short"), long = list(name = "long")),
                                       tasks, runner, dir, seeds = 1L, max_usd = 0.8, run_usd = 0.01))
  expect_identical(attr(ex, "stopped"), "budget")
  expect_identical(nrow(attr(ex, "not_started")), 120L)
  for (x in list(ex, dir)) {
    g <- hr_gate(p, x)
    expect_identical(g$verdict, "fail")
    expect_match(g$reasons, "120 run\\(s\\) the experiment was meant to make were not started",
                 all = FALSE)
    expect_match(g$notes, "120 run\\(s\\) the experiment was meant to make were not started",
                 all = FALSE)
    expect_identical(g$runs_not_started, 120L)
    expect_identical(g$tasks, 40L)
    expect_identical(g$tasks_dropped, 60L)
    expect_identical(g$pairs_dropped, 60L)
    expect_false(g$coverage_checked)
    expect_error(hr_signoff(g, by = "A. Person"), class = "hr_gate_failed")
    # The caller may decide on the tasks that ran, on purpose, and it is said.
    for (u in c("drop", "unmatched")) {
      d <- hr_gate(p, x, unscored = u)
      expect_identical(d$verdict, "pass")
      expect_identical(d$runs_not_started, 120L)
      expect_identical(d$tasks_dropped, 60L)
      expect_false(d$coverage_checked)
      expect_match(d$notes, "were not started", all = FALSE)
      expect_false(hr_signoff(d, by = "A. Person")$coverage_checked)
    }
  }
  # A plain table says nothing of what was meant to run: judged on its rows.
  plain <- as.data.frame(ex)
  attr(plain, "manifest") <- NULL
  attr(plain, "not_started") <- NULL
  g <- hr_gate(p, plain)
  expect_identical(g$verdict, "pass")
  expect_identical(g$runs_not_started, 0L)
  expect_true(g$coverage_checked)

  # Finished with a larger budget, nothing is missing, and the worse arm fails
  # on its scores.
  ex2 <- hr_experiment(list(short = list(name = "short"), long = list(name = "long")),
                       tasks, runner, dir, seeds = 1L, max_usd = 5, run_usd = 0.01)
  g2 <- hr_gate(p, ex2)
  expect_identical(g2$runs_not_started, 0L)
  expect_true(g2$coverage_checked)
  expect_identical(g2$tasks, 100L)
  expect_identical(g2$verdict, "fail")
  expect_equal(g2$estimate, -0.6)
})

test_that("a budget stop inside a task or a seed is counted, and search tasks are not expected", {
  p <- fix2_proposal()
  Sys.sleep(1.1)
  tasks <- stats::setNames(lapply(1:40, function(i) list(i = i)), sprintf("h%02d", 1:40))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.01)
  arms <- list(short = list(name = "short"), long = list(name = "long"), other = list(name = "other"))
  dir <- tempfile("fix2-gate-")
  # Seed 1 is whole (120 runs); the budget stops seed 2 after one run of task
  # h01, so 79 runs of the two arms were not started.
  ex <- suppressWarnings(hr_experiment(arms, tasks, runner, dir, seeds = 1:2, max_usd = 1.21,
                                       run_usd = 0.01))
  expect_identical(attr(ex, "stopped"), "budget")
  g <- hr_gate(p, dir)
  expect_identical(g$verdict, "fail")
  expect_identical(g$runs_not_started, 79L)
  expect_identical(g$pairs_dropped, 40L)
  expect_identical(g$tasks_dropped, 0L)
  expect_identical(g$tasks, 40L)
  expect_identical(hr_gate(p, ex)$runs_not_started, 79L)

  # A complete experiment passes with its coverage checked. A search task in
  # the folder under another arm only is not expected of the gate's arms.
  dir2 <- tempfile("fix2-gate-")
  hr_experiment(arms[c("short", "long")], tasks, runner, dir2, seeds = 1L, max_usd = 5, run_usd = 0.01)
  hr_experiment(arms["other"], list(s1 = list(i = 0)), runner, dir2, seeds = 1L, max_usd = 5,
                run_usd = 0.01)
  ok <- hr_gate(p, dir2)
  expect_identical(ok$verdict, "pass")
  expect_identical(ok$runs_not_started, 0L)
  expect_true(ok$coverage_checked)
})
