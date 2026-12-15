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
