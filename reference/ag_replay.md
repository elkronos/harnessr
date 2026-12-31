# Replay a recorded run

`ag_replay()` runs a recorded run again with no model: the model's
replies come from the run's trace
([`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)),
and the tools that change files (`bash`, `edit`, `create`) run again in
a fresh sandbox of the kind the run was recorded in, at the commit it
started from, while the others hand back the observations recorded. A
call the policy denied in the run is denied again and takes no recorded
observation, and one that was approved is approved from the record, with
nobody asked; a `set_parameter` call is applied again. It checks that
the replay ends with the patch the run ended with, which is what makes a
run reproducible. The patch is taken as the run took it: test files the
model added under `safety.new_tests` are left out.

## Usage

``` r
ag_replay(run_dir, ..., sandbox = NULL)
```

## Arguments

- run_dir:

  A run folder from
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  that ended without a resume.

- ...:

  Passed to the sandbox, such as `image` for `"container"`. An argument
  the sandbox does not take is refused (class `gr_bad_setting`).

- sandbox:

  The sandbox kind to replay in; the kind the run was recorded in (the
  `sandbox` of run.json) when `NULL`. Pass `"copy"` to replay a run
  recorded in a container on this machine, on purpose: the copy sandbox
  does not stop network use or reads outside the workspace, and only the
  command policy stands in front of the recorded commands.

## Value

A list with `status`, the replay's terminal state; `patch`; and
`same_patch`, whether it equals the recorded `patch.diff`.

## Details

The recorded commands are the model's, so they run with the isolation
the run had: a run recorded in the container sandbox replays in one, and
fails with an error of class `ag_no_container` where there is none. A
run whose starting commit is no longer in the repository is refused
(class `ag_not_resumable`), and so is one that failed before its first
step.

For observed and adaptive repairs, replay checks the recorded decisions
against fresh visible test results. A difference raises
`ag_replay_mismatch`.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md);
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
and
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
to replay a recorded trace under another context strategy or cache
price,
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "Stopping, resuming and replaying", and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)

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
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
              run_dir = tempfile("run-"))
ag_replay(res$run_dir)$same_patch
#> [1] TRUE
```
