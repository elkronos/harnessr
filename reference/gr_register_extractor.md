# Register a document extractor

Adds a reader for a file format of your own. The registration lasts
until the R session ends.

## Usage

``` r
gr_register_extractor(name, extensions, fn, description = "")
```

## Arguments

- name:

  Short name for the extractor.

- extensions:

  Character vector of file extensions it claims, in either case, with or
  without the leading dot. When several extractors claim one extension,
  a built-in one included, harnessr uses the one you registered last.

- fn:

  Function of `(path, opts)` returning a data frame with columns `text`,
  and optionally `page`, `section`, `kind`. `fn` can list the pages it
  could not turn into text in `attr(result, "gr_unread_pages")`;
  harnessr then marks an answer drawn from the document partial, as it
  is for a PDF page that needed OCR and did not get it.

- description:

  One-line description shown by
  [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md).

## Value

Invisibly, `name`.

## See also

[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Getting text in: extractors and cleaners"

Other ingest functions:
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md),
[`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
[`gr_document`](https://elkronos.github.io/harnessr/reference/gr_document.md),
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md)

## Examples

``` r
# One block per row for tab-separated files. This replaces the built-in
# reading of .tsv files for the rest of the session.
gr_register_extractor("tsv", "tsv", description = "TSV, one block per row",
  fn = function(path, opts) {
    d <- utils::read.delim(path, stringsAsFactors = FALSE)
    data.frame(text = apply(d, 1, paste, collapse = " | "), kind = "table")
  })
subset(gr_extractors(), name == "tsv")
#>     name extensions            description needs available version contract
#> tsv  tsv        tsv TSV, one block per row            TRUE    <NA>     <NA>
```
