# Run a coding-agent task from a run file

`ag_run_file()` reads a run file, a JSON object that describes one task
and how to run it, and runs it with
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
It is what the `harnessr-agent` script, in
`system.file("scripts", package = "harnessr")`, calls:
`Rscript harnessr-agent run.json` exits with status 0 when the run
passed or was submitted, 1 when it ended any other way, and 2 when the
file could not be read or the run could not start.

## Usage

``` r
ag_run_file(path)
```

## Arguments

- path:

  The run file.

## Value

The
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
result. A run whose sandbox, instruction files, prepare step or baseline
failed does not stop with an error: the result has status `"error"`, no
steps, and `error_kind` naming the stage.

## Details

The fields:

- `repo`:

  The repository, relative to the run file's folder.

- `prompt`:

  The task, in words.

- `test`, `test_parse`, `ref`, `id`:

  As in
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).
  Optional. `"test_parse": "exit"` judges a test command by its exit
  code, for tests that are not testthat's (pytest, make). A test command
  is an array of strings, such as `["Rscript", "run-tests.R"]`.

- `profile`:

  The run configuration's profile: `"laptop"`, `"automated"` (the
  default) or `"scale"`.

- `settings`:

  An object of run configuration settings, such as
  `{"budget.max_usd": 2}`, given to
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).
  They are checked as a person's own settings would be; a profile's
  tighten-only floors hold. An array is a vector:
  `{"instructions.files": []}` reads no instruction files, and a pair of
  bounds is
  `{"params.model_bounds": {"context.trigger_fraction": [0.5, 0.8]}}`.

- `client`:

  An object of arguments for
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
  such as `{"model": "claude-sonnet-5-5", "api": "messages"}`. Name the
  `model` here, or as `model.actor` in `settings`. Without one the run
  asks for the session's default model, which is an OpenAI model unless
  you changed it. A model with no registered price is refused (class
  `ag_unsafe`): see
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).

- `offline`:

  `true` to run with an offline client that answers at once, to check
  the file and the repository without a model. Instead of `client`.

- `run_dir`:

  The run folder, as in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
  Required. A relative path is taken from the run file's folder.

- `sandbox`:

  As in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
  Optional.

A run file cannot switch a cap off: `settings` may not hold `caps` or
`overlay`, a configuration with any cap off is refused,
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)'s
`allow_uncapped` is for a person to pass in R, and a run file with an
unknown field is refused.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "The command-line runner"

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
# Not run: a run file names a real provider, which needs a key and costs money.
# Register the model's price first: harnessr ships none. Use your provider's figures.
hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
writeLines('{"repo": ".", "prompt": "Fix the failing test.", "test": "testthat",
  "settings": {"budget.max_usd": 2},
  "client": {"model": "claude-sonnet-5-5", "api": "messages"},
  "run_dir": "runs/first"}', "run.json")
ag_run_file("run.json")
} # }
```
