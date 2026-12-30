# test-agent-step-coding.R: a coding agent as a step of a flow. The model is
# scripted. It needs git, so it is not in tests/cran-tests.txt.

step_model <- function(output_usd = 10000) {
  hr_register_model("step-model", context_window = 50000, max_output = 100, input_usd = 0,
                    output_usd = output_usd)
}

step_repo <- function() {
  harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n", "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"))
}
step_fix <- function() {
  edit <- list(id = "c1", name = "edit",
               arguments = '{"path": "R/a.R", "old_text": "x + 0", "new_text": "x + 1"}')
  list(list(reply = "", tool_calls = list(edit)), "I changed f().")
}

test_that("a coding agent works on the task in a sandbox, and the next agent reads its patch", {
  local_registries()
  step_model(output_usd = 100)
  repo <- step_repo()
  task <- ag_task(repo, "Make f() add one.", test = "testthat", id = "add",
                  hidden = list("tests/testthat/test-b.R" = "test_that('SECRETCHECK', expect_equal(f(1), 99))\n"))
  seen <- character(0)
  script <- step_fix()
  turn <- 0
  coder <- hr_script_client(script)
  review <- hr_mock_client(function(m, p) {
    seen <<- c(seen, m[[2]]$content)
    "APPROVED"
  })
  dir <- withr::local_tempdir()
  flow <- hr_flow(
    fix = ag_step("fix", "Do the task.", config = hr_config("automated", repair.rounds = 0),
                  model = "step-model", client = coder, run_dir = dir),
    review = ag_step("review", "Review the patch.", client = review),
    out = hr_step("out", function(input, ctx) ctx$results), name = "f", max_usd = 2)
  tr <- hr_trace()
  got <- flow$run(task, list(trace = tr))
  # Its visible test passed. The hidden one, which fails, is not run or told.
  expect_identical(got$fix$status, "passed")
  expect_true(got$fix$passed)
  expect_match(got$fix$patch, "x + 1", fixed = TRUE)
  expect_match(seen, "+f <- function(x) x + 1", fixed = TRUE)
  expect_identical(readLines(file.path(repo, "R/a.R")), "f <- function(x) x + 0")
  files <- list.files(got$fix$run_dir, recursive = TRUE, full.names = TRUE)
  expect_false(any(grepl("SECRETCHECK", unlist(lapply(files, readLines, warn = FALSE)), useBytes = TRUE)))
  expect_identical(normalizePath(dirname(got$fix$run_dir)), normalizePath(dir))
  # What it spent is in the flow's trace, once.
  expect_gt(got$fix$spent_usd, 0)
  expect_equal(tr$spent_usd, got$fix$spent_usd + got$review$spent_usd)
  expect_identical(tr$calls, 3L)
})

test_that("a coding agent gets no more than the flow has left, and needs a task and a price", {
  local_registries()
  step_model(output_usd = 100)
  repo <- step_repo()
  task <- ag_task(repo, "Make f() add one.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  flow <- function(max_usd, ..., model = "step-model") {
    hr_flow(ag_step("fix", "Do it.", config = hr_config("automated", repair.rounds = 0), model = model,
                    max_usd = 9, run_dir = dir, ...), name = "f", max_usd = max_usd)
  }
  run <- function(f, item = task, tr = hr_trace()) f$run(item, list(client = hr_script_client(step_fix()), trace = tr))
  run(flow(0.5))
  cap <- function() {
    new <- list.files(dir, "config.rds", recursive = TRUE, full.names = TRUE)
    readRDS(new[which.max(file.mtime(new))])$values
  }
  expect_lte(cap()$budget.max_usd, 0.5)
  used <- hr_trace(governor = hr_governor(max_calls = 1))
  got <- run(flow(0.5), tr = used)
  expect_false(got$passed)
  expect_lte(used$calls, 1L)
  expect_error(run(flow(0.5), tr = used), "nothing left", class = "ag_step_failed")
  expect_error(run(flow(0.5), item = "no task"), "has no task", class = "gr_bad_setting")
  expect_true(run(flow(0.5, task = function(input, ctx) task), item = "words")$passed)
  expect_error(run(flow(0.5), tr = hr_trace(governor = hr_governor(allowed_models = "another"))),
               "not one the run allows", class = "ag_step_failed")
})

test_that("a saved coding step runs again once a tool it is offered was corrected", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  run <- function(says) {
    ag_tool("score_it", eval(bquote(function(x = 1) .(says))), "Scores.")
    tr <- hr_trace()
    flow <- hr_flow(ag_step("fix", "Do it.", model = "step-model",
                            config = hr_config("automated", repair.rounds = 0, tools.extra = "score_it")),
                    name = "f", max_usd = 2, save_dir = dir)
    flow$run(task, list(client = hr_script_client(step_fix()), trace = tr))
    tr$calls
  }
  expect_identical(run("one"), 2L)
  expect_identical(run("one"), 0L)
  expect_identical(run("two"), 2L)
})

test_that("a saved coding step runs again once the verifier that passed it was corrected", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  run <- function(detail) {
    hr_register("verifier", "mine", eval(bquote(function(candidate, ctx) hr_verdict("passed", .(detail)))))
    tr <- hr_trace()
    flow <- hr_flow(ag_step("fix", "Do it.", model = "step-model",
                            config = hr_config("automated", repair.rounds = 0, verifier.kind = "mine")),
                    name = "f", max_usd = 2, save_dir = dir)
    flow$run(task, list(client = hr_script_client(step_fix()), trace = tr))
    tr$calls
  }
  expect_identical(run("one"), 2L)
  expect_identical(run("one"), 0L)
  expect_identical(run("two"), 2L)
})
