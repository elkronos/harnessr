test_that("the coding preview reads settings without inspecting task or knowledge files", {
  local_registries()
  repo <- withr::local_tempdir()
  task <- ag_task(repo, "private-prompt", test = c("sh", "private-command"),
                  hidden = list("private-test.R" = "private-test-body"))
  client <- hr_mock_client()
  cfg <- hr_config("automated", model.actor = "mock-model",
                   knowledge.sources = file.path(repo, "private-file.txt"))
  unlink(repo, recursive = TRUE)
  plan <- ag_run_preview(task, cfg)
  expect_false(plan$revision_checked)
  expect_identical(plan$destination, "unknown")
  expect_identical(plan$role, "actor")
  expect_identical(plan$model_from, "model.actor")
  expect_true(plan$has_hidden_tests)
  expect_true(plan$can_run_commands)
  expect_false(plan$read_only)
  expect_identical(plan$conditional_tools, c("search_knowledge", "read_knowledge"))
  expect_identical(plan$location, hr_hash(task$repo))
  expect_false(any(grepl("private-|/tmp|/Users", capture.output(dput(plan)))))
  expect_length(client$calls(), 0L)
  expect_match(paste(capture.output(print(plan)), collapse = " "), "read and change files")
  task$prompt <- "changed"
  expect_error(ag_run_preview(task, cfg), class = "ag_preview_unsupported")
})

test_that("the actor and governor include explicit settings and session restrictions", {
  local_registries()
  client <- hr_mock_client()
  task <- ag_task(tempdir(), "Check the change.")
  hr_register_model("preview-reasoner", 8192L, 512L, reasoning = TRUE,
                    effort_levels = "none|low|high", input_usd = 1, output_usd = 2)
  cfg <- hr_config("automated", model.actor = "mock-model", model.effort = "high",
                   model.initial_output_tokens = 40L, tools.catalog = "bash_only")
  expect_error(ag_run_preview(task, cfg), class = "hr_preview_unsupported")
  plan <- ag_run_preview(task, cfg, "preview-reasoner")
  expect_identical(plan$model, "preview-reasoner")
  expect_identical(plan$model_from, "model")
  expect_identical(plan$effort, "high")
  expect_true(plan$actor_allowed)
  expect_identical(plan$initial_output, 40L)
  expect_equal(plan$retry_output, c(80, 160))
  expect_identical(plan$tools, "bash")
  expect_false(plan$read_only)
  expect_true(plan$can_run_commands)
  expect_false(plan$has_tests)
  hr_options(allowed_models = "private-model", max_output_tokens = 50L,
             reserve_calls = 1L, reserve_usd = 0.2)
  blocked <- ag_run_preview(task, cfg, "preview-reasoner")
  expect_false(blocked$actor_allowed)
  expect_equal(blocked$output_ceiling, 50)
  expect_equal(blocked$reserve_calls, 1)
  expect_identical(blocked$reserve_usd, 0.2)
  expect_false(any(grepl("private-model", capture.output(dput(blocked)))))
  expect_match(paste(capture.output(print(blocked)), collapse = " "), "session blocks")
  expect_length(client$calls(), 0L)
  hr_options(reserve_calls = 121L)
  expect_error(hr_preview_config(cfg, "preview-reasoner"))
})

test_that("a requested patch needs a test command and unpriced models are visible", {
  local_registries()
  hr_register_model("preview-no-price", 8000L, 400L)
  cfg <- hr_config("laptop", model.actor = "preview-no-price", safety.apply_patch = TRUE)
  no_tests <- ag_run_preview(ag_task(tempdir(), "Fix it."), cfg)
  expect_true(no_tests$apply_requested)
  expect_false(no_tests$apply_after_pass)
  expect_false(no_tests$price_known)
  printed <- paste(capture.output(print(no_tests)), collapse = " ")
  expect_match(printed, "No test command")
  expect_match(printed, "cannot enforce the dollar limit")
  client <- hr_mock_client()
  task <- ag_task(tempdir(), "Fix it.", test = "testthat")
  active <- ag_run_preview(task, cfg, model = "mock-model")
  expect_true(active$apply_after_pass)
  expect_true(active$price_known)
  expect_match(paste(capture.output(print(active)), collapse = " "), "nonempty patch")
  expect_length(client$calls(), 0L)
})

test_that("the coding preview declines replacements, ambiguous settings and malformed data", {
  local_registries()
  client <- hr_mock_client()
  task <- ag_task(tempdir(), "Explain the patch.")
  cfg <- hr_config("automated", model.actor = "mock-model")
  expect_error(ag_run_preview(task, hr_config()), class = "hr_preview_unsupported")
  expect_error(ag_run_preview(task, hr_config("laptop", objective.goal = "cost"), "mock-model"),
               class = "hr_preview_unsupported")
  for (field in c("safety.sandbox", "safety.network", "safety.apply_patch", "tools.catalog")) {
    bad <- cfg
    bad$values[[field]] <- "private-path"
    expect_error(ag_run_preview(task, bad))
  }
  expect_error(ag_run_preview(task, hr_config("laptop", scratch.file = "../secret"), "mock-model"),
               class = "gr_bad_setting")
  agent <- harnessr:::ag_state
  core <- harnessr:::hr_state
  access <- core$kind_access
  kinds <- core$kinds
  boxes <- agent$sandboxes
  on.exit({
    core$kind_access <- access
    core$kinds <- kinds
    agent$sandboxes <- boxes
  }, add = TRUE)
  used <- 0L
  hook <- function(a, b, ...) {
    used <<- used + 1L
    stop("replacement ran")
  }
  agent$sandboxes$container$fn <- hook
  expect_error(ag_run_preview(task, cfg), class = "ag_preview_unsupported")
  agent$sandboxes <- boxes
  agent$tools$read_knowledge$fn <- hook
  expect_error(ag_run_preview(task, hr_config("automated", knowledge.sources = tempfile()),
                              model = "mock-model"), class = "ag_preview_unsupported")
  hr_register("context_strategy", "clear_tool_outputs", hook)
  expect_error(ag_run_preview(task, cfg), class = "hr_preview_unsupported")
  hr_register_kind("context_strategy", get = function() hook(NULL, NULL))
  expect_error(ag_run_preview(task, cfg), class = "hr_preview_unsupported")
  expect_identical(used, 0L)
  expect_length(client$calls(), 0L)
})

test_that("the coding preview matches the first scripted request", {
  skip_if_no_agent()
  local_registries()
  repo <- ag_toy_fix_repo()
  task <- ag_task(repo, "Make f add one.", test = "testthat")
  client <- hr_script_client(ag_fix_script())
  cfg <- hr_config("automated", model.actor = "mock-model", model.initial_output_tokens = 200L)
  plan <- ag_run_preview(task, cfg)
  expect_length(client$calls(), 0L)
  run <- ag_run(task, client, cfg, run_dir = tempfile("ag-preview-"))
  expect_identical(run$status, "passed")
  sent <- client$calls()[[1L]]$params
  expect_identical(sent$model, plan$model)
  expect_identical(sent$effort, plan$effort)
  expect_identical(sent$max_output, plan$initial_output)
  expect_identical(vapply(sent$tools, "[[", "", "name"), plan$tools)
  expect_false(plan$apply_after_pass)
})

test_that("the text view preserves large limits and treats an infinite ceiling as unset", {
  local_registries()
  client <- hr_mock_client()
  cfg <- hr_config("laptop", model.actor = "mock-model", budget.max_calls = 1000001,
                   budget.max_usd = 0.99999991)
  task <- ag_task(tempdir(), "Check the change.")
  hr_options(max_output_tokens = Inf)
  plan <- ag_run_preview(task, cfg)
  expect_null(plan$output_ceiling)
  expect_match(paste(capture.output(print(plan)), collapse = " "), "1000001 calls")
  expect_match(paste(capture.output(print(plan)), collapse = " "), "99999991 US dollars")
  hr_options(max_output_tokens = 2^31)
  plan <- ag_run_preview(task, cfg)
  expect_match(paste(capture.output(print(plan)), collapse = " "), "2147483648 output tokens")
  expect_length(client$calls(), 0L)
})

test_that("empty cut-off replies can raise output only while calls and steps remain", {
  local_registries()
  client <- hr_mock_client()
  task <- ag_task(tempdir(), "Explain the change.")
  limits <- function(steps = 10, calls = 10, enabled = TRUE) {
    cfg <- hr_config("automated", model.actor = "mock-model", budget.max_steps = steps,
                     budget.max_calls = calls, guards.continue_truncated = enabled,
                     guards.max_continuations = 2L, model.initial_output_tokens = 50L)
    ag_run_preview(task, cfg)$retry_output
  }
  expect_equal(limits(), c(100, 200))
  expect_equal(limits(calls = 2), 100)
  expect_length(limits(steps = 1), 0L)
  expect_length(limits(enabled = FALSE), 0L)
  expect_length(client$calls(), 0L)
})

test_that("setup can remove a replaced file even without a test command", {
  local_registries()
  client <- hr_mock_client()
  cfg <- hr_config("automated", model.actor = "mock-model")
  plan <- function(mode) {
    task <- ag_task(tempdir(), "Inspect the change.", hidden = list("tests/check.R" = "x"),
                    replaced = mode)
    ag_run_preview(task, cfg)
  }
  removing <- plan("remove")
  expect_false(removing$has_hidden_tests)
  expect_true(removing$may_remove_replaced_files)
  expect_match(paste(capture.output(print(removing)), collapse = " "), "remove files in the sandbox")
  expect_false(plan("keep")$may_remove_replaced_files)
  expect_length(client$calls(), 0L)
})
