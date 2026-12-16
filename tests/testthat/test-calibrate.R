# test-calibrate.R: calibration on a stand-in model whose best setting is
# known. The model makes a wrong edit first and fixes it only when the
# tests come back failing, so a run with no repair round fails and one with
# a repair round passes. Calibrating from no repair rounds must propose one;
# nothing may be changed; and a model whose tool calls are malformed stops
# the calibration at the pairing check.

repairing_model <- function() {
  hr_mock_client(function(messages, params) {
    last <- messages[[length(messages)]]
    edits <- sum(vapply(messages, function(m) length(m$tool_calls) > 0L, logical(1)))
    said <- function(t) gr_result(TRUE, t, finish_reason = "stop",
                                  usage = list(input = 40L, output = 5L))
    call <- function(id, old, new) {
      gr_result(TRUE, "", finish_reason = "tool_calls", usage = list(input = 40L, output = 5L),
                tool_calls = list(ag_tc(id, "edit", path = "R/a.R", old_text = old,
                                        new_text = new)))
    }
    if (identical(last$role, "user") && grepl("tests do not pass", last$content %||% "")) {
      return(call(paste0("r", edits), "x + 3", "x + 1"))
    }
    if (edits == 0L) return(call("w1", "x + 0", "x + 3"))
    said("Done.")
  })
}

# Ten tasks: with fewer, even a jump from none solved to all solved has an
# interval that reaches below zero, and is rightly not called detected.
cal_tasks <- function(n = 10) {
  stats::setNames(lapply(seq_len(n), function(i) {
    ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = paste0("t", i))
  }), paste0("t", seq_len(n)))
}

test_that("calibration proposes the setting that is known to be better", {
  skip_if_no_agent()
  d <- withr::local_tempdir()
  base <- hr_config("automated", repair.rounds = 0)
  cal <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model", cal_tasks(),
                      grid = list(repair.rounds = 2), dir = d, max_usd = 5, base = base,
                      seeds = 1:5)
  expect_s3_class(cal, "ag_calibration")
  expect_true(all(cal$pairing$status == "failed"))
  p <- cal$proposals
  expect_identical(p$setting, "repair.rounds")
  expect_true(p$change)
  expect_identical(p$current, "0")
  expect_identical(p$proposed, "2")
  expect_identical(p$basis, "tested")
  expect_identical(p$label, "detected: better")
  expect_equal(p$estimate, 1)
  # Written down, and nothing applied.
  js <- jsonlite::fromJSON(file.path(d, "proposals.json"))
  expect_false(js$applied)
  expect_identical(js$proposals$proposed, "2")
  expect_identical(hr_config("automated")$values[["repair.rounds"]], 3L)
  expect_output(print(cal), "repair.rounds")
  # A second call resumes: nothing is run again.
  n_before <- nrow(cal$experiment)
  cal2 <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model", cal_tasks(),
                       grid = list(repair.rounds = 2), dir = d, max_usd = 5, base = base,
                       seeds = 1:5)
  expect_identical(nrow(cal2$experiment), n_before)
})

test_that("a setting that makes no difference is kept", {
  skip_if_no_agent()
  cal <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model", cal_tasks(4),
                      grid = list(repair.rounds = 2), dir = withr::local_tempdir(),
                      max_usd = 5, base = hr_config("automated", repair.rounds = 1),
                      seeds = 1:5)
  expect_false(cal$proposals$change)
  expect_match(cal$proposals$label, "keep")
})

test_that("a model whose pairing fails stops the calibration", {
  skip_if_no_agent()
  broken <- hr_mock_client(function(m, p) gr_result(FALSE, "", error = "bad request",
                                                    status = 400L))
  expect_error(ag_calibrate(broken, "mock-model", cal_tasks(2), grid = list(repair.rounds = 2),
                            dir = withr::local_tempdir(), max_usd = 5),
               class = "ag_pairing_failed")
})

test_that("bad arguments are refused", {
  skip_if_no_agent()
  d <- withr::local_tempdir()
  cl <- repairing_model()
  expect_error(ag_calibrate(cl, "m", cal_tasks(1), list(repair.rounds = 2), d),
               class = "gr_bad_setting")
  expect_error(ag_calibrate(cl, "m", list("x"), list(repair.rounds = 2), d, max_usd = 1),
               class = "gr_bad_setting")
  expect_error(ag_calibrate(cl, "m", cal_tasks(1), list(2), d, max_usd = 1),
               class = "gr_bad_setting")
})

test_that("a pairing run whose tests never pass says what the tests said", {
  skip_if_no_agent()
  # The model only says it is done, so the tests fail every round and the
  # script runs out: the error must carry the test rounds, not the turn alone.
  quitter <- hr_script_client(list("Done.", "Done."))
  e <- tryCatch(ag_calibrate(function(arm, seed) quitter, "mock-model", cal_tasks(1),
                             grid = list(repair.rounds = 3), dir = withr::local_tempdir(),
                             max_usd = 5, base = hr_config("automated", repair.rounds = 2),
                             pairing_tasks = 1),
                error = function(e) e)
  expect_s3_class(e, "ag_pairing_failed")
  expect_match(conditionMessage(e), "Its tests: round 1 failed")
})
