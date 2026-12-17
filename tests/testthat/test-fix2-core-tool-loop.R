# test-fix2-core-tool-loop.R: the session's limits hold inside a tool loop,
# a tool result that is not UTF-8 does not stop the loop, and a read that
# looked at nothing is partial. Offline: every reply is scripted.

fix2_noop <- function() {
  hr_tool_fn(hr_tool("noop", "Does nothing.",
                     list(type = "object", properties = setNames(list(), character(0)))),
             function(args) "ok")
}
fix2_calls <- function(n = 20L, name = "noop", args = function(i) "{}") {
  hr_script_client(lapply(seq_len(n), function(i) {
    list(reply = "", tool_calls = list(list(id = paste0("c", i), name = name,
                                            arguments = args(i))))
  }))
}
fix2_ask <- list(list(role = "user", content = "x"))
fix2_doc <- function() {
  txt <- paste(
    "# Results",
    "Revenue rose to 45.2 million dollars in 2024, after a year of steady growth.",
    "# Staff",
    "The company hired 120 engineers in Leipzig, where it opened a second office.",
    sep = "\n\n")
  path <- tempfile(fileext = ".md")
  writeLines(txt, path)
  gr_segment(gr_ingest(path), list(method = "paragraph", max_tokens = 32))
}
fix2_tc <- function(id, name, args) {
  list(reply = "", tool_calls = list(list(id = id, name = name, arguments = args)))
}

test_that("the session's call limit holds in a loop on a trace without a governor", {
  old <- hr_options(max_calls = 2)
  on.exit(hr_options(old), add = TRUE)
  tr <- hr_trace()
  out <- suppressWarnings(hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "mock-model",
                                       max_steps = 8L, trace = tr))
  # Before: 8 requests, stop "steps", no refusal.
  expect_identical(tr$calls, 2L)
  expect_identical(out$steps, 2L)
  expect_identical(out$stop, "calls")
  expect_length(tr$refusals, 1L)
  # The trace is left without a governor, as it came.
  expect_null(tr[["governor"]])
})

test_that("the session's dollar and token limits hold in a loop", {
  hr_register_model("fix2-priced", context_window = 100000, max_output = 1000,
                    input_usd = 1000, output_usd = 1000)
  free <- hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "fix2-priced",
                       max_steps = 3L, max_usd = 100, max_output = 50L)
  expect_identical(free$stop, "steps")
  per_call <- free$trace$spent_usd / 3
  expect_gt(per_call, 0)
  old <- hr_options(max_cost_usd = per_call * 2.5)
  on.exit(hr_options(old), add = TRUE)
  tr <- hr_trace()
  out <- suppressWarnings(hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "fix2-priced",
                                       max_steps = 8L, max_usd = 100, max_output = 50L, trace = tr))
  expect_identical(out$stop, "cost")
  expect_lte(tr$spent_usd, per_call * 2.5)
  expect_lt(out$steps, 8L)
  hr_options(old)

  old2 <- hr_options(max_tokens_total = 40)
  on.exit(hr_options(old2), add = TRUE)
  tr <- hr_trace()
  out <- suppressWarnings(hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "mock-model",
                                       max_steps = 8L, trace = tr))
  expect_identical(out$stop, "tokens")
  expect_lt(out$steps, 8L)
})

test_that("the loop's own caps still hold under looser session limits, and a governor without limits is reachable", {
  old <- hr_options(max_calls = 2)
  on.exit(hr_options(old), add = TRUE)
  # The earlier behaviour, asked for: a governor that sets the limits to Inf.
  tr <- hr_trace(governor = hr_governor(max_calls = Inf, max_cost_usd = Inf,
                                        max_tokens_total = Inf))
  out <- hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "mock-model",
                      max_steps = 5L, trace = tr)
  expect_identical(out$stop, "steps")
  expect_identical(tr$calls, 5L)
  # A trace's own governor wins over the session's, as for any request.
  tr <- hr_trace(governor = hr_governor(max_calls = 4))
  out <- suppressWarnings(hr_tool_loop(fix2_calls(), fix2_ask, fix2_noop(), model = "mock-model",
                                       max_steps = 8L, trace = tr))
  expect_identical(out$stop, "calls")
  expect_identical(tr$calls, 4L)
  expect_identical(tr$governor$max_calls, 4)
})

test_that("the session's limits stop an agentic read", {
  ch <- fix2_doc()
  searches <- function() fix2_calls(name = "search_document",
                                    args = function(i) sprintf('{"query": "revenue %d"}', i))
  old <- hr_options(max_calls = 3)
  on.exit(hr_options(old), add = TRUE)
  # gr_read() counts the steps against the limit before it starts.
  expect_error(quiet(gr_read(ch, "What was revenue in 2024?", searches(),
                             list(reader = "agentic", max_tool_steps = 8L))),
               class = "gr_call_cap")
  # The reader itself, on a trace without a governor as gr_read() makes it.
  # Before: 8 requests under a session limit of 3.
  tr <- hr_trace()
  spec <- gr_read_spec("agentic", max_tool_steps = 8L)
  ans <- quiet(read_agentic(ch, "What was revenue in 2024?", searches(), spec, tr))
  expect_identical(tr$calls, 3L)
  expect_identical(ans$notes$tool_stop, "calls")
  expect_true(ans$partial)
  hr_options(old)

  hr_register_model("fix2-priced", context_window = 100000, max_output = 1000,
                    input_usd = 1000, output_usd = 1000)
  old2 <- hr_options(max_cost_usd = 0.2)
  on.exit(hr_options(old2), add = TRUE)
  ans <- tryCatch(quiet(gr_read(ch, "What was revenue in 2024?", searches(),
                                list(reader = "agentic", model = "fix2-priced",
                                     max_tool_steps = 8L))),
                  error = function(e) e)
  # Before: 7 requests and 2.71 US dollars under a limit of 0.2.
  expect_s3_class(ans, "gr_answer")
  expect_lte(ans$trace$spent_usd, 0.2)
  expect_true(ans$partial)
  expect_identical(ans$notes$tool_stop, "cost")
})

test_that("a tool result that is not UTF-8 comes back as a result", {
  latin <- hr_tool_fn(hr_tool("clock", "Read a file."),
                      function(args) rawToChar(as.raw(c(0x61, 0xe9, 0x62))))
  cl <- hr_script_client(list(fix2_tc("c1", "clock", "{}"), "done"))
  # Before: Error: invalid multibyte string, element 1.
  out <- hr_tool_loop(cl, list(list(role = "user", content = "q")), latin, model = "mock-model")
  expect_s3_class(out, "hr_tool_loop")
  expect_identical(out$stop, "answered")
  expect_true(out$calls$ok)
  expect_identical(out$calls$chars, 3L)
  tool_msg <- Filter(function(m) identical(m$role, "tool"), out$messages)
  expect_true(validUTF8(tool_msg[[1]]$content))
  expect_identical(tool_msg[[1]]$content, "a\u00e9b")
})

test_that("bad bytes in a long result, a tool's error or a tool's name do not stop the loop", {
  bad <- rawToChar(as.raw(c(0x66, 0x6f, 0x6f, 0xff, 0x62, 0x61, 0x72)))
  long <- hr_tool_fn(hr_tool("long", "A long result."),
                     function(args) paste(rep(bad, 50), collapse = " "))
  fails <- hr_tool_fn(hr_tool("fails", "Raises an error."), function(args) stop(bad))
  odd <- hr_tool_fn(hr_tool("odd", "Returns no text."), function(args) globalenv())
  cl <- hr_script_client(list(fix2_tc("c1", "long", "{}"), fix2_tc("c2", "fails", "{}"),
                              fix2_tc("c3", bad, "{}"), fix2_tc("c4", "odd", "{}"), "done"))
  out <- hr_tool_loop(cl, fix2_ask, list(long, fails, odd), model = "mock-model",
                      max_result_chars = 40L)
  expect_identical(out$stop, "answered")
  expect_identical(out$calls$ok, c(TRUE, FALSE, FALSE, FALSE))
  tool_msg <- Filter(function(m) identical(m$role, "tool"), out$messages)
  texts <- vapply(tool_msg, function(m) m$content, character(1))
  expect_true(all(validUTF8(texts)))
  expect_match(texts[1], "[cut: the result had", fixed = TRUE)
  expect_match(texts[2], "^Error: foo")
  expect_match(texts[3], "there is no tool named")
  expect_match(texts[4], "^Error: the tool's result could not be read as text")
  expect_identical(out$calls$chars, nchar(texts))
})

test_that("valid text comes back from a tool unchanged", {
  txt <- "line one\r\nna\u00efve caf\u00e9\n"
  same <- hr_tool_fn(hr_tool("same", "Returns text."), function(args) txt)
  cl <- hr_script_client(list(fix2_tc("c1", "same", "{}"), "done"))
  out <- hr_tool_loop(cl, fix2_ask, same, model = "mock-model")
  tool_msg <- Filter(function(m) identical(m$role, "tool"), out$messages)
  expect_identical(tool_msg[[1]]$content, txt)
})

test_that("map_reduce and agentic over no chunks are partial", {
  ch <- fix2_doc()
  ch0 <- ch
  ch0$chunks <- ch0$chunks[ch0$chunks$tokens > 1e6, , drop = FALSE]
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "x" })
  for (reader in c("map_reduce", "agentic")) {
    ans <- suppressWarnings(quiet(gr_read(ch0, "q?", cl, reader)))
    # Before: partial FALSE, outcome "not_found".
    expect_true(ans$partial, label = reader)
    expect_identical(ans$notes$reason, "there are no chunks to read", label = reader)
    expect_identical(ans$chunks_used, integer(0), label = reader)
  }
  expect_identical(sent, 0L)
})

test_that("map_reduce with structured findings over no chunks is partial", {
  ch0 <- fix2_doc()
  ch0$chunks <- ch0$chunks[ch0$chunks$tokens > 1e6, , drop = FALSE]
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "x" })
  ans <- suppressWarnings(quiet(gr_read(ch0, "q?", cl,
                                        list(reader = "map_reduce", findings = "structured"))))
  # Before: partial FALSE.
  expect_true(ans$partial)
  expect_identical(ans$notes$reason, "there are no chunks to read")
  expect_identical(ans$chunks_used, integer(0))
  expect_identical(sent, 0L)
})

test_that("an agentic answer with no tool call is partial and says why", {
  ch <- fix2_doc()
  for (reply in c("NOT_IN_DOCUMENT", "Revenue was 99 million.")) {
    ans <- suppressWarnings(quiet(gr_read(ch, "What was revenue in 1975?",
                                          hr_mock_client(function(m, p) reply), "agentic")))
    # Before: partial FALSE and no reason.
    expect_true(ans$partial, label = reply)
    expect_identical(ans$notes$reason, "the model answered without reading the document",
                     label = reply)
    expect_identical(ans$notes$chunks_read, integer(0), label = reply)
    expect_identical(ans$notes$tool_stop, "answered", label = reply)
  }
  # A tool call that failed read nothing either.
  cl <- hr_script_client(list(fix2_tc("c1", "read_chunk", '{"chunk_id": 999}'),
                              "NOT_IN_DOCUMENT"))
  ans <- suppressWarnings(quiet(gr_read(ch, "What was revenue in 1975?", cl, "agentic")))
  expect_true(ans$partial)
  expect_identical(ans$notes$reason, "the model answered without reading the document")
})

test_that("an agentic search that matched nothing may say not found, not answer", {
  ch <- fix2_doc()
  none <- fix2_tc("c1", "search_document", '{"query": "zzzqqq"}')
  ans <- quiet(gr_read(ch, "Who is the chair?", hr_script_client(list(none, "NOT_IN_DOCUMENT")),
                       "agentic"))
  expect_false(isTRUE(ans$partial))
  expect_null(ans$notes$reason)
  ans <- suppressWarnings(quiet(gr_read(ch, "Who is the chair?",
                                        hr_script_client(list(none, "The chair is Ada.")),
                                        "agentic")))
  expect_true(ans$partial)
  expect_match(ans$notes$reason, "no tool call showed it any of the document")
  # A search that showed chunks, then an answer: as before, not partial.
  hit <- fix2_tc("c1", "search_document", '{"query": "revenue"}')
  ans <- quiet(gr_read(ch, "What was revenue?",
                       hr_script_client(list(hit, "NOT_IN_DOCUMENT")), "agentic"))
  expect_false(isTRUE(ans$partial))
})
