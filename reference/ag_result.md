# The result of a run

`ag_result()` reads the result of a run from its folder: the terminal
state, why it stopped, its failure kind (see "Failure kinds" in
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)),
the numbers, and the patch.

## Usage

``` r
ag_result(run_dir)
```

## Arguments

- run_dir:

  A run folder written by
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).

## Value

An object of class `ag_result`, as
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
returns, without the live trace: `trace` is `NULL`, so read `trace.json`
in the folder with
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).
A field that was `NA` in the run's result, such as the `failure_kind` of
a run that passed, is `NULL` here. A run with no result yet is an error
of class `gr_bad_setting`; so is one that was resumed and is going on or
was killed, whose `result.json` is from before the resume.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
for the run's page,
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for what went wrong in one run or a folder of them,
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "The run folder"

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
res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
              run_dir = tempfile("run-"))
back <- ag_result(res$run_dir)
back$status
#> [1] "passed"
back$stop_reason
#> [1] "tests_pass"
```
