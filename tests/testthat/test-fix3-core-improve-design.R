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

test_that("a study's arms keep the registered profile applied to `base`", {
  hr_register_profile("fix3-cheap", list(tools.output_tokens = 1000),
                      objective = "cost", evidence = list(quality_loss = 0.01))
  on.exit(hr_unregister_profile("fix3-cheap"))
  study <- function(base) {
    client <- hr_mock_client(function(messages, params) paste0(
      '{"hypothesis":"h","new":{"name":"new","settings":{"repair.rounds":1}},',
      '"reference":{"name":"old","settings":{}},"margin":0.1,"rationale":"r"}'))
    out <- hr_design_study(client, "Q?", list(repair.rounds = list(1, 3)), p_disc = 0.05,
                           tasks_available = 500, run_usd = 0.01, max_usd = 50, base = base,
                           search_tasks = "s1")
    list(spec = out$spec, asked = length(client$calls()))
  }
  plain <- hr_config("laptop", budget.max_usd = 1)
  base <- hr_config_profile_apply(plain, "fix3-cheap")
  arms <- study(base)$spec$experiment$arms
  expect_identical(hr_config_hash(arms$old), hr_config_hash(base))
  expect_identical(hr_config_diff(base, arms$new)$setting, "repair.rounds")
  expect_identical(arms$new$values$repair.rounds, 1L)
  # Without a registered profile the arms are as before.
  expect_identical(study(plain)$spec$experiment$arms$old, plain)
  # A profile no longer registered stops the study before the call is paid.
  hr_unregister_profile("fix3-cheap")
  client <- hr_mock_client(function(messages, params) "{}")
  expect_error(hr_design_study(client, "Q?", list(repair.rounds = list(1, 3)), p_disc = 0.05,
                               tasks_available = 500, run_usd = 0.01, max_usd = 50, base = base),
               "fix3-cheap", class = "gr_bad_setting")
  expect_length(client$calls(), 0L)
})

test_that("two arms with the same settings in another order are the same arm", {
  study <- function(reference) {
    client <- hr_mock_client(function(messages, params) paste0(
      '{"hypothesis":"h","new":{"name":"new","settings":{"p":"a","q":1}},',
      '"reference":{"name":"old","settings":', reference, '},"margin":0.1,"rationale":"r"}'))
    hr_design_study(client, "Q?", list(p = list("a", "b"), q = list(1, 2)), p_disc = 0.1,
                    tasks_available = 1e6, run_usd = 0.1, max_usd = 1e6)
  }
  expect_error(study('{"q":1,"p":"a"}'), "arms are the same", class = "hr_design_failed")
  d <- study('{"q":2,"p":"a"}')
  expect_true(d$runnable)
  expect_identical(names(d$reference$settings), c("q", "p"))
})

test_that("a design says when its registered comparison also needs a lower cost", {
  study <- function(...) {
    client <- hr_mock_client(function(messages, params) paste0(
      '{"hypothesis":"h","new":{"name":"new","settings":{"repair.rounds":1}},',
      '"reference":{"name":"old","settings":{"repair.rounds":3}},"margin":0.1,"rationale":"r"}'))
    hr_design_study(client, "Q?", list(repair.rounds = list(1, 3)), p_disc = 0.2,
                    tasks_available = 500, run_usd = 0.01, max_usd = 50,
                    base = hr_config("laptop", budget.max_usd = 1), search_tasks = "s1", ...)
  }
  d <- study()
  expect_true(d$spec$proposal$contrast$cost_test)
  expect_match(d$note, "cost less per run")
  expect_output(print(d), "accuracy test passes equal arms")
  acc <- study(cost_test = FALSE)
  expect_false(acc$spec$proposal$contrast$cost_test)
  expect_false(acc$spec$experiment$contrasts$cost_test)
  expect_false(grepl("cost", acc$note))
  expect_output(print(acc), "the gate passes equal arms")
  expect_identical(acc$n_tasks, d$n_tasks)
  # Better by far and a little dearer: the gate passes it only on accuracy.
  n <- d$n_tasks
  runs <- data.frame(arm = rep(c("new", "old"), n), task = rep(paste0("h", seq_len(n)), each = 2),
                     correct = c(rbind(TRUE, seq_len(n) %% 3 > 0)), spent_usd = rep(c(0.011, 0.01), n))
  verdict <- function(x) suppressWarnings(hr_gate(x$spec$proposal, runs))$verdict
  expect_false(identical(verdict(d), verdict(acc)))
  expect_error(study(cost_test = NA), "cost_test", class = "gr_bad_setting")
})
