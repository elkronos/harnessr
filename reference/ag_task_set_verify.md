# Check mined tasks against their own solutions

For each task of a set from
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
runs its hidden tests twice in a fresh sandbox at the task's start: as
it is, where they must fail, and with the commit's own change applied,
where they must pass. When they already pass as it is, the second run is
skipped (`after` is `"not run"`), since the task is dropped either way.
A task that passes before (the test checks nothing the change made) or
fails after (the test needs more than the change, such as a package the
sandbox lacks) cannot tell a good patch from a bad one, and is dropped.
No model is called.

## Usage

``` r
ag_task_set_verify(
  set,
  repo,
  sandbox = "container",
  timeout = 900,
  name = set$name,
  progress = interactive(),
  workers = 1L
)
```

## Arguments

- set:

  An
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  from
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md).

- repo:

  The repository it was mined from.

- sandbox:

  The sandbox kind: `"container"` (the default) runs the tests where the
  agent runs would.

- timeout:

  Seconds each test run may take.

- name:

  The name of the set of kept tasks.

- progress:

  Whether to print one line per task.

- workers:

  Candidates checked at a time, 1 to 4. Above 1 they go to that many
  forked R processes (on Unix; elsewhere one at a time), each with its
  own sandbox. The kept tasks and the rows keep the set's order.

## Value

An
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
of the tasks kept, with the attribute `verification`: a data frame with
one row per task, `id`, `before` and `after` (the verdicts), `kept`,
`seconds` and `reason`. `reason` is `NA` for a kept task and otherwise
says why the task was dropped: the tests passed before the change, the
change did not apply, the tests still failed with it, or they could not
run. A run that could not run names the cause it found in the output,
such as a timeout, a package that did not install, a missing package, or
an installed package older than another package requires (common when
the repository is itself a dependency of testthat).

## See also

[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)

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
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
if (FALSE) { # \dontrun{
set <- ag_mine_tasks(".", "mine")
kept <- ag_task_set_verify(set, ".", sandbox = "container")
ag_task_set_write(kept, "dev/agent-tasks")
} # }
```
