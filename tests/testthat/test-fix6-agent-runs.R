# test-fix6-agent-runs.R: runs that were killed, and files a patch does not
# hold. A kill is stood in for by a copy of the run folder, taken while a
# tool, a test or a verifier runs: what is on disk then is what a kill
# leaves. Every run is offline, on toy repositories.

# non-ASCII names that sort first -------------------------------------------------------------

test_that("a name that is not ASCII and sorts first stops no sort", {
  u <- "caf\u00e9"
  Encoding(u) <- "unknown"
  bad <- rawToChar(as.raw(c(0x66, 0xe9)))
  sorted <- harnessr:::sort_radix(c(u, "b", NA, "a", bad))
  expect_identical(lapply(sorted, charToRaw), lapply(c("a", "b", u, bad), charToRaw))
  # The names keep the bytes and the mark they came with.
  expect_identical(Encoding(sorted), rep("unknown", 4L))
  expect_identical(harnessr:::sort_radix(c("b", "a", "B")), c("B", "a", "b"))
  expect_identical(harnessr:::claim_sort(c(u, "a", NA, "a")), c("a", u))
  expect_identical(harnessr:::scores_counts(c(u, "a", u)), stats::setNames(1:2, c("a", u)))
})

test_that("a run on a repository whose first file is not ASCII passes", {
  skip_if_no_agent()
  skip_if_not(isTRUE(l10n_info()[["UTF-8"]]), "the locale is not UTF-8")
  first <- "\u00c4nderungen.md"
  res <- ag_toy_run(c(list(ag_turn(ag_tc("v", "view", path = "inst"))), ag_fix_script()),
                    repo = ag_toy_fix_repo(stats::setNames(
                      list("x\n", "y\n"), c(first, "inst/\u65e5\u672c.txt"))))
  expect_identical(res$status, "passed")
  tools <- Filter(function(s) identical(s$label, "event.tool"), res$trace$steps)
  expect_identical(tools[[1L]]$detail$status, "ok")
  expect_match(tools[[1L]]$detail$observation, "\u65e5\u672c.txt", fixed = TRUE)
  # Readers of the folder, wherever it is.
  home <- file.path(withr::local_tempdir(), "Jos\u00e9")
  dir.create(home)
  file.copy(res$run_dir, home, recursive = TRUE)
  expect_identical(ag_diagnose(home)$runs$status, "passed")
  docs <- withr::local_tempdir()
  writeLines("Be brief.", file.path(docs, first))
  expect_no_error(harnessr:::doc_tool_files(docs))
  expect_match(hr_instructions(docs, files = "*.md")$text, "Be brief", fixed = TRUE)
  expect_identical(names(harnessr:::ag_knowledge_files(docs)),
                   file.path(basename(docs), first))
})

# replies are saved before what follows them --------------------------------------------------

# A copy of the run folder `from` in `to`, as a kill now would leave it.
fix6_kill <- function(from, to) {
  if (dir.exists(to)) return(invisible(FALSE))
  dir.create(to)
  file.copy(list.files(from, full.names = TRUE, all.files = TRUE, no.. = TRUE), to,
            recursive = TRUE)
  invisible(TRUE)
}

# Run the toy task, and copy its folder while `when` says so. `when` is a
# function of the command the sandbox is about to run.
fix6_killed_run <- function(script, when, config = hr_config("automated"), model = "mock-model",
                            ...) {
  rd <- tempfile("ag-run-")
  killed <- tempfile("ag-killed-")
  real <- harnessr:::sandbox_run_local
  testthat::local_mocked_bindings(sandbox_run_local = function(root) {
    run <- real(root)
    function(argv, ...) {
      if (when(argv)) fix6_kill(rd, killed)
      run(argv, ...)
    }
  }, .package = "harnessr")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  whole <- ag_run(task, hr_script_client(script), config, model = model, run_dir = rd, ...)
  list(whole = whole, dir = killed)
}

test_that("a run killed in a tool of its first step keeps the reply it paid for", {
  skip_if_no_agent()
  hr_register_model("fix6-model", context_window = 128000L, max_output = 16384L, input_usd = 10,
                    output_usd = 10)
  slow <- ag_turn(ag_tc("s1", "bash", command = "echo one > made.txt"))
  slow$usage <- list(input = 1000, output = 100)
  k <- fix6_killed_run(c(list(slow), ag_fix_script()), function(argv) any(grepl("made", argv)),
                       config = hr_config("automated", budget.max_calls = 4L),
                       model = "fix6-model")
  cp <- readRDS(file.path(k$dir, "checkpoint.rds"))
  expect_identical(cp$step, 1L)
  expect_equal(cp$calls, 1)
  expect_identical(sum(hr_trace_cost(hr_trace_read(file.path(k$dir, "trace.json")))$calls), 1L)
  expect_equal(cp$spent_usd, 0.011)
  expect_equal(as.numeric(readLines(file.path(k$dir, "spent_usd.txt"))), 0.011)
  asked <- list()
  res <- ag_resume(k$dir, hr_mock_client(function(messages, params) {
    asked[[length(asked) + 1L]] <<- messages
    hr_call(hr_script_client(ag_fix_script()[length(asked)]), messages, model = "mock-model")
  }))
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 4L)
  expect_gte(res$spent_usd, 0.011)
  expect_null(res$traces_partial)
  # The tool is not run again unannounced: the model is told, and decides.
  last <- asked[[1L]][[length(asked[[1L]])]]
  expect_identical(last$role, "tool")
  expect_match(last$content, "may or may not have taken effect", fixed = TRUE)
  expect_no_match(res$patch, "made.txt", fixed = TRUE)
})

test_that("a run killed in the test gate runs its tests again and asks nothing", {
  skip_if_no_agent()
  k <- fix6_killed_run(ag_fix_script(), function(argv) any(grepl("testthat", argv)))
  asked <- 0L
  res <- ag_resume(k$dir, hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    "Done."
  }))
  expect_identical(asked, 0L)
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 3L)
  expect_identical(res$patch, k$whole$patch)
})

test_that("a trace that holds a step's reply alone is behind the whole step", {
  f <- file.path(withr::local_tempdir(), "trace.json")
  writeLines("{}", f)
  harnessr:::ag_trace_mark(f, 3L, reply = TRUE)
  expect_false(harnessr:::ag_trace_behind(f, 3L, reply = TRUE))
  expect_true(harnessr:::ag_trace_behind(f, 3L))
  expect_true(harnessr:::ag_trace_behind(f, 4L, reply = TRUE))
  harnessr:::ag_trace_mark(f, 3L)
  expect_false(harnessr:::ag_trace_behind(f, 3L))
})
