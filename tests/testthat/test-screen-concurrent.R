# test-screen-concurrent.R: gr_screen(concurrent = ), which sends several
# documents' requests at once and records the replies in order.

# What a run recorded, without the times.
steps_of <- function(s) {
  d <- as.data.frame(s$trace)
  d[setdiff(names(d), c("seconds", "started_utc", "ended_utc"))]
}

test_that("the table, trace and requests are those of one document at a time", {
  skip_if_no_future()
  recs <- abstract_records(9, untitled_twins = TRUE)
  one <- abstract_screener(); many <- abstract_screener()
  a <- quiet(screen_abstracts(recs, one))
  b <- quiet(screen_abstracts(recs, many, concurrent = 2))
  expect_equal(a$table, b$table)
  expect_equal(steps_of(a), steps_of(b))
  expect_identical(lapply(one$calls(), `[[`, "messages"), lapply(many$calls(), `[[`, "messages"))
  expect_identical(a$trace$calls, b$trace$calls)
})

test_that("copies of a document are read once, whether or not they share a group", {
  skip_if_no_future()
  f <- vapply(c("one", "two", "one", "three", "two"), function(w) {
    p <- tempfile(fileext = ".txt")
    writeLines(sprintf("Study %s randomised adults to two groups.", w), p)
    p
  }, "", USE.NAMES = FALSE)
  run <- function(...) quiet(gr_screen(f, question = "Q?", include = "A trial",
                                       client = abstract_screener(), ...))
  a <- run(); b <- run(concurrent = 2)
  expect_equal(a$table, b$table)
  expect_identical(b$trace$calls, 3L)

  # One whose copy is in the store, met in the same group, is not read either.
  store <- withr::local_tempdir()
  quiet(gr_screen(f[1], question = "Q?", include = "A trial", store = store,
                  client = cl <- abstract_screener()))
  d <- quiet(gr_screen(f, question = "Q?", include = "A trial", store = store, client = cl,
                       concurrent = 2))
  expect_identical(d$trace$calls, 2L)
  expect_identical(d$table$duplicate_of, a$table$duplicate_of)
})

test_that("a group never passes a ceiling, and what is left is skipped", {
  skip_if_no_future()
  recs <- abstract_records(12)
  a <- quiet(screen_abstracts(recs, max_total_calls = 5))
  b <- quiet(screen_abstracts(recs, max_total_calls = 5, concurrent = 2))
  expect_identical(b$trace$calls, 5L)
  expect_equal(a$table, b$table)

  hr_register_model("priced-concurrent", context_window = 1e5, max_output = 4000,
                    input_usd = 10, output_usd = 100)
  priced <- function(usd, ...) quiet(screen_abstracts(recs, model = "priced-concurrent",
                                                      max_total_usd = usd, ...))
  a <- priced(0.02)
  b <- priced(0.02, concurrent = 2)
  expect_true(any(a$table$status == "skipped"))
  expect_equal(a$table, b$table)
  expect_equal(a$trace$spent_usd, b$trace$spent_usd)
  # With room for some groups and not for all of it, the ceiling still holds
  # to the document that reaches it.
  a <- priced(0.4)
  b <- priced(0.4, concurrent = 2)
  expect_equal(a$table, b$table)
  expect_equal(a$trace$spent_usd, b$trace$spent_usd)
})

test_that("a governor's limit covers the group, and is not the limit of each document", {
  skip_if_no_future()
  recs <- abstract_records(8)
  tr <- hr_trace(governor = hr_governor(max_calls = 6))
  b <- quiet(screen_abstracts(recs, trace = tr, concurrent = 2))
  expect_identical(tr$calls, 6L)
  expect_identical(sum(b$table$status == "ok"), 6L)

  # A limit per document is not shared out over the group.
  withr::defer(hr_options(max_calls = old))
  old <- hr_options("max_calls")
  hr_options(max_calls = 1)
  b <- quiet(screen_abstracts(recs, concurrent = 2))
  expect_true(all(b$table$status == "ok"))
})

test_that("each draw is asked for, and a store is filled and used as before", {
  skip_if_no_future()
  recs <- abstract_records(5)
  b <- quiet(screen_abstracts(recs, samples = 2, concurrent = 2))
  expect_identical(b$trace$calls, 10L)
  expect_identical(b$table$sample_decisions[1], "include, include")

  store <- withr::local_tempdir()
  cl <- abstract_screener()
  quiet(screen_abstracts(recs, cl, store = store, concurrent = 2))
  again <- quiet(screen_abstracts(recs, cl, store = store, concurrent = 2))
  expect_true(all(again$table$status == "restored"))
  expect_identical(again$trace$calls, 0L)
})

test_that("a run that ends before it takes a group's answers still counts them", {
  skip_if_no_future()
  f <- vapply(1:4, function(i) {
    p <- tempfile(fileext = ".txt")
    writeLines(sprintf("Study %d randomised adults to two groups.", i), p)
    p
  }, "")
  f[2] <- tempfile("missing", fileext = ".txt")
  tr <- hr_trace()
  expect_error(quiet(gr_screen(f, question = "Q?", include = "A trial", trace = tr, concurrent = 2,
                               on_error = "stop", client = abstract_screener())))
  expect_identical(tr$calls, 3L)
})

test_that("a group that ends early leaves the count of what it sent with the run", {
  skip_if_no_future()
  tr <- hr_trace()
  local_mocked_bindings(gr_lapply = function(x, fn, trace, ...) {
    fn(x[[1]], trace)
    stop("a worker died")
  }, .package = "harnessr")
  expect_error(quiet(screen_abstracts(abstract_records(4), trace = tr, concurrent = 2,
                                      on_error = "stop")), "a worker died")
  expect_identical(tr$calls, 1L)

  # Told to go on, it reads the group and the rest one at a time.
  tr <- hr_trace()
  expect_warning(s <- suppressMessages(screen_abstracts(abstract_records(30), trace = tr,
                                                        concurrent = 2)),
                 "a worker died", class = "gr_group_lost")
  expect_true(all(s$table$status == "ok"))
  expect_identical(tr$calls, 31L)
  # The lost request counts against the limits.
  for (cap in c(1, 3)) {
    s <- quiet(screen_abstracts(abstract_records(4), max_total_calls = cap, concurrent = 2))
    expect_lte(s$trace$calls, cap)
  }
  tr <- hr_trace(governor = hr_governor(max_calls = 3))
  quiet(screen_abstracts(abstract_records(4), trace = tr, concurrent = 2))
  expect_identical(tr$calls, 3L)
})

test_that("without the packages that run workers it says so and screens one at a time", {
  local_mocked_bindings(can_read_ahead = function(concurrent) {
    gr_warn("no workers", class = "gr_parallel_unavailable")
    1L
  }, .package = "harnessr")
  expect_warning(s <- suppressMessages(screen_abstracts(abstract_records(3), concurrent = 2)),
                 class = "gr_parallel_unavailable")
  expect_identical(s$trace$calls, 3L)
})

test_that("a reply that cannot be read fails its own document only", {
  skip_if_no_future()
  half <- hr_mock_client(function(m, p) {
    if (grepl("number 3 ", m[[length(m)]]$content)) "not json" else
      '{"decision":"include","reason":"r","criterion":"A trial","quote":null}'
  })
  b <- quiet(screen_abstracts(abstract_records(5), half, concurrent = 2))
  expect_identical(b$table$status, c("ok", "ok", "failed", "ok", "ok"))
})

test_that("settings that cannot work are refused", {
  recs <- abstract_records(2)
  for (v in list(0, 33, 1.5, NA, "2", c(1, 2))) {
    expect_error(screen_abstracts(recs, concurrent = v), class = "gr_bad_setting")
  }
  expect_error(screen_abstracts(recs, concurrent = 2, stop_rule = "act"), class = "gr_bad_setting")
})

test_that("copies of a text whose read failed do not take a group past a limit", {
  skip_if_no_future()
  f <- vapply(c(rep("one", 4), "two", "three", "four", "five"), function(w) {
    p <- tempfile(fileext = ".txt")
    writeLines(sprintf("Study %s randomised adults to two groups.", w), p)
    p
  }, "", USE.NAMES = FALSE)
  failing <- function(price = NULL) {
    cl <- hr_mock_client(function(m, p) {
      if (grepl("Study one", m[[length(m)]]$content)) stop("HTTP 500")
      '{"decision":"include","reason":"r","criterion":"A trial","quote":null}'
    })
    if (!is.null(price)) cl$model <- price
    cl
  }
  run <- function(...) {
    suppressMessages(gr_screen(f, question = "Q?", include = "A trial", concurrent = 2, ...))
  }
  classes <- character(0)
  s <- withCallingHandlers(run(client = failing(), max_total_calls = 5), warning = function(w) {
    classes <<- c(classes, class(w))
    invokeRestart("muffleWarning")
  })
  expect_identical(s$trace$calls, 5L)
  expect_true("gr_corpus_call_cap" %in% classes)
  expect_identical(s$table$status, c("failed", rep("skipped", 3), rep("ok", 4)))

  tr <- hr_trace(governor = hr_governor(max_calls = 5))
  s <- suppressWarnings(run(client = failing(), trace = tr))
  expect_identical(tr$calls, 5L)
  expect_identical(sum(s$table$status == "ok"), 4L)

  # With room for one more, one more copy is tried and the next is not.
  s <- suppressWarnings(run(client = failing(), max_total_calls = 6))
  expect_identical(s$trace$calls, 6L)

  # A copy of a text that was read costs nothing and is still a duplicate.
  g <- f[c(5, 5, 6, 7, 8)]
  s <- suppressWarnings(suppressMessages(
    gr_screen(g, question = "Q?", include = "A trial", concurrent = 2, client = failing(),
              max_total_calls = 4)))
  expect_identical(s$table$status, c("ok", "duplicate", "ok", "ok", "ok"))
})

test_that("the dollars of a group's waiting answers count when a copy is read", {
  skip_if_no_future()
  hr_register_model("priced-waiting", context_window = 1e5, max_output = 200, input_usd = 1,
                    output_usd = 10000)
  f <- vapply(c(rep("one", 6), "two", "three", "four", "five"), function(w) {
    p <- tempfile(fileext = ".txt")
    writeLines(sprintf("Study %s randomised adults to two groups.", w), p)
    p
  }, "", USE.NAMES = FALSE)
  cl <- hr_mock_client(function(m, p) {
    txt <- if (grepl("Study one", m[[length(m)]]$content)) "not json" else
      '{"decision":"include","reason":"r","criterion":"A trial","quote":null}'
    harnessr:::gr_result(TRUE, txt, usage = list(input = 100L, output = as.integer(p$max_output)))
  })
  cl$model <- "priced-waiting"
  run <- function(...) {
    suppressWarnings(quiet(gr_screen(f, question = "Q?", include = "A trial", client = cl,
                                     model = "priced-waiting", concurrent = 2, ...)))
  }
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 11))
  run(trace = tr, max_total_usd = Inf)
  expect_lte(tr$spent_usd, 11)
  # The document that reaches `max_total_usd` is the last, as one at a time.
  expect_lte(run(max_total_usd = 11)$trace$spent_usd, 13)
})

test_that("a document that stops the run leaves the answers of its group saved", {
  f <- vapply(1:6, function(i) {
    p <- tempfile(fileext = ".txt")
    writeLines(if (i == 2L) character(0) else sprintf("Study %d randomised adults to two groups.", i), p)
    p
  }, "")
  withr::defer(unlink(f, expand = FALSE))
  store <- withr::local_tempdir()
  # The group's requests in this process, so that no worker is needed.
  local_mocked_bindings(can_read_ahead = function(concurrent) concurrent, .package = "harnessr",
                        gr_lapply = function(x, fn, ..., trace = NULL) lapply(x, fn, trace = trace))
  tr <- hr_trace()
  run <- function(files, client, ...) quiet(gr_screen(files, question = "Q?", include = "A trial", client = client,
                                                      store = store, on_error = "stop", ...))
  first <- abstract_screener()
  err <- tryCatch(run(f, first, concurrent = 2, trace = tr), error = function(e) e)
  alone <- tryCatch(quiet(gr_screen(f[2], question = "Q?", include = "A trial", client = first,
                                    on_error = "stop")), error = function(e) e)
  expect_s3_class(err, "error")
  expect_identical(conditionMessage(err), conditionMessage(alone))
  sent <- length(first$calls())
  expect_gt(sent, 1L)
  expect_identical(tr$calls, sent)
  # Every document it was paid for is there.
  before <- length(first$calls())
  got <- run(f[-2], first, concurrent = 2)
  expect_identical(sent, 5L)
  expect_identical(length(first$calls()), before)
  expect_true(all(got$table$status %in% c("ok", "restored")))
})

test_that("what a failed segmentation cost counts against the run's ceilings", {
  # Every segmentation fails, so no group is sent and no worker is needed.
  local_mocked_bindings(can_read_ahead = function(concurrent) concurrent, .package = "harnessr")
  hr_register_model("priced-segmenter", context_window = 1e5, max_output = 200, input_usd = 1,
                    output_usd = 10)
  state <- harnessr:::gr_state
  old <- state$segmenters
  hr_register("segmenter", "pays-then-fails", function(doc, spec, client, trace) {
    hr_call(client, list(list(role = "user", content = "Where to cut?")),
            model = "priced-segmenter", trace = trace, label = "segment.cut")
    stop("the segmenter failed")
  }, cost = "llm")
  withr::defer(state$segmenters <- old)
  f <- vapply(1:12, function(i) {
    p <- tempfile(fileext = ".txt")
    writeLines(sprintf("Study %d randomised adults to two groups.", i), p)
    p
  }, "")
  cl <- hr_mock_client(function(m, p) {
    harnessr:::gr_result(TRUE, "here", usage = list(input = 100L, output = 100L))
  })
  cl$model <- "priced-segmenter"
  rec <- gr_recipe("pays", segment = gr_segment_spec("pays-then-fails"))
  run <- function(...) {
    suppressWarnings(quiet(gr_screen(f, question = "Q?", include = "A trial", client = cl,
                                     recipe = rec, ...)))
  }
  # 0.0011 US dollars a request: the second one passes the ceiling.
  one <- run(max_total_usd = 0.0015)
  expect_identical(one$trace$calls, 2L)
  many <- run(max_total_usd = 0.0015, concurrent = 2)
  expect_identical(many$trace$calls, 2L)
  expect_true(all(many$table$status == "skipped"))
  # The group shares what is left of a call ceiling, too.
  expect_identical(run(max_total_calls = 3, concurrent = 2)$trace$calls, 3L)
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.0045))
  run(max_total_usd = Inf, concurrent = 2, trace = tr)
  expect_lte(tr$spent_usd, 0.0045)
  # With room for all of it, the cost of both tries is counted and no more.
  all <- run(max_total_usd = 1, concurrent = 2)
  expect_identical(all$trace$calls, 24L)
  expect_true(all(all$table$status == "failed"))
})
