# Run several coding agents at once

`ag_swarm()` runs a list of coding tasks, several at a time, under one
budget. Each task is an ordinary
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) in
its own sandbox, from the same commit. The agents work independently and
do not talk to each other.
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
then checks that their patches work together.

## Usage

``` r
ag_swarm(
  tasks,
  client,
  config = hr_config("automated"),
  dir,
  max_usd,
  workers = 2L,
  model = NULL,
  sandbox = NULL,
  deliver = c("patch", "branch"),
  approve_rules = NULL,
  planner = NULL,
  retry = character(0),
  worker_setup = NULL,
  ...
)

# S3 method for class 'ag_swarm'
print(x, ...)
```

## Arguments

- tasks:

  A list of
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)s
  with different ids, in one repository and from one commit. With a
  `planner`, one
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- client:

  The client every run uses, or a function of the task that returns one.
  With a `planner`, the function is also called with the task as you
  gave it, before it is divided. That client makes the planner's request
  when the planner has none of its own.

- config:

  The
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  of every run, or a list of them by task id. Each needs a dollar cap,
  and `safety.apply_patch` off.

- dir:

  The swarm's folder.

- max_usd:

  The most the whole swarm may cost, in US dollars. At least the largest
  dollar cap of one run, and more than that with a `planner`.

- workers:

  Agents at a time, 1 to 4.

- model:

  The model to ask, or `NULL` for each configuration's `model.actor`.

- sandbox, deliver, approve_rules:

  As in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).

- planner:

  An
  [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
  or `NULL` when you divide the work.

- retry:

  Statuses to try again, such as `"error"` or `c("error", "stopped")`.

- worker_setup:

  A function with no arguments, run once in each worker before its first
  run, or `NULL`.

- ...:

  Passed to every run's sandbox, such as `image` or `memory`.

- x:

  An `ag_swarm`.

## Value

A data frame of class `ag_swarm` with a row for each task, those that
did not start included: `task`, `status`, `failure_kind`, `error` (why
the run did not finish), `changed` (whether the patch holds a change),
`files` (those it touches, joined with `;`), `overlaps` (the other tasks
that touch one of them), `branch`, `spent_usd` (over every try, `NA`
when unknown), `tries` and `run_dir`, the folder of the latest try,
which
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
reads. Printing shows first what needs attention.

## Details

You divide the work by giving a list of tasks. Or give one task and an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md):
a model then decides whether one agent does it or several, up to the
number you allow. The planner's request counts toward `max_usd`.

## Budget

Two limits hold at once. Each run is held to the caps of its own
configuration, and `max_usd` is the most the whole swarm may cost. A run
starts only when what is spent plus its full dollar cap fits `max_usd`,
so a swarm can stop with money left. The tasks that did not start have
the status `"not_started"`: raise `max_usd` and make the same call
again.

## Going on, and trying again

The same call in the same `dir` runs only what never started or was
interrupted. A task that ended is not run again, whatever its status.
Name statuses in `retry` to try those again, once per call:
`retry = "error"`, say. Every try is kept and counts toward `max_usd`.
The starting commit is the one the first call found, wherever the branch
points by then.

Interrupting R asks each running agent to stop before its next step.
With `workers` above 1 they may need a moment, and a new call is refused
(`hr_experiment_busy`) until they have ended. An interrupted task starts
over, and what it had spent counts.

## Workers

With `workers` above 1 each agent runs in a new R session. This
session's
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
a key set with `options(harnessr.api_key =)`, the models the swarm uses,
with their prices, and the tools and prompt sets its configurations name
are sent there, and so is what your functions name in your workspace
(see
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)).
Anything else, such as a verifier or a sandbox of your own, is set up by
`worker_setup`. A worker that lacks something a configuration needs, or
the key its client needs, stops the swarm before its first run.

Agents start in batches of at most `workers`. A batch holds only as many
as have their full dollar cap free in `max_usd`, and the next batch
waits for all of it to end. For four at once under the default cap of 3
US dollars, `max_usd` must be at least 12.

## See also

[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md);
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
to measure a swarm against one agent;
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md),
section "A first swarm, offline"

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
repo <- tempfile("repo-")
dir.create(repo)
writeLines("f <- function(x) x", file.path(repo, "f.R"))
git <- function(...) system2("git", c("-C", shQuote(repo), ...), stdout = TRUE)
git("init", "-q")
#> character(0)
git("add", ".")
#> character(0)
git("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")
#> character(0)
tasks <- list(ag_task(repo, "Say in f.R what f() does.", id = "comment"),
              ag_task(repo, "Add a README.", id = "readme"))
# A stand-in for a model, which changes nothing.
client <- hr_mock_client("Nothing to do.")
ag_swarm(tasks, client, dir = tempfile("swarm-"), max_usd = 6)
#> <ag_swarm> 2 of 2 task(s) finished, 0 US dollars spent
#>   submitted    comment: no change was made
#>   submitted    readme: no change was made
#>   folder: /tmp/RtmpDgDZ3q/swarm-1b2625f3c394
unlink(repo, recursive = TRUE)
```
