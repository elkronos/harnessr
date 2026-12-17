# hr_report(): the variance components are corrected for the number of runs.

# Two arms on the same items, each run drawn at the item's pass probability.
vc_bench <- function(p, runs, seed = 1) {
  I <- length(p)
  harnessr:::with_private_rng(seed, do.call(rbind, lapply(c("a", "b"), function(arm) {
    data.frame(cluster = rep(sprintf("d%03d", (seq_len(I) - 1L) %/% 10L), runs),
               item = rep(sprintf("q%04d", seq_len(I)), runs), arm = arm,
               run = rep(seq_len(runs), each = I),
               correct = stats::runif(I * runs) < rep(p, runs), stringsAsFactors = FALSE)
  })))
}

test_that("with every item at 0.5 the run variance is all of the variance at any run count", {
  # Truth: within 0.25, between 0, share 1. The plain moments gave within
  # 0.25 (R - 1) / R and put the rest in between.
  for (R in c(2, 5, 10)) {
    v <- suppressWarnings(hr_report(vc_bench(rep(0.5, 2000), R), method = "cluster_t",
                                    min_runs = 2))$variance
    expect_equal(v$within, 0.25, tolerance = 0.02)
    expect_lt(v$between, 0.005)
    expect_gt(v$within_share, 0.97)
    expect_equal(v$uncorrected$within, 0.25 * (R - 1) / R, tolerance = 0.03)
    expect_identical(v$recommend_runs, 10L)
  }
})

test_that("a true within share above 10% is seen at 5 runs", {
  # One item in ten at 0.5, the rest at 1 or 0: within 0.025, between
  # 0.1925, share 0.115. The plain moments gave 0.092 and no advice.
  p <- rep(c(1, 0), c(2800, 1200)); p[seq(1, 4000, by = 10)] <- 0.5
  r <- suppressWarnings(hr_report(vc_bench(p, 5), method = "cluster_t"))
  v <- r$variance
  expect_equal(v$within_share, 0.115, tolerance = 0.05)
  expect_identical(v$recommend_runs, 10L)
  expect_true(any(grepl("use runs = 10", r$notes)))
  expect_lt(v$uncorrected$within_share, 0.10)
  # The table per arm is corrected too.
  expect_true(all(v$by_arm$within_share > 0.10))
})

test_that("items that never vary keep a within share of 0, and between is never negative", {
  one <- function(k, runs = 5) do.call(rbind, lapply(seq_along(k), function(i) {
    data.frame(cluster = sprintf("c%d", (i + 1L) %/% 2L), item = sprintf("q%d", i), arm = "a",
               run = seq_len(runs), correct = seq_len(runs) <= k[i], stringsAsFactors = FALSE)
  }))
  v <- hr_report(one(c(5, 5, 0, 0)), B = 200)$variance
  expect_identical(v$within_share, 0)
  expect_equal(v$between, 0.25 * 4 / 3)
  # Every item at 3 of 5: the item means do not vary, so the corrected
  # between part would be -0.06 and is held at 0.
  v <- hr_report(one(c(3, 3, 3, 3)), B = 200)$variance
  expect_equal(v$within, 0.3)
  expect_identical(v$between, 0)
  expect_identical(v$by_arm$between, 0)
  expect_identical(v$within_share, 1)
})

test_that("one run gives no run variance instead of a share of 0", {
  d <- data.frame(cluster = c("c1", "c1", "c2", "c2"), item = paste0("q", 1:4), arm = "a",
                  run = 1L, correct = c(TRUE, FALSE, TRUE, TRUE), stringsAsFactors = FALSE)
  r <- suppressWarnings(hr_report(d, B = 200))
  v <- r$variance
  expect_true(is.na(v$within))
  expect_true(is.na(v$within_share))
  expect_true(is.na(v$recommend_runs))
  expect_identical(v$uncorrected$within, 0)
  expect_output(print(r), "within-item runs -")
  expect_true(is.character(as_json(r)))
})
