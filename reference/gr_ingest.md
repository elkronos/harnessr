# Ingest a document into cleaned, provenance-bearing text blocks

Ingestion is the first axis. `gr_ingest()` extracts a file once and
caches the result, so one read can feed any number of segmentations, and
comparing chunking strategies costs a single extraction. Page and
section provenance survives cleaning, so `ans$evidence` can point back
at where an answer came from.

## Usage

``` r
gr_ingest(source, spec = NULL, cache = NULL, trace = NULL)
```

## Arguments

- source:

  A file path, a web address, or a character vector / single string of
  raw text. An address starting `http://` or `https://` is downloaded
  and read with the extractor for what came back: a specific type the
  server declares, else the extension in the address, else the file's
  first bytes. The charset the server declares is used for HTML and
  text. A download that fails is an error (`gr_url_error`), one past 512
  MB is refused (`gr_too_large`, which is also a `gr_url_error`), and
  one no extractor reads is refused (`gr_unsupported_format`). An
  address on this machine or a private network (localhost, 10.x,
  172.16/12, 192.168.x, 169.254.x, the IPv6 local ranges), and a host
  name that resolves to one, is refused (`gr_url_error`), after a
  redirect too, unless `options(harnessr.allow_local_urls = TRUE)`;
  behind a proxy that looks names up itself, a name that cannot be
  looked up here is not checked. The request uses the address in full,
  but the document's `source`, the messages and the errors show it
  without a user name and password and with its query replaced by a
  short fingerprint (`[query hidden 1a2b3c]`), since a presigned link
  carries its credentials there; two addresses that differ only in the
  query keep different fingerprints. A Word file, fetched or on disk,
  whose text parts would unpack to more than 512 MB is refused
  (`gr_too_large`). A one-line string ending in an extension some
  extractor claims is taken as a path, and is an error
  (`gr_file_not_found`) when no such file exists. Any other string is
  read as text; one that looks like a path (a directory separator and an
  extension no extractor claims) also raises a `gr_path_as_text`
  warning. `gr_ingest()` reads one document: a vector of two or more
  strings that are all files, addresses or path-like names is an error
  (`gr_many_sources`) that points to
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  and a vector of text in which some lines are existing files is read as
  text with a `gr_path_as_text` warning. To have such a vector read as
  text, paste it into one string. A directory is an error
  (`gr_is_directory`) unless the spec names an extractor.

- spec:

  A `gr_ingest_spec`, a bare preset name, or `NULL` for defaults.

- cache:

  Use the session document cache. The cache key includes the file's size
  and a hash of its bytes plus every ingestion option, so a file that
  changed is read again even when its size and timestamp did not; for a
  web address, the address, so it is downloaded once a session.
  Registering a cleaner or extractor the ingestion uses again (as when
  fixing it) starts a new cache entry. The cache lives in memory for the
  session, is shared by everything running in the R process (every Shiny
  session of one app, say), and holds about 256 MB of documents; past
  that the documents used least recently are dropped, and read again
  when next asked for.

- trace:

  Optional `gr_trace`.

## Value

A `gr_document`: a list with `blocks` (data frame), `text`, `source`,
`spec` and `stats`. Each block carries `table_id` and `table_rows`: for
a row of a table (a block of kind `"table"`; each unbroken run of them
is one table), the table's number in the document and the rows of it the
block holds, as `"3"` or, for a Markdown table read as one block,
`"1-12"`; `NA` for any other block.

## Packages and common errors

PDF files need the 'pdftools' package, HTML and Word (`.docx`) files
'xml2', and images 'tesseract'. When the package is missing, the read
stops with an error of class `gr_missing_dep` that names it. The
`available` column of
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md)
shows which formats you can read now. A document left with fewer than
`min_chars` characters (20 by default, see
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md))
stops with class `gr_empty_document`: an empty file, a scan read without
OCR, or a very short string. A file type no extractor reads, such as
`.doc`, stops with class `gr_unsupported_format`.

## See also

[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
for the options,
[`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md)
for the step names,
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md)
for the formats,
[gr_document](https://elkronos.github.io/harnessr/reference/gr_document.md)
for what comes back,
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
for the next axis,
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md),
section "What ingestion produces"

Other ingest functions:
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md),
[`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
[`gr_document`](https://elkronos.github.io/harnessr/reference/gr_document.md),
[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)

## Examples

``` r
doc <- gr_ingest(gr_example())
#> Extracting 'annual_report.md' with the 'md' extractor.
#> Ingested 17 block(s), ~574 tokens (12 chars removed by cleaning).

# Provenance survives cleaning, and `ans$evidence` points back at it.
head(doc$blocks[, c("block_id", "page", "section", "kind")], 4)
#>   block_id page                                    section    kind
#> 1        1   NA Northwind Instruments — Annual Report 2024 heading
#> 2        2   NA                                    Summary heading
#> 3        3   NA                                    Summary    body
#> 4        4   NA                                    Summary    body

# Characters each cleaning step removed.
vapply(doc$stats$clean_log, function(s) s$chars_removed, integer(1))
#>        page_numbers         hyphenation       control_chars           ligatures 
#>                  12                   0                   0                   0 
#> collapse_whitespace 
#>                   0 

# Compare the default cleaning with none before you commit to it.
raw <- gr_ingest(gr_example(), gr_ingest_spec(clean = "none"))
#> Extracting 'annual_report.md' with the 'md' extractor.
#> Ingested 19 block(s), ~586 tokens (0 chars removed by cleaning).
c(standard = doc$stats$chars, none = raw$stats$chars)
#> standard     none 
#>     1846     1858 
```
