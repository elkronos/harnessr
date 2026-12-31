# Draw a workflow, a team or a swarm, and replay a run

`hr_graph()` draws the steps or agents as boxes and what passes between
them as links, on a page you can explore: select a box to read about it,
and drag it to move it. Given a run, the page replays it moment by
moment: for a flow, what each step was given and returned; for a team,
the messages and the last replies; for a swarm, the part of each agent
and how it ended.

## Usage

``` r
# S3 method for class 'ag_team'
hr_graph(x, run = NULL, edit = FALSE, title = NULL, path = NULL, ...)

# S3 method for class 'ag_swarm'
hr_graph(x, combined = NULL, title = NULL, path = NULL, ...)

hr_graph(x, ...)

# Default S3 method
hr_graph(x, ...)

# S3 method for class 'hr_arm'
hr_graph(x, run = NULL, title = NULL, path = NULL, ...)

# S3 method for class 'data.frame'
hr_graph(
  x,
  run = NULL,
  nodes = NULL,
  edit = NULL,
  title = NULL,
  path = NULL,
  ...
)

# S3 method for class 'hr_graph'
print(x, ...)
```

## Arguments

- x:

  What to draw: see the section on it.

- run:

  A run to replay, or `NULL`.

- edit:

  For a data frame, `NULL` or what lets the reader change the graph. For
  a team, `TRUE` does: the page then writes the call of
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  for the team as it was changed. The code has the names, the jobs and
  the links, and its shape is always `"network"`: of peers or of a lead
  with subagents it makes agents that write along the same links, and
  only those the links say start. Add what else your agents need, such
  as a model or tools.

- title:

  The heading. `NULL` takes the name of what is drawn.

- path:

  `NULL`, or an HTML file to write.

- ...:

  Not used.

- combined:

  For a swarm, `NULL` or what
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  returned.

- nodes:

  For a data frame of links, the boxes: see "Drawing your own". `NULL`
  makes one for each name in the links.

## Value

An object of class `hr_graph`; with `path`, the path, invisibly.

## What it draws

- A flow or a chain:

  From
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  or
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md).
  A dashed link is followed only when a condition holds, and a dotted
  one goes back. `run` is the
  [`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md)
  that was in the context of a run of this flow. The log's latest run of
  the flow is replayed.

- A team:

  From
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md).
  Each link is who may write to whom. `run` is what the team returned.

- A swarm:

  From
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
  after its run. `combined` adds what
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  made of it.

- Anything else:

  A data frame with a row for each link: `from`, `to`, and if you like
  `label` and `type`, which is `"then"`, `"if"` or `"back"`.

Drawing runs nothing and asks no model.

## Where it shows

Printed in an interactive session, the graph opens in the viewer or the
browser. In an R Markdown or Quarto page made to HTML, a chunk that ends
in the graph shows it in place. Elsewhere, such as in a Markdown, Word
or PDF document, it prints as text. `path` writes one HTML file that
holds everything it needs, so you can send it to someone. It also holds
what the run's steps were given and said, so read it before you share
it. Text with the value of a credential in it (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md))
is withheld, and a box may not have one in its name.

## Drawing your own

`nodes` is a data frame with a row for each box: `id`, and if you like
`kind` (`"step"` or `"agent"`), `job`, a line about it, and `notes`,
more lines.

`run` is a data frame with a row for each thing that happened: `moment`,
a number that rows of the same moment share; `label`, the moment's
heading; `from`, `to` and `text`. A row with both `from` and `to` moves
along that link. One with only `from` is what that box said, and one
with only `to` what it was given.

`edit` lets the reader change the boxes and links, and shows the code
for the result. It cannot be given with `run`. The page calls the boxes
agents and speaks of a team, since that is what it is made for. It is a
list of `node`, a template for a box with the marks `{name}`, `{id}` and
`{job}`; `whole`, a template with `{nodes}`, `{from}` and `{to}`; and
`taken`, the names no box may have. All but `{name}` and `{nodes}` are
filled in with quotes around each value, and `{from}` and `{to}` with
commas between them.

## See also

[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
for the modules a configuration switches on,
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "See it and replay it"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md),
[`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md),
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md),
[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md),
[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md),
[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md),
[`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md),
[`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md),
[`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md),
[`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md),
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md),
[`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md),
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md),
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md),
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md),
[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md),
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md),
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md),
[`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md),
[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md),
[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
[`hr_flow_patterns`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
[`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md),
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md),
[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md),
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md),
[`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md),
[`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md),
[`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md),
[`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md),
[`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md),
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md),
[`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md),
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
[`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md),
[`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md),
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md),
[`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md),
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
draft <- hr_step("draft", function(input, ctx) list(text = input, passed = FALSE))
check <- hr_step("check", function(input, ctx) {
  input$passed <- nchar(input$text) >= 6
  input
})
longer <- hr_step("longer", function(input, ctx) {
  input$text <- paste0(input$text, "!")
  input
})
flow <- hr_flow(draft, check,
                longer = hr_node(longer, back_to = "check",
                                 when = function(x) !x$passed, max_times = 5),
                name = "until-long-enough", max_usd = 1)
log <- hr_flow_log()
out <- flow$run("hello", list(flow_log = log))
file <- hr_graph(flow, run = log, path = tempfile(fileext = ".html"))
unlink(file)
# Any links you have:
hr_graph(data.frame(from = c("ask", "read"), to = c("read", "answer")), title = "Reading")
#> <hr_graph> Reading: 3 box(es), 2 link(s)
#>   ask
#>   read
#>   answer
#>   ask -> read
#>   read -> answer
```
