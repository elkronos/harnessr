# Extracted from test-proposals-scope.R:42

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "harnessr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
draft_repo <- function() {
  repo <- tempfile("repo-")
  dir.create(file.path(repo, "R"), recursive = TRUE)
  writeLines("f <- function(x) x + 1", file.path(repo, "R", "a.R"))
  writeLines("# Toy", file.path(repo, "README.md"))
  repo
}
tree <- function(dir) {
  f <- list.files(dir, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  stats::setNames(tools::md5sum(f), f)
}

# test -------------------------------------------------------------------------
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
copy <- tempfile("copy-")
dir.create(copy)
file.copy(list.files(repo, full.names = TRUE), copy, recursive = TRUE)
res <- system2("git", c("-C", shQuote(copy), "apply", "--check", shQuote(normalizePath(path))),
                 stdout = TRUE, stderr = TRUE)
expect_null(attr(res, "status"))
