# test-fix-calibrate-intervals.R: the intervals behind the labels of
# hr_experiment_report() and behind the proposals of ag_calibrate().
#
# Three things are held here. With several arms a "detected" label is read
# from an interval that allows for all of them, at the level the MDD beside
# it is computed at, and adjust = "none" gives the reading of one comparison
# back. ag_calibrate()'s default seeds are enough for its default min_runs,
# and too few seeds are said before anything is spent. A proposal needs an
# arm that beats the rerun's difference, and carries the family interval and
# the number of compared arms that change its setting (detected or not). A
# kept row names an arm its label speaks of, min_runs takes whole finite
# numbers only, and print() shows an interval that agrees with the label
# beside it.
#
# The experiments are fixed by construction (no random draws): which tasks
# an arm solves is part of the arm.

# 30 tasks; the reference solves tasks 6 to 20. `edge` also solves tasks 1
# to 5: its own 95% interval leaves out 0, the interval over the family of
# 8 does not. `big` solves every task and is detected either way. The
# `same` arms solve what the reference solves.
family_experiment <- function(seeds = 1:5, n_same = 6,
                              dir = withr::local_tempdir(.local_envir = parent.frame())) {
  tasks <- stats::setNames(lapply(1:30, function(i) list(i = i)), paste0("t", 1:30))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = task$i %in% arm$solves, spent_usd = 0.01, status = "done")
  }
  arms <- c(list(ref = list(solves = 6:20), ref_rerun = list(solves = 6:20),
                 edge = list(solves = 1:20, k = 1), big = list(solves = 1:30, k = 2)),
            stats::setNames(lapply(seq_len(n_same), function(i) list(solves = 6:20, k = 2 + i)),
                            sprintf("same%d", seq_len(n_same))))
  hr_experiment(arms, tasks, runner, dir, seeds = seeds, reruns = "ref_rerun")
}

test_that("a detected label allows for every arm compared, as the MDD beside it does", {
  ex <- family_experiment()
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)
  cmp <- rpt$comparisons
  edge <- cmp[cmp$arm == "edge", ]
  # On its own the comparison leaves out 0; over the family of 8 it does not.
  expect_gt(edge$lower, 0)
  expect_lt(edge$lower_family, 0)
  expect_identical(edge$label, "not detected")
  expect_identical(cmp$label[cmp$arm == "big"], "detected: better")
  expect_gt(cmp$lower_family[cmp$arm == "big"], 0)
  # The family is the comparisons other than the rerun; the rerun is read
  # on its own.
  expect_identical(cmp$family[!cmp$rerun], rep(8L, 8))
  expect_identical(cmp$family[cmp$rerun], 1L)
  expect_identical(cmp$lower_family[cmp$rerun], cmp$lower[cmp$rerun])
  expect_identical(cmp$upper_family[cmp$rerun], cmp$upper[cmp$rerun])
  # The family interval is never narrower than the comparison's own.
  expect_true(all(cmp$lower_family <= cmp$lower + 1e-12))
  expect_true(all(cmp$upper_family >= cmp$upper - 1e-12))
  # It is the interval of hr_report() at the Bonferroni level, the level the
  # MDD's Holm family uses.
  bench <- hr_experiment_bench(ex)
  at <- hr_report(bench, contrasts = cbind("edge", "ref"), B = 100, conf = 1 - 0.05 / 8)
  expect_equal(edge$lower_family, at$contrasts$lower)
  expect_equal(edge$upper_family, at$contrasts$upper)
  expect_match(rpt$notes, "one family", all = FALSE)
  expect_output(print(rpt), "lower_family")
})

test_that("adjust = \"none\" reads each comparison on its own, MDD included, and says so", {
  ex <- family_experiment()
  fam <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)$comparisons
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100, adjust = "none")
  cmp <- rpt$comparisons
  expect_identical(cmp$label[cmp$arm == "edge"], "detected: better")
  expect_identical(cmp$family, rep(1L, nrow(cmp)))
  expect_identical(cmp$lower_family, cmp$lower)
  expect_identical(cmp$upper_family, cmp$upper)
  # The MDD is that of one comparison, below the family's.
  expect_lt(cmp$mdd[cmp$arm == "edge"], fam$mdd[fam$arm == "edge"])
  expect_equal(cmp$mdd[cmp$rerun], fam$mdd[fam$rerun])
  expect_match(rpt$notes, "adjust = \"none\"", all = FALSE)
  expect_error(hr_experiment_report(ex, "ref", rerun = "ref_rerun", adjust = "holm-ish"),
               class = "gr_bad_setting")
})

test_that("one comparison is its own family: nothing changes for it", {
  ex <- family_experiment(n_same = 0)
  ex <- ex[ex$arm %in% c("ref", "ref_rerun", "edge"), ]
  cmp <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)$comparisons
  expect_identical(cmp$family, c(1L, 1L))
  expect_identical(cmp$lower_family, cmp$lower)
  expect_identical(cmp$label[cmp$arm == "edge"], "detected: better")
})

test_that("a descriptive report has no family interval either", {
  ex <- family_experiment(seeds = 1:3)
  cmp <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)$comparisons
  expect_true(all(cmp$label == "descriptive only"))
  expect_true(all(is.na(cmp$lower_family)))
  # With min_runs lowered to the seeds there are, the same runs can detect.
  cmp <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100, min_runs = 3)$comparisons
  expect_identical(cmp$label[cmp$arm == "big"], "detected: better")
})

# Calibration.

test_that("the default seeds of ag_calibrate() are enough for its default min_runs", {
  f <- formals(ag_calibrate)
  expect_true("min_runs" %in% names(f))
  expect_gte(length(eval(f$seeds)), eval(f$min_runs))
  expect_identical(eval(f$adjust)[1L], "bonferroni")
})

test_that("too few seeds are said before anything is spent, and bad values are refused", {
  skip_if_no_agent()
  task <- list(t1 = ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "t1"))
  calls <- 0L
  broken <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    gr_result(FALSE, "", error = "bad request", status = 400L)
  })
  seen <- 0L
  calls_at_warning <- NA_integer_
  # The pairing check fails on this client, so the calibration stops there:
  # the warning has to come before it.
  e <- withCallingHandlers(
    tryCatch(ag_calibrate(broken, "mock-model", task, grid = list(repair.rounds = 2),
                          dir = withr::local_tempdir(), max_usd = 5, seeds = 1:2),
             error = function(e) e),
    ag_too_few_seeds = function(w) {
      seen <<- seen + 1L
      calls_at_warning <<- calls
      expect_match(conditionMessage(w), "cannot propose")
      invokeRestart("muffleWarning")
    })
  expect_s3_class(e, "ag_pairing_failed")
  expect_identical(seen, 1L)
  expect_identical(calls_at_warning, 0L)
  # Seeds that reach min_runs do not warn: the defaults, and a lowered min_runs.
  quiet <- function(...) {
    n <- 0L
    withCallingHandlers(
      tryCatch(ag_calibrate(broken, "mock-model", task, grid = list(repair.rounds = 2),
                            dir = withr::local_tempdir(), max_usd = 5, ...),
               error = function(e) e),
      ag_too_few_seeds = function(w) {
        n <<- n + 1L
        invokeRestart("muffleWarning")
      })
    n
  }
  expect_identical(quiet(), 0L)
  expect_identical(quiet(seeds = 1:2, min_runs = 2), 0L)
  expect_identical(quiet(seeds = 1:4, min_runs = 5), 1L)
  expect_error(ag_calibrate(broken, "mock-model", task, grid = list(repair.rounds = 2),
                            dir = withr::local_tempdir(), max_usd = 5, min_runs = 1),
               class = "gr_bad_setting")
  expect_error(ag_calibrate(broken, "mock-model", task, grid = list(repair.rounds = 2),
                            dir = withr::local_tempdir(), max_usd = 5, adjust = "some"),
               class = "gr_bad_setting")
})

# Proposals from a report whose arms are known. The settings are stand-ins:
# arm `edge` sets repair.rounds to 1, `big` to 2, the `same` arms to 3 and up.
family_settings <- function(n_same = 6) {
  c(list(edge = list(repair.rounds = 1), big = list(repair.rounds = 2)),
    stats::setNames(lapply(seq_len(n_same), function(i) list(repair.rounds = 2 + i)),
                    sprintf("same%d", seq_len(n_same))))
}

test_that("an arm that only its own interval calls better is not proposed", {
  skip_if_no_agent()
  base <- hr_config("automated", repair.rounds = 0)
  ex <- family_experiment()
  ex <- ex[ex$arm != "big", ]
  st <- family_settings()
  st$big <- NULL
  # Seven arms, of which one leaves out 0 on its own: no proposal.
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)
  p <- ag_calibrate_proposals(rpt, st, base, ex, 1:5)
  expect_false(p$change)
  expect_identical(p$label, "no difference detected: keep")
  expect_identical(p$proposed, "1")
  expect_identical(p$selected_from, 7L)
  # The reading of each arm on its own is still there to ask for.
  one <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100, adjust = "none")
  p1 <- ag_calibrate_proposals(one, st, base, ex, 1:5)
  expect_true(p1$change)
  expect_identical(p1$arm, "edge")
})

test_that("a proposal carries the family interval and how many arms it was picked from", {
  skip_if_no_agent()
  base <- hr_config("automated", repair.rounds = 0)
  ex <- family_experiment()
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100)
  p <- ag_calibrate_proposals(rpt, family_settings(), base, ex, 1:5)
  big <- rpt$comparisons[rpt$comparisons$arm == "big", ]
  expect_true(p$change)
  expect_identical(p$arm, "big")
  expect_identical(p$proposed, "2")
  expect_identical(p$lower, big$lower_family)
  expect_identical(p$upper, big$upper_family)
  expect_lt(p$lower, big$lower)
  # One arm was detected better, but it was picked on these tasks from the
  # eight compared arms that change the setting: the count is of those, and
  # the print says the estimate is optimistic.
  expect_identical(p$selected_from, 8L)
  cal <- structure(list(experiment = ex, proposals = p, spent_usd = 0, dir = "x"),
                   class = "ag_calibration")
  expect_output(print(cal), "repair.rounds")
  expect_output(print(cal), "optimistic")
  # A grid of one arm picks from one: nothing to be optimistic about.
  solo <- list(comparisons = data.frame(arm = "a1", label = "detected: better", estimate = 0.4,
                                        lower = 0.2, upper = 0.6, stringsAsFactors = FALSE),
               rerun = list(flip_rate = 0.1, estimate = 0.05), report = list(n_items = 10L))
  p1 <- ag_calibrate_proposals(solo, list(a1 = list(repair.rounds = 1)), base, NULL, 1:5)
  expect_true(p1$change)
  expect_identical(p1$selected_from, 1L)
  cal$proposals <- p1
  expect_false(any(grepl("optimistic", utils::capture.output(print(cal)))))
  # Picked from two: the print says the estimate is optimistic.
  two <- list(comparisons = data.frame(arm = c("a1", "a2"), label = "detected: better",
                                       estimate = c(0.4, 0.6), lower = c(0.2, 0.3),
                                       upper = c(0.6, 0.9), lower_family = c(0.1, 0.2),
                                       upper_family = c(0.7, 1), stringsAsFactors = FALSE),
              rerun = list(flip_rate = 0.1, estimate = 0.05), report = list(n_items = 10L))
  p2 <- ag_calibrate_proposals(two, list(a1 = list(repair.rounds = 1),
                                         a2 = list(repair.rounds = 2)), base, NULL, 1:5)
  expect_true(p2$change)
  expect_identical(p2$arm, "a2")
  expect_identical(p2$selected_from, 2L)
  expect_identical(c(p2$lower, p2$upper), c(0.2, 1))
  cal$proposals <- p2
  expect_output(print(cal), "optimistic")
})

test_that("an arm no further from the reference than the rerun is not proposed", {
  skip_if_no_agent()
  base <- hr_config("automated", repair.rounds = 0)
  fake <- function(estimate, rerun) {
    rpt <- list(comparisons = data.frame(arm = "a1", label = "detected: better",
                                         estimate = estimate, lower = estimate - 0.05,
                                         upper = estimate + 0.05, stringsAsFactors = FALSE),
                rerun = if (!is.null(rerun)) list(flip_rate = 0.2, estimate = rerun),
                report = list(n_items = 10L))
    ag_calibrate_proposals(rpt, list(a1 = list(repair.rounds = 2)), base, NULL, 1:5)
  }
  p <- fake(0.15, rerun = -0.2)
  expect_false(p$change)
  expect_identical(p$label, "detected: better, but no larger than the rerun's difference: keep")
  expect_identical(p$arm, "a1")
  expect_equal(p$estimate, 0.15)
  expect_true(is.na(p$separable))
  # Equal to the rerun's is still no larger.
  expect_false(fake(0.2, rerun = 0.2)$change)
  # Above it, and with no rerun to set it beside, the arm is proposed.
  expect_true(fake(0.25, rerun = -0.2)$change)
  expect_true(fake(0.15, rerun = NULL)$change)
  # A joint arm inside the rerun's difference is not credited either.
  rpt <- list(comparisons = data.frame(arm = "j", label = "detected: better", estimate = 0.1,
                                       lower = 0.02, upper = 0.18, stringsAsFactors = FALSE),
              rerun = list(flip_rate = 0.2, estimate = 0.12), report = list(n_items = 10L))
  pj <- ag_calibrate_proposals(rpt, list(j = list(repair.rounds = 2,
                                                  oversight.self_confidence = TRUE)),
                               base, NULL, 1:5)
  expect_false(any(pj$change))
  expect_true(all(pj$label ==
                    "detected: better, but no larger than the rerun's difference: keep"))
})

# Points raised in review of the fixes above.

test_that("a kept row names an arm its label speaks of, not the highest estimate", {
  skip_if_no_agent()
  base <- hr_config("automated", repair.rounds = 0)
  # a1 was detected better but is inside the rerun's difference; a2 was not
  # detected and has the higher estimate.
  rpt <- list(comparisons = data.frame(arm = c("a1", "a2"),
                                       label = c("detected: better", "not detected"),
                                       estimate = c(0.30, 0.35), lower = c(0.15, -0.1),
                                       upper = c(0.45, 0.6), lower_family = c(0.1, -0.2),
                                       upper_family = c(0.5, 0.7), family = 2L,
                                       stringsAsFactors = FALSE),
              rerun = list(flip_rate = 0.2, estimate = -0.30), report = list(n_items = 10L))
  p <- ag_calibrate_proposals(rpt, list(a1 = list(repair.rounds = 1),
                                        a2 = list(repair.rounds = 2)), base, NULL, 1:5)
  expect_false(p$change)
  expect_identical(p$label, "detected: better, but no larger than the rerun's difference: keep")
  expect_identical(p$arm, "a1")
  expect_identical(p$proposed, "1")
  expect_equal(p$estimate, 0.30)
  expect_gt(p$lower, 0)
  expect_identical(p$selected_from, 2L)
  # The same for a gain explained without the setting: the row rests on the
  # arm that was better, not on an undetected arm with a higher estimate.
  rpt <- list(comparisons = data.frame(arm = c("r2", "j1", "j2"),
                                       label = c("detected: better", "detected: better",
                                                 "not detected"),
                                       estimate = c(0.6, 0.5, 0.7), lower = c(0.4, 0.3, -0.1),
                                       upper = c(0.8, 0.7, 1), stringsAsFactors = FALSE),
              rerun = list(flip_rate = 0.1, estimate = 0.05), report = list(n_items = 10L))
  pj <- ag_calibrate_proposals(rpt, list(
    r2 = list(repair.rounds = 2),
    j1 = list(repair.rounds = 2, oversight.self_confidence = TRUE),
    j2 = list(repair.rounds = 3, oversight.self_confidence = TRUE)), base, NULL, 1:5)
  sc <- pj[pj$setting == "oversight.self_confidence", ]
  expect_false(sc$change)
  expect_identical(sc$label, "better only in arms that are also better without this change: keep")
  expect_identical(sc$arm, "j1")
  expect_gt(sc$lower, 0)
  expect_identical(sc$selected_from, 2L)
  # A kept row with no detected arm still rests on the highest estimate.
  rpt$comparisons$label <- "not detected"
  pn <- ag_calibrate_proposals(rpt, list(
    r2 = list(repair.rounds = 2),
    j1 = list(repair.rounds = 2, oversight.self_confidence = TRUE),
    j2 = list(repair.rounds = 3, oversight.self_confidence = TRUE)), base, NULL, 1:5)
  expect_identical(pn$arm[pn$setting == "oversight.self_confidence"], "j2")
  expect_identical(pn$label[pn$setting == "oversight.self_confidence"],
                   "no difference detected: keep")
})

test_that("min_runs takes one whole finite number only", {
  skip_if_no_agent()
  calls <- 0L
  client <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    gr_result(FALSE, "", error = "bad request", status = 400L)
  })
  for (bad in list(2.5, Inf, -Inf, NA_real_, NaN, 1, 1e10, c(3, 5), "3", NULL)) {
    expect_error(ag_calibrate(client, "mock-model", list(), grid = list(repair.rounds = 2),
                              dir = file.path(withr::local_tempdir(), "never"), max_usd = 5,
                              min_runs = bad),
                 "min_runs", class = "gr_bad_setting")
  }
  expect_identical(calls, 0L)
})

test_that("print() shows the interval the label beside it was read from", {
  ex <- family_experiment(n_same = 1)
  # Three arms besides the rerun and a wide margin: `edge` is equivalent
  # over the family although its own interval leaves out 0.
  rpt <- hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100, margin = 0.4)
  cmp <- rpt$comparisons
  edge <- cmp[cmp$arm == "edge", ]
  expect_identical(edge$label, "equivalent within margin")
  expect_gt(edge$lower, 0)
  expect_lt(edge$lower_family, 0)
  out <- utils::capture.output(print(rpt))
  line <- out[grepl("^  edge ", out)]
  expect_length(line, 1L)
  pp <- function(v) sprintf("%+5.1f", 100 * v)
  expect_match(line, sprintf("[%s, %s]", pp(edge$lower_family), pp(edge$upper_family)),
               fixed = TRUE)
  expect_false(grepl(sprintf("[%s,", pp(edge$lower)), line, fixed = TRUE))
  # The note says which interval is printed and names both labels a
  # comparison's own interval can disagree with.
  note <- rpt$notes[grepl("one family", rpt$notes)]
  expect_match(note, "print() shows that family interval", fixed = TRUE)
  expect_match(note, "equivalent within margin", fixed = TRUE)
  expect_match(note, "not detected", fixed = TRUE)
  # The rerun's row, outside the family, prints its own interval.
  rr <- cmp[cmp$rerun, ]
  expect_match(out[grepl("(rerun)", out, fixed = TRUE)],
               sprintf("[%s, %s]", pp(rr$lower), pp(rr$upper)), fixed = TRUE)
  # A report made before the family columns existed still prints.
  old <- rpt
  old$comparisons$lower_family <- old$comparisons$upper_family <- NULL
  out_old <- utils::capture.output(print(old))
  expect_match(out_old[grepl("^  edge ", out_old)],
               sprintf("[%s, %s]", pp(edge$lower), pp(edge$upper)), fixed = TRUE)
})
