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

# A coding run asked to stop during its first request, by `how`.
stopped_agent <- function(how) {
  n <- 0L
  watch <- tempfile("watch-")
  run <- tempfile("run-")
  cl <- ag_hook_client(ag_fix_script(), function(i) {
    n <<- i
    if (i == 1L) hr_request_stop(if (identical(how, "watch")) watch else run)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "stop")
  ev <- list()
  res <- hr_watch(ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = run),
                  listener = function(e) ev[[length(ev) + 1L]] <<- e, dir = watch)
  # The script goes on where it was, as a model that was resumed would.
  list(res = res, n = n, events = ev, client = cl)
}

test_that("a coding run stops with its checkpoint and spend, and resumes", {
  skip_if_no_agent()
  for (how in c("watch", "run")) {
    got <- stopped_agent(how)
    expect_identical(got$res$status, "stopped", info = how)
    expect_identical(got$n, 1L, info = how)
    expect_true(file.exists(file.path(got$res$run_dir, "result.json")), info = how)
    labels <- vapply(got$events, function(e) paste(e$event, e$label), "")
    # The tool is reported as it starts and once it has run.
    expect_true(all(c("start tool view", "end event.tool") %in% labels), info = how)
    again <- ag_resume(got$res$run_dir, got$client)
    expect_identical(again$status, "passed", info = how)
  }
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
