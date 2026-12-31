# Measure how big a sandbox a set of tasks needs

`ag_sandbox_size()` runs each task's tests, hidden ones included, in a
fresh sandbox at the task's commit, and records how long they took and
the most memory they used. From the largest it suggests a memory limit
(half again the peak, rounded up to 512 MB, at least 1 GB) and how many
runs fit on the machine at once (by its CPUs and by 85 percent of its
memory). No model is called. It measures the tasks' own test runs; the
commands an agent runs during a task (a whole test suite, a package
check) can need more, so leave headroom above the suggestion.

## Usage

``` r
ag_sandbox_size(
  tasks,
  memory = "8g",
  cpus = NULL,
  repeats = 1L,
  sandbox = "container",
  timeout = 900,
  repo = NULL,
  ...
)
```

## Arguments

- tasks:

  A list of
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s,
  or an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  (with `repo`).

- memory:

  The memory limit to measure under, such as `"8g"`. Set it above what
  you expect, so the measure is not cut short.

- cpus:

  The CPU limit to measure under, or `NULL` for none.

- repeats:

  How many times to run each task's tests.

- sandbox:

  The sandbox kind. `"container"`, the default, needs Docker running and
  the image of
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md);
  without them the call stops with an error of class `ag_no_container`.
  `"copy"` runs the tests on this machine and gives times only.

- timeout:

  Seconds each test run may take. It is set well above the limit of a
  run (`tools.timeout_s`, 300 seconds by default) on purpose, so a slow
  test run is measured, not cut short; when the slowest one took longer
  than that limit, the note says so, since
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  would stop it.

- repo:

  The repository of an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md).

- ...:

  Passed to the sandbox, such as `image`.

## Value

An object of class `ag_sandbox_size`: `runs`, a data frame with one row
per test run (`task`, `repeat_n`, `status`, `seconds`, `memory_mb`,
`oom`); `resources`, the sandbox's limits and its machine's CPUs and
memory; and `suggest`, a list of `memory` (such as `"2g"`), `workers`,
`note` and `slow_tasks` (the tasks whose test run took longer than the
reference `tools.timeout_s`).

## Details

Memory is measured in the `"container"` sandbox, which reads its
cgroup's peak when the tests end. A run killed for running out of memory
is marked `oom`; then no limit is suggested: raise `memory` and measure
again. An error, a timeout or a task without tests also leaves the
recommendation empty. In
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) an
out-of-memory run ends `"error"` with stop reason `"out_of_memory"`,
never as a failure of the change.

## See also

[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "The container"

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
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
# The "copy" sandbox times the tests; only "container", the default, also
# measures memory and can suggest a size.
ag_sandbox_size(task, sandbox = "copy")$runs
#>      task repeat_n status seconds memory_mb   oom
#> 1 add-one        1 failed   0.757        NA FALSE
```
