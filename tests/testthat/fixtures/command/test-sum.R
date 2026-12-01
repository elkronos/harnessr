testthat::test_that("adds up", {
  testthat::expect_equal(1 + 1, 3)
})
testthat::test_that("stops", {
  stop("no sum here\nsecond line")
})
testthat::test_that("passes", {
  testthat::expect_true(TRUE)
})
testthat::test_that("skips", {
  testthat::skip("not today")
})
