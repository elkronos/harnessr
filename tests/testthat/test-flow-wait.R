# test-flow-wait.R: a step of a flow that waits for a person.

letter <- function(dir, log = new.env(), suffix = "none", workers = 1L) {
  hr_flow(draft = hr_step("draft", build = function(p) function(input, ctx) {
    log$drafts <- c(log$drafts, input)
    paste0("Dear ", input, if (p$suffix != "none") p$suffix)
  }, params = list(suffix = suffix), schema = hr_schema(hr_param("suffix", "string", default = "none"))),
  send = hr_node(hr_step("send", function(input, ctx) {
    log$sent <- c(log$sent, input)
    paste("sent:", input)
  }), after = "draft", wait_for = "person"),
  other = hr_node(hr_step("other", function(input, ctx) {
    log$other <- c(log$other, 1)
    "other"
  }), after = "draft"),
  end = hr_node(hr_step("end", function(input, ctx) input), after = c("send", "other")),
  name = "letter", save_dir = dir, workers = workers, max_usd = 1)
}

test_that("a flow waits for a person, runs what it can, and goes on after the answer", {
  dir <- withr::local_tempdir()
  log <- new.env()
  err <- expect_error(letter(dir, log)$run("Ada", list()), "waits for a person", class = "hr_flow_waits")
  expect_identical(err$steps, "send")
  expect_null(log$sent)
  expect_length(log$other, 1L)
  # Asking again changes nothing.
  expect_error(letter(dir, log)$run("Ada", list()), class = "hr_flow_waits")
  asked <- hr_flow_waiting(dir)
  expect_identical(nrow(asked), 1L)
  expect_identical(c(asked$flow, asked$step), c("letter", "send"))
  expect_identical(asked$input[[1]], "Dear Ada")
  row <- hr_flow_answer(dir, "send")
  expect_identical(row$step, "send")
  expect_identical(nrow(hr_flow_waiting(dir)), 0L)
  expect_identical(letter(dir, log)$run("Ada", list()), list(send = "sent: Dear Ada", other = "other"))
  expect_identical(log$sent, "Dear Ada")
  expect_length(log$drafts, 1L)
  expect_length(log$other, 1L)
})

test_that("a person can change the input or refuse, and an answer serves one question", {
  dir <- withr::local_tempdir()
  log <- new.env()
  run <- function(item, ...) letter(dir, log, ...)$run(item, list())
  expect_error(run("Ada"), class = "hr_flow_waits")
  hr_flow_answer(dir, "send", value = "Hello Ada")
  expect_identical(run("Ada")$send, "sent: Hello Ada")
  # Another item, and the same item with another draft, are asked anew.
  expect_error(run("Bob"), class = "hr_flow_waits")
  expect_error(run("Ada", suffix = "!"), class = "hr_flow_waits")
  expect_error(hr_flow_answer(dir, "send"), "Say which", class = "gr_bad_setting")
  asked <- hr_flow_waiting(dir)
  bob <- asked$run[vapply(asked$input, identical, NA, "Dear Bob")]
  # A new draft for the same item takes the place of the question before it.
  expect_error(run("Ada", suffix = "?"), class = "hr_flow_waits")
  expect_setequal(unlist(hr_flow_waiting(dir)$input), c("Dear Bob", "Dear Ada?"))
  hr_flow_answer(dir, "send", approve = FALSE, note = "not Bob", run = bob)
  expect_error(run("Bob"), "said no to step 'send' (not Bob)", fixed = TRUE, class = "hr_flow_refused")
  expect_identical(log$sent, "Hello Ada")
  hr_flow_answer(dir, "send", run = bob)
  expect_identical(run("Bob")$send, "sent: Dear Bob")
  expect_error(hr_flow_answer(dir, "send", run = bob), "Nothing waits", class = "gr_bad_setting")
  expect_lt(max(nchar(list.files(dir, recursive = TRUE))), 100L)
  expect_error(hr_flow_answer(dir, "nosuch"), "Nothing waits", class = "gr_bad_setting")
  expect_error(hr_flow_answer(dir, "send", approve = NA), "approve", class = "gr_bad_setting")
})

test_that("a wait inside a loop asks each time round, with several workers too", {
  dir <- withr::local_tempdir()
  flow <- hr_flow(a = hr_step("a", function(input, ctx) input + 1),
                  look = hr_node(hr_step("look", function(input, ctx) input), wait_for = "person"),
                  more = hr_node(hr_step("more", function(input, ctx) input), back_to = "a", max_times = 5,
                                 when = function(x) x < 3),
                  name = "round", max_usd = 1, save_dir = dir, workers = 2)
  seen <- numeric(0)
  repeat {
    got <- tryCatch(flow$run(0, list()), hr_flow_waits = function(e) NULL)
    if (!is.null(got)) break
    seen <- c(seen, hr_flow_waiting(dir)$input[[1]])
    hr_flow_answer(dir, "look")
  }
  expect_identical(got, 3)
  expect_identical(seen, c(1, 2, 3))
})

test_that("a wait needs a folder to go on from", {
  s <- hr_step("s", function(input, ctx) input)
  expect_error(hr_flow(hr_node(s, wait_for = "person"), name = "f"), "save_dir", class = "hr_bad_flow")
  expect_error(hr_node(s, wait_for = "model"), "wait_for", class = "hr_bad_flow")
  expect_output(print(hr_node(s, wait_for = "person")), "once a person says so")
  expect_identical(nrow(hr_flow_waiting(withr::local_tempdir())), 0L)
})

test_that("a question or an answer with a credential in it is not saved", {
  dir <- withr::local_tempdir()
  withr::local_envvar(OPENAI_API_KEY = "sk-notreal-12345678")
  flow <- function(text) hr_flow(a = hr_step("a", function(input, ctx) input), save_dir = dir, name = "f",
                                 b = hr_node(hr_step("b", function(input, ctx) input), wait_for = "person"))
  expect_error(suppressWarnings(flow()$run("key sk-notreal-12345678", list())), "credential", class = "hr_flow_unsaved")
  expect_identical(nrow(hr_flow_waiting(dir)), 0L)
  expect_error(flow()$run("fine", list()), class = "hr_flow_waits")
  expect_error(hr_flow_answer(dir, "b", value = "sk-notreal-12345678"), "credential", class = "gr_bad_setting")
  files <- list.files(dir, "rds$", recursive = TRUE, full.names = TRUE)
  expect_no_match(unlist(lapply(files, function(f) unlist(readRDS(f)))), "notreal", fixed = TRUE)
})

test_that("a question a crash cut short is asked again", {
  dir <- withr::local_tempdir()
  expect_error(letter(dir)$run("Ada", list()), class = "hr_flow_waits")
  file <- list.files(dir, "^ask-", recursive = TRUE, full.names = TRUE)
  writeBin(readBin(file, "raw", 20L), file)
  expect_identical(nrow(hr_flow_waiting(dir)), 0L)
  expect_error(letter(dir)$run("Ada", list()), class = "hr_flow_waits")
  expect_identical(hr_flow_waiting(dir)$input[[1]], "Dear Ada")
})

test_that("a refusal can be changed after an earlier refusal of another input", {
  dir <- withr::local_tempdir()
  run <- function(...) letter(dir, ...)$run("Ada", list())
  expect_error(run(), class = "hr_flow_waits")
  hr_flow_answer(dir, "send", approve = FALSE)
  expect_error(run(), class = "hr_flow_refused")
  expect_error(run(suffix = "!"), class = "hr_flow_waits")
  # The answer goes with its question.
  expect_length(list.files(dir, "^answer-", recursive = TRUE), 0L)
  hr_flow_answer(dir, "send", approve = FALSE)
  expect_error(run(suffix = "!"), class = "hr_flow_refused")
  hr_flow_answer(dir, "send", approve = TRUE)
  expect_identical(run(suffix = "!")$send, "sent: Dear Ada!")
  # An approved answer is kept when the step asks about something else.
  expect_error(run(suffix = "?"), class = "hr_flow_waits")
  expect_identical(run(suffix = "!")$send, "sent: Dear Ada!")
})
