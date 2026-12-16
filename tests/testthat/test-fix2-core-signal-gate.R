# test-fix2-core-signal-gate.R: hr_gate_threshold() with errors among
# clustered items. A threshold with one error must not pass where the same
# threshold with none fails.

sg_key <- list(served_model = "m", version = "1", task = "t", format = "f", prompt_hash = "p",
               effort = NA, module = "x")
# 40 clusters of 20 items: half of each scores 0.9 and is right, half scores
# 0.1 and is wrong, but for the items named in `wrong_ids`.
sg_graded <- function(wrong_ids = character(0)) {
  g <- data.frame(item_id = sprintf("i%04d", 1:800), cluster = rep(sprintf("d%02d", 1:40), each = 20),
                  score = rep(c(0.9, 0.1), 400), stringsAsFactors = FALSE)
  g$correct <- g$score > 0.5
  g$correct[g$item_id %in% wrong_ids] <- FALSE
  g$answerable <- g$score > 0.5
  g
}
# A record with only what hr_gate_threshold() reads: every item in the
# calibration half and acted on at 0.9.
sg_cal <- function(wrong, cluster) {
  structure(list(data = data.frame(half = "calibration", p = 0.9, correct = !wrong,
                                   cluster = cluster, stringsAsFactors = FALSE),
                 reasons = character(0), notes = character(0), grid = 0.9),
            class = "hr_calibration")
}

test_that("one error among clustered items does not pass where none fails", {
  cal0 <- hr_calibrate_signal("s", sg_graded(), sg_key, method = "none", seed = 7, B = 0)
  h <- cal0$data
  one <- h$item_id[h$half == "calibration" & h$score > 0.5][1]
  cal1 <- hr_calibrate_signal("s", sg_graded(one), sg_key, method = "none", seed = 7, B = 0)
  expect_identical(cal1$data$half, cal0$data$half)

  g0 <- hr_gate_threshold(cal0, "skip_check", alpha = 0.05, delta = 0.05, grid = 0.9)$gate
  g1 <- hr_gate_threshold(cal1, "skip_check", alpha = 0.05, delta = 0.05, grid = 0.9)$gate
  expect_equal(g0$path$k, 0)
  expect_equal(g1$path$k, 1)
  expect_identical(g1$path$n, g0$path$n)
  expect_identical(g1$path$clusters, g0$path$clusters)
  expect_identical(g0$status, "none passed")
  expect_identical(g1$status, "none passed")
  expect_false(g1$path$passed)
  # The bound with the error is the bound of the same clusters with none.
  expect_gte(g1$path$ucb, g0$path$ucb)
  expect_equal(g1$path$ucb, 1 - 0.05^(1 / g1$path$clusters), tolerance = 1e-12)
  expect_true(g1$path$floored)
  expect_false(g0$path$floored)
  expect_true(g1$cluster_floor)
  # The design effect is still the estimate.
  expect_lt(g1$path$deff, 1.1)
})

test_that("the bound along the path never falls when errors are added", {
  cluster <- c(rep(sprintf("d%02d", 1:9), each = 30), sprintf("s%02d", 1:10))
  n <- length(cluster)
  base <- hr_gate_threshold(sg_cal(rep(FALSE, n), cluster), "stop", alpha = 0.10)$gate$path$ucb
  expect_equal(base, 1 - 0.05^(1 / 19), tolerance = 1e-12)
  # One item wrong, two items in different documents wrong, one whole
  # document wrong, and a third of the items wrong.
  cases <- list(one = n, two = c(n - 1, n), doc = 1:30, many = seq(1, n, by = 3))
  for (nm in names(cases)) {
    wrong <- rep(FALSE, n)
    wrong[cases[[nm]]] <- TRUE
    g <- hr_gate_threshold(sg_cal(wrong, cluster), "stop", alpha = 0.10)$gate
    expect_gte(g$path$ucb, base - 1e-12, label = paste("ucb with errors:", nm))
    expect_identical(g$status, "none passed", label = paste("status:", nm))
  }
})

test_that("a threshold that fails on the floor says why", {
  cluster <- c(rep(sprintf("d%02d", 1:9), each = 30), sprintf("s%02d", 1:10))
  wrong <- rep(FALSE, length(cluster))
  wrong[length(cluster)] <- TRUE
  out <- hr_gate_threshold(sg_cal(wrong, cluster), "stop", alpha = 0.10)
  expect_identical(out$status, "advisory")
  expect_true(any(grepl("1 of 280 items wrong in 19 clusters", out$reasons, fixed = TRUE)))
  expect_true(any(grepl("needs 29 of them", out$reasons, fixed = TRUE)))
})

test_that("cluster_floor = FALSE keeps the bound on the estimated design effect", {
  cluster <- c(rep(sprintf("d%02d", 1:9), each = 30), sprintf("s%02d", 1:10))
  n <- length(cluster)
  wrong <- rep(FALSE, n)
  wrong[n] <- TRUE
  g <- hr_gate_threshold(sg_cal(wrong, cluster), "stop", alpha = 0.10, cluster_floor = FALSE)$gate
  expect_false(g$cluster_floor)
  expect_false(g$path$floored)
  expect_identical(g$status, "passed")
  expect_equal(g$ucb, stats::qbeta(0.95, 1 / g$deff + 1, (n - 1) / g$deff), tolerance = 1e-12)
  expect_lt(g$ucb, 1 - 0.05^(1 / 19))
  for (bad in list(NA, "yes", c(TRUE, FALSE), NULL)) {
    expect_error(hr_gate_threshold(sg_cal(wrong, cluster), "stop", alpha = 0.10, cluster_floor = bad),
                 class = "gr_bad_setting")
  }
})

test_that("the floor leaves other bounds as they were", {
  n <- 300
  wrong <- rep(FALSE, n)
  wrong[c(5, 150)] <- TRUE
  # Every item its own cluster: the exact Clopper-Pearson bound.
  solo <- hr_gate_threshold(sg_cal(wrong, sprintf("c%03d", seq_len(n))), "stop", alpha = 0.10)$gate
  expect_false(solo$path$floored)
  expect_equal(solo$ucb, stats::qbeta(0.95, 3, n - 2), tolerance = 1e-12)
  # One cluster: no floor, as with no error.
  single <- hr_gate_threshold(sg_cal(wrong, rep("d", n)), "stop", alpha = 0.10)$gate
  expect_false(single$path$floored)
  expect_equal(single$path$ucb, stats::qbeta(0.95, 3, n - 2), tolerance = 1e-12)
  # zero_errors = "items": the person took items as independent, no floor.
  cluster <- rep(sprintf("d%02d", 1:10), each = 30)
  one <- rep(FALSE, n)
  one[1] <- TRUE
  items <- hr_gate_threshold(sg_cal(one, cluster), "stop", alpha = 0.10, zero_errors = "items")$gate
  expect_false(items$path$floored)
  expect_identical(items$status, "passed")
  # Strongly clustered errors, where the estimated bound is above the floor.
  doc <- cluster == "d01"
  est <- hr_gate_threshold(sg_cal(doc, cluster), "stop", alpha = 0.10)$gate$path
  off <- hr_gate_threshold(sg_cal(doc, cluster), "stop", alpha = 0.10, cluster_floor = FALSE)$gate$path
  expect_false(est$floored)
  expect_identical(est$ucb, off$ucb)
  expect_gt(est$ucb, 1 - 0.05^(1 / 10))
})

test_that("the miss rate gets the same floor", {
  # 300 wrong items in 10 clusters, all below the threshold but one.
  cluster <- rep(sprintf("d%02d", 1:10), each = 30)
  p <- rep(0.1, 300)
  mk <- function(p) {
    structure(list(data = data.frame(half = "calibration", p = p, correct = FALSE, cluster = cluster,
                                     stringsAsFactors = FALSE),
                   reasons = character(0), notes = character(0), grid = 0.9),
              class = "hr_calibration")
  }
  g0 <- hr_gate_threshold(mk(p), "exclude", risk = "miss_rate", alpha = 0.10)$gate
  p[1] <- 0.95
  g1 <- hr_gate_threshold(mk(p), "exclude", risk = "miss_rate", alpha = 0.10)$gate
  expect_equal(g0$path$k, 0)
  expect_equal(g1$path$k, 1)
  expect_identical(g0$status, "none passed")
  expect_identical(g1$status, "none passed")
  expect_gte(g1$path$ucb, g0$path$ucb)
  expect_true(g1$path$floored)
  off <- hr_gate_threshold(mk(p), "exclude", risk = "miss_rate", alpha = 0.10,
                           cluster_floor = FALSE)$gate
  expect_identical(off$status, "passed")
})
