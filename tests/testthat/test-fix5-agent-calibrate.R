# test-fix5-agent-calibrate.R: grid values whose arm names clean up alike,
# grids with factor columns, arm names under other number options, and a
# folder whose setup changed. Offline and free.

# A calibration whose runs only note the model their arm would ask.
fix5_calibrate <- function(grid, dir = tempfile("cal-"), ...) {
  asked <- list()
  local_mocked_bindings(ag_runner_build = function(client, model = NULL, ...) {
    function(arm, task, seed, run_dir) {
      asked[[basename(dirname(dirname(run_dir)))]] <<- model %||% arm$values[["model.actor"]]
      list(correct = TRUE, status = "passed", spent_usd = 0.01)
    }
  })
  task <- ag_task(tempdir(), "Make f add one.", test = "true", id = "t1")
  cal <- ag_calibrate(hr_mock_client(), "mock-model", list(task), grid = grid, dir = dir,
                      max_usd = 50, seeds = 1L, min_runs = 2, pairing_tasks = 1, ...)
  c(cal, list(asked = asked))
}

fix5_arms <- function(cal) setdiff(unique(cal$experiment$arm), c("reference", "reference_rerun"))

test_that("two values whose names clean up alike are two arms", {
  cal <- suppressWarnings(fix5_calibrate(list(model.actor = c("org/m-1", "org:m-1"))))
  arms <- fix5_arms(cal)
  # The first keeps the name it has alone, so its folder still matches.
  expect_length(arms, 2L)
  expect_identical(arms[1], "model.actor-org_m-1")
  expect_match(arms[2], "^model[.]actor-org_m-1-[0-9a-f]{8}$")
  expect_identical(unname(cal$asked[arms]), list("org/m-1", "org:m-1"))
})

test_that("a factor column is read as its text, and a repeated row is one arm", {
  grid <- data.frame(tools.catalog = factor(c("bash_only", "bash_only")), repair.rounds = factor(c(1, 1)))
  said <- testthat::capture_warnings(cal <- fix5_calibrate(grid))
  expect_false(any(grepl("equal the base", said)))
  expect_identical(fix5_arms(cal), "tools.catalog-bash_only__repair.rounds-1")
  # The same grid with text and numbers has the same arms and configurations.
  plain <- harnessr:::ag_calibrate_grid(list(tools.catalog = "bash_only", repair.rounds = 1))
  expect_identical(plain, expand.grid(tools.catalog = "bash_only", repair.rounds = 1,
                                      stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE))
  expect_identical(harnessr:::ag_calibrate_grid(list(tools.catalog = factor("bash_only")))$tools.catalog,
                   "bash_only")
})

test_that("a folder's arms are found again under other number options", {
  dir <- withr::local_tempdir()
  # Whole caps, so that only the arm's name is in question.
  go <- function() suppressWarnings(fix5_calibrate(list(context.trigger_fraction = 0.6), dir))
  first <- go()
  expect_identical(fix5_arms(first), "context.trigger_fraction-0.6")
  for (o in list(list(OutDec = ","), list(scipen = -9))) {
    again <- withr::with_options(o, go())
    expect_length(again$asked, 0L)
    expect_identical(again$experiment$arm, first$experiment$arm)
  }
  # The names of other values, as they always were.
  name <- function(v) harnessr:::ag_calibrate_arm_name(list(x = v))
  expect_identical(vapply(list(1 / 3, 1e5, 2000000L, 0.1 + 0.2, c(0.5, 0.25), TRUE), name, ""),
                   paste0("x-", c("0.333333333333333", "1e_05", "2000000", "0.3", "0.5.0.25", "TRUE")))
  expect_identical(getOption("OutDec"), ".")
})

# Make the experiments under `dir` say another version of harnessr ran them.
fix5_other_version <- function(dir) {
  for (f in list.files(dir, "^experiment[.]json$", recursive = TRUE, full.names = TRUE)) {
    x <- readLines(f)
    y <- sub('"harnessr": *"[^"]+"', '"harnessr": "0.7.9"', x)
    expect_false(identical(x, y))
    writeLines(y, f)
  }
}

test_that("a refused calibration folder is not told to use an argument there is not", {
  dir <- withr::local_tempdir()
  go <- function() suppressWarnings(fix5_calibrate(list(repair.rounds = 1), dir))
  go()
  fix5_other_version(dir)
  said <- expect_error(go(), class = "hr_experiment_changed")
  expect_match(conditionMessage(said), "harnessr: 0.7.9, now ", fixed = TRUE)
  expect_match(conditionMessage(said), "Use a new folder.", fixed = TRUE)
  expect_no_match(conditionMessage(said), "`changed", fixed = TRUE)
  expect_false("changed" %in% names(formals(ag_calibrate)))
})

test_that("gr_route_calibrate() goes on after an update when `changed` says so", {
  root <- withr::local_tempdir()
  dir <- withr::local_tempdir()
  writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
  set <- gr_reading_set(list(list(
    id = "units", document = "report.txt", question = "How many units?", answers = "12,400",
    quote = "Sheffield produced 12,400 units in 2024.")), name = "example", root = root)
  go <- function(...) suppressWarnings(gr_route_calibrate(
    set, root, hr_mock_client(function(m, p) "Sheffield produced 12,400 units."), dir = dir,
    routes = c("stuff", "map_reduce"), max_usd = 1, ...))
  first <- go()
  fix5_other_version(dir)
  expect_error(go(), "changed = \"allow\"", class = "hr_experiment_changed")
  expect_identical(go(changed = "allow")$table, first$table)
  expect_error(go(changed = "ignore"), "`changed`", class = "gr_bad_setting")
})

test_that("the pairing check runs every task when asked for more than there are", {
  checked <- function(n) {
    seen <- character(0)
    local_mocked_bindings(ag_runner_build = function(...) {
      function(arm, task, seed, run_dir) {
        if (basename(dirname(dirname(run_dir))) == "pairing") seen <<- c(seen, basename(dirname(run_dir)))
        list(correct = TRUE, status = "passed", spent_usd = 0.01)
      }
    })
    tasks <- lapply(c("t1", "t2", "t3"), function(id) ag_task(tempdir(), "Make f add one.", test = "true", id = id))
    dir <- withr::local_tempdir()
    suppressWarnings(ag_calibrate(hr_mock_client(), "mock-model", tasks, grid = list(repair.rounds = 1L),
                                  dir = dir, max_usd = 50, seeds = 1L, min_runs = 2, pairing_tasks = n))
    sort(seen)
  }
  expect_identical(checked(3e9), c("t1", "t2", "t3"))
  expect_identical(checked(2), c("t1", "t2"))
})

test_that("a grid row of many settings gets a name a folder may have", {
  name <- harnessr:::ag_calibrate_arm_name
  vals <- stats::setNames(as.list(1:20), sprintf("budget.some_long_setting_%02d", 1:20))
  long <- name(vals)
  expect_lte(nchar(long), 120L)
  expect_match(long, "^budget[.]some_long_setting_01-1__.*--[0-9a-f]{16}$")
  expect_identical(name(vals), long)
  # A difference in the part that was cut still tells two arms apart.
  other <- vals
  other[[20]] <- 21L
  expect_false(identical(name(other), long))
  # A name that fits is the one it always had.
  fits <- name(list(x = strrep("a", 253)))
  expect_identical(fits, paste0("x-", strrep("a", 253)))
  expect_lte(nchar(name(list(x = strrep("a", 254)))), 120L)
})
