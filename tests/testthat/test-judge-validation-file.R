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

# A record written to a temporary file and read back.
vf_round_trip <- function(v) {
  path <- withr::local_tempfile(fileext = ".json", .local_envir = parent.frame())
  hr_judge_validation_save(v, path)
  list(path = path, back = hr_judge_validation_read(path),
       text = rawToChar(readBin(path, "raw", 1e7)))
}

test_that("a record round trips through its file with record_sha256 kept", {
  cfg <- vf_config()
  v <- hr_judge_validate(cfg, vf_labels(), B = 200, seed = 7, task = "revenue")
  rt <- vf_round_trip(v)
  back <- rt$back
  expect_s3_class(back, "hr_judge_validation")
  expect_identical(back$origin, "file")
  expect_match(back$record_sha256, "^[0-9a-f]{64}$")
  # The file holds the canonical text and a final newline, and the stored
  # SHA-256 covers everything but itself and `harnessr`.
  expect_identical(rt$text, paste0(unclass(as_json(v, pretty = FALSE)), "\n"))
  obj <- jsonlite::parse_json(rt$text)
  expect_identical(obj$format, "harnessr-judge-validation")
  expect_identical(obj$hr_schema_version, 1L)
  expect_identical(obj$hash, v$hash)
  expect_identical(obj$config_hash, v$config_hash)
  expect_identical(obj$agreement$n, 120L)
  expect_equal(obj$agreement$kappa, 0.7)
  expect_equal(c(obj$agreement$lower, obj$agreement$upper),
               c(v$kappa$lower, v$kappa$upper))
  body <- obj[setdiff(names(obj), c("record_sha256", "harnessr"))]
  expect_identical(digest::digest(harnessr:::canonical_json(body), algo = "sha256",
                                  serialize = FALSE), obj$record_sha256)
  # Saved again, the record read back gives the same bytes and SHA-256.
  again <- vf_round_trip(back)
  expect_identical(again$text, rt$text)
  expect_identical(again$back$record_sha256, back$record_sha256)
  # The figures, counts and settings come back as they were.
  for (f in c("config_hash", "hash", "validated_at", "n", "n_pos", "n_neg", "n_unresolved",
              "n_dropped", "B", "n_pos_min", "n_neg_min", "positive", "labels_sha256",
              "task")) {
    expect_identical(back[[f]], v[[f]], info = f)
  }
  expect_equal(back$seed, 7)
  expect_equal(back$kappa, v$kappa)
  expect_equal(back$sensitivity, v$sensitivity)
  expect_equal(back$swap_inconsistency, v$swap_inconsistency)
  expect_identical(back$config$model, "mock-model")
  # And the record holds for the configuration before and after the trip.
  expect_true(hr_judge_valid(v, cfg))
  expect_true(hr_judge_valid(back, cfg))
  out <- capture.output(print(back))
  expect_true(any(grepl(paste("origin: file, record_sha256", substr(back$record_sha256, 1, 12)),
                        out, fixed = TRUE)))
  expect_true(any(grepl(paste("task: revenue, labels_sha256", substr(v$labels_sha256, 1, 12)),
                        out, fixed = TRUE)))
  session <- capture.output(print(v))
  expect_true(any(grepl(paste("origin: session, record_sha256",
                              substr(back$record_sha256, 1, 12)), session, fixed = TRUE)))
  # The same JSON as text reads alike.
  expect_identical(hr_judge_validation_read(rt$text)$record_sha256, back$record_sha256)
})

test_that("a custom schema with integers, nested enums and fractions round trips", {
  schema <- list(type = "object",
                 properties = list(
                   verdict = list(type = "string", enum = c("good", "fair", "poor")),
                   score = list(type = "integer", minimum = 1L, maximum = 10L),
                   weight = list(type = "number", multipleOf = 0.25, default = 1 / 3),
                   detail = list(type = "object", properties = list(
                     kind = list(type = "string", enum = list("a", "b")),
                     level = list(type = "integer", enum = c(1L, 2L, 3L))))),
                 required = c("verdict", "score"))
  cfg <- hr_judge_config("mock-model", "Grade the response.", mode = "grade",
                         schema = schema, positive = "good")
  h <- rep(c("good", "fair", "poor"), c(60, 30, 30))
  j <- h
  j[c(1, 2, 61, 91)] <- c("fair", "poor", "good", "good")
  v <- hr_judge_validate(cfg, data.frame(judge = j, human = h), B = 50, seed = 2)
  expect_identical(v$positive, "good")
  rt <- vf_round_trip(v)
  expect_identical(rt$back$record_sha256, vf_round_trip(rt$back)$back$record_sha256)
  expect_identical(vf_round_trip(rt$back)$text, rt$text)
  expect_match(rt$text, '"default":0.3333333333333333', fixed = TRUE)
  expect_match(rt$text, '"maximum":10,', fixed = TRUE)
  expect_match(rt$text, '"enum":[1,2,3]', fixed = TRUE)
  expect_true(hr_judge_valid(v, cfg))
  expect_true(hr_judge_valid(rt$back, cfg))
  # A rubric object's pass levels stay an array, at length one too.
  r <- hr_rubric("Is it right?", anchors = c(pass = "Right.", fail = "Wrong."))
  rc <- hr_judge_config("mock-model", r, mode = "grade")
  vr <- hr_judge_validate(rc, data.frame(judge = j == "good", human = h == "good"), B = 0)
  rrt <- vf_round_trip(vr)
  expect_match(rrt$text, '"pass_levels":["pass"]', fixed = TRUE)
  expect_identical(rrt$back$config$pass_levels, "pass")
  expect_true(hr_judge_valid(rrt$back, rc))
})

test_that("a changed number or field is refused when read and voids a record in memory", {
  cfg <- vf_config()
  v <- hr_judge_validate(cfg, vf_labels(), B = 0)
  rt <- vf_round_trip(v)
  expect_match(rt$text, '"n_pos":60', fixed = TRUE)
  tampered <- sub('"n_pos":60', '"n_pos":61', rt$text, fixed = TRUE)
  err <- expect_error(hr_judge_validation_read(tampered),
                      class = "hr_judge_validation_hash_mismatch")
  expect_s3_class(err, "hr_file_corrupt")
  expect_s3_class(err, "hr_file_error")
  path <- withr::local_tempfile(fileext = ".json")
  writeLines(tampered, path, useBytes = TRUE)
  expect_error(hr_judge_validation_read(path), class = "hr_judge_validation_hash_mismatch")
  # A record read back and then edited is no longer valid, and is not saved.
  back <- rt$back
  back$sensitivity$estimate <- 0.99
  ok <- hr_judge_valid(back, cfg)
  expect_false(ok)
  expect_match(attr(ok, "reason"), "changed after it was read")
  expect_error(hr_judge_validation_save(back, path), class = "hr_judge_validation_hash_mismatch")
  expect_error(as_json(back), class = "hr_judge_validation_hash_mismatch")
  edited <- v
  edited$n <- 121L
  expect_error(hr_judge_validation_save(edited, path), class = "hr_judge_validation_hash_mismatch")
})

test_that("a record for one model is not valid for another", {
  cfg_a <- vf_config("model-a")
  cfg_b <- vf_config("model-b")
  v <- hr_judge_validate(cfg_a, vf_labels(), B = 0)
  back <- vf_round_trip(v)$back
  expect_true(hr_judge_valid(back, cfg_a))
  for (rec in list(v, back)) {
    ok <- hr_judge_valid(rec, cfg_b)
    expect_false(ok)
    expect_match(attr(ok, "reason"), "model")
  }
  # Editing the stored config_hash to model B's is caught by record_sha256.
  bent <- back
  bent$config_hash <- cfg_b$hash
  expect_false(hr_judge_valid(bent, cfg_b))
})

test_that("the reader refuses unknown fields, newer versions, RDS, URLs and bad values", {
  v <- hr_judge_validate(vf_config(), vf_labels(), B = 0)
  rt <- vf_round_trip(v)
  obj <- jsonlite::parse_json(rt$text)
  rehash <- function(o) {
    o$record_sha256 <- NULL
    o$record_sha256 <- digest::digest(
      harnessr:::canonical_json(o[setdiff(names(o), "harnessr")]),
      algo = "sha256", serialize = FALSE)
    harnessr:::canonical_json(o)
  }
  odd <- obj
  odd$verified_by <- "someone"
  expect_error(hr_judge_validation_read(rehash(odd)), class = "hr_file_unknown_field")
  nested <- obj
  nested$kappa$note <- "x"
  expect_error(hr_judge_validation_read(rehash(nested)), class = "hr_file_unknown_field")
  # Under `extra`, fields of your own are kept and written back.
  own <- obj
  own$extra <- list(verified_by = "someone", round = 2L)
  kept <- hr_judge_validation_read(rehash(own))
  expect_identical(kept$extra, list(round = 2L, verified_by = "someone"))
  expect_identical(paste0(unclass(as_json(kept, pretty = FALSE))), rehash(own))
  expect_true(hr_judge_valid(kept, vf_config()))
  newer <- obj
  newer$hr_schema_version <- 2L
  expect_error(hr_judge_validation_read(rehash(newer)), class = "hr_file_newer")
  other <- obj
  other$format <- "harnessr-rubric"
  expect_error(hr_judge_validation_read(rehash(other)), class = "hr_file_wrong_format")
  gone <- obj
  gone$hash <- NULL
  expect_error(hr_judge_validation_read(rehash(gone)), class = "hr_file_invalid")
  typed <- obj
  typed$n_pos <- "60"
  expect_error(hr_judge_validation_read(rehash(typed)), class = "hr_file_invalid")
  noshape <- obj
  noshape$kappa$upper <- NULL
  expect_error(hr_judge_validation_read(rehash(noshape)), class = "hr_file_invalid")
  rds <- withr::local_tempfile(fileext = ".rds")
  saveRDS(v, rds)
  expect_error(hr_judge_validation_read(rds), class = "hr_file_rds")
  expect_error(hr_judge_validation_read("https://example.org/record.json"), class = "hr_file_url")
  expect_error(hr_judge_validation_read(v), class = "hr_file_not_plain")
  expect_error(hr_judge_validation_save(v, NA_character_), class = "gr_bad_setting")
  expect_error(hr_judge_validation_save(list(), tempfile()), class = "gr_bad_setting")
})

test_that("print shows control and bidi characters in a file's model and mode escaped", {
  v <- hr_judge_validate(vf_config(), vf_labels(), B = 0)
  obj <- jsonlite::parse_json(vf_round_trip(v)$text)
  obj$config$model <- paste0("gpt\u001b[2J\u001b[31m\u202e\nFAKE LINE: kappa 0.99")
  obj$config$mode <- "grade\nFORGED"
  obj$record_sha256 <- NULL
  obj$record_sha256 <- digest::digest(
    harnessr:::canonical_json(obj[setdiff(names(obj), "harnessr")]),
    algo = "sha256", serialize = FALSE)
  back <- hr_judge_validation_read(harnessr:::canonical_json(obj))
  out <- capture.output(print(back))
  expect_false(any(grepl("\u001b", out, fixed = TRUE)))
  expect_false(any(grepl("\u202e", out, fixed = TRUE)))
  expect_false(any(startsWith(out, "FAKE LINE")))
  expect_false(any(startsWith(out, "FORGED")))
  expect_match(out[1], "gpt\\u001b[2J\\u001b[31m\\u202e\\nFAKE LINE: kappa 0.99)", fixed = TRUE)
  expect_match(out[1], "(grade\\nFORGED, ", fixed = TRUE)
})

test_that("the check recomputes counts and estimates, ignores validated_at, flags a change", {
  cfg <- vf_config()
  lab <- vf_labels()
  v <- hr_judge_validate(cfg, lab, B = 200, seed = 7)
  back <- vf_round_trip(v)$back
  for (rec in list(v, back)) {
    ch <- hr_judge_validation_check(rec, lab)
    expect_s3_class(ch, "hr_judge_validation_check")
    expect_true(ch$ok)
    expect_true(ch$labels_sha256$ok)
    expect_true(all(ch$checks$ok))
    expect_identical(ch$checks$record[ch$checks$field == "n_pos"], 60)
    expect_equal(ch$checks$labels[ch$checks$field == "kappa"], 0.7)
    expect_identical(ch$checks$tolerance[ch$checks$field == "kappa_lower"], 0.01)
  }
  expect_output(print(hr_judge_validation_check(back, lab)), "give the record's figures")
  # A record made at another time, in another session, checks the same.
  later <- back
  later$validated_at <- "2030-01-01T00:00:00Z"
  later$hash <- strrep("0", 64)
  later$record_sha256 <- harnessr:::validation_record_sha256(later)
  expect_true(hr_judge_validation_check(later, lab)$ok)
  # One changed human label moves the counts and the estimates.
  changed <- lab
  changed$human[1] <- FALSE
  ch <- hr_judge_validation_check(back, changed)
  expect_false(ch$ok)
  expect_false(ch$labels_sha256$ok)
  bad <- ch$checks$field[!is.na(ch$checks$ok) & !ch$checks$ok]
  expect_true(all(c("n_pos", "n_neg", "sensitivity", "kappa") %in% bad))
  out <- capture.output(print(ch))
  expect_true(any(grepl("n_pos: record 60, labels 59", out, fixed = TRUE)))
  # A changed judge verdict on its own is caught too.
  flipped <- lab
  flipped$judge[60] <- TRUE
  expect_false(hr_judge_validation_check(back, flipped)$ok)
  # A table that gives every figure but differs from the hashed one fails on
  # labels_sha256 alone, and the print says the figures match.
  with_outcome <- cbind(lab, outcome = "answered")
  vo <- vf_round_trip(hr_judge_validate(cfg, with_outcome, B = 200, seed = 7))$back
  relabelled <- with_outcome
  relabelled$outcome[7] <- "failed"
  ch <- hr_judge_validation_check(vo, relabelled)
  expect_true(all(ch$checks$ok))
  expect_true(is.na(ch$note))
  expect_false(ch$labels_sha256$ok)
  expect_false(ch$ok)
  out <- capture.output(print(ch))
  expect_match(out[1], "the labels give the record's figures, but the table differs",
               fixed = TRUE)
  expect_true(hr_judge_validation_check(vo, with_outcome)$ok)
  # Without B and seed the kappa interval is not compared.
  bare <- v
  bare$B <- NULL
  bare$seed <- NULL
  ch0 <- hr_judge_validation_check(structure(bare, class = class(v)), lab)
  expect_true(all(is.na(ch0$checks$ok[ch0$checks$field %in% c("kappa_lower", "kappa_upper")])))
  # Too few labels is a failed check, not an error.
  few <- hr_judge_validation_check(back, lab[-(1:20), ])
  expect_false(few$ok)
  expect_match(few$note, "at least 50")
  # A record changed after it was read is refused.
  edited <- back
  edited$n_pos <- 61L
  expect_error(hr_judge_validation_check(edited, lab), class = "hr_judge_validation_hash_mismatch")
  expect_error(hr_judge_validation_check(back, lab, tolerance = -1), class = "gr_bad_setting")
})

test_that("the check uses a rubric record's pass levels", {
  r <- hr_rubric("How well?", levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
  c5 <- hr_judge_config("mock-model", r, mode = "grade")
  h <- rep(c("5", "4", "3", "2", "1"), each = 25)
  j <- h
  j[c(1, 30, 60, 100)] <- "3"
  lab <- data.frame(judge = j, human = h)
  back <- vf_round_trip(hr_judge_validate(c5, lab, B = 50))$back
  expect_identical(back$positive, c("5", "4"))
  expect_true(hr_judge_validation_check(back, lab)$ok)
})

# A mock judge that passes a response naming Paris, counting its requests.
vf_paris_judge <- function() {
  calls <- new.env()
  calls$n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    calls$n <- calls$n + 1L
    ok <- grepl("Response to grade:\nParis", messages[[2]]$content, fixed = TRUE)
    sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
  })
  list(client = cl, calls = calls)
}

vf_items <- function() {
  data.frame(response = rep(c("Paris", "Lyon"), each = 60), reference = "Paris")
}

test_that("hr_judge_revalidate reruns the judge and returns a session record", {
  cfg <- vf_config()
  items <- vf_items()
  human <- items$response == "Paris"
  shared <- hr_judge_validate(cfg, data.frame(judge = human, human = human), B = 100,
                              seed = 4, task = "capitals")
  back <- vf_round_trip(shared)$back
  j <- vf_paris_judge()
  mine <- hr_judge_revalidate(back, cfg, items, human, j$client)
  expect_s3_class(mine, "hr_judge_validation")
  expect_identical(mine$origin, "session")
  expect_null(mine$record_sha256)
  # Every item in both orders.
  expect_identical(j$calls$n, 240L)
  expect_identical(attr(mine, "trace")$calls, 240L)
  expect_identical(c(mine$B, mine$seed), c(100L, 4))
  expect_identical(mine$task, "capitals")
  expect_identical(mine$config_hash, cfg$hash)
  expect_equal(mine$kappa$estimate, 1)
  expect_true(hr_judge_valid(mine, cfg))
  # Grades as text work too.
  grades <- ifelse(human, "pass", "fail")
  mine2 <- hr_judge_revalidate(back, cfg, items, grades, vf_paris_judge()$client)
  expect_identical(mine2$positive, "pass")
  expect_equal(mine2$sensitivity$estimate, 1)
})

test_that("hr_judge_revalidate refuses bad settings and too few labels before any request", {
  cfg <- vf_config()
  items <- vf_items()
  human <- items$response == "Paris"
  back <- vf_round_trip(hr_judge_validate(cfg, data.frame(judge = human, human = human),
                                          B = 0))$back
  # Settings a resealed file can hold, which hr_judge_validate() refuses.
  reseal <- function(rec, field, value) {
    rec[[field]] <- value
    rec$record_sha256 <- harnessr:::validation_record_sha256(rec)
    rec
  }
  j <- vf_paris_judge()
  expect_error(hr_judge_revalidate(reseal(back, "B", -3L), cfg, items, human, j$client),
               class = "gr_bad_setting")
  expect_error(hr_judge_revalidate(reseal(back, "conf", 7), cfg, items, human, j$client),
               class = "gr_bad_setting")
  expect_error(hr_judge_revalidate(reseal(back, "n_neg_min", 10L), cfg, items, human,
                                   j$client), class = "gr_bad_setting")
  expect_error(hr_judge_revalidate(reseal(back, "n_pos_min", 9999L), cfg, items, human,
                                   j$client), class = "hr_judge_too_few_labels")
  # An unchanged record with too few human positives, or none.
  short <- human
  short[1:55] <- NA
  expect_error(hr_judge_revalidate(back, cfg, items, short, j$client), "has 5 and 60",
               class = "hr_judge_too_few_labels")
  expect_error(hr_judge_revalidate(back, cfg, items, rep(FALSE, 120), j$client),
               class = "gr_bad_setting")
  grades <- ifelse(human, "pass", "fail")
  grades[1:20] <- "fail"
  expect_error(hr_judge_revalidate(back, cfg, items, grades, j$client),
               class = "hr_judge_too_few_labels")
  expect_identical(j$calls$n, 0L)
})

test_that("hr_judge_revalidate refuses a configuration whose hash differs", {
  cfg <- vf_config()
  items <- vf_items()
  human <- items$response == "Paris"
  back <- vf_round_trip(hr_judge_validate(cfg, data.frame(judge = human, human = human),
                                          B = 0))$back
  j <- vf_paris_judge()
  expect_error(hr_judge_revalidate(back, vf_config("other-model"), items, human, j$client),
               "model", class = "hr_judge_config_mismatch")
  expect_error(hr_judge_revalidate(back, vf_config(orders = 1), items, human, j$client),
               class = "hr_judge_config_mismatch")
  expect_identical(j$calls$n, 0L)
  expect_error(hr_judge_revalidate(back, cfg, items, human[-1], j$client),
               class = "gr_bad_setting")
  expect_error(hr_judge_revalidate(back, cfg, items["response"], human, j$client),
               class = "gr_bad_setting")
  expect_identical(j$calls$n, 0L)
})

test_that("the scorer refuses a record read from a file by default", {
  cfg <- vf_config()
  back <- vf_round_trip(hr_judge_validate(cfg, vf_labels(), B = 0))$back
  expect_true(hr_judge_valid(back, cfg))
  j <- vf_paris_judge()
  err <- expect_error(hr_scorer_judge(cfg, back, j$client), class = "hr_judge_unverified")
  expect_match(conditionMessage(err), "hr_judge_revalidate()", fixed = TRUE)
  expect_match(conditionMessage(err), substr(back$record_sha256, 1, 12), fixed = TRUE)
  expect_error(hr_scorer_judge(cfg, back, j$client, trust = NA), class = "gr_bad_setting")
  expect_error(hr_scorer_judge(cfg, back, j$client, trust = "yes"), class = "gr_bad_setting")
  # An invalid file record is unvalidated first, whatever `trust` says.
  expect_error(hr_scorer_judge(vf_config("other-model"), back, j$client, trust = TRUE),
               class = "hr_judge_unvalidated")
  expect_identical(j$calls$n, 0L)
})

test_that("trust = TRUE accepts a file record and writes it to the trace", {
  cfg <- vf_config()
  v <- hr_judge_validate(cfg, vf_labels(), B = 0)
  back <- vf_round_trip(v)$back
  j <- vf_paris_judge()
  sc <- hr_scorer_judge(cfg, back, j$client, trust = TRUE)
  expect_true(sc$fn("Capital of France?", "Paris", "Paris")$correct)
  meta <- sc$trace$meta$validation
  expect_identical(meta$origin, "file")
  expect_true(meta$trusted)
  expect_identical(meta$record_sha256, back$record_sha256)
  expect_identical(meta$labels_sha256, v$labels_sha256)
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(sc$trace, path)
  expect_match(paste(readLines(path, warn = FALSE), collapse = "\n"), back$record_sha256,
               fixed = TRUE)
  # A session record leaves the trace as it was, with or without `trust`.
  for (tr in c(FALSE, TRUE)) {
    plain <- hr_scorer_judge(cfg, v, j$client, trust = tr)
    expect_null(plain$trace$meta$validation)
    expect_identical(names(plain$trace$meta), names(hr_scorer_judge(cfg, v, j$client)$trace$meta))
  }
})

test_that("a revalidated record is accepted without trust", {
  cfg <- vf_config()
  items <- vf_items()
  human <- items$response == "Paris"
  back <- vf_round_trip(hr_judge_validate(cfg, data.frame(judge = human, human = human),
                                          B = 0))$back
  mine <- hr_judge_revalidate(back, cfg, items, human, vf_paris_judge()$client)
  j <- vf_paris_judge()
  sc <- hr_scorer_judge(cfg, mine, j$client)
  expect_s3_class(sc, "hr_scorer")
  expect_false(sc$fn("Capital of France?", "Lyon", "Paris")$correct)
  expect_null(sc$trace$meta$validation)
})

# A rubric, a configuration built from it and a record for that configuration.
vf_rubric_record <- function(model = "mock-model") {
  r <- hr_rubric("Does the response give the reference's answer?",
                 anchors = c(pass = "States the same figure.", fail = "States another figure."),
                 id = "faithful")
  cfg <- hr_judge_config(model, r, mode = "grade")
  h <- rep(c("pass", "fail"), c(60, 60))
  j <- h
  j[c(1, 2, 61)] <- c("fail", "fail", "pass")
  v <- hr_judge_validate(cfg, data.frame(judge = j, human = h), B = 50, seed = 3)
  list(rubric = r, config = cfg, record = v)
}

test_that("a rubric file with an attached record round trips, rubric_sha256 unchanged", {
  x <- vf_rubric_record()
  shared <- hr_rubric_attach(x$rubric, x$record)
  expect_identical(shared$rubric_sha256, x$rubric$rubric_sha256)
  expect_length(shared$validations, 1L)
  # A configuration built from the rubric keeps its hash.
  expect_identical(hr_judge_config("mock-model", shared, mode = "grade")$hash, x$config$hash)
  # A second model's record is a second entry; the same record is not added twice.
  other <- vf_rubric_record("model-b")
  two <- hr_rubric_attach(hr_rubric_attach(shared, x$record), other$record)
  expect_length(two$validations, 2L)
  path <- withr::local_tempfile(fileext = ".json")
  hr_rubric_save(two, path)
  text <- rawToChar(readBin(path, "raw", 1e7))
  back <- hr_rubric_read(path)
  expect_identical(back$rubric_sha256, x$rubric$rubric_sha256)
  expect_length(back$validations, 2L)
  rec <- back$validations[[1]]
  expect_s3_class(rec, "hr_judge_validation")
  expect_identical(rec$origin, "file")
  expect_identical(rec$record_sha256, harnessr:::validation_record_sha256(x$record))
  expect_true(hr_judge_valid(rec, x$config))
  expect_false(hr_judge_valid(back$validations[[2]], x$config))
  expect_true(hr_judge_valid(back$validations[[2]], other$config))
  # The record inside the rubric file is the object its own file holds.
  own <- withr::local_tempfile(fileext = ".json")
  hr_judge_validation_save(x$record, own)
  inner <- jsonlite::parse_json(text)$validations[[1]]
  expect_identical(harnessr:::canonical_json(inner),
                   sub("\n$", "", rawToChar(readBin(own, "raw", 1e7))))
  # Saving the rubric read back gives the same bytes.
  again <- withr::local_tempfile(fileext = ".json")
  hr_rubric_save(back, again)
  expect_identical(rawToChar(readBin(again, "raw", 1e7)), text)
  # A file record read from the rubric is refused by the scorer by default.
  expect_error(hr_scorer_judge(x$config, rec, hr_mock_client()), class = "hr_judge_unverified")
  expect_output(print(back), "validations: 2 carried")
})

test_that("a rubric refuses a record for another rubric or a changed record", {
  x <- vf_rubric_record()
  plain <- hr_judge_validate(vf_config(), vf_labels(), B = 0)
  expect_error(hr_rubric_attach(x$rubric, plain), class = "hr_rubric_mismatch")
  r2 <- hr_rubric("Is the summary faithful?")
  expect_error(hr_rubric_attach(r2, x$record), class = "hr_rubric_mismatch")
  bent <- x$record
  bent$n_pos <- 99L
  expect_error(hr_rubric_attach(x$rubric, bent), class = "hr_judge_validation_hash_mismatch")
  expect_error(hr_rubric_attach(x$rubric, list()), class = "gr_bad_setting")
  # A record edited inside a rubric file is refused when the rubric is read.
  path <- withr::local_tempfile(fileext = ".json")
  hr_rubric_save(hr_rubric_attach(x$rubric, x$record), path)
  text <- rawToChar(readBin(path, "raw", 1e7))
  expect_match(text, '"n_pos":60', fixed = TRUE)
  tampered <- sub('"n_pos":60', '"n_pos":61', text, fixed = TRUE)
  err <- expect_error(hr_rubric_read(tampered), class = "hr_judge_validation_hash_mismatch")
  expect_match(conditionMessage(err), "Validation record 1 of the rubric", fixed = TRUE)
  # So is a record for another rubric written into the file by hand.
  obj <- jsonlite::parse_json(text)
  obj$validations <- list(jsonlite::parse_json(as_json(plain, pretty = FALSE)))
  expect_error(hr_rubric_read(harnessr:::canonical_json(obj)), class = "hr_rubric_mismatch")
})

test_that("the label table test vector in vignette('runs') holds", {
  # Computed apart from harnessr with sha256sum and with Python's json.dumps
  # (sort_keys, compact separators) and hashlib.
  text <- paste0('{"human":[true,false,false,false],"judge":[true,null,false,true],',
                 '"outcome":["answered","unresolved","answered","answered"]}')
  sha <- "fe8b3b7640b16bbdda6961daabb16844f1f9eb290a7d818c68334e7b07cf7fff"
  table <- data.frame(judge = c(TRUE, NA, FALSE, TRUE), human = c(TRUE, FALSE, FALSE, FALSE),
                      outcome = c("answered", "unresolved", "answered", "answered"),
                      note = "left out")
  expect_identical(harnessr:::canonical_json(harnessr:::validation_label_table(table)), text)
  expect_identical(harnessr:::canonical_sha256(harnessr:::validation_label_table(table)), sha)
  # A factor column is written as its text.
  table$outcome <- factor(table$outcome)
  expect_identical(harnessr:::canonical_sha256(harnessr:::validation_label_table(table)), sha)
})

test_that("a record that holds kappa's old point interval still matches its labels", {
  labels <- vf_labels()
  labels$judge <- TRUE
  v <- hr_judge_validate(vf_config(), labels, B = 200)
  expect_true(is.na(v$kappa$lower))
  expect_true(hr_judge_validation_check(v, labels)$ok)
  # As written before the interval was left out.
  v$kappa$lower <- v$kappa$upper <- 0
  v$hash <- harnessr:::validation_hash(v)
  expect_true(hr_judge_validation_check(v, labels)$ok)
  # Other labels are still told apart.
  labels$human[1] <- FALSE
  expect_false(hr_judge_validation_check(v, labels)$ok)
})

test_that("hr_judge_revalidate keeps the clusters, weights and ceiling of the record", {
  cfg <- vf_config()
  # The judge passes every "Paris"; the people disagree in two clusters.
  items <- vf_items()
  n <- nrow(items)
  human <- items$response == "Paris"
  human[c(1:6, 61:66)] <- !human[c(1:6, 61:66)]
  cluster <- paste0("c", (seq_len(n) - 1L) %/% 12L)
  pi <- rep(c(0.5, 0.25), length.out = n)
  ceiling <- hr_scores(data.frame(
    item_id = rep(paste0("i", 1:40), 2), rater_id = rep(c("a", "b"), each = 40),
    value = c(rep(c("pass", "fail"), 20), rep(c("pass", "fail"), 19), "fail", "fail")),
    scale = c("pass", "fail"))
  labels <- data.frame(judge = ifelse(items$response == "Paris", "pass", "fail"),
                       human = ifelse(human, "pass", "fail"))
  shared <- hr_judge_validate(cfg, labels, B = 100, cluster = cluster, inclusion_prob = pi,
                              ceiling = ceiling)
  back <- vf_round_trip(shared)$back
  j <- vf_paris_judge()
  again <- function(...) hr_judge_revalidate(back, cfg, items, labels$human, j$client, ...)
  # Each one left out is said before a request is sent.
  expect_error(again(), "`cluster`, `inclusion_prob` and `ceiling`", class = "gr_bad_setting")
  expect_error(again(cluster = cluster, ceiling = ceiling), "`inclusion_prob`",
               class = "gr_bad_setting")
  # So is one that could not be used.
  expect_error(again(cluster = cluster[-1], inclusion_prob = pi, ceiling = ceiling),
               class = "gr_bad_setting")
  expect_error(again(cluster = rep("c", n), inclusion_prob = pi, ceiling = ceiling),
               "two clusters", class = "gr_bad_setting")
  expect_error(again(cluster = cluster, inclusion_prob = rep(0.5, n), ceiling = ceiling),
               "`inclusion_prob`", class = "gr_bad_setting")
  expect_error(again(cluster = cluster, inclusion_prob = -pi, ceiling = ceiling),
               class = "gr_bad_setting")
  expect_error(again(cluster = cluster, inclusion_prob = pi, ceiling = data.frame(x = 1)),
               class = "gr_bad_setting")
  expect_identical(j$calls$n, 0L)
  mine <- again(cluster = cluster, inclusion_prob = pi, ceiling = ceiling)
  for (f in c("clustered", "sensitivity_weighted", "specificity_weighted", "ceiling_design",
              "n_ceiling", "human_kappa")) {
    expect_equal(mine[[f]], shared[[f]], info = f)
  }
})

test_that("a label table with no positive label is reported by the check, not an error", {
  cfg <- hr_judge_config("mock-judge", "Is it right?", mode = "grade")
  set.seed(4)
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- ifelse(runif(120) < 0.9, human, !human)
  v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 0)
  got <- hr_judge_validation_check(v, data.frame(judge = judge, human = FALSE))
  expect_false(got$ok)
  expect_match(got$note, "No `human` label equals `positive`", fixed = TRUE)
  # hr_judge_validate() stops as before, under both classes.
  none <- data.frame(judge = judge, human = FALSE)
  expect_error(hr_judge_validate(cfg, none, B = 0), class = "gr_bad_setting")
  expect_error(hr_judge_validate(cfg, none, B = 0), class = "hr_judge_too_few_labels")
})
