# test-monitor.R: the drift monitor reports and proposes, and never applies.

drift_runs <- function() {
  data.frame(passed = c(rep(TRUE, 18), FALSE, FALSE, rep(c(TRUE, FALSE), 10)),
             spent_usd = c(rep(c(0.10, 0.11), 10), rep(c(0.20, 0.21), 10)),
             denials = c(rep(0, 20), rep(c(0, 1), 10)))
}

test_that("a drop in pass rate and a rise in cost are reported", {
  m <- hr_monitor(drift_runs(), window = 20)
  expect_s3_class(m, "hr_monitor")
  expect_setequal(m$table$metric, c("pass_rate", "usd_per_run", "denials_per_run"))
  expect_true(all(c("pass_rate", "usd_per_run") %in% m$drifted))
  pr <- m$table[m$table$metric == "pass_rate", ]
  expect_equal(pr$before, 0.9)
  expect_equal(pr$recent, 0.5)
  expect_null(m$proposals)
  expect_output(print(m), "drifted: pass_rate")
})

test_that("propose drafts a hypothesis per drift; off does nothing; apply is refused", {
  m <- hr_monitor(drift_runs(), window = 20, mode = "propose")
  expect_identical(m$proposals$metric, m$drifted)
  expect_match(m$proposals$hypothesis[1], "held-out tasks")
  expect_null(hr_monitor(drift_runs(), mode = "off"))
  expect_error(hr_monitor(drift_runs(), mode = "apply"), "never applies", class = "gr_bad_setting")
})

test_that("steady runs show no drift, and short logs are refused", {
  steady <- data.frame(passed = rep(c(TRUE, TRUE, FALSE), 20), spent_usd = rep(c(0.1, 0.12), 30))
  m <- hr_monitor(steady, window = 30)
  expect_identical(m$drifted, character(0))
  expect_error(hr_monitor(steady[1:10, ], window = 20), class = "gr_bad_setting")
  expect_error(hr_monitor(data.frame(x = 1:40)), class = "gr_bad_setting")
})

test_that("two constant windows that differ are a drift, not a zero-width blind spot", {
  flip <- data.frame(passed = c(rep(TRUE, 20), rep(FALSE, 20)),
                     spent_usd = c(rep(0.1, 20), rep(0.2, 20)),
                     denials = c(rep(0, 20), rep(3, 20)))
  m <- hr_monitor(flip, window = 20)
  expect_setequal(m$drifted, c("pass_rate", "usd_per_run", "denials_per_run"))
  expect_true(all(m$table$drifted))
  pr <- m$table[m$table$metric == "pass_rate", ]
  expect_equal(c(pr$change, pr$lower, pr$upper), c(-1, -1, -1))
  expect_output(print(m), "drifted: pass_rate, usd_per_run, denials_per_run")
  # Every drift gets a proposal.
  expect_identical(hr_monitor(flip, window = 20, mode = "propose")$proposals$metric, m$drifted)
  # The other direction: all fail, then all pass.
  up <- hr_monitor(data.frame(passed = c(rep(FALSE, 20), rep(TRUE, 20))), window = 20)
  expect_identical(up$drifted, "pass_rate")
})

test_that("two constant windows that agree show no drift", {
  same <- data.frame(passed = rep(TRUE, 40), spent_usd = rep(0.1, 40), denials = rep(0, 40))
  m <- hr_monitor(same, window = 20)
  expect_identical(m$drifted, character(0))
  expect_false(any(m$table$drifted))
  # Missing costs leave windows of different sizes; the same constant is
  # still the same constant.
  same$spent_usd[c(3, 25, 31)] <- NA
  expect_identical(hr_monitor(same, window = 20)$drifted, character(0))
  # A window with no outcome at all cannot be judged.
  none <- data.frame(passed = c(rep(NA, 20), rep(TRUE, 20)))
  n <- hr_monitor(none, window = 20)
  expect_identical(n$drifted, character(0))
  expect_true(is.na(n$table$lower))
})

test_that("the Newcombe interval does not collapse at 0 or 1", {
  flip <- data.frame(passed = c(rep(TRUE, 20), rep(FALSE, 20)))
  w <- hr_monitor(flip, window = 20)$table
  nc <- hr_monitor(flip, window = 20, pass_interval = "newcombe")
  expect_identical(nc$drifted, "pass_rate")
  expect_gt(nc$table$upper - nc$table$lower, 0)
  expect_lt(nc$table$upper, 0)
  expect_equal(w$upper - w$lower, 0)
  # Wilson limits for 20 of 20 are [0.8389, 1], for 0 of 20 [0, 0.1611].
  expect_equal(nc$table$lower, -1)
  expect_equal(nc$table$upper, -1 + sqrt(2) * (1 - 20 / (20 + qnorm(0.975)^2)), tolerance = 1e-8)
  # One known outcome a window: a Wald interval with no floor on the count
  # calls a flip certain, Newcombe does not.
  thin <- data.frame(passed = c(TRUE, rep(NA, 19), FALSE, rep(NA, 19)))
  expect_identical(hr_monitor(thin, window = 20, min_known = 1)$drifted, "pass_rate")
  expect_identical(hr_monitor(thin, window = 20, pass_interval = "newcombe")$drifted, character(0))
  expect_identical(hr_monitor(thin, window = 20, pass_interval = "newcombe",
                              min_known = 1)$drifted, character(0))
  # Away from the edges the two agree on the drift of drift_runs().
  expect_true("pass_rate" %in% hr_monitor(drift_runs(), window = 20,
                                          pass_interval = "newcombe")$drifted)
  expect_error(hr_monitor(flip, window = 20, pass_interval = "exact"))
})

# Two constant windows that differ, with `k` known values in each and the
# rest of the 20 missing.
thin_runs <- function(k) {
  gap <- rep(NA, 20 - k)
  data.frame(passed = c(rep(TRUE, k), gap, rep(FALSE, k), gap),
             spent_usd = c(rep(0.1, k), gap, rep(0.2, k), gap),
             denials = c(rep(0, k), gap, rep(3, k), gap))
}

test_that("a zero-width interval from too few known values is not a drift", {
  # Two known values a window: the interval is a point, and proves nothing.
  m <- hr_monitor(thin_runs(2), window = 20)
  expect_identical(m$drifted, character(0))
  expect_false(any(m$table$drifted))
  expect_identical(m$undecided, c("pass_rate", "usd_per_run", "denials_per_run"))
  expect_identical(m$min_known, 4L)
  # The table still shows the change and its interval as computed.
  cost <- m$table[m$table$metric == "usd_per_run", ]
  expect_equal(c(cost$change, cost$lower, cost$upper), rep(0.1, 3))
  # The report says so, and no proposal is drafted from it.
  expect_output(print(m), "no drift")
  expect_output(print(m), "too few known values", fixed = TRUE)
  expect_output(print(m), "fewer than 4 in a window", fixed = TRUE)
  expect_identical(nrow(hr_monitor(thin_runs(2), window = 20, mode = "propose")$proposals), 0L)
  # The count is the smaller window's: 20 known before, 2 known after.
  lop <- thin_runs(20)
  lop[23:40, ] <- NA
  l <- hr_monitor(lop, window = 20)
  expect_identical(l$drifted, character(0))
  expect_identical(l$undecided, c("pass_rate", "usd_per_run", "denials_per_run"))
})

test_that("the default floor is where an exact test at `conf` first rejects", {
  # 2 / choose(2n, n): 0.1 at 3, 0.029 at 4, 0.0079 at 5, 0.0022 at 6, 0.00058 at 7.
  all3 <- c("pass_rate", "usd_per_run", "denials_per_run")
  expect_identical(hr_monitor(thin_runs(3), window = 20)$drifted, character(0))
  at4 <- hr_monitor(thin_runs(4), window = 20)
  expect_identical(at4$drifted, all3)
  expect_identical(at4$undecided, character(0))
  expect_output(print(at4), "drifted: pass_rate")
  expect_false(any(grepl("too few", capture.output(print(at4)))))
  expect_identical(hr_monitor(thin_runs(3), window = 20, conf = 0.9)$min_known, 3L)
  expect_identical(hr_monitor(thin_runs(3), window = 20, conf = 0.9)$drifted, all3)
  expect_identical(hr_monitor(thin_runs(4), window = 20, conf = 0.99)$min_known, 5L)
  expect_identical(hr_monitor(thin_runs(4), window = 20, conf = 0.99)$drifted, character(0))
  expect_identical(hr_monitor(thin_runs(5), window = 20, conf = 0.99)$drifted, all3)
  expect_identical(hr_monitor(thin_runs(5), window = 20, conf = 0.999)$min_known, 7L)
  # A window smaller than the floor can never show a zero-width drift.
  tiny <- hr_monitor(data.frame(passed = c(TRUE, TRUE, FALSE, FALSE)), window = 2)
  expect_identical(tiny$drifted, character(0))
  expect_identical(tiny$undecided, "pass_rate")
})

test_that("`min_known` is a choice: it can be lowered or raised, and is checked", {
  all3 <- c("pass_rate", "usd_per_run", "denials_per_run")
  low <- hr_monitor(thin_runs(2), window = 20, min_known = 2)
  expect_identical(low$drifted, all3)
  expect_identical(low$undecided, character(0))
  expect_identical(low$min_known, 2L)
  high <- hr_monitor(thin_runs(20), window = 20, min_known = 21)
  expect_identical(high$drifted, character(0))
  expect_identical(high$undecided, all3)
  # It governs zero-width intervals only: an interval with width is judged
  # as before, whatever the floor.
  expect_identical(hr_monitor(drift_runs(), window = 20, min_known = 1000)$drifted,
                   hr_monitor(drift_runs(), window = 20)$drifted)
  expect_identical(hr_monitor(drift_runs(), window = 20)$undecided, character(0))
  # Two constants that agree are not undecided: there is no change to judge.
  same <- data.frame(passed = rep(TRUE, 40), spent_usd = rep(0.1, 40))
  expect_identical(hr_monitor(same, window = 20, min_known = 1000)$undecided, character(0))
  for (bad in list(0, -1, 2.5, NA, "4", c(2, 3))) {
    expect_error(hr_monitor(thin_runs(4), window = 20, min_known = bad), "min_known",
                 class = "gr_bad_setting")
  }
  # A confidence level with no exact floor is refused, not guessed.
  expect_error(hr_monitor(thin_runs(4), window = 20, conf = 1), "conf", class = "gr_bad_setting")
  expect_error(hr_monitor(thin_runs(4), window = 20, conf = 0), "conf", class = "gr_bad_setting")
})

test_that("a window or a floor past the integer range is read as its size", {
  expect_no_warning(expect_error(hr_monitor(thin_runs(4), window = 3e9), "needs 6000000000 runs",
                                 class = "gr_bad_setting"))
  expect_error(hr_monitor(thin_runs(4), window = .Machine$integer.max), "needs 4294967294 runs",
               class = "gr_bad_setting")
  expect_no_warning(high <- hr_monitor(thin_runs(20), window = 20, min_known = 3e9))
  expect_identical(high$undecided, hr_monitor(thin_runs(20), window = 20, min_known = 21)$undecided)
})
