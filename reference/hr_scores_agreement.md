# Agreement between the raters of human scores

`hr_scores_agreement()` computes Krippendorff's alpha between the raters
of an
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
table, with
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
on the matrix
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
builds. Every rule of
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
holds: below 30 pairable items alpha is `NA` and percent agreement is
reported in its place, and an item one rater scored is left out.

## Usage

``` r
hr_scores_agreement(scores, level = NULL, ...)
```

## Arguments

- scores:

  An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table with at least two raters.

- level:

  `NULL`, or the level of measurement: `"nominal"`, `"ordinal"`,
  `"interval"` or `"ratio"`.

- ...:

  Other arguments to
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
  by name: `B`, `conf` and `seed`.

## Value

An `hr_agreement` object of type `"coders"`, as
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
returns.

## Details

With `level = NULL` the level comes from the scale of `scores`: the
rubric's scale (`"nominal"` or `"ordinal"`) for a rubric, `"interval"`
for `"numeric"`, and `"nominal"` otherwise. At the ordinal level, scores
on a rubric or a list of allowed values are ranked in the order of its
levels or values. At the interval and ratio levels, scores on a rubric
or a list of allowed values are read as numbers when every level or
value is one, as with `scale = 1:5`.

## See also

[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Views of the scores"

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
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md),
[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
set.seed(2)
truth <- sample(c("pass", "fail"), 40, replace = TRUE)
other <- ifelse(truth == "pass", "fail", "pass")
rater <- function(p) ifelse(runif(40) < p, truth, other)
long <- data.frame(item_id = rep(sprintf("q%02d", 1:40), 3),
                   rater_id = rep(c("ana", "ben", "cy"), each = 40),
                   value = c(rater(0.95), rater(0.9), rater(0.85)))
s <- hr_scores(long, scale = c("pass", "fail"))
hr_scores_agreement(s, B = 200)
#> <hr_agreement> 3 coders, nominal, 40 pairable item(s)
#> 
#> Coincidence matrix:
#>      fail pass
#> fail   56   12
#> pass   12   40
#> 
#>             statistic estimate se lower upper
#>     percent agreement    0.800 NA    NA    NA
#>  Krippendorff's alpha    0.596 NA 0.384 0.769
#> 
#> Intervals at 95%; bootstrap B = 200, seed 1.
```
