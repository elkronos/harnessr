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

test_that("a coding agent's run that ended in an error is a failed step, and a saved flow tries it again", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  flow <- hr_flow(fix = ag_step("fix", "Do it.", config = hr_config("automated", repair.rounds = 0),
                                model = "step-model"), name = "f", max_usd = 2, save_dir = dir)
  # It makes its change, and then the provider is gone.
  asked <- 0
  down <- hr_mock_client(function(m, p) {
    asked <<- asked + 1
    if (asked > 1) stop("connection reset")
    step_fix()[[1L]]
  })
  tr <- hr_trace()
  expect_error(flow$run(task, list(client = down, trace = tr)), "connection reset", class = "ag_step_failed")
  expect_gte(tr$calls, 1L)
  got <- flow$run(task, list(client = hr_script_client(step_fix()), trace = hr_trace()))
  expect_identical(got$status, "passed")
})

test_that("the model checked for a coding agent is the one its run asks", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  mock <- hr_script_client(step_fix())
  mock$model <- "client-model"
  flow <- function(..., model = NULL) {
    hr_flow(fix = ag_step("fix", "Do it.", model = model, config = hr_config("automated", repair.rounds = 0, ...)),
            name = "f", max_usd = 2)
  }
  only <- function(models) hr_trace(governor = hr_governor(allowed_models = models))
  tr <- only("client-model")
  expect_error(flow(model.actor = "step-model")$run(task, list(client = mock, trace = tr)),
               "not one the run allows", class = "ag_step_failed")
  expect_identical(tr$calls, 0L)
  expect_error(flow(model.actor = "step-model", model.summarizer = "other-model")$run(
    task, list(client = mock, trace = only("step-model"))), "not one the run allows", class = "ag_step_failed")
  expect_true(flow(model.actor = "step-model")$run(task, list(client = mock, trace = only("step-model")))$passed)
  # A profile chosen inside the run cannot bring in another model.
  hr_register_model("other-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 1)
  hr_register_profile("step-other", list(model.actor = "other-model"))
  tr <- only("client-model")
  chosen <- flow(controller.mode = "rules", controller.rules = list("*" = "step-other"))
  expect_error(chosen$run(task, list(client = mock, trace = tr)), "model", class = "ag_step_failed")
  expect_identical(tr$calls, 0L)
  # The price asked for is that model's: in a step, a team and a designed flow.
  real <- hr_backend_client(function(m, p) stop("not asked"), model = "no-such-price")
  cfg <- hr_config("automated", model.actor = "step-model")
  one <- ag_step("one", "Do it.", config = cfg, client = real)
  st <- list(agents = list(one = one, two = one), ctx = list(), p = list(max_usd = 1),
             plan = list(kinds = c(one = "coding", two = "coding")))
  st <- list2env(st)
  attr(st$agents$one, "resolved") <- attr(st$agents$two, "resolved") <- list()
  expect_no_error(harnessr:::ag_team_clients(st))
  expect_no_error(harnessr:::ag_design_priced(one, NULL, 1, "one"))
  bad <- ag_step("bad", "Do it.", config = hr_config("automated", model.actor = "no-such-price"),
                 client = hr_backend_client(function(m, p) stop("not asked"), model = "step-model"))
  expect_error(harnessr:::ag_design_priced(bad, NULL, 1, "bad"), "no registered price", class = "ag_unsafe")
})

test_that("a coding agent keeps to the time and the reply size the run has left", {
  local_registries()
  step_model(output_usd = 100)
  task <- ag_task(step_repo(), "Make f() add one.", test = "testthat", id = "add")
  flow <- hr_flow(fix = ag_step("fix", "Do it.", config = hr_config("automated", repair.rounds = 0),
                                model = "step-model"), name = "f", max_usd = 2)
  run <- function(tr) flow$run(task, list(client = hr_script_client(step_fix()), trace = tr))
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 1000))
  tr$started <- Sys.time() - 1100
  expect_error(run(tr), "no time left", class = "ag_step_budget")
  expect_identical(tr$calls, 0L)
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 1000))
  tr$started <- Sys.time() - 300
  got <- run(tr)
  expect_true(got$passed)
  cap <- readRDS(file.path(got$run_dir, "config.rds"))$values$budget.max_wall_clock_s
  expect_lte(cap, 700)
  expect_gt(cap, 0)
  # Too small a reply is not a lack of money.
  before <- hr_options()
  tr <- hr_trace(governor = hr_governor(max_output_tokens = 10))
  e <- tryCatch(run(tr), ag_step_failed = identity)
  expect_s3_class(e, "ag_step_failed")
  expect_false(inherits(e, "ag_step_budget"))
  expect_identical(tr$calls, 0L)
  expect_identical(hr_options(), before)
})
