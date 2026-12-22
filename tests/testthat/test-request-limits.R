# test-request-limits.R: which failed requests are retried, how long one
# waits, and what an unread or interrupted one is charged. httr::POST() is
# replaced, so nothing is sent.

rl_response <- function(status, body = "{}", headers = list()) {
  structure(list(url = "https://x.invalid/v1", status_code = as.integer(status),
                 headers = structure(c(list(`content-type` = "application/json"), headers),
                                     class = c("insensitive", "list")),
                 content = charToRaw(body)), class = "response")
}
rl_ok <- paste0('{"id":"r","model":"rl-model","choices":[{"finish_reason":"stop","message":',
                '{"role":"assistant","content":"hi"}}],"usage":{"prompt_tokens":10,',
                '"completion_tokens":2}}')
rl_client <- function(retries = 2L) {
  hr_client(model = "rl-model", api = "chat", api_key = "k", base_url = "https://x.invalid/v1",
            max_retries = retries, retry_pause_base = 0)
}
rl_register <- function() {
  hr_register_model("rl-model", context_window = 100000, max_output = 4000, input_usd = 1,
                    output_usd = 10)
}
# Answers each request with the next of `replies`; counts them in `sent()`.
rl_server <- function(replies, env = parent.frame()) {
  n <- 0L
  waits <- numeric()
  testthat::local_mocked_bindings(POST = function(url, ...) {
    n <<- n + 1L
    for (a in list(...)) if (inherits(a, "request")) {
      waits <<- c(waits, a$options$timeout_ms / 1000)
    }
    r <- replies[[min(n, length(replies))]]
    if (is.function(r)) r() else r
  }, .package = "httr", .env = env)
  list(sent = function() n, waits = function() waits)
}

test_that("an overloaded reply is retried and x-should-retry is followed", {
  local_registries()
  hr_options(verbose = FALSE)
  rl_register()
  s <- rl_server(list(rl_response(529), rl_response(200, rl_ok)))
  expect_true(hr_call(rl_client(), "hello")$ok)
  expect_identical(s$sent(), 2L)
  s <- rl_server(list(rl_response(500, headers = list(`x-should-retry` = "false"))))
  r <- hr_call(rl_client(), "hello")
  expect_identical(s$sent(), 1L)
  expect_false(r$retryable)
  s <- rl_server(list(rl_response(400, headers = list(`x-should-retry` = "true")),
                      rl_response(200, rl_ok)))
  expect_true(hr_call(rl_client(), "hello")$ok)
  expect_identical(s$sent(), 2L)
})

test_that("retry-after is read as seconds or as a date", {
  wait <- function(v, now = as.POSIXct("2026-01-02 03:04:05", tz = "UTC")) {
    harnessr:::retry_after(rl_response(429, headers = list(`retry-after` = v)), now)
  }
  expect_identical(wait("7"), 7)
  expect_identical(wait("Fri, 02 Jan 2026 03:04:25 GMT"), 20)
  expect_identical(wait("Fri, 02 Jan 2026 03:04:00 GMT"), 0)
  expect_identical(wait("Fri, 02 Jan 2026 09:00:00 GMT"), 60)
  expect_null(wait("soon"))
  expect_null(harnessr:::retry_after(rl_response(429)))
})

test_that("one request waits no longer than the run has left", {
  local_registries()
  rl_register()
  s <- rl_server(list(rl_response(200, rl_ok)))
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 30))
  hr_call(rl_client(), "hello", trace = tr)
  expect_lte(s$waits(), 30)
  expect_gt(s$waits(), 1)
  s <- rl_server(list(rl_response(200, rl_ok)))
  hr_call(rl_client(), "hello")
  expect_gte(s$waits(), 60)
})

test_that("a reply that never came back is charged at its output cap", {
  local_registries()
  hr_options(verbose = FALSE)
  rl_register()
  timeout <- function() simpleError("Timeout was reached: Operation timed out with 0 bytes received")
  rl_server(list(timeout))
  tr <- hr_trace()
  r <- hr_call(rl_client(0L), "hello", max_output = 300, trace = tr)
  expect_identical(r$usage$output, 300L)
  expect_identical(tr$tokens_out, 300L)
  # Two lost, then a good reply: two caps and the reply's own tokens.
  rl_server(list(timeout, timeout, rl_response(200, rl_ok)))
  expect_identical(hr_call(rl_client(), "hello", max_output = 300)$usage$output, 602L)
  # Billed and unreadable.
  rl_server(list(rl_response(200, "not json")))
  expect_identical(hr_call(rl_client(), "hello", max_output = 300)$usage$output, 300L)
  # Never sent: nothing.
  rl_server(list(simpleError("Could not resolve host: x.invalid")))
  expect_identical(hr_call(rl_client(0L), "hello", max_output = 300)$usage$output, 0L)
})

test_that("a retry is held to the lost replies' cost too", {
  local_registries()
  rl_register()
  s <- rl_server(list(simpleError("Timeout was reached: 0 bytes received")))
  # One reply at its cap is 0.01 US dollars, so two do not fit.
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.015))
  r <- hr_call(rl_client(), "hello", max_output = 1000, trace = tr)
  expect_identical(s$sent(), 1L)
  expect_identical(r$retry_refused, "cost")
})

test_that("an interrupted request is recorded at its worst case, once", {
  local_registries()
  rl_register()
  stop_now <- function() {
    signalCondition(structure(class = c("interrupt", "condition"),
                              list(message = "", call = NULL)))
  }
  rl_server(list(stop_now))
  tr <- hr_trace()
  got <- tryCatch(hr_call(rl_client(), "hello", max_output = 300, trace = tr),
                  interrupt = function(c) "stopped")
  expect_identical(got, "stopped")
  expect_identical(tr$calls, 1L)
  expect_identical(tr$tokens_out, 300L)
  expect_gt(tr$tokens_in, 0L)
  expect_match(tr$steps[[1]]$error, "interrupted")
  # Nothing sent yet: nothing recorded.
  testthat::local_mocked_bindings(client_dispatch = function(client, req) stop_now(),
                                  .package = "harnessr")
  tr2 <- hr_trace()
  tryCatch(hr_call(rl_client(), "hello", trace = tr2), interrupt = function(c) NULL)
  expect_identical(tr2$calls, 0L)
})
