# Run a coding task

`ag_run()` runs a task to one terminal state: it prepares a sandbox from
the task's commit, offers the model the tools, passes every tool call
through the policy, runs the tests when the model finishes and sends the
failures back for repair, and stops at the first cap reached. Your
repository is only read; the change comes back as a patch.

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
  ...
)
```

## Arguments

- task:

  An
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- client:

  A client that returns tool calls without running them, such as
  `hr_client(api = "messages")` for Claude (it caches the repeated
  conversation) or `hr_client(api = "chat")`, or for offline runs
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

  The run folder. A new folder under
  `tools::R_user_dir("harnessr", "data")` by default.

- sandbox:

  The sandbox kind; the configuration's `safety.sandbox` when `NULL`,
  where `"auto"` is `"container"` for a real model and `"copy"` for an
  offline client.

- approve:

  A function of `(call, reason)` that asks a person about a call the
  policy wants approved, for runs that are not automated.

- keep_sandbox:

  Whether to keep the sandbox's folder after the run.

- allow_uncapped:

  Whether a run with a real model may run with its dollar cap switched
  off (`budget.max_usd = Inf`). `FALSE`, the default, refuses such a run
  with an error of class `ag_unsafe`. Only a person passing `TRUE` here
  allows it: no profile, overlay or setting can. The run records it in
  run.json, and the report and decision log list the cap as switched
  off.

- ...:

  Passed to the sandbox, such as `image` for `"container"`.

## Value

An object of class `ag_result`: `status`, `stop_reason`, `patch`,
`run_dir`, `steps`, `spent_usd`, `rounds`, `applied` and `trace`.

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
sandbox is for offline clients only. The caps and safety settings come
from `config` (see
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)):
100 steps, 3 US dollars, 1800 seconds and 120 calls by default.

A run with no `model` and no `model.actor` sizes its context and
replies, and chooses its profile, for the client's own model. Some
settings the run cannot honour are recorded in the trace and warned
about once per session: an `objective.goal` other than `"quality"` with
no registered profile to use (a `"profile"` event named `"none"`; the
run uses the reference settings; warning class `ag_profile_fallback`),
and a `model.thinking` other than `"auto"` on a client that is not on
the Messages API (a `"thinking"` guard event; warning class
`ag_thinking_dropped`).

The run folder holds `run.json` (with `extra_tools`, the name, version
and description of each tool offered through `tools.extra`),
`checkpoint.rds` (the state after the latest step), `trace.json`,
`patch.diff`, `result.json` and `report.html`. Write a file named `STOP`
into it to stop the run before its next step;
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
starts it again. `result.json` holds the terminal state and the run's
`metrics`, summed over a resumed run's segments: `tokens_in`,
`tokens_out`, `tokens_cached` and `tokens_reasoning` (as the provider
reported them), `seconds`, `compactions`, `refusals` (replies the
provider marked as refusals) and `governor_refusals`.

The terminal states: `"passed"`, `"failed"` (repair rounds spent, the
best attempt kept), `"submitted"` (no tests to run), `"budget"`,
`"guard"`, `"denied"`, `"stopped"` and `"error"`.

## See also

[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)

Other agent:
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)

## Examples

``` r
if (FALSE) { # \dontrun{
task <- ag_task(".", "Fix the failing test in tests/testthat/test-add.R.",
                test = "testthat")
res <- ag_run(task, hr_ellmer_client(), hr_config("automated"), sandbox = "container")
res
} # }
```
