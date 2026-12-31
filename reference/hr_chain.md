# Run steps in order as one arm

`hr_chain()` turns steps into an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
whose run passes the item to the first step, what that returns to the
second, and so on, and returns what the last step returns. Each step is
called as `step(x, ctx)`, where `ctx` is the arm's context with
`ctx$step` (the step's name) and `ctx$step_params` (its resolved
settings) added; `ctx$params` stays the arm's `params`.

## Usage

``` r
hr_chain(..., name, version = "0.0.1")
```

## Arguments

- ...:

  Steps, or a chain to derive from followed by steps and `NULL`s.

- name:

  The chain's name, one string, as an arm's name.

- version:

  The chain's version, one string.

## Value

An [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
with the attribute `hr_steps`, the named list of its steps in order.

## Details

Steps come from
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
or
[`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md).
A named argument names its step, and the name is written into the step;
an unnamed one keeps the step's own name. Names must be unique, must not
contain a dot (a setting is named `"step.setting"`) and must not be
`name` or `version`.

Given a chain first, `hr_chain()` derives a new chain from it:
`x = NULL` drops step `x`, `x = step` replaces step `x` where it stands,
and a step under a new name is added at the end. For example,
`hr_chain(checked, judge = NULL, name = "nojudge")` is `checked` without
its judge.

`hr_chain()` checks the order as it builds the chain, from what each
step declares it takes and returns. A step that takes `"chunks"` when no
step before it returns chunks warns with class `hr_chain_gap`: a
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
read step would cut the document at the default settings without saying
so. A step that takes `"doc"` with no step before it returning one does
not warn: a chain usually starts at the segment step, which reads the
document at the default ingest settings, and a warning there would fire
on almost every chain. Add an ingest step first to choose those
settings. After a step that returns `"answer"`, only steps that take
`"answer"` or `"state"`, or declare nothing, may follow; any other is an
error of class `hr_bad_chain`. A held command step (see
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md))
must come last, or be followed only by other held steps; any other step
after it is an error of class `hr_held_not_last`.

The arm records each step's settings as given, as `"step.setting"`, in
`params` and as the settings
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
turns into `param.*` columns. Its configuration, which
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
and
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
compare, is a hash of the steps' names, versions, code, the values that
code reads and the resolved settings, so a setting given at its default
gives the same configuration as the setting left out.
[`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md)
lists every setting of the chain by path,
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md)
changes some of them, and
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
sweeps them by path, as
`hr_sweep(chain, data.frame(retrieve.top_k = c(2, 8)))`.

## See also

[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md),
section "Chains"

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
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ref <- gr_qa_reference(
  questions = c(revenue = "What was revenue in 2024?"),
  documents = gr_example(), answers = list("45.2 million"), split = "test")
tidy <- hr_step("tidy", function(a, ctx) {
  a$answer <- trimws(a$answer)
  a
}, input = "answer", output = "answer")
checked <- hr_chain(segment = gr_step("segment"),
                    retrieve = gr_step_retrieve(top_k = 4),
                    read = gr_step("read", reader = "stuff"),
                    tidy = tidy, name = "checked")
plain <- hr_chain(checked, tidy = NULL, name = "plain")
names(attr(plain, "hr_steps"))
#> [1] "segment"  "retrieve" "read"    
old <- hr_options(verbose = FALSE)
bench <- hr_benchmark(list(checked, plain), ref, runs = 5, client = cl,
                      scorer = gr_scorer_answer())
table(bench$arm, bench$correct)
#>          
#>           TRUE
#>   checked    5
#>   plain      5
hr_options(old)
```
