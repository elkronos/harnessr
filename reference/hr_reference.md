# A reference set to score arms against

A reference holds the items a benchmark runs every arm on, the label
each item is scored against, the cluster it belongs to (the unit whose
items share errors, such as a document or a task), and the split it is
in.

## Usage

``` r
hr_reference(
  items,
  labels,
  cluster,
  split = c("dev", "exploratory", "calibration", "test", "final"),
  inclusion_prob = 1,
  strata = NULL,
  coders = NULL
)

hr_reference_add(
  reference,
  items,
  labels,
  cluster,
  split = c("dev", "exploratory", "calibration", "test", "final"),
  inclusion_prob = 1,
  strata = NULL,
  coders = NULL
)
```

## Arguments

- items:

  The items, one per element: a named list whose names are the item ids
  and whose elements are the payloads the arms are given (any R object:
  a question, a question with a file path, a record), a named character
  vector (names are ids, values payloads), or an unnamed character
  vector of ids, which are then their own payloads.

- labels:

  The label of each item, one per item: an atomic vector, or a list
  whose elements may hold several accepted answers. `NA` or a blank for
  an item with no label, which is scored `NA`. Unnamed, the labels go to
  the items in order; named, they go to the items by name, and the names
  must be the item ids. The same holds for `cluster`, `split`,
  `inclusion_prob` and `strata` when they give one value per item.

- cluster:

  The cluster of each item, one per item, or one value for all. Taken as
  text.

- split:

  The split of each item, one per item, or one value for all: `"dev"`,
  `"exploratory"`, `"calibration"`, `"test"` or `"final"`. Without
  `split`, every item goes in `"dev"`.

- inclusion_prob:

  The probability each item was drawn into the reference, in (0, 1\]:
  one per item or one for all.

- strata:

  The sampling stratum of each item, or `NULL`.

- coders:

  The labels individual coders gave, one row per item and one column per
  coder (a matrix or data frame), or `NULL`. Rows with names go to the
  items by name, and the names must be the item ids, as
  [`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
  gives them; without names, or with the row numbers of a data frame,
  they go in order.

- reference:

  An `hr_reference`.

## Value

An object of class `hr_reference`: a list of `ids`, `items` (the
payloads, named by id), `labels`, `cluster`, `split`, `inclusion_prob`,
`strata`, `coders` and `hash`. `hr_reference_add()` returns a new
reference holding the old items and the new ones, sharing the old one's
lock.

## Details

The splits keep tuning apart from evidence. `"dev"` is for tuning
prompts and thresholds, and
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
marks its rows as not reportable. `"exploratory"` is for early
experiments kept out of the test set, `"calibration"` for setting signal
thresholds, `"test"` for the reported comparison, and `"final"` for a
held-out set run once per release.

`inclusion_prob` is the probability with which each item was drawn into
the reference, for estimates that weight items by it (see
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md));
1 means every item of the population is in the reference.

A reference is locked when a benchmark starts scoring it. After that
`hr_reference_add()` refuses to add items to it or to any reference
built from it, with an error of class `hr_reference_locked`, so gold
items cannot be chosen after the results are seen. The lock is shared by
every copy of the reference. What an environment or an S4 object in a
payload holds is not in the hash (see
[`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)):
put what matters of it in a list. The `hash` is a SHA-256 hash of the
ids, payloads, labels, clusters, splits, inclusion probabilities, strata
and coders;
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
refuses a reference whose content no longer matches it.

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "References and splits"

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
ref <- hr_reference(
  items = list(q1 = "Capital of France?", q2 = "Capital of Peru?",
               q3 = "Capital of Chad?"),
  labels = c("Paris", "Lima", "N'Djamena"),
  cluster = c("europe", "americas", "africa"),
  split = "test")
ref
#> <hr_reference> 3 item(s) in 3 cluster(s)
#>   splits: test 3 
#>   hash: 14e0a94eaaec

# Items can be added until a benchmark has scored the reference.
ref <- hr_reference_add(ref, list(q4 = "Capital of Fiji?"), "Suva", "oceania",
                        split = "test")
length(ref$ids)
#> [1] 4
```
