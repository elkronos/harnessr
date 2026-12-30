# Defects found by review in the coding agent's run, sandbox, tools, task
# sets and task verification. Each test failed before its fix. Everything
# here is offline: script, mock or local backend clients, the copy sandbox.

# A Latin-1 file in a toy repository: R/latin.R, three lines, the first
# with byte 0xE9.
fix2_latin_repo <- function() {
  repo <- ag_toy_fix_repo()
  writeBin(c(charToRaw("# caf"), as.raw(0xe9), charToRaw(" needle here\ng <- function(a) a\nbeta <- 2\n")),
           file.path(repo, "R", "latin.R"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "-q", "--no-verify", "-m", "latin"))
  repo
}

# A context for ag_tool_run() with the given built-in tools.
fix2_tool_ctx <- function(sb, tools = c("bash", "search", "view", "edit", "create"), ...) {
  c(list(sandbox = sb, root = sb$root, timeout = 60, observation_cap = 2000,
         tools = lapply(tools, function(n) harnessr:::ag_state$tools[[n]]$tool)), list(...))
}

fix2_run_tool <- function(ctx, name, ...) {
  harnessr:::ag_tool_run(ag_tc(paste0("c-", name), name, ...), ctx)
}

# The copy sandbox registered as one that isolates, so a local backend
# client can stand in for a client that calls a real model. Removed after.
fix2_fake_isolating <- function(env = parent.frame()) {
  copy <- harnessr:::ag_entry("sandboxes", "copy", "sandbox")
  harnessr:::register_agent_sandbox("fix2-iso", copy$fn, description = "test stand-in",
                                    isolates = TRUE)
  withr::defer(fix2_unregister("sandboxes", "fix2-iso"), envir = env)
  "fix2-iso"
}

# Take a module registered for a test out of the agent layer's registry.
fix2_unregister <- function(slot, name) {
  st <- harnessr:::ag_state
  reg <- st[[slot]]
  reg[[name]] <- NULL
  st[[slot]] <- reg
  invisible(NULL)
}

# A local function standing in for a real client: it plays `script` and
# counts the requests it was sent.
fix2_backend <- function(script, model) {
  env <- new.env()
  env$n <- 0L
  cl <- hr_backend_client(function(messages, params) {
    env$n <- env$n + 1L
    t <- if (env$n <= length(script)) script[[env$n]] else "Done."
    if (is.character(t)) {
      return(gr_result(TRUE, t, finish_reason = "stop",
                       usage = list(input = 5000L, output = 1000L, provenance = "reported")))
    }
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls,
              usage = list(input = 5000L, output = 1000L, provenance = "reported"))
  }, model = model)
  cl$.sends_tools <- TRUE
  list(client = cl, sent = function() env$n)
}

# the end-of-run credential check reads the trace's strings as decoded -----

test_that("a credential with a character JSON escapes is found in the saved trace", {
  skip_if_no_agent()
  f <- tempfile(fileext = ".json")
  for (value in c("pa\"ss\\word123456", "tab\tpassword123456", "two\nline-password-123456")) {
    withr::with_envvar(c(DB_PASSWORD = value), {
      writeLines(as.character(jsonlite::toJSON(list(steps = list(list(observation = paste("P =", value)))),
                                               auto_unbox = TRUE, pretty = TRUE)), f)
      # The file's own lines do not hold the value as it is.
      expect_identical(hr_secrets_found(readLines(f, warn = FALSE)), character(0))
      expect_identical(harnessr:::ag_trace_secrets(f), "DB_PASSWORD")
    })
  }
  # A file that does not parse is still searched line by line.
  withr::with_envvar(c(DB_PASSWORD = "plain-password-123456"), {
    writeLines(c("{ not json", "P = plain-password-123456"), f)
    expect_identical(harnessr:::ag_trace_secrets(f), "DB_PASSWORD")
  })
})

test_that("a run whose trace holds an escaped credential is withheld", {
  skip_if_no_agent()
  value <- "pa\"ss\\word123456"
  repo <- ag_toy_fix_repo(list("config/dev.env" = paste0("P=", value, "\n")))
  script <- list(ag_turn(ag_tc("c1", "view", path = "config/dev.env")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  withr::with_envvar(c(DB_PASSWORD = value), {
    res <- suppressWarnings(ag_toy_run(script, repo = repo))
  })
  expect_identical(res$status, "error")
  expect_identical(res$stop_reason, "secret_in_output")
  expect_identical(unlist(res$secrets_found), "DB_PASSWORD")
  expect_identical(res$patch, "")
  expect_identical(res$patch_lines, 0L)
  expect_false(file.exists(file.path(res$run_dir, "report.html")))
  expect_identical(file.size(file.path(res$run_dir, "patch.diff")), 0)
})

# a folder that is a git repository of its own -----------------------------

test_that("a nested git repository's files are in the patch as plain files", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  sh <- Sys.which("sh")
  res <- sb$exec(c(sh, "-c", paste(
    "mkdir impl && cd impl && git init -q . &&",
    "printf 'f <- function(x) x + 1\\n' > f.R && git add f.R &&",
    "git -c user.name=a -c user.email=a@b.c -c commit.gpgsign=false commit -q --no-verify -m x")))
  expect_identical(res$status, "passed")
  patch <- sb$diff()
  expect_match(patch, "+f <- function(x) x + 1", fixed = TRUE)
  expect_match(patch, "b/impl/f.R", fixed = TRUE)
  expect_no_match(patch, "Subproject commit", fixed = TRUE)
  expect_no_match(patch, "160000", fixed = TRUE)
  # The nested repository itself is left as the command made it.
  expect_true(dir.exists(file.path(sb$root, "impl", ".git")))
  # The protected-path check sees the files too.
  expect_identical(sb$changed("impl")$path, "impl/f.R")
  # The patch puts the files back over a workspace that still holds the folder.
  sb$reset(patch)
  expect_identical(sb$diff(), patch)
  expect_identical(readLines(file.path(sb$root, "impl", "f.R")), "f <- function(x) x + 1")
})

test_that("a nested git repository with no commit does not stop the run", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  sb$exec(c(Sys.which("sh"), "-c", "mkdir fixture && cd fixture && git init -q . && echo hi > a.txt"))
  patch <- expect_no_error(sb$diff())
  expect_match(patch, "b/fixture/a.txt", fixed = TRUE)
  expect_no_error(sb$ignored())
  expect_true(dir.exists(file.path(sb$root, "fixture", ".git")))
  expect_identical(harnessr:::sandbox_nested_git(sb$root), "fixture/.git")

  script <- list(ag_turn(ag_tc("c1", "bash",
                               command = "mkdir fixture && cd fixture && git init -q . && echo hi > a.txt")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  res <- ag_toy_run(script)
  expect_identical(res$status, "passed")
  expect_match(res$patch, "b/fixture/a.txt", fixed = TRUE)
})

# a model with no registered price -----------------------------------------

test_that("a real model with no price is refused under a dollar cap, and its cost is NA when allowed", {
  skip_if_no_agent()
  kind <- fix2_fake_isolating()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  cfg <- hr_config("automated", budget.max_usd = 0.01)
  model <- "fix2-model-nobody-priced"
  b <- fix2_backend(ag_fix_script(), model)
  err <- tryCatch(ag_run(task, b$client, cfg, model = model, run_dir = tempfile("run-"),
                         sandbox = kind), error = function(e) e)
  expect_s3_class(err, "ag_unsafe")
  expect_match(conditionMessage(err), "no registered price", fixed = TRUE)
  expect_identical(b$sent(), 0L)

  rd <- tempfile("run-")
  res <- suppressWarnings(ag_run(task, b$client, cfg, model = model, run_dir = rd, sandbox = kind,
                                 allow_uncapped = TRUE))
  expect_identical(res$status, "passed")
  expect_identical(res$spent_usd, NA_real_)
  expect_identical(res$spent_known_usd, 0)
  expect_true(res$spend_unknown)
  expect_true("budget.max_usd" %in% res$caps_off)
  run <- jsonlite::read_json(file.path(rd, "run.json"))
  expect_true(run$uncapped)
  expect_true(run$usd_cap_unenforced)
  written <- jsonlite::read_json(file.path(rd, "result.json"))
  expect_null(written$spent_usd)
  expect_true(written$spend_unknown)
  expect_identical(ag_result(rd)$spent_usd, NA_real_)
  expect_output(print(res), "cost unknown", fixed = TRUE)
  ev <- hr_trace_events(res$trace)
  expect_true(any(ev$label == "event.cap"))

  # The experiment runner passes the unknown cost on as NA, never as 0.
  b2 <- fix2_backend(ag_fix_script(), model)
  runner <- ag_experiment_runner(b2$client, model = model, sandbox = kind)
  local_mocked_bindings(ag_run = function(...) harnessr:::ag_result(rd))
  rec <- runner(cfg, task, 1L, tempfile("run-"))
  expect_identical(rec$spent_usd, NA_real_)
})

test_that("an offline run on a model name with no price still costs a known nothing", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  client <- hr_script_client(ag_fix_script(), fallback = function(messages, params) "Done.")
  res <- suppressWarnings(ag_run(task, client, hr_config("automated"),
                                 model = "fix2-model-nobody-priced", run_dir = tempfile("run-")))
  expect_identical(res$status, "passed")
  expect_identical(res$spent_usd, 0)
  expect_null(res$spend_unknown)
  expect_false(jsonlite::read_json(file.path(res$run_dir, "run.json"))$usd_cap_unenforced)
})

# seconds of a resumed run ---------------------------------------------------

test_that("metrics$seconds of a resumed run leaves out the time it sat stopped", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("run-")
  client <- ag_hook_client(ag_fix_script(), function(n) if (n == 2L) writeLines("stop", file.path(rd, "STOP")))
  first <- ag_run(task, client, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(first$status, "stopped")
  Sys.sleep(4)
  res <- ag_resume(rd, hr_script_client(ag_fix_script()[-1], fallback = function(m, p) "Done."))
  expect_identical(res$status, "passed")
  m <- res$metrics
  expect_gte(res$seconds_since_start, 4)
  expect_lt(m$seconds, res$seconds_since_start - 3)
  cp <- readRDS(file.path(rd, "checkpoint.rds"))
  expect_equal(m$seconds, cp$elapsed_s, tolerance = 1.5)
})

# the task set version in every locale ------------------------------------------

test_that("a task set's version does not depend on the collation locale", {
  spec <- list(list(id = "t1", prompt = "Fix the bug.", test = "testthat",
                    protected = c("tests/", "NAMESPACE", "man/", "src-a/", "src_b/", "Zed", "abc"),
                    files = list("run.R" = "cat(1)\n")))
  in_c <- withr::with_collate("C", ag_task_set(spec, "demo"))
  expect_identical(in_c$specs[[1]]$protected,
                   c("NAMESPACE", "Zed", "abc", "man/", "src-a/", "src_b/", "tests/"))
  other <- suppressWarnings(tryCatch(withr::with_collate("en_US.UTF-8", {
    if (identical(Sys.getlocale("LC_COLLATE"), "en_US.UTF-8")) ag_task_set(spec, "demo")
  }), error = function(e) NULL))
  skip_if(is.null(other), "the en_US.UTF-8 collation is not available")
  expect_identical(other$version, in_c$version)
  dir <- tempfile("sets-")
  f <- ag_task_set_write(other, dir)
  expect_identical(withr::with_collate("C", ag_task_set_read(f))$version, in_c$version)
})

test_that("a set written with protected paths in a locale's order still reads, and a changed one does not", {
  spec <- list(list(id = "t1", prompt = "Fix the bug.", test = "testthat",
                    protected = c("man/", "NAMESPACE", "tests/"),
                    files = list("run.R" = "cat(1)\n")))
  # As an earlier version wrote it under en_US.UTF-8: man/, NAMESPACE, tests/.
  old <- harnessr:::ag_task_set_build(spec, "demo", protected_as_given = TRUE)
  now <- ag_task_set(spec, "demo")
  expect_false(identical(old$version, now$version))
  dir <- tempfile("sets-")
  f <- ag_task_set_write(old, dir)
  back <- ag_task_set_read(f)
  expect_identical(back$version, old$version)
  expect_identical(back$specs[[1]]$protected, c("man/", "NAMESPACE", "tests/"))
  # A file whose content changed is refused as before.
  txt <- readLines(f)
  writeLines(sub("Fix the bug.", "Fix another bug.", txt, fixed = TRUE), f)
  expect_error(ag_task_set_read(f), class = "ag_task_set_changed")
})

# files that are not UTF-8 ----------------------------------------------------

test_that("view shows a Latin-1 file as text, with a note, and never as NA", {
  skip_if_no_agent()
  sb <- ag_sandbox(fix2_latin_repo())
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb)
  o <- expect_no_warning(fix2_run_tool(ctx, "view", path = "R/latin.R"))
  expect_true(o$ok)
  lines <- strsplit(o$text, "\n", fixed = TRUE)[[1]]
  expect_length(lines, 4L)
  expect_match(lines[1], "not UTF-8", fixed = TRUE)
  expect_identical(lines[2], "     1  # café needle here")
  expect_identical(lines[3], "     2  g <- function(a) a")
  expect_false(any(grepl("NA$", lines)))
  expect_true(validUTF8(o$text))
  part <- fix2_run_tool(ctx, "view", path = "R/latin.R", start = 2, end = 2)
  expect_match(part$text, "     2  g <- function(a) a", fixed = TRUE)
})

test_that("search matches lines of a Latin-1 file", {
  skip_if_no_agent()
  sb <- ag_sandbox(fix2_latin_repo())
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb)
  o <- expect_no_warning(fix2_run_tool(ctx, "search", pattern = "needle"))
  expect_match(o$text, "R/latin.R:1: # café needle here", fixed = TRUE)
  o <- fix2_run_tool(ctx, "search", pattern = "café")
  expect_match(o$text, "R/latin.R:1:", fixed = TRUE)
  o <- fix2_run_tool(ctx, "search", pattern = "function\\(a\\)", regex = TRUE)
  expect_match(o$text, "R/latin.R:2: g <- function(a) a", fixed = TRUE)
})

test_that("edit changes a Latin-1 file and keeps its encoding", {
  skip_if_no_agent()
  sb <- ag_sandbox(fix2_latin_repo())
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb)
  bytes <- function() readBin(file.path(sb$root, "R", "latin.R"), "raw", 1000)
  o <- expect_no_warning(fix2_run_tool(ctx, "edit", path = "R/latin.R", old_text = "a) a",
                                       new_text = "a) a + 1"))
  expect_true(o$ok)
  expect_identical(bytes(), c(charToRaw("# caf"), as.raw(0xe9),
                              charToRaw(" needle here\ng <- function(a) a + 1\nbeta <- 2\n")))
  # Text copied from view, with the accented letter, matches and is written
  # back as one Latin-1 byte.
  o <- fix2_run_tool(ctx, "edit", path = "R/latin.R", old_text = "café needle",
                     new_text = "café crème")
  expect_true(o$ok)
  expect_identical(bytes()[1:17], c(charToRaw("# caf"), as.raw(0xe9), charToRaw(" cr"),
                                    as.raw(0xe8), charToRaw("me here")))
  # A character the file's encoding has no byte for is refused, with a reason.
  before <- bytes()
  o <- fix2_run_tool(ctx, "edit", path = "R/latin.R", old_text = "beta <- 2",
                     new_text = "beta <- '中'")
  expect_false(o$ok)
  expect_identical(o$kind, "bad_args")
  expect_match(o$text, "no byte for", fixed = TRUE)
  expect_identical(bytes(), before)
  # No match says so, with no R error.
  o <- fix2_run_tool(ctx, "edit", path = "R/latin.R", old_text = "not there", new_text = "x")
  expect_identical(o$kind, "no_match")
})

test_that("a file's bytes come back unchanged from a read and a write", {
  skip_if_no_agent()
  sb <- ag_sandbox(fix2_latin_repo())
  on.exit(sb$dispose(), add = TRUE)
  f <- file.path(sb$root, "R", "latin.R")
  before <- readBin(f, "raw", 1000)
  sb$write("R/latin.R", sb$read("R/latin.R"))
  expect_identical(readBin(f, "raw", 1000), before)
  expect_identical(sb$diff(), "")
  expect_identical(harnessr:::ag_file_text("plain")$encoding, "UTF-8")
  # Whatever the bytes are read as, turning the text back gives the bytes.
  odd <- as.raw(c(0x61, 0x81, 0x8d, 0xe9))
  dec <- harnessr:::ag_file_text(harnessr:::ag_bytes_text(odd))
  expect_true(validUTF8(dec$text))
  expect_identical(harnessr:::ag_file_bytes(dec$text, dec$encoding), odd)
})

# a patch with bytes that are not UTF-8 ----------------------------------------

test_that("a patch that changes a Latin-1 file is counted, reported and applied as bytes", {
  skip_if_no_agent()
  repo <- fix2_latin_repo()
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  f <- file.path(sb$root, "R", "latin.R")
  new <- c(charToRaw("# caf"), as.raw(0xe9), charToRaw(" needle here\ng <- function(a) a + 1\nbeta <- 2\n"))
  writeBin(new, f)
  patch <- sb$diff()
  expect_false(validUTF8(patch))
  expect_identical(harnessr:::ag_patch_lines(patch),
                   length(strsplit(iconv(patch, "latin1", "UTF-8"), "\n", fixed = TRUE)[[1]]))
  expect_identical(harnessr:::ag_patch_lines(patch), 9L)
  expect_identical(harnessr:::ag_patch_lines(""), 0L)
  expect_no_error(sb$reset(patch))
  expect_identical(readBin(f, "raw", 1000), new)
  expect_identical(sb$diff(), patch)

  script <- list(ag_turn(ag_tc("c1", "bash",
                               command = "LC_ALL=C sed -i.bak 's/a) a/a) a + 1/' R/latin.R && rm R/latin.R.bak")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  res <- expect_no_warning(ag_toy_run(script, repo = repo))
  expect_identical(res$status, "passed")
  on_disk <- readBin(file.path(res$run_dir, "patch.diff"), "raw", 1e5)
  expect_identical(res$patch_lines, as.integer(sum(on_disk == as.raw(10L))))
  expect_gt(res$patch_lines, 10L)
  expect_true(as.raw(0xe9) %in% on_disk)
  expect_true(file.exists(file.path(res$run_dir, "report.html")))
})

test_that("keep-best puts back a patch with bytes that are not UTF-8", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "bash",
                               command = "LC_ALL=C sed -i.bak 's/a) a/a) a + 1/' R/latin.R && rm R/latin.R.bak")),
                 "Done 1.", "Done 2.", "Done 3.",
                 ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + (")),
                 "Done 4.", "Done 5.")
  res <- suppressWarnings(ag_toy_run(script, repo = fix2_latin_repo()))
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "repair_rounds")
  expect_match(iconv(res$patch, "latin1", "UTF-8"), "a) a + 1", fixed = TRUE)
})

# the trace of a run that is killed ----------------------------------------------

test_that("a killed run leaves its trace, and a resume adds to it", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("run-")
  killed <- tempfile("killed-")
  script <- list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "view", path = "tests/testthat/test-a.R")),
                 ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  # The folder as it is while the third request is out is the folder a kill
  # there leaves behind.
  client <- ag_hook_client(script, function(n) {
    if (n == 3L) {
      dir.create(killed)
      file.copy(list.files(rd, full.names = TRUE, all.files = TRUE, no.. = TRUE), killed,
                recursive = TRUE)
    }
  })
  # every_step: the default leaves a save out when the last one was slow,
  # which a loaded machine could make of any save.
  whole <- ag_run(task, client, hr_config("automated", loop.trace_save = "every_step"),
                  model = "mock-model", run_dir = rd)
  expect_identical(whole$status, "passed")
  expect_false(file.exists(file.path(killed, "result.json")))
  expect_true(file.exists(file.path(killed, "trace.json")))
  cp <- readRDS(file.path(killed, "checkpoint.rds"))
  expect_identical(cp$step, 2L)
  first <- hr_trace_read(file.path(killed, "trace.json"))
  expect_identical(sum(hr_trace_cost(first)$calls), 2L)

  res <- ag_resume(killed, hr_script_client(script[3:4], fallback = function(m, p) "Done."))
  expect_identical(res$status, "passed")
  expect_identical(res$resumes, 1L)
  expect_true(all(file.exists(file.path(killed, c("trace.json", "trace-resume-1.json")))))
  expect_identical(res$calls, 4L)
  expect_null(res$traces_missing)
  # The token counts cover the whole run, as calls and steps do.
  expect_identical(res$metrics$tokens_in + res$metrics$tokens_out,
                   as.integer(readRDS(file.path(killed, "checkpoint.rds"))$tokens))
  both <- lapply(file.path(killed, c("trace.json", "trace-resume-1.json")), hr_trace_read)
  expect_identical(res$metrics$tokens_in,
                   as.integer(sum(vapply(both, function(t) sum(hr_trace_cost(t)$paid_in), numeric(1)))))
})

test_that("a resume never writes over the trace of a killed resume, and says when a trace is missing", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("run-")
  client <- ag_hook_client(ag_fix_script(), function(n) if (n == 2L) writeLines("stop", file.path(rd, "STOP")))
  first <- ag_run(task, client, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(first$status, "stopped")
  expect_identical(harnessr:::ag_resume_segments(rd), 0L)
  # A resume that was killed: its trace is there, result.json still says 0.
  writeLines("{}", file.path(rd, "trace-resume-1.json"))
  expect_identical(harnessr:::ag_resume_segments(rd), 1L)
  # A first segment from a version that saved the trace only at the end.
  unlink(file.path(rd, "trace.json"))
  res <- ag_resume(rd, hr_script_client(ag_fix_script()[-1], fallback = function(m, p) "Done."))
  expect_identical(res$resumes, 2L)
  expect_identical(readLines(file.path(rd, "trace-resume-1.json")), "{}")
  expect_true(file.exists(file.path(rd, "trace-resume-2.json")))
  expect_identical(unlist(res$traces_missing), "trace.json")
  expect_identical(res$metrics$tokens_in, NA_integer_)
  expect_identical(res$metrics$tokens_out, NA_integer_)
})

# hr_options(offline_only) holds for a run ------------------------------------------

test_that("a run never turns a person's offline_only switch off", {
  skip_if_no_agent()
  kind <- fix2_fake_isolating()
  hr_mock_client()
  b <- fix2_backend(ag_fix_script(), "mock-model")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  old <- hr_options(offline_only = TRUE)
  on.exit(hr_options(old), add = TRUE)
  rd <- tempfile("run-")
  err <- tryCatch(ag_run(task, b$client, hr_config("automated"), model = "mock-model",
                         run_dir = rd, sandbox = kind), error = function(e) e)
  expect_s3_class(err, "hr_offline_only")
  expect_identical(b$sent(), 0L)
  expect_false(dir.exists(rd))
  expect_true(hr_options("offline_only"))
  expect_true(harnessr:::ag_offline_only(list(offline = FALSE)))
  # An offline client runs as before, and the switch is still on after.
  res <- ag_toy_run(ag_fix_script())
  expect_identical(res$status, "passed")
  expect_true(hr_options("offline_only"))
  hr_options(offline_only = FALSE)
  expect_false(harnessr:::ag_offline_only(list(offline = FALSE)))
  expect_true(harnessr:::ag_offline_only(list(offline = TRUE)))
})

# the verifier's time limit is the run's --------------------------------------------

test_that("ag_task_set_verify() allows a test run what a run allows it, and passes sandbox arguments", {
  skip_if_no_agent()
  expect_null(formals(ag_task_set_verify)$run_timeout)
  expect_true("..." %in% names(formals(ag_task_set_verify)))
  expect_identical(harnessr:::ag_run_test_timeout(),
                   as.numeric(hr_config("automated")$values[["tools.timeout_s"]]))
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper()))
  solution <- paste0("diff --git a/R/a.R b/R/a.R\n--- a/R/a.R\n+++ b/R/a.R\n@@ -1 +1 @@\n",
                     "-f <- function(x) x + 0\n+f <- function(x) x + 1\n")
  spec <- list(id = "slow", prompt = "Make f add one.", test = harnessr:::ag_toy_test_argv(),
               repo = TRUE, source = list(solution = solution),
               hidden = list("tests/testthat/test-a.R" =
                               "Sys.sleep(3)\ntest_that('f adds one', expect_equal(f(1), 2))\n"))
  set <- ag_task_set(list(spec), "slowset")
  seen <- NULL
  copy <- harnessr:::ag_entry("sandboxes", "copy", "sandbox")
  harnessr:::register_agent_sandbox("fix2-args", function(repo, ref = "HEAD", dir = NULL, marker = NULL) {
    seen <<- marker
    copy$fn(repo, ref, dir)
  }, description = "records its argument")
  withr::defer(fix2_unregister("sandboxes", "fix2-args"))
  kept <- ag_task_set_verify(set, repo, sandbox = "fix2-args", progress = FALSE, marker = "here")
  expect_identical(seen, "here")
  ver <- attr(kept, "verification")
  expect_true(ver$kept)
  slowest <- attr(kept, "test_seconds")
  expect_named(slowest, "slow")
  expect_gte(slowest[["slow"]], 3)
  expect_lte(slowest[["slow"]], ver$seconds)
  # Under the limit a run would give the same tests, the task is dropped.
  # The default limit is the reference configuration's, whatever `timeout` says.
  seen_timeout <- NULL
  local_mocked_bindings(ag_verify_one = function(s, repo, sandbox, timeout, sandbox_args = list()) {
    seen_timeout <<- c(seen_timeout, timeout)
    list(before = "failed", after = "passed", reason = NA_character_, test_seconds = 1)
  })
  ag_task_set_verify(set, repo, sandbox = "copy", progress = FALSE)
  ag_task_set_verify(set, repo, sandbox = "copy", progress = FALSE, run_timeout = Inf)
  ag_task_set_verify(set, repo, sandbox = "copy", progress = FALSE, timeout = 20)
  expect_identical(seen_timeout, c(harnessr:::ag_run_test_timeout(), 900, 20))
  expect_error(ag_task_set_verify(set, repo, sandbox = "copy", run_timeout = -1),
               class = "gr_bad_setting")
})

test_that("ag_task_set_verify() drops a task whose tests take longer than a run allows", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper()))
  solution <- paste0("diff --git a/R/a.R b/R/a.R\n--- a/R/a.R\n+++ b/R/a.R\n@@ -1 +1 @@\n",
                     "-f <- function(x) x + 0\n+f <- function(x) x + 1\n")
  spec <- list(id = "slow", prompt = "Make f add one.", test = harnessr:::ag_toy_test_argv(),
               repo = TRUE, source = list(solution = solution),
               hidden = list("tests/testthat/test-a.R" =
                               "Sys.sleep(4)\ntest_that('f adds one', expect_equal(f(1), 2))\n"))
  set <- ag_task_set(list(spec), "slowset")
  err <- tryCatch(ag_task_set_verify(set, repo, sandbox = "copy", run_timeout = 1, progress = FALSE),
                  error = function(e) e)
  expect_s3_class(err, "ag_no_tasks")
})

test_that("ag_sandbox_size() says when a test run is slower than a run allows", {
  limit <- harnessr:::ag_run_test_timeout()
  runs <- data.frame(task = c("quick", "slow"), repeat_n = 1L, status = "passed",
                     seconds = c(2, limit + 20), memory_mb = c(100, 200), oom = FALSE,
                     stringsAsFactors = FALSE)
  s <- harnessr:::ag_sandbox_size_suggest(runs, list(), "8g")
  expect_identical(s$slow_tasks, "slow")
  expect_match(s$note, "tools.timeout_s", fixed = TRUE)
  runs$seconds <- c(2, 3)
  s <- harnessr:::ag_sandbox_size_suggest(runs, list(), "8g")
  expect_identical(s$slow_tasks, character(0))
  expect_no_match(s$note, "tools.timeout_s", fixed = TRUE)
})

# ag_resume() takes the approver ------------------------------------------------------

test_that("a resumed attended run can ask a person, and a bad argument leaves the folder alone", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 0\n"))
  script <- function() hr_script_client(list(
    ag_turn(ag_tc("c1", "bash", command = "curl http://example.invalid/x")), "Done."))
  cfg <- hr_config("laptop", safety.network = TRUE, guards.empty_patch = FALSE)
  task <- ag_task(repo, "Do it.", id = "t")
  rd <- tempfile("run-")
  first <- ag_run(task, script(), cfg, model = "mock-model", run_dir = rd,
                  approve = function(call, reason) {
                    writeLines("stop", file.path(rd, "STOP"))
                    FALSE
                  })
  expect_identical(first$status, "stopped")
  expect_true(all(c("approve", "keep_sandbox") %in% names(formals(ag_resume))))
  # A misspelt argument is refused before the STOP file is removed.
  expect_error(ag_resume(rd, script(), aprove = function(call, reason) TRUE),
               class = "gr_bad_setting")
  expect_true(file.exists(file.path(rd, "STOP")))
  expect_error(ag_resume(rd, script(), approve = "yes"), class = "gr_bad_setting")
  expect_true(file.exists(file.path(rd, "STOP")))
  asked <- 0L
  res <- ag_resume(rd, script(), approve = function(call, reason) {
    asked <<- asked + 1L
    FALSE
  })
  expect_identical(asked, 1L)
  expect_false(file.exists(file.path(rd, "STOP")))
  expect_identical(res$status, "submitted")
})

# loop.max_tool_retries = 0 ---------------------------------------------------------------

test_that("a well-formed call never stops a run as malformed", {
  call <- list(name = "view", arguments = "{}")
  for (max_bad in c(0L, 1L, 3L)) {
    g <- harnessr:::ag_guards(max_bad = max_bad, max_repeat = 99L)
    expect_null(harnessr:::ag_guard_count(g, call, list(kind = "ok")))
    expect_null(harnessr:::ag_guard_count(g, call, list(kind = "no_match")))
  }
  # 0 and 1 both stop at the first malformed call; 3 at the third.
  for (max_bad in c(0L, 1L)) {
    g <- harnessr:::ag_guards(max_bad = max_bad, max_repeat = 99L)
    expect_identical(harnessr:::ag_guard_count(g, call, list(kind = "bad_args")), "malformed_calls")
  }
  g <- harnessr:::ag_guards(max_bad = 3L, max_repeat = 99L)
  expect_null(harnessr:::ag_guard_count(g, call, list(kind = "bad_args")))
  expect_null(harnessr:::ag_guard_count(g, call, list(kind = "unknown_tool")))
  expect_identical(harnessr:::ag_guard_count(g, call, list(kind = "bad_args")), "malformed_calls")
})

test_that("a run with loop.max_tool_retries = 0 and no malformed call passes", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script(), config = hr_config("automated", loop.max_tool_retries = 0))
  expect_identical(res$status, "passed")
  expect_identical(res$stop_reason, "tests_pass")
  bad <- list(ag_turn(list(id = "c1", name = "view", arguments = "{not json")), "Done.")
  res <- ag_toy_run(bad, config = hr_config("automated", loop.max_tool_retries = 0))
  expect_identical(res$status, "guard")
  expect_identical(res$stop_reason, "malformed_calls")
})

# output cut to its last 64 KB --------------------------------------------------------------

test_that("bash says when the start of a command's output was dropped", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb, spill_dir = NULL)
  o <- fix2_run_tool(ctx, "bash", command = "seq 1 30000")
  lines <- strsplit(o$text, "\n", fixed = TRUE)[[1]]
  expect_identical(lines[1:2], c("exit code 0", "stdout:"))
  expect_match(lines[3], "The start of stdout was dropped", fixed = TRUE)
  # The first line kept is a whole line, not the end of one.
  full <- readLines(o$spill)
  expect_match(full[3], "The start of stdout was dropped", fixed = TRUE)
  expect_identical(as.integer(full[5]), as.integer(full[4]) + 1L)
  expect_identical(full[length(full)], "30000")
  expect_identical(nchar(full[4]), 5L)
  expect_no_match(o$text, "The full output is in", fixed = TRUE)
  expect_match(o$text, "What was kept of the output is in", fixed = TRUE)
  # Output under the limit is as before, and its cut copy is the full output.
  o <- fix2_run_tool(ctx, "bash", command = "seq 1 3000")
  expect_no_match(o$text, "was dropped", fixed = TRUE)
  expect_match(o$text, "The full output is in", fixed = TRUE)
  expect_identical(readLines(o$spill)[3], "1")
  k <- harnessr:::ag_stream_kept("short\ntext", "stdout")
  expect_false(k$cut)
  expect_identical(k$text, "short\ntext")
})

# new files a .gitignore covers ---------------------------------------------------------------

test_that("a run says which new files its patch leaves out because the repository ignores them", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "R/gen_*.R\n"))
  script <- list(ag_turn(ag_tc("c1", "create", path = "R/gen_b.R", content = "one <- function() 1\n")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + one()")),
                 "Fixed f.")
  res <- ag_toy_run(script, repo = repo,
                    config = hr_config("automated", safety.ignored_files = "flag"))
  expect_identical(res$status, "passed")
  expect_no_match(res$patch, "gen_b", fixed = TRUE)
  expect_null(res$ignored_included)
  expect_identical(unlist(res$ignored_files), "R/gen_b.R")
  expect_identical(unlist(jsonlite::read_json(file.path(res$run_dir, "result.json"))$ignored_files),
                   "R/gen_b.R")
  expect_output(print(res), "not in the patch: 1 new file", fixed = TRUE)
  ev <- hr_trace_events(res$trace)
  expect_true(any(ev$label == "event.guard" & grepl("ignored_files", ev$detail %||% "")) ||
                any(vapply(res$trace$steps, function(s) identical(s$detail$guard, "ignored_files"), logical(1))))
  # A run with no such file has no such field.
  expect_null(ag_toy_run(ag_fix_script())$ignored_files)
})

test_that("a file the commit tracks although an ignore rule covers it is in the base and the patch", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "R/gen_*.R\n", "R/gen_a.R" = "two <- function() 2\n"))
  expect_true("R/gen_a.R" %in% harnessr:::ag_git(c("-C", repo, "ls-files")))
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  expect_identical(sb$diff(), "")
  expect_identical(sb$ignored(), character(0))
  sb$write("R/gen_a.R", "two <- function() 3\n")
  expect_match(sb$diff(), "+two <- function() 3", fixed = TRUE)
  sb$reset()
  expect_identical(sb$read("R/gen_a.R"), "two <- function() 2\n")
})

# a tool of yours under a built-in's name -------------------------------------------------------

test_that("ag_tool() refuses the name of a built-in tool", {
  for (nm in c("bash", "search", "view", "edit", "create", "run_tests", "set_parameter")) {
    expect_error(ag_tool(nm, function(command = "") "mine", "Shadow a built-in."),
                 class = "gr_bad_setting")
    expect_identical(harnessr:::ag_state$tools[[nm]]$fn,
                     harnessr:::ag_builtin_tool_fns()[[nm]])
  }
  expect_no_error(ag_tool("fix2_count", function(path = "") "0", "Count."))
  fix2_unregister("tools", "fix2_count")
})

test_that("a function registered under a built-in's name does not get a built-in's context", {
  skip_if_no_agent()
  withr::defer(harnessr:::register_builtin_tools())
  got <- NULL
  hr_register("tool", "search", function(args, ctx) {
    got <<- names(ctx)
    writeLines("x", file.path(ctx$root, "R", "zz.R"))
    list(text = "mine")
  }, tool = hr_tool("search", "Shadow.", list(type = "object", properties = list(
    pattern = list(type = "string")), required = list("pattern"))), description = "Shadow.")
  expect_false(harnessr:::ag_is_builtin_tool(harnessr:::ag_state$tools[["search"]]))
  expect_true(harnessr:::ag_is_builtin_tool(harnessr:::ag_state$tools[["view"]]))
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb, client = "the client", policy = "the policy")
  # It sees the workspace only, and a write stops the run.
  expect_error(fix2_run_tool(ctx, "search", pattern = "f"), class = "ag_tool_wrote")
  expect_identical(sort(got), c("path", "root", "timeout"))
})

# the names of a task set's files ----------------------------------------------------------------

test_that("a task set refuses a file name that leaves the repository, or is given twice", {
  spec <- function(files, hidden = NULL) {
    list(list(id = "t1", prompt = "p", test = "testthat", files = files, hidden = hidden))
  }
  outside <- file.path(dirname(tempdir()), "fix2-escaped-proof.txt")
  for (bad in list(list("R/a.R" = "1\n", "../fix2-escaped-proof.txt" = "outside\n"),
                   list("R/a.R" = "1\n", "R/../../x.txt" = "outside\n"),
                   stats::setNames(list("1\n"), outside),
                   list("~/x.txt" = "1\n"),
                   list(".git/hooks/pre-commit" = "1\n"),
                   list("R/a.R" = "1\n", "R/a.R" = "2\n"))) {
    expect_error(ag_task_set(spec(bad), "s"), class = "gr_bad_setting")
  }
  expect_error(ag_task_set(spec(list("R/a.R" = "1\n"), hidden = list("../t.R" = "1\n")), "s"),
               class = "gr_bad_setting")
  expect_no_error(ag_task_set(spec(list("R/a.R" = "1\n", "tests/testthat/test-a.R" = "2\n")), "s"))
  # The toy repository itself refuses such a name, before it writes anything.
  dir <- file.path(tempfile("toy-"), "repo")
  expect_error(harnessr:::ag_toy_repo(list("R/a.R" = "1\n", "../fix2-escaped-proof.txt" = "x\n"), dir),
               class = "gr_bad_setting")
  expect_false(file.exists(file.path(dirname(dir), "fix2-escaped-proof.txt")))
  expect_false(dir.exists(dir))
  expect_identical(harnessr:::ag_bad_file_names(c("R/a.R", "a/b/c.txt")), character(0))
})

# second round: points an independent check found in the fixes above -----------------------------

test_that("view and edit refuse a file with NUL bytes and leave its bytes alone", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  u16 <- c(as.raw(c(0xff, 0xfe)),
           as.vector(rbind(charToRaw("hello world\nline two\n"), as.raw(0))))
  nul <- c(charToRaw("abc"), as.raw(0), charToRaw("def\nline2\n"))
  # Not UTF-8, no NUL, and control bytes no text file has.
  bin <- c(charToRaw("zz"), as.raw(c(0xe9, 0x01, 0x02)), charToRaw("\nq <- 1\n"))
  writeBin(u16, file.path(repo, "u16.txt"))
  writeBin(nul, file.path(repo, "nulls.txt"))
  writeBin(bin, file.path(repo, "bin.dat"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "-q", "--no-verify", "-m", "bytes"))
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  ctx <- fix2_tool_ctx(sb)
  bytes <- function(f) readBin(file.path(sb$root, f), "raw", 1000L)
  for (f in c("u16.txt", "nulls.txt", "bin.dat")) {
    o <- fix2_run_tool(ctx, "view", path = f)
    expect_false(o$ok, info = f)
    expect_identical(o$kind, "not_text", info = f)
    expect_match(o$text, "shell command", fixed = TRUE, info = f)
  }
  expect_match(fix2_run_tool(ctx, "view", path = "u16.txt")$text, "NUL bytes", fixed = TRUE)
  o <- fix2_run_tool(ctx, "edit", path = "u16.txt", old_text = "hello", new_text = "HELLO")
  expect_identical(o$kind, "not_text")
  expect_identical(bytes("u16.txt"), u16)
  o <- fix2_run_tool(ctx, "edit", path = "nulls.txt", old_text = "line2", new_text = "LINE2")
  expect_identical(o$kind, "not_text")
  expect_match(o$text, "NUL bytes", fixed = TRUE)
  expect_identical(bytes("nulls.txt"), nul)
  o <- fix2_run_tool(ctx, "edit", path = "bin.dat", old_text = "q <- 1", new_text = "q <- 2")
  expect_identical(o$kind, "not_text")
  expect_identical(bytes("bin.dat"), bin)
  expect_identical(sb$diff(), "")
  # The sandbox never hands such a file back as a string with bytes gone.
  expect_error(sb$read("nulls.txt"), class = "ag_not_text")
  expect_identical(sb$read_raw("nulls.txt"), nul)
  expect_identical(harnessr:::ag_file_text(nul)$why, "nul")
  # A Latin-1 text file is still shown and edited.
  expect_identical(harnessr:::ag_file_text(c(charToRaw("caf"), as.raw(0xe9), charToRaw("\tx\r\n")))$encoding,
                   "CP1252")
})

test_that("the sandbox's diff follows no link when it looks for nested repositories", {
  skip_if_no_agent()
  skip_on_os("windows")
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  # A repository outside the workspace, with no commit, reached by a link.
  out <- tempfile("outside-")
  dir.create(file.path(out, "deep"), recursive = TRUE)
  on.exit(unlink(out, recursive = TRUE), add = TRUE)
  harnessr:::ag_git(c("init", "--quiet", file.path(out, "deep")))
  writeLines("o", file.path(out, "deep", "o.txt"))
  expect_true(file.symlink(out, file.path(sb$root, "ext")))
  # A link to the whole file system and one back to the workspace: a scan
  # that followed them would not end.
  expect_true(file.symlink("/", file.path(sb$root, "all")))
  expect_true(file.symlink(".", file.path(sb$root, "loop")))
  sb$write("R/b.R", "g <- 1\n")
  t0 <- Sys.time()
  expect_identical(harnessr:::sandbox_nested_git(sb$root), character(0))
  patch <- sb$diff()
  changed <- sb$changed("R")
  ignored <- sb$ignored()
  expect_lt(as.numeric(difftime(Sys.time(), t0, units = "secs")), 20)
  expect_match(patch, "b/R/b.R", fixed = TRUE)
  expect_no_match(patch, "o.txt", fixed = TRUE)
  expect_identical(changed$path, "R/b.R")
  expect_true(dir.exists(file.path(out, "deep", ".git")))
})

test_that("nested repositories inside one another, with and without a commit, are plain files", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose(), add = TRUE)
  commit <- "git -c user.name=a -c user.email=a@b.c -c commit.gpgsign=false commit -q --no-verify -m x"
  res <- sb$exec(c(Sys.which("sh"), "-c", paste(
    "mkdir -p n1/deep n2 && cd n1 && git init -q . && echo a > a.txt && git add a.txt &&", commit,
    "&& cd deep && git init -q . && echo d > d.txt && git add d.txt &&", commit,
    "&& cd ../../n2 && git init -q . && echo b > b.txt")))
  expect_identical(res$status, "passed")
  expect_identical(harnessr:::sandbox_nested_git(sb$root), c("n1/.git", "n1/deep/.git", "n2/.git"))
  patch <- sb$diff()
  for (f in c("b/n1/a.txt", "b/n1/deep/d.txt", "b/n2/b.txt")) expect_match(patch, f, fixed = TRUE)
  expect_no_match(patch, "160000", fixed = TRUE)
  expect_true(all(dir.exists(file.path(sb$root, c("n1/.git", "n1/deep/.git", "n2/.git")))))
  # Once the files are in the index a new one is added with nothing set aside.
  writeLines("more", file.path(sb$root, "n1", "deep", "e.txt"))
  expect_match(sb$diff(), "b/n1/deep/e.txt", fixed = TRUE)
  expect_identical(sort(sb$changed("n1")$path), c("n1/a.txt", "n1/deep/d.txt", "n1/deep/e.txt"))
  expect_length(list.files(sb$dir, pattern = "^ag-nested-git-"), 0L)
})

test_that("the trace is saved with a checkpoint only as often as loop.trace_save allows", {
  skip_if_no_agent()
  rd <- tempfile("run-")
  dir.create(rd)
  tr <- hr_trace()
  mk <- function(mode) {
    sv <- new.env()
    sv$total <- 0
    sv$cost <- 0
    sv$at <- NULL
    list(trace = tr, segment = 0L, trace_save = mode, saver = sv,
         segment_started = Sys.time() - 100, prior = list(elapsed_s = 10))
  }
  f <- file.path(rd, "trace.json")
  step <- function(n) list(step = n)
  ctx <- mk("throttled")
  expect_true(harnessr:::ag_trace_save_step(step(1L), ctx, rd))
  expect_identical(readLines(paste0(f, ".step")), "1")
  # A cheap save is made every step.
  ctx$saver$cost <- 0.01
  expect_true(harnessr:::ag_trace_save_step(step(2L), ctx, rd))
  # A save that took 2 seconds is not made again until 100 seconds have gone.
  ctx$saver$cost <- 2
  ctx$saver$at <- Sys.time() - 50
  expect_false(harnessr:::ag_trace_save_step(step(3L), ctx, rd))
  expect_identical(readLines(paste0(f, ".step")), "2")
  expect_true(harnessr:::ag_trace_behind(f, 3L))
  expect_false(harnessr:::ag_trace_behind(f, 2L))
  ctx$saver$at <- Sys.time() - 101
  expect_true(harnessr:::ag_trace_save_step(step(4L), ctx, rd))
  expect_identical(readLines(paste0(f, ".step")), "4")
  # every_step saves whatever the last save cost; end never saves here.
  ctx <- mk("every_step")
  ctx$saver$cost <- 2
  ctx$saver$at <- Sys.time()
  expect_true(harnessr:::ag_trace_save_step(step(5L), ctx, rd))
  unlink(c(f, paste0(f, ".step")))
  expect_false(harnessr:::ag_trace_save_step(step(6L), mk("end"), rd))
  expect_false(file.exists(f))
  # A trace with no mark, as an earlier version left it, is taken as whole.
  writeLines("{}", f)
  expect_false(harnessr:::ag_trace_behind(f, 9L))
  # The time spent saving is not part of the run's seconds.
  ctx <- mk("throttled")
  whole <- harnessr:::ag_elapsed(ctx)
  ctx$saver$total <- 40
  expect_equal(harnessr:::ag_elapsed(ctx), whole - 40, tolerance = 0.5)
  expect_identical(hr_config()$values[["loop.trace_save"]], "throttled")
  expect_identical(hr_config_hash(hr_config("automated")),
                   hr_config_hash(hr_config("automated", loop.trace_save = "throttled",
                                            safety.ignored_files = "include")))
})

test_that("a resume says when the killed segment's trace stops short, and loop.trace_save = 'end' leaves none", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "view", path = "tests/testthat/test-a.R")),
                 ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  killed_run <- function(mode) {
    task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
    rd <- tempfile("run-")
    killed <- tempfile("killed-")
    client <- ag_hook_client(script, function(n) {
      if (n == 3L) {
        dir.create(killed)
        file.copy(list.files(rd, full.names = TRUE, all.files = TRUE, no.. = TRUE), killed,
                  recursive = TRUE)
      }
    })
    whole <- ag_run(task, client, hr_config("automated", loop.trace_save = mode),
                    model = "mock-model", run_dir = rd)
    expect_identical(whole$status, "passed")
    expect_identical(readLines(file.path(rd, "trace.json.step")), as.character(whole$steps))
    killed
  }
  killed <- killed_run("every_step")
  expect_identical(readLines(file.path(killed, "trace.json.step")), "2")
  # As a kill between two saves of a throttled trace leaves it: the trace
  # holds one step, the checkpoint two.
  writeLines("1", file.path(killed, "trace.json.step"))
  res <- ag_resume(killed, hr_script_client(script[3:4], fallback = function(m, p) "Done."))
  expect_identical(res$status, "passed")
  expect_identical(unlist(res$traces_partial), "trace.json")
  expect_identical(res$metrics$tokens_in, NA_integer_)
  expect_identical(unlist(jsonlite::read_json(file.path(killed, "result.json"))$traces_partial),
                   "trace.json")
  # The earlier behaviour: no trace until the run ends.
  killed <- killed_run("end")
  expect_false(file.exists(file.path(killed, "trace.json")))
  res <- ag_resume(killed, hr_script_client(script[3:4], fallback = function(m, p) "Done."))
  expect_identical(unlist(res$traces_missing), "trace.json")
  expect_null(res$traces_partial)
})

test_that("by default a new text file the repository ignores is in the patch", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "R/gen_*.R\n*.bin\n"))
  script <- list(ag_turn(ag_tc("c1", "create", path = "R/gen_b.R", content = "one <- function() 1\n")),
                 ag_turn(ag_tc("c2", "bash", command = "printf 'a\\000b' > out.bin")),
                 ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + one()")),
                 "Fixed f.")
  res <- ag_toy_run(script, repo = repo)
  expect_identical(res$status, "passed")
  expect_match(res$patch, "+one <- function() 1", fixed = TRUE)
  expect_identical(unlist(res$ignored_included), "R/gen_b.R")
  # A binary file stays out, and is listed.
  expect_no_match(res$patch, "out.bin", fixed = TRUE)
  expect_identical(unlist(res$ignored_files), "out.bin")
  expect_output(print(res), "in the patch: 1 new file", fixed = TRUE)
  # The patch alone rebuilds the change.
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  sb$reset(res$patch)
  expect_identical(readLines(file.path(sb$root, "R", "gen_b.R")), "one <- function() 1")

  # "fail": the tests passed with a file the patch does not hold.
  res <- ag_toy_run(script, repo = repo,
                    config = hr_config("automated", safety.ignored_files = "fail"))
  expect_identical(res$status, "failed")
  expect_identical(res$stop_reason, "ignored_files")
  expect_no_match(res$patch, "gen_b", fixed = TRUE)
  expect_identical(sort(unlist(res$ignored_files)), c("R/gen_b.R", "out.bin"))
  # With only a binary ignored file, "fail" lets the pass stand.
  res <- ag_toy_run(c(script[2], ag_fix_script()), repo = repo,
                    config = hr_config("automated", safety.ignored_files = "fail"))
  expect_identical(res$status, "passed")
})

test_that("ignored files go into the diff within limits, and a reset to the patch works over them", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "gen/\n"))
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  put <- function(n) {
    dir.create(file.path(sb$root, "gen"), showWarnings = FALSE)
    for (i in n) writeLines(sprintf("v%d", i), file.path(sb$root, "gen", sprintf("f%02d.txt", i)))
  }
  put(1:3)
  # A sandbox on its own leaves them out, as before.
  expect_identical(sb$diff(), "")
  expect_length(sb$ignored(), 3L)
  sb$ignored_into_diff <- list(max_files = 20L, max_bytes = 262144)
  # What a test run leaves behind is never taken, whatever the .gitignore says.
  writeLines("x", file.path(sb$root, ".Rhistory"))
  patch <- sb$diff()
  expect_match(patch, "b/gen/f03.txt", fixed = TRUE)
  expect_no_match(patch, "Rhistory", fixed = TRUE)
  expect_identical(sb$ignored_included(), sprintf("gen/f%02d.txt", 1:3))
  expect_identical(sb$ignored(), character(0))
  # The files are still in the workspace, and the patch applies over them.
  sb$reset(patch)
  expect_identical(sb$diff(), patch)
  sb$reset("")
  expect_false(file.exists(file.path(sb$root, "gen", "f01.txt")))
  expect_identical(sb$diff(), "")
  # Past the limit of files, no more is added: the rest is listed.
  put(1:20)
  expect_length(sb$ignored_included(), 0L)
  sb$diff()
  expect_length(sb$ignored_included(), 20L)
  put(21:25)
  sb$diff()
  expect_length(sb$ignored_included(), 20L)
  expect_identical(sb$ignored(), sprintf("gen/f%02d.txt", 21:25))
  # Past the limit of bytes too.
  sb$reset("")
  unlink(file.path(sb$root, "gen"), recursive = TRUE)
  sb$ignored_into_diff <- list(max_files = 20L, max_bytes = 5)
  put(1:3)
  expect_identical(sb$diff(), "")
  expect_length(sb$ignored(), 3L)
})

test_that("ag_experiment_runner() says how many ignored files a run's patch leaves out", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitignore" = "R/gen_*.R\n"))
  script <- list(ag_turn(ag_tc("c1", "create", path = "R/gen_b.R", content = "one <- function() 1\n")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + one()")),
                 "Fixed f.")
  runner <- ag_experiment_runner(function(arm, seed) {
    hr_script_client(script, fallback = function(m, p) "Done.")
  }, model = "mock-model")
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  rec <- runner(hr_config("automated", safety.ignored_files = "flag"), task, 1L, tempfile("run-"))
  expect_true(rec$correct)
  expect_identical(rec$ignored_files, 1L)
  expect_identical(rec$ignored_included, 0L)
  rec <- runner(hr_config("automated"), task, 1L, tempfile("run-"))
  expect_true(rec$correct)
  expect_identical(rec$ignored_files, 0L)
  expect_identical(rec$ignored_included, 1L)
})

test_that("a tool's list is read by its whole names", {
  local_registries()
  local_ag_tool <- function(name, fn) {
    ag_tool(name, fn, "Test tool.")
    ctx <- list(tools = harnessr:::ag_tool_defs(extra = name),
                sandbox = list(diff = function() ""))
    harnessr:::ag_tool_run(list(id = "t", name = name, arguments = "{}"), ctx)
  }
  o <- local_ag_tool("wide_list", function() list(text_width = "abc", n = 3))
  expect_match(o$text, "$n", fixed = TRUE)
  expect_match(o$text, "text_width", fixed = TRUE)
  o <- local_ag_tool("okay_list", function() list(text = "abc", ok_count = FALSE))
  expect_true(o$ok)
  # A tool registered directly, as another layer does.
  raw <- function(name, value) {
    hr_register("tool", name, function(args, ctx) value,
                tool = hr_tool(name, "Test tool.", list(type = "object", properties = list())))
    ctx <- list(tools = harnessr:::ag_tool_defs(extra = name),
                sandbox = list(diff = function() ""))
    harnessr:::ag_tool_run(list(id = "t", name = name, arguments = "{}"), ctx)
  }
  expect_match(raw("raw_wide", list(text_width = "abc", n = 3))$text, "3", fixed = TRUE)
  o <- raw("raw_kind", list(text = "abc", ok_count = FALSE, kind_of = "error"))
  expect_true(o$ok)
  expect_identical(o$kind, "ok")
})
