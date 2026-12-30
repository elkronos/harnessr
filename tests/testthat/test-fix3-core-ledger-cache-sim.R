# Fixes from the third review: the cache simulation counts and hashes a
# shared prefix once, and the example of hr_cache_sim_check() uses only
# exported names.

fix3_sim_prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
                        cache_write_usd = 3.75)

# A trace whose history grows by two messages each request.
fix3_sim_trace <- function(n) {
  cl <- hr_mock_client("ok, next I will look at the file")
  tr <- hr_trace()
  msgs <- list(list(role = "system", content = "You fix code."),
               list(role = "user", content = "Fix f."))
  for (r in seq_len(n)) {
    res <- hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", r))
    msgs <- c(msgs, list(
      list(role = "assistant", content = res$text,
           tool_calls = list(list(id = paste0("c", r), name = "view",
                                  arguments = "{\"path\":\"R/a.R\"}"))),
      list(role = "tool", tool_call_id = paste0("c", r),
           content = sprintf("line %d of the file, f%d <- function(x) x + %d", r, r, r * 7L))))
  }
  tr
}

# A tokenizer that records every text it is given.
fix3_counting_tokenizer <- function(env = parent.frame()) {
  seen <- new.env(parent = emptyenv())
  seen$texts <- character(0)
  old <- hr_options("tokenizer")
  hr_set_tokenizer("fix3count", function(text) {
    seen$texts <- c(seen$texts, text)
    as.integer(ceiling(nchar(text) / 4))
  })
  withr::defer(hr_set_tokenizer(old), envir = env)
  seen
}

test_that("hr_cache_sim counts each text of a growing run once", {
  tr <- fix3_sim_trace(12)
  rq <- hr_trace_requests(tr)
  seen <- fix3_counting_tokenizer()
  seen$texts <- character(0)
  sim <- hr_cache_sim(rq, fix3_sim_prices, min_prefix = 0)
  # 12 requests: one system prompt, one first user message, then two new
  # messages for each request after the first.
  expect_length(seen$texts, 2L + 2L * 11L)
  expect_false(anyDuplicated(seen$texts) > 0L)
  # The figures are the ones counted message by message.
  want <- vapply(rq$prompt, function(p) {
    sys <- vapply(p, function(m) identical(m$role, "system"), logical(1))
    txt <- c(paste(vapply(p[sys], function(m) m$content, character(1)), collapse = "\n\n"),
             vapply(p[!sys], cache_sim_message_text, character(1)))
    sum(ceiling(nchar(txt) / 4))
  }, numeric(1))
  expect_equal(sim$prompt_tokens, want)
  # Each request reads the whole prompt of the one before and writes the rest.
  expect_equal(sim$hit_tokens, c(0, want[-length(want)]))
  expect_equal(sim$write_tokens, want - sim$hit_tokens)
  expect_equal(sim$plain_tokens, rep(0, 12))
})

test_that("hr_cache_sim gives the same figures with and without a shared prefix carried", {
  tr <- fix3_sim_trace(8)
  rq <- hr_trace_requests(tr)
  # A history that is rewritten midway shares only part of its prefix, and
  # a second model has a cache of its own.
  rq$prompt[[5]][[3]]$content <- "rewritten"
  rq$prompt[[6]] <- rq$prompt[[6]][-(3:4)]
  rq$model[c(2, 7)] <- "other-model"
  rq$tools[[4]] <- c("view", "edit")
  sim <- hr_cache_sim(rq, fix3_sim_prices, min_prefix = 0, tool_tokens = 40)
  # Each request built on its own, with nothing carried.
  alone <- lapply(seq_len(nrow(rq)), function(r) {
    cache_sim_segments(rq$prompt[[r]], rq$tools[[r]], rq$model[r], 40)
  })
  expect_equal(sim$prompt_tokens, vapply(alone, function(s) s[[length(s)]]$cum, numeric(1)))
  carried <- list()
  memo <- new.env(parent = emptyenv())
  for (r in seq_len(nrow(rq))) {
    key <- rq$model[r]
    got <- cache_sim_segments(rq$prompt[[r]], rq$tools[[r]], rq$model[r], 40,
                              memo = memo, prev = carried[[key]])
    carried[[key]] <- got
    expect_identical(got, alone[[r]])
  }
  # Request 5 changed its third message: it reads the two before it only.
  expect_equal(sim$hit_tokens[5], alone[[5]][[2]]$cum)
  # The first request of the other model reads nothing.
  expect_equal(sim$hit_tokens[2], 0)
})

test_that("hr_cache_sim keeps one model's count apart from another's", {
  seen <- fix3_counting_tokenizer()
  a <- cache_sim_segments(list(list(role = "user", content = "same text")), character(0), "m1", 0)
  memo <- new.env(parent = emptyenv())
  b <- cache_sim_segments(list(list(role = "user", content = "same text")), character(0), "m1", 0,
                          memo = memo, prev = a)
  d <- cache_sim_segments(list(list(role = "user", content = "same text")), character(0), "m2", 0,
                          memo = memo)
  expect_identical(b, a)
  expect_false(identical(d[[1]]$hash, a[[1]]$hash))
  expect_equal(d[[1]]$tokens, a[[1]]$tokens)
})

test_that("the hr_cache_sim_check example needs only exported names", {
  # The handler sees base R and nothing of the package, as a user's does.
  handler <- function(messages, params) {
    structure(list(ok = TRUE, text = "ok",
                   usage = list(input = 1500L, output = 5L, cached_input = 1200L)),
              class = "gr_result")
  }
  environment(handler) <- new.env(parent = baseenv())
  tr <- hr_trace()
  cl <- hr_mock_client(handler)
  msgs <- list(list(role = "system", content = strrep("You fix bugs. ", 400)),
               list(role = "user", content = "Fix it."))
  r1 <- hr_call(cl, msgs, trace = tr, label = "step.1")
  r2 <- hr_call(cl, c(msgs, list(list(role = "user", content = "Again."))),
                trace = tr, label = "step.2")
  expect_true(r1$ok)
  expect_true(r2$ok)
  chk <- hr_cache_sim_check(tr, fix3_sim_prices)
  expect_equal(chk$recorded_hit, c(1200, 1200))
  expect_equal(attr(chk, "summary")$hit[["requests"]], 2)
  expect_gt(chk$simulated_hit[2], 0)
})

# `n` requests that share one long prompt, at the times given.
fix3_sim_at <- function(at) {
  tr <- hr_trace()
  msgs <- list(list(role = "system", content = strrep("You fix bugs. ", 600)),
               list(role = "user", content = "Fix it."))
  cl <- hr_mock_client("ok")
  for (i in seq_along(at)) hr_call(cl, msgs, trace = tr)
  rq <- hr_trace_requests(tr)
  rq$at_s <- at
  rq
}

test_that("a request with no start time is placed between the ones around it", {
  sim <- function(at) hr_cache_sim(fix3_sim_at(at), fix3_sim_prices, ttl_s = 300)
  got <- sim(c(1000, NA, 1290))
  expect_equal(got, sim(c(1000, 1001, 1290)))
  expect_gt(got$hit_tokens[3], 0)
  # Before the first known time, several in a row, and never past the next one.
  expect_equal(sim(c(NA, NA, 50, NA, NA, 51.5, NA))$at_s, c(48, 49, 50, 51, 51.5, 51.5, 52.5))
  # A time out of order does not pull a request back before the one it follows.
  expect_equal(sim(c(100, NA, 0))$at_s, c(100, 101, 0))
  # With no time at all they are a second apart, from zero.
  expect_equal(sim(rep(NA_real_, 3))$at_s, c(0, 1, 2))
})

test_that("a request reads only what an earlier one wrote, whatever the order of the rows", {
  sim <- function(at) hr_cache_sim(fix3_sim_at(at), fix3_sim_prices, ttl_s = 300)
  got <- sim(c(100, 0))
  expect_identical(got$at_s, c(100, 0))
  expect_identical(got$write_tokens > 0, c(FALSE, TRUE))
  expect_identical(got$hit_tokens > 0, c(TRUE, FALSE))
  # Further apart than an entry lives, both write.
  far <- sim(c(1000, 0))
  expect_identical(far$hit_tokens, c(0, 0))
  expect_identical(far$step, 1:2)
  # Rows with one time keep their order.
  expect_identical(sim(c(5, 5))$hit_tokens > 0, c(FALSE, TRUE))
})
