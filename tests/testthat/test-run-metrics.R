# test-run-metrics.R: every agent run writes the numbers experiments compare
# into result.json, the experiment runner turns a run into a record, and a
# task's hidden test is used by the gate but never seen by the model or kept
# in the patch.

test_that("result.json holds the run's metrics", {
  skip_if_no_agent()
  res <- ag_toy_run(NULL, client = ag_hook_client(ag_fix_script()))
  expect_identical(res$status, "passed")
  m <- jsonlite::fromJSON(file.path(res$run_dir, "result.json"))$metrics
  expect_setequal(names(m), c("tokens_in", "tokens_out", "tokens_cached", "tokens_cache_write",
                              "tokens_reasoning", "seconds", "compactions", "refusals",
                              "governor_refusals", "failure_kind"))
  # Three replies of 50 tokens in and 10 out.
  expect_identical(as.integer(m$tokens_in), 150L)
  expect_identical(as.integer(m$tokens_out), 30L)
  expect_gte(m$seconds, 0)
  expect_identical(as.integer(m$refusals), 0L)
})

test_that("a reply the provider marked as a refusal is counted", {
  skip_if_no_agent()
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, "I can't help with that.",
                                                finish_reason = "refusal",
                                                usage = list(input = 5L, output = 5L)))
  res <- ag_toy_run(NULL, client = cl, config = hr_config("automated", repair.rounds = 0))
  expect_gte(res$metrics$refusals, 1L)
})

test_that("the experiment runner turns agent runs into records", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  ok <- ag_experiment_runner(function(arm, seed) ag_hook_client(ag_fix_script()),
                             model = "mock-model")
  no <- ag_experiment_runner(hr_mock_client(function(m, p) "Done."), model = "mock-model")
  d <- withr::local_tempdir()
  ex <- hr_experiment(list(fixer = hr_config("automated")), list(toy = task), ok, d, seeds = 1:2)
  expect_true(all(ex$correct))
  expect_true(all(ex$status == "passed"))
  expect_true(all(ex$tokens_in > 0))
  expect_true(all(file.exists(file.path(ex$run_dir, "result.json"))))
  d2 <- withr::local_tempdir()
  ex2 <- hr_experiment(list(idle = hr_config("automated", repair.rounds = 0)), list(toy = task),
                       no, d2, seeds = 1)
  expect_false(ex2$correct)
  expect_identical(ex2$status, "failed")
  # A task without tests is unscored.
  t3 <- ag_task(ag_toy_fix_repo(), "Make f add one.", id = "free")
  ex3 <- hr_experiment(list(fixer = hr_config("automated")), list(free = t3), ok,
                       withr::local_tempdir(), seeds = 1)
  expect_true(is.na(ex3$correct))
  # Arms and tasks of the wrong kind are recorded as errors.
  ex4 <- hr_experiment(list(bad = list()), list(toy = task), ok, withr::local_tempdir(), seeds = 1)
  expect_identical(ex4$status, "error")
})

test_that("a hidden test decides the gate but stays out of view and out of the patch", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-old.R" = "test_that('f is a function', expect_true(is.function(f)))\n"))
  hidden <- list("tests/testthat/test-a.R" =
                   "test_that('f adds one', expect_equal(f(1), 2))\n",
                 "tests/testthat/test-old.R" =
                   "test_that('f adds one to two', expect_equal(f(2), 3))\n")
  seen <- character(0)
  look <- function(n) NULL
  script <- list(ag_turn(ag_tc("c1", "bash", command = "ls tests/testthat; cat tests/testthat/*")),
                 "Nothing to do.")
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "hidden", hidden = hidden)
  cl <- hr_script_client(script, fallback = function(m, p) "Done.")
  res <- ag_run(task, cl, hr_config("automated", repair.rounds = 0), model = "mock-model",
                run_dir = tempfile("ag-run-"))
  # The hidden test failed the run, which the visible test alone would pass.
  expect_identical(res$status, "failed")
  # The model's listing did not show it.
  obs <- Filter(function(m) identical(m$tool_call_id, "c1"),
                readRDS(file.path(res$run_dir, "checkpoint.rds"))$messages)[[1]]$content
  expect_false(grepl("test-a.R", obs, fixed = TRUE))
  expect_false(grepl("one to two", obs, fixed = TRUE))
  # The patch holds no hidden file and nothing the failing test run wrote
  # (testthat's _problems/), and the replaced file is back.
  expect_identical(res$patch, "")
  # The fixing model passes.
  task2 <- ag_task(repo, "Make f add one.", test = "testthat", id = "hidden2", hidden = hidden)
  res2 <- ag_run(task2, ag_hook_client(ag_fix_script()), hr_config("automated"),
                 model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res2$status, "passed")
  expect_false(grepl("test-a.R|test-old.R", res2$patch))
  expect_error(ag_task(repo, "x", hidden = list("../x" = "y")), class = "gr_bad_setting")
  expect_error(ag_task(repo, "x", hidden = list("a")), class = "gr_bad_setting")
})

test_that("a file a hidden test replaces is taken out before the model starts", {
  skip_if_no_agent()
  # The old test checks the behaviour the task changes, so it fails on a
  # correct fix; the hidden test is its new version.
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-keep.R" = "test_that('f steps by one', expect_equal(f(2) - f(1), 1))\n",
    "tests/testthat/test-old.R" = "test_that('f keeps x', expect_equal(f(1), 1))\n"))
  hidden <- list("tests/testthat/test-old.R" = "test_that('f adds one', expect_equal(f(1), 2))\n")
  run <- function(replaced) {
    task <- ag_task(repo, "Make f add one.", test = "testthat", id = paste0("stale-", replaced),
                    hidden = hidden, replaced = replaced)
    ag_run(task, ag_hook_client(ag_fix_script()), hr_config("automated", repair.rounds = 1),
           model = "mock-model", run_dir = tempfile("ag-run-"))
  }
  visible_fails <- function(res) {
    sum(vapply(res$rounds, function(r) startsWith(r$detail, "visible") &&
                 identical(r$verdict, "failed"), logical(1)))
  }
  gone <- run("remove")
  expect_identical(gone$status, "passed")
  expect_identical(visible_fails(gone), 0L)
  # The removal is the run's starting point: not in the patch, not a change
  # to a protected path.
  expect_false(grepl("test-old.R", gone$patch, fixed = TRUE))
  expect_match(gone$patch, "R/a.R", fixed = TRUE)
  events <- hr_trace_read(file.path(gone$run_dir, "trace.json"))$events
  expect_false(any(vapply(events, function(e) identical(e$guard, "protected_diff"), logical(1))))
  expect_identical(unlist(jsonlite::fromJSON(file.path(gone$run_dir, "run.json"))$removed),
                   "tests/testthat/test-old.R")
  # Kept, the old test fails the fix and spends a repair round.
  kept <- run("keep")
  expect_identical(visible_fails(kept), 1L)
  expect_false(grepl("test-old.R", kept$patch, fixed = TRUE))
  expect_error(ag_task(repo, "x", replaced = "drop"), class = "gr_bad_setting")
  expect_identical(ag_task(repo, "x")$replaced, "remove")
})

test_that("repair rounds of a task with hidden tests never show their output", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-seen.R" = "test_that('f of zero', expect_equal(f(0), 1))\n"))
  hidden <- list("tests/testthat/test-secret.R" =
                   "test_that('secret check', expect_equal(f(10), 11))\n")
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "secret", hidden = hidden)
  res <- ag_run(task, hr_mock_client(function(m, p) "Done."),
                hr_config("automated", repair.rounds = 2), model = "mock-model",
                run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "failed")
  msgs <- readRDS(file.path(res$run_dir, "checkpoint.rds"))$messages
  text <- paste(vapply(msgs, function(m) m$content %||% "", ""), collapse = "\n")
  # The visible failure was sent back, twice; the hidden test never was.
  expect_identical(lengths(regmatches(text, gregexpr("tests do not pass yet", text))), 2L)
  expect_match(text, "f of zero", fixed = TRUE)
  expect_false(grepl("secret check|test-secret", text))
  expect_identical(res$stop_reason, "hidden_tests")
  expect_match(res$rounds[[length(res$rounds)]]$detail, "^hidden tests")
})

test_that("the conversation is planned for the smallest of window, effective window and cap", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("huge-window", context_window = 1000000, max_output = 8000)
  cl <- hr_mock_client(function(m, p) "x")
  budget <- function(...) ag_loop_ctx(cl, NULL, NULL, model = "huge-window", ...)$context_tokens
  expect_identical(budget(), 992000L)
  expect_identical(budget(max_context = 40000), 40000L)
  hr_register_model("huge-window", effective_window = 128000)
  expect_identical(budget(), 128000L)
  expect_identical(budget(max_context = 40000), 40000L)
  expect_identical(budget(max_context = 100), 4000L)
  expect_identical(hr_config("automated")$values[["context.max_tokens"]], 2.4e5)
})

test_that("the experiment runner passes sandbox settings to every run", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  seen <- new.env()
  hr_register("sandbox", "recording_copy", function(repo, ref = "HEAD", dir = NULL, memory = NULL) {
    seen$memory <- memory
    ag_sandbox(repo, ref = ref, kind = "copy", dir = dir)
  }, isolates = FALSE)
  withr::defer({
    reg <- harnessr:::ag_state$sandboxes
    reg[["recording_copy"]] <- NULL
    assign("sandboxes", reg, envir = harnessr:::ag_state)
  })
  runner <- ag_experiment_runner(function(arm, seed) ag_hook_client(ag_fix_script()),
                                 model = "mock-model", sandbox = "recording_copy", memory = "2g")
  rec <- runner(hr_config("automated"), task, 1L, withr::local_tempdir())
  expect_identical(rec$status, "passed")
  expect_identical(seen$memory, "2g")
})
