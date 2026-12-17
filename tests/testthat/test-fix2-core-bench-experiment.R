# Runs of unknown cost in the experiment's metrics, the outcome column of
# the drift monitor, and fields read by their exact name.

fix2_exp <- function(runner, arms = list(a = list()), tasks = list(t1 = list(), t2 = list()),
                     seeds = 1:2, ...) {
  suppressWarnings(hr_experiment(arms, tasks, runner, tempfile("exp-"), seeds = seeds, ...))
}

test_that("a run of unknown cost is not a free run in hr_experiment_metrics()", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, status = "passed",
         spent_usd = if (seed == 2 && isTRUE(arm$unknown)) NA_real_ else 1)
  }
  ex <- fix2_exp(runner, arms = list(known = list(), a = list(unknown = TRUE)))
  m <- hr_experiment_metrics(ex)
  k <- m[m$arm == "known", ]
  a <- m[m$arm == "a", ]
  expect_identical(k$usd_unknown, 0L)
  expect_equal(c(k$usd, k$usd_per_run, k$usd_per_solved), c(4, 1, 1))
  expect_identical(a$runs, 4L)
  expect_identical(a$usd_unknown, 2L)
  expect_equal(a$usd, 2)
  # Each known run cost 1: the arm does not read cheaper than it was.
  expect_equal(a$usd_per_run, 1)
  expect_equal(a$usd_per_solved, 1)
  # The same from the file, where the run-time warning is not seen.
  m2 <- hr_experiment_metrics(hr_experiment_read(attr(ex, "dir")))
  expect_equal(m2$usd_per_run, c(1, 1))
  expect_identical(names(m)[ncol(m)], "usd_unknown")
})

test_that("unknown_usd = \"zero\" keeps the earlier count, and is checked", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = seed == 1, spent_usd = if (seed == 2) NA_real_ else 1)
  }
  ex <- fix2_exp(runner)
  z <- hr_experiment_metrics(ex, unknown_usd = "zero")
  expect_equal(c(z$usd, z$usd_per_run, z$usd_per_solved), c(2, 0.5, 1))
  expect_identical(z$usd_unknown, 2L)
  expect_error(hr_experiment_metrics(ex, unknown_usd = "free"), "unknown_usd",
               class = "gr_bad_setting")
})

test_that("cost per solved run is over the runs of known cost", {
  # The solved runs are the ones of unknown cost: nothing known was solved.
  runner <- function(arm, task, seed, run_dir) {
    list(correct = seed == 2, spent_usd = if (seed == 2) NA_real_ else 1)
  }
  m <- hr_experiment_metrics(fix2_exp(runner))
  expect_equal(m$usd, 2)
  expect_equal(m$usd_per_run, 1)
  expect_true(is.na(m$usd_per_solved))
  # No run of known cost: the total is not known, not zero.
  none <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = NA_real_)
  m <- hr_experiment_metrics(fix2_exp(none))
  expect_true(all(is.na(c(m$usd, m$usd_per_run, m$usd_per_solved))))
  expect_identical(m$usd_unknown, 4L)
  # A frame with no cost column, as before.
  bare <- data.frame(arm = "a", correct = c(TRUE, FALSE))
  m <- hr_experiment_metrics(bare)
  expect_true(is.na(m$usd) && is.na(m$usd_per_run))
  expect_identical(m$usd_unknown, 2L)
})

test_that("print() of an experiment says how many runs of unknown cost it left out", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = if (seed == 2 && isTRUE(arm$unknown)) NA_real_ else 1)
  }
  ex <- fix2_exp(runner, arms = list(known = list(), a = list(unknown = TRUE)))
  out <- capture.output(print(ex))
  expect_match(out[grepl("^  a ", out)],
               "2 US dollars, 2 run\\(s\\) of unknown cost not counted$")
  expect_match(out[grepl("^  known ", out)], "4 US dollars$")
})

test_that("hr_experiment() reads the runner's fields by their exact name", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = FALSE, status_code = 200L, spent_usd_cap = 5)
  }
  ex <- fix2_exp(runner, max_usd = 6)
  expect_identical(nrow(ex), 4L)
  expect_identical(unique(ex$status), "failed")
  expect_equal(unique(ex$spent_usd), 0)
  expect_equal(unique(ex$status_code), 200)
  expect_equal(unique(ex$spent_usd_cap), 5)
  expect_identical(grep("^status_", names(hr_experiment_metrics(ex)), value = TRUE),
                   "status_failed")
})

test_that("a task's id, cluster and tags are read by their exact name", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  ex <- fix2_exp(runner, tasks = list(t1 = list(cluster_id = "c9", tags_extra = "x"),
                                      t2 = list(cluster = "c2", tags = "hard")), seeds = 1L)
  expect_identical(ex$cluster[ex$task == "t1"], "t1")
  expect_identical(ex$cluster[ex$task == "t2"], "c2")
  expect_true(is.na(ex$tags[ex$task == "t1"]))
  expect_identical(ex$tags[ex$task == "t2"], "hard")
  expect_error(fix2_exp(runner, tasks = list(list(idx = "c9"))), "needs an id",
               class = "gr_bad_setting")
  ex <- fix2_exp(runner, tasks = list(list(id = "t7", idx = "c9")), seeds = 1L)
  expect_identical(ex$task, "t7")
})

test_that("hr_experiment_metrics() does not take status_code for status", {
  df <- data.frame(arm = "a", correct = c(TRUE, FALSE), status_code = c("error", "error"),
                   stringsAsFactors = FALSE)
  m <- hr_experiment_metrics(df)
  expect_length(grep("^status_", names(m)), 0L)
})

test_that("hr_experiment_read() skips a line with no arm, even with an arm_hash", {
  dir <- tempfile("exp-")
  dir.create(dir)
  writeLines(c('{"arm":"a","arm_hash":"h","task":"t1","seed":1,"correct":true}',
               '{"arm_hash":"h","task":"t2","seed":1,"correct":true}'),
             file.path(dir, "results.jsonl"))
  expect_warning(ex <- hr_experiment_read(dir), class = "hr_experiment_partial_line")
  expect_identical(ex$arm, "a")
})

fix2_flip <- function(good, bad, n = 20L) c(rep(good, n), rep(bad, n))

test_that("hr_monitor() refuses an outcome column it cannot read as TRUE and FALSE", {
  for (v in list(fix2_flip("pass", "fail"), fix2_flip("yes", "no"), fix2_flip("2", "3"),
                 fix2_flip(0.9, 0.1), fix2_flip(2, 0))) {
    expect_error(hr_monitor(data.frame(passed = v, stringsAsFactors = FALSE)), "`passed`",
                 class = "gr_bad_setting")
    expect_error(hr_monitor(data.frame(correct = v, stringsAsFactors = TRUE)), "`correct`",
                 class = "gr_bad_setting")
  }
  runs <- data.frame(n = seq_len(40))
  runs$passed <- as.list(fix2_flip(TRUE, FALSE))
  expect_error(hr_monitor(runs), "class list", class = "gr_bad_setting")
})

test_that("hr_monitor() reads 0 and 1, and the text TRUE and FALSE, as the outcome", {
  want <- hr_monitor(data.frame(passed = fix2_flip(TRUE, FALSE)))$table
  expect_true(want$drifted)
  for (v in list(fix2_flip(1, 0), fix2_flip(1L, 0L), fix2_flip("TRUE", "FALSE"),
                 fix2_flip("true", "false"), factor(fix2_flip("TRUE", "FALSE")))) {
    expect_equal(hr_monitor(data.frame(passed = v, stringsAsFactors = FALSE))$table, want)
  }
  # A missing outcome stays missing.
  v <- fix2_flip(1, 0)
  v[c(1, 40)] <- NA
  got <- hr_monitor(data.frame(correct = v))$table
  expect_equal(c(got$before, got$recent), c(1, 0))
})

test_that("hr_monitor() finds its columns by their exact name", {
  runs <- data.frame(passed_tests = fix2_flip(30, 0), correct = TRUE)
  m <- hr_monitor(runs)
  expect_equal(c(m$table$before, m$table$recent), c(1, 1))
  expect_length(m$drifted, 0L)
  runs <- data.frame(passed_hidden = fix2_flip(TRUE, FALSE), correct = TRUE)
  expect_length(hr_monitor(runs)$drifted, 0L)
  runs <- data.frame(correct = TRUE, spent_usd_cap = fix2_flip(1, 5),
                     denials_max = fix2_flip(0, 3))
  expect_identical(hr_monitor(runs)$table$metric, "pass_rate")
  expect_error(hr_monitor(data.frame(passed_tests = fix2_flip(30, 0))), "`passed` or `correct`",
               class = "gr_bad_setting")
  # `passed` still wins over `correct`.
  runs <- data.frame(correct = TRUE, passed = fix2_flip(TRUE, FALSE))
  expect_identical(hr_monitor(runs)$drifted, "pass_rate")
})

test_that("hr_monitor() refuses a cost or denial column that is not numbers", {
  runs <- data.frame(passed = TRUE, spent_usd = fix2_flip("cheap", "dear"),
                     stringsAsFactors = FALSE)
  expect_error(hr_monitor(runs), "`spent_usd`", class = "gr_bad_setting")
  runs <- data.frame(passed = rep(TRUE, 40), denials = fix2_flip("none", "many"),
                     stringsAsFactors = FALSE)
  expect_error(hr_monitor(runs), "`denials`", class = "gr_bad_setting")
  # Numbers as text, and as a factor's labels (not its codes), are numbers.
  num <- hr_monitor(data.frame(passed = TRUE, spent_usd = fix2_flip(0.5, 0.25)))$table
  txt <- hr_monitor(data.frame(passed = TRUE, spent_usd = fix2_flip("0.5", "0.25"),
                               stringsAsFactors = FALSE))$table
  fac <- hr_monitor(data.frame(passed = TRUE, spent_usd = factor(fix2_flip("0.5", "0.25"))))$table
  expect_equal(txt, num)
  expect_equal(fac, num)
  expect_equal(num$before[2], 0.5)
})
