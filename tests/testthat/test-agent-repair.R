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
