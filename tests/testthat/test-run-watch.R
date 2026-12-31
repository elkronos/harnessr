# test-run-watch.R: hr_watch() reports a run as it goes on and changes nothing
# about it.

watch_mock <- function(reply = "12.1 million", ...) hr_mock_client(function(m, p) reply, ...)

# What two runs of the same code must share: the steps without their times.
timeless <- function(tr) lapply(tr$steps, function(s) {
  s[setdiff(names(s), c("at", "started_utc", "ended_utc", "seconds"))]
})
kinds <- function(ev) vapply(ev, function(e) e$event, "")

test_that("a watched read gives the result and trace of an unwatched one", {
  read <- function() answer_document(gr_example(), "What was revenue?", "thorough",
                                     client = watch_mock())
  # Once before, so both take the text from the ingestion cache.
  read()
  plain <- read()
  ev <- list()
  got <- hr_watch(read(), listener = function(e) ev[[length(ev) + 1L]] <<- e)
  expect_identical(got$answer, plain$answer)
  expect_identical(got$notes, plain$notes)
  expect_identical(timeless(got$trace), timeless(plain$trace))
  expect_identical(kinds(ev)[c(1, length(ev))], c("run_start", "run_end"))
  expect_true(ev[[length(ev)]]$ok)
  expect_identical(vapply(ev, function(e) e$seq, 1L), seq_along(ev))
  # Every request is reported as it starts and as it ends.
  ends <- Filter(function(e) e$event == "end", ev)
  expect_length(ends, got$trace$calls)
  expect_identical(sum(kinds(ev) == "start"), length(ends))
  expect_identical(ev[[length(ev)]]$calls, got$trace$calls)
})

test_that("the cost so far is the trace's, and an unpriced request is counted apart", {
  on.exit(hr_register_model("watch-priced", input_usd = NULL, output_usd = NULL), add = TRUE)
  hr_register_model("watch-priced", context_window = 10000, max_output = 1000,
                    input_usd = 2, output_usd = 4)
  ev <- list()
  tr <- hr_trace()
  suppressWarnings(hr_watch({
    hr_call(watch_mock(), "One?", model = "watch-priced", trace = tr)
    hr_call(watch_mock(), "Two?", model = "watch-priced", trace = tr)
    hr_call(watch_mock(), "Three?", model = "watch-unpriced", trace = tr)
  }, listener = function(e) ev[[length(ev) + 1L]] <<- e))
  ends <- Filter(function(e) e$event == "end", ev)
  expect_gt(ends[[1]]$usd, 0)
  expect_equal(ends[[2]]$usd_total, tr$spent_usd)
  expect_null(ends[[3]]$usd)
  expect_identical(ends[[3]]$usd_unknown, 1L)
})

test_that("an error in the listener is recorded, and the run and its random numbers go on", {
  dir <- withr::local_tempdir()
  set.seed(1)
  want <- stats::runif(1)
  set.seed(1)
  expect_warning(
    out <- hr_watch({
      hr_call(watch_mock(), "Q?", trace = hr_trace())
      stats::runif(1)
    }, listener = function(e) {
      stats::runif(3)
      stop("the screen went away")
    }, dir = dir),
    class = "hr_listener_error")
  expect_identical(out, want)
  lines <- lapply(readLines(file.path(dir, "progress.jsonl")), jsonlite::fromJSON)
  bad <- Filter(function(e) e$event == "listener_error", lines)
  expect_match(bad[[1]]$note, "the screen went away")
  expect_true("run_end" %in% kinds(lines))
})

test_that("requests and warnings of the listener stay out of the run", {
  n <- 0L
  tr <- hr_trace()
  expect_silent(hr_watch(hr_call(watch_mock(), "Q?", trace = tr), listener = function(e) {
    n <<- n + 1L
    hr_call(watch_mock(), "From the listener?", trace = hr_trace())
    warning("noise")
  }))
  expect_identical(n, 4L)
  expect_identical(tr$calls, 1L)
})

test_that("the file can be read while the run goes on", {
  dir <- file.path(withr::local_tempdir(), "new")
  during <- NULL
  cl <- hr_mock_client(function(m, p) {
    during <<- readLines(file.path(dir, "progress.jsonl"))
    "ok"
  })
  hr_watch(hr_call(cl, "Q?", trace = hr_trace(), label = "ask"), dir = dir)
  expect_length(during, 2L)
  expect_identical(jsonlite::fromJSON(during[2])[c("event", "label")],
                   list(event = "start", label = "ask"))
})

test_that("no event holds a credential, a prompt or a reply", {
  key <- "local-credential-value-12345"
  withr::local_envvar(OPENAI_API_KEY = key)
  dir <- withr::local_tempdir()
  seen <- character(0)
  cl <- hr_mock_client(function(m, p) gr_result(FALSE, error = paste("refused key", key)))
  tr <- hr_trace()
  hr_watch({
    hr_call(cl, "the private prompt", trace = tr)
    hr_trace_event(tr, "tool", name = "bash", call_id = "c1", status = "ok",
                   observation = "the private output")
    hr_progress("note", paste0(strrep("x", 290), key))
  }, listener = function(e) seen <<- c(seen, unlist(e)), dir = dir)
  all <- c(seen, readLines(file.path(dir, "progress.jsonl")))
  expect_false(any(grepl("local-cred|private", all)))
  expect_true(any(grepl("<masked>", all, fixed = TRUE)))
})

test_that("a failed run says so and its error is the caller's", {
  ev <- list()
  expect_error(hr_watch(stop("broken"), listener = function(e) ev[[length(ev) + 1L]] <<- e),
               "broken")
  last <- ev[[length(ev)]]
  expect_identical(last$event, "run_end")
  expect_false(last$ok)
  expect_identical(last$note, "broken")
  # Nothing is left in force.
  expect_null(harnessr:::hr_state$watches)
  expect_silent(hr_progress("after"))
})

test_that("a watch inside a watch reports to both", {
  a <- b <- 0L
  hr_watch(hr_watch(hr_progress("x"), listener = function(e) b <<- b + 1L),
           listener = function(e) a <<- a + 1L)
  expect_identical(c(a, b), c(3L, 3L))
})

test_that("steps recorded in a worker are reported when they come back", {
  tr <- hr_trace()
  child <- hr_trace()
  hr_call(watch_mock(), "Q?", trace = child, label = "in.worker")
  ev <- list()
  hr_watch(harnessr:::batch_collect(list(list(value = 1, trace = child, pid = -1L)), tr, list()),
           listener = function(e) ev[[length(ev) + 1L]] <<- e)
  expect_identical(vapply(ev, function(e) e$label, ""), c("run", "in.worker", "run"))
  expect_identical(tr$calls, 1L)
})

test_that("bad arguments are refused", {
  expect_error(hr_watch(1), class = "gr_bad_setting")
  expect_error(hr_watch(1, listener = "x"), class = "gr_bad_setting")
  expect_error(hr_watch(1, dir = c("a", "b")), class = "gr_bad_setting")
  expect_error(hr_progress(""), class = "gr_bad_setting")
})

test_that("the progress file is UTF-8 in a C locale", {
  dir <- withr::local_tempdir()
  withr::local_locale(c(LC_CTYPE = "C"))
  skip_if(isTRUE(l10n_info()[["UTF-8"]]), "a C locale could not be set")
  label <- "Z\u00fcr"
  hr_watch(hr_progress(label), dir = dir)
  lines <- readLines(file.path(dir, "progress.jsonl"), encoding = "UTF-8")
  expect_length(lines, 3L)
  got <- jsonlite::fromJSON(lines[2])$label
  expect_identical(charToRaw(enc2utf8(got)), charToRaw(enc2utf8(label)))
  expect_false(any(grepl("<U+", lines, fixed = TRUE)))
})

test_that("a run's first event is a line of its own after one a crash cut off", {
  dir <- withr::local_tempdir()
  f <- file.path(dir, "progress.jsonl")
  writeBin(charToRaw('{"seq":1,"event":"run_start"}\n{"seq":2,"event":"st'), f)
  hr_watch(hr_progress("x"), dir = dir)
  lines <- readLines(f)
  expect_length(lines, 5L)
  expect_identical(jsonlite::fromJSON(lines[3])$event, "run_start")
  # A file that ends as it should gets no blank line.
  hr_watch(hr_progress("x"), dir = dir)
  lines <- readLines(f)
  expect_length(lines, 8L)
  expect_true(all(nzchar(lines)))
})

test_that("a run left with return() is not reported as failed", {
  ev <- list()
  keep <- function(e) ev[[length(ev) + 1L]] <<- e
  f <- function() {
    hr_watch({
      hr_progress("x")
      return(5)
    }, listener = keep)
    6
  }
  expect_identical(f(), 5)
  last <- ev[[length(ev)]]
  expect_identical(last$event, "run_end")
  expect_false(isFALSE(last[["ok"]]))
  expect_match(last$note, "return()", fixed = TRUE)
  # Left by a break in the caller's loop, the same.
  for (i in 1:2) hr_watch(break, listener = keep)
  expect_false(isFALSE(ev[[length(ev)]][["ok"]]))
  expect_identical(i, 1L)
})

test_that("a run left by an error, an interrupt or another jump is never reported as ok", {
  last <- NULL
  keep <- function(e) last <<- e
  cond <- function(cls) structure(class = c(cls, "condition"), list(message = "", call = NULL))
  try(hr_watch(stop("broken"), listener = keep), silent = TRUE)
  expect_identical(last$ok, FALSE)
  expect_identical(last$note, "broken")
  tryCatch(hr_watch(signalCondition(cond("interrupt")), listener = keep), interrupt = function(c) NULL)
  expect_identical(last$event, "run_end")
  expect_identical(last$ok, FALSE)
  expect_identical(last$note, "interrupted")
  # Neither of these is known to be a failure or a success.
  tryCatch(hr_watch(signalCondition(cond("mine")), listener = keep), mine = function(c) NULL)
  expect_identical(last$event, "run_end")
  expect_false("ok" %in% names(last))
  withRestarts(hr_watch(invokeRestart("leave_it"), listener = keep), leave_it = function() NULL)
  expect_identical(last$event, "run_end")
  expect_false("ok" %in% names(last))
  # An error the run deals with itself is no failure.
  hr_watch(tryCatch(stop("handled"), error = function(e) 1), listener = keep)
  expect_true(last$ok)
  expect_null(last$note)
})

test_that("what an inner watch's listener does is not reported to the outer watch", {
  outer <- inner <- list()
  tr <- hr_trace()
  ask <- function(e) {
    inner[[length(inner) + 1L]] <<- e
    if (identical(e$label, "call")) hr_call(watch_mock(), "From the listener?", trace = hr_trace())
    if (identical(e$label, "call") && e$event == "end") stop("noise")
  }
  suppressWarnings(hr_watch(
    hr_watch({
      hr_call(watch_mock(), "Q?", trace = tr, label = "call")
      hr_progress("after")
    }, listener = ask),
    listener = function(e) outer[[length(outer) + 1L]] <<- e), classes = "hr_listener_error")
  expect_identical(vapply(outer, function(e) paste(e$event, e$label), ""),
                   c("run_start run", "start call", "end call", "note after", "run_end run"))
  expect_identical(outer[[length(outer)]]$calls, 1L)
  expect_identical(inner[[length(inner)]]$calls, 1L)
})

test_that("a watch a listener starts reports to its own listener", {
  seen <- 0L
  hr_watch(hr_progress("x"), listener = function(e) {
    if (identical(e$label, "x")) hr_watch(hr_progress("y"), listener = function(e) seen <<- seen + 1L)
  })
  expect_identical(seen, 3L)
})

test_that("an embeddings request is reported as it is sent and as it ends", {
  ev <- list()
  keep <- function(e) ev[[length(ev) + 1L]] <<- e
  said <- function() vapply(ev, function(e) paste(e$event, e$label), "")
  cl <- hr_backend_client(function(m, p) "x", embed = function(texts, params) {
    hr_progress("sending")
    matrix(1, nrow = length(texts), ncol = 2)
  })
  tr <- hr_trace()
  hr_watch(hr_embed(cl, c("watch a", "watch b"), trace = tr, batch_size = 1, cache = TRUE), listener = keep)
  one <- c("start embed.request", "note sending", "end embed.request")
  expect_identical(said()[2:7], c(one, one))
  expect_identical(ev[[2]]$run_id, tr$run_id)
  # Vectors from the cache are no request.
  ev <- list()
  hr_watch(hr_embed(cl, "watch a", trace = tr, cache = TRUE), listener = keep)
  expect_false(any(grepl("embed.request", said(), fixed = TRUE)))
  # One a limit refuses is not sent.
  ev <- list()
  capped <- hr_trace(governor = hr_governor(max_calls = 0))
  hr_watch(suppressWarnings(hr_embed(cl, "watch c", trace = capped)), listener = keep)
  expect_false(any(grepl("^(start|end) embed.request", said())))
  # One that fails has its end.
  ev <- list()
  bad <- hr_backend_client(function(m, p) "x", embed = function(texts, params) stop("down"))
  hr_watch(suppressWarnings(hr_embed(bad, "watch d", trace = tr)), listener = keep)
  expect_identical(grep("embed.request", said(), value = TRUE), c("start embed.request", "end embed.request"))
})

test_that("an embeddings request of the built-in embedder is reported as it is sent too", {
  ev <- list()
  testthat::local_mocked_bindings(client_post = function(...) {
    hr_progress("sending")
    stop("Could not resolve host")
  }, .package = "harnessr")
  cl <- hr_client("gpt-4o-mini", api_key = "not-a-key", max_retries = 1)
  cl$retry_pause_base <- 0
  hr_watch(suppressWarnings(hr_embed(cl, "watch api", trace = hr_trace(), embedder = "api")),
           listener = function(e) ev[[length(ev) + 1L]] <<- e)
  # One start and one end, whatever was tried again in between.
  said <- vapply(ev, function(e) paste(e$event, e$label), "")
  expect_identical(grep("embed.request|sending", said, value = TRUE),
                   c("start embed.request", "note sending", "note sending", "end embed.request"))
})
