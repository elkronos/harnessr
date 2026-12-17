# Defects found by a third review of core-bench-experiment.R: the spend of an
# interrupted run, a healthy run lost with a dead worker, a `correct` of the
# wrong type, the printed share of solved runs, and an empty metrics table.

# The value of `expr`, and the classes of the warnings it raised.
fix3_quiet <- function(expr) {
  seen <- character(0)
  value <- withCallingHandlers(expr, warning = function(w) {
    seen <<- c(seen, class(w), conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  list(value = value, seen = seen)
}

fix3_killed <- function() {
  # What Ctrl-C raises: a condition that is not an error, so nothing in
  # hr_experiment() catches it.
  structure(class = c("interrupt", "condition"), list(message = "killed", call = NULL))
}

test_that("a restart counts what an interrupted run had spent", {
  dir <- tempfile("exp-")
  kill <- TRUE
  runner <- function(arm, task, seed, run_dir) {
    writeLines("0.4", file.path(run_dir, "spent_usd.txt"))
    if (kill && task$a == 2) stop(fix3_killed())
    list(correct = TRUE, spent_usd = 0.4)
  }
  tasks <- list(t1 = list(a = 1), t2 = list(a = 2), t3 = list(a = 3))
  go <- function(...) {
    hr_experiment(list(base = list(k = 0)), tasks, runner, dir, seeds = 1L, max_usd = 1,
                  run_usd = 0.4, ...)
  }
  expect_identical(tryCatch(go(), interrupt = function(c) "killed"), "killed")
  expect_true(file.exists(file.path(dir, "runs", "base", "t2", "seed-1", "spent_usd.txt")))
  kill <- FALSE
  # t1 0.4 and the abandoned t2 0.4 are spent, so no further run of 0.4 fits
  # a budget of 1. Before, t2 ran again and 1.2 was spent against it.
  res <- fix3_quiet(go())
  expect_true("hr_experiment_budget" %in% res$seen)
  ex <- res$value
  expect_identical(ex$task, "t1")
  expect_equal(attr(ex, "spent_usd"), 0.8)
  expect_identical(attr(ex, "stopped"), "budget")
  expect_identical(attr(ex, "not_started")$task, c("t2", "t3"))
  expect_false(dir.exists(file.path(dir, "runs", "base", "t2", "seed-1")))
  left <- attr(ex, "interrupted")
  expect_identical(left$task, "t2")
  expect_equal(left$spent_usd, 0.4)
  expect_match(paste(capture.output(print(ex)), collapse = "\n"),
               "1 interrupted attempt(s) counted toward the budget: 0.4 US dollars", fixed = TRUE)
  # A later call still counts it, and counts it once.
  ex2 <- fix3_quiet(go())$value
  expect_equal(attr(ex2, "spent_usd"), 0.8)
  expect_identical(nrow(attr(ex2, "interrupted")), 1L)
  expect_identical(length(readLines(file.path(dir, "interrupted.jsonl"))), 1L)
})

test_that("interrupted = \"ignore\" keeps the earlier count", {
  dir <- tempfile("exp-")
  kill <- TRUE
  runner <- function(arm, task, seed, run_dir) {
    writeLines("0.4", file.path(run_dir, "spent_usd.txt"))
    if (kill) stop(fix3_killed())
    list(correct = TRUE, spent_usd = 0.4)
  }
  go <- function() {
    hr_experiment(list(base = list(k = 0)), list(t1 = list(a = 1)), runner, dir, seeds = 1L,
                  max_usd = 1, run_usd = 0.4, interrupted = "ignore")
  }
  tryCatch(go(), interrupt = function(c) NULL)
  kill <- FALSE
  ex <- go()
  expect_equal(attr(ex, "spent_usd"), 0.4)
  expect_identical(nrow(attr(ex, "interrupted")), 0L)
  expect_false(file.exists(file.path(dir, "interrupted.jsonl")))
})

test_that("an interrupted run that left no figure has an unknown cost", {
  runner_for <- function(env) {
    function(arm, task, seed, run_dir) {
      if (env$kill) stop(fix3_killed())
      list(correct = TRUE, spent_usd = 0.25)
    }
  }
  arms <- list(base = list(k = 0))
  tasks <- list(t1 = list(a = 1), t2 = list(a = 2))
  # With `run_usd` it counts as that much.
  env <- new.env()
  env$kill <- TRUE
  dir <- tempfile("exp-")
  tryCatch(hr_experiment(arms, tasks, runner_for(env), dir, seeds = 1L, max_usd = 2,
                         run_usd = 0.5), interrupt = function(c) NULL)
  env$kill <- FALSE
  res <- fix3_quiet(hr_experiment(arms, tasks, runner_for(env), dir, seeds = 1L, max_usd = 2,
                                  run_usd = 0.5))
  expect_true("hr_experiment_unknown_spend" %in% res$seen)
  expect_true(any(grepl("1 of them were interrupted", res$seen, fixed = TRUE)))
  ex <- res$value
  expect_identical(nrow(ex), 2L)
  expect_equal(attr(ex, "spent_usd"), 1)
  expect_identical(attr(ex, "spend_unknown"), 1L)
  expect_true(is.na(attr(ex, "interrupted")$spent_usd))
  # With a budget and no `run_usd` nothing more starts.
  env$kill <- TRUE
  dir2 <- tempfile("exp-")
  tryCatch(hr_experiment(arms, tasks, runner_for(env), dir2, seeds = 1L, max_usd = 2),
           interrupt = function(c) NULL)
  env$kill <- FALSE
  res2 <- fix3_quiet(hr_experiment(arms, tasks, runner_for(env), dir2, seeds = 1L, max_usd = 2))
  expect_true("hr_experiment_unknown_spend" %in% res2$seen)
  ex2 <- res2$value
  expect_identical(nrow(ex2), 0L)
  expect_identical(attr(ex2, "stopped"), "budget")
})

test_that("an experiment that was never interrupted has no interrupted attempts", {
  dir <- tempfile("exp-")
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.1)
  ex <- expect_silent(hr_experiment(list(a = list(k = 0)), list(t1 = list(a = 1)), runner, dir,
                                    seeds = 1:2))
  expect_identical(nrow(attr(ex, "interrupted")), 0L)
  expect_false(file.exists(file.path(dir, "interrupted.jsonl")))
  expect_no_match(paste(capture.output(print(ex)), collapse = "\n"), "interrupted")
})

test_that("a run that finished keeps its result when another worker of its batch dies", {
  skip_on_cran()
  skip_on_os("windows")
  skip_if_not(nzchar(system.file(package = "harnessr")), "harnessr is not installed")
  dir <- tempfile("exp-")
  runner <- function(arm, task, seed, run_dir) {
    if (task$a == 1) quit(save = "no", status = 9)
    Sys.sleep(1.5)
    list(correct = TRUE, spent_usd = 0.5)
  }
  ex <- hr_experiment(list(base = list(k = 0)), list(t1 = list(a = 1), t2 = list(a = 2)), runner,
                      dir, seeds = 1L, workers = 2L)
  expect_identical(ex$task, c("t1", "t2"))
  expect_identical(ex$status, c("error", "passed"))
  expect_identical(ex$correct, c(FALSE, TRUE))
  expect_equal(ex$spent_usd, c(0, 0.5))
  expect_match(ex$error[1], "The worker failed")
  # The record file is the experiment's own and does not stay in the folder.
  expect_false(file.exists(file.path(dir, "runs", "base", "t2", "seed-1", "record.rds")))
})

test_that("a `correct` that is not one TRUE, FALSE or NA records the run as an error", {
  run <- function(value, ...) {
    force(value)
    hr_experiment(list(a = list(k = 0)), list(t1 = list(a = 1)),
                  function(arm, task, seed, run_dir) list(correct = value, ...),
                  tempfile("exp-"), seeds = 1L)
  }
  for (bad in list("pass", c(TRUE, FALSE), logical(0), 2, list(TRUE))) {
    ex <- run(bad, spent_usd = 0.3)
    expect_identical(ex$status, "error")
    expect_identical(ex$correct, FALSE)
    expect_match(ex$error, "`correct` must be one TRUE, FALSE or NA", fixed = TRUE)
    # The cost the runner gave is kept.
    expect_equal(ex$spent_usd, 0.3)
  }
  expect_match(run("pass")$error, "character of length 1: pass", fixed = TRUE)
  expect_identical(run(TRUE)$status, "passed")
  expect_identical(run(FALSE)$status, "failed")
  expect_identical(run(NA)$status, "submitted")
  expect_true(is.na(run(NA_character_)$correct))
  expect_identical(run(1)$correct, TRUE)
  expect_identical(run(0L)$correct, FALSE)
  expect_identical(run("true")$correct, TRUE)
})

test_that("seeds beyond the integer range are refused", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  expect_error(hr_experiment(list(a = list(k = 0)), list(t1 = list(a = 1)), runner,
                             tempfile("exp-"), seeds = 1e10), class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list(k = 0)), list(t1 = list(a = 1)), runner,
                             tempfile("exp-"), seeds = c(1, Inf)), class = "gr_bad_setting")
})

test_that("print() of an experiment gives the count of scored runs with the share", {
  runner <- function(arm, task, seed, run_dir) {
    if (seed == 1L) list(correct = TRUE, spent_usd = 0.1)
    else list(correct = NA, status = "submitted", spent_usd = 0.1)
  }
  ex <- hr_experiment(list(a = list(k = 0), b = list(k = 1)), list(t1 = list(a = 1)),
                      function(arm, task, seed, run_dir) {
                        if (arm$k == 1) list(correct = NA) else runner(arm, task, seed, run_dir)
                      }, tempfile("exp-"), seeds = 1:4)
  out <- capture.output(print(ex))
  expect_match(out[2], "4 run(s), 1 of 1 scored solved (100%), 0.4 US dollars", fixed = TRUE)
  expect_match(out[3], "4 run(s), none scored, 0 US dollars", fixed = TRUE)
})

test_that("hr_experiment_metrics() returns a data frame for no runs and for no `by`", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = seed > 1, spent_usd = 0.5, steps = 3L)
  }
  ex <- hr_experiment(list(a = list(k = 0), b = list(k = 1)), list(t1 = list(a = 1)), runner,
                      tempfile("exp-"), seeds = 1:2)
  full <- hr_experiment_metrics(ex)
  none <- hr_experiment_metrics(ex[0, ])
  expect_s3_class(none, "data.frame")
  expect_identical(nrow(none), 0L)
  expect_identical(names(none), setdiff(names(full), c("status_failed", "status_passed")))
  expect_identical(nrow(hr_experiment_metrics(hr_experiment_read(tempfile("none-")))), 0L)
  all_runs <- hr_experiment_metrics(ex, by = character(0))
  expect_identical(nrow(all_runs), 1L)
  expect_identical(all_runs$runs, 4L)
  expect_equal(all_runs$solved, 0.5)
  expect_equal(all_runs$usd, 2)
  expect_identical(names(all_runs), setdiff(names(full), "arm"))
  expect_error(hr_experiment_metrics(ex, by = 1), class = "gr_bad_setting")
})

test_that("cost per run in hr_experiment_metrics() is over the runs of known cost", {
  x <- data.frame(arm = "a", task = paste0("t", 1:4), seed = 1L,
                  correct = c(TRUE, TRUE, FALSE, FALSE),
                  status = c("passed", "passed", "error", "error"),
                  spent_usd = c(1, 1, NA, NA), stringsAsFactors = FALSE)
  m <- hr_experiment_metrics(x)
  expect_equal(m$usd_per_run, 1)
  expect_identical(m$usd_unknown, 2L)
})
