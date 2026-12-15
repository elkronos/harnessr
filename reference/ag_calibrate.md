# Calibrate agent settings on your model

Runs in three steps, all inside `dir`, all under `max_usd`:

1.  **Pairing check.** The base configuration runs the first
    `pairing_tasks` tasks once. A run that ends `"error"`, or that a
    guard stops for malformed tool calls, means the model and the
    harness do not work together (tool-call format, output cap); the
    calibration stops there with an error of class `ag_pairing_failed`
    and spends nothing more.

2.  **Grid.** One arm per row of `grid` (each row's settings applied to
    `base`), with `base` itself as the reference and again as its rerun,
    on every task and seed, through
    [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
    so an interrupted calibration resumes.

3.  **Proposals.**
    [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
    compares each arm with the reference. A setting is proposed only
    when an arm with it was `"detected: better"`; otherwise the base
    value is kept, and the proposal says whether the arms were shown
    equivalent or the experiment was too small to tell. Each proposal
    has `basis = "tested"` and the numbers behind it.

The proposals are written to `proposals.json` in `dir` and returned. No
default and no configuration is changed.

## Usage

``` r
ag_calibrate(
  client,
  model,
  tasks,
  grid,
  dir,
  max_usd,
  base = NULL,
  seeds = 1:3,
  margin = 0.1,
  pairing_tasks = 2L,
  sandbox = NULL,
  workers = 1L,
  repo = NULL,
  worker_setup = NULL
)

# S3 method for class 'ag_calibration'
print(x, ...)
```

## Arguments

- client:

  The client, or a function `(arm, seed)` returning one.

- model:

  The model to ask.

- tasks:

  A list of
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s,
  or an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  (with `repo` for mined tasks).

- grid:

  A named list of setting values to try, crossed, such as
  `list(tools.catalog = "bash_only", repair.rounds = c(1, 5))`, or a
  data frame with one row per arm. Names are
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  settings.

- dir:

  The calibration's folder.

- max_usd:

  The budget for the whole calibration, in US dollars.

- base:

  The configuration calibrated against;
  [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
  by default.

- seeds:

  The seeds of the grid runs.

- margin:

  The equivalence margin for
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md).

- pairing_tasks:

  How many tasks the pairing check runs.

- sandbox:

  The sandbox kind, as in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).

- workers:

  Runs at a time, as in
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md).

- repo:

  The repository of an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  mined with
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md).

- worker_setup:

  Run once on each worker session, as in
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md):
  register the model there with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  when `workers` is above 1.

- x:

  An `ag_calibration`.

- ...:

  Ignored.

## Value

A list of class `ag_calibration` with `pairing` (the pairing runs),
`experiment` (the
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)),
`report` (the
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
or `NULL` when the budget left too little to compare), `proposals` (a
data frame: `setting`, `current`, `proposed`, `change`, `basis`,
`label`, `estimate`, `lower`, `upper`, `arm`, `n_tasks`, `seeds`) and
`spent_usd`.

## See also

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)

Other agent:
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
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
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)

## Examples

``` r
if (FALSE) { # \dontrun{
set <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
cal <- ag_calibrate(hr_client(model = "m", api = "chat"), "m", set,
                    grid = list(tools.catalog = "bash_only"), dir = "calibration",
                    max_usd = 10, sandbox = "container")
cal$proposals
} # }
```
