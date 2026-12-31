# List registered cleaners

`default_on` marks the steps the `"standard"` preset runs. Steps are
always applied `"early"` stage first, whatever order you list them in.

## Usage

``` r
gr_cleaners()
```

## Value

A data frame with `name`, `stage`, `scope`, `default_on` and
`description`. The last two columns are `version` and `contract`, `NA`
for a cleaner registered with
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md)
and filled for one registered with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md).

## Details

Two steps work only from what the document itself contains.
`hyphenation` cannot tell a word split at a line end from a compound
broken at its own hyphen ("placebo-" / "controlled"); it keeps the
hyphen when the document writes the compound whole somewhere, and
otherwise joins the two halves. A hyphen left hanging before a joining
word ("pre-" / "and post-intervention") is kept, with a space after it,
and a word broken at a soft hyphen is always joined. `headers_footers`
finds running heads by where they stand on their pages (a PDF's, form
feeds in text, or `.pages` given to
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)).
Without pages there is no position to go by, and what it does is set by
`cleaner_opts$header_no_pages`: `"attached"` (the default) takes a short
line with a letter in it repeated as the first or last line of blocks of
two or more lines, and never a line that is the whole of its block,
since a repeated answer ("Yes"), sub-heading ("Methods") or list item
looks the same; `"edges"` takes those too, as every release before this
did; `"off"` takes nothing. Under `"attached"` the line must also recur
as a running head does: at least half of its copies stand
`cleaner_opts$header_min_gap` lines or more (15 by default) after the
copy before, and a line that ends in a colon is never taken. An answer
under each question of a checklist, or a speaker's name over each turn
of an interview, is so kept. `header_min_gap = 0` asks for neither.

`page_numbers` drops a line that is only a number and a full stop
("12.") when the line is the first or last on a page the caller knows (a
PDF's, or `.pages` given to
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md))
and the line before it does not run on into it. Text with no pages
(inline text, txt, md, html, docx) keeps such a line: it is as likely an
answer, a year or a list value.
`cleaner_opts$page_number_stop = "always"` drops it without a page, as
every release before this did. A line that is only "\[12\]" is kept when
the line before runs on into it (a citation), when a line of text
follows it directly (the label of a list entry) and, where pages are
known, when it is not the first or last line of its page. "page 14" or
"p. 14" in lower case is kept when the line before runs on into it.
`cleaner_opts$page_number_lines = "always"` drops all of these wherever
they stand, as before.

`captions` drops a caption's first line and the lines it wraps onto: up
to three lines that follow directly and start with a lower-case letter,
until one ends a sentence. `cleaner_opts$caption_wrapped = "keep"` drops
the first line alone, as before.

`urls` takes an address out and leaves the sentence it stands in: a
closing bracket the address did not open, the punctuation after it, and
Chinese, Japanese or Korean text that follows with no space.

`references` cuts at a References, Bibliography or Works cited heading
on its own line, indented or not, since PDF and plain text indent
headings. In Markdown a line indented four or more spaces is code, not a
heading, so for a Markdown file (`.source_type` `"md"`, which
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
gives when the md extractor read the file) the heading may be indented
three spaces at most. Text passed to
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)
without `.source_type` is treated as PDF and plain text are.

## See also

[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md),
section "Cleaning"

Other ingest functions:
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md),
[`gr_document`](https://elkronos.github.io/harnessr/reference/gr_document.md),
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)

## Examples

``` r
gr_cleaners()
#>                   name stage    scope default_on
#> 1             captions early    block      FALSE
#> 2               emails early    block      FALSE
#> 3      headers_footers early document      FALSE
#> 4          hyphenation early    block       TRUE
#> 5         page_numbers early    block       TRUE
#> 6           references early document      FALSE
#> 7                 urls early    block      FALSE
#> 8           ascii_only  late    block      FALSE
#> 9  collapse_whitespace  late    block       TRUE
#> 10       control_chars  late    block       TRUE
#> 11           ligatures  late    block       TRUE
#> 12           lowercase  late    block      FALSE
#> 13      remove_numbers  late    block      FALSE
#> 14  remove_punctuation  late    block      FALSE
#>                                                                                                                                                                                                                                                        description
#> 1                                                       Drop figure/table caption lines: 'Table 2.', 'Figure 3:', 'Fig. 3 |', 'Table 2 Baseline ...' or the label alone, not 'Table 2 shows ...' (OFF by default: a caption can be the only statement of a result)
#> 2                                                                                                                                                                                                                                           Remove email addresses
#> 3                                                                     Drop running heads and feet: short lines repeated at the top or bottom of many pages, or at the edge of blocks of two or more lines where pages are not known (cleaner_opts$header_no_pages)
#> 4  Rejoin words split across line breaks by PDF layout ('mito-\\nchondria', 'LIA-\\nBLE' in capitals); a compound the document writes with its hyphen elsewhere ('follow-up') keeps it; number ranges ('18-\\n65') and compounds ('Anglo-\\nSaxon') are left alone
#> 5                                                                                      Drop decorated page-number lines ('Page 4', '- 12 -', '[12]', and '12.' at the top or bottom of a known page unless the line before runs on into it); bare numbers are kept
#> 6                                                                                                      Drop a trailing bibliography, from a References/Bibliography heading to the end; in a Markdown file a line indented 4 or more spaces is code, not a heading
#> 7                                                                                                                                                                                                          Remove URLs (OFF by default: URLs are often the answer)
#> 8                                                                                                                                                                                                     Transliterate to ASCII (drops accents and non-Latin scripts)
#> 9                                                                                                                                                    Collapse runs of spaces/tabs and 2+ consecutive blank lines, and trim block edges; preserves paragraph breaks
#> 10                                                                                                                                                                                             Strip control and zero-width characters that survive PDF extraction
#> 11                                                                                                                                                                             Expand typographic ligatures and straighten smart quotes; en and em dashes are kept
#> 12                                                                                                                                                                                                     Lowercase everything (loses proper-noun and acronym signal)
#> 13                                                                                                                                                        Replace every digit with a space. OFF by default: this makes figures, dates and percentages unanswerable
#> 14                                                                                                                                                                                   Replace punctuation with spaces. OFF by default: destroys sentence boundaries
#>    version contract
#> 1     <NA>     <NA>
#> 2     <NA>     <NA>
#> 3     <NA>     <NA>
#> 4     <NA>     <NA>
#> 5     <NA>     <NA>
#> 6     <NA>     <NA>
#> 7     <NA>     <NA>
#> 8     <NA>     <NA>
#> 9     <NA>     <NA>
#> 10    <NA>     <NA>
#> 11    <NA>     <NA>
#> 12    <NA>     <NA>
#> 13    <NA>     <NA>
#> 14    <NA>     <NA>
# The steps the "standard" preset runs:
subset(gr_cleaners(), default_on)$name
#> [1] "hyphenation"         "page_numbers"        "collapse_whitespace"
#> [4] "control_chars"       "ligatures"          
```
