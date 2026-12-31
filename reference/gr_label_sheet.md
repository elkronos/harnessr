# Write a sheet for people to label

Writes a CSV with one row per item, an `item_id` column, the columns a
person needs to judge the item, and empty columns for their decisions,
with a short instructions file beside it. Read the filled sheet back
with
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md).

## Usage

``` r
gr_label_sheet(
  kind = c("qa", "screening", "extraction", "calibration", "judge", "pairwise"),
  items,
  path = NULL,
  blind = TRUE,
  reviewers = 1,
  fields = NULL,
  rubric = NULL,
  overwrite = FALSE
)
```

## Arguments

- kind:

  `"qa"`, `"screening"`, `"extraction"`, `"calibration"`, `"judge"` or
  `"pairwise"`; see "Kinds of sheet".

- items:

  A data frame with one row per item. Its ids come from an `item_id`
  column, else an `id` column; without either they are made from the
  kind and the row number (`"qa-0001"`), so pass the same rows in the
  same order to
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md).
  Column names are matched exactly: a column such as `ideal_answer` is
  never taken for `id`, so reference answers cannot reach a blind sheet
  as ids.

- path:

  Where to write the CSV. `NULL` returns the sheet without writing. The
  instructions go to `<name>_instructions.txt` beside it.

- blind:

  Leave model output out of the sheet; see "Blind sheets".

- reviewers:

  How many people label each item, a whole number of at least 1, or
  their ids as a character vector; see "Several reviewers".

- fields:

  For `kind = "extraction"`, the fields: names, a
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  schema or a
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).
  A schema's descriptions and allowed values go into the instructions. A
  field may not be named like one of the sheet's own columns, nor start
  with `model_`.

- rubric:

  For `kind = "judge"`: `NULL` for pass or fail, or an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  whose levels and text the sheet uses; see "Judge sheets with a
  rubric".

- overwrite:

  `TRUE` to replace a sheet that a person has filled in; the default
  stops instead. See "The file".

## Value

The sheet as a data frame (several reviewers' sheets stacked, with their
`reviewer` column), invisibly when written; then its `paths` attribute
holds the files written.

## Kinds of sheet

- `"qa"`:

  Questions about documents. Items need `document` and `question`. The
  person fills `answerable` (yes or no: is the answer in the document),
  `answer` (required when answerable) and `quote` (the passage that
  gives it).

- `"screening"`:

  Records to judge for eligibility. Items need `document`; `title`,
  `authors`, `year`, `journal` and `abstract` are copied when present.
  The person fills `human_decision` (include or exclude) and
  `human_note`, the columns
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  reads.

- `"extraction"`:

  Documents to extract fields from. Items need `document`, one row per
  document, and `fields` names the fields. The person fills one column
  per field, writing "not reported" when the document does not report
  it.

- `"calibration"`:

  The graded set a signal is calibrated on. Items need `document` and
  `question`, and must include questions the document cannot answer. The
  person fills `answerable` and `answer`, and on a sheet with
  `blind = FALSE`, `correct` (yes or no: is the model's answer, shown
  beside it, right).

- `"judge"`:

  Candidates a judge scores, to validate the judge against. Items need
  `candidate`, the text being judged, and may give `question` or
  `criterion`. The person fills `verdict` (pass or fail). With `rubric`,
  `verdict` takes one of the rubric's levels instead; see "Judge sheets
  with a rubric".

- `"pairwise"`:

  Two texts to compare, to validate a pairwise judge against. Items need
  `candidate_a` and `candidate_b`, and may give `question` or
  `criterion`. The sheet shows them as `text_1` and `text_2`, in an
  order drawn for each row, so the person cannot tell which candidate is
  which; the order is kept in `order_key`, an opaque key tied to the
  row's id. The person fills `preferred` with 1, 2 or tie, and
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  gives it back in candidate order as `"A"`, `"B"` or `"tie"`.

Every sheet also has a free-text `note` column (`human_note` for
screening).

## Blind sheets

With `blind = TRUE` only the columns listed above for the kind are
copied from `items`; nothing else is, so no model output, score, verdict
or sampling detail reaches the sheet by accident. With `blind = FALSE`
the other columns are copied too, each named `model_<name>` unless it
already starts with `model_`. Two that would get one name, such as
`score` and `model_score`, stop with an error of class `gr_bad_setting`
that names them, unless they hold the same values. Columns about how
items were sampled or assigned (`cluster`, `split`, `stratum`, `strata`,
`inclusion_prob`, `weight`, `frame_n`, `screened_n`, `sampled_from`) are
never written, except on a screening sheet. There a blind sheet carries
the frame as the opaque key a blind
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
sheet carries, made from plain frame names when `items` has them (a
stacked frame also needs `stratum`, `inclusion_prob`, `frame_n` and
`screened_n`), so the sheet read back without `items` still tells
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
what was sampled; with `blind = FALSE` the columns are written as they
are. Give the same `items` to
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
to join the rest back.

A pairwise sheet is blind to order whatever `blind` says: `candidate_a`
and `candidate_b` are never written as they are, only as `text_1` and
`text_2` behind the key. The order of a row comes from a SHA-256 digest
of its id and its two texts, so writing the sheet again gives the same
order.

Calibration grading needs the model's answer, so a blind calibration
sheet has no `correct` column: the person records the reference answer,
and the model's answers are scored against it afterwards.

## Judge sheets with a rubric

`gr_label_sheet("judge", items, rubric = r)` takes the verdicts from the
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
`r`: the person writes one of its levels in `verdict`. The instructions
file gives the levels, the criterion, each level's anchor, the levels
that count as a pass and the worked examples, so the person grades by
the text the judge reads. The sheet gains two columns, filled on every
row: `rubric_id` (the rubric's `id`, empty when it has none) and
`rubric_sha256`.

An
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
grades a response against a reference answer, so give `items` a
`reference` column holding it. With `rubric`, that column goes on the
sheet beside `candidate`, on a blind sheet too, and the instructions
tell the person to grade against it. Without the column the sheet has no
reference to grade against. Read it back with
`gr_read_labels(files, "judge", rubric = r)`, where `files` are the
sheets written, the CSV files in `attr(sheet, "paths")`. It checks each
verdict against the levels and each row's hash against `r`.

## Several reviewers

With `reviewers = k` above 1, each reviewer gets a sheet of their own,
`<name>_r1.csv` to `<name>_r<k>.csv`, with a `reviewer` column already
filled, so that no reviewer sees another's decisions.
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
reads them together.

`reviewers` can instead be the reviewers' ids, such as
`c("r01", "r02")`. Each gets `<name>_<id>.csv`, and the `reviewer`
column holds the id, so the labels read back say who gave them; this
holds for a single id too. An id becomes part of a file name, so it may
hold only ASCII letters (a to z, A to Z), digits, `.`, `_` and `-`, must
start with a letter or digit, and must differ from the others in more
than case. An accented letter is refused. An id is personal data when it
names a person: use a code, and keep the list of who is who elsewhere.

## How many items each set needs

harnessr's development plan budgets these sizes for its own evaluation;
treat them as a starting point.

- QA:

  About 480 questions over 88 documents, plus 88 explanatory questions,
  labelled by two people and adjudicated, with quotes. At an intraclass
  correlation of 0.2 for the paired difference between two settings
  within a document, this supports about an 8 point margin before a Holm
  correction; a contrast that sets a default needs about 136 scored
  documents, or a margin of about 10.5 points.

- Screening reference:

  7 to 9 reviews, about 200 eligible and 1,800 ineligible records, with
  two blind reviewers on one recent review. See
  [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
  for the sample a recall target needs.

- Extraction:

  60 documents by 10 fields, two people, with Krippendorff's alpha per
  field at its level of measurement
  ([`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)).

- Calibration graded set:

  Sized from the error count it needs, not from the QA set: n \>= 100 /
  (1 - accuracy) items, so that about 100 are wrong, with accuracy from
  a pilot. At 85% accuracy that is about 670 items, on top of the QA
  set; at 80-90% accuracy the 480 QA questions hold only about 48 to 96
  errors.

- Judge validation:

  100 to 200 blind labels with at least 50 positive and 50 negative
  items, plus 50 labelled by two people for the agreement between them.
  A bare total is not enough: at 10% prevalence 100 labels hold 10
  positives.

The default shares of
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
put 10% of documents in `dev`, 10% in `exploratory`, 30% in
`calibration` and 50% in `test`.

## The file

The CSV is UTF-8 with a byte-order mark, as
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
writes it, so a spreadsheet opens accented text correctly; save it back
as "CSV UTF-8". Leave a decision empty only for an item not yet
labelled.

A sheet a person has begun to fill is never written over by chance: when
a file about to be written exists and holds text in any column a person
fills, or is not a sheet that can be read, the call stops with an error
of class `gr_bad_setting` that names it, and writes nothing. A sheet
nobody has filled is replaced. `overwrite = TRUE` replaces the file
whatever it holds.

## See also

[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md),
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Label sheets"

Other reference sets:
[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md),
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md),
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)

## Examples

``` r
qa <- data.frame(document = c("a.pdf", "a.pdf", "b.pdf"),
                 question = c("What was revenue?", "Who audited it?",
                              "When did the trial start?"),
                 model_answer = c("45.2 million", "Not stated", "2019"))
gr_label_sheet("qa", qa)
#>   item_id document                  question answerable answer quote note
#> 1 qa-0001    a.pdf         What was revenue?       <NA>   <NA>  <NA> <NA>
#> 2 qa-0002    a.pdf           Who audited it?       <NA>   <NA>  <NA> <NA>
#> 3 qa-0003    b.pdf When did the trial start?       <NA>   <NA>  <NA> <NA>

path <- file.path(tempdir(), "qa-labels.csv")
gr_label_sheet("qa", qa, path = path)
#> Wrote 3 item(s) to '/tmp/RtmpSbJd00/qa-labels.csv', with instructions in '/tmp/RtmpSbJd00/qa-labels_instructions.txt'. Read the filled sheet back with gr_read_labels().
readLines(sub("[.]csv$", "_instructions.txt", path))
#>  [1] "Labelling instructions: qa sheet"                                             
#>  [2] ""                                                                             
#>  [3] "Each row is a question about one document. Read the document and fill in:"    
#>  [4] "  answerable  yes or no: does the document answer the question?"              
#>  [5] "  answer      the answer, in your own words (required when answerable is yes)"
#>  [6] "  quote       the passage of the document that gives the answer"              
#>  [7] ""                                                                             
#>  [8] "Use the `note` column for anything worth recording about a row."              
#>  [9] "Leave a row's decisions empty only if you have not labelled it yet."          
#> [10] "Do not change, add or delete `item_id` values or rows."                       
#> [11] "The sheet is blind: it does not show what the model said. Do not look it up." 
#> [12] ""                                                                             
#> [13] "Save the file as CSV UTF-8, keeping its name and columns."                    
#> [14] "Read it back in R with gr_read_labels()."                                     
```
