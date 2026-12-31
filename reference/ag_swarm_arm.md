# An experiment arm in which several agents share a task

`ag_swarm_arm()` makes an arm for
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
run by
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
that gives each part of a task to a separate agent and tests their
patches together. It is for a study of whether that beats one agent. The
agents work independently: they do not talk to each other. You divide
the task, or let a model divide it within limits you set
([`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)).

## Usage

``` r
ag_swarm_arm(config, parts)

# S3 method for class 'ag_swarm_arm'
print(x, ...)
```

## Arguments

- config:

  The
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  every part runs with. One with `safety.apply_patch` on is refused.

- parts:

  The parts of each task: a list by task id, a function of the task, or
  an
  [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md).
  See Parts.

- x:

  An `ag_swarm_arm`.

- ...:

  Ignored.

## Value

An object of class `ag_swarm_arm`, for the `arms` of
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md).
Its hash covers `config` and `parts`. A planner is hashed as its model,
its limits and the `extra_body` of its client. A function that another
function made is hashed as its code and the values that code reads (see
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)),
so two made with different values are two arms, and one made again in
another session is the same arm. Of an environment among those values
nothing is hashed, and of a function inside a list only its code. A
function written at top level, or in a package, is hashed as its code
alone.

The record of its runs has the fields of
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
for the merged patch, with these totals over everything the arm did:
`spent_usd`, `steps`, `calls`, `seconds`, `denials`, `compactions`,
`refusals`, `governor_refusals` and the token counts. It adds
`swarm_parts` (how many parts), `swarm_started`, `swarm_finished` (how
many ended `"passed"` or `"submitted"`), `swarm_merged` (how many
patches went in), `swarm_left_out` (the parts that conflicted, joined
with `;`), `swarm_longest_s`, `swarm_note`, `swarm_plan` (what an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
led to: `"divided"`, `"one"` agent, or a plan `"refused"`; `NA` without
one) and `swarm_plan_usd`. A task left to one agent has one part, run in
`whole`, and nothing to merge.

The run folder holds each part in `parts/<name>`, the merged run in
`merged`, and `swarm.json` with the outcome of each part.

## Details

For each task and seed the arm:

1.  finds the commit the task starts from, once for every part;

2.  runs each part from that commit with
    [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
    one after another;

3.  merges the patches of the parts that ended `"passed"` or
    `"submitted"`, in the order given. A patch that conflicts with those
    before it is left out and named, never edited to fit;

4.  runs the task's own tests on the result.

## Parts

`parts` is a list by task id, a function of the task that returns the
parts of that task, or an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md).
The rest of this section is about parts you give. The parts of one task
are a list or a character vector, named or not. Each is a prompt, or a
list with `prompt` and optionally `test` and `test_parse`, as in
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

A part without a `test` has nothing to check it and ends `"submitted"`.
It is not given the task's test: that can fail until the other parts are
done, and the agent would spend its repair rounds on their work.

A part starts from the task's repository, commit and protected paths. It
is never given the hidden tests, and the files they replace are taken
out of its workspace as they are for one agent. A function given as
`parts` gets the task without its hidden tests too.

## What decides the result

`correct` is the verdict of the task's own tests on the merged patch,
the hidden ones when it has any, as for one agent. A part that failed or
was left out is recorded (see Value) and does not settle it. The task's
visible tests run once there: a merged patch that fails gets no repair
round.

## Budget

The caps of `config` hold for the whole arm. Each part gets an equal
share of what is left, so what one part does not use passes to the next.
An arm with this configuration and one agent with it can so spend the
same at most. A share too small to start a part leaves it out:
`swarm_started` counts the parts that made a model call, and
`swarm_note` names the cap.

Parts run one after another, because
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
may already run several arms at once. `swarm_longest_s` is the time the
longest part took. With enough workers, the parts could not have
finished sooner.

## See also

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
to run several agents on work of your own;
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md);
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md),
section "Is it better than one agent?"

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
ref <- hr_config("automated")
parts <- list(`add-and-document` = list(
  add = list(prompt = "Make f() add one.", test = c("Rscript", "check-f.R"),
             test_parse = "exit"),
  document = "Say in README.md what f() does."))
arms <- list(one = ref, swarm = ag_swarm_arm(ref, parts))
arms$swarm
#> <ag_swarm_arm> automated profile, 1 task(s) in 2 parts
#>   the whole arm is held to 3 US dollars and 120 calls a task
# Give `arms` to hr_experiment() with a runner from ag_experiment_runner().
```
