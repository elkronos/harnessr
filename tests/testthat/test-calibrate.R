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

# One calibration from no repair rounds, run once and read by two tests:
# the runs are the slow part of this file. The grid also names a setting at
# its base value (oversight.self_confidence = FALSE), as every arm of a
# crossed grid does for the settings it leaves alone.
known_calibration <- local({
  got <- NULL
  function() {
    if (is.null(got)) {
      d <- tempfile("cal-")
      base <- hr_config("automated", repair.rounds = 0)
      grid <- list(repair.rounds = 2, oversight.self_confidence = FALSE)
      cal <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model", cal_tasks(),
                          grid = grid, dir = d, max_usd = 5, base = base, seeds = 1:5)
      got <<- list(cal = cal, dir = d, base = base, grid = grid)
    }
    got
  }
})

test_that("calibration proposes the setting that is known to be better", {
  skip_if_no_agent()
  k <- known_calibration()
  cal <- k$cal
  d <- k$dir
  expect_s3_class(cal, "ag_calibration")
  expect_true(all(cal$pairing$status == "failed"))
  p <- cal$proposals[cal$proposals$setting == "repair.rounds", ]
  expect_identical(nrow(p), 1L)
  expect_true(p$change)
  expect_identical(p$current, "0")
  expect_identical(p$proposed, "2")
  expect_identical(p$basis, "tested")
  expect_identical(p$label, "detected: better")
  expect_equal(p$estimate, 1)
  expect_true(p$separable)
  # Written down, and nothing applied.
  js <- jsonlite::fromJSON(file.path(d, "proposals.json"))
  expect_false(js$applied)
  expect_identical(js$proposals$proposed[js$proposals$setting == "repair.rounds"], "2")
  expect_identical(hr_config("automated")$values[["repair.rounds"]], 3L)
  expect_output(print(cal), "repair.rounds")
  # A second call resumes: nothing is run again.
  n_before <- nrow(cal$experiment)
  cal2 <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model", cal_tasks(),
                       grid = k$grid, dir = d, max_usd = 5, base = k$base, seeds = 1:5)
  expect_identical(nrow(cal2$experiment), n_before)
  expect_identical(cal2$proposals, cal$proposals)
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

# Attribution. A proposal for a setting may rest only on arms that change
# that setting; the report is a stand-in, so the labels are known.
# `compared` names the arms the report has a row for: an arm the budget
# never reached is in the grid and not in the comparisons.
fake_calibration <- function(base, settings, labels, estimates, compared = names(settings)) {
  arms <- lapply(settings, function(v) {
    do.call(hr_config, c(list(base$profile), utils::modifyList(ag_config_overrides(base), v)))
  })
  report <- list(comparisons = data.frame(arm = as.character(compared), label = labels,
                                          estimate = estimates, lower = estimates - 0.1,
                                          upper = estimates + 0.1, stringsAsFactors = FALSE),
                 report = list(n_items = 10L))
  ag_calibrate_proposals(report, settings, base, NULL, 1:5, arms = arms)
}

test_that("a setting is not credited with a gain its own change did not show", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base,
    list(a1 = list(repair.rounds = 2, oversight.self_confidence = FALSE),
         a2 = list(repair.rounds = 2, oversight.self_confidence = TRUE),
         a3 = list(repair.rounds = 0, oversight.self_confidence = TRUE)),
    c("detected: better", "no difference detected", "no difference detected"),
    c(0.8, 0.1, 0))
  rr <- p[p$setting == "repair.rounds", ]
  sc <- p[p$setting == "oversight.self_confidence", ]
  expect_true(rr$change)
  expect_identical(rr$proposed, "2")
  expect_identical(rr$label, "detected: better")
  expect_identical(rr$arm, "a1")
  expect_true(rr$separable)
  expect_false(sc$change)
  expect_match(sc$label, "keep")
  expect_identical(sc$arm, "a3")
  expect_true(is.na(sc$separable))
  # No row says a change is proposed to the value the setting already has.
  expect_false(any(p$change & p$proposed == p$current))
})

test_that("a gain explained without a setting's change is not credited to it", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base,
    list(a1 = list(repair.rounds = 2, oversight.self_confidence = FALSE),
         a2 = list(repair.rounds = 2, oversight.self_confidence = TRUE)),
    c("detected: better", "detected: better"), c(0.8, 0.9))
  sc <- p[p$setting == "oversight.self_confidence", ]
  expect_false(sc$change)
  expect_match(sc$label, "also better without this change: keep")
  expect_identical(p$arm[p$setting == "repair.rounds"], "a1")
})

test_that("an arm that changes two settings at once is proposed as not separable", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base,
    list(both = list(repair.rounds = 2, oversight.self_confidence = TRUE)),
    "detected: better", 0.8)
  expect_true(all(p$change))
  expect_false(any(p$separable))
  expect_match(p$label[p$setting == "repair.rounds"],
               "together with oversight.self_confidence (not separable)", fixed = TRUE)
  expect_identical(p$proposed[p$setting == "oversight.self_confidence"], "TRUE")
})

test_that("a setting no arm varies from the base says so", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base,
    list(a1 = list(repair.rounds = 2, oversight.self_confidence = FALSE)),
    "detected: better", 0.8)
  sc <- p[p$setting == "oversight.self_confidence", ]
  expect_false(sc$change)
  expect_identical(sc$proposed, sc$current)
  expect_match(sc$label, "not varied")
  expect_true(is.na(sc$estimate))
  expect_true(is.na(sc$arm))
})

test_that("a setting varied only in an arm that had no runs is not called unvaried", {
  base <- hr_config("automated", repair.rounds = 0)
  # Arm b is in the grid; the report has no comparison for it.
  p <- fake_calibration(base,
    list(a = list(repair.rounds = 2), b = list(oversight.self_confidence = TRUE)),
    "detected: better", 0.8, compared = "a")
  sc <- p[p$setting == "oversight.self_confidence", ]
  expect_false(sc$change)
  expect_identical(sc$label, "not compared (no runs): keep")
  expect_identical(sc$proposed, sc$current)
  expect_true(is.na(sc$estimate))
  expect_true(is.na(sc$arm))
  expect_true(is.na(sc$separable))
  expect_identical(p$label[p$setting == "repair.rounds"], "detected: better")
})

test_that("a kept setting names its arm when no arm has an estimate", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base, list(a1 = list(repair.rounds = 2), a2 = list(repair.rounds = 3)),
                        c("descriptive only", "descriptive only"), c(NA_real_, NA_real_))
  expect_false(p$change)
  expect_identical(p$label, "too few seeds to tell: keep")
  expect_identical(p$arm, "a1")
  expect_true(is.na(p$estimate))
  # An arm with an estimate is still preferred to one without.
  p <- fake_calibration(base, list(a1 = list(repair.rounds = 2), a2 = list(repair.rounds = 3)),
                        c("descriptive only", "no difference detected"), c(NA_real_, 0.1))
  expect_identical(p$arm, "a2")
  expect_identical(p$label, "no difference detected: keep")
})

test_that("a comparison without a label is not read as a result", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base, list(a1 = list(repair.rounds = 2)), NA_character_, 0.3)
  expect_false(p$change)
  expect_identical(p$label, "no difference detected: keep")
  expect_identical(p$arm, "a1")
})

test_that("a grid with no arm left gives no proposals, and prints", {
  base <- hr_config("automated", repair.rounds = 0)
  p <- fake_calibration(base, list(), character(0), numeric(0))
  expect_s3_class(p, "data.frame")
  expect_identical(nrow(p), 0L)
  expect_true("separable" %in% names(p))
  cal <- structure(list(experiment = data.frame(arm = character(0)), proposals = p,
                        spent_usd = 0, dir = "d"), class = "ag_calibration")
  expect_output(print(cal), "No proposals")
})

test_that("a winning arm does not credit a setting it left at the base value", {
  skip_if_no_agent()
  # End to end: the one tested arm sets repair.rounds to 2 and names
  # oversight.self_confidence at its base value. The arm is detected better;
  # only repair.rounds may be credited.
  k <- known_calibration()
  cal <- k$cal
  expect_true(any(cal$report$comparisons$label == "detected: better"))
  p <- cal$proposals
  expect_setequal(p$setting, c("repair.rounds", "oversight.self_confidence"))
  sc <- p[p$setting == "oversight.self_confidence", ]
  expect_false(sc$change)
  expect_identical(sc$proposed, sc$current)
  expect_identical(sc$label, "not varied from the base: keep")
  expect_true(is.na(sc$arm))
  expect_true(is.na(sc$separable))
  expect_false(any(p$change & p$proposed == p$current))
  expect_output(print(cal), "oversight.self_confidence +FALSE -> keep")
  expect_output(print(cal), "repair.rounds +0 -> 2 +\\(detected: better\\)")
  js <- jsonlite::fromJSON(file.path(k$dir, "proposals.json"))
  expect_identical(js$proposals$change[js$proposals$setting == "oversight.self_confidence"], FALSE)
  expect_identical(js$proposals$change[js$proposals$setting == "repair.rounds"], TRUE)
})
