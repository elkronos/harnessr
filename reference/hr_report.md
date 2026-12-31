# Report a benchmark with intervals

Turns the scored rows of an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
into accuracy with intervals that respect clustering, paired differences
between arms, stability across runs, pass^k, cost, the cost-accuracy
frontier, failure counts and variance components. Only rows with
`reportable = TRUE` are used, so the dev split never enters a report,
and items with no label are left out. Rows scored by a judge that failed
admission (see
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md))
are triage: they are left out with a note, and a benchmark with no other
rows stops with an error of class `hr_bench_triage`. A confirmatory or
registered report stops with that class when its only non-reportable
rows are triage rows; dev rows are reported first.

## Usage

``` r
hr_report(
  bench,
  contrasts = NULL,
  B = 2000,
  conf = 0.95,
  k = c(1, 3, 5),
  seed = 1,
  method = c("auto", "bootstrap", "cluster_t", "bayes", "exact"),
  confirmatory = FALSE,
  registration = NULL,
  auto_bootstrap_at = c(items = 300, clusters = 30),
  min_runs = 5L,
  budget_stops = c("withhold", "drop_items", "count_wrong"),
  registered_items = c("require", "note")
)

# S3 method for class 'hr_bench_report'
print(x, digits = 3, ...)

# S3 method for class 'hr_bench_report'
as_json(x, pretty = TRUE, ...)
```

## Arguments

- bench:

  An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result, or a data frame with at least the columns `cluster`, `item`,
  `arm`, `run` and `correct`. Optional columns (`reportable`, `outcome`,
  `failure_kind`, `usd`, `usd_provenance`, `tokens_in`, `tokens_out`)
  are used when present. Every arm must have every run on every item,
  and an item is scored on every run or on none.

- contrasts:

  Pairs of arms to compare: a two-column character matrix of arm names,
  each row giving first minus second. `NULL` compares every pair, in
  benchmark order.

- B:

  Number of cluster bootstrap resamples, at least 100.

- conf:

  Confidence level of every interval.

- k:

  The values of k for pass^k.

- seed:

  Seed of the private random stream the resamples are drawn from; the
  caller's random state is left as it was.

- method:

  `"auto"`, `"bootstrap"`, `"cluster_t"`, `"bayes"` or `"exact"`, as
  above.

- confirmatory:

  `TRUE` for a confirmatory report, which raises the default `B` to 5000
  and refuses dev-split rows. Left unset, it is `TRUE` when
  `registration` holds a confirmatory contrast.

- registration:

  An
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  result for the reference this benchmark scored, or `NULL`.

- auto_bootstrap_at:

  Under `method = "auto"`, the size at which the report switches from
  the cluster-robust t interval to the studentised cluster bootstrap:
  `c(items = , clusters = )`, both reached. Default
  `c(items = 300, clusters = 30)`. The coverage simulation of
  `dev/sim-coverage.R` measured each method at two designs only, 386
  items in 40 clusters and 50 items in 10 (2000 replicates each; see
  "Intervals"), and found each covers at the design it is used for. The
  cut-point itself is untested: no design near 300 items or 30 clusters
  was run, so nothing measures where the switch belongs. The notes about
  intervals that can undercover use the same two numbers.

- min_runs:

  The fewest runs for which the report gives intervals; below it the
  report is descriptive only. A whole number, 2 or more; default 5,
  untested: no simulation backs that number.

- budget_stops:

  What the registered non-inferiority test does when a reportable run of
  an arm the registration names ended in a budget stop: `"withhold"`
  (the default, the test is not run), `"drop_items"` (it runs on the
  items none of those arms was stopped on, and only when the stops look
  like the budget running out) or `"count_wrong"` (the stops count as
  wrong, as elsewhere in the report). See "Budget stops". Without a
  registration, or without such a stop, it changes nothing.

- registered_items:

  What a report with a registration does when the table does not hold
  the items the registration was made for: `"require"` (the default)
  refuses it with `hr_registration_mismatch`, `"note"` reports it and
  says so in a note. See "Registered items". Without a registration it
  changes nothing.

- x:

  An `hr_bench_report`.

- digits:

  Digits to print.

- ...:

  Ignored by [`print()`](https://rdrr.io/r/base/print.html); passed on
  by
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md).

- pretty:

  `TRUE` to indent the JSON.

## Value

An object of class `hr_bench_report`, a list with

- `method`, `method_reason`, `descriptive`:

  The interval method used for accuracy, why it was chosen, and whether
  the report is descriptive only.

- `n_items`, `n_clusters`, `runs`, `arms`, `conf`, `B`, `seed`,
  `confirmatory`:

  The design and settings.

- `accuracy`:

  Per arm: `estimate`, `lower`, `upper`, `method`
  (`"studentised_cluster_bootstrap"`, `"logit_cluster_robust_t"`,
  `"korn_graubard_clopper_pearson"`, `"beta_binomial_bayes"` or
  `"descriptive"`), and the rank interval `rank_lower`, `rank_upper`.

- `bayes`:

  Per arm, in the Bayesian regime: posterior mean and median of mu and
  posterior mean of rho.

- `contrasts`:

  Per contrast: `arm1`, `arm2`, `estimate` (arm1 minus arm2), `lower`,
  `upper`, `method` (`"cluster_robust_t"`, or `"tango_items"` when the
  cluster variance is 0).

- `simultaneous`:

  Every pairwise difference with simultaneous `lower` and `upper`
  bounds, `method` (`"max_t_cluster_robust"`, or `"tango_items"` when
  the cluster variance is 0) and the max-t `critical` value (`NA` on
  `"tango_items"` rows, which do not use it).

- `stability`:

  Per arm: `flip_rate`, `tara`, `run_sd`.

- `pass_k`:

  Per arm and k: `pass_k` with `lower` and `upper`. Where every cluster
  gives the same value, the bounds are Korn and Graubard's, and a note
  names the arms and k.

- `cost`:

  Per arm: `usd_per_item`, `usd_per_correct`, `tokens_per_item`,
  `tokens_per_correct`, each with `_lower` and `_upper`,
  `usd_estimated_share`, `estimated_flag`, and where the prices came
  from: `priced` (every run's models have a price), `as_of` (the oldest
  month among those prices) and `certain` (every model's registry entry
  is a fact, not a guess), from the columns of the same names in an
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result, `NA` for a table without them. When some cluster resamples
  have nothing correct, their cost per correct item has no limit: they
  count as above any cost, so the upper bound can be `Inf`, and a note
  says so.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes an infinite cost per correct item, or bound of one, as the
  string `"Inf"`, and one that was not computed as `null`.

- `frontier`:

  Per arm: `usd_per_item`, `accuracy`, `on_frontier`, `frontier_share`.

- `failures`:

  Per `arm`: the counts `wrong`, `parse_failure`, `refusal`,
  `not_in_document`, `budget_stop` and `error`, then `accuracy`,
  `accuracy_without_parse_refusal` and `runs_dropped`.

- `variance`:

  `within`, `between`, `within_share` overall and per arm (`by_arm`),
  corrected for the number of runs, `recommend_runs`, and `uncorrected`,
  the same three overall without the correction.

- `ni`:

  With a registration, per registered contrast: `new`, `reference`,
  `label`, `margin`, `estimate`, the one-sided `lower` bound at the
  one-sided `level` it was tested at, `accuracy_holds`, `cost_test`,
  `cost_diff`, `cost_upper`, `cost_holds`, `verdict`, `mdd_design`,
  `mdd_achieved`, and Tango's `tango_lower` and `tango_upper` with
  `tango_agrees` (whether it reaches the same accuracy conclusion), the
  effective number of pairs `n_eff` it rests on, and `p_value`, the
  smallest one-sided level at which the contrast passes, found by
  bisection. The search stops at 1e-6, and for a contrast with
  `cost_test = TRUE` at 1 / (B + 1), the smallest level the B bootstrap
  resamples of the cost bound resolve (1 / 2001, about 5.0e-4, at B =
  2000); a value at that floor means at most the floor. `NULL` without
  one. With budget stops, see `budget_stops`.

- `budget_stops`:

  `NULL` when no reportable run ended in a budget stop. Otherwise a
  list: `runs` and `items`, the number of such runs and of items with at
  least one, over every arm; `handling`, the `budget_stops` argument;
  `ni_items`, the number of items the registered test ran on (0 when it
  was not run, `NA` without a registration); `registered_runs` and
  `registered_items`, the same counts as `runs` and `items` over the
  arms the registration names (`NA` without one); and `ran_out`, under
  `"drop_items"` whether those stops look like the budget running out
  (`NA` otherwise, and in a descriptive report).

- `registration`:

  The registration's hash, time and reference hash, or `NULL`.

- `notes`:

  Remarks on the report, among them the number of runs graded by a judge
  on the arm's own model when the benchmark's `self_judged` column has
  any (see
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)).

## Details

**Accuracy.** For each arm, the mean correctness over runs within each
item, then the mean over items.

**Intervals.** With `method = "auto"` the size of the benchmark chooses
between the first two methods below. Both rest on the cluster sums of
item accuracy: accuracy is the ratio estimator r = sum_c S_c / sum_c
n_c, with S_c the summed item accuracy and n_c the items of cluster c,
and its cluster-robust (linearised) variance is V = C / (C - 1) \* sum_c
(S_c - r n_c)^2 / N^2, with the small-sample factor C / (C - 1) for C
clusters and N items.

- At least 300 items and at least 30 clusters (`method = "bootstrap"`):
  a studentised (bootstrap-t) cluster bootstrap. Each of the `B`
  resamples draws whole clusters with replacement, with all their items,
  runs and arms, and gives t\* = (r\* - r) / se\*, with se\* the
  linearised standard error of the resample. The interval is \[r - q_hi
  se, r - q_lo se\], with q_lo and q_hi the (1 - conf) / 2 and (1 +
  conf) / 2 quantiles of t\* and se = sqrt(V), cut to \[0, 1\].
  Studentising corrects the skew of a proportion near a bound, where the
  BCa interval this replaces undercovered (93.5% at a true accuracy of
  0.75 in the coverage simulation of `dev/sim-coverage.R`, 386 items in
  40 clusters); the studentised interval covered 95.5% and 95.0% there.

- Below either threshold (`method = "cluster_t"`): a cluster-robust t
  interval on the logit scale, logit(r) plus and minus t\_(C - 1, (1 +
  conf) / 2) x sqrt(V) / (r (1 - r)), mapped back to (0, 1) (the delta
  method on the logit scale; t quantiles with C - 1 degrees of freedom
  for few clusters). In the coverage simulation (50 items in 10
  clusters, 2000 replicates) it covered 95.7% and 95.8%, and 95.2% and
  95.8% over 6000 further replicates: slightly conservative, as a t
  interval is when cluster means are bounded.

- Where those intervals are not defined, because accuracy is 0 or 1 or
  every cluster has the same accuracy (V = 0), the arm gets the
  Korn-Graubard interval below, one-sided from the bound at 0 or 1 at
  level `conf`, and its method column and a note say so.

- `method = "exact"` selects instead a Clopper-Pearson interval on the
  effective number of items computed from cluster totals of item
  accuracy, with the Korn-Graubard degrees-of-freedom adjustment. Items,
  not runs, are the trials, since runs of one item mostly agree. It is
  conservative: 98.4% to 98.8% coverage in the small simulated design.

- `method = "bayes"` selects a Bayesian beta-binomial model with a
  cluster random effect. Cluster c has m_c scored runs over its items,
  x_c of them correct. Its accuracy is Beta with mean mu and
  intra-cluster correlation rho, so alpha = mu (1 - rho) / rho and beta
  = (1 - mu) (1 - rho) / rho, and its runs are binomial given it. The
  priors on mu and rho are flat (uniform on 0 to 1), the posterior is
  computed on a grid, and the interval is the equal-tailed credible
  interval of mu, one-sided from the bound when accuracy is 0 or 1. It
  is not the default: in the small simulated design it covered 96.5% to
  96.6% and its misses fell mostly below the truth (2.9% to 3.2% below,
  0.2% to 0.5% above). The prior on rho drives this: the flat prior
  keeps much of its mass on strong clustering (posterior mean of rho
  0.23), which widens the interval and spreads mu toward 0.5. In a check
  of 600 replicates, a Beta(1, 10) prior on rho balanced the misses but
  undercovered (91.7% to 92.0%), and a prior uniform on log((1 - rho) /
  rho) covered 94.5% to 94.8% with misses still lopsided (3.2% to 3.5%
  below, 2.0% above); counting items instead of runs as trials made it
  more conservative (98.0% to 98.2% over 2000 replicates) and left its
  misses lopsided. A prior chosen to hit 95% in one design would not
  carry to others, so the model is kept as it was, as an option, and a
  note gives its calibration when it is used. Here mu is the mean of
  cluster accuracies, each cluster weighted alike, while the estimate
  printed beside it weights clusters by their items.

No interval treats items or runs as independent trials (the Wald
interval on n items). `method = "bootstrap"` or `"cluster_t"` forces
that method at any size, with a note when the bootstrap is used below
the thresholds, where it is unstable.

**Paired differences.** For each contrast, accuracy of the first arm
minus the second, item by item, so each difference is paired. The mean
paired difference is the ratio estimator of the cluster sums of item
differences, and its interval is the cluster-robust t interval d plus
and minus t\_(C - 1, (1 + conf) / 2) x sqrt(V_d), with V_d the
linearised variance above applied to the differences, whatever the
method for accuracy, cut to \[-1, 1\] as the accuracy intervals are cut
to \[0, 1\] (with few clusters the t quantile can reach past either
end). It covered 94.7% (40 clusters) and 95.7% (10 clusters) in the
coverage simulation, where the BCa cluster bootstrap it replaces covered
92.9% and 89.2%. If every cluster gives the same mean difference per
item, V_d is 0 and the t interval is not defined. A zero cluster
variance comes from the items and does not show that the difference is
known. The interval then takes items as the sampling units instead of
clusters: Tango's score interval for paired proportions with the
discordant shares q10 and q01 described under non-inferiority below, on
n_eff = I x (z\_(1 - a) / t\_(C - 1, 1 - a))^2 pairs for one-sided level
a = (1 - conf) / 2, the I items scaled for the C - 1 degrees of freedom
as Korn and Graubard's effective size is. Its `method` is
`"tango_items"`, and a note says so.

**Rankings.** The report lists arms in benchmark order and does not rank
them by point estimate. Simultaneous intervals over all pairwise
differences use the single-step max-t method on the same cluster-robust
t statistics: the critical value is the `conf` quantile of the largest
absolute value of a multivariate t with C - 1 degrees of freedom and the
correlation matrix of the linearised covariance of the differences, from
100000 draws of the private random stream. With one pair it is the t
quantile of the paired interval. A pair whose V_d is 0 gets the Tango
interval above at the Bonferroni level a = (1 - conf) / (2 x number of
pairs), and the max-t critical value over the other pairs is then taken
at 1 - (1 - conf) x (pairs with V_d \> 0) / (number of pairs), so the
error rates of the two parts add up to at most 1 - conf over the whole
family. With 3 pairs of which 1 has V_d = 0 and conf = 0.95, the max-t
part runs at 1 - 0.05 x 2 / 3, about 0.967. These intervals are cut to
\[-1, 1\] too. Rank intervals are the `(1 - conf) / 2` and
`(1 + conf) / 2` quantiles of each arm's rank over the cluster bootstrap
resamples (rank 1 is the most accurate).

**Stability**: the flip rate is the share of items whose correctness
differs across runs; TARa is the share of items whose scored output
(`outcome`, or the failure kind when there is none) is the same on every
run; the run-level SD is the standard deviation over runs of each run's
accuracy.

**Reliability**: pass^k, the chance that k runs drawn without
replacement from an item's runs are all correct, estimated without bias
as the mean over items of choose(c_i, k) / choose(R, k), with c_i the
item's correct runs out of R. Values of `k` above the number of runs are
left out. An item must be scored on every run or on none, so R is the
same for every item. Its interval is the BCa cluster bootstrap one.
Where every cluster gives the same value (always 0 or 1, say) every
resample is the same and that interval has no width, so the interval is
Korn and Graubard's, one-sided from 0 or 1 at those bounds, as for
accuracy.

**Cost**: dollars and tokens (in plus out) per item, the mean over runs
and then items, and per correct item, the total over runs divided by the
correct runs. An arm whose dollars rest on estimated token counts for
more than 5% of its spend is flagged.

**Frontier**: the Pareto set on dollars per item and accuracy, and for
each arm the share of bootstrap resamples in which it is on the
frontier. The share is harnessr's own addition.

**Failures**: counts by failure kind. Every failure counts as wrong in
the accuracy above; a sensitivity line gives accuracy with parse
failures and refusals left out instead.

**Variance components**, on the probability scale, corrected for the
number of runs. With p_ia the accuracy of item i under arm a over R runs
and I items, the within-item run variance is R / (R - 1) times the mean
of p_ia (1 - p_ia) over items, and the between-item variance is I /
(I - 1) times the variance of p_ia over items, less the within variance
/ R, and not below 0. Both are averaged over arms. Without the
correction the within part is too small by the factor (R - 1) / R and
the between part holds a share of the run noise, so the within share is
understated most at few runs. With one run the within variance and the
share are `NA`. Above a within share of 10%, the report recommends runs
= 10. `uncorrected` holds the plain moments, the mean of p_ia (1 - p_ia)
and the variance of p_ia over items, which were reported before.

**Non-inferiority.** With a `registration` from
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
each registered contrast is tested. The verdict holds only if (1) the
one-sided lower bound of the accuracy difference (new minus reference)
is above -margin and (2), when the contrast has `cost_test = TRUE`, the
one-sided upper bound of the paired difference in dollars per item is
below 0. The accuracy bound is the cluster-robust t bound of the paired
differences above, taken one-sided: d - t\_(C - 1, 1 - level) x
sqrt(V_d), or, when V_d is 0, the lower end of the Tango interval with
items as pairs above at one-sided `level`. At a one-sided level of 0.025
that is the 97.5% bound, the lower end of the 95% contrast interval, so
the verdict and the printed interval agree. The cost bound is the BCa
cluster bootstrap of the cost intervals. Each contrast's p-value is the
smallest one-sided level at which both conditions hold (an
intersection-union test, so each condition runs at that full level). The
confirmatory contrasts are tested with Holm's step-down procedure at the
registration's alpha: in order of their p-values, the j-th of k is
tested at alpha / (k - j + 1), and the first that fails stops the
procedure. Exploratory contrasts are tested at alpha alone. Beside every
verdict the report gives the design MDD the contrast was registered
against and the achieved MDD, (t\_(C - 1, 1 - alpha') + t\_(C - 1,
power)) x SE, with SE = sqrt(V_d) the linearised standard error of the
paired difference (the
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
formula with p_disc / n_eff taken from the data) and alpha' = alpha /
(number of confirmatory contrasts), or alpha for an exploratory one. The
achieved MDD is `NA` when V_d is 0, since the data then give no variance
to base it on. A verdict that passed its registered test is shown as
passed even when the achieved MDD exceeds the margin; a note says so. As
a cross-check, Tango's score interval for paired proportions is computed
on effective counts. The discordant shares are the means over items of
the chance that a run of the new arm is right and a run of the reference
wrong (q10), and the reverse (q01). The effective number of pairs is
(q10 + q01 - estimate^2) / SE^2, the size of a simple paired sample with
the linearised variance V_d (the effective size of the Korn-Graubard
interval, applied to the paired difference), at most the number of items
(runs of one item mostly agree, so they are not independent pairs); the
counts are q10 and q01 times it. Tango's interval is reported at the
level the contrast was tested at, beside whether it reaches the same
accuracy conclusion, and is not used in the verdict.

**Budget stops.** A run the governor stopped has
`failure_kind = "budget_stop"` and counts as wrong (see
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)).
For one arm's accuracy that errs on the safe side. For a difference
between two arms it does not: an item stopped for both arms has a paired
difference of exactly 0 whatever the arms would have answered, which
pulls the difference and its bound toward 0 and can turn a failed
non-inferiority test into a pass, and an item stopped for one arm alone
counts against that arm only. A report with any such run says so in a
note and in `budget_stops`, and `budget_stops` (the argument) sets what
the registered test does with them:

- `"withhold"` (the default) does not run the registered test: every
  tested column of `ni`, `estimate` and `cost_diff` included, is `NA`,
  and the verdict prints as "not tested".

- `"drop_items"` runs it on the items on which no run of a registered
  arm was stopped, in the clusters that still have such an item, with
  cluster resamples of their own drawn from `seed`. That is a test on
  the complete items, fair only when what stopped an item is unrelated
  to how the arms differ on it, so it runs only when the stops look like
  the budget running out: the stopped items are the last ones in `bench`
  (the order
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  ran them in), and at most the first of them has runs that were not
  stopped. A stop can also follow the item or the arm (a request over
  the output limit, a model that is not allowed or has no price, a
  reader's own cap on a long document); leaving those items out favours
  the arm that was stopped, so with any other pattern the test is
  withheld as under `"withhold"` and a note says the stops depend on the
  item or the arm. The pattern cannot prove the cause: even when it
  holds, the result stands for every item only if the order of the items
  is unrelated to how the arms differ, and the design MDD shown is still
  the one registered for every item. With fewer than two clusters left
  the test is not run.

- `"count_wrong"` runs it on every item with the stops counted as wrong,
  as the rest of the report does, and a note says the verdict may be the
  stops' doing.

Only stops on an arm the registration names count here: stops on another
arm leave the registered test as it is, on every item. A descriptive
report (fewer than `min_runs` runs, or one cluster) tests nothing; with
such stops its `ni` table also leaves `estimate` and `cost_diff` `NA`
unless `budget_stops` is `"count_wrong"`.

Accuracy, the contrasts, cost and every other table count a stop as
wrong under all three. The best remedy is to run the benchmark again
with a governor sized for it.

A registration, or `confirmatory = TRUE`, makes the report evidence: a
`bench` with any row outside the test and final splits (dev, exploratory
or calibration) or marked not reportable is then refused with an error
of class `hr_dev_not_evidence`. The `bench` must carry the hash of the
reference the registration names, as an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
result does (error class `hr_registration_mismatch`), and a registration
changed after it was made is refused (class `hr_registration_changed`).
A registration read back with
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
has `origin = "file"` and is checked by the SHA-256 of its stored form,
its `record_sha256`.

**Registered items.** A registration fixes the margin before the results
are seen, and that holds only if the items are fixed too: a table cut
down to chosen items after scoring can pass a margin the whole benchmark
fails. So with a registration from
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
the report checks two things.

- An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result keeps one trace for every run, and each names its item. Every
  item those traces name must still have rows in `bench`. Leaving out an
  arm keeps every item and is allowed. So is leaving out the rows of a
  split that is not evidence: a benchmark run on
  `split = c("dev", "test")` is reported from its test rows, and the
  items of the dev split are not counted as removed. This rests on the
  split each trace records; a trace that records none (a benchmark saved
  by an older version) is counted whatever its split was.

- The report must score at least as many items as the registered design,
  the `n_items` of the
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  given to
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md):
  the design MDD the margin was checked against assumes that many. A
  benchmark run on only part of the registered splits, or with
  unlabelled items left out, can fall short.

Under `registered_items = "require"`, the default, a table that fails
either check is refused with an error of class
`hr_registration_mismatch`. Under `"note"` the report is made and a note
gives the counts and says the verdicts are not the registered test.

The checks have limits. A table with no traces (a plain data frame given
a reference hash, or a benchmark whose `traces` attribute was removed)
has no record of the items it ran, so only the count is checked. A
registration does not record which items it was made for, so a table
with enough items, none of them known to be missing, passes. The post
hoc registration
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
makes has no design and is not checked.

Below 5 runs (`min_runs`) the report is descriptive only: point
estimates without intervals, resamples or rank intervals. Cost and
pass^k intervals (BCa), rank intervals and the frontier share come from
the cluster bootstrap in both regimes; below the thresholds the report
says to read them as rough.

## References

Cameron, A. C. and Miller, D. L. (2015). A practitioner's guide to
cluster-robust inference. *Journal of Human Resources*, 50(2), 317-372.
[doi:10.3368/jhr.50.2.317](https://doi.org/10.3368/jhr.50.2.317)

Clopper, C. J. and Pearson, E. S. (1934). The use of confidence or
fiducial limits illustrated in the case of the binomial. *Biometrika*,
26(4), 404-413.
[doi:10.1093/biomet/26.4.404](https://doi.org/10.1093/biomet/26.4.404)

Efron, B. (1987). Better bootstrap confidence intervals. *Journal of the
American Statistical Association*, 82(397), 171-185.
[doi:10.1080/01621459.1987.10478410](https://doi.org/10.1080/01621459.1987.10478410)

Holm, S. (1979). A simple sequentially rejective multiple test
procedure. *Scandinavian Journal of Statistics*, 6(2), 65-70.
<https://www.jstor.org/stable/4615733>

Hothorn, T., Bretz, F. and Westfall, P. (2008). Simultaneous inference
in general parametric models. *Biometrical Journal*, 50(3), 346-363.
[doi:10.1002/bimj.200810425](https://doi.org/10.1002/bimj.200810425)

Tango, T. (1998). Equivalence test and confidence interval for the
difference in proportions for the paired-sample design. *Statistics in
Medicine*, 17(8), 891-908.
[doi:10.1002/(SICI)1097-0258(19980430)17:8\<891::AID-SIM780\>3.0.CO;2-B](https://doi.org/10.1002/%28SICI%291097-0258%2819980430%2917%3A8%3C891%3A%3AAID-SIM780%3E3.0.CO%3B2-B)

Ward, B. W. (2019). kg_nchs: A command for Korn-Graubard confidence
intervals and National Center for Health Statistics' Data Presentation
Standards for Proportions. *The Stata Journal*, 19(3), 510-522.
[doi:10.1177/1536867X19874221](https://doi.org/10.1177/1536867X19874221)

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md),
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Reading the report"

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
# 12 documents with 3 questions each, two arms, 5 runs.
set.seed(2)
grid <- expand.grid(run = 1:5, arm = c("short", "long"), item = 1:36,
                    stringsAsFactors = FALSE)
grid$cluster <- paste0("doc", (grid$item - 1) %/% 3 + 1)
grid$item <- paste0("q", grid$item)
grid$correct <- runif(nrow(grid)) < ifelse(grid$arm == "long", 0.8, 0.7)
grid$usd <- ifelse(grid$arm == "long", 0.004, 0.001)
rpt <- hr_report(grid, B = 500)
rpt
#> <hr_bench_report> 2 arm(s), 36 item(s) in 12 cluster(s), 5 run(s)
#> Intervals: cluster-robust t on the logit scale, C - 1 df at 95% (36 items in 12 clusters fall short of 300 items and 30 clusters).
#> 
#> Accuracy (arms in benchmark order, not ranked):
#>  arm   accuracy interval       rank_interval
#>  short 0.644    [0.585, 0.700] 2-2          
#>  long  0.811    [0.744, 0.864] 1-1          
#> 
#> Paired differences (first minus second):
#>  contrast     difference interval         simultaneous    
#>  short - long -0.167     [-0.256, -0.077] [-0.256, -0.077]
#> 
#> Stability across runs:
#>  arm   flip_rate TARa  run_sd
#>  short 0.889     0.111 0.053 
#>  long  0.667     0.333 0.089 
#> 
#> Reliability:
#>  arm   pass^1 pass^3 pass^5
#>  short 0.644  0.253  0.111 
#>  long  0.811  0.528  0.333 
#> 
#> Cost:
#>  arm   usd_per_item usd_per_correct interval             tokens_per_item
#>  short 0.001        0.001552        [0.0014, 0.001651]   -              
#>  long  0.004        0.004932        [0.004615, 0.005217] -              
#>  estimated on_frontier frontier_share
#>  -         yes         1.000         
#>  -         yes         1.000         
#> 
#> Failures (all counted wrong):
#>  arm   wrong without_parse_refusal
#>  short 64    0.644                
#>  long  34    0.811                
#> 
#> Variance on the probability scale: within-item runs 0.197, between items 0.000, within share 1.000.
#> Note: Run-to-run variance is 100% of the total, above 10%: use runs = 10. 
#> Note: Cost, pass^k, frontier share and rank intervals come from the cluster bootstrap, which can undercover below 300 items or 30 clusters; read them as rough. 
#> Note: The frontier share (how often an arm is on the cost-accuracy frontier over resamples) is an extension, not a published standard. 
rpt$accuracy
#>     arm  estimate     lower     upper                 method rank_lower
#> 1 short 0.6444444 0.5845116 0.7001668 logit_cluster_robust_t          2
#> 2  long 0.8111111 0.7444507 0.8635697 logit_cluster_robust_t          1
#>   rank_upper
#> 1          2
#> 2          1
```
