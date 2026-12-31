# Run a coding task

`ag_run()` runs a task to one terminal state: it prepares a sandbox from
the task's commit, offers the model the tools, passes every tool call
through the policy, runs the tests when the model finishes and sends the
failures back for repair, and stops at the first cap reached. Your
repository is only read; the change comes back as a patch. Changes you
have not committed are not in the sandbox, so the agent does not see
them.

## Usage

``` r
ag_run(
  task,
  client,
  config = hr_config("laptop"),
  model = NULL,
  run_dir = NULL,
  sandbox = NULL,
  approve = NULL,
  keep_sandbox = FALSE,
  allow_uncapped = FALSE,
  ...,
  approve_rules = NULL,
  deliver = c("patch", "branch")
)
```

## Arguments

- task:

  An
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- client:

  A client that returns tool calls without running them, such as
  `hr_client(model = "claude-sonnet-5-5", api = "messages")` for Claude
  (it caches the repeated conversation) or `hr_client(api = "chat")`, or
  for offline runs
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  or
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md).
  An
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  runs tools itself, so it is refused for tool calls.

- config:

  A run configuration from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).

- model:

  The model to ask; the configuration's `model.actor`, or the client's,
  when `NULL`.

- run_dir:

  The run folder, new or empty. Required: a run writes its record there
  and nowhere else, and harnessr never deletes it. A folder under
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html) is lost when R
  closes.

- sandbox:

  The sandbox kind; the configuration's `safety.sandbox` when `NULL`,
  where `"auto"` is `"container"` for a real model and `"copy"` for an
  offline client.

- approve:

  A function of `(call, reason)` that asks a person about a call the
  policy wants approved, for runs that are not automated. It returns
  `TRUE` to approve. The run records each answer and who gave it:
  `"function"`, or `"person"` when the function returns
  `structure(TRUE, decided_by = "person")`. With `NULL`, the default,
  nobody is asked, also under `"laptop"`: each such call is denied and
  counts toward `safety.max_denials`. An automated or unattended run
  never calls it.

- keep_sandbox:

  Whether to keep the sandbox's folder after the run.

- allow_uncapped:

  Whether a run with a real model may run with its dollar cap switched
  off (`budget.max_usd = Inf`), or on a model with no registered price,
  whose cost the dollar cap cannot hold: the run's own, the one that
  writes its summaries (`model.summarizer`) or the reviewer's of
  `approve_rules`. `FALSE`, the default, refuses such a run with an
  error of class `ag_unsafe`. Only a person passing `TRUE` here allows
  it: no profile, overlay or setting can. The run records it in run.json
  (`uncapped`, and `usd_cap_unenforced` for a model with no price), and
  the report and decision log list the cap as switched off.

- ...:

  Passed to the sandbox, such as `image` for `"container"`.

- approve_rules:

  `NULL` (the default), or the exact commands you approve in advance,
  from
  [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md).
  They are the only approval an automated or unattended run can have;
  without them it denies every call the policy would ask about.

- deliver:

  How a passed run hands its change over. `"patch"` (the default) leaves
  it in the run folder. `"branch"` also makes a new local branch,
  `harnessr/<run id>`, with one commit on the commit the run started
  from, by the committer harnessr. Your files, your index and the branch
  you are on stay as they are, no hook or filter runs, and nothing is
  pushed. A run that did not pass makes no branch. Where git changes
  line ends on checkout (files stored with CRLF under a `text`
  attribute, or `core.autocrlf` in the repository's own settings), the
  patch may not fit the stored files: no branch is made then, with a
  warning, and `git apply` of `patch.diff` in a checkout works. No
  profile, overlay or model can set this.

## Value

An object of class `ag_result`, a list. Printing it gives the terminal
state, why the run stopped, the numbers and the folder. Its main fields:

- `status`, `meaning`:

  The terminal state, and one sentence saying what that state means.

- `stop_reason`:

  Why the run stopped, such as `"tests_pass"`.

- `failure_kind`:

  Why a run that did not pass failed, finer than `status`; `NA` for a
  run that passed or was submitted. See "Failure kinds".

- `steps`, `calls`, `spent_usd`:

  The steps taken, the model calls made and the US dollars spent, summed
  over a resumed run's segments. `spent_usd` is `NA` when a real model
  with no registered price was asked: the cost is unknown, not zero.
  `spent_known_usd` is then the part that is known, and `spend_unknown`
  is `TRUE`.

- `rounds`:

  The test rounds, each with its verdict.

- `denials`:

  How many tool calls the policy denied.

- `metrics`:

  Numbers summed over a resumed run's segments. `tokens_in`,
  `tokens_out`, `tokens_cached` and `tokens_reasoning` are as the
  provider reported them. `seconds` is the time the run was running,
  without the time it sat stopped before a resume; the result's
  `seconds_since_start` is the time since it first started.
  `compactions` counts the times the conversation was shortened,
  `refusals` the replies the provider marked as refusals, and
  `governor_refusals` the requests a limit refused.

- `traces_missing`, `traces_partial`:

  Trace files the token counts lack, if any. The first names those of
  segments that left none (a run killed by a version of harnessr that
  wrote the trace only at the end), the second those that stop short of
  their checkpoint, because the segment was killed between two writes.
  The token counts are then `NA`, not the sum of what is there.

- `patch`, `patch_lines`, `applied`:

  The change as a diff against the starting commit, its length in lines,
  and whether it was applied to your repository (`safety.apply_patch`).

- `delivered`:

  The `branch` and `commit` made under `deliver = "branch"`, if any.

- `auto_resumes`:

  How many times the run resumed by itself (`loop.auto_resume`), if it
  did.

- `ignored_files`:

  New files in the workspace that are not in the patch because a
  `.gitignore` covers them, or because the harness leaves them out
  (`.harnessr/`, `.RData`, `.Rhistory` and an `.Rcheck` folder at the
  root, and what testthat leaves under `tests/testthat/`), if any. The
  harness's own files in `.harnessr/` are not listed. A file this user
  may not read is: it ends the run `"error"`, and `stop_reason` names
  it. The tests that decide the run never see the ones the harness
  leaves out; a run that passed with one of the others may not pass from
  its patch alone. Under `safety.ignored_files = "include"`, the
  default, new text files a `.gitignore` covers are put in the patch (up
  to 20 files and 256 KB together) and named in `ignored_included`;
  binary files, files past the limits and what a test run leaves behind
  stay out and are listed here. `"flag"` puts none in the patch, and
  `"fail"` ends a run `"failed"`, with the stop reason
  `"ignored_files"`, when its tests passed with such a text file.

- `ignored_lost`:

  Files of that kind that the run had made before it was stopped or
  killed and that
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  could not put back, if any: a run keeps their names and not their
  contents.

- `caps_off`:

  The caps the run had switched off, if any.

- `secrets_found`:

  The names of credentials whose values turned up in the patch, the last
  reply or the trace. Such a run ends `"error"` and its patch is
  withheld.

- `final_text`:

  The model's last reply, whole when it was cut off and continued.

- `run_dir`:

  The run folder.

- `trace`:

  The run's trace, an
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md);
  read it with
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  or
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md).

The other fields are those of `result.json`.

## Details

The policy reads each command before it runs. After every allowed call,
and once more before the tests that decide the run, the workspace is
compared with its starting commit under the protected paths: anything
changed there (by R or Python code, say, which the policy cannot read)
is put back, recorded as a `"protected_diff"` guard event, and counted
as a denial. What a test run leaves there is put back without counting:
any file under `_snaps/`, `Rplots.pdf`, `.Rout` files, and every file a
`run_tests` call, or a shell command that runs tests, adds.

Before it starts, the run is checked. A client that calls a real model
needs a sandbox that isolates (`"container"`) and a dollar cap; the copy
sandbox is for offline clients only. The container sandbox needs Docker
running and an image you build once with
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md).
Without them the run ends `"error"` before it asks the model, and
`stop_reason` says what is missing. A dollar cap holds only a model with
a registered price, so a real model with none is refused too (class
`ag_unsafe`) unless `allow_uncapped = TRUE`; register its prices with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).
While `hr_options(offline_only = TRUE)` is on, a client that calls a
real model is refused (class `hr_offline_only`): a run turns that switch
on for an offline client and never off. The caps and safety settings
come from `config` (see
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)):
100 steps, 120 calls, 3 US dollars, 1800 seconds and 2 million tokens by
default.

A run with no `model` and no `model.actor` sizes its context and
replies, and chooses its profile, for the client's own model. Some
settings the run cannot honour are recorded in the trace and warned
about once per session: an `objective.goal` other than `"quality"` with
no registered profile to use (a `"profile"` event named `"none"`; the
run uses the reference settings; warning class `ag_profile_fallback`),
and a `model.thinking` other than `"auto"` on a client that is not on
the Messages API (a `"thinking"` guard event; warning class
`ag_thinking_dropped`).

The run folder holds:

- `run.json`: the task and what the run ran with, `base_commit` (the
  commit the task's `ref` named when the run started) and `extra_tools`
  (the name, version and description of each tool offered through
  `tools.extra`).

- `config.rds`: the run configuration.

- `checkpoint.rds`: the state after the latest step.

- `trace.json`: every request and event.

- `spill/`: the full text of tool output too long to show the model.

- `spent_usd.txt`: the running spend.

- `patch.diff`: the change.

- `result.json`: the terminal state and the run's `metrics` (see
  "Value").

- `report.html`: a page for reading the run (see
  [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)).

To stop a run before its next step, write a file named `STOP` into its
folder.
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
starts it again.

The trace is written with the checkpoint after a step, so a run that is
killed leaves the steps it took. Each write replaces the whole file.
Once a write takes more than 0.05 seconds, the trace is written only as
often as keeps the writes near 2% of the run's time. `loop.trace_save`
changes that: `"every_step"` writes it every step, `"end"` only at the
end. The time the writes take is not counted in the run's `seconds`.

The terminal states include `"passed"`, `"failed"` (the deciding tests
did not pass), `"submitted"` (no tests to run, or the model stopped to
ask questions under `oversight.on_underspecified`), `"budget"`,
`"guard"`, `"denied"`, `"stopped"` and `"error"`.

## Repair rounds

The default `repair.policy = "fixed"` allows up to `repair.rounds`
retries. Use `"observe"` to log decisions without acting on them. Use
`"adaptive"` to ask for a different approach or stop retries on
repeated, identical visible failures with the same patch. The hidden
tests still decide the result when present. Exit codes alone cannot
establish a repeat.

`repair.patience` pins the number of consecutive repeats before
stopping. Zero selects one for a small task with a single initial
failure and two otherwise. In adaptive mode, `repair.proposals = TRUE`
lets the actor suggest a difficulty and which test count to track at the
first handoff to tests. A routine forecast can also select one repeat
for a task with no size and a single initial failure. See
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).

`repair.strategy = "fresh"` starts each repair round over: the workspace
goes back to the commit the run began from, and a new conversation opens
with the task and a brief of the visible failures, the files the last
attempt changed and the rounds so far. The caps, the rounds and the best
attempt count across all of them.

## Failure kinds

`status` says how the run ended and `failure_kind` why: whether the
tests that failed were the visible ones or only the hidden ones, whether
they ever ran, and which cap or guard stopped the run. It is `NA` for a
run that passed or was submitted, and otherwise one of:

- `"no_patch"`:

  The run ended with no change to the code.

- `"tests_failed:visible"`:

  The tests the model could run still failed at the end.

- `"tests_failed:hidden_only"`:

  The visible tests passed; the hidden tests failed.

- `"tests_failed:never_ran"`:

  The hidden tests failed, and no visible test ran before the end by any
  route: no `run_tests` call, no test command through `bash`, no visible
  gate round.

- `"tests_failed:bash_only"`:

  The hidden tests failed; the model ran tests only as commands through
  `bash`, never with `run_tests`, and no visible gate round ran.

- `"tests_failed"`:

  The tests failed, and none of the kinds above applies.

- `"cap:<limit>"`:

  A cap stopped the run, such as `"cap:max_usd"` or `"cap:max_steps"`.

- `"guard:<name>"`:

  A guard stopped the run, such as `"guard:repeat"`.

- `"verifier"`:

  The tests passed, and the verifier that `verifier.kind` names turned
  the change down.

- `"ignored_files"`:

  The tests passed with a new file that a `.gitignore` keeps out of the
  patch, and `safety.ignored_files` is `"fail"`.

- `"denied"`:

  Too many tool calls were denied by the policy.

- `"stopped"`:

  The STOP file, or an interrupt, stopped the run.

- `"model_error"`:

  A model call failed.

- `"oom"`:

  The test run ran out of memory.

- `"secret"`:

  The output carried a credential's value and was withheld.

- `"task_invalid"`:

  The task's hidden tests already passed before the run.

- `"other"`:

  Anything else: a harness error, or a status not listed here.

## See also

[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md);
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
to run several at once;
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
to read a finished run back from its folder,
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
for its page,
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for what went wrong across runs, and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).
See
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "A run".

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
# An offline run: a scripted client plays the model. It needs git and
# testthat.
if (nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)) {
  # A repository with one function and a test that fails.
  repo <- tempfile("repo-")
  dir.create(file.path(repo, "R"), recursive = TRUE)
  dir.create(file.path(repo, "tests", "testthat"), recursive = TRUE)
  writeLines("f <- function(x) x + 0", file.path(repo, "R", "a.R"))
  writeLines("for (f in list.files('../../R', full.names = TRUE)) source(f)",
             file.path(repo, "tests", "testthat", "helper-load.R"))
  writeLines("test_that('f adds one', expect_equal(f(1), 2))",
             file.path(repo, "tests", "testthat", "test-a.R"))
  git <- function(...) system2("git", c("-C", repo, ...), stdout = FALSE, stderr = FALSE)
  git("init", "--quiet")
  git("add", "-A")
  git("-c", "user.name=you", "-c", "user.email=you@example.org",
      "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify",
      "-m", "start")

  # The script: view the file, edit it, then reply with no tool call.
  call <- function(id, name, ...) {
    list(id = id, name = name,
         arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
  }
  model <- hr_script_client(list(
    list(reply = "", tool_calls = list(call("c1", "view", path = "R/a.R"))),
    list(reply = "", tool_calls = list(call("c2", "edit", path = "R/a.R",
                                            old_text = "x + 0", new_text = "x + 1"))),
    "I changed f() to add one."))

  task <- ag_task(repo, "Make f() add one to its argument.", test = "testthat",
                  id = "add-one")
  res <- ag_run(task, model, hr_config("automated"), model = "mock-model",
                run_dir = tempfile("run-"))
  print(res)
  # NA: the run passed, so it has no failure kind.
  print(res$failure_kind)
  cat(res$patch)
  print(list.files(res$run_dir))
}
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   3 steps, 3 model calls, 0.00 US dollars spent
#>   test rounds: passed
#>   patch: 7 lines
#>   folder: /tmp/RtmpDgDZ3q/run-1b267f68446c
#> [1] NA
#> diff --git a/R/a.R b/R/a.R
#> index a2a3ff6..93a350e 100644
#> --- a/R/a.R
#> +++ b/R/a.R
#> @@ -1 +1 @@
#> -f <- function(x) x + 0
#> +f <- function(x) x + 1
#>  [1] "checkpoint.rds"  "config.rds"      "patch.diff"      "report.html"    
#>  [5] "result.json"     "run.json"        "spent_usd.txt"   "spill"          
#>  [9] "trace.json"      "trace.json.step"

if (FALSE) { # \dontrun{
# Not run: a real model costs money, and needs a key and a container.
# Once, before the first such run: ag_sandbox_image()
task <- ag_task(".", "Fix the failing test in tests/testthat/test-add.R.",
                test = "testthat")
# harnessr ships no prices, and a model without one is refused. Use your
# provider's figures.
hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
res <- ag_run(task, client, hr_config("automated"), model = "claude-sonnet-5-5",
              sandbox = "container", run_dir = "runs/fix-add")
res
} # }
```
