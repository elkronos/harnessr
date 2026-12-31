# What a command's argument looks like to the shell, and to R.
# awkward folder: no accent, since a C locale cannot name one

args <- c("plain", "two words", "it's", "", "a\\b$c`d\"e%f", "caf\u00e9", "\u00e9'\u00e9\u00e8 x", "line\nbreak \u4e2d")
both <- list(harnessr:::shell_arg, harnessr:::ag_shell_arg)
bytes <- function(x) lapply(x, function(s) as.integer(charToRaw(s)))

test_that("an argument reaches the program byte for byte in a C locale, from a command that is all ASCII", {
  skip_on_os("windows")
  bare <- vapply(args, function(s) rawToChar(charToRaw(enc2utf8(s))), "", USE.NAMES = FALSE)
  latin <- iconv("caf\u00e9", "UTF-8", "latin1")
  want <- bytes(enc2utf8(args))
  for (quote in both) {
    withr::with_locale(c(LC_CTYPE = "C"), {
      for (given in list(args, bare)) {
        quoted <- quote(given)
        expect_false(any(grepl("[^\\x01-\\x7f]", quoted, perl = TRUE, useBytes = TRUE)))
        for (i in seq_along(quoted)) {
          out <- withr::local_tempfile()
          expect_identical(system2("printf", c("%s", quoted[i]), stdout = out), 0L)
          expect_identical(as.integer(readBin(out, "raw", 100L)), want[[i]])
        }
      }
      expect_identical(quote(latin), quote("caf\u00e9"))
    })
  }
})

test_that("outside a C locale an argument is quoted as shQuote() does", {
  skip_if(Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX"))
  for (quote in both) expect_identical(quote(args), shQuote(args))
})

test_that("an argument that is not valid text reaches the program whole, and nothing in it is run", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  ran <- file.path(dir, "ran")
  odd <- rawToChar(c(charToRaw("l"), as.raw(0xe9), charToRaw(paste0("'; touch ", ran, "; '\n$(x)"))))
  marked <- odd
  Encoding(marked) <- "UTF-8"
  given <- c("it's", odd, marked, "caf\u00e9")
  for (quote in both) for (i in seq_along(given)) {
    out <- file.path(dir, "out")
    expect_identical(system2("printf", c("%s", quote(given)[i]), stdout = out), 0L)
    expect_identical(readBin(out, "raw", 1000L), charToRaw(given[i]))
  }
  got <- hr_step_command("said", c("printf", "%s%s", "it's", odd))(list(), list())
  expect_identical(got$check$exit, 0L)
  expect_false(file.exists(ran))
})

test_that("a command with an accented argument runs in a C locale", {
  skip_on_os("windows")
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    hr_step_command("said", c("printf", "%s", "caf\u00e9"))(list(), list())
  })
  expect_identical(charToRaw(got$check$stdout), charToRaw("caf\u00e9"))
  expect_identical(got$check$exit, 0L)
})

test_that("a program, its output and its input may lie in a folder whose name is not ASCII, in a C locale", {
  skip_on_os("windows")
  dir <- file.path(withr::local_tempdir(), "\u00e9 [a]&b")
  dir.create(dir)
  dir <- rawToChar(charToRaw(enc2utf8(dir)))
  fs <- function(name) paste0(dir, "/", name)
  tool <- fs("t\u00f6\u00f6l")
  tool <- rawToChar(charToRaw(enc2utf8(tool)))
  writeBin(charToRaw("#!/bin/sh\nread x\necho \"$1 $x\"\necho said >&2\nexit 3\n"), tool)
  Sys.chmod(tool, "0755")
  runs <- list(harnessr:::run_program, harnessr:::ag_run_program)
  finds <- list(harnessr:::find_program, harnessr:::ag_find_program)
  withr::local_envvar(PATH = paste(dir, Sys.getenv("PATH"), sep = ":"))
  for (i in 1:2) {
    withr::with_locale(c(LC_CTYPE = "C"), {
      expect_identical(runs[[i]](tool, "one", stdout = fs("out"), stderr = fs("err"), input = "two"), 3L)
      expect_identical(readLines(fs("out")), "one two")
      expect_identical(readLines(fs("err")), "said")
      expect_identical(runs[[i]](tool, "one", stdout = fs("out"), stderr = fs("out"), input = "two"), 3L)
      expect_identical(readLines(fs("out")), c("one two", "said"))
      got <- suppressWarnings(runs[[i]](tool, "one", stdout = TRUE, stderr = fs("err"), input = "two"))
      expect_identical(as.character(got), "one two")
      expect_identical(attr(got, "status"), 3L)
      for (name in list(tool, basename(tool), "t\u00f6\u00f6l")) {
        expect_identical(charToRaw(finds[[i]](name)), charToRaw(tool))
      }
      expect_identical(finds[[i]](fs("none")), "")
      expect_identical(finds[[i]](dir), "")
      expect_true(nzchar(finds[[i]]("sh")))
    })
  }
  step <- hr_step_command("said", c(tool, "one"))
  res <- withr::with_locale(c(LC_CTYPE = "C"), step(list(), list()))
  expect_identical(res$check$exit, 3L)
})

test_that("a page whose path is not ASCII opens in the browser in a C locale", {
  skip_on_os("windows")
  seen <- NULL
  withr::local_options(browser = function(url) seen <<- url)
  withr::with_locale(c(LC_CTYPE = "C"), harnessr:::open_in_browser("/tmp/a b&c/caf\u00e9.html"))
  expect_identical(seen, "file:///tmp/a%20b%26c/caf%C3%A9.html")
  harnessr:::open_in_browser("/tmp/plain.html")
  expect_identical(seen, "/tmp/plain.html")
})

test_that("a new name in a folder is free, keeps the folder as given and takes an ending", {
  dir <- withr::local_tempdir()
  for (make in list(harnessr:::temp_path, harnessr:::ag_temp_path)) {
    path <- make("new-", dir, ".rds")
    expect_match(basename(path), "^new-[0-9a-f]+[.]rds$")
    expect_identical(dirname(path), dirname(file.path(dir, "x")))
    expect_false(file.exists(path))
    accented <- "caf\u00e9"
    if (.Platform$OS.type != "windows") Encoding(accented) <- "unknown"
    there <- withr::with_locale(c(LC_CTYPE = "C"), make("new-", accented))
    expect_match(there, "^caf.*[/\\\\]new-", useBytes = TRUE)
  }
})

test_that("in a C locale a folder is listed, written to and used by a program whatever its script", {
  skip_if_not(l10n_info()[["UTF-8"]], "this session cannot make the folder")
  names <- c("a.txt", "caf\u00e9.txt", "\u0142\u4e2d.txt")
  as_bytes <- function(x) sort(vapply(x, function(s) paste(charToRaw(s), collapse = ""), "", USE.NAMES = FALSE))
  in_c <- function(code) withr::with_locale(c(LC_CTYPE = "C"), code)
  internal <- function(name) get(name, envir = asNamespace("harnessr"))
  root <- withr::local_tempdir()
  for (folder in c("caf\u00e9", "caf\u00e9 \u0142\u4e2d x")) {
    dir <- file.path(root, folder)
    dir.create(file.path(dir, "sub \u4e2d x"), recursive = TRUE)
    for (n in names) writeBin(charToRaw("x\n"), file.path(dir, n))
    # What this session lists. Wine lists nothing in some folders in any locale, so
    # the names themselves are only compared for the first.
    want <- list.files(dir)
    if (folder == "caf\u00e9") expect_identical(as_bytes(want), as_bytes(enc2utf8(c(names, "sub \u4e2d x"))))
    here <- dir
    if (.Platform$OS.type != "windows") Encoding(here) <- "unknown"
    for (pre in c("", "ag_", "doc_")) {
      list_files <- internal(paste0(pre, "list_files"))
      in_c({
        was <- Sys.getlocale("LC_CTYPE")
        got <- list_files(here)
        full <- list_files(here, pattern = "txt$", full.names = TRUE)
        folders <- list_files(list = list.dirs, here, full.names = FALSE, recursive = FALSE)
        expect_true(all(file.exists(full)))
        expect_identical(Sys.getlocale("LC_CTYPE"), was)
      })
      expect_identical(as_bytes(got), as_bytes(want))
      expect_length(full, sum(endsWith(want, "txt")))
      expect_identical(as_bytes(folders), as_bytes(list.dirs(dir, full.names = FALSE, recursive = FALSE)))
    }
    if (!nzchar(Sys.which("git"))) next
    for (pre in c("", "ag_")) in_c({
      out <- internal(paste0(pre, "temp_path"))("out-", here, ".txt")
      file <- file.path(here, if (.Platform$OS.type == "windows") names[3] else rawToChar(charToRaw(names[3])))
      status <- internal(paste0(pre, "run_program"))(
        "git", c("hash-object", "--no-filters", internal(paste0(pre, "shell_arg"))(file)), stdout = out)
      expect_identical(status, 0L)
      expect_identical(readLines(out), "587be6b4c3f93f93c489c0111bba5596147a26cb")
      unlink(out, expand = FALSE)
    })
  }
})
