# Check that the patches of a swarm work together

Merges the patches of a swarm's tasks in a sandbox, runs a test on the
result and returns the verdict with the merged patch. It makes no model
call and never edits a patch.

## Usage

``` r
ag_swarm_combine(
  swarm,
  tasks = NULL,
  test = NULL,
  test_parse = c("testthat", "exit"),
  deliver = c("patch", "branch"),
  sandbox = NULL,
  ...
)

# S3 method for class 'ag_swarm_combined'
print(x, ...)
```

## Arguments

- swarm:

  An
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  result, or the folder of one.

- tasks:

  The ids of the tasks to merge, in order. `NULL` takes every task that
  ended `"passed"` or `"submitted"`.

- test:

  The test of the merged result: `"testthat"` or a command, as in
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).
  `NULL` is for a swarm made with a planner: the test and the hidden
  tests of the task that was divided.

- test_parse:

  As in
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- deliver:

  `"branch"` also makes a branch in your repository when the test passed
  and nothing is missing; see Details.

- sandbox:

  The sandbox kind, or `NULL` for the one the runs used. What a real
  model wrote runs only in a sandbox that isolates it, such as
  `"container"`.

- ...:

  Passed to the sandbox, such as `image` or `memory`.

- x:

  An `ag_swarm_combined`.

## Value

An object of class `ag_swarm_combined`, which is an
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
with two more fields: `merged`, the tasks whose patches went in, and
`left_out`, why each of the others did not, by task. Its `status` is
`"passed"` or `"failed"`, the verdict of the test on what was merged. It
can be `"passed"` with a task missing, so read `left_out` too. Its
`patch` holds everything that merged, and its run folder is under
`combined` in the swarm's folder.

## Details

The patches are merged in order, as git merges branches, on the commit
the swarm started from. One that conflicts with those before it is left
out and named. Then the test runs once, with protected files put back
first, as at the end of an
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
It may take as long as the longest `tools.timeout_s` of the runs allows,
and has the network only when every run had it.

With `deliver = "branch"` you get a branch `harnessr/<run id>` only when
the tests passed and nothing is missing: every task finished and every
patch merged. To accept a part of the work, name those `tasks`.

## See also

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md),
section "Putting the patches together"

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
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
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
if (FALSE) { # \dontrun{
# Not run: `tasks` and `client` stand for yours, and a real model costs money.
s <- ag_swarm(tasks, client, dir = "runs/a", max_usd = 10)
ag_swarm_combine(s, test = "testthat", deliver = "branch")
} # }
```
