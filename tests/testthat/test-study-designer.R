# test-study-designer.R: the model proposes, the code sizes and prices the
# study. Offline: every reply is scripted.

design_client <- function(new = list(prompt = "short"), reference = list(prompt = "long"),
                          margin = 0.1) {
  hr_mock_client(function(messages, params) {
    jsonlite::toJSON(list(hypothesis = "A short prompt passes as often.",
                          new = list(name = "short", settings = new),
                          reference = list(name = "long", settings = reference),
                          margin = margin, rationale = "Cost."), auto_unbox = TRUE)
  })
}
opts <- list(prompt = list("short", "long"), effort = list("low", "high"))

test_that("the code sizes the study from the margin and the flip rate", {
  d <- hr_design_study(design_client(), "Is a short prompt enough?", opts, p_disc = 0.15,
                       tasks_available = 500, run_usd = 0.2, max_usd = 200)
  expect_s3_class(d, "hr_study_design")
  need <- hr_n_needed(0.1, p_disc = 0.15)
  expect_identical(d$n_tasks, as.integer(ceiling(need$n_items)))
  expect_identical(d$runs, d$n_tasks * 2L)
  expect_equal(d$cost_usd, d$runs * 0.2)
  expect_true(d$runnable)
  expect_output(print(d), "Runnable once a person approves it")
})

test_that("a design over budget, or needing more tasks than exist, is not runnable", {
  d <- hr_design_study(design_client(margin = 0.02), "Q?", opts, p_disc = 0.3,
                       tasks_available = 100, run_usd = 1, max_usd = 10)
  expect_false(d$runnable)
  expect_true(any(grepl("held-out tasks", d$why)))
  expect_true(any(grepl("over the budget", d$why)))
  # The budget is the caller's: the model's reply cannot raise it.
  expect_identical(d$max_usd, 10)
})

test_that("a design outside the allowed settings is refused", {
  expect_error(hr_design_study(design_client(new = list(model = "big")), "Q?", opts,
                               p_disc = 0.15, tasks_available = 500, run_usd = 0.2, max_usd = 200),
               "may not", class = "hr_design_failed")
  expect_error(hr_design_study(design_client(new = list(prompt = "medium")), "Q?", opts,
                               p_disc = 0.15, tasks_available = 500, run_usd = 0.2, max_usd = 200),
               class = "hr_design_failed")
  expect_error(hr_design_study(design_client(new = list(prompt = "long")), "Q?", opts,
                               p_disc = 0.15, tasks_available = 500, run_usd = 0.2, max_usd = 200),
               "the same", class = "hr_design_failed")
  odd <- hr_design_study(design_client(margin = 3), "Q?", opts, p_disc = 0.15,
                         tasks_available = 5000, run_usd = 0.01, max_usd = 200)
  expect_identical(odd$margin, 0.05)
  expect_error(hr_design_study(design_client(), "Q?", opts, p_disc = 1, tasks_available = 5,
                               run_usd = 1, max_usd = 1), class = "gr_bad_setting")
})

test_that("with a base configuration a design can be run as it is", {
  client <- design_client(new = list(context.strategy = "clear_then_summary"),
                          reference = list(context.strategy = "clear_tool_outputs"))
  st <- list(context.strategy = list("clear_tool_outputs", "clear_then_summary"))
  design <- function(max_usd = 5, ...) {
    hr_design_study(client, "Q?", st, p_disc = 0.05, tasks_available = 500, run_usd = 0.01,
                    max_usd = max_usd, search_tasks = "s1", ...)
  }
  rule <- hr_signoff_rule("no-worse", by = "A. Person", max_margin = 0.1)
  base <- hr_config("laptop", budget.max_steps = 7)
  d <- design(base = base, signoff_rule = rule)
  sp <- d$spec
  expect_identical(names(sp$experiment$arms), c("short", "long"))
  # Both arms keep what the base set, and the budget is the caller's.
  expect_equal(sp$experiment$arms$short$values$budget.max_steps, 7)
  expect_identical(sp$experiment$arms$long$values, base$values)
  expect_identical(sp$experiment$max_usd, 5)
  expect_identical(names(sp$proposal$change), "context.strategy")

  tasks <- stats::setNames(lapply(seq_len(sp$n_tasks), function(i) list(q = i)),
                           paste0("h", seq_len(sp$n_tasks)))
  ex <- do.call(hr_experiment, c(sp$experiment, list(
    tasks = tasks, dir = withr::local_tempdir(),
    runner = function(arm, task, seed, run_dir) {
      short <- identical(arm$values$context.strategy, "clear_then_summary")
      list(correct = TRUE, status = "passed", spent_usd = if (short) 0.001 else 0.002)
    })))
  g <- hr_gate(sp$proposal, ex, arms = sp$experiment$arms)
  expect_identical(hr_signoff(g, rule = rule)$decided_by, "rule")

  # Over the budget there is nothing to run, and without a base no spec.
  over <- design(base = base, max_usd = 0.01)
  expect_false(over$runnable)
  expect_null(over$spec)
  expect_error(design(), "need `base`", class = "gr_bad_setting")
  expect_error(hr_design_study(client, "Q?", list(prompt = list("a", "b")), p_disc = 0.05,
                               tasks_available = 500, run_usd = 0.01, max_usd = 5, base = base),
               "hr_config", class = "gr_bad_setting")
})

test_that("what a sign-off rule cannot sign is found before the request, or is a reason not to run", {
  asked <- 0L
  study <- function(st, margin = 0.1, hypothesis = "Fewer kept turns pass as often.",
                    search_tasks = "s1", rule = hr_signoff_rule("r", by = "A. Person", max_margin = 0.05)) {
    client <- hr_mock_client(function(messages, params) {
      asked <<- asked + 1L
      jsonlite::toJSON(list(hypothesis = hypothesis,
                            new = list(name = "few", settings = lapply(st, `[[`, 1L)),
                            reference = list(name = "many", settings = lapply(st, `[[`, 2L)),
                            margin = margin, rationale = "Cost."), auto_unbox = TRUE)
    })
    hr_design_study(client, "Q?", st, p_disc = 0.15, tasks_available = 5000, run_usd = 0.1,
                    max_usd = 1000, base = hr_config(), search_tasks = search_tasks,
                    signoff_rule = rule)
  }
  keep <- list(context.keep_recent = list(2, 3))
  expect_error(study(keep, search_tasks = character(0)), "search_tasks", class = "gr_bad_setting")
  expect_error(study(keep, search_tasks = NA_character_), "search_tasks", class = "gr_bad_setting")
  expect_error(study(list(repair.rounds = list(2, 3))), "may not change repair.rounds",
               class = "gr_bad_setting")
  # A value the configuration refuses, without a rule too.
  expect_error(study(list(budget.max_steps = list(10, 2.5)), rule = NULL), "whole number",
               class = "gr_bad_setting")
  expect_identical(asked, 0L)
  # The model's margin and hypothesis are known only after it.
  wide <- study(keep)
  expect_identical(asked, 1L)
  expect_false(wide$runnable)
  expect_null(wide$spec)
  expect_match(wide$why, "its margin of 0.1 is wider than the 0.05 the sign-off rule allows", fixed = TRUE)
  mute <- study(keep, margin = 0.05, hypothesis = "")
  expect_false(mute$runnable)
  expect_identical(mute$why, "it states no hypothesis")
  fine <- study(keep, margin = 0.05)
  expect_true(fine$runnable)
  expect_s3_class(fine$spec$proposal, "hr_proposal")
  # A setting a rule may not sign can still be studied for a person to sign.
  expect_true(study(list(repair.rounds = list(2, 3)), search_tasks = character(0), rule = NULL)$runnable)
})

test_that("a setting given twice to a study design is refused before the request", {
  asked <- 0
  arm <- '{"name": "%s", "settings": {%s}}'
  client <- function(new) hr_mock_client(function(messages, params) {
    asked <<- asked + 1
    sprintf('{"hypothesis": "h", "new": %s, "reference": %s, "margin": 0.1, "rationale": "r"}',
            sprintf(arm, "a", new), sprintf(arm, "b", '"prompt": "short"'))
  })
  design <- function(settings, new = '"prompt": "long"') {
    hr_design_study(client(new), "g", settings = settings, p_disc = 0.15, tasks_available = 300,
                    run_usd = 0.2, max_usd = 100)
  }
  expect_error(design(list(prompt = "short", prompt = "long")), "'prompt'", class = "gr_bad_setting")
  expect_identical(asked, 0)
  # The model's own arm may not give one twice either.
  both <- list(prompt = list("short", "long"))
  expect_error(design(both, '"prompt": "long", "prompt": "short"'), "'prompt'",
               class = "hr_design_failed")
  expect_identical(design(both)$new$settings, list(prompt = "long"))
})
