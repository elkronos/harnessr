# Fixes from the third review of R/core-bench-judge.R.

fix3_judge_cfg <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?", mode = "grade")
}

fix3_judge_validation <- function(cfg) {
  set.seed(3)
  human <- rep(c(TRUE, FALSE), c(60, 60))
  hr_judge_validate(cfg, data.frame(judge = ifelse(runif(120) < 0.9, human, !human),
                                    human = human), B = 200)
}

fix3_pass_judge <- function() {
  hr_mock_client(function(messages, params) '{"verdict": "pass", "reason": "."}')
}

test_that("a judge scorer's refused request is a budget stop, with one warning", {
  cfg <- fix3_judge_cfg()
  v <- fix3_judge_validation(cfg)
  sc <- suppressWarnings(hr_scorer_judge(cfg, v, fix3_pass_judge(),
                                         governor = hr_governor(max_calls = 4)))
  expect_true(sc$fn("q", "yes", "yes")$correct)
  expect_true(sc$fn("q", "yes", "yes")$correct)
  expect_warning(third <- sc$fn("q", "yes", "yes"), class = "hr_judge_budget_stopped")
  expect_false(third$correct)
  expect_identical(third$failure_kind, "budget_stop")
  expect_identical(third$outcome, "judge_budget_stop")
  # The warning is given once per scorer.
  fourth <- expect_no_warning(sc$fn("q", "yes", "yes"))
  expect_identical(fourth$failure_kind, "budget_stop")
  expect_identical(sc$trace$calls, 4L)
})

test_that("the judge's stop warning names the limit and where it came from", {
  cfg <- fix3_judge_cfg()
  v <- fix3_judge_validation(cfg)
  own <- suppressWarnings(hr_scorer_judge(cfg, v, fix3_pass_judge(),
                                          governor = hr_governor(max_calls = 1)))
  w <- tryCatch(own$fn("q", "yes", "yes"), warning = function(e) e)
  expect_s3_class(w, "hr_judge_budget_stopped")
  expect_match(conditionMessage(w), "limit: calls", fixed = TRUE)
  expect_match(conditionMessage(w), "hr_scorer_judge()", fixed = TRUE)
  expect_no_match(conditionMessage(w), "hr_options()", fixed = TRUE)

  old <- hr_options(max_calls = 2)
  on.exit(hr_options(old), add = TRUE)
  dflt <- suppressWarnings(hr_scorer_judge(cfg, v, fix3_pass_judge()))
  expect_true(dflt$fn("q", "yes", "yes")$correct)
  w <- tryCatch(dflt$fn("q", "yes", "yes"), warning = function(e) e)
  expect_s3_class(w, "hr_judge_budget_stopped")
  expect_match(conditionMessage(w), "hr_options()", fixed = TRUE)
})

test_that("a judge that fails with no refusal is still an error, not a budget stop", {
  cfg <- fix3_judge_cfg()
  v <- fix3_judge_validation(cfg)
  bad <- hr_mock_client(function(messages, params) "not json")
  sc <- suppressWarnings(hr_scorer_judge(cfg, v, bad))
  res <- expect_no_warning(sc$fn("q", "yes", "yes"))
  expect_identical(res$failure_kind, "error")
  expect_identical(res$outcome, "judge_failed")
})

test_that("hr_benchmark() reports a judge stopped by its own limits as budget stops", {
  cfg <- fix3_judge_cfg()
  v <- fix3_judge_validation(cfg)
  sc <- suppressWarnings(hr_scorer_judge(cfg, v, fix3_pass_judge(),
                                         governor = hr_governor(max_calls = 8)))
  n <- 6
  ref <- hr_reference(items = stats::setNames(as.list(paste("item", seq_len(n))),
                                              paste0("q", seq_len(n))),
                      labels = rep("yes", n), cluster = paste0("c", seq_len(n)), split = "test")
  ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Q: ", item))$text)
  seen <- character(0)
  bench <- withCallingHandlers(
    hr_benchmark(ask, ref, runs = 1, client = hr_mock_client(function(messages, params) "yes"),
                 scorer = sc, governor = hr_governor(max_calls = 5000)),
    warning = function(e) {
      seen <<- c(seen, class(e)[1L])
      invokeRestart("muffleWarning")
    })
  b <- as.data.frame(bench)
  expect_identical(sum(b$correct), 4L)
  expect_identical(sum(b$failure_kind %in% "budget_stop"), 2L)
  expect_false(any(b$failure_kind %in% "error"))
  expect_identical(sum(seen == "hr_judge_budget_stopped"), 1L)
  expect_true("hr_budget_stopped" %in% seen)
})

test_that("a weighted rate of exactly 1 or 0 does not get a zero-width interval", {
  human <- rep(c(TRUE, FALSE), each = 50)
  pi <- rep(c(0.05, 0.50), 50)
  cfg <- hr_judge_config(model = "mock-judge", rubric = "Is the answer right?",
                         mode = "grade", orders = 2)
  labels <- data.frame(judge = human, human = human, consistent = TRUE)
  v_w <- hr_judge_validate(cfg, labels, inclusion_prob = pi, B = 200)
  v_p <- hr_judge_validate(cfg, labels, B = 200)
  for (f in c("sensitivity", "specificity")) {
    w <- v_w[[paste0(f, "_weighted")]]
    expect_equal(w$estimate, 1)
    expect_equal(w$upper, 1)
    expect_lt(w$lower, 1)
    # Unequal weights never give a narrower interval than the plain count.
    expect_lte(w$lower, v_p[[f]]$lower)
  }
  # Kish effective size of 25 weights of 20 and 25 of 2, then Wilson at p = 1.
  n_eff <- (25 * 22)^2 / (25 * 404)
  z2 <- stats::qnorm(0.975)^2
  expect_equal(v_w$sensitivity_weighted$lower, n_eff / (n_eff + z2))

  adm <- suppressWarnings(hr_judge_admit(v_w, sens_min = 0.99, spec_min = 0.99))
  expect_false(adm$admitted)

  # A judge wrong on every item: the upper bound is above 0.
  wrong <- data.frame(judge = !human, human = human, consistent = TRUE)
  v_0 <- hr_judge_validate(cfg, wrong, inclusion_prob = pi, B = 200)
  expect_equal(v_0$sensitivity_weighted$estimate, 0)
  expect_equal(v_0$sensitivity_weighted$lower, 0)
  expect_equal(v_0$sensitivity_weighted$upper, z2 / (n_eff + z2))
})

test_that("a weighted rate inside (0, 1) keeps its bootstrap interval", {
  set.seed(11)
  human <- rep(c(TRUE, FALSE), each = 50)
  judge <- ifelse(runif(100) < 0.8, human, !human)
  pi <- rep(c(0.05, 0.50), 50)
  cfg <- hr_judge_config(model = "mock-judge", rubric = "Is the answer right?",
                         mode = "grade", orders = 2)
  v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human, consistent = TRUE),
                         inclusion_prob = pi, B = 200, seed = 5)
  e <- hr_ht_estimate(as.numeric(judge & human), pi, estimand = "ratio",
                      den = as.numeric(human), B = 200, conf = v$conf, seed = 5)
  expect_equal(v$sensitivity_weighted$lower, e$lower)
  expect_equal(v$sensitivity_weighted$upper, e$upper)
})
