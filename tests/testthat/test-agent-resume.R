# test-agent-resume.R: a stopped run resumes from its checkpoint and ends as
# an uninterrupted run would; a recorded run replays to the same patch with
# no model; another configuration is refused.

# Six turns: look around, fix f in two edits, look again, finish.
resume_script <- function() {
  list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
       ag_turn(ag_tc("c2", "search", pattern = "x + 0")),
       ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 0.5")),
       ag_turn(ag_tc("c4", "edit", path = "R/a.R", old_text = "x + 0.5", new_text = "x + 1")),
       ag_turn(ag_tc("c5", "view", path = "R/a.R")),
       "Fixed f.")
}

checkpoint_messages <- function(run_dir) {
  m <- readRDS(file.path(run_dir, "checkpoint.rds"))$messages
  vapply(m, function(x) paste(x$role, x$content, x$tool_call_id %||% ""), "")
}

test_that("a run stopped after step 3 resumes to the same end as one never stopped", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  whole <- ag_toy_run(resume_script(), repo = repo)
  expect_identical(whole$status, "passed")

  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  first <- ag_hook_client(resume_script(), function(n) {
    if (n == 3L) writeLines("stop", file.path(rd, "STOP"))
  })
  stopped <- ag_run(task, first, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  expect_identical(stopped$steps, 3L)
  expect_match(stopped$patch, "x + 0.5", fixed = TRUE)

  # The rest of the script, from the fourth request on.
  rest <- hr_script_client(resume_script()[4:6], fallback = function(m, p) "Done.")
  resumed <- ag_resume(rd, rest)
  expect_identical(resumed$status, "passed")
  expect_identical(resumed$steps, whole$steps)
  expect_identical(resumed$patch, whole$patch)
  expect_identical(resumed$calls, whole$calls)
  expect_identical(resumed$resumes, 1L)
  expect_false(file.exists(file.path(rd, "STOP")))
  expect_true(file.exists(file.path(rd, "trace-resume-1.json")))
  expect_identical(checkpoint_messages(rd), checkpoint_messages(whole$run_dir))
})

test_that("a resumed run keeps to what is left of its caps", {
  skip_if_no_agent()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  forever <- lapply(1:20, function(i) ag_turn(ag_tc(paste0("s", i), "search",
                                                     pattern = paste0("x", i))))
  cl <- ag_hook_client(forever, function(n) if (n == 3L) writeLines("stop", file.path(rd, "STOP")))
  cfg <- hr_config("automated", budget.max_steps = 5)
  first <- ag_run(task, cl, cfg, model = "mock-model", run_dir = rd)
  expect_identical(first$steps, 3L)
  res <- ag_resume(rd, hr_script_client(forever[4:20]))
  expect_identical(res$status, "budget")
  expect_identical(res$steps, 5L)
})

test_that("another configuration, or a run that is done, is refused", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  expect_error(ag_resume(res$run_dir, hr_script_client(list("a"))), class = "ag_not_resumable")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  cl <- ag_hook_client(ag_fix_script(), function(n) {
    if (n == 2L) writeLines("stop", file.path(rd, "STOP"))
  })
  stopped <- ag_run(task, cl, hr_config("automated"), model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  expect_error(ag_resume(rd, hr_script_client(list("a")), config = hr_config("laptop")),
               class = "ag_config_mismatch")
  expect_error(ag_resume(tempdir(), hr_script_client(list("a"))), class = "gr_bad_setting")
})

test_that("a recorded run replays to an identical patch with no model", {
  skip_if_no_agent()
  res <- ag_toy_run(resume_script())
  expect_identical(res$status, "passed")
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  expect_identical(rp$patch, res$patch)
})

test_that("a run started without `model` replays to the same patch", {
  skip_if_no_agent()
  # run.json then has no model, and other fields whose names start with it.
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, hr_script_client(resume_script()), hr_config("automated"),
                run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "passed")
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
})

test_that("a replay that strays from the recorded tools stops", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  tf <- file.path(res$run_dir, "trace.json")
  tr <- jsonlite::fromJSON(tf, simplifyVector = FALSE)
  # Rename the recorded first tool event, so the replay finds another tool.
  for (i in seq_along(tr$steps)) {
    if (identical(tr$steps[[i]]$label, "event.tool")) {
      tr$steps[[i]]$detail$name <- "search"
      break
    }
  }
  writeLines(jsonlite::toJSON(tr, auto_unbox = TRUE, null = "null", digits = NA), tf)
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "error")
  expect_false(rp$same_patch)
})

test_that("checkpoints separate unknown spend from the amount already known", {
  withr::local_options(OutDec = ",")
  d <- withr::local_tempdir()
  ctx <- list(trace = hr_trace(), client = hr_mock_client(),
              sandbox = list(diff = function() ""), prior = list(spent_usd = 0.75))
  save_step <- function(ctx) {
    harnessr:::ag_checkpoint_save(list(step = 1L), ctx, d, trace = FALSE)
    readLines(file.path(d, "spent_usd.txt"))
  }
  expect_identical(save_step(ctx), "0.75")
  ctx$prior$spend_unknown <- TRUE
  expect_identical(save_step(ctx), "NA")
  saved <- readRDS(file.path(d, "checkpoint.rds"))
  expect_true(saved$spend_unknown)
  expect_equal(saved$spent_usd, 0.75)
})

test_that("approvals are recorded, and a replay takes them from the record", {
  skip_if_no_agent()
  script <- list(ag_turn(ag_tc("c1", "bash", command = "$NOPE; sed -i.bak 's/x + 0/x + 1/' R/a.R; rm R/a.R.bak")),
                 ag_turn(ag_tc("c2", "bash", command = "$OTHER")),
                 "Fixed f.")
  res <- ag_toy_run(script, config = hr_config("laptop", safety.sandbox = "copy"),
                    approve = function(call, reason) {
                      structure(grepl("NOPE", paste(unlist(call$arguments), collapse = " ")),
                                decided_by = "person")
                    })
  expect_identical(res$status, "passed")
  expect_length(res$approvals, 2L)
  expect_identical(vapply(res$approvals, `[[`, "", "decision"), c("allow", "deny"))
  expect_identical(res$approvals[[1]]$decided_by, "person")
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$approvals[[1]]$rule, "opaque")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "1 approved and 1 refused by a person", fixed = TRUE)
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  # A run where nobody was asked has none.
  expect_null(ag_toy_run(ag_fix_script())$approvals)
})

test_that("ag_run() refuses an approver that is not a function", {
  skip_if_no_agent()
  expect_error(ag_toy_run(ag_fix_script(), approve = TRUE), class = "gr_bad_setting")
})

test_that("loosened limits are in run.json, result.json and the report", {
  skip_if_no_agent()
  cfg <- hr_config("laptop", safety.sandbox = "copy", safety.network = TRUE,
                   overlay = list(budget.max_steps = 900L))
  expect_identical(cfg$safety_loosened, "safety.network")
  expect_identical(cfg$caps_raised, "budget.max_steps")
  res <- ag_toy_run(ag_fix_script(), config = cfg)
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_identical(meta$safety_loosened, "safety.network")
  expect_identical(meta$caps_raised, "budget.max_steps")
  expect_identical(res$safety_loosened, "safety.network")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "Safety settings looser than their defaults:</strong> safety.network", fixed = TRUE)
  expect_match(html, "raised by a model's overlay:</strong> budget.max_steps", fixed = TRUE)
  expect_identical(hr_config("automated")$safety_loosened, character(0))
})

test_that("a resume with an unpriced model says its dollar cap cannot act", {
  skip_if_no_agent()
  rd <- tempfile("ag-run-")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  stop_at_2 <- ag_hook_client(ag_fix_script(), function(n) {
    if (n == 2L) writeLines("stop", file.path(rd, "STOP"))
  })
  ag_run(task, stop_at_2, hr_config("automated"), model = "mock-model", run_dir = rd)
  testthat::local_mocked_bindings(ag_preflight = function(client, config, sandbox, ...) {
    list(sandbox = "copy", offline = TRUE, unpriced = TRUE)
  }, .package = "harnessr")
  res <- ag_resume(rd, hr_mock_client(function(m, p) "Done."))
  expect_true(jsonlite::fromJSON(file.path(rd, "run.json"))$usd_cap_unenforced)
  expect_true("budget.max_usd" %in% res$caps_off)
})
