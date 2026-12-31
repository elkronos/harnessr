# Judge-scored accuracy corrected with human labels

A judge's own errors bias its accuracy figures. Given the judge's score
on every item and human labels on a sample of them, `hr_judge_ppi()`
returns the prediction-powered estimate of the human-scored mean,
through
[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md):

    estimate = mean(judge on unlabelled) + mean(human - judge on labelled)

with PPI++ tuning by default.

## Usage

``` r
hr_judge_ppi(
  judge_scores,
  human_labels,
  inclusion_prob = NULL,
  conf = 0.95,
  tune = TRUE,
  cluster = NULL
)
```

## Arguments

- judge_scores:

  The judge's score for every item, numeric or logical (1 or `TRUE` for
  right), no `NA`.

- human_labels:

  The human score on the same scale, the same length, `NA` on the items
  no person labelled.

- inclusion_prob:

  `NULL`, or the probability with which each item was chosen for human
  labelling: one per item, or one per labelled item in the order the
  labelled items have in `human_labels`.

- conf:

  Confidence level.

- tune:

  `TRUE` to tune lambda (PPI++); see
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md).

- cluster:

  `NULL`, or the cluster of every item (such as its document or
  repository), one per item, for a cluster-robust interval; see
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md).

## Value

The one-row data frame of
[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
its `note` included, with `judge_mean`, the uncorrected mean of
`judge_scores`, added.

## Details

If `inclusion_prob` varies, the labelled items were drawn with unequal
probabilities and the correction is inverse-probability weighted, the
design-based supervised learning form:

    estimate = mean over all items of
               lambda * judge_i + R_i * (human_i - lambda * judge_i) / pi_i

with R_i = 1 for labelled items. Equal probabilities give the plain
form.

The interval is a normal approximation and needs enough labelled items
in every inclusion stratum. Small inclusion probabilities with few
labels give intervals that are too narrow: with about 150 labels drawn
at 0.05 and 0.4, a nominal 95% interval covered the true mean about 91%
of the time in simulation. A bound can lie below 0 or above 1 when the
mean is near the end of the scale, and is returned as computed (see
[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)).

## References

Angelopoulos, A. N., Bates, S., Fannjiang, C., Jordan, M. I. and Zrnic,
T. (2023). Prediction-powered inference. *Science*, 382(6671), 669-674.
[doi:10.1126/science.adi6000](https://doi.org/10.1126/science.adi6000)

## See also

[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Scoring with a judge"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md),
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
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
set.seed(7)
truth <- rbinom(1000, 1, 0.6)
# A lenient judge: it passes 30% of wrong answers.
judge <- ifelse(truth == 1, rbinom(1000, 1, 0.95), rbinom(1000, 1, 0.3))
human <- rep(NA, 1000)
lab <- sample(1000, 150)
human[lab] <- truth[lab]
hr_judge_ppi(judge, human)
#>    estimate         se     lower     upper   n   N    lambda method note
#> 1 0.5668593 0.03135783 0.5053991 0.6283196 150 850 0.6349485  ppi++ <NA>
#>   judge_mean
#> 1      0.698
```
