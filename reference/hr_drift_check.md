# Check an arm for drift against a frozen benchmark

Reruns `arm` live on the items of a frozen
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
and compares the live runs with the frozen ones item by item. The live
rerun is itself an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
of the arm, with the frozen benchmark's split and fresh draws, and is
returned in `$live`; you can report it with
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
or keep it as the next frozen sample.

## Usage

``` r
hr_drift_check(
  frozen,
  arm,
  runs = 5,
  alpha = 0.05,
  alert = NULL,
  client,
  reference,
  scorer = hr_scorer_exact(),
  governor = NULL,
  B = 2000,
  seed = NULL,
  method = c("cluster_t", "bca"),
  mcnemar_reference = c("f", "chisq")
)

# S3 method for class 'hr_drift_check'
print(x, digits = 3, ...)
```

## Arguments

- frozen:

  An `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  holding at least 5 runs of `arm`: the frozen sample. A benchmark saved
  with
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  and read back with
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  serves as well.

- arm:

  The
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  to rerun, the same arm (by hash) that the frozen benchmark ran.

- runs:

  The number of live runs, a whole number, at least 2, so that the live
  runs have replicate flips of their own. As many as the frozen runs
  compares like with like.

- alpha:

  The level of each test, in (0, 0.5): two-sided for (a), one-sided for
  (b).

- alert:

  The accuracy change that must not go unnoticed, a proportion in (0,
  1), or `NULL` for no alert.

- client:

  The client the live runs call; see
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).

- reference:

  The
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  the frozen benchmark scored.

- scorer:

  The scorer the frozen benchmark used; checked by name.

- governor:

  An
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  the live rerun is held to, or `NULL` to take the limits from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  (400 calls and 5 US dollars unless you changed them). The rerun sends
  the arm's requests for every item `runs` times, and a paid API bills
  them. Give a governor with room for all of them: a run that a limit
  stops counts as wrong, which looks like lost accuracy. The result's
  `notes` say how many live runs ended that way.

- B:

  The number of cluster resamples, at least 100. Used under
  `method = "bca"`.

- seed:

  The seed of the live runs' private random stream and of the resamples.
  `NULL` takes the frozen benchmark's seed plus 1, so an arm that
  samples makes fresh draws rather than replaying the frozen ones.

- method:

  How both tests are run. `"cluster_t"`, the default, uses
  cluster-robust t bounds on C - 1 degrees of freedom, which hold the
  level with few clusters. `"bca"` uses the BCa cluster bootstrap, the
  method of earlier versions, kept so that it can be compared.

- mcnemar_reference:

  The distribution the clustered McNemar statistic is referred to:
  `"f"`, the default, for F(1, K - 1), or `"chisq"` for chi-squared on 1
  degree of freedom, as in earlier versions.

- x:

  An `hr_drift_check`.

- digits:

  Digits to print.

- ...:

  Ignored.

## Value

An object of class `hr_drift_check`, a list with

- `arm`, `arm_hash`, `reference_hash`, `frozen_runs`, `live_runs`,
  `n_items`, `n_clusters`, `alpha`, `alert`, `B`, `seed`:

  What was compared and how.

- `items`:

  One row per labelled item: `cluster`, `item`, `frozen_accuracy` (p_i),
  `live_accuracy` (q_i), `change` (`"lost"` when most frozen runs were
  right and most live runs wrong, `"gained"` the reverse, `"worse"` or
  `"better"` for a smaller move, `"same"` when p_i = q_i),
  `frozen_outcome` and `live_outcome` (the most common scored output, or
  the failure kind in angle brackets), and `replicate_flip` (f_i),
  `live_flip` (h_i), `cross_flip` (g_i) and `excess` (e_i). `change`
  compares shares of runs only: on an item whose frozen or live runs
  disagree among themselves (`replicate_flip` or `live_flip` above 0), a
  move can be ordinary run-to-run variation, and only test (b) says
  whether the moves as a whole exceed it. An item that was stable before
  (`replicate_flip` 0) and moved is a real flip.

- `accuracy`:

  Test (a): `frozen`, `live`, `change`, `lower`, `upper`, `bca` (`NA`
  unless the bootstrap was used; `FALSE` when the percentile interval
  stood in), `p_value`, `detected`, and `method` (`"cluster_robust_t"`,
  `"bca"` or `"tango_items"`).

- `mcnemar`:

  The clustered McNemar test: `statistic`, `df`, `p_value`, `detected`,
  `agrees`, whether it reaches the same decision as test (a), and `df2`
  (K - 1 under the F reference, else `NA`).

- `instability`:

  Test (b): `replicate_flip`, `live_flip`, `cross_flip`, `excess`,
  `lower` (the one-sided bound), `bca`, `p_value`, `detected`, and
  `method` (`"cluster_robust_t"`, `"bca"` or `"items_t"`).

- `replicate_pairs`, `cross_pairs`:

  The flip rate over items of each pair of frozen runs, and of each
  frozen run with each live run.

- `drift`:

  `TRUE` when either test rejected, `NA` when neither test ran.

- `alert_crossed`:

  `TRUE` when the interval of test (a) lies wholly beyond the alert, a
  change at least that large; `NA` without `alert` or without an
  interval.

- `alert_not_ruled_out`:

  `TRUE` when the interval of test (a) reaches beyond the alert, so a
  change that large cannot be ruled out; `NA` as for `alert_crossed`.

- `live`:

  The live `hr_bench`.

- `notes`:

  Remarks on the result.

- `method`, `mcnemar_reference`:

  The arguments of those names.

## Details

`hr_drift_check()` runs two tests. You fix `alpha` and `alert` in the
call, before anything is rerun, so you cannot choose either after seeing
the result.

**(a) Accuracy change.** For item i, p_i is the share of the frozen runs
that were correct and q_i the share of the live runs. The change is
mean(q_i - p_i) over items, live minus frozen. Its two-sided interval at
level 1 - `alpha` is the cluster-robust t interval
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
gives a paired difference: the change plus and minus t on C - 1 degrees
of freedom times the linearised standard error from the C cluster sums
of q_i - p_i, so the frozen and live values of an item stay paired.
Accuracy changed when the interval excludes 0. With `method = "bca"` the
interval is a BCa cluster bootstrap instead: each of the `B` resamples
draws whole clusters with replacement. That was the only method before,
and with few clusters it rejects far more often than `alpha` when
nothing changed (about 1 time in 5 at 5 clusters of 10 items and `alpha`
0.05).

When every cluster gives the same mean change per item, the cluster
variance is 0 and neither interval is defined. That is a property of the
items, not evidence that the change is known, so the interval is then
Tango's score interval with items as pairs, the item count scaled for
C - 1 degrees of freedom, as in
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md);
`accuracy$method` is `"tango_items"` and a note says so.

The clustered McNemar test is reported on the same item accuracies. With
x_1k and x_2k the sums of p_i and q_i over the items of cluster k, n_k
its items, N the items and K the clusters, the estimates are P_j = sum_k
x_jk / N and

X^2 = (P_1 - P_2)^2 / (V_1 + V_2 - 2 V_12),

V_j = K / ((K - 1) N^2) sum_k (x_jk - n_k P_j)^2, V_12 = K / ((K - 1)
N^2) sum_k (x_1k - n_k P_1) (x_2k - n_k P_2),

referred to F(1, K - 1). X^2 is the square of the t statistic of test
(a), so under the default `method` it restates test (a) in its published
form; it is a separate check of the bootstrap under `method = "bca"`.
`mcnemar_reference = "chisq"` refers X^2 to chi-squared on 1 degree of
freedom, the large-sample form, which rejects too often with few
clusters. When the clusters show no spread but the accuracies differ,
the variance is not estimated and the statistic and its p-value are
`NA`. An unclustered McNemar test is not offered: it treats items from
one document as independent and overstates the evidence.

**(b) Excess instability.** A model that answers differently from run to
run flips items between any two runs, frozen or live. Test (b) therefore
compares the flips between frozen and live runs with the flips among
replicate runs. With R_f frozen runs of which k_i were correct on item
i, and R_l live runs of which m_i were,

f_i = 2 k_i (R_f - k_i) / (R_f (R_f - 1))

is the share of pairs of frozen runs that disagree on item i,

h_i = 2 m_i (R_l - m_i) / (R_l (R_l - 1))

the same share among the live runs, and

g_i = (k_i (R_l - m_i) + (R_f - k_i) m_i) / (R_f R_l)

the share of frozen-live pairs that disagree. With frozen accuracy p and
live accuracy q on the item, f_i, h_i and g_i estimate 2 p (1 - p), 2 q
(1 - q) and p (1 - q) + q (1 - p) without bias, so the item's excess

e_i = g_i - (f_i + h_i) / 2

estimates (p - q)^2. It is 0 in expectation when nothing changed and
above 0 for any move, in either direction and from any starting
accuracy, so it sees losses and gains that cancel in the accuracy change
and noisy items that turn deterministic. The live replicate flips h_i
enter beside the frozen ones because g_i - f_i alone estimates (q - p)
(1 - 2 p), which is 0 for an item at p = 0.5 whatever q is and below 0
when an item settles toward 0 or 1. The test is one-sided: instability
is in excess when the lower bound of mean(e_i) at one-sided level
`alpha` is above 0. The bound is the cluster-robust t bound on C - 1
degrees of freedom, or under `method = "bca"` the BCa bound from the
cluster resamples. When every cluster gives the same mean excess per
item, the bound takes the spread over items instead, with the t quantile
on C - 1 degrees of freedom (`instability$method` is `"items_t"`); when
every item has the same excess, not 0, test (b) is not judged. The flip
rate of every pair of frozen runs and of every frozen-live pair is
returned too, so the frozen replicate distribution can be read directly.

**P-values** of the t tests are read from the t distribution. Those of
the bootstrap tests are the smallest level at which the test rejects,
found by bisection over \[1 / (B + 1), 0.5\]; 1 when it does not reject
even at 0.5. The Tango interval's p-value is found the same way, down to
1e-6.

**Drift and alert.** `drift` is `TRUE` when either test rejects. Each
test runs at `alpha`, so the chance that `drift` is `TRUE` with no
change at all can reach 2 `alpha`; pass `alpha / 2` to hold it at
`alpha`. `alert`, when given, is the accuracy change, in points as a
proportion, that may not go unnoticed, and it is read two ways. The
alert is crossed (`alert_crossed`) when the whole interval of test (a)
lies beyond -`alert` or `alert`: a change at least that large is shown.
A change of `alert` is not ruled out (`alert_not_ruled_out`) when the
interval reaches beyond -`alert` or `alert`. A small or noisy frozen
sample often cannot rule it out even with no change at all; that shows
the sample is too weak to vouch for the arm, and does not show that the
arm moved. Size the sample with
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md).

**Refusals.** Fewer than 5 frozen runs of the arm (class
`hr_drift_few_runs`): with fewer, the replicate flips are too few pairs
to compare against. An arm whose hash is not the frozen arm's, a
reference or scorer other than the frozen benchmark's (class
`hr_drift_mismatch`): those would compare two configurations, which is
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)'s
job. A live run any of whose requests a cache or a recording answered
(class `hr_drift_not_live`): that is the frozen reply again, not the
model today. Turn cache reads off for the drift check.

Under `method = "bca"` the cluster bootstrap can undercover below 300
items or 30 clusters, and the result notes it. With one cluster there is
no spread between clusters to measure, and both tests are left `NA`.

## References

Efron, B. (1987). Better bootstrap confidence intervals. *Journal of the
American Statistical Association*, 82(397), 171-185.
[doi:10.1080/01621459.1987.10478410](https://doi.org/10.1080/01621459.1987.10478410)

Obuchowski, N. A. (1998). On the comparison of correlated proportions
for clustered data. *Statistics in Medicine*, 17(13), 1495-1507.
[doi:10.1002/(SICI)1097-0258(19980715)17:13\<1495::AID-SIM863\>3.0.CO;2-I](https://doi.org/10.1002/%28SICI%291097-0258%2819980715%2917%3A13%3C1495%3A%3AAID-SIM863%3E3.0.CO%3B2-I)

Tango, T. (1998). Equivalence test and confidence interval for the
difference in proportions for the paired-sample design. *Statistics in
Medicine*, 17(8), 891-908.
[doi:10.1002/(SICI)1097-0258(19980430)17:8\<891::AID-SIM780\>3.0.CO;2-B](https://doi.org/10.1002/%28SICI%291097-0258%2819980430%2917%3A8%3C891%3A%3AAID-SIM780%3E3.0.CO%3B2-B)

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Drift"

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
ref <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji",
               q5 = "Chile", q6 = "Laos"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva", "Santiago", "Vientiane"),
  cluster = c("a", "a", "b", "b", "c", "c"), split = "test")
capitals <- c(France = "Paris", Peru = "Lima", Chad = "N'Djamena", Fiji = "Suva",
              Chile = "Santiago", Laos = "Vientiane")
answer <- function(capitals) {
  hr_mock_client(function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  })
}
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
frozen <- hr_benchmark(ask, ref, runs = 5, client = answer(capitals))

# Months later the model gets two capitals wrong.
today <- capitals
today[c("Chad", "Laos")] <- c("Ndjamena", "Luang Prabang")
drift <- hr_drift_check(frozen, ask, client = answer(today), reference = ref,
                        alert = 0.1)
drift
#> <hr_drift_check> arm 'ask': 5 frozen run(s) vs 5 live, 6 item(s) in 3 cluster(s); alpha 0.05
#> (a) Accuracy: frozen 1.000, live 0.667, change -0.333 [-1.000, 0.384], p 0.184; changed: no
#>     Clustered McNemar: X^2 4.000, p 0.184; agrees: yes
#> (b) Flips: between frozen runs 0.000, between live runs 0.000, frozen vs live 0.333, excess 0.333 (one-sided lower -0.153), p 0.0918; in excess: no
#>     Frozen pairs flip 0.000 to 0.000; frozen-live pairs 0.333 to 0.333
#> Drift: no; alert at 0.100: not crossed, but cannot be ruled out
#> Items: lost 2, gained 0, worse 0, better 0, same 4 
#>  item cluster change frozen live  frozen_outcome live_outcome 
#>  q3   b       lost   1.000  0.000 n'djamena      ndjamena     
#>  q6   c       lost   1.000  0.000 vientiane      luang prabang
drift$items[drift$items$change != "same", ]
#>   cluster item frozen_accuracy live_accuracy change frozen_outcome
#> 3       b   q3               1             0   lost      n'djamena
#> 6       c   q6               1             0   lost      vientiane
#>    live_outcome replicate_flip live_flip cross_flip excess
#> 3      ndjamena              0         0          1      1
#> 6 luang prabang              0         0          1      1
```
