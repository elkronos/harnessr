# Run steps as a graph, with branches and loops, as one arm

`hr_flow()` turns steps into an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
as
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
does, and lets them branch, join and loop. Wire a step with
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md);
one given as it is follows the step before it, so a flow of plain steps
runs as a chain does.

## Usage

``` r
hr_flow(
  ...,
  name,
  max_usd = NULL,
  save_dir = NULL,
  workers = 1L,
  version = "0.0.1"
)
```

## Arguments

- ...:

  Steps and nodes, named or not, or a flow or chain to derive from
  followed by steps, nodes and `NULL`s.

- name:

  The flow's name, one string, as an arm's name.

- max_usd:

  The most one run of the flow may spend, in US dollars. Required when
  the flow has a loop, an agent or several workers; `NULL` leaves the
  run's own limits.

- save_dir:

  A folder to save each finished step in, so that a run that stopped can
  go on; `NULL` saves nothing.

- workers:

  The most steps to run at the same time, 1 to 32.

- version:

  The flow's version, one string.

## Value

An [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
with the attributes `hr_steps`, the named list of its steps, and
`hr_flow`, its wiring. Wiring that cannot run is an error of class
`hr_bad_flow`.

## Details

Print a flow to see its wiring: each step in order, what it follows,
whether a condition or a person decides if it runs, and where it goes
back to.

## What a step gets

A step that follows one other gets what that step returned. A step that
follows several gets a named list of what those that ran returned. A
step that follows none gets the item. `ctx` is as in a chain, with
`ctx$results` added, the latest output of the steps it comes after, of
the step that goes back over it and of loops that ended before it, by
name, and `ctx$item`, the item the flow was given.

A step that makes requests outside `ctx`, as
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
does for a coding agent, can keep to the run's limits with two more.
`ctx$left()` returns what the run may still use, a list of `usd`,
`calls` and `tokens`, each `Inf` when it has no limit.
`ctx$add_trace(trace)` adds the requests of a trace of its own to the
run's. `ctx$left()$governor` is a governor with what is left, for a
trace of your own. Call `ctx$add_trace(trace, later = TRUE)` before its
first request as well: with several `workers`, what the step had sent is
then counted even when its process dies before it adds the trace.

`ctx$once(key, make)` settles a value for the whole run: the first step
to ask for `key` gets what the function `make()` returns, and every
later one gets that value. A run that goes on from `save_dir` gets it
too, as long as the step that made it is as it was. The value is made
again when the settings, the code or the input of that step changed, in
another arm or under another `ctx$item_id` of a benchmark, and each time
a step with `save = FALSE` that makes it runs. A saved step that had
read another value runs again.

For a value that depends on none of these,
`ctx$once(key, make, shared = TRUE)` keeps one for every run of the item
in that folder.
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
keeps the commit its coding agents start from that way. The same `key`
without `shared` is another value, and the `make` of a shared value
cannot ask for one that is not shared. A `key` that holds an
environment, an S4 object or an external pointer is refused, since its
content is no part of a hash (see
[`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)).

Two limits hold for a value that is not shared, in a flow with
`save_dir`:

- A finished step that only read the value can run again, and be paid
  for again within `max_usd`, when a step beside it failed or `workers`
  changed. The value can then be a new one, the same for every step of
  that run. Steps that ask for such a value are not shared between the
  arms of a benchmark. To avoid both, make the value in a step of its
  own, as its output, and have the steps that need it follow that one.

- A value stays when its step fails after `make()` returned. So `make()`
  should depend only on the item, the settings and the step's input, and
  not on something random or a model's reply from earlier in the step.

## Branches

A step whose `when` is `FALSE` is skipped, and so is a step all of whose
`after` steps were skipped. A step that follows several runs once each
of them has run or been skipped, when at least one ran.

## Loops

A step with `back_to` runs after the step it checks, and its output
becomes the input of the step it goes back to. Every step between the
two runs again. The steps after the loop wait until it is done: when
`when` is `FALSE`, or at `max_times` with `at_limit = "go_on"`. A loop
may hold another, whose count starts again each time round. Loops that
overlap in any other way are refused.

A flow with a loop, several `workers` or an agent
([`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md))
needs `max_usd`. It holds the requests made through `ctx` and those
given `ctx$trace` or added with `ctx$add_trace()`, on top of any limit
the run already has. It does not see a request a step sends in some
other way.

## Steps at the same time

With `workers` above 1, steps that do not depend on each other run
together, each in an R process of its own, at most that many at once.
All that can run at one moment start together, and the next start when
they are done. The result is the same as with one worker, for steps that
depend only on what they are given. It needs the 'future' and
'future.apply' packages; without them, or when the run has too little
left to share out, steps run one at a time.

Steps that run together each get an equal share of what the run has
left, so together they cannot pass a limit. One that its share stops
part way is an error, though the run may have more. When a step fails,
those beside it finish and are saved. When a process dies, those that
had finished are saved. A step cannot change a variable in your session
from its own process.

## Going on after a stop

With `save_dir`, what each step returned is saved there as it finishes.
Run the flow on the same item again, after an error, an interrupt or a
crash, and it goes on from there. A saved step runs again when its code,
its settings, what it was given, what it got from `ctx$once()`, or the
address, model or `extra_body` of the client changed. In a benchmark, a
step that reads `ctx$params`, `ctx$arm` or `ctx$item_id` has a saved
result for each value of it. A step of yours that uses `ctx` in another
way than `ctx$name`, such as in `arm$run(input, ctx)`, may read any of
them, so it has one for each arm and item. Give a function only the
parts of `ctx` it needs, and the arms share the step. A change to
anything else you put in `ctx` is not noticed. A step that did not
finish, a held one and one with `save = FALSE` always run again. For a
fresh run, give another folder.

`max_usd` then holds all the attempts at one item together, in a
benchmark those of each arm by themselves. An agent that was cut off
with the whole process counts as having spent its own `max_usd`, since
what it did spend is not known, and any other step counts what its
finished requests cost. To go on when nothing is left, raise `max_usd`.

A run is known by the flow's name, the item and the draw. One process at
a time may work on it; another is refused with an error of class
`hr_flow_busy`. The files hold what the steps returned, so keep the
folder as private as that. A result with the value of a credential in it
is not saved, with a warning, and a question or an answer with one is
refused. They are R data files: use only a folder you trust. A step that
returns something live, such as a connection, needs `save = FALSE`.

In a benchmark, a saved step takes no time and spends nothing, so do not
compare the cost of arms with a folder that already holds results.

## What it returns

The output of the last step, the one no step follows except to go back.
When the flow ends in several steps, it is the output of the one that
ran, or a named list when more than one ran. When none ran, the run is
an error of class `hr_flow_no_result`.

Each pass of a step is noted in `ctx$trace` under the label `flow_step`,
with the step's name, which pass it was and whether it ran, was skipped
or was already saved. To keep what each step was given and returned as
well, put an
[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md)
in the context as `flow_log`.
[`hr_graph()`](https://elkronos.github.io/harnessr/reference/hr_graph.md)
draws the flow and replays such a run.

## Deriving a flow

Given a flow or a chain first, `hr_flow()` derives a new flow from it.
`x = NULL` drops step `x`. A plain step replaces step `x` and keeps its
wiring; an
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md)
replaces both. A step under a new name is added at the end. A step that
named no `after` then follows the step now before it. A step that
another names cannot be dropped.

## See also

[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md),
[hr_flow_patterns](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
for ready-made flows,
[`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md),
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "A first workflow: two steps"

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
[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
[`hr_flow_patterns`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
[`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_graph.ag_team()`](https://elkronos.github.io/harnessr/reference/hr_graph.md),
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
  input$passed <- nchar(input$text) >= 8
  input
})
longer <- hr_step("longer", function(input, ctx) {
  input$text <- paste0(input$text, "!")
  input
})
final <- hr_step("final", function(input, ctx) input$text)
flow <- hr_flow(draft, check,
                longer = hr_node(longer, after = "check", back_to = "check",
                                 when = function(x) !x$passed, max_times = 5),
                final,
                name = "until-long-enough", max_usd = 1)
flow$run("hello", list())
#> [1] "hello!!!"
```
