# hr_draft_patch(): the patch applies whatever the person's git settings and
# file names are, and holds the text given.

fix2_patch_repo <- function(files) {
  repo <- tempfile("repo-")
  dir.create(file.path(repo, "R"), recursive = TRUE)
  # The same bytes everywhere: writeLines() ends lines the Windows way there.
  for (p in names(files)) {
    writeBin(charToRaw(paste0(paste(files[[p]], collapse = "\n"), "\n")), file.path(repo, p))
  }
  repo
}

# Whether `git apply` takes the patch in a copy of the repository, and what
# the files hold after it.
fix2_patch_apply <- function(repo, patch) {
  copy <- tempfile("copy-")
  dir.create(copy)
  on.exit(unlink(copy, recursive = TRUE))
  file.copy(list.files(repo, full.names = TRUE), copy, recursive = TRUE)
  # git on Windows does not put a file where an empty folder is.
  if (.Platform$OS.type == "windows") {
    for (d in list.dirs(copy, recursive = FALSE)) if (!length(list.files(d))) unlink(d, recursive = TRUE)
  }
  res <- suppressWarnings(system2("git", c("-C", shQuote(copy), "apply",
                                           shQuote(normalizePath(patch))),
                                  stdout = TRUE, stderr = TRUE))
  files <- list.files(copy, recursive = TRUE)
  list(ok = is.null(attr(res, "status")), said = res,
       files = stats::setNames(lapply(file.path(copy, files), readLines, warn = FALSE,
                                      encoding = "UTF-8"), files))
}

fix2_with_git_config <- function(lines, code) {
  cfg <- tempfile("gitconfig-")
  writeLines(lines, cfg)
  old <- Sys.getenv("GIT_CONFIG_GLOBAL", unset = NA)
  Sys.setenv(GIT_CONFIG_GLOBAL = cfg)
  on.exit({
    if (is.na(old)) Sys.unsetenv("GIT_CONFIG_GLOBAL") else Sys.setenv(GIT_CONFIG_GLOBAL = old)
    unlink(cfg)
  })
  force(code)
}

test_that("the person's git prefix settings do not reach the patch", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  files <- list("R/x.R" = "f <- function() 2\n", "R/y.R" = "g <- function() 1\n")
  plain <- readLines(hr_draft_patch(files, repo, drafts, "plain", "why"))
  settings <- list(noprefix = c("[diff]", "\tnoprefix = true"),
                   mnemonic = c("[diff]", "\tmnemonicPrefix = true"),
                   prefixes = c("[diff]", "\tsrcPrefix = x/", "\tdstPrefix = y/"),
                   quoted = c("[core]", "\tquotePath = true", "[color]", "\tdiff = always"))
  for (s in names(settings)) {
    path <- fix2_with_git_config(settings[[s]], hr_draft_patch(files, repo, drafts, s, "why"))
    patch <- readLines(path)
    expect_identical(patch, plain, info = s)
    expect_true("diff --git a/R/x.R b/R/x.R" %in% patch, info = s)
    expect_true("--- a/R/x.R" %in% patch, info = s)
    expect_true("+++ b/R/x.R" %in% patch, info = s)
    expect_true("+++ b/R/y.R" %in% patch, info = s)
    expect_false(any(grepl("old/|new/", grep("^(diff|---|\\+\\+\\+) ", patch, value = TRUE))),
                 info = s)
    expect_true(fix2_patch_apply(repo, path)$ok, info = s)
  }
})

test_that("a file name that is not ASCII, or has a space or a quote, gives a patch that applies", {
  skip_if(!nzchar(Sys.which("git")))
  skip_on_os("windows")
  skip_if(!l10n_info()[["UTF-8"]])
  odd <- c("R/café file.R", "R/it\"s.R", "R/a b/new/x.R")
  repo <- fix2_patch_repo(list())
  dir.create(file.path(repo, "R", "a b", "new"), recursive = TRUE)
  for (p in odd) writeLines("f <- function() 1", file.path(repo, p))
  skip_if(!all(file.exists(file.path(repo, odd))))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  files <- stats::setNames(rep(list("f <- function() 2\n"), length(odd)), odd)
  path <- hr_draft_patch(files, repo, drafts, "odd", "why")
  patch <- readLines(path, encoding = "UTF-8")
  expect_true("diff --git a/R/café file.R b/R/café file.R" %in% patch)
  expect_true("--- a/R/café file.R\t" %in% patch)
  expect_true("diff --git a/R/a b/new/x.R b/R/a b/new/x.R" %in% patch)
  expect_true("--- \"a/R/it\\\"s.R\"" %in% patch)
  expect_true("+++ \"b/R/it\\\"s.R\"" %in% patch)
  expect_false(any(grepl("\\\\303", patch)))
  res <- fix2_patch_apply(repo, path)
  expect_true(res$ok, info = paste(res$said, collapse = "\n"))
  expect_identical(unique(unname(unlist(res$files))), "f <- function() 2")
})

test_that("content that looks like a header line is kept as given", {
  skip_if(!nzchar(Sys.which("git")))
  old <- c("f <- function() 1", "-- a/old/R/x.R is a comment", "++ b/new/drop this",
           "diff --git a/old/R/x.R b/new/R/x.R")
  new <- c("f <- function() 2", "++ b/new/keep this", "-- a/old/add this",
           "diff --git a/new/R/q.R b/new/R/q.R", "@@ not a hunk", "--- a/old/context")
  repo <- fix2_patch_repo(list("R/x.R" = old, "R/gone.R" = c("-- a/old/R/gone.R", "@@ x")))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  path <- hr_draft_patch(list("R/x.R" = paste0(paste(new, collapse = "\n"), "\n"),
                              "R/new.R" = "++ b/new/R/new.R\n-- a/old/R/new.R\n",
                              "R/gone.R" = NULL),
                         repo, drafts, "body", "why")
  patch <- readLines(path)
  expect_true("--- a/old/R/x.R is a comment" %in% patch)
  expect_true("+++ b/new/keep this" %in% patch)
  expect_true("+++ b/new/R/new.R" %in% patch)
  expect_true("--- a/old/R/gone.R" %in% patch)
  expect_true("-diff --git a/old/R/x.R b/new/R/x.R" %in% patch)
  expect_true("+diff --git a/new/R/q.R b/new/R/q.R" %in% patch)
  # Each file has one header, with the scratch folders taken out.
  expect_identical(sum(startsWith(patch, "diff --git ")), 3L)
  expect_true(all(c("diff --git a/R/x.R b/R/x.R", "diff --git a/R/new.R b/R/new.R",
                    "diff --git a/R/gone.R b/R/gone.R", "--- a/R/x.R", "+++ b/R/x.R",
                    "+++ b/R/new.R", "--- a/R/gone.R") %in% patch))
  res <- fix2_patch_apply(repo, path)
  expect_true(res$ok, info = paste(res$said, collapse = "\n"))
  expect_identical(res$files[["R/x.R"]], new)
  expect_identical(res$files[["R/new.R"]], c("++ b/new/R/new.R", "-- a/old/R/new.R"))
  expect_false("R/gone.R" %in% names(res$files))
})

test_that("a path that names a folder, or lies under a file, is refused", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  expect_error(hr_draft_patch(list("R" = "x\n"), repo, drafts, "d1", "why"),
               "not a folder: R", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R" = NULL), repo, drafts, "d2", "why"),
               "not a folder", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("fresh/" = "x\n"), repo, drafts, "d3", "why"),
               "not a folder", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R/x.R/y.R" = "x\n"), repo, drafts, "d4", "why"),
               "under a file", class = "gr_bad_setting")
  expect_false(dir.exists(drafts))
  # A new file in a new folder is still fine.
  path <- hr_draft_patch(list("fresh/deep/y.R" = "x\n"), repo, drafts, "d5", "why")
  expect_true("+++ b/fresh/deep/y.R" %in% readLines(path))
})

test_that("line ending settings and what git says on stderr stay out of the patch", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  files <- list("R/x.R" = "f <- function() 2\r\n")
  plain <- readLines(hr_draft_patch(files, repo, drafts, "plain", "why"))
  # These settings made git warn about line endings on stderr, and the
  # warning was written into the patch.
  path <- fix2_with_git_config(c("[core]", "\tautocrlf = input", "\tsafecrlf = warn"),
                               hr_draft_patch(files, repo, drafts, "crlf", "why"))
  patch <- readLines(path)
  expect_false(any(grepl("^warning", patch)))
  expect_true(startsWith(patch[[1]], "diff --git "))
  expect_identical(patch, plain)
  # The carriage return of the proposed line is in the patch.
  bytes <- readBin(path, "raw", file.size(path))
  expect_true(any(bytes == as.raw(13L)))
})

test_that("a drafted patch is the same as before for plain names and content", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- fix2_patch_repo(list("R/x.R" = c("f <- function() 1", "g <- 2")))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  path <- hr_draft_patch(list("R/x.R" = "f <- function() 2\ng <- 2\n"), repo, drafts, "p", "why")
  patch <- readLines(path)
  expect_identical(patch[-2], c("diff --git a/R/x.R b/R/x.R", "--- a/R/x.R", "+++ b/R/x.R",
                                "@@ -1,2 +1,2 @@", "-f <- function() 1", "+f <- function() 2",
                                " g <- 2"))
  expect_match(patch[[2]], "^index [0-9a-f]+\\.\\.[0-9a-f]+ 100644$")
})

test_that("the person's hunk settings do not reach the patch", {
  skip_if(!nzchar(Sys.which("git")))
  old <- c("a", "", "b", "c", "d", "e", letters, "", "z")
  new <- old
  new[c(4L, 19L)] <- c("C", "MM")
  repo <- fix2_patch_repo(list("R/x.R" = old))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  files <- list("R/x.R" = paste0(paste(new, collapse = "\n"), "\n"))
  plain <- readLines(hr_draft_patch(files, repo, drafts, "plain", "why"))
  # Three lines of context around each change, as git gives by default.
  expect_true(all(c("@@ -1,7 +1,7 @@", " b", "-c", "+C", " d") %in% plain))
  settings <- list(context0 = c("[diff]", "\tcontext = 0"),
                   context9 = c("[diff]", "\tcontext = 9"),
                   joined = c("[diff]", "\tinterHunkContext = 20"),
                   algorithm = c("[diff]", "\talgorithm = patience"),
                   abbrev = c("[core]", "\tabbrev = 20"),
                   blank = c("[diff]", "\tsuppressBlankEmpty = true"),
                   indent = c("[diff]", "\tindentHeuristic = false"))
  for (s in names(settings)) {
    path <- fix2_with_git_config(settings[[s]], hr_draft_patch(files, repo, drafts, s, "why"))
    expect_identical(readLines(path), plain, info = s)
    res <- fix2_patch_apply(repo, path)
    expect_true(res$ok, info = paste(c(s, res$said), collapse = "\n"))
    expect_identical(res$files[["R/x.R"]], new, info = s)
  }
  # GIT_DIFF_OPTS in the environment asks for the same thing as diff.context.
  was <- Sys.getenv("GIT_DIFF_OPTS", unset = NA)
  Sys.setenv(GIT_DIFF_OPTS = "--unified=0")
  on.exit(if (is.na(was)) Sys.unsetenv("GIT_DIFF_OPTS") else Sys.setenv(GIT_DIFF_OPTS = was),
          add = TRUE)
  path <- hr_draft_patch(files, repo, drafts, "env", "why")
  expect_identical(readLines(path), plain)
  expect_true(fix2_patch_apply(repo, path)$ok)
  expect_identical(Sys.getenv("GIT_DIFF_OPTS"), "--unified=0")
})

test_that("a file may take the place of a folder, and a folder of a file, in one patch", {
  skip_if(!nzchar(Sys.which("git")))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  dir.create(file.path(repo, "empty"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE))
  # A deleted file becomes a folder.
  path <- hr_draft_patch(list("R/x.R" = NULL, "R/x.R/y.R" = "x\n"), repo, drafts, "r1", "why")
  res <- fix2_patch_apply(repo, path)
  expect_true(res$ok, info = paste(res$said, collapse = "\n"))
  expect_identical(res$files, list("R/x.R/y.R" = "x"))
  # The order of the entries does not matter.
  path <- hr_draft_patch(list("R/x.R/y.R" = "x\n", "R/x.R" = NULL), repo, drafts, "r2", "why")
  expect_true(fix2_patch_apply(repo, path)$ok)
  # A folder whose files are all deleted becomes a file.
  path <- hr_draft_patch(list("R/x.R" = NULL, "R" = "x\n"), repo, drafts, "r3", "why")
  res <- fix2_patch_apply(repo, path)
  expect_true(res$ok, info = paste(res$said, collapse = "\n"))
  expect_identical(res$files, list("R" = "x"))
  # So does a folder that holds no file.
  path <- hr_draft_patch(list("empty" = "x\n"), repo, drafts, "r4", "why")
  res <- fix2_patch_apply(repo, path)
  expect_true(res$ok, info = paste(res$said, collapse = "\n"))
  expect_identical(res$files[["empty"]], "x")
  # A folder with a file left in it, or a file that stays, is still in the way.
  writeLines("g <- 1", file.path(repo, "R", ".hidden.R"))
  expect_error(hr_draft_patch(list("R/x.R" = NULL, "R" = "x\n"), repo, drafts, "r5", "why"),
               "not a folder: R", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R/x.R" = "f <- function() 2\n", "R/x.R/y.R" = "x\n"),
                              repo, drafts, "r6", "why"),
               "under a file", class = "gr_bad_setting")
  expect_false(any(file.exists(file.path(drafts, c("r5.patch", "r6.patch")))))
})

test_that("a patch drafted in a C locale holds the text it was given", {
  skip_if(!nzchar(Sys.which("git")), "git is not installed")
  repo <- fix2_patch_repo(list("R/f.R" = "x"))
  drafts <- tempfile("drafts-")
  withr::defer(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  cafe <- as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9))
  # Latin-1 bytes with no label cannot be read, so they stay as they are.
  other <- as.raw(c(0x63, 0x61, 0x66, 0xe9))
  patch <- withr::with_locale(c(LC_CTYPE = "C"), {
    hr_draft_patch(list("R/f.R" = rawToChar(c(cafe, as.raw(10L), other, as.raw(10L)))), repo,
                   drafts, "a", why = rawToChar(cafe))
  })
  has <- function(path, bytes) {
    grepl(paste(bytes, collapse = " "), paste(readBin(path, "raw", file.size(path)), collapse = " "),
          fixed = TRUE)
  }
  expect_true(has(patch, c(as.raw(c(0x0a, 0x2b)), cafe, as.raw(0x0a))))
  expect_true(has(patch, c(as.raw(c(0x0a, 0x2b)), other, as.raw(0x0a))))
  expect_true(has(file.path(drafts, "a.json"), cafe))
})

test_that("a path may not leave the repository by backslashes either", {
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  for (p in c("..\\..\\target.txt", "R\\..\\..\\target.txt", "R/..\\../target.txt", "R\\..",
              "\\target.txt", "\\\\server\\share\\target.txt", "~\\target.txt")) {
    expect_error(hr_draft_patch(stats::setNames(list("text\n"), p), repo, drafts, "out", "why"),
                 "must stay inside the repository", class = "gr_bad_setting", info = p)
  }
  expect_false(dir.exists(drafts))
})

test_that("a path given twice is refused, also when it is written in two ways", {
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  expect_error(hr_draft_patch(list("R/x.R" = "a\n", "R/x.R" = "b\n"), repo, drafts, "twice", "why"),
               "more than once: R/x.R", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R/x.R" = "a\n", "./R//x.R" = NULL), repo, drafts, "twice", "why"),
               "more than once", class = "gr_bad_setting")
  expect_false(dir.exists(drafts))
})

test_that("the person's git attributes do not reach the patch", {
  repo <- fix2_patch_repo(list("f.R" = "x"))
  drafts <- tempfile("drafts-")
  home <- tempfile("home-")
  on.exit(unlink(c(repo, drafts, home), recursive = TRUE, expand = FALSE))
  files <- list("f.R" = "y\n")
  plain <- readLines(hr_draft_patch(files, repo, drafts, "plain", "why"))
  expect_true("+y" %in% plain)
  # The file git reads with no setting at all, and one a setting names.
  dir.create(file.path(home, "git"), recursive = TRUE)
  own <- file.path(home, "git", "attributes")
  writeLines("*.R -diff", own)
  withr::with_envvar(c(XDG_CONFIG_HOME = home), {
    expect_identical(readLines(hr_draft_patch(files, repo, drafts, "default", "why")), plain)
  })
  set <- c("[core]", paste0("\tattributesFile = ", normalizePath(own, winslash = "/")))
  path <- fix2_with_git_config(set, hr_draft_patch(files, repo, drafts, "set", "why"))
  expect_identical(readLines(path), plain)
  withr::with_envvar(c(GIT_ATTR_NOSYSTEM = NA), {
    hr_draft_patch(files, repo, drafts, "env", "why")
    expect_identical(Sys.getenv("GIT_ATTR_NOSYSTEM", unset = NA), NA_character_)
  })
})

# Make a link, or say that this machine makes none.
fix2_link <- function(to, at) isTRUE(suppressWarnings(file.symlink(to, at)))

test_that("a path through a linked folder is refused, and nothing outside is copied", {
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  out <- tempfile("out-")
  dir.create(out)
  writeLines("SECRET=1", file.path(out, "s.txt"))
  drafts <- tempfile("drafts-")
  at <- tempfile("link-")
  on.exit(unlink(c(repo, out, drafts, at), recursive = TRUE, expand = FALSE))
  if (!fix2_link(out, file.path(repo, "lnk"))) return(expect_true(TRUE))
  for (files in list(list("lnk/s.txt" = "z\n"), list("lnk/s.txt" = NULL), list("R/../lnk" = NULL),
                     list("lnk" = NULL, "lnk/s.txt" = "z\n"), list("lnk/new/deep.txt" = "z\n"))) {
    expect_error(hr_draft_patch(files, repo, drafts, "out", "why"), class = "gr_bad_setting",
                 info = names(files)[1])
  }
  expect_error(hr_draft_patch(list("./lnk//s.txt" = "z\n"), repo, drafts, "out", "why"),
               "through a link", class = "gr_bad_setting")
  expect_false(dir.exists(drafts))
  # The repository's own folder may be a link.
  expect_true(fix2_link(repo, at))
  path <- hr_draft_patch(list("R/x.R" = "f <- 2\n"), at, drafts, "ok", "why")
  expect_true("+f <- 2" %in% readLines(path))
})

test_that("a deletion of a file that is not there is refused", {
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  dir.create(file.path(repo, "empty"))
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  expect_error(hr_draft_patch(list("R/x.R" = "y\n", "nosuch.R" = NULL), repo, drafts, "a", "why"),
               "not in the repository: nosuch.R", class = "gr_bad_setting")
  expect_error(hr_draft_patch(list("R/x.R" = "y\n", "empty" = NULL), repo, drafts, "a", "why"),
               "not in the repository: empty", class = "gr_bad_setting")
  # A folder with files in it keeps its own message.
  expect_error(hr_draft_patch(list("R" = NULL), repo, drafts, "a", "why"), "not a folder: R",
               class = "gr_bad_setting")
  expect_false(dir.exists(drafts))
})

test_that("a draft that deletes or replaces a link applies, and leaves what it leads to alone", {
  # Windows keeps no links in most checkouts, and the copy is drafted there.
  if (.Platform$OS.type == "windows") return(expect_true(TRUE))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1", "f.R" = "x"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  Sys.chmod(file.path(repo, "f.R"), "0555")
  links <- c(file = "f.R", folder = "R", gone = "nowhere")
  apply <- function(patch) {
    system2("git", c("-C", shQuote(repo), "apply", shQuote(normalizePath(patch))),
            stdout = FALSE, stderr = FALSE)
  }
  for (n in names(links)) {
    at <- file.path(repo, "g.R")
    expect_true(fix2_link(links[[n]], at))
    path <- hr_draft_patch(list("g.R" = NULL), repo, drafts, paste0("del-", n), "why")
    expect_true("deleted file mode 120000" %in% readLines(path), info = n)
    expect_identical(apply(path), 0L, info = n)
    expect_identical(Sys.readlink(at), NA_character_, info = n)
    expect_true(fix2_link(links[[n]], at))
    path <- hr_draft_patch(list("g.R" = "new\n"), repo, drafts, paste0("new-", n), "why")
    expect_true("new file mode 100644" %in% readLines(path), info = n)
    expect_identical(apply(path), 0L, info = n)
    expect_identical(Sys.readlink(at), "", info = n)
    expect_identical(readLines(at), "new")
    unlink(at)
  }
  expect_identical(readLines(file.path(repo, "f.R")), "x")
  expect_identical(format(file.mode(file.path(repo, "f.R"))), "555")
  expect_true(file.exists(file.path(repo, "R", "x.R")))
})

test_that("a draft that deletes or replaces a binary file applies", {
  repo <- fix2_patch_repo(list("f.R" = "x"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  png <- as.raw(c(0x89, 0x50, 0x4e, 0x47, 0:255, 0:255))
  for (new in list(NULL, "now text\n")) {
    writeBin(png, file.path(repo, "x.png"))
    name <- if (is.null(new)) "gone" else "text"
    path <- hr_draft_patch(list("x.png" = new, "f.R" = "y\n"), repo, drafts, name, "why")
    got <- readLines(path)
    expect_true("GIT binary patch" %in% got, info = name)
    expect_false(any(grepl("(a/old|b/new)/", got)), info = name)
    # The text file's part is what it is alone.
    alone <- readLines(hr_draft_patch(list("f.R" = "y\n"), repo, drafts, paste0(name, "-alone"), "why"))
    expect_identical(utils::head(got, length(alone)), alone)
    said <- suppressWarnings(system2("git", c("-C", shQuote(repo), "apply", shQuote(normalizePath(path))),
                                     stdout = TRUE, stderr = TRUE))
    expect_null(attr(said, "status"), info = paste(said, collapse = "\n"))
    at <- file.path(repo, "x.png")
    if (is.null(new)) expect_false(file.exists(at)) else expect_identical(readLines(at), "now text")
    writeBin(charToRaw("x\n"), file.path(repo, "f.R"))
  }
})

test_that("a draft does not replace an earlier one of its name", {
  repo <- fix2_patch_repo(list("f.R" = "x"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, expand = FALSE))
  path <- hr_draft_patch(list("f.R" = "b\n"), repo, drafts, "fix", "one")
  record <- file.path(drafts, "fix.json")
  held <- list(readLines(path), readLines(record))
  expect_error(hr_draft_patch(list("f.R" = "c\n"), repo, drafts, "fix", "two"),
               "already", class = "gr_bad_setting")
  expect_identical(list(readLines(path), readLines(record)), held)
  # Either file is enough, and with both gone the name is free.
  unlink(path)
  expect_error(hr_draft_patch(list("f.R" = "c\n"), repo, drafts, "fix", "two"),
               "already", class = "gr_bad_setting")
  unlink(record)
  expect_true("+c" %in% readLines(hr_draft_patch(list("f.R" = "c\n"), repo, drafts, "fix", "two")))
})

test_that("the copies of a read-only file are removed where unlink() needs force", {
  # unlink() as it is on Windows: a read-only file stays unless `force`.
  work <- NULL
  fn <- hr_draft_patch
  environment(fn) <- list2env(list(unlink = function(x, recursive = FALSE, force = FALSE, ...) {
    if (recursive) work <<- c(work, x)
    files <- list.files(x, recursive = TRUE, all.files = TRUE, full.names = TRUE)
    closed <- bitwAnd(as.integer(file.mode(files)), strtoi("200", 8L)) == 0L
    if (!force && any(closed)) return(1L)
    base::unlink(x, recursive = recursive, force = force, ...)
  }), parent = asNamespace("harnessr"))
  repo <- fix2_patch_repo(list("R/x.R" = "f <- function() 1"))
  drafts <- tempfile("drafts-")
  on.exit(unlink(c(repo, drafts), recursive = TRUE, force = TRUE, expand = FALSE))
  Sys.chmod(file.path(repo, "R", "x.R"), "0444", use_umask = FALSE)
  fn(list("R/x.R" = "f <- function() 2\n"), repo, drafts, "a", "why")
  expect_length(work, 1L)
  left <- dir.exists(work)
  unlink(work, recursive = TRUE, force = TRUE, expand = FALSE)
  expect_false(left)
})
