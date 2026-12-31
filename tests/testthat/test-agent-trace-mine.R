# test-agent-trace-mine.R: ag_trace_mine() on synthetic traces whose counts
# are known: compactions and what they cut, duplicates, repeated calls, the
# largest turns, the near-budget guard, failure streaks and the surprises.

# A model request that makes the given tool calls and says `reply`.
mine_request <- function(tr, label, calls = list(), reply = "", output = 5L,
                         messages = list(list(role = "user", content = "Fix f."))) {
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, reply, usage = list(input = 100L, output = output), tool_calls = calls)
  })
  invisible(hr_call(cl, messages, trace = tr, label = label))
}
mine_call <- function(id, name, args = "{}") list(id = id, name = name, arguments = args)
mine_tool <- function(tr, id, name, obs, status = "ok") {
  hr_trace_event(tr, "tool", name = name, call_id = id, status = status, observation = obs)
}

test_that("an empty trace mines to zeros", {
  m <- ag_trace_mine(hr_trace())
  expect_identical(m$compactions$count, 0L)
  expect_identical(m$recall_need$cut, 0L)
  expect_true(is.na(m$recall_need$share))
  expect_identical(m$duplicates$results, c(0L, 0L))
  expect_identical(nrow(m$repeated_steps), 0L)
  expect_false(m$near_budget)
  expect_identical(nrow(m$failure_streaks), 0L)
  expect_false(m$has_visible_tests)
  expect_identical(nrow(m$surprises), 0L)
  expect_error(ag_trace_mine(list()), "trace", class = "gr_bad_setting")
})

test_that("duplicates are split into view and other tools", {
  tr <- hr_trace()
  mine_request(tr, "agent.step.1", list(mine_call("c1", "view", '{"path":"R/a.R"}'),
                                        mine_call("c2", "view", '{"path":"R/a.R"}'),
                                        mine_call("c3", "bash", '{"cmd":"ls"}'),
                                        mine_call("c4", "bash", '{"cmd":"ls -1"}')))
  mine_tool(tr, "c1", "view", "f <- function(x) x")
  mine_tool(tr, "c2", "view", "f <-  function(x)   x")
  mine_tool(tr, "c3", "bash", "a.R b.R")
  mine_tool(tr, "c4", "bash", "c.R")
  m <- ag_trace_mine(tr)
  d <- m$duplicates
  expect_identical(d$tools, c("view", "other"))
  expect_identical(d$results, c(2L, 2L))
  expect_identical(d$duplicates, c(1L, 0L))
  expect_equal(d$share[1], 0.5)
  expect_identical(d$share[2], 0)
  # The second view repeats the first call and its result was still there.
  expect_identical(m$repeated_steps$name, "view")
  expect_identical(m$repeated_steps$visible, TRUE)
  expect_identical(m$largest_turn$tool_result$name, "view")
})

test_that("compactions, what they cut, and what was mentioned again", {
  tr <- hr_trace()
  long <- strrep("output line\n", 300)
  msgs <- list(list(role = "user", content = "Fix f."))
  for (i in 1:4) {
    id <- paste0("c", i)
    mine_request(tr, paste0("agent.step.", i),
                 list(mine_call(id, "view", sprintf('{"path":"R/f%d.R"}', i))),
                 messages = msgs)
    obs <- paste0("R/f", i, ".R holds parse_input_", i, "\n", long)
    mine_tool(tr, id, "view", obs)
    msgs <- c(msgs, list(list(role = "assistant", content = "",
                              tool_calls = list(mine_call(id, "view"))),
                         list(role = "tool", tool_call_id = id, content = obs)))
  }
  mine_request(tr, "agent.step.5", messages = msgs)
  out <- hr_context_apply("clear_tool_outputs", msgs, budget = 3000, recent = 1, trace = tr)
  expect_true(out$changed > 0)
  # A later reply names parse_input_1, from the first cut result, and views
  # the first file again.
  mine_request(tr, "agent.step.6", list(mine_call("c9", "view", '{"path":"R/f1.R"}')),
               reply = "I need parse_input_1 again.", messages = out$messages)
  mine_tool(tr, "c9", "view", paste0("R/f1.R holds parse_input_1\n", long))
  m <- ag_trace_mine(tr)
  expect_identical(m$compactions$count, 1L)
  expect_length(m$largest_turn$after_compaction, 1L)
  expect_identical(m$recall_need$cut, 3L)
  expect_identical(m$recall_need$needed, 1L)
  expect_equal(m$recall_need$share, 1 / 3)
  # The repeat view came after its first result was cut.
  expect_identical(m$repeated_steps$visible, FALSE)
  expect_identical(m$duplicates$duplicates[1], 1L)
})

test_that("failure streaks, repeat failures and the near-budget guard", {
  tr <- hr_trace()
  mine_request(tr, "agent.step.1", list(mine_call("c1", "bash", '{"cmd":"make"}'),
                                        mine_call("c2", "bash", '{"cmd":"make"}'),
                                        mine_call("c3", "run_tests", "{}"),
                                        mine_call("c4", "view", '{"path":"x"}'),
                                        mine_call("c5", "run_tests", "{}")))
  mine_tool(tr, "c1", "bash", "make: error", status = "error")
  mine_tool(tr, "c2", "bash", "make: error", status = "error")
  mine_tool(tr, "c3", "run_tests", "Tests: fail. 1 of 3 failed.")
  mine_tool(tr, "c4", "view", "x")
  mine_tool(tr, "c5", "run_tests", "Tests: pass. 3 passed.")
  hr_trace_event(tr, "guard", guard = "near_budget", outcome = "warned")
  m <- ag_trace_mine(tr)
  expect_identical(nrow(m$failure_streaks), 1L)
  expect_identical(m$failure_streaks$length, 3L)
  expect_true(m$near_budget)
  expect_true(m$has_visible_tests)
  expect_identical(m$surprises$kind, "repeat_failure")
  # A failed call is never counted as a repeated step.
  expect_identical(nrow(m$repeated_steps), 0L)
})

test_that("a regression and a claimed success are surprises; hidden rounds are not read", {
  tr <- hr_trace()
  hr_trace_event(tr, "repair", round = 1L, outcome = "failed", tests = "visible", hidden = FALSE,
                 tests_failed = 1L, tests_passed = 4L)
  hr_trace_event(tr, "repair", round = 2L, outcome = "failed", tests = "visible", hidden = FALSE,
                 tests_failed = 3L, tests_passed = 2L)
  hr_trace_event(tr, "repair", round = 3L, outcome = "failed", tests = "hidden", hidden = TRUE,
                 tests_failed = 5L, tests_passed = 0L)
  mine_request(tr, "agent.step.9", reply = "Done. All tests pass now.")
  m <- ag_trace_mine(tr)
  expect_setequal(m$surprises$kind, c("regression", "claimed_success"))
  expect_identical(sum(m$surprises$kind == "regression"), 1L)
  expect_true(m$has_visible_tests)

  # Only hidden rounds: no visible tests, no surprise from them.
  tr2 <- hr_trace()
  hr_trace_event(tr2, "repair", round = 1L, outcome = "failed", tests = "hidden", hidden = TRUE,
                 tests_failed = 5L, tests_passed = 0L)
  mine_request(tr2, "agent.step.1", reply = "All tests pass.")
  m2 <- ag_trace_mine(tr2)
  expect_false(m2$has_visible_tests)
  expect_identical(nrow(m2$surprises), 0L)

  # A claim the last visible run backs is no surprise.
  tr3 <- hr_trace()
  mine_request(tr3, "agent.step.1", list(mine_call("c1", "run_tests", "{}")))
  mine_tool(tr3, "c1", "run_tests", "Tests: pass. 3 passed.")
  mine_request(tr3, "agent.step.2", reply = "All tests pass.")
  expect_identical(nrow(ag_trace_mine(tr3)$surprises), 0L)
})

test_that("the largest reply is found, and a saved trace mines the same", {
  tr <- hr_trace()
  mine_request(tr, "agent.step.1", output = 10L)
  mine_request(tr, "agent.step.2", output = 900L)
  mine_request(tr, "agent.step.3", output = 20L)
  m <- ag_trace_mine(tr)
  expect_identical(m$largest_turn$reply$tokens, 900)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  expect_identical(ag_trace_mine(hr_trace_read(f))$largest_turn$reply$tokens, 900)
})

test_that("a request the harness made for itself is not the agent's reply", {
  for (label in c("context.summary", "approve.review")) {
    tr <- hr_trace()
    mine_request(tr, "agent.step.1", list(mine_call("c1", "run_tests")), reply = "I am looking.", output = 5L)
    mine_tool(tr, "c1", "run_tests", "1 test failed", status = "error")
    mine_request(tr, label, reply = "The fix is done. All tests pass.", output = 900L)
    m <- ag_trace_mine(tr)
    expect_identical(m$largest_turn$reply$tokens, 5, info = label)
    expect_false("claimed_success" %in% m$surprises$kind, info = label)
  }
})

test_that("calls whose request is not on the trace are not called repeats", {
  tr <- hr_trace()
  mine_tool(tr, "c1", "view", "file 1")
  mine_tool(tr, "c2", "view", "file 2")
  mine_tool(tr, "c3", "bash", "exit 1", status = "error")
  mine_tool(tr, "c4", "bash", "exit 2", status = "error")
  m <- ag_trace_mine(tr)
  expect_identical(nrow(m$repeated_steps), 0L)
  expect_identical(nrow(m$surprises), 0L)
  expect_identical(m$failure_streaks$length, 2L)

  # On the trace with no arguments, the same call is a repeat.
  tr <- hr_trace()
  mine_request(tr, "agent.step.1", list(mine_call("c1", "list", ""), mine_call("c2", "list", ""),
                                        mine_call("c3", "bash", ""), mine_call("c4", "bash", "")))
  mine_tool(tr, "c1", "list", "a.R")
  mine_tool(tr, "c2", "list", "a.R")
  mine_tool(tr, "c3", "bash", "exit 1", status = "error")
  mine_tool(tr, "c4", "bash", "exit 1", status = "error")
  m <- ag_trace_mine(tr)
  expect_identical(m$repeated_steps$name, "list")
  expect_identical(m$surprises$kind, "repeat_failure")
})
