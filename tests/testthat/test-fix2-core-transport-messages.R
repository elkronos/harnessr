# Tool call arguments keep every digit of a number, and an empty argument
# list is an empty JSON object.

test_that("a Messages tool call keeps 16-digit numbers in its arguments", {
  p <- jsonlite::parse_json(paste0(
    '{"content":[{"type":"tool_use","id":"t1","name":"get","input":',
    '{"ts":1734307200123456,"id":9007199254740991,"ratio":0.1234567890123456789,',
    '"small":0.1,"n":3,"flag":true,"none":null,"s":"1734307200123456789"}}]}'))
  args <- harnessr:::messages_reply_calls(p)[[1]]$arguments
  back <- jsonlite::parse_json(args)
  expect_identical(back$ts, 1734307200123456)
  expect_identical(back$id, 9007199254740991)
  expect_identical(back$ratio, p$content[[1]]$input$ratio)
  expect_match(args, '"ts":1734307200123456,', fixed = TRUE)
  expect_match(args, '"small":0.1,', fixed = TRUE)
  expect_match(args, '"n":3,', fixed = TRUE)
  expect_match(args, '"none":null', fixed = TRUE)
  expect_match(args, '"s":"1734307200123456789"', fixed = TRUE)
})

test_that("arguments without long numbers are written as before", {
  p <- jsonlite::parse_json(
    '{"content":[{"type":"tool_use","id":"t1","name":"get","input":{"q":"a","k":5,"x":1.5,"l":[1,2]}}]}')
  expect_identical(harnessr:::messages_reply_calls(p)[[1]]$arguments,
                   '{"q":"a","k":5,"x":1.5,"l":[1,2]}')
  p0 <- jsonlite::parse_json('{"content":[{"type":"tool_use","id":"t1","name":"get","input":{}}]}')
  expect_identical(harnessr:::messages_reply_calls(p0)[[1]]$arguments, "{}")
})

test_that("a tool call given as a list keeps long numbers and an empty list is an object", {
  rec <- harnessr:::tool_call_records(list(list(id = "1", name = "f",
                                                arguments = list(user_id = 9007199254740991))))
  expect_identical(rec[[1]]$arguments, '{"user_id":9007199254740991}')
  rec <- harnessr:::tool_call_records(list(list(id = "1", name = "f", arguments = list())))
  expect_identical(rec[[1]]$arguments, "{}")
  # Text is still kept as the model wrote it.
  rec <- harnessr:::tool_call_records(list(list(id = "1", name = "f", arguments = "[]")))
  expect_identical(rec[[1]]$arguments, "[]")
  sc <- hr_script_client(list(list(tool_calls = list(list(id = "c1", name = "noargs",
                                                          arguments = list())))))
  r <- hr_call(sc, "x", tools = list(hr_tool("noargs", "d")))
  expect_identical(r$tool_calls[[1]]$arguments, "{}")
})

test_that("a reply with arguments as an object keeps long numbers on the other APIs", {
  p <- jsonlite::parse_json(paste0(
    '{"choices":[{"message":{"tool_calls":[{"id":"a","function":{"name":"f",',
    '"arguments":{"ts":1734307200123456}}}]}}],',
    '"output":[{"type":"function_call","call_id":"b","name":"g","arguments":{}}]}'))
  calls <- harnessr:::reply_tool_calls(p)
  expect_identical(calls[[1]]$arguments, "{}")
  expect_identical(calls[[2]]$arguments, '{"ts":1734307200123456}')
})

test_that("a Messages request sends a stored call's long numbers back unchanged", {
  msgs <- list(
    list(role = "user", content = "go"),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "t1", name = "get",
                                arguments = '{"ts":1734307200123456,"ratio":0.1234567890123456789,"none":null}'))),
    list(role = "tool", tool_call_id = "t1", content = "ok"))
  body <- list(model = "m", max_tokens = 100L, messages = harnessr:::messages_convert(msgs)$messages)
  js <- harnessr:::messages_json(body)
  expect_match(js, '"input":{"ts":1734307200123456,"ratio":0.12345678901234568,"none":null}',
               fixed = TRUE)
  expect_match(js, '"max_tokens":100', fixed = TRUE)
  back <- jsonlite::parse_json(js)
  expect_identical(back$messages[[2]]$content[[1]]$input$ratio,
                   jsonlite::parse_json("0.1234567890123456789"))
  expect_identical(harnessr:::messages_json(list(a = list(x = NULL, y = structure(list(), names = character(0)), z = list()))),
                   '{"a":{"x":null,"y":{},"z":[]}}')
})
