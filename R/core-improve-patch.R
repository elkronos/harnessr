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
#' a person to review and apply with `git apply`, or not.
#'
#' A draft of a tool (`kind = "tool"`) is written only with
#' `allow_tools = TRUE`, which a run configuration's `improve.propose_tools`
#' sets when you pass it as `config`, and only with at least one test file
#' under `tests/` in the same patch: a new tool comes with its tests.
#'
#' @param files A named list: each name a path relative to `repo`, each value
#'   the file's proposed content as one string, or `NULL` to delete it.
#' @param repo The repository's folder.
#' @param dir The drafts folder to write into. Created when missing.
#' @param name The draft's name: letters, digits, `-` and `_`.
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
#' @seealso [hr_propose()], [hr_gate()]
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
  bad <- paths[grepl("^(/|~|[A-Za-z]:)", paths) | grepl("(^|/)\\.\\.(/|$)", paths)]
  if (length(bad)) {
    gr_abort(sprintf("A path must stay inside the repository: %s.", paste(bad, collapse = ", ")),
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
  git <- Sys.which("git")
  if (!nzchar(git)) gr_abort("Drafting a patch needs git on the PATH.", class = "gr_bad_setting")
  work <- tempfile("draft-")
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  for (side in c("old", "new")) dir.create(file.path(work, side), recursive = TRUE)
  for (p in paths) {
    src <- file.path(repo, p)
    if (file.exists(src) && !dir.exists(src)) {
      dir.create(dirname(file.path(work, "old", p)), recursive = TRUE, showWarnings = FALSE)
      file.copy(src, file.path(work, "old", p))
    }
    if (!is.null(files[[p]])) {
      dir.create(dirname(file.path(work, "new", p)), recursive = TRUE, showWarnings = FALSE)
      writeBin(charToRaw(enc2utf8(files[[p]])), file.path(work, "new", p))
    }
  }
  out <- suppressWarnings(system2(git, c("-C", shQuote(work), "diff", "--no-index", "--no-color",
                                         "--no-renames", "old", "new"),
                                  stdout = TRUE, stderr = TRUE))
  out <- sub("^diff --git a/(old|new)/(.*) b/(old|new)/(.*)$", "diff --git a/\\2 b/\\4", out)
  out <- sub("^--- a/old/", "--- a/", out)
  out <- sub("^\\+\\+\\+ b/new/", "+++ b/", out)
  if (!length(out)) gr_abort("The proposed files are the same as the repository's.",
                             class = "gr_bad_setting")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  patch <- file.path(dir, paste0(name, ".patch"))
  writeLines(out, patch, useBytes = TRUE)
  record <- list(name = name, why = why, kind = kind, files = paths,
                 proposal_hash = if (!is.null(proposal)) proposal$hash else NULL,
                 patch_hash = hr_hash(paste(out, collapse = "\n")),
                 drafted_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  jsonlite::write_json(record, file.path(dir, paste0(name, ".json")), auto_unbox = TRUE,
                       pretty = TRUE, null = "null")
  invisible(patch)
}
