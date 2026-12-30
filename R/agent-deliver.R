# agent-deliver.R: hand a passed run's patch over as a branch.
#
# A new local branch with one commit on the commit the run started from. It
# is made with git's plumbing and an index of its own, so the working tree,
# the index and the branch that is checked out are never touched, and no
# hook, filter or signing program of the repository runs. Nothing is pushed.

#' Run git on the repository with the settings that keep its configuration
#' from running a program, and with `index` as the index when given.
#' @noRd
ag_deliver_git <- function(top, args, index = NULL) {
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  ag_git(c("-C", top, "-c", paste0("core.hooksPath=", null_device), "-c", "core.fsmonitor=false",
           "-c", "commit.gpgSign=false", "-c", "core.splitIndex=false", args),
         index_file = index)
}

#' Make the branch. Returns a list with `branch` and `commit`, or, when it
#' could not be made, NULL with a warning: the patch is in the run folder
#' either way. With `made = TRUE` (a run that was killed near its end is being
#' finished) a branch of that name with the same files on the same commit is
#' the run's own, made before the kill, and is returned as it is.
#' @noRd
ag_deliver_branch <- function(repo, base, patch, run_id, task_id, made = FALSE) {
  patch_file <- tempfile("ag-deliver-", fileext = ".diff")
  index <- tempfile("ag-index-")
  message_file <- tempfile("ag-message-")
  on.exit(unlink(c(patch_file, index, paste0(index, ".lock"), message_file)), add = TRUE)
  writeBin(ag_text_bytes(patch), patch_file)
  # As bytes: git keeps the carriage returns text mode adds on Windows.
  message <- c(sprintf("Apply the patch of run %s", run_id), "",
               sprintf("Task: %s", task_id), sprintf("Started from: %s", base))
  writeBin(charToRaw(paste0(ag_enc2utf8(message), "\n", collapse = "")), message_file)
  branch <- paste0("harnessr/", gsub("^[.-]+|[.]+$", "", gsub("[^A-Za-z0-9._-]+", "-", run_id)))
  branch <- gsub("\\.{2,}", ".", sub("\\.lock$", "-lock", branch))
  tryCatch({
    top <- ag_git(c("-C", repo, "rev-parse", "--show-toplevel"))
    ref <- paste0("refs/heads/", branch)
    ag_deliver_git(top, c("check-ref-format", ref))
    ag_deliver_git(top, c("read-tree", base), index)
    ag_deliver_git(top, c("apply", "--cached", "--whitespace=nowarn", patch_file), index)
    tree <- ag_deliver_git(top, "write-tree", index)
    if (isTRUE(made)) {
      old <- tryCatch(ag_deliver_git(top, c("rev-parse", "--verify", "--quiet", ref)),
                      ag_sandbox_error = function(e) NULL)
      if (!is.null(old)) {
        of <- function(rev) ag_deliver_git(top, c("rev-parse", "--verify", rev))
        if (identical(of(paste0(old, "^{tree}")), tree) &&
            identical(of(paste0(old, "^")), of(paste0(base, "^{commit}")))) {
          return(list(branch = branch, commit = old))
        }
      }
    }
    commit <- ag_deliver_git(top, c("commit-tree", tree, "-p", base, "-F", message_file))
    # An old value of zeros: the update fails when the branch exists.
    ag_deliver_git(top, c("update-ref", ref, commit, strrep("0", nchar(commit))))
    list(branch = branch, commit = commit)
  }, ag_sandbox_error = function(e) {
    warning(sprintf("The branch was not made: %s The patch is in the run folder.",
                    conditionMessage(e)), call. = FALSE)
    NULL
  })
}
