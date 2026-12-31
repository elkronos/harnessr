# test-fix4-agent-runs.R: what a run, its resume and the readers of its
# folder say when something other than the change itself went wrong: a
# verifier that stops with an error, a stop asked for between two resumes, a
# sandbox that fails under the test gate, a trace that stops short, a cost
# nobody knows. Every run is offline.

# The arguments of a run whose attempts are `edits` to "x + 0", one a round.
attempts <- function(...) {
  now <- "x + 0"
  out <- list()
  for (to in c(...)) {
    out <- c(out, list(ag_turn(ag_tc(paste0("e", length(out)), "edit", path = "R/a.R",
                                     old_text = now, new_text = to)), "Done."))
    now <- to
  }
  out
}

# A verifier that stops with an error on the calls numbered `at`.
flaky_verifier <- function(at) {
  n <- 0L
  hr_register("verifier", "fix4_judge", function(candidate, ctx) {
    n <<- n + 1L
    if (n %in% at) stop("529 overloaded")
    hr_verdict("passed", "ok")
  })
}

test_that("an attempt that passed its tests is kept when the verifier stops with an error", {
  skip_if_no_agent()
  local_registries()
  hidden <- list("tests/testthat/test-h.R" = "test_that('h', expect_equal(f(5), 6))\n")
  go <- function(hidden = NULL, by = "passed") {
    flaky_verifier(1L)
    task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy",
                    hidden = hidden)
    cfg <- hr_config("laptop", repair.rounds = 1, verifier.kind = "fix4_judge",
                     repair.best_by = by)
    ag_run(task, hr_script_client(attempts("x + 5", "x + 1")), cfg, model = "mock-model",
           run_dir = tempfile("run-"), sandbox = "copy")
  }
  # The hidden tests judge the attempt that passed the visible ones.
  for (by in c("passed", "fails")) {
    res <- go(hidden, by)
    expect_identical(res$status, "passed", label = by)
    expect_match(res$patch, "x + 1", fixed = TRUE)
  }
  # Without hidden tests the gate itself errored, so the run is no pass, and
  # the patch delivered is still the one that passed the tests.
  res <- go()
  expect_identical(res$status, "failed")
  expect_identical(res$verdict, "error")
  expect_match(res$patch, "x + 1", fixed = TRUE)
})

test_that("attempts are ranked by their tests, then by the verifier", {
  at <- function(tests, verdict = tests, fails = 0L, passed = 3L) {
    list(verdict = verdict, tests = tests, fails = fails, passed = passed)
  }
  better <- harnessr:::ag_attempt_better
  turned_down <- at("passed", "failed", passed = 9L)
  for (by in c("passed", "fails")) {
    expect_true(better(at("passed", "error"), at("failed", fails = 1L), by), label = by)
    expect_true(better(at("passed"), turned_down, by), label = by)
    expect_false(better(turned_down, at("passed"), by), label = by)
  }
  # A test run that errored is still not judged.
  expect_false(better(at("error", fails = .Machine$integer.max, passed = NA), at("failed", fails = 2L)))
  # A best attempt saved without `tests` is read by its verdict.
  old <- list(verdict = "failed", fails = 2L, passed = 1L)
  expect_true(better(at("passed"), old))
})

# A provider failure on request `at`, with `hook()` run just before it.
failing_at <- function(at, hook = function() NULL) {
  n <- 0L
  sent <- new.env()
  sent$n <- 0L
  script <- c(list(ag_turn(ag_tc("v", "view", path = "R/a.R"))), attempts("x + 1"))
  list(sent = sent, client = hr_mock_client(function(messages, params) {
    sent$n <- sent$n + 1L
    if (sent$n == at) {
      hook()
      return(gr_result(FALSE, "", error = "503 unavailable", status = 503L, retryable = TRUE))
    }
    n <<- n + 1L
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop"))
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls)
  }))
}

test_that("a run asked to stop does not resume by itself, and a person can resume it", {
  skip_if_no_agent()
  dir <- tempfile("run-")
  x <- failing_at(2L, function() hr_request_stop(dir))
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, x$client, hr_config("automated", loop.auto_resume = 2),
                model = "mock-model", run_dir = dir)
  expect_identical(res$status, "stopped")
  expect_identical(res$stop_reason, "stop_file")
  expect_identical(x$sent$n, 2L)
  expect_true(file.exists(file.path(dir, "STOP")))
  expect_null(res$auto_resumes)
  expect_identical(ag_result(dir)$status, "stopped")
  again <- ag_resume(dir, x$client)
  expect_identical(again$status, "passed")
  expect_false(file.exists(file.path(dir, "STOP")))
})

test_that("a stop asked for during the wait before a resume ends the wait and the run", {
  skip_if_no_agent()
  dir <- tempfile("run-")
  x <- failing_at(2L)
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, x$client, hr_config("automated"), model = "mock-model", run_dir = dir)
  expect_identical(res$status, "error")
  # Another process asks while this one waits 30 seconds, as for a real
  # provider.
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(c("Sys.sleep(1)", sprintf("writeLines('stop', %s)",
                                       deparse(file.path(normalizePath(dir, "/"), "STOP")))), script)
  system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(script)), wait = FALSE,
          stdout = FALSE, stderr = FALSE)
  state <- new.env()
  state$transient <- "api"
  began <- Sys.time()
  res <- harnessr:::ag_auto_resume(res, state, x$client,
                                   hr_config("automated", loop.auto_resume = 1)$values,
                                   offline = FALSE, allow_uncapped = FALSE)
  expect_lt(as.numeric(difftime(Sys.time(), began, units = "secs")), 25)
  expect_identical(res$status, "stopped")
  expect_identical(x$sent$n, 2L)
})

test_that("a resume leaves the STOP file of a folder whose name its own matches", {
  skip_if_no_agent()
  skip_on_os("windows")
  top <- withr::local_tempdir()
  dir <- file.path(top, "run[2]")
  dir.create(file.path(top, "run2"))
  writeLines("stop", file.path(top, "run2", "STOP"))
  stopping <- hr_mock_client(function(messages, params) {
    writeLines("stop", file.path(dir, "STOP"))
    "Let me look first."
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  expect_identical(ag_run(task, stopping, hr_config("automated"), model = "mock-model",
                          run_dir = dir)$status, "stopped")
  expect_identical(ag_resume(dir, hr_script_client(ag_fix_script()))$status, "passed")
  expect_true(file.exists(file.path(top, "run2", "STOP")))
})

test_that("a stop asked for while a resume builds its sandbox is kept", {
  skip_if_no_agent()
  local_registries()
  dir <- tempfile("run-")
  builds <- 0L
  hr_register("sandbox", "fix4_slow", function(repo, ref = "HEAD", dir = NULL) {
    builds <<- builds + 1L
    if (builds == 2L) hr_request_stop(run)
    ag_sandbox(repo, ref = ref, kind = "copy", dir = dir)
  }, isolates = FALSE)
  run <- dir
  n <- 0L
  client <- ag_hook_client(ag_fix_script(), function(i) {
    n <<- i
    if (i == 1L) hr_request_stop(run)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  expect_identical(ag_run(task, client, hr_config("laptop"), model = "mock-model", run_dir = dir,
                          sandbox = "fix4_slow")$status, "stopped")
  file.remove(file.path(dir, "STOP"))
  expect_identical(ag_resume(dir, client)$stop_reason, "stop_file")
  expect_identical(n, 1L)
  expect_identical(ag_resume(dir, client)$status, "passed")
})

# A copy sandbox whose test runs numbered in `at` end in `how`.
fix4_box <- function(how, at = 1L) {
  n <- 0L
  hr_register("sandbox", "fix4_box", function(repo, ref = "HEAD", dir = NULL) {
    sb <- ag_sandbox(repo, ref = ref, kind = "copy", dir = dir)
    exec <- sb$exec
    sb$exec <- function(argv, timeout = 120, parse = NULL, ...) {
      if (identical(parse, "testthat")) {
        n <<- n + 1L
        if (n %in% at) {
          if (how == "interrupt") {
            signalCondition(structure(class = c("interrupt", "condition"),
                                      list(message = "", call = NULL)))
          }
          stop(structure(class = c("ag_sandbox_error", "error", "condition"),
                         list(message = "the docker daemon does not respond", call = NULL)))
        }
      }
      exec(argv, timeout = timeout, parse = parse, ...)
    }
    sb
  }, isolates = FALSE)
}

# A provider that refuses a conversation ending with the assistant.
strict_client <- function(script) {
  seen <- new.env()
  seen$n <- 0L
  list(seen = seen, client = hr_mock_client(function(messages, params) {
    if (identical(messages[[length(messages)]]$role, "assistant")) {
      return(gr_result(FALSE, "", error = "The conversation must end with a user message.",
                       status = 400L, retryable = FALSE))
    }
    seen$n <- seen$n + 1L
    t <- if (seen$n <= length(script)) script[[seen$n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop"))
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls)
  }))
}

test_that("a run stopped inside the test gate runs the gate first when it resumes", {
  skip_if_no_agent()
  local_registries()
  task <- function(hidden = NULL) {
    ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy", hidden = hidden)
  }
  # An interrupt, then a person's resume: no request is needed.
  fix4_box("interrupt")
  x <- strict_client(attempts("x + 1"))
  res <- ag_run(task(), x$client, hr_config("laptop"), model = "mock-model",
                run_dir = tempfile("run-"), sandbox = "fix4_box")
  expect_identical(res$stop_reason, "interrupt")
  res <- ag_resume(res$run_dir, x$client)
  expect_identical(res$status, "passed")
  expect_identical(x$seen$n, 2L)
  expect_identical(res$final_text, "Done.")
  expect_length(res$rounds, 1L)
  # A sandbox error, then a resume of the run's own.
  fix4_box("error")
  x <- strict_client(attempts("x + 1"))
  res <- ag_run(task(), x$client, hr_config("laptop", loop.auto_resume = 1), model = "mock-model",
                run_dir = tempfile("run-"), sandbox = "fix4_box")
  expect_identical(res$status, "passed")
  expect_identical(res$auto_resumes, 1L)
  expect_identical(x$seen$n, 2L)
  # Stopped under the hidden tests, which are the second test run here.
  fix4_box("interrupt", at = 2L)
  x <- strict_client(attempts("x + 1"))
  hidden <- list("tests/testthat/test-h.R" = "test_that('h', expect_equal(f(5), 6))\n")
  res <- ag_run(task(hidden), x$client, hr_config("laptop"), model = "mock-model",
                run_dir = tempfile("run-"), sandbox = "fix4_box")
  expect_identical(res$stop_reason, "interrupt")
  expect_identical(ag_resume(res$run_dir, x$client)$status, "passed")
  # A pending gate that fails sends its failures back as any other does.
  fix4_box("interrupt")
  x <- strict_client(attempts("x + 5", "x + 1"))
  res <- ag_run(task(), x$client, hr_config("laptop"), model = "mock-model",
                run_dir = tempfile("run-"), sandbox = "fix4_box")
  res <- ag_resume(res$run_dir, x$client)
  expect_identical(res$status, "passed")
  expect_length(res$rounds, 2L)
  expect_identical(x$seen$n, 4L)
})

test_that("a pending gate runs when a cap is used up, and nothing is sent", {
  skip_if_no_agent()
  local_registries()
  go <- function(to, ..., stop = FALSE) {
    fix4_box("interrupt")
    x <- strict_client(attempts(to, "x + 1"))
    # Two steps: the edit and the final reply.
    res <- ag_run(ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy"),
                  x$client, hr_config("laptop", ...), model = "mock-model",
                  run_dir = tempfile("run-"), sandbox = "fix4_box")
    expect_identical(res$stop_reason, "interrupt")
    res <- ag_resume(res$run_dir, x$client)
    expect_identical(x$seen$n, 2L)
    res
  }
  for (cap in list(list(budget.max_steps = 2), list(budget.max_calls = 2))) {
    res <- do.call(go, c("x + 1", cap))
    expect_identical(res$status, "passed", label = names(cap))
    expect_length(res$rounds, 1L)
  }
  # Tests that fail have no budget for a repair. The work is still delivered.
  for (how in c("continue", "fresh")) {
    res <- go("x + 5", budget.max_steps = 2, repair.strategy = how)
    expect_identical(res$status, "budget", label = how)
    expect_identical(res$verdict, "failed")
    expect_length(res$rounds, 1L)
    expect_match(res$patch, "x + 5", fixed = TRUE)
    expect_error(ag_resume(res$run_dir, hr_script_client(list("Done."))), class = "ag_not_resumable")
  }
  # Asked to stop, the run leaves the tests for a person's resume.
  dir <- tempfile("run-")
  fix4_box("error")
  script <- attempts("x + 1")
  client <- ag_hook_client(script, function(n) if (n == 2L) hr_request_stop(dir))
  res <- ag_run(ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy"),
                client, hr_config("laptop", budget.max_steps = 2, loop.auto_resume = 1),
                model = "mock-model", run_dir = dir, sandbox = "fix4_box")
  expect_identical(res$stop_reason, "stop_file")
  expect_identical(ag_resume(dir, client)$status, "passed")
  # A verifier that asks a model is refused, never paid past the cap.
  asked <- 0L
  judge <- hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    "yes"
  })
  hr_register("verifier", "fix4_asks", function(candidate, ctx) {
    r <- hr_call(judge, "Is it right?", model = "mock-model", trace = ctx$trace)
    hr_verdict(if (isTRUE(r$ok)) "passed" else "error", r$error %||% "ok")
  })
  res <- go("x + 1", budget.max_calls = 2, verifier.kind = "fix4_asks")
  expect_identical(asked, 0L)
  expect_identical(res$status, "budget")
})

test_that("a stop asked for before a pending gate is honoured, and the gate still runs later", {
  skip_if_no_agent()
  local_registries()
  dir <- tempfile("run-")
  fix4_box("error")
  x <- strict_client(attempts("x + 1"))
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    if (n == 2L) hr_request_stop(dir)
    hr_call(x$client, messages)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, client, hr_config("laptop", loop.auto_resume = 1), model = "mock-model",
                run_dir = dir, sandbox = "fix4_box")
  expect_identical(res$status, "stopped")
  res <- ag_resume(dir, client)
  expect_identical(res$status, "passed")
  expect_identical(n, 2L)
})

test_that("a resumed run keeps its baseline and the rounds of its fresh repairs", {
  skip_if_no_agent()
  go <- function(stop) {
    dir <- tempfile("run-")
    seen <- list()
    n <- 0L
    # A fresh repair starts from the untouched file each time.
    script <- unlist(lapply(c("x + 5", "x + 6", "x + 1"), function(to) attempts(to)),
                     recursive = FALSE)
    client <- hr_mock_client(function(messages, params) {
      n <<- n + 1L
      seen[[n]] <<- messages
      if (stop && n == 3L) hr_request_stop(dir)
      t <- script[[n]]
      if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop"))
      gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls)
    })
    task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
    res <- ag_run(task, client, hr_config("laptop", repair.strategy = "fresh",
                                          verifier.baseline = TRUE),
                  model = "mock-model", run_dir = dir, sandbox = "copy")
    if (stop) {
      expect_identical(res$status, "stopped")
      res <- ag_resume(dir, client)
    }
    text <- vapply(seen[[n]], function(m) paste(as.character(m$content), collapse = ""), "")
    list(res = res, brief = text[grepl("What was tried", text, fixed = TRUE)])
  }
  whole <- go(FALSE)
  resumed <- go(TRUE)
  expect_identical(resumed$res$status, "passed")
  expect_identical(resumed$res$baseline$status, "failed")
  expect_identical(jsonlite::read_json(file.path(resumed$res$run_dir, "result.json"))$baseline$status,
                   "failed")
  tried <- function(x) regmatches(x, gregexpr("- Round [^\n]*", x))[[1]]
  expect_length(tried(whole$brief), 2L)
  expect_identical(tried(resumed$brief), tried(whole$brief))
})

test_that("a round of an earlier segment is told without a count that is not one", {
  tried <- harnessr:::ag_brief_tried_state
  rounds <- list(list(round = 1L, verdict = "error", detail = "visible tests: x",
                      fails = .Machine$integer.max),
                 list(round = 2L, verdict = "failed", detail = "hidden tests: 4 failed", fails = 4L))
  expect_identical(tried(rounds, list()),
                   c("Round 1: failed (visible tests).", "Round 2: failed (hidden tests, not shown)."))
  expect_length(tried(list(), list()), 0L)
})

test_that("the audit flags a run whose trace stops short", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  expect_false(ag_audit(res$run_dir)$flag)
  f <- file.path(res$run_dir, "result.json")
  r <- jsonlite::read_json(f)
  r$traces_partial <- list("trace.json")
  jsonlite::write_json(r, f, auto_unbox = TRUE, null = "null")
  a <- ag_audit(res$run_dir, canaries = "PELICAN-7731")
  expect_true(a$flag)
  expect_identical(a$unreadable, "trace.json (stops short)")
})

test_that("a cost and token counts nobody knows are not shown as 0", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  f <- file.path(res$run_dir, "result.json")
  r <- jsonlite::read_json(f)
  r["spent_usd"] <- list(NULL)
  r$metrics[c("tokens_in", "tokens_out", "tokens_cached", "tokens_cache_write", "seconds")] <-
    list(NULL)
  jsonlite::write_json(r, f, auto_unbox = TRUE, null = "null")
  d <- ag_diagnose(res$run_dir)$runs
  expect_identical(c(d$usd, d$seconds), c(NA_real_, NA_real_))
  page <- paste(readLines(ag_report(res$run_dir, withr::local_tempfile())), collapse = "\n")
  expect_match(page, "<th>Tokens</th><td>not known in (not known read from the cache", fixed = TRUE)
  expect_match(page, "<th>Spent</th><td>not known</td>", fixed = TRUE)
})
