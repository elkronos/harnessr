# Attach a judge validation record to a rubric

Returns the rubric with a validation record added to `validations`, so
that
[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
writes the record into the rubric file beside the rubric it was made
with. A rubric can carry several records, one per judge configuration (a
model, say). A record never makes the rubric itself "validated":
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
decides, for one configuration, at the time you use it.

## Usage

``` r
hr_rubric_attach(rubric, validation)
```

## Arguments

- rubric:

  An
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).

- validation:

  An `hr_judge_validation`, from
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  or
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md).

## Value

The `hr_rubric`, with `validation` appended to `validations`.

## Details

The record must be for a configuration built from this rubric with
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md):
one whose `rubric_sha256` is the rubric's. Another is refused with an
error of class `hr_rubric_mismatch`. A record already attached, with the
same `record_sha256`, is not added twice. `rubric_sha256` covers the
rubric block only, so attaching a record leaves it, and the hash of a
judge configuration built from the rubric, unchanged.

In the file, `validations` is an array of records, each the object a
`"harnessr-judge-validation"` file holds (see
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)).
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads each one with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
so each comes back with `origin = "file"` and its `record_sha256`
checked, and
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
treats it as a record read from a file.

## Errors

A rubric changed after it was built is refused with
`hr_rubric_hash_mismatch`, a record changed after it was made or read
with `hr_judge_validation_hash_mismatch`, and a record for another
rubric with `hr_rubric_mismatch` (and `hr_bad_rubric`).

## See also

[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Sharing a validation record"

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
r <- hr_rubric("Does the response give the reference's answer?",
               anchors = c(pass = "States the same figure as the reference.",
                           fail = "States another figure, or none."))
cfg <- hr_judge_config("mock-model", r, mode = "grade")
set.seed(3)
human <- rep(c("pass", "fail"), c(60, 60))
judge <- ifelse(runif(120) < 0.9, human, ifelse(human == "pass", "fail", "pass"))
v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200)
shared <- hr_rubric_attach(r, v)
identical(shared$rubric_sha256, r$rubric_sha256)
#> [1] TRUE
path <- tempfile(fileext = ".json")
hr_rubric_save(shared, path)
back <- hr_rubric_read(path)
back$validations[[1]]
#> <hr_judge_validation> config 1cd1336f69cd (grade, mock-model)
#>   origin: file, record_sha256 ab45a4d32e92
#>   task: not given, labels_sha256 136262ce7a9c
#>   items: 120 labelled (60 positive, 60 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.867 [0.766, 0.950]
#>   sensitivity: 0.950 [0.863, 0.983], n = 60, half-width 0.060
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.000 [0.000, 0.031], 0 of 120
hr_judge_valid(back$validations[[1]], cfg)
#> [1] TRUE
unlink(path)
```
