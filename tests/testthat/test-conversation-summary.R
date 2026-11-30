# test-conversation-summary.R: hr_conversation(condense = "summary") and
# "mask_then_summary". Past the trigger share of the budget, segments of old
# turns are replaced by summaries a separate summariser writes, oldest first,
# until the history is at or under the keep share. Pinned and protected turns
# are never sent to the summariser; summaries are cached by their request,
# held between changes, recorded in the trace and dropped by hr_unmask().

sum_echo <- function() {
  hr_mock_client(function(messages, params) sprintf("ok %d", length(messages)))
}

# A summariser that answers "S<k>" to its k-th request and records them.
sum_writer <- function() {
  n <- 0L
  hr_mock_client(function(messages, params) {
    n <<- n + 1L
    paste0("S", n)
  })
}

# A refetchable turn of about 100 tokens on the mock model.
sum_big <- function(label = "Log") paste0(label, ": ", strrep("all rows passed; ", 24))

sum_contents <- function(call) vapply(call$messages, `[[`, "", "content")

sum_steps <- function(conv, label = "conversation.summary") {
  Filter(function(s) identical(s$label, label), conv$trace$steps)
}

sum_msg <- function(ids, text) harnessr:::summary_message(ids, text)

test_that("past the trigger the oldest segment goes out as one summary that names its turns", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, system = "Rules.", condense = "summary", budget = 250,
                          summary_recent = 0, summary_keep = 0.7, summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  # Below the trigger nothing is summarised and the summariser is not asked.
  expect_identical(sum_contents(cl$calls()[[1]])[2], sum_big())
  expect_length(sw$calls(), 0L)
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  sent <- sum_contents(cl$calls()[[2]])
  expect_identical(sent[2], sum_msg(1L, "S1"))
  expect_match(sent[2], "^\\[Summary of turn 1, written by a summariser\\.")
  expect_identical(cl$calls()[[2]]$messages[[2]]$role, "user")
  expect_identical(sent[-2], c("Rules.", "Read the log.", "ok 3", sum_big("Second log"),
                               "And this one?"))
  # The summariser saw the fixed prompt and the one turn, under its id.
  sm <- sw$calls()[[1]]$messages
  expect_identical(sm[[1]]$role, "system")
  expect_identical(sm[[1]]$content, harnessr:::.hr_summary_prompt)
  expect_identical(sm[[2]]$content, paste0("[turn 1, from a tool]\n", sum_big()))
  # The history is stored whole.
  d <- as.data.frame(conv)
  expect_identical(d$summarised, c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))
  expect_false(any(d$masked))
  expect_identical(hr_turn(conv, 1), sum_big())
  expect_identical(d$sent, c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE))
  # The trace has the summary request and the step that applied it.
  det <- sum_steps(conv)[[1]]$detail
  expect_identical(det$turns, 1L)
  expect_identical(det$summary, 1L)
  expect_identical(det$epoch, 1L)
  expect_false(det$cached)
  expect_identical(det$tokens_before - det$tokens_saved, det$tokens_after)
  expect_identical(conv$last_tokens, det$tokens_after)
  expect_identical(conv$epoch, 1L)
  labels <- vapply(conv$trace$steps, `[[`, "", "label")
  expect_identical(labels, c("conversation", "conversation.summarise", "conversation",
                             "conversation.summary"))
})

test_that("a segment is the run of turns between kept turns, cut by summary_segment", {
  run <- function(segment = NULL) {
    cl <- sum_echo()
    sw <- sum_writer()
    conv <- hr_conversation(cl, condense = "summary", budget = 500, summary_recent = 0,
                            summary_keep = 0.3, summary_client = sw,
                            summary_segment = segment)
    for (i in 1:3) hr_add_turn(conv, sum_big(paste("Log", i)), origin = "tool")
    hr_say(conv, "First.")
    hr_add_turn(conv, sum_big("Log 4"), origin = "tool")
    hr_say(conv, "Second.")
    list(cl = cl, sw = sw, conv = conv)
  }
  r <- run()
  # Turns 1 to 3 are one run before the pinned turn 4; one summary stands
  # for all three, and turn 6 is in the newest batch.
  expect_length(r$sw$calls(), 1L)
  expect_match(r$sw$calls()[[1]]$messages[[2]]$content,
               "^\\[turn 1, from a tool\\].*\\[turn 2, from a tool\\].*\\[turn 3, from a tool\\]")
  expect_identical(sum_contents(r$cl$calls()[[2]])[1], sum_msg(1:3, "S1"))
  expect_identical(sum_steps(r$conv)[[1]]$detail$turns, 1:3)
  expect_length(r$cl$calls()[[2]]$messages, 5L)
  # With summary_segment = 2 the run is cut in two, oldest first.
  r2 <- run(2)
  expect_length(r2$sw$calls(), 2L)
  expect_identical(lapply(sum_steps(r2$conv), function(s) s$detail$turns), list(1:2, 3L))
  expect_identical(sum_contents(r2$cl$calls()[[2]])[1:2],
                   c(sum_msg(1:2, "S1"), sum_msg(3L, "S2")))
  # Both summaries came in one request, so one epoch.
  expect_identical(vapply(sum_steps(r2$conv), function(s) s$detail$epoch, 1L), c(1L, 1L))
})

test_that("summarising stops once the history is at or under the keep share", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 360, summary_recent = 0,
                          summary_keep = 0.6, summary_client = sw, summary_segment = 1)
  for (i in 1:3) hr_add_turn(conv, sum_big(paste("Log", i)), origin = "tool")
  hr_say(conv, "First.")
  hr_say(conv, "Second.")
  # One summary is not enough to reach 60% of 360; two are, and the third
  # log stays whole.
  expect_length(sw$calls(), 2L)
  expect_identical(lapply(sum_steps(conv), function(s) s$detail$turns), list(1L, 2L))
  expect_gt(sum_steps(conv)[[1]]$detail$tokens_after, 216)
  expect_lte(sum_steps(conv)[[2]]$detail$tokens_after, 216)
  expect_identical(as.data.frame(conv)$summarised[1:3], c(TRUE, TRUE, FALSE))
})

test_that("the separate summariser's model is in the trace and prices its requests", {
  hr_register_model("conv-summ-model", context_window = 8000L, max_output = 1000L,
                    input_usd = 3, output_usd = 9)
  cl <- sum_echo()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_model = "conv-summ-model")
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  # With no summary_client, the conversation's client writes the summary
  # under summary_model.
  tr <- as.data.frame(conv$trace)
  expect_identical(tr$model, c("mock-model", "conv-summ-model", "mock-model"))
  expect_identical(cl$calls()[[2]]$params$model, "conv-summ-model")
  expect_identical(conv$trace$steps[[2]]$label, "conversation.summarise")
  expect_equal(tr$usd[2], (tr$tokens_in[2] * 3 + tr$tokens_out[2] * 9) / 1e6)
  expect_gt(tr$usd[2], 0)
  expect_identical(sum_steps(conv)[[1]]$detail$model, "conv-summ-model")
  expect_output(print(conv), "summarise above 85% of 250 tokens, down to 50%, with conv-summ-model")
  # A summary_client of its own, with its effort and output cap.
  hr_register_model("conv-summ-reason", context_window = 8000L, max_output = 1000L,
                    reasoning = TRUE)
  seen <- list()
  sc <- hr_mock_client(function(messages, params) {
    seen[[length(seen) + 1L]] <<- params
    "S"
  })
  conv2 <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                           summary_client = sc, summary_model = "conv-summ-reason",
                           summary_effort = "low", summary_max_output = 77)
  hr_add_turn(conv2, sum_big(), origin = "tool")
  hr_say(conv2, "Read the log.")
  hr_add_turn(conv2, sum_big("Second log"), origin = "tool")
  hr_say(conv2, "And this one?")
  expect_length(seen, 1L)
  expect_identical(seen[[1]]$effort, "low")
  expect_identical(seen[[1]]$max_output, 77L)
  expect_identical(as.data.frame(conv2$trace)$model[2], "conv-summ-reason")
})

test_that("pinned turns and the system prompt are never sent to the summariser", {
  cl <- sum_echo()
  sw <- hr_script_client(list(
    list(reply = "S", expect = c("[turn 2, from the assistant]", "[turn 3, from a tool]"),
         absent = c("Rules.", "Keep every figure in euros.", "Read the log."))))
  conv <- hr_conversation(cl, system = "Rules.", condense = "summary", budget = 260,
                          summary_recent = 0, summary_client = sw,
                          summary_tags = c("refetchable", "verbatim"))
  hr_say(conv, "Keep every figure in euros.")
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  expect_identical(sw$remaining(), 0L)
  # The pinned turns went out whole; the summary covers the reply and the
  # log between turns 1 and 4.
  sent <- sum_contents(cl$calls()[[3]])
  expect_identical(sent[1:2], c("Rules.", "Keep every figure in euros."))
  expect_identical(sent[3], sum_msg(2:3, "S"))
  expect_identical(sent[4], "Read the log.")
  expect_identical(sum_steps(conv)[[1]]$detail$turns, 2:3)
  # Even a pinned tool turn stays out of every summary.
  cl2 <- sum_echo()
  sw2 <- sum_writer()
  conv2 <- hr_conversation(cl2, condense = "summary", budget = 250, summary_recent = 0,
                           summary_client = sw2)
  hr_add_turn(conv2, sum_big(), origin = "tool", tag = "pinned")
  hr_say(conv2, "Read the log.")
  hr_say(conv2, "Next.")
  expect_length(sw2$calls(), 0L)
  expect_identical(sum_contents(cl2$calls()[[2]])[1], sum_big())
})

test_that("verbatim turns are summarised only when summary_tags allows it", {
  long_reply <- function() {
    hr_mock_client(function(messages, params) paste("Reply:", strrep("figure 4.2; ", 40)))
  }
  run <- function(tags) {
    cl <- long_reply()
    sw <- sum_writer()
    conv <- hr_conversation(cl, condense = "summary", budget = 560, summary_recent = 0,
                            summary_client = sw, summary_tags = tags)
    hr_say(conv, "First.")
    hr_say(conv, "Second.")
    hr_say(conv, "Third.")
    list(cl = cl, sw = sw, conv = conv)
  }
  r <- run("refetchable")
  expect_length(r$sw$calls(), 0L)
  expect_false(any(as.data.frame(r$conv)$summarised))
  r2 <- run(c("refetchable", "verbatim"))
  # The newest reply is in the newest batch, so only the first is folded.
  expect_length(r2$sw$calls(), 1L)
  expect_identical(sum_steps(r2$conv)[[1]]$detail$turns, 2L)
  expect_match(r2$sw$calls()[[1]]$messages[[2]]$content, "^\\[turn 2, from the assistant\\]")
  expect_identical(as.data.frame(r2$conv)$summarised, c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE))
})

test_that("a summary is cached by its request, so a segment is summarised once", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  expect_length(sw$calls(), 1L)
  # Dropping the summary sends turn 1 whole in the next request; turn 4 is
  # summarised in its place.
  expect_identical(hr_unmask(conv, 1), 1L)
  drop <- sum_steps(conv, "conversation.summary_drop")[[1]]$detail
  expect_identical(drop$turns, 1L)
  expect_identical(drop$summaries, 1L)
  expect_identical(drop$how, "caller")
  hr_say(conv, "Third.")
  expect_identical(sum_contents(cl$calls()[[3]])[1], sum_big())
  expect_identical(sum_steps(conv)[[2]]$detail$turns, 4L)
  expect_length(sw$calls(), 2L)
  # Dropping that one too sends turn 4 whole, and turn 1 is summarised
  # again from the cache, with no request.
  hr_unmask(conv, 4)
  hr_say(conv, "Fourth.")
  steps <- sum_steps(conv)
  expect_length(steps, 3L)
  expect_identical(steps[[3]]$detail$turns, 1L)
  expect_true(steps[[3]]$detail$cached)
  expect_length(sw$calls(), 2L)
  sent <- sum_contents(cl$calls()[[4]])
  expect_identical(sent[1], sum_msg(1L, "S1"))
  expect_identical(sent[4], sum_big("Second log"))
})

test_that("naming a summarised turn drops its summary", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  hr_say(conv, "Show turn 1 again.")
  expect_identical(sum_contents(cl$calls()[[3]])[1], sum_big())
  drop <- sum_steps(conv, "conversation.summary_drop")[[1]]$detail
  expect_identical(drop$how, "reference")
  expect_false(as.data.frame(conv)$summarised[1])
})

test_that("a turn the new user turn names is kept out of a summary in that request", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  # This request is the first past the trigger, and turn 1 was never
  # summarised, so only the name keeps it whole.
  hr_say(conv, "Compare it with turn 1.")
  expect_identical(sum_contents(cl$calls()[[2]])[1], sum_big())
  expect_length(sw$calls(), 0L)
  expect_false(as.data.frame(conv)$summarised[1])
})

test_that("turns never sent whole again are summarised before dropped ones", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  hr_unmask(conv, 1)
  hr_say(conv, "Third.")
  hr_unmask(conv, 4)
  hr_add_turn(conv, sum_big("Third log"), origin = "tool")
  # Turn 4 is held whole for this request and turn 9 is in the newest batch,
  # so the history stays over the budget.
  expect_warning(hr_say(conv, "Fourth."), class = "hr_conversation_unfit")
  hr_say(conv, "Fifth.")
  # In the fifth request turn 4 (dropped once) and turn 9 (never summarised)
  # may both be summarised: turn 9 goes first.
  steps <- sum_steps(conv)
  turns <- vapply(steps, function(s) paste(s$detail$turns, collapse = ","), "")
  expect_identical(turns, c("1", "4", "1", "9", "4"))
  expect_identical(steps[[4]]$detail$epoch, steps[[5]]$detail$epoch)
})

test_that("summaries hold between changes, so each request starts with the one before", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  hr_say(conv, "Third.")
  m2 <- cl$calls()[[2]]$messages
  m3 <- cl$calls()[[3]]$messages
  expect_identical(m3[seq_along(m2)], m2)
  expect_length(sum_steps(conv), 1L)
  expect_identical(conv$epoch, 1L)
})

test_that("a failed summary request leaves the history unsummarised and usable", {
  cl <- sum_echo()
  sw <- hr_script_client(list(list(status = 500L), "S"),
                         fallback = function(messages, params) "S")
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  res <- hr_say(conv, "And this one?")
  expect_true(res$ok)
  expect_identical(sum_contents(cl$calls()[[2]])[1], sum_big())
  expect_false(any(as.data.frame(conv)$summarised))
  expect_length(sum_steps(conv), 0L)
  failed <- sum_steps(conv, "conversation.summary_failed")
  expect_length(failed, 1L)
  expect_identical(failed[[1]]$detail$turns, 1L)
  expect_match(failed[[1]]$detail$reason, "^the request failed")
  expect_identical(conv$epoch, 0L)
  # The next request asks again, and the summary is used.
  hr_say(conv, "Third.")
  expect_gte(length(sw$calls()), 2L)
  expect_identical(sum_contents(cl$calls()[[3]])[1], sum_msg(1L, "S"))
  expect_true(as.data.frame(conv)$summarised[1])
  # An empty summary and one cut off at its cap give no summary either.
  for (case in list(list(reply = " \n ", mode = NULL,
                         why = "^the request failed: empty completion$"),
                    list(reply = "cut", mode = "at_cap",
                         why = "^the summary was cut off at the output cap$"))) {
    cl2 <- sum_echo()
    sc <- hr_mock_client(function(messages, params) case$reply, mode = case$mode)
    conv2 <- hr_conversation(cl2, condense = "summary", budget = 250, summary_recent = 0,
                             summary_client = sc)
    hr_add_turn(conv2, sum_big(), origin = "tool")
    hr_say(conv2, "Read the log.")
    hr_add_turn(conv2, sum_big("Second log"), origin = "tool")
    hr_say(conv2, "And this one?")
    expect_false(any(as.data.frame(conv2)$summarised))
    expect_match(sum_steps(conv2, "conversation.summary_failed")[[1]]$detail$reason, case$why)
  }
})

test_that("after a failed summary no more segments are summarised for that request", {
  cl <- sum_echo()
  bad <- hr_mock_client(function(messages, params) " ")
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_segment = 1, summary_client = bad)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "Read the logs.")
  hr_say(conv, "Again.")
  # Two segments of one turn each may be summarised; the first fails, and
  # the second is not tried.
  expect_length(bad$calls(), 1L)
  expect_length(sum_steps(conv, "conversation.summary_failed"), 1L)
  expect_false(any(as.data.frame(conv)$summarised))
})

test_that("a summary the governor refuses leaves the history unsummarised", {
  hr_register_model("conv-summ-barred", context_window = 8000L, max_output = 1000L,
                    input_usd = 1, output_usd = 1)
  cl <- sum_echo()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_model = "conv-summ-barred",
                          governor = hr_governor(allowed_models = "mock-model"))
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  res <- hr_say(conv, "And this one?")
  expect_true(res$ok)
  # The refused request never reached the client.
  expect_length(cl$calls(), 2L)
  expect_identical(sum_contents(cl$calls()[[2]])[1], sum_big())
  expect_match(sum_steps(conv, "conversation.summary_failed")[[1]]$detail$reason,
               "^the governor refused the request")
  expect_false(any(as.data.frame(conv)$summarised))
})

test_that("a summary counts once its request gets a reply, and a retry uses the cache", {
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    if (n == 2L) stop("network down")
    sprintf("ok %d", length(messages))
  })
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  res <- hr_say(conv, "And this one?")
  expect_false(res$ok)
  expect_false(any(as.data.frame(conv)$summarised))
  expect_length(sum_steps(conv), 0L)
  expect_identical(conv$epoch, 0L)
  expect_length(sw$calls(), 1L)
  res <- hr_say(conv, "And this one?")
  expect_true(res$ok)
  expect_length(sw$calls(), 1L)
  expect_true(sum_steps(conv)[[1]]$detail$cached)
  expect_identical(as.data.frame(conv)$summarised[1], TRUE)
})

test_that("a summary no shorter than its turns is not used", {
  cl <- sum_echo()
  sc <- hr_mock_client(function(messages, params) paste(rep("long summary", 200), collapse = " "))
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sc)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  expect_length(sc$calls(), 1L)
  expect_false(any(as.data.frame(conv)$summarised))
  expect_identical(sum_contents(cl$calls()[[2]])[1], sum_big())
})

test_that("mask_then_summary masks first and summarises only what is still over", {
  long_reply <- hr_mock_client(function(messages, params) paste("Reply:", strrep("figure 4.2; ", 40)))
  sw <- sum_writer()
  conv <- hr_conversation(long_reply, condense = "mask_then_summary", budget = 400,
                          mask_recent = 0, summary_recent = 0, summary_client = sw,
                          summary_tags = "verbatim")
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_say(conv, "Second.")
  hr_say(conv, "Third.")
  d <- as.data.frame(conv)
  # The tool log is masked, not summarised; the replies masking may not
  # take were summarised once masking was not enough.
  expect_true(d$masked[1])
  expect_false(d$summarised[1])
  expect_true(any(d$summarised))
  expect_true(all(d$role[d$summarised] == "assistant"))
  labels <- vapply(conv$trace$steps, `[[`, "", "label")
  expect_true(match("conversation.mask", labels) < match("conversation.summary", labels))
  # Under the summary trigger after masking, no summary is asked for.
  sw2 <- sum_writer()
  conv2 <- hr_conversation(sum_echo(), condense = "mask_then_summary", budget = 250,
                           mask_recent = 0, summary_recent = 0, summary_client = sw2)
  hr_add_turn(conv2, sum_big(), origin = "tool")
  hr_say(conv2, "Read the log.")
  hr_add_turn(conv2, sum_big("Second log"), origin = "tool")
  hr_say(conv2, "And this one?")
  expect_true(as.data.frame(conv2)$masked[1])
  expect_length(sw2$calls(), 0L)
  out <- capture.output(print(conv))
  expect_true(any(grepl("condensing:   mask above 85% of 400 tokens", out, fixed = TRUE)))
  expect_true(any(grepl("condensing:   summarise above 85% of 400 tokens", out, fixed = TRUE)))
  expect_true(any(grepl("summarised: +[0-9]+ turn\\(s\\) in [0-9]+ summar", out)))
})

test_that("mask_then_summary never summarises a masked turn", {
  long_reply <- hr_mock_client(function(messages, params) paste("Reply:", strrep("figure 4.2; ", 40)))
  sw <- sum_writer()
  # Refetchable turns may be summarised here, so only the masked rule keeps
  # the tool log away from the summariser.
  conv <- hr_conversation(long_reply, condense = "mask_then_summary", budget = 400,
                          mask_recent = 0, summary_recent = 0, summary_client = sw,
                          summary_tags = c("refetchable", "verbatim"))
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_say(conv, "Second.")
  hr_say(conv, "Third.")
  d <- as.data.frame(conv)
  expect_true(d$masked[1])
  expect_false(d$summarised[1])
  expect_true(any(d$summarised))
  sent <- unlist(lapply(sw$calls(), sum_contents))
  expect_false(any(grepl("all rows passed", sent, fixed = TRUE)))
})

test_that("a restart drops the summaries of the turns it covers", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  expect_true(as.data.frame(conv)$summarised[1])
  hr_restart(conv)
  expect_false(any(as.data.frame(conv)$summarised))
  expect_length(conv$folds, 0L)
  hr_say(conv, "Next.")
  expect_false(any(grepl("[Summary of", sum_contents(cl$calls()[[3]]), fixed = TRUE)))
})

test_that("a restart the trigger makes drops the summaries of the turns it covers", {
  cl <- sum_echo()
  sw <- hr_mock_client(function(messages, params) "S.")
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sw, restart_trigger = 0.9)
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  expect_length(conv$folds, 1L)
  expect_true(as.data.frame(conv)$summarised[1])
  hr_say(conv, strrep("A long pinned note. ", 27))
  expect_length(conv$restarts, 1L)
  expect_false(any(as.data.frame(conv)$summarised))
  expect_length(conv$folds, 0L)
  expect_true(any(grepl("0 turn(s) in 0 summaries", capture.output(print(conv)), fixed = TRUE)))
})

test_that("as.data.frame() and print() show the summaries", {
  cl <- sum_echo()
  conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_recent = 0,
                          summary_client = sum_writer())
  hr_add_turn(conv, sum_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, sum_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  d <- as.data.frame(conv)
  expect_named(d, c("id", "role", "origin", "tag", "tokens", "sent", "masked", "summarised",
                    "text"))
  out <- capture.output(print(conv))
  expect_true(any(grepl("summarised:   1 turn(s) in 1 summary, epoch 1", out, fixed = TRUE)))
  expect_true(any(grepl("(summarised) Log:", out, fixed = TRUE)))
  expect_false(any(grepl("masked:", out, fixed = TRUE)))
})

test_that("the summary settings are checked", {
  cl <- sum_echo()
  bad <- function(...) expect_error(hr_conversation(cl, ...), class = "gr_bad_setting")
  bad(condense = "summarise")
  bad(summary_model = "")
  bad(summary_client = list())
  bad(summary_effort = NA_character_)
  bad(summary_max_output = 0)
  bad(summary_max_output = 1.5)
  bad(summary_tags = "pinned")
  bad(summary_tags = character(0))
  bad(summary_trigger = 0)
  bad(summary_trigger = 1.2)
  bad(summary_keep = 0.9)
  bad(summary_recent = -1)
  bad(summary_segment = 0)
  expect_error(hr_conversation(cl, summary_tags = "pinned"), "never summarised")
  conv <- hr_conversation(cl, condense = "summary", summary_tags = c("verbatim", "refetchable"),
                          summary_segment = 3)
  expect_identical(conv$summary$tags, c("refetchable", "verbatim"))
  expect_identical(conv$summary$segment, 3L)
})

test_that("a history over the budget after summaries warns with the summary rule", {
  cl <- sum_echo()
  conv <- hr_conversation(cl, condense = "summary", budget = 60, summary_client = sum_writer())
  w <- tryCatch(hr_say(conv, strrep("A long pinned requirement. ", 20)), warning = function(w) w)
  expect_true(all(c("hr_pins_overflow", "hr_conversation_unfit") %in% class(w)))
  expect_match(conditionMessage(w), "after summaries")
  expect_match(conditionMessage(w), "`summary_tags` are never summarised", fixed = TRUE)
})

test_that("condense = \"none\" never asks the summariser", {
  cl <- sum_echo()
  sw <- sum_writer()
  conv <- hr_conversation(cl, budget = 60, summary_client = sw, summary_recent = 0)
  hr_add_turn(conv, sum_big(), origin = "tool")
  expect_no_warning(hr_say(conv, "Read."))
  hr_say(conv, "Next.")
  expect_length(sw$calls(), 0L)
  expect_identical(sum_contents(cl$calls()[[2]])[1], sum_big())
})

test_that("the newest summary_recent turns are never summarised", {
  run <- function(recent) {
    cl <- sum_echo()
    sw <- sum_writer()
    conv <- hr_conversation(cl, condense = "summary", budget = 250, summary_client = sw,
                            summary_recent = recent)
    hr_add_turn(conv, sum_big(), origin = "tool")
    hr_say(conv, "Read the log.")
    hr_add_turn(conv, sum_big("Second log"), origin = "tool")
    hr_say(conv, "And this one?")
    list(sw = sw, conv = conv)
  }
  # Turn 1 is the fifth newest turn of the second request: five keep it
  # whole, four do not.
  expect_length(run(5)$sw$calls(), 0L)
  r <- run(4)
  expect_length(r$sw$calls(), 1L)
  expect_identical(sum_steps(r$conv)[[1]]$detail$turns, 1L)
})
