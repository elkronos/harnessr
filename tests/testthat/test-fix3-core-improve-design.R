# test-fix3-core-improve-design.R: what makes a design runnable. Offline:
# every reply is scripted.

fix3_design <- function(new = "short", reference = "long", margin = 0.1, p_disc = 0.15,
                        tasks_available = 1e6, max_usd = 1e6, ...) {
  client <- hr_mock_client(function(messages, params) {
    jsonlite::toJSON(list(hypothesis = "A short prompt passes as often.",
                          new = list(name = new, settings = list(prompt = "short")),
                          reference = list(name = reference, settings = list(prompt = "long")),
                          margin = margin, rationale = "Cost."), auto_unbox = TRUE, digits = NA)
  })
  hr_design_study(client, "Is a short prompt enough?", list(prompt = list("short", "long")),
                  p_disc = p_disc, tasks_available = tasks_available, run_usd = 0.2,
                  max_usd = max_usd, ...)
}

test_that("a design is never smaller than the gate needs for its margin", {
  d <- fix3_design(margin = 0.2, p_disc = 0.05)
  expect_identical(d$n_formula, 12L)
  expect_identical(d$n_floor, 17L)
  expect_gte(d$n_tasks, d$n_floor)
  expect_true(d$runnable)
  # Run as designed, with the arms tied on every task: the gate's interval
  # is inside the margin.
  p <- hr_propose(d$new$name, hr_contrast(d$new$name, d$reference$name, margin = d$margin),
                  change = d$new$settings, hypothesis = d$hypothesis, search_tasks = "s1",
                  max_usd = 100)
  runs <- data.frame(arm = rep(c(d$new$name, d$reference$name), d$n_tasks),
                     task = rep(paste0("h", seq_len(d$n_tasks)), each = 2),
                     correct = TRUE, spent_usd = 0.01)
  g <- hr_gate(p, runs)
  expect_false(any(grepl("too few", unlist(g), fixed = TRUE)))
  # The closed form alone stays reachable, and says how weak it is.
  old <- fix3_design(margin = 0.2, p_disc = 0.05, size_by = "formula")
  expect_identical(old$n_tasks, 12L)
  expect_lt(old$power, 0.8)
  expect_match(old$note, "below the 0.8 asked for")
})

test_that("arms without two different names are not runnable", {
  same <- fix3_design(new = "a", reference = "a")
  expect_false(same$runnable)
  expect_match(same$why, "both arms are named a")
  expect_output(print(same), "Not runnable: both arms are named a")
  spaced <- fix3_design(new = "a ", reference = " a")
  expect_false(spaced$runnable)
  blank <- fix3_design(new = "", reference = " ")
  expect_false(blank$runnable)
  expect_identical(blank$why, "an arm has no name")
  one <- fix3_design(new = "a", reference = "")
  expect_identical(one$why, "an arm has no name")
  expect_true(fix3_design(new = "a", reference = "b")$runnable)
})

test_that("seeds must be a whole number of 1 or more", {
  for (bad in list(0.5, 2.5, 1e10)) {
    expect_error(fix3_design(seeds = bad), "whole number", class = "gr_bad_setting")
  }
  expect_error(fix3_design(seeds = 0), class = "gr_bad_setting")
  d <- fix3_design(seeds = 2)
  expect_identical(d$seeds, 2L)
  expect_identical(d$runs, d$n_tasks * 4L)
})

test_that("a study too large to count is refused or priced, never a crash", {
  expect_error(fix3_design(margin = 0.00001), "more tasks than can be counted",
               class = "gr_bad_setting")
  # The tasks can be counted, the runs are past the largest integer.
  big <- expect_no_warning(fix3_design(margin = 0.00003))
  expect_gt(big$runs, .Machine$integer.max)
  expect_equal(big$cost_usd, big$runs * 0.2)
  expect_false(big$runnable)
  expect_true(any(grepl("held-out tasks", big$why)))
  expect_true(any(grepl("over the budget", big$why)))
  expect_output(print(big), "2 arms = [0-9]{10,} runs")
  many <- expect_no_warning(fix3_design(margin = 0.001, seeds = 1e6, max_usd = 1e15,
                                        tasks_available = 1e9))
  expect_gt(many$runs, .Machine$integer.max)
  expect_true(many$runnable)
})
