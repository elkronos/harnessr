# test-experiment-acted.R: whether the setting an arm changed did anything,
# read from the traces of the runs.

# A runner that writes the trace a run with the arm's settings would leave:
# a repair round when the arm allows one and the task fails first, and a
# fresh start of it under repair.strategy = "fresh".
acted_experiment <- function(arms, fails = TRUE, trace = TRUE, tasks = 3L) {
  runner <- function(arm, task, seed, run_dir) {
    tr <- hr_trace()
    hr_trace_event(tr, "setup", key = "repair.rounds", value = "x", source = "config")
    if (fails && arm$values[["repair.rounds"]] > 0) {
      hr_trace_event(tr, "repair", round = 1L, outcome = "start")
      if (identical(arm$values[["repair.strategy"]], "fresh")) {
        hr_trace_event(tr, "guard", guard = "repair_strategy", outcome = "fresh",
                       config_key = "repair.strategy")
      }
    }
    if (trace) hr_trace_save(tr, file.path(run_dir, "trace.json"))
    list(correct = TRUE, spent_usd = 0, status = "passed")
  }
  ids <- stats::setNames(lapply(seq_len(tasks), function(i) list(n = i)), paste0("t", seq_len(tasks)))
  hr_experiment(arms, ids, runner, withr::local_tempdir(.local_envir = parent.frame()), seeds = 1L,
                reruns = "again")
}
acted_report <- function(ex, ...) {
  suppressWarnings(hr_experiment_report(ex, "ref", rerun = "again", B = 100, ...))
}
acted_arms <- function(...) {
  c(list(ref = hr_config("automated"), again = hr_config("automated")), list(...))
}

test_that("an arm whose option fires is counted, in its own runs", {
  ex <- acted_experiment(acted_arms(fresh = hr_config("automated", repair.strategy = "fresh")))
  rpt <- acted_report(ex)
  expect_identical(rpt$acted$setting, "repair.strategy")
  expect_identical(rpt$acted$acted_runs, 3L)
  expect_identical(rpt$acted$runs, 3L)
  expect_identical(rpt$acted$reference_acted_runs, 0L)
  expect_identical(rpt$acted$result, "acted")
  expect_false(rpt$comparisons$never_acted[rpt$comparisons$arm == "fresh"])
  expect_output(print(rpt), "repair.strategy acted in 3 of 3 run(s)", fixed = TRUE)
})

test_that("an arm whose option never fires is labelled beside its result", {
  ex <- acted_experiment(acted_arms(fresh = hr_config("automated", repair.strategy = "fresh")),
                         fails = FALSE)
  rpt <- acted_report(ex)
  expect_identical(rpt$acted$result, "never acted")
  expect_true(rpt$comparisons$never_acted[rpt$comparisons$arm == "fresh"])
  expect_true(is.na(rpt$comparisons$never_acted[rpt$comparisons$arm == "again"]))
  expect_match(rpt$notes, "says nothing about the setting", all = FALSE)
  expect_output(print(rpt), "(never acted)", fixed = TRUE)
  # The statistics are the same whether or not the traces are read.
  bare <- acted_report(ex, acted = FALSE)
  expect_null(bare$acted)
  expect_identical(bare$comparisons, rpt$comparisons[names(bare$comparisons)])
  expect_error(acted_report(ex, acted = NA), class = "gr_bad_setting")
})

test_that("a setting switched off counts as acting when it fires in the reference", {
  ex <- acted_experiment(acted_arms(none = hr_config("automated", repair.rounds = 0L)))
  a <- acted_report(ex)$acted
  expect_identical(a$acted_runs, 0L)
  expect_identical(a$reference_acted_runs, 3L)
  expect_identical(a$result, "acted")
})

test_that("a setting with no event, or a run with no trace, cannot be told", {
  ex <- acted_experiment(acted_arms(warm = hr_config("automated", tools.timeout_s = 17)))
  rpt <- acted_report(ex)
  expect_identical(rpt$acted$result, "cannot tell")
  expect_false(rpt$comparisons$never_acted[rpt$comparisons$arm == "warm"])
  expect_match(rpt$notes, "Cannot tell whether these acted", all = FALSE)
  gone <- acted_experiment(acted_arms(fresh = hr_config("automated", repair.strategy = "fresh")),
                           trace = FALSE)
  a <- acted_report(gone)$acted
  expect_identical(a$result, "cannot tell")
  expect_identical(a$runs, 0L)
})

test_that("a tool, a compaction and a cap count for the settings behind them", {
  acted <- harnessr:::exp_acted_run
  tr <- hr_trace()
  expect_identical(unname(acted(list(tr), c("context.strategy", "budget.max_steps",
                                            "guards.empty_patch"))), c(FALSE, FALSE, FALSE))
  hr_trace_event(tr, "compaction", strategy = "clear_tool_outputs", tokens_before = 9,
                 tokens_after = 3)
  hr_trace_event(tr, "guard", guard = "empty_patch", outcome = "nudged")
  hr_trace_event(tr, "tool", name = "search_docs", call_id = "c1", status = "ok")
  got <- acted(list(tr), c("context.strategy", "guards.empty_patch", "tools.extra",
                           "model.effort"), list(tools.extra = c("search_docs", "")))
  expect_identical(got[["context.strategy"]], TRUE)
  expect_identical(got[["guards.empty_patch"]], TRUE)
  expect_identical(got[["tools.extra"]], TRUE)
  expect_true(is.na(got[["model.effort"]]))
})

test_that("the task reminder matters only when a compaction restates constraints", {
  tr <- hr_trace()
  acted <- function() harnessr:::exp_acted_run(list(tr), "context.restate_task")[[1L]]
  expect_false(acted())
  hr_trace_event(tr, "compaction", strategy = "clear_tool_outputs", tokens_before = 9, tokens_after = 3, choices = "clear_tool_outputs")
  expect_false(acted())
  hr_trace_event(tr, "compaction", strategy = "clear_tool_outputs", tokens_before = 9, tokens_after = 3,
                 choices = c("clear_tool_outputs", "restate_constraints"))
  expect_true(acted())
})

test_that("a setting is never called unused on the word of the runs that could be read", {
  arms <- acted_arms(fresh = hr_config("automated", repair.strategy = "fresh"))
  ex <- acted_experiment(arms, fails = FALSE)
  lose <- function(arm, task) {
    unlink(file.path(ex$run_dir[ex$arm == arm & ex$task == task], "trace.json"), expand = FALSE)
  }
  lose("fresh", "t2")
  rpt <- acted_report(ex)
  expect_identical(rpt$acted$result, "cannot tell")
  expect_identical(c(rpt$acted$runs, rpt$acted$reference_runs), c(2L, 3L))
  expect_false(rpt$comparisons$never_acted[rpt$comparisons$arm == "fresh"])
  expect_false(any(grepl("Never acted", rpt$notes)))
  # The same when it is a run of the reference that cannot be read.
  ex <- acted_experiment(arms, fails = FALSE)
  lose("ref", "t1")
  expect_identical(acted_report(ex)$acted$result, "cannot tell")
  # One run in which it acted is enough to say so.
  ex <- acted_experiment(arms)
  lose("fresh", "t2")
  expect_identical(acted_report(ex)$acted$result, "acted")
})
