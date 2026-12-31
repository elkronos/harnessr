# Check one tool call against a policy

Check one tool call against a policy

## Usage

``` r
ag_policy_check(policy, call, ctx = list())
```

## Arguments

- policy:

  An
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md).

- call:

  A tool call: a list with `name` and `arguments` (JSON text, or the
  arguments already parsed, as a named list). Text that is not a JSON
  object is judged as a call with no arguments: no tool runs it, each
  answers that its arguments are bad. A call that gives an argument more
  than once is denied, by rule `repeated_argument`.

- ctx:

  A list the rules may read. The default rules read `tool_names`, the
  names of the tools offered (or `tools`, those names or the tool
  definitions); `sandbox` and `root`, the workspace a path is resolved
  in; and `approve`, a function of the call and the reason that returns
  `TRUE` when an "ask" is approved. It is asked once, after every rule
  has been heard, with the reasons of all the rules that asked: a call
  any rule denies is denied, and is not asked about. With none of them,
  any tool name passes rule `unknown_tool` and a path is read by its
  text.

## Value

A list with `decision` (`"allow"` or `"deny"`; an "ask" in an automated
run comes back as `"deny"`), `rule` (the id of the rule that decided)
and `reason`. When `approve` was asked, `decided_by` says who answered:
`"function"`, or what the answer says for itself, as in
`structure(TRUE, decided_by = "person")`. When more than one rule asked,
`rules` names them all. A command approved in advance (see
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md))
has `decided_by` `"rule"`, or `"model"` when the reviewer refused it,
and `rule_id`. A rule that fails on a call denies it.

## See also

[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "The policy"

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
ag_policy_check(ag_policy(), list(name = "bash", arguments = '{"command": "curl x.org"}'))
#> $decision
#> [1] "deny"
#> 
#> $rule
#> [1] "network"
#> 
#> $reason
#> [1] "The command uses the network (fetch), which this run does not allow."
#> 
```
