# test-agent-failure.R: why a run did not pass. Real offline runs for the
# kinds a scripted model can reach, and the rules on recorded events for the
# rest.

fk_run <- function(script, ..., repo = ag_toy_fix_repo(), hidden = NULL,
                   config = hr_config("automated")) {
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "fk", hidden = hidden)
  ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."), config,
         model = "mock-model", run_dir = tempfile("ag-run-"), ...)
}

test_that("a run that passed has no failure kind, and result.json says so", {
  skip_if_no_agent()
  res <- fk_run(ag_fix_script())
  expect_identical(res$status, "passed")
  expect_true(is.na(res$failure_kind))
  expect_true(is.na(res$metrics$failure_kind))
})

test_that("no change at all is no_patch", {
  skip_if_no_agent()
  res <- fk_run(list("Done."), config = hr_config("automated", repair.rounds = 0))
  expect_identical(res$status, "failed")
  expect_identical(res$failure_kind, "no_patch")
  on_disk <- jsonlite::fromJSON(file.path(res$run_dir, "result.json"))
  expect_identical(on_disk$failure_kind, "no_patch")
  expect_identical(on_disk$metrics$failure_kind, "no_patch")
})

test_that("visible tests still failing is tests_failed:visible", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("e1", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 3")), "Done.")
  res <- fk_run(script, config = hr_config("automated", repair.rounds = 0))
  expect_identical(res$failure_kind, "tests_failed:visible")
})

test_that("visible tests passing and hidden ones failing is tests_failed:hidden_only", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_equal(f(1), 3))\n")
  res <- fk_run(ag_fix_script(), hidden = hidden)
  expect_identical(res$status, "failed")
  expect_identical(res$failure_kind, "tests_failed:hidden_only")
})

test_that("no visible test and no run_tests call is tests_failed:never_ran", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_equal(f(1), 3))\n")
  bare <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 0\n",
                                      "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper()))
  res <- fk_run(ag_fix_script(), repo = bare, hidden = hidden)
  expect_identical(res$status, "failed")
  expect_identical(res$failure_kind, "tests_failed:never_ran")
})

test_that("tests run only through bash are tests_failed:bash_only, not never_ran", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_equal(f(1), 3))\n")
  bare <- function() harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 0\n",
                                                 "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper()))
  cmd <- "Rscript -e 'testthat::test_dir(\"tests/testthat\")'"
  res <- fk_run(c(list(ag_turn(ag_tc("b1", "bash", command = cmd))), ag_fix_script()),
                repo = bare(), hidden = hidden)
  expect_identical(res$status, "failed")
  expect_identical(res$failure_kind, "tests_failed:bash_only")
  # A bash call that runs no tests leaves the run at never_ran.
  res <- fk_run(c(list(ag_turn(ag_tc("b1", "bash", command = "ls R"))), ag_fix_script()),
                repo = bare(), hidden = hidden)
  expect_identical(res$failure_kind, "tests_failed:never_ran")
})

test_that("a cap that stops the run is cap:<limit>", {
  skip_if_no_agent()
  loop <- lapply(1:10, function(i) ag_turn(ag_tc(paste0("v", i), "search",
                                                 pattern = paste0("x", i))))
  res <- fk_run(loop, config = hr_config("automated", budget.max_steps = 2))
  expect_identical(res$status, "budget")
  expect_identical(res$failure_kind, "cap:max_steps")
})

test_that("a repeated call is guard:repeat, and policy denials are denied", {
  skip_if_no_agent()
  same <- function(i) ag_turn(ag_tc(paste0("r", i), "view", path = "R/a.R"))
  res <- fk_run(lapply(1:12, same))
  expect_identical(res$status, "guard")
  expect_match(res$failure_kind, "^guard:")
  deny <- function(i) ag_turn(ag_tc(paste0("d", i), "edit", path = "tests/testthat/test-a.R",
                                    old_text = "f(1)", new_text = sprintf("f(%d)", i)))
  res <- fk_run(lapply(1:8, deny), config = hr_config("automated", safety.max_denials = 2))
  expect_identical(res$status, "denied")
  expect_identical(res$failure_kind, "denied")
})

test_that("the rules on status and events give every other kind", {
  fk <- harnessr:::ag_failure_kind
  expect_true(is.na(fk(list(status = "submitted"), list())))
  expect_identical(fk(list(status = "stopped", stop_reason = "stop_file"), list()), "stopped")
  expect_identical(fk(list(status = "budget", stop_reason = "cost"), list()), "cap:max_usd")
  expect_identical(fk(list(status = "budget", stop_reason = "wall_clock was used up before the resume"),
                      list()), "cap:max_wall_clock_s")
  expect_identical(fk(list(status = "error", stop_reason = "out_of_memory"), list()), "oom")
  expect_identical(fk(list(status = "error", error_kind = "api"), list()), "model_error")
  expect_identical(fk(list(status = "error", error_kind = "secret"), list()), "secret")
  expect_identical(fk(list(status = "error", stop_reason = "task_invalid"), list()),
                   "task_invalid")
  expect_identical(fk(list(status = "error", error_kind = "harness"), list()), "other")
  expect_identical(fk(list(status = "odd"), list()), "other")
  # Failed after a run_tests call, with no visible gate round: plain tests_failed.
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "run_tests", call_id = "t1", status = "ok")
  hr_trace_event(tr, "repair", round = 1L, outcome = "failed", hidden = TRUE)
  expect_identical(fk(list(status = "failed", patch_lines = 3L), list(tr)), "tests_failed")
  expect_identical(fk(list(status = "failed", patch_lines = 3L), list(hr_trace())),
                   "tests_failed:never_ran")
  # A bash test command the policy denied ran nothing: still never_ran.
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "bash", call_id = "b1", status = "denied")
  expect_identical(fk(list(status = "failed", patch_lines = 3L), list(tr)),
                   "tests_failed:never_ran")
  expect_true(all(c("no_patch", "tests_failed:hidden_only", "tests_failed:bash_only", "other") %in%
                    names(harnessr:::ag_failure_kinds())))
})

test_that("a pass that safety.ignored_files failed is ignored_files, not tests_failed", {
  skip_if_no_agent()
  script <- c(list(ag_turn(ag_tc("m", "bash", command = "echo 1 > R/x.dat"))), ag_fix_script())
  res <- fk_run(script, repo = ag_toy_fix_repo(list(".gitignore" = "*.dat\n")),
                config = hr_config("automated", safety.ignored_files = "fail"))
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "ignored_files")
  expect_identical(res$failure_kind, "ignored_files")
  expect_true("ignored_files" %in% names(harnessr:::ag_failure_kinds()))
  # The reason alone says it, also when the patch holds nothing.
  expect_identical(harnessr:::ag_failure_kind(list(status = "failed", stop_reason = "ignored_files",
                                                   patch_lines = 0L), list()), "ignored_files")
})

test_that("a cap used up before a resume has the names of the same cap in any run", {
  kind <- function(reason) harnessr:::ag_failure_kind(list(status = "budget", stop_reason = reason), list())
  hit <- function(reason) {
    harnessr:::ag_runner_record(list(status = "budget", stop_reason = reason, model = "m"), NULL)$cap_hit
  }
  caps <- c(steps = "max_steps", calls = "max_calls", cost = "max_usd", tokens = "max_tokens",
            wall_clock = "max_wall_clock_s")
  for (nm in names(caps)) {
    used_up <- sprintf("budget.%s was used up before the resume", caps[[nm]])
    expect_identical(kind(used_up), paste0("cap:", caps[[nm]]))
    expect_identical(kind(nm), paste0("cap:", caps[[nm]]))
    expect_identical(hit(used_up), nm)
    expect_identical(hit(nm), nm)
  }
  expect_identical(harnessr:::ag_runner_record(list(status = "passed", model = "m"), NULL)$cap_hit, NA)
})
