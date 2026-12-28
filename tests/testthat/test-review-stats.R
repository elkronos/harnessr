# Statistics that must not depend on rounding noise, blanks or how a number
# is stored.

test_that("64-bit integer columns are read as their values", {
  # Built without bit64: the class stores the integer's bits in a double.
  i64 <- function(x) {
    bits <- lapply(x, function(v) writeBin(c(as.integer(v), if (v < 0) -1L else 0L), raw(),
                                           endian = "little"))
    structure(readBin(unlist(bits), "double", n = length(x), endian = "little"),
              class = "integer64")
  }
  expect_identical(harnessr:::plain_int64(i64(c(1, 0, -7, 42))), c(1, 0, -7, 42))
  y <- rep(c(1, 0, 0, 1, 1), 20)
  expect_equal(hr_ht_estimate(i64(y), rep(0.25, 100), estimand = "total", B = 0)$estimate,
               hr_ht_estimate(y, rep(0.25, 100), estimand = "total", B = 0)$estimate)
  x <- rep(1:4, 25)
  z <- rep(c(1:4, 2, 1, 3, 4), length.out = 100)
  expect_equal(hr_agreement(i64(x), z, B = 0)$kappa, hr_agreement(x, z, B = 0)$kappa)
  ref <- hr_reference(list(q1 = "a", q2 = "b"), labels = i64(c(42, 7)), cluster = c("a", "b"))
  expect_equal(unlist(ref$labels, use.names = FALSE), c(42, 7))
})
