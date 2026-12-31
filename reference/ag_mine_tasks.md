# Mine coding tasks from a repository's history

Reads the history of an R package's git repository and turns each small
commit that changed code under `R/` and a test under `tests/testthat/`
into a task specification for
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md):

- start:

  The commit's parent (`ref`).

- request:

  The commit's message, without pull-request numbers and trailers, and a
  sentence saying hidden tests check the change.

- check:

  The test files the commit added or changed, and any other file it
  changed under `tests/`, given as `hidden` files the model never sees.
  The test command installs the package into a temporary library and
  runs those test files only.

- solution:

  The commit's own change to `R/`, kept for
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md);
  the model never sees it.

## Usage

``` r
ag_mine_tasks(
  repo,
  name,
  max_tasks = 60L,
  max_r_files = 4L,
  max_r_lines = 300L,
  max_test_files = 3L,
  prefix = "c",
  interface = c("tag", "state", "none")
)
```

## Arguments

- repo:

  A folder inside the git repository of an R package.

- name:

  The task set's name.

- max_tasks:

  The most tasks to return.

- max_r_files, max_r_lines, max_test_files:

  The size limits above.

- prefix:

  The start of each task's id; the rest is the commit's short hash.

- interface:

  What to do with a task whose hidden tests use a name its prompt never
  states: `"tag"`, `"state"` or `"none"`, as above.

## Value

An
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
of specifications with `repo = TRUE`, each with `source` holding the
commit and its subject. Run its tasks with
`ag_task_set_tasks(set, repo)`. When no commit fits, the call stops with
an error of class `ag_no_tasks`. Raise `max_r_files`, `max_r_lines` or
`max_test_files`, or use a repository whose commits change code and its
tests together.

## Details

A file under `tests/` that the commit changed stays hidden only when the
hidden test files can use it: helper and setup files, those tests'
snapshots, and files whose name or folder their text names. Any other is
left as it was at the start. A commit whose hidden files are not all
UTF-8 text (a test fixture in another encoding) is skipped, since a task
set is JSON and cannot keep it.

A commit is taken when it has one parent, changes 1 to `max_r_files`
files under `R/` with at most `max_r_lines` lines added and removed
there, and 1 to `max_test_files` test files, and does not change
`DESCRIPTION` or `NAMESPACE`, which would ask the model to change
protected files. Its other files (documentation, data) stay as they were
at the start;
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
drops a task whose check needs them. Newer commits come first. The
repository is only read.

A commit message was written for people who already knew the change, so
the hidden tests may call a function or pass an argument the commit
added and the message never names; no model can know such a name. Each
task is checked for those with the interface check of
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
(code is parsed, never run, and no model is called), and `interface`
says what to do with one: `"tag"` (the default) tags it
`"unstated_names"`, so
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
reports it apart, `"state"` writes the names into its prompt, and
`"none"` leaves it.

## See also

[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Task sets"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md),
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
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
# A commit that changes a function and its test becomes a task.
writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
writeLines("test_that('g doubles', expect_equal(g(2), 4))",
           file.path(repo, "tests", "testthat", "test-b.R"))
git("add", "-A")
git("commit", "--quiet", "--no-verify", "-m", "Add g(), which doubles its argument")
ag_mine_tasks(repo, "mine")
#> <ag_task_set> mine, version 0550561ea316, 1 task(s)
#>   ce154e85d62              Add g(), which doubles its argument Make this change in the 
```
