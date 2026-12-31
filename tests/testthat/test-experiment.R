# test-experiment.R: the experiment runner writes each finished run once,
# picks up after an interruption, keeps the arms level under a budget, and
# refuses an arm that changed under its name.
# awkward folder: no accent, since a C locale cannot name one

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

test_that("workers keep offline_only on, whatever worker_setup does", {
  old <- hr_options()
  withr::defer(hr_options(old))
  # The client's address is this machine's discard port: were the request not
  # refused, it would fail there with another class.
  client <- hr_client(model = "m", api_key = "none", base_url = "http://127.0.0.1:9/v1",
                      max_retries = 0)
  runner <- function(arm, task, seed, run_dir) {
    if (isTRUE(task$die)) quit(save = "no", status = 1)
    refused <- tryCatch({
      suppressWarnings(harnessr::hr_call(client, "hello"))
      FALSE
    }, error = function(e) inherits(e, "hr_offline_only"))
    list(correct = TRUE, off = isTRUE(harnessr::hr_options("offline_only")), refused = refused,
         in_setup = getOption("harnessr.test.offline", NA), pid = Sys.getpid())
  }
  run <- function(tasks = exp_tasks(2), ...) {
    hr_experiment(list(a = list()), tasks, runner, withr::local_tempdir(), seeds = 1, ...)
  }
  hr_options(offline_only = TRUE)
  expect_identical(run(workers = 1)$off, c(TRUE, TRUE))
  ex <- run(workers = 2)
  expect_false(Sys.getpid() %in% ex$pid)
  expect_identical(ex$off, c(TRUE, TRUE))
  expect_identical(ex$refused, c(TRUE, TRUE))
  # On while the setup runs, and on again after a setup that turns it off.
  setup <- function() {
    options(harnessr.test.offline = harnessr::hr_options("offline_only"))
    harnessr::hr_options(offline_only = FALSE)
  }
  ex2 <- run(workers = 2, worker_setup = setup)
  expect_identical(ex2$in_setup, c(TRUE, TRUE))
  expect_identical(ex2$off, c(TRUE, TRUE))
  # The workers started after one died have it too.
  tasks <- exp_tasks(4)
  tasks$t1$die <- TRUE
  ex3 <- suppressWarnings(run(tasks, workers = 2, worker_setup = setup))
  late <- ex3[ex3$task %in% c("t3", "t4"), ]
  expect_identical(late$off, c(TRUE, TRUE))
  expect_false(Sys.getpid() %in% late$pid)
})

test_that("workers start with the stricter spending limits, and with the defaults otherwise", {
  old <- hr_options()
  withr::defer(hr_options(old))
  runner <- function(arm, task, seed, run_dir) {
    o <- harnessr::hr_options()
    text <- function(x) if (is.null(x)) "NULL" else paste(x, collapse = ",")
    list(correct = TRUE, off = o$offline_only, usd = text(o$max_cost_usd),
         n_calls = text(o$max_calls), max_tokens = text(o$max_tokens_total),
         max_output = text(o$max_output_tokens), models = text(o$allowed_models),
         unpriced = o$allow_unpriced, margin = o$safety_margin)
  }
  first <- function(...) {
    ex <- hr_experiment(list(a = list()), exp_tasks(2), runner, withr::local_tempdir(),
                        seeds = 1, workers = 2, ...)
    as.list(ex[1, c("off", "usd", "n_calls", "max_tokens", "max_output", "models", "unpriced",
                    "margin")])
  }
  defaults <- harnessr:::gr_defaults
  plain <- list(off = FALSE, usd = "5", n_calls = "400", max_tokens = "NULL",
                max_output = "NULL", models = "NULL", unpriced = TRUE,
                margin = defaults$safety_margin)
  hr_options(defaults)
  expect_equal(first(), plain)
  # A setup that turns offline_only on by itself still does.
  expect_true(first(worker_setup = function() harnessr::hr_options(offline_only = TRUE))$off)
  # A raised or removed limit, and an option that is no limit, stay here.
  hr_options(max_cost_usd = 50, max_calls = NULL, max_tokens_total = Inf, safety_margin = 0.3)
  expect_equal(first(), plain)
  hr_options(defaults)
  hr_options(max_cost_usd = 0.5, max_calls = 0, max_tokens_total = 1000,
             max_output_tokens = 300, allowed_models = c("m1", "m2"), allow_unpriced = FALSE)
  strict <- first(worker_setup = function() harnessr::hr_options(max_calls = 7))
  expect_equal(strict, list(off = FALSE, usd = "0.5", n_calls = "7", max_tokens = "1000",
                            max_output = "300", models = "m1,m2", unpriced = FALSE,
                            margin = defaults$safety_margin))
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

test_that("a study folder records what ran, and refuses a mix", {
  local_registries()
  d <- withr::local_tempdir()
  tasks <- list(t1 = list(a = 1), t2 = list(a = 2))
  arms <- list(ref = hr_config("laptop"), more = hr_config("laptop", repair.rounds = 1L))
  runner <- function(model = "m1") {
    r <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
    cl <- hr_client(model = "gpt-4o", api = "chat", api_key = "sk-hidden",
                    base_url = "https://user:pw@gateway.example/v1?key=hidden")
    attr(r, "details") <- list(kind = "test", model = model, client = cl)
    r
  }
  withr::defer(hr_options(old))
  old <- hr_options(api_headers = c(`x-key` = "header-secret"), max_cost_usd = 7)
  hr_experiment(arms, tasks, runner(), d, seeds = 1L, max_usd = 5)
  path <- file.path(d, "experiment.json")
  text <- paste(readLines(path), collapse = "\n")
  expect_false(grepl("hidden|header-secret|user:pw", text))
  mf <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  expect_identical(mf$runner[c("model", "client_model", "client_host")],
                   list(model = "m1", client_model = "gpt-4o", client_host = "gateway.example"))
  expect_identical(mf$arm_settings$more, list(profile = "laptop", repair.rounds = "1"))
  expect_identical(mf$budget$max_usd, "5")
  expect_identical(mf$options, list(api_headers = "x-key", max_cost_usd = "7"))
  expect_identical(mf$harnessr, as.character(utils::packageVersion("harnessr")))

  # A raised limit or budget goes on; another model does not.
  hr_options(max_cost_usd = 9)
  expect_no_warning(hr_experiment(arms, tasks, runner(), d, seeds = 1:2, max_usd = 8))
  before <- readLines(path)
  expect_error(hr_experiment(arms, tasks, runner("m2"), d, seeds = 1:3),
               "runner model: m1, now m2", class = "hr_experiment_changed")
  expect_identical(readLines(path), before)
  hr_options(safety_margin = 0.2)
  expect_error(hr_experiment(arms, tasks, runner(), d, seeds = 1:3), "option safety_margin",
               class = "hr_experiment_changed")
  expect_warning(ex <- hr_experiment(arms, tasks, runner("m2"), d, seeds = 1:3,
                                     changed = "warning"), class = "hr_experiment_setup_changed")
  expect_identical(nrow(ex), 12L)
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", B = 100))
  expect_true(any(grepl("setup changed 1 time", rpt$notes)))
  # The new setup is the one the next call is held to.
  expect_no_error(hr_experiment(arms, tasks, runner("m2"), d, seeds = 1:4))
})

test_that("a folder an earlier version started still reads and goes on", {
  d <- withr::local_tempdir()
  tasks <- list(t1 = list(a = 1))
  r <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  hr_experiment(list(a = list(x = 1)), tasks, r, d, seeds = 1L)
  path <- file.path(d, "experiment.json")
  mf <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  old <- mf[c("created", "arms", "tasks", "task_hashes", "seeds")]
  jsonlite::write_json(old, path, auto_unbox = TRUE)
  attr(r, "details") <- list(model = "m")
  expect_identical(nrow(hr_experiment(list(a = list(x = 1)), tasks, r, d, seeds = 1:2)), 2L)
  expect_identical(attr(hr_experiment_read(d), "manifest")$runner$model, "m")
})

test_that("the report finds the rerun arm by its hash", {
  d <- withr::local_tempdir()
  tasks <- stats::setNames(lapply(1:6, function(i) list(a = i)), paste0("t", 1:6))
  arms <- list(ref = list(x = 0), again = list(x = 0), new = list(x = 1))
  r <- function(arm, task, seed, run_dir) list(correct = (task$a + seed) %% 2 == 0, spent_usd = 0)
  ex <- hr_experiment(arms, tasks, r, d, seeds = 1:2, reruns = "again")
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", B = 100))
  expect_identical(rpt$comparisons$rerun[rpt$comparisons$arm == "again"], TRUE)
  expect_true(any(grepl("read as the rerun", rpt$notes)))
})

test_that("in a C locale an experiment's record keeps settings whose text has no encoding mark", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  runner <- structure(function(arm, task, seed, run_dir) list(correct = TRUE), details = list(note = bare))
  go <- function(seeds) {
    hr_experiment(list(a = hr_arm("a", function(item, ctx) item)), list(t1 = list(q = bare)), runner, dir,
                  seeds = seeds)
  }
  ex <- withr::with_locale(c(LC_CTYPE = "C"), {
    go(1L)
    go(1:2)
  })
  expect_identical(nrow(ex), 2L)
  made <- jsonlite::read_json(file.path(dir, "experiment.json"))
  expect_identical(charToRaw(made$runner$note), charToRaw(bare))
})

test_that("in a C locale the results of an experiment keep text that has no encoding mark", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  runner <- function(arm, task, seed, run_dir) {
    if (seed == 2L) stop(bare)
    c(list(correct = TRUE, note = bare, error = bare, answer = bare), stats::setNames(list(bare), bare))
  }
  ex <- withr::with_locale(c(LC_CTYPE = "C"), {
    hr_experiment(list(a = hr_arm("a", function(item, ctx) item)), list(t1 = list(q = "x")), runner, dir,
                  seeds = 1:2)
  })
  bytes <- function(x) lapply(x, charToRaw)
  for (f in c("note", "answer")) expect_identical(charToRaw(ex[[f]][1]), charToRaw(bare))
  expect_identical(bytes(ex$error), bytes(c(bare, bare)))
  expect_true(list(charToRaw(bare)) %in% bytes(names(ex)))
  lines <- readLines(file.path(dir, "results.jsonl"), encoding = "UTF-8")
  hits <- lengths(regmatches(lines, gregexpr(enc2utf8("caf\u00e9"), lines, fixed = TRUE)))
  expect_identical(hits, c(5L, 1L))
  expect_false(any(grepl("<c3>", lines, fixed = TRUE)))

  # A byte that is not UTF-8 is still replaced, and so is half of a split
  # emoji, by the character and not by its code.
  f <- file.path(dir, "one.jsonl")
  withr::with_locale(c(LC_CTYPE = "C"), harnessr:::exp_append(f, list(a = bare, b = "x\xff", c = "\xed\xb0\x80")))
  got <- jsonlite::parse_json(readLines(f, encoding = "UTF-8"))
  expect_identical(charToRaw(got$a), charToRaw(bare))
  expect_identical(charToRaw(got$b), charToRaw(enc2utf8("x\ufffd")))
  expect_identical(charToRaw(got$c), charToRaw(enc2utf8("\ufffd")))
})

test_that("every run goes to a worker when there are workers, a batch of one too", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    if (isTRUE(task$die)) {
      writeLines("0", file.path(run_dir, "spent_usd.txt"))
      quit(save = "no", status = 1)
    }
    list(correct = identical(getOption("harnessr.test.ready"), TRUE), spent_usd = 0,
         pid = Sys.getpid())
  }
  setup <- function() options(harnessr.test.ready = TRUE)
  go <- function(tasks, dir = withr::local_tempdir(.local_envir = parent.frame()), ...) {
    hr_experiment(list(a = list()), tasks, runner, dir, seeds = 1, workers = 2,
                  worker_setup = setup, ...)
  }
  # The last of an odd number of runs.
  ex <- go(exp_tasks(3), d)
  expect_identical(ex$correct, c(TRUE, TRUE, TRUE))
  expect_false(Sys.getpid() %in% ex$pid)
  expect_length(list.files(file.path(d, "runs"), pattern = "[.]rds$", recursive = TRUE), 0L)
  expect_length(list.files(file.path(d, ".experiment-pending")), 0L)
  # The one run left on a restart.
  ex <- go(exp_tasks(4), d)
  expect_identical(ex$correct, rep(TRUE, 4))
  expect_false(Sys.getpid() %in% ex$pid)
  # A budget with no `run_usd` holds the runs to one at a time. A worker that
  # dies with a run of its own is replaced.
  tasks <- exp_tasks(3)
  ex <- go(tasks, max_usd = 5)
  expect_identical(ex$correct, c(TRUE, TRUE, TRUE))
  expect_false(Sys.getpid() %in% ex$pid)
  tasks$t1$die <- TRUE
  ex <- suppressWarnings(go(tasks, max_usd = 5, run_usd = 3))
  expect_identical(ex$status, c("error", "passed", "passed"))
})

test_that("a run whose worker died without saying what it spent has an unknown cost", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    if (identical(task$answer, 1L)) quit(save = "no", status = 1)
    if (identical(task$answer, 2L)) stop("caught")
    list(correct = TRUE, spent_usd = 0.01)
  }
  expect_warning(ex <- hr_experiment(list(a = list()), exp_tasks(4), runner, d, seeds = 1,
                                     workers = 2, max_usd = 5, run_usd = 1),
                 class = "hr_experiment_unknown_spend")
  expect_identical(ex$status, c("error", "error", "passed", "passed"))
  # An error that was caught still counts as nothing. Windows does not say of a
  # run that was going when the other's worker died what it spent.
  unknown <- if (.Platform$OS.type == "windows") sum(is.na(ex$spent_usd)) else 1L
  expect_true(is.na(ex$spent_usd[1]))
  expect_identical(ex$spent_usd[2], if (unknown == 2L) NA_real_ else 0)
  expect_equal(attr(ex, "spent_usd"), unknown + 0.02)
  expect_identical(attr(ex, "spend_unknown"), unknown)
})

test_that("workers look for packages where this session does", {
  lib <- withr::local_tempdir("extra lib")
  old <- .libPaths()
  withr::defer(.libPaths(old))
  .libPaths(c(lib, old))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, libs = paste(.libPaths(), collapse = "\n"))
  }
  ex <- hr_experiment(list(a = list()), exp_tasks(2), runner, withr::local_tempdir(), seeds = 1,
                      workers = 2)
  expect_identical(ex$libs, rep(paste(.libPaths(), collapse = "\n"), 2))
})

test_that("a worker gets the helpers of the workspace that a runner calls", {
  put <- function(name, value, env = parent.frame()) {
    if (is.function(value)) environment(value) <- globalenv()
    assign(name, value, envir = globalenv())
    withr::defer(rm(list = name, envir = globalenv()), envir = env)
  }
  put("exp_test_limit", 1L)
  put("exp_test_grade", function(task) task$answer > exp_test_limit)
  put("exp_test_word", "sent")
  put("exp_test_unused", "stays")
  runner <- function(arm, task, seed, run_dir) {
    list(correct = exp_test_grade(task), build = arm$build(), word = exp_test_word,
         unused = exists("exp_test_unused"), own = inherits(hr_mock_client("x"), "gr_client"))
  }
  environment(runner) <- globalenv()
  # The arm's function reaches a helper through one that a factory made.
  put("exp_test_name", function() "built")
  inner <- function() exp_test_name()
  environment(inner) <- globalenv()
  make <- function(f) { force(f); function() f() }
  environment(make) <- globalenv()
  setup <- function() assign("exp_test_word", "from setup", envir = globalenv())
  environment(setup) <- globalenv()
  go <- function(tasks = exp_tasks(2), ...) {
    hr_experiment(list(a = list(build = make(inner))), tasks, runner,
                  withr::local_tempdir(), seeds = 1, ...)
  }
  keep <- c("correct", "status", "build", "word", "own")
  one <- as.list(go()[keep])
  ex <- go(workers = 2)
  expect_identical(as.list(ex[keep]), one)
  expect_identical(ex$correct, c(FALSE, TRUE))
  expect_identical(ex$unused, c(FALSE, FALSE))
  # A setup may still put something else in its place.
  expect_identical(go(workers = 2, worker_setup = setup)$word, rep("from setup", 2))
})

test_that("experiment.json holds no key or header value of the runner's details", {
  d <- withr::local_tempdir()
  withr::local_options(harnessr.api_key = "plain-option-value")
  withr::local_envvar(MY_GATEWAY_TOKEN = "gateway-value-123")
  key <- paste0("sk-", strrep("a1", 15))
  runner <- function(key, bearer = "Bearer abc123def456", tokens = 900) {
    r <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
    attr(r, "details") <- list(api_key = key, apiKey = "short1", client_secret = "short2",
                               headers = c(Authorization = bearer, `x-org` = "org-7"),
                               http_headers = "x-key: short3",
                               auth = c(user = "me", password = "short4"),
                               note = paste("with", key), url = "h?k=gateway-value-123",
                               other = "plain-option-value",
                               max_tokens = tokens, key_metric = "f1", token_budget = "12")
    r
  }
  go <- function(r, seeds) hr_experiment(list(a = list()), exp_tasks(1), r, d, seeds = seeds)
  go(runner(key), 1L)
  path <- file.path(d, "experiment.json")
  text <- paste(readLines(path), collapse = "\n")
  expect_false(grepl("a1a1|abc123|org-7|short[1-4]|gateway-value|plain-option", text))
  mf <- jsonlite::fromJSON(path, simplifyVector = FALSE)$runner
  expect_identical(mf$headers, "Authorization, x-org")
  expect_identical(mf[c("max_tokens", "key_metric", "token_budget")],
                   list(max_tokens = "900", key_metric = "f1", token_budget = "12"))
  expect_match(mf$auth, "^me *, <masked>$")
  expect_error(go(runner(key, tokens = 901), 1:2), "runner max_tokens: 900, now 901",
               class = "hr_experiment_changed")

  # A folder an earlier version wrote holds the values. It goes on, and they go.
  mf <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  mf$runner$api_key <- key
  as_was <- function(...) paste(format(c(...)), collapse = ", ")
  mf$runner$headers <- as_was("Bearer abc123def456", "org-7")
  mf$runner$auth <- as_was("me", "short4")
  mf$runner$note <- paste("with", key)
  old <- as.character(jsonlite::toJSON(mf, auto_unbox = TRUE))
  writeLines(old, path)
  # Other headers are a change, told without the old values.
  err <- tryCatch(go(runner(key, bearer = "Bearer zzz"), 1:2), error = identity)
  expect_s3_class(err, "hr_experiment_changed")
  expect_match(conditionMessage(err), "runner headers")
  expect_false(grepl("a1a1|abc123|org-7|short4", conditionMessage(err)))
  expect_identical(nrow(go(runner(key), 1:2)), 2L)
  expect_false(grepl("a1a1|abc123|org-7|short4", paste(readLines(path), collapse = "\n")))
})

test_that("an arm that holds a function made by another keeps its hash in another session", {
  hash <- harnessr:::exp_arm_hash
  make <- function(prompt) function(x) paste(prompt, x)
  arm <- function(prompt) list(k = 1, inner = list(build = make(prompt)))
  # Each call of make() gives an environment with another address.
  expect_identical(hash(arm("A")), hash(arm("A")))
  expect_false(identical(hash(arm("A")), hash(arm("B"))))
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = nzchar(arm$inner$build("x")))
  go <- function(seeds) {
    hr_experiment(list(a = arm("A"), b = arm("B")), exp_tasks(1), runner, d, seeds = seeds)
  }
  go(1L)
  expect_identical(nrow(go(1:2)), 4L)
  # An arm whose hash was the same in every session keeps it.
  plain <- list(k = 1, f = stats::median)
  expect_identical(hash(plain), hr_hash(plain))
  top <- function(x) x
  environment(top) <- globalenv()
  expect_identical(hash(list(top)), hr_hash(list(top)))
})

test_that("a registered contrast does not change its kind or its cost test", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  go <- function(...) {
    hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(1), runner, d,
                  contrasts = hr_contrast("a", "b", 0.1, ...))
  }
  go(confirmatory = FALSE)
  expect_error(go(confirmatory = TRUE), "confirmatory = FALSE", class = "hr_experiment_changed")
  expect_error(go(confirmatory = FALSE, cost_test = FALSE), "cost_test = TRUE",
               class = "hr_experiment_changed")
  kept <- attr(go(confirmatory = FALSE), "manifest")$contrasts
  expect_length(kept, 1L)
  expect_false(kept[[1]]$confirmatory)
  # An entry that lacks the fields cannot differ in them.
  bare <- list(kept[[1]][c("new", "reference", "margin")])
  again <- hr_contrast("a", "b", 0.1, cost_test = FALSE)
  expect_identical(harnessr:::exp_contrasts_merge(bare, again, c("a", "b"), TRUE), bare)
})

test_that("finished runs are kept when the workers cannot be started again", {
  d <- withr::local_tempdir()
  notes <- withr::local_tempdir()
  # The first run dies once the other's record is on disk; after that no
  # worker can be set up until the flag is gone.
  flag <- file.path(notes, "died")
  record <- file.path(d, "runs", "a", "t2", "seed-1", "record.rds")
  runner <- function(arm, task, seed, run_dir) {
    if (identical(task$answer, 1L)) {
      tries <- 0L
      while (is.null(tryCatch(suppressWarnings(readRDS(record)), error = function(e) NULL)) &&
             tries < 1200L) {
        Sys.sleep(0.05)
        tries <- tries + 1L
      }
      file.create(flag)
      quit(save = "no", status = 1)
    }
    cat("x\n", file = file.path(notes, paste0("ran-", task$answer)), append = TRUE)
    list(correct = TRUE, spent_usd = 0.5)
  }
  setup <- function() if (file.exists(flag)) stop("no setup")
  go <- function(n) {
    suppressWarnings(hr_experiment(list(a = list()), exp_tasks(n), runner, d, seeds = 1, workers = 2,
                                   worker_setup = setup))
  }
  expect_error(go(3), class = "hr_experiment_workers")
  kept <- hr_experiment_read(d)
  expect_identical(kept$task, c("t1", "t2"))
  expect_identical(kept$status, c("error", "passed"))
  unlink(flag)
  ex <- go(3)
  expect_identical(ex$task, c("t1", "t2", "t3"))
  expect_identical(readLines(file.path(notes, "ran-2")), "x")
  expect_identical(nrow(attr(ex, "interrupted")), 0L)
  # With no run left, no new workers are needed.
  unlink(file.path(d, list.files(d, all.files = TRUE, no.. = TRUE)), recursive = TRUE, expand = FALSE)
  unlink(flag)
  expect_identical(go(2)$status, c("error", "passed"))
})

test_that("a worker's record gets its name only once it is whole", {
  log <- withr::local_tempfile()
  # The workers note the name each record is saved under.
  setup <- eval(bquote(function() {
    suppressMessages(trace("saveRDS", where = baseenv(), print = FALSE, tracer = quote(
      cat(paste0(basename(file), "\n"), file = .(normalizePath(log, "/", FALSE)), append = TRUE))))
  }))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  d <- withr::local_tempdir()
  ex <- hr_experiment(list(a = list()), exp_tasks(2), runner, d, seeds = 1, workers = 2,
                      worker_setup = setup)
  expect_identical(ex$correct, c(TRUE, TRUE))
  saved <- trimws(readLines(log))
  expect_gt(length(saved), 0L)
  expect_false("record.rds" %in% saved)
  expect_length(list.files(file.path(d, "runs"), "record", recursive = TRUE, all.files = TRUE), 0L)
})

test_that("hr_experiment_metrics() refuses to group by a column it computes", {
  x <- data.frame(arm = "a", task = c("t1", "t2"), seed = 1:2, correct = TRUE, spent_usd = 1,
                  status = "passed", usd = 3:4, runs = 5:6, status_passed = 7:8, steps = 9:10,
                  rounds = c("few", "many"), stringsAsFactors = FALSE)
  for (by in c("usd", "runs", "status_passed", "rounds")) {
    expect_error(hr_experiment_metrics(x, by = by), by, class = "gr_bad_setting")
    expect_error(hr_experiment_metrics(x[0, ], by = c("arm", "usd")), "usd", class = "gr_bad_setting")
  }
  # The mean of a group is its label here, so the groups are told apart.
  expect_equal(hr_experiment_metrics(x, by = "steps")$steps, 9:10)
  names(x)[names(x) == "usd"] <- "price"
  expect_equal(hr_experiment_metrics(x, by = "price")$price, 3:4)
})

test_that("arms or tasks that differ only in case do not share a run folder", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  d <- withr::local_tempdir()
  go <- function(arms, tasks, dir = d, seeds = 1) {
    hr_experiment(lapply(stats::setNames(nm = arms), function(a) list(k = a)),
                  lapply(stats::setNames(nm = tasks), function(t) list(q = t)), runner, dir, seeds = seeds)
  }
  expect_error(go(c("A", "a"), "t"), "'A' and 'a'", class = "gr_bad_setting")
  expect_error(go("a", c("t", "T")), "'t' and 'T'", class = "gr_bad_setting")
  expect_error(hr_experiment_preview(list(A = list(k = 1), a = list(k = 2)), list(t = list())),
               class = "gr_bad_setting")
  expect_length(list.files(d), 0L)
  # Nor with one the folder already has.
  go("A", "t")
  expect_error(go("a", "t"), "'A' and 'a'", class = "gr_bad_setting")
  expect_error(go("A", "T"), "'t' and 'T'", class = "gr_bad_setting")
  expect_identical(nrow(go("A", "t", seeds = 1:2)), 2L)
  # An experiment that has both on record goes on, with a warning.
  f <- file.path(d, "experiment.json")
  mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  mf$arms$a <- harnessr:::exp_arm_hash(list(k = "a"))
  writeLines(jsonlite::toJSON(mf, auto_unbox = TRUE, digits = NA), f)
  expect_warning(ex <- go(c("A", "a"), "t"), class = "hr_experiment_case")
  expect_setequal(ex$arm, c("A", "a"))
})

test_that("a cost given as text is read alike for a good run and a refused one", {
  cost <- function(correct, usd) {
    runner <- function(arm, task, seed, run_dir) list(correct = correct, spent_usd = usd)
    suppressWarnings(hr_experiment(list(a = list()), exp_tasks(1), runner, withr::local_tempdir(),
                                   seeds = 1))$spent_usd
  }
  expect_equal(cost(TRUE, "0.5"), 0.5)
  expect_equal(cost(c(TRUE, TRUE), "0.5"), 0.5)
  # Two figures are no known cost, whatever `correct` is.
  for (usd in list(c(0.5, 0.7), "much", -1, list(1))) {
    expect_true(is.na(cost(TRUE, usd)))
    expect_true(is.na(cost(c(TRUE, TRUE), usd)))
  }
})

test_that("a runner's value without a name is left out with a warning", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0, note = "x", 7)
  for (workers in 1:2) {
    d <- withr::local_tempdir()
    said <- 0
    ex <- withCallingHandlers(
      hr_experiment(list(a = list()), exp_tasks(2), runner, d, seeds = 1, workers = workers),
      hr_experiment_unnamed = function(w) {
        said <<- said + 1
        invokeRestart("muffleWarning")
      })
    expect_equal(said, 1)
    named <- hr_experiment(list(a = list()), exp_tasks(2), function(arm, task, seed, run_dir) {
      list(correct = TRUE, spent_usd = 0, note = "x")
    }, withr::local_tempdir(), seeds = 1)
    expect_identical(names(ex), names(named))
    expect_identical(names(hr_experiment_read(d)), names(named))
  }
})

test_that("hr_experiment_bench() stops on an arm the results do not have", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  ex <- hr_experiment(list(ref = list(k = 1), new = list(k = 2)), exp_tasks(2), runner,
                      withr::local_tempdir(), seeds = 1)
  expect_error(hr_experiment_bench(ex, arms = c("ref", "nwe")), "'nwe'.*ref, new", class = "gr_bad_setting")
  expect_error(hr_experiment_bench(ex, arms = "nwe"), "'nwe'", class = "gr_bad_setting")
  expect_error(hr_experiment_bench(ex, arms = 1), class = "gr_bad_setting")
  expect_identical(unique(hr_experiment_bench(ex, arms = "new")$arm), "new")
  expect_error(hr_experiment_bench(ex[0, ], arms = "new"), class = "hr_bad_bench")
})

test_that("an experiment's table and its report do not depend on the session's order of text", {
  ids <- c(paste0("t", 1:6), paste0("T", 1:6))
  x <- expand.grid(seed = 1:5, arm = c("a", "z"), task = ids, stringsAsFactors = FALSE)
  k <- match(x$task, ids)
  x$correct <- (k * 7 + x$seed * 3) %% 5 > ifelse(x$arm == "a", 1, 2)
  x$spent_usd <- k / 100
  got <- in_collations(function() {
    b <- hr_experiment_bench(x)
    list(b, hr_report(b, contrasts = c("z", "a"), method = "bootstrap", B = 200, seed = 1)$cost)
  })
  for (g in got) expect_identical(g, got[[1]])
  expect_identical(unique(got[[1]][[1]]$item), sort(ids, method = "radix"))
})

test_that("run_usd may be given for each task, and each run is held at its own", {
  arms <- list(a = list(k = 1))
  tasks <- exp_tasks(3)
  cost <- c(t1 = 0.5, t2 = NA, t3 = 0.5)
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = cost[[task$answer]])
  each <- c(t3 = 1, t1 = 5, t2 = 1)
  d <- withr::local_tempdir()
  go <- function(max_usd = 6, run_usd = each, seeds = 1L, dir = d) {
    suppressWarnings(hr_experiment(arms, tasks, runner, dir, seeds = seeds, max_usd = max_usd, run_usd = run_usd))
  }
  # 5 are held for the first run, and then 1 for each of the others.
  ex <- go()
  expect_identical(ex$task, c("t1", "t2", "t3"))
  # The run of unknown cost counts as the 1 it was held at, on a restart too.
  expect_equal(attr(ex, "spent_usd"), 2)
  expect_equal(attr(go(), "spent_usd"), 2)
  expect_warning(hr_experiment(arms, tasks, runner, d, seeds = 1L, max_usd = 6, run_usd = each),
                 "1 at 1 US dollars", class = "hr_experiment_unknown_spend")
  # And under a figure for all that is given later.
  expect_equal(attr(go(run_usd = 3), "spent_usd"), 2)
  expect_equal(attr(go(max_usd = 20, run_usd = 3, seeds = 1:2), "spent_usd"), 2 + 1 + 3)
  # The most expensive run does not fit, so nothing starts.
  expect_identical(nrow(go(max_usd = 4, dir = withr::local_tempdir())), 0L)
  # An attempt that was cut off says what its own task was held at.
  stops <- function(arm, task, seed, run_dir) {
    if (task$answer == 2) {
      signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    }
    list(correct = TRUE, spent_usd = 0.5)
  }
  cut <- withr::local_tempdir()
  tryCatch(hr_experiment(arms, tasks, stops, cut, seeds = 1L, max_usd = 6, run_usd = each),
           interrupt = function(e) NULL)
  expect_equal(attr(go(dir = cut), "spent_usd"), 3)
  bad <- function(run_usd) {
    expect_error(go(run_usd = run_usd, dir = withr::local_tempdir()), "run_usd", class = "gr_bad_setting")
  }
  bad(c(t1 = 5, t2 = 1))
  bad(c(5, 1, 1))
  bad(c(t1 = 5, t2 = NA, t3 = 1))
  bad(c(t1 = 5, t2 = 1, t2 = 1, t3 = 1))
  # The preview adds up the same figures.
  p <- hr_experiment_preview(arms, tasks, seeds = 1:2, run_usd = each)
  expect_equal(p$arms$worst_usd, 14)
  expect_equal(p$arms$run_cap_usd, 5)
  pilot <- suppressWarnings(hr_experiment_pilot(arms, tasks, runner, withr::local_tempdir(), max_usd = 50,
                                                n_tasks = 3L, seeds = 1L, run_usd = each))
  expect_equal(pilot$arms$usd_per_run_max, 1)
})

test_that("a restart whose client has another extra_body is refused, and its value is not on file", {
  dir <- withr::local_tempdir()
  go <- function(extra, tasks) {
    client <- hr_client("gpt-4o", api_key = "k", base_url = "https://gateway.example/v1", extra_body = extra)
    runner <- structure(function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0),
                        details = list(client = client))
    hr_experiment(list(a = hr_arm("a", function(x, ctx) x)), tasks, seeds = 1, runner = runner, dir = dir,
                  max_usd = 1, run_usd = 0.1)
  }
  tasks <- list(t1 = list(id = "t1"), t2 = list(id = "t2"))
  go(list(note = "private words"), tasks[1])
  expect_identical(nrow(as.data.frame(go(list(note = "private words"), tasks))), 2L)
  expect_error(go(list(note = "other words"), tasks), class = "hr_experiment_changed")
  expect_error(go(list(), tasks), class = "hr_experiment_changed")
  expect_no_match(readLines(file.path(dir, "experiment.json")), "private words", fixed = TRUE)
})

test_that("what a runner returns in 64-bit integers is recorded, counted and summed up as its value", {
  dir <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    list(correct = as_int64(task$n %% 2), spent_usd = as_int64(2), tokens_in = as_int64(300), steps = as_int64(4))
  }
  tasks <- list(t1 = list(n = as_int64(1)), t2 = list(n = as_int64(2)), t3 = list(n = as_int64(3)))
  expect_warning(ex <- hr_experiment(list(a = list()), tasks, runner, dir, seeds = as_int64(1), max_usd = 4),
                 class = "hr_experiment_budget")
  expect_identical(nrow(ex), 2L)
  expect_equal(ex$spent_usd, c(2, 2))
  expect_equal(ex$tokens_in, c(300, 300))
  expect_equal(ex$correct, c(TRUE, FALSE))
  frame <- function(k) {
    data.frame(arm = "a", task = c("x", "x", "y", "y"), seed = k(c(1, 2, 1, 2)), correct = k(c(1, 0, 1, 1)),
               status = "ok", spent_usd = k(c(1, 2, 3, 2)), stringsAsFactors = FALSE)
  }
  expect_equal(hr_experiment_metrics(frame(as_int64)), hr_experiment_metrics(frame(as.numeric)))
})

test_that("a folder an earlier version began with 64-bit integers in its tasks and arms goes on", {
  dir <- withr::local_tempdir()
  tasks <- list(t1 = list(n = as_int64(1)))
  run <- function(item, ctx) "a"
  arm <- hr_arm("m", run, params = list(k = as_int64(5)))
  went <- 0L
  go <- function(arm, tasks, seeds) {
    hr_experiment(list(m = arm), tasks, function(arm, task, seed, run_dir) {
      went <<- went + 1L
      list(correct = TRUE)
    }, dir, seeds = seeds)
  }
  go(arm, tasks, 1)
  # What that version wrote: the hashes of the integers as they came.
  parts <- list(name = "m", run = run, params = list(k = as_int64(5)), derived_from = NULL, version = "0.0.1")
  old_arm <- hr_hash(harnessr:::arm_parts(parts, values = TRUE))
  f <- file.path(dir, "experiment.json")
  mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  results <- file.path(dir, "results.jsonl")
  writeLines(gsub(mf$arms$m, old_arm, readLines(results), fixed = TRUE), results)
  text <- gsub(mf$arms$m, old_arm, readLines(f), fixed = TRUE)
  writeLines(gsub(mf$task_hashes$t1, harnessr:::exp_task_hash(tasks$t1), text, fixed = TRUE), f)
  expect_identical(nrow(go(arm, tasks, 1:2)), 2L)
  expect_identical(went, 2L)
  # Another value is still another arm, or another task.
  expect_error(go(hr_arm("m", run, params = list(k = as_int64(6))), tasks, 1), class = "hr_experiment_changed")
  expect_error(go(arm, list(t1 = list(n = as_int64(2))), 1), class = "hr_experiment_changed")
  # A chain with such a number in a step.
  step <- function(k) hr_step("s", function(input, ctx) ctx$step_params$k, params = list(k = k))
  chain <- hr_chain(step(as_int64(5)), name = "c")
  expect_true(hashed_earlier(hr_chain(step(as_int64(5)), name = "c"))$hash %in% attr(chain, "hr_hash_was"))
  expect_null(attr(hr_chain(step(7), name = "c"), "hr_hash_was"))
  expect_identical(chain$hash == hr_chain(step(as_int64(6)), name = "c")$hash, FALSE)
})

test_that("arms with 64-bit integers are the same arms in a folder of an earlier version and in a new one", {
  step <- function(k) hr_step("s", function(input, ctx) "a", params = list(k = k))
  makes <- list(arm = function(k) hr_arm("m", function(item, ctx) "a", params = list(k = k)),
                chain = function(k) hr_chain(step(k), name = "m"), flow = function(k) hr_flow(step(k), name = "m"),
                renamed = function(k) hr_flow(draft = step(k), name = "m"),
                list = function(k) list(k = k, more = list(k = k)))
  went <- 0L
  go <- function(arms, dir, ...) {
    hr_experiment(arms, list(t1 = list(n = 1)), function(arm, task, seed, run_dir) {
      went <<- went + 1L
      list(correct = TRUE)
    }, dir, seeds = 1:2, ...)
  }
  for (what in names(makes)) for (value in c("5", "9007199254740993")) {
    make <- makes[[what]]
    arm <- make(as_int64(value))
    was <- hashed_earlier(make(as_int64(value)))
    dir <- withr::local_tempdir()
    hashed_earlier(go(list(m = was), dir))
    went <- 0L
    # In a new session.
    forget_hashes()
    arm <- make(as_int64(value))
    expect_identical(nrow(go(list(m = arm), dir)), 2L)
    expect_identical(went, 0L, info = what)
    # One arm under two names is a repeat, declared or not.
    expect_error(go(list(m = arm, again = arm), dir), class = "hr_experiment_duplicate_arm", info = what)
    both <- go(list(m = arm, again = arm), dir, reruns = "again")
    expect_length(unique(both$arm_hash), 1L)
    expect_error(go(list(m = make(as_int64("6"))), dir), class = "hr_experiment_changed", info = what)
    # And the arm that version saved goes on in a folder begun now.
    new <- withr::local_tempdir()
    go(list(m = arm), new)
    if (what != "list") {
      went <- 0L
      expect_identical(nrow(go(list(m = from_file(was)), new)), 2L)
      expect_identical(went, 0L, info = what)
    }
  }
})

test_that("the refusal of a sweep's arm names gives names the experiment takes", {
  arms <- hr_sweep(function(k, m) hr_arm("n", function(item, ctx) paste(k, m)), list(k = c(2, 4), m = c("a", "A")))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  run <- function(arms, tasks = exp_tasks(1)) hr_experiment(arms, tasks, runner, withr::local_tempdir(), seeds = 1)
  e <- expect_error(run(arms), "names(arms) <- c(\"n-k-2-m-", fixed = TRUE, class = "gr_bad_setting")
  # The line it gives works as it stands.
  eval(parse(text = sub("^.*instead: ", "", conditionMessage(e))))
  expect_identical(sort(unique(run(arms)$arm)), sort(names(arms)))
  expect_error(run(list(a = 1), list("t 1" = 1)), "names(tasks) <- c(\"t-1\")", fixed = TRUE)
  plain <- harnessr:::exp_plain_names(c("a:b", "a-b", "A=b", "\u00e9", "ok", ".."))
  expect_identical(plain[c(2, 5)], c("a-b", "ok"))
  expect_false(anyDuplicated(tolower(plain)) > 0L)
  expect_silent(harnessr:::exp_check_name(plain, "arm names"))
})

test_that("a printed experiment says how many runs ended in an error and why the first did", {
  runner <- function(arm, task, seed, run_dir) {
    if (arm$k == 1) stop("no key\n  was set")
    list(correct = TRUE, spent_usd = 0)
  }
  ex <- hr_experiment(list(a = list(k = 1), b = list(k = 2)), exp_tasks(2), runner, withr::local_tempdir(), seeds = 1)
  out <- utils::capture.output(print(ex))
  at <- grep("ended in an error", out)
  expect_identical(out[at], "    2 of them ended in an error, the first: no key was set")
  expect_match(out[at - 1L], "^  a ")
  # Without the column of messages, the count alone.
  ex$error <- NULL
  expect_output(print(ex), "2 of them ended in an error\n", fixed = TRUE)
})
