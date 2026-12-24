# An error is quoted cut short in several places. The address in it is masked
# before the cut: once the "@" is gone, nothing shows that a password was there.

# An error whose password is split by a cut after `at` characters.
split_error <- function(at) {
  start <- "https://user:"
  paste0(strrep("x", at - nchar(start) - 6L), " ", start,
         "s3cretpassword@gw.example.com/v1 refused")
}
failed_answer <- function(error) {
  tr <- hr_trace()
  tr$errors <- list(list(step = 1L, error = error))
  structure(list(answer = "x", partial = TRUE, signature = "all|", reader = "stuff",
                 notes = list(failed_calls = 1L, chunks = 2L), trace = tr), class = "gr_answer")
}

test_that("an error cut short shows no part of a password in its address", {
  long <- split_error(120)
  expect_match(substr(long, 1, 120), "s3cre", fixed = TRUE)

  why <- paste(partial_reasons(failed_answer(long)), collapse = "; ")
  expect_match(why, "first error: xxx", fixed = TRUE)
  expect_no_match(why, "s3cr", fixed = TRUE)

  gone <- extraction_failed_requests("a", list(a = failed_answer(long)))$first_error
  expect_match(gone, "^xxx")
  expect_no_match(gone, "s3cr", fixed = TRUE)

  longer <- split_error(200)
  note <- failed_note(failed_answer(longer), failed_answer(longer)$trace)
  expect_match(note, "first error: xxx", fixed = TRUE)
  expect_no_match(note, "s3cr", fixed = TRUE)
})
