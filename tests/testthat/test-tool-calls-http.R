# Tool calls over HTTP, both API shapes, against recorded replies. Nothing is
# sent: http_call() is replaced by a function that keeps the body and answers
# from tests/testthat/fixtures/tool-calls/.

tool_fixture <- function(name) {
  paste(readLines(test_path("fixtures", "tool-calls", name), warn = FALSE), collapse = "\n")
}

fake_http <- function(json) structure(
  list(content = charToRaw(json), status_code = 200L,
       headers = list(`content-type` = "application/json; charset=utf-8"),
       all_headers = list(), url = "mock://"), class = "response")

read_file_tool <- function() {
  hr_tool("read_file", "Read a file of the repository.",
          list(type = "object", properties = list(path = list(type = "string")),
               required = list("path")))
}

# Plays `replies` in order and keeps each body it was sent.
local_tool_http <- function(api, replies, env = parent.frame()) {
  local_registries(env)
  hr_register_model("tool-model", context_window = 128000, max_output = 4096,
                    input_usd = 1, output_usd = 2)
  state <- new.env()
  state$bodies <- list()
  state$i <- 0L
  testthat::local_mocked_bindings(
    http_call = function(client, url, body) {
      state$i <- state$i + 1L
      state$bodies[[state$i]] <- body
      parse_response(fake_http(tool_fixture(replies[[state$i]])), client$api)
    }, .package = "harnessr", .env = env)
  state$client <- hr_client(api_key = "sk-not-real", model = "tool-model", api = api,
                            base_url = "https://x.invalid")
  state
}

conversation_after_call <- function(first) {
  list(list(role = "user", content = "What does R/a.R do?"),
       list(role = "assistant", content = first$text, tool_calls = first$tool_calls),
       list(role = "tool", tool_call_id = first$tool_calls[[1]]$id, content = "x <- 1"))
}

test_that("a Chat Completions tool exchange maps both ways", {
  st <- local_tool_http("chat", c("chat-call.json", "chat-answer.json"))
  first <- hr_call(st$client, "What does R/a.R do?", tools = list(read_file_tool()))
  expect_true(first$ok)
  expect_identical(first$finish_reason, "tool_calls")
  expect_identical(first$text, "")
  expect_identical(first$tool_calls[[1]]$id, "call_abc")
  expect_identical(first$tool_calls[[1]]$name, "read_file")
  expect_identical(jsonlite::fromJSON(first$tool_calls[[1]]$arguments)$path, "R/a.R")
  b1 <- st$bodies[[1]]
  expect_identical(b1$tools[[1]]$type, "function")
  expect_identical(b1$tools[[1]][["function"]]$name, "read_file")
  expect_identical(b1$tools[[1]][["function"]]$parameters$required[[1]], "path")

  second <- hr_call(st$client, conversation_after_call(first), tools = list(read_file_tool()))
  expect_true(second$ok)
  expect_identical(second$text, "a.R sets x to 1.")
  expect_null(second$tool_calls)
  m <- st$bodies[[2]]$messages
  expect_identical(m[[2]]$tool_calls[[1]]$id, "call_abc")
  expect_identical(m[[2]]$tool_calls[[1]][["function"]]$arguments, "{\"path\":\"R/a.R\"}")
  expect_identical(m[[3]]$role, "tool")
  expect_identical(m[[3]]$tool_call_id, "call_abc")
  expect_identical(m[[3]]$content, "x <- 1")
})

test_that("a Responses API tool exchange maps both ways", {
  st <- local_tool_http("responses", c("responses-call.json", "responses-answer.json"))
  first <- hr_call(st$client, "What does R/a.R do?", tools = list(read_file_tool()))
  expect_true(first$ok)
  expect_identical(first$finish_reason, "tool_calls")
  expect_identical(first$tool_calls[[1]]$id, "call_xyz")
  b1 <- st$bodies[[1]]
  expect_identical(b1$tools[[1]]$name, "read_file")
  expect_identical(b1$tools[[1]]$type, "function")

  second <- hr_call(st$client, conversation_after_call(first), tools = list(read_file_tool()))
  expect_identical(second$text, "a.R sets x to 1.")
  input <- st$bodies[[2]]$input
  types <- vapply(input, function(i) as_chr1(i$type, "message"), character(1))
  expect_identical(types, c("message", "function_call", "function_call_output"))
  expect_identical(input[[2]]$call_id, "call_xyz")
  expect_identical(input[[3]]$call_id, "call_xyz")
  expect_identical(input[[3]]$output, "x <- 1")
})

test_that("a request without tools sends the body it always did", {
  st <- local_tool_http("chat", "chat-answer.json")
  hr_call(st$client, list(list(role = "system", content = "Be brief."),
                          list(role = "user", content = "Hi")))
  b <- st$bodies[[1]]
  expect_null(b$tools)
  expect_identical(b$messages, list(list(role = "system", content = "Be brief."),
                                    list(role = "user", content = "Hi")))
  st2 <- local_tool_http("responses", "responses-answer.json")
  hr_call(st2$client, "Hi")
  expect_identical(st2$bodies[[1]]$input, list(list(role = "user", content = "Hi")))
})

test_that("a tool call that cannot be read is a failed reply", {
  local_registries()
  hr_register_model("tool-model", context_window = 128000, max_output = 4096,
                    input_usd = 1, output_usd = 2)
  bad <- '{"choices":[{"finish_reason":"tool_calls","message":{"content":null,
    "tool_calls":[{"type":"function","function":{"name":"read_file","arguments":"{}"}}]}}]}'
  r <- parse_response(fake_http(bad), "chat")
  expect_false(r$ok)
  expect_match(r$error, "tool call that cannot be read")
})

test_that("the trace records the tools offered and the calls asked for", {
  st <- local_tool_http("chat", "chat-call.json")
  tr <- hr_trace()
  hr_call(st$client, "What does R/a.R do?", tools = list(read_file_tool()), trace = tr)
  step <- tr$steps[[1]]
  expect_identical(step$tools, "read_file")
  expect_identical(step$tool_calls[[1]]$id, "call_abc")
  expect_null(step$params$tools)
})
