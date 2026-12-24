# test-admission-gate.R: hr_scorer_judge(admission =) decides whether a
# judge's rows are reportable, the once-per-session warning without an
# admission, and the admission in the scorer provenance hr_benchmark()
# records.

# 60 human positives of which the judge calls 54 positive, 60 negatives of
# which it calls 12 positive; the first 6 items changed with the order.
ag_labels <- function(flip = 0L) {
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- c(rep(TRUE, 54), rep(FALSE, 6), rep(TRUE, 12), rep(FALSE, 48))
  if (flip) judge[seq_len(flip) + 60L] <- TRUE
  data.frame(judge = judge, human = human,
             consistent = c(rep(FALSE, 6), rep(TRUE, 114)))
}

ag_config <- function(model = "mock-model") {
  hr_judge_config(model, "Does the response give the reference's answer?", mode = "grade")
}

# A judge that passes a response naming Paris when the reference is Paris,
# and fails any other.
ag_grader <- function() {
  hr_mock_client(function(messages, params) {
    txt <- messages[[2]]$content
    ok <- grepl("Reference answer:\nParis", txt, fixed = TRUE) &&
      grepl("Response to grade:\nParis", txt, fixed = TRUE)
    sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
  })
}

# Two items on the test split and one on dev; the arm answers Paris.
ag_reference <- function() {
  hr_reference(list(q1 = "France", q2 = "Peru", q3 = "Chad"),
               labels = c("Paris", "Lima", "N'Djamena"), cluster = c("a", "b", "c"),
               split = c("test", "test", "dev"))
}

ag_bench <- function(scorer, runs = 2) {
  arm <- hr_arm("ask", function(item, ctx) ctx$call(paste("Capital of", item))$text)
  suppressWarnings(hr_benchmark(arm, ag_reference(), runs = runs,
                                client = hr_mock_client(function(m, p) "Paris"),
                                scorer = scorer, split = c("test", "dev")))
}

ag_scorer <- function(admission, validation) {
  suppressWarnings(hr_scorer_judge(ag_config(), validation, ag_grader(),
                                   admission = admission))
}

test_that("a passing admission keeps the judge's rows reportable", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  adm <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.65)
  expect_true(adm$admitted)
  sc <- hr_scorer_judge(cfg, v, ag_grader(), admission = adm)
  expect_true(sc$admitted)
  expect_identical(sc$admission_sha256, adm$record_sha256)
  expect_identical(sc$trace$meta$admission,
                   list(record_sha256 = adm$record_sha256, admitted = TRUE))
  b <- ag_bench(sc)
  expect_identical(b$reportable, b$split != "dev")
  expect_identical(b$correct, rep(c(TRUE, FALSE, FALSE), each = 2))
  expect_false(any(grepl("triage", capture.output(print(b)))))
  expect_true(attr(b, "scorer_provenance")$admitted)
})

test_that("a failing admission makes every row triage, left out of accuracy", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  adm <- hr_judge_admit(v, sens_min = 0.95, spec_min = 0.95)
  expect_false(adm$admitted)
  sc <- hr_scorer_judge(cfg, v, ag_grader(), admission = adm)
  expect_false(sc$admitted)
  b <- ag_bench(sc)
  # The judge still scores each run; none of its scores is reportable.
  expect_identical(b$correct, rep(c(TRUE, FALSE, FALSE), each = 2))
  expect_identical(b$reportable, rep(FALSE, 6))
  out <- capture.output(print(b))
  expect_match(out[2], "arm +accuracy +dev +triage")
  expect_match(out[3], "^ ask +- +0\\.000 +0\\.500")
  expect_true(any(grepl(sprintf(paste0(
    "4 row\\(s\\) were scored by a judge that failed admission \\(admission %s\\): their ",
    "accuracy is triage"), substr(adm$record_sha256, 1, 12)), out)))
  expect_true(any(grepl("2 row\\(s\\) on the dev split are not reportable", out)))
  err <- expect_error(hr_report(b, B = 100), class = "hr_bench_triage")
  expect_s3_class(err, "hr_bad_bench")
  expect_match(conditionMessage(err), "its judge failed admission, so its scores are triage")
  # Beside reportable rows, the triage rows are left out with a note.
  mixed <- b
  mixed$reportable[mixed$item == "q1"] <- TRUE
  rpt <- hr_report(mixed, B = 100)
  expect_true(any(grepl(paste0("2 row\\(s\\) scored by a judge that failed admission were ",
                               "left out: their accuracy is triage"), rpt$notes)))
  expect_true(any(grepl("2 row\\(s\\) not reportable \\(the dev split\\) were left out",
                        rpt$notes)))
  expect_identical(rpt$accuracy$estimate, 1)
})

test_that("without an admission the rows stay reportable and one warning is given per session", {
  local_judge_admission_warning()
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  w <- expect_warning(sc <- hr_scorer_judge(cfg, v, ag_grader()), class = "hr_judge_not_admitted")
  expect_match(conditionMessage(w), "no admission, so its accuracy is triage")
  expect_identical(conditionCall(w)[[1]], as.name("hr_scorer_judge"))
  expect_true(is.na(sc$admitted))
  expect_true(is.na(sc$admission_sha256))
  expect_null(sc$trace$meta$admission)
  # A second scorer, another judge and a call of the scorer give none.
  expect_no_warning(hr_scorer_judge(cfg, v, ag_grader()))
  other <- ag_config("other-model")
  expect_no_warning(hr_scorer_judge(other, hr_judge_validate(other, ag_labels(), B = 0),
                                    ag_grader()))
  expect_no_warning(sc$fn("q", "Paris", "Paris"))
  # The rows are what they were before admission: the same as the judge's
  # function under a plain scorer, reportable off the dev split.
  b <- ag_bench(sc)
  plain <- hr_scorer(sc$fn, name = sc$name)
  plain$judge_model <- sc$judge_model
  plain <- ag_bench(plain)
  cols <- setdiff(names(b), c("seconds", "ledger_id"))
  expect_identical(as.data.frame(b)[cols], as.data.frame(plain)[cols])
  expect_identical(b$reportable, b$split != "dev")
  expect_s3_class(hr_report(b, B = 100), "hr_bench_report")
  # Clearing the record gives the warning again.
  local_judge_admission_warning()
  expect_warning(hr_scorer_judge(cfg, v, ag_grader()), class = "hr_judge_not_admitted")
})

test_that("an admission for another judge, or a changed one, is refused", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  grader <- ag_grader()
  # Another configuration.
  other <- ag_config("other-model")
  v_other <- hr_judge_validate(other, ag_labels(), B = 0)
  adm_other <- hr_judge_admit(v_other, sens_min = 0.75, spec_min = 0.65)
  err <- expect_error(hr_scorer_judge(cfg, v, grader, admission = adm_other),
                      class = "hr_judge_admission_mismatch")
  expect_match(conditionMessage(err), "made for judge configuration")
  # The same configuration, another validation record.
  v2 <- hr_judge_validate(cfg, ag_labels(flip = 3L), B = 0)
  adm2 <- hr_judge_admit(v2, sens_min = 0.75, spec_min = 0.65)
  err <- expect_error(hr_scorer_judge(cfg, v, grader, admission = adm2),
                      class = "hr_judge_admission_mismatch")
  expect_match(conditionMessage(err), "made from validation record")
  # A failing admission turned into a passing one.
  adm <- hr_judge_admit(v, sens_min = 0.95, spec_min = 0.95)
  bent <- adm
  bent$admitted <- TRUE
  expect_error(hr_scorer_judge(cfg, v, grader, admission = bent),
               class = "hr_judge_admission_hash_mismatch")
  expect_error(hr_scorer_judge(cfg, v, grader, admission = list(admitted = TRUE)),
               class = "gr_bad_setting")
  expect_error(hr_scorer_judge(cfg, v, grader, admission = TRUE), class = "gr_bad_setting")
  # An admission read back from its JSON is checked the same way.
  back <- harnessr:::admission_read(unclass(as_json(adm, pretty = FALSE)))
  expect_false(hr_scorer_judge(cfg, v, grader, admission = back)$admitted)
})

test_that("an admission works with a validation record read from a file", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  path <- withr::local_tempfile(fileext = ".json")
  hr_judge_validation_save(v, path)
  shared <- hr_judge_validation_read(path)
  adm <- hr_judge_admit(shared, sens_min = 0.75, spec_min = 0.65)
  sc <- hr_scorer_judge(cfg, shared, ag_grader(), trust = TRUE, admission = adm)
  expect_true(sc$admitted)
  expect_identical(sc$validation_sha256, shared$record_sha256)
  # The session record and its file share the record_sha256.
  expect_true(hr_scorer_judge(cfg, v, ag_grader(), admission = adm)$admitted)
})

test_that("hr_benchmark records the judge's admission in the scorer provenance", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  for (th in list(c(0.75, 0.65), c(0.95, 0.95))) {
    adm <- hr_judge_admit(v, sens_min = th[1], spec_min = th[2])
    p <- attr(ag_bench(ag_scorer(adm, v)), "scorer_provenance")
    expect_identical(p$kind, "judge")
    expect_identical(p$config_hash, cfg$hash)
    expect_identical(p$validation_sha256, harnessr:::validation_record_sha256(v))
    expect_identical(p$admission_sha256, adm$record_sha256)
    expect_identical(p$admitted, adm$admitted)
  }
})

test_that("triage rows and the admission survive hr_bench_save() and hr_bench_read()", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  adm <- hr_judge_admit(v, sens_min = 0.95, spec_min = 0.95)
  b <- ag_bench(ag_scorer(adm, v))
  path <- withr::local_tempfile(fileext = ".json")
  hr_bench_save(b, path)
  back <- hr_bench_read(path)
  expect_identical(attr(back, "scorer_provenance"), attr(b, "scorer_provenance"))
  expect_identical(back$reportable, rep(FALSE, 6))
  expect_true(any(grepl("failed admission", capture.output(print(back)))))
})

test_that("a confirmatory or registered report on triage rows names the failed admission", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  adm <- hr_judge_admit(v, sens_min = 0.95, spec_min = 0.95)
  arms <- list(hr_arm("ask", function(item, ctx) ctx$call(paste("Capital of", item))$text),
               hr_arm("ref", function(item, ctx) ctx$call(paste("Capital of", item))$text))
  # A reference no other test scores, so the registration comes first.
  ref <- hr_reference(list(q1 = "France", q2 = "Peru", q3 = "Mali"),
                      labels = c("Paris", "Lima", "Bamako"), cluster = c("a", "b", "c"),
                      split = "test")
  design <- hr_mdd(3, n_clusters = 3, icc = 0.1, p_disc = 0.2)
  reg <- hr_register_contrasts(
    ref, hr_contrast("ask", "ref", margin = 0.10, confirmatory = FALSE), design)
  # Every row is on the test split; the judge failed admission.
  b <- suppressWarnings(hr_benchmark(arms, ref, runs = 2,
                                     client = hr_mock_client(function(m, p) "Paris"),
                                     scorer = ag_scorer(adm, v), split = "test"))
  expect_identical(unique(b$split), "test")
  expect_identical(b$reportable, rep(FALSE, nrow(b)))
  err <- expect_error(hr_report(b, B = 100, confirmatory = TRUE), class = "hr_bench_triage")
  expect_s3_class(err, "hr_dev_not_evidence")
  expect_match(conditionMessage(err), "12 row\\(s\\) were scored by a judge that failed admission")
  expect_match(conditionMessage(err), "Score the benchmark with an admitted judge")
  expect_no_match(conditionMessage(err), "dev split")
  err <- expect_error(hr_report(b, B = 100, registration = reg), class = "hr_bench_triage")
  expect_match(conditionMessage(err), "failed admission")
  # Dev rows beside the triage rows still get the dev advice first.
  mixed <- ag_bench(ag_scorer(adm, v))
  err <- expect_error(hr_report(mixed, B = 100, confirmatory = TRUE),
                      class = "hr_dev_not_evidence")
  expect_false(inherits(err, "hr_bench_triage"))
})

test_that("a run store keeps the triage rows and the provenance, and its scores leave triage out", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  fail <- hr_judge_admit(v, sens_min = 0.95, spec_min = 0.95)
  pass <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.65)
  b_fail <- ag_bench(hr_scorer_judge(cfg, v, ag_grader(), admission = fail))
  b_pass <- ag_bench(hr_scorer_judge(cfg, v, ag_grader(), admission = pass))
  s <- hr_store(file.path(withr::local_tempdir(), "runs"), holds = "runs")
  u_fail <- hr_store_put(s, b_fail)
  u_pass <- hr_store_put(s, b_pass)
  back <- hr_store_bench(s, u_fail)
  expect_identical(back$reportable, rep(FALSE, 6))
  expect_identical(attr(back, "scorer_provenance"), attr(b_fail, "scorer_provenance"))
  expect_false(attr(back, "scorer_provenance")$admitted)
  # By default only reportable rows come back: none from the failed judge,
  # the test-split rows from the admitted one.
  expect_identical(nrow(hr_store_scores(s, bench = u_fail)), 0L)
  expect_identical(nrow(hr_store_scores(s, bench = u_pass)), 4L)
  all_fail <- hr_store_scores(s, bench = u_fail, reportable_only = FALSE)
  expect_identical(nrow(all_fail), 6L)
  expect_false(any(all_fail$reportable))
})

test_that("the judge reads a number label in plain digits", {
  cfg <- ag_config()
  v <- hr_judge_validate(cfg, ag_labels(), B = 0)
  cl <- ag_grader()
  sc <- suppressWarnings(hr_scorer_judge(cfg, v, cl))
  asked <- function(label) {
    sc$fn(NULL, "200000", label)
    calls <- cl$calls()
    calls[[length(calls)]]$messages[[2]]$content
  }
  expect_match(asked(200000), "Reference answer:\n200000", fixed = TRUE)
  expect_match(asked(list(1e-5, "x")), "- 0.00001\n- x", fixed = TRUE)
  expect_match(asked(45.2), "Reference answer:\n45.2", fixed = TRUE)
  withr::local_options(OutDec = ",")
  expect_match(asked(45.2), "Reference answer:\n45.2", fixed = TRUE)
})
