# Fixes from the third review: R/core-verify-verifier.R.

test_that("hr_tests_verdict lets the counts decide over the status", {
  v <- hr_tests_verdict(list(status = "passed", counts = c(pass = 3L, fail = 2L)))
  expect_identical(v$status, "failed")
  expect_identical(v$detail, "2 failed, 3 passed.")
  # Counts held as a list, as a sandbox may send them.
  expect_identical(hr_tests_verdict(list(status = "passed",
                                         counts = list(pass = 3L, fail = 1L)))$status, "failed")
  # A consistent result reads as before.
  ok <- hr_tests_verdict(list(status = "passed", counts = c(pass = 3L, fail = 0L, skip = 2L)))
  expect_identical(ok$status, "passed")
  expect_identical(ok$detail, "3 passed.")
  bad <- hr_tests_verdict(list(status = "failed", counts = c(pass = 4L, fail = 1L)))
  expect_identical(bad$detail, "1 failed, 4 passed.")
  # A run failed for another reason than a failing expectation stays failed.
  expect_identical(hr_tests_verdict(list(status = "failed",
                                         counts = c(pass = 4L, fail = 0L)))$status, "failed")
})

test_that("hr_tests_verdict gives an error verdict for counts it cannot read", {
  unreadable <- list(c(pass = NA, fail = 0L), c(pass = 3L, fail = NA), c(pass = 3L),
                     c(fail = 0L), c(3L, 0L), list(pass = "3", fail = 0L),
                     list(pass = 1:2, fail = 0L), c(pass = -1, fail = 0),
                     c(pass = 2.5, fail = 0), list(pass = NULL, fail = 0L), "3 passed")
  for (counts in unreadable) {
    for (status in c("passed", "failed")) {
      v <- hr_tests_verdict(list(status = status, counts = counts))
      expect_identical(v$status, "error")
      expect_match(v$detail, "counts could not be read", fixed = TRUE)
    }
  }
  # No counts at all is still a run that showed nothing.
  expect_match(hr_tests_verdict(list(status = "passed"))$detail, "no expectations")
  expect_identical(hr_tests_verdict(list(status = "passed",
                                         counts = c(pass = 0L, fail = 0L)))$status, "error")
})

quote_status <- function(quote, source, ...) {
  hr_verify("quote", list(quote = quote, source = source), ...)$status
}
fix3_src <- "In 2024 net income rose by 25% to 12.1 million dollars, the board\u2019s report said."

test_that("the quote verifier does not find a quote cut out of a longer number or word", {
  expect_identical(quote_status("2.1 million dollars", fix3_src), "failed")
  expect_identical(quote_status(".1 million dollars", fix3_src), "failed")
  expect_identical(quote_status("5% to 12.1", fix3_src), "failed")
  expect_identical(quote_status("net income rose by 2", fix3_src), "failed")
  expect_identical(quote_status("rose by 25% to 12", fix3_src), "failed")
  expect_identical(quote_status("rose by 25% to 12.", fix3_src), "failed")
  expect_identical(quote_status("come rose by 25%", fix3_src), "failed")
  expect_identical(quote_status("net income ros", fix3_src), "failed")
  expect_identical(quote_status("costs were 12", "Costs were 12,500 dollars."), "failed")
  expect_identical(quote_status("costs were 12,", "Costs were 12,500 dollars."), "failed")
  # Whole numbers and words still pass, with any mark around them.
  expect_identical(quote_status("12.1 million dollars", fix3_src), "passed")
  expect_identical(quote_status("rose by 25", fix3_src), "passed")
  expect_identical(quote_status("to 12.1 million dollars,", fix3_src), "passed")
  expect_identical(quote_status("report said", fix3_src), "passed")
  expect_identical(quote_status("costs were 12,500", "Costs were 12,500."), "passed")
  # One good place is enough when another place is a cut.
  expect_identical(quote_status("2.1 million", "From 12.1 million to 2.1 million."), "passed")
})

test_that("the quote verifier takes a faithful quote that differs in case or marks", {
  expect_identical(quote_status("Net income rose by 25%", fix3_src), "passed")
  expect_identical(quote_status("net income rose by 25%.", fix3_src), "passed")
  expect_identical(quote_status("the board's report said", fix3_src), "passed")
  expect_identical(quote_status("\u201cnet income\u201d rose", "The \"net income\" rose."), "passed")
  expect_identical(quote_status("2020-2024", "Over 2020\u20132024 it grew."), "passed")
  expect_identical(quote_status("12.1 million", "It was 12.1\u00a0million."), "passed")
  # Words the source does not hold still fail, and a lone mark is no quote.
  expect_identical(quote_status("net income fell by 25%", fix3_src), "failed")
  expect_identical(quote_status("the boards report said", fix3_src), "failed")
  expect_identical(quote_status(".", "No mark here"), "failed")
})

test_that("match = \"exact\" keeps the plain test, and a bad value is an error", {
  exact <- list(match = "exact")
  expect_identical(quote_status("2.1 million dollars", fix3_src, exact), "passed")
  expect_identical(quote_status("Net income rose by 25%", fix3_src, exact), "failed")
  expect_identical(quote_status("net income rose by 25%.", fix3_src, exact), "failed")
  expect_identical(quote_status("net  income\nrose", fix3_src, exact), "passed")
  expect_identical(quote_status("rose", fix3_src, list(match = "loose")), "error")
  expect_identical(quote_status(" ", fix3_src, exact), "error")
})

test_that("the entailment verifier no longer keeps a verdict backed by a cut number", {
  ask <- function(quote) {
    client <- hr_mock_client(function(messages, params) {
      jsonlite::toJSON(list(verdict = "entailed", quote = quote, reason = "r"),
                       auto_unbox = TRUE)
    })
    hr_verify("entailment", list(claim = "A claim.", source = fix3_src), list(client = client))
  }
  cut <- ask("2.1 million dollars")
  expect_identical(cut$status, "failed")
  expect_false(cut$evidence$quote_verified)
  kept <- ask("Net income rose by 25%.")
  expect_identical(kept$status, "passed")
  expect_true(kept$evidence$quote_verified)
})

test_that("the help for hr_verify does not count the built-in verifiers", {
  expect_identical(hr_modules("verifier")$name, c("entailment", "quote", "tests"))
  src <- test_path("..", "..", "R", "core-verify-verifier.R")
  skip_if_not(file.exists(src))
  expect_false(any(grepl("Two verifiers are built in", readLines(src), fixed = TRUE)))
})

test_that("the quote verifier refuses a number that lost its minus sign", {
  status <- function(quote, source) hr_verify("quote", list(quote = quote, source = source))$status
  minus <- "\u2212"
  dropped <- list(c("5% growth", "It reported -5% growth"),
                  c("0.41 (p < .01)", paste0("r ", minus, "0.41 (p < .01)")),
                  c("4 degrees", "(-4 degrees"), c(".32", "r = -.32"),
                  c("12 million", "-12 million was lost"),
                  c("$5 million", "a result of -$5 million"))
  for (d in dropped) expect_identical(status(d[1], d[2]), "failed", info = d[2])
  faithful <- list(c("10% of patients", "5%-10% of patients"),
                   c("10% of patients", "5%\u201310% of patients"),
                   c("20 were women", "(n = 40)-20 were women"),
                   c("15 patients withdrew", "many \u201415 patients withdrew"),
                   c("2021", "2020-2021"), c("19", "COVID-19"), c("5% growth", "- 5% growth"),
                   c("-5% growth", paste0("It was ", minus, "5% growth")))
  for (d in faithful) expect_identical(status(d[1], d[2]), "passed", info = d[2])
})

test_that("the quote verifier finds overlapping places and reads exact names", {
  expect_identical(hr_verify("quote", list(quote = "no no", source = "xno no no"))$status,
                   "passed")
  expect_identical(hr_verify("quote", list(quote = "a b", source_url = "a b"))$status, "error")
})
