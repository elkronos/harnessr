# test-fix3-agent-run.R: a replay runs in the sandbox kind the run recorded,
# at the commit it started from, and takes its patch as the run did; a resume
# starts from that commit too and puts the model's notes and the cut tool
# output back; the context table counts tool calls; a test command can be
# read by its exit code; the model is told when it may add tests.

fix3_git <- function(repo, ...) {
  out <- system2("git", c("-C", shQuote(repo), "-c", "user.name=t", "-c", "user.email=t@example.org",
                          "-c", "commit.gpgsign=false", ...), stdout = TRUE, stderr = TRUE)
  invisible(out)
}

fix3_commit <- function(repo, file, text) {
  dir.create(dirname(file.path(repo, file)), recursive = TRUE, showWarnings = FALSE)
  writeLines(text, file.path(repo, file))
  fix3_git(repo, "add", "-A")
  fix3_git(repo, "commit", "--quiet", "--no-verify", "-m", "upstream")
}

fix3_head <- function(repo) system2("git", c("-C", shQuote(repo), "rev-parse", "HEAD"), stdout = TRUE)

# A run of `script` stopped by a STOP file at request `at`.
fix3_stopped <- function(script, at, repo = ag_toy_fix_repo(), config = hr_config("automated")) {
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  first <- ag_hook_client(script, function(n) {
    if (n == at) writeLines("stop", file.path(rd, "STOP"))
  })
  res <- ag_run(task, first, config, model = "mock-model", run_dir = rd)
  expect_identical(res$status, "stopped")
  list(rd = rd, repo = repo, res = res)
}

fix3_observation <- function(run_dir, call_id) {
  m <- readRDS(file.path(run_dir, "checkpoint.rds"))$messages
  hit <- Filter(function(x) identical(x$role, "tool") && identical(x$tool_call_id, call_id), m)
  paste(unlist(hit[[1]]$content), collapse = "\n")
}

# ---- ag_replay: the sandbox kind -------------------------------------------

test_that("a replay asks for the sandbox kind the run was recorded in", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  expect_identical(res$status, "passed")
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  meta$sandbox <- "container"
  harnessr:::ag_write_json(meta, file.path(res$run_dir, "run.json"))
  real <- harnessr:::ag_sandbox
  asked <- character(0)
  testthat::local_mocked_bindings(ag_sandbox = function(repo, ref = "HEAD", kind = "copy", ...) {
    asked <<- c(asked, kind)
    real(repo, ref = ref, kind = "copy", ...)
  }, .package = "harnessr")
  rp <- ag_replay(res$run_dir)
  expect_identical(asked, "container")
  expect_true(rp$same_patch)
  # A person may still name the copy sandbox on purpose.
  asked <- character(0)
  rp <- ag_replay(res$run_dir, sandbox = "copy")
  expect_identical(asked, "copy")
  expect_true(rp$same_patch)
  expect_error(ag_replay(res$run_dir, sandbox = c("copy", "container")), class = "gr_bad_setting")
  expect_error(ag_replay(res$run_dir, sandbox = "copy", nonsense = 1), class = "gr_bad_setting")
})

# ---- the context table ------------------------------------------------------

test_that("the context table counts the tool calls a message carries", {
  skip_if_no_agent()
  big <- paste(sprintf("g%d <- function(x) x + %d", 1:300, 1:300), collapse = "\n")
  script <- list(ag_turn(ag_tc("c1", "create", path = "R/b.R", content = big)),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")),
                 "Fixed f.")
  res <- ag_toy_run(script)
  expect_identical(res$status, "passed")
  seg <- res$segments
  msgs <- readRDS(file.path(res$run_dir, "checkpoint.rds"))$messages
  expect_identical(nrow(seg), length(msgs))
  calling <- which(vapply(msgs, function(m) length(m$tool_calls) > 0L, logical(1)))
  expect_true(all(seg$tokens[calling] > 0L))
  expect_gt(seg$tokens[calling[1]], hr_count_tokens(big, model = "mock-model") * 0.9)
  # The total is the context the loop counts.
  expect_identical(sum(seg$tokens),
                   as.integer(harnessr:::context_tokens(msgs, "mock-model")))
})

# ---- the commit a run started from ------------------------------------------

test_that("a run records its starting commit, and a resume starts from it", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")),
                 ag_turn(ag_tc("c3", "view", path = "R/a.R")),
                 ag_turn(ag_tc("c4", "bash", command = "ls R")),
                 "Fixed f.")
  st <- fix3_stopped(script, 3L)
  start <- fix3_head(st$repo)
  meta <- jsonlite::fromJSON(file.path(st$rd, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$base_commit, start)
  expect_identical(st$res$base_commit, start)
  # The repository moves on: a new file, and a change to the line the run edited.
  fix3_commit(st$repo, "R/b.R", "h <- function() 'UPSTREAM'")
  fix3_commit(st$repo, "R/a.R", "f <- function(x) x + 100")
  expect_false(identical(fix3_head(st$repo), start))
  res <- ag_resume(st$rd, hr_script_client(script[4:5], fallback = function(m, p) "Done."))
  expect_identical(res$status, "passed")
  expect_identical(res$base_commit, start)
  expect_false(grepl("b.R", fix3_observation(st$rd, "c4"), fixed = TRUE))
  expect_match(res$patch, "+f <- function(x) x + 1", fixed = TRUE)
  ev <- hr_trace_events(res$trace)
  expect_true("base_commit: recorded" %in% ev$note)
})

test_that("a resume or a replay of a run whose starting commit is gone is refused", {
  skip_if_no_agent()
  st <- fix3_stopped(ag_fix_script(), 2L)
  meta <- jsonlite::fromJSON(file.path(st$rd, "run.json"), simplifyVector = FALSE)
  meta$base_commit <- strrep("0123456789", 4L)
  harnessr:::ag_write_json(meta, file.path(st$rd, "run.json"))
  expect_error(ag_resume(st$rd, hr_script_client(list("Done."))), class = "ag_not_resumable")
  # Refused before the request to stop was spent.
  expect_true(file.exists(file.path(st$rd, "STOP")))
  expect_error(ag_replay(st$rd), class = "ag_not_resumable")
})

test_that("a run folder with no recorded commit resumes from the ref and says so", {
  skip_if_no_agent()
  strip <- function(rd) {
    meta <- jsonlite::fromJSON(file.path(rd, "run.json"), simplifyVector = FALSE)
    meta$base_commit <- NULL
    harnessr:::ag_write_json(meta, file.path(rd, "run.json"))
  }
  st <- fix3_stopped(ag_fix_script(), 2L)
  strip(st$rd)
  res <- ag_resume(st$rd, hr_script_client(ag_fix_script()[2:3]))
  expect_identical(res$status, "passed")
  ev <- hr_trace_events(res$trace)
  expect_true("base_commit: unrecorded" %in% ev$note)
  # The ref moved under the run's own edit: a classed error, not a bare git one.
  st <- fix3_stopped(list(ag_fix_script()[[2]], ag_fix_script()[[1]], "Fixed f."), 2L)
  strip(st$rd)
  fix3_commit(st$repo, "R/a.R", "f <- function(x) x + 100")
  expect_error(ag_resume(st$rd, hr_script_client(list("Fixed f."))),
               class = "ag_not_resumable")
})

test_that("a replay is taken against the commit the run started from", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  res <- ag_toy_run(ag_fix_script(), repo = repo)
  expect_identical(res$status, "passed")
  fix3_commit(repo, "R/a.R", c("# a comment upstream", "f <- function(x) x + 0"))
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
})

# ---- what a resume puts back under .harnessr/ --------------------------------

test_that("a resumed run still has the model's notes and the cut tool output", {
  skip_if_no_agent()
  script <- list(
    ag_turn(ag_tc("c1", "bash",
                  command = "mkdir -p .harnessr && echo 'PLAN: change x + 0' > .harnessr/notes.md")),
    ag_turn(ag_tc("c2", "bash", command = "seq 1 20000")),
    ag_turn(ag_tc("c3", "view", path = "R/a.R")),
    ag_turn(ag_tc("c4", "bash", command = "cat .harnessr/notes.md; ls .harnessr/spill")),
    ag_turn(ag_tc("c5", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
    "Fixed f.")
  cfg <- hr_config("automated", scratch.file = "notes.md")
  st <- fix3_stopped(script, 3L, config = cfg)
  spilled <- list.files(file.path(st$rd, "spill"))
  expect_length(spilled, 1L)
  cp <- readRDS(file.path(st$rd, "checkpoint.rds"))
  expect_match(cp$scratch, "PLAN: change x + 0", fixed = TRUE)
  # A killed run has no scratch.md: the checkpoint alone must do.
  unlink(file.path(st$rd, "scratch.md"))
  res <- ag_resume(st$rd, hr_script_client(script[4:6], fallback = function(m, p) "Done."))
  expect_identical(res$status, "passed")
  obs <- fix3_observation(st$rd, "c4")
  expect_match(obs, "PLAN: change x + 0", fixed = TRUE)
  expect_match(obs, spilled, fixed = TRUE)
  expect_false(grepl("No such file", obs, fixed = TRUE))
  # Neither is part of the change.
  expect_false(grepl(".harnessr", res$patch, fixed = TRUE))
  expect_match(readLines(file.path(st$rd, "scratch.md")), "PLAN", fixed = TRUE)
})

test_that("the notes are not read through a link", {
  skip_if_no_agent()
  skip_on_os("windows")
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  outside <- tempfile("outside-")
  writeLines("not the model's notes", outside)
  dir.create(file.path(sb$root, ".harnessr"))
  file.symlink(outside, file.path(sb$root, ".harnessr", "notes.md"))
  expect_null(harnessr:::ag_scratch_text(sb, "notes.md"))
  unlink(file.path(sb$root, ".harnessr", "notes.md"))
  writeLines("mine", file.path(sb$root, ".harnessr", "notes.md"))
  expect_identical(harnessr:::ag_scratch_text(sb, "notes.md"), "mine\n")
})

# ---- ag_replay: the model's own tests ----------------------------------------

test_that("a replay leaves the model's own test files out of its patch, as the run did", {
  skip_if_no_agent()
  script <- list(
    ag_turn(ag_tc("c1", "create", path = "tests/testthat/test-mine.R",
                  content = "test_that('mine', expect_equal(f(2), 3))\n")),
    ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
    "Fixed f.")
  res <- ag_toy_run(script, config = hr_config("laptop", safety.new_tests = TRUE))
  expect_identical(res$status, "passed")
  expect_identical(res$own_tests, "tests/testthat/test-mine.R")
  expect_false(grepl("test-mine.R", res$patch, fixed = TRUE))
  expect_true(file.exists(file.path(res$run_dir, "own-tests", "tests", "testthat", "test-mine.R")))
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_false(grepl("test-mine.R", rp$patch, fixed = TRUE))
  expect_true(rp$same_patch)
})

# ---- a test command read by its exit code ------------------------------------

test_that("a test command can be judged by its exit code", {
  skip_if_no_agent()
  skip_on_os("windows")
  cmd <- c(file.path(R.home("bin"), "Rscript"), "-e",
           "source('R/a.R'); stopifnot(f(1) == 2); cat('ok')")
  repo <- ag_toy_fix_repo()
  task <- ag_task(repo, "Make f add one.", test = cmd, id = "toy", test_parse = "exit")
  expect_identical(task$test_parse, "exit")
  cfg <- hr_config("automated", verifier.baseline = TRUE)
  res <- ag_run(task, hr_script_client(ag_fix_script(), fallback = function(m, p) "Done."),
                cfg, model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 3L)
  # Before the fix the command fails, and the baseline says failed, not error.
  expect_identical(res$baseline$status, "failed")
  # A change that does not fix it fails as a test failure, round after round.
  bad <- list(ag_turn(ag_tc("c1", "edit", path = "R/a.R", old_text = "x + 0",
                            new_text = "x + 5")), "Done.")
  res <- ag_run(task, hr_script_client(bad, fallback = function(m, p) "Done."),
                hr_config("automated", repair.rounds = 1L), model = "mock-model",
                run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "failed")
  expect_identical(res$rounds[[1]]$verdict, "failed")
  # The task as run.json holds it is read the same way: a replay passes.
  ok <- ag_run(task, hr_script_client(ag_fix_script(), fallback = function(m, p) "Done."),
               hr_config("automated"), model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_true(ag_replay(ok$run_dir)$same_patch)
  expect_identical(ag_replay(ok$run_dir)$status, "passed")
})

test_that("test_parse is checked, and the default task is what it was", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  a <- ag_task(repo, "p", test = "testthat")
  b <- ag_task(repo, "p", test = "testthat", test_parse = "testthat")
  expect_identical(a$hash, b$hash)
  expect_false("test_parse" %in% names(a))
  expect_identical(a$hash, harnessr::hr_hash(unclass(a)[setdiff(names(a), c("repo", "hash"))]))
  e <- ag_task(repo, "p", test = c("make", "test"), test_parse = "exit")
  expect_false(identical(e$hash, ag_task(repo, "p", test = c("make", "test"))$hash))
  expect_error(ag_task(repo, "p", test = "true", test_parse = "pytest"), class = "gr_bad_setting")
  expect_identical(utils::tail(names(formals(ag_task)), 1L), "test_parse")
  expect_output(print(e), "read by its exit code", fixed = TRUE)
})

# ---- the model is told what safety.new_tests allows ---------------------------

test_that("the first request says when the model may add test files", {
  skip_if_no_agent()
  first <- function(...) {
    seen <- NULL
    client <- hr_mock_client(function(messages, params) {
      if (is.null(seen)) seen <<- messages
      "Done."
    })
    cfg <- hr_config("laptop", repair.rounds = 0L, guards.empty_patch = FALSE, ...)
    ag_toy_run(list(), client = client, config = cfg)
    seen[[1]]$content
  }
  off <- first()
  on <- first(safety.new_tests = TRUE)
  expect_match(off, "Change the code, never the tests.", fixed = TRUE)
  expect_false(grepl("never the tests.", on, fixed = TRUE))
  expect_match(on, "never the existing tests; you may add new test files", fixed = TRUE)
  expect_match(on, "tests/testthat/test-", fixed = TRUE)
  # The constraint restated after compaction says the same.
  expect_identical(harnessr:::ag_tests_rule(list(safety.new_tests = FALSE)),
                   "Change the code, never the tests.")
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  ctx <- harnessr:::ag_run_ctx(
    ag_task(ag_toy_fix_repo(), "p"), hr_mock_client(), hr_config(
      "laptop", safety.new_tests = TRUE, context.restate_constraints = TRUE),
    "mock-model", sb, hr_trace(), tempfile("rd-"))
  expect_true(any(grepl("you may add new test files", unlist(ctx$constraints), fixed = TRUE)))
})

test_that("resume accepts the original configuration and retains the selected profile", {
  skip_if_no_agent()
  hr_register_profile("resume-small", list(tools.output_tokens = 900L), model = "mock-model",
                      objective = "cost", evidence = list(quality_loss = 0))
  withr::defer(hr_unregister_profile("resume-small"))
  cfg <- hr_config("automated", objective.goal = "cost")
  st <- fix3_stopped(ag_fix_script(), 2L, config = cfg)
  expect_identical(st$res$profile, "resume-small")
  expect_error(ag_resume(st$rd, hr_script_client(list("Done.")), config = hr_config()),
               class = "ag_config_mismatch")
  res <- ag_resume(st$rd, hr_script_client(ag_fix_script()[2:3]), config = cfg)
  expect_identical(res$status, "passed")
  expect_identical(res$profile, "resume-small")
})
