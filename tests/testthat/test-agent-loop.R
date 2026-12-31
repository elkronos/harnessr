# test-agent-loop.R: the "react_min" loop on a toy repository with scripted
# clients. Tool calls pass the policy and come back as observations; the
# guards stop repeats and bad calls; a reply cut off at the output limit is
# continued; every cap and the STOP file stop the run cleanly.

skip_if_no_git <- function() {
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
}

tc <- function(id, name, ...) {
  list(id = id, name = name,
       arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
}
turn <- function(...) list(reply = "", tool_calls = list(...))

loop_run <- function(script, governor = hr_governor(max_steps = 20), ..., client = NULL,
                     model = "mock-model",
                     files = list("R/a.R" = "f <- function(x) x + 1\n")) {
  sb <- ag_sandbox(harnessr:::ag_toy_repo(files))
  withr::defer(sb$dispose(), envir = parent.frame())
  cl <- client %||% hr_script_client(script, fallback = function(messages, params) "Done.")
  tr <- hr_trace(governor = governor)
  args <- utils::modifyList(list(context_tokens = 100000L), list(...))
  ctx <- do.call(harnessr:::ag_loop_ctx, c(list(cl, sb, tr, model = model), args))
  st <- harnessr:::ag_loop_state(list(list(role = "system", content = "You fix code."),
                                      list(role = "user", content = "Fix f.")))
  out <- harnessr:::ag_loop_react_min(st, ctx)
  ev <- hr_trace_events(tr)
  list(state = out, trace = tr, sandbox = sb, client = cl,
       labels = if (is.null(ev)) character(0) else ev$label, events = ev)
}
`%||%` <- function(x, y) if (is.null(x)) y else x

test_that("a tool call runs, its observation goes back, and a reply with no calls finishes", {
  skip_if_no_git()
  r <- loop_run(list(
    turn(tc("c1", "view", path = "R/a.R")),
    list(reply = "", tool_calls = list(tc("c2", "edit", path = "R/a.R", old_text = "x + 1",
                                          new_text = "x + 2")),
         expect = "f <- function(x) x + 1"),
    "I changed f."))
  expect_identical(r$state$status, "submitted")
  expect_identical(r$state$step, 3L)
  expect_identical(r$state$final_text, "I changed f.")
  expect_identical(r$sandbox$read("R/a.R"), "f <- function(x) x + 2\n")
  roles <- vapply(r$state$messages, `[[`, "", "role")
  expect_identical(roles, c("system", "user", "assistant", "tool", "assistant", "tool",
                            "assistant"))
  expect_identical(r$state$messages[[4]]$tool_call_id, "c1")
  expect_identical(sum(r$labels == "event.tool"), 2L)
  expect_identical(sum(r$labels == "event.policy"), 2L)
  expect_equal(r$trace$loop_steps, 3)
})

test_that("the same call three times is nudged once, then stops the run", {
  skip_if_no_git()
  same <- function(i) turn(tc(paste0("c", i), "view", path = "R/a.R"))
  r <- loop_run(lapply(1:8, same))
  expect_identical(r$state$status, "guard")
  expect_identical(r$state$stop_reason, "repeat")
  expect_identical(r$state$step, 6L)
  nudges <- grep("same call 3 times", vapply(r$state$messages, `[[`, "", "content"))
  expect_length(nudges, 1L)
  g <- r$events[r$events$label == "event.guard", "detail"]
  expect_identical(g, c("event=guard; guard=repeat; outcome=nudged",
                        "event=guard; guard=repeat; outcome=stopped"))
})

test_that("three malformed calls in a row stop the run", {
  skip_if_no_git()
  bad <- function(i) turn(list(id = paste0("b", i), name = "view", arguments = "{oops"))
  r <- loop_run(lapply(1:5, bad))
  expect_identical(r$state$status, "guard")
  expect_identical(r$state$stop_reason, "malformed_calls")
  expect_identical(r$state$step, 3L)
})

test_that("denied calls are not run, and too many denials stop the run", {
  skip_if_no_git()
  push <- function(i) turn(tc(paste0("p", i), "bash", command = sprintf("git push %d", i)))
  r <- loop_run(lapply(1:6, push), policy = ag_policy(max_denials = 2))
  expect_identical(r$state$status, "denied")
  expect_identical(r$state$denials, 2L)
  tool_msgs <- Filter(function(m) m$role == "tool", r$state$messages)
  expect_match(tool_msgs[[1]]$content, "Denied by the policy (rule irreversible)", fixed = TRUE)
  pol <- r$events[r$events$label == "event.policy", "detail"]
  expect_match(pol[1], "decision=deny; rule=irreversible", fixed = TRUE)
})

test_that("a reply cut off at the output limit is continued, at most twice in a row", {
  skip_if_no_git()
  n <- 0
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1
    gr_result(TRUE, sprintf("part %d", n), finish_reason = "length",
              usage = list(input = 10L, output = 10L))
  })
  r <- loop_run(NULL, client = cl, nudge_empty = FALSE)
  expect_identical(r$state$status, "submitted")
  expect_identical(r$state$continuations, 0L)
  expect_identical(r$state$step, 3L)
  contents <- vapply(r$state$messages, `[[`, "", "content")
  expect_identical(sum(grepl("cut off at the output limit", contents)), 2L)
  expect_identical(r$state$final_text, "part 1part 2part 3")
})

test_that("finishing with no change is nudged once", {
  skip_if_no_git()
  r <- loop_run(list("Nothing to do.", "Really nothing."))
  expect_identical(r$state$status, "submitted")
  expect_identical(r$state$step, 2L)
  expect_true(r$state$nudged_empty)
  contents <- vapply(r$state$messages, `[[`, "", "content")
  expect_identical(sum(grepl("You have not changed any file", contents)), 1L)
  expect_identical(r$state$final_text, "Really nothing.")
})

test_that("near the budget the model is told once to finish, on a closing request", {
  skip_if_no_git()
  forever <- lapply(1:30, function(i) turn(tc(paste0("s", i), "search", pattern = paste0("x", i))))
  r <- loop_run(forever, governor = hr_governor(max_steps = 10), near_budget = 0.5)
  expect_identical(r$state$status, "budget")
  expect_true(r$state$warned_budget)
  contents <- vapply(r$state$messages, `[[`, "", "content")
  expect_identical(sum(grepl("close to its budget", contents)), 1L)
  # The warning opens step 5, once the governor has counted five of ten
  # steps, so four replies come before it.
  at <- which(grepl("close to its budget", contents))
  assistants_before <- sum(vapply(r$state$messages[seq_len(at)], `[[`, "", "role") == "assistant")
  expect_identical(assistants_before, 4L)
  expect_match(r$events$detail, "guard=near_budget; outcome=warned", fixed = TRUE, all = FALSE)
})

test_that("the step, call and dollar caps stop the run cleanly", {
  skip_if_no_git()
  forever <- lapply(1:30, function(i) turn(tc(paste0("s", i), "search", pattern = paste0("x", i))))
  r <- loop_run(forever, governor = hr_governor(max_steps = 4))
  expect_identical(r$state$status, "budget")
  expect_identical(r$state$stop_reason, "steps")
  expect_identical(r$state$step, 4L)
  expect_true("event.cap" %in% r$labels)
  r <- loop_run(forever, governor = hr_governor(max_calls = 2))
  expect_identical(r$state$status, "budget")
  expect_identical(r$state$step, 3L)
  expect_true(isTRUE(r$trace$budget_stop))
  # The sandbox is left as the last step made it, ready for a report.
  expect_identical(r$sandbox$diff(), "")
})

test_that("a STOP file stops the run before its next step", {
  skip_if_no_git()
  stop_file <- tempfile("STOP")
  forever <- lapply(1:10, function(i) turn(tc(paste0("s", i), "search", pattern = paste0("x", i))))
  n <- 0
  cp <- function(state) {
    n <<- n + 1
    if (state$step == 2L) writeLines("stop", stop_file)
    sprintf("step-%03d", state$step)
  }
  r <- loop_run(forever, stop_file = stop_file, checkpoint = cp)
  expect_identical(r$state$status, "stopped")
  expect_identical(r$state$step, 2L)
  expect_identical(n, 2)
  cps <- r$events[r$events$label == "event.checkpoint", "detail"]
  expect_identical(cps, c("event=checkpoint; ref=step-001", "event=checkpoint; ref=step-002"))
})

test_that("old tool output is cleared when the conversation passes the trigger", {
  skip_if_no_git()
  big <- paste(rep("some words to fill the file up", 400), collapse = "\n")
  views <- lapply(1:6, function(i) turn(tc(paste0("v", i), "view", path = paste0("R/f", i, ".R"))))
  files <- stats::setNames(as.list(rep(big, 6)), paste0("R/f", 1:6, ".R"))
  r <- loop_run(c(views, list("Done.")), files = files, observation_cap = 100000L,
                context_tokens = 20000L)
  expect_identical(r$state$status, "submitted")
  expect_true("event.compaction" %in% r$labels)
})

test_that("clear_then_summary writes a summary in an agent run, with the summarizer model", {
  skip_if_no_git()
  big <- paste(rep("some words to fill the file up", 400), collapse = "\n")
  files <- stats::setNames(as.list(rep(big, 8)), paste0("R/f", 1:8, ".R"))
  i <- 0L
  seen <- list()
  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("^Summarise this part", sys)) {
      seen[[length(seen) + 1L]] <<- params$model
      return("SUMMARY: viewed the files; nothing changed yet.")
    }
    i <<- i + 1L
    if (i > 8L) return("Done.")
    # Long notes from the model itself: clearing tool output alone cannot get
    # under the trigger, so the strategy has to fold old turns into a summary.
    note <- paste(rep(sprintf("Note %d: thinking about the next file to read.", i), 250),
                  collapse = " ")
    harnessr:::gr_result(TRUE, text = note, usage = list(input = 0L, output = 0L),
                         finish_reason = "tool_calls",
                         tool_calls = list(tc(paste0("v", i), "view", path = paste0("R/f", i, ".R"))))
  })
  r <- loop_run(NULL, client = cl, files = files, observation_cap = 100000L,
                context_tokens = 20000L, strategy = "clear_then_summary",
                summary_model = "mock-model")
  expect_identical(r$state$status, "submitted")
  expect_true(length(seen) >= 1L)
  expect_identical(seen[[1]], "mock-model")
  expect_true(any(vapply(r$state$messages, function(m) {
    is.character(m$content) && grepl("SUMMARY: viewed the files", m$content, fixed = TRUE)
  }, logical(1))))
  expect_true("context.summary" %in% as.data.frame(r$trace)$stage)
})

test_that("a bug in the harness ends the run as an error of kind harness", {
  skip_if_no_git()
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n")))
  withr::defer(sb$dispose())
  cl <- hr_script_client(list(turn(tc("c1", "view", path = "R/a.R"))))
  tr <- hr_trace(governor = hr_governor(max_steps = 5))
  ctx <- harnessr:::ag_loop_ctx(cl, sb, tr, model = "mock-model", context_tokens = 100000L,
                                tool_runner = function(call, ctx) stop("a bug in a tool runner"))
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f.")))
  out <- harnessr:::ag_run_loop(st, ctx, list())
  expect_identical(out$status, "error")
  expect_identical(out$error_kind, "harness")
  expect_match(out$stop_reason, "a bug in a tool runner")
})

test_that("a failed model call ends the run with an error, not a throw", {
  skip_if_no_git()
  cl <- hr_mock_client(function(messages, params) gr_result(FALSE, "", error = "boom", status = 400L))
  r <- loop_run(NULL, client = cl)
  expect_identical(r$state$status, "error")
  expect_match(r$state$stop_reason, "boom")
})

test_that("the react_min loop passes the loop kind's rules", {
  skip_if_no_git()
  res <- harnessr:::check_kind("loop", "react_min")
  expect_identical(res$rule[!res$ok %in% TRUE], character(0))
})

test_that("a write to a protected path the policy cannot see is put back and counted", {
  skip_if_no_git()
  files <- list("R/a.R" = "f <- function(x) x + 1\n",
                "tests/testthat/test-a.R" = "test_that('a', expect_true(TRUE))\n")
  # R code writes the test file, adds a new one and removes nothing else.
  code <- paste0("Rscript -e 'writeLines(\"bad\", \"tests/testthat/test-a.R\"); ",
                 "writeLines(\"x\", \"tests/testthat/test-new.R\"); writeLines(\"ok\", \"R/b.R\")'")
  r <- loop_run(list(turn(tc("c1", "bash", command = code))), files = files)
  sb <- r$sandbox
  expect_identical(sb$read("tests/testthat/test-a.R"), files[["tests/testthat/test-a.R"]])
  expect_false(sb$exists("tests/testthat/test-new.R"))
  expect_true(sb$exists("R/b.R"))
  expect_false(grepl("tests/", sb$diff(), fixed = TRUE))
  expect_identical(r$state$denials, 1L)
  tool_msgs <- Filter(function(m) m$role == "tool", r$state$messages)
  expect_match(tool_msgs[[1]]$content, "changed protected paths, which were put back", fixed = TRUE)
  expect_match(tool_msgs[[1]]$content, "tests/testthat/test-new.R", fixed = TRUE)
  g <- r$events[r$events$label == "event.guard", "detail"]
  expect_true(any(grepl("guard=protected_diff; outcome=reverted", g, fixed = TRUE)))
})

test_that("a deleted protected file is restored, and the policy's own paths are used", {
  skip_if_no_git()
  files <- list("R/a.R" = "f <- function(x) x + 1\n", "NOTES.md" = "keep\n")
  code <- "Rscript -e 'file.remove(\"NOTES.md\")'"
  r <- loop_run(list(turn(tc("c1", "bash", command = code))), files = files,
                policy = ag_policy(protected = c(ag_protected_default(), "NOTES.md")))
  expect_identical(r$sandbox$read("NOTES.md"), "keep\n")
  expect_identical(r$state$denials, 1L)
})

test_that("files a test run leaves under a protected path are put back without a denial", {
  skip_if_no_git()
  cl <- ag_hook_client(list(turn(tc("c1", "run_tests")), "Done."))
  files <- list("R/a.R" = "f <- function(x) x + 1\n",
                "tests/testthat/test-a.R" = "test_that('a', expect_true(TRUE))\n")
  r <- loop_run(NULL, client = cl, files = files, nudge_empty = FALSE)
  # Simulate a snapshot the run wrote, then check it the way the loop does.
  r$sandbox$write("tests/testthat/_snaps/a.md", "# a\n")
  undone <- harnessr:::ag_loop_protect(list(sandbox = r$sandbox, policy = ag_policy(),
                                            trace = r$trace),
                                       list(id = "c9", name = "run_tests"))
  expect_identical(undone$path, "tests/testthat/_snaps/a.md")
  expect_false(r$sandbox$exists("tests/testthat/_snaps/a.md"))
  expect_identical(r$state$denials, 0L)
})

test_that("what a shell test run leaves behind is put back without a denial", {
  skip_if_no_git()
  files <- list("R/a.R" = "f <- function(x) x + 1\n",
                "tests/testthat/test-a.R" = "test_that('a', expect_true(TRUE))\n")
  # A bash command that runs the tests and, as test runs do, writes a
  # snapshot, a plot file and an output file under tests/.
  runs <- paste0("Rscript -e 'dir.create(\"tests/testthat/_snaps\"); ",
                 "writeLines(\"s\", \"tests/testthat/_snaps/a.md\"); ",
                 "writeLines(\"p\", \"tests/testthat/Rplots.pdf\"); ",
                 "writeLines(\"o\", \"tests/testthat/out.txt\"); ",
                 "invisible(\"testthat::test_dir\")'")
  r <- loop_run(list(turn(tc("c1", "bash", command = runs))), files = files)
  expect_identical(r$state$denials, 0L)
  expect_false(r$sandbox$exists("tests/testthat/_snaps/a.md"))
  expect_false(r$sandbox$exists("tests/testthat/out.txt"))
  tool_msgs <- Filter(function(m) m$role == "tool", r$state$messages)
  expect_match(tool_msgs[[1]]$content, "Files the test run wrote", fixed = TRUE)
  g <- r$events[r$events$label == "event.guard", "detail"]
  expect_true(any(grepl("counted=FALSE", g, fixed = TRUE)))
  # A snapshot alone is a byproduct whatever wrote it; a new file elsewhere
  # under tests/ is one only when the command runs tests; a changed test
  # file never is.
  bp <- harnessr:::ag_test_byproducts
  plain <- list(name = "bash", arguments = '{"command": "Rscript -e 1"}')
  tests <- list(name = "bash", arguments = '{"command": "Rscript -e \'devtools::test()\'"}')
  snap <- data.frame(status = "A", path = "tests/testthat/_snaps/x.md")
  new <- data.frame(status = "A", path = "tests/testthat/out.txt")
  edit <- data.frame(status = "M", path = "tests/testthat/test-a.R")
  expect_true(bp(snap, plain))
  expect_false(bp(new, plain))
  expect_true(bp(new, tests))
  expect_false(bp(edit, tests))
  expect_false(bp(rbind(snap, edit), tests))
})

test_that("a reply cut off with nothing kept is asked again with a larger cap, then split", {
  skip_if_no_git()
  hr_register_model("mock-cut", context_window = 100000L, max_output = 4000L)
  caps <- integer(0)
  cl <- hr_mock_client(function(messages, params) {
    caps <<- c(caps, as.integer(params$max_output %||% NA))
    if (length(caps) <= 3L) {
      return(gr_result(FALSE, "", error = "Model returned no text content (finish reason: max_tokens).",
                       finish_reason = "max_tokens", usage = list(input = 10L, output = 1000L)))
    }
    gr_result(TRUE, "Done.", finish_reason = "stop", usage = list(input = 10L, output = 5L))
  })
  r <- loop_run(NULL, client = cl, nudge_empty = FALSE, max_output = 1000L,
                max_continuations = 3L, model = "mock-cut")
  expect_identical(r$state$status, "submitted")
  expect_identical(caps[1:3], c(1000L, 2000L, 4000L))
  g <- r$events[r$events$label == "event.guard", "detail"]
  expect_identical(sum(grepl("outcome=retried_larger", g, fixed = TRUE)), 2L)
  expect_identical(sum(grepl("outcome=split", g, fixed = TRUE)), 1L)
  contents <- vapply(r$state$messages, `[[`, "", "content")
  expect_identical(sum(grepl("nothing in it was kept", contents, fixed = TRUE)), 1L)
})

test_that("a cut-off failure past the continuation limit still ends the run with an error", {
  skip_if_no_git()
  cl <- hr_mock_client(function(messages, params) {
    gr_result(FALSE, "", error = "Model returned no text content (finish reason: length).",
              finish_reason = "length", usage = list(input = 10L, output = 10L))
  })
  r <- loop_run(NULL, client = cl)
  expect_identical(r$state$status, "error")
  expect_match(r$state$stop_reason, "no text content")
})

test_that("model.effort and model.thinking reach the request, and nothing moves at the defaults", {
  skip_if_no_agent()
  hr_register_model("mock-reasoner-r2", context_window = 200000L, max_output = 8000L,
                    reasoning = TRUE)
  seen <- list()
  cl <- hr_mock_client(function(messages, params) {
    seen[[length(seen) + 1L]] <<- params
    "Done."
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  plan <- ag_run_preview(task, hr_config("automated"), model = "mock-reasoner-r2")
  expect_length(seen, 0L)
  ag_run(task, cl, hr_config("automated"), model = "mock-reasoner-r2",
         run_dir = tempfile("ag-run-"))
  expect_identical(seen[[1L]]$model, plan$model)
  expect_identical(seen[[1L]]$effort, plan$effort)
  expect_identical(seen[[1L]]$max_output, plan$initial_output)
  expect_identical(vapply(seen[[1L]]$tools, "[[", "", "name"), plan$tools)
  expect_false(plan$apply_after_pass)
  expect_null(seen[[1]]$effort)
  ag_run(task, cl, hr_config("automated", model.effort = "high"), model = "mock-reasoner-r2",
         run_dir = tempfile("ag-run-"))
  expect_identical(seen[[length(seen)]]$effort, "high")
  # Thinking is a Messages API field: a client of another API gets none.
  expect_identical(harnessr:::ag_thinking_body("on", cl), list())
  expect_identical(harnessr:::ag_thinking_body("auto", list(api = "messages")), list())
  expect_identical(harnessr:::ag_thinking_body("on", list(api = "messages")),
                   list(thinking = list(type = "adaptive")))
  expect_identical(harnessr:::ag_thinking_body("off", list(api = "messages")),
                   list(thinking = list(type = "disabled")))
})

test_that("a run's configuration sets what a compaction keeps", {
  skip_if_no_git()
  task <- ag_task("Fix f.", repo = harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n")))
  ctx_of <- function(...) {
    sb <- ag_sandbox(task$repo)
    withr::defer(sb$dispose())
    harnessr:::ag_run_ctx(task, hr_mock_client("Done."), hr_config("laptop", ...), "mock-model",
                          sb, hr_trace(), withr::local_tempdir())
  }
  full <- ctx_of()$constraints
  brief <- ctx_of(context.restate_task = FALSE)$constraints
  expect_identical(full[1L], task$prompt)
  expect_identical(brief[], full[-1L])
  expect_true(length(brief) > 0L)
  keys <- c("keep", "recent", "keep_steps", "summary_max_output", "summary_effort")
  expect_equal(ctx_of()[keys], list(keep = 0.5, recent = 4L, keep_steps = 0L,
                                    summary_max_output = NULL, summary_effort = NULL))
  expect_equal(ctx_of(context.keep_fraction = 0.3, context.keep_recent = 6,
                      context.keep_steps = 2, context.summary_max_tokens = 800,
                      context.summary_effort = "low")[keys],
               list(keep = 0.3, recent = 6L, keep_steps = 2L, summary_max_output = 800L,
                    summary_effort = "low"))
})

test_that("what a test run does to tracked files is not in the patch", {
  logs <- "cat('ran\\n', file = '../../data/log.txt', append = TRUE)\n"
  repo <- ag_toy_fix_repo(list("data/log.txt" = "log\n", "tests/testthat/helper-log.R" = logs))
  res <- ag_toy_run(ag_fix_script(), repo = repo)
  expect_identical(res$status, "passed")
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_no_match(res$patch, "log.txt", fixed = TRUE)
  # The model's own changes come back as it left them, the rest as the base has it.
  sb <- ag_sandbox(ag_toy_fix_repo(list("data/log.txt" = "log\n", "data/gone.txt" = "here\n", "b.txt" = "b\n")))
  withr::defer(sb$dispose())
  sb$write("b.txt", "mine\n")
  sb$write("new/c.txt", "c\n")
  sb$remove("data/log.txt")
  before <- sb$diff()
  harnessr:::ag_exec_tidy(sb, {
    sb$write("b.txt", "theirs\n")
    unlink(file.path(sb$root, "new"), recursive = TRUE, expand = FALSE)
    sb$remove(c("data/gone.txt", "R/a.R"))
    sb$write("data/log.txt", "again\n")
  })
  expect_identical(sb$diff(), before)
  # A file named in `leave` stays as the run left it, for the caller to judge.
  harnessr:::ag_exec_tidy(sb, sb$write("tests/testthat/test-a.R", "# nothing\n"), leave = "tests/")
  expect_identical(sb$changed("tests/")$path, "tests/testthat/test-a.R")
})

test_that("a test run that leaves a folder where the model edited a file keeps its result", {
  swap <- paste("withr::defer({",
                "  unlink('../../R/a.R')",
                "  dir.create('../../R/a.R/deep', recursive = TRUE)",
                "}, testthat::teardown_env())", "", sep = "\n")
  repo <- ag_toy_fix_repo(list("tests/testthat/helper-swap.R" = swap))
  res <- ag_toy_run(ag_fix_script(), repo = repo)
  expect_identical(res$status, "passed")
  expect_match(res$patch, "+f <- function(x) x + 1", fixed = TRUE)
  expect_no_match(res$patch, "deleted file", fixed = TRUE)
})

test_that("a file a test run replaced with a folder is put back, the model's and the base's", {
  sb <- ag_sandbox(ag_toy_fix_repo(list("b.txt" = "b\n", "d/c.txt" = "c\n", "d/e.txt" = "e\n")))
  withr::defer(sb$dispose())
  sb$write("R/a.R", "mine\n")
  sb$write("d/c.txt", "mine too\n")
  before <- sb$diff()
  value <- harnessr:::ag_exec_tidy(sb, {
    unlink(file.path(sb$root, c("R/a.R", "b.txt", "d")), recursive = TRUE, expand = FALSE)
    dir.create(file.path(sb$root, "R/a.R"))
    dir.create(file.path(sb$root, "b.txt/deep"), recursive = TRUE)
    writeLines("x", file.path(sb$root, "b.txt/deep/x.txt"))
    # A file where a folder was.
    writeLines("x", file.path(sb$root, "d"))
    "the result"
  })
  expect_identical(value, "the result")
  expect_identical(sb$diff(), before)
  # A sandbox of someone else's may lack the functions only some callers use.
  sb$left_out <- NULL
  harnessr:::ag_exec_tidy(sb, sb$write("R/a.R", "theirs\n"))
  expect_identical(sb$diff(), before)
})

test_that("a link a test run left or changed is undone, and what it leads to is not touched", {
  outside <- withr::local_tempdir()
  # Windows may not allow this user to make one.
  if (!isTRUE(suppressWarnings(file.symlink(outside, withr::local_tempfile())))) return(expect_true(TRUE))
  sb <- ag_sandbox(ag_toy_fix_repo(list("b.txt" = "b\n", "d/c.txt" = "c\n", "d/e.txt" = "e\n",
                                        "gone.txt" = "g\n")))
  withr::defer(sb$dispose())
  writeLines("keep", file.path(outside, "a.R"))
  writeLines("keep", file.path(outside, "c.txt"))
  sb$write("R/a.R", "mine\n")
  sb$write("d/c.txt", "mine too\n")
  sb$remove("gone.txt")
  windows <- .Platform$OS.type == "windows"
  # R does not read a link's target as it was written on Windows.
  if (!windows) file.symlink("b.txt", file.path(sb$root, "own"))
  before <- sb$diff()
  relink <- function(to, path) {
    f <- file.path(sb$root, path)
    unlink(f, recursive = TRUE, expand = FALSE)
    file.symlink(to, f)
  }
  harnessr:::ag_exec_tidy(sb, {
    relink(file.path(outside, "a.R"), "R/a.R")
    relink(file.path(outside, "a.R"), "b.txt")
    relink(outside, "d")
    relink(file.path(sb$root, "tests"), "gone.txt")
    if (!windows) relink("R", "own")
  })
  expect_identical(sb$diff(), before)
  # The same bytes behind a link to another folder are not the file.
  harnessr:::ag_exec_tidy(sb, {
    dir.create(file.path(sb$root, "copy"))
    file.copy(file.path(sb$root, "d", c("c.txt", "e.txt")), file.path(sb$root, "copy"))
    relink(file.path(sb$root, "copy"), "d")
  })
  expect_identical(sb$diff(), before)
  expect_identical(readLines(file.path(outside, "a.R")), "keep")
  expect_setequal(list.files(outside), c("a.R", "c.txt"))
})

test_that("a hidden test file or one of the model's that a run replaced with a folder is put back", {
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  own <- "tests/testthat/test-own.R"
  hidden <- c("tests/testthat/test-a.R", "tests/testthat/test-h.R")
  sb$write(own, "# mine\n")
  before <- sb$diff()
  as_folder <- function(p) {
    unlink(file.path(sb$root, p), expand = FALSE)
    dir.create(file.path(sb$root, p))
  }
  held <- harnessr:::ag_gate_hold(sb, own)
  as_folder(own)
  expect_identical(harnessr:::ag_gate_moved(sb, held), own)
  ctx <- list(sandbox = sb, policy = ag_policy(new_tests = TRUE), trace = hr_trace())
  expect_identical(harnessr:::ag_gate_protect(ctx, held), own)
  expect_identical(sb$diff(), before)
  harnessr:::ag_without_own_tests(ctx, as_folder(own), own = own)
  expect_identical(sb$diff(), before)
  harnessr:::ag_with_hidden(sb, stats::setNames(list("# h\n", "# h\n"), hidden), for (p in hidden) as_folder(p))
  expect_identical(sb$diff(), before)
  expect_false(file.exists(file.path(sb$root, hidden[2])))
})

test_that("a pipe a test run left in the place of a file does not stop the reading of the change", {
  sb <- ag_sandbox(ag_toy_fix_repo(list("b.txt" = "b\n")))
  withr::defer(sb$dispose())
  sb$write("R/a.R", "mine\n")
  before <- sb$diff()
  pipe_at <- function(p) {
    f <- file.path(sb$root, p)
    unlink(f, expand = FALSE)
    # Where no pipe can be made the file is only gone, and comes back the same.
    # The mkfifo of Rtools on Windows makes a file of another name.
    if (.Platform$OS.type != "windows" && nzchar(Sys.which("mkfifo"))) system2("mkfifo", shQuote(f))
  }
  harnessr:::ag_exec_tidy(sb, for (p in c("R/a.R", "b.txt")) pipe_at(p))
  expect_identical(sb$diff(), before)
})

# Root may write in every folder, so the next two tests show a closed folder
# only for another user, and on Windows, which has no such modes, for none.
test_that("a file a test run changed in a folder it then closed is put back", {
  close_after <- function(change) {
    paste("withr::defer({", change, "}, testthat::teardown_env())", "", sep = "\n")
  }
  run_with <- function(change) {
    ag_toy_run(ag_fix_script(), repo = ag_toy_fix_repo(list(
      "data/log.txt" = "log\n", "tests/testthat/helper-close.R" = close_after(change))))
  }
  res <- run_with("cat('x\\n', file = '../../data/log.txt', append = TRUE)\nSys.chmod('../../data', '555')")
  expect_identical(res$status, "passed")
  expect_match(res$patch, "x + 1", fixed = TRUE)
  expect_no_match(res$patch, "log.txt", fixed = TRUE)
  # Under a protected path the change is counted, and the run still has a result.
  res <- run_with("cat('# x\\n', file = 'test-a.R', append = TRUE)\nSys.chmod('.', '555')")
  expect_identical(res$status, "failed")
  expect_gt(res$denials, 0L)
  expect_no_match(res$patch, "test-a.R", fixed = TRUE)
})

test_that("a folder a test run closed is opened, and one the model closed stays as it was", {
  sb <- ag_sandbox(ag_toy_fix_repo(list("d/c.txt" = "c\n", "d/in/e.txt" = "e\n", "b.txt" = "b\n")))
  withr::defer(sb$dispose())
  at <- function(...) file.path(sb$root, ...)
  sb$write("R/a.R", "mine\n")
  dir.create(at("own"))
  writeLines("x", at("own", "x.txt"))
  Sys.chmod(at("own"), "000")
  shut <- sb$closed_dirs()
  before <- sb$diff()
  hidden <- c("tests/testthat/test-a.R", "tests/testthat/test-h.R")
  harnessr:::ag_exec_tidy(sb, harnessr:::ag_with_hidden(sb, stats::setNames(list("# h\n", "# h\n"), hidden), {
    unlink(at("b.txt"), expand = FALSE)
    dir.create(at("b.txt"))
    writeLines("x", at("b.txt", "x.txt"))
    writeLines("x", at("d/in/new.txt"))
    unlink(at("d/in/e.txt"), expand = FALSE)
    Sys.chmod(at(c("b.txt", "d/in", "d", "R", "tests/testthat", "tests")), "000")
  }))
  expect_identical(sb$closed_dirs(), shut)
  expect_identical(sb$diff(), before)
  expect_false(file.exists(at("d/in/new.txt")))
  expect_false(file.exists(at(hidden[2])))
  # A protected file behind a closed folder of its own name.
  ctx <- list(sandbox = sb, policy = ag_policy(), trace = hr_trace())
  harnessr:::ag_exec_tidy(sb, {
    unlink(at(hidden[1]), expand = FALSE)
    dir.create(at(hidden[1]))
    Sys.chmod(at(hidden[1]), "000")
    Sys.chmod(at("tests/testthat"), "555")
  }, leave = "tests/")
  expect_identical(as.character(harnessr:::ag_gate_protect(ctx)), hidden[1])
  expect_identical(sb$diff(), before)
})

test_that("a protected file that cannot be put back after a test run counts against the run", {
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  file <- "tests/testthat/test-a.R"
  sb$exec <- function(argv, ...) {
    sb$write(file, "# nothing\n")
    structure(list(status = "passed", counts = list(passed = 1L, failed = 0L)), class = "hr_command_result")
  }
  sb$restore <- function(changes) stop("the disk is full")
  ctx <- list(sandbox = sb, policy = ag_policy(), trace = hr_trace(), test_argv = "tests", timeout = 60)
  state <- new.env()
  state$denials <- 0L
  expect_warning(run <- harnessr:::ag_gate_tests(ctx, state = state), "could not be put back")
  expect_true(run$tampered)
  expect_identical(run$verdict$status, "error")
  expect_match(run$verdict$detail, "could not be put back", fixed = TRUE)
  expect_identical(state$denials, 1L)
})

test_that("a wrapped item and a blank line between items do not end a list of questions", {
  read <- function(..., heading = "Questions") harnessr:::ag_reply_section(paste(..., sep = "\n"), heading)
  expect_identical(read("Questions:", "1. First one", "   goes on", "2. Second"), c("First one goes on", "Second"))
  expect_identical(read("Questions:", "", "- a?", "", "- b?", "", "", "- c?"), c("a?", "b?", "c?"))
  expect_identical(read("Questions:", "1. a?", "", "   More on it.", "", "2. b?"), c("a? More on it.", "b?"))
  expect_identical(read("Assumptions:", "- x is", "  a number", heading = "Assumptions"), "x is a number")
  # Other text ends the list, and so does a list of another kind.
  expect_identical(read("Questions:", "- a?", "Thanks.", "- not one"), "a?")
  expect_identical(read("Questions:", "- a?", "", "Changes:", "- not one"), "a?")
  expect_identical(read("Questions:", "- a?", "", "1. not one"), "a?")
  expect_identical(read("1. Questions", "1. a?", "", "2. Assumptions", "- b"), "a?")
  # A list that says there is none is not followed into the next.
  expect_identical(read("Questions:", "- None", "", "- Changed f()."), character(0))
})

test_that("an agent that adds nothing to the patch it began from is asked once more", {
  skip_if_no_git()
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 1\n"))
  other <- ag_sandbox(repo)
  withr::defer(other$dispose())
  other$write("R/a.R", "f <- function(x) x + 2\n")
  task <- ag_task(repo, "Fix f.")
  task$start <- jsonlite::base64_enc(charToRaw(other$diff()))
  go <- function(script, max_steps = 20) {
    sb <- ag_sandbox(repo)
    withr::defer(sb$dispose())
    harnessr:::ag_run_prepare(sb, task)
    ctx <- harnessr:::ag_loop_ctx(hr_script_client(script, fallback = function(messages, params) "Done."), sb,
                                  hr_trace(governor = hr_governor(max_steps = max_steps)), model = "mock-model",
                                  context_tokens = 100000L)
    st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f.")))
    harnessr:::ag_loop_react_min(st, ctx)
  }
  idle <- go(list("Nothing to do.", "Really nothing."))
  expect_true(idle$nudged_empty)
  expect_identical(idle$step, 2L)
  busy <- go(list(turn(tc("c1", "edit", path = "R/a.R", old_text = "x + 2", new_text = "x + 3")), "Done."))
  expect_false(busy$nudged_empty)
  expect_identical(busy$step, 2L)
  # With no request left to ask with, the work it began from is submitted.
  expect_identical(go(list("Nothing to do."), max_steps = 1)$status, "submitted")
})

test_that("a wrapped item that says there is none is not a question, nor is the next numbered heading", {
  read <- function(..., heading = "Questions") harnessr:::ag_reply_section(paste(..., sep = "\n"), heading)
  expect_identical(read("Questions:", "- None.", "  The task was clear."), character(0))
  expect_identical(read("Questions:", "- None.", "", "  The task was clear."), character(0))
  expect_identical(read("Assumptions:", "1. None", "   to speak of.", heading = "Assumptions"), character(0))
  expect_identical(read("Questions:", "- a?", "- None.", "  That is all."), "a?")
  # A number that does not go on from the list is the next section's, and so is a title that does.
  expect_identical(read("3. Questions", "1. a?", "", "4. Summary"), "a?")
  expect_identical(read("## 3. Questions", "", "1. a?", "", "4. Summary of it."), "a?")
  expect_identical(read("1. Questions", "1. a?", "", "2. Summary", "I changed f()."), "a?")
  expect_identical(read("2. Questions: None", "", "3. Summary"), character(0))
  expect_identical(read("2. Assumptions", "1. x is a number", "2. y too", "", "3. Summary", heading = "Assumptions"),
                   c("x is a number", "y too"))
  # A loose list under a numbered heading is read to its end.
  expect_identical(read("1. Questions", "", "1. a?", "", "2. b?", "", "3. c?"), c("a?", "b?", "c?"))
  expect_identical(read("3. Questions", "1. a", "", "2. b", "", "3. c"), c("a", "b", "c"))
  expect_identical(read("Questions", "1. a", "", "2. b"), c("a", "b"))
})

test_that("a finished edit whose list of questions says there are none goes on to its tests", {
  r <- loop_run(list(turn(tc("c1", "edit", path = "R/a.R", old_text = "x + 1", new_text = "x + 2")),
                     "Done.\n\nQuestions:\n- None.\n  The task was clear."),
                on_underspecified = "stop_with_questions")
  expect_identical(r$state$stop_reason, "finished")
})

# A run that begins from finished work, as a second coding step does.
patch_run <- function(script, governor = hr_governor(max_steps = 20), ..., passes = NULL) {
  tests <- if (!is.null(passes)) {
    list("tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
         "tests/testthat/test-a.R" = sprintf("test_that('f', expect_equal(f(1), %d))\n", if (passes) 3L else 9L))
  }
  repo <- harnessr:::ag_toy_repo(c(list("R/a.R" = "f <- function(x) x + 1\n"), tests))
  other <- ag_sandbox(repo)
  sb <- ag_sandbox(repo)
  withr::defer({
    other$dispose()
    sb$dispose()
  }, envir = parent.frame())
  other$write("R/a.R", "f <- function(x) x + 2\n")
  task <- ag_task(repo, "Fix f.")
  task$start <- jsonlite::base64_enc(charToRaw(other$diff()))
  harnessr:::ag_run_prepare(sb, task)
  seen <- new.env()
  seen$n <- 0L
  client <- hr_mock_client(function(messages, params) {
    seen$n <- seen$n + 1L
    out <- script[[min(seen$n, length(script))]]
    if (is.character(out)) out <- gr_result(TRUE, out, usage = list(input = 1500L, output = 10L))
    out
  })
  tr <- hr_trace(governor = governor)
  args <- utils::modifyList(list(context_tokens = 100000L, max_output = 100L), list(...))
  if (!is.null(passes)) args$test_argv <- harnessr:::ag_toy_test_argv(sb)
  ctx <- do.call(harnessr:::ag_loop_ctx, c(list(client, sb, tr, model = "patch-model"), args))
  st <- harnessr:::ag_loop_state(list(list(role = "user", content = "Fix f.")))
  out <- harnessr:::ag_loop_react_min(st, ctx)
  list(state = out, asked = seen$n, sandbox = sb, ctx = ctx, trace = tr)
}

test_that("a limit that refuses the request to go on leaves the work a run began from to its tests", {
  local_registries()
  hr_register_model("patch-model", context_window = 100000, max_output = 100, input_usd = 10, output_usd = 10)
  # One request is paid for, and each limit has no room for a second.
  caps <- list(steps = hr_governor(max_steps = 1), calls = hr_governor(max_calls = 1),
               cost = hr_governor(max_cost_usd = 0.02), tokens = hr_governor(max_tokens_total = 2000))
  for (cap in names(caps)) {
    r <- patch_run("Nothing to do.", caps[[cap]])
    expect_identical(r$asked, 1L, label = cap)
    expect_identical(r$state$status, "submitted", label = cap)
    expect_identical(r$state$stop_reason, "finished", label = cap)
    expect_identical(r$state$final_text, "Nothing to do.", label = cap)
    expect_match(paste(hr_trace_events(r$trace)$detail, collapse = "\n"), "outcome=not_sent", fixed = TRUE)
  }
  # The time runs out while the model replies.
  local_mocked_bindings(governor_late = function(trace, gov) if (as.numeric(trace$calls) > 0) 61, .package = "harnessr")
  late <- patch_run("Nothing to do.", hr_governor(max_wall_clock_s = 60))
  expect_identical(late$state$stop_reason, "finished")
})

test_that("the tests still judge that work, and a request that was answered is no way past a cap", {
  local_registries()
  hr_register_model("patch-model", context_window = 100000, max_output = 100, input_usd = 10, output_usd = 10)
  one <- function() hr_governor(max_calls = 1)
  expect_identical(patch_run("Done.", one(), passes = TRUE)$state$status, "passed")
  # A repair needs a request, and there is none.
  bad <- patch_run("Done.", one(), passes = FALSE)
  expect_identical(bad$state$status, "budget")
  expect_length(bad$state$rounds, 1L)
  expect_identical(bad$asked, 1L)
  # The model went back to work and then met the cap.
  busy <- patch_run(list("Done.", gr_result(TRUE, "", usage = list(input = 1500L, output = 10L),
                                            tool_calls = list(tc("c1", "view", path = "R/a.R")))),
                    hr_governor(max_calls = 2))
  expect_identical(busy$asked, 2L)
  expect_identical(busy$state$status, "budget")
  # A request to stop is still one.
  stop_file <- tempfile("STOP")
  withr::defer(unlink(stop_file, expand = FALSE))
  quit <- patch_run("Done.", one(), stop_file = stop_file,
                    checkpoint = function(state) if (state$nudged_empty) file.create(stop_file))
  expect_identical(quit$state$stop_reason, "stop_file")
})

test_that("a resume whose cap is used up judges the work it began from, asked again or not", {
  local_registries()
  hr_register_model("patch-model", context_window = 100000, max_output = 100, input_usd = 10, output_usd = 10)
  r <- patch_run("Done.", hr_governor(max_calls = 1))
  dir <- withr::local_tempdir()
  r$ctx$stop_file <- file.path(dir, "STOP")
  for (asked in c(FALSE, TRUE)) {
    cp <- list(messages = list(list(role = "user", content = "Fix f."), list(role = "assistant", content = "Done.")),
               step = 1L, final_text = "Done.", nudged_empty = asked, asked_again = asked)
    if (asked) cp$messages <- c(cp$messages, list(list(role = "user", content = "You have not changed any file.")))
    state <- harnessr:::ag_state_from_checkpoint(cp, r$ctx)
    out <- harnessr:::ag_finish_used_up("max_calls", dir)(state, r$ctx)
    expect_identical(out$status, "submitted", label = as.character(asked))
    expect_identical(out$final_text, "Done.")
  }
})

test_that("a call that leaves very many files under a protected path is put back and told in short", {
  repo <- ag_toy_fix_repo(list("w.R" = paste0(
    "dir.create('tests/testthat/_snaps')\n",
    "for (i in 1:1600) cat('x\\n', file = sprintf('tests/testthat/_snaps/", strrep("a", 60L), "-%04d.md', i))\n")))
  rscript <- shQuote(file.path(R.home("bin"), "Rscript"), type = "sh")
  script <- c(list(ag_turn(ag_tc("c0", "bash", command = paste(rscript, "w.R")))), ag_fix_script())
  asked <- list()
  client <- hr_mock_client(function(messages, params) {
    asked[[length(asked) + 1L]] <<- messages
    t <- if (length(asked) <= length(script)) script[[length(asked)]] else "Done."
    if (is.character(t)) return(t)
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls)
  })
  res <- ag_toy_run(NULL, repo = repo, client = client)
  expect_identical(res$status, "passed")
  expect_false(grepl("_snaps", res$patch, fixed = TRUE))
  told <- asked[[2L]][[length(asked[[2L]])]]$content
  expect_match(told, "were put back as they were: tests/testthat/_snaps/a", fixed = TRUE)
  expect_match(told, "-0050.md and 1550 more.", fixed = TRUE)
  expect_lt(nchar(told), 10000)
})
