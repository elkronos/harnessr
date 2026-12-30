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
  expect_warning(ex <- hr_experiment(list(base = list(k = 0)), list(t1 = list(a = 1), t2 = list(a = 2)),
                                     runner, dir, seeds = 1L, workers = 2L),
                 class = "hr_experiment_unknown_spend")
  expect_identical(ex$task, c("t1", "t2"))
  expect_identical(ex$status, c("error", "passed"))
  expect_identical(ex$correct, c(FALSE, TRUE))
  # Nobody knows what the run of the dead worker spent.
  expect_equal(ex$spent_usd, c(NA, 0.5))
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

test_that("an explicit unknown cost survives a runner error and repeated resumes", {
  for (bound in list(NULL, 0.65)) {
    dir <- withr::local_tempdir()
    calls <- 0L
    runner <- function(arm, task, seed, run_dir) {
      calls <<- calls + 1L
      writeLines("NA", file.path(run_dir, "spent_usd.txt"))
      stop("Could not finish.")
    }
    for (i in 1:3) {
      res <- fix3_quiet(hr_experiment(list(base = list()), list(t = list(id = "t")),
                                      runner, dir, seeds = 1:2, max_usd = 0.9, run_usd = bound))
      expect_true("hr_experiment_unknown_spend" %in% res$seen)
      expect_identical(calls, 1L)
      expect_identical(res$value$status, "error")
      expect_true(is.na(res$value$spent_usd))
      expect_identical(attr(res$value, "spend_unknown"), 1L)
      expect_identical(attr(res$value, "stopped"), "budget")
      if (!is.null(bound)) expect_equal(attr(res$value, "spent_usd"), bound)
    }
  }
})

test_that("missing spend and an unreadable amount have different meanings", {
  d <- withr::local_tempdir()
  f <- file.path(d, "spent_usd.txt")
  expect_identical(harnessr:::exp_spent_so_far(d), 0)
  expect_true(is.na(harnessr:::exp_left_spend(d)))
  for (x in list("NA", "-1", "unknown", "Inf", character(0))) {
    writeLines(x, f)
    expect_true(is.na(harnessr:::exp_spent_so_far(d)))
    expect_true(is.na(harnessr:::exp_left_spend(d)))
  }
  for (x in c(0, 0.75)) {
    writeLines(as.character(x), f)
    expect_equal(harnessr:::exp_spent_so_far(d), x)
    expect_equal(harnessr:::exp_left_spend(d), x)
  }
})

test_that("a task may pin a file without changing its own identity", {
  d <- withr::local_tempdir()
  file <- file.path(d, "input.txt")
  writeLines("first", file)
  item <- list(input = file, hash = "user-hash")
  tagged <- structure(item, hr_input_md5 = c(input = unname(tools::md5sum(file))))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  run <- function(x, i) hr_experiment(list(a = list()), list(t = x), runner, d, seeds = i)
  expect_true(run(tagged, 1L)$correct)
  expect_identical(harnessr:::exp_task_hash(tagged), "user-hash")
  writeLines("other", file)
  expect_error(run(tagged, 1:2), class = "hr_experiment_changed")
  expect_equal(nrow(run(item, 1:2)), 2L)
  for (bad in list("unnamed", c(other = "missing"), c(input = "x", extra = "y"))) {
    expect_error(run(structure(item, hr_input_md5 = bad), 1:2), class = "gr_bad_setting")
  }
})

test_that("an automatic task hash follows a rebuilt input checksum", {
  d <- withr::local_tempdir()
  file <- file.path(d, "source.txt")
  run <- function(seeds, ...) {
    task <- structure(list(path = file), hr_input_md5 = c(path = unname(tools::md5sum(file))))
    hr_experiment(list(a = list()), list(t = task),
                  function(...) list(correct = TRUE), dir = d, seeds = seeds, ...)
  }
  writeLines("first", file)
  expect_true(run(1L)$correct)
  writeLines("other", file)
  expect_error(run(1:2), class = "hr_experiment_changed")
  expect_warning(run(1:2, tasks_changed = "warning"), class = "hr_experiment_task_changed")
  expect_equal(nrow(run(1:3, tasks_changed = "ignore")), 3L)
})

test_that("only a complete spend amount can authorize more runs", {
  d <- withr::local_tempdir()
  f <- file.path(d, "spent_usd.txt")
  for (bytes in list(c(charToRaw("0"), raw(1L), charToRaw(".75\n")), charToRaw("0\n0.75\n"))) {
    writeBin(bytes, f)
    expect_true(is.na(harnessr:::exp_spent_so_far(d)))
    expect_true(is.na(harnessr:::exp_left_spend(d)))
  }
  writeBin(charToRaw("0.75"), f)
  expect_equal(harnessr:::exp_spent_so_far(d), 0.75)
  final <- file.path(d, "record.rds")
  saveRDS(list(spent_usd = NA_real_), final)
  expect_true(is.na(harnessr:::exp_left_spend(d)))
  saveRDS(list(spent_usd = 0.9), final)
  expect_equal(harnessr:::exp_left_spend(d), 0.9)
})

test_that("a missing score cannot turn an explicitly unknown cost into zero", {
  runner <- function(...) list(spent_usd = NA_real_)
  out <- fix3_quiet(hr_experiment(list(a = list()), list(t = list()), runner,
                                  withr::local_tempdir(), seeds = 1:2, max_usd = 1))
  expect_true("hr_experiment_unknown_spend" %in% out$seen)
  expect_identical(out$value$status, "error")
  expect_true(is.na(out$value$spent_usd))
  expect_identical(attr(out$value, "spend_unknown"), 1L)
})

test_that("an input change keeps a completed sibling and stops the next batch", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    if (task$id == "first" && seed == 1L) {
      writeLines("0.4", file.path(run_dir, "spent_usd.txt"))
      stop(structure(list(message = "The source changed.", call = NULL),
                     class = c("hr_experiment_input_changed", "hr_experiment_changed",
                               "error", "condition")))
    }
    list(correct = TRUE, spent_usd = 0.2)
  }
  tasks <- list(first = list(id = "first"), second = list(id = "second"))
  run <- function(seeds, workers = 1L, cap = 1) {
    hr_experiment(list(a = list()), tasks, runner, d, seeds = seeds, max_usd = cap,
                  run_usd = 0.5, workers = workers)
  }
  expect_error(run(1:2, 2L), class = "hr_experiment_changed")
  expect_identical(hr_experiment_read(d)$task, "second")
  expect_warning(resumed <- run(2L), class = "hr_experiment_budget")
  expect_equal(attr(resumed, "spent_usd"), 0.6)
  expect_identical(attr(resumed, "interrupted")$task, "first")
  expect_identical(resumed$task, "second")
  expect_equal(nrow(run(2L, cap = 2)), 3L)
})

test_that("a task's cluster, group and tags may be numbers or factors", {
  tasks <- list(t1 = list(cluster = 1, size = 100000, family = factor("x"), tags = c(2, 1)),
                t2 = list(cluster = 1L, size = 100000L),
                t3 = list(cluster = factor("2", levels = c("9", "2")), tags = factor("a")),
                t4 = list(cluster = NA))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  out <- hr_experiment(list(a = list()), tasks, runner, withr::local_tempdir(), seeds = 1L)
  expect_identical(out$cluster, c("1", "1", "2", "t4"))
  expect_identical(out$size, c("100000", "100000", NA, NA))
  expect_identical(out$family, c("x", NA, NA, NA))
  expect_identical(out$tags, c("1;2", NA, "a", NA))
  expect_identical(hr_experiment_preview(list(a = list()), tasks, seeds = 1L)$clusters, 3L)
})

test_that("a cluster of several values, or a factor tag with a semicolon, is refused", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  d <- withr::local_tempdir()
  for (task in list(list(cluster = c("a", "b")), list(cluster = list("a", 1)),
                    list(tags = factor("a;b")))) {
    expect_error(hr_experiment(list(a = list()), list(t = task), runner, d, seeds = 1L),
                 class = "gr_bad_setting")
    expect_error(hr_experiment_preview(list(a = list()), list(t = task), seeds = 1L),
                 class = "gr_bad_setting")
  }
})

test_that("a folder that recorded a numeric cluster as the task's id is put right when resumed", {
  d <- withr::local_tempdir()
  tasks <- list(t1 = list(cluster = 7), t2 = list(cluster = 7), t3 = list(cluster = "t3"))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  run <- function(seeds) hr_experiment(list(a = list()), tasks, runner, d, seeds = seeds)
  run(1L)
  # As an earlier version left it: the task's id in each line.
  f <- file.path(d, "results.jsonl")
  lines <- readLines(f)
  lines <- sub("\"cluster\":\"7\"", "\"cluster\":\"t1\"", lines, fixed = TRUE)
  lines[2L] <- sub("\"cluster\":\"t1\"", "\"cluster\":\"t2\"", lines[2L], fixed = TRUE)
  writeLines(lines, f)
  expect_identical(hr_experiment_read(d)$cluster, c("t1", "t2", "t3"))
  expect_identical(run(1:2)$cluster, rep(c("7", "7", "t3"), 2L))
})

test_that("a runner's time difference or classed value is recorded, and the study goes on", {
  d <- withr::local_tempdir()
  runs <- 0L
  runner <- function(arm, task, seed, run_dir) {
    runs <<- runs + 1L
    list(correct = TRUE, spent_usd = 0.5, model_time = as.difftime(2, units = "mins"),
         tab = table("a"), own = structure(3, class = "my_number"), cell = matrix(4),
         day = as.Date("2024-01-02"), level = factor("hi"),
         mine = structure(as.Date("2024-01-03"), class = c("my_day", "Date")))
  }
  run <- function() hr_experiment(list(a = list()), list(t = list()), runner, d, seeds = 1:2)
  out <- run()
  expect_identical(out$status, c("passed", "passed"))
  expect_identical(out$model_time, c(120, 120))
  expect_identical(out$tab, c(1, 1))
  expect_identical(out$own, c(3, 3))
  expect_identical(out$cell, c(4, 4))
  expect_identical(out$day[1L], "2024-01-02")
  expect_identical(out$level[1L], "hi")
  expect_identical(out$mine[1L], "2024-01-03")
  expect_identical(attr(run(), "spent_usd"), 1)
  expect_identical(runs, 2L)
})

test_that("a record that cannot be written keeps its line and its cost", {
  d <- withr::local_tempdir()
  f <- file.path(d, "results.jsonl")
  rec <- list(arm = "a", arm_hash = "h", task = "t", cluster = "t", seed = 1L, correct = TRUE,
              status = "passed", spent_usd = 0.5, odd = as.difftime(1, units = "secs"))
  harnessr:::exp_append(f, rec)
  out <- hr_experiment_read(d)
  expect_identical(out$status, "error")
  expect_identical(out$spent_usd, 0.5)
  expect_match(out$error, "could not be written")
})

test_that("an arm or a task that gives a field twice is refused", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  base <- list(effort = "low")
  twice <- list(lo = base, hi = c(base, list(effort = "high")))
  one <- list(t = list(prompt = "a"))
  d <- withr::local_tempdir()
  expect_error(hr_experiment(twice, one, runner, d, seeds = 1L), "'effort'.*arm 'hi'",
               class = "gr_bad_setting")
  expect_error(hr_experiment_preview(twice, one, seeds = 1L), class = "gr_bad_setting")
  expect_error(hr_experiment(list(a = base), list(t = list(prompt = "a", prompt = "b")), runner, d,
                             seeds = 1L), "'prompt'.*task 't'", class = "gr_bad_setting")
  # Lists inside an arm, such as example turns, may repeat a name.
  shots <- list(a = list(fewshot = list(user = "q", assistant = "a", user = "q2", assistant = "a2")))
  expect_equal(nrow(hr_experiment(shots, one, runner, d, seeds = 1L)), 1L)
})

test_that("a folder that started with a repeated field goes on, with a warning", {
  d <- withr::local_tempdir()
  arms <- list(a = list(k = 1, k = 2))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  testthat::with_mocked_bindings(
    hr_experiment(arms, list(t = list()), runner, d, seeds = 1L),
    exp_check_repeats = function(...) NULL, .package = "harnessr")
  expect_warning(out <- hr_experiment(arms, list(t = list()), runner, d, seeds = 1:2),
                 "first value", class = "hr_experiment_repeats")
  expect_equal(nrow(out), 2L)
})

test_that("a runner's field given twice counts once when equal and is an error when not", {
  run <- function(res, ...) {
    fix3_quiet(hr_experiment(list(a = list()), list(t = list()),
                             function(arm, task, seed, run_dir) res, withr::local_tempdir(),
                             seeds = 1:3, ...))$value
  }
  same <- run(list(correct = TRUE, model = "m", spent_usd = 1, model = "m", spent_usd = 1L))
  expect_identical(same$status, rep("passed", 3L))
  expect_identical(same$spent_usd, c(1, 1, 1))
  dear <- run(list(correct = TRUE, spent_usd = 0.01, spent_usd = 5), max_usd = 1)
  expect_identical(dear$status, "error")
  expect_identical(dear$spent_usd, 5)
  expect_match(dear$error, "`spent_usd` more than once")
  expect_true(all(is.na(run(list(correct = TRUE, spent_usd = 0.01, spent_usd = NA))$spent_usd)))
  expect_identical(run(list(correct = TRUE, correct = FALSE))$status, rep("error", 3L))
  # A list is not recorded, so a repeat of one says nothing about the run.
  expect_identical(run(list(correct = TRUE, log = list(1), log = list(2)))$status, rep("passed", 3L))
})

test_that("an arm or task name too long for a folder is refused before any run", {
  runs <- 0L
  runner <- function(arm, task, seed, run_dir) {
    runs <<- runs + 1L
    list(correct = TRUE)
  }
  long <- strrep("a", 256)
  arms <- stats::setNames(list(list(k = 1), list(k = 2)), c("short", long))
  tasks <- stats::setNames(list(list(), list()), c("t", long))
  d <- withr::local_tempdir()
  expect_error(hr_experiment(arms, list(t = list()), runner, d, seeds = 1L), "arm names.*256",
               class = "gr_bad_setting")
  expect_error(hr_experiment(arms[1], tasks, runner, d, seeds = 1L), "task ids.*256",
               class = "gr_bad_setting")
  expect_identical(runs, 0L)
})

test_that("a cluster that is left out again after it was recorded leaves one cluster per task", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  run <- function(task, seeds) {
    hr_experiment(list(a = list()), list(t1 = task, t2 = list(cluster = "x")), runner, d,
                  seeds = seeds)$cluster
  }
  # The task says for itself that it is the same work.
  expect_identical(run(list(hash = "h", cluster = 7), 1L), c("7", "x"))
  expect_identical(run(list(hash = "h"), 1:2), rep(c("t1", "x"), 2L))
  expect_identical(run(list(hash = "h", cluster = 7), 1:3), rep(c("7", "x"), 3L))
  # A call without the task leaves its cluster as it is recorded.
  hr_experiment(list(a = list()), list(t2 = list(cluster = "x")), runner, d, seeds = 4L)
  expect_identical(unique(hr_experiment_read(d)$cluster), c("7", "x"))
})

# Makes the folder what an earlier version left for tasks whose fields are not text.
as_left_out_before <- function(d) {
  f <- file.path(d, "results.jsonl")
  rows <- lapply(readLines(f), jsonlite::parse_json)
  rows <- lapply(rows, function(r) {
    r$cluster <- r$task
    r[setdiff(names(r), c("tags", "family", "size", "split"))]
  })
  writeLines(vapply(rows, function(r) as.character(jsonlite::toJSON(r, auto_unbox = TRUE, digits = NA)), ""), f)
  f <- file.path(d, "experiment.json")
  mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  writeLines(jsonlite::toJSON(mf[setdiff(names(mf), "task_fields")], auto_unbox = TRUE, digits = NA), f)
}

test_that("a study that goes on has one tag, size, family and split for all runs of a task", {
  d <- withr::local_tempdir()
  tasks <- lapply(stats::setNames(1:8, paste0("t", 1:8)), function(i) {
    list(n = i, cluster = (i + 3) %/% 4, size = 10, tags = c(3, 2), family = factor("f"), split = 1L)
  })
  runner <- function(arm, task, seed, run_dir) list(correct = arm$good || (task$n + seed) %% 3 == 0)
  run <- function(seeds) {
    hr_experiment(list(a = list(good = FALSE), b = list(good = TRUE)), tasks, runner, d, seeds = seeds)
  }
  run(1:2)
  as_left_out_before(d)
  old <- hr_experiment_read(d)
  expect_identical(unique(old$cluster), names(tasks))
  expect_false(any(c("size", "tags") %in% names(old)))
  out <- run(1:4)
  expect_equal(nrow(out), 64L)
  expect_identical(unique(out$cluster), c("1", "2"))
  expect_identical(unique(out$size), "10")
  expect_identical(unique(out$tags), "2;3")
  expect_identical(unique(out$family), "f")
  expect_identical(unique(out$split), "1")
  expect_identical(hr_experiment_read(d)$tags, out$tags)
  found <- hr_findings(out)
  expect_setequal(found$by_tag$tag, c("2", "3"))
  expect_true(all(found$by_tag$scored == 32L))
  expect_false(any(grepl("Without the tagged tasks", found$findings, fixed = TRUE)))
  by_size <- suppressWarnings(hr_experiment_report(out, "a", by = "size", min_runs = 2L, B = 200))$groups
  expect_identical(unique(as.character(by_size$group)), "10")
  # A call without the tasks leaves what is recorded for them.
  hr_experiment(list(a = list(good = FALSE)), list(new = list(n = 1)), runner, d, seeds = 1L)
  again <- hr_experiment_read(d)
  expect_identical(unique(again$tags[again$task != "new"]), "2;3")
  expect_identical(again$size[again$task == "new"], NA_character_)
})

test_that("a task with its own hash that now gives its fields as text keeps one value of each", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = seed > 1L || arm$good)
  run <- function(task, seeds) {
    hr_experiment(list(a = list(good = FALSE), b = list(good = TRUE)),
                  list(t1 = c(list(hash = "h"), task), t2 = list(cluster = "x")), runner, d, seeds = seeds)
  }
  run(list(cluster = 1, size = 10), 1:2)
  as_left_out_before(d)
  out <- run(list(cluster = "1", size = "10"), 1:3)
  mine <- out$task == "t1"
  expect_identical(unique(out$cluster[mine]), "1")
  expect_identical(unique(out$size[mine]), "10")
  expect_true(all(is.na(out$size[!mine])))
  report <- suppressWarnings(hr_experiment_report(out, "a", min_runs = 2L, B = 200))
  expect_s3_class(report, "hr_experiment_report")
  # A split a run was recorded under stays what it was.
  run(list(cluster = "1", size = "10", split = "dev"), 1:4)
  out <- run(list(cluster = "1", size = "10", split = "test"), 1:5)
  expect_identical(unique(out$split[out$task == "t1" & out$seed < 5L]), "dev")
  expect_identical(unique(out$split[out$task == "t1" & out$seed == 5L]), "test")
})
