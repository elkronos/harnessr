# test-judge-validation-file.R: the fields a validation record stores beside
# its statistics, the "harnessr-judge-validation" file, and what the scorer,
# the check and a revalidation do with a record read from one.

# 60 human positives of which the judge calls 54 positive, 60 negatives of
# which it calls 12 positive; the first 6 items changed with the order.
vf_labels <- function() {
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- c(rep(TRUE, 54), rep(FALSE, 6), rep(TRUE, 12), rep(FALSE, 48))
  data.frame(judge = judge, human = human,
             consistent = c(rep(FALSE, 6), rep(TRUE, 114)))
}

vf_config <- function(model = "mock-model", ...) {
  hr_judge_config(model, "Does the response give the reference's answer?",
                  mode = "grade", ...)
}

# Validation times fixed, so a record's `hash` is known.
vf_fixed_time <- function(env = parent.frame()) {
  local_mocked_bindings(utc_stamp = function(x = Sys.time()) "2026-01-02T03:04:05Z",
                        .package = "harnessr", .env = env)
}

test_that("a new record stores how it was made and keeps the hash it had before", {
  vf_fixed_time()
  cfg <- vf_config()
  v <- hr_judge_validate(cfg, vf_labels(), B = 200, seed = 7)
  expect_identical(v$B, 200L)
  expect_identical(v$seed, 7)
  expect_identical(c(v$n_pos_min, v$n_neg_min), c(50L, 50L))
  expect_identical(v$positive, TRUE)
  expect_identical(v$origin, "session")
  expect_null(v$task)
  # The label table as canonical JSON, written out by hand.
  tf <- function(x) paste0("[", paste(ifelse(x, "true", "false"), collapse = ","), "]")
  lab <- vf_labels()
  table_text <- sprintf('{"consistent":%s,"human":%s,"judge":%s}',
                        tf(lab$consistent), tf(lab$human), tf(lab$judge))
  expect_identical(v$labels_sha256,
                   digest::digest(table_text, algo = "sha256", serialize = FALSE))
  # The hashes a record made at 27b9ca8, before these fields, had with the
  # same labels, settings and time.
  expect_identical(cfg$hash, "76e45eaf9cc6a64276303986ef0047e925a74cf3f98cba9f1569d3cef014f258")
  expect_identical(v$hash, "de1b9fbb1ea9b02a6f82b5b976099989ebfd997594455ebc8132e83671bb2172")
  expect_identical(hr_judge_validate(cfg, vf_labels())$hash,
                   "00d55a1e793fc9c87cab9740931a976205648335b5b088de052199bd29147b09")
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  v5 <- hr_judge_validate(c5, data.frame(judge = j, human = h), B = 0, task = "summaries")
  expect_identical(v5$hash, "a486f31e6811e845db8737da24790d97d45b98a802e85c9892137a96d2eceeb6")
  expect_identical(v5$positive, c("5", "4"))
  expect_identical(v5$task, "summaries")
  expect_true(hr_judge_valid(v5, c5))

  # A label that changes gives another labels_sha256; so does a value of
  # another type.
  lab$judge[1] <- FALSE
  expect_false(identical(hr_judge_validate(cfg, lab, B = 0)$labels_sha256, v$labels_sha256))
  chr <- vf_labels()
  chr$extra_column <- "ignored"
  expect_identical(hr_judge_validate(cfg, chr, B = 200, seed = 7)$labels_sha256,
                   v$labels_sha256)
  expect_error(hr_judge_validate(cfg, vf_labels(), task = ""), class = "gr_bad_setting")
  expect_error(hr_judge_validate(cfg, vf_labels(), task = c("a", "b")),
               class = "gr_bad_setting")
})
