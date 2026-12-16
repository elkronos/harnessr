# test-context-replay.R: a recorded run's history replayed under another
# context strategy, offline. The run's own compaction is undone, planted
# strings show what each strategy keeps, and strategies compare side by side.

# A run of n steps whose tool results are long, recorded in a trace.
replay_run <- function(n = 5L, lines = 300L) {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  long <- strrep("output line\n", lines)
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = "Fix f. The id is KEY-7."))
  for (i in seq_len(n)) {
    invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
    id <- paste0("c", i)
    msgs <- c(msgs, list(
      list(role = "assistant", content = "",
           tool_calls = list(list(id = id, name = "view", arguments = "{}"))),
      list(role = "tool", tool_call_id = id, content = paste("result", i, long))))
  }
  tr
}

test_that("with no strategy the replay sends what the run sent", {
  tr <- replay_run()
  rp <- hr_context_replay(tr, "none", budget = 1e6)
  req <- hr_trace_requests(tr)
  expect_identical(nrow(rp), nrow(req))
  expect_identical(rp$step, req$step)
  expect_identical(rp$messages, vapply(req$prompt, length, integer(1)))
  expect_false(any(rp$compacted))
  expect_identical(attr(rp, "summary")$compactions, 0L)
})

test_that("a strategy that clears old tool output drops early results, keeps the task", {
  tr <- replay_run()
  rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 3000, recent = 2,
                          plant = c(key = "KEY-7", first = "result 1", last = "result 5"))
  expect_true(any(rp$compacted))
  expect_true(all(rp$plant_key))
  pl <- attr(rp, "summary")$plants
  expect_identical(pl$name, c("key", "first", "last"))
  expect_true(pl$survived[pl$name == "key"])
  expect_false(pl$survived[pl$name == "first"])
  expect_lt(pl$kept[pl$name == "first"], 1)
  # result 5 is only in the history after step 5, which no request sent.
  expect_true(is.na(pl$survived[pl$name == "last"]))
  none <- hr_context_replay(tr, "none", budget = 3000)
  expect_lt(attr(rp, "summary")$total_tokens, attr(none, "summary")$total_tokens)
})

test_that("after a compaction each request grows the one before, as the loop sends it", {
  tr <- replay_run(8L)
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 4000, recent = 2,
                          constraints = hr_constraints("Change the code, never the tests."),
                          prices = prices)
  sent <- attr(rp, "cache")
  first <- which(rp$compacted)[1]
  expect_false(is.na(first))
  # A request with no compaction of its own reads all of the one before it,
  # the restated constraints included.
  quiet <- which(!rp$compacted & seq_len(nrow(rp)) > first)
  expect_true(length(quiet) > 0)
  for (i in quiet) expect_identical(sent$hit_tokens[i], sent$prompt_tokens[i - 1L])
})

test_that("the run's own compaction is undone before the replay", {
  tr <- replay_run(3L)
  # A recorded request whose old result the run stubbed and whose summary it wrote.
  req <- hr_trace_requests(tr)
  p <- req$prompt[[3]]
  p[[4]]$content <- "[Tool output cleared to save space.]"
  p <- append(p, list(list(role = "user", content = "Summary of earlier work: all fine.")), 2)
  new <- harnessr:::ctx_replay_new_messages(c(req$prompt[1:2], list(p)))
  expect_identical(length(new[[1]]), 2L)
  expect_identical(length(new[[2]]), 2L)
  # The stub and the summary add nothing; only the new call and result do.
  expect_identical(length(new[[3]]), 2L)
  expect_identical(new[[3]][[2]]$tool_call_id, "c2")
})

test_that("a strategy that writes summaries needs a mock client", {
  tr <- replay_run(3L)
  expect_error(hr_context_replay(tr, "clear_then_summary", budget = 3000), "mock client",
               class = "gr_bad_setting")
  cl <- hr_mock_client("Summary of earlier work: the task is KEY-7.")
  rp <- hr_context_replay(tr, "clear_then_summary", budget = 3000, client = cl,
                          plant = c(key = "KEY-7"))
  expect_identical(nrow(rp), 3L)
  real <- structure(list(api = "messages"), class = "gr_client")
  expect_error(hr_context_replay(tr, "none", budget = 3000, client = real),
               class = "gr_bad_setting")
})

test_that("prices give each strategy a cache-simulated cost", {
  tr <- replay_run()
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 3000, prices = prices)
  expect_true(is.numeric(attr(rp, "summary")$usd) && !is.na(attr(rp, "summary")$usd))
  expect_identical(nrow(attr(rp, "cache")), nrow(rp))
  expect_true(is.na(attr(hr_context_replay(tr, "none", budget = 3000), "summary")$usd))
})

test_that("hr_context_compare() puts strategies side by side", {
  tr <- replay_run()
  cmp <- hr_context_compare(tr, c("none", "clear_tool_outputs"), budget = 3000,
                            plant = c(key = "KEY-7", first = "result 1"))
  expect_identical(names(cmp), c("strategy", "total_tokens", "compactions", "plant_survival",
                                 "usd"))
  expect_identical(cmp$strategy, c("none", "clear_tool_outputs"))
  expect_identical(cmp$plant_survival, c(1, 0.5))
  expect_lt(cmp$total_tokens[2], cmp$total_tokens[1])
  expect_true(all(is.na(cmp$usd)))
  expect_true(is.na(hr_context_compare(tr, "none", budget = 1e6)$plant_survival))
  expect_error(hr_context_compare(tr, character(0), budget = 1), class = "gr_bad_setting")
})

test_that("bad arguments are refused", {
  tr <- replay_run(2L)
  expect_error(hr_context_replay(list(), "none", budget = 1), class = "gr_bad_setting")
  expect_error(hr_context_replay(hr_trace(), "none", budget = 1), "no prompts",
               class = "gr_bad_setting")
  expect_error(hr_context_replay(tr, "none", budget = 1, plant = "KEY-7"),
               class = "gr_bad_setting")
  expect_error(hr_context_replay(tr, "none", budget = 1, plant = c(a = "x", a = "y")),
               class = "gr_bad_setting")
  expect_error(hr_context_replay(tr, "no_such_strategy", budget = 1e6))
})
