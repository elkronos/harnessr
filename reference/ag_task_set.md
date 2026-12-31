# Versioned task sets

A task set is a frozen list of coding tasks that experiments are
measured on. `ag_task_set()` builds one from task specifications and
gives it a version, the first 12 characters of the hash of its content:
change a prompt, a test or a file and the set gets a new version.
`ag_task_set_write()` saves it as `<name>-<version>.json`, and
`ag_task_set_read()` reads it back and refuses a file whose content no
longer matches its version (class `ag_task_set_changed`).
`ag_task_set_tasks()` turns the specifications into
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s.

## Usage

``` r
ag_task_set(specs, name)

# S3 method for class 'ag_task_set'
print(x, ...)

ag_task_set_write(set, dir)

ag_task_set_read(path)

ag_task_set_tasks(set, repo = NULL)
```

## Arguments

- specs:

  A list of task specifications (not
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s).

- name:

  The set's name: letters, digits, `.`, `_` and `-`.

- x:

  An `ag_task_set`.

- ...:

  Ignored.

- set:

  An `ag_task_set`.

- dir:

  The folder to write to.

- path:

  A file written by `ag_task_set_write()`.

- repo:

  The repository for specifications with `repo = TRUE`.

## Value

`ag_task_set()` and `ag_task_set_read()` return an object of class
`ag_task_set`, a list with `name`, `version` and `specs`.
`ag_task_set_write()` returns the file's path. `ag_task_set_tasks()`
returns a named list of
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s.

## Details

A specification is a list with `id`, `prompt` and `test` (as in
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)),
optionally `ref`, `protected`, `hidden`, `cluster`, `replaced`,
`family`, `size`, `tags` and `test_parse`, and where its repository
comes from: either `files`, a named list of file contents from which a
small git repository is made (a toy task), or `repo = TRUE` for a task
on the repository given to `ag_task_set_tasks()` (a task mined from that
repository's history, whose `ref` is the commit it starts from). The toy
set shipped with the package is
`system.file("agent-tasks", "toy.json", package = "harnessr")`.

The names in `files` and `hidden` are paths inside the repository:
relative, with no `..` or `.git` step, each given once. Any other name
is refused with an error of class `gr_bad_setting`. The version is the
same in every locale. A set written by an earlier version of harnessr,
whose `protected` paths were ordered by the locale it was written in,
still reads: it keeps the version in its file.

`ag_task_set_write()` writes plain ASCII JSON: other characters, and the
second hyphen of a double hyphen, are `\u` escapes, so the file reads
the same in every locale and code quoted in a task passes text checks.

## See also

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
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
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
set <- ag_task_set(list(list(
  id = "add-one", prompt = "Make f() add one.", test = "testthat",
  files = list("R/a.R" = "f <- function(x) x\n",
               "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"))),
  name = "tiny")
set
#> <ag_task_set> tiny, version d50e161eca41, 1 task(s)
#>   add-one                  Make f() add one.
f <- ag_task_set_write(set, tempdir())
identical(ag_task_set_read(f)$version, set$version)
#> [1] TRUE
```
