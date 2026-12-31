# Record a typed event of a run

`hr_trace_event()` records one typed event of a run on a trace: a tool
call, a policy decision, a compaction, a cap reached, a guard that
fired, a checkpoint, a profile chosen, a setting a model changed, a
setting the run started with, or a round of the test gate. It is kept as
a step labelled `"event.<type>"`, so
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
lists it in order with the rest,
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
keeps it, and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
gives each type present a section of its own. A trace with no typed
events reads and prints as before.

## Usage

``` r
hr_trace_event(trace, type, ...)
```

## Arguments

- trace:

  A trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md).

- type:

  One of `"tool"`, `"policy"`, `"compaction"`, `"cap"`, `"guard"`,
  `"checkpoint"`, `"parameter"`, `"profile"`, `"setup"` or `"repair"`.

- ...:

  The event's fields, by name, each given once.

## Value

The trace, invisibly.

## Details

Each type needs some fields; any other named field is kept too.

- `"tool"`:

  `name`, `call_id` and `status` (such as `"ok"`, `"error"`, `"denied"`
  or `"timeout"`). Give `observation`, the text the tool returned, so a
  replay can hand it back, and `seconds`.

- `"policy"`:

  `action`, `decision` (`"allow"`, `"deny"` or `"ask"`) and `rule`, the
  rule that decided. For a call someone was asked about, `decided_by`
  (`"person"`, `"function"` or `"recording"`) and `reason`.

- `"compaction"`:

  `strategy`, `tokens_before` and `tokens_after`.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  adds `changes`, one record for each message it removed, cut to a stub
  or folded into a summary (see its value); `changed` and
  `tokens_changed`, their count and tokens; and `request_ref` and
  `request_step`, the last request recorded before it, whose prompt held
  them in full.
  [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
  reads their text back.

- `"cap"`:

  `limit` and `value`.

- `"guard"`:

  `guard` and `outcome`.

- `"profile"`:

  `name` and `by` (`"objective"` or `"rules"`): the registered profile a
  run chose at its start.

- `"parameter"`:

  `key`, `old`, `new` and `bound`: a setting changed during the run, by
  a model within the bounds a person gave. Give `reason` and `actor`.

- `"checkpoint"`:

  `ref`, what the checkpoint can be restored from.

- `"setup"`:

  `key`, `value` and `source`: a choice the run started with, one event
  per setting, recorded before the first request. `value` is text;
  `source` is where it came from: `"argument"` (an argument of the call
  that started the run), `"config"` (set by name in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)),
  `"profile"` (a registered profile the run chose), `"overlay"` (a
  model's overlay), `"preset"` (the run profile, such as `"scale"`) or
  `"default"`. The first event carries `n_keys`, how many there are.

- `"repair"`:

  `round` and `outcome` (`"start"`, `"passed"`, `"failed"` or
  `"kept_best"`): a round of the test gate. Give `outcome_code` (1 to 4
  in that order), `tests` (`"visible"` or `"hidden"`), `hidden`, a flag,
  and `tests_failed` and `tests_passed`, counts or `NA`. `verifier`
  names the verifier that turned down a change whose tests passed; leave
  it out otherwise.

## See also

[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md),
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
to count the events by module,
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "Events of a run", and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)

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
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md),
[`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md),
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
tr <- hr_trace()
hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
               observation = "[ FAIL 0 | PASS 12 ]", seconds = 4.2)
hr_trace_event(tr, "policy", action = "edit tests/a.R", decision = "deny",
               rule = "never edit tests/")
hr_trace_events(tr)[, c("label", "note")]
#>          label                                     note
#> 1   event.tool                         run_tests c1: ok
#> 2 event.policy deny: edit tests/a.R (never edit tests/)
```
