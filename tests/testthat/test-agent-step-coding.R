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

test_that("the coding steps of one flow start from one commit, after a wait for a person too", {
  local_registries()
  step_model()
  repo <- step_repo()
  first <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  task <- ag_task(repo, "Make f() add one.", id = "add")
  coder <- function(name, dir, ...) {
    ag_step(name, "Do it.", config = hr_config("automated"), client = hr_mock_client("Done."),
            model = "step-model", max_usd = 1, run_dir = dir, ...)
  }
  move <- hr_step("move", function(input, ctx) ag_toy_commit(repo))
  dir <- withr::local_tempdir()
  flow <- hr_flow(one = coder("one", dir), move = move,
                  two = hr_node(coder("two", dir), input = "item"), name = "f", max_usd = 3)
  flow$run(task, list(trace = hr_trace()))
  expect_identical(ag_base_commits(dir), rep(first, 2))
  # A flow that a person holds up, with a commit made in between.
  first <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  dir <- withr::local_tempdir()
  saved <- withr::local_tempdir()
  flow <- hr_flow(one = coder("one", dir),
                  two = hr_node(coder("two", dir), input = "item", wait_for = "person"),
                  name = "g", max_usd = 3, save_dir = saved)
  expect_error(flow$run(task, list(trace = hr_trace())), class = "hr_flow_waits")
  ag_toy_commit(repo, text = "again")
  hr_flow_answer(saved, "two")
  flow$run(task, list(trace = hr_trace()))
  expect_identical(ag_base_commits(dir), rep(first, 2))
  # A step's own task may name another commit, and gets it.
  dir <- withr::local_tempdir()
  flow <- hr_flow(one = coder("one", dir), move = hr_step("move", function(input, ctx) {
    ag_toy_commit(repo, text = "third")
  }), two = coder("two", dir, task = function(input, ctx) ag_task(repo, "Go on.", id = "next", ref = input)),
  name = "h", max_usd = 3)
  flow$run(task, list(trace = hr_trace()))
  expect_length(unique(ag_base_commits(dir)), 2L)
})

test_that("the coding steps of a chain in a benchmark start from one commit", {
  local_registries()
  step_model(output_usd = 1)
  repo <- step_repo()
  first <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  task <- ag_task(repo, "Make f() add one.", id = "add")
  dir <- withr::local_tempdir()
  coder <- function(name) {
    ag_step(name, "Do it.", config = hr_config("automated"), client = hr_mock_client("Done."),
            model = "step-model", max_usd = 1, run_dir = dir, task = function(input, ctx) task)
  }
  chain <- hr_chain(coder("one"), hr_step("move", function(input, ctx) ag_toy_commit(repo)), coder("two"),
                    hr_step("last", function(input, ctx) "x"), name = "c")
  ref <- hr_reference(list(q1 = "a"), "x", "a", split = "test")
  suppressWarnings(suppressMessages(hr_benchmark(chain, ref, runs = 1, client = hr_mock_client("x"))))
  expect_identical(ag_base_commits(dir), rep(first, 2))
})
