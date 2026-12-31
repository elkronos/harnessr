# test-agent-resume.R: a stopped run resumes from its checkpoint and ends as
# an uninterrupted run would; a recorded run replays to the same patch with
# no model; another configuration is refused.
# awkward folder: no accent, since a C locale cannot name one

# Six turns: look around, fix f in two edits, look again, finish.
resume_script <- function() {
  list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
       ag_turn(ag_tc("c2", "search", pattern = "x + 0")),
       ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 0.5")),
       ag_turn(ag_tc("c4", "edit", path = "R/a.R", old_text = "x + 0.5", new_text = "x + 1")),
       ag_turn(ag_tc("c5", "view", path = "R/a.R")),
       "Fixed f.")
}

checkpoint_messages <- function(run_dir) {
  m <- readRDS(file.path(run_dir, "checkpoint.rds"))$messages
  vapply(m, function(x) paste(x$role, x$content, x$tool_call_id %||% ""), "")
}

test_that("a run stopped after step 3 resumes to the same end as one never stopped", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  whole <- ag_toy_run(resume_script(), repo = repo)
  expect_identical(whole$status, "passed")

  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  first <- ag_hook_client(resume_script(), function(n) {
    if (n == 3L) writeLines("stop", file.path(rd, "STOP"))
  })
  stopped <- ag_run(task, first, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  expect_identical(stopped$steps, 3L)
  expect_match(stopped$patch, "x + 0.5", fixed = TRUE)

  # The rest of the script, from the fourth request on.
  rest <- hr_script_client(resume_script()[4:6], fallback = function(m, p) "Done.")
  resumed <- ag_resume(rd, rest)
  expect_identical(resumed$status, "passed")
  expect_identical(resumed$steps, whole$steps)
  expect_identical(resumed$patch, whole$patch)
  expect_identical(resumed$calls, whole$calls)
  expect_identical(resumed$resumes, 1L)
  expect_false(file.exists(file.path(rd, "STOP")))
  expect_true(file.exists(file.path(rd, "trace-resume-1.json")))
  expect_identical(checkpoint_messages(rd), checkpoint_messages(whole$run_dir))
})

test_that("a resumed run keeps to what is left of its caps", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  forever <- lapply(1:20, function(i) ag_turn(ag_tc(paste0("s", i), "search",
                                                     pattern = paste0("x", i))))
  cl <- ag_hook_client(forever, function(n) if (n == 3L) writeLines("stop", file.path(rd, "STOP")))
  cfg <- hr_config("automated", budget.max_steps = 5)
  first <- ag_run(task, cl, cfg, model = "mock-model", run_dir = rd)
  expect_identical(first$steps, 3L)
  res <- ag_resume(rd, hr_script_client(forever[4:20]))
  expect_identical(res$status, "budget")
  expect_identical(res$steps, 5L)
})

test_that("another configuration, or a run that is done, is refused", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  expect_error(ag_resume(res$run_dir, hr_script_client(list("a"))), class = "ag_not_resumable")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  cl <- ag_hook_client(ag_fix_script(), function(n) {
    if (n == 2L) writeLines("stop", file.path(rd, "STOP"))
  })
  stopped <- ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  expect_error(ag_resume(rd, hr_script_client(list("a")), config = hr_config("laptop")),
               class = "ag_config_mismatch")
  expect_error(ag_resume(tempdir(), hr_script_client(list("a"))), class = "gr_bad_setting")
})

test_that("a recorded run replays to an identical patch with no model", {
  skip_if_no_agent()
  res <- ag_toy_run(resume_script())
  expect_identical(res$status, "passed")
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  expect_identical(rp$patch, res$patch)
})

test_that("a run started without `model` replays to the same patch", {
  skip_if_no_agent()
  # run.json then has no model, and other fields whose names start with it.
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, hr_script_client(resume_script()), hr_config("automated"),
                run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "passed")
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
})

test_that("a replay that strays from the recorded tools stops", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  tf <- file.path(res$run_dir, "trace.json")
  tr <- jsonlite::fromJSON(tf, simplifyVector = FALSE)
  # Rename the recorded first tool event, so the replay finds another tool.
  for (i in seq_along(tr$steps)) {
    if (identical(tr$steps[[i]]$label, "event.tool")) {
      tr$steps[[i]]$detail$name <- "search"
      break
    }
  }
  writeLines(jsonlite::toJSON(tr, auto_unbox = TRUE, null = "null", digits = NA), tf)
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "error")
  expect_false(rp$same_patch)
})

test_that("checkpoints separate unknown spend from the amount already known", {
  withr::local_options(OutDec = ",")
  d <- withr::local_tempdir()
  ctx <- list(trace = hr_trace(), client = hr_mock_client(),
              sandbox = list(diff = function() ""), prior = list(spent_usd = 0.75))
  save_step <- function(ctx) {
    harnessr:::ag_checkpoint_save(list(step = 1L), ctx, d, trace = FALSE)
    readLines(file.path(d, "spent_usd.txt"))
  }
  expect_identical(save_step(ctx), "0.75")
  ctx$prior$spend_unknown <- TRUE
  expect_identical(save_step(ctx), "NA")
  saved <- readRDS(file.path(d, "checkpoint.rds"))
  expect_true(saved$spend_unknown)
  expect_equal(saved$spent_usd, 0.75)
})

test_that("approvals are recorded, and a replay takes them from the record", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "bash", command = "$NOPE; sed -i.bak 's/x + 0/x + 1/' R/a.R; rm R/a.R.bak")),
                 ag_turn(ag_tc("c2", "bash", command = "$OTHER")),
                 "Fixed f.")
  res <- ag_toy_run(script, config = hr_config("laptop", safety.sandbox = "copy"),
                    approve = function(call, reason) {
                      structure(grepl("NOPE", paste(unlist(call$arguments), collapse = " ")),
                                decided_by = "person")
                    })
  expect_identical(res$status, "passed")
  expect_length(res$approvals, 2L)
  expect_identical(vapply(res$approvals, `[[`, "", "decision"), c("allow", "deny"))
  expect_identical(res$approvals[[1]]$decided_by, "person")
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$approvals[[1]]$rule, "opaque")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "1 approved and 1 refused by a person", fixed = TRUE)
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  # A run where nobody was asked has none.
  expect_null(ag_toy_run(ag_fix_script())$approvals)
})

test_that("ag_run() refuses an approver that is not a function", {
  skip_if_no_agent()
  expect_error(ag_toy_run(ag_fix_script(), approve = TRUE), class = "gr_bad_setting")
})

test_that("loosened limits are in run.json, result.json and the report", {
  skip_if_no_agent()
  cfg <- hr_config("laptop", safety.sandbox = "copy", safety.network = TRUE,
                   overlay = list(budget.max_steps = 900L))
  expect_identical(cfg$safety_loosened, "safety.network")
  expect_identical(cfg$caps_raised, "budget.max_steps")
  res <- ag_toy_run(ag_fix_script(), config = cfg)
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_identical(meta$safety_loosened, "safety.network")
  expect_identical(meta$caps_raised, "budget.max_steps")
  expect_identical(res$safety_loosened, "safety.network")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "Safety settings looser than their defaults:</strong> safety.network", fixed = TRUE)
  expect_match(html, "raised by a model's overlay:</strong> budget.max_steps", fixed = TRUE)
  expect_identical(hr_config("automated")$safety_loosened, character(0))
})

test_that("a resume with an unpriced model says its dollar cap cannot act", {
  skip_if_no_agent()
  rd <- tempfile("ag-run-")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  stop_at_2 <- ag_hook_client(ag_fix_script(), function(n) {
    if (n == 2L) writeLines("stop", file.path(rd, "STOP"))
  })
  ag_run(task, stop_at_2, hr_config("automated"), model = "mock-model", run_dir = rd)
  testthat::local_mocked_bindings(ag_preflight = function(client, config, sandbox, ...) {
    list(sandbox = "copy", offline = TRUE, unpriced = TRUE)
  }, .package = "harnessr")
  res <- ag_resume(rd, hr_mock_client(function(m, p) "Done."))
  expect_true(jsonlite::fromJSON(file.path(rd, "run.json"))$usd_cap_unenforced)
  expect_true("budget.max_usd" %in% res$caps_off)
})

# A client that plays `script` and answers request `n` in `down` with a
# provider failure instead.
failing_client <- function(script, down, status = 503L) {
  n <- 0L
  asked <- 0L
  hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    if (asked %in% down) {
      return(gr_result(FALSE, error = "The provider is down.", status = status,
                       retryable = status %in% c(429L, 503L)))
    }
    n <<- n + 1L
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop",
                                          usage = list(input = 50L, output = 10L)))
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls,
              usage = list(input = 50L, output = 10L))
  })
}

test_that("loop.auto_resume carries a run past provider failures, at any step", {
  skip_if_no_agent()
  whole <- ag_toy_run(resume_script())
  for (at in c(1L, 3L, 6L)) {
    res <- ag_toy_run(NULL, client = failing_client(resume_script(), at),
                      config = hr_config("automated", loop.auto_resume = 1))
    expect_identical(res$status, "passed", label = paste("failure at request", at))
    expect_identical(res$patch, whole$patch)
    expect_identical(res$auto_resumes, 1L)
    expect_identical(res$resumes, 1L)
    log <- hr_decisions(res$trace)
    expect_true(any(log$point == "guard: auto_resume" & log$config_key == "loop.auto_resume"))
  }
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "Resumed by itself", fixed = TRUE)
})

test_that("a run does not resume by itself unless asked, nor past its number", {
  skip_if_no_agent()
  res <- ag_toy_run(NULL, client = failing_client(resume_script(), 2L))
  expect_identical(res$status, "error")
  expect_null(res$auto_resumes)
  res <- ag_toy_run(NULL, client = failing_client(resume_script(), 2:9),
                    config = hr_config("automated", loop.auto_resume = 2))
  expect_identical(res$status, "error")
  expect_identical(res$auto_resumes, 2L)
  expect_warning(cfg <- hr_config(loop.auto_resume = 4), "outside")
  expect_identical(cfg$values[["loop.auto_resume"]], 3L)
})

test_that("caps count across the resumes, and only a passing failure starts one", {
  skip_if_no_agent()
  res <- ag_toy_run(NULL, client = failing_client(resume_script(), 3L),
                    config = hr_config("automated", loop.auto_resume = 3, budget.max_steps = 4))
  expect_identical(res$status, "budget")
  expect_identical(res$steps, 4L)
  expect_identical(res$auto_resumes, 1L)
  on <- function(...) hr_config("automated", loop.auto_resume = 3, ...)
  # A refused key, a failed gate, denials and a guard each end the run.
  refused <- ag_toy_run(NULL, client = failing_client(resume_script(), 2L, status = 401L),
                        config = on())
  expect_identical(refused$status, "error")
  expect_null(refused$auto_resumes)
  expect_null(ag_toy_run(list("Done."), config = on(repair.rounds = 0,
                                                    guards.empty_patch = FALSE))$auto_resumes)
  push <- lapply(1:4, function(i) ag_turn(ag_tc(paste0("p", i), "bash", command = "git push")))
  denied <- ag_toy_run(push, config = on(safety.max_denials = 2))
  expect_identical(denied$status, "denied")
  expect_null(denied$auto_resumes)
})

# A run stopped after its first step, and a copy of its folder taken in the
# middle of its resume, as a kill then would leave it.
killed_resume <- function(env = parent.frame()) {
  rd <- file.path(withr::local_tempdir(.local_envir = env), "run")
  left <- file.path(withr::local_tempdir(.local_envir = env), "left")
  ag_run(ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy"),
         ag_hook_client(ag_fix_script(), function(n) writeLines("stop", file.path(rd, "STOP"))),
         hr_config("automated"), model = "mock-model", run_dir = rd)
  done <- ag_resume(rd, ag_hook_client(ag_fix_script()[2:3], function(n) {
    if (n != 2L) return(NULL)
    dir.create(left)
    file.copy(list.files(rd, full.names = TRUE, all.files = TRUE, no.. = TRUE), left, recursive = TRUE)
  }))
  list(done = done, left = left)
}

test_that("a run killed after a resume is not read by the result from before it", {
  skip_if_no_agent()
  k <- killed_resume()
  expect_identical(ag_result(k$done$run_dir)$status, "passed")
  expect_identical(jsonlite::fromJSON(file.path(k$left, "result.json"))$status, "stopped")
  expect_error(ag_result(k$left), "ag_resume", class = "gr_bad_setting")
  expect_error(ag_report(k$left), class = "gr_bad_setting")
  audit <- as.data.frame(ag_audit(k$left))
  expect_identical(audit$kind, "unfinished")
  expect_true(audit$flag)
  expect_true(is.na(audit$status))
  expect_true(is.na(ag_diagnose(k$left)$runs$status))
  # The folder is a copy: nobody is at work in it, and it can be finished.
  res <- ag_resume(k$left, hr_script_client(list("Fixed f.")))
  expect_identical(res$status, "passed")
  expect_identical(ag_result(k$left)$status, "passed")
  expect_identical(as.data.frame(ag_audit(k$left))$kind, "run")
})

test_that("a run that is still going is not resumed", {
  skip_if_no_agent()
  rd <- file.path(withr::local_tempdir(), "run")
  asked <- 0L
  other <- hr_mock_client(function(m, p) {
    asked <<- asked + 1L
    "Done."
  })
  got <- NULL
  res <- ag_run(ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy"),
                ag_hook_client(ag_fix_script(), function(n) {
                  if (n == 2L) got <<- tryCatch(ag_resume(rd, other), error = identity)
                }), hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_s3_class(got, "ag_run_busy")
  expect_identical(asked, 0L)
  expect_identical(res$status, "passed")
  expect_false(file.exists(file.path(rd, ".running")))
})

test_that("a claim on a run folder counts only while its process may be alive", {
  skip_if_no_agent()
  rd <- normalizePath(file.path(withr::local_tempdir()), winslash = "/")
  held <- file.path(rd, ".running")
  claim_of <- function(host, pid) {
    unlink(held, recursive = TRUE, expand = FALSE)
    dir.create(held)
    writeLines(rd, file.path(held, paste(host, pid, "x", sep = "_")))
  }
  take <- function() {
    claim <- harnessr:::ag_run_claim(rd)
    harnessr:::ag_run_release(claim)
    !file.exists(held)
  }
  here <- harnessr:::ag_run_host()
  # A process that has ended, and an earlier one that had this one's number.
  ended <- system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "-e", shQuote("cat(Sys.getpid())")),
                   stdout = TRUE)
  claim_of(here, ended[length(ended)])
  expect_true(take())
  claim_of(here, Sys.getpid())
  expect_true(take())
  # One on another machine cannot be asked about: a person removes it.
  claim_of("elsewhere", 1L)
  expect_error(take(), "delete '.*[.]running'", class = "ag_run_busy")
  expect_true(file.exists(held))
  unlink(held, recursive = TRUE, expand = FALSE)
  expect_true(take())
  expect_length(list.files(rd, all.files = TRUE, no.. = TRUE), 0L)
})

test_that("a claim holds between a UTF-8 session and one in a C locale", {
  in_c <- function(code) withr::with_locale(c(LC_CTYPE = "C"), code)
  here <- harnessr:::ag_run_host()
  # The text of a claim is the folder's name in UTF-8, whoever wrote it.
  claim <- file.path(withr::local_tempdir(), paste(here, Sys.getpid(), "elsewhere", sep = "_"))
  old <- harnessr:::ag_state$claims
  withr::defer(assign("claims", old, envir = harnessr:::ag_state))
  assign("claims", c(old, basename(claim)), envir = harnessr:::ag_state)
  name <- "/runs/caf\u00e9"
  bare <- rawToChar(charToRaw(name))
  writeBin(c(charToRaw(name), as.raw(10L)), claim)
  expect_false(harnessr:::ag_run_owner_gone(claim, name))
  expect_false(in_c(harnessr:::ag_run_owner_gone(claim, bare)))
  expect_true(in_c(harnessr:::ag_run_owner_gone(claim, paste0(bare, "2"))))

  # The file functions of Windows take no bare name in a C locale.
  skip_on_os("windows")
  rd <- file.path(normalizePath(withr::local_tempdir(), winslash = "/"), "caf\u00e9")
  rd <- rawToChar(charToRaw(rd))
  dir.create(rd)
  take <- function() harnessr:::ag_run_claim(rd)
  first <- take()
  expect_error(in_c(take()), class = "ag_run_busy")
  expect_true(file.exists(first))
  harnessr:::ag_run_release(first)
  second <- in_c(take())
  expect_identical(readBin(second, "raw", 4096L), c(charToRaw(rd), as.raw(10L)))
  expect_error(take(), class = "ag_run_busy")
  harnessr:::ag_run_release(second)
  expect_length(list.files(rd, all.files = TRUE, no.. = TRUE), 0L)
})

test_that("giving up a claim leaves the claim that another process makes meanwhile", {
  rd <- normalizePath(withr::local_tempdir(), winslash = "/")
  held <- file.path(rd, ".running")
  claim <- harnessr:::ag_run_claim(rd)
  # The second claim comes as soon as the first one's file is gone.
  second <- NULL
  between <- new.env(parent = asNamespace("harnessr"))
  between$file.remove <- function(...) {
    ok <- base::file.remove(...)
    if (is.null(second)) second <<- tryCatch(harnessr:::ag_run_claim(rd), ag_run_busy = identity)
    ok
  }
  release <- harnessr:::ag_run_release
  environment(release) <- between
  release(claim)
  # Windows gives no name that is taken, by an empty folder either: the second
  # is refused there, and the first folder goes.
  if (inherits(second, "ag_run_busy")) {
    expect_identical(.Platform$OS.type, "windows")
  } else {
    expect_true(file.exists(second))
    expect_error(harnessr:::ag_run_claim(rd), class = "ag_run_busy")
    harnessr:::ag_run_release(second)
  }
  expect_false(file.exists(held))
  expect_length(list.files(rd, all.files = TRUE, no.. = TRUE), 0L)
})

test_that("a run that failed before its first step has a report, and a resume says why it cannot go on", {
  local_mocked_bindings(ag_run_baseline = function(ctx) stop("disk full"), .package = "harnessr")
  cfg <- hr_config("automated", verifier.baseline = TRUE)
  res <- ag_toy_run(ag_fix_script(), config = cfg)
  expect_identical(res$status, "error")
  expect_identical(res$error_kind, "baseline")
  page <- file.path(res$run_dir, "report.html")
  expect_true(file.exists(page))
  expect_match(paste(readLines(page, warn = FALSE, encoding = "UTF-8"), collapse = "\n"),
               "baseline failed: disk full", fixed = TRUE)
  err <- expect_error(ag_resume(res$run_dir, hr_script_client(list("a"))), class = "ag_not_resumable")
  expect_match(conditionMessage(err), "disk full", fixed = TRUE)
  expect_match(conditionMessage(err), "Start a new run", fixed = TRUE)
  expect_error(ag_replay(res$run_dir), class = "ag_not_resumable")
  # Any other folder is still no run folder.
  expect_error(ag_resume(withr::local_tempdir(), hr_script_client(list("a"))), class = "gr_bad_setting")
  # A report that cannot be written does not hide the first error.
  local_mocked_bindings(ag_report = function(...) stop("no room for a page"), .package = "harnessr")
  expect_warning(res <- ag_toy_run(ag_fix_script(), config = cfg), "no room for a page", fixed = TRUE)
  expect_identical(res$stop_reason, "baseline failed: disk full")
})

test_that("a checkpoint that cannot take its place stops the run", {
  rd <- tempfile("ag-run-")
  real <- harnessr:::ag_rename_over
  local_mocked_bindings(ag_rename_over = function(from, to) real(from, to, pauses = 0), .package = "harnessr")
  # A folder that is not empty has the checkpoint's name, so no rename can
  # give it to the file.
  block <- function(n) {
    if (n != 1L) return(invisible(NULL))
    unlink(file.path(rd, "checkpoint.rds"), expand = FALSE)
    dir.create(file.path(rd, "checkpoint.rds", "held"), recursive = TRUE)
  }
  cl <- ag_hook_client(ag_fix_script(), block)
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- withCallingHandlers(
    ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = rd),
    warning = function(w) invokeRestart("muffleWarning"))
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "checkpoint", fixed = TRUE)
  expect_true(file.exists(file.path(rd, "result.json")))
  # The state that could not take its place is kept for a resume.
  expect_true(file.exists(file.path(rd, ".checkpoint.rds")))
  # What was spent is on file all the same.
  expect_true(file.exists(file.path(rd, "spent_usd.txt")))
})

# A run of searches under a cap of 6 calls, whose checkpoint cannot be
# replaced from its fourth request on.
stuck_run <- function(rd) {
  forever <- lapply(1:20, function(i) ag_turn(ag_tc(paste0("s", i), "search", pattern = paste0("x", i))))
  real <- harnessr:::ag_rename_over
  asked <- 0L
  local_mocked_bindings(ag_rename_over = function(from, to) {
    if (asked >= 4L) FALSE else real(from, to)
  }, .package = "harnessr")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  expect_warning(
    res <- ag_run(task, ag_hook_client(forever, function(n) asked <<- n),
                  hr_config("automated", budget.max_calls = 6), model = "mock-model", run_dir = rd),
    "last checkpoint", fixed = TRUE)
  expect_identical(res$status, "error")
  expect_equal(c(res$calls, readRDS(file.path(rd, "checkpoint.rds"))$calls), c(4, 3))
  sent <- 0L
  list(res = res, sent = function() sent, client = ag_hook_client(forever[5:20], function(n) sent <<- n))
}

test_that("a resume after a checkpoint that could not be replaced goes on from the latest state", {
  rd <- tempfile("ag-run-")
  k <- stuck_run(rd)
  res <- ag_resume(rd, k$client)
  expect_identical(res$status, "budget")
  expect_identical(res$calls, 6L)
  expect_identical(k$sent(), 2L)
  expect_equal(readRDS(file.path(rd, "checkpoint.rds"))$calls, 6)
  expect_false(file.exists(file.path(rd, ".checkpoint.rds")))
  # The reply to the fourth request is in the conversation.
  expect_true(any(grepl("s4", checkpoint_messages(rd), fixed = TRUE)))
})

test_that("a resume from an older checkpoint counts what the result says was used", {
  rd <- tempfile("ag-run-")
  k <- stuck_run(rd)
  # Cut short, as by a kill, or gone.
  writeBin(as.raw(1:9), file.path(rd, ".checkpoint.rds"))
  res <- ag_resume(rd, k$client)
  expect_identical(res$status, "budget")
  expect_identical(c(res$calls, k$sent()), c(6L, 2L))
  expect_gte(res$steps, 6L)

  # The spending on file counts as well, for a run killed before its result.
  cp <- list(calls = 3, step = 3L, spent_usd = 0.1)
  d <- tempfile("spent-")
  dir.create(d)
  floor_of <- function(result = NULL) harnessr:::ag_checkpoint_floor(cp, result, d)
  expect_identical(floor_of(), cp)
  writeLines("0.1", file.path(d, "spent_usd.txt"))
  expect_identical(floor_of(list(calls = 3L, steps = 3L, spent_known_usd = 0.1)), cp)
  writeLines("0.25", file.path(d, "spent_usd.txt"))
  expect_equal(floor_of()$spent_usd, 0.25)
  expect_equal(floor_of(list(calls = 5L, steps = 4L, spent_known_usd = 0.3))[c("calls", "step", "spent_usd")],
               list(calls = 5, step = 4L, spent_usd = 0.3))
})

test_that("a run whose first checkpoint could not take its place resumes", {
  rd <- tempfile("ag-run-")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  cfg <- hr_config("automated")
  local({
    local_mocked_bindings(ag_rename_over = function(from, to) FALSE, .package = "harnessr")
    expect_warning(res <- ag_run(task, hr_script_client(ag_fix_script()[1]), cfg, model = "mock-model", run_dir = rd),
                   "last checkpoint", fixed = TRUE)
    expect_identical(c(res$status, res$calls), c("error", "1"))
  })
  expect_true(file.exists(file.path(rd, ".checkpoint.rds")))
  expect_false(file.exists(file.path(rd, "checkpoint.rds")))
  # Killed at that point: the same folder with no result.
  killed <- tempfile("ag-run-")
  dir.create(killed)
  file.copy(list.files(rd, full.names = TRUE, all.files = TRUE, no.. = TRUE), killed, recursive = TRUE)
  unlink(file.path(killed, c("result.json", "trace.json", "patch.diff", "report.html")), expand = FALSE)
  expect_error(ag_result(killed), "ag_resume() finishes a killed run", fixed = TRUE)
  torn <- tempfile("ag-run-")
  dir.create(torn)
  file.copy(file.path(rd, "run.json"), torn)
  writeBin(as.raw(1:9), file.path(torn, ".checkpoint.rds"))

  # The run is claimed before it is read, so two resumes cannot share it.
  claim <- harnessr:::ag_run_claim(killed)
  expect_error(ag_resume(killed, hr_script_client(ag_fix_script()[-1])), class = "ag_run_busy")
  harnessr:::ag_run_release(claim)
  for (d in c(rd, killed)) {
    res <- ag_resume(d, hr_script_client(ag_fix_script()[-1]))
    expect_identical(res$status, "passed")
    # The first request was paid for and is counted.
    expect_equal(res$calls, length(ag_fix_script()))
    expect_true(file.exists(file.path(d, "checkpoint.rds")))
    expect_false(file.exists(file.path(d, ".checkpoint.rds")))
  }

  # A resume killed there leaves the result of the segment before.
  expect_false(harnessr:::ag_result_old(rd, list(resumes = 1L)))
  file.rename(file.path(rd, "checkpoint.rds"), file.path(rd, ".checkpoint.rds"))
  expect_true(harnessr:::ag_result_old(rd, list(resumes = 0L)))
  # One cut short is no checkpoint.
  expect_error(ag_resume(torn, hr_script_client(list("a"))), "not a run folder with a checkpoint", fixed = TRUE)
  expect_error(ag_result(torn), "No result.json in '[^']*'\\.$")
})

test_that("run.json holds the approval list a resume was given", {
  skip_if_no_agent()
  rd <- tempfile("ag-run-")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  first <- ag_hook_client(resume_script(), function(n) {
    if (n == 3L) writeLines("stop", file.path(rd, "STOP"))
  })
  ag_run(task, first, hr_config("automated"), model = "mock-model", run_dir = rd)
  meta <- function() jsonlite::read_json(file.path(rd, "run.json"))
  before <- meta()
  expect_null(before$approve_rules)
  rules <- ag_approve_rules("make")
  resumed <- ag_resume(rd, hr_script_client(resume_script()[4:6]), approve_rules = rules)
  expect_identical(resumed$status, "passed")
  expect_identical(unname(unlist(meta()$approve_rules$commands)), "make")
  expect_identical(meta()[names(before)], before)
})
