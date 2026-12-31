# One label per item from several raters' scores

`hr_scores_consensus()` turns an
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
table into one value per item. An item one rater scored takes that
score, and an item whose raters agree takes the value they gave, unless
you give another in `adjudication`. On a disagreement `rule` decides:
`"majority"` takes the value more than half of the raters gave,
`"unanimous"` gives `NA`, and `"adjudicated"` takes the value you
supply.

## Usage

``` r
hr_scores_consensus(
  scores,
  rule = c("majority", "unanimous", "adjudicated"),
  adjudication = NULL
)

# S3 method for class 'hr_scores_consensus'
print(x, n = 6L, ...)
```

## Arguments

- scores:

  An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table.

- rule:

  The rule that settles a disagreement: `"majority"`, `"unanimous"` or
  `"adjudicated"`.

- adjudication:

  For `rule = "adjudicated"`, the adjudicator's value for each item
  settled: a data frame with columns `item_id` and `value`, or a vector
  named by item id. Each item at most once; `NA` leaves an item
  unsettled. A value must be on the scale of `scores`. `NULL` with the
  other rules.

- x:

  An `hr_scores_consensus` table.

- n:

  The number of rows to show.

- ...:

  Ignored.

## Value

An object of class `hr_scores_consensus`, a data frame with one row per
item, in the order the items first appear in `scores`, and the columns
`item_id`, `value` (the consensus, of the type of `scores$value`, `NA`
when unsettled), `n_raters` (how many raters scored the item),
`consensus_from` (`"one rater"`, `"unanimous"`, `"majority"`,
`"adjudicated"` or `"none"`) and `conflict` (`TRUE` where the raters
disagreed and the rule left `value` `NA`). Attributes: `rule`,
`conflicts` (the number of rows with `conflict = TRUE`), `disagreements`
(the number of items whose raters gave more than one value), `n_items`
(the number of items both counts are of), the `scale`, `rubric_sha256`
and `source_sha256` of `scores`, and `scores_sha256`, a hash of the
items, raters, values and scale read.

## Details

On a disagreement, each rule gives:

- `"majority"`: the value more than half of the item's raters gave. With
  no such value (a tie, or three raters with three values) the item gets
  `NA`.

- `"unanimous"`: `NA`.

- `"adjudicated"`: the value in `adjudication`, or `NA` when it has none
  for the item. It does not fall back on the majority. A value in
  `adjudication` also replaces the value of an item the raters agreed on
  or one rater scored.

An item left `NA` has `conflict = TRUE`, and the `conflicts` attribute
counts such items. An unsettled item is not an error: settle them in
`adjudication`, or leave them out of what you build from the result.

The document layer's
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
settles screening decisions differently. It knows the two levels
`"include"` and `"exclude"`, settles a tie as `"include"` so that a
reference never drops a record half its reviewers kept, and stops on a
disagreement no adjudicator settled. Scores here can be on any scale,
and no level of an arbitrary scale is a safe answer to a tie, so a tie
stays `NA` and is counted.

## Errors

`adjudication` with a rule other than `"adjudicated"`, of the wrong
form, naming an item twice or an item `scores` does not hold, or holding
a value off the scale is refused with class `gr_bad_setting`.

## See also

[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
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
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
s <- hr_scores(data.frame(item_id = rep(c("q1", "q2", "q3"), each = 3),
                          rater_id = rep(c("ana", "ben", "cy"), 3),
                          value = c("pass", "pass", "fail",
                                    "pass", "fail", "unsure",
                                    "fail", "fail", "fail")),
               scale = c("pass", "fail", "unsure"))
hr_scores_consensus(s)
#> <hr_scores_consensus> 3 items, rule "majority"
#>   raters disagreed on 2; 1 left NA as a conflict
#>  item_id value n_raters consensus_from conflict
#>       q1  pass        3       majority    FALSE
#>       q2  <NA>        3           none     TRUE
#>       q3  fail        3      unanimous    FALSE

# q2 has no majority. The adjudicated rule does not use the majority, so give a
# value for each item the raters disagreed on, q1 as well.
hr_scores_consensus(s, "adjudicated", adjudication = c(q1 = "pass", q2 = "fail"))
#> <hr_scores_consensus> 3 items, rule "adjudicated"
#>   raters disagreed on 2; 0 left NA as a conflict
#>  item_id value n_raters consensus_from conflict
#>       q1  pass        3    adjudicated    FALSE
#>       q2  fail        3    adjudicated    FALSE
#>       q3  fail        3      unanimous    FALSE
```
