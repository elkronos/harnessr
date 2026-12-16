# Context strategies and their replay: regression tests for five defects.
#
# Covers hr_context_apply() with "clear_then_summary" (the trigger decided
# once; a summary that is cut off or no shorter is not used) and with
# "state_snapshot" (what makes a tool result stale; the last test result
# read before clearing), and hr_context_replay() / hr_context_compare()
# (the requests a strategy makes of its own are counted and priced).
# Everything runs offline on mock clients.

fx_long <- function(n = 60, word = "line of output that goes on") {
  paste(rep(word, n), collapse = "\n")
}

fx_call <- function(id, name, args = "{}") {
  list(role = "assistant", content = "",
       tool_calls = list(list(id = id, name = name, arguments = args)))
}

fx_result <- function(id, content) list(role = "tool", tool_call_id = id, content = content)

fx_choices <- function(out) vapply(out$events, function(e) e$choice, "")

fx_tokens <- function(messages) {
  sum(hr_count_tokens(vapply(messages, function(m) m$content, ""), model = NULL))
}

# A summariser that counts its calls and answers with `text`.
fx_summariser <- function(text = "Short summary.", finish_reason = NA_character_) {
  seen <- new.env(parent = emptyenv())
  seen$n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    seen$n <- seen$n + 1L
    seen$params <- params
    gr_result(TRUE, text, finish_reason = finish_reason)
  })
  list(client = cl, seen = seen)
}

# ---- clear_then_summary: the trigger is decided once ------------------------

test_that("clear_then_summary folds when clearing ends under the trigger but over keep", {
  talk <- function(i) list(role = if (i %% 2) "user" else "assistant",
                           content = paste("turn", i, fx_long(12)))
  msgs <- c(list(list(role = "user", content = "Fix the bug.")),
            lapply(1:6, talk),
            list(fx_call("c1", "view", "{\"path\":\"a.R\"}"), fx_result("c1", fx_long(40)),
                 list(role = "assistant", content = "Found it.")))
  cleared <- hr_context_apply("clear_tool_outputs", msgs, budget = 1e6, trigger = 1e-6,
                              keep = 1e-6, recent = 1)
  total <- fx_tokens(msgs)
  after_clear <- cleared$tokens_after
  expect_lt(after_clear, total)
  # A budget whose trigger lies between the cleared and the full history.
  budget <- ceiling(((total + after_clear) / 2) / 0.7)
  expect_gt(total, 0.7 * budget)
  expect_lt(after_clear, 0.7 * budget)
  expect_gt(after_clear, 0.3 * budget)
  s <- fx_summariser()
  out <- hr_context_apply("clear_then_summary", msgs, budget = budget, trigger = 0.7,
                          keep = 0.3, recent = 1, client = s$client)
  expect_identical(s$seen$n, 1L)
  expect_identical(fx_choices(out), c("clear_tool_outputs", "summary"))
  expect_lt(out$tokens_after, after_clear)
  # Without a client the missed goal is in the events, not silent.
  bare <- hr_context_apply("clear_then_summary", msgs, budget = budget, trigger = 0.7,
                           keep = 0.3, recent = 1)
  expect_identical(fx_choices(bare), c("clear_tool_outputs", "summary_skipped"))
  # Under the trigger nothing happens, and nothing is asked of the model.
  s2 <- fx_summariser()
  quiet <- hr_context_apply("clear_then_summary", msgs, budget = 1e6, client = s2$client)
  expect_false(quiet$changed)
  expect_identical(s2$seen$n, 0L)
})

# ---- clear_then_summary: a summary must be complete and shorter -------------

fx_chat <- function(n = 12) {
  lapply(seq_len(n), function(i) {
    list(role = if (i %% 2) "user" else "assistant", content = paste("turn", i, fx_long(10)))
  })
}

test_that("clear_then_summary does not use a summary longer than what it replaces", {
  msgs <- fx_chat()
  total <- fx_tokens(msgs)
  s <- fx_summariser(text = fx_long(600))
  out <- hr_context_apply("clear_then_summary", msgs, budget = total, trigger = 0.7,
                          keep = 0.3, recent = 2, client = s$client)
  expect_identical(s$seen$n, 1L)
  expect_lte(out$tokens_after, out$tokens_before)
  expect_false(out$changed)
  expect_identical(fx_choices(out), c("nothing_to_clear", "summary_skipped"))
  ev <- out$events[[2]]
  expect_match(ev$reason, "no shorter")
  expect_gte(ev$summary_tokens, ev$folded_tokens)
  expect_false(any(vapply(out$messages, function(m) identical(m$source, "summary"), NA)))
})

test_that("clear_then_summary does not use a summary cut off at the output cap", {
  msgs <- fx_chat()
  total <- fx_tokens(msgs)
  s <- fx_summariser(text = "Half a summ", finish_reason = "length")
  out <- hr_context_apply("clear_then_summary", msgs, budget = total, keep = 0.3, recent = 2,
                          client = s$client, summary_max_output = 64)
  expect_false(out$changed)
  expect_match(out$events[[length(out$events)]]$reason, "cut off")
  # The cap reaches the summary request.
  expect_identical(as.integer(s$seen$params$max_output), 64L)
  # A good summary is still used; by default the cap is the client's own.
  s2 <- fx_summariser()
  ok <- hr_context_apply("clear_then_summary", msgs, budget = total, keep = 0.3, recent = 2,
                         client = s2$client)
  expect_true(ok$changed)
  expect_identical(fx_choices(ok), c("nothing_to_clear", "summary"))
  expect_false(identical(as.integer(s2$seen$params$max_output), 64L))
  expect_error(hr_context_apply("clear_then_summary", msgs, budget = total,
                                summary_max_output = 0), class = "gr_bad_setting")
})

# ---- state_snapshot: what makes a result stale ------------------------------

test_that("state_snapshot keeps two reads of one file with different arguments", {
  msgs <- list(
    list(role = "user", content = "Read the file."),
    fx_call("r1", "view", "{\"path\":\"a.R\",\"start\":1,\"end\":100}"),
    fx_result("r1", paste("first part", fx_long(40))),
    fx_call("r2", "view", "{\"path\":\"a.R\",\"start\":200,\"end\":300}"),
    fx_result("r2", paste("second part", fx_long(40))),
    fx_call("g1", "search", "{\"path\":\"R/\",\"pattern\":\"foo\"}"),
    fx_result("g1", paste("foo hits", fx_long(40))),
    fx_call("g2", "search", "{\"path\":\"R/\",\"pattern\":\"bar\"}"),
    fx_result("g2", paste("bar hits", fx_long(40))),
    list(role = "assistant", content = "Read."))
  # Past the trigger, with nothing over the keep share: only stale results go.
  out <- hr_context_apply("state_snapshot", msgs, budget = fx_tokens(msgs), trigger = 0.5,
                          keep = 0.5, recent = 1)
  # Keep is under the total, so the oldest-first pass may clear; what must
  # not happen is a stub that claims a later call replaced the result.
  texts <- vapply(out$messages, function(m) m$content, "")
  expect_false(any(grepl("came later", texts, fixed = TRUE)))
  expect_false("clear_stale_outputs" %in% fx_choices(out))
  # Just over the keep share, only the oldest result goes, as a plain stub:
  # the first search is not taken for a result the second one replaced.
  roomy <- hr_context_apply("state_snapshot", msgs, budget = fx_tokens(msgs) * 1.2,
                            trigger = 0.8, keep = 0.8, recent = 1)
  kept <- vapply(roomy$messages, function(m) m$content, "")
  expect_match(kept[[3]], "call r1.*left out to save room")
  expect_true(any(startsWith(kept, "second part")))
  expect_true(any(startsWith(kept, "foo hits")))
})

test_that("state_snapshot clears the same call made again, and a read a write followed", {
  msgs <- list(
    list(role = "user", content = "Fix it."),
    fx_call("v1", "view", "{\"start\":1,\"path\":\"a.R\"}"),
    fx_result("v1", paste("old view", fx_long(40))),
    fx_call("v2", "view", "{\"path\":\"b.R\"}"),
    fx_result("v2", paste("b view", fx_long(40))),
    # The same call as v1, its arguments in another order.
    fx_call("v3", "view", "{\"path\":\"a.R\",\"start\":1}"),
    fx_result("v3", paste("new view", fx_long(40))),
    fx_call("e1", "edit", "{\"path\":\"b.R\",\"old_text\":\"x\",\"new_text\":\"y\"}"),
    fx_result("e1", "Replaced 1 line in b.R."),
    list(role = "assistant", content = "Done."))
  out <- hr_context_apply("state_snapshot", msgs, budget = fx_tokens(msgs) * 1.2,
                          trigger = 0.8, keep = 0.8, recent = 1)
  m <- out$messages
  expect_match(m[[3]]$content, "call v1.*call v3 made the same call again later")
  expect_match(m[[5]]$content, "call v2.*call e1 on b.R came later")
  expect_match(m[[7]]$content, "^new view")
  expect_identical(out$events[[1]]$cleared, c("v1", "v2"))
  # With no tool named as one that writes, the edit makes nothing stale.
  none <- hr_context_apply("state_snapshot", msgs, budget = fx_tokens(msgs) * 1.2,
                           trigger = 0.8, keep = 0.8, recent = 1,
                           write_tools = character(0))
  expect_match(none$messages[[5]]$content, "^b view")
  expect_error(hr_context_apply("state_snapshot", msgs, budget = 100, write_tools = NA),
               class = "gr_bad_setting")
})

test_that("state_snapshot takes test runs from test_tools, not from a tool's name", {
  msgs <- list(
    list(role = "user", content = "Look around."),
    fx_call("g1", "latest_commits"), fx_result("g1", paste("commits", fx_long(40))),
    fx_call("g2", "list_tests"), fx_result("g2", paste("test files", fx_long(40))),
    list(role = "assistant", content = "Looked."))
  budget <- fx_tokens(msgs) * 1.2
  out <- hr_context_apply("state_snapshot", msgs, budget = budget, trigger = 0.8,
                          keep = 0.8, recent = 1)
  texts <- vapply(out$messages, function(m) m$content, "")
  expect_true(any(startsWith(texts, "test files")))
  expect_false(any(grepl("(tests)", texts, fixed = TRUE)))
  expect_false(any(grepl("Last test run", texts, fixed = TRUE)))
  # Named as test tools, the two are test runs, and the snapshot says so.
  # They are different calls, so the earlier one is not stale.
  named <- hr_context_apply("state_snapshot", msgs, budget = budget, trigger = 0.8,
                            keep = 0.8, recent = 1,
                            test_tools = c("latest_commits", "list_tests"))
  expect_false("clear_stale_outputs" %in% fx_choices(named))
  expect_false(any(grepl("came later", vapply(named$messages, function(m) m$content, ""),
                         fixed = TRUE)))
  expect_match(named$messages[[length(named$messages)]]$content,
               "Last test run, call g2: test files", fixed = TRUE)
})

test_that("state_snapshot keeps an earlier test run a later run with other arguments followed", {
  history <- function(second) {
    list(list(role = "user", content = "Run the tests."),
         fx_call("v0", "view", '{"path":"R/x.R"}'),
         fx_result("v0", paste("source of x", fx_long(200))),
         fx_call("t1", "run_tests", '{"path":"tests/a.R"}'),
         fx_result("t1", paste("FAIL 1 in a.R", fx_long(40))),
         fx_call("t2", "run_tests", second),
         fx_result("t2", paste("PASS 9", fx_long(40))),
         list(role = "assistant", content = "Ran."))
  }
  msgs <- history('{"path":"tests/b.R"}')
  budget <- fx_tokens(msgs) * 1.2
  out <- hr_context_apply("state_snapshot", msgs, budget = budget, trigger = 0.8,
                          keep = 0.7, recent = 1)
  # The oldest-first pass made room by clearing the large read. The failure
  # in a.R is still in the context: the run of b.R did not replace it.
  expect_true(out$changed)
  expect_match(out$messages[[3]]$content, "^\\[Tool output cleared")
  expect_match(out$messages[[5]]$content, "^FAIL 1 in a.R")
  expect_false("clear_stale_outputs" %in% fx_choices(out))
  expect_match(out$messages[[length(out$messages)]]$content,
               "Last test run, call t2: PASS 9", fixed = TRUE)
  # The same run made again does replace it, with the same wording as before.
  same <- history('{"path":"tests/a.R"}')
  again <- hr_context_apply("state_snapshot", same, budget = budget, trigger = 0.8,
                            keep = 0.7, recent = 1)
  expect_match(again$messages[[5]]$content, "call t1.*call t2 on \\(tests\\) came later")
  expect_identical(again$events[[1]]$cleared, "t1")
})

# ---- hr_context_replay(): where the new argument sits ----------------------

test_that("summary_output_tokens comes after the dots and needs its full name", {
  f <- names(formals(hr_context_replay))
  expect_identical(f[[11L]], "...")
  expect_identical(f[[length(f)]], "summary_output_tokens")
  expect_gt(match("summary_output_tokens", f), match("...", f))
})

# ---- state_snapshot: the last test result, read before clearing -------------

fx_test_history <- function() {
  list(list(role = "user", content = "Fix the failing test."),
       fx_call("t1", "run_tests"),
       fx_result("t1", paste0("FAIL 3 | PASS 10\n", fx_long(40))),
       fx_call("v1", "view", "{\"path\":\"a.R\",\"start\":1}"),
       fx_result("v1", fx_long(40)),
       fx_call("v2", "view", "{\"path\":\"a.R\",\"start\":50}"),
       fx_result("v2", fx_long(40)),
       list(role = "assistant", content = "Looking."))
}

test_that("state_snapshot quotes the last test result, not the stub that replaced it", {
  out <- hr_context_apply("state_snapshot", fx_test_history(), budget = 300, recent = 2)
  m <- out$messages
  # The oldest-first pass cleared the test result itself.
  expect_true(startsWith(m[[3]]$content, "[Tool output cleared"))
  snap <- m[[length(m)]]
  expect_identical(snap$source, "snapshot")
  expect_match(snap$content, "Last test run, call t1: FAIL 3 | PASS 10", fixed = TRUE)
  expect_false(grepl("Last test run, call t1: [Tool output cleared", snap$content, fixed = TRUE))
})

test_that("state_snapshot carries the test line over once the result is a stub", {
  first <- hr_context_apply("state_snapshot", fx_test_history(), budget = 300, recent = 2)
  # As the agent loop does: the kept messages are what the next step grows from.
  grown <- c(first$messages, list(fx_call("v3", "view", "{\"path\":\"b.R\"}"),
                                  fx_result("v3", fx_long(40)),
                                  list(role = "assistant", content = "Still looking.")))
  again <- hr_context_apply("state_snapshot", grown, budget = 300, recent = 2)
  snaps <- Filter(function(m) identical(m$source, "snapshot"), again$messages)
  expect_length(snaps, 1L)
  expect_match(snaps[[1]]$content, "Last test run, call t1: FAIL 3 | PASS 10", fixed = TRUE)
  # With no earlier snapshot to carry it from, the line says so and quotes no stub.
  bare <- Filter(function(m) !identical(m$source, "snapshot"), grown)
  lost <- hr_context_apply("state_snapshot", bare, budget = 300, recent = 2)
  snap <- lost$messages[[length(lost$messages)]]$content
  expect_match(snap, "Last test run, call t1: its result was cleared earlier", fixed = TRUE)
  expect_false(grepl("Last test run, call t1: [Tool output cleared", snap, fixed = TRUE))
})

# ---- replay: a strategy's own requests are counted --------------------------

fx_replay_run <- function(steps = 6) {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = "Fix f."))
  for (i in seq_len(steps)) {
    invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
    msgs <- c(msgs, list(
      list(role = "assistant", content = paste("thinking", i, fx_long(30))),
      list(role = "user", content = paste("go on", i, fx_long(30)))))
  }
  tr
}

test_that("hr_context_replay() counts and prices the summary requests a strategy makes", {
  tr <- fx_replay_run()
  before <- length(tr$steps)
  s <- fx_summariser("Short summary of the work.")
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  rp <- hr_context_replay(tr, "clear_then_summary", budget = 1500, keep = 0.3, recent = 2,
                          client = s$client, prices = prices)
  sm <- attr(rp, "summary")
  expect_gt(s$seen$n, 0L)
  # Every call the mock answered is in the result.
  expect_identical(as.integer(sm$summary_requests), s$seen$n)
  expect_identical(as.integer(sum(rp$summary_requests)), s$seen$n)
  expect_gt(sm$summary_tokens, 0)
  expect_identical(sm$request_tokens, sum(rp$tokens))
  expect_identical(sm$total_tokens, sum(rp$tokens) + sum(rp$summary_tokens))
  # A summary request is made at a step that compacted.
  expect_true(all(rp$compacted[rp$summary_requests > 0]))
  # Priced: prompt at the input price, reply at the output price, on top of
  # the cache simulation of the replayed requests.
  out_tokens <- s$seen$n * sum(hr_count_tokens("Short summary of the work.", model = NULL))
  expect_equal(sm$summary_output_tokens, out_tokens)
  expect_equal(sm$summary_usd, (sm$summary_tokens * 3 + out_tokens * 15) / 1e6)
  expect_equal(sm$usd, attr(attr(rp, "cache"), "summary")$total_usd + sm$summary_usd)
  # The recorded trace is not written to.
  expect_identical(length(tr$steps), before)
  # The reply length to assume is the caller's to set.
  s2 <- fx_summariser("Short summary of the work.")
  rp2 <- hr_context_replay(tr, "clear_then_summary", budget = 1500, keep = 0.3, recent = 2,
                           client = s2$client, prices = prices, summary_output_tokens = 300)
  sm2 <- attr(rp2, "summary")
  expect_equal(sm2$summary_output_tokens, 300 * sm2$summary_requests)
  expect_equal(sm2$summary_usd, (sm2$summary_tokens * 3 + sm2$summary_output_tokens * 15) / 1e6)
  expect_gt(sm2$usd, sm$usd)
  expect_error(hr_context_replay(tr, "none", budget = 1500, summary_output_tokens = -1),
               class = "gr_bad_setting")
})

test_that("a strategy that makes no requests of its own is costed as before", {
  tr <- fx_replay_run()
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 1500, prices = prices)
  sm <- attr(rp, "summary")
  expect_identical(sm$summary_requests, 0L)
  expect_identical(sm$total_tokens, sum(rp$tokens))
  expect_identical(sm$summary_usd, 0)
  expect_identical(sm$usd, attr(attr(rp, "cache"), "summary")$total_usd)
  expect_true(is.na(attr(hr_context_replay(tr, "none", budget = 1500), "summary")$summary_usd))
})

test_that("hr_context_compare() shows the summary requests of each strategy", {
  tr <- fx_replay_run()
  s <- fx_summariser("Short summary of the work.")
  cmp <- hr_context_compare(tr, c("none", "clear_then_summary"), budget = 1500, keep = 0.3,
                            recent = 2, client = s$client)
  expect_identical(names(cmp), c("strategy", "total_tokens", "compactions", "plant_survival",
                                 "usd", "summary_requests", "summary_tokens"))
  expect_identical(as.integer(cmp$summary_requests), c(0L, s$seen$n))
  expect_gt(cmp$summary_tokens[2], 0)
  rp <- hr_context_replay(tr, "clear_then_summary", budget = 1500, keep = 0.3, recent = 2,
                          client = fx_summariser("Short summary of the work.")$client)
  expect_identical(cmp$total_tokens[2], sum(rp$tokens) + sum(rp$summary_tokens))
})

test_that("a replay stops when a session cap refuses the strategy's own requests", {
  tr <- fx_replay_run(10)
  run <- function() {
    s <- fx_summariser("Short summary of the work.")
    rp <- hr_context_replay(tr, "clear_then_summary", budget = 1500, keep = 0.3, recent = 2,
                            client = s$client)
    list(rp = rp, n = s$seen$n)
  }
  # Under the default caps every summary request is made.
  free <- run()
  expect_gt(free$n, 1L)
  expect_identical(as.integer(attr(free$rp, "summary")$summary_requests), free$n)
  old <- hr_options(max_calls = 1L)
  on.exit(hr_options(old), add = TRUE)
  # With one call allowed the second summary request is refused: the replay
  # says so instead of costing a strategy that stopped compacting.
  err <- expect_error(run(), class = "gr_bad_setting")
  expect_match(conditionMessage(err), "session cap (calls)", fixed = TRUE)
  expect_match(conditionMessage(err), "hr_options()", fixed = TRUE)
  # A strategy that makes no requests of its own is not held to the cap.
  expect_identical(nrow(hr_context_replay(tr, "clear_tool_outputs", budget = 1500)), 10L)
  # The caps are as they were afterwards, and the replay runs again.
  hr_options(old)
  expect_identical(run()$n, free$n)
})
