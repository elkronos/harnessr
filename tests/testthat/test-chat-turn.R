# test-chat-turn.R: hr_chat_turn(), one user turn of a conversation that
# returns the rows it added. It runs offline on hr_script_client(), sends one
# request per turn, and leaves a conversation the next turn continues from
# when a request fails. The report of a chat is tested with the other
# conversation reports in test-core-trace-html.R.

ct_columns <- c("id", "role", "origin", "tag", "tokens", "sent", "masked", "summarised",
                "text")

test_that("a turn returns the user's turn and the reply, with the conversation's columns", {
  cl <- hr_script_client(list("Noted: euros.", "Revenue was 4.2 million euros."))
  conv <- hr_conversation(cl, system = "Answer in one sentence.")
  first <- hr_chat_turn(conv, "Report every figure in euros.")
  expect_s3_class(first, "data.frame")
  expect_identical(names(first), ct_columns)
  expect_identical(first$id, c(1L, 2L))
  expect_identical(first$role, c("user", "assistant"))
  expect_identical(first$origin, c("user", "assistant"))
  expect_identical(first$tag, c("pinned", "verbatim"))
  expect_identical(first$text, c("Report every figure in euros.", "Noted: euros."))
  expect_identical(rownames(first), c("1", "2"))
  second <- hr_chat_turn(conv, "What was revenue?")
  expect_identical(second$id, c(3L, 4L))
  expect_identical(second$text, c("What was revenue?", "Revenue was 4.2 million euros."))
  # The rows are those of as.data.frame(conv), tokens included.
  all <- as.data.frame(conv)
  expect_identical(nrow(all), 5L)
  expect_equal(second, all[4:5, ], ignore_attr = TRUE)
  expect_identical(cl$remaining(), 0L)
})

test_that("`sent` describes the last request only", {
  cl <- hr_script_client(list("One.", "Two."))
  conv <- hr_conversation(cl)
  first <- hr_chat_turn(conv, "First?")
  # The user's turn went out; the reply came back from that request.
  expect_identical(first$sent, c(TRUE, FALSE))
  hr_chat_turn(conv, "Second?")
  # The second request carried the first reply, so as.data.frame() now says
  # it was sent, while the row returned earlier still says it was not.
  expect_identical(as.data.frame(conv)$sent, c(TRUE, TRUE, TRUE, FALSE))
  expect_identical(first$sent[2], FALSE)
})

test_that("the conversation is updated in place, and the request's result is attached", {
  cl <- hr_script_client(list(list(reply = "Hi.", usage = list(input = 12, output = 3))))
  conv <- hr_conversation(cl)
  rows <- hr_chat_turn(conv, "Hello.")
  expect_identical(nrow(as.data.frame(conv)), 2L)
  expect_identical(as.data.frame(conv)$text, c("Hello.", "Hi."))
  res <- attr(rows, "result")
  expect_s3_class(res, "gr_result")
  expect_true(res$ok)
  expect_identical(res$text, "Hi.")
  expect_identical(as.integer(conv$requests), 1L)
})

test_that("defaults send one request per turn with the whole history, and no summary call", {
  cl <- hr_script_client(list(
    "A.",
    list(reply = "B.", expect = c("First.", "A.", "Second.")),
    list(reply = "C.", expect = c("First.", "A.", "Second.", "B.", "Third."))))
  conv <- hr_conversation(cl)
  expect_identical(conv$condense, "none")
  expect_null(conv$ledger)
  for (q in c("First.", "Second.", "Third.")) hr_chat_turn(conv, q)
  # Three turns, three requests: nothing else reached the client.
  expect_length(cl$calls(), 3L)
  expect_identical(nrow(cl$expect_failures()), 0L)
  labels <- vapply(conv$trace$steps, function(s) as.character(s$label), character(1))
  expect_false(any(grepl("summar", labels)))
  expect_identical(sum(labels == "conversation"), 3L)
  # The last request was exactly the history, as built by hand.
  msgs <- cl$calls()[[3]]$messages
  expect_identical(vapply(msgs, `[[`, "", "content"),
                   c("First.", "A.", "Second.", "B.", "Third."))
})

test_that("a masking conversation is accepted, since masking adds no request", {
  cl <- hr_script_client(list("A.", "B."))
  conv <- hr_conversation(cl, condense = "mask", budget = 1000)
  hr_chat_turn(conv, "First.")
  hr_chat_turn(conv, "Second.")
  expect_length(cl$calls(), 2L)
})

test_that("a conversation that adds requests of its own is refused before anything is sent", {
  cl <- hr_script_client(list("A."))
  for (mode in c("summary", "mask_then_summary")) {
    conv <- hr_conversation(cl, condense = mode, budget = 1000)
    expect_error(hr_chat_turn(conv, "Hi."), class = "gr_bad_setting", regexp = mode)
    expect_identical(nrow(as.data.frame(conv)), 0L)
  }
  led <- hr_conversation(cl, ledger = TRUE, ledger_propose = TRUE)
  expect_error(hr_chat_turn(led, "Hi."), class = "gr_bad_setting", regexp = "ledger_propose")
  expect_length(cl$calls(), 0L)
  # A ledger the model does not edit adds no request and is accepted.
  kept <- hr_conversation(cl, ledger = TRUE)
  expect_identical(hr_chat_turn(kept, "Hi.")$text, c("Hi.", "A."))
  expect_length(cl$calls(), 1L)
})

test_that("empty or non-string text aborts with a class, and nothing is sent", {
  cl <- hr_script_client(list("A."))
  conv <- hr_conversation(cl)
  bad <- list("", "   ", NA_character_, c("a", "b"), 1, NULL, list("a"), character(0))
  for (b in bad) {
    expect_error(hr_chat_turn(conv, b), class = "gr_bad_setting")
  }
  expect_length(cl$calls(), 0L)
  expect_identical(nrow(as.data.frame(conv)), 0L)
  expect_error(hr_chat_turn(list(), "Hi."), class = "gr_bad_setting")
  expect_error(hr_chat_turn(cl, "Hi."), class = "gr_bad_setting")
})

test_that("a failed request is an error, and the next turn continues the conversation", {
  cl <- hr_script_client(list(
    "A.",
    list(status = 400),
    # The retry carries the history without the turn that failed.
    list(reply = "C.", expect = c("First.", "A.", "Third."), absent = "Second.")))
  conv <- hr_conversation(cl)
  hr_chat_turn(conv, "First.")
  before <- as.data.frame(conv)
  expect_identical(before$sent, c(TRUE, FALSE))
  steps <- length(conv$trace$steps)
  err <- tryCatch(hr_chat_turn(conv, "Second."), hr_chat_turn_failed = function(e) e)
  expect_s3_class(err, "hr_chat_turn_failed")
  expect_match(conditionMessage(err), "^The turn was not answered: ")
  expect_match(conditionMessage(err), "HTTP 400", fixed = TRUE)
  expect_s3_class(err$result, "gr_result")
  expect_false(err$result$ok)
  # The failed turn is gone: the turns and their text are as they were.
  expect_identical(as.data.frame(conv)$text, c("First.", "A."))
  after <- as.data.frame(conv)
  expect_identical(after[, c("id", "role", "text")], before[, c("id", "role", "text")])
  # The failed request still counts, as the help says: it carried the reply.
  expect_identical(after$sent, c(TRUE, TRUE))
  expect_identical(conv$requests, 2L)
  expect_length(conv$trace$steps, steps + 1L)
  third <- hr_chat_turn(conv, "Third.")
  expect_identical(third$id, c(3L, 4L))
  expect_identical(third$text, c("Third.", "C."))
  expect_identical(as.data.frame(conv)$text, c("First.", "A.", "Third.", "C."))
  expect_identical(nrow(cl$expect_failures()), 0L)
})

test_that("a refused request is an error, and the conversation is unchanged", {
  cl <- hr_script_client(list("A.", "B."))
  conv <- hr_conversation(cl, governor = hr_governor(max_calls = 1))
  hr_chat_turn(conv, "First.")
  before <- as.data.frame(conv)
  err <- tryCatch(hr_chat_turn(conv, "Second."), hr_chat_turn_failed = function(e) e)
  expect_s3_class(err, "hr_chat_turn_failed")
  expect_true(isTRUE(err$result$refused))
  expect_match(conditionMessage(err), "call cap", fixed = TRUE)
  expect_identical(as.data.frame(conv)$text, c("First.", "A."))
  # A refused request did not go out, so the frame and the count stay.
  expect_identical(as.data.frame(conv), before)
  expect_identical(conv$requests, 1L)
  expect_length(cl$calls(), 1L)
})

test_that("an error hr_call() throws reaches the caller, and the turn is taken out", {
  cl <- hr_script_client(list(list(reply = "A.", expect = "euros"), "B."))
  conv <- hr_conversation(cl)
  expect_error(hr_chat_turn(conv, "Report in dollars."), class = "hr_script_mismatch")
  expect_identical(nrow(as.data.frame(conv)), 0L)
  expect_identical(hr_chat_turn(conv, "Next.")$text, c("Next.", "B."))
})
