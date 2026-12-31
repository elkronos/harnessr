# A set of document chunks

Returned by
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md).
Summarise with
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md).

## Fields

- `chunks`:

  Data frame, one row per chunk, with columns `chunk_id`, `text`,
  `tokens`, `chars`, `page`, `section`, `block_id`, and sometimes
  `source_text`, `table_id` and `table_rows`.

- `chunks$table_id`, `chunks$table_rows`:

  Set by `paragraph` for a document with a table: the table a chunk's
  rows come from (its number in the document, as in the blocks of
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md))
  and which rows, as `"2-21"`. `NA` for a chunk with no table row, or
  with rows of two tables. Provenance only: nothing is added to `text`.

- `chunks$source_text`:

  Optional. The document text a chunk was made from, for a segmenter
  that puts text of its own into `text`: `proposition` fills it with the
  passage the propositions were written from, and `contextual` with the
  chunk's body without the bracketed context line. `NA`, or no such
  column, means `text` is the document's own. A quotation from a chunk
  is checked against `source_text` when it is there and not `NA`, and
  against `text` otherwise, so what the segmenter wrote cannot verify a
  quote. A chunk split to fit the token cap keeps the `source_text` of
  the chunk it was cut from. A custom segmenter that writes into `text`
  should set it with
  [`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)'s
  `source_text`, or quotes are checked against what it wrote.

- `method`:

  The segmenter that ran. **If a segmenter fell back this records the
  fallback**, e.g. `"semantic->paragraph"` when no client was supplied,
  or `"page->paragraph"` for a source with no page provenance.

- `spec`:

  The
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  used.

- `extra`:

  Method-specific detail: `boundaries` and `embedding_source` for
  `semantic`, `propositions` for `proposition`, `context_source` for
  `contextual` (`"metadata"` or `"llm"`, the one that ran, so
  `"metadata"` when `"llm"` was asked for without a client) and, for
  `"llm"`, `blurbs_missing` (chunks left without a context line) and
  `blurbs_at_limit` (of those, how many were skipped at the run's call
  or cost limit), `cap_enforced` when oversized chunks had to be split.

- `trace`:

  Set only when
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  was called without a `trace` and so made its own: the `gr_trace` (see
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md))
  it recorded into, holding the requests the segmenter made (embeddings
  for `semantic`, model calls for `proposition` and for `contextual`
  with `context_source = "llm"`), which were held to
  `hr_options(max_calls =, max_cost_usd =)`. If you pass a `trace`,
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  records them there instead, and this field is absent.

## Methods

[`print()`](https://rdrr.io/r/base/print.html) shows the method, the
chunk count and the token distribution;
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md)
returns the same as a one-row data frame you can `rbind`;
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
serialises the spec, the stats and every chunk.

## See also

[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
which returns one,
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md),
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
[`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)
to build one in a custom segmenter,
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md),
section "What segmentation produces"

[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)

Other segmentation functions:
[`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md),
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md),
[`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md),
[`gr_seg_boundaries()`](https://elkronos.github.io/harnessr/reference/gr_seg_boundaries.md),
[`gr_seg_pk()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md),
[`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md),
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
[`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md),
[`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)

## Examples

``` r
ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'sentence' (cap 120 tokens, overlap 0).
ch$method
#> [1] "sentence"
head(ch$chunks[, c("chunk_id", "tokens", "section")])
#>   chunk_id tokens      section
#> 1        1     89         <NA>
#> 2        2     92         <NA>
#> 3        3     93         <NA>
#> 4        4    106 Risk factors
#> 5        5    107         <NA>
#> 6        6     47         <NA>
```
