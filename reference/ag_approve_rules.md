# Approve exact commands before a run

`ag_approve_rules()` lists exact commands you approve in advance, for a
run with a command allowlist. No profile has the allowlist on: switch it
on with `hr_config("automated", safety.command_allowlist = TRUE)`. An
automated or unattended run then denies a command that is not on it (see
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md)),
since nobody is asked, unless you listed that command here. Give the
list to
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) as
`approve_rules`. With the allowlist off, this list has no effect, and
unlisted commands run unless another rule of
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
stops them.

## Usage

``` r
ag_approve_rules(commands, reviewer = NULL, reviewer_model = NULL)
```

## Arguments

- commands:

  The command lines to approve: a character vector, or a named one whose
  names are the rules' ids. A command with no name gets the id
  `command_<n>`, its position or the next number free. An approved
  command runs with what the run has put in the workspace, so approve
  only what is safe on files the model wrote.

- reviewer:

  `NULL` (the default), or a client whose model is asked to confirm each
  approval.

- reviewer_model:

  The model the reviewer asks; the client's when `NULL`.

## Value

An object of class `ag_approve_rules`.

## Details

A rule approves one command line, compared character for character once
the space around it is dropped. It answers the allowlist and nothing
else: a call that any other rule denies or asks about stays denied,
whatever is on the list. These cannot be put on a list at all, and are
refused with an error of class `ag_unsafe`: a command that uses the
network, cannot be undone, changes a protected path, names a credential
or cannot be read; an interpreter such as `python` or `sh`; and a
package runner such as `npx` or `pip`.

It is an argument because no setting, profile, overlay or model may give
an approval. Each use is in the trace, `run.json` and the report, as
decided by the rule.

A reviewer can only refuse. It is asked about a command the list already
approves; a reply other than a clear yes, and a call that failed, count
as a no. Its calls count toward the run's caps.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "Commands approved before the run"

Other agent:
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
rules <- ag_approve_rules(c(lint = "shellcheck run-tests.sh"))
rules
#> <ag_approve_rules> 1 command(s)
#>   lint: shellcheck run-tests.sh
# Then: ag_run(task, client, hr_config("automated", safety.command_allowlist = TRUE),
#              approve_rules = rules, run_dir = "runs/lint")
# Not something to approve in advance:
try(ag_approve_rules("curl https://example.org"))
#> Error in ag_approve_rules("curl https://example.org") : 
#>   'curl https://example.org' cannot be approved in advance: it uses the network (fetch).
```
