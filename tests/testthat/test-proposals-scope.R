# test-proposals-scope.R: draft patches are written to the drafts folder
# only, and tool drafts need the setting and their tests.

draft_repo <- function() {
  repo <- tempfile("repo-")
  dir.create(file.path(repo, "R"), recursive = TRUE)
  # The same bytes everywhere: writeLines() ends lines the Windows way there.
  writeBin(charToRaw("f <- function(x) x + 1\n"), file.path(repo, "R", "a.R"))
  writeBin(charToRaw("# Toy\n"), file.path(repo, "README.md"))
  repo
}
tree <- function(dir) {
  f <- list.files(dir, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  stats::setNames(tools::md5sum(f), f)
}

test_that("a draft is a patch in the drafts folder, and the repository is untouched", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- draft_repo()
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  before <- tree(repo)
  path <- hr_draft_patch(list("R/a.R" = "f <- function(x) x + 2\n",
                              "R/b.R" = "g <- function() 1\n", "README.md" = NULL),
                         repo, drafts, "add-two", why = "f should add two.")
  expect_identical(tree(repo), before)
  expect_setequal(list.files(drafts), c("add-two.patch", "add-two.json"))
  patch <- readLines(path)
  expect_true("--- a/R/a.R" %in% patch)
  expect_true("+++ b/R/a.R" %in% patch)
  expect_true("+f <- function(x) x + 2" %in% patch)
  expect_true("--- /dev/null" %in% patch)
  expect_true("+++ b/R/b.R" %in% patch)
  expect_true("+++ /dev/null" %in% patch)
  rec <- jsonlite::read_json(file.path(drafts, "add-two.json"))
  expect_identical(rec$kind, "code")
  # The patch applies to the repository as it is.
  copy <- tempfile("copy-")
  dir.create(copy)
  file.copy(list.files(repo, full.names = TRUE), copy, recursive = TRUE)
  res <- system2("git", c("-C", shQuote(copy), "apply", "--check", shQuote(normalizePath(path))),
                 stdout = TRUE, stderr = TRUE)
  expect_null(attr(res, "status"))
  unlink(copy, recursive = TRUE)
})

test_that("tool drafts need the setting and a test, and paths stay inside", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- draft_repo()
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  tool <- list("R/tool.R" = "my_tool <- function(args) 'ok'\n")
  expect_error(hr_draft_patch(tool, repo, drafts, "t", "A tool.", kind = "tool"),
               "improve.propose_tools", class = "gr_bad_setting")
  expect_error(hr_draft_patch(tool, repo, drafts, "t", "A tool.", kind = "tool", allow_tools = TRUE),
               "test file", class = "gr_bad_setting")
  with_test <- c(tool, list("tests/testthat/test-tool.R" = "test_that('x', expect_true(TRUE))\n"))
  hr_draft_patch(with_test, repo, drafts, "t", "A tool.", kind = "tool", allow_tools = TRUE)
  expect_true(file.exists(file.path(drafts, "t.patch")))
  expect_error(hr_draft_patch(list("../x.R" = "1"), repo, drafts, "u", "x"), class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("/etc/x" = "1"), repo, drafts, "u", "x"), class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R/a.R" = "f <- function(x) x + 1\n"), repo, drafts, "same", "x"),
               "same", class = "gr_bad_setting")
  expect_false(file.exists(file.path(repo, "R", "tool.R")))
})

test_that("the run configuration carries the self-improvement settings, off by default", {
  cfg <- hr_config()
  expect_identical(cfg$values[["improve.mode"]], "off")
  expect_false(cfg$values[["improve.propose_tools"]])
  expect_error(hr_config(improve.mode = "apply"))
})
