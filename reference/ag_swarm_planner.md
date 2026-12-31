# Let a model divide a task among agents

`ag_swarm_planner()` goes in the `planner` of
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
or in place of the `parts` of
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md).
For each task, a model then decides whether to use one agent or several,
how many, and what each does. It is off unless you give it, and you set
the most agents it may use.

## Usage

``` r
ag_swarm_planner(max_agents = 4L, model = NULL, client = NULL)

# S3 method for class 'ag_swarm_planner'
print(x, ...)
```

## Arguments

- max_agents:

  The most agents a task may be divided among: a whole number of 2 or
  more.

- model:

  The planner's model, or `NULL` for the model that runs the task.

- client:

  The planner's client, or `NULL` for the run's own.

- x:

  An `ag_swarm_planner`.

- ...:

  Ignored.

## Value

An object of class `ag_swarm_planner`, for
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
or
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md).

## Details

The planner makes one request before any agent starts. It reads the task
and the names of the files in the repository, not what is in them. It is
never told of the hidden tests, and the files they replace are not in
its list. It cannot give a part a test, a tool, a setting or a budget.

One agent works on the whole task, as it would without a swarm, when the
planner asks for that and when its plan cannot be used: the request
failed, a part is empty or too long, or there are more parts than
`max_agents`. Such a plan is refused whole, not cut down, and the reason
is in the arm's `swarm_note` or in what
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
prints.

The request counts toward the caps of the arm's configuration, or toward
the `max_usd` of the swarm. No plan can raise them.

## See also

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md),
section "Let a model divide it"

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
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
ref <- hr_config("automated")
ag_swarm_arm(ref, parts = ag_swarm_planner(max_agents = 3))
#> <ag_swarm_arm> automated profile, divided by the model that runs the task among up to 3 agents
#>   the whole arm is held to 3 US dollars and 120 calls a task
```
