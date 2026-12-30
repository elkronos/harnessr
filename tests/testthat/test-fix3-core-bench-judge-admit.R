# test-fix3-core-bench-judge-admit.R: admission reads the record's cluster
# bootstrap intervals, and holds an alternative annotator test to registered
# terms.

f3a_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?",
                  mode = "grade", orders = 2)
}

# 200 labels in 20 documents. The judge misses every positive in 3 of them.
f3a_clustered <- function() {
  cl <- rep(sprintf("doc%02d", 1:20), each = 10)
  human <- rep(c(TRUE, FALSE), 100)
  judge <- human
  judge[cl %in% c("doc01", "doc02", "doc03") & human] <- FALSE
  list(labels = data.frame(judge = judge, human = human, consistent = TRUE), cluster = cl)
}

f3a_validation <- function(reg = NULL) {
  set.seed(3)
  human <- rep(c(TRUE, FALSE), c(100, 100))
  judge <- ifelse(runif(200) < 0.97, human, !human)
  hr_judge_validate(f3a_config(), data.frame(judge = judge, human = human, consistent = TRUE),
                    B = 200, registration = reg)
}

# Random labels against four annotators on 80 items: a judge that should fail.
f3a_alt <- function(...) {
  set.seed(4)
  gold <- sample(c("a", "b", "c"), 80, replace = TRUE)
  people <- sapply(1:4, function(j) ifelse(runif(80) < 0.9, gold,
                                           sample(c("a", "b", "c"), 80, TRUE)))
  colnames(people) <- paste0("r", 1:4)
  hr_alt_test(sample(c("a", "b", "c"), 80, replace = TRUE), people, ...)
}

f3a_good_alt <- function(...) {
  set.seed(3)
  gold <- sample(c("a", "b", "c"), 80, replace = TRUE)
  noisy <- function(p) ifelse(runif(80) < p, gold, sample(c("a", "b", "c"), 80, TRUE))
  people <- sapply(1:4, function(j) noisy(0.75))
  hr_alt_test(noisy(0.95), people, ...)
}

test_that("admission tests the cluster bootstrap bound where it is the smaller one", {
  d <- f3a_clustered()
  v <- hr_judge_validate(f3a_config(), d$labels, cluster = d$cluster)
  cl <- v$clustered
  sens_cl <- cl$lower[cl$statistic == "sensitivity"]
  expect_gte(v$sensitivity$lower, 0.75)
  expect_lt(sens_cl, 0.75)
  a <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.9, swap_max = 0.1)
  expect_false(a$admitted)
  expect_identical(a$conditions$result[1], "fail")
  expect_equal(a$conditions$value[1], sens_cl)
  expect_match(a$conditions$reason[1], "cluster bootstrap interval (20 clusters)", fixed = TRUE)
  expect_match(a$conditions$reason[1], "below the Wilson interval's", fixed = TRUE)
  # Specificity is 1 in every cluster: the bootstrap gives no interval, and the
  # Wilson one is read.
  expect_equal(a$conditions$value[2], v$specificity$lower)
  expect_match(a$conditions$reason[2], "lower bound of the Wilson interval", fixed = TRUE)
  expect_match(a$conditions$reason[2], "cluster bootstrap gave no interval", fixed = TRUE)
  # The admission still round trips through its JSON.
  expect_identical(harnessr:::admission_read(unclass(as_json(a)))$record_sha256,
                   a$record_sha256)
})

test_that("clustered = FALSE reads the earlier intervals and says so", {
  d <- f3a_clustered()
  v <- hr_judge_validate(f3a_config(), d$labels, cluster = d$cluster)
  a <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.9, swap_max = 0.1, clustered = FALSE)
  expect_true(a$admitted)
  expect_equal(a$conditions$value[1], v$sensitivity$lower)
  expect_match(a$conditions$reason[1], "was not read (`clustered = FALSE`)", fixed = TRUE)
  expect_error(hr_judge_admit(v, sens_min = 0.75, spec_min = 0.9, clustered = NA),
               class = "gr_bad_setting")
})

test_that("a record without clusters is admitted as before, with the same reason", {
  d <- f3a_clustered()
  v <- hr_judge_validate(f3a_config(), d$labels)
  a <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.9, swap_max = 0.1)
  expect_true(a$admitted)
  expect_identical(a$conditions$reason[1],
                   sprintf("lower bound of the Wilson interval %.3f is at or above 0.75",
                           v$sensitivity$lower))
})

test_that("an alt test run at a looser epsilon or q than the limit is not tested", {
  reg <- hr_judge_registration(sens_min = 0.75, spec_min = 0.70, claim = "replacement",
                               route = "alt_test")
  v <- f3a_validation(reg)
  honest <- f3a_alt(expertise = "skilled")
  loose <- f3a_alt(expertise = "skilled", epsilon = 0.99)
  expect_false(honest$passed)
  expect_true(loose$passed)
  a <- hr_judge_admit(v, reg, alt_test = loose)
  expect_false(a$admitted)
  expect_identical(a$conditions$result[4], "not tested")
  expect_match(a$conditions$reason[4], "epsilon 0.99, above the rule of thumb 0.15 for skilled",
               fixed = TRUE)
  expect_identical(hr_judge_admit(v, reg, alt_test = honest)$conditions$result[4], "fail")
  # q is chosen at test time too.
  loose_q <- f3a_good_alt(expertise = "skilled", q = 0.5)
  aq <- hr_judge_admit(v, reg, alt_test = loose_q)
  expect_identical(aq$conditions$result[4], "not tested")
  expect_match(aq$conditions$reason[4], "q = 0.5, above its default 0.05", fixed = TRUE)
  # A test at the rule of thumb passes, and the reason says what is not checked.
  ok <- hr_judge_admit(v, reg, alt_test = f3a_good_alt(expertise = "skilled"))
  expect_true(ok$admitted)
  expect_match(ok$conditions$reason[4], "names neither the judge nor its labels", fixed = TRUE)
})

test_that("a registration can name the alt test's epsilon and q", {
  reg <- hr_judge_registration(0.75, 0.70, claim = "replacement", route = "alt_test",
                               alt_epsilon = 0.1, alt_q = 0.5)
  expect_identical(reg$alt_epsilon, 0.1)
  expect_identical(reg$alt_q, 0.5)
  back <- hr_judge_registration_read(unclass(as_json(reg)))
  expect_identical(back$alt_epsilon, 0.1)
  expect_identical(back$alt_q, 0.5)
  expect_identical(back$record_sha256, reg$record_sha256)
  expect_output(print(reg), "epsilon at most 0.1, its q at most 0.5", fixed = TRUE)
  v <- f3a_validation(reg)
  # Skilled's rule of thumb, 0.15, is above the registered 0.1.
  a <- hr_judge_admit(v, reg, alt_test = f3a_good_alt(expertise = "skilled"))
  expect_identical(a$conditions$result[4], "not tested")
  expect_match(a$conditions$reason[4], "above the limit 0.1 (`alt_epsilon`)", fixed = TRUE)
  # At the registered epsilon, with the registered q, the test is read.
  b <- hr_judge_admit(v, reg, alt_test = f3a_good_alt(expertise = "skilled", epsilon = 0.1,
                                                      q = 0.5))
  expect_true(b$conditions$result[4] %in% c("pass", "fail"))
  # The earlier behaviour stays reachable: a registered loose epsilon admits.
  wide <- hr_judge_registration(0.75, 0.70, claim = "replacement", route = "alt_test",
                                alt_epsilon = 0.99)
  expect_true(hr_judge_admit(f3a_validation(wide), wide,
                             alt_test = f3a_alt(expertise = "skilled", epsilon = 0.99))$admitted)
  # The same terms may be given post hoc in `...`.
  p <- hr_judge_admit(f3a_validation(), sens_min = 0.75, spec_min = 0.70,
                      claim = "replacement", route = "alt_test", alt_epsilon = 0.99,
                      alt_test = f3a_alt(expertise = "skilled", epsilon = 0.99))
  expect_true(p$admitted)
  expect_identical(p$timing, "post hoc")
})

test_that("alt_epsilon and alt_q are checked and belong to the alt_test route", {
  bad <- function(...) expect_error(hr_judge_registration(0.8, 0.8, ...),
                                    class = "gr_bad_setting")
  bad(alt_epsilon = 0.1)
  bad(claim = "replacement", route = "ceiling", alt_q = 0.05)
  bad(claim = "replacement", route = "alt_test", alt_epsilon = 1)
  bad(claim = "replacement", route = "alt_test", alt_epsilon = "0.1")
  bad(claim = "replacement", route = "alt_test", alt_q = 0)
  expect_error(hr_judge_admit(f3a_validation(), sens_min = 0.75, spec_min = 0.7,
                              alt_epsilon = 0.2), class = "gr_bad_setting")
  # A registration without them keeps the body, and so the hash, it had.
  reg <- hr_judge_registration(0.8, 0.8, claim = "replacement", route = "alt_test")
  expect_false(any(c("alt_epsilon", "alt_q") %in% names(harnessr:::registration_body(reg))))
  # A file with a bad value is refused.
  good <- hr_judge_registration(0.8, 0.8, claim = "replacement", route = "alt_test",
                                alt_epsilon = 0.1)
  body <- harnessr:::registration_body(good)
  body$alt_epsilon <- 1.5
  env <- harnessr:::envelope_make("harnessr-judge-registration", 1L, body,
                                  sha256_field = "record_sha256")
  expect_error(hr_judge_registration_read(harnessr:::canonical_json(env)),
               class = "hr_file_invalid")
})

test_that("an alt test edited by hand is refused", {
  reg <- hr_judge_registration(sens_min = 0.75, spec_min = 0.70, claim = "replacement",
                               route = "alt_test")
  v <- f3a_validation(reg)
  honest <- f3a_alt(expertise = "skilled")
  edited <- honest
  edited$passed <- TRUE
  expect_error(hr_judge_admit(v, reg, alt_test = edited), class = "hr_alt_test_inconsistent")
  edited <- honest
  edited$omega <- 1
  edited$passed <- TRUE
  expect_error(hr_judge_admit(v, reg, alt_test = edited), class = "hr_alt_test_inconsistent")
  edited$per_annotator$rejected <- TRUE
  expect_error(hr_judge_admit(v, reg, alt_test = edited), class = "hr_alt_test_inconsistent")
  edited <- honest
  edited$per_annotator <- NULL
  expect_error(hr_judge_admit(v, reg, alt_test = edited), class = "hr_alt_test_inconsistent")
  expect_no_error(hr_judge_admit(v, reg, alt_test = honest))
})
