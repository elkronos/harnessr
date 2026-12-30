# test-agent-diagnose.R: ag_diagnose() reads run folders and finds the
# faults inside them. Most runs are written by hand; one is a real offline
# run, so the trace it reads is the one ag_run() writes. No model is called.

diag_run <- function(root, name, steps, status = "failed", seconds = 10) {
  d <- file.path(root, name)
  dir.create(d, recursive = TRUE)
  jsonlite::write_json(list(steps = steps), file.path(d, "trace.json"), auto_unbox = TRUE,
                       null = "null")
  jsonlite::write_json(list(task = basename(dirname(d)), status = status,
                            stop_reason = if (status == "error") "timeout" else "hidden_tests",
                            spent_usd = 0.5, denials = 1L, metrics = list(seconds = seconds)),
                       file.path(d, "result.json"), auto_unbox = TRUE)
  d
}
model_step <- function(step, cached, write, calls = list(), seconds = 2) {
  list(step = step, model = "m", tokens = list(input = cached + write + 10, output = 5,
                                               cached_input = cached, cache_write = write),
       seconds = seconds, tool_calls = calls)
}
local_step <- function(step, ...) list(step = step, kind = "local", detail = list(...))
call <- function(id, name, ...) {
  list(id = id, name = name, arguments = as.character(jsonlite::toJSON(list(...),
                                                                       auto_unbox = TRUE)))
}

test_that("each kind of problem becomes an issue, and nothing is written", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  steps <- list(
    model_step(1, 0, 5000, list(call("c1", "run_tests"), call("c2", "view", path = "R/a.R"))),
    local_step(2, event = "tool", name = "run_tests", call_id = "c1", status = "ok",
               seconds = 3, observation = "Tests: error. No test files found"),
    local_step(3, event = "tool", name = "view", call_id = "c2", status = "ok", seconds = 0.1,
               observation = "1  f <- 1"),
    model_step(4, 5000, 500, list(call("c3", "view", path = "R/a.R"),
                                  call("c4", "edit", path = "/work/R/a.R"))),
    local_step(5, event = "tool", name = "view", call_id = "c3", status = "ok", seconds = 0.1,
               observation = "1  f <- 1"),
    local_step(6, event = "tool", name = "edit", call_id = "c4", status = "path_escape",
               seconds = 0, observation = "'/work/R/a.R' is not a path inside the workspace"),
    local_step(7, event = "compaction", strategy = "clear_tool_outputs"),
    model_step(8, 1000, 4000, list(call("c5", "bash", command = "echo x > DESCRIPTION"))),
    local_step(9, event = "policy", action = "bash", decision = "deny", rule = "protected_write"),
    local_step(10, event = "tool", name = "bash", call_id = "c5", status = "denied",
               seconds = 0, observation = "Denied by the policy (rule protected_write): no"),
    local_step(11, event = "guard", guard = "protected_diff", tool = "bash",
               paths = list("tests/testthat/_snaps/a.md"), counted = FALSE))
  d0 <- diag_run(root, "task-a/seed-1", steps, seconds = 20)
  diag_run(root, "task-b/seed-1", list(model_step(1, 0, 100)), status = "error")
  before <- tools::md5sum(list.files(root, recursive = TRUE, full.names = TRUE))
  d <- ag_diagnose(root)
  expect_identical(tools::md5sum(list.files(root, recursive = TRUE, full.names = TRUE)), before)
  expect_s3_class(d, "ag_diagnosis")
  r <- d$runs
  expect_identical(nrow(r), 2L)
  a <- r[r$task == "task-a", ]
  expect_identical(a$steps, 3L)
  expect_identical(a$tool_calls, 5L)
  expect_identical(a$tool_errors, 1L)
  expect_identical(a$test_runs, 1L)
  expect_identical(a$tests_unrun, 1L)
  expect_identical(a$repeat_views, 1L)
  expect_identical(a$compactions, 1L)
  expect_identical(a$cache_rewrites, 1L)
  expect_identical(a$tokens_rewritten, 4000)
  expect_identical(a$model_s, 6)
  expect_identical(a$test_s, 3)
  i <- d$issues
  expect_setequal(i$kind, c("tests_unrun", "tool_error", "cache_rewrite", "denied", "put_back"))
  expect_identical(i$what[i$kind == "tool_error"], "path_escape")
  expect_identical(i$what[i$kind == "denied"], "protected_write")
  expect_identical(i$what[i$kind == "cache_rewrite"], "after_compaction")
  expect_identical(i$what[i$kind == "put_back"], "not_counted")
  expect_identical(i$step[i$kind == "tool_error"], 6L)
  expect_match(d$findings[1], "1 of 1 test runs could not run the tests", fixed = TRUE)
  expect_true(any(grepl("ended other than passed or failed: timeout", d$findings, fixed = TRUE)))
  expect_output(print(d), "2 run\\(s\\), 5 issue\\(s\\)")
})

test_that("a credential's value in a run's text is withheld from the issues", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  withr::local_envvar(HARNESSR_DIAG_TOKEN = "s3cr3t-value-0042")
  steps <- list(model_step(1, 0, 10, list(call("c1", "bash", command = "env"))),
                local_step(2, event = "tool", name = "bash", call_id = "c1", status = "error",
                           seconds = 0, observation = "TOKEN=s3cr3t-value-0042"))
  diag_run(root, "t/seed-1", steps)
  d <- ag_diagnose(root)
  expect_match(d$issues$detail, "withheld", fixed = TRUE)
  expect_false(any(grepl("s3cr3t", unlist(d), fixed = TRUE)))
})

test_that("a real offline run is read, and a bad path is refused", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  d <- ag_diagnose(res$run_dir)
  expect_identical(nrow(d$runs), 1L)
  expect_identical(d$runs$status, "passed")
  expect_identical(d$runs$steps, 3L)
  expect_identical(d$runs$tool_calls, 2L)
  expect_error(ag_diagnose(file.path(tempdir(), "no-such-folder")), class = "gr_bad_setting")
  empty <- withr::local_tempdir()
  expect_identical(ag_diagnose(empty)$findings, "No runs found.")
})

test_that("a run's carded modules, fill and repeated results are read", {
  skip_if_no_agent()
  big <- paste(sprintf("v%d <- %d  # a line of a long file", 1:400, 1:400), collapse = "\n")
  repo <- ag_toy_fix_repo(list("R/big.R" = paste0(big, "\n")))
  script <- list(ag_turn(ag_tc("b1", "view", path = "R/big.R")),
                 ag_turn(ag_tc("b2", "search", pattern = "v399")),
                 ag_turn(ag_tc("b3", "view", path = "R/big.R")),
                 ag_turn(ag_tc("c1", "view", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")),
                 "Fixed f.")
  res <- ag_toy_run(script, repo = repo,
                    config = hr_config("automated", context.max_tokens = 4000,
                                       tools.output_tokens = 4000L))
  labels <- vapply(res$trace$steps, function(s) as.character(s$label), "")
  expect_true(any(labels == "event.compaction"))
  m <- hr_module_indicators(res$trace)
  used <- m[m$kind == "context_strategy" & m$name == "clear_tool_outputs", ]
  expect_gt(used$fires, 0L)
  expect_false(is.na(used$first_step))
  expect_true(is.na(used$tokens))
  idle <- m[m$kind == "context_strategy" & m$name == "state_snapshot", ]
  expect_identical(idle$fires, 0L)
  expect_true(is.na(idle$first_step))

  d <- ag_diagnose(res$run_dir)
  dm <- d$modules[d$modules$segment == 0L, c("kind", "name", "fires")]
  rownames(dm) <- NULL
  expect_identical(dm, m[, c("kind", "name", "fires")])
  expect_identical(d$fill$max_tokens, 4000)
  expect_gt(d$fill$fill_max, 0)
  expect_gte(d$fill$share_over_half, 0)
  expect_lte(d$fill$share_over_half, 1)
  # The second view of the same file repeats the first.
  expect_gt(d$duplicate_share$duplicate_tokens, 0)
  expect_gt(d$duplicate_share$duplicate_share, 0)
  expect_lt(d$duplicate_share$duplicate_share, 1)
  empty <- ag_diagnose(withr::local_tempdir())
  expect_identical(nrow(empty$modules), 0L)
  expect_identical(names(empty$fill), c("run_dir", "requests", "max_tokens", "fill_max",
                                        "share_over_half"))
})

test_that("a conversation's ledger proposals are not the run's own requests", {
  steps <- lapply(c("conversation", "conversation.ledger_propose", "conversation.summarise", "context.summary"),
                  function(l) list(label = l))
  expect_identical(harnessr:::ag_diag_own_requests(steps), c(TRUE, FALSE, FALSE, FALSE))
})

test_that("the status line counts a run with no readable result", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  diag_run(root, "a", list(model_step(1L, 0, 0)))
  b <- diag_run(root, "b", list(model_step(1L, 0, 0)))
  writeLines("{\"status\": \"fai", file.path(b, "result.json"))
  out <- capture.output(print(ag_diagnose(root)))
  expect_match(out[1], "2 run(s)", fixed = TRUE)
  expect_true("  status: failed 1, no result 1" %in% out)
})

# The repeat_views of a run that made these calls, each list(name, status, ...).
diag_views <- function(...) {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  steps <- list()
  for (cl in list(...)) {
    n <- length(steps) + 1L
    id <- paste0("c", n)
    args <- cl[setdiff(names(cl), c("name", "status", "observation"))]
    steps[[n]] <- model_step(n, 0, 0, list(do.call(call, c(list(id, cl$name), args))))
    steps[[n + 1L]] <- local_step(n, event = "tool", name = cl$name, call_id = id,
                                  status = cl$status, observation = cl$observation, seconds = 1)
  }
  ag_diagnose(diag_run(root, "a", steps))$runs$repeat_views
}

test_that("a view after an edit of the file under another spelling is no repeat", {
  view <- function(path) list(name = "view", status = "ok", observation = "x", path = path)
  edit <- function(path) list(name = "edit", status = "ok", observation = "Edited.", path = path)
  expect_identical(diag_views(view("R/a.R"), edit("./R/a.R"), view("R/a.R")), 0L)
  expect_identical(diag_views(view("./R/a.R"), edit("R//a.R"), view("./R/a.R")), 0L)
  expect_identical(diag_views(view("R/a.R"), edit("R/b.R"), view("./R/a.R")), 1L)
  # A path that is not one string stops nothing.
  expect_identical(diag_views(view(list("a", "b")), view("R/a.R")), 0L)
})

test_that("a call that failed or was refused does not hide a repeated view", {
  view <- list(name = "view", status = "ok", observation = "x", path = "R/a.R")
  expect_identical(diag_views(view, list(name = "edit", status = "no_match", observation = "None.",
                                         path = "R/a.R"), view), 1L)
  expect_identical(diag_views(view, list(name = "create", status = "denied", path = "R/a.R",
                                         observation = "Denied by the policy (rule protected): no."),
                              view), 1L)
  bash <- function(status, observation) {
    list(name = "bash", status = status, observation = observation, command = "make")
  }
  expect_identical(diag_views(view, bash("denied", "Denied by the policy (rule network): no."), view), 1L)
  # A command that ran may have changed the file, whatever came of it.
  expect_identical(diag_views(view, bash("ok", "x"), view), 0L)
  expect_identical(diag_views(view, bash("error", "x"), view), 0L)
  expect_identical(diag_views(view, bash("denied", "x\n\nThe call changed protected paths, which "),
                              view), 0L)
})

test_that("views whose request is not on the trace are not repeat views", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  view <- function(step, id) {
    local_step(step, event = "tool", name = "view", call_id = id, status = "ok", seconds = 0.1,
               observation = paste("file", id))
  }
  diag_run(root, "unknown/seed-1", list(view(1, "c1"), view(2, "c2")))
  diag_run(root, "known/seed-1", list(
    model_step(1, 0, 100, list(call("c1", "view", path = "R/a.R"), call("c2", "view", path = "R/a.R"))),
    view(2, "c1"), view(3, "c2")))
  r <- ag_diagnose(root)$runs
  expect_identical(r$repeat_views[r$task == "unknown"], 0L)
  expect_identical(r$repeat_views[r$task == "known"], 1L)
})

test_that("an edit whose request is not on the trace may have changed any file", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  tool <- function(step, name, id) {
    local_step(step, event = "tool", name = name, call_id = id, status = "ok", seconds = 0.1,
               observation = "done")
  }
  ask <- function(...) {
    model_step(1, 0, 100, list(call("c1", "view", path = "R/a.R"), ...,
                               call("c3", "view", path = "R/a.R")))
  }
  for (name in c("edit", "create")) {
    steps <- list(tool(2, "view", "c1"), tool(3, name, "c2"), tool(4, "view", "c3"))
    diag_run(root, paste0(name, "-unknown/seed-1"), c(list(ask()), steps))
    diag_run(root, paste0(name, "-same/seed-1"), c(list(ask(call("c2", name, path = "R/a.R"))), steps))
    diag_run(root, paste0(name, "-other/seed-1"), c(list(ask(call("c2", name, path = "R/b.R"))), steps))
  }
  r <- ag_diagnose(root)$runs
  n <- stats::setNames(r$repeat_views, r$task)
  for (name in c("edit", "create")) {
    expect_identical(n[[paste0(name, "-unknown")]], 0L, label = name)
    expect_identical(n[[paste0(name, "-same")]], 0L, label = name)
    expect_identical(n[[paste0(name, "-other")]], 1L, label = name)
  }
})
