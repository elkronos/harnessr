# A coding task

`ag_task()` says what a run should do: the repository and commit it
starts from, what to ask the model, and how to check the result.

## Usage

``` r
ag_task(
  repo,
  prompt,
  test = NULL,
  ref = "HEAD",
  id = NULL,
  protected = NULL,
  hidden = NULL,
  cluster = NULL,
  replaced = c("remove", "keep"),
  family = NULL,
  size = NULL,
  tags = NULL,
  test_parse = c("testthat", "exit")
)
```

## Arguments

- repo:

  A folder inside a git repository. It is only read.

- prompt:

  What to ask the model, as you would ask a person.

- test:

  How to check the result: `NULL` for no check, `"testthat"` to run
  `testthat::test_dir("tests/testthat")`, or the command itself as a
  character vector, run in the workspace. The `test_dir()` call does not
  load your package: the tests see its functions only when a file in
  that folder, such as a helper file or the test file itself, sources or
  loads them. For an R package give
  `c("Rscript", "-e", "testthat::test_local(reporter = 'check')")`,
  which loads it first. Try the command on your repository before a paid
  run. How the command's result is read is `test_parse`: by default it
  must print a testthat summary line.

- ref:

  The commit, branch or tag to start from. The run sees what is
  committed there. It leaves out uncommitted edits and untracked files
  without a warning, so commit first.

- id:

  A short name for the task, used in the run's folder name.

- protected:

  Paths the run may not change, on top of the policy's defaults (see
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)).

- hidden:

  Files the model never sees, written into the workspace only while the
  test gate runs: a named list of file contents, each name a path inside
  the repository. A task mined from a fix uses it for the test the fix
  added. The file a hidden one replaces, if any, is put back after, so
  the patch holds only the model's changes. Their output is never sent
  to the model: repair rounds use the visible tests, and the hidden ones
  run once, at the end, to decide the run (a failure there ends it
  `"failed"` with stop reason `"hidden_tests"`).

- cluster:

  The group the task belongs to, for experiment reports (see
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md));
  the task's id by default.

- replaced:

  What to do with a file that a hidden one replaces: `"remove"` (the
  default) takes it out of the workspace before the model starts, so the
  visible tests are the rest of the suite; `"keep"` leaves it. A task
  mined from a fix usually changes an existing test file, and the old
  version checks the behaviour the task asks to change: kept, it fails
  on a correct fix and the model, which may not edit tests, spends its
  repair rounds on it. The removal is part of the run's starting point,
  so it is not in the patch and is not taken for a change to a protected
  path.

- family:

  The kind of task, such as `"bugfix"` or `"feature"`, or `NULL`.
  Profiles are measured per family, and the objective and the rules
  controller choose by it (see `objective.goal` and `controller.mode` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)).

- size:

  The task's size, such as `"small"` or `"large"`, or `NULL`; the rules
  controller can choose by it.

- tags:

  Labels for reporting, such as `"unstated_names"` for a task whose
  tests call a function the prompt never names, or `NULL`. A tag changes
  nothing about the run: experiment records carry it, and
  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  reports tagged tasks apart. Each is letters, digits, `.`, `_` and `-`.

- test_parse:

  How the result of the test command is read. `"testthat"` (the default)
  reads the last testthat summary line the command prints,
  `[ FAIL n | WARN n | SKIP n | PASS n ]`: a command that prints none is
  judged an error whatever its exit code, so the run can never pass.
  `"exit"` reads the exit code, for a command such as `make test` or
  `pytest`: 0 is a pass and anything else one failure. The command then
  runs through `sh`, which must be there where it runs. It is part of
  the task's `hash` only when it is `"exit"`.

## Value

An object of class `ag_task`. Its `hash` covers everything the task is
made of except where the repository sits (`repo`):
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
records a task under it, so an experiment, or an
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
resumes after the repository was moved or cloned again, and still
refuses a task whose prompt, tests or other content changed. The hash is
made here: a task changed by hand afterwards keeps the old one, so build
a changed task with `ag_task()` again. What `ref` points at is not part
of it.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "A repository and a task"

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
# The script made its task with this call, on a repository in tempdir().
ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one")
#> <ag_task> add-one at /tmp/RtmpDgDZ3q/repo-1b26183dc8d3 (HEAD)
#>   test: testthat
#>   prompt: Make f() add one to its argument.
```
