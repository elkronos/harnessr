# Check mined tasks against their own solutions

For each task of a set from
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
runs its hidden tests twice in a fresh sandbox at the task's start: as
it is, where they must fail, and with the commit's own change applied,
where they must pass. When they already pass as it is, the second run is
skipped (`after` is `"not run"`), since the task is dropped either way.
The same holds when the first run says nothing about the code: it timed
out, ran out of memory, could not start, or reported no expectations
(every test was skipped). Such a run does not show that the tests fail
without the change, so the task is dropped; a first run that ended by
itself with an error (a test file that does not load without the change,
say) counts as failing. A task that passes before (the test checks
nothing the change made) or fails after (the test needs more than the
change, such as a package the sandbox lacks) cannot tell a good patch
from a bad one, and is dropped. No model is called.

## Usage

``` r
ag_task_set_verify(
  set,
  repo,
  sandbox = "container",
  timeout = 900,
  name = set$name,
  progress = interactive(),
  workers = 1L,
  ...,
  run_timeout = NULL
)
```

## Arguments

- set:

  An
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  from
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md).

- repo:

  The repository it was mined from.

- sandbox:

  The sandbox kind: `"container"` (the default) runs the tests where the
  agent runs would.

- timeout:

  Seconds each test run may take, at most; `run_timeout` usually sets a
  lower limit.

- name:

  The name of the set of kept tasks.

- progress:

  Whether to print one line per task.

- workers:

  Candidates checked at a time, 1 to 4. Above 1 they go to that many
  forked R processes (on Unix; elsewhere one at a time), each with its
  own sandbox. The kept tasks and the rows keep the set's order.

- ...:

  Passed to each sandbox, as
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  passes them: `image`, `memory` or `cpus` for `"container"`, so the
  tests are checked in the sandbox the runs will have.

- run_timeout:

  The seconds the runs will allow these tests: the `tools.timeout_s` of
  their configuration. `NULL`, the default, is the reference
  configuration's, 300 seconds. Each test run here gets the lower of
  this and `timeout`, as
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  would give it, so a task whose tests need longer, and could never pass
  in such a run, is dropped with the reason that the run timed out. To
  keep slower tasks give the limit your runs will have, and set
  `tools.timeout_s` to it in their configuration; `Inf` leaves `timeout`
  as the only limit.

## Value

An
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
of the tasks kept, with the attribute `verification`: a data frame with
one row per task, `id`, `before` and `after` (the verdicts), `kept`,
`seconds` (the whole check) and `reason`; and the attribute
`test_seconds`: for each task, by id, the seconds its slower test run
took, to compare with the `tools.timeout_s` of the runs. `reason` is
`NA` for a kept task and otherwise says why the task was dropped: the
tests passed before the change, the change did not apply, the tests
still failed with it, or they could not run. When no task is kept the
error, of class `ag_no_tasks`, carries the same `verification` and
`test_seconds`, so the reasons are not lost. A run that could not run
names the cause it found in the output, such as a timeout, a package
that did not install, a missing package, or an installed package older
than another package requires (common when the repository is itself a
dependency of testthat).

## See also

[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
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
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
writeLines("test_that('g doubles', expect_equal(g(2), 4))",
           file.path(repo, "tests", "testthat", "test-b.R"))
git("add", "-A")
git("commit", "--quiet", "--no-verify", "-m", "Add g(), which doubles its argument")
set <- ag_mine_tasks(repo, "mine")

# Kept only if its tests fail before the change and pass after it. For code
# you do not trust, use the default sandbox, "container".
kept <- ag_task_set_verify(set, repo, sandbox = "copy")
attr(kept, "verification")[, c("before", "after", "kept")]
#>   before  after kept
#> 1 failed passed TRUE
basename(ag_task_set_write(kept, tempfile("tasks-")))
#> [1] "mine-b6dd93f05e3b.json"
```
