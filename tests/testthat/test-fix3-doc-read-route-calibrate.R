# test-fix3-doc-read-route-calibrate.R: gr_route_calibrate() counts a gap
# of exactly `tolerance` as within it, and ends within `max_usd`.
# Offline: every reply is scripted.

test_that("a bucket exactly `tolerance` below the best other route is within it", {
  one <- function(k, n = 20L, tolerance = 0.05, step = 1L) {
    tab <- data.frame(bucket = "[0,4000]", route = c("map_reduce", "stuff"), documents = 5L,
                      runs = n, stopped = 0L, accuracy = c((k + step) / n, k / n),
                      mean_usd = 0.01, max_tokens = 3500, stringsAsFactors = FALSE)
    route_proposal(tab, "m", tolerance)$cutoff
  }
  # One question in 20 is exactly the default tolerance, whatever the counts.
  expect_identical(vapply(0:19, one, numeric(1)), rep(3500, 20))
  expect_identical(vapply(0:95, one, numeric(1), n = 100L, step = 5L), rep(3500, 96))
  expect_identical(vapply(0:90, one, numeric(1), n = 100L, tolerance = 0.1, step = 10L),
                   rep(3500, 91))
  # A gap above the tolerance still ends the walk.
  expect_identical(vapply(0:18, one, numeric(1), step = 2L), rep(0, 19))
  expect_identical(one(7L, n = 100L, step = 6L), 0)
  expect_identical(one(3L, tolerance = 0), 0)
  expect_identical(one(3L, tolerance = 0, step = 0L), 3500)
})

priced_calibration <- function(..., envir = parent.frame(), questions = 1:4,
                               dir = withr::local_tempdir(.local_envir = envir),
                               routes = c("stuff", "map_reduce")) {
  root <- withr::local_tempdir(.local_envir = envir)
  writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
  set <- gr_reading_set(lapply(questions, function(i) list(
    id = paste0("units", i), document = "report.txt", question = paste("How many units?", i),
    answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
    name = "example", root = root)
  hr_register_model("fix3-priced-mock", context_window = 128000, max_output = 100,
                    input_usd = 100, output_usd = 0)
  cl <- hr_mock_client(function(m, p) "Sheffield produced 12,400 units.")
  suppressWarnings(gr_route_calibrate(set, root, cl, dir = dir, routes = routes,
                                      model = "fix3-priced-mock", ...))
}

test_that("the overall budget can leave a partial bucket even when both routes scored", {
  dir <- withr::local_tempdir()
  cal <- priced_calibration(dir = dir, max_usd = 0.07, run_usd = 0.04)
  missing <- attr(cal$experiment, "not_started")
  expect_gt(nrow(missing), 0L)
  expect_true(all(cal$table$runs > 0L))
  expect_equal(sum(cal$table$unscored), nrow(missing))
  expect_true(all(cal$table$stopped == 0L))
  expect_identical(cal$proposal$cutoff, 0)
  expect_identical(cal$proposal$incomplete_at, "[0,4000]")
  expect_true(is.na(cal$proposal$above))
  expect_output(print(cal), "unscored")
  full <- priced_calibration(dir = dir, max_usd = 1, run_usd = 0.04)
  expect_identical(full$table$runs, c(4L, 4L))
  expect_true(is.na(full$proposal$incomplete_at))
  expect_gt(full$proposal$cutoff, 0)
})

test_that("only requested questions, routes and seeds support a resumed proposal", {
  dir <- withr::local_tempdir()
  first <- priced_calibration(dir = dir, routes = c("stuff", "retrieve", "map_reduce"),
                              seeds = 1:2, questions = 1:2)
  cal <- priced_calibration(dir = dir, questions = 1L, seeds = 2L, tasks_changed = "ignore")
  expect_setequal(cal$table$route, c("stuff", "map_reduce"))
  expect_identical(cal$table$runs, c(1L, 1L))
  expect_gt(cal$proposal$cutoff, 0)
  expect_equal(nrow(cal$experiment), 12L)
  expect_equal(attr(cal$experiment, "spent_usd"), sum(first$experiment$spent_usd))
  # No new run fits. Even a route with no results has a row for this bucket.
  held <- priced_calibration(dir = dir, questions = 1:2, seeds = 3L, max_usd = 0.01)
  expect_identical(held$table$runs, c(0L, 0L))
  expect_identical(held$table$unscored, c(2L, 2L))
  expect_identical(held$proposal$cutoff, 0)
  expect_true(is.na(held$proposal$above))
  # A repeated record is not a second draw for its seed.
  path <- file.path(dir, "results.jsonl")
  cat(readLines(path, n = 1L), "\n", file = path, append = TRUE, sep = "")
  repeated <- priced_calibration(dir = dir, questions = 1:2)
  expect_equal(sum(repeated$table$runs), 3L)
  expect_equal(sum(repeated$table$unscored), 1L)
  expect_identical(repeated$proposal$cutoff, 0)
})

test_that("a reader outage on an unanswerable question gives no recommendation", {
  root <- withr::local_tempdir()
  writeLines("The report gives no names.", file.path(root, "report.txt"))
  set <- gr_reading_set(list(list(id = "names", question = "Who wrote the report?",
                                  document = "report.txt", answers = "NOT_IN_DOCUMENT")),
                        "outage", root)
  down <- hr_mock_client(function(m, p) stop("unavailable"))
  dir <- withr::local_tempdir()
  cal <- suppressWarnings(gr_route_calibrate(set, root, down, dir,
                                             routes = c("stuff", "retrieve")))
  expect_true(all(cal$experiment$failure_kind == "error"))
  expect_identical(cal$table$runs, c(0L, 0L))
  expect_true(all(is.na(cal$table$accuracy)))
  expect_identical(cal$proposal$cutoff, 0)
  expect_true(is.na(cal$proposal$above))
  expect_true(is.na(cal$proposal$apply))
  expect_output(print(cal), "No recommendation")

  # Moving the failed runs past an empty bucket cannot create evidence.
  warnings <- character()
  gap <- withCallingHandlers(
    gr_route_calibrate(set, root, down, dir, routes = c("stuff", "retrieve"),
                       buckets = c(0, 1, Inf)),
    warning = function(w) {
      if (inherits(w, "gr_route_bucket_gap")) warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_identical(gap$table$runs, c(0L, 0L))
  expect_identical(gap$table$unscored, c(1L, 1L))
  expect_identical(gap$proposal$gap_at, "[0,1]")
  expect_true(is.na(gap$proposal$apply))
  expect_length(warnings, 1L)
  expect_false(grepl("longer documents were|cut-off is 0", warnings))
  out <- paste(capture.output(print(gap)), collapse = "\n")
  expect_match(out, "No recommendation")
  expect_false(grepl("Proposed cut-off|hr_options|cut-off is 0", out))
})

test_that("a cap that stops every run leaves no cut-off to apply", {
  runs <- data.frame(arm = c("stuff", "retrieve"), task = "a", status = "budget",
                     correct = NA, spent_usd = 0)
  tab <- route_calibration_table(runs, c(a = 10), c(0, Inf))
  p <- route_proposal(tab, "m", 0.05)
  expect_identical(p$stopped_at, "[0,Inf]")
  expect_true(is.na(p$apply))
})

test_that("errors and missing scores cannot extend the cut-off or win above it", {
  runs <- data.frame(arm = rep(c("stuff", "retrieve", "map_reduce"), each = 3),
                     task = rep(c("a", "b", "c"), 3), correct = TRUE,
                     status = "passed", spent_usd = 0.1)
  runs$status[6] <- "error"
  runs$correct[6] <- FALSE
  runs$spent_usd[6] <- 0.9
  runs$correct[9] <- NA
  tab <- route_calibration_table(runs, c(a = 100, b = 2000, c = 3000), c(0, 1000, Inf))
  cell <- tab[tab$route == "retrieve" & tab$bucket == "(1000,Inf]", ]
  expect_identical(cell$runs, 1L)
  expect_equal(cell$mean_usd, 0.1)
  p <- route_proposal(tab, "m", 0.05)
  expect_identical(p$cutoff, 100)
  expect_identical(p$incomplete_at, "(1000,Inf]")
  expect_true(is.na(p$above))
})

test_that("gr_route_calibrate() starts a run only while its cap fits what is left", {
  cal <- priced_calibration(max_usd = 0.05, run_usd = 0.04)
  ex <- as.data.frame(cal$experiment)
  expect_gt(nrow(ex), 0L)
  expect_gt(sum(ex$spent_usd), 0)
  expect_lte(sum(ex$spent_usd), 0.05)
  expect_identical(attr(cal$experiment, "stopped"), "budget")
  # No run started with less than one run's cap left.
  before <- cumsum(c(0, ex$spent_usd))[seq_len(nrow(ex))]
  expect_true(all(before + 0.04 <= 0.05 + 1e-12))
})

test_that("reserve_run = FALSE keeps the earlier rule: a run starts while anything is left", {
  cal <- priced_calibration(max_usd = 0.05, run_usd = 0.04, reserve_run = FALSE)
  ex <- as.data.frame(cal$experiment)
  before <- cumsum(c(0, ex$spent_usd))[seq_len(nrow(ex))]
  expect_true(all(before < 0.05))
  expect_gt(sum(ex$spent_usd), 0.05)
  expect_identical(cal$caps$run_usd, 0.04)
})

test_that("a run_usd above max_usd is held to max_usd, and bad values are refused", {
  cal <- priced_calibration(max_usd = 0.05, run_usd = 0.5)
  expect_identical(cal$caps$run_usd, 0.05)
  ex <- as.data.frame(cal$experiment)
  expect_gt(nrow(ex), 0L)
  expect_lte(sum(ex$spent_usd), 0.05)
  expect_error(priced_calibration(run_usd = 0), class = "gr_bad_setting")
  expect_error(priced_calibration(run_usd = NA_real_), class = "gr_bad_setting")
  expect_error(priced_calibration(reserve_run = NA), class = "gr_bad_setting")
})
