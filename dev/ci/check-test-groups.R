# Run from the source root with Rscript dev/ci/check-test-groups.R.
# This also exercises the actual final step with a missing or failed job.
source("dev/ci/test-groups.R")
jobs <- yaml::read_yaml(".github/workflows/tests.yaml", eval.expr = FALSE)$jobs
parts <- jobs$source$strategy$matrix$part
n <- length(parts) - 1L
stopifnot(n > 0L, setequal(parts, c(as.character(seq_len(n)), "guides")),
          identical(jobs$source$strategy[["fail-fast"]], FALSE),
          identical(jobs$tests$needs, "source"), identical(jobs$tests[["if"]], "${{ !cancelled() }}"))
keys <- paste0("part_", parts)
gate <- jobs$tests$steps[[1L]]
stopifnot(setequal(names(jobs$source$outputs), keys))
for (key in keys) {
  stopifnot(identical(jobs$source$outputs[[key]], paste0("${{ steps.complete.outputs.", key, " }}")),
            identical(gate$env[[toupper(key)]], paste0("${{ needs.source.outputs.", key, " }}")))
}

files <- list.files("tests/testthat", pattern = "^test.*[.][rR]$")
times <- read.csv("dev/ci/test-times.csv", stringsAsFactors = FALSE)
# A rename leaves an old timing and introduces an untimed file. Check dots
# literally so a filter cannot accidentally run an unrelated file too.
files <- c(files[-1L], "test-new.example.r", "test-newXexample.R")
for (count in unique(c(2L, n))) {
  groups <- test_groups(files, times, count)
  stopifnot(identical(groups, test_groups(rev(files), times, count)))
  for (group in groups) {
    selected <- files[grepl(test_filter(group), test_stems(files))]
    stopifnot(setequal(selected, group))
  }
  together <- function(pair) any(vapply(groups, function(x) all(pair %in% x), logical(1)))
  stopifnot(together(c("test-fix3-doc-bench-qa.R", "test-doc-bench.R", "test-reading-experiment.R",
                       "test-routing-calibration.R")),
            together(c("test-fix3-doc-read-route-calibrate.R", "test-fix-route-table.R")))
}
stopifnot(!grepl(test_filter("test-new.example.r"), "newXexample"))
# The files with time limits are found, and only those.
timed <- timed_files(list.files("tests/testthat", pattern = "^test.*[.][rR]$"), "tests/testthat")
stopifnot("test-fix-shell-scan.R" %in% timed, "test-fix2-core-transport-call.R" %in% timed,
          !"test-golden.R" %in% timed, length(timed) < length(files) / 4)
testthat::expect_error(test_groups(c(files, files[1L]), times, n), "unique")
testthat::expect_error(test_groups(files, rbind(times, times[1L, ]), n), "timings")
testthat::expect_error(test_groups(files, times, 0L), "count")

check_gate <- function(result, missing = NULL) {
  script <- tempfile(fileext = ".sh")
  on.exit(unlink(script), add = TRUE)
  writeLines(gate$run, script)
  values <- ifelse(keys %in% missing, "", "passed")
  env <- c(paste0("RESULT=", result), paste0(toupper(keys), "=", values))
  system2("bash", c("-eo", "pipefail", shQuote(script)), env = env,
          stdout = FALSE, stderr = FALSE) == 0L
}
stopifnot(check_gate("success"))
for (key in keys) stopifnot(!check_gate("success", missing = key))
for (state in c("cancelled", "failure", "skipped")) stopifnot(!check_gate(state))
cat("Test grouping and completion checks passed.\n")

# Moving the clock into a helper must not move these tests into parallel groups.
stopifnot(all(c("test-ingest-round3.R", "test-ingest-round5.R", "test-clean-round6.R") %in% timed))

# Simulate a 64 Hz elapsed clock. Isolated short calls can round down to
# one tick. Check that the estimator still distinguishes quadratic work.
local({
  source("tests/testthat/helper-timing.R", local = TRUE)
  now <- 0
  system.time <- function(expr) {
    start <- floor(now * 64)
    force(expr)
    c(elapsed = (floor(now * 64) - start) / 64)
  }
  time_for <- function(seconds) scaling_time(function() now <<- now + seconds)
  for (phase in 0:99) {
    now <- phase / 6400
    small <- time_for(0.0275)
    stopifnot(time_for(8 * 0.0275) / small < 20,
              time_for(12.5 * 0.0275) / small < 20,
              time_for(64 * 0.0275) / small > 20)
  }
})
