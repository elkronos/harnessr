# Ask one question of many documents

The counterpart to
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md):
that runs several recipes over one document, this runs one recipe over
many. Returns one tidy row per document, so the result is a data frame
you can write out or join.

## Usage

``` r
gr_read_many(
  sources,
  question,
  recipe = "thorough",
  client = NULL,
  store = NULL,
  on_error = c("continue", "stop"),
  max_total_usd = NULL,
  max_total_calls = NULL,
  keep_answers = TRUE,
  recursive = FALSE,
  trace = NULL,
  ...
)
```

## Arguments

- sources:

  A character vector of file paths, or a single directory, or raw text,
  or a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  or a
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  result, either of which also carries the search forward to the audit.
  A directory, and a vector of paths that all exist, are both filtered
  to the extensions some registered extractor claims, so which files are
  picked up follows
  [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
  including any you registered yourself. Raw text, a mixed vector and a
  [`list()`](https://rdrr.io/r/base/list.html) of sources are passed
  through untouched, and a web address is downloaded as
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  downloads one.

- question:

  The question, asked of every document.

- recipe:

  One recipe, applied to every document.

- client:

  An
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md).
  `NULL` (the default) builds one from the session's settings: the
  requests go to your provider and are billed, and without an API key
  the call stops with an error of class `gr_auth_error`. To try the call
  for free, give an
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md).
  Wrap the client in
  [`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
  for a long run: with a durable cache directory, a restart pays for
  nothing it has already answered. A closure-backed client
  ([`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  or
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md))
  reuses a cache or a `store` across sessions only if it was given a
  stable `id`; see
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  for why.

- store:

  Optional directory. Each document's result is written there as it
  completes and restored on a later run instead of being read again. An
  interrupted run then resumes where it stopped. Only a document read in
  full is written, so one that failed (see `status` below) is read again
  by the next run. An entry is restored only for the same document,
  question, recipe, tokenizer and client configuration: model, endpoint,
  `extra_body`, embedding model and embedder. A file is the same
  document when its path, size and content are, whatever its
  modification time or the session's time zone. For older entries, local
  text and Markdown are checked for embedded NULs before reuse. Affected
  files go through ingestion again, as do older entries for compressed
  UTF-16 or UTF-32 files. The code of a cleaner, extractor, segmenter,
  reader, embedder or tokenizer you registered counts too, so documents
  are read again once you correct it. For a web address, every extractor
  you registered counts, unless the recipe names one. Values such a
  function captures and helpers it calls are not seen: after changing
  one, use a new store. A result that cannot be written gives one
  warning a run, and its document is read again by the next run. An
  entry that is not plain data, as a file planted in a shared directory
  could be, is ignored and the document read again.

- on_error:

  `"continue"` (default) records the failure and moves on; `"stop"`
  aborts. With `"continue"`, one unreadable file does not stop the run.

- max_total_usd:

  Stop once the run has spent this much, in US dollars: 25 when `NULL`,
  the default, and no limit when `Inf`. The 25 is five times the default
  limit for one document. The run says so before it starts, and with
  `Inf` the result and its printout record that the ceiling is off. At
  the ceiling the run marks the remaining documents `"skipped"`, except
  any restored from `store`, which costs nothing. This is a *corpus*
  ceiling and is separate from `hr_options(max_cost_usd =)`, which is a
  limit per document. It needs a model with a registered price: against
  one without, cost is *unknown* rather than zero, the ceiling cannot be
  enforced, and you get a `gr_corpus_cost_unknown` warning. The one
  exception is an embedding model with no price (the chat model priced):
  the ceiling is then checked against the priced spend, which leaves out
  only the embeddings requests, and a `gr_corpus_cost_floor` warning
  names the model and says how to register it. `cost_usd` stays `NA`
  either way, since what those documents cost in full is not known.

- max_total_calls:

  Stop *before* a document once the run has made this many requests,
  marking the rest `"skipped"`, except any restored from `store`, which
  makes no request. Requests are counted as `hr_options(max_calls =)`
  counts them: model calls and requests to an embeddings endpoint alike,
  so a document read with `"needle"` through an API embedder spends more
  of it than its model calls alone, and more than the "model calls" a
  printed trace shows. The counterpart to `max_total_usd` for runs whose
  model has no registered price, and the only ceiling that bounds the
  run rather than each document: `hr_options(max_calls =)` is per
  document, so a corpus can make `length(sources)` times that many. It
  is checked before each document, so the run can overshoot by at most
  one document's calls, as `max_total_usd` can overshoot by one
  document's cost.

- keep_answers:

  Keep every
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)
  in the result. Set `FALSE` for a large corpus, where holding every
  trace and evidence table can exhaust memory.

- recursive:

  Descend into subdirectories when `sources` is a directory. When it is
  `FALSE`, a message counts the readable files left out there.

- trace:

  An
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  to fold this run's accounting into, so several stages of one review
  add up to one figure. It is a *parent*: this run still gets its own
  trace, which is what `$trace` returns and what
  `hr_options(max_calls =)` is measured against. Running a stage
  directly on a shared trace would charge the previous stage's calls
  against this one's ceiling. Omit it and there is no parent.

- ...:

  Overrides applied to the recipe, as in
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md).

## Value

An object of class `gr_corpus`: `summary` (one row per document),
`answers` (named list, empty when `keep_answers = FALSE`), `sources`
(the sources as read, aligned row for row with `summary`;
`summary$document` is a display label and cannot be turned back into a
path), `records` (the
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
the corpus came from, or `NULL`), `trace` (every call made *this run*),
`store` and `unenforced` (the ceilings given that could not act, as
`max_total_usd` cannot for a model with no price; empty when each did),
and `max_total_usd` (the ceiling held to: `Inf` when it was switched
off, `NA` when the model has no price, so it could not act).

## The summary

`document`, `document_id`, `answer`, `not_found`, `partial`, `reader`,
`chunks`, `chunks_used`, `calls`, `cached`, `tokens_in`, `tokens_out`,
`cost_usd`, `seconds`, `status`, `duplicate_of`, `error`, `warnings`,
`priced`, `as_of`, `certain`.

`warnings` holds what harnessr warned about while reading that document,
joined with `" | "`, or `NA` when it raised nothing. The warnings still
print as they happen; this column ties each one to its document.

`priced`, `as_of` and `certain` say where `cost_usd`'s prices came from,
as in
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md):
`priced` is `TRUE` when every model the document's requests were billed
to has a price, `as_of` is the oldest month among those prices, and
`certain` is `TRUE` when every model's registry entry is a fact. All
three are `NA` for a document with no requests, and for a row restored
from a store written before these columns existed.

With `premise = TRUE` in the recipe's read spec (see
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md))
there is one more column, after `certain`: `premise`, the sentence in
which the model said what the document states instead of the question's
premise, or `NA` when it reported nothing contradicting it. Such a row's
`answer` is that sentence and its `not_found` is `FALSE`.

If the sources come from a
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
or a
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
result that carries one, there is one more column, last: `identity`,
whether the file is the paper its record names. `gr_read_many()`
searches the first 6,000 characters of the cleaned text for the record's
DOI, as a whole DOI, and for its title, compared as deduplication
compares titles (letters and digits only, case and accents folded, HTML
markup such as `<i>` taken out of the record's title). If the recipe's
cleaning removes digits (`remove_numbers`, as the legacy preset does),
the DOI is not looked for and the title is compared without its digits.
`TRUE` when either is there; `FALSE` when the record has a title of 12
or more letters or digits and neither is there, which warns with class
`gr_identity_mismatch` and adds the warning to `warnings`; `NA` when
there was nothing to check (no text, a skipped row, a record with only a
DOI the opening does not print, or a short title). A record matched to
its file by first author and year is the case this catches: another
paper by the same author in the same year. Nothing is dropped and
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
counts the same; the column says which documents to check by hand. A row
restored from `store` keeps its check only when the run that stored it
checked the file against the same record (the same title and DOI).
Otherwise its `identity` is `NA`, the stored mismatch warning is taken
out of `warnings`, and a note there says that the check needs the
document read again, because the store does not keep the document's
text. A run over files alone has no `identity` column, even for a row it
restores from a store that a run over a
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
wrote, and that row loses the stored mismatch warning.

`document` is a filename and `document_id` is the hash of the cleaned
text (and of the pages that never became text, when there are any). Cite
with the second: a filename changes when the file is renamed, collides
between folders, and does not exist at all for a document passed as
text, while the id is the same string for the same document in every run
and on every machine with the same OCR setup. Two copies of one paper
share an id, which is the same fact as the duplicate detection below.

`status` is `"ok"`, `"failed"`, `"skipped"` (the corpus ceiling was
reached first), `"restored"` (read from `store`, not re-read now) or
`"duplicate"` (see below). A document that a limit stopped before it was
read in full is `"failed"` too, with the limit in `error` and its
partial answer in `answers`; it is not written to `store`, so a resumed
run with a higher limit reads it again. That holds for every limit:
`max_calls`, `max_cost_usd`, `max_tokens_total`, `max_output_tokens` and
`allowed_models` (see
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)),
and the time and step limits of
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md).
An entry that an earlier version stored for such a document is not
restored either. One refusal does not count: when `allowed_models`
leaves out only the embedding model, the chunks are ranked on lexical
vectors and the answer is `partial`. A document is also `"failed"` when
one of its model requests failed (a network error, a 5xx or 429 after
the retries, a refusal, a reply that was not the JSON asked for):
`error` says how many and gives the first error, the partial answer is
in `answers`, and a resumed run reads it again rather than restoring
what the failure left. A request the pipeline recovered from does not
count: an embeddings request that failed and was replaced by lexical
vectors leaves the document `"ok"` and stored. `partial` is set when
those vectors ranked the chunks the reader sent (`retrieve`, `rerank`,
`iterative`), but not when they only placed a semantic segmenter's cuts;
that, like a proposition batch kept as written, shows in `warnings`, and
a contextual header that could not be written only in the trace's
`errors` (see
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)).
A row that a limit or a failed request stopped keeps `document_id`,
`reader` and the chunk counts, since the text was read; only `answer`
and `not_found` are left `NA`. A restored row keeps the numbers from
when that document was first read, so its `cost_usd` is what it cost
then, not what this run spent. Take the run's own spend from
`hr_trace_cost(x$trace)`, not from the column's sum.

## Documents that are the same document

The same paper reaches you from three databases under three filenames.
Each source is extracted and cleaned, and a document whose cleaned text
(and set of unread pages) is identical to one already read this run is
not read again: its row is filled in from the first copy, except for
`warnings` and what it cost, which are its own; `status` is
`"duplicate"` and `duplicate_of` names the row it repeats. Each run
decides this afresh, for a restored row too: a copy whose first copy is
not in this run is the first copy now. Nothing is dropped (every source
you passed still has a row), so `subset(x$summary, is.na(duplicate_of))`
is the deduplicated set and `sum(!is.na(x$summary$duplicate_of))` is the
number to report as removed.

An
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
already makes the second copy's calls free. This check keeps the copy
from appearing in the results as a second, independent document, which
would count one study twice in a synthesis.

The comparison is exact, on cleaned text. Two typesettings of one paper
are two documents here; matching those needs bibliographic metadata, not
text.

## Budgets

Every document gets its own trace, so `hr_options(max_calls =)` and
`hr_options(max_cost_usd =)` apply per document exactly as they would if
you read it alone. One enormous document therefore cannot starve the
rest.

Limits per document leave the run itself unbounded: two hundred
documents under a 400-call ceiling is a *corpus* ceiling of eighty
thousand calls. The run-level ceilings are `max_total_calls`, checked
before each document, and `max_total_usd`, checked after each one
because what a document costs is not knowable until it has been read.
The second is on by default. With no `max_total_calls` either, the run
says once how many calls it may make rather than leaving you to
multiply.

## One document at a time

It reads documents one at a time. The per-worker traces of the parallel
helper could carry the accounting, but duplicate detection, the resume
store and both run-level ceilings depend on order, and a parallel loop
would have to serialise on each of them. Within a document,
`hr_options(parallel = TRUE)` already applies.
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
whose requests do not depend on one another, can send several at once:
see its `concurrent`.

## See also

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Reading many documents"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")

a <- tempfile(fileext = ".txt"); writeLines("Revenue was 45.2 million.", a)
b <- tempfile(fileext = ".txt"); writeLines("Revenue was 51.8 million.", b)

out <- gr_read_many(c(a, b), "What was revenue?", "fast", client = cl)
#> This run stops once it has spent 25 US dollars in all, the default. Set `max_total_usd` to change that; Inf switches it off.
#> 2 document(s), and hr_options(max_calls) is 400 PER DOCUMENT, so this run may make up to 800 call(s). Pass max_total_calls = to cap the run.
#> [1/2] file1b031d0340bb.txt
#> Extracting 'file1b031d0340bb.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~11 tokens (0 chars removed by cleaning).
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> [2/2] file1b0342b99c00.txt
#> Extracting 'file1b0342b99c00.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~11 tokens (0 chars removed by cleaning).
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
out$summary[, c("document", "answer", "not_found", "status")]
#>               document                            answer not_found status
#> 1 file1b031d0340bb.txt Revenue was 45.2 million dollars.     FALSE     ok
#> 2 file1b0342b99c00.txt Revenue was 45.2 million dollars.     FALSE     ok

# A missing file gives one bad row, and the run goes on.
bad <- gr_read_many(c(a, "no-such-file.txt"), "What was revenue?", "fast", client = cl)
#> This run stops once it has spent 25 US dollars in all, the default. Set `max_total_usd` to change that; Inf switches it off.
#> 2 document(s), and hr_options(max_calls) is 400 PER DOCUMENT, so this run may make up to 800 call(s). Pass max_total_calls = to cap the run.
#> [1/2] file1b031d0340bb.txt
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> [2/2] no-such-file.txt
#> Warning: Document 'no-such-file.txt' failed: File not found: 'no-such-file.txt'. If you meant to pass document text rather than a path, it must not end in something that looks like a file extension.
bad$summary[, c("document", "status", "error")]
#>               document status
#> 1 file1b031d0340bb.txt     ok
#> 2     no-such-file.txt failed
#>                                                                                                                                                       error
#> 1                                                                                                                                                      <NA>
#> 2 File not found: 'no-such-file.txt'. If you meant to pass document text rather than a path, it must not end in something that looks like a file extension.

# The run's cost, counting only the calls it sent.
hr_trace_cost(out$trace)
#>        model calls paid_calls paid_in paid_out usd paid_reasoning
#> 1 mock-model     2          2     190       26   0              0
#>   paid_cached_in priced   as_of certain
#> 1              0   TRUE 2026-12    TRUE
```
