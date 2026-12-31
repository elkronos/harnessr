# Check a stage object before the next stage reads it

Each stage of a review hands an object to the next:
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
gives chunks to a reader, a reader gives back an answer,
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
gives a screening to
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
which gives an extraction to
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).
These functions check that object's shape where it is handed on, and
stop at the first malformed field with an error of class
`gr_invalid_stage` that names it (the condition carries `stage` and
`field`). The stages call them on what they are given; call one yourself
on an object you built, edited or loaded from a file before you hand it
on. A screening, extraction, claims or synthesis object saved by an
earlier version of harnessr is first given the fields added since, as
the stages do, so a saved object passes; an answer or chunks object has
no such fields and is checked as it is.

## Usage

``` r
gr_validate_stage(x)

gr_validate_answer(x)

gr_validate_chunks(x)

gr_validate_screening(x)

gr_validate_extraction(x)

gr_validate_claims(x)

gr_validate_synthesis(x)
```

## Arguments

- x:

  The object to check.

## Value

`x`, invisibly: for a screening, extraction, claims or synthesis object,
after the fields it lacks are filled.

## Details

What each checks:

- answer:

  `answer` is one string, `partial` one `TRUE` or `FALSE`, `chunks_used`
  `NULL` or whole numbers with no `NA`, and `evidence` `NULL` or a data
  frame with a `chunk_id` column.

- chunks:

  `chunks` is a data frame with `chunk_id` (whole, unique, no `NA`) and
  `text` (character) columns.

- screening:

  `table` is a data frame with `document` and `decision`, each decision
  `"include"`, `"exclude"`, `"unclear"` or `NA`.

- extraction:

  `table` is a data frame with a `document` column; `evidence`, when
  present, a data frame with `document`, `field`, `chunk_id` and
  `quote`; `fields`, when present, a named list.

- claims:

  `claims` is a data frame with `claim_id` (whole, unique, no `NA`),
  `claim` and `kind`; `studies` a data frame with a unique `study`
  number; `support` a data frame of `claim_id`, `study` and `role`
  (`"supports"` or `"contradicts"`) whose claims and studies are in
  `claims` and `studies`. The columns `n_support` and `n_contradict` are
  counted from `support` when `claims` lacks them, and `moderator` and
  `scope` are then `NA`.

- synthesis:

  `text` is one string; `studies`, when present, a data frame with a
  unique `study` number; every study in `citations` one of them;
  `claims`, when present, a valid claims object.

## See also

[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "What each stage checks, and one trace for all"

Other corpus functions:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md),
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md),
[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md),
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md),
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
[`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md),
[`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)

## Examples

``` r
claims <- structure(list(
  claims = data.frame(claim_id = 1L, claim = "Revenue grew.", kind = "finding"),
  support = data.frame(claim_id = 1L, study = 3L, role = "supports"),
  studies = data.frame(study = 1:2, document = c("a.txt", "b.txt"))),
  class = "gr_claims")
# Study 3 is cited but is not one of the studies:
tryCatch(gr_validate_claims(claims), gr_invalid_stage = function(e) e$field)
#> [1] "support$study"
```
