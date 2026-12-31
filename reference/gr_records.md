# Read a search export, and say what the search found

Reads RIS or BibTeX exports from one or more databases, removes the
records that are the same work, and matches what is left to the
documents you have on disk. It is the step before
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
and it is where a review's numbers come from: how many records were
identified, how many duplicates went, how many reports were sought and
how many were never obtained.

## Usage

``` r
gr_records(
  exports,
  files = NULL,
  search = NULL,
  dedupe = c("doi+title", "doi", "none")
)
```

## Arguments

- exports:

  Paths to `.ris`, `.txt`, `.bib`, `.bibtex` or `.nbib` files, or
  directories containing them. Several exports from several databases is
  the normal case and is what the duplicate counts are for. The format
  is read from the content, not the extension: RIS, BibTeX, or PubMed's
  own format (what its "Send to: Citation manager" writes, usually
  `.nbib`). Lines that are not valid UTF-8 after decoding are read as
  Windows-1252, with a warning naming the file. A NUL character can cut
  a title or DOI short, so the whole export is skipped with a
  `gr_export_unreadable` warning if its decoded text contains one. Or a
  `gr_records`, to match its records to `files` without reading the
  exports again; `dedupe` then does nothing, and a record that has a
  file keeps it unless `files` gives it another.

- files:

  A directory of documents, or a character vector of paths, to match
  records against. Optional: a record set is useful before anything has
  been downloaded. A path the export gives is tried first: a plain path,
  Mendeley's `:path:pdf`, or Zotero's list of attachments
  (`title:path:type`, joined by `;`), of which the first PDF on disk is
  taken. A file name that two works give is matched only by its path,
  folders included. When that fails, no later attachment is tried in its
  place.

- search:

  A
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  describing how the export was produced. Optional; supply it because a
  review has to report the search.

- dedupe:

  `"doi"` matches on the DOI; `"doi+title"` (the default) falls back to
  normalised title and year when a DOI cannot settle it, which is what
  catches the same conference paper indexed twice, or indexed once with
  its DOI and once without. The title fallback also needs the first
  author's surname to agree as a whole name ("Smith, J." and "Smith JA"
  agree, "Li" and "Lin" do not) and the first initials not to differ
  ("Wang, L." and "Wang, H." are two people), or, when a record has no
  authors, the venue. An organisation agrees with its acronym ("WHO" and
  "World Health Organization"). Between two records without DOIs, a
  surname that is the other record's given name ("Li, W." and "Li Wei")
  also agrees when the initial bears it out and the venues do not
  disagree. It ignores titles shorter than 12 letters ("Reply",
  "Editorial") and never merges records carrying two different DOIs. A
  record without a DOI is merged with one that has a DOI, and a title
  with fewer than 12 Latin letters or digits is merged at all, only when
  the venues do not disagree and the surname (not a given name) or the
  venue confirms it. The records that fit best are merged first, and one
  that fits two different works equally well is merged with neither,
  whatever the order of the records. The kept row takes any field it
  lacks (the DOI, the journal) from the rows merged into it. `"none"`
  keeps everything. Records with one DOI whose titles and first authors
  are both plainly different, as in a conference supplement exported
  under a single DOI, are kept apart, and records merged on a DOI
  although their titles differ are named, each with a warning of class
  `gr_shared_doi`.

## Value

An object of class `gr_records`:

- `records`:

  One row per distinct work, with `duplicate_of` naming the row a
  dropped record repeats, `file` the document matched to it, and
  `retrieved` whether one was found. A duplicate's file path counts
  towards the row it repeats, which is where the match is reported; a
  second copy the duplicate's own path points to is shown on the
  duplicate's row.

- `counts`:

  A data frame of `stage` and `n`: records identified, duplicates
  removed, records screened (the distinct records), reports sought,
  reports retrieved and reports not retrieved.

- `by_database`:

  How many records each database gave, before duplicates were removed.
  An export that names no database is counted under its file name.

- `search`:

  The
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md),
  or `NULL`.

- `export_file`:

  The file each row's export named, as it was written there.

- `left_records`:

  Only in the part of a set that a screening of titles and abstracts
  kept: the rows it did not keep. When files are matched later, one that
  belongs to such a row goes to no kept one. A file that fits such a row
  and a kept one as well goes to the kept one, with a warning (class
  `gr_file_contested`): check it.

- `unmatched_files`:

  Documents on disk that no record claims, usually a sign the export and
  the folder are out of step.

## Details

Nothing here calls a model. A DOI says exactly which paper a record is,
and whether two records are one paper.

## Starting from an export

A folder of PDFs cannot say which databases were searched, with what
query, on what date, or how many records came back (PRISMA items 6, 7
and 16), and no later stage can recover them. It also cannot say what is
*missing*: a record with no PDF is "report not retrieved", which is a
finding about the review, and a folder leaves it out.

An export also supplies citations.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
cites by author and year, and without an export those come from a model
reading a title page. Author and year must be exact, and a model's
reading is the loosest guarantee in the pipeline. An export supplies
them as recorded data.

## After screening on abstracts

`gr_screen(screen_on = "abstracts")` returns the records it kept as
`$forward`, a record set of its own. Once their full texts are
downloaded, `gr_records(screened$forward, files = "pdfs")` matches the
files to those records. The counts carry on from the search: records
excluded on their abstract, reports sought, reports retrieved.

## References

Page, M. J. and others (2021). The PRISMA 2020 statement: an updated
guideline for reporting systematic reviews. *BMJ*, n71.
[doi:10.1136/bmj.n71](https://doi.org/10.1136/bmj.n71)

## See also

[`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md),
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md),
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "From a search to a review"

Other corpus functions:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md),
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
ris <- tempfile(fileext = ".ris")
writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - A trial of spacing",
             "PY  - 2019", "DO  - 10.1000/abc", "ER  - "), ris)
recs <- gr_records(ris)
recs
#> <gr_records> 1 record(s) from 1 export(s)
#>   file1b2625dfc3e9.ris 1
#>   records identified       1
#>   duplicates removed       0
#>   records screened         1
#>   reports sought           1
#>   reports retrieved        0
#>   reports not retrieved    1
#>   ! 1 record(s) have no document. They are part of the review and are
#>     reported as sought-but-not-retrieved, not quietly dropped.
#>   no gr_search() attached: the review cannot report what was searched
recs$records[, c("authors", "year", "title", "doi", "retrieved")]
#>     authors year              title         doi retrieved
#> 1 Smith, J. 2019 A trial of spacing 10.1000/abc     FALSE
```
