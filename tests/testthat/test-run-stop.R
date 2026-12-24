# test-run-stop.R: a run asked to stop finishes the request in hand, keeps
# what it has, and is never reported as finished.

stop_docs <- function() stats::setNames(
  sprintf("Company %s. Revenue was %d million euros in 2023.", c("A", "B", "C"), 11:13),
  c("a", "b", "c"))

test_that("a corpus keeps what it has read, and the same call reads the rest", {
  dir <- withr::local_tempdir()
  store <- withr::local_tempdir()
  asked <- 0L
  cl <- hr_mock_client(function(m, p) {
    asked <<- asked + 1L
    if (asked == 1L) hr_request_stop(dir)
    "11 million"
  })
  read <- function(client) gr_read_many(stop_docs(), "What was revenue?", "fast", client = client,
                                        store = store)
  ev <- list()
  expect_warning(got <- hr_watch(read(cl), listener = function(e) ev[[length(ev) + 1L]] <<- e,
                                 dir = dir), class = "gr_corpus_stopped")
  expect_identical(asked, 1L)
  expect_identical(got$summary$status, c("ok", "skipped", "skipped"))
  expect_match(got$summary$error[2], "asked to stop")
  expect_true(got$trace$budget_stop)
  expect_identical(got$trace$stop_reason, "stopped")
  expect_identical(sum(vapply(ev, function(e) e$event == "stop", NA)), 1L)
  # The request to stop is spent, so the next run goes on from the store.
  expect_false(file.exists(file.path(dir, "STOP")))
  rest <- hr_watch(read(cl), dir = dir)
  expect_identical(rest$summary$status, c("restored", "ok", "ok"))
})

test_that("a document stopped part-way is not a result and is not stored", {
  dir <- withr::local_tempdir()
  store <- withr::local_tempdir()
  long <- paste(rep("Revenue was 11 million euros in 2023. Costs were lower.", 60), collapse = " ")
  cl <- hr_mock_client(function(m, p) {
    hr_request_stop(dir)
    "11 million"
  })
  got <- suppressWarnings(hr_watch(
    gr_read_many(c(long, "Another text about costs."), "What was revenue?",
                 gr_recipe("two", segment = list(method = "sentence", max_tokens = 200),
                           read = list(reader = "map_reduce")), client = cl, store = store),
    dir = dir))
  expect_identical(got$summary$status, c("failed", "skipped"))
  expect_match(got$summary$error[1], "asked to stop")
  expect_identical(got$trace$calls, 1L)
  expect_length(list.files(store, recursive = TRUE), 0L)
})

test_that("a request after the stop is refused and named", {
  dir <- withr::local_tempdir()
  tr <- hr_trace()
  expect_false(hr_stop_requested())
  res <- hr_watch({
    hr_request_stop(dir)
    expect_true(hr_stop_requested())
    hr_call(hr_mock_client(function(m, p) "x"), "Q?", trace = tr)
  }, dir = dir)
  expect_false(res$ok)
  expect_match(res$error, "asked to stop")
  expect_identical(tr$refusals[[1]]$limit, "stopped")
  expect_identical(tr$calls, 0L)
  expect_error(hr_request_stop(file.path(dir, "none")), class = "gr_bad_setting")
})

test_that("a question for the approver is reported before it is answered", {
  order <- character(0)
  policy <- ag_policy(automated = FALSE)
  hr_watch(harnessr:::ag_policy_ask(policy, list(name = "bash", arguments = "{}"),
                                    list(network = "It uses the network."),
                                    function(call, reason) {
                                      order <<- c(order, "answered")
                                      TRUE
                                    }),
           listener = function(e) if (e$event == "ask") order <<- c(order, e$note))
  expect_identical(order, c("It uses the network.", "answered"))
})

test_that("a watch takes away its own request to stop and no other folder's", {
  root <- withr::local_tempdir()
  a <- file.path(root, "job[ab]")
  b <- file.path(root, "joba")
  dir.create(a)
  dir.create(b)
  hr_request_stop(b)
  hr_watch(hr_request_stop(a), dir = a)
  expect_true(file.exists(file.path(b, "STOP")))
  expect_false(file.exists(file.path(a, "STOP")))
})

test_that("a stop asked for inside an inner watch holds for the outer one", {
  dir <- withr::local_tempdir()
  other <- withr::local_tempdir()
  hr_watch({
    hr_watch(hr_request_stop(other), dir = other)
    expect_false(file.exists(file.path(other, "STOP")))
    hr_watch(hr_request_stop(dir), dir = dir)
    expect_true(hr_stop_requested())
  }, dir = dir)
  expect_false(file.exists(file.path(dir, "STOP")))
})
