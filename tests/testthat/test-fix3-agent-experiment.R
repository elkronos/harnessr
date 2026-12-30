# Fixes from the third review of agent-experiment.R: the failure kind of a
# run that failed early, a response cache that made seeds one sample, and
# task specifications a written set could not be read back from.

test_that("a run that failed before its loop has a failure kind in its record", {
  skip_if(!nzchar(Sys.which("git")))
  runner <- ag_experiment_runner(hr_mock_client(function(messages, params) "Done."),
                                 model = "mock-model")
  bad <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "bad-ref",
                 ref = "no-such-ref")
  rec <- runner(hr_config("automated"), bad, 1L, tempfile("run-"))
  expect_identical(rec$status, "error")
  expect_false(rec$correct)
  expect_identical(rec$failure_kind, "other")
  expect_identical(sum(names(rec) == "failure_kind"), 1L)
})

test_that("an ordinary run's record still has its failure kind once", {
  skip_if(!nzchar(Sys.which("git")))
  runner <- ag_experiment_runner(hr_mock_client(function(messages, params) "Done."),
                                 model = "mock-model")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rec <- runner(hr_config("automated", repair.rounds = 0L), task, 1L, tempfile("run-"))
  expect_identical(rec$failure_kind, "no_patch")
  expect_identical(sum(names(rec) == "failure_kind"), 1L)
})

test_that("the runner warns once when a cache would make runs of a task one sample", {
  skip_if(!nzchar(Sys.which("git")))
  skip_if("draw_index" %in% names(formals(ag_run)))
  model <- hr_mock_client(function(messages, params) "Done.")
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  cfg <- hr_config("automated", repair.rounds = 0L)
  cached <- ag_experiment_runner(hr_cache_client(model, hr_cache(tempfile("cache-"))),
                                 model = "mock-model")
  expect_no_warning(cached(cfg, task, 1L, tempfile("run-")), class = "ag_cache_one_sample")
  expect_warning(cached(cfg, task, 2L, tempfile("run-")), class = "ag_cache_one_sample")
  expect_no_warning(cached(cfg, task, 3L, tempfile("run-")), class = "ag_cache_one_sample")
  plain <- ag_experiment_runner(model, model = "mock-model")
  plain(cfg, task, 1L, tempfile("run-"))
  expect_no_warning(plain(cfg, task, 2L, tempfile("run-")), class = "ag_cache_one_sample")
})

test_that("the runner gives the seed as the draw to an ag_run() that takes one", {
  draws <- integer(0)
  testthat::local_mocked_bindings(
    ag_run = function(task, client, config, model = NULL, run_dir = NULL, sandbox = NULL,
                      draw_index = 0L, ...) {
      draws <<- c(draws, draw_index)
      list(status = "passed", rounds = list())
    }, .package = "harnessr")
  task <- structure(list(id = "t"), class = "ag_task")
  model <- hr_mock_client(function(messages, params) "Done.")
  runner <- ag_experiment_runner(hr_cache_client(model, hr_cache(tempfile("cache-"))))
  cfg <- hr_config("automated")
  for (s in 0:2) expect_no_warning(runner(cfg, task, s, tempfile("run-")))
  expect_identical(draws, 1:3)
  expect_true(all(vapply(list(0, 1L, 7, -1, NA, "a", 1.5, NULL), function(s) {
    d <- harnessr:::ag_seed_draw(s)
    is.integer(d) && d >= 1L
  }, logical(1))))
})

test_that("a task set reads back whatever shape its specifications had", {
  base <- list(id = "t1", prompt = "Fix it", files = list("R/a.R" = "f <- 1\n"))
  sources <- list(list(commit = "abc", parents = c("a", "b")),
                  list(commit = "abc", n = 3, x = 1.5, big = 1e15),
                  list(parents = "a", files = character(0)),
                  list(parent = NA), "commit abc", list(commit = "abc"))
  for (src in sources) {
    set <- ag_task_set(list(c(base, list(source = src))), "s")
    back <- ag_task_set_read(ag_task_set_write(set, tempfile()))
    expect_identical(back$version, set$version)
    expect_identical(unclass(back), unclass(set))
  }
  # A source of strings hashes as it did.
  expect_identical(harnessr:::ag_json_form(list(commit = "abc")), list(commit = "abc"))
})

test_that("a task set refuses fields that ag_task() or JSON would not keep", {
  base <- list(id = "t1", prompt = "Fix it", files = list("R/a.R" = "f <- 1\n"))
  bad <- list(list(size = 3), list(family = NA_character_), list(ref = 123),
              list(cluster = c("a", "b")), list(test = NA_character_),
              list(protected = c("inst/", NA)))
  for (b in bad) {
    expect_error(ag_task_set(list(c(base, b)), "s"), class = "gr_bad_setting")
  }
  ok <- ag_task_set(list(c(base, list(cluster = "c", family = "bugfix", size = "small",
                                      ref = "HEAD", test = "testthat"))), "s")
  expect_identical(ag_task_set_read(ag_task_set_write(ok, tempfile()))$version, ok$version)
})

test_that("the shipped toy set still reads with its version", {
  f <- system.file("agent-tasks", "toy.json", package = "harnessr")
  skip_if(!nzchar(f))
  expect_s3_class(ag_task_set_read(f), "ag_task_set")
})

test_that("Ctrl+C in a run stops the experiment, and the run is made again", {
  local_registries()
  hr_register_model("mock-model", context_window = 50000, max_output = 1000, input_usd = 1, output_usd = 1)
  asked <- 0L
  cut <- TRUE
  client <- hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    # A run asks twice, so this is the first request of the second.
    if (cut && asked == 3L) {
      stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    }
    gr_result(TRUE, "Done.", finish_reason = "stop", usage = list(input = 1000L, output = 10L))
  })
  repo <- ag_toy_fix_repo()
  tasks <- lapply(c("t1", "t2", "t3"), function(id) ag_task(repo, "Look around.", id = id))
  dir <- withr::local_tempdir()
  go <- function() {
    suppressMessages(suppressWarnings(
      hr_experiment(list(a = hr_config("automated")), tasks,
                    ag_experiment_runner(client, model = "mock-model"), dir, seeds = 1,
                    max_usd = 5, run_usd = 1)))
  }
  expect_error(go(), "interrupted", class = "ag_run_interrupted")
  expect_identical(asked, 3L)
  expect_identical(hr_experiment_read(dir)$task, "t1")
  cut <- FALSE
  ex <- go()
  expect_setequal(ex$task, c("t1", "t2", "t3"))
  expect_false(any(ex$stop_reason %in% "interrupt"))
  # The first is kept, the second made again from its start.
  expect_identical(asked, 7L)
  # A person's request to stop is still a result.
  stopped <- hr_mock_client(function(messages, params) "Done.")
  local_mocked_bindings(ag_run = function(...) list(status = "stopped", stop_reason = "stop_requested"),
                        .package = "harnessr")
  rec <- ag_experiment_runner(stopped, model = "mock-model")(hr_config("automated"), tasks[[1]], 1L, dir)
  expect_identical(rec$status, "stopped")
})
