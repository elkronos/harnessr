# test-experiment.R: the experiment runner writes each finished run once,
# picks up after an interruption, keeps the arms level under a budget, and
# refuses an arm that changed under its name.

exp_tasks <- function(n = 3) {
  stats::setNames(lapply(seq_len(n), function(i) list(answer = i)), paste0("t", seq_len(n)))
}

test_that("each run is written once, and a restart skips what is written", {
  d <- withr::local_tempdir()
  calls <- 0L
  runner <- function(arm, task, seed, run_dir) {
    calls <<- calls + 1L
    expect_true(dir.exists(run_dir))
    expect_length(list.files(run_dir), 0L)
    list(correct = seed %% 2 == 1, spent_usd = 0.01, steps = 2L)
  }
  arms <- list(a = list(k = 1), b = list(k = 2))
  ex <- hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:2)
  expect_s3_class(ex, "hr_experiment")
  expect_identical(nrow(ex), 12L)
  expect_identical(calls, 12L)
  ex2 <- hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:2)
  expect_identical(calls, 12L)
  expect_identical(nrow(ex2), 12L)
  # Adding a seed runs only the new runs.
  ex3 <- hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:3)
  expect_identical(calls, 18L)
  expect_identical(nrow(ex3), 18L)
  expect_false(anyDuplicated(paste(ex3$arm, ex3$task, ex3$seed)) > 0)
})

test_that("an interrupted experiment restarts and records every run once", {
  d <- withr::local_tempdir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    if (n == 5L) {
      writeLines("half", file.path(run_dir, "partial.txt"))
      # The person presses Ctrl-C while the fifth run is going.
      signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
      stop("not reached")
    }
    list(correct = TRUE, spent_usd = 0.01)
  }
  arms <- list(a = list(), b = list(x = 1))
  res <- tryCatch(hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:2),
                  interrupt = function(e) "interrupted")
  expect_identical(res, "interrupted")
  expect_identical(nrow(hr_experiment_read(d)), 4L)
  ex <- hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:2)
  expect_identical(nrow(ex), 12L)
  key <- paste(ex$arm, ex$task, ex$seed)
  expect_identical(anyDuplicated(key), 0L)
  # The interrupted run's folder was started over.
  expect_false(any(file.exists(file.path(ex$run_dir, "partial.txt"))))
})

test_that("a budget stops every arm at the same place", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = arm$cost)
  arms <- list(cheap = list(cost = 0.1), dear = list(cost = 0.3), mid = list(cost = 0.2))
  expect_warning(ex <- hr_experiment(arms, exp_tasks(4), runner, d, seeds = 1:2, max_usd = 1.5,
                                     run_usd = 0.3), class = "hr_experiment_budget")
  expect_identical(attr(ex, "stopped"), "budget")
  expect_lte(sum(ex$spent_usd), 1.5 + 1e-9)
  counts <- table(ex$arm)
  expect_lte(max(counts) - min(counts), 1L)
  expect_gt(nrow(attr(ex, "not_started")), 0L)
  # The report table keeps only pairs every arm finished.
  b <- hr_experiment_bench(ex)
  per <- table(b$arm)
  expect_true(all(per == per[[1]]))
  expect_match(attr(b, "notes"), "not every arm", all = FALSE)
  # More budget finishes the rest.
  ex2 <- hr_experiment(arms, exp_tasks(4), runner, d, seeds = 1:2, max_usd = 10, run_usd = 0.3)
  expect_identical(nrow(ex2), 24L)
  expect_identical(attr(ex2, "stopped"), "done")
})

test_that("without run_usd a budgeted experiment starts a run while money is left", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.4)
  expect_warning(ex <- hr_experiment(list(a = list()), exp_tasks(4), runner, d, seeds = 1,
                                     max_usd = 1), class = "hr_experiment_budget")
  expect_identical(nrow(ex), 3L)
})

test_that("an arm that changed under its name is refused", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  hr_experiment(list(a = list(k = 1)), exp_tasks(1), runner, d, seeds = 1)
  expect_error(hr_experiment(list(a = list(k = 2)), exp_tasks(1), runner, d, seeds = 1),
               class = "hr_experiment_changed")
  # A configuration is hashed by its configuration hash.
  d2 <- withr::local_tempdir()
  hr_experiment(list(a = hr_config("automated")), exp_tasks(1), runner, d2, seeds = 1)
  expect_identical(hr_experiment_read(d2)$arm_hash, hr_config_hash(hr_config("automated")))
  expect_error(hr_experiment(list(a = hr_config("automated", repair.rounds = 1)), exp_tasks(1),
                             runner, d2, seeds = 1), class = "hr_experiment_changed")
})

test_that("a failing runner is recorded as an error run", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    if (identical(task$answer, 2L)) stop("boom")
    if (identical(task$answer, 3L)) return("not a list")
    list(correct = TRUE)
  }
  ex <- hr_experiment(list(a = list()), exp_tasks(3), runner, d, seeds = 1)
  expect_identical(ex$status[ex$task == "t2"], "error")
  expect_identical(ex$error[ex$task == "t2"], "boom")
  expect_false(ex$correct[ex$task == "t2"])
  expect_identical(ex$status[ex$task == "t3"], "error")
})

test_that("a line cut off by a crash is left out with a warning", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  hr_experiment(list(a = list()), exp_tasks(2), runner, d, seeds = 1)
  cat('{"arm": "a", "task": "t', file = file.path(d, "results.jsonl"), append = TRUE)
  expect_warning(ex <- hr_experiment_read(d), class = "hr_experiment_partial_line")
  expect_identical(nrow(ex), 2L)
})

test_that("workers run batches that fit the budget, and refuse more than 4", {
  skip_on_cran()
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.1,
                                                    pid = Sys.getpid())
  ex <- hr_experiment(list(a = list(), b = list(z = 1)), exp_tasks(2), runner, d, seeds = 1:2,
                      workers = 2, max_usd = 5, run_usd = 0.1)
  expect_identical(nrow(ex), 8L)
  expect_gt(length(unique(ex$pid)), 1L)
  expect_error(hr_experiment(list(a = list()), exp_tasks(1), runner, d, workers = 5),
               class = "gr_bad_setting")
})

test_that("workers are fresh sessions: worker_setup prepares each, and a dead worker is replaced", {
  skip_on_cran()
  d <- withr::local_tempdir()
  # What only this session set up does not reach a worker; the setup does.
  options(harnessr.test.marker = "here")
  withr::defer(options(harnessr.test.marker = NULL))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 0, marker = getOption("harnessr.test.marker", "none"),
         pid = Sys.getpid())
  }
  ex <- hr_experiment(list(a = list()), exp_tasks(2), runner, d, seeds = 1, workers = 2)
  expect_identical(unique(ex$marker), "none")
  d2 <- withr::local_tempdir()
  ex2 <- hr_experiment(list(a = list()), exp_tasks(2), runner, d2, seeds = 1, workers = 2,
                       worker_setup = function() options(harnessr.test.marker = "set"))
  expect_identical(unique(ex2$marker), "set")
  expect_false(Sys.getpid() %in% ex2$pid)
  # A run that kills its worker is an error; the runs after it still happen.
  d3 <- withr::local_tempdir()
  dying <- function(arm, task, seed, run_dir) {
    if (identical(task$answer, 1L)) quit(save = "no", status = 1)
    list(correct = TRUE, spent_usd = 0)
  }
  ex3 <- suppressWarnings(hr_experiment(list(a = list()), exp_tasks(3), dying, d3, seeds = 1:2,
                                        workers = 2))
  expect_identical(nrow(ex3), 6L)
  expect_true(all(ex3$status[ex3$task == "t1"] == "error"))
  expect_true(any(ex3$correct %in% TRUE))
  expect_match(ex3$error[ex3$task == "t1"][1], "The worker failed", fixed = TRUE)
  expect_error(hr_experiment(list(a = list()), exp_tasks(1), runner, d, worker_setup = "x"),
               class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list()), exp_tasks(2), runner, withr::local_tempdir(),
                             workers = 2, worker_setup = function() stop("no setup")),
               class = "hr_experiment_workers")
})

test_that("bad arguments are refused", {
  r <- function(arm, task, seed, run_dir) list(correct = TRUE)
  d <- withr::local_tempdir()
  expect_error(hr_experiment(list(list()), exp_tasks(1), r, d), class = "gr_bad_setting")
  expect_error(hr_experiment(list(`a b` = list()), exp_tasks(1), r, d), class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list()), list(list()), r, d), class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list()), exp_tasks(1), "r", d), class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list()), exp_tasks(1), r, d, seeds = c(1, 1)),
               class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = list()), exp_tasks(1), r, d, max_usd = -1),
               class = "gr_bad_setting")
})

test_that("metrics sum up the runs per arm", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    ok <- seed > 1
    list(correct = ok, status = if (ok) "passed" else "budget", spent_usd = 0.02,
         steps = 4L, tokens_in = 1000, tokens_out = 100, tokens_cached = 500,
         refusals = if (seed == 3) 1L else 0L, compactions = 1L)
  }
  ex <- hr_experiment(list(a = list()), exp_tasks(2), runner, d, seeds = 1:3)
  m <- hr_experiment_metrics(ex)
  expect_identical(m$runs, 6L)
  expect_equal(m$solved, 4 / 6)
  expect_identical(m$status_passed, 4L)
  expect_identical(m$status_budget, 2L)
  expect_equal(m$cap_hit_rate, 2 / 6)
  expect_equal(m$refusal_rate, 2 / 6)
  expect_equal(m$tokens_cached, 500)
  expect_equal(m$usd, 0.12)
  expect_equal(m$usd_per_solved, 0.12 / 4)
  expect_true(is.na(m$denials))
  expect_identical(nrow(hr_experiment_metrics(ex, by = c("arm", "task"))), 2L)
})

test_that("an arm that repeats another is refused unless named as a rerun", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  d <- withr::local_tempdir()
  same <- list(a = hr_config("automated"), b = hr_config("automated"))
  expect_error(hr_experiment(same, exp_tasks(1), runner, d, seeds = 1),
               class = "hr_experiment_duplicate_arm")
  ex <- hr_experiment(same, exp_tasks(1), runner, d, seeds = 1, reruns = "b")
  expect_setequal(ex$arm, c("a", "b"))
  # A rerun must repeat something, and must name an arm.
  diff <- list(a = list(k = 1), b = list(k = 2))
  expect_error(hr_experiment(diff, exp_tasks(1), runner, withr::local_tempdir(), seeds = 1,
                             reruns = "b"), class = "hr_experiment_duplicate_arm")
  expect_error(hr_experiment(diff, exp_tasks(1), runner, withr::local_tempdir(), seeds = 1,
                             reruns = "zz"), class = "gr_bad_setting")
  # A setting equal to its default is the same configuration.
  dflt <- hr_config("automated")$values[["context.max_tokens"]]
  expect_error(hr_experiment(list(ref = hr_config("automated"),
                                  ctx = hr_config("automated", context.max_tokens = dflt)),
                             exp_tasks(1), runner, withr::local_tempdir(), seeds = 1),
               class = "hr_experiment_duplicate_arm")
})

test_that("a run that fails is charged what it wrote down as spent", {
  runner <- function(arm, task, seed, run_dir) {
    writeLines("0.42", file.path(run_dir, "spent_usd.txt"))
    stop("the run broke")
  }
  ex <- hr_experiment(list(a = list()), exp_tasks(1), runner, withr::local_tempdir(), seeds = 1)
  expect_identical(ex$status, "error")
  expect_equal(as.numeric(ex$spent_usd), 0.42)
})

test_that("a runner's failure_kind is used where it gives one, the status where not", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    i <- task$answer
    list(correct = i == 1L, status = c("passed", "failed", "budget")[i],
         failure_kind = c(NA, "tests_failed:hidden_only", NA)[i], spent_usd = 0)
  }
  ex <- hr_experiment(list(a = list(k = 1)), exp_tasks(), runner, d, seeds = 1)
  b <- hr_experiment_bench(ex)
  expect_identical(b$failure_kind[b$item == "t1"], NA_character_)
  expect_identical(b$failure_kind[b$item == "t2"], "tests_failed:hidden_only")
  expect_identical(b$failure_kind[b$item == "t3"], "budget")
})
