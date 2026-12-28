# Statistics that must not depend on rounding noise, blanks or how a number
# is stored.

grade_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?", mode = "grade")
}

test_that("a blank human label is missing, not a negative", {
  cfg <- grade_config()
  human <- rep(c("pass", "fail", NA), c(60, 60, 40))
  judge <- rep(c("pass", "fail", "fail"), c(60, 60, 40))
  judge[61:80] <- "pass"
  blank <- replace(human, is.na(human), "")
  with_na <- hr_judge_validate(cfg, data.frame(judge, human), B = 0)
  with_blank <- hr_judge_validate(cfg, data.frame(judge, human = blank), B = 0)
  expect_equal(with_blank$n_neg, 60L)
  expect_equal(with_blank$n_dropped, 40L)
  expect_equal(with_blank$specificity, with_na$specificity)
  spaces <- hr_judge_validate(cfg, data.frame(judge, human = factor(sub("^$", " ", blank))), B = 0)
  expect_equal(spaces$n_neg, 60L)
  # Twenty real negatives do not become sixty.
  few <- data.frame(judge = rep(c("pass", "fail"), c(60, 60)),
                    human = rep(c("pass", "fail", ""), c(60, 20, 40)))
  expect_error(hr_judge_validate(cfg, few, B = 0), class = "hr_judge_too_few_labels")
})

test_that("a human label outside the judge's grades is said to count as negative", {
  cfg <- grade_config()
  d <- data.frame(judge = rep(c("pass", "fail"), c(60, 60)),
                  human = rep(c("Pass", "pass", "fail"), c(3, 57, 60)))
  expect_warning(v <- hr_judge_validate(cfg, d, B = 0), "\"Pass\"", class = "hr_label_off_scale")
  expect_equal(v$n_pos, 57L)
  d$human <- rep(c("pass", "fail"), c(60, 60))
  expect_no_warning(hr_judge_validate(cfg, d, B = 0))
  pair <- hr_judge_config("mock-model", "Which is better?", mode = "pairwise")
  tie <- data.frame(judge = rep(c("A", "B"), c(60, 60)),
                    human = rep(c("A", "B", "tie"), c(60, 40, 20)))
  expect_no_warning(hr_judge_validate(pair, tie, B = 0, positive = "A"))
})

test_that("agreement and the alternative annotator test treat a blank as missing", {
  x <- rep(c("in", "out", ""), c(20, 20, 60))
  y <- x
  y[1:6] <- "out"
  y[41:42] <- "in"
  xn <- replace(x, x == "", NA)
  yn <- replace(y, y == "", NA)
  expect_equal(hr_agreement(x, y, B = 0)$kappa, hr_agreement(xn, yn, B = 0)$kappa)
  expect_equal(hr_agreement(coders = cbind(x, y), B = 0)$alpha,
               hr_agreement(coders = cbind(xn, yn), B = 0)$alpha)
  set.seed(1)
  g <- sample(c("a", "b"), 80, TRUE)
  H <- cbind(p1 = g, p2 = g, p3 = g)
  H[1:40, ] <- ""
  expect_equal(hr_alt_test(g, H, "skilled")$n_items, 40)
})

test_that("a blank benchmark label leaves the item unlabelled", {
  ref <- hr_reference(list(q1 = "Q1", q2 = "Q2"), labels = c("Paris", ""), cluster = c("a", "b"),
                      split = "test")
  b <- hr_benchmark(hr_arm("a", function(item, ctx) "Paris"), ref, runs = 1,
                    client = hr_mock_client(function(messages, params) "x"))
  expect_identical(b$correct, c(TRUE, NA))
})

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
