# Let a model design a workflow

`ag_flow_design()` asks a model to put a workflow together for a task,
from parts you give. It may choose the parts, their order, the branches,
the loops, the teams and what each agent is asked to do. You see the
design first. Nothing runs until you run its flow, unless you set
`approve = FALSE`.

## Usage

``` r
ag_flow_design(
  task,
  parts,
  about = NULL,
  shapes = character(0),
  conditions = list(),
  max_agents = 4L,
  max_steps = 10L,
  max_times = 3L,
  max_rounds = 3L,
  max_usd,
  fallback = NULL,
  approve = TRUE,
  model = NULL,
  client = NULL,
  design = NULL,
  save_to = NULL,
  name = "designed"
)

ag_flow_design_step(parts, max_usd, ..., client = NULL, name = "designed")

# S3 method for class 'ag_flow_design'
print(x, ...)
```

## Arguments

- task:

  What to do: one string, or an
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  when a part is a coding agent.

- parts:

  A named list of steps, from
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  or
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md).
  A design may use a part more than once.

- about:

  What the parts do, a character vector named by part. An agent is
  described by its job when you say nothing. Every other step needs a
  line here.

- shapes:

  The team shapes a design may use: any of `"subagents"`, `"peers"` and
  `"network"` (see
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)).
  None unless you give it.

- conditions:

  A named list of functions of a step's input that return `TRUE` or
  `FALSE`, named so that a model understands them.

- max_agents:

  The most agents in a design. Members of teams and agents that check
  count too.

- max_steps:

  The most steps in a design.

- max_times:

  The most times a step may be done again.

- max_rounds:

  The most rounds of a team.

- max_usd:

  The most the request and the flow may spend together, in US dollars.

- fallback:

  What does the task when there is no design to use: a flow or another
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
  or a step. `NULL` uses the first agent in `parts`.

- approve:

  `TRUE` returns the flow without running it. `FALSE` runs it at once.

- model:

  The model that designs, or `NULL` for the client's own.

- client:

  The client that is asked, and that runs the agents without one of
  their own.

- design:

  A design to use in place of asking a model: a list, or a JSON file.

- save_to:

  A file to write the design to, or `NULL`.

- name:

  The name of the flow or the step.

- ...:

  Passed to `ag_flow_design_step()` by name: `about`, `shapes`,
  `conditions`, the limits, `fallback` and `model`, as above. Ignored by
  the print method.

- x:

  An `ag_flow_design`.

## Value

`ag_flow_design()` returns an object of class `ag_flow_design`: `flow`,
an [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
to run on `task`; `design`, or `NULL` when it was not used; `used`,
`"design"` or `"fallback"`; `why`, the model's reason; `note`, why no
design was used; `spent_usd`, what the request cost; `trace`; and
`result`, what the flow returned with `approve = FALSE`.

`ag_flow_design_step()` returns a step that returns what the designed
flow does.

## Details

`ag_flow_design_step()` makes a step that designs a workflow for each
item and runs it at once, for a benchmark or a larger flow. No one sees
those designs first.

## What a model may decide

The model reads the task and the names and descriptions of the parts,
and answers with data, never with code. It can add a job to an agent's
own. It cannot change an agent's tools, model, settings or limits, name
a part you did not give, or go above the limits below.

The design becomes a flow through
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md)
and
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
so it passes their checks too. A model's design that breaks one is
refused whole, not cut down. `fallback` then does the task, and `note`
says why.

The request counts toward `max_usd`, and the flow gets what it left.
Each agent keeps its own limits as well.

## Conditions

A step can depend on a condition with a name, and so can the end of a
loop. Every design may use `passed` and `not_passed`, which look at an
agent's tests, and `approved` and `not_approved`, which look for a last
line `APPROVED`. Give others in `conditions`. A condition is given what
the step before returned. When a step follows several, that is the last
one in its `after` that ran.

## Loops

A design can have an agent's work checked and done again `until` a
condition holds. Another agent may check it, or the condition looks at
the work itself. Each time, the agent gets what it had at first, its own
last version and what the check said, and a coding agent goes on from
its own patch. The steps after it get the last version. At `max_times`
the work goes on as it is. For a loop of any other form, build the flow
yourself with
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md).

## Using a design again

`design` in the result is a plain list, and `save_to` writes it as JSON.
Change it, then give the list or the file as `design =`. No model is
asked then, and the design is checked again. If your design breaks a
check, the call stops with an error of class `ag_bad_design`. It does
not use `fallback`. An agent that can write to that file can change the
workflow, so keep the file from agents.

## See also

[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "Let a model design it"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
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
cl <- hr_mock_client(function(m, p) {
  if (!grepl("You design a workflow", m[[1]]$content)) return("45.2 million")
  '{"why": "One look, then an answer.", "result": ["answer"], "steps": [
    {"name": "look", "part": "reader", "job": "Find the revenue.", "after": [],
     "only_if": "", "check_part": "", "check_job": "", "until": "", "max_times": 0},
    {"name": "answer", "part": "writer", "job": "Answer in one line.", "after": ["look"],
     "only_if": "", "check_part": "", "check_job": "", "until": "", "max_times": 0}]}'
})
x <- ag_flow_design("What was the revenue in 2024?",
                    parts = list(reader = ag_step("reader", "Look things up."),
                                 writer = ag_step("writer", "Write clearly.")),
                    max_usd = 1, client = cl)
x
#> <ag_flow_design> 2 step(s), for 0 US dollars
#>   why: One look, then an answer.
#>   look (reader), takes the task
#>       Find the revenue.
#>   answer (writer), after look
#>       Answer in one line.
#>   The result is that of answer.
#>   Nothing has run. To run it: x$flow$run(x$task, list(client = , trace = hr_trace()))
x$flow$run(x$task, list(client = cl, trace = hr_trace()))
#> <ag_step_result> answer: answered, 0 US dollars
#> 45.2 million
```
