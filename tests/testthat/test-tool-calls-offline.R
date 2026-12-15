# Tool calls through the offline clients: a handler or a script asks for
# them, a cache keeps them, and a replay hands them back as recorded.

offline_tools <- function() {
  list(hr_tool("read_file", "Read a file.",
               list(type = "object", properties = list(path = list(type = "string")))),
       hr_tool("run_tests", "Run the tests."))
}

# A small driver: call, run each requested tool with a fake executor, send the
# results back, until the model answers with text.
drive <- function(client, trace, max_turns = 5L) {
  msgs <- list(list(role = "user", content = "Fix the failing test in R/a.R."))
  results <- list()
  for (i in seq_len(max_turns)) {
    res <- hr_call(client, msgs, tools = offline_tools(), trace = trace,
                   label = paste0("turn", i))
    results[[i]] <- res
    if (is.null(res$tool_calls)) break
    msgs <- c(msgs, list(list(role = "assistant", content = res$text,
                              tool_calls = res$tool_calls)))
    for (cl in res$tool_calls) {
      out <- if (cl$name == "read_file") "x <- 1" else "1 test failed"
      msgs <- c(msgs, list(list(role = "tool", tool_call_id = cl$id, content = out)))
    }
  }
  results
}

three_turn_script <- function() {
  hr_script_client(list(
    list(reply = "", tool_calls = list(list(id = "c1", name = "read_file",
                                            arguments = list(path = "R/a.R")))),
    list(reply = "Now the tests.", tool_calls = list(list(id = "c2", name = "run_tests",
                                                          arguments = "{}")),
         expect = "x <- 1"),
    list(reply = "The test fails because x is 1.", expect = "1 test failed")
  ))
}

test_that("a script plays a three-turn tool exchange", {
  tr <- hr_trace()
  res <- drive(three_turn_script(), tr)
  expect_length(res, 3L)
  expect_identical(res[[1]]$tool_calls[[1]]$arguments, "{\"path\":\"R/a.R\"}")
  expect_identical(res[[1]]$finish_reason, "tool_calls")
  expect_identical(res[[2]]$text, "Now the tests.")
  expect_identical(res[[3]]$text, "The test fails because x is 1.")
  expect_null(res[[3]]$tool_calls)
  expect_identical(tr$steps[[3]]$prompt[[3]]$tool_call_id, "c1")
  expect_identical(tr$steps[[1]]$tools, c("read_file", "run_tests"))
})

test_that("a recorded tool exchange replays identically, from memory and from a file", {
  tr <- hr_trace()
  live <- drive(three_turn_script(), tr)
  for (source in list(tr, {
    path <- withr::local_tempfile(fileext = ".json")
    hr_trace_save(tr, path)
    path
  })) {
    rp <- hr_replay_client(source)
    tr2 <- hr_trace()
    again <- drive(rp, tr2)
    expect_length(again, length(live))
    for (i in seq_along(live)) {
      expect_identical(again[[i]]$text, live[[i]]$text)
      expect_identical(again[[i]]$tool_calls, live[[i]]$tool_calls)
      expect_identical(again[[i]]$finish_reason, live[[i]]$finish_reason)
      expect_true(again[[i]]$cached)
    }
    expect_identical(vapply(tr2$steps, function(s) s$replay_key, ""),
                     vapply(tr$steps, function(s) s$replay_key, ""))
  }
})

test_that("a replay asked a different tool result misses", {
  tr <- hr_trace()
  drive(three_turn_script(), tr)
  rp <- hr_replay_client(tr)
  msgs <- list(list(role = "user", content = "Fix the failing test in R/a.R."),
               list(role = "assistant", content = "",
                    tool_calls = list(list(id = "c1", name = "read_file",
                                           arguments = list(path = "R/a.R")))),
               list(role = "tool", tool_call_id = "c1", content = "x <- 2"))
  expect_error(hr_call(rp, msgs, tools = offline_tools(), label = "turn2"),
               class = "gr_replay_miss")
})

test_that("a mock handler may ask for tools, and the calls are counted as output", {
  cl <- hr_mock_client(function(messages, params) {
    expect_identical(vapply(params$tools, function(t) t$name, ""), c("read_file", "run_tests"))
    gr_result(TRUE, "", tool_calls = list(list(id = "c1", name = "read_file",
                                               arguments = list(path = "R/a.R"))))
  })
  res <- hr_call(cl, "Read R/a.R.", tools = offline_tools())
  expect_true(res$ok)
  expect_identical(res$tool_calls[[1]]$id, "c1")
  expect_gt(res$usage$output, 0L)
})

test_that("a cached tool-call reply comes back with its calls", {
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    gr_result(TRUE, "", tool_calls = list(list(id = "c1", name = "run_tests", arguments = "{}")))
  })
  cl <- hr_cache_client(cl, hr_cache(withr::local_tempdir()))
  a <- hr_call(cl, "Run them.", tools = offline_tools())
  b <- hr_call(cl, "Run them.", tools = offline_tools())
  expect_identical(n, 1L)
  expect_true(b$cached)
  expect_identical(b$tool_calls, a$tool_calls)
  # The same text without tools is another request.
  hr_call(cl, "Run them.")
  expect_identical(n, 2L)
})

test_that("a script turn's tool calls are checked", {
  expect_error(hr_script_client(list(list(reply = "", tool_calls = list(list(name = "x"))))),
               "Turn 1", class = "gr_bad_setting")
})
