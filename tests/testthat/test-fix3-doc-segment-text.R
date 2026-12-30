# sentences_of() saw a sentence end only before spaces or tabs: not before a
# single line break, and not when a closing quote or bracket followed the stop.

test_that("a sentence that ends at a line end is split from the next", {
  so <- function(x, ...) harnessr:::sentences_of(x, ...)
  # Before: "First one.\nSecond one." was one unit.
  expect_identical(so("First one.\nSecond one. Third."),
                   c("First one.", "Second one.", "Third."))
  expect_identical(so("First one. \n  Second one.\r\nThird."),
                   c("First one.", "Second one.", "Third."))
  # The same text gives the same units however its lines wrap.
  flat <- "The trial ran for a year. It enrolled 120 people. Most stayed. Was it blind? Yes."
  wrapped <- "The trial ran for a year.\nIt enrolled 120\npeople. Most stayed.\nWas it blind?\nYes."
  expect_length(so(flat), 5L)
  expect_identical(gsub("\n", " ", so(wrapped)), so(flat))
  # A wrap inside a sentence is no sentence end: lower case, abbreviation, decimal.
  expect_identical(so("We saw this, e.g.\nthe first one.\nthen more with Dr.\nSmith and Fig.\n2."),
                   "We saw this, e.g.\nthe first one.\nthen more with Dr.\nSmith and Fig.\n2.")
  # A blank line still ends a sentence, with or without a stop before it.
  expect_identical(so("A heading\n\nFirst one.\n\nsecond one."),
                   c("A heading", "First one.", "second one."))
})

test_that("a closing quote or bracket after the stop stays with its sentence", {
  so <- function(x, ...) harnessr:::sentences_of(x, ...)
  # Before: one unit each.
  expect_identical(so("\"Quoted start.\" Next."), c("\"Quoted start.\"", "Next."))
  expect_identical(so("“Quoted start.” Next one. ‘Is it?’\nYes."),
                   c("“Quoted start.”", "Next one.", "‘Is it?’", "Yes."))
  expect_identical(so("(See the appendix.) Then we go on. [Not shown.] End."),
                   c("(See the appendix.)", "Then we go on.", "[Not shown.]", "End."))
  # Lower case after the quote is the same sentence; an abbreviation is no stop.
  expect_identical(so("\"Stop!\" she said. (Smith et al.) Then left."),
                   c("\"Stop!\" she said.", "(Smith et al.) Then left."))
  # A bracket that closes before the stop splits as it always did.
  expect_identical(so("Third (n = 5). Fourth."), c("Third (n = 5).", "Fourth."))
})

test_that("the earlier sentence rule stays reachable", {
  so <- function(x, ...) harnessr:::sentences_of(x, ...)
  expect_identical(so("First one.\nSecond one. Third.", wrapped = FALSE),
                   c("First one.\nSecond one.", "Third."))
  expect_identical(so("\"Quoted start.\" Next.", wrapped = FALSE), "\"Quoted start.\" Next.")
  # Text with no line wraps and no quoted sentence ends is split the same by both.
  x <- "Dr. Smith saw 3.5 patients, e.g. two. Then left. the end? Yes."
  expect_identical(so(x), so(x, wrapped = FALSE))
})

test_that("sentence chunks and boundary units do not depend on line wraps", {
  flat <- paste(sprintf("Sentence number %d ends here. The next one %d starts. A third one, e.g. with 3.5 mg.",
                        1:30, 1:30), collapse = " ")
  wrapped <- paste(sprintf("Sentence number %d ends here.\nThe next one %d starts.\nA third one, e.g. with 3.5 mg.",
                           1:30, 1:30), collapse = "\n")
  seg <- function(x) quiet(gr_segment(gr_ingest(x, cache = FALSE),
                                      list(method = "sentence", max_tokens = 60)))$chunks$text
  # Before: the wrapped text had one unit of 90 sentences, cut by words.
  expect_identical(seg(wrapped), seg(flat))
  expect_true(all(grepl("\\.$", seg(wrapped))))
  # The overlap is cut at the same sentence, and keeps the line wrap in it.
  tail <- harnessr:::tail_by_tokens(wrapped, 12L)
  expect_identical(gsub("\n", " ", tail), harnessr:::tail_by_tokens(flat, 12L))
  expect_true(endsWith(wrapped, tail))
})
