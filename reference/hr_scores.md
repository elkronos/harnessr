# Human scores as a long table: one row per item and rater

`hr_scores()` turns a table of human scores, one row for each item a
rater scored, into an `hr_scores` table with fixed column names, checked
against a scale.
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
reads the same from a CSV file. This long table is the record of what
people said; matrices and consensus labels are derived from it.

## Usage

``` r
hr_scores(
  data,
  item = "item_id",
  rater = "rater_id",
  value = "value",
  scale = NULL,
  status = NULL,
  keep_status = c("submitted", "complete", "completed", "approved"),
  started = NULL,
  completed = NULL,
  seconds = NULL,
  source = NULL,
  keep = NULL,
  rater_key = NULL,
  duplicates = c("error", "last")
)

# S3 method for class 'hr_scores'
print(x, n = 6L, ...)
```

## Arguments

- data:

  A data frame with one row per score.

- item, rater, value:

  The names of the columns that hold the item id, the rater id and the
  score.

- scale:

  The allowed values. An
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md):
  a value must be one of its levels, and `rubric_sha256` is recorded. A
  character vector of allowed values (whole numbers are taken as
  strings, so `1:5` allows `"1"` to `"5"`). `"numeric"`: a value must be
  a number and is stored as one; anything else, `"high"` or an empty
  cell, is an error. `NULL` accepts any value that is filled, as text,
  and records no scale.

- status:

  `NULL`, or the name of the column that holds each row's status.

- keep_status:

  The statuses whose rows become scores, matched without regard to case.

- started, completed:

  `NULL`, or the names of the columns that hold when the rater started
  and finished the item.

- seconds:

  `NULL`, or the name of the column that holds the time the rater spent,
  in seconds. A time difference (`difftime`) in another unit is turned
  into seconds.

- source:

  `NULL`, or one string saying where the scores came from, such as
  `"label-studio export 2026-12-01"`.

- keep:

  `NULL`, or the names of other columns to keep. They come after the
  fixed columns, as they were in `data`.

- rater_key:

  `NULL`, or a key (one string or a raw vector) under which rater ids
  are replaced by their HMAC-SHA256.

- duplicates:

  `"error"` (the default) or `"last"`, what to do with a second score
  from one rater for one item.

- x:

  An `hr_scores` table.

- n:

  The number of rows to show.

- ...:

  Ignored.

## Value

An object of class `hr_scores`, a data frame with columns `item_id`,
`rater_id`, `value` (text, or a number with `scale = "numeric"`),
`status` (as written; `NA` without a status column), `started_utc` and
`completed_utc` (date-times in UTC, `NA` when not given), `seconds`,
`row` (the row of `data` the score came from, or for
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
the row of the file with the header as row 1) and any `keep` columns.
Attributes:

- `scale`: the rubric, the allowed values, `"numeric"`, or `NULL`;

- `rubric_sha256`: the rubric's hash, when `scale` is a rubric;

- `source_sha256`: for `hr_scores()`, the SHA-256 of the canonical JSON
  of the columns it read (an object keyed by column name, each column an
  array of its values as given, factors as text, date-times as UTC text
  and an infinite number or `NaN` as the text R prints for it; with
  `rater_key`, the rater column as the replaced ids); for
  [`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md),
  the SHA-256 of the file's bytes;

- `source` (`NA` when not given) and `imported_utc` (when the table was
  made, UTC, as text);

- `dropped`: rows left out, counted by status;

- `duplicates_dropped`: repeated scores dropped by
  `duplicates = "last"`;

- `status_column` and `keep_status`: the status column and the kept
  statuses, `NULL` without a status column;

- `rater_hmac`: `TRUE` when rater ids were replaced.

## Details

`hr_scores()` collects every problem in the rows that count, then raises
one error of class `hr_bad_scores` that lists them all, each once. Its
`problems` field is a data frame with columns `row`, `item`, `rater`,
`value` and `reason`. A value outside the scale is an error and is never
changed to fit.

- With a `status` column, only rows whose status is one of `keep_status`
  become scores. The match ignores case and outer spaces. Other rows,
  drafts and skips among them, are counted in the `dropped` attribute by
  status as written (`"(empty)"` for a blank one) and not checked.
  Without a `status` column every row is kept, and printing says so.

- In a kept row, the item, the rater and the value must be filled. Outer
  spaces are trimmed; case is kept, so `"Pass"` is not `"pass"`.

- `started` and `completed` must read as times: `2026-12-01T10:00:00Z`,
  with a space in place of `T`, without seconds, with fractions of a
  second, with an offset such as `+01:00` or as a date alone. A time
  without `Z` or an offset is read as UTC. A blank time is `NA`.

- `seconds` must be a number of zero or more.

- A rater may score an item once. With `duplicates = "error"` a second
  score for the same item and rater is an error. With
  `duplicates = "last"` the score with the latest `completed` time is
  kept and the others are dropped and counted. Row order is not a time,
  so this needs a `completed` column, and a repeated score whose time is
  blank, or equal to the latest, is an error.

Rater ids are personal data. With `rater_key`, each id is replaced by
the HMAC-SHA256 of its UTF-8 bytes under the key, as 64 lowercase hex
digits, so the same rater keeps the same id across files scored with the
same key. The key and the original ids are kept nowhere in the result,
and the `problems` of an error show the replaced ids too. A plain hash
of a name would still identify the person, so there is no option without
a key. For the same reason, `source_sha256` of a data frame covers the
rater column as the replaced ids. For
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
it is the hash of the file's bytes, which hold the original ids: someone
who can rebuild the whole file, every row and column, can test a guessed
id against it.

Every column not named in `item`, `rater`, `value`, `status`, `started`,
`completed` or `seconds` is dropped unless it is listed in `keep`. Free
text, such as a rater's comment, stays out unless you list it in `keep`.

## Errors

Scores that break a rule above are refused with class `hr_bad_scores`,
which also carries `dropped`. A column named in the arguments that
`data` lacks, or holds twice, is refused the same way, with `row` `NA`.
An argument of the wrong form, two of `item`, `rater`, `value`,
`status`, `started`, `completed` and `seconds` that name the same
column, a `keep` column that is also named in another argument or in the
output, and `duplicates = "last"` without `completed` are refused with
class `gr_bad_setting`.

## See also

[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md),
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
and the views built from the table:
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Human scores"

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
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
raw <- data.frame(
  task = c("q1", "q1", "q2", "q2", "q3"),
  annotator = c("ana", "ben", "ana", "ben", "ana"),
  grade = c("pass", "fail", "pass", "pass", ""),
  state = c("submitted", "submitted", "submitted", "submitted", "draft"),
  comment = c("", "Too short.", "", "", "Not done yet.")
)
s <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
               scale = c("pass", "fail"), status = "state",
               source = "example sheet")
s
#> <hr_scores> 4 scores from 2 raters on 2 items
#>   scale: one of "pass", "fail"
#>   status: column `state`, kept submitted, complete, completed, approved; dropped 1 (draft 1)
#>   source: "example sheet", source_sha256 c4fe6bfd5429
#>  item_id rater_id value    status started_utc completed_utc seconds row
#>       q1      ana  pass submitted        <NA>          <NA>      NA   1
#>       q1      ben  fail submitted        <NA>          <NA>      NA   2
#>       q2      ana  pass submitted        <NA>          <NA>      NA   3
#>       q2      ben  pass submitted        <NA>          <NA>      NA   4
attr(s, "dropped")
#> draft 
#>     1 

# A value off the scale is refused, with every problem listed.
raw$grade[2] <- "unsure"
e <- tryCatch(hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                        scale = c("pass", "fail"), status = "state"),
              hr_bad_scores = function(e) e)
e$problems
#>   row item rater  value                                         reason
#> 1   2   q1   ben unsure 'unsure' is not on the scale ("pass", "fail").

# Rater ids replaced under a key you keep elsewhere.
raw$grade[2] <- "fail"
keyed <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                   status = "state", rater_key = "a key kept out of the data")
unique(keyed$rater_id)
#> [1] "f17ad1609f78560b26c7d7f25ac8c88e5292d264cdefac9574309a81eab42b40"
#> [2] "53f09ded590b8cdab2ea78f3088d6e4601419f59b972d48128f471fffa8debfe"
```
