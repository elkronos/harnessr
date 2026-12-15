# test-window-probe.R: the effective-window probe on a stand-in model that
# stops reading past a set length. It finds that length, stops early, is
# refused before any request when it would cost too much, and stores what
# it found in the model's entry only when asked.

probe_model <- function(limit_chars) {
  hr_mock_client(function(messages, params) {
    seen <- substr(messages[[1]]$content, 1, limit_chars)
    q <- regmatches(seen, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", seen))
    if (length(q)) sub(".* is ", "", q) else "I do not know."
  })
}

local_probe_registry <- function(env = parent.frame()) {
  old <- harnessr:::hr_state$models
  withr::defer(assign("models", old, envir = harnessr:::hr_state), envir = env)
  hr_register_model("probe-test", context_window = 200000, max_output = 1000,
                    input_usd = 1, output_usd = 2)
}

test_that("the probe finds where recall stops, and stops there", {
  local_probe_registry()
  cl <- probe_model(40000)
  p <- hr_probe_window(cl, "probe-test", max_usd = 1,
                       lengths = c(2000, 4000, 8000, 16000, 32000))
  expect_s3_class(p, "hr_window_probe")
  # 40,000 characters is about 8,000 to 10,000 tokens: 8k passes, 16k fails
  # (its deepest needle is out of reach), and 32k is never sent.
  expect_identical(p$effective_window, 8000L)
  expect_identical(p$stopped_at, 16000L)
  expect_false(32000L %in% p$results$length)
  expect_true(all(p$results$correct[p$results$length <= 8000]))
  expect_gt(p$spent_usd, 0)
  expect_lte(p$spent_usd, 1)
  expect_output(print(p), "effective window 8,000")
  # Not stored unless asked.
  expect_true(is.na(hr_model_info("probe-test")$effective_window))
})

test_that("register = TRUE stores the window in the model's entry", {
  local_probe_registry()
  p <- hr_probe_window(probe_model(40000), "probe-test", max_usd = 1,
                       lengths = c(2000, 8000, 16000), register = TRUE)
  expect_identical(hr_model_info("probe-test")$effective_window, 8000L)
  expect_identical(hr_models()$effective_window[hr_models()$id == "probe-test"], 8000L)
  # The rest of the entry is kept.
  expect_identical(hr_model_info("probe-test")$input_usd, 1)
})

test_that("a model that fails the shortest length has no effective window", {
  local_probe_registry()
  p <- hr_probe_window(probe_model(100), "probe-test", max_usd = 1, lengths = c(2000, 4000))
  expect_true(is.na(p$effective_window))
  expect_identical(p$stopped_at, 2000L)
  expect_output(print(p), "below the shortest length")
})

test_that("the probe is refused before any request when it is unpriced or too dear", {
  local_probe_registry()
  calls <- 0L
  cl <- hr_mock_client(function(m, p) { calls <<- calls + 1L; "x" })
  expect_error(hr_probe_window(cl, "probe-test", max_usd = 0.01,
                               lengths = c(64000, 128000)), class = "hr_probe_over_budget")
  hr_register_model("probe-free", context_window = 100000, max_output = 1000)
  expect_error(hr_probe_window(cl, "probe-free", max_usd = 1, lengths = 2000),
               class = "hr_probe_unpriced")
  expect_identical(calls, 0L)
  expect_error(hr_probe_window(cl, "probe-test"), class = "gr_bad_setting")
  expect_error(hr_probe_window(cl, "probe-test", max_usd = 1, depths = 2),
               class = "gr_bad_setting")
})

test_that("an effective window is checked against the nominal one", {
  local_probe_registry()
  expect_error(hr_register_model("probe-test", effective_window = 300000),
               class = "gr_bad_setting")
  hr_register_model("probe-test", effective_window = 50000)
  expect_identical(hr_model_info("probe-test")$effective_window, 50000L)
  expect_true(is.na(hr_model_info("gpt-4o")$effective_window))
})

test_that("a failed request stops the probe instead of counting as not recalled", {
  local_probe_registry()
  broken <- hr_mock_client(function(m, p) gr_result(FALSE, "", error = "HTTP 400: no workspace",
                                                    status = 400L))
  expect_error(hr_probe_window(broken, "probe-test", max_usd = 1, lengths = c(2000, 4000)),
               "no workspace", class = "hr_probe_failed")
})

test_that("a probe that never falls short reports a lower bound", {
  local_probe_registry()
  p <- hr_probe_window(probe_model(1e6), "probe-test", max_usd = 1, lengths = c(2000, 4000))
  expect_identical(p$effective_window, 4000L)
  expect_true(is.na(p$stopped_at))
  expect_output(print(p), "at least 4,000")
})
