# agent-mine.R: coding tasks mined from an R package's own history.
#
# Toy repositories prove the plumbing; whether a setting helps shows only on
# real work. A commit that changed a little code under R/ together with a
# test is a task: the commit before it is the start, its message is the
# request, and the test it added or changed is the check, kept hidden from
# the model. Mining only reads the repository (git log, git show, git diff).
# ag_task_set_verify() then keeps the tasks whose hidden test fails at the
# start and passes with the commit's own change, so every task kept is one
# the check can actually tell apart.

#' Mine coding tasks from a repository's history
#'
#' Reads the history of an R package's git repository and turns each small
#' commit that changed code under `R/` and a test under `tests/testthat/`
#' into a task specification for [ag_task_set()]:
#' \describe{
#'   \item{start}{The commit's parent (`ref`).}
#'   \item{request}{The commit's message, without pull-request numbers and
#'     trailers, and a sentence saying hidden tests check the change.}
#'   \item{check}{The test files the commit added or changed, and any other
#'     file it changed under `tests/`, given as `hidden` files the model
#'     never sees. The test command installs the package into a temporary
#'     library and runs those test files only.}
#'   \item{solution}{The commit's own change to `R/`, kept for
#'     [ag_task_set_verify()]; the model never sees it.}
#' }
#'
#' A file under `tests/` that the commit changed stays hidden only when the
#' hidden test files can use it: helper and setup files, those tests'
#' snapshots, and files whose name or folder their text names. Any other is
#' left as it was at the start. A commit whose hidden files are not all
#' UTF-8 text (a test fixture in another encoding) is skipped, since a task
#' set is JSON and cannot keep it.
#'
#' A commit is taken when it has one parent, changes 1 to `max_r_files`
#' files under `R/` with at most `max_r_lines` lines added and removed
#' there, and 1 to `max_test_files` test files, and does not change
#' `DESCRIPTION` or `NAMESPACE`, which would ask the model to change
#' protected files. Its other files (documentation, data) stay as they were
#' at the start; [ag_task_set_verify()] drops a task whose check needs them.
#' Newer commits come first. The repository is only read.
#'
#' A commit message was written for people who already knew the change, so
#' the hidden tests may call a function or pass an argument the commit added
#' and the message never names; no model can know such a name. Each task is
#' checked for those with the interface check of [ag_task_set_review()]
#' (code is parsed, never run, and no model is called), and `interface` says
#' what to do with one: `"tag"` (the default) tags it `"unstated_names"`,
#' so [hr_findings()] reports it apart, `"state"` writes the names into its
#' prompt, and `"none"` leaves it.
#'
#' @param repo A folder inside the git repository of an R package.
#' @param name The task set's name.
#' @param max_tasks The most tasks to return.
#' @param max_r_files,max_r_lines,max_test_files The size limits above.
#' @param prefix The start of each task's id; the rest is the commit's
#'   short hash.
#' @param interface What to do with a task whose hidden tests use a name its
#'   prompt never states: `"tag"`, `"state"` or `"none"`, as above.
#' @return An [ag_task_set()] of specifications with `repo = TRUE`, each
#'   with `source` holding the commit and its subject. Run its tasks with
#'   `ag_task_set_tasks(set, repo)`.
#'   When no commit fits, the call stops with an error of class `ag_no_tasks`.
#'   Raise `max_r_files`, `max_r_lines` or `max_test_files`, or use a
#'   repository whose commits change code and its tests together.
#' @seealso [ag_task_set_verify()], [ag_task_set()],
#'   `vignette("experiments")`, section "Task sets"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' # A commit that changes a function and its test becomes a task.
#' writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
#' writeLines("test_that('g doubles', expect_equal(g(2), 4))",
#'            file.path(repo, "tests", "testthat", "test-b.R"))
#' git("add", "-A")
#' git("commit", "--quiet", "--no-verify", "-m", "Add g(), which doubles its argument")
#' ag_mine_tasks(repo, "mine")
ag_mine_tasks <- function(repo, name, max_tasks = 60L, max_r_files = 4L, max_r_lines = 300L,
                          max_test_files = 3L, prefix = "c",
                          interface = c("tag", "state", "none")) {
  ag_plain_args()
  interface <- match.arg(interface)
  if (!ag_is_string(repo) || !dir.exists(repo)) {
    ag_abort("`repo` must be a folder inside a git repository.", "gr_bad_setting")
  }
  top <- ag_git(c("-C", repo, "rev-parse", "--show-toplevel"))
  top <- trimws(top[1])
  sep_f <- "\x1f"
  sep_r <- "\x1e"
  raw <- ag_git(c("-C", top, "log", "--no-merges", "--format=%H%x1f%P%x1f%s%x1f%b%x1e"))
  recs <- strsplit(paste(raw, collapse = "\n"), sep_r, fixed = TRUE)[[1]]
  recs <- trimws(recs, "left")
  recs <- recs[nzchar(trimws(recs))]
  specs <- list()
  for (r in recs) {
    if (length(specs) >= max_tasks) break
    f <- strsplit(r, sep_f, fixed = TRUE)[[1]]
    if (length(f) < 3L) next
    sha <- f[1]
    parents <- strsplit(trimws(f[2]), " ", fixed = TRUE)[[1]]
    if (length(parents) != 1L || !nzchar(parents)) next
    spec <- ag_mine_one(top, sha, parents, f[3], if (length(f) >= 4L) f[4] else "",
                        max_r_files, max_r_lines, max_test_files, prefix)
    if (is.null(spec)) next
    # A commit whose files are not all UTF-8 text cannot go in a task set.
    strs <- unlist(spec, use.names = FALSE)
    strs <- strs[is.character(strs) & !is.na(strs)]
    if (!all(validUTF8(strs))) next
    specs[[length(specs) + 1L]] <- spec
  }
  if (!length(specs)) {
    ag_abort("No commit in the history fits the limits: nothing to mine.", "ag_no_tasks")
  }
  set <- ag_task_set(specs, name)
  if (identical(interface, "none")) return(set)
  ag_task_set_review(set, top, apply = interface)$set
}

#' Check mined tasks against their own solutions
#'
#' For each task of a set from [ag_mine_tasks()], runs its hidden tests
#' twice in a fresh sandbox at the task's start: as it is, where they must
#' fail, and with the commit's own change applied, where they must pass.
#' When they already pass as it is, the second run is skipped (`after` is
#' `"not run"`), since the task is dropped either way. The same holds when
#' the first run says nothing about the code: it timed out, ran out of
#' memory, could not start, or reported no expectations (every test was
#' skipped). Such a run does not show that the tests fail without the
#' change, so the task is dropped; a first run that ended by itself with an
#' error (a test file that does not load without the change, say) counts as
#' failing. A
#' task that passes before (the test checks nothing the change made) or
#' fails after (the test needs more than the change, such as a package the
#' sandbox lacks) cannot tell a good patch from a bad one, and is dropped.
#' No model is called.
#'
#' @param set An [ag_task_set()] from [ag_mine_tasks()].
#' @param repo The repository it was mined from.
#' @param sandbox The sandbox kind: `"container"` (the default) runs the
#'   tests where the agent runs would.
#' @param timeout Seconds each test run may take, at most; `run_timeout`
#'   usually sets a lower limit.
#' @param name The name of the set of kept tasks.
#' @param progress Whether to print one line per task.
#' @param workers Candidates checked at a time, 1 to 4. Above 1 they go to
#'   that many forked R processes (on Unix; elsewhere one at a time), each
#'   with its own sandbox. The kept tasks and the rows keep the set's order.
#' @param ... Passed to each sandbox, as [ag_run()] passes them: `image`,
#'   `memory` or `cpus` for `"container"`, so the tests are checked in the
#'   sandbox the runs will have.
#' @param run_timeout The seconds the runs will allow these tests: the
#'   `tools.timeout_s` of their configuration. `NULL`, the default, is the
#'   reference configuration's, 300 seconds. Each test run here gets the
#'   lower of this and `timeout`, as [ag_run()] would give it, so a task
#'   whose tests need longer, and could never pass in such a run, is dropped
#'   with the reason that the run timed out. To keep slower tasks give the
#'   limit your runs will have, and set `tools.timeout_s` to it in their
#'   configuration; `Inf` leaves `timeout` as the only limit.
#' @return An [ag_task_set()] of the tasks kept, with the attribute
#'   `verification`: a data frame with one row per task, `id`, `before` and
#'   `after` (the verdicts), `kept`, `seconds` (the whole check) and
#'   `reason`; and the attribute `test_seconds`: for each task, by id, the
#'   seconds its slower test run took, to compare with the `tools.timeout_s`
#'   of the runs. `reason` is
#'   `NA` for a kept task and otherwise says why the task was dropped: the
#'   tests passed before the change, the change did not apply, the tests
#'   still failed with it, or they could not run. When no task is kept the
#'   error, of class `ag_no_tasks`, carries the same `verification` and
#'   `test_seconds`, so the reasons are not lost. A run that could not
#'   run names the cause it found in the output, such as a timeout, a
#'   package that did not install, a missing package, or an installed
#'   package older than another package requires (common when the
#'   repository is itself a dependency of testthat).
#' @seealso [ag_mine_tasks()],
#'   `vignette("experiments")`, section "Task sets"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
#' writeLines("test_that('g doubles', expect_equal(g(2), 4))",
#'            file.path(repo, "tests", "testthat", "test-b.R"))
#' git("add", "-A")
#' git("commit", "--quiet", "--no-verify", "-m", "Add g(), which doubles its argument")
#' set <- ag_mine_tasks(repo, "mine")
#'
#' # Kept only if its tests fail before the change and pass after it. For code
#' # you do not trust, use the default sandbox, "container".
#' kept <- ag_task_set_verify(set, repo, sandbox = "copy")
#' attr(kept, "verification")[, c("before", "after", "kept")]
#' basename(ag_task_set_write(kept, tempfile("tasks-")))
ag_task_set_verify <- function(set, repo, sandbox = "container", timeout = 900,
                               name = set$name, progress = interactive(), workers = 1L, ...,
                               run_timeout = NULL) {
  ag_plain_args()
  if (!inherits(set, "ag_task_set")) ag_abort("`set` must come from ag_task_set().",
                                               "gr_bad_setting")
  run_timeout <- run_timeout %ag||% ag_run_test_timeout()
  for (nm in c("timeout", "run_timeout")) {
    v <- get(nm)
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0) {
      ag_abort(sprintf("`%s` must be a positive number of seconds.", nm), "gr_bad_setting")
    }
  }
  if (!is.finite(timeout) && !is.finite(run_timeout)) {
    ag_abort("`timeout` and `run_timeout` cannot both be Inf.", "gr_bad_setting")
  }
  # A test run gets what a run would give it: no task is kept that a run
  # with that limit could never pass.
  timeout <- min(timeout, run_timeout)
  sandbox_args <- list(...)
  if (!is.numeric(workers) || length(workers) != 1L || is.na(workers) || workers < 1 ||
      workers > 4 || workers != round(workers)) {
    ag_abort("`workers` must be one whole number from 1 to 4: each check may start its own container.",
             "gr_bad_setting")
  }
  workers <- if (.Platform$OS.type == "unix") as.integer(workers) else 1L
  one <- function(s) {
    t0 <- Sys.time()
    v <- tryCatch(ag_verify_one(s, repo, sandbox, timeout, sandbox_args),
                  error = function(e) list(before = "error", after = paste("error:",
                                                                         conditionMessage(e)),
                                           reason = paste("Verification stopped:",
                                                          conditionMessage(e))))
    v$seconds <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
    v
  }
  specs <- set$specs
  rows <- vector("list", length(specs))
  keep <- logical(length(specs))
  test_seconds <- stats::setNames(rep(NA_real_, length(specs)),
                                  vapply(specs, function(s) s$id, character(1)))
  for (start in seq.int(1L, length(specs), by = workers)) {
    idx <- seq.int(start, min(start + workers - 1L, length(specs)))
    vs <- if (length(idx) > 1L) {
      parallel::mclapply(specs[idx], one, mc.cores = length(idx), mc.preschedule = FALSE)
    } else {
      lapply(specs[idx], one)
    }
    for (k in seq_along(idx)) {
      s <- specs[[idx[k]]]
      v <- vs[[k]]
      if (!is.list(v)) {
        # A forked worker that died returns an error object, not a verdict.
        v <- list(before = "error", after = "error", seconds = NA_real_,
                  test_seconds = NA_real_,
                  reason = paste("The worker failed:", paste(format(v), collapse = " ")))
      }
      ok <- v$before %in% c("failed", "error") && identical(v$after, "passed")
      keep[idx[k]] <- ok
      test_seconds[idx[k]] <- as.numeric(v$test_seconds %ag||% NA_real_)
      rows[[idx[k]]] <- data.frame(
        id = s$id, before = v$before, after = v$after, kept = ok, seconds = v$seconds,
        reason = if (ok) NA_character_ else v$reason %ag||% NA_character_,
        stringsAsFactors = FALSE)
      if (isTRUE(progress)) {
        cat(sprintf("%-16s before %-7s after %-7s %s\n", s$id, v$before,
                    substr(v$after, 1, 40),
                    if (ok) "kept" else paste("dropped:", substr(v$reason %ag||% "", 1, 100))))
      }
    }
  }
  kept <- specs[keep]
  ver <- do.call(rbind, rows)
  if (!length(kept)) {
    # The rows say why each task was dropped: the condition carries them, and
    # the message gives the first few.
    n <- min(nrow(ver), 3L)
    why <- paste0("\n  ", ver$id[seq_len(n)], ": ", ver$reason[seq_len(n)], collapse = "")
    if (nrow(ver) > n) why <- paste0(why, sprintf("\n  and %d more.", nrow(ver) - n))
    stop(structure(class = c("ag_no_tasks", "gr_error", "error", "condition"),
                   list(message = paste0("No task passed verification.", why), call = sys.call(),
                        verification = ver, test_seconds = test_seconds)))
  }
  out <- ag_task_set(kept, name)
  attr(out, "verification") <- ver
  attr(out, "test_seconds") <- test_seconds
  out
}

#' One commit as a task specification, or NULL when it does not fit.
#' @noRd
ag_mine_one <- function(top, sha, parents, subject, body, max_r_files, max_r_lines,
                        max_test_files, prefix) {
  # Read with -z: git quotes a name outside ASCII, or with a quote or a tab
  # in it, and a quoted name is under neither R/ nor tests/.
  ns <- ag_git_z(c("-C", top, "show", "--numstat", "-z", "--format=", "--no-renames", sha))
  # git may set a line break between the empty message and the first record.
  ns <- sub("^\n+", "", ns)
  ns <- ns[nzchar(ns)]
  # A task set keeps UTF-8 text only, names included.
  if (!length(ns) || !all(validUTF8(ns))) return(NULL)
  parts <- strsplit(ns, "\t", fixed = TRUE)
  path <- sub("^[^\t]*\t[^\t]*\t", "", ns)
  added <- suppressWarnings(as.integer(vapply(parts, function(p) p[1], character(1))))
  removed <- suppressWarnings(as.integer(vapply(parts, function(p) p[2], character(1))))
  is_r <- grepl("^R/.*[.][Rr]$", path)
  is_test <- grepl("^tests/testthat/test-[^/]*[.][Rr]$", path)
  is_tests <- startsWith(path, "tests/")
  # A change to DESCRIPTION or NAMESPACE would ask the model to change a
  # protected file; other files (docs, site, data) are left as they were at
  # the start, and verification drops a task whose check needs them.
  if (any(path %in% c("DESCRIPTION", "NAMESPACE"))) return(NULL)
  if (sum(is_r) < 1L || sum(is_r) > max_r_files) return(NULL)
  if (anyNA(added[is_r]) || sum(added[is_r] + removed[is_r]) > max_r_lines) return(NULL)
  # Test files that exist at the commit (added or changed, not deleted).
  exists_at <- function(p) {
    !inherits(tryCatch(ag_git(c("-C", top, "cat-file", "-e", paste0(sha, ":", p))),
                       error = function(e) e), "error")
  }
  tests <- path[is_test]
  tests <- tests[vapply(tests, exists_at, logical(1))]
  if (length(tests) < 1L || length(tests) > max_test_files) return(NULL)
  # A name the test command cannot carry safely: the commit is passed over.
  if (!all(ag_mine_name_ok(tests))) return(NULL)
  hidden_paths <- path[is_tests]
  hidden_paths <- hidden_paths[vapply(hidden_paths, exists_at, logical(1))]
  hidden <- lapply(hidden_paths, function(p) ag_mine_file(top, sha, p))
  names(hidden) <- hidden_paths
  # Only what the hidden test files can use stays hidden; a file they never
  # name (a generated record, say) is left as it was at the start, so the
  # model's workspace keeps it.
  hidden <- hidden[ag_mine_hidden_used(names(hidden), hidden[tests])]
  # A hidden file with a nul byte is not text, and a task set cannot keep it.
  if (anyNA(unlist(hidden, use.names = FALSE))) return(NULL)
  # Read as bytes: lines read back through a pipe lose the carriage returns
  # of a file with Windows line endings, and the change no longer applies.
  f <- tempfile("ag-mine-")
  on.exit(unlink(f), add = TRUE)
  # The flags hold the change to one form whatever the repository's own
  # settings say (diff.noprefix, color.ui, diff.external, a textconv), and
  # keep a binary file under R/ whole: without them it may not apply.
  ag_git(c("-C", top, "diff", "--no-renames", "--no-color", "--no-ext-diff", "--no-textconv",
           "--binary", "--src-prefix=a/", "--dst-prefix=b/", parents, sha, "--", "R/"),
         stdout_file = f)
  solution <- ag_bytes_text(readBin(f, "raw", file.size(f)))
  short <- substr(sha, 1L, 10L)
  list(id = paste0(prefix, short), prompt = ag_mine_prompt(subject, body),
       test = ag_mine_test_command(tests), ref = parents, hidden = hidden, repo = TRUE,
       cluster = paste0(prefix, short),
       source = list(commit = sha, subject = subject, solution = solution))
}

#' One file as it is at a commit, byte for byte, as one string: the final
#' newline and the line endings are the commit's, so a fixture compared by
#' size or hash is the one the commit had. NA for a file with a nul byte,
#' which no string can hold.
#' @noRd
ag_mine_file <- function(top, sha, path) {
  f <- tempfile("ag-mine-")
  on.exit(unlink(f), add = TRUE)
  ag_git(c("-C", top, "show", paste0(sha, ":", path)), stdout_file = f)
  raw <- readBin(f, "raw", file.size(f))
  if (any(raw == as.raw(0L))) return(NA_character_)
  out <- rawToChar(raw)
  if (validUTF8(out)) Encoding(out) <- "UTF-8"
  out
}

#' Which of a task's hidden paths its hidden test files can use: the test
#' files themselves, helper and setup files, the snapshots of those tests,
#' and any other file whose name, or the name of a folder it is in, appears
#' in their text. TRUE for each used path.
#' @noRd
ag_mine_hidden_used <- function(paths, test_text) {
  tests <- paths[grepl("^tests/testthat/test-[^/]*[.][Rr]$", paths)]
  stems <- sub("^test-", "", sub("[.][Rr]$", "", basename(tests)))
  text <- paste(unlist(test_text), collapse = "\n")
  named <- function(x) nchar(x) > 2L && grepl(x, text, fixed = TRUE)
  vapply(paths, function(p) {
    if (p %in% tests || grepl("^tests/testthat/(helper|setup)[^/]*$", p)) return(TRUE)
    snap <- sub("^tests/testthat/_snaps/", "", p)
    if (!identical(snap, p) &&
        sub("[.]md$", "", sub("/.*$", "", snap)) %in% stems) return(TRUE)
    parts <- strsplit(sub("^tests/testthat/", "", p), "/", fixed = TRUE)[[1]]
    any(vapply(c(parts, tools::file_path_sans_ext(basename(p))), named, logical(1)))
  }, logical(1), USE.NAMES = FALSE)
}

#' The request of a mined task: the commit message without pull-request
#' numbers and trailers.
#' @noRd
ag_mine_prompt <- function(subject, body) {
  subject <- trimws(gsub("\\s*\\(#[0-9]+\\)\\s*$", "", subject))
  lines <- strsplit(body %ag||% "", "\n", fixed = TRUE)[[1]]
  lines <- lines[!grepl("^\\s*(Co-Authored-By|Signed-off-by|Reviewed-by|Change-Id):",
                        lines, ignore.case = TRUE)]
  body <- trimws(paste(lines, collapse = "\n"))
  paste0(subject, if (nzchar(body)) paste0("\n\n", body), "\n\n",
         "Make this change in the code under R/. Tests you cannot see check it when you ",
         "finish.")
}

#' The test command of a mined task: install the package into a temporary
#' library, then run the given test files against it. An install that fails
#' counts as a failed test run.
#' @noRd
ag_mine_test_command <- function(tests) {
  stems <- sub("^test-", "", sub("[.][Rr]$", "", basename(tests)))
  filter <- paste0("^(", paste(vapply(stems, ag_mine_filter_stem, character(1)),
                                 collapse = "|"), ")$")
  script <- paste0(
    "D=$(cd \"${TMPDIR:-/tmp}\" && mktemp -d \"$PWD/ag-lib-XXXXXXXX\") || exit 1; ",
    "trap 'rm -rf \"$D\"' EXIT; L=$D; ",
    # Use the running installation in a local check. A container without
    # R_HOME supplies its own executables on PATH.
    "BIN=\"${R_HOME:+$R_HOME/bin/}\"; ",
    # Give native R the Windows path when the shell uses Unix paths.
    "if command -v cygpath > /dev/null 2>&1; then L=$(cygpath -m \"$L\"); fi; ",
    "PKG=$(sed -n 's/^Package:[[:space:]]*//p' DESCRIPTION | tr -d '[:space:]'); export PKG; ",
    "if ! \"${BIN}R\" CMD INSTALL --no-test-load --no-docs --no-html --no-help --no-byte-compile ",
    "--library=\"$L\" . > \"$D/install.log\" 2>&1; then tail -n 30 \"$D/install.log\"; ",
    "echo '[ FAIL 1 | WARN 0 | SKIP 0 | PASS 0 ]'; exit 1; fi; ",
    # R CMD check can reset library paths at startup. Add the installation
    # afterwards, keeping the libraries that supply testthat and dependencies.
    "AG_TEST_LIB=\"$L\" \"${BIN}Rscript\" -e \".libPaths(c(Sys.getenv('AG_TEST_LIB'), .libPaths())); ",
    "testthat::test_dir('tests/testthat', filter = '", filter,
    "', package = Sys.getenv('PKG'), load_package = 'installed', reporter = 'check')\"")
  c("sh", "-c", script)
}

#' One test file's stem as a pattern that matches exactly it: each
#' character with a meaning in a pattern goes in a bracket. No backslash is
#' used, since the command passes through a shell and `Rscript -e`, which
#' do not all keep one.
#' @noRd
ag_mine_filter_stem <- function(stem) {
  ch <- strsplit(stem, "", fixed = TRUE)[[1]]
  bracket <- ch %in% c(".", "+", "*", "?", "(", ")", "[", "]", "{", "}", "|")
  ch[bracket] <- paste0("[", ch[bracket], "]")
  paste(ch, collapse = "")
}

#' Whether a test file's name can go in the test command: not when it holds
#' a character that would end the command's quoted text or that no bracket
#' can hold (a quote, a backtick, a dollar sign, a backslash, a caret).
#' @noRd
ag_mine_name_ok <- function(tests) {
  !grepl("[\"'`$^\\\\]", basename(tests))
}

#' Run a mined task's hidden tests before and after its own solution.
#' @noRd
ag_verify_one <- function(s, repo, sandbox, timeout, sandbox_args = list()) {
  sb <- do.call(ag_sandbox, c(list(repo, ref = s$ref, kind = sandbox), sandbox_args))
  on.exit(sb$dispose(), add = TRUE)
  slowest <- NA_real_
  argv <- s[["test"]]
  if (identical(s[["test_parse"]], "exit")) argv <- ag_exit_test_argv(argv)
  run <- function() {
    res <- ag_exec_tidy(sb, ag_with_hidden(sb, s$hidden,
                                           sb$exec(argv, timeout = timeout, parse = "testthat")))
    sec <- as.numeric(res$seconds %ag||% NA_real_)
    if (length(sec) == 1L && !is.na(sec) && (is.na(slowest) || sec > slowest)) slowest <<- sec
    list(status = hr_tests_verdict(res)$status, cause = ag_verify_cause(res),
         silent = ag_verify_silent(res), tail = ag_verify_tail(res))
  }
  before <- run()
  if (identical(before$status, "error") && !is.na(before$silent)) {
    # Such a run does not show the tests fail without the change, and the
    # after run cannot make up for it, so it is not spent.
    return(list(before = "error", after = "not run", test_seconds = slowest,
                reason = paste0("The hidden tests could not run before the change (",
                                before$silent, "), so they do not show that they fail ",
                                "without it.",
                                if (!is.na(before$tail)) paste0(" Its last output: ", before$tail))))
  }
  if (identical(before$status, "passed")) {
    # The after run cannot make the task usable, so it is not spent.
    return(list(before = "passed", after = "not run", test_seconds = slowest,
                reason = paste("The hidden tests pass without the change, so they cannot tell",
                               "a good patch from a bad one.")))
  }
  sol <- s$source$solution %ag||% ""
  if (!nzchar(trimws(sol))) {
    return(list(before = before$status, after = "no solution", test_seconds = slowest,
                reason = "The task carries no solution to check against."))
  }
  f <- tempfile("ag-sol-", fileext = ".diff")
  on.exit(unlink(f), add = TRUE)
  writeBin(charToRaw(ag_enc2utf8(sol)), f)
  applied <- tryCatch({
    # With the sandbox's own git folder: another repository may be above it.
    sb$track(ag_git(c("-C", sb$root, "apply", f), git_dir = sb$base_dir %ag||% ag_no_git_dir(sb$root),
                    work_tree = if (!is.null(sb$base_dir)) sb$root))
    TRUE
  }, error = function(e) FALSE)
  if (!applied) {
    return(list(before = before$status, after = "solution does not apply",
                test_seconds = slowest,
                reason = "The commit's own change does not apply at the task's start."))
  }
  after <- run()
  reason <- switch(after$status,
    passed = NA_character_,
    failed = paste0("The hidden tests still fail with the commit's own change",
                    if (!is.na(after$cause)) paste0(": ", after$cause) else "", "."),
    paste0("The hidden tests could not run with the commit's own change",
           if (!is.na(after$cause)) paste0(": ", after$cause) else "", "."))
  list(before = before$status, after = after$status, reason = reason, test_seconds = slowest)
}

#' The seconds ag_run() allows the tests that decide a run, under the
#' reference configuration: its tools.timeout_s. The default of the
#' verifier's `run_timeout`, so a task it keeps is one a run can pass.
#' @noRd
ag_run_test_timeout <- function() {
  as.numeric(ag_setting(hr_config("automated")$values, "tools.timeout_s"))
}

#' The last lines a test run printed, as one line of at most 300
#' characters, so a run that could not start says why. NA when it printed
#' nothing.
#' @noRd
ag_verify_tail <- function(res) {
  out <- ag_valid_utf8(paste(c(res$stdout, res$stderr), collapse = "\n"))
  lines <- trimws(strsplit(out, "\n", fixed = TRUE)[[1]])
  lines <- lines[nzchar(lines)]
  if (!length(lines)) return(NA_character_)
  s <- paste(utils::tail(lines, 3L), collapse = " | ")
  if (nchar(s) > 300L) s <- paste0(substr(s, 1L, 297L), "...")
  s
}

#' Why a test run with the verdict "error" says nothing about the code: it
#' timed out, ran out of memory, did not end as a test run that failed (it
#' could not start, say), or ended well with no expectation counted. NA for
#' a run that ended by itself with a failure and no counts, such as a test
#' file that stopped while loading: that one did fail.
#' @noRd
ag_verify_silent <- function(res) {
  if (isTRUE(res$oom)) return("the run ran out of memory")
  status <- as.character(res$status %ag||% NA_character_)[1]
  if (identical(status, "timeout")) return("the run timed out")
  if (identical(status, "passed")) return("the run reported no expectations")
  if (!identical(status, "failed")) {
    return(sprintf("the run ended with status '%s'", if (is.na(status)) "unknown" else status))
  }
  NA_character_
}

#' Why a test run could not give a verdict, read from its output: a
#' timeout, a package that did not install, a missing package, or a
#' version conflict. NA when nothing known is found.
#' @noRd
ag_verify_cause <- function(res) {
  if (identical(res$status, "timeout")) return("the run timed out")
  out <- paste(c(res$stdout, res$stderr), collapse = "\n")
  # The quotes around names depend on the locale, so any non-word bytes match.
  m <- regmatches(out, regexec(paste0("namespace \\W*([A-Za-z][A-Za-z0-9.]*)\\W* ([0-9][0-9.-]*) ",
                                      "is being loaded, but ([<>=]+ ?[0-9][0-9.-]*) is required"),
                               out, perl = TRUE))[[1]]
  if (length(m) == 4L) {
    return(sprintf("the installed %s %s is older than another package requires (%s)",
                   m[2], m[3], m[4]))
  }
  m <- regmatches(out, regexec("there is no package called \\W*([A-Za-z][A-Za-z0-9.]*)", out,
                               perl = TRUE))[[1]]
  if (length(m) == 2L) return(sprintf("the package %s is not installed", m[2]))
  lines <- strsplit(out, "\n", fixed = TRUE)[[1]]
  inst <- grep("^ERROR: ", lines, value = TRUE)
  if (length(inst)) return(paste("the package did not install:", trimws(sub("^ERROR: ", "", inst[1]))))
  NA_character_
}
