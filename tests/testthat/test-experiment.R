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
  # The interrupted run left no figure of what it spent, and the restart says so.
  expect_warning(ex <- hr_experiment(arms, exp_tasks(), runner, d, seeds = 1:2),
                 class = "hr_experiment_unknown_spend")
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

test_that("a budget stop inside a seed still gives a table with every seed on every task", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    list(correct = (seed + task$answer + arm$k) %% 3 != 0, spent_usd = 1)
  }
  arms <- list(a = list(k = 1), b = list(k = 2))
  expect_warning(ex <- hr_experiment(arms, exp_tasks(6), runner, d, seeds = 1:5, max_usd = 53,
                                     run_usd = 1), class = "hr_experiment_budget")
  # The stop falls inside seed 5: t1 and t2 have it, t3 has one arm, t4 to t6 none.
  expect_identical(nrow(ex), 53L)
  b <- hr_experiment_bench(ex)
  expect_identical(sort(unique(b$run)), 1:4)
  expect_identical(sort(unique(b$item)), paste0("t", 1:6))
  expect_identical(nrow(b), 48L)
  expect_true(all(table(b$item, b$run, b$arm) == 1L))
  notes <- attr(b, "notes")
  expect_match(notes, "1 run\\(s\\) on 1 task and seed pair", all = FALSE)
  expect_match(notes, "4 run\\(s\\) on 1 seed\\(s\\) that not every task has", all = FALSE)
  # The table is one hr_report() accepts, and so the experiment report runs.
  rpt <- suppressWarnings(hr_experiment_report(ex, "a", B = 100))
  expect_s3_class(rpt, "hr_experiment_report")
  # The other choice keeps every seed and the tasks that have them all.
  bt <- hr_experiment_bench(ex, balance = "tasks")
  expect_identical(sort(unique(bt$item)), c("t1", "t2"))
  expect_identical(sort(unique(bt$run)), 1:5)
  expect_identical(nrow(bt), 20L)
  expect_match(attr(bt, "notes"), "32 run\\(s\\) on 4 task\\(s\\) that lack some seed",
               all = FALSE)
  expect_error(hr_experiment_bench(ex, balance = "most"), class = "gr_bad_setting")
})

test_that("a table that cannot have every seed on every task is refused, not guessed", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(2), runner, d, seeds = 1:2)
  # t1 is finished on seed 1 only and t2 on seed 2 only.
  part <- ex[(ex$task == "t1" & ex$seed == 1) | (ex$task == "t2" & ex$seed == 2), ]
  # Neither choice leaves a table, and the message does not point at one that does.
  expect_error(hr_experiment_bench(part), "balance = \"tasks\"` leaves nothing either",
               class = "hr_bad_bench")
  expect_error(hr_experiment_bench(part, balance = "tasks"),
               "balance = \"seeds\"` leaves nothing either", class = "hr_bad_bench")
  # A complete experiment is unchanged and has no note.
  b <- hr_experiment_bench(ex)
  expect_identical(nrow(b), 8L)
  expect_length(attr(b, "notes"), 0L)
})

test_that("a refused table names the other choice only when that one leaves a table", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(3), runner, d, seeds = 1:3)
  # No seed is on all three tasks, but t1 has both seeds that are left.
  one_task <- ex[(ex$task == "t1" & ex$seed %in% 1:2) | (ex$task == "t2" & ex$seed == 1) |
                   (ex$task == "t3" & ex$seed == 2), ]
  expect_error(hr_experiment_bench(one_task),
               "balance = \"tasks\"` would keep 1 task\\(s\\) on 2 seed\\(s\\)",
               class = "hr_bad_bench")
  bt <- hr_experiment_bench(one_task, balance = "tasks")
  expect_identical(unique(bt$item), "t1")
  expect_identical(sort(unique(bt$run)), 1:2)
  # No task has all three seeds, but seed 1 is on both tasks.
  one_seed <- ex[(ex$task == "t1" & ex$seed %in% 1:2) | (ex$task == "t2" & ex$seed %in% c(1, 3)), ]
  expect_error(hr_experiment_bench(one_seed, balance = "tasks"),
               "balance = \"seeds\"` would keep 2 task\\(s\\) on 1 seed\\(s\\)",
               class = "hr_bad_bench")
  bs <- hr_experiment_bench(one_seed)
  expect_identical(sort(unique(bs$item)), c("t1", "t2"))
  expect_identical(unique(bs$run), 1L)
})

test_that("a score missing only on a seed that is left out does not cost the task", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    list(correct = (seed + task$answer + arm$k) %% 3 != 0, spent_usd = 1)
  }
  arms <- list(a = list(k = 1), b = list(k = 2))
  expect_warning(ex <- hr_experiment(arms, exp_tasks(6), runner, d, seeds = 1:5, max_usd = 53,
                                     run_usd = 1), class = "hr_experiment_budget")
  # t1 is not scored on seed 5, the seed the budget stopped in.
  ex$correct[ex$task == "t1" & ex$seed == 5] <- NA
  b <- hr_experiment_bench(ex)
  expect_identical(sort(unique(b$item)), paste0("t", 1:6))
  expect_identical(sort(unique(b$run)), 1:4)
  expect_identical(nrow(b), 48L)
  expect_false(anyNA(b$correct))
  expect_false(any(grepl("scored on some seeds", attr(b, "notes"))))
  # A task partly scored on the seeds that stay is still left out, and counted.
  ex2 <- ex
  ex2$correct[ex2$task == "t3" & ex2$seed == 2] <- NA
  b2 <- hr_experiment_bench(ex2)
  expect_identical(sort(unique(b2$item)), paste0("t", c(1:2, 4:6)))
  expect_identical(nrow(b2), 40L)
  expect_match(attr(b2, "notes"), "1 task\\(s\\) scored on some seeds", all = FALSE)
  # With every seed kept, t1 is partly scored on its own seeds and leaves.
  bt <- hr_experiment_bench(ex, balance = "tasks")
  expect_identical(unique(bt$item), "t2")
  expect_identical(nrow(bt), 10L)
  expect_match(attr(bt, "notes"), "1 task\\(s\\) scored on some seeds", all = FALSE)
})

test_that("seeds missing in the middle are balanced in either direction", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = seed %% 2 == 0, spent_usd = 0)
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(6), runner, d, seeds = 1:4)
  gaps <- ex[!(ex$task == "t2" & ex$seed == 2) & !(ex$task == "t5" & ex$seed == 4), ]
  bs <- hr_experiment_bench(gaps)
  expect_identical(sort(unique(bs$run)), c(1L, 3L))
  expect_identical(sort(unique(bs$item)), paste0("t", 1:6))
  expect_true(all(table(bs$item, bs$run, bs$arm) == 1L))
  expect_match(attr(bs, "notes"), "20 run\\(s\\) on 2 seed\\(s\\).*seed 2, 4", all = FALSE)
  bt <- hr_experiment_bench(gaps, balance = "tasks")
  expect_identical(sort(unique(bt$item)), paste0("t", c(1, 3, 4, 6)))
  expect_identical(sort(unique(bt$run)), 1:4)
  expect_true(all(table(bt$item, bt$run, bt$arm) == 1L))
  expect_match(attr(bt, "notes"), "12 run\\(s\\) on 2 task\\(s\\)", all = FALSE)
})

test_that("an experiment whose every task is partly scored is refused", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(2), runner, d, seeds = 1:2)
  ex$correct[ex$seed == 1] <- NA
  for (how in c("seeds", "tasks")) {
    expect_error(hr_experiment_bench(ex, balance = how),
                 "No task was scored on every seed, or on none.*leaves nothing either",
                 class = "hr_bad_bench")
  }
})

test_that("a run with a missing task or seed is refused", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(2), runner, d, seeds = 1:2)
  no_seed <- ex
  no_seed$seed[no_seed$seed == 2] <- NA
  expect_error(hr_experiment_bench(no_seed), "missing `task` or `seed`", class = "gr_bad_setting")
  expect_error(hr_experiment_bench(no_seed, balance = "tasks"), class = "gr_bad_setting")
  no_task <- ex
  no_task$task[no_task$task == "t2"] <- NA
  expect_error(hr_experiment_bench(no_task), "missing `task` or `seed`", class = "gr_bad_setting")
})
