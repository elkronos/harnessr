# Give the notes to a run

Writes the accepted notes that still hold to a folder, for
`knowledge.sources` of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).
A run then has the tools `search_knowledge` and `read_knowledge`, and
looks notes up when it needs them.

## Usage

``` r
ag_notes_folder(notes, to, ref = "HEAD")
```

## Arguments

- notes:

  What
  [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  returned.

- to:

  The folder to write. Its name is what the model sees.

- ref:

  The commit, branch or tag the runs start from.

## Value

The folder's path, for `knowledge.sources`. When no note holds, an empty
character vector, which offers no tool, with a warning.

## Details

A note is left out when a file it is about is neither as the run found
it nor as the run left it. The folder holds one text file with a line
for each note. Make it again after notes or files changed. A run keeps a
hash of it, and does not resume when it changed.

## In an experiment

A note can give away an answer. So
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
with an
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
refuses such a folder, before the first run, when a note came from one
of the tasks (the same `id`, or one prompt within the other), or from a
commit that the task's own commit does not include. So does
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md).
Notes for tasks from past commits must be older than those commits. A
task told in other words and under another `id` is not recognised.

Write a new folder for each experiment. An experiment tells its arms
apart by the folder's path, so it does not see that the notes in it
changed between two calls.

## See also

[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "Notes from earlier runs"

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
if (FALSE) { # \dontrun{
# Not run: a real model costs money, and needs a key.
cfg <- hr_config("automated", knowledge.sources = ag_notes_folder(notes, "for-runs"))
ag_run(task, client, cfg, run_dir = "runs/with-notes")
} # }
```
