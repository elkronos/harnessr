# test-fix5-agent-runs.R: what the readers of a run say about it: its cost
# whatever the decimal mark, its calls when a provider uses a call id again,
# a change the verifier turned down, an edits arm that was stopped, and the
# patch as it is applied. Every run is offline.

fix5_result_dir <- function(usd, seconds = "1.5", env = parent.frame()) {
  d <- withr::local_tempdir(.local_envir = env)
  writeLines(sprintf('{"status": "passed", "spent_usd": %s, "metrics": {"seconds": %s}}',
                     usd, seconds), file.path(d, "result.json"))
  jsonlite::write_json(list(steps = list()), file.path(d, "trace.json"))
  d
}

test_that("ag_diagnose() reads cost and seconds whatever the decimal mark", {
  go <- function(...) suppressWarnings(ag_diagnose(fix5_result_dir(...)))$runs[c("usd", "seconds")]
  want <- data.frame(usd = 0.4721, seconds = 1.5)
  expect_equal(go("0.4721"), want, ignore_attr = TRUE)
  withr::with_options(list(OutDec = ","), expect_equal(go("0.4721"), want, ignore_attr = TRUE))
  # One number, as a number or as text, is read; anything else is not known.
  expect_identical(go("0")$usd, 0)
  expect_identical(go('"0.5"')$usd, 0.5)
  for (x in c("null", "{}", "[1, 2]", '"abc"', "true")) expect_identical(go(x)$usd, NA_real_, label = x)
})

# The same work with a new id for each call, one id for every call, or one id
# for each tool.
fix5_ids <- list(unique = function(i, name) paste0("u", i), zero = function(i, name) "0",
                 tool = function(i, name) paste0("functions.", name, ":0"))

# A run's trace as it would be had the provider given its calls other ids.
fix5_rename <- function(trace, id) {
  old <- character(0)
  new <- character(0)
  for (s in trace$steps) for (cl in s$tool_calls) {
    old <- c(old, cl$id)
    new <- c(new, id(length(old), cl$name))
  }
  to <- function(x) if (is.null(x)) x else new[match(x, old)]
  calls <- function(x) lapply(x, function(cl) utils::modifyList(cl, list(id = to(cl$id))))
  trace$steps <- lapply(trace$steps, function(s) {
    if (length(s$tool_calls)) s$tool_calls <- calls(s$tool_calls)
    if (!is.null(s$detail$call_id)) s$detail$call_id <- to(s$detail$call_id)
    s$prompt <- lapply(s$prompt, function(m) {
      if (length(m$tool_calls)) m$tool_calls <- calls(m$tool_calls)
      if (!is.null(m$tool_call_id)) m$tool_call_id <- to(m$tool_call_id)
      m
    })
    s
  })
  trace
}

test_that("a run's readers give the same with call ids a provider uses again", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("u1", "run_tests")), ag_turn(ag_tc("u2", "view", path = "R/a.R")),
                 ag_turn(ag_tc("u3", "view", path = "DESCRIPTION")),
                 ag_turn(ag_tc("u4", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 ag_turn(ag_tc("u5", "view", path = "tests/testthat/test-a.R")), "Done.")
  res <- ag_toy_run(script, sandbox = "copy")
  file <- file.path(res$run_dir, "trace.json")
  recorded <- withr::local_tempfile(fileext = ".json")
  file.copy(file, recorded)
  read <- lapply(fix5_ids, function(id) {
    # The evidence is read from the run's folder.
    trace <- fix5_rename(hr_trace_read(recorded), id)
    hr_trace_save(trace, file)
    used <- unlist(lapply(trace$steps, function(s) s$detail$call_id))
    mined <- ag_trace_mine(trace)
    list(ids = length(unique(used)), brief = unclass(ag_restart_brief_from_trace(trace)),
         repeats = mined$repeated_steps, surprises = mined$surprises,
         evidence = harnessr:::ag_edit_evidence(res))
  })
  expect_identical(vapply(read, function(x) x$ids, 1L), c(unique = 5L, zero = 1L, tool = 3L))
  u <- read$unique
  expect_match(u$brief, "## Files changed so far\n\n- R/a.R\n\n", fixed = TRUE)
  expect_match(u$brief, "## Last visible test result\n\nTests: failed. 1 failed, 0 passed.",
               fixed = TRUE)
  expect_identical(nrow(u$repeats), 0L)
  expect_match(u$evidence, '- edit {"path":"R/a.R","old_text":"x + 0","new_text":"x + 1"}\n- view ',
               fixed = TRUE)
  expect_identical(read$zero[-1], u[-1])
  expect_identical(read$tool[-1], u[-1])
})

fix5_step <- function(tr, label, calls, messages = list(list(role = "user", content = "Go."))) {
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, "", usage = list(input = 100L, output = 5L), tool_calls = calls)
  })
  invisible(hr_call(cl, messages, trace = tr, label = label))
}

test_that("calls of one reply that share an id are told apart by their order", {
  tr <- hr_trace()
  fix5_step(tr, "agent.step.1", list(ag_tc("0", "edit", path = "R/a.R"), ag_tc("0", "edit", path = "R/b.R")))
  for (i in 1:2) hr_trace_event(tr, "tool", name = "edit", call_id = "0", status = "ok", observation = "ok")
  fix5_step(tr, "agent.step.2", list(ag_tc("0", "view", path = "R/c.R")))
  hr_trace_event(tr, "tool", name = "view", call_id = "0", status = "ok", observation = "text")
  expect_identical(harnessr:::ag_brief_trace_files(tr$steps), c("R/a.R", "R/b.R"))
  expect_identical(nrow(ag_trace_mine(tr)$repeated_steps), 0L)
})

test_that("a denied test command does not count as run because its id was used again", {
  kind <- function(ids) {
    tr <- hr_trace()
    fix5_step(tr, "agent.step.1", list(ag_tc(ids[1], "bash", command = "Rscript -e 'testthat::test_local()'")))
    hr_trace_event(tr, "tool", name = "bash", call_id = ids[1], status = "denied", observation = "no")
    fix5_step(tr, "agent.step.2", list(ag_tc(ids[2], "bash", command = "ls")))
    hr_trace_event(tr, "tool", name = "bash", call_id = ids[2], status = "ok", observation = "R")
    harnessr:::ag_failure_kind(list(status = "failed", patch_lines = 3L), list(tr))
  }
  expect_identical(kind(c("a", "b")), "tests_failed:never_ran")
  expect_identical(kind(c("0", "0")), "tests_failed:never_ran")
  # One that ran still counts, when the call is in an earlier trace too.
  one <- hr_trace()
  fix5_step(one, "agent.step.1", list(ag_tc("a", "bash", command = "Rscript -e 'testthat::test_local()'")))
  two <- hr_trace()
  hr_trace_event(two, "tool", name = "bash", call_id = "a", status = "ok", observation = "ok")
  expect_identical(harnessr:::ag_failure_kind(list(status = "failed", patch_lines = 3L), list(one, two)),
                   "tests_failed:bash_only")
})

# Four views, two compactions (the second folds the first one's stubs into a
# summary), then a repeat of the first view.
fix5_cut_trace <- function(id) {
  tr <- hr_trace()
  long <- strrep("some output line of the tool\n", 120)
  msgs <- list(list(role = "system", content = "You fix bugs."), list(role = "user", content = "Fix it."))
  see <- function(msgs, i) {
    call <- list(ag_tc(id(i, "view"), "view", path = sprintf("R/file_%d.R", i)))
    fix5_step(tr, paste0("agent.step.", i), call, msgs)
    obs <- paste0("defines helper_fn_", i, "\n", long)
    hr_trace_event(tr, "tool", name = "view", call_id = id(i, "view"), status = "ok", observation = obs)
    c(msgs, list(list(role = "assistant", content = "", tool_calls = call),
                 list(role = "tool", tool_call_id = id(i, "view"), content = obs)))
  }
  for (i in 1:3) msgs <- see(msgs, i)
  fix5_step(tr, "agent.step.a", list(), msgs)
  msgs <- hr_context_apply("clear_tool_outputs", msgs, budget = 2500, trigger = 0.3, keep = 0.1,
                           recent = 1, trace = tr)$messages
  msgs <- see(msgs, 4)
  fix5_step(tr, "agent.step.b", list(), msgs)
  msgs <- hr_context_apply("clear_then_summary", msgs, budget = 60, trigger = 0.3, keep = 0.1,
                           recent = 1, trace = tr,
                           client = hr_mock_client(function(m, p) "Looked at files."))$messages
  fix5_step(tr, "agent.step.c", list(ag_tc(id(5, "view"), "view", path = "R/file_1.R"),
                                     ag_tc(id(6, "view"), "view", path = "R/helper_fn_2.R")), msgs)
  hr_trace_event(tr, "tool", name = "view", call_id = id(5, "view"), status = "ok", observation = "again")
  tr
}

test_that("results cut under one call id are counted each, and once", {
  got <- lapply(fix5_ids[c("unique", "zero")], function(id) {
    ag_trace_mine(fix5_cut_trace(id))[c("recall_need", "repeated_steps")]
  })
  expect_gte(got$unique$recall_need$cut, 3L)
  expect_identical(got$unique$recall_need$needed, 1L)
  expect_identical(got$unique$repeated_steps$visible, FALSE)
  expect_identical(got$zero, got$unique)
})

test_that("a result cut before any request showed it is the newest one of its id", {
  mined <- function(ids) {
    tr <- hr_trace()
    msgs <- list(list(role = "system", content = "You fix bugs."), list(role = "user", content = "Fix it."))
    long <- strrep("some output line of the tool\n", 120)
    see <- function(msgs, step, paths, id) {
      calls <- lapply(seq_along(paths), function(k) ag_tc(id[k], "view", path = paths[k]))
      fix5_step(tr, paste0("agent.step.", step), calls, msgs)
      msgs <- c(msgs, list(list(role = "assistant", content = "", tool_calls = calls)))
      for (k in seq_along(paths)) {
        obs <- paste(paths[k], if (paths[k] != "R/a.R") long)
        hr_trace_event(tr, "tool", name = "view", call_id = id[k], status = "ok", observation = obs)
        msgs <- c(msgs, list(list(role = "tool", tool_call_id = id[k], content = obs)))
      }
      msgs
    }
    msgs <- see(msgs, 1, "R/a.R", ids[1])
    # The result of R/b.R goes before a request held it; the short one stays.
    msgs <- see(msgs, 2, c("R/b.R", "R/c.R"), ids[2:3])
    msgs <- hr_context_apply("clear_tool_outputs", msgs, budget = 1500, trigger = 0.3, keep = 0.1,
                             recent = 1, trace = tr)$messages
    see(msgs, 3, c("R/a.R", "R/b.R"), ids[4:5])
    expect_identical(hr_context_removed(tr)$found, FALSE)
    ag_trace_mine(tr)$repeated_steps[c("name", "visible")]
  }
  want <- data.frame(name = "view", visible = c(TRUE, FALSE))
  expect_identical(mined(paste0("u", 1:5)), want)
  expect_identical(mined(rep("0", 5)), want)
})

fix5_fix <- function(to = "x + 1", id = "k", from = "x + 0") {
  ag_turn(ag_tc(id, "edit", path = "R/a.R", old_text = from, new_text = to))
}

fix5_judged <- function(status, script, hidden = NULL, ..., repair.rounds = 1) {
  hr_register("verifier", "fix5_judge", function(candidate, ctx) hr_verdict(status, "not minimal"))
  seen <- list()
  n <- 0L
  ask <- hr_mock_client(function(messages, params) {
    seen[[length(seen) + 1L]] <<- messages
    n <<- n + 1L
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop"))
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy", hidden = hidden)
  res <- ag_run(task, ask, hr_config("automated", verifier.kind = "fix5_judge",
                                     repair.rounds = repair.rounds, ...),
                model = "mock-model", run_dir = tempfile("run-"), sandbox = "copy")
  list(res = res, seen = seen, brief = unclass(ag_restart_brief_from_trace(res$trace)))
}

test_that("a change the verifier turned down is not reported as failing tests", {
  skip_if_no_agent()
  local_registries()
  line <- "- Round 1: failed (the tests passed, the verifier did not)."
  got <- fix5_judged("failed", list(fix5_fix(), "Done.", fix5_fix(id = "l"), "Done."),
                     repair.strategy = "fresh")
  expect_identical(got$res$status, "failed")
  expect_identical(got$res$failure_kind, "verifier")
  expect_match(got$brief, line, fixed = TRUE)
  expect_no_match(got$brief, "visible tests failed")
  # The new start tells the model the same.
  last <- got$seen[[length(got$seen)]]
  sent <- paste(vapply(last, function(m) as.character(m$content), ""), collapse = "\n")
  expect_match(sent, line, fixed = TRUE)
  # So does what an editor of the harness is told.
  expect_match(harnessr:::ag_edit_evidence(got$res),
               "- Round 1: the tests passed, the verifier did not.", fixed = TRUE)
  # A verifier that stops with an error has not passed the change either.
  expect_identical(fix5_judged("error", list(fix5_fix(), "Done."), repair.rounds = 0)$res$failure_kind,
                   "verifier")
})

test_that("with hidden tests, the hidden round decides the kind", {
  skip_if_no_agent()
  local_registries()
  hidden <- function(n) stats::setNames(list(sprintf("test_that('h', expect_equal(f(3), %d))\n", n)),
                                        "tests/testthat/test-h.R")
  got <- fix5_judged("failed", list(fix5_fix(), "Done."), hidden(4L), repair.rounds = 0)
  expect_identical(got$res$failure_kind, "verifier")
  expect_match(got$brief, "failed (hidden tests, not shown)", fixed = TRUE)
  got <- fix5_judged("failed", list(fix5_fix(), "Done."), hidden(9L), repair.rounds = 0)
  expect_identical(got$res$failure_kind, "tests_failed:hidden_only")
})

test_that("a run with no verifier of its own keeps its events, kinds and brief", {
  skip_if_no_agent()
  res <- ag_toy_run(list(fix5_fix("x + 2"), "Done."), sandbox = "copy",
                    config = hr_config("automated", repair.rounds = 0))
  expect_identical(res$failure_kind, "tests_failed:visible")
  ev <- Filter(function(s) identical(s$label, "event.repair"), res$trace$steps)
  expect_identical(names(ev[[1]]$detail), c("event", "round", "outcome", "outcome_code", "tests",
                                            "hidden", "tests_failed", "tests_passed"))
  expect_match(unclass(ag_restart_brief_from_trace(res$trace)),
               "- Round 1: failed (1 visible tests failed).", fixed = TRUE)
  expect_false(any(grepl("verifier", names(res$rounds[[1]]))))
})

test_that("the attempt put back decides the kind, and an earlier segment's round keeps its line", {
  tr <- hr_trace()
  log <- harnessr:::ag_log_repair
  log(tr, 1L, "failed", res = list(counts = c(pass = 1L, fail = 0L)), verifier = "judge")
  log(tr, 2L, "failed", res = list(counts = c(pass = 0L, fail = 1L)))
  kind <- function() harnessr:::ag_failure_kind(list(status = "failed", patch_lines = 3L), list(tr))
  expect_identical(kind(), "tests_failed:visible")
  log(tr, 1L, "kept_best")
  expect_identical(kind(), "verifier")
  tried <- harnessr:::ag_brief_tried_state
  expect_identical(tried(list(list(round = 1L, verdict = "error", detail = "x", fails = .Machine$integer.max,
                                   verifier = "judge"),
                              list(round = 2L, verdict = "failed", detail = "x", fails = 2L)), list()),
                   c("Round 1: failed (the tests passed, the verifier did not).",
                     "Round 2: failed (2 visible tests failed)."))
})

test_that("an edits arm stopped at the editor says it was stopped, not why its run failed", {
  record <- function(rec, note) {
    st <- list(runs = list(reference = list(rec = rec)), note = note, edits = list(),
               editor = list(calls = 1, tokens_in = 1, tokens_out = 1, usd = 0),
               used = list(usd = 0), started = Sys.time(), dir = withr::local_tempdir())
    harnessr:::ag_edits_record(st, "reference")[c("status", "stop_reason", "correct", "failure_kind",
                                                  "cap_hit")]
  }
  passed <- list(status = "passed", stop_reason = "tests_pass", correct = TRUE,
                 failure_kind = NA_character_, cap_hit = NA_character_, calls = 1, tokens_in = 1,
                 tokens_out = 1)
  capped <- utils::modifyList(passed, list(status = "budget", stop_reason = "cost", correct = FALSE,
                                           failure_kind = "cap:max_usd", cap_hit = "cost"))
  stopped <- list(status = "stopped", stop_reason = "stop_requested", correct = FALSE,
                  failure_kind = "stopped", cap_hit = NA_character_)
  expect_identical(record(passed, "asked to stop"), stopped)
  expect_identical(record(capped, "asked to stop"), stopped)
  # An arm nobody stopped keeps the record of its run.
  expect_identical(record(passed, NA_character_), passed[names(stopped)])
  expect_identical(record(capped, NA_character_), capped[names(stopped)])
})

test_that("a patch is applied as it was tested, whatever apply.whitespace says", {
  skip_if_no_agent()
  for (ws in list(NULL, "nowarn", "warn", "fix", "error", "error-all")) {
    repo <- ag_toy_fix_repo()
    if (!is.null(ws)) harnessr:::ag_git(c("-C", repo, "config", "apply.whitespace", ws))
    patch <- paste0("diff --git a/R/a.R b/R/a.R\n--- a/R/a.R\n+++ b/R/a.R\n@@ -1 +1,2 @@\n",
                    "-f <- function(x) x + 0\n+f <- function(x) x + 1  \n+# note   \n")
    expect_no_warning(ok <- harnessr:::ag_apply_patch(repo, patch))
    expect_true(ok, label = ws %||% "unset")
    expect_identical(readLines(file.path(repo, "R", "a.R")), c("f <- function(x) x + 1  ", "# note   "),
                     label = ws %||% "unset")
  }
  # One that does not fit is still refused, with a warning.
  expect_warning(ok <- harnessr:::ag_apply_patch(repo, patch), "not applied")
  expect_false(ok)
})

test_that("token totals above the largest integer are counted, not lost", {
  metrics <- function(total, complete = TRUE) {
    # The sums as hr_trace_cost() gives them; cache writes come from the steps.
    local_mocked_bindings(hr_trace_cost = function(...) {
      data.frame(paid_in = total, paid_out = total, paid_cached_in = total, paid_reasoning = total)
    })
    tr <- list(steps = rep(list(list(tokens = list(cache_write = total / 2))), 2))
    harnessr:::ag_run_metrics(tr, tempdir(), 0L, "2026-01-01T00:00:00+0000", elapsed = 1,
                              complete = complete)[paste0("tokens_", c("in", "out", "cached",
                                                                       "cache_write", "reasoning"))]
  }
  expect_no_warning(big <- metrics(3e9))
  expect_identical(unname(big), rep(list(3e9), 5))
  # A total that fits stays an integer, and an unknown one stays NA.
  expect_identical(unname(metrics(200)), rep(list(200L), 5))
  expect_identical(unname(metrics(.Machine$integer.max)), rep(list(.Machine$integer.max), 5))
  expect_identical(unname(metrics(200, complete = FALSE)), rep(list(NA_integer_), 5))
})

test_that("a patch is applied to a checkout whose line ends the user's own git settings made", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  at <- file.path(repo, "R", "a.R")
  lines <- function(x) charToRaw(paste0(x, "\r\n", collapse = ""))
  file_now <- function() readBin(at, "raw", 1000L)
  # Checked out as Git for Windows does it: stored with LF, CRLF on disk.
  settings <- withr::local_tempfile(lines = c("[core]", "\tautocrlf = true"))
  withr::local_envvar(GIT_CONFIG_GLOBAL = settings)
  writeBin(lines("f <- function(x) x + 0"), at)
  patch <- paste0("diff --git a/R/a.R b/R/a.R\n--- a/R/a.R\n+++ b/R/a.R\n@@ -1 +1,2 @@\n",
                  "-f <- function(x) x + 0\n+f <- function(x) x + 1\n+# note\n")
  expect_no_warning(ok <- harnessr:::ag_apply_patch(repo, patch))
  expect_true(ok)
  expect_identical(file_now(), lines(c("f <- function(x) x + 1", "# note")))
  expect_no_warning(there <- harnessr:::ag_patch_was_applied(repo, patch, "started"))
  expect_true(there)
  # Without the setting the carriage returns are part of the file, and nothing changes.
  writeBin(lines("f <- function(x) x + 0"), at)
  withr::local_envvar(GIT_CONFIG_GLOBAL = withr::local_tempfile(lines = "[core]"), GIT_CONFIG_NOSYSTEM = "1")
  expect_warning(ok <- harnessr:::ag_apply_patch(repo, patch), "not applied")
  expect_false(ok)
  expect_identical(file_now(), lines("f <- function(x) x + 0"))
})
