# Write the run out as an auditable report

One self-contained HTML file holding everything a reader needs to check
the work without running it: the protocol that was fixed in advance,
what happened to every document, every extracted value with the sentence
and page it came from, whether that sentence is in the document, what
was written and which rows each claim rests on, and what the run cost.

## Usage

``` r
gr_audit_report(
  path,
  screening = NULL,
  extraction = NULL,
  synthesis = NULL,
  protocol = NULL,
  title = NULL,
  claims = NULL,
  records = NULL,
  calibration = NULL,
  answer = NULL,
  open = interactive(),
  recall = NULL
)
```

## Arguments

- path:

  Where to write the HTML file. A file already there is replaced without
  asking. The report quotes passages from your documents, so check who
  may read them before you share it.

- screening, extraction, synthesis:

  The objects from
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).

- protocol:

  The
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  the run was made under. Worth passing even when the other objects
  carry its pieces: the criteria as *written* are what a reader checks
  the decisions against. The report compares it with what each stage
  recorded using (the screening's question and criteria, the
  extraction's schema, the write-up's question and outline). If they
  differ, as they do for a protocol edited after the run, the report
  says so at the top of the protocol section and shows what each stage
  used, so edited criteria do not appear as the ones fixed in advance.
  If no stage recorded anything to compare it with, the report says that
  too.

- title:

  A heading for the report.

- claims:

  A
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  result, or `NULL` to take the one the synthesis carries. It links the
  claim each sentence makes back to the studies meant to support it. No
  other section of the report makes that link.

- records:

  A
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md).
  Adds the search itself to the report (which sources, with what query,
  on what date) and starts the flow counts at identification. Without
  one the report states that no search was recorded, because a review
  has to report its search.

- calibration:

  A
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  result, to add a section saying how good the screening is:
  sensitivity, specificity, kappa, and how many eligible studies the
  screener threw away. Without it the report describes the run but not
  how well the screener performed.

- answer:

  A
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)
  from
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  or a `gr_corpus` from
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
  Adds the question, the answer, whether it is complete, what it cost,
  and the passages it came from in document order; see "An answer"
  below.

- open:

  Open the report once it is written: in the RStudio viewer when the
  file is under [`tempdir()`](https://rdrr.io/r/base/tempfile.html), and
  otherwise in the web browser. By default only in an interactive
  session.

- recall:

  A
  [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  result, to add how many of a set of papers already known to be
  relevant the search found, as relative recall with its interval, and
  which seeds it missed. It is the last argument, so calls that pass
  arguments by position keep working.

## Value

`path`, invisibly.

## Details

Pass the stages you ran; the report leaves out what you omit. You must
give `path` and at least one of `screening`, `extraction`, `synthesis`
and `answer`. Without one of those four, or when a stage is not the
object it should be, the call stops with an error of class
`gr_bad_audit_input`.

## Readers of the report

The report is for a reviewer, co-author or regulator who did not run the
work and asks how you know each value. You ran it, so you can index into
`$evidence` yourself. The report lays out this chain: a claim cites a
study, the study is a row, the row's values each cite a sentence, and
each sentence was checked against the page it was attributed to.

## Limits of verification

Verification means a quoted sentence occurs in the chunk it was credited
to. It does not show that the sentence supports the value extracted from
it, or that the value is right. A verified quote and a wrong reading of
it look identical here; the check rules out only an invented quote. The
report states this limit beside the column, so a reader does not take
"verified" to mean "correct".

A page is given to a span found on one page of the document. A span
found on several pages, or not found at all, keeps the page of the chunk
it was credited to, so an unverified quote shown with a page was not
found on it.

## Failures come first

The report counts unverified quotes, documents that could not be read,
screening calls the model declined to make, fields nothing supported and
citations pointing at rows that do not exist near the top, before the
results.

## Stage times and versions

Under the title, the report gives the time it was written and the
harnessr version that wrote it, and then, for each stage passed, when
that stage ran and the version that ran it, from the stage's own trace.
The times are shown side by side and not compared: a reader sees from
them how long after the run the report was written. Only the version is
checked: a stage whose version differs from the report's is flagged. A
stage saved without that record says "not recorded".

## The checks behind "verified"

"What this report does not establish" says what each check behind a
"verified" or a count of failures looks at: the quote check (the quoted
sentence is in the chunk), the value check behind `n_unverified` (a
number is one the quote states), and, for a write-up, the citation check
(the row exists and the section was given it) and the figures check (the
figure is in what the writer was shown for that sentence). None of them
confirms a value or a sentence is right.

## Files and their records

If the screening, the extraction or a `gr_corpus` was read from a
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
a section says how many files name their record's title or DOI in their
opening text and lists those that do not (the `identity` column of
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)).

## An answer

With `answer`, the report shows the answer or says that it was not
found, whether it is partial and why, the recipe, reader, number of
requests and cost, and any warnings. Then the passages behind it,
grouped by chunk and in document order, each with its page, section and
chunk number:

- A quotation a reader copied out (`skim`, `extract`) is highlighted in
  the chunk it came from. One that is not in that chunk is listed under
  it and flagged.

- A chunk a reader sent whole (`stuff`, `retrieve`, `rerank`) is shown
  with the numbers from the answer highlighted where they occur. The
  highlights show where to look; they do not show that the chunk
  supports the answer. A chunk the answer cites as `[chunk n]` is marked
  as cited.

- `map_reduce` answers each chunk and then combines the answers. Its
  answer from each chunk is shown as such: the model's words, not the
  document's. `refine` and `hierarchical` keep no passages, and the
  report says so.

A passage over 6,000 characters, such as a whole document sent in one
request, is cut to the text around what is highlighted, with each cut
shown as "\[...\]". Last comes one row per request, from
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on the
answer's trace (see
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)),
without the prompts and replies. If the answer records which steps of a
trace shared with other runs are its own, the report limits the
requests, the rows and the cost to those steps.

A `gr_corpus` gives one row per document, then each document's answer
and passages. Answers are there only if the run kept them
(`keep_answers`).

The report says "not partial" only when the reader did not mark the
answer partial and no request on its trace failed. A failed request is
flagged even when the reader did not count it; a trace shared with other
runs flags their failures too, because an error cannot always be put in
one run. An answer that is "not found" because the request that would
have given it failed is shown as no answer, not as a finding about the
document.

## Web addresses

A document fetched from a web address is shown without the user name,
password, query string or fragment in the address, which is where
presigned and tokenised links carry their credentials. The query is
replaced by a short fingerprint, so two addresses that differ only there
stay apart. This covers the document names, the error and warning text
the report shows, and the answer's document. It does not change what the
objects themselves hold.

## Claims and the write-up

The claims table has a `section` column only when the synthesis recorded
which section each claim was given to. If a revision pass (`coherence`)
was kept, "What was written" shows the published text and the studies
each of its headings cites, then the sections as first drafted, with
their checks, under "Draft before revision", and the passes that ran,
with the words of prose each was given and gave back. If the outline was
one of several
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
compared and chosen with
[`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md),
"What was written" says which one, and how far its grouping of the
claims lies from the first proposal's. The cost table includes the calls
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
made and, when the write-up's outline came from it, those
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
made. If any request was sent with a reasoning effort (`effort` in
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)),
the cost table says which efforts each stage's requests carried, and the
table of requests has an `effort` column.

## References

Page, M. J. and others (2021). The PRISMA 2020 statement: an updated
guideline for reporting systematic reviews. *BMJ*, n71.
[doi:10.1136/bmj.n71](https://doi.org/10.1136/bmj.n71)

## See also

[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md),
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md),
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Counting and reporting the run"

## Examples

``` r
fields <- gr_fields(design = "The study design")
cl <- hr_mock_client(function(messages, params) {
  '{"design":"randomised trial","design__quote":"We ran a randomised trial."}'
})
f <- tempfile(fileext = ".txt"); writeLines("We ran a randomised trial.", f)
x <- gr_extract(f, fields, client = cl)
#> [1/1] file1b26292bae0c.txt
#> Extracting 'file1b26292bae0c.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~10 tokens (0 chars removed by cleaning).
#> Segmenting with 'structural' (cap 900 tokens, overlap 90).
#> Reading with 'extract' (all|N+conflicts|none) over 1 chunk(s).

out <- gr_audit_report(tempfile(fileext = ".html"), extraction = x, open = FALSE)
#> Audit report written to /tmp/RtmpDgDZ3q/file1b2627313230.html
file.exists(out)
#> [1] TRUE

# One answer and the passages behind it.
cl2 <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl2)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
page <- gr_audit_report(tempfile(fileext = ".html"), answer = ans, open = FALSE)
#> Audit report written to /tmp/RtmpDgDZ3q/file1b2678c29675.html
```
