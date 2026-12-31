# Agent runs as experiment runs

Makes the `runner`
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
calls for coding-agent runs: each arm is an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
(or an
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
or
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
which make several runs of a task), each task an
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
and each run an
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) in
the run folder the experiment gives it. A run counts as solved when it
ends `"passed"`, as unscored (`NA`) when the task has no tests
(`"submitted"`), and as not solved otherwise. A run that Ctrl+C ended is
no result: it stops the experiment with an error of class
`ag_run_interrupted`, and the same call makes it again and goes on.

## Usage

``` r
ag_experiment_runner(client, model = NULL, sandbox = NULL, ...)
```

## Arguments

- client:

  The client every run uses, or a function `(arm, seed)` that returns
  one, for arms that differ in model.

- model:

  The model to ask, or `NULL` for each configuration's `model.actor`.
  Given together with an arm whose `model.actor` names another model, it
  stops the experiment before its first run (class `ag_arm_overridden`):
  every arm would be the same model.

- sandbox:

  The sandbox kind, as in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
  Not to be given when the arms differ on `safety.sandbox`, for the same
  reason.

- ...:

  Passed to every run's sandbox, such as `memory` and `cpus` for
  `"container"` (see
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  and
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)).

## Value

A function `(arm, task, seed, run_dir)` returning the run's record:
`correct`, `status`, `stop_reason`, `spent_usd` (`NA` when the run asked
a model with no registered price, so its cost is unknown and
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
counts it as `run_usd`), `steps`, `calls`, `rounds` (test rounds),
`denials`, `patch_lines`, and the metrics of `result.json` (tokens,
seconds, compactions, refusals), with `cap_hit` naming the cap that
stopped a `"budget"` run, `model` the model that ran, `caps_off` the
caps that were off or could not act (joined with `;`, `NA` for none),
`usd_cap_unenforced`, `ignored_files` and `ignored_included` (how many
new files a `.gitignore` covers the patch leaves out, and how many it
holds; with the first above 0 a pass may not follow from the patch
alone), and `failure_kind`, why a run that did not pass failed (`NA` for
one that passed or had no tests). A run with `knowledge.sources` also
has `knowledge_calls`, how often the agent looked something up there.
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
uses `failure_kind`. The kinds: `"no_patch"` (no change to the code);
`"tests_failed:visible"` (the tests the model could run still failed);
`"tests_failed:hidden_only"` (the visible tests passed, the hidden ones
failed); `"tests_failed:never_ran"` (no visible test ran before the end
by any route: no run_tests call, no test command through bash, no
visible gate round); `"tests_failed:bash_only"` (tests ran only as
commands through bash); `"tests_failed"` (none of those);
`"cap:<limit>"`, such as `"cap:max_usd"`; `"guard:<name>"`, such as
`"guard:repeat"`; `"verifier"` (the tests passed, and the verifier that
`verifier.kind` names turned the change down); `"ignored_files"` (the
tests passed with a file the patch leaves out, under
`safety.ignored_files = "fail"`); `"denied"`; `"stopped"`;
`"model_error"`; `"oom"` (the test run ran out of memory); `"secret"`
(the output carried a credential and was withheld); `"task_invalid"`;
and `"other"`.

## Details

All runs of a task start from one commit: the one its `ref` named when
the experiment first ran it, kept in `start-commits.json` in the
experiment's folder. A branch that moves later changes nothing. For the
newer code, use a new folder.

## See also

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Coding-agent runs as experiment runs"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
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
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
runner <- ag_experiment_runner(scripted_model(2), model = "mock-model", sandbox = "copy")
arms <- list(ref = hr_config("automated"),
             short = hr_config("automated", budget.max_steps = 10))
ex <- hr_experiment(arms, list(task), runner, tempfile("experiment-"), seeds = 1,
                    max_usd = 1, run_usd = 0.1)
ex[, c("arm", "task", "correct", "status")]
#>     arm    task correct status
#> 1   ref add-one    TRUE passed
#> 2 short add-one    TRUE passed

# A real study needs more: tasks from a set, five seeds or more, and the
# reference again as a rerun arm, named in `reruns`:
#   arms$ref_rerun <- arms$ref
#   ex <- hr_experiment(arms, ag_task_set_tasks(set), runner, "study", seeds = 1:5,
#                       reruns = "ref_rerun", max_usd = 10, run_usd = 0.5)
#   hr_experiment_report(ex, "ref", rerun = "ref_rerun")
```
