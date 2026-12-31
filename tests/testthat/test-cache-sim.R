# test-cache-sim.R: the prompt-cache simulator. A prefix written by an
# earlier request is read within its time to live and not after; a change
# early in the history misses from there on; a short prefix never caches;
# and the requests of a trace come back in order.

sim_prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
                   cache_write_usd = 3.75)

long_system <- function() list(role = "system", content = strrep("You fix bugs carefully. ", 300))

# Requests as hr_trace_requests() lays them out, at the given times.
sim_requests <- function(prompts, at) {
  df <- data.frame(step = seq_along(prompts), label = paste0("s", seq_along(prompts)),
                   model = "mock-model", at_s = at, seconds = 1, tokens_in = NA_real_,
                   tokens_out = 10, cached_in = NA_real_, cache_write = NA_real_,
                   stringsAsFactors = FALSE)
  df$prompt <- prompts
  df$tools <- rep(list(character(0)), length(prompts))
  df
}

grow <- function(n) {
  msgs <- list(long_system(), list(role = "user", content = "Fix the failing test."))
  out <- list(msgs)
  for (i in seq_len(n - 1L)) {
    msgs <- c(msgs, list(list(role = "assistant", content = paste("Step", i, "done.")),
                         list(role = "user", content = paste("Go on with part", i + 1L))))
    out[[length(out) + 1L]] <- msgs
  }
  out
}

test_that("a prefix written earlier is read within the time to live", {
  sim <- hr_cache_sim(sim_requests(grow(3), c(0, 10, 20)), sim_prices)
  expect_identical(sim$hit_tokens[1], 0)
  expect_gt(sim$write_tokens[1], 0)
  # The second request reads all of the first, and writes only what is new.
  expect_identical(sim$hit_tokens[2], sim$prompt_tokens[1])
  expect_identical(sim$write_tokens[2], sim$prompt_tokens[2] - sim$prompt_tokens[1])
  expect_identical(sim$plain_tokens[2], 0)
  expect_identical(sim$hit_tokens[3], sim$prompt_tokens[2])
  s <- attr(sim, "summary")
  expect_identical(s$requests, 3L)
  expect_equal(s$total_usd, sum(sim$usd))
  expect_gt(s$hit_share, 0.5)
  # The cost of a request: plain, cached, written and output tokens at their prices.
  expect_equal(sim$usd[2], (sim$hit_tokens[2] * 0.3 + sim$write_tokens[2] * 3.75 +
                              10 * 15) / 1e6)
})

test_that("after the time to live the prefix misses", {
  sim <- hr_cache_sim(sim_requests(grow(2), c(0, 301)), sim_prices, ttl_s = 300)
  expect_identical(sim$hit_tokens[2], 0)
  long <- hr_cache_sim(sim_requests(grow(2), c(0, 301)), sim_prices, ttl_s = 3600)
  expect_gt(long$hit_tokens[2], 0)
  # A read keeps the entry alive.
  kept <- hr_cache_sim(sim_requests(grow(3), c(0, 250, 500)), sim_prices, ttl_s = 300)
  expect_gt(kept$hit_tokens[3], 0)
})

test_that("a change at message 3 misses from there on", {
  p <- grow(3)
  changed <- p[[3]]
  changed[[3]]$content <- "Step 1 went another way."
  sim <- hr_cache_sim(sim_requests(list(p[[1]], p[[2]], changed), c(0, 10, 20)), sim_prices)
  same <- hr_cache_sim(sim_requests(p, c(0, 10, 20)), sim_prices)
  # Messages 1 and 2 still match what the first request wrote; nothing after.
  expect_identical(sim$hit_tokens[3], sim$prompt_tokens[1])
  expect_identical(same$hit_tokens[3], same$prompt_tokens[2])
  expect_lt(sim$hit_tokens[3], same$hit_tokens[3])
  expect_identical(sim$write_tokens[3], sim$prompt_tokens[3] - sim$prompt_tokens[1])
  # A change at message 2 leaves only the system prompt, read through its own mark.
  first <- p[[3]]
  first[[2]]$content <- "Fix another test."
  sys_tokens <- as.numeric(hr_count_tokens(paste0(long_system()$content), "mock-model"))
  sys <- hr_cache_sim(sim_requests(list(p[[1]], p[[2]], first), c(0, 10, 20)), sim_prices)
  expect_identical(sys$hit_tokens[3], sys_tokens)
  none <- hr_cache_sim(sim_requests(list(p[[1]], p[[2]], first), c(0, 10, 20)), sim_prices,
                       breakpoints = "last_message")
  expect_identical(none$hit_tokens[3], 0)
})

test_that("a prefix shorter than min_prefix never caches", {
  short <- list(list(list(role = "user", content = "Hi.")),
                list(list(role = "user", content = "Hi."), list(role = "assistant", content = "Yes."),
                     list(role = "user", content = "Again.")))
  sim <- hr_cache_sim(sim_requests(short, c(0, 1)), sim_prices, min_prefix = 1024)
  expect_identical(sim$hit_tokens, c(0, 0))
  expect_identical(sim$write_tokens, c(0, 0))
  expect_identical(sim$plain_tokens, sim$prompt_tokens)
})

test_that("tools are counted, and the caches of two models are apart", {
  req <- sim_requests(grow(2), c(0, 10))
  req$tools <- list("view", "view")
  with_tools <- hr_cache_sim(req, sim_prices, tool_tokens = 500)
  without <- hr_cache_sim(req, sim_prices)
  expect_identical(with_tools$prompt_tokens - without$prompt_tokens, c(500, 500))
  req$model <- c("model-a", "model-b")
  apart <- hr_cache_sim(req, sim_prices)
  expect_identical(apart$hit_tokens[2], 0)
})

test_that("bad arguments are refused", {
  req <- sim_requests(grow(1), 0)
  expect_error(hr_cache_sim(list(), sim_prices), class = "gr_bad_setting")
  expect_error(hr_cache_sim(req, list(input_usd = 1)), "output_usd", class = "gr_bad_setting")
  expect_error(hr_cache_sim(req, sim_prices, ttl_s = -1), class = "gr_bad_setting")
  expect_error(hr_cache_sim(req, sim_prices, breakpoints = "middle"), class = "gr_bad_setting")
  expect_error(hr_cache_sim(req, modifyList(sim_prices, list(input_usd = -1))),
               class = "gr_bad_setting")
  # A price that is NA leaves the cost NA.
  expect_true(is.na(hr_cache_sim(req, modifyList(sim_prices, list(output_usd = NA)))$usd))
})

test_that("hr_trace_requests() returns the prompts in order, with the recorded tokens", {
  tr <- hr_trace()
  cl <- hr_mock_client(function(messages, params) {
    gr_result(TRUE, "ok", usage = list(input = 1500L, output = 5L, cached_input = 1200L,
                                       cache_write = 100L))
  })
  p <- grow(3)
  for (i in 1:3) invisible(hr_call(cl, p[[i]], trace = tr, label = paste0("agent.step.", i)))
  harnessr:::trace_note(tr, "a local step", list(n = 1L))
  req <- hr_trace_requests(tr)
  expect_identical(nrow(req), 3L)
  expect_identical(req$label, paste0("agent.step.", 1:3))
  expect_identical(req$step, sort(req$step))
  expect_identical(length(req$prompt[[3]]), length(p[[3]]))
  expect_identical(req$prompt[[2]][[3]]$content, p[[2]][[3]]$content)
  expect_identical(req$cached_in, c(1200, 1200, 1200))
  expect_identical(req$cache_write, c(100, 100, 100))
  expect_true(all(req$at_s >= 0))
  expect_identical(req$at_s[1], 0)
  # Read back from a file, the same.
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  back <- hr_trace_requests(hr_trace_read(f))
  expect_identical(back$label, req$label)
  expect_identical(back$prompt[[3]][[2]]$content, req$prompt[[3]][[2]]$content)
  expect_error(hr_trace_requests(list()), class = "gr_bad_setting")
  expect_identical(nrow(hr_trace_requests(hr_trace())), 0L)

  chk <- hr_cache_sim_check(tr, sim_prices)
  expect_identical(names(chk), c("step", "recorded_prompt", "simulated_prompt", "recorded_hit",
                                 "simulated_hit", "recorded_write", "simulated_write"))
  expect_identical(chk$recorded_hit, c(1200, 1200, 1200))
  s <- attr(chk, "summary")
  expect_identical(s$hit[["recorded"]], 3600)
  expect_identical(s$hit[["requests"]], 3)
})

test_that("a price given twice is refused", {
  expect_error(harnessr:::cache_sim_prices(c(as.list(sim_prices), list(input_usd = 9))),
               "'input_usd'", class = "gr_bad_setting")
})
