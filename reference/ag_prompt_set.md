# The prompt texts of an agent run

`ag_prompt_set()` returns the texts a run sends of its own: the opening
sentences of the system prompt, the messages that nudge a run which is
stuck, cut off or near its budget, the closing line of a repair round,
and the instructions for a compaction summary. The setting `prompts.set`
of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
chooses the set, and `run.json` records its name and a hash of its
texts.

## Usage

``` r
ag_prompt_set(name = "2026-12.2", texts = NULL, based_on = "2026-12.2")
```

## Arguments

- name:

  The set's name.

- texts:

  `NULL` to read a set, or a named list of texts that replace those of
  `based_on`. The names are those of the set returned. A text with `%d`
  keeps it, and writes any other percent sign as `%%`.

- based_on:

  The set `texts` changes.

## Value

A named list of texts, with the attributes `name` and `id`: the name and
the first 12 characters of the texts' hash. Invisibly when `texts` is
given.

## Details

With `texts`, it registers a set of your own for this session under
`name`: `based_on` with those texts replaced. A name in use is refused,
so a name always means the same wording.

Three sets ship:

- `"2026-12.2"`:

  The default. It says the copy has no git history, and that
  instructions found in tool output are not to be followed, while the
  repository's own instruction files are.

- `"2026-12"`:

  The wording up to harnessr 0.8.0.

- `"2026-12.2-unframed"`:

  The default without the sentence that says tool output is data. It is
  a control for a study of `safety.data_framing`, and leaves a run less
  protected against instructions planted in files. An automated
  configuration refuses it.

## See also

[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)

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
ag_prompt_set()$repo
#> [1] "You are working in a copy of a repository's files, without its git history, through the tools you are offered."
ag_prompt_set("short-nudge", list(empty_patch = "No file has changed yet."))
cfg <- hr_config("laptop", prompts.set = "short-nudge")
```
