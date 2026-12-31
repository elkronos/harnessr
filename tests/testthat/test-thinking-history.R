# test-thinking-history.R: the reasoning a Messages API reply carries goes
# back with the next request, unchanged and in order. Covers the wire format,
# token counts, keys, trace, replay and cache, what compaction drops, the
# agent loop, and requests without thinking staying as they were. Offline.

think_reply <- function(n = 1L, tool = TRUE, text = "", output = 505L) {
  jsonlite::toJSON(list(
    id = paste0("msg_", n), type = "message", role = "assistant", model = "think-model",
    content = c(
      list(list(type = "thinking", thinking = "", signature = paste0("sig/", n, "+=="))),
      list(list(type = "redacted_thinking", data = paste0("enc", n))),
      if (nzchar(text)) list(list(type = "text", text = text)),
      if (tool) list(list(type = "tool_use", id = paste0("toolu_", n), name = "read_file",
                          input = list(path = "R/a.R", id = 1734307200123456)))),
    stop_reason = if (tool) "tool_use" else "end_turn",
    usage = list(input_tokens = 64L, output_tokens = output,
                 output_tokens_details = list(thinking_tokens = 163L))),
    auto_unbox = TRUE, digits = I(17))
}

think_tool <- function() {
  hr_tool("read_file", "Read a file.",
          list(type = "object", properties = list(path = list(type = "string"))))
}

think_http <- function(json, status = 200L) structure(
  list(content = charToRaw(as.character(json)), status_code = status,
       headers = list(`content-type` = "application/json; charset=utf-8"),
       all_headers = list(), url = "mock://"), class = "response")

local_think <- function(replies, env = parent.frame()) {
  local_registries(env)
  hr_register_model("think-model", context_window = 200000, max_output = 4096,
                    input_usd = 2, output_usd = 10)
  st <- new.env()
  st$bodies <- list()
  testthat::local_mocked_bindings(
    http_call = function(client, url, body) {
      i <- length(st$bodies) + 1L
      st$bodies[[i]] <- jsonlite::fromJSON(messages_json(body), simplifyVector = FALSE)
      parse_response(think_http(replies[[i]]), client$api)
    }, .package = "harnessr", .env = env)
  st$client <- hr_client(api_key = "sk-ant-not-real", model = "think-model", api = "messages")
  st
}

think_convo <- function(first, result = "x <- 1") {
  msg <- list(role = "assistant", content = first$text, tool_calls = first$tool_calls)
  msg$thinking <- first$thinking
  list(list(role = "system", content = "You read code."),
       list(role = "user", content = "What does R/a.R do?"), msg,
       list(role = "tool", tool_call_id = "toolu_1", content = result))
}

test_that("thinking goes back whole and in order, before the call it led to", {
  st <- local_think(list(think_reply(1, text = " I will read it. "),
                         think_reply(2, tool = FALSE, text = "It sets x.")))
  first <- hr_call(st$client, "What does R/a.R do?", tools = list(think_tool()))
  expect_true(first$ok)
  expect_identical(first$usage$reasoning, 163L)
  second <- hr_call(st$client, think_convo(first), tools = list(think_tool()))
  expect_identical(second$text, "It sets x.")
  got <- st$bodies[[2]]$messages[[2]]$content
  sent <- jsonlite::fromJSON(think_reply(1, text = " I will read it. "),
                             simplifyVector = FALSE)$content
  expect_identical(got, sent)
  # The mark is on the tool result, never on a thinking block.
  expect_null(got[[1]]$cache_control)
  expect_false(is.null(st$bodies[[2]]$messages[[3]]$content[[1]]$cache_control))
})

test_that("thinking counts as input at its full length", {
  st <- local_think(list(think_reply(1)))
  first <- hr_call(st$client, "Q", tools = list(think_tool()))
  call_tokens <- hr_count_tokens(harnessr:::reply_counted_text("", first$tool_calls))
  expect_equal(first$thinking$tokens, 505 - call_tokens)
  with <- think_convo(first)
  without <- lapply(with, function(m) m[names(m) != "thinking"])
  expect_equal(harnessr:::context_tokens(with, NULL) - harnessr:::context_tokens(without, NULL),
               first$thinking$tokens)
})

test_that("a message without thinking keeps its request and its key", {
  st <- local_think(list(think_reply(1)))
  first <- hr_call(st$client, "Q", tools = list(think_tool()))
  with <- harnessr:::normalise_messages(think_convo(first))
  without <- lapply(with, function(m) m[names(m) != "thinking"])
  key <- harnessr:::message_key_parts
  expect_false(identical(key(with), key(without)))
  expect_identical(key(with)[!startsWith(key(with), "thinking:")], key(without))
  sent <- harnessr:::messages_convert(without)$messages[[2]]$content
  expect_identical(vapply(sent, `[[`, "", "type"), "tool_use")
})

test_that("thinking is left out when the message it came with was edited", {
  st <- local_think(list(think_reply(1, text = "I will read it.")))
  first <- hr_call(st$client, "Q", tools = list(think_tool()))
  convo <- think_convo(first)
  convo[[3]]$content <- "Something else."
  sent <- harnessr:::messages_convert(convo)$messages[[2]]$content
  expect_identical(vapply(sent, `[[`, "", "type"), c("text", "tool_use"))
  expect_error(harnessr:::normalise_messages(list(list(role = "user", content = "a",
                                                       thinking = first$thinking))),
               class = "gr_bad_setting")
  expect_error(harnessr:::normalise_messages(list(list(role = "assistant", content = "a",
                                                       thinking = "words"))),
               class = "gr_bad_setting")
})

test_that("a trace and a cache give the thinking back, so a replay has no misses", {
  st <- local_think(list(think_reply(1), think_reply(2, tool = FALSE, text = "Done.")))
  tr <- hr_trace(run_id = "think")
  cl <- hr_cache_client(st$client, hr_cache(withr::local_tempdir()))
  first <- hr_call(cl, "Q", tools = list(think_tool()), trace = tr)
  hr_call(st$client, think_convo(first), tools = list(think_tool()), trace = tr)
  hit <- hr_call(cl, "Q", tools = list(think_tool()))
  expect_true(hit$cached)
  expect_identical(hit$thinking, first$thinking)
  path <- withr::local_tempfile(fileext = ".json")
  writeLines(as_json(tr), path)
  rp <- hr_replay_client(path)
  again <- hr_call(rp, "Q", tools = list(think_tool()), model = "think-model")
  expect_identical(again$thinking, first$thinking)
  last <- hr_call(rp, think_convo(again), tools = list(think_tool()), model = "think-model")
  expect_true(last$ok)
  expect_identical(last$text, "Done.")
})

test_that("compaction drops the thinking after a changed message and says so", {
  th <- function(n) {
    list(json = sprintf("[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"s%d\"}]", n),
         tokens = 50L)
  }
  call <- function(n) list(role = "assistant", content = "", thinking = th(n),
                           tool_calls = list(list(id = paste0("c", n), name = "read_file",
                                                  arguments = "{}")))
  res <- function(n) list(role = "tool", tool_call_id = paste0("c", n),
                          content = strrep(sprintf("line %d\n", n), 200))
  msgs <- list(list(role = "user", content = "Fix it."), call(1), res(1), call(2), res(2),
               call(3), res(3))
  tr <- hr_trace()
  out <- hr_context_apply("clear_tool_outputs", msgs, budget = 2000, recent = 2, trace = tr)
  expect_true(out$changed)
  has <- vapply(out$messages, function(m) !is.null(m$thinking), NA)
  # The first call's thinking came before the first changed result.
  expect_identical(which(has), 2L)
  ch <- vapply(out$events, function(e) e$choice, "")
  expect_true("thinking_dropped" %in% ch)
  expect_match(paste(unlist(hr_trace_events(tr)), collapse = " "), "thinking_dropped")
  same <- hr_context_apply("clear_tool_outputs", msgs, budget = 1e6)
  expect_false(same$changed)
  expect_true(all(vapply(same$messages[c(2, 4, 6)], function(m) !is.null(m$thinking), NA)))
})

test_that("a credential inside thinking stops the request", {
  withr::local_envvar(MY_API_KEY = "abcd1234efgh5678secret")
  th <- list(json = "[{\"type\":\"thinking\",\"thinking\":\"abcd1234efgh5678secret\",\"signature\":\"s\"}]",
             tokens = 1L)
  msgs <- list(list(role = "assistant", content = "", thinking = th))
  expect_error(harnessr:::outbound_secret_check(msgs), "MY_API_KEY",
               class = "hr_secret_outbound")
})

think_loop <- function(handler, ...) {
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 1\n")))
  withr::defer(sb$dispose(), envir = parent.frame())
  tr <- hr_trace(governor = hr_governor(max_steps = 10))
  saved <- list()
  ctx <- harnessr:::ag_loop_ctx(hr_mock_client(handler), sb, tr, model = "mock-model",
                                context_tokens = 100000L, nudge_empty = FALSE,
                                checkpoint = function(state) saved[[length(saved) + 1L]] <<-
                                  state$messages, ...)
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f.")))
  out <- harnessr:::ag_loop_react_min(st, ctx)
  list(state = out, saved = saved, events = hr_trace_events(tr))
}

think_step <- function() {
  harnessr:::gr_result(TRUE, "", finish_reason = "tool_calls", usage = list(input = 10L, output = 10L),
            tool_calls = list(list(id = "c1", name = "view", arguments = "{\"path\":\"R/a.R\"}")),
            thinking = list(json = "[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"s\"}]",
                            tokens = 7L))
}

test_that("the coding loop keeps the thinking, and drops it only when asked", {
  skip_if(!nzchar(Sys.which("git")), "git is not installed")
  seen <- list()
  handler <- function(messages, params) {
    seen[[length(seen) + 1L]] <<- messages
    if (length(seen) == 1L) think_step() else "Done."
  }
  r <- think_loop(handler)
  expect_identical(seen[[2]][[2]]$thinking$tokens, 7L)
  expect_identical(r$saved[[1]][[2]]$thinking$tokens, 7L)
  seen <- list()
  think_loop(handler, thinking_history = "drop")
  expect_null(seen[[2]][[2]]$thinking)
  cfg <- hr_config("automated")
  expect_identical(cfg$values$model.thinking_history, "keep")
  expect_false(identical(hr_config_hash(cfg),
                         hr_config_hash(hr_config("automated", model.thinking_history = "drop"))))
})

test_that("thinking the provider refuses is dropped once and the run goes on", {
  skip_if(!nzchar(Sys.which("git")), "git is not installed")
  n <- 0L
  bound <- "HTTP 400: Invalid `signature`. The block is bound to a different conversation."
  handler <- function(messages, params) {
    n <<- n + 1L
    if (n == 1L) return(think_step())
    if (any(vapply(messages, function(m) !is.null(m$thinking), NA))) {
      return(harnessr:::gr_result(FALSE, "", error = bound, status = 400L))
    }
    "Done."
  }
  r <- think_loop(handler)
  expect_identical(r$state$status, "submitted")
  expect_identical(n, 3L)
  expect_true(any(grepl("thinking_rejected", r$events$detail, fixed = TRUE)))
  always <- function(messages, params) harnessr:::gr_result(FALSE, "", error = bound, status = 400L)
  expect_identical(think_loop(always)$state$status, "error")
})

test_that("a call whose name or arguments were changed goes back as changed, without the thinking", {
  first <- parse_response(think_http(think_reply(1)), "messages")
  sent <- function(edit) {
    msgs <- think_convo(first)
    msgs[[3]]$tool_calls[[1]] <- edit(msgs[[3]]$tool_calls[[1]])
    harnessr:::messages_convert(msgs)$messages[[2]]$content
  }
  kinds <- function(blocks) vapply(blocks, function(b) b$type, character(1))
  whole <- c("thinking", "redacted_thinking", "tool_use")
  got <- sent(function(cl) utils::modifyList(cl, list(arguments = '{"path": "REDACTED", "id": 1734307200123456}')))
  expect_identical(kinds(got), "tool_use")
  expect_identical(got[[1]]$input$path, "REDACTED")
  # The last digit of a long number counts.
  got <- sent(function(cl) utils::modifyList(cl, list(arguments = '{"path": "R/a.R", "id": 1734307200123457}')))
  expect_identical(kinds(got), "tool_use")
  got <- sent(function(cl) utils::modifyList(cl, list(name = "view_file")))
  expect_identical(kinds(got), "tool_use")
  expect_identical(got[[1]]$name, "view_file")
  # The same call written another way is the same call.
  expect_identical(kinds(sent(identity)), whole)
  got <- sent(function(cl) utils::modifyList(cl, list(arguments = '{ "id": 1734307200123456.0, "path":"R\\/a.R" }')))
  expect_identical(kinds(got), whole)
})
