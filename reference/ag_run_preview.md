# Inspect a coding task before running it

Show what the built-in coding loop can do with a fixed configuration.
This reads the task and settings in memory. It does not inspect the
repository, resolve a Git reference, read knowledge files, create a
sandbox, run tests or contact a model. It takes no client. The provider,
state of the repository, isolation and final cost remain unchecked.

## Usage

``` r
ag_run_preview(task, config, model = NULL)
```

## Arguments

- task:

  A task from
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- config:

  A configuration from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).

- model:

  An explicit actor model as in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
  This overrides `model.actor`. Set one of the two to an exact chat
  model ID.

## Value

An `ag_run_preview` list with task and configuration hashes, the public
model ID, requested settings, tools, possible effects, limits and patch
delivery condition. Paths, commands and task text stay out of the
record. Keep it private if inputs are easy to guess. A preview cannot
approve or start a run.

## Details

Both built-in tool sets include shell commands. A command can read and
change files even if there is no separate edit tool. Neither tool set
provides a read-only run. Turning off automatic patch application
controls a separate step after the run.

This preview supports the built-in `react_min` loop with a fixed actor,
the quality objective, the controller off and the default
`clear_tool_outputs` context strategy. It declines extra tools,
automatic profile selection and settings that would require a client to
interpret. Use trusted task and configuration objects.

The preview lists tool names and checks their registered functions. It
does not inspect tool descriptions or validate a sandbox on this
computer. Reference tools appear separately in `conditional_tools`
because the preview never opens the reference files. Output settings
describe what the loop can request before the governor checks a call.

For a task with tests and an observed or adaptive repair policy, the
`repair` field shows the configured limits, task size and whether the
test format can supply counts. Actual failures are unknown until a run.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) to
make the run,
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "A run"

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
client <- hr_mock_client()
task <- ag_task(tempdir(), "Explain the change to the parser.")
config <- hr_config("automated", model.actor = "mock-model")
ag_run_preview(task, config)
#> Actor mock-model from model.actor, effort omitted. Provider unchecked.
#> Initial output setting 16384 tokens.
#> Shell commands can read and change files. This run cannot be read-only.
#> The actor may receive the task, code, instructions, tool output and visible test results.
#> Sandbox setting auto. Isolation and repository revision unchecked.
#> No test command. The task cannot pass or apply a patch automatically.
#> Configured budget of 3 US dollars and 120 calls. Total cost unknown.
#> Nothing started or approved.
length(client$calls())
#> [1] 0
```
