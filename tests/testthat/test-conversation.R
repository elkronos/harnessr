# test-conversation.R: hr_conversation(), hr_say() and hr_add_turn(). A
# conversation keeps the whole history, tags each turn, and sends each turn
# as an ordinary hr_call() under one trace and one governor. With no
# condensing, a request is exactly the list a caller would build by hand.

echo_client <- function() {
  hr_mock_client(function(messages, params) {
    sprintf("reply %d to: %s", length(messages), messages[[length(messages)]]$content)
  })
}

test_that("each request carries the whole history, in order, as stored", {
  cl <- echo_client()
  conv <- hr_conversation(cl, system = "Be brief.")
  r1 <- hr_say(conv, "Use metric units.")
  r2 <- hr_say(conv, "How far is Lyon?")
  r3 <- hr_say(conv, "And Nice?")
  expect_true(all(c(r1$ok, r2$ok, r3$ok)))
  calls <- cl$calls()
  expect_length(calls, 3L)
  third <- calls[[3]]$messages
  expect_identical(vapply(third, `[[`, "", "role"),
                   c("system", "user", "assistant", "user", "assistant", "user"))
  expect_identical(vapply(third, `[[`, "", "content"),
                   c("Be brief.", "Use metric units.", r1$text, "How far is Lyon?", r2$text,
                     "And Nice?"))
  # Every request is a prefix of the next one: the history is only added to.
  second <- calls[[2]]$messages
  expect_identical(third[seq_along(second)], second)
})

test_that("a conversation sends what a hand-built message list sends, cache keys included", {
  cache <- hr_cache(withr::local_tempdir())
  cl <- hr_cache_client(echo_client(), cache)
  # By hand: the caller keeps the list and passes it again each time.
  msgs <- list(list(role = "system", content = "Be brief."),
               list(role = "user", content = "First."))
  h1 <- hr_call(cl, msgs, label = "conversation")
  msgs <- c(msgs, list(list(role = "assistant", content = h1$text),
                       list(role = "user", content = "Second.")))
  h2 <- hr_call(cl, msgs, label = "conversation")
  expect_false(h1$cached)
  expect_false(h2$cached)
  # The same turns through a conversation are answered from the cache, so
  # each request has the key the hand-built one had.
  conv <- hr_conversation(cl, system = "Be brief.")
  c1 <- hr_say(conv, "First.")
  c2 <- hr_say(conv, "Second.")
  expect_true(c1$cached)
  expect_true(c2$cached)
  expect_identical(c(c1$text, c2$text), c(h1$text, h2$text))
  expect_identical(hr_cache_stats(cache)$entries, 2L)
})

test_that("the trace records each turn as a request under the label, and replays", {
  cl <- echo_client()
  tr <- hr_trace()
  conv <- hr_conversation(cl, system = "Be brief.", trace = tr, label = "chat")
  expect_identical(conv$trace, tr)
  hr_say(conv, "One.")
  hr_say(conv, "Two.")
  d <- as.data.frame(tr)
  expect_identical(nrow(d), 2L)
  expect_identical(d$stage, c("chat", "chat"))
  expect_identical(tr$calls, 2L)
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, path)
  offline <- hr_conversation(hr_replay_client(path), system = "Be brief.", label = "chat")
  expect_identical(hr_say(offline, "One.")$text, as.data.frame(conv)$text[3])
  expect_identical(hr_say(offline, "Two.")$text, as.data.frame(conv)$text[5])
})

test_that("a conversation without a trace starts its own, holding the governor", {
  cl <- echo_client()
  conv <- hr_conversation(cl, governor = hr_governor(max_calls = 2))
  expect_s3_class(conv$trace, "gr_trace")
  expect_true(hr_say(conv, "a")$ok)
  expect_true(hr_say(conv, "b")$ok)
  expect_condition(res <- hr_say(conv, "c"), class = "hr_budget_refused")
  expect_false(res$ok)
  expect_true(isTRUE(res$refused))
  expect_length(cl$calls(), 2L)
  # The refused turn is not in the history, and the last request is still
  # the one that went out.
  d <- as.data.frame(conv)
  expect_identical(d$text[d$role == "user"], c("a", "b"))
  expect_identical(d$sent, c(TRUE, TRUE, TRUE, FALSE))
})

test_that("the governor's reserve holds back calls a closing turn may spend", {
  cl <- echo_client()
  conv <- hr_conversation(cl, governor = hr_governor(max_calls = 2, reserve_calls = 1))
  expect_true(hr_say(conv, "a")$ok)
  expect_condition(res <- hr_say(conv, "b"), class = "hr_budget_refused")
  expect_false(res$ok)
  expect_true(hr_say(conv, "b", closing = TRUE)$ok)
})

test_that("a governor is attached to a given trace, and a second governor is refused", {
  cl <- echo_client()
  tr <- hr_trace()
  gov <- hr_governor(max_calls = 1)
  conv <- hr_conversation(cl, governor = gov, trace = tr)
  expect_identical(tr$governor, gov)
  expect_true(hr_say(conv, "a")$ok)
  expect_condition(hr_say(conv, "b"), class = "hr_budget_refused")
  # The same governor again is fine; a different one is an error.
  expect_silent(hr_conversation(cl, governor = gov, trace = tr))
  expect_error(hr_conversation(cl, governor = hr_governor(max_calls = 5), trace = tr),
               class = "gr_bad_setting")
})

test_that("turns carry the default tags and origins the plan gives them", {
  cl <- echo_client()
  conv <- hr_conversation(cl, system = "Rules.")
  hr_add_turn(conv, "Tool output: 42 rows.", origin = "tool")
  hr_say(conv, "Count the rows.")
  hr_add_turn(conv, "Earlier answer.", role = "assistant", tag = "verbatim")
  d <- as.data.frame(conv)
  expect_identical(d$id, 0:4)
  expect_identical(d$role, c("system", "user", "user", "assistant", "assistant"))
  expect_identical(d$origin, c("system", "tool", "user", "assistant", "assistant"))
  expect_identical(d$tag, c("pinned", "refetchable", "pinned", "verbatim", "verbatim"))
  expect_named(d, c("id", "role", "origin", "tag", "tokens", "sent", "masked", "summarised",
                    "text"))
  expect_false(any(d$summarised))
  expect_identical(d$tokens, hr_count_tokens(d$text, model = "mock-model"))
  # The turn added after the request was not in it, nor was the reply.
  expect_identical(d$sent, c(TRUE, TRUE, TRUE, FALSE, FALSE))
})

test_that("hr_say() and hr_add_turn() take the tags they are given", {
  conv <- hr_conversation(echo_client())
  hr_say(conv, "Paste: a long table.", tag = "refetchable", reply_tag = "pinned")
  id <- hr_add_turn(conv, "Rule: euros only.", tag = "pinned", origin = "harness")
  expect_identical(id, 3L)
  d <- as.data.frame(conv)
  expect_identical(d$tag, c("refetchable", "pinned", "pinned"))
  expect_identical(d$origin, c("user", "assistant", "harness"))
})

test_that("a failed request takes the user's turn out again, so a retry sends the same request", {
  cl <- hr_mock_client(function(messages, params) "ok", mode = c(500, 200))
  conv <- hr_conversation(cl, system = "S.")
  bad <- hr_say(conv, "Q.")
  expect_false(bad$ok)
  d <- as.data.frame(conv)
  expect_identical(d$id, 0L)
  # The request went out, and the system prompt was in it.
  expect_identical(d$sent, TRUE)
  good <- hr_say(conv, "Q.")
  expect_true(good$ok)
  expect_identical(as.data.frame(conv)$id, 0:2)
  calls <- cl$calls()
  expect_identical(calls[[1]]$messages, calls[[2]]$messages)
})

test_that("an error hr_call() throws takes the user's turn out again", {
  cl <- echo_client()
  conv <- hr_conversation(cl, system = "S.")
  before <- as.data.frame(conv)
  # A bad hr_call() argument is rejected after the turn is added.
  expect_error(hr_say(conv, "Q1.", closing = "yes"))
  expect_identical(as.data.frame(conv), before)
  expect_length(cl$calls(), 0L)
  hr_say(conv, "Q2.")
  fresh_cl <- echo_client()
  hr_say(hr_conversation(fresh_cl, system = "S."), "Q2.")
  expect_identical(cl$calls()[[1]]$messages, fresh_cl$calls()[[1]]$messages)
  expect_identical(as.data.frame(conv)$id, 0:2)

  # A replay miss is thrown, and leaves the history as it was.
  tr <- hr_trace()
  hr_say(hr_conversation(echo_client(), trace = tr), "One.")
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, path)
  offline <- hr_conversation(hr_replay_client(path))
  expect_error(hr_say(offline, "Different."), class = "gr_replay_miss")
  expect_identical(nrow(as.data.frame(offline)), 0L)
  expect_true(hr_say(offline, "One.")$ok)
  expect_identical(as.data.frame(offline)$id, 1:2)
})

test_that("a reply cut off at the output cap is kept", {
  cl <- hr_mock_client(function(messages, params) "partial", mode = "at_cap")
  conv <- hr_conversation(cl)
  res <- hr_say(conv, "Q.")
  expect_identical(res$finish_reason, "length")
  expect_identical(as.data.frame(conv)$text, c("Q.", "partial"))
})

test_that("hr_say() passes hr_call() arguments on and keeps its own", {
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) { seen <<- params; "ok" })
  conv <- hr_conversation(cl, model = "mock-model")
  hr_say(conv, "Q.", max_output = 77, temperature = 0.2)
  expect_identical(seen$max_output, 77L)
  expect_identical(seen$temperature, 0.2)
  expect_identical(seen$model, "mock-model")
  for (arg in c("client", "messages", "model", "trace", "label")) {
    args <- list(conv, "Q.")
    args[[arg]] <- "x"
    expect_error(do.call(hr_say, args), class = "gr_bad_setting", info = arg)
  }
  # A refused argument leaves the history as it was.
  expect_identical(nrow(as.data.frame(conv)), 2L)
})

test_that("bad arguments are classed errors", {
  cl <- echo_client()
  expect_error(hr_conversation("not a client"), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, system = c("a", "b")), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, system = ""), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, model = NA_character_), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, label = ""), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, governor = list()), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, trace = list()), class = "gr_bad_setting")
  conv <- hr_conversation(cl)
  expect_error(hr_say(list(), "Q."), class = "gr_bad_setting")
  expect_error(hr_say(conv, ""), class = "gr_bad_setting")
  expect_error(hr_say(conv, c("a", "b")), class = "gr_bad_setting")
  expect_error(hr_say(conv, "Q.", tag = "keep"), class = "gr_bad_setting")
  expect_error(hr_say(conv, "Q.", reply_tag = NA_character_), class = "gr_bad_setting")
  expect_error(hr_add_turn(conv, "x", role = "system"), class = "gr_bad_setting")
  expect_error(hr_add_turn(conv, "x", origin = "assistant"), class = "gr_bad_setting")
  expect_error(hr_add_turn(conv, "x", tag = "summary"), class = "gr_bad_setting")
  expect_error(hr_add_turn(conv, NA_character_), class = "gr_bad_setting")
  expect_identical(nrow(as.data.frame(conv)), 0L)
  expect_length(cl$calls(), 0L)
})

test_that("print() shows the counts and the latest turns", {
  conv <- hr_conversation(echo_client(), system = "Be brief.")
  expect_output(print(conv), "<hr_conversation> 1 turn\\(s\\), 0 request\\(s\\), model mock-model")
  for (q in paste("Question", 1:4)) hr_say(conv, q)
  out <- capture.output(res <- print(conv))
  expect_identical(res, conv)
  expect_match(out[1], "9 turn(s), 4 request(s)", fixed = TRUE)
  expect_true(any(grepl("tags: +pinned 5, verbatim 4, refetchable 0", out)))
  expect_true(any(grepl("... 3 earlier turn(s)", out, fixed = TRUE)))
  expect_true(any(grepl("whole history", out, fixed = TRUE)))
  expect_true(any(grepl("^ +8 assistant verbatim +reply 8 to: Question 4$", out)))
})

test_that("a turn whose bytes are not UTF-8 is stored as it is sent", {
  bad <- "caf\xe9 log output"
  good <- "caf\u00e9 log output"
  cl <- echo_client()
  conv <- hr_conversation(cl, system = "R\xe8gles.")
  id <- hr_add_turn(conv, bad, origin = "tool", title = "r\xe9sum\xe9")
  expect_true(hr_say(conv, "Next\xe9?")$ok)
  sent <- vapply(cl$calls()[[1]]$messages, `[[`, "", "content")
  expect_identical(sent, c("R\u00e8gles.", good, "Next\u00e9?"))
  # The history holds the text the request carried, and every view reads it.
  expect_identical(as.data.frame(conv)$text[1:3], sent)
  expect_identical(harnessr:::mask_title(conv$turns[[2]]), "r\u00e9sum\u00e9")
  expect_output(print(conv), "log output")
  # Masking reads each turn's text for a title.
  conv <- hr_conversation(echo_client(), condense = "mask", budget = 300, mask_recent = 0)
  for (i in 1:3) {
    hr_add_turn(conv, paste(bad, strrep("all rows passed; ", 24)), origin = "tool")
  }
  suppressWarnings(hr_say(conv, "Read the logs."))
  expect_true(hr_say(conv, "Next step?")$ok)
  expect_true(all(as.data.frame(conv)$masked[1:3]))
  # Valid text, its line ends included, is stored byte for byte.
  conv <- hr_conversation(echo_client())
  hr_add_turn(conv, "one\r\ntwo \u00e9", origin = "tool")
  expect_identical(as.data.frame(conv)$text, "one\r\ntwo \u00e9")
})
