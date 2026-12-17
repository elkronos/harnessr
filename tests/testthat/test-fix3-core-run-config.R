# test-fix3-core-run-config.R: defects of the run configuration found by a
# third review. Settings that name a registered module take one registered
# after the package loaded, an effort level a provider added is kept, a cap
# an overlay raises is listed, and tools.timeout_s has the command step's
# upper bound.

test_that("context.strategy takes a registered strategy that works on messages", {
  old <- harnessr:::hr_state$context_strategies
  on.exit(assign("context_strategies", old, envir = harnessr:::hr_state), add = TRUE)
  hr_register("context_strategy", "fix3_tail_two", fn = function(messages, ctx) {
    list(messages = utils::tail(messages, 2L), events = list())
  }, description = "Keeps the last two messages.")
  cfg <- hr_config("automated", context.strategy = "fix3_tail_two")
  expect_identical(cfg$values$context.strategy, "fix3_tail_two")
  # The built-in choices are read as before, the default included.
  expect_identical(hr_config()$values$context.strategy, "clear_tool_outputs")
  expect_identical(hr_config(context.strategy = "state")$values$context.strategy,
                   "state_snapshot")
  # An unknown name is refused, and the message names the registered one.
  err <- tryCatch(hr_config(context.strategy = "forget_all"), error = function(e) e)
  expect_s3_class(err, "gr_bad_setting")
  expect_match(conditionMessage(err), "`context.strategy` must be one of", fixed = TRUE)
  expect_match(conditionMessage(err), "fix3_tail_two", fixed = TRUE)
  # A strategy that works on conversations only cannot run in the loop.
  conv_only <- with(hr_modules("context_strategy"), name[!messages])
  skip_if(!length(conv_only))
  expect_error(hr_config(context.strategy = conv_only[1]), class = "gr_bad_setting")
})

test_that("a registered strategy is no longer accepted once it is gone", {
  old <- harnessr:::hr_state$context_strategies
  hr_register("context_strategy", "fix3_gone", fn = function(messages, ctx) {
    list(messages = messages, events = list())
  }, description = "Keeps everything.")
  expect_identical(hr_config(context.strategy = "fix3_gone")$values$context.strategy,
                   "fix3_gone")
  assign("context_strategies", old, envir = harnessr:::hr_state)
  # The schema is built once; the registry is read each time.
  expect_error(hr_config(context.strategy = "fix3_gone"), class = "gr_bad_setting")
})

test_that("loop.kind takes a registered loop, and refuses an unknown one", {
  expect_identical(hr_config()$values$loop.kind, "react_min")
  expect_error(hr_config(loop.kind = "fix3_no_such_loop"), "`loop.kind` must be one of",
               class = "gr_bad_setting")
  get <- harnessr:::hr_state$kind_access$loop$get
  skip_if(!is.function(get))
  reg <- get()
  loops <- names(reg)[vapply(reg, function(e) is.function(e$fn), logical(1))]
  for (nm in loops) expect_identical(hr_config(loop.kind = nm)$values$loop.kind, nm)
})

test_that("model.effort keeps a level harnessr does not know, with a warning", {
  expect_warning(cfg <- hr_config("automated", model.effort = "ultra"),
                 class = "gr_effort_unknown")
  expect_identical(cfg$values$model.effort, "ultra")
  # Known levels and the default give no warning; a short form is completed.
  expect_no_warning(expect_identical(hr_config(model.effort = "high")$values$model.effort,
                                     "high"))
  expect_no_warning(expect_identical(hr_config()$values$model.effort, "provider_default"))
  expect_identical(hr_config(model.effort = "xh")$values$model.effort, "xhigh")
  # A short form of several levels, and a value that is no string, are refused.
  expect_error(hr_config(model.effort = "m"), "model.effort", class = "gr_bad_setting")
  expect_error(hr_config(model.effort = 3), "model.effort", class = "gr_bad_setting")
  expect_error(hr_config(model.effort = c("low", "high")), "model.effort",
               class = "gr_bad_setting")
  expect_error(hr_config(model.effort = ""), "model.effort", class = "gr_bad_setting")
})

test_that("a cap an overlay raises is listed and printed", {
  huge <- list(budget.max_usd = 1e308, budget.max_steps = 2147483647,
               budget.max_wall_clock_s = 1e300, budget.max_calls = 1e300,
               budget.max_tokens = 1e300)
  cfg <- hr_config(overlay = huge)
  expect_setequal(cfg$caps_raised, names(huge))
  expect_length(cfg$caps_off, 0L)
  shown <- format(cfg)
  line <- shown[startsWith(shown, "Caps raised by the overlay:")]
  expect_length(line, 1L)
  expect_match(line, "budget.max_usd = 1e+308", fixed = TRUE)
  # Switching a cap off in an overlay is still refused.
  expect_error(hr_config(overlay = list(budget.max_usd = Inf)), class = "hr_cap_off_refused")
})

test_that("an overlay that lowers a cap, or one the person overrides, raises none", {
  expect_identical(hr_config()$caps_raised, character(0))
  expect_identical(hr_config(overlay = list(budget.max_usd = 1))$caps_raised, character(0))
  expect_identical(hr_config(overlay = list(budget.max_usd = 3))$caps_raised, character(0))
  expect_false(any(startsWith(format(hr_config(overlay = list(budget.max_usd = 1))),
                              "Caps raised")))
  # The person's own value wins over the overlay, by name or through `caps`.
  mine <- hr_config(overlay = list(budget.max_usd = 50, budget.max_steps = 500),
                    budget.max_usd = 10, caps = list(steps = 200))
  expect_identical(mine$caps_raised, character(0))
  expect_identical(mine$values$budget.max_usd, 10)
  # A cap the person raises is theirs to raise.
  expect_identical(hr_config(budget.max_usd = 50)$caps_raised, character(0))
  one <- hr_config("automated", overlay = list(budget.max_tokens = 4e6, repair.rounds = 1L))
  expect_identical(one$caps_raised, "budget.max_tokens")
})

test_that("a registered profile laid on keeps the overlay's raised caps listed", {
  cfg <- hr_config(overlay = list(budget.max_steps = 400))
  hr_register_profile("fix3-raised", list(context.strategy = "clear_then_summary"),
                      objective = "cost", evidence = list(quality_loss = 0.01))
  on.exit(hr_unregister_profile("fix3-raised"), add = TRUE)
  out <- hr_config_profile_apply(cfg, "fix3-raised")
  expect_identical(out$caps_raised, "budget.max_steps")
})

test_that("tools.timeout_s has the command step's upper bound", {
  expect_warning(cfg <- hr_config("automated", tools.timeout_s = Inf),
                 "tools.timeout_s", class = "gr_clamped")
  expect_identical(cfg$values$tools.timeout_s, 86400)
  expect_no_warning(expect_identical(hr_config(tools.timeout_s = 86400)$values$tools.timeout_s,
                                     86400))
  expect_identical(hr_config()$values$tools.timeout_s, 300)
  # The value a run is handed is one the command step takes as it is.
  expect_no_warning(harnessr:::clamp_warn(cfg$values$tools.timeout_s, 1, 86400, "timeout",
                                          integer = FALSE))
})

test_that("the help of three settings says what the code does", {
  p <- harnessr:::config_schema()
  # The repeat guard warns once in a run, not once for each streak.
  expect_match(p[["guards.repeat_threshold"]]$help, "warned once in a run", fixed = TRUE)
  expect_no_match(p[["guards.repeat_threshold"]]$help, "twice")
  # report.html masks whatever safety.mask_secrets says.
  expect_match(p[["safety.mask_secrets"]]$help, "whatever this says", fixed = TRUE)
  # The token cap says it can end a run before compaction starts.
  expect_match(p[["budget.max_tokens"]]$help, "context.trigger_fraction", fixed = TRUE)
  expect_match(p[["context.max_tokens"]]$help, "budget.max_tokens", fixed = TRUE)
})

test_that("the defaults and their hash did not move", {
  v <- hr_config()$values
  expect_identical(v$budget.max_tokens, 2e6)
  expect_identical(v$loop.kind, "react_min")
  expect_identical(v$model.effort, "provider_default")
  # caps_raised is not hashed: its effect is in the values.
  a <- hr_config(overlay = list(budget.max_usd = 5))
  b <- hr_config(budget.max_usd = 5)
  expect_identical(hr_config_hash(a), hr_config_hash(b))
})

test_that("a run uses the registered strategy, loop and effort level its configuration names", {
  skip_if_no_agent()
  old <- harnessr:::hr_state$context_strategies
  on.exit(assign("context_strategies", old, envir = harnessr:::hr_state), add = TRUE)
  old_loops <- harnessr:::ag_state$loops
  on.exit(assign("loops", old_loops, envir = harnessr:::ag_state), add = TRUE)
  hr_register_model("fix3-reasoner", context_window = 200000L, max_output = 8000L,
                    reasoning = TRUE, effort_levels = c("low", "high", "ultra"))
  seen <- list()
  used <- 0L
  looped <- 0L
  cl <- hr_mock_client(function(messages, params) {
    seen[[length(seen) + 1L]] <<- params
    "Done."
  })
  hr_register("context_strategy", "fix3_counts", fn = function(messages, ctx) {
    used <<- used + 1L
    list(messages = messages, events = list())
  }, description = "Keeps everything.")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  cfg <- suppressWarnings(hr_config("automated", model.effort = "ultra",
                                    context.strategy = "fix3_counts"))
  suppressWarnings(ag_run(task, cl, cfg, model = "fix3-reasoner", run_dir = tempfile("ag-run-")))
  expect_identical(seen[[length(seen)]]$effort, "ultra")
  expect_gt(used, 0L)
  hr_register("loop", "fix3_loop", fn = function(state, ctx) {
    looped <<- looped + 1L
    state$status <- "submitted"
    state
  }, description = "Stops at once.")
  ag_run(task, cl, hr_config("automated", loop.kind = "fix3_loop"), model = "fix3-reasoner",
         run_dir = tempfile("ag-run-"))
  expect_identical(looped, 1L)
})
