# core-improve-patch.R: stage 3 of self-improvement. A change to code is a
# draft patch for a person to review, written to a folder of drafts and
# never applied.
#
# The repository is only read: the patch is a unified diff against its
# files as they are, written with a record of what it is for into the
# drafts folder the caller names. A draft of a tool needs its tests in the
# same patch and is written only when the run configuration allows tool
# drafts, since a model may not register a module itself.

#' Draft a code change as a patch, without applying it
#'
#' `hr_draft_patch()` writes a proposed change to files of a repository as a
#' unified diff, `<name>.patch`, and a record of it, `<name>.json`, into
#' `dir`. It reads the repository and writes nothing else: the patch is for
#' a person to review and apply with `git apply`, or not. It needs the git
#' program on the PATH, and stops with an error of class `gr_bad_setting`
#' without it.
#'
#' A draft of a tool (`kind = "tool"`) is written only with
#' `allow_tools = TRUE`, which a run configuration's `improve.propose_tools`
#' sets when you pass it as `config`, and only with at least one test file
#' under `tests/` in the same patch: a new tool comes with its tests.
#'
#' @param files A named list: each name a path relative to `repo`, each value
#'   the file's proposed content as one string, or `NULL` to delete it, which
#'   must then be a file of the repository. A path may be given once, and may not pass through a link to a folder.
#' @param repo The repository's folder.
#' @param dir The drafts folder to write into. Created when missing.
#' @param name The draft's name: letters, digits, `-` and `_`. A name that a
#'   draft in `dir` already has is refused: choose another, or delete the old
#'   draft's two files.
#' @param why One sentence on what the change is for.
#' @param kind `"code"` or `"tool"`.
#' @param allow_tools Whether tool drafts are allowed. When not given, the
#'   `improve.propose_tools` of `config`, or `FALSE` without one.
#' @param proposal An [hr_propose()] proposal the draft belongs to, or
#'   `NULL`.
#' @param config A run configuration from [hr_config()], or `NULL`. Its
#'   `improve.propose_tools` sets `allow_tools` when `allow_tools` is not
#'   given.
#' @return The path of the patch, invisibly. The record holds `name`, `why`,
#'   `kind`, the files, the proposal's hash when given, and the patch's hash.
#' @seealso [hr_propose()], [hr_gate()],
#'   `vignette("experiments")`, section "Draft patches"
#' @family harness
#' @export
#' @examplesIf nzchar(Sys.which("git"))
#' repo <- tempfile("repo-")
#' dir.create(repo)
#' writeLines("f <- function(x) x + 1", file.path(repo, "f.R"))
#' drafts <- tempfile("drafts-")
#' path <- hr_draft_patch(list("f.R" = "f <- function(x) x + 2\n"), repo, drafts,
#'                        "add-two", why = "f should add two.")
#' cat(readLines(path), sep = "\n")
#' unlink(c(repo, drafts), recursive = TRUE)
hr_draft_patch <- function(files, repo, dir, name, why, kind = c("code", "tool"),
                           allow_tools = FALSE, proposal = NULL, config = NULL) {
  plain_args()
  kind <- match.arg(kind)
  if (!is.null(config)) {
    config_check(config)
    if (missing(allow_tools)) allow_tools <- isTRUE(config$values[["improve.propose_tools"]])
  }
  if (!is.list(files) || !length(files) || is.null(names(files)) || any(!nzchar(names(files)))) {
    gr_abort("`files` must be a named list of paths and their proposed content.",
             class = "gr_bad_setting")
  }
  if (!is.character(repo) || length(repo) != 1L || !dir.exists(repo)) {
    gr_abort("`repo` must be an existing folder.", class = "gr_bad_setting")
  }
  if (!is.character(name) || length(name) != 1L || !grepl("^[A-Za-z0-9_-]{1,80}$", name)) {
    gr_abort("`name` must be letters, digits, `-` and `_`.", class = "gr_bad_setting")
  }
  if (!is_nonblank(why)) gr_abort("`why` must say what the change is for.", class = "gr_bad_setting")
  if (!is.logical(allow_tools) || length(allow_tools) != 1L || is.na(allow_tools)) {
    gr_abort("`allow_tools` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.null(proposal) && !inherits(proposal, "hr_proposal")) {
    gr_abort("`proposal` must come from hr_propose(), or be NULL.", class = "gr_bad_setting")
  }
  paths <- names(files)
  # A backslash separates folders on Windows as a slash does, so both are read
  # as one, on every system; elsewhere it may be part of a name.
  bad <- paths[grepl("^([/\\\\]|~|[A-Za-z]:)", paths) | grepl("(^|[/\\\\])\\.\\.([/\\\\]|$)", paths)]
  if (length(bad)) {
    gr_abort(sprintf("A path must stay inside the repository: %s.", paste(bad, collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (.Platform$OS.type == "windows") names(files) <- paths <- gsub("\\", "/", paths, fixed = TRUE)
  # Only the first of two entries would be drafted.
  twice <- paths[duplicated(patch_path_key(paths))]
  if (length(twice)) {
    gr_abort(sprintf("A path is given more than once: %s.", paste(unique(twice), collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (kind == "tool") {
    if (!allow_tools) {
      gr_abort(paste("Tool drafts are off: they are written only when the run configuration's",
                     "improve.propose_tools is TRUE."), class = "gr_bad_setting")
    }
    if (!any(grepl("^tests/", paths) & !vapply(files, is.null, logical(1)))) {
      gr_abort("A tool draft needs at least one test file under tests/ in the same patch.",
               class = "gr_bad_setting")
    }
  }
  for (v in files) {
    if (!is.null(v) && !(is.character(v) && length(v) == 1L && !is.na(v))) {
      gr_abort("Each file's content must be one string, or NULL to delete it.",
               class = "gr_bad_setting")
    }
  }
  # A path the same call deletes is no longer in the way: a file may take
  # the place of a folder whose files are all deleted, and a folder the
  # place of a deleted file.
  deleted <- patch_path_key(paths[vapply(files, is.null, logical(1))])
  dirs <- paths[grepl("/$", paths) |
                  vapply(paths, function(p) patch_folder_kept(repo, p, deleted), logical(1))]
  if (length(dirs)) {
    gr_abort(sprintf("A path must name a file, not a folder: %s.", paste(dirs, collapse = ", ")),
             class = "gr_bad_setting")
  }
  under <- paths[vapply(paths, function(p) patch_under_file(repo, p, deleted), logical(1))]
  if (length(under)) {
    gr_abort(sprintf("A path may not lie under a file of the repository: %s.",
                     paste(under, collapse = ", ")), class = "gr_bad_setting")
  }
  linked <- paths[vapply(paths, function(p) patch_through_link(repo, p, deleted), logical(1))]
  if (length(linked)) {
    gr_abort(sprintf("A path may not pass through a link of the repository: %s.",
                     paste(linked, collapse = ", ")), class = "gr_bad_setting")
  }
  # Skipped, it would still be in the record as part of the draft.
  absent <- paths[vapply(files, is.null, logical(1)) &
                    !vapply(file.path(repo, paths), function(p) {
                      (file.exists(p) && !dir.exists(p)) || path_link(p) != "none"
                    }, logical(1))]
  if (length(absent)) {
    gr_abort(sprintf("A file to delete is not in the repository: %s.",
                     paste(absent, collapse = ", ")), class = "gr_bad_setting")
  }
  # The earlier draft may still wait for a person's review.
  held <- file.path(dir, paste0(name, c(".patch", ".json")))
  if (any(file.exists(held))) {
    gr_abort(sprintf(paste0("There is already a draft named '%s' in `dir`. Choose another name, or ",
                            "delete its files: %s."), name,
                     paste(held[file.exists(held)], collapse = ", ")), class = "gr_bad_setting")
  }
  git <- find_program("git")
  if (!nzchar(git)) gr_abort("Drafting a patch needs git on the PATH.", class = "gr_bad_setting")
  work <- tempfile("draft-")
  # `force`: the copy of a read-only file is read-only, and Windows keeps it.
  on.exit(unlink(work, recursive = TRUE, force = TRUE), add = TRUE)
  for (side in c("old", "new")) dir.create(file.path(work, side), recursive = TRUE)
  for (p in paths) {
    src <- file.path(repo, p)
    link <- patch_is_link(src)
    if (link || (file.exists(src) && !dir.exists(src))) {
      dir.create(dirname(file.path(work, "old", p)), recursive = TRUE, showWarnings = FALSE)
      # A link is a link to git, whatever it leads to: a copy of the file
      # behind it would give a patch for a file that is not there.
      if (link) file.symlink(Sys.readlink(src), file.path(work, "old", p))
      else file.copy(src, file.path(work, "old", p))
    }
    if (!is.null(files[[p]])) {
      dir.create(dirname(file.path(work, "new", p)), recursive = TRUE, showWarnings = FALSE)
      writeBin(charToRaw(readable_utf8(files[[p]])), file.path(work, "new", p))
      # A new file is written without the executable bit, and the patch would
      # then take it from the file it changes. Writable, so it can be removed.
      # A link is replaced by a new file, and has no mode to keep.
      was <- if (link) NA else file.mode(file.path(work, "old", p))
      if (!is.na(was)) Sys.chmod(file.path(work, "new", p), was | as.octmode("200"), use_umask = FALSE)
    }
  }
  # The person's git settings must not shape the patch: the prefixes are
  # always a/ and b/, names are not octal-quoted, line endings are taken as
  # they are, hunks have three lines of context and come from the default
  # algorithm, and no outside diff program runs. Each value fixed here is
  # git's own default, so a plain setup gives the same patch as before.
  # GIT_DIFF_OPTS in the environment beats -U, so it is fixed for the call
  # too: set here, since system2(env = ) does not work on Windows. The same
  # holds for git's attributes, which can make a text file a binary one: an
  # empty file stands in for the person's, which git reads by default, and the
  # machine's is left out. --binary writes a binary file's change in full,
  # since git applies no patch that only says two files differ; a text file's
  # part is the same with it. Messages on stderr stay out of the patch text.
  opts <- Sys.getenv("GIT_DIFF_OPTS", unset = NA)
  on.exit(if (is.na(opts)) Sys.unsetenv("GIT_DIFF_OPTS") else Sys.setenv(GIT_DIFF_OPTS = opts),
          add = TRUE)
  no_attr <- Sys.getenv("GIT_ATTR_NOSYSTEM", unset = NA)
  on.exit(if (is.na(no_attr)) Sys.unsetenv("GIT_ATTR_NOSYSTEM")
          else Sys.setenv(GIT_ATTR_NOSYSTEM = no_attr), add = TRUE)
  Sys.setenv(GIT_DIFF_OPTS = "--unified=3", GIT_ATTR_NOSYSTEM = "1")
  attributes_file <- file.path(work, "attributes")
  file.create(attributes_file)
  attributes_file <- normalizePath(attributes_file, winslash = "/")
  err <- tempfile("draft-err-")
  on.exit(unlink(err), add = TRUE)
  # Through a file read as bytes, and written as bytes below: text mode on
  # Windows drops the carriage returns of a line and adds others.
  diff <- tempfile("draft-diff-")
  on.exit(unlink(diff), add = TRUE)
  status <- suppressWarnings(run_program(git, c("-C", shell_arg(work), "-c", "core.quotePath=false",
                                            "-c", "diff.noprefix=false",
                                            "-c", "diff.mnemonicPrefix=false",
                                            "-c", "diff.relative=false",
                                            "-c", "core.autocrlf=false",
                                            "-c", "core.safecrlf=false",
                                            "-c", "core.abbrev=auto",
                                            "-c", "diff.suppressBlankEmpty=false",
                                            "-c", shell_arg(paste0("core.attributesFile=", attributes_file)),
                                            "diff", "--no-index", "--no-color", "--no-renames",
                                            "--no-ext-diff", "--no-textconv", "--binary",
                                            "-U3", "--inter-hunk-context=0",
                                            "--diff-algorithm=myers", "--indent-heuristic",
                                            "--src-prefix=a/", "--dst-prefix=b/", "old", "new"),
                                     stdout = diff, stderr = err))
  if (!status %in% c(0L, 1L)) {
    said <- tryCatch(readLines(err, warn = FALSE), error = function(e) character())
    gr_abort(sprintf("git could not write the patch (status %s): %s", status,
                     paste(utils::head(said, 5L), collapse = " ")), class = "gr_bad_setting")
  }
  # Not readLines(), which takes a carriage return for part of the line's end.
  out <- strsplit(rawToChar(readBin(diff, "raw", file.size(diff))), "\n", fixed = TRUE,
                  useBytes = TRUE)[[1]]
  Encoding(out) <- "unknown"
  out <- patch_strip_scratch(out)
  if (!length(out)) gr_abort("The proposed files are the same as the repository's.",
                             class = "gr_bad_setting")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  patch <- file.path(dir, paste0(name, ".patch"))
  con <- file(patch, open = "wb")
  tryCatch(writeLines(out, con, useBytes = TRUE), finally = close(con))
  record <- list(name = name, why = why, kind = kind, files = paths,
                 proposal_hash = if (!is.null(proposal)) proposal$hash else NULL,
                 patch_hash = hr_hash(paste(out, collapse = "\n")),
                 drafted_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  jsonlite::write_json(json_ready(record), file.path(dir, paste0(name, ".json")), auto_unbox = TRUE,
                       pretty = TRUE, null = "null")
  invisible(patch)
}

# A path as its parts joined by one slash, so that R//x.R and ./R/x.R name
# the same file as R/x.R when paths are compared.
patch_path_key <- function(paths) {
  vapply(strsplit(as.character(paths), "/", fixed = TRUE), function(parts) {
    paste(parts[nzchar(parts) & parts != "."], collapse = "/")
  }, character(1), USE.NAMES = FALSE)
}

# Whether a path lies under something in the repository that is a file, so
# that no patch for it could apply. A file that the same call deletes
# (`deleted`, as keys) is not in the way.
patch_under_file <- function(repo, path, deleted = character()) {
  parts <- strsplit(patch_path_key(path), "/", fixed = TRUE)[[1]]
  if (length(parts) < 2L) return(FALSE)
  for (i in seq_len(length(parts) - 1L)) {
    rel <- paste(parts[seq_len(i)], collapse = "/")
    up <- file.path(repo, rel)
    if (file.exists(up) && !dir.exists(up) && !rel %in% deleted) return(TRUE)
  }
  FALSE
}

# Whether a path is a link, which git keeps as one. Not on Windows, where most
# checkouts hold no links and R reads none: there the file is copied.
patch_is_link <- function(path) {
  .Platform$OS.type != "windows" && path_link(path) != "none"
}

# Whether a folder on the way to a path is a link. It may lead out of the
# repository, and git applies no patch beyond one. A link the same call
# deletes (`deleted`, as keys) is not in the way unless it leads to a folder,
# whose files would be read as the repository's.
patch_through_link <- function(repo, path, deleted = character()) {
  parts <- strsplit(patch_path_key(path), "/", fixed = TRUE)[[1]]
  for (i in seq_len(max(length(parts) - 1L, 0L))) {
    rel <- paste(parts[seq_len(i)], collapse = "/")
    up <- file.path(repo, rel)
    if (path_link(up) != "none" && (dir.exists(up) || !rel %in% deleted)) return(TRUE)
  }
  FALSE
}

# Whether a path names a folder of the repository that still holds a file
# after the call: one not deleted by it (`deleted`, as keys). A patch
# cannot put a file where such a folder is.
patch_folder_kept <- function(repo, path, deleted = character()) {
  at <- file.path(repo, path)
  if (!dir.exists(at) || patch_is_link(at)) return(FALSE)
  key <- patch_path_key(path)
  inside <- list_files(at, recursive = TRUE, all.files = TRUE, no.. = TRUE)
  if (!length(inside)) return(FALSE)
  inside <- patch_path_key(if (nzchar(key)) paste0(key, "/", inside) else inside)
  !all(inside %in% deleted)
}

# Take the scratch folders old/ and new/ out of a diff's header lines, and
# only there. A file's header runs from its "diff --git" line to its first
# hunk, so a line of a file's content that looks like a header is left as it
# is. Works in bytes: a name or a line need not be valid text.
patch_strip_scratch <- function(lines) {
  in_header <- FALSE
  for (i in seq_along(lines)) {
    line <- lines[[i]]
    if (startsWith(line, "diff --git ")) {
      in_header <- TRUE
      lines[[i]] <- patch_strip_git_line(line)
    } else if (!in_header) {
      next
    } else if (startsWith(line, "@@ ") || identical(line, "GIT binary patch")) {
      in_header <- FALSE
    } else if (startsWith(line, "--- ")) {
      lines[[i]] <- patch_strip_name(line, "--- ", "a")
    } else if (startsWith(line, "+++ ")) {
      lines[[i]] <- patch_strip_name(line, "+++ ", "b")
    } else if (startsWith(line, "Binary files ")) {
      in_header <- FALSE
    }
  }
  lines
}

# Drop `n` bytes of a string from byte `from` on, keeping its encoding mark.
patch_drop_bytes <- function(x, from, n) {
  raw <- charToRaw(x)
  out <- rawToChar(raw[-(from - 1L + seq_len(n))])
  Encoding(out) <- Encoding(x)
  out
}

# A header line that is `lead` and then a name: a/old/x becomes a/x, quoted
# or not. Any other line comes back as it is.
patch_strip_name <- function(line, lead, prefix) {
  for (quote in c("", "\"")) {
    for (side in c("old", "new")) {
      keep <- paste0(lead, quote, prefix, "/")
      if (startsWith(line, paste0(keep, side, "/"))) {
        return(patch_drop_bytes(line, nchar(keep, type = "bytes") + 1L, 4L))
      }
    }
  }
  line
}

# The "diff --git" line names the file twice, both times in the same number
# of bytes, so the two names are its two halves. This holds for a name with
# a space, or with " b/new/" inside it, where no pattern could tell.
patch_strip_git_line <- function(line) {
  lead <- "diff --git "
  raw <- charToRaw(line)[-seq_len(nchar(lead))]
  n <- length(raw)
  half <- (n - 1L) %/% 2L
  if (n < 3L || n %% 2L == 0L || raw[[half + 1L]] != charToRaw(" ")) return(line)
  first <- patch_strip_name(rawToChar(raw[seq_len(half)]), "", "a")
  second <- patch_strip_name(rawToChar(raw[half + 1L + seq_len(half)]), "", "b")
  out <- paste0(lead, first, " ", second)
  Encoding(out) <- Encoding(line)
  out
}
