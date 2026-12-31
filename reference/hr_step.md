# A step of a run, with the settings it was built with

A step does one part of a run: it takes what the step before it returned
(the item, for the first step) and returns what the next step takes.
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
runs steps in order as one
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md).
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
and
[`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
build the document steps (ingest, segment, retrieve, read) with this
function.

## Usage

``` r
hr_step(
  name,
  fn = NULL,
  params = list(),
  schema = NULL,
  input = NULL,
  output = NULL,
  version = "0.0.1",
  build = NULL,
  skill = NULL
)
```

## Arguments

- name:

  The step's name: one non-blank string.
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  uses it when the step is given without a name.

- fn:

  A function of `(input, ctx)`, or of `...`; `NULL` when `build` is
  given.

- params:

  A named list of the step's settings. A 64-bit integer in it is read as
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  reads one.

- schema:

  An
  [`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md)
  the settings are checked against, or `NULL`.

- input, output:

  What the step takes and returns: `NULL` or one of `"document"`,
  `"doc"`, `"chunks"`, `"answer"` and `"state"`.

- version:

  The step's version, one string. Change it when the step's behaviour
  changes.

- build:

  A function of the settings that returns the step's function, or `NULL`
  when `fn` is given.

- skill:

  A skill from
  [`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md),
  or `NULL`. Inside
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
  the step's `ctx$call()` and `ctx$call_json()` send the skill's
  instructions and references as a system message before the step's own
  messages, and `ctx$skill` holds the skill. The skill's hash is kept as
  the fixed setting `skill` and is part of the fingerprint, and the
  skill's version, when it has one, is the step's version.

## Value

A function of `(input, ctx)` with class `hr_step` and the attributes
`name`, `params` (as given), `resolved` (the settings the schema
resolved, or `params` without a schema), `extras` (settings the schema
does not name), `schema`, `input`, `output`, `version`, `build` `skill`
and `fingerprint`, a hash of the step's code, the values it reads, its
settings and its version. The values are found as
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
finds them, except that nothing in an environment is seen: steps pass
things to each other there. Give a setting in `params`, or change
`version`.

## Details

Give exactly one of `fn` and `build`:

- `fn`:

  A function of `(input, ctx)`. Inside a chain, `ctx` is the context
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  gives the arm (see
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)),
  with two more entries: `step`, the step's name in the chain, and
  `step_params`, its resolved settings. `ctx$params` is still the arm's
  `params`.

- `build`:

  A function of one argument, the step's settings as a named list, that
  returns such a function. `hr_step()` calls it at once, so it checks a
  setting when you build the step, before any benchmark runs.

With a `schema` (an
[`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md)),
[`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
checks and resolves the settings in `params` that the schema names and
fills every other setting of the schema from its default. A setting the
schema does not name is an error of class `hr_unknown_param` for a step
given `fn`. A step given `build` keeps it as a fixed extra setting,
which reaches `build` but is not part of the schema. Without a schema,
`params` is kept as given.

`input` and `output` say what the step takes and returns, so
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
can check the order of its steps: `"document"` (a file, URL or text),
`"doc"` (an ingested document), `"chunks"`, `"answer"` or `"state"`
(anything else). `NULL` declares nothing.

## See also

[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md),
section "Steps"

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
shout <- hr_step("shout", function(input, ctx) {
  paste0(toupper(input), strrep("!", ctx$step_params$marks))
}, params = list(marks = 2L),
   schema = hr_schema(hr_param("marks", "integer", default = 1L, min = 0, max = 5)))
attr(shout, "resolved")
#> $marks
#> [1] 2
#> 
shout("hello", list(step_params = attr(shout, "resolved")))
#> [1] "HELLO!!"
```
