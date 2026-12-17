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

priced_calibration <- function(..., envir = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = envir)
  writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
  set <- gr_reading_set(lapply(1:4, function(i) list(
    id = paste0("units", i), document = "report.txt", question = paste("How many units?", i),
    answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
    name = "example", root = root)
  hr_register_model("fix3-priced-mock", context_window = 128000, max_output = 100,
                    input_usd = 100, output_usd = 0)
  cl <- hr_mock_client(function(m, p) "Sheffield produced 12,400 units.")
  suppressWarnings(gr_route_calibrate(set, root, cl,
                                      dir = withr::local_tempdir(.local_envir = envir),
                                      routes = c("stuff", "map_reduce"),
                                      model = "fix3-priced-mock", ...))
}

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
