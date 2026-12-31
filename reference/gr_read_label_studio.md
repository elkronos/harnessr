# Read human scores from a Label Studio JSON export

`gr_read_label_studio()` reads the JSON export of a Label Studio
project, a list of tasks with their annotations, and returns the scores
one control tag gave as an
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
table: one row per annotation, checked by every rule of
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md).

## Usage

``` r
gr_read_label_studio(
  path,
  from_name,
  rubric = NULL,
  rater_key = NULL,
  keep_cancelled = FALSE
)
```

## Arguments

- path:

  The JSON file Label Studio exported: an array of tasks, as UTF-8 text.

- from_name:

  The name of the control tag whose results are the scores, the `name`
  of a `<Choices>` or `<Rating>` tag in the labelling configuration.

- rubric:

  `NULL`, or an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).
  Each value must be one of its levels, as with
  `hr_scores(scale = rubric)`, and `rubric_sha256` is recorded. With
  `NULL` any value is accepted, as text.

- rater_key:

  `NULL`, or a key (one string or a raw vector) under which rater ids
  and emails are replaced by their HMAC-SHA256. Required when any rater
  is named by email.

- keep_cancelled:

  `FALSE` (the default) drops cancelled annotations and counts them;
  `TRUE` keeps them as scores with status `"cancelled"`. A cancelled
  annotation with no score for `from_name`, a skipped task, is dropped
  and counted either way.

## Value

An `hr_scores` table, as
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
returns, with the extra column `annotation_id` and the attribute
`from_name`.

## Details

Each annotation becomes one row:

- `item_id` is the task's `id`, as text.

- `rater_id` comes from `completed_by`. A user id, a whole number, is
  kept as text, such as `"10"`. A `completed_by` that is null is a
  problem, since the rater is not known. An object (`{"email": ...}`,
  the form Label Studio takes on import) or text holding an email
  address needs `rater_key`: the email, trimmed and in lower case, is
  replaced by its HMAC-SHA256 under the key.
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  hashes a rater id as written and does not change its case, so scores
  you read from a CSV get the same ids under the same key only when the
  CSV holds the emails in lower case. Without a key the read stops with
  class `gr_rater_email`.

- `value` comes from the entries of `result` whose `from_name` is
  `from_name`. For a `choices` tag it is the one entry of
  `value$choices`; more than one choice, or none, is a problem. For a
  `rating` tag it is `value$rating`, as text (`"4"`). Any other tag type
  stops the read with class `gr_label_studio_tag`. An annotation with no
  entry for `from_name`, or with more than one, is a problem.

- `status` is `"cancelled"` when `was_cancelled` is true and
  `"submitted"` otherwise. Cancelled annotations are counted in the
  `dropped` attribute and not checked, unless `keep_cancelled = TRUE`. A
  skipped task is a cancelled annotation with no score: no result for
  `from_name`, or a `choices` result with no choice. It is dropped and
  counted as cancelled even with `keep_cancelled = TRUE`.

- `completed_utc` is `completed_at`, or `updated_at` when `completed_at`
  is missing or null. `started_utc` is `NA`: the export has no start
  time.

- `seconds` is `lead_time`.

- `row` is the annotation's place in the export, counting every
  annotation of every task in file order from 1. The problems of an
  error name rows the same way.

- `annotation_id` is the annotation's `id`, as text, `NA` when it has
  none.

The reader never reads `predictions`, `drafts` or `reviews`, so a
model's guess never becomes a human score, and the task's `data` is not
kept. `source` is `path`, and `source_sha256` is the SHA-256 of the
file's bytes. All other attributes are those of
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md);
the table also carries `from_name`.

The fields read were checked against Label Studio's description of its
export, "Label Studio JSON format of annotated tasks" (the
`task_format.md` page of its documentation, as of December 2026): task
`id` and `annotations`; per annotation `id`, `completed_by`,
`completed_at`, `updated_at`, `lead_time`, `was_cancelled` and `result`;
per result `from_name`, `type` and `value`. That page lists
`completed_at` but its example leaves it out, so `updated_at` stands in.

## Errors

These stop the read, and none of them shows an email:

- class `gr_bad_setting`: an argument of the wrong form, a file that
  does not exist, or a `from_name` that no result in the export has (the
  message lists the names it found);

- class `gr_label_studio_shape`: a file that is not UTF-8 JSON, or a
  field whose shape the reader does not know, such as a single task in
  place of a list, an `id` missing from a task, or a `completed_by` that
  is text but not an email;

- class `gr_label_studio_tag`: a result for `from_name` whose `type` is
  not `choices` or `rating`;

- class `gr_rater_email`: a rater named by email without `rater_key`;

- class `hr_bad_scores`: annotations that break a rule above or a rule
  of
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md).
  Its `problems` table lists each, with `row` as above.

## See also

[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Label Studio exports"

Other judges:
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
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
path <- tempfile(fileext = ".json")
writeLines('[
  {"id": 1, "data": {"text": "Revenue came to 45.2 million."},
   "annotations": [
     {"id": 11, "completed_by": 10, "was_cancelled": false, "lead_time": 6.5,
      "completed_at": "2026-12-01T10:00:00Z",
      "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["pass"]}}]},
     {"id": 12, "completed_by": 11, "was_cancelled": true, "lead_time": 2,
      "updated_at": "2026-12-01T10:05:00Z", "result": []}],
   "predictions": [
     {"result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["fail"]}}]}]}
]', path)
s <- gr_read_label_studio(path, from_name = "grade")
s
#> <hr_scores> 1 score from 1 rater on 1 item
#>   scale: none given, any filled value
#>   status: column `was_cancelled`, kept submitted; dropped 1 (cancelled 1)
#>   source: "/tmp/RtmpDgDZ3q/file1b267e75e631.json", source_sha256 e2c21342b941
#>  item_id rater_id value    status started_utc       completed_utc seconds row
#>        1       10  pass submitted        <NA> 2026-12-01 10:00:00     6.5   1
#>  annotation_id
#>             11
attr(s, "dropped")
#> cancelled 
#>         1 

# Raters named by email need a key; the email is replaced by its HMAC.
txt <- sub('"completed_by": 10', '"completed_by": {"email": "ana@example.org"}',
           readLines(path), fixed = TRUE)
writeLines(txt, path)
e <- tryCatch(gr_read_label_studio(path, "grade"),
              gr_rater_email = function(e) conditionMessage(e))
e
#> [1] "1 annotation names the rater by email in `completed_by`; the first is annotation 1 (task 1). An email is personal data, so pass `rater_key` and the email is replaced by its HMAC-SHA256."
gr_read_label_studio(path, "grade", rater_key = "a key kept elsewhere")$rater_id
#> [1] "4ae4d09c3afe10f3984fef1d8f909c8d84ed2b6a35943065f312cb8e139ebc66"
unlink(path)
```
