# Calibration: what the third review found. An arm that sets model.actor is
# asked on that model. A failed pairing check does not block the next call,
# and a check the budget never ran is not a pass. The grid's budget allows
# for the dearest arm. A row states the seeds its estimate rests on, and a
# setting whose arm was detected worse says so. The sandbox's own arguments
# reach every run.

f3_tasks <- function(n = 2, test = "true") {
  stats::setNames(lapply(seq_len(n), function(i) {
    ag_task(ag_toy_fix_repo(), "Make f add one.", test = test, id = paste0("t", i))
  }), paste0("t", seq_len(n)))
}

# A stand-in report with known labels, as hr_experiment_report() shapes it.
f3_report <- function(arm, label, estimate, runs = NULL) {
  list(comparisons = data.frame(arm = arm, label = label, estimate = estimate,
                                lower = estimate - 0.15, upper = estimate + 0.15,
                                lower_family = estimate - 0.15,
                                upper_family = estimate + 0.15, stringsAsFactors = FALSE),
       report = c(list(n_items = 10L), if (!is.null(runs)) list(runs = runs)))
}

test_that("an arm that sets model.actor is asked on that model", {
  skip_if_no_agent()
  seen <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    seen <<- c(seen, as.character(params$model %||% NA))
    "Done."
  })
  d <- withr::local_tempdir()
  cal <- suppressWarnings(ag_calibrate(
    cl, "model-A", f3_tasks(), grid = list(model.actor = "model-B"), dir = d, max_usd = 5,
    base = hr_config("automated", guards.empty_patch = FALSE), seeds = 1:2, min_runs = 2))
  expect_setequal(unique(seen), c("model-A", "model-B"))
  model_of <- function(arm) {
    f <- list.files(file.path(d, "grid", "runs", arm), "run.json", recursive = TRUE,
                    full.names = TRUE)
    unique(vapply(f, function(x) jsonlite::fromJSON(x)$model, character(1)))
  }
  expect_identical(model_of("model.actor-model-B"), "model-B")
  expect_identical(model_of("reference"), "model-A")
  expect_identical(model_of("reference_rerun"), "model-A")
  p <- cal$proposals
  expect_identical(p$setting, "model.actor")
  # The reference ran on the `model` argument, so that is the current value.
  expect_identical(p$current, "model-A")
  expect_identical(p$arm, "model.actor-model-B")
})

test_that("safety.sandbox in the grid is refused when `sandbox` is given", {
  skip_if_no_agent()
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    "Done."
  })
  expect_error(ag_calibrate(cl, "mock-model", f3_tasks(1),
                            grid = list(safety.sandbox = "copy"),
                            dir = withr::local_tempdir(), max_usd = 5, sandbox = "copy"),
               class = "gr_bad_setting")
  expect_identical(n, 0L)
})

test_that("a setting whose arm was detected worse says so", {
  base <- hr_config("automated", repair.rounds = 3L)
  p <- ag_calibrate_proposals(f3_report("steps5", "detected: worse", -0.3),
                              list(steps5 = list(repair.rounds = 1L)), base, NULL, 1:3)
  expect_false(p$change)
  expect_identical(p$label, "detected: worse: keep")
  expect_identical(p$arm, "steps5")
  expect_equal(c(p$estimate, p$lower, p$upper), c(-0.3, -0.45, -0.15))
  # One arm worse and one not detected: neither label alone is true of both.
  p <- ag_calibrate_proposals(
    f3_report(c("steps5", "steps8"), c("detected: worse", "not detected"), c(-0.3, 0.02)),
    list(steps5 = list(repair.rounds = 1L), steps8 = list(repair.rounds = 2L)), base, NULL, 1:3)
  expect_identical(p$label, "detected: worse in 1 of 2 arm(s): keep")
  # No arm worse: the label is as it was.
  p <- ag_calibrate_proposals(f3_report("steps5", "not detected", -0.02),
                              list(steps5 = list(repair.rounds = 1L)), base, NULL, 1:3)
  expect_identical(p$label, "no difference detected: keep")
})

test_that("a failed pairing check is run again by the next call", {
  skip_if_no_agent()
  broken <- hr_mock_client(function(m, p) stop("the gateway rejected the request"))
  n_good <- 0L
  good <- hr_mock_client(function(m, p) {
    n_good <<- n_good + 1L
    "Done."
  })
  d <- withr::local_tempdir()
  go <- function(client) {
    suppressWarnings(ag_calibrate(client, "mock-model", f3_tasks(1), list(repair.rounds = 1L),
                                  d, max_usd = 5,
                                  base = hr_config("automated", guards.empty_patch = FALSE),
                                  seeds = 1:2, min_runs = 2, tasks_changed = "ignore"))
  }
  e <- tryCatch(go(broken), error = function(e) e)
  expect_s3_class(e, "ag_pairing_failed")
  expect_match(conditionMessage(e), "pairing-failed-1", fixed = TRUE)
  expect_match(conditionMessage(e), "runs the check again", fixed = TRUE)
  # The failed runs are kept to be read, out of the way of the next check.
  expect_identical(nrow(hr_experiment_read(file.path(d, "pairing-failed-1"))), 1L)
  expect_false(file.exists(file.path(d, "pairing", "results.jsonl")))
  cal <- go(good)
  expect_s3_class(cal, "ag_calibration")
  expect_gt(n_good, 0L)
  expect_false(any(cal$pairing$status == "error"))
  # A second failure takes the next free folder.
  d2 <- withr::local_tempdir()
  dir.create(file.path(d2, "pairing-failed-1"))
  e <- tryCatch(suppressWarnings(ag_calibrate(broken, "mock-model", f3_tasks(1),
                                              list(repair.rounds = 1L), d2, max_usd = 5)),
                error = function(e) e)
  expect_match(conditionMessage(e), "pairing-failed-2", fixed = TRUE)
})

test_that("what failed pairing checks spent still counts toward the budget", {
  d <- withr::local_tempdir()
  old <- file.path(d, "pairing-failed-1")
  dir.create(old)
  writeLines(as.character(jsonlite::toJSON(
    list(arm = "pairing", arm_hash = "h", task = "t1", seed = 1L, correct = FALSE,
         status = "error", spent_usd = 2.5), auto_unbox = TRUE)),
    file.path(old, "results.jsonl"))
  expect_equal(ag_pairing_failed_spend(d), 2.5)
  expect_identical(ag_pairing_failed_spend(withr::local_tempdir()), 0)
  skip_if_no_agent()
  n <- 0L
  cl <- hr_mock_client(function(m, p) {
    n <<- n + 1L
    "Done."
  })
  expect_error(suppressWarnings(ag_calibrate(cl, "mock-model", f3_tasks(1),
                                             list(repair.rounds = 1L), d, max_usd = 2)),
               class = "ag_pairing_not_run")
  expect_identical(n, 0L)
})

test_that("a pairing check the budget never ran is not a pass", {
  skip_if_no_agent()
  n <- 0L
  dead <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    stop("401 unauthorized")
  })
  base <- hr_config("automated", repair.rounds = 0)
  expect_identical(base$values[["budget.max_usd"]], 3)
  e <- tryCatch(suppressWarnings(ag_calibrate(dead, "mock-model", f3_tasks(),
                                              grid = list(repair.rounds = 2),
                                              dir = withr::local_tempdir(), max_usd = 1.5,
                                              base = base, seeds = 1:2, min_runs = 2)),
                error = function(e) e)
  expect_s3_class(e, "ag_pairing_not_run")
  expect_match(conditionMessage(e), "0 of 2 run(s)", fixed = TRUE)
  expect_match(conditionMessage(e), "max_usd", fixed = TRUE)
  expect_identical(n, 0L)
  # With room for the runs the same client is caught, as before.
  expect_error(suppressWarnings(ag_calibrate(dead, "mock-model", f3_tasks(),
                                             grid = list(repair.rounds = 2),
                                             dir = withr::local_tempdir(), max_usd = 7,
                                             base = base, seeds = 1:2, min_runs = 2)),
               class = "ag_pairing_failed")
})

test_that("the grid's budget allows for the arm with the highest cap", {
  skip_if_no_agent()
  # hr_experiment() is told what one run may cost: the pairing check the
  # base's cap, the grid the largest cap of its arms.
  told <- list()
  real <- hr_experiment
  local_mocked_bindings(hr_experiment = function(arms, tasks, runner, dir, ..., run_usd = NULL) {
    told[[basename(dir)]] <<- run_usd
    real(arms, tasks, runner, dir, ..., run_usd = run_usd)
  })
  cl <- hr_mock_client(function(m, p) "Done.")
  base <- hr_config("automated", budget.max_usd = 1, guards.empty_patch = FALSE)
  # The budget has room for the pairing run (at most 1) and for no grid run
  # (at most 50 each): nothing is started that could go past max_usd.
  expect_warning(
    cal <- ag_calibrate(cl, "mock-model", f3_tasks(1), grid = list(budget.max_usd = 50),
                        dir = withr::local_tempdir(), max_usd = 3, base = base, seeds = 1:3),
    class = "ag_calibration_empty")
  expect_identical(told$pairing, 1)
  expect_identical(told$grid, 50)
  expect_identical(nrow(cal$pairing), 1L)
  expect_identical(nrow(cal$experiment), 0L)
  expect_identical(nrow(cal$proposals), 0L)
  # A grid that leaves the cap alone is told the base's, as before.
  cal <- suppressWarnings(ag_calibrate(cl, "mock-model", f3_tasks(1),
                                       grid = list(repair.rounds = 1L),
                                       dir = withr::local_tempdir(), max_usd = 30, base = base,
                                       seeds = 1:2, min_runs = 2))
  expect_identical(told$grid, 1)
  expect_gt(nrow(cal$experiment), 0L)
})

test_that("a proposal states the seeds the report compared", {
  base <- hr_config("automated", repair.rounds = 0)
  settings <- list(`repair.rounds-1` = list(repair.rounds = 1L))
  p <- ag_calibrate_proposals(f3_report("repair.rounds-1", "detected: better", 0.6, runs = 3L),
                              settings, base, NULL, seeds = 1:5)
  expect_identical(p$seeds, 3L)
  # A report that does not say: not known, and not the seeds asked for.
  p <- ag_calibrate_proposals(f3_report("repair.rounds-1", "detected: better", 0.6),
                              settings, base, NULL, seeds = 1:5)
  expect_identical(p$seeds, NA_integer_)
  # From a real experiment whose budget ends inside seed 4.
  set.seed(1)
  tasks <- stats::setNames(lapply(1:12, function(i) list(p = 0.3)), paste0("t", 1:12))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = stats::runif(1) < task$p + arm$a, spent_usd = 0.01)
  }
  arms <- list(reference = list(a = 0), reference_rerun = list(a = 0),
               `repair.rounds-1` = list(a = 0.6))
  ex <- suppressWarnings(hr_experiment(arms, tasks, runner, withr::local_tempdir(), seeds = 1:5,
                                       max_usd = 1.25, run_usd = 0.01,
                                       reruns = "reference_rerun"))
  rpt <- suppressWarnings(hr_experiment_report(ex, "reference", rerun = "reference_rerun",
                                               min_runs = 3))
  expect_identical(as.integer(rpt$report$runs), 3L)
  p <- ag_calibrate_proposals(rpt, settings, base, ex, seeds = 1:5)
  expect_identical(p$seeds, 3L)
  expect_identical(p$n_tasks, 12L)
})

test_that("sandbox_args reach every run's sandbox, and only the sandbox", {
  skip_if_no_agent()
  got <- list()
  local_mocked_bindings(ag_runner_build = function(client, model = NULL, sandbox = NULL,
                                                   sandbox_args = list(), check = TRUE) {
    got[[length(got) + 1L]] <<- list(model = model, sandbox = sandbox, args = sandbox_args)
    function(arm, task, seed, run_dir) list(correct = TRUE, status = "passed", spent_usd = 0)
  })
  cl <- hr_mock_client(function(m, p) "Done.")
  cal <- suppressWarnings(ag_calibrate(
    cl, "mock-model", f3_tasks(1), grid = list(repair.rounds = 1L),
    dir = withr::local_tempdir(), max_usd = 30, seeds = 1:2, min_runs = 2,
    sandbox = "container", sandbox_args = list(image = "my-image:1", memory = "6g")))
  expect_gt(length(got), 0L)
  for (g in got) {
    expect_identical(g$sandbox, "container")
    expect_identical(g$args, list(image = "my-image:1", memory = "6g"))
  }
  expect_identical(names(formals(ag_calibrate))[length(formals(ag_calibrate))], "sandbox_args")
  expect_identical(formals(ag_calibrate)$sandbox_args, quote(list()))
  # Not a list, not named, or an argument of the run itself: refused before
  # anything is run.
  n <- length(got)
  for (bad in list("6g", list("6g"), list(memory = "6g", memory = "8g"),
                   list(allow_uncapped = TRUE), list(approve = function(...) TRUE),
                   list(model = "other"))) {
    expect_error(ag_calibrate(cl, "mock-model", f3_tasks(1), grid = list(repair.rounds = 1L),
                              dir = withr::local_tempdir(), max_usd = 30, sandbox_args = bad),
                 class = "gr_bad_setting")
  }
  expect_identical(length(got), n)
})

test_that("a folder calibrated on one model is refused for another", {
  skip_if_no_agent()
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    "Done."
  })
  d <- withr::local_tempdir()
  tasks <- f3_tasks(1)
  go <- function(model, dir = d) {
    suppressWarnings(ag_calibrate(
      cl, model, tasks, grid = list(repair.rounds = 1L), dir = dir, max_usd = 5,
      base = hr_config("automated", guards.empty_patch = FALSE), seeds = 1:2, min_runs = 2,
      pairing_tasks = 1, sandbox = "copy"))
  }
  go("model-1")
  sent <- n
  # The same call again reads its runs back.
  go("model-1")
  expect_identical(n, sent)
  expect_error(go("model-2"), class = "hr_experiment_changed")
  expect_identical(jsonlite::fromJSON(file.path(d, "proposals.json"))$model, "model-1")
})

# A calibration whose runner gives the records of `record(n)`.
f3_spend <- function(dir, record, max_usd, tasks = f3_tasks(1), run_usd = 0.5) {
  n <- 0L
  testthat::local_mocked_bindings(ag_runner_build = function(...) {
    function(arm, task, seed, run_dir) {
      n <<- n + 1L
      record(n)
    }
  }, .package = "harnessr")
  out <- tryCatch(suppressWarnings(ag_calibrate(
    hr_mock_client(function(m, p) "x"), "m", tasks, grid = list(repair.rounds = 1L), dir = dir,
    max_usd = max_usd, base = hr_config("automated", budget.max_usd = run_usd), seeds = 1:2,
    min_runs = 2, pairing_tasks = 1, sandbox = "copy")), error = function(e) e)
  list(out = out, n = n)
}

test_that("a calibration counts what interrupted runs spent", {
  skip_if_no_agent()
  d <- withr::local_tempdir()
  # What a process killed inside the pairing run leaves.
  left <- file.path(d, "pairing", "runs", "pairing", "t1", "seed-1")
  dir.create(left, recursive = TRUE)
  writeLines("0.4", file.path(left, "spent_usd.txt"))
  good <- function(n) list(correct = TRUE, status = "passed", spent_usd = 0.2)
  got <- f3_spend(d, good, max_usd = 1.7)
  # 0.4 and 0.2 for the check, then grid runs while another 0.5 fits.
  expect_equal(got$out$spent_usd, 0.6 + 0.2 * (got$n - 1))
  expect_lte(got$out$spent_usd, 1.7)
  expect_identical(got$n - 1L, 4L)
})

test_that("a calibration counts a run of unknown cost at its cap", {
  skip_if_no_agent()
  good <- function(n) list(correct = TRUE, status = "passed", spent_usd = 0.5)
  # A check that passed.
  d <- withr::local_tempdir()
  got <- f3_spend(d, function(n) if (n == 1L) utils::modifyList(good(n), list(spent_usd = NA)) else good(n),
                  max_usd = 3, run_usd = 1)
  expect_equal(got$out$spent_usd, 1 + 0.5 * (got$n - 1))
  expect_lte(got$out$spent_usd, 3)
  # A check that failed, after an interrupted attempt of 0.25, then a call
  # whose base has a lower cap: the failed run may have cost the old one.
  d <- withr::local_tempdir()
  left <- file.path(d, "pairing", "runs", "pairing", "t1", "seed-1")
  dir.create(left, recursive = TRUE)
  writeLines("0.25", file.path(left, "spent_usd.txt"))
  bad <- function(n) list(correct = FALSE, status = "error", stop_reason = "x", spent_usd = NA)
  expect_s3_class(f3_spend(d, bad, max_usd = 3, run_usd = 1)$out, "ag_pairing_failed")
  expect_equal(harnessr:::ag_pairing_failed_spend(d, 0.5), 1.25)
  expect_equal(harnessr:::ag_pairing_failed_spend(d, 2), 2.25)
  got <- f3_spend(d, good, max_usd = 3, run_usd = 0.5)
  expect_equal(got$out$spent_usd, 1.25 + 0.5 * got$n)
  expect_lte(got$out$spent_usd, 3)
  # The most the folder was ever given, which hr_experiment() counted by.
  f <- file.path(d, "pairing-failed-1", "experiment.json")
  m <- jsonlite::read_json(f)
  m$budget$run_usd_held <- "4"
  jsonlite::write_json(m, f, auto_unbox = TRUE, null = "null")
  expect_equal(harnessr:::ag_pairing_failed_spend(d, 0.5), 4.25)
})

test_that("a base with a registered profile applied can be calibrated", {
  hr_register_profile("f3-cheap", list(tools.output_tokens = 900), objective = "cost",
                      evidence = list(quality_loss = 0.01))
  on.exit(hr_unregister_profile("f3-cheap"))
  arms <- list()
  testthat::local_mocked_bindings(ag_runner_build = function(...) {
    function(arm, task, seed, run_dir) {
      arms[[hr_config_hash(arm)]] <<- arm
      list(correct = TRUE, status = "passed", spent_usd = 0.01)
    }
  }, .package = "harnessr")
  base <- hr_config_profile_apply(hr_config("automated", repair.rounds = 2), "f3-cheap")
  task <- structure(list(id = "t1", repo = ".", prompt = "p"), class = "ag_task")
  d <- withr::local_tempdir()
  # The row equal to the base is dropped, as with any other base.
  expect_warning(
    ag_calibrate(hr_mock_client(function(m, p) "x"), "m", list(task),
                 grid = list(repair.rounds = c(1L, 2L)), dir = d, max_usd = 20, base = base,
                 seeds = 1:2, min_runs = 2, pairing_tasks = 1, sandbox = "copy"),
    "equal the base")
  expect_length(arms, 2L)
  expect_true(hr_config_hash(base) %in% names(arms))
  other <- arms[[setdiff(names(arms), hr_config_hash(base))]]
  expect_identical(hr_config_diff(base, other)$setting, "repair.rounds")
  expect_identical(other$applied_profile, "f3-cheap")
  expect_identical(other$values$tools.output_tokens, base$values$tools.output_tokens)
})
