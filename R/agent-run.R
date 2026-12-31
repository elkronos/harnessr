# agent-run.R: a run from task to result, its folder, and resume and replay.
#
# ag_run() checks the run is safe before anything starts (preflight), makes
# the sandbox, writes the run folder, runs the loop with a checkpoint after
# every step, and ends in one terminal state with the patch, the trace and
# result.json in the folder. A STOP file in the folder stops the run before
# its next step. ag_resume() starts a stopped run again from its last
# checkpoint; ag_replay() runs a recorded run again from its trace, with no
# model, and checks it ends with the same patch.
#
# The run folder:
#
#   run.json          the task, the config hash, the sandbox kind, the model
#   config.rds        the run configuration, for resume
#   checkpoint.rds    the loop state after the latest step, with its patch
#                     (.checkpoint.rds: a newer one that could not take its place)
#   trace.json        the trace (hr_trace_save()), written after every step
#                     with the checkpoint; a resume adds trace-resume-<n>.json
#   spill/            the full text of tool outputs that were capped
#   patch.diff        the change, against the base commit
#   result.json       the terminal state, its reason and the numbers
#   report.html       the per-run report (ag_report())
#   STOP              written by you to stop the run
#   .running/         names the process at work in the folder, while it is

#' The terminal states of a run, with what each means.
#' @noRd
ag_terminal_states <- function() {
  c(passed = "The tests pass.",
    failed = "The deciding tests did not pass.",
    submitted = paste("The model finished and the task has no tests to check it with,",
                      "or it stopped to ask questions."),
    budget = "A cap stopped the run: steps, calls, dollars, tokens or the wall clock.",
    guard = "A guard stopped the run: repeated or malformed tool calls.",
    denied = "Too many tool calls were denied by the policy.",
    stopped = "The STOP file, or an interrupt, stopped the run.",
    error = paste("The model call or the harness failed, or the container ran out of",
                  "memory while the tests ran (stop reason \"out_of_memory\")."))
}

#' A coding task
#'
#' `ag_task()` says what a run should do: the repository and commit it starts
#' from, what to ask the model, and how to check the result.
#'
#' @param repo A folder inside a git repository. It is only read.
#' @param prompt What to ask the model, as you would ask a person.
#' @param test How to check the result: `NULL` for no check, `"testthat"` to
#'   run `testthat::test_dir("tests/testthat")`, or the command itself as a
#'   character vector, run in the workspace. How the command's result is
#'   read is `test_parse`: by default it must print a testthat summary line.
#' @param ref The commit to start from.
#' @param id A short name for the task, used in the run's folder name.
#' @param protected Paths the run may not change, on top of the policy's
#'   defaults (see [ag_policy()]).
#' @param hidden Files the model never sees, written into the workspace
#'   only while the test gate runs: a named list of file contents, each
#'   name a path inside the repository. A task mined from a fix uses it for
#'   the test the fix added. The file a hidden one replaces, if any, is put
#'   back after, so the patch holds only the model's changes. Their output
#'   is never sent to the model: repair rounds use the visible tests, and
#'   the hidden ones run once, at the end, to decide the run (a failure
#'   there ends it `"failed"` with stop reason `"hidden_tests"`).
#' @param cluster The group the task belongs to, for experiment reports
#'   (see [hr_experiment_report()]); the task's id by default.
#' @param replaced What to do with a file that a hidden one replaces:
#'   `"remove"` (the default) takes it out of the workspace before the model
#'   starts, so the visible tests are the rest of the suite; `"keep"` leaves
#'   it. A task mined from a fix usually changes an existing test file, and
#'   the old version checks the behaviour the task asks to change: kept, it
#'   fails on a correct fix and the model, which may not edit tests, spends
#'   its repair rounds on it. The removal is part of the run's starting
#'   point, so it is not in the patch and is not taken for a change to a
#'   protected path.
#' @param family The kind of task, such as `"bugfix"` or `"feature"`, or
#'   `NULL`. Profiles are measured per family, and the objective and the
#'   rules controller choose by it (see `objective.goal` and
#'   `controller.mode` in [hr_config()]).
#' @param size The task's size, such as `"small"` or `"large"`, or `NULL`;
#'   the rules controller can choose by it.
#' @param tags Labels for reporting, such as `"unstated_names"` for a task
#'   whose tests call a function the prompt never names, or `NULL`. A tag
#'   changes nothing about the run: experiment records carry it, and
#'   [hr_findings()] reports tagged tasks apart. Each is letters, digits,
#'   `.`, `_` and `-`.
#' @param test_parse How the result of the test command is read.
#'   `"testthat"` (the default) reads the last testthat summary line the
#'   command prints, `[ FAIL n | WARN n | SKIP n | PASS n ]`: a command that
#'   prints none is judged an error whatever its exit code, so the run can
#'   never pass. `"exit"` reads the exit code, for a command such as
#'   `make test` or `pytest`: 0 is a pass and anything else one failure. The
#'   command then runs through `sh`, which must be there where it runs. It
#'   is part of the task's `hash` only when it is `"exit"`.
#' @return An object of class `ag_task`. Its `hash` covers everything the
#'   task is made of except where the repository sits (`repo`):
#'   [hr_experiment()] records a task under it, so an experiment, or an
#'   [ag_calibrate()], resumes after the repository was moved or cloned
#'   again, and still refuses a task whose prompt, tests or other content
#'   changed. The hash is made here: a task changed by hand afterwards keeps
#'   the old one, so build a changed task with `ag_task()` again. What `ref`
#'   points at is not part of it.
#' @seealso [ag_run()]
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' # The script made its task with this call, on a repository in tempdir().
#' ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one")
ag_task <- function(repo, prompt, test = NULL, ref = "HEAD", id = NULL, protected = NULL,
                    hidden = NULL, cluster = NULL, replaced = c("remove", "keep"),
                    family = NULL, size = NULL, tags = NULL,
                    test_parse = c("testthat", "exit")) {
  ag_plain_args()
  replaced <- ag_task_replaced(replaced)
  test_parse <- ag_task_test_parse(test_parse)
  tags <- ag_task_tags(tags)
  if (!ag_is_string(repo) || !dir.exists(repo)) {
    ag_abort("`repo` must be a folder inside a git repository.", "gr_bad_setting")
  }
  if (!ag_is_string(prompt)) ag_abort("`prompt` must be one non-empty string.", "gr_bad_setting")
  if (!is.null(test) && (!is.character(test) || anyNA(test) || !length(test))) {
    ag_abort("`test` must be NULL, \"testthat\" or a command as a character vector.",
             "gr_bad_setting")
  }
  if (!ag_is_string(ref)) ag_abort("`ref` must be one commit, branch or tag.", "gr_bad_setting")
  if (!is.null(id) && (!ag_is_string(id) || !grepl("^[A-Za-z0-9_.-]+$", id))) {
    ag_abort("`id` must use only letters, digits, '.', '_' and '-'.", "gr_bad_setting")
  }
  if (!is.null(protected) && (!is.character(protected) || anyNA(protected))) {
    ag_abort("`protected` must be a character vector of paths.", "gr_bad_setting")
  }
  if (!is.null(hidden)) {
    ok <- is.list(hidden) && length(hidden) && !is.null(names(hidden)) &&
      all(nzchar(names(hidden))) && !anyDuplicated(names(hidden)) &&
      # An empty file is a file: test fixtures often hold empty markers.
      all(vapply(hidden, function(v) is.character(v) && length(v) == 1L && !is.na(v),
                 logical(1))) &&
      !any(grepl("(^/|^~|^[A-Za-z]:|(^|/)\\.\\.(/|$)|(^|/)\\.git(/|$))",
                 # A backslash separates folders on Windows.
                 gsub("\\", "/", names(hidden), fixed = TRUE)))
    if (!ok) {
      ag_abort(paste0("`hidden` must be a named list of file contents, each name a relative ",
                      "path inside the repository."), "gr_bad_setting")
    }
  }
  for (nm in c("cluster", "family", "size")) {
    v <- get(nm)
    if (!is.null(v) && !ag_is_string(v)) ag_abort(sprintf("`%s` must be one string.", nm),
                                                 "gr_bad_setting")
  }
  task <- list(repo = normalizePath(repo, winslash = "/"), prompt = prompt, test = test,
               ref = ref, id = id %ag||% "task", protected = protected %ag||% character(0),
               hidden = hidden, cluster = cluster %ag||% id %ag||% "task",
               replaced = replaced, family = family, size = size, tags = tags)
  # Kept only when it is not the default, so the hash of a task that reads
  # a testthat summary line is what it was before the argument existed.
  if (!is.null(test) && identical(test_parse, "exit")) task$test_parse <- test_parse
  # The task's identity for hr_experiment(): all of it but the place of the
  # repository, which differs between two clones of the same work.
  task$hash <- hr_hash(task[setdiff(names(task), "repo")])
  structure(task, class = "ag_task")
}

#' Check a task's tags: NULL, or distinct names, returned sorted.
#' @noRd
ag_task_tags <- function(tags) {
  if (is.null(tags) || !length(tags)) return(NULL)
  tags <- as.character(unlist(tags))
  if (anyNA(tags) || !all(grepl("^[A-Za-z0-9_.-]+$", tags))) {
    ag_abort("`tags` must be names of letters, digits, '.', '_' and '-'.", "gr_bad_setting")
  }
  sort(unique(tags), method = "radix")
}

#' Check ag_task()'s `replaced`: "remove" or "keep".
#' @noRd
ag_task_replaced <- function(replaced) {
  if (is.character(replaced) && length(replaced) == 2L &&
      identical(replaced, c("remove", "keep"))) return("remove")
  if (!ag_is_string(replaced) || !replaced %in% c("remove", "keep")) {
    ag_abort("`replaced` must be \"remove\" or \"keep\".", "gr_bad_setting")
  }
  replaced
}

#' Check ag_task()'s `test_parse`: "testthat" or "exit".
#' @noRd
ag_task_test_parse <- function(test_parse) {
  if (is.character(test_parse) && identical(test_parse, c("testthat", "exit"))) return("testthat")
  if (!ag_is_string(test_parse) || !test_parse %in% c("testthat", "exit")) {
    ag_abort("`test_parse` must be \"testthat\" or \"exit\".", "gr_bad_setting")
  }
  test_parse
}

#' Prepare a run's workspace before the model starts: take out the files the
#' task's hidden ones replace, when the task says to, and make that the base.
#' A task saved before `replaced` existed kept them, so a resumed or replayed
#' run of one keeps them too. Returns the paths taken out.
#' @noRd
ag_run_prepare <- function(sb, task) {
  # A part of a task (ag_swarm_arm()) holds the names alone.
  gone <- names(task$hidden) %ag||% as.character(unlist(task$removed))
  stale <- if (identical(task$replaced, "remove")) gone[vapply(gone, sb$exists, logical(1))]
  if (length(stale)) {
    sb$remove(stale)
    sb$rebase("remove the files the hidden tests replace")
  }
  # Work an agent goes on with (ag_step(), ag_team()). It is not made the
  # base, so the run's patch holds it too, as a change from the commit.
  sb$start <- ag_task_start(task)
  sb$start_diff <- NULL
  if (ag_is_patch(sb$start)) {
    sb$reset(sb$start)
    # As git prints it here, which may differ from the text of the patch.
    sb$start_diff <- sb$diff()
  }
  as.character(stale)
}

#' The patch a task starts from, if any. A task holds it in base64, since a patch
#' is bytes and run.json is text.
#' @noRd
ag_task_start <- function(task) {
  s <- unlist(task$start)
  if (ag_is_string(s)) ag_bytes_text(jsonlite::base64_dec(s))
}

#' @export
print.ag_task <- function(x, ...) {
  cat(sprintf("<ag_task> %s at %s (%s)\n", x$id, x$repo, x$ref))
  cat(sprintf("  test: %s%s\n", if (is.null(x$test)) "none" else paste(x$test, collapse = " "),
              if (identical(x$test_parse, "exit")) " (read by its exit code)" else ""))
  cat(sprintf("  prompt: %s\n", substr(gsub("\\s+", " ", x$prompt), 1L, 120L)))
  invisible(x)
}

#' The task of a run, as run.json holds it: lists of one string back to
#' strings, as ag_task_spec_restore() does for a task set.
#' @noRd
ag_task_from_meta <- function(meta) {
  task <- structure(ag_task_spec_restore(meta$task), class = "ag_task")
  task$protected <- task$protected %ag||% character(0)
  task
}

#' The test command of a task, for the sandbox it runs in.
#' @noRd
ag_task_test_argv <- function(task, sb) {
  if (is.null(task$test)) return(NULL)
  argv <- if (identical(task$test, "testthat")) ag_toy_test_argv(sb) else task$test
  if (identical(as.character(unlist(task$test_parse)), "exit")) argv <- ag_exit_test_argv(argv)
  argv
}

#' A test command that is judged by its exit code (ag_task(test_parse =
#' "exit")), as the command every reader of a test run takes: the gate, the
#' baseline and run_tests all read a testthat summary line, so the command
#' runs through `sh`, which prints one for it after the command's own
#' output: one pass for exit code 0, one failure otherwise. The exit code is
#' passed on. The line starts on a line of its own, and it is the last, so
#' a summary line the command printed itself does not decide.
#' @noRd
ag_exit_test_argv <- function(argv) {
  c("sh", "-c", .ag_exit_test_script, "sh", argv)
}

#' The script of ag_exit_test_argv(): its arguments are the command.
#' @noRd
.ag_exit_test_script <- paste(
  "\"$@\"; s=$?;",
  "if [ \"$s\" -eq 0 ]; then printf '\\n[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]\\n';",
  "else printf '\\n[ FAIL 1 | WARN 0 | SKIP 0 | PASS 0 ]\\n'; fi;",
  "exit \"$s\"")

#' Whether a client answers without a model: a mock, script or replay client.
#' @noRd
ag_offline_client <- function(client) {
  inherits(client, c("gr_mock_client", "gr_replay_client"))
}

#' Run a coding task
#'
#' `ag_run()` runs a task to one terminal state: it prepares a sandbox from
#' the task's commit, offers the model the tools, passes every tool call
#' through the policy, runs the tests when the model finishes and sends the
#' failures back for repair, and stops at the first cap reached. Your
#' repository is only read; the change comes back as a patch. Changes you have
#' not committed are not in the sandbox: when the task's `ref` is `"HEAD"` and
#' tracked files have some, a message names them. A file with a git `filter`
#' attribute, as Git LFS sets, is named only when its change is staged or it
#' is gone.
#'
#' The policy reads each command before it runs. After every allowed call,
#' and once more before the tests that decide the run, the workspace is
#' compared with its starting commit under the protected paths: anything
#' changed there (by R or Python code, say, which the policy cannot read) is
#' put back, recorded as a `"protected_diff"` guard event, and counted as a
#' denial. What a test run leaves there is put back without counting: any
#' file under `_snaps/`, `Rplots.pdf`, `.Rout` files, and every file a
#' `run_tests` call, or a shell command that runs tests, adds.
#'
#' Before it starts, the run is checked. A client that calls a real model
#' needs a sandbox that isolates (`"container"`) and a dollar cap; the copy
#' sandbox is for offline clients only. A dollar cap holds only a model with
#' a registered price, so a real model with none is refused too (class
#' `ag_unsafe`) unless `allow_uncapped = TRUE`; register its prices with
#' [hr_register_model()]. While `hr_options(offline_only = TRUE)` is on, a
#' client that calls a real model is refused (class `hr_offline_only`): a
#' run turns that switch on for an offline client and never off. The caps and safety settings come
#' from `config` (see [hr_config()]): 100 steps, 120 calls, 3 US dollars,
#' 1800 seconds and 2 million tokens by default.
#'
#' A run with no `model` and no `model.actor` sizes its context and replies,
#' and chooses its profile, for the client's own model. Some settings the
#' run cannot honour are recorded in the trace and warned about once per
#' session: an `objective.goal` other than `"quality"` with no registered
#' profile to use (a `"profile"` event named `"none"`; the run uses the
#' reference settings; warning class `ag_profile_fallback`), and a
#' `model.thinking` other than `"auto"` on a client that is not on the
#' Messages API (a `"thinking"` guard event; warning class
#' `ag_thinking_dropped`).
#'
#' The run folder holds `run.json` (with `base_commit`, the commit the
#' task's `ref` named when the run started, and `extra_tools`, the name,
#' version and description of each tool offered through `tools.extra`),
#' `config.rds` (the run configuration), `checkpoint.rds` (the state after
#' the latest step), `trace.json`, `spill/` (the full text of tool output
#' too long to show the model), `spent_usd.txt` (the running spend),
#' `patch.diff`, `result.json` and `report.html` (see [ag_report()]). The
#' trace is written with the checkpoint after a step, so a run that is
#' killed leaves the steps it took. Each write replaces the whole file, so
#' once a write takes more than 0.05 seconds the trace is written only as
#' often as keeps that near 2% of the run's time (`loop.trace_save`:
#' `"every_step"` writes it every step, `"end"` only at the end), and the
#' time the writes take is not counted in the run's `seconds`. Write
#' a file named `STOP` into it to stop the run before
#' its next step; [ag_resume()] starts it again. `result.json` holds the
#' terminal state and the run's `metrics`, summed over a resumed run's
#' segments: `tokens_in`, `tokens_out`, `tokens_cached` and
#' `tokens_reasoning` (as the provider reported them), `seconds` (the time
#' the run was running: the time it sat stopped before a resume is not
#' counted; the result's `seconds_since_start` is the time since it first
#' started),
#' `compactions`, `refusals` (replies the provider marked as refusals) and
#' `governor_refusals`. When an earlier segment left no trace (a run killed
#' by a version of harnessr that wrote the trace only at the end),
#' `traces_missing` names the files and the token counts are `NA`, not the
#' sum of the segments that are there. The same holds for a segment that was
#' killed between two writes of its trace, so that the file stops short of
#' the checkpoint: `traces_partial` names it.
#'
#' The terminal states include `"passed"`, `"failed"` (the deciding tests
#' did not pass), `"submitted"` (no tests to run, or the model stopped
#' to ask questions under `oversight.on_underspecified`), `"budget"`,
#' `"guard"`, `"denied"`, `"stopped"` and `"error"`.
#'
#' @section Repair rounds:
#' The default `repair.policy = "fixed"` allows up to `repair.rounds` retries.
#' Use `"observe"` to log decisions without acting on them. Use `"adaptive"`
#' to ask for a different approach or stop retries on repeated, identical
#' visible failures with the same patch. The hidden tests still decide the
#' result when present. Exit codes alone cannot establish a repeat.
#'
#' `repair.patience` pins the number of consecutive repeats before stopping.
#' Zero selects one for a small task with a single initial failure and two
#' otherwise. In adaptive mode, `repair.proposals = TRUE` lets the actor
#' suggest a difficulty and which test count to track at the first handoff
#' to tests. A routine forecast can also select one repeat for a task with
#' no size and a single initial failure. See `vignette("agent")`.
#'
#' `repair.strategy = "fresh"` starts each repair round over: the workspace
#' goes back to the commit the run began from, and a new conversation opens
#' with the task and a brief of the visible failures, the files the last
#' attempt changed and the rounds so far. The caps, the rounds and the best
#' attempt count across all of them.
#'
#' @section Failure kinds:
#' `status` says how the run ended and `failure_kind` why: whether the tests
#' that failed were the visible ones or only the hidden ones, whether they
#' ever ran, and which cap or guard stopped the run. It is `NA` for a run
#' that passed or was submitted, and otherwise one of:
#'
#' \describe{
#'   \item{`"no_patch"`}{The run ended with no change to the code.}
#'   \item{`"tests_failed:visible"`}{The tests the model could run still
#'     failed at the end.}
#'   \item{`"tests_failed:hidden_only"`}{The visible tests passed; the hidden
#'     tests failed.}
#'   \item{`"tests_failed:never_ran"`}{The hidden tests failed, and no visible
#'     test ran before the end by any route: no `run_tests` call, no test
#'     command through `bash`, no visible gate round.}
#'   \item{`"tests_failed:bash_only"`}{The hidden tests failed; the model ran
#'     tests only as commands through `bash`, never with `run_tests`, and no
#'     visible gate round ran.}
#'   \item{`"tests_failed"`}{The tests failed, and none of the kinds above
#'     applies.}
#'   \item{`"cap:<limit>"`}{A cap stopped the run, such as `"cap:max_usd"` or
#'     `"cap:max_steps"`.}
#'   \item{`"guard:<name>"`}{A guard stopped the run, such as
#'     `"guard:repeat"`.}
#'   \item{`"verifier"`}{The tests passed, and the verifier that
#'     `verifier.kind` names turned the change down.}
#'   \item{`"ignored_files"`}{The tests passed with a new file that a
#'     `.gitignore` keeps out of the patch, and `safety.ignored_files` is
#'     `"fail"`.}
#'   \item{`"denied"`}{Too many tool calls were denied by the policy.}
#'   \item{`"stopped"`}{The STOP file, or an interrupt, stopped the run.}
#'   \item{`"model_error"`}{A model call failed.}
#'   \item{`"oom"`}{The test run ran out of memory.}
#'   \item{`"secret"`}{The output carried a credential's value and was
#'     withheld.}
#'   \item{`"task_invalid"`}{The task's hidden tests already passed before
#'     the run.}
#'   \item{`"other"`}{Anything else: a harness error, or a status not listed
#'     here.}
#' }
#'
#' @param task An [ag_task()].
#' @param client A client that returns tool calls without running them,
#'   such as `hr_client(api = "messages")` for Claude (it caches the
#'   repeated conversation) or `hr_client(api = "chat")`, or for offline runs
#'   [hr_script_client()] or [hr_mock_client()]. An [hr_ellmer_client()]
#'   runs tools itself, so it is refused for tool calls.
#' @param config A run configuration from [hr_config()].
#' @param model The model to ask; the configuration's `model.actor`, or the
#'   client's, when `NULL`.
#' @param run_dir The run folder, new or empty. Required: a run writes its
#'   record there and nowhere else, and harnessr never deletes it. A folder
#'   under [tempdir()] is lost when R closes.
#' @param sandbox The sandbox kind; the configuration's `safety.sandbox`
#'   when `NULL`, where `"auto"` is `"container"` for a real model and
#'   `"copy"` for an offline client.
#' @param approve A function of `(call, reason)` that asks a person about a
#'   call the policy wants approved, for runs that are not automated. It
#'   returns `TRUE` to approve. The run records each answer and who gave it:
#'   `"function"`, or `"person"` when the function returns
#'   `structure(TRUE, decided_by = "person")`.
#' @param approve_rules `NULL` (the default), or the exact commands you
#'   approve in advance, from [ag_approve_rules()]. They are the only
#'   approval an automated or unattended run can have; without them it denies
#'   every call the policy would ask about.
#' @param deliver How a passed run hands its change over. `"patch"` (the
#'   default) leaves it in the run folder. `"branch"` also makes a new local
#'   branch, `harnessr/<run id>`, with one commit on the commit the run
#'   started from, by the committer harnessr. Your files, your index and the
#'   branch you are on stay as they are, no hook or filter runs, and nothing
#'   is pushed. A run that did not pass makes no branch. Where git changes
#'   line ends on checkout (files stored with CRLF under a `text` attribute,
#'   or `core.autocrlf` in the repository's own settings), the patch may not
#'   fit the stored files: no branch is made then, with a warning, and
#'   `git apply` of `patch.diff` in a checkout works. No profile, overlay
#'   or model can set this.
#' @param keep_sandbox Whether to keep the sandbox's folder after the run.
#' @param allow_uncapped Whether a run with a real model may run with its
#'   dollar cap switched off (`budget.max_usd = Inf`), or on a model with
#'   no registered price, whose cost the dollar cap cannot hold: the run's
#'   own, the one that writes its summaries (`model.summarizer`) or the
#'   reviewer's of `approve_rules`. `FALSE`,
#'   the default, refuses such a run with an error of class `ag_unsafe`.
#'   Only a person passing `TRUE` here allows it: no profile, overlay or
#'   setting can. The run records it in run.json (`uncapped`, and
#'   `usd_cap_unenforced` for a model with no price), and the report and
#'   decision log list the cap as switched off.
#' @param ... Passed to the sandbox, such as `image` for `"container"`.
#' @return An object of class `ag_result`, a list. Printing it gives the
#'   terminal state, why the run stopped, the numbers and the folder. Its
#'   main fields:
#'   \describe{
#'     \item{`status`, `meaning`}{The terminal state, and one sentence saying
#'       what that state means.}
#'     \item{`stop_reason`}{Why the run stopped, such as `"tests_pass"`.}
#'     \item{`failure_kind`}{Why a run that did not pass failed, finer than
#'       `status`; `NA` for a run that passed or was submitted. See "Failure
#'       kinds".}
#'     \item{`steps`, `calls`, `spent_usd`}{The steps taken, the model calls
#'       made and the US dollars spent, summed over a resumed run's segments.
#'       `spent_usd` is `NA` when a real model with no registered price was
#'       asked: the cost is unknown, not zero. `spent_known_usd` is then the
#'       part that is known, and `spend_unknown` is `TRUE`.}
#'     \item{`rounds`}{The test rounds, each with its verdict.}
#'     \item{`denials`}{How many tool calls the policy denied.}
#'     \item{`metrics`}{The token counts, seconds, compactions and refusals
#'       listed above.}
#'     \item{`patch`, `patch_lines`, `applied`}{The change as a diff against
#'       the starting commit, its length in lines, and whether it was applied
#'       to your repository (`safety.apply_patch`).}
#'     \item{`delivered`}{The `branch` and `commit` made under
#'       `deliver = "branch"`, if any.}
#'     \item{`auto_resumes`}{How many times the run resumed by itself
#'       (`loop.auto_resume`), if it did.}
#'     \item{`ignored_files`}{New files in the workspace that are not in the
#'       patch because a `.gitignore` covers them, or because the harness
#'       leaves them out (`.harnessr/`, `.RData`, `.Rhistory` and an `.Rcheck`
#'       folder at the root, and what testthat leaves under
#'       `tests/testthat/`), if any. The harness's own files in `.harnessr/`
#'       are not listed. A file this user may not read is: it ends the run
#'       `"error"`, and `stop_reason` names it. The tests that decide the run never see the ones the
#'       harness leaves out; a run that passed with one of the others may not
#'       pass from its patch alone. Under
#'       `safety.ignored_files = "include"`, the default, new text files a
#'       `.gitignore` covers are put in the patch (up to 20 files and 256 KB
#'       together) and named in `ignored_included`; binary files, files past
#'       the limits and what a test run leaves behind stay out and are
#'       listed here. `"flag"` puts none in the patch, and `"fail"` ends a
#'       run `"failed"`, with the stop reason `"ignored_files"`, when its
#'       tests passed with such a text file.}
#'     \item{`ignored_lost`}{Files of that kind that the run had made before it
#'       was stopped or killed and that [ag_resume()] could not put back, if
#'       any: a run keeps their names and not their contents.}
#'     \item{`caps_off`}{The caps the run had switched off, if any.}
#'     \item{`secrets_found`}{The names of credentials whose values turned up
#'       in the patch, the last reply or the trace. Such a run ends
#'       `"error"` and its patch is withheld.}
#'     \item{`final_text`}{The model's last reply, whole when it was cut off and
#'       continued.}
#'     \item{`run_dir`}{The run folder.}
#'     \item{`trace`}{The run's trace, an [hr_trace()]; read it with
#'       [hr_trace_events()] or [hr_trace_html()].}
#'   }
#'   The other fields are those of `result.json`.
#' @seealso [ag_task()], [ag_resume()], [ag_policy()]; [ag_swarm()] to run
#'   several at once; [ag_result()] to read
#'   a finished run back from its folder, [ag_report()] for its page,
#'   [ag_diagnose()] for what went wrong across runs, and
#'   `vignette("observe")`.
#' @family agent
#' @export
#' @examples
#' # An offline run: a scripted client plays the model. It needs git and
#' # testthat.
#' if (nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)) {
#'   # A repository with one function and a test that fails.
#'   repo <- tempfile("repo-")
#'   dir.create(file.path(repo, "R"), recursive = TRUE)
#'   dir.create(file.path(repo, "tests", "testthat"), recursive = TRUE)
#'   writeLines("f <- function(x) x + 0", file.path(repo, "R", "a.R"))
#'   writeLines("for (f in list.files('../../R', full.names = TRUE)) source(f)",
#'              file.path(repo, "tests", "testthat", "helper-load.R"))
#'   writeLines("test_that('f adds one', expect_equal(f(1), 2))",
#'              file.path(repo, "tests", "testthat", "test-a.R"))
#'   git <- function(...) system2("git", c("-C", repo, ...), stdout = FALSE, stderr = FALSE)
#'   git("init", "--quiet")
#'   git("add", "-A")
#'   git("-c", "user.name=you", "-c", "user.email=you@example.org",
#'       "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
#'       "-m", "start")
#'
#'   # The script: view the file, edit it, then reply with no tool call.
#'   call <- function(id, name, ...) {
#'     list(id = id, name = name,
#'          arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
#'   }
#'   model <- hr_script_client(list(
#'     list(reply = "", tool_calls = list(call("c1", "view", path = "R/a.R"))),
#'     list(reply = "", tool_calls = list(call("c2", "edit", path = "R/a.R",
#'                                             old_text = "x + 0", new_text = "x + 1"))),
#'     "I changed f() to add one."))
#'
#'   task <- ag_task(repo, "Make f() add one to its argument.", test = "testthat",
#'                   id = "add-one")
#'   res <- ag_run(task, model, hr_config("automated"), model = "mock-model",
#'                 run_dir = tempfile("run-"))
#'   print(res)
#'   # NA: the run passed, so it has no failure kind.
#'   print(res$failure_kind)
#'   cat(res$patch)
#'   print(list.files(res$run_dir))
#' }
#'
#' \dontrun{
#' # Not run: a real model costs money, and needs a key and a container.
#' task <- ag_task(".", "Fix the failing test in tests/testthat/test-add.R.",
#'                 test = "testthat")
#' client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
#' res <- ag_run(task, client, hr_config("automated"), model = "claude-sonnet-5-5",
#'               sandbox = "container", run_dir = "runs/fix-add")
#' res
#' }
ag_run <- function(task, client, config = hr_config("laptop"), model = NULL, run_dir = NULL,
                   sandbox = NULL, approve = NULL, keep_sandbox = FALSE,
                   allow_uncapped = FALSE, ..., approve_rules = NULL,
                   deliver = c("patch", "branch")) {
  ag_plain_args()
  deliver <- ag_check_deliver(deliver)
  given <- list(client = client, sandbox_args = list(...))
  ag_check_flag(allow_uncapped, "allow_uncapped")
  ag_check_approve_rules(approve_rules)
  if (!is.null(approve) && !is.function(approve)) {
    ag_abort("`approve` must be NULL or a function of (call, reason).", "gr_bad_setting")
  }
  if (!inherits(task, "ag_task")) ag_abort("`task` must come from ag_task().", "gr_bad_setting")
  if (!inherits(config, "hr_config")) {
    ag_abort("`config` must come from hr_config().", "gr_bad_setting")
  }
  # Choose a profile once, using the requested model or the current default.
  client_model <- ag_client_model(client)
  initial <- model %ag||% config$values[["model.actor"]] %ag||% client_model
  # Kept to tell, for the setup events, what a chosen profile changed and
  # which settings came as arguments.
  config_given <- config
  args_given <- c(if (!is.null(model)) "model.actor", if (!is.null(sandbox)) "safety.sandbox")
  chosen <- ag_choose_profile(config, task, initial)
  config <- chosen$config
  # A profile can supply the actor. Check the model the loop will use.
  model <- model %ag||% config$values[["model.actor"]]
  info_model <- model %ag||% client_model
  client <- ag_client_transport(client, config$values)
  pre <- ag_preflight(client, config, sandbox, allow_uncapped, model = info_model,
                      approve_rules = approve_rules)
  # The configuration's options hold for the whole run: secret_guard refuses
  # a request that carries a credential's value, and mask_secrets masks keys
  # in the saved trace. offline_only is turned on for an offline client and
  # never off: a person's own switch stays on.
  # Before the configuration's own options are set, which it records itself.
  session_options <- hr_options_changed()
  old_opts <- hr_options(c(hr_config_options(config), list(offline_only = ag_offline_only(pre))))
  on.exit(hr_options(old_opts), add = TRUE)
  values <- config$values
  knowledge <- ag_knowledge_files(values[["knowledge.sources"]], pin = TRUE)
  # Before the run folder: an unknown set stops the run with nothing written.
  ag_run_allowlist(values)
  prompt_set <- attr(ag_run_prompts(values, isTRUE(config$automated)), "id")
  run_id <- sprintf("%s-%s-%s", task$id, format(Sys.time(), "%Y%m%d-%H%M%S"),
                    basename(tempfile(pattern = "")))
  run_dir <- ag_run_dir(run_dir)
  claim <- ag_run_claim(run_dir)
  on.exit(ag_run_release(claim), add = TRUE)
  meta <- list(run_id = run_id, task = unclass(task), config_hash = hr_config_hash(config),
               config_given_hash = hr_config_hash(config_given),
               profile = config$profile, sandbox = pre$sandbox, model = model %ag||% NA,
               offline = pre$offline, started = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
               harnessr = as.character(utils::packageVersion("harnessr")),
               prompt_set = prompt_set, session_options = session_options,
               caps_off = as.list(config$caps_off),
               caps_raised = as.list(config$caps_raised),
               safety_loosened = as.list(config$safety_loosened),
               model_may_set = isTRUE(config$values[["params.model_may_set"]]),
               profile_chosen = chosen$name, profile_by = chosen$by,
               deliver = if (identical(deliver, "branch")) "branch",
               uncapped = isTRUE(allow_uncapped) && !pre$offline &&
                 (!is.finite(config$values[["budget.max_usd"]] %ag||% Inf) || isTRUE(pre$unpriced)),
               # A dollar cap that is set but cannot act: the model has no
               # registered price, and a person allowed the run all the same.
               usd_cap_unenforced = isTRUE(pre$unpriced))
  # Tools another layer or package registered are named in the configuration
  # but versioned by whoever registered them, so the run keeps their versions.
  extra <- ag_extra_tools(values[["tools.extra"]],
                          ag_tool_profiles()[[ag_setting(values, "tools.catalog")]], values[["tools.omit"]])
  if (length(extra)) meta$extra_tools <- ag_extra_tool_record(extra)
  ag_write_json(meta, file.path(run_dir, "run.json"))
  saveRDS(config, file.path(run_dir, "config.rds"))
  ag_say_uncommitted(task$repo, task$ref)
  # A failure from here until the loop starts ends the run as an error with
  # a result.json, as a failure inside the loop does, instead of a throw that
  # leaves a run folder nothing can read.
  stage <- "sandbox"
  started_ok <- FALSE
  failed <- NULL
  sb <- NULL
  on.exit(if (!keep_sandbox && !is.null(sb)) sb$dispose(), add = TRUE)
  tryCatch({
    sb <- do.call(ag_sandbox, c(list(task$repo, ref = task$ref, kind = pre$sandbox),
                                ag_run_sandbox_args(pre$sandbox, values, list(...))))
    # The commit `ref` named when the run started: a resume or a replay
    # builds its sandbox from this commit, not from where `ref` points then.
    meta$base_commit <- sb$base
    ag_write_json(meta, file.path(run_dir, "run.json"))
    stage <- "prepare"
    stale <- ag_run_prepare(sb, task)
    if (length(stale)) {
      meta$removed <- stale
      ag_write_json(meta, file.path(run_dir, "run.json"))
    }
    # The sizes the sandbox ran with (a container's memory and CPU limits and
    # its machine's), so results from different machines can be compared.
    if (is.list(sb$resources)) {
      meta$sandbox_resources <- sb$resources
      ag_write_json(meta, file.path(run_dir, "run.json"))
    }
    tr <- hr_trace(run_id = run_id, governor = hr_config_governor(config), purpose = "agent run",
                   meta = list(task = task$id, config_hash = meta$config_hash))
    ag_run_begun(run_dir, tr)
    ag_log_setup(tr, config, config_given,
                 list(model.actor = model %ag||% ag_client_model(client), safety.sandbox = pre$sandbox),
                 args_given)
    ag_log_caps_off(tr, config)
    ag_log_unpriced(tr, pre, info_model)
    if (!is.null(chosen$name)) hr_trace_event(tr, "profile", name = chosen$name, by = chosen$by)
    ag_log_profile_fallback(tr, chosen)
    ag_log_thinking_dropped(tr, client, values)
    stage <- "instructions"
    messages <- ag_run_messages(task, sb, values, model)
    meta$instructions <- attr(messages, "instructions")
    stage <- "prepare"
    ctx <- ag_run_ctx(task, client, config, model, sb, tr, run_dir, approve,
                      approve_rules = approve_rules, knowledge = knowledge)
    meta$approve_rules <- ag_approve_record(approve_rules)
    meta$environment <- ag_run_environment(ctx, sb, info_model)
    ag_write_json(meta, file.path(run_dir, "run.json"))
    state <- ag_loop_state(messages)
    stage <- "baseline"
    if (isTRUE(values[["verifier.baseline"]])) state$baseline <- ag_run_baseline(ctx)
    started_ok <- TRUE
  }, error = function(e) {
    failed <<- ag_run_failed_early(run_dir, meta, task, stage, e)
  })
  if (!started_ok) return(failed)
  if (isTRUE(state$baseline$invalid)) {
    state$status <- "error"
    state$stop_reason <- "task_invalid"
  } else {
    ag_run_loop(state, ctx, values)
  }
  res <- ag_finish(state, ctx, task, config, run_dir, list(tr), meta)
  ag_auto_resume(res, state, given$client, values, pre$offline, allow_uncapped,
                 approve = approve, keep_sandbox = keep_sandbox, approve_rules = approve_rules,
                 sandbox_args = given$sandbox_args)
}

#' Say which tracked files of the repository have changes that are not
#' committed: a sandbox is made from a commit, so an agent does not see them.
#' Only for `ref` "HEAD": a person who names a commit has chosen what the agent
#' sees. When git cannot tell, nothing is said.
#' @noRd
ag_say_uncommitted <- function(repo, ref) {
  if (!identical(ref, "HEAD")) return(invisible(NULL))
  files <- tryCatch(ag_uncommitted(repo), error = function(e) character(0))
  if (!length(files)) return(invisible(NULL))
  shown <- paste(ag_valid_text(utils::head(files, 3L)), collapse = ", ")
  if (length(files) > 3L) shown <- paste0(shown, ", ...")
  message(sprintf(paste("%d tracked file(s) have changes that are not committed (%s). An agent starts",
                        "from the last commit and does not see them."), length(files), shown))
  invisible(NULL)
}

#' The tracked files that differ from the last commit, as `git status` has it:
#' the user's settings for line ends are given to git, so a file that only has
#' other line ends in the checkout is not named. The repository is only read: no
#' lock is taken, and no hook, file monitor or filter of its settings is run.
#' Without its filter, a file with a `filter` attribute (Git LFS sets one)
#' cannot be compared with the commit. It is named only when that is known
#' without its contents: a staged change, or a file that is gone.
#' @noRd
ag_uncommitted <- function(repo) {
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  top <- ag_git(c("-C", repo, "rev-parse", "--show-toplevel"))
  pre <- c("-C", top, ag_line_ends(top), "--no-optional-locks", "-c", "core.fsmonitor=false",
           "-c", paste0("core.hooksPath=", null_device))
  # `git diff` writes the index when it finds a file that was only touched, and
  # `git status` without its optional lock does not.
  got <- ag_with_env(c(HARNESSR_GIT_EMPTY = "", HARNESSR_GIT_FALSE = "false"),
                     ag_git_z(c(pre, ag_filters_off(top), "status", "--porcelain", "-z", "--no-renames",
                                "--untracked-files=no", "--ignore-submodules=all"),
                              machine_attributes = TRUE))
  if (!length(got)) return(character(0))
  # The first letter is of the index, the second of the checkout.
  files <- ag_status_names(got)
  known <- grepl("^([^ ]|.D)", got, useBytes = TRUE)
  files[known | !ag_have_filter(pre, files)]
}

#' Options for git that empty every filter the settings of the checkout `top`
#' name. `-c` ends a setting's name at the first equals sign, so a filter with
#' one in its name is given with `--config-env`, which ends it at the last. A
#' git older than 2.31 refuses that option, and then runs nothing.
#' @noRd
ag_filters_off <- function(top) {
  # git ends with an error when no setting matches.
  set <- tryCatch(ag_git_z(c("-C", top, "config", "-z", "--name-only", "--get-regexp",
                             "^filter[.].*[.](clean|smudge|process|required)$")),
                  ag_sandbox_error = function(e) character(0))
  unlist(lapply(unique(set), function(key) {
    no <- grepl("[.]required$", key)
    if (!grepl("=", key, fixed = TRUE)) return(c("-c", paste0(key, "=", if (no) "false")))
    paste0("--config-env=", key, "=", if (no) "HARNESSR_GIT_FALSE" else "HARNESSR_GIT_EMPTY")
  }))
}

#' Which of `files`, named from the top of the checkout, have a `filter`
#' attribute. `pre` are the options for git that say which checkout.
#' @noRd
ag_have_filter <- function(pre, files) {
  size <- nchar(ag_shell_arg(ag_native_names(files)), "bytes") + 1
  value <- lapply(split(files, ag_size_groups(size, 24000)), function(part) {
    # Three parts for each file: its name, "filter" and the value.
    got <- ag_git_z(c(pre, "check-attr", "-z", "filter", "--", part), machine_attributes = TRUE)
    got[3L * seq_along(part)]
  })
  !unlist(value, use.names = FALSE) %in% c("unspecified", "unset")
}

#' Give the trace of a run to the agent step that asked for it, if one did. Runs
#' within that run have folders of their own, and are not its.
#' @noRd
ag_run_begun <- function(run_dir, tr) {
  asked <- ag_state$run_begun
  same <- function(x) normalizePath(x, winslash = "/", mustWork = FALSE)
  if (!is.null(asked) && identical(same(asked$dir), same(run_dir))) asked$tell(tr)
}

#' `deliver` checked: "patch" or "branch".
#' @noRd
ag_check_deliver <- function(deliver) {
  tryCatch(match.arg(deliver, c("patch", "branch")), error = function(e) {
    ag_abort("`deliver` must be \"patch\" or \"branch\".", "gr_bad_setting")
  })
}

#' Resume a run that ended in a failure that may pass, up to
#' loop.auto_resume times. Only state$transient starts one: a denial, a
#' guard, a cap, a failed gate, a stop a person asked for and an error of
#' harnessr's own never do. Each resume is ag_resume()'s own, with the caps
#' less what the run has used. A real provider is given time first: 30
#' seconds, then 60, then 120. A request to stop ends the wait. It is left
#' for the resumed loop to find, which sends nothing and ends the run
#' "stopped", so a person can resume it.
#' @noRd
ag_auto_resume <- function(res, state, client, values, offline, allow_uncapped, approve = NULL,
                           keep_sandbox = FALSE, approve_rules = NULL, sandbox_args = list()) {
  limit <- as.integer(ag_setting(values, "loop.auto_resume"))
  n <- 0L
  while (n < limit && identical(res$status, "error") && ag_is_string(state$transient)) {
    n <- n + 1L
    if (!isTRUE(offline)) ag_auto_wait(30 * 2^(n - 1L), res$run_dir)
    why <- sprintf("resumed by itself after a failure of the %s (%d of at most %d)",
                   if (identical(state$transient, "api")) "provider" else "sandbox", n, limit)
    # A failure to resume (the sandbox still cannot be built) leaves the
    # result there was, which a person can resume.
    got <- tryCatch(do.call(ag_resume_once, c(
      list(res$run_dir, client, allow_uncapped = allow_uncapped, approve = approve,
           keep_sandbox = keep_sandbox, approve_rules = approve_rules, auto = why),
      sandbox_args)), error = function(e) {
        warning(sprintf("The run could not resume by itself: %s", conditionMessage(e)),
                call. = FALSE)
        NULL
      })
    if (is.null(got)) break
    res <- got$res
    state <- got$state
  }
  res
}

#' Whether a person asked the run in `run_dir` to stop: the STOP file of its
#' folder, or the watch the session is under.
#' @noRd
ag_stop_asked <- function(run_dir) {
  file.exists(file.path(run_dir, "STOP")) || hr_stop_requested()
}

#' Wait `seconds` before a run resumes by itself, or until it is asked to
#' stop.
#' @noRd
ag_auto_wait <- function(seconds, run_dir) {
  until <- Sys.time() + seconds
  while (!ag_stop_asked(run_dir)) {
    left <- as.numeric(difftime(until, Sys.time(), units = "secs"))
    if (left <= 0) break
    Sys.sleep(min(1, left))
  }
  invisible(NULL)
}

#' What a run ran with besides its configuration, so two runs with the same
#' configuration hash can be told apart when something under them changed:
#' the tools' definitions as the model saw them (hashed), the image of a
#' container sandbox (its id), the model's prices and their month, and the
#' versions of harnessr and R. result.json adds the model the provider says
#' served the run and hashes all of it as `environment_hash`.
#' @noRd
ag_run_environment <- function(ctx, sb, model) {
  info <- tryCatch(suppressWarnings(hr_model_info(model %ag||% "")), error = function(e) NULL)
  price <- function(nm) as.numeric(info[[nm]] %ag||% NA_real_)
  list(tools_hash = hr_hash(ctx$tools),
       image_id = if (is.list(sb$resources)) sb$resources$image_id %ag||% NA else NA,
       # hr_model_info() names the prices without the "_per_1m" that
       # hr_models() adds; reading those names recorded every price as NA.
       prices = list(input_usd_per_1m = price("input_usd"),
                     output_usd_per_1m = price("output_usd"),
                     cached_input_usd_per_1m = price("cached_input_usd"),
                     cache_write_usd_per_1m = price("cache_write_usd"),
                     as_of = as.character(info$as_of %ag||% NA)),
       harnessr = as.character(utils::packageVersion("harnessr")),
       r = paste(R.version$major, R.version$minor, sep = "."),
       knowledge_hash = ag_knowledge_hash(ctx$knowledge %ag||% character(0)),
       knowledge_format = 2L)
}

#' The settings of a run that differ from the reference configuration (the
#' "automated" profile's values): a data frame of setting, value and
#' reference, values written as text.
#' @noRd
ag_settings_changed <- function(config) {
  ref <- hr_config("automated")$values
  v <- config$values
  txt <- function(x) {
    if (is.null(x)) return("none")
    if (is.list(x)) {
      if (!length(x)) return("none")
      return(paste(sprintf("%s=%s", names(x), vapply(x, function(e) paste(ag_value_text(e), collapse = " "),
                                                     "")), collapse = ", "))
    }
    if (!length(x)) "none" else paste(ag_value_text(x), collapse = ", ")
  }
  keys <- sort(union(names(v), names(ref)), method = "radix")
  keys <- keys[!vapply(keys, function(k) identical(v[[k]], ref[[k]]), logical(1))]
  data.frame(setting = keys, value = vapply(keys, function(k) txt(v[[k]]), ""),
             reference = vapply(keys, function(k) txt(ref[[k]]), ""),
             stringsAsFactors = FALSE, row.names = NULL)
}

#' The workspace path of the scratch file: its name under .harnessr/, which
#' the patch leaves out. Only a plain file name is accepted.
#' @noRd
ag_scratch_rel <- function(name) {
  if (!ag_is_string(name) || !grepl("^[A-Za-z0-9_][A-Za-z0-9_.-]*$", name)) {
    ag_abort("`scratch.file` must be a plain file name, such as \"notes.md\".",
             "gr_bad_setting")
  }
  file.path(".harnessr", name)
}

#' The scratch file's text, or NULL when there is none. The harness reads
#' it itself, not through a tool, so a link the model put at `.harnessr` or
#' at the file is not followed: it could name a file outside the workspace,
#' whose text would be copied into the run folder. A file that cannot be
#' read as text (it holds a NUL byte) is NULL too.
#' @noRd
ag_scratch_text <- function(sb, name) {
  if (is.null(name)) return(NULL)
  rel <- ag_scratch_rel(name)
  p <- file.path(sb$root, rel)
  for (q in c(dirname(p), p)) {
    link <- ag_readlink(q)
    if (!is.na(link) && nzchar(link)) return(NULL)
  }
  if (!file.exists(p) || dir.exists(p)) return(NULL)
  tryCatch({
    txt <- rawToChar(readBin(p, "raw", file.size(p)))
    Encoding(txt) <- "UTF-8"
    txt
  }, error = function(e) NULL)
}

#' Put back, in the new sandbox of a resumed run, what the run kept under
#' .harnessr/ in its workspace: the model's notes (scratch.file) and the
#' full text of every tool output that was cut. The checkpoint's patch
#' leaves that folder out on purpose, but the conversation still names the
#' files. The notes come from the checkpoint, or from scratch.md for a
#' checkpoint saved before it held them; the cut outputs from the run
#' folder's spill/. Written with sb$write(), so a container sees them.
#' @noRd
ag_restore_harness_files <- function(sb, cp, run_dir, name) {
  if (!ag_spill_is_real(sb$root)) return(invisible(NULL))
  if (!is.null(name)) {
    notes <- cp$scratch
    kept <- file.path(run_dir, "scratch.md")
    if (is.null(notes) && file.exists(kept)) notes <- readBin(kept, "raw", file.size(kept))
    if (length(notes)) sb$write(ag_scratch_rel(name), notes)
  }
  spilled <- ag_list_files(file.path(run_dir, "spill"), full.names = TRUE)
  for (f in spilled[!dir.exists(spilled)]) {
    sb$write(paste0(ag_spill_rel, "/", basename(f)), readBin(f, "raw", file.size(f)))
  }
  invisible(NULL)
}

#' The segments of a run's context when it ended, one row each: its place,
#' role, source tag and tokens. The tokens of a message cover its content
#' and the name and arguments of the tool calls it carries, as the loop
#' counts a context: an assistant message that only calls a tool has no
#' content, and the file it writes is in the call.
#' @noRd
ag_segments <- function(messages, model = NULL) {
  messages <- ag_tag_sources(messages)
  data.frame(
    index = seq_along(messages),
    role = vapply(messages, function(m) m$role %ag||% "user", ""),
    source = vapply(messages, function(m) m$source %ag||% "", ""),
    tokens = vapply(messages, function(m) {
      as.integer(hr_count_tokens(ag_segment_text(m), model = model) +
                   (m[["thinking", exact = TRUE]]$tokens %ag||% 0L))
    }, 0L),
    stringsAsFactors = FALSE)
}

#' The text of one message that its token count covers: the content, then
#' each tool call's name and arguments.
#' @noRd
ag_segment_text <- function(m) {
  txt <- paste(as.character(unlist(m$content)), collapse = "\n")
  calls <- m[["tool_calls", exact = TRUE]]
  if (!length(calls)) return(txt)
  paste(c(txt, vapply(calls, function(cl) {
    paste(as.character(cl$name %ag||% ""), paste(as.character(unlist(cl$arguments)), collapse = " "))
  }, character(1))), collapse = "\n")
}

#' The registered profile a run uses, chosen once before it starts: by the
#' rules table when controller.mode is "rules" and a rule matches the task's
#' family and size, otherwise by the objective. A list of the configuration
#' to run with, the profile's `name` (NULL for none) and `by`.
#' @noRd
ag_choose_profile <- function(config, task, model) {
  v <- config$values
  name <- NULL
  by <- NULL
  if (identical(v[["controller.mode"]], "rules")) {
    rules <- ag_setting(v, "controller.rules")
    fam <- task$family %ag||% ""
    keys <- c(if (!is.null(task$size)) paste0(fam, ":", task$size), fam, "*")
    hit <- intersect(keys, names(rules))
    if (length(hit)) {
      name <- as.character(rules[[hit[1]]])
      by <- "rules"
    }
  }
  goal <- ag_setting(v, "objective.goal")
  if (is.null(name)) {
    name <- hr_profile_choose(model, task$family, goal,
                              ag_setting(v, "objective.max_quality_loss"))
    if (!is.null(name)) by <- "objective"
  }
  if (is.null(name)) {
    # An objective other than the reference with no profile to use: the run
    # uses the reference settings, and says so.
    fallback <- if (!identical(goal, "quality")) {
      list(objective = goal, model = model %ag||% "", family = task$family %ag||% "",
           max_quality_loss = ag_setting(v, "objective.max_quality_loss"))
    }
    return(list(config = config, name = NULL, by = NULL, fallback = fallback))
  }
  list(config = hr_config_profile_apply(config, name), name = name, by = by)
}

#' Record, and warn about once per session for each objective, model and
#' task family, a run whose objective asked for a profile when none was
#' registered within its quality loss: it runs with the reference settings.
#' @noRd
ag_log_profile_fallback <- function(tr, chosen) {
  fb <- chosen$fallback
  if (is.null(fb)) return(invisible(NULL))
  why <- sprintf(paste0("no profile is registered for objective \"%s\" on model '%s' and ",
                        "task family '%s' within a quality loss of %s; the run uses the ",
                        "reference settings"),
                 fb$objective, fb$model, fb$family, format(fb$max_quality_loss))
  hr_trace_event(tr, "profile", name = "none", by = "objective", objective = fb$objective,
                 reason = why)
  key <- paste(fb$objective, fb$model, fb$family, sep = "|")
  if (!key %in% ag_state$warned_fallback) {
    ag_state$warned_fallback <- c(ag_state$warned_fallback, key)
    warning(structure(class = c("ag_profile_fallback", "warning", "condition"), list(
      message = paste0("objective.goal: ", why, "."), call = NULL)))
  }
  invisible(NULL)
}

#' Record, and warn about once per session for each API, a run whose
#' model.thinking asks for something its client cannot send: thinking is a
#' Messages API field, so any other client's requests go without it.
#' @noRd
ag_log_thinking_dropped <- function(tr, client, values) {
  thinking <- ag_setting(values, "model.thinking")
  api <- if (is.list(client)) client[["api", exact = TRUE]]
  if (identical(thinking, "auto") || identical(api, "messages")) return(invisible(NULL))
  api <- if (is.character(api) && length(api) == 1L) api else "unknown"
  why <- sprintf(paste0("model.thinking = \"%s\" is not sent: the client's API is \"%s\", ",
                        "and only the Messages API takes it. Use model.effort instead"),
                 thinking, api)
  hr_trace_event(tr, "guard", guard = "thinking", outcome = "dropped", reason = why,
                 config_key = "model.thinking")
  if (!api %in% ag_state$warned_thinking) {
    ag_state$warned_thinking <- c(ag_state$warned_thinking, api)
    warning(structure(class = c("ag_thinking_dropped", "warning", "condition"), list(
      message = paste0(why, "."), call = NULL)))
  }
  invisible(NULL)
}

#' The settings a run records as setup events at its start, in order. Later
#' features append theirs.
#' @noRd
.ag_setup_keys <- c("model.actor", "model.effort", "model.thinking", "model.thinking_history",
                    "loop.kind",
                    "tools.catalog", "tools.extra", "tools.view_unchanged",
                    "context.strategy", "context.trigger_fraction", "verifier.kind",
                    "repair.rounds", "safety.sandbox", "budget.max_steps", "budget.max_usd",
                    "budget.max_wall_clock_s", "budget.max_calls", "budget.max_tokens",
                    "oversight.self_confidence")

#' A setting's value as one line of text for a setup event.
#' @noRd
ag_setup_text <- function(v) {
  if (is.null(v) || !length(v)) return("none")
  if (is.numeric(v) && length(v) == 1L && is.infinite(v)) return("off")
  if (is.list(v)) v <- ag_plain_numbers(unlist(v, use.names = FALSE))
  paste(ag_value_text(v, trim = TRUE), collapse = ",")
}

#' Values as text for the record: a number to 15 digits, by itself so that it
#' is not padded, and the same whatever the session's number options are.
#' `...` goes to format() for anything else.
#' @noRd
ag_value_text <- function(v, ...) {
  if (is.numeric(v) && !is.object(v)) return(ag_plain_numbers(vapply(v, format, "", digits = 15)))
  ag_plain_numbers(format(v, ...))
}

#' Record the settings a run starts with as setup events, before its first
#' request: each with its value and where it came from. `resolved` holds
#' values the run worked out itself (the model, the sandbox kind) and
#' `args` the settings given as arguments of the call that started it.
#' @noRd
ag_log_setup <- function(tr, config, given, resolved = list(), args = character(0)) {
  keys <- .ag_setup_keys
  if (!is.null(config$values[["repair.policy"]]) &&
      !identical(config$values[["repair.policy"]], "fixed")) {
    keys <- c(keys, "repair.policy", "repair.patience", "repair.proposals")
  }
  if (identical(config$values[["repair.strategy"]], "fresh")) keys <- c(keys, "repair.strategy")
  if (!is.null(config$values[["model.initial_output_tokens"]])) {
    keys <- c(keys, "model.initial_output_tokens")
  }
  defaults <- hr_config("laptop")$values
  for (i in seq_along(keys)) {
    k <- keys[[i]]
    v <- if (k %in% names(resolved)) resolved[[k]] else config$values[[k]]
    source <- if (k %in% args) {
      "argument"
    } else if (k %in% (config$given %ag||% character(0))) {
      "config"
    } else if (!identical(config$values[[k]], given$values[[k]])) {
      "profile"
    } else if (k %in% names(config$overlay)) {
      "overlay"
    } else if (identical(config$values[[k]], defaults[[k]])) {
      "default"
    } else {
      "preset"
    }
    fields <- list(tr, "setup", key = k, value = ag_setup_text(v), source = source)
    if (i == 1L) fields$n_keys <- length(keys)
    do.call(hr_trace_event, fields)
  }
  invisible(tr)
}

#' Write each cap the configuration switches off, each an overlay raised and
#' each safety setting looser than its default to the trace, so the decision
#' log lists it.
#' @noRd
ag_log_caps_off <- function(tr, config) {
  for (k in config$caps_off) {
    hr_trace_event(tr, "cap", limit = k, value = "off", actor = "user",
                   reason = "switched off in the run configuration", config_key = k)
  }
  for (k in config$caps_raised) {
    hr_trace_event(tr, "cap", limit = k, value = "raised", actor = "harness",
                   reason = "a model's overlay raised it above the profile's value",
                   config_key = k)
  }
  for (k in config$safety_loosened) {
    hr_trace_event(tr, "cap", limit = k, value = "loosened", actor = "user",
                   reason = "a safety setting looser than its default", config_key = k)
  }
  invisible(tr)
}

#' The calls of a run that someone was asked about, over every segment:
#' action, rule, decision, who answered and why it was asked. NULL for none.
#' @noRd
ag_run_approvals <- function(traces) {
  out <- list()
  for (tr in traces) for (s in tr$steps) {
    d <- s$detail
    if (!identical(s$label, "event.policy") || is.null(d$decided_by)) next
    out[[length(out) + 1L]] <- list(call_id = d$call_id %ag||% NA, action = d$action,
                                    rule = d$rule, decision = d$decision,
                                    decided_by = d$decided_by, reason = d$reason %ag||% "")
    if (!is.null(d$rule_id)) out[[length(out)]]$rule_id <- d$rule_id
  }
  if (length(out)) out
}

#' The models the provider says served a run's calls, over every segment.
#' @noRd
ag_served_models <- function(traces) {
  out <- unlist(lapply(traces, function(t) {
    d <- tryCatch(as.data.frame(t), error = function(e) NULL)
    if (is.null(d) || !"served_model" %in% names(d)) return(character(0))
    d$served_model[!is.na(d$served_model)]
  }), use.names = FALSE)
  sort(unique(as.character(out)))
}

#' End a run that failed before its loop started: result.json says so, with
#' `error_kind` naming the stage (sandbox, prepare, instructions or
#' baseline), so an experiment records it and a person can see why, and so
#' does the report.
#' @noRd
ag_run_failed_early <- function(run_dir, meta, task, stage, e) {
  result <- list(run_id = meta$run_id, task = task$id, status = "error",
                 meaning = unname(ag_terminal_states()["error"]),
                 stop_reason = sprintf("%s failed: %s", stage, conditionMessage(e)),
                 error_kind = stage, failure_kind = "other", steps = 0L, calls = 0L, spent_usd = 0, rounds = list(),
                 verdict = NA, denials = 0L, patch_lines = 0L, applied = FALSE, resumes = 0L,
                 config_hash = meta$config_hash, sandbox = meta$sandbox, model = meta[["model"]],
                 finished = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
                 # A run with a cap off says so in its report, whatever its end.
                 caps_off = unique(c(as.character(unlist(meta$caps_off)),
                                     if (isTRUE(meta$usd_cap_unenforced)) "budget.max_usd")),
                 caps_raised = as.character(unlist(meta$caps_raised)),
                 safety_loosened = as.character(unlist(meta$safety_loosened)))
  ag_write_json(result, file.path(run_dir, "result.json"))
  out <- structure(c(result, list(patch = "", run_dir = run_dir, trace = NULL)), class = "ag_result")
  ag_write_report(out)
  out
}

#' The `error_kind` of a run that failed before its loop started: the stages
#' of ag_run_failed_early().
#' @noRd
.ag_early_stages <- c("sandbox", "prepare", "instructions", "baseline")

#' Write the report of a finished run into its folder. A page that cannot be
#' written is a warning: the run has its result.
#' @noRd
ag_write_report <- function(result) {
  tryCatch(ag_report(result, file.path(result$run_dir, "report.html")), error = function(e) {
    warning(sprintf("The run's report could not be written: %s", conditionMessage(e)),
            call. = FALSE)
  })
  invisible(NULL)
}

#' The baseline: the tests that decide the run, on the workspace before the
#' model touches it, which is put back as it was afterwards. Hidden tests
#' that already pass there make the task invalid: the run could pass without
#' changing anything.
#' @noRd
ag_run_baseline <- function(ctx) {
  if (is.null(ctx$test_argv)) return(NULL)
  sb <- ctx$sandbox
  hidden <- length(ctx$hidden) > 0L
  run <- function() sb$exec(ctx$test_argv, timeout = ctx$timeout, parse = "testthat")
  res <- ag_exec_tidy(sb, if (hidden) ag_with_hidden(sb, ctx$hidden, run()) else run())
  verdict <- hr_tests_verdict(res)
  # Tests can rewrite the repository's files. What they did is not the
  # model's work: the run starts from the workspace as it was before them.
  sb$reset(sb$start %ag||% "")
  invalid <- hidden && identical(verdict$status, "passed")
  hr_trace_event(ctx$trace, "guard", guard = "baseline", outcome = verdict$status,
                 detail = verdict$detail, invalid = invalid)
  list(status = verdict$status, detail = verdict$detail,
       which = if (hidden) "hidden" else "visible", invalid = invalid)
}

#' Check, before anything starts, that a run is safe to start: the sandbox
#' kind for this client, and a dollar cap when the client is a real model.
#' Returns the sandbox kind, whether the client is offline, and the models
#' the run may ask whose cost the cap cannot hold.
#' @noRd
ag_preflight <- function(client, config, sandbox = NULL, allow_uncapped = FALSE, model = NULL,
                         approve_rules = NULL) {
  values <- config$values
  if (!is.null(values[["scratch.file"]])) ag_scratch_rel(values[["scratch.file"]])
  # A configuration read from a file may name a verifier this session lacks.
  named <- setdiff(c(values[["verifier.kind"]], values[["verifier.extra"]]), "tests")
  if (length(lost <- setdiff(named, hr_modules("verifier")$name))) {
    ag_abort(sprintf(paste("The configuration names a verifier that is not registered in this",
                           "session: %s. Register it before the run."),
                     paste(lost, collapse = ", ")), "gr_bad_setting")
  }
  offline <- ag_offline_client(client)
  # A person's own offline switch holds for a run as for any call: refused
  # here, before a sandbox is made, as the first request would be.
  if (!offline && isTRUE(hr_options("offline_only"))) {
    ag_abort(paste0("hr_options(offline_only = TRUE) is on, so a run with a client that calls a ",
                    "real model was refused before it started: while it is on, only mock, ",
                    "script and replay clients answer. Set hr_options(offline_only = FALSE) to ",
                    "run it."), c("hr_offline_only", "gr_bad_setting"))
  }
  kind <- sandbox %ag||% ag_setting(values, "safety.sandbox")
  if (identical(kind, "auto")) kind <- if (offline) "copy" else "container"
  entry <- ag_entry("sandboxes", kind, "sandbox")
  # A registered kind says of itself that it isolates. Naming it in a
  # configuration, which a file or a model may have written, is not enough:
  # the person who starts the run names it too.
  if (!kind %in% c("container", "copy") && !identical(sandbox, kind)) {
    ag_abort(sprintf(paste0("safety.sandbox names '%s', a sandbox registered in this session. ",
                            "Pass sandbox = \"%s\" to ag_run() as well to run in it."),
                     kind, kind), "ag_unsafe")
  }
  if (!offline && !isTRUE(entry$isolates)) {
    ag_abort(sprintf(paste0("The '%s' sandbox does not stop network use or reads outside the ",
                            "workspace, so it runs offline clients only. A real model needs ",
                            "sandbox = \"container\"."), kind), "ag_unsafe")
  }
  no_price <- character(0)
  if (!offline) {
    usd <- values[["budget.max_usd"]]
    if ((is.null(usd) || !is.finite(usd)) && !isTRUE(allow_uncapped)) {
      ag_abort(paste("A run with a real model needs a dollar cap: set budget.max_usd in the",
                     "configuration, or pass allow_uncapped = TRUE to run without one."),
               "ag_unsafe")
    }
    # A dollar cap holds only what can be priced: a model with no registered
    # price is sent every request whatever the cap says, so the cap is off
    # in effect, and only a person may run that way.
    if (is.numeric(usd) && length(usd) == 1L && is.finite(usd)) {
      no_price <- Filter(ag_model_unpriced, ag_run_models(values, model, approve_rules))
    }
    if (length(no_price) && !isTRUE(allow_uncapped)) {
      ag_abort(sprintf(paste0("Model %s has no registered price, so budget.max_usd cannot hold ",
                              "what the run costs. Register its prices with hr_register_model(",
                              "input_usd =, output_usd =), or pass allow_uncapped = TRUE to run ",
                              "with a dollar cap that does not act."),
                       paste0("'", no_price, "'", collapse = " and ")), "ag_unsafe")
    }
  }
  list(sandbox = kind, offline = offline, unpriced = length(no_price) > 0L, no_price = no_price)
}

#' The models a run may ask: the actor's; model.summarizer's, unless the
#' context strategy is one that writes no summary; and the reviewer's of the
#' approval list, when its client asks a real model.
#' @noRd
ag_run_models <- function(values, model, approve_rules = NULL) {
  no_summary <- c("none", "clear_tool_outputs", "state_snapshot")
  reviewer <- approve_rules$reviewer
  unique(c(model,
           if (!ag_setting(values, "context.strategy") %in% no_summary) values[["model.summarizer"]],
           if (!is.null(reviewer) && !ag_offline_client(reviewer)) approve_rules$reviewer_model))
}

#' The value of offline_only for a run: on for an offline client, and on
#' when the session already has it on. A run never turns it off.
#' @noRd
ag_offline_only <- function(pre) {
  isTRUE(pre$offline) || isTRUE(hr_options("offline_only"))
}

#' Whether `model` is a model with no registered price. FALSE when there is
#' no model name to look up.
#' @noRd
ag_model_unpriced <- function(model) {
  if (!ag_is_string(model)) return(FALSE)
  info <- tryCatch(suppressWarnings(hr_model_info(model)), error = function(e) NULL)
  if (is.null(info)) return(TRUE)
  price <- suppressWarnings(as.numeric(c(info$input_usd %ag||% NA_real_,
                                         info$output_usd %ag||% NA_real_)))
  anyNA(price)
}

#' Record that the run's dollar cap does not act, as a choice a person made
#' (allow_uncapped = TRUE on a model with no price), so the decision log
#' lists it with the caps that are off.
#' @noRd
ag_log_unpriced <- function(tr, pre, model) {
  if (!isTRUE(pre$unpriced)) return(invisible(tr))
  hr_trace_event(tr, "cap", limit = "budget.max_usd", value = "not enforced", actor = "user",
                 reason = sprintf(paste("model %s has no registered price, and the run was",
                                        "allowed with allow_uncapped = TRUE"),
                                  paste0("'", pre$no_price %ag||% model %ag||% "", "'",
                                         collapse = " and ")),
                 config_key = "budget.max_usd")
  invisible(tr)
}

#' Whether what a trace's requests cost is unknown: a client that calls a
#' real model was asked for a model with no registered price. An offline
#' client's calls cost nothing whatever the model is called.
#' @noRd
ag_spend_unknown <- function(tr, client) {
  if (ag_offline_client(client)) return(FALSE)
  cost <- tryCatch(suppressWarnings(hr_trace_cost(tr)), error = function(e) NULL)
  !is.null(cost) && NROW(cost) > 0L && anyNA(cost$usd)
}

#' The file a run segment's trace is kept in: trace.json for the first,
#' trace-resume-<n>.json for the n-th resume.
#' @noRd
ag_trace_file <- function(segment = 0L) {
  segment <- as.integer(segment %ag||% 0L)
  if (segment > 0L) sprintf("trace-resume-%d.json", segment) else "trace.json"
}

#' The run folder a person named, made if it is new. It must be new or empty.
#' There is no default: a package may not write to a home folder unasked, and
#' in a temporary folder the record of a paid run would go when R closes.
#' @noRd
ag_run_dir <- function(run_dir) {
  if (!ag_is_string(run_dir)) {
    ag_abort(paste0("Give `run_dir`, one folder path for the run's record, such as ",
                    "run_dir = \"runs/first\". Nothing was sent or written."), "gr_bad_setting")
  }
  if (dir.exists(run_dir) && length(ag_list_files(run_dir, all.files = TRUE, no.. = TRUE))) {
    ag_abort(sprintf("The run folder '%s' is not empty.", run_dir), "gr_bad_setting")
  }
  dir.create(file.path(run_dir, "spill"), recursive = TRUE, showWarnings = FALSE)
  normalizePath(run_dir, winslash = "/")
}

#' Claim the run folder `run_dir` for this process, or stop with class
#' ag_run_busy when another may be at work there. The claim is a folder,
#' `.running`, with one file: its name holds the machine, the process and a
#' name of its own, and its text the run folder. It is put in place whole, by
#' one rename, which fails when there is one. Returns the file, for
#' ag_run_release().
#' @noRd
ag_run_claim <- function(run_dir) {
  run_dir <- normalizePath(run_dir, winslash = "/")
  path <- file.path(run_dir, ".running")
  held <- ag_list_files(path, all.files = TRUE, no.. = TRUE)
  if (length(held) == 1L && ag_run_owner_gone(file.path(path, held), run_dir)) {
    ag_run_release(file.path(path, held))
  }
  tmp <- ag_temp_path(".running-", dir = run_dir)
  on.exit(unlink(tmp, recursive = TRUE, expand = FALSE), add = TRUE)
  own <- paste(ag_run_host(), Sys.getpid(), basename(tmp), sep = "_")
  if (!dir.create(tmp, showWarnings = FALSE)) {
    ag_abort(sprintf("Could not write to the run folder '%s'.", run_dir))
  }
  writeLines(ag_enc2utf8(run_dir), file.path(tmp, own), useBytes = TRUE)
  if (!isTRUE(suppressWarnings(file.rename(tmp, path)))) {
    ag_abort(sprintf(paste0("The run in '%s' is going on in another process, or was started on ",
                            "another machine. Two processes would each spend what is left of its ",
                            "caps. Wait for it, or stop it with a file named STOP in the folder. If ",
                            "you know that process is dead, delete '%s' and try again."),
                     run_dir, path), "ag_run_busy")
  }
  ag_state$claims <- c(ag_state$claims, own)
  file.path(path, own)
}

#' Give up a claim of ag_run_claim(). Only who removes its file removes the
#' folder, and only while that is empty: on Unix another process's claim can
#' take the place of an empty folder at once, and must be left alone.
#' @noRd
ag_run_release <- function(claim) {
  ag_state$claims <- setdiff(ag_state$claims, basename(claim))
  if (isTRUE(suppressWarnings(file.remove(claim)))) {
    if (identical(.Platform$OS.type, "windows")) {
      # file.remove() removes no folder here. No rename takes the place of a
      # folder either, an empty one included, so this one is still ours.
      unlink(dirname(claim), recursive = TRUE, expand = FALSE)
    } else {
      # This fails on a folder that is not empty.
      suppressWarnings(file.remove(dirname(claim)))
    }
  }
  invisible(NULL)
}

#' The machine's name, hashed: a run folder may be shared.
#' @noRd
ag_run_host <- function() hr_hash(unname(Sys.info()[["nodename"]]))

#' Whether the process that made the claim `file` is known not to be at work
#' in `run_dir`: it is dead, or the claim came with a copy of another folder.
#' @noRd
ag_run_owner_gone <- function(file, run_dir) {
  made_for <- tryCatch(readLines(file, warn = FALSE, encoding = "UTF-8"), error = function(e) NULL)
  # The two processes may not have the same locale.
  if (length(made_for) == 1L && !identical(ag_enc2utf8(made_for), ag_enc2utf8(run_dir))) return(TRUE)
  who <- strsplit(basename(file), "_", fixed = TRUE)[[1]]
  pid <- suppressWarnings(as.integer(who[2]))
  if (length(who) != 3L || is.na(pid) || pid < 1L || !identical(who[1], ag_run_host())) return(FALSE)
  # A dead process may have had the number this one has now.
  if (pid == Sys.getpid()) return(!basename(file) %in% ag_state$claims)
  if (!identical(.Platform$OS.type, "windows")) return(identical(tools::pskill(pid, 0L), FALSE))
  # On Windows pskill() ends the process whatever the signal.
  said <- tryCatch(suppressWarnings(ag_run_program(
    "tasklist", c("/NH", "/FO", "CSV", "/FI", shQuote(paste("PID eq", pid), type = "cmd")),
    stdout = TRUE, stderr = FALSE)), error = function(e) NULL)
  length(said) > 0L && is.null(attr(said, "status")) &&
    !any(grepl(paste0("\"", pid, "\""), said, fixed = TRUE))
}

#' Write `x` as pretty JSON. The file is written beside `path` and renamed
#' over it, so a run killed here leaves the old file or the new one whole.
#' @noRd
ag_write_json <- function(x, path) {
  tmp <- file.path(dirname(path), paste0(".", basename(path)))
  writeLines(jsonlite::toJSON(ag_marked(x), auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null",
                              digits = NA), tmp, useBytes = TRUE)
  if (!file.rename(tmp, path)) ag_abort(sprintf("Could not write '%s'.", path))
  invisible(path)
}

#' The record of the tools offered through tools.extra: name, version and
#' description, kept in run.json and compared on resume.
#' @noRd
ag_extra_tool_record <- function(extra) {
  lapply(extra, function(n) {
    e <- ag_entry("tools", n, "tool")
    list(name = n, version = e$version %ag||% "", description = e$tool$description)
  })
}

#' What a configuration names and does not hold: the tools of `tools.extra`,
#' each with its definition, and the id of a prompt set, the verifiers, context
#' strategy, loop and sandbox you registered. A module is known by the hash of
#' its code and the values it reads, taken when it was registered, and by its
#' version. The name is all that hr_config_hash() covers. NULL when it names
#' none; one not registered yet is left out. What ships with the package is
#' left out too: it never changes in a session.
#' @noRd
ag_config_code <- function(values) {
  # Both, as a step's fingerprint has: a version left as it was while the code
  # changed does not make it the same work.
  code_id <- function(e) list(version = e$version %ag||% NA_character_, code = e$code)
  tools <- ag_state$tools[intersect(as.character(values[["tools.extra"]]), names(ag_state$tools))]
  tools <- lapply(unname(tools), function(e) list(tool = unclass(e$tool), id = code_id(e)))
  set <- values[["prompts.set"]]
  own <- if (ag_is_string(set)) ag_state$prompt_sets[[set]]
  # The core's modules, as hr_modules() lists them. A built-in one has no
  # code. The gate's own "tests" is no registered verifier.
  core <- function(kind, names) {
    m <- hr_modules(kind)
    m <- m[m$name %in% names & !is.na(m$code), , drop = FALSE]
    stats::setNames(lapply(seq_len(nrow(m)), function(i) code_id(m[i, ])), m$name)
  }
  # The agent layer's. Only a module registered by a person has a contract.
  agent <- function(slot, name) {
    e <- if (ag_is_string(name)) ag_state[[slot]][[name]]
    if (ag_is_string(e$contract)) stats::setNames(list(code_id(e)), name)
  }
  found <- list(
    tools = tools, prompt_set = if (!is.null(own)) ag_prompt_id(set, own),
    verifiers = core("verifier", setdiff(c(values[["verifier.kind"]], values[["verifier.extra"]]),
                                         "tests")),
    context_strategy = core("context_strategy", values[["context.strategy"]]),
    loop = agent("loops", values[["loop.kind"]]),
    sandbox = agent("sandboxes", values[["safety.sandbox"]]))
  found <- found[lengths(found) > 0L]
  if (length(found)) found
}

#' The identity of a configuration's work: its hash, and with it what it names
#' (ag_config_code()). The core's exp_arm_hash() makes the same for an arm.
#' @noRd
ag_config_key <- function(config) {
  code <- ag_config_code(config$values)
  hash <- hr_config_hash(config)
  if (is.null(code)) hash else hr_hash(list(config = hash, code = code))
}

#' The first messages of a run: the system prompt (the repository's
#' instruction files, how to work, and the data framing when on) and the task.
#' @noRd
ag_run_messages <- function(task, sb, values, model) {
  inst <- hr_instructions(sb$root, files = ag_setting(values, "instructions.files"),
                          max_tokens = ag_setting(values, "instructions.max_tokens"),
                          model = model)
  say <- ag_run_prompts(values)
  how <- paste(
    say$repo,
    paste("Read the code before changing it.", ag_tests_rule(values)),
    if (!is.null(task$test)) say$finish_tests else say$finish,
    if (nzchar(say$data)) say$data,
    if (!is.null(values[["scratch.file"]])) {
      sprintf(paste("You may keep notes for yourself in %s: what you found, what you tried, what",
                    "is left. It is not part of your change."),
              ag_scratch_rel(values[["scratch.file"]]))
    },
    if (isTRUE(values[["tools.test_filter"]]) &&
        "run_tests" %in% ag_tool_profiles(values[["tools.omit"]])[[ag_setting(values, "tools.catalog")]])
      "Run only the tests that cover your change with run_tests and `filter`; the whole suite is slow.",
    switch(ag_setting(values, "oversight.on_underspecified"),
      proceed_with_assumptions = paste(
        "If the task leaves something open, choose and go on; when you finish, list what you",
        "assumed under a line 'Assumptions:', one per line starting with '-'."),
      stop_with_questions = paste(
        "If the task leaves something open that changes what you would build, do not guess:",
        "reply without a tool call, listing your questions under a line 'Questions:', one",
        "per line starting with '-'."),
      NULL),
    if (isTRUE(values[["oversight.self_confidence"]])) .ag_confidence_ask,
    ag_extra_tools_cue(values[["tools.extra"]]),
    switch(ag_setting(values, "instructions.precedence"),
      task_first = paste("If the task and the repository's instruction files disagree, follow",
                         "the task, then the instruction files, then any reference material."),
      project_first = paste("If the task and the repository's instruction files disagree,",
                            "follow the instruction files, then the task, then any reference",
                            "material."),
      NULL))
  repair <- ag_repair_settings(unclass(task), values)
  if (identical(repair$policy, "adaptive") && repair$counts && repair$proposals && repair$rounds > 0L) {
    how <- paste(how,
        paste("At the first handoff to tests, include a line like 'Repair plan: complex failures'.",
            "Estimate routine or complex from your planned work. Choose failures or passes",
            "as the visible count to track. The harness checks the results."))
  }
  system <- paste(c(how, if (nzchar(inst$text %ag||% "")) c("", inst$text)), collapse = "\n")
  system <- hr_data_framing(system, on = isTRUE(values[["safety.data_framing"]]))
  src <- paste(c("harness", if (nrow(inst$files)) paste0("instructions:", inst$files$file)),
               collapse = ",")
  out <- list(list(role = "system", content = system, source = src),
              list(role = "user", content = task$prompt, source = "task"))
  # The files read, and their sizes, for run.json.
  attr(out, "instructions") <- inst$files[, c("file", "tokens"), drop = FALSE]
  out
}

#' The rule about tests the model is given, in the system prompt and in the
#' constraints restated after compaction. With safety.new_tests on the
#' policy lets the model add test files, so the rule says so: told "never
#' the tests", a model does not use what the setting allows, and a run with
#' the setting on cannot differ from one with it off.
#' @noRd
ag_tests_rule <- function(values) {
  if (!isTRUE(values[["safety.new_tests"]])) return("Change the code, never the tests.")
  paste("Change the code, never the existing tests; you may add new test files named",
        "tests/testthat/test-<name>.R with the create tool.")
}

#' The sentence that names the tools offered through tools.extra, with what
#' each does, so the model knows to use them: an agent used a documentation
#' source when the prompt pointed to it, and seldom otherwise. NULL when none
#' is offered, so a run without them is prompted as before.
#' @noRd
ag_extra_tools_cue <- function(extra) {
  extra <- unique(extra %ag||% character(0))
  extra <- extra[extra %in% names(ag_state$tools)]
  if (!length(extra)) return(NULL)
  desc <- vapply(extra, function(n) ag_state$tools[[n]]$description, character(1))
  paste0("You also have ", paste(sprintf("%s (%s)", extra, sub("[.]$", "", desc)), collapse = "; "),
         ". Use them when the task depends on how this repository documents its conventions.")
}

#' The client with the transport settings a configuration sets laid on it.
#' What it leaves at the default stays the client's own.
#' @noRd
ag_client_transport <- function(client, values) {
  if (!is.list(client)) return(client)
  set <- function(field, value) if (!is.null(value)) client[[field]] <<- value
  set("max_retries", values[["transport.max_retries"]])
  set("timeout", values[["transport.timeout_s"]])
  for (k in c(prompt_cache = "transport.cache_ttl", cache_marks = "transport.cache_marks")) {
    v <- values[[k]] %ag||% "client"
    if (!identical(v, "client")) {
      set(if (identical(k, "transport.cache_ttl")) "prompt_cache" else "cache_marks", v)
    }
  }
  client
}

#' The commands a run's policy keeps to: the built-in list, or the part of it
#' safety.allowlist_only names. NULL when the list is off.
#' @noRd
ag_run_allowlist <- function(values) {
  only <- unique(as.character(ag_setting(values, "safety.allowlist_only")))
  on <- isTRUE(values[["safety.command_allowlist"]])
  if (!length(only)) return(if (on) ag_command_allowlist())
  if (!on) {
    ag_abort("safety.allowlist_only needs safety.command_allowlist = TRUE to act.",
             "gr_bad_setting")
  }
  wider <- setdiff(only, ag_command_allowlist())
  if (length(wider)) {
    ag_abort(sprintf(paste("safety.allowlist_only can only narrow the built-in list, and %s is",
                           "not on it."), paste0("'", wider, "'", collapse = ", ")),
             c("ag_unsafe", "gr_bad_setting"))
  }
  only
}

#' The sandbox arguments of a run: the ones given, then what the
#' configuration sets for a container. A value at its default is left to the
#' sandbox.
#' @noRd
ag_run_sandbox_args <- function(kind, values, given = list()) {
  if (!identical(kind, "container")) return(given)
  memory <- ag_setting(values, "safety.sandbox_memory")
  cpus <- ag_setting(values, "safety.sandbox_cpus")
  own <- c(if (!is.null(values[["safety.sandbox_image"]])) {
             list(image = values[["safety.sandbox_image"]])
           },
           if (memory != 4) {
             list(memory = paste0(format(round(memory * 1024), scientific = FALSE), "m"))
           },
           if (is.finite(cpus)) list(cpus = cpus))
  c(given, own[setdiff(names(own), names(given))])
}

#' The loop context of a run, from its configuration.
#' @noRd
ag_run_ctx <- function(task, client, config, model, sb, tr, run_dir, approve = NULL,
                       approve_rules = NULL,
                       prior = list(spent_usd = 0, calls = 0), segment = 0L,
                       knowledge = ag_knowledge_files(config$values[["knowledge.sources"]], pin = TRUE)) {
  v <- config$values
  automated <- isTRUE(config$automated)
  policy <- ag_policy(protected = unique(c(ag_protected_default(), task$protected)),
                      network = isTRUE(v[["safety.network"]]),
                      max_denials = ag_setting(v, "safety.max_denials"),
                      automated = automated,
                      allowlist = ag_run_allowlist(v),
                      new_tests = isTRUE(v[["safety.new_tests"]]))
  constraints <- if (isTRUE(v[["context.restate_constraints"]])) {
    hr_constraints(if (!identical(v[["context.restate_task"]], FALSE)) task$prompt, ag_tests_rule(v))
  }
  ctx <- do.call(ag_loop_ctx, c(
    list(client, sb, tr, model = model, policy = policy),
    ag_ctx_settings(v),
    list(knowledge = knowledge,
         model_bounds = if (isTRUE(v[["params.model_may_set"]])) {
           ag_setting(v, "params.model_bounds")
         } else list(),
         prompts = ag_run_prompts(v, automated),
         constraints = constraints, test_argv = ag_task_test_argv(task, sb),
         spill_dir = file.path(run_dir, "spill"),
         stop_file = file.path(run_dir, "STOP"),
         checkpoint = function(state) ag_checkpoint_save(state, ctx_ref$ctx, run_dir))))
  ctx$hidden <- task$hidden
  ctx$task_prompt <- task$prompt
  ctx$verifier <- ag_setting(v, "verifier.kind")
  ctx$verifier_extra <- as.character(ag_setting(v, "verifier.extra"))
  ctx$repair <- ag_repair_settings(unclass(task), v)
  ctx$repair_strategy <- v[["repair.strategy"]]
  ctx$scratch_file <- v[["scratch.file"]]
  # Asking a person is possible only in a run that is not automated and not
  # unattended: otherwise the policy's asks are denials. A configuration
  # saved before the rename may still hold safety.auto_approve.
  unattended <- isTRUE(v[["safety.unattended"]]) || isTRUE(v[["safety.auto_approve"]])
  ctx$approve <- if (!automated && !unattended) approve
  ctx$rule_approver <- ag_rule_approver(approve_rules, tr)
  # What earlier segments of a resumed run spent, so checkpoints and the
  # result count the whole run.
  ctx$prior <- prior
  # Which segment of the run this is (0, or the n-th resume): its trace file.
  ctx$segment <- as.integer(segment)
  ctx$segment_started <- Sys.time()
  # When the trace is written with a checkpoint (loop.trace_save), and what
  # the writes have cost: see ag_trace_save_step().
  ctx$trace_save <- ag_setting(v, "loop.trace_save")
  ctx$saver <- new.env(parent = emptyenv())
  ctx$saver$total <- 0
  ctx$saver$cost <- 0
  ctx$saver$at <- NULL
  ctx$save_reply <- function(state) {
    ag_checkpoint_save(state, ctx_ref$ctx, run_dir, reply = TRUE)
  }
  # New text files a .gitignore covers go into the patch, within limits,
  # unless safety.ignored_files says otherwise.
  ctx$ignored_files <- ag_setting(v, "safety.ignored_files")
  if (is.environment(sb)) {
    sb$ignored_into_diff <- if (identical(ctx$ignored_files, "include")) {
      list(max_files = 20L, max_bytes = 262144)
    }
  }
  ctx_ref <- new.env(parent = emptyenv())
  ctx_ref$ctx <- ctx
  ctx
}

#' Run the configured loop on `state`, turning an error or an interrupt into
#' a terminal state instead of a throw. `fn` stands in for the loop.
#' @noRd
ag_run_loop <- function(state, ctx, values, fn = NULL) {
  if (is.null(fn)) fn <- ag_entry("loops", ag_setting(values, "loop.kind"), "loop")$fn
  tryCatch(fn(state, ctx),
           interrupt = function(e) {
             state$status <- "stopped"
             state$stop_reason <- "interrupt"
           },
           error = function(e) {
             state$status <- "error"
             state$stop_reason <- conditionMessage(e)
             state$error_kind <- "harness"
             if (inherits(e, "ag_sandbox_error")) state$transient <- "sandbox"
           })
  if (identical(state$status, "running")) {
    state$status <- "error"
    state$stop_reason <- "the loop returned before a terminal state"
  }
  invisible(state)
}

#' Save the loop state and the workspace's patch: one file, replaced after
#' every step, so its size is that of one state, not the run's history.
#' The segment's trace is saved beside it when ag_trace_save_step() says it
#' is due, so a run that is killed leaves the steps it took, and a resume
#' adds to them instead of standing alone. `trace = FALSE` leaves the trace
#' to the caller. Returns the checkpoint's reference for the trace.
#'
#' `reply = TRUE` saves in the middle of a step, once the model has replied
#' and before a tool or the test gate runs. The workspace is as the last
#' checkpoint left it, so its patch is used again. A resume answers the calls
#' such a checkpoint leaves open, or runs the gate of a final reply.
#' @noRd
ag_checkpoint_save <- function(state, ctx, run_dir, trace = TRUE, reply = FALSE) {
  g <- ctx$guards
  sv <- if (is.environment(ctx$saver)) ctx$saver else new.env(parent = emptyenv())
  if (!isTRUE(reply) || is.null(sv$patch)) {
    sv$patch <- ctx$sandbox$diff()
    if (!isTRUE(ctx$finishing)) sv$left_out <- ag_left_out(ctx, state$status)
  }
  cp <- list(step = state$step, status = state$status, stop_reason = state$stop_reason,
             messages = state$messages, denials = state$denials,
             continuations = state$continuations, round = state$round, rounds = state$rounds,
             best = state$best, final_text = state$final_text, cut_text = state$cut_text,
             verdict = state$verdict,
             nudged_empty = state$nudged_empty, asked_again = state$asked_again, warned_budget = state$warned_budget,
             max_output = state$max_output, baseline = state$baseline,
             guards = list(bad = g$bad, recent = g$recent, nudged_repeat = g$nudged_repeat),
             patch = sv$patch,
             # Which segment of the run saved this, so a result.json left by
             # an earlier one is not read as this one's.
             segment = ctx$segment, reply = isTRUE(reply),
             # New files the patch does not hold: a resume cannot make them
             # again and says so. Those it could not are carried along.
             left_out = sv$left_out, ignored_lost = ctx$prior$ignored_lost,
             spent_usd = (ctx$prior$spent_usd %ag||% 0) + (ctx$trace$spent_usd %ag||% 0),
             calls = (ctx$prior$calls %ag||% 0) + (ctx$trace$calls %ag||% 0L),
             tokens = (ctx$prior$tokens %ag||% 0) + ag_tokens_used(ctx$trace),
             elapsed_s = ag_elapsed(ctx),
             # Whether a model with no price was asked, in this segment or an
             # earlier one: spent_usd is then a floor, not the cost.
             spend_unknown = isTRUE(ctx$prior$spend_unknown) ||
               ag_spend_unknown(ctx$trace, ctx$client),
             # Earlier segments whose saved trace stops short of their last
             # step (see ag_trace_behind()).
             traces_partial = ctx$prior$traces_partial,
             # The model's notes: the patch leaves .harnessr/ out, so a run
             # that is killed would lose them, and a resume could not put
             # them back.
             scratch = ag_scratch_text(ctx$sandbox, ctx$scratch_file),
             live = if (is.environment(ctx$live)) as.list(ctx$live))
  tmp <- file.path(run_dir, ".checkpoint.rds")
  saveRDS(cp, tmp)
  # The running spend, one number, which hr_experiment() reads if the run's
  # worker dies before the result is written. Keep the known part in
  # the checkpoint. The experiment needs to know when the total is unknown.
  # Written first: it holds also when the checkpoint cannot take its place.
  total <- if (cp$spend_unknown) NA_real_ else cp$spent_usd
  writeLines(format(total, digits = 15, decimal.mark = "."), file.path(run_dir, "spent_usd.txt"))
  # The new state stays beside the old one then, where a resume finds it.
  if (!ag_rename_over(tmp, file.path(run_dir, "checkpoint.rds"))) {
    ag_abort(sprintf(paste("The checkpoint.rds in '%s' could not be written. The latest state is in",
                           ".checkpoint.rds beside it, where a resume starts."), run_dir), "ag_checkpoint_stuck")
  }
  if (isTRUE(trace)) ag_trace_save_step(state, ctx, run_dir, reply = reply)
  sprintf("checkpoint.rds#step-%d", state$step)
}

#' The state in the .checkpoint.rds of a run folder: one that could not take
#' the place of checkpoint.rds, or that the run was killed before it moved.
#' NULL with none, and for one cut short by a kill, which cannot be read.
#' @noRd
ag_checkpoint_beside <- function(run_dir) {
  f <- file.path(run_dir, ".checkpoint.rds")
  cp <- if (file.exists(f)) tryCatch(suppressWarnings(readRDS(f)), error = function(e) NULL)
  if (is.list(cp) && !is.null(cp$step)) cp
}

#' Whether a run folder holds a state to go on from. The first checkpoint of
#' a run may be in .checkpoint.rds alone.
#' @noRd
ag_checkpoint_there <- function(run_dir) {
  file.exists(file.path(run_dir, "checkpoint.rds")) || !is.null(ag_checkpoint_beside(run_dir))
}

#' The latest state a run folder holds: checkpoint.rds, or the state beside it
#' (see ag_checkpoint_beside()) when that is no older.
#' @noRd
ag_checkpoint_read <- function(run_dir) {
  read <- function() suppressWarnings(readRDS(file.path(run_dir, "checkpoint.rds")))
  beside <- ag_checkpoint_beside(run_dir)
  if (is.null(beside)) return(read())
  cp <- tryCatch(read(), error = function(e) NULL)
  older <- vapply(c("segment", "calls", "step"), function(k) {
    (beside[[k]] %ag||% 0) < (cp[[k]] %ag||% 0)
  }, NA)
  if (any(older)) cp else beside
}

#' The checkpoint `cp` with what the run used raised to what the rest of its
#' folder says, so a resume from an older state never gets back what was spent
#' after it. `result` is the result.json of the segment that saved `cp`, or
#' of a later one, or NULL.
#' @noRd
ag_checkpoint_floor <- function(cp, result, run_dir) {
  num <- function(x) {
    x <- suppressWarnings(as.numeric(x %ag||% NA_real_))
    if (length(x) == 1L && is.finite(x)) x else 0
  }
  f <- file.path(run_dir, "spent_usd.txt")
  spend <- if (file.exists(f)) readLines(f, n = 1L, warn = FALSE)
  usd <- max(num(result$spent_known_usd), num(spend))
  # result.json rounds the spending, so a smaller difference is none.
  behind <- num(result$calls) > num(cp$calls) || num(result$steps) > num(cp$step) ||
    usd > num(cp$spent_usd) + 1e-6
  if (!behind) return(cp)
  cp$calls <- max(num(cp$calls), num(result$calls))
  cp$step <- as.integer(max(num(cp$step), num(result$steps)))
  cp$spent_usd <- max(num(cp$spent_usd), usd)
  cp$tokens <- max(num(cp$tokens), num(result$metrics$tokens_in) + num(result$metrics$tokens_out))
  cp$elapsed_s <- max(num(cp$elapsed_s), num(result$metrics$seconds))
  cp$spend_unknown <- isTRUE(cp$spend_unknown) || isTRUE(result$spend_unknown) || identical(spend, "NA")
  cp
}

#' Rename `from` over `to`, trying again after each of the `pauses` (seconds):
#' on Windows a virus scanner or a reader can hold `to` open for a moment.
#' TRUE when it was done.
#' @noRd
ag_rename_over <- function(from, to, pauses = c(0.1, 0.3, 1)) {
  for (pause in c(pauses, NA)) {
    if (isTRUE(suppressWarnings(file.rename(from, to)))) return(TRUE)
    if (!is.na(pause)) Sys.sleep(pause)
  }
  FALSE
}

#' Save the checkpoint of a run that has ended. When it cannot
#' take the place of the one before, the run keeps its end and gets its result
#' all the same, with a warning.
#' @noRd
ag_checkpoint_last <- function(...) {
  tryCatch(ag_checkpoint_save(..., trace = FALSE), ag_checkpoint_stuck = function(e) {
    warning(sprintf("The last checkpoint of the run was not saved: %s", conditionMessage(e)),
            call. = FALSE)
  })
  invisible(NULL)
}

#' The new files the patch just taken leaves out, as a checkpoint keeps them:
#' their names (at most 1000), how many there are, and `needed`, the text
#' files among them that safety.ignored_files = "fail" fails a pass for.
#' @noRd
ag_left_out <- function(ctx, status = NULL) {
  sb <- ctx$sandbox
  if (!is.function(sb$left_out)) return(NULL)
  files <- tryCatch(sb$left_out(), error = function(e) character(0))
  files <- c(files, ctx$saver$dropped)
  needed <- if (identical(ctx$ignored_files, "fail") && identical(status, "passed") &&
                is.function(sb$ignored_text)) {
    tryCatch(as.character(sb$ignored_text()), error = function(e) character(0))
  }
  list(files = utils::head(files, 1000L), n = length(files), needed = needed)
}

#' The files a patch left out as `ignored_files` lists them. What the harness
#' put in the workspace itself is not listed: the model's notes, and the cut
#' tool output, told from a file of the model's by the copy in the run folder.
#' An `.Rcheck` folder with more than 20 files is listed by its name, since
#' one `R CMD check` leaves hundreds.
#' @noRd
ag_ignored_shown <- function(ctx, run_dir, files) {
  files <- unique(files)
  if (!is.null(ctx$scratch_file)) files <- setdiff(files, ag_scratch_rel(ctx$scratch_file))
  spilled <- files[dirname(files) == ag_spill_rel]
  if (length(spilled)) {
    md5 <- function(f) unname(tools::md5sum(f))
    here <- md5(file.path(ctx$sandbox$root, spilled))
    kept <- md5(file.path(run_dir, "spill", basename(spilled)))
    files <- setdiff(files, spilled[!is.na(here) & !is.na(kept) & here == kept])
  }
  top <- sub("/.*$", "", files)
  check <- grepl("/", files, fixed = TRUE) & grepl("[.]Rcheck$", top)
  many <- names(which(table(top[check]) > 20L))
  whole <- check & top %in% many
  files[whole] <- paste0(top[whole], "/")
  audit_sort(unique(files))
}

#' The files among those a checkpoint says its patch left out that the
#' workspace of a resumed run, made again from the patch, does not have.
#' @noRd
ag_lost_files <- function(sb, left_out) {
  files <- as.character(unlist(left_out$files))
  if (!length(files)) return(character(0))
  full <- file.path(sb$root, files)
  link <- ag_readlink(full)
  files[!file.exists(full) & (is.na(link) | !nzchar(link))]
}

#' Tell the model of a resumed run which files of its workspace are gone. The
#' conversation still says they were made. After a final reply that waits for
#' its tests the message waits too: the reply has to stay the last one.
#' @noRd
ag_note_lost <- function(state, lost, n = length(lost)) {
  shown <- utils::head(lost, 20L)
  note <- list(role = "user", source = "harness", content = paste0(
    "The run was resumed in a new workspace, made from your change. New files your change does ",
    "not hold, because git ignores them or they are too large, are gone: ",
    paste(shown, collapse = ", "),
    if (n > length(shown)) sprintf(" and %d more", n - length(shown)),
    ". Make again the ones you need."))
  if (isTRUE(state$finish_pending)) {
    state$resume_note <- note
  } else {
    state$messages <- c(state$messages, list(note))
  }
  invisible(state)
}

#' Save the segment's trace with a checkpoint, when loop.trace_save says to.
#'
#' hr_trace_save() replaces the file whole, so saving after every step costs
#' time that grows with the square of the steps. "throttled" (the default)
#' saves when the last save took under 0.05 seconds, or under 2% of the time
#' since it: a short trace is saved every step, a long one as often as keeps
#' the saving near 2% of the run. "every_step" always saves; "end" never
#' does here, and the trace is written when the run ends. The step the file
#' holds is written beside it (ag_trace_mark()), so a resume can tell a
#' trace that stops short. A failure is left for the save at the end to
#' report. The seconds spent are summed in ctx$saver, which ag_elapsed()
#' leaves out.
#' @noRd
ag_trace_save_step <- function(state, ctx, run_dir, reply = FALSE) {
  if (!inherits(ctx$trace, "gr_trace")) return(invisible(FALSE))
  mode <- ctx$trace_save %ag||% "throttled"
  if (identical(mode, "end")) return(invisible(FALSE))
  sv <- ctx$saver
  t0 <- Sys.time()
  if (identical(mode, "throttled") && is.environment(sv) && inherits(sv$at, "POSIXct") &&
      sv$cost >= 0.05 &&
      sv$cost > 0.02 * as.numeric(difftime(t0, sv$at, units = "secs"))) {
    return(invisible(FALSE))
  }
  file <- file.path(run_dir, ag_trace_file(ctx$segment))
  ok <- tryCatch({
    hr_trace_save(ctx$trace, file)
    TRUE
  }, error = function(e) FALSE)
  if (ok) ag_trace_mark(file, state$step, reply = reply)
  if (is.environment(sv)) {
    sv$at <- Sys.time()
    sv$cost <- as.numeric(difftime(sv$at, t0, units = "secs"))
    sv$total <- (sv$total %ag||% 0) + sv$cost
  }
  invisible(ok)
}

#' Write beside a saved trace the step of the run it holds, in
#' `<trace file>.step`. A second line, "reply", says the trace holds the
#' step's reply and not yet what followed it.
#' @noRd
ag_trace_mark <- function(file, step, reply = FALSE) {
  tryCatch(writeLines(c(as.character(as.integer(step %ag||% 0L)), if (isTRUE(reply)) "reply"),
                      paste0(file, ".step")),
           error = function(e) NULL, warning = function(w) NULL)
  invisible(NULL)
}

#' Whether the trace saved in `file` stops short of `step`, the step the
#' run's checkpoint holds: the run was killed between two saves of a
#' throttled trace. FALSE with no trace or no mark (a trace saved before
#' marks were written held every step). `reply` says the checkpoint was saved
#' with the step's reply, before its tools ran.
#' @noRd
ag_trace_behind <- function(file, step, reply = FALSE) {
  mark <- paste0(file, ".step")
  if (!file.exists(file) || !file.exists(mark)) return(FALSE)
  held <- readLines(mark, n = 2L, warn = FALSE)
  at <- suppressWarnings(as.integer(held[1L]))
  step <- suppressWarnings(as.integer(step %ag||% NA))
  if (is.na(at) || length(step) != 1L || is.na(step)) return(FALSE)
  at < step || (at == step && identical(held[2L], "reply") && !isTRUE(reply))
}

#' Wall-clock seconds the run has used, over every segment of a resumed run.
#' The time spent saving the trace with checkpoints is left out.
#' @noRd
ag_elapsed <- function(ctx) {
  now <- if (inherits(ctx$segment_started, "POSIXct")) {
    as.numeric(difftime(Sys.time(), ctx$segment_started, units = "secs"))
  } else 0
  saving <- if (is.environment(ctx$saver)) ctx$saver$total %ag||% 0 else 0
  (ctx$prior$elapsed_s %ag||% 0) + max(0, now - saving)
}

#' Take the model's own test files (safety.new_tests) out of the workspace,
#' so the patch taken next does not hold them, keeping a copy under
#' `keep_dir` when one is given. ag_finish() and ag_replay() both shape the
#' patch with it, so a replay compares like with like. Returns their paths.
#' @noRd
ag_take_own_tests <- function(ctx, keep_dir = NULL) {
  sb <- ctx$sandbox
  own <- ag_own_tests(ctx)
  if (!length(own)) return(character(0))
  if (!is.null(keep_dir)) {
    for (f in own) {
      dest <- file.path(keep_dir, f)
      dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
      writeBin(ag_tool_read(sb, f), dest)
    }
  }
  sb$remove(own)
  own
}

#' Make sure the workspace's change can be read when a run ends, and return
#' whether it can. `git add` stops at a file this user may not read, so the
#' run is then an "error" that names it, never a pass: such files are taken
#' out, so the patch holds the rest of the change, and are listed with the
#' files the patch leaves out. When the change still cannot be read, the
#' patch is the one the last checkpoint took.
#' @noRd
ag_finish_readable <- function(state, ctx, tr) {
  sb <- ctx$sandbox
  attempt <- function() {
    tryCatch({
      sb$diff()
      NULL
    }, ag_sandbox_error = function(e) e)
  }
  failed <- attempt()
  if (is.null(failed)) {
    # git passes over a folder it may not enter and exits with success.
    shut <- if (is.function(sb$closed_dirs)) {
      tryCatch(sb$closed_dirs(), error = function(e) character(0))
    }
    if (!length(shut)) return(TRUE)
    why <- sprintf("The run left %d folder(s) that cannot be read, so the patch is without them: %s.",
                   length(shut), paste(utils::head(shut, 5L), collapse = ", "))
    if (!identical(state$status, "error")) {
      state$status <- "error"
      state$stop_reason <- why
      state$error_kind <- "harness"
    }
    ctx$saver$dropped <- paste0(shut, "/")
    hr_trace_event(tr, "guard", guard = "unreadable_files", outcome = "not_in_patch",
                   paths = utils::head(paste0(shut, "/"), 50L), detail = why)
    return(TRUE)
  }
  if (!identical(state$status, "error")) {
    state$status <- "error"
    state$stop_reason <- conditionMessage(failed)
    state$error_kind <- "harness"
  }
  closed <- if (is.function(sb$drop_unreadable)) {
    tryCatch(sb$drop_unreadable(), error = function(e) character(0))
  } else character(0)
  if (length(closed)) {
    ctx$saver$dropped <- closed
    hr_trace_event(tr, "guard", guard = "unreadable_files", outcome = "not_in_patch",
                   paths = utils::head(closed, 50L), detail = conditionMessage(failed))
    if (is.null(attempt())) return(TRUE)
  }
  hr_trace_event(tr, "guard", guard = "unreadable_change", outcome = "last_checkpoint",
                 detail = paste("The change could not be read, so the patch is the last",
                                "checkpoint's:", conditionMessage(failed)))
  if (is.null(ctx$saver$patch)) ctx$saver$patch <- ""
  FALSE
}

#' End a run: write the patch, the trace, result.json and the report, apply
#' the patch to the repository when the configuration says to and the tests
#' pass, and return the result.
#' @noRd
ag_finish <- function(state, ctx, task, config, run_dir, traces, meta, segment = 0L) {
  # `traces` holds this segment's trace; earlier segments are in ctx$prior.
  sb <- ctx$sandbox
  # A change that cannot be read ends the run as an error, with a result.
  readable <- ag_finish_readable(state, ctx, traces[[length(traces)]])
  # The trace is saved below, once the last events are on it.
  ag_checkpoint_last(state, ctx, run_dir, reply = !readable)
  # The model's own test files (safety.new_tests) are kept with the run,
  # out of the patch.
  own <- if (readable) ag_take_own_tests(ctx, file.path(run_dir, "own-tests"))
  if (length(own)) {
    hr_trace_event(traces[[length(traces)]], "guard", guard = "own_tests",
                   outcome = "kept_out_of_patch", paths = own)
  }
  patch <- if (readable) sb$diff() else ctx$saver$patch
  # A patch or a final message that carries a credential's value is not
  # delivered: the run ends as an error and the text is withheld.
  scratch <- ag_scratch_text(sb, config$values[["scratch.file"]])
  # A run killed before its result was written is finished from its
  # checkpoint, and what its tools printed is in the conversation.
  leaked <- hr_secrets_found(c(patch, state$final_text %ag||% character(0), scratch,
                               if (isTRUE(ctx$finishing)) {
                                 as.character(unlist(state$messages, use.names = FALSE))
                               }))
  # The model's notes are kept with the run, out of the patch, unless they
  # carry a credential's value.
  if (!is.null(scratch) && !length(leaked)) {
    writeBin(charToRaw(ag_enc2utf8(scratch)), file.path(run_dir, "scratch.md"))
  }
  if (length(leaked)) {
    state$status <- "error"
    state$stop_reason <- "secret_in_output"
    state$error_kind <- "secret"
    state$final_text <- NULL
    patch <- ""
    hr_trace_event(traces[[length(traces)]], "guard", guard = "secret_in_output",
                   outcome = "withheld", detail = paste("found:", paste(leaked, collapse = ", ")))
  }
  # New files the patch leaves out because a .gitignore covers them: the
  # tests ran with them, so a pass may not follow from the patch alone. A run
  # killed before its result was written had them in the workspace it lost.
  gone <- if (isTRUE(ctx$finishing)) ctx$saver$left_out
  ignored <- if (is.function(sb$left_out)) {
    left <- tryCatch(sb$left_out(), error = function(e) character(0))
    ag_ignored_shown(ctx, run_dir, c(left, ctx$saver$dropped, as.character(unlist(gone$files))))
  } else if (is.function(sb$ignored)) {
    tryCatch(sb$ignored(), error = function(e) character(0))
  } else character(0)
  # Those the patch does hold (safety.ignored_files = "include").
  included <- if (is.list(sb$ignored_into_diff) && is.function(sb$ignored_included) &&
                  nzchar(patch)) {
    tryCatch(sb$ignored_included(), error = function(e) character(0))
  } else character(0)
  if (length(included)) {
    hr_trace_event(traces[[length(traces)]], "guard", guard = "ignored_files",
                   outcome = "included", paths = utils::head(included, 50L),
                   detail = sprintf("%d new file(s) a .gitignore covers are in the patch",
                                    length(included)))
  }
  if (length(ignored)) {
    hr_trace_event(traces[[length(traces)]], "guard", guard = "ignored_files",
                   outcome = "not_in_patch", paths = utils::head(ignored, 50L),
                   detail = sprintf(paste("%d new file(s) a .gitignore covers, or that the harness",
                                          "leaves out, are not in the patch"), length(ignored)))
  }
  # safety.ignored_files = "fail": a pass that used a text file the patch
  # does not hold is not a pass.
  if (identical(ctx$ignored_files, "fail") && identical(state$status, "passed") &&
      is.function(sb$ignored_text)) {
    needed <- if (!is.null(gone)) as.character(unlist(gone$needed)) else {
      tryCatch(as.character(sb$ignored_text()), error = function(e) character(0))
    }
    if (length(needed)) {
      state$status <- "failed"
      state$stop_reason <- "ignored_files"
      hr_trace_event(traces[[length(traces)]], "guard", guard = "ignored_files",
                     outcome = "failed", paths = utils::head(needed, 50L),
                     detail = paste("the tests passed with new files a .gitignore covers,",
                                    "which the patch does not hold"))
    }
  }
  verdicts <- if (!length(leaked)) {
    ag_extra_verdicts(ctx, patch, state$status, traces[[length(traces)]])
  }
  # An opinion may have been paid for: its cost is saved before the result.
  if (length(verdicts)) ag_checkpoint_last(state, ctx, run_dir, reply = TRUE)
  # The patch is bytes: a change to a file that is not UTF-8 holds bytes
  # that are not, and they are written as they are.
  writeBin(ag_text_bytes(patch), file.path(run_dir, "patch.diff"))
  tr <- traces[[length(traces)]]
  # The stated confidence goes on the trace before it is saved.
  confidence <- if (isTRUE(config$values[["oversight.self_confidence"]])) {
    ag_record_confidence(tr, state$final_text, state$status, task$id)
  }
  trace_file <- ag_trace_file(segment)
  hr_trace_save(tr, file.path(run_dir, trace_file))
  ag_trace_mark(file.path(run_dir, trace_file), state$step)
  # The report is built from the trace: a credential's value there (a tool's
  # output, say) withholds the report and the patch too, before anything is
  # applied. The trace stays in the run folder, which is the user's own.
  in_trace <- ag_trace_secrets(file.path(run_dir, trace_file))
  if (length(in_trace) && !identical(state$stop_reason, "secret_in_output")) {
    state$status <- "error"
    state$stop_reason <- "secret_in_output"
    state$error_kind <- "secret"
    state$final_text <- NULL
    patch <- ""
    writeBin(raw(0), file.path(run_dir, "patch.diff"))
  }
  leaked <- sort(unique(c(leaked, in_trace)))
  applied <- FALSE
  if (isTRUE(config$values[["safety.apply_patch"]]) && identical(state$status, "passed") &&
      nzchar(patch)) {
    # run.json says that the change is being applied, and then how it went, so
    # a run killed in between does not apply it a second time.
    if (is.null(meta$apply_patch)) {
      meta$apply_patch <- "started"
      ag_write_json(meta, file.path(run_dir, "run.json"))
      applied <- ag_apply_patch(task$repo, patch)
      meta$apply_patch <- if (isTRUE(applied)) "applied" else "not_applied"
      ag_write_json(meta, file.path(run_dir, "run.json"))
    } else {
      applied <- ag_patch_was_applied(task$repo, patch, meta$apply_patch)
    }
  }
  delivered <- if (identical(meta$deliver, "branch") && identical(state$status, "passed") &&
                   nzchar(patch)) {
    ag_deliver_branch(task$repo, ag_run_base_ref(meta, task), patch, meta$run_id, task$id,
                      made = isTRUE(ctx$finishing))
  }
  # What is known of the spend: requests to a model with no price add
  # nothing to it. When a real model with no price was asked, in this
  # segment or an earlier one, the cost is unknown and is written as NA,
  # never as the known part, which would read as the whole.
  spent <- (ctx$prior$spent_usd %ag||% 0) + (tr$spent_usd %ag||% 0)
  spend_unknown <- isTRUE(ctx$prior$spend_unknown) || ag_spend_unknown(tr, ctx$client)
  calls <- as.integer((ctx$prior$calls %ag||% 0) + (tr$calls %ag||% 0L))
  earlier_files <- if (segment > 0L) {
    c("trace.json", sprintf("trace-resume-%d.json", seq_len(segment - 1L)))
  } else character(0)
  # A segment that was killed before harnessr saved the trace with every
  # checkpoint left no file: the run's token counts cannot be summed.
  traces_missing <- earlier_files[!file.exists(file.path(run_dir, earlier_files))]
  # A segment killed between two saves of a throttled trace left a trace
  # that stops short: the counts cannot be summed from it either.
  traces_partial <- as.character(unlist(ctx$prior$traces_partial))
  earlier <- if (segment > 0L) {
    f <- file.path(run_dir, earlier_files)
    lapply(f[file.exists(f)], function(x) tryCatch(hr_trace_read(x), error = function(e) NULL))
  }
  served <- ag_served_models(c(earlier, list(tr)))
  # Hashed as the JSON run.json holds, so a resumed run, which reads it back,
  # gets the same hash for the same environment.
  env_hash <- if (!is.null(meta$environment)) {
    hr_hash(as.character(jsonlite::toJSON(ag_marked(c(meta$environment, list(served_model = served))),
                                          auto_unbox = TRUE, null = "null", na = "null",
                                          digits = NA)))
  }
  # What a resume could not put back, less what was made again since.
  lost <- ag_lost_files(sb, list(files = ctx$prior$ignored_lost))
  failure_kind <- ag_failure_kind(list(status = state$status, stop_reason = state$stop_reason,
                                       error_kind = state$error_kind,
                                       patch_lines = if (nzchar(patch)) 1L else 0L),
                                  c(earlier, list(tr)))
  metrics <- ag_run_metrics(tr, run_dir, segment, meta$started, elapsed = ag_elapsed(ctx),
                            complete = !length(traces_missing) && !length(traces_partial))
  metrics$failure_kind <- failure_kind
  approvals <- ag_run_approvals(c(earlier, list(tr)))
  if (length(approvals)) {
    meta$approvals <- approvals
    ag_write_json(meta, file.path(run_dir, "run.json"))
  }
  result <- list(run_id = meta$run_id, task = task$id, status = state$status,
                 meaning = unname(ag_terminal_states()[state$status]),
                 stop_reason = state$stop_reason, steps = state$step, calls = calls,
                 spent_usd = if (spend_unknown) NA_real_ else round(spent, 6),
                 spent_known_usd = round(spent, 6),
                 spend_unknown = if (spend_unknown) TRUE,
                 rounds = state$rounds,
                 verdict = state$verdict %ag||% NA,
                 # Opinions only (verifier.extra); withheld with everything else.
                 verdicts = if (length(verdicts) && !length(leaked)) verdicts,
                 denials = state$denials,
                 patch_lines = ag_patch_lines(patch),
                 applied = applied, delivered = delivered, resumes = segment,
                 auto_resumes = if (length(meta$auto_resumes)) as.integer(meta$auto_resumes),
                 failure_kind = failure_kind, metrics = metrics,
                 seconds_since_start = ag_seconds_since(meta$started),
                 config_hash = meta$config_hash,
                 sandbox = meta$sandbox, model = meta[["model"]],
                 base_commit = meta$base_commit,
                 finished = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
                 final_text = state$final_text, baseline = state$baseline,
                 error_kind = if (identical(state$status, "error")) {
                   state$error_kind %ag||% state$stop_reason
                 },
                 secrets_found = if (length(leaked)) leaked,
                 ignored_files = if (length(ignored)) ignored,
                 ignored_included = if (length(included)) included,
                 ignored_lost = if (length(lost)) lost,
                 traces_missing = if (length(traces_missing)) traces_missing,
                 traces_partial = if (length(traces_partial)) traces_partial,
                 served_model = served, environment_hash = env_hash,
                 # A dollar cap that could not act (a model with no price, run
                 # with allow_uncapped = TRUE) is listed with the caps that
                 # were off, so the report says the run had no limit on it.
                 caps_off = unique(c(as.character(unlist(meta$caps_off)),
                                     if (isTRUE(meta$usd_cap_unenforced)) "budget.max_usd")),
                 usd_cap_unenforced = if (isTRUE(meta$usd_cap_unenforced)) TRUE,
                 caps_raised = as.character(unlist(meta$caps_raised)),
                 safety_loosened = as.character(unlist(meta$safety_loosened)),
                 approvals = approvals,
                 new_tests = isTRUE(ctx$policy$new_tests),
                 own_tests = if (length(own)) own,
                 segments = ag_segments(state$messages, ctx$model),
                 settings_changed = ag_settings_changed(config),
                 profile = meta$profile_chosen,
                 self_confidence = confidence,
                 assumptions = ag_reply_section(state$final_text, "Assumptions"),
                 questions = ag_reply_section(state$final_text, "Questions"))
  ag_write_json(result, file.path(run_dir, "result.json"))
  out <- structure(c(result, list(patch = patch, run_dir = run_dir, trace = tr)),
                   class = "ag_result")
  if (length(leaked)) {
    warning(sprintf(paste("The run's output carried the value of %s, so the patch and the",
                          "report were withheld."), paste(leaked, collapse = ", ")),
            call. = FALSE)
    return(out)
  }
  # The page shows the patch as text: bytes that are not UTF-8 are replaced
  # there, and kept as they are in patch.diff and in the result.
  shown <- out
  shown$patch <- ag_valid_utf8(patch)
  ag_write_report(shown)
  out
}

#' The lines of a patch, counted in bytes: a patch may hold bytes that are
#' not UTF-8, which splitting it as text cannot read.
#' @noRd
ag_patch_lines <- function(patch) {
  if (!is.character(patch) || length(patch) != 1L || is.na(patch) || !nzchar(patch)) {
    return(0L)
  }
  b <- charToRaw(patch)
  as.integer(sum(b == as.raw(10L)) + (b[length(b)] != as.raw(10L)))
}

#' The credential variables whose values a saved trace holds. The file is
#' JSON, where a quote, a backslash, a tab or a line break in a string is
#' written as an escape, so a value with one of them is not in the file's
#' lines as it is: the strings are searched as they read back, each as one
#' string, and the lines as well, for a file that does not parse.
#' @noRd
ag_trace_secrets <- function(path) {
  lines <- tryCatch(readLines(path, warn = FALSE, encoding = "UTF-8"),
                    error = function(e) character(0))
  parsed <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) NULL)
  strings <- unlist(parsed, use.names = FALSE)
  strings <- if (is.null(strings)) character(0) else as.character(strings)
  sort(unique(c(hr_secrets_found(lines), hr_secrets_found(strings))))
}

#' The tokens the steps of a trace wrote to the provider's cache, which
#' hr_trace_cost() has no column for.
#' @noRd
ag_cache_write_tokens <- function(steps) {
  sum(vapply(steps, function(s) {
    if (isTRUE(s$cached)) 0 else as.numeric(s$tokens$cache_write %ag||% 0)
  }, numeric(1)), na.rm = TRUE)
}

#' The numbers of a run that experiments compare, over every segment of a
#' resumed run: tokens (reasoning and cached among them, as the provider
#' reported), the seconds the run was running (`elapsed`, summed over its
#' segments as ag_elapsed() does; the time a run sat stopped before a resume
#' is not part of it; ag_seconds_since() gives the time since it first
#' started, which the result keeps as `seconds_since_start`), context
#' compactions, replies the provider marked as refusals, and how many
#' requests the governor refused. Without `elapsed`, `seconds` is the time
#' since the start, as it was before the two were told apart. With
#' `complete = FALSE` (an earlier segment's trace is missing) the token
#' counts are NA: a sum over the segments that are there would pass for the
#' whole run's.
#' @noRd
ag_run_metrics <- function(tr, run_dir, segment, started, elapsed = NULL, complete = TRUE) {
  trs <- list(tr)
  if (segment > 0L) {
    files <- c("trace.json", sprintf("trace-resume-%d.json", seq_len(segment - 1L)))
    for (f in file.path(run_dir, files)) {
      if (file.exists(f)) trs <- c(trs, list(tryCatch(hr_trace_read(f), error = function(e) NULL)))
    }
  }
  trs <- Filter(Negate(is.null), trs)
  tok <- function(col) {
    if (!isTRUE(complete)) return(NA_real_)
    sum(vapply(trs, function(t) {
      cs <- tryCatch(hr_trace_cost(t), error = function(e) NULL)
      if (is.null(cs) || !nrow(cs) || !col %in% names(cs)) 0 else sum(as.numeric(cs[[col]]), na.rm = TRUE)
    }, numeric(1)))
  }
  steps <- unlist(lapply(trs, function(t) t$steps), recursive = FALSE)
  events <- unlist(lapply(trs, function(t) {
    ev <- tryCatch(hr_trace_events(t), error = function(e) NULL)
    if (is.null(ev) || !nrow(ev)) character(0) else as.character(ev$label)
  }))
  since <- ag_seconds_since(started)
  # A long run's total can pass the largest integer, which as.integer()
  # would make NA: such a count stays a double.
  whole <- function(x) if (is.na(x) || x <= .Machine$integer.max) as.integer(x) else x
  list(tokens_in = whole(tok("paid_in")), tokens_out = whole(tok("paid_out")),
       tokens_cached = whole(tok("paid_cached_in")),
       tokens_cache_write = if (!isTRUE(complete)) NA_integer_ else
         whole(ag_cache_write_tokens(steps)),
       tokens_reasoning = whole(tok("paid_reasoning")),
       seconds = if (is.numeric(elapsed) && length(elapsed) == 1L && !is.na(elapsed)) {
         round(elapsed, 1)
       } else since,
       compactions = sum(events == "event.compaction"),
       refusals = ag_refused_replies(steps),
       governor_refusals = sum(vapply(trs, function(t) length(t$refusals), integer(1))))
}

#' How many of a trace's steps hold a reply the provider marked as refused.
#' @noRd
ag_refused_replies <- function(steps) {
  sum(vapply(steps, function(s) {
    v <- s$finish_reason
    is.character(v) && length(v) == 1L && v %in% c("refusal", "content_filter")
  }, logical(1)))
}

#' Wall-clock seconds since `started`, a time as run.json holds it: for a
#' resumed run this includes the time it sat stopped. NA when it does not
#' read as a time.
#' @noRd
ag_seconds_since <- function(started) {
  t0 <- tryCatch(as.POSIXct(started, format = "%Y-%m-%dT%H:%M:%S%z"), error = function(e) NA)
  if (length(t0) != 1L || is.na(t0)) return(NA_real_)
  round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
}

#' result.json of a run folder, as a list, or NULL.
#' @noRd
ag_read_result <- function(run_dir) {
  f <- file.path(run_dir, "result.json")
  if (!file.exists(f)) return(NULL)
  jsonlite::fromJSON(f, simplifyVector = FALSE)
}

#' The user's settings for line ends in the checkout `top`, as options for
#' ag_git(), which reads none of the user's own. The files there were written
#' under them, so a patch fits only when git knows them. Reading a setting
#' runs no hook and no filter. The user's attributes file sets line ends too:
#' the one a setting names, else the one git reads by default. The machine's
#' file can be named by no option: ag_git() reads it when asked to.
#' @noRd
ag_line_ends <- function(top) {
  get <- function(...) {
    ag_without_git_context(suppressWarnings(
      ag_run_program(ag_find_program("git"), ag_shell_arg(c("-C", top, "config", ...)), stdout = TRUE,
              stderr = FALSE)))
  }
  ends <- unlist(lapply(c("core.autocrlf", "core.eol"), function(key) {
    v <- get("--get", key)
    if (length(v) == 1L && grepl("^[A-Za-z0-9]+$", v)) c("-c", paste0(key, "=", v))
  }))
  own <- get("--path", "--get", "core.attributesFile")
  if (length(own) != 1L) {
    base <- Sys.getenv("XDG_CONFIG_HOME")
    if (!nzchar(base)) base <- file.path(Sys.getenv("HOME"), ".config")
    own <- file.path(base, "git", "attributes")
    if (!file.exists(own)) own <- ""
  }
  c(ends, if (nzchar(own)) c("-c", paste0("core.attributesFile=", own)))
}

#' Apply `patch` to the working tree of `repo` after checking that it
#' applies cleanly. Returns whether it was applied.
#' @noRd
ag_apply_patch <- function(repo, patch) {
  f <- tempfile("ag-apply-", fileext = ".diff")
  on.exit(unlink(f), add = TRUE)
  writeBin(ag_text_bytes(patch), f)
  top <- ag_git(c("-C", repo, "rev-parse", "--show-toplevel"))
  ok <- tryCatch({
    # The change is applied as it was tested, whatever apply.whitespace says.
    pre <- c("-C", top, ag_line_ends(top), "apply", "--whitespace=nowarn")
    ag_git(c(pre, "--check", f), machine_attributes = TRUE)
    ag_git(c(pre, f), machine_attributes = TRUE)
    TRUE
  }, ag_sandbox_error = function(e) {
    warning(sprintf("The patch was not applied: %s", conditionMessage(e)), call. = FALSE)
    FALSE
  })
  ok
}

#' Whether a run that was killed had applied its patch to the repository,
#' given what run.json says of it. A change whose applying began and has no
#' recorded end is looked for in the working tree and never applied again:
#' a person may have changed the files since.
#' @noRd
ag_patch_was_applied <- function(repo, patch, said) {
  if (!identical(said, "started")) return(identical(said, "applied"))
  f <- tempfile("ag-apply-", fileext = ".diff")
  on.exit(unlink(f), add = TRUE)
  writeBin(ag_text_bytes(patch), f)
  there <- tryCatch({
    top <- ag_git(c("-C", repo, "rev-parse", "--show-toplevel"))
    ag_git(c("-C", top, ag_line_ends(top), "apply", "--whitespace=nowarn", "--reverse", "--check", f),
           machine_attributes = TRUE)
    TRUE
  }, ag_sandbox_error = function(e) FALSE)
  if (!there) {
    warning(paste("The run was killed while its patch was being applied, and the repository",
                  "does not hold it whole. It was not applied again: compare the repository",
                  "with patch.diff in the run folder."), call. = FALSE)
  }
  there
}

#' The result of a run
#'
#' `ag_result()` reads the result of a run from its folder: the terminal
#' state, why it stopped, its failure kind (see "Failure kinds" in
#' [ag_run()]), the numbers, and the patch.
#'
#' @param run_dir A run folder written by [ag_run()].
#' @return An object of class `ag_result`, as [ag_run()] returns, without
#'   the live trace: `trace` is `NULL`, so read `trace.json` in the folder
#'   with [hr_trace_read()]. A field that was `NA` in the run's result, such
#'   as the `failure_kind` of a run that passed, is `NULL` here. A run with no
#'   result yet is an error of class `gr_bad_setting`; so is one that was
#'   resumed and is going on or was killed, whose `result.json` is from before
#'   the resume.
#' @seealso [ag_run()], [ag_report()] for the run's page, [ag_diagnose()] for
#'   what went wrong in one run or a folder of them
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
#'               run_dir = tempfile("run-"))
#' back <- ag_result(res$run_dir)
#' back$status
#' back$stop_reason
ag_result <- function(run_dir) {
  res <- ag_read_result(run_dir)
  stale <- ag_result_old(run_dir, res)
  if (is.null(res) || stale) {
    ag_abort(paste0(if (stale) {
                      sprintf("The result.json in '%s' is from before the run was last resumed.", run_dir)
                    } else sprintf("No result.json in '%s'.", run_dir),
                    if (ag_checkpoint_there(run_dir)) {
                      " The run is going on, or was killed: ag_resume() finishes a killed run."
                    }), "gr_bad_setting")
  }
  pf <- file.path(run_dir, "patch.diff")
  patch <- if (file.exists(pf)) ag_bytes_text(readBin(pf, "raw", file.size(pf))) else ""
  # result.json holds an unknown cost as null; it is NA here, never missing.
  if (isTRUE(res$spend_unknown)) res$spent_usd <- NA_real_
  structure(c(res, list(patch = patch, run_dir = normalizePath(run_dir, winslash = "/"),
                        trace = NULL)), class = "ag_result")
}

#' @export
print.ag_result <- function(x, ...) {
  cat(sprintf("<ag_result> %s: %s\n", x$status, x$meaning %ag||% ""))
  cat(sprintf("  stopped because: %s\n", x$stop_reason %ag||% "NA"))
  spent <- suppressWarnings(as.numeric(x$spent_usd %ag||% NA_real_))
  cat(sprintf("  %d steps, %d model calls, %s\n", as.integer(x$steps), as.integer(x$calls),
              if (length(spent) == 1L && !is.na(spent)) {
                sprintf("%s US dollars spent", ag_usd_text(spent, nsmall = 2))
              } else {
                sprintf("cost unknown (a model with no registered price; at least %s US dollars)",
                        ag_usd_text(as.numeric(x$spent_known_usd %ag||% 0), nsmall = 2))
              }))
  if (length(x$rounds)) {
    cat(sprintf("  test rounds: %s\n", paste(vapply(x$rounds, function(r) r$verdict, ""),
                                             collapse = ", ")))
  }
  for (v in x[["verdicts"]]) {
    cat(sprintf("  %s (advice only): %s%s\n", v$verifier, v$status,
                if (nzchar(v$detail %ag||% "")) paste0(", ", v$detail) else ""))
  }
  cat(sprintf("  patch: %d lines%s\n", as.integer(x$patch_lines),
              if (isTRUE(x$applied)) ", applied to the repository" else ""))
  if (!is.null(x$delivered)) cat(sprintf("  branch: %s\n", x$delivered$branch))
  if (length(x$ignored_included)) {
    cat(sprintf("  in the patch: %d new file(s) a .gitignore covers (ignored_included)\n",
                length(x$ignored_included)))
  }
  if (length(x$ignored_files)) {
    cat(sprintf("  not in the patch: %d new file(s) left out of it (ignored_files)\n",
                length(x$ignored_files)))
  }
  if (length(x$ignored_lost)) {
    cat(sprintf("  lost when the run resumed: %d new file(s) the patch did not hold (ignored_lost)\n",
                length(x$ignored_lost)))
  }
  cat(sprintf("  folder: %s\n", x$run_dir))
  invisible(x)
}

#' Resume a stopped run
#'
#' `ag_resume()` starts a run again from its last checkpoint: a new sandbox
#' at the commit the run started from (the `base_commit` of run.json, not
#' where the task's `ref` points now) with the checkpoint's patch applied,
#' the model's notes (`scratch.file`) and the tool output kept under
#' `.harnessr/spill/` put back, the conversation as it was, and the caps
#' less what the run had used. New files the patch does not hold (see
#' `ignored_files` in [ag_run()]) are not in the new sandbox: the model is
#' told their names, and the result lists them as `ignored_lost`. A run whose starting commit is no longer in
#' the repository cannot resume (class `ag_not_resumable`). A run folder
#' written before the commit was recorded resumes from where `ref` points
#' now, and its trace says which commit that was (a `"base_commit"` guard
#' event). A run that ended
#' `"stopped"` or `"error"`, or that was killed while running, can resume;
#' one that ended in another state and has its result is done, and so is one whose error is the
#' harness's own verdict on the run: `stop_reason` `"task_invalid"` (the
#' baseline found the hidden tests already pass) or `"secret_in_output"`. A run
#' that failed before its first step (`error_kind` `"sandbox"`, `"prepare"`,
#' `"instructions"` or `"baseline"`, with no steps) asked no model and has
#' nothing to go on with: start a new one.
#' Those are refused with an error of class `ag_not_resumable`. The
#' configuration must be the one the run started with: its hash is checked,
#' and so are the texts of its prompt set and the tools of `tools.extra`
#' (class `ag_config_mismatch`).
#'
#' A run that is still going cannot be resumed, nor can one that another
#' process is resuming: two would each spend what is left of its caps. While a
#' process works on a run, the run folder holds a folder `.running`, which
#' names it. A resume finds out whether that process is alive and is refused
#' with an error of class `ag_run_busy` if it is, or if that cannot be told,
#' as when it ran on another machine. If you know that it is dead, delete
#' `.running` and resume.
#'
#' Each reply is saved with its cost before its tools or the tests run, so a
#' run killed there keeps the reply it paid for, and its caps count it. A
#' request the run was waiting on when it was killed is not counted: there
#' was no reply to say what it cost, and the provider may charge for it.
#' When `checkpoint.rds` could not be written or replaced (another program held
#' it open, say), the run ends `"error"`, the newest state is in
#' `.checkpoint.rds` in the same folder, and the resume starts from there.
#' Where only an older one can be read, the caps still count what
#' `result.json` and `spent_usd.txt` say was used.
#'
#' A run killed after it ended and before its result was written (while a
#' verifier of `verifier.extra` gave its opinion, say) is finished from its
#' checkpoint: the actor is asked nothing, the tests do not run again, and the
#' patch is checked and delivered as [ag_run()] does. A branch that was made
#' or a patch that was applied before the kill is not made or applied again.
#'
#' A run stopped in the middle of a step (a kill, an interrupt, or an error
#' inside a tool) has tool calls the model made and never got a result for. The
#' resumed conversation answers each of them with a note that the call was
#' interrupted and may or may not have taken effect, since a provider
#' refuses a conversation with an unanswered tool call.
#'
#' A run stopped after the model's final reply and before its tests gave a
#' result (a kill, an interrupt, or an error of the sandbox) runs those tests first
#' when it resumes, also when a cap is used up. The model is asked again only
#' when they fail, and repair rounds and budget are left.
#'
#' A resume you ask for removes the `STOP` file it finds. A stop asked for after
#' that, also while the sandbox is built, stops the resumed run. A resume the
#' run makes itself (`loop.auto_resume`) leaves the file there: a run asked to
#' stop, also during the wait before such a resume, sends no further request
#' and ends `"stopped"`.
#'
#' @param run_dir The run folder.
#' @param client The client to continue with.
#' @param config The original configuration or the one saved after profile
#'   selection. With either, or with `NULL`, the run uses the saved settings.
#'   Another configuration is refused, with an error of class
#'   `ag_config_mismatch`.
#' @param allow_uncapped As in [ag_run()], asked for again on every resume.
#' @param ... Passed to the sandbox. An argument the sandbox does not take
#'   is refused (class `gr_bad_setting`) before anything in the run folder
#'   changes.
#' @param approve As in [ag_run()]: the function that asks a person about a
#'   call the policy wants approved. It is not kept in the run folder, so
#'   give it again; a resume without it denies every call the policy would
#'   ask about, and each counts toward `safety.max_denials`.
#' @param approve_rules As in [ag_run()], and like `approve` given again on
#'   every resume.
#' @param keep_sandbox Whether to keep the sandbox's folder after the run.
#' @return An `ag_result`, as [ag_run()] returns.
#' @seealso [ag_run()], [ag_replay()]
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' # A run that is told to stop: a file called STOP in its folder, which any
#' # session can write, ends it before the next step.
#' run_dir <- tempfile("run-")
#' stopping <- hr_mock_client(function(messages, params) {
#'   writeLines("stop", file.path(run_dir, "STOP"))
#'   "Let me look at f() first."
#' })
#' res <- ag_run(task, stopping, hr_config("automated"), model = "mock-model",
#'               run_dir = run_dir)
#' res$status
#' ag_resume(run_dir, scripted_model())$status
ag_resume <- function(run_dir, client, config = NULL, allow_uncapped = FALSE, ...,
                      approve = NULL, keep_sandbox = FALSE, approve_rules = NULL) {
  ag_plain_args()
  # Held for the resumes the run makes itself as well. A folder that is no run
  # is refused below.
  if (ag_is_string(run_dir) && ag_checkpoint_there(run_dir)) {
    claim <- ag_run_claim(run_dir)
    on.exit(ag_run_release(claim), add = TRUE)
  }
  got <- ag_resume_once(run_dir, client, config = config, allow_uncapped = allow_uncapped, ...,
                        approve = approve, keep_sandbox = keep_sandbox,
                        approve_rules = approve_rules)
  ag_auto_resume(got$res, got$state, client, got$values, got$offline, allow_uncapped,
                 approve = approve, keep_sandbox = keep_sandbox, approve_rules = approve_rules,
                 sandbox_args = list(...))
}

#' One resume: its result and the loop's last state. `auto` is NULL for a
#' person's resume, else why the run resumed by itself, which is logged.
#' @noRd
ag_resume_once <- function(run_dir, client, config = NULL, allow_uncapped = FALSE, ...,
                           approve = NULL, keep_sandbox = FALSE, approve_rules = NULL,
                           auto = NULL) {
  ag_check_flag(allow_uncapped, "allow_uncapped")
  ag_check_approve_rules(approve_rules)
  ag_check_flag(keep_sandbox, "keep_sandbox")
  if (!is.null(approve) && !is.function(approve)) {
    ag_abort("`approve` must be NULL or a function of (call, reason).", "gr_bad_setting")
  }
  meta <- ag_read_run(run_dir)
  spent_stop <- file.exists(file.path(run_dir, "STOP"))
  saved <- readRDS(file.path(run_dir, "config.rds"))
  allowed <- c(meta$config_hash, meta[["config_given_hash"]])
  if (!identical(hr_config_hash(saved), meta$config_hash) ||
      (!is.null(config) && !hr_config_hash(config) %in% allowed)) {
    ag_abort(paste("The configuration differs from the one the run started with, so the run",
                   "cannot resume. Start a new run instead."), "ag_config_mismatch")
  }
  config <- saved
  v <- config$values
  extra <- ag_extra_tools(v[["tools.extra"]],
                          ag_tool_profiles()[[ag_setting(v, "tools.catalog")]], v[["tools.omit"]])
  now <- if (length(extra)) ag_extra_tool_record(extra) else NULL
  if (!identical(jsonlite::toJSON(ag_marked(now), auto_unbox = TRUE, null = "null"),
                 jsonlite::toJSON(ag_marked(meta$extra_tools), auto_unbox = TRUE, null = "null"))) {
    ag_abort(paste("A tool offered through tools.extra changed since the run started, so the",
                   "run cannot resume. Start a new run instead."), "ag_config_mismatch")
  }
  # The configuration names the set, and a set registered anew under that name
  # has other texts. A folder written before the set was recorded has none.
  if (!is.null(meta$prompt_set) && !identical(meta$prompt_set, attr(ag_run_prompts(v), "id"))) {
    ag_abort(sprintf(paste("The texts of the prompt set '%s' changed since the run started, so the",
                           "run cannot resume. Start a new run instead."),
                     ag_setting(v, "prompts.set")), "ag_config_mismatch")
  }
  cp <- ag_checkpoint_read(run_dir)
  prior <- ag_read_result(run_dir)
  # A result an earlier segment left says nothing of the segment that saved
  # the checkpoint: that one was killed before it wrote its own.
  last <- if (!ag_result_stale(prior, cp)) prior
  cp <- ag_checkpoint_floor(cp, last, run_dir)
  status <- last$status %ag||% cp$status
  finishing <- is.null(last) && cp$status %in% .ag_ended
  if (!finishing && !status %in% c("stopped", "error", "running")) {
    ag_abort(sprintf("The run ended '%s', which is final; it cannot resume.", status),
             "ag_not_resumable")
  }
  # Two errors are the harness's own verdict on the run, not a failure to
  # carry on from. A resume would skip the check that gave the verdict (the
  # baseline runs only when a run starts), so an invalid task could end as
  # a pass.
  reason <- last$stop_reason %ag||% cp$stop_reason
  if (identical(status, "error") && length(reason) == 1L && reason %in% .ag_final_errors) {
    ag_abort(sprintf(paste("The run ended in the error '%s', which is the harness's verdict on",
                           "the run and is final; it cannot resume. Start a new run instead."),
                     reason), "ag_not_resumable")
  }
  knowledge <- ag_resume_knowledge(v[["knowledge.sources"]], meta$environment)
  task <- ag_task_from_meta(meta)
  run_model <- meta[["model"]] %ag||% config$values[["model.actor"]] %ag||% ag_client_model(client)
  client <- ag_client_transport(client, config$values)
  pre <- ag_preflight(client, config, meta$sandbox, allow_uncapped, model = run_model,
                      approve_rules = approve_rules)
  # Checked before anything in the run folder changes: a misspelt argument
  # must not cost the run its STOP file.
  ag_check_sandbox_args(pre$sandbox, list(...))
  base_ref <- ag_run_base_ref(meta, task)
  old_opts <- hr_options(c(hr_config_options(config), list(offline_only = ag_offline_only(pre))))
  on.exit(hr_options(old_opts), add = TRUE)
  sb <- do.call(ag_sandbox, c(list(task$repo, ref = base_ref, kind = pre$sandbox),
                              ag_run_sandbox_args(pre$sandbox, config$values, list(...))))
  on.exit(if (!keep_sandbox) sb$dispose(), add = TRUE)
  ag_run_prepare(sb, task)
  tryCatch(sb$reset(cp$patch), ag_sandbox_error = function(e) {
    # With the starting commit recorded the patch applies to it. Without,
    # the sandbox is at where `ref` points today, which may have moved.
    if (ag_is_string(meta$base_commit)) stop(e)
    ag_abort(sprintf(paste0(
      "The checkpoint's changes do not apply to commit %s, where '%s' points now. The run ",
      "folder does not record the commit the run started from, and the repository has ",
      "changed since, so the run cannot resume. Start a new run instead. (%s)"),
      substr(sb$base, 1L, 12L), task$ref, conditionMessage(e)), "ag_not_resumable")
  })
  ag_restore_harness_files(sb, cp, run_dir, config$values[["scratch.file"]])
  # New files the patch did not hold are not in this workspace. A run that is
  # only being finished needs none of them, and lists them in its result.
  lost <- if (finishing) character(0) else ag_lost_files(sb, cp$left_out)
  gone <- unique(c(as.character(unlist(cp$ignored_lost)), lost))
  # A person's resume spends the request to stop. A resume of the run's own
  # leaves it for the loop, which ends the run before anything is sent.
  # One made since this resume was called, while the sandbox was built, is new.
  if (is.null(auto) && spent_stop) unlink(file.path(run_dir, "STOP"), expand = FALSE)
  # A model with no price may be new to this segment (its price was dropped,
  # or the run was not allowed uncapped before): the run says so from here.
  if (isTRUE(pre$unpriced) && !isTRUE(meta$usd_cap_unenforced)) {
    meta$usd_cap_unenforced <- TRUE
    meta$uncapped <- isTRUE(allow_uncapped) && !pre$offline
    ag_write_json(meta, file.path(run_dir, "run.json"))
  }
  governor <- ag_governor_left(config, cp)
  # One more than the segments there are: those result.json counts, and any
  # whose trace is in the folder. A resume that was killed left its trace
  # (saved with every checkpoint) and no result, and must not be written over.
  segment <- max(as.integer(prior$resumes %ag||% 0L), as.integer(cp$segment %ag||% 0L),
                 ag_resume_segments(run_dir)) + 1L
  # The segment before this one, when its saved trace stops short of the
  # checkpoint: it was killed between two saves (loop.trace_save).
  last_trace <- ag_trace_file(segment - 1L)
  partial <- unique(c(as.character(unlist(cp$traces_partial)),
                      if (ag_trace_behind(file.path(run_dir, last_trace), cp$step,
                                          isTRUE(cp$reply))) last_trace))
  tr <- hr_trace(run_id = meta$run_id, governor = governor, purpose = "agent run, resumed",
                 meta = list(task = task$id, config_hash = meta$config_hash, resume = segment))
  ag_run_begun(run_dir, tr)
  ag_log_unpriced(tr, pre, run_model)
  ag_log_base_commit(tr, meta, sb, task)
  if (!is.null(auto) && ag_stop_asked(run_dir)) {
    hr_trace_event(tr, "guard", guard = "auto_resume", outcome = "stopped",
                   reason = "asked to stop before the run went on", config_key = "loop.auto_resume")
  } else if (!is.null(auto)) {
    meta$auto_resumes <- as.integer(meta$auto_resumes %ag||% 0L) + 1L
    hr_trace_event(tr, "guard", guard = "auto_resume", outcome = "resumed", reason = auto,
                   config_key = "loop.auto_resume")
    ag_write_json(meta, file.path(run_dir, "run.json"))
  }
  ctx <- ag_run_ctx(task, client, config, meta[["model"]] %ag||% NULL, sb, tr, run_dir,
                    approve = approve, approve_rules = approve_rules, knowledge = knowledge,
                    prior = list(spent_usd = cp$spent_usd %ag||% 0, calls = cp$calls %ag||% 0,
                                 elapsed_s = cp$elapsed_s %ag||% 0, tokens = cp$tokens %ag||% 0,
                                 spend_unknown = isTRUE(cp$spend_unknown),
                                 ignored_lost = if (length(gone)) gone,
                                 traces_partial = if (length(partial)) partial),
                    segment = segment)
  if (!is.null(approve_rules)) {
    meta$approve_rules <- ag_approve_record(approve_rules)
    ag_write_json(meta, file.path(run_dir, "run.json"))
  }
  state <- ag_state_from_checkpoint(cp, ctx)
  if (length(lost)) {
    n <- length(lost) + max(0L, (cp$left_out$n %ag||% 0L) - length(cp$left_out$files))
    hr_trace_event(tr, "guard", guard = "ignored_files", outcome = "lost_on_resume",
                   paths = utils::head(lost, 50L),
                   detail = sprintf(paste("%d new file(s) the patch did not hold are not in the",
                                          "resumed workspace"), n))
    ag_note_lost(state, lost, n)
  }
  done <- attr(governor, "exhausted")
  if (finishing) {
    state$status <- cp$status
    state$stop_reason <- cp$stop_reason
    ctx$finishing <- TRUE
    ctx$saver$left_out <- cp$left_out
    hr_trace_event(tr, "guard", guard = "unfinished_run", outcome = "finished",
                   reason = sprintf("the run was killed after it ended '%s', before its result was written",
                                    cp$status))
  } else if (length(done) && (isTRUE(state$finish_pending) || isTRUE(state$asked_again))) {
    ag_run_loop(state, ctx, config$values, fn = ag_finish_used_up(done[1], run_dir))
  } else if (length(done)) {
    hr_trace_event(tr, "cap", limit = done[1], value = "used up before the resume")
    state$status <- "budget"
    state$stop_reason <- paste(done[1], "was used up before the resume")
  } else {
    ag_run_loop(state, ctx, config$values)
  }
  res <- ag_finish(state, ctx, task, config, run_dir, list(tr), meta, segment = segment)
  list(res = res, state = state, values = config$values, offline = pre$offline)
}

#' What a resume runs in place of the loop when the cap `limit` is used up and
#' the model's final reply still waits for its tests, or for the request to go
#' on that a run which began from a patch makes: those tests, which a
#' run that was not interrupted also runs after its last request. Nothing is
#' sent, so tests that fail end the run at the cap. The work stays as the
#' model left it then: a fresh repair would undo it with nobody to start over.
#' @noRd
ag_finish_used_up <- function(limit, run_dir) {
  function(state, ctx) {
    if (ag_stop_asked(run_dir)) {
      why <- if (file.exists(ctx$stop_file)) "stop_file" else "stop_requested"
      hr_trace_event(ctx$trace, "cap", limit = why, value = state$step)
      state$status <- "stopped"
      state$stop_reason <- why
      return(state)
    }
    ctx$repair_strategy <- NULL
    if (isTRUE(state$finish_pending)) {
      hr_trace_event(ctx$trace, "guard", guard = "pending_gate", outcome = "run",
                     reason = "the run stopped before the test gate gave a result")
      ag_loop_finish(state, ctx)
    }
    # There is no request left to ask once more with.
    if (isTRUE(state$asked_again)) ag_loop_unasked(state, ctx, limit)
    if (identical(state$status, "running")) {
      hr_trace_event(ctx$trace, "cap", limit = limit, value = "used up before the resume")
      state$status <- "budget"
      state$stop_reason <- paste(limit, "was used up before the resume")
    }
    state
  }
}

#' The commit a resume or a replay builds its sandbox from: the one run.json
#' recorded when the run started (`base_commit`), so a branch that moved
#' since changes nothing. An error of class ag_not_resumable when that
#' commit is no longer in the repository. For a run folder written before
#' the commit was recorded, the task's `ref`, as before.
#' @noRd
ag_run_base_ref <- function(meta, task) {
  commit <- meta$base_commit
  if (!ag_is_string(commit)) return(task$ref)
  there <- tryCatch({
    ag_git(c("-C", task$repo, "cat-file", "-e", paste0(commit, "^{commit}")))
    TRUE
  }, error = function(e) FALSE)
  if (!there) {
    ag_abort(sprintf(paste0("The run started from commit %s, which is not in the repository at ",
                            "'%s' any more, so its workspace cannot be built again."),
                     commit, task$repo), "ag_not_resumable")
  }
  commit
}

#' Say in the trace which commit a resumed segment was built from, and
#' whether it is the one the run recorded when it started. A run folder
#' with no recorded commit was built from where the task's `ref` points
#' now, which may not be where the run started.
#' @noRd
ag_log_base_commit <- function(tr, meta, sb, task) {
  recorded <- ag_is_string(meta$base_commit)
  hr_trace_event(tr, "guard", guard = "base_commit",
                 outcome = if (recorded) "recorded" else "unrecorded", commit = sb$base,
                 detail = if (recorded) {
                   sprintf("built from commit %s, where the run started", sb$base)
                 } else {
                   sprintf(paste("built from commit %s, where '%s' points now; the run folder",
                                 "does not record the commit the run started from"),
                           sb$base, task$ref)
                 })
  invisible(tr)
}

#' The highest n of the trace-resume-<n>.json files in a run folder; 0 when
#' there is none.
#' @noRd
ag_resume_segments <- function(run_dir) {
  f <- ag_list_files(run_dir, pattern = "^trace-resume-[0-9]+\\.json$")
  if (!length(f)) return(0L)
  max(as.integer(sub("^trace-resume-([0-9]+)\\.json$", "\\1", f)))
}

#' Stop, with class gr_bad_setting, when `args` (the `...` meant for a
#' sandbox) holds an argument the sandbox kind `kind` does not take.
#' @noRd
ag_check_sandbox_args <- function(kind, args) {
  if (!length(args)) return(invisible(NULL))
  fmls <- names(formals(ag_entry("sandboxes", kind, "sandbox")$fn))
  nms <- names(args) %ag||% rep("", length(args))
  bad <- if ("..." %in% fmls) nms[!nzchar(nms)] else {
    nms[!nzchar(nms) | !nms %in% c("dir", setdiff(fmls, c("repo", "ref")))]
  }
  if (length(bad)) {
    ag_abort(sprintf("The '%s' sandbox takes no argument %s.", kind,
                     paste0("`", ifelse(nzchar(bad), bad, "<unnamed>"), "`", collapse = ", ")),
             "gr_bad_setting")
  }
  invisible(NULL)
}

#' The states a run ends in for good, which leave nothing to go on with.
#' @noRd
.ag_ended <- c("passed", "failed", "submitted", "budget", "guard", "denied")

#' Whether `result`, a run folder's result.json, was written by a segment of
#' the run before the one that saved the checkpoint `cp`. FALSE with no
#' result, and for a checkpoint saved before it named its segment.
#' @noRd
ag_result_stale <- function(result, cp) {
  !is.null(result) && !is.null(cp$segment) &&
    as.integer(cp$segment) > as.integer(result$resumes %ag||% 0L)
}

#' Whether the result.json of a run folder, read as `result`, is one that a
#' later resume left behind when it was killed, or has not replaced yet. FALSE
#' with no checkpoint that can be read.
#' @noRd
ag_result_old <- function(run_dir, result) {
  if (is.null(result) || !ag_checkpoint_there(run_dir)) return(FALSE)
  tryCatch(isTRUE(ag_result_stale(result, ag_checkpoint_read(run_dir))), error = function(e) FALSE)
}

#' The stop reasons of an "error" run that are a verdict, not a failure: the
#' baseline found the task invalid, or a credential's value was in what the
#' run would have delivered. ag_resume() refuses them.
#' @noRd
.ag_final_errors <- c("task_invalid", "secret_in_output")

#' run.json of a run folder, or an error saying it is not one.
#' @noRd
ag_read_run <- function(run_dir) {
  f <- file.path(run_dir, "run.json")
  if (!file.exists(f) || !ag_checkpoint_there(run_dir)) {
    early <- if (file.exists(f)) ag_read_result(run_dir)
    if (identical(early$status, "error") && any(early$error_kind %in% .ag_early_stages)) {
      ag_abort(sprintf(paste("The run in '%s' failed before its first step (%s), so no model was",
                             "asked and there is nothing to go on with. Start a new run instead."),
                       run_dir, early$stop_reason), "ag_not_resumable")
    }
    ag_abort(sprintf("'%s' is not a run folder with a checkpoint.", run_dir), "gr_bad_setting")
  }
  meta <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  if (is.null(meta[["model"]]) || identical(meta[["model"]], NA)) meta[["model"]] <- NULL
  meta
}

#' The loop state a checkpoint holds, with the guards of `ctx` restored.
#' @noRd
ag_state_from_checkpoint <- function(cp, ctx) {
  closed <- ag_close_open_calls(cp$messages)
  state <- ag_loop_state(closed$messages)
  if (closed$n > 0L) {
    hr_trace_event(ctx$trace, "guard", guard = "open_tool_calls", outcome = "closed",
                   detail = sprintf(paste("%d tool call(s) had no result when the run stopped;",
                                          "each was answered with a note"), closed$n))
  }
  for (f in c("step", "denials", "continuations", "round", "rounds", "best", "final_text",
              "cut_text", "verdict", "nudged_empty", "asked_again", "warned_budget", "max_output",
              "baseline")) {
    if (!is.null(cp[[f]])) assign(f, cp[[f]], envir = state)
  }
  # A reply with no tool calls at the end is a final one: every other such
  # reply is followed by a message of the harness. So the run stopped before
  # the test gate gave a result.
  last <- if (length(state$messages)) state$messages[[length(state$messages)]]
  if (identical(last$role, "assistant") && !length(last$tool_calls)) {
    state$finish_pending <- TRUE
    state$final_text <- paste0(state$cut_text, as.character(last$content %ag||% ""))
  }
  state$status <- "running"
  state$stop_reason <- NA_character_
  ctx$guards$bad <- cp$guards$bad %ag||% 0L
  ctx$guards$recent <- cp$guards$recent %ag||% character(0)
  ctx$guards$nudged_repeat <- isTRUE(cp$guards$nudged_repeat)
  # Settings the model changed stay changed after a resume.
  if (is.environment(ctx$live)) {
    for (k in names(cp$live)) ctx$live[[k]] <- cp$live[[k]]
  }
  state
}

#' What a tool call is answered with when the run stopped before its result
#' was recorded.
#' @noRd
.ag_open_call_note <- paste(
  "The run was interrupted before this call returned a result, so there is none.",
  "The call may or may not have taken effect: check before you repeat it.")

#' Answer the tool calls a conversation leaves open. A run stopped inside a
#' step (an interrupt, an error in a tool) is saved with an assistant message
#' whose later calls have no tool message, and a provider refuses such a
#' conversation. Each open call of the last assistant message that made
#' calls gets a tool message saying so, placed with the results that are
#' there. Calls and results are paired one to one, in order, so a repeated
#' or missing id does not hide an open call. Returns `messages` and `n`, how many calls were answered.
#' @noRd
ag_close_open_calls <- function(messages) {
  has_calls <- vapply(messages, function(m) {
    identical(m$role, "assistant") && length(m$tool_calls) > 0L
  }, logical(1))
  if (!any(has_calls)) return(list(messages = messages, n = 0L))
  at <- max(which(has_calls))
  after <- if (at < length(messages)) seq.int(at + 1L, length(messages)) else integer(0)
  is_tool <- vapply(messages[after], function(m) identical(m$role, "tool"), logical(1))
  answered <- vapply(messages[after][is_tool],
                     function(m) as.character(m$tool_call_id %ag||% NA_character_), "")
  # Each result answers one call: ids come from the model, so they can repeat
  # or be missing, and two calls with one id and one result leave one open.
  left <- answered
  open <- list()
  for (cl in messages[[at]]$tool_calls) {
    hit <- match(as.character(cl$id %ag||% NA_character_), left)
    if (is.na(hit)) open[[length(open) + 1L]] <- cl else left <- left[-hit]
  }
  if (!length(open)) return(list(messages = messages, n = 0L))
  notes <- lapply(open, function(cl) {
    list(role = "tool", tool_call_id = cl$id, content = .ag_open_call_note,
         source = paste0("tool:", cl$name))
  })
  # After the results already there, before anything that follows them.
  last <- if (any(is_tool)) max(after[is_tool]) else at
  list(messages = c(messages[seq_len(last)], notes,
                    if (last < length(messages)) messages[seq.int(last + 1L, length(messages))]),
       n = length(open))
}

#' The governor of a resumed run: the configuration's caps less what the run
#' used before it stopped, wall clock included. A cap already used up is
#' named in the attribute `exhausted`, and the resumed run ends at once, after
#' the tests of a final reply that waits for them. A verifier or a later
#' opinion then sends nothing either, unless steps alone are used up. When what
#' is left is no more than the session's reserve, only a closing request can be
#' sent, and the run ends on its budget.
#' @noRd
ag_governor_left <- function(config, cp) {
  v <- config$values
  used <- list(budget.max_calls = cp$calls %ag||% 0, budget.max_usd = cp$spent_usd %ag||% 0,
               budget.max_steps = cp$step %ag||% 0,
               budget.max_wall_clock_s = cp$elapsed_s %ag||% 0,
               budget.max_tokens = cp$tokens %ag||% 0)
  left <- lapply(names(used), function(k) {
    cap <- v[[k]]
    if (is.null(cap) || !is.finite(cap)) cap else cap - used[[k]]
  })
  names(left) <- names(used)
  done <- names(left)[vapply(left, function(x) is.numeric(x) && is.finite(x) && x <= 0, logical(1))]
  if (length(done)) left[done] <- list(NULL)
  whole <- function(x) if (is.numeric(x) && is.finite(x)) max(1, floor(x)) else x
  calls <- if (length(setdiff(done, "budget.max_steps"))) 0 else whole(left$budget.max_calls)
  hold <- function(k, of) min(ag_config_hold(config, k), of %ag||% Inf)
  g <- hr_governor(max_calls = calls, max_cost_usd = left$budget.max_usd,
                   reserve_calls = hold("calls", calls),
                   reserve_usd = hold("usd", left$budget.max_usd),
                   max_steps = whole(left$budget.max_steps),
                   max_wall_clock_s = left$budget.max_wall_clock_s,
                   max_tokens_total = whole(left$budget.max_tokens))
  attr(g, "exhausted") <- done
  g
}

#' Replay a recorded run
#'
#' `ag_replay()` runs a recorded run again with no model: the model's replies
#' come from the run's trace ([hr_replay_client()]), and the tools that
#' change files (`bash`, `edit`, `create`) run again in a fresh sandbox of
#' the kind the run was recorded in, at the commit it started from, while
#' the others hand back the observations recorded. A call the policy
#' denied in the run is denied again and takes no recorded observation, and
#' one that was approved is approved from the record, with nobody asked; a
#' `set_parameter` call is applied again. It checks that the
#' replay ends with the patch the run ended with, which is what makes a run
#' reproducible. The patch is taken as the run took it: test files the model
#' added under `safety.new_tests` are left out.
#'
#' The recorded commands are the model's, so they run with the isolation the
#' run had: a run recorded in the container sandbox replays in one, and
#' fails with an error of class `ag_no_container` where there is none. A run
#' whose starting commit is no longer in the repository is refused (class
#' `ag_not_resumable`), and so is one that failed before its first step.
#'
#' For observed and adaptive repairs, replay checks the recorded decisions
#' against fresh visible test results. A difference raises `ag_replay_mismatch`.
#'
#' @param run_dir A run folder from [ag_run()] that ended without a resume.
#' @param ... Passed to the sandbox, such as `image` for `"container"`. An
#'   argument the sandbox does not take is refused (class `gr_bad_setting`).
#' @param sandbox The sandbox kind to replay in; the kind the run was
#'   recorded in (the `sandbox` of run.json) when `NULL`. Pass `"copy"` to
#'   replay a run recorded in a container on this machine, on purpose: the
#'   copy sandbox does not stop network use or reads outside the workspace,
#'   and only the command policy stands in front of the recorded commands.
#' @return A list with `status`, the replay's terminal state; `patch`; and
#'   `same_patch`, whether it equals the recorded `patch.diff`.
#' @seealso [ag_run()], [ag_resume()]; [hr_context_replay()] and
#'   [hr_cache_sim()] to replay a recorded trace under another context
#'   strategy or cache price, and `vignette("observe")`
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
#'               run_dir = tempfile("run-"))
#' ag_replay(res$run_dir)$same_patch
ag_replay <- function(run_dir, ..., sandbox = NULL) {
  meta <- ag_read_run(run_dir)
  config <- readRDS(file.path(run_dir, "config.rds"))
  trace_file <- file.path(run_dir, "trace.json")
  if (file.exists(file.path(run_dir, "trace-resume-1.json"))) {
    ag_abort("A resumed run cannot be replayed; replay covers runs of one segment.",
             "ag_not_resumable")
  }
  task <- ag_task_from_meta(meta)
  if (!is.null(sandbox) && !ag_is_string(sandbox)) {
    ag_abort("`sandbox` must be NULL or one sandbox kind, such as \"copy\".", "gr_bad_setting")
  }
  # The kind the run was recorded in, unless a person names another: the
  # recorded commands are the model's, and run with the isolation it had.
  kind <- sandbox %ag||% meta$sandbox %ag||% "copy"
  ag_check_sandbox_args(kind, list(...))
  base_ref <- ag_run_base_ref(meta, task)
  # A replay never calls a model.
  old_opts <- hr_options(c(hr_config_options(config), list(offline_only = TRUE)))
  on.exit(hr_options(old_opts), add = TRUE)
  recorded <- hr_trace_read(trace_file)
  queue <- ag_recorded_observations(recorded)
  client <- hr_replay_client(trace_file)
  sb <- do.call(ag_sandbox, c(list(task$repo, ref = base_ref, kind = kind),
                              ag_run_sandbox_args(kind, config$values, list(...))))
  on.exit(sb$dispose(), add = TRUE)
  ag_run_prepare(sb, task)
  tr <- hr_trace(governor = ag_governor_left(config, list()), purpose = "agent replay")
  scratch <- tempfile("ag-replay-")
  dir.create(file.path(scratch, "spill"), recursive = TRUE)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  # Nobody is asked in a replay: the recorded answers stand. Whether asking is
  # possible at all is the configuration's to say, so a function goes in here.
  ctx <- ag_run_ctx(task, client, config, meta[["model"]] %ag||% NULL, sb, tr, scratch,
                    approve = function(call, reason) FALSE)
  ctx$checkpoint <- NULL
  ctx$save_reply <- NULL
  if (is.function(ctx$approve)) ctx$approve <- ag_recorded_approver(recorded, tr)
  ctx$rule_approver <- ag_recorded_rules(recorded, tr)
  pos <- 0L
  ctx$tool_runner <- function(call, ctx) {
    pos <<- pos + 1L
    rec <- if (pos <= length(queue)) queue[[pos]]
    if (is.null(rec) || !identical(rec$name, call$name)) {
      ag_abort(sprintf("The replay asked for tool '%s' where the run recorded '%s'.",
                       call$name, rec$name %ag||% "nothing"), "ag_replay_mismatch")
    }
    entry <- ag_state$tools[[call$name]]
    # set_parameter changes no file but changes how the rest of the run is
    # packed, so it runs again too; its recorded observation is what the
    # model is given either way.
    if (isTRUE(entry$mutates) || identical(call$name, "set_parameter")) ag_tool_run(call, ctx)
    ag_observation(rec$observation, identical(rec$status, "ok"), rec$status)
  }
  state <- ag_loop_state(ag_run_messages(task, sb, config$values, meta[["model"]] %ag||% NULL))
  ag_run_loop(state, ctx, config$values)
  if (!is.null(ctx[["repair"]])) {
    decisions <- function(x) {
      steps <- Filter(function(step) identical(step$label, "event.guard") &&
                        identical(step$detail$guard, "repair_progress"), x$steps)
      vapply(steps, function(s) s$detail$decision %ag||% "", "", USE.NAMES = FALSE)
    }
    if (!identical(decisions(recorded), decisions(tr))) {
      ag_abort("Visible repair decisions differ from the saved run.", "ag_replay_mismatch")
    }
  }
  pf <- file.path(run_dir, "patch.diff")
  want <- if (file.exists(pf)) ag_bytes_text(readBin(pf, "raw", file.size(pf))) else ""
  # The patch as ag_finish() takes it: without the model's own test files.
  ag_take_own_tests(ctx)
  patch <- sb$diff()
  list(status = state$status, patch = patch, same_patch = identical(patch, want))
}

#' An approver that gives the answers a recorded run was given. The replay
#' judges the same calls in the same order, so the call being asked about is
#' the recording's next policy event after those `tr` holds already. A call
#' that does not match the recorded one is not approved.
#' @noRd
ag_recorded_approver <- function(recorded, tr) {
  events <- function(x) Filter(function(s) identical(s$label, "event.policy"), x$steps)
  given <- events(recorded)
  function(call, reason) {
    i <- length(events(tr)) + 1L
    d <- if (i <= length(given)) given[[i]]$detail
    same <- identical(d$action, call$name) &&
      identical(as.character(d$call_id %ag||% NA), as.character(call$id %ag||% NA))
    structure(same && identical(d$decision, "allow"), decided_by = "recording")
  }
}

#' The answers a recorded run's approval list gave, for a replay: those of
#' the policy events decided by a rule or by its reviewer. NULL (no opinion)
#' for any other call.
#' @noRd
ag_recorded_rules <- function(recorded, tr) {
  events <- function(x) Filter(function(s) identical(s$label, "event.policy"), x$steps)
  given <- events(recorded)
  function(call) {
    i <- length(events(tr)) + 1L
    d <- if (i <= length(given)) given[[i]]$detail
    if (is.null(d$rule_id) || !identical(d$action, call$name) ||
        !identical(as.character(d$call_id %ag||% NA), as.character(call$id %ag||% NA))) {
      return(NULL)
    }
    list(ok = identical(d$decision, "allow"), decided_by = "recording", rule_id = d$rule_id,
         reason = "The recorded answer.")
  }
}

#' The tool events of a recorded trace for the calls that ran, in order:
#' name, status and the observation the model was given. A call the policy
#' denied has a tool event too (its denial is what the model was told), but
#' it never reached the tool runner, in the run or in a replay, so it is
#' left out: queued, it put every later call one record behind. The policy
#' event of a call comes just before its tool event; a trace with no policy
#' events keeps every tool event.
#' @noRd
ag_recorded_observations <- function(trace) {
  steps <- trace$steps %ag||% list()
  out <- list()
  decision <- NULL
  for (s in steps) {
    if (identical(s$label, "event.policy")) {
      decision <- list(call_id = s$detail$call_id, decision = s$detail$decision)
      next
    }
    if (!identical(s$label, "event.tool")) next
    d <- s$detail
    mine <- !is.null(decision) && identical(as.character(decision$call_id %ag||% NA),
                                            as.character(d$call_id %ag||% NA))
    ran <- !mine || identical(decision$decision, "allow")
    decision <- NULL
    if (!ran) next
    out[[length(out) + 1L]] <- list(name = d$name, status = d$status,
                                    observation = d$observation %ag||% "")
  }
  out
}

#' The sentence that asks for a stated confidence (oversight.self_confidence).
#' @noRd
.ag_confidence_ask <- paste(
  "When you finish, end your final message with one line 'Confidence: N/5', where N",
  "from 1 to 5 says how likely you think your change is to pass the tests.")

#' The stated confidence in a final message, as N/5, or NA when there is no
#' line "Confidence: N/5" with N from 1 to 5. The last such line counts.
#' @noRd
ag_parse_confidence <- function(text) {
  if (is.null(text) || !length(text)) return(NA_real_)
  text <- paste(text, collapse = "\n")
  m <- regmatches(text, gregexpr("(?im)^[ \t*_]*Confidence:[ \t*_]*([1-5])[ \t]*/[ \t]*5[ \t*_.]*$",
                                 text, perl = TRUE))[[1]]
  if (!length(m)) return(NA_real_)
  as.numeric(sub("(?is)^.*?([1-5])[ \t]*/[ \t]*5.*$", "\\1", m[length(m)], perl = TRUE)) / 5
}

#' Record the stated confidence as a signal on the run's trace, before the
#' trace is saved: ag.self_confidence with the value N/5 and the run's
#' outcome, or ag.self_confidence_missing when the final message had no such
#' line. Returns the value, or NA. Nothing reads it during the run.
#' @noRd
ag_record_confidence <- function(tr, final_text, status, task_id) {
  v <- ag_parse_confidence(final_text)
  refs <- list(outcome = as.character(status %ag||% NA))
  if (is.na(v)) {
    hr_signal("ag.self_confidence_missing", TRUE, tr, item_id = task_id %ag||% NA_character_, refs = refs)
  } else {
    hr_signal("ag.self_confidence", v, tr, item_id = task_id %ag||% NA_character_, refs = refs)
  }
  v
}
