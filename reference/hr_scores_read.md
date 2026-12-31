# Read human scores from a CSV file

`hr_scores_read()` reads a CSV file of human scores, one row per item
and rater, and passes it to
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
with the arguments in `...`. The file must be UTF-8 text, with or
without a byte order mark, and with LF or CRLF line ends. Every column
is read as text, so ids such as `007` keep their zeros, and an empty
cell is a blank. A row whose cells are all empty or hold only spaces is
skipped, and so is a line of spaces. The cells are read by
[`utils::read.csv()`](https://rdrr.io/r/utils/read.table.html) as UTF-8
in every locale, a C locale among them.

## Usage

``` r
hr_scores_read(path, ...)
```

## Arguments

- path:

  The CSV file.

- ...:

  Arguments to
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  by name: `item`, `rater`, `value`, `scale`, `status` and so on.
  `source` defaults to the file's name without its folder.

## Value

An `hr_scores` table, as
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
returns.

## Details

`source_sha256` is the SHA-256 of the file's bytes, so you can check
later that a table came from a given file. `row` is the row a
spreadsheet shows, with the header as row 1, and is what the `problems`
of an error name.

## Errors

A file that does not exist is refused with class `gr_bad_setting`. These
are refused with class `hr_bad_scores`: a file that is empty or not
UTF-8 text, a row with more or fewer cells than the header (each such
row is listed), a quote left open, a quote mark that neither opens nor
closes a cell (each such row is listed), and scores that break a rule of
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md).

## See also

[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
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
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)

## Examples

``` r
path <- tempfile(fileext = ".csv")
writeLines(c("item_id,rater_id,value,status,completed",
             "q1,r1,4,submitted,2026-12-01T10:00:00Z",
             "q1,r2,5,submitted,2026-12-01T10:02:00Z",
             "q2,r1,3,draft,",
             "q2,r2,4,submitted,2026-12-01T10:05:00Z"), path)
s <- hr_scores_read(path, scale = "numeric", status = "status",
                    completed = "completed")
s
#> <hr_scores> 3 scores from 2 raters on 2 items
#>   scale: numeric
#>   status: column `status`, kept submitted, complete, completed, approved; dropped 1 (draft 1)
#>   source: "file1b267559bbf4.csv", source_sha256 0d9832cf074d
#>  item_id rater_id value    status started_utc       completed_utc seconds row
#>       q1       r1     4 submitted        <NA> 2026-12-01 10:00:00      NA   2
#>       q1       r2     5 submitted        <NA> 2026-12-01 10:02:00      NA   3
#>       q2       r2     4 submitted        <NA> 2026-12-01 10:05:00      NA   5
attr(s, "source_sha256")
#> [1] "0d9832cf074d6fe80f9075094c61a15f663b0d792f336a72fa57f2a5b6050030"
unlink(path)
```
