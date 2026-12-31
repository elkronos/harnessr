# hr_monitor(): a metric that could not be compared is reported as not
# judged, and bad values in a cost or count column are not read in silence.

test_that("a cost or denial column with too few known values is not judged, not dropped", {
  set.seed(1)
  runs <- data.frame(passed = rep(TRUE, 40),
                     spent_usd = c(0.10 + rnorm(20, 0, 0.005), rep(NA, 20)),
                     denials = c(rep(0, 20), rep(NA, 19), 9))
  m <- hr_monitor(runs, window = 20)
  expect_identical(m$table$metric, c("pass_rate", "usd_per_run", "denials_per_run"))
  expect_identical(m$undecided, c("usd_per_run", "denials_per_run"))
  expect_identical(m$drifted, character(0))
  cost <- m$table[m$table$metric == "usd_per_run", ]
  expect_equal(cost$before, mean(runs$spent_usd[1:20]))
  expect_true(all(is.na(c(cost$recent, cost$change, cost$lower, cost$upper))))
  expect_false(cost$drifted)
  # One known value shows as the mean, with no interval.
  den <- m$table[m$table$metric == "denials_per_run", ]
  expect_equal(c(den$before, den$recent), c(0, 9))
  expect_true(is.na(den$lower) && is.na(den$upper))
  out <- capture.output(print(m))
  expect_true(any(grepl("too few known values to compare: usd_per_run, denials_per_run",
                        out, fixed = TRUE)))
  expect_false(any(grepl("fewer than", out, fixed = TRUE)))
  # No proposal is drafted from a metric that was not judged.
  expect_identical(nrow(hr_monitor(runs, window = 20, mode = "propose")$proposals), 0L)
  # `min_known = 1` does not make an interval out of one value.
  expect_identical(hr_monitor(runs, window = 20, min_known = 1)$undecided,
                   c("usd_per_run", "denials_per_run"))
  # With enough known values the metric is judged as before.
  runs$spent_usd[21:23] <- c(5, 5.1, 4.9)
  m2 <- hr_monitor(runs, window = 20)
  expect_true("usd_per_run" %in% m2$drifted)
  expect_identical(m2$undecided, "denials_per_run")
})

test_that("a window with no known outcome leaves the pass rate not judged", {
  for (how in c("wald", "newcombe")) {
    n <- hr_monitor(data.frame(passed = c(rep(NA, 20), rep(TRUE, 20))), window = 20,
                    pass_interval = how)
    expect_identical(n$drifted, character(0))
    expect_identical(n$undecided, "pass_rate")
    expect_output(print(n), "too few known values to compare: pass_rate", fixed = TRUE)
  }
})

test_that("the two kinds of not judged are told apart in the report", {
  runs <- data.frame(passed = c(rep(TRUE, 2), rep(NA, 18), rep(FALSE, 2), rep(NA, 18)),
                     spent_usd = c(rep(0.1, 20), 0.2, rep(NA, 19)))
  m <- hr_monitor(runs, window = 20)
  expect_identical(m$undecided, c("pass_rate", "usd_per_run"))
  out <- capture.output(print(m))
  expect_true(any(grepl("fewer than 4 in a window): pass_rate", out, fixed = TRUE)))
  expect_true(any(grepl("too few known values to compare: usd_per_run", out, fixed = TRUE)))
})

test_that("an infinite cost is counted as unknown, with a warning", {
  runs <- data.frame(passed = rep(TRUE, 40), spent_usd = c(rep(0.1, 20), rep(0.2, 20)))
  want <- hr_monitor(replace(runs, "spent_usd", list(replace(runs$spent_usd, c(5, 30), NA))),
                     window = 20)
  bad <- runs
  bad$spent_usd[c(5, 30)] <- c(Inf, -Inf)
  expect_warning(got <- hr_monitor(bad, window = 20), "2 infinite value", class = "gr_warning")
  expect_equal(got$table, want$table)
  expect_identical(got$drifted, "usd_per_run")
  # Text that reads as infinite is the same value.
  txt <- transform(bad, spent_usd = as.character(spent_usd), stringsAsFactors = FALSE)
  expect_warning(got2 <- hr_monitor(txt, window = 20), "`spent_usd`", class = "gr_warning")
  expect_equal(got2$table, want$table)
  # NaN is already an unknown value: no warning.
  nan <- runs
  nan$spent_usd[5] <- NaN
  expect_no_warning(hr_monitor(nan, window = 20))
})

test_that("a factor cost is read by its labels and a text outcome is refused", {
  runs <- data.frame(correct = rep(TRUE, 40), spent_usd = factor(c(rep(0.1, 20), rep(0.2, 20))))
  cost <- hr_monitor(runs, window = 20)$table
  cost <- cost[cost$metric == "usd_per_run", ]
  expect_equal(c(cost$before, cost$recent), c(0.1, 0.2))
  expect_error(hr_monitor(data.frame(correct = rep(c("passed", "failed"), 20)), window = 20),
               "`correct`", class = "gr_bad_setting")
})

test_that("64-bit integer columns give the monitor and the findings what ordinary integers give", {
  set.seed(4)
  n <- stats::rpois(80, 8)
  runs <- function(k) {
    data.frame(arm = "a", arm_hash = "h", task = paste0("t", 1:80), cluster = "c", seed = 1L,
               correct = rep(c(TRUE, FALSE), 40), status = "ok", spent_usd = k(n), denials = k(n))
  }
  expect_equal(hr_monitor(runs(as_int64), window = 40), hr_monitor(runs(as.numeric), window = 40))
  expect_equal(hr_findings(runs(as_int64)), hr_findings(runs(as.numeric)))
})
