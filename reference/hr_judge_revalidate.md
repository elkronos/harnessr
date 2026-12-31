# Run a judge again to make a shared validation record your own

Takes a validation record someone shared, usually read with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
and runs your judge on the shared items through your client. Then it
validates the verdicts against the shared human labels with
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
using the record's `B`, `seed`, `n_pos_min`, `n_neg_min`, `conf` and
`task`. What the record says of clusters, weights and a human ceiling
was worked out from data it does not hold, so give `cluster`,
`inclusion_prob` or `ceiling` for a record made with one. Leaving one
out is refused (`gr_bad_setting`) before any request is sent: without
the clusters or the weights the new record would have only the narrower
plain intervals, and
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
could accept on those a judge it refused. The result is a new record
made in your session (`origin = "session"`), which
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
accepts like any record of your own.

## Usage

``` r
hr_judge_revalidate(
  record,
  judge_config,
  items,
  human,
  client,
  governor = NULL,
  draw_index = 0L,
  cluster = NULL,
  inclusion_prob = NULL,
  ceiling = NULL
)
```

## Arguments

- record:

  The shared `hr_judge_validation`.

- judge_config:

  Your
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
  in mode `"grade"`, with the hash the record names.

- items:

  A data frame with one row per item and the character columns
  `response` (what the judge grades) and `reference` (the reference
  answer). A row where either is missing or blank is refused
  (`gr_bad_setting`) before any request is sent: the judge never sees
  such an item, so it says nothing about the judge.

- human:

  The human label for each row of `items`: logical (`TRUE` where the
  person judged the response right), or the grades as text or numbers on
  the configuration's scale. `NA` where no person labelled the item.

- client:

  The `gr_client` the judge calls.

- governor:

  Optional
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  for the judge's requests.

- draw_index:

  Draw index passed to every judge request (see
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)).

- cluster, inclusion_prob:

  The cluster and the inclusion probability of each row of `items`, as
  in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  or `NULL`.

- ceiling:

  An
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table of the double-labelled items, as in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  or `NULL`.

## Value

A new `hr_judge_validation` with `origin = "session"`, as
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
returns, with the judge's `gr_trace` in `attr(, "trace")`. Its label
table holds the new verdicts in `judge`, the outcomes in `outcome` and
`human`.

## Details

The judge must be the same: `judge_config` must have the hash the record
names in `config_hash`, so the same model, rubric, schema, orders and
positive grade. Another configuration is refused with an error of class
`hr_judge_config_mismatch` before any request is sent. The function also
refuses settings
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
would refuse (`B`, `seed`, `conf`, the minimums), with `gr_bad_setting`,
and a `human` with fewer labels of a class than the record's minimum,
with `hr_judge_too_few_labels`.

Each item is graded in every presentation order of the configuration, so
this sends `nrow(items)` times `judge_config$orders` requests, through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)'s
path, with the governor, cache and trace that come with it. A verdict
that changes with the order counts as unresolved, as in
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md).

Every item must be judged. When the governor refuses a request, or a
request fails without a reply, the function stops at that item with an
error of class `hr_judge_revalidate_incomplete` and makes no record: an
item with no verdict counts as one the judge did not pass, so a record
from a run cut short would report a specificity earned on items the
judge never saw. The condition holds `reason` (`"refused"` or
`"request_failed"`), `limit` (the governor's limit, or `NA`), `item`
(the row it stopped at), `judged` (the rows judged before it), `n_items`
and `trace`, the judge's `gr_trace` so far, with what the requests cost.
Give the governor room for `nrow(items)` times `judge_config$orders`
requests. An empty reply counts as a failed request, and so does a
response too long for the model, for which no request is sent. If the
same item fails every time, take it out of `items` and `human` and run
again. A reply that arrives and is not a valid verdict is the judge's
own failure: it does not stop the run, and the item counts as one the
judge did not pass.

A new record shows what your judge says on those items. It cannot show
that people made the human labels. Compare its figures with the shared
record's: a large gap means the judge, the items or the labels are not
what the record says.

A record made before `B`, `seed` and the minimums were stored gets the
defaults of
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md):
`B = 2000`, `seed = 1` and 50 per class.

## See also

[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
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
items <- data.frame(response = rep(c("Paris", "Lyon"), each = 60),
                    reference = "Paris")
human <- items$response == "Paris"
human[c(1, 61)] <- !human[c(1, 61)]   # two items where people disagree
# A stand-in judge that passes a response naming Paris.
grader <- hr_mock_client(function(messages, params) {
  ok <- grepl("Response to grade:\nParis", messages[[2]]$content, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
})
judged <- items$response == "Paris"
shared <- hr_judge_validate(cfg, data.frame(judge = judged, human = human), B = 200)
path <- tempfile(fileext = ".json")
hr_judge_validation_save(shared, path)
mine <- hr_judge_revalidate(hr_judge_validation_read(path), cfg, items, human, grader)
mine
#> <hr_judge_validation> config 76e45eaf9cc6 (grade, mock-model)
#>   origin: session, record_sha256 ba120eafd8dd
#>   task: not given, labels_sha256 74c15f7ba61d
#>   items: 120 labelled (60 positive, 60 negative), 0 unresolved, 0 dropped
#>   kappa:       0.967 [0.917, 1.000]
#>   sensitivity: 0.983 [0.911, 0.997], n = 60, half-width 0.043
#>   specificity: 0.983 [0.911, 0.997], n = 60
#>   swap inconsistency: 0.000 [0.000, 0.031], 0 of 120
attr(mine, "trace")$calls
#> [1] 240
unlink(path)
```
