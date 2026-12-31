# test-config.R: hr_config(), its profiles, hash, diff and print.

test_that("a configuration resolves every setting with its defaults", {
  cfg <- hr_config()
  expect_s3_class(cfg, "hr_config")
  expect_identical(cfg$profile, "laptop")
  expect_false(cfg$automated)
  expect_identical(cfg$values$budget.max_usd, 3)
  expect_identical(cfg$values$repair.rounds, 3L)
  expect_identical(cfg$values$context.strategy, "clear_tool_outputs")
  expect_identical(cfg$values$safety.mask_secrets, TRUE)
  expect_length(cfg$caps_off, 0L)
})

test_that("the hash is stable across the order settings are given in", {
  a <- hr_config(budget.max_usd = 1, repair.rounds = 2L)
  b <- hr_config(repair.rounds = 2L, budget.max_usd = 1)
  expect_identical(hr_config_hash(a), hr_config_hash(b))
  expect_match(hr_config_hash(a), "^[0-9a-f]{64}$")
  expect_false(identical(hr_config_hash(a), hr_config_hash(hr_config())))
  # Switching a cap off changes the hash too.
  expect_false(identical(hr_config_hash(hr_config(budget.max_steps = Inf)),
                         hr_config_hash(hr_config())))
})

test_that("invalid values give classed errors naming the setting", {
  expect_error(hr_config(budget.max_usdd = 1), class = "hr_unknown_param")
  expect_error(hr_config(context.strategy = "forget_all"), "context.strategy",
               class = "gr_bad_setting")
  expect_error(hr_config(safety.network = "yes"), "safety.network", class = "gr_bad_setting")
  expect_error(hr_config(profile = "cloud"), class = "gr_bad_setting")
  expect_error(hr_config("laptop", 3), class = "gr_bad_setting")
  expect_error(hr_config(overlay = "x"), class = "gr_bad_setting")
})

test_that("caps are on by default and Inf switches one off, which is reported", {
  cfg <- hr_config("automated", budget.max_steps = Inf, budget.max_usd = Inf)
  expect_identical(cfg$caps_off, c("budget.max_steps", "budget.max_usd"))
  expect_true(any(grepl("Caps switched off: budget.max_steps, budget.max_usd",
                        format(cfg), fixed = TRUE)))
})

test_that("an automated profile refuses a looser safety setting, a laptop one allows it", {
  expect_error(hr_config("automated", safety.network = TRUE), class = "hr_loosened")
  expect_error(hr_config("scale", safety.mask_secrets = FALSE), class = "hr_loosened")
  expect_error(hr_config("automated", safety.apply_patch = TRUE), class = "hr_loosened")
  expect_true(hr_config("laptop", safety.network = TRUE)$values$safety.network)
  # Tightening is always allowed.
  expect_identical(hr_config("automated", safety.max_denials = 2L)$values$safety.max_denials, 2L)
})

test_that("profiles and overlays layer under your own settings", {
  expect_identical(hr_config_profile("laptop"), list())
  expect_identical(hr_config("scale")$values$safety.sandbox, "container")
  cfg <- hr_config("scale", overlay = list(repair.rounds = 1L, tools.timeout_s = 100),
                   tools.timeout_s = 200)
  expect_identical(cfg$values$repair.rounds, 1L)
  expect_identical(cfg$values$tools.timeout_s, 200)
  # The secret guard is on by default now, so no profile sets it.
  expect_setequal(cfg$set, c("tools.timeout_s", "safety.sandbox", "repair.rounds"))
})

test_that("diff lists only the settings that differ", {
  d <- hr_config_diff(hr_config(), hr_config(budget.max_usd = 1))
  expect_identical(d$setting, "budget.max_usd")
  expect_identical(c(d$a, d$b), c("3", "1"))
  expect_identical(nrow(hr_config_diff(hr_config(), hr_config())), 0L)
  expect_error(hr_config_diff(hr_config(), list()), class = "gr_bad_setting")
})

test_that("the print groups the guesses apart and every setting has evidence", {
  out <- format(hr_config())
  expect_true("Settings that are guesses, to calibrate:" %in% out)
  guesses <- out[seq(which(out == "Settings that are guesses, to calibrate:") + 1L, length(out))]
  expect_true(any(grepl("budget.max_usd", guesses, fixed = TRUE)))
  tab <- harnessr:::config_table(hr_config())
  expect_false(anyNA(tab$basis))
  expect_true(all(tab$basis %in% c("tested", "practice", "inferred", "guess")))
  expect_output(print(hr_config()), "hr_config 0.3")
})

test_that("a configuration wins over hr_options for its run and puts them back", {
  old <- hr_options("mask_secrets")
  on.exit(hr_options(mask_secrets = old), add = TRUE)
  hr_options(mask_secrets = FALSE)
  skip_if_no_agent()
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) {
    seen <<- hr_options("mask_secrets")
    "Done."
  })
  ag_toy_run(NULL, client = cl, config = hr_config("laptop"))
  expect_true(seen)
  expect_false(hr_options("mask_secrets"))
})

test_that("safety.auto_approve is renamed safety.unattended, which only tightens", {
  expect_warning(cfg <- hr_config("laptop", safety.auto_approve = TRUE),
                 class = "hr_setting_renamed")
  expect_true(cfg$values[["safety.unattended"]])
  expect_null(cfg$values[["safety.auto_approve"]])
  expect_false(hr_config("laptop")$values[["safety.unattended"]])
  # TRUE is the stricter value: an automated run may set it.
  expect_true(hr_config("automated", safety.unattended = TRUE)$values[["safety.unattended"]])
})

test_that("settings that nothing read are gone, and the loop's fixed values are settings", {
  for (k in c("loop.planner", "memory.experience", "experiment.workers")) {
    expect_error(do.call(hr_config, c(list("laptop"), stats::setNames(list(TRUE), k))))
  }
  expect_error(hr_config("laptop", safety.sandbox = "seatbelt"), class = "gr_bad_setting")
  v <- hr_config("laptop")$values
  expect_identical(v[["guards.max_continuations"]], 2L)
  expect_true(v[["guards.empty_patch"]])
  expect_identical(v[["tools.search_max_hits"]], 100L)
})

test_that("caps = sets several caps at once, and \"off\" switches them all off", {
  cfg <- hr_config("laptop", caps = list(usd = 1, minutes = 10, tokens = 5e5))
  expect_identical(cfg$values$budget.max_usd, 1)
  expect_identical(cfg$values$budget.max_wall_clock_s, 600)
  expect_identical(cfg$values$budget.max_tokens, 5e5)
  expect_identical(cfg$caps_off, character(0))
  off <- hr_config("automated", caps = "off")
  expect_setequal(off$caps_off, c("budget.max_steps", "budget.max_usd",
                                  "budget.max_wall_clock_s", "budget.max_calls",
                                  "budget.max_tokens"))
  expect_output(print(off), "Caps switched off")
  expect_identical(hr_config(caps = list(steps = "off"))$caps_off, "budget.max_steps")
  expect_error(hr_config(caps = list(dollars = 1)), class = "gr_bad_setting")
  expect_error(hr_config(caps = list(usd = "lots")), class = "gr_bad_setting")
  expect_error(hr_config(caps = list(usd = 1), budget.max_usd = 2), class = "gr_bad_setting")
})

test_that("the token cap is on by default and reaches the governor", {
  cfg <- hr_config()
  expect_identical(cfg$values$budget.max_tokens, 2e6)
  expect_equal(hr_config_governor(cfg)$max_tokens_total, 2e6)
  expect_null(hr_config_governor(hr_config(caps = list(tokens = Inf)))$max_tokens_total)
})

test_that("context.max_tokens takes \"window\", and the trigger stays in 0.5 to 0.95", {
  w <- hr_config(context.max_tokens = "window")
  expect_identical(w$values$context.max_tokens, Inf)
  expect_identical(hr_config_hash(w), hr_config_hash(hr_config(context.max_tokens = Inf)))
  expect_error(hr_config(context.max_tokens = "lots"), class = "gr_bad_setting")
  expect_warning(small <- hr_config(context.max_tokens = 100), class = "hr_param_clamped")
  expect_identical(small$values$context.max_tokens, 4000)
  expect_warning(low <- hr_config(context.trigger_fraction = 0.3), class = "hr_param_clamped")
  expect_identical(low$values$context.trigger_fraction, 0.5)
  expect_warning(high <- hr_config(context.trigger_fraction = 0.99), class = "hr_param_clamped")
  expect_identical(high$values$context.trigger_fraction, 0.95)
  expect_identical(hr_config(context.trigger_fraction = 0.9)$values$context.trigger_fraction, 0.9)
})

test_that("an automated configuration hashes apart from the same values by hand", {
  a <- hr_config("automated")
  l <- hr_config("laptop")
  expect_identical(a$values, l$values)
  expect_false(identical(hr_config_hash(a), hr_config_hash(l)))
})

test_that("a printed configuration lists the carded modules its settings switch on", {
  line <- function(cfg) grep("^Modules on: ", format(cfg), value = TRUE)
  base <- line(hr_config("laptop"))
  expect_length(base, 1L)
  expect_match(base, "tests (verifier)", fixed = TRUE)
  expect_match(base, "clear_tool_outputs (context_strategy)", fixed = TRUE)
  expect_match(base, "bash, create, edit, run_tests, search, view (tool)", fixed = TRUE)
  expect_match(base, "react_min (loop)", fixed = TRUE)
  # Whatever switched it: a tool set, a strategy by name, a list that is not empty.
  other <- line(hr_config("laptop", tools.catalog = "bash_only", context.strategy = "none",
                          knowledge.sources = "docs"))
  expect_match(other, "none (context_strategy)", fixed = TRUE)
  expect_match(other, "bash, read_knowledge, search_knowledge (tool)", fixed = TRUE)
  expect_false(grepl("clear_tool_outputs|view|edit", other))
  # A tool that needs a second setting is listed only when both are set.
  expect_false(grepl("set_parameter", line(hr_config("laptop", params.model_may_set = TRUE)),
                     fixed = TRUE))
  both <- hr_config("laptop", params.model_may_set = TRUE,
                    params.model_bounds = list(context.trigger_fraction = c(0.5, 0.9)))
  expect_match(line(both), "set_parameter", fixed = TRUE)
  expect_false(grepl("knowledge", line(hr_config("laptop", knowledge.sources = "")), fixed = TRUE))
  # A module with no switch is never listed.
  expect_false(grepl("entailment|quote", base))
  expect_output(print(hr_config("laptop")), "Modules on: ")
})

test_that("configurations with different hashes always show a difference", {
  a <- hr_config("laptop")
  b <- do.call(hr_config, c(list("laptop"), hr_config("automated")$values))
  auto <- hr_config("automated")
  expect_false(identical(hr_config_hash(b), hr_config_hash(auto)))
  expect_true("automated" %in% hr_config_diff(b, auto)$setting)
  local_registries()
  hr_register_profile("p1", list(context.trigger_fraction = 0.6), objective = "cost")
  p <- hr_config_profile_apply(a, "p1")
  same <- hr_config("laptop", context.trigger_fraction = 0.6)
  d <- hr_config_diff(same, p)
  expect_identical(d$setting, "applied_profile")
  expect_identical(d$b, "p1")
})

test_that("a count cap that is not whole is refused by the configuration", {
  for (nm in c("budget.max_steps", "budget.max_calls", "budget.max_tokens")) {
    expect_error(do.call(hr_config, stats::setNames(list(5.5), nm)), "whole number",
                 class = "gr_bad_setting")
  }
  expect_error(hr_config(caps = list(steps = 5.5)), class = "gr_bad_setting")
})

test_that("a stop at the token cap names its setting", {
  tr <- hr_trace(governor = hr_governor(max_tokens_total = 1))
  hr_call(hr_mock_client("x"), "a prompt of some words", trace = tr)
  expect_true("budget.max_tokens" %in% hr_decisions(tr)$config_key)
})

test_that("names on a setting's vector do not stop it being hashed or printed", {
  same <- function(a, b) {
    expect_identical(a$values, b$values)
    expect_identical(hr_config_hash(a), hr_config_hash(b))
    expect_output(print(a), "hr_config|profile")
  }
  same(hr_config(controller.rules = c("*" = "p", x = "q")),
       hr_config(controller.rules = list("*" = "p", x = "q")))
  same(hr_config(tools.omit = c(first = "run_r")), hr_config(tools.omit = "run_r"))
  same(hr_config(prompts.set = c(a = "2026-12")), hr_config(prompts.set = "2026-12"))
  same(hr_config(budget.max_usd = c(a = 1)), hr_config(budget.max_usd = 1))
  same(hr_config(overlay = list(controller.rules = c("*" = "p"))),
       hr_config(overlay = list(controller.rules = list("*" = "p"))))
  expect_error(hr_config(controller.rules = c("p", x = "q")), "controller.rules",
               class = "gr_bad_setting")
})

test_that("diff tells two values apart that would print alike", {
  d <- hr_config_diff(hr_config(budget.max_usd = 1), hr_config(budget.max_usd = 1.00000001))
  expect_identical(c(d$a, d$b), c("1", "1.00000001"))
  d <- hr_config_diff(hr_config(controller.rules = list(docs = "p1")),
                      hr_config(controller.rules = list(feature = "p1")))
  expect_identical(c(d$a, d$b), c("docs=p1", "feature=p1"))
})

test_that("a setting given twice is refused, by name, in an overlay and under its old name", {
  expect_error(hr_config("automated", budget.max_usd = 5, budget.max_usd = 0.5),
               "budget.max_usd", class = "gr_bad_setting")
  expect_error(hr_config("automated", overlay = list(budget.max_usd = 3, budget.max_usd = 0.5)),
               "budget.max_usd", class = "gr_bad_setting")
  expect_error(suppressWarnings(hr_config(safety.auto_approve = FALSE, safety.unattended = TRUE)),
               "safety.unattended", class = "gr_bad_setting")
  # The same setting in two layers is no repeat: yours wins.
  cfg <- hr_config("automated", budget.max_usd = 0.5, overlay = list(budget.max_usd = 0.7))
  expect_identical(cfg$values$budget.max_usd, 0.5)
})

test_that("a map setting that names an entry twice is refused", {
  loose <- list(context.trigger_fraction = c(0.5, 0.9), context.trigger_fraction = c(0.5, 0.6))
  expect_error(hr_config("automated", params.model_bounds = loose), "context.trigger_fraction",
               class = "gr_bad_setting")
  expect_error(hr_config("automated", controller.rules = list(a = "p1", a = "p2")), "'a'",
               class = "gr_bad_setting")
  expect_error(hr_config("automated", controller.rules = c(a = "p1", a = "p2")), "'a'",
               class = "gr_bad_setting")
  expect_error(hr_config("automated", overlay = list(controller.rules = list(a = "p", a = "p"))),
               "'a'", class = "gr_bad_setting")
  # One value under two names is no repeat.
  expect_identical(hr_config(controller.rules = list(a = "p", b = "p"))$values$controller.rules,
                   list(a = "p", b = "p"))
})

test_that("a map setting is shown with the names of its entries", {
  a <- hr_config(controller.rules = list(bugfix = "p1"))
  b <- hr_config(controller.rules = list(feature = "p1", "*" = "p2"))
  d <- hr_config_diff(a, b)
  expect_identical(c(d$setting, d$a, d$b), c("controller.rules", "bugfix=p1", "feature=p1, *=p2"))
  expect_match(paste(format(a), collapse = "\n"), "controller.rules +bugfix=p1 ")
})

test_that("a configuration's values are shown in plain digits, and an experiment keeps their saved text", {
  shown <- function(x) paste(utils::capture.output(print(x)), collapse = "\n")
  few <- hr_config("automated", budget.max_usd = 0.00005)
  many <- hr_config("automated", budget.max_usd = 1e5)
  expect_match(shown(few), "budget.max_usd +0.00005 ")
  expect_match(shown(many), "budget.max_usd +100000 ")
  expect_match(shown(many), "budget.max_tokens +[0-9]+ ")
  d <- hr_config_diff(few, many)
  expect_identical(c(d$a, d$b), c("0.00005", "100000"))
  raised <- hr_config("automated", overlay = list(budget.max_usd = 1e5))
  expect_match(shown(raised), "Caps raised by the overlay: budget.max_usd = 100000", fixed = TRUE)
  # Two values that read alike are still told apart, in plain digits.
  d <- hr_config_diff(hr_config(budget.max_usd = 0.00001), hr_config(budget.max_usd = 0.0000100000001))
  expect_identical(c(d$a, d$b), c("0.00001", "0.0000100000001"))
  # The session's own number options are left as they were.
  withr::local_options(scipen = -3)
  expect_match(shown(many), "budget.max_usd +100000 ")
  expect_identical(getOption("scipen"), -3)
  # Nor does a decimal comma split a number in two.
  withr::with_options(list(OutDec = ","), {
    comma <- hr_config("automated", budget.max_usd = 0.000015)
    expect_match(shown(comma), "budget.max_usd +0.000015 ")
    expect_identical(hr_config_diff(comma, many)$a, "0.000015")
    expect_warning(hr_config(budget.max_usd = -0.000015), "`budget.max_usd` -0.000015 is", fixed = TRUE)
  })
  # What a refused value is said to be.
  expect_error(hr_config("automated", budget.max_calls = 0.00005 + 1), "got 1.00005", fixed = TRUE)
  expect_warning(hr_config(budget.max_usd = -0.00005), "`budget.max_usd` -0.00005 is outside", fixed = TRUE)
  # experiment.json holds the text it always held.
  withr::local_options(scipen = 0)
  saved <- harnessr:::exp_setup(list(a = many), function(arm, task, seed) NULL, NULL, NULL, 1L, character(0))
  expect_identical(saved$arm_settings$a$budget.max_usd, "1e+05")
})
