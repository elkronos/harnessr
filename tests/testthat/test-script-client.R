# test-script-client.R: hr_script_client() plays a script of replies, one per
# request, and checks each request against the expectations of its turn: an
# error of class hr_script_mismatch naming the turn, or a collected problem.

user_msg <- function(text) list(list(role = "user", content = text))

test_that("replies are played in order, one turn per request", {
  cl <- hr_script_client(list("first", list(reply = "second"), list()))
  expect_s3_class(cl, "hr_script_client")
  expect_s3_class(cl, "gr_mock_client")
  expect_identical(cl$remaining(), 3L)
  texts <- vapply(1:3, function(i) hr_call(cl, sprintf("q%d", i))$text, character(1))
  # A turn with no reply gets the mock's default reply.
  expect_identical(texts, c("first", "second", "mock answer"))
  expect_identical(cl$remaining(), 0L)
  expect_length(cl$calls(), 3L)
  expect_identical(cl$calls()[[2]]$messages[[1]]$content, "q2")
  expect_identical(nrow(cl$expect_failures()), 0L)
  # $reset() starts the script again.
  cl$reset()
  expect_identical(cl$remaining(), 3L)
  expect_length(cl$calls(), 0L)
  expect_identical(hr_call(cl, "again")$text, "first")
})

test_that("expect strings must appear in order, else a classed error names the turn", {
  msgs <- list(list(role = "system", content = "Use euros."),
               list(role = "user", content = "Revenue table: 4.2 million."),
               list(role = "assistant", content = "Noted."),
               list(role = "user", content = "What was revenue?"))
  ok <- hr_script_client(list(
    list(reply = "4.2", expect = c("Use euros.", "Revenue table", "What was revenue?"))))
  expect_identical(hr_call(ok, msgs)$text, "4.2")
  # Two strings in the same message, in order, meet the expectation.
  same <- hr_script_client(list(list(expect = c("Revenue", "table"))))
  expect_true(hr_call(same, msgs)$ok)

  # Out of order: both are in the request, but not in this order.
  wrong <- hr_script_client(list("a", list(reply = "b", expect = c("What was revenue?",
                                                                    "Use euros."))))
  expect_true(hr_call(wrong, "warm up")$ok)
  err <- tryCatch(hr_call(wrong, msgs), error = function(e) e)
  expect_s3_class(err, "hr_script_mismatch")
  expect_identical(err$turn, 2L)
  expect_match(conditionMessage(err), "^Turn 2 of the script: ")
  expect_match(conditionMessage(err), "\"Use euros.\" is in the request, but not in message 4",
               fixed = TRUE)
  expect_length(err$problems, 1L)
  # The mismatch is recorded as well.
  expect_identical(wrong$expect_failures()$turn, 2L)

  missing <- hr_script_client(list(list(expect = c("Use euros.", "dollars"))))
  err <- tryCatch(hr_call(missing, msgs), hr_script_mismatch = function(e) e)
  expect_identical(err$problems, "\"dollars\" is not in the request")
})

test_that("absent strings must not be in any message", {
  cl <- hr_script_client(list(list(absent = c("secret", "token")),
                              list(absent = "secret")), on_mismatch = "collect")
  expect_true(hr_call(cl, "nothing to hide")$ok)
  msgs <- list(list(role = "user", content = "the secret is 42"),
               list(role = "assistant", content = "ok"),
               list(role = "user", content = "repeat the secret"))
  res <- hr_call(cl, msgs)
  # Collected, and the reply goes out as scripted.
  expect_true(res$ok)
  expect_identical(res$text, "mock answer")
  f <- cl$expect_failures()
  expect_identical(f$turn, 2L)
  expect_identical(f$problem, "\"secret\" is in message 1, 3, and should not be in the request")
})

test_that("match and absent read only the text of content parts", {
  turn <- list(absent = c("text", "example.org"), match = "^hello\nworld$")
  msg <- list(list(role = "user", content = list(
    list(type = "text", text = "hello"),
    list(type = "image_url", image_url = list(url = "https://example.org/a.png")),
    list(type = "text", text = "world"))))
  expect_identical(harnessr:::script_message_text(msg[[1]]), "hello\nworld")
  expect_identical(harnessr:::script_problems(turn, msg), character(0))
  # A string is read as it is.
  expect_identical(harnessr:::script_message_text(list(content = "a\nb")), "a\nb")
})

test_that("content parts sent through hr_call() reach the checks as their text", {
  cl <- hr_script_client(list(list(absent = "text", match = "^hello\nworld$", reply = "ok")),
                         on_mismatch = "collect")
  msg <- list(list(role = "user", content = list(list(type = "text", text = "hello"),
                                                 list(type = "text", text = "world"))))
  expect_identical(hr_call(cl, msg)$text, "ok")
  expect_identical(nrow(cl$expect_failures()), 0L)
  # The request carries the same text, not the R source of the parts.
  expect_identical(cl$calls()[[1]]$messages[[1]]$content, "hello\nworld")
})

test_that("match is checked against the latest user message only", {
  cl <- hr_script_client(list(list(reply = "yes", match = "^And .*2023\\?$")),
                         on_mismatch = "collect")
  msgs <- list(list(role = "system", content = "And in 2023?"),
               list(role = "user", content = "What was revenue?"),
               list(role = "assistant", content = "And in 2023?"))
  hr_call(cl, msgs)
  expect_identical(cl$expect_failures()$problem,
                   "the latest user message does not match \"^And .*2023\\?$\"")
  cl$reset()
  hr_call(cl, c(msgs, user_msg("And in 2023?")))
  expect_identical(nrow(cl$expect_failures()), 0L)
})

test_that("a turn can script an HTTP status and the usage the reply reports", {
  cl <- hr_script_client(list(list(status = 429), list(status = 400),
                              list(reply = "fine", usage = list(input = 120, output = 7,
                                                                cached_input = 100)),
                              list(reply = "counted", usage = list(cached_input = 3))))
  r1 <- hr_call(cl, "a")
  expect_false(r1$ok)
  expect_identical(r1$status, 429L)
  expect_true(r1$retryable)
  r2 <- hr_call(cl, "b")
  expect_identical(r2$status, 400L)
  expect_false(r2$retryable)
  expect_match(r2$error, "HTTP 400 from the script client, turn 2", fixed = TRUE)
  r3 <- hr_call(cl, "c")
  expect_identical(r3$usage$input, 120L)
  expect_identical(r3$usage$output, 7L)
  expect_identical(r3$usage$cached_input, 100L)
  expect_identical(r3$usage$provenance, "reported")
  # Counts left out are counted locally.
  r4 <- hr_call(cl, "d")
  expect_identical(r4$usage$cached_input, 3L)
  expect_identical(r4$usage$output, sum(hr_count_tokens("counted")))
  expect_false(identical(r4$usage$provenance, "reported"))
})

test_that("a request past the script is a mismatch unless a fallback answers it", {
  cl <- hr_script_client(list("only"))
  hr_call(cl, "one")
  err <- tryCatch(hr_call(cl, "two"), hr_script_mismatch = function(e) e)
  expect_identical(err$turn, 2L)
  expect_identical(err$problems, "the script has 1 turn(s) and no fallback")

  loose <- hr_script_client(list("only"), on_mismatch = "collect")
  hr_call(loose, "one")
  res <- hr_call(loose, "two")
  expect_false(res$ok)
  expect_match(res$error, "request 2 has no reply", fixed = TRUE)
  expect_identical(loose$expect_failures()$turn, 2L)

  fb <- hr_script_client(list("only"), fallback = function(messages, params) "spare")
  hr_call(fb, "one")
  expect_identical(hr_call(fb, "two")$text, "spare")
  expect_identical(hr_call(fb, "three")$text, "spare")
  expect_identical(nrow(fb$expect_failures()), 0L)
  expect_identical(fb$remaining(), 0L)
})

test_that("a request the cache answers takes no turn of the script", {
  cache <- hr_cache(withr::local_tempdir())
  cl <- hr_cache_client(hr_script_client(list("first", "second")), cache)
  expect_identical(hr_call(cl, "same")$text, "first")
  again <- hr_call(cl, "same")
  expect_true(again$cached)
  expect_identical(again$text, "first")
  expect_identical(cl$remaining(), 1L)
  expect_identical(hr_call(cl, "different")$text, "second")
})

test_that("a scripted conversation checks every request it sends", {
  cl <- hr_script_client(list(
    "Noted.",
    list(reply = "4.2 million euros.", expect = c("Report in euros.", "Noted.", "Revenue?")),
    list(reply = "Up 0.3 million.", match = "2023", absent = "dollars")
  ))
  conv <- hr_conversation(cl, system = "Be brief.")
  hr_say(conv, "Report in euros.")
  hr_say(conv, "Revenue?")
  hr_say(conv, "And against 2023?")
  expect_identical(cl$remaining(), 0L)
  expect_identical(nrow(cl$expect_failures()), 0L)
  # A fourth request has no turn, and stops the run.
  expect_error(hr_say(conv, "And 2022?"), class = "hr_script_mismatch")
})

test_that("bad scripts and settings are classed errors that name the turn", {
  bad <- function(script, ...) expect_error(hr_script_client(script, ...), class = "gr_bad_setting")
  bad("not a list")
  bad(list(NA_character_))
  bad(list(list(answer = "x")))
  bad(list(list("unnamed")))
  bad(list(list(reply = 1)))
  bad(list(list(status = 99)))
  bad(list(list(status = 200.5)))
  bad(list(list(usage = list(input = -1))))
  bad(list(list(usage = list(tokens = 1))))
  bad(list(list(match = "(")))
  bad(list(list(expect = character(0))))
  bad(list(list(absent = c("a", NA))))
  bad(list(), fallback = "x")
  bad(list(), on_mismatch = "warn")
  expect_error(hr_script_client(list("a", list(status = 0))), "^Turn 2 of `script`")
})

test_that("a turn's field given twice is refused", {
  expect_error(hr_script_client(list(list(reply = "a", reply = "b"))), "once", class = "gr_bad_setting")
  expect_error(hr_script_client(list(list(reply = "a", usage = list(input = 1, input = 2)))), "once",
               class = "gr_bad_setting")
})
