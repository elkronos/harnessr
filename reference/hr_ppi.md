# Prediction-powered inference for a mean

Estimates the mean of an outcome from many units that have only a
model's prediction and a few that also have the true value, without
inheriting the model's bias. Use it to report a judge-scored accuracy,
or any rate where a model labelled everything and people labelled a
sample.

## Usage

``` r
hr_ppi(
  yhat_unlabelled,
  yhat_labelled,
  y_labelled,
  pi = NULL,
  conf = 0.95,
  tune = TRUE,
  cluster = NULL
)
```

## Arguments

- yhat_unlabelled:

  Predictions on the units without a true value.

- yhat_labelled:

  Predictions on the labelled units.

- y_labelled:

  True values on the labelled units (numeric or logical).

- pi:

  Optional probability with which each labelled unit was chosen for
  labelling, in (0, 1\].

- conf:

  Confidence level.

- tune:

  `TRUE` to tune lambda (PPI++). `FALSE` fixes it at 1.

- cluster:

  `NULL`, or the cluster of every unit: the unlabelled units first, in
  the order of `yhat_unlabelled`, then the labelled ones, in the order
  of `y_labelled` (`N + n` values, no `NA`). At least two clusters.

## Value

A one-row data frame: `estimate`, `se`, `lower`, `upper`, `n`
(labelled), `N` (unlabelled), `lambda`, `method` (`"ppi"`, `"ppi++"`,
`"dsl"` or `"dsl tuned"`) and `note` (`NA`, or why the interval is not
the normal one). With `cluster`, the method ends in `" clustered"` and a
`clusters` column gives C.

## Details

With `tune = FALSE` this is the prediction-powered inference (PPI)
estimator:

    estimate = mean(yhat_U) + mean(y_L - yhat_L)
    variance = var(yhat_U) / N + var(y_L - yhat_L) / n

where U are the `N` unlabelled units and L the `n` labelled ones. The
second term (the rectifier) removes the predictions' bias.

With `tune = TRUE` (PPI++) the predictions are scaled by lambda:

    estimate = mean(y_L) + lambda * (mean(yhat_U) - mean(yhat_L))
    lambda   = cov(y_L, yhat_L) / ((1 + n / N) * var(yhat_L))

clipped to `[0, 1]`. lambda = 0 is the mean of the labelled units alone
and lambda = 1 the untuned estimator, so tuning never does worse than
either in large samples: poor predictions get little weight.

If `pi` is given and varies, the labelled units were drawn with unequal
probabilities from the whole set (U and L together, N + n units), and
the rectifier is inverse-probability weighted as in design-based
supervised learning. Each unit gets the pseudo-outcome

    ytilde_i = lambda * yhat_i + R_i * (y_i - lambda * yhat_i) / pi_i

with R_i = 1 for labelled units, and the estimate is the mean of ytilde
over all N + n units with variance var(ytilde) / (N + n). Tuning chooses
the lambda in `[0, 1]` that minimises that variance. Equal `pi` gives
the unweighted form above.

The interval is normal: estimate +/- z \* se. When the standard error is
0, as when every labelled unit is right and the predictions do not vary
either, that would be a point, which reads as certainty. If the labels
are 0 or 1 and the estimate is their plain mean (lambda is 0, equal
`pi`, no clusters), the interval is then the Wilson interval of the
labels. Otherwise it is `NA`. `se` is `NA` in both cases and `note` says
which. With few labels and a rate near 0 or 1 the normal interval is too
narrow even when it is not a point. It is then also not held to the
range of the outcome: a bound of a rate can be below 0 or above 1. It is
returned as computed, as in the authors' own software, since a bound cut
to 1 would hide that the approximation is poor there. Take such an
interval as a sign that more labels are needed.

**Clustered units.** Units that share a cluster (questions on one
document, tasks from one repository) are not independent, and treating
them as independent gives an interval that is too narrow. With `cluster`
the standard error is cluster-robust: each cluster's contribution to the
estimate is summed first, and the variance is C / (C - 1) times the sum
of their squares over the C clusters (the linearised form the cluster
bootstrap of
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
uses), with t quantiles on C - 1 degrees of freedom. A cluster may hold
both labelled and unlabelled units. lambda is tuned as without clusters.

## References

Angelopoulos, A. N., Bates, S., Fannjiang, C., Jordan, M. I. and Zrnic,
T. (2023). Prediction-powered inference. *Science*, 382(6671), 669-674.
[doi:10.1126/science.adi6000](https://doi.org/10.1126/science.adi6000)

## See also

[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Appendix: the statistics underneath"

Other statistics:
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md),
[`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md)

## Examples

``` r
set.seed(2)
truth <- rbinom(2100, 1, 0.3)
# A judge that is right 85% of the time.
judged <- ifelse(runif(2100) < 0.85, truth, 1 - truth)
lab <- 1:100
hr_ppi(judged[-lab], judged[lab], truth[lab])
#>   estimate         se     lower     upper   n    N  lambda method note
#> 1 0.318293 0.03625286 0.2472387 0.3893473 100 2000 0.59236  ppi++ <NA>
hr_ppi(judged[-lab], judged[lab], truth[lab], tune = FALSE)
#>   estimate         se     lower     upper   n    N lambda method note
#> 1    0.324 0.04142234 0.2428137 0.4051863 100 2000      1    ppi <NA>
# Units in 70 clusters of 30: the clustered interval is honest about it.
doc <- rep(1:70, each = 30)
hr_ppi(judged[-lab], judged[lab], truth[lab], cluster = c(doc[-lab], doc[lab]))
#>   estimate         se     lower     upper   n    N  lambda          method note
#> 1 0.318293 0.03007182 0.2583014 0.3782847 100 2000 0.59236 ppi++ clustered <NA>
#>   clusters
#> 1       70
```
