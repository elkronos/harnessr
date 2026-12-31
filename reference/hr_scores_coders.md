# Human scores as an items by raters matrix

`hr_scores_coders()` spreads an
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
table into a matrix with one row per item and one column per rater, `NA`
where a rater did not score an item. It is the form
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
takes in `coders`,
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
in `human_labels` and
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
in `coders`.

## Usage

``` r
hr_scores_coders(scores)
```

## Arguments

- scores:

  An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table.

## Value

A matrix with item ids as row names and rater ids as column names:
numbers for scores on the `"numeric"` scale, text otherwise.

## Details

Rows are the items and columns the raters, each in the order they first
appear in `scores`.
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
lists the items in the same order, so its `value` column and this matrix
line up row for row.

## See also

[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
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
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
s <- hr_scores(data.frame(item_id = c("q1", "q1", "q2", "q2", "q3"),
                          rater_id = c("ana", "ben", "ana", "ben", "ben"),
                          value = c("pass", "fail", "pass", "pass", "fail")),
               scale = c("pass", "fail"))
hr_scores_coders(s)
#>    ana    ben   
#> q1 "pass" "fail"
#> q2 "pass" "pass"
#> q3 NA     "fail"
```
