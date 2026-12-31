# Survey a folder before you read it

A deterministic survey of a directory or a set of paths: the files
there, which of them a registered extractor can read, which PDFs are
scans that need OCR, the total size, and a rough cost for one pass. It
makes no model calls and needs no API key.

## Usage

``` r
gr_inventory(
  sources,
  recursive = TRUE,
  model = NULL,
  ocr_min_chars = 40L,
  max_pdf_pages = 3L
)
```

## Arguments

- sources:

  A directory, or a character vector of paths. A directory is walked, on
  its own or among other paths; a file is taken as given.

- recursive:

  Descend into subdirectories. `TRUE` here, unlike
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  so the survey shows you every file.

- model:

  Model id used for the cost floor. Defaults to `hr_options("model")`.

- ocr_min_chars:

  A PDF page with fewer than this many characters of extractable text is
  counted as needing OCR. Read exactly as
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  reads it, default included, so what this predicts is what ingestion
  will do.

- max_pdf_pages:

  Pages sampled per PDF for the text-layer probe, spread across the
  document (the middle of each of that many equal stretches of it)
  rather than its first pages, which are its least typical: a cover
  image, a blank page, a text cover sheet in front of a scan. Only those
  pages are extracted, so the probe stays fast on long documents. A few
  pages are enough to spot a scan. `Inf` reads every page. A sample can
  miss: a PDF whose scanned pages all fall between the sampled ones is
  reported as having a text layer, so raise this for a folder where that
  matters.

## Value

An object of class `gr_inventory`:

- `files`:

  One row per file found, readable or not: `file` (the path relative to
  `sources`, so the folder it came from survives; for a vector of paths,
  relative to the folder they all sit in), `folder`, `ext`, `bytes`,
  `extractor` (`NA` when none claims it), `status`, `pages`, `ocr_pages`
  (pages with no text layer, estimated from the sampled pages when not
  every page was read, which `note` then says), `tokens`, `note`, and
  `path`, the file as found, to hand on to
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).

- `by_status`:

  Counts and sizes per status.

- `totals`:

  Files, readable files, bytes, known `tokens`, `tokens_unknown`
  (readable files whose size cannot be counted yet), `cost_floor_usd`,
  and where its prices came from: `priced`, `as_of` and `certain`, as
  [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  gives them with `detail = TRUE`.

- `root`:

  The directory surveyed, or `NA`.

`status` is one of `"ready"` (an extractor claims it and there is text),
`"needs_ocr"` (a PDF whose pages have no text layer), `"needs_package"`
(an extractor claims it, but that extractor's package is not installed,
so reading it would abort), `"no_extractor"`, `"empty"` (zero bytes, or
nothing that reads as text; `note` says which), or `"unreadable"` (it
exists but could not be opened, or probing it raised an error; `note`
carries the reason).

No file can stop the survey. You survey a folder because you do not know
yet what is in it, so a corrupt PDF, a binary file with a `.txt`
extension, a broken symlink or anything else unforeseen becomes a row
that says so. That is the same contract
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
gives a corpus run.

## Details

Run it before
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
or
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
on anything you have not read before. It catches three problems that
turn a corpus run into a confident wrong answer: files no extractor
claims (which would otherwise be dropped without appearing anywhere),
PDFs with no text layer (which extract to nothing and then answer
`NOT_IN_DOCUMENT`, indistinguishable from a document that does not say),
and a folder whose contents are one level further down than you scanned.

## No automatic routing

`gr_inventory()` does not route files to recipes. A router that reads
one document with `retrieve` and another with `stuff` gives you a
plausible answer built on part of a file with nothing saying so, and it
makes
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
meaningless because the corpus no longer had *a* configuration. Group
the rows yourself, for example with
`split(inv$files, inv$files$folder)`, and pass each group to the recipe
you chose.

## Tokens, and what is left unknown

`tokens` is counted exactly where counting is cheap: plain text,
markdown, HTML (with its markup, so a page's count runs high), CSV, and
PDFs from the pages probed, scaled by page count. For formats needing an
optional package that is not installed, and for scans whose text does
not exist until OCR runs, it is `NA` rather than a guess. Those files
are counted in `totals$tokens_unknown` rather than folded into the sum
as zeroes, so the total is always a floor and always says how far from
complete it is.

`cost_floor_usd` is a floor: the cost of a single call per document over
that much input. Every per-chunk reader costs more, most of them by a
factor of the chunk count. Use it for the order of magnitude, to tell
four dollars from four hundred.

## See also

[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
for the OCR settings this predicts,
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md),
section "Before reading a whole folder"

Other corpus functions:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md),
[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md),
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md),
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
[`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md),
[`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md),
[`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)

## Examples

``` r
d <- tempfile(); dir.create(file.path(d, "2019"), recursive = TRUE)
writeLines("The 2019 cohort had 482 participants.", file.path(d, "2019", "report.txt"))
writeLines("notes", file.path(d, "notes.doc"))   # no extractor claims .doc

inv <- gr_inventory(d)
inv
#> <gr_inventory> /tmp/RtmpDgDZ3q/file1b263eb8430a
#>   2 file(s), 44.0 B; 1 readable
#>   1 ready, 1 no_extractor
#>   tokens: 16   cost floor: unknown: no price set for gpt-5.6-terra (set one with hr_register_model() or hr_load_models())
#>   ! 1 file(s) would be skipped: .doc (1). gr_register_extractor() adds a format.
inv$files[, c("file", "folder", "ext", "status", "tokens")]
#>              file folder ext       status tokens
#> 1 2019/report.txt   2019 txt        ready     16
#> 2       notes.doc      . doc no_extractor     NA
```
