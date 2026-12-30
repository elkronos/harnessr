# test-agent-restart-brief.R: the brief a fresh start of a run could begin
# from. Every section is there, the task and constraints word for word, and
# hidden test output never goes in.

skip_if_no_git <- function() {
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
}

brief_task <- "Make f() return 1.\nKeep the signature."
brief_call <- function(id, name, args) list(id = id, name = name, arguments = args)

# A run's trace: a request that makes `calls`, then their tool events.
brief_run <- function(calls = list(), obs = list(), status = NULL, reply = "") {
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) {
    gr_result(TRUE, reply, usage = list(input = 50L, output = 5L), tool_calls = calls)
  })
  invisible(hr_call(cl, list(list(role = "system", content = "You fix bugs."),
                             list(role = "user", content = brief_task)),
                    trace = tr, label = "agent.step.1"))
  for (i in seq_along(calls)) {
    hr_trace_event(tr, "tool", name = calls[[i]]$name, call_id = calls[[i]]$id,
                   status = status[[i]] %||% "ok", observation = obs[[i]])
  }
  tr
}

section <- function(b, title) {
  parts <- strsplit(unclass(b), "\n\n## ", fixed = TRUE)[[1]]
  hit <- parts[startsWith(parts, title) | startsWith(parts, paste0("## ", title))]
  sub("^(## )?[^\n]*\n\n", "", hit)
}

test_that("every section is there, in order, with the task and constraints word for word", {
  tr <- brief_run()
  b <- ag_restart_brief_from_trace(tr, constraints = c(brief_task, "Change the code, never the tests."))
  expect_s3_class(b, "ag_brief")
  titles <- regmatches(unclass(b), gregexpr("(?m)^## [^\n]+", unclass(b), perl = TRUE))[[1]]
  expect_identical(titles, c("## Task", "## Constraints", "## Files changed so far",
                             "## Last visible test result", "## What was tried",
                             "## Open questions"))
  expect_identical(section(b, "Task"), brief_task)
  expect_true(grepl("- Change the code, never the tests.", unclass(b), fixed = TRUE))
  expect_true(grepl(paste0("- ", brief_task), unclass(b), fixed = TRUE))
  expect_identical(section(b, "Last visible test result"), "No test output is available.")
  expect_output(print(b), "## Task")
})

test_that("files come from edit, create and plain shell writes", {
  tr <- brief_run(list(brief_call("c1", "edit", '{"path":"R/a.R","old_text":"0","new_text":"1"}'),
                       brief_call("c2", "create", '{"path":"R/b.R","content":"x"}'),
                       brief_call("c3", "bash", '{"command":"echo 1 > out.txt 2>/dev/null | tee -a log.txt > /tmp/x.R"}'),
                       brief_call("c4", "edit", '{"path":"R/bad.R","old_text":"q","new_text":"r"}')),
                  obs = list("ok", "ok", "", "old_text not found"),
                  status = list("ok", "ok", "ok", "error"))
  files <- section(ag_restart_brief_from_trace(tr), "Files changed so far")
  expect_identical(strsplit(files, "\n")[[1]],
                   c("- R/a.R", "- R/b.R", "- out.txt", "- log.txt"))
})

test_that("a write inside ash, mksh or rbash is found as one inside sh is", {
  for (shell in c("sh", "ash", "mksh", "rbash")) {
    call <- sprintf("{\"command\":\"%s -c 'echo 1 > in.txt'\"}", shell)
    tr <- brief_run(list(brief_call("c1", "bash", call)), obs = list("ok"))
    expect_identical(section(ag_restart_brief_from_trace(tr), "Files changed so far"), "- in.txt",
                     label = shell)
  }
})

test_that("with a workspace, files come from its git status", {
  skip_if_no_git()
  ws <- withr::local_tempdir()
  git <- function(...) system2("git", c("-C", shQuote(ws), ...), stdout = FALSE, stderr = FALSE)
  git("init", "-q")
  git("config", "user.email", "t@example.com")
  git("config", "user.name", "t")
  writeLines("a", file.path(ws, "a.R"))
  git("add", ".")
  git("commit", "-q", "-m", "start")
  writeLines("b", file.path(ws, "a.R"))
  writeLines("new", file.path(ws, "new.R"))
  files <- section(ag_restart_brief_from_trace(brief_run(), workspace = ws), "Files changed so far")
  expect_setequal(strsplit(files, "\n")[[1]], c("- a.R", "- new.R"))
  expect_error(ag_restart_brief_from_trace(brief_run(), workspace = file.path(ws, "nope")),
               class = "gr_bad_setting")
})

test_that("the last visible test result is shown, cut to head and tail when long", {
  long <- paste(c("Tests: fail. 1 of 3 failed.", sprintf("line %04d of the output", 1:2000),
                  "LAST LINE"), collapse = "\n")
  tr <- brief_run(list(brief_call("c1", "run_tests", "{}")), obs = list(long))
  t <- section(ag_restart_brief_from_trace(tr), "Last visible test result")
  expect_true(startsWith(t, "Tests: fail."))
  expect_true(endsWith(t, "LAST LINE"))
  expect_true(grepl("lines left out", t, fixed = TRUE))
  expect_lte(sum(hr_count_tokens(t)), 1600)
  short <- brief_run(list(brief_call("c1", "run_tests", "{}")), obs = list("Tests: pass. 3 passed."))
  expect_identical(section(ag_restart_brief_from_trace(short), "Last visible test result"),
                   "Tests: pass. 3 passed.")
})

test_that("hidden test output never goes in", {
  secret <- "HIDDEN-OUTPUT-7f3a"
  tr <- brief_run()
  hr_trace_event(tr, "guard", guard = "test_gate", outcome = "failed", round = 1L,
                 detail = paste("hidden tests:", secret))
  hr_trace_event(tr, "repair", round = 1L, outcome = "failed", tests = "hidden", hidden = TRUE,
                 tests_failed = 2L, tests_passed = 1L, note = secret)
  b <- ag_restart_brief_from_trace(tr)
  expect_false(grepl(secret, unclass(b), fixed = TRUE))
  expect_identical(section(b, "Last visible test result"), "No test output is available.")
  expect_identical(section(b, "What was tried"), "- Round 1: failed (hidden tests, not shown).")
})

test_that("what was tried lists each round, and a restated constraint list is read back", {
  tr <- hr_trace()
  cl <- hr_mock_client("ok")
  msgs <- list(list(role = "system", content = "You fix bugs."),
               list(role = "user", content = brief_task))
  invisible(hr_call(cl, msgs, trace = tr, label = "agent.step.1"))
  hr_trace_event(tr, "repair", round = 1L, outcome = "start")
  hr_trace_event(tr, "repair", round = 1L, outcome = "failed", tests = "visible", hidden = FALSE,
                 tests_failed = 2L, tests_passed = 1L)
  gate <- "The tests do not pass yet (repair round 1 of 2). 2 failed.\n\nFix the code."
  later <- c(msgs, list(list(role = "user", content = gate),
                        list(role = "user", content = paste0(
                          "Constraints that still hold:\n- Keep the signature.\n",
                          "- Change the code, never the tests."))))
  invisible(hr_call(cl, later, trace = tr, label = "agent.step.2"))
  hr_trace_event(tr, "repair", round = 2L, outcome = "passed", tests = "visible", hidden = FALSE,
                 tests_failed = 0L, tests_passed = 3L)
  b <- ag_restart_brief_from_trace(tr)
  expect_identical(section(b, "What was tried"),
                   "- Round 1: failed (2 visible tests failed).\n- Round 2: passed (0 visible tests failed).")
  expect_identical(section(b, "Constraints"),
                   "- Keep the signature.\n- Change the code, never the tests.")
  expect_identical(section(b, "Last visible test result"), gate)
  expect_identical(section(b, "Open questions"), "None.")
})

test_that("the loop's own brief shares the builder", {
  tr <- brief_run(list(brief_call("c1", "edit", '{"path":"R/a.R","old_text":"0","new_text":"1"}')),
                  obs = list("ok"))
  state <- list(messages = list(
    list(role = "system", content = "You fix bugs.", source = "system"),
    list(role = "user", content = brief_task, source = "task"),
    list(role = "assistant", content = "", tool_calls = list(brief_call("c2", "run_tests", "{}"))),
    list(role = "tool", tool_call_id = "c2", content = "Tests: fail. 1 failed.")))
  ctx <- list(trace = tr, constraints = hr_constraints("Change the code, never the tests."))
  b <- harnessr:::ag_restart_brief(state, ctx)
  # With a sandbox, the files come from its diff, which sees every write.
  diff <- paste("diff --git a/R/a.R b/R/a.R", "--- a/R/a.R", "+++ b/R/a.R",
                "diff --git a/R/made_by_script.R b/R/made_by_script.R", sep = "\n")
  with_sb <- harnessr:::ag_restart_brief(state, c(ctx, list(sandbox = list(diff = function() diff))))
  expect_identical(section(with_sb, "Files changed so far"), "- R/a.R\n- R/made_by_script.R")
  expect_identical(section(b, "Task"), brief_task)
  expect_identical(section(b, "Constraints"), "- Change the code, never the tests.")
  expect_identical(section(b, "Files changed so far"), "- R/a.R")
  expect_identical(section(b, "Last visible test result"), "Tests: fail. 1 failed.")
})

test_that("bad arguments are refused", {
  expect_error(ag_restart_brief_from_trace(list()), class = "gr_bad_setting")
  expect_error(ag_restart_brief_from_trace(hr_trace(), constraints = 1), class = "gr_bad_setting")
})

test_that("the questions a run stopped with are its open questions", {
  skip_if_no_agent()
  q <- ag_toy_run(NULL, client = hr_mock_client("I need to know:\n\nQuestions:\n- which one?\n- why?"),
                  config = hr_config("automated", oversight.on_underspecified = "stop_with_questions"))
  expect_identical(q$stop_reason, "questions")
  asked <- "- which one?\n- why?"
  expect_identical(section(ag_restart_brief_from_trace(q$trace), "Open questions"), asked)
  saved <- hr_trace_read(file.path(q$run_dir, "trace.json"))
  expect_identical(section(ag_restart_brief_from_trace(saved), "Open questions"), asked)
  # A trace written before the event held the questions: they are in the reply.
  for (i in seq_along(saved$steps)) saved$steps[[i]]$detail$questions <- NULL
  expect_identical(section(ag_restart_brief_from_trace(saved), "Open questions"), asked)
})

test_that("a request the run made on the side is not taken for the agent's", {
  tr <- brief_run(list(brief_call("c1", "run_tests", "{}")), obs = list("Tests: failed. 1 failed, 0 passed."))
  cl <- hr_mock_client("ok")
  told <- list(list(role = "user", content = brief_task),
               list(role = "tool", tool_call_id = "c1", content = "Tests: failed. 1 failed, 0 passed."),
               list(role = "user", content = "Constraints that still hold:\n- Keep the signature."))
  invisible(hr_call(cl, told, trace = tr, label = "agent.step.2"))
  hr_trace_event(tr, "tool", name = "view", call_id = "c2", status = "ok", observation = "x")
  invisible(hr_call(cl, list(list(role = "user", content = "May it run?")), trace = tr, label = "approve.review"))
  b <- ag_restart_brief_from_trace(tr)
  expect_identical(section(b, "Last visible test result"), "Tests: failed. 1 failed, 0 passed.")
  expect_identical(section(b, "Constraints"), "- Keep the signature.")
  expect_identical(section(b, "Task"), brief_task)
  # What an editor of the harness is told of the run is read the same way.
  dir <- withr::local_tempdir()
  hr_trace_save(tr, file.path(dir, "trace.json"))
  res <- structure(list(run_id = "r", run_dir = dir, status = "failed", resumes = 0L, patch = "", final_text = ""),
                   class = "ag_result")
  expect_match(harnessr:::ag_edit_evidence(res), "Tests: failed. 1 failed, 0 passed.", fixed = TRUE)
  # A trace of another loop has labels of its own.
  other <- hr_trace()
  invisible(hr_call(cl, told, trace = other, label = "mine"))
  expect_identical(section(ag_restart_brief_from_trace(other), "Constraints"), "- Keep the signature.")
})

test_that("a long first or last line is cut, not dropped", {
  cut <- harnessr:::ag_brief_cap
  long <- function(from) paste(c(from, rep("word", 4000)), collapse = " ")
  count <- function(x) sum(hr_count_tokens(x))
  one <- cut(paste(long("START"), "END"))
  expect_match(one, "^START word")
  expect_match(one, "word END$")
  expect_match(one, "cut", fixed = TRUE)
  expect_lte(count(one), 1500)
  three <- cut(paste(c(long("START"), "FAIL here", paste(long("LAST"), "END")), collapse = "\n"))
  expect_match(three, "^START word")
  expect_match(three, "word END$")
  expect_match(three, "[... 1 lines left out ...]", fixed = TRUE)
  expect_lte(count(three), 1520)
  # Only the end that does not fit is cut.
  tail <- cut(paste(c(long("START"), "FAIL here", "END"), collapse = "\n"))
  expect_match(tail, "^START word")
  expect_match(tail, "\nFAIL here\nEND$")
  expect_no_match(tail, "left out", fixed = TRUE)
  wide <- cut(strrep("\u00e9\u4e2d", 20000))
  expect_true(validUTF8(wide))
  expect_lte(count(wide), 1500)
})

test_that("restated constraints of several lines are read back whole", {
  rules <- c("The task: Fix f.\nSecond line, do not touch g().\n- item in task", "Rule two")
  tr <- hr_trace()
  told <- hr_context_apply(
    list(list(role = "user", content = "Fix f."),
         list(role = "assistant", content = "", tool_calls = list(brief_call("c1", "view", "{}"))),
         list(role = "tool", tool_call_id = "c1", name = "view", content = strrep("long output ", 2000)),
         list(role = "assistant", content = "Seen.")),
    strategy = "clear_tool_outputs", budget = 1000, recent = 1L, constraints = do.call(hr_constraints, as.list(rules)))
  sent <- told$messages
  expect_match(sent[[length(sent)]]$content, "^Constraints that still hold:")
  invisible(hr_call(hr_mock_client("ok"), sent, trace = tr, label = "agent.step.1"))
  expect_identical(section(ag_restart_brief_from_trace(tr), "Constraints"), paste0("- ", rules, collapse = "\n"))
  # A person's own words that open the same way are no list.
  own <- hr_trace()
  invisible(hr_call(hr_mock_client("ok"), list(list(role = "user", content = "Constraints that still hold: none.")),
                    trace = own, label = "agent.step.1"))
  expect_identical(section(ag_restart_brief_from_trace(own), "Constraints"), "None stated.")
})
