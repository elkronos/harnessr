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
