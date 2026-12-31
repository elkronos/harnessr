# test-messages-api.R: Anthropic's Messages API (`hr_client(api = "messages")`)
# against recorded-shape replies. Nothing is sent: http_call() is replaced by
# a function that keeps the body and answers from
# tests/testthat/fixtures/tool-calls/. Covers the request shape (system
# prompt, tools, tool_use and tool_result blocks, the two cache marks, no
# temperature), the reply (text, tool calls, stop reasons, refusals) and the
# cache counts in usage and cost.

msg_fixture <- function(name) {
  paste(readLines(test_path("fixtures", "tool-calls", name), warn = FALSE), collapse = "\n")
}

msg_fake_http <- function(json) structure(
  list(content = charToRaw(json), status_code = 200L,
       headers = list(`content-type` = "application/json; charset=utf-8"),
       all_headers = list(), url = "mock://"), class = "response")

msg_read_tool <- function() {
  hr_tool("read_file", "Read a file of the repository.",
          list(type = "object", properties = list(path = list(type = "string")),
               required = list("path")))
}

local_messages_http <- function(replies, env = parent.frame(), ...) {
  local_registries(env)
  hr_register_model("tool-model", context_window = 200000, max_output = 4096,
                    input_usd = 2, output_usd = 10, cached_input_usd = 0.1,
                    cache_write_usd = 2.5)
  state <- new.env()
  state$bodies <- list()
  state$urls <- character(0)
  state$i <- 0L
  testthat::local_mocked_bindings(
    http_call = function(client, url, body) {
      state$i <- state$i + 1L
      state$bodies[[state$i]] <- body
      state$urls[state$i] <- url
      parse_response(msg_fake_http(msg_fixture(replies[[state$i]])), client$api)
    }, .package = "harnessr", .env = env)
  state$client <- hr_client(api_key = "sk-ant-not-real", model = "tool-model",
                            api = "messages", ...)
  state
}

test_that("a Messages tool exchange maps both ways, with cache marks", {
  st <- local_messages_http(c("messages-call.json", "messages-answer.json"))
  sys <- list(role = "system", content = "You read code.")
  first <- hr_call(st$client, list(sys, list(role = "user", content = "What does R/a.R do?")),
                   tools = list(msg_read_tool()), temperature = 0.3)
  expect_true(first$ok)
  expect_identical(first$finish_reason, "tool_calls")
  expect_identical(first$text, "I will read it.")
  expect_identical(first$tool_calls[[1]]$id, "toolu_01")
  expect_identical(first$tool_calls[[1]]$name, "read_file")
  expect_identical(jsonlite::fromJSON(first$tool_calls[[1]]$arguments)$path, "R/a.R")
  expect_identical(st$urls[1], "https://api.anthropic.com/v1/messages")

  b1 <- st$bodies[[1]]
  expect_null(b1$temperature)
  expect_identical(b1$max_tokens > 0, TRUE)
  expect_identical(b1$tools[[1]]$name, "read_file")
  expect_identical(b1$tools[[1]]$input_schema$required[[1]], "path")
  expect_identical(b1$system[[1]]$text, "You read code.")
  expect_identical(b1$system[[1]]$cache_control, list(type = "ephemeral"))
  expect_length(b1$messages, 1L)
  expect_identical(b1$messages[[1]]$content[[1]]$cache_control, list(type = "ephemeral"))

  convo <- list(sys, list(role = "user", content = "What does R/a.R do?"),
                list(role = "assistant", content = first$text, tool_calls = first$tool_calls),
                list(role = "tool", tool_call_id = "toolu_01", content = "x <- 1"),
                list(role = "user", content = "Answer briefly."))
  second <- hr_call(st$client, convo, tools = list(msg_read_tool()))
  expect_true(second$ok)
  expect_identical(second$text, "a.R sets x to 1.")
  expect_identical(second$finish_reason, "stop")
  m <- st$bodies[[2]]$messages
  expect_length(m, 3L)
  expect_identical(vapply(m, `[[`, "", "role"), c("user", "assistant", "user"))
  expect_identical(m[[2]]$content[[1]]$text, "I will read it.")
  expect_identical(m[[2]]$content[[2]]$type, "tool_use")
  expect_identical(m[[2]]$content[[2]]$input$path, "R/a.R")
  # The tool result and the next instruction share one user turn, the result
  # first, and the mark is on the last block only.
  expect_identical(m[[3]]$content[[1]]$type, "tool_result")
  expect_identical(m[[3]]$content[[1]]$tool_use_id, "toolu_01")
  expect_identical(m[[3]]$content[[1]]$content, "x <- 1")
  expect_null(m[[3]]$content[[1]]$cache_control)
  expect_identical(m[[3]]$content[[2]]$text, "Answer briefly.")
  expect_identical(m[[3]]$content[[2]]$cache_control, list(type = "ephemeral"))
  expect_null(m[[1]]$content[[1]]$cache_control)
})

test_that("cache reads and writes are counted into the input and priced", {
  st <- local_messages_http(c("messages-call.json", "messages-answer.json"))
  tr <- hr_trace(run_id = "cache")
  first <- hr_call(st$client, "What does R/a.R do?", tools = list(msg_read_tool()), trace = tr)
  expect_identical(first$usage$input, 620L)
  expect_identical(first$usage$cache_write, 600L)
  second <- hr_call(st$client, "Again.", trace = tr)
  expect_identical(second$usage$input, 672L)
  expect_identical(second$usage$cached_input, 600L)
  expect_identical(second$usage$cache_write, 60L)
  want <- hr_estimate_cost("tool-model", input_tokens = 672, output_tokens = 9,
                           cached_input_tokens = 600, cache_write_tokens = 60)
  full <- hr_estimate_cost("tool-model", input_tokens = 672, output_tokens = 9)
  expect_lt(as.numeric(want), as.numeric(full) / 2)
  costs <- hr_trace_cost(tr)
  expect_equal(sum(costs$usd), as.numeric(hr_estimate_cost(
    "tool-model", input_tokens = 620, output_tokens = 30, cache_write_tokens = 600)) +
      as.numeric(want), tolerance = 1e-9)
})

test_that("prompt_cache = 'none' marks nothing and '1h' marks with the longer life", {
  st <- local_messages_http("messages-answer.json", prompt_cache = "none")
  hr_call(st$client, list(list(role = "system", content = "S."),
                          list(role = "user", content = "Q?")))
  b <- st$bodies[[1]]
  expect_null(b$system[[1]]$cache_control)
  expect_null(b$messages[[1]]$content[[1]]$cache_control)
  st2 <- local_messages_http("messages-answer.json", prompt_cache = "1h")
  # The fixture model has the five-minute write price, so a one-hour cache
  # warns about it (once per session, so the warning is not asserted here).
  suppressWarnings(hr_call(st2$client, "Q?", tools = list(msg_read_tool())),
                   classes = "hr_cache_write_price")
  b2 <- st2$bodies[[1]]
  # No system prompt: the tools end the stable prefix.
  expect_identical(b2$tools[[1]]$cache_control, list(type = "ephemeral", ttl = "1h"))
  expect_identical(b2$messages[[1]]$content[[1]]$cache_control,
                   list(type = "ephemeral", ttl = "1h"))
  expect_error(hr_client(api = "messages", prompt_cache = "2h"))
})

test_that("stop reasons, refusals and argument-free calls are read", {
  st <- local_messages_http(c("messages-truncated.json", "messages-refusal.json",
                              "messages-noargs.json"))
  cut <- hr_call(st$client, "Write a lot.")
  expect_identical(cut$finish_reason, "length")
  ref <- hr_call(st$client, "Something refused.")
  expect_false(ref$ok)
  expect_identical(ref$finish_reason, "refusal")
  na <- hr_call(st$client, "Run the tests.", tools = list(hr_tool("run_tests", "Run tests.")))
  expect_true(na$ok)
  expect_identical(na$tool_calls[[1]]$arguments, "{}")
})

test_that("headers carry x-api-key and the version; the OpenAI key is never sent", {
  withr::local_envvar(ANTHROPIC_API_KEY = "sk-ant-env", OPENAI_API_KEY = "sk-openai")
  withr::local_options(harnessr.api_key = NULL)
  h <- request_headers(hr_client(api = "messages"))
  expect_identical(unname(h[["x-api-key"]]), "sk-ant-env")
  expect_identical(unname(h[["anthropic-version"]]), "2026-10-21")
  expect_false("Authorization" %in% names(h))
  h2 <- request_headers(hr_client(api = "messages", api_key = "sk-ant-arg",
                                  headers = c("anthropic-workspace-id" = "wrk",
                                              "Anthropic-Version" = "2023-06-01")))
  expect_identical(unname(h2[["x-api-key"]]), "sk-ant-arg")
  expect_identical(unname(h2[["anthropic-workspace-id"]]), "wrk")
  expect_identical(unname(h2[["Anthropic-Version"]]), "2023-06-01")
  expect_false("anthropic-version" %in% names(h2))
  withr::local_envvar(ANTHROPIC_API_KEY = "")
  expect_null(request_headers(hr_client(api = "messages")))
  expect_output(print(hr_client(api = "messages", api_key = "k")), "x-api-key \\(hidden\\)")
})

test_that("a schema and an effort go in output_config, and the trace records them", {
  st <- local_messages_http("messages-answer.json")
  # An effort reaches only a model registered as reasoning.
  hr_register_model("tool-model", reasoning = TRUE)
  sch <- list(type = "object", properties = list(a = list(type = "string")))
  tr <- hr_trace(run_id = "oc")
  hr_call(st$client, "Q?", schema = sch, schema_name = "answer", effort = "low", trace = tr)
  b <- st$bodies[[1]]
  expect_identical(b$output_config$format$type, "json_schema")
  expect_identical(b$output_config$effort, "low")
  sent <- client_sent_params(st$client, list(
    messages = normalise_messages("Q?"), model = "tool-model", max_output = 100,
    temperature = NULL, schema = sch, schema_name = "answer",
    info = hr_model_info("tool-model"), extra = NULL, params = list(effort = "low"),
    tools = NULL))
  expect_identical(sent$effort, "low")
  expect_identical(sent$schema_name, "answer")
  expect_true(is.na(sent$temperature) || is.null(sent$temperature))
})

test_that("the JSON body keeps nulls and empty objects", {
  b <- list(a = list(x = NULL, y = stats::setNames(list(), character(0)), z = list()))
  expect_identical(messages_json(b), '{"a":{"x":null,"y":{},"z":[]}}')
  expect_identical(messages_tool_input("not json"), stats::setNames(list(), character(0)))
  expect_identical(messages_tool_input("[1,2]"), stats::setNames(list(), character(0)))
})

test_that("cache_marks = \"prefix\" leaves the conversation unmarked", {
  marks <- function(...) {
    st <- local_messages_http("messages-answer.json", env = parent.frame(), ...)
    hr_call(st$client, list(list(role = "system", content = "You read code."),
                            list(role = "user", content = "Hello.")))
    b <- st$bodies[[1]]
    c(system = !is.null(b$system[[1]]$cache_control),
      turn = !is.null(b$messages[[1]]$content[[1]]$cache_control))
  }
  expect_identical(marks(), c(system = TRUE, turn = TRUE))
  expect_identical(marks(cache_marks = "prefix"), c(system = TRUE, turn = FALSE))
  expect_null(hr_client(model = "gpt-4o", api = "chat")$cache_marks)
})

test_that("a whole number no double holds goes from a reply's tool call to the next request digit for digit", {
  reply <- paste0('{"id":"m","type":"message","role":"assistant","model":"tool-model","stop_reason":"tool_use",',
                  '"content":[{"type":"thinking","thinking":"t","signature":"s"},{"type":"tool_use","id":"u1",',
                  '"name":"read_file","input":{"path":"1849273645182930947","post_id":1849273645182930947,',
                  '"more":[9007199254740993,2,-12345678901234567891],"share":0.1,"round":1e20,',
                  '"note":"say \\"9007199254740993\\", 9007199254740993"}}],',
                  '"usage":{"input_tokens":5,"output_tokens":9}}')
  got <- harnessr:::parse_response(msg_fake_http(reply), "messages")
  want <- paste0('"path":"1849273645182930947","post_id":1849273645182930947,',
                 '"more":[9007199254740993,2,-12345678901234567891],"share":0.1,"round":1e+20,',
                 '"note":"say \\"9007199254740993\\", 9007199254740993"')
  expect_identical(got$tool_calls[[1]]$arguments, paste0("{", want, "}"))
  expect_match(got$thinking$json, want, fixed = TRUE)
  # With the thinking the whole content goes back; without it, the call is built again.
  for (thinking in list(got$thinking, NULL)) {
    st <- local_messages_http("messages-answer.json")
    hr_call(st$client, list(list(role = "user", content = "Go"),
                            list(role = "assistant", content = "", tool_calls = got$tool_calls, thinking = thinking),
                            list(role = "tool", tool_call_id = "u1", content = "x")), tools = list(msg_read_tool()))
    expect_match(harnessr:::messages_json(st$bodies[[1]]), want, fixed = TRUE)
  }
  # Text that spells the mark of such a number stays text.
  odd <- '{"a":"harnessr-integer-0:5","b":9007199254740993}'
  expect_identical(harnessr:::wire_json(harnessr:::parse_json_exact(odd)), odd)
  odd <- "{\"a\":\"caf\u00e9 \u4e2d\",\"b\":[9007199254740993,1.5],\"c\":\"\u00e9\"}"
  expect_identical(harnessr:::wire_json(harnessr:::parse_json_exact(odd)), odd)
})

test_that("64-bit integers in extra body fields are sent as their digits", {
  st <- local_messages_http(rep("messages-answer.json", 3))
  sent <- function(...) {
    hr_call(st$client, "q", ...)
    harnessr:::messages_json(st$bodies[[length(st$bodies)]])
  }
  got <- sent(ids = as_int64(c(50256, 50257)))
  expect_match(got, "\"ids\":[50256,50257]", fixed = TRUE)
  got <- sent(ids = I(as_int64(7)), n = as_int64(7))
  expect_match(got, "\"ids\":[7],\"n\":7", fixed = TRUE)
  # One no double holds is still a number, not text.
  got <- sent(id = as_int64("9007199254740993"), ids = as_int64(c("9007199254740993", NA, "5")),
              deep = list(at = as_int64("1734307200123456")))
  expect_match(got, paste0("\"id\":9007199254740993,\"ids\":[9007199254740993,null,5],",
                           "\"deep\":{\"at\":1734307200123456}"), fixed = TRUE)
  # Added to the client's own, whichever side holds them.
  body <- function(client, call) {
    cl <- hr_client("gpt-4o", api_key = "k", api = "chat", extra_body = client)
    harnessr:::wire_json(harnessr:::merge_body(harnessr:::merge_body(list(), cl$extra_body),
                                               harnessr:::body_values(call)))
  }
  small <- as_int64(c(50256, 50257))
  big <- as_int64(c("9007199254740993", "3"))
  expect_identical(body(list(s = c(1, 2)), list(s = small)), "{\"s\":[1,2,50256,50257]}")
  expect_identical(body(list(s = small), list(s = c(1, 2))), "{\"s\":[50256,50257,1,2]}")
  expect_identical(body(list(s = big), list(s = big)), "{\"s\":[9007199254740993,3,9007199254740993,3]}")
  expect_identical(body(list(s = big), list(s = as_int64("9007199254740993"))), "{\"s\":9007199254740993}")
})

test_that("a matrix of 64-bit integers in extra body fields is sent as numbers, row by row", {
  st <- local_messages_http("messages-answer.json")
  at <- as_int64(c("9007199254740993", "2", "3", NA))
  dim(at) <- c(2L, 2L)
  hr_call(st$client, "q", at = at)
  expect_match(harnessr:::messages_json(st$bodies[[1L]]), "\"at\":[[9007199254740993,3],[2,null]]", fixed = TRUE)
})
