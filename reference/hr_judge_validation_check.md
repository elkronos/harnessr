# Check a shared validation record against its label table

Recomputes a validation record's figures from the label table it says it
was made from, and compares them with the record. It makes no model
calls. Use it on a record someone sent you with their labels: it shows
whether those labels give those figures.

## Usage

``` r
hr_judge_validation_check(record, labels, tolerance = 0.01)

# S3 method for class 'hr_judge_validation_check'
print(x, ...)
```

## Arguments

- record:

  An `hr_judge_validation`, made in this session or read with
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md).

- labels:

  The label table, a data frame with the columns
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  reads (`judge`, `human` and optionally `consistent`, `outcome` and
  `config_hash`), in the record's row order.

- tolerance:

  The distance each end of the kappa interval may move, since a
  bootstrap can differ between R versions. 0.01 by default.

- x:

  An `hr_judge_validation_check`.

- ...:

  Ignored.

## Value

An object of class `hr_judge_validation_check`: a list of `ok` (`TRUE`
when every compared value matches, `labels_sha256` included, so a table
that gives every figure but hashes differently has `ok = FALSE`),
`labels_sha256` (a list of `record`, `labels` and `ok`), `checks` (a
data frame with one row per figure: `field`, `record`, `labels`,
`tolerance` and `ok`, `NA` when not compared) and `note`, a reason when
the table could not be scored, else `NA`.
[`print()`](https://rdrr.io/r/base/print.html) returns `x` invisibly.

## Details

The check compares:

- `labels_sha256` with the SHA-256 of `labels` (see "Label table" in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)),
  exactly;

- the counts `n`, `n_pos`, `n_neg`, `n_unresolved` and `n_dropped`, and
  the swap-inconsistency count and its denominator, exactly;

- the point estimates of kappa, sensitivity, specificity and swap
  inconsistency, and the Wilson intervals of the three rates, within
  1e-9, since they involve no random draw;

- the kappa interval within `tolerance`, when the record stores `B` and
  `seed`: the bootstrap is run again with them. Without them the
  interval is not checked and its rows say `NA`.

`validated_at` and `hash` are not compared: they say when and in which
session the record was made, which a label table cannot show.

A match shows that the labels give the figures. It does not show that a
judge gave the `judge` column or that people gave the `human` column:
anyone can write a table and a record that agree. It does not stand in
for
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
and
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
still refuses a record read from a file after a passing check.

## Errors

A record changed after it was made or read is refused with
`hr_judge_validation_hash_mismatch`. A label table with too few labels
per class is not an error: the result has `ok = FALSE` and says why in
`note`.

## See also

[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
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
cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                       mode = "grade")
set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
labels <- data.frame(judge = ifelse(runif(120) < 0.9, human, !human), human = human)
v <- hr_judge_validate(cfg, labels, B = 200)
path <- tempfile(fileext = ".json")
hr_judge_validation_save(v, path)
shared <- hr_judge_validation_read(path)
hr_judge_validation_check(shared, labels)
#> <hr_judge_validation_check> the labels give the record's figures
#>   labels_sha256: matches (bab2912e0127)
#>   A match shows the labels give these figures, not who made the labels.

# One label changed.
labels$human[1] <- !labels$human[1]
hr_judge_validation_check(shared, labels)$ok
#> [1] FALSE
unlink(path)
```
