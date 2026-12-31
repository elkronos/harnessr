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
                                 "usd", "summary_requests", "summary_tokens"))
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

# A run recorded the way the agent loop records one: the strategy is applied
# before each request with the run's trace and client, so a strategy that
# writes summaries leaves its own requests (label "context.summary") on the
# trace among the loop's.
replay_loop_run <- function(strategy, n = 6L, lines = 150L, budget = 3000) {
  tr <- hr_trace()
  cl <- hr_mock_client("Summary text.")
  long <- strrep("output line\n", lines)
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = "Fix f. The id is KEY-7."))
  for (i in seq_len(n)) {
    packed <- hr_context_apply(strategy, msgs, budget = budget, trigger = 0.7, keep = 0.3,
                               recent = 2, client = cl, trace = tr)
    if (isTRUE(packed$changed)) msgs <- packed$messages
    invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
    id <- paste0("c", i)
    msgs <- c(msgs, list(
      list(role = "assistant", content = paste("thinking", i, long),
           tool_calls = list(list(id = id, name = "view", arguments = "{}"))),
      list(role = "tool", tool_call_id = id, content = paste("result", i, long))))
  }
  tr
}

test_that("the recorded run's own summary requests are not replayed as history", {
  tr <- replay_loop_run("clear_then_summary")
  req <- hr_trace_requests(tr)
  # The run did summarise: its trace holds requests that are not the loop's.
  expect_true("context.summary" %in% req$label)
  loop <- req[grepl("^agent\\.step\\.", req$label), ]
  expect_identical(nrow(loop), 6L)
  rp <- hr_context_replay(tr, "none", budget = 3000)
  expect_identical(nrow(rp), 6L)
  expect_identical(rp$step, loop$step)
  expect_identical(attr(rp, "summary")$skipped, nrow(req) - 6L)
  # The summariser's prompt (its instruction and the folded transcript) is
  # in no replayed request.
  rp2 <- hr_context_replay(tr, "none", budget = 3000,
                           plant = c(instr = "Summarise this part of a coding session",
                                     folded = "ASSISTANT: thinking 1"))
  expect_false(any(rp2$plant_instr))
  expect_false(any(rp2$plant_folded))
  # The history is the one the run grew: the same run recorded with no
  # strategy replays to the same sizes.
  plain <- hr_context_replay(replay_loop_run("none"), "none", budget = 3000)
  expect_identical(rp$tokens, plain$tokens)
  expect_identical(rp$messages, plain$messages)
  # The cache simulation prices the same requests.
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  expect_identical(nrow(attr(hr_context_replay(tr, "none", budget = 3000, prices = prices),
                             "cache")), 6L)
})

test_that("`labels` chooses the requests to replay", {
  tr <- replay_loop_run("clear_then_summary")
  n_all <- nrow(hr_trace_requests(tr))
  # Every request, as recorded, when asked for.
  all <- hr_context_replay(tr, "none", budget = 3000, labels = ".")
  expect_identical(nrow(all), n_all)
  expect_identical(attr(all, "summary")$skipped, 0L)
  one <- hr_context_replay(tr, "none", budget = 3000, labels = "^agent\\.step\\.[12]$")
  expect_identical(nrow(one), 2L)
  expect_error(hr_context_replay(tr, "none", budget = 3000, labels = "^nothing$"),
               "no request", class = "gr_bad_setting")
  expect_error(hr_context_replay(tr, "none", budget = 3000, labels = c("a", "b")),
               class = "gr_bad_setting")
  expect_error(hr_context_replay(tr, "none", budget = 3000, labels = "("),
               class = "gr_bad_setting")
  # hr_context_compare() passes it on.
  cmp <- hr_context_compare(tr, c("none", "clear_tool_outputs"), budget = 3000)
  cmp_all <- hr_context_compare(tr, "none", budget = 3000, labels = ".")
  expect_lt(cmp$total_tokens[1], cmp_all$total_tokens)
})

test_that("a trace with other labels replays every request but the summariser's", {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  msgs <- list(list(role = "user", content = "First."))
  invisible(hr_call(cl, msgs, trace = tr, label = "q1"))
  invisible(hr_call(cl, list(list(role = "system", content = "Summarise."),
                             list(role = "user", content = "USER: First.")),
                    trace = tr, label = "context.summary"))
  msgs <- c(msgs, list(list(role = "assistant", content = "ok"),
                       list(role = "user", content = "Second.")))
  invisible(hr_call(cl, msgs, trace = tr, label = "q2"))
  rp <- hr_context_replay(tr, "none", budget = 1e6)
  expect_identical(nrow(rp), 2L)
  expect_identical(rp$messages, c(1L, 3L))
  expect_identical(attr(rp, "summary")$skipped, 1L)
})

test_that("a conversation's summariser requests are left out by default", {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  msgs <- list(list(role = "user", content = "First."))
  invisible(hr_call(cl, msgs, trace = tr, label = "conversation"))
  # hr_conversation() records its summariser's requests as "<label>.summarise".
  invisible(hr_call(cl, list(list(role = "system", content = "Summarise the turns."),
                             list(role = "user", content = "USER: First.")),
                    trace = tr, label = "conversation.summarise"))
  msgs <- c(msgs, list(list(role = "assistant", content = "ok"),
                       list(role = "user", content = "Second.")))
  invisible(hr_call(cl, msgs, trace = tr, label = "conversation"))
  # A label that only contains the ending is history.
  msgs <- c(msgs, list(list(role = "assistant", content = "ok"),
                       list(role = "user", content = "Third.")))
  invisible(hr_call(cl, msgs, trace = tr, label = "conversation.summarise.check"))
  rp <- hr_context_replay(tr, "none", budget = 1e6, plant = c(instr = "Summarise the turns."))
  expect_identical(nrow(rp), 3L)
  expect_identical(rp$messages, c(1L, 3L, 5L))
  expect_identical(attr(rp, "summary")$skipped, 1L)
  expect_false(any(rp$plant_instr))
  # The summariser's request is still replayed when `labels` names it.
  expect_identical(nrow(hr_context_replay(tr, "none", budget = 1e6, labels = ".*")), 4L)
  expect_identical(nrow(hr_context_replay(tr, "none", budget = 1e6,
                                          labels = "\\.summarise$")), 1L)
})

test_that("a trace of summary requests only is refused, and the message says why", {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  side <- list(list(role = "system", content = "Summarise."),
               list(role = "user", content = "USER: First."))
  invisible(hr_call(cl, side, trace = tr, label = "context.summary"))
  invisible(hr_call(cl, side, trace = tr, label = "chat.summarise"))
  err <- tryCatch(hr_context_replay(tr, "none", budget = 1e6), error = function(e) e)
  expect_s3_class(err, "gr_bad_setting")
  # The caller gave no `labels`, so the message does not blame it.
  expect_match(conditionMessage(err), "only summary requests")
  expect_no_match(conditionMessage(err), "`labels` matches no request", fixed = TRUE)
  expect_match(conditionMessage(err), "chat.summarise", fixed = TRUE)
  # With `labels` given and matching nothing, the message names `labels`.
  expect_error(hr_context_replay(tr, "none", budget = 1e6, labels = "^q"),
               "`labels` matches no request", class = "gr_bad_setting")
  # Named on purpose, they replay.
  expect_identical(nrow(hr_context_replay(tr, "none", budget = 1e6, labels = "summar")), 2L)
})

test_that("`.*` replays every request, labelled or not; `.` only the labelled ones", {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  msgs <- list(list(role = "user", content = "First."))
  for (lab in c("q1", "drop", "")) {
    invisible(hr_call(cl, msgs, trace = tr, label = lab))
    msgs <- c(msgs, list(list(role = "assistant", content = "ok"),
                         list(role = "user", content = paste("After", lab))))
  }
  # One request with no label at all, as a hand-built or foreign trace has.
  at <- which(vapply(tr$steps, function(s) identical(s$label, "drop"), logical(1)))
  tr$steps[[at]]$label <- NULL
  expect_identical(is.na(hr_trace_requests(tr)$label) | !nzchar(hr_trace_requests(tr)$label),
                   c(FALSE, TRUE, TRUE))
  every <- hr_context_replay(tr, "none", budget = 1e6, labels = ".*")
  expect_identical(nrow(every), 3L)
  expect_identical(attr(every, "summary")$skipped, 0L)
  # The default keeps unlabelled requests too.
  expect_identical(nrow(hr_context_replay(tr, "none", budget = 1e6)), 3L)
  labelled <- hr_context_replay(tr, "none", budget = 1e6, labels = ".")
  expect_identical(nrow(labelled), 1L)
  expect_identical(attr(labelled, "summary")$skipped, 2L)
})

test_that("priced replay uses the cache assumptions supplied by the caller", {
  tr <- replay_run()
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  opts <- list(ttl_s = 3600, min_prefix = 512, tool_tokens = 100)
  rp <- hr_context_replay(tr, "none", budget = 3000, prices = prices, cache_options = opts)
  expect_equal(attr(attr(rp, "cache"), "summary")[names(opts)], opts)
  expect_error(hr_context_replay(tr, "none", 3000, prices = prices,
                                 cache_options = list(unknown = 1)), class = "gr_bad_setting")
})

test_that("the ledger proposals of a conversation are not history", {
  cl <- hr_mock_client(function(m, p) {
    if (grepl("ledger", m[[1]]$content, ignore.case = TRUE)) "{\"deltas\": []}" else "Noted."
  })
  conv <- hr_conversation(cl, ledger = TRUE, ledger_propose = TRUE)
  hr_say(conv, "First question.")
  hr_say(conv, "Second question.")
  labels <- hr_trace_requests(conv$trace)$label
  expect_identical(sum(endsWith(labels, ".ledger_propose")), 2L)
  rp <- hr_context_replay(conv$trace, "none", budget = 3000)
  expect_identical(nrow(rp), 2L)
  expect_identical(attr(rp, "summary")$skipped, 2L)
  # Two turns and a reply, and nothing of the proposals' own prompts.
  expect_identical(rp$messages, c(1L, 3L))
  expect_identical(nrow(hr_context_replay(conv$trace, "none", budget = 3000, labels = "ledger_propose$")), 2L)
})

test_that("what a conversation writes when it condenses is not counted beside what it replaced", {
  cl <- hr_mock_client(function(m, p) "ok")
  masked <- hr_conversation(cl, condense = "mask", budget = 400, mask_recent = 0)
  hr_say(masked, "A first question about the build.")
  hr_add_turn(masked, strrep("tool output ", 300), origin = "tool")
  # The newest question goes out with the long result still beside it.
  suppressWarnings(for (i in 1:3) hr_say(masked, paste("Question", i)))
  sent <- unlist(lapply(hr_trace_requests(masked$trace)$prompt, function(p) vapply(p, `[[`, "", "content")))
  expect_true(any(startsWith(sent, "[turn ")))
  rp <- hr_context_replay(masked$trace, "none", budget = 1e6)
  # Every turn but the last reply, which no request sent.
  expect_identical(max(rp$messages), nrow(as.data.frame(masked)) - 1L)

  # The forms are those the conversation's own functions write.
  turn <- list(id = 7L, origin = "tool", text = "A \"quoted\" title\nmore")
  forms <- list(harnessr:::mask_stub(turn, 1200),
                harnessr:::summary_message(3:5, "They agreed."),
                harnessr:::summary_message(c(2, 4), "They agreed."),
                harnessr:::summary_message(4, "They agreed."),
                harnessr:::restart_message(list(through = 4L, quotes = list(), left_out = integer(0)), list(), list()))
  said <- c("[turn 7 omitted: we should talk about it]", "[Summary of turns", "[turn 3] is where it broke",
            "This conversation was restarted after turn 4, I think.", "Decisions ledger: please write one.")
  is_own <- function(x, first = FALSE) harnessr:::ctx_replay_is_artifact(list(role = "user", content = x), first)
  for (x in forms) {
    expect_true(is_own(x), info = x)
    expect_false(is_own(x, first = TRUE), info = x)
  }
  for (x in said) expect_false(is_own(x), info = x)
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Use base R.")
  hr_ledger_add(conv, "Base R only.", turns = 1L)
  hr_say(conv, "Go on.")
  hr_ledger_add(conv, "Tests first.", turns = 1L)
  hr_say(conv, "And now?")
  expect_identical(hr_context_replay(conv$trace, "none", budget = 1e6)$messages, c(1L, 3L, 5L))
})

test_that("a person's first message that opens like a summary or a stub is history", {
  replayed <- function(task, system = TRUE) {
    tr <- hr_trace()
    msgs <- c(if (system) list(list(role = "system", content = "You fix bugs.")),
              list(list(role = "user", content = task)))
    hr_call(hr_mock_client("ok"), msgs, trace = tr, label = "agent.step.1")
    hr_context_replay(tr, "none", budget = 3000, plant = c(key = "KEY-7"))
  }
  for (task in c("Summary of earlier work: parser done. Now fix the lexer KEY-7.",
                 "[Tool output cleared too early in f(). Fix KEY-7.")) {
    for (system in c(TRUE, FALSE)) {
      rp <- replayed(task, system)
      expect_identical(rp$messages, 1L + system)
      expect_true(attr(rp, "summary")$plants$survived)
    }
  }
  # In a later prompt a summary the run wrote is still left out.
  said <- function(...) lapply(list(...), function(x) list(role = "user", content = x))
  new <- harnessr:::ctx_replay_new_messages(list(said("Fix f."), said("Summary of earlier work:\nf fixed.", "Go on.")))
  expect_identical(vapply(new[[2]], `[[`, "", "content"), "Go on.")
})

test_that("a message whose words were said before a compaction is still history", {
  # Six steps, compacted once at the fourth, with the summary the strategy writes.
  run <- function(user, reply, kept = 1L) {
    tr <- hr_trace()
    msgs <- list(list(role = "system", content = "You fix bugs."), list(role = "user", content = "Fix f."))
    for (i in 1:6) {
      if (i == 4L) {
        msgs <- c(msgs[1], list(list(role = "user", content = "Summary of earlier work:\nf found.")),
                  utils::tail(msgs, kept))
      }
      hr_call(hr_mock_client(reply(i)), msgs, trace = tr, label = paste0("agent.step.", i))
      msgs <- c(msgs, list(list(role = "assistant", content = reply(i)), list(role = "user", content = user(i))))
    }
    hr_context_replay(tr, "none", budget = 1e6)$messages
  }
  numbered <- function(x) function(i) paste(x, i)
  same <- function(x) function(i) x
  for (kept in 1:3) {
    want <- run(numbered("Continue"), numbered("Reply"), kept)
    # With one kept, the reply before it was in no prompt.
    expect_identical(want, if (kept == 1L) c(2L, 4L, 6L, 7L, 9L, 11L) else seq(2L, 12L, 2L))
    expect_identical(run(same("Continue."), numbered("Reply"), kept), want)
    expect_identical(run(same("Continue."), same("ok"), kept), want)
  }
})

test_that("words said again are found by their place where no reply was recorded", {
  said <- function(...) lapply(list(...), function(x) list(role = "user", content = x))
  added <- function(...) lapply(harnessr:::ctx_replay_new_messages(list(...)), vapply, `[[`, "", "content")
  first <- said("Fix f.", "a", "Go on.", "b", "Go on.")
  expect_identical(added(first, said("Fix f.", "Summary of earlier work:\nx", "b", "Go on.", "c", "Go on."))[[2]],
                   c("c", "Go on."))
  # A prompt sent again, a shorter one, and one of another conversation in the trace add nothing twice.
  expect_identical(added(first, first, first[1:3], said("Other."), c(first, said("d", "a"))),
                   list(c("Fix f.", "a", "Go on.", "b", "Go on."), character(0), character(0), "Other.", c("d", "a")))
})
