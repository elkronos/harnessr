# Fixes to ag_diagnose(): the test gate's own runs are counted and the time
# sentence adds up; resume segments are read in the order of their numbers;
# a trace or result that cannot be read is reported, not an error.

fix3_diag_dir <- function(steps = list(), result = list(status = "failed", task = "t",
                                                         metrics = list(seconds = 10))) {
  dir <- tempfile("run-")
  dir.create(dir)
  jsonlite::write_json(result, file.path(dir, "result.json"), auto_unbox = TRUE)
  if (!is.null(steps)) {
    jsonlite::write_json(list(steps = steps), file.path(dir, "trace.json"), auto_unbox = TRUE)
  }
  dir
}

fix3_event <- function(step, event, ...) {
  list(step = step, label = paste0("event.", event), kind = "local", ok = TRUE,
       detail = list(event = event, ...))
}

fix3_gate_steps <- function(seconds = NULL) {
  rep_ev <- function(step, outcome, ...) {
    do.call(fix3_event, c(list(step, "repair", outcome = outcome, ...),
                          if (!is.null(seconds)) list(seconds = seconds)))
  }
  list(
    list(step = 1L, label = "agent.step.1", kind = "model", ok = TRUE, seconds = 1,
         tokens = list(input = 10, output = 2)),
    fix3_event(2L, "tool", name = "view", status = "ok", seconds = 1, observation = "x"),
    rep_ev(3L, "failed", round = 1L),
    fix3_event(4L, "repair", outcome = "start", round = 2L),
    rep_ev(5L, "failed", round = 2L),
    fix3_event(6L, "repair", outcome = "kept_best", round = 1L))
}

test_that("the gate's own test runs are counted, apart from the model's run_tests calls", {
  d <- ag_diagnose(fix3_diag_dir(fix3_gate_steps()))
  r <- d$runs
  expect_identical(r$test_runs, 0L)
  expect_identical(r$test_s, 0)
  # Two gate runs: a start and a kept_best event run no tests.
  expect_identical(r$gate_runs, 2L)
  expect_true(is.na(r$gate_s))
  expect_true(r$trace_read)
})

test_that("the time sentence adds up and says the gate's runs were not timed", {
  d <- ag_diagnose(fix3_diag_dir(fix3_gate_steps()))
  time <- grep("second\\(s\\) in all", d$findings, value = TRUE)
  expect_length(time, 1L)
  expect_match(time, "10% went waiting on the model, 10% on tools", fixed = TRUE)
  expect_match(time, "(0% on test runs the model asked for)", fixed = TRUE)
  expect_match(time, "80% elsewhere", fixed = TRUE)
  expect_match(time, "2 of the harness's own test runs, which these traces do not time",
               fixed = TRUE)
})

test_that("a gate run the trace timed is given its own share", {
  d <- ag_diagnose(fix3_diag_dir(fix3_gate_steps(seconds = 3)))
  expect_identical(d$runs$gate_runs, 2L)
  expect_identical(d$runs$gate_s, 6)
  time <- grep("second\\(s\\) in all", d$findings, value = TRUE)
  expect_match(time, "60% on the harness's own test runs and 20% elsewhere (setup and the harness).",
               fixed = TRUE)
  expect_no_match(time, "do not time")
})

test_that("the baseline is a gate run and a run with none says nothing of them", {
  steps <- list(fix3_event(1L, "guard", guard = "baseline", outcome = "failed", seconds = 2))
  d <- ag_diagnose(fix3_diag_dir(steps))
  expect_identical(d$runs$gate_runs, 1L)
  expect_identical(d$runs$gate_s, 2)
  none <- ag_diagnose(fix3_diag_dir(fix3_gate_steps()[1:2]))
  expect_identical(none$runs$gate_runs, 0L)
  expect_identical(none$runs$gate_s, 0)
  time <- grep("second\\(s\\) in all", none$findings, value = TRUE)
  expect_match(time, "and 80% elsewhere (setup and the harness).", fixed = TRUE)
  expect_no_match(time, "own test runs")
})

test_that("resume segments are read in the order of their numbers", {
  dir <- tempfile("run-")
  dir.create(dir)
  w <- function(name, step) {
    jsonlite::write_json(list(steps = list(list(step = step, kind = "model",
                                                label = paste0("agent.step.", step)))),
                         file.path(dir, name), auto_unbox = TRUE)
  }
  w("trace.json", 0L)
  for (k in 1:11) w(sprintf("trace-resume-%d.json", k), k)
  got <- vapply(ag_diag_steps(dir), function(s) as.integer(s$step), integer(1))
  expect_identical(got, 0:11)
  files <- ag_diag_trace_files(dir)
  expect_identical(basename(files), c("trace.json", sprintf("trace-resume-%d.json", 1:11)))
  expect_identical(names(files), as.character(0:11))
})

test_that("a trace that is missing or cannot be read is reported", {
  ok <- fix3_diag_dir(fix3_gate_steps())
  missing <- fix3_diag_dir(steps = NULL)
  empty <- fix3_diag_dir(steps = NULL)
  writeLines("", file.path(empty, "trace.json"))
  atomic <- fix3_diag_dir(steps = NULL)
  writeLines('{"steps": "x"}', file.path(atomic, "trace.json"))
  mixed <- fix3_diag_dir(steps = NULL)
  writeLines('{"steps": ["x", {"step": 1, "label": "agent.step.1", "kind": "model"}]}',
             file.path(mixed, "trace.json"))
  resume <- fix3_diag_dir(fix3_gate_steps())
  writeLines("{", file.path(resume, "trace-resume-1.json"))
  for (d in list(missing, empty, atomic, mixed, resume)) {
    x <- ag_diagnose(d)
    expect_false(x$runs$trace_read)
    expect_match(x$findings[1], "1 run(s) had a trace that was missing or could not be read",
                 fixed = TRUE)
    # No share of time is claimed for a run whose trace was not read.
    expect_false(any(grepl("second(s) in all", x$findings, fixed = TRUE)))
  }
  expect_identical(ag_diagnose(mixed)$runs$steps, 1L)
  expect_identical(ag_diagnose(resume)$runs$tool_calls, 1L)
  x <- ag_diagnose(ok)
  expect_true(x$runs$trace_read)
  expect_false(any(grepl("could not be read", x$findings, fixed = TRUE)))
})

test_that("a malformed result.json gives one row and no error", {
  bad <- list('{"status": [], "task": []}',
              '{"status": ["passed", "failed"], "task": "t", "stop_reason": ["a", "b"]}',
              '{"status": "failed", "task": "t", "metrics": {"seconds": "NA"}}',
              '{"status": "failed", "task": "t", "metrics": "x", "spent_usd": []}',
              '"x"', '[1, 2]', '{"status": "fai')
  for (text in bad) {
    dir <- fix3_diag_dir(fix3_gate_steps())
    writeLines(text, file.path(dir, "result.json"))
    d <- ag_diagnose(dir)
    expect_identical(nrow(d$runs), 1L, info = text)
    expect_identical(d$runs$tool_calls, 1L, info = text)
    expect_type(d$findings, "character")
    expect_output(print(d), "1 run(s)", fixed = TRUE)
  }
  d <- ag_diagnose({
    dir <- fix3_diag_dir(fix3_gate_steps())
    writeLines(bad[[1]], file.path(dir, "result.json"))
    dir
  })
  expect_true(is.na(d$runs$status))
  expect_true(is.na(d$runs$task))
  expect_match(paste(d$findings, collapse = " "), "no reason recorded", fixed = TRUE)
})

test_that("the empty diagnosis has the same columns as a run's row", {
  empty <- ag_diagnose(tempfile("none-") |> (\(p) { dir.create(p); p })())
  one <- ag_diagnose(fix3_diag_dir(fix3_gate_steps()))
  expect_identical(names(empty$runs), names(one$runs))
  expect_identical(vapply(empty$runs, class, ""), vapply(one$runs, class, ""))
})
