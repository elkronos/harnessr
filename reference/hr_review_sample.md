# Choose benchmark outputs for people to review

Draws the outputs of an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
that people will label, for one of two purposes.

## Usage

``` r
hr_review_sample(
  x,
  n,
  strata = NULL,
  allocation = c("proportional", "equal"),
  purpose = c("estimate", "triage"),
  priority = NULL,
  overlap = 0,
  unit = c("item", "run"),
  seed
)

# S3 method for class 'hr_review_sample'
print(x, ...)
```

## Arguments

- x:

  An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result.

- n:

  The number of units to draw: a whole number from 1 to the number of
  units in the population.

- strata:

  `NULL` for one stratum, the names of one or more columns of `x` (their
  values joined with `" / "`; an error when two different combinations
  join to one label), or a vector with one value per row of `x`. No
  `NA`. With `unit = "item"` the stratum must be the same on every row
  of an item.

- allocation:

  `"proportional"` or `"equal"`.

- purpose:

  `"estimate"` or `"triage"`.

- priority:

  Triage only: a numeric vector with one value per row of `x`, or the
  name of a numeric column of `x`; higher comes first. With
  `unit = "item"` an item takes the highest priority of its rows. `NA`
  counts as lowest. `NULL` under triage orders the units at random.
  Refused under `"estimate"`.

- overlap:

  The share of the sample a second person labels as well, from 0 to 1.

- unit:

  `"item"` or `"run"`.

- seed:

  The seed of the draw, required: one whole number whose size is at most
  `.Machine$integer.max`, the range
  [`set.seed()`](https://rdrr.io/r/base/Random.html) takes. Anything
  else is refused, so two different seeds never record the same draw.

- ...:

  Ignored.

## Value

An object of class `hr_review_sample`, a data frame with one row per
benchmark row in the sample and the columns `row` (the row of `x`),
`cluster`, `item`, `arm`, `run`, `ledger_id`, `stratum`,
`inclusion_prob` (`NA` under triage), `draw_seed`, `double_labelled` and
`priority` (`NA` under estimate). Estimate samples are in the row order
of `x`; triage samples by priority, highest first. Attributes record
`purpose`, `unit`, `allocation`, `n`, `seed`, `overlap`, `n_double`,
`reportable` (`TRUE` for estimate, `FALSE` for triage), `strata` (a
table of `N` and `n` per stratum), `expected` (expected passing and
failing rows, or `NULL`) and `reference_hash`.

## Details

With `purpose = "estimate"` the draw is a stratified simple random
sample without replacement. Within stratum h, `n_h` of its `N_h` units
are drawn, and each row gets `inclusion_prob = n_h / N_h`, its `stratum`
and the `draw_seed`. Only these samples may feed
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
or any benchmark figure. Rows on the dev split (`reportable = FALSE` in
the benchmark) are left out of the population: dev is for tuning, and
its scores are not evidence.

With `purpose = "triage"` the units with the highest `priority` come
first, such as the runs where a judge and an exact match disagree, or
the items a signal routed to a person (`on_fail = "route_person"` in
[`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)).
Every row has `inclusion_prob = NA`, and the sample carries
`reportable = FALSE`.
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
and
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
refuse an `NA` probability, so a triage sample cannot become an estimate
through them. You can still pass `NULL` or a constant of your own as the
probabilities of those functions; the package then cannot check the
figure.

A unit is one run (`unit = "run"`, one row of the benchmark) or one item
(`unit = "item"`): a drawn item brings every arm and run on it, and each
of those rows carries the item's probability.

Allocation splits `n` over the strata, in the order the strata first
appear in the benchmark:

- `"proportional"`: stratum h gets `n * N_h / N` rounded down, and the
  units still missing from `n` go one each to the strata with the
  largest remainders (ties to the larger stratum, then to the earlier
  one), so the total is `n`. A stratum can get 0 and is then not
  sampled; that warns (class `hr_review_empty_stratum`), since no
  estimate covers it.

- `"equal"`: each stratum gets the same share. A stratum with fewer
  units than its share is taken whole (probability 1) and the rest is
  shared among the others again; when the share does not divide evenly,
  the extra units go one each to the largest strata (ties to the earlier
  one). With `n` below the number of strata the share is 0, so the
  strata past the `n` largest get 0, are not sampled and warn the same
  way.

Under `"triage"` the same allocation applies, and within each stratum
the `n_h` units of highest priority are taken, ties broken at random
under `seed`.

`overlap` is the share of the sample that a second person labels as
well, needed only when you claim a judge can stand in for people. The
`round(overlap * n)` double-labelled units (halves rounded up) are drawn
at random from the whole sample, and each row records whether it is one.

The draw runs under its own random stream started from `seed`, with the
generator kinds fixed (Mersenne-Twister, Inversion, Rejection), so the
same seed gives the same sample whatever your random state or
[`RNGkind()`](https://rdrr.io/r/base/Random.html), and your random state
is left as it was.

To pass the sample's probabilities to
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
fill one value per row of the benchmark, `NA` off the sample:
`pi <- rep(NA_real_, nrow(x)); pi[s$row] <- s$inclusion_prob`, with the
human labels set on the same rows. Then keep the reportable rows only,
in every vector you pass (the judge's scores, the human labels, the
probabilities and any clusters): `keep <- x$reportable; pi <- pi[keep]`.
Rows of the `dev` split are not in the population, so left in they would
count as unlabelled items the sample could never draw, and bias the
estimate. Fill before you subset, since `s$row` counts the rows of all
of `x`.

[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)'s
plain sensitivity and specificity hold for an equal-probability sample:
one stratum, or proportional allocation. Proportional allocation rounds
each stratum's size to a whole number, so its probabilities are equal
only up to that rounding, and a small `n` over many strata can leave
them unequal. If you oversample a rare verdict with
`allocation = "equal"` to reach 50 of each class, the plain rates are
biased toward the oversampled stratum. Pass the labelled rows'
`inclusion_prob` to
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
for design-weighted rates beside them.

[`print()`](https://rdrr.io/r/base/print.html) shows the purpose, the
sample size per stratum and the number of double-labelled units. For an
estimate sample it also shows how many passing and failing outputs to
expect in the sample, against the 50 of each that
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
needs, estimated from the scorer's verdicts (`correct`) on every row of
the population, and says so when the strata's probabilities differ
enough to bias the plain rates of
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
naming rounding as the cause under proportional allocation. It ends with
the admission route the design supports for a claim that a judge stands
in for people.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
checks that claim against a validation record; the print says which
route the sample's design supports. The ceiling route compares the
judge's agreement with people (Cohen's kappa) with the kappa between one
fixed pair of people on the double-labelled units, and needs at least 30
of them; under 50 the kappa interval is about plus or minus 0.2. The
alternative annotator test
([`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md))
needs 3 or more annotators with 30 or more items each. A triage sample
prints that it is not for estimates.

## See also

[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
to read the outputs of the sampled rows,
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
and
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
for the estimates. See
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Choosing items for people to review".

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md),
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md),
[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
ref <- hr_reference(items = setNames(as.list(sprintf("item %d", 1:12)),
                                     sprintf("q%02d", 1:12)),
                    labels = rep(c("yes", "no"), 6),
                    cluster = rep(c("a", "b", "c"), each = 4), split = "test")
says_yes <- hr_arm("yes", function(item, ctx) "yes")
says_no <- hr_arm("no", function(item, ctx) "no")
bench <- hr_benchmark(list(says_yes, says_no), ref, runs = 5, client = NULL)

# 20 runs for an accuracy estimate, 10 from each arm, a quarter of them
# labelled twice.
s <- hr_review_sample(bench, 20, strata = "arm", allocation = "equal",
                      overlap = 0.25, unit = "run", seed = 42)
s
#> <hr_review_sample> estimate: 20 run(s), 20 row(s); seed 42; equal allocation
#>  stratum N  n  inclusion_prob
#>  yes     60 10 0.1667        
#>  no      60 10 0.1667        
#>   Double-labelled: 5 run(s) (overlap 0.25).
#>   Expected rows per class in the sample, estimated from the scorer's verdicts (`correct`) on the population:
#>     pass: 10.0 expected (60 in the population) (below the 50 that hr_judge_validate() needs)
#>     fail: 10.0 expected (60 in the population) (below the 50 that hr_judge_validate() needs)
#>   Admission route for a claim that a judge stands in for people (a scoring claim needs none):
#>     (ceiling route: the judge's kappa with people against the kappa between one fixed pair of people on the double-labelled units)
#>     ceiling route not supported: 5 double-labelled runs, and it needs 30 or more with one fixed pair of raters.
#>     alternative annotator test not supported: it needs 3 or more annotators with 30 or more items each, and the sample has 20 runs.
head(s[, c("item", "arm", "run", "stratum", "inclusion_prob", "double_labelled")])
#>   item arm run stratum inclusion_prob double_labelled
#> 1  q01 yes   1     yes      0.1666667           FALSE
#> 2  q01  no   3      no      0.1666667           FALSE
#> 3  q02 yes   5     yes      0.1666667            TRUE
#> 4  q02  no   2      no      0.1666667           FALSE
#> 5  q04 yes   3     yes      0.1666667           FALSE
#> 6  q04  no   5      no      0.1666667           FALSE

# Triage: the runs the scorer marked wrong come first.
t <- hr_review_sample(bench, 8, purpose = "triage", priority = !bench$correct,
                      unit = "run", seed = 42)
t
#> <hr_review_sample> triage: 8 run(s), 8 row(s); seed 42; proportional allocation
#>  stratum N   n
#>  all     120 8
#>   Double-labelled: 0 run(s) (overlap 0).
#>   Triage sample: ordered by priority, inclusion_prob is NA and it is not for estimates (reportable = FALSE).
```
