# Find what a body of work does not cover

A model asked to notice gaps reports an impression. `gr_gaps()` computes
gaps in R from the extraction table and the claims: a declared category
nobody studied, a dimension with no variation, an empty cell in a
crosstab, a claim resting on one study that nobody has tried to
replicate, a disagreement nothing in the table explains. You can check
every row by counting.

## Usage

``` r
gr_gaps(
  claims,
  extraction = NULL,
  max_cells = 40L,
  min_reported = 0.5,
  bib = NULL
)
```

## Arguments

- claims:

  A
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  result.

- extraction:

  The
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result the claims came from. Only its `$fields` is used, and only to
  learn which categories were *declared*; without it a category nobody
  studied is indistinguishable from one nobody thought of. A cell counts
  as a declared category whatever its case and the space around it.

- max_cells:

  Cap on reported empty combinations, which grow as the product of two
  fields' sizes.

- min_reported:

  A field missing for more than this fraction of studies is reported as
  not reported. A cell that says so in words ("not stated", "N/A")
  counts as missing, unless the schema declares that category: the one
  in `extraction`, or the one the claims were drawn with.

- bib:

  Which columns carry bibliographic identity, as in
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).
  They are not dimensions of the evidence ("every study reports
  'Lancet'" is not a gap in a literature), and a gap line goes to the
  writing model, which is never told who wrote a study. The columns
  `claims` withheld are left out whatever this says; `bib` adds to them.

## Value

A data frame of class `gr_gaps` with one row per gap: `kind`,
`dimension` (the field, the pair of fields, or the claim, as `claim 3`),
`detail` (the gap in words) and `n`. The kinds, and what `n` counts:

- `"declared but unstudied"`:

  Categories of an enum field that no study has. Needs `extraction`.

- `"no variation"`:

  Studies that report the field, all with one value.

- `"mostly not reported"`:

  Studies that do not report the field.

- `"combination unstudied"`:

  Always 0. Compares pairs of enum fields, so it needs `extraction` too.

- `"unreplicated"`:

  Always 1: the one study behind the claim.

- `"disagreement unexplained"`:

  Studies on both sides of the claim.

- `"stated as a gap"`:

  Studies behind a claim that itself states a gap.

## Details

No model is called.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
takes the result as `gaps =` and hands it to the closing section with an
instruction to state these and no others, so the written list of gaps
matches the table.

## See also

[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Writing from claims instead of from rows"

## Examples

``` r
tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok",
                  duplicate_of = NA_character_, n_filled = 1L, n_unverified = 0L,
                  conflicts = NA_character_, design = c("cohort", "cohort"),
                  stringsAsFactors = FALSE)
cl <- hr_mock_client(function(messages, params) paste0(
  '{"claims":[{"claim":"One cohort found it.","kind":"finding","supported_by":[1],',
  '"contradicted_by":[],"moderator":null,"scope":"one study"}]}'))
cm <- gr_claims(tab, question = "Does it work?", client = cl)
gr_gaps(cm)
#> <gr_gaps> 2 gap(s) over 2 study/studies
#>   no schema given, so a category nobody studied cannot be told from one
#>   nobody asked about; pass `extraction =` for those
#>   no variation               1
#>   unreplicated               1
```
