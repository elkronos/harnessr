# test-agent-lifecycle.R: a run from task to terminal state. The preflight
# refuses an unsafe run before anything starts; every failure path ends in a
# terminal state with its folder written, never a throw; the checkpoint is
# one file, replaced each step.

fake_real_client <- function() structure(list(model = "real-model"), class = "gr_client")

test_that("a task checks what it is given", {
  repo <- tempdir()
  expect_s3_class(ag_task(repo, "Do it."), "ag_task")
  expect_error(ag_task(file.path(repo, "none"), "Do it."), class = "gr_bad_setting")
  expect_error(ag_task(repo, ""), class = "gr_bad_setting")
  expect_error(ag_task(repo, "Do it.", test = 1), class = "gr_bad_setting")
  expect_error(ag_task(repo, "Do it.", id = "a b"), class = "gr_bad_setting")
  expect_output(print(ag_task(repo, "Do it.", test = "testthat")), "test: testthat")
})

test_that("the preflight refuses a real model without an isolating sandbox or a dollar cap", {
  cfg <- hr_config("automated")
  expect_error(harnessr:::ag_preflight(fake_real_client(), cfg, "copy"), class = "ag_unsafe")
  expect_identical(harnessr:::ag_preflight(fake_real_client(), cfg)$sandbox, "container")
  expect_identical(harnessr:::ag_preflight(hr_mock_client(), cfg)$sandbox, "copy")
  expect_identical(harnessr:::ag_preflight(hr_script_client(list("a")), cfg)$sandbox, "copy")
  nocap <- hr_config("automated", budget.max_usd = Inf)
  expect_error(harnessr:::ag_preflight(fake_real_client(), nocap, "container"),
               "needs a dollar cap", class = "ag_unsafe")
  # An offline client needs no dollar cap.
  expect_identical(harnessr:::ag_preflight(hr_mock_client(), nocap)$sandbox, "copy")
})

test_that("an unsafe run is refused before its folder or sandbox is made", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.")
  rd <- tempfile("ag-run-")
  expect_error(ag_run(task, fake_real_client(), hr_config("automated"), run_dir = rd,
                      sandbox = "copy"), class = "ag_unsafe")
  expect_false(dir.exists(rd))
  d <- tempfile("ag-full-")
  dir.create(d)
  writeLines("x", file.path(d, "f"))
  expect_error(ag_run(task, hr_script_client(list("a")), run_dir = d), class = "gr_bad_setting")
})

test_that("a passing run writes its folder, and its repository is untouched", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  before <- tools::md5sum(file.path(repo, "R/a.R"))
  res <- ag_toy_run(ag_fix_script(), repo = repo)
  expect_s3_class(res, "ag_result")
  expect_identical(res$status, "passed")
  expect_identical(res$stop_reason, "tests_pass")
  expect_identical(res$calls, 3L)
  expect_false(res$applied)
  expect_true(all(file.exists(file.path(res$run_dir, c(
    "run.json", "config.rds", "checkpoint.rds", "trace.json", "patch.diff", "result.json",
    "report.html")))))
  expect_match(res$patch, "+f <- function(x) x + 1", fixed = TRUE)
  expect_identical(unname(tools::md5sum(file.path(repo, "R/a.R"))), unname(before))
  run <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_identical(run$sandbox, "copy")
  expect_identical(run$config_hash, hr_config_hash(hr_config("automated")))
  again <- ag_result(res$run_dir)
  expect_identical(again$status, "passed")
  expect_identical(again$patch, res$patch)
  expect_output(print(again), "<ag_result> passed: The tests pass.")
})

test_that("with apply_patch on, a passing patch is applied to the repository", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  res <- ag_toy_run(ag_fix_script(), repo = repo,
                    config = hr_config("laptop", safety.apply_patch = TRUE))
  expect_identical(res$status, "passed")
  expect_true(res$applied)
  expect_identical(readLines(file.path(repo, "R/a.R")), "f <- function(x) x + 1")
})

test_that("a model that fails ends the run as an error, with its folder written", {
  skip_if_no_agent()
  cl <- hr_mock_client(function(messages, params) gr_result(FALSE, "", error = "server down",
                                                             status = 400L))
  res <- ag_toy_run(NULL, client = cl)
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "server down")
  expect_true(file.exists(file.path(res$run_dir, "result.json")))
  expect_identical(jsonlite::fromJSON(file.path(res$run_dir, "result.json"))$status, "error")
  expect_identical(res$error_kind, "api")
})

test_that("a harness error inside the loop is a terminal state, not a throw", {
  skip_if_no_agent()
  cl <- hr_mock_client(function(messages, params) stop("the client broke"))
  res <- ag_toy_run(NULL, client = cl)
  expect_identical(res$status, "error")
  # The client failed, not the harness: hr_call() turns its error into a failed request.
  expect_identical(res$error_kind, "api")
})

test_that("a failure before the loop starts ends the run with a result, not a throw", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n",
                                      "AGENTS.md" = strrep("Always do this. ", 2000)))
  task <- ag_task(repo, "Make f add one.", id = "big-instructions")
  cl <- hr_script_client(list("Done."))
  rd <- tempfile("ag-run-")
  res <- ag_run(task, cl, hr_config("automated", instructions.max_tokens = 50L),
                model = "mock-model", run_dir = rd)
  expect_identical(res$status, "error")
  expect_identical(res$error_kind, "instructions")
  expect_match(res$stop_reason, "^instructions failed: ")
  on_disk <- jsonlite::fromJSON(file.path(rd, "result.json"))
  expect_identical(on_disk$error_kind, "instructions")
  expect_identical(on_disk$calls, 0L)
})

test_that("a resumed run gets only the caps left, wall clock included", {
  cfg <- hr_config("automated", budget.max_wall_clock_s = 100, budget.max_steps = 10)
  g <- harnessr:::ag_governor_left(cfg, list(step = 4, calls = 2, spent_usd = 0.5,
                                            elapsed_s = 60))
  expect_identical(attr(g, "exhausted"), character(0))
  expect_equal(g$max_wall_clock_s, 40)
  expect_equal(g$max_steps, 6)
  g2 <- harnessr:::ag_governor_left(cfg, list(step = 4, elapsed_s = 120))
  expect_identical(attr(g2, "exhausted"), "budget.max_wall_clock_s")
})

# A coding run asked to stop during its first request, by `how`.
stopped_agent <- function(how) {
  n <- 0L
  watch <- tempfile("watch-")
  run <- tempfile("run-")
  cl <- ag_hook_client(ag_fix_script(), function(i) {
    n <<- i
    if (i == 1L) hr_request_stop(if (identical(how, "watch")) watch else run)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "stop")
  ev <- list()
  res <- hr_watch(ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = run),
                  listener = function(e) ev[[length(ev) + 1L]] <<- e, dir = watch)
  # The script goes on where it was, as a model that was resumed would.
  list(res = res, n = n, events = ev, client = cl)
}

# A coding run stops with its checkpoint and spend, and resumes.
check_stop_requested <- function() {
  for (how in c("watch", "run")) {
    got <- stopped_agent(how)
    expect_identical(got$res$status, "stopped", info = how)
    expect_identical(got$n, 1L, info = how)
    expect_true(file.exists(file.path(got$res$run_dir, "result.json")), info = how)
    labels <- vapply(got$events, function(e) paste(e$event, e$label), "")
    # The tool is reported as it starts and once it has run.
    expect_true(all(c("start tool view", "end event.tool") %in% labels), info = how)
    again <- ag_resume(got$res$run_dir, got$client)
    expect_identical(again$status, "passed", info = how)
  }
}

test_that("a STOP file in the run folder stops the run before its next step", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  forever <- lapply(1:20, function(i) ag_turn(ag_tc(paste0("s", i), "search",
                                                     pattern = paste0("x", i))))
  cl <- ag_hook_client(forever, function(n) if (n == 3L) writeLines("stop", file.path(rd, "STOP")))
  res <- ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(res$status, "stopped")
  expect_identical(res$stop_reason, "stop_file")
  expect_identical(res$steps, 3L)
  check_stop_requested()
})

test_that("caps stop the run cleanly, as the configuration sets them", {
  skip_if_no_agent()
  forever <- lapply(1:20, function(i) ag_turn(ag_tc(paste0("s", i), "search",
                                                     pattern = paste0("x", i))))
  res <- ag_toy_run(forever, config = hr_config("automated", budget.max_steps = 4))
  expect_identical(res$status, "budget")
  expect_identical(res$stop_reason, "steps")
  expect_identical(res$steps, 4L)
  res <- ag_toy_run(forever, config = hr_config("automated", budget.max_calls = 2))
  expect_identical(res$status, "budget")
})

test_that("the checkpoint is one file, replaced each step, its size the state's", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  sizes <- numeric(0)
  forever <- lapply(1:12, function(i) ag_turn(ag_tc(paste0("s", i), "search",
                                                     pattern = paste0("x", i))))
  cl <- ag_hook_client(forever, function(n) {
    f <- file.path(rd, "checkpoint.rds")
    if (file.exists(f)) sizes <<- c(sizes, file.size(f))
  })
  res <- ag_run(task, cl, hr_config("automated", budget.max_steps = 12), model = "mock-model",
                run_dir = rd)
  expect_identical(res$status, "budget")
  expect_length(list.files(rd, pattern = "checkpoint"), 1L)
  # Each step adds one call and one observation: a few hundred bytes, never
  # a copy of the history.
  growth <- diff(sizes)
  expect_true(all(growth > 0))
  expect_lt(max(growth), 2000)
  expect_lt(max(sizes), 20000)
})

test_that("a run records its environment and hashes it with the served model", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  env <- meta$environment
  expect_match(env$tools_hash, "^[0-9a-f]+$")
  expect_true(all(c("image_id", "prices", "harnessr", "r") %in% names(env)))
  out <- jsonlite::fromJSON(file.path(res$run_dir, "result.json"), simplifyVector = FALSE)
  expect_match(out$environment_hash, "^[0-9a-f]+$")
  # Another tool catalogue is another environment.
  res2 <- ag_toy_run(ag_fix_script(), config = hr_config("automated", tools.catalog = "bash_only"))
  env2 <- jsonlite::fromJSON(file.path(res2$run_dir, "run.json"), simplifyVector = FALSE)$environment
  expect_false(identical(env$tools_hash, env2$tools_hash))
})

test_that("caps switched off are in run.json, the decision log and the report", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script(), config = hr_config("automated", caps = list(steps = "off")))
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_identical(meta$caps_off, "budget.max_steps")
  expect_identical(res$caps_off, "budget.max_steps")
  d <- hr_decisions(res$trace)
  row <- d[d$point == "cap off", ]
  expect_identical(row$config_key, "budget.max_steps")
  expect_identical(row$actor, "user")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "Caps switched off:</strong> budget.max_steps", fixed = TRUE)
})

test_that("the near-budget valve watches tokens and wall-clock time too", {
  tr <- hr_trace(governor = hr_governor(max_tokens_total = 1000, max_wall_clock_s = 100))
  expect_false(harnessr:::ag_loop_near_budget(tr, 0.9))
  tr$tokens_in <- 950
  expect_true(harnessr:::ag_loop_near_budget(tr, 0.9))
  tr2 <- hr_trace(governor = hr_governor(max_wall_clock_s = 100))
  tr2$started <- Sys.time() - 95
  expect_true(harnessr:::ag_loop_near_budget(tr2, 0.9))
})

test_that("only allow_uncapped = TRUE lets a real model run with no dollar cap", {
  nocap <- hr_config("automated", caps = "off")
  expect_error(harnessr:::ag_preflight(fake_real_client(), nocap, "container"),
               "allow_uncapped", class = "ag_unsafe")
  ok <- harnessr:::ag_preflight(fake_real_client(), nocap, "container", allow_uncapped = TRUE)
  expect_identical(ok$sandbox, "container")
  # The sandbox rule still holds: no isolation, no real model.
  expect_error(harnessr:::ag_preflight(fake_real_client(), nocap, "copy", allow_uncapped = TRUE),
               class = "ag_unsafe")
  # It is an argument, not a setting: no configuration carries it.
  expect_false("allow_uncapped" %in% names(hr_config()$values))
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.")
  expect_error(ag_run(task, hr_mock_client(), allow_uncapped = "yes"), class = "gr_bad_setting")
  rd <- tempfile("ag-run-")
  expect_error(ag_run(task, fake_real_client(), nocap, run_dir = rd, sandbox = "container"),
               class = "ag_unsafe")
  expect_false(dir.exists(rd))
})

test_that("assumptions and questions reach the result and the report", {
  skip_if_no_agent()
  sys <- NULL
  cl <- function(final) {
    n <- 0L
    hr_mock_client(function(messages, params) {
      n <<- n + 1L
      sys <<- messages[[1]]$content
      final
    })
  }
  # At the default nothing is added to the request.
  ag_toy_run(NULL, client = cl("Done."))
  expect_false(grepl("Assumptions:", sys, fixed = TRUE))
  res <- ag_toy_run(NULL, client = cl("Done.\n\nAssumptions:\n- f takes numbers\n- no NA"),
                    config = hr_config("automated",
                                       oversight.on_underspecified = "proceed_with_assumptions"))
  expect_match(sys, "Assumptions:", fixed = TRUE)
  expect_identical(res$assumptions, c("f takes numbers", "no NA"))
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "Assumptions the model made", fixed = TRUE)
  expect_match(html, "<li>f takes numbers</li>", fixed = TRUE)
  q <- ag_toy_run(NULL, client = cl("I need to know:\n\nQuestions:\n- add one or two?"),
                  config = hr_config("automated",
                                     oversight.on_underspecified = "stop_with_questions"))
  expect_identical(q$status, "submitted")
  expect_identical(q$stop_reason, "questions")
  expect_identical(q$questions, "add one or two?")
  expect_true("guard: questions" %in% hr_decisions(q$trace)$point)
})

test_that("stated confidence is asked for only when on, and is logged, never acted on", {
  skip_if_no_agent()
  sys <- NULL
  cl <- function(final) {
    hr_mock_client(function(messages, params) {
      sys <<- messages[[1]]$content
      final
    })
  }
  on <- hr_config("automated", oversight.self_confidence = TRUE)
  # Off, the default: no sentence, no field, no signal, the same config hash.
  res <- ag_toy_run(NULL, client = cl("Done.\n\nConfidence: 4/5"))
  expect_false(grepl("Confidence: N/5", sys, fixed = TRUE))
  expect_null(res$self_confidence)
  expect_identical(nrow(hr_signals(hr_trace_read(file.path(res$run_dir, "trace.json")))), 0L)
  expect_identical(hr_config_hash(hr_config("automated")),
                   hr_config_hash(hr_config("automated", oversight.self_confidence = FALSE)))
  # On: the sentence is in the system prompt, and the value reaches result.json
  # and the saved trace as a signal with the run's outcome.
  res <- ag_toy_run(NULL, client = cl("Done.\n\nConfidence: 4/5"), config = on)
  expect_match(sys, "Confidence: N/5", fixed = TRUE)
  expect_equal(res$self_confidence, 0.8)
  expect_equal(jsonlite::fromJSON(file.path(res$run_dir, "result.json"))$self_confidence, 0.8)
  sig <- hr_signals(hr_trace_read(file.path(res$run_dir, "trace.json")), "ag.self_confidence")
  expect_identical(nrow(sig), 1L)
  expect_equal(as.numeric(sig$value), 0.8)
  # The same outcome as with it off: nothing acts on it.
  off <- ag_toy_run(NULL, client = cl("Done.\n\nConfidence: 4/5"))
  expect_identical(res$status, off$status)
  # No line: NA, and a missing signal instead.
  res <- ag_toy_run(NULL, client = cl("Done."), config = on)
  expect_true(is.na(res$self_confidence))
  tr <- hr_trace_read(file.path(res$run_dir, "trace.json"))
  expect_identical(nrow(hr_signals(tr, "ag.self_confidence")), 0L)
  expect_identical(nrow(hr_signals(tr, "ag.self_confidence_missing")), 1L)
})

test_that("a stated confidence is parsed from its own line only", {
  f <- harnessr:::ag_parse_confidence
  expect_equal(f("Fixed it.\nConfidence: 4/5"), 0.8)
  expect_equal(f("**Confidence:** 2 / 5."), 0.4)
  expect_equal(f("Confidence: 1/5\nthen more work\nConfidence: 5/5"), 1)
  expect_true(is.na(f("Confidence: 7/5")))
  expect_true(is.na(f("My confidence: 3/5 overall")))
  expect_true(is.na(f("Done.")))
  expect_true(is.na(f(NULL)))
})

test_that("the run records each instruction file read, and states precedence only when asked", {
  skip_if_no_agent()
  sys <- NULL
  cl <- hr_mock_client(function(messages, params) {
    sys <<- messages[[1]]$content
    "Done."
  })
  repo <- ag_toy_fix_repo(list("AGENTS.md" = "# Notes\n\nKeep f small.\n"))
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, cl, hr_config("automated"), model = "mock-model",
                run_dir = tempfile("ag-run-"))
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_identical(meta$instructions$file, "AGENTS.md")
  expect_true(meta$instructions$tokens > 0)
  expect_false(grepl("disagree", sys, fixed = TRUE))
  ag_run(task, cl, hr_config("automated", instructions.precedence = "task_first"),
         model = "mock-model", run_dir = tempfile("ag-run-"))
  expect_match(sys, "follow the task, then the instruction files", fixed = TRUE)
})

test_that("every context segment carries its source, through compaction", {
  skip_if_no_agent()
  msgs <- list(list(role = "system", content = "s", source = "harness"),
               list(role = "user", content = "do it", source = "task"),
               list(role = "assistant", content = "",
                    tool_calls = list(list(id = "c1", name = "bash", arguments = "{}"))),
               list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 400)),
               list(role = "user", content = "again"))
  tagged <- harnessr:::ag_tag_sources(msgs)
  expect_identical(vapply(tagged, function(m) m$source, ""),
                   c("harness", "task", "model", "tool:bash", "harness"))
  tr <- hr_trace()
  out <- hr_context_apply("clear_tool_outputs", c(tagged, tagged[3:4]), budget = 2000,
                          recent = 1L, constraints = hr_constraints("Never edit tests."),
                          trace = tr)
  expect_true(out$changed)
  src <- vapply(out$messages, function(m) m$source %||% NA_character_, "")
  expect_false(anyNA(src))
  expect_identical(src[length(src)], "constraints")
  ev <- hr_trace_events(tr)
  expect_match(ev$detail[ev$label == "event.compaction"], "tool:bash 2", fixed = TRUE)
  # A source tag is never sent.
  sent <- NULL
  cl <- hr_mock_client(function(messages, params) { sent <<- messages; "ok" })
  hr_call(cl, out$messages[1:2])
  expect_false(any(vapply(sent, function(m) "source" %in% names(m), logical(1))))
})

test_that("a scratch file stays out of the patch and is kept with the run", {
  skip_if_no_agent()
  script <- list(list(tool_calls = list(ag_tc("n1", "create", path = ".harnessr/notes.md",
                                              content = "Tried the obvious fix.\n"))),
                 "Done.")
  cfg <- hr_config("automated", scratch.file = "notes.md")
  res <- ag_toy_run(script, config = cfg)
  sys <- harnessr:::ag_run_messages(res$task_obj %||% ag_task(ag_toy_fix_repo(), "x"),
                                    list(root = ag_toy_fix_repo()), cfg$values, NULL)[[1]]$content
  expect_match(sys, ".harnessr/notes.md", fixed = TRUE)
  expect_false(grepl("notes.md", res$patch, fixed = TRUE))
  expect_identical(readLines(file.path(res$run_dir, "scratch.md")), "Tried the obvious fix.")
  expect_error(ag_toy_run(list(), config = hr_config("automated", scratch.file = "../x.md")),
               class = "gr_bad_setting")
})

test_that("the report shows segments, changed settings, decisions, tokens and hashes", {
  skip_if_no_agent()
  res <- ag_toy_run(list(), config = hr_config("automated", repair.rounds = 1L,
                                             caps = list(usd = 0.5)))
  expect_true("repair.rounds" %in% res$settings_changed$setting)
  expect_true(all(c("index", "role", "source", "tokens") %in% names(res$segments)))
  expect_identical(res$segments$source[1:2], c("harness", "task"))
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  for (s in c("Settings that differ from the reference", "Context at the end", "Decisions",
              "Environment hash", "read from the cache", "repair.rounds")) {
    expect_match(html, s, fixed = TRUE, info = s)
  }
})

test_that("a run records its setup, one event per setting, before the first request", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script(),
                    config = hr_config("automated", repair.rounds = 2, budget.max_usd = 1))
  steps <- res$trace$steps
  labels <- vapply(steps, function(s) as.character(s$label), "")
  setup <- which(labels == "event.setup")
  keys <- harnessr:::.ag_setup_keys
  expect_length(setup, length(keys))
  first_request <- which(vapply(steps, function(s) !is.null(s$prompt), logical(1)))[1]
  expect_true(all(setup < first_request))
  d <- lapply(steps[setup], function(s) s$detail)
  expect_identical(vapply(d, function(x) x$key, ""), keys)
  expect_identical(d[[1]]$n_keys, length(keys))
  by_key <- stats::setNames(d, keys)
  expect_identical(by_key$model.actor$value, "mock-model")
  expect_identical(by_key$model.actor$source, "argument")
  expect_identical(by_key$repair.rounds$value, "2")
  expect_identical(by_key$repair.rounds$source, "config")
  expect_identical(by_key$loop.kind$source, "default")
  expect_identical(by_key$tools.extra$value, "none")
  # The resolved sandbox kind, not "auto".
  expect_false(identical(by_key$safety.sandbox$value, "auto"))

  dec <- hr_decisions(res$trace)
  s <- dec[dec$point == "setup", ]
  expect_identical(nrow(s), length(keys))
  expect_identical(s$actor[s$config_key == "repair.rounds"], "user")
  expect_identical(s$actor[s$config_key == "model.actor"], "user")
  expect_identical(s$actor[s$config_key == "loop.kind"], "harness")
  expect_identical(s$choice[s$config_key == "repair.rounds"], "repair.rounds = 2")

  html <- paste(readLines(hr_trace_html(res$trace, withr::local_tempfile(fileext = ".html")),
                          warn = FALSE), collapse = "\n")
  expect_match(html, "<h2>Run setup</h2>", fixed = TRUE)
})

test_that("a preset is the harness's choice, and a store with no text keeps the count", {
  skip_if_no_agent()
  tr <- hr_trace()
  cfg <- hr_config("scale")
  harnessr:::ag_log_setup(tr, cfg, cfg)
  d <- hr_decisions(tr)
  expect_identical(d$actor[d$config_key == "safety.sandbox"], "harness")
  expect_match(d$reason[d$config_key == "safety.sandbox"], "preset")
  dir <- withr::local_tempdir("setup-none")
  s <- hr_store(file.path(dir, "s"), content = "none")
  hr_store_put(s, tr)
  st <- hr_store_steps(s, kind = "all")
  expect_identical(nrow(st), length(harnessr:::.ag_setup_keys))
  files <- list.files(file.path(dir, "s"), recursive = TRUE, full.names = TRUE)
  bytes <- paste(vapply(files, function(f) rawToChar(readBin(f, "raw", file.size(f))), ""),
                 collapse = "")
  expect_match(bytes, "n_keys", fixed = TRUE)
  expect_false(grepl("safety.sandbox", bytes, fixed = TRUE))
})

test_that("a resumed run holds back no more than it has left", {
  withr::defer(hr_options(old))
  old <- hr_options(reserve_usd = 0.5, reserve_calls = 2)
  cfg <- hr_config("automated", budget.max_usd = 1, budget.max_calls = 5)
  g <- harnessr:::ag_governor_left(cfg, list(spent_usd = 0.7, calls = 4))
  expect_equal(c(g$max_cost_usd, g$reserve_usd, g$max_calls, g$reserve_calls), c(0.3, 0.3, 1, 1))
  g <- harnessr:::ag_governor_left(cfg, list(spent_usd = 0.2, calls = 1))
  expect_equal(c(g$max_cost_usd, g$reserve_usd, g$max_calls, g$reserve_calls), c(0.8, 0.5, 4, 2))
})

test_that("a hidden file's name may not leave the repository by backslashes", {
  for (nm in c("..\\..\\x.R", "tests\\..\\..\\x.R", "\\x.R", "\\\\server\\x.R", "a\\.git\\config")) {
    expect_error(ag_task(".", "p", hidden = stats::setNames(list("x"), nm)), "relative path",
                 class = "gr_bad_setting", info = nm)
  }
})

test_that("every model a run may ask needs a price for the dollar cap to act", {
  local_registries()
  hr_register_model("priced-model", context_window = 128000, max_output = 4096, input_usd = 1, output_usd = 2)
  real <- hr_client(base_url = "http://127.0.0.1:9", api_key = "none", model = "priced-model", api = "chat")
  check <- function(..., strategy = "clear_then_summary", summarizer = "no-such-model", rules = NULL) {
    cfg <- hr_config("automated", model.summarizer = summarizer, context.strategy = strategy)
    harnessr:::ag_preflight(real, cfg, model = "priced-model", approve_rules = rules, ...)
  }
  expect_error(check(), "no-such-model", class = "ag_unsafe")
  # Not refused where no summary is written, or the summarizer has a price.
  for (s in c("none", "clear_tool_outputs", "state_snapshot")) expect_false(check(strategy = s)$unpriced)
  expect_false(check(summarizer = "priced-model")$unpriced)
  expect_false(check(summarizer = NULL)$unpriced)
  # The reviewer of an approval list is asked by the run too, unless it is offline.
  rules <- function(client) ag_approve_rules("seq 1 3", reviewer = client, reviewer_model = "no-reviewer-price")
  expect_error(check(summarizer = NULL, rules = rules(real)), "no-reviewer-price", class = "ag_unsafe")
  expect_false(check(summarizer = NULL, rules = rules(hr_mock_client("x")))$unpriced)
  # A person may allow it, and the record names the model.
  pre <- check(allow_uncapped = TRUE)
  expect_true(pre$unpriced)
  tr <- hr_trace()
  harnessr:::ag_log_unpriced(tr, pre, "priced-model")
  expect_match(tr$steps[[1]]$detail$reason, "'no-such-model'", fixed = TRUE)
})

test_that("a run says when tracked files have changes the agent will not see", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  say <- function(ref = "HEAD") harnessr:::ag_say_uncommitted(repo, ref)
  expect_no_message(say())
  writeLines("a note", file.path(repo, "untracked.txt"))
  expect_no_message(say())
  writeLines("f <- function(x) x + 9", file.path(repo, "R", "a.R"))
  expect_message(ag_toy_run(list("Done."), repo = repo), "1 tracked file(s) have changes", fixed = TRUE)
  expect_message(say(), "R/a.R", fixed = TRUE)
  expect_no_message(say("main"))
  expect_no_message(harnessr:::ag_say_uncommitted(tempdir(), "HEAD"))
  # A filter the repository names is a program, and it is not run.
  ran <- withr::local_tempfile()
  git <- function(...) harnessr:::ag_git(c("-C", repo, ...))
  git("config", "filter.f.clean", paste("touch", shQuote(ran)))
  git("config", "filter.f.required", "true")
  git("config", "filter.x.required", "true")
  # git -c ends a name at the first equals sign.
  cat(sprintf("[filter \"a=b\"]\n\tclean = touch %s\n", ran), file = file.path(repo, ".git", "config"),
      append = TRUE)
  for (name in c("f", "a=b", "x")) {
    writeLines(paste0("*.R filter=", name), file.path(repo, ".git", "info", "attributes"))
    # What the filter would make of the file is not known, so nothing is said of it.
    expect_no_message(say())
  }
  expect_false(file.exists(ran))
  # A file that is gone has changed, whatever its filter.
  unlink(file.path(repo, "R", "a.R"))
  expect_message(say(), "R/a.R", fixed = TRUE)
  expect_false(file.exists(ran))
})

test_that("a checkout under the user's own git settings is not called changed", {
  skip_if_no_agent()
  skip_on_os("windows")
  home <- withr::local_tempdir()
  withr::local_envvar(HOME = home, XDG_CONFIG_HOME = file.path(home, "none"),
                      GIT_CONFIG_GLOBAL = file.path(home, ".gitconfig"), GIT_CONFIG_NOSYSTEM = "1")
  from <- ag_toy_fix_repo()
  writeLines(c("a.dat filter=up", "* text=auto"), file.path(from, ".gitattributes"))
  writeLines("some data", file.path(from, "a.dat"))
  harnessr:::ag_git(c("-C", from, "add", "-A"))
  harnessr:::ag_git(c("-C", from, "commit", "--quiet", "-m", "data"))
  writeLines(c("[core]", "autocrlf = true", "[filter \"up\"]", "clean = tr A-Z a-z", "smudge = tr a-z A-Z",
               "required = true"), file.path(home, ".gitconfig"))
  to <- file.path(home, "clone")
  # git itself, with these settings: ag_git() reads none of them.
  git <- function(...) system2("git", shQuote(c(...)), stdout = TRUE, stderr = FALSE)
  git("clone", "--quiet", from, to)
  expect_identical(readBin(file.path(to, "a.dat"), "raw", 4L), charToRaw("SOME"))
  expect_true(as.raw(13L) %in% readBin(file.path(to, "R", "a.R"), "raw", 1000L))
  say <- function() harnessr:::ag_say_uncommitted(to, "HEAD")
  expect_no_message(say())
  # Touched, with nothing in it changed.
  Sys.setFileTime(file.path(to, c("a.dat", "R/a.R")), Sys.time() - 1000)
  index <- tools::md5sum(file.path(to, ".git", "index"))
  expect_no_message(say())
  expect_identical(tools::md5sum(file.path(to, ".git", "index")), index)
  expect_length(git("-C", to, "status", "--porcelain"), 0L)
  # Changes there are still named, a staged one under a filter too.
  cat("g <- 1\r\n", file = file.path(to, "R", "a.R"), append = TRUE)
  expect_message(say(), "1 tracked file(s) have changes that are not committed (R/a.R)", fixed = TRUE)
  cat("MORE\n", file = file.path(to, "a.dat"), append = TRUE)
  git("-C", to, "add", "a.dat")
  expect_message(say(), "2 tracked file(s)", fixed = TRUE)
})

test_that("a changed file whose name is not valid UTF-8 is named, and hides no other", {
  skip_if_no_agent()
  # The file systems of macOS and Windows refuse such a name.
  skip_on_os(c("windows", "mac"))
  repo <- withr::local_tempdir()
  git <- function(...) harnessr:::ag_git(c("-C", repo, ...))
  marker <- file.path(repo, "ran")
  odd <- function(before, after) rawToChar(c(charToRaw(before), as.raw(0xe9), charToRaw(after)))
  withr::local_dir(repo)
  names <- c("keep", odd("l", ".txt"), odd("q", "'; touch ran; '.txt"))
  for (n in names) cat("a\n", file = n)
  git("init", "--quiet")
  git("add", "-A")
  git("commit", "--quiet", "-m", "start")
  for (n in names) cat("b\n", file = n, append = TRUE)
  bytes <- function(x) lapply(x, charToRaw)
  expect_setequal(bytes(harnessr:::ag_uncommitted(repo)), bytes(names))
  expect_message(harnessr:::ag_say_uncommitted(repo, "HEAD"),
                 "3 tracked file(s) have changes that are not committed (keep, l<e9>.txt, ", fixed = TRUE)
  expect_false(file.exists(marker))
  # The filter of such a file is seen too.
  writeLines("l* filter=x", file.path(repo, ".git", "info", "attributes"))
  expect_setequal(bytes(harnessr:::ag_uncommitted(repo)), bytes(names[-2]))
  git("add", names[2])
  expect_setequal(bytes(harnessr:::ag_uncommitted(repo)), bytes(names))
  # A restart brief lists the same files.
  files <- harnessr:::ag_brief_workspace_files(repo)
  expect_length(files, 3L)
  expect_true(all(validUTF8(files)))
  expect_true(all(c("keep", "l<e9>.txt") %in% files))
  expect_false(file.exists(marker))
})
