# test-conversation-ledger.R: the decisions ledger of hr_conversation(). The
# ledger changes only by deltas, each checked in code and recorded; a
# superseded item is marked and kept; each request carries the live items as
# one message before the new user turn. The model's proposals pass the same
# checks, plus the rules on locked items and pinned requirements.

ledger_echo <- function() {
  hr_mock_client(function(messages, params) sprintf("ok %d", length(messages)))
}

contents <- function(call) vapply(call$messages, `[[`, "", "content")

ledger_steps <- function(conv) {
  Filter(function(s) identical(s$label, "conversation.ledger"), conv$trace$steps)
}

# A proposal reply in the fixed JSON form; each delta a list, NULL for null.
deltas_json <- function(...) {
  val <- function(x) {
    if (is.null(x)) "null" else if (is.character(x)) jsonlite::toJSON(x, auto_unbox = TRUE)
    else as.character(x)
  }
  one <- function(d) {
    sprintf(paste0('{"op": "%s", "id": %s, "text": %s, "status": %s, "turns": [%s], ',
                   '"reason": %s, "rejected": %s}'),
            d$op, val(d$id), val(d$text), val(d$status), paste(d$turns, collapse = ", "),
            val(d$reason), val(d$rejected))
  }
  sprintf('{"deltas": [%s]}', paste(vapply(list(...), one, ""), collapse = ", "))
}

test_that("a conversation keeps no ledger by default, and an empty ledger sends nothing", {
  plain <- ledger_echo()
  conv <- hr_conversation(plain, system = "Rules.")
  hr_say(conv, "Use euros.")
  hr_say(conv, "Revenue?")
  expect_null(conv$ledger)
  expect_error(hr_ledger(conv), class = "gr_bad_setting")
  expect_error(hr_ledger_add(conv, "Euros.", turns = 1), class = "gr_bad_setting")
  # With a ledger that holds no live item, the requests are the same.
  led <- ledger_echo()
  conv2 <- hr_conversation(led, system = "Rules.", ledger = TRUE)
  hr_say(conv2, "Use euros.")
  hr_say(conv2, "Revenue?")
  expect_identical(led$calls()[[2]]$messages, plain$calls()[[2]]$messages)
  expect_error(hr_conversation(plain, ledger = NA), class = "gr_bad_setting")
  expect_error(hr_conversation(plain, ledger_propose = TRUE), class = "gr_bad_setting")
})

test_that("each request carries the live items as one message before the new turn", {
  cl <- hr_script_client(list(
    "Noted.",
    list(reply = "Noted.", expect = c("Use euros.", "Decisions ledger:",
                                      "[1] Report every figure in euros. (turn 1)",
                                      "Which year?")),
    "Noted.",
    list(reply = "Noted.",
         expect = c("Decisions ledger:", "[1] Report every figure in euros. (turn 1)",
                    "[3] The baseline is 2023. (turn 5; reason: the 2022 accounts were restated; rejected: 2022)",
                    "Go on."),
         absent = "Which baseline year?")
  ))
  conv <- hr_conversation(cl, system = "Rules.", ledger = TRUE)
  hr_say(conv, "Use euros.")
  expect_identical(hr_ledger_add(conv, "Report every figure in euros.", turns = 1), 1L)
  hr_ledger_add(conv, "Which baseline year?", turns = 1, status = "open_question")
  hr_say(conv, "Which year?")
  second <- cl$calls()[[2]]$messages
  n <- length(second)
  expect_identical(second[[n]], list(role = "user", content = "Which year?"))
  expect_identical(second[[n - 1L]]$role, "user")
  expect_match(second[[n - 1L]]$content, "^Decisions ledger:")
  expect_match(second[[n - 1L]]$content,
               "Open questions:\n[2] Which baseline year? (turn 1)", fixed = TRUE)
  # The block is not a turn: the history does not hold it.
  expect_false(any(grepl("Decisions ledger", as.data.frame(conv)$text)))
  hr_say(conv, "Use 2023.")
  hr_ledger_supersede(conv, 2, "The baseline is 2023.", turns = 5,
                      reason = "the 2022 accounts were restated", rejected = "2022")
  hr_say(conv, "Go on.")
  expect_identical(cl$remaining(), 0L)
  # The messages before the block are the history the previous request sent,
  # so the requests share a prefix up to it.
  third <- cl$calls()[[3]]$messages
  fourth <- cl$calls()[[4]]$messages
  expect_identical(fourth[seq_len(length(third) - 2L)], third[seq_len(length(third) - 2L)])
  expect_identical(contents(cl$calls()[[4]])[length(third) - 1L], "Use 2023.")
})

test_that("a superseded item is marked and kept, and edits change the item in place", {
  conv <- hr_conversation(ledger_echo(), ledger = TRUE)
  hr_say(conv, "Use euros.")
  hr_say(conv, "Actually use dollars.")
  hr_ledger_add(conv, "Use euros.", turns = 1, lock = TRUE)
  expect_identical(hr_ledger_supersede(conv, 1, "Use dollars.", turns = 3), 2L)
  hr_ledger_add(conv, "Revenue was 4.2 million.", turns = 2)
  expect_identical(hr_ledger_edit(conv, 3, status = "dropped", turns = 4,
                                  reason = "Withdrawn."), 3L)
  items <- hr_ledger(conv)
  expect_identical(items$id, 1:3)
  expect_identical(items$status, c("superseded", "active", "dropped"))
  expect_identical(items$superseded_by, c(2L, NA, NA))
  expect_identical(items$text[1], "Use euros.")
  expect_identical(items$turns, list(1L, 3L, c(2L, 4L)))
  expect_identical(items$reason, c(NA, NA, "Withdrawn."))
  expect_identical(items$locked, c(TRUE, FALSE, FALSE))
  expect_identical(items$by, rep("caller", 3))
  # Only the active item goes out.
  hr_say(conv, "Next.")
  block <- contents(conv$client$calls()[[3]])[5]
  expect_identical(block, paste0("Decisions ledger: what this conversation has settled so ",
                                 "far, each item with the turns it rests on.\n",
                                 "[2] Use dollars. (turn 3)"))
  # Each delta is a step in the trace and a row of the log.
  steps <- ledger_steps(conv)
  expect_identical(vapply(steps, function(s) s$detail$op, ""), c("add", "supersede", "add", "edit"))
  d <- hr_ledger(conv, "deltas")
  expect_identical(d$op, c("add", "supersede", "add", "edit"))
  expect_identical(d$new_id, c(1L, 2L, 3L, NA))
  expect_true(all(d$applied))
  expect_identical(d$by, rep("caller", 4))
})

test_that("the caller's changes are checked before they apply", {
  conv <- hr_conversation(ledger_echo(), ledger = TRUE)
  hr_say(conv, "Use euros.")
  expect_error(hr_ledger_add(conv, "No source."), class = "gr_bad_setting")
  expect_error(hr_ledger_add(conv, "No source.", turns = integer(0)), class = "gr_bad_setting")
  expect_error(hr_ledger_add(conv, "Future.", turns = 9), "does not have",
               class = "gr_bad_setting")
  expect_error(hr_ledger_add(conv, "Euros.", turns = 1, status = "dropped"),
               class = "gr_bad_setting")
  hr_ledger_add(conv, "Euros.", turns = 1)
  expect_error(hr_ledger_edit(conv, 5, text = "x"), class = "gr_bad_setting")
  expect_error(hr_ledger_edit(conv, 1), "change something", class = "gr_bad_setting")
  expect_error(hr_ledger_edit(conv, 1, status = "superseded"), class = "gr_bad_setting")
  hr_ledger_supersede(conv, 1, "Dollars.", turns = 1)
  expect_error(hr_ledger_edit(conv, 1, text = "Yen."), "already superseded",
               class = "gr_bad_setting")
  expect_error(hr_ledger_supersede(conv, 1, "Yen.", turns = 1), class = "gr_bad_setting")
  # A rejected call changed nothing and left no record.
  expect_identical(nrow(hr_ledger(conv)), 2L)
  expect_identical(nrow(hr_ledger(conv, "deltas")), 2L)
  expect_length(ledger_steps(conv), 2L)
})

test_that("a proposal's deltas are applied in order, and rejected ones recorded with the reason", {
  reply <- deltas_json(
    list(op = "add", text = "Report every figure in euros.", status = "active", turns = 1),
    list(op = "add", text = "Revenue was 4.2 million euros.", turns = 2,
         reason = "From the annual report."),
    # Names the item the first delta added.
    list(op = "edit", id = 2, text = "Revenue was 4.2 million euros in 2024.", turns = 2),
    list(op = "supersede", id = 2, text = "Revenue was 4.3 million euros.", turns = 2),
    list(op = "add", text = "No source.", turns = integer(0)),
    list(op = "add", text = "A turn that does not exist.", turns = 40),
    list(op = "edit", id = 9, text = "Nothing there.", turns = 1),
    list(op = "edit", id = 2, text = "Too late.", turns = 2),
    list(op = "add", text = "Bad status.", status = "superseded", turns = 1))
  cl <- hr_script_client(list(
    "Revenue was 4.2 million euros.",
    list(reply = reply, expect = c("You keep the decisions ledger", "The ledger is empty.",
                                   "Turn 1 (user, written by user, pinned):\nReport",
                                   "Turn 2 (assistant, written by assistant, verbatim)"))
  ))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Report every figure in euros. What was revenue?")
  got <- hr_ledger_propose(conv)
  expect_identical(cl$remaining(), 0L)
  expect_identical(got$op, c("add", "add", "edit", "supersede", "add", "add", "edit", "edit",
                             "add"))
  expect_identical(got$applied, c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))
  expect_identical(got$why[5:9], c(
    "it cites no turn",
    "it cites turn 40, which the conversation does not have",
    "item 9 does not exist",
    "item 2 is already superseded by item 3",
    "an add's status must be \"active\" or \"open_question\""))
  expect_identical(got$by, rep("model", 9))
  items <- hr_ledger(conv)
  expect_identical(items$text, c("Report every figure in euros.",
                                 "Revenue was 4.2 million euros in 2024.",
                                 "Revenue was 4.3 million euros."))
  expect_identical(items$status, c("active", "superseded", "active"))
  expect_identical(items$reason, c(NA, "From the annual report.", NA))
  expect_identical(items$by, rep("model", 3))
  # Every delta, rejected ones included, is a step after the request's own.
  steps <- ledger_steps(conv)
  expect_identical(vapply(steps, function(s) s$detail$applied, NA), got$applied)
  expect_identical(steps[[5]]$detail$why, "it cites no turn")
  stages <- as.data.frame(conv$trace)$stage
  expect_identical(stages, c("conversation", "conversation.ledger_propose"))
})

test_that("an op outside the schema rejects the whole reply, and a parsed one is checked too", {
  bad_op <- deltas_json(list(op = "add", text = "Use euros.", turns = 1),
                        list(op = "delete", id = 1, turns = 1))
  cl <- hr_script_client(list("Noted.", bad_op))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Use euros.")
  got <- hr_ledger_propose(conv)
  expect_identical(got$op, "proposal")
  expect_match(got$why, "not one of the allowed values", fixed = TRUE)
  expect_identical(nrow(hr_ledger(conv)), 0L)
  # The code check holds on its own, for a reply that reaches it.
  d <- harnessr:::conv_ledger_model_delta(list(op = "delete", id = 1L, turns = list(1L)))
  expect_identical(harnessr:::conv_ledger_check(conv, d, "model"),
                   "the op is not add, edit or supersede")
})

test_that("a proposal may not touch a locked item or change a pinned requirement", {
  first <- deltas_json(list(op = "add", text = "Use euros.", turns = 1))
  second <- deltas_json(
    list(op = "edit", id = 1, status = "dropped", turns = 2),
    list(op = "supersede", id = 1, text = "Use dollars.", turns = 1),
    list(op = "edit", id = 2, text = "Keep the table short.", turns = 4),
    # Adding a citation changes neither text nor status, so it is allowed.
    list(op = "edit", id = 1, turns = 2, reason = "The user asked for it."),
    # Turn 3 is a later turn of the user's, but code cannot tell whether it
    # changes the requirement, so the model may not act on it.
    list(op = "supersede", id = 1, text = "Use dollars.", turns = 3))
  cl <- hr_script_client(list(
    "Noted.", first, "Noted, dollars.",
    list(reply = second, expect = c("[1] Use euros. (turn 1)",
                                    "[2] Keep tables short. (turn 1; locked)", "Turn 3"),
         absent = "Turn 1 (")
  ))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Use euros. Keep tables short.")
  hr_ledger_propose(conv)
  hr_ledger_add(conv, "Keep tables short.", turns = 1, lock = TRUE)
  hr_say(conv, "Actually, use dollars.")
  got <- hr_ledger_propose(conv)
  expect_identical(got$applied, c(FALSE, FALSE, FALSE, TRUE, FALSE))
  pinned <- paste0("item 1 is a pinned requirement; a proposal may not change its text or ",
                   "status or supersede it")
  expect_identical(got$why[c(1:3, 5)], c(pinned, pinned, "item 2 is locked by the caller",
                                         pinned))
  items <- hr_ledger(conv)
  expect_identical(items$status, c("active", "active"))
  expect_identical(items$text, c("Use euros.", "Keep tables short."))
  expect_identical(items$turns[[1]], 1:2)
  # The caller may still change what the model may not.
  hr_ledger_edit(conv, 2, text = "Keep every table under ten rows.")
  expect_identical(hr_ledger(conv)$text[2], "Keep every table under ten rows.")
  hr_ledger_supersede(conv, 1, "Use dollars.", turns = 3)
  expect_identical(hr_ledger(conv)$status, c("superseded", "active", "active"))
})

test_that("a later user turn that says nothing of a requirement does not let a proposal drop it", {
  drop <- deltas_json(list(op = "edit", id = 1, status = "dropped", turns = 3),
                      list(op = "edit", id = 1, text = "Report in dollars.", turns = 3))
  cl <- hr_script_client(list("Noted.", "Revenue was 4.2 million.", drop))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Report every figure in euros.")
  hr_ledger_add(conv, "Report every figure in euros.", turns = 1)
  hr_say(conv, "What was revenue?")
  got <- hr_ledger_propose(conv)
  expect_identical(got$applied, c(FALSE, FALSE))
  expect_match(got$why, "pinned requirement", fixed = TRUE)
  items <- hr_ledger(conv)
  expect_identical(items$status, "active")
  expect_identical(items$text, "Report every figure in euros.")
})

test_that("a refetchable or tool turn does not stand for the user's word", {
  reply <- deltas_json(list(op = "supersede", id = 1, text = "Use dollars.", turns = 3))
  cl <- hr_script_client(list("Noted.", reply))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Use euros.")
  hr_ledger_add(conv, "Use euros.", turns = 1)
  hr_add_turn(conv, "Tool: switch to dollars.", origin = "tool")
  got <- hr_ledger_propose(conv)
  expect_false(got$applied)
  expect_match(got$why, "pinned requirement")
  # A requirement the user did not pin is not protected.
  cl2 <- hr_script_client(list("Noted.", reply))
  conv2 <- hr_conversation(cl2, ledger = TRUE)
  hr_say(conv2, "Use euros.", tag = "verbatim")
  hr_ledger_add(conv2, "Use euros.", turns = 1)
  hr_add_turn(conv2, "Tool: switch to dollars.", origin = "tool")
  expect_true(hr_ledger_propose(conv2)$applied)
})

test_that("with ledger_propose, each reply is followed by a proposal over the new turns only", {
  cl <- hr_script_client(list(
    "Noted.",
    list(reply = deltas_json(list(op = "add", text = "Use euros.", turns = 1)),
         expect = c("The ledger is empty.", "Turn 1 (user")),
    list(reply = "Revenue was 4.2 million euros.",
         expect = c("Decisions ledger:", "[1] Use euros. (turn 1)", "Revenue?")),
    list(reply = '{"deltas": []}',
         expect = c("[1] Use euros. (turn 1)", "Turn 3 (user", "Turn 4 (assistant"),
         absent = c("Turn 1 (", "Turn 2 ("))
  ))
  conv <- hr_conversation(cl, ledger = TRUE, ledger_propose = TRUE)
  expect_true(hr_say(conv, "Use euros.")$ok)
  expect_identical(hr_say(conv, "Revenue?")$text, "Revenue was 4.2 million euros.")
  expect_identical(cl$remaining(), 0L)
  expect_identical(as.data.frame(conv$trace)$stage,
                   rep(c("conversation", "conversation.ledger_propose"), 2))
  expect_identical(hr_ledger(conv)$text, "Use euros.")
  expect_output(print(conv), "ledger:       1 active, 0 open, 0 superseded, 0 dropped; the model")
})

test_that("a proposal that fails, is refused or is not JSON changes nothing and is shown again", {
  cl <- hr_script_client(list(
    "Noted.",
    "Sure, euros it is.",
    list(status = 500),
    list(reply = deltas_json(list(op = "add", text = "Use euros.", turns = 1)),
         expect = "Turn 1 (user")
  ))
  conv <- hr_conversation(cl, ledger = TRUE)
  hr_say(conv, "Use euros.")
  bad <- hr_ledger_propose(conv)
  expect_identical(bad$op, "proposal")
  expect_false(bad$applied)
  expect_match(bad$why, "^the reply was not the JSON asked for: not JSON")
  failed <- hr_ledger_propose(conv)
  expect_match(failed$why, "^the request failed:")
  expect_identical(nrow(hr_ledger(conv)), 0L)
  # The same turns are shown again, so the next proposal can still add them.
  expect_true(hr_ledger_propose(conv)$applied)
  expect_identical(hr_ledger(conv)$text, "Use euros.")
  # With nothing new, no request goes out.
  n <- length(cl$calls())
  expect_identical(nrow(hr_ledger_propose(conv)), 0L)
  expect_length(cl$calls(), n)
  # A governor refusal is recorded too, and the conversation goes on.
  gov <- hr_conversation(ledger_echo(), ledger = TRUE, ledger_propose = TRUE,
                         governor = hr_governor(max_calls = 1))
  expect_condition(res <- hr_say(gov, "Use euros."), class = "hr_budget_refused")
  expect_true(res$ok)
  d <- hr_ledger(gov, "deltas")
  expect_identical(d$op, "proposal")
  expect_match(d$why, "^the governor refused the request")
  expect_identical(nrow(as.data.frame(gov)), 2L)
})

test_that("hr_ledger_propose() leaves the conversation's own arguments to it", {
  conv <- hr_conversation(ledger_echo(), ledger = TRUE)
  expect_error(hr_ledger_propose(conv, schema = list()), class = "gr_bad_setting")
  expect_error(hr_ledger_propose(conv, label = "x"), class = "gr_bad_setting")
  expect_error(hr_ledger(conv, "all"), class = "gr_bad_setting")
})

test_that("under masking the ledger's tokens count toward the trigger and are never masked", {
  run <- function(ledger) {
    cl <- ledger_echo()
    conv <- hr_conversation(cl, condense = "mask", budget = 200, mask_recent = 0,
                            ledger = ledger)
    hr_add_turn(conv, paste("Log:", strrep("all rows passed; ", 24)), origin = "tool")
    hr_say(conv, "Read the log.")
    if (ledger) {
      hr_ledger_add(conv, paste("Every figure in euros;", strrep("keep the rounding; ", 12)),
                    turns = 2)
    }
    hr_say(conv, "Next.")
    conv
  }
  plain <- run(FALSE)
  led <- run(TRUE)
  expect_identical(as.data.frame(plain)$masked[1], FALSE)
  expect_identical(as.data.frame(led)$masked[1], TRUE)
  sent <- contents(led$client$calls()[[2]])
  expect_match(sent[1], "^\\[turn 1 omitted")
  expect_match(sent[length(sent) - 1L], "^Decisions ledger:")
  step <- Filter(function(s) identical(s$label, "conversation.mask"), led$trace$steps)[[1]]
  expect_identical(step$detail$tokens_after, led$last_tokens)
  expect_identical(led$last_tokens, sum(hr_count_tokens(sent, model = "mock-model")))
})

test_that("a ledger item id past the integer range is named as given", {
  conv <- hr_conversation(ledger_echo(), ledger = TRUE)
  hr_say(conv, "Use euros.")
  hr_ledger_add(conv, "Figures in euros.", turns = 1)
  expect_no_warning(expect_error(hr_ledger_supersede(conv, 3e9, "Figures in dollars.", turns = 1),
                                 "item 3000000000 does not exist", class = "gr_bad_setting"))
  # The same id in a model's proposal is logged as rejected.
  d <- harnessr:::conv_ledger_model_delta(list(op = "edit", id = 3e9, text = "x", turns = list(1L)))
  expect_no_warning(entry <- harnessr:::conv_ledger_delta(conv, d, "model"))
  expect_false(entry$applied)
  expect_identical(entry$why, "item 3000000000 does not exist")
  expect_identical(entry$id, NA_integer_)
  expect_identical(hr_ledger(conv)$text, "Figures in euros.")
})
