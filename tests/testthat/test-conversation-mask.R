# test-conversation-mask.R: hr_conversation(condense = "mask"), hr_turn() and
# hr_unmask(). Past the trigger share of the budget, old turns are replaced by
# ID stubs until the history is at or under the keep share. The tags, the
# newest turns and turns the user names are kept; masks hold until a turn is
# unmasked, so requests between two changes share their prefix.

mask_echo <- function() {
  hr_mock_client(function(messages, params) sprintf("ok %d", length(messages)))
}

# A refetchable turn of about 100 tokens on the mock model.
big_text <- function(label = "Log") paste0(label, ": ", strrep("all rows passed; ", 24))

contents <- function(call) vapply(call$messages, `[[`, "", "content")

mask_steps <- function(conv, label = "conversation.mask") {
  Filter(function(s) identical(s$label, label), conv$trace$steps)
}

test_that("past the trigger the oldest refetchable turn becomes a stub that names it", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, system = "Rules.", condense = "mask", budget = 250,
                          mask_recent = 0, mask_keep = 0.7)
  hr_add_turn(conv, big_text(), origin = "tool", title = "the build log")
  hr_say(conv, "Read the log.")
  # Below the trigger nothing is masked.
  expect_identical(contents(cl$calls()[[1]])[2], big_text())
  hr_add_turn(conv, big_text("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  sent <- contents(cl$calls()[[2]])
  stub <- paste0("[turn 1 omitted: \"the build log\" (",
                 hr_count_tokens(big_text(), "mock-model"),
                 " tokens from a tool). Ask for turn 1 by id to see it again.]")
  expect_identical(sent[2], stub)
  # The stub keeps the turn's role, and the rest is sent as stored.
  expect_identical(cl$calls()[[2]]$messages[[2]]$role, "user")
  expect_identical(sent[-2], c("Rules.", "Read the log.", "ok 3", big_text("Second log"),
                               "And this one?"))
  d <- as.data.frame(conv)
  expect_identical(d$masked, c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))
  # The history is stored whole.
  expect_identical(d$text[2], big_text())
  expect_identical(hr_turn(conv, 1), big_text())
  # The event is in the trace: which turns, and the tokens saved.
  steps <- mask_steps(conv)
  expect_length(steps, 1L)
  det <- steps[[1]]$detail
  expect_identical(det$turns, 1L)
  expect_identical(det$epoch, 1L)
  expect_identical(det$budget, 250L)
  expect_identical(det$tokens_saved, hr_count_tokens(big_text(), "mock-model") -
                     hr_count_tokens(stub, "mock-model"))
  expect_identical(det$tokens_before - det$tokens_saved, det$tokens_after)
  expect_lte(det$tokens_after, 0.7 * 250)
  expect_identical(conv$epoch, 1L)
})

test_that("masking stops once the history is at or under the keep share", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 400, mask_recent = 0,
                          mask_keep = 0.7)
  for (i in 1:3) hr_add_turn(conv, big_text(paste("Log", i)), origin = "tool")
  hr_say(conv, "First.")
  hr_say(conv, "Second.")
  hr_add_turn(conv, big_text("Log 4"), origin = "tool")
  hr_say(conv, "Third.")
  # Three logs had to go to reach 70% of 400; the newest batch stays.
  det <- mask_steps(conv)[[1]]$detail
  expect_identical(det$turns, 1:3)
  expect_lte(det$tokens_after, 280)
  expect_false(as.data.frame(conv)$masked[8])
  # With a looser keep share, masking takes the oldest two only.
  cl2 <- mask_echo()
  conv2 <- hr_conversation(cl2, condense = "mask", budget = 400, mask_recent = 0,
                           mask_keep = 0.85)
  for (i in 1:3) hr_add_turn(conv2, big_text(paste("Log", i)), origin = "tool")
  hr_say(conv2, "First.")
  hr_say(conv2, "Second.")
  hr_add_turn(conv2, big_text("Log 4"), origin = "tool")
  hr_say(conv2, "Third.")
  expect_identical(mask_steps(conv2)[[1]]$detail$turns, 1:2)
})

test_that("pinned turns are never masked and verbatim turns only when asked, whole", {
  long_reply <- strrep("The figure is 4.2 million euros. ", 12)
  cl <- hr_mock_client(function(messages, params) long_reply)
  conv <- hr_conversation(cl, system = strrep("Pinned rule. ", 30), condense = "mask",
                          budget = 500, mask_recent = 0)
  hr_say(conv, strrep("A pinned requirement. ", 20))
  hr_say(conv, "Next.")
  hr_say(conv, "Last.")
  # Past the trigger, but nothing refetchable: no turn may go.
  expect_gt(conv$last_tokens, 0.85 * 500)
  expect_false(any(as.data.frame(conv)$masked))
  expect_length(mask_steps(conv), 0L)

  cl2 <- hr_mock_client(function(messages, params) long_reply)
  conv2 <- hr_conversation(cl2, system = "Rules.", condense = "mask", budget = 500,
                           mask_recent = 0, mask_tags = c("refetchable", "verbatim"))
  hr_say(conv2, strrep("A pinned requirement. ", 20))
  hr_add_turn(conv2, big_text(), origin = "tool")
  hr_say(conv2, "Next.")
  hr_say(conv2, "Last.")
  d <- as.data.frame(conv2)
  # The refetchable turn goes first, though the verbatim reply is older.
  expect_identical(mask_steps(conv2)[[1]]$detail$turns[1], 3L)
  expect_false(any(d$masked[d$tag == "pinned"]))
  sent <- contents(cl2$calls()[[3]])
  # A verbatim turn is sent as it is stored or as a stub, never reworded.
  for (i in which(d$tag == "verbatim" & d$sent)) {
    expect_true(sent[i] == d$text[i] || startsWith(sent[i], sprintf("[turn %d omitted", d$id[i])))
  }
  pinned <- d$tag[d$sent] == "pinned"
  expect_true(all(sent[pinned] == d$text[d$sent][pinned]))
})

test_that("the newest batch and the newest mask_recent turns are never masked", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 150, mask_recent = 0)
  hr_say(conv, "Start.")
  # Both logs arrive in the newest batch: over the budget, still not masked.
  hr_add_turn(conv, big_text("A"), origin = "tool")
  hr_add_turn(conv, big_text("B"), origin = "tool")
  expect_warning(hr_say(conv, "Read both."), class = "hr_conversation_unfit")
  expect_identical(contents(cl$calls()[[2]])[3:4], c(big_text("A"), big_text("B")))
  expect_length(mask_steps(conv), 0L)

  cl2 <- mask_echo()
  conv2 <- hr_conversation(cl2, condense = "mask", budget = 130, mask_recent = 3)
  hr_add_turn(conv2, big_text(), origin = "tool")
  hr_say(conv2, "Read.")
  hr_say(conv2, "Next.")
  # The log is the fourth newest turn, outside mask_recent = 3.
  expect_identical(mask_steps(conv2)[[1]]$detail$turns, 1L)
  cl3 <- mask_echo()
  conv3 <- hr_conversation(cl3, condense = "mask", budget = 130, mask_recent = 4)
  hr_add_turn(conv3, big_text(), origin = "tool")
  hr_say(conv3, "Read.")
  hr_say(conv3, "Next.")
  expect_length(mask_steps(conv3), 0L)
})

test_that("a turn the new user turn names is not masked, and is unmasked if it was", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 130, mask_recent = 0)
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.")
  hr_say(conv, "Keep turn 1 in view.")
  expect_identical(contents(cl$calls()[[2]])[1], big_text())
  expect_length(mask_steps(conv), 0L)
  hr_say(conv, "Next.")
  expect_true(startsWith(contents(cl$calls()[[3]])[1], "[turn 1 omitted"))
  # Naming the masked turn sends it whole again, as a new epoch, over the
  # budget if need be: a named turn is never masked.
  expect_warning(hr_say(conv, "Show me turn #1 again."), class = "hr_conversation_unfit")
  expect_identical(contents(cl$calls()[[4]])[1], big_text())
  un <- mask_steps(conv, "conversation.unmask")
  expect_length(un, 1L)
  expect_identical(un[[1]]$detail$turns, 1L)
  expect_identical(un[[1]]$detail$how, "reference")
  expect_identical(conv$epoch, 2L)
})

test_that("between two changes each request starts with the one before it", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 260, mask_recent = 0)
  hr_add_turn(conv, big_text("A"), origin = "tool")
  hr_say(conv, "One.")
  hr_add_turn(conv, big_text("B"), origin = "tool")
  hr_say(conv, "Two.")
  hr_say(conv, "Three.")
  for (q in c("Four.", "Five.", "Six.")) hr_say(conv, q)
  calls <- cl$calls()
  epochs <- vapply(mask_steps(conv), function(s) s$detail$epoch, integer(1))
  expect_identical(epochs, 1L)
  # The mask went in with the third request; the requests after it each
  # carry the one before as their prefix, byte for byte.
  expect_true(startsWith(contents(calls[[3]])[1], "[turn 1 omitted"))
  for (k in 4:6) {
    prev <- calls[[k - 1]]$messages
    expect_identical(calls[[k]]$messages[seq_along(prev)], prev)
  }
  # The mask stays: the stub is sent again and is not counted again.
  expect_identical(contents(calls[[6]])[1], contents(calls[[3]])[1])
})

test_that("hr_turn() resolves every stub's id, and hr_unmask() sends the turn whole", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 130, mask_recent = 0)
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.")
  hr_say(conv, "Next.")
  stubs <- grep("^\\[turn [0-9]+ omitted", contents(cl$calls()[[2]]), value = TRUE)
  expect_length(stubs, 1L)
  ids <- as.integer(sub("^\\[turn ([0-9]+) .*", "\\1", stubs))
  for (id in ids) expect_identical(hr_turn(conv, id), as.data.frame(conv)$text[id])
  expect_identical(hr_unmask(conv, c(1, 2)), 1L)
  expect_identical(hr_unmask(conv, 1), integer(0))
  expect_false(any(as.data.frame(conv)$masked))
  hr_say(conv, "Again.")
  expect_identical(contents(cl$calls()[[3]])[1], big_text())
  un <- mask_steps(conv, "conversation.unmask")
  expect_identical(un[[1]]$detail$how, "caller")
  expect_identical(un[[1]]$detail$tokens_added, hr_count_tokens(big_text(), "mock-model"))
  expect_identical(conv$epoch, 2L)
})

test_that("an unmasked turn is masked again only after the turns never unmasked", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 260, mask_recent = 0,
                          mask_keep = 0.85)
  hr_add_turn(conv, big_text("A"), origin = "tool")
  hr_add_turn(conv, big_text("B"), origin = "tool")
  # Turn 1 was unmasked once before.
  conv$turns[[1]]$unmasked <- 1L
  for (q in c("One.", "Two.", "Three.")) hr_say(conv, q)
  # Both logs may go and one is enough; B, never unmasked, goes first.
  expect_identical(mask_steps(conv)[[1]]$detail$turns, 2L)
})

test_that("an unmasked turn is sent whole in the next request, past the trigger too", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 260, mask_recent = 0,
                          mask_keep = 0.85)
  hr_add_turn(conv, big_text("A"), origin = "tool")
  hr_add_turn(conv, big_text("B"), origin = "tool")
  for (q in c("One.", "Two.", "Three.")) hr_say(conv, q)
  expect_identical(mask_steps(conv)[[1]]$detail$turns, 1L)
  hr_unmask(conv, 1)
  hr_say(conv, "Four.")
  # A is held for this request, so B goes instead.
  expect_identical(contents(cl$calls()[[4]])[1], big_text("A"))
  expect_identical(mask_steps(conv)[[2]]$detail$turns, 2L)
  expect_identical(conv$turns[[1]]$unmasked, 1L)
  expect_null(conv$turns[[1]]$hold)
})

test_that("a history over the budget after masking warns and is sent", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 60)
  expect_warning(res <- hr_say(conv, strrep("A long pinned requirement. ", 20)),
                 class = "hr_conversation_unfit")
  expect_true(res$ok)
  expect_length(cl$calls(), 1L)
  # The warning carries the class the pin overflow rule names.
  w <- tryCatch(hr_say(conv, "Next."), warning = function(w) w)
  expect_true(all(c("hr_pins_overflow", "hr_conversation_unfit") %in% class(w)))
})

test_that("with no budget given, the budget is hr_budget()'s input, reserving max_output", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", mask_trigger = 0.0005, mask_keep = 0.0001,
                          mask_recent = 0)
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.", max_output = 500)
  hr_say(conv, "Next.", max_output = 500)
  expect_identical(mask_steps(conv)[[1]]$detail$budget,
                   hr_budget("mock-model", reserve_output = 500)$input)
  expect_identical(conv$last_budget, hr_budget("mock-model", reserve_output = 500)$input)
  hr_say(conv, "Last.")
  expect_identical(conv$last_budget, hr_budget("mock-model")$input)
})

test_that("condense = \"none\" sends the whole history however long it is", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, budget = 20, mask_trigger = 0.1, mask_keep = 0.1,
                          mask_recent = 0)
  hr_add_turn(conv, big_text(), origin = "tool")
  expect_no_warning(hr_say(conv, "Read."))
  hr_say(conv, "Next.")
  expect_identical(contents(cl$calls()[[2]])[1], big_text())
  expect_length(conv$trace$steps, 2L)
  expect_false(any(as.data.frame(conv)$masked))
  expect_identical(conv$epoch, 0L)
})

test_that("as.data.frame() and print() show the masks", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 130, mask_recent = 0)
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.")
  hr_say(conv, "Next.")
  d <- as.data.frame(conv)
  expect_named(d, c("id", "role", "origin", "tag", "tokens", "sent", "masked", "summarised",
                    "text"))
  # The stub went out, so the masked turn counts as sent.
  expect_identical(d$sent, c(TRUE, TRUE, TRUE, TRUE, FALSE))
  out <- capture.output(print(conv))
  expect_true(any(grepl("mask above 85% of 130 tokens, down to 50%", out, fixed = TRUE)))
  expect_true(any(grepl("masked: +1 turn\\(s\\), epoch 1", out)))
  expect_true(any(grepl("(masked) Log:", out, fixed = TRUE)))
  # The last request's tokens are those of the view, the stub included.
  expect_true(any(grepl(sprintf("last request: %d tokens in 4 turn(s)", conv$last_tokens),
                        out, fixed = TRUE)))
  expect_lt(conv$last_tokens, sum(d$tokens[d$sent]))
})

test_that("a title defaults to the start of the turn's first line", {
  turn <- list(id = 3L, origin = "tool", title = NULL,
               text = paste0("\n  ", strrep("word ", 20), "\nsecond line"))
  t <- harnessr:::mask_title(turn)
  expect_lte(nchar(t), 60L)
  expect_true(endsWith(t, "..."))
  expect_true(startsWith(t, "word word"))
  expect_identical(harnessr:::mask_title(list(text = "x", title = "say \"hi\"")), "say 'hi'")
  expect_identical(harnessr:::mask_named_ids("see turn 3, Turn #12 and turns 4"), c(3L, 12L, 4L))
  # A list after the plural names every turn in it.
  expect_identical(harnessr:::mask_named_ids("compare turns 1 and 3, and turn 5"), c(1L, 3L, 5L))
  expect_identical(harnessr:::mask_named_ids("turns 2, 4, or #6"), c(2L, 4L, 6L))
  expect_identical(harnessr:::mask_named_ids("Turns 7 & 8"), 7:8)
  # The singular names one turn; a number after it is not a turn.
  expect_identical(harnessr:::mask_named_ids("turn 5, 2024 figures"), 5L)
})

test_that("bad masking settings are classed errors", {
  cl <- mask_echo()
  expect_error(hr_conversation(cl, condense = "summarise"), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, condense = NA_character_), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_trigger = 0), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_trigger = 1.5), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_keep = 0.9), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_keep = NA_real_), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_recent = -1), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_recent = 1.5), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_tags = "pinned"), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, mask_tags = character(0)), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, budget = 0), class = "gr_bad_setting")
  expect_error(hr_conversation(cl, budget = c(10, 20)), class = "gr_bad_setting")
  conv <- hr_conversation(cl)
  expect_error(hr_add_turn(conv, "x", title = ""), class = "gr_bad_setting")
  hr_add_turn(conv, "x")
  expect_error(hr_turn(conv, 9), class = "gr_bad_setting")
  expect_error(hr_turn(conv, "1"), class = "gr_bad_setting")
  expect_error(hr_turn(list(), 1), class = "gr_bad_setting")
  expect_error(hr_unmask(conv, 9), class = "gr_bad_setting")
  expect_error(hr_unmask(conv, NA), class = "gr_bad_setting")
  expect_identical(hr_turn(conv, 1L), "x")
})

test_that("a scripted run checks that masking keeps the requirement and drops the log", {
  log <- big_text("Build log")
  stub <- "[turn 3 omitted: \"build log\""
  cl <- hr_script_client(list(
    list(reply = "Will do.", expect = "Quote every figure."),
    list(reply = "It passed.", expect = c("Quote every figure.", log, "Did it pass?")),
    # Turn 3: past the trigger. The pinned requirement is still sent, the log
    # goes out as its stub, and its text is not in the request.
    list(reply = "Yes.", expect = c("Quote every figure.", stub, "Second log"),
         absent = "Build log:")
  ))
  conv <- hr_conversation(cl, condense = "mask", budget = 250, mask_recent = 0,
                          mask_keep = 0.7)
  hr_say(conv, "Quote every figure.")
  hr_add_turn(conv, log, origin = "tool", title = "build log")
  hr_say(conv, "Did it pass?")
  hr_add_turn(conv, big_text("Second log"), origin = "tool")
  hr_say(conv, "And the second?")
  expect_identical(cl$remaining(), 0L)
  expect_identical(as.data.frame(conv)$masked[3], TRUE)
})

test_that("a retry after a failed request sends the same request under masking", {
  n <- 0
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1
    if (n == 2) stop("HTTP 500 boom")
    "ok"
  })
  conv <- hr_conversation(cl, condense = "mask", budget = 200, mask_recent = 0)
  hr_say(conv, big_text("Pinned requirement"))
  hr_add_turn(conv, big_text("B"), origin = "tool", title = "B log")
  before <- as.data.frame(conv)$masked
  bad <- suppressWarnings(hr_say(conv, "Read B."))
  expect_false(bad$ok)
  expect_identical(as.data.frame(conv)$masked, before)
  good <- suppressWarnings(hr_say(conv, "Read B."))
  expect_true(good$ok)
  calls <- cl$calls()
  expect_length(calls, 3L)
  # Turn 3 was added since the last reply, so neither request masks it.
  expect_identical(calls[[3]]$messages, calls[[2]]$messages)
  expect_identical(contents(calls[[3]])[3], big_text("B"))
})

test_that("a refused request leaves the masks, the epoch and the trace as they were", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, condense = "mask", budget = 130, mask_recent = 0,
                          governor = hr_governor(max_calls = 2))
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.")
  hr_say(conv, "Next.")
  d0 <- as.data.frame(conv)
  expect_true(d0$masked[1])
  epoch0 <- conv$epoch
  labels0 <- vapply(conv$trace$steps, function(s) s$label, "")
  # Nothing went out, so nothing is reported as sent over the budget.
  expect_no_warning(res <- hr_say(conv, "Show turn 1 please."))
  expect_true(isTRUE(res$refused))
  expect_identical(as.data.frame(conv), d0)
  expect_identical(conv$epoch, epoch0)
  labels1 <- vapply(conv$trace$steps, function(s) s$label, "")
  expect_false(any(c("conversation.mask", "conversation.unmask") %in%
                     labels1[-seq_along(labels0)]))
  expect_length(mask_steps(conv, "conversation.unmask"), 0L)
})

test_that("a refused request does not use up the hold hr_unmask() set", {
  cl <- mask_echo()
  gov <- hr_governor(max_calls = 2)
  conv <- hr_conversation(cl, condense = "mask", budget = 130, mask_recent = 0,
                          governor = gov)
  hr_add_turn(conv, big_text(), origin = "tool")
  hr_say(conv, "Read.")
  hr_say(conv, "Next.")
  hr_unmask(conv, 1)
  expect_true(isTRUE(hr_say(conv, "Again.")$refused))
  expect_true(isTRUE(conv$turns[[1]]$hold))
})

test_that("each request step records the turns it carried and those it masked", {
  cl <- mask_echo()
  conv <- hr_conversation(cl, system = "Rules.", condense = "mask", budget = 250,
                          mask_recent = 0, mask_keep = 0.7)
  hr_add_turn(conv, big_text(), origin = "tool", title = "the build log")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, big_text("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  req <- Filter(function(s) !identical(s$kind, "local"), conv$trace$steps)
  expect_length(req, 2L)
  expect_identical(req[[1]]$detail$turns, 0:2)
  expect_identical(req[[1]]$detail$masked, integer(0))
  expect_identical(req[[2]]$detail$turns, 0:5)
  expect_identical(req[[2]]$detail$masked, 1L)
  expect_identical(req[[2]]$detail$summarised, integer(0))
  expect_identical(req[[2]]$detail$restart, 0L)
  # The ids are what the last request sent.
  expect_identical(req[[2]]$detail$turns, conv$last_sent)
  # A restart is named by its number, and the turns it carried count as sent.
  hr_restart(conv)
  hr_say(conv, "Go on.")
  last <- Filter(function(s) !identical(s$kind, "local"), conv$trace$steps)[[3]]
  expect_identical(last$detail$restart, 1L)
  expect_identical(last$detail$turns, conv$last_sent)
  # The detail is saved and read back with the trace.
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(conv$trace, f)
  back <- Filter(function(s) !identical(s$kind, "local"), hr_trace_read(f)$steps)
  expect_identical(as.integer(unlist(back[[2]]$detail$masked)), 1L)
  expect_identical(as.integer(unlist(back[[2]]$detail$turns)), 0:5)
})

test_that("a range after the plural names the turns that exist between its ends", {
  ids <- function(x) harnessr:::mask_named_ids(x, 1:9)
  for (x in c("turns 2 to 5", "turns 2-5", "turns 2\u20135", "Turns #2 through #5")) {
    expect_identical(ids(x), 2:5)
  }
  expect_identical(ids("turns 1, 4 to 6 and 8"), c(1L, 4L, 5L, 6L, 8L))
  expect_identical(intersect(ids("turns 7 to 1000000"), 1:9), 7:9)
  expect_length(ids("turns 7 to 1000000"), 4L)
  expect_identical(ids("turn 3 to 5 minutes"), 3L)
  expect_silent(expect_length(ids("turn 99999999999"), 0L))
})

test_that("a new turn that names a range unmasks all of it", {
  conv <- hr_conversation(mask_echo(), condense = "mask", budget = 300, mask_recent = 0)
  for (i in 1:3) hr_add_turn(conv, big_text(paste("Log", i)), origin = "tool")
  # The first request protects the new logs. Only the next can mask them.
  expect_warning(hr_say(conv, "Read the logs."), class = "hr_conversation_unfit")
  expect_no_warning(hr_say(conv, "Next step?"))
  masked <- as.data.frame(conv)$masked
  expect_true(all(masked[1:3]))
  expect_warning(hr_say(conv, "Compare turns 1 to 3 again."), class = "hr_conversation_unfit")
  expect_false(any(as.data.frame(conv)$masked[1:3]))
})

test_that("a mask budget past the integer range works as a very large one", {
  conv <- expect_no_warning(hr_conversation(mask_echo(), condense = "mask", budget = 3e9))
  expect_no_warning(hr_say(conv, "Hello."))
  expect_identical(hr_say(conv, "Again.")$text, "ok 3")
  expect_false(any(as.data.frame(conv)$masked))
})

test_that("a turn id past the integer range is refused without a coercion warning", {
  conv <- hr_conversation(mask_echo(), condense = "mask")
  hr_say(conv, "Hello.")
  expect_no_warning(expect_error(hr_turn(conv, 3e9), "`id` must be the id of a turn",
                                 class = "gr_bad_setting"))
  expect_no_warning(expect_error(hr_unmask(conv, 3e9), "`id` must be the id of a turn",
                                 class = "gr_bad_setting"))
})
