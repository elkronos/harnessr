# test-fix2-agent-cli.R: the `test` field of a run file. Offline: the run
# files ask for the offline client.

fix2_run_file <- function(dir, fields) {
  path <- file.path(dir, "run.json")
  jsonlite::write_json(fields, path, auto_unbox = TRUE, null = "null")
  path
}

test_that("a run file gives a test command as an array of strings", {
  skip_if(!nzchar(Sys.which("git")))
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  harnessr:::ag_toy_repo(list("a.txt" = "a\n"), dir = file.path(dir, "repo"))
  cmd <- c(file.path(R.home("bin"), "Rscript"), "-e", "quit(status = 1)")
  path <- fix2_run_file(dir, list(repo = "repo", prompt = "Leave it as it is.", offline = TRUE,
                                  test = as.list(cmd), settings = list(budget.max_steps = 5),
                                  run_dir = "run"))
  res <- quiet(ag_run_file(path))
  expect_s3_class(res, "ag_result")
  run <- jsonlite::read_json(file.path(dir, "run", "run.json"))
  expect_identical(as.character(unlist(run$task$test)), cmd)
  # The same task, given to ag_task() in R, records the same command.
  direct <- ag_task(file.path(dir, "repo"), "Leave it as it is.", test = cmd)
  expect_identical(direct$test, cmd)
})

test_that("the test field reads one string, an array of one, and nothing", {
  expect_null(harnessr:::ag_run_file_test(NULL))
  expect_identical(harnessr:::ag_run_file_test("testthat"), "testthat")
  expect_identical(harnessr:::ag_run_file_test(list("testthat")), "testthat")
  expect_identical(harnessr:::ag_run_file_test(list("Rscript", "run-tests.R")),
                   c("Rscript", "run-tests.R"))
})

test_that("a test field that is not a command is refused, naming the field", {
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  bad <- list(list(cmd = "Rscript"), list("Rscript", 1), list("Rscript", list("a", "b")),
              list(), list("Rscript", NULL), TRUE, 3)
  for (test in bad) {
    path <- fix2_run_file(dir, list(repo = ".", prompt = "x", offline = TRUE, test = test))
    expect_error(ag_run_file(path), "run file's `test`", class = "gr_bad_setting")
  }
})

test_that("a run_dir that is not one path is refused", {
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  path <- fix2_run_file(dir, list(repo = ".", prompt = "x", offline = TRUE,
                                  run_dir = list("a", "b")))
  expect_error(ag_run_file(path), "run_dir", class = "gr_bad_setting")
})

test_that("a Windows network path in a run file is absolute", {
  dir <- withr::local_tempdir()
  share <- "\\\\server\\share\\proj"
  asked <- NULL
  local_mocked_bindings(ag_task = function(repo, ...) {
    asked <<- repo
    stop("no further")
  }, .package = "harnessr")
  repo_of <- function(repo) {
    path <- fix2_run_file(dir, list(repo = repo, prompt = "x", offline = TRUE, run_dir = "run"))
    expect_error(ag_run_file(path), "no further")
    asked
  }
  expect_identical(repo_of(share), share)
  expect_identical(repo_of("//server/share/proj"), "//server/share/proj")
  # A name inside the run file's folder stays relative to it.
  expect_identical(repo_of("proj"), file.path(dirname(normalizePath(file.path(dir, "run.json"), # checked: made alike
                                                                    mustWork = FALSE)), "proj"))
})
