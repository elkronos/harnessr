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

# A team of a scripted lead and coders, for what happens over several rounds.
led_team <- function(jobs, ..., rounds = 5, task, max_usd = 5, trace = hr_trace()) {
  turns <- 0
  told <- character(0)
  lead <- hr_mock_client(function(m, p) {
    turns <<- turns + 1
    told <<- c(told, m[[2]]$content)
    if (turns > length(jobs)) return("All done.\nDONE")
    paste(sprintf("TO: %s\nDo your part.", jobs[[turns]]), collapse = "\n")
  })
  team <- ag_team(lead = ag_step("lead", "Plan.", client = lead), ..., rounds = rounds, max_usd = max_usd)
  got <- hr_flow(team = team, name = "f", max_usd = max_usd)$run(task, list(trace = trace))
  list(got = got, told = told)
}

test_that("no finished work is lost when another agent's patch conflicts", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Change f().", id = "add")
  one <- function() coder(submit(edit("R/a.R", "x + 0", "x + 1")))
  # b conflicts with a in round 1 and is not asked again: a's change stays in.
  run <- led_team(list(c("a", "b"), "c"), task = task, a = one(),
                  b = coder(submit(edit("R/a.R", "x + 0", "x + 2"))),
                  c = coder(submit(edit("R/b.R", "x + 0", "x + 3"))))
  expect_match(run$got$patch, "+f <- function(x) x + 1", fixed = TRUE)
  expect_match(run$got$patch, "+g <- function(x) x + 3", fixed = TRUE)
  expect_no_match(run$got$patch, "x + 2", fixed = TRUE)
  expect_identical(names(run$got$left_out), "b")
  # b builds on a's, then conflicts with c, whose work comes before it: a's
  # change goes in without it.
  run <- led_team(list(c("a", "b"), "b", "c"), task = task, a = one(),
                  c = coder(submit(edit("R/b.R", "x + 0", "x + 3"))),
                  b = coder(list(edit("R/a.R", "x + 0", "x + 2"), "Mine.", edit("R/a.R", "x + 1", "x + 1 + 2"),
                                 edit("R/b.R", "x + 0", "x + 9"), "On top.")))
  expect_identical(names(run$got$left_out), "b")
  expect_match(run$got$patch, "+f <- function(x) x + 1\n", fixed = TRUE)
  expect_match(run$got$patch, "+g <- function(x) x + 3", fixed = TRUE)
})

test_that("an agent goes on from the work that was merged", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Change f() and g().", id = "add")
  # b conflicts; then a takes its change back, so b's is merged after all.
  run <- led_team(list(c("a", "b"), "a", "b"), task = task,
                  a = coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine.", edit("R/a.R", "x + 1", "x + 0"), "Back.",
                                 "Nothing.", "Nothing.")),
                  b = coder(list(edit("R/a.R", "x + 0", "x + 2"), "Mine.", edit("R/b.R", "x + 0", "x + 9"), "Both.")))
  expect_match(run$got$patch, "+f <- function(x) x + 2", fixed = TRUE)
  expect_match(run$got$patch, "+g <- function(x) x + 9", fixed = TRUE)
  expect_false(any(grepl("did not merge", utils::tail(run$got$messages$text[run$got$messages$to == "b"], 1))))
  # b builds on a's; a then changes another file and does not undo that.
  run <- led_team(list(c("a", "b"), "b", "a"), task = task,
                  a = coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine.", edit("R/b.R", "x + 0", "x + 9"), "And g.")),
                  b = coder(list(edit("R/a.R", "x + 0", "x + 2"), "Mine.", edit("R/a.R", "x + 1", "x + 1 + 2"), "Top.")))
  expect_identical(length(run$got$left_out), 0L)
  expect_match(run$got$patch, "+f <- function(x) x + 1 + 2", fixed = TRUE)
  expect_match(run$got$patch, "+g <- function(x) x + 9", fixed = TRUE)
})

test_that("a run cut off at its limit is merged once it finished", {
  local_registries()
  repo <- team_repo()
  a <- ag_step("a", "Do it.", config = hr_config("automated", repair.rounds = 0, budget.max_steps = 1),
               model = "team-model", client = hr_script_client(list(edit("R/a.R", "x + 0", "x + 1"), "Finished.")))
  run <- led_team(list("a", "a"), task = ag_task(repo, "Change f().", id = "add"), a = a)
  expect_identical(run$got$log$status[run$got$log$agent == "a"], c("budget", "submitted"))
  expect_match(run$got$patch, "x + 1", fixed = TRUE)
  expect_identical(length(run$got$left_out), 0L)
})

test_that("coding agents that cannot send a request stop a team on its budget", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Change f().", id = "add")
  tr <- function() hr_trace(governor = hr_governor(max_tokens_total = 50))
  step <- function() coder(submit(edit("R/a.R", "x + 0", "x + 1")))
  expect_error(hr_flow(one = step(), name = "f", max_usd = 5)$run(task, list(trace = tr())),
               "does not cover its first request", class = "ag_step_budget")
  expect_error(hr_flow(t = ag_team(one = step(), two = step(), shape = "peers", max_usd = 5), name = "f", max_usd = 5)$run(
    task, list(trace = tr())), "nothing was left to spend", class = "ag_step_failed")
})

test_that("a change an agent took back does not come back", {
  local_registries()
  repo <- team_repo()
  a <- coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine.", edit("R/a.R", "x + 1", "x + 0"), "Taken back.",
                  "Nothing more.", "Nothing more."))
  run <- led_team(list("a", "a", "a"), task = ag_task(repo, "Change f().", id = "add"), a = a)
  expect_identical(sum(run$got$log$agent == "a"), 3L)
  expect_false(nzchar(run$got$patch %||% ""))
})

test_that("work finished before the money ran out is merged and tested", {
  local_registries()
  repo <- team_repo("test_that('f', expect_equal(f(1), 2))\n")
  task <- ag_task(repo, "Change f().", test = "testthat", id = "add")
  one <- coder(submit(edit("R/a.R", "x + 0", "x + 1")))
  two <- coder(submit(edit("R/b.R", "x + 0", "x + 2")))
  got <- hr_flow(team = ag_team(one = one, two = two, shape = "peers", max_usd = 5), name = "f", max_usd = 5)$run(
    task, list(trace = hr_trace(governor = hr_governor(max_calls = 2))))
  expect_identical(got$status, "budget")
  expect_true(got$passed)
  expect_match(got$patch, "x + 1", fixed = TRUE)
})

test_that("a patch with bytes that are not UTF-8 does not stop a team", {
  local_registries()
  repo <- team_repo()
  a <- file.path(repo, "R/a.R")
  writeBin(c(charToRaw("# caf"), as.raw(0xe9), charToRaw("\nf <- function(x) x + 0\n")), a)
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-qm", "bytes"))
  run <- led_team(list("a", "a"), task = ag_task(repo, "Change f().", id = "add"),
                  a = coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine.", edit("R/a.R", "x + 1", "x + 2"), "More.")))
  expect_identical(run$got$status, "done")
  expect_match(run$got$patch, "x + 2", fixed = TRUE, useBytes = TRUE)
  expect_true(all(validUTF8(run$got$messages$text)))
})

test_that("stopping one agent stops the team", {
  local_registries()
  repo <- team_repo()
  stops <- hr_mock_client(function(m, p) {
    stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  })
  asked <- 0
  other <- hr_mock_client(function(m, p) {
    asked <<- asked + 1
    "Here."
  })
  one <- ag_step("one", "Do it.", config = hr_config("automated"), model = "team-model", client = stops)
  team <- ag_team(one = one, two = ag_step("two", "Talk.", client = other), shape = "peers", max_usd = 5)
  go <- function() {
    hr_flow(team = team, name = "f", max_usd = 5)$run(ag_task(repo, "Do it.", id = "add"), list(trace = hr_trace()))
  }
  # Ctrl+C stays an interrupt, so that nothing that runs the team goes on.
  expect_identical(tryCatch(go(), interrupt = function(e) "interrupted"), "interrupted")
  expect_identical(asked, 0)
  local_mocked_bindings(ag_run = function(...) list(status = "stopped", stop_reason = "stop_requested"),
                        .package = "harnessr")
  expect_error(go(), "asked to stop", class = "ag_step_stopped")
  expect_identical(asked, 0)
})

test_that("a real model's code does not reach a sandbox that does not isolate it", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Do it.", id = "add")
  real <- hr_backend_client(function(m, p) stop("not asked"), model = "team-model")
  mixed <- ag_team(one = coder(submit()), shape = "peers", max_usd = 5,
                   two = ag_step("two", "Do it.", config = hr_config("automated"), model = "team-model", client = real))
  expect_error(hr_flow(team = mixed, name = "f", max_usd = 5)$run(task, list(trace = hr_trace())),
               "give them all a real client", class = "ag_unsafe")
  # Nor through a flow, where an offline agent goes on from such a patch.
  written <- hr_step("written", function(input, ctx) {
    structure(list(name = "written", text = "", status = "passed", passed = TRUE, run_dir = NULL, spent_usd = 0,
                   offline = FALSE, patch = "diff --git a/R/a.R b/R/a.R\n"), class = "ag_step_result")
  })
  next_one <- ag_step("next", "Go on.", config = hr_config("automated"), model = "team-model", start = "patch",
                      client = hr_script_client(submit()))
  expect_error(hr_flow(written = written, go = next_one, name = "f", max_usd = 5)$run(task, list(trace = hr_trace())),
               "does not isolate", class = "ag_unsafe")
  # One offline agent that goes on from it does not make it an offline patch.
  agent <- list(name = "x", p = list(job = "j", max_usd = 1, max_input_chars = 1000L, model = "team-model"),
                client = hr_script_client(submit(edit("R/a.R", "x + 0", "x + 1"))), start = NULL)
  ctx <- list(item = task)
  config <- hr_config("automated", repair.rounds = 0)
  first <- harnessr:::ag_step_coding(agent, config, NULL, NULL, "", ctx)
  expect_true(first$offline)
  agent$start <- first$patch
  agent$start_offline <- FALSE
  # It adds nothing to the patch, so it is asked once more.
  agent$client <- hr_script_client(submit("Nothing to add."))
  entry <- harnessr:::ag_entry
  testthat::local_mocked_bindings(ag_entry = function(...) utils::modifyList(entry(...), list(isolates = TRUE)),
                                  .package = "harnessr")
  expect_false(harnessr:::ag_step_coding(agent, config, NULL, NULL, "", ctx)$offline)
})

test_that("a repair that starts over keeps the patch it was given and says so", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Make f() add one and g() add two.", test = "testthat", id = "add")
  one <- coder(submit(edit("R/a.R", "x + 0", "x + 1")))
  two <- ag_step("two", "Finish it.", model = "team-model", start = "patch",
                 config = hr_config("automated", repair.rounds = 1, repair.strategy = "fresh"),
                 client = hr_script_client(list(edit("R/b.R", "x + 0", "x + 7"), "Done.",
                                                edit("R/b.R", "x + 0", "x + 2"), "Done now.")))
  got <- hr_flow(one = one, two = two, name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  expect_identical(got$status, "passed")
  saved <- paste(readLines(file.path(got$run_dir, "trace.json"), warn = FALSE), collapse = "\n")
  expect_match(saved, "back where you started, with the earlier work you were given still in it", fixed = TRUE)
  expect_match(saved, "Files the last attempt changed[^#]*R/b.R")
  expect_no_match(saved, "Files the last attempt changed[^#]*R/a.R")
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

test_that("Ctrl+C while the merged change is tested stops the team", {
  local_registries()
  repo <- team_repo()
  go <- function(reason) {
    local_mocked_bindings(ag_merged_run = function(...) list(status = "stopped", stop_reason = reason),
                          .package = "harnessr")
    led_team(list("a", "a"), task = ag_task(repo, "Change f().", test = "testthat", id = "add"),
             a = coder(list(edit("R/a.R", "x + 0", "x + 1"), "Mine.", "More.")))
  }
  expect_identical(tryCatch(go("interrupt"), interrupt = function(e) "interrupted"), "interrupted")
  expect_error(go("stop_requested"), "asked to stop", class = "ag_step_stopped")
})

test_that("a coding agent at its own limit has failed, whatever the team has left", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Change f().", id = "add")
  poor <- function(...) {
    ag_step("poor", "Do it.", config = hr_config("automated", repair.rounds = 0, ...), model = "team-model",
            client = hr_script_client(submit()))
  }
  for (one in list(poor(budget.max_usd = 1e-6), poor(budget.max_tokens = 50))) {
    run <- led_team(list("one", "one"), task = task, one = one)
    expect_identical(run$got$status, "done")
    expect_identical(run$got$log$status[run$got$log$agent == "one"], c("failed", "failed"))
    expect_match(run$told[2], "does not cover its first request", fixed = TRUE)
  }
})

test_that("the merged test of a team has the longest time limit of its agents", {
  local_registries()
  repo <- team_repo()
  task <- ag_task(repo, "Make f() add one and g() add two.", test = "testthat", id = "add")
  part <- function(path, new, limit) {
    ag_step("c", "Do your part.", model = "team-model",
            config = hr_config("automated", repair.rounds = 0, tools.timeout_s = limit),
            client = hr_script_client(submit(edit(path, "x + 0", new))))
  }
  team <- ag_team(one = part("R/a.R", "x + 1", 60), two = part("R/b.R", "x + 2", 900), shape = "peers",
                  rounds = 1, max_usd = 5)
  got <- hr_flow(team = team, name = "f", max_usd = 5)$run(task, list(trace = hr_trace()))
  expect_true(got$passed)
  expect_equal(readRDS(file.path(got$run_dir, "config.rds"))$values[["tools.timeout_s"]], 900)
})

test_that("a patch to a path the task protects as ./path is not one to start from", {
  repo <- team_repo()
  patch <- paste0("diff --git a/R/a.R b/R/a.R\n--- a/R/a.R\n+++ b/R/a.R\n",
                  "@@ -1 +1 @@\n-f <- function(x) x + 0\n+f <- function(x) x + 1\n")
  start <- function(...) harnessr:::ag_step_start(patch, ag_task(repo, "Change g().", ...), "two")
  expect_type(start(), "character")
  expect_error(start(protected = "./R/a.R"), "changes a protected file, R/a.R", class = "ag_step_failed")
})
