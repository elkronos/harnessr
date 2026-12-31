# test-agent-swarm.R: an experiment arm that gives each part of a task to a
# separate agent and tests their patches together. Every agent is scripted,
# and every run is offline.

# A client for every part of an arm. `edits` maps a word of a part's prompt
# to the tool calls that part makes, all in one turn; then it finishes. Every
# request is kept in `seen`.
swarm_client <- function(edits, usage = c(50L, 10L), hook = function(word) NULL) {
  seen <- new.env(parent = emptyenv())
  seen$text <- character(0)
  seen$words <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    all <- paste(unlist(lapply(messages, `[[`, "content")), collapse = "\n")
    seen$text <- c(seen$text, all)
    word <- names(edits)[vapply(names(edits), grepl, NA, x = all, fixed = TRUE)][1]
    seen$words <- c(seen$words, word)
    hook(word)
    use <- list(input = usage[1], output = usage[2])
    if (any(vapply(messages, function(m) identical(m$role, "tool"), NA)) ||
        !length(edits[[word]])) {
      return(gr_result(TRUE, "Finished.", finish_reason = "stop", usage = use))
    }
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = edits[[word]], usage = use)
  })
  list(client = cl, seen = seen)
}

swap <- function(old, new, path = "R/a.R") {
  list(ag_tc("c1", "edit", path = path, old_text = old, new_text = new))
}

# Two functions far enough apart for git to merge a change to each.
two_far <- paste0("f <- function(x) x + 0\n", strrep("# a line between\n", 8),
                  "g <- function(x) x * 1\n")
swarm_repo <- function(code = two_far, extra = list()) {
  harnessr:::ag_toy_repo(c(list(
    "R/a.R" = code,
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" =
      "test_that('both', { expect_equal(f(1), 2); expect_equal(g(2), 4) })\n"), extra))
}
fix_f <- swap("x + 0", "x + 1")
fix_g <- swap("x * 1", "x * 2")
fg <- list(add = "Make ADDER add one.", double = "Make DOUBLER double.")

swarm_go <- function(edits, parts = fg, repo = swarm_repo(), hidden = NULL,
                     config = hr_config("automated"), test = "testthat", client = NULL,
                     dir = withr::local_tempdir(.local_envir = parent.frame()), ...) {
  x <- client %||% swarm_client(edits)
  task <- ag_task(repo, "Fix f and g.", test = test, id = "toy", hidden = hidden, ...)
  rec <- ag_experiment_runner(x$client, model = "mock-model")(
    ag_swarm_arm(config, list(toy = parts)), task, 1L, dir)
  patch <- file.path(dir, "merged", "patch.diff")
  list(rec = rec, dir = dir, seen = x$seen,
       patch = if (file.exists(patch)) paste(readLines(patch), collapse = "\n"),
       parts = jsonlite::fromJSON(file.path(dir, "swarm.json"), simplifyVector = FALSE)$parts)
}

test_that("patches that merge are judged together by the task's own tests", {
  skip_if_no_agent()
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = fix_g))
  expect_true(got$rec$correct)
  expect_identical(got$rec$status, "passed")
  expect_equal(unlist(got$rec[c("swarm_parts", "swarm_started", "swarm_finished", "swarm_merged")],
                      use.names = FALSE), c(2, 2, 2, 2))
  expect_true(is.na(got$rec$swarm_left_out))
  expect_true(is.na(got$rec$swarm_note))
  expect_match(got$patch, "x + 1", fixed = TRUE)
  expect_match(got$patch, "x * 2", fixed = TRUE)
  # Two parts of two requests each, and no request for the merge.
  expect_equal(c(got$rec$calls, got$rec$steps), c(4, 4))
  expect_equal(got$rec$tokens_in + got$rec$tokens_out, 4 * 60)
  expect_gte(got$rec$seconds, got$rec$swarm_longest_s)
  expect_true(file.exists(file.path(got$dir, "merged", "report.html")))
  expect_identical(vapply(got$parts, `[[`, "", "status"), c(add = "submitted", double = "submitted"))
})

test_that("a conflict leaves the later part out, and the task's tests still decide", {
  skip_if_no_agent()
  # Both change the line the test needs. The first is right, then it is wrong.
  same <- list(add = "Make ADDER add one.", double = "Make DOUBLER add one.")
  repo <- ag_toy_fix_repo()
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = swap("x + 0", "x + 5")), same, repo)
  expect_true(got$rec$correct)
  expect_identical(got$rec$swarm_left_out, "double")
  expect_equal(got$rec$swarm_merged, 1)
  expect_match(got$parts$double$conflict, "it conflicts in R/a.R", fixed = TRUE)
  expect_no_match(got$patch, "<<<<|x \\+ 5")
  got <- swarm_go(list(ADDER = swap("x + 0", "x + 5"), DOUBLER = fix_f), same, repo)
  expect_false(got$rec$correct)
  expect_identical(got$rec$swarm_left_out, "double")
})

test_that("changes that merge as text and break each other fail the tests", {
  skip_if_no_agent()
  # One part renames a function the other starts to call.
  repo <- swarm_repo(sub("g <- function(x) x * 1", "g <- function(x) 0", fixed = TRUE,
                         sub("f <- function(x) x + 0", "h <- function(x) x + 1\nf <- function(x) h(x)",
                             two_far, fixed = TRUE)))
  got <- swarm_go(list(ADDER = list(ag_tc("c1", "edit", path = "R/a.R", old_text = "h <-", new_text = "k <-"),
                                    ag_tc("c2", "edit", path = "R/a.R", old_text = "h(x)", new_text = "k(x)")),
                       DOUBLER = swap("function(x) 0", "function(x) h(x) + 1")), repo = repo)
  expect_equal(got$rec$swarm_merged, 2)
  expect_false(got$rec$correct)
  expect_identical(got$rec$status, "failed")
})

test_that("patches are merged as git merges branches", {
  skip_if_no_agent()
  sb <- ag_sandbox(swarm_repo(extra = list(".gitignore" = "*.log\n")))
  withr::defer(sb$dispose())
  diff_of <- function(code) {
    force(code)
    d <- sb$diff()
    sb$reset()
    d
  }
  text <- sb$read("R/a.R")
  # A file moved by one part and changed by another.
  moved <- diff_of({
    sb$remove("R/a.R")
    sb$write("R/b.R", text)
  })
  changed <- diff_of(sb$write("R/a.R", sub("x * 1", "x * 2", text, fixed = TRUE)))
  bytes <- diff_of(writeBin(as.raw(c(0x63, 0xe9, 0x0a)), file.path(sb$root, "notes.txt")))
  got <- harnessr:::ag_merge_patches(sb, list(a = moved, none = "", b = changed, c = bytes,
                                              d = "not a patch\n"))
  expect_identical(names(got$left_out), "d")
  expect_match(got$left_out$d, "does not apply")
  # The workspace is as it was, and takes the merged patch.
  expect_identical(sb$diff(), "")
  sb$reset(got$patch)
  expect_false(sb$exists("R/a.R"))
  expect_match(sb$read("R/b.R"), "x * 2", fixed = TRUE)
  expect_identical(readBin(file.path(sb$root, "notes.txt"), "raw", 9), as.raw(c(0x63, 0xe9, 0x0a)))
  expect_identical(harnessr:::ag_merge_patches(sb, list())$patch, "")
})

test_that("a part that fails is left out and recorded", {
  skip_if_no_agent()
  check <- function(code) c(file.path(R.home("bin"), "Rscript"), "-e", code)
  parts <- list(add = list(prompt = "Make ADDER add one.", test_parse = "exit",
                           test = check("source('R/a.R'); stopifnot(f(1) == 2)")),
                double = list(prompt = "Make DOUBLER double.", test_parse = "exit",
                              test = check("source('R/a.R'); stopifnot(g(2) == 4)")))
  cfg <- hr_config("automated", repair.rounds = 0)
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = swap("x * 1", "x * 3")), parts, config = cfg)
  expect_identical(vapply(got$parts, `[[`, "", "status"), c(add = "passed", double = "failed"))
  expect_equal(c(got$rec$swarm_finished, got$rec$swarm_merged), c(1, 1))
  expect_false(got$rec$correct)
  expect_no_match(got$patch, "x * 3", fixed = TRUE)
  # The task's tests decide, so a task that passes without the part passes.
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = swap("x * 1", "x * 3")), parts, config = cfg,
                  repo = swarm_repo(sub("x * 1", "x * 1 * 2 / 1", two_far, fixed = TRUE)))
  expect_true(got$rec$correct)
  expect_equal(got$rec$swarm_finished, 1)
})

test_that("nothing of the hidden tests reaches a part or the function that divides", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-a.R" =
                   "test_that('two', expect_equal(f(2), 3, info = 'HIDDENWORD'))\n")
  look <- function(word) c(word, list(ag_tc("c9", "bash", command = "ls tests/testthat; cat tests/testthat/*")))
  x <- swarm_client(list(ADDER = look(fix_f), DOUBLER = look(fix_g)))
  given <- NULL
  arm <- ag_swarm_arm(hr_config("automated"), function(task) {
    given <<- task
    fg
  })
  dir <- withr::local_tempdir()
  task <- ag_task(swarm_repo(), "Fix f and g.", test = "testthat", id = "toy", hidden = hidden)
  rec <- ag_experiment_runner(x$client, model = "mock-model")(arm, task, 1L, dir)
  expect_true(rec$correct)
  expect_null(given$hidden)
  expect_no_match(paste(x$seen$text, collapse = "\n"), "HIDDENWORD")
  # The visible file the hidden one replaces is gone from every workspace, as
  # it is for one agent.
  expect_no_match(paste(x$seen$text, collapse = "\n"), "test-a.R", fixed = TRUE)
  expect_match(paste(x$seen$text, collapse = "\n"), "helper-load.R", fixed = TRUE)
  for (n in c("parts/add", "merged")) {
    expect_identical(unlist(jsonlite::fromJSON(file.path(dir, n, "run.json"))$removed),
                     "tests/testthat/test-a.R", info = n)
  }
  expect_no_match(readLines(file.path(dir, "parts/add/run.json"), warn = FALSE), "HIDDENWORD")
  # Failed hidden tests are the result, with the reason one agent's has.
  got <- swarm_go(list(ADDER = swap("x + 0", "x * 2"), DOUBLER = fix_g), hidden = hidden)
  expect_false(got$rec$correct)
  expect_identical(got$rec$stop_reason, "hidden_tests")
})

test_that("one budget covers every part", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  # A request reports 51,000 tokens, 5.1 cents. Each part would make 20.
  here <- environment()
  busy <- function(...) {
    n <- 0L
    x <- list(client = hr_mock_client(function(m, p) {
      n <<- n + 1L
      gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = list(
        ag_tc(paste0("c", n), "search", pattern = paste0("word", n))),
        usage = list(input = 50000L, output = 1000L))
    }), seen = NULL)
    swarm_go(NULL, client = x, config = hr_config("automated", ...),
             dir = withr::local_tempdir(.local_envir = here))
  }
  for (cap in list(list(budget.max_calls = 7), list(budget.max_steps = 6),
                   list(budget.max_usd = 0.4), list(budget.max_tokens = 400000))) {
    k <- names(cap)
    got <- do.call(busy, cap)
    used <- switch(k, budget.max_calls = got$rec$calls, budget.max_steps = got$rec$steps,
                   budget.max_usd = got$rec$spent_usd,
                   budget.max_tokens = got$rec$tokens_in + got$rec$tokens_out)
    # A request goes out while its estimate fits, so each part may pass its
    # share of dollars or tokens by what one request reported.
    over <- switch(k, budget.max_usd = 0.051, budget.max_tokens = 51000, 0)
    expect_lte(used, cap[[1]] + 2 * over)
    expect_gt(used, 0)
    expect_equal(got$rec$swarm_started, 2, info = k)
    expect_identical(got$parts$add$status, "budget", info = k)
    expect_equal(as.numeric(readLines(file.path(got$dir, "spent_usd.txt"))), got$rec$spent_usd,
                 info = k)
  }
  # A cap on time is shared too, and one used up still leaves the tests to run.
  # The first part has 5 seconds to make its request, which leaves the second less than 1.
  slow <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g), hook = function(word) Sys.sleep(9.1))
  got <- swarm_go(NULL, client = slow, config = hr_config("automated", budget.max_wall_clock_s = 10))
  expect_identical(got$parts$add$status, "budget")
  expect_equal(got$rec$calls, 1)
  expect_match(got$rec$swarm_note, "budget.max_wall_clock_s", fixed = TRUE)
  expect_true(file.exists(file.path(got$dir, "merged", "result.json")))
  # What the first part leaves goes to the second.
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = fix_g), config = hr_config("automated", budget.max_calls = 10))
  caps <- vapply(c("add", "double"), function(n) {
    as.numeric(readRDS(file.path(got$dir, "parts", n, "config.rds"))$values[["budget.max_calls"]])
  }, 0)
  expect_equal(unname(caps), c(5, 8))
  # A cap that is off stays off.
  st <- list(config = hr_config("automated", budget.max_steps = Inf), runs = list(), started = Sys.time(),
             used = list(usd = 0, steps = 0, calls = 0, tokens = 0))
  expect_identical(harnessr:::ag_swarm_share(st, 3)$values[["budget.max_steps"]], Inf)
  expect_equal(harnessr:::ag_swarm_share(st, 3)$values[["budget.max_wall_clock_s"]],
               st$config$values[["budget.max_wall_clock_s"]] / 3)
})

test_that("a share too small to start a part is recorded", {
  skip_if_no_agent()
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = fix_g), config = hr_config("automated", budget.max_calls = 1))
  expect_equal(c(got$rec$swarm_started, got$rec$calls), c(1, 1))
  expect_identical(got$parts$add$status, "not_started")
  expect_match(got$rec$swarm_note, "a share of budget.max_calls is below 1", fixed = TRUE)
  # A share of tokens the first request does not fit.
  got <- swarm_go(list(ADDER = fix_f, DOUBLER = fix_g), config = hr_config("automated", budget.max_tokens = 1000))
  expect_equal(c(got$rec$swarm_started, got$rec$calls), c(0, 0))
  expect_match(got$rec$swarm_note, "a share of budget.max_tokens was too small for part 'add'", fixed = TRUE)
  # The tests still run, so the record says what the task is without a change.
  expect_false(got$rec$correct)
  expect_identical(got$rec$failure_kind, "no_patch")
})

test_that("a part whose output carries a credential is not merged", {
  skip_if_no_agent()
  withr::local_envvar(TOY_API_KEY = "sk-toy-0123456789abcdefghij")
  leak <- list(ag_tc("c1", "create", path = "R/key.R", content = "key <- 'sk-toy-0123456789abcdefghij'\n"))
  expect_warning(got <- swarm_go(list(ADDER = fix_f, DOUBLER = leak)), "TOY_API_KEY")
  expect_identical(got$parts$double$status, "error")
  expect_identical(got$parts$double$why, "secret_in_output")
  expect_no_match(got$patch, "sk-toy")
  expect_false(any(grepl("sk-toy", readLines(file.path(got$dir, "swarm.json")))))
  expect_equal(got$rec$swarm_merged, 1)
})

test_that("a request to stop ends the arm, never as a pass", {
  skip_if_no_agent()
  dir <- withr::local_tempdir()
  x <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g), hook = function(word) hr_request_stop(dir))
  got <- swarm_go(NULL, client = x, dir = dir, repo = swarm_repo(sub("x + 0", "x + 1", two_far, fixed = TRUE)))
  expect_identical(got$rec$status, "stopped")
  expect_false(got$rec$correct)
  expect_identical(got$rec$swarm_note, "asked to stop")
  expect_identical(got$parts$double$status, "not_started")
  expect_false(dir.exists(file.path(dir, "merged")))
})

test_that("the arm's spend on file is unknown while a run is on, and kept when one fails", {
  skip_if_no_agent()
  dir <- withr::local_tempdir()
  during <- NULL
  st <- list2env(list(dir = dir, runs = list(), started = Sys.time(),
                      used = list(usd = 0.5, steps = 0, calls = 0, tokens = 0)))
  expect_error(harnessr:::ag_arm_run(st, "p", hr_config("automated"), file.path(dir, "p"),
                                     function(config, p) {
    during <<- readLines(file.path(dir, "spent_usd.txt"))
    dir.create(p)
    writeLines("0.25", file.path(p, "spent_usd.txt"))
    stop("no disk")
  }, "swarm"), "no disk")
  expect_identical(during, "NA")
  expect_identical(readLines(file.path(dir, "spent_usd.txt")), "0.75")
})

test_that("parts whose cost is not known are still judged, and nothing more is spent", {
  skip_if_no_agent()
  dir <- withr::local_tempdir()
  st <- list2env(list(dir = dir, config = hr_config("automated"), started = Sys.time(), note = NA_character_, plan = NA_character_,
                      editor = list(usd = 0, calls = 0, tokens_in = 0, tokens_out = 0),
                      runs = list(add = list(rec = list(steps = 2))),
                      used = list(usd = NA_real_, steps = 2, calls = 2, tokens = 100),
                      parts = list(add = list(status = "submitted", calls = 2, seconds = 1, patch = ""))))
  expect_match(harnessr:::ag_edits_short(st), "not known")
  task <- ag_task(swarm_repo(), "Fix f and g.", test = "testthat", id = "toy")
  rec <- harnessr:::ag_swarm_finish(st, task, swarm_client(list())$client, "mock-model", NULL, list())
  expect_identical(rec$status, "failed")
  expect_true(is.na(rec$spent_usd))
  expect_equal(readRDS(file.path(dir, "merged", "config.rds"))$values[["budget.max_usd"]], 0)
})

test_that("every part starts from one commit, whatever the branch does meanwhile", {
  skip_if_no_agent()
  repo <- swarm_repo()
  git <- function(...) harnessr:::ag_git(c("-C", repo, ...))
  start <- git("rev-parse", "HEAD")
  x <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g), hook = function(word) {
    git("commit", "--quiet", "--allow-empty", "-m", "moved on")
  })
  got <- swarm_go(NULL, client = x, repo = repo)
  expect_true(got$rec$correct)
  for (n in c("parts/add", "parts/double", "merged")) {
    expect_identical(jsonlite::fromJSON(file.path(got$dir, n, "result.json"))$base_commit, start)
  }
  # Your working copy is not touched.
  expect_length(git("status", "--porcelain"), 0L)
})

test_that("a protected file a patch changes is put back before the tests", {
  skip_if_no_agent()
  # A patch as a part with no test could leave it, handed to the merged run.
  sb <- ag_sandbox(repo <- swarm_repo())
  sb$write("tests/testthat/test-a.R", "test_that('nothing', expect_true(TRUE))\n")
  cheat <- sb$diff()
  sb$dispose()
  task <- ag_task(repo, "Fix f and g.", test = "testthat", id = "toy")
  res <- harnessr:::ag_merged_run(task, list(p = cheat), swarm_client(list())$client,
                                  hr_config("automated"), "mock-model", withr::local_tempdir())
  expect_identical(res$status, "failed")
  expect_identical(res$calls, 0L)
  expect_identical(res$patch, "")
})

test_that("the swarm is an arm of its own in an experiment", {
  skip_if_no_agent()
  cfg <- hr_config("automated")
  arm <- ag_swarm_arm(cfg, list(toy = fg))
  expect_false(identical(arm$hash, hr_config_hash(cfg)))
  expect_identical(arm$hash, ag_swarm_arm(cfg, list(toy = fg))$hash)
  expect_false(identical(arm$hash, ag_swarm_arm(cfg, list(toy = unname(fg)))$hash))
  expect_false(identical(ag_swarm_arm(cfg, function(task) "a")$hash,
                         ag_swarm_arm(cfg, function(task) "b")$hash))
  expect_output(print(arm), "1 task(s) in 2 parts", fixed = TRUE)
  expect_output(print(ag_swarm_arm(cfg, function(task) "a")), "a function of the task")
  x <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g, `Fix f` = list()))
  task <- ag_task(swarm_repo(), "Fix f and g.", test = "testthat", id = "toy")
  arms <- list(one = cfg, swarm = arm)
  shown <- hr_experiment_preview(arms, list(task), seeds = 1:2)
  expect_equal(shown$arms$run_cap_usd, rep(cfg$values[["budget.max_usd"]], 2))
  dir <- withr::local_tempdir()
  run <- function(arms, ...) {
    hr_experiment(arms, list(task), ag_experiment_runner(x$client, model = "mock-model"), dir, seeds = 1:2)
  }
  ex <- run(arms)
  d <- as.data.frame(ex)
  expect_identical(d$correct[d$arm == "swarm"], c(TRUE, TRUE))
  expect_identical(d$correct[d$arm == "one"], c(FALSE, FALSE))
  expect_equal(d$swarm_merged[d$arm == "swarm"], c(2, 2))
  expect_s3_class(suppressWarnings(hr_experiment_report(ex, "one")), "hr_experiment_report")
  # Going on in the folder asks nothing again.
  before <- length(x$seen$text)
  run(arms)
  expect_length(x$seen$text, before)
  # A runner's own model may not stand in for the one the arm names.
  other <- ag_swarm_arm(hr_config("automated", model.actor = "a"), list(toy = fg))
  expect_error(ag_experiment_runner(x$client, model = "b")(other, task, 1L, withr::local_tempdir()),
               class = "ag_arm_overridden")
})

test_that("a task the arm has no parts for stops the experiment before its first run", {
  skip_if_no_agent()
  x <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g))
  task <- ag_task(swarm_repo(), "Fix f and g.", test = "testthat", id = "toy")
  go <- function(parts) {
    hr_experiment(list(one = hr_config("automated"), swarm = ag_swarm_arm(hr_config("automated"), parts)),
                  list(task), ag_experiment_runner(x$client, model = "mock-model"),
                  withr::local_tempdir(.local_envir = parent.frame()))
  }
  expect_error(go(list(other = fg)), "no parts for task 'toy'", class = "ag_swarm_no_parts")
  expect_length(x$seen$text, 0L)
  # A function is asked when its run starts.
  runner <- ag_experiment_runner(x$client, model = "mock-model")
  for (f in list(function(task) NULL, function(task) stop("no plan"), function(task) list(1))) {
    expect_error(runner(ag_swarm_arm(hr_config("automated"), f), task, 1L, withr::local_tempdir()),
                 "task 'toy'", class = "ag_swarm_no_parts")
  }
  expect_length(x$seen$text, 0L)
})

test_that("an arm that could not run is refused when it is made", {
  cfg <- hr_config("automated")
  no <- function(...) expect_error(ag_swarm_arm(...), class = "gr_bad_setting")
  no("laptop", list(toy = fg))
  no(hr_config("laptop", safety.apply_patch = TRUE), list(toy = fg))
  for (parts in list(NULL, "a", list(), list(fg), list(toy = list()), list(toy = list(prompt = "a", test = "b")),
                     list(toy = list(a = 1)), list(toy = list(a = "x", a = "y")), list(toy = list(a = "x", A = "y")),
                     list(toy = list(`../a` = "x")), list(toy = list(a = list(prompt = "x", hidden = "y"))),
                     list(toy = list(a = list(prompt = "x", test = 1))),
                     list(toy = list(a = list(prompt = "x", test = "testthat", test_parse = "other"))))) {
    no(cfg, parts)
  }
  # Parts with no name are numbered.
  expect_named(ag_swarm_arm(cfg, list(toy = c("One.", "Two.")))$parts$toy, c("part-1", "part-2"))
})

test_that("only the merged change is handed over as a branch", {
  skip_if_no_agent()
  repo <- swarm_repo()
  x <- swarm_client(list(ADDER = fix_f, DOUBLER = fix_g))
  task <- ag_task(repo, "Fix f and g.", test = "testthat", id = "toy")
  runner <- ag_experiment_runner(x$client, model = "mock-model", deliver = "branch")
  rec <- runner(ag_swarm_arm(hr_config("automated"), list(toy = fg)), task, 1L, withr::local_tempdir())
  expect_true(rec$correct)
  made <- harnessr:::ag_git(c("-C", repo, "branch", "--list", "harnessr/*", "--format=%(refname:short)"))
  expect_length(made, 1L)
  text <- harnessr:::ag_git(c("-C", repo, "show", paste0(made, ":R/a.R")))
  expect_true(all(c("f <- function(x) x + 1", "g <- function(x) x * 2") %in% text))
})

test_that("a parts function is hashed with the values it reads, the same in every session", {
  cfg <- hr_config("automated")
  make <- function(k) function(task) stats::setNames(as.list(paste("part", seq_len(k))), letters[seq_len(k)])
  hash <- function(parts) ag_swarm_arm(cfg, parts)$hash
  arm <- ag_swarm_arm(cfg, make(2))
  # Each call of make() gives an environment with another address, as another
  # session does.
  expect_identical(hash(make(2)), arm$hash)
  expect_false(identical(hash(make(3)), arm$hash))
  expect_named(arm$parts(NULL), c("a", "b"))
  # A helper the function calls is followed into what it reads.
  through <- function(k) {
    inner <- make(k)
    function(task) inner(task)
  }
  expect_identical(hash(through(2)), hash(through(2)))
  expect_false(identical(hash(through(3)), hash(through(2))))
  # A copy saved and read back is the same function.
  path <- withr::local_tempfile(fileext = ".rds")
  saveRDS(make(2), path)
  expect_identical(hash(readRDS(path)), arm$hash)
  # A function written at top level is hashed as its code, as it always was.
  top <- make(2)
  environment(top) <- globalenv()
  expect_identical(hash(top), hr_hash(list(kind = "ag_swarm_arm", version = 1L,
                                           config = hr_config_hash(cfg), parts = top)))
})

test_that("two swarm arms from one factory are compared, and a changed one is refused on a restart", {
  cfg <- hr_config("automated")
  make <- function(k) function(task) stats::setNames(as.list(paste("part", seq_len(k))), letters[seq_len(k)])
  d <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, n = length(arm$parts(task)))
  go <- function(two, seeds) {
    hr_experiment(list(two = ag_swarm_arm(cfg, make(two)), three = ag_swarm_arm(cfg, make(3))),
                  list(list(id = "t1")), runner, d, seeds = seeds)
  }
  expect_identical(as.integer(go(2, 1L)$n), 2:3)
  # The same script run again builds the arms anew and goes on.
  expect_identical(nrow(go(2, 1:2)), 4L)
  expect_error(go(4, 1:2), "Arm 'two' has changed", class = "hr_experiment_changed")
})

test_that("Ctrl+C while the merged change is tested is no result of the arm", {
  dir <- withr::local_tempdir()
  st <- list2env(list(dir = dir, config = hr_config("automated"), started = Sys.time(),
                      note = NA_character_, plan = NA_character_,
                      editor = list(usd = 0, calls = 0, tokens_in = 0, tokens_out = 0),
                      runs = list(add = list(rec = list(steps = 2))),
                      used = list(usd = 0.5, steps = 2, calls = 2, tokens = 100),
                      parts = list(add = list(status = "submitted", calls = 2, seconds = 1, patch = ""))))
  local_mocked_bindings(ag_merged_run = function(...) list(status = "stopped", stop_reason = "interrupt"),
                        .package = "harnessr")
  expect_error(harnessr:::ag_swarm_finish(st, NULL, swarm_client(list())$client, "mock-model", NULL, list()),
               class = "hr_experiment_input_changed")
})

test_that("a part named 'merged' keeps its place in the arm's totals", {
  dir <- withr::local_tempdir()
  st <- list2env(list(dir = dir, config = hr_config("automated"), started = Sys.time(),
                      note = NA_character_, plan = NA_character_,
                      editor = list(usd = 0, calls = 0, tokens_in = 0, tokens_out = 0),
                      runs = list(merged = list(rec = list(steps = 2, tokens_in = 100, denials = 1)),
                                  double = list(rec = list(steps = 3, tokens_in = 50, denials = 0))),
                      used = list(usd = 0.5, steps = 5, calls = 5, tokens = 150),
                      parts = list(merged = list(status = "submitted", calls = 2, seconds = 1, patch = ""),
                                   double = list(status = "submitted", calls = 3, seconds = 1, patch = ""))))
  local_mocked_bindings(ag_merged_run = function(...) list(status = "passed"),
                        ag_runner_record = function(...) list(correct = TRUE, steps = 0, tokens_in = 0, denials = 0,
                                                              spent_usd = 0),
                        .package = "harnessr")
  rec <- harnessr:::ag_swarm_finish(st, NULL, swarm_client(list())$client, "mock-model", NULL, list())
  expect_equal(unlist(rec[c("steps", "tokens_in", "denials", "calls")], use.names = FALSE), c(5, 150, 1, 5))
})

test_that("a part's field given twice is refused", {
  expect_error(ag_swarm_arm(hr_config("automated"), list(t1 = list(p = list(prompt = "a", prompt = "b")))),
               "twice", class = "gr_bad_setting")
})
