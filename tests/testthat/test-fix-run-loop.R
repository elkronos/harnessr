# test-fix-run-loop.R: fixes in the agent run and its loop (R/agent-run.R,
# R/agent-loop.R). A run stopped in the middle of a step resumes with every
# tool call answered; a replay stays in step after a policy denial and
# applies set_parameter again; the best attempt kept when repair runs out is
# ranked by passes before failures; and a run the harness itself judged
# (task_invalid, secret_in_output) is not resumable.

local_fix_tool <- function(name, ..., env = parent.frame()) {
  ag_tool(name, ...)
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[[name]] <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  }, envir = env)
  name
}

# What a client was sent: the requests of a mock client, as lists of
# messages.
fix_recording_client <- function(script) {
  seen <- list()
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    seen[[n]] <<- messages
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop",
                                          usage = list(input = 50L, output = 10L)))
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls,
              usage = list(input = 50L, output = 10L))
  })
  list(client = cl, seen = function() seen)
}

# The ids of the tool calls of `messages` that have no tool message.
fix_open_calls <- function(messages) {
  asked <- unlist(lapply(messages, function(m) {
    if (identical(m$role, "assistant")) vapply(m$tool_calls %||% list(), function(c) c$id, "")
  }))
  answered <- unlist(lapply(messages, function(m) if (identical(m$role, "tool")) m$tool_call_id))
  setdiff(asked, answered)
}

# A test gate for the runs below whose tests only have to pass: it looks
# for the fixed line in R/a.R and prints the summary line a testthat run
# ends with, which is all the gate reads of one, and it starts quicker than
# a testthat run. The tests of which attempt is kept run testthat itself:
# there the counts are the point.
fix_quick_gate <- function() {
  c(file.path(R.home("bin"), "Rscript"), "--vanilla", "-e", paste0(
    "ok <- any(grepl('x + 1', readLines('R/a.R'), fixed = TRUE)); ",
    "cat(sprintf('[ FAIL %d | WARN 0 | SKIP 0 | PASS %d ]\\n', !ok, ok)); ",
    "quit(status = if (ok) 0L else 1L)"))
}

# ---- A run stopped inside a step resumes with every call answered ----------

test_that("open tool calls of the last assistant message are answered, in place", {
  skip_if_no_agent()
  close <- harnessr:::ag_close_open_calls
  call <- function(id) list(id = id, name = "view", arguments = "{}")
  base <- list(list(role = "system", content = "s"), list(role = "user", content = "u"))
  whole <- c(base, list(list(role = "assistant", content = "", tool_calls = list(call("a"))),
                        list(role = "tool", tool_call_id = "a", content = "ok")))
  # Nothing open: the conversation is returned as it was.
  expect_identical(close(whole), list(messages = whole, n = 0L))
  expect_identical(close(base), list(messages = base, n = 0L))
  cut <- c(whole, list(list(role = "assistant", content = "",
                            tool_calls = list(call("c1"), call("c2"), call("c3"))),
                       list(role = "tool", tool_call_id = "c1", content = "one")))
  out <- close(cut)
  expect_identical(out$n, 2L)
  expect_length(fix_open_calls(out$messages), 0L)
  tail3 <- utils::tail(out$messages, 3L)
  expect_identical(vapply(tail3, function(m) m$tool_call_id, ""), c("c1", "c2", "c3"))
  expect_identical(tail3[[1]]$content, "one")
  expect_match(tail3[[2]]$content, "interrupted before this call returned", fixed = TRUE)
  expect_match(tail3[[2]]$content, "may or may not have taken effect", fixed = TRUE)
  # A message after the results stays after the notes.
  late <- c(cut, list(list(role = "user", content = "go on")))
  out2 <- close(late)
  expect_identical(vapply(out2$messages, function(m) m$role, ""),
                   c("system", "user", "assistant", "tool", "assistant", "tool", "tool", "tool",
                     "user"))
  # No result at all: the notes follow the assistant message.
  none <- c(base, list(list(role = "assistant", content = "", tool_calls = list(call("z")))))
  out3 <- close(none)
  expect_identical(out3$n, 1L)
  expect_identical(out3$messages[[4]]$tool_call_id, "z")
})

test_that("a repeated or missing call id does not hide an open call", {
  skip_if_no_agent()
  close <- harnessr:::ag_close_open_calls
  call <- function(id) list(id = id, name = "view", arguments = "{}")
  roles <- function(x) vapply(x, function(m) m$role, "")
  note <- "interrupted before this call returned"
  # Two calls with one id, one result: one call is still open.
  twice <- list(list(role = "user", content = "u"),
                list(role = "assistant", content = "", tool_calls = list(call("x"), call("x"))),
                list(role = "tool", tool_call_id = "x", content = "one"))
  out <- close(twice)
  expect_identical(out$n, 1L)
  expect_identical(roles(out$messages), c("user", "assistant", "tool", "tool"))
  expect_identical(out$messages[[3]]$content, "one")
  expect_identical(out$messages[[4]]$tool_call_id, "x")
  expect_match(out$messages[[4]]$content, note, fixed = TRUE)
  # Answered once, it stays answered.
  expect_identical(close(out$messages), list(messages = out$messages, n = 0L))
  # Both answered: nothing to do.
  both <- c(twice, list(list(role = "tool", tool_call_id = "x", content = "two")))
  expect_identical(close(both), list(messages = both, n = 0L))
  # Calls without an id, one result without an id: one call is still open.
  bare <- list(list(role = "user", content = "u"),
               list(role = "assistant", content = "",
                    tool_calls = list(list(name = "view", arguments = "{}"),
                                      list(name = "view", arguments = "{}"))),
               list(role = "tool", content = "one"))
  out2 <- close(bare)
  expect_identical(out2$n, 1L)
  expect_identical(roles(out2$messages), c("user", "assistant", "tool", "tool"))
  expect_match(out2$messages[[4]]$content, note, fixed = TRUE)
  expect_identical(close(out2$messages)$n, 0L)
  # A result with another id answers neither call.
  other <- list(list(role = "assistant", content = "", tool_calls = list(call("x"), call("y"))),
                list(role = "tool", tool_call_id = "q", content = "stray"))
  expect_identical(close(other)$n, 2L)
})

test_that("a run interrupted inside a step resumes with no tool call left unanswered", {
  skip_if_no_agent()
  local_fix_tool("fix_interrupts", function() {
    stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  }, "Signals an interrupt, as Ctrl-C during a long call does.")
  cfg <- hr_config("automated", tools.extra = "fix_interrupts")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = fix_quick_gate(), id = "toy")
  rd <- tempfile("ag-run-")
  script <- list(ag_turn(ag_tc("c1", "view", path = "R/a.R"),
                         list(id = "c2", name = "fix_interrupts", arguments = "{}"),
                         ag_tc("c3", "view", path = "R/a.R")))
  stopped <- ag_run(task, hr_script_client(script), cfg, model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  expect_identical(stopped$stop_reason, "interrupt")
  # The checkpoint is as the run left it: two calls without a result.
  expect_setequal(fix_open_calls(readRDS(file.path(rd, "checkpoint.rds"))$messages),
                  c("c2", "c3"))

  rec <- fix_recording_client(list(
    ag_turn(ag_tc("c4", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
    "Fixed f."))
  resumed <- ag_resume(rd, rec$client, config = cfg)
  first <- rec$seen()[[1]]
  expect_length(fix_open_calls(first), 0L)
  notes <- Filter(function(m) identical(m$role, "tool") && m$tool_call_id %in% c("c2", "c3"), first)
  expect_length(notes, 2L)
  expect_match(notes[[1]]$content, "interrupted before this call returned", fixed = TRUE)
  expect_identical(resumed$status, "passed")
  ev <- hr_trace_events(resumed$trace)
  expect_true(any(grepl("guard=open_tool_calls", ev$detail, fixed = TRUE)))
})

# ---- Replay after a policy denial -----------------------------------------

test_that("the replay queue leaves out calls the policy denied", {
  skip_if_no_agent()
  step <- function(label, ...) list(label = label, detail = list(...))
  trace <- list(steps = list(
    step("event.policy", action = "edit", decision = "deny", call_id = "d1"),
    step("event.tool", name = "edit", call_id = "d1", status = "denied", observation = "Denied"),
    step("call"),
    step("event.policy", action = "edit", decision = "allow", call_id = "e1"),
    step("event.tool", name = "edit", call_id = "e1", status = "ok", observation = "Edited"),
    # A tool event with no policy event of its own (an older trace) is kept.
    step("event.tool", name = "view", call_id = "v1", status = "ok", observation = "Seen")))
  q <- harnessr:::ag_recorded_observations(trace)
  expect_identical(vapply(q, function(r) r$observation, ""), c("Edited", "Seen"))
})

test_that("a run with a policy denial replays to the same end and patch", {
  skip_if_no_agent()
  script <- list(
    ag_turn(ag_tc("d1", "edit", path = "tests/testthat/test-a.R", old_text = "2))",
                  new_text = "1))")),
    ag_turn(ag_tc("e1", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
    "Fixed f.")
  res <- ag_toy_run(script, test = fix_quick_gate())
  expect_identical(res$status, "passed")
  expect_identical(res$denials, 1L)
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  expect_identical(rp$patch, res$patch)
})

test_that("a replay applies set_parameter again", {
  skip_if_no_agent()
  cfg <- hr_config("automated", params.model_may_set = TRUE,
                   params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9)))
  script <- list(
    ag_turn(ag_tc("p1", "set_parameter", setting = "context.trigger_fraction", value = 0.85,
                  reason = "The task reads many files.")),
    ag_turn(ag_tc("e1", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
    "Fixed f.")
  res <- ag_toy_run(script, config = cfg, test = fix_quick_gate())
  expect_identical(res$status, "passed")
  # The tool runs in the replay only if the replay calls it: count its runs.
  runs <- 0L
  entry <- harnessr:::ag_state$tools[["set_parameter"]]
  fn <- entry$fn
  entry$fn <- function(args, ctx) {
    runs <<- runs + 1L
    out <- fn(args, ctx)
    expect_identical(ctx$live[["context.trigger_fraction"]], 0.85)
    out
  }
  reg <- harnessr:::ag_state$tools
  reg[["set_parameter"]] <- entry
  assign("tools", reg, envir = harnessr:::ag_state)
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[["set_parameter"]]$fn <- fn
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  rp <- ag_replay(res$run_dir)
  expect_identical(runs, 1L)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
})

# ---- Which attempt is the best --------------------------------------------

test_that("attempts are ranked by passes, then failures, then the later one", {
  skip_if_no_agent()
  better <- harnessr:::ag_attempt_better
  a <- function(verdict, passed, fails) list(verdict = verdict, passed = passed, fails = fails)
  big <- .Machine$integer.max
  # Code that throws everywhere (few failures, no pass) loses to code that runs.
  expect_true(better(a("failed", 1L, 4L), a("failed", 0L, 3L)))
  expect_false(better(a("failed", 0L, 3L), a("failed", 1L, 4L)))
  # Equal passes: fewer failures; all equal: the later attempt.
  expect_true(better(a("failed", 2L, 1L), a("failed", 2L, 2L)))
  expect_false(better(a("failed", 2L, 2L), a("failed", 2L, 1L)))
  expect_true(better(a("failed", 2L, 1L), a("failed", 2L, 1L)))
  # An attempt the tests could not judge loses to any they could; two such
  # attempts: the later.
  expect_false(better(a("error", NA_integer_, big), a("failed", 0L, 5L)))
  expect_true(better(a("failed", 0L, 5L), a("error", NA_integer_, big)))
  expect_true(better(a("error", NA_integer_, big), a("error", NA_integer_, big)))
  # A best attempt saved before passes were recorded: failures decide.
  expect_true(better(a("failed", 1L, 1L), list(verdict = "failed", fails = 2L)))
  expect_false(better(a("failed", 5L, 3L), list(verdict = "failed", fails = 2L)))
  # The rule before, kept as an option: failures alone, the earliest on a tie.
  expect_false(better(a("failed", 1L, 4L), a("failed", 0L, 3L), by = "fails"))
  expect_false(better(a("failed", 2L, 1L), a("failed", 2L, 1L), by = "fails"))
  expect_true(better(a("failed", 0L, 1L), a("failed", 9L, 2L), by = "fails"))
})

fix_repair_run <- function(script, best_by = "passed") {
  files <- list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0(
      "test_that('one', { expect_type(f(1), 'double'); expect_equal(f(1), 2) })\n",
      "test_that('two', { expect_type(f(2), 'double'); expect_equal(f(2), 3) })\n",
      "test_that('three', { expect_type(f(3), 'double'); expect_equal(f(3), 4) })\n"))
  sb <- ag_sandbox(harnessr:::ag_toy_repo(files))
  withr::defer(sb$dispose(), envir = parent.frame())
  cl <- hr_script_client(script, fallback = function(messages, params) "Done.")
  tr <- hr_trace(governor = hr_governor(max_steps = 30))
  ctx <- harnessr:::ag_loop_ctx(cl, sb, tr, model = "mock-model", context_tokens = 100000L,
                                test_argv = harnessr:::ag_toy_test_argv(sb),
                                repair_rounds = 1L, best_by = best_by, timeout = 120)
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Make the tests pass.")))
  list(state = harnessr:::ag_loop_react_min(st, ctx), sandbox = sb)
}
fix_edit <- function(id, old, new) {
  ag_turn(ag_tc(id, "edit", path = "R/a.R", old_text = old, new_text = new))
}

test_that("an attempt that throws everywhere is not kept over one that runs", {
  skip_if_no_agent()
  # Round 1 throws in every block: 3 failed, 0 passed. Round 2 runs and is
  # wrong: 3 failed, 3 passed. The run keeps round 2.
  script <- list(fix_edit("e1", "x + 0", "stop('broken')"), "Tried.",
                 fix_edit("e2", "stop('broken')", "x + 0.5"), "Tried again.")
  r <- fix_repair_run(script)
  expect_identical(r$state$status, "failed")
  expect_identical(r$state$stop_reason, "repair_rounds")
  expect_identical(vapply(r$state$rounds, `[[`, 0L, "fails"), c(3L, 3L))
  expect_identical(r$state$best$round, 2L)
  expect_identical(r$state$best$passed, 3L)
  expect_identical(r$sandbox$read("R/a.R"), "f <- function(x) x + 0.5\n")
  # The rule before is still there to measure: it keeps round 1.
  old <- fix_repair_run(script, best_by = "fails")
  expect_identical(old$state$best$round, 1L)
  expect_identical(old$sandbox$read("R/a.R"), "f <- function(x) stop('broken')\n")
  expect_error(harnessr:::ag_loop_ctx(NULL, r$sandbox, NULL, context_tokens = 1L,
                                      best_by = "other"), "should be one of")
})

# A whole run, through ag_run(), with one repair round: round 1 throws in
# every block (3 failed, 0 passed), round 2 runs and is wrong (3 failed, 3
# passed). Returns the R/a.R line the kept patch adds.
fix_kept_line <- function(config) {
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0(
      "test_that('one', { expect_type(f(1), 'double'); expect_equal(f(1), 2) })\n",
      "test_that('two', { expect_type(f(2), 'double'); expect_equal(f(2), 3) })\n",
      "test_that('three', { expect_type(f(3), 'double'); expect_equal(f(3), 4) })\n")))
  task <- ag_task(repo, "Make the tests pass.", test = "testthat", id = "rank")
  script <- list(fix_edit("e1", "x + 0", "stop('broken')"), "Tried.",
                 fix_edit("e2", "stop('broken')", "x + 0.5"), "Tried again.")
  cl <- hr_script_client(script, fallback = function(messages, params) "Done.")
  res <- ag_run(task, cl, config, model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "repair_rounds")
  added <- grep("^[+]f <- ", strsplit(paste(res$patch, collapse = "\n"), "\n", fixed = TRUE)[[1]],
                value = TRUE)
  sub("^[+]", "", added)
}

test_that("ag_run() ranks attempts by the rule its configuration holds", {
  skip_if_no_agent()
  cfg <- hr_config("automated", repair.rounds = 1L)
  # No key in the configuration (one saved before the key existed): passes first.
  cfg$values[["repair.best_by"]] <- NULL
  expect_identical(fix_kept_line(cfg), "f <- function(x) x + 0.5")
  # The same with the key at its default. The other value is the next
  # test's: the two together show that the value a configuration holds
  # reaches the loop.
  cfg$values[["repair.best_by"]] <- "passed"
  expect_identical(fix_kept_line(cfg), "f <- function(x) x + 0.5")
})

test_that("repair.best_by set through hr_config() reaches the run", {
  skip_if_no_agent()
  cfg <- hr_config("automated", repair.rounds = 1L, repair.best_by = "fails")
  expect_identical(cfg$values[["repair.best_by"]], "fails")
  expect_identical(fix_kept_line(cfg), "f <- function(x) stop('broken')")
  expect_identical(hr_config("automated")$values[["repair.best_by"]], "passed")
  expect_error(hr_config("automated", repair.best_by = "other"), "repair.best_by")
})

test_that("repair.best_by is a setting a person sets, hashed only off its default", {
  base <- hr_config("automated", repair.rounds = 1L)
  # At its default the key leaves the hash alone: a configuration saved
  # before the key existed still matches, so its runs still resume.
  before <- base
  before$values[["repair.best_by"]] <- NULL
  expect_identical(hr_config_hash(base), hr_config_hash(before))
  expect_identical(hr_config_hash(hr_config("automated", repair.rounds = 1L,
                                            repair.best_by = "passed")),
                   hr_config_hash(base))
  # The earlier rule is a different configuration.
  expect_false(identical(hr_config_hash(hr_config("automated", repair.rounds = 1L,
                                                  repair.best_by = "fails")),
                         hr_config_hash(base)))
  # A model may not set it, and no overlay may open it to one.
  expect_error(hr_config("automated", params.model_may_set = TRUE,
                         params.model_bounds = list(repair.best_by = c("passed", "fails"))),
               "repair.best_by, which a model may not set", class = "gr_bad_setting")
  expect_identical(harnessr:::config_schema()[["repair.best_by"]]$who, "user")
  # The guide states the rule the default applies.
  guide <- test_path("..", "..", "vignettes", "agent.Rmd")
  skip_if_not(file.exists(guide), "the vignette sources are not installed")
  text <- paste(readLines(guide, warn = FALSE), collapse = " ")
  expect_false(grepl("the one with the fewest failures", text, fixed = TRUE))
  expect_match(text, "most passed expectations", fixed = TRUE)
  expect_match(text, "repair.best_by", fixed = TRUE)
})

test_that("attempts that tie keep the later work", {
  skip_if_no_agent()
  r <- fix_repair_run(list(fix_edit("e1", "x + 0", "x + 5"), "Tried.",
                           fix_edit("e2", "x + 5", "x + 6"), "Tried again."))
  expect_identical(r$state$status, "failed")
  expect_identical(r$state$best$round, 2L)
  expect_identical(r$sandbox$read("R/a.R"), "f <- function(x) x + 6\n")
})

# ---- A run the harness judged is not resumable ----------------------------

test_that("a task the baseline found invalid cannot be resumed into a pass", {
  skip_if_no_agent()
  cfg <- hr_config("automated", verifier.baseline = TRUE)
  solved <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 1\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))\n"))
  easy <- ag_task(solved, "Make f add one.", test = "testthat", id = "easy",
                  hidden = list("tests/testthat/test-hidden.R" =
                                  "test_that('hidden', expect_true(TRUE))\n"))
  cl <- hr_script_client(list("Done."), fallback = function(messages, params) "Done.")
  res <- ag_run(easy, cl, cfg, model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$stop_reason, "task_invalid")
  calls <- 0L
  again <- hr_mock_client(function(messages, params) {
    calls <<- calls + 1L
    "Nothing to do."
  })
  expect_error(ag_resume(res$run_dir, again, config = cfg), "task_invalid",
               class = "ag_not_resumable")
  expect_identical(calls, 0L)
  expect_identical(ag_result(res$run_dir)$status, "error")
  expect_identical(ag_result(res$run_dir)$stop_reason, "task_invalid")
})

test_that("a run withheld for a secret in its output cannot be resumed", {
  skip_if_no_agent()
  # A run stopped by the STOP file, then its result rewritten as the secret
  # guard leaves one: the refusal reads the recorded stop reason.
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = fix_quick_gate(), id = "toy")
  rd <- tempfile("ag-run-")
  cl <- ag_hook_client(ag_fix_script(), function(n) {
    if (n == 2L) writeLines("stop", file.path(rd, "STOP"))
  })
  stopped <- ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  rj <- file.path(rd, "result.json")
  res <- jsonlite::fromJSON(rj, simplifyVector = FALSE)
  res$status <- "error"
  res$stop_reason <- "secret_in_output"
  writeLines(jsonlite::toJSON(res, auto_unbox = TRUE, null = "null"), rj)
  expect_error(ag_resume(rd, hr_script_client(list("a"))), "secret_in_output",
               class = "ag_not_resumable")
  # Any other error still resumes.
  res$stop_reason <- "The model call failed: 500"
  writeLines(jsonlite::toJSON(res, auto_unbox = TRUE, null = "null"), rj)
  resumed <- ag_resume(rd, hr_script_client(ag_fix_script()[2:3]))
  expect_identical(resumed$status, "passed")
})
