# before-push.R: the mistakes CI has caught before, looked for before a push.
#
# Run from the repository root, with the change committed:
#
#   Rscript dev/ci/before-push.R origin/main HEAD
#
# It looks that the branch holds the newest main, which GitHub needs before it
# starts any check of a pull request that would conflict. It then installs the
# commit in a library of its own, reads the added lines for
# each known mistake, runs every mode of pr-checks.R, records the layer map
# again, and runs the tests of the repository's own rules and the changed test
# files: as they are, with base R acting as it does on Windows, in a temporary
# folder with an awkward path, without the optional packages, as most checks on
# GitHub run, and on the newest R, the oldest one DESCRIPTION allows and R for
# Windows. Those CRAN runs are run as CRAN runs them too. It exits 1 when any of
# these fails, or when one of those versions of R is not there to run them.
# When all pass it writes the commit to .git/before-push-passed, which
# dev/hooks/pre-push looks for.
# CONTRIBUTING.md, "Before every push", lists the mistakes and what to check by
# eye. A line that was looked at and is right says why in a comment that starts
# with "# checked:".

source("dev/ci/pr-checks.R")

# Base R has this only from 4.4.
`%||%` <- function(a, b) if (is.null(a)) b else a

# The parse of one file, kept while its calls are looked for.
parsed <- new.env()

# Calls of `fun` in a file, each with its lines and its code.
calls_of <- function(path, fun) {
  lines <- readLines(path, warn = FALSE)
  if (!identical(parsed$path, path) || !identical(parsed$src, lines)) {
    parsed$data <- utils::getParseData(parse(path, keep.source = TRUE), includeText = NA)
    parsed$lines <- lapply(lines, charToRaw)
    parsed$src <- lines
    parsed$path <- path
  }
  d <- parsed$data
  at <- which(d$token == "SYMBOL_FUNCTION_CALL" & d$text == fun)
  up <- function(id) d$parent[match(id, d$id)]
  rows <- match(vapply(d$id[at], function(i) up(up(i)), 0L), d$id)
  # Cut by bytes, as the parser counts columns: the text it gives itself is cut
  # by characters, and so is wrong after an accented letter on the same line.
  cut <- function(r) {
    l <- parsed$lines[d$line1[r]:d$line2[r]]
    n <- length(l)
    l[[n]] <- utils::head(l[[n]], d$col2[r])
    l[[1L]] <- utils::tail(l[[1L]], length(l[[1L]]) - d$col1[r] + 1L)
    text <- paste(vapply(l, rawToChar, ""), collapse = "\n")
    Encoding(text) <- "UTF-8"
    text
  }
  lapply(rows, function(r) list(lines = d$line1[r]:d$line2[r], call = str2lang(cut(r))))
}

unnamed <- function(call) sum(!nzchar(names(as.list(call)[-1]) %||% rep("", length(call) - 1L)))

# The packages most checks on GitHub do not have.
optional_packages <- function() {
  d <- read.dcf("DESCRIPTION", "Suggests")[1L]
  p <- trimws(sub("[(].*", "", strsplit(d, ",", fixed = TRUE)[[1L]]))
  action <- readLines(".github/actions/check-r-package/action.yaml")
  setdiff(p, c("codetools", sub("^ *any::", "", grep("^ *any::[A-Za-z0-9.]+ *$", action, value = TRUE))))
}

# Each test_that() block of a file: its lines, its code, and the packages it skips without.
tests_in <- function(path) {
  e <- parse(path, keep.source = TRUE)
  at <- which(vapply(e, function(x) is.call(x) && identical(x[[1L]], quote(test_that)), NA))
  lapply(attr(e, "srcref")[at], function(r) {
    code <- paste(as.character(r), collapse = "\n")
    says <- "(skip_if_not_installed|skip_if_no_[a-z]+|requireNamespace)[(][^)]*|has_[a-z0-9]+"
    skips <- regmatches(code, gregexpr(says, code))[[1L]]
    list(lines = r[1L]:r[3L], code = code, guarded = unlist(strsplit(gsub("[^A-Za-z0-9.]+", " ", skips), " ")))
  })
}

# The known mistakes that can be read from the code of one file.
found_in <- function(path, lines) {
  src <- readLines(path, warn = FALSE)
  test <- startsWith(path, "tests/")
  out <- character(0)
  note <- function(at, why) {
    at <- intersect(at, lines)
    if (length(at) && !any(grepl("# checked:", src[at], fixed = TRUE))) {
      out <<- c(out, sprintf("%s:%d: %s", path, min(at), why))
    }
  }
  for (k in calls_of(path, "Sys.glob")) {
    # The folder's own [, * and ? each put in brackets, just above, is right on Windows as well.
    above <- src[max(1L, k$lines[1L] - 4L):k$lines[1L]]
    if (any(grepl('"([[*?])", "[\\\\1]"', above, fixed = TRUE))) next
    note(k$lines, "Sys.glob(): a backslash before a folder's own [ or * fails on Windows; use list.files()")
  }
  for (k in calls_of(path, "cat")) {
    if (isTRUE(as.list(k$call)$append) && unnamed(k$call) > 1L) {
      note(k$lines, "cat() of several pieces to a file: two workers mix their lines; paste0() them first")
    }
  }
  # On Windows normalizePath() gives backslashes, and dirname() and file.path() slashes.
  plain <- function(x) {
    if (!is.call(x)) return(FALSE)
    if (identical(x[[1]], quote(normalizePath))) return(!identical(as.list(x)$winslash, "/") && !"/" %in% as.list(x))
    any(vapply(as.list(x), function(y) !missing(y) && plain(y), NA))
  }
  direct <- function(x) is.call(x) && identical(x[[1]], quote(normalizePath))
  for (fun in c("identical", "expect_identical", "expect_equal", "expect_setequal", "startsWith")) {
    for (k in calls_of(path, fun)) {
      sides <- utils::head(as.list(k$call)[-1], 2L)
      if (any(vapply(sides, plain, NA)) && !all(vapply(sides, direct, NA))) {
        note(k$lines, "a path from normalizePath() beside one made another way: on Windows their slashes differ")
      }
    }
  }
  # In a C locale the newest R refuses a command with a letter that is not ASCII.
  if (startsWith(path, "R/")) {
    for (fun in c("system", "system2", "pipe", "shell", "browseURL", "Sys.which")) {
      for (k in calls_of(path, fun)) {
        if (fun == "Sys.which" && is.character(k$call[[2L]])) next
        note(k$lines, sprintf(paste("%s() called directly: a letter that is not ASCII stops it in a C locale;",
                                    "use run_program() or find_program(), ag_ ones in the agent layer"), fun))
      }
    }
  }
  if (startsWith(path, "R/")) {
    for (k in calls_of(path, "tempfile")) {
      dir <- as.list(k$call)$tmpdir
      if (!is.null(dir) && !(is.call(dir) && identical(dir[[1L]], quote(tempdir)))) {
        note(k$lines, paste("tempfile(tmpdir = ) refuses an accented folder on Windows in a C locale;",
                            "use temp_path() or ag_temp_path()"))
      }
    }
    for (fun in c("list.files", "list.dirs", "untar")) for (k in calls_of(path, fun)) {
      if (any(grepl("utf8_names(", src[k$lines], fixed = TRUE))) next
      note(k$lines, sprintf(paste("%s() garbles a name that is not ASCII on Windows in a C locale;",
                                  "use list_files() or utf8_names(), ag_ or doc_ ones in those layers"), fun))
    }
  }
  # A path that is a name of its own in a git command: a space, & or [ in it splits it.
  for (k in calls_of(path, "system2")) {
    args <- as.list(k$call)[-(1:2)]
    lists <- Filter(function(a) is.call(a) && identical(a[[1L]], quote(c)), args)
    bare <- vapply(lists, function(a) {
      a <- as.list(a)
      at <- which(vapply(a, function(x) is.character(x) && x[1] %in% c("-C", "-f", "-l"), NA)) + 1L
      any(vapply(a[at[at <= length(a)]], is.name, NA))
    }, NA)
    if (any(bare)) note(k$lines, "a path given to system2() without shQuote(): a space or & in it breaks the command")
  }
  if (test) {
    for (b in tests_in(path)) {
      gone <- setdiff(optional_packages(), b$guarded)
      used <- gone[vapply(gone, function(g) grepl(paste0("\\b", g, "::"), b$code), NA)]
      if (length(used)) {
        at <- b$lines[grepl(paste0("\\b(", paste(used, collapse = "|"), ")::"), src[b$lines])]
        note(at, sprintf("%s:: with no skip_if_not_installed(): most checks on GitHub run without it", used[1]))
      }
      if (grepl("#!/bin/(ba)?sh", b$code) && !grepl("skip_on_os(\"windows\")", b$code, fixed = TRUE)) {
        note(b$lines[grepl("writeLines[(].*#!/bin/(ba)?sh", src[b$lines])],
             "a shell script from writeLines(): on Windows its lines end in CRLF; use writeBin()")
      }
    }
    for (fun in c("hr_governor", "hr_config")) for (k in calls_of(path, fun)) {
      given <- as.list(k$call)
      s <- given[["max_wall_clock_s"]] %||% given[["budget.max_wall_clock_s"]]
      if (is.numeric(s) && s < 5) {
        note(k$lines, paste(real_seconds, "a run given a few seconds may end before it begins; move tr$started"))
      }
    }
    for (fun in c("expect_lt", "expect_lte")) for (k in calls_of(path, fun)) {
      sides <- as.list(k$call)[-1]
      if (length(sides) < 2L || !is.numeric(sides[[2L]]) || sides[[2L]] >= 5) next
      if (any(c("took", "elapsed", "system.time", "difftime", "proc.time") %in% words_in(sides[[1L]]))) {
        note(k$lines, paste(real_seconds, "use cpu_time(), or a limit of 5 seconds or more"))
      }
    }
    for (fun in c("local_tempdir", "local_tempfile", "tempfile", "file.create", "dir.create")) {
      for (k in calls_of(path, fun)) {
        text <- unlist(Filter(is.character, as.list(k$call)))
        if (any(grepl("[*?<>|\"]", text))) note(k$lines, "a file name Windows does not allow")
      }
    }
  }
  out
}

real_seconds <- "real seconds pass faster on a busy machine:"

# The names and texts in a call.
words_in <- function(x) {
  if (is.call(x)) unlist(lapply(as.list(x), words_in)) else if (is.name(x) || is.character(x)) as.character(x)
}

# Tests that race a busy machine fail any branch, so all are read, not only
# those a branch changes.
check_races <- function() {
  files <- list.files("tests/testthat", "[.]R$", full.names = TRUE)
  files <- files[vapply(files, function(f) {
    any(grepl("elapsed|system[.]time|difftime|proc[.]time|max_wall_clock_s", readLines(f, warn = FALSE)))
  }, NA)]
  found <- parallel::mclapply(files, function(f) {
    grep(real_seconds, found_in(f, seq_along(readLines(f, warn = FALSE))), fixed = TRUE, value = TRUE)
  }, mc.cores = 3L)
  # mclapply() gives NULL for the files of a worker that was killed.
  if (any(vapply(found, is.null, NA))) {
    cat("A worker ended without a result, so not every timed test file was read. Run this again.\n")
    return(TRUE)
  }
  out <- unlist(found)
  cat(if (length(out)) out else sprintf("%d timed test files read, none races the clock.", length(files)),
      sep = "\n")
  length(out) > 0L
}

# on.exit() without add = TRUE drops what the same function had already set to
# run at its end, withr's local_*() and defer() with it, so a test leaves its
# registered tools or options to every later file of its process. All are read.
check_cleanups <- function() {
  added_too <- function(call) isTRUE(as.list(match.call(function(expr, add, after) NULL, call))$add)
  lost <- function(x) {
    out <- character(0)
    pending <- FALSE
    walk <- function(y) {
      if (!is.call(y)) return(invisible())
      f <- y[[1]]
      name <- if (is.name(f)) as.character(f) else if (is.call(f) && length(f) == 3L) as.character(f[[3]]) else ""
      if (name[1] == "function") return(invisible(out <<- c(out, lost(y[[3]]))))
      if (name[1] %in% c("test_that", "with_mocked_bindings")) {
        for (z in as.list(y)[-1]) out <<- c(out, lost(z))
        return(invisible())
      }
      if (name[1] == "on.exit") {
        if (pending && length(y) > 1L && !added_too(y)) out <<- c(out, deparse(y, width.cutoff = 200L)[1])
        pending <<- TRUE
        return(invisible())
      }
      for (z in as.list(y)) if (!missing(z)) walk(z)
      if (name[1] == "defer" || startsWith(name[1], "local_")) pending <<- TRUE
    }
    walk(x)
    out
  }
  files <- c(list.files("tests/testthat", "[.]R$", full.names = TRUE), list.files("R", "[.]R$", full.names = TRUE))
  out <- unlist(lapply(files, function(f) {
    bad <- unlist(lapply(parse(f, keep.source = FALSE), lost))
    if (length(bad)) sprintf("%s: %s drops an earlier clean-up; give it add = TRUE", f, bad)
  }))
  cat(if (length(out)) out else sprintf("%d files read, no clean-up is dropped by a later on.exit().", length(files)),
      sep = "\n")
  length(out) > 0L
}

check_known <- function(base, head) {
  added <- added_lines(git("diff", "-U0", "--no-color", paste0(base, "...", head), "--", "R", "tests"))
  files <- unique(added$file[grepl("[.][Rr]$", added$file)])
  files <- files[file.exists(files)]
  out <- unlist(lapply(files, function(f) found_in(f, added$line[added$file == f])))
  cat(if (length(out)) out else sprintf("%d changed R file(s) read, no known mistake.", length(files)),
      sep = "\n")
  length(out) > 0L
}

check_layers <- function() {
  at <- "tests/testthat/fixtures/boundary/layers.csv"
  before <- readLines(at)
  on.exit(writeLines(before, at))
  log <- suppressWarnings(system2("Rscript", "dev/record-layers.R", stdout = TRUE, stderr = TRUE))
  if (!is.null(attr(log, "status"))) {
    cat("dev/record-layers.R failed, so whether layers.csv is current is not known:\n")
    cat(utils::tail(log, 20L), sep = "\n")
    return(TRUE)
  }
  stale <- !identical(before, readLines(at))
  cat(if (stale) "layers.csv is out of date: run dev/record-layers.R.\n" else "The layer map is current.\n")
  stale
}

# The tests of rules that hold for the whole repository, and those that compare
# the package with a saved record of it, run on every push.
rule_tests <- file.path("tests/testthat", c(
  "test-boundary.R", "test-unlink-literal.R", "test-map.R", "test-cran-rules.R",
  "test-registry-snapshot.R", "test-golden.R", "test-doc-internal.R"))

# Packages whose older versions fail tests that pass on GitHub.
needed <- c(future = "1.40.0", testthat = "3.3.0", jsonlite = "2.0.0")

check_versions <- function() {
  old <- names(needed)[!vapply(names(needed), function(p) {
    requireNamespace(p, quietly = TRUE) && utils::packageVersion(p) >= needed[[p]]
  }, NA)]
  if (length(old)) {
    cat(sprintf("%s must be %s or later, as on GitHub.\n", old, needed[old]), sep = "")
  }
  length(old) > 0L
}

# The same for the other versions of R, before any long run. OpenBLAS, which an R
# from conda comes with, gives an interval another fifth decimal than GitHub's.
check_setup <- function(rscripts = Sys.getenv(other_r)) {
  code <- sprintf(paste0(
    "p <- c(%s); for (n in names(p)) { v <- tryCatch(format(packageVersion(n)), error = function(e) 'none'); ",
    "if (v == 'none' || numeric_version(v) < p[[n]]) cat('FAIL', n, 'is', v, 'and must be', p[[n]], 'or later\\n') }; ",
    "if (grepl('openblas|mkl', extSoftVersion()[['BLAS']], ignore.case = TRUE)) cat('FAIL its BLAS is not the ",
    "reference one\\n'); cat('read\\n')"),
    paste0(names(needed), " = '", needed, "'", collapse = ", "))
  bad <- FALSE
  for (rscript in rscripts[nzchar(rscripts)]) {
    said <- tryCatch(suppressWarnings(system2(rscript, c("-e", shQuote(code)), stdout = TRUE, stderr = FALSE,
                                              env = c("R_LIBS=", own_libraries))), error = function(e) character(0))
    wrong <- grep("^FAIL", said, value = TRUE)
    if (!"read" %in% said) wrong <- c(wrong, "FAIL it could not be asked")
    if (length(wrong)) cat(paste0(wrong, " (", rscript, ")"), sep = "\n")
    bad <- bad || length(wrong) > 0L
  }
  bad
}

# Install the commit, not whatever was installed before.
install_here <- function() {
  lib <- tempfile("before-push-lib-")
  dir.create(lib)
  log <- suppressWarnings(system2("R", c("CMD", "INSTALL", "--no-test-load", "--no-docs",
                                         shQuote(paste0("--library=", lib)), "."),
                                  stdout = TRUE, stderr = TRUE))
  if (!is.null(attr(log, "status"))) {
    cat(utils::tail(log, 20L), sep = "\n")
    quit(status = 1)
  }
  Sys.setenv(R_LIBS = paste(c(lib, .libPaths()), collapse = .Platform$path.sep), NOT_CRAN = "true")
}

# How other machines differ, copied here so that a mistake shows whatever form
# it takes. `windows` changes base R for the tests and the package alike: text
# files get \r\n, a backslash in Sys.glob() separates folders, and names Windows
# refuses are listed. `awkward` gives a temporary folder with brackets, an &
# and an accent in its path (R refuses a space), another time zone, and a busy machine.
# `bare` has only the packages the check on GitHub installs.
conditions <- c("plain", "windows", "awkward", "bare")

# The files CRAN runs, as `R CMD check --as-cran` runs them: with the tests for
# CRAN's time limit left out, the required packages only, and an R and an Rscript
# first on the path that do nothing but refuse, since that check has them.
cran_files <- function() file.path("tests/testthat", grep("^test-", readLines("tests/cran-tests.txt"), value = TRUE))

cran_path <- function() {
  dir <- tempfile("before-push-cran-")
  dir.create(dir)
  for (name in c("R", "Rscript")) {
    writeLines(c("#!/bin/sh", sprintf("echo \"'%s' should not be used without a path\" >&2", name), "exit 1"),
               file.path(dir, name))
  }
  Sys.chmod(file.path(dir, c("R", "Rscript")), "755")
  paste(dir, Sys.getenv("PATH"), sep = .Platform$path.sep)
}

# GitHub runs the newest R. The environment variable HARNESSR_R_NEWEST names its
# Rscript where the R here is older, and each changed test file runs with it too.
# check_newest() refuses to go on without one, so no push skips it.
newest_release <- function() {
  at <- "https://cran.r-project.org/src/base/VERSION-INFO.dcf"
  got <- tryCatch(suppressWarnings(readLines(at)), error = function(e) character(0))
  sub("^Release: *", "", grep("^Release:", got, value = TRUE))[1L]
}

r_version_of <- function(rscript) {
  got <- tryCatch(suppressWarnings(system2(rscript, c("-e", shQuote("cat(format(getRversion()))")),
                                           stdout = TRUE, stderr = FALSE)), error = function(e) character(0))
  got <- grep("^[0-9.]+$", got, value = TRUE)
  if (length(got)) got[1L] else NA_character_
}

check_newest <- function(rscript = Sys.getenv("HARNESSR_R_NEWEST")) {
  want <- newest_release()
  if (is.na(want)) {
    cat("FAIL the newest release of R could not be read from CRAN\n")
    return(TRUE)
  }
  series <- function(v) numeric_version(sub("^([0-9]+[.][0-9]+).*", "\\1", v))
  have <- if (nzchar(rscript)) r_version_of(rscript) else format(getRversion())
  if (!is.na(have) && series(have) >= series(want)) {
    cat("ok   the tests run on R", have, "and the newest release is", want, "\n")
    return(FALSE)
  }
  cat(sprintf("FAIL GitHub tests on R %s and the newest one here is %s.\n", want, have),
      "     Set HARNESSR_R_NEWEST to the Rscript of R ", want, " (CONTRIBUTING.md, \"Before every push\").\n", sep = "")
  TRUE
}

# The other versions of R the tests run with, and the environment variable that
# names the Rscript of each.
other_r <- c(newest = "HARNESSR_R_NEWEST", oldest = "HARNESSR_R_OLDEST")

# A program R starts inherits these, and another R must not load its packages.
own_libraries <- c("R_LIBS_SITE=", "R_LIBS_USER=", "R_HOME=")

oldest_allowed <- function() {
  sub(".*R [(]>= *([0-9]+[.][0-9]+).*", "\\1", read.dcf("DESCRIPTION", "Depends")[1L])
}

check_oldest <- function(rscript = Sys.getenv("HARNESSR_R_OLDEST"), want = oldest_allowed()) {
  have <- if (nzchar(rscript)) r_version_of(rscript) else format(getRversion())
  if (!is.na(have) && identical(sub("^([0-9]+[.][0-9]+).*", "\\1", have), want)) {
    cat("ok   the tests run on R", have, "and the oldest one allowed is", want, "\n")
    return(FALSE)
  }
  cat(sprintf("FAIL GitHub tests on R %s and no such R is named here.\n", want),
      "     Set HARNESSR_R_OLDEST to its Rscript (CONTRIBUTING.md, \"Before every push\").\n", sep = "")
  TRUE
}

# What a test file's result depends on in a commit: every file but notes, the
# checks themselves and the other test files.
tree_for <- function(path, tree) {
  file <- sub("^[^\t]*\t", "", tree)
  other <- grepl("^tests/testthat/test-[^/]*[.]R$", file) & file != path
  tree[!other & !grepl("^(dev|[.]github)/|^[^/]*[.]md$|^tests/cran-tests", file)]
}

# The files that ask for a package no check on GitHub installs. Such a test is
# left out there, so it is run here.
only_here <- function(paths) {
  flows <- c(file.path(".github/workflows", c("tests.yaml", "wider-checks.yaml")),
             ".github/actions/check-r-package/action.yaml")
  there <- sub("^ *any::", "", grep("^ *any::[A-Za-z0-9.]+ *$", unlist(lapply(flows, readLines)), value = TRUE))
  asks <- "(?<=skip_if_not_installed\\([\"'])[A-Za-z0-9.]+"
  Filter(function(path) {
    text <- readLines(path, warn = FALSE)
    length(setdiff(unlist(regmatches(text, gregexpr(asks, text, perl = TRUE))), trimws(there))) > 0L
  }, paths)
}

# The commit the branch has on GitHub, or the base when it is not there yet.
last_push <- function(base) {
  on_github <- paste0("refs/remotes/origin/", git("rev-parse", "--abbrev-ref", "HEAD"))
  # Not rev-parse: git() ends the script when it fails, as it does for a new branch.
  found <- git("for-each-ref", "--format=%(objectname)", on_github)
  if (length(found) == 1L && grepl("^[0-9a-f]{40}$", found)) found else base
}

library_for <- function(rscript) {
  lib <- tempfile("before-push-other-")
  dir.create(lib)
  code <- sprintf(paste0("install.packages('.', lib = '%s', repos = NULL, type = 'source', INSTALL_opts = ",
                         "c('--no-docs', '--no-byte-compile', '--no-test-load', '--no-multiarch'))"), lib)
  log <- file.path(lib, "install.log")
  suppressWarnings(system2(rscript, c("-e", shQuote(code)), stdout = log, stderr = log,
                           env = c("R_LIBS=", own_libraries)))
  if (!file.exists(file.path(lib, "harnessr", "Meta", "package.rds"))) {
    cat(utils::tail(readLines(log, warn = FALSE), 20L), sep = "\n")
    stop("The package could not be installed with ", rscript, ".", call. = FALSE)
  }
  lib
}

# A library of links to those packages and what they need. Their names are read
# from the action that installs them, so the two cannot differ.
bare_library <- function() {
  action <- readLines(".github/actions/check-r-package/action.yaml")
  extra <- sub("^ *any::", "", grep("^ *any::[A-Za-z0-9.]+ *$", action, value = TRUE))
  if (!length(extra)) stop("No packages found in the check-r-package action.", call. = FALSE)
  paths <- strsplit(Sys.getenv("R_LIBS"), .Platform$path.sep, fixed = TRUE)[[1L]]
  have <- utils::installed.packages(lib.loc = unique(c(paths, .libPaths())))
  have <- have[!duplicated(have[, "Package"]), ]
  needs <- tools::package_dependencies(c("harnessr", extra), db = have, which = "strong", recursive = TRUE)
  keep <- intersect(unique(c("harnessr", trimws(extra), unlist(needs))), rownames(have))
  lib <- tempfile("before-push-bare-")
  dir.create(lib)
  file.symlink(file.path(have[keep, "LibPath"], keep), file.path(lib, keep))
  lib
}

as_windows <- function(names_log) {
  swap <- function(name, make) {
    env <- baseenv()
    old <- get(name, envir = env)
    unlockBinding(name, env)
    assign(name, make(old), envir = env)
    lockBinding(name, env)
  }
  look <- function(paths) {
    if (!is.character(paths)) return(invisible())
    parts <- unlist(strsplit(paths, "/", fixed = TRUE))
    bad <- grepl("[<>:\"|?*\\\\]|[. ]$", parts) & !parts %in% c(".", "..")
    bad <- bad | grepl("^(con|prn|aux|nul|com[1-9]|lpt[1-9])([.]|$)", parts, ignore.case = TRUE)
    if (any(bad)) base::cat(paste0(encodeString(unique(parts[bad])), "\n"), file = names_log,
                            append = TRUE, sep = "")
  }
  crlf <- function(text) gsub("(?<!\r)\n", "\r\n", text, perl = TRUE, useBytes = TRUE)
  swap("Sys.glob", function(old) function(paths, dirmark = FALSE) {
    old(gsub("\\\\", "/", paths), dirmark)
  })
  swap("writeLines", function(old) function(text, con = stdout(), sep = "\n", useBytes = FALSE) {
    if (is.character(con)) {
      look(con)
      sep <- crlf(sep)
    }
    old(text, con, sep, useBytes)
  })
  for (name in c("file.create", "dir.create")) swap(name, function(old) {
    force(old)
    function(...) {
      look(..1)
      old(...)
    }
  })
}

# One test file under one condition, in its own process.
awkward_env <- function(path) {
  # A test file may say what its folder cannot have: a package it installs
  # does not load from one with "[", and a C locale cannot name an accent.
  says <- grep("^# awkward folder: no ", readLines(path, warn = FALSE), value = TRUE)
  name <- "a[b]&c-\u00e9"
  if (any(grepl("no [[]", says))) name <- "a&c-\u00e9"
  if (any(grepl("no accent", says))) name <- "a[b]&c"
  tmp <- file.path(tempfile("odd-"), name)
  dir.create(tmp, recursive = TRUE)
  c(paste0("TMPDIR=", shQuote(tmp)), "TZ=Pacific/Kiritimati")
}

run_one <- function(path, condition, bare = NULL, libs = NULL) {
  names_log <- tempfile("names-")
  code <- c(
    "source('dev/ci/before-push.R')",
    if (condition == "windows") sprintf("as_windows('%s')", names_log),
    "library(testthat)",
    # A test that GitHub skips on Windows is skipped here too.
    if (condition == "windows") "utils::assignInNamespace('system_os', function() 'windows', 'testthat')",
    sprintf(paste0("r <- as.data.frame(test_file('%s', package = 'harnessr', ",
                   "load_package = 'installed', reporter = 'check', stop_on_failure = FALSE))"), path),
    "quit(status = as.integer(!nrow(r) || any(r$failed > 0 | r$error)))")
  f <- tempfile(fileext = ".R")
  writeLines(code, f)
  env <- character(0)
  if (condition == "awkward") env <- awkward_env(path)
  if (condition %in% c("bare", "cran")) {
    none <- shQuote(file.path(bare, "none"))
    env <- c(paste0("R_LIBS=", shQuote(bare)), paste0("R_LIBS_SITE=", none), paste0("R_LIBS_USER=", none))
  }
  rscript <- file.path(R.home("bin"), "Rscript")
  if (condition == "cran") env <- c(env, "NOT_CRAN=false", paste0("PATH=", shQuote(cran_path())))
  if (condition %in% names(other_r)) {
    rscript <- Sys.getenv(other_r[[condition]])
    env <- c(paste0("R_LIBS=", shQuote(libs[[condition]])), own_libraries)
    # The newest R is run in the odd folder too, so that `awkward` needs no run of its own.
    if (condition == "newest") env <- c(env, awkward_env(path))
  }
  to <- tempfile("log-")
  bad <- !identical(suppressWarnings(system2(rscript, shQuote(f), stdout = to, stderr = to, env = env)), 0L)
  log <- if (file.exists(to)) iconv(readLines(to, warn = FALSE), "UTF-8", "UTF-8", sub = "?")
  refused <- if (file.exists(names_log)) unique(readLines(names_log))
  list(bad = bad, out = c(sprintf("%s %-8s %s", if (bad) "FAIL" else "ok  ", condition, path),
                          if (length(refused)) {
                            paste("     look: names Windows refuses:", paste(refused, collapse = "  "))
                          },
                          if (bad) utils::tail(log, 40L)))
}

passed_store <- function() file.path(git("rev-parse", "--git-common-dir"), "before-push-tests")

# What a run of a test file under a condition depends on: every file of the
# commit but the other test files, the guides to contributors and the checks,
# with the code that sets the condition. "" for a test that reads those too.
# Asked once for each R.
r_versions <- new.env()
r_version <- function(rscript) {
  if (is.null(r_versions[[rscript]])) {
    said <- suppressWarnings(system2(rscript, c("-e", shQuote("cat(R.version.string)")), stdout = TRUE, stderr = FALSE))
    r_versions[[rscript]] <- paste(said, collapse = " ")
  }
  r_versions[[rscript]]
}

passed_key <- function(path, condition, tree) {
  if (path %in% rule_tests || !file.exists(path)) return("")
  text <- readLines(path, warn = FALSE)
  reads <- "(test_path|file[.]path|normalizePath|list[.]files|readLines|source)[(]\"[.]|getwd[(]|NEWS|_pkgdown"
  names <- unlist(regmatches(text, gregexpr("test-[A-Za-z0-9-]+[.]R\\b", sub("^ *#.*", "", text))))
  if (any(grepl(reads, text)) ||
      any(file.path("tests/testthat", setdiff(names, basename(path))) %in% sub("^[^\t]*\t", "", tree))) return("")
  # Not deparse(), which writes an accented letter as the locale has it.
  code <- function(fun) paste(serialize(body(fun), NULL, version = 2L), collapse = "")
  f <- tempfile()
  on.exit(unlink(f))
  writeLines(c(tree_for(path, tree), condition,
               code(run_one), if (condition == "windows") code(as_windows),
               if (condition %in% c("awkward", "newest")) code(awkward_env),
               if (condition %in% c("bare", "cran")) code(bare_library),
               if (condition == "cran") code(cran_path), R.version.string,
               if (condition %in% names(other_r)) r_version(Sys.getenv(other_r[[condition]]))), f)
  unname(tools::md5sum(f))
}

# The tests of these scripts, before anything that depends on them.
# The tests of these checks, and those of the repository's rules, which read the
# whole package: any change can break one. They take seconds, so they come first.
check_own_tests <- function() {
  got <- lapply(c("tests/testthat/test-pr-checks.R", rule_tests), run_one, "plain")
  for (g in got) cat(g$out, sep = "\n")
  any(vapply(got, function(g) g$bad, NA))
}

test_files <- function() grep("/test-[^/]*[.]R$", git("ls-files", "tests/testthat"), value = TRUE)

changed_tests <- function(since, head) {
  files <- git("diff", "--name-only", "--diff-filter=d", paste0(since, "...", head), "--", "tests/testthat")
  grep("/test-[^/]*[.]R$", files, value = TRUE)
}

# What is quick and finds a fault before GitHub does: the test files changed since
# the last push, on the newest and the oldest R, and those GitHub leaves out.
# GitHub runs the whole suite on seven machines in the time a few files take here,
# so the rest is left to it. `full` makes every run, for a case it cannot show.
check_changed_tests <- function(base, head, full = FALSE) {
  files <- changed_tests(if (full) base else last_push(base), head)
  code <- git("diff", "--name-only", paste0(base, "...", head), "--", "R", "inst", "DESCRIPTION", "NAMESPACE")
  rest <- if (!length(code)) character(0) else if (full) test_files() else only_here(test_files())
  rest <- setdiff(rest, c(files, rule_tests))
  other <- names(other_r)[nzchar(Sys.getenv(other_r))]
  # Every file runs on the newest R in the odd folder. A run on this R in that
  # folder would show no more. `bare` stays: that R has packages GitHub has not.
  own <- if (!full) "plain" else if ("newest" %in% other) setdiff(conditions, "awkward") else conditions
  jobs <- rbind(expand.grid(path = files, condition = own, stringsAsFactors = FALSE),
                data.frame(path = rest, condition = rep("plain", length(rest))))
  bare <- if (full && length(files)) bare_library()
  cran <- intersect(files, cran_files())
  if (length(cran) && is.null(bare)) bare <- bare_library()
  jobs <- rbind(jobs, data.frame(path = cran, condition = rep("cran", length(cran))))
  libs <- list()
  for (which in other) {
    if (!length(files)) next
    libs[[which]] <- library_for(Sys.getenv(other_r[[which]]))
    jobs <- rbind(jobs, data.frame(path = files, condition = which))
  }
  # What finds most comes first, so that it is known early.
  first <- c("newest", "oldest", "cran")
  jobs <- jobs[order(match(jobs$condition, first, nomatch = 4L)), , drop = FALSE]
  # A run that passed on the very same files is not made again.
  store <- passed_store()
  tree <- git("ls-tree", "-r", head)
  keys <- vapply(seq_len(nrow(jobs)), function(i) passed_key(jobs$path[i], jobs$condition[i], tree), "")
  done <- nzchar(keys) & keys %in% (if (file.exists(store)) readLines(store))
  if (any(done)) cat(sprintf("%d of %d test runs passed before on the same files.\n", sum(done), length(done)))
  jobs <- jobs[!done, , drop = FALSE]
  keys <- keys[!done]
  if (!nrow(jobs)) return(FALSE)
  got <- parallel::mclapply(seq_len(nrow(jobs)), function(i) {
    out <- run_one(jobs$path[i], jobs$condition[i], bare, libs)
    if (!out$bad && nzchar(keys[i])) cat(paste0(keys[i], "\n"), file = store, append = TRUE)
    # Said at once, so that the first failure can be looked at while the rest run.
    if (out$bad) message(out$out[1])
    out
  }, mc.cores = min(max(3L, parallel::detectCores()), nrow(jobs)), mc.preschedule = FALSE)
  # A run that ended without a result has failed.
  lost <- !vapply(got, is.list, NA)
  got[lost] <- lapply(which(lost), function(i) {
    list(bad = TRUE, out = c(paste("FAIL", jobs$condition[i], jobs$path[i], "gave no result:"), format(got[[i]])))
  })
  for (g in got) cat(g$out, sep = "\n")
  any(vapply(got, function(g) !is.list(g) || g$bad, NA))
}

# A pull request that conflicts with main gets no new checks on GitHub, and one
# that is only behind is checked against an old main. The base is fetched, so
# what is compared with is main as it is now.
check_current <- function(base, head) {
  if (startsWith(base, "origin/")) {
    branch <- sub("^origin/", "", base)
    got <- system2("git", c("fetch", "--quiet", "origin",
                            shQuote(sprintf("+refs/heads/%s:refs/remotes/origin/%s", branch, branch))))
    if (got != 0L) {
      cat("FAIL could not fetch", base, "so whether the branch is up to date is not known\n")
      return(TRUE)
    }
  }
  if (system2("git", c("merge-base", "--is-ancestor", shQuote(base), shQuote(head))) == 0L) {
    cat("ok   the branch holds the newest", base, "\n")
    return(FALSE)
  }
  cat("FAIL the branch does not hold the newest", base, "\n     run: git merge", base, "\n")
  TRUE
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% 2:3 || length(args) == 3L && args[3] != "full") {
    stop("Usage: Rscript dev/ci/before-push.R <base> <head> [full]", call. = FALSE)
  }
  if (length(git("status", "--porcelain"))) stop("Commit or stash your changes first.", call. = FALSE)
  if (!identical(git("rev-parse", args[2]), git("rev-parse", "HEAD"))) {
    stop("Check out <head> first: its files are installed and tested.", call. = FALSE)
  }
  # rmarkdown takes LC_ALL away before it calls pandoc, which then goes by LANG
  # alone and cannot open a file in a folder with an accent when LANG is unset.
  if (!nzchar(Sys.getenv("LANG"))) Sys.setenv(LANG = Sys.getenv("LC_ALL", "C.UTF-8"))
  # First, and alone: every later check compares with the base.
  if (check_current(args[1], args[2])) quit(status = 1L)
  # In the folder all worktrees of a clone share. It holds the commits that
  # passed lately, so one worktree's pass does not undo another's.
  # A fault of the setup looks like a fault of the package, half an hour later.
  if (check_versions() || check_setup()) {
    cat("Set up this machine first: see \"Before the long run\" in dev/skills/before-push/SKILL.md.\n")
    quit(status = 1L)
  }
  stamp <- file.path(git("rev-parse", "--git-common-dir"), "before-push-passed")
  passed <- if (file.exists(stamp)) readLines(stamp) else character(0)
  install_here()
  bad <- c(known = check_known(args[1], args[2]), races = check_races(),
           cleanups = check_cleanups(),
           `newest R` = check_newest(), `oldest R` = check_oldest(),
           layers = check_layers())
  for (m in c("tests", "deps", "lint", "namespace", "commits", "dashes")) {
    cat("--", m, "\n")
    bad[m] <- system2("Rscript", c("dev/ci/pr-checks.R", m, args[1:2])) != 0L
  }
  # The test runs take long, so they start only when all that is quick has passed.
  if (!any(bad)) bad["tests of the checks"] <- check_own_tests()
  if (any(bad)) {
    cat("The test runs were not started.\n")
  } else {
    bad["changed tests"] <- check_changed_tests(args[1], args[2], full = length(args) == 3L)
  }
  if (any(bad)) {
    cat("Do not push. Failed:", paste(names(bad)[bad], collapse = ", "), "\n")
  } else {
    writeLines(utils::tail(unique(c(passed, git("rev-parse", "HEAD"))), 20L), stamp)
    cat("Passed. Now the checks by eye: CONTRIBUTING.md, \"Before every push\".\n")
  }
  quit(status = as.integer(any(bad)))
}
