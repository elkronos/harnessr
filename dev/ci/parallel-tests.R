# Run the suite inside R CMD check in several processes at once.
#
# tests/testthat.R sources this when HARNESSR_TEST_RUNNER names it, as the
# package check on CI does. Everywhere else, CRAN included, that file calls
# test_check() as usual. The working folder is the check's copy of tests/.
#
# The files are the ones test_check() would run. They are divided as the
# source job divides them (test-groups.R), into more groups than there are
# processes, and a free process takes the next group. Files that hold a test
# to a time limit run after them, in one process with nothing beside it.
# Every group checks that it ran the files it was given, and the groups
# together hold every file, so none can be left out without an error.
#
# HARNESSR_TEST_PART names a part of the files ("guides", "1 of 2"), when
# several machines share them (package-check.yaml). part_files() in
# test-groups.R says which files that is. Unset, every file runs.
local({
  runner <- normalizePath(Sys.getenv("HARNESSR_TEST_RUNNER"), mustWork = TRUE)
  script <- file.path(dirname(runner), "test-groups.R")
  jobs <- suppressWarnings(as.integer(Sys.getenv("HARNESSR_TEST_JOBS", "")))
  if (is.na(jobs)) jobs <- parallel::detectCores()
  if (is.na(jobs) || jobs < 1L) jobs <- 2L
  part <- Sys.getenv("HARNESSR_TEST_PART")
  helpers <- new.env()
  sys.source(script, envir = helpers)
  every <- list.files("testthat", pattern = "^test.*[.][rR]$")
  times <- utils::read.csv(file.path(dirname(runner), "test-times.csv"), stringsAsFactors = FALSE)
  files <- helpers$part_files(part, every, times, "testthat")
  # Without the guides, the tests that read them would skip unnoticed.
  if (part == "guides" && !length(list.files(system.file("doc", package = "harnessr"), "[.]Rmd$"))) {
    stop("The installed package has no guides for this part of the tests to read.", call. = FALSE)
  }
  if (nzchar(part)) cat(sprintf("Part %s has %d of %d test files.\n", part, length(files), length(every)))
  timed <- helpers$timed_files(files, "testthat")
  n <- min(4L * jobs, length(files) - length(timed))
  parts <- c(seq_len(n), if (length(timed)) "timed")

  # R CMD check names a startup file here that a child could not find.
  Sys.setenv(R_TESTS = "")
  rscript <- file.path(R.home("bin"), "Rscript")
  logs <- tempfile("group-", fileext = rep(".txt", length(parts)))
  one <- function(i, rscript, script, n, logs, parts, share) {
    err <- paste0(logs[i], ".err")
    started <- proc.time()[["elapsed"]]
    status <- system2(rscript, shQuote(c("--vanilla", script, parts[i], n, "testthat",
                                          if (nzchar(share)) share)),
                      stdout = logs[i], stderr = err)
    list(status = status, seconds = proc.time()[["elapsed"]] - started,
         out = readLines(logs[i], warn = FALSE), err = readLines(err, warn = FALSE))
  }
  environment(one) <- globalenv()
  cl <- parallel::makePSOCKcluster(jobs)
  on.exit(parallel::stopCluster(cl), add = TRUE)
  done <- parallel::clusterApplyLB(cl, seq_len(n), one, rscript = rscript, script = script,
                                   n = n, logs = logs, parts = parts, share = part)
  if (length(timed)) done <- c(done, list(one(n + 1L, rscript, script, n, logs, parts, part)))

  counts <- vapply(done, function(d) {
    line <- grep("^PASS [0-9]+ ", d$out, value = TRUE)
    if (length(line) != 1L) return(rep(NA_real_, 5L))
    as.numeric(regmatches(line, gregexpr("[0-9]+", line))[[1L]])
  }, numeric(5L))
  bad <- vapply(done, function(d) !identical(as.integer(d$status), 0L), logical(1)) |
    colSums(is.na(counts)) > 0
  cat(sprintf("%d test files in %d groups on %d processes; the slowest group took %.0f seconds.\n",
              length(files) - length(timed), n, jobs,
              max(0, vapply(done[seq_len(n)], `[[`, numeric(1), "seconds"))))
  if (length(timed)) {
    cat(sprintf("%d files with time limits, run alone, took %.0f seconds.\n", length(timed),
                done[[n + 1L]]$seconds))
  }
  total <- rowSums(counts, na.rm = TRUE)
  # R CMD check shows the end of this output, so what failed comes last.
  for (i in which(bad)) {
    failed <- grep("Failed", done[[i]]$out)
    from <- if (length(failed)) failed[1L] else max(1L, length(done[[i]]$out) - 40L)
    cat(sprintf("\nGroup %s of %d failed.\n", parts[i], n))
    writeLines(c(done[[i]]$out[seq_len(length(done[[i]]$out)) >= from], utils::tail(done[[i]]$err, 20L)))
  }
  cat(sprintf("[ FAIL %.0f | WARN %.0f | SKIP %.0f | PASS %.0f ]\n",
              total[2L] + total[3L], total[5L], total[4L], total[1L]))
  if (any(bad)) stop(sprintf("%d of %d test groups failed.", sum(bad), length(parts)), call. = FALSE)
})
