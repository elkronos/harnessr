# test-fix-probe.R: the effective-window probe (hr_probe_window() and its
# print method) when its spending limit refuses a request part-way, and its
# up-front estimate for a reasoning model. A refusal ends the probe with what
# it measured, is not scored as a recall failure, and the estimate prices the
# output cap a reasoning model is sent with.

fix_probe_registry <- function(env = parent.frame()) {
  old <- harnessr:::hr_state$models
  withr::defer(assign("models", old, envir = harnessr:::hr_state), envir = env)
  hr_register_model("probe-fix", context_window = 64000, max_output = 1000,
                    input_usd = 1, output_usd = 2)
}

# A stand-in that recalls every code. `factor` scales the input it reports,
# as a provider whose tokenizer counts more than the local one would.
fix_probe_recaller <- function(factor = NULL) {
  hr_mock_client(function(messages, params) {
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    code <- sub(".* is ", "", q)
    if (is.null(factor)) return(code)
    gr_result(TRUE, code,
              usage = list(input = as.integer(params$prompt_tokens * factor), output = 4L,
                           provenance = "reported"))
  })
}

fix_probe_lengths <- c(2000, 4000, 8000, 16000)

# What the estimate is: each prompt priced as the governor prices its
# request (message framing and `safety_margin` on top of the count), with
# the reply at `cap`.
fix_probe_bound <- function(model, results, cap) {
  framing <- harnessr:::.gr_message_overhead + harnessr:::.gr_reply_overhead
  margin <- hr_options("safety_margin")
  sum(vapply(results$prompt_tokens, function(n) {
    as.numeric(hr_estimate_cost(model, input_tokens = ceiling((n + framing) * (1 + margin)),
                                output_tokens = cap))
  }, numeric(1)))
}

test_that("a request the spending limit refuses ends the probe without an error", {
  fix_probe_registry()
  est <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                         lengths = fix_probe_lengths)$estimate_usd
  p <- NULL
  expect_no_error(p <- hr_probe_window(fix_probe_recaller(1.6), "probe-fix",
                                       max_usd = est * 1.01, lengths = fix_probe_lengths))
  expect_s3_class(p, "hr_window_probe")
  # What was spent before the refusal is kept, and is within the limit.
  expect_gt(p$spent_usd, 0)
  expect_lte(p$spent_usd, est * 1.01)
  # The refusal is still signalled for a caller that wants to hear it.
  heard <- 0L
  withCallingHandlers(
    hr_probe_window(fix_probe_recaller(1.6), "probe-fix", max_usd = est * 1.01,
                    lengths = fix_probe_lengths),
    hr_budget_refused = function(e) heard <<- heard + 1L)
  expect_identical(heard, 1L)
})

test_that("a refusal is not scored as a recall failure", {
  fix_probe_registry()
  est <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                         lengths = fix_probe_lengths)$estimate_usd
  p <- hr_probe_window(fix_probe_recaller(1.6), "probe-fix", max_usd = est * 1.01,
                       lengths = fix_probe_lengths, register = TRUE)
  expect_identical(p$stop_reason, "budget")
  expect_true(is.na(p$stopped_at))
  refused <- p$results[!p$results$ok, , drop = FALSE]
  expect_identical(nrow(refused), 1L)
  expect_true(is.na(refused$correct))
  expect_identical(p$refused_at, as.integer(refused$length))
  # Every request that was answered recalled its code.
  expect_true(all(p$results$correct[p$results$ok]))
  # The window is the longest length that ran in full, as a lower bound.
  full <- as.integer(fix_probe_lengths[fix_probe_lengths < p$refused_at])
  expect_identical(p$effective_window, max(full))
  expect_identical(hr_model_info("probe-fix")$effective_window, max(full))
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_match(out, sprintf("effective window at least %s of",
                            format(max(full), big.mark = ",")), fixed = TRUE)
  expect_match(out, "spending limit", fixed = TRUE)
  expect_match(out, sprintf("%s tokens  not scored", format(p$refused_at, big.mark = ",")),
               fixed = TRUE)
  expect_false(grepl("67% recalled", out, fixed = TRUE))
})

test_that("a refusal at the shortest length is not reported as a window below it", {
  fix_probe_registry()
  # Built by hand: the up-front estimate does not let a real probe be refused
  # this early, but an old or edited object, or a tighter governor, can be.
  p <- structure(list(model = "probe-fix", context_window = 64000L,
                      effective_window = NA_integer_,
                      results = data.frame(length = 2000L, depth = 0.1, correct = NA,
                                           prompt_tokens = 2003L, input_tokens = NA_integer_,
                                           ok = FALSE),
                      estimate_usd = 0.01, spent_usd = 0, stopped_at = NA_integer_,
                      stop_reason = "budget", refused_at = 2000L),
                 class = "hr_window_probe")
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_match(out, "effective window not measured", fixed = TRUE)
  expect_false(grepl("below the shortest length", out, fixed = TRUE))
})

test_that("stop_reason says how an unrefused probe ended, and old objects still print", {
  fix_probe_registry()
  whole <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                           lengths = c(2000, 4000))
  expect_identical(whole$stop_reason, "complete")
  expect_true(is.na(whole$refused_at))
  none <- hr_mock_client(function(messages, params) "I do not know.")
  short <- hr_probe_window(none, "probe-fix", max_usd = 1, lengths = c(2000, 4000))
  expect_identical(short$stop_reason, "recall")
  expect_identical(short$stopped_at, 2000L)
  # An object made before the two fields existed prints as it did.
  old <- whole
  old$stop_reason <- NULL
  old$refused_at <- NULL
  expect_identical(capture.output(print(old)), capture.output(print(whole)))
  expect_output(print(old), "effective window at least 4,000")
})

test_that("the estimate prices the output cap a reasoning model is sent with", {
  fix_probe_registry()
  hr_register_model("probe-thinks", context_window = 64000, max_output = 8000,
                    input_usd = 1, output_usd = 10, reasoning = TRUE)
  old <- hr_options("reasoning_floor")
  withr::defer(hr_options(reasoning_floor = if (is.null(old)) 2048 else old))
  hr_options(reasoning_floor = 2048)
  p <- hr_probe_window(fix_probe_recaller(), "probe-thinks", max_usd = 5,
                       lengths = c(2000, 4000))
  n <- nrow(p$results)
  expect_equal(p$estimate_usd, fix_probe_bound("probe-thinks", p$results, 2048))
  # A limit that a 32-token reply fits under and the cap sent does not is
  # refused before any request.
  short_reply <- as.numeric(hr_estimate_cost("probe-thinks",
                                             input_tokens = sum(p$results$prompt_tokens) * 1.05,
                                             output_tokens = 32 * n))
  calls <- 0L
  counting <- hr_mock_client(function(messages, params) {
    calls <<- calls + 1L
    "I do not know."
  })
  expect_error(hr_probe_window(counting, "probe-thinks", max_usd = short_reply * 1.5,
                               lengths = c(2000, 4000)),
               class = "hr_probe_over_budget")
  expect_identical(calls, 0L)
  # The floor is a setting, and the estimate follows it.
  hr_options(reasoning_floor = 512)
  q <- hr_probe_window(fix_probe_recaller(), "probe-thinks", max_usd = 5,
                       lengths = c(2000, 4000))
  expect_equal(q$estimate_usd, fix_probe_bound("probe-thinks", q$results, 512))
  # A model that does not reason is priced as before.
  plain <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                           lengths = c(2000, 4000))
  expect_equal(plain$estimate_usd, fix_probe_bound("probe-fix", plain$results, 32))
})

# The probe's governor also holds the session's limits (hr_options()), so a
# refusal is not always the spending limit. Each case sets one such limit and
# puts it back when the test ends.
fix_probe_session_limit <- function(..., env = parent.frame()) {
  set <- list(...)
  old <- lapply(names(set), function(nm) hr_options(nm))
  names(old) <- names(set)
  withr::defer(do.call(hr_options, old), envir = env)
  do.call(hr_options, set)
}

test_that("a refusal by a session limit is not put down to the spending limit", {
  fix_probe_registry()
  fix_probe_session_limit(allowed_models = "other-model")
  p <- NULL
  expect_no_error(p <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                                       lengths = fix_probe_lengths, register = TRUE))
  expect_identical(p$stop_reason, "limit")
  expect_identical(p$refused_by, "model")
  expect_match(p$refusal, "model not allowed", fixed = TRUE)
  expect_identical(p$refused_at, 2000L)
  expect_true(is.na(p$stopped_at))
  expect_true(is.na(p$effective_window))
  expect_identical(p$spent_usd, 0)
  # Nothing ran in full, so nothing is stored for the model.
  expect_true(is.na(hr_model_info("probe-fix")$effective_window))
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_match(out, "effective window not measured, a run limit stopped the probe", fixed = TRUE)
  expect_match(out, "A run limit (model) refused a request at the 2,000 length", fixed = TRUE)
  expect_match(out, "model not allowed", fixed = TRUE)
  expect_match(out, "not scored (0 answered before the limit)", fixed = TRUE)
  expect_false(grepl("Raise `max_usd`", out, fixed = TRUE))
  expect_false(grepl("spending limit", out, fixed = TRUE))
  expect_false(grepl("below the shortest length", out, fixed = TRUE))
})

test_that("a refusal by the session's token ceiling names it and keeps the lengths that ran", {
  fix_probe_registry()
  # Room for the three requests of the first length and one of the second.
  whole <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                           lengths = c(2000, 4000))
  first <- whole$results[whole$results$length == 2000, , drop = FALSE]
  fix_probe_session_limit(max_tokens_total = sum(first$prompt_tokens) + 3 * 32 + 4500)
  p <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1, lengths = c(2000, 4000),
                       register = TRUE)
  expect_identical(p$stop_reason, "limit")
  expect_identical(p$refused_by, "tokens")
  expect_match(p$refusal, "token ceiling reached", fixed = TRUE)
  expect_identical(p$refused_at, 4000L)
  expect_true(is.na(p$stopped_at))
  refused <- p$results[!p$results$ok, , drop = FALSE]
  expect_identical(nrow(refused), 1L)
  expect_true(is.na(refused$correct))
  # The length that ran in full is the window, a lower bound, and is stored.
  expect_identical(p$effective_window, 2000L)
  expect_identical(hr_model_info("probe-fix")$effective_window, 2000L)
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_match(out, "effective window at least 2,000 of", fixed = TRUE)
  expect_match(out, "A run limit (tokens) refused a request at the 4,000 length", fixed = TRUE)
  expect_match(out, "4,000 tokens  not scored (1 answered before the limit)", fixed = TRUE)
  expect_false(grepl("Raise `max_usd`", out, fixed = TRUE))
  expect_false(grepl("spending limit", out, fixed = TRUE))
})

test_that("a spending refusal is still the budget, and names the limit that refused", {
  fix_probe_registry()
  est <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                         lengths = fix_probe_lengths)$estimate_usd
  p <- hr_probe_window(fix_probe_recaller(1.6), "probe-fix", max_usd = est * 1.01,
                       lengths = fix_probe_lengths)
  expect_identical(p$stop_reason, "budget")
  expect_identical(p$refused_by, "cost")
  expect_match(p$refusal, "spending limit reached", fixed = TRUE)
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_match(out, "Raise `max_usd` to probe further.", fixed = TRUE)
  expect_false(grepl("A run limit", out, fixed = TRUE))
  # A probe no limit refused carries neither.
  whole <- hr_probe_window(fix_probe_recaller(), "probe-fix", max_usd = 1,
                           lengths = c(2000, 4000))
  expect_true(is.na(whole$refused_by))
  expect_true(is.na(whole$refusal))
  # A "limit" object without the two fields (edited, or cut down) prints.
  bare <- structure(list(model = "probe-fix", context_window = 64000L,
                         effective_window = NA_integer_,
                         results = data.frame(length = 2000L, depth = 0.1, correct = NA,
                                              prompt_tokens = 2003L, input_tokens = NA_integer_,
                                              ok = FALSE),
                         estimate_usd = 0.01, spent_usd = 0, stopped_at = NA_integer_,
                         stop_reason = "limit", refused_at = 2000L),
                    class = "hr_window_probe")
  expect_output(print(bare), "A run limit (unknown) refused a request at the 2,000 length",
                fixed = TRUE)
})
