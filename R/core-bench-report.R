# core-bench-report.R: intervals, stability, reliability and cost for a
# benchmark.
#
# One rule runs through this file: items in the same cluster (the same
# document, the same task) are not independent, and runs of an arm on one
# item are not independent of each other either. So every interval resamples
# or models whole clusters, with all their items, runs and arms together, and
# the runs of an item are averaged before anything is compared. Runs are never
# resampled apart from their items: arms derived from shared draws keep them.

#' Report a benchmark with intervals
#'
#' Turns the scored rows of an [hr_benchmark()] into accuracy with intervals
#' that respect clustering, paired differences between arms, stability across
#' runs, pass^k, cost, the cost-accuracy frontier, failure counts and
#' variance components. Only rows with `reportable = TRUE` are used, so the
#' dev split never enters a report, and items with no label are left out.
#' Rows scored by a judge that failed admission (see [hr_scorer_judge()]) are
#' triage: they are left out with a note, and a benchmark with no other rows
#' stops with an error of class `hr_bench_triage`. A confirmatory or
#' registered report stops with that class when its only non-reportable rows
#' are triage rows; dev rows are reported first.
#'
#' **Accuracy.** For each arm, the mean correctness over runs within each
#' item, then the mean over items.
#'
#' **Intervals.** With `method = "auto"` the size of the benchmark chooses
#' between the first two methods below. Both rest on the cluster sums of item
#' accuracy: accuracy is the ratio estimator r = sum_c S_c / sum_c n_c, with
#' S_c the summed item
#' accuracy and n_c the items of cluster c, and its cluster-robust
#' (linearised) variance is V = C / (C - 1) * sum_c (S_c - r n_c)^2 / N^2,
#' with the small-sample factor C / (C - 1) for C clusters and N items.
#' * At least 300 items and at least 30 clusters (`method = "bootstrap"`): a
#'   studentised (bootstrap-t) cluster bootstrap. Each of the `B`
#'   resamples draws whole clusters with replacement, with all their items,
#'   runs and arms, and gives t* = (r* - r) / se*, with se* the linearised
#'   standard error of the resample. The interval is
#'   \[r - q_hi se, r - q_lo se\], with q_lo and q_hi the (1 - conf) / 2 and
#'   (1 + conf) / 2 quantiles of t* and se = sqrt(V), cut to \[0, 1\].
#'   Studentising corrects the skew of a proportion near a bound, where the
#'   BCa interval this replaces undercovered (93.5% at a true accuracy of
#'   0.75 in the coverage simulation of `dev/sim-coverage.R`, 386 items in 40
#'   clusters); the studentised interval covered 95.5% and 95.0% there.
#' * Below either threshold (`method = "cluster_t"`): a cluster-robust t
#'   interval on the logit scale, logit(r) plus and minus
#'   t_(C - 1, (1 + conf) / 2) x sqrt(V) / (r (1 - r)), mapped back to
#'   (0, 1) (the delta method on the logit scale; t quantiles with C - 1
#'   degrees of freedom for few clusters). In the coverage simulation (50 items in 10 clusters, 2000
#'   replicates) it covered 95.7% and 95.8%, and 95.2% and 95.8% over 6000
#'   further replicates: slightly conservative, as a t interval is when
#'   cluster means are bounded.
#' * Where those intervals are not defined, because accuracy is 0 or 1 or
#'   every cluster has the same accuracy (V = 0), the arm gets the
#'   Korn-Graubard interval below, one-sided from the bound at 0 or 1 at
#'   level `conf`, and its method column and a note say so.
#' * `method = "exact"` selects instead a Clopper-Pearson interval on the
#'   effective number of items computed from cluster totals of item
#'   accuracy, with the Korn-Graubard degrees-of-freedom adjustment.
#'   Items, not runs, are the trials, since runs of one item mostly agree.
#'   It is conservative: 98.4% to 98.8% coverage in the small simulated
#'   design.
#' * `method = "bayes"` selects a Bayesian beta-binomial model with a
#'   cluster random effect. Cluster c has m_c scored
#'   runs over its items, x_c of them correct. Its accuracy is Beta with
#'   mean mu and intra-cluster correlation rho, so
#'   alpha = mu (1 - rho) / rho and beta = (1 - mu) (1 - rho) / rho, and its
#'   runs are binomial given it. The priors on mu and rho are flat (uniform
#'   on 0 to 1), the posterior is computed on a grid, and the interval is
#'   the equal-tailed credible interval of mu, one-sided from the bound when
#'   accuracy is 0 or 1. It is not the default: in the small simulated design
#'   it covered 96.5% to 96.6% and its misses fell mostly below the truth
#'   (2.9% to 3.2% below, 0.2% to 0.5% above). The prior on rho drives
#'   this: the flat prior keeps much of its mass on strong clustering
#'   (posterior mean of rho 0.23), which widens the interval and spreads mu
#'   toward 0.5. In a check of 600 replicates, a Beta(1, 10) prior on rho
#'   balanced the misses but undercovered (91.7% to 92.0%), and a prior
#'   uniform on log((1 - rho) / rho) covered 94.5% to 94.8% with misses still
#'   lopsided (3.2% to 3.5% below, 2.0% above); counting items instead of
#'   runs as trials made it more conservative (98.0% to 98.2% over 2000
#'   replicates) and left its misses lopsided. A prior chosen to hit 95% in one design
#'   would not carry to others, so the model is kept as it was, as an
#'   option, and a note gives its calibration when it is used. Here mu
#'   is the mean of cluster accuracies, each cluster weighted alike, while
#'   the estimate printed beside it weights clusters by their items.
#'
#' No interval treats items or runs as independent trials (the Wald interval
#' on n items). `method = "bootstrap"` or `"cluster_t"` forces that method at
#' any size, with a note when the bootstrap is used below the thresholds,
#' where it is unstable.
#'
#' **Paired differences.** For each contrast, accuracy of the first arm minus
#' the second, item by item, so each difference is paired. The mean paired
#' difference is the ratio estimator of the cluster sums of item
#' differences, and its interval is the cluster-robust t interval
#' d plus and minus t_(C - 1, (1 + conf) / 2) x sqrt(V_d), with V_d the
#' linearised variance above applied to the differences, whatever the method
#' for accuracy, cut to \[-1, 1\] as the accuracy
#' intervals are cut to \[0, 1\] (with few clusters the t quantile can reach
#' past either end). It covered 94.7% (40 clusters) and
#' 95.7% (10 clusters) in the coverage simulation, where the BCa cluster
#' bootstrap it replaces covered 92.9% and 89.2%. If every cluster gives
#' the same mean difference per item, V_d is 0 and the t interval is not
#' defined. A zero cluster variance comes from the items and does not show
#' that the difference is known. The interval then takes items as the
#' sampling units instead of clusters: Tango's score interval for paired
#' proportions with the discordant shares q10 and q01 described under
#' non-inferiority below, on n_eff = I x (z_(1 - a) / t_(C - 1, 1 - a))^2
#' pairs for one-sided level a = (1 - conf) / 2, the I items scaled for the
#' C - 1 degrees of freedom as Korn and Graubard's effective size is. Its
#' `method` is `"tango_items"`, and a note says so.
#'
#' **Rankings.** The report lists arms in benchmark order and does not rank
#' them by point estimate. Simultaneous intervals over all pairwise
#' differences use the single-step max-t method on the same cluster-robust
#' t statistics: the critical value is the
#' `conf` quantile of the largest absolute value of a multivariate t with
#' C - 1 degrees of freedom and the correlation matrix of the linearised
#' covariance of the differences, from 100000 draws of the private random
#' stream. With one pair it is the t quantile of the paired interval. A
#' pair whose V_d is 0 gets the Tango interval above at the Bonferroni level
#' a = (1 - conf) / (2 x number of pairs), and the max-t critical value over
#' the other pairs is then taken at 1 - (1 - conf) x (pairs with V_d > 0) /
#' (number of pairs), so the error rates of the two parts add up to at most
#' 1 - conf over the whole family. With 3 pairs of which 1 has V_d = 0 and
#' conf = 0.95, the max-t part runs at 1 - 0.05 x 2 / 3, about 0.967. These
#' intervals are cut to \[-1, 1\] too.
#' Rank intervals are the `(1 - conf) / 2` and `(1 + conf) / 2` quantiles of
#' each arm's rank over the cluster bootstrap resamples (rank 1 is the most
#' accurate).
#'
#' **Stability**: the flip rate is the share of items
#' whose correctness differs across runs; TARa is the share of items whose
#' scored output (`outcome`, or the failure kind when there is none) is the
#' same on every run; the run-level SD is the standard deviation over runs
#' of each run's accuracy.
#'
#' **Reliability**: pass^k, the chance that k runs drawn
#' without replacement from an item's runs are all correct, estimated without
#' bias as the mean over items of choose(c_i, k) / choose(R, k), with c_i the
#' item's correct runs out of R. Values of `k` above the number of runs are
#' left out. An item must be scored on every run or on none, so R is the
#' same for every item. Its interval is the BCa cluster bootstrap one. Where
#' every cluster gives the same value (always 0 or 1, say) every resample is
#' the same and that interval has no width, so the interval is Korn and
#' Graubard's, one-sided from 0 or 1 at those bounds, as for accuracy.
#'
#' **Cost**: dollars and tokens (in plus out) per item,
#' the mean over runs and then items, and per correct item, the total over
#' runs divided by the correct runs. An arm whose dollars rest on estimated
#' token counts for more than 5% of its spend is flagged.
#'
#' **Frontier**: the Pareto set on dollars per item and accuracy, and for each
#' arm the share of bootstrap resamples in which it is on the frontier. The
#' share is harnessr's own addition.
#'
#' **Failures**: counts by failure kind. Every failure counts as wrong in the
#' accuracy above; a sensitivity line gives accuracy with parse failures and
#' refusals left out instead.
#'
#' **Variance components**, on the probability scale, corrected for the
#' number of runs. With p_ia the accuracy of item i under arm a over R runs
#' and I items, the within-item run variance is R / (R - 1) times the mean of
#' p_ia (1 - p_ia) over items, and the between-item variance is I / (I - 1)
#' times the variance of p_ia over items, less the within variance / R, and
#' not below 0. Both are averaged over arms. Without the correction the
#' within part is too small by the factor (R - 1) / R and the between part
#' holds a share of the run noise, so the within share is understated most
#' at few runs. With one run the within variance and the share are `NA`.
#' Above a within share of 10%, the report recommends runs = 10.
#' `uncorrected` holds the plain moments, the mean of p_ia (1 - p_ia) and the
#' variance of p_ia over items, which were reported before.
#'
#' **Non-inferiority.** With a `registration` from [hr_register_contrasts()],
#' each registered contrast is tested. The verdict holds only if (1) the
#' one-sided lower bound of the accuracy difference (new minus reference) is
#' above -margin and (2), when the contrast has `cost_test = TRUE`, the
#' one-sided upper bound of the paired difference in dollars per item is
#' below 0. The accuracy bound is the cluster-robust t bound of the paired
#' differences above, taken one-sided: d - t_(C - 1, 1 - level) x sqrt(V_d),
#' or, when V_d is 0, the lower end of the Tango interval with items as
#' pairs above at one-sided `level`. At a one-sided level of 0.025 that is
#' the 97.5% bound, the lower end of the 95% contrast interval, so the
#' verdict and the printed interval agree. The cost bound is the BCa cluster
#' bootstrap of the cost intervals. Each contrast's p-value is the smallest
#' one-sided level at which both conditions hold (an intersection-union
#' test, so each condition runs at that full level). The confirmatory
#' contrasts are tested with Holm's step-down procedure at the
#' registration's alpha: in order of their p-values, the j-th of k is tested
#' at alpha / (k - j + 1), and the first that fails stops the procedure.
#' Exploratory contrasts are tested at alpha alone. Beside every verdict the
#' report gives the design MDD the contrast was registered against and the
#' achieved MDD,
#' (t_(C - 1, 1 - alpha') + t_(C - 1, power)) x SE, with SE = sqrt(V_d) the
#' linearised standard error of the paired difference (the [hr_mdd()]
#' formula with p_disc / n_eff taken from the data) and
#' alpha' = alpha / (number of confirmatory contrasts), or alpha for an
#' exploratory one. The achieved MDD is `NA` when V_d is 0, since the data
#' then give no variance to base it on. A verdict that passed its registered test
#' is shown as passed even when the achieved MDD exceeds the margin; a note
#' says so. As a cross-check, Tango's score interval for paired
#' proportions is computed on effective counts. The discordant shares are
#' the means over items of the chance that a run of the new arm is right and
#' a run of the reference wrong (q10), and the reverse (q01). The effective
#' number of pairs is (q10 + q01 - estimate^2) / SE^2, the size of a simple
#' paired sample with the linearised variance V_d (the effective
#' size of the Korn-Graubard interval, applied to the paired difference), at most
#' the number of items (runs of one item mostly agree, so they are not
#' independent pairs); the counts are q10 and q01 times it. Tango's
#' interval is reported at the level the contrast was tested at, beside
#' whether it reaches the same accuracy conclusion, and is not used in the
#' verdict.
#'
#' **Budget stops.** A run the governor stopped has
#' `failure_kind = "budget_stop"` and counts as wrong (see [hr_benchmark()]).
#' For one arm's accuracy that errs on the safe side. For a difference between
#' two arms it does not: an item stopped for both arms has a paired
#' difference of exactly 0 whatever the arms would have answered, which pulls
#' the difference and its bound toward 0 and can turn a failed
#' non-inferiority test into a pass, and an item stopped for one arm alone
#' counts against that arm only. A report with any such run says so in a
#' note and in `budget_stops`, and `budget_stops` (the argument) sets what
#' the registered test does with them:
#' * `"withhold"` (the default) does not run the registered test: every
#'   tested column of `ni`, `estimate` and `cost_diff` included, is `NA`, and
#'   the verdict prints as "not tested".
#' * `"drop_items"` runs it on the items on which no run of a registered arm
#'   was stopped, in the clusters that still have such an item, with cluster
#'   resamples of their own drawn from `seed`. That is a test on the complete
#'   items, fair only when what stopped an item is unrelated to how the arms
#'   differ on it, so it runs only when the stops look like the budget
#'   running out: the stopped items are the last ones in `bench` (the order
#'   [hr_benchmark()] ran them in), and at most the first of them has runs
#'   that were not stopped. A stop can also follow the item or the arm (a
#'   request over the output limit, a model that is not allowed or has no
#'   price, a reader's own cap on a long document); leaving those items out
#'   favours the arm that was stopped, so with any other pattern the test is
#'   withheld as under `"withhold"` and a note says the stops depend on the
#'   item or the arm. The pattern cannot prove the cause: even when it holds,
#'   the result stands for every item only if the order of the items is
#'   unrelated to how the arms differ, and the design MDD shown is still the
#'   one registered for every item. With fewer than two clusters left the
#'   test is not run.
#' * `"count_wrong"` runs it on every item with the stops counted as wrong,
#'   as the rest of the report does, and a note says the verdict may be the
#'   stops' doing.
#'
#' Only stops on an arm the registration names count here: stops on another
#' arm leave the registered test as it is, on every item. A descriptive
#' report (fewer than `min_runs` runs, or one cluster) tests nothing; with
#' such stops its `ni` table also leaves `estimate` and `cost_diff` `NA`
#' unless `budget_stops` is `"count_wrong"`.
#'
#' Accuracy, the contrasts, cost and every other table count a stop as wrong
#' under all three. The best remedy is to run the benchmark again with a
#' governor sized for it.
#'
#' A registration, or `confirmatory = TRUE`, makes the report evidence: a
#' `bench` with any row outside the test and final splits (dev, exploratory
#' or calibration) or marked not reportable is then refused with an error of
#' class `hr_dev_not_evidence`. The `bench` must
#' carry the hash of the reference the registration names, as an
#' [hr_benchmark()] result does (error class `hr_registration_mismatch`),
#' and a registration changed after it was made is refused (class
#' `hr_registration_changed`). A registration read back with
#' [hr_store_get()] has `origin = "file"` and is checked by the SHA-256 of
#' its stored form, its `record_sha256`.
#'
#' **Registered items.** A registration fixes the margin before the results are seen, and that
#' holds only if the items are fixed too: a table cut down to chosen items
#' after scoring can pass a margin the whole benchmark fails. So with a
#' registration from [hr_register_contrasts()] the report checks two things.
#'
#' * An [hr_benchmark()] result keeps one trace for every run, and each
#'   names its item. Every item those traces name must still have rows in
#'   `bench`. Leaving out an arm keeps every item and is allowed. So is
#'   leaving out the rows of a split that is not evidence: a benchmark run
#'   on `split = c("dev", "test")` is reported from its test rows, and the
#'   items of the dev split are not counted as removed. This rests on the
#'   split each trace records; a trace that records none (a benchmark saved
#'   by an older version) is counted whatever its split was.
#' * The report must score at least as many items as the registered design,
#'   the `n_items` of the [hr_mdd()] given to [hr_register_contrasts()]:
#'   the design MDD the margin was checked against assumes that many. A
#'   benchmark run on only part of the registered splits, or with unlabelled
#'   items left out, can fall short.
#'
#' Under `registered_items = "require"`, the default, a table that fails
#' either check is refused with an error of class
#' `hr_registration_mismatch`. Under `"note"` the report is made and a note
#' gives the counts and says the verdicts are not the registered test.
#'
#' The checks have limits. A table with no traces (a plain data frame given
#' a reference hash, or a benchmark whose `traces` attribute was removed)
#' has no record of the items it ran, so only the count is checked. A
#' registration does not record which items it was made for, so a table
#' with enough items, none of them known to be missing, passes. The post
#' hoc registration [hr_effort_check()] makes has no design and is not
#' checked.
#'
#' Below 5 runs (`min_runs`) the report is descriptive only: point estimates without
#' intervals, resamples or rank intervals. Cost and pass^k intervals (BCa),
#' rank intervals and the frontier share come from the cluster bootstrap in
#' both regimes; below the thresholds the report says to read them as rough.
#'
#' @param bench An [hr_benchmark()] result, or a data frame with at least the
#'   columns `cluster`, `item`, `arm`, `run` and `correct`. Optional columns
#'   (`reportable`, `outcome`, `failure_kind`, `usd`, `usd_provenance`,
#'   `tokens_in`, `tokens_out`) are used when present. Every arm must have
#'   every run on every item, and an item is scored on every run or on none.
#' @param contrasts Pairs of arms to compare: a two-column character matrix
#'   of arm names, each row giving first minus second. `NULL` compares every
#'   pair, in benchmark order.
#' @param B Number of cluster bootstrap resamples, at least 100.
#' @param conf Confidence level of every interval.
#' @param k The values of k for pass^k.
#' @param seed Seed of the private random stream the resamples are drawn
#'   from; the caller's random state is left as it was.
#' @param method `"auto"`, `"bootstrap"`, `"cluster_t"`, `"bayes"` or
#'   `"exact"`, as above.
#' @param confirmatory `TRUE` for a confirmatory report, which raises the
#'   default `B` to 5000 and refuses dev-split rows. Left unset, it is `TRUE`
#'   when `registration` holds a confirmatory contrast.
#' @param registration An [hr_register_contrasts()] result for the reference
#'   this benchmark scored, or `NULL`.
#' @param auto_bootstrap_at Under `method = "auto"`, the size at which the
#'   report switches from the cluster-robust t interval to the studentised
#'   cluster bootstrap: `c(items = , clusters = )`, both reached. Default
#'   `c(items = 300, clusters = 30)`. The coverage simulation of
#'   `dev/sim-coverage.R` measured each method at two designs only, 386
#'   items in 40 clusters and 50 items in 10 (2000 replicates each; see
#'   "Intervals"), and found each covers at the design it is used for. The
#'   cut-point itself is untested: no design near 300 items or 30 clusters
#'   was run, so nothing measures where the switch belongs. The notes about
#'   intervals that can undercover use the same two numbers.
#' @param min_runs The fewest runs for which the report gives intervals;
#'   below it the report is descriptive only. A whole number, 2 or more;
#'   default 5, untested: no simulation backs that number.
#' @param budget_stops What the registered non-inferiority test does when
#'   a reportable run of an arm the registration names ended in a budget
#'   stop: `"withhold"` (the default, the test is not run), `"drop_items"`
#'   (it runs on the items none of those arms was stopped on, and only when
#'   the stops look like the budget running out) or `"count_wrong"` (the
#'   stops count as wrong, as elsewhere in the report). See "Budget stops".
#'   Without a registration, or without such a stop, it changes nothing.
#' @param registered_items What a report with a registration does when the
#'   table does not hold the items the registration was made for:
#'   `"require"` (the default) refuses it with `hr_registration_mismatch`,
#'   `"note"` reports it and says so in a note. See "Registered items".
#'   Without a registration it changes nothing.
#' @param x An `hr_bench_report`.
#' @param digits Digits to print.
#' @param pretty `TRUE` to indent the JSON.
#' @param ... Ignored by `print()`; passed on by `as_json()`.
#' @return An object of class `hr_bench_report`, a list with
#' \describe{
#'   \item{`method`, `method_reason`, `descriptive`}{The interval method used
#'     for accuracy, why it was chosen, and whether the report is descriptive
#'     only.}
#'   \item{`n_items`, `n_clusters`, `runs`, `arms`, `conf`, `B`, `seed`,
#'     `confirmatory`}{The design and settings.}
#'   \item{`accuracy`}{Per arm: `estimate`, `lower`, `upper`, `method`
#'     (`"studentised_cluster_bootstrap"`, `"logit_cluster_robust_t"`,
#'     `"korn_graubard_clopper_pearson"`, `"beta_binomial_bayes"` or
#'     `"descriptive"`), and the rank interval `rank_lower`, `rank_upper`.}
#'   \item{`bayes`}{Per arm, in the Bayesian regime: posterior mean and
#'     median of mu and posterior mean of rho.}
#'   \item{`contrasts`}{Per contrast: `arm1`, `arm2`, `estimate` (arm1 minus
#'     arm2), `lower`, `upper`, `method` (`"cluster_robust_t"`, or
#'     `"tango_items"` when the cluster variance is 0).}
#'   \item{`simultaneous`}{Every pairwise difference with simultaneous
#'     `lower` and `upper` bounds, `method` (`"max_t_cluster_robust"`, or
#'     `"tango_items"` when the cluster variance is 0) and the max-t
#'     `critical` value (`NA` on `"tango_items"` rows, which do not use it).}
#'   \item{`stability`}{Per arm: `flip_rate`, `tara`, `run_sd`.}
#'   \item{`pass_k`}{Per arm and k: `pass_k` with `lower` and `upper`. Where
#'     every cluster gives the same value, the bounds are Korn and Graubard's,
#'     and a note names the arms and k.}
#'   \item{`cost`}{Per arm: `usd_per_item`, `usd_per_correct`,
#'     `tokens_per_item`, `tokens_per_correct`, each with `_lower` and
#'     `_upper`, `usd_estimated_share`, `estimated_flag`, and where the
#'     prices came from: `priced` (every run's models have a price), `as_of`
#'     (the oldest month among those prices) and `certain` (every model's
#'     registry entry is a fact, not a guess), from the columns of the same
#'     names in an [hr_benchmark()] result, `NA` for a table without them.
#'     When some cluster resamples have nothing correct, their cost per
#'     correct item has no limit: they count as above any cost, so the upper
#'     bound can be `Inf`, and a note says so. `as_json()` writes an infinite
#'     cost per correct item, or bound of one, as the string `"Inf"`, and one
#'     that was not computed as `null`.}
#'   \item{`frontier`}{Per arm: `usd_per_item`, `accuracy`, `on_frontier`,
#'     `frontier_share`.}
#'   \item{`failures`}{Per `arm`: the counts `wrong`, `parse_failure`,
#'     `refusal`, `not_in_document`, `budget_stop` and `error`, then
#'     `accuracy`, `accuracy_without_parse_refusal` and `runs_dropped`.}
#'   \item{`variance`}{`within`, `between`, `within_share` overall and per
#'     arm (`by_arm`), corrected for the number of runs, `recommend_runs`,
#'     and `uncorrected`, the same three overall without the correction.}
#'   \item{`ni`}{With a registration, per registered contrast: `new`,
#'     `reference`, `label`, `margin`, `estimate`, the one-sided `lower`
#'     bound at the one-sided `level` it was tested at, `accuracy_holds`,
#'     `cost_test`, `cost_diff`, `cost_upper`, `cost_holds`, `verdict`,
#'     `mdd_design`, `mdd_achieved`, and Tango's `tango_lower` and
#'     `tango_upper` with `tango_agrees` (whether it reaches the same
#'     accuracy conclusion), the effective number of pairs `n_eff` it
#'     rests on, and `p_value`, the smallest one-sided level at which the
#'     contrast passes, found by bisection. The search stops at 1e-6, and
#'     for a contrast with `cost_test = TRUE` at 1 / (B + 1), the smallest
#'     level the B bootstrap resamples of the cost bound resolve (1 / 2001,
#'     about 5.0e-4, at B = 2000); a value at that floor means at most the
#'     floor. `NULL` without one. With budget stops, see `budget_stops`.}
#'   \item{`budget_stops`}{`NULL` when no reportable run ended in a budget
#'     stop. Otherwise a list: `runs` and `items`, the number of such runs
#'     and of items with at least one, over every arm; `handling`, the
#'     `budget_stops` argument; `ni_items`, the number of items the
#'     registered test ran on (0 when it was not run, `NA` without a
#'     registration); `registered_runs` and `registered_items`, the same
#'     counts as `runs` and `items` over the arms the registration names
#'     (`NA` without one); and `ran_out`, under `"drop_items"` whether those
#'     stops look like the budget running out (`NA` otherwise, and in a
#'     descriptive report).}
#'   \item{`registration`}{The registration's hash, time and reference
#'     hash, or `NULL`.}
#'   \item{`notes`}{Remarks on the report, among them the number of runs
#'     graded by a judge on the arm's own model when the benchmark's
#'     `self_judged` column has any (see [hr_scorer_judge()]).}
#' }
#' @references
#' Cameron, A. C. and Miller, D. L. (2015). A practitioner's guide to
#' cluster-robust inference. *Journal of Human Resources*, 50(2), 317-372.
#' \doi{10.3368/jhr.50.2.317}
#'
#' Clopper, C. J. and Pearson, E. S. (1934). The use of confidence or
#' fiducial limits illustrated in the case of the binomial. *Biometrika*,
#' 26(4), 404-413. \doi{10.1093/biomet/26.4.404}
#'
#' Efron, B. (1987). Better bootstrap confidence intervals. *Journal of the
#' American Statistical Association*, 82(397), 171-185.
#' \doi{10.1080/01621459.1987.10478410}
#'
#' Holm, S. (1979). A simple sequentially rejective multiple test procedure.
#' *Scandinavian Journal of Statistics*, 6(2), 65-70.
#' <https://www.jstor.org/stable/4615733>
#'
#' Hothorn, T., Bretz, F. and Westfall, P. (2008). Simultaneous inference in
#' general parametric models. *Biometrical Journal*, 50(3), 346-363.
#' \doi{10.1002/bimj.200810425}
#'
#' Tango, T. (1998). Equivalence test and confidence interval for the
#' difference in proportions for the paired-sample design. *Statistics in
#' Medicine*, 17(8), 891-908.
#' \doi{10.1002/(SICI)1097-0258(19980430)17:8<891::AID-SIM780>3.0.CO;2-B}
#'
#' Ward, B. W. (2019). kg_nchs: A command for Korn-Graubard confidence
#' intervals and National Center for Health Statistics' Data Presentation
#' Standards for Proportions. *The Stata Journal*, 19(3), 510-522.
#' \doi{10.1177/1536867X19874221}
#' @seealso [hr_benchmark()], [hr_prop_ci()], [hr_register_contrasts()],
#'   [hr_mdd()],
#'   `vignette("evaluate")`, section "Reading the report"
#' @family harness
#' @export
#' @examples
#' # 12 documents with 3 questions each, two arms, 5 runs.
#' set.seed(2)
#' grid <- expand.grid(run = 1:5, arm = c("short", "long"), item = 1:36,
#'                     stringsAsFactors = FALSE)
#' grid$cluster <- paste0("doc", (grid$item - 1) %/% 3 + 1)
#' grid$item <- paste0("q", grid$item)
#' grid$correct <- runif(nrow(grid)) < ifelse(grid$arm == "long", 0.8, 0.7)
#' grid$usd <- ifelse(grid$arm == "long", 0.004, 0.001)
#' rpt <- hr_report(grid, B = 500)
#' rpt
#' rpt$accuracy
hr_report <- function(bench, contrasts = NULL, B = 2000, conf = 0.95, k = c(1, 3, 5),
                      seed = 1, method = c("auto", "bootstrap", "cluster_t", "bayes", "exact"),
                      confirmatory = FALSE, registration = NULL,
                      auto_bootstrap_at = c(items = 300, clusters = 30), min_runs = 5L,
                      budget_stops = c("withhold", "drop_items", "count_wrong"),
                      registered_items = c("require", "note")) {
  plain_args()
  method <- match.arg(method)
  budget_stops <- match.arg(budget_stops)
  registered_items <- match.arg(registered_items)
  at <- auto_bootstrap_at
  if (!is.numeric(at) || length(at) != 2L || anyNA(at) || any(at < 1)) {
    gr_abort("`auto_bootstrap_at` must be two numbers, items and clusters, each 1 or more.",
             class = "gr_bad_setting")
  }
  if (!is.null(names(at)) && all(c("items", "clusters") %in% names(at))) {
    at <- at[c("items", "clusters")]
  }
  at <- stats::setNames(as.numeric(at), c("items", "clusters"))
  if (!is.numeric(min_runs) || length(min_runs) != 1L || !is.finite(min_runs) ||
      min_runs > .Machine$integer.max || min_runs != floor(min_runs) || min_runs < 2) {
    gr_abort("`min_runs` must be one whole number, 2 or more.", class = "gr_bad_setting")
  }
  min_runs <- as.integer(floor(min_runs))
  if (!is.null(registration)) {
    check_registration(registration)
    if (missing(confirmatory)) confirmatory <- registration$n_confirmatory > 0L
  }
  if (!is.logical(confirmatory) || length(confirmatory) != 1L || is.na(confirmatory)) {
    gr_abort("`confirmatory` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (confirmatory && missing(B)) B <- 5000
  check_conf(conf)
  check_boot(B, seed, min = 100L)
  if (!is.numeric(k) || !length(k) || anyNA(k) || any(k < 1) || any(k != round(k))) {
    gr_abort("`k` must be whole numbers, at least 1.", class = "gr_bad_setting")
  }
  if (confirmatory || !is.null(registration)) check_no_dev(bench)
  if (!is.null(registration) && !bench_has_hash(bench, registration$reference_hash)) {
    gr_abort(paste0("The benchmark did not score the reference the contrasts were registered ",
                    "against (its reference hash differs or is missing), so the ",
                    "registration does not apply to it."), class = "hr_registration_mismatch")
  }
  d <- report_design(bench)
  if (!is.null(registration)) {
    d$notes <- c(d$notes, report_registered_items(bench, d, registration, registered_items))
  }
  arms <- d$arms
  A <- length(arms); I <- length(d$items); C <- length(d$n); R <- length(d$runs)
  pairs <- report_pairs(contrasts, arms)
  notes <- d$notes
  # Runs the governor stopped. They are scored wrong, which understates an
  # arm's accuracy and so errs on the safe side for one arm, but not for a
  # difference between two arms: an item stopped for both arms has a paired
  # difference of exactly 0, whatever the arms would have answered.
  stop_cell <- array(d$failure %in% "budget_stop", dim(d$failure))
  stop_item <- rowSums(stop_cell) > 0
  n_stop_runs <- sum(stop_cell)
  n_stop_items <- sum(stop_item)
  ni_items <- NA_integer_
  if (n_stop_runs) {
    notes <- c(notes, sprintf(paste0(
      "%d run(s) on %d of %d item(s) ended in a budget stop and count as wrong for their ",
      "arm. An item stopped for both arms of a contrast adds a difference of 0 and one ",
      "stopped for a single arm counts against that arm alone, so the contrasts here are ",
      "not the difference the arms would show on every item. Run the benchmark again with ",
      "a governor sized for it."), n_stop_runs, n_stop_items, I))
  }

  descriptive <- R < min_runs
  intervals <- !descriptive && C >= 2L
  big <- I >= at[["items"]] && C >= at[["clusters"]]
  at_txt <- sprintf("%s items and %s clusters", format(at[["items"]]), format(at[["clusters"]]))
  at_or <- sprintf("%s items or %s clusters", format(at[["items"]]), format(at[["clusters"]]))
  chosen <- if (!intervals) "none" else if (method == "auto") (if (big) "bootstrap" else "cluster_t")
            else method
  reason <- if (descriptive) {
    sprintf("%d run(s), below %d: descriptive only, without intervals", R, min_runs)
  } else if (C < 2L) {
    "one cluster: no interval can be drawn from clusters"
  } else if (method == "auto") {
    sprintf("%d items in %d clusters %s %s", I, C,
            if (big) "reach" else "fall short of", at_txt)
  } else {
    sprintf("method = \"%s\" was asked for (%d items in %d clusters)", method, I, C)
  }
  if (chosen == "bootstrap" && !big) {
    notes <- c(notes, paste0("The studentised cluster bootstrap was asked for below ", at_or,
                             "; with few clusters its intervals are unstable and ",
                             "can undercover or overcover (in 2000 simulated benchmarks of 50 ",
                             "items in 10 clusters it covered 96.0% and 96.1% and was 13% to 16% ",
                             "wider than the cluster-robust t interval)."))
  }
  if (chosen == "bayes") {
    notes <- c(notes, paste0("The Bayesian beta-binomial interval was asked for. In the ",
                             "coverage simulation (50 items in 10 clusters, 2000 replicates) ",
                             "it covered 96.5% to 96.6% and missed mostly below the truth ",
                             "(2.9% to 3.2% below, 0.2% to 0.5% above); the default there is ",
                             "the cluster-robust t interval."))
  }

  p <- d$p
  nmat <- matrix(d$n, C, A)
  # Correct runs and scored runs per item and arm, and their cluster sums:
  # the Bayesian model counts runs as trials, and run-to-run agreement within
  # an item is part of the cluster's overdispersion. Every other interval
  # works on items' mean correctness: runs of one item mostly agree, so
  # counting them as trials would claim far more information than the items
  # hold.
  cnt <- matrix(0, I, A); nr <- matrix(0, I, A)
  for (a in seq_len(A)) {
    ya <- matrix(d$y[, a, ], I, R)
    cnt[, a] <- rowSums(ya, na.rm = TRUE)
    nr[, a] <- rowSums(!is.na(ya))
  }
  Xc <- rowsum(cnt, d$cluster_index, reorder = TRUE)
  Mc <- rowsum(nr, d$cluster_index, reorder = TRUE)
  # The items' mean correctness summed by cluster. Every item has every run,
  # so the sum is the correct runs over R: taken from the counts, two arms
  # with as many correct runs have the same sum to the last bit. Summed from
  # the shares, thirds and fifths added in another order gave a tie a
  # difference, a standard error and a rank.
  S <- if (all(nr == R)) Xc / R else rowsum(p, d$cluster_index, reorder = TRUE)
  est <- if (all(nr == R)) colSums(Xc) / (R * I) else colSums(S) / I
  names(est) <- arms

  # The cluster resamples, then the multivariate t draws of the simultaneous
  # intervals, from one private stream: the resamples are the ones the seed
  # gave before the draws were added. One pair needs no draws.
  n_pairs <- A * (A - 1L) / 2L
  n_draws <- if (n_pairs > 1L) 100000L else 0L
  rng <- if (intervals) {
    with_private_rng(seed, list(counts = cluster_counts(C, B),
                                z = matrix(stats::rnorm(n_draws * n_pairs), n_draws, n_pairs),
                                w = stats::rchisq(n_draws, C - 1L)))
  } else NULL
  counts <- rng$counts
  # In a resample too, arms with as many correct runs tie: from the counts, or
  # with the last digits of a sum of shares left out.
  acc_t <- if (!intervals) NULL else if (all(nr == R)) (counts %*% Xc) / (counts %*% nmat) / R else
    signif((counts %*% S) / (counts %*% nmat), 12)

  # Korn and Graubard's interval for the arms where the t intervals are not
  # defined: accuracy 0 or 1, or every cluster at the same accuracy (cluster
  # variance 0). At 0 or 1 an equal-tailed interval would leave out the
  # estimate itself, so the interval there is one-sided at level `conf`.
  kg_bounds <- function(sums, e) {
    edge <- e <= 0 || e >= 1
    lvl <- if (edge) max(2 * conf - 1, conf / 2) else conf
    k <- korn_graubard(sums, d$n, lvl)
    c(if (e <= 0) 0 else k$lower, if (e >= 1) 1 else k$upper)
  }
  kg_fallback <- function(acc, rows) {
    for (a in which(rows)) {
      b <- kg_bounds(S[, a], acc$estimate[[a]])
      acc$lower[[a]] <- b[1L]
      acc$upper[[a]] <- b[2L]
      acc$method[[a]] <- "korn_graubard_clopper_pearson"
    }
    acc
  }

  # Accuracy per arm.
  acc <- data.frame(arm = arms, estimate = unname(est), lower = NA_real_, upper = NA_real_,
                    method = "descriptive", stringsAsFactors = FALSE)
  bayes <- NULL
  if (chosen == "bootstrap") {
    tab <- studentised_table(S, nmat, counts, conf, bounds = c(0, 1))
    acc$lower <- tab$lower; acc$upper <- tab$upper
    acc$method <- "studentised_cluster_bootstrap"
    acc <- kg_fallback(acc, !tab$defined)
  } else if (chosen == "cluster_t") {
    tab <- cluster_t_table(S, nmat, conf, scale = "logit")
    acc$lower <- tab$lower; acc$upper <- tab$upper
    acc$method <- "logit_cluster_robust_t"
    acc <- kg_fallback(acc, !tab$defined)
  } else if (chosen == "bayes") {
    post <- lapply(seq_len(A), function(a) bayes_betabin(Xc[, a], Mc[, a], conf))
    acc$lower <- vapply(post, `[[`, numeric(1), "lower")
    acc$upper <- vapply(post, `[[`, numeric(1), "upper")
    # At 0 or 1 an equal-tailed interval leaves out the estimate itself, so
    # the interval there is one-sided, from the boundary.
    at0 <- est == 0; at1 <- est == 1
    acc$lower[at0] <- 0
    acc$upper[at0] <- vapply(post[at0], `[[`, numeric(1), "upper_one_sided")
    acc$lower[at1] <- vapply(post[at1], `[[`, numeric(1), "lower_one_sided")
    acc$upper[at1] <- 1
    acc$method <- "beta_binomial_bayes"
    bayes <- data.frame(arm = arms, mu_mean = vapply(post, `[[`, numeric(1), "mean"),
                        mu_median = vapply(post, `[[`, numeric(1), "median"),
                        rho_mean = vapply(post, `[[`, numeric(1), "rho_mean"),
                        stringsAsFactors = FALSE)
  } else if (chosen == "exact") {
    kg <- lapply(seq_len(A), function(a) korn_graubard(S[, a], d$n, conf))
    acc$lower <- vapply(kg, `[[`, numeric(1), "lower")
    acc$upper <- vapply(kg, `[[`, numeric(1), "upper")
    acc$method <- "korn_graubard_clopper_pearson"
  }
  acc$rank_lower <- NA_real_; acc$rank_upper <- NA_real_
  if (intervals) {
    ranks <- t(apply(-acc_t, 1L, rank, ties.method = "min"))
    if (A == 1L) ranks <- matrix(ranks, ncol = 1L)
    a2 <- (1 - conf) / 2
    # as.numeric(): R 4.1 gives whole-number quantiles as integers.
    rank_at <- function(p) {
      as.numeric(apply(ranks, 2L, stats::quantile, probs = p, type = 1, names = FALSE))
    }
    acc$rank_lower <- rank_at(a2)
    acc$rank_upper <- rank_at(1 - a2)
  }

  # Paired differences, and simultaneous intervals over every pair.
  diff_rows <- function(pr, level, simultaneous = FALSE) {
    if (!nrow(pr)) return(NULL)
    i1 <- match(pr[, 1], arms); i2 <- match(pr[, 2], arms)
    D <- paired_sums(S[, i1, drop = FALSE], S[, i2, drop = FALSE])
    out <- data.frame(arm1 = pr[, 1], arm2 = pr[, 2], estimate = colSums(D) / I,
                      lower = NA_real_, upper = NA_real_, method = "descriptive",
                      stringsAsFactors = FALSE, row.names = NULL)
    if (!intervals) return(out)
    # The mean paired difference is a ratio of cluster sums: its interval is
    # the cluster-robust t interval in every regime. A difference whose
    # clusters all agree has cluster variance 0, where that interval is not
    # defined; it gets Tango's score interval with items as pairs
    # (paired_items_interval()), the interval the non-inferiority bound uses
    # there too, and a note below.
    den <- matrix(d$n, C, ncol(D))
    v <- cluster_ratio_se(D, den, size = S[, i1, drop = FALSE] + S[, i2, drop = FALSE])
    se <- unname(v$se)
    use <- se > 0
    if (simultaneous) {
      # The pairs with V_d = 0 take a Bonferroni share (1 - level) / npairs
      # each below, so the max-t part over the rest runs at the remaining
      # error, (1 - level) x n_use / npairs, and the family stays at level.
      lev_t <- 1 - (1 - level) * sum(use) / nrow(pr)
      crit <- if (any(use)) {
        max_t_critical(v$vcov[use, use, drop = FALSE], v$df, lev_t, rng$z, rng$w)
      } else NA_real_
      out$lower <- out$estimate - crit * se
      out$upper <- out$estimate + crit * se
      out$method <- "max_t_cluster_robust"
      out$critical <- ifelse(use, crit, NA_real_)
      # Bonferroni over all pairs for the rows the max-t method cannot take.
      a_zero <- (1 - level) / (2 * nrow(pr))
    } else {
      tab <- cluster_t_table(D, den, level, v = v)
      out$lower <- tab$lower; out$upper <- tab$upper
      out$method <- "cluster_robust_t"
      a_zero <- (1 - level) / 2
    }
    if (any(!use)) {
      sh <- discordant_shares(p, i1, i2)
      for (j in which(!use)) {
        iv <- paired_items_interval(sh$q10[[j]], sh$q01[[j]], I, v$df, a_zero)
        out$lower[j] <- iv[["lower"]]; out$upper[j] <- iv[["upper"]]
        out$method[j] <- "tango_items"
      }
    }
    # A difference of proportions lies in [-1, 1]; with few clusters (df 1)
    # the t intervals can reach past that, so they are cut to it, as the
    # accuracy intervals are cut to [0, 1].
    out$lower <- pmax(out$lower, -1)
    out$upper <- pmin(out$upper, 1)
    out
  }
  all_pairs <- report_pairs(NULL, arms)
  contr <- diff_rows(pairs, conf)
  simult <- diff_rows(all_pairs, conf, simultaneous = TRUE)
  if (any(c(contr$method, simult$method) == "tango_items")) {
    notes <- c(notes, paste0(
      "A paired difference has cluster variance 0: every cluster gives the same mean ",
      "difference per item, where the t interval is not defined. That is a property of ",
      "these items, not evidence that the difference is known; its interval (and its ",
      "non-inferiority bound) is Tango's score interval with items as pairs, the item count ",
      "scaled for C - 1 degrees of freedom."))
  }

  # Stability.
  stab <- data.frame(arm = arms, stringsAsFactors = FALSE)
  stab$flip_rate <- colMeans(p > 0 & p < 1)
  stab$tara <- vapply(seq_len(A), function(a) {
    o <- matrix(d$key[, a, ], I, R)
    mean(rowSums(o == o[, 1L]) == R)
  }, numeric(1))
  stab$run_sd <- vapply(seq_len(A), function(a) {
    if (R < 2L) return(NA_real_)
    stats::sd(colMeans(matrix(d$y[, a, ], I, R), na.rm = TRUE))
  }, numeric(1))

  # Reliability: pass^k.
  ks <- sort(unique(as.integer(pmin(k, .Machine$integer.max))))
  if (any(ks > R)) {
    notes <- c(notes, sprintf("pass^k for k = %s left out: there are only %d run(s).",
                              paste(ks[ks > R], collapse = ", "), R))
  }
  ks <- ks[ks <= R]
  passk_flat <- list()
  passk <- do.call(rbind, lapply(ks, function(kk) {
    v <- choose(cnt, kk) / choose(nr, kk)
    num <- rowsum(v, d$cluster_index, reorder = TRUE)
    out <- data.frame(arm = arms, k = kk, pass_k = colSums(v) / I, lower = NA_real_,
                      upper = NA_real_, stringsAsFactors = FALSE)
    if (intervals) {
      tab <- bca_table(ratio_boot(num, nmat, counts), conf)
      out$lower <- tab$lower; out$upper <- tab$upper
      # Every resample of an arm whose clusters all give the same value is the
      # same, so its bootstrap interval is a point, which is no evidence that
      # the value is known. The accuracy's fallback is used there.
      for (a in which(cluster_ratio_se(num, nmat)$se == 0)) {
        b <- kg_bounds(num[, a], out$pass_k[[a]])
        out$lower[[a]] <- b[1L]; out$upper[[a]] <- b[2L]
        passk_flat[[arms[[a]]]] <<- c(passk_flat[[arms[[a]]]], kk)
      }
    }
    out
  }))
  if (length(passk_flat)) {
    flat <- passk_flat[intersect(arms, names(passk_flat))]
    notes <- c(notes, sprintf(paste0(
      "pass^k of %s is 0, 1 or the same in every cluster, where the bootstrap interval has no ",
      "width; its interval is Korn and Graubard's, one-sided from 0 or 1 at those bounds."),
      paste(sprintf("%s (k = %s)", names(flat), vapply(flat, paste, "", collapse = ", ")),
            collapse = ", ")))
  }

  # Cost.
  ubar <- rowMeans(d$usd, dims = 2L)
  tbar <- rowMeans(d$tokens, dims = 2L)
  U <- rowsum(ubar, d$cluster_index, reorder = TRUE)
  Tk <- rowsum(tbar, d$cluster_index, reorder = TRUE)
  cost <- data.frame(arm = arms, stringsAsFactors = FALSE)
  per_correct_none <- integer(0)
  cost_stat <- function(name, num, den) {
    val <- colSums(num) / colSums(den)
    cost[[name]] <<- unname(val)
    lo <- hi <- rep(NA_real_, A)
    if (intervals) {
      rb <- ratio_boot(num, den, counts)
      tab <- bca_table(rb, conf)
      lo <- tab$lower; hi <- tab$upper
      # A resample with nothing correct has no finite cost per correct item.
      # Leaving it out made the upper bound the worst of the lucky resamples.
      # What was correct per unit of cost is finite in all of them and orders
      # them the other way round, so the upper bound is its lower one,
      # inverted. The lower bound stays the ratio's own where that is lower:
      # inverted as well, it left the true cost below it too often.
      none <- which(is.finite(val) & val > 0 & colSums(is.infinite(rb$t)) > 0)
      if (length(none)) {
        inv <- bca_table(ratio_boot(den[, none, drop = FALSE], num[, none, drop = FALSE],
                                    counts), conf)
        lo[none] <- pmin(lo[none], 1 / inv$upper, na.rm = TRUE)
        hi[none] <- 1 / pmax(inv$lower, 0)
        per_correct_none <<- union(per_correct_none, none)
      }
    }
    cost[[paste0(name, "_lower")]] <<- lo
    cost[[paste0(name, "_upper")]] <<- hi
  }
  cost_stat("usd_per_item", U, nmat)
  cost_stat("usd_per_correct", U, S)
  cost_stat("tokens_per_item", Tk, nmat)
  cost_stat("tokens_per_correct", Tk, S)
  if (length(per_correct_none)) {
    notes <- c(notes, sprintf(paste0(
      "Some cluster resamples of %s have nothing correct, where the cost per correct item has ",
      "no limit; they count as above any cost, so its upper bound can be infinite."),
      paste(arms[sort(per_correct_none)], collapse = ", ")))
  }
  cost$usd_estimated_share <- d$estimated_share
  cost$estimated_flag <- !is.na(d$estimated_share) & d$estimated_share > 0.05
  # Where each arm's prices came from, after the columns that were always
  # there.
  cost$priced <- d$prices$priced
  cost$as_of <- d$prices$as_of
  cost$certain <- d$prices$certain
  if (any(cost$priced %in% FALSE)) {
    notes <- c(notes, sprintf(paste0(
      "No price set for a model that %s used, so its cost is NA. Set prices with ",
      "hr_register_model() or hr_load_models(), then run the benchmark again."),
      paste(cost$arm[cost$priced %in% FALSE], collapse = ", ")))
  }
  if (any(cost$estimated_flag)) {
    notes <- c(notes, sprintf(paste0(
      "More than 5%% of the cost of %s rests on estimated token counts; read its cost ",
      "as approximate."), paste(cost$arm[cost$estimated_flag], collapse = ", ")))
  }

  # Frontier.
  front <- data.frame(arm = arms, usd_per_item = cost$usd_per_item, accuracy = unname(est),
                      stringsAsFactors = FALSE)
  front$on_frontier <- pareto_set(front$usd_per_item, front$accuracy)
  front$frontier_share <- NA_real_
  if (intervals) {
    usd_t <- (counts %*% U) / (counts %*% nmat)
    on <- vapply(seq_len(nrow(usd_t)), function(b) pareto_set(usd_t[b, ], acc_t[b, ]),
                 logical(A))
    on <- matrix(on, nrow = A)
    front$frontier_share <- ifelse(is.na(front$usd_per_item), NA_real_, rowMeans(on))
  }

  # Failures.
  fk <- d$failure
  kinds <- unique(c("wrong", .hr_failure_kinds, sort(unique(fk[!is.na(fk)]))))
  fail <- data.frame(arm = arms, stringsAsFactors = FALSE)
  for (kd in kinds) {
    fail[[kd]] <- vapply(seq_len(A), function(a) sum(fk[, a, ] %in% kd), integer(1))
  }
  fail$accuracy <- unname(est)
  drop <- array(fk %in% c("parse_failure", "refusal"), dim(fk))
  y2 <- d$y
  y2[drop] <- NA
  p2 <- rowMeans(y2, dims = 2L, na.rm = TRUE)
  fail$accuracy_without_parse_refusal <- vapply(seq_len(A), function(a) {
    v <- p2[, a]
    if (all(is.nan(v))) NA_real_ else mean(v[!is.nan(v)])
  }, numeric(1))
  fail$runs_dropped <- vapply(seq_len(A), function(a) sum(drop[, a, ]), integer(1))

  # Variance components on the probability scale.
  # The moments of the item means over R runs are biased: mean(p (1 - p))
  # is (R - 1) / R of the run variance, and the variance of p over items
  # holds the run variance / R on top of the item variance. Both are
  # corrected here (one-way components). One run cannot show run variance:
  # the within part and the share are then NA. `uncorrected` keeps the
  # plain moments.
  within_raw <- colMeans(p * (1 - p))
  between_raw <- apply(p, 2L, function(v) mean((v - mean(v))^2))
  share <- function(w, b) if (!is.na(w) && !is.na(b) && w + b > 0) w / (w + b) else NA_real_
  within_a <- if (R > 1L) within_raw * R / (R - 1L) else rep(NA_real_, A)
  # Not floored at 0 yet: the mean over arms is floored once, below.
  between_u <- if (R > 1L) {
    between_raw * (if (I > 1L) I / (I - 1L) else 1) - within_a / R
  } else between_raw
  between_a <- pmax(0, between_u)
  within <- mean(within_a); between <- max(0, mean(between_u))
  var_tab <- data.frame(arm = arms, within = unname(within_a), between = unname(between_a),
                        within_share = unname(mapply(share, within_a, between_a)),
                        stringsAsFactors = FALSE, row.names = NULL)
  wshare <- share(within, between)
  uncorrected <- list(within = mean(within_raw), between = mean(between_raw),
                      within_share = share(mean(within_raw), mean(between_raw)))
  recommend <- if (!is.na(wshare) && wshare > 0.10) 10L else NA_integer_
  if (!is.na(recommend) && R < 10L) {
    notes <- c(notes, sprintf(paste0(
      "Run-to-run variance is %.0f%% of the total, above 10%%: use runs = 10."), 100 * wshare))
  }

  ni <- NULL
  reg_runs <- NA_integer_; reg_items <- NA_integer_; ran_out <- NA
  if (!is.null(registration)) {
    # Only stops on an arm the registration names can move a registered
    # difference. An arm it names that the benchmark lacks is refused by
    # report_ni() below, which every branch calls.
    reg_arms <- intersect(unique(c(registration$contrasts$new, registration$contrasts$reference)),
                          arms)
    reg_cell <- stop_cell[, match(reg_arms, arms), , drop = FALSE]
    reg_item <- rowSums(reg_cell) > 0
    if (n_stop_runs) {
      reg_runs <- as.integer(sum(reg_cell)); reg_items <- as.integer(sum(reg_item))
    }
    n_reg <- sum(reg_cell)
    stops_txt <- sprintf(paste0("%d run(s) of the arms the registration names, on %d of %d ",
                                "item(s), ended in a budget stop"), n_reg, sum(reg_item), I)
    na_table <- function() {
      # Fail closed: the rows of the table without a test or an estimate.
      out <- report_ni(registration, arms, S, U, d$n, p, NULL)
      out$estimate <- NA_real_
      out$cost_diff <- NA_real_
      out
    }
    tested <- intervals
    if (!intervals) {
      notes <- c(notes, paste0("The registered contrasts were not tested: the report has ",
                               "no intervals."))
      if (n_stop_runs) ni_items <- 0L
      if (n_reg && budget_stops != "count_wrong") {
        # No verdict either way, but the difference with stops counted as
        # wrong is not the arms' difference, so it is not shown as one.
        ni <- na_table()
        notes <- c(notes, paste0(
          "The registered differences are not shown: ", stops_txt, ", and counting those ",
          "runs as wrong pulls a difference toward 0 (budget_stops = \"count_wrong\" shows ",
          "them so)."))
      } else {
        ni <- report_ni(registration, arms, S, U, d$n, p, counts)
      }
    } else if (!n_reg || budget_stops == "count_wrong") {
      ni <- report_ni(registration, arms, S, U, d$n, p, counts)
      if (n_stop_runs) ni_items <- I
      if (n_reg) {
        notes <- c(notes, paste0(
          "The registered contrasts were tested with budget-stopped runs counted as wrong ",
          "(budget_stops = \"count_wrong\"): ", stops_txt, ". An item stopped for both arms ",
          "pulls the difference toward 0 and its bound with it, so a verdict of ",
          "non-inferior here can be the stops' doing, not the arms'."))
      } else if (n_stop_runs) {
        notes <- c(notes, paste0(
          "No budget-stopped run is on an arm the registration names, so the registered ",
          "contrasts were tested on every item."))
      }
    } else if (budget_stops == "withhold") {
      ni <- na_table()
      ni_items <- 0L
      tested <- FALSE
      notes <- c(notes, paste0(
        "The registered contrasts were not tested: ", stops_txt, ", and counting those runs ",
        "as wrong pulls the difference toward 0, which can turn a failed test into a pass. ",
        "Run the benchmark again with a governor sized for it, or pass ",
        "budget_stops = \"drop_items\" to test the items run before the budget ran out, or ",
        "budget_stops = \"count_wrong\" to count the stops as wrong."))
    } else {
      # "drop_items" is a test on the complete items, fair only when what
      # stopped an item is unrelated to how the arms differ on it. A budget
      # that ran out stops the items run last, whatever they are; a stop
      # that follows the item or the arm (a request over the output limit, a
      # model not allowed, a reader's pre-flight cap) does not, and leaving
      # those items out favours the arm that was stopped on them.
      pat <- budget_stop_pattern(reg_cell)
      ran_out <- pat$ran_out
      keep_item <- !reg_item
      n_keep <- sum(keep_item)
      ci <- d$cluster_index[keep_item]
      ci <- match(ci, sort(unique(ci)))
      C_ni <- length(unique(ci))
      if (!pat$ran_out) {
        ni <- na_table()
        ni_items <- 0L
        tested <- FALSE
        notes <- c(notes, sprintf(paste0(
          "The registered contrasts were not tested: %s, and the stops do not look like ",
          "the budget running out (%s). They may depend on the item or the arm, or the rows are not in the order they ran, so the items ",
          "left are not a fair sample of all of them and a test on them would favour the ",
          "arm that was stopped. budget_stops = \"drop_items\" tests only when the stopped ",
          "items are the last ones in `bench`, at most the first of them stopped for some ",
          "runs only. Run the benchmark again with limits every arm can meet."),
          stops_txt,
          paste(c(if (!pat$trailing) "the stopped items are not the last ones run",
                  if (pat$partial > 0L) sprintf(
                    "%d item(s) were stopped for some arms or runs and not others",
                    pat$partial)), collapse = "; ")))
      } else if (C_ni >= 2L) {
        ni_items <- n_keep
        p_ni <- p[keep_item, , drop = FALSE]
        ni <- report_ni(registration, arms, rowsum(p_ni, ci, reorder = TRUE),
                        rowsum(ubar[keep_item, , drop = FALSE], ci, reorder = TRUE),
                        tabulate(ci, nbins = C_ni), p_ni,
                        with_private_rng(seed, cluster_counts(C_ni, B)))
        notes <- c(notes, sprintf(paste0(
          "%s: those %d of %d item(s) were left out of the registered test for every arm ",
          "(budget_stops = \"drop_items\"), which ran on the other %d item(s) in %d ",
          "cluster(s). The stopped items are the last %d in `bench`%s, as when a budget ",
          "runs out. If that is what happened, the test stands for every item only if the ",
          "order of the items is unrelated to how the arms differ; if the stops followed ",
          "the item or the arm instead, the test favours the stopped arm. The design MDD ",
          "beside the verdict was registered for all %d item(s)."),
          stops_txt, sum(reg_item), I, n_keep, C_ni, sum(reg_item),
          if (pat$partial > 0L) ", the first of them stopped for some arms or runs only"
          else "", I))
      } else {
        ni <- na_table()
        ni_items <- 0L
        tested <- FALSE
        notes <- c(notes, sprintf(paste0(
          "The registered contrasts were not tested: %s, and the %d item(s) in %d ",
          "cluster(s) that none of those arms was stopped on are too few to test ",
          "(budget_stops = \"drop_items\" needs 2 clusters or more)."),
          stops_txt, n_keep, C_ni))
      }
    }
    if (tested) {
      under <- ni$verdict %in% TRUE & (ni$mdd_achieved > ni$margin) %in% TRUE
      if (any(under)) {
        notes <- c(notes, sprintf(paste0(
          "%s passed the registered test although the achieved MDD exceeds the margin; the ",
          "verdict stands, and the MDD beside it says how fine a difference these items ",
          "resolve."), paste(ni$new[under], "vs", ni$reference[under], collapse = ", ")))
      }
      if (any(ni$cost_test & is.na(ni$cost_diff))) {
        notes <- c(notes, paste0("A contrast with a cost test has arms with unknown cost; ",
                                 "its cost condition cannot hold."))
      }
      if (any(ni$tango_agrees %in% FALSE)) {
        notes <- c(notes, paste0("Tango's interval on effective counts reaches a different ",
                                 "accuracy conclusion from the non-inferiority bound (the ",
                                 "cluster-robust t bound, or Tango's with items as pairs where ",
                                 "the cluster variance is 0) for at least one contrast; the ",
                                 "verdict follows that bound."))
      }
    }
  }

  if (descriptive) {
    notes <- c(notes, sprintf(paste0(
      "Descriptive only: %d run(s) cannot separate run-to-run spread from differences ",
      "between arms, so no interval is given. Use runs = %d or more."), R, min_runs))
  } else if (intervals && !big) {
    notes <- c(notes, paste0(
      "Cost, pass^k, frontier share and rank intervals come from the cluster bootstrap, ",
      "which can undercover below ", at_or, "; read them as rough."))
  }
  if (intervals && any(acc$method == "korn_graubard_clopper_pearson") && chosen != "exact") {
    notes <- c(notes, sprintf(paste0(
      "Accuracy of %s is 0, 1 or the same in every cluster, where the t interval is not ",
      "defined; its interval is Korn and Graubard's, one-sided from 0 or 1 at those bounds."),
      paste(acc$arm[acc$method == "korn_graubard_clopper_pearson"], collapse = ", ")))
  }
  if (intervals) {
    notes <- c(notes, paste0(
      "The frontier share (how often an arm is on the cost-accuracy frontier over ",
      "resamples) is an extension, not a published standard."))
  }

  structure(list(
    method = chosen, method_reason = reason, descriptive = descriptive,
    n_items = I, n_clusters = C, runs = R, arms = arms, conf = conf,
    B = if (intervals) as.integer(B) else NA_integer_, seed = seed,
    confirmatory = confirmatory,
    accuracy = acc, bayes = bayes, contrasts = contr, simultaneous = simult,
    stability = stab, pass_k = passk, cost = cost, frontier = front, failures = fail,
    variance = list(within = within, between = between, within_share = wshare,
                    by_arm = var_tab, recommend_runs = recommend,
                    uncorrected = uncorrected),
    ni = ni,
    budget_stops = if (n_stop_runs) {
      list(runs = as.integer(n_stop_runs), items = as.integer(n_stop_items),
           handling = budget_stops, ni_items = as.integer(ni_items),
           registered_runs = reg_runs, registered_items = reg_items, ran_out = ran_out)
    },
    registration = if (!is.null(registration)) {
      list(hash = registration$hash, registered_at = registration$registered_at,
           reference_hash = registration$reference_hash, alpha = registration$alpha,
           power = registration$power, n_confirmatory = registration$n_confirmatory)
    },
    notes = unique(notes)), class = "hr_bench_report")
}

#' The `correct` column of benchmark rows as TRUE, FALSE or NA: what
#' improve_correct() reads. as.logical() alone made a score of 0.4 right.
#' @noRd
bench_correct <- function(v) {
  tryCatch(improve_correct(v), gr_bad_setting = function(e) {
    gr_abort(paste(conditionMessage(e), "A partial score is not a right or wrong run: choose the",
                   "score from which a run counts as right and give that."),
             class = c("hr_bad_bench", "gr_bad_setting"))
  })
}

#' Which points are on the Pareto frontier of lower cost and higher accuracy:
#' those no other point matches or beats on both with one strictly better.
#' A point with no cost is neither on it nor considered. Past 12 digits two
#' sums of the same amounts in another order differ, so those are left out.
#' @noRd
pareto_set <- function(cost, acc) {
  cost <- signif(cost, 12)
  acc <- signif(acc, 12)
  ok <- is.finite(cost) & is.finite(acc)
  vapply(seq_along(cost), function(i) {
    if (!ok[i]) return(NA)
    !any(ok & cost <= cost[i] & acc >= acc[i] & (cost < cost[i] | acc > acc[i]))
  }, logical(1))
}

#' The pairs of arms to compare, as a two-column character matrix.
#' @noRd
report_pairs <- function(contrasts, arms) {
  if (is.null(contrasts)) {
    if (length(arms) < 2L) return(matrix(character(0), 0L, 2L))
    cmb <- utils::combn(length(arms), 2L)
    return(matrix(arms[cmb], ncol = 2L, byrow = TRUE))
  }
  if (is.data.frame(contrasts)) contrasts <- as.matrix(contrasts)
  if (is.character(contrasts) && is.null(dim(contrasts)) && length(contrasts) == 2L) {
    contrasts <- matrix(contrasts, 1L)
  }
  if (!is.matrix(contrasts) || !is.character(contrasts) || ncol(contrasts) != 2L ||
      anyNA(contrasts)) {
    gr_abort("`contrasts` must be a two-column character matrix of arm names, or NULL.",
             class = "gr_bad_setting")
  }
  bad <- setdiff(as.vector(contrasts), arms)
  if (length(bad)) {
    gr_abort(sprintf("`contrasts` names arm(s) not in the benchmark: %s.",
                     paste(bad, collapse = ", ")), class = "gr_bad_setting")
  }
  if (any(contrasts[, 1] == contrasts[, 2])) {
    gr_abort("A contrast compares an arm with itself.", class = "gr_bad_setting")
  }
  unname(contrasts)
}

#' Whether budget stops look like the budget running out. `cell` is a logical
#' array, item x arm x run, TRUE where the run was stopped, with the items in
#' the order of the benchmark's rows (hr_benchmark() runs item by item, so
#' that is the order they ran in). A budget that runs out stops every run
#' from some point on: the stopped items are the last ones, and at most the
#' first of them, the one the budget ran out on, has runs that were not
#' stopped. Any other pattern is a stop that follows the item or the arm.
#' @noRd
budget_stop_pattern <- function(cell) {
  I <- dim(cell)[1L]
  per <- rowSums(cell)
  hit <- per > 0
  k <- sum(hit)
  trailing <- k > 0L && all(hit[seq.int(I - k + 1L, I)])
  partial <- which(hit & per < prod(dim(cell)[-1L]))
  list(trailing = trailing, partial = length(partial),
       ran_out = trailing && (!length(partial) || identical(partial, I - k + 1L)))
}

#' The reportable, labelled part of a benchmark as arrays: correctness,
#' outcome keys, failure kinds, dollars and tokens by item x arm x run, with
#' the cluster of each item.
#' @noRd
report_design <- function(bench) {
  if (!is.data.frame(bench)) {
    gr_abort("`bench` must be an hr_benchmark() result or a data frame.",
             class = "hr_bad_bench")
  }
  cols <- names(bench)
  need <- c("cluster", "item", "arm", "run", "correct")
  miss <- setdiff(need, cols)
  if (length(miss)) {
    gr_abort(sprintf("`bench` lacks the column(s) %s.", paste(miss, collapse = ", ")),
             class = "hr_bad_bench")
  }
  df <- unclass(bench)
  n_all <- length(df$item)
  rep_ok <- if ("reportable" %in% cols) df$reportable %in% TRUE else rep(TRUE, n_all)
  notes <- character(0)
  # Rows not reportable are dev rows, or rows a judge that failed admission
  # scored (triage). A table without `split` counts them all as dev.
  is_dev <- !rep_ok & (if ("split" %in% cols) df$split %in% "dev" else TRUE)
  is_triage <- !rep_ok & !is_dev
  failed <- isFALSE(attr(bench, "scorer_provenance")$admitted)
  if (any(is_dev)) {
    notes <- c(notes, sprintf("%d row(s) not reportable (the dev split) were left out.",
                              sum(is_dev)))
  }
  if (any(is_triage)) {
    notes <- c(notes, sprintf(
      "%d row(s) %s were left out: their accuracy is triage, not evidence.", sum(is_triage),
      if (failed) "scored by a judge that failed admission" else "marked not reportable"))
  }
  if (!any(rep_ok)) {
    if (any(is_triage)) {
      gr_abort(paste0("`bench` has no reportable rows: ",
                      if (failed) "its judge failed admission, so its scores are triage"
                      else "its rows are marked not reportable",
                      ", not evidence. Score with an admitted judge to report accuracy."),
               class = c("hr_bench_triage", "hr_bad_bench"))
    }
    gr_abort("`bench` has no reportable rows: dev-split scores are not evidence.",
             class = "hr_bad_bench")
  }
  if ("self_judged" %in% cols) notes <- c(notes, self_judged_note(df, rep_ok))
  get <- function(name, default) {
    # plain_int64() first: with 'bit64' not loaded, `[` drops the class and
    # leaves the bits.
    if (name %in% cols) plain_int64(df[[name]])[rep_ok] else rep(default, sum(rep_ok))
  }
  item <- as.character(get("item", NA)); cluster <- as.character(get("cluster", NA))
  arm <- as.character(get("arm", NA)); run <- get("run", NA)
  correct <- bench_correct(get("correct", NA))
  if (anyNA(item) || unnamed_cluster(cluster) || anyNA(arm) || anyNA(run)) {
    gr_abort("`cluster`, `item`, `arm` and `run` must not be NA, and `cluster` not blank.", class = "hr_bad_bench")
  }
  # Items with no label (every run NA) cannot be scored and are left out.
  labelled <- unique(item[!is.na(correct)])
  unl <- setdiff(unique(item), labelled)
  if (length(unl)) {
    notes <- c(notes, sprintf("%d item(s) with no label were left out.", length(unl)))
  }
  if (!length(labelled)) gr_abort("`bench` has no labelled items.", class = "hr_bad_bench")
  # An item scored on some runs but not others would enter accuracy over
  # fewer runs than pass^k assumes; hr_benchmark() never writes one.
  part <- intersect(labelled, unique(item[is.na(correct)]))
  if (length(part)) {
    gr_abort(sprintf(paste0("%d item(s) have NA correctness on some runs but not all ",
                            "(first: %s); label every run or none."),
                     length(part), part[1L]), class = "hr_bad_bench")
  }
  keep <- item %in% labelled
  idx <- which(rep_ok)[keep]
  item <- item[keep]; cluster <- cluster[keep]; arm <- arm[keep]; run <- run[keep]
  correct <- correct[keep]
  items <- unique(item)
  clus_of <- tapply(cluster, item, function(v) length(unique(v)))
  if (any(clus_of > 1L)) {
    gr_abort("Each item must belong to one cluster.", class = "hr_bad_bench")
  }
  arms <- unique(arm); runs <- sort(unique(run))
  I <- length(items); A <- length(arms); R <- length(runs)
  ii <- match(item, items); aa <- match(arm, arms); rr <- match(run, runs)
  cell <- ii + I * (aa - 1L) + I * A * (rr - 1L)
  if (anyDuplicated(cell)) {
    gr_abort("`bench` has more than one row for some item, arm and run.",
             class = "hr_bad_bench")
  }
  if (length(cell) != I * A * R) {
    gr_abort(paste0("Every arm must have every run on every item: arms compared on ",
                    "different items or runs are not paired."), class = "hr_bad_bench")
  }
  fill <- function(v, na) {
    out <- array(na, c(I, A, R))
    out[cell] <- v
    out
  }
  y <- fill(as.numeric(correct), NA_real_)
  fk_raw <- if ("failure_kind" %in% cols) as.character(df$failure_kind[idx]) else
    rep(NA_character_, length(idx))
  # A wrong run that names no failure kind (a table without the column) is
  # plain wrong.
  fk_raw[is.na(fk_raw) & correct %in% FALSE] <- "wrong"
  fk <- fill(fk_raw, NA_character_)
  out_raw <- if ("outcome" %in% cols) as.character(df$outcome[idx]) else
    ifelse(correct, "correct", "wrong")
  # A run with no outcome is keyed by its failure kind, so two refusals agree.
  key <- ifelse(is.na(out_raw), paste0("<", ifelse(is.na(fk_raw), "none", fk_raw), ">"),
                paste0("=", out_raw))
  usd_raw <- if ("usd" %in% cols) exp_num(df$usd[idx]) else rep(NA_real_, length(idx))
  tok_raw <- if (all(c("tokens_in", "tokens_out") %in% cols)) {
    exp_num(df$tokens_in[idx]) + exp_num(df$tokens_out[idx])
  } else rep(NA_real_, length(idx))
  share <- vapply(arms, function(a) {
    if (!"usd_provenance" %in% cols) return(NA_real_)
    sel <- which(arm == a)
    u <- usd_raw[sel]; pv <- as.character(df$usd_provenance[idx][sel])
    if (anyNA(u)) return(NA_real_)
    if (sum(u) <= 0) return(0)
    sum(u[pv %in% "estimated"]) / sum(u)
  }, numeric(1))
  cl <- unname(vapply(items, function(i) cluster[match(i, item)], character(1)))
  clusters <- unique(cl)
  ci <- match(cl, clusters)
  y_mat <- rowMeans(y, dims = 2L, na.rm = TRUE)
  list(items = items, arms = arms, runs = runs, clusters = clusters, cluster_index = ci,
       n = tabulate(ci, nbins = length(clusters)), y = y,
       p = matrix(y_mat, I, A), key = fill(key, NA_character_), failure = fk,
       usd = fill(usd_raw, NA_real_), tokens = fill(tok_raw, NA_real_),
       estimated_share = unname(share), prices = report_prices(df, idx, arm, arms),
       notes = notes)
}

#' Per arm, where its cost's prices came from, from the `priced`, `as_of` and
#' `certain` columns an hr_benchmark() result has: `priced` when every run's
#' models have a price, the oldest month among them, `certain` when every
#' entry is a fact. `NA` for a table without the columns, or an arm whose
#' runs made no request.
#' @noRd
report_prices <- function(df, idx, arm, arms) {
  cols <- names(df)
  col <- function(name, cast) {
    if (name %in% cols) cast(df[[name]][idx]) else cast(rep(NA, length(idx)))
  }
  priced <- col("priced", as.logical)
  as_of <- col("as_of", as.character)
  certain <- col("certain", as.logical)
  all_of <- function(v) if (all(is.na(v))) NA else all(v, na.rm = TRUE)
  out <- lapply(arms, function(a) {
    w <- arm == a
    months <- as_of[w & !is.na(as_of) & nzchar(as_of)]
    list(priced = all_of(priced[w]),
         as_of = if (length(months)) min(months) else NA_character_,
         certain = all_of(certain[w]))
  })
  data.frame(arm = arms,
             priced = vapply(out, function(o) o$priced, logical(1)),
             as_of = vapply(out, function(o) o$as_of, character(1)),
             certain = vapply(out, function(o) o$certain, logical(1)),
             stringsAsFactors = FALSE)
}

#' The note on runs graded by a judge on the arm's own model, or on runs
#' whose model could not be compared with the judge's; nothing when every
#' reportable run is FALSE or the scorer named no judge model.
#' @noRd
self_judged_note <- function(df, rep_ok) {
  sj <- as.logical(df$self_judged[rep_ok])
  arm <- as.character(df$arm[rep_ok])
  out <- character(0)
  if (any(sj %in% TRUE)) {
    by_arm <- tapply(sj %in% TRUE, arm, sum)
    by_arm <- by_arm[by_arm > 0]
    out <- c(out, sprintf(paste0(
      "%d of %d runs were graded by a judge on the arm's own model (%s). A model grading its ",
      "own output can favour it; compare with a judge on another model, or with human labels ",
      "(hr_judge_ppi())."), sum(sj %in% TRUE), length(sj),
      paste(sprintf("%s: %d", names(by_arm), as.integer(by_arm)), collapse = ", ")))
  }
  if (any(sj %in% c(TRUE, FALSE)) && anyNA(sj)) {
    out <- c(out, sprintf(paste0(
      "%d run(s) recorded no model to compare with the judge's, so whether they were ",
      "self-judged is unknown."), sum(is.na(sj))))
  }
  out
}

#' @rdname hr_report
#' @export
print.hr_bench_report <- function(x, digits = 3, ...) {
  f <- function(v) ifelse(is.na(v), "-", formatC(v, digits = digits, format = "f"))
  iv <- function(lo, hi) ifelse(is.na(lo), "-", sprintf("[%s, %s]", f(lo), f(hi)))
  cat(sprintf("<hr_bench_report> %d arm(s), %d item(s) in %d cluster(s), %d run(s)\n",
              length(x$arms), x$n_items, x$n_clusters, x$runs))
  cat(sprintf("Intervals: %s at %g%% (%s).\n",
              switch(x$method, none = "none",
                     bootstrap = sprintf("studentised cluster bootstrap, B = %d", x$B),
                     cluster_t = "cluster-robust t on the logit scale, C - 1 df",
                     bayes = "Bayesian beta-binomial with a cluster effect",
                     exact = "Korn-Graubard (Clopper-Pearson on the cluster effective size)"),
              100 * x$conf, x$method_reason))
  a <- x$accuracy
  cat("\nAccuracy (arms in benchmark order, not ranked):\n")
  print(data.frame(arm = a$arm, accuracy = f(a$estimate), interval = iv(a$lower, a$upper),
                   rank_interval = ifelse(is.na(a$rank_lower), "-",
                                          sprintf("%d-%d", as.integer(a$rank_lower),
                                                  as.integer(a$rank_upper))),
                   stringsAsFactors = FALSE), row.names = FALSE, right = FALSE)
  if (!is.null(x$contrasts) && nrow(x$contrasts)) {
    cat("\nPaired differences (first minus second):\n")
    s <- x$simultaneous
    if (is.null(s)) s <- data.frame(arm1 = character(0), arm2 = character(0),
                                    lower = numeric(0), upper = numeric(0))
    # The simultaneous rows hold each pair once, in benchmark order. A
    # contrast written the other way round takes the negated interval of its
    # pair, [-upper, -lower], which holds for the max-t and Tango rows alike.
    # Pairs are matched by the arms' places: names joined with a space gave
    # "a b" and "c" the key of "a" and "b c".
    pair <- function(one, two) paste(match(one, x$arms), match(two, x$arms))
    key <- pair(x$contrasts$arm1, x$contrasts$arm2)
    sm <- match(key, pair(s$arm1, s$arm2))
    rv <- match(key, pair(s$arm2, s$arm1))
    flip <- is.na(sm) & !is.na(rv)
    s_lo <- ifelse(flip, -s$upper[rv], s$lower[sm])
    s_hi <- ifelse(flip, -s$lower[rv], s$upper[sm])
    print(data.frame(contrast = paste(x$contrasts$arm1, "-", x$contrasts$arm2),
                     difference = f(x$contrasts$estimate),
                     interval = iv(x$contrasts$lower, x$contrasts$upper),
                     simultaneous = iv(s_lo, s_hi),
                     stringsAsFactors = FALSE), row.names = FALSE, right = FALSE)
  }
  st <- x$stability
  cat("\nStability across runs:\n")
  print(data.frame(arm = st$arm, flip_rate = f(st$flip_rate), TARa = f(st$tara),
                   run_sd = f(st$run_sd)), row.names = FALSE, right = FALSE)
  if (!is.null(x$pass_k) && nrow(x$pass_k)) {
    pk <- x$pass_k
    wide <- data.frame(arm = x$arms, stringsAsFactors = FALSE)
    for (kk in unique(pk$k)) {
      r <- pk[pk$k == kk, ]
      wide[[sprintf("pass^%d", kk)]] <- f(r$pass_k[match(x$arms, r$arm)])
    }
    cat("\nReliability:\n")
    print(wide, row.names = FALSE, right = FALSE)
  }
  co <- x$cost
  cat("\nCost:\n")
  g <- function(v) ifelse(is.na(v), "-", formatC(v, digits = 4, format = "g"))
  print(data.frame(arm = co$arm, usd_per_item = g(co$usd_per_item),
                   usd_per_correct = g(co$usd_per_correct),
                   interval = ifelse(is.na(co$usd_per_correct_lower), "-",
                                     sprintf("[%s, %s]", g(co$usd_per_correct_lower),
                                             g(co$usd_per_correct_upper))),
                   tokens_per_item = g(co$tokens_per_item),
                   estimated = ifelse(is.na(co$usd_estimated_share), "-",
                                      paste0(f(100 * co$usd_estimated_share), "%",
                                             ifelse(co$estimated_flag, " (flag)", ""))),
                   on_frontier = ifelse(is.na(x$frontier$on_frontier), "-",
                                        ifelse(x$frontier$on_frontier, "yes", "no")),
                   frontier_share = f(x$frontier$frontier_share),
                   stringsAsFactors = FALSE), row.names = FALSE, right = FALSE)
  # One short line on where the prices came from, when the table says.
  if (!is.null(co$priced)) {
    dated <- price_as_of_text(co$as_of[co$priced %in% TRUE])
    missing <- co$arm[co$priced %in% FALSE]
    line <- c(if (nzchar(dated)) dated,
              if (length(missing)) sprintf("no price set for a model of %s",
                                           paste(missing, collapse = ", ")))
    if (length(line)) cat(sprintf("  %s\n", paste(line, collapse = "; ")))
  }
  fa <- x$failures
  shown <- setdiff(names(fa), c("arm", "accuracy", "accuracy_without_parse_refusal",
                                "runs_dropped"))
  shown <- shown[colSums(fa[, shown, drop = FALSE]) > 0 | shown == "wrong"]
  cat("\nFailures (all counted wrong):\n")
  print(cbind(fa[c("arm", shown)],
              without_parse_refusal = f(fa$accuracy_without_parse_refusal)),
        row.names = FALSE, right = FALSE)
  if (!is.null(x$ni) && nrow(x$ni)) {
    ni <- x$ni
    pt <- function(v) ifelse(is.na(v), "-", sprintf("%.1f", 100 * v))
    cat(sprintf("\nNon-inferiority (registered %s, hash %s; points):\n",
                x$registration$registered_at, substr(x$registration$hash, 1, 12)))
    print(data.frame(
      contrast = paste(ni$new, "vs", ni$reference), label = ni$label, margin = pt(ni$margin),
      difference = pt(ni$estimate),
      lower = ifelse(is.na(ni$lower), "-", sprintf("%s (%s)", pt(ni$lower),
                                                  formatC(ni$level, digits = 3, format = "g"))),
      cost_upper = ifelse(!ni$cost_test, "not tested",
                          ifelse(is.na(ni$cost_upper), "-",
                                 formatC(ni$cost_upper, digits = 3, format = "g"))),
      verdict = ifelse(is.na(ni$verdict), "not tested",
                       ifelse(ni$verdict, "non-inferior", "not shown")),
      mdd_design = pt(ni$mdd_design), mdd_achieved = pt(ni$mdd_achieved),
      tango = ifelse(is.na(ni$tango_lower), "-",
                     sprintf("[%s, %s]", pt(ni$tango_lower), pt(ni$tango_upper))),
      stringsAsFactors = FALSE), row.names = FALSE, right = FALSE)
    cat(paste0("  lower: one-sided bound of the accuracy difference at the level in brackets ",
               "(Holm for confirmatory contrasts); cost_upper: upper bound of the paired ",
               "dollars per item.\n"))
  }
  v <- x$variance
  cat(sprintf("\nVariance on the probability scale: within-item runs %s, between items %s, within share %s.\n",
              f(v$within), f(v$between), f(v$within_share)))
  for (n in x$notes) cat("Note:", n, "\n")
  invisible(x)
}

#' @rdname hr_report
#' @export
as_json.hr_bench_report <- function(x, pretty = TRUE, ...) {
  out <- unclass(x)
  out$arms <- I(out$arms)
  out$notes <- I(out$notes)
  as_json.default(out, pretty = pretty, ...)
}

#' With a registration: whether `bench` still holds the items the benchmark
#' ran, and as many scored items as the registered design. Returns the notes
#' to add (none when both hold), or stops with `hr_registration_mismatch`
#' under `mode = "require"`. `d` is report_design()'s result.
#'
#' The items the benchmark ran come from its `traces` attribute, one trace
#' per run with the item in its `meta`; row subsetting keeps that attribute
#' whole, so an item it names with no row left was removed after scoring.
#' A trace whose `meta` gives a split other than test or final is left out:
#' its item is not evidence and its rows may be dropped. A
#' table without traces has no such record and only its count is checked. A
#' registration with no design (hr_effort_check()'s post hoc one) is not
#' checked: it fixed nothing before scoring.
#' @noRd
report_registered_items <- function(bench, d, registration, mode) {
  design <- registration[["mdd", exact = TRUE]]
  if (is.null(design)) return(character(0))
  problems <- character(0)
  ran <- unique(unlist(lapply(attr(bench, "traces"), function(tr) {
    if (!inherits(tr, "gr_trace")) return(NULL)
    # Only the test and final splits are evidence (check_no_dev()), so an
    # item run on another split is not one the registered test needs. A
    # trace with no split in its meta is counted: it cannot be shown to be
    # outside them.
    split <- tr$meta[["split", exact = TRUE]]
    if (length(split) == 1L && !is.na(split) && !split %in% c("test", "final")) return(NULL)
    id <- tr$meta[["item", exact = TRUE]]
    if (is.null(id) || length(id) != 1L || is.na(id)) NULL else as.character(id)
  }), use.names = FALSE))
  gone <- setdiff(ran, as.character(unclass(bench)$item))
  if (length(gone)) {
    problems <- c(problems, sprintf(paste0(
      "%d of the %d item(s) the benchmark ran have no row left in the table (first: %s), ",
      "so items were removed after scoring"), length(gone), length(ran), gone[[1L]]))
  }
  n_design <- as_num1(design[["n_items", exact = TRUE]], NA_real_)
  n_scored <- length(d$items)
  if (!is.na(n_design) && n_scored < n_design) {
    problems <- c(problems, sprintf(paste0(
      "the report scores %d item(s) and the registered design has %s, so the design MDD ",
      "the margin was checked against does not hold for it"), n_scored, design_count(n_design)))
  }
  if (!length(problems)) return(character(0))
  what <- paste(problems, collapse = "; and ")
  if (identical(mode, "require")) {
    gr_abort(sprintf(paste0(
      "The table is not the benchmark the contrasts were registered for: %s. A margin ",
      "registered before scoring holds for the registered items only. Report the whole ",
      "benchmark, or pass registered_items = \"note\" to report this table with a note."),
      what), class = "hr_registration_mismatch", items_removed = length(gone),
      items_scored = n_scored, items_registered = n_design)
  }
  sprintf(paste0(
    "registered_items = \"note\": %s. The non-inferiority verdicts below are not the ",
    "registered test: they hold for the items in this table only, and the design MDD shown ",
    "is the one registered for every item."), what)
}
