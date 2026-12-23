library(testthat)
library(harnessr)

# CI names a script here that runs the same files in several processes.
runner <- Sys.getenv("HARNESSR_TEST_RUNNER")
if (nzchar(runner)) {
  source(runner)
} else if (identical(tolower(Sys.getenv("NOT_CRAN")), "true")) {
  test_check("harnessr")
} else {
  # CRAN: the files that fit its time limit. cran-tests.txt says how they were chosen.
  files <- grep("^test-", readLines("cran-tests.txt"), value = TRUE)
  names <- gsub(".", "[.]", sub("^test-(.*)[.]R$", "\\1", files), fixed = TRUE)
  test_check("harnessr", filter = paste0("^(", paste(names, collapse = "|"), ")$"))
}
