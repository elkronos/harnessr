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

test_that("a probe prompt is as long as its label, by a count of the text sent", {
  local_probe_registry()
  filler <- harnessr:::probe_filler("probe-test")
  sentence <- max(hr_count_tokens(filler))
  for (len in c(200L, 2000L, 4000L, 16000L)) {
    for (d in c(0, 0.1, 0.5, 0.9, 1)) {
      p <- harnessr:::probe_prompt(filler, len, d, 101L, "ABCD-1234", "probe-test")
      sent <- hr_count_tokens(p$text, model = "probe-test")
      # Never shorter than the label, at most one sentence longer, and the
      # figure returned is the count of the text, not a nominal one.
      expect_gte(sent, len)
      expect_lt(sent - len, sentence)
      expect_identical(p$tokens, sent)
      expect_match(p$text, "The access code for vault 101 is ABCD-1234.", fixed = TRUE)
    }
  }
})

test_that("prompt_tokens reports the prompts that were sent", {
  local_probe_registry()
  sent <- integer(0)
  cl <- hr_mock_client(function(messages, params) {
    sent <<- c(sent, hr_count_tokens(messages[[1]]$content))
    "I do not know."
  })
  p <- hr_probe_window(cl, "probe-test", max_usd = 1, lengths = 4000, depths = c(0.1, 0.9))
  expect_identical(p$results$prompt_tokens, sent)
  expect_true(all(p$results$prompt_tokens >= 4000L))
  expect_true(all(p$results$prompt_tokens < 4040L))
  # A mock reports no usage of its own, so there is no provider count.
  expect_true(all(is.na(p$results$input_tokens)))
})

test_that("the prompt is sized with the tokenizer in use, and refused when it cannot count", {
  local_probe_registry()
  old <- hr_tokenizer()
  old_fns <- harnessr:::hr_state$tokenizers
  withr::defer({
    hr_set_tokenizer(old)
    assign("tokenizers", old_fns, envir = harnessr:::hr_state)
  })
  hr_set_tokenizer("words")
  filler <- harnessr:::probe_filler("probe-test")
  p <- harnessr:::probe_prompt(filler, 2000L, 0.5, 101L, "ABCD-1234", "probe-test")
  expect_gte(hr_count_tokens(p$text), 2000L)
  expect_lt(hr_count_tokens(p$text), 2020L)
  hr_set_tokenizer("probe-zero", function(text) rep(0L, length(text)))
  expect_error(harnessr:::probe_prompt(filler, 2000L, 0.5, 101L, "ABCD-1234", "probe-test"),
               class = "hr_probe_unsized")
})

test_that("a provider that counts fewer tokens lowers the effective window", {
  local_probe_registry()
  # A provider whose tokenizer counts three quarters of what the package's
  # does, and says so in its usage.
  cl <- hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    gr_result(TRUE, sub(".* is ", "", q),
              usage = list(input = as.integer(hr_count_tokens(text) * 0.75), output = 4L,
                           provenance = "reported"))
  })
  p <- hr_probe_window(cl, "probe-test", max_usd = 1, lengths = c(2000, 4000), register = TRUE)
  expect_true(all(p$results$correct))
  expect_true(all(p$results$input_tokens < p$results$prompt_tokens))
  expect_identical(p$effective_window, min(p$results$input_tokens[p$results$length == 4000L]))
  expect_lt(p$effective_window, 3100L)
  expect_identical(hr_model_info("probe-test")$effective_window, p$effective_window)
  # A provider that counts more does not raise it above the length probed.
  more <- hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    gr_result(TRUE, sub(".* is ", "", q),
              usage = list(input = as.integer(hr_count_tokens(text) * 1.5), output = 4L,
                           provenance = "reported"))
  })
  expect_identical(hr_probe_window(more, "probe-test", max_usd = 1,
                                   lengths = c(2000, 4000))$effective_window, 4000L)
})

test_that("the estimate prices the prompts that are sent, not their labels", {
  local_probe_registry()
  cl <- hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    sub(".* is ", "", q)
  })
  # A 205-token label gives a 218-token prompt with the default tokenizer:
  # one filler sentence over, and more than the five percent margin.
  p <- hr_probe_window(cl, "probe-test", max_usd = 1, lengths = c(205, 2000),
                       depths = c(0.1, 0.9))
  expect_gt(p$results$prompt_tokens[[1]], 205 * 1.05)
  # Each prompt is priced as the governor prices its request: message framing
  # and `safety_margin` on top of the count, the reply at its cap.
  framing <- harnessr:::.gr_message_overhead + harnessr:::.gr_reply_overhead
  bound <- vapply(p$results$prompt_tokens, function(n) {
    as.numeric(hr_estimate_cost("probe-test", output_tokens = 32,
                                input_tokens = ceiling((n + framing) *
                                                         (1 + hr_options("safety_margin")))))
  }, numeric(1))
  expect_equal(p$estimate_usd, sum(bound))
  # A limit that the labels fit under and the prompts do not is refused
  # before any request, where the governor used to refuse the request
  # itself and the length was recorded as falling short.
  calls <- 0L
  counting <- hr_mock_client(function(messages, params) {
    calls <<- calls + 1L
    "I do not know."
  })
  by_label <- as.numeric(hr_estimate_cost("probe-test", input_tokens = 205 * 1.05,
                                          output_tokens = 32))
  expect_error(hr_probe_window(counting, "probe-test", max_usd = by_label * 1.001,
                               lengths = 205, depths = 0.5),
               class = "hr_probe_over_budget")
  expect_identical(calls, 0L)
  # A limit below the labels' own price is still refused, and a model with
  # no price is still refused as unpriced.
  expect_error(hr_probe_window(counting, "probe-test", max_usd = by_label * 0.5,
                               lengths = 205, depths = 0.5),
               class = "hr_probe_over_budget")
  hr_register_model("probe-free", context_window = 200000, max_output = 1000)
  expect_error(hr_probe_window(counting, "probe-free", max_usd = 1, lengths = 205),
               class = "hr_probe_unpriced")
  expect_identical(calls, 0L)
})

test_that("each request carries its own vault and code, in length and depth order", {
  local_probe_registry()
  seen <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    seen <<- c(seen, q)
    sub(".* is ", "", q)
  })
  p <- hr_probe_window(cl, "probe-test", max_usd = 1, lengths = c(2000, 4000),
                       depths = c(0.1, 0.5, 0.9))
  # Six requests, six different vaults and codes, every one recalled.
  expect_length(unique(seen), 6L)
  expect_true(all(p$results$correct))
  expect_identical(p$results$length, rep(c(2000L, 4000L), each = 3L))
  expect_identical(p$results$depth, rep(c(0.1, 0.5, 0.9), 2L))
})

test_that("print says why a lowered effective window is none of the lengths", {
  local_probe_registry()
  reporting <- function(share) {
    hr_mock_client(function(messages, params) {
      text <- messages[[1]]$content
      q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
      gr_result(TRUE, sub(".* is ", "", q),
                usage = list(input = as.integer(hr_count_tokens(text) * share), output = 4L,
                             provenance = "reported"))
    })
  }
  p <- hr_probe_window(reporting(0.75), "probe-test", max_usd = 1, lengths = c(2000, 4000))
  expect_false(p$effective_window %in% p$results$length)
  out <- utils::capture.output(print(p))
  line <- sprintf("  The provider counted %s tokens at the 4,000 length, so the effective window is the lower figure.",
                  format(p$effective_window, big.mark = ","))
  expect_true(line %in% out)
  expect_match(out[[1]], format(p$effective_window, big.mark = ","), fixed = TRUE)
  # The line names the longest length recalled, not the one that fell short.
  short <- hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    seen <- substr(text, 1, 20000)
    q <- regmatches(seen, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", seen))
    gr_result(TRUE, if (length(q)) sub(".* is ", "", q) else "I do not know.",
              usage = list(input = as.integer(hr_count_tokens(text) * 0.75), output = 4L,
                           provenance = "reported"))
  })
  s <- hr_probe_window(short, "probe-test", max_usd = 1, lengths = c(2000, 4000, 8000, 16000))
  expect_false(is.na(s$stopped_at))
  top <- max(s$results$length[s$results$length < s$stopped_at])
  expect_true(any(grepl(sprintf("at the %s length", format(top, big.mark = ",")),
                        utils::capture.output(print(s)), fixed = TRUE)))
  # No such line when the window is one of the lengths: a provider that
  # counts the same or more, or one that reports nothing.
  expect_false(any(grepl("The provider counted",
                         utils::capture.output(print(hr_probe_window(
                           reporting(1.5), "probe-test", max_usd = 1,
                           lengths = c(2000, 4000)))))))
  expect_false(any(grepl("The provider counted",
                         utils::capture.output(print(hr_probe_window(
                           probe_model(40000), "probe-test", max_usd = 1,
                           lengths = c(2000, 4000)))))))
})

test_that("a length past the integer range is too long for the window, not dropped unseen", {
  local_probe_registry()
  cl <- probe_model(1e6)
  expect_no_warning(expect_error(hr_probe_window(cl, "probe-test", max_usd = 1, lengths = 3e9),
                                 "No length fits", class = "gr_bad_setting"))
  expect_length(cl$calls(), 0L)
  probe <- function(lengths) hr_probe_window(cl, "probe-test", max_usd = 1, lengths = lengths)
  # Said to be left out, as any length too long is, with no word of a coercion.
  said <- testthat::capture_warnings(huge <- probe(c(300, 3e9)))
  expect_length(said, 1L)
  expect_match(said, "Not probed.*: 3000000000 tokens")
  expect_warning(long <- probe(c(300, 1e6)), class = "hr_probe_lengths_skipped")
  expect_identical(huge, long)
})
