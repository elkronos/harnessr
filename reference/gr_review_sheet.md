# Write blind sheets for people to grade a review sample

Writes the outputs an
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
chose as judge sheets for people to grade, one CSV per reviewer, with an
instructions file and an assignment file beside them. Send each reviewer
their own sheet and the instructions file, and keep the assignment file
from them, since it unblinds the sheets. Read the filled sheets back
with `gr_read_labels(files, "judge", rubric = , assignment = )`, then
turn them into scores with
[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md).

## Usage

``` r
gr_review_sheet(
  queue,
  outputs,
  path,
  rubric = NULL,
  reviewers = 1,
  blind = TRUE,
  seed = NULL,
  overwrite = FALSE
)
```

## Arguments

- queue:

  An
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md).

- outputs:

  The outputs of the queue's runs:
  [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  of the benchmark and the queue, with any columns you add (`question`,
  `criterion`, `document`, `document_id`, `reference`). Rows are matched
  to the queue by `ledger_id`; extra rows are ignored.

- path:

  Where to write the sheet: a `.csv` path whose stem names the
  reviewers' files, the instructions and the assignment file.

- rubric:

  `NULL` for pass or fail, or an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  whose levels and text the sheet uses.

- reviewers:

  How many people grade, a whole number of at least 1, or their ids as a
  character vector; see "Reviewers and the shared rows". The id
  `assignment` is refused, since the assignment file has that name.

- blind:

  Leave the arm and the run out of the sheet; see "Blind sheets".

- seed:

  `NULL` for the queue's `draw_seed`, or a whole number; see "The order
  and the seed".

- overwrite:

  `TRUE` to replace a sheet that a person has filled in; the default
  stops instead. See "Writing a sheet again".

## Value

The sheets stacked as a data frame, one row per sheet row in file order,
invisibly. Attributes: `label_kind` (`"judge"`), `paths` (the sheets,
the instructions file and the assignment file) and `assignment` (the
assignment as a data frame).

## What the sheet shows

One row per row of `queue`, with these columns: `item_id`, an opaque id
for the row; `reviewer`; `question`, `criterion`, `document` and
`document_id` when `outputs` has them; `candidate`, the run's output;
`reference` when `outputs` has it; `rubric_id` and `rubric_sha256` with
a rubric; then `verdict` and `note` for the reviewer to fill. A run that
got no reply (`output` is `NA`) shows the text "(no reply: the run made
no model request, or its last request failed)".

`verdict` takes one of `rubric$levels`, or pass or fail without a
rubric. The instructions file gives the levels, the criterion, each
level's anchor, the pass levels, the worked examples and the rubric's
`rubric_sha256`, as
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
writes them for a judge sheet. An
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
grades against a reference answer, so add a `reference` column to
`outputs`, such as the benchmark reference's label for each item.

## Blind sheets

With `blind = TRUE` (the default) the sheet carries no arm name, no
benchmark item id, run or ledger id, no judge verdict, score or
`correct`, and no column about the draw (`stratum`, `inclusion_prob`,
`draw_seed`, `double_labelled`, `priority`). The row id is a digest of
the run's ledger id and the seed, so it names nothing a reviewer can
look up. The rows are in an order drawn from `seed`. The reviewer grades
before seeing any verdict a model gave.

With `blind = FALSE` the sheet also shows `arm`, `item` and `run`, and
the other columns of `outputs` as `model_<name>`; two that would get one
name are refused, as in
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md).
Some columns stay off the sheet even then: the judge's `verdict`,
`judge`, `score`, `correct` and `outcome`, the `row` and `ledger_id`,
the draw's columns, and the design columns `cluster`, `split`, `strata`,
`weight`, `frame_n`, `screened_n` and `sampled_from`. Use it to read
through a triage queue, where knowing the arm helps you find a fault.
Labels from such a sheet are not blind, so `blind = FALSE` is refused
for an estimate sample (`purpose = "estimate"`): those labels exist to
validate a judge or correct an estimate.

## Reviewers and the shared rows

`reviewers` is a number or the reviewers' ids, as in
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md).
Each reviewer gets a file of their own: `<name>.csv` for one reviewer
given as a number, `<name>_r1.csv` and so on for more, and
`<name>_<id>.csv` for ids. Unlike
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
every sheet has a `reviewer` column, so a single reviewer's sheet reads
back with the reviewer `"1"`.

Rows the queue marks `double_labelled` go to one fixed pair, the first
two reviewers, and each of them grades all of those rows. The other rows
are dealt out one at a time, in the drawn order, to whichever reviewer
has the fewest rows so far (the earlier reviewer on a tie), so each row
is graded once and the work is about even. A queue with double-labelled
rows needs at least two reviewers, and fewer stops with an error of
class `gr_review_overlap`. Nothing on a sheet marks a shared row, and
each sheet is in an order of its own, so a reviewer cannot tell which
rows another person grades too.

## The assignment file

`<name>_assignment.csv`, written beside the sheets, has one row per
sheet row: `item_id`, `reviewer`, `sheet` (the file name), and the run
and draw behind the row: `row`, `item`, `arm`, `run`, `ledger_id`,
`stratum`, `inclusion_prob`, `draw_seed`, `double_labelled` and
`priority`. It unblinds the sheets, so keep it from the reviewers. Give
it to `gr_read_labels(assignment = )`: the read checks that each row was
assigned to the reviewer who filled it, warns with class
`gr_labels_missing` when an assigned row is missing, and joins these
columns back to the labels by `item_id`. The labels then carry `row` and
`inclusion_prob` for
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).

## The order and the seed

The order of the rows and the dealing of the unshared rows come from
`seed`, which defaults to the queue's `draw_seed`. The seed passes
through a SHA-256 digest first, so the order does not repeat the draw's
own random numbers. Writing the same queue with the same seed gives the
same files; another seed gives another order and other ids. Your random
state is left as it was.

## Writing a sheet again

A sheet a person has begun to fill is never written over by chance: when
a file about to be written exists and holds text in any column a person
fills, or is not a sheet that can be read, the call stops with an error
of class `gr_bad_setting` that names it, and writes nothing. A sheet
nobody has filled is replaced. `overwrite = TRUE` replaces the file
whatever it holds.

## Errors

A `queue` that is not an
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
`outputs` without a row for each run of the queue, and other bad
settings stop with class `gr_bad_setting`. Too few reviewers for the
shared rows stop with class `gr_review_overlap`, also a
`gr_bad_setting`.

## See also

[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md),
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Review sheets"

Other reference sets:
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md),
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)

## Examples

``` r
ref <- hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
                    labels = c("Paris", "Lima", "N'Djamena", "Suva"),
                    cluster = c("a", "a", "b", "b"), split = "test")
capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
cl <- hr_mock_client(function(messages, params) {
  capitals[[sub("Capital of ", "", messages[[1]]$content)]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
queue <- hr_review_sample(bench, 8, overlap = 0.25, unit = "run", seed = 7)

outputs <- hr_bench_outputs(bench, queue)
outputs$question <- paste0("What is the capital of ", unlist(ref$items)[outputs$item], "?")
outputs$reference <- unlist(ref$labels)[match(outputs$item, ref$ids)]
r <- hr_rubric("Does the response name the reference's city?")
path <- file.path(tempdir(), "capitals.csv")
sheet <- gr_review_sheet(queue, outputs, path, rubric = r, reviewers = c("r01", "r02"))
#> Wrote 8 row(s) for 2 reviewer(s) to '/tmp/RtmpDgDZ3q/capitals_r01.csv', '/tmp/RtmpDgDZ3q/capitals_r02.csv', with instructions in '/tmp/RtmpDgDZ3q/capitals_instructions.txt' and the assignment in '/tmp/RtmpDgDZ3q/capitals_assignment.csv'. Keep the assignment from the reviewers, and read the filled sheets back with gr_read_labels(assignment = ).
names(sheet)
#> [1] "item_id"       "reviewer"      "question"      "candidate"    
#> [5] "reference"     "rubric_id"     "rubric_sha256" "verdict"      
#> [9] "note"         
basename(attr(sheet, "paths"))
#> [1] "capitals_r01.csv"          "capitals_r02.csv"         
#> [3] "capitals_instructions.txt" "capitals_assignment.csv"  
head(attr(sheet, "assignment")[, c("item_id", "reviewer", "arm", "double_labelled")])
#>          item_id reviewer arm double_labelled
#> 1 rv7fc37303d3e9      r01 ask            TRUE
#> 2 rv9aecef546fc9      r01 ask           FALSE
#> 3 rve4f32ae983e2      r01 ask           FALSE
#> 4 rv45a850552a15      r01 ask            TRUE
#> 5 rv3d773a0f742c      r01 ask           FALSE
#> 6 rv8c9d25ac307e      r02 ask           FALSE
unlink(attr(sheet, "paths"))
```
