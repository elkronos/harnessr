# Have a model draw notes from finished runs

Makes one request a run. The model reads the task and what the agent did
and was shown, and gives at most three notes. It never sees hidden tests
or their output. Each note then waits for you, unless the folder's
`accept` is `"tests_passed"` and the run passed.

## Usage

``` r
ag_notes_propose(notes, runs, client, model = NULL, max_usd = 1)
```

## Arguments

- notes:

  What
  [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  returned.

- runs:

  Finished runs: an
  [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
  or a list of them, an
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
  or paths of run folders or folders of runs.

- client, model:

  The client and model to ask. `NULL` takes the client's model.

- max_usd:

  The most all the requests of this call may cost, in US dollars. A real
  model with no registered price is refused (class `ag_unsafe`), since
  this limit could not hold it. harnessr ships no prices: register them
  with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).

## Value

A data frame with a row for each note, and for each run that gave none:
`run`, `id`, `text` and `outcome`: `"waiting"`, `"accepted"`, or why
there is no note. One that begins with `"removed"` was accepted by the
rule and then deleted, because `max_notes` were kept already. The
attribute `spent_usd` holds the cost.

## Details

A note is refused when it is longer than 300 characters, holds a
credential or characters that do not show, or names no file of the
repository. Of the files it names, the first five are kept. A run is
asked about once: runs already asked about are skipped, and so are those
that ended as `"error"` or `"stopped"` or whose output held a
credential.

## See also

[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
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
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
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
notes <- ag_notes("notes", repo = ".")
ag_notes_propose(notes, "runs", client, max_usd = 1)
ag_notes_review(notes)
} # }
```
