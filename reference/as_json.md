# Serialise an object to JSON

`as_json()` writes traces, answers, chunk sets and documents in one
shape, with `auto_unbox` and `null = "null"`, so a missing field appears
as `null`. Assigning `NULL` into an R list deletes the key, and without
this rule a field such as `final_answer` would drop out of the JSON when
a call fails.

## Usage

``` r
as_json(x, pretty = TRUE, ...)
```

## Arguments

- x:

  Object to serialise. Methods exist for
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md),
  `gr_trace`,
  [gr_chunks](https://elkronos.github.io/harnessr/reference/gr_chunks.md)
  and
  [gr_document](https://elkronos.github.io/harnessr/reference/gr_document.md);
  anything else (a review stage such as a screening or an extraction, a
  corpus, a comparison, a list of answers) falls back to a plain
  `jsonlite` conversion, in which a trace, answer, chunk set or document
  found at any depth is written as its own method writes it, and any
  other environment, a function, or a client (which holds the API key),
  none of which is data, is written as `null`. A benchmark from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  is written as its rows only, without its column types, attributes or
  traces;
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes all of them, and
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  reads them back. In a table of any object, an infinite cost per
  correct or solved item (dollars or tokens were spent and nothing was
  right), or bound of one, is written as the string `"Inf"`, and one
  that is not known as `null`.

- pretty:

  Whether to indent.

- ...:

  Passed to
  [`jsonlite::toJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html),
  whose `auto_unbox`, `null`, `na` and `force` are `TRUE`, `"null"`,
  `"null"` and `TRUE` here unless given.

## Value

A `json`-classed character string. `NULL` fields are written as `null`
rather than dropped, and each number is written with as many significant
digits as it takes to read back as the same number: 15 for most, 16 or
17 for the few that need them
([`jsonlite::toJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html)
on its own rounds to four decimal places, and its `digits = NA` keeps 15
significant digits). Pass `digits` to round them. Otherwise a vector of
length one is written as a scalar, except in the fields of a trace that
list things (a comparison's `recipes`, the scores a ranking kept, the
cleaning steps an ingest ran), which are arrays at every length.

## See also

[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Trace files"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "45.2 million dollars")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#> Extracting 'annual_report.md' with the 'md' extractor.
#> Ingested 17 block(s), ~574 tokens (12 chars removed by cleaning).
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).

# The answer and every prompt and response of the run.
txt <- as_json(ans)
names(jsonlite::fromJSON(txt))
#>  [1] "answer"      "outcome"     "reader"      "question"    "partial"    
#>  [6] "chunks_used" "notes"       "evidence"    "warnings"    "trace"      
```
