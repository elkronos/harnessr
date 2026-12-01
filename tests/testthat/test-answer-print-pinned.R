# test-answer-print-pinned.R: print() of a full, a partial and a not-found
# answer, pinned line for line as it read at 9922c70.
#
# gr_answer_notes() and print.gr_answer() share one source for the wording and
# the reasons. These tests hold print's output still while the two are joined,
# and after: a change to the wording must change this file on purpose.
# Everything here runs offline, with no key.

pin_answer <- function(text, partial = FALSE, notes = list(), signature = "all|1|none") {
  a <- new_answer(text, "stuff", "What was revenue in 2024?", chunks_used = 1L,
                  trace = NULL, partial = partial, notes = notes)
  a$signature <- signature
  a
}

pin_head <- function(partial = FALSE) {
  c(sprintf("<gr_answer> reader=stuff%s", if (partial) " (PARTIAL)" else ""),
    "  Q: What was revenue in 2024?", "  ---")
}

test_that("a full answer prints as it did", {
  expect_identical(capture.output(print(pin_answer("Revenue was 45.2 million."))),
                   c(pin_head(), "Revenue was 45.2 million. ", "  ---"))
})

test_that("a not-found answer prints as it did, after a whole read and after part of one", {
  expect_identical(capture.output(print(pin_answer("NOT_IN_DOCUMENT"))),
                   c(pin_head(), "Not found in the document.", "  ---"))
  expect_identical(capture.output(print(pin_answer("NOT_IN_DOCUMENT", signature = "topk|1|none"))),
                   c(pin_head(), "Not found in the part of the document that was read.",
                     "  ---"))
})

test_that("a partial answer prints its reasons as it did", {
  a <- pin_answer("Revenue was 45.2 million.", partial = TRUE,
                  notes = list(failed_calls = 2, dropped_chunks = 3, merge_ok = FALSE,
                               unread_pages = c(4L, 7L)))
  expect_identical(capture.output(print(a)),
                   c(pin_head(TRUE), "Revenue was 45.2 million. ", "  ---",
                     paste0("  Partial because: 2 request(s) failed; 3 chunk(s) did not fit; ",
                            "page(s) never read: 4, 7; the answers could not be merged")))
  nf <- pin_answer("NOT_IN_DOCUMENT", partial = TRUE, notes = list(error = "HTTP 401: bad key"))
  expect_identical(capture.output(print(nf)),
                   c(pin_head(TRUE), "Not found in the part of the document that was read.",
                     "  ---", "  Partial because: first error: HTTP 401: bad key"))
  bare <- pin_answer("Revenue was 45.2 million.", partial = TRUE)
  expect_identical(capture.output(print(bare)),
                   c(pin_head(TRUE), "Revenue was 45.2 million. ", "  ---",
                     "  Partial because: see $notes"))
})

test_that("answers from gr_read() print as they did, apart from the cost line", {
  ch <- suppressMessages(gr_segment(gr_example(), list(method = "sentence", max_tokens = 400)))
  read <- function(q, fn) suppressMessages(gr_read(ch, q, hr_mock_client(fn), "stuff"))
  shown <- function(a) {
    out <- capture.output(print(a))
    # The third line counts calls and tokens and names the price date, which
    # moves with the calendar.
    expect_match(out[3], "^  1 model call\\(s\\), ")
    out[-3]
  }
  full <- read("What was revenue?", function(m, p) "Revenue was 45.2 million [chunk 1].")
  expect_identical(shown(full),
                   c("<gr_answer> reader=stuff", "  Q: What was revenue?", "  ---",
                     "Revenue was 45.2 million [chunk 1]. ", "  ---",
                     "  Evidence: chunk 1, chunk 2"))
  nf <- read("Who audited the accounts?", function(m, p) "NOT_IN_DOCUMENT")
  expect_identical(shown(nf),
                   c("<gr_answer> reader=stuff", "  Q: Who audited the accounts?", "  ---",
                     "Not found in the document.", "  ---", "  Evidence: chunk 1, chunk 2"))
  bad <- read("What was revenue?", function(m, p) stop("no connection"))
  expect_identical(shown(bad),
                   c("<gr_answer> reader=stuff (PARTIAL)", "  Q: What was revenue?", "  ---",
                     "Not found in the part of the document that was read.", "  ---",
                     "  Partial because: first error: no connection"))
})
