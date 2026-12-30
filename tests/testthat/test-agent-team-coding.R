# test-agent-team-coding.R: coding agents in a team, and an agent that starts
# from a patch. The models are scripted. It needs git, so it is not in
# tests/cran-tests.txt.

team_repo <- function(test = "test_that('f and g', { expect_equal(f(1), 2); expect_equal(g(1), 3) })\n") {
  local({
    hr_register_model("team-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 1)
  })
  harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n", "R/b.R" = "g <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(), "tests/testthat/test-a.R" = test))
}
edit <- function(path, old, new) {
  list(reply = "", tool_calls = list(list(id = "c1", name = "edit", arguments = as.character(jsonlite::toJSON(
    list(path = path, old_text = old, new_text = new), auto_unbox = TRUE)))))
}
coder <- function(script, name = "c") {
  ag_step(name, "Do your part.", config = hr_config("automated", repair.rounds = 0), model = "team-model",
          client = hr_script_client(script))
}
submit <- function(...) list(..., "I did my part.")

test_that("a coding agent can start from the patch of the one before it", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Make f() add one and g() add two.", test = "testthat", id = "add")
  dir <- withr::local_tempdir()
  one <- coder(submit(edit("R/a.R", "x + 0", "x + 1")))
  two <- ag_step("two", "Finish it.", config = hr_config("automated", repair.rounds = 0), model = "team-model",
                 start = "patch", run_dir = dir, client = hr_script_client(submit(edit("R/b.R", "x + 0", "x + 2"))))
  got <- hr_flow(one = one, two = two, name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  expect_identical(got$status, "passed")
  expect_match(got$patch, "x + 1", fixed = TRUE)
  expect_match(got$patch, "x + 2", fixed = TRUE)
  # Its run can be replayed: the run folder holds where it started.
  expect_identical(ag_replay(got$run_dir)$same_patch, TRUE)
  # A patch to a protected file is not one to start from.
  bad <- gsub("R/a.R", "tests/testthat/test-a.R", got$patch, fixed = TRUE)
  start <- function(...) harnessr:::ag_step_start(bad, task, "two", ...)
  expect_error(start(), "changes a protected file, tests/testthat/test-a.R", class = "ag_step_failed")
  expect_type(start(new_tests = TRUE), "character")
})

test_that("the patches of a team are merged and tested by the harness", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Make f() add one and g() add two.", id = "add")
  tested <- ag_task(repo, "Make f() add one and g() add two.", test = "testthat", id = "add",
                    hidden = list("tests/testthat/test-z.R" = "test_that('SECRETCHECK', expect_true(FALSE))\n"))
  seen <- character(0)
  lead <- function() {
    turns <- 0
    hr_mock_client(function(m, p) {
      seen <<- c(seen, m[[2]]$content)
      turns <<- turns + 1
      if (turns == 1) "TO: one\nDo f().\nTO: two\nDo g()." else "Both are done.\nDONE"
    })
  }
  team <- function(dir) {
    ag_team(lead = ag_step("lead", "Plan.", client = lead()),
            one = coder(submit(edit("R/a.R", "x + 0", "x + 1"))),
            two = coder(submit(edit("R/b.R", "x + 0", "x + 2"))), max_usd = 5, run_dir = dir)
  }
  dir <- withr::local_tempdir()
  got <- hr_flow(team = team(dir), name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  expect_identical(got$status, "done")
  expect_match(got$patch, "x + 1", fixed = TRUE)
  expect_match(got$patch, "x + 2", fixed = TRUE)
  expect_identical(got$passed, NA)
  expect_match(seen[2], "The patches of one, two were merged with git.", fixed = TRUE)
  expect_identical(length(got$left_out), 0L)
  expect_identical(readLines(file.path(repo, "R/a.R")), "f <- function(x) x + 0")
  # With a test that no part passes alone, it is the merged change that has to
  # pass. The hidden test is not run, and is nowhere in what the runs left.
  seen <- character(0)
  dir2 <- withr::local_tempdir()
  got <- hr_flow(team = team(dir2), name = "f", max_usd = 5)$run(tested, list(trace = hr_trace()))
  expect_match(seen[2], "Its run ended as: failed", fixed = TRUE)
  expect_match(seen[2], "and the merged change passes the test.", fixed = TRUE)
  expect_true(got$passed)
  expect_identical(length(got$left_out), 0L)
  files <- list.files(dir2, recursive = TRUE, full.names = TRUE)
  expect_gt(length(files), 0L)
  expect_false(any(grepl("SECRETCHECK", unlist(lapply(files, readLines, warn = FALSE)), useBytes = TRUE)))
})

test_that("peers are told why the merged change fails, and go on from their own work", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Make f() add one and g() add two.", test = "testthat", id = "add")
  one <- coder(list(edit("R/a.R", "x + 0", "x + 9"), "Did f().\nDONE",
                    edit("R/a.R", "x + 9", "x + 1"), "Corrected.\nDONE"))
  two <- coder(submit(edit("R/b.R", "x + 0", "x + 2")))
  got <- hr_flow(team = ag_team(one = one, two = two, shape = "peers", rounds = 2, max_usd = 5),
                 name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  told <- got$messages$text[got$messages$from == "harness"]
  expect_match(told[1], "does not pass the test (failed). The output:", fixed = TRUE)
  expect_match(told[1], "f and g", fixed = TRUE)
  expect_true(got$passed)
  expect_match(got$patch, "+f <- function(x) x + 1", fixed = TRUE)
})

test_that("an agent whose patch conflicts goes on from the merged change", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Name what f() adds.", id = "add")
  two <- hr_script_client(list(edit("R/a.R", "x + 0", "x + 2"), "Mine is 2.",
                               edit("R/a.R", "x + 1", "x + 1 + 2"), "Now on top.\nDONE"))
  team <- ag_team(
    one = coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine is 1.\nDONE", "DONE")),
    two = ag_step("two", "Do it.", config = hr_config("automated", repair.rounds = 0), model = "team-model", client = two),
    shape = "peers", rounds = 2, max_usd = 5)
  got <- hr_flow(team = team, name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  told <- got$messages$text[got$messages$from == "harness" & got$messages$to == "two"]
  expect_match(told, "Your patch did not merge with the others: it conflicts in R/a.R.", fixed = TRUE)
  expect_match(got$patch, "+f <- function(x) x + 1 + 2", fixed = TRUE)
  expect_identical(length(got$left_out), 0L)
})
