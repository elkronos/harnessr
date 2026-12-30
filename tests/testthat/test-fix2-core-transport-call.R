# Retries inside one request are held to the run's limits, and a prompt with
# bytes that are not valid UTF-8 is sent, not stopped by a base error.
# Nothing here reaches the network: httr::POST is replaced in every test.

fix2_timeout <- paste0("Timeout was reached: Operation timed out after 60000 ",
                       "milliseconds with 0 bytes received")

fix2_client <- function(model, max_retries = 4L, pause = 0) {
  hr_client(api_key = "sk-local-test-not-a-key", api = "chat", base_url = "https://x.invalid",
            max_retries = max_retries, retry_pause_base = pause, model = model)
}

fix2_model <- function(id = "fix2-priced") {
  hr_register_model(id, context_window = 200000, max_output = 4000,
                    input_usd = 10, output_usd = 10)
  id
}

fix2_prompt <- function(n = 20000) paste(rep("word", n), collapse = " ")

fix2_response <- function(status, body, headers = list()) {
  structure(list(url = "https://x.invalid", status_code = status,
                 headers = structure(c(list(`content-type` = "application/json"), headers),
                                     class = c("insensitive", "list")),
                 content = charToRaw(body)), class = "response")
}

test_that("a retry after a timeout is refused when its prompt would pass the spending limit", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.30))
  seen <- NULL
  r <- withCallingHandlers(
    hr_call(fix2_client(model), fix2_prompt(), model = model, max_output = 100, trace = tr),
    hr_budget_refused = function(c) seen <<- c)
  expect_identical(sent, 1L)
  expect_false(r$ok)
  expect_identical(r$attempts, 1L)
  expect_identical(r$maybe_billed_attempts, 1L)
  expect_match(r$error, "Transport error", fixed = TRUE)
  expect_match(r$error, "not retried: spending limit reached", fixed = TRUE)
  expect_identical(r$retry_refused, "cost")
  expect_null(r[["retry_refusal", exact = TRUE]])
  expect_false(isTRUE(r$refused))
  # The attempt made is charged its prompt and stays under the limit.
  expect_lte(tr$spent_usd, 0.30)
  expect_gt(tr$spent_usd, 0.19)
  expect_length(tr$steps, 1L)
  expect_true(tr$budget_stop)
  expect_identical(tr$stop_reason, "cost")
  expect_length(tr$refusals, 1L)
  expect_identical(tr$refusals[[1]]$after_step, 1L)
  expect_s3_class(seen, "hr_budget_refused")
})

test_that("retries go on while the prompts owed still fit the limit, then stop", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  # One attempt can cost about 0.22. Three fit under 0.70, a fourth does not.
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.70))
  r <- hr_call(fix2_client(model), fix2_prompt(), model = model, max_output = 100, trace = tr)
  expect_identical(sent, 3L)
  expect_identical(r$attempts, 3L)
  expect_lte(tr$spent_usd, 0.70)
  expect_gt(tr$spent_usd, 0.59)
  expect_identical(r$retry_refused, "cost")
})

test_that("a retry is refused when the prompts owed would pass the token ceiling", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  tr <- hr_trace(governor = hr_governor(max_tokens_total = 50000))
  r <- hr_call(fix2_client(model), fix2_prompt(), model = model, max_output = 100, trace = tr)
  expect_identical(sent, 2L)
  expect_lte(tr$tokens_in, 50000)
  expect_identical(r$retry_refused, "tokens")
  expect_identical(tr$stop_reason, "tokens")
})

test_that("a retry reserves the same tools and schema that a timeout charges", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    simpleError(fix2_timeout)
  }, .package = "httr")
  long <- strrep("A long description. ", 150L)
  tools <- list(hr_tool("create", long))
  schema <- list(type = "object", properties = list(answer = list(type = "string",
                                                                  description = long)))
  check <- function(tools = NULL, schema = NULL) {
    ask <- function(tr) {
      hr_call(fix2_client(model, max_retries = 1L), "hi", max_output = 1L, trace = tr,
              tools = tools, schema = schema)
    }
    # Both attempts run with room to spare. Allow one and a half prompts
    # below, checking the two limits independently.
    both <- hr_trace()
    expect_identical(ask(both)$attempts, 2L)
    expect_gt(both$tokens_in, 500L)
    limits <- list(tokens = hr_governor(max_tokens_total = floor(0.75 * both$tokens_in)),
                   cost = hr_governor(max_cost_usd = 0.75 * both$spent_usd))
    for (kind in names(limits)) {
      tr <- hr_trace(governor = limits[[kind]])
      before <- sent
      r <- ask(tr)
      expect_identical(sent - before, 1L)
      expect_identical(r$retry_refused, kind)
      expect_equal(tr$tokens_in, both$tokens_in / 2)
      expect_equal(tr$spent_usd, both$spent_usd / 2)
    }
  }
  check(tools = tools)
  check(schema = schema)
  check(tools = tools, schema = schema)
})

test_that("a cache miss after the deadline sends no request", {
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 30))
  cl <- hr_cache_client(hr_mock_client(function(m, p) "ok"), hr_cache(write = FALSE))
  local_mocked_bindings(cache_get = function(...) {
    tr$started <- tr$started - 60
    NULL
  }, .package = "harnessr")
  r <- hr_call(cl, "hi", trace = tr)
  expect_true(r$refused)
  expect_identical(tr$stop_reason, "wall_clock")
  expect_length(tr$refusals, 1L)
  expect_length(cl$calls(), 0L)
  expect_length(tr$steps, 0L)
})

test_that("a run past its time limit makes no further attempt", {
  model <- fix2_model()
  sent <- 0L
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 30))
  # The attempt takes a minute by the run's clock, however busy the machine is.
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    tr$started <- tr$started - 60
    simpleError(fix2_timeout)
  }, .package = "httr")
  r <- hr_call(fix2_client(model), "hello", model = model, max_output = 100, trace = tr)
  expect_identical(sent, 1L)
  expect_identical(r$retry_refused, "wall_clock")
  expect_identical(tr$stop_reason, "wall_clock")
  expect_match(r$error, "time limit reached", fixed = TRUE)
})

test_that("a pause that would end past the time limit is not taken", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  # A pause is at least half its base, so 50 seconds here; the run may last 30.
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 30))
  t0 <- Sys.time()
  r <- hr_call(fix2_client(model, pause = 100), "hello", model = model, max_output = 100, trace = tr)
  took <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  expect_identical(sent, 1L)
  expect_lt(took, 15)
  expect_identical(r$retry_refused, "wall_clock")
  expect_match(r$error, "the pause of", fixed = TRUE)
  expect_match(tr$refusals[[1]]$message, "raise max_wall_clock_s", fixed = TRUE)
})

test_that("a retryable status with a long Retry-After is not waited out past the time limit", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    fix2_response(429L, '{"error":{"message":"slow down"}}', list(`retry-after` = "30"))
  }, .package = "httr")
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 20))
  t0 <- Sys.time()
  r <- suppressMessages(
    hr_call(fix2_client(model), "hello", model = model, max_output = 100, trace = tr))
  took <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  expect_identical(sent, 1L)
  expect_lt(took, 15)
  expect_false(r$ok)
  expect_identical(r$status, 429L)
  expect_true(r$retryable)
  expect_identical(r$retry_refused, "wall_clock")
  # A 429 is not charged: nothing was billed.
  expect_identical(tr$tokens_in, 0L)
})

test_that("with no limit in reach every retry is still made", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 100))
  r <- hr_call(fix2_client(model, max_retries = 3L), "hello", model = model, max_output = 100,
               trace = tr)
  expect_identical(sent, 4L)
  expect_identical(r$attempts, 4L)
  expect_identical(r$maybe_billed_attempts, 4L)
  expect_null(r$retry_refused)
  expect_false(isTRUE(tr$budget_stop))
  expect_length(tr$refusals, 0L)
})

test_that("a good reply after a timeout is charged the prompt owed, inside the limit", {
  model <- fix2_model()
  sent <- 0L
  ok_body <- paste0('{"choices":[{"message":{"role":"assistant","content":"fine"},',
                    '"finish_reason":"stop"}],"usage":{"prompt_tokens":20003,',
                    '"completion_tokens":1}}')
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    if (sent == 1L) simpleError(fix2_timeout) else fix2_response(200L, ok_body)
  }, .package = "httr")
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.70))
  r <- hr_call(fix2_client(model), fix2_prompt(), model = model, max_output = 100, trace = tr)
  expect_true(r$ok)
  expect_identical(sent, 2L)
  expect_null(r$retry_refused)
  expect_gt(tr$tokens_in, 40000)
  expect_lte(tr$spent_usd, 0.70)
})

test_that("a client with gate_retries set to FALSE by hand retries unchecked, as before", {
  model <- fix2_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  cl <- fix2_client(model)
  cl$gate_retries <- FALSE
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.30))
  r <- hr_call(cl, fix2_prompt(), model = model, max_output = 100, trace = tr)
  expect_identical(sent, 5L)
  expect_gt(tr$spent_usd, 0.99)
  expect_null(r$retry_refused)
})

test_that("http_call() without an admit function retries as it always did", {
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix2_timeout) },
                        .package = "httr")
  cl <- fix2_client(fix2_model(), max_retries = 2L)
  r <- http_call(cl, "https://x.invalid/v1/chat/completions", list(model = "m"))
  expect_identical(sent, 3L)
  expect_identical(r$prompts_owed, 2L)
  expect_null(r$retry_refusal)
})

test_that("retry_check() adds the prompts owed to what the next attempt can cost", {
  model <- fix2_model()
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.30))
  gate <- list(model = model, label = "ask", input_tokens = 20000, output_tokens = 100)
  req <- list(params = list(prompt_tokens = 20000L))
  expect_null(retry_check(tr, gate, req, owed = 0L))
  refusal <- retry_check(tr, gate, req, owed = 1L)
  expect_s3_class(refusal, "hr_budget_refused")
  expect_identical(refusal$limit, "cost")
  expect_null(retry_check(NULL, gate, req, owed = 1L, wait = 60))
})

test_that("a prompt string with bytes that are not UTF-8 is sent, converted", {
  bytes <- "caf\xe9 au lait"
  seen <- NULL
  cl <- hr_mock_client(function(messages, ...) {
    seen <<- messages[[length(messages)]]$content
    "ok"
  })
  r <- hr_call(cl, bytes)
  expect_true(r$ok)
  expect_identical(seen, "café au lait")
  expect_true(validUTF8(seen))
  # The two forms of the same call agree.
  r2 <- hr_call(cl, list(list(role = "user", content = bytes)))
  expect_true(r2$ok)
  expect_identical(seen, "café au lait")
})

test_that("normalise_messages() converts only text that is not valid UTF-8", {
  expect_identical(normalise_messages("caf\xe9")[[1]]$content, "café")
  # CP1252 quotes, not C1 controls.
  expect_identical(normalise_messages("\x93hi\x94")[[1]]$content, "“hi”")
  # Valid text keeps its bytes, carriage returns included.
  kept <- normalise_messages("one\r\ntwo é")[[1]]$content
  expect_identical(kept, "one\r\ntwo é")
  expect_identical(Encoding(kept), "UTF-8")
  parts <- normalise_messages(c("caf\xe9", "th\xe9"))[[1]]$content
  expect_identical(parts, "café\nthé")
  expect_error(normalise_messages(" \t\n"), "empty")
  expect_error(normalise_messages(" 　"), "empty")
  expect_true(hr_call(hr_mock_client(), "\xff\xfe")$ok)
})

test_that("the request body of a prompt with Latin-1 bytes is valid UTF-8 JSON", {
  body <- NULL
  local_mocked_bindings(POST = function(url, ..., body, encode) {
    body <<- body
    simpleError("Could not resolve host: x.invalid")
  }, .package = "httr")
  model <- fix2_model()
  r <- hr_call(fix2_client(model, max_retries = 0L), "caf\xe9 au lait", model = model)
  expect_false(r$ok)
  json <- as.character(jsonlite::toJSON(body, auto_unbox = TRUE))
  expect_true(validUTF8(json))
  expect_match(json, "café au lait", fixed = TRUE)
})

test_that("valid UTF-8 text next to a Latin-1 piece is not encoded twice", {
  seen <- NULL
  cl <- hr_mock_client(function(messages, ...) {
    seen <<- messages[[length(messages)]]$content
    "ok"
  })
  # A character vector: one valid piece, one Latin-1 piece.
  expect_true(hr_call(cl, c("caf\u00e9", "th\xe9"))$ok)
  expect_identical(seen, "caf\u00e9\nth\u00e9")
  # Content parts: the valid part keeps its bytes.
  parts <- list(list(type = "text", text = "x\xe9y"), list(type = "text", text = "ok \u4e2d"))
  expect_true(hr_call(cl, list(list(role = "user", content = parts)))$ok)
  expect_identical(seen, "x\u00e9y\nok \u4e2d")
  expect_identical(charToRaw(seen),
                   as.raw(c(0x78, 0xc3, 0xa9, 0x79, 0x0a, 0x6f, 0x6b, 0x20, 0xe4, 0xb8, 0xad)))
  # Unlabelled valid bytes, as a non-UTF-8 locale gives them.
  raw_valid <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  expect_identical(normalise_messages(c(raw_valid, "th\xe9"))[[1]]$content, "caf\u00e9\nth\u00e9")
})

test_that("sendable_utf8() converts only the lines that are not valid UTF-8", {
  # One string, already joined: a valid line, a Latin-1 line, a valid line.
  mixed <- rawToChar(as.raw(c(0xe4, 0xb8, 0xad, 0x0d, 0x0a, 0x74, 0x68, 0xe9, 0x0d, 0x0a,
                              0x0a, 0xc3, 0xa9, 0x0a)))
  out <- sendable_utf8(mixed)
  expect_identical(out, "\u4e2d\r\nth\u00e9\r\n\n\u00e9\n")
  expect_identical(Encoding(out), "UTF-8")
  expect_identical(normalise_messages(list(list(role = "user", content = mixed)))[[1]]$content, out)
  # Valid text is returned byte for byte; a vector keeps its length.
  expect_identical(sendable_utf8(c("a\r\nb", "caf\xe9", "")), c("a\r\nb", "caf\u00e9", ""))
  expect_identical(sendable_utf8("\x93hi\x94"), "\u201chi\u201d")
  expect_identical(sendable_utf8(character(0)), character(0))
})
