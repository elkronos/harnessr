# Stop before the runner returns anything. This condition interrupts the
# coordinator without turning the attempt into a completed error row.
attempt_stop <- function() {
  stop(structure(list(message = "test interruption", call = NULL),
                 class = c("interrupt", "condition")))
}

attempt_run <- function(dir, seeds = -1L, arm = "a", task = "t", interrupt = FALSE,
                        ignore = FALSE, max_usd = 1, run_usd = 0.6, spend = "0.60") {
  runner <- function(arm, task, seed, run_dir) {
    stopifnot(!length(list.files(run_dir, all.files = TRUE, no.. = TRUE)))
    if (!is.null(spend)) writeLines(spend, file.path(run_dir, "spent_usd.txt"))
    if (interrupt) attempt_stop()
    writeLines("completed", file.path(run_dir, "artifact"))
    list(correct = TRUE, spent_usd = 0.6)
  }
  a <- stats::setNames(list(list(k = 1)), arm)
  t <- stats::setNames(list(list(k = 1)), task)
  hr_experiment(a, t, runner, dir, seeds, max_usd = max_usd, run_usd = run_usd,
                interrupted = if (ignore) "ignore" else "count")
}

attempt_abandon <- function(dir, ...) {
  ok <- tryCatch({ attempt_run(dir, interrupt = TRUE, ...); FALSE }, interrupt = function(e) TRUE)
  expect_true(ok)
}

test_that("an abandoned attempt counts before any new seed, arm or task", {
  for (what in c("seed", "arm", "task", "all")) {
    d <- withr::local_tempdir()
    attempt_abandon(d)
    run <- function() {
      attempt_run(d, if (what %in% c("seed", "all")) 2L else -1L,
                  if (what %in% c("arm", "all")) "b" else "a",
                  if (what %in% c("task", "all")) "u" else "t")
    }
    expect_warning(first <- run(), class = "hr_experiment_budget")
    expect_warning(again <- run(), class = "hr_experiment_budget")
    expect_equal(nrow(first), 0L)
    expect_equal(attr(first, "spent_usd"), 0.6)
    expect_identical(attr(again, "interrupted"), attr(first, "interrupted"))
    expect_identical(attr(first, "interrupted")$seed, -1L)
    expect_equal(length(readLines(file.path(d, "interrupted.jsonl"))), 1L)
  }
})

test_that("a retry has its own identity and cleanup does not charge twice", {
  d <- withr::local_tempdir()
  attempt_abandon(d)
  pending <- list.files(file.path(d, ".experiment-pending"), full.names = TRUE)
  expect_length(pending, 1L)
  marker <- readLines(pending)
  expect_warning(attempt_run(d, 2L), class = "hr_experiment_budget")
  # Simulate interruption between the journal append and cleanup.
  writeLines(marker, pending)
  f <- file.path(d, "runs", "a", "t", "seed--1")
  dir.create(f, recursive = TRUE)
  writeLines("0.60", file.path(f, "spent_usd.txt"))
  expect_warning(once <- attempt_run(d, 2L), class = "hr_experiment_budget")
  expect_equal(attr(once, "spent_usd"), 0.6)
  expect_equal(nrow(attr(once, "interrupted")), 1L)
  expect_false(file.exists(pending))
  expect_false(dir.exists(f))
  attempt_abandon(d, max_usd = 2)
  expect_warning(twice <- attempt_run(d, 3L, max_usd = 1.5), class = "hr_experiment_budget")
  expect_equal(attr(twice, "spent_usd"), 1.2)
  expect_identical(nrow(attr(twice, "interrupted")), 2L)
  records <- readLines(file.path(d, "interrupted.jsonl"))
  ids <- vapply(records, function(x) jsonlite::fromJSON(x)$attempt_id, "")
  expect_equal(length(unique(ids)), 2L)
})

test_that("an ignored disjoint attempt remains recoverable and completed artifacts survive", {
  d <- withr::local_tempdir()
  attempt_abandon(d)
  ex <- attempt_run(d, 2L, ignore = TRUE)
  expect_identical(ex$seed, 2L)
  expect_false(file.exists(file.path(d, "interrupted.jsonl")))
  done <- file.path(d, "runs", "a", "t", "seed-2", "artifact")
  expect_true(file.exists(done))
  unrelated <- file.path(d, "runs", "other", "t", "seed-4")
  dir.create(unrelated, recursive = TRUE)
  writeLines("0.8", file.path(unrelated, "spent_usd.txt"))
  expect_warning(resumed <- attempt_run(d, 2:3, max_usd = 1.5), class = "hr_experiment_budget")
  expect_equal(attr(resumed, "spent_usd"), 1.2)
  expect_identical(resumed$seed, 2L)
  expect_identical(readLines(done), "completed")
  expect_true(file.exists(file.path(unrelated, "spent_usd.txt")))
})

test_that("a final record takes precedence and a missing cost stays unknown", {
  for (kind in c("record", "unknown", "absent")) {
    d <- withr::local_tempdir()
    attempt_abandon(d, spend = if (kind != "absent") "0.10")
    f <- file.path(d, "runs", "a", "t", "seed--1")
    if (kind != "absent") {
      saveRDS(list(spent_usd = if (kind == "record") 0.8 else NA_real_), file.path(f, "record.rds"))
    }
    out <- suppressWarnings(attempt_run(d, 2L))
    expect_equal(nrow(out), 0L)
    expect_equal(attr(out, "spent_usd"), if (kind == "record") 0.8 else 0.6)
    expect_identical(is.na(attr(out, "interrupted")$spent_usd), kind != "record")
  }
})

test_that("a second coordinator cannot claim an active experiment", {
  d <- withr::local_tempdir()
  nested <- NULL
  runner <- function(arm, task, seed, run_dir) {
    writeLines("in progress", file.path(run_dir, "active"))
    nested <<- tryCatch(attempt_run(d, 2L), error = identity)
    list(correct = file.exists(file.path(run_dir, "active")), spent_usd = 0.6)
  }
  ex <- hr_experiment(list(a = list(k = 1)), list(t = list(k = 1)), runner, d,
                      seeds = 1L, max_usd = 1, run_usd = 0.6)
  expect_s3_class(nested, "hr_experiment_busy")
  expect_identical(ex$seed, 1L)
  expect_true(ex$correct)
  expect_false(dir.exists(file.path(d, ".experiment-writer")))
})

test_that("the pending identity is independent of the spelling of its folder", {
  d <- withr::local_tempdir()
  attempt_abandon(d)
  root <- file.path(d, ".experiment-pending")
  path <- list.files(root, full.names = TRUE)
  manifest <- jsonlite::fromJSON(file.path(d, "experiment.json"), simplifyVector = FALSE)
  rec <- harnessr:::exp_pending_read(file.path(d, "."), normalizePath(path), manifest)
  expect_identical(rec$seed, -1L)
  expect_warning(out <- attempt_run(file.path(d, "."), 2L), class = "hr_experiment_budget")
  expect_equal(attr(out, "spent_usd"), 0.6)
})

test_that("a worker sees a complete batch and an empty run directory", {
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    root <- dirname(dirname(dirname(dirname(run_dir))))
    pending <- list.files(file.path(root, ".experiment-pending"), full.names = TRUE)
    ids <- vapply(pending, function(p) jsonlite::fromJSON(p)$worker, integer(1))
    empty <- !length(list.files(run_dir, all.files = TRUE, no.. = TRUE))
    list(correct = empty && length(ids) == 2L && Sys.getpid() %in% ids)
  }
  out <- hr_experiment(list(a = list()), list(t = list()), runner, d, 1:2, workers = 2L)
  expect_identical(out$correct, c(TRUE, TRUE))
  expect_length(list.files(file.path(d, ".experiment-pending")), 0L)
})

test_that("literal cleanup retires an attempt when a home directory is abbreviated", {
  home <- withr::local_tempdir()
  withr::local_envvar(c(HOME = home, R_USER = home))
  # R can cache its home directory at startup. In that case use the
  # absolute temporary folder, leaving the real home directory untouched.
  path <- if (identical(normalizePath(path.expand("~")), normalizePath(home))) {
    "~/experiment"
  } else file.path(home, "experiment")
  attempt_abandon(path)
  full <- file.path(home, "experiment")
  for (seed in c(2L, -1L, -1L)) {
    expect_warning(out <- attempt_run(path, seed), class = "hr_experiment_budget")
    expect_equal(attr(out, "spent_usd"), 0.6)
    expect_equal(nrow(attr(out, "interrupted")), 1L)
    expect_false(dir.exists(file.path(full, "runs", "a", "t", "seed--1")))
    expect_length(list.files(file.path(full, ".experiment-pending")), 0L)
  }
})
