# The report of an agent run

`ag_report()` writes one HTML page for a run: its terminal state and why
it stopped, the steps, calls and dollars, the test rounds, the patch,
and then the trace's report
([`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md))
with every request and a section for each type of typed event the run
recorded, such as run setup, tool calls, policy decisions, compactions,
caps, guards, repair rounds and checkpoints (see
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)).
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
writes it to `report.html` in the run folder.

## Usage

``` r
ag_report(result, path = NULL, mask = TRUE)
```

## Arguments

- result:

  An `ag_result` from
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  or
  [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
  or a run folder.

- path:

  Where to write the page; `report.html` in the run folder when `NULL`.

- mask:

  Whether the run's own section masks key-shaped strings. `TRUE` by
  default.

## Value

`path`, invisibly.

## Details

The page of a resumed run covers the whole run: the trace's report has
one section per segment, the first (`trace.json`) and then each resume
(`trace-resume-<n>.json`), and a table in the run's section says which
section is which segment and names a segment whose trace is missing or
could not be read. The decisions listed are those of every segment. The
page is the same whether
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
wrote it or it is rebuilt from the folder.

The page has no timeline. For one, write the trace's own report:
`hr_trace_html(file.path(run_dir, "trace.json"), timeline = TRUE)`.

The page masks key-shaped strings, such as an API key the model read
from a file and repeated, whatever `hr_options("mask_secrets")` and
`safety.mask_secrets` say, as
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
does: in the run's own section (the final message, the patch as shown,
the task, the test rounds and the other text) as well as in the trace's.
The run's section says how many it masked. Only the page is masked.
`patch.diff` and `result.json` in the run folder hold the text as the
run wrote it, since a masked patch would not apply, so look at them
before you share the folder. `mask = FALSE` shows the run's section as
it is; the trace's section is masked either way.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for what went wrong across runs,
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "What a run did", and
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
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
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
page <- ag_report(res)
file.exists(page)
#> [1] TRUE
if (interactive()) browseURL(page)

# The same trace with a timeline of its steps.
timeline <- hr_trace_html(file.path(res$run_dir, "trace.json"), timeline = TRUE)
if (interactive()) browseURL(timeline)
```
