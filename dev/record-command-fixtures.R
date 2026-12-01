# record-command-fixtures.R: write the testthat reporter output that
# test-command.R parses.
#
# Run from the repository root:
#
#   Rscript dev/record-command-fixtures.R
#
# It runs tests/testthat/fixtures/command/test-sum.R with the installed
# testthat under each reporter whose headers a command step's failure parse
# reads (the default, "progress" and "check"), under "stop", which prints the
# same headers, and under "summary", whose numbered headers the parse does
# not read. "check-ascii" is the check reporter in a locale without UTF-8,
# where testthat draws its rules with ASCII. Each file holds what the run
# printed on stdout, as a command step reads it, and VERSION names the
# testthat that printed them. Rerun this when testthat changes how it prints
# a failure, and commit the files with the testthat version in the message.
#
# The runs start in the fixture folder, inside this repository, and testthat
# finds the package's DESCRIPTION above it and uses its edition 3. The
# messages in the files, such as "1 + 1 (`actual`) not equal to 3
# (`expected`).", are edition 3 messages; the same test file run outside a
# package prints edition 2 messages.

if (!file.exists("DESCRIPTION") || !dir.exists(file.path("tests", "testthat"))) {
  stop("Run this from the repository root: Rscript dev/record-command-fixtures.R",
       call. = FALSE)
}
dir <- normalizePath(file.path("tests", "testthat", "fixtures", "command"), mustWork = TRUE)
rscript <- file.path(R.home("bin"), "Rscript")
runs <- list(
  default = list(reporter = NULL, locale = "C.UTF-8"),
  progress = list(reporter = "progress", locale = "C.UTF-8"),
  check = list(reporter = "check", locale = "C.UTF-8"),
  stop = list(reporter = "stop", locale = "C.UTF-8"),
  summary = list(reporter = "summary", locale = "C.UTF-8"),
  "check-ascii" = list(reporter = "check", locale = "C"))
old <- setwd(dir)
on.exit(setwd(old), add = TRUE)
for (nm in names(runs)) {
  r <- runs[[nm]]
  code <- if (is.null(r$reporter)) "testthat::test_file('test-sum.R')"
          else sprintf("testthat::test_file('test-sum.R', reporter = '%s')", r$reporter)
  out <- system2(rscript, c("-e", shQuote(code)), stdout = TRUE, stderr = FALSE,
                 env = c(paste0("LANG=", r$locale), paste0("LC_ALL=", r$locale)))
  writeLines(enc2utf8(out), paste0(nm, ".txt"), useBytes = TRUE)
}
unlink(c("testthat-problems.rds", "_problems"), recursive = TRUE)
writeLines(paste("testthat", format(utils::packageVersion("testthat"))), "VERSION")
cat(sprintf("Recorded %d reporters with testthat %s.\n", length(runs),
            format(utils::packageVersion("testthat"))))
