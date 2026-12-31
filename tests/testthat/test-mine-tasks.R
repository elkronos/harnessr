# test-mine-tasks.R: tasks mined from a small package's history. The
# fixture repository has a commit that fits (a fix with its test), commits
# that must be passed over (docs only, tests only, a change to NAMESPACE),
# and one whose test passes before the change, which verification drops.
# awkward folder: no [, since R loads no package from a folder with one

mine_fixture <- function(eol = "\n", env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  git <- function(...) harnessr:::ag_git(c("-C", dir, ...))
  put <- function(path, text) {
    dir.create(dirname(file.path(dir, path)), recursive = TRUE, showWarnings = FALSE)
    writeBin(charToRaw(paste0(text, eol, collapse = "")), file.path(dir, path))
  }
  commit <- function(msg) {
    git("add", "-A")
    git("-c", "user.name=t", "-c", "user.email=t@example.org", "-c", "commit.gpgsign=false",
        "commit", "--quiet", "--no-verify", "-m", msg)
  }
  git("init", "--quiet")
  put("DESCRIPTION", c("Package: minepkg", "Version: 0.1", "Title: Mine", "Description: Mine.",
                       "License: MIT", "Author: A B", "Maintainer: A B <ab@example.org>",
                       "Encoding: UTF-8"))
  put("NAMESPACE", "exportPattern('.')")
  put("R/f.R", "f <- function(x) x")
  put("tests/testthat/test-f.R", "test_that('f exists', expect_true(is.function(f)))")
  commit("Start")
  put("R/f.R", "f <- function(x) x + 1")
  put("tests/testthat/test-f.R", "test_that('f adds one', expect_equal(f(1), 2))")
  commit("Make f add one (#12)\n\nf() should add one.\n\nCo-Authored-By: Someone <s@example.org>")
  put("README.md", "Docs.")
  commit("Docs only")
  put("tests/testthat/test-f.R", "test_that('f adds one', expect_equal(f(2), 3))")
  commit("Tests only")
  put("NAMESPACE", c("exportPattern('.')", "export(g)"))
  put("R/g.R", "g <- function() 1")
  put("tests/testthat/test-g.R", "test_that('g', expect_equal(g(), 1))")
  commit("Export g")
  put("R/f.R", c("# Adds one.", "f <- function(x) x + 1"))
  put("tests/testthat/test-k.R", "test_that('k', expect_true(TRUE))")
  commit("Comment f")
  dir
}

test_that("mining takes the commits that fit and reads only", {
  skip_if_no_agent()
  repo <- mine_fixture()
  head_before <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  set <- ag_mine_tasks(repo, "mine", prefix = "m")
  subjects <- vapply(set$specs, function(s) s$source$subject, "")
  expect_setequal(subjects, c("Make f add one (#12)", "Comment f"))
  s <- set$specs[[which(subjects == "Make f add one (#12)")]]
  expect_match(s$id, "^m[0-9a-f]{10}$")
  # The request is the message, without the PR number and the trailer.
  expect_match(s$prompt, "^Make f add one\n\nf\\(\\) should add one\\.")
  expect_false(grepl("Co-Authored-By|#12", s$prompt))
  # The check is the test at the commit, hidden, and the start is the parent.
  expect_identical(names(s$hidden), "tests/testthat/test-f.R")
  expect_match(s$hidden[[1]], "expect_equal(f(1), 2)", fixed = TRUE)
  parent <- harnessr:::ag_git(c("-C", repo, "rev-parse", paste0(s$source$commit, "^")))
  expect_identical(s$ref, parent)
  expect_match(s$source$solution, "+f <- function(x) x + 1", fixed = TRUE)
  expect_identical(s$test[1:2], c("sh", "-c"))
  expect_match(s$test[3], "filter = '^(f)$'", fixed = TRUE)
  expect_true(isTRUE(s$repo))
  # Nothing in the repository changed.
  expect_identical(harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD")), head_before)
  expect_identical(harnessr:::ag_git(c("-C", repo, "status", "--porcelain")), character(0))
  # A commit with a test fixture in Latin-1 is skipped, not written as bytes
  # a JSON reader refuses.
  writeBin(c(charToRaw("Author: S"), as.raw(0xf8), charToRaw("ren\n")),
           file.path(repo, "tests/testthat/latin1.txt"))
  writeLines("f <- function(x) x + 1 # one", file.path(repo, "R/f.R"))
  # The test reads the fixture, so the fixture is part of the hidden check.
  writeLines("test_that('f adds one', { readLines(test_path('latin1.txt')); expect_equal(f(5), 6) })",
             file.path(repo, "tests/testthat/test-f.R"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.org",
                      "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
                      "-m", "Latin fixture"))
  again <- ag_mine_tasks(repo, "mine", prefix = "m")
  expect_false("Latin fixture" %in% vapply(again$specs, function(s) s$source$subject, ""))
  # Without the Latin-1 file the same commit is taken.
  writeLines("Author: Soren", file.path(repo, "tests/testthat/latin1.txt"))
  writeLines("test_that('f adds one', expect_equal(f(6), 7))",
             file.path(repo, "tests/testthat/test-f.R"))
  writeLines("f <- function(x) x + 1 # still one", file.path(repo, "R/f.R"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.org",
                      "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
                      "-m", "Plain fixture"))
  expect_true("Plain fixture" %in% vapply(ag_mine_tasks(repo, "mine", prefix = "m")$specs,
                                          function(s) s$source$subject, ""))
  # The limits apply.
  expect_length(ag_mine_tasks(repo, "mine", max_tasks = 1)$specs, 1L)
  expect_error(ag_mine_tasks(repo, "mine", max_r_lines = 0), class = "ag_no_tasks")
})

test_that("verification keeps a task its test can tell apart and drops one it cannot", {
  skip_if_no_agent()
  skip_if(!nzchar(Sys.which("R")), "R is not on the PATH")
  repo <- mine_fixture()
  set <- ag_mine_tasks(repo, "mine", prefix = "m")
  scratch <- withr::local_tempdir()
  withr::local_envvar(TMPDIR = scratch)
  kept <- ag_task_set_verify(set, repo, sandbox = "copy", timeout = 300)
  expect_length(list.files(scratch, pattern = "^ag-lib-"), 0L)
  ver <- attr(kept, "verification")
  expect_identical(nrow(ver), 2L)
  subj <- function(id) set$specs[[match(id, vapply(set$specs, function(s) s$id, ""))]]$source$subject
  fix <- ver[vapply(ver$id, subj, "") == "Make f add one (#12)", ]
  weak <- ver[vapply(ver$id, subj, "") == "Comment f", ]
  expect_identical(fix$before, "failed")
  expect_identical(fix$after, "passed")
  expect_true(fix$kept)
  expect_identical(weak$before, "passed")
  expect_false(weak$kept)
  # A kept task has no reason; a dropped one says why, and the second run is
  # not spent on a task whose tests already pass.
  expect_true(is.na(fix$reason))
  expect_identical(weak$after, "not run")
  expect_match(weak$reason, "pass without the change", fixed = TRUE)
  expect_identical(names(ver), c("id", "before", "after", "kept", "seconds", "reason"))
  expect_length(kept$specs, 1L)
  # Two workers give the same verdicts, in the set's order.
  par <- ag_task_set_verify(set, repo, sandbox = "copy", timeout = 300, workers = 2)
  pver <- attr(par, "verification")
  expect_identical(pver[c("id", "before", "after", "kept", "reason")],
                   ver[c("id", "before", "after", "kept", "reason")])
  expect_identical(vapply(par$specs, function(s) s$id, ""), vapply(kept$specs, function(s) s$id, ""))
  for (w in list(0, 5, 1.5, NA, "2")) {
    expect_error(ag_task_set_verify(set, repo, sandbox = "copy", workers = w),
                 class = "gr_bad_setting")
  }
  # A kept task runs as an agent task on the repository: a model that makes
  # the change passes, through the hidden test.
  task <- ag_task_set_tasks(kept, repo)[[1]]
  script <- list(ag_turn(ag_tc("e1", "edit", path = "R/f.R", old_text = "function(x) x", new_text = "function(x) x + 1")),
                 "Done.")
  res <- ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."),
                hr_config("automated"), model = "mock-model", sandbox = "copy",
                run_dir = tempfile("ag-run-"))
  expect_identical(res$status, "passed")
  expect_false(grepl("tests/", res$patch, fixed = TRUE))
})

test_that("a test run that cannot give a verdict is diagnosed from its output", {
  cause <- harnessr:::ag_verify_cause
  run <- function(stdout = "", stderr = "", status = "error") {
    list(status = status, stdout = stdout, stderr = stderr)
  }
  expect_identical(cause(run(status = "timeout")), "the run timed out")
  # A repository that testthat itself depends on: its older version is
  # loaded in place of the one testthat needs. Curly and straight quotes.
  msg <- paste0("Error in loadNamespace(j <- i[[1L]], c(lib.loc, .libPaths())) : \n",
                "  namespace \u2018brio\u2019 1.1.1.9000 is being loaded, but >= 1.1.3 is required")
  expect_identical(cause(run(stderr = msg)),
                   "the installed brio 1.1.1.9000 is older than another package requires (>= 1.1.3)")
  expect_identical(cause(run(stderr = gsub("[\u2018\u2019]", "'", msg))),
                   "the installed brio 1.1.1.9000 is older than another package requires (>= 1.1.3)")
  expect_identical(cause(run(stderr = "Error in library(foo) : there is no package called \u2018foo\u2019")),
                   "the package foo is not installed")
  # The test command prints the end of a failed install's log, then a
  # summary line of its own.
  inst <- paste("* installing *source* package 'p' ...",
                "ERROR: dependency 'zzz' is not available for package 'p'",
                "[ FAIL 1 | WARN 0 | SKIP 0 | PASS 0 ]", sep = "\n")
  expect_identical(cause(run(stdout = inst, status = "failed")),
                   "the package did not install: dependency 'zzz' is not available for package 'p'")
  expect_true(is.na(cause(run(stdout = "[ FAIL 2 | WARN 0 | SKIP 0 | PASS 3 ]", status = "failed"))))
})

test_that("a mined task hides only the files its hidden tests can use", {
  paths <- c("tests/testthat/test-load.R", "tests/testthat/helper-x.R",
             "tests/testthat/_snaps/load.md", "tests/testthat/_snaps/other.md",
             "tests/testthat/testLoadCode/R/a.r", "tests/testthat/fixtures/data.csv",
             "tests/testthat/fixtures/boundary/layers.csv")
  text <- list("tests/testthat/test-load.R" =
                 "test_that('x', { load_all(test_path('testLoadCode')); read.csv('data.csv') })")
  used <- harnessr:::ag_mine_hidden_used(paths, text)
  expect_identical(used, c(TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, FALSE))
})

test_that("a mined task whose tests use an unstated name is tagged, or told the name", {
  skip_if_no_agent()
  repo <- mine_fixture()
  git <- function(...) harnessr:::ag_git(c("-C", repo, ...))
  writeLines(c("f <- function(x) x + 1", "twice <- function(x) 2 * x"), file.path(repo, "R/f.R"))
  writeLines("test_that('twice', expect_equal(twice(2), 4))",
             file.path(repo, "tests/testthat/test-twice.R"))
  git("add", "-A")
  git("-c", "user.name=t", "-c", "user.email=t@example.org", "-c", "commit.gpgsign=false",
      "commit", "--quiet", "--no-verify", "-m", "Add a doubling helper")
  find <- function(set) set$specs[[which(vapply(set$specs, function(s) s$source$subject, "") ==
                                           "Add a doubling helper")]]
  tagged <- find(ag_mine_tasks(repo, "mine", prefix = "m"))
  expect_identical(tagged$tags, "unstated_names")
  expect_false(grepl("twice", tagged$prompt, fixed = TRUE))
  stated <- find(ag_mine_tasks(repo, "mine", prefix = "m", interface = "state"))
  expect_null(stated$tags)
  expect_match(stated$prompt, "use them exactly: the function `twice()`.", fixed = TRUE)
  plain <- find(ag_mine_tasks(repo, "mine", prefix = "m", interface = "none"))
  expect_null(plain$tags)
  # A task whose names the message states, or that adds none, is not tagged.
  other <- ag_mine_tasks(repo, "mine", prefix = "m")$specs
  expect_true(all(vapply(other, function(s) is.null(s$tags) ||
                           identical(s$source$subject, "Add a doubling helper"), TRUE)))
})

test_that("a repository with Windows line endings is mined, and its tasks can be checked", {
  skip_if_no_agent()
  skip_if(!nzchar(Sys.which("R")), "R is not on the PATH")
  repo <- mine_fixture(eol = "\r\n")
  set <- ag_mine_tasks(repo, "mine", prefix = "m")
  subjects <- vapply(set$specs, function(s) s$source$subject, "")
  fix <- set$specs[[match("Make f add one (#12)", subjects)]]
  # The change keeps its carriage returns; without them it does not apply.
  expect_match(fix$source$solution, "+f <- function(x) x + 1\r\n", fixed = TRUE)
  kept <- ag_task_set_verify(set, repo, sandbox = "copy", timeout = 300)
  ver <- attr(kept, "verification")
  expect_identical(ver$after[ver$id == fix$id], "passed")
  expect_true(ver$kept[ver$id == fix$id])
  # A name the tests use and the message leaves out is found there too.
  writeBin(charToRaw("f <- function(x) x + 1\r\ntwice <- function(x) 2 * x\r\n"),
           file.path(repo, "R/f.R"))
  writeBin(charToRaw("test_that('twice', expect_equal(twice(2), 4))\r\n"),
           file.path(repo, "tests/testthat/test-twice.R"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "commit", "--quiet", "--no-verify", "-m", "Add a doubling helper"))
  specs <- ag_mine_tasks(repo, "mine", prefix = "m")$specs
  subjects <- vapply(specs, function(s) s$source$subject, "")
  expect_identical(specs[[match("Add a doubling helper", subjects)]]$tags, "unstated_names")
})

test_that("each stored verification table marks as kept the tasks of its set", {
  dir <- test_path("..", "..", "dev", "agent-tasks")
  # dev/ is not in an installed package, where there is nothing to compare.
  tables <- list.files(dir, "-verification[.]csv$", full.names = TRUE)
  expect_identical(length(tables) > 0L, dir.exists(dir))
  for (f in tables) {
    ver <- utils::read.csv(f, encoding = "UTF-8")
    set <- jsonlite::read_json(sub("-verification[.]csv$", ".json", f))
    expect_setequal(ver$id[ver$kept], vapply(set$specs, function(s) s$id, ""))
  }
})
