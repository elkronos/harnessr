# A run configuration

`hr_config()` builds one validated object that holds every setting of a
harness run: its value, the evidence for its default and who may change
it. Start from a profile, lay a model's overlay on top, then your own
values; each layer wins over the one before.

## Usage

``` r
hr_config(
  profile = c("laptop", "automated", "scale"),
  ...,
  overlay = NULL,
  caps = NULL
)
```

## Arguments

- profile:

  `"laptop"`, `"automated"` or `"scale"`.

- ...:

  Settings by name, such as `budget.max_usd = 1`. A setting given twice
  is an error, here and in `overlay`.

- overlay:

  A named list of settings for a model, applied before `...`. It may
  change a cap but not switch one off: a cap set to `Inf` or `"off"` in
  it is an error of class `hr_cap_off_refused`. A cap it raises above
  the profile's value is listed in `$caps_raised` and in the print,
  since a very large cap limits nothing. It is kept in `$overlay`, so
  [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md)
  lays it on again over a profile's settings.

- caps:

  Several budget caps at once: a named list of `usd`, `steps`,
  `minutes`, `calls` and `tokens` (each a number, or `Inf` or `"off"` to
  switch that cap off), or `"off"` to switch them all off. Applied after
  the overlay; a cap also set by name in `...` is an error. `NULL`, the
  default, leaves the caps as the profile sets them.

## Value

An object of class `hr_config`: a list with `version`, `profile`,
`automated`, `values` (one resolved value per setting), `set` (the names
set by the profile, the overlay or you), `caps_off` (the caps set to
`Inf`), `caps_raised` (the caps the overlay raised above the profile's
value, where you did not set them yourself), `safety_loosened` (the
safety settings looser than their defaults), `given` (the names you set,
by name or through `caps`) and, when one was given, `overlay`.

## Details

Almost every default is a starting value inferred from the literature,
not one tested on your models;
[`print()`](https://rdrr.io/r/base/print.html) shows each setting's
basis and groups the guesses. The second printed line, "Modules on:",
names every registered module with a card (see
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md))
that the configuration switches on, with its kind;
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
draws the same as a picture. Caps are on by default. Set a cap to `Inf`
to switch it off: the configuration lists it in `$caps_off`, and its
print says so. `caps =` sets several at once by short name, and
`caps = "off"` switches them all off.

In an automated profile (`"automated"` or `"scale"`), a setting declared
tighten-only, such as `safety.network` or `safety.mask_secrets`, may
only be made safer than its default, or than the profile sets it; a
looser value is an error of class `hr_loosened`. `safety.sandbox` is not
tighten-only: the `"scale"` profile sets it to `"container"`, and a
value you give replaces that;
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses the copy sandbox for a real model in every profile. Every
profile turns `safety.secret_guard` on (see
[`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)).
A run configuration wins over
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
for the run it is handed to.

`names(hr_config()$values)` lists every setting, and printing a
configuration shows each with its value. The default caps are the same
in every profile: 100 steps (`budget.max_steps`), 120 calls
(`budget.max_calls`), 3 US dollars (`budget.max_usd`), 1800 seconds
(`budget.max_wall_clock_s`; `caps` takes it as `minutes`) and 2 million
tokens (`budget.max_tokens`).

`"automated"` has the settings of `"laptop"` and marks the run as one
nobody watches: you cannot loosen a tighten-only setting, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
denies an action that needs a person's approval without asking.
`"scale"` is the same with `safety.sandbox = "container"`.

A name in `tools.extra` must be a registered tool (see
`hr_modules("tool")`): an unknown name is an error of class
`gr_unknown_method`, as it is when a run starts.

## See also

[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md),
[`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md),
[`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md);
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
and
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)
for the modules a configuration switches on,
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
for the choices a run made, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
which takes one;
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md),
section "Building a configuration"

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
cfg <- hr_config("laptop", budget.max_usd = 1)
cfg$values$budget.max_usd
#> [1] 1
hr_config_hash(cfg)
#> [1] "23549d6a8506b0885cd0614841799610461281a0fc67ce07b64e718aa0663301"

# The first two printed lines: the profile and hash, then the modules the
# configuration switches on. The settings follow.
head(capture.output(print(hr_config("laptop", context.strategy = "none"))), 2)
#> [1] "<hr_config 0.3> profile laptop, hash ae6f761938d4"                                                                          
#> [2] "Modules on: tests (verifier); none (context_strategy); bash, create, edit, run_tests, search, view (tool); react_min (loop)"

# A cap switched off is listed.
hr_config("laptop", budget.max_steps = Inf)$caps_off
#> [1] "budget.max_steps"

# Several caps at once, and all of them off.
hr_config("laptop", caps = list(usd = 1, minutes = 10))$values$budget.max_wall_clock_s
#> [1] 600
hr_config("laptop", caps = "off")$caps_off
#> [1] "budget.max_steps"        "budget.max_usd"         
#> [3] "budget.max_wall_clock_s" "budget.max_calls"       
#> [5] "budget.max_tokens"      
```
