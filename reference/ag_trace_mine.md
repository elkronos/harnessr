# What a recorded agent run did

`ag_trace_mine()` reads one agent run's trace and reports what it did
and where it went wrong: how often the context was compacted, how much
of what compaction cut was mentioned again later, repeated tool results
and calls, the largest turns, whether the run neared its budget, streaks
of failures, and three surprises. It reads the trace alone and calls no
model. Test results are the visible ones the model was shown; hidden
test results are never read.

## Usage

``` r
ag_trace_mine(trace, cut_actions = c("stubbed", "removed", "summarised"))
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

- cut_actions:

  Which recorded actions of
  [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
  count as a tool result cut from the context: any of `"stubbed"`,
  `"removed"` and `"summarised"` (folded into a summary). The default is
  all three. `c("stubbed", "removed")` leaves out results folded into a
  summary, as earlier versions did.

## Value

A list:

- `compactions`:

  `count`, and `steps`, the steps they happened at.

- `recall_need`:

  `cut`, the tool results compaction stubbed, removed or folded into a
  summary, `needed`, those whose paths or identifiers a later reply or
  call mentioned, and `share`, `needed` over `cut` (`NA` when nothing
  was cut).

- `duplicates`:

  A data frame with two rows, told apart by `tools` (`"view"` and
  `"other"`): `results`, `duplicates` (results whose text, with white
  space made one space, an earlier result had), `tokens`,
  `duplicate_tokens` and `share`.

- `repeated_steps`:

  A data frame of successful tool calls that repeat an earlier one with
  the same name and arguments: `step`, `name`, `first_step`, and
  `visible`, whether no compaction had cut the earlier result by then. A
  call whose request is not on the trace is no repeat, since its
  arguments are not known.

- `largest_turn`:

  `tool_result` (its `step`, `name` and `tokens`), `reply` (its `step`
  and output `tokens`), and `after_compaction`, the tokens each
  compaction left.

- `near_budget`:

  Whether the near-budget guard fired.

- `failure_streaks`:

  A data frame of 2 or more consecutive failed tool calls, including
  `run_tests`. Tests from the repair loop do not count toward a streak.
  Columns are `from_step`, `to_step` and `length`.

- `has_visible_tests`:

  Whether the run had visible tests: a `run_tests` call or a visible
  repair round.

- `surprises`:

  A data frame of `kind`, `step` and `detail`. `regression`: a visible
  repair round passed fewer tests than an earlier one. `repeat_failure`:
  the same call, by name and arguments, failed twice in a row.
  `claimed_success`: the final reply claims success and the last visible
  test result did not pass.

## Details

`recall_need` is an upper bound. A cut result counts as needed when a
file path or identifier in it (a word of 6 or more characters with an
underscore or an inner capital letter) appears in a later reply or tool
call. Mentioning a name is not proof the cut text was needed: the model
may have known it from elsewhere.

A result counts as cut once, at the first compaction that took it out,
however many later compactions touched it again. The summary a
compaction writes is not a later reply: a name in it does not make a
result needed.

## See also

[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for a folder of runs,
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
for the page of one run,
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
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
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)

## Examples

``` r
tr <- hr_trace()
hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
               observation = "Tests: fail. 2 of 5 failed.")
hr_trace_event(tr, "tool", name = "run_tests", call_id = "c2", status = "ok",
               observation = "Tests: fail. 2 of 5 failed.")
m <- ag_trace_mine(tr)
m$failure_streaks
#>   from_step to_step length
#> 1         1       2      2
m$has_visible_tests
#> [1] TRUE
```
