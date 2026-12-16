# test-fix2-core-bench-drift.R: the drift check with few clusters and with
# changes that every cluster shares.

# Frozen and live item x run matrices as drift_matrix() returns them.
fix2_side <- function(y, cluster) {
  list(y = y * 1, cluster = cluster, items = sprintf("i%03d", seq_len(nrow(y))),
       key = matrix(ifelse(y, "yes", "no"), nrow(y)),
       failure = matrix(NA_character_, nrow(y), ncol(y)))
}

fix2_compare <- function(Y, Z, cluster, alpha = 0.05, alert = NULL, B = 499, seed = 1, ...) {
  harnessr:::drift_compare(fix2_side(Y, cluster), fix2_side(Z, cluster),
                           arm = list(name = "a", hash = "h"), reference_hash = "r",
                           alpha = alpha, alert = alert, B = B, seed = seed, live = NULL, ...)
}

test_that("a change every cluster shares is not reported as a point or as drift", {
  # 2 documents of 10 items; one item in each moves from 4 of 5 to 5 of 5.
  cl <- rep(c("d1", "d2"), each = 10)
  Y <- matrix(TRUE, 20, 5); Y[c(1, 11), 5] <- FALSE
  Z <- matrix(TRUE, 20, 5)
  d <- fix2_compare(Y, Z, cl, alert = 0.05)
  expect_equal(d$accuracy$change, 0.02)
  expect_identical(d$accuracy$method, "tango_items")
  expect_lt(d$accuracy$lower, 0)
  expect_gt(d$accuracy$upper, 0.02)
  expect_false(d$accuracy$detected)
  expect_gt(d$accuracy$p_value, 0.05)
  expect_true(is.na(d$mcnemar$statistic))
  expect_true(is.na(d$mcnemar$p_value))
  expect_true(is.na(d$mcnemar$detected))
  expect_true(is.na(d$mcnemar$agrees))
  expect_false(d$drift)
  expect_true(d$alert_not_ruled_out)
  expect_true(any(grepl("cluster variance 0", d$notes)))
  expect_output(print(d), "Drift: no")
  expect_output(print(d), "Clustered McNemar: X\\^2 -, p -; agrees: not run")

  # The bootstrap method takes the same rule: no zero-width interval.
  b <- fix2_compare(Y, Z, cl, method = "bca")
  expect_identical(b$accuracy$method, "tango_items")
  expect_false(b$accuracy$detected)
  expect_false(b$drift)
})

test_that("an excess every cluster shares is judged from the items", {
  # One item in each of 2 documents moves from 3 of 5 to 5 of 5: the same
  # excess, 0.1, in both, on 2 of 20 items.
  cl <- rep(c("d1", "d2"), each = 10)
  Y <- matrix(TRUE, 20, 5); Y[c(1, 11), 4:5] <- FALSE
  Z <- matrix(TRUE, 20, 5)
  for (m in c("cluster_t", "bca")) {
    d <- fix2_compare(Y, Z, cl, method = m)
    expect_equal(d$instability$excess, 0.01)
    expect_identical(d$instability$method, "items_t")
    expect_lt(d$instability$lower, 0)
    expect_false(d$instability$detected)
    expect_gt(d$instability$p_value, 0.05)
    expect_false(d$drift)
  }
  # Every item moves alike: no spread at all, so test (b) is not judged,
  # and test (a) still sees the loss.
  cl3 <- rep(c("d1", "d2", "d3"), each = 20)
  d <- fix2_compare(matrix(TRUE, 60, 5), matrix(FALSE, 60, 5), cl3)
  expect_true(is.na(d$instability$detected))
  expect_true(any(grepl("not judged", d$notes)))
  expect_identical(d$accuracy$method, "tango_items")
  expect_true(d$accuracy$detected)
  expect_lt(d$accuracy$upper, 0)
  expect_true(d$drift)
})

test_that("test (a) is the cluster-robust t test on C - 1 degrees of freedom", {
  # 4 clusters of 3 items; cluster sums of q - p are -1, -1, 0, -0.2.
  cl <- rep(c("A", "B", "C", "D"), each = 3)
  Y <- matrix(TRUE, 12, 5)
  Z <- matrix(TRUE, 12, 5); Z[c(1, 4), ] <- FALSE; Z[10, 5] <- FALSE
  d <- fix2_compare(Y, Z, cl, alpha = 0.1)
  s <- c(-1, -1, 0, -0.2)
  est <- sum(s) / 12
  se <- sqrt(4 / 3 * sum((s - 3 * est)^2)) / 12
  expect_identical(d$accuracy$method, "cluster_robust_t")
  expect_equal(d$accuracy$change, est)
  expect_equal(d$accuracy$lower, est - stats::qt(0.95, 3) * se)
  expect_equal(d$accuracy$upper, est + stats::qt(0.95, 3) * se)
  expect_equal(d$accuracy$p_value, 2 * stats::pt(-abs(est / se), 3))
  expect_identical(d$accuracy$detected, d$accuracy$p_value < 0.1)
  expect_true(is.na(d$accuracy$bca))
  # The clustered McNemar statistic is the square of that t statistic, and
  # on F(1, C - 1) it has the same p-value.
  expect_equal(d$mcnemar$statistic, (est / se)^2)
  expect_identical(d$mcnemar$df2, 3L)
  expect_equal(d$mcnemar$p_value, d$accuracy$p_value)
  expect_true(d$mcnemar$agrees)
  # Test (b) is the one-sided t bound on the cluster sums of the excess.
  ex <- rowsum(d$items$excess, cl)[, 1]
  e <- sum(ex) / 12
  se_b <- sqrt(4 / 3 * sum((ex - 3 * e)^2)) / 12
  expect_identical(d$instability$method, "cluster_robust_t")
  expect_equal(d$instability$lower, e - stats::qt(0.9, 3) * se_b)
  expect_equal(d$instability$p_value, stats::pt(-e / se_b, 3))
  expect_false(any(grepl("bootstrap can undercover", d$notes)))
  expect_identical(d$method, "cluster_t")

  # The earlier behaviour stays reachable.
  b <- fix2_compare(Y, Z, cl, alpha = 0.1, method = "bca", mcnemar_reference = "chisq")
  expect_identical(b$accuracy$method, "bca")
  expect_identical(b$instability$method, "bca")
  expect_false(is.na(b$accuracy$bca))
  expect_equal(b$mcnemar$p_value, stats::pchisq((est / se)^2, 1, lower.tail = FALSE))
  expect_true(is.na(b$mcnemar$df2))
  expect_true(any(grepl("bootstrap can undercover", b$notes)))
})

test_that("with few clusters and no change, test (a) holds its level", {
  # 5 clusters of 10 items, 30% of items right 4 times in 5, the same before
  # and after. The BCa bootstrap rejects about 1 time in 5 here.
  cl <- rep(sprintf("c%d", 1:5), each = 10)
  rej <- harnessr:::with_private_rng(20261216, {
    vapply(seq_len(300), function(i) {
      pr <- ifelse(stats::runif(50) < 0.3, 0.8, 1)
      Y <- matrix(stats::runif(250) < pr, 50, 5)
      Z <- matrix(stats::runif(250) < pr, 50, 5)
      d <- fix2_compare(Y, Z, cl, seed = i)
      c(isTRUE(d$accuracy$detected), isTRUE(d$instability$detected),
        isTRUE(d$mcnemar$detected))
    }, logical(3))
  })
  # 300 draws at a true rate of 0.05 pass 0.09 about once in 1000.
  expect_lt(mean(rej[1, ]), 0.09)
  expect_lt(mean(rej[2, ]), 0.09)
  expect_lt(mean(rej[3, ]), 0.09)
})

test_that("hr_drift_check() takes the method and the McNemar reference", {
  ref <- hr_reference(sprintf("q%02d", 1:10), labels = rep("yes", 10),
                      cluster = rep(c("A", "B", "C", "D"), c(3, 2, 3, 2)), split = "test")
  client <- function(wrong) {
    hr_mock_client(function(messages, params) {
      if (messages[[1]]$content %in% wrong) "no" else "yes"
    })
  }
  arm <- hr_arm("echo", function(item, ctx) ctx$call(item)$text)
  frozen <- hr_benchmark(arm, ref, runs = 5, client = client("q07"))
  now <- c("q02", "q03", "q06", "q07", "q10")
  d <- hr_drift_check(frozen, arm, client = client(now), reference = ref)
  expect_identical(d$accuracy$method, "cluster_robust_t")
  expect_equal(d$mcnemar$p_value, d$accuracy$p_value)
  b <- hr_drift_check(frozen, arm, client = client(now), reference = ref, B = 300,
                      method = "bca", mcnemar_reference = "chisq")
  expect_identical(b$accuracy$method, "bca")
  expect_equal(b$mcnemar$p_value, 0.00297370943580994)
  expect_identical(b$mcnemar_reference, "chisq")
  expect_error(hr_drift_check(frozen, arm, client = client(now), reference = ref,
                              method = "percentile"))
})
