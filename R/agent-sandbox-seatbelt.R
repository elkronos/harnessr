# agent-sandbox-seatbelt.R: a lighter sandbox for macOS machines without a
# container runtime.
#
# The "seatbelt" sandbox is the copy sandbox with each command run under
# macOS's sandbox-exec: a profile denies every network operation, denies
# writes outside the workspace and the sandbox's own temporary and home
# folders, and denies reading the files that usually hold credentials. It
# does not hide the rest of the machine from reads, and Apple marks
# sandbox-exec as deprecated though it still ships, so it is registered as a
# sandbox that does not isolate: like "copy", ag_run() allows it only with an
# offline client. It is a fallback to choose, never a default.

#' Files under the home folder a seatbelt sandbox denies reading: where
#' credentials are usually kept.
#' @noRd
.ag_seatbelt_deny_read <- c(".Renviron", ".Rprofile", ".netrc", ".git-credentials", ".ssh",
                            ".aws", ".config/gh", ".docker", ".gnupg", ".npmrc", ".pypirc",
                            "Library/Keychains")

#' Quote a path for a seatbelt profile string.
#' @noRd
seatbelt_quote <- function(x) paste0("\"", gsub("([\"\\\\])", "\\\\\\1", x), "\"")

#' The seatbelt profile for a workspace
#'
#' `ag_seatbelt_profile()` writes the profile the `"seatbelt"` sandbox runs
#' each command under: every network operation denied, writes allowed only
#' in `write`, and reads of `deny_read` denied. It returns the profile as
#' text, in the form `sandbox-exec -p` takes.
#'
#' @param write Folders a command may write in.
#' @param deny_read Files and folders a command may not read. By default the
#'   files under your home folder that usually hold credentials, such as
#'   `.Renviron`, `.ssh` and `.aws`.
#' @return The profile, one string.
#' @seealso [ag_sandbox()],
#'   `vignette("agent-safety")`, section "The seatbelt sandbox"
#' @family agent
#' @export
#' @examples
#' cat(ag_seatbelt_profile(tempdir()))
ag_seatbelt_profile <- function(write, deny_read = file.path(path.expand("~"),
                                                            .ag_seatbelt_deny_read)) {
  if (!is.character(write) || !length(write) || anyNA(write) || any(!nzchar(write))) {
    ag_abort("`write` must name at least one folder.", "gr_bad_setting")
  }
  if (!is.character(deny_read) || anyNA(deny_read)) {
    ag_abort("`deny_read` must be a character vector of paths.", "gr_bad_setting")
  }
  real <- function(p) {
    p <- path.expand(p)
    if (file.exists(p)) normalizePath(p, winslash = "/") else p
  }
  w <- vapply(write, real, "")
  d <- vapply(deny_read, real, "")
  paste0(
    "(version 1)\n(allow default)\n(deny network*)\n(deny file-write*)\n",
    "(allow file-write*\n",
    paste0("  (subpath ", seatbelt_quote(unname(w)), ")", collapse = "\n"), "\n",
    "  (literal \"/dev/null\") (literal \"/dev/tty\") (literal \"/dev/dtracehelper\")\n",
    "  (regex #\"^/dev/fd/\"))\n",
    if (length(d)) paste0("(deny file-read*\n",
                          paste0("  (subpath ", seatbelt_quote(unname(d)), ")", collapse = "\n"),
                          ")\n"))
}

#' Whether sandbox-exec can run here.
#' @noRd
seatbelt_available <- function() {
  identical(unname(Sys.info()[["sysname"]]), "Darwin") && nzchar(ag_find_program("sandbox-exec"))
}

#' The "seatbelt" sandbox.
#' @noRd
sandbox_seatbelt <- function(repo, ref = "HEAD", dir = NULL, deny_read = NULL) {
  if (!seatbelt_available()) {
    ag_abort("The seatbelt sandbox needs macOS and its sandbox-exec program.", "ag_sandbox_error")
  }
  prep <- sandbox_copy_prepare(repo, ref, dir)
  tmp <- file.path(prep$dir, "tmp")
  home <- file.path(prep$dir, "home")
  dir.create(tmp)
  dir.create(home)
  profile <- ag_seatbelt_profile(c(prep$root, tmp, home),
                                 deny_read %ag||% file.path(path.expand("~"),
                                                            .ag_seatbelt_deny_read))
  local <- sandbox_run_local(prep$root)
  runner <- function(argv, timeout = 300, parse = "exit") {
    if (!is.character(argv) || !length(argv) || anyNA(argv)) {
      ag_abort("A command must be a character vector.", "gr_bad_setting")
    }
    local(c(ag_find_program("sandbox-exec"), "-p", profile, "/usr/bin/env",
            paste0("HOME=", normalizePath(home)), paste0("TMPDIR=", normalizePath(tmp)),
            paste0("R_USER=", normalizePath(home)), argv), timeout, parse)
  }
  sb <- sandbox_object(prep, "seatbelt", FALSE, runner)
  sb$profile <- profile
  sb
}
