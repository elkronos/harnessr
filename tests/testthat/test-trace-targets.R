test_that("each reply gets the most specific target at a dot boundary", {
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, "answer", usage = list(input = 20L, output = 8L, reasoning = 3L),
              finish_reason = "stop")
  })
  labels <- c("map.answer", "map.answer", "reduce", "agent.step.1", "agent.step.10", "mapping")
  for (label in labels) invisible(hr_call(cl, "question", trace = tr, label = label))
  before <- as_json(tr)
  targets <- c(agent.step.1 = 5, map = 8, agent.step = 9, reduce = 6)
  tab <- hr_trace_targets(tr, targets)
  expect_identical(tab$label, labels)
  expect_identical(tab$matched, c("map", "map", "reduce", "agent.step.1", "agent.step", NA))
  expect_identical(tab$target, c(8L, 8L, 6L, 5L, 9L, NA_integer_))
  expect_identical(tab$tokens_out, rep(8L, 6L))
  expect_identical(tab$excess, c(0L, 0L, 2L, 3L, 0L, NA_integer_))
  expect_true(all(tab$provenance == "reported"))
  expect_false(any(tab$cut_off))
  expect_identical(hr_trace_targets(tr, rev(targets)), tab)
  expect_identical(hr_trace_targets(hr_trace_read(before), targets), tab)
  expect_true(all(is.na(hr_trace_targets(tr)$target)))
  expect_identical(as_json(tr), before)
})

test_that("missing prompts and counts do not hide requests or imply a short reply", {
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, "private reply", usage = list(input = 12L, output = 5L),
              finish_reason = "length")
  })
  harnessr:::trace_note(tr, "local", list(detail = "private note"))
  invisible(hr_call(cl, "private question", trace = tr, label = "read"))
  tr$steps[[2]]$prompt <- NULL
  tr$steps[[3]] <- c(list(step = 3L, kind = "embedding"), list(tokens = list(output = 0L)))
  tr$steps[[4]] <- list(step = 4L, ok = TRUE, label = "read", tokens = list(input = 2L))
  tr$steps[[5]] <- list(step = 5L, ok = TRUE, label = "read", tokens = list(output = -2))
  tr$steps[[6]] <- list(step = 6L, ok = FALSE, label = "read", error = "private message",
                        tokens = list(output = 0L))
  tab <- hr_trace_targets(tr, c(read = 7))
  expect_identical(tab$step, c(2L, 4L, 5L, 6L))
  expect_identical(tab$tokens_out, c(5L, NA_integer_, NA_integer_, 0L))
  expect_identical(tab$excess, c(0L, NA_integer_, NA_integer_, NA_integer_))
  expect_identical(tab$cut_off, c(TRUE, NA, NA, NA))
  expect_identical(tab$status, c("ok", "ok", "ok", "failed"))
  expect_false(any(grepl("private", unlist(tab), fixed = TRUE)))
})

test_that("a cached reply retains its length and a refused request has no reply", {
  local_registries()
  tr <- hr_trace(governor = hr_governor(max_output_tokens = 32L))
  n <- 0L
  cl <- hr_cache_client(hr_mock_client(function(m, p) {
    n <<- n + 1L
    gr_result(TRUE, "ok", usage = list(input = 5L, output = 7L))
  }), hr_cache(withr::local_tempdir()))
  for (cap in c(32L, 32L, 33L)) {
    invisible(hr_call(cl, "hello", max_output = cap, label = "ask", trace = tr))
  }
  before <- as_json(tr)
  tab <- hr_trace_targets(tr, c(ask = 6))
  expect_identical(tab$status, c("ok", "ok", "refused"))
  expect_identical(tab$cached, c(FALSE, TRUE, NA))
  expect_identical(tab$excess, c(1L, 1L, NA_integer_))
  expect_identical(tab$target, rep(6L, 3L))
  expect_identical(tab$limit, c(NA, NA, "output"))
  expect_identical(tab$after_step, c(NA_integer_, NA_integer_, 2L))
  expect_identical(tab$step, c(1L, 2L, NA_integer_))
  expect_identical(hr_trace_targets(hr_trace_read(before), c(ask = 6)), tab)
  expect_identical(as_json(tr), before)
  expect_identical(n, 1L)
})

test_that("empty traces have the same columns and bad targets fail before matching", {
  tr <- hr_trace()
  empty <- hr_trace_targets(tr)
  expect_identical(nrow(empty), 0L)
  expect_identical(empty, hr_trace_targets(tr, c(answer = 1)))
  expect_error(hr_trace_targets(list()), class = "gr_bad_setting")
  for (bad in list(1, numeric(), c(x = 0), c(x = -1), c(x = NA_real_), c(x = NaN),
                   c(x = Inf), c(x = 1.1), c(x = 3e9), c(x = TRUE), c(x = "8"),
                   c(x = 1, x = 2), c(x = 2, 3), c(" " = 1), c(" x" = 1),
                   setNames(1, NA_character_), list(x = 2), matrix(2))) {
    expect_error(hr_trace_targets(tr, bad), class = "gr_bad_setting")
  }
})

test_that("older saved traces keep context cutoffs and unknown outcomes distinct", {
  tr <- hr_trace()
  for (reason in c("context_window", "model_context_window_exceeded", "STOP")) {
    tr$steps <- c(tr$steps, list(list(step = length(tr$steps) + 1L, label = "ask",
                                     kind = "model", finish_reason = reason,
                                     tokens = list(output = 5L))))
  }
  tr$steps[[2]]$kind <- "chat"
  tr$steps[[2]]$ok <- "yes"
  tr$steps[[3]]$ok <- TRUE
  tr$steps[[3]]$limit <- "private text"
  tr$steps[[3]]$after_step <- 55L
  saved <- hr_trace_read(as_json(tr))
  tab <- hr_trace_targets(saved, c(ask = 4))
  expect_identical(tab$cut_off, c(TRUE, TRUE, FALSE))
  expect_identical(tab$status, c("unknown", "unknown", "ok"))
  expect_identical(tab$excess, c(NA_integer_, NA_integer_, 1L))
  expect_true(all(is.na(tab$limit)))
  expect_true(all(is.na(tab$after_step)))
})

test_that("a refused loop step never gets a reply from extra fields in a saved record", {
  tr <- hr_trace(governor = hr_governor(max_steps = 1L))
  invisible(hr_governor_tick(tr))
  invisible(hr_governor_tick(tr))
  tr$refusals[[1]] <- c(tr$refusals[[1]], list(step = 7L, cached = TRUE, ok = TRUE,
                                              tokens = list(output = 8L, provenance = "reported"),
                                              finish_reason = "length"))
  tab <- hr_trace_targets(hr_trace_read(as_json(tr)), c(step = 2))
  expect_identical(tab$limit, "steps")
  expect_identical(tab$status, "refused")
  expect_identical(tab$after_step, 0L)
  expect_true(all(is.na(tab[c("step", "tokens_out", "excess", "cached", "cut_off", "provenance")])))
  bad <- rawToChar(as.raw(0xff))
  Encoding(bad) <- "bytes"
  expect_error(hr_trace_targets(tr, setNames(2, bad)), class = "gr_bad_setting")
})

test_that("recognized patterns are masked in both labels and matches after selection", {
  old <- hr_options("mask_secrets")
  on.exit(hr_options(mask_secrets = old), add = TRUE)
  hr_options(mask_secrets = TRUE)
  tr <- hr_trace()
  key <- paste0("sk-", strrep("x", 24L))
  tr$steps <- list(list(step = 1L, label = paste0(key, ".read"), ok = TRUE,
                        tokens = list(output = 9L)))
  tab <- hr_trace_targets(tr, setNames(5, key))
  expect_identical(tab$label, "<masked>.read")
  expect_identical(tab$matched, "<masked>")
  expect_identical(tab$excess, 4L)
  expect_false(any(grepl(key, capture.output(print(tab)), fixed = TRUE)))
})
