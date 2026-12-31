# Turn labels read from sheets into human scores

`gr_labels_scores()` turns what
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
returns into an
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
table: one row per item and reviewer, with `item_id` from the sheet,
`rater_id` from its `reviewer` column and `value` from one decision
column. Every value passes
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)'s
checks, as scores from a CSV file or a data frame do.

## Usage

``` r
gr_labels_scores(labels, decision = NULL)
```

## Arguments

- labels:

  A data frame returned by
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
  with its `label_kind` and `sources` attributes.

- decision:

  `NULL` for the kind's default, or the name of the column of `labels`
  that holds the score; see "Which column is the score".

## Value

An `hr_scores` table, as
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
returns, with `status` `"labelled"` on every row and `source_sha256` as
described in "Where the scores came from".

## Which column is the score

By default, the first decision column of the sheet's kind: `answerable`
for `"qa"` and `"calibration"`, `human_decision` for `"screening"`,
`verdict` for `"judge"` and `preferred` for `"pairwise"`. An extraction
sheet has one column per field, so name the field in `decision`, unless
the sheet has only one. Any other column of `labels`, such as
`"correct"` on a calibration sheet, can be named too.

Yes-or-no columns (`answerable`, `correct`) become `"yes"` and `"no"`.
The scale is set from the column: a judge sheet read with `rubric` has
the rubric as its scale, so the scores carry its `rubric_sha256`; read
with `levels`, those levels; otherwise `"pass"` and `"fail"`.
`human_decision` has `"include"` and `"exclude"`, `preferred` has `"A"`,
`"B"` and `"tie"`, and a yes-or-no column `"yes"` and `"no"`. Other
columns, such as extraction fields, have no scale and take any text.

Rows not yet labelled, with the column empty, are left out and counted
in the `dropped` attribute under `"not labelled"`; the others have the
status `"labelled"`. A sheet read without a `reviewer` column, one sheet
for one person, gives every score the rater id `"1"`.

## Where the scores came from

`source_sha256` is built from the `sources` attribute
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
sets. Read from one file, it is that file's SHA-256, the same value
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
gives for a file. Read from several, it is the SHA-256 of the text made
of each file's SHA-256 in lower-case hex, sorted, each followed by a
line feed (`"\n"`), so the order the files were read in does not change
it. Labels read from a data frame have no file; then `source_sha256` is
the one
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
computes over the columns it was given. `source` names the kind of sheet
and the files.

Only the files that rows of `labels` came from count. Subset the labels,
say to one reviewer with `labels[labels$reviewer == "r01", ]`, and the
scores name and hash that reviewer's file alone, as if it had been read
by itself. A subset that keeps rows from every file still names them
all, and each file's hash covers the whole file, as
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
hashes a file whatever rows it keeps. Rows that cannot be matched to a
file, such as rows added to `labels` by hand, leave every file in.

Rater ids are personal data. Write sheets with pseudonymous reviewer
ids, such as `gr_label_sheet(reviewers = c("r01", "r02"))`, or replace
the ids with
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)'s
`rater_key` on a table you build yourself.

## Errors

`labels` that did not come from
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
and a `decision` that is not one column of `labels`, are refused with
class `gr_bad_setting`. A value off the scale is refused by
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
with class `hr_bad_scores`.

## See also

[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Scores from label sheets"

Other reference sets:
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md),
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)

## Examples

``` r
r <- hr_rubric("Does the summary keep the source's main finding?",
               levels = c("kept", "blurred", "lost"), pass_levels = "kept",
               id = "finding-kept")
items <- data.frame(item_id = c("s1", "s2", "s3"),
                    candidate = c("Revenue rose 4%.", "Revenue rose.", "Costs fell."))
path <- file.path(tempdir(), "graded.csv")
gr_label_sheet("judge", items, path = path, rubric = r,
               reviewers = c("r01", "r02"))
#> Wrote 3 item(s) to '/tmp/RtmpSbJd00/graded_r01.csv', '/tmp/RtmpSbJd00/graded_r02.csv', with instructions in '/tmp/RtmpSbJd00/graded_instructions.txt'. Read the filled sheets back with gr_read_labels().

# Two people fill in their sheets; here the filling is simulated.
files <- file.path(tempdir(), c("graded_r01.csv", "graded_r02.csv"))
fill <- function(file, verdicts) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- verdicts
  write.csv(s, file, row.names = FALSE, na = "")
}
fill(files[1], c("kept", "blurred", "lost"))
fill(files[2], c("kept", "kept", ""))

labels <- gr_read_labels(files, "judge", rubric = r)
#> Read 6 row(s): 5 labelled, 1 not yet labelled. 'kept' 3, 'blurred' 1, 'lost' 1. 3 in a pass level, 2 not. By item: 2 with a pass level, 2 with another level. Validating a judge needs at least 50 of each.
scores <- gr_labels_scores(labels)
scores
#> <hr_scores> 5 scores from 2 raters on 3 items
#>   scale: rubric finding-kept, rubric_sha256 aa31c6d542cb
#>   status: column `status`, kept labelled; dropped 1 (not labelled 1)
#>   source: "judge label sheets: graded_r01.csv, graded_r02.csv", source_sha256 78eaa814fc78
#>  item_id rater_id   value   status started_utc completed_utc seconds row
#>       s1      r01    kept labelled        <NA>          <NA>      NA   1
#>       s2      r01 blurred labelled        <NA>          <NA>      NA   2
#>       s3      r01    lost labelled        <NA>          <NA>      NA   3
#>       s1      r02    kept labelled        <NA>          <NA>      NA   4
#>       s2      r02    kept labelled        <NA>          <NA>      NA   5
attr(scores, "rubric_sha256") == r$rubric_sha256
#> [1] TRUE
attr(scores, "dropped")
#> not labelled 
#>            1 
unlink(c(files, file.path(tempdir(), "graded_instructions.txt")))
```
