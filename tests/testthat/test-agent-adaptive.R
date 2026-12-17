test_that("defaults keep existing config hashes and a profile cannot delegate repairs", {
  current <- hr_config("automated")
  old <- current
  keys <- c("repair.policy", "repair.proposals", "repair.patience")
  old$values[keys] <- NULL
  expect_identical(hr_config_hash(old), hr_config_hash(current))
  expect_identical(current$values[["repair.policy"]], "fixed")
  expect_false(current$values[["repair.proposals"]])
  on <- hr_config("automated", repair.policy = "adaptive", repair.patience = 4L)
  expect_false(identical(hr_config_hash(on), hr_config_hash(current)))
  expect_warning(hi <- hr_config("automated", repair.patience = 6), "repair.patience")
  expect_warning(lo <- hr_config("automated", repair.patience = -1), "repair.patience")
  expect_equal(hi$values[["repair.patience"]], 5)
  expect_equal(lo$values[["repair.patience"]], 0)
  expect_error(hr_config("automated", repair.policy = "always"))
  for (key in keys) {
    expect_error(hr_config("automated", overlay = on$values[key]), class = "hr_locked_setting")
  }
  expect_error(hr_config("automated", params.model_may_set = TRUE,
                         params.model_bounds = list(repair.patience = c(1, 3))))
})

test_that("only one forecast from the first handoff is recognized", {
  read <- harnessr:::ag_repair_plan
  proposal <- "Repair plan: routine passes"
  expect_identical(read(paste("Done.", proposal, sep = "\n")),
                   list(difficulty = "routine", indicator = "passes"))
  for (bad in list(paste(proposal, proposal, sep = "\n"), "Repair plan: hard failures",
                   "Repair plan: routine failures 100", "Repair plan: complex confidence",
                   paste(proposal, strrep("a", 16385L), sep = "\n"),
                   "I am 100% sure", NA_character_, NULL)) {
    expect_null(read(bad))
  }
})

progress_run <- function(pass = 2L, fail = 1L, skip = 0L, location = "t.R:2:4") {
  list(verdict = list(status = "failed"), tampered = FALSE,
       res = list(counts = list(pass = pass, fail = fail, skip = skip, warn = 0L),
                  failures = data.frame(test = rep("a private name", fail),
                                        location = rep(location, fail),
                                        message = rep("a private failure", fail))))
}

test_that("weak or changed evidence never counts as an identical repeat", {
  read <- harnessr:::ag_repair_evidence
  run <- progress_run()
  expect_null(read(run, NULL))
  bad <- run
  bad$res$counts <- NULL
  expect_null(read(bad, "a"))
  bad <- run
  bad$res$counts$fail <- 2L
  expect_null(read(bad, "a"))
  bad <- run
  bad$res$failures$message <- NA_character_
  expect_null(read(bad, "a"))
  expect_null(read(progress_run(skip = 1L), "a"))
  expect_null(read(within(run, tampered <- TRUE), "a"))
  for (status in c("passed", "error", "timeout")) {
    bad <- run
    bad$verdict$status <- status
    expect_null(read(bad, "a"))
  }
  settings <- list(size = "unknown", patience = 0L)
  decide <- harnessr:::ag_repair_progress
  initial <- decide(NULL, settings, read(run, "a"))
  expect_false(any(grepl("private", capture.output(dput(initial)))))
  expect_identical(initial$difficulty, "unknown")
  expect_identical(initial$action, "retry")
  again <- decide(initial, settings, read(run, "a"))
  expect_identical(again$action, "change_approach")
  expect_identical(decide(again, settings, read(run, "a"))$action, "stop")
  for (other in list(read(run, "b"), read(progress_run(location = "t.R:9:4"), "a"),
                     read(progress_run(pass = 1L), "a"), NULL)) {
    next_step <- decide(again, settings, other)
    expect_identical(next_step$repeated, 0L)
    expect_identical(next_step$action, "retry")
  }
  changed <- decide(initial, settings, read(progress_run(pass = 1L, fail = 2L), "b"))
  expect_identical(changed$outcome, "worse_counts")
  expect_identical(changed$action, "change_approach")
  expect_identical(decide(changed, settings, read(run, "c"))$outcome, "improved_counts")
  fewer <- decide(changed, settings, read(progress_run(pass = 1L), "c"))
  expect_identical(fewer$outcome, "inconclusive")
})

test_that("user limits override forecasts and the gate measures its own counts", {
  read <- harnessr:::ag_repair_evidence
  decide <- harnessr:::ag_repair_progress
  suggest <- harnessr:::ag_repair_plan("Repair plan: routine passes")
  obs <- read(progress_run(), "a")
  multi <- read(progress_run(fail = 2L), "a")
  settings <- list(size = "unknown", patience = 0L)
  first <- decide(NULL, settings, obs, suggest)
  expect_identical(first$indicator, "passes")
  expect_identical(first$difficulty, "routine")
  other <- harnessr:::ag_repair_settings(list(test = "testthat", size = "medium"),
                                        list(repair.policy = "adaptive"))
  expect_identical(decide(NULL, other, obs, suggest)$patience, 2L)
  expect_identical(decide(first, settings, obs)$action, "stop")
  expect_identical(decide(NULL, settings, multi, suggest)$difficulty, "complex")
  expect_identical(decide(NULL, settings, NULL, suggest)$difficulty, "unknown")
  expect_match(harnessr:::ag_repair_feedback(first), "passed 2", fixed = TRUE)
  expect_identical(decide(NULL, list(size = "large", patience = 0L), obs, suggest)$patience, 2L)
  fixed <- list(size = "small", patience = 4L)
  p <- decide(NULL, fixed, obs, suggest)
  expect_identical(p$patience, 4L)
  for (i in seq_len(3L)) {
    p <- decide(p, fixed, obs)
    expect_identical(p$action, "change_approach")
  }
  expect_identical(decide(p, fixed, obs)$action, "stop")
})

test_that("the preview discloses repair choices and synthetic exit counts stay ineligible", {
  local_registries()
  client <- hr_mock_client()
  task <- ag_task(tempdir(), "Fix it.", test = "check", test_parse = "exit", size = "small")
  cfg <- hr_config("automated", model.actor = "mock-model", repair.policy = "adaptive",
                   repair.proposals = TRUE, repair.patience = 4L)
  view <- ag_run_preview(task, cfg)
  expect_false(view$repair$counts)
  expect_identical(view$repair$size, "small")
  expect_output(print(view), "Exit codes alone")
  standard <- ag_task(tempdir(), "Fix it.", test = "testthat", size = "small")
  expect_output(print(ag_run_preview(standard, cfg)), "Repeat limit 4")
  zero <- hr_config("automated", model.actor = "mock-model", repair.policy = "adaptive",
                    repair.rounds = 0L)
  expect_output(print(ag_run_preview(standard, zero)), "No repair rounds")
  expect_length(client$calls(), 0L)
  expect_null(ag_run_preview(ag_task(tempdir(), "Read."), cfg)[["repair"]])
})
