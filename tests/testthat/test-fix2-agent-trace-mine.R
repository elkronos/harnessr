# test-fix2-agent-trace-mine.R: ag_trace_mine() counts a tool result folded
# into a summary as cut, counts each result once, and does not read the
# summary as a later reply.

fix2_mine_request <- function(tr, label, messages, calls = list(), reply = "") {
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, reply, usage = list(input = 100L, output = 5L), tool_calls = calls)
  })
  invisible(hr_call(cl, messages, trace = tr, label = label))
}
fix2_mine_call <- function(id, path) {
  list(id = id, name = "view", arguments = sprintf('{"path":"%s"}', path))
}

# Three large view results, one compaction with `strategy`, then a reply
# that names an identifier of the first result and views its file again.
fix2_mine_run <- function(strategy, summary = "Summary: looked at three files.") {
  tr <- hr_trace()
  long <- strrep("some output line of the tool\n", 120)
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = "Fix it."))
  for (i in 1:3) {
    id <- paste0("c", i)
    path <- sprintf("R/file_%d.R", i)
    fix2_mine_request(tr, paste0("agent.step.", i), msgs, list(fix2_mine_call(id, path)))
    obs <- paste0(path, " defines helper_fn_", i, "\n", long)
    hr_trace_event(tr, "tool", name = "view", call_id = id, status = "ok", observation = obs)
    msgs <- c(msgs, list(list(role = "assistant", content = "",
                              tool_calls = list(fix2_mine_call(id, path))),
                         list(role = "tool", tool_call_id = id, content = obs)))
  }
  fix2_mine_request(tr, "agent.step.4", msgs)
  sm <- hr_mock_client(function(m, p) summary)
  out <- hr_context_apply(strategy, msgs, budget = 2500, trigger = 0.3, keep = 0.1,
                          recent = 1, client = sm, trace = tr)
  fix2_mine_request(tr, "agent.step.5", out$messages,
                    list(fix2_mine_call("c9", "R/file_1.R")), reply = "I need helper_fn_1 again.")
  hr_trace_event(tr, "tool", name = "view", call_id = "c9", status = "ok", observation = "again")
  list(trace = tr, messages = out$messages)
}

test_that("a result folded into a summary counts as cut", {
  run <- fix2_mine_run("clear_then_summary")
  rem <- hr_context_removed(run$trace)
  # The fold happened: the two old results are recorded as summarised and
  # the first one is not in the prompt any more.
  expect_identical(rem$action[rem$role == "tool"], c("summarised", "summarised"))
  expect_false(any(grepl("helper_fn_1", vapply(run$messages, function(x) x$content, ""),
                         fixed = TRUE)))
  m <- ag_trace_mine(run$trace)
  expect_identical(m$recall_need$cut, 2L)
  expect_identical(m$recall_need$needed, 1L)
  expect_equal(m$recall_need$share, 0.5)
  expect_identical(m$repeated_steps$name, "view")
  expect_identical(m$repeated_steps$visible, FALSE)
})

test_that("clearing and summarising give the same counts on the same history", {
  a <- ag_trace_mine(fix2_mine_run("clear_tool_outputs")$trace)
  b <- ag_trace_mine(fix2_mine_run("clear_then_summary")$trace)
  expect_identical(a$recall_need, b$recall_need)
  expect_identical(a$repeated_steps$visible, b$repeated_steps$visible)
})

test_that("cut_actions chooses what counts as cut and is checked", {
  tr <- fix2_mine_run("clear_then_summary")$trace
  old <- ag_trace_mine(tr, cut_actions = c("stubbed", "removed"))
  expect_identical(old$recall_need$cut, 0L)
  expect_true(is.na(old$recall_need$share))
  expect_identical(old$repeated_steps$visible, TRUE)
  only <- ag_trace_mine(tr, cut_actions = "summarised")
  expect_identical(only$recall_need$cut, 2L)
  expect_error(ag_trace_mine(tr, cut_actions = "kept"), "cut_actions", class = "gr_bad_setting")
  expect_error(ag_trace_mine(tr, cut_actions = character(0)), "cut_actions",
               class = "gr_bad_setting")
  expect_error(ag_trace_mine(tr, cut_actions = 1), "cut_actions", class = "gr_bad_setting")
})

test_that("a result cut at two compactions is counted once, at the first", {
  tr <- hr_trace()
  long <- strrep("some output line of the tool\n", 120)
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = "Fix it."))
  for (i in 1:3) {
    id <- paste0("c", i)
    path <- sprintf("R/file_%d.R", i)
    fix2_mine_request(tr, paste0("agent.step.", i), msgs, list(fix2_mine_call(id, path)))
    obs <- paste0(path, " defines helper_fn_", i, "\n", long)
    hr_trace_event(tr, "tool", name = "view", call_id = id, status = "ok", observation = obs)
    msgs <- c(msgs, list(list(role = "assistant", content = "",
                              tool_calls = list(fix2_mine_call(id, path))),
                         list(role = "tool", tool_call_id = id, content = obs)))
  }
  fix2_mine_request(tr, "agent.step.4", msgs)
  one <- hr_context_apply("clear_tool_outputs", msgs, budget = 2500, trigger = 0.3,
                          keep = 0.1, recent = 1, trace = tr)
  # The agent goes on with the stubs in its prompt, then a second compaction
  # folds the stubs into a summary. The summary names helper_fn_2.
  fix2_mine_request(tr, "agent.step.5", one$messages)
  sm <- hr_mock_client(function(m, p) "Saw helper_fn_2.")
  two <- hr_context_apply("clear_then_summary", one$messages, budget = 60, trigger = 0.3,
                          keep = 0.1, recent = 1, client = sm, trace = tr)
  rem <- hr_context_removed(tr)
  tool <- rem[rem$role == "tool", ]
  # c1 and c2 are recorded twice: stubbed, then summarised.
  expect_identical(sum(tool$call_id == "c1"), 2L)
  expect_setequal(tool$action[tool$call_id == "c1"], c("stubbed", "summarised"))
  fix2_mine_request(tr, "agent.step.6", two$messages,
                    list(fix2_mine_call("c9", "R/other.R")), reply = "I need helper_fn_1 again.")
  m <- ag_trace_mine(tr)
  expect_identical(m$compactions$count, 2L)
  expect_identical(m$recall_need$cut, length(unique(tool$call_id)))
  # helper_fn_1 was named by the agent. helper_fn_2 was named only by the
  # summary, which is not a reply of the agent.
  expect_identical(m$recall_need$needed, 1L)
})
