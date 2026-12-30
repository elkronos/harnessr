# test-command.R: hr_step_command(), a step that runs a program the user names.
#
# Every command here is Rscript from R.home(), never one found on the PATH,
# so the tests run the R that runs them.

command_rscript <- function() file.path(R.home("bin"), "Rscript")

command_r <- function(code, ...) {
  hr_step_command("check", c(command_rscript(), "-e", code), ...)
}

command_testfile <- function(body) {
  f <- tempfile("hr-command-test-", fileext = ".R")
  writeLines(c("library(testthat)", body), f)
  f
}

command_testthat_argv <- function(f) {
  c(command_rscript(), "-e",
    sprintf("testthat::test_file('%s', stop_on_failure = TRUE)", gsub("\\\\", "/", f)))
}

test_that("a command step is an hr_step with four settings and no default command", {
  s <- command_r("quit(status = 0)")
  expect_s3_class(s, c("hr_step_command", "hr_step", "function"))
  expect_identical(names(attr(s, "schema")), c("parse", "timeout", "held", "expect_pass"))
  expect_identical(attr(s, "resolved"), list(parse = "exit", timeout = 60, held = FALSE,
                                             expect_pass = NULL))
  expect_identical(attr(s, "params"), list())
  expect_error(hr_step_command("check"), class = "hr_bad_step")
  expect_error(hr_step_command("check", character(0)), class = "hr_bad_step")
  expect_error(hr_step_command("check", c(command_rscript(), NA)), class = "hr_bad_step")
  expect_error(hr_step_command("check", 1), class = "hr_bad_step")
  expect_error(hr_step_command("check", "x", wd = 1), class = "hr_bad_step")
  expect_error(hr_step_command("check", "x", parse = "junit"), class = "gr_bad_setting")
})

test_that("exit 0 passes and a non-zero exit fails, with nothing printed", {
  ok <- command_r("cat('fine')")
  expect_silent(r <- ok(list(draft = 1), list())$check)
  expect_s3_class(r, "hr_command_result")
  expect_identical(r$status, "passed")
  expect_identical(r$exit, 0L)
  expect_identical(r$stdout, "fine")
  expect_true(is.na(r$degradation))
  bad <- command_r("quit(status = 1)")
  expect_silent(r <- bad(list(draft = 1), list())$check)
  expect_identical(r$status, "failed")
  expect_identical(r$exit, 1L)
  expect_true(all(r$status %in% harnessr:::.hr_command_statuses))
})

test_that("a command stopped at its time limit is a timeout, with no warning", {
  slow <- command_r("Sys.sleep(5)", timeout = 1)
  expect_silent(r <- slow(list(), list())$check)
  expect_identical(r$status, "timeout")
  expect_identical(r$degradation, "command_timeout")
  expect_true(r$degradation %in% harnessr:::.hr_degradation_codes)
  expect_lt(r$seconds, 4)
})

test_that("a program that cannot be found is an error, not a failure", {
  s <- hr_step_command("check", file.path(tempdir(), "no-such-program"))
  r <- s(list(), list())$check
  expect_identical(r$status, "error")
  expect_true(is.na(r$exit))
})

test_that("parse = 'testthat' reads the summary line, never the exit code alone", {
  fail <- command_testfile("test_that('x', expect_equal(1, 2))")
  pass <- command_testfile("test_that('x', expect_equal(1, 1))")
  on.exit(unlink(c(fail, pass)), add = TRUE)
  rf <- hr_step_command("check", command_testthat_argv(fail), parse = "testthat")(list(), list())
  expect_identical(rf$check$status, "failed")
  expect_identical(rf$check$counts$fail, 1L)
  rp <- hr_step_command("check", command_testthat_argv(pass), parse = "testthat")(list(), list())
  expect_identical(rp$check$status, "passed")
  expect_identical(rp$check$counts, list(fail = 0L, warn = 0L, skip = 0L, pass = 1L))
  # Exit 0 with no summary line is an error under "testthat", a pass under "exit".
  none <- command_r("cat('no summary')", parse = "testthat")(list(), list())
  expect_identical(none$check$status, "error")
  expect_identical(none$check$exit, 0L)
  expect_null(none$check$counts)
  expect_identical(command_r("cat('no summary')")(list(), list())$check$status, "passed")
})

test_that("parse = 'testthat' needs a reporter that prints the summary line, not stop_on_failure", {
  fail <- command_testfile("test_that('x', expect_equal(1, 2))")
  on.exit(unlink(fail), add = TRUE)
  run <- function(stop, reporter) {
    argv <- c(command_rscript(), "-e", sprintf(
      "testthat::test_file('%s', stop_on_failure = %s, reporter = '%s')",
      gsub("\\\\", "/", fail), stop, reporter))
    hr_step_command("check", argv, parse = "testthat")(list(), list())$check
  }
  # Without stop_on_failure the run exits with 0, and is still "failed".
  r <- run("FALSE", "progress")
  expect_identical(r$status, "failed")
  expect_identical(r$exit, 0L)
  # stop_on_failure = TRUE only makes the exit code agree.
  r <- run("TRUE", "progress")
  expect_identical(r$status, "failed")
  expect_false(identical(r$exit, 0L))
  # The summary reporter prints no summary line, so the run is an error.
  expect_identical(run("TRUE", "summary")$status, "error")
})

test_that("the API key is unset for the command and put back after it", {
  old <- Sys.getenv("OPENAI_API_KEY", unset = NA)
  on.exit(if (is.na(old)) Sys.unsetenv("OPENAI_API_KEY") else Sys.setenv(OPENAI_API_KEY = old),
          add = TRUE)
  Sys.setenv(OPENAI_API_KEY = "sk-FAKE123")
  r <- command_r("cat('[', Sys.getenv('OPENAI_API_KEY'), ']', sep = '')")(list(), list())$check
  expect_identical(r$stdout, "[]")
  expect_false(grepl("sk-FAKE123", r$stdout, fixed = TRUE))
  expect_identical(Sys.getenv("OPENAI_API_KEY"), "sk-FAKE123")
  # Unset before the call stays unset after it.
  Sys.unsetenv("OPENAI_API_KEY")
  command_r("cat(1)")(list(), list())
  expect_true(is.na(Sys.getenv("OPENAI_API_KEY", unset = NA)))
})

test_that("shell metacharacters in an argument reach the program as written", {
  odd <- "a;b $HOME `echo x` \"q\" 'single' | > out.txt & *"
  wd <- tempfile("hr-command-wd-")
  dir.create(wd)
  on.exit(unlink(wd, recursive = TRUE), add = TRUE)
  s <- hr_step_command("check", c(command_rscript(), "-e", "cat(commandArgs(TRUE))", odd),
                       wd = wd)
  r <- s(list(), list())$check
  expect_identical(r$stdout, odd)
  expect_identical(list.files(wd), character(0))
})

test_that("wd is where the command runs, and the working directory is put back", {
  wd <- normalizePath(tempfile("hr-command-wd-"), mustWork = FALSE)
  dir.create(wd)
  on.exit(unlink(wd, recursive = TRUE), add = TRUE)
  here <- getwd()
  r <- hr_step_command("check", c(command_rscript(), "-e", "cat(normalizePath(getwd()))"),
                       wd = wd)(list(), list())$check
  expect_identical(r$stdout, normalizePath(wd))
  expect_identical(getwd(), here)
  gone <- hr_step_command("check", command_rscript(),
                          wd = file.path(wd, "missing"))(list(), list())$check
  expect_identical(gone$status, "error")
  expect_identical(getwd(), here)
})

test_that("argv can be a function of the input, and its result is checked", {
  f <- tempfile(fileext = ".R")
  writeLines("quit(status = 2)", f)
  on.exit(unlink(f), add = TRUE)
  s <- hr_step_command("run", function(input, ctx) c(command_rscript(), input$file))
  r <- s(list(file = f), list())$check
  expect_identical(r$exit, 2L)
  expect_identical(r$argv, c(command_rscript(), f))
  bad <- hr_step_command("run", function(input, ctx) 42)
  expect_error(bad(list(), list()), class = "hr_bad_step")
})

test_that("a visible step needs a list input and adds $check", {
  s <- command_r("quit(status = 0)")
  expect_error(s("text", list()), class = "hr_bad_step")
  out <- s(list(draft = "x", check = list(old = TRUE)), list())
  expect_identical(out$draft, "x")
  expect_null(out$check$old)
  expect_identical(out$check$status, "passed")
})

test_that("a held step passes its input on and attaches the result for the scorer", {
  s <- command_r("quit(status = 1)", held = TRUE)
  tr <- hr_trace()
  out <- s(list(draft = "x"), list(trace = tr, item_id = "q1", step = "check"))
  expect_identical(unclass(out)[["draft"]], "x")
  expect_null(out$check)
  expect_identical(attr(out, "hr_held")$check$status, "failed")
  sig <- hr_signals(tr)
  expect_identical(sig$signal, "command.check")
  expect_identical(sig$value, "failed")
  expect_identical(sig$item, "q1")
  expect_error(s(NULL, list()), class = "hr_bad_step")
})

test_that("the trace notes the run by hash, never its output", {
  s <- command_r("cat('secret-output-text')")
  tr <- hr_trace()
  s(list(), list(trace = tr))
  steps <- tr$steps
  expect_length(steps, 1L)
  expect_identical(steps[[1]]$label, "step.command")
  d <- steps[[1]]$detail
  expect_identical(sort(names(d)), sort(c("name", "argv_hash", "exit", "status", "seconds",
                                          "degradation", "stdout_hash", "stderr_hash",
                                          "fingerprint", "hidden_env")))
  expect_false(grepl("secret-output-text", paste(unlist(d), collapse = " "), fixed = TRUE))
  expect_identical(nrow(as.data.frame(tr)), 0L)
})

test_that("output is kept to its last 64 KB", {
  big <- command_r("cat(strrep('a', 70000), 'END', sep = '')")(list(), list())$check
  expect_identical(nchar(big$stdout, type = "bytes"), 65536L)
  expect_true(endsWith(big$stdout, "END"))
})

test_that("a held step must come last in a chain", {
  draft <- hr_step("draft", function(input, ctx) list(item = input))
  after <- hr_step("after", function(input, ctx) input)
  held <- command_r("quit(status = 0)", held = TRUE)
  expect_error(hr_chain(draft = draft, check = held, after = after, name = "c"),
               class = "hr_held_not_last")
  expect_error(hr_chain(draft = draft, check = held, after = after, name = "c"),
               class = "hr_bad_chain")
  # Held steps may follow each other, and a visible one may come first.
  visible <- command_r("quit(status = 0)")
  ch <- hr_chain(draft = draft, look = visible, check = held,
                 again = command_r("quit(status = 1)", held = TRUE), name = "c")
  expect_s3_class(ch, "hr_arm")
  # Making a middle step held through hr_set() is refused the same way.
  mid <- hr_chain(draft = draft, look = visible, after = after, name = "m")
  expect_error(hr_set(mid, look.held = TRUE), class = "hr_held_not_last")
})

test_that("a chain with a held check runs in a benchmark and the scorer reads the result", {
  ref <- hr_reference(list(q1 = "a", q2 = "b"), labels = c("passed", "passed"),
                      cluster = c("a", "b"), split = "test")
  draft <- hr_step("draft", function(input, ctx) list(item = input))
  chain <- hr_chain(draft = draft,
                    check = hr_step_command("check", function(input, ctx) {
                      c(command_rscript(), "-e",
                        sprintf("quit(status = %d)", as.integer(input$item == "b")))
                    }, held = TRUE), name = "held")
  passes <- hr_scorer(function(item, output, label) {
    s <- attr(output, "hr_held")$check$status
    list(correct = identical(s, label), outcome = s, failure_kind = NA)
  }, name = "passes")
  bench <- hr_benchmark(chain, ref, runs = 5, client = NULL, scorer = passes)
  expect_identical(tapply(bench$correct, bench$item, mean)[["q1"]], 1)
  expect_identical(tapply(bench$correct, bench$item, mean)[["q2"]], 0)
  expect_true(all(bench$usd == 0))
  sig <- hr_signals(bench)
  expect_setequal(unique(sig$signal), "command.check")
  expect_identical(nrow(sig), 10L)
})

test_that("a chain's command settings are set and swept by path", {
  draft <- hr_step("draft", function(input, ctx) list(item = input))
  chain <- hr_chain(draft = draft, check = command_r("quit(status = 0)"), name = "c")
  s <- hr_settings(chain)
  expect_identical(s$param[s$step == "check"], c("parse", "timeout", "held", "expect_pass"))
  five <- hr_set(chain, check.timeout = 5)
  expect_identical(attr(attr(five, "hr_steps")$check, "resolved")$timeout, 5)
  expect_s3_class(attr(five, "hr_steps")$check, "hr_step_command")
  expect_false(identical(attr(five, "hr_config"), attr(chain, "hr_config")))
  same <- hr_set(chain, check.timeout = 60)
  expect_identical(attr(same, "hr_config"), attr(chain, "hr_config"))
  expect_warning(hr_set(chain, check.timeout = 0), class = "hr_param_clamped")
  arms <- hr_sweep(chain, data.frame(check.timeout = c(5, 60)))
  expect_length(arms, 2L)
})

test_that("no command run reaches a golden fixture", {
  dir <- test_path("fixtures")
  files <- list.files(dir, recursive = TRUE, full.names = TRUE,
                      pattern = "\\.(json|csv|rds|txt)$")
  files <- files[!grepl("api\\.json$|layers\\.csv$", files)]
  for (f in files[!grepl("\\.rds$", files)]) {
    text <- paste(readLines(f, warn = FALSE), collapse = "\n")
    expect_false(grepl("step.command", text, fixed = TRUE), info = f)
    expect_false(grepl("hr-cmd-", text, fixed = TRUE), info = f)
  }
})

test_that("a program named relative to wd is found and run there", {
  skip_on_os("windows")
  wd <- tempfile("hr-command-rel-")
  dir.create(wd)
  on.exit(unlink(wd, recursive = TRUE), add = TRUE)
  writeLines(c("#!/bin/sh", "echo RAN"), file.path(wd, "run.sh"))
  Sys.chmod(file.path(wd, "run.sh"), "755")
  here <- getwd()
  r <- hr_step_command("check", "./run.sh", wd = wd)(list(), list())$check
  expect_identical(r$status, "passed")
  expect_match(r$stdout, "RAN", fixed = TRUE)
  expect_identical(getwd(), here)
  # A program missing from wd is still reported as not found.
  gone <- hr_step_command("check", "./nope.sh", wd = wd)(list(), list())$check
  expect_identical(gone$status, "error")
  expect_match(gone$stderr, "was not found", fixed = TRUE)
  expect_identical(getwd(), here)
})

test_that("an explicit parse is recorded as the value the step uses", {
  rs <- command_rscript()
  full <- hr_step_command("check", rs, parse = c("exit", "testthat"))
  expect_identical(attr(full, "params")$parse, "exit")
  expect_identical(attr(full, "resolved")$parse, "exit")
  part <- hr_step_command("check", rs, parse = "test")
  expect_identical(attr(part, "params")$parse, "testthat")
  expect_identical(attr(hr_chain(check = full, name = "a"), "hr_config"),
                   attr(hr_chain(check = hr_step_command("check", rs, parse = "exit"),
                                 name = "a"), "hr_config"))
  expect_error(hr_step_command("check", rs, parse = "junit"), class = "gr_bad_setting")
})

test_that("a testthat count beyond integer range gives status 'error', not an error", {
  line <- "[ FAIL 99999999999 | WARN 0 | SKIP 0 | PASS 3 ]"
  r <- expect_no_warning(command_r(sprintf("cat('%s')", line),
                                   parse = "testthat")(list(), list())$check)
  expect_identical(r$status, "error")
})

test_that("a fixed chain with command steps sends the same requests under the same keys", {
  # A draft, a visible check, a revise step and a held check. The revise
  # prompt carries the check's status and counts, never its output, so the
  # requests depend on nothing that changes between runs. The hashes were
  # recorded before the command result gained failures, fingerprint and
  # stderr_hash; a command step sends no request, so they must not move.
  work <- tempfile("hr-command-fixed-")
  dir.create(work)
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  tf <- file.path(work, "test.R")
  writeLines(c("testthat::test_that('clamp', {",
               "  testthat::expect_equal(clamp(5, 0, 3), 3)",
               "  testthat::expect_equal(clamp(2, 0, 3), 2)",
               "})"), tf)
  mock <- hr_mock_client(function(messages, params) {
    text <- messages[[length(messages)]]$content
    if (grepl("failed", text, fixed = TRUE)) "clamp <- function(x, lo, hi) max(lo, min(x, hi))"
    else "clamp <- function(x, lo, hi) x"
  })
  mock$.client_id <- "fixed-mock"
  client <- hr_cache_client(mock, hr_cache(file.path(work, "cache")))
  argv <- function(input, ctx) {
    c(command_rscript(), "-e", sprintf(
      "source('%s'); testthat::test_file('%s', reporter = 'check')",
      gsub("\\\\", "/", input$code), gsub("\\\\", "/", tf)))
  }
  chain <- hr_chain(
    draft = hr_step("draft", function(input, ctx) {
      code <- file.path(work, "code.R")
      writeLines(ctx$call("Write clamp.")$text, code)
      list(code = code)
    }),
    check = hr_step_command("check", argv, parse = "testthat"),
    revise = hr_step("revise", function(input, ctx) {
      if (identical(input$check$status, "passed")) return(input)
      n <- input$check$counts
      writeLines(ctx$call(sprintf("It failed: status %s, FAIL %d, PASS %d.",
                                  input$check$status, n$fail, n$pass))$text, input$code)
      input
    }),
    held = hr_step_command("held", argv, parse = "testthat", held = TRUE),
    name = "fixed")
  out <- chain$run(list(), list(client = client,
                                call = function(m, ...) hr_call(client, m, ...)))
  expect_identical(attr(out, "hr_held")$held$status, "passed")
  calls <- mock$calls()
  expect_length(calls, 2L)
  expect_identical(
    harnessr:::hr_hash(lapply(calls, function(x) list(x$messages, x$params))),
    "030d793400c93216f6f9e87fb0918219a78f585c2ba8a29ba76ebe38f8f34c22")
  expect_identical(
    sort(basename(harnessr:::cache_files(file.path(work, "cache")))),
    c("2bdb7e55c84a6fda527ea762d43d9bb2018166bc7212366b66c08e5bb86429a1.rds",
      "e6aaacb3e941e84e4d8ba41b84f587b8b662da6d548335bce293764d4d4863f6.rds"))
})

# The output of fixtures/command/test-sum.R under each reporter, as
# dev/record-command-fixtures.R recorded it from the installed testthat.
command_fixture <- function(name) {
  f <- test_path("fixtures", "command", paste0(name, ".txt"))
  readChar(f, file.size(f), useBytes = TRUE)
}

test_that("failure headers of the default, progress and check reporters parse to one row each", {
  want <- data.frame(
    test = c("adds up", "stops"),
    location = c("test-sum.R:2:3", "test-sum.R:5:3"),
    message = c("1 + 1 (`actual`) not equal to 3 (`expected`).",
                "Error in `eval(code, test_env)`: no sum here"),
    stringsAsFactors = FALSE)
  for (nm in c("default", "progress", "check", "check-ascii")) {
    got <- harnessr:::command_testthat_failures(command_fixture(nm))
    expect_identical(got, want, info = nm)
    # The counts on the same output agree with the rows.
    expect_identical(harnessr:::command_testthat_counts(command_fixture(nm))$fail, 2L,
                     info = nm)
  }
})

test_that("the stop reporter prints the same headers and parses to the same rows", {
  got <- harnessr:::command_testthat_failures(command_fixture("stop"))
  expect_identical(got$test, c("adds up", "stops"))
  expect_identical(got$location, c("test-sum.R:2:3", "test-sum.R:5:3"))
  expect_identical(got$message[1], "1 + 1 (`actual`) not equal to 3 (`expected`).")
  # It prints no summary line, so a step reads no counts from it.
  expect_null(harnessr:::command_testthat_counts(command_fixture("stop")))
})

test_that("the summary reporter and other formats give zero failure rows", {
  none <- data.frame(test = character(0), location = character(0), message = character(0),
                     stringsAsFactors = FALSE)
  parse <- harnessr:::command_testthat_failures
  expect_identical(parse(command_fixture("summary")), none)
  for (x in list("", NA_character_, character(0), "all fine\n",
                 "Failure: adds up\nno location\n",
                 "1. Failure ('a.R:1:1'): numbered\nmsg\n",
                 "Warning ('a.R:1:1'): warned\nmsg\n",
                 "Error: object 'x' not found\n")) {
    expect_identical(parse(x), none, info = paste(x, collapse = ""))
  }
  # A header with nothing after it has no message.
  r <- parse("Failure ('a.R:1:1'): last\n")
  expect_identical(r$test, "last")
  expect_true(is.na(r$message))
})

test_that("a test name that ends in ' -' or ' --' keeps it, with or without a rule", {
  parse <- harnessr:::command_testthat_failures
  expect_identical(parse("Failure ('a.R:1:1'): decrement --\nmsg\n")$test, "decrement --")
  expect_identical(parse("Error ('a.R:1:1'): ends with dash -\nmsg\n")$test, "ends with dash -")
  ruled <- paste0("\u2500\u2500 Failure ('a.R:1:1'): decrement ", "-- \u2500\u2500\u2500\nmsg\n")
  expect_identical(parse(ruled)$test, "decrement --")
  expect_identical(parse("-- Failure ('a.R:1:1'): ends with dash - ------\nmsg\n")$test,
                   "ends with dash -")
  # A message line that starts with two hyphens is a message, not a rule.
  r <- parse("Failure ('a.R:1:1'): notes\n-- note\n")
  expect_identical(r$message, "-- note")
  r <- parse("-- Failure ('a.R:1:1'): notes ------\n-- Error ('a.R:2:1'): next ------\nm\n")
  expect_true(is.na(r$message[1]))
})

test_that("a command result carries its failures, a fingerprint and a hash of stderr", {
  fail <- command_testfile(c("test_that('first', expect_equal(1, 2))",
                             "test_that('second', stop('boom'))",
                             "test_that('third', expect_true(TRUE))"))
  on.exit(unlink(fail), add = TRUE)
  r <- hr_step_command("check", command_testthat_argv(fail),
                       parse = "testthat")(list(), list())$check
  expect_identical(r$status, "failed")
  expect_identical(r$failures$test, c("first", "second"))
  expect_identical(sub(":[0-9]+$", "", r$failures$location),
                   paste0(basename(fail), c(":2", ":3")))
  expect_match(r$failures$message[2], "boom", fixed = TRUE)
  expect_identical(r$fingerprint,
                   harnessr:::hr_hash(list("failed", r$counts, c("first", "second"))))
  expect_identical(r$stderr_hash, harnessr:::hr_hash(r$stderr))
  # Under "exit" the headers are not read, and the fingerprint is of the
  # status and the exit code.
  e <- command_r("cat(\"Failure ('a.R:1:1'): forged\\nmsg\\n\"); quit(status = 3)")(
    list(), list())$check
  expect_identical(nrow(e$failures), 0L)
  expect_identical(names(e$failures), c("test", "location", "message"))
  expect_identical(e$fingerprint, harnessr:::hr_hash(list("failed", 3L)))
  # A run that never reaches the program has the fields too.
  gone <- hr_step_command("check", file.path(tempdir(), "no-such-program"),
                          parse = "testthat")(list(), list())$check
  expect_identical(nrow(gone$failures), 0L)
  expect_identical(gone$fingerprint, harnessr:::hr_hash(list("error", NULL, character(0))))
  expect_identical(gone$stderr_hash, harnessr:::hr_hash(gone$stderr))
})

test_that("the fingerprint of a failing draft is the same across runs with different timings", {
  fail <- command_testfile(c(
    "cat('started at', format(Sys.time(), '%H:%M:%OS6'), '\\n')",
    "test_that('slow', { Sys.sleep(runif(1, 0, 0.3)); expect_equal(1, 2) })",
    "test_that('fast', expect_equal(1, 1))"))
  on.exit(unlink(fail), add = TRUE)
  step <- hr_step_command("check", command_testthat_argv(fail), parse = "testthat")
  tr1 <- hr_trace()
  tr2 <- hr_trace()
  a <- step(list(), list(trace = tr1))$check
  b <- step(list(), list(trace = tr2))$check
  expect_identical(a$status, "failed")
  expect_false(identical(a$stdout, b$stdout))
  expect_false(identical(tr1$steps[[1]]$detail$stdout_hash, tr2$steps[[1]]$detail$stdout_hash))
  expect_identical(a$fingerprint, b$fingerprint)
  expect_identical(tr1$steps[[1]]$detail$fingerprint, a$fingerprint)
  # Under "exit" too.
  ex <- command_r("cat(format(Sys.time(), '%H:%M:%OS6')); quit(status = 1)")
  x1 <- ex(list(), list())$check
  x2 <- ex(list(), list())$check
  expect_false(identical(x1$stdout, x2$stdout))
  expect_identical(x1$fingerprint, x2$fingerprint)
  # A different failing test changes it.
  other <- command_testfile("test_that('other', expect_equal(1, 2))")
  on.exit(unlink(other), add = TRUE)
  c3 <- hr_step_command("check", command_testthat_argv(other),
                        parse = "testthat")(list(), list())$check
  expect_false(identical(c3$fingerprint, a$fingerprint))
})

test_that("expect_pass is a whole number for parse = 'testthat' only", {
  rs <- command_rscript()
  expect_error(hr_step_command("check", rs, expect_pass = 2), class = "hr_expect_pass_exit")
  expect_error(hr_step_command("check", rs, parse = "exit", expect_pass = 2),
               class = "hr_expect_pass_exit")
  expect_error(hr_step_command("check", rs, parse = "exit", expect_pass = 2),
               class = "hr_bad_step")
  for (bad in list(0, 1.5, -1, NA, "2", c(1, 2), 3e9)) {
    expect_error(hr_step_command("check", rs, parse = "testthat", expect_pass = bad),
                 class = "gr_bad_setting", info = paste(bad, collapse = ","))
  }
  s <- hr_step_command("check", rs, parse = "testthat", expect_pass = 2)
  expect_identical(attr(s, "resolved")$expect_pass, 2L)
  expect_identical(attr(s, "params"), list(parse = "testthat", expect_pass = 2))
  # NULL given is the default: the same settings and the same chain hash.
  none <- hr_step_command("check", rs, parse = "testthat", expect_pass = NULL)
  expect_identical(attr(none, "params"), list(parse = "testthat"))
  expect_identical(attr(hr_chain(check = none, name = "a"), "hr_config"),
                   attr(hr_chain(check = hr_step_command("check", rs, parse = "testthat"),
                                 name = "a"), "hr_config"))
  # By path, as any setting, and refused the same way under "exit".
  chain <- hr_chain(check = hr_step_command("check", rs, parse = "testthat"), name = "c")
  two <- hr_set(chain, check.expect_pass = 2)
  expect_identical(attr(attr(two, "hr_steps")$check, "resolved")$expect_pass, 2L)
  expect_error(hr_set(two, check.parse = "exit"), class = "hr_expect_pass_exit")
})

test_that("with expect_pass a pass needs that PASS count and no warning or skip", {
  two <- command_testfile("test_that('x', { expect_equal(1, 1); expect_equal(2, 2) })")
  skip1 <- command_testfile(c("test_that('x', { expect_equal(1, 1); expect_equal(2, 2) })",
                              "test_that('y', skip('later'))"))
  warn1 <- command_testfile(c("test_that('x', { expect_equal(1, 1); expect_equal(2, 2) })",
                              "test_that('y', { warning('w'); expect_true(TRUE) })"))
  on.exit(unlink(c(two, skip1, warn1)), add = TRUE)
  run <- function(f, n) {
    hr_step_command("check", command_testthat_argv(f), parse = "testthat",
                    expect_pass = n)(list(), list())$check
  }
  expect_identical(run(two, NULL)$status, "passed")
  expect_identical(run(two, 2)$status, "passed")
  r <- run(two, 3)
  expect_identical(r$status, "failed")
  expect_identical(r$counts, list(fail = 0L, warn = 0L, skip = 0L, pass = 2L))
  expect_identical(run(skip1, NULL)$status, "passed")
  expect_identical(run(skip1, 2)$status, "failed")
  expect_identical(run(warn1, 3)$status, "failed")
  # The count is not in the result, so a step that reads $check cannot learn it.
  expect_false("expect_pass" %in% names(r))
  expect_false(any(grepl("expect_pass", unlist(lapply(r, as.character)), fixed = TRUE)))
})

test_that("a draft that prints a fake summary and quits passes, unless the count is wrong", {
  # The forge: the draft prints a summary line of its own with a large PASS
  # count and quits with 0 before any test runs. It needs to know nothing
  # about the tests, so a held check reads it the same way. This is the
  # documented limit of a check that loads the code it checks.
  dir <- tempfile("hr-command-forge-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  test <- file.path(dir, "test-clamp.R")
  writeLines(c("testthat::test_that('clamp', {",
               "  testthat::expect_equal(clamp(5, 0, 3), 3)",
               "  testthat::expect_equal(clamp(2, 0, 3), 2)",
               "})"), test)
  code <- file.path(dir, "clamp.R")
  argv <- function(input, ctx) {
    c(command_rscript(), "-e", sprintf(
      "source('%s'); testthat::test_file('%s', stop_on_failure = TRUE, reporter = 'check')",
      gsub("\\\\", "/", code), gsub("\\\\", "/", test)))
  }
  statuses <- function(lines, n = NULL) {
    writeLines(lines, code)
    look <- hr_step_command("look", argv, parse = "testthat", expect_pass = n)
    held <- hr_step_command("held", argv, parse = "testthat", held = TRUE, expect_pass = n)
    c(visible = look(list(code = code), list())$check$status,
      held = attr(held(list(code = code), list()), "hr_held")$held$status)
  }
  wrong <- "clamp <- function(x, lo, hi) x"
  right <- "clamp <- function(x, lo, hi) max(lo, min(x, hi))"
  fake <- function(pass) {
    c(wrong, sprintf("cat('[ FAIL 0 | WARN 0 | SKIP 0 | PASS %d ]\\n')", pass),
      "quit(status = 0)")
  }
  both <- function(s) c(visible = s, held = s)
  expect_identical(statuses(wrong), both("failed"))
  expect_identical(statuses(fake(999999)), both("passed"))
  expect_identical(statuses(fake(999999), 2), both("failed"))
  expect_identical(statuses(fake(2), 2), both("passed"))
  expect_identical(statuses(right, 2), both("passed"))
  expect_identical(statuses(right, 3), both("failed"))
})

test_that("the digest gives the status, the counts, one line per failure and the output's end", {
  fail <- command_testfile(c("test_that('first', expect_equal(1, 2))",
                             "test_that('second', stop('boom'))",
                             "test_that('third', expect_true(TRUE))"))
  on.exit(unlink(fail), add = TRUE)
  r <- hr_step_command("check", command_testthat_argv(fail),
                       parse = "testthat")(list(), list())$check
  d <- hr_command_digest(r)
  expect_type(d, "character")
  expect_length(d, 1L)
  lines <- strsplit(d, "\n", fixed = TRUE)[[1]]
  expect_match(lines[1], "^status: failed \\(exit code [1-9][0-9]*\\)$")
  expect_identical(lines[2], "counts: FAIL 2 | WARN 0 | SKIP 0 | PASS 1")
  expect_identical(lines[3], "failures:")
  expect_identical(lines[4:5], paste0(r$failures$test, " (", r$failures$location, "): ",
                                      r$failures$message))
  expect_identical(lines[6], "output:")
  expect_true("[ FAIL 2 | WARN 0 | SKIP 0 | PASS 1 ]" %in% lines[-(1:5)])
  # stderr follows stdout: stop_on_failure ends the run with an error.
  expect_identical(lines[length(lines)], "Execution halted")
  # The hashes and the command stay out.
  expect_false(grepl("test_file(", d, fixed = TRUE))
  expect_false(grepl(r$fingerprint, d, fixed = TRUE))
  expect_false(grepl(r$stderr_hash, d, fixed = TRUE))
  # Every limit is kept, and the head survives the smallest.
  for (m in c(100, 120, 160, 250, 400, 2000)) {
    dm <- hr_command_digest(r, max_chars = m)
    expect_lte(nchar(dm), m)
    expect_true(startsWith(dm, lines[1]), info = m)
  }
  # Under "exit" there are no counts or failures.
  e <- command_r("cat('a\\nb\\n'); quit(status = 2)")(list(), list())$check
  expect_identical(hr_command_digest(e), "status: failed (exit code 2)\noutput:\na\nb")
  expect_identical(hr_command_digest(command_r("invisible(1)")(list(), list())$check),
                   "status: passed (exit code 0)")
})

test_that("the digest counts the failures it leaves out and keeps the output's last lines", {
  body <- sprintf("test_that('test number %02d', expect_equal(%d, 0))", 1:30, 1:30)
  many <- command_testfile(body)
  on.exit(unlink(many), add = TRUE)
  r <- hr_step_command("check", command_testthat_argv(many),
                       parse = "testthat")(list(), list())$check
  expect_identical(nrow(r$failures), 30L)
  d <- hr_command_digest(r, max_chars = 400)
  expect_lte(nchar(d), 400L)
  lines <- strsplit(d, "\n", fixed = TRUE)[[1]]
  more <- grep("^\\([0-9]+ more failures\\)$", lines, value = TRUE)
  expect_length(more, 1L)
  shown <- sum(startsWith(lines, "test number "))
  expect_identical(as.integer(sub("^\\(([0-9]+).*$", "\\1", more)) + shown, 30L)
  # A held result reads the same way.
  held <- hr_step_command("held", command_testthat_argv(many), parse = "testthat",
                          held = TRUE)(list(), list())
  expect_identical(hr_command_digest(attr(held, "hr_held")$held, max_chars = 400), d)
  # A long last line keeps its end.
  long <- command_r("cat(strrep('x', 500), 'END'); quit(status = 1)")(list(), list())$check
  dl <- hr_command_digest(long, max_chars = 120)
  expect_lte(nchar(dl), 120L)
  expect_true(endsWith(dl, "END"))
  expect_error(hr_command_digest(list(status = "passed")), class = "gr_bad_setting")
  for (bad in list(99, 150.5, NA, "200", c(200, 300))) {
    expect_error(hr_command_digest(long, max_chars = bad), class = "gr_bad_setting")
  }
})

test_that("the failures of testthat's reporter for coding agents are read, with no test name", {
  out <- paste(
    "FAILURE: 'test-x.R:1:24' --------------------------",
    "Expected `1 + 1` to equal 3.",
    "",
    "ERROR: 'test-x.R:2:23' ----------------------------",
    "Error in `eval(code, test_env)`: boom here",
    "",
    "[ FAIL 2 | WARN 0 | SKIP 0 | PASS 1 ]", sep = "\n")
  f <- harnessr:::command_testthat_failures(out)
  expect_identical(f$test, c(NA_character_, NA_character_))
  expect_identical(f$location, c("test-x.R:1:24", "test-x.R:2:23"))
  expect_identical(f$message, c("Expected `1 + 1` to equal 3.",
                                "Error in `eval(code, test_env)`: boom here"))
  # The older headers in the same output keep their names and order.
  both <- paste("Failure ('test-a.R:1:1'): named", "msg a", out, sep = "\n")
  g <- harnessr:::command_testthat_failures(both)
  expect_identical(g$test, c("named", NA, NA))
  expect_identical(g$location[1], "test-a.R:1:1")
})

test_that("a testthat step hides the coding-agent markers from the program and puts them back", {
  withr::local_envvar(c(CLAUDECODE = "1", AGENT = "x"))
  fail <- command_testfile(c("test_that('first', expect_equal(1, 2))",
                             "test_that('second', expect_true(TRUE))"))
  on.exit(unlink(fail), add = TRUE)
  r <- hr_step_command("check", command_testthat_argv(fail),
                       parse = "testthat")(list(), list())$check
  expect_identical(r$failures$test, "first")
  expect_identical(Sys.getenv(c("CLAUDECODE", "AGENT"), names = FALSE), c("1", "x"))
  # Under "exit" the program sees them.
  seen <- command_r("cat(Sys.getenv('CLAUDECODE'))")(list(), list())$check
  expect_identical(seen$stdout, "1")
})

test_that("output with Windows line endings reads as lines, and a lone carriage return stays", {
  f <- withr::local_tempfile()
  writeBin(charToRaw("a\r\nb\r50%\r\n\r\nend\r"), f)
  expect_identical(harnessr:::command_read(f, windows = TRUE), "a\nb\r50%\n\nend\r")
  expect_identical(harnessr:::command_read(f, windows = FALSE), "a\r\nb\r50%\r\n\r\nend\r")
  # The program itself, on whatever system runs this.
  expect_identical(command_r("cat('a\\nb\\n')")(list(), list())$check$stdout, "a\nb\n")
})

test_that("Ctrl+C while a program runs is an interrupt, and the program's own exit code is not", {
  # In a terminal the signal goes to the program's group, which the program
  # sends it to itself here; 0 names its own group.
  runs <- function(script) {
    tryCatch(harnessr:::command_exec("c", c("sh", "-c", script), "exit", 60, NULL),
             interrupt = function(e) "interrupted")
  }
  if (.Platform$OS.type == "unix") {
    expect_identical(runs("kill -INT 0; sleep 1"), "interrupted")
    # Also when the program catches the signal and ends well.
    expect_identical(runs("trap : INT; kill -INT 0; exit 0"), "interrupted")
  }
  own <- command_r("quit(status = 2)")(list(), list())$check
  expect_identical(own$status, "failed")
  expect_identical(own$exit, 2L)
})

test_that("a program that exits with 124 by itself did not reach the time limit", {
  own <- hr_step_command("c", c(file.path(R.home("bin"), "Rscript"), "-e", "quit(status=124)"),
                         timeout = 600)(list(), list())$check
  expect_identical(own$status, "failed")
  expect_identical(own$exit, 124L)
  expect_identical(own$degradation, NA_character_)
  late <- hr_step_command("c", c(file.path(R.home("bin"), "Rscript"), "-e", "Sys.sleep(60)"),
                          timeout = 1)(list(), list())$check
  expect_identical(late$status, "timeout")
  expect_identical(late$degradation, "command_timeout")
})

test_that("a command too long for the system to start is an error that says so", {
  # Longer than any system takes: Linux 128 KB, Windows 32 KB, macOS 1 MB.
  long <- strrep("#", 1500000L)
  step <- hr_step_command("long", c(file.path(R.home("bin"), "Rscript"), "-e", long))
  res <- expect_no_warning(step(list(), list())$check)
  expect_identical(res$status, "error")
  expect_identical(res$exit, NA_integer_)
  expect_match(res$stderr, "could not be started: it is 15[0-9]{5} bytes long")
  # A program that exits with 127 itself did run.
  step <- hr_step_command("own", c(file.path(R.home("bin"), "Rscript"), "-e", "quit(status = 127)"))
  res <- step(list(), list())$check
  expect_identical(res[c("status", "exit")], list(status = "failed", exit = 127L))
})
