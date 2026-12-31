# Calibrate agent settings on your model

Runs in three steps, all inside `dir`, all under `max_usd`:

1.  **Pairing check.** The base configuration runs the first
    `pairing_tasks` tasks once. A run that ends `"error"`, or that a
    guard stops for malformed tool calls, means the model and the
    harness do not work together (tool-call format, output cap); the
    calibration stops there with an error of class `ag_pairing_failed`
    and spends nothing more. The failed check is a gate, not a
    measurement: its runs are moved to `pairing-failed-<n>` in `dir`, so
    the next call with the same `dir` runs the check again, and what
    they spent still counts toward `max_usd`, with a run of unknown cost
    counted at its cap. When the budget admits fewer pairing runs than
    there are pairing tasks, nothing was checked, and the calibration
    stops with an error of class `ag_pairing_not_run`.

2.  **Grid.** One arm per row of `grid` (each row's settings applied to
    `base`), with `base` itself as the reference and again as its rerun,
    on every task and seed, through
    [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
    so an interrupted calibration resumes. A run is taken to cost at
    most the largest `budget.max_usd` of any arm, so an arm that raises
    that cap cannot take the calibration past `max_usd`; it also means
    fewer runs of the other arms are started. When the budget admits no
    grid run at all, the calibration warns (class
    `ag_calibration_empty`).

3.  **Proposals.**
    [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
    compares each arm with the reference. There is one proposal per
    setting, and an arm is evidence about a setting only when the arm
    changes it away from the base value. A setting is proposed as
    `"detected: better"` when an arm that differs from the base in that
    setting alone was `"detected: better"` there and its estimate is
    above the size of the rerun's difference from the reference. The
    label allows for every arm of the grid (see `adjust`), so the chance
    that a grid of arms no better than the base yields any proposal
    stays at the report's level however many arms it has. An arm
    detected better whose estimate is no larger than the rerun's is
    noise by the report's own reading: the value is kept, with the label
    `"detected: better, but no larger than the rerun's difference: keep"`.
    When only an arm that changes several settings at once was better,
    each of them is proposed with the label
    `"detected: better together with ... (not separable)"` and
    `separable = FALSE`: the experiment supports the arm as a whole, not
    one setting of it. A setting is not credited when the same arm
    without its change was tested and was better too. Otherwise the base
    value is kept, and the proposal says whether the arms were shown
    equivalent, an arm was detected worse (`"detected: worse: keep"`),
    the experiment was too small to tell, the setting was never varied
    from the base (`"not varied from the base: keep"`), or the grid
    varied it but none of those arms could be compared, as when the
    budget ran out before they had a run
    (`"not compared (no runs): keep"`). Each proposal has
    `basis = "tested"` and the numbers behind it; a kept row names in
    `arm` the arm it rests on, and has `NA` there and in the numbers
    only when no arm that changes the setting was compared.

The numbers of a proposal are those of one arm, the one with the highest
estimate among the arms the row's label speaks of, chosen on the same
tasks and seeds that measured it. `selected_from` counts the compared
arms that change the setting, whether or not they were detected: above
1, the estimate of a proposed change is therefore optimistic, so confirm
it on other tasks or seeds before relying on its size. `lower` and
`upper` are the family interval of
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
(`lower_family`, `upper_family`), which allows for every arm of the grid
and so still holds for the arm picked.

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
  worker_setup = NULL,
  min_runs = 3L,
  adjust = c("bonferroni", "none"),
  tasks_changed = c("error", "warning", "ignore"),
  sandbox_args = list()
)

# S3 method for class 'ag_calibration'
print(x, ...)
```

## Arguments

- client:

  The client, or a function `(arm, seed)` returning one.

- model:

  The model to ask. An arm whose grid row sets `model.actor` to another
  value than `base` has is asked on that model instead; the pairing
  check runs on `model` only, so check such a model with a calibration
  of its own first, and give `client` as a function when one client
  cannot reach both.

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
  settings. `safety.sandbox` may be in the grid only when `sandbox` is
  not given: the argument would hold for every arm, and the arm would
  test nothing.

- dir:

  The calibration's folder. A folder is for one model, client, sandbox
  and set of sandbox arguments: called again with another of these once
  it holds runs, `ag_calibrate()` stops with an error of class
  `hr_experiment_changed`, since the runs there would pass for the new
  setup's. Give each its own folder. A folder whose last runs were made
  under another version of harnessr or other session options is refused
  in the same way. A folder begun by harnessr 0.8.0 or earlier does not
  say what it ran with, and is not checked.

- max_usd:

  The budget for the whole calibration, in US dollars.

- base:

  The configuration calibrated against;
  [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
  by default.

- seeds:

  The seeds of the grid runs. Fewer than `min_runs` of them give
  estimates only, and no proposal to change anything.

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

- min_runs:

  The fewest seeds for intervals, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md):
  a whole number, 2 or more. The default is 3, so that the default
  `seeds` can detect a difference;
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)'s
  own default is 5, and no simulation backs either number. For the
  stricter reading give `seeds = 1:5` and `min_runs = 5`.

- adjust:

  How the labels allow for the several arms of the grid, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md):
  `"bonferroni"` (the default) or `"none"`, which reads each arm on its
  own and proposes more often by chance as the grid grows.

- tasks_changed:

  What to do when the calibration is run again with the same `dir` and a
  task has other content than the one first run under its id, passed to
  both
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  calls (the pairing check and the grid): `"error"` (the default)
  refuses, `"warning"` goes on with a warning of class
  `hr_experiment_task_changed`, which is shown although the calibration
  hides the experiments' other warnings, and `"ignore"` goes on
  silently. An
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  is told apart by its content, not by where its repository sits, so a
  moved or newly cloned repository needs none of this.

- sandbox_args:

  A named list of arguments for every run's sandbox, such as
  `list(image = "my-image:1", memory = "6g")` for `"container"` (see
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  and
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)).
  The pairing check uses them too.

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
`label`, `estimate`, `lower`, `upper`, `arm`, `n_tasks`, `seeds` (the
seeds the report compared, which are fewer than those asked for when the
budget ended inside a seed), `separable`: `TRUE` when a proposed change
rests on an arm that changes that setting alone, `FALSE` when it rests
on an arm that changes other settings too, `NA` when the value is kept,
and `selected_from`: how many compared arms change this setting, `NA`
when none was compared) and `spent_usd`, what `max_usd` was charged:
every run, those of failed pairing checks and of interrupted calls among
them, with a run of unknown cost at its cap.

## Details

A calibration makes at most `pairing_tasks` runs and then (grid arms +
2) x tasks x seeds.

A calibration with fewer seeds than `min_runs` can detect nothing: every
comparison is `"descriptive only"` and every value is kept. It warns
(class `ag_too_few_seeds`) before any run is made. The proposals are
written to `proposals.json` in `dir` and returned. No default and no
configuration is changed.

## See also

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Calibration"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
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
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
# \donttest{
# Slow: about ten seconds, since it makes four runs, each with its tests:
# one pairing run, then the base, its rerun and one grid arm.
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
cal <- ag_calibrate(scripted_model(5), "mock-model", list(task),
                    grid = list(budget.max_steps = 10), dir = tempfile("calibration-"),
                    max_usd = 5, seeds = 1, pairing_tasks = 1, sandbox = "copy")
#> Warning: 1 seed(s) are fewer than `min_runs` = 3: every comparison will be descriptive only, so this calibration can estimate but cannot propose a change. Give 3 seeds or more, or lower `min_runs`.
# One seed can propose nothing, and the label says so.
cal$proposals[, c("setting", "current", "proposed", "label")]
#>            setting current proposed                       label
#> 1 budget.max_steps     100       10 too few seeds to tell: keep
# }
```
