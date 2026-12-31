# Token counters of a trace past the integer range.

test_that("a trace's token counters pass 2,147,483,647 without turning NA", {
  cl <- hr_mock_client(function(messages, params) "ok")
  tr <- hr_trace(governor = hr_governor(max_tokens_total = 3e9, max_calls = 100,
                                        max_cost_usd = 100))
  hr_call(cl, "hello", trace = tr)
  expect_true(is.integer(tr$tokens_in))
  before_out <- tr$tokens_out
  tr$tokens_in <- .Machine$integer.max - 2L
  expect_no_warning(hr_call(cl, "hello again", trace = tr))
  expect_false(is.na(tr$tokens_in))
  expect_gt(tr$tokens_in, .Machine$integer.max)
  expect_equal(tr$tokens_in, round(tr$tokens_in))
  expect_gt(tr$tokens_out, before_out)
  s <- hr_trace_summary(tr)
  expect_equal(s$tokens_in, tr$tokens_in)
  # The token ceiling still counts the prompt tokens.
  expect_equal(tokens_used(tr), tr$tokens_in + tr$tokens_out)
  out <- paste(capture.output(print(tr)), collapse = "\n")
  expect_match(out, sprintf("%s in / ", format(tr$tokens_in, scientific = FALSE)), fixed = TRUE)
  expect_false(grepl("NA in|e\\+", out))
})

test_that("counters stay integers while they fit", {
  cl <- hr_mock_client(function(messages, params) "ok")
  tr <- hr_trace()
  expect_identical(tr$tokens_in, 0L)
  hr_call(cl, "hello", trace = tr)
  expect_true(is.integer(tr$tokens_in))
  expect_true(is.integer(tr$tokens_out))
  s <- hr_trace_summary(tr)
  expect_true(is.integer(s$tokens_in))
  expect_true(is.integer(s$embed_tokens))
  expect_true(is.integer(s$tokens_reasoning))
  expect_identical(token_count_add(5L, 7L), 12L)
  expect_identical(token_count_add(NULL, 7), 7L)
  expect_identical(token_count_add(5L, NULL), 5L)
  expect_identical(token_count_add(5L, NA), 5L)
  expect_identical(token_count_add(.Machine$integer.max, 1L), .Machine$integer.max + 1)
})

test_that("folding a child trace in does not overflow the parent's counters", {
  parent <- hr_trace()
  child <- hr_trace()
  parent$tokens_in <- .Machine$integer.max - 1L
  parent$tokens_out <- .Machine$integer.max
  parent$embed_tokens <- .Machine$integer.max
  child$tokens_in <- 10L
  child$tokens_out <- 10L
  child$embed_tokens <- 10L
  expect_no_warning(trace_absorb(parent, child))
  expect_equal(parent$tokens_in, .Machine$integer.max + 9)
  expect_equal(parent$tokens_out, .Machine$integer.max + 10)
  expect_equal(parent$embed_tokens, .Machine$integer.max + 10)
  s <- expect_no_warning(hr_trace_summary(parent))
  expect_equal(s$embed_tokens, .Machine$integer.max + 10)
})

test_that("the token breakdowns sum past the integer range", {
  steps <- lapply(1:3, function(i) {
    list(step = i, kind = "model", tokens = list(input = 1e9, output = 1L, cached_input = 1e9))
  })
  got <- expect_no_warning(sum_step_tokens(steps, "cached_input"))
  expect_equal(got, 3e9)
  expect_identical(sum_step_tokens(steps[1], "cached_input"), 1000000000L)
  expect_identical(sum_step_tokens(list(), "cached_input"), 0L)
})

test_that("a trace keeps no credentials of the api_base address", {
  old <- hr_options("api_base")
  on.exit(hr_options(api_base = old))
  kept <- function(url) {
    hr_options(api_base = url)
    tr <- hr_trace()
    path <- tempfile(fileext = ".json")
    on.exit(unlink(path, expand = FALSE))
    hr_trace_save(tr, path)
    expect_identical(hr_options("api_base"), url)
    list(value = tr$config$options$api_base, file = paste(readLines(path), collapse = "\n"))
  }
  got <- kept("https://user:hunter2@gw.example/v1?token=abcq1w2e3")
  expect_match(got$value, "^https://gw.example/v1 \\[query hidden [0-9a-f]{6}\\]$")
  expect_false(grepl("hunter2|abcq1w2e3|user:", got$file))
  for (plain in c("https://gw.example:8080/v1", "http://127.0.0.1:9/v1", "http://localhost:11434/v1")) {
    expect_identical(kept(plain)$value, plain)
  }
})
