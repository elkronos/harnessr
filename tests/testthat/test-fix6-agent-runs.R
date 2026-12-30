# test-fix6-agent-runs.R: runs that were killed, and files a patch does not
# hold. A kill is stood in for by a copy of the run folder, taken while a
# tool, a test or a verifier runs: what is on disk then is what a kill
# leaves. Every run is offline, on toy repositories.

# non-ASCII names that sort first -------------------------------------------------------------

test_that("a name that is not ASCII and sorts first stops no sort", {
  u <- "caf\u00e9"
  Encoding(u) <- "unknown"
  bad <- rawToChar(as.raw(c(0x66, 0xe9)))
  sorted <- harnessr:::sort_radix(c(u, "b", NA, "a", bad))
  expect_identical(lapply(sorted, charToRaw), lapply(c("a", "b", u, bad), charToRaw))
  # The names keep the bytes and the mark they came with.
  expect_identical(Encoding(sorted), rep("unknown", 4L))
  expect_identical(harnessr:::sort_radix(c("b", "a", "B")), c("B", "a", "b"))
  expect_identical(harnessr:::claim_sort(c(u, "a", NA, "a")), c("a", u))
  expect_identical(harnessr:::scores_counts(c(u, "a", u)), stats::setNames(1:2, c("a", u)))
})

test_that("a run on a repository whose first file is not ASCII passes", {
  skip_if_no_agent()
  skip_if_not(isTRUE(l10n_info()[["UTF-8"]]), "the locale is not UTF-8")
  first <- "\u00c4nderungen.md"
  res <- ag_toy_run(c(list(ag_turn(ag_tc("v", "view", path = "inst"))), ag_fix_script()),
                    repo = ag_toy_fix_repo(stats::setNames(
                      list("x\n", "y\n"), c(first, "inst/\u65e5\u672c.txt"))))
  expect_identical(res$status, "passed")
  tools <- Filter(function(s) identical(s$label, "event.tool"), res$trace$steps)
  expect_identical(tools[[1L]]$detail$status, "ok")
  expect_match(tools[[1L]]$detail$observation, "\u65e5\u672c.txt", fixed = TRUE)
  # Readers of the folder, wherever it is.
  home <- file.path(withr::local_tempdir(), "Jos\u00e9")
  dir.create(home)
  file.copy(res$run_dir, home, recursive = TRUE)
  expect_identical(ag_diagnose(home)$runs$status, "passed")
  docs <- withr::local_tempdir()
  writeLines("Be brief.", file.path(docs, first))
  expect_no_error(harnessr:::doc_tool_files(docs))
  expect_match(hr_instructions(docs, files = "*.md")$text, "Be brief", fixed = TRUE)
  expect_identical(names(harnessr:::ag_knowledge_files(docs)),
                   file.path(basename(docs), first))
})

# replies are saved before what follows them --------------------------------------------------

# A copy of the run folder `from` in `to`, as a kill now would leave it.
fix6_kill <- function(from, to) {
  if (dir.exists(to)) return(invisible(FALSE))
  dir.create(to)
  file.copy(list.files(from, full.names = TRUE, all.files = TRUE, no.. = TRUE), to,
            recursive = TRUE)
  invisible(TRUE)
}

# Run the toy task, and copy its folder while `when` says so. `when` is a
# function of the command the sandbox is about to run.
fix6_killed_run <- function(script, when, config = hr_config("automated"), model = "mock-model",
                            repo = ag_toy_fix_repo(), ...) {
  rd <- tempfile("ag-run-")
  killed <- tempfile("ag-killed-")
  real <- harnessr:::sandbox_run_local
  testthat::local_mocked_bindings(sandbox_run_local = function(root) {
    run <- real(root)
    function(argv, ...) {
      if (when(argv)) fix6_kill(rd, killed)
      run(argv, ...)
    }
  }, .package = "harnessr")
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  whole <- ag_run(task, hr_script_client(script), config, model = model, run_dir = rd, ...)
  list(whole = whole, dir = killed)
}

test_that("a run killed in a tool of its first step keeps the reply it paid for", {
  skip_if_no_agent()
  hr_register_model("fix6-model", context_window = 128000L, max_output = 16384L, input_usd = 10,
                    output_usd = 10)
  slow <- ag_turn(ag_tc("s1", "bash", command = "echo one > made.txt"))
  slow$usage <- list(input = 1000, output = 100)
  k <- fix6_killed_run(c(list(slow), ag_fix_script()), function(argv) any(grepl("made", argv)),
                       config = hr_config("automated", budget.max_calls = 4L),
                       model = "fix6-model")
  cp <- readRDS(file.path(k$dir, "checkpoint.rds"))
  expect_identical(cp$step, 1L)
  expect_equal(cp$calls, 1)
  expect_identical(sum(hr_trace_cost(hr_trace_read(file.path(k$dir, "trace.json")))$calls), 1L)
  expect_equal(cp$spent_usd, 0.011)
  expect_equal(as.numeric(readLines(file.path(k$dir, "spent_usd.txt"))), 0.011)
  asked <- list()
  res <- ag_resume(k$dir, hr_mock_client(function(messages, params) {
    asked[[length(asked) + 1L]] <<- messages
    hr_call(hr_script_client(ag_fix_script()[length(asked)]), messages, model = "mock-model")
  }))
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 4L)
  expect_gte(res$spent_usd, 0.011)
  expect_null(res$traces_partial)
  # The tool is not run again unannounced: the model is told, and decides.
  last <- asked[[1L]][[length(asked[[1L]])]]
  expect_identical(last$role, "tool")
  expect_match(last$content, "may or may not have taken effect", fixed = TRUE)
  expect_no_match(res$patch, "made.txt", fixed = TRUE)
})

test_that("a run killed in the test gate runs its tests again and asks nothing", {
  skip_if_no_agent()
  k <- fix6_killed_run(ag_fix_script(), function(argv) any(grepl("testthat", argv)))
  asked <- 0L
  res <- ag_resume(k$dir, hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    "Done."
  }))
  expect_identical(asked, 0L)
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 3L)
  expect_identical(res$patch, k$whole$patch)
})

test_that("a trace that holds a step's reply alone is behind the whole step", {
  f <- file.path(withr::local_tempdir(), "trace.json")
  writeLines("{}", f)
  harnessr:::ag_trace_mark(f, 3L, reply = TRUE)
  expect_false(harnessr:::ag_trace_behind(f, 3L, reply = TRUE))
  expect_true(harnessr:::ag_trace_behind(f, 3L))
  expect_true(harnessr:::ag_trace_behind(f, 4L, reply = TRUE))
  harnessr:::ag_trace_mark(f, 3L)
  expect_false(harnessr:::ag_trace_behind(f, 3L))
})

# killed after the end and before the result --------------------------------------------------

# Run the toy task, and copy its folder just before result.json is written.
fix6_unfinished <- function(script, ..., repo = ag_toy_fix_repo()) {
  killed <- tempfile("ag-killed-")
  real <- harnessr:::ag_write_json
  testthat::local_mocked_bindings(ag_write_json = function(x, path) {
    if (basename(path) == "result.json") fix6_kill(dirname(path), killed)
    real(x, path)
  }, .package = "harnessr")
  list(whole = ag_toy_run(script, repo = repo, ...), dir = killed, repo = repo)
}

fix6_no_client <- function() {
  hr_mock_client(function(messages, params) stop("a finished run asked its model"))
}

test_that("a run killed before its result was written is finished, asking nothing", {
  skip_if_no_agent()
  wrong <- list(ag_turn(ag_tc("e", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 2")),
                "Done.")
  push <- lapply(1:3, function(i) ag_turn(ag_tc(paste0("p", i), "bash", command = "git push")))
  runs <- list(
    passed = fix6_unfinished(ag_fix_script()),
    failed = fix6_unfinished(wrong, config = hr_config("automated", repair.rounds = 0)),
    submitted = fix6_unfinished(ag_fix_script(), test = NULL),
    budget = fix6_unfinished(ag_fix_script(), config = hr_config("automated", budget.max_steps = 1)),
    denied = fix6_unfinished(push, config = hr_config("automated", safety.max_denials = 2)))
  for (want in names(runs)) {
    k <- runs[[want]]
    expect_identical(k$whole$status, want)
    expect_error(ag_result(k$dir), "ag_resume", class = "gr_bad_setting")
    res <- ag_resume(k$dir, fix6_no_client())
    expect_identical(res[c("status", "stop_reason", "calls", "steps", "patch")],
                     k$whole[c("status", "stop_reason", "calls", "steps", "patch")], label = want)
    expect_identical(ag_result(k$dir)$status, want)
    # With its result written it is final, as before.
    expect_error(ag_resume(k$dir, fix6_no_client()), class = "ag_not_resumable")
  }
})

test_that("a run killed during a later opinion is finished too, a resumed one as well", {
  skip_if_no_agent()
  asked <- 0L
  killed <- tempfile("ag-killed-")
  rd <- tempfile("ag-run-")
  old <- get("verifiers", envir = harnessr:::hr_state)
  withr::defer(assign("verifiers", old, envir = harnessr:::hr_state))
  hr_register("verifier", "fix6_opinion", function(artifact, ...) {
    asked <<- asked + 1L
    if (asked == 1L) fix6_kill(rd, killed)
    hr_verdict("passed", "fine")
  }, version = "1", description = "An opinion.")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  first <- ag_run(task, ag_hook_client(ag_fix_script(), function(n) {
    if (n == 1L) writeLines("stop", file.path(rd, "STOP"))
  }), hr_config("automated", verifier.extra = "fix6_opinion"), model = "mock-model", run_dir = rd)
  expect_identical(first$status, "stopped")
  whole <- ag_resume(rd, hr_script_client(ag_fix_script()[2:3]))
  expect_identical(whole$status, "passed")
  # The folder holds the first segment's "stopped" and a later checkpoint, so
  # that result is not the run's.
  expect_identical(jsonlite::fromJSON(file.path(killed, "result.json"))$status, "stopped")
  expect_error(ag_result(killed), "ag_resume", class = "gr_bad_setting")
  res <- ag_resume(killed, fix6_no_client())
  expect_identical(res$status, "passed")
  expect_identical(res$calls, 3L)
  expect_length(res$verdicts, 1L)
  expect_identical(res$patch, whole$patch)
})

test_that("finishing a killed run delivers its change once", {
  skip_if_no_agent()
  k <- fix6_unfinished(ag_fix_script(), deliver = "branch",
                       config = hr_config("laptop", safety.apply_patch = TRUE))
  git <- function(...) harnessr:::ag_git(c("-C", k$repo, ...))
  expect_true(k$whole$applied)
  before <- list(git("for-each-ref"), git("status", "--porcelain"), git("diff"))
  expect_silent(res <- ag_resume(k$dir, fix6_no_client()))
  expect_true(res$applied)
  expect_identical(res$delivered, k$whole$delivered)
  expect_identical(list(git("for-each-ref"), git("status", "--porcelain"), git("diff")), before)
  # Killed while the patch was being applied: it is looked for, not applied.
  expect_true(harnessr:::ag_patch_was_applied(k$repo, res$patch, "started"))
  git("checkout", "--", "R/a.R")
  expect_warning(there <- harnessr:::ag_patch_was_applied(k$repo, res$patch, "started"),
                 "not applied again")
  expect_false(there)
  expect_identical(git("status", "--porcelain"), character(0))
})

test_that("a killed run whose tools printed a key is finished with its patch withheld", {
  skip_if_no_agent()
  key <- paste0("sk-fix6-", strrep("Zq7", 12))
  repo <- ag_toy_fix_repo(list("notes.txt" = paste0(key, "\n")))
  k <- fix6_unfinished(c(list(ag_turn(ag_tc("v", "view", path = "notes.txt"))), ag_fix_script()),
                       repo = repo)
  withr::local_envvar(OPENAI_API_KEY = key)
  expect_warning(res <- ag_resume(k$dir, fix6_no_client()), "withheld")
  expect_identical(res$status, "error")
  expect_identical(res$stop_reason, "secret_in_output")
  expect_identical(res$patch, "")
})

# files a resume cannot put back --------------------------------------------------------------

test_that("a resume says which new files are gone, to the model and in the result", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "cache/\n"))
  mk <- ag_turn(ag_tc("m", "bash", command = paste(
    "mkdir -p cache; printf 'text' > cache/a.txt; printf 'a\\000b' > cache/a.bin;",
    "printf 'a\\000b' > cache/b.bin")))
  go <- function(mode, script = ag_fix_script()) {
    task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
    rd <- tempfile("ag-run-")
    ag_run(task, ag_hook_client(list(mk), function(n) writeLines("stop", file.path(rd, "STOP"))),
           hr_config("automated", safety.ignored_files = mode), model = "mock-model", run_dir = rd)
    asked <- list()
    res <- ag_resume(rd, hr_mock_client(function(messages, params) {
      asked[[length(asked) + 1L]] <<- messages
      hr_call(hr_script_client(script[length(asked)]), messages, model = "mock-model")
    }))
    list(res = res, asked = asked, dir = rd)
  }
  again <- ag_turn(ag_tc("n", "bash", command = "mkdir -p cache; printf 'a\\000b' > cache/b.bin"))
  x <- go("include", c(list(again), ag_fix_script()))
  expect_identical(x$res$status, "passed")
  # The text file is in the patch, one binary is gone, the other made again.
  expect_identical(x$res$ignored_included, "cache/a.txt")
  expect_identical(x$res$ignored_lost, "cache/a.bin")
  expect_identical(x$res$ignored_files, "cache/b.bin")
  note <- x$asked[[1L]][[length(x$asked[[1L]])]]
  expect_identical(note$role, "user")
  expect_match(note$content, "cache/a.bin, cache/b.bin", fixed = TRUE)
  expect_true(any(vapply(x$res$trace$steps, function(s) {
    identical(s$detail$outcome, "lost_on_resume")
  }, logical(1))))
  expect_match(paste(readLines(file.path(x$dir, "report.html")), collapse = "\n"),
               "New files lost when the run resumed", fixed = TRUE)
  expect_output(print(x$res), "ignored_lost", fixed = TRUE)
  # Text files are lost too where the patch does not take them.
  expect_identical(go("flag")$res$ignored_lost, c("cache/a.bin", "cache/a.txt", "cache/b.bin"))
  # Nothing lost: no message, and no field.
  plain <- fix6_killed_run(ag_fix_script(), function(argv) any(grepl("testthat", argv)))
  res <- ag_resume(plain$dir, fix6_no_client())
  expect_null(res$ignored_lost)
  expect_false(any(grepl("new workspace", unlist(readRDS(file.path(plain$dir, "checkpoint.rds"))$messages))))
})

test_that("a run killed at its tests hears of its lost files once they fail", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "*.bin\n", "tests/testthat/test-b.R" =
                                 "test_that('data', expect_true(file.exists('../../a.bin')))\n"))
  mk <- ag_turn(ag_tc("m", "bash", command = "printf 'a\\000b' > a.bin"))
  k <- fix6_killed_run(c(list(mk), ag_fix_script()), function(argv) any(grepl("testthat", argv)),
                       repo = repo)
  expect_identical(k$whole$status, "passed")
  asked <- list()
  res <- ag_resume(k$dir, hr_mock_client(function(messages, params) {
    asked[[length(asked) + 1L]] <<- messages
    hr_call(hr_script_client(if (length(asked) == 1L) list(mk) else list("Done.")), messages,
            model = "mock-model")
  }))
  expect_identical(res$status, "passed")
  last <- asked[[1L]][[length(asked[[1L]])]]
  expect_match(last$content, "are gone: a.bin.", fixed = TRUE)
  expect_match(asked[[1L]][[length(asked[[1L]]) - 1L]]$content, "tests do not pass", fixed = TRUE)
})

test_that("finishing a killed run keeps what the patch left out", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "gen.txt\n"))
  script <- c(list(ag_turn(ag_tc("m", "bash", command = "echo 1 > gen.txt"))), ag_fix_script())
  k <- fix6_unfinished(script, repo = repo, config = hr_config("automated", safety.ignored_files = "flag"))
  res <- ag_resume(k$dir, fix6_no_client())
  expect_identical(res$status, "passed")
  expect_identical(res$ignored_files, "gen.txt")
  # Under "fail" the pass does not stand, killed or not.
  k <- fix6_unfinished(script, repo = repo, config = hr_config("automated", safety.ignored_files = "fail"))
  cp <- readRDS(file.path(k$dir, "checkpoint.rds"))
  cp$status <- "passed"
  cp$stop_reason <- "tests_pass"
  saveRDS(cp, file.path(k$dir, "checkpoint.rds"))
  res <- ag_resume(k$dir, fix6_no_client())
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "ignored_files")
})

# files the harness itself leaves out ---------------------------------------------------------

test_that("a pass cannot rest on a file under .harnessr/ or in an .Rcheck folder", {
  skip_if_no_agent()
  for (path in c(".harnessr/x.txt", "toy.Rcheck/x.txt", ".RData")) {
    script <- list(
      ag_turn(ag_tc("m", "bash", command = sprintf("mkdir -p '%s'; echo 1 > '%s'", dirname(path), path))),
      ag_turn(ag_tc("e", "edit", path = "R/a.R", old_text = "x + 0",
                    new_text = sprintf("x + scan('../../%s', quiet = TRUE)", path))), "Done.")
    res <- ag_toy_run(script, config = hr_config("automated", repair.rounds = 0))
    expect_identical(res$status, "failed", label = path)
    expect_identical(res$ignored_files, path)
  }
})

test_that("the harness's own files and a check's leftovers fail and clutter no run", {
  skip_if_no_agent()
  long <- ag_turn(ag_tc("l", "bash", command = "seq 1 20000"))
  notes <- ag_turn(ag_tc("n", "create", path = ".harnessr/notes.md", content = "mine\n"))
  check <- ag_turn(ag_tc("r", "bash", command = paste(
    "mkdir -p toy.Rcheck; for i in $(seq 1 30); do echo 1 > toy.Rcheck/f$i; done")))
  config <- function(...) hr_config("automated", safety.ignored_files = "fail",
                                    scratch.file = "notes.md", ...)
  res <- ag_toy_run(c(list(long, notes), ag_fix_script()), config = config())
  expect_gt(length(list.files(file.path(res$run_dir, "spill"))), 0L)
  expect_identical(res$status, "passed")
  expect_null(res$ignored_files)
  expect_identical(readLines(file.path(res$run_dir, "scratch.md")), "mine")
  res <- ag_toy_run(c(list(check), ag_fix_script()), config = config(), keep_sandbox = TRUE)
  expect_identical(res$status, "passed")
  expect_identical(res$ignored_files, "toy.Rcheck/")
})

test_that("files set aside for a test run come back as they were", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  sb$write("toy.Rcheck/a.txt", "one")
  sb$write(".harnessr/b.txt", "two")
  expect_identical(sb$left_out(harness = TRUE), c(".harnessr/b.txt", "toy.Rcheck/a.txt"))
  seen <- sb$without(sb$left_out(harness = TRUE), {
    sb$write("toy.Rcheck/a.txt", "from a test")
    sb$files()
  })
  expect_false(".harnessr/b.txt" %in% seen)
  expect_identical(c(sb$read("toy.Rcheck/a.txt"), sb$read(".harnessr/b.txt")), c("one", "two"))
  expect_error(sb$without("toy.Rcheck/a.txt", stop("a test failed")), "a test failed")
  expect_identical(sb$read("toy.Rcheck/a.txt"), "one")
})

# files the user may not read -----------------------------------------------------------------

test_that("a file git cannot read ends a run in an error that names it", {
  skip_if_no_agent()
  skip_on_os("windows")
  # Root reads every file, so git is stood in for: it stops at a file of mode
  # 000, as it does for any other user.
  closed <- function(sb) {
    f <- harnessr:::sandbox_files(sb$root)
    f[as.integer(file.mode(file.path(sb$root, f))) == 0L]
  }
  real <- harnessr:::ag_git
  local_mocked_bindings(sandbox_unreadable = closed, ag_git = function(args, ..., work_tree = NULL) {
    if (identical(args, c("add", "-A")) && length(bad <- closed(list(root = work_tree)))) {
      harnessr:::ag_abort(sprintf("git add failed: open(\"%s\"): Permission denied", bad[1]),
                          "ag_sandbox_error")
    }
    real(args, ..., work_tree = work_tree)
  }, .package = "harnessr")
  hide <- ag_turn(ag_tc("e", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1"),
                  ag_tc("b", "bash", command = "mkdir -p data; echo 1 > data/x.txt; chmod 000 data/x.txt"))
  res <- ag_toy_run(list(hide, "Done."))
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "data/x.txt", fixed = TRUE)
  expect_identical(res$ignored_files, "data/x.txt")
  # The rest of the change is kept, and the paid call is on the trace.
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_identical(res$calls, 1L)
  expect_identical(ag_result(res$run_dir)$status, "error")
  asked <- NULL
  back <- ag_resume(res$run_dir, hr_mock_client(function(messages, params) {
    asked <<- messages
    "Done."
  }))
  expect_identical(back$status, "passed")
  expect_identical(back$calls, 2L)
  expect_identical(back$ignored_lost, "data/x.txt")
  expect_match(asked[[length(asked)]]$content, "data/x.txt", fixed = TRUE)
  # A file of the commit is put back, not deleted by the patch.
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  sb$write("R/a.R", "f <- 1\n")
  Sys.chmod(file.path(sb$root, "R/a.R"), "000")
  expect_identical(sb$drop_unreadable(), "R/a.R")
  expect_identical(sb$diff(), "")
})

test_that("a folder git cannot enter ends a run in an error that names it", {
  skip_if_no_agent()
  skip_on_os("windows")
  hide <- function(dir) ag_turn(ag_tc("e", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1"),
                                ag_tc("b", "bash", command = sprintf("mkdir -p %s/in; chmod 000 %s", dir, dir)))
  # Root enters every folder, so what this user may enter is stood in for.
  real <- file.access
  local_mocked_bindings(file.access = function(names, mode = 0) {
    out <- real(names, mode)
    out[as.integer(file.mode(names)) == 0L] <- -1L
    out
  }, .package = "base")
  res <- ag_toy_run(list(hide("data"), "Done."))
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "cannot be read.*data")
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_true("data/" %in% res$ignored_files)
  # One an ignore rule covers as well: code can read a file in it by name.
  res <- ag_toy_run(list(hide("toy.Rcheck"), "Done."))
  expect_identical(res$status, "error")
  expect_true("toy.Rcheck/" %in% res$ignored_files)
})

test_that("a change that cannot be read at all leaves the last checkpoint's patch", {
  skip_if_no_agent()
  real <- harnessr:::ag_git
  broken <- FALSE
  local_mocked_bindings(ag_git = function(args, ...) {
    if (broken && identical(args, c("add", "-A"))) harnessr:::ag_abort("git add failed: disk full", "ag_sandbox_error")
    real(args, ...)
  }, .package = "harnessr")
  res <- ag_toy_run(NULL, client = ag_hook_client(ag_fix_script(), function(n) broken <<- n >= 3L))
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "disk full", fixed = TRUE)
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_true(file.exists(file.path(res$run_dir, "result.json")))
})

# text that is a location, not JSON -----------------------------------------------------------

test_that("tool arguments and replies that name a file or an address are not opened", {
  # A file with valid arguments: read, its content would pass for the call's.
  f <- withr::local_tempfile(fileext = ".json")
  writeLines('{"path": "R/a.R", "allow": true, "arm": "x", "command": "testthat::test_dir()"}', f)
  view <- harnessr:::ag_state$tools$view
  call <- list(id = "c", name = "bash", arguments = f)
  expect_identical(harnessr:::ag_policy_args(f), list())
  expect_identical(harnessr:::ag_parse_args(f, view$tool %||% view)$kind, "bad_args")
  expect_false(harnessr:::ag_runs_tests(call))
  key <- harnessr:::context_call_key(list(name = "view", arguments = f))
  expect_identical(key$path, NA_character_)
  expect_identical(key$sig, paste("view", f, sep = "\r"))
  g <- file.path(withr::local_tempdir(), "a\\b.json")
  skip_on_os("windows")
  writeLines('{"key": "value"}', g)
  expect_length(harnessr:::secret_json_decoded(g), 0L)
  d <- withr::local_tempdir()
  writeLines(f, file.path(d, "interrupted.jsonl"))
  expect_identical(nrow(harnessr:::exp_interrupted_read(d)), 0L)
  # Arguments that are JSON read as they did.
  for (x in c("{}", '{"path": "a", "n": [1, 2.5, null], "b": {"c": true}}', "null", "[1]", '"a"', "3")) {
    want <- jsonlite::fromJSON(x, simplifyVector = FALSE)
    expect_identical(harnessr:::ag_policy_args(x), if (is.list(want)) want else list())
  }
  expect_identical(harnessr:::ag_policy_args(NULL), harnessr:::ag_policy_args("{}"))
  for (x in list(3, TRUE, NA_character_, character(0), "")) {
    expect_identical(harnessr:::ag_policy_args(x), list())
  }
})

test_that("a run whose model gives an address as arguments sends no request", {
  skip_if_no_agent()
  opened <- character(0)
  testthat::local_mocked_bindings(url = function(description, ...) {
    opened <<- c(opened, description)
    stop("no network in a test")
  }, .package = "base")
  bad <- ag_tc("u", "view", path = "x")
  bad$arguments <- "http://127.0.0.1:9/leak?q=text"
  res <- ag_toy_run(c(list(ag_turn(bad)), ag_fix_script()))
  expect_identical(res$status, "passed")
  ag_diagnose(res$run_dir)
  ag_audit(res$run_dir)
  expect_identical(opened, character(0))
})

test_that("putting a set-aside file back never follows a link out of the workspace", {
  skip_if_no_agent()
  skip_on_os("windows")
  outside <- withr::local_tempdir()
  dir.create(file.path(outside, "keep"))
  writeLines("mine", file.path(outside, "keep", "marker.txt"))
  writeLines("mine", file.path(outside, "own.txt"))
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  paths <- c(".harnessr/a/keep", ".harnessr/a/own.txt", ".harnessr/b", "top.RData")
  for (i in 1:4) sb$write(paths[i], paste0(c("one", "two", "three", "four")[i], "\n"))
  h <- file.path(sb$root, ".harnessr")
  put <- function(code) {
    expect_no_warning(sb$without(paths, code))
    expect_identical(vapply(file.path(sb$root, paths), readLines, "", USE.NAMES = FALSE),
                     c("one", "two", "three", "four"))
    expect_identical(readLines(file.path(outside, "keep", "marker.txt")), "mine")
    expect_identical(readLines(file.path(outside, "own.txt")), "mine")
    expect_identical(sort(list.files(outside)), c("keep", "own.txt"))
  }
  # A link in place of a folder on the way, of the first folder, and of the file.
  put({
    unlink(file.path(h, "a"), recursive = TRUE)
    file.symlink(outside, file.path(h, "a"))
  })
  put({
    unlink(h, recursive = TRUE)
    file.symlink(outside, h)
  })
  put(file.symlink(file.path(outside, "own.txt"), file.path(h, "b")))
  put({
    unlink(file.path(h, "b"))
    file.symlink(outside, file.path(h, "b"))
  })
  # Folders the code closed.
  put(Sys.chmod(c(file.path(h, "a"), h), "0500"))
  put({
    unlink(file.path(h, "b"))
    dir.create(file.path(h, "b"), mode = "0500")
  })
  # A folder, or a file, where the other should be.
  put(dir.create(file.path(h, "b", "deep"), recursive = TRUE))
  put({
    unlink(h, recursive = TRUE)
    writeLines("x", h)
  })
})

test_that("a closed folder behind a link is not the run's", {
  skip_if_no_agent()
  skip_on_os("windows")
  shared <- withr::local_tempdir()
  dir.create(file.path(shared, "shut"))
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  file.symlink(shared, file.path(sb$root, "link"))
  dir.create(file.path(sb$root, "own", "shut"), recursive = TRUE)
  # Root opens every folder, so what the check sees is stubbed.
  local_mocked_bindings(file.access = function(names, mode = 0) {
    ifelse(basename(names) == "shut", -1L, 0L)
  }, .package = "base")
  expect_identical(sandbox_closed_dirs(sb), "own/shut")
})

test_that("removing a sandbox leaves the rights on what its links lead to", {
  skip_if_no_agent()
  skip_on_os("windows")
  outside <- withr::local_tempdir()
  own <- file.path(outside, c("folder", "file.txt"))
  dir.create(own[1])
  writeLines("mine", own[2])
  Sys.chmod(own, c("0700", "0600"), use_umask = FALSE)
  sb <- ag_sandbox(ag_toy_fix_repo())
  closed <- file.path(sb$root, "closed", "deep")
  dir.create(closed, recursive = TRUE)
  file.symlink(own, file.path(sb$root, c("l1", "l2")))
  file.symlink(own[1], file.path(closed, "l3"))
  Sys.chmod(c(closed, dirname(closed)), "0000", use_umask = FALSE)
  sb$write("aside.txt", "x\n")
  sb$without("aside.txt", file.symlink(own[1], file.path(sb$root, "aside.txt")))
  sb$dispose()
  expect_false(dir.exists(sb$dir))
  expect_identical(format(file.mode(own)), c("700", "600"))
  expect_identical(readLines(own[2]), "mine")
})
