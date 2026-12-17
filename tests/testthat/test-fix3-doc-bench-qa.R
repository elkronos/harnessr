# Fixes to the answer scorer, gr_scorer_answer(): citation markers, dates,
# decimal zeros and typeset minus signs.

fix3_qa_score <- function(reply, accepted) {
  item <- list(question = "How many?", document = "x")
  gr_scorer_answer()$fn(item, reply, accepted)
}

test_that("a citation marker is not read as the answer", {
  expect_false(fix3_qa_score("The trial ran at 9 sites [chunk 3].", "3")$correct)
  expect_false(fix3_qa_score("Nine sites [chunks 3, 7 and 12].", "12")$correct)
  expect_false(fix3_qa_score("Nine sites [study 3; study 4].", "4")$correct)
  expect_false(fix3_qa_score("Nine sites [chunk 1 p.2, \u00a7 Methods].", "2")$correct)
  expect_false(fix3_qa_score("Nine sites [chunk 1 p.2, \u00a7 Methods].", "methods")$correct)
  # The answer beside a marker still counts, and the outcome keeps the reply.
  got <- fix3_qa_score("The trial ran at 3 sites [chunk 3].", "3")
  expect_true(got$correct)
  expect_match(got$outcome, "[chunk 3]", fixed = TRUE)
  expect_true(fix3_qa_score("It ran at 9 sites [chunk 3].", "9")$correct)
  # Brackets that are not a citation are left alone.
  expect_true(fix3_qa_score("The count [3] was reported.", "3")$correct)
})

test_that("the middle of a date is not read as the answer", {
  expect_false(fix3_qa_score("It happened on 2023-12-05.", "12")$correct)
  expect_true(fix3_qa_score("It happened on 2023-12-05.", "2023-12-05")$correct)
  expect_true(fix3_qa_score("It happened on 2023-12-05.", "2023")$correct)
  # A range is still read.
  expect_true(fix3_qa_score("Between 12-15 patients.", "15")$correct)
  expect_true(fix3_qa_score("Between 12-15 patients.", "12")$correct)
})

test_that("a decimal part of zeros only is the same number", {
  expect_true(fix3_qa_score("The dose was 5.0 mg.", "5")$correct)
  expect_true(fix3_qa_score("The dose was 5,00 mg.", "5")$correct)
  expect_true(fix3_qa_score("The dose was 5.0.", "5")$correct)
  expect_false(fix3_qa_score("The dose was 5.05 mg.", "5")$correct)
  expect_false(fix3_qa_score("The dose was 5.5 mg.", "5")$correct)
  # Three zeros after a point may be a thousands group.
  expect_false(fix3_qa_score("There were 5.000 patients.", "5")$correct)
  expect_false(fix3_qa_score("There were 5,000 patients.", "5")$correct)
})

test_that("a typeset minus sign is read as a minus", {
  for (minus in c("\u2212", "\ufe63", "\uff0d", "\u2013", "-")) {
    reply <- paste0("a change of ", minus, "5 points")
    expect_true(fix3_qa_score(reply, "-5")$correct, info = minus)
    expect_false(fix3_qa_score(reply, "5")$correct, info = minus)
  }
  expect_true(fix3_qa_score("a change of -5 points", "\u22125")$correct)
  # An en dash between two numbers is a range, as a hyphen is.
  expect_true(fix3_qa_score("scores of 3\u20135 points", "5")$correct)
  expect_true(fix3_qa_score("scores of 3\u20135 points", "3-5")$correct)
  expect_true(fix3_qa_score("scores of 3 \u2013 5 points", "5")$correct)
})
