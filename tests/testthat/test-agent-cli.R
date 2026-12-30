# test-agent-cli.R: ag_run_file() and the harnessr-agent script. Offline:
# the run files ask for the offline client.

write_run_file <- function(dir, fields) {
  path <- file.path(dir, "run.json")
  jsonlite::write_json(fields, path, auto_unbox = TRUE, null = "null")
  path
}

test_that("a run file runs its task, with paths from the file's folder", {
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
  expect_identical(run$profile, "automated")
  expect_identical(run$config_hash, hr_config_hash(hr_config("automated", budget.max_steps = 5)))
})

test_that("a run file cannot switch a cap off or carry unknown fields", {
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  expect_error(ag_run_file(write_run_file(dir, list(repo = ".", prompt = "x", offline = TRUE,
                                                     allow_uncapped = TRUE))),
               "may not", class = "gr_bad_setting")
  expect_error(ag_run_file(write_run_file(dir, list(repo = ".", offline = TRUE))),
               "prompt", class = "gr_bad_setting")
  expect_error(ag_run_file(write_run_file(dir, list(repo = ".", prompt = "x"))),
               "client", class = "gr_bad_setting")
  expect_error(ag_run_file(write_run_file(dir, list(repo = ".", prompt = "x", offline = TRUE,
                                                     client = list(api = "messages")))),
               "not both", class = "gr_bad_setting")
  writeLines("{not json", file.path(dir, "bad.json"))
  expect_error(ag_run_file(file.path(dir, "bad.json")), class = "gr_bad_setting")
  expect_error(ag_run_file(file.path(dir, "none.json")), class = "gr_bad_setting")
})

test_that("the script exits 0 for a submitted run and 2 for a bad file", {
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
  out <- suppressWarnings(system2(rscript, c(shQuote(script), shQuote(file.path(dir, "no.json"))),
                                  stdout = TRUE, stderr = TRUE))
  expect_identical(attr(out, "status"), 2L)
  out <- suppressWarnings(system2(rscript, c(shQuote(script), "--help"), stdout = TRUE,
                                  stderr = TRUE))
  expect_null(attr(out, "status"))
  expect_match(paste(out, collapse = "\n"), "Usage")
})

test_that("a run file can say a test command is read by its exit code", {
  skip_if(!nzchar(Sys.which("git")))
  dir <- withr::local_tempdir()
  harnessr:::ag_toy_repo(list("a.txt" = "a\n", "check.sh" = "test -f a.txt\n"),
                         dir = file.path(dir, "repo"))
  spec <- list(repo = "repo", prompt = "Leave it.", offline = TRUE, test = c("sh", "check.sh"),
               test_parse = "exit", run_dir = "run")
  expect_identical(quiet(ag_run_file(write_run_file(dir, spec)))$status, "passed")
  spec$test_parse <- "junit"
  expect_error(ag_run_file(write_run_file(dir, spec)), "test_parse", class = "gr_bad_setting")
})

test_that("a run file that gives a field twice is refused", {
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  writeLines('{"repo": ".", "prompt": "a", "prompt": "b", "offline": true}', f)
  expect_error(ag_run_file(f), "prompt more than once", class = "gr_bad_setting")
})
