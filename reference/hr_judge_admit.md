# Admit a validated judge for a claim

`hr_judge_admit()` reads a validation record from
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
against registered thresholds and says whether the judge is admitted for
the claim, with a reason for each condition. It reads the record and
never changes it.

## Usage

``` r
hr_judge_admit(
  validation,
  registration = NULL,
  alt_test = NULL,
  ...,
  clustered = TRUE
)

# S3 method for class 'hr_judge_admission'
as_json(x, pretty = TRUE, ...)

# S3 method for class 'hr_judge_admission'
print(x, ...)
```

## Arguments

- validation:

  An `hr_judge_validation`, made in the session or read from a file.

- registration:

  An
  [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
  or `NULL` to give the thresholds in `...`.

- alt_test:

  For the `alt_test` route, an
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  result.

- ...:

  Without `registration`, the thresholds, named as in
  [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md):
  `sens_min` and `spec_min` (required), `swap_max` and `kappa_margin`
  (0.10 each by default), `claim`, `route`, `alt_epsilon` and `alt_q`.
  With `registration`, nothing.

- clustered:

  `TRUE` (the default) reads the record's cluster bootstrap intervals
  for sensitivity and specificity where it holds them. `FALSE` reads the
  Wilson or design-weighted intervals alone, as before the cluster
  bootstrap intervals were read. Name it in full.

- x:

  An `hr_judge_admission`.

- pretty:

  For
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  `TRUE` to indent the text.

## Value

An object of class `hr_judge_admission`: a list of `admitted` (`TRUE` or
`FALSE`), `claim`, `route` (`NULL` for a scoring claim), `thresholds` (a
list of the four), `thresholds_from` (`"registration"` or
`"arguments"`), `timing` (`"registered"` or `"post hoc"`),
`timing_reason`, `conditions` (a data frame with one row per condition:
`condition`, `result` (`"pass"`, `"fail"` or `"not tested"`), `value`,
`threshold` and `reason`), `routes` (what the record's design supports
for a replacement claim, one line per route), `config_hash`,
`validation_hash`, `validation_record_sha256`, `registration_sha256`
(`NULL` without a registration), `task` (when the record or registration
names one), `admitted_utc`, `origin` (`"session"`) and `record_sha256`,
the SHA-256 of its canonical JSON as
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes it. [`print()`](https://rdrr.io/r/base/print.html) returns `x`
invisibly.

## Details

Conditions, by claim:

- `sensitivity` and `specificity`: the lower end of the interval must
  reach `sens_min` and `spec_min`. If the record holds design-weighted
  rates (`inclusion_prob` in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)),
  their bootstrap intervals are read in place of the Wilson intervals,
  since they estimate the population the sample was drawn from. If the
  record holds cluster bootstrap intervals (`cluster` in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)),
  the smaller of the two lower ends is tested, and the reason names the
  interval read: items from one cluster are not independent, so an
  interval that counts them one by one is too narrow.
  `clustered = FALSE` leaves the cluster bootstrap intervals unread, and
  the reason says so.

- `swap`: the swap-inconsistency rate must be at most `swap_max`. A
  one-order judge has no swap check, and the condition fails as not
  tested.

- For `claim = "replacement"` only, the route:

  - `ceiling`: the judge's kappa with people must be at least the human
    kappa minus `kappa_margin`. A record without a ceiling, with raters
    that rotate (alpha, not kappa), or with a kappa that is `NA` leaves
    the condition not tested. The two kappas differ in labels and items.
    The judge's is against the `human` column over every labelled item,
    and that column is often a consensus or adjudicated label. The human
    kappa is one rater against the other on the double-labelled items
    only. A cleaned consensus label holds less noise than one person's,
    so the comparison can favour the judge.

  - `alt_test`: `alt_test` must be a passing
    [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md).
    Without one the condition is not tested, and the reason says how
    many raters the record's ceiling holds when that is fewer than the 3
    the test needs. A larger `epsilon` or `q` makes that test easier to
    pass, and both are chosen when it is run. So a test run at an
    `epsilon` above the registered `alt_epsilon`, or at a `q` above the
    registered `alt_q`, leaves the condition not tested. Without a
    registered value the limits are the rule of thumb for the test's
    `expertise` (0.2 for experts, 0.15 for skilled annotators, 0.1 for
    crowd workers) and a `q` of 0.05. An
    [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
    result names neither the judge nor the labels it was run on, so
    admission cannot check that it tested this judge, and the reason
    says so. Its figures are checked against each other (`passed`
    against `omega`, `omega` against the annotators' adjusted p-values
    and `q`); a result that no longer agrees with itself is refused.

A `"scoring"` claim checks the first three only and needs no ceiling.
The judge is admitted when every condition passes; a condition not
tested does not pass.

Thresholds come from `registration`, or from `...` when there is none.
Thresholds given in `...` are labelled post hoc, since they were chosen
with the record at hand. The same label goes on a registration made
after the scores were imported (the record's `labels_imported_utc`) or
after the record was made (`validated_at`), and one other than the
registration the record was made under (`registration_sha256`). The
record keeps the import time only when
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
was given the registration; a registration given only here is compared
with `validated_at` alone. The label records which came first; it cannot
stop a user who registers after looking at the labels.

## Errors

A record changed after it was made or read stops with
`hr_judge_validation_hash_mismatch`, and a changed registration with
`hr_judge_registration_hash_mismatch`. Thresholds in both `registration`
and `...`, in neither, or an unknown name in `...` stop with class
`gr_bad_setting`. An `alt_test` whose figures no longer agree with each
other stops with class `hr_alt_test_inconsistent`.

## See also

[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Admission"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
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
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                       mode = "grade")
reg <- hr_judge_registration(sens_min = 0.75, spec_min = 0.70)
set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
judge <- ifelse(runif(120) < 0.9, human, !human)
v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200,
                       registration = reg)
hr_judge_admit(v, reg)
#> <hr_judge_admission> admitted for a scoring claim
#>   thresholds: registered (from the registration); the registration was made at 2026-12-31T16:26:29.261Z, before the record (2026-12-31T16:26:29.279Z); the record has no import time for its scores, so its order against labelling is not shown
#>   record: config 76e45eaf9cc6, record_sha256 8501b52548c6
#>   sensitivity pass       lower bound of the Wilson interval 0.863 is at or above 0.75
#>   specificity pass       lower bound of the Wilson interval 0.819 is at or above 0.70
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   Routes the record supports for a replacement claim:
#>     ceiling: not measured (the record has no `ceiling`)
#>     alternative annotator test: needs 3 or more annotators with 30 or more items each

# The same thresholds given here are post hoc.
hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70)
#> <hr_judge_admission> admitted for a scoring claim
#>   thresholds: post hoc (from the arguments); the thresholds were given to hr_judge_admit(), with the record at hand
#>   record: config 76e45eaf9cc6, record_sha256 8501b52548c6
#>   sensitivity pass       lower bound of the Wilson interval 0.863 is at or above 0.75
#>   specificity pass       lower bound of the Wilson interval 0.819 is at or above 0.70
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   Routes the record supports for a replacement claim:
#>     ceiling: not measured (the record has no `ceiling`)
#>     alternative annotator test: needs 3 or more annotators with 30 or more items each

# A replacement claim needs the human ceiling, which this record lacks.
hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70, claim = "replacement")
#> <hr_judge_admission> not admitted for a replacement claim by the ceiling route
#>   thresholds: post hoc (from the arguments); the thresholds were given to hr_judge_admit(), with the record at hand
#>   record: config 76e45eaf9cc6, record_sha256 8501b52548c6
#>   sensitivity pass       lower bound of the Wilson interval 0.863 is at or above 0.75
#>   specificity pass       lower bound of the Wilson interval 0.819 is at or above 0.70
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   ceiling     not tested the record has no human ceiling: validate with `ceiling`, people's scores on double-labelled items
#>   Routes the record supports for a replacement claim:
#>     ceiling: not measured (the record has no `ceiling`)
#>     alternative annotator test: needs 3 or more annotators with 30 or more items each
```
