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
ag_report(result, path = NULL)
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

## Value

`path`, invisibly.

## Details

The page has no timeline. For one, write the trace's own report:
`hr_trace_html(file.path(run_dir, "trace.json"), timeline = TRUE)`.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for what went wrong across runs,
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)

Other agent:
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
if (FALSE) { # \dontrun{
# Not run: `res` is the result of the scripted run in the examples of
# ?ag_run, which needs git.
browseURL(ag_report(res))

# The same trace with a timeline of its steps.
browseURL(hr_trace_html(file.path(res$run_dir, "trace.json"), timeline = TRUE))
} # }
```
