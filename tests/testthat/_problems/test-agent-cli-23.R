# Extracted from test-agent-cli.R:23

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
skip_if(!nzchar(Sys.which("git")))
dir <- tempfile("cli-")
dir.create(dir)
on.exit(unlink(dir, recursive = TRUE))
repo <- harnessr:::ag_toy_repo(list("a.txt" = "a\n"), dir = file.path(dir, "repo"))
path <- write_run_file(dir, list(repo = "repo", prompt = "Leave it as it is.", offline = TRUE,
                                   settings = list(budget.max_steps = 5), run_dir = "run"))
res <- quiet(ag_run_file(path))
expect_s3_class(res, "ag_result")
expect_identical(res$status, "submitted")
expect_true(file.exists(file.path(dir, "run", "run.json")))
run <- jsonlite::read_json(file.path(dir, "run", "run.json"))
expect_true(isTRUE(run$config$automated) || identical(run$config$profile, "automated"))
