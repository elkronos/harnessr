# Fixes from the third review of R/core-transport-call.R. Offline: mock and
# backend clients, and an HTTP client whose http_call() is replaced.

test_that("a reply with no usage counts its tool calls and the tool definitions", {
  hr_register_model("fix3-local", context_window = 100000, max_output = 8000,
                    input_usd = 1, output_usd = 10)
  args <- as.character(jsonlite::toJSON(
    list(path = "R/b.R", content = paste(sprintf("g%d <- function(x) x + %d", 1:60, 1:60),
                                         collapse = "\n")), auto_unbox = TRUE))
  calls <- list(list(id = "c1", name = "create", arguments = args))
  tools <- list(hr_tool("create", paste("Create a file.", strrep("A long description. ", 40)),
                        parameters = list(type = "object",
                                          properties = list(path = list(type = "string")))))
  msgs <- list(list(role = "user", content = "Write the file."))
  tool_tokens <- harnessr:::tool_definition_tokens(tools, "fix3-local")
  arg_tokens <- sum(hr_count_tokens(args))
  expect_gt(tool_tokens, 100)
  expect_gt(arg_tokens, 100)

  fake <- function(client, url, body) {
    harnessr:::gr_result(TRUE, text = "", tool_calls = calls, finish_reason = "tool_calls",
                         usage = list(input = NA_integer_, output = NA_integer_))
  }
  cl <- hr_client(model = "fix3-local", api = "chat", base_url = "http://localhost:9/v1",
                  api_key = "none")
  tr <- hr_trace()
  res <- testthat::with_mocked_bindings(hr_call(cl, msgs, tools = tools, trace = tr),
                                        http_call = fake, .package = "harnessr")
  expect_gte(res$usage$output, arg_tokens)
  expect_gte(res$usage$input, tool_tokens)
  expect_false(identical(res$usage$provenance, "reported"))
  expect_gt(tr$spent_usd, arg_tokens * 10 / 1e6)

  # The handler path gives the same figures for the same reply.
  mk <- hr_mock_client(function(m, p) harnessr:::gr_result(TRUE, text = "", tool_calls = calls))
  res2 <- hr_call(mk, msgs, tools = tools, model = "fix3-local")
  expect_identical(res2$usage$output, res$usage$output)
  expect_identical(res2$usage$input, res$usage$input)
  # A handler is still given the count of the message text alone.
  expect_lt(mk$calls()[[1]]$params$prompt_tokens, tool_tokens)
})

test_that("an estimated input counts the schema, and a reported one is kept", {
  schema <- list(type = "object",
                 properties = list(answer = list(type = "string", description =
                                                   strrep("what the answer is. ", 30))))
  fake <- function(usage) function(client, url, body) {
    harnessr:::gr_result(TRUE, text = "{\"answer\":\"x\"}", usage = usage)
  }
  cl <- hr_client(model = "gpt-4o", api_key = "not-a-real-key-000",
                  base_url = "http://127.0.0.1:9/v1")
  plain <- testthat::with_mocked_bindings(
    hr_call(cl, "hi"), http_call = fake(list(input = NA_integer_, output = NA_integer_)),
    .package = "harnessr")
  est <- testthat::with_mocked_bindings(
    hr_call(cl, "hi", schema = schema),
    http_call = fake(list(input = NA_integer_, output = NA_integer_)), .package = "harnessr")
  expect_gt(est$usage$input, plain$usage$input + 100)
  rep <- testthat::with_mocked_bindings(
    hr_call(cl, "hi", schema = schema), http_call = fake(list(input = 5L, output = 2L)),
    .package = "harnessr")
  expect_identical(rep$usage$input, 5L)
  expect_identical(rep$usage$output, 2L)
  expect_identical(rep$usage$provenance, "reported")
})

test_that("an attempt that may have been billed is charged the whole request", {
  tools <- list(hr_tool("create", strrep("A long description. ", 40)))
  fake <- function(client, url, body) {
    r <- harnessr:::gr_result(TRUE, text = "ok", usage = list(input = 10L, output = 1L))
    r$prompts_owed <- 1L
    r
  }
  cl <- hr_client(model = "gpt-4o", api_key = "not-a-real-key-000",
                  base_url = "http://127.0.0.1:9/v1")
  res <- testthat::with_mocked_bindings(hr_call(cl, "hi", tools = tools), http_call = fake,
                                        .package = "harnessr")
  expect_gte(res$usage$input, 10L + harnessr:::tool_definition_tokens(tools, "gpt-4o"))
  expect_null(res[["prompts_owed", exact = TRUE]])
})

overflow_case <- function(status, err, mark = NULL) {
  n <- 0L
  old <- hr_options(on_overflow = function(messages, info) {
    n <<- n + 1L
    list(list(role = "user", content = "short"))
  })
  on.exit(hr_options(old), add = TRUE)
  cl <- hr_backend_client(function(messages, params) {
    if (nchar(messages[[length(messages)]]$content) > 100) {
      if (identical(mark, "raise")) {
        stop(structure(class = c("hr_context_overflow", "error", "condition"),
                       list(message = err, call = NULL)))
      }
      r <- harnessr:::gr_result(FALSE, "", status = status, error = err)
      if (identical(mark, "flag")) r$overflow <- TRUE
      if (identical(mark, "class")) r$error_class <- "hr_context_overflow"
      r
    } else {
      harnessr:::gr_result(TRUE, "ok", usage = list(input = 5L, output = 1L))
    }
  }, model = "mock-model")
  tr <- hr_trace()
  res <- suppressWarnings(hr_call(cl, strrep("word ", 200), trace = tr))
  list(ok = res$ok, refits = n, first = tr$steps[[1]])
}

test_that("more servers' overflow refusals are recognised", {
  tgi <- paste0("Input validation error: `inputs` tokens + `max_new_tokens` must be <= 4096. ",
                "Given: 5000 `inputs` tokens and 512 `max_new_tokens`")
  for (case in list(list(422L, tgi),
                    list(422L, "maximum context length exceeded"),
                    list(400L, "Requested input length 9000 exceeds maximum input length 8192"),
                    list(400L, "This model's maximum context length is 8192 tokens"))) {
    out <- overflow_case(case[[1]], case[[2]])
    expect_true(out$ok, info = case[[2]])
    expect_identical(out$refits, 1L, info = case[[2]])
    expect_identical(out$first$overflow$status, case[[1]], info = case[[2]])
  }
  # Still not one: a rate limit, a bare 400, a 500 with the wording.
  for (case in list(list(429L, "too many tokens per minute"), list(400L, "bad request"),
                    list(500L, "maximum context length"))) {
    out <- overflow_case(case[[1]], case[[2]])
    expect_false(out$ok, info = case[[2]])
    expect_identical(out$refits, 0L, info = case[[2]])
  }
})

test_that("a handler can say its failure is a context overflow", {
  for (mark in c("flag", "class", "raise")) {
    out <- overflow_case(NA_integer_, "the window is full", mark = mark)
    expect_true(out$ok, info = mark)
    expect_identical(out$refits, 1L, info = mark)
    expect_true(is.list(out$first$overflow), info = mark)
  }
  # Unmarked, the same failure is an ordinary error.
  out <- overflow_case(NA_integer_, "the window is full")
  expect_false(out$ok)
  expect_identical(out$refits, 0L)
  # A mark on a reply that succeeded is not a refusal.
  ok <- harnessr:::gr_result(TRUE, "fine")
  ok$overflow <- TRUE
  expect_false(harnessr:::is_context_overflow(harnessr:::handler_result(ok, "mock-model", 1L)))
})

test_that("a session's extra overflow phrases and statuses add to the built-in ones", {
  res <- harnessr:::gr_result(FALSE, "", status = 409L, error = "Window Blown by 12 tokens")
  expect_false(harnessr:::is_context_overflow(res))
  opts <- c(hr_options(), list(overflow_phrases = "window blown", overflow_status = 409L))
  testthat::local_mocked_bindings(hr_options = function(...) opts, .package = "harnessr")
  expect_true(harnessr:::is_context_overflow(res))
  # The built-in ones still hold, and a phrase alone is not enough.
  expect_true(harnessr:::is_context_overflow(
    harnessr:::gr_result(FALSE, "", status = 400L, error = "prompt is too long")))
  expect_false(harnessr:::is_context_overflow(
    harnessr:::gr_result(FALSE, "", status = 500L, error = "window blown")))
  raised <- harnessr:::gr_result(FALSE, "", error = "HTTP 409 Conflict: window blown")
  expect_identical(harnessr:::overflow_status(raised, harnessr:::overflow_statuses()), 409L)
})

test_that("hr_call() refuses a temperature that is not one number of 0 or more", {
  cl <- hr_mock_client()
  for (bad in list(NA, "hot", c(0, 1), Inf, -3, NA_real_, TRUE, numeric(0))) {
    expect_error(hr_call(cl, "hi", temperature = bad), class = "gr_bad_setting")
  }
  expect_length(cl$calls(), 0L)
  expect_true(hr_call(cl, "hi", temperature = 0)$ok)
  expect_true(hr_call(cl, "hi", temperature = 1.5)$ok)
  expect_true(hr_call(cl, "hi")$ok)
  expect_identical(cl$calls()[[2]]$params$temperature, 1.5)
  expect_error(harnessr:::gr_call_json(cl, "hi", schema = list(type = "object"),
                                       temperature = c(0, 1)), class = "gr_bad_setting")
})

test_that("hr_call() refuses a `trace` that is not a trace", {
  cl <- hr_mock_client()
  g <- hr_governor(max_calls = 1)
  for (bad in list(list(governor = g), "run-1", data.frame(calls = 1), FALSE)) {
    expect_error(hr_call(cl, "a", trace = bad), class = "gr_bad_setting")
  }
  expect_length(cl$calls(), 0L)
  tr <- hr_trace(governor = g)
  expect_true(hr_call(cl, "a", trace = tr)$ok)
  expect_false(hr_call(cl, "b", trace = tr)$ok)
  expect_true(hr_call(cl, "c", trace = NULL)$ok)
})

test_that("a request step keeps no credentials of its client's address", {
  sent <- function(url) {
    cl <- hr_mock_client()
    cl$base_url <- url
    tr <- hr_trace()
    expect_true(hr_call(cl, "hi", trace = tr)$ok)
    path <- tempfile(fileext = ".json")
    on.exit(unlink(path, expand = FALSE))
    hr_trace_save(tr, path)
    # A replay of it records the same address again.
    again <- hr_trace()
    expect_true(hr_call(hr_replay_client(path), "hi", trace = again)$ok)
    expect_identical(again$steps[[1]]$params_sent$base_url, tr$steps[[1]]$params_sent$base_url)
    list(value = tr$steps[[1]]$params_sent$base_url, file = paste(readLines(path), collapse = "\n"))
  }
  got <- sent("https://alice:hunter2pw@gw.example.org/v1?key=abcq1w2e3")
  expect_match(got$value, "^https://gw.example.org/v1 \\[query hidden [0-9a-f]{6}\\]$")
  expect_false(grepl("hunter2pw|abcq1w2e3|alice", got$file))
  for (plain in c("https://gw.example.org/v1", "http://127.0.0.1:9/v1", "mock://", NA)) {
    expect_identical(sent(plain)$value, plain)
  }
  # An HTTP client's address goes through the same record.
  cl <- hr_client("gpt-4o-mini", api_key = "k", base_url = "https://alice:hunter2pw@gw.example.org/v1")
  rec <- harnessr:::sent_params("m", "chat", cl$base_url, 1L, NULL, NULL, NULL, NULL, NULL)
  expect_identical(rec$base_url, "https://gw.example.org/v1")
  expect_identical(cl$base_url, "https://alice:hunter2pw@gw.example.org/v1")
})

test_that("an empty reply a handler returns as a gr_result is a failure", {
  ask <- function(res, ...) hr_call(hr_backend_client(function(m, p) res), "q", model = "gpt-4o-mini", ...)
  got <- ask(gr_result(TRUE, text = " \n", usage = list(input = 12L, output = 3L)))
  expect_false(got$ok)
  expect_identical(got$text, "")
  expect_identical(got$error, "empty completion")
  expect_identical(got$finish_reason, "empty")
  # What it used is still counted.
  expect_identical(got$usage$input, 12L)
  expect_identical(got$usage$output, 3L)
  # A reason the handler gave stays.
  got <- ask(gr_result(TRUE, text = "", finish_reason = "content_filter"))
  expect_false(got$ok)
  expect_identical(got$finish_reason, "content_filter")
  # The calls are the answer of a reply that asks for tools.
  call <- list(list(id = "c1", name = "t", arguments = "{}"))
  got <- hr_call(hr_mock_client(function(m, p) gr_result(TRUE, text = "", tool_calls = call)), "q",
                 tools = hr_tool("t", "d"))
  expect_true(got$ok)
  expect_identical(got$tool_calls[[1]]$id, "c1")
})
