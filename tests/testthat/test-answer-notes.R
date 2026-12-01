# test-answer-notes.R: gr_answer_notes() says what print() says.
#
# Each answer is printed, and the not-found sentence and the "Partial because"
# line are read back from that output, so the notes are checked against what a
# person sees in the console, not against the shared internal helper alone.
# Everything here runs offline, with no key.

notes_answer <- function(text, partial = FALSE, notes = list(), signature = "all|1|none") {
  a <- new_answer(text, "stuff", "What was revenue in 2024?", chunks_used = 1L,
                  trace = NULL, partial = partial, notes = notes)
  a$signature <- signature
  a
}

# The answer line and the reasons as print() shows them.
printed <- function(a) {
  out <- capture.output(print(a))
  why <- grep("^  Partial because: ", out, value = TRUE)
  list(said = out[which(out == "  ---")[1] + 1L],
       why = if (length(why)) sub("^  Partial because: ", "", why) else NA_character_)
}

expect_notes_match_print <- function(a) {
  n <- gr_answer_notes(a)
  p <- printed(a)
  if (n$not_found) expect_identical(n$not_found_wording, p$said)
  else expect_identical(paste0(a$answer, " "), p$said)
  if (n$partial) {
    expect_identical(if (length(n$reasons)) paste(n$reasons, collapse = "; ") else "see $notes",
                     p$why)
  } else {
    expect_identical(p$why, NA_character_)
    expect_identical(n$reasons, character(0))
  }
  invisible(n)
}

test_that("a full answer's notes say full, as print() does", {
  n <- expect_notes_match_print(notes_answer("Revenue was 45.2 million."))
  expect_identical(n, list(status = "full", partial = FALSE, not_found = FALSE,
                           reasons = character(0), not_found_wording = NA_character_))
})

test_that("a not-found answer's notes hold print()'s wording", {
  whole <- expect_notes_match_print(notes_answer("NOT_IN_DOCUMENT"))
  expect_identical(whole$status, "not_found")
  expect_identical(whole$not_found_wording, "Not found in the document.")
  some <- expect_notes_match_print(notes_answer("NOT_IN_DOCUMENT", signature = "topk|1|none"))
  expect_identical(some$status, "not_found")
  expect_identical(some$not_found_wording,
                   "Not found in the part of the document that was read.")
  expect_identical(some$reasons, character(0))
})

test_that("the stronger not-found wording needs an all| signature and a full read", {
  # As the help says: new_answer() sets no signature, so even a reader that
  # read every chunk gets the weaker sentence; a partial read gets it too.
  bare <- new_answer("NOT_IN_DOCUMENT", "my_reader", "q?", chunks_used = 1:3,
                     trace = hr_trace())
  expect_null(bare$signature)
  n <- expect_notes_match_print(bare)
  expect_identical(n$not_found_wording,
                   "Not found in the part of the document that was read.")
  cut <- expect_notes_match_print(notes_answer("NOT_IN_DOCUMENT", partial = TRUE))
  expect_identical(cut$not_found_wording,
                   "Not found in the part of the document that was read.")
})

test_that("a partial answer's notes hold print()'s reasons, one per element", {
  a <- notes_answer("Revenue was 45.2 million.", partial = TRUE,
                    notes = list(failed_calls = 2, dropped_chunks = 3, merge_ok = FALSE,
                                 unread_pages = c(4L, 7L)))
  n <- expect_notes_match_print(a)
  expect_identical(n$status, "partial")
  expect_identical(n$reasons, c("2 request(s) failed", "3 chunk(s) did not fit",
                                "page(s) never read: 4, 7",
                                "the answers could not be merged"))
  expect_true(is.na(n$not_found_wording))
  # Partial and not found at once: the status says partial, and the wording
  # is the one print() shows.
  both <- expect_notes_match_print(notes_answer("NOT_IN_DOCUMENT", partial = TRUE,
                                                notes = list(error = "HTTP 401: bad key")))
  expect_identical(both$status, "partial")
  expect_true(both$not_found)
  expect_identical(both$reasons, "first error: HTTP 401: bad key")
  # No reason in the notes: print() says "see $notes" and the list is empty.
  bare <- expect_notes_match_print(notes_answer("Revenue was 45.2 million.", partial = TRUE))
  expect_identical(bare$reasons, character(0))
})

test_that("answers from gr_read() give the notes print() shows", {
  ch <- suppressMessages(gr_segment(gr_example(), list(method = "sentence", max_tokens = 400)))
  read <- function(q, fn) suppressMessages(gr_read(ch, q, hr_mock_client(fn), "stuff"))
  full <- read("What was revenue?", function(m, p) "Revenue was 45.2 million [chunk 1].")
  expect_identical(expect_notes_match_print(full)$status, "full")
  nf <- read("Who audited the accounts?", function(m, p) "NOT_IN_DOCUMENT")
  n <- expect_notes_match_print(nf)
  expect_identical(n$status, "not_found")
  expect_identical(n$not_found_wording, "Not found in the document.")
  bad <- read("What was revenue?", function(m, p) stop("no connection"))
  n <- expect_notes_match_print(bad)
  expect_identical(n$status, "partial")
  expect_identical(n$reasons, "first error: no connection")
  expect_identical(n$not_found_wording,
                   "Not found in the part of the document that was read.")
})

test_that("the notes have stable names and types", {
  n <- gr_answer_notes(notes_answer("NOT_IN_DOCUMENT", partial = TRUE,
                                    notes = list(failed_calls = 1)))
  expect_type(n, "list")
  expect_named(n, c("status", "partial", "not_found", "reasons", "not_found_wording"))
  expect_type(n$status, "character")
  expect_length(n$status, 1L)
  expect_type(n$partial, "logical")
  expect_type(n$not_found, "logical")
  expect_type(n$reasons, "character")
  expect_type(n$not_found_wording, "character")
  expect_length(n$not_found_wording, 1L)
})

test_that("anything but an answer is an error of class gr_bad_answer", {
  expect_error(gr_answer_notes("NOT_IN_DOCUMENT"), class = "gr_bad_answer")
  expect_error(gr_answer_notes(list(answer = "x", partial = FALSE)), class = "gr_bad_answer")
  expect_error(gr_answer_notes(NULL), class = "gr_bad_answer")
  expect_error(gr_answer_notes(data.frame(answer = "x")), "data.frame")
})
