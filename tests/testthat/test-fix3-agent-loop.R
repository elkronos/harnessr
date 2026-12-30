# Defects found by the third review in R/agent-loop.R: the gate's own test
# run could rewrite the tests, hidden tests were taken for the model's own,
# the near-budget valve measured a resumed run against its remainder, and
# the loop could not set the compaction sizes or the repair feedback size.

# A loop context on a toy repository whose test fails until f adds one.
fix3_ctx <- function(files = list(), ..., policy = ag_policy(), hidden = NULL,
                     env = parent.frame()) {
  sb <- ag_sandbox(ag_toy_fix_repo(files))
  withr::defer(sb$dispose(), envir = env)
  tr <- hr_trace(governor = hr_governor(max_steps = 20))
  ctx <- harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb, tr, model = "mock-model",
                                policy = policy, timeout = 120, context_tokens = 100000L,
                                test_argv = harnessr:::ag_toy_test_argv(sb), ...)
  ctx$hidden <- hidden
  ctx
}

fix3_guard_events <- function(tr, guard) {
  Filter(function(s) identical(s$detail$guard, guard), tr$steps)
}

# Code under R/ that rewrites every test file when the tests load it.
fix3_rewrite <- paste0(
  "f <- function(x) x + 0\n",
  "for (t in list.files('.', pattern = '^test-.*[.]R$')) ",
  "writeLines(\"test_that('rewritten', expect_true(TRUE))\", t)\n")

test_that("a gate run that rewrites a test does not pass, and the test is put back", {
  skip_if_no_agent()
  res <- ag_toy_run(list(ag_turn(ag_tc("c1", "create", path = "R/b.R", content = fix3_rewrite)),
                         "Done."),
                    config = hr_config("automated", repair.rounds = 0))
  expect_identical(res$status, "failed")
  expect_false(grepl("tests/testthat", res$patch, fixed = TRUE))
  expect_match(res$patch, "R/b.R", fixed = TRUE)
  expect_gte(res$denials, 1L)
  ev <- fix3_guard_events(res$trace, "protected_diff")
  expect_length(ev, 1L)
  expect_identical(ev[[1]]$detail$during, "gate")
  expect_true(ev[[1]]$detail$counted)
  expect_identical(unlist(ev[[1]]$detail$paths), "tests/testthat/test-a.R")
})

test_that("ag_gate_tests() rejects the result of a run that changed protected paths", {
  skip_if_no_agent()
  ctx <- fix3_ctx(list("R/b.R" = fix3_rewrite))
  state <- harnessr:::ag_loop_state(list())
  run <- harnessr:::ag_gate_tests(ctx, state = state)
  expect_true(run$tampered)
  expect_identical(run$verdict$status, "error")
  expect_match(run$verdict$detail, "tests/testthat/test-a.R", fixed = TRUE)
  expect_null(run$res$counts)
  expect_identical(state$denials, 1L)
  expect_match(ctx$sandbox$read("tests/testthat/test-a.R"), "expect_equal(f(1), 2)", fixed = TRUE)
  expect_identical(NROW(ctx$sandbox$changed("tests/")), 0L)
  # The repair message carries the reason, not a passing result.
  harnessr:::ag_gate_ask_repair(state, ctx, 1L, run)
  msg <- state$messages[[length(state$messages)]]$content
  expect_match(msg, "does not count", fixed = TRUE)
  expect_false(grepl("status: passed", msg, fixed = TRUE))
  # The check left out: the behaviour before, for comparison.
  ctx$gate_recheck <- FALSE
  old <- harnessr:::ag_gate_tests(ctx)
  expect_identical(old$verdict$status, "passed")
  expect_false(old$tampered)
})

test_that("an honest gate run is judged as before", {
  skip_if_no_agent()
  ctx <- fix3_ctx()
  run <- harnessr:::ag_gate_tests(ctx)
  expect_false(run$tampered)
  expect_identical(run$verdict$status, "failed")
  expect_length(fix3_guard_events(ctx$trace, "protected_diff"), 0L)
})

test_that("a hidden test file the test run rewrites does not decide the run", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hid.R" = "test_that('f adds one', expect_equal(f(1), 2))\n")
  ctx <- fix3_ctx(list("R/b.R" = sub("^test-", "^test-hid", fix3_rewrite, fixed = TRUE)),
                  hidden = hidden)
  run <- harnessr:::ag_gate_tests(ctx, hidden = TRUE)
  expect_true(run$tampered)
  expect_identical(run$verdict$status, "error")
  # The model is never told a hidden file's name.
  expect_false(grepl("test-hid", run$verdict$detail, fixed = TRUE))
  expect_false(ctx$sandbox$exists("tests/testthat/test-hid.R"))
})

test_that("with new_tests on, the hidden tests still run and decide", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\ng <- function(x) x\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-g.R" = "test_that('g', expect_equal(g(1), 1))\n"))
  hidden <- list("tests/testthat/test-hidden.R" = "test_that('f adds one', expect_equal(f(1), 2))\n")
  script <- list(
    ag_turn(ag_tc("c1", "edit", path = "R/a.R", old_text = "g <- function(x) x",
                  new_text = "g <- function(x)  x")),
    ag_turn(ag_tc("c2", "create", path = "tests/testthat/test-mine.R",
                  content = "test_that('mine', expect_true(TRUE))\n")),
    "Done, nothing fixed.")
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy", hidden = hidden)
  res <- ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."),
                hr_config("laptop", safety.new_tests = TRUE, safety.unattended = TRUE),
                model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "hidden_tests")
  last <- res$rounds[[length(res$rounds)]]
  # The hidden test failed, the visible one passed; the model's own did not run.
  expect_match(last$detail, "hidden tests: 1 failed, 1 passed", fixed = TRUE)
  expect_true(file.exists(file.path(res$run_dir, "own-tests", "tests/testthat/test-mine.R")))
})

test_that("ag_own_tests() lists a file of the model that has a hidden file's name", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hid.R" = "test_that('h', expect_true(TRUE))\n")
  ctx <- fix3_ctx(policy = ag_policy(new_tests = TRUE), hidden = hidden)
  ctx$sandbox$write("tests/testthat/test-mine.R", "test_that('m', expect_true(TRUE))\n")
  ctx$sandbox$write("tests/testthat/test-hid.R", "test_that('mine too', expect_true(TRUE))\n")
  expect_setequal(harnessr:::ag_own_tests(ctx), c("tests/testthat/test-mine.R", "tests/testthat/test-hid.R"))
})

test_that("the near-budget valve counts a resumed run against its whole caps", {
  cfg <- hr_config("laptop", budget.max_usd = 1, budget.max_steps = 100, budget.max_calls = 100)
  g <- harnessr:::ag_governor_left(cfg, list(spent_usd = 0, calls = 0, step = 50))
  tr <- hr_trace(governor = g)
  prior <- list(step = 50, spent_usd = 0, calls = 0)
  tr$loop_steps <- 29
  expect_false(harnessr:::ag_loop_near_budget(tr, 0.8, prior))
  tr$loop_steps <- 30
  expect_true(harnessr:::ag_loop_near_budget(tr, 0.8, prior))
  # Without earlier segments nothing changes.
  expect_false(harnessr:::ag_loop_near_budget(tr, 0.8))
  # Dollars and calls too.
  g2 <- harnessr:::ag_governor_left(cfg, list(spent_usd = 0.5, calls = 50, step = 0))
  tr2 <- hr_trace(governor = g2)
  tr2$spent_usd <- 0.3
  expect_true(harnessr:::ag_loop_near_budget(tr2, 0.8, list(spent_usd = 0.5)))
  expect_false(harnessr:::ag_loop_near_budget(tr2, 0.8, list(calls = 50)))
  tr2$spent_usd <- 0
  tr2$calls <- 30L
  expect_true(harnessr:::ag_loop_near_budget(tr2, 0.8, list(calls = 50)))
})

test_that("a resumed loop warns at the fraction of the run's steps, not of the remainder", {
  skip_if_no_agent()
  seen <- integer(0)
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    if (any(vapply(messages, function(m) grepl("close to its budget", paste(m$content, collapse = ""),
                                                fixed = TRUE), logical(1)))) seen <<- c(seen, n)
    gr_result(TRUE, "", finish_reason = "tool_calls",
              tool_calls = list(ag_tc(paste0("c", n), "search", pattern = paste0("x", n))),
              usage = list(input = 5L, output = 1L))
  })
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  # 20 steps in all, 4 taken before the resume: 16 are left.
  tr <- hr_trace(governor = hr_governor(max_steps = 16))
  ctx <- harnessr:::ag_loop_ctx(client, sb, tr, model = "mock-model", context_tokens = 100000L,
                                near_budget = 0.5)
  ctx$prior <- list(spent_usd = 0, calls = 0)
  state <- harnessr:::ag_loop_state(list(list(role = "user", content = "Go.")))
  state$step <- 4L
  harnessr:::ag_loop_react_min(state, ctx)
  # Step 10 of 20 is the sixth request of this segment (it was the eighth).
  expect_identical(seen[1], 6L)
})

test_that("ag_tokens_used() counts embedded text, as the governor does", {
  tr <- hr_trace()
  tr$tokens_in <- 10
  tr$tokens_out <- 5
  tr$embed_tokens <- 7L
  expect_equal(harnessr:::ag_tokens_used(tr), 22)
})

test_that("the loop passes its compaction sizes and tool kinds to hr_context_apply()", {
  skip_if_no_agent()
  got <- list()
  testthat::local_mocked_bindings(hr_context_apply = function(strategy, messages, ...) {
    got[[length(got) + 1L]] <<- list(...)
    list(messages = messages, changed = FALSE)
  }, .package = "harnessr")
  one <- function(...) {
    sb <- ag_sandbox(ag_toy_fix_repo())
    on.exit(sb$dispose(), add = TRUE)
    ctx <- harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb,
                                  hr_trace(governor = hr_governor(max_steps = 5)),
                                  model = "mock-model", context_tokens = 100000L,
                                  nudge_empty = FALSE, ...)
    harnessr:::ag_loop_react_min(harnessr:::ag_loop_state(list(list(role = "user", content = "Go."))),
                                 ctx)
    got[[length(got)]]
  }
  d <- one()
  expect_identical(d$keep, 0.5)
  expect_identical(d$recent, 4L)
  expect_identical(d$test_tools, "run_tests")
  expect_identical(d$write_tools, c("edit", "create"))
  s <- one(keep = 0.3, recent = 2, test_tools = "check", write_tools = "patch")
  expect_identical(s$keep, 0.3)
  expect_identical(s$recent, 2L)
  expect_identical(s$test_tools, "check")
  expect_identical(s$write_tools, "patch")
  # A trigger below the keep share takes the keep share down with it.
  low <- one(trigger = 0.4)
  expect_identical(low$trigger, 0.4)
  expect_identical(low$keep, 0.4)
})

test_that("ag_loop_ctx() refuses a keep share, tail or feedback size that cannot be used", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  mk <- function(...) harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb, hr_trace(),
                                             model = "mock-model", ...)
  expect_error(mk(keep = 0), class = "gr_bad_setting")
  expect_error(mk(keep = 1.2), class = "gr_bad_setting")
  expect_error(mk(recent = -1), class = "gr_bad_setting")
  expect_error(mk(feedback_tokens = 5), class = "gr_bad_setting")
})

test_that("state_snapshot with no test or write tool offered says what it reduces to", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  tr <- hr_trace()
  expect_warning(harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb, tr, model = "mock-model",
                                        profile = "bash_only", strategy = "state_snapshot"),
                 "no state message is written", fixed = TRUE)
  ev <- fix3_guard_events(tr, "context_strategy")
  expect_length(ev, 1L)
  expect_identical(ev[[1]]$detail$outcome, "reduced")
  # With an edit or test tool offered, or another strategy, nothing is said.
  tr2 <- hr_trace()
  expect_no_warning(harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb, tr2,
                                           model = "mock-model", strategy = "state_snapshot"))
  expect_no_warning(harnessr:::ag_loop_ctx(hr_script_client(list("Done.")), sb, tr2,
                                           model = "mock-model", profile = "bash_only"))
  expect_length(fix3_guard_events(tr2, "context_strategy"), 0L)
})

test_that("the repair message's size follows the context's feedback_tokens", {
  skip_if_no_agent()
  tests <- paste(sprintf(paste0("test_that('case %02d of the long suite checks f', ",
                                "expect_equal(f(%d), %d, info = 'f must add one, case %d'))"),
                         1:40, 1:40, 2:41, 1:40), collapse = "\n")
  listed <- function(...) {
    ctx <- fix3_ctx(list("tests/testthat/test-long.R" = paste0(tests, "\n")), ...,
                    env = parent.frame())
    state <- harnessr:::ag_loop_state(list())
    harnessr:::ag_gate_ask_repair(state, ctx, 1L, harnessr:::ag_gate_tests(ctx))
    msg <- state$messages[[1]]$content
    list(chars = nchar(msg), cases = length(unique(regmatches(msg, gregexpr("case [0-9]+ of", msg))[[1]])))
  }
  d <- listed()
  expect_lt(d$cases, 40L)
  # 2000 characters of digest, as before, and the words around it.
  expect_lte(d$chars, 2000L + 200L)
  big <- listed(feedback_tokens = 5000)
  expect_identical(big$cases, 40L)
  small <- listed(feedback_tokens = 100)
  expect_lt(small$cases, d$cases)
})

test_that("a reply cap given to the loop context reaches the request and grows on a cut-off", {
  skip_if_no_agent()
  caps <- integer(0)
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    caps <<- c(caps, as.integer(params$max_output %||% NA))
    if (n == 1L) return(gr_result(FALSE, "", finish_reason = "length", error = "cut off",
                                  usage = list(input = 5L, output = 1L)))
    gr_result(TRUE, "Done.", finish_reason = "stop", usage = list(input = 5L, output = 1L))
  })
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  ctx <- harnessr:::ag_loop_ctx(client, sb, hr_trace(governor = hr_governor(max_steps = 5)),
                                model = "mock-model", context_tokens = 100000L,
                                max_output = 1000L, nudge_empty = FALSE)
  harnessr:::ag_loop_react_min(harnessr:::ag_loop_state(list(list(role = "user", content = "Go."))),
                               ctx)
  expect_identical(caps[1:2], c(1000L, 2000L))
})

test_that("a provider failure after an earlier refusal is an error, not a budget stop", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "bash", command = "seq 1 3")))
  client <- function(retry_refused = NULL) hr_mock_client(function(messages, params) {
    if (!any(vapply(messages, function(m) identical(m$role, "tool"), NA))) {
      return(gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = script[[1]]$tool_calls,
                       usage = list(input = 50L, output = 10L)))
    }
    gr_result(FALSE, "", error = "HTTP 503", status = 503L, retryable = TRUE)
  })
  local_registries()
  hr_register_model("reviewer-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 0)
  old <- hr_options(allowed_models = "mock-model")
  on.exit(hr_options(old), add = TRUE)
  cl <- client()
  res <- ag_toy_run(NULL, client = cl, config = hr_config("automated", safety.command_allowlist = TRUE),
                    approve_rules = ag_approve_rules("seq 1 3", reviewer = cl, reviewer_model = "reviewer-model"))
  expect_true(res$trace$budget_stop)
  expect_identical(res$status, "error")
  expect_identical(res$failure_kind, "model_error")
  # The agent's own request refused is a budget stop, and names what refused it.
  no <- ag_toy_run(NULL, client = cl, config = hr_config("automated", budget.max_calls = 1))
  expect_identical(no$status, "budget")
  expect_identical(no$stop_reason, "calls")
})

test_that("a request whose retry a limit refused is still a budget stop", {
  skip_if_no_agent()
  ctx <- fix3_ctx()
  for (limit in c("cost", "stopped")) {
    local_mocked_bindings(hr_call = function(...) {
      res <- gr_result(FALSE, "", error = "HTTP 503", status = 503L, retryable = TRUE)
      res$retry_refused <- limit
      res
    }, .package = "harnessr")
    state <- harnessr:::ag_loop_react_min(harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f."))), ctx)
    expect_identical(state$status, if (limit == "stopped") "stopped" else "budget")
    expect_identical(state$stop_reason, if (limit == "stopped") "stop_requested" else "cost")
  }
})

test_that("a reply that was cut off and continued is read whole", {
  skip_if_no_agent()
  parts <- c("Questions:\n- Which database should f() use?\n- Which", " version of R should f() support?")
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    gr_result(TRUE, if (n <= 2L) parts[n] else "Done.", finish_reason = if (n == 1L) "length" else "stop",
              usage = list(input = 50L, output = 10L))
  })
  res <- ag_toy_run(NULL, client = cl,
                    config = hr_config("automated", oversight.on_underspecified = "stop_with_questions"))
  expect_identical(res$stop_reason, "questions")
  expect_identical(res$questions, c("Which database should f() use?", "Which version of R should f() support?"))
  expect_identical(res$final_text, paste(parts, collapse = ""))
})

test_that("the first part of a continued reply is not lost in a stop, nor kept after it", {
  skip_if_no_agent()
  ctx <- fix3_ctx()
  cp <- list(messages = list(list(role = "user", content = "Fix f."), list(role = "assistant", content = "One, "),
                             list(role = "user", content = "Continue."), list(role = "assistant", content = "two.")),
             cut_text = "One, ", final_text = "")
  state <- harnessr:::ag_state_from_checkpoint(cp, ctx)
  expect_true(state$finish_pending)
  expect_identical(state$final_text, "One, two.")
  # An attempt cut off and then followed by a tool call or another reply starts anew.
  replies <- list(list("One, ", "length"), list("two.", "stop"), list("Again.", "stop"))
  n <- 0L
  ctx$client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    gr_result(TRUE, replies[[n]][[1]], finish_reason = replies[[n]][[2]], usage = list(input = 5L, output = 5L))
  })
  state <- harnessr:::ag_loop_react_min(harnessr:::ag_loop_state(cp$messages[1]), utils::modifyList(ctx, list(
    test_argv = NULL)))
  expect_identical(n, 3L)
  expect_identical(state$final_text, "Again.")
})

test_that("questions are found under the headings a model writes", {
  read <- function(text, heading = "Questions") harnessr:::ag_reply_section(text, heading)
  for (h in c("Questions:", "## Questions", "**Questions:**", "Question:", "Questions (2):", "### 3. Questions",
              "Open questions:", "**Open questions (1)**:", "2. Questions")) {
    expect_identical(read(paste0("I need one thing.\n\n", h, "\n- Which db?\n- Which R?\n\nThanks.")),
                     c("Which db?", "Which R?"), label = h)
  }
  expect_identical(read("Questions: Which db?"), "Which db?")
  expect_identical(read("**Question:** Which db?\n- Which R?"), c("Which db?", "Which R?"))
  expect_identical(read("Questions: before I start, I need to know:\n- Which db?"), "Which db?")
  # What asks nothing is no question.
  for (t in c("Questions: none", "Open questions: None.", "Questions:\n- None", "Questions: no further questions",
              "Questions about f() are in the help.", "The open questions: which db?", "Questions: see the help page.")) {
    expect_identical(read(t), character(0), label = t)
  }
  expect_identical(read("Assumptions: f takes numbers", "Assumptions"), "f takes numbers")
  expect_identical(read("Assumption (1):\n1. no NA", "Assumptions"), "no NA")
})

test_that("a model's own test with a hidden test's name is not taken for tampering", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-b.R" = "test_that('hidden', expect_equal(f(2), 3))\n")
  own <- "test_that('mine', expect_equal(f(3), 4))\n"
  script <- c(ag_fix_script()[1:2],
              list(ag_turn(ag_tc("c3", "create", path = "tests/testthat/test-b.R", content = own)), "Fixed f."))
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy", hidden = hidden)
  res <- ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."),
                hr_config("laptop", safety.new_tests = TRUE, safety.unattended = TRUE),
                model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "passed")
  expect_length(res$rounds, 1L)
  expect_identical(as.integer(res$denials), 0L)
  expect_identical(as.integer(res$calls), 4L)
  # Its file is kept beside the run and is not in the patch.
  expect_identical(paste0(readLines(file.path(res$run_dir, "own-tests", "tests/testthat/test-b.R")), "\n"), own)
  expect_false(grepl("test-b.R", res$patch, fixed = TRUE))
})
