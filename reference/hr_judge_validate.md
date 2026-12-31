# Validate a judge against blind human labels

Compares a judge's binary decisions with blind human labels on the same
items and records how far they agree, for one judge configuration.
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
scores with a judge only when such a record exists for its configuration
and `hr_judge_valid()` says it still holds.

## Usage

``` r
hr_judge_validate(
  judge_config,
  labels,
  n_pos_min = 50,
  n_neg_min = 50,
  positive = NULL,
  B = 2000,
  conf = 0.95,
  seed = 1,
  task = NULL,
  inclusion_prob = NULL,
  ceiling = NULL,
  registration = NULL,
  cluster = NULL
)

hr_judge_valid(validation, judge_config)

# S3 method for class 'hr_judge_validation'
print(x, ...)
```

## Arguments

- judge_config:

  An
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md).

- labels:

  A data frame with one row per item and the columns

  `judge`

  :   The judge's decision: `positive` or another value, `NA` when it
      was unresolved or failed.

  `human`

  :   The blind human label on the same scale; rows with `NA` or a blank
      are left out. Labels given as grades that are not among the
      configuration's grades count as negative, with a warning.

  `consistent`

  :   Optional. `FALSE` where the judge's verdict changed with the
      order.

  `outcome`

  :   Optional, used when `consistent` is absent: the judgement's
      outcome; `"unresolved"` marks an inconsistent item and `"failed"`
      an item with no swap check. With neither column, every `NA` in
      `judge` is taken as inconsistent.

  `config_hash`

  :   Optional. If given, every row must carry the configuration's hash:
      labels on another configuration's outputs are refused.

  Columns are matched by their exact names, and other columns are
  ignored: a column named `consistently_long` is not read as
  `consistent`.

- n_pos_min, n_neg_min:

  The fewest human-positive and human-negative items accepted; 50 or
  more.

- positive:

  The value of `judge` and `human` that counts as positive. Both columns
  must be on one scale: when no resolved `judge` value occurs in `human`
  (logical judge calls beside `"pass"`/`"fail"` labels, say), the call
  stops with `gr_bad_setting`. `NULL` (the default) takes the
  configuration's positive grade (such as `"pass"`), or every pass level
  of its rubric object, when the configuration is in mode `"grade"` and
  the `judge` or `human` column holds text, and `TRUE` otherwise. With a
  rubric object, a numeric column holds grades too, so integer grades
  read back with
  [`utils::read.csv()`](https://rdrr.io/r/utils/read.table.html) count
  every pass level as positive.

- B:

  Bootstrap resamples for the kappa interval.

- conf:

  Confidence level of every interval.

- seed:

  Seed for the bootstrap.

- task:

  Optional. One string naming the task the labels come from, stored in
  the record and printed. `hr_judge_valid()` does not compare it with
  anything: a record made on one task is accepted on another.

- inclusion_prob:

  Optional. The inclusion probability of each row of `labels`, in (0,
  1\], as
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  draws them. See "Weighted samples".

- ceiling:

  Optional. An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table of people's scores that holds the double-labelled items, on the
  scale of `labels`. See "Human ceiling".

- registration:

  Optional. The
  [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  made before the labelling. Its `record_sha256` is stored in the record
  as `registration_sha256`, so
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  can tell whether it is given the registration the record was made
  under. If `labels` carries the import time of its scores, as
  [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  gives it, the record keeps it too, as `labels_imported_utc`, so
  admission can tell whether the registration came first. Without
  `registration` the record keeps no import time.

- cluster:

  Optional. The cluster of each row of `labels`, such as the document or
  repository an item comes from, with no `NA`. Items from one cluster
  are not independent, and intervals that treat them as independent are
  too narrow. With `cluster` the record gains `clustered`: kappa,
  sensitivity and specificity with percentile intervals from a bootstrap
  that resamples whole clusters (`B` resamples, `seed`), and the number
  of clusters. A statistic that is the same in every resample, such as
  the sensitivity of a judge with no misses, has `NA` bounds: the
  bootstrap gives no interval there. The other fields, and `hash`, which
  covers the fields from `config_hash` to `validated_at`, are as without
  it.
  [`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  writes `clustered` to the file, so a record made with `cluster` has a
  different `record_sha256` from one made without it.

- validation:

  An `hr_judge_validation`.

- x:

  An `hr_judge_validation`.

- ...:

  Ignored.

## Value

`hr_judge_validate()` returns an object of class `hr_judge_validation`:
a list of `config_hash`, `config` (the keyed parts), `n` (items with a
human label), `n_pos`, `n_neg`, `n_unresolved`, `n_dropped` (rows
without a human label), `kappa`, `sensitivity` and `specificity`
(one-row data frames: `estimate`, `lower`, `upper`, and `n` for the
rates), `sens_halfwidth`, `swap_inconsistency` (`x`, `n`, `estimate`,
`lower`, `upper`), `agreement` (the
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
object), `conf`, `validated_at` (UTC), `B`, `seed`, `n_pos_min`,
`n_neg_min`, `positive` (the value or values counted as positive, after
the default is resolved), `labels_sha256` (the SHA-256 of the label
table, see "Label table"), `task` when given, `sensitivity_weighted` and
`specificity_weighted` when the inclusion probabilities vary (one-row
data frames: `estimate`, `lower`, `upper` and `n`), with `ceiling`
`ceiling_design`, `n_ceiling`, `ceiling_raters` and `human_kappa` or
`human_alpha` (one-row data frames: `estimate`, `lower` and `upper`),
`clustered` with `cluster` (a data frame: `statistic`, `estimate`,
`lower`, `upper` and `clusters`), `registration_sha256` with
`registration`, and with it `labels_imported_utc` when `labels` carries
an `imported_utc` attribute (as
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
gives it, from the scores), `origin` (`"session"`) and `hash`. `hash`
covers the fields from `config_hash` to `validated_at`, as it did before
the fields after `validated_at` were added. `hr_judge_valid()` returns
`TRUE` or `FALSE`.

## Details

The record gives, over every item with a human label:

- Cohen's kappa between judge and human, with a percentile bootstrap
  interval, and the full
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  set beside it (kappa is never read alone);

- sensitivity (the share of human positives the judge called positive)
  and specificity, with Wilson intervals, and the half-width of the
  sensitivity interval;

- the swap-inconsistency rate: the share of judged items whose verdict
  changed with the presentation order, with a Wilson interval (`NA` for
  a one-order judge). Swap inconsistency measures position bias.

At least 50 human-positive and 50 human-negative items are required, and
a smaller sample is refused with an error of class
`hr_judge_too_few_labels`. A bare total is not enough: at 10% prevalence
100 labels hold 10 positives, and the sensitivity interval is then about
plus or minus 0.3. The minimums cannot be set below 50.

Items the judge left unresolved or failed on (`judge` is `NA`) are
scored as the judge not calling them positive, which is how
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
counts them: an unresolved verdict is a wrong run there. Kappa,
sensitivity and specificity therefore describe the judge as the scorer
uses it, and items the judge cannot settle lower them rather than drop
out. The rates' denominators are the class sizes the minimums are
checked against. These items also count in the swap-inconsistency rate
and are reported in `n_unresolved`.

The record is keyed by the configuration's hash. `hr_judge_valid()` is
`FALSE`, with the reason in `attr(, "reason")`, when the configuration
differs in any keyed part (model, mode, rubric, the package's prompt,
schema, orders, aggregation, positive grade), or when the record was
changed after it was made. For a record made in your session, that check
covers the fields `hash` covers: the configuration, the statistics,
`conf` and `validated_at`, not `B`, `seed`, the minimums, `positive`,
`labels_sha256` or `task`. A record read from a file with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
has `origin = "file"`. `hr_judge_valid()` checks it by its
`record_sha256` in place of `hash`, since JSON does not keep the R types
`hash` covers, and then compares its `config_hash` with the
configuration's hash in the same way. Printing a record shows its
origin, its task, the start of its `labels_sha256` and the start of the
`record_sha256` its file has, or would have once saved.

Validation is binary. A judge built from an ordinal
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
is validated on the collapse of its levels to positive (the rubric's
`pass_levels`) and negative (every other level): the record's `positive`
and `config$pass_levels` name the positive levels, and the print says
the scale was collapsed. Agreement on the full ordinal scale is not
measured.

Register the agreement a given use needs before labelling, with
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md):
for example lower bounds on sensitivity and specificity and a
swap-inconsistency rate of at most 10%. This function measures;
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
reads the record against the registration and says whether the judge is
admitted.

## Label table

`labels_sha256` is the SHA-256 of the label table as canonical JSON (see
"Files harnessr writes" in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)):
one object holding each of the columns `judge`, `human`, `consistent`,
`outcome` and `config_hash` that `labels` has, each as an array of its
values in row order, rows without a human label included. Other columns
are left out. A factor is written as its text, so `TRUE` and `"TRUE"`
are different values but a factor and a character column with the same
text are not.
[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
compares it with a table you are given.

## Weighted samples

A review sample that gives some strata a larger share than others (an
equal allocation, or one weighted to the judge's rare verdicts) holds
each item with its own probability. The Wilson intervals count every
labelled item once, so they describe the sample. With `inclusion_prob`
the record also holds `sensitivity_weighted` and `specificity_weighted`:
the design-weighted ratio estimates of
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
(`estimand = "ratio"`), with a bootstrap interval under `B`, `conf` and
`seed`, which estimate the rates over the population the sample was
drawn from. The print labels them as weighted. When the judge is right,
or wrong, on every item of a class, every bootstrap replicate is the
same and the interval would have no width; the record then holds the
Wilson interval at the class's effective sample size,
`sum(w)^2 / sum(w^2)` with `w = 1 / inclusion_prob`.

Constant probabilities weight every item alike, so the weighted ratios
equal the plain rates and the record is the one made without
`inclusion_prob`. A probability of `NA` marks a row from outside a
probability sample, such as an item a signal routed to a person, and is
refused with an error of class `hr_judge_triage_sample`: such labels can
show how a judge does on hard items, but they cannot be weighted to the
population.

## Human ceiling

A claim that a judge can stand in for people needs to know how well
people agree with each other, the ceiling a judge is compared with.
`ceiling` holds people's scores; the items two or more raters scored are
the double-labelled subset, and items one rater scored are ignored. Each
score is collapsed to positive or negative as `labels` is (one of
`positive`, or of the rubric's pass levels), so the ceiling and the
judge's kappa are on one binary scale. The two kappas still use
different labels and items: the judge's `kappa` is against the `human`
column over every labelled item, often a consensus or adjudicated label,
and the human kappa is one rater against the other on the
double-labelled items. Agreement with a cleaned consensus label is
usually higher than agreement between two people.

- When one fixed pair of raters scored every double-labelled item, the
  record gains `human_kappa`, Cohen's kappa between the two with a
  bootstrap interval under `B`, `conf` and `seed`, from
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md).

- When the raters rotate (a different pair on some items, or three or
  more on one), no kappa between one pair exists. The record gains
  `human_alpha`, Krippendorff's alpha among all of them, and the print
  labels it as alpha and says the ceiling is not tested.

Either way the record gains `ceiling_design` (`"fixed pair"` or
`"rotating"`), `n_ceiling` (double-labelled items) and `ceiling_raters`
(the pair, or every rater of the subset, in the order they first
appear). Fewer than 30 double-labelled items are refused with an error
of class `hr_judge_ceiling_too_small`. Under 50, the size the ceiling
design asks for, the print flags the ceiling and shows the width of its
interval: about plus or minus 0.2 even at 50. With a rubric
configuration the scores must carry the same `rubric_sha256`, or the
call stops with `hr_scores_rubric_mismatch`.

## References

Cohen, J. (1960). A coefficient of agreement for nominal scales.
*Educational and Psychological Measurement*, 20(1), 37-46.
[doi:10.1177/001316446002000104](https://doi.org/10.1177/001316446002000104)

Hayes, A. F. and Krippendorff, K. (2007). Answering the call for a
standard reliability measure for coding data. *Communication Methods and
Measures*, 1(1), 77-89.
[doi:10.1080/19312450709336664](https://doi.org/10.1080/19312450709336664)

Wilson, E. B. (1927). Probable inference, the law of succession, and
statistical inference. *Journal of the American Statistical
Association*, 22(158), 209-212.
[doi:10.1080/01621459.1927.10502953](https://doi.org/10.1080/01621459.1927.10502953)

## See also

[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Validating a judge"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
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
set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
judge <- ifelse(runif(120) < 0.9, human, !human)
judge[c(5, 70)] <- NA   # two items unresolved
v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200)
v
#> <hr_judge_validation> config 76e45eaf9cc6 (grade, mock-model)
#>   origin: session, record_sha256 435e3578709d
#>   task: not given, labels_sha256 882720647ca0
#>   items: 120 labelled (60 positive, 60 negative), 2 unresolved, 0 dropped
#>   kappa:       0.850 [0.750, 0.950]
#>   sensitivity: 0.933 [0.841, 0.974], n = 60, half-width 0.067
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.017 [0.005, 0.059], 2 of 120
hr_judge_valid(v, cfg)
#> [1] TRUE
# A new rubric voids the record.
cfg2 <- hr_judge_config("mock-model", "Is the response right?", mode = "grade")
hr_judge_valid(v, cfg2)
#> [1] FALSE
#> attr(,"reason")
#> [1] "the judge configuration changed since validation (rubric)"
```
