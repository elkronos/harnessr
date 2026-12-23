# test-screen-resolve.R: unclear records settled by rule or by a second model,
# and screening that stops by rule. Offline: every reply is scripted.

sr_reply <- function(decision, reason = "Said so.") {
  sprintf('{"decision":"%s","reason":"%s","criterion":%s,"quote":null}', decision, reason,
          if (decision == "exclude") '"Not randomised"' else "null")
}
sr_files <- function(n, env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  f <- file.path(dir, sprintf("s%03d.txt", seq_len(n)))
  for (i in seq_len(n)) writeLines(sprintf("Study number %d compared two groups of adults.", i), f[i])
  f
}
# Replies by study number and how many times that study was asked about.
sr_client <- function(fun) {
  asked <- new.env()
  hr_mock_client(function(messages, params) {
    txt <- paste(unlist(messages), collapse = " ")
    id <- sub(".*Study number ([0-9]+).*", "\\1", txt)
    k <- (if (is.null(asked[[id]])) 0L else asked[[id]]) + 1L
    assign(id, k, envir = asked)
    fun(as.integer(id), k, params$model)
  })
}
sr_screen <- function(f, client, ...) {
  suppressMessages(gr_screen(f, question = "Does it work?", include = "Randomised",
                             exclude = "Not randomised", client = client, ...))
}
# 1 is clear; 2 comes back include twice, 3 exclude twice, 4 splits.
sr_draws <- function(id, k, model) {
  if (k == 1L) return(sr_reply(if (id == 1L) "include" else "unclear"))
  sr_reply(switch(id, "include", "include", "exclude", if (k == 2L) "include" else "exclude"))
}

test_that("by default an unclear record waits for a person, and nothing is asked twice", {
  f <- sr_files(4)
  cl <- sr_client(sr_draws)
  s <- sr_screen(f, cl)
  expect_identical(s$table$decision, c("include", "unclear", "unclear", "unclear"))
  expect_length(cl$calls(), 4L)
  expect_null(s$second_look)
  expect_null(s$stopping)
  expect_null(s$table[["resolved_by"]])
})

test_that("redraw settles only the records two fresh draws agree on, and says a rule did", {
  f <- sr_files(4)
  cl <- sr_client(sr_draws)
  outer <- hr_trace()
  s <- sr_screen(f, cl, unclear = "redraw", trace = outer)
  expect_identical(s$table$decision, c("include", "include", "exclude", "unclear"))
  expect_identical(s$table$screener_decision, c("include", "unclear", "unclear", "unclear"))
  expect_identical(s$table$resolved_kind, c(NA, "rule", "rule", NA))
  expect_length(cl$calls(), 4L + 2L * 3L)
  expect_identical(s$second_look$tried, 3L)
  expect_identical(s$second_look$settled, 2L)
  expect_identical(basename(s$included), c("s001.txt", "s002.txt"))
  expect_identical(basename(s$deferred), "s004.txt")
  # Its calls are in the run's own trace and in the caller's, once each.
  expect_identical(as.integer(s$trace$calls), 10L)
  expect_identical(as.integer(outer$calls), 10L)
  fl <- gr_flow(s)
  expect_identical(as.integer(fl$n[trimws(fl$stage) == "resolved by a rule"]), 2L)
  expect_identical(as.integer(fl$n[trimws(fl$stage) == "resolved by a person"]), 0L)

  # A calibration scores what the run decided without a person.
  ref <- data.frame(document = basename(f), human_decision = c("include", "include", "exclude", "include"))
  cal <- suppressWarnings(suppressMessages(gr_calibrate(s, ref)))
  one <- suppressWarnings(suppressMessages(gr_calibrate(sr_screen(f, sr_client(sr_draws)), ref)))
  expect_false(identical(cal$table, one$table) && identical(cal$agreement, one$agreement))
})

test_that("a cache does not answer a redraw with the first look, nor a benchmark's draws", {
  f <- sr_files(2)
  cl <- sr_client(function(id, k, model) sr_reply(if (k == 1L) "unclear" else "include"))
  s <- sr_screen(f, hr_cache_client(cl, hr_cache(withr::local_tempdir())), unclear = "redraw")
  expect_identical(s$table$decision, c("include", "include"))
  expect_length(cl$calls(), 6L)
})

test_that("a second model is asked once about each unclear record, and named", {
  f <- sr_files(3)
  first <- sr_client(function(id, k, model) sr_reply(if (id == 1L) "include" else "unclear"))
  other <- sr_client(function(id, k, model) sr_reply(if (id == 2L) "exclude" else "unclear"))
  s <- sr_screen(f, first, unclear = "second_model", model = "gpt-4o-mini",
                 second_model = list(model = "gpt-4o", client = other))
  expect_identical(s$table$decision, c("include", "exclude", "unclear"))
  expect_identical(s$table$resolved_by[2], "gpt-4o")
  expect_identical(s$table$resolved_kind[2], "model")
  expect_length(first$calls(), 3L)
  expect_length(other$calls(), 2L)
  expect_true(all(vapply(other$calls(), function(x) identical(x$params$model, "gpt-4o"), NA)))

  expect_error(sr_screen(f, first, unclear = "second_model"), "needs `second_model`",
               class = "gr_bad_setting")
  expect_error(sr_screen(f, first, second_model = list(model = "m")), class = "gr_bad_setting")
})

test_that("a second look is held to what the first left of the run's limits", {
  f <- sr_files(4)
  cl <- sr_client(function(id, k, model) sr_reply("unclear"))
  expect_warning(s <- sr_screen(f, cl, unclear = "redraw", max_total_calls = 4),
                 class = "gr_second_look_skipped")
  expect_length(cl$calls(), 4L)
  expect_identical(s$second_look$tried, 0L)
  expect_identical(s$table$decision, rep("unclear", 4))
})

test_that("a second look that fails leaves the record with a person", {
  f <- sr_files(2)
  cl <- sr_client(function(id, k, model) if (k == 1L) sr_reply("unclear") else "not JSON")
  s <- suppressWarnings(sr_screen(f, cl, unclear = "redraw"))
  expect_identical(s$table$decision, c("unclear", "unclear"))
  expect_identical(s$second_look$settled, 0L)
})

test_that("stop_rule = \"act\" stops where gr_stop_test() says it may, and not before", {
  n <- 60L
  f <- sr_files(n)
  rel <- function(id) id <= 10L
  cl <- sr_client(function(id, k, model) sr_reply(if (rel(id)) "include" else "exclude"))
  at <- gr_stop_test(rel(seq_len(n)), target = 0.8, alpha = 0.1)$stop_at
  expect_true(at < n)
  s <- sr_screen(f, cl, stop_rule = "act", stop_target = 0.8, stop_alpha = 0.1)
  expect_length(cl$calls(), at)
  expect_identical(s$table$status, rep(c("ok", "skipped"), c(at, n - at)))
  expect_match(s$table$error[n], "^not screened: the stopping rule held after")
  expect_true(all(is.na(s$table$decision[(at + 1):n])))
  expect_identical(s$stopping$not_screened, n - at)
  expect_output(print(s), "not screened: the stopping rule held first")
  fl <- gr_flow(s)
  get <- function(what) as.integer(fl$n[trimws(fl$stage) == what])
  expect_identical(get("not screened"), n - at)
  expect_identical(get("could not be read"), 0L)

  # An unclear record counts as relevant, so it never brings the stop nearer.
  cl2 <- sr_client(function(id, k, model) sr_reply(if (rel(id)) "include" else "unclear"))
  s2 <- sr_screen(f, cl2, stop_rule = "act", stop_target = 0.8, stop_alpha = 0.1)
  all_kept <- gr_stop_test(rep(1, n), target = 0.8, alpha = 0.1)$stop_at
  expect_length(cl2$calls(), if (is.na(all_kept)) n else all_kept)
  expect_gt(length(cl2$calls()), at)
  expect_error(sr_screen(f, cl, stop_rule = "act", stop_target = 1), class = "gr_bad_setting")
})
