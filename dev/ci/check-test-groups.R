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
