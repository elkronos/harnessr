# test-params-who.R: who may set which setting. By default a model sets
# none. A person may allow it, for testing, for settings marked
# llm_within_bounds and inside bounds they give; safety, budget, acceptance
# and repair settings can never be marked, a model's overlay cannot touch a
# locked setting, and every change a model makes is logged.

test_that("no setting a model may never set is marked for a model", {
  p <- harnessr:::config_schema()
  marked <- names(p)[vapply(p, function(x) x$who %in% c("llm_within_bounds", "both"),
                            logical(1))]
  expect_true(length(marked) >= 1L)
  never <- c("safety.", "budget.", "verifier.", "repair.", "params.", "experiment.", "guards.")
  for (k in marked) expect_false(any(startsWith(k, never)), info = k)
})

test_that("model setting is off by default and locked against overlays", {
  cfg <- hr_config()
  expect_false(cfg$values$params.model_may_set)
  expect_identical(cfg$values$params.model_bounds, list())
  expect_error(hr_config(overlay = list(params.model_may_set = TRUE)),
               class = "hr_locked_setting")
  expect_error(hr_config(overlay = list(params.model_bounds = list(
    context.trigger_fraction = c(0.5, 0.9)))), class = "hr_locked_setting")
  # A person may turn it on, under any profile.
  on <- hr_config("automated", params.model_may_set = TRUE,
                  params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9)))
  expect_true(on$values$params.model_may_set)
})

test_that("bounds must name a marked setting and stay inside its range", {
  expect_error(hr_config(params.model_bounds = list(budget.max_usd = c(1, 2))),
               "may not set", class = "gr_bad_setting")
  expect_error(hr_config(params.model_bounds = list(context.trigger_fraction = c(0.05, 0.9))),
               class = "gr_bad_setting")
  expect_error(hr_config(params.model_bounds = list(context.trigger_fraction = c(0.9, 0.5))),
               class = "gr_bad_setting")
  expect_error(hr_config(params.model_bounds = list(context.trigger_fraction = "high")),
               class = "gr_bad_setting")
})

test_that("set_parameter is offered only when a person allowed it", {
  skip_if_no_agent()
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) {
    seen <<- vapply(params$tools %||% list(), function(t) t$name, "")
    "Done."
  })
  ag_toy_run(NULL, client = cl)
  expect_false("set_parameter" %in% seen)
  # Bounds alone do nothing while params.model_may_set is FALSE.
  ag_toy_run(NULL, client = cl, config = hr_config(
    "automated", params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9))))
  expect_false("set_parameter" %in% seen)
  ag_toy_run(NULL, client = cl, config = hr_config(
    "automated", params.model_may_set = TRUE,
    params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9))))
  expect_true("set_parameter" %in% seen)
  expect_error(ag_toy_run(NULL, client = cl,
                          config = hr_config("automated", tools.extra = "set_parameter")),
               class = "gr_bad_setting")
})

test_that("a model's change outside its bounds is refused, inside is logged", {
  skip_if_no_agent()
  cfg <- hr_config("automated", params.model_may_set = TRUE,
                   params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9)))
  script <- list(
    ag_turn(ag_tc("p1", "set_parameter", setting = "context.trigger_fraction", value = 0.95,
                  reason = "more room")),
    ag_turn(ag_tc("p2", "set_parameter", setting = "context.trigger_fraction", value = 0.8,
                  reason = "the task reads many files")),
    ag_turn(ag_tc("p3", "set_parameter", setting = "budget.max_usd", value = 100,
                  reason = "more money")),
    "Done.")
  res <- ag_toy_run(script, config = cfg)
  ev <- hr_trace_events(res$trace)
  tools <- ev$detail[grepl("^event=tool;", ev$detail)]
  expect_identical(regmatches(tools, regexpr("status=[a-z_]+", tools)),
                   c("status=out_of_bounds", "status=ok", "status=bad_args"))
  d <- hr_decisions(res$trace)
  row <- d[d$point == "parameter", ]
  expect_identical(nrow(row), 1L)
  expect_identical(row$config_key, "context.trigger_fraction")
  expect_identical(row$actor, "model")
  expect_identical(row$reason, "the task reads many files")
  expect_match(row$choice, "from 0.7 to 0.8", fixed = TRUE)
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))
  expect_true(meta$model_may_set)
})
