# test-judge-admission.R: validation design support (inclusion
# probabilities, the human ceiling, a registration's hash in the record), the
# judge registration and its file, and admission for a claim.

# 60 human positives of which the judge calls 54 positive, 60 negatives of
# which it calls 12 positive; the first 6 items changed with the order.
ja_labels <- function() {
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- c(rep(TRUE, 54), rep(FALSE, 6), rep(TRUE, 12), rep(FALSE, 48))
  data.frame(judge = judge, human = human,
             consistent = c(rep(FALSE, 6), rep(TRUE, 114)))
}

ja_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?",
                  mode = "grade")
}

ja_fixed_time <- function(stamp = "2026-01-02T03:04:05Z", env = parent.frame()) {
  local_mocked_bindings(utc_stamp = function(x = Sys.time()) stamp,
                        .package = "harnessr", .env = env)
}

# The fields and hashes a default record had at a58d00b, before this batch,
# with the same labels, settings and validation time.
ja_main_fields <- c("config_hash", "config", "n", "n_pos", "n_neg", "n_unresolved",
                    "n_dropped", "kappa", "sensitivity", "specificity", "sens_halfwidth",
                    "swap_inconsistency", "agreement", "conf", "validated_at", "B", "seed",
                    "n_pos_min", "n_neg_min", "positive", "labels_sha256", "origin", "hash")

test_that("a default record keeps the fields, hash and record_sha256 it had on main", {
  ja_fixed_time()
  cfg <- ja_config()
  v <- hr_judge_validate(cfg, ja_labels(), B = 200, seed = 7)
  expect_identical(names(v), ja_main_fields)
  expect_identical(v$hash, "de1b9fbb1ea9b02a6f82b5b976099989ebfd997594455ebc8132e83671bb2172")
  expect_identical(jsonlite::parse_json(unclass(as_json(v, pretty = FALSE)))$record_sha256,
                   "1ba4d265e8869ee2202bb745e46f9a61d0ab0626afed0eefd42a90dd10bd4bc5")
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  v5 <- hr_judge_validate(c5, data.frame(judge = j, human = h), B = 0, task = "summaries")
  expect_identical(v5$hash, "a486f31e6811e845db8737da24790d97d45b98a802e85c9892137a96d2eceeb6")
  expect_identical(jsonlite::parse_json(unclass(as_json(v5, pretty = FALSE)))$record_sha256,
                   "b6828f9d5eda25f03c4c4317cbc19edc29a73b0e9a0106dc7f42f611a95331dc")
})

test_that("constant inclusion probabilities give the record made without them", {
  ja_fixed_time()
  cfg <- ja_config()
  v <- hr_judge_validate(cfg, ja_labels(), B = 200, seed = 7)
  expect_identical(hr_judge_validate(cfg, ja_labels(), B = 200, seed = 7,
                                     inclusion_prob = rep(0.25, 120)), v)
  expect_identical(hr_judge_validate(cfg, ja_labels(), B = 200, seed = 7,
                                     inclusion_prob = rep(1, 120)), v)
})

test_that("varying inclusion probabilities add labelled design-weighted rates", {
  ja_fixed_time()
  cfg <- ja_config()
  lab <- ja_labels()
  # The first 30 positives and the first 30 negatives were drawn at 0.2, the
  # rest at 0.8.
  pi <- rep(rep(c(0.2, 0.8), each = 30), 2)
  v0 <- hr_judge_validate(cfg, lab, B = 200, seed = 7)
  v <- hr_judge_validate(cfg, lab, B = 200, seed = 7, inclusion_prob = pi)
  w <- 1 / pi
  hit <- lab$judge & lab$human
  cr <- !lab$judge & !lab$human
  expect_equal(v$sensitivity_weighted$estimate, sum(w * hit) / sum(w * lab$human))
  expect_equal(v$specificity_weighted$estimate, sum(w * cr) / sum(w * !lab$human))
  expect_identical(v$sensitivity_weighted$n, 60L)
  expect_true(v$sensitivity_weighted$lower <= v$sensitivity_weighted$estimate)
  expect_true(v$specificity_weighted$upper >= v$specificity_weighted$estimate)
  # The weighted rates differ from the plain ones here, which stay as they were.
  expect_false(isTRUE(all.equal(v$sensitivity_weighted$estimate, v$sensitivity$estimate)))
  expect_identical(v$sensitivity, v0$sensitivity)
  expect_identical(v$hash, v0$hash)
  out <- capture.output(print(v))
  expect_true(any(grepl("design-weighted (inclusion probabilities vary", out, fixed = TRUE)))
  expect_true(any(grepl("sensitivity, weighted ratio:", out, fixed = TRUE)))
  expect_false(any(grepl("weighted", capture.output(print(v0)), fixed = TRUE)))
  # The file keeps them, and its record_sha256 covers them.
  path <- withr::local_tempfile(fileext = ".json")
  hr_judge_validation_save(v, path)
  back <- hr_judge_validation_read(path)
  expect_equal(back$sensitivity_weighted, v$sensitivity_weighted)
  expect_equal(back$specificity_weighted, v$specificity_weighted)
  expect_false(identical(back$record_sha256, hr_judge_validation_read(
    unclass(as_json(v0, pretty = FALSE)))$record_sha256))
  expect_true(hr_judge_valid(back, cfg))
})

test_that("NA inclusion probabilities, as a triage sample has, are refused", {
  cfg <- ja_config()
  pi <- rep(0.5, 120)
  pi[c(3, 90)] <- NA
  expect_error(hr_judge_validate(cfg, ja_labels(), B = 0, inclusion_prob = pi),
               class = "hr_judge_triage_sample")
  expect_error(hr_judge_validate(cfg, ja_labels(), B = 0, inclusion_prob = rep(0.5, 10)),
               class = "gr_bad_setting")
  expect_error(hr_judge_validate(cfg, ja_labels(), B = 0, inclusion_prob = rep(0, 120)),
               class = "gr_bad_setting")
  expect_error(hr_judge_validate(cfg, ja_labels(), B = 0, inclusion_prob = rep("a", 120)),
               class = "gr_bad_setting")
})
