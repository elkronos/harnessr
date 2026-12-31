# One testthat session per group. Only discovery decides which files run.
# test-times.csv contains approximate seconds between file summaries from
# the Linux `source` jobs of December 2026. Stale rows never select or exclude tests.
# Its column `cran` holds the seconds of a file on CRAN, for test-cran-rules.R.
test_groups <- function(files, times, n) {
  if (length(n) != 1L || !is.finite(n) || n < 1L || n != floor(n) || n > length(files)) {
    stop("Invalid test group count.")
  }
  if (anyNA(files) || anyDuplicated(test_stems(files)) ||
      any(!grepl("^test[-a-zA-Z0-9_.]*[.][rR]$", files))) {
    stop("Expected unique test names. Check test discovery.")
  }
  if (!all(c("file", "seconds") %in% names(times)) || anyDuplicated(times$file) ||
      !is.numeric(times$seconds) || any(!is.finite(times$seconds) | times$seconds <= 0)) {
    stop("Invalid test timings.")
  }
  files <- sort(files, method = "radix")
  weights <- times$seconds[match(files, times$file)]
  weights[is.na(weights)] <- if (any(!is.na(weights))) median(weights, na.rm = TRUE) else 1

  # These regressions exercise option changes across files in one session.
  key <- files
  key[files %in% c("test-fix3-doc-bench-qa.R", "test-doc-bench.R",
                   "test-reading-experiment.R", "test-routing-calibration.R")] <- "scoring"
  key[files %in% c("test-fix3-doc-read-route-calibrate.R", "test-fix-route-table.R")] <- "resume"
  units <- split(seq_along(files), factor(key, levels = unique(key)))
  cost <- vapply(units, function(i) sum(weights[i]), numeric(1))
  total <- numeric(n)
  group <- integer(length(files))
  for (i in order(cost, decreasing = TRUE, method = "radix")) {
    target <- which.min(total)
    group[units[[i]]] <- target
    total[target] <- total[target] + cost[i]
  }
  groups <- split(files, factor(group, levels = seq_len(n)))
  assigned <- unlist(groups, use.names = FALSE)
  if (any(!lengths(groups)) || anyDuplicated(assigned) || !setequal(files, assigned)) {
    stop("Expected every test file in exactly one nonempty group.")
  }
  groups
}

# testthat strips an optional test- or test_ and the extension before filtering.
test_stems <- function(files) sub("[.][rR]$", "", sub("^test[-_]", "", files))

test_filter <- function(files) {
  stems <- gsub(".", "[.]", test_stems(files), fixed = TRUE)
  paste0("^(", paste(stems, collapse = "|"), ")$")
}

# The files that hold a test to a time limit. Beside other test processes
# they measure how busy the machine is, so parallel-tests.R runs them last,
# in a process with the machine to itself.
timed_files <- function(files, dir) {
  files[vapply(file.path(dir, files), function(f) {
    any(grepl("system[.]time|proc[.]time|scaling_time[(]|expect_lte?[(]took", readLines(f, warn = FALSE)))
  }, logical(1))]
}

# The files that read the guides of the installed package. They skip in a
# package built without its guides, so they run in the part that has them.
guide_files <- function(files, dir) {
  files[vapply(file.path(dir, files), function(f) {
    text <- paste(readLines(f, warn = FALSE), collapse = "\n")
    grepl("(system[.]file|find[.]package|path[.]package)[(][^\n]*[\"']doc[\"'/]", text) ||
      grepl("system[.]file[(][^)]*[\"']doc[\"'/]", text) ||
      grepl("browseVignettes[(]|getVignetteInfo[(]", text)
  }, logical(1))]
}

# The files one part of the package check runs. "guides" has those that need
# the guides or a machine to themselves, and "1 of 3" a third of the others.
# With no part named, every file.
part_files <- function(part, files, times, dir) {
  if (length(part) != 1L || is.na(part)) stop("Name one part of the tests.")
  if (!nzchar(part)) return(files)
  own <- union(guide_files(files, dir), timed_files(files, dir))
  if (part == "guides") return(files[files %in% own])
  if (!grepl("^[1-9][0-9]* of [1-9][0-9]*$", part)) stop("Unknown part of the tests: ", part)
  k <- as.integer(strsplit(part, " of ", fixed = TRUE)[[1L]])
  if (k[1L] > k[2L]) stop("Unknown part of the tests: ", part)
  test_groups(setdiff(files, own), times, k[2L])[[k[1L]]]
}

# `dir` holds the tests. The timings are beside this script. With `apart`,
# the groups leave out the timed files, which are the group "timed".
# `share` names the part of the package check these groups belong to.
run_test_group <- function(part, n, dir = "tests/testthat",
                           times_file = "dev/ci/test-times.csv", apart = FALSE,
                           share = "") {
  suppressPackageStartupMessages({
    library(harnessr)
    library(testthat)
  })
  hr_options(verbose = FALSE)
  files <- list.files(dir, pattern = "^test.*[.][rR]$")
  times <- read.csv(times_file, stringsAsFactors = FALSE)
  files <- part_files(share, files, times, dir)
  timed <- if (apart) timed_files(files, dir)
  rest <- setdiff(files, timed)
  groups <- c(if (length(rest)) test_groups(rest, times, n), if (length(timed)) list(timed = timed))
  if (length(part) != 1L || !part %in% names(groups)) stop("Unknown test group.")
  wanted <- groups[[part]]
  cat(sprintf("Group %s of %d runs %d of %d files.\n", part, n, length(wanted), length(files)))
  result <- as.data.frame(test_dir(dir, package = "harnessr", load_package = "installed",
                                   filter = test_filter(wanted),
                                   # Every failure is printed, not the first ten.
                                   reporter = SummaryReporter$new(max_reports = Inf),
                                   stop_on_failure = FALSE))
  if (!setequal(result$file, wanted)) {
    cat("Missing files", setdiff(wanted, result$file), "\n")
    cat("Unexpected files", setdiff(result$file, wanted), "\n")
    stop("Test results differ from the planned group.")
  }
  cat(sprintf("PASS %d  FAIL %d  ERROR %d  SKIP %d  WARN %d\n", sum(result$passed),
              sum(result$failed), sum(result$error), sum(result$skipped), sum(result$warning)))
  if (any(result$failed > 0 | result$error)) stop("Test failures.")
  if (!sum(result$passed)) stop("No passing assertions in this group.")
  invisible(result)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% 2:4) {
    stop("Supply the group number, the group count and, if it is elsewhere, the test folder and the part.")
  }
  if (length(args) == 2L) {
    run_test_group(args[1L], as.numeric(args[2L]))
  } else {
    here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1L]))
    run_test_group(args[1L], as.numeric(args[2L]), args[3L], file.path(here, "test-times.csv"),
                   apart = TRUE, share = if (length(args) == 4L) args[4L] else "")
  }
}
