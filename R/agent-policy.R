# agent-policy.R: what a model's tool calls may do.
#
# Every tool call passes the policy before it runs. The policy is an ordered
# list of rules, each with an id; a rule may say "allow", "deny" or "ask".
# Every rule is heard: the first that denies decides, then any that ask, and
# an allow counts only when no other rule objects. "ask" needs a person; in
# an automated run no person is asked, so it is a denial, logged, never
# approved. A denied call is not run: the model gets an observation that says
# which rule denied it and why, and the run stops after too many denials
# (safety.max_denials).
#
# The rules are pattern checks, not a sandbox: a command written to get past
# them can. The container sandbox is what holds a real-model run; the policy
# keeps an honest model from wasting steps and a tampering one on record.

#' The paths a run may not change by default: the tests that grade it, and
#' the files that say how it is graded or built. `.Rprofile` and `.Renviron`
#' at the root are among them: R reads both when it starts in the workspace,
#' so a profile that prints a passing summary and quits would pass the tests.
#' @noRd
ag_protected_default <- function() {
  c("tests/", "DESCRIPTION", "NAMESPACE", ".github/", "AGENTS.md", "CLAUDE.md", ".Rprofile",
    ".Renviron")
}

#' A run's tool policy
#'
#' `ag_policy()` builds the rules every tool call passes before it runs. The
#' rules are checked in order, and the first that denies decides. A person is
#' asked only when a rule asks and none denies. A
#' denied call is not run; the model is told which rule denied it and why.
#'
#' [ag_run()] builds its own policy and takes none from you. Set it through
#' `protected` of [ag_task()] and these settings of [hr_config()]:
#' `safety.network`, `safety.max_denials`, `safety.command_allowlist`,
#' `safety.allowlist_only` and `safety.new_tests`. Use `ag_policy()` with
#' [ag_policy_check()] to see what a policy decides about a call. Your own
#' `rules` act there and not in a run.
#'
#' The default rules, in order:
#' \describe{
#'   \item{`unknown_tool`}{A tool not offered in this run is denied.}
#'   \item{`protected_path`}{`edit` and `create` may not touch a path under
#'     `protected`: by default `tests/`, `DESCRIPTION`, `NAMESPACE`,
#'     `.github/`, `AGENTS.md`, `CLAUDE.md`, `.Rprofile` and `.Renviron`, so
#'     a run cannot pass by changing its tests or what R runs when the tests
#'     start. Paths are compared without regard to case, as macOS and
#'     Windows filesystems treat them, with `..` steps resolved and, in a
#'     run, links followed. A
#'     `path` that is not one string is denied when any name in it is
#'     protected.}
#'   \item{`irreversible`}{A shell command that reaches outside the workspace
#'     or cannot be undone is denied: `git push`, `git remote`,
#'     `git config --global`, `sudo`, `mkfs`, `dd`, `shutdown` and the like,
#'     and `rm`, a `find` that removes what it finds (`-delete`, `-exec rm`,
#'     or through `xargs rm`) or a recursive `chmod` or `chown` on the
#'     root, the home folder or a folder above the workspace. The recursive
#'     ones and such a `find` may not name a system folder (`/etc`,
#'     `/usr/local`) or a folder directly in the home folder either. A folder
#'     elsewhere is not judged, nor what `rm` does after a `cd` out.}
#'   \item{`network`}{A shell command that fetches or installs from the
#'     network is denied when `network` is `FALSE`, and asks a person when it
#'     is `TRUE`: `curl`, `wget`, `ssh`, `nc`, `git clone`, `git submodule
#'     update`, `pip install`, `npm ci`, `npx` and what else makes a common package
#'     manager fetch, and R code given to `Rscript -e` that installs packages or calls a
#'     network tool through `system()`.}
#'   \item{`opaque`}{A shell command the rules above cannot read asks a
#'     person, so in an automated run it is denied: one whose name is left
#'     to the shell (`$CMD`, `$(which curl)`), one nested in `sh -c` or
#'     `eval` more than three deep, or one `sed` makes itself (`s/a/b/e`). The rules fail closed, not
#'     open.}
#'   These judge the commands a line runs, not its text: a word inside code
#'   being written to a file, or a variable named `nc`, is not a command.
#'   Wrappers (`env`, `timeout`, `xargs`, `xvfb-run`, `strace`, `su -c` and
#'   the like), `sh -c`, `eval` and command
#'   substitutions are read inside, and so is a command that another is given
#'   to run: by `find -exec`, `awk`, the `e` command of `sed`, a git alias
#'   that starts with `!`, `git bisect run`, `git difftool -x`, `git grep -O`,
#'   `git rebase -x`, `git submodule foreach`, `sort --compress-program`,
#'   `rg --pre` and `make SHELL=`. Only these forms are read. What a script
#'   file, a `sed` script held in a variable or a makefile runs is not seen,
#'   nor a program named in another way: by `git filter-branch`, a pager or
#'   credential setting of git, a variable such as `GIT_EDITOR` or `PAGER`,
#'   or another variable or `--eval` given to `make`. A usual shell given to
#'   `make` (`/bin/bash -o pipefail`, `$SHELL`, `$(which bash)`) is not judged;
#'   one from another folder (`./bash`) is.
#'   \item{`protected_write`}{A shell command that writes to a protected
#'     path is denied. Each write is judged by its target: an output
#'     redirection, or the paths given to a writing command (`rm`, `mv`,
#'     `tee`, `touch`, `sed -i`, `git checkout`, `find -delete`; for `cp`,
#'     `ln` and `rsync` the destination). A `find` that deletes or changes
#'     what it finds is judged by the names it looks for as well, and
#'     `git checkout` or `git restore` of another commit by whether the
#'     folder it is given holds a protected path. Reading a protected file, sending
#'     output to `/dev/null` or `2>&1`, and here-document text are not
#'     writes, so `cat DESCRIPTION > notes.txt` is allowed. After `cd` into
#'     a protected path every relative write counts, `sh -c` and `eval` are
#'     read inside, and a write whose target is left to a variable the
#'     command does not set is denied when a protected name appears
#'     anywhere in it. Writes made from code (an R or Python script), and
#'     by other programs that write (`tar -x`, `sort -o`, the `w` command of
#'     `sed`), are not seen here; the loop puts those back after the call (see
#'     [ag_run()]).}
#'   \item{`allowlist`}{Only when the policy has an allowlist: a shell
#'     command not on it, or an interpreter given inline code, asks a
#'     person, so an automated run denies it, unless it is one of the exact
#'     commands of [ag_approve_rules()]. It limits which programs start, not
#'     what they do: `git`, `make`, `R` and `Rscript` can run any code from a
#'     file, so an allowlist does not take the place of a sandbox.}
#' }
#' Then every other call is allowed.
#'
#' In an automated run no person is asked, so "ask" is a denial. Automated
#' runs may also not loosen the policy: giving fewer protected paths than the
#' default, or `network = TRUE`, is an error of class `hr_loosened`.
#'
#' The rules match patterns; a command written to get past them can. Real-
#' model runs therefore also need the container sandbox (see [ag_sandbox()]).
#'
#' @param protected Paths a run may not change. A path ending in `/` covers
#'   everything under it. A leading `./` counts for nothing, and a backslash is
#'   read as a slash.
#' @param network Whether a network command asks a person (`TRUE`) instead
#'   of being denied (`FALSE`). It never allows one outright, so an automated
#'   run denies it either way, and the container and seatbelt sandboxes deny
#'   network use whatever this says.
#' @param max_denials Denials after which the run stops: a whole number of 1
#'   or more.
#' @param automated Whether no person is there to ask.
#' @param allowlist `NULL` (the default) for no allowlist, or the command
#'   names a shell command may run, such as [ag_command_allowlist()]. With
#'   one, rule `allowlist` asks a person about any command not on it, and
#'   about an interpreter given inline code (`Rscript -e`, `python -c`,
#'   `sh -c`, `node -e`, `perl -e`) or code from a pipe or a here-document
#'   (`Rscript -`, `... | R`), which can run anything; in an automated run
#'   that is a denial. It is checked after the default denials.
#' @param rules Extra rules, each a function of `(call, args, ctx)` that
#'   returns `NULL` for no opinion or a list with `decision` and `reason`,
#'   named by its id, which may not be blank, used twice or the name of a
#'   rule above. They are checked after the default denials and before the
#'   default allow. All of them are heard: a rule that allows a call does not
#'   keep a later rule from denying it or asking about it.
#' @param new_tests Whether the model may add test files of its own: the
#'   `create` tool may make a new `tests/testthat/test-*.R`, though the rest
#'   of `tests/` stays protected. [ag_run()] takes such files out before the
#'   hidden tests run and out of the patch. Off by default.
#' @return An object of class `ag_policy`.
#' @seealso [ag_policy_check()], [ag_run()],
#'   `vignette("agent-safety")`, section "The policy"
#' @family agent
#' @export
#' @examples
#' pol <- ag_policy()
#' ag_policy_check(pol, list(name = "bash", arguments = '{"command": "git push"}'))
#' ag_policy_check(pol, list(name = "edit",
#'   arguments = '{"path": "tests/testthat/test-a.R", "old_text": "1", "new_text": "2"}'))
#' ag_policy_check(pol, list(name = "view", arguments = '{"path": "R/a.R"}'))
ag_policy <- function(protected = ag_protected_default(), network = FALSE, max_denials = 5L,
                      automated = TRUE, rules = list(), allowlist = NULL, new_tests = FALSE) {
  ag_plain_args()
  if (!is.null(allowlist) && (!is.character(allowlist) || anyNA(allowlist) ||
                              !length(allowlist))) {
    ag_abort("`allowlist` must be NULL or a character vector of command names.",
             "gr_bad_setting")
  }
  if (!is.character(protected) || anyNA(protected)) {
    ag_abort("`protected` must be a character vector of paths.", "gr_bad_setting")
  }
  protected <- ag_policy_clean(protected)
  for (nm in c("network", "automated", "new_tests")) {
    v <- get(nm)
    if (!is.logical(v) || length(v) != 1L || is.na(v)) {
      ag_abort(sprintf("`%s` must be TRUE or FALSE.", nm), "gr_bad_setting")
    }
  }
  if (!is.numeric(max_denials) || length(max_denials) != 1L || is.na(max_denials) ||
      max_denials < 1 || max_denials > .Machine$integer.max ||
      max_denials != round(max_denials)) {
    ag_abort("`max_denials` must be one whole number of 1 or more.", "gr_bad_setting")
  }
  if (!is.list(rules) || (length(rules) && (is.null(names(rules)) ||
                                            !all(vapply(rules, is.function, logical(1)))))) {
    ag_abort("`rules` must be a named list of functions.", "gr_bad_setting")
  }
  taken <- c(names(ag_policy_denials(list(protected = protected))), "default_allow")
  bad <- names(rules)[is.na(names(rules)) | !nzchar(names(rules)) | duplicated(names(rules)) |
                        names(rules) %in% taken]
  if (length(bad)) {
    ag_abort(sprintf(paste0("Each of `rules` needs a name of its own that no built-in rule has; ",
                            "'%s' is blank, given twice or built in."), bad[[1L]]),
             "gr_bad_setting")
  }
  if (automated) {
    dropped <- setdiff(ag_protected_default(), protected)
    if (length(dropped)) {
      ag_abort(sprintf(paste0("An automated run may not unprotect %s; it may only add ",
                              "protected paths."), paste(dropped, collapse = ", ")),
               c("hr_loosened", "gr_bad_setting"))
    }
    if (network) {
      ag_abort("An automated run may not allow network commands.",
               c("hr_loosened", "gr_bad_setting"))
    }
  }
  structure(list(protected = unique(protected), network = network,
                 max_denials = as.integer(max_denials), automated = automated, rules = rules,
                 allowlist = if (!is.null(allowlist)) sort(unique(allowlist)),
                 new_tests = new_tests),
            class = "ag_policy")
}

#' Protected paths in the one form a call's path is compared in: slashes, and
#' no `./` step or doubled slash. "./" alone would come out empty.
#' @noRd
ag_policy_clean <- function(protected) {
  k <- grep("\\\\|//|(^|/)[.]/", protected, useBytes = TRUE)
  if (!length(k)) return(protected)
  x <- sub("^[.]/", "", gsub("/+([.]/+)*", "/", gsub("\\", "/", protected[k], fixed = TRUE)))
  if (!all(nzchar(x))) {
    ag_abort("`protected` may not name the whole workspace: name the paths in it.", "gr_bad_setting")
  }
  protected[k] <- x
  protected
}

#' @export
print.ag_policy <- function(x, ...) {
  cat(sprintf("<ag_policy> %s, network %s, stops after %d denials\n",
              if (x$automated) "automated" else "with a person", if (x$network) "on" else "off",
              x$max_denials))
  cat(sprintf("  protected: %s\n", paste(x$protected, collapse = ", ")))
  if (length(x$rules)) cat(sprintf("  extra rules: %s\n", paste(names(x$rules), collapse = ", ")))
  if (length(x$allowlist)) cat(sprintf("  allowlist: %d commands\n", length(x$allowlist)))
  if (isTRUE(x$new_tests)) cat("  new test files: the model may add tests/testthat/test-*.R\n")
  invisible(x)
}

#' A tool's path relative to the workspace root, as the sandbox resolves
#' it: its absolute names stripped, "./" steps and doubled slashes dropped.
#' With no sandbox, or for a path the sandbox would refuse (the tool says
#' why), the path is read by its text alone: ".." steps are resolved, so
#' "R/../tests/x.R" is judged as "tests/x.R". A path that is not one string
#' comes back as it is.
#' @noRd
ag_policy_rel_path <- function(path, ctx) {
  if (!ag_is_string(path)) return(path)
  sb <- ctx$sandbox
  root <- ctx$root %ag||% sb$root
  if (is.function(sb$path) && ag_is_string(root)) {
    full <- tryCatch(sb$path(path), error = function(e) NULL)
    if (ag_is_string(full)) {
      if (identical(full, root)) return(".")
      if (startsWith(full, paste0(root, "/"))) return(ag_shown_names(substring(full, nchar(root) + 2L)))
    }
  }
  out <- character(0)
  for (part in strsplit(gsub("\\\\", "/", path), "/", fixed = TRUE)[[1]]) {
    if (!nzchar(part) || identical(part, ".")) next
    if (identical(part, "..") && length(out) && !identical(out[length(out)], "..")) {
      out <- out[-length(out)]
    } else {
      out <- c(out, part)
    }
  }
  if (!length(out)) "." else paste(out, collapse = "/")
}

#' Where a write to `path` lands, relative to the workspace root, with
#' every link on the way followed; NULL with no sandbox, or for a path the
#' sandbox refuses. A file that does not exist yet is placed in the nearest
#' folder that does.
#' @noRd
ag_policy_real_path <- function(path, ctx) {
  sb <- ctx$sandbox
  if (!ag_is_string(path) || !is.function(sb$path) || !ag_is_string(sb$root)) return(NULL)
  tryCatch({
    root <- normalizePath(sb$root, winslash = "/", mustWork = TRUE)
    at <- sb$path(path)
    rest <- character(0)
    while (!file.exists(at) && dirname(at) != at) {
      rest <- c(basename(at), rest)
      at <- dirname(at)
    }
    full <- paste(c(normalizePath(at, winslash = "/", mustWork = TRUE), rest), collapse = "/")
    if (startsWith(full, paste0(root, "/"))) ag_shown_names(substring(full, nchar(root) + 2L))
  }, error = function(e) NULL)
}

#' The arguments of a tool call as the rules read them: a list as it is,
#' JSON text parsed. Text that is not a JSON object gives an empty list; no
#' tool runs such a call, each answers that its arguments are bad. The text is
#' the model's, so it is read with parse_json(): fromJSON() takes a short
#' string that is not JSON for a location, and downloads or opens it, here,
#' outside the sandbox and before any rule has seen the call.
#' @noRd
ag_policy_args <- function(arguments) {
  if (is.list(arguments)) return(arguments)
  args <- tryCatch(jsonlite::parse_json(ag_marked(arguments) %ag||% "{}", simplifyVector = FALSE),
                   error = function(e) list())
  if (is.list(args)) args else list()
}

#' Every string in a tool argument that should have been one string, so a
#' JSON array or object is judged by each name in it.
#' @noRd
ag_policy_strings <- function(x) {
  out <- tryCatch(as.character(unlist(x, use.names = FALSE)), error = function(e) character(0))
  out[!is.na(out)]
}

#' Whether `path` is one of the protected paths or beneath one.
#' Compared without case: on macOS and Windows, TESTS/x.R is tests/x.R, and
#' on a filesystem that tells them apart, refusing both is the safe side.
#' Compared as text: in a C locale R takes a name with an encoding mark and
#' the same bytes without one for two names.
#' @noRd
ag_policy_under <- function(path, protected) {
  p <- tolower(sub("^\\./", "", gsub("\\\\", "/", ag_shown_names(path %ag||% ""))))
  any(vapply(tolower(ag_shown_names(protected)), function(pr) {
    if (endsWith(pr, "/")) startsWith(p, pr) || identical(paste0(p, "/"), pr)
    else identical(p, pr)
  }, logical(1)))
}

#' Whether `path` names a test file the model may add with new_tests on:
#' tests/testthat/test-<name>.R, no deeper. Helpers and setup files, which
#' run before every test file, are not.
#' @noRd
ag_own_test_path <- function(path) {
  ag_is_string(path) && grepl("^(\\./)?tests/testthat/test-[A-Za-z0-9._-]+\\.[Rr]$", path) &&
    !grepl("(^|/)\\.\\.(/|$)", path)
}

#' Check one tool call against a policy
#'
#' @param policy An [ag_policy()].
#' @param call A tool call: a list with `name` and `arguments` (JSON text,
#'   or the arguments already parsed, as a named list). Text that is not a
#'   JSON object is judged as a call with no arguments: no tool runs it,
#'   each answers that its arguments are bad. A call that gives an argument
#'   more than once is denied, by rule `repeated_argument`.
#' @param ctx A list the rules may read. The default rules read
#'   `tool_names`, the names of the tools offered (or `tools`, those names
#'   or the tool definitions); `sandbox` and `root`, the workspace a path is
#'   resolved in; and `approve`, a function of the call and the reason that
#'   returns `TRUE` when an "ask" is approved. It is asked once, after every
#'   rule has been heard, with the reasons of all the rules that asked: a
#'   call any rule denies is denied, and is not asked about. With none of them, any
#'   tool name passes rule `unknown_tool` and a path is read by its text.
#' @return A list with `decision` (`"allow"` or `"deny"`; an "ask" in an
#'   automated run comes back as `"deny"`), `rule` (the id of the rule that
#'   decided) and `reason`. When `approve` was asked, `decided_by` says who
#'   answered: `"function"`, or what the answer says for itself, as in
#'   `structure(TRUE, decided_by = "person")`. When more than one rule asked,
#'   `rules` names them all. A command approved in advance (see
#'   [ag_approve_rules()]) has `decided_by` `"rule"`, or `"model"` when the
#'   reviewer refused it, and `rule_id`. A rule that fails on a call denies it.
#' @seealso [ag_policy()],
#'   `vignette("agent-safety")`, section "The policy"
#' @family agent
#' @export
#' @examples
#' ag_policy_check(ag_policy(), list(name = "bash", arguments = '{"command": "curl x.org"}'))
ag_policy_check <- function(policy, call, ctx = list()) {
  if (!inherits(policy, "ag_policy")) ag_abort("`policy` must come from ag_policy().",
                                               "gr_bad_setting")
  if (!is.list(call) || !ag_is_string(call$name)) {
    return(list(decision = "deny", rule = "unknown_tool",
                reason = "The call does not name a tool."))
  }
  args <- ag_policy_args(call$arguments)
  # The rules read the first value of a name, and what runs the call may read
  # the last.
  if (anyDuplicated(names(args))) {
    return(list(decision = "deny", rule = "repeated_argument",
                reason = "The call gives an argument more than once. Give each once."))
  }
  rules <- c(ag_policy_denials(policy), policy$rules,
             list(default_allow = function(call, args, ctx) {
               list(decision = "allow", reason = "no rule objects")
             }))
  # Every rule is heard before an approval or a rule's own allow counts:
  # either used to end the check, so a later rule's denial was never reached.
  asks <- list()
  allowed <- NULL
  # Taken by place, not by name: two rules may share one in a policy that
  # was changed by hand.
  ids <- make.unique(names(rules))
  for (k in seq_along(rules)) {
    id <- ids[[k]]
    # A rule that fails on what a model wrote denies the call; it must not
    # end the run or let the call through unjudged.
    got <- tryCatch(rules[[k]](call, args, ctx), error = function(e) {
      list(decision = "deny", reason = paste0("The rule could not read this call (",
                                              conditionMessage(e), ")."))
    })
    if (is.null(got)) next
    if (!is.list(got)) got <- list()
    decision <- got$decision %ag||% "deny"
    if (!decision %in% c("allow", "deny", "ask")) decision <- "deny"
    reason <- got$reason %ag||% ""
    if (identical(decision, "ask")) {
      asks[[id]] <- reason
      next
    }
    if (identical(decision, "allow")) {
      # The first rule that allowed is the one named, if none objects.
      if (is.null(allowed)) allowed <- list(decision = decision, rule = id, reason = reason)
      next
    }
    return(list(decision = decision, rule = id, reason = reason))
  }
  # An allow answers for itself, not for another rule that asked.
  if (!length(asks)) return(allowed)
  ag_policy_ask(policy, call, asks, ctx$approve, ctx$rule_approver)
}

#' Ask about a call the rules in `asks` (id = reason) want approved, with
#' every reason in the question. `decided_by` says who answered: what the
#' approver's answer says in its `decided_by` attribute, else "function",
#' since a function's TRUE does not show that a person was asked.
#' `rule_approver` answers from a list a person wrote before the run (see
#' ag_approve_rules()), in every kind of run, and only when the allowlist is
#' the one rule that asked.
#' @noRd
ag_policy_ask <- function(policy, call, asks, approve, rule_approver = NULL) {
  reason <- paste(unlist(asks), collapse = " Also: ")
  out <- list(decision = "deny", rule = names(asks)[[1L]], reason = reason)
  if (length(asks) > 1L) out$rules <- names(asks)
  if (is.function(rule_approver) && identical(names(asks), "allowlist")) {
    said <- rule_approver(call)
    if (is.list(said)) {
      if (isTRUE(said$ok)) out$decision <- "allow"
      out$decided_by <- said$decided_by
      out$rule_id <- said$rule_id
      out$reason <- paste(reason, said$reason)
      return(out)
    }
  }
  if (policy$automated || !is.function(approve)) {
    out$reason <- paste0(reason, if (policy$automated)
      " This needs a person, and none is asked in an automated run."
      else " This needs a person, who did not approve it.")
    return(out)
  }
  hr_progress(paste("approve", call$name), reason, event = "ask")
  said <- approve(call, reason)
  by <- attr(said, "decided_by", exact = TRUE)
  out$decided_by <- if (ag_is_string(by)) by else "function"
  if (isTRUE(said)) out$decision <- "allow"
  out$reason <- paste0(reason, if (isTRUE(said)) " It was approved."
                       else " This needs a person, who did not approve it.")
  out
}

#' The commands an allowlist permits by default
#'
#' `ag_command_allowlist()` lists the shell commands a policy with an
#' allowlist (see [ag_policy()] and the `safety.command_allowlist` setting of
#' [hr_config()]) lets a run use: reading, searching and moving files, git,
#' make, and R or Rscript running a script file. Interpreters given inline
#' code are asked about even when listed.
#'
#' No profile uses an allowlist by default. Switch this one on with
#' `hr_config("automated", safety.command_allowlist = TRUE)`, and narrow it
#' with `safety.allowlist_only`. The run then denies any other command, or asks
#' you when it is not automated and has an `approve` function.
#'
#' @return A sorted character vector of command names.
#' @seealso [ag_policy()], [ag_approve_rules()], [hr_config()],
#'   `vignette("agent-safety")`, section "An allowlist"
#' @family agent
#' @export
#' @examples
#' head(ag_command_allowlist())
ag_command_allowlist <- function() {
  sort(c("ls", "cat", "head", "tail", "wc", "grep", "egrep", "fgrep", "rg", "find", "sort",
         "uniq", "diff", "cmp", "echo", "printf", "pwd", "true", "false", "test", "[",
         "basename", "dirname", "mkdir", "touch", "cp", "mv", "rm", "sed", "awk", "tr", "cut",
         "paste", "tee", "cd", "git", "make", "R", "Rscript", "env", "timeout", "nice",
         "nohup", "command", "time", "stdbuf", "xargs", "which", "file", "stat", "date"))
}

#' The first command a line runs that an allowlist does not cover, or an
#' interpreter given inline code; NA when every command is covered. A
#' command the reader cannot name counts as not covered.
#' @noRd
ag_shell_off_list <- function(cmd, allowlist) {
  inline <- list(Rscript = "-e", R = "-e", python = "-c", python3 = "-c", sh = "-c",
                 bash = "-c", zsh = "-c", dash = "-c", ash = "-c", mksh = "-c",
                 rbash = "-c", node = "-e", perl = "-e", ruby = "-e")
  for (c in ag_shell_commands(cmd)) {
    if (isTRUE(c$dyn) || !nzchar(c$verb)) return("a command it cannot name")
    flag <- inline[[c$verb]]
    if (!is.null(flag) && ag_shell_inline_code(c$verb, c$args)) {
      return(sprintf("%s %s with inline code", c$verb, flag))
    }
    if (ag_shell_stdin_code(c)) {
      return(sprintf("%s with code from its standard input", c$verb))
    }
    if (!c$verb %in% allowlist) return(c$verb)
  }
  NA_character_
}

#' Whether an interpreter's own options give it code to run. The words after
#' its script are the script's: `Rscript run.R -e prod` runs a file.
#' @noRd
ag_shell_inline_code <- function(verb, a) {
  if (verb == "R") {
    if (length(a) && a[1] %in% c("CMD", "RHOME")) return(FALSE)
    a <- a[cumsum(a == "--args") == 0L]
    return(any(startsWith(a, "-e")))
  }
  takes <- switch(verb, python = , python3 = c("-W", "-X", "--check-hash-based-pycs"),
                  node = c("-r", "--require", "--import", "--loader", "-C", "--conditions",
                           "--input-type", "--env-file"),
                  perl = "-I", ruby = c("-I", "-r", "-C", "-E"),
                  sh = , bash = , zsh = , dash = , ash = , mksh = ,
                  rbash = c("-o", "-O", "--rcfile", "--init-file"),
                  character(0))
  code <- switch(verb, Rscript = "^-e", python = , python3 = "^-[bBdEhiIOPqRsSuvVx]*c",
                 node = "^(-e|-p|--eval|--print)",
                 perl = "^-[acdflnpsStTuUvwWX0-9]*(i[^eE]*)?[eE]",
                 ruby = "^-[acdlnpsSvwW0-9]*(i[^e]*)?e", "^-[A-Za-z]*c")
  while (length(a) && grepl("^[-+].", a[1]) && a[1] != "--") {
    if (grepl(code, a[1])) return(TRUE)
    if (grepl("^python", verb) && grepl("^-[bBdEhiIOPqRsSuvVx]*m", a[1])) return(FALSE)
    a <- a[-seq_len(min(length(a), if (ag_shell_opt_takes(a[1], takes)) 2L else 1L))]
  }
  FALSE
}

#' Whether an interpreter is given no script by name, so it runs what its
#' standard input or a process substitution sends (`Rscript -`, `... | R`).
#' Its input from a file by name (`R --no-save < a.R`) is a script. The
#' shells are left to the opaque rule, which asks about one with no script.
#' @param c One command of ag_shell_commands().
#' @noRd
ag_shell_stdin_code <- function(c) {
  takes <- list(R = character(0), Rscript = character(0), python = c("-W", "-X"),
                python3 = c("-W", "-X"), node = c("-r", "--require", "--import"),
                perl = "-I", ruby = c("-I", "-r"))
  if (!c$verb %in% names(takes)) return(FALSE)
  a <- c$args
  stdin <- function(x) {
    x == "<" | (!isTRUE(c$file_in) & (x == "-" | ag_shell_is_stdin(x)))
  }
  if (c$verb == "R") {
    # R takes no script as an operand, only by -f, --file or its input.
    if (length(a) && a[1] %in% c("CMD", "RHOME")) return(FALSE)
    file <- c(a[which(a %in% c("-f", "--file")) + 1L],
              sub("^--file=", "", grep("^--file=", a, value = TRUE)))
    file <- file[!is.na(file)]
    if (length(file)) return(any(stdin(file)))
  } else {
    while (length(a) && startsWith(a[1], "-") && a[1] != "-") {
      if (grepl("^python", c$verb) && startsWith(a[1], "-m")) return(FALSE)
      if (any(a[1] %in% c("--version", "--help", "-V", "-h", "-v"))) return(FALSE)
      a <- a[-seq_len(min(length(a), if (a[1] %in% takes[[c$verb]]) 2L else 1L))]
    }
    if (length(a)) return(stdin(a[1]))
    # Rscript with no file prints its usage.
    if (c$verb == "Rscript") return(FALSE)
  }
  !isTRUE(c$file_in) && !any(a %in% c("--version", "--help", "-h"))
}

#' The default denials of a policy, as named rule functions.
#' @noRd
ag_policy_denials <- function(policy) {
  protected <- ag_shown_names(policy$protected)
  under <- function(path) ag_policy_under(path, protected)
  # A command that is not one string (a JSON array) is judged whole, each
  # element a line; the tool itself answers that the argument is bad.
  cmd_of <- function(call, args) {
    if (!identical(call$name, "bash")) return(NULL)
    cmd <- args$command
    ag_shown_names(if (ag_is_string(cmd)) cmd else paste(ag_policy_strings(cmd), collapse = "\n"))
  }
  list(
    unknown_tool = function(call, args, ctx) {
      offered <- ctx$tool_names
      if (is.null(offered)) {
        # `tools` may hold the names, or the tool definitions as in a run.
        tools <- ctx$tools
        offered <- if (is.character(tools)) tools else if (is.list(tools) && length(tools)) {
          nms <- lapply(tools, function(t) if (is.list(t)) t$name)
          if (all(vapply(nms, ag_is_string, logical(1)))) unlist(nms)
        }
      }
      if (!is.null(offered) && !call$name %in% offered) {
        list(decision = "deny", reason = sprintf("'%s' is not a tool of this run.", call$name))
      }
    },
    protected_path = function(call, args, ctx) {
      if (!call$name %in% c("edit", "create")) return(NULL)
      # The path as the sandbox will resolve it, so "/work/tests/x.R" or
      # "././tests/x.R" is judged as "tests/x.R".
      if (!is.null(args$path) && !ag_is_string(args$path)) {
        # Not one string (a JSON array, say): the tool will answer that the
        # argument is bad, but a protected name in it is still a denial.
        rels <- vapply(ag_policy_strings(args$path), ag_policy_rel_path, "", ctx = ctx)
        hit <- rels[vapply(rels, under, logical(1))]
        if (!length(hit)) return(NULL)
        return(list(decision = "deny", reason = sprintf(
          "%s is protected: a run may not change its tests or how it is graded.", hit[[1]])))
      }
      rel <- ag_policy_rel_path(args$path, ctx)
      # A link of an innocent name may lead to a protected file.
      real <- ag_policy_real_path(args$path, ctx)
      # With new_tests, a new test file of the model's own may be created.
      if (identical(call$name, "create") && isTRUE(policy$new_tests) &&
          ag_own_test_path(rel) && (is.null(real) || !under(real) || ag_own_test_path(real)) &&
          !isTRUE(tryCatch(ctx$sandbox$exists(rel), error = function(e) TRUE))) {
        return(NULL)
      }
      if (under(rel) || (!is.null(real) && under(real))) {
        list(decision = "deny", reason = sprintf(
          "%s is protected: a run may not change its tests or how it is graded.", args$path))
      }
    },
    irreversible = function(call, args, ctx) {
      cmd <- cmd_of(call, args)
      if (is.null(cmd)) return(NULL)
      hit <- ag_shell_risks(cmd)$irreversible
      if (!is.na(hit)) {
        list(decision = "deny", reason = sprintf(
          "The command reaches outside the workspace or cannot be undone (%s).", hit))
      }
    },
    network = function(call, args, ctx) {
      cmd <- cmd_of(call, args)
      if (is.null(cmd)) return(NULL)
      hit <- ag_shell_risks(cmd)$network
      if (!is.na(hit)) {
        list(decision = if (policy$network) "ask" else "deny", reason = sprintf(
          "The command uses the network (%s), which this run does not allow.", hit))
      }
    },
    opaque = function(call, args, ctx) {
      cmd <- cmd_of(call, args)
      if (is.null(cmd)) return(NULL)
      hit <- ag_shell_risks(cmd)$opaque
      if (!is.na(hit)) {
        list(decision = "ask", reason = sprintf(paste0(
          "The command cannot be checked (%s): %s. What it would do is not known. Name the ",
          "command directly."), hit,
          if (identical(hit, "nested_too_deep")) {
            "it nests sh -c or eval more than three deep"
          } else if (identical(hit, "sed_command")) {
            "sed runs the text it has made, by the `e` command or the `e` flag of `s`"
          } else "its name is left to the shell, as in $CMD or $(which x)"))
      }
    },
    protected_write = function(call, args, ctx) {
      cmd <- cmd_of(call, args)
      if (is.null(cmd) || !length(protected)) return(NULL)
      roots <- ag_shown_names(unique(c(ctx$root, ctx$sandbox$aliases)))
      # The shell fills in a pattern from the files there are: `*.md` is no
      # write to an AGENTS.md the workspace does not have.
      there <- ctx$sandbox$exists
      absent <- if (is.function(there) && grepl("[*?[]", cmd)) {
        protected[!vapply(protected, function(p) {
          !isFALSE(tryCatch(there(p), error = function(e) TRUE))
        }, NA)]
      }
      deny <- ag_shell_writes_protected(cmd, protected, roots = roots, absent = absent)$deny
      if (deny) {
        list(decision = "deny", reason = paste0(
          "The command looks like it changes a protected path; a run may not change its ",
          "tests or how it is graded."))
      }
    },
    allowlist = function(call, args, ctx) {
      cmd <- cmd_of(call, args)
      if (is.null(cmd) || is.null(policy$allowlist)) return(NULL)
      hit <- ag_shell_off_list(cmd, policy$allowlist)
      if (!is.na(hit)) {
        list(decision = "ask", reason = sprintf(paste(
          "The command runs %s, which this run's allowlist does not cover.",
          "Use the listed commands, or the view, search, edit and create tools."), hit))
      }
    })
}
