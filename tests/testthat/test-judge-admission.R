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
