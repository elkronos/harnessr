# Prepare local sources and locate exact quotations

Read local text and Markdown files into passages you can give to
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
and later find the exact place of a quotation in them. Give each file a
distinct name.

## Usage

``` r
gr_locate_quote(
  sources,
  source,
  quote,
  chunk_id = NULL,
  first = NULL,
  reference = NULL,
  mode = c("current", "snapshot"),
  answer = NULL
)

gr_prepare_sources(
  files,
  work_dir = tempdir(),
  max_tokens = 256L,
  overlap_tokens = 0L
)

gr_source_chunks(sources, source, mode = c("current", "snapshot"))

gr_source_projection(sources, source, dir)
```

## Arguments

- sources:

  A result from `gr_prepare_sources()`.

- source:

  A single name from `files`.

- quote:

  Exact text to find. Spaces and accents must match.

- chunk_id, first:

  Optional passage number and extracted byte start.

- reference:

  Optional single result row to check against this source, revision,
  preparation, passage, representation and quote.

- mode:

  `"current"` checks the file against the saved revision. `"snapshot"`
  uses the text saved at preparation time even if the original has
  changed or disappeared.

- answer:

  Optional agentic
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  result for these prepared chunks. Limit matches to text from read
  tools included in a subsequent request with a successful response. A
  search snippet alone cannot establish the exact text of a passage.

- files:

  A named character vector of local `.txt` and `.md` paths. Keep the
  names stable across revisions. Names must be unique.

- work_dir:

  Existing local folder for private temporary copies.

- max_tokens, overlap_tokens:

  Paragraph settings as in
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md).
  The count uses the built-in heuristic. Preparation refuses a custom
  replacement registered under that name.

- dir:

  Existing private folder for the selected projection.

## Value

`gr_prepare_sources()` returns a `gr_sources` object. Its `manifest`
records the representation, settings, file digests, transformations,
exclusions and passage intervals. An interval maps `view_first` through
`view_last` in a chunk to `first` through `last` in extracted text. An
inserted separator has no source location. `gr_source_chunks()` returns
a `gr_chunks` object. `gr_source_projection()` returns the path of the
new file. `gr_locate_quote()` returns a data frame with a `status`
attribute. It has one row for each occurrence in each passage that holds
it, so an occurrence in text that two passages share gives two rows.
`source_id`, `revision`, `prepared` and `representation` identify the
prepared text, `passage_id` and `chunk_id` the passage. `first` and
`last` are byte positions in the extracted text. `overlap` is `TRUE`
when the match lies in text the passage repeats from the one before it.
The values of `status`: `"located"` identifies one occurrence,
`"ambiguous"` several, `"incomplete"` insufficient views and
`"not_found"` no exact match. The `incomplete` attribute separately
records incomplete coverage. `mode` identifies the revision check used.
A stale reference raises `gr_stale_source`.

## Details

Preparation copies each input to a temporary folder, extracts text with
the built-in reader and packs paragraphs without calling a model. It
records a reason for each excluded input. It removes the temporary
copies before returning. The result still contains private paths and
text in memory. Use `summary(sources)` to see the names you supplied, a
reason for each exclusion and the number of passages. Share only the
manifest if the recipient may see its metadata.

`gr_source_chunks()` returns the prepared chunks for
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md).
`gr_source_projection()` writes one selected source as a UTF-8 file with
passage IDs for `knowledge.sources`. Only pass that file to a run if the
provider may receive its contents. Delete it when finished. A projection
larger than the knowledge tool's limit is refused.

`gr_locate_quote()` finds literal matches. `first` and `last` are
one-based inclusive UTF-8 byte positions in the extracted text,
including the two newlines between blocks. Original file bytes,
character positions and pages use different coordinates. Each row is a
passage view. Two views with the same source, revision and byte range
refer to one occurrence. Select a location only when the evidence
distinguishes it. Pass a saved row as `reference` to check it. A
normalized match from
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
may have no exact span.

## See also

[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
to read the chunks,
[`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
to check a question before you send it,
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md),
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "Find the passage behind an answer"

## Examples

``` r
f <- tempfile(fileext = ".txt")
writeLines("Keep invoice numbers like 0017 unchanged.", f)
sources <- gr_prepare_sources(c(invoices = f))
chunks <- gr_source_chunks(sources, "invoices")
cl <- hr_mock_client(function(m, p) "0017")
gr_read(chunks, "Which invoice number is given?", cl, "stuff")$answer
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> [1] "0017"
found <- gr_locate_quote(sources, "invoices", "0017")
attr(found, "status")
#> [1] "located"
found[c("chunk_id", "first", "last")]
#>   chunk_id first last
#> 1        1    27   30
unlink(f)
```
