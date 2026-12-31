# agent-sandbox.R: where an agent's tools run.
#
# A sandbox is a fresh tree of the repository at its base commit, made with
# `git archive`, never a copy of your working folder: that holds untracked
# files, large data and your uncommitted work. Your own tree is only read.
# The base commit is kept in a git folder beside the workspace, not in it, so
# the diff of a run is always against the commit the run started from.
#
# Two sandboxes are built in:
#
#   copy        the workspace on this machine; commands run as you, with the
#               credential variables hidden and HOME pointed at an empty
#               folder. It cannot stop network use or reads by absolute path,
#               so it is for mock-client runs only.
#   container   the same workspace mounted in a container with no network,
#               a read-only root and a memory limit (colima or Docker). Real-
#               model runs require it.
#
# Every file tool goes through ag_sandbox_path(), which refuses a path that
# leaves the workspace, by "..", by an absolute path or through a link.

#' Prepare a sandbox for a run
#'
#' `ag_sandbox()` makes a fresh workspace from a git repository at a commit
#' and returns a sandbox the agent's tools run in. Your repository is read
#' with `git archive`; nothing in it is changed, and untracked files are not
#' copied. `git archive` leaves out files marked `export-ignore` in
#' `.gitattributes` and fills in those marked `export-subst`; a warning of
#' class `ag_altered_workspace` names them.
#'
#' `"copy"` runs commands on this machine, with the credential variables
#' hidden (see [hr_step_command()]) and `HOME` pointed at an empty folder. It
#' does not stop network use or reads by absolute path, so [ag_run()] allows
#' it only with an offline client. `"container"` runs each command in a
#' container with no network and a read-only root, the workspace its only
#' writable mount; it needs a running Docker daemon, such as colima, and the
#' image [ag_sandbox_image()] builds.
#'
#' @param repo A folder inside a git repository.
#' @param ref The commit to start from. `"HEAD"` by default.
#' @param kind `"copy"`, `"container"` or, on macOS, `"seatbelt"`, or the
#'   name of a sandbox you registered with `hr_register("sandbox", ...)`.
#'   `"seatbelt"` is the copy workspace with each command run under macOS's
#'   `sandbox-exec` (see [ag_seatbelt_profile()]): no network, no writes
#'   outside the workspace, and no reads of the files that usually hold
#'   credentials. It does not hide the rest of the machine, so like
#'   `"copy"` it is for offline clients only. A plain `mktemp` fails there,
#'   since on macOS it does not use `TMPDIR`: write
#'   `mktemp "$TMPDIR/x.XXXXXX"`.
#' @param dir Where to make the sandbox. A new temporary folder by default.
#' @param ... Passed to the sandbox's own function. For `"container"`:
#'   `image`; `memory`, the memory limit (`"4g"` by default); `cpus`, a CPU
#'   limit (none by default); and `measure`, whether each command reports
#'   the most memory it used (see [ag_sandbox_size()]). A command the
#'   container kills for running out of memory has status `"error"` and
#'   `oom = TRUE` in its result.
#' @return An object of class `ag_sandbox`. Its fields: `root` (the
#'   workspace), `base` (the commit), `kind` and `isolates`; its functions:
#'   `exec(argv, timeout, parse)`, `read(path)`, `write(path, text)`,
#'   `exists(path)`, `files()`, `diff()`, `reset(patch)`, `rebase(message)`
#'   (make the workspace as it stands the base later diffs are taken
#'   against), `ignored(paths, leftovers)` and `dispose()`. `diff()` is
#'   built with `git add -A`, so a new file that a `.gitignore` in the
#'   workspace covers is in the workspace but not in the diff, and
#'   `reset()` leaves it where it is: `ignored()` lists those files (all of
#'   them, or those under `paths`), so a caller can tell when the patch and
#'   the workspace differ ([ag_run()] records them as `ignored_files`). A
#'   folder in the workspace that is a git repository of its own (a command
#'   ran `git init` there) is taken as plain files: its files are in the
#'   diff and under the protected-path check like any others, and its
#'   `.git` folder is left out. `read()` returns a file's bytes as they
#'   are, and `write()` takes text or a raw vector, so a file that is not
#'   UTF-8 comes back from a read and a write unchanged. A file with a NUL
#'   byte cannot be one string: `read()` stops with an error of class
#'   `ag_not_text`, and `read_raw(path)` returns any file's bytes as a raw
#'   vector. The user's own git ignore file
#'   (`core.excludesFile`, by default `~/.config/git/ignore`) is never
#'   read, so it hides nothing. With `leftovers = TRUE` `ignored()` also
#'   lists what the harness itself keeps out of a patch: the files a test
#'   run leaves behind at the root of the workspace (`.RData`, `.Rhistory`,
#'   an `.Rcheck` folder, testthat's `_problems/` and
#'   `testthat-problems.rds` under `tests/testthat/`) and its own
#'   `.harnessr/` folder. Those names are left out at the root only: a
#'   file of the same name deeper in the workspace is in the diff. A
#'   container sandbox also has `resources`: its limits and its machine's
#'   CPUs and memory, which [ag_run()] keeps in `run.json`.
#' @seealso [ag_run()],
#'   `vignette("agent-safety")`, section "Sandboxes"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' sb <- ag_sandbox(repo)
#' sb$files()
#' sb$write("NOTES.txt", "a note")
#' cat(sb$diff())
#' sb$dispose()
ag_sandbox <- function(repo, ref = "HEAD", kind = "copy", dir = NULL, ...) {
  entry <- ag_entry("sandboxes", kind, "sandbox")
  sb <- do.call(entry$fn, c(list(repo, ref = ref, dir = dir), ag_plain_values(list(...))))
  if (!inherits(sb, "ag_sandbox")) {
    ag_abort(sprintf("Sandbox '%s' did not return an ag_sandbox.", kind), "ag_sandbox_error")
  }
  sb
}

#' @export
print.ag_sandbox <- function(x, ...) {
  cat(sprintf("<ag_sandbox> %s at %s\n  base %s, isolates: %s\n", x$kind, x$root,
              substr(x$base, 1L, 12L), if (isTRUE(x$isolates)) "yes" else "no"))
  invisible(x)
}

#' Let Git find the selected checkout without a parent command's repository
#' paths or temporary configuration. Keep these separate from credentials
#' so a short setting such as a count cannot mask a piece of command output.
#' @noRd
ag_without_git_context <- function(expr) {
  context <- c("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_NAMESPACE",
               "GIT_IMPLICIT_WORK_TREE",
               "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
               "GIT_SHALLOW_FILE", "GIT_REPLACE_REF_BASE", "GIT_GRAFT_FILE", "GIT_PREFIX",
               "GIT_QUARANTINE_PATH", "GIT_CONFIG", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS")
  vars <- names(Sys.getenv())
  names_upper <- if (.Platform$OS.type == "windows") toupper(vars) else vars
  keep_out <- names_upper %in% context | grepl("^GIT_CONFIG_(KEY|VALUE)_[0-9]+$", names_upper)
  if (any(keep_out)) {
    inherited <- Sys.getenv(vars[keep_out], names = TRUE)
    on.exit(do.call(Sys.setenv, as.list(inherited)), add = TRUE)
    Sys.unsetenv(names(inherited))
  }
  force(expr)
}

#' Evaluate `expr` with the environment variables `vars` (a named character
#' vector) set, and put back what was there. system2()'s own `env` works only
#' where a shell runs the command: on Windows it makes them the command's
#' first arguments.
#' @noRd
ag_with_env <- function(vars, expr) {
  before <- Sys.getenv(names(vars), unset = NA, names = TRUE)
  on.exit({
    if (any(!is.na(before))) do.call(Sys.setenv, as.list(before[!is.na(before)]))
    if (anyNA(before)) Sys.unsetenv(names(before)[is.na(before)])
  }, add = TRUE)
  do.call(Sys.setenv, as.list(vars))
  force(expr)
}

#' A git folder that is not there, for ag_git() on a patch in a folder that is no
#' repository. git then looks for none. With a repository somewhere above, as when
#' the temporary folder is in one, `git apply` would pass over the files and say
#' that all went well.
#' @noRd
ag_no_git_dir <- function(dir) file.path(normalizePath(dir, winslash = "/"), "no-repository.git")

#' Run git with arguments, from R, for the sandbox's own bookkeeping (never a
#' model's command). Returns stdout; an error of class ag_sandbox_error when
#' git fails. The machine's own attributes file is read only with
#' `machine_attributes = TRUE`, for a patch to the user's checkout, whose line
#' ends that file may have made.
#' @noRd
ag_git <- function(args, git_dir = NULL, work_tree = NULL, input = NULL, stdout_file = NULL,
                   index_file = NULL, machine_attributes = FALSE) {
  git <- ag_find_program("git")
  if (!nzchar(git)) ag_abort("git is not installed; a sandbox needs it.", "ag_sandbox_error")
  # No ignore file of the user's is read either. GIT_CONFIG_GLOBAL below
  # stops the config file, but git still reads its default excludes file
  # ($XDG_CONFIG_HOME/git/ignore, else ~/.config/git/ignore) unless
  # core.excludesFile names another: the null device, so `git add -A` takes
  # a new file whatever that file says, and a command in the workspace that
  # writes it cannot hide a file from the protected-path check. The same goes
  # for the attributes file beside it: a `text` there would take a change of
  # line ends out of the diff.
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  pre <- c("-c", paste0("core.excludesFile=", null_device),
           "-c", paste0("core.attributesFile=", null_device),
           if (!is.null(git_dir)) paste0("--git-dir=", git_dir),
           if (!is.null(work_tree)) paste0("--work-tree=", work_tree))
  err <- tempfile("ag-git-err-")
  on.exit(unlink(err, expand = FALSE), add = TRUE)
  # The user's git settings are not read: a hook or a filter there must not
  # run on the sandbox, and the result must not depend on them.
  env <- c(GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = "/dev/null",
           if (!machine_attributes) c(GIT_ATTR_NOSYSTEM = "1"),
           GIT_TERMINAL_PROMPT = "0",
           GIT_AUTHOR_NAME = "harnessr", GIT_AUTHOR_EMAIL = "harnessr@localhost",
           GIT_COMMITTER_NAME = "harnessr", GIT_COMMITTER_EMAIL = "harnessr@localhost",
           if (!is.null(index_file)) c(GIT_INDEX_FILE = index_file))
  # A caller running inside another Git command can inherit that repository's
  # index, objects and refs. Even git -C then reads the wrong commit. Resolve
  # the arguments before changing the process environment and restore it on
  # both success and error. Keep explicit git_dir and work_tree in pre.
  argv <- ag_shell_arg(c(pre, args))
  force(stdout_file)
  force(input)
  out <- ag_without_git_context(ag_with_env(env, suppressWarnings(
    ag_run_program(git, argv, stdout = stdout_file %ag||% TRUE, stderr = err, input = input)
  )))
  status <- attr(out, "status") %ag||% 0L
  if (!identical(as.integer(status), 0L)) {
    msg <- paste(readLines(err, warn = FALSE), collapse = " ")
    ag_abort(sprintf("git %s failed: %s", args[1], msg), "ag_sandbox_error")
  }
  if (is.null(stdout_file)) out else invisible(NULL)
}

#' Run ag_git() on the files `paths`, given last and taken literally, in as many
#' calls as their names need: system2() gives the whole line to a shell as one
#' argument, for which Linux allows 128 KB, and Windows takes a line of 32 KB.
#' `max` bytes of names in one call leave room for the rest of it.
#' @noRd
ag_git_paths <- function(args, paths, ..., max = 24000) {
  # As the line will hold them: quoted, with a space after each.
  size <- nchar(shQuote(ag_native_names(paths)), "bytes") + 1
  for (part in split(paths, ag_size_groups(size, max))) {
    ag_git(c("--literal-pathspecs", args, "--", part), ...)
  }
  invisible(NULL)
}

#' The number of the group each of `size` goes in, in order, so that no group
#' is above `max` in all. One that is above it alone has a group of its own.
#' @noRd
ag_size_groups <- function(size, max) {
  part <- integer(length(size))
  at <- 1L
  used <- 0
  for (i in seq_along(size)) {
    if (used > 0 && used + size[i] > max) {
      at <- at + 1L
      used <- 0
    }
    used <- used + size[i]
    part[i] <- at
  }
  part
}

#' The commit a branch, a tag or `HEAD` names now. Work of several runs asks once
#' and gives each run the commit, since the name may move between them.
#' @noRd
ag_commit_of <- function(repo, ref) {
  ag_git(c("-C", repo, "rev-parse", "--verify", paste0(ref, "^{commit}")))
}

#' Prepare the copy sandbox: a workspace from `git archive` at `ref`, and a
#' base git folder beside it whose one commit is that tree.
#' @noRd
sandbox_copy_prepare <- function(repo, ref = "HEAD", dir = NULL) {
  # A path read back from a run's record has a mark, which R refuses in a C locale.
  repo <- ag_native_names(repo)
  dir <- ag_native_names(dir)
  if (!ag_is_string(repo) || !dir.exists(repo)) {
    ag_abort("`repo` must be a folder inside a git repository.", "ag_sandbox_error")
  }
  if (!ag_is_string(ref)) ag_abort("`ref` must be one commit, branch or tag.", "ag_sandbox_error")
  top <- ag_git(c("-C", normalizePath(repo), "rev-parse", "--show-toplevel"))
  commit <- ag_git(c("-C", top, "rev-parse", "--verify", paste0(ref, "^{commit}")))
  dir <- dir %ag||% tempfile("ag-sandbox-")
  if (dir.exists(dir) && length(ag_list_files(dir, all.files = TRUE, no.. = TRUE))) {
    ag_abort(sprintf("The sandbox folder '%s' is not empty.", dir), "ag_sandbox_error")
  }
  # Until this returns there is no sandbox to dispose of, so an error or an
  # interrupt on the way takes away what was made. A folder that was there
  # before (it is empty) stays.
  prepared <- FALSE
  given <- dir.exists(dir)
  on.exit(if (!prepared) {
    for (made in if (given) file.path(dir, c("workspace", "base.git", "base.tar")) else dir) {
      sandbox_remove(made)
    }
  }, add = TRUE)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dir <- normalizePath(dir, winslash = "/")
  ws <- file.path(dir, "workspace")
  base <- file.path(dir, "base.git")
  dir.create(ws)
  tar_file <- file.path(dir, "base.tar")
  ag_git(c("-C", top, "archive", "--format=tar", "-o", tar_file, commit))
  # git archive writes the commit id in a pax header, which R's own untar
  # skips with a warning; the header holds nothing the workspace needs. A
  # path too long for a plain entry has one of its own, which untar reads,
  # with a warning too.
  withCallingHandlers(ag_utf8_names(utils::untar(tar_file, exdir = ws, tar = "internal")),
                      warning = function(w) {
                        if (grepl("pax (global|extended)", conditionMessage(w))) {
                          invokeRestart("muffleWarning")
                        }
                      })
  unlink(tar_file, expand = FALSE)
  ag_git(c("init", "--quiet", "--bare", base))
  # Files a test run leaves behind are not part of the change.
  # Nor is the harness's own folder of cut tool output (.harnessr/).
  # Every entry is anchored to the root (the leading slash): the same name
  # deeper in the tree, such as tests/.RData or tests/testthat/.harnessr/,
  # is a file like any other, so it is in the patch, and under a protected
  # path it is listed and put back.
  writeLines(c("/tests/testthat/_problems/", "/tests/testthat/testthat-problems.rds",
               "/.Rhistory", "/.RData", "/*.Rcheck/", "/.harnessr/"),
             file.path(base, "info", "exclude"))
  # Forced: every file here came from the commit, so a file the commit
  # tracks although an ignore rule covers it is in the base too, and a
  # change to it shows in the diff.
  ag_git(c("add", "-A", "-f"), git_dir = base, work_tree = ws)
  # The commit may have no files.
  ag_git(c("commit", "--quiet", "--no-verify", "--allow-empty", "-m", paste("base", commit)),
         git_dir = base, work_tree = ws)
  sandbox_warn_altered(top, commit, base)
  prep <- list(dir = dir, root = normalizePath(ws, winslash = "/"), base_dir = base, base = commit)
  prepared <- TRUE
  prep
}

#' Warn when `git archive` left files of the commit out of the workspace
#' (`export-ignore` in .gitattributes) or filled in their `$Format:...$`
#' marks (`export-subst`): tests may be missing, and a patch to a filled-in
#' file does not apply to the repository.
#' @param top,commit The repository and the commit.
#' @param base The workspace's git folder, its first commit made.
#' @noRd
sandbox_warn_altered <- function(top, commit, base) {
  blobs <- function(out) {
    out <- out[grepl("^[0-9]+ blob ", out)]
    stats::setNames(sub("^[0-9]+ blob ([0-9a-f]+)\t.*$", "\\1", out, useBytes = TRUE),
                    sub("^[^\t]*\t", "", out, useBytes = TRUE))
  }
  was <- blobs(ag_git_z(c("-C", top, "ls-tree", "-r", "-z", "--full-tree", commit)))
  now <- blobs(ag_git_z(c("ls-tree", "-r", "-z", "HEAD"), git_dir = base))
  gone <- setdiff(names(was), names(now))
  both <- intersect(names(was), names(now))
  # Other settings (line ends) may change a file too: only one that holds a
  # mark was filled in.
  filled <- both[was[both] != now[both]]
  if (length(filled)) {
    marked <- tryCatch(ag_git_z(c("-C", top, "grep", "-l", "-z", "-F", "--full-name", "-e",
                                  "$Format:", commit)),
                       ag_sandbox_error = function(e) character(0))
    filled <- intersect(filled, substring(marked, nchar(commit) + 2L))
  }
  if (!length(gone) && !length(filled)) return(invisible(NULL))
  few <- function(x) paste0(paste(utils::head(x, 3L), collapse = ", "),
                            if (length(x) > 3L) sprintf(" and %d more", length(x) - 3L))
  warning(structure(class = c("ag_altered_workspace", "warning", "condition"), list(
    message = paste(c(
      "The workspace is not the commit as it stands, because of the repository's .gitattributes.",
      if (length(gone)) sprintf("Left out (export-ignore): %s.", few(gone)),
      if (length(filled)) sprintf("Changed (export-subst): %s; a patch to one may not apply.",
                                  few(filled))), collapse = " "),
    call = NULL)))
  invisible(NULL)
}

#' A sandbox object over a prepared workspace. `runner(argv, timeout, parse)`
#' runs one command and returns an hr_command_result.
#' @noRd
sandbox_object <- function(prep, kind, isolates, runner) {
  sb <- new.env(parent = emptyenv())
  sb$kind <- kind
  sb$isolates <- isolates
  sb$dir <- prep$dir
  sb$root <- prep$root
  sb$base <- prep$base
  sb$base_dir <- prep$base_dir
  # Files changed on this machine since the last command, as path = md5
  # ("" for a file removed). A container sees the workspace through the
  # virtual machine's file sharing, which can show the old file, or none,
  # for a few seconds after it is replaced here; the container runner waits
  # until each reads back as written (see sandbox_container_sync()).
  sb$pending <- character(0)
  sb$mark <- function(paths) {
    for (p in paths) {
      f <- file.path(sb$root, p)
      link <- ag_readlink(f)
      if (!is.na(link) && nzchar(link)) {
        # A link is not hashed: it may lead out of the workspace, to a pipe
        # or to an endless device, and a container resolves it its own way.
        sb$pending <- sb$pending[names(sb$pending) != p]
      } else if (!file.exists(f) || dir.exists(f)) {
        sb$pending[[p]] <- ""
      } else if (sandbox_is_file(f)) {
        sb$pending[[p]] <- unname(tools::md5sum(f))
      } else {
        sb$pending <- sb$pending[names(sb$pending) != p]
      }
    }
    invisible(NULL)
  }
  sb$exec <- function(argv, timeout = 300, parse = "exit") {
    sync <- sb$pending
    sb$pending <- character(0)
    if (isTRUE(isolates)) runner(argv, timeout, parse, sync) else runner(argv, timeout, parse)
  }
  # Absolute paths that name the workspace itself: its folder here and, for
  # a container, the folder its commands run in. A path under one is read
  # as relative to the root, since the model learns it from `pwd`.
  sb$aliases <- prep$root
  sb$path <- function(path) ag_sandbox_path(sb$root, path, sb$aliases)
  # The name of a resolved path (from sb$path()) relative to the root: the
  # one name a file is marked under, however the caller spelled it. A
  # container checks a marked file by this name from its working folder, so
  # an absolute or alias spelling ("/work/R/a.R") must not reach the marks.
  sb$rel <- function(full) substring(full, nchar(sb$root) + 2L)
  sb$exists <- function(path) file.exists(sb$path(path))
  # A file's bytes as they are.
  sb$read_raw <- function(path) {
    p <- sb$path(path)
    if (!file.exists(p) || dir.exists(p)) {
      ag_abort(sprintf("No file '%s' in the workspace.", path), "ag_no_file")
    }
    # Opening a named pipe waits for a writer, for ever, and this read runs
    # in this R process, where no command timeout ends it.
    if (!sandbox_is_file(p)) {
      ag_abort(sprintf(paste("'%s' is not a regular file (it is a pipe, a socket or a",
                             "device), so it is not read."), path), "ag_no_file")
    }
    readBin(p, "raw", file.size(p))
  }
  sb$read <- function(path) {
    raw <- sb$read_raw(path)
    # A string cannot hold a NUL byte, and dropping it would change the file
    # when the string is written back. Such a file is read with read_raw().
    if (any(raw == as.raw(0L))) {
      ag_abort(sprintf("'%s' holds NUL bytes, so it cannot be read as text.", path),
               "ag_not_text")
    }
    # The bytes as they are, marked UTF-8 whether or not they are valid: a
    # write of the same string puts the same bytes back. A caller that shows
    # or matches the text checks it first (ag_file_text()).
    ag_bytes_text(raw)
  }
  sb$write <- function(path, text) {
    p <- sb$path(path)
    dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    # Written beside the file, then renamed over it: a reader never sees half.
    tmp <- ag_temp_path(".ag-write-", dir = dirname(p))
    con <- file(tmp, open = "wb")
    # The new file takes the mode of the one it replaces, so an executable
    # script stays one. A link has the mode of what it leads to. Set while the
    # file is empty, so the text of a private file is never in a readable one.
    link <- ag_readlink(p)
    if (file.exists(p) && (is.na(link) || !nzchar(link))) {
      Sys.chmod(tmp, file.mode(p), use_umask = FALSE)
    }
    # A raw vector is written as it is: a file in another encoding.
    writeBin(if (is.raw(text)) text else charToRaw(ag_enc2utf8(text)), con)
    close(con)
    if (!file.rename(tmp, p)) {
      # By force: Windows removes no read-only file without it.
      unlink(tmp, force = TRUE, expand = FALSE)
      ag_abort(sprintf("Could not write '%s'.", path), "ag_sandbox_error")
    }
    sb$mark(sb$rel(p))
    invisible(path)
  }
  sb$remove <- function(paths) {
    for (path in paths) {
      p <- sb$path(path)
      ag_unlink(p, aside = dirname(sb$root))
      # A folder (the root itself, ".", included) is one ag_unlink() leaves
      # alone: it is still there, so it is not marked as removed.
      if (nzchar(sb$rel(p)) && !dir.exists(p)) sb$mark(sb$rel(p))
    }
    invisible(NULL)
  }
  # Run `code`, which changes the workspace on this machine some other way
  # (git apply, git reset), and mark every file it changed.
  sb$track <- function(code) {
    snap <- function() {
      f <- sb$files()
      if (!length(f)) return(stats::setNames(character(0), character(0)))
      full <- file.path(sb$root, f)
      # A link is compared by where it points, as git does, and never
      # opened: it may lead to a file outside the workspace or to a device
      # that never ends. files() lists no pipe, socket or device.
      link <- ag_readlink(full)
      is_link <- !is.na(link) & nzchar(link)
      sums <- paste0("link:", link)
      if (any(!is_link)) sums[!is_link] <- unname(tools::md5sum(full[!is_link]))
      sums[is.na(sums)] <- ""
      stats::setNames(sums, f)
    }
    before <- snap()
    force(code)
    after <- snap()
    common <- intersect(names(before), names(after))
    changed <- c(setdiff(names(after), names(before)), setdiff(names(before), names(after)),
                 common[before[common] != after[common]])
    sb$mark(changed)
    invisible(changed)
  }
  sb$files <- function() sandbox_files(sb$root)
  sb$search_files <- function() sandbox_files(sb$root, aliases = TRUE)
  sb$diff <- function() sandbox_diff(sb)
  sb$changed <- function(paths, leftovers = FALSE) sandbox_changed(sb, paths, leftovers)
  sb$ignored <- function(paths = NULL, leftovers = FALSE) sandbox_ignored(sb, paths, leftovers)
  # Set by a run (safety.ignored_files = "include"): a list of `max_files`
  # and `max_bytes`, and diff() then holds the new text files a .gitignore
  # covers, within those limits. NULL: diff() leaves them out.
  sb$ignored_into_diff <- NULL
  sb$ignored_text <- function() sandbox_ignored_text(sb)
  sb$left_out <- function(harness = FALSE) sandbox_left_out(sb, harness)
  sb$unreadable <- function() sandbox_unreadable(sb)
  sb$drop_unreadable <- function() sandbox_drop_unreadable(sb)
  sb$closed_dirs <- function() sandbox_closed_dirs(sb)
  sb$without <- function(paths, code) sandbox_without(sb, paths, code)
  sb$ignored_included <- function() sandbox_ignored_included(sb)
  sb$restore <- function(changes) sb$track(sandbox_restore(sb, changes))
  sb$reset <- function(patch = "") sb$track(sandbox_reset(sb, patch))
  sb$rebase <- function(message = "rebase") sandbox_rebase(sb, message)
  sb$dispose <- function() {
    # By its exact name: `box[2]` is a pattern that matches `box2`.
    sandbox_remove(sb$dir)
    invisible(NULL)
  }
  class(sb) <- "ag_sandbox"
  sb
}

#' The workspace's files, as names relative to `root`, sorted: regular
#' files, and links by their own names. The tree is walked folder by folder
#' and a link to a folder is never walked into, as git never does, so a link
#' to a large folder elsewhere costs nothing and its files are not listed.
#' Such a link is listed by its own name when it does not resolve to a
#' folder of the workspace (a caller can then say it was left out); one
#' that does is not listed, since its files are listed under their own
#' names. A named pipe, a socket or a device is not listed, nor is a link
#' that resolves to one in the workspace: opening one can block for ever.
#' Nothing named `.git` is listed, nor anything beneath it.
#' For search, `aliases` adds names under internal directory links from
#' the regular listing. Never descend into a link or expand aliases again.
#' @noRd
sandbox_files <- function(root, aliases = FALSE) {
  real_of <- function(p) {
    vapply(p, function(x) {
      tryCatch(normalizePath(x, winslash = "/", mustWork = TRUE),
               error = function(e) NA_character_, warning = function(w) NA_character_)
    }, "", USE.NAMES = FALSE)
  }
  real_root <- real_of(root)
  inside <- function(real) !is.na(real_root) & !is.na(real) & startsWith(real, paste0(real_root, "/"))
  special <- sandbox_special(root)
  special_real <- if (length(special)) file.path(real_root, special) else character(0)
  dirs <- character(0)
  out <- character(0)
  todo <- ""
  while (length(todo)) {
    rel <- todo[[1L]]
    todo <- todo[-1L]
    here <- if (nzchar(rel)) file.path(root, rel) else root
    names <- ag_list_files(here, all.files = TRUE, no.. = TRUE, include.dirs = TRUE)
    names <- names[names != ".git"]
    if (!length(names)) next
    full <- file.path(here, names)
    rels <- if (nzchar(rel)) paste0(rel, "/", names) else names
    link <- ag_readlink(full)
    is_link <- !is.na(link) & nzchar(link)
    is_dir <- dir.exists(full)
    # Without `find` an entry of size 0 may be a pipe: none is listed.
    plain <- if (is.null(special)) !file.size(full) %in% 0 else !rels %in% special
    keep <- !is_dir & !is_link & plain
    if (any(is_link)) {
      real <- rep(NA_character_, length(full))
      real[is_link] <- real_of(full[is_link])
      # Windows resolves a link that leads nowhere to its own name.
      real[is_link & link == .ag_link_nowhere] <- NA_character_
      if (aliases) {
        alias <- is_link & is_dir & inside(real)
        dirs[rels[alias]] <- substring(real[alias], nchar(real_root) + 2L)
      }
      keep <- keep | (is_link & !(is_dir & inside(real)) & !real %in% special_real &
                        (is_dir | plain | !inside(real)))
    }
    out <- c(out, rels[keep])
    sub <- rels[is_dir & !is_link]
    if (length(sub)) todo <- c(sub, todo)
  }
  if (length(dirs)) {
    extra <- lapply(names(dirs), function(link) {
      target <- dirs[[link]]
      if (startsWith(target, ".harnessr/") || target == ".harnessr" ||
          startsWith(paste0(link, "/"), paste0(target, "/"))) return(character())
      paths <- out[startsWith(out, paste0(target, "/"))]
      if (length(paths)) file.path(link, substring(paths, nchar(target) + 2L))
    })
    out <- c(out, unlist(extra, use.names = FALSE))
  }
  audit_sort(out)
}

#' The entries beneath `root` that are neither a regular file, a folder nor
#' a link (named pipes, sockets, devices), as names relative to `root`. R
#' cannot tell these from an empty file, so `find` does, in one call that
#' follows no link and opens no file. Windows has none to list. NULL where
#' `find` cannot be run: sandbox_files() then leaves out every entry of
#' size 0, which loses nothing a search would find.
#' @noRd
sandbox_special <- function(root) {
  if (identical(.Platform$OS.type, "windows")) return(character(0))
  find <- ag_find_program("find")
  if (!nzchar(find)) return(NULL)
  f <- tempfile("ag-find-")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  status <- suppressWarnings(tryCatch(
    ag_run_program(find, c(ag_shell_arg(root), "-name", ".git", "-prune", "-o", "!", "-type", "f",
                    "!", "-type", "d", "!", "-type", "l", "-print0"),
            stdout = f, stderr = FALSE),
    error = function(e) 127L))
  # Another status is a folder `find` could not read: what it listed holds.
  if (identical(as.integer(status), 127L) || !file.exists(f)) return(NULL)
  raw <- readBin(f, "raw", file.size(f))
  if (!length(raw)) return(character(0))
  ends <- which(raw == as.raw(0L))
  starts <- c(1L, ends + 1L)[seq_along(ends)]
  hits <- vapply(seq_along(ends), function(i) {
    if (ends[i] <= starts[i]) "" else rawToChar(raw[starts[i]:(ends[i] - 1L)])
  }, character(1))
  if (!ag_c_locale()) Encoding(hits) <- "UTF-8"
  pre <- paste0(sub("/+$", "", root), "/")
  hits <- hits[startsWith(hits, pre)]
  substring(hits, nchar(pre) + 1L)
}

#' Whether the path `p`, links followed, is a regular file: one that can be
#' opened and read to its end. A named pipe, a socket or a device is not.
#' R's own file tests take those for files, so `test -f` answers. On
#' Windows, which has none of them, any path that is not a folder is one.
#' @noRd
sandbox_is_file <- function(p) {
  if (!file.exists(p) || dir.exists(p)) return(FALSE)
  if (identical(.Platform$OS.type, "windows")) return(TRUE)
  status <- suppressWarnings(tryCatch(
    ag_run_program("test", c("-f", ag_shell_arg(p)), stdout = FALSE, stderr = FALSE),
    error = function(e) 127L))
  # Where `test` cannot be run, only a file with bytes in it counts.
  if (identical(as.integer(status), 127L)) return(isTRUE(file.size(p) > 0))
  identical(as.integer(status), 0L)
}

#' What ag_readlink() says of a link on Windows that leads nowhere.
#' @noRd
.ag_link_nowhere <- "(nowhere)"

#' Where each path leads when it is a link, and "" (or NA, for a name that is
#' not there) when it is not one. Sys.readlink() answers "" for every path on
#' Windows, so a link there is told by its resolved name, which is not the
#' name in its resolved folder, and one that leads nowhere by its folder
#' listing a name of no size that cannot be opened (Windows says it exists).
#' One made to a folder that is gone still counts as a folder there, but
#' lists nothing, where an empty folder lists itself.
#' @noRd
ag_readlink <- function(paths, windows = .Platform$OS.type == "windows") {
  if (!windows || !length(paths)) return(Sys.readlink(paths))
  resolve <- function(p) {
    tryCatch(normalizePath(p, winslash = "/", mustWork = TRUE), error = function(e) NA_character_)
  }
  folders <- unique(dirname(paths))
  real_folder <- vapply(folders, resolve, character(1), USE.NAMES = FALSE)
  listed <- lapply(folders, function(d) {
    tolower(ag_list_files(d, all.files = TRUE, no.. = TRUE, include.dirs = TRUE))
  })
  at <- match(dirname(paths), folders)
  vapply(seq_along(paths), function(i) {
    real <- if (file.exists(paths[i])) resolve(paths[i]) else NA_character_
    if (!is.na(real) && dir.exists(paths[i])) {
      if (!length(ag_list_files(paths[i], all.files = TRUE))) real <- NA_character_
    } else if (!is.na(real) && !isTRUE(file.size(paths[i]) > 0)) {
      opens <- tryCatch({
        readBin(paths[i], "raw", 1L)
        TRUE
      }, error = function(e) FALSE, warning = function(w) FALSE)
      if (!opens) real <- NA_character_
    }
    if (is.na(real)) {
      if (tolower(basename(paths[i])) %in% listed[[at[i]]]) return(.ag_link_nowhere)
      return(NA_character_)
    }
    here <- paste0(sub("/$", "", real_folder[at[i]]), "/", basename(paths[i]))
    if (is.na(real_folder[at[i]]) || tolower(real) == tolower(here)) "" else real
  }, character(1))
}

#' Remove files and links, each by its exact name: unlink() reads a name such
#' as "a[1].R" as a pattern, and on Windows it leaves a symbolic link where it
#' is. There a link to a file goes with file.remove(); one to a folder is
#' first moved into `aside`, a folder outside the workspace on the same disk,
#' under a name of the harness's own, and removed there by `rmdir`, which
#' takes the link and never what it leads to. A folder is left alone.
#' @noRd
ag_unlink <- function(paths, aside = tempdir(), windows = .Platform$OS.type == "windows") {
  if (!length(paths)) return(invisible(NULL))
  link <- if (windows) ag_readlink(paths, windows = TRUE) else rep("", length(paths))
  is_link <- !is.na(link) & nzchar(link)
  unlink(paths[!is_link], expand = FALSE)
  for (p in paths[is_link]) {
    if (suppressWarnings(file.remove(p))) next
    held <- ag_temp_path("ag-link-", dir = aside)
    if (suppressWarnings(file.rename(p, held))) {
      held <- shQuote(chartr("/", "\\", held), type = "cmd")
      suppressWarnings(ag_run_program("cmd", c("/c", "rmdir", held), stdout = FALSE, stderr = FALSE))
    }
  }
  invisible(NULL)
}

#' The full path of `path` inside the workspace `root`, or an error of class
#' ag_path_escape when it would leave it: an absolute path, a ".." step, or
#' a link anywhere on the way that resolves outside. An absolute path under
#' one of `aliases`, the absolute names of the workspace, is taken relative
#' to it.
#' @noRd
ag_sandbox_path <- function(root, path, aliases = character(0)) {
  if (!ag_is_string(path)) {
    ag_abort("A path must be one non-empty string, relative to the root, such as \"R/a.R\".",
             "ag_path_escape")
  }
  # With the same mark on both, or a C locale takes one name for two.
  path <- gsub("\\\\", "/", ag_shown_names(path))
  for (a in ag_shown_names(aliases)) {
    a <- sub("/+$", "", gsub("\\\\", "/", a))
    if (nzchar(a) && (identical(path, a) || startsWith(path, paste0(a, "/")))) {
      path <- sub("^/+", "", substring(path, nchar(a) + 1L))
      if (!nzchar(path)) path <- "."
      break
    }
  }
  if (path %in% c("/dev/null", "NUL", "nul")) {
    ag_abort(paste0("'", path, "' is not a file in the workspace. To make a new file use ",
                    "create; to empty or remove text, edit the file itself."), "ag_path_escape")
  }
  if (startsWith(path, "/") || grepl("^[A-Za-z]:", path) || startsWith(path, "~")) {
    ag_abort(sprintf("'%s' is not a path inside the workspace; give it relative to the root.",
                     path), "ag_path_escape")
  }
  parts <- strsplit(path, "/", fixed = TRUE)[[1]]
  parts <- parts[nzchar(parts) & parts != "."]
  if (any(parts == "..")) {
    ag_abort(sprintf("'%s' leaves the workspace.", path), "ag_path_escape")
  }
  if (!length(parts)) return(root)
  if (any(parts == ".git")) {
    ag_abort(sprintf("'%s' is inside a .git folder, which the tools do not touch.", path),
             "ag_path_escape")
  }
  # Each existing step must resolve inside the root, so a link cannot lead out.
  # A link that leads nowhere is refused too: a write through it would make
  # its target, wherever that is.
  # The file system knows a name by its bytes; the messages show it as text.
  cur <- root
  parts <- ag_native_names(parts)
  for (p in parts) {
    cur <- file.path(cur, p)
    link <- ag_readlink(cur)
    is_link <- !is.na(link) && nzchar(link)
    if (is_link && (!file.exists(cur) || identical(link, .ag_link_nowhere))) {
      ag_abort(sprintf("'%s' goes through a link that leads nowhere.", path), "ag_path_escape")
    }
    if (file.exists(cur)) {
      real <- normalizePath(cur, winslash = "/", mustWork = TRUE)
      if (!(identical(real, root) || startsWith(real, paste0(root, "/")))) {
        ag_abort(sprintf("'%s' leads outside the workspace.", path), "ag_path_escape")
      }
    }
  }
  file.path(root, paste(parts, collapse = "/"))
}

#' The workspace's changes against the base commit, as a unified diff with
#' new files included. Empty when nothing changed. A new file an ignore rule
#' covers is not in it; sandbox_ignored() lists those.
#' @noRd
sandbox_diff <- function(sb) {
  sandbox_add_all(sb)
  # Read as bytes from a file, not as lines: a changed file may hold bytes
  # that are not UTF-8, carriage returns or very long lines, and the patch
  # must put back exactly those.
  f <- tempfile("ag-diff-")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  ag_git(c("diff", "--cached", "--no-color", "--binary", "--no-ext-diff", "HEAD"),
         git_dir = sb$base_dir, work_tree = sb$root, stdout_file = f)
  n <- file.size(f)
  if (is.na(n) || n == 0) return("")
  ag_bytes_text(readBin(f, "raw", n))
}

#' Bytes as one string, marked UTF-8 whether or not they are valid UTF-8, so
#' no later step converts them: written back with ag_text_bytes() they are
#' the same bytes in every locale. A nul byte, which a string cannot hold,
#' is dropped.
#' @noRd
ag_bytes_text <- function(raw) {
  if (!length(raw)) return("")
  txt <- rawToChar(raw[raw != as.raw(0L)])
  Encoding(txt) <- "UTF-8"
  txt
}

#' The bytes of a string from ag_bytes_text(), a patch or a file's text, as
#' they are: no conversion, so bytes that are not UTF-8 stay.
#' @noRd
ag_text_bytes <- function(text) {
  if (is.raw(text)) return(text)
  if (!is.character(text) || length(text) != 1L || is.na(text)) return(raw(0))
  # A string in the session's own encoding (typed text, not bytes read from a
  # file) is converted; one marked UTF-8 or plain ASCII is taken as it is.
  if (identical(Encoding(text), "unknown") && !validUTF8(text)) text <- ag_enc2utf8(text)
  charToRaw(text)
}

#' Whether `patch` is a patch to apply: one string with something in it. It
#' is read as bytes, since a patch may hold bytes that are not UTF-8.
#' @noRd
ag_is_patch <- function(patch) {
  is.character(patch) && length(patch) == 1L && !is.na(patch) &&
    grepl("[^ \t\r\n]", patch, useBytes = TRUE)
}

#' Folders below the root that are git repositories of their own: the
#' relative path of each `.git` entry (a folder, or the file a worktree or
#' submodule has). The root's own `.git` is not one: git never adds it. The
#' tree is walked folder by folder and a link is never followed, since git
#' adds the link, not what it points to: a link to a large folder, or one
#' that leads back into the workspace, costs nothing here.
#' @noRd
sandbox_nested_git <- function(root) {
  hits <- character(0)
  todo <- ""
  while (length(todo)) {
    rel <- todo[[1L]]
    todo <- todo[-1L]
    here <- if (nzchar(rel)) file.path(root, rel) else root
    names <- ag_list_files(here, all.files = TRUE, no.. = TRUE, include.dirs = TRUE)
    if (!length(names)) next
    if (".git" %in% names && nzchar(rel)) hits <- c(hits, paste0(rel, "/.git"))
    names <- names[names != ".git"]
    if (!length(names)) next
    full <- file.path(here, names)
    link <- ag_readlink(full)
    sub <- names[dir.exists(full) & (is.na(link) | !nzchar(link))]
    if (length(sub)) todo <- c(if (nzchar(rel)) paste0(rel, "/", sub) else sub, todo)
  }
  audit_sort(hits)
}

#' Run `code` with each `.git` entry in `nested` (paths relative to the
#' root) set aside, beside the workspace, and put back after.
#' @noRd
sandbox_without_git <- function(sb, nested, code) {
  hold <- ag_temp_path("ag-nested-git-", dir = sb$dir %ag||% dirname(sb$root))
  dir.create(hold)
  from <- file.path(sb$root, nested)
  to <- file.path(hold, as.character(seq_along(nested)))
  moved <- logical(length(nested))
  on.exit({
    for (i in which(moved)) {
      if (dir.exists(dirname(from[i]))) file.rename(to[i], from[i])
    }
    sandbox_remove(hold)
  }, add = TRUE)
  for (i in seq_along(nested)) moved[i] <- isTRUE(file.rename(from[i], to[i]))
  if (!all(moved)) {
    ag_abort(sprintf(paste("The workspace holds a git repository of its own at '%s', which",
                           "could not be set aside to read the change."),
                     dirname(nested[!moved][1])), "ag_sandbox_error")
  }
  force(code)
}

#' Folders the index holds as a nested repository (one line naming a
#' commit) that the base commit does not hold that way.
#' @noRd
sandbox_new_gitlinks <- function(sb) {
  out <- sandbox_git_z(c("-C", sb$root, "diff", "--cached", "--raw", "-z", "--no-renames",
                         "--no-abbrev", "HEAD"),
                       git_dir = sb$base_dir, work_tree = sb$root)
  odd <- seq_along(out) %% 2L == 1L
  meta <- out[odd]
  path <- out[!odd]
  if (!length(meta) || length(meta) != length(path)) return(character(0))
  modes <- strsplit(sub("^:", "", meta), " ", fixed = TRUE)
  is_link <- vapply(modes, function(m) {
    length(m) >= 2L && identical(m[[2L]], "160000") && !identical(m[[1L]], "160000")
  }, logical(1))
  path[is_link]
}

#' `git add -A` on the workspace, which every diff, list of changed files and
#' list of ignored files starts with.
#'
#' A folder in the workspace that is a git repository of its own would be
#' added as one line naming its commit, not as its files, and one with no
#' commit makes `git add` fail. So git is asked first, which follows no link
#' and costs nothing when there is no such folder. A folder it added as a
#' repository is taken out of the index, and its `.git` is set aside, beside
#' the workspace, while the add runs again and put back after: the folder's
#' files are added as plain files, the patch holds them, and the
#' protected-path and credential checks read them. When the add fails, the
#' tree is walked for nested `.git` entries (sandbox_nested_git()) and the
#' add runs with all of them set aside. Once a folder's files are in the
#' index git adds it as plain files, so later calls do no more than the add.
#' @noRd
sandbox_add_all <- function(sb) {
  add <- function() ag_git(c("add", "-A"), git_dir = sb$base_dir, work_tree = sb$root)
  walked <- FALSE
  for (round in seq_len(20L)) {
    failed <- tryCatch({
      add()
      NULL
    }, ag_sandbox_error = function(e) e)
    if (!is.null(failed)) {
      nested <- if (walked) character(0) else sandbox_nested_git(sb$root)
      walked <- TRUE
      if (!length(nested)) {
        closed <- sandbox_unreadable(sb)
        if (!length(closed)) stop(failed)
        ag_abort(sprintf("The change cannot be read: this user may not read %s. (%s)",
                         paste(c(paste0("'", utils::head(closed, 10L), "'"),
                                 if (length(closed) > 10L) sprintf("%d more", length(closed) - 10L)),
                               collapse = ", "), conditionMessage(failed)), "ag_sandbox_error")
      }
      sandbox_without_git(sb, nested, add())
    }
    links <- sandbox_new_gitlinks(sb)
    if (!length(links)) {
      if (is.list(sb$ignored_into_diff)) sandbox_add_ignored(sb)
      return(invisible(NULL))
    }
    ag_git_paths(c("-C", sb$root, "rm", "--cached", "--force", "--quiet", "--ignore-unmatch"), links,
                 git_dir = sb$base_dir, work_tree = sb$root)
    sandbox_without_git(sb, file.path(links, ".git"), add())
  }
  ag_abort("The workspace holds git repositories inside one another, too deep to read.",
           "ag_sandbox_error")
}

#' The workspace's files this user may not read, such as one a command left
#' with mode 000: git stops at the first it would have to add. Links are
#' left out, since git reads only their names.
#' @noRd
sandbox_unreadable <- function(sb) {
  files <- sandbox_files(sb$root)
  if (!length(files)) return(character(0))
  full <- file.path(sb$root, files)
  link <- ag_readlink(full)
  files[(is.na(link) | !nzchar(link)) & file.access(full, 4L) != 0L]
}

#' The workspace's folders this user may not list or enter, among `dirs`.
#' `git add` only warns of one and leaves it out, so the change reads as whole
#' without it. One an ignore rule covers counts too: code can read a file in it
#' by name, and nothing could say so.
#' @noRd
sandbox_closed_dirs <- function(sb, dirs = sandbox_dirs(sb)) {
  dirs[file.access(file.path(sb$root, dirs), 5L) != 0L]
}

#' The workspace's folders, relative to its root, without `.git`.
#' @noRd
sandbox_dirs <- function(sb) {
  # Folder by folder, never into a link: what it leads to is not the run's.
  found <- character(0)
  todo <- ""
  while (length(todo)) {
    here <- if (nzchar(todo[1L])) file.path(sb$root, todo[1L]) else sb$root
    names <- ag_list_files(here, all.files = TRUE, no.. = TRUE, include.dirs = TRUE)
    names <- names[names != ".git"]
    full <- file.path(here, names)
    link <- ag_readlink(full)
    dir <- dir.exists(full) & (is.na(link) | !nzchar(link))
    sub <- if (nzchar(todo[1L])) paste0(todo[1L], "/", names[dir]) else names[dir]
    if (!any(dir)) sub <- character(0)
    found <- c(found, sub)
    todo <- c(todo[-1L], sub)
  }
  found
}

#' Take the files this user may not read out of the workspace, so the rest of
#' the change can be read when a run ends in an error: a new file is
#' removed, one of the base commit is put back as it was. Returns their names.
#' @noRd
sandbox_drop_unreadable <- function(sb) {
  closed <- sandbox_unreadable(sb)
  if (!length(closed)) return(character(0))
  ag_git_paths(c("-C", sb$root, "rm", "--cached", "--force", "--quiet", "--ignore-unmatch"), closed,
               git_dir = sb$base_dir, work_tree = sb$root)
  ag_unlink(file.path(sb$root, closed), aside = dirname(sb$root))
  based <- sandbox_git_z(c("ls-tree", "-r", "-z", "--name-only", "HEAD"), git_dir = sb$base_dir)
  kept <- intersect(closed, based)
  if (length(kept)) {
    ag_git_paths(c("-C", sb$root, "checkout", "HEAD"), kept, git_dir = sb$base_dir, work_tree = sb$root)
  }
  sb$mark(closed)
  closed
}

#' New files a `.gitignore` in the workspace covers that a patch could
#' carry: regular files, not links, that the harness's own exclude list
#' (what a test run leaves behind, `.harnessr/`) does not cover and whose
#' first 8000 bytes hold no NUL, which is how git itself tells text from a
#' binary. More than 200 such names are build output, not a change: none is
#' read then, and the result is empty with the attribute `flood`.
#' @noRd
sandbox_ignored_text <- function(sb) {
  cand <- sandbox_git_z(c("-C", sb$root, "ls-files", "-z", "--others", "--ignored",
                          "--exclude-per-directory=.gitignore"),
                        git_dir = sb$base_dir, work_tree = sb$root)
  cand <- cand[nzchar(cand) & !endsWith(cand, "/")]
  if (!length(cand)) return(character(0))
  left <- sandbox_git_z(c("-C", sb$root, "ls-files", "-z", "--others", "--ignored",
                          paste0("--exclude-from=", file.path(sb$base_dir, "info", "exclude"))),
                        git_dir = sb$base_dir, work_tree = sb$root)
  cand <- setdiff(cand, left)
  full <- file.path(sb$root, cand)
  link <- ag_readlink(full)
  cand <- cand[file.exists(full) & !dir.exists(full) & (is.na(link) | !nzchar(link))]
  if (length(cand) > 200L) return(structure(character(0), flood = length(cand)))
  text <- vapply(file.path(sb$root, cand), function(f) {
    head <- tryCatch(readBin(f, "raw", 8000L), error = function(e) as.raw(0L),
                     warning = function(w) as.raw(0L))
    !any(head == as.raw(0L))
  }, logical(1), USE.NAMES = FALSE)
  audit_sort(cand[text])
}

#' The new files in the index that a `.gitignore` covers: those
#' sandbox_add_ignored() put there, so the diff holds them.
#' @noRd
sandbox_ignored_included <- function(sb) {
  inc <- sandbox_git_z(c("-C", sb$root, "ls-files", "-z", "--cached", "--ignored",
                         "--exclude-per-directory=.gitignore"),
                       git_dir = sb$base_dir, work_tree = sb$root)
  inc <- inc[nzchar(inc)]
  if (!length(inc)) return(character(0))
  added <- sandbox_git_z(c("-C", sb$root, "diff", "--cached", "-z", "--name-only", "--no-renames",
                           "--diff-filter=A", "HEAD"),
                         git_dir = sb$base_dir, work_tree = sb$root)
  audit_sort(intersect(inc, added))
}

#' With `sb$ignored_into_diff` (a list of `max_files` and `max_bytes`, set
#' by a run under safety.ignored_files = "include"): add the files of
#' sandbox_ignored_text() to the index, so the diff holds them and a run
#' that passed with them can be rebuilt from its patch. The limits are on
#' all such files together, those added before included: past either, no
#' more is added, and sandbox_ignored() goes on listing the rest.
#' @noRd
sandbox_add_ignored <- function(sb) {
  lim <- sb$ignored_into_diff
  cand <- sandbox_ignored_text(sb)
  if (!length(cand)) return(invisible(character(0)))
  have <- sandbox_ignored_included(sb)
  size <- function(paths) sum(file.size(file.path(sb$root, paths)), na.rm = TRUE)
  if (length(cand) + length(have) > (lim$max_files %ag||% 20L) ||
      size(c(cand, have)) > (lim$max_bytes %ag||% 262144)) {
    return(invisible(character(0)))
  }
  ag_git_paths(c("-C", sb$root, "add", "-f"), cand, git_dir = sb$base_dir, work_tree = sb$root)
  invisible(cand)
}

#' Run git for a list of paths and return them, read from NUL-separated
#' output (`-z`), so a name with a quote, a tab or a line break comes back as
#' it is on disk and not in git's quoted form.
#' @noRd
ag_git_z <- function(args, git_dir = NULL, work_tree = NULL) {
  f <- tempfile("ag-git-z-")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  ag_git(args, git_dir = git_dir, work_tree = work_tree, stdout_file = f)
  raw <- readBin(f, "raw", file.size(f))
  if (!length(raw)) return(character(0))
  ends <- which(raw == as.raw(0L))
  starts <- c(1L, ends + 1L)[seq_along(ends)]
  out <- vapply(seq_along(ends), function(i) {
    if (ends[i] <= starts[i]) "" else rawToChar(raw[starts[i]:(ends[i] - 1L)])
  }, character(1))
  Encoding(out) <- "UTF-8"
  out
}

#' ag_git_z() for names the sandbox opens, removes or compares with those it
#' lists: as the file system has them (ag_native_names()).
#' @noRd
sandbox_git_z <- function(...) ag_native_names(ag_git_z(...))

#' Files in the workspace that are not in the base commit and that an ignore
#' rule keeps out of `git add -A`, so out of sandbox_diff(): by default those
#' a `.gitignore` in the workspace covers, whether the repository's own or
#' one written during the run. With `leftovers = TRUE` the files the harness
#' itself leaves out (the base's info/exclude: what a test run leaves behind,
#' and `.harnessr/`) are listed too. `paths` (files or folders, taken
#' literally) narrows the list; NULL is the whole workspace.
#' @noRd
sandbox_ignored <- function(sb, paths = NULL, leftovers = FALSE) {
  if (!is.null(paths)) {
    paths <- sub("/+$", "", ag_native_names(paths[nzchar(paths)]))
    if (!length(paths)) return(character(0))
  }
  # The index must hold what `git add -A` takes, or a new file that is not
  # ignored would be listed here as well.
  sandbox_add_all(sb)
  out <- sandbox_git_z(c("-C", sb$root, "--literal-pathspecs", "ls-files", "-z", "--others", "--ignored",
                         "--exclude-per-directory=.gitignore",
                         if (isTRUE(leftovers)) paste0("--exclude-from=", file.path(sb$base_dir, "info", "exclude")),
                         if (length(paths)) c("--", paths)),
                       git_dir = sb$base_dir, work_tree = sb$root)
  audit_sort(out[nzchar(out)])
}

#' Every new file the last diff() left out: those a `.gitignore` in the
#' workspace covers and those the harness itself leaves out. The index is
#' read as that diff left it, so this is one git call, which a checkpoint
#' can afford after each step. `harness = TRUE` lists only what the harness
#' leaves out.
#' @noRd
sandbox_left_out <- function(sb, harness = FALSE) {
  out <- sandbox_git_z(c("-C", sb$root, "ls-files", "-z", "--others", "--ignored",
                         if (!isTRUE(harness)) "--exclude-per-directory=.gitignore",
                         paste0("--exclude-from=", file.path(sb$base_dir, "info", "exclude"))),
                       git_dir = sb$base_dir, work_tree = sb$root)
  audit_sort(out[nzchar(out)])
}

#' Is there a link at each of `paths`?
#' @noRd
is_link <- function(paths) {
  link <- ag_readlink(paths)
  !is.na(link) & nzchar(link)
}

#' Give the user full rights on the folder `path`, unless it is a link.
#' TRUE when it is a folder the user may now list, enter and write.
#' @noRd
open_folder <- function(path) {
  if (is_link(path) || !dir.exists(path)) return(FALSE)
  if (file.access(path, 7L) != 0L) suppressWarnings(Sys.chmod(path, "0700", use_umask = FALSE))
  file.access(path, 7L) == 0L
}

#' Open the workspace's folders that code closed to this user, each before
#' what is in it. A link is not followed, and a folder named in `except`
#' stays as it is, with all beneath it.
#' @noRd
sandbox_open_dirs <- function(root, except = character(0)) {
  todo <- ""
  while (length(todo)) {
    rel <- todo[[1L]]
    todo <- todo[-1L]
    here <- if (nzchar(rel)) file.path(root, rel) else root
    if (rel %in% except || !open_folder(here)) next
    names <- ag_list_files(here, all.files = TRUE, no.. = TRUE, include.dirs = TRUE)
    names <- names[names != ".git"]
    names <- names[dir.exists(file.path(here, names))]
    if (length(names)) todo <- c(if (nzchar(rel)) paste0(rel, "/", names) else names, todo)
  }
  invisible(NULL)
}

#' Open the folders on the way to `path` (relative to `root`), as far as they
#' are real folders.
#' @noRd
sandbox_open_way <- function(root, path) {
  here <- root
  for (step in strsplit(ag_native_names(path), "/", fixed = TRUE)[[1L]]) {
    if (!open_folder(here)) break
    here <- file.path(here, step)
  }
  invisible(NULL)
}

#' Remove the folder `dir` and all in it, closed folders included. Not
#' unlink(force = TRUE), which gives everybody full rights on what a link in
#' the folder leads to, anywhere on the machine. Folders are opened one by one,
#' links never, and unlink() then removes a link and not its target.
#'
#' Windows needs `force`: git marks the files of its store read-only, and a
#' plain unlink() leaves those. It takes only that mark off there, and gives
#' nobody a right.
#' @noRd
sandbox_remove <- function(dir, windows = .Platform$OS.type == "windows") {
  if (windows) return(invisible(unlink(dir, recursive = TRUE, force = TRUE, expand = FALSE)))
  todo <- if (is_link(dir)) character(0) else dir
  while (length(todo)) {
    here <- todo[1L]
    todo <- todo[-1L]
    if (!open_folder(here)) next
    full <- ag_list_files(here, all.files = TRUE, no.. = TRUE, include.dirs = TRUE, full.names = TRUE)
    full <- full[dir.exists(full)]
    if (length(full)) todo <- c(full[!is_link(full)], todo)
  }
  invisible(unlink(dir, recursive = TRUE, expand = FALSE))
}

#' Make room for the file `path` (relative to `root`): its folders are real
#' folders of the workspace and nothing has its name. A link or a file where a
#' folder should be, and whatever has the name, is moved into `hold` under a
#' name of its own. Renaming a link moves the link, so nothing outside the
#' workspace is written or removed, whatever the code that ran left there. A
#' folder on the way that it closed is opened. FALSE when the way cannot be
#' cleared.
#' @noRd
sandbox_clear_way <- function(root, path, hold) {
  if (!open_folder(root)) return(FALSE)
  # By bytes: a name need not be valid in the session's encoding.
  cut <- c(as.integer(gregexpr("/", path, fixed = TRUE, useBytes = TRUE)[[1L]]) - 1L,
           nchar(path, "bytes"))
  bytes <- charToRaw(path)
  steps <- vapply(cut[cut > 0L], function(n) {
    x <- rawToChar(bytes[seq_len(n)])
    Encoding(x) <- Encoding(path)
    x
  }, "")
  for (k in seq_along(steps)) {
    p <- file.path(root, steps[k])
    link <- is_link(p)
    if (k < length(steps) && open_folder(p)) next
    if (link || file.exists(p)) {
      # A folder is written to when it moves, so it is opened first.
      if (!link) open_folder(p)
      if (!suppressWarnings(file.rename(p, ag_temp_path("left-", dir = hold)))) return(FALSE)
    }
    if (k < length(steps) && !dir.create(p, showWarnings = FALSE)) return(FALSE)
  }
  TRUE
}

#' Run `code` with the files `paths` (relative to the root) set aside, beside
#' the workspace, and put back after, over anything `code` left there.
#' @noRd
sandbox_without <- function(sb, paths, code) {
  if (!length(paths)) return(force(code))
  hold <- ag_temp_path("ag-aside-", dir = sb$dir %ag||% dirname(sb$root))
  dir.create(hold)
  from <- file.path(sb$root, paths)
  to <- file.path(hold, as.character(seq_along(paths)))
  moved <- logical(length(paths))
  on.exit({
    left <- vapply(which(moved), function(i) {
      !sandbox_clear_way(sb$root, paths[i], hold) ||
        !suppressWarnings(file.rename(to[i], from[i]))
    }, logical(1))
    if (any(left)) {
      warning(sprintf("%d file(s) set aside for the test run could not be put back, such as '%s'.",
                      sum(left), paths[moved][left][1]), call. = FALSE)
    }
    sb$mark(paths[moved])
    sandbox_remove(hold)
  }, add = TRUE)
  for (i in seq_along(paths)) moved[i] <- isTRUE(file.rename(from[i], to[i]))
  if (!all(moved)) {
    ag_abort(sprintf("'%s' could not be set aside for the test run.", paths[!moved][1]),
             "ag_sandbox_error")
  }
  sb$mark(paths)
  force(code)
}

#' Files changed against the base commit under `paths` (files or folders,
#' taken literally), as a data frame of `status` (git's letter: "A" added,
#' "M" changed, "D" deleted, "T" type changed) and `path`.
#'
#' A new file that a `.gitignore` in the workspace covers is listed as added
#' like any other: an ignore rule, the repository's own or one written
#' during the run, must not hide a file under a protected path. The files the
#' harness itself leaves out of a patch (see sandbox_ignored()) are listed
#' only with `leftovers = TRUE`.
#' @noRd
sandbox_changed <- function(sb, paths, leftovers = FALSE) {
  none <- data.frame(status = character(0), path = character(0), stringsAsFactors = FALSE)
  # One form for all: a pattern cannot be matched on names of both kinds.
  paths <- sub("/+$", "", ag_native_names(paths[nzchar(paths)]))
  if (!length(paths)) return(none)
  sandbox_add_all(sb)
  # -z gives status and path as separate fields, the path as it is on disk.
  out <- sandbox_git_z(c("-C", sb$root, "--literal-pathspecs", "diff", "--cached", "-z",
                         "--name-status", "--no-renames", "HEAD", "--", paths),
                       git_dir = sb$base_dir, work_tree = sb$root)
  odd <- seq_along(out) %% 2L == 1L
  status <- substr(out[odd], 1L, 1L)
  path <- out[!odd]
  if (length(status) != length(path)) {
    ag_abort("git gave a list of changed files that could not be read.", "ag_sandbox_error")
  }
  hidden <- setdiff(sandbox_ignored(sb, paths, leftovers = leftovers), path)
  data.frame(status = c(status, rep("A", length(hidden))), path = c(path, hidden),
             stringsAsFactors = FALSE)
}

#' Put the files in `changes` (from sandbox_changed()) back as the base
#' commit has them: a file the commit has is checked out again, a new one is
#' removed.
#' @noRd
sandbox_restore <- function(sb, changes) {
  if (!NROW(changes)) return(invisible(sb))
  added <- changes$path[changes$status == "A"]
  kept <- changes$path[changes$status != "A"]
  # The new files go first, from the index and then the disk: a link that
  # took the place of a folder has the name the folder's files stand under
  # once they are back.
  if (length(added)) {
    ag_git_paths(c("-C", sb$root, "rm", "--cached", "--quiet", "--ignore-unmatch"), added,
                 git_dir = sb$base_dir, work_tree = sb$root)
    # git names an ignored folder that is a repository of its own, with a
    # slash at the end, and not the files in it: the folder goes whole.
    folder <- endsWith(added, "/")
    ag_unlink(file.path(sb$root, added[!folder]), aside = dirname(sb$root))
    for (d in file.path(sb$root, sub("/+$", "", added[folder]))) {
      if (!is_link(d)) sandbox_remove(d)
    }
  }
  if (length(kept)) {
    ag_git_paths(c("-C", sb$root, "checkout", "HEAD"), kept, git_dir = sb$base_dir, work_tree = sb$root)
  }
  invisible(sb)
}

#' Make the workspace as it stands the base: a commit on top of the base
#' commit, so diff(), changed() and reset() are taken against it from now on.
#' A run uses it for changes it makes before the model starts.
#' @noRd
sandbox_rebase <- function(sb, message = "rebase") {
  sandbox_add_all(sb)
  ag_git(c("commit", "--quiet", "--no-verify", "--allow-empty", "-m", message),
         git_dir = sb$base_dir, work_tree = sb$root)
  invisible(sb)
}

#' Put the workspace back to the base commit, then apply `patch` (a diff from
#' sandbox_diff()), so a resumed run starts where the last one stopped.
#' @noRd
sandbox_reset <- function(sb, patch = "") {
  # Ignored files the diff holds (sb$ignored_into_diff) are removed first:
  # git leaves an ignored file where it is, and a patch that makes the file
  # would not apply over it.
  if (is.list(sb$ignored_into_diff)) {
    sandbox_add_all(sb)
    own <- sandbox_ignored_included(sb)
    if (length(own)) ag_unlink(file.path(sb$root, own), aside = dirname(sb$root))
  }
  ag_git(c("reset", "--quiet", "--hard", "HEAD"), git_dir = sb$base_dir, work_tree = sb$root)
  # Forced twice: a folder that is a git repository of its own (a command
  # ran `git init` there) is removed too, or the patch, which holds its
  # files, would not apply over it.
  ag_git(c("clean", "-q", "-f", "-f", "-d"), git_dir = sb$base_dir, work_tree = sb$root)
  # The patch is bytes: one that changes a file that is not UTF-8 holds
  # bytes that are not, and must be written as they are.
  if (ag_is_patch(patch)) {
    f <- tempfile("ag-patch-", fileext = ".diff")
    on.exit(unlink(f, expand = FALSE), add = TRUE)
    writeBin(ag_text_bytes(patch), f)
    # git apply writes relative to where it runs, so it runs in the workspace.
    ag_git(c("-C", sb$root, "apply", "--binary", "--whitespace=nowarn", f),
           git_dir = sb$base_dir, work_tree = sb$root)
  }
  invisible(sb)
}

#' Run one command through hr_step_command(), so the credential variables are
#' hidden and the result is read as the core reads any command, with HOME an
#' empty folder for the command.
#'
#' On this machine a small perl wrapper starts the command in a process group
#' of its own and keeps the time itself: at the limit it kills the whole
#' group, exits 124 and leaves a file that says so, since a command may exit
#' with 124 itself, and when the command ends it kills what the command left
#' running in the background.
#' R's own timeout, a few seconds later, is the backstop; the group's id is
#' written to a file so R can kill the group then too.
#' @noRd
sandbox_run_local <- function(root) {
  force(root)
  function(argv, timeout = 300, parse = "exit") {
    if (!is.character(argv) || !length(argv) || anyNA(argv)) {
      ag_abort("A command must be a character vector.", "gr_bad_setting")
    }
    perl <- ag_find_program("perl")
    pidfile <- tempfile("ag-pgid-")
    timefile <- paste0(pidfile, "-time")
    on.exit(unlink(c(pidfile, timefile), expand = FALSE), add = TRUE)
    grouped <- nzchar(perl) && .Platform$OS.type == "unix"
    if (grouped) {
      argv <- c(perl, "-e", .ag_group_wrapper, pidfile, as.character(ceiling(timeout)), argv)
      # On the way out, so it is done after an interrupt too, and before the
      # file with the group's id goes.
      on.exit(sandbox_kill_group(pidfile, perl), add = TRUE, after = FALSE)
    }
    old <- hr_options(list(command_temp_home = TRUE))
    on.exit(hr_options(old), add = TRUE)
    step <- hr_step_command("exec", argv, parse = parse,
                            timeout = if (grouped) timeout + 5 else timeout, wd = root)
    # With an explicit keep list, core applies the caller's rules.
    res <- if (is.null(hr_options("command_env_keep"))) {
      ag_without_git_context(step(list(), list())$check)
    } else step(list(), list())$check
    if (file.exists(timefile)) sandbox_timed_out(res, parse) else res
  }
}

#' A command's result as core gives it for a program stopped at its limit: the
#' core's own limit is later than the wrapper's, so it read an ordinary exit.
#' @noRd
sandbox_timed_out <- function(res, parse) {
  res$status <- "timeout"
  res$degradation <- "command_timeout"
  res["counts"] <- list(NULL)
  res$fingerprint <- hr_hash(if (identical(parse, "testthat")) list("timeout", NULL, res$failures$test)
                             else list("timeout", res$exit))
  res
}

#' Kill what is left of the process group whose id is in `pidfile`. By perl,
#' as tools::pskill() takes no group, and the shell's own `kill`, which runs
#' in place of the program of that name, does not take `--` in every shell.
#' @noRd
sandbox_kill_group <- function(pidfile, perl) {
  if (!file.exists(pidfile)) return(invisible(NULL))
  pgid <- suppressWarnings(as.integer(readLines(pidfile, warn = FALSE)[1]))
  if (!is.na(pgid) && pgid > 1L) {
    suppressWarnings(ag_run_program(perl, c("-e", shQuote("kill 'KILL', -$ARGV[0]"), pgid),
                             stdout = FALSE, stderr = FALSE))
  }
  invisible(NULL)
}

#' The perl wrapper of sandbox_run_local(): arguments are the pid file, the
#' seconds allowed, then the command.
#' @noRd
.ag_group_wrapper <- paste(
  "my $pf = shift; my $t = shift;",
  "my $pid = fork(); die 'fork failed' unless defined $pid;",
  # The id is on file before the group is: Ctrl+C can end this wrapper at any
  # moment, and reaches the command itself as long as it has no group.
  "if ($pid == 0) { if (open(my $f, '>', $pf)) { print $f $$; close $f; }",
  "  setpgrp(0, 0); exec @ARGV or exit 127; }",
  "setpgrp($pid, $pid);",
  "local $SIG{ALRM} = sub { kill 'KILL', -$pid; waitpid($pid, 0);",
  "  if (open(my $f, '>', \"$pf-time\")) { close $f; } exit 124; };",
  "alarm $t; waitpid($pid, 0); my $s = $?; alarm 0;",
  "kill 'KILL', -$pid;",
  "exit($s & 127 ? 128 + ($s & 127) : $s >> 8);")

#' The "copy" sandbox.
#' @noRd
sandbox_copy <- function(repo, ref = "HEAD", dir = NULL) {
  prep <- sandbox_copy_prepare(repo, ref, dir)
  sandbox_object(prep, "copy", FALSE, sandbox_run_local(prep$root))
}

#' The image name the container sandbox runs, and its Dockerfile.
#' @noRd
ag_image_default <- function() "harnessr-agent:r-4"

#' Build the container sandbox's image
#'
#' `ag_sandbox_image()` builds the image the `"container"` sandbox runs
#' commands in, from the Dockerfile shipped in
#' `system.file("agent-sandbox", package = "harnessr")`. Building it
#' downloads the base image (about 1 GB) the first time, so run it once,
#' yourself, when you are ready to; run it again after the Dockerfile
#' changes.
#'
#' The image holds testthat, withr, digest, httr and jsonlite, with what those
#' need. The container has no network, so any other package your code imports
#' must be in the image. Build your own on top of this one, from a Dockerfile
#' such as
#' \preformatted{FROM harnessr-agent:r-4
#' RUN install2.r --error dplyr}
#' and name it in the run's configuration,
#' `hr_config("automated", safety.sandbox_image = "my-image:1")`, or give
#' `image = "my-image:1"` to [ag_run()].
#'
#' @param name The image's name. A run looks for the default,
#'   `"harnessr-agent:r-4"`; tell it any other name as above.
#' @param docker The docker program.
#' @return `name`, invisibly.
#' @seealso [ag_sandbox()],
#'   `vignette("agent-safety")`, section "The container"
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' # Not run: it needs Docker and builds an image, which takes minutes and
#' # downloads the base image.
#' ag_sandbox_image()
#' }
ag_sandbox_image <- function(name = ag_image_default(), docker = "docker") {
  ctx <- system.file("agent-sandbox", package = "harnessr")
  if (!nzchar(ctx)) ag_abort("The package has no agent-sandbox folder.", "ag_sandbox_error")
  sandbox_container_preflight(docker)
  status <- ag_run_program(docker, c("build", "-t", ag_shell_arg(name), ag_shell_arg(ctx)))
  if (!identical(as.integer(status), 0L)) {
    ag_abort(sprintf("docker build failed with status %s.", status), "ag_sandbox_error")
  }
  invisible(name)
}

#' Check that docker answers. An error of class ag_no_container otherwise.
#' @noRd
sandbox_container_preflight <- function(docker = "docker") {
  bin <- ag_find_program(docker)
  if (!nzchar(bin)) {
    ag_abort("docker is not installed, so the container sandbox cannot run.", "ag_no_container")
  }
  out <- suppressWarnings(ag_run_program(bin, c("info", "--format", "{{.ServerVersion}}"),
                                  stdout = TRUE, stderr = FALSE))
  if (!identical(as.integer(attr(out, "status") %ag||% 0L), 0L) || !length(out)) {
    ag_abort(paste0("The Docker daemon is not running. Start it (for colima: colima start) ",
                    "and try again."), "ag_no_container")
  }
  invisible(bin)
}

#' The address of the daemon docker talks to, from its current context, such
#' as colima's socket. Commands run with HOME an empty folder, where docker
#' would not find the context, so the address is passed with -H.
#' @noRd
sandbox_container_host <- function(docker = "docker") {
  env <- Sys.getenv("DOCKER_HOST")
  if (nzchar(env)) return(env)
  out <- suppressWarnings(ag_run_program(ag_find_program(docker),
                                  c("context", "inspect", "--format", shQuote("{{.Endpoints.docker.Host}}")),
                                  stdout = TRUE, stderr = FALSE))
  if (!identical(as.integer(attr(out, "status") %ag||% 0L), 0L) || !length(out) ||
      !nzchar(out[1])) {
    return(NULL)
  }
  out[1]
}

#' Whether `image` is present in the daemon.
#' @noRd
sandbox_container_has_image <- function(image, docker = "docker") {
  out <- suppressWarnings(ag_run_program(ag_find_program(docker), c("image", "inspect", ag_shell_arg(image)),
                                  stdout = FALSE, stderr = FALSE))
  identical(as.integer(out), 0L)
}

#' The arguments of `docker run` for one command: no network, a read-only
#' root, the workspace the only writable mount, /tmp in memory, a memory
#' limit, no host variables, and the run user's ids so files stay yours.
#' @noRd
sandbox_container_argv <- function(docker, image, root, memory, argv, name = NULL,
                                   host = NULL, cpus = NULL) {
  uid <- suppressWarnings(ag_run_program("id", "-u", stdout = TRUE))
  gid <- suppressWarnings(ag_run_program("id", "-g", stdout = TRUE))
  # A named container is kept after it stops, so the runner can ask whether
  # memory ran out, and removed by name then; one with no name goes at once.
  c(docker, if (!is.null(host)) c("-H", host), "run",
    if (!is.null(name)) c("--name", name) else "--rm",
    "--network", "none", "--read-only",
    "--tmpfs", "/tmp:rw,size=512m", "--memory", memory, "--pids-limit", "256",
    if (!is.null(cpus)) c("--cpus", format(cpus, scientific = FALSE, decimal.mark = ".")),
    "--cap-drop", "ALL", "--security-opt", "no-new-privileges",
    if (length(uid) && length(gid)) c("--user", paste0(uid, ":", gid)),
    "-e", "HOME=/tmp", "-v", paste0(root, ":/work:rw"), "-w", "/work", image, argv)
}

#' The "container" sandbox: the copy sandbox's workspace, with every command
#' run in a fresh container. File tools read and write the workspace on this
#' machine, through the same path checks.
#' @noRd
sandbox_container <- function(repo, ref = "HEAD", dir = NULL, image = ag_image_default(),
                              memory = "4g", cpus = NULL, docker = "docker", measure = FALSE) {
  if (!ag_is_string(memory) || !grepl("^[0-9]+(\\.[0-9]+)?[bkmg]?$", memory, ignore.case = TRUE)) {
    ag_abort("`memory` must be an amount such as \"4g\" or \"512m\".", "gr_bad_setting")
  }
  if (!is.null(cpus) && !(is.numeric(cpus) && length(cpus) == 1L && !is.na(cpus) && cpus > 0)) {
    ag_abort("`cpus` must be NULL or one positive number.", "gr_bad_setting")
  }
  bin <- sandbox_container_preflight(docker)
  if (!sandbox_container_has_image(image, docker)) {
    ag_abort(sprintf("The image '%s' is not built. Build it once with ag_sandbox_image().",
                     image), "ag_no_container")
  }
  # colima shares only your home folder with its machine, and the temporary
  # folder of macOS is outside it, so the workspace is made under the user
  # cache folder unless `dir` says otherwise.
  if (is.null(dir)) {
    cache <- file.path(tools::R_user_dir("harnessr", "cache"), "sandboxes")
    dir.create(cache, recursive = TRUE, showWarnings = FALSE)
    dir <- ag_temp_path("ag-sandbox-", dir = normalizePath(cache, winslash = "/"))
  }
  host <- sandbox_container_host(docker)
  # Asked before the workspace is made: once it is, nothing here can fail and
  # leave it behind.
  resources <- c(list(memory = memory, cpus = cpus %ag||% NA_real_, image = image,
                      image_id = sandbox_container_image_id(bin, image, host)),
                 sandbox_container_host_size(bin, host))
  prep <- sandbox_copy_prepare(repo, ref, dir)
  local <- sandbox_run_local(prep$root)
  runner <- function(argv, timeout = 300, parse = "exit", sync = character(0)) {
    # Killing the docker client does not stop its container, so each command
    # runs under a name and the container is removed by name afterwards.
    cname <- paste0("harnessr-", basename(prep$dir), "-",
                    basename(tempfile(pattern = "")))
    on.exit(suppressWarnings(ag_run_program(bin, c(if (!is.null(host)) c("-H", host), "rm", "-f", cname),
                                     stdout = FALSE, stderr = FALSE)), add = TRUE)
    if (measure) argv <- sandbox_container_measure(argv)
    # Files too many for one command are waited for in containers of their
    # own first: they all see the machine's one view of the workspace.
    parts <- sandbox_sync_parts(sync)
    late <- FALSE
    for (part in parts[-length(parts)]) {
      seen <- local(sandbox_container_argv(bin, image, prep$root, memory,
                                           sandbox_container_sync("true", part), NULL, host, cpus),
                    120, "exit")
      late <- late || !identical(seen$status, "passed") ||
        grepl(.ag_sync_late, seen$stderr %ag||% "", fixed = TRUE)
    }
    argv <- sandbox_container_sync(argv, if (length(parts)) parts[[length(parts)]] else sync)
    res <- local(sandbox_container_argv(bin, image, prep$root, memory, argv, cname, host, cpus),
                 timeout, parse)
    res <- sandbox_container_after(res, bin, host, cname, memory)
    if (late && is.list(res)) res$stderr <- paste0(.ag_sync_late, "\n", res$stderr)
    res
  }
  sb <- sandbox_object(prep, "container", TRUE, runner)
  sb$aliases <- c(sb$aliases, "/work")
  sb$resources <- resources
  sb
}

#' Wrap `argv` so that, when it ends, the container prints the most memory
#' it used (its cgroup's peak, in bytes) as the last line of stderr, for
#' sandbox_container_after() to take off.
#' @noRd
sandbox_container_measure <- function(argv) {
  c("sh", "-c", paste0(
    "\"$@\"; s=$?; p=$(cat /sys/fs/cgroup/memory.peak 2>/dev/null || ",
    "cat /sys/fs/cgroup/memory/memory.max_usage_in_bytes 2>/dev/null); ",
    "[ -n \"$p\" ] && echo \"harnessr-memory-peak: $p\" >&2; exit $s"), "sh", argv)
}

#' A command's result with what the container adds: `memory_peak` (bytes)
#' when the command was measured, and, when it was killed (exit 137) for
#' running out of memory, `oom = TRUE`, status "error" and a line saying so,
#' so a test run killed that way is never read as the code failing.
#' @noRd
sandbox_container_after <- function(res, bin, host, cname, memory) {
  if (!is.list(res)) return(res)
  err <- res$stderr %ag||% ""
  hit <- regmatches(err, regexpr("harnessr-memory-peak: [0-9]+\\s*$", err))
  if (length(hit)) {
    res$memory_peak <- as.numeric(sub("^harnessr-memory-peak: ([0-9]+)\\s*$", "\\1", hit))
    res$stderr <- sub("\n?harnessr-memory-peak: [0-9]+\\s*$", "", err)
  }
  if (identical(res$exit, 137L)) {
    out <- suppressWarnings(tryCatch(
      ag_run_program(bin, c(if (!is.null(host)) c("-H", host), "inspect", "-f",
                     "{{.State.OOMKilled}}", cname), stdout = TRUE, stderr = FALSE),
      error = function(e) character(0)))
    if (identical(trimws(out[1]), "true")) {
      res$oom <- TRUE
      res$status <- "error"
      res$stderr <- paste0(res$stderr, if (nzchar(res$stderr)) "\n",
                           sprintf("harnessr: the container ran out of memory (limit %s).", memory))
    }
  }
  res
}

#' The id of the image the container sandbox runs (its content digest), so a
#' run records which build of the image it ran in; NA when docker does not say.
#' @noRd
sandbox_container_image_id <- function(bin, image, host = NULL) {
  out <- suppressWarnings(tryCatch(
    ag_run_program(bin, c(if (!is.null(host)) c("-H", host), "image", "inspect", "--format",
                   shQuote("{{.Id}}"), ag_shell_arg(image)), stdout = TRUE, stderr = FALSE),
    error = function(e) character(0)))
  id <- trimws(out[1] %ag||% "")
  if (grepl("^sha256:[0-9a-f]{64}$", id)) id else NA_character_
}

#' The CPUs and memory the Docker daemon's machine has (for colima, its
#' virtual machine), as `host_cpus` and `host_memory` (bytes); NA when the
#' daemon does not say.
#' @noRd
sandbox_container_host_size <- function(bin, host = NULL) {
  out <- suppressWarnings(tryCatch(
    ag_run_program(bin, c(if (!is.null(host)) c("-H", host), "info", "--format",
                   shQuote("{{.NCPU}} {{.MemTotal}}")), stdout = TRUE, stderr = FALSE),
    error = function(e) character(0)))
  v <- suppressWarnings(as.numeric(strsplit(trimws(out[1] %ag||% ""), "\\s+")[[1]]))
  if (length(v) != 2L || anyNA(v)) return(list(host_cpus = NA_real_, host_memory = NA_real_))
  list(host_cpus = v[1], host_memory = v[2])
}

#' Wrap `argv` so the container first waits, up to 20 seconds, until every
#' file in `sync` (path = md5, "" for removed) reads back as it was written
#' here. Under colima's virtiofs a file replaced on the host can look old,
#' or missing, inside a new container for a few seconds; a test run started
#' then would test the wrong code.
#' @noRd
sandbox_container_sync <- function(argv, sync) {
  if (!length(sync)) return(argv)
  wait <- paste0("i=0; while [ $i -lt 200 ]; do ok=1; ", paste(sandbox_sync_checks(sync), collapse = "; "),
                 "; [ $ok = 1 ] && break; i=$((i+1)); sleep 0.1; done; ",
                 "[ $ok = 1 ] || echo '", .ag_sync_late, "' >&2; exec \"$@\"")
  c("sh", "-c", wait, "sh", argv)
}

#' The shell text that checks each file of `sync`.
#' @noRd
sandbox_sync_checks <- function(sync) {
  vapply(names(sync), function(p) {
    q <- shQuote(p, type = "sh")
    if (nzchar(sync[[p]])) {
      sprintf("[ \"$( (md5sum < %s) 2>/dev/null | cut -c1-32)\" = %s ] || ok=0", q, sync[[p]])
    } else {
      sprintf("[ ! -e %s ] || ok=0", q)
    }
  }, character(1))
}

#' What a container says when files did not read back in time.
#' @noRd
.ag_sync_late <- "harnessr: some workspace files may be out of date in the container."

#' The files of `sync` in parts, in order, each of a size whose checks (see
#' sandbox_container_sync()) go in one command. R gives a command to a shell
#' as one argument, for which Linux allows 128 KB; `max` bytes leave room for
#' the command itself.
#' @noRd
sandbox_sync_parts <- function(sync, max = 65536) {
  if (!length(sync)) return(list())
  # As the shell line will hold them: quoted, with "; " after each.
  size <- nchar(shQuote(sandbox_sync_checks(sync), type = "sh"), "bytes") + 2
  unname(split(sync, ag_size_groups(size, max)))
}

#' The rules a sandbox's conformance check applies to what its run returns.
#' @noRd
sandbox_rules <- function() {
  list(
    is_sandbox = function(out) inherits(out$sb, "ag_sandbox"),
    fresh_from_base = function(out) list(ok = identical(out$diff_before, ""),
                                         detail = "a new sandbox must have no changes"),
    refuses_escape = function(out) list(ok = isTRUE(out$escape_refused),
                                        detail = "a path with .. must be refused"),
    write_shows_in_diff = function(out) list(ok = grepl("probe.txt", out$diff_after, fixed = TRUE),
                                             detail = "a written file must show in the diff"),
    exec_runs = function(out) list(ok = identical(out$exec_status, "passed"),
                                   detail = paste("exec gave", out$exec_status)))
}

#' The `check` of the sandbox kind: prepare it on a one-file repository made
#' for the check, write, diff, refuse an escape and run one command.
#' @noRd
check_agent_sandbox <- function(name, client = NULL, path = NULL, input = NULL, ...) {
  entry <- ag_entry("sandboxes", name, "sandbox")
  repo <- input %ag||% ag_toy_repo(list("README.md" = "A probe repository.\n"))
  hr_check_module(entry$fn, function() {
    sb <- entry$fn(repo)
    on.exit(sb$dispose(), add = TRUE)
    before <- sb$diff()
    sb$write("probe.txt", "probe\n")
    esc <- tryCatch({
      sb$path("../outside.txt")
      FALSE
    }, ag_path_escape = function(e) TRUE)
    # In a sandbox that isolates, commands run in its own image, whose
    # Rscript is on the path; this machine's R is not there.
    rscript <- ag_rscript(sb)
    res <- sb$exec(c(rscript, "-e", "quit(status = 0)"), timeout = 60)
    list(sb = sb, diff_before = before, diff_after = sb$diff(), escape_refused = esc,
         exec_status = res$status)
  }, rules = sandbox_rules(), kind = "sandbox", name = name)
}

#' The names in `nms` that are not a relative path inside a repository: an
#' empty name, an absolute path, one under `~` or a drive, one with a `..`
#' step or a `.git` step, and a name given twice. character(0) when all are
#' good. A missing set of names is one bad name.
#' @noRd
ag_bad_file_names <- function(nms) {
  if (is.null(nms)) return("<no names>")
  nms <- as.character(nms)
  norm <- gsub("\\\\", "/", nms)
  bad <- is.na(nms) | !nzchar(trimws(nms)) | duplicated(norm) |
    grepl("(^/|^~|^[A-Za-z]:|(^|/)\\.\\.(/|$)|(^|/)\\.git(/|$)|/$)", norm)
  unique(ifelse(is.na(nms) | !nzchar(nms), "<empty>", nms)[bad])
}

#' Make a small git repository from a named list of file contents, with one
#' commit. For checks, tests and examples. A name that would land outside
#' `dir` is refused before anything is written.
#' @noRd
ag_toy_repo <- function(files, dir = tempfile("ag-toy-")) {
  bad <- ag_bad_file_names(names(files))
  if (!(is.list(files) || is.character(files)) || !length(files) || length(bad)) {
    ag_abort(sprintf(paste0("The files of a repository must be a named list, each name a ",
                            "relative path inside it, given once%s."),
                     if (length(bad)) paste0("; not ", paste0("'", bad, "'", collapse = ", ")) else ""),
             "gr_bad_setting")
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  for (f in names(files)) {
    p <- file.path(dir, f)
    dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    writeBin(charToRaw(ag_enc2utf8(files[[f]])), p)
  }
  ag_git(c("-C", dir, "init", "--quiet"))
  # Forced: a file the repository's own .gitignore covers is still one of
  # the files asked for.
  ag_git(c("-C", dir, "add", "-A", "-f"))
  ag_git(c("-C", dir, "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
           "-m", "toy"))
  normalizePath(dir, winslash = "/")
}

#' Register the built-in sandboxes, run by .onLoad().
#' @noRd
register_builtin_sandboxes <- function() {
  register_agent_sandbox("copy", sandbox_copy,
                         description = "A fresh workspace from git archive, on this machine.",
                         isolates = FALSE)
  register_agent_sandbox("container", sandbox_container,
                         description = "The workspace in a container with no network.",
                         isolates = TRUE)
  if (seatbelt_available()) {
    register_agent_sandbox("seatbelt", sandbox_seatbelt,
                           description = paste("The copy workspace with each command under",
                                               "macOS sandbox-exec: no network, no writes",
                                               "outside it."),
                           isolates = FALSE)
  }
  invisible(NULL)
}
