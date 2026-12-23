library(testthat)
library(harnessr)

# CI names a script here that runs the same files in several processes.
runner <- Sys.getenv("HARNESSR_TEST_RUNNER")
if (nzchar(runner)) source(runner) else test_check("harnessr")
