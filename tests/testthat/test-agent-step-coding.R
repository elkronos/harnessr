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

test_that("what a coding agent had sent is counted when its process ends before the step does", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  during <- numeric(0)
  got <- ag_in_worker(function(ctx, seen) {
    client <- ag_hook_client(step_fix(), function(n) during <<- c(during, seen()[["calls"]]))
    ag_step("fix", "Do the task.", config = hr_config("automated", repair.rounds = 0), model = "step-model",
            client = client, run_dir = dir)(task, ctx)
  })
  expect_null(got$error)
  expect_identical(got$value$status, "passed")
  expect_equal(during, c(1, 2))
  expect_equal(got$after[["calls"]], 2)
  expect_identical(got$trace$calls, 2L)
})

test_that("a coding agent with a chosen profile works when its limit is below the run's reserve", {
  local_registries()
  step_model(output_usd = 100)
  hr_register_profile("slim", list(tools.output_tokens = 900L), objective = "cost",
                      evidence = list(quality_loss = 0))
  withr::defer(hr_unregister_profile("slim"))
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 2)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  config <- hr_config("automated", repair.rounds = 0, controller.mode = "rules",
                      controller.rules = list("*" = "slim"))
  flow <- hr_flow(ag_step("fix", "Do it.", config = config, model = "step-model", max_usd = 1,
                          run_dir = withr::local_tempdir()), name = "f", max_usd = 10)
  got <- flow$run(task, list(client = hr_script_client(step_fix()), trace = hr_trace()))
  expect_identical(got$status, "passed")
  used <- readRDS(file.path(got$run_dir, "config.rds"))
  expect_identical(used$applied_profile, "slim")
  expect_equal(used$values$budget.max_usd, 1)
})

test_that("Ctrl+C in a coding agent stops a benchmark, and a request to stop is a run's failure", {
  local_registries()
  step_model(output_usd = 100)
  repo <- step_repo()
  asked <- 0L
  cl <- hr_mock_client(function(m, p) {
    asked <<- asked + 1L
    if (asked == 1L) stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    "Done."
  })
  items <- lapply(c(t1 = "t1", t2 = "t2", t3 = "t3"), function(id) ag_task(repo, "Look around.", id = id))
  reference <- hr_reference(items, labels = list("a", "a", "a"), cluster = c("t1", "t2", "t3"), split = rep("test", 3))
  arm <- hr_flow(ag_step("fix", "Do it.", config = hr_config("automated"), model = "step-model", client = cl),
                 name = "f", max_usd = 5)
  right <- hr_scorer(function(item, output, label) list(correct = TRUE), "any")
  bench <- function() {
    suppressWarnings(hr_benchmark(list(arm), reference, scorer = right, runs = 1L,
                                  governor = hr_governor(max_cost_usd = 50)))
  }
  expect_identical(tryCatch(bench(), interrupt = function(e) "interrupted"), "interrupted")
  expect_identical(asked, 1L)
  # What the run sent is in the trace of the flow it was a step of.
  asked <- 0L
  tr <- hr_trace()
  got <- tryCatch(arm$run(items[[1]], list(trace = tr)), interrupt = function(e) "interrupted")
  expect_identical(got, "interrupted")
  expect_identical(tr$calls, 1L)
  local_mocked_bindings(ag_run = function(...) list(status = "stopped", stop_reason = "stop_requested"),
                        .package = "harnessr")
  expect_identical(bench()$failure_kind, rep("error", 3))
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
