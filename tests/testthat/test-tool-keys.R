read_tool <- function() {
  hr_tool("read_file", "Read a file of the repository.",
          list(type = "object", properties = list(path = list(type = "string")),
               required = list("path")))
}

test_that("hr_tool() checks what it is given", {
  t <- read_tool()
  expect_s3_class(t, "hr_tool")
  expect_identical(t$name, "read_file")
  expect_output(print(t), "read_file\\(path\\)")
  expect_error(hr_tool("read file", "x"), class = "gr_bad_setting")
  expect_error(hr_tool(strrep("a", 65), "x"), class = "gr_bad_setting")
  expect_error(hr_tool("ok", ""), class = "gr_bad_setting")
  expect_error(hr_tool("ok", "x", parameters = "object"), class = "gr_bad_setting")
  expect_identical(hr_tool("ok", "x")$parameters$type, "object")
  expect_null(check_tools(NULL))
  expect_length(check_tools(t), 1L)
  expect_error(check_tools(list(t, t)), "unique", class = "gr_bad_setting")
  expect_error(check_tools(list("read_file")), class = "gr_bad_setting")
})

test_that("text-only messages key exactly as before", {
  msgs <- normalise_messages(list(list(role = "system", content = "Be brief."),
                                  list(role = "user", content = "Hello")))
  old <- unlist(lapply(msgs, function(m) c(as_chr1(m$role), as_chr1(m$content))),
                use.names = FALSE)
  expect_identical(message_key_parts(msgs), old)
  expect_false(any(c("tool_calls", "tool_call_id") %in% unlist(lapply(msgs, names))))
  expect_null(tools_key_part(NULL))
  expect_false(request_has_tools(msgs))
})

test_that("tool messages are checked and kept", {
  msgs <- normalise_messages(list(
    list(role = "user", content = "What is in a.R?"),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "c1", name = "read_file",
                                arguments = list(path = "a.R")))),
    list(role = "tool", tool_call_id = "c1", content = "x <- 1")))
  expect_identical(msgs[[2]]$tool_calls[[1]]$arguments, "{\"path\":\"a.R\"}")
  expect_identical(msgs[[3]]$tool_call_id, "c1")
  expect_true(request_has_tools(msgs))
  expect_error(normalise_messages(list(list(role = "tool", content = "x"))),
               "tool_call_id", class = "gr_bad_setting")
  expect_error(normalise_messages(list(list(
    role = "user", content = "x", tool_calls = list(list(id = "c", name = "n"))))),
    "Only an assistant", class = "gr_bad_setting")
  expect_error(normalise_messages(list(list(
    role = "assistant", content = "", tool_calls = list(list(id = "", name = "n"))))),
    class = "gr_bad_setting")
  # Arguments that are not valid JSON are kept as written, for the caller to see.
  bad <- normalise_messages(list(list(role = "assistant", content = "",
    tool_calls = list(list(id = "c", name = "n", arguments = "{path: a.R")))))
  expect_identical(bad[[1]]$tool_calls[[1]]$arguments, "{path: a.R")
})

test_that("two different tool calls with empty content give different keys", {
  call_msg <- function(path) normalise_messages(list(
    list(role = "user", content = "Read it."),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "c1", name = "read_file",
                                arguments = list(path = path))))))
  a <- call_msg("a.R")
  b <- call_msg("b.R")
  expect_false(identical(replay_key(a, "m"), replay_key(b, "m")))
  cl <- hr_mock_client(function(m, p) "ok")
  ck <- function(msgs, tools = NULL) {
    cache_key(cl, msgs, "m", 100L, NULL, NULL, "result", list(), tools = tools)
  }
  expect_false(identical(ck(a), ck(b)))
  # A tool result changes the key too, by its id and its content.
  r1 <- c(a, normalise_messages(list(list(role = "tool", tool_call_id = "c1", content = "1"))))
  r2 <- c(a, normalise_messages(list(list(role = "tool", tool_call_id = "c2", content = "1"))))
  expect_false(identical(replay_key(r1, "m"), replay_key(r2, "m")))
})

test_that("the tools offered are part of the key, and no tools keys as before", {
  msgs <- normalise_messages("Hello")
  cl <- hr_mock_client(function(m, p) "ok")
  ck <- function(tools) cache_key(cl, msgs, "m", 100L, NULL, NULL, "result", list(),
                                  tools = tools)
  expect_identical(ck(NULL),
                   cache_key(cl, msgs, "m", 100L, NULL, NULL, "result", list()))
  expect_false(identical(ck(check_tools(read_tool())), ck(NULL)))
  other <- hr_tool("read_file", "Read any file.")
  expect_false(identical(ck(check_tools(read_tool())), ck(check_tools(other))))
  expect_identical(replay_key(msgs, "m", tools = NULL), replay_key(msgs, "m"))
  expect_false(identical(replay_key(msgs, "m", tools = check_tools(read_tool())),
                         replay_key(msgs, "m")))
})

test_that("a result carries tool calls only when the model asked for some", {
  plain <- gr_result(TRUE, "hi")
  expect_false("tool_calls" %in% names(plain))
  asked <- gr_result(TRUE, "", tool_calls = list(list(id = "c1", name = "read_file",
                                                       arguments = list(path = "a.R"))))
  expect_identical(asked$tool_calls[[1]]$name, "read_file")
  expect_identical(asked$tool_calls[[1]]$arguments, "{\"path\":\"a.R\"}")
})

test_that("a client that cannot send tools refuses them before sending", {
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "ok" })
  cl$.sends_tools <- FALSE
  expect_error(hr_call(cl, "Hello", tools = list(read_tool())),
               class = "hr_tools_unsupported")
  expect_error(hr_call(cl, list(list(role = "user", content = "x"),
                                list(role = "tool", tool_call_id = "c", content = "1"))),
               class = "hr_tools_unsupported")
  expect_identical(sent, 0L)
  expect_true(hr_call(cl, "Hello")$ok)
})
