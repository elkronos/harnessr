# test-verifier-kind.R: the verifier kind of contract 0.3. A verdict is passed,
# failed or error; a test run with no expectations is an error, never a pass;
# a verifier's controls catch one that passes, or fails, everything.

rscript <- function() file.path(R.home("bin"), "Rscript")

test_file_argv <- function(body) {
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  path <- file.path(dir, "test-x.R")
  writeLines(c("library(testthat)", body), path)
  c(rscript(), "-e", sprintf("testthat::test_file('%s', reporter = 'check')",
                             gsub("\\", "/", path, fixed = TRUE)))
}

test_that("the core registers the verifier kind and its three built-ins", {
  expect_true("verifier" %in% names(harnessr:::hr_kinds()))
  m <- hr_modules("verifier")
  expect_identical(m$name, c("entailment", "quote", "tests"))
  expect_true(all(m$has_controls))
  expect_false("controls" %in% names(m))
  expect_identical(tail(names(m), 2), c("version", "contract"))
})

test_that("hr_verdict() checks its status", {
  v <- hr_verdict("passed", "fine")
  expect_s3_class(v, "hr_verdict")
  expect_output(print(v), "passed: fine")
  expect_error(hr_verdict("ok"), class = "gr_bad_setting")
  expect_error(hr_verdict(NA_character_), class = "gr_bad_setting")
})

test_that("a test run that runs no tests is an error, not a pass", {
  skip_on_cran()
  argv <- test_file_argv("x <- 1")
  v <- hr_verify("tests", list(argv = argv, timeout = 120))
  expect_identical(v$status, "error")
  expect_match(v$detail, "no expectations")
  expect_s3_class(v$evidence, "hr_command_result")
})

test_that("the tests verifier passes a passing run and fails a failing one", {
  skip_on_cran()
  ok <- hr_verify("tests", list(argv = test_file_argv("test_that('a', expect_true(TRUE))"),
                                timeout = 120))
  expect_identical(ok$status, "passed")
  bad <- hr_verify("tests", list(argv = test_file_argv("test_that('a', expect_true(FALSE))"),
                                 timeout = 120))
  expect_identical(bad$status, "failed")
  expect_identical(hr_verify("tests", list())$status, "error")
})

test_that("the quote verifier squashes white space and refuses an empty quote", {
  expect_identical(hr_verify("quote", list(quote = "net  income\nrose",
                                           source = "In 2024 net income rose."))$status,
                   "passed")
  expect_identical(hr_verify("quote", list(quote = "fell", source = "rose"))$status, "failed")
  expect_identical(hr_verify("quote", list(quote = " ", source = "rose"))$status, "error")
  expect_identical(hr_verify("quote", list(quote = "rose"))$status, "error")
})

test_that("a verifier that stops or returns no verdict gives an error verdict", {
  expect_identical(hr_verify(function(c, ctx) stop("boom"), 1)$status, "error")
  expect_match(hr_verify(function(c, ctx) TRUE, 1)$detail, "not a verdict")
  expect_error(hr_verify("nope", 1), class = "gr_unknown_method")
})

test_that("the built-ins pass their own controls", {
  res <- harnessr:::check_kind("verifier", "quote")
  expect_s3_class(res, "hr_conformance")
  expect_identical(attr(res, "contract"), "0.4")
  expect_true(all(res$ok))
  skip_on_cran()
  res <- harnessr:::check_kind("verifier", "tests")
  expect_true(all(res$ok), info = paste(res$detail, collapse = "; "))
})

test_that("the controls catch a verifier that passes everything", {
  local_registries()
  hr_register("verifier", "yes_man", fn = function(candidate, ctx) hr_verdict("passed"),
              controls = list(pass = "good", fail = "bad"), version = "1")
  res <- harnessr:::check_kind("verifier", "yes_man")
  expect_true(res$ok[res$rule == "passes_control"])
  expect_false(res$ok[res$rule == "fails_control"])
  expect_match(res$detail[res$rule == "fails_control"], "'passed'")
  m <- hr_modules("verifier")
  expect_identical(m$contract[m$name == "yes_man"], "0.4")
  # Controls given at check time stand in for the registered ones.
  hr_register("verifier", "nay", fn = function(candidate, ctx) hr_verdict("failed"))
  expect_error(harnessr:::check_kind("verifier", "nay"), "no controls",
               class = "gr_bad_setting")
  res <- harnessr:::check_kind("verifier", "nay", input = list(pass = 1, fail = 2))
  expect_false(res$ok[res$rule == "passes_control"])
  expect_true(res$ok[res$rule == "fails_control"])
})

test_that("a verifier is registered only as a function of (candidate, ctx)", {
  local_registries()
  expect_error(hr_register("verifier", "v", fn = function(x) x), class = "gr_bad_setting")
  expect_error(hr_register("verifier", "v", fn = function(x, y) x, controls = list(pass = 1)),
               class = "gr_bad_setting")
  expect_error(hr_register("verifier", "v", fn = function(x, y) x, timeout = 3),
               class = "gr_bad_setting")
})

test_that("hr_tests_verdict judges a test run wherever it ran", {
  expect_identical(hr_tests_verdict(list(status = "passed", counts = c(pass = 3L, fail = 0L)))$status,
                   "passed")
  expect_identical(hr_tests_verdict(list(status = "failed", counts = c(pass = 3L, fail = 1L)))$status,
                   "failed")
  # Nothing ran, a timeout, or out of memory: errors, never passes.
  expect_identical(hr_tests_verdict(list(status = "passed", counts = c(pass = 0L, fail = 0L)))$status,
                   "error")
  expect_identical(hr_tests_verdict(list(status = "timeout"))$status, "error")
  expect_identical(hr_tests_verdict(list(status = "passed", oom = TRUE,
                                         counts = c(pass = 3L, fail = 0L)))$status, "error")
  expect_error(hr_tests_verdict("x"), class = "gr_bad_setting")
})

test_that("a verifier's context takes each name once", {
  expect_error(hr_verify("quote", list(quote = "a", source = "a"), list(match = "words", match = "exact")),
               "'match'", class = "gr_bad_setting")
})
