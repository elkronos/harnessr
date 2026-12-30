# test-core-scores-views.R: the views built from an hr_scores table
# (R/core-bench-scores.R): hr_scores_coders(), hr_scores_consensus(),
# hr_scores_agreement() and hr_scores_judge_labels().

views_scores <- function(item, rater, value, scale = NULL) {
  hr_scores(data.frame(item_id = item, rater_id = rater, value = value,
                       stringsAsFactors = FALSE), scale = scale)
}

# Five items, three raters, one score missing. q1 is unanimous, q2 a 2 to 1
# majority, q3 a three-way split, q4 a tie between two raters, q5 one rater.
views_panel <- function() {
  views_scores(item = c("q1", "q1", "q1", "q2", "q2", "q2", "q3", "q3", "q3", "q4", "q4", "q5"),
               rater = c("ana", "ben", "cy", "ana", "ben", "cy", "ana", "ben", "cy", "ana", "ben",
                         "cy"),
               value = c("a", "a", "a", "a", "b", "a", "a", "b", "c", "b", "c", "c"),
               scale = c("a", "b", "c"))
}

test_that("hr_scores_coders() puts each score in its item's row and its rater's column", {
  s <- views_scores(item = c("q2", "q1", "q2", "q3", "q1"),
                    rater = c("ben", "ana", "ana", "ben", "ben"),
                    value = c("fail", "pass", "pass", "fail", "pass"),
                    scale = c("pass", "fail"))
  m <- hr_scores_coders(s)
  expect_true(is.matrix(m))
  expect_identical(dimnames(m), list(c("q2", "q1", "q3"), c("ben", "ana")))
  expect_identical(unname(m["q2", ]), c("fail", "pass"))
  expect_identical(unname(m["q1", ]), c("pass", "pass"))
  expect_identical(unname(m["q3", ]), c("fail", NA))
})

test_that("hr_scores_coders() keeps numbers as numbers", {
  s <- views_scores(item = c("q1", "q1", "q2"), rater = c("r1", "r2", "r1"),
                    value = c("4", "5", "3"), scale = "numeric")
  m <- hr_scores_coders(s)
  expect_type(m, "double")
  expect_identical(m["q1", "r2"], 5)
  expect_true(is.na(m["q2", "r2"]))
})

test_that("the views refuse anything but an hr_scores table", {
  plain <- data.frame(item_id = "q1", rater_id = "r1", value = "a")
  expect_error(hr_scores_coders(plain), class = "gr_bad_setting")
  expect_error(hr_scores_consensus(plain), class = "gr_bad_setting")
  expect_error(hr_scores_agreement(plain), class = "gr_bad_setting")
})

test_that("a majority consensus gives NA on a tie and counts it", {
  cons <- hr_scores_consensus(views_panel())
  expect_s3_class(cons, "hr_scores_consensus")
  expect_named(cons, c("item_id", "value", "n_raters", "consensus_from", "conflict"))
  expect_identical(cons$item_id, c("q1", "q2", "q3", "q4", "q5"))
  expect_identical(cons$value, c("a", "a", NA, NA, "c"))
  expect_identical(cons$n_raters, c(3L, 3L, 3L, 2L, 1L))
  expect_identical(cons$consensus_from,
                   c("unanimous", "majority", "none", "none", "one rater"))
  expect_identical(cons$conflict, c(FALSE, FALSE, TRUE, TRUE, FALSE))
  expect_identical(attr(cons, "rule"), "majority")
  expect_identical(attr(cons, "conflicts"), 2L)
  expect_identical(attr(cons, "disagreements"), 3L)
  out <- capture.output(print(cons))
  expect_match(out[1], "5 items, rule \"majority\"", fixed = TRUE)
  expect_match(out[2], "raters disagreed on 3; 2 left NA as a conflict", fixed = TRUE)
})

test_that("half the raters is not a majority", {
  s <- views_scores(item = rep("q1", 4), rater = c("r1", "r2", "r3", "r4"),
                    value = c("a", "a", "b", "c"))
  cons <- hr_scores_consensus(s)
  expect_true(is.na(cons$value))
  expect_true(cons$conflict)
})

test_that("a unanimous consensus leaves every disagreement NA", {
  cons <- hr_scores_consensus(views_panel(), "unanimous")
  expect_identical(cons$value, c("a", NA, NA, NA, "c"))
  expect_identical(attr(cons, "conflicts"), 3L)
})

test_that("adjudication settles ties, and an unsettled conflict gives NA, not an error", {
  s <- views_panel()
  cons <- hr_scores_consensus(s, "adjudicated",
                              adjudication = data.frame(item_id = c("q3", "q4"),
                                                        value = c("b", NA)))
  expect_identical(cons$value, c("a", NA, "b", NA, "c"))
  expect_identical(cons$consensus_from,
                   c("unanimous", "none", "adjudicated", "none", "one rater"))
  expect_identical(cons$conflict, c(FALSE, TRUE, FALSE, TRUE, FALSE))
  expect_identical(attr(cons, "conflicts"), 2L)
  # A named vector works too, and no adjudication at all is not an error.
  named <- hr_scores_consensus(s, "adjudicated", adjudication = c(q4 = "c", q2 = "a", q3 = "a"))
  expect_identical(named$value, c("a", "a", "a", "c", "c"))
  expect_identical(attr(named, "conflicts"), 0L)
  none <- hr_scores_consensus(s, "adjudicated")
  expect_identical(attr(none, "conflicts"), 3L)
  expect_true(all(is.na(none$value[2:4])))
})

test_that("an adjudicated value replaces an agreed one", {
  cons <- hr_scores_consensus(views_panel(), "adjudicated", adjudication = c(q1 = "b"))
  expect_identical(cons$value[1], "b")
  expect_identical(cons$consensus_from[1], "adjudicated")
})

test_that("a numeric adjudication stays a number", {
  s <- views_scores(item = c("q1", "q1"), rater = c("r1", "r2"), value = c("4", "2"),
                    scale = "numeric")
  cons <- hr_scores_consensus(s, "adjudicated", adjudication = c(q1 = "3"))
  expect_identical(cons$value, 3)
  expect_error(hr_scores_consensus(s, "adjudicated", adjudication = c(q1 = "three")),
               class = "gr_bad_setting")
})

test_that("a bad adjudication is refused", {
  s <- views_panel()
  expect_error(hr_scores_consensus(s, "majority", adjudication = c(q3 = "a")),
               "adjudicated", class = "gr_bad_setting")
  expect_error(hr_scores_consensus(s, "adjudicated", adjudication = c(q9 = "a")),
               "q9", class = "gr_bad_setting")
  expect_error(hr_scores_consensus(s, "adjudicated", adjudication = c(q3 = "z")),
               "off the scale", class = "gr_bad_setting")
  expect_error(hr_scores_consensus(s, "adjudicated",
                                   adjudication = data.frame(item_id = c("q3", "q3"),
                                                             value = c("a", "b"))),
               "twice", class = "gr_bad_setting")
  expect_error(hr_scores_consensus(s, "adjudicated", adjudication = list("a")),
               class = "gr_bad_setting")
})

# 40 items, three raters, ana and cy missing one item each.
views_agree_data <- function() {
  set.seed(11)
  truth <- sample(c("low", "mid", "high"), 40, replace = TRUE)
  noisy <- function(p) ifelse(runif(40) < p, truth, sample(c("low", "mid", "high"), 40, TRUE))
  m <- cbind(ana = noisy(0.9), ben = noisy(0.8), cy = noisy(0.7))
  rownames(m) <- sprintf("i%02d", 1:40)
  m["i03", "ana"] <- NA
  m["i07", "cy"] <- NA
  m
}

views_long <- function(m) {
  ok <- which(!is.na(m), arr.ind = TRUE)
  ok <- ok[order(ok[, 1], ok[, 2]), , drop = FALSE]
  data.frame(item_id = rownames(m)[ok[, 1]], rater_id = colnames(m)[ok[, 2]],
             value = m[ok], stringsAsFactors = FALSE)
}

test_that("hr_scores_agreement() equals hr_agreement() on the hand-built matrix", {
  m <- views_agree_data()
  s <- hr_scores(views_long(m), scale = c("low", "mid", "high"))
  expect_identical(hr_scores_coders(s), m)
  got <- hr_scores_agreement(s, B = 200, seed = 3)
  want <- hr_agreement(coders = m, B = 200, seed = 3)
  expect_identical(got$level, "nominal")
  expect_equal(got$alpha, want$alpha)
  expect_equal(got$stats, want$stats)
  expect_equal(got$table, want$table)
  expect_false(is.na(got$alpha))
})

test_that("hr_scores_agreement() takes the level from the scale", {
  m <- views_agree_data()
  long <- views_long(m)
  r <- hr_rubric("How much of the source does the summary keep?",
                 levels = c("high", "mid", "low"), scale = "ordinal", pass_levels = "high")
  s <- hr_scores(long, scale = r)
  got <- hr_scores_agreement(s, B = 0)
  fac <- as.data.frame(lapply(seq_len(ncol(m)), function(j) {
    factor(m[, j], levels = c("high", "mid", "low"))
  }))
  want <- hr_agreement(coders = fac, level = "ordinal", B = 0)
  expect_identical(got$level, "ordinal")
  expect_equal(got$alpha, want$alpha)
  # Ranked by the rubric's levels, not alphabetically.
  alpha_sorted <- hr_agreement(coders = m, level = "ordinal", B = 0)$alpha
  expect_false(isTRUE(all.equal(got$alpha, alpha_sorted)))
  # An explicit level wins.
  expect_identical(hr_scores_agreement(s, level = "nominal", B = 0)$level, "nominal")

  num <- matrix(c(1, 2, 3, 4, 5)[match(m, c("low", "mid", "high"))], nrow = nrow(m),
                dimnames = dimnames(m))
  sn <- hr_scores(views_long(num), scale = "numeric")
  gn <- hr_scores_agreement(sn, B = 0)
  expect_identical(gn$level, "interval")
  expect_equal(gn$alpha, hr_agreement(coders = num, level = "interval", B = 0)$alpha)
})

test_that("the coders matrix feeds hr_alt_test() with known answers", {
  ids <- sprintf("i%02d", 1:60)
  gold <- rep(c("a", "b", "c", "d"), 15)
  long <- data.frame(item_id = rep(ids, 3), rater_id = rep(c("r1", "r2", "r3"), each = 60),
                     value = rep(gold, 3), stringsAsFactors = FALSE)
  s <- hr_scores(long)
  m <- hr_scores_coders(s)
  # A model that gives every person's label represents them as well as each
  # of them does the others: W_human - W_model is 0 on every item, below
  # epsilon, so every annotator's test rejects.
  same <- hr_alt_test(gold, m, expertise = "skilled")
  expect_true(same$passed)
  expect_identical(same$omega, 1)
  expect_identical(same$rho, 1)
  expect_identical(same$per_annotator$annotator, c("r1", "r2", "r3"))
  expect_identical(same$per_annotator$n, rep(60L, 3))
  # A model that is always wrong never matches: the difference is 1 on every
  # item, so no test rejects.
  wrong <- hr_alt_test(rep("z", 60), m, expertise = "skilled")
  expect_false(wrong$passed)
  expect_identical(wrong$omega, 0)
  expect_identical(wrong$rho, 0)
  # The same answer as from the matrix written by hand, missing scores and all.
  long2 <- long[-c(5, 67), ]
  s2 <- hr_scores(long2[sample(nrow(long2)), ])
  m2 <- hr_scores_coders(s2)[ids, c("r1", "r2", "r3")]
  hand <- matrix(rep(gold, 3), ncol = 3, dimnames = list(ids, c("r1", "r2", "r3")))
  hand[5, "r1"] <- NA
  hand[7, "r2"] <- NA
  expect_identical(m2, hand)
  set.seed(1)
  model <- ifelse(runif(60) < 0.8, gold, "z")
  expect_equal(hr_alt_test(model, m2, expertise = "crowd"),
               hr_alt_test(model, hand, expertise = "crowd"))
})

views_rubric <- function() {
  hr_rubric("Does the response give the reference's answer?")
}

views_judge_scores <- function(scale) {
  ids <- sprintf("q%03d", 1:110)
  truth <- rep(c("pass", "fail"), 55)
  b <- truth
  b[c(3, 4)] <- c("fail", "pass")
  long <- data.frame(item_id = rep(ids, 2), rater_id = rep(c("ana", "ben"), each = 110),
                     value = c(truth, b), stringsAsFactors = FALSE)
  list(scores = hr_scores(long, scale = scale), ids = ids, truth = truth)
}

test_that("hr_scores_judge_labels() builds the table hr_judge_validate() takes", {
  r <- views_rubric()
  cfg <- hr_judge_config("mock-judge", r, mode = "grade")
  d <- views_judge_scores(r)
  verdicts <- data.frame(item_id = rev(d$ids), judge = rev(d$truth),
                         stringsAsFactors = FALSE)
  verdicts <- rbind(verdicts, data.frame(item_id = "q999", judge = "pass"))
  lab <- hr_scores_judge_labels(d$scores, verdicts, judge_config = cfg)
  expect_named(lab, c("item_id", "judge", "human", "config_hash"))
  expect_identical(lab$item_id, c(rev(d$ids), "q999"))
  # q003 and q004 are 1 to 1 splits, so they have no human label.
  human <- d$truth
  human[3:4] <- NA
  expect_identical(lab$human, c(rev(human), NA))
  expect_identical(unique(lab$config_hash), cfg$hash)
  expect_identical(attr(lab, "rule"), "majority")
  expect_identical(attr(lab, "conflicts"), 2L)
  expect_identical(attr(lab, "unscored"), 1L)
  expect_identical(attr(lab, "not_judged"), 0L)
  expect_identical(attr(lab, "rubric_check"), "matched")
  v <- hr_judge_validate(cfg, lab, B = 0)
  expect_identical(v$n, 108L)
  expect_identical(v$n_dropped, 3L)
  expect_equal(v$sensitivity$estimate, 1)
  # An adjudicated consensus settles the two splits.
  cons <- hr_scores_consensus(d$scores, "adjudicated",
                              adjudication = c(q003 = "pass", q004 = "fail"))
  lab2 <- hr_scores_judge_labels(d$scores, verdicts, consensus = cons, judge_config = cfg)
  expect_identical(attr(lab2, "conflicts"), 0L)
  expect_identical(sum(is.na(lab2$human)), 1L)
})

test_that("a rubric configuration refuses scores on another rubric or on none", {
  r <- views_rubric()
  cfg <- hr_judge_config("mock-judge", r, mode = "grade")
  verdicts <- data.frame(item_id = "q001", judge = "pass")
  other <- hr_rubric("Is the response complete?")
  on_other <- views_judge_scores(other)$scores
  expect_error(hr_scores_judge_labels(on_other, verdicts, judge_config = cfg),
               "another rubric", class = "hr_scores_rubric_mismatch")
  unhashed <- views_judge_scores(c("pass", "fail"))$scores
  expect_error(hr_scores_judge_labels(unhashed, verdicts, judge_config = cfg),
               "not checked against one", class = "hr_scores_rubric_mismatch")
})

test_that("a string-rubric configuration accepts unhashed scores and says no check was possible", {
  cfg <- hr_judge_config("mock-judge", "Is the response right?", mode = "grade")
  d <- views_judge_scores(c("pass", "fail"))
  verdicts <- data.frame(item_id = d$ids, judge = d$truth)
  expect_message(lab <- hr_scores_judge_labels(d$scores, verdicts, judge_config = cfg),
                 "no rubric check was possible", class = "hr_scores_no_rubric_check")
  expect_identical(attr(lab, "rubric_check"), "none")
  expect_identical(nrow(lab), 110L)
  v <- hr_judge_validate(cfg, lab, B = 0)
  expect_identical(v$n, 108L)
})

test_that("hr_scores_judge_labels() reads a list of hr_judge() results", {
  r <- views_rubric()
  steady <- hr_mock_client(function(messages, params) '{"verdict": "pass", "reason": "."}')
  # Says "pass" when the reference comes first and "fail" otherwise.
  swayed <- hr_mock_client(function(messages, params) {
    txt <- messages[[2]]$content
    first <- regexpr("Reference answer:", txt, fixed = TRUE) <
      regexpr("Response to grade:", txt, fixed = TRUE)
    sprintf('{"verdict": "%s", "reason": "."}', if (first) "pass" else "fail")
  })
  j1 <- hr_judge("The answer is 4.", steady, mode = "grade", reference = "4", rubric = r)
  j2 <- hr_judge("The answer is 5.", swayed, mode = "grade", reference = "4", rubric = r)
  cfg <- hr_judge_config(steady$model, r, mode = "grade")
  s <- views_scores(item = c("q1", "q1", "q2", "q2", "q3"), rater = c("a", "b", "a", "b", "a"),
                    value = c("pass", "pass", "fail", "fail", "pass"), scale = r)
  lab <- hr_scores_judge_labels(s, list(q1 = j1, q2 = j2), judge_config = cfg)
  expect_named(lab, c("item_id", "judge", "human", "consistent", "config_hash"))
  expect_identical(lab$judge, c("pass", NA))
  expect_identical(lab$human, c("pass", "fail"))
  expect_identical(lab$consistent, c(TRUE, FALSE))
  expect_identical(lab$config_hash, rep(cfg$hash, 2))
  expect_identical(attr(lab, "not_judged"), 1L)
  # An outcome column gives `consistent` the same way.
  df <- data.frame(item_id = c("q1", "q2", "q3"), judge = c("pass", NA, NA),
                   outcome = c("answered", "unresolved", "failed"))
  expect_identical(hr_scores_judge_labels(s, df, judge_config = cfg)$consistent,
                   c(TRUE, FALSE, NA))
})

test_that("hr_scores_judge_labels() refuses bad input", {
  r <- views_rubric()
  cfg <- hr_judge_config("mock-judge", r, mode = "grade")
  s <- views_judge_scores(r)$scores
  ok <- data.frame(item_id = "q001", judge = "pass")
  expect_error(hr_scores_judge_labels(s, ok), "judge_config", class = "gr_bad_setting")
  expect_error(hr_scores_judge_labels(s, data.frame(item_id = c("q1", "q1"), judge = "pass"),
                                      judge_config = cfg),
               "twice", class = "gr_bad_setting")
  expect_error(hr_scores_judge_labels(s, data.frame(id = "q1"), judge_config = cfg),
               class = "gr_bad_setting")
  expect_error(hr_scores_judge_labels(s, list(q1 = "pass"), judge_config = cfg),
               class = "gr_bad_setting")
  expect_error(hr_scores_judge_labels(s, ok, consensus = 3, judge_config = cfg),
               class = "gr_bad_setting")
  other <- views_scores(item = "q001", rater = "x", value = "pass", scale = r)
  expect_error(hr_scores_judge_labels(s, ok, consensus = hr_scores_consensus(other),
                                      judge_config = cfg),
               "other scores", class = "gr_bad_setting")
})

test_that("a reference built from scores works, and a locked one still refuses additions", {
  s <- views_panel()
  cons <- hr_scores_consensus(s, "adjudicated", adjudication = c(q2 = "a", q3 = "b", q4 = "c"))
  ref <- hr_reference(cons$item_id, labels = cons$value, cluster = cons$item_id,
                      split = "test", coders = hr_scores_coders(s))
  expect_s3_class(ref, "hr_reference")
  expect_identical(ref$ids, c("q1", "q2", "q3", "q4", "q5"))
  expect_identical(unlist(ref$labels, use.names = FALSE), c("a", "a", "b", "c", "c"))
  expect_identical(names(ref$coders), c("ana", "ben", "cy"))
  expect_identical(ref$coders["q4", "cy"], NA_character_)
  expect_identical(ref$coders["q3", "ben"], "b")
  harnessr:::reference_lock(ref, "bench-1")
  more <- views_scores(item = c("q6", "q6", "q6"), rater = c("ana", "ben", "cy"),
                       value = c("a", "a", "b"), scale = c("a", "b", "c"))
  more_cons <- hr_scores_consensus(more)
  expect_error(hr_reference_add(ref, more_cons$item_id, labels = more_cons$value,
                                cluster = "q6", split = "test",
                                coders = hr_scores_coders(more)),
               class = "hr_reference_locked")
  # Building a new reference from all the scores works.
  both <- hr_scores(rbind(as.data.frame(unclass(s))[, c("item_id", "rater_id", "value")],
                          as.data.frame(unclass(more))[, c("item_id", "rater_id", "value")]),
                    scale = c("a", "b", "c"))
  all_cons <- hr_scores_consensus(both, "adjudicated",
                                  adjudication = c(q2 = "a", q3 = "b", q4 = "c"))
  fresh <- hr_reference(all_cons$item_id, labels = all_cons$value, cluster = all_cons$item_id,
                        split = "test", coders = hr_scores_coders(both))
  expect_identical(length(fresh$ids), 6L)
  expect_false(isTRUE(fresh$.lock$locked))
})

test_that("verdicts and adjudications in 64-bit integers are read as their values", {
  s <- views_scores(item = c("1", "1", "2"), rater = c("a", "b", "a"), value = c(1, 2, 3),
                    scale = "numeric")
  adj <- data.frame(item_id = 1)
  adj$item_id <- as_int64(1)
  adj$value <- as_int64(2)
  expect_identical(hr_scores_consensus(s, "adjudicated", adjudication = adj)$value, c(2, 3))
  cfg <- hr_judge_config("mock-judge", "Right?", mode = "grade")
  judged <- data.frame(row = 1:2)
  judged$item_id <- as_int64(1:2)
  judged$judge <- as_int64(c(4, 5))
  judged$consistent <- as_int64(c(1, NA))
  got <- suppressMessages(hr_scores_judge_labels(s, judged, judge_config = cfg))
  expect_identical(got$item_id, c("1", "2"))
  expect_identical(got$judge, c(4, 5))
  expect_identical(got$consistent, c(TRUE, NA))
})

test_that("part of a scores table keeps its scale however it is taken", {
  s <- views_scores(item = rep(sprintf("q%02d", 1:40), 3), rater = rep(c("a", "b", "c"), each = 40),
                    value = rep_len(c(1, 2, 3, 5, 4, 2, 1), 120), scale = "numeric")
  rows <- s$rater_id != "c"
  want <- hr_scores_agreement(s[rows, ], B = 0)
  expect_identical(want$level, "interval")
  for (part in list(subset(s, rater_id != "c"), s[rows, names(s)], s[names(s)][rows, ],
                    subset(s, rater_id != "c", select = c(item_id, rater_id, value)))) {
    expect_s3_class(part, "hr_scores")
    expect_identical(attr(part, "scale"), "numeric")
    expect_identical(attr(part, "source_sha256"), attr(s, "source_sha256"))
    expect_identical(hr_scores_agreement(part, B = 0)$alpha, want$alpha)
  }
  expect_output(print(subset(s, rater_id != "c")), "scale: numeric")
  # Without the fixed columns it is a table like any other.
  few <- s[c("item_id", "value")]
  expect_identical(class(few), "data.frame")
  expect_null(attr(few, "scale"))
  expect_identical(class(s[1:2, c("item_id", "value")]), "data.frame")
  expect_identical(s[, "value"], s$value)
  expect_identical(s[1:2, "item_id", drop = FALSE]$item_id, c("q01", "q02"))
})

test_that("a consensus of another column of the same file is refused", {
  f <- withr::local_tempfile(fileext = ".csv")
  d <- data.frame(item_id = rep(c("q1", "q2"), 2), rater_id = rep(c("a", "b"), each = 2),
                  acc = "pass", flu = "fail")
  write.csv(d, f, row.names = FALSE)
  acc <- hr_scores_read(f, value = "acc", scale = c("pass", "fail"))
  flu <- hr_scores_read(f, value = "flu", scale = c("pass", "fail"))
  cfg <- hr_judge_config("mock-judge", "Right?", mode = "grade")
  judged <- data.frame(item_id = c("q1", "q2"), judge = "pass")
  pair <- function(s, cons) suppressMessages(hr_scores_judge_labels(s, judged, cons, judge_config = cfg))
  expect_error(pair(acc, hr_scores_consensus(flu)), "other scores", class = "gr_bad_setting")
  expect_error(pair(acc, hr_scores_consensus(acc[acc$rater_id == "a", ])), "other scores",
               class = "gr_bad_setting")
  # The order of the rows makes no difference, nor when the file was read.
  again <- hr_scores_read(f, value = "acc", scale = c("pass", "fail"), source = "again")
  expect_identical(pair(acc, hr_scores_consensus(again[4:1, ]))$human, c("pass", "pass"))
  # One made before the scores had a hash of their own is known by its file.
  old <- hr_scores_consensus(acc)
  attr(old, "scores_sha256") <- NULL
  expect_identical(pair(acc, old)$human, c("pass", "pass"))
  attr(old, "source_sha256") <- "other"
  expect_error(pair(acc, old), "other scores", class = "gr_bad_setting")
})

test_that("some rows of a consensus table print the counts of those rows", {
  s <- hr_scores(data.frame(item_id = rep(c("q1", "q2", "q3"), each = 3),
                            rater_id = rep(c("ana", "ben", "cy"), 3),
                            value = c("pass", "pass", "fail", "pass", "fail", "unsure",
                                      "fail", "fail", "fail")),
                 scale = c("pass", "fail", "unsure"))
  cons <- hr_scores_consensus(s)
  second <- function(x) capture.output(print(x))[2]
  expect_identical(second(cons), "  raters disagreed on 2; 1 left NA as a conflict")
  expect_identical(second(cons[!cons$conflict, ]), paste0("  0 left NA as a conflict; raters ",
                                                          "disagreed on 2 of the 3 items of the full table"))
  expect_match(second(cons[cons$conflict, ]), "^  1 left NA as a conflict; ")
})

test_that("agreement at the interval and ratio levels reads a whole-number scale as numbers", {
  truth <- rep(1:5, 8)
  long <- data.frame(item_id = rep(sprintf("q%02d", 1:40), 2), rater_id = rep(c("ana", "ben"), each = 40),
                     value = c(truth, pmin(5, truth + rep(c(0, 0, 1), length.out = 40))))
  whole <- hr_scores(long, scale = 1:5)
  number <- hr_scores(long, scale = "numeric")
  grades <- hr_scores(long, scale = hr_rubric("How well?", levels = 5:1, scale = "ordinal",
                                              pass_levels = 5:4))
  for (level in c("interval", "ratio")) {
    want <- hr_scores_agreement(number, level, B = 100)
    expect_equal(hr_scores_agreement(whole, level, B = 100), want)
    expect_equal(hr_scores_agreement(grades, level, B = 100), want)
  }
  # A scale with a value that is no number is still refused.
  long$value <- ifelse(long$value > 3, "high", "1")
  expect_error(hr_scores_agreement(hr_scores(long, scale = c("1", "high")), "interval"),
               "needs numeric labels", class = "gr_bad_setting")
  expect_error(hr_scores_agreement(whole, "cardinal"))
})
