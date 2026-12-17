# test-fix3-agent-cli.R: arrays in a run file's settings, and a run that
# could not start. Offline: the run files ask for the offline client.

fix3_run_file <- function(dir, json) {
  path <- file.path(dir, "run.json")
  writeLines(json, path)
  path
}

test_that("an array in a run file's settings is a vector, at both levels", {
  f <- harnessr:::ag_run_file_settings
  read <- function(json) f(jsonlite::fromJSON(json, simplifyVector = FALSE))
  expect_identical(read('{"instructions.files": []}'), list(instructions.files = character(0)))
  expect_identical(read('{"tools.extra": []}'), list(tools.extra = character(0)))
  expect_identical(read('{"instructions.files": ["A.md", "B.md"]}'),
                   list(instructions.files = c("A.md", "B.md")))
  expect_identical(read('{"params.model_bounds": {"context.trigger_fraction": [0.5, 0.8]}}'),
                   list(params.model_bounds = list(context.trigger_fraction = c(0.5, 0.8))))
  expect_identical(read('{"controller.rules": {"*": "p"}}'),
                   list(controller.rules = list("*" = "p")))
  # A null stays a null, and a setting that holds no text gets no text.
  out <- read('{"scratch.file": null, "budget.max_steps": []}')
  expect_named(out, c("scratch.file", "budget.max_steps"))
  expect_null(out$scratch.file)
  expect_null(out$budget.max_steps)
})

test_that("a run file may give an empty vector and a pair of bounds", {
  skip_if(!nzchar(Sys.which("git")))
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  harnessr:::ag_toy_repo(list("a.txt" = "a\n", "AGENTS.md" = "Say so.\n"),
                         dir = file.path(dir, "repo"))
  path <- fix3_run_file(dir, paste0(
    '{"repo": "repo", "prompt": "Leave it as it is.", "offline": true, "run_dir": "run1", ',
    '"settings": {"budget.max_steps": 5, "instructions.files": [], "tools.extra": []}}'))
  res <- quiet(ag_run_file(path))
  expect_s3_class(res, "ag_result")
  run <- jsonlite::read_json(file.path(dir, "run1", "run.json"))
  expect_identical(run$config_hash,
                   hr_config_hash(hr_config("automated", budget.max_steps = 5,
                                            instructions.files = character(0),
                                            tools.extra = character(0))))
  path <- fix3_run_file(dir, paste0(
    '{"repo": "repo", "prompt": "Leave it as it is.", "offline": true, "run_dir": "run2", ',
    '"settings": {"budget.max_steps": 5, "params.model_may_set": true, ',
    '"params.model_bounds": {"context.trigger_fraction": [0.5, 0.8]}}}'))
  res <- quiet(ag_run_file(path))
  expect_s3_class(res, "ag_result")
  run <- jsonlite::read_json(file.path(dir, "run2", "run.json"))
  expect_identical(run$config_hash,
                   hr_config_hash(hr_config("automated", budget.max_steps = 5,
                                            params.model_may_set = TRUE,
                                            params.model_bounds = list(
                                              context.trigger_fraction = c(0.5, 0.8)))))
})

test_that("a run that could not start returns an error result naming the stage", {
  skip_if(!nzchar(Sys.which("git")))
  dir <- tempfile("cli-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE))
  harnessr:::ag_toy_repo(list("a.txt" = "a\n"), dir = file.path(dir, "repo"))
  path <- fix3_run_file(dir, paste0(
    '{"repo": "repo", "prompt": "Leave it as it is.", "offline": true, "run_dir": "run", ',
    '"ref": "no-such-ref"}'))
  res <- quiet(ag_run_file(path))
  expect_identical(res$status, "error")
  expect_identical(res$steps, 0L)
  expect_identical(res$error_kind, "sandbox")
})
