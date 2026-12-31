# Agents that work together

`ag_team()` lets agents from
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
send each other messages, in rounds, within one budget. The team is a
step, so it runs in
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
or in an
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
of a benchmark, and can be compared there with one agent. A chain run by
hand takes a team only without a trace of its own.

## Usage

``` r
ag_team(
  ...,
  shape = c("subagents", "peers", "network"),
  links = NULL,
  rounds = 3L,
  max_usd,
  task = NULL,
  run_dir = NULL,
  name = "team",
  version = "0.0.1"
)
```

## Arguments

- ...:

  The agents, each from
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  and named. At least two.

- shape:

  Who sends to whom: see Shapes.

- links:

  For a network, a data frame with columns `from` and `to`.

- rounds:

  The most rounds.

- max_usd:

  The most the whole team may spend in one run, in US dollars. What is
  left is divided among the agents still to work in a round. An agent
  whose model has no registered price (see
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md))
  is refused, since a limit in dollars could not hold it.

- task:

  `NULL`, or a function of `(input, ctx)` that returns the
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  the coding agents work on. Without it, the step's input or the flow's
  item is used.

- run_dir:

  A folder for the coding agents' run folders, or `NULL` for a temporary
  one.

- name:

  The step's name.

- version:

  The step's version, one string.

## Value

A step (see
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)).
It returns an object of class `ag_team_result`, which is also an
`ag_step_result` (see
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)):
`text` is the lead's last reply, or each agent's; `status` says why the
team stopped: `"done"`, `"settled"`, `"rounds"` or `"budget"`; `passed`
whether the merged change passed the test, or `NA`; `patch` the merged
change. It adds `replies`, each agent's last result; `messages`, a data
frame of what was sent; `log`, a data frame of each time an agent
worked; `rounds`; and `left_out`, why a patch is not in the merged one.

## Shapes

- `"subagents"`:

  A lead gives jobs and reads the results. The others answer only the
  lead. The lead is the agent named `lead`, or else the first. It cannot
  be a coding agent.

- `"peers"`:

  Everyone sends to everyone.

- `"network"`:

  An agent sends only along `links`. One that nobody sends to starts;
  the others wait for their first message.

## How it runs

In a round, each agent that has something new to read works once. All of
them see what was written before the round, so their order does not
matter. An agent is given the team's task, its own last reply and the
messages, as data and not instructions, each marked with who sent it. A
message that holds a credential is withheld.

A lead writes a line `TO: name` and the job below it, once for each
agent it wants. It ends the work with a last line `DONE`, or by giving
no jobs. After the last round it is asked once more, for its answer.
Other agents write `DONE` when they have nothing to add.

The team stops when the lead is done or all peers are, when nobody has
anything new to read, after `rounds`, or when what is left of `max_usd`,
or of the run's limits, does not cover the next request. Finished work
is still merged and tested then.

An agent that fails is reported to those it writes to, and in a team
without a lead it is tried once more. A lead that fails ends the team
with an error of class `ag_step_failed`. A lead with `tools` needs
enough `max_steps`, which holds for each turn.

## Coding agents

Each has its own sandbox and goes on from its own earlier patch. After a
round that changed a patch, git merges the patches and the harness runs
the task's test on the result, which is what has to pass: one part alone
may not. A patch from a run that stopped at a limit or on an error is
left out, and the agent's last finished one stands. No model merges. A
conflict or a failed test goes back as a message, and an agent whose
patch did not merge starts next from the merged one. The task's hidden
tests are not run or shown. Give all coding agents a real client, or all
an offline one: a mix is refused, since an offline agent's sandbox does
not isolate what a real model wrote.

## See also

[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
for agents that do not talk;
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "Agents that work together", and
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)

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
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
cl <- hr_mock_client(function(m, p) {
  if (grepl("Plan", m[[1]]$content)) {
    if (grepl("45.2", m[[2]]$content)) return("Revenue was 45.2 million.\nDONE")
    return("TO: reader\nFind the revenue for 2024.")
  }
  "It was 45.2 million."
})
team <- ag_team(lead = ag_step("lead", "Plan the work and answer."),
                reader = ag_step("reader", "Look things up."),
                shape = "subagents", max_usd = 1)
flow <- hr_flow(team = team, name = "ask-a-team", max_usd = 1)
got <- flow$run("What was the revenue in 2024?", list(client = cl, trace = hr_trace()))
got
#> <ag_step_result> team: done, 0 US dollars
#> Revenue was 45.2 million.
#>   subagents, 2 round(s), 2 message(s); worked: lead 2, reader 1
got$messages
#>   round   from     to                       text
#> 1     1   lead reader Find the revenue for 2024.
#> 2     1 reader   lead       It was 45.2 million.
```
