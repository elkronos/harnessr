# test-secret-canary.R: a credential's value never leaves a run. A planted
# fake key that reaches the patch, the final message or the trace withholds
# the patch and the report and ends the run as an error; result.json names
# the variable, never the value.

canary <- "sk-canary-0123456789abcdef"

test_that("hr_secrets_found names the variables, never the values", {
  withr::local_envvar(OPENAI_API_KEY = canary)
  expect_identical(hr_secrets_found(c("nothing", paste("key:", canary))), "OPENAI_API_KEY")
  expect_identical(hr_secrets_found("nothing"), character(0))
  expect_identical(hr_secrets_found(NULL), character(0))
  expect_error(hr_secrets_found(1), class = "gr_bad_setting")
})

test_that("a planted key in the output blocks delivery", {
  skip_if_no_agent()
  withr::local_envvar(OPENAI_API_KEY = canary)
  script <- list(ag_turn(ag_tc("c1", "create", path = "R/key.R",
                               content = sprintf("k <- \"%s\"\n", canary))),
                 "Done.")
  expect_warning(res <- ag_toy_run(script), "withheld")
  expect_identical(res$status, "error")
  expect_identical(res$stop_reason, "secret_in_output")
  expect_identical(res$secrets_found, "OPENAI_API_KEY")
  expect_identical(file.size(file.path(res$run_dir, "patch.diff")), 0)
  expect_false(file.exists(file.path(res$run_dir, "report.html")))
  out <- paste(readLines(file.path(res$run_dir, "result.json")), collapse = "\n")
  expect_false(grepl(canary, out, fixed = TRUE))
  expect_match(out, "OPENAI_API_KEY", fixed = TRUE)
})

test_that("the secret guard is on in every profile, and only tightens", {
  for (p in c("laptop", "automated", "scale")) {
    expect_true(hr_config(p)$values$safety.secret_guard, info = p)
  }
  expect_error(hr_config("automated", safety.secret_guard = FALSE), class = "hr_loosened")
  expect_error(hr_config("automated", context.restate_constraints = FALSE),
               class = "hr_loosened")
})

test_that("a credential that is not ASCII is found in a C locale", {
  key <- rawToChar(c(charToRaw("motdepass"), as.raw(c(0xc3, 0xa9)), charToRaw("-long1234")))
  stray <- rawToChar(c(as.raw(0xe9), charToRaw(" ")))
  # Given as the environment holds it there: the bytes, with no encoding mark.
  testthat::local_mocked_bindings(
    outbound_secret_values = function() c(HARNESSR_TEST_API_KEY = key), .package = "harnessr")
  withr::with_locale(c(LC_CTYPE = "C"), {
    found <- hr_secrets_found(paste("key:", key))
    beside <- hr_secrets_found(paste0(stray, key))
    refused <- lapply(c(key, paste0(stray, key)), function(text) {
      tryCatch(harnessr:::outbound_secret_check(list(list(role = "user", content = text))),
               error = function(e) class(e)[1])
    })
  })
  expect_identical(found, "HARNESSR_TEST_API_KEY")
  expect_identical(beside, "HARNESSR_TEST_API_KEY")
  expect_identical(refused, list("hr_secret_outbound", "hr_secret_outbound"))
})

test_that("a credential's value is found as JSON text writes it", {
  key <- "pa\"ss\\word-9x8y7z6w5v"
  withr::local_envvar(OPENAI_API_KEY = key)
  json <- as.character(jsonlite::toJSON(list(note = key), auto_unbox = TRUE))
  expect_false(grepl(key, json, fixed = TRUE))
  expect_identical(hr_secrets_found(json), "OPENAI_API_KEY")
  expect_identical(hr_secrets_found(key), "OPENAI_API_KEY")
  expect_identical(hr_secrets_found("pa ss word-9x8y7z6w5v"), character(0))
})
