# test-fix3-agent-sandbox.R: reads of the workspace made in this R process
# open regular files only. A named pipe blocks whoever opens it, and a link
# may lead to an endless device or a large folder elsewhere, so the listing,
# the snapshot of track() and read() leave those alone.

fix3_sb_skip <- function() {
  skip_on_os("windows")
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
  if (!nzchar(Sys.which("mkfifo"))) skip("mkfifo is not installed")
}

fix3_sb_toy <- function() {
  harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 0\n",
                              "README.md" = "Toy.\n",
                              "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 1))\n"))
}

# A named pipe at `path`. Should a read open it after all, a writer that
# lives 5 seconds lets that read end, so a fault fails a test and does not
# hang the test run.
fix3_sb_fifo <- function(path) {
  system2("mkfifo", shQuote(path))
  system(sprintf("( : > %s ) 2>/dev/null & p=$!; ( sleep 5; kill $p 2>/dev/null ) &",
                 shQuote(path)), wait = FALSE, ignore.stdout = TRUE, ignore.stderr = TRUE)
  invisible(path)
}

test_that("files() lists regular files and links by name, and walks into no link", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  other <- tempfile("fix3-other-")
  dir.create(file.path(other, "deep"), recursive = TRUE)
  withr::defer(unlink(other, recursive = TRUE))
  writeLines("secret", file.path(other, "deep", "x.txt"))
  file.create(file.path(sb$root, "empty.txt"))
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  file.symlink(other, file.path(sb$root, "outside"))
  file.symlink("R", file.path(sb$root, "alias"))
  file.symlink("build.pipe", file.path(sb$root, "pipe.lnk"))
  file.symlink("nowhere", file.path(sb$root, "gone.txt"))
  file.symlink("README.md", file.path(sb$root, "readme.lnk"))
  file.symlink("/dev/zero", file.path(sb$root, "zero.bin"))
  dir.create(file.path(sb$root, "sub", ".git"), recursive = TRUE)
  writeLines("x", file.path(sb$root, "sub", ".git", "HEAD"))
  writeLines("x", file.path(sb$root, "sub", "b.R"))
  expect_identical(sb$files(),
                   sort(c("R/a.R", "README.md", "empty.txt", "gone.txt", "outside", "readme.lnk",
                          "sub/b.R", "tests/testthat/test-a.R", "zero.bin"), method = "radix"))
})

test_that("files() leaves out every empty entry where find cannot be run", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  file.create(file.path(sb$root, "empty.txt"))
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  testthat::local_mocked_bindings(sandbox_special = function(root) NULL, .package = "harnessr")
  expect_identical(sb$files(), c("R/a.R", "README.md", "tests/testthat/test-a.R"))
})

test_that("read() and read_raw() refuse a named pipe, and a link to one", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  file.symlink("build.pipe", file.path(sb$root, "pipe.lnk"))
  file.create(file.path(sb$root, "empty.txt"))
  expect_error(sb$read_raw("build.pipe"), "not a regular file", class = "ag_no_file")
  expect_error(sb$read("build.pipe"), "not a regular file", class = "ag_no_file")
  expect_error(sb$read("pipe.lnk"), "not a regular file", class = "ag_no_file")
  expect_identical(sb$read_raw("empty.txt"), raw(0))
  expect_identical(sb$read("README.md"), "Toy.\n")
})

test_that("the search tool returns with a named pipe in the workspace", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  out <- harnessr:::tool_search(list(pattern = "function"), list(sandbox = sb, timeout = 20))
  expect_match(out$text, "R/a.R:1:", fixed = TRUE)
  expect_no_match(out$text, "build.pipe", fixed = TRUE)
})

test_that("track() opens no link and no pipe, and marks neither", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  other <- tempfile("fix3-other-")
  withr::defer(unlink(other))
  writeLines("one", other)
  file.symlink(other, file.path(sb$root, "out.lnk"))
  file.symlink("/dev/zero", file.path(sb$root, "zero.bin"))
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  # The file a link leads to changes, and a workspace file changes.
  changed <- sb$track({
    writeLines("two, and longer", other)
    writeLines("f <- function(x) x + 1", file.path(sb$root, "R", "a.R"))
  })
  expect_identical(changed, "R/a.R")
  expect_identical(names(sb$pending), "R/a.R")
  # A link that now points elsewhere is a change, but is not hashed.
  changed <- sb$track({
    unlink(file.path(sb$root, "out.lnk"))
    file.symlink("README.md", file.path(sb$root, "out.lnk"))
  })
  expect_identical(changed, "out.lnk")
  expect_false("out.lnk" %in% names(sb$pending))
  sb$mark(c("zero.bin", "build.pipe", "README.md", "no-such-file"))
  expect_setequal(names(sb$pending), c("R/a.R", "README.md", "no-such-file"))
  expect_identical(sb$pending[["no-such-file"]], "")
  expect_identical(sb$pending[["README.md"]],
                   unname(tools::md5sum(file.path(sb$root, "README.md"))))
})

test_that("restore() returns with a link to an endless device and a pipe in the workspace", {
  fix3_sb_skip()
  sb <- ag_sandbox(fix3_sb_toy())
  withr::defer(sb$dispose())
  file.symlink("/dev/zero", file.path(sb$root, "zero.bin"))
  fix3_sb_fifo(file.path(sb$root, "build.pipe"))
  dir.create(file.path(sb$root, "tests", "testthat", "_snaps"))
  writeLines("x", file.path(sb$root, "tests", "testthat", "_snaps", "a.md"))
  ch <- sb$changed("tests/")
  expect_identical(ch$path, "tests/testthat/_snaps/a.md")
  sb$restore(ch)
  expect_false(file.exists(file.path(sb$root, "tests", "testthat", "_snaps", "a.md")))
})
