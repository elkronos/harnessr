# A brief to restart a run from

`ag_restart_brief_from_trace()` builds, from a run's trace, the brief a
fresh start of the run could begin from. Its sections, in order:

- Task:

  The task as the run was given it, word for word.

- Constraints:

  As given, word for word: `constraints` when given, else the latest
  constraints a compaction restated, else none.

- Files changed so far:

  From the workspace's git status when `workspace` is given; else the
  paths of successful `edit` and `create` calls and the workspace files
  shell commands plainly wrote (`>`, `>>`, `>|` and `tee` to a relative
  path). Other writes by a shell command, such as a script that writes a
  file, are not seen without a workspace.

- Last visible test result:

  The last test output the model was shown, from a `run_tests` call or
  the gate, cut to its head and tail past 1,500 tokens, where a line too
  long for its part is cut too. Hidden test output is never read; with
  none visible the section says "No test output is available."

- What was tried:

  One line per test round: its round, outcome and the visible tests that
  failed, or that the tests passed and the verifier `verifier.kind`
  names did not.

- Open questions:

  Questions the run asked that have no answer.

No model is called.

## Usage

``` r
ag_restart_brief_from_trace(trace, workspace = NULL, constraints = NULL)
```

## Arguments

- trace:

  A trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
  as
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  writes it.

- workspace:

  `NULL`, or the run's workspace, whose changed files are listed: a
  folder that is a git checkout, or a sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  or its workspace folder. git is run without the user's settings; for a
  sandbox it reads the sandbox's own base, never a repository a command
  made in the workspace.

- constraints:

  `NULL`, or the constraints to list, word for word.

## Value

The brief, a string of class `"ag_brief"`, in Markdown.

## See also

[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "One run in detail"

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
tr <- hr_trace()
cl <- hr_mock_client("ok")
invisible(hr_call(cl, list(list(role = "system", content = "You fix bugs."),
                           list(role = "user", content = "Make f() return 1.")),
                  trace = tr, label = "agent.step.1"))
ag_restart_brief_from_trace(tr, constraints = "Change the code, never the tests.")
#> ## Task
#> 
#> Make f() return 1.
#> 
#> ## Constraints
#> 
#> - Change the code, never the tests.
#> 
#> ## Files changed so far
#> 
#> None.
#> 
#> ## Last visible test result
#> 
#> No test output is available.
#> 
#> ## What was tried
#> 
#> No test rounds yet.
#> 
#> ## Open questions
#> 
#> None.
```
