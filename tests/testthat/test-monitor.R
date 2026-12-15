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
