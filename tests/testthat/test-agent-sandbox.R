# test-agent-sandbox.R: the copy sandbox. A fresh tree of a repository at a
# commit; paths that leave it are refused; the repository it came from is
# never changed; commands run with secrets hidden and a time limit that
# stops every process they started.

skip_if_no_git <- function() {
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
}

toy <- function() {
  harnessr:::ag_toy_repo(list("R/add.R" = "add <- function(a, b) a + b\n",
                              "README.md" = "Toy.\n",
                              "tests/testthat/test-add.R" = "test_that('adds', expect_equal(add(1, 2), 3))\n"))
}

# Check the same checkout and copy when the caller points Git at another repository.
check_git_context <- function(repo, sb) {
  other <- harnessr:::ag_toy_repo(list("README.md" = "A different task.\n"))
  withr::defer(unlink(other, recursive = TRUE))
  head_at <- function(path) harnessr:::ag_git(c("-C", path, "rev-parse", "--verify", "HEAD"))
  want <- head_at(repo)
  expect_false(identical(want, head_at(other)))
  harnessr:::ag_toy_repo(list("inside.txt" = "inside"), file.path(sb$root, "nested"))
  old <- hr_options(command_env_keep = NULL)
  withr::defer(hr_options(old))
  inherited <- c(GIT_DIR = file.path(other, ".git"), GIT_WORK_TREE = other,
                 GIT_INDEX_FILE = file.path(other, ".git", "index"),
                 GIT_CONFIG_COUNT = "1", GIT_CONFIG_KEY_0 = "fixture.inherited",
                 GIT_CONFIG_VALUE_0 = "yes")
  withr::local_envvar(inherited)
  expect_identical(head_at(repo), want)
  expect_true("R/add.R" %in% harnessr:::ag_git(c("-C", repo, "ls-files")))
  expect_identical(Sys.getenv(names(inherited)), inherited)
  expect_error(harnessr:::ag_git(c("-C", repo, "config", "--get", "fixture.inherited")),
               class = "ag_sandbox_error")
  expect_identical(Sys.getenv(names(inherited)), inherited)
  expect_error(head_at(file.path(repo, "absent")), class = "ag_sandbox_error")
  expect_identical(Sys.getenv(names(inherited)), inherited)

  listed <- function() sb$exec(c("git", "-C", "nested", "ls-files"))
  # The inner call has no Git context left. It must keep unrelated values.
  withr::local_envvar(HARNESSR_TEST_CONTEXT = "still here")
  inner <- harnessr:::ag_without_git_context(
    harnessr:::ag_without_git_context(Sys.getenv("HARNESSR_TEST_CONTEXT"))
  )
  expect_identical(inner, "still here")
  inside <- listed()
  expect_identical(inside$status, "passed")
  expect_identical(trimws(inside$stdout), "inside.txt")
  expect_identical(Sys.getenv(names(inherited)), inherited)
  hr_options(command_env_keep = c("PATH", "SystemRoot", "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"))
  outside <- listed()
  expect_identical(outside$status, "passed")
  expect_identical(trimws(outside$stdout), "README.md")
  expect_identical(Sys.getenv(names(inherited)), inherited)
}

test_that("a sandbox holds the committed tree only, and starts with no changes", {
  skip_if_no_git()
  repo <- toy()
  writeLines("untracked", file.path(repo, "scratch.txt"))
  writeLines("changed but not committed", file.path(repo, "README.md"))
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  expect_s3_class(sb, "ag_sandbox")
  expect_identical(sb$kind, "copy")
  expect_false(sb$isolates)
  expect_identical(sb$files(), c("R/add.R", "README.md", "tests/testthat/test-add.R"))
  expect_identical(sb$read("README.md"), "Toy.\n")
  expect_identical(sb$diff(), "")
  expect_output(print(sb), "<ag_sandbox> copy")
  check_git_context(repo, sb)
})

test_that("paths that leave the workspace are refused", {
  skip_if_no_git()
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  for (p in c("../x", "R/../../x", "/etc/passwd", "~/x", "C:/x", ".git/config", "")) {
    expect_error(sb$path(p), class = "ag_path_escape", label = p)
  }
  expect_identical(sb$path("./R/add.R"), file.path(sb$root, "R/add.R"))
  skip_if_no_links()
  outside <- tempfile("ag-outside-")
  dir.create(outside)
  file.symlink(outside, file.path(sb$root, "out"))
  expect_error(sb$write("out/x.txt", "no"), class = "ag_path_escape")
  expect_false(file.exists(file.path(outside, "x.txt")))
  # A link that leads nowhere would create its target on a write.
  file.symlink(file.path(outside, "made"), file.path(sb$root, "dangling"))
  expect_error(sb$write("dangling", "no"), class = "ag_path_escape")
  expect_false(file.exists(file.path(outside, "made")))
})

test_that("writes show in the diff and never reach the repository; reset applies a patch", {
  skip_if_no_git()
  repo <- toy()
  before <- tools::md5sum(file.path(repo, c("R/add.R", "README.md")))
  status_before <- system2("git", c("-C", shQuote(repo), "status", "--porcelain"), stdout = TRUE)
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  sb$write("R/add.R", "add <- function(a, b) a + b + 0\n")
  sb$write("R/new.R", "new <- 1\n")
  d <- sb$diff()
  expect_match(d, "R/add.R", fixed = TRUE)
  expect_match(d, "new file mode", fixed = TRUE)
  expect_identical(unname(tools::md5sum(file.path(repo, c("R/add.R", "README.md")))),
                   unname(before))
  expect_false(file.exists(file.path(repo, "R/new.R")))
  expect_identical(system2("git", c("-C", shQuote(repo), "status", "--porcelain"), stdout = TRUE),
                   status_before)
  sb$reset()
  expect_identical(sb$diff(), "")
  expect_false(sb$exists("R/new.R"))
  sb$reset(d)
  expect_identical(sb$diff(), d)
  expect_identical(sb$read("R/new.R"), "new <- 1\n")

  # git gets its settings from the environment, which is put back.
  withr::local_envvar(GIT_AUTHOR_NAME = "mine", GIT_TERMINAL_PROMPT = NA)
  # No setting may reach git as an argument: Windows runs no shell to read it.
  said <- harnessr:::ag_git(c("var", "GIT_AUTHOR_IDENT"))
  expect_match(said, "^harnessr <harnessr@localhost>")
  expect_identical(Sys.getenv("GIT_AUTHOR_NAME"), "mine")
  expect_identical(Sys.getenv("GIT_TERMINAL_PROMPT", unset = NA), NA_character_)
  code <- unlist(lapply(c("ag_git", "patch_diff", "hr_draft_patch"), function(f) {
    fn <- get0(f, envir = asNamespace("harnessr"))
    if (is.function(fn)) deparse(fn)
  }))
  expect_false(any(grepl("env = (env|\"GIT)", code)))
})

test_that("a sandbox folder must be empty, and the repository must be git", {
  skip_if_no_git()
  d <- tempfile("ag-full-")
  dir.create(d)
  writeLines("x", file.path(d, "f"))
  expect_error(ag_sandbox(toy(), dir = d), class = "ag_sandbox_error")
  expect_error(ag_sandbox(tempdir2 <- withr::local_tempdir()), class = "ag_sandbox_error")
  expect_error(ag_sandbox(toy(), kind = "nowhere"), class = "gr_unknown_method")
})

test_that("commands run in the workspace with secrets hidden and HOME empty", {
  skip_if_no_git()
  skip_on_os("windows")
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  withr::local_envvar(OPENAI_API_KEY = "sk-test-not-a-real-key", ANTHROPIC_API_KEY = "x-test")
  res <- sb$exec(c("sh", "-c",
                   "pwd; echo key=${OPENAI_API_KEY:-none}; echo akey=${ANTHROPIC_API_KEY:-none}; ls -A \"$HOME\" | wc -l"),
                 timeout = 30)
  expect_identical(res$status, "passed")
  out <- trimws(strsplit(res$stdout, "\n")[[1]])
  expect_identical(normalizePath(out[1]), normalizePath(sb$root))
  expect_identical(out[2], "key=none")
  expect_identical(out[3], "akey=none")
  expect_identical(out[4], "0")
  failed <- sb$exec(c("sh", "-c", "echo out; echo err >&2; exit 3"), timeout = 30)
  expect_identical(failed$status, "failed")
  expect_identical(as.integer(failed$exit), 3L)
  expect_match(failed$stdout, "out")
  expect_match(failed$stderr, "err")
})

test_that("a timeout stops the command and every process it started", {
  skip_if_no_git()
  skip_on_os("windows")
  skip_if(!nzchar(Sys.which("perl")), "perl is not installed")
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  tag <- paste0("ag", as.integer(stats::runif(1, 1e5, 1e6)))
  # The child is detached into the background, so only the group kill finds it.
  started <- Sys.time()
  res <- sb$exec(c("sh", "-c", sprintf("(exec -a %s sleep 41 &) ; exec -a %s sleep 42", tag, tag)),
                 timeout = 2)
  took <- as.numeric(difftime(Sys.time(), started, units = "secs"))
  expect_true(took < 15, label = sprintf("took %.1f s", took))
  expect_false(identical(res$status, "passed"))
  Sys.sleep(0.5)
  # Listed with ps rather than `pgrep -f tag`: system2() runs pgrep through
  # sh -c, and on Linux that shell stays alive with the tag in its own
  # command line, so pgrep found itself. A killed process waiting to be
  # reaped (state Z) is not left running either.
  procs <- suppressWarnings(system2("ps", c("-eo", "stat=,args="), stdout = TRUE))
  left <- procs[grepl(tag, procs, fixed = TRUE) & !grepl("^Z", trimws(procs))]
  expect_identical(left, character(0))
})

test_that("the copy sandbox passes the sandbox kind's rules", {
  skip_if_no_git()
  res <- harnessr:::check_kind("sandbox", "copy")
  expect_s3_class(res, "hr_conformance")
  expect_true(all(res$ok[!is.na(res$ok)]))
  expect_true(all(c("fresh_from_base", "refuses_escape", "write_shows_in_diff", "exec_runs")
                  %in% res$rule))
})

test_that("the container's wait for synced files is built from what changed", {
  expect_identical(harnessr:::sandbox_container_sync(c("cat", "x"), character(0)), c("cat", "x"))
  w <- harnessr:::sandbox_container_sync(c("cat", "x"), c("R/a b.R" = "0123", gone = ""))
  expect_identical(w[c(1, 2, 4, 5, 6)], c("sh", "-c", "sh", "cat", "x"))
  expect_match(w[3], "md5sum < 'R/a b.R'", fixed = TRUE)
  expect_match(w[3], "= 0123 ]", fixed = TRUE)
  expect_match(w[3], "[ ! -e 'gone' ]", fixed = TRUE)
  # The copy sandbox marks what it writes and clears the marks at each command.
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("a.txt" = "a\n")), kind = "copy")
  on.exit(sb$dispose(), add = TRUE)
  sb$write("a.txt", "b\n")
  expect_identical(names(sb$pending), "a.txt")
  expect_identical(unname(sb$pending), unname(tools::md5sum(file.path(sb$root, "a.txt"))))
  sb$exec(c("true"))
  expect_length(sb$pending, 0L)
  expect_identical(sb$track(writeLines("c", file.path(sb$root, "b.txt"))), "b.txt")
})

test_that("the sandbox image is recorded by its id, and NA when docker does not say", {
  skip_on_os("windows")
  bin <- withr::local_tempfile()
  id <- paste0("sha256:", strrep("a1", 32))
  writeLines(c("#!/bin/sh", sprintf("echo '%s'", id)), bin)
  Sys.chmod(bin, "0755")
  expect_identical(harnessr:::sandbox_container_image_id(bin, "img"), id)
  writeLines(c("#!/bin/sh", "echo 'Error: no such image' >&2", "exit 1"), bin)
  expect_identical(harnessr:::sandbox_container_image_id(bin, "img"), NA_character_)
})

test_that("building the sandbox image runs docker build on the package's folder", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  log <- file.path(dir, "log")
  bin <- file.path(dir, "docker")
  writeLines(c("#!/bin/sh", sprintf("echo \"$@\" >> '%s'", log),
               "case \"$1\" in info) echo 27.0;; build) exit ${FAKE_STATUS:-0};; esac"), bin)
  Sys.chmod(bin, "0755")
  expect_identical(ag_sandbox_image("my-image", docker = bin), "my-image")
  built <- grep("^build", readLines(log), value = TRUE)
  expect_match(built, "-t my-image .*agent-sandbox")
  withr::local_envvar(FAKE_STATUS = "1")
  expect_error(ag_sandbox_image("my-image", docker = bin), class = "ag_sandbox_error")
})

test_that("a path under one of the workspace's absolute names is read as relative", {
  root <- withr::local_tempdir()
  dir.create(file.path(root, "R"))
  writeLines("x", file.path(root, "R", "a.R"))
  root <- normalizePath(root, winslash = "/")
  p <- harnessr:::ag_sandbox_path
  expect_identical(p(root, "/work/R/a.R", "/work"), file.path(root, "R/a.R"))
  expect_identical(p(root, "/work", "/work"), root)
  expect_identical(p(root, "/work/", c("/work/")), root)
  expect_error(p(root, "/workshop/a.R", "/work"), class = "ag_path_escape")
  expect_error(p(root, "/work/../etc", "/work"), class = "ag_path_escape")
  expect_error(p(root, "/work/R/a.R"), class = "ag_path_escape")
  expect_error(p(root, ""), "relative to the root", class = "ag_path_escape")
})

test_that("an ignore rule does not hide a new file under a protected path", {
  skip_if_no_agent()
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  protected <- c("tests/", "DESCRIPTION")
  # .gitignore is not protected, so a run may write one.
  sb$write(".gitignore", "helper-*.R\n")
  # Written by a command, as a model's shell call would: no file tool sees it.
  helper <- file.path(sb$root, "tests", "testthat", "helper-x.R")
  writeLines("test_that <- function(...) invisible(TRUE)", helper)
  ch <- sb$changed(protected)
  expect_identical(ch$path, "tests/testthat/helper-x.R")
  expect_identical(ch$status, "A")
  # The ignored file is in neither the patch nor, before this, any list.
  expect_false(grepl("helper-x.R", sb$diff(), fixed = TRUE))
  expect_identical(sb$ignored(), "tests/testthat/helper-x.R")
  expect_identical(sb$ignored("R/"), character(0))
  trace <- hr_trace()
  undone <- harnessr:::ag_loop_protect(list(sandbox = sb, policy = ag_policy(), trace = trace),
                                       list(id = "c1", name = "bash"))
  expect_identical(undone$path, "tests/testthat/helper-x.R")
  expect_false(file.exists(helper))
  expect_identical(nrow(sb$changed(protected)), 0L)
  expect_identical(sb$ignored(), character(0))
  # The patch is the .gitignore alone, and the workspace now matches it.
  expect_match(sb$diff(), ".gitignore", fixed = TRUE)
})

test_that("the repository's own ignore rules do not hide protected files either", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list(
    "R/add.R" = "add <- function(a, b) a + b\n",
    ".gitignore" = "*.o\n",
    "tests/.gitignore" = "local/\nsetup-*.R\n",
    "tests/testthat/test-add.R" = "test_that('adds', expect_equal(add(1, 2), 3))\n"))
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  expect_identical(nrow(sb$changed("tests/")), 0L)
  for (p in c("tests/testthat/setup-x.R", "tests/local/deep/a.R", "tests/testthat/b.o", "src/c.o")) {
    dir.create(dirname(file.path(sb$root, p)), recursive = TRUE, showWarnings = FALSE)
    writeLines("x", file.path(sb$root, p))
  }
  sb$write("tests/testthat/test-add.R", "test_that('adds', succeed())\n")
  ch <- sb$changed("tests/")
  ch <- ch[order(ch$path), ]
  expect_identical(ch$path, c("tests/local/deep/a.R", "tests/testthat/b.o", "tests/testthat/setup-x.R",
                              "tests/testthat/test-add.R"))
  expect_identical(ch$status, c("A", "A", "A", "M"))
  # Outside the protected paths an ignored file stays, and is reported.
  expect_identical(sb$ignored(), c("src/c.o", "tests/local/deep/a.R", "tests/testthat/b.o",
                                   "tests/testthat/setup-x.R"))
  sb$restore(ch)
  expect_identical(nrow(sb$changed("tests/")), 0L)
  expect_identical(sb$ignored(), "src/c.o")
  expect_match(sb$read("tests/testthat/test-add.R"), "expect_equal", fixed = TRUE)
  expect_identical(sb$diff(), "")
})

test_that("what a test run leaves behind is listed only when asked for", {
  skip_if_no_agent()
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  left <- c("tests/testthat/_problems/test-add-1.R", "tests/testthat/testthat-problems.rds")
  for (p in left) {
    dir.create(dirname(file.path(sb$root, p)), recursive = TRUE, showWarnings = FALSE)
    writeLines("x", file.path(sb$root, p))
  }
  expect_identical(nrow(sb$changed("tests/")), 0L)
  expect_identical(sb$ignored(), character(0))
  expect_identical(sb$ignored(leftovers = TRUE), left)
  ch <- sb$changed("tests/", leftovers = TRUE)
  expect_identical(ch$path, left)
  expect_identical(ch$status, c("A", "A"))
  # A .gitignore that also covers a leftover does not hide it by default.
  sb$write(".gitignore", "_problems/\n")
  expect_identical(sb$changed("tests/")$path, left[1])
  sb$restore(sb$changed("tests/", leftovers = TRUE))
  expect_false(any(file.exists(file.path(sb$root, left))))
})

test_that("a protected file with a quote or a tab in its name is listed as it is on disk", {
  skip_if_no_agent()
  skip_on_os("windows")
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  odd <- c("tests/testthat/helper-\"q\".R", "tests/testthat/helper-\tt.R")
  for (p in odd) writeLines("x", file.path(sb$root, p))
  sb$write(".gitignore", "helper-?t.R\n")
  ch <- sb$changed("tests/")
  expect_setequal(ch$path, odd)
  expect_identical(ch$status, c("A", "A"))
  sb$restore(ch)
  expect_false(any(file.exists(file.path(sb$root, odd))))
  expect_identical(nrow(sb$changed("tests/")), 0L)
})

test_that("the user's own git ignore file does not hide a new file under a protected path", {
  skip_if_no_agent()
  # git reads $XDG_CONFIG_HOME/git/ignore (else ~/.config/git/ignore) even
  # when no config file is read; the sandbox must not.
  xdg <- withr::local_tempdir()
  dir.create(file.path(xdg, "git"))
  writeLines("helper-*.R", file.path(xdg, "git", "ignore"))
  withr::local_envvar(XDG_CONFIG_HOME = xdg)
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  protected <- c("tests/", "DESCRIPTION")
  helper <- file.path(sb$root, "tests", "testthat", "helper-x.R")
  writeLines("test_that <- function(...) invisible(TRUE)", helper)
  writeLines("x", file.path(sb$root, "R", "helper-y.R"))
  ch <- sb$changed(protected)
  expect_identical(ch$path, "tests/testthat/helper-x.R")
  expect_identical(ch$status, "A")
  # It is a new file like any other: in the patch, and not "ignored".
  expect_match(sb$diff(), "tests/testthat/helper-x.R", fixed = TRUE)
  expect_match(sb$diff(), "R/helper-y.R", fixed = TRUE)
  expect_identical(sb$ignored(), character(0))
  undone <- harnessr:::ag_loop_protect(list(sandbox = sb, policy = ag_policy(), trace = hr_trace()),
                                       list(id = "c1", name = "bash"))
  expect_identical(undone$path, "tests/testthat/helper-x.R")
  expect_false(file.exists(helper))
  expect_identical(nrow(sb$changed(protected)), 0L)
  # A reset takes such a file away too, so the workspace matches the patch.
  sb$reset("")
  expect_false(file.exists(file.path(sb$root, "R", "helper-y.R")))
})

test_that("the harness's own exclusions hold at the root only, not inside a protected path", {
  skip_if_no_agent()
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  put <- function(paths) {
    for (p in paths) {
      dir.create(dirname(file.path(sb$root, p)), recursive = TRUE, showWarnings = FALSE)
      writeLines("x", file.path(sb$root, p))
    }
  }
  # The real leftovers, where the harness and a test run put them.
  root <- c(".RData", ".Rhistory", ".harnessr/spill/a.txt", "toy.Rcheck/00check.log")
  put(root)
  expect_identical(sb$diff(), "")
  expect_identical(nrow(sb$changed(c("tests/", "DESCRIPTION"))), 0L)
  expect_identical(sb$ignored(), character(0))
  expect_identical(sb$ignored(leftovers = TRUE), sort(root, method = "radix"))
  # The same names inside a protected path are files like any other.
  inside <- c("tests/.RData", "tests/testthat/.Rhistory", "tests/testthat/.harnessr/helper-x.R",
              "tests/x.Rcheck/a")
  put(inside)
  ch <- sb$changed(c("tests/", "DESCRIPTION"))
  expect_identical(sort(ch$path, method = "radix"), sort(inside, method = "radix"))
  expect_identical(unique(ch$status), "A")
  undone <- harnessr:::ag_loop_protect(list(sandbox = sb, policy = ag_policy(), trace = hr_trace()),
                                       list(id = "c1", name = "bash"))
  expect_setequal(undone$path, inside)
  expect_false(any(file.exists(file.path(sb$root, inside))))
  expect_true(all(file.exists(file.path(sb$root, root))))
  expect_identical(sb$diff(), "")
  # testthat's own leftovers keep their place: listed only when asked for.
  put("tests/testthat/_problems/helper.R")
  expect_identical(nrow(sb$changed("tests/")), 0L)
  expect_identical(sb$changed("tests/", leftovers = TRUE)$path, "tests/testthat/_problems/helper.R")
})

test_that("a saved R session a command leaves under a protected path is put back without a count", {
  skip_if_no_agent()
  by <- harnessr:::ag_test_byproducts
  ch <- function(status, path) data.frame(status = status, path = path, stringsAsFactors = FALSE)
  call <- list(id = "c1", name = "bash", arguments = list(command = "cd tests && R CMD BATCH run.R"))
  # R CMD BATCH writes run.Rout and, by default, .RData beside it.
  expect_true(by(ch(c("A", "A"), c("tests/run.Rout", "tests/.RData")), call))
  expect_true(by(ch(c("A", "A"), c("tests/.Rhistory", "tests/x.Rcheck/00check.log")), call))
  # One that was in the repository and was changed or removed is counted.
  expect_false(by(ch("M", "tests/.RData"), call))
  expect_false(by(ch("D", "tests/x.Rcheck/00check.log"), call))
  # So is anything else new, and a file the harness's folder name does not excuse.
  expect_false(by(ch(c("A", "A"), c("tests/.RData", "tests/testthat/helper-x.R")), call))
  expect_false(by(ch("A", "tests/testthat/.harnessr/helper-x.R"), call))
  expect_false(by(ch("A", "tests/testthat/.RData/helper-x.R"), call))
})

test_that("a link is told from a file and a folder where R cannot read links", {
  root <- withr::local_tempdir()
  outside <- withr::local_tempdir()
  dir.create(file.path(root, "R"))
  writeLines("x", file.path(root, "R", "a.R"))
  writeLines("x", file.path(outside, "b.R"))
  p <- file.path(root, c("R", "R/a.R", "absent", "absent/deep.R"))
  for (windows in c(TRUE, FALSE)) {
    link <- harnessr:::ag_readlink(p, windows = windows)
    expect_false(any(!is.na(link) & nzchar(link)), info = paste(windows))
  }
  expect_identical(harnessr:::ag_readlink(character(0), windows = TRUE), character(0))
  to <- c(outside, file.path(outside, "b.R"), file.path(outside, "gone"))
  at <- file.path(root, c("folder", "file", "nowhere"))
  made <- suppressWarnings(file.symlink(to, at))
  skip_if_not(all(made), "links cannot be made here")
  # Sys.readlink() itself knows no link on Windows.
  for (windows in unique(c(TRUE, .Platform$OS.type == "windows"))) {
    expect_true(all(nzchar(harnessr:::ag_readlink(at, windows = windows), keepNA = TRUE)),
                info = paste(windows))
  }
})

test_that("a link or an odd name put under a protected path is taken out again", {
  skip_if_no_git()
  skip_if_no_links()
  sb <- ag_sandbox(toy())
  withr::defer(sb$dispose())
  outside <- withr::local_tempdir()
  writeLines("keep", file.path(outside, "b.txt"))
  tests <- file.path(sb$root, "tests", "testthat")
  file.symlink(outside, file.path(tests, "more"))
  file.symlink(file.path(outside, "b.txt"), file.path(tests, "test-b.R"))
  writeLines("x", file.path(tests, "test-add[1].R"))
  put <- file.path("tests/testthat", c("more", "test-b.R", "test-add[1].R"))
  sb$restore(data.frame(status = "A", path = put, stringsAsFactors = FALSE))
  expect_identical(list.files(tests), "test-add.R")
  expect_identical(readLines(file.path(outside, "b.txt")), "keep")
})

test_that("an interrupt during a sandboxed command leaves the runner and ends the command", {
  root <- tempfile("ag-int-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE, expand = FALSE), add = TRUE)
  run <- harnessr:::sandbox_run_local(root)
  if (.Platform$OS.type == "unix" && nzchar(Sys.which("perl"))) {
    # The signal goes to the group of the wrapper, as Ctrl+C in a terminal does.
    got <- tryCatch(run(c("sh", "-c", paste(
      "echo x > beat; perl -e 'kill q(INT), -getpgrp($ARGV[0])' $PPID;",
      "while :; do echo x >> beat; sleep 0.02; done")), timeout = 60),
      interrupt = function(e) "interrupted")
    expect_identical(got, "interrupted")
    # Ended, the command writes no more.
    beat <- file.path(root, "beat")
    quiet <- function() {
      size <- file.size(beat)
      Sys.sleep(0.3)
      identical(file.size(beat), size)
    }
    until <- Sys.time() + 30
    while (!(ended <- quiet()) && Sys.time() < until) NULL
    expect_true(ended)
  }
  r <- run(c(file.path(R.home("bin"), "Rscript"), "-e", "quit(status=2)"))
  expect_identical(r$status, "failed")
})

test_that("a sandboxed command that exits with 124 by itself is no timeout, and a real one is", {
  root <- tempfile("ag-time-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE, expand = FALSE), add = TRUE)
  run <- harnessr:::sandbox_run_local(root)
  rscript <- file.path(R.home("bin"), "Rscript")
  own <- run(c(rscript, "-e", "quit(status=124)"), timeout = 600)
  expect_identical(own$status, "failed")
  expect_identical(own$exit, 124L)
  for (parse in c("exit", "testthat")) {
    late <- run(c(rscript, "-e", "Sys.sleep(60)"), timeout = 1, parse = parse)
    expect_identical(late$status, "timeout", info = parse)
    expect_identical(late$degradation, "command_timeout", info = parse)
    expect_null(late$counts, info = parse)
    # As core's own, so a run that meets both sees one failure.
    core <- harnessr:::command_exec("c", c(rscript, "-e", "Sys.sleep(60)"), parse, 1, root)
    expect_identical(late$fingerprint, core$fingerprint, info = parse)
    expect_identical(names(late), names(own))
  }
})

test_that("the group of a command is on file before an interrupt can end the wrapper", {
  root <- tempfile("ag-early-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE, expand = FALSE), add = TRUE)
  # A wrapper that gets on slower than its command, as on a busy machine.
  slow <- sub("setpgrp($pid, $pid);", "setpgrp($pid, $pid); sleep 20;", harnessr:::.ag_group_wrapper, fixed = TRUE)
  expect_match(slow, "sleep 20;", fixed = TRUE)
  killed <- NULL
  local_mocked_bindings(.ag_group_wrapper = slow, .package = "harnessr", sandbox_kill_group = function(pidfile, perl) {
    if (file.exists(pidfile)) {
      killed <<- as.integer(readLines(pidfile, warn = FALSE)[1])
      tools::pskill(killed, tools::SIGKILL)
    }
  })
  if (.Platform$OS.type == "unix" && nzchar(Sys.which("perl"))) {
    got <- tryCatch(harnessr:::sandbox_run_local(root)(c("sh", "-c", paste(
      "echo $$ > pid; perl -e 'kill q(INT), -getpgrp($ARGV[0])' $PPID; exec sleep 30")), timeout = 60),
      interrupt = function(e) "interrupted")
    expect_identical(got, "interrupted")
    expect_identical(killed, as.integer(readLines(file.path(root, "pid"))))
  }
})

test_that("an ignored folder that is its own git repository is taken out of a protected path", {
  skip_if_no_git()
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "1\n", "tests/a.R" = "1\n", ".gitignore" = "scratch/\n")))
  withr::defer(sb$dispose())
  made <- file.path(sb$root, "tests", "scratch")
  dir.create(made)
  harnessr:::ag_git(c("-C", made, "init", "--quiet"))
  writeLines("2", file.path(made, "f.R"))
  sb$restore(sb$changed("tests/"))
  expect_false(dir.exists(made))
  expect_identical(NROW(sb$changed("tests/")), 0L)
  expect_identical(sb$files(), c(".gitignore", "R/a.R", "tests/a.R"))
})

test_that("a sandbox that cannot be prepared leaves nothing on disk", {
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "1\n"))
  dir <- tempfile("ag-half-")
  kept <- tempfile("ag-given-")
  dir.create(kept)
  # The last step fails, once the workspace and its git folder are there.
  local_mocked_bindings(sandbox_warn_altered = function(top, commit, base) stop("no more room"),
                        .package = "harnessr")
  expect_error(ag_sandbox(repo, dir = dir), "no more room", fixed = TRUE)
  expect_false(dir.exists(dir))
  # A folder that was there before is emptied, and stays.
  expect_error(ag_sandbox(repo, dir = kept), "no more room", fixed = TRUE)
  expect_true(dir.exists(kept))
  expect_identical(list.files(kept, all.files = TRUE, no.. = TRUE), character(0))
})

test_that("a repository with a long path makes a sandbox without a warning", {
  # Longer than a plain tar entry holds, so git archive writes a pax header.
  long <- paste0(strrep("n", 118L), ".R")
  repo <- harnessr:::ag_toy_repo(stats::setNames(list("1\n"), long))
  expect_no_warning(sb <- ag_sandbox(repo))
  withr::defer(sb$dispose())
  expect_identical(sb$files(), long)
  expect_identical(sb$diff(), "")
})

test_that("a commit with no files gives an empty workspace", {
  repo <- harnessr:::ag_toy_repo(list("a.R" = "1\n"))
  harnessr:::ag_git(c("-C", repo, "rm", "--quiet", "a.R"))
  harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
                      "-m", "empty"))
  expect_no_warning(sb <- ag_sandbox(repo))
  withr::defer(sb$dispose())
  expect_identical(sb$files(), character(0))
  expect_identical(sb$diff(), "")
  sb$write("b.R", "2\n")
  expect_match(sb$diff(), "b.R", fixed = TRUE)
})

test_that("the wait for many files in a container fits the length of one argument", {
  ran <- list()
  late <- "harnessr: some workspace files may be out of date in the container."
  local_mocked_bindings(
    .package = "harnessr",
    sandbox_container_preflight = function(docker) "no-such-docker",
    sandbox_container_has_image = function(image, docker) TRUE,
    sandbox_container_host = function(docker) NULL,
    sandbox_container_image_id = function(...) NA_character_,
    sandbox_container_host_size = function(...) list(host_cpus = 1, host_memory = 1),
    sandbox_container_argv = function(docker, image, root, memory, argv, ...) argv,
    sandbox_run_local = function(root) function(argv, timeout, parse) {
      ran[[length(ran) + 1L]] <<- argv
      # The first batch of files does not read back in time.
      list(status = "passed", exit = 0L, stderr = if (length(ran) == 1L) paste0(late, "\n") else "")
    })
  repo <- harnessr:::ag_toy_repo(list("README.md" = "A.\n"))
  sb <- ag_sandbox(repo, kind = "container", dir = tempfile("ag-sync-"))
  withr::defer(sb$dispose())
  paths <- sprintf("tests/testthat/fixtures/a folder/file-%04d.txt", 1:2000)
  sb$pending <- stats::setNames(rep(strrep("0", 32L), 2000L), paths)
  res <- sb$exec(c("echo", "hello"))
  # One shell line holds the whole command, quoted, and Linux takes 128 KB.
  size <- vapply(ran, function(a) nchar(paste(shQuote(a, type = "sh"), collapse = " "), "bytes"), 0)
  expect_true(all(size < 100000))
  # Every file is waited for, the newest in the command's own container.
  text <- vapply(ran, paste, "", collapse = " ")
  expect_true(all(vapply(paths, function(p) any(grepl(p, text, fixed = TRUE)), NA)))
  expect_match(text[length(text)], paths[2000], fixed = TRUE)
  expect_identical(utils::tail(ran[[length(ran)]], 2L), c("echo", "hello"))
  expect_false(any(grepl("hello", text[-length(text)], fixed = TRUE)))
  expect_match(res$stderr, late, fixed = TRUE)
  expect_length(sb$pending, 0L)
  # A few files need no container of their own.
  ran <- list()
  sb$write("README.md", "B.\n")
  sb$exec("true")
  expect_length(ran, 1L)
})

test_that("some thousand changed files are put back, new, changed and removed ones", {
  # The names alone are longer than Linux takes in one argument.
  names <- sprintf("tests/testthat/_snaps/%s-%04d.md", strrep("a", 60L), 1:1600)
  repo <- harnessr:::ag_toy_repo(c(list("a.R" = "1\n"),
                                   stats::setNames(rep(list("old\n"), length(names)), names)))
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  unlink(file.path(sb$root, names[-1L]), expand = FALSE)
  writeLines("new", file.path(sb$root, names[1L]))
  added <- sub("_snaps/a", "_snaps/b", names, fixed = TRUE)
  for (f in file.path(sb$root, added)) cat("new\n", file = f)
  changes <- sb$changed("tests/")
  expect_identical(c(table(changes$status)), c(A = 1600L, D = 1599L, M = 1L))
  sb$restore(changes)
  expect_identical(nrow(sb$changed("tests/")), 0L)
  expect_true(all(file.exists(file.path(sb$root, names))))
  expect_false(any(file.exists(file.path(sb$root, added))))
  expect_identical(readLines(file.path(sb$root, names[1L])), "old")
})
