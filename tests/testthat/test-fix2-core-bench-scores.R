# Numeric ids in hr_scores() and its views: every different number stays a
# different id, and a number too large to be exact is refused.

test_that("large whole-number item ids stay apart", {
  d <- data.frame(item_id = c(1e15, 1e15 + 1, 1e15 + 2),
                  rater_id = c("ana", "ben", "cy"),
                  value = c("pass", "fail", "fail"))
  s <- hr_scores(d)
  expect_identical(s$item_id, c("1000000000000000", "1000000000000001", "1000000000000002"))
  expect_identical(nrow(hr_scores_coders(s)), 3L)
})

test_that("large ids from one rater are not a repeated score", {
  d <- data.frame(item_id = c(1e15, 1e15 + 1, 1e15 + 2), rater_id = "ana",
                  value = c("pass", "fail", "fail"))
  s <- hr_scores(d)
  expect_identical(length(unique(s$item_id)), 3L)
  top <- 2^53 - 1
  s <- hr_scores(data.frame(item_id = c(top, top - 1, -top), rater_id = "ana", value = "pass"))
  expect_identical(s$item_id, c("9007199254740991", "9007199254740990", "-9007199254740991"))
})

test_that("large numeric rater ids stay apart", {
  d <- data.frame(item_id = "q1", rater_id = c(1e15, 1e15 + 1), value = c("pass", "fail"))
  s <- hr_scores(d)
  expect_identical(s$rater_id, c("1000000000000000", "1000000000000001"))
})

test_that("small numeric ids read as before", {
  d <- data.frame(item_id = c(123456, 7, 1.5, 0.1), rater_id = c(1L, 2L, 3L, 4L), value = "pass")
  s <- hr_scores(d)
  expect_identical(s$item_id, c("123456", "7", "1.5", "0.1"))
  expect_identical(s$rater_id, c("1", "2", "3", "4"))
})

test_that("fractional ids that differ stay apart", {
  d <- data.frame(item_id = c(0.1 + 0.2, 0.3), rater_id = "ana", value = "pass")
  s <- hr_scores(d)
  expect_identical(length(unique(s$item_id)), 2L)
  expect_true("0.3" %in% s$item_id)
  expect_identical(as.numeric(s$item_id), d$item_id)
})

test_that("an id of 2^53 or more is refused, row by row", {
  d <- data.frame(item_id = c(2^53, 2^53 + 2, 5), rater_id = "ana", value = "pass")
  e <- tryCatch(hr_scores(d), hr_bad_scores = function(e) e)
  expect_s3_class(e, "hr_bad_scores")
  expect_identical(e$problems$row, 1:2)
  expect_true(all(grepl("too large", e$problems$reason, fixed = TRUE)))
  expect_match(e$problems$reason[1], "`item_id`", fixed = TRUE)
  # The same number twice is one problem per row, not also a repeated score.
  d <- data.frame(item_id = c(1e17, 1e17), rater_id = "ana", value = "pass")
  e <- tryCatch(hr_scores(d), hr_bad_scores = function(e) e)
  expect_identical(nrow(e$problems), 2L)
  d <- data.frame(item_id = "q1", rater_id = c(1e17, 3), value = "pass")
  e <- tryCatch(hr_scores(d), hr_bad_scores = function(e) e)
  expect_identical(e$problems$row, 1L)
  expect_match(e$problems$reason, "`rater_id`", fixed = TRUE)
  # As text the same ids are fine.
  s <- hr_scores(data.frame(item_id = c("9007199254740992", "9007199254740993"),
                            rater_id = "ana", value = "pass"))
  expect_identical(nrow(s), 2L)
})

test_that("a dropped row with a too-large id is not a problem", {
  d <- data.frame(item_id = c(1e17, 5), rater_id = "ana", value = "pass",
                  status = c("draft", "done"))
  s <- hr_scores(d, status = "status", keep_status = "done")
  expect_identical(s$item_id, "5")
})

test_that("large whole-number values are written digit for digit", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "ana", value = c(1e15, 1e15 + 1))
  s <- hr_scores(d, scale = c(1e15, 1e15 + 1))
  expect_identical(s$value, c("1000000000000000", "1000000000000001"))
})

test_that("adjudication and judged match large numeric ids", {
  ids <- c(1e15, 1e15 + 1)
  d <- data.frame(item_id = rep(ids, 2), rater_id = rep(c("ana", "ben"), each = 2),
                  value = c("pass", "pass", "pass", "fail"))
  s <- hr_scores(d, scale = c("pass", "fail"))
  con <- hr_scores_consensus(s, rule = "adjudicated",
                             adjudication = data.frame(item_id = ids[2], value = "fail"))
  expect_identical(con$value[con$item_id == "1000000000000001"], "fail")
  expect_error(hr_scores_consensus(s, rule = "adjudicated",
                                   adjudication = data.frame(item_id = 1e17, value = "fail")),
               "too large", class = "gr_bad_setting")
  jd <- scores_judged(data.frame(item_id = ids, judge = c("pass", "fail")))
  expect_identical(jd$item_id, c("1000000000000000", "1000000000000001"))
  expect_error(scores_judged(data.frame(item_id = c(1e17, 1), judge = "pass")),
               "too large", class = "gr_bad_setting")
})
