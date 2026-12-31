# An experiment arm that edits its harness for each task

`ag_edits_arm()` makes an arm for
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
run by
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
that adjusts what the agent is told to the task in front of it. It is
for a study of whether that helps. Nothing else in the package uses it,
and nothing it learns is kept for the next task.

## Usage

``` r
ag_edits_arm(config, model = NULL, client = NULL)
```

## Arguments

- config:

  The
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  every run starts from.

- model:

  The editor's model, or `NULL` for the model that runs the task.

- client:

  The editor's client, or `NULL` for the run's own.

## Value

An object of class `ag_edits_arm`, for the `arms` of
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md).
Its hash covers `config`, the editor's model and the `extra_body` of
`client`, so it is never taken for a rerun of `config`.

The record of its runs has the fields of
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
for the run that answers, with these totals over everything the arm did:
`spent_usd`, `steps`, `calls`, `seconds`, `denials`, `compactions`,
`refusals`, `governor_refusals` and the token counts. It adds
`edits_answer` (`"reference"`, `"method"`, `"domain"` or `"combined"`),
`edits_runs`, `edits_calls` and `edits_usd` (the editor's requests and
their cost), `edits_tried`, `edits_kept` and `edits_note`, why it
stopped where it did. The run folder holds each run in a folder of its
own, the editor's requests, and `edits.json`: each edit, whether it was
tried and kept, and the reason.

## Details

For each task and seed the arm:

1.  runs the task as `config` says (the reference run);

2.  asks the editor model for two edits, one on how to work, added to
    the system prompt, and one on what this kind of task needs, written
    as a reference note. "No change" is a valid answer;

3.  runs the task once with each edit alone;

4.  asks the editor model which edits the runs support, and runs the
    task once with those together. When a single edit is kept as it was
    tried, the run that tried it is used and not paid for again.

The last run is the arm's answer. The reference run is the answer when
the runs support no edit, or when the combined run did worse on the
visible tests. An arm whose budget ends before that is settled answers
with its best run so far (see Budget).

## What an edit may change

An edit is text of at most 2,000 characters for the prompt or the note.
A reply that names another setting is refused, so no edit reaches a
safety setting, a cap, the verifier, the tests or a grader. The
configuration's own prompt texts stay in place. A text that holds the
value of a credential this session knows is refused too.

## What the editor sees

The task's prompt, and for each run the tool calls it made, its patch,
its last message and the visible tests. Hidden tests are left out, and
so is whether they passed: a run that passed every visible test and
failed the hidden ones reads the same as one that passed both. The
choice of answer uses the visible tests alone as well.

An edit is dropped by rule when its run did worse than the reference on
the visible tests. To keep one, the model must quote a line of that
edit's run that the reference run does not have; a quote that is not
there drops the edit.

## Budget

The caps of `config` hold for the whole arm: every run and every request
of the editor counts, and each step gets what is left. An arm with this
configuration and one with the edits can so spend the same at most. A
run that uses the whole budget leaves nothing for edits.

When too little is left to ask the editor which edits to keep, or to run
the kept ones together, the arm answers with the best run it has: the
one that did best on the visible tests, and the reference run on a tie.
An edit can so be the answer although the editor never judged it. Its
`outcome` in `edits.json` then says it was not judged, and `edits_note`
names the cap. An arm asked to stop is `"stopped"`, never a pass.

## See also

[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "An arm that edits its harness for each task"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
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
ref <- hr_config("automated")
arms <- list(reference = ref, edited = ag_edits_arm(ref))
arms$edited
#> <ag_edits_arm> automated profile, edited for each task by the model that runs it
#>   the whole arm is held to 3 US dollars and 120 calls a task
# Give `arms` to hr_experiment() with a runner from ag_experiment_runner().
```
