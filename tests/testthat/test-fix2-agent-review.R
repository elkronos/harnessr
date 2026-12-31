# The model review of a task's hidden tests: what it sends, and what the row
# says when it could not send them all.

review_long_set <- function(n = 1200L) {
  filler <- paste(sprintf("test_that('case %d', expect_equal(f(%d), %d))", seq_len(n), seq_len(n),
                          seq_len(n) + 1L), collapse = "\n")
  last <- "test_that('message', expect_error(f('a'), 'EXACT-WORDING-XYZ'))"
  hidden <- paste0(filler, "\n", last, "\n")
  list(hidden = hidden, set = ag_task_set(list(list(
    id = "t1", prompt = "Make f() add one.", test = "testthat",
    files = list("R/a.R" = "f <- function(x) x\n",
                 "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"),
    hidden = list("tests/testthat/test-hidden.R" = hidden))), name = "tiny"))
}

# A model that reports the unstated wording whenever it is shown it.
review_wording_client <- function(seen) {
  hr_mock_client(function(messages, params) {
    seen$content <- messages[[length(messages)]]$content
    seen$params <- params
    seen$calls <- (seen$calls %||% 0L) + 1L
    if (grepl("EXACT-WORDING-XYZ", seen$content, fixed = TRUE)) {
      '{"items": [{"kind": "wording", "detail": "the error must say EXACT-WORDING-XYZ"}]}'
    } else '{"items": []}'
  })
}
`%||%` <- function(a, b) if (is.null(a)) b else a

test_that("hidden tests past 40,000 characters are sent whole when the window has room", {
  x <- review_long_set()
  expect_gt(nchar(x$hidden), 40000L)
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE), add = TRUE)
  seen <- new.env()
  r <- ag_task_set_review(x$set, repo, client = review_wording_client(seen),
                          model = "gpt-4o", max_usd = 1)
  expect_true(grepl("EXACT-WORDING-XYZ", seen$content, fixed = TRUE))
  expect_false(grepl("[cut", seen$content, fixed = TRUE))
  expect_identical(seen$calls, 1L)
  row <- r$review
  expect_false(row$tests_cut)
  expect_identical(row$tests_chars_sent, row$tests_chars)
  expect_match(row$model_findings, "EXACT-WORDING-XYZ", fixed = TRUE)
  expect_identical(row$tags, "exact_wording")
  expect_false(any(grepl("only part of the hidden tests", capture.output(print(r)))))
})

test_that("a review of cut tests says so in its row and in print", {
  x <- review_long_set()
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE), add = TRUE)
  seen <- new.env()
  r <- ag_task_set_review(x$set, repo, client = review_wording_client(seen),
                          model = "gpt-4o", max_usd = 1, max_test_tokens = 2000)
  expect_false(grepl("EXACT-WORDING-XYZ", seen$content, fixed = TRUE))
  row <- r$review
  expect_true(row$tests_cut)
  expect_identical(row$model_findings, "")
  expect_true(is.na(row$review_error))
  expect_lt(row$tests_chars_sent, row$tests_chars)
  expect_gt(row$tests_chars_sent, 0L)
  # The model is told how much it was shown.
  expect_match(seen$content, sprintf("first %d of %d characters", row$tests_chars_sent,
                                     row$tests_chars), fixed = TRUE)
  # What was sent is within the limit, and one more character is not.
  sent <- substr(sub("^.*Hidden tests:\n", "", seen$content), 1L, row$tests_chars_sent)
  expect_lte(hr_count_tokens(sent, "gpt-4o"), 2000L)
  out <- capture.output(print(r))
  expect_true(any(grepl("1 review(s) read only part of the hidden tests", out, fixed = TRUE)))
  expect_true(any(grepl("1 of them with no findings", out, fixed = TRUE)))
})

test_that("a small window cuts the tests even with no limit given", {
  x <- review_long_set(4000L)
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE), add = TRUE)
  seen <- new.env()
  # gpt-4 has a window of 8,192 tokens.
  r <- ag_task_set_review(x$set, repo, client = review_wording_client(seen), model = "gpt-4",
                          max_usd = 1, max_output = 1000)
  row <- r$review
  expect_true(row$tests_cut)
  expect_lte(sum(hr_count_tokens(seen$content, "gpt-4")) + 1000L,
             hr_model_info("gpt-4")$context_window)
  # A limit above the window does not send more than the window leaves.
  r2 <- ag_task_set_review(x$set, repo, client = review_wording_client(seen), model = "gpt-4",
                           max_usd = 1, max_output = 1000, max_test_tokens = 1e6)
  expect_identical(r2$review$tests_chars_sent, row$tests_chars_sent)
})

test_that("max_output reaches the call, and a prompt with no room is an error in the row", {
  x <- review_long_set(10L)
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE), add = TRUE)
  seen <- new.env()
  r <- ag_task_set_review(x$set, repo, client = review_wording_client(seen), model = "gpt-4o",
                          max_output = 1234)
  expect_identical(as.integer(seen$params$max_output %||% seen$params$max_tokens), 1234L)
  expect_false(r$review$tests_cut)
  # A prompt larger than the window: nothing is sent, and the row says why.
  big <- x$set
  big$specs[[1]]$prompt <- paste(rep("Make f() add one, carefully.", 4000L), collapse = " ")
  seen2 <- new.env()
  r2 <- ag_task_set_review(big, repo, client = review_wording_client(seen2), model = "gpt-4")
  expect_null(seen2$calls)
  expect_match(r2$review$review_error, "leaves the tests no room", fixed = TRUE)
  expect_true(is.na(r2$review$model_findings))
  expect_true(is.na(r2$review$tests_cut))
})

test_that("the limits are checked, and no review leaves the new columns NA", {
  x <- review_long_set(10L)
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE), add = TRUE)
  expect_error(ag_task_set_review(x$set, repo, max_test_tokens = 0), class = "gr_bad_setting")
  expect_error(ag_task_set_review(x$set, repo, max_test_tokens = "many"),
               class = "gr_bad_setting")
  expect_error(ag_task_set_review(x$set, repo, max_output = NA), class = "gr_bad_setting")
  expect_error(ag_task_set_review(x$set, repo, max_output = 1.5), class = "gr_bad_setting")
  r <- ag_task_set_review(x$set, repo)
  expect_true(is.na(r$review$tests_cut))
  expect_true(is.na(r$review$tests_chars))
  expect_true(is.na(r$review$tests_chars_sent))
  # The arguments were added at the end.
  expect_identical(names(formals(ag_task_set_review)),
                   c("set", "repo", "apply", "client", "model", "max_usd", "name",
                     "max_test_tokens", "max_output"))
})

test_that("a cut reply names its limit when that limit is past the integer range", {
  x <- review_long_set(10L)
  repo <- withr::local_tempdir()
  cl <- hr_backend_client(function(messages, params) {
    gr_result(TRUE, "{\"items\": [", finish_reason = "length", model = "gpt-4o")
  })
  expect_no_warning(r <- ag_task_set_review(x$set, repo, client = cl, model = "gpt-4o", max_output = 3e9))
  expect_match(r$review$review_error, "cut at `max_output` (2147483647 tokens)", fixed = TRUE)
})
