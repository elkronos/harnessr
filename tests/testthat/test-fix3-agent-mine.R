# test-fix3-agent-mine.R: a mined task is kept only when its hidden tests
# were shown to fail before the change; mined hidden files are the commit's
# bytes; the test filter matches a file name with any character; and the
# error for "no task kept" carries the reasons.

# A sandbox whose test runs return the given results in turn. No container,
# no process: only the verifier's own logic runs.
fix3_mine_fake_sandbox <- function(results) {
  n <- 0L
  function(repo, ref = "HEAD", kind = "copy", ...) {
    list(root = tempdir(), dispose = function() NULL, files = function() character(0),
         remove = function(p) NULL, exists = function(p) FALSE, read = function(p) "",
         write = function(p, x) NULL, track = function(x) x,
         exec = function(argv, timeout = 300, parse = "exit") {
           n <<- n + 1L
           results[[min(n, length(results))]]
         })
  }
}

fix3_mine_set <- function() {
  ag_task_set(list(list(id = "t1", prompt = "fix", test = c("Rscript", "-e", "1"), ref = "HEAD",
                        hidden = list("tests/testthat/test-a.R" = "x"), repo = TRUE,
                        source = list(solution = "diff --git a/R/a.R b/R/a.R\n"))), "s")
}

fix3_mine_pass <- list(status = "passed", exit = 0L, stdout = "", stderr = "",
                       counts = list(fail = 0L, warn = 0L, skip = 0L, pass = 3L))

test_that("a before-run that says nothing about the code does not keep a task", {
  silent <- list(
    "timed out" = list(status = "timeout", exit = 124L, stdout = "", stderr = ""),
    "out of memory" = list(status = "error", exit = 137L, stdout = "", stderr = "", oom = TRUE),
    "no expectations" = list(status = "passed", exit = 0L, stdout = "", stderr = "",
                             counts = list(fail = 0L, warn = 0L, skip = 4L, pass = 0L)),
    "status 'error'" = list(status = "error", exit = NA_integer_, stdout = "", stderr = ""))
  for (nm in names(silent)) {
    local_mocked_bindings(ag_sandbox = fix3_mine_fake_sandbox(list(silent[[nm]], fix3_mine_pass)),
                          ag_git = function(...) character(0))
    err <- tryCatch(ag_task_set_verify(fix3_mine_set(), ".", sandbox = "copy", progress = FALSE),
                    error = function(e) e)
    expect_s3_class(err, "ag_no_tasks")
    # The error carries the table, so the reason is not lost.
    ver <- err$verification
    expect_identical(names(ver), c("id", "before", "after", "kept", "seconds", "reason"))
    expect_identical(ver$before, "error", info = nm)
    expect_identical(ver$after, "not run", info = nm)
    expect_false(ver$kept, info = nm)
    expect_match(ver$reason, "could not run before the change", fixed = TRUE, info = nm)
    expect_match(ver$reason, nm, fixed = TRUE, info = nm)
    expect_named(err$test_seconds, "t1")
  }
})

test_that("a before-run that ended by itself with an error still counts as failing", {
  # A test file that stops while loading: the run fails with no counts.
  crashed <- list(status = "failed", exit = 1L, stdout = "", stderr = "Error in f(): no f")
  failed <- list(status = "failed", exit = 1L, stdout = "", stderr = "",
                 counts = list(fail = 1L, warn = 0L, skip = 0L, pass = 2L))
  for (first in list(list("error", crashed), list("failed", failed))) {
    local_mocked_bindings(ag_sandbox = fix3_mine_fake_sandbox(list(first[[2]], fix3_mine_pass)),
                          ag_git = function(...) character(0))
    kept <- ag_task_set_verify(fix3_mine_set(), ".", sandbox = "copy", progress = FALSE)
    ver <- attr(kept, "verification")
    expect_identical(ver$before, first[[1]])
    expect_identical(ver$after, "passed")
    expect_true(ver$kept)
    expect_true(is.na(ver$reason))
  }
  silent <- harnessr:::ag_verify_silent
  expect_true(is.na(silent(crashed)))
  expect_identical(silent(list(status = "timeout")), "the run timed out")
  expect_identical(silent(list(status = "failed", oom = TRUE)), "the run ran out of memory")
  expect_identical(silent(list()), "the run ended with status 'unknown'")
})

test_that("a mined hidden file is the commit's bytes, final newline and line endings too", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "DESCRIPTION" = "Package: toy\nVersion: 0.1\n",
    "R/a.R" = "f <- function(x) x\n",
    "tests/testthat/fixtures/gold.txt" = "one\n"))
  put <- function(path, text) {
    p <- file.path(repo, path)
    dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    writeBin(charToRaw(enc2utf8(text)), p)
  }
  commit <- function(msg) {
    harnessr:::ag_git(c("-C", repo, "add", "-A"))
    harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "--quiet",
                        "--no-verify", "-m", msg))
  }
  test_text <- "test_that('f', expect_equal(file.size(test_path('fixtures', 'gold.txt')), 4))\n"
  put("R/a.R", "f <- function(x) x + 1\n")
  put("tests/testthat/fixtures/gold.txt", "two\n")
  put("tests/testthat/fixtures/crlf.txt", "a\r\nb")
  put("tests/testthat/test-a.R", paste0(test_text, "# reads crlf.txt too\n"))
  commit("Make f add one")
  set <- ag_mine_tasks(repo, "mined", interface = "none")
  h <- set$specs[[1]]$hidden
  expect_identical(h[["tests/testthat/fixtures/gold.txt"]], "two\n")
  expect_identical(h[["tests/testthat/fixtures/crlf.txt"]], "a\r\nb")
  expect_identical(h[["tests/testthat/test-a.R"]], paste0(test_text, "# reads crlf.txt too\n"))
  # A hidden file the tests use that is not text (a nul byte) cannot be kept
  # in a task set: the commit is passed over. One they do not use is left out.
  writeBin(as.raw(c(1, 0, 2)), file.path(repo, "tests/testthat/fixtures/blob.bin"))
  put("R/a.R", "f <- function(x) x + 2\n")
  put("tests/testthat/test-a.R", "test_that('f', expect_equal(f(1), 3))\n")
  commit("Unused blob")
  subjects <- function() {
    vapply(ag_mine_tasks(repo, "mined", interface = "none")$specs, function(s) s$source$subject, "")
  }
  set <- ag_mine_tasks(repo, "mined", interface = "none")
  expect_true("Unused blob" %in% subjects())
  expect_identical(names(set$specs[[1]]$hidden), "tests/testthat/test-a.R")
  writeBin(as.raw(c(3, 0, 4)), file.path(repo, "tests/testthat/fixtures/blob.bin"))
  put("R/a.R", "f <- function(x) x + 3\n")
  put("tests/testthat/test-a.R", "test_that('f', expect_true(file.exists(test_path('blob.bin'))))\n")
  commit("Used blob")
  expect_false("Used blob" %in% subjects())
})

test_that("the test filter matches a test file whose name has pattern characters", {
  stems <- c("a+b", "a.b", "x(1)", "p|q", "s[1]", "c{2}", "w*?", "plain-name_1")
  cmd <- harnessr:::ag_mine_test_command(paste0("tests/testthat/test-", stems, ".R"))
  expect_identical(cmd[1:2], c("sh", "-c"))
  expect_match(harnessr:::ag_mine_test_command("tests/testthat/test-a+b.R")[3],
               "filter = '^(a[+]b)$'", fixed = TRUE)
  expect_match(harnessr:::ag_mine_test_command("tests/testthat/test-f.R")[3],
               "filter = '^(f)$'", fixed = TRUE)
  skip_on_cran()
  skip_on_os("windows")
  skip_if(!nzchar(Sys.which("sh")) || !nzchar(Sys.which("Rscript")), "sh or Rscript is missing")
  # The filter as the command carries it, read back through the shell and R:
  # it must arrive as a pattern that matches each stem and nothing near it.
  filter <- regmatches(cmd[3], regexpr("filter = '.*', package", cmd[3]))
  filter <- sub("^filter = ", "", sub(", package$", "", filter))
  out <- system2("sh", c("-c", shQuote(paste0("Rscript -e \"cat(", filter, ")\""))),
                 stdout = TRUE, stderr = TRUE)
  expect_null(attr(out, "status"))
  pattern <- paste(out, collapse = "\n")
  expect_true(all(grepl(pattern, stems)))
  expect_false(any(grepl(pattern, c("ab", "aab", "aXb", "x1", "p", "s1", "cc", "w", "plain-name_12",
                                    "a+bb"))))
  # A name that could end the command's quoted text is never put in one.
  ok <- harnessr:::ag_mine_name_ok
  bad <- paste0("tests/testthat/test-", c("m^n", "it's", "d$e", "b`c", "q\"r", "u\\v"), ".R")
  expect_identical(ok(bad), rep(FALSE, 6L))
  expect_true(all(ok(paste0("tests/testthat/test-", stems, ".R"))))
})

test_that("a commit whose test file name the command cannot carry is passed over", {
  skip_if_no_agent()
  skip_on_os("windows")
  repo <- harnessr:::ag_toy_repo(list(
    "DESCRIPTION" = "Package: toy\nVersion: 0.1\n", "R/a.R" = "f <- function(x) x\n"))
  step <- function(r_text, test_file, msg) {
    dir.create(file.path(repo, "tests/testthat"), recursive = TRUE, showWarnings = FALSE)
    writeLines(r_text, file.path(repo, "R/a.R"))
    writeLines("test_that('f', expect_equal(f(1), 2))", file.path(repo, "tests/testthat", test_file))
    harnessr:::ag_git(c("-C", repo, "add", "-A"))
    harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "--quiet",
                        "--no-verify", "-m", msg))
  }
  step("f <- function(x) x + 1", "test-a+b.R", "Plus name")
  step("f <- function(x) 1 + x", "test-it's`id`.R", "Quote name")
  set <- ag_mine_tasks(repo, "mined", interface = "none")
  expect_identical(vapply(set$specs, function(s) s$source$subject, ""), "Plus name")
  expect_match(set$specs[[1]]$test[3], "filter = '^(a[+]b)$'", fixed = TRUE)
})

test_that("a before-run that could not start says what it printed", {
  broken <- list(status = "error", exit = 127L, stdout = "",
                 stderr = "\n\nsh: line 1: R: command not found\n")
  local_mocked_bindings(ag_sandbox = fix3_mine_fake_sandbox(list(broken, fix3_mine_pass)),
                        ag_git = function(...) character(0))
  err <- tryCatch(ag_task_set_verify(fix3_mine_set(), ".", sandbox = "copy", progress = FALSE),
                  error = function(e) e)
  expect_s3_class(err, "ag_no_tasks")
  expect_match(err$verification$reason, "Its last output: sh: line 1: R: command not found",
               fixed = TRUE)
  # The message names each dropped task and why.
  expect_match(conditionMessage(err), "t1: The hidden tests could not run", fixed = TRUE)
  # Long output is cut to one short line.
  long <- broken
  long$stderr <- paste(rep("x", 2000), collapse = "")
  local_mocked_bindings(ag_sandbox = fix3_mine_fake_sandbox(list(long, fix3_mine_pass)))
  err <- tryCatch(ag_task_set_verify(fix3_mine_set(), ".", sandbox = "copy", progress = FALSE),
                  error = function(e) e)
  expect_lte(nchar(sub(".*Its last output: ", "", err$verification$reason)), 300L)
})

test_that("a patch is applied and read where the temporary folder is inside a repository", {
  skip_if_not(nzchar(Sys.which("git")), "git is not installed")
  outer <- withr::local_tempdir()
  harnessr:::ag_git(c("-C", outer, "init", "--quiet"))
  dir.create(file.path(outer, "tmp"))
  script <- withr::local_tempfile(fileext = ".R")
  # tempdir() is set when R starts, so another R is asked.
  writeLines(c(
    "ns <- asNamespace('harnessr')",
    "load <- ns$ag_toy_helper()",
    "repo <- ns$ag_toy_repo(list('R/a.R' = 'f <- function(x) x + 0\\n', 'tests/testthat/helper-load.R' = load))",
    "patch <- paste0('diff --git a/R/a.R b/R/a.R\\n--- a/R/a.R\\n+++ b/R/a.R\\n@@ -1 +1,2 @@\\n',",
    "                '-f <- function(x) x + 0\\n+f <- function(x) x + 1\\n+g <- function(x) x\\n')",
    "test <- 'test_that(\"f\", expect_equal(g(f(1)), 2))\\n'",
    "s <- list(ref = 'HEAD', hidden = list('tests/testthat/test-b.R' = test), source = list(solution = patch),",
    "          test = c(file.path(R.home('bin'), 'Rscript'), '-e', 'testthat::test_dir(\"tests/testthat\")'))",
    "cat('FILES', ns$ag_swarm_files(patch), '\\n')",
    "mode <- 'diff --git a/x.sh b/x.sh\\nold mode 100644\\nnew mode 100755\\n'",
    "cat('MODE', ns$ag_swarm_files(mode), '\\n')",
    "cat('NAMES', ns$ag_task_interface(s, repo)$fns, '\\n')",
    "got <- ns$ag_verify_one(s, repo, 'copy', 120)",
    "cat('VERIFIED', got$before, got$after, '\\n')",
    "s$source$solution <- gsub('x [+] 0', 'x + 7', patch)",
    "cat('OTHER', ns$ag_verify_one(s, repo, 'copy', 120)$after, '\\n')"), script)
  withr::local_envvar(TMPDIR = file.path(outer, "tmp"), R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE))
  expect_match(out, "^FILES R/a.R $", all = FALSE)
  expect_match(out, "^MODE x.sh $", all = FALSE)
  expect_match(out, "^NAMES g $", all = FALSE)
  expect_match(out, "^VERIFIED (failed|error) passed $", all = FALSE)
  expect_match(out, "^OTHER solution does not apply $", all = FALSE)
})
