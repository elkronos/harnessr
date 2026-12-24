# test-fix5-agreement-numbers.R: a number held as text or as a factor level
# is the same label as the number.

test_that("round numbers agree whatever type each rater's labels have", {
  y <- rep(c(3e5, 4e5, 1e-4), 10)
  forms <- list(double = y, factor = factor(y), text = as.character(y))
  for (a in names(forms)) for (b in names(forms)) {
    ag <- hr_agreement(forms[[a]], forms[[b]], B = 0)
    expect_identical(ag$po, 1, info = paste(a, b))
    expect_length(ag$categories, 3L)
    if ("double" %in% c(a, b)) {
      expect_setequal(ag$categories, c("300000", "400000", "0.0001"))
    }
    ka <- hr_agreement(coders = data.frame(a = forms[[a]], b = forms[[b]]), B = 0)
    expect_identical(ka$po, 1, info = paste("coders", a, b))
  }
  whole <- rep(c(3e5, 4e5), 10)
  expect_identical(hr_agreement(as.integer(whole), whole, B = 0)$po, 1)
  expect_identical(hr_agreement(factor(whole), as.integer(whole), B = 0)$po, 1)
  # Two spellings of one number are one level.
  two <- hr_agreement(factor(c("300000", "3e+05", "4e+05")), c(3e5, 3e5, 4e5), B = 0)
  expect_identical(two$po, 1)
  expect_length(two$categories, 2L)
})

test_that("`positive` given as a number names a factor's level", {
  f <- factor(rep(c(3e5, 4e5), 10))
  ag <- hr_agreement(f, f, positive = 3e5, B = 0)
  expect_identical(ag$positive, "300000")
  expect_identical(ag$po, 1)
  expect_error(hr_agreement(f, f, positive = 5e5, B = 0), "not one of the labels",
               class = "gr_bad_setting")
})

test_that("an ordinal factor keeps its order when a number is rewritten", {
  f <- factor(rep(c(1e5, 2e5, 1e6), 12), levels = c(1e6, 2e5, 1e5))
  ag <- hr_agreement(f, rep(c(1e5, 2e5, 1e6), 12), level = "ordinal", B = 0)
  expect_identical(ag$categories, c("1000000", "200000", "100000"))
  expect_identical(ag$po, 1)
})

test_that("hr_alt_test() compares annotators and model by the number", {
  y <- rep(c(3e5, 4e5), 30)
  for (as_label in list(factor, as.character)) {
    people <- data.frame(a = as_label(y), b = as_label(y), c = as_label(y))
    expect_identical(hr_alt_test(y, people, expertise = "expert")$omega, 1)
  }
})

test_that("labels stay as given when no rater gave numbers", {
  ag <- hr_agreement(c("1e+05", "x", "100000"), c("1e+05", "y", "1e+05"), B = 0)
  expect_equal(ag$po, 1 / 3)
  expect_true(all(c("1e+05", "100000") %in% ag$categories))
  # With numbers, only a number in R's own form is rewritten.
  mixed <- hr_agreement(c("1e5", "grade 2", "7"), c(1e5, 2, 7), B = 0)
  expect_equal(mixed$po, 1 / 3)
  expect_true(all(c("1e5", "grade 2") %in% mixed$categories))
})

test_that("the help of hr_ht_estimate() names a method hr_prop_ci() takes", {
  page <- test_path("..", "..", "man", "hr_ht_estimate.Rd")
  skip_if_not(file.exists(page))
  text <- paste(readLines(page), collapse = " ")
  named <- regmatches(text, regexec("method *= *\"([^\"]+)\"", text))[[1]][2]
  expect_identical(named, "clopper_pearson")
  expect_s3_class(hr_prop_ci(2, 20, method = named), "data.frame")
})
