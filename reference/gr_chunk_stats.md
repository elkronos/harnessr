# Summary statistics for a chunk set

Use it to compare segmentation strategies before you spend any API
budget.

## Usage

``` r
gr_chunk_stats(chunks)
```

## Arguments

- chunks:

  A
  [gr_chunks](https://elkronos.github.io/harnessr/reference/gr_chunks.md)
  object.

## Value

A one-row data frame: `method`, `n`, `total_tokens`, `min`, `median`,
`mean`, `max`, `over_cap`. `method` reports any fallback that occurred.
`total_tokens` exceeds the document's own token count when overlap is
on; the difference is the text overlap repeats.

## See also

[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md),
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md),
section "Comparing segmentations"

Other segmentation functions:
[`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md),
[`gr_chunks`](https://elkronos.github.io/harnessr/reference/gr_chunks.md),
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
doc <- gr_ingest(gr_example())
#> Using cached ingestion for this document + settings.

# The tokens overlap adds, before any model call.
do.call(rbind, lapply(c(0, 30, 60), function(ov)
  gr_chunk_stats(gr_segment(doc, list(method = "sentence", max_tokens = 120,
                                      overlap_tokens = ov)))))
#> Segmenting with 'sentence' (cap 120 tokens, overlap 0).
#> Segmenting with 'sentence' (cap 120 tokens, overlap 30).
#> Segmenting with 'sentence' (cap 120 tokens, overlap 60).
#>     method n total_tokens min median mean max over_cap
#> 1 sentence 6          534  47   92.5 89.0 107        0
#> 2 sentence 7          655  73   99.0 93.6 107        0
#> 3 sentence 9          863  79   94.0 95.9 109        0
```
