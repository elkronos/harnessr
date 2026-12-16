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
#' copied.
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
#'   `"copy"` it is for offline clients only.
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
#'   the workspace differ. The user's own git ignore file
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
#' @seealso [ag_run()]
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' sb <- ag_sandbox(".")
#' sb$files()[1:5]
#' sb$write("NOTES.txt", "a note")
#' cat(sb$diff())
#' sb$dispose()
#' }
ag_sandbox <- function(repo, ref = "HEAD", kind = "copy", dir = NULL, ...) {
  entry <- ag_entry("sandboxes", kind, "sandbox")
  sb <- entry$fn(repo, ref = ref, dir = dir, ...)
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

#' Run git with arguments, from R, for the sandbox's own bookkeeping (never a
#' model's command). Returns stdout; an error of class ag_sandbox_error when
#' git fails.
#' @noRd
ag_git <- function(args, git_dir = NULL, work_tree = NULL, input = NULL, stdout_file = NULL) {
  git <- Sys.which("git")
  if (!nzchar(git)) ag_abort("git is not installed; a sandbox needs it.", "ag_sandbox_error")
  # No ignore file of the user's is read either. GIT_CONFIG_GLOBAL below
  # stops the config file, but git still reads its default excludes file
  # ($XDG_CONFIG_HOME/git/ignore, else ~/.config/git/ignore) unless
  # core.excludesFile names another: the null device, so `git add -A` takes
  # a new file whatever that file says, and a command in the workspace that
  # writes it cannot hide a file from the protected-path check.
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  pre <- c("-c", paste0("core.excludesFile=", null_device),
           if (!is.null(git_dir)) paste0("--git-dir=", git_dir),
           if (!is.null(work_tree)) paste0("--work-tree=", work_tree))
  err <- tempfile("ag-git-err-")
  on.exit(unlink(err), add = TRUE)
  # The user's git settings are not read: a hook or a filter there must not
  # run on the sandbox, and the result must not depend on them.
  env <- c("GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null", "GIT_TERMINAL_PROMPT=0",
           "GIT_AUTHOR_NAME=harnessr", "GIT_AUTHOR_EMAIL=harnessr@localhost",
           "GIT_COMMITTER_NAME=harnessr", "GIT_COMMITTER_EMAIL=harnessr@localhost")
  out <- suppressWarnings(system2(git, shQuote(c(pre, args)), stdout = stdout_file %ag||% TRUE,
                                  stderr = err, env = env, input = input))
  status <- attr(out, "status") %ag||% 0L
  if (!identical(as.integer(status), 0L)) {
    msg <- paste(readLines(err, warn = FALSE), collapse = " ")
    ag_abort(sprintf("git %s failed: %s", args[1], msg), "ag_sandbox_error")
  }
  if (is.null(stdout_file)) out else invisible(NULL)
}

#' Prepare the copy sandbox: a workspace from `git archive` at `ref`, and a
#' base git folder beside it whose one commit is that tree.
#' @noRd
sandbox_copy_prepare <- function(repo, ref = "HEAD", dir = NULL) {
  if (!ag_is_string(repo) || !dir.exists(repo)) {
    ag_abort("`repo` must be a folder inside a git repository.", "ag_sandbox_error")
  }
  if (!ag_is_string(ref)) ag_abort("`ref` must be one commit, branch or tag.", "ag_sandbox_error")
  top <- ag_git(c("-C", normalizePath(repo), "rev-parse", "--show-toplevel"))
  commit <- ag_git(c("-C", top, "rev-parse", "--verify", paste0(ref, "^{commit}")))
  dir <- dir %ag||% tempfile("ag-sandbox-")
  if (dir.exists(dir) && length(list.files(dir, all.files = TRUE, no.. = TRUE))) {
    ag_abort(sprintf("The sandbox folder '%s' is not empty.", dir), "ag_sandbox_error")
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dir <- normalizePath(dir, winslash = "/")
  ws <- file.path(dir, "workspace")
  base <- file.path(dir, "base.git")
  dir.create(ws)
  tar_file <- file.path(dir, "base.tar")
  ag_git(c("-C", top, "archive", "--format=tar", "-o", tar_file, commit))
  # git archive writes the commit id in a pax header, which R's own untar
  # skips with a warning; the header holds nothing the workspace needs.
  withCallingHandlers(utils::untar(tar_file, exdir = ws, tar = "internal"),
                      warning = function(w) {
                        if (grepl("pax global", conditionMessage(w), fixed = TRUE)) {
                          invokeRestart("muffleWarning")
                        }
                      })
  unlink(tar_file)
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
  ag_git(c("add", "-A"), git_dir = base, work_tree = ws)
  ag_git(c("commit", "--quiet", "--no-verify", "-m", paste("base", commit)),
         git_dir = base, work_tree = ws)
  list(dir = dir, root = normalizePath(ws, winslash = "/"), base_dir = base, base = commit)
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
      sb$pending[[p]] <- if (file.exists(f) && !dir.exists(f)) unname(tools::md5sum(f)) else ""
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
  sb$read <- function(path) {
    p <- sb$path(path)
    if (!file.exists(p) || dir.exists(p)) {
      ag_abort(sprintf("No file '%s' in the workspace.", path), "ag_no_file")
    }
    txt <- rawToChar(readBin(p, "raw", file.size(p)))
    Encoding(txt) <- "UTF-8"
    txt
  }
  sb$write <- function(path, text) {
    p <- sb$path(path)
    dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    # Written beside the file, then renamed over it: a reader never sees half.
    tmp <- tempfile(".ag-write-", tmpdir = dirname(p))
    con <- file(tmp, open = "wb")
    writeBin(charToRaw(enc2utf8(text)), con)
    close(con)
    if (!file.rename(tmp, p)) {
      unlink(tmp)
      ag_abort(sprintf("Could not write '%s'.", path), "ag_sandbox_error")
    }
    sb$mark(sb$rel(p))
    invisible(path)
  }
  sb$remove <- function(paths) {
    for (path in paths) {
      p <- sb$path(path)
      unlink(p)
      # A folder (the root itself, ".", included) is one unlink() leaves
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
      stats::setNames(if (length(f)) unname(tools::md5sum(file.path(sb$root, f))) else character(0), f)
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
  sb$files <- function() {
    f <- list.files(sb$root, recursive = TRUE, all.files = TRUE, no.. = TRUE)
    sort(f[!grepl("(^|/)\\.git(/|$)", f)], method = "radix")
  }
  sb$diff <- function() sandbox_diff(sb)
  sb$changed <- function(paths, leftovers = FALSE) sandbox_changed(sb, paths, leftovers)
  sb$ignored <- function(paths = NULL, leftovers = FALSE) sandbox_ignored(sb, paths, leftovers)
  sb$restore <- function(changes) sb$track(sandbox_restore(sb, changes))
  sb$reset <- function(patch = "") sb$track(sandbox_reset(sb, patch))
  sb$rebase <- function(message = "rebase") sandbox_rebase(sb, message)
  sb$dispose <- function() {
    unlink(sb$dir, recursive = TRUE, force = TRUE)
    invisible(NULL)
  }
  class(sb) <- "ag_sandbox"
  sb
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
  path <- gsub("\\\\", "/", path)
  for (a in aliases) {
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
  cur <- root
  for (p in parts) {
    cur <- file.path(cur, p)
    link <- Sys.readlink(cur)
    is_link <- !is.na(link) && nzchar(link)
    if (is_link && !file.exists(cur)) {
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
  ag_git(c("add", "-A"), git_dir = sb$base_dir, work_tree = sb$root)
  out <- ag_git(c("diff", "--cached", "--no-color", "--binary", "--no-ext-diff", "HEAD"),
                git_dir = sb$base_dir, work_tree = sb$root)
  if (!length(out)) return("")
  paste0(paste(out, collapse = "\n"), "\n")
}

#' Run git for a list of paths and return them, read from NUL-separated
#' output (`-z`), so a name with a quote, a tab or a line break comes back as
#' it is on disk and not in git's quoted form.
#' @noRd
ag_git_z <- function(args, git_dir = NULL, work_tree = NULL) {
  f <- tempfile("ag-git-z-")
  on.exit(unlink(f), add = TRUE)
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
    paths <- sub("/+$", "", paths[nzchar(paths)])
    if (!length(paths)) return(character(0))
  }
  # The index must hold what `git add -A` takes, or a new file that is not
  # ignored would be listed here as well.
  ag_git(c("add", "-A"), git_dir = sb$base_dir, work_tree = sb$root)
  out <- ag_git_z(c("-C", sb$root, "--literal-pathspecs", "ls-files", "-z", "--others", "--ignored",
                    "--exclude-per-directory=.gitignore",
                    if (isTRUE(leftovers)) paste0("--exclude-from=", file.path(sb$base_dir, "info", "exclude")),
                    if (length(paths)) c("--", paths)),
                  git_dir = sb$base_dir, work_tree = sb$root)
  sort(out[nzchar(out)], method = "radix")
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
  paths <- sub("/+$", "", paths[nzchar(paths)])
  if (!length(paths)) return(none)
  ag_git(c("add", "-A"), git_dir = sb$base_dir, work_tree = sb$root)
  # -z gives status and path as separate fields, the path as it is on disk.
  out <- ag_git_z(c("-C", sb$root, "--literal-pathspecs", "diff", "--cached", "-z",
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
  if (length(kept)) {
    ag_git(c("-C", sb$root, "--literal-pathspecs", "checkout", "HEAD", "--", kept),
           git_dir = sb$base_dir, work_tree = sb$root)
  }
  for (p in added) unlink(file.path(sb$root, p))
  if (length(added)) {
    ag_git(c("-C", sb$root, "--literal-pathspecs", "rm", "--cached", "--quiet", "--ignore-unmatch", "--", added),
           git_dir = sb$base_dir, work_tree = sb$root)
  }
  invisible(sb)
}

#' Make the workspace as it stands the base: a commit on top of the base
#' commit, so diff(), changed() and reset() are taken against it from now on.
#' A run uses it for changes it makes before the model starts.
#' @noRd
sandbox_rebase <- function(sb, message = "rebase") {
  ag_git(c("add", "-A"), git_dir = sb$base_dir, work_tree = sb$root)
  ag_git(c("commit", "--quiet", "--no-verify", "--allow-empty", "-m", message),
         git_dir = sb$base_dir, work_tree = sb$root)
  invisible(sb)
}

#' Put the workspace back to the base commit, then apply `patch` (a diff from
#' sandbox_diff()), so a resumed run starts where the last one stopped.
#' @noRd
sandbox_reset <- function(sb, patch = "") {
  ag_git(c("reset", "--quiet", "--hard", "HEAD"), git_dir = sb$base_dir, work_tree = sb$root)
  ag_git(c("clean", "-q", "-f", "-d"), git_dir = sb$base_dir, work_tree = sb$root)
  if (ag_is_string(patch)) {
    f <- tempfile("ag-patch-", fileext = ".diff")
    on.exit(unlink(f), add = TRUE)
    writeBin(charToRaw(enc2utf8(patch)), f)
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
#' group and exits 124, which the core reads as a timeout, and when the
#' command ends it kills what the command left running in the background.
#' R's own timeout, a few seconds later, is the backstop; the group's id is
#' written to a file so R can kill the group then too.
#' @noRd
sandbox_run_local <- function(root) {
  force(root)
  function(argv, timeout = 300, parse = "exit") {
    if (!is.character(argv) || !length(argv) || anyNA(argv)) {
      ag_abort("A command must be a character vector.", "gr_bad_setting")
    }
    perl <- Sys.which("perl")
    pidfile <- tempfile("ag-pgid-")
    on.exit(unlink(pidfile), add = TRUE)
    grouped <- nzchar(perl) && .Platform$OS.type == "unix"
    if (grouped) {
      argv <- c(perl, "-e", .ag_group_wrapper, pidfile, as.character(ceiling(timeout)), argv)
    }
    old <- hr_options(list(command_temp_home = TRUE))
    on.exit(hr_options(old), add = TRUE)
    step <- hr_step_command("exec", argv, parse = parse,
                            timeout = if (grouped) timeout + 5 else timeout, wd = root)
    res <- step(list(), list())$check
    if (grouped && file.exists(pidfile)) {
      pgid <- suppressWarnings(as.integer(readLines(pidfile, warn = FALSE)[1]))
      # tools::pskill() takes no group; the kill program does, as -pgid.
      if (!is.na(pgid) && pgid > 1L && nzchar(Sys.which("kill"))) {
        suppressWarnings(system2("kill", c("-KILL", "--", paste0("-", pgid)),
                                 stdout = FALSE, stderr = FALSE))
      }
    }
    res
  }
}

#' The perl wrapper of sandbox_run_local(): arguments are the pid file, the
#' seconds allowed, then the command.
#' @noRd
.ag_group_wrapper <- paste(
  "my $pf = shift; my $t = shift;",
  "my $pid = fork(); die 'fork failed' unless defined $pid;",
  "if ($pid == 0) { setpgrp(0, 0); exec @ARGV or exit 127; }",
  "setpgrp($pid, $pid);",
  "if (open(my $f, '>', $pf)) { print $f $pid; close $f; }",
  "local $SIG{ALRM} = sub { kill 'KILL', -$pid; waitpid($pid, 0); exit 124; };",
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
#' `system.file("agent-sandbox", package = "harnessr")`: R with testthat,
#' and digest, httr and jsonlite for tasks mined from packages that import
#' them. Building it downloads the base image (about 1 GB) the first time,
#' so run it once, yourself, when you are ready to; run it again after the
#' Dockerfile changes.
#'
#' @param name The image's name.
#' @param docker The docker program.
#' @return `name`, invisibly.
#' @seealso [ag_sandbox()]
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' ag_sandbox_image()
#' }
ag_sandbox_image <- function(name = ag_image_default(), docker = "docker") {
  ctx <- system.file("agent-sandbox", package = "harnessr")
  if (!nzchar(ctx)) ag_abort("The package has no agent-sandbox folder.", "ag_sandbox_error")
  sandbox_container_preflight(docker)
  status <- system2(docker, c("build", "-t", shQuote(name), shQuote(ctx)))
  if (!identical(as.integer(status), 0L)) {
    ag_abort(sprintf("docker build failed with status %s.", status), "ag_sandbox_error")
  }
  invisible(name)
}

#' Check that docker answers. An error of class ag_no_container otherwise.
#' @noRd
sandbox_container_preflight <- function(docker = "docker") {
  bin <- Sys.which(docker)
  if (!nzchar(bin)) {
    ag_abort("docker is not installed, so the container sandbox cannot run.", "ag_no_container")
  }
  out <- suppressWarnings(system2(bin, c("info", "--format", "{{.ServerVersion}}"),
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
  out <- suppressWarnings(system2(Sys.which(docker),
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
  out <- suppressWarnings(system2(Sys.which(docker), c("image", "inspect", shQuote(image)),
                                  stdout = FALSE, stderr = FALSE))
  identical(as.integer(out), 0L)
}

#' The arguments of `docker run` for one command: no network, a read-only
#' root, the workspace the only writable mount, /tmp in memory, a memory
#' limit, no host variables, and the run user's ids so files stay yours.
#' @noRd
sandbox_container_argv <- function(docker, image, root, memory, argv, name = NULL,
                                   host = NULL, cpus = NULL) {
  uid <- suppressWarnings(system2("id", "-u", stdout = TRUE))
  gid <- suppressWarnings(system2("id", "-g", stdout = TRUE))
  # A named container is kept after it stops, so the runner can ask whether
  # memory ran out, and removed by name then; one with no name goes at once.
  c(docker, if (!is.null(host)) c("-H", host), "run",
    if (!is.null(name)) c("--name", name) else "--rm",
    "--network", "none", "--read-only",
    "--tmpfs", "/tmp:rw,size=512m", "--memory", memory, "--pids-limit", "256",
    if (!is.null(cpus)) c("--cpus", format(cpus, scientific = FALSE)),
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
    dir <- tempfile("ag-sandbox-", tmpdir = normalizePath(cache, winslash = "/"))
  }
  host <- sandbox_container_host(docker)
  prep <- sandbox_copy_prepare(repo, ref, dir)
  local <- sandbox_run_local(prep$root)
  runner <- function(argv, timeout = 300, parse = "exit", sync = character(0)) {
    # Killing the docker client does not stop its container, so each command
    # runs under a name and the container is removed by name afterwards.
    cname <- paste0("harnessr-", basename(prep$dir), "-",
                    paste(sample(c(letters, 0:9), 8, TRUE), collapse = ""))
    on.exit(suppressWarnings(system2(bin, c(if (!is.null(host)) c("-H", host), "rm", "-f", cname),
                                     stdout = FALSE, stderr = FALSE)), add = TRUE)
    if (measure) argv <- sandbox_container_measure(argv)
    argv <- sandbox_container_sync(argv, sync)
    res <- local(sandbox_container_argv(bin, image, prep$root, memory, argv, cname, host, cpus),
                 timeout, parse)
    sandbox_container_after(res, bin, host, cname, memory)
  }
  sb <- sandbox_object(prep, "container", TRUE, runner)
  sb$aliases <- c(sb$aliases, "/work")
  sb$resources <- c(list(memory = memory, cpus = cpus %ag||% NA_real_, image = image,
                         image_id = sandbox_container_image_id(bin, image, host)),
                    sandbox_container_host_size(bin, host))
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
      system2(bin, c(if (!is.null(host)) c("-H", host), "inspect", "-f",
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
    system2(bin, c(if (!is.null(host)) c("-H", host), "image", "inspect", "--format",
                   shQuote("{{.Id}}"), shQuote(image)), stdout = TRUE, stderr = FALSE),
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
    system2(bin, c(if (!is.null(host)) c("-H", host), "info", "--format",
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
  checks <- vapply(names(sync), function(p) {
    q <- shQuote(p, type = "sh")
    if (nzchar(sync[[p]])) {
      sprintf("[ \"$( (md5sum < %s) 2>/dev/null | cut -c1-32)\" = %s ] || ok=0", q, sync[[p]])
    } else {
      sprintf("[ ! -e %s ] || ok=0", q)
    }
  }, character(1))
  wait <- paste0("i=0; while [ $i -lt 200 ]; do ok=1; ", paste(checks, collapse = "; "),
                 "; [ $ok = 1 ] && break; i=$((i+1)); sleep 0.1; done; ",
                 "[ $ok = 1 ] || echo 'harnessr: some workspace files may be out of date in ",
                 "the container.' >&2; exec \"$@\"")
  c("sh", "-c", wait, "sh", argv)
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

#' Make a small git repository from a named list of file contents, with one
#' commit. For checks, tests and examples.
#' @noRd
ag_toy_repo <- function(files, dir = tempfile("ag-toy-")) {
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  for (f in names(files)) {
    p <- file.path(dir, f)
    dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    writeBin(charToRaw(enc2utf8(files[[f]])), p)
  }
  ag_git(c("-C", dir, "init", "--quiet"))
  ag_git(c("-C", dir, "add", "-A"))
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
