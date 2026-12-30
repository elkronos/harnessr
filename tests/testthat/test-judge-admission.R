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

# The saved form of a record, without the fields that name the package
# version or hash the floating-point text, so it compares across platforms.
ja_saved_body <- function(x) {
  body <- jsonlite::parse_json(unclass(as_json(x, pretty = FALSE)))
  body[setdiff(names(body), c("record_sha256", "harnessr"))]
}

# The saved records main writes for the two settings below. Each file was
# written where its record_sha256 equals the value main gives on Linux
# (1ba4d265... and b6828f9d...). record_sha256 hashes the numbers as text, and
# the last digits of a bootstrap or Wilson bound can differ between platforms,
# so the files are compared with a tolerance in place of that hash.
ja_main_body <- function(file) {
  body <- jsonlite::read_json(test_path("fixtures", "judge-admission", file))
  body[setdiff(names(body), c("record_sha256", "harnessr"))]
}

test_that("a default record keeps the fields, hash and saved form it had on main", {
  ja_fixed_time()
  cfg <- ja_config()
  v <- hr_judge_validate(cfg, ja_labels(), B = 200, seed = 7)
  expect_identical(names(v), ja_main_fields)
  expect_identical(v$hash, "de1b9fbb1ea9b02a6f82b5b976099989ebfd997594455ebc8132e83671bb2172")
  expect_equal(ja_saved_body(v), ja_main_body("default-record.json"), tolerance = 1e-9)
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  v5 <- hr_judge_validate(c5, data.frame(judge = j, human = h), B = 0, task = "summaries")
  expect_identical(v5$hash, "a486f31e6811e845db8737da24790d97d45b98a802e85c9892137a96d2eceeb6")
  expect_equal(ja_saved_body(v5), ja_main_body("default-record-ordinal.json"),
               tolerance = 1e-9)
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

# The labels as grade text, and people's scores on `n` double-labelled items:
# `a` and `b` score every item (a fixed pair) unless `third` takes the second
# score on the items it names. `b` differs from `a` on the items in `off`.
ja_text_labels <- function() {
  lab <- ja_labels()
  lab$judge <- ifelse(lab$judge, "pass", "fail")
  lab$human <- ifelse(lab$human, "pass", "fail")
  lab
}

ja_ceiling <- function(n = 60, off = c(2, 9, 33), third = integer(0), scale = c("pass", "fail")) {
  ids <- sprintf("d%02d", seq_len(n))
  truth <- rep(c("pass", "fail"), length.out = n)
  other <- truth
  off <- off[off <= n]
  other[off] <- ifelse(truth[off] == "pass", "fail", "pass")
  second <- ifelse(seq_len(n) %in% third, "c", "b")
  hr_scores(data.frame(item_id = c(ids, ids, "single"), rater_id = c(rep("a", n), second, "a"),
                       value = c(truth, other, "pass")), scale = scale)
}

test_that("a fixed pair gives the human kappa on the same binary collapse", {
  ja_fixed_time()
  cfg <- ja_config()
  lab <- ja_text_labels()
  v0 <- hr_judge_validate(cfg, lab, B = 200, seed = 7)
  v <- hr_judge_validate(cfg, lab, B = 200, seed = 7, ceiling = ja_ceiling())
  expect_identical(v$ceiling_design, "fixed pair")
  expect_identical(v$n_ceiling, 60L)
  expect_identical(v$ceiling_raters, c("a", "b"))
  expect_null(v$human_alpha)
  # Cohen's kappa by hand: 57 of 60 agree; each rater has 30 or so passes.
  s <- ja_ceiling()
  a <- s$value[s$rater_id == "a" & s$item_id != "single"] == "pass"
  b <- s$value[s$rater_id == "b"] == "pass"
  po <- mean(a == b)
  pe <- mean(a) * mean(b) + mean(!a) * mean(!b)
  expect_equal(v$human_kappa$estimate, (po - pe) / (1 - pe))
  expect_true(v$human_kappa$lower < v$human_kappa$estimate)
  # The judge's own figures do not move, nor does the session hash.
  expect_identical(v$kappa, v0$kappa)
  expect_identical(v$hash, v0$hash)
  out <- capture.output(print(v))
  expect_true(any(grepl("human ceiling: kappa", out, fixed = TRUE)))
  expect_false(any(grepl("flag:", out, fixed = TRUE)))
  # The file keeps the ceiling.
  back <- hr_judge_validation_read(unclass(as_json(v, pretty = FALSE)))
  for (f in c("ceiling_design", "n_ceiling", "ceiling_raters")) {
    expect_identical(back[[f]], v[[f]], info = f)
  }
  expect_equal(back$human_kappa, v$human_kappa)
  expect_true(hr_judge_valid(back, cfg))
})

test_that("rotating raters give a labelled alpha and leave the ceiling untested", {
  cfg <- ja_config()
  v <- hr_judge_validate(cfg, ja_text_labels(), B = 200, seed = 7,
                         ceiling = ja_ceiling(third = 31:60))
  expect_identical(v$ceiling_design, "rotating")
  expect_identical(v$ceiling_raters, c("a", "b", "c"))
  expect_null(v$human_kappa)
  expect_true(is.finite(v$human_alpha$estimate))
  out <- capture.output(print(v))
  expect_true(any(grepl("human ceiling: not tested", out, fixed = TRUE)))
  expect_true(any(grepl("Krippendorff's alpha (not kappa)", out, fixed = TRUE)))
  back <- hr_judge_validation_read(unclass(as_json(v, pretty = FALSE)))
  expect_equal(back$human_alpha, v$human_alpha)
  expect_null(back$human_kappa)
})

test_that("a ceiling under 50 items is flagged with its width and under 30 refused", {
  cfg <- ja_config()
  v <- hr_judge_validate(cfg, ja_text_labels(), B = 200, seed = 7,
                         ceiling = ja_ceiling(n = 40))
  out <- capture.output(print(v))
  width <- v$human_kappa$upper - v$human_kappa$lower
  flag <- sprintf(paste("flag: 40 items is under the 50 the ceiling design asks for;",
                        "the interval is %.3f wide"), width)
  expect_true(any(grepl(flag, out, fixed = TRUE)))
  expect_error(hr_judge_validate(cfg, ja_text_labels(), B = 0, ceiling = ja_ceiling(n = 29)),
               class = "hr_judge_ceiling_too_small")
  expect_silent(hr_judge_validate(cfg, ja_text_labels(), B = 0, ceiling = ja_ceiling(n = 30)))
})

test_that("a ceiling must be scores on the scale and rubric of the labels", {
  cfg <- ja_config()
  expect_error(hr_judge_validate(cfg, ja_text_labels(), B = 0, ceiling = data.frame(x = 1)),
               class = "gr_bad_setting")
  # Logical labels count TRUE as positive, and no pass/fail score is TRUE.
  expect_error(hr_judge_validate(cfg, ja_labels(), B = 0, ceiling = ja_ceiling()),
               class = "gr_bad_setting")
  r <- hr_rubric("Does the response give the reference's answer?")
  rc <- hr_judge_config("mock-model", r, mode = "grade")
  expect_error(hr_judge_validate(rc, ja_text_labels(), B = 0, ceiling = ja_ceiling()),
               class = "hr_scores_rubric_mismatch")
  v <- hr_judge_validate(rc, ja_text_labels(), B = 0, ceiling = ja_ceiling(scale = r))
  expect_identical(v$ceiling_design, "fixed pair")
})

test_that("a registration has created_utc, a hash and a file that round trips", {
  ja_fixed_time("2026-01-01T00:00:00.000Z")
  reg <- hr_judge_registration(0.8, 0.75, task = "sums")
  expect_s3_class(reg, "hr_judge_registration")
  expect_identical(reg$created_utc, "2026-01-01T00:00:00.000Z")
  expect_identical(reg$claim, "scoring")
  expect_null(reg$route)
  expect_identical(c(reg$swap_max, reg$kappa_margin), c(0.10, 0.10))
  expect_match(reg$record_sha256, "^[0-9a-f]{64}$")
  txt <- unclass(as_json(reg, pretty = FALSE))
  obj <- jsonlite::parse_json(txt)
  expect_identical(obj$format, "harnessr-judge-registration")
  body <- obj[setdiff(names(obj), c("record_sha256", "harnessr"))]
  expect_identical(digest::digest(harnessr:::canonical_json(body), algo = "sha256",
                                  serialize = FALSE), reg$record_sha256)
  path <- withr::local_tempfile(fileext = ".json")
  hr_judge_registration_save(reg, path)
  back <- hr_judge_registration_read(path)
  expect_identical(back$origin, "file")
  expect_identical(back$record_sha256, reg$record_sha256)
  for (f in c("sens_min", "spec_min", "swap_max", "kappa_margin", "claim", "task",
              "created_utc")) {
    expect_identical(back[[f]], reg[[f]], info = f)
  }
  expect_identical(rawToChar(readBin(path, "raw", 1e6)), paste0(txt, "\n"))
  # A replacement claim keeps its route; the hash covers it.
  rep_reg <- hr_judge_registration(0.8, 0.75, claim = "replacement", route = "alt_test")
  expect_identical(rep_reg$route, "alt_test")
  expect_identical(hr_judge_registration_read(unclass(as_json(rep_reg)))$route, "alt_test")
  expect_true(any(grepl("alternative annotator test", capture.output(print(rep_reg)))))
  expect_true(any(grepl("specificity lower bound >= 0.75", capture.output(print(reg)),
                        fixed = TRUE)))
})

ja_validation_quick <- function() hr_judge_validate(ja_config(), ja_labels(), B = 0)

test_that("a registration refuses bad thresholds, a scoring route and a changed file", {
  expect_error(hr_judge_registration(1.2, 0.8), class = "gr_bad_setting")
  expect_error(hr_judge_registration(0.8, NA), class = "gr_bad_setting")
  expect_error(hr_judge_registration(0.8, 0.8, claim = "scoring", route = "ceiling"),
               class = "gr_bad_setting")
  expect_error(hr_judge_registration(0.8, 0.8, claim = "other"))
  reg <- hr_judge_registration(0.8, 0.8)
  txt <- unclass(as_json(reg, pretty = FALSE))
  bent <- sub('"sens_min":0.8', '"sens_min":0.5', txt, fixed = TRUE)
  expect_false(identical(bent, txt))
  expect_error(hr_judge_registration_read(bent), class = "hr_judge_registration_hash_mismatch")
  edited <- reg
  edited$sens_min <- 0.5
  path <- withr::local_tempfile(fileext = ".json")
  expect_error(hr_judge_registration_save(edited, path),
               class = "hr_judge_registration_hash_mismatch")
  expect_error(hr_judge_validate(ja_config(), ja_labels(), B = 0, registration = edited),
               class = "hr_judge_registration_hash_mismatch")
  expect_error(hr_judge_registration_read(unclass(as_json(ja_validation_quick()))),
               class = "hr_file_wrong_format")
})

test_that("a validation stores its registration's hash and the labels' import time", {
  ja_fixed_time()
  reg <- hr_judge_registration(0.8, 0.75)
  lab <- ja_labels()
  attr(lab, "imported_utc") <- "2026-01-01T12:00:00Z"
  v0 <- hr_judge_validate(ja_config(), ja_labels(), B = 200, seed = 7)
  v <- hr_judge_validate(ja_config(), lab, B = 200, seed = 7, registration = reg)
  expect_identical(v$registration_sha256, reg$record_sha256)
  expect_identical(v$labels_imported_utc, "2026-01-01T12:00:00Z")
  expect_identical(v$hash, v0$hash)
  back <- hr_judge_validation_read(unclass(as_json(v, pretty = FALSE)))
  expect_identical(back$registration_sha256, reg$record_sha256)
  expect_identical(back$labels_imported_utc, v$labels_imported_utc)
  expect_true(any(grepl(paste("registration: record_sha256", substr(reg$record_sha256, 1, 12)),
                        capture.output(print(v)), fixed = TRUE)))
  # Labels made from scores carry the time the scores were imported.
  s <- ja_ceiling()
  judged <- data.frame(item_id = sprintf("d%02d", 1:60), judge = rep(c("pass", "fail"), 30))
  pairs <- suppressMessages(hr_scores_judge_labels(s, judged, judge_config = ja_config()))
  expect_identical(attr(pairs, "imported_utc"), attr(s, "imported_utc"))
})

# A validation made at 2026-01-02 on labels imported at 2026-01-01 noon,
# under a registration made at midnight that morning.
ja_registered <- function(..., env = parent.frame()) {
  ja_fixed_time("2026-01-01T00:00:00.000Z", env = environment())
  reg <- hr_judge_registration(...)
  ja_fixed_time(env = environment())
  lab <- ja_text_labels()
  attr(lab, "imported_utc") <- "2026-01-01T12:00:00Z"
  list(reg = reg, lab = lab)
}

test_that("a scoring admission checks only sensitivity, specificity and swap", {
  r <- ja_registered(0.75, 0.65)
  ja_fixed_time()
  v <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, registration = r$reg)
  before <- v
  a <- hr_judge_admit(v, r$reg)
  expect_s3_class(a, "hr_judge_admission")
  expect_true(a$admitted)
  expect_identical(a$claim, "scoring")
  expect_null(a$route)
  expect_identical(a$conditions$condition, c("sensitivity", "specificity", "swap"))
  expect_identical(a$conditions$result, rep("pass", 3))
  expect_equal(a$conditions$value, c(v$sensitivity$lower, v$specificity$lower,
                                     v$swap_inconsistency$estimate))
  expect_identical(a$timing, "registered")
  expect_identical(a$thresholds_from, "registration")
  expect_match(a$timing_reason, "before the scores were imported at 2026-01-01T12:00:00Z",
               fixed = TRUE)
  expect_identical(a$registration_sha256, r$reg$record_sha256)
  expect_identical(a$validation_hash, v$hash)
  # Admission never changes the record.
  expect_identical(v, before)
  expect_true(hr_judge_valid(v, ja_config()))
  # A failing bound gives its reason.
  strict <- hr_judge_admit(v, sens_min = 0.85, spec_min = 0.65, swap_max = 0.04)
  expect_false(strict$admitted)
  expect_identical(strict$conditions$result, c("fail", "pass", "fail"))
  expect_match(strict$conditions$reason[1], "is below 0.85", fixed = TRUE)
  expect_match(strict$conditions$reason[3], "swap inconsistency 0.050 is above 0.04",
               fixed = TRUE)
  out <- capture.output(print(a))
  expect_match(out[1], "admitted for a scoring claim", fixed = TRUE)
  expect_true(any(grepl("ceiling: not measured", out, fixed = TRUE)))
})

test_that("thresholds given directly, or registered late, are labelled post hoc", {
  r <- ja_registered(0.75, 0.65)
  ja_fixed_time()
  v <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, registration = r$reg)
  direct <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.65)
  expect_identical(direct$timing, "post hoc")
  expect_identical(direct$thresholds_from, "arguments")
  expect_true(direct$admitted)
  expect_null(direct$registration_sha256)
  # A registration made after the scores were imported.
  ja_fixed_time("2026-01-01T18:00:00.000Z")
  late <- hr_judge_registration(0.75, 0.65)
  ja_fixed_time()
  v_late <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, registration = late)
  a <- hr_judge_admit(v_late, late)
  expect_identical(a$timing, "post hoc")
  expect_match(a$timing_reason, "after the scores were imported", fixed = TRUE)
  # A registration made after the record, with no import time recorded.
  plain <- hr_judge_validate(ja_config(), ja_text_labels(), B = 200, seed = 7)
  ja_fixed_time("2026-02-01T00:00:00.000Z")
  after <- hr_judge_registration(0.75, 0.65)
  expect_match(hr_judge_admit(plain, after)$timing_reason, "after the record", fixed = TRUE)
  # Another registration than the one the record was made under.
  other <- hr_judge_admit(v, after)
  expect_identical(other$timing, "post hoc")
  expect_match(other$timing_reason, "under another registration", fixed = TRUE)
  # A registration before the record, without an import time, says so.
  a2 <- hr_judge_admit(plain, r$reg)
  expect_identical(a2$timing, "registered")
  expect_match(a2$timing_reason, "no import time", fixed = TRUE)
})

test_that("a replacement admission needs the ceiling, within the margin", {
  r <- ja_registered(0.75, 0.65, kappa_margin = 0.10, claim = "replacement")
  v <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, registration = r$reg)
  a <- hr_judge_admit(v, r$reg)
  expect_false(a$admitted)
  expect_identical(a$route, "ceiling")
  expect_identical(a$conditions$condition, c("sensitivity", "specificity", "swap", "ceiling"))
  expect_identical(a$conditions$result[4], "not tested")
  expect_match(a$conditions$reason[4], "no human ceiling", fixed = TRUE)
  # A fixed pair: the judge's kappa of 0.7 against the people's.
  vc <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, ceiling = ja_ceiling(),
                          registration = r$reg)
  gap <- vc$kappa$estimate - vc$human_kappa$estimate
  expect_true(gap < -0.10)
  narrow <- hr_judge_admit(vc, r$reg)
  expect_false(narrow$admitted)
  expect_identical(narrow$conditions$result[4], "fail")
  expect_equal(narrow$conditions$value[4], gap)
  expect_equal(narrow$conditions$threshold[4], -0.10)
  wide <- hr_judge_admit(vc, sens_min = 0.75, spec_min = 0.65, kappa_margin = 0.25,
                         claim = "replacement")
  expect_true(wide$admitted)
  expect_identical(wide$conditions$result[4], "pass")
  # Raters that rotate leave the ceiling untested.
  vr <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7,
                          ceiling = ja_ceiling(third = 31:60))
  rot <- hr_judge_admit(vr, sens_min = 0.75, spec_min = 0.65, kappa_margin = 0.5,
                        claim = "replacement")
  expect_false(rot$admitted)
  expect_identical(rot$conditions$result[4], "not tested")
  expect_match(rot$conditions$reason[4], "raters rotate", fixed = TRUE)
  expect_true(any(grepl("ceiling: not supported (raters rotate",
                        capture.output(print(rot)), fixed = TRUE)))
  # A ceiling under 50 items says so in the reason.
  small <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, ceiling = ja_ceiling(n = 40))
  expect_match(hr_judge_admit(small, sens_min = 0.75, spec_min = 0.65,
                              claim = "replacement")$conditions$reason[4],
               "under the 50 the design asks for", fixed = TRUE)
})

test_that("the alternative annotator route says when there are fewer than 3 raters", {
  cfg <- ja_config()
  vc <- hr_judge_validate(cfg, ja_text_labels(), B = 200, seed = 7, ceiling = ja_ceiling())
  a <- hr_judge_admit(vc, sens_min = 0.75, spec_min = 0.65, claim = "replacement",
                      route = "alt_test")
  expect_identical(a$route, "alt_test")
  expect_identical(a$conditions$result[4], "not tested")
  expect_match(a$conditions$reason[4], "2 rater(s), fewer than the 3", fixed = TRUE)
  out <- capture.output(print(a))
  expect_true(any(grepl("alternative annotator test: not supported (2 rater(s)", out,
                        fixed = TRUE)))
  # A passing test admits on this route.
  set.seed(3)
  gold <- sample(c("a", "b", "c"), 80, replace = TRUE)
  noisy <- function(p) ifelse(runif(80) < p, gold, sample(c("a", "b", "c"), 80, TRUE))
  people <- sapply(1:4, function(j) noisy(0.75))
  alt <- hr_alt_test(noisy(0.95), people, expertise = "skilled")
  expect_true(alt$passed)
  ok <- hr_judge_admit(vc, alt_test = alt, sens_min = 0.75, spec_min = 0.65,
                       claim = "replacement", route = "alt_test")
  expect_true(ok$admitted)
  expect_match(ok$conditions$reason[4], "over 4 annotator(s)", fixed = TRUE)
  expect_error(hr_judge_admit(vc, alt_test = list(passed = TRUE), sens_min = 0.75,
                              spec_min = 0.65), class = "gr_bad_setting")
})

test_that("admit refuses unclear thresholds and changed records", {
  r <- ja_registered(0.75, 0.65)
  v <- hr_judge_validate(ja_config(), r$lab, B = 0, registration = r$reg)
  expect_error(hr_judge_admit(v), class = "gr_bad_setting")
  expect_error(hr_judge_admit(v, r$reg, sens_min = 0.5), class = "gr_bad_setting")
  expect_error(hr_judge_admit(v, sens_min = 0.5), class = "gr_bad_setting")
  expect_error(hr_judge_admit(v, sens_min = 0.5, spec_min = 0.5, kappa = 0.1),
               class = "gr_bad_setting")
  expect_error(hr_judge_admit(v, sens_min = 0.5, spec_min = 0.5, route = "ceiling"),
               class = "gr_bad_setting")
  bent <- v
  bent$n_pos <- 61L
  expect_error(hr_judge_admit(bent, r$reg), class = "hr_judge_validation_hash_mismatch")
  reg2 <- r$reg
  reg2$sens_min <- 0.1
  expect_error(hr_judge_admit(v, reg2), class = "hr_judge_registration_hash_mismatch")
  # A one-order judge has no swap check, so the swap condition is not tested.
  one <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                         mode = "grade", orders = 1)
  lab <- ja_text_labels()
  lab$consistent <- NULL
  a <- hr_judge_admit(hr_judge_validate(one, lab, B = 0), r$reg)
  expect_identical(a$conditions$result, c("pass", "pass", "not tested"))
  expect_false(a$admitted)
})

test_that("an admission has a record_sha256 over its canonical form", {
  r <- ja_registered(0.75, 0.65, claim = "replacement")
  v <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, ceiling = ja_ceiling(),
                         registration = r$reg, task = "sums")
  a <- hr_judge_admit(v, r$reg)
  txt <- unclass(as_json(a, pretty = FALSE))
  obj <- jsonlite::parse_json(txt)
  expect_identical(obj$format, "harnessr-judge-admission")
  expect_identical(obj$record_sha256, a$record_sha256)
  body <- obj[setdiff(names(obj), c("record_sha256", "harnessr"))]
  expect_identical(digest::digest(harnessr:::canonical_json(body), algo = "sha256",
                                  serialize = FALSE), a$record_sha256)
  expect_identical(a$task, "sums")
  back <- harnessr:::admission_read(txt)
  for (f in c("admitted", "claim", "route", "thresholds", "timing", "timing_reason",
              "routes", "registration_sha256", "validation_record_sha256", "record_sha256")) {
    expect_identical(back[[f]], a[[f]], info = f)
  }
  expect_equal(back$conditions, a$conditions)
  changed <- a
  changed$admitted <- TRUE
  expect_error(as_json(changed), class = "hr_judge_admission_hash_mismatch")
})

test_that("an admission for a scoring claim reads back from its canonical form", {
  # A scoring claim has no `route`; reading it must not take `routes` for it.
  v <- hr_judge_validate(ja_config(), ja_labels(), B = 0)
  for (th in list(c(0.75, 0.65), c(0.95, 0.95))) {
    a <- hr_judge_admit(v, sens_min = th[1], spec_min = th[2])
    expect_null(a$route)
    back <- harnessr:::admission_read(unclass(as_json(a, pretty = FALSE)))
    expect_null(back$route)
    expect_identical(back$record_sha256, a$record_sha256)
    expect_identical(back$admitted, a$admitted)
    expect_identical(back$routes, a$routes)
  }
})

test_that("registrations and admissions round trip on the held-out side of a store only", {
  r <- ja_registered(0.75, 0.65, claim = "replacement")
  v <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, ceiling = ja_ceiling(),
                         registration = r$reg)
  a <- hr_judge_admit(v, r$reg)
  held <- hr_store(withr::local_tempdir(), holds = "heldout")
  runs <- hr_store(withr::local_tempdir(), holds = "runs")
  reg_uid <- hr_store_put(held, r$reg)
  expect_identical(hr_store_put(held, r$reg), reg_uid)
  back <- hr_store_get(held, reg_uid)
  expect_s3_class(back, "hr_judge_registration")
  expect_identical(back$origin, "file")
  expect_identical(back$record_sha256, r$reg$record_sha256)
  expect_identical(back$created_utc, r$reg$created_utc)
  adm_uid <- hr_store_put(held, a)
  back_a <- hr_store_get(held, adm_uid)
  expect_s3_class(back_a, "hr_judge_admission")
  expect_identical(back_a$record_sha256, a$record_sha256)
  expect_identical(back_a$admitted, a$admitted)
  objs <- hr_store_objects(held)
  expect_identical(objs$kind[match(c(reg_uid, adm_uid), objs$uid)],
                   c("judge_registration", "judge_admission"))
  expect_identical(objs$portable_sha256[match(c(reg_uid, adm_uid), objs$uid)],
                   c(r$reg$record_sha256, a$record_sha256))
  expect_identical(hr_store_objects(held, kind = "judge_admission")$uid, adm_uid)
  # What comes back is what hr_judge_validate() and hr_judge_admit() take.
  v2 <- hr_judge_validate(ja_config(), r$lab, B = 200, seed = 7, ceiling = ja_ceiling(),
                          registration = back)
  expect_identical(v2$registration_sha256, r$reg$record_sha256)
  again <- hr_judge_admit(v2, back)
  expect_identical(again$admitted, a$admitted)
  expect_identical(again$registration_sha256, a$registration_sha256)
  # A runs store refuses both, on the way in and on the way out.
  expect_error(hr_store_put(runs, r$reg), class = "hr_store_wrong_side")
  expect_error(hr_store_put(runs, a), class = "hr_store_wrong_side")
  expect_identical(nrow(hr_store_objects(runs)), 0L)
  for (k in c("judge_registration", "judge_admission")) {
    dir.create(file.path(runs$path, "objects", k), recursive = TRUE)
  }
  file.copy(file.path(held$path, "objects", "judge_registration", paste0(reg_uid, ".json")),
            file.path(runs$path, "objects", "judge_registration"))
  file.copy(file.path(held$path, "objects", "judge_admission", paste0(adm_uid, ".json")),
            file.path(runs$path, "objects", "judge_admission"))
  expect_error(hr_store_get(runs, reg_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_get(runs, adm_uid), class = "hr_store_wrong_side")
  # A changed byte is refused by the store's own hash.
  path <- file.path(held$path, "objects", "judge_admission", paste0(adm_uid, ".json"))
  txt <- readLines(path, warn = FALSE)
  bent <- sub('"admitted":false', '"admitted":true', txt, fixed = TRUE)
  expect_false(identical(bent, txt))
  writeLines(bent, path)
  expect_error(hr_store_get(held, adm_uid), class = "hr_store_corrupt")
  # A changed admission under a store hash made again is refused by the
  # admission's own SHA-256 check.
  env <- jsonlite::parse_json(paste(txt, collapse = "\n"), simplifyVector = FALSE)
  env$portable$admitted <- !isTRUE(env$portable$admitted)
  env$uid <- NULL
  uid2 <- harnessr:::store_content_sha256(env)
  env$uid <- uid2
  writeBin(charToRaw(paste0(harnessr:::store_canonical(env), "\n")),
           file.path(held$path, "objects", "judge_admission", paste0(uid2, ".json")))
  expect_error(hr_store_get(held, uid2), class = "hr_file_corrupt")
  expect_error(hr_store_get(held, uid2), class = "hr_store_corrupt")
  expect_error(hr_store_put(held, data.frame(x = 1)), class = "hr_store_unknown_kind")
  expect_error(hr_store(withr::local_tempdir(), holds = "elsewhere"), class = "gr_bad_setting")
})

test_that("an ordinal rubric validates on the collapse to its pass levels, and says so", {
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  v5 <- hr_judge_validate(c5, data.frame(judge = j, human = h), B = 0)
  expect_identical(v5$positive, c("5", "4"))
  expect_identical(v5$config$pass_levels, c("5", "4"))
  out <- capture.output(print(v5))
  expect_true(any(grepl("scale: binary collapse of the rubric's levels; positive = 5, 4", out,
                        fixed = TRUE)))
  expect_false(any(grepl("binary collapse", capture.output(print(ja_validation_quick())),
                         fixed = TRUE)))
  # Read back from a file, the record still says so.
  back <- hr_judge_validation_read(unclass(as_json(v5, pretty = FALSE)))
  expect_true(any(grepl("binary collapse", capture.output(print(back)), fixed = TRUE)))
})

test_that("a registration in the second the scores were imported is not called late", {
  ja_fixed_time("2026-01-01T12:00:00.600Z")
  reg <- hr_judge_registration(0.75, 0.65)
  ja_fixed_time()
  lab <- ja_text_labels()
  attr(lab, "imported_utc") <- "2026-01-01T12:00:00Z"
  v <- hr_judge_validate(ja_config(), lab, B = 200, seed = 7, registration = reg)
  same <- hr_judge_admit(v, reg)
  expect_identical(same$timing, "registered")
  expect_match(same$timing_reason, "in the second the scores were imported", fixed = TRUE)
  ja_fixed_time("2026-01-01T12:00:01.000Z")
  late <- hr_judge_registration(0.75, 0.65)
  ja_fixed_time()
  v2 <- hr_judge_validate(ja_config(), lab, B = 200, seed = 7, registration = late)
  expect_identical(hr_judge_admit(v2, late)$timing, "post hoc")
})

test_that("labels from scores give the default record main made, with no import time", {
  ja_fixed_time()
  # 120 items each graded once; the judge agrees on the first 60 only.
  ids <- c(sprintf("d%02d", 1:60), sprintf("e%02d", 1:60))
  judged <- data.frame(item_id = ids,
                       judge = c(rep(c("pass", "fail"), 30), rep(c("fail", "pass"), 30)))
  people <- hr_scores(data.frame(item_id = ids, rater_id = "a",
                                 value = rep(c("pass", "fail"), 60)))
  pairs <- suppressMessages(hr_scores_judge_labels(people, judged, judge_config = ja_config()))
  expect_false(is.null(attr(pairs, "imported_utc")))
  plain <- pairs
  attr(plain, "imported_utc") <- NULL
  v <- hr_judge_validate(ja_config(), pairs, B = 50, seed = 1)
  expect_identical(names(v), ja_main_fields)
  expect_null(v$labels_imported_utc)
  expect_identical(v, hr_judge_validate(ja_config(), plain, B = 50, seed = 1))
  expect_identical(jsonlite::parse_json(unclass(as_json(v, pretty = FALSE)))$record_sha256,
                   validation_record_sha256(hr_judge_validate(ja_config(), plain, B = 50,
                                                              seed = 1)))
  expect_false(any(grepl("labels imported", capture.output(print(v)), fixed = TRUE)))
  # Given only to admission, a registration cannot be ordered against the import.
  ja_fixed_time("2026-01-01T00:00:00.000Z")
  reg <- hr_judge_registration(0.5, 0.5)
  a <- hr_judge_admit(v, reg)
  expect_identical(a$timing, "registered")
  expect_match(a$timing_reason, "made without a registration and keeps no import time",
               fixed = TRUE)
  # Under a registration the record keeps it.
  ja_fixed_time()
  vr <- hr_judge_validate(ja_config(), pairs, B = 50, seed = 1, registration = reg)
  expect_identical(vr$labels_imported_utc, attr(pairs, "imported_utc"))
})

test_that("a registration in the second of the import does not claim an order", {
  ja_fixed_time("2026-01-01T12:00:00.600Z")
  reg <- hr_judge_registration(0.75, 0.65)
  ja_fixed_time()
  lab <- ja_text_labels()
  attr(lab, "imported_utc") <- "2026-01-01T12:00:00Z"
  v <- hr_judge_validate(ja_config(), lab, B = 200, seed = 7, registration = reg)
  why <- hr_judge_admit(v, reg)$timing_reason
  expect_match(why, "their order within that second is not shown", fixed = TRUE)
  expect_false(grepl("not after them", why, fixed = TRUE))
})

test_that("a ceiling whose kappa is NA leaves the condition not tested", {
  ids <- sprintf("d%02d", 1:60)
  allpos <- hr_scores(data.frame(item_id = c(ids, ids), rater_id = rep(c("a", "b"), each = 60),
                                 value = "pass"))
  v <- hr_judge_validate(ja_config(), ja_text_labels(), B = 50, seed = 1, ceiling = allpos)
  expect_true(is.na(v$human_kappa$estimate))
  a <- hr_judge_admit(v, sens_min = 0.7, spec_min = 0.6, kappa_margin = 0.1,
                      claim = "replacement")
  expect_false(a$admitted)
  expect_identical(a$conditions$result[4], "not tested")
  expect_match(a$conditions$reason[4], "the human kappa is NA", fixed = TRUE)
  expect_true(any(grepl("ceiling: not supported (the kappa between the pair",
                        capture.output(print(a)), fixed = TRUE)))
})

test_that("a missing interval names B = 0 only when no resamples were asked for", {
  ids <- sprintf("d%02d", 1:40)
  same <- rep(c("pass", "fail"), 20)
  agree <- hr_scores(data.frame(item_id = c(ids, ids), rater_id = rep(c("a", "b"), each = 40),
                                value = c(same, same)))
  v <- hr_judge_validate(ja_config(), ja_text_labels(), B = 50, seed = 1, ceiling = agree)
  expect_true(is.na(v$human_kappa$lower))
  out <- capture.output(print(v))
  expect_true(any(grepl("the interval is not computed (the bootstrap gave no interval)", out,
                        fixed = TRUE)))
  expect_false(any(grepl("B = 0", out, fixed = TRUE)))
  v0 <- hr_judge_validate(ja_config(), ja_text_labels(), B = 0, ceiling = agree)
  expect_true(any(grepl("the interval is not computed (B = 0)", capture.output(print(v0)),
                        fixed = TRUE)))
  expect_identical(no_interval_why(50L), "(the bootstrap gave no interval)")
  expect_identical(no_interval_why(0L), "(B = 0)")
})

test_that("the human ceiling of an ordinal rubric is on the collapse to its pass levels", {
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  lab <- data.frame(judge = j, human = h)
  ids <- sprintf("d%02d", 1:60)
  a <- rep(c("5", "4", "2", "1"), 15)
  # `b` differs from `a` within the pass levels (5 against 4) on 15 items,
  # within the fail levels on one, and across the collapse on one.
  b <- a
  b[a == "5"] <- "4"
  b[3] <- "1"
  b[4] <- "5"
  sc <- function(second) {
    hr_scores(data.frame(item_id = c(ids, ids), rater_id = c(rep("a", 60), second),
                         value = c(a, b)), scale = r)
  }
  v <- hr_judge_validate(c5, lab, B = 200, seed = 7, ceiling = sc(rep("b", 60)))
  pa <- a %in% c("5", "4")
  pb <- b %in% c("5", "4")
  po <- mean(pa == pb)
  pe <- mean(pa) * mean(pb) + mean(!pa) * mean(!pb)
  expect_equal(v$human_kappa$estimate, (po - pe) / (1 - pe))
  raw <- hr_agreement(factor(a, levels = c("5", "4", "3", "2", "1")),
                      factor(b, levels = c("5", "4", "3", "2", "1")), B = 0)
  expect_false(isTRUE(all.equal(v$human_kappa$estimate,
                                raw$stats$estimate[raw$stats$statistic == "kappa"])))
  # Rotating raters: alpha on the same collapse.
  vr <- hr_judge_validate(c5, lab, B = 0, ceiling = sc(rep(c("b", "c"), each = 30)))
  m <- matrix(NA_character_, 60, 3)
  m[, 1] <- ifelse(pa, "positive", "negative")
  m[1:30, 2] <- ifelse(pb, "positive", "negative")[1:30]
  m[31:60, 3] <- ifelse(pb, "positive", "negative")[31:60]
  ag <- hr_agreement(coders = m, B = 0)
  expect_equal(vr$human_alpha$estimate,
               ag$stats$estimate[ag$stats$statistic == "Krippendorff's alpha"])
  mr <- m
  mr[, 1] <- a
  mr[1:30, 2] <- b[1:30]
  mr[31:60, 3] <- b[31:60]
  agr <- hr_agreement(coders = mr, B = 0)
  expect_false(isTRUE(all.equal(vr$human_alpha$estimate,
                                agr$stats$estimate[agr$stats$statistic ==
                                                     "Krippendorff's alpha"])))
})

test_that("admission reads the design-weighted intervals in place of the Wilson ones", {
  pi <- rep(rep(c(0.2, 0.8), each = 30), 2)
  v <- hr_judge_validate(ja_config(), ja_labels(), B = 200, seed = 7, inclusion_prob = pi)
  # The Wilson lower bound of specificity passes 0.65; the weighted one does not.
  expect_true(v$specificity$lower >= 0.65)
  expect_true(v$specificity_weighted$lower < 0.65)
  a <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.65)
  expect_false(a$admitted)
  expect_identical(a$conditions$result[2], "fail")
  expect_equal(a$conditions$value[2], v$specificity_weighted$lower)
  expect_match(a$conditions$reason[2], "design-weighted interval", fixed = TRUE)
  expect_match(a$conditions$reason[1], "design-weighted interval", fixed = TRUE)
})

test_that("a judge exactly at the kappa margin passes, whatever the last bit", {
  v <- function(k) {
    list(n_ceiling = 100L, ceiling_design = "fixed pair", kappa = list(estimate = k),
         human_kappa = list(estimate = 0.8))
  }
  for (k in c(0.69999999999999996, 0.70000000000000018)) {
    expect_identical(harnessr:::admit_ceiling(v(k), 0.1)$result, "pass")
  }
  expect_identical(harnessr:::admit_ceiling(v(0.6999), 0.1)$result, "fail")
})
