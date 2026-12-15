# Extracted from test-agent-cli.R:60

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "harnessr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
write_run_file <- function(dir, fields) {
  path <- file.path(dir, "run.json")
  jsonlite::write_json(fields, path, auto_unbox = TRUE, null = "null")
  path
}

# test -------------------------------------------------------------------------
skip_on_cran()
skip_if(!nzchar(Sys.which("git")))
script <- system.file("scripts", "harnessr-agent", package = "harnessr")
expect_true(nzchar(script))
dir <- tempfile("cli-")
dir.create(dir)
on.exit(unlink(dir, recursive = TRUE))
harnessr:::ag_toy_repo(list("a.txt" = "a\n"), dir = file.path(dir, "repo"))
path <- write_run_file(dir, list(repo = "repo", prompt = "Leave it.", offline = TRUE,
                                   run_dir = "run"))
rscript <- file.path(R.home("bin"), "Rscript")
out <- suppressWarnings(system2(rscript, c(shQuote(script), shQuote(path)), stdout = TRUE,
                                  stderr = TRUE))
expect_null(attr(out, "status"))
expect_true(any(grepl("harnessr-agent: submitted", out)))
