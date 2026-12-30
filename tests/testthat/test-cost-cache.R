fake_json_resp <- function(json) structure(
  list(content = charToRaw(json), status_code = 200L,
       headers = list(`content-type` = "application/json; charset=utf-8"),
       all_headers = list(), url = "mock://"), class = "response")

reply <- function(usage) {
  paste0('{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}],"usage":',
         usage, '}')
}

test_that("cache-inclusive and cache-apart replies give the same billed tokens", {
  inclusive <- parse_response(fake_json_resp(reply(paste0(
    '{"prompt_tokens":1000,"completion_tokens":50,',
    '"prompt_tokens_details":{"cached_tokens":800}}'))), "chat")
  apart <- parse_response(fake_json_resp(reply(paste0(
    '{"input_tokens":200,"output_tokens":50,"cache_read_input_tokens":800,',
    '"cache_creation_input_tokens":0}'))), "chat")
  expect_identical(inclusive$usage$input, apart$usage$input)
  expect_identical(apart$usage$input, 1000L)
  expect_identical(inclusive$usage$cached_input, apart$usage$cached_input)
  expect_identical(apart$usage$output, 50L)
  expect_null(inclusive$usage$convention)
  expect_identical(apart$usage$convention, "cache_apart")
  expect_null(inclusive$usage$cache_write)
  expect_identical(apart$usage$cache_write, 0L)
})

test_that("a cache write is counted into the input and recorded apart", {
  r <- parse_response(fake_json_resp(reply(
    '{"input_tokens":100,"output_tokens":10,"cache_creation_input_tokens":900}')), "chat")
  expect_identical(r$usage$input, 1000L)
  expect_identical(r$usage$cache_write, 900L)
  expect_null(r$usage$cached_input)
})

test_that("a reply with no cache fields reads as it always did", {
  r <- parse_response(fake_json_resp(reply('{"prompt_tokens":12,"completion_tokens":3}')),
                      "chat")
  expect_identical(r$usage$input, 12L)
  expect_false(any(c("cache_write", "convention", "cached_input") %in% names(r$usage)))
})

test_that("cache writes are priced at their own rate only where the model has one", {
  local_registries()
  hr_register_model("cache-model", context_window = 100000, max_output = 4000,
                    input_usd = 2, output_usd = 10, cached_input_usd = 0.2,
                    cache_write_usd = 2.5)
  hr_register_model("plain-model", context_window = 100000, max_output = 4000,
                    input_usd = 2, output_usd = 10)
  expect_equal(hr_estimate_cost("cache-model", 1000, 0, cache_write_tokens = 900),
               (100 * 2 + 900 * 2.5) / 1e6)
  # Cached and written together are at most the input.
  expect_equal(hr_estimate_cost("cache-model", 1000, 0, cached_input_tokens = 800,
                                cache_write_tokens = 300),
               (200 * 2 + 800 * 0.2 + 200 * 0.5) / 1e6)
  # No rate registered: 1.25 times the input price.
  expect_equal(hr_estimate_cost("plain-model", 1000, 0, cache_write_tokens = 900),
               (100 * 2 + 900 * 2.5) / 1e6)
  expect_equal(hr_estimate_cost("cache-model", 1000, 0),
               hr_estimate_cost("cache-model", 1000, 0, cache_write_tokens = 0))
  m <- hr_models()
  expect_true("cache_write_usd_per_1m" %in% names(m))
  expect_identical(m$cache_write_usd_per_1m[m$id == "cache-model"], 2.5)
  d <- hr_estimate_cost("cache-model", 1000, 0, cache_write_tokens = 900, detail = TRUE)
  expect_equal(d$usd, (100 * 2 + 900 * 2.5) / 1e6)
})

test_that("a trace records cache writes and prices them", {
  local_registries()
  hr_register_model("cache-model", context_window = 100000, max_output = 4000,
                    input_usd = 2, output_usd = 10, cache_write_usd = 2.5)
  cl <- hr_mock_client(function(m, p) gr_result(
    TRUE, "ok", usage = usage_record(1000L, 10L, "reported", cache_write = 900L,
                                     convention = "cache_apart")))
  tr <- hr_trace()
  res <- hr_call(cl, "hi", model = "cache-model", trace = tr)
  expect_true(res$ok)
  tok <- tr$steps[[1]]$tokens
  expect_identical(tok$cache_write, 900L)
  expect_identical(tok$convention, "cache_apart")
  want <- (100 * 2 + 900 * 2.5 + 10 * 10) / 1e6
  expect_equal(sum(hr_trace_cost(tr)$usd), want)
  expect_equal(tr$spent_usd, want)
})

test_that("a models file may give a cache-write price", {
  local_registries()
  f <- withr::local_tempfile(fileext = ".csv")
  writeLines(c("id,context_window,max_output,input_usd,output_usd,cache_write_usd",
               "file-model,100000,4000,2,10,2.5"), f)
  hr_load_models(f)
  expect_identical(hr_model_info("file-model")$cache_write_usd, 2.5)
})

test_that("the cost by model is the sum of the steps' costs when a step reports more than its input", {
  local_registries()
  for (rate in list(1, NULL)) {
    hr_register_model("odd-model", context_window = 100000, max_output = 4000, input_usd = 10,
                      output_usd = 20, cached_input_usd = rate, cache_write_usd = 12)
    tr <- hr_trace()
    for (i in 1:3) hr_call(hr_mock_client("ok"), "hi", model = "odd-model", trace = tr)
    tok <- list(list(input = 100L, output = 10L, cached_input = 150L, cache_write = 40L),
                list(input = 1000L, output = 10L, cached_input = 0L, cache_write = 0L),
                list(input = 200L, output = 10L, cached_input = 50L, cache_write = 900L))
    for (i in 1:3) tr$steps[[i]]$tokens <- tok[[i]]
    cost <- hr_trace_cost(tr)
    expect_equal(cost$usd, sum(as.data.frame(tr)$usd))
    # The counts stay as they were reported.
    expect_identical(cost$paid_cached_in, 200L)
    # An unknown input still makes the cost unknown.
    tr$steps[[2]]$tokens$input <- NULL
    expect_identical(hr_trace_cost(tr)$usd, NA_real_)
  }
})
