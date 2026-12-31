# test-fix3-core-transport-probe.R: the up-front estimate of
# hr_probe_window() is built as the governor prices each request, so a
# `max_usd` the estimate allows is never refused part-way.

fix3_probe_registry <- function(env = parent.frame()) {
  old <- harnessr:::hr_state$models
  withr::defer(assign("models", old, envir = harnessr:::hr_state), envir = env)
  # A price list with a cache-write price above the input price.
  hr_register_model("fix3-cw", context_window = 200000, max_output = 4000, input_usd = 10,
                    output_usd = 10, cache_write_usd = 12.5, cached_input_usd = 1)
  hr_register_model("fix3-plain", context_window = 200000, max_output = 4000, input_usd = 3,
                    output_usd = 15)
}

fix3_probe_recaller <- function(counter = NULL) {
  hr_mock_client(function(messages, params) {
    if (!is.null(counter)) counter$n <- counter$n + 1L
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    sub(".* is ", "", q)
  })
}

# The smallest `max_usd` the up-front check lets through, by bisection.
fix3_probe_least <- function(model, lengths, depths) {
  passes <- function(m) {
    !inherits(tryCatch(hr_probe_window(fix3_probe_recaller(), model, max_usd = m,
                                       lengths = lengths, depths = depths),
                       hr_probe_over_budget = function(e) e), "hr_probe_over_budget")
  }
  lo <- 0
  hi <- 10
  for (i in 1:30) {
    mid <- (lo + hi) / 2
    if (passes(mid)) hi <- mid else lo <- mid
  }
  hi
}

test_that("a max_usd the estimate allows is not refused part-way", {
  fix3_probe_registry()
  cases <- list(
    list(model = "fix3-cw", lengths = c(2000, 4000, 8000, 16000), depths = c(0.1, 0.5, 0.9)),
    list(model = "fix3-cw", lengths = 16000, depths = 0.5),
    list(model = "fix3-plain", lengths = 16000, depths = 0.5),
    list(model = "fix3-plain", lengths = c(8000, 16000), depths = 0.5))
  for (case in cases) {
    least <- fix3_probe_least(case$model, case$lengths, case$depths)
    p <- hr_probe_window(fix3_probe_recaller(), case$model, max_usd = least * 1.0001,
                         lengths = case$lengths, depths = case$depths)
    expect_identical(p$stop_reason, "complete")
    expect_true(is.na(p$refused_at))
    expect_identical(p$effective_window, as.integer(max(case$lengths)))
    expect_lte(p$spent_usd, p$estimate_usd)
  }
})

test_that("a max_usd the old estimate allowed is refused before any request", {
  fix3_probe_registry()
  lengths <- c(2000, 4000, 8000, 16000)
  depths <- c(0.1, 0.5, 0.9)
  # The estimate as it was: prompts at the input price with five percent on top.
  old <- as.numeric(hr_estimate_cost("fix3-cw", sum(lengths) * length(depths) * 1.05,
                                     32 * length(lengths) * length(depths)))
  counter <- new.env()
  counter$n <- 0L
  expect_error(hr_probe_window(fix3_probe_recaller(counter), "fix3-cw", max_usd = old * 1.01,
                               lengths = lengths, depths = depths),
               class = "hr_probe_over_budget")
  expect_identical(counter$n, 0L)
})

test_that("the estimate prices a prompt at the cache-write price when that is higher", {
  fix3_probe_registry()
  p <- hr_probe_window(fix3_probe_recaller(), "fix3-cw", max_usd = 5, lengths = c(2000, 4000),
                       depths = 0.5)
  framing <- harnessr:::.gr_message_overhead + harnessr:::.gr_reply_overhead
  bound <- vapply(p$results$prompt_tokens, function(n) {
    sent <- ceiling((n + framing) * (1 + hr_options("safety_margin")))
    as.numeric(hr_estimate_cost("fix3-cw", sent, 32, cache_write_tokens = sent))
  }, numeric(1))
  expect_equal(p$estimate_usd, sum(bound))
})

test_that("a session reserve_usd is taken off max_usd before any request", {
  fix3_probe_registry()
  least <- fix3_probe_least("fix3-plain", c(2000, 4000), 0.5)
  old <- hr_options("reserve_usd")
  withr::defer(hr_options(reserve_usd = old))
  hr_options(reserve_usd = least / 10)
  counter <- new.env()
  counter$n <- 0L
  expect_error(hr_probe_window(fix3_probe_recaller(counter), "fix3-plain",
                               max_usd = least * 1.0001, lengths = c(2000, 4000), depths = 0.5),
               "reserve_usd", class = "hr_probe_over_budget")
  expect_identical(counter$n, 0L)
  p <- hr_probe_window(fix3_probe_recaller(counter), "fix3-plain",
                       max_usd = least * 1.0001 + least / 10, lengths = c(2000, 4000),
                       depths = 0.5)
  expect_identical(p$stop_reason, "complete")
})

test_that("a length asked for that does not fit the window is named in a warning", {
  fix3_probe_registry()
  ask <- function(...) hr_probe_window(fix3_probe_recaller(), "fix3-plain", max_usd = 5, depths = 0.5, ...)
  w <- NULL
  p <- withCallingHandlers(ask(lengths = c(1000, 500000, 3e9)), hr_probe_lengths_skipped = function(e) {
    w <<- c(w, conditionMessage(e))
    invokeRestart("muffleWarning")
  })
  expect_length(w, 1L)
  expect_match(w, "500000, 3000000000", fixed = TRUE)
  expect_match(w, "200000", fixed = TRUE)
  expect_identical(p$results$length, 1000L)
  expect_identical(p$stop_reason, "complete")
  # The default lengths are those that fit, so none is missed.
  hr_register_model("fix3-small", context_window = 12000, max_output = 1000, input_usd = 1, output_usd = 1)
  expect_no_warning(p <- hr_probe_window(fix3_probe_recaller(), "fix3-small", max_usd = 5, depths = 0.5))
  expect_identical(p$results$length, 8000L)
})
