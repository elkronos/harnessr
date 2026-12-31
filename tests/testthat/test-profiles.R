# test-profiles.R: measured profiles chosen by objective, and the rules
# controller. The reference (objective "quality") uses none; a profile is
# used only when its measured quality loss is within the tolerance; the
# most specific profile wins; a setting a person gave stays; caps and
# safety are never part of a profile; the choice is logged and hashed.

local_profile <- function(name, ..., env = parent.frame()) {
  hr_register_profile(name, ...)
  withr::defer(hr_unregister_profile(name), envir = env)
}

test_that("a profile may not trade caps, safety or acceptance", {
  for (k in c("budget.max_usd", "safety.network", "verifier.baseline", "params.model_may_set",
              "repair.rounds")) {
    v <- stats::setNames(list(1), k)
    expect_error(hr_register_profile("bad", v, objective = "cost"), class = "gr_bad_setting",
                 info = k)
  }
  expect_error(hr_register_profile("bad", list(context.strategy = "nope"), objective = "cost"),
               class = "gr_bad_setting")
  expect_error(hr_register_profile("bad", list(context.strategy = "none"), objective = "cost",
                                   evidence = list(quality_loss = 2)), class = "gr_bad_setting")
})

test_that("the choice goes by objective, tolerance and specificity", {
  local_profile("any-cost", list(context.strategy = "clear_then_summary"), objective = "cost",
                evidence = list(quality_loss = 0.01))
  local_profile("m-cost", list(tools.output_tokens = 1000L), model = "m1", objective = "cost",
                evidence = list(quality_loss = 0.015))
  local_profile("m-bug-cost", list(tools.output_tokens = 800L), model = "m1",
                task_family = "bugfix", objective = "cost", evidence = list(quality_loss = 0.05))
  local_profile("unmeasured", list(tools.output_tokens = 500L), objective = "speed")
  expect_null(hr_profile_choose("m1", "bugfix", "quality", 1))
  expect_identical(hr_profile_choose("m1", "bugfix", "cost", 0.1), "m-bug-cost")
  # Outside the tolerance the more specific one is passed over.
  expect_identical(hr_profile_choose("m1", "bugfix", "cost", 0.02), "m-cost")
  expect_identical(hr_profile_choose("m2", "bugfix", "cost", 0.02), "any-cost")
  expect_null(hr_profile_choose("m2", NULL, "cost", 0.001))
  # A profile with no measured loss is never chosen.
  expect_null(hr_profile_choose("m1", NULL, "speed", 1))
  expect_identical(nrow(hr_profiles()[hr_profiles()$name %in%
                                        c("any-cost", "m-cost", "m-bug-cost", "unmeasured"), ]), 4L)
})

test_that("a profile lies under the settings a person gave, and is hashed", {
  local_profile("p", list(context.strategy = "clear_then_summary", tools.output_tokens = 900L),
                objective = "cost", evidence = list(quality_loss = 0))
  cfg <- hr_config("automated", tools.output_tokens = 3000L, caps = list(usd = 1))
  out <- hr_config_profile_apply(cfg, "p")
  expect_identical(out$values$context.strategy, "clear_then_summary")
  expect_identical(out$values$tools.output_tokens, 3000L)
  expect_identical(out$values$budget.max_usd, 1)
  expect_identical(out$applied_profile, "p")
  expect_false(identical(hr_config_hash(out), hr_config_hash(cfg)))
  expect_error(hr_config_profile_apply(cfg, "missing"), class = "gr_bad_setting")
})

test_that("a run uses the profile its objective or rules choose, and logs it", {
  skip_if_no_agent()
  local_profile("toy-cost", list(tools.output_tokens = 900L), task_family = "toyfix",
                objective = "cost", evidence = list(quality_loss = 0))
  local_profile("toy-big", list(tools.output_tokens = 1500L), objective = "speed",
                evidence = list(quality_loss = 0))
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy",
                  family = "toyfix", size = "large")
  run <- function(cfg) {
    ag_run(task, hr_script_client(ag_fix_script()), cfg, model = "mock-model",
           run_dir = tempfile("ag-run-"))
  }
  ref <- run(hr_config("automated"))
  expect_false("profile" %in% hr_decisions(ref$trace)$point)
  res <- run(hr_config("automated", objective.goal = "cost"))
  d <- hr_decisions(res$trace)
  expect_identical(d$choice[d$point == "profile"], "toy-cost")
  expect_identical(d$config_key[d$point == "profile"], "objective.goal")
  expect_false(identical(res$config_hash, ref$config_hash))
  # Rules win over the objective when one matches: family and size first.
  rules <- run(hr_config("automated", objective.goal = "cost", controller.mode = "rules",
                         controller.rules = list("toyfix:large" = "toy-big", "*" = "toy-cost")))
  d <- hr_decisions(rules$trace)
  expect_identical(d$choice[d$point == "profile"], "toy-big")
  expect_identical(d$config_key[d$point == "profile"], "controller.rules")
  meta <- jsonlite::fromJSON(file.path(rules$run_dir, "run.json"))
  expect_identical(meta$profile_chosen, "toy-big")
})

test_that("the price check uses the actor after applying the selected profile", {
  models <- hr_models()
  priced <- models$id[which(models$kind == "chat" & is.finite(models$input_usd_per_1m) &
                             is.finite(models$output_usd_per_1m))[1L]]
  unpriced <- "fixture-unpriced-actor"
  expect_false(harnessr:::ag_model_unpriced(priced))
  expect_true(harnessr:::ag_model_unpriced(unpriced))
  local_profile("unpriced-fixture", list(model.actor = unpriced), objective = "cost")
  local_profile("priced-fixture", list(model.actor = priced), objective = "cost")
  # This client has no transport. The occupied folder stops a run just
  # past preflight, before sandbox creation or a model request.
  path <- withr::local_tempdir()
  writeLines("reserved", file.path(path, "sentinel"))
  task <- ag_task(path, "Check the selected actor.")
  run <- function(client_model, profile = "unpriced-fixture", explicit = NULL, ...) {
    client <- structure(list(model = client_model), class = "gr_client")
    cfg <- hr_config("automated", controller.mode = "rules", controller.rules = list("*" = profile), ...)
    ag_run(task, client, cfg, model = explicit, run_dir = path)
  }
  expect_error(run(priced), "no registered price", class = "ag_unsafe")
  expect_error(run(unpriced, "priced-fixture"), "not empty", class = "gr_bad_setting")
  expect_error(run(unpriced, explicit = priced), "not empty", class = "gr_bad_setting")
  expect_error(run(unpriced, model.actor = priced), "not empty", class = "gr_bad_setting")
  expect_error(run(priced, "priced-fixture", explicit = unpriced), class = "ag_unsafe")
  expect_identical(list.files(path), "sentinel")
})

test_that("a profile's quality loss and source are read by exact name", {
  withr::defer(hr_unregister_profile("only-upper"))
  add <- function(evidence) {
    hr_register_profile("only-upper", list(context.strategy = "clear_then_summary"),
                        objective = "cost", evidence = evidence)
  }
  add(list(quality_loss_upper = 0.01, source_note = "n"))
  p <- hr_profiles()
  p <- p[p$name == "only-upper", ]
  expect_true(is.na(p$quality_loss) && is.na(p$source))
  expect_null(hr_profile_choose("no-such-model", "no-such-family", "cost", 0.02))
  expect_identical(add(list(quality_loss_note = "not measured")), "only-upper")
})

test_that("a chosen profile keeps what a lowered configuration may hold back for closing requests", {
  local_profile("slim", list(tools.output_tokens = 900L), objective = "cost", evidence = list(quality_loss = 0))
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 0.5, reserve_calls = 2)
  st <- list2env(list(started = Sys.time(), runs = list(), used = list(usd = 0.1, steps = 0, calls = 1, tokens = 0),
                      config = hr_config("automated", budget.max_usd = 1.2, budget.max_calls = 10)))
  share <- harnessr:::ag_swarm_share(st, 3)
  chosen <- hr_config_profile_apply(share, "slim")
  expect_identical(chosen$values$tools.output_tokens, 900L)
  expect_equal(hr_config_governor(chosen), hr_config_governor(share))
  expect_equal(hr_config_governor(chosen)$reserve_usd, 0.5 / 3)
  # A configuration nobody lowered has nothing to keep.
  expect_null(hr_config_profile_apply(hr_config("automated"), "slim")[["reserve"]])
})

test_that("a profile's evidence given twice is refused", {
  expect_error(hr_register_profile("twice", list(model.effort = "low"),
                                   evidence = list(quality_loss = 0.01, quality_loss = 0.5)),
               "'quality_loss'", class = "gr_bad_setting")
})
