# is_not_found() on a column of answers.

test_that("is_not_found() answers per element for a vector of answers", {
  ans <- c("NOT_IN_DOCUMENT", "Revenue was 45.2 million.", "NOT_IN_DOCUMENT")
  expect_identical(is_not_found(ans), c(TRUE, FALSE, TRUE))
  expect_identical(is_not_found(rev(ans)[-1]), c(FALSE, TRUE))
  # A missing or blank element is nothing found; names are dropped.
  expect_identical(is_not_found(c(a = NA, b = "", c = "Paid in May.")),
                   c(TRUE, TRUE, FALSE))
  expect_identical(is_not_found(factor(c("NOT_IN_DOCUMENT.", "Paid in May."))),
                   c(TRUE, FALSE))
  df <- data.frame(answer = ans, stringsAsFactors = FALSE)
  expect_identical(nrow(df[!is_not_found(df$answer), , drop = FALSE]), 1L)
})

test_that("is_not_found() keeps one value for one answer", {
  expect_identical(is_not_found("NOT_IN_DOCUMENT"), TRUE)
  expect_identical(is_not_found("Revenue was 45.2 million."), FALSE)
  expect_identical(is_not_found(""), TRUE)
  expect_identical(is_not_found(NA_character_), TRUE)
  expect_identical(is_not_found(NULL), TRUE)
  expect_identical(is_not_found(character(0)), TRUE)
  # An answer object is one answer, whatever the length of its text.
  expect_identical(is_not_found(list(answer = c("Revenue was 45.2 million.",
                                                "NOT_IN_DOCUMENT"))), FALSE)
  expect_identical(is_not_found(list(outcome = "not_found", answer = "x")), TRUE)
  expect_identical(is_not_found(list(outcome = "refused", answer = "")), FALSE)
})
