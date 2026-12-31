# A module card

`hr_card()` describes a module in a fixed form: what it is for, when it
acts, what it may change, the typed events it records (see
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md))
and the setting that switches it. Give one to
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
as `card`;
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
reads it back, and
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
lists it. With a card,
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
adds three rules: `card_events_known` (each event is a type
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
takes), `card_default_quiet` (a module on by default neither changes
requests nor makes extra calls) and `card_hidden_quiet` (a module that
reads hidden tests does not change requests).

## Usage

``` r
hr_card(
  purpose,
  trigger,
  effect,
  changes_requests,
  extra_calls,
  events,
  switch,
  default,
  out_of_scope = NA_character_,
  trigger_detail = NA_character_,
  indicators = character(0),
  egress = "none",
  untrusted_input = FALSE,
  uses_hidden_tests = FALSE,
  optimizer_scope = "none",
  revalidate_on_model_change = TRUE,
  evidence = NA_character_,
  switch_values = character(0),
  requires = character(0)
)
```

## Arguments

- purpose:

  What the module is for: one or two sentences.

- trigger:

  When it acts: `"always"`, `"condition"` (a condition the harness
  checks; say which in `trigger_detail`), `"model"` (the model asks for
  it, as a tool) or `"person"`.

- effect:

  `"read_only"`, or `"changes_state"` when it changes files, the
  workspace or the state a run keeps, such as its messages.

- changes_requests:

  Whether switching it on changes the requests a run sends, compared
  with the defaults.

- extra_calls:

  Whether switching it on makes model calls the defaults do not.

- events:

  The types of typed event it records, `character(0)` for none.

- switch:

  The setting that switches it, such as `"context.strategy"`, or `NA`
  for a module that is always on.

- default:

  `"on"` or `"off"`: whether it is on at the setting's default.

- out_of_scope:

  What it does not do, or `NA`.

- trigger_detail:

  The condition, for `trigger = "condition"`, or `NA`.

- indicators:

  Names of the numbers a reader of a run may look at to see it work,
  such as the fields of its events.

- egress:

  `"none"`, or the hosts it sends data to besides the model provider.

- untrusted_input:

  Whether it reads text from outside the harness, such as tool output or
  files, and acts on it or passes it to a model.

- uses_hidden_tests:

  Whether it reads a task's hidden tests or their results. Nothing a
  model reads may carry them.

- optimizer_scope:

  What an automated search may change in it: `"none"`, `"parameters"`,
  `"text"` or `"selection"`.

- revalidate_on_model_change:

  Whether a change of model calls for measuring it again.

- evidence:

  Why it is built this way and on by default or not: free text, or `NA`.

- switch_values:

  The values of the switch at which the module is on, when the plain
  rule does not say: a module is on when a `TRUE`/`FALSE` switch is
  `TRUE`, or when the switch's value names it. Give the values for a
  switch that names something else, such as a tool set, or `"*"` for any
  value that is not empty (`FALSE`, `NA` and `""` count as empty).
  [`print()`](https://rdrr.io/r/base/print.html) of an
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  lists the modules that are on by this rule.

- requires:

  Other settings that must also be set, to `TRUE` or to a value that is
  not empty, for the module to be on: a tool offered only when one
  setting allows it and another says what it may do.

## Value

An object of class `hr_card`, a list of the fields above.

## Details

`changes_requests` and `extra_calls` compare with the package's
defaults: switching the module on changes the requests a run sends, or
makes model calls the defaults do not make. A module that is itself the
default changes neither.

## See also

[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
to draw the modules and which are on,
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
whose print lists them,
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Module cards"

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
card <- hr_card(
  purpose = "Replaces old tool results with stubs that keep their call id.",
  trigger = "condition", trigger_detail = "the messages pass the trigger share",
  effect = "changes_state", changes_requests = TRUE, extra_calls = FALSE,
  events = "compaction", switch = "context.strategy", default = "off")
card
#> <hr_card>
#>   purpose:   Replaces old tool results with stubs that keep their call id.
#>   acts:      condition (the messages pass the trigger share)
#>   switch:    context.strategy, off by default
#>   effect:    changes_state; against the defaults, changes requests: yes; extra calls: no
#>   events:    compaction
#>   egress:    none; untrusted input: no; hidden tests: no
#>   optimiser: none; measure again on a new model: yes
```
