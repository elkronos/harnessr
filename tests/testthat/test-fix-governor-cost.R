# Fixes to what the governor counts before a request is sent
# (R/core-transport-call.R, R/core-registry-governor.R): the tool definitions
# in the worst-case prompt and in the context-window clamp, the cache-write
# rate in the worst-case cost, and the time limit carried on to a stage's own
# trace and through governor_tighter().

big_tool <- function(words = 3000) {
  hr_tool("search", paste(rep("lookup the archive for matching records", words / 6),
                          collapse = " "))
}

# A trace whose clock started `seconds` ago, so no test has to sleep.
aged_trace <- function(governor, seconds) {
  tr <- hr_trace(governor = governor)
  tr$started <- Sys.time() - seconds
  tr
}

test_that("the worst-case prompt counts the tool definitions", {
  cl <- hr_mock_client(function(m, p) "ok")
  tl <- big_tool()
  tool_tokens <- sum(hr_count_tokens(tl$description))
  expect_gt(tool_tokens, 1000)
  base <- list(model = "gpt-4o-mini", messages = list(list(role = "user", content = "hi")),
               params = list(prompt_tokens = 1))
  without <- harnessr:::governor_input_tokens(cl, base)
  with <- harnessr:::governor_input_tokens(cl, c(base, list(tools = list(tl))))
  expect_gte(with - without, tool_tokens)
})

test_that("a tool-carrying request is held to max_tokens_total and max_cost_usd", {
  hr_register_model("fix-gov-priced", context_window = 128000, max_output = 4096,
                    input_usd = 3, output_usd = 15)
  cl <- hr_mock_client(function(m, p) "ok")
  tl <- big_tool()
  tool_tokens <- sum(hr_count_tokens(tl$description))

  tr <- hr_trace(governor = hr_governor(max_tokens_total = 1000))
  res <- hr_call(cl, "hi", model = "fix-gov-priced", max_output = 10, tools = list(tl),
                 trace = tr)
  expect_true(isTRUE(res$refused))
  expect_identical(tr$stop_reason, "tokens")
  expect_identical(tr$calls, 0L)

  # The worst case the spending check is given prices the definitions.
  gate <- NULL
  local_mocked_bindings(governor_check = function(trace, request, stage = "both") {
    gate <<- request
    NULL
  }, .package = "harnessr")
  hr_call(cl, "hi", model = "fix-gov-priced", max_output = 10, tools = list(tl))
  expect_gte(gate$input_tokens, tool_tokens)
  expect_gte(harnessr:::worst_case_usd("fix-gov-priced", gate$input_tokens, 10),
             tool_tokens * 3 / 1e6)
})

test_that("a request without tools or a schema is counted as before", {
  cl <- hr_mock_client(function(m, p) "ok")
  req <- list(model = "gpt-4o-mini", messages = list(list(role = "user", content = "hi")),
              params = list(prompt_tokens = 1))
  # 1 counted + 4 framing + 3 reply, raised by the default 10 percent margin.
  margin <- hr_options("safety_margin")
  expect_identical(harnessr:::governor_input_tokens(cl, req), ceiling(8 * (1 + margin)))
  seen <- NULL
  cl2 <- hr_mock_client(function(m, p) { seen <<- p; "ok" })
  hr_call(cl2, "hi", tools = list(big_tool()))
  # What a handler is given stays the count of the message text.
  expect_identical(as.integer(seen$prompt_tokens), as.integer(sum(hr_count_tokens("hi"))))
})

test_that("the output cap leaves room for the tool definitions", {
  hr_register_model("fix-gov-small", context_window = 8000, max_output = 6000)
  tl <- big_tool()
  tool_tokens <- sum(hr_count_tokens(tl$description))
  seen <- NULL
  cl <- hr_mock_client(function(m, p) { seen <<- p; "ok" })
  res <- hr_call(cl, "hi", model = "fix-gov-small", tools = list(tl))
  expect_true(res$ok)
  expect_lte(seen$max_output + tool_tokens + seen$prompt_tokens, 8000)
  # Without tools the cap is the model's, as it was.
  hr_call(cl, "hi", model = "fix-gov-small")
  expect_identical(as.integer(seen$max_output), 6000L)
  # Definitions that fill the window leave no room, and the error says so.
  hr_register_model("fix-gov-tiny", context_window = 1000, max_output = 500)
  res <- hr_call(cl, "hi", model = "fix-gov-tiny", tools = list(tl))
  expect_false(res$ok)
  expect_match(res$error, "tool definitions", fixed = TRUE)
})

test_that("the worst-case cost prices the prompt at the cache-write rate when it is higher", {
  hr_register_model("fix-gov-write", context_window = 200000, max_output = 4096,
                    input_usd = 3, output_usd = 15, cache_write_usd = 3.75)
  hr_register_model("fix-gov-plain", context_window = 200000, max_output = 4096,
                    input_usd = 3, output_usd = 15)
  hr_register_model("fix-gov-cheapwrite", context_window = 200000, max_output = 4096,
                    input_usd = 3, output_usd = 15, cache_write_usd = 1)
  worst <- harnessr:::worst_case_usd
  expect_equal(worst("fix-gov-write", 20000, 100), 20000 * 3.75 / 1e6 + 100 * 15 / 1e6)
  expect_equal(worst("fix-gov-plain", 20000, 100), 20000 * 3 / 1e6 + 100 * 15 / 1e6)
  # A write rate below the input rate lowers nothing.
  expect_equal(worst("fix-gov-cheapwrite", 20000, 100), 20000 * 3 / 1e6 + 100 * 15 / 1e6)
  expect_true(is.na(worst("fix-gov-no-such-model", 10, 10)))
  # The bound is not below what the ledger charges for a prompt written whole.
  charged <- hr_estimate_cost("fix-gov-write", 20000, 100, cache_write_tokens = 20000)
  expect_gte(worst("fix-gov-write", 20000, 100), charged)
})

test_that("a run does not end above max_cost_usd when the prompt is written to the cache", {
  hr_register_model("fix-gov-write2", context_window = 200000, max_output = 4096,
                    input_usd = 3, output_usd = 15, cache_write_usd = 3.75)
  prompt <- paste(rep("alpha beta gamma delta", 4000), collapse = " ")
  n <- sum(hr_count_tokens(prompt, model = "fix-gov-write2"))
  # A limit between the old bound (input rate, with the margin) and the charge.
  old_bound <- ceiling((n + 7) * 1.1) * 3 / 1e6 + 100 * 15 / 1e6
  charge <- n * 3.75 / 1e6 + 100 * 15 / 1e6
  skip_if(old_bound >= charge, "the margin covers the premium for this tokenizer")
  limit <- (old_bound + charge) / 2
  cl <- hr_backend_client(function(messages, params) {
    list(text = "ok", usage = list(input = n, output = 100L, cache_write = n))
  }, model = "fix-gov-write2")
  tr <- hr_trace(governor = hr_governor(max_cost_usd = limit, allow_unpriced = FALSE))
  res <- hr_call(cl, prompt, max_output = 100, trace = tr)
  expect_true(isTRUE(res$refused))
  expect_identical(tr$stop_reason, "cost")
  expect_lte(tr$spent_usd, limit)
})

test_that("a forked stage is held to the time the run has left", {
  cl <- hr_mock_client(function(m, p) "ok")
  parent <- aged_trace(hr_governor(max_wall_clock_s = 100), 500)
  expect_false(hr_call(cl, "hi", trace = parent)$ok)
  sub <- hr_trace(governor = harnessr:::fork_governor(parent))
  res <- hr_call(cl, "hi", trace = sub)
  expect_true(isTRUE(res$refused))
  expect_identical(sub$stop_reason, "wall_clock")

  # With time left the stage gets the remainder, not the whole limit again.
  parent <- aged_trace(hr_governor(max_wall_clock_s = 1000), 400)
  gov <- harnessr:::fork_governor(parent)
  expect_lte(gov$max_wall_clock_s, 600)
  expect_gt(gov$max_wall_clock_s, 500)
  expect_true(hr_call(cl, "hi", trace = hr_trace(governor = gov))$ok)
  left <- harnessr:::governor_time_left(parent)
  expect_lte(left, 600)
  expect_gt(left, 500)

  # No limit, no change; and the other limits are still taken off.
  parent <- aged_trace(hr_governor(max_calls = 5), 400)
  gov <- harnessr:::fork_governor(parent)
  expect_null(gov$max_wall_clock_s)
  expect_identical(gov$max_calls, 5)
  expect_null(harnessr:::governor_time_left(parent))
  expect_null(harnessr:::governor_time_left(NULL))
})

test_that("governor_tighter() keeps the lower loop limit of the two", {
  tighter <- harnessr:::governor_tighter
  out <- tighter(hr_governor(max_calls = 5), hr_governor(max_wall_clock_s = 60, max_steps = 3))
  expect_identical(out$max_wall_clock_s, 60)
  expect_identical(out$max_steps, 3)
  expect_identical(out$max_calls, 5)
  out <- tighter(hr_governor(max_wall_clock_s = 600, max_steps = 9),
                 hr_governor(max_wall_clock_s = 60, max_steps = 20))
  expect_identical(out$max_wall_clock_s, 60)
  expect_identical(out$max_steps, 9)
  out <- tighter(hr_governor(max_calls = 5), hr_governor(max_calls = 2))
  expect_null(out$max_wall_clock_s)
  expect_null(out$max_steps)
})

# Review round: the points below were raised against the fixes above.

test_that("the tool count is not below the Messages form with its cache mark", {
  count <- function(x) harnessr:::json_token_count(x, "gpt-4o-mini")
  mark <- list(type = "ephemeral", ttl = "1h")
  for (tools in list(list(hr_tool("search", "Look a record up.")),
                     list(hr_tool("search", "Look a record up."),
                          hr_tool("fetch", "Get one page.",
                                  parameters = list(type = "object", properties = list(
                                    url = list(type = "string"))))))) {
    # What messages_request_body() writes with no system prompt and the cache on.
    body <- lapply(tools, function(t) {
      list(name = t$name, input_schema = t$parameters, description = t$description)
    })
    body[[length(body)]]$cache_control <- mark
    chat <- lapply(tools, function(t) {
      list(type = "function", `function` = list(name = t$name, description = t$description,
                                              parameters = t$parameters))
    })
    counted <- harnessr:::tool_definition_tokens(tools, "gpt-4o-mini")
    expect_gte(counted, count(body))
    # The mark is counted: the plain chat form alone is shorter.
    expect_gt(counted, count(chat))
  }
  # A definition built by hand without `parameters` is counted with the empty
  # schema the Messages form sends for it.
  bare <- list(list(name = "search", description = "Look a record up."))
  sent <- list(list(name = "search",
                    input_schema = list(type = "object",
                                        properties = stats::setNames(list(), character(0))),
                    description = "Look a record up.", cache_control = mark))
  expect_gte(harnessr:::tool_definition_tokens(bare, "gpt-4o-mini"), count(sent))
  expect_identical(harnessr:::tool_definition_tokens(NULL, "gpt-4o-mini"), 0L)
  expect_identical(harnessr:::tool_definition_tokens(list(), "gpt-4o-mini"), 0L)
})

test_that("a stage with no time left is refused whatever the clock reads", {
  # A trace that starts ahead of the clock has lasted no time at all, as on a
  # clock too coarse to have moved since the stage's trace was made.
  gov <- harnessr:::fork_governor(aged_trace(hr_governor(max_wall_clock_s = 100), 500))
  expect_identical(gov$max_wall_clock_s, .Machine$double.eps)
  sub <- hr_trace(governor = gov)
  sub$started <- Sys.time() + 3600
  expect_false(is.null(harnessr:::governor_late(sub, gov)))
  cl <- hr_mock_client(function(m, p) "ok")
  res <- hr_call(cl, "hi", trace = sub)
  expect_true(isTRUE(res$refused))
  expect_identical(sub$stop_reason, "wall_clock")
  expect_identical(sub$calls, 0L)
  sub2 <- hr_trace(governor = gov)
  sub2$started <- Sys.time() + 3600
  expect_false(is.null(hr_governor_tick(sub2)))
  expect_identical(sub2$stop_reason, "wall_clock")
  # A limit that is not spent is still measured by the clock.
  live <- hr_trace(governor = hr_governor(max_wall_clock_s = 100))
  live$started <- Sys.time() + 3600
  expect_null(harnessr:::governor_late(live, live$governor))
})

test_that("a trace that starts ahead of the clock gets no more than the limit", {
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 10))
  tr$started <- Sys.time() + 100
  expect_identical(harnessr:::governor_time_left(tr), 10)
  expect_identical(harnessr:::fork_governor(tr)$max_wall_clock_s, 10)
})

test_that("a stage's time refusal and printed governor name the run's limit", {
  cl <- hr_mock_client(function(m, p) "ok")
  gov <- harnessr:::fork_governor(aged_trace(hr_governor(max_wall_clock_s = 100), 500))
  sub <- hr_trace(governor = gov)
  res <- hr_call(cl, "hi", trace = sub)
  expect_match(res$error, "no time left of the 100 seconds it may last", fixed = TRUE)
  expect_no_match(res$error, "0000002", fixed = TRUE)
  out <- paste(capture.output(print(gov)), collapse = "\n")
  expect_match(out, "max_wall_clock_s:  0 (what was left of the run's 100)", fixed = TRUE)
  expect_no_match(out, "0000002", fixed = TRUE)
  tick <- hr_governor_tick(hr_trace(governor = gov), label = "turn")
  expect_match(conditionMessage(tick), "'turn' step was not started", fixed = TRUE)
  expect_match(conditionMessage(tick), "no time left", fixed = TRUE)

  # With time left, the message gives the remainder as a remainder.
  gov <- harnessr:::fork_governor(aged_trace(hr_governor(max_wall_clock_s = 600), 597))
  expect_identical(attr(gov, "run_wall_clock_s"), 600)
  sub <- aged_trace(gov, 50)
  res <- hr_call(cl, "hi", trace = sub)
  expect_true(isTRUE(res$refused))
  expect_match(res$error, "seconds left of the 600 seconds it may last when this stage started",
               fixed = TRUE)
  expect_match(paste(capture.output(print(gov)), collapse = "\n"),
               "(what was left of the run's 600)", fixed = TRUE)
  # A stage of a stage still names the run's limit, not the first remainder.
  inner <- harnessr:::fork_governor(aged_trace(gov, 1))
  expect_identical(attr(inner, "run_wall_clock_s"), 600)
  # The saved fields are the same: the run's limit is not a new one.
  expect_identical(names(gov), names(hr_governor(max_wall_clock_s = 600)))

  # A share built without the run's limit says what it can.
  bare <- hr_governor(max_wall_clock_s = .Machine$double.eps)
  res <- hr_call(cl, "hi", trace = hr_trace(governor = bare))
  expect_match(res$error, "no time left of its max_wall_clock_s when this stage started",
               fixed = TRUE)

  # A run's own governor reads and prints as it did.
  own <- aged_trace(hr_governor(max_wall_clock_s = 100), 500)
  res <- hr_call(cl, "hi", trace = own)
  expect_match(res$error, "the run has lasted 500 of the 100 seconds it may, so the 'call' ",
               fixed = TRUE)
  expect_match(res$error, "request was not sent; raise max_wall_clock_s", fixed = TRUE)
  expect_identical(capture.output(print(own$governor))[length(capture.output(print(own$governor)))],
                   "  max_wall_clock_s:  100")
})

test_that("governor_tighter() keeps the run's limit with the remainder it keeps", {
  tighter <- harnessr:::governor_tighter
  stage <- harnessr:::fork_governor(aged_trace(hr_governor(max_wall_clock_s = 600), 100))
  out <- tighter(stage, hr_governor(max_wall_clock_s = 60))
  expect_identical(out$max_wall_clock_s, 60)
  expect_null(attr(out, "run_wall_clock_s"))
  out <- tighter(hr_governor(max_wall_clock_s = 9000), stage)
  expect_identical(out$max_wall_clock_s, stage$max_wall_clock_s)
  expect_identical(attr(out, "run_wall_clock_s"), 600)
  out <- tighter(stage, hr_governor(max_calls = 3))
  expect_identical(attr(out, "run_wall_clock_s"), 600)
})

test_that("each item of a parallel batch is held to the time the run has left", {
  share <- harnessr:::batch_share(aged_trace(hr_governor(max_wall_clock_s = 1000), 400), 2)
  expect_lte(share$max_wall_clock_s, 600)
  expect_gt(share$max_wall_clock_s, 500)
  spent <- harnessr:::batch_share(aged_trace(hr_governor(max_wall_clock_s = 100), 500), 2)
  expect_identical(spent$max_wall_clock_s, .Machine$double.eps)
  expect_null(harnessr:::batch_share(aged_trace(hr_governor(max_calls = 9), 5), 2)$max_wall_clock_s)
})

test_that("a batch share keeps the run's step limit and a governor's fields", {
  tr <- aged_trace(hr_governor(max_wall_clock_s = 1000, max_steps = 7, max_calls = 8), 400)
  share <- harnessr:::batch_share(tr, 2)
  expect_identical(share$max_steps, 7)
  expect_identical(share$max_calls, 4)
  expect_identical(names(share), names(tr$governor))
  # The run's limit goes with the remainder, for the refusal message, and the
  # moment the run's time is up, for an item that starts later.
  expect_identical(attr(share, "run_wall_clock_s"), 1000)
  due <- attr(share, "wall_clock_due")
  expect_s3_class(due, "POSIXct")
  expect_lt(abs(as.numeric(difftime(due, tr$started + 1000, units = "secs"))), 5)
  # A share of a stage's remainder still names the run's limit.
  stage <- aged_trace(harnessr:::fork_governor(tr), 10)
  expect_identical(attr(harnessr:::batch_share(stage, 2), "run_wall_clock_s"), 1000)
  # A run with no time limit gets a share with neither mark, as before.
  plain <- harnessr:::batch_share(hr_trace(governor = hr_governor(max_calls = 8)), 2)
  expect_null(attr(plain, "wall_clock_due"))
  expect_null(attr(plain, "run_wall_clock_s"))
  expect_null(plain$max_steps)
})

test_that("a batch item that starts late gets what the run has left then, and no more", {
  cl <- hr_mock_client(function(m, p) "ok")
  item <- function(share) {
    ctx <- harnessr:::new_hr_ctx(governor = share)
    harnessr:::worker_item(function(x, tr) hr_call(cl, "hi", trace = tr), ctx, NULL)
  }
  tr <- aged_trace(hr_governor(max_wall_clock_s = 1000), 400)
  share <- harnessr:::batch_share(tr, 2)

  # Started at once: about the 600 seconds left, and the request is sent.
  r <- item(share)(1)
  expect_true(isTRUE(r$value$ok))
  expect_lte(r$trace$governor$max_wall_clock_s, share$max_wall_clock_s)
  expect_gt(r$trace$governor$max_wall_clock_s, 500)

  # Started after 590 of them went by behind other items: about 10 left.
  queued <- share
  attr(queued, "wall_clock_due") <- Sys.time() + 10
  r <- item(queued)(1)
  expect_true(isTRUE(r$value$ok))
  expect_lte(r$trace$governor$max_wall_clock_s, 10)
  expect_gt(r$trace$governor$max_wall_clock_s, 5)

  # Started after the run's time was up: refused, and the run is told why.
  late <- share
  attr(late, "wall_clock_due") <- Sys.time() - 30
  r <- item(late)(1)
  expect_true(isTRUE(r$value$refused))
  expect_identical(r$trace$calls, 0L)
  expect_identical(r$trace$stop_reason, "wall_clock")
  expect_match(r$value$error, "no time left of the 1000 seconds it may last", fixed = TRUE)
  # Not a share's refusal: the item is not run again, and the run's trace
  # takes the stop.
  expect_false(harnessr:::share_refused(r$trace))
  reran <- FALSE
  out <- harnessr:::batch_collect(list(r), tr, NULL, function(i) reran <<- TRUE)
  expect_false(reran)
  expect_true(isTRUE(tr$budget_stop))
  expect_identical(tr$stop_reason, "wall_clock")
  expect_true(isTRUE(out[[1]]$refused))

  # A clock set back never gives an item more than its share held.
  ahead <- share
  attr(ahead, "wall_clock_due") <- Sys.time() + 5000
  expect_identical(item(ahead)(1)$trace$governor$max_wall_clock_s, share$max_wall_clock_s)

  # No time limit: the item's governor is the share, untouched.
  free <- harnessr:::batch_share(hr_trace(governor = hr_governor(max_calls = 4)), 2)
  expect_identical(item(free)(1)$trace$governor, free)
})

test_that("a run whose time is up sends no batch to workers", {
  spent <- aged_trace(hr_governor(max_wall_clock_s = 100), 500)
  expect_identical(harnessr:::batch_shortfall(spent, 2), "time limit")
  expect_null(harnessr:::batch_shortfall(aged_trace(hr_governor(max_wall_clock_s = 100), 5), 2))
  expect_null(harnessr:::batch_shortfall(hr_trace(governor = hr_governor(max_calls = 9)), 2))
  expect_identical(harnessr:::batch_shortfall(hr_trace(governor = hr_governor(max_calls = 1)), 2),
                   "call cap")
})

test_that("the prompt bound covers cache reads, writes and ordinary input", {
  worst <- harnessr:::worst_case_usd
  for (read in c(0.5, 10)) {
    for (write in c(0.25, 4, 12)) {
      id <- paste0("test-cache-rate-", read, "-", write)
      hr_register_model(id, context_window = 100000L, max_output = 1024L, input_usd = 1,
                        output_usd = 3, cached_input_usd = read, cache_write_usd = write)
      bound <- worst(id, 1000, 10)
      expect_equal(bound, (1000 * max(1, read, write) + 30) / 1e6)
      mixed <- hr_estimate_cost(id, 1000, 10, cached_input_tokens = 500,
                                cache_write_tokens = 200)
      expect_lte(mixed, bound)
      expect_equal(mixed, (500 * read + 200 * write + 300 + 30) / 1e6)
    }
  }
})

test_that("a high prompt cache read rate can stop a call before dispatch", {
  id <- "test-expensive-cache-read"
  hr_register_model(id, context_window = 100000L, max_output = 1024L,
                    input_usd = 1, output_usd = 1, cached_input_usd = 10)
  prompt <- paste(rep("widget", 80), collapse = " ")
  n <- sum(hr_count_tokens(prompt, model = id))
  limit <- 5 * n / 1e6
  tr <- hr_trace(governor = hr_governor(max_cost_usd = limit, allow_unpriced = FALSE))
  cl <- hr_mock_client("ok")
  out <- hr_call(cl, prompt, model = id, max_output = 1L, trace = tr)
  expect_true(isTRUE(out$refused))
  expect_identical(tr$stop_reason, "cost")
  expect_length(cl$calls(), 0L)
  expect_equal(tr$spent_usd, 0)
})
