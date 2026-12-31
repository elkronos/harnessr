# Resume a stopped run

`ag_resume()` starts a run again from its last checkpoint: a new sandbox
at the commit the run started from (the `base_commit` of run.json, not
where the task's `ref` points now) with the checkpoint's patch applied,
the model's notes (`scratch.file`) and the tool output kept under
`.harnessr/spill/` put back, the conversation as it was, and the caps
less what the run had used. New files the patch does not hold (see
`ignored_files` in
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md))
are not in the new sandbox: the model is told their names, and the
result lists them as `ignored_lost`. A run whose starting commit is no
longer in the repository cannot resume (class `ag_not_resumable`). A run
folder written before the commit was recorded resumes from where `ref`
points now, and its trace says which commit that was (a `"base_commit"`
guard event). A run that ended `"stopped"` or `"error"`, or that was
killed while running, can resume; one that ended in another state and
has its result is done, and so is one whose error is the harness's own
verdict on the run: `stop_reason` `"task_invalid"` (the baseline found
the hidden tests already pass) or `"secret_in_output"`. A run that
failed before its first step (`error_kind` `"sandbox"`, `"prepare"`,
`"instructions"` or `"baseline"`, with no steps) asked no model and has
nothing to go on with: start a new one. Those are refused with an error
of class `ag_not_resumable`. The configuration must be the one the run
started with: its hash is checked, and so are the texts of its prompt
set and the tools of `tools.extra` (class `ag_config_mismatch`).

## Usage

``` r
ag_resume(
  run_dir,
  client,
  config = NULL,
  allow_uncapped = FALSE,
  ...,
  approve = NULL,
  keep_sandbox = FALSE,
  approve_rules = NULL
)
```

## Arguments

- run_dir:

  The run folder.

- client:

  The client to continue with.

- config:

  The original configuration or the one saved after profile selection.
  With either, or with `NULL`, the run uses the saved settings. Another
  configuration is refused, with an error of class `ag_config_mismatch`.

- allow_uncapped:

  As in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
  asked for again on every resume.

- ...:

  Passed to the sandbox. An argument the sandbox does not take is
  refused (class `gr_bad_setting`) before anything in the run folder
  changes.

- approve:

  As in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md):
  the function that asks a person about a call the policy wants
  approved. It is not kept in the run folder, so give it again; a resume
  without it denies every call the policy would ask about, and each
  counts toward `safety.max_denials`.

- keep_sandbox:

  Whether to keep the sandbox's folder after the run.

- approve_rules:

  As in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
  and like `approve` given again on every resume.

## Value

An `ag_result`, as
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
returns.

## Details

A run that is still going cannot be resumed, nor can one that another
process is resuming: two would each spend what is left of its caps.
While a process works on a run, the run folder holds a folder
`.running`, which names it. A resume finds out whether that process is
alive and is refused with an error of class `ag_run_busy` if it is, or
if that cannot be told, as when it ran on another machine. If you know
that it is dead, delete `.running` and resume.

Each reply is saved with its cost before its tools or the tests run, so
a run killed there keeps the reply it paid for, and its caps count it. A
request the run was waiting on when it was killed is not counted: there
was no reply to say what it cost, and the provider may charge for it.
When `checkpoint.rds` could not be written or replaced (another program
held it open, say), the run ends `"error"`, the newest state is in
`.checkpoint.rds` in the same folder, and the resume starts from there.
Where only an older one can be read, the caps still count what
`result.json` and `spent_usd.txt` say was used.

A run killed after it ended and before its result was written (while a
verifier of `verifier.extra` gave its opinion, say) is finished from its
checkpoint: the actor is asked nothing, the tests do not run again, and
the patch is checked and delivered as
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
does. A branch that was made or a patch that was applied before the kill
is not made or applied again.

A run stopped in the middle of a step (a kill, an interrupt, or an error
inside a tool) has tool calls the model made and never got a result for.
The resumed conversation answers each of them with a note that the call
was interrupted and may or may not have taken effect, since a provider
refuses a conversation with an unanswered tool call.

A run stopped after the model's final reply and before its tests gave a
result (a kill, an interrupt, or an error of the sandbox) runs those
tests first when it resumes, also when a cap is used up. The model is
asked again only when they fail, and repair rounds and budget are left.

A resume you ask for removes the `STOP` file it finds. A stop asked for
after that, also while the sandbox is built, stops the resumed run. A
resume the run makes itself (`loop.auto_resume`) leaves the file there:
a run asked to stop, also during the wait before such a resume, sends no
further request and ends `"stopped"`.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "Stopping, resuming and replaying"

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
# A run that is told to stop: a file called STOP in its folder, which any
# session can write, ends it before the next step.
run_dir <- tempfile("run-")
stopping <- hr_mock_client(function(messages, params) {
  writeLines("stop", file.path(run_dir, "STOP"))
  "Let me look at f() first."
})
res <- ag_run(task, stopping, hr_config("automated"), model = "mock-model",
              run_dir = run_dir)
res$status
#> [1] "stopped"
ag_resume(run_dir, scripted_model())$status
#> [1] "passed"
```
