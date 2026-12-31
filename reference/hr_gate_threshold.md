# Choose a gate threshold by Learn-then-Test

Finds the loosest threshold on a calibrated signal at which acting on
the items whose probability `p` is at or above it keeps a risk below
`alpha`, with confidence `1 - delta`, on the calibration half of the
record.

## Usage

``` r
hr_gate_threshold(
  cal,
  action,
  risk = c("error_among_accepted", "miss_rate"),
  alpha,
  delta = 0.05,
  grid = NULL,
  zero_errors = c("clusters", "items"),
  cluster_floor = TRUE
)
```

## Arguments

- cal:

  An `hr_calibration` from
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md).

- action:

  The action the signal would gate, such as `"stop"`, `"skip"`,
  `"accept"` or `"exclude"`. Recorded, and matched against the action of
  an
  [`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md).

- risk:

  `"error_among_accepted"` or `"miss_rate"`.

- alpha:

  The tolerated risk, strictly between 0 and 1. There is no default: it
  is a decision about the task, made before the data are seen.

- delta:

  The chance the guarantee fails, strictly between 0 and 1.

- grid:

  Thresholds on the probability scale, in any order; they are tested
  from the highest down. `NULL` uses 20 quantiles of `p` on the fit half
  (`cal$grid`).

- zero_errors:

  What the bound counts at a threshold with no error among its units:
  `"clusters"` (the default; see "Clustered items") or `"items"`, the
  plain Clopper-Pearson bound on items.

- cluster_floor:

  With `zero_errors = "clusters"`, whether the bound at a threshold with
  errors is kept at or above the bound its clusters get with none
  (`TRUE`, the default; see "Clustered items"). `FALSE` takes the bound
  on the estimated design effect alone. It has no effect with
  `zero_errors = "items"`.

## Value

`cal` with `$gate` set: a list of `action`, `risk`, `alpha`, `delta`,
`n_min`, `threshold` (`NA` when none passed), `n`, `k`, `deff` (the
design effect), `n_eff` (`n / deff`), `ucb` and `coverage` (the share of
the calibration half acted on) at that threshold, `status` (`"passed"`,
`"none passed"` or `"too few items"`), `zero_errors`, `cluster_floor`
and `path`, a data frame of every threshold with its `n`, `k`,
`clusters` (those holding units), `deff`, `ucb`, whether it was
`tested`, whether it `passed` and whether its `ucb` is the cluster floor
(`floored`). `$status`, `$reasons` and `$notes` are updated.

## The procedure

Learn-then-Test with fixed-sequence testing: each threshold `t` is a
hypothesis "the risk at `t` exceeds `alpha`", rejected when the
one-sided Clopper-Pearson upper bound
`ucb = qbeta(1 - delta, k + 1, n - k)` is at most `alpha` (1 when
`k = n`), taken on the effective sample described under "Clustered
items". Thresholds are tested from strict to loose; the sequence stops
at the first that fails, and the loosest one that passed is kept.
Because the order is fixed before the labels are looked at, no
correction for testing many thresholds is needed.

The risk sets `n` and `k`:

- `"error_among_accepted"`:

  `n` is the number of items acted on at `t` (those with `p >= t`) and
  `k` the number of those that were wrong. For actions such as stopping,
  skipping or accepting.

- `"miss_rate"`:

  `n` is the number of items on which acting is wrong (for screening,
  the eligible records) and `k` the number of those acted on at `t`. The
  denominator does not depend on `t`. For screening exclusions.

## Clustered items

The Clopper-Pearson bound treats items as independent. Items from one
document are not: their errors go together, and
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
puts part of every document in the calibration half. With `n` and `k`
taken at face value the guarantee then fails for new documents (with 30
documents of 20 items, a true error rate of 0.12 and an intraclass
correlation of 0.3, a gate at `alpha = 0.10` and `delta = 0.05` passed
in 8.7 percent of draws, not at most 5 percent). `hr_gate_threshold()`
therefore takes the bound on an effective sample:
`ucb = qbeta(1 - delta, k / deff + 1, (n - k) / deff)`, where `deff`,
the design effect at that threshold, is the cluster (linearisation)
variance of `k / n` over the calibration half's `cluster`s divided by
the variance the same formula gives with each item its own cluster, and
is never below 1. In the draws above the gate then passed in 2.4 percent
of them. Items with no cluster, or in clusters of one, give `deff = 1`
and the exact Clopper-Pearson bound. With few clusters `deff` is itself
noisy and the guarantee is approximate.

A threshold with no error among its units (`k = 0`) has no spread to
measure, and it is also where a bound passes most easily. Taking the
items as independent there breaks the guarantee when errors come a
document at a time: with 10 documents of 30 items, each wholly wrong
with probability 0.12, such a gate at `alpha = 0.10` and `delta = 0.05`
passed in 29 percent of draws. So with `zero_errors = "clusters"`, the
default, the bound at `k = 0` counts clusters, not items: `deff = n / G`
and `ucb = 1 - delta^(1 / G)`, with `G` the number of clusters holding
units. That is the bound for errors that are perfectly clustered, the
worst case, and it needs `G >= n_min` clusters to pass; with every item
its own cluster it is the Clopper-Pearson bound unchanged.
`zero_errors = "items"` keeps the bound on items (`deff = 1`), for a set
whose errors are known not to cluster or to measure what the choice
costs; the record's `notes` then say when the threshold that passed
rests on it.

One error must not make a threshold easier to pass than none. A single
error, or a few in different clusters, has an estimated `deff` near 1,
so its bound on all `n` items can be far below the bound the same
clusters get with no error. With 9 documents of 30 items and 10 of one
item, each wholly wrong with probability 0.12, a gate at `alpha = 0.10`
and `delta = 0.05` then passed in about 24 percent of draws: never with
no error, always with one or two. So with `zero_errors = "clusters"` and
`cluster_floor = TRUE`, the default, the bound at a threshold whose
units are in two or more clusters is never below `1 - delta^(1 / G)`,
whatever `k`: evidence with errors cannot beat the same evidence without
them. A threshold then needs `G >= n_min` clusters to pass at any `k`.
With every item its own cluster the floor is the Clopper-Pearson bound
at `k = 0` and changes nothing. `path$floored` marks the thresholds
whose `ucb` is the floor; their `deff` is still the estimate.
`cluster_floor = FALSE` gives the bound without the floor, where a
threshold with one error may pass where one with none does not, to
measure what the floor costs.

A single cluster gives no spread between clusters to measure: `deff = 1`
whatever `k`, and the bound is only as good as the assumption that the
items are independent. A record made without a `cluster` column has one
cluster per item, so a single cluster means the items were said to share
one. When such a threshold passes, the gate's `status` is `"passed"` but
the record gets a `gate:` reason and stays `"advisory"`; with
`zero_errors = "items"`, where the person chose to take items as
independent, it is a line in `notes` instead. A threshold with no right
item among its units (`k = n`) has a bound of 1.

Even with no errors the bound reaches `alpha` only from
`n_min = ceiling(log(delta) / log(1 - alpha))` items: 59 at
`alpha = 0.05` and 299 at `alpha = 0.01`, with `delta = 0.05`. For
`"error_among_accepted"` the sequence therefore starts at the strictest
threshold that acts on at least `n_min` items and, with
`zero_errors = "clusters"`, on items from at least `n_min` clusters (or
from a single cluster), since with no error a bound that counts clusters
cannot pass on fewer (nor, with `cluster_floor = TRUE`, can one with
errors) and the sequence would stop at its first test. When no threshold
has that many clusters it starts at the strictest with `n_min` items, as
`zero_errors = "items"` always does. Both counts use only the scores and
the clusters, not the labels, so starting there keeps the guarantee. For
`"miss_rate"` the set needs at least `n_min` items on which acting is
wrong.

The record becomes `"gating"` only when a threshold passes and none of
the reasons
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
gave holds: the graded set had at least as many wrong items as the bar
the record was calibrated with (`min_errors` of
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
default 100; a bar other than the default is in the record's `notes`),
the fitted map increases with the signal and the ECE used at least 5
bins. Otherwise it stays `"advisory"` and `reasons` says why.

## See also

[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
[`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Signals, calibration and gate thresholds"

Other signals:
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
[`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md),
[`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)

## Examples

``` r
set.seed(2)
n <- 2000
answerable <- stats::runif(n) < 0.8
score <- stats::runif(n)
graded <- data.frame(cluster = rep(1:200, each = 10), score = score,
                     correct = stats::runif(n) < ifelse(answerable, score, score / 4),
                     answerable = answerable)
key <- list(served_model = "m-2026", version = "2026", task = "qa", format = "pdf",
            prompt_hash = "abc", effort = NA, module = "iterative")
cal <- hr_calibrate_signal("gr.iterative.can_answer", graded, key, seed = 3, B = 0)
cal <- hr_gate_threshold(cal, "stop", alpha = 0.1)
cal$gate[c("threshold", "n", "k", "ucb", "status")]
#> $threshold
#> [1] NA
#> 
#> $n
#> [1] NA
#> 
#> $k
#> [1] NA
#> 
#> $ucb
#> [1] NA
#> 
#> $status
#> [1] "none passed"
#> 
```
