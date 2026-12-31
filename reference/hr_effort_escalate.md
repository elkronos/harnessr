# Raise reasoning effort for the next stage when a trigger fires

A policy for a call's `effort`
([`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md))
or a read's `effort_mode`
([`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)).
Every stage starts at `base` (one level, or a map named by call stem,
resolved as a static effort is). When a trigger in `on` fired during a
stage, the next stage is sent at `to`. The stage after a raised one goes
back to `base` unless a trigger fired in the raised stage too and a
raise is left: at most `max_escalations` raises happen in one run (one
trace), so at the default of 1 it always goes back. A stage is a call
label up to its second dot, with a merge level (`.level2`), a summary
level (`.L2`) and a judge's order (`.o2`) left off, so `map.answer` and
`reduce` are stages and `reduce.level1` belongs to `reduce`.

## Usage

``` r
hr_effort_escalate(
  base = "low",
  to = "high",
  on = .hr_escalate_triggers,
  max_escalations = 1L,
  replies = NULL
)

# S3 method for class 'hr_effort_escalate'
print(x, ...)
```

## Arguments

- base:

  The starting effort: one level, or a character vector named by call
  stem.

- to:

  The raised effort, one level.

- on:

  The triggers that raise the next stage. The default is all of
  `"truncated"`, `"parse_failure"`, `"schema_failure"`,
  `"verify_failed"`, `"not_in_document"`, `"unclear"` and
  `"disagreement"`, plus the names in `replies`. List a trigger of your
  own here if you report it with
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md).
  When you give `on`, a name in `replies` that it leaves out never
  raises a stage, and a warning says so.

- max_escalations:

  The most raises in one run: a whole number, 0 or more, or `Inf` for no
  limit.

- replies:

  `NULL`, or a named character vector from trigger name to the text a
  reply that signals it starts with.

- x:

  An `hr_effort_escalate`.

- ...:

  Ignored.

## Value

An object of class `hr_effort_escalate`.

## Details

harnessr detects three triggers itself: `"truncated"` (a `"truncate"`
step of the trace, or a reply cut off at its output cap; a cut made
while a stage packs its requests belongs to that stage, including one
made before its first request), `"parse_failure"` (a reply to one of
harnessr's own structured requests, such as `ctx$call_json()` in a
benchmark arm, a judge or a document reader, that is not JSON) and
`"schema_failure"` (one that does not fit the schema).
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
with a `schema` does not parse its reply, so it fires neither: check the
reply and report it with
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md).
`replies` names replies that are triggers: a named character vector from
trigger to the text a reply starts with, such as
`c(not_in_document = "NOT_IN_DOCUMENT")`; such a trigger fires when
every request of the stage replied with it. Other triggers
(`"verify_failed"`, `"unclear"`, `"disagreement"`, or any name of your
own that you list in `on`) fire when the caller reports them with
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md).

The policy keeps its state on the run's trace, so a call without a trace
goes out at `base`. Each raise writes an `"effort.escalate"` step naming
the triggers, the stage they fired in and the stage raised; when the
raised stage ends, an `"effort.resolve"` step records whether it fired
the same triggers again.
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
returns both as a table.

## See also

[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md),
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
for `effort_mode`,
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md),
section "Effort that rises only when needed"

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
pol <- hr_effort_escalate(base = "low", to = "high",
                          replies = c(not_in_document = "NOT_IN_DOCUMENT"))
pol
#> <hr_effort_escalate>
#>   base: low; raised to high for the next stage, at most 1 time(s) a run
#>   on:   truncated, parse_failure, schema_failure, verify_failed, not_in_document, unclear, disagreement

# A first stage that found nothing raises the second.
cl <- hr_mock_client(function(m, p) {
  if (identical(p$effort, "low") && grepl("first", m[[1]]$content)) {
    return("NOT_IN_DOCUMENT")
  }
  paste("done at", p$effort)
})
tr <- hr_trace()
hr_call(cl, "first step", model = "gpt-5.6-luna", trace = tr, label = "plan.draft",
        effort = pol)$text
#> [1] "NOT_IN_DOCUMENT"
hr_call(cl, "second step", model = "gpt-5.6-luna", trace = tr, label = "plan.final",
        effort = pol)$text
#> [1] "done at high"
hr_effort_log(tr)
#>        after      stage        triggers   to calls resolved
#> 1 plan.draft plan.final not_in_document high     1     TRUE
```
