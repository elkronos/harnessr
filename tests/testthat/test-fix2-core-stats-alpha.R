# Krippendorff's alpha without a K by K block per item: same numbers as the
# dense coincidence computation, at a cost that grows with the labels.

# The dense computation the package used before: one K by K block per unit.
dense_alpha <- function(values, level, categories, B = 0, conf = 0.95, seed = 1L) {
  K <- length(categories)
  delta_of <- function(nc) switch(level,
    nominal = 1 - diag(K),
    ordinal = {
      cs <- cumsum(nc)
      d <- matrix(0, K, K)
      for (c in seq_len(K)) for (k in seq_len(K)) {
        lo <- min(c, k); hi <- max(c, k)
        d[c, k] <- ((cs[hi] - if (lo > 1) cs[lo - 1] else 0) - (nc[c] + nc[k]) / 2)^2
      }
      d
    },
    interval = outer(categories, categories, "-")^2,
    ratio = {
      s <- outer(categories, categories, "+")
      ifelse(s == 0, 0, (outer(categories, categories, "-") / s)^2)
    })
  per_unit <- matrix(0, nrow(values), K * K)
  for (u in seq_len(nrow(values))) {
    v <- values[u, ]; v <- v[!is.na(v)]
    if (length(v) < 2L) next
    cnt <- tabulate(v, K)
    per_unit[u, ] <- as.vector((outer(cnt, cnt) - diag(cnt, K)) / (length(v) - 1))
  }
  from_o <- function(o_vec) {
    o <- matrix(o_vec, K, K)
    nc <- rowSums(o); n <- sum(o)
    delta <- delta_of(nc)
    de <- sum(outer(nc, nc) * delta)
    if (n > 1 && de > 1e-12) 1 - (n - 1) * sum(o * delta) / de else NA_real_
  }
  out <- list(alpha = from_o(colSums(per_unit)),
              coincidence = matrix(colSums(per_unit), K, K), ci = c(NA_real_, NA_real_))
  if (B > 0) {
    nu <- nrow(per_unit)
    counts <- harnessr:::with_private_rng(seed, stats::rmultinom(B, nu, rep(1 / nu, nu)))
    al <- apply(crossprod(per_unit, counts), 2L, from_o)
    a <- 1 - conf
    out$ci <- stats::quantile(al, c(a / 2, 1 - a / 2), names = FALSE, na.rm = TRUE, type = 7)
  }
  out
}

alpha_cases <- function() {
  set.seed(11)
  n <- 60
  three <- matrix(sample(1:5, n * 3, replace = TRUE, prob = c(.4, .25, .2, .1, .05)), n)
  three[cbind(sample(n, 12), sample(3, 12, replace = TRUE))] <- NA
  x <- round(runif(n, 0, 4), 1)
  cont <- cbind(x, round(pmax(x + rnorm(n, 0, .4), 0), 1), round(pmax(x + rnorm(n, 0, .6), 0), 1))
  cont[cbind(sample(n, 8), sample(3, 8, replace = TRUE))] <- NA
  cont[1:3, ] <- 0
  list(three = three, cont = cont)
}

test_that("alpha and its interval match the dense computation at every level", {
  cs <- alpha_cases()
  for (level in c("nominal", "ordinal", "interval", "ratio")) {
    for (nm in names(cs)) {
      ag <- hr_agreement(coders = cs[[nm]], level = level, B = 300, seed = 7L)
      cm <- harnessr:::coder_matrix(cs[[nm]], level)
      ref <- dense_alpha(cm$values, level, cm$categories, B = 300, seed = 7L)
      expect_equal(ag$alpha, ref$alpha, tolerance = 1e-10, info = paste(level, nm))
      st <- ag$stats[ag$stats$statistic == "Krippendorff's alpha", ]
      expect_equal(c(st$lower, st$upper), ref$ci, tolerance = 1e-10, info = paste(level, nm))
      expect_equal(unname(unclass(ag$table)), ref$coincidence, tolerance = 1e-12,
                   info = paste(level, nm))
    }
  }
})

test_that("small blocks give the same interval as one block", {
  cs <- alpha_cases()
  levels <- c("nominal", "ordinal", "interval", "ratio")
  run <- function() lapply(levels, function(level) {
    hr_agreement(coders = cs$cont, level = level, B = 120, seed = 3L)$stats
  })
  whole <- run()
  testthat::local_mocked_bindings(.hr_alpha_block = 700, .package = "harnessr")
  expect_equal(run(), whole, tolerance = 1e-12)
})

test_that("no K by K block per item is kept", {
  set.seed(1)
  x <- round(runif(100), 3); y <- round(x + rnorm(100, 0, .05), 3)
  cm <- harnessr:::coder_matrix(cbind(x, y), "interval")
  ka <- harnessr:::kripp_alpha(cm$values, "interval", cm$categories)
  expect_null(ka$per_unit)
  K <- length(cm$categories)
  expect_gt(K, 150)
  # Long form: at most two rows per item here, and four pairs.
  expect_lte(length(ka$units$eu), 200)
  expect_lte(length(ka$units$pw), 400)
  expect_lt(as.numeric(utils::object.size(ka$units)), 100 * K * K * 8 / 50)
})

test_that("continuous scores scale with the labels, not their square", {
  skip_on_cran()
  set.seed(2)
  n <- 3000
  x <- runif(n); y <- x + rnorm(n, 0, .05)
  t0 <- proc.time()[["elapsed"]]
  ag <- hr_agreement(x, y, level = "interval", B = 200)
  # The dense computation needed about 200 Gb here and stopped.
  expect_lt(proc.time()[["elapsed"]] - t0, 60)
  expect_equal(ag$n, n)
  st <- ag$stats[ag$stats$statistic == "Krippendorff's alpha", ]
  expect_true(st$lower < ag$alpha && ag$alpha < st$upper)
  # Interval alpha in closed form from the pair differences.
  d_o <- sum((x - y)^2) * 2 / (2 * n)
  v <- c(x, y)
  d_e <- 2 * sum((v - mean(v))^2) * (2 * n) / (2 * n * (2 * n - 1))
  expect_equal(ag$alpha, 1 - d_o / d_e, tolerance = 1e-10)
})

test_that("a replicate with one value only has no alpha, at every level", {
  units <- harnessr:::kripp_units(rbind(c(1L, 1L), c(2L, 3L), c(3L, 3L)), 3L)
  counts <- cbind(c(3, 0, 0), c(0, 0, 3), c(1, 1, 1))
  for (level in c("nominal", "ordinal", "interval", "ratio")) {
    al <- harnessr:::kripp_weighted(units, counts, 3L, level, c(0.1, 0.7, 1.3))
    expect_equal(is.na(al), c(TRUE, TRUE, FALSE), info = level)
  }
})

test_that("identical ratings and too few items are still reported as before", {
  same <- hr_agreement(coders = matrix(2.5, 40, 2), level = "interval", B = 50)
  expect_true(is.na(same$alpha))
  expect_match(paste(same$notes, collapse = " "), "Every value is the same")
  few <- hr_agreement(coders = cbind(c(1, 2, 3), c(1, 2, 4)), level = "interval", B = 50)
  expect_true(is.na(few$alpha))
  expect_equal(few$n, 3L)
  one <- hr_agreement(coders = cbind(c(1, NA, 3, 2), c(NA, 2, 4, 2)), level = "ratio", B = 0)
  expect_equal(one$n, 2L)
  expect_equal(one$dropped, 2L)
})

test_that("interval alpha keeps its digits when close scores sit on a large offset", {
  set.seed(7)
  base <- matrix(sample(0:1, 100, TRUE), 50)
  ref <- hr_agreement(coders = base, level = "interval", B = 200, seed = 1)
  ref_st <- ref$stats[ref$stats$statistic == "Krippendorff's alpha", ]
  shifted <- list(1e9 + base * 1e-6, 1.7e9 + base * 1e-5, 1e12 + base * 1e-3,
                  1.7e9 + base * 1e-3, -1e9 + base * 1e-6)
  for (m in shifted) {
    # Alpha at the interval level does not change with a shift or a scale.
    ag <- hr_agreement(coders = m, level = "interval", B = 200, seed = 1)
    st <- ag$stats[ag$stats$statistic == "Krippendorff's alpha", ]
    expect_equal(ag$alpha, ref$alpha, tolerance = 1e-8)
    expect_equal(c(st$lower, st$upper), c(ref_st$lower, ref_st$upper), tolerance = 1e-8)
  }
})

test_that("perfect coder agreement gives no bootstrap interval", {
  x <- rep(1:2, 30)
  a <- hr_agreement(coders = cbind(x, x, x), B = 200)
  expect_equal(a$alpha, 1)
  expect_true(all(is.na(a$stats$lower)) && all(is.na(a$stats$upper)))
  expect_match(a$notes[1], "agreed on every pair")
})

test_that("an ordinal label outside the coders' factor levels is an error", {
  lab <- rep(c("none", "some", "most"), 20)
  a <- factor(ifelse(lab == "some", "most", lab), levels = c("none", "most"))
  expect_error(hr_agreement(data.frame(a, b = lab), level = "ordinal", B = 0),
               "some", class = "gr_bad_setting")
  # Nominal agreement needs no order, and a text column within the levels is fine.
  expect_s3_class(hr_agreement(data.frame(a, b = lab), B = 0), "hr_agreement")
  full <- factor(lab, levels = c("none", "some", "most"))
  expect_equal(hr_agreement(data.frame(full, b = lab), level = "ordinal", B = 0)$alpha, 1)
})

test_that("an integer and a double label of the same value are one category", {
  i <- rep(c(100000L, 200000L), 20)
  expect_equal(hr_agreement(i, as.numeric(i), B = 0)$po, 1)
  expect_equal(hr_agreement(data.frame(i, as.numeric(i)), level = "ordinal", B = 0)$alpha, 1)
  people <- data.frame(a = i, b = i, c = i)
  expect_equal(suppressWarnings(hr_alt_test(as.numeric(i), people, expertise = "skilled"))$rho, 1)
})
