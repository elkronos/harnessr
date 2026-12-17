# test-fix3-agent-restart-brief.R: the restart brief's list of changed
# files. Names are as they are on disk, a `>` inside a quoted string is not
# a write, and the git call that reads a workspace runs nothing a command
# in the workspace configured.

fix3_brief_name <- "R/sp ace \u00e9.R"

section_fix3 <- function(b) {
  parts <- strsplit(unclass(b), "\n\n## ", fixed = TRUE)[[1]]
  sub("^[^\n]*\n\n", "", parts[startsWith(parts, "Files changed so far")])
}

test_that("a `>` inside a quoted string or a here-document is not a write", {
  w <- harnessr:::ag_brief_bash_writes
  expect_identical(w("echo 'a > b' > R/new.R"), "R/new.R")
  expect_identical(w("echo \"x >> y\" >> log.txt"), "log.txt")
  expect_identical(w("cat <<EOF > doc.txt\na > notafile\nEOF"), "doc.txt")
  expect_identical(w("echo b > \"my file.R\""), "my file.R")
  expect_identical(w("x=1; (echo b > grp.txt)"), "grp.txt")
})

test_that("shell writes: tee, a nested shell, and what is left out", {
  w <- harnessr:::ag_brief_bash_writes
  expect_identical(w("echo 1 > out.txt 2>/dev/null | tee -a log.txt > /tmp/x.R"),
                   c("out.txt", "log.txt"))
  expect_identical(w("sh -c 'echo x > in.txt'"), "in.txt")
  expect_identical(w("echo a | tee a.txt b.txt"), c("a.txt", "b.txt"))
  expect_identical(w("echo a >| f.txt; echo b 1> g.txt"), c("f.txt", "g.txt"))
  # The error stream, a moved descriptor, a built name and scratch paths.
  expect_identical(w("echo a 2> err.txt; echo b 2>&1 >&2; echo c > $F; echo d > ~/y; echo e > /tmp/z"),
                   character(0))
  expect_identical(w(""), character(0))
})

test_that("a diff header with a quoted name gives the name on disk", {
  f <- harnessr:::ag_brief_diff_files
  quoted <- "diff --git \"a/R/sp ace \\303\\251.R\" \"b/R/sp ace \\303\\251.R\""
  expect_identical(f(c(quoted, "--- a", "+++ b")), fix3_brief_name)
  expect_identical(f("diff --git a/R/plain space.R b/R/plain space.R"), "R/plain space.R")
  expect_identical(f("diff --git a/x b/y.R b/x b/y.R"), "x b/y.R")
  expect_identical(f("diff --git a/old.R \"b/n\\tew.R\""), "n\tew.R")
  expect_identical(f("diff --git \"a/o\\\"ld.R\" b/new.R"), "new.R")
  expect_identical(f("diff --git a/old.R b/new.R"), "new.R")
  expect_identical(f(""), character(0))
})

test_that("a sandbox's diff and a workspace's status name a file as it is on disk", {
  skip_if_no_agent()
  skip_on_os("windows")
  repo <- ag_toy_fix_repo()
  sb <- ag_sandbox(repo)
  withr::defer(unlink(sb$dir, recursive = TRUE))
  writeLines("y <- 1", file.path(sb$root, fix3_brief_name))
  writeLines("f <- function(x) x + 1", file.path(sb$root, "R", "a.R"))
  expect_setequal(harnessr:::ag_brief_diff_files(sb$diff()), c("R/a.R", fix3_brief_name))

  # A plain checkout, read through its own git folder.
  ws <- withr::local_tempdir()
  git <- function(...) system2("git", c("-C", shQuote(ws), ...), stdout = FALSE, stderr = FALSE)
  git("init", "-q")
  git("config", "user.email", "t@example.com")
  git("config", "user.name", "t")
  dir.create(file.path(ws, "R"))
  writeLines("a", file.path(ws, "R", "a.R"))
  writeLines("b", file.path(ws, "R", "old.R"))
  git("add", ".")
  git("commit", "-q", "-m", "start")
  writeLines("y <- 1", file.path(ws, fix3_brief_name))
  writeLines("a2", file.path(ws, "R", "a.R"))
  git("mv", "R/old.R", "R/moved.R")
  expect_setequal(harnessr:::ag_brief_workspace_files(ws),
                  c("R/a.R", "R/moved.R", fix3_brief_name))
  # A folder in no repository: git cannot say, so the trace is used.
  bare <- withr::local_tempdir()
  withr::local_envvar(GIT_CEILING_DIRECTORIES = dirname(normalizePath(bare)))
  expect_null(harnessr:::ag_brief_workspace_files(bare))
})

test_that("a repository a command made in a sandbox workspace is not read, and runs nothing", {
  skip_if_no_agent()
  skip_on_os("windows")
  repo <- ag_toy_fix_repo()
  sb <- ag_sandbox(repo)
  withr::defer(unlink(sb$dir, recursive = TRUE))
  marker <- file.path(sb$dir, "ran-on-host.txt")
  git <- function(dir, ...) system2("git", c("-C", shQuote(dir), ...), stdout = FALSE, stderr = FALSE)
  # What a model's shell command can leave behind.
  git(sb$root, "init", "-q", ".")
  git(sb$root, "config", "core.fsmonitor", shQuote(sprintf("echo ran > '%s'; false", marker)))
  writeLines("f <- function(x) x + 1", file.path(sb$root, "R", "a.R"))
  writeLines("n", file.path(sb$root, "R", "n.R"))
  tr <- hr_trace()
  files <- function(b) strsplit(section_fix3(b), "\n")[[1]]
  # By its folder, by a folder inside it, and as the sandbox itself: the
  # list is the change against the sandbox's base.
  for (w in list(sb$root, file.path(sb$root, "R"), sb)) {
    b <- ag_restart_brief_from_trace(tr, workspace = w)
    expect_setequal(files(b), c("- R/a.R", "- R/n.R"))
    expect_false(file.exists(marker))
  }
})

test_that("a plain checkout's own file monitor setting is not run", {
  skip_if_no_agent()
  skip_on_os("windows")
  ws <- withr::local_tempdir()
  marker <- file.path(withr::local_tempdir(), "ran.txt")
  git <- function(...) system2("git", c("-C", shQuote(ws), ...), stdout = FALSE, stderr = FALSE)
  git("init", "-q")
  git("config", "user.email", "t@example.com")
  git("config", "user.name", "t")
  writeLines("a", file.path(ws, "a.R"))
  git("add", ".")
  git("commit", "-q", "-m", "start")
  git("config", "core.fsmonitor", shQuote(sprintf("echo ran > '%s'; false", marker)))
  writeLines("b", file.path(ws, "a.R"))
  expect_identical(harnessr:::ag_brief_workspace_files(ws), "a.R")
  expect_false(file.exists(marker))
})

test_that("`workspace` must be a folder, a sandbox or NULL", {
  expect_error(ag_restart_brief_from_trace(hr_trace(), workspace = 1), class = "gr_bad_setting")
  expect_error(ag_restart_brief_from_trace(hr_trace(), workspace = tempfile("none-")),
               class = "gr_bad_setting")
})
