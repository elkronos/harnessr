# The minimum detectable difference of a paired, clustered design

`hr_mdd()` gives the smallest paired accuracy difference a benchmark of
`n_items` items can detect, and `hr_n_needed()` the number of items
needed to detect a given one. Both use the closed form for a paired
comparison of two proportions with a true difference of 0:

n_eff = (t\_(C - 1, 1 - alpha') + t\_(C - 1, power))^2 x p_disc /
Delta^2,

with t quantiles on C - 1 degrees of freedom for C clusters: the degrees
of freedom of the cluster-robust t bound that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
tests non-inferiority with.

## Usage

``` r
hr_mdd(
  n_items,
  n_clusters = NULL,
  m = NULL,
  icc = NULL,
  p_disc = NULL,
  cv = 0,
  power = 0.8,
  alpha = 0.025,
  n_contrasts = 1,
  holm = TRUE,
  zero_floor = TRUE
)

hr_n_needed(
  delta,
  m = NULL,
  icc = NULL,
  p_disc = NULL,
  cv = 0,
  power = 0.8,
  alpha = 0.025,
  n_contrasts = 1,
  holm = TRUE,
  true_diff = 0,
  zero_floor = TRUE
)

# S3 method for class 'hr_mdd'
print(x, ...)

# S3 method for class 'hr_n_needed'
print(x, ...)
```

## Arguments

- n_items:

  The number of scored items.

- n_clusters:

  The number of clusters the items fall in, or `NULL`. With `m` left
  `NULL`, m = n_items / n_clusters.

- m:

  The mean number of items per cluster, or `NULL`. With both `m` and
  `n_clusters` left `NULL` the items are taken as independent (m = 1).

- icc:

  ICC_D, the intra-cluster correlation of the paired item difference, in
  \[0, 1). Required when m \> 1; take it from a pilot on the dev split.

- p_disc:

  The share of items on which the two arms disagree, in (0, 1\].
  Required.

- cv:

  The coefficient of variation of cluster sizes, 0 for equal clusters.

- power:

  The power, in (0, 1).

- alpha:

  The one-sided significance level, in (0, 0.5). 0.025 matches a
  one-sided 97.5% bound.

- n_contrasts:

  The number of confirmatory contrasts in the Holm family.

- holm:

  `TRUE` to adjust alpha for Holm over `n_contrasts`.

- zero_floor:

  `TRUE` (the default) to hold the result to the bound
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  gives when no item is discordant, where that is likely (see the
  section on arms that mostly agree); `FALSE` for the closed form alone.

- delta:

  The difference to detect, as a proportion (0.08 for 8 points).

- true_diff:

  The true difference assumed for a non-inferiority test, at most 0: the
  test must then tell -delta from `true_diff`, so the gap is delta +
  true_diff.

- x:

  An `hr_mdd` or `hr_n_needed`.

- ...:

  Ignored.

## Value

`hr_mdd()` returns an object of class `hr_mdd`, a list with `mdd` (a
proportion: 0.08 is 8 points, the unit
[`print()`](https://rdrr.io/r/base/print.html) uses) and the design it
rests on: `n_items`, `n_clusters`, `m`, `m_adj` (the size after the cv
correction), `icc`, `cv`, `de`, `n_eff`, `p_disc`, `power`, `alpha`,
`alpha_adj`, `n_contrasts`, `holm`, `df` (C - 1), the t quantiles
`t_alpha` and `t_power` the MDD uses, and the normal quantiles `z_alpha`
and `z_power` beside them, then `mdd_formula` (the closed form), `floor`
(the width of the report's bound when no item is discordant), `p_none`
(the chance of that), `expected_discordant` (n_items x p_disc),
`zero_floor`, `set_by` and `note` (`""` when there is nothing to say).
`hr_n_needed()` returns an object of class `hr_n_needed` with `n_eff`,
`n_items` (n_eff x DE) and `n_clusters` (n_items / m, `NA` when `m` is
not given), unrounded, beside the same design values, `df` (n_items /
m - 1), the quantiles, and `n_formula`, `n_floor` (the items at which
the bound for no discordant item is within `delta`), `n_none` (the items
at which the chance of no discordant item is 1 - `power`),
`expected_discordant`, `zero_floor`, `set_by` and `note`.
[`print()`](https://rdrr.io/r/base/print.html) rounds them up: with `m`
given it rounds the clusters up first and prints that many clusters of m
as the items, so n_items 837.8 at m = 6 prints as 840 items in 140
clusters.

## Details

p_disc is the share of items on which the two arms disagree, so p_disc /
n_eff is the variance of the mean paired difference. Items in one
cluster are not independent, so the effective number of items is n_eff =
n_items / DE with the design effect DE = 1 + (m - 1) x ICC_D where m is
the mean cluster size and ICC_D the intra-cluster correlation of the
paired item difference, not of raw accuracy. With unequal cluster sizes
of coefficient of variation `cv`, m is replaced by (cv^2 + 1) x m.
`hr_mdd()` solves for Delta:

Delta = (t\_(C - 1, 1 - alpha') + t\_(C - 1, power)) x sqrt(p_disc /
n_eff).

C is `n_clusters`, or n_items / m when only `m` is given, or n_items
when the items are independent; it must be above 1. `hr_n_needed()`
finds the number of items whose C = n_items / m satisfies the formula,
by root finding, since the quantiles depend on it.

With `holm = TRUE` and more than one contrast, alpha' = alpha /
n_contrasts, the level Holm's procedure tests its first contrast at: the
worst case, since later steps test at larger levels. With
`holm = FALSE`, alpha' = alpha.

The closed form is a first estimate. Plan a study's power by simulation
from a pilot fitted on the dev split. Set against the report's
cluster-robust t bound (`dev/sim-power.R`, 2000 replicates, seed 1), the
MDD at 80% power was 0.16 and 0.17 points below the simulated one at 80
equal clusters (one and nine contrasts; simulated power at the formula's
MDD 78.55% and 78.30%) and 0.25 points above it at 40 unequal clusters
(81.60%). Normal quantiles in place of the t quantiles were 0.26 and
0.41 points below at 80 clusters (77.20% and 76.05%) and 0.04 points
below at 40 (79.85%).

## When the arms mostly agree

The closed form takes the mean paired difference as normal. That does
not hold when few items are expected to disagree, and it knows nothing
of the rule
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
applies when no item disagrees: the standard error is then 0, and the
bound is Tango's score interval on the items, with a lower end of about
`-z^2 / (n + z^2)` whatever `p_disc` is. A margin inside that bound
fails every time no item disagrees. So with `zero_floor = TRUE`, the
default, when the chance of no discordant item, (1 - p_disc)^n_eff, is
above 1 - `power`, the MDD is at least the width of that bound (`floor`
in the result), and `hr_n_needed()` asks for enough items that either
the bound is within `delta` or the chance of no discordant item is at
most 1 - `power`. `set_by` says which bound set the result (`"formula"`
or `"floor"`), `mdd_formula` and `n_formula` keep the closed form, and
`note` says when fewer than 5 discordant items are expected, where the
closed form is not reliable. `zero_floor = FALSE` gives the closed form
alone, as before.

## References

Cameron, A. C. and Miller, D. L. (2015). A practitioner's guide to
cluster-robust inference. *Journal of Human Resources*, 50(2), 317-372.
[doi:10.3368/jhr.50.2.317](https://doi.org/10.3368/jhr.50.2.317)

Holm, S. (1979). A simple sequentially rejective multiple test
procedure. *Scandinavian Journal of Statistics*, 6(2), 65-70.
<https://www.jstor.org/stable/4615733>

Tango, T. (1998). Equivalence test and confidence interval for the
difference in proportions for the paired-sample design. *Statistics in
Medicine*, 17(8), 891-908.
[doi:10.1002/(SICI)1097-0258(19980430)17:8\<891::AID-SIM780\>3.0.CO;2-B](https://doi.org/10.1002/%28SICI%291097-0258%2819980430%2917%3A8%3C891%3A%3AAID-SIM780%3E3.0.CO%3B2-B)

## See also

[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Planning the size"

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
# 480 scored questions in 80 documents, ICC of the paired difference 0.2,
# the arms disagreeing on 20% of items.
hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2)
#> <hr_mdd> 8.2 points at 80% power, one-sided alpha 0.025
#>   480 items in 80 clusters (m = 6, 6 after cv 0), ICC_D 0.2: DE 2, n_eff 240
#>   p_disc 0.2

# The same design after Holm over nine confirmatory contrasts.
hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2, n_contrasts = 9)
#> <hr_mdd> 10.7 points at 80% power, one-sided alpha 0.002778 (0.025 / 9 contrasts, Holm worst case)
#>   480 items in 80 clusters (m = 6, 6 after cv 0), ICC_D 0.2: DE 2, n_eff 240
#>   p_disc 0.2

# Items and documents needed for an 8-point margin under that Holm family.
hr_n_needed(0.08, m = 6, icc = 0.2, p_disc = 0.2, n_contrasts = 9)
#> <hr_n_needed> 8.0 points at 80% power, one-sided alpha 0.002778 (0.025 / 9 contrasts, Holm worst case)
#>   n_eff 419 effective items; DE 2, so 840 items in 140 clusters of 6
```
