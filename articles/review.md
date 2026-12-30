# Many documents and literature reviews

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
asks one question of one document. You may have a folder of documents
instead, or a literature review: a folder, the search that found it, and
a write-up that someone else must be able to check. In the order you do
it:

1.  Ask one question of every document with
    [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
2.  Start a review from a database search with
    [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
    and
    [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md).
3.  Run the review: one trace for every stage,
    [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md),
    then
    [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md).
    Measure the screening against a person with
    [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
    and
    [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
    (recall against a target, when ranked screening can stop, several
    reviewers). Then run
    [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
    check its agreement with a person’s table, and write with
    [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).
4.  Write from claims instead of from rows with
    [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
    [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
    and
    [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md).
5.  Count and report the whole run with
    [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
    and
    [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md).

A review builds on four pieces of the core:

- the spending limits every request is checked against (“Limits” in
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md));
- the cache that makes a repeated request free (“Paying once” in
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md));
- the replay that reruns a recorded review with no key and no spend
  (“Replaying a run” in
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md));
- the trace that records every request (“The trace” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).

If you have not set spending limits or a cache, read those sections
first.
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
introduces the package, and
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
shows how one document is read. To compare whole configurations on a
labelled set of questions, with intervals, see
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

## Setting up

Everything below runs offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
stands in for the model, and its handler is an ordinary R function.
`embedder = "lexical"` keeps retrieval free and deterministic.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE, embedder = "lexical")
cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
```

## Reading many documents

Before you read a new folder, list it with
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md).
It shows which extractor reads each file, which files have no text layer
and which would be skipped, and it makes no model calls and needs no
key.
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
runs it on a folder and says what to do about files with no extractor or
no text layer. Files gathered from many sources can also carry text a
person reading them would not see, such as zero-width characters or HTML
hidden by its style. `gr_ingest_spec(hidden_text = "flag")` finds it,
and “Text a reader would not see” in
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
shows how.

[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
runs several recipes over one document.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
runs one recipe over many documents and returns one row per document: a
folder and a question go in, and a table comes out.

``` r

reports <- file.path(tempdir(), "reports")
dir.create(reports, showWarnings = FALSE)
writeLines("Revenue was 45.2 million dollars in fiscal 2024.", file.path(reports, "north.txt"))
writeLines("Revenue was 51.8 million dollars in fiscal 2025.", file.path(reports, "south.txt"))

out <- gr_read_many(reports, "What was revenue?", "fast", client = cl)
out$summary[, c("document", "not_found", "chunks_used", "calls", "status")]
#>    document not_found chunks_used calls status
#> 1 north.txt     FALSE           1     1     ok
#> 2 south.txt     FALSE           1     1     ok
```

[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
expands a directory through the extractor registry, so registering an
extractor changes which files it reads. Each document keeps the folder
it came from, so `2019/report.txt` and `2020/report.txt` stay two names.
The full summary also carries `answer`, `partial`, `reader`, `chunks`,
`cached`, `tokens_in`, `tokens_out`, `cost_usd`, `seconds`, `error` and
`warnings`, with `priced`, `as_of` and `certain` saying where the prices
behind `cost_usd` came from. To keep it, write it out with
`write.csv(out$summary, ...)`, or put the result into a run store, which
keeps the summary rows as an object of kind `"corpus_summary"` (“A run
store” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)):

``` r

runs <- hr_store(file.path(tempdir(), "review-store"))
uid <- hr_store_put(runs, out)
hr_store_objects(runs)$kind
#> [1] "corpus_summary"
unlink(runs$path, recursive = TRUE)
```

[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
adds five things to a plain
[`lapply()`](https://rdrr.io/r/base/lapply.html).

**One bad file costs one row.** An unreadable document gets
`status = "failed"` and its error in the `error` column, and the other
hundred and ninety-nine answers survive. Pass `on_error = "stop"` to
abort instead.

**Each document has a budget, and so does the run.** Each document gets
its own trace, so `hr_options(max_calls =)` and
`hr_options(max_cost_usd =)` apply to it as if you had read it alone,
and one enormous document cannot starve the rest. The run as a whole has
a limit too.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
stops once it has spent 25 US dollars in all, and says so before it
starts. Set `max_total_usd` to change that limit; `Inf` switches it off.
The number of calls has no total limit unless you set one: two hundred
documents under a 400-call limit each can make eighty thousand calls.
Set both like this:

``` r

out <- gr_read_many(reports, "What was revenue?", "fast", client = cl,
                    max_total_calls = 2000,   # checked BEFORE each document
                    max_total_usd   = 20)     # checked after each one
```

[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
checks `max_total_calls` before each document, so the run can overshoot
it by at most one document’s own limit. It checks `max_total_usd` after
each document, because a document’s cost is known only once it has been
read. The dollar limit also needs a model with a registered price.
Without one, cost is unknown, not zero (“A model with no price” in
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)),
and the limit cannot act. The run says so: as a `gr_corpus_cost_unknown`
warning if you set `max_total_usd`, and as a message if you left the
default. Documents past either limit keep their rows, marked
`"skipped"`, and every finished answer is kept. Without
`max_total_calls`, a message gives the most calls the run may make.

[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
take the same two arguments with the same default. A large screening can
reach 25 dollars before the last record, and a skipped record has no
decision, so set the limit for the size of your review.

**A run can be resumed.** Point `store =` at a directory: each result is
written as it completes and restored on a later run. Add a durable
response cache, and a restarted four-hour job pays for almost nothing
twice:

``` r

durable <- hr_cache_client(cl, hr_cache(tools::R_user_dir("harnessr", "cache")))
gr_read_many(reports, "What was revenue?", "thorough",
             client = durable, store = file.path(tempdir(), "run-store"))
```

The store is keyed on the document’s path, size and a hash of its bytes,
the question, the whole pipeline and the model. An edited document is
therefore read again, and never served from the store. A later session
reuses the store or cache of an
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
only if you give that client a stable `id`;
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
and
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
identify themselves.

**A run can be followed and stopped.** Wrap the call in
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
to see each request and the spend so far while it goes on.
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
stops it before its next request. What was read is kept, and with a
`store` the same call later reads only the rest. “Following and stopping
a run” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
shows both.

**The same document is read once.** One paper can reach you from three
databases under three filenames.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
does not read a source whose cleaned text repeats one it already read:
it fills in that row from the first copy, sets `status` to
`"duplicate"`, and `duplicate_of` names the row it repeats. Every source
you passed keeps a row, so `subset(out$summary, is.na(duplicate_of))` is
the deduplicated set and `sum(!is.na(out$summary$duplicate_of))` is the
number to report as removed. A response cache would make the second
copy’s calls free, but the duplicate would still appear in the results
as a second document.

`document_id`, beside `document` in the summary, is the hash of that
cleaned text. Cite with it. A filename changes when you rename the file,
collides between folders, and does not exist for a document passed as
text. The id is the same string for the same document in every run and
on every machine.

**You can see what it cost.** `out$trace` holds the run’s calls, and
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
prices them at each step’s own model, counting only the calls the client
sent. The mock client has no price, so this bill is zero. “What a
document run records” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
explains the columns, and “Prices” in
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
shows how to set a price.

``` r

hr_trace_cost(out$trace)[, c("model", "calls", "paid_calls", "usd")]
#>        model calls paid_calls usd
#> 1 mock-model     2          2   0
```

## From a search to a review

A folder of PDFs does not record which databases you searched, with what
query, on what date, or how many records came back, and nothing later in
the review can recover it.
[`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
records the search, and
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
reads the export your reference manager already produces (RIS here):

``` r

search <- gr_search(
  databases = c(PubMed = "(spaced practice[tiab]) AND (retention[tiab])",
                Scopus = 'TITLE-ABS-KEY("spaced practice" AND retention)'),
  dates = "2026-02-14",
  limits = "English; 2000 onwards; primary studies only",
  registration = "PROSPERO CRD42026000000"
)

# Two exports of the same corpus, as two databases would give them.
exports <- file.path(tempdir(), "exports"); dir.create(exports, showWarnings = FALSE)
writeLines(c("TY  - JOUR", "AU  - Smith, J.", "AU  - Okafor, A.",
             "TI  - Cognitive load and retention", "PY  - 2019",
             "DO  - https://doi.org/10.1037/EDU0000123", "DB  - Scopus", "ER  - ",
             "TY  - JOUR", "AU  - Gone, G.", "TI  - Never obtained", "PY  - 2020",
             "DO  - 10.1000/zzz", "DB  - Scopus", "ER  - "),
           file.path(exports, "scopus.ris"))
writeLines(c("TY  - JOUR", "AU  - Smith J", "TI  - Cognitive Load and Retention.",
             "DP  - 2019 Mar", "DO  - 10.1037/edu0000123", "ER  -"),
           file.path(exports, "pubmed.ris"))

pdfs <- file.path(tempdir(), "pdfs"); dir.create(pdfs, showWarnings = FALSE)
writeLines("A randomised trial of spacing.", file.path(pdfs, "smith2019.txt"))

recs <- gr_records(exports, files = pdfs, search = search)
recs
#> <gr_records> 3 record(s) from 2 export(s)
#>   pubmed.ris 1, Scopus 2
#>   records identified       3
#>   duplicates removed       1
#>   records screened         2
#>   reports sought           2
#>   reports retrieved        1
#>   reports not retrieved    1
#>   ! 1 record(s) have no document. They are part of the review and are
#>     reported as sought-but-not-retrieved, not quietly dropped.
```

Pass `recs` to
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
wherever you would pass a folder. A record set gives you four things a
folder cannot.

**The flow counts start at identification.**
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
begins at records identified. From a folder it begins at “sources
given”, after the steps that let someone else repeat the search: records
identified, duplicates removed and reports sought.

**Records with no document stay visible.** If you sought fourteen
reports and could not retrieve them, the review must report it. A folder
leaves no trace of them.

**[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
matches duplicates by DOI instead of by text.** The same paper from
three databases is one record, and `duplicate_of` names the row each one
repeats. For a record with no DOI (preprints, conference papers),
normalised title and year are the fallback.
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
never merges two records whose DOIs differ: two studies can have similar
titles, and merging them would mix their results.

**Authors and years come from data.**
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
cites by name. Without an export, a model reads the names off a title
page, so the least checked step in the pipeline supplies the part of a
citation that must be exact. With an export,
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
joins the names onto the extraction table as data, and the model never
sees them.

[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
matches records to files by the path the export recorded, then the DOI
in the filename, then the title, then first-author surname and year, the
way people name downloads.
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
leaves an ambiguous match unmatched: two Smith 2019 papers and one
`smith2019.pdf` claim nothing, so a guess cannot attribute one paper’s
findings to another.

### Testing the search against papers you know

Before you settle the search, test it against papers your team already
knows are relevant: the seed set.
[`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
matches each seed to the search’s records by the rules
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
uses for duplicates, and gives the share found with an exact interval. A
seed you used to write the search was bound to be found, so mark it
`used_to_build` to leave it out of the figure:

``` r

seeds <- data.frame(
  title = c("Cognitive load and retention", "Spacing effects in vocabulary learning",
            "Never obtained"),
  year = c("2019", "2018", "2020"),
  doi = c("10.1037/edu0000123", NA, "10.1000/zzz"),
  authors = c("Smith, J.", "Ng, L.", "Gone, G."),
  used_to_build = c(FALSE, FALSE, TRUE))
known <- gr_search_recall(recs, seeds)
known
#> <gr_search_recall> 1 of 2 seed(s) found among 3 record(s)
#>   all              1/2    50.0%  [1.3%, 98.7%]
#>   (95% Clopper-Pearson intervals)
#>   Recall is relative to the seed set: the share of the papers already known
#>   to be relevant that the search found, not the share of every relevant
#>   paper.
#>   1 seed(s) used to build the search are left out (see $excluded)
#>     missed: Ng 2018: Spacing effects in vocabulary learning (not_in_records)
known$missed[, c("label", "reason")]
#>                                             label         reason
#> 1 Ng 2018: Spacing effects in vocabulary learning not_in_records
```

The search found one of the two seeds not used to build it. The 95%
Clopper-Pearson interval runs from 1.3% to 98.7%, so two seeds tell you
almost nothing; a real seed set needs dozens. The figure is relative
recall: the share of the known papers the search found. Known papers are
usually the easiest to find, so recall over every relevant paper is
likely lower.

`reason` says why each seed was missed. A seed the matching rules
refused, for a title too short to tell papers apart or one shared by
records with different DOIs, counts as missed and is listed in
`$refused`; check those by hand. `tier =` also gives the figure for each
group of seeds, and `gr_audit_report(recall = known)` adds it to the
report.

### Is each file the paper its record names?

A match by first author and year can pair a record with another paper by
the same author from the same year. For documents that come from a
record set,
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
look for the record’s DOI and title in the opening of each document’s
text, and an `identity` column records whether they found either:

``` r

said <- hr_mock_client(function(m, p) "A randomised trial.")
read <- gr_read_many(recs, "What was the design?", "fast", client = said)
#> Warning in read_corpus(sources, question, recipe, client, store, on_error, :
#> 'smith2019.txt' may not be the paper its record names: the opening of its text
#> has neither the record's title nor its DOI. It is read and kept; check the file
#> by hand (the `identity` column is FALSE).
read$summary[, c("document", "identity")]
#>        document identity
#> 1 smith2019.txt    FALSE
```

[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
matched `smith2019.txt` to “Cognitive load and retention” by its name.
Its text is about spacing and prints neither that title nor the DOI, so
`identity` is `FALSE` and
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
warns with class `gr_identity_mismatch`. The file is still read and
kept, and
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
counts the same. The column, the `warnings` cell and the audit report
list the files to check by hand. `NA` means there was nothing to check,
such as a record with only a short title.

## The review: protocol, screen, extract, write

The single-document pipeline (ingest, segment, read) answers a question.
A corpus job usually needs a table, and a review needs a table plus an
account of how it was made. Four functions cover that, each feeding the
next:

[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
→
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
→
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
→
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)

Each stage checks the object it is handed before it reads it. A
screening or extraction table missing a field, or with one of the wrong
type, stops the next stage with an error of class `gr_invalid_stage`
that names the field.
[`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
runs the same check on any stage’s object.

### One trace for the whole review

Pass the same `trace =` to
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
to collect the whole review in one place. The shared trace is a parent.
Each stage still records on a trace of its own, which its `$trace`
returns and which `hr_options(max_calls =)` is measured against, and
adds its calls to the parent when it finishes. The screening therefore
cannot spend the write-up’s ceiling, the parent’s totals are the sum of
the stages’, and each request is counted once.

[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
records its calls on `attr(outline, "trace")`, which
[`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
keeps and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
keeps as `$outline_trace`; it does not add them to `claims$trace`. To
total a review’s cost, pass one trace to every stage, or add
`attr(outline, "trace")` to the claims’ own.

### The protocol

A protocol fixes, before you read anything, which documents count, what
to collect from them, and what the write-up must cover. Fix it first: a
criterion you invent while reading fits what you have already found.

``` r

protocol <- gr_protocol(
  "revenue-review",
  question = "How did revenue change across the regional reports?",
  include  = "Reports a revenue figure",
  exclude  = "Is a forecast rather than a result",
  fields   = gr_fields(
    region  = "The region the report covers",
    revenue = gr_field("Revenue in millions of dollars", type = "number"),
    year    = gr_field("Fiscal year reported", type = "integer")
  ),
  outline  = c("Findings" = "How revenue compares across regions")
)
protocol
#> <gr_protocol 'revenue-review'>
#>   question : How did revenue change across the regional reports?
#>   include  : Reports a revenue figure
#>   exclude  : Is a forecast rather than a result
#>   fields   : region, revenue, year
#>   outline  : Findings
#>   recipe   : research
```

[`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
lists four templates to start from: `bibliography`, `claims`,
`evidence_table` and `systematic_review`.
[`gr_protocol_save()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
and
[`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
round-trip a protocol through a JSON file, so you can share it, diff it
and cite it beside the results.
[`gr_register_protocol()`](https://elkronos.github.io/harnessr/reference/gr_register_protocol.md)
adds a protocol of your own under a name, and
[`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
then lists it with the templates.

### Screening

[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
makes one call per document and drops nothing. Every document gets a
decision and a reason, and no retrieval step runs first that could
remove a source before its decision is recorded. A file that could not
be read gets `status = "failed"` and no decision, so it is not counted
as excluded. The screener may answer `"unclear"`: a screener forced to
include or exclude on an excerpt that does not settle the question loses
studies.

This stand-in screener includes the northern report and cannot decide
about the southern one:

``` r

screener <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)),
                collapse = " ")
  if (grepl("51.8", seen, fixed = TRUE)) {
    return('{"decision":"unclear","reason":"The excerpt does not say whether this is a result.",
             "criterion":null,"quote":null}')
  }
  line <- regmatches(seen, regexpr("Revenue was [0-9.]+ million dollars in fiscal [0-9]+\\.", seen))
  sprintf('{"decision":"include","reason":"Reports a revenue figure.",
            "criterion":"Reports a revenue figure","quote":"%s"}', line)
})

screened <- gr_screen(reports, protocol, client = screener)
screened$table[, c("document", "decision", "criterion", "verified")]
#>    document decision                criterion verified
#> 1 north.txt  include Reports a revenue figure     TRUE
#> 2 south.txt  unclear                     <NA>       NA
```

The reply must fit the schema the request sent. A decision outside
`include`, `exclude` and `unclear` counts as a failed call, and
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
does not guess what the model meant. A failed reply is not cached, so a
second run asks again.

`screened$forward` holds the included and unclear records, the set to
read at full text, and `screened$deferred` holds the unclear ones, for a
person to settle:

``` r

basename(screened$forward)
#> [1] "north.txt" "south.txt"
basename(screened$deferred)
#> [1] "south.txt"
```

[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
records that person’s decision. You must say who decided (`by =`). It
records when (in UTC) and, if you give a reason, why, both in the table
and as a `"screen.resolve"` step in the trace. It rebuilds `forward`,
`deferred` and `included`, and keeps the screener’s own decision in
`screener_decision`:

``` r

screened <- gr_resolve(screened, "south.txt", "include", by = "A. Reviewer",
                       reason = "The report covers fiscal 2025 actuals.")
screened$table[, c("document", "decision", "screener_decision", "resolved_by")]
#>    document decision screener_decision resolved_by
#> 1 north.txt  include           include        <NA>
#> 2 south.txt  include           unclear A. Reviewer
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
compares against `screener_decision`, so a person’s correction is not
credited to the screener. Duplicates of a resolved record take the same
decision.

`gr_screen(unclear = )` can settle some of them first. `"redraw"` asks
about each unclear record twice more and takes the decision when both
draws agree. `"second_model"` asks the model you name in `second_model`
once. Nothing else is screened again, and what stays unclear is still
yours. Both are off by default, and nobody has measured how often either
agrees with a person, so calibrate before you rely on one:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
scores what the run decided on its own. The table and the flow diagram
say a rule or a model decided, never a person:

``` r

twice <- local({
  n <- 0
  hr_mock_client(function(messages, params) {
    n <<- n + 1
    sprintf('{"decision":"%s","reason":"Reply %d.","criterion":null,"quote":null}',
            if (n == 1) "unclear" else "include", n)
  })
})
one <- tempfile(fileext = ".txt")
writeLines("The report covers actual results for fiscal 2025.", one)
again <- gr_screen(one, question = "Did revenue change?", include = "Reports actuals",
                   client = twice, unclear = "redraw")
again$table[, c("decision", "screener_decision", "resolved_by", "resolved_kind")]
#>   decision screener_decision       resolved_by resolved_kind
#> 1  include           unclear two-redraws-agree          rule
```

Pass `screened` itself to
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
It reads `$forward`, the included and unclear records, and says how many
unclear ones it reads (before 0.9.0 it read the included ones only). An
unclear record you have not settled is then extracted and can reach the
write-up, so settle it with
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
once you have read it. `screened$included` leaves the unclear ones out,
but a character vector of paths cannot carry the search, so you lose the
audit’s search section and the bibliographic columns.
`table(screened$table$criterion)` gives the breakdown a flow diagram
asks for.

### Screening titles and abstracts first

A search returns far more records than you will download. With
`screen_on = "abstracts"`,
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
reads the title and abstract of each distinct record in the export,
before you have any file:

``` r

found <- file.path(tempdir(), "found.ris")
writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Spacing and retention", "PY  - 2019",
             "DO  - 10.1000/spacing1", "AB  - We randomised 90 adults to two schedules.",
             "ER  - ",
             "TY  - JOUR", "AU  - Lee, K.", "TI  - A history of flashcards", "PY  - 2021",
             "DO  - 10.1000/cards22", "AB  - An essay.", "ER  - "), found)
by_abstract <- hr_mock_client(function(messages, params) {
  seen <- messages[[length(messages)]]$content
  sprintf('{"decision":"%s","reason":"From the abstract.",
            "criterion":"Randomised trial","quote":null}',
          if (grepl("randomised", seen)) "include" else "exclude")
})
first <- gr_screen(gr_records(found), question = "Does spacing improve retention?",
                   include = "Randomised trial", screen_on = "abstracts",
                   client = by_abstract)
first$table[, c("record_id", "title", "has_abstract", "decision")]
#>   record_id                   title has_abstract decision
#> 1         1   Spacing and retention         TRUE  include
#> 2         2 A history of flashcards         TRUE  exclude
```

A record with no abstract is screened on its title and marked `FALSE` in
`has_abstract`. `first$forward` is a record set, not the abstracts, so
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
cannot take an abstract for a paper. Download the full texts of those
records, match them, and carry on:

``` r

got <- file.path(tempdir(), "full-texts"); dir.create(got, showWarnings = FALSE)
writeLines("Ninety adults were randomised to spaced or massed practice.",
           file.path(got, "spacing1.txt"))
full <- gr_records(first$forward, files = got)
full$counts
#>                   stage n
#> 1    records identified 2
#> 2    duplicates removed 0
#> 3      records screened 2
#> 4      records excluded 1
#> 5        reports sought 1
#> 6     reports retrieved 1
#> 7 reports not retrieved 0
```

The counts carry on from the search, with the records excluded on their
abstract. Give `full` to
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
for a full-text screening, or to
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
An abstract leaves out much of what criteria ask about, so expect more
`"unclear"`, and check what was excluded with
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md).
The sheet
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
draws for that names each record and gives its title.

### Screening faster

[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
waits for each reply before it sends the next request. A thousand
records at two seconds each take over half an hour. `concurrent = 8`
sends eight at a time and gives the same table, trace and cost:

``` r

first <- gr_screen(recs, protocol, screen_on = "abstracts", concurrent = 8,
                   store = "screening-store")
```

It needs the packages future and future.apply. Use future 1.40.0 or
later: with an older one, Ctrl+C can be taken for the failure of one
request, and the run goes on. Requests go out in groups of up to 10
times `concurrent`, and only when the whole group fits inside the run’s
limits; near a limit it goes back to one at a time. A request to stop
waits for the group in flight, and an interrupted group is paid for
without its answers. Providers limit requests per minute, so raise the
number in steps.

### Knowing how good the screening is

[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
gives every document a decision, but nothing in the run shows whether
the decisions were right. If the screener discards a fifth of the
eligible studies, every later stage audits the wrong corpus.

Agreement between two runs of the model does not measure that: the runs
share weights, priors and blind spots, so both can make the same wrong
decision. You need a reference standard:
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
draws a sample for a person to screen by hand, and
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
compares the two.

``` r

# A screening run: 340 discarded, 72 kept.
big <- structure(list(table = data.frame(
  document = sprintf("rec%03d.pdf", 1:412),
  decision = c(rep("exclude", 340), rep("include", 60), rep("unclear", 12)),
  stringsAsFactors = FALSE)), class = "gr_screening")

# Sample what it threw away: that is where a permanent loss hides.
check <- gr_reference(big, n = 60, of = "excluded", seed = 1)

# ... a person fills in `human_decision`, blind to what the model said.
check$human_decision <- c(rep("exclude", 57), rep("include", 3))

gr_calibrate(big, check)
#> <gr_calibration> 60 hand-screened row(s), 3 eligible
#>   sampled from: excluded (340 of 412 screened)
#>   eligible among the excluded      5.0%  [1.7%, 13.7%]  n=60
#>   correctly excluded              95.0%  [86.3%, 98.3%]  n=60
#>   screener    eligible  not eligible
#>   include            0             0
#>   unclear            0             0
#>   exclude            3            57
#>   -> across all 340 excluded record(s) that rate implies about 17
#>      eligible studies lost (6 to 47 on the interval above).
#>   eligible records excluded: about 17 of 340; 95% upper bound 39
#>   (sampled from exclusions only: this frame estimates what was lost, not
#>    sensitivity or specificity: it contains no kept records to compute them from)
#>   ! 3 eligible studies were excluded by the screener:
#>       rec329.pdf
#>       rec330.pdf
#>       rec340.pdf
#>   ! the interval on 'eligible among the excluded' is 12.0 points wide
#>     (n=60). A sample of one stratum needs it within 10 points, or the
#>     whole stratum judged. Hand-screen more before quoting a figure.
```

The frame you sample from limits what the sample can measure. A sample
of exclusions contains no kept records, so sensitivity would compute to
0% and specificity to 100%. Both figures come from the frame and say
nothing about the screener, so
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
reports what the frame supports and refuses the rest.

[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
stores the frame as a column in the CSV, because the file gets emailed,
opened in Excel and read back a fortnight later, and an R attribute
survives none of that. In a blind sheet the column is an opaque key, so
the person filling it in cannot tell from it what the model decided. The
CSV is UTF-8 with a byte-order mark, so Excel opens accented names
intact.

A sample drawn from everything screened (`of = "all"`) supports the
rest. This one is the eight-record example from
[`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md):

``` r

tab <- data.frame(document = paste0("d", 1:8, ".pdf"),
                  decision = c("include", "include", "unclear", "exclude",
                               "exclude", "exclude", "include", "exclude"),
                  stringsAsFactors = FALSE)
ref <- data.frame(document = paste0("d", 1:8, ".pdf"),
                  human_decision = c("include", "exclude", "include", "exclude",
                                     "exclude", "include", "include", "exclude"),
                  stringsAsFactors = FALSE)
cal <- gr_calibrate(structure(list(table = tab), class = "gr_screening"), ref,
                    of = "all")
cal
#> <gr_calibration> 8 hand-screened row(s), 4 eligible
#>   sampled from: all (8 of 8 screened)
#>   sensitivity (as deployed)       75.0%  [30.1%, 95.4%]  n=4
#>   sensitivity (strict include)    50.0%  [15.0%, 85.0%]  n=4
#>   specificity                     75.0%  [30.1%, 95.4%]  n=4
#>   deferred to a person            12.5%  [2.2%, 47.1%]  n=8
#>   reading avoided                 50.0%  [21.5%, 78.5%]  n=8
#>   screener    eligible  not eligible
#>   include            2             1
#>   unclear            1             0
#>   exclude            1             3
#>   agreement, kept (include + unclear) vs excluded:
#>     kappa     0.50  [--, --]
#>     PABAK     0.50  [-0.18, 0.86]
#>     AC1       0.50  [--, --]
#>     PI 0.00, BI 0.00
#>     (no kappa or AC1 interval: Only 8 record(s); the kappa and AC1 intervals need at least 10.)
#>   agreement, strict include vs the rest:
#>     kappa     0.25  [--, --]
#>     PABAK     0.25  [-0.39, 0.73]
#>     AC1       0.26  [--, --]
#>     PI -0.12, BI -0.12
#>     (no kappa or AC1 interval: Only 8 record(s); the kappa and AC1 intervals need at least 10.)
#>   recall 75.0%  [75.0%, 75.0%]; 95% one-sided lower bound 75.0%
#>   eligible records excluded: about 1 of 4; 95% upper bound 1
#>   recall target 95.0% at 95% confidence: not met
#>   (recall is relative to the reference: the share of the records the person
#>    judged eligible that the screener kept, not of every eligible study; a
#>    study the reference missed is not counted)
#>   ! 1 eligible study was excluded by the screener:
#>       d6.pdf
#>   ! only 4 eligible studies in the sample. Every rate above rests on
#>     those 4 observations, which is why the intervals are as wide as they are.
#>     Hand-screen more before quoting a figure.
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
counts `"unclear"` as a deferral to a person, not as a miss. A record
the screener could not settle goes to a person, and counting it as a
failure would penalise the screener for passing a hard case to a person.
It reports two sensitivities:

- Sensitivity as deployed is the share of eligible studies kept, by
  `"include"` or by `"unclear"`. A shortfall here is permanent.
- Strict sensitivity is the share actively included.

The gap between them is the reading you still have to do. The “deferred
to a person” line is the rate of `"unclear"` decisions, with its
interval, and `cal$decisions` holds the 3x2 counts behind all of it.

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
reports no accuracy, and kappa only beside other statistics. At a
realistic inclusion rate, a screener that excluded everything scores
about 95% accurate and finds nothing. `cal$agreement$kept` measures
agreement on the decision sensitivity uses, kept (include or unclear)
against excluded, and `cal$agreement$strict` gives strict include
against the rest. Each table gives Cohen’s kappa, which is agreement
beyond what chance would give. Beside it are PABAK and Gwet’s AC1, two
versions of kappa that move less when one decision is rare. All three
have intervals. The prevalence index says how uneven the two decisions
are, and the bias index how much more often one rater includes than the
other. The table also gives sensitivity and specificity, and the share
of the screener’s kept records (PPV) and excluded records (NPV) the
person agrees with.
[`?hr_agreement`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
gives the formulas. With a few eligible records in a hundred, kappa
moves with prevalence as much as with agreement:

``` r

cal$agreement$kept$stats
#>             statistic estimate      lower     upper
#> 1  observed agreement     0.75  0.4092754 0.9285208
#> 2               kappa     0.50         NA        NA
#> 3               PABAK     0.50 -0.1814491 0.8570416
#> 4                 AC1     0.50         NA        NA
#> 5    prevalence index     0.00         NA        NA
#> 6          bias index     0.00         NA        NA
#> 7         sensitivity     0.75  0.3006418 0.9544127
#> 8         specificity     0.75  0.3006418 0.9544127
#> 9                 PPV     0.75  0.3006418 0.9544127
#> 10                NPV     0.75  0.3006418 0.9544127
```

`cal$agreement$kept$paradox` is `TRUE` when the prevalence index is
above 0.8 in absolute value. There, kappa reflects prevalence more than
agreement. The kappa interval is a percentile bootstrap over documents,
B = 2000, under a fixed seed, so the same sample gives the same interval
and the session’s random stream is untouched;
`cal$agreement$kept$bootstrap` holds B and the seed. The AC1 interval
uses Gwet’s variance for AC1. If the screener and the person agree on
every record, disagree on every record, or the sample holds fewer than
10 records, as here, the kappa and AC1 intervals are left empty with a
`note` saying why, instead of a zero-width interval such as \[1.00,
1.00\].

Before 0.7.0, kappa compared the screener’s three labels with the
person’s two, so every `"unclear"` counted as a disagreement. On this
example that gave 0.33, where the kept-against-excluded figure is 0.50.
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
no longer reports the old figure.

The intervals on the rates are Wilson score intervals, which stay
sensible at zero and one, where the Wald interval collapses to a point.
`$adequate` says when the sample is too small to support a claim. The
bar depends on the frame:

- In a sample of everything screened, sensitivity needs enough eligible
  studies (`min_positives`, 10 by default).
- In a sample of one stratum (exclusions, or kept records), the interval
  must be no wider than 10 points, or the whole stratum judged.

`$missed` lists the studies the screener discarded and a person did not.
Read it before any rate: each row is a study the review would have lost.

Pass the result to `gr_audit_report(calibration = )` to add it to the
report as a section, with the 3x2 counts and every statistic above. The
report then shows the figure a reviewer asks for next to the run it
describes, so you do not copy it into a methods section by hand.

### Recall against a target

Sensitivity as deployed is recall: the share of eligible studies the
screener kept. A review usually sets a target for it, such as 95%, and
claims that recall is at least the target at a stated confidence. A
sample of the exclusions alone cannot support that claim, because it
counts none of the eligible records that were kept. For that, judge
every record the screener kept and a sample of what it excluded, the
design reviewers already use. `of = "stacked"` draws both in one sheet.

Recall here is relative to the reference: the share of the records the
person judged eligible that the screener kept. An eligible study the
person also excluded is not counted against the screener, and
[`print()`](https://rdrr.io/r/base/print.html) and the audit report say
so wherever they give recall.

The target fixes how many exclusions to judge. Recall is K / (K + M),
with K the eligible records kept and M the eligible records excluded, so
a target is a cap on M. If a pilot suggests about 50 of the 72 kept
records are eligible, 95% recall allows floor(50 x 0.05 / 0.95) = 2
eligible records to have been lost among the exclusions.
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
gives the number of the 340 exclusions to judge so that, if none of them
turns out eligible, the bound on M is 2:

``` r

gr_screen_sample_size(frame = "stacked", max_lost = 2,
                      frame_n = 340)[, c("frame", "max_lost", "frame_n", "n", "n_binomial")]
#>     frame max_lost frame_n   n n_binomial
#> 1 stacked        2     340 215        508
```

215 is the exact size from the hypergeometric distribution of a frame of
340 records. The binomial rule, which ignores that the frame is finite,
asks for 508.

For a sample of everything screened (`frame = "all"`), the rule is k \>=
ln(alpha) / ln(T) eligible records with no miss: 59 for 95% recall at
95% confidence. At 5% prevalence that means drawing 1180 records. A
frame of 500 records at that prevalence holds about 25 eligible records,
too few for any sample of it to show the target. The size is then the
whole frame, and judged whole, recall is known exactly:

``` r

gr_screen_sample_size(0.95, 0.95, prevalence = 0.05,
                      frame_n = 500)[, c("positives", "n", "n_binomial")]
#>   positives   n n_binomial
#> 1        59 500       1180
```

For the stacked design, draw every kept record and 215 of the
exclusions:

``` r

stacked <- gr_reference(big, n = 215, of = "stacked", seed = 1)
nrow(stacked)
#> [1] 287

# ... a person judges every row, blind. Here 50 of the 72 kept records are
# eligible, and none of the 215 sampled exclusions.
kept <- big$table$decision[match(stacked$document, big$table$document)] != "exclude"
stacked$human_decision <- "exclude"
stacked$human_decision[which(kept)[1:50]] <- "include"

recall <- gr_calibrate(big, stacked)
unlist(recall$recall[c("estimate", "lower", "upper", "bound")])
#>  estimate     lower     upper     bound 
#> 1.0000000 0.9433962 1.0000000 0.9615385
unlist(recall$lost[c("estimate", "bound", "frame_n")])
#> estimate    bound  frame_n 
#>        0        2      340
recall$verdict$met
#> [1] TRUE
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
weights each stratum by how much of it was judged. All 72 kept records
count once, and each of the 215 sampled exclusions stands for 340 / 215
of them. Recall is the ratio of the weighted (Horvitz-Thompson) totals,
from
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md).
M is bounded exactly from the hypergeometric distribution of what the
sample found. The one-sided lower bound on recall is K / (K + M_U), here
50 / 52 = 0.962, above the target. There is no bootstrap: with no
eligible record in the sample, every resample would also find none and
give the interval \[1, 1\].

One eligible record among the sampled exclusions is enough to miss the
target. It stands for 340 / 215 records, and the bound must allow for
more than that:

``` r

one_miss <- stacked
one_miss$human_decision[which(!kept)[1]] <- "include"
missed <- gr_calibrate(big, one_miss)
round(missed$recall$bound, 3)
#> [1] 0.909
missed$verdict$met
#> [1] FALSE
```

A blind stacked sheet hides each row’s stratum and inclusion probability
inside its `sampled_from` key, one key per row, and lists the rows in
the run’s order instead of by stratum. The person filling it in cannot
tell which records the screener kept. If you draw a kept sheet and an
excluded sheet separately and join them with
[`rbind()`](https://rdrr.io/r/base/cbind.html),
`gr_calibrate(of = "stacked")` reads them the same way. On a stacked
reference the result also has `lost` (M with its bounds),
`false_exclusion`, `work_saved`, `unclear_rate`, `strata` and `verdict`.
It leaves out the agreement statistics, which unweighted would be
distorted the same way unweighted sensitivity is.

### Stopping prioritised screening early

By default
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
goes through every record, unless a spending limit stops it, so it has
no stopping point to choose. Screening in ranked order, most likely
relevant first, does: after enough irrelevant records in a row, the rest
are probably irrelevant too.
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
turns that into a test. After each screened record it gives the p-value
for recall still being below `target`, given how many records are left,
and the first point where screening may stop at `alpha`;
[`?gr_stop_test`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
gives the method’s source. Here 1,000 records are in ranked order: the
first 100 are relevant, the next 400 are not, and 500 are unread:

``` r

seen <- c(rep(1, 100), rep(0, 400), rep(NA, 500))
gr_stop_test(seen)
#> <gr_stop_test> recall target 0.95, alpha 0.05, 500 of 1000 records screened
#>   safe to stop after 453 records (100 relevant found), work saved 0.547
```

The test treats the last records screened as a random draw from those
left, and a ranking is not one. If the ranker works, the test is
cautious; if the ranker does worse than chance, you cannot trust the
test. It is also not corrected for checking after every record. Report
the rule and its settings with the result.
[`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
simulates such an order with a cheap model and no calls, and
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
accepts its result;
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
shows it.

Give
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
sources in ranked order with `stop_rule = "act"`, and it runs this test
itself and stops once it holds (`stop_target`, 0.95, and `stop_alpha`,
0.05). A record left unclear or not read may be relevant or not, so the
test has to hold however many of them are relevant, and many such
records make it stop later. To stop sooner, screen in batches, settle
each batch’s unclear records and run
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
on the decisions so far. The records left are not dropped in silence:
each keeps a row marked `"skipped"`, and
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
counts them as not screened. The caveats above hold here too, and nobody
reviews the stop.

### Several reviewers

One person’s decisions make an imperfect reference. Agreement between
two people is the yardstick for a screener’s agreement with either.
`gr_reference(reviewers = k)` writes one decision column per reviewer
and a `consensus` column for an adjudicator:

``` r

pair <- gr_reference(big, n = 40, of = "all", seed = 2, reviewers = 2)
names(pair)
#> [1] "document"         "human_decision_1" "human_decision_2" "consensus"       
#> [5] "human_note"       "sampled_from"

# ... two people screen the 40 records; the second includes three records the
# first excluded.
eligible <- big$table$decision[match(pair$document, big$table$document)] != "exclude"
pair$human_decision_1 <- ifelse(eligible, "include", "exclude")
pair$human_decision_2 <- pair$human_decision_1
pair$human_decision_2[c(3, 11, 25)] <- "include"
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
compares the screener with the reviewers’ consensus and does not guess
one. A disagreement nobody settled stops it with an error that says how
many there are:

``` r

tryCatch(gr_calibrate(big, pair), error = function(e) cat(conditionMessage(e)))
#> 3 of 40 document(s) were judged differently by the reviewers and have no `consensus` decision, starting with 'rec038.pdf'. Fill `consensus` where they disagree, or form one with gr_reference_consensus(rule = "majority") or rule = "any_include".
```

[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
forms one decision per document by a rule:

- `"majority"` takes the decision of more than half the reviewers. It
  settles a tie by the `consensus` column where that is filled, and
  otherwise as include, so a reference never excludes a record half its
  reviewers included. With two reviewers every disagreement is a tie.
- `"any_include"` carries a record forward unless every reviewer
  excluded it.
- `"adjudicated"` takes the `consensus` column and stops where it is
  empty.

`consensus_from` says how each row’s decision was reached:

``` r

table(gr_reference_consensus(pair, "majority")$consensus_from)
#> 
#>  tie kept unanimous 
#>         3        37
```

Here an adjudicator settles the three instead, and the calibration runs:

``` r

pair$consensus[c(3, 11, 25)] <- "exclude"
both <- gr_calibrate(big, pair)
both$reviewers$agreement[, c("statistic", "estimate", "lower", "upper")]
#>            statistic   estimate     lower     upper
#> 1 observed agreement  0.9250000 0.8013577 0.9741640
#> 2              kappa  0.8181818 0.5833333 1.0000000
#> 3              PABAK  0.8500000 0.6027153 0.9483279
#> 4                AC1  0.8729487 0.7245902 1.0000000
#> 5   prevalence index -0.4250000        NA        NA
#> 6         bias index -0.0750000        NA        NA
#> 7 positive agreement  0.8695652        NA        NA
#> 8 negative agreement  0.9473684        NA        NA
both$reviewers$sensitivity[, c("reviewer", "statistic", "estimate", "lower", "upper", "n")]
#>   reviewer   statistic estimate     lower     upper  n
#> 1        1 sensitivity      1.0 0.7224672 1.0000000 10
#> 2        1 specificity      1.0 0.8864866 1.0000000 30
#> 3        2 sensitivity      1.0 0.7224672 1.0000000 10
#> 4        2 specificity      0.9 0.7437892 0.9654001 30
```

The adjudicator settled the three conflicts as not eligible, and recall
is measured against that. `$worst_case` measures recall again with every
record the reviewers split on counted as eligible, the worst case for
the screener. [`print()`](https://rdrr.io/r/base/print.html) shows it
beside the main estimate:

``` r

unlist(both$recall[c("estimate", "lower", "upper")])
#>  estimate     lower     upper 
#> 1.0000000 0.6915029 1.0000000
both$worst_case[c("conflicts", "changed")]
#> $conflicts
#> [1] 3
#> 
#> $changed
#> [1] 3
unlist(both$worst_case$recall[c("estimate", "lower", "upper")])
#>  estimate     lower     upper 
#> 0.7692308 0.4618685 0.9496189
```

The screener excluded all three, so counted as eligible they are three
misses, and recall falls from 1 to 0.77. If the two figures lead to
different conclusions, the review’s claim rests on how the conflicts
were settled; say so in the report. Under `rule = "any_include"` the
consensus already counts conflicts as eligible, and the two agree.

For every pair of reviewers, `$reviewers` gives the observed agreement,
kappa, PABAK, AC1 and the prevalence and bias indices from
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
and with three reviewers or more, Krippendorff’s alpha over all of them.
It also gives each reviewer’s sensitivity and specificity against the
consensus: what one person screening alone would have missed. Each
reviewer is part of the consensus they are scored against, so these
figures run higher than they would against an independent reference, and
more so with fewer reviewers. On a stacked reference both are weighted
the way recall is.

### Extraction

[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
fills the protocol’s fields from every chunk of each included document,
then reconciles them. The result is one typed row per document. Every
filled cell carries the sentence it came from, checked against the chunk
it was attributed to. You can sort and publish a table; you cannot
compare two hundred paragraphs, one per paper.

``` r

extractor <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)),
                collapse = " ")
  n <- if (grepl("45.2", seen, fixed = TRUE)) "45.2" else "51.8"
  yr <- if (grepl("2024", seen, fixed = TRUE)) 2024 else 2025
  rg <- if (grepl("45.2", seen, fixed = TRUE)) "north" else "south"
  line <- sprintf("Revenue was %s million dollars in fiscal %d.", n, yr)
  sprintf('{"region":"%s","revenue":%s,"year":%d,
            "region__quote":"%s","revenue__quote":"%s","year__quote":"%s"}',
          rg, n, yr, line, line, line)
})

table <- gr_extract(screened, protocol, client = extractor, recipe = "fast")
table$table[, c("document", "region", "revenue", "year", "n_unverified")]
#>    document region revenue year n_unverified
#> 1 north.txt  north    45.2 2024            0
#> 2 south.txt  south    51.8 2025            0
```

Reconciling the chunks costs nothing by default. If the document
contradicts itself, `conflicts` names the field and the earliest chunk’s
value is kept; `resolve = "model"` spends one call per disagreeing field
to have the model choose instead. The table then gains a `model_picks`
column that names each field whose value the model chose. A model’s pick
is advisory: no validation against people’s judgements backs it, so
check each one against its quote.

Check `n_unverified` before you trust a row: zero means every value in
it has a quote found in the document. `table$evidence` is the long form,
one row per supported cell, with the quote, the page it is on, and
whether the quote appears there.

``` r

table$evidence[, c("document_id", "field", "quote", "verified")]
#>        document_id   field                                            quote
#> 1 f0651bef6287278d  region Revenue was 45.2 million dollars in fiscal 2024.
#> 2 f0651bef6287278d revenue Revenue was 45.2 million dollars in fiscal 2024.
#> 3 f0651bef6287278d    year Revenue was 45.2 million dollars in fiscal 2024.
#> 4 e472ebfef45d9a3c  region Revenue was 51.8 million dollars in fiscal 2025.
#> 5 e472ebfef45d9a3c revenue Revenue was 51.8 million dollars in fiscal 2025.
#> 6 e472ebfef45d9a3c    year Revenue was 51.8 million dollars in fiscal 2025.
#>   verified
#> 1     TRUE
#> 2     TRUE
#> 3     TRUE
#> 4     TRUE
#> 5     TRUE
#> 6     TRUE
```

[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
keeps a value that fails the check. To discard such values, set
`require_quote = TRUE`. Each value is read by its field’s type, so
“1,204” in an integer field is 1204, and a value the field does not
allow is reported as one it could not read.

### Agreement on extracted fields

`n_unverified` says whether a value can be found in the document. To
learn whether a person would have taken the same value, have a person
fill the same fields for a sample of documents
(`gr_label_sheet("extraction", ...)` writes the sheet; “Label sheets” in
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
shows how sheets are read back) and compare the tables with
[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md).
It matches rows on `document` and compares each field on its own, with
Krippendorff’s alpha at the field’s level of measurement: interval for
`integer` and `number` fields and nominal otherwise, unless `levels =`
names another. Alpha is 1 when the two tables agree fully and 0 when
they agree no more than chance would. Here a model and a person
extracted two fields from 40 studies:

``` r

fields <- gr_fields(
  design = gr_field("Study design", type = "enum", values = c("rct", "cohort", "case series")),
  n      = gr_field("Number randomised", type = "integer"))

studies_40 <- sprintf("s%02d.pdf", 1:40)
person <- data.frame(document = studies_40,
                     design = rep(c("rct", "cohort", "rct", "case series"), 10),
                     n = 30 + 7 * (1:40))
person$n[c(5, 30)] <- NA
model <- person
model$design[c(4, 17)] <- c("rct", "cohort")
model$n[c(9, 22, 31)] <- c(94, NA, 58)

ag <- gr_extract_agreement(model, person, fields = fields, B = 200)
ag
#> <gr_extract_agreement> 2 field(s), 40 document(s) matched
#> 
#>   field     part    level  n percent_agreement alpha  lower upper
#>  design    value  nominal 40             0.950 0.921  0.807     1
#>       n reported  nominal 40             0.975 0.789 -0.013     1
#>       n    value interval 37             0.946 0.929  0.774     1
#>  not_reported_x not_reported_y unknown
#>               0              0       0
#>               3              2       0
#>               3              2       0
#> 
#> Alpha intervals at 95%; bootstrap over documents, B = 200, seed 1.
subset(ag$pairs, x != y)
#>    document  field            x           y      x_state y_state
#> 4   s04.pdf design          rct case series        value   value
#> 17  s17.pdf design       cohort         rct        value   value
#> 49  s09.pdf      n           94          93        value   value
#> 62  s22.pdf      n not reported         184 not reported   value
#> 71  s31.pdf      n           58         247        value   value
```

A blank, `NA` or “not reported” cell means the document does not report
the field. In a nominal field that is one more category. A numeric field
cannot place it on its scale, so it gets two rows: whether the field is
reported at all, and the value where both tables report it. Alpha at the
interval level gives partial credit for a near miss, so 94 against 93
costs far less than 58 against 247; percent agreement counts both as
disagreements. Below 30 documents, or for a field that never varies,
alpha is `NA` and a note says why; read percent agreement there.

You can pass a
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
result in place of a data frame.
[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
leaves a failed row out of every field. It also leaves out an empty cell
in a row read only in part, instead of taking it as not reported, so a
document it did not read never counts as reporting nothing. A value
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
was given but could not read as the field’s type leaves an empty cell
too; the table’s `unknown_fields` column names those cells, and they are
left out the same way. A result without that column (one from an earlier
version, say) and without the answers `keep_answers = TRUE` keeps counts
them as not reported, and `ag$notes` says how many there may be.

### The write-up

[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
makes one call per section of the outline, and every section cites the
rows it rests on:

``` r

writer <- hr_mock_client(function(messages, params) {
  paste("Revenue was higher in the southern region, at 51.8 million dollars [study 2],",
        "than in the northern, at 45.2 million [study 1].")
})

review <- gr_synthesise(table, protocol, client = writer)
review$citations
#>    section study  document      document_id
#> 1 Findings     2 south.txt e472ebfef45d9a3c
#> 2 Findings     1 north.txt f0651bef6287278d
cat(review$text_marked)
#> ## Findings
#> 
#> Revenue was higher in the southern region, at 51.8 million dollars [study 2], than in the northern, at 45.2 million [study 1].
```

`review$text_marked` is the text as the model wrote it, with its
markers; `review$text` is the same with the citations rendered, which
the next section covers. `review$citations` resolves each `[study n]` to
its `document` and `document_id`.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
parses the markers back out and checks them against the rows that exist.
A marker pointing at a missing row is reported and marks its section
partial. Duplicates never reach the write-up, so no study is counted
twice.

The citation check says which rows a sentence rests on. It does not
check what the sentence says they found, and the figures are what a
reader copies out of a review.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
therefore also looks for every number in the write-up in the rows its
sentence cites, as the writer was shown them:

``` r

review$sections[, c("section", "n_cited", "n_unbacked")]
#>    section n_cited n_unbacked
#> 1 Findings       2          0
review$figures[, c("number", "studies", "backed", "basis")]
#>   number studies backed     basis
#> 1   51.8    1, 2   TRUE cited row
#> 2   45.2    1, 2   TRUE cited row
```

The check accepts a change of form, such as `.61` for 0.61 or `1204` for
1,204, but not a changed digit. A figure found nowhere, such as 54.2
written for 45.2, has `backed = FALSE`, is counted in `n_unbacked` and
raises a warning. It does not make the section partial; partial is about
citations. A figure found in the cited row was copied correctly, and it
can still be the wrong figure for the sentence.

Each figure found in a row is also linked to the field it reports, and
each carries the size of the pool it was checked against and the chance
of a match among that many values by coincidence:

``` r

review$figures[, c("number", "field", "pool", "chance")]
#>   number             field pool      chance
#> 1   51.8 revenue (study 2)    4 0.008859303
#> 2   45.2 revenue (study 1)    4 0.008859303
```

A sentence that cites nothing is checked against every row its section
was shown, and there a chance match is common: among 40 numbers, a “63%”
matches one more often than not. Such a figure counts only when its
chance is below 0.05, or when the sentence names the field it matched
(“n = 236” for a field `n`). The check marks nothing partial and sends
no request.

The writer sees each value with its check and its quote, as
`revenue: 51.8 (verified quote: "...")`, and a value whose quote did not
verify is marked as such. `review$sentences` links each sentence of the
text to the verified records it cites (studies with at least one value
whose quote verified), or flags it. `review$uncited` lists the studies
the text cites nowhere, and whether a section was shown each. A review
need not cite every study; `$uncited` only lists them. `review$values`
gives where each value was found (`document_id`, `chunk_id` and `page`),
and `review$sentences` the same for the records each sentence cites
(`document_ids`, `chunk_ids` and `pages`).

``` r

review$sentences[, c("sentence", "studies", "linked", "flag")]
#>                                                                                                                         sentence
#> 1 Revenue was higher in the southern region, at 51.8 million dollars [study 2], than in the northern, at 45.2 million [study 1].
#>   studies linked flag
#> 1    1, 2   TRUE <NA>
review$uncited
#> [1] study       document    document_id shown      
#> <0 rows> (or 0-length row.names)
```

`review$text_marked` is also what you edit.
[`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
takes the edited marker form, runs the citation, figures and sentence
checks on it again, and renders the citations and reference list from
it. A marker naming a row that does not exist stays a marker and is
reported:

``` r

edited <- paste(review$text_marked, "Both regions grew [study 1] [study 9].")
rechecked <- suppressWarnings(gr_recheck(review, edited))
rechecked$recheck$unknown
#> [1] 9
```

[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
asks a model to fix the flagged sentences by edits that cannot corrupt
the text around them: delete a sentence with a reason, insert a verified
quote word for word, copy or move a sentence, and, as a last resort,
rewrite a flagged sentence so that it cites only verified records.
[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
checks each edit, and puts back one that fails: an edit may not cite a
verified record less often, lose a heading, or make a claim stronger. It
runs at most two rounds and rechecks the result with
[`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md).
Here the writer adds a sentence that cites nothing, and a stand-in model
deletes it:

``` r

loose <- hr_mock_client(function(messages, params)
  "Revenue was higher in the south [study 2]. Growth was strong everywhere.")
draft <- gr_synthesise(table, protocol, client = loose)

fixer <- hr_mock_client(function(messages, params) {
  lines <- strsplit(messages[[2]]$content, "\n")[[1]]
  n <- sub("^([0-9]+) \\[FLAGGED\\].*", "\\1", grep("[FLAGGED]", lines, fixed = TRUE, value = TRUE))
  sprintf('{"edits":[{"op":"delete","sentence":%s,"reason":"It cites no study."}]}', n[1])
})
fixed <- gr_repair(draft, fixer)
fixed$changes[, c("op", "status", "before")]
#>       op  status                        before
#> 1 delete applied Growth was strong everywhere.
fixed
#> <gr_repair> verbatim, 1 round(s): 1 applied, 0 reverted, 0 suggested
#> Flagged sentences: 1 before, 0 after
```

`mode = "suggest"` checks the edits the same way and returns them as
tracked changes in `$changes`, leaving the write-up as it was. The
defaults, `mode = "verbatim"` and `max_rounds = 2`, are provisional: a
measurement study now under way will inform them, and any change will be
announced in NEWS. See “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

### Citations a reader can use

The model writes `[study 2]` markers and harnessr checks them. Extract
the bibliographic fields alongside your own, and the markers render as
citations, with a reference list built from the studies the finished
text cites. `cite_style =` picks the form:

- `"auto"`, the default, names the studies when the table can name all
  of them.
- `"author-year"` asks for names and warns if they cannot be produced.
- `"numeric"` gives `(1, 2)`.
- `"marker"` leaves `[study 1]` as written.

A protocol for that adds the bibliographic fields:

``` r

protocol <- gr_protocol(
  "spacing-review",
  question = "Does spaced practice improve retention in adult learners?",
  include  = "A primary study comparing spaced with massed practice",
  fields   = gr_fields(
    authors = "All authors, surname first",
    year    = gr_field("Year of publication", type = "integer"),
    title   = "Article title",
    venue   = "Journal, volume and issue",
    design  = "Study design",
    effect  = "Effect size with its interval"
  ),
  outline  = c("Included studies" = "How many, of what designs",
               "Findings"         = "The effect, and where studies disagree")
)
```

[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
takes the extraction table, so a table built by hand shows the shape it
needs:

``` r

studies <- data.frame(
  document = c("smith.pdf", "lee.pdf", "garcia.pdf"),
  status = "ok", duplicate_of = NA_character_, n_filled = 4L,
  authors = c("Smith, J., Okafor, A.", "Lee, M., Petrov, K.", "Garcia, R."),
  year    = c(2019L, 2021L, 2022L),
  title   = c("Cognitive Load and Retention in Adult Learners",
              "Spacing Effects in Online Instruction",
              "No Effect of Spacing on Procedural Skill Acquisition"),
  venue   = c("Journal of Educational Psychology 44(2)",
              "Learning and Instruction 61(4)",
              "Applied Cognitive Psychology 36(1)"),
  effect  = c("d = 0.61", "d = 0.22", "d = 0.04"),
  stringsAsFactors = FALSE
)

cite_writer <- hr_mock_client(function(messages, params)
  "Three studies met the criteria [study 1] [study 2] [study 3].")

cited <- gr_synthesise(
  studies, question = "Does spaced practice improve retention?",
  outline = c("Included studies" = "How many, of what designs"),
  client  = cite_writer,
  style   = "formal academic; hedge claims; past tense for findings"
)
cat(cited$text)
#> ## Included studies
#> 
#> Three studies met the criteria (Garcia, 2022; Lee & Petrov, 2021; Smith & Okafor, 2019).
#> 
#> ## References
#> 
#> - Garcia, R. (2022). No Effect of Spacing on Procedural Skill Acquisition. Applied Cognitive Psychology 36(1).
#> - Lee, M., Petrov, K. (2021). Spacing Effects in Online Instruction. Learning and Instruction 61(4).
#> - Smith, J., Okafor, A. (2019). Cognitive Load and Retention in Adult Learners. Journal of Educational Psychology 44(2).
```

The model still writes `[study 3]`.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
renders the citation afterwards from the table, so a citation in the
finished prose comes from the extraction and the model never asserts it.
Checking a model-written “Smith & Okafor (2019)” would mean matching its
name against a name in the table, and fuzzy matching forgives the near
misses that matter (Smith for Smyth, 2019 for 2018). `cited$text_marked`
keeps the marker form, so you can rerun the check on what you published.

If one study cannot be named, the whole review falls back to markers.
Citing some studies by name and others by number reads as a mistake, and
writing “n.d.” would assert something the extraction never found. If
your sources are awkward, ask for a `citation` field directly; parsing
an arbitrary author list is a heuristic, and harnessr treats it as one.

### Revision passes

[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
writes each section on its own, which keeps it answerable to its own
brief but leaves nothing joining the sections: terms drift, a study gets
introduced twice, and there are no transitions. `coherence = TRUE` adds
three revision passes over the finished draft:

- `"structure"` reorders and merges.
- `"cut"` removes repetition.
- `"register"` polishes sentences.

Each pass’s prompt tells it not to do the others’ job. Each is a call,
so they are off by default. Name a subset for fewer, as in
`coherence = "cut"`.

A revision pass may reorganise prose, but it may not make the review
claim more than the draft did. The passes could undo every check above
them, so
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
checks their output. A pass that fails a check is discarded, leaving
`review$draft`, the text from before the passes.

A revision that added or lost a citation is discarded. That check alone
misses the most damaging edit, which leaves the citations in place:
editing for impact deletes hedges, and the hedges carry the uncertainty.
“Three small trials suggest a modest benefit” comes back as “trials show
a benefit”, with the same markers and studies and a claim the evidence
does not carry. A revision is therefore also discarded if it:

- introduces a universal quantifier that was not there,
- uses a booster (“demonstrates”, “establishes”, “confirms”) more often
  than the draft did, or
- carries fewer hedges than the draft’s rate implies.

All three are matched on whole words. An earlier version matched bare
substrings, so “improved” counted as an instance of “prove”: a draft
saying “outcomes improved” licensed a revision saying “proves the drug
works”, and a revision that added the hedge “unproven” was rejected for
introducing a booster. Boosters are counted, so writing “demonstrates”
three times where the draft wrote it once counts as introducing it.

The hedge test scales with how much claim-bearing prose survived, so a
shorter revision may carry fewer hedges, but not none if the draft had
any. Some legitimate cuts fail: a pass that removes the most heavily
hedged sentence lowers the rate and is refused. That costs a discarded
pass and a warning, and the draft stands.

Hedges and universal quantifiers are measured on sentences that carry a
citation. Headings, framing and transitions are what an editing pass
should be free to rewrite, and “the evidence, all of which is relevant”
is not a claim. Boosters are measured on all the prose except headings:
an editing pass should not introduce “demonstrates” into a review in any
register, and the uncited framing between claims is where such a
sentence gets written.

Two more checks need no model call. A `cut` pass that did not shorten
the review is discarded. A revision pass that writes a figure its draft
did not have, or changes which studies are cited, is also discarded; the
figure check runs on the draft and again on the revised text.
`review$coherence` has one row per pass: what ran, whether it was kept
and why not, with `words_before` and `words_after`, so you can see a
pass that halved the review.

## Writing from claims instead of from rows

The write-up above was drafted from the whole table, one section at a
time, and the model goes row by row: “Smith (2019) found X. Garcia
(2022) found Y.” That enumeration is a common sign of a weak review, and
it follows from what the prompt holds. The outline has the same problem.
You fixed it before reading anything, so the review’s shape is your
hypothesis. Often the strongest thing a review can say is about
structure: that a literature splits into three incompatible measures,
and that the argument about effect size is an argument about
measurement.

[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
computes the relations between studies first. Each claim names the
studies that support it, the studies that contradict it, and the field
that distinguishes them. The stand-in below plays the model for all
three stages that follow:

``` r

claim_writer <- hr_mock_client(function(messages, params) {
  sys <- messages[[1]]$content
  if (grepl("turn a table of studies", sys, fixed = TRUE)) {
    return(paste0('{"claims":[{"claim":"Revenue is higher in the south than the north.",',
                  '"kind":"finding","supported_by":[2],"contradicted_by":[1],',
                  '"moderator":"region","scope":"one report per region"},',
                  '{"claim":"The northern region reported for fiscal 2024.",',
                  '"kind":"finding","supported_by":[1],"contradicted_by":[],',
                  '"moderator":null,"scope":"one report"}]}'))
  }
  # Asked for a second outline (see below), it groups the claims another way.
  if (grepl("<earlier_outlines>", messages[[length(messages)]]$content, fixed = TRUE)) {
    return(paste0('{"sections":[{"heading":"The comparison","brief":"south against ',
                  'north","claims":[1],"rationale":"findings"},{"heading":"The reports",',
                  '"brief":"what each covers","claims":[2],"rationale":"coverage"}]}'))
  }
  if (grepl("sections of a review", sys, fixed = TRUE)) {
    return(paste0('{"sections":[{"heading":"Where revenue is higher","brief":"the ',
                  'regional comparison","claims":[1,2],"rationale":"one comparison"}]}'))
  }
  "Revenue was higher in the south [study 2] than in the north [study 1]."
})

cm <- gr_claims(table, question = protocol$question, client = claim_writer)
cm$claims[, c("claim", "moderator", "n_support", "n_contradict", "sign_p")]
#>                                            claim moderator n_support
#> 1 Revenue is higher in the south than the north.    region         1
#> 2  The northern region reported for fiscal 2024.      <NA>         1
#>   n_contradict sign_p
#> 1            1      1
#> 2            0      1
```

The claims model sees each value with its check and its quote. By
default (`unverified = "exclude"`), a value whose quote did not verify,
or that came with none, is left out of the claims prompt, so no claim
rests on it, and `cm$unverified` lists it. Here every quote verified, so
nothing was left out:

``` r

nrow(cm$unverified)
#> [1] 0
```

`sign_p` is the exact sign test of each claim’s direction tally: its
supporting studies out of all it names. A section ranks its claims by
it, so a claim five studies agree on comes before one that three support
and three contradict. The test is two-sided, so a claim that more of its
studies contradict than support is ranked last instead, however small
its p. With five studies or fewer, no tally can reach p \< 0.05, and
`print(cm)` says so: read such a tally as a count of directions, as
[`?gr_claims`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
explains.

A moderator is the field that separates the studies for a claim from
those against it.
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
tests each moderator a claim names, declared in advance (`moderators =`)
or exploratory, and reports it in `cm$moderators`. It gives Fisher’s
exact p of the split, the smallest p a split of that many studies can
give, and a Holm adjustment over the declared ones. A split of one study
against one is always exploratory. ICEMAN is a published checklist for
judging whether such a split is believable.
[`?gr_claims`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
lists its items; you score them yourself.

The first claim splits one southern report from one northern one by
`region`, so its moderator is exploratory, and its Fisher p of 1 is the
best a split of one study against one can give:

``` r

cm$moderators[, c("claim_id", "moderator", "exploratory", "fisher_p", "min_p")]
#>   claim_id moderator exploratory fisher_p min_p
#> 1        1    region        TRUE        1     1
```

`cm$support` is the long form (`claim_id`, `study`, `role`); join it to
the extraction to reach documents and quotes.
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
checks every study number in it against the table, as the `[study n]`
markers in finished prose are checked, one link earlier:

- A study number that is not in the table is dropped and counted.
- A claim left with no supporting study is dropped.
- A `moderator` naming a column the table does not have is cleared. An
  invented explanation for a real disagreement would be the hardest
  error in this layer to spot.

`cm$dropped` records all of it, so you can tell a thin claims table from
a thin literature.

[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
then derives the sections from the claims and returns an ordinary
outline you can accept, edit or discard; `attr(outline, "claims")` holds
the assignment of claims to sections.
[`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
computes in R, with no model call, what the corpus does not contain: a
declared category nobody studied, a dimension with no variation, a claim
nobody has replicated, a disagreement nothing explains. You can check
the gap list by counting:

``` r

outline <- gr_outline(cm, client = claim_writer)
names(outline)
#> [1] "Where revenue is higher" "What is missing"
gr_gaps(cm, extraction = table)[, c("kind", "dimension", "detail")]
#>           kind dimension                                        detail
#> 1 unreplicated   claim 2 The northern region reported for fiscal 2024.
```

That outline is one grouping of the claims, and the grouping is the
review’s argument. `alternatives = 2` asks for a second: the model is
shown the first and asked to group the claims by a different principle.
`distance` counts how far each outline lies from the first, as the share
of pairs of claims that one puts together and the other apart. An
outline that groups the claims as an earlier one did, whatever its
headings, is dropped. Nothing ranks the outlines;
[`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
returns the one you choose:

``` r

two <- gr_outline(cm, client = claim_writer, alternatives = 2)
attr(two, "comparison")[, c("alternative", "sections", "claims_per_section", "distance")]
#>   alternative sections claims_per_section distance
#> 1           1        2               2, 0        0
#> 2           2        3            1, 1, 0        1
names(gr_outline_pick(two, 2))
#> [1] "The comparison"  "The reports"     "What is missing"
```

`choice = "most_distinct"` picks for you, by rule: the alternative with
the largest `distance`. That makes it different, not better.

Each outline ends with the closing section for the gaps, which holds no
claims here. The first outline is the same whatever `alternatives` is,
and a review written from a picked one records which it was.

``` r

from_claims <- gr_synthesise(table, outline = outline, question = protocol$question,
                             client = claim_writer, claims = cm,
                             gaps = gr_gaps(cm, extraction = table))
from_claims$sections[, c("section", "n_claims", "claims_missed", "n_unsupplied", "partial")]
#>                   section n_claims claims_missed n_unsupplied partial
#> 1 Where revenue is higher        2             0            0   FALSE
#> 2         What is missing        0             0            2    TRUE
```

The stand-in wrote the same sentence for the gaps section too, citing
two studies that section was not shown, so `n_unsupplied` counts them
and the section is marked partial.

With claims, `from_claims$contradictions` lists each sentence that
states a claim and cites a study on its contradicting side without a
hedge or a word of contrast. It is found by counting words, with no
model call:

``` r

from_claims$contradictions[, c("section", "claim_id", "study")]
#>                   section claim_id study
#> 1 Where revenue is higher        1     1
```

Here the stand-in’s sentence states the first claim, that revenue is
higher in the south, and cites the northern report, which the claim
lists as contradicting it. The sentence cites it as the comparison,
which is sound. The check cannot tell that from citing it as agreement,
so it flags the sentence for a person to read and marks nothing partial.

If claims come from several batches, the reconcile pass keeps two
findings apart when their words point different ways (an effect against
none, a benefit against a harm, a rise against a fall) or when they name
different populations from a short list. A merged claim takes the
wording most studies support, so the claims do not depend on the order
of the table. The check reads English words and not meaning: “improves
mood” and “reduces mood” are not told apart, since a fall can be good or
bad, and a population outside the list is not recognised, so a merge it
should have refused can still happen. The `note` of each merged claim
names the wordings it absorbed, for a person to read.

Each section now argues its own claims and is shown only the studies
those claims rest on, ordered so a twelve-person pilot no longer gets
the same space as a two-thousand-person trial. `claims_missed` runs the
citation check backwards: a section handed a claim that it does not
write up is marked partial and names the claim it left out.
`cite_style = "author-year"` and `coherence = TRUE` work here as they do
above.

The input schema for this is the `claims` protocol
(`gr_protocols("claims")`). It codes `design` and `finding` as enums so
studies can be compared mechanically, and pairs each with the paper’s
own wording so you can check the coding. `finding` is coded relative to
your question. Coding relative to the question lets a non-interventional
literature have contradictions at all, so harnessr refuses the template
until you replace its placeholder question.

The claims layer does not rank study designs when deciding emphasis:
that would assert a cohort study beats a qualitative one, and would
total per-item quality scores into one number, which hides which item
drove it. Design is a grouping variable that describes what
distinguishes the sides of a disagreement. No stage asks a model to
judge which of its own inputs are stale or wrong either. If two studies
conflict, the write-up reports both and names the conflict, because
nobody can check “the model decided this one was wrong”.

## Choosing the settings

Each group of review settings gets four parts: what it controls and
trades off, the signs in your results that point to changing it, where
its default came from, and how to test a change.
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
lists every argument of every review stage with its default.

Test a review setting the way you test a reading setting: as arms of a
benchmark, one per value, on a reference a person labelled.
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
builds the arms from a function of the setting, and “Screening settings”
in
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
compares two values of `screen_tokens` that way on 16 records, with
intervals. If a setting changes no request, the walkthrough shows its
effect on the objects above instead.

### Screening calibration: `recall_target`, `conf` and `max_width`

**What they control.** `recall_target` is the recall the screener must
be shown to reach, and `conf` the confidence of that showing:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
says the target is met when the one-sided lower bound on recall at
`conf` is at least the target.
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
takes the same two and says how many records a person must judge.
Raising either asks for more records judged by hand. `max_width` is the
widest interval a sample of one stratum may have for its headline rate
to count as adequate.

**Signs they need changing.** These are choices for the review, so do
not tune them: set them before you see the sample, from what the review
promises. A protocol that promises 95% recall needs
`recall_target = 0.95`; a field that reports recall at 90% or 99% needs
that instead. If `$verdict` is not met although the sample has no
misses, the sample is too small for the target and the screener has not
failed; draw the size
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
gives.

**Where the defaults came from.** `recall_target = 0.95` is a target
reviews commonly set, and `conf = 0.95` the conventional level; both are
choices, and neither was measured. `max_width = 0.10` was set when the
rule was written (`untested`). This default is provisional: a
measurement study now under way will inform it, and any change will be
announced in NEWS. See “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

**How to test them.** Nothing here calls a model, so you can compute the
effect of each value directly. On the stacked sheet above, judged with
no misses:

``` r

targets <- c(0.90, 0.95, 0.97)
data.frame(recall_target = targets,
           met = vapply(targets, function(t) {
             isTRUE(gr_calibrate(big, stacked, recall_target = t)$verdict$met)
           }, logical(1)))
#>   recall_target   met
#> 1          0.90  TRUE
#> 2          0.95  TRUE
#> 3          0.97 FALSE
round(gr_calibrate(big, stacked, conf = 0.99)$recall$bound, 3)
#> [1] 0.926
do.call(rbind, lapply(targets, function(t) {
  gr_screen_sample_size(recall_target = t, conf = 0.95)[, c("recall_target", "positives")]
}))
#>   recall_target positives
#> 1          0.90        29
#> 2          0.95        59
#> 3          0.97        99
```

The bound of 0.962 meets 90% and 95% but not 97%, and at 99% confidence
it falls to 0.926. A sample of everything screened needs 29 eligible
records with no miss to show 90%, 59 to show 95% and 99 to show 97%.
`max_width` decides whether the sample of 60 exclusions above is enough:

``` r

c(width_0.10 = gr_calibrate(big, check)$adequate,
  width_0.20 = gr_calibrate(big, check, max_width = 0.20)$adequate)
#> width_0.10 width_0.20 
#>      FALSE       TRUE
```

The interval on the rate of eligible records among those 60 is wider
than 10 points and narrower than 20, so the sample is adequate under the
wider bar only. A wider bar accepts a less precise figure from the same
sample.

### Deciding without a person: `unclear`, `second_model`, `stop_rule`, `stop_target`, `stop_alpha` and `choice`

**What it controls.** `unclear` and `second_model` of
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
say who settles a record the first reply left `"unclear"`. `stop_rule`,
with `stop_target` and `stop_alpha`, says whether screening may end
before every source is read. `choice` of
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
says who picks among alternative outlines.

**When to change it.** When nobody is there to decide, or there are more
unclear records than people can read, and you have calibrated on records
people judged. Raise `stop_target` or lower `stop_alpha` to stop later.
Keep the defaults for a review whose protocol promises that a person
settles each doubtful record.

**What it costs.** `"redraw"` adds two requests for each unclear record
and `"second_model"` adds one at the second model’s price, inside the
same `max_total_usd` and `max_total_calls`. Stopping early saves
requests, and can miss a study. `choice` adds nothing beyond
`alternatives`.

**Where the defaults came from.** The defaults leave each decision to a
person, as before the settings existed. 0.95 and 0.05 are those of
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md).
None of the automatic choices has been compared with people’s decisions
(`untested`).

**How to test it.** Screen a set people have already judged with
`unclear = "forward"` and again with `"redraw"`, and compare
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
on both, looking first at the studies missed. For `stop_rule`, run
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
on the full order of a finished review and see what recall it would have
stopped at.

### Screening replies: `criteria_schema`, `samples`, `sample_rule` and `sample_k`

**What it controls.** `criteria_schema` sets what each screening reply
holds. `"decision"` asks for a decision, a reason, the deciding
criterion and a quote. `"per_criterion"` also asks, for every criterion
of the protocol, whether the excerpt shows it `"met"`, `"not_met"` or
`"not_reported"`, and records the answers in a `criteria_status` column.
It then holds an exclusion to them: a reply that excludes a document
although no inclusion criterion is `"not_met"` and no exclusion
criterion is `"met"` (for example, when the excerpt does not report a
criterion) is recorded as `"unclear"`, for a person to decide.

`samples` sends each screening request that many times, as separate
draws, and `sample_rule` combines them. `"include_if_any"` includes a
document any draw included and excludes one only when every draw
excluded it, so a study one draw would keep is not lost to the others.
`"majority"` takes the decision more than half of all the draws sent
gave; a draw that was not read counts toward the total and toward no
decision, and a tie, a three-way split or too few draws read goes to a
person as `"unclear"`. `"k_of_n"` includes a document when at least
`sample_k` draws included it and, like `"include_if_any"`, excludes one
only when every draw excluded it; the rest go to a person as
`"unclear"`. At `sample_k = 1` it decides as `"include_if_any"` does.
The table then records each draw’s decision (`sample_decisions`) and the
share that included (`include_share`), and the result’s `sampling` field
names the rule.
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
and
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
read the combined `decision`, so recall is measured on what the rule
kept.

**Signs it needs changing.** Exclusions whose reasons say the excerpt
does not mention something (“the age of participants is not given”) are
exclusions for missing information, which is how screening loses
studies; `"per_criterion"` sends those to a person. A review that
reports, for each record, which criteria it met needs the column.
Decisions that change when the same record is screened again (compare
two runs at a temperature above 0) point to `samples` above 1, at that
many times the screening requests.

**Where the defaults came from.** `"decision"` is the reply screening
was written with; it has not been compared with `"per_criterion"`.
`samples = 1` sends one request per document, as before, and
`"include_if_any"` was chosen so that no study a draw would keep is
lost; neither has been compared (`untested`). `sample_k` has no default:
you choose it, and no value has been compared. These defaults are
provisional: a measurement study now under way will inform them, and any
change will be announced in NEWS. See “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

**How to test it.** `criteria_schema` changes the request (a schema and
one more instruction), so first test what it does to the same reply.
This stand-in excludes the southern report for a figure it says is not
reported:

``` r

strict_screener <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)),
                collapse = " ")
  south <- grepl("51.8", seen, fixed = TRUE)
  sprintf(paste0('{"decision":"%s","reason":"%s","criterion":"Reports a revenue figure",',
                 '"quote":null,"criteria":[',
                 '{"criterion":"Reports a revenue figure","status":"%s"},',
                 '{"criterion":"Is a forecast rather than a result","status":"not_met"}]}'),
          if (south) "exclude" else "include",
          if (south) "The excerpt does not say." else "Reports revenue.",
          if (south) "not_reported" else "met")
})
per <- gr_screen(reports, protocol, client = strict_screener,
                 criteria_schema = "per_criterion")
per$table[, c("document", "decision", "criteria_status")]
#>    document decision
#> 1 north.txt  include
#> 2 south.txt  unclear
#>                                                                       criteria_status
#> 1          Reports a revenue figure: met; Is a forecast rather than a result: not_met
#> 2 Reports a revenue figure: not_reported; Is a forecast rather than a result: not_met
```

[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
holds the southern report back as `"unclear"` instead of excluding it.
Three draws from a stand-in that includes the southern report once in
three show `include_if_any`:

``` r

draws <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)),
                collapse = " ")
  keep <- !grepl("51.8", seen, fixed = TRUE) || identical(params$draw_index, 2L)
  sprintf('{"decision":"%s","reason":"Draw %d.","criterion":"Reports a revenue figure","quote":null}',
          if (keep) "include" else "exclude", params$draw_index)
})
sampled <- gr_screen(reports, protocol, client = draws, samples = 3)
sampled$table[, c("document", "decision", "sample_decisions", "include_share")]
#>    document decision          sample_decisions include_share
#> 1 north.txt  include include, include, include     1.0000000
#> 2 south.txt  include exclude, include, exclude     0.3333333
```

Asking for two of the three draws to include holds the southern report
back for a person:

``` r

two <- gr_screen(reports, protocol, client = draws, samples = 3,
                 sample_rule = "k_of_n", sample_k = 2)
two$table[, c("document", "decision", "sample_decisions")]
#>    document decision          sample_decisions
#> 1 north.txt  include include, include, include
#> 2 south.txt  unclear exclude, include, exclude
two$sampling
#> $samples
#> [1] 3
#> 
#> $sample_rule
#> [1] "k_of_n"
#> 
#> $sample_k
#> [1] 2
```

On your own records, compare the two values against labels, one arm per
value, as in “Knowing how good the screening is” above. Here `labelled`
is an
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
of a person’s decisions:

``` r

arms <- hr_sweep(function(criteria_schema) {
  hr_arm(paste0("screen-", criteria_schema), function(item, ctx) {
    gr_screen(item, protocol, client = ctx$client, criteria_schema = criteria_schema,
              trace = ctx$trace)$table$decision
  })
}, list(criteria_schema = c("decision", "per_criterion")))
bench <- hr_benchmark(arms, labelled, runs = 5, client = my_client)
hr_report(bench)
```

`samples` is swept the same way, `list(samples = c(1, 3))`, at three
times the screening requests for the second arm.

### Extraction: `resolve`, `agreement_columns`, `require_quote` and `require_sign`

**What they control.** `resolve` decides what happens when two chunks of
one document give different values for a field:

- `"first"` keeps the earlier value and records the disagreement in
  `conflicts`, at no cost.
- `"vote"` keeps the value most chunks gave, also at no cost; a tie goes
  to the earliest value, as under `"first"`.
- `"model"` spends one request per disagreeing field to choose, and
  names each field it chose in a `model_picks` column. Treat those
  values as advisory and check them against their quotes.

`agreement_columns = TRUE` adds a `<field>_agreement` column (how many
of the chunks that reported the field give its most common value, as
`"2/3"`) and a `<field>_conflict` column for each field; it changes no
request. `require_quote = TRUE` drops any value whose quotation does not
verify, so the table holds fewer values, each with a quotation found in
the document. A number whose sign differs from its quotation, such as
3.2 quoted from “-3.2”, is always noted in `notes$sign_mismatch`;
`require_sign = TRUE` also stops it counting as verified.

**Signs they need changing.** Many rows with `conflicts` filled, on
fields where the later value is the right one (a corrected figure, a
final sample size after dropouts), point to `resolve = "model"`, or to
`"vote"` when the value most chunks repeat is usually the right one.
Turn on `agreement_columns` to see how lopsided each conflict is.
`n_unverified` above zero on fields you will publish points to
`require_quote = TRUE`, or to reading those values by hand. A protocol
that says “no quote, no datum” needs it on.

**Where the defaults came from.** `"first"` costs nothing and keeps
every disagreement visible; it has not been compared with `"model"` or
`"vote"`. `agreement_columns = FALSE` keeps the table’s columns as they
were. `require_quote = FALSE`, so no extracted value is thrown away
unasked; `n_unverified` counts the same values without dropping them.
All three are `untested`. These defaults are provisional: a measurement
study now under way will inform them, and any change will be announced
in NEWS. See “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

**How to test them.** `require_quote` changes no request, only which
values are kept, so one run shows its effect:

``` r

strict <- gr_extract(screened, protocol, client = extractor, recipe = "fast",
                     require_quote = TRUE)
c(kept_all = sum(!is.na(table$table$revenue)),
  kept_quoted = sum(!is.na(strict$table$revenue)))
#>    kept_all kept_quoted 
#>           2           2
```

Every value the stand-in gave carries a quotation found in its document,
so both keep the same values here. On your own documents, compare the
two tables with
[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
against a person’s, as above. `resolve` changes requests only where
chunks disagree, so test it as arms on a labelled reference, one arm per
value. With `fields_ref` an
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
of documents labelled with a person’s value for one field and
`my_client` your client:

``` r

arms <- hr_sweep(function(resolve) {
  hr_arm("extract", function(item, ctx) {
    gr_extract(item, protocol, client = ctx$client, resolve = resolve,
               trace = ctx$trace)$table$revenue
  })
}, list(resolve = c("first", "vote", "model")))
bench <- hr_benchmark(arms, fields_ref, runs = 5, client = my_client)
hr_report(bench)
```

`"first"` and `"vote"` send the same requests, so
`hr_sweep_check(bench)` lists the `"vote"` arm as sending what `"first"`
sent: only the value kept differs. `agreement_columns` changes no
request either, so one run shows it:

``` r

agreed <- gr_extract(screened, protocol, client = extractor, recipe = "fast",
                     agreement_columns = TRUE)
agreed$table[, c("document", "revenue", "revenue_agreement", "revenue_conflict")]
#>    document revenue revenue_agreement revenue_conflict
#> 1 north.txt    45.2               1/1            FALSE
#> 2 south.txt    51.8               1/1            FALSE
```

The `"fast"` recipe cuts chunks of up to 4,000 tokens, so each of these
short reports is one chunk, every agreement here is `"1/1"` and nothing
conflicts. On documents cut into many chunks, read a field with `"1/3"`
and a conflict by hand.

### Synthesis: `unverified`, `coherence_rounds`, `figure_bands`, `prominence` and `revision_check`

**What they control.**

- `unverified`, on
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  says whether the claims prompt leaves out a value whose quote did not
  verify (`"exclude"`) or shows it marked unverified (`"include"`).
- `coherence_rounds` is how many rounds each revision pass of
  `coherence` may run. Each round is a request, and each round is
  checked as a single pass is.
- `figure_bands` sets how near a value a qualified figure must be to
  count as backed: “about 50” within `about` of a value (10%), “more
  than 50” within `over` above it, “fewer than 50” within `under` below
  it. It sends nothing; it changes what `$figures` reports.
- `prominence` sets the shares of a section’s claims, by rank, that the
  writing prompt asks for two or three sentences and for one or two. It
  is used only with `claims`, and shares out the sentence budget over
  claims ranked by the sign test of their direction tally, then by study
  weight.
- `revision_check = "judge"` puts a model judge behind the word-counting
  guard of the `coherence` passes. The judge grades each sentence a kept
  revision changed against the draft sentences it came from, and flags
  one that claims more (“is associated with” made “reduces”, which no
  word list catches) or says what they do not. It costs a request per
  changed sentence. It only flags: the revision is kept as it was, and a
  person reads the flags.

**Signs they need changing.** A long `cm$unverified` list for values you
can see in the documents points to the extraction’s quotes, not to
`"include"`. Look at why the quotes failed. A `$coherence` table where
the last allowed round still changed the text, with nothing discarded,
points to another round. `$figures` rows with `backed = FALSE` for a
rounded figure that is right (“about 50 million” for 51.8) point to a
wider `about`; rows backed for a figure you would call wrong point to a
narrower one. Sections that give a minor claim as much space as the main
finding point to a smaller `top` share. A kept revision whose claims
read stronger than the draft’s, compared by hand with `$draft`, points
to `revision_check = "judge"`.

**Where the defaults came from.** `unverified = "exclude"` follows the
rule that a claim should rest on what the documents were found to say;
it has not been compared with `"include"`. `coherence_rounds = 1`, one
round per pass, as before the setting existed; nothing has measured more
than one round.
`figure_bands = c(about = 0.10, over = 0.25, under = 0.25)` was set when
the check of figures was written, and
`prominence = c(top = 1/3, middle = 1/3)`, thirds, when claims were
added. `revision_check = "lexicon"` keeps the guard as it was; the judge
is not validated against people’s labels. All are `untested`. These
defaults are provisional: a measurement study now under way will inform
them, and any change will be announced in NEWS. See “Where defaults come
from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

**How to test them.** Test `figure_bands` on a draft; it sends no
request. Here the writer rounds 51.8 to “about 50”:

``` r

rounder <- hr_mock_client(function(messages, params) {
  "Revenue was about 50 million dollars in the south [study 2]."
})
bands <- function(about) {
  syn <- gr_synthesise(table, protocol, client = rounder,
                       figure_bands = c(about = about))
  cbind(about = about, syn$figures[, c("number", "backed")])
}
rbind(bands(0.10), bands(0.02))
#> Warning in synth_figures(sections, revised$text, used, rendered, question, : 1
#> figure(s) in the review are not in the rows their sentence cites, nor in
#> anything else the writer was shown (50 in 'Findings'). Each is arithmetic the
#> sentence does not show, or the writer's invention: check it against its study
#> before quoting it (see `$figures`). No section is marked partial for this,
#> which is about citations, and those are checked apart.
#>   about number backed
#> 1  0.10     50   TRUE
#> 2  0.02     50  FALSE
```

“About 50” is within 10% of 51.8 but not within 2%, so under the
narrower band the figure is unbacked and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
warns.

Test `revision_check` on one revision. Here the revising model turns the
draft’s “was higher in” into “caused”, and a stand-in judge calls that
stronger:

``` r

strengthen <- hr_mock_client(function(messages, params) {
  if (grepl("You grade one response", messages[[1]]$content, fixed = TRUE)) {
    stronger <- grepl("caused", messages[[2]]$content, fixed = TRUE)
    return(if (stronger) '{"verdict": "stronger", "reason": "A comparison became a cause."}'
           else '{"verdict": "holds", "reason": "The same claim."}')
  }
  if (grepl("<draft>", messages[[length(messages)]]$content, fixed = TRUE)) {
    return("## Findings\n\nThe southern market caused higher revenue [study 2].")
  }
  "Revenue was higher in the south [study 2]."
})
checks <- lapply(c("lexicon", "judge"), function(check) {
  syn <- suppressWarnings(gr_synthesise(table, protocol, client = strengthen,
                                        coherence = "register", revision_check = check))
  syn$coherence
})
checks
#> [[1]]
#>       pass round  ran kept lost added reason words_before words_after
#> 1 register     1 TRUE TRUE <NA>  <NA>   <NA>            6           6
#> 
#> [[2]]
#>       pass round  ran kept lost added reason words_before words_after flagged
#> 1 register     1 TRUE TRUE <NA>  <NA>   <NA>            6           6       1
```

Both kept the revision: the word-counting guard finds no stronger word
in “caused”, and the judge only flags. Under `"judge"` the `flagged`
column counts the sentence, and `$revision_flags` holds it with the
judge’s reason.

`coherence_rounds` and `prominence` change what is sent, so test them as
arms. Here `review_ref` is an
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
of review questions labelled by a person, `my_scorer` an
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
(or a judge validated as in
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md))
and `my_client` your client:

``` r

arms <- hr_sweep(function(rounds) {
  hr_arm("write", function(item, ctx) {
    gr_synthesise(item$table, item$protocol, client = ctx$client, coherence = TRUE,
                  coherence_rounds = rounds, trace = ctx$trace)$text
  })
}, list(rounds = c(1, 2, 3)))
bench <- hr_benchmark(arms, review_ref, runs = 5, client = my_client, scorer = my_scorer)
hr_report(bench)
```

The judge need not be the writer. A model tends to favour its own prose,
so give `revision_check` a list to ask another:
`revision_check = list(client = other_client, model = "its-model", effort = "low")`.

`revision_check` is swept the same way, one arm per check:

``` r

check_arms <- hr_sweep(function(check) {
  hr_arm(paste0("write-", check), function(item, ctx) {
    gr_synthesise(item$table, item$protocol, client = ctx$client, coherence = "register",
                  revision_check = check, trace = ctx$trace)$text
  }, params = list(revision_check = check))
}, list(check = c("lexicon", "judge")))
length(check_arms)
#> [1] 2
```

``` r

bench <- hr_benchmark(check_arms, review_ref, runs = 5, client = my_client,
                      scorer = my_scorer)
hr_report(bench)
```

### Synthesis: `context_policy` and `context_order`

**What they control.** A write-up never leaves a study out to fit a
prompt: a section too large for one is drafted in batches and merged.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
cuts two things. The gaps are cut to a quarter of the model’s input
room, and a batch draft too long for a merge is cut before the merge.

- `context_policy` takes an
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  for both cuts. The gaps are fitted line by line, each line a piece
  named `"gap 1"`, `"gap 2"` and so on, with its kind and dimension as
  its title. `overflow = "stubs"` lists the lines cut away under the
  gaps the closing section is given, and `disclose_subset` adds a line
  such as “40 of 300 gaps shown; do not state totals”. A batch draft cut
  for a merge is the piece `"findings"`: its `keep` rule and the
  policy’s `marker` apply, and `order_merges = TRUE` places the drafts
  by `context_order`.
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  covers the marker, the stubs and the subset line.
- `context_order` places a section’s claims in its prompt: in their rank
  (`"relevance"`), by claim number (`"document"`), or with the highest
  ranked at the start, the next at the end and the lowest in the middle
  (`"edges"`). Each claim keeps the sentence budget its rank gave it.

**Signs they need changing.** A closing section that states a count of
gaps after a `gr_gaps_truncated` warning points to `disclose_subset`.
One that leaves out a kind of gap you can see in `$gaps` points to
`overflow = "stubs"`. A section that misses claims from the middle of a
long list (`claims_missed`) points to `context_order = "edges"`, which
leaves the lowest ranked claims there, or to `"document"` when the
claims follow an order of their own.

**Where the defaults came from.** `context_policy = NULL` makes the cuts
the write-up made before the setting existed: the gaps cut at a line,
and drafts cut at their start with `" ...[truncated]"`.
`context_order = "relevance"` keeps the rank order the sections were
written in. Neither is compared with the alternatives; both are
`untested`. These defaults are provisional: a measurement study now
under way will inform them, and any change will be announced in NEWS.
See “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

**How to test them.** With a policy set, the write-up runs as before
when nothing needs cutting. The gaps here are short, so this policy
changes no request:

``` r

told <- gr_synthesise(table, outline = outline, question = protocol$question,
                      client = claim_writer, claims = cm,
                      gaps = gr_gaps(cm, extraction = table), context_order = "document",
                      context_policy = hr_context_policy(
                        overflow = "stubs",
                        disclose_subset = "{shown} of {total} gaps shown; do not state totals."))
told$sections[, c("section", "n_claims", "partial")]
#>                   section n_claims partial
#> 1 Where revenue is higher        2   FALSE
#> 2         What is missing        0    TRUE
```

Both change what is sent when they act, so test them as arms on a corpus
large enough to need the cuts:

``` r

arms <- hr_sweep(function(order) {
  hr_arm(paste0("order-", order), function(item, ctx) {
    gr_synthesise(item$table, outline = item$outline, question = item$question,
                  client = ctx$client, claims = item$claims, context_order = order,
                  trace = ctx$trace)$text
  }, params = list(context_order = order))
}, list(order = c("relevance", "document", "edges")))
bench <- hr_benchmark(arms, review_ref, runs = 5, client = my_client, scorer = my_scorer)
hr_report(bench)
```

## Counting and reporting the run

[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
returns the numbers a flow diagram is made of, from what the run already
recorded.
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
accounts for every source at every stage it reached, so no source leaves
the count without a row saying why:

``` r

gr_flow(screened, table)[, c("stage", "n")]
#>                      stage n
#> 1            sources given 2
#> 2       duplicates removed 0
#> 3                 screened 2
#> 4                  include 2
#> 5                  exclude 0
#> 6                  unclear 0
#> 7        could not be read 0
#> 8    screening call failed 0
#> 9     resolved by a person 1
#> 10      kept for full text 2
#> 11   deferred to full text 0
#> 12          extracted from 2
#> 13        reported nothing 0
#> 14            read in part 0
#> 15          failed to read 0
#> 16      values unsupported 0
```

The records screened split into rows that sum to “screened”: include,
exclude, unclear, could not be read (no screening call was made, because
the file could not be read or a spending limit came first) and screening
call failed (a call was made and its reply failed or was not the form
asked for). When `stop_rule = "act"` stopped the screening, a “not
screened” row counts the records it left. “resolved by a person” counts
the decisions a person made with
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md);
“resolved by a rule” and “resolved by a model” appear when
`unclear = "redraw"` or `"second_model"` settled some records; “kept for
full text” is `$forward`, and “deferred to full text” is the unclear
part of it, `$deferred`. Pass `records =` to start the counts at
identification, and `claims =` to add the claim-level counts.

[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
writes the whole chain to one self-contained HTML file, for the reviewer
or co-author who asks “how do you know?”. It holds:

- the protocol as fixed in advance;
- every setting each stage ran with, and an id for each prompt’s text
  (also on each result, as `attr(screened, "settings")`);
- what happened to every document: the screener’s decision, and who
  resolved each record, when and why;
- every value with its quote and page, and whether the quote is there;
- what was written, and which rows each claim rests on;
- every claim with the studies for and against it, and where each one
  ended up;
- what it cost.

It takes the objects the run already produced:

``` r

gr_audit_report("audit.html", screening = screened, extraction = table,
                synthesis = from_claims, claims = cm, protocol = protocol,
                calibration = cal)
```

`records =` takes the search when the run had one, `recall =` a
[`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
result, and every argument is optional except the path and at least one
stage to report on.

The report’s header gives the time it was written and the harnessr
version that wrote it. Below them, for each stage, it gives when that
stage ran and the version that ran it, read from the stage’s own trace.
The times sit side by side without comparison, so a report written
months after the run shows both times and nothing more. The report
checks only the version, and flags a stage run on a version other than
its own:

``` r

page <- gr_audit_report(tempfile(fileext = ".html"), screening = screened,
                        extraction = table, open = FALSE)
grep("UTC</td>", readLines(page), value = TRUE)
#> [1] "<tr><td>screening</td><td>2026-12-30 07:25:42 UTC</td><td>0.9.0.9001</td></tr>" 
#> [2] "<tr><td>extraction</td><td>2026-12-30 07:25:44 UTC</td><td>0.9.0.9001</td></tr>"
```

The report puts the failures near the top and counts them there:
unverified quotes, documents that could not be read, screening calls
that failed or came back in the wrong form, and citations pointing at
rows that do not exist. It also states the limits of the checks. A
quoted sentence that occurs in the document is not evidence that it
supports the value taken from it. Each check looks at one thing: a quote
is in the chunk it was credited to, a number is one its quote states, a
citation names a row the section was given, and a figure in the write-up
is in what the writer was shown for that sentence. None of them confirms
that a value or a sentence is right. The `"entailment"` verifier asks a
model whether a passage supports a claim and backs its verdict with a
verbatim quote
([`?hr_verify`](https://elkronos.github.io/harnessr/reference/hr_verify.md)).
Use it as advice, beside these checks, never in place of a person.

## Next

- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  spending limits, caching a run so it is paid for once, and replaying
  it offline.
- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  the calls each stage makes, and the trace that records them.
- [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md):
  how each document is read, which `recipe =` chooses for
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  label sheets, comparing recipes and models on a labelled set with
  intervals, and baselines that use no model.
- [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md):
  a model judge validated against people, and human scores read from
  sheets.
- [`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  [`?gr_screen_sample_size`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
  [`?gr_screen`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`?gr_synthesise`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md):
  every argument, with the reasoning behind the defaults.
