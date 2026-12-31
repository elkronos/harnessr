# Run the cleaning pipeline over a character vector

Call it apart from
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
to see what a cleaning configuration does to your own text before you
commit a run to it. No reading strategy can recover text that cleaning
removed.

## Usage

``` r
gr_clean(text, steps = NULL, opts = list())
```

## Arguments

- text:

  Character vector of block texts.

- steps:

  Character vector of cleaner names (see
  [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md)),
  or `NULL` for the `default_on` set. Unlike
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)'s
  `clean` argument this does not accept preset names. `gr_clean()`
  reorders the steps so every `"early"` cleaner runs before every
  `"late"` one. The reordering keeps digit removal from running before
  the page and figure filters that need digits to match.

- opts:

  Named list passed to every step. Each step also finds in it `.blocks`,
  all the blocks as they stand before that step, for a step that decides
  by what the rest of the document says (as `hyphenation` and
  `headers_footers` do); `.index`, for a step applied block by block,
  the position in `.blocks` of the block it was given; and `.pages`, a
  page per block, where the caller gives one
  ([`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  does: without it `page_numbers` keeps a line that is only a number and
  a full stop, and `headers_footers` takes fewer lines, see
  [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md));
  and `.source_type`, the name of the extractor that read the file
  (`"md"`, `"pdf"`, `"txt"` ...), which
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  gives for a file and which `references` reads (see
  [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md)).
  For a Markdown file
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  also gives `.indented`, a logical per block, `TRUE` where the file
  indented the block's first line four or more spaces; the extractor
  takes that indent off the text.

## Value

The cleaned character vector, with a `"gr_clean_log"` attribute
recording characters removed per step.

## See also

[`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md)
for the step names,
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
to use a configuration in a real run,
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md),
section "Seeing what cleaning removed"

Other ingest functions:
[`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
[`gr_document`](https://elkronos.github.io/harnessr/reference/gr_document.md),
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)

## Examples

``` r
# Listed late-then-early, but page_numbers still runs first; otherwise
# remove_numbers would remove the "1" and leave "Page" as body text.
out <- gr_clean(c("Page 1", "Revenue rose to 45.2 million in 2024."),
                steps = c("remove_numbers", "page_numbers"))
out[]
#> [1] ""                                  "Revenue rose to  .  million in  ."
#> attr(,"gr_clean_log")
#> attr(,"gr_clean_log")$page_numbers
#> attr(,"gr_clean_log")$page_numbers$step
#> [1] "page_numbers"
#> 
#> attr(,"gr_clean_log")$page_numbers$stage
#> [1] "early"
#> 
#> attr(,"gr_clean_log")$page_numbers$scope
#> [1] "block"
#> 
#> attr(,"gr_clean_log")$page_numbers$chars_removed
#> [1] 6
#> 
#> 
#> attr(,"gr_clean_log")$remove_numbers
#> attr(,"gr_clean_log")$remove_numbers$step
#> [1] "remove_numbers"
#> 
#> attr(,"gr_clean_log")$remove_numbers$stage
#> [1] "late"
#> 
#> attr(,"gr_clean_log")$remove_numbers$scope
#> [1] "block"
#> 
#> attr(,"gr_clean_log")$remove_numbers$chars_removed
#> [1] 4
#> 
#> 

# Every step reports what it took out.
vapply(attr(out, "gr_clean_log"), function(s) s$chars_removed, integer(1))
#>   page_numbers remove_numbers 
#>              6              4 
```
