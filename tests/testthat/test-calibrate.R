# test-calibrate.R: calibration on a stand-in model whose best setting is
# known. The model makes a wrong edit first and fixes it only when the
# tests come back failing, so a run with no repair round fails and one with
# a repair round passes. Calibrating from no repair rounds must propose one;
# nothing may be changed; and a model whose tool calls are malformed stops
# the calibration at the pairing check.
#
# Every run of a calibration costs about a second (a sandbox, git, the test
# gate), so the experiments here are the smallest that still show their
# result: see known_calibration().

# `takes_hint`: the model gets a task whose prompt carries a hint right at
# the first edit, so that task passes with no repair round too.
repairing_model <- function(takes_hint = FALSE) {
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
    hinted <- takes_hint && any(vapply(messages, function(m) {
      identical(m$role, "user") && is.character(m$content) &&
        any(grepl("Hint: x + 1", m$content, fixed = TRUE))
    }, logical(1)))
    if (edits == 0L) return(call("w1", "x + 0", if (hinted) "x + 1" else "x + 3"))
    said("Done.")
  })
}

# A test gate that starts quicker than a testthat run: it looks for the
# right line in R/a.R and prints the summary line a testthat run ends with,
# which is all the gate reads of one.
cal_quick_gate <- function() {
  c(file.path(R.home("bin"), "Rscript"), "--vanilla", "-e", paste0(
    "ok <- any(grepl('x + 1', readLines('R/a.R'), fixed = TRUE)); ",
    "cat(sprintf('[ FAIL %d | WARN 0 | SKIP 0 | PASS %d ]\\n', !ok, ok)); ",
    "quit(status = if (ok) 0L else 1L)"))
}

# `hinted`: the tasks whose prompt carries the hint a model may take.
cal_tasks <- function(n = 2, hinted = integer(0), test = "testthat") {
  stats::setNames(lapply(seq_len(n), function(i) {
    ag_task(ag_toy_fix_repo(),
            if (i %in% hinted) "Make f add one. Hint: x + 1." else "Make f add one.",
            test = test, id = paste0("t", i))
  }), paste0("t", seq_len(n)))
}

# One calibration from no repair rounds, run once and read by two tests:
# the runs are the slow part of this file. The grid also names a setting at
# its base value (oversight.self_confidence = FALSE), as every arm of a
# crossed grid does for the settings it leaves alone.
#
# Three tasks and two seeds, 20 runs in all, with min_runs lowered to the
# two seeds. With no repair round the model solves nothing, except the
# hinted third task on seed 2; with repair rounds it solves everything. So
# the arm is ahead by 1, 1 and 0.5 on the three tasks: an estimate of 5/6
# whose interval over the tasks stays above 0. The one task that differs is
# what keeps the experiment this small. Were the arm ahead by the same
# amount on every task, the tasks would show no variance and the report
# would fall back on counting them, and then even a jump from none solved
# to all solved needs ten tasks (150 runs on five seeds) before its
# interval leaves out 0. The gate is the quick one; the pairing tests
# below run testthat itself.
known_model <- function(arm, seed) repairing_model(takes_hint = seed == 2L)
known_calibration <- local({
  got <- NULL
  function() {
    if (is.null(got)) {
      d <- tempfile("cal-")
      base <- hr_config("automated", repair.rounds = 0)
      grid <- list(repair.rounds = 2, oversight.self_confidence = FALSE)
      tasks <- cal_tasks(3, hinted = 3L, test = cal_quick_gate())
      cal <- ag_calibrate(known_model, "mock-model", tasks, grid = grid, dir = d,
                          max_usd = 5, base = base, seeds = 1:2, min_runs = 2)
      got <<- list(cal = cal, dir = d, base = base, grid = grid, tasks = tasks)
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
  # Ahead by 1, 1 and 0.5 on the three tasks, and the whole interval above 0.
  expect_equal(p$estimate, 5 / 6)
  expect_gt(p$lower, 0)
  expect_identical(c(p$n_tasks, p$seeds), c(3L, 2L))
  expect_true(p$separable)
  # Written down, and nothing applied.
  js <- jsonlite::fromJSON(file.path(d, "proposals.json"))
  expect_false(js$applied)
  expect_identical(js$proposals$proposed[js$proposals$setting == "repair.rounds"], "2")
  expect_identical(hr_config("automated")$values[["repair.rounds"]], 3L)
  expect_output(print(cal), "repair.rounds")
  # A second call resumes: nothing is run again.
  n_before <- nrow(cal$experiment)
  cal2 <- ag_calibrate(known_model, "mock-model", k$tasks, grid = k$grid, dir = d,
                       max_usd = 5, base = k$base, seeds = 1:2, min_runs = 2)
  expect_identical(nrow(cal2$experiment), n_before)
  expect_identical(cal2$proposals, cal$proposals)
})

test_that("a setting that makes no difference is kept", {
  skip_if_no_agent()
  # Two tasks on two seeds, both arms solving both on every seed. One task
  # would not do: a report on one task has no interval at all, so its label
  # would be the one for too few seeds, which is another thing.
  cal <- ag_calibrate(function(arm, seed) repairing_model(), "mock-model",
                      cal_tasks(2, test = cal_quick_gate()),
                      grid = list(repair.rounds = 2), dir = withr::local_tempdir(),
                      max_usd = 5, base = hr_config("automated", repair.rounds = 1),
                      seeds = 1:2, min_runs = 2)
  expect_identical(unique(cal$experiment$status), "passed")
  expect_false(cal$proposals$change)
  expect_identical(cal$proposals$label, "no difference detected: keep")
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
  arms <- lapply(settings, function(v) ag_calibrate_config(base, v))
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

test_that("the calibration script gives its workers the price of the model", {
  # dev/ is not in an installed package.
  path <- test_path("..", "..", "dev", "experiments", "calibrate.R")
  if (!file.exists(path)) return(succeed())
  code <- as.list(parse(path))
  assigned <- function(e, name) is.call(e) && identical(e[[1]], as.name("<-")) &&
    identical(e[[2]], as.name(name))
  env <- new.env(parent = globalenv())
  for (e in code) if (assigned(e, "register_price")) eval(e, env)
  call <- Filter(function(e) assigned(e, "cal"), code)[[1]][[3]]
  expect_identical(call$worker_setup, as.name("worker_setup"))
  setup <- env$register_price(list(id = "calibrated-model", context_window = 1000, max_output = 10L, input_usd = 2,
                                   output_usd = 10))
  runner <- function(arm, task, seed, run_dir) {
    info <- suppressWarnings(harnessr::hr_model_info("calibrated-model"))
    list(correct = TRUE, usd = as.numeric(info$output_usd),
         unpriced = harnessr::hr_options("allow_unpriced"))
  }
  ex <- hr_experiment(list(a = list()), list(t1 = list(), t2 = list()), runner,
                      withr::local_tempdir(), seeds = 1, workers = 2, worker_setup = setup)
  expect_identical(ex$usd, c(10, 10))
  expect_identical(ex$unpriced, c(FALSE, FALSE))
})

test_that("an arm holds the grid's map in place of the base's", {
  base <- hr_config("automated", controller.rules = list(bugfix = "p1"), budget.max_usd = 0.5)
  # The arms as ag_calibrate() makes them, before anything runs.
  arm <- function(vals) {
    testthat::local_mocked_bindings(ag_notes_check_tasks = function(configs, tasks) {
      stop(structure(class = c("cal_arms", "error", "condition"),
                     list(message = "arms", call = NULL, arms = configs)))
    }, .package = "harnessr")
    grid <- as.data.frame(lapply(vals, function(v) I(list(v))))
    e <- tryCatch(ag_calibrate(hr_mock_client("x"), "mock-model", cal_tasks(1), grid = grid,
                               dir = withr::local_tempdir(), base = base, max_usd = 5),
                  cal_arms = function(e) e)
    # The grid's one arm, after the reference and its rerun.
    e$arms[[length(e$arms)]]
  }
  one <- arm(list(controller.rules = list(feature = "p2")))
  expect_identical(hr_config_hash(one),
                   hr_config_hash(hr_config("automated", controller.rules = list(feature = "p2"),
                                            budget.max_usd = 0.5)))
  expect_length(arm(list(controller.rules = list()))$values$controller.rules, 0L)
  expect_identical(arm(list(repair.rounds = 1))$values$controller.rules, list(bugfix = "p1"))
  expect_error(ag_calibrate_grid(list(repair.rounds = 1, repair.rounds = 2)), "repair.rounds",
               class = "gr_bad_setting")
})

test_that("a map with an entry moved to another name is proposed, and shown with its names", {
  base <- hr_config("automated", controller.rules = list(bugfix = "p1"))
  prop <- function(map, base_cfg = base) {
    fake_calibration(base_cfg, list(a = list(controller.rules = map)), "detected: better", 0.8)
  }
  p <- prop(list(feature = "p1"))
  expect_true(p$change)
  expect_identical(p$label, "detected: better")
  expect_identical(c(p$current, p$proposed), c("bugfix=p1", "feature=p1"))
  # The rules taken away, and rules where there were none.
  p <- prop(list())
  expect_true(p$change)
  expect_identical(p$proposed, "(none)")
  p <- prop(list(bugfix = "p1", "*" = "p2"), hr_config("automated"))
  expect_true(p$change)
  expect_identical(c(p$current, p$proposed), c("(none)", "bugfix=p1, *=p2"))
  # The same map is no change, in any order.
  p <- prop(list(bugfix = "p1"))
  expect_false(p$change)
  expect_match(p$label, "not varied")
  two <- hr_config("automated", controller.rules = list(bugfix = "p1", feature = "p2"))
  expect_false(prop(list(feature = "p2", bugfix = "p1"), two)$change)
  # The values are compared too, each with its own name.
  tight <- list(context.trigger_fraction = c(0.5, 0.6))
  p <- fake_calibration(hr_config("automated", params.model_bounds = tight),
                        list(a = list(params.model_bounds = list(
                          context.trigger_fraction = c(0.5, 0.9)))), "detected: better", 0.8)
  expect_true(p$change)
  expect_identical(p$current, "context.trigger_fraction=0.5, 0.6")
})

test_that("a round number in a calibration key matches its digits, and a record made before still holds", {
  graded <- data.frame(score = rep(c(0.9, 0.2), 20), correct = rep(c(TRUE, FALSE), 20),
                       answerable = rep(c(TRUE, TRUE, TRUE, FALSE), 10))
  key <- list(served_model = "m-2026", version = 1e5, task = "qa", format = "pdf",
              prompt_hash = "abc", effort = NA, module = "iterative")
  cal <- hr_calibrate_signal("demo", graded, key, seed = 1, B = 0)
  valid <- function(version, cal) {
    as.logical(hr_calibration_valid(cal, utils::modifyList(key, list(version = version))))
  }
  expect_true(valid(1e5, cal))
  expect_true(valid(100000L, cal))
  expect_true(valid("100000", cal))
  expect_false(valid(100001, cal))
  cal$key$version <- "1e+05"
  expect_true(valid(1e5, cal))
  expect_false(valid(200000, cal))
})
