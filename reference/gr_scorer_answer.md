# Score a reading recipe's answer against acceptable answers

An
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
for the
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)s
that
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
returns, against a reference from
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md).
An answer is right when its text contains any of the item's acceptable
answers, after both are folded the same way: lower case, runs of white
space as one space, curly apostrophes and quotation marks as straight
ones, and thousands separators dropped between digits, so `"1,204"`,
`"1 204"` (with a no-break or thin space) and `"1204"` are the same. A
number in a label is written in plain digits, so the label `100000`
accepts `"100,000"`. A number is matched whole: `"45.2"` is not found in
`"145.2"` or `"45.25"`, and `"12"` is not found in `".12"` (the decimal
0.12), in `"-12"` or in `"-$12"`, which the label `-12` matches. A unit
written against a number does not hide it (`"45.2m"` and `"5mg"` contain
`"45.2"` and `"5"`), and a hyphen between two numbers is a range, not a
minus sign (`"12-15"` contains `"15"`). A number matches by its value
however its decimals are written (`"0.6"` matches `".6"` and `"0.600"`),
except that three digits after a point following a whole part above 0
are left as written: `"5.000"` is five thousand in many locales. An
exponent is part of its number (`"1"` does not match `"1e+05"`, and
`"5"` does not match `"5 x 10^3"`). On an unanswerable item, labelled
`"NOT_IN_DOCUMENT"`, the answer is right when
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
says it reports the document does not hold the answer.

## Usage

``` r
gr_scorer_answer()
```

## Value

An
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
named `"answer_contains"`.

## Details

An answer that is not right gets the first of these failure kinds that
applies:

- `"parse_failure"`:

  There is no answer text: the output is not one value, or is a list
  with no `answer` or `text` of one value, or that value is `NA` or
  blank. A number, a factor or a logical is read as text, as it is in a
  label.

- `"budget_stop"`:

  The answer is `partial` and notes that a limit stopped it: the
  spending limit (`cost_cap_reached`), the call limit
  (`call_cap_reached`), or another limit that refused a request
  (`limit_refused`).

- `"refusal"`:

  A model refused a request of the run: a step of the answer's trace
  finished with reason `"refusal"` or `"content_filter"`, or the output
  is a refused
  [gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md).

- `"error"`:

  The reader reported a failed outcome, or, on an unanswerable item, it
  found nothing and some of its requests failed.

- `"not_in_document"`:

  An answer was expected and the reader said the document does not hold
  one.

- `"wrong"`:

  Anything else, an answer to an unanswerable question included.

An output that carries its own `failure_kind` keeps it, and a failed
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
is an `"error"`, as with
[`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md).
A stopped or refused run that still found an acceptable answer is right.
A not-found answer from a run that was stopped or refused is that stop
on an unanswerable item as well: a reader that ran out of budget did not
look. The same holds when requests of the read failed, as when 3 of 10
chunks came back with an error: the answer may stand in what was not
read, so "not found" is not right. The answer's `outcome` is still
`"not_found"`. In an ensemble, one member that lost no request and found
nothing is enough. A failed plan in `preview`, search step in
`iterative` or embeddings request does not count: the reader went on to
read without it. A failed scoring request in `rerank` does.

The `outcome` is the answer's folded text.

## See also

[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Arms and scorers"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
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
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
s <- gr_scorer_answer()
item <- list(question = "How many units?", document = gr_example())
s$fn(item, "Sheffield produced 12,400 units.", "12400")$correct
#> [1] TRUE
s$fn(item, "NOT_IN_DOCUMENT", "12400")$failure_kind
#> [1] "not_in_document"
s$fn(item, "NOT_IN_DOCUMENT", "NOT_IN_DOCUMENT")$correct
#> [1] TRUE
```
