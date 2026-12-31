# Human labels beside a judge's, for validating the judge

`hr_scores_judge_labels()` pairs a judge's verdict on each item with the
consensus of people's scores on the same item, in the table
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
takes: columns `judge`, `human`, `consistent` and `config_hash`, after
`item_id`.

## Usage

``` r
hr_scores_judge_labels(scores, judged, consensus = "majority", judge_config)
```

## Arguments

- scores:

  An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table of the people's scores.

- judged:

  The judge's verdicts: a list of
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  results named by item id, or a data frame with columns `item_id` and
  `judge` and, when you have them, `consistent` (`FALSE` where the
  verdict changed with the order), `outcome` (as
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  reports it) and `config_hash`. From a list, `judge` is each result's
  `value`, `consistent` is `TRUE` for `"answered"`, `FALSE` for
  `"unresolved"` and `NA` for `"failed"`, and `config_hash` is each
  result's. Each item at most once.

- consensus:

  The rule for
  [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  (`"majority"`, `"unanimous"` or `"adjudicated"`), or an
  `hr_scores_consensus` table built from `scores`, such as one with an
  adjudication. Its items, raters, values and scale must be those of
  `scores`, in any order: a table with some rows left out counts as
  other scores.

- judge_config:

  The
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  the verdicts were made under. Required: a verdict carries its
  configuration's `config_hash` but not its `rubric_sha256`, so the
  rubric check needs the configuration itself. Rows whose `config_hash`
  is missing get its hash.

## Value

A data frame with one row per item of `judged`, in its order, and the
columns `item_id`, `judge`, `human`, `consistent` (when `judged` is a
list or has a `consistent` or `outcome` column) and `config_hash`.
Attributes: `rule` (the consensus rule), `conflicts` (judged items whose
raters were left in conflict), `unscored` (judged items no one scored),
`not_judged` (scored items the judge did not judge), `rubric_check`
(`"matched"` or `"none"`) and `imported_utc`, the time `scores` was
made, which
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
keeps in its record.

## Details

The human label is the item's value in
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
under `consensus`. An item left `NA` there, or not scored at all, has
`human` `NA`, and
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
leaves it out and counts it in `n_dropped`.

A judge configuration with a rubric object grades against that rubric,
so people's scores must be on the same rubric: `scores` must carry the
configuration's `rubric_sha256`. Scores on another rubric, or on a scale
that is not a rubric, are refused. A configuration with a string rubric
has no `rubric_sha256`, so the scores cannot be checked against it. Then
the scores are accepted, the `rubric_check` attribute is `"none"` and a
message of class `hr_scores_no_rubric_check` says no rubric check was
possible.

## Errors

Scores whose `rubric_sha256` is missing or differs from a rubric
configuration's are refused with class `hr_scores_rubric_mismatch`.
`judged` of the wrong form, or naming an item twice, and a consensus
table built from other scores are refused with class `gr_bad_setting`.

## See also

[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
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
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
r <- hr_rubric("Does the response give the reference's answer?")
cfg <- hr_judge_config("mock-judge", r, mode = "grade")
set.seed(5)
ids <- sprintf("q%03d", 1:120)
truth <- rep(c("pass", "fail"), 60)
long <- data.frame(item_id = rep(ids, 2), rater_id = rep(c("ana", "ben"), each = 120),
                   value = c(truth, ifelse(runif(120) < 0.95, truth, rev(truth))))
s <- hr_scores(long, scale = r)
verdicts <- data.frame(item_id = ids,
                       judge = ifelse(runif(120) < 0.9, truth, rev(truth)))
labels <- hr_scores_judge_labels(s, verdicts, judge_config = cfg)
head(labels)
#>   item_id judge human
#> 1    q001  pass  pass
#> 2    q002  pass  fail
#> 3    q003  pass  pass
#> 4    q004  fail  fail
#> 5    q005  pass  pass
#> 6    q006  fail  fail
#>                                                        config_hash
#> 1 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
#> 2 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
#> 3 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
#> 4 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
#> 5 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
#> 6 bd2ffa89bd05307a0465e7b7e877543eed62106cfdb36822392db4f1fd135c80
hr_judge_validate(cfg, labels, B = 200)
#> <hr_judge_validation> config bd2ffa89bd05 (grade, mock-judge)
#>   origin: session, record_sha256 2934bd0497b0
#>   task: not given, labels_sha256 a0ce1ac43c1b
#>   items: 113 labelled (57 positive, 56 negative), 0 unresolved, 7 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.823 [0.716, 0.929]
#>   sensitivity: 0.947 [0.856, 0.982], n = 57, half-width 0.063
#>   specificity: 0.875 [0.764, 0.938], n = 56
#>   swap inconsistency: 0.000 [0.000, 0.033], 0 of 113

# A configuration with a string rubric cannot be checked against the scores.
plain <- hr_judge_config("mock-judge", "Is the response right?", mode = "grade")
labels <- hr_scores_judge_labels(s, verdicts, judge_config = plain)
#> The judge configuration has a string rubric, so no rubric check was possible: nothing shows the people scored on the scale the judge grades on.
attr(labels, "rubric_check")
#> [1] "none"
```
