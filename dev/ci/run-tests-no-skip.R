# Run some test files against the installed package and fail when what they
# were run for did not run. From the source root:
#
#   Rscript dev/ci/run-tests-no-skip.R agent-sandbox-image agent-sandbox-container
#     The named files. Any skip fails: the job made what they need.
#   Rscript dev/ci/run-tests-no-skip.R --needs=RSQLite,pdftools
#     Every file that names one of the packages. A skip that names one of
#     them fails; a skip for another reason (tesseract, say) does not.
args <- commandArgs(trailingOnly = TRUE)
needs <- sub("^--needs=", "", grep("^--needs=", args, value = TRUE))
needs <- if (length(needs)) strsplit(needs, ",", fixed = TRUE)[[1L]] else character(0)
stems <- args[!startsWith(args, "--")]
files <- if (length(needs)) {
  # The database test checks its opt-in before it checks the driver.
  if ("RPostgres" %in% needs && !nzchar(Sys.getenv("HARNESSR_TEST_POSTGRES"))) {
    stop("Set HARNESSR_TEST_POSTGRES to a disposable test database for RPostgres.")
  }
  absent <- needs[!vapply(needs, requireNamespace, NA, quietly = TRUE)]
  if (length(absent)) stop("Not installed: ", paste(absent, collapse = ", "))
  all <- list.files("tests/testthat", "^test.*[.]R$", full.names = TRUE)
  Filter(function(f) {
    any(grepl(paste(needs, collapse = "|"), readLines(f, warn = FALSE, encoding = "UTF-8")))
  }, all)
} else file.path("tests/testthat", sprintf("test-%s.R", stems))
stopifnot(length(files) > 0L, all(file.exists(files)))

suppressPackageStartupMessages({library(harnessr); library(testthat)})
passed <- 0L
bad <- character(0)
for (f in files) {
  res <- test_file(f, package = "harnessr", load_package = "installed", reporter = "summary",
                   stop_on_failure = FALSE)
  for (t in res) for (r in t$results) {
    if (inherits(r, "expectation_success")) passed <- passed + 1L
    failed <- inherits(r, c("expectation_failure", "expectation_error"))
    skipped <- inherits(r, "expectation_skip") &&
      (!length(needs) || any(vapply(needs, grepl, NA, x = conditionMessage(r), fixed = TRUE)))
    if (failed || skipped) {
      bad <- c(bad, sprintf("%s: %s: %s", basename(f), t$test,
                            substr(conditionMessage(r), 1L, 200L)))
    }
  }
}
cat(sprintf("\n%d file(s), %d passed, %d failed or skipped\n", length(files), passed, length(bad)))
if (length(bad)) cat(paste0("  ", bad), sep = "\n")
if (length(bad) || passed == 0L) quit(status = 1)
