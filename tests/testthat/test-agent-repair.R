# test-agent-repair.R: the test gate and repair rounds. When the model
# finishes, the task's tests run; failures go back for another round, up to
# repair.rounds; when the rounds run out the best attempt is kept.

skip_if_no_git <- function() {
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
}
`%||%` <- function(x, y) if (is.null(x)) y else x

tc <- function(id, name, ...) {
  list(id = id, name = name,
       arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
}
edit_to <- function(id, old, new) {
  list(reply = "", tool_calls = list(tc(id, "edit", path = "R/a.R", old_text = old, new_text = new)))
}

repair_run <- function(script, rounds = 3L, keep_best = TRUE) {
  skip_if_not_installed("testthat")
  files <- list(
    "R/a.R" = "f <- function(x) x + 0\ng <- function(x) x * 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0("test_that('f adds one', expect_equal(f(1), 2))\n",
                                       "test_that('g doubles', expect_equal(g(2), 4))\n"))
  sb <- ag_sandbox(harnessr:::ag_toy_repo(files))
  withr::defer(sb$dispose(), envir = parent.frame())
  cl <- hr_script_client(script, fallback = function(messages, params) "Done.")
  tr <- hr_trace(governor = hr_governor(max_steps = 30))
  ctx <- harnessr:::ag_loop_ctx(cl, sb, tr, model = "mock-model", context_tokens = 100000L,
                                test_argv = harnessr:::ag_toy_test_argv(sb),
                                repair_rounds = rounds, keep_best = keep_best, timeout = 120)
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Make the tests pass.")))
  list(state = harnessr:::ag_loop_react_min(st, ctx), sandbox = sb, trace = tr)
}

test_that("a run whose tests pass the first time ends passed after one round", {
  skip_if_no_git()
  r <- repair_run(list(edit_to("e1", "x + 0", "x + 1"), edit_to("e2", "x * 0", "x * 2"),
                       "Both fixed."))
  expect_identical(r$state$status, "passed")
  expect_identical(r$state$round, 1L)
  expect_identical(r$state$verdict, "passed")
  expect_identical(r$state$rounds[[1]]$fails, 0L)
})

test_that("failures go back to the model, and a repair round can fix them", {
  skip_if_no_git()
  r <- repair_run(list(
    edit_to("e1", "x + 0", "x + 1"), "Fixed f.",
    list(reply = "", tool_calls = list(tc("e2", "edit", path = "R/a.R", old_text = "x * 0",
                                          new_text = "x * 2")),
         expect = c("repair round 1 of 3", "g doubles")),
    "Fixed g too."))
  expect_identical(r$state$status, "passed")
  expect_identical(r$state$round, 2L)
  expect_identical(vapply(r$state$rounds, `[[`, "", "verdict"), c("failed", "passed"))
  gate <- grep("guard=test_gate", hr_trace_events(r$trace)$detail, value = TRUE)
  expect_length(gate, 2L)
})

test_that("when the rounds run out the best attempt is kept", {
  skip_if_no_git()
  # Round 1 fixes f (one failure left); round 2 breaks f again (two); round
  # 3 changes nothing. The sandbox ends as round 1 left it.
  r <- repair_run(list(edit_to("e1", "x + 0", "x + 1"), "Fixed f.",
                       edit_to("e2", "x + 1", "x + 7"), "Tried again.",
                       "No more ideas."), rounds = 2L)
  expect_identical(r$state$status, "failed")
  expect_identical(r$state$stop_reason, "repair_rounds")
  expect_identical(vapply(r$state$rounds, `[[`, 0L, "fails"), c(1L, 2L, 2L))
  expect_identical(r$state$best$round, 1L)
  expect_identical(r$sandbox$read("R/a.R"), "f <- function(x) x + 1\ng <- function(x) x * 0\n")
})

test_that("with keep_best off the last attempt stays", {
  skip_if_no_git()
  r <- repair_run(list(edit_to("e1", "x + 0", "x + 1"), "Fixed f.",
                       edit_to("e2", "x + 1", "x + 7"), "Tried again."),
                  rounds = 1L, keep_best = FALSE)
  expect_identical(r$state$status, "failed")
  expect_match(r$sandbox$read("R/a.R"), "x + 7", fixed = TRUE)
})

test_that("changing the tests is refused, so a run cannot pass by editing them", {
  skip_if_no_git()
  cheat <- list(reply = "", tool_calls = list(tc("x1", "edit", path = "tests/testthat/test-a.R",
                                                 old_text = "2)", new_text = "1)")))
  r <- repair_run(list(cheat, "Done."), rounds = 0L)
  expect_identical(r$state$status, "failed")
  expect_identical(r$sandbox$read("tests/testthat/test-a.R"),
                   paste0("test_that('f adds one', expect_equal(f(1), 2))\n",
                          "test_that('g doubles', expect_equal(g(2), 4))\n"))
})

repair_events <- function(tr) {
  ev <- Filter(function(s) identical(s$label, "event.repair"), tr$steps)
  data.frame(round = vapply(ev, function(s) s$detail$round, 1L),
             outcome = vapply(ev, function(s) s$detail$outcome, ""),
             code = vapply(ev, function(s) s$detail$outcome_code, 1L),
             hidden = vapply(ev, function(s) s$detail$hidden, NA),
             failed = vapply(ev, function(s) s$detail$tests_failed, 1L),
             passed = vapply(ev, function(s) s$detail$tests_passed, 1L),
             stringsAsFactors = FALSE)
}

test_that("each repair round is recorded: its start and its result", {
  skip_if_no_git()
  r <- repair_run(list(edit_to("e1", "x + 0", "x + 1"), "First fix.",
                       edit_to("e2", "x * 0", "x * 2"), "Second fix."))
  expect_identical(r$state$status, "passed")
  ev <- repair_events(r$trace)
  expect_identical(ev$outcome, c("failed", "start", "passed"))
  expect_identical(ev$round, c(1L, 2L, 2L))
  expect_identical(ev$code, c(3L, 1L, 2L))
  expect_false(any(ev$hidden))
  expect_identical(ev$failed[1], 1L)
  expect_identical(ev$passed[1], 1L)
  expect_true(is.na(ev$failed[2]))
  # The guard event is still there, one per gate run.
  g <- Filter(function(s) identical(s$detail$guard, "test_gate"), r$trace$steps)
  expect_length(g, 2L)
  d <- hr_decisions(r$trace)
  expect_false("repair" %in% d$point)
  html <- paste(readLines(hr_trace_html(r$trace, withr::local_tempfile(fileext = ".html")),
                          warn = FALSE), collapse = "\n")
  expect_match(html, "<h2>Repair rounds</h2>", fixed = TRUE)
})

test_that("keeping the best attempt is a repair event and a decision", {
  skip_if_no_git()
  r <- repair_run(list(edit_to("e1", "x + 0", "x + 1"), "Fixed f.",
                       edit_to("e2", "x + 1", "x + 5"), "Changed f."), rounds = 1L)
  expect_identical(r$state$status, "failed")
  ev <- repair_events(r$trace)
  expect_identical(ev$outcome[nrow(ev)], "kept_best")
  expect_identical(ev$round[nrow(ev)], 1L)
  d <- hr_decisions(r$trace)
  row <- d[d$point == "repair", ]
  expect_identical(row$choice, "kept_best")
  expect_identical(row$actor, "harness")
  expect_identical(row$config_key, "repair.rounds")
})

# repair.strategy = "fresh" starts each round from the first commit and a
# brief.
check_repair_fresh <- function() {
  files <- list(
    "R/a.R" = "f <- function(x) x + 0\ng <- function(x) x * 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0("test_that('f adds one', expect_equal(f(1), 2))\n",
                                       "test_that('g doubles', expect_equal(g(2), 4))\n"))
  repo <- harnessr:::ag_toy_repo(files)
  hidden <- list("tests/testthat/test-hid.R" = "test_that('secret-case', expect_equal(g(3), 6))\n")
  view <- function(id) list(reply = "", tool_calls = list(tc(id, "view", path = "R/a.R")))
  # Round 0 fixes f alone. Round 1 can only match "x + 0" if that was undone.
  script <- list(view("v1"), edit_to("e1", "x + 0", "x + 1"), "Fixed f.",
                 view("v2"), edit_to("e2", "x + 0", "x + 1"), edit_to("e3", "x * 0", "x * 2"),
                 "Both.")
  run <- function(...) {
    ag_run(ag_task(repo, "Make both work.", test = "testthat", id = "fr", hidden = hidden),
           hr_script_client(script, fallback = function(m, p) "Done."),
           hr_config("automated", repair.rounds = 2L, ...), model = "mock-model",
           run_dir = tempfile("ag-run-"))
  }
  res <- run(repair.strategy = "fresh", tools.view_unchanged = TRUE)
  expect_identical(res$status, "passed")
  expect_match(res$patch, "x \\+ 1")
  expect_match(res$patch, "x \\* 2")
  asked <- Filter(function(s) !is.null(s$prompt), res$trace$steps)
  # The round's first request: the opening messages and one more.
  again <- asked[[4]]$prompt
  expect_length(again, 3L)
  expect_identical(again[1:2], asked[[1]]$prompt[1:2])
  brief <- again[[3]]$content
  expect_match(brief, "repair round 1 of 2", fixed = TRUE)
  expect_match(brief, "g doubles", fixed = TRUE)
  expect_match(brief, "## Files the last attempt changed\n\n- R/a.R", fixed = TRUE)
  expect_match(brief, "Round 1: failed", fixed = TRUE)
  expect_false(grepl("Make both work.", brief, fixed = TRUE))
  expect_false(any(grepl("secret-case", capture.output(dput(asked)), fixed = TRUE)))
  # A file seen in the conversation that ended is shown again.
  seen <- Filter(function(s) identical(s$detail$call_id, "v2") &&
                   identical(s$detail$event, "tool"), res$trace$steps)
  expect_match(seen[[1]]$detail$observation, "x + 0", fixed = TRUE)
  d <- hr_decisions(res$trace)
  expect_identical(d$choice[d$config_key %in% "repair.strategy" & d$point != "setup"], "fresh")
  expect_true(ag_replay(res$run_dir)$same_patch)
  # At the default the same script cannot apply its second edit of f.
  same <- run()
  expect_false("repair.strategy" %in% hr_decisions(same$trace)$config_key)
  expect_gt(length(Filter(function(s) !is.null(s$prompt), same$trace$steps)[[4]]$prompt), 3L)
}

# A fresh round that does worse still leaves the best attempt.
check_repair_fresh_best <- function() {
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0("test_that('one', expect_equal(f(1), 2))\n",
                                       "test_that('never', expect_equal(f(1), 9))\n")))
  res <- ag_run(ag_task(repo, "Fix f.", test = "testthat", id = "fb"),
                hr_script_client(list(edit_to("e1", "x + 0", "x + 1"), "One.",
                                      edit_to("e2", "x + 0", "x + 5"), "Two."),
                                 fallback = function(m, p) "Done."),
                hr_config("automated", repair.rounds = 1L, repair.strategy = "fresh"),
                model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "failed")
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_true("kept_best" %in% repair_events(res$trace)$outcome)
}

# Compare the real gate with its unchanged reference on the same checkout.
check_repair_progress <- function() {
  repo <- ag_toy_fix_repo()
  cfg <- function(policy, ...) hr_config("automated", guards.empty_patch = FALSE,
                                         repair.policy = policy, ...)
  task <- ag_task(repo, "Fix f.", test = "testthat")
  run <- function(config, job = task, script = list("Done.")) {
    client <- hr_script_client(script, fallback = function(m, p) "Done.")
    ag_run(job, client, config, model = "mock-model", run_dir = tempfile("progress-"))
  }
  keys <- function(x) {
    steps <- Filter(function(s) !is.null(s$replay_key), x$trace$steps)
    vapply(steps, function(s) s$replay_key, "")
  }
  fixed <- run(cfg("fixed", repair.rounds = 2L))
  observed <- run(cfg("observe", repair.patience = 1L, repair.rounds = 2L))
  expect_length(keys(fixed), 3L)
  expect_identical(keys(observed), keys(fixed))
  expect_identical(observed$patch, fixed$patch)
  expect_identical(observed$status, fixed$status)
  expect_identical(observed$rounds[[2]]$progress$action, "stop")
  expect_identical(observed$rounds[[2]]$progress$applied, "retry")

  forecast <- "Repair plan: routine passes"
  active <- cfg("adaptive", repair.proposals = TRUE)
  shorter <- run(active, script = list(forecast))
  expect_identical(shorter$stop_reason, "repair_unchanged")
  expect_identical(shorter$status, "failed")
  expect_length(keys(shorter), 2L)
  expect_identical(shorter$rounds[[1]]$progress$indicator, "passes")
  decisions <- hr_decisions(shorter$trace)
  rows <- decisions[decisions$point == "guard: repair_progress", ]
  expect_identical(rows$choice, c("retry", "stop"))
  expect_true(all(rows$config_key == "repair.policy"))
  expect_match(rows$reason[2], "routine, unchanged, tracking passes, 1 of 1")
  expect_true(ag_replay(shorter$run_dir)$same_patch)
  # Keep the recorded requests and patch, change only a decision digest.
  path <- file.path(shorter$run_dir, "trace.json")
  old <- readLines(path, warn = FALSE)
  guards <- Filter(function(s) identical(s$label, "event.guard") &&
                     identical(s$detail$guard, "repair_progress"), shorter$trace$steps)
  changed <- sub(guards[[1]]$detail$decision, "different", old, fixed = TRUE)
  expect_false(identical(changed, old))
  writeLines(changed, path)
  expect_error(ag_replay(shorter$run_dir), class = "ag_replay_mismatch")
  zero <- run(cfg("adaptive", repair.rounds = 0L))
  expect_length(keys(zero), 1L)
  expect_identical(zero$stop_reason, "repair_rounds")
  expect_null(zero$rounds[[1]]$progress)

  hidden <- list("tests/testthat/test-blind.R" = "test_that('private-case', expect_equal(f(1), 2))")
  blind <- run(active, ag_task(repo, "Fix f.", test = "testthat", hidden = hidden),
               list(forecast))
  expect_identical(blind$stop_reason, "hidden_tests")
  expect_identical(blind$rounds[[2]]$visible_progress, shorter$rounds[[2]]$progress)
  expect_length(keys(blind), 2L)
  expect_identical(sum(repair_events(blind$trace)$hidden), 1L)
  requests <- Filter(function(s) !is.null(s$prompt), blind$trace$steps)
  expect_false(any(grepl("private-case", capture.output(dput(requests)), fixed = TRUE)))

  # Resume immediately after one visible failure. Its active policy and
  # first forecast must survive even when trace writes are delayed.
  rd <- tempfile("resume-repair-")
  hook <- ag_hook_client(list(forecast), function(n) writeLines("stop", file.path(rd, "STOP")))
  interrupted <- ag_run(task, hook, active, model = "mock-model", run_dir = rd)
  expect_identical(interrupted$status, "stopped")
  resumed <- ag_resume(rd, hr_script_client(list("Done.")))
  expect_identical(resumed$stop_reason, shorter$stop_reason)
  expect_identical(resumed$rounds[[2]]$progress, shorter$rounds[[2]]$progress)
}

test_that("a hidden gate run is marked hidden, and no visible tests means no repair rounds", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_equal(f(1), 3))\n")
  script <- list(ag_turn(ag_tc("c1", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")), "Fixed.")
  run <- function(task) {
    ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."), hr_config(),
           model = "mock-model", run_dir = tempfile("ag-run-"))
  }
  res <- run(ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "vh",
                     hidden = hidden))
  expect_identical(res$status, "failed")
  ev <- repair_events(res$trace)
  expect_true(ev$hidden[nrow(ev)])
  expect_identical(ev$outcome[nrow(ev)], "failed")
  expect_identical(ev$failed[nrow(ev)], 1L)
  # Nothing the model saw carries the hidden counts.
  last <- Filter(function(s) !is.null(s$prompt), res$trace$steps)
  sent <- paste(vapply(last[[length(last)]]$prompt, function(m) m$content, ""), collapse = "\n")
  expect_false(grepl("hidden", sent, fixed = TRUE))

  bare <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 0\n",
                                      "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper()))
  res <- run(ag_task(bare, "Make f add one.", test = "testthat", id = "bare", hidden = hidden))
  ev <- repair_events(res$trace)
  expect_false("start" %in% ev$outcome)
  expect_identical(nrow(ev), 1L)
  expect_true(ev$hidden)
  check_repair_progress()
  check_repair_fresh()
  check_repair_fresh_best()
})

test_that("a store with no text keeps the repair codes and counts", {
  tr <- hr_trace()
  harnessr:::ag_log_repair(tr, 1L, "failed", res = list(counts = c(pass = 2L, fail = 1L)))
  dir <- withr::local_tempdir("repair-none")
  s <- hr_store(file.path(dir, "s"), content = "none")
  hr_store_put(s, tr)
  f <- list.files(file.path(dir, "s"), recursive = TRUE, full.names = TRUE)
  bytes <- paste(vapply(f, function(x) rawToChar(readBin(x, "raw", file.size(x))), ""),
                 collapse = "")
  for (k in c("outcome_code", "tests_failed", "tests_passed", "hidden", "round")) {
    expect_match(bytes, sprintf("\"%s\"", k), fixed = TRUE, info = k)
  }
  expect_false(grepl("\"failed\"", bytes, fixed = TRUE))
})

test_that("the hidden tests judge the attempt the task's own visible tests rank best", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\ng <- function(x) x * 0\nh <- function(x) x\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = paste0("test_that('f', expect_equal(f(1), 2))\n",
                                       "test_that('g', expect_equal(g(2), 4))\n",
                                       "test_that('h', expect_equal(h(1), 9))\n")))
  # The visible test of h cannot pass, so no attempt does: what is kept is
  # the patch that came closest.
  hidden <- list("tests/testthat/test-hid.R" = "test_that('secret-case', expect_equal(g(3), 6))\n")
  # Attempt 1 passes f and g; attempt 2 breaks g.
  script <- list(edit_to("e1", "x + 0", "x + 1"), edit_to("e2", "x * 0", "x * 2"), "One.",
                 edit_to("e3", "x * 2", "x * 5"), "Two.")
  run <- function(..., script. = script, profile = "automated") {
    ag_run(ag_task(repo, "Fix it.", test = "testthat", id = "kb", hidden = hidden),
           hr_script_client(script., fallback = function(m, p) "Done."),
           hr_config(profile, repair.rounds = 1L, ...), model = "mock-model",
           run_dir = tempfile("ag-run-"))
  }
  best <- run()
  failed <- function(res) {
    ev <- repair_events(res$trace)
    ev$failed[ev$hidden %in% TRUE]
  }
  expect_match(best$patch, "x * 2", fixed = TRUE)
  expect_identical(failed(best), 1L)
  expect_true("kept_best" %in% repair_events(best$trace)$outcome)
  sent <- Filter(function(s) !is.null(s$prompt), best$trace$steps)
  expect_false(any(grepl("secret-case", capture.output(dput(sent)), fixed = TRUE)))
  expect_true(ag_replay(best$run_dir)$same_patch)
  # Without it the last attempt is judged, as before.
  last <- run(repair.keep_best = FALSE)
  expect_identical(last$stop_reason, "hidden_tests")
  expect_match(last$patch, "x * 5", fixed = TRUE)
  expect_identical(failed(last), 3L)
  # A test the model wrote to praise attempt 2 does not count.
  mine <- list(reply = "", tool_calls = list(tc("t1", "create", path = "tests/testthat/test-mine.R",
    content = paste(rep("test_that('mine', expect_equal(g(1), 5))", 6), collapse = "\n"))))
  own <- run(safety.new_tests = TRUE, profile = "laptop", script. = append(script, list(mine), after = 4L))
  expect_match(own$patch, "x * 2", fixed = TRUE)
})
