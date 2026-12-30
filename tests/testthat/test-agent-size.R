# test-agent-size.R: sizing a container for a task set, and a test run that
# runs out of memory read as the container's fault, never the code's. The
# parts that need Docker are in test-agent-sandbox-container.R.

test_that("the suggestion is half again the peak, rounded up, and fits the machine", {
  runs <- data.frame(task = c("a", "b"), repeat_n = 1L, status = "passed",
                     seconds = c(30, 95), memory_mb = c(400, 900), oom = FALSE)
  res <- list(memory = "8g", cpus = NA_real_, host_cpus = 8, host_memory = 10 * 2^30)
  s <- harnessr:::ag_sandbox_size_suggest(runs, res, "8g")
  # 900 * 1.5 = 1350 MB, rounded up to 1536 MB; 8.5 GB of 10 holds 5.
  expect_identical(s$memory, "1536m")
  expect_identical(s$workers, 5L)
  expect_match(s$note, "Peak 900 MB", fixed = TRUE)
  expect_match(s$note, "95 seconds", fixed = TRUE)
  # A small peak still gets 1 GB; CPU limits bound the runs at once.
  runs$memory_mb <- c(50, 80)
  res$cpus <- 4
  s <- harnessr:::ag_sandbox_size_suggest(runs, res, "8g")
  expect_identical(s$memory, "1g")
  expect_identical(s$workers, 2L)
})

test_that("no limit is suggested after an out-of-memory run or without a measure", {
  runs <- data.frame(task = "a", repeat_n = 1L, status = "error", seconds = 3,
                     memory_mb = 256, oom = TRUE)
  s <- harnessr:::ag_sandbox_size_suggest(runs, list(), "256m")
  expect_true(is.na(s$memory))
  expect_match(s$note, "ran out of memory under 256m", fixed = TRUE)
  runs$oom <- FALSE
  runs$memory_mb <- NA_real_
  s <- harnessr:::ag_sandbox_size_suggest(runs, list(), "8g")
  expect_true(is.na(s$workers))
  expect_match(s$note, "No memory was measured", fixed = TRUE)
})

test_that("the copy sandbox runs each task's tests, hidden ones too, and prints", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy",
                  hidden = list("tests/testthat/test-hidden.R" =
                                  "test_that('hidden', expect_true(TRUE))\n"))
  size <- ag_sandbox_size(list(task), sandbox = "copy", repeats = 2)
  expect_s3_class(size, "ag_sandbox_size")
  expect_identical(nrow(size$runs), 2L)
  expect_identical(size$runs$status, c("failed", "failed"))
  expect_true(all(size$runs$seconds > 0))
  expect_true(all(is.na(size$runs$memory_mb)))
  expect_output(print(size), "suggest: memory NA")
  expect_error(ag_sandbox_size(list(task), repeats = 0), class = "gr_bad_setting")
  expect_error(ag_sandbox_size("x"), class = "gr_bad_setting")
})

test_that("a container killed for memory is marked, and a measured peak is taken off", {
  windows <- .Platform$OS.type == "windows"
  fake <- tempfile("fake-docker-", fileext = if (windows) ".cmd" else "")
  says <- function(x) {
    lines <- if (windows) paste0("@echo ", x) else c("#!/bin/sh", paste("echo", x))
    writeBin(charToRaw(paste0(lines, if (windows) "\r\n" else "\n", collapse = "")), fake)
  }
  says("true")
  Sys.chmod(fake, "0755")
  res <- list(status = "failed", exit = 137L, stderr = "Killed\nharnessr-memory-peak: 268435456")
  out <- harnessr:::sandbox_container_after(res, fake, NULL, "c1", "256m")
  expect_true(out$oom)
  expect_identical(out$status, "error")
  expect_identical(out$memory_peak, 268435456)
  expect_identical(out$stderr, "Killed\nharnessr: the container ran out of memory (limit 256m).")
  # Exit 137 without the daemon saying memory ran out is left as it was.
  says("false")
  out <- harnessr:::sandbox_container_after(list(status = "failed", exit = 137L, stderr = ""),
                                            fake, NULL, "c1", "256m")
  expect_null(out$oom)
  expect_identical(out$status, "failed")
})

test_that("a test run out of memory ends the run as an error, not a failure", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  run <- sb$exec
  sb$exec <- function(...) {
    r <- run(...)
    r$oom <- TRUE
    r$status <- "error"
    r
  }
  v <- hr_tests_verdict(list(oom = TRUE, status = "error"))
  expect_identical(v$status, "error")
  expect_match(v$detail, "ran out of memory", fixed = TRUE)
  tr <- hr_trace(governor = hr_governor(max_steps = 10))
  cl <- hr_script_client(list("Done."), fallback = function(messages, params) "Done.")
  ctx <- harnessr:::ag_loop_ctx(cl, sb, tr, model = "mock-model", context_tokens = 100000L,
                                test_argv = harnessr:::ag_toy_test_argv(sb), nudge_empty = FALSE)
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f.")))
  out <- harnessr:::ag_loop_react_min(st, ctx)
  expect_identical(out$status, "error")
  expect_identical(out$stop_reason, "out_of_memory")
  g <- hr_trace_events(tr)
  expect_true(any(grepl("outcome=out_of_memory", g$detail, fixed = TRUE)))
})

test_that("incomplete tests cannot size a sandbox", {
  for (s in c("error", "timeout", "no_tests")) {
    runs <- data.frame(task = "a", status = s, seconds = 1, memory_mb = 100, oom = FALSE)
    size <- ag_sandbox_size_suggest(runs, list(), "8g")
    expect_true(is.na(size$workers) && is.na(size$memory))
    expect_match(size$note, "did not finish")
  }
})

test_that("a sandbox that was measured is removed when the measuring fails", {
  task <- ag_task(ag_toy_fix_repo(), "Fix f.", test = "testthat", id = "toy")
  made <- NULL
  local_mocked_bindings(.package = "harnessr", ag_task_test_argv = function(task, sb) {
    made <<- sb$dir
    stop("disk full")
  })
  expect_error(ag_sandbox_size(task, sandbox = "copy"), "disk full", fixed = TRUE)
  expect_true(is.character(made))
  expect_false(dir.exists(made))
})
