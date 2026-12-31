# An agent as a step

`ag_step()` gives an agent one job and makes it a step for
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
or for an
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
in a benchmark. Each agent can have its own model, tools and limits. A
chain run by hand takes one only without a trace of its own.

## Usage

``` r
ag_step(
  name,
  job,
  model = NULL,
  config = NULL,
  tools = NULL,
  max_usd = 1,
  max_steps = 8L,
  client = NULL,
  task = NULL,
  run_dir = NULL,
  max_input_chars = 50000L,
  start = c("commit", "patch"),
  version = "0.0.1"
)
```

## Arguments

- name:

  The step's name.

- job:

  What the agent is to do, one string.

- model:

  The agent's model, or `NULL` for the `model.actor` of `config`, or
  else the client's own.

- config:

  An
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  for a coding agent. One with `safety.apply_patch` on is refused.

- tools:

  A list of
  [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md)
  tools, for an agent that looks things up.

- max_usd:

  The most one run of the step may spend, in US dollars.

- max_steps:

  The most requests an agent with `tools` may make.

- client:

  A client for this agent alone, or `NULL` for the run's.

- task:

  `NULL`, or a function of `(input, ctx)` that returns the
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  a coding agent works on.

- run_dir:

  A folder for a coding agent's run folders, one for each time it runs,
  or `NULL` for a temporary one.

- max_input_chars:

  The most characters given to the agent from the steps before it.

- start:

  Where a coding agent starts: `"commit"`, or `"patch"`, the commit with
  the patch of the step before it applied.

- version:

  The step's version, one string. The code of the tools that `config`
  names in `tools.extra`, and the texts of a prompt set of your own, as
  registered when the step is made, are part of the step's identity.

## Value

A step (see
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)).
It returns an object of class `ag_step_result`, a list of `name`, `text`
(the agent's reply), `status` (as
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
and
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
name it), `passed` (whether a coding agent's tests passed; `NA` for
others, and for a task with no test), `patch` and `run_dir` (for a
coding agent), `spent_usd`, and `offline` (whether all of a coding
agent's patch came from offline clients). A request that failed or was
refused is an error of class `ag_step_failed`, and so is a coding
agent's run that ended in an error or that a person asked to stop.
Ctrl+C in a coding agent's run stays an interrupt: it ends the flow, and
a benchmark or an experiment that runs it.

## Kinds of agent

- Given `config`:

  A coding agent, run by
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  in a sandbox of its own. It needs a task: what `task` returns, or else
  the step's input or the flow's item when that is an
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).
  Its prompt is `job`, then the task's.

- Given `tools`:

  A model that may call them, by
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md).
  They must be read-only.

- Given neither:

  A model that answers once.

## What it is given

`job`, and what the steps it follows returned, as text marked as data
and not instructions. An agent's result is given as its text and its
patch, a string as it is, and anything else as JSON. Text over
`max_input_chars` is cut, and the cut is named.

A coding agent starts from its task's commit and reads an earlier
agent's patch. The commit is what the task's `ref` named when a step of
the run first needed it, so a branch that moves meanwhile changes
nothing. To go on from a newer commit, have `task` return a task with
that commit as its `ref`.

With `start = "patch"` an agent starts with the earlier patch applied,
and its own patch then holds both. That needs exactly one patch among
what it was given, or none, and one that changes a protected file is
refused. It is never given a task's hidden tests, and `passed` says
nothing about them.

## Limits

`max_usd` holds each time the step runs, and so do the caps of `config`.
In a flow a coding agent also gets no more than the flow has left, its
time among it, and what it used is counted there. It may ask only the
models the flow's trace allows. A flow with an agent needs `max_usd` of
its own. In a chain, the step's own limits and those of the benchmark
hold it.

An agent whose model has no registered price is refused, since a limit
in dollars could not hold it. One that replies from a cache replays an
earlier run whose requests were the same.

## See also

[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "Use agents as steps"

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
cl <- hr_mock_client(function(m, p) {
  if (grepl("Review", m[[1]]$content)) "APPROVED" else "Revenue rose to 45.2 million."
})
flow <- hr_flow(
  writer = ag_step("writer", "Write one sentence about revenue."),
  # The step after the reviewer sees only the review, so the review repeats the sentence.
  reviewer = ag_step("reviewer", paste("Review the sentence. Repeat it, then say APPROVED or",
                                       "what is wrong.")),
  rewrite = hr_node(ag_step("rewrite", "Correct the sentence as the review asks."),
                    back_to = "reviewer", max_times = 2,
                    when = function(x) !grepl("APPROVED", x$text)),
  final = hr_step("final", function(input, ctx) {
    corrected <- ctx$results[["rewrite"]]
    if (is.null(corrected)) ctx$results$writer$text else corrected$text
  }),
  name = "write-and-review", max_usd = 1)
tr <- hr_trace()
flow$run("2024", list(client = cl, trace = tr))
#> [1] "Revenue rose to 45.2 million."
```
