# The result of one reading run

Returned by
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
and, with three extra fields, by
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md).

## Fields

- `answer`:

  Character(1). Always a single string. The sentinel `"NOT_IN_DOCUMENT"`
  means the model reported the document does not contain the answer.
  Test it with
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)-style
  matching rather than substring search.

- `premise`:

  Present only when the read spec checked the question's premise
  (`premise = TRUE` in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)).
  `NA` when the model reported nothing in the document contradicting the
  question; otherwise the sentence in which it said what the document
  states instead, which is then `answer` as well, so
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  is `FALSE`. It records the model's verdict; harnessr makes no check of
  its own. Absent (`NULL`) for a spec that did not ask, and for `screen`
  and `extract`, which answer no question.

- `outcome`:

  Character(1), set by
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md):
  `"answered"`, an answer not marked partial; `"partial"`, an answer
  marked partial; `"not_found"`, `NOT_IN_DOCUMENT` from a run that read
  what it meant to; `"refused"`, `NOT_IN_DOCUMENT` from a run a limit
  stopped; or `"failed"`, `NOT_IN_DOCUMENT` from a run that got no reply
  to read (every model request it made failed, or the notes give an
  `error`), whichever reader made it.
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  reads it when given the answer. Under `answer_format = "schema"` in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  the model reports the answered or not-found part in a schema field,
  and `notes$structured` keeps what it said.

- `premise_verdict`:

  Present only under `premise = TRUE` with
  `premise_verdict = "structured"` in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
  for readers whose answering request is structured, and for an ensemble
  only one such member of which answered: a list with `premise_status`
  (`"holds"` or `"contradicted"`), `quote` (the passage the model gave
  for a contradiction, or `NA`) and `quote_verified` (whether the quote
  was found in the excerpts sent, by the check
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  uses, and, where those were passages or summaries a model wrote, in
  the document too; `NA` without a quote).

- `partial`:

  Logical(1). `TRUE` when anything degraded: a call failed, chunks were
  dropped, a cap was hit, a strategy fell back, text was cut to fit, or
  pages of the document never became text (a scan read without OCR).
  **Check this before trusting an answer.**

- `notes`:

  List. The reasons the answer is partial, and per-reader detail:
  `dropped_chunks`, `failed_calls`, `error`, `merge_levels`,
  `degraded_to_bm25`, `stop_reason`, `call_cap_reached`,
  `cost_cap_reached`, `summaries_truncated`, and so on. Three can be set
  for every reader: `cited_unknown`, chunk ids the answer cited that
  were never sent; `unverified_evidence`, the number of quoted spans
  that are not in the chunk they claim to come from; and `unread_pages`,
  the pages that never became text. Any of them makes the answer
  `partial`.

- `warnings`:

  Character. The warnings harnessr raised while it ingested, cut and
  read the document, named by class. The warnings still print as they
  happen; this copy stays with the answer, including when the document
  came from the ingestion cache and nothing was raised again.

- `evidence`:

  Data frame or `NULL`, with columns `chunk_id`, `text`, `page`,
  `section`, `score`, `kind`. **The content of `text` depends on the
  reader**: verbatim chunk text for `stuff`, `retrieve`, `rerank` and
  `iterative`; model-extracted passages for `skim`; for `preview`,
  verbatim chunk text for the sections it read in full and
  model-extracted passages for those it skimmed; per-chunk model answers
  for `map_reduce`. `refine` and `hierarchical` return `NULL`. `page` is
  populated only for PDF sources, and `score` only for `retrieve` and
  `rerank`. For `retrieve` it is the cosine similarity, or a blend of
  cosine and word matching when the embeddings are lexical, as they are
  offline, or a rank-fusion score under `fusion = "rrf"`. For `rerank`
  it is the model's score from 0 to 10, or the score of the first
  ranking, mostly word matching, when no model score was usable (warning
  `gr_rerank_degraded`). Compare scores within one answer only.
  Model-written evidence (`skim`, and the skimmed sections of `preview`)
  gets three more columns: `source_text`, the chunk the span claims to
  quote, plus `verified` and `match` from checking one against the
  other; see
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md).
  So does the evidence of `agentic` for a chunk a model rewrote while
  segmenting, when only part of the chunk was shown. Readers whose
  evidence is verbatim chunk text do not carry them, because the span
  and its source are the same string. `kind` says what that row holds
  (`"verbatim"`, `"extracted"` or `"answer"`) per row, because an
  `ensemble` mixes them.

- `chunks_used`:

  Integer vector of `chunk_id`s that contributed to the answer. For the
  per-chunk readers this is a subset of the chunks sent: a chunk that
  answered `NOT_IN_DOCUMENT` was read and paid for but is not listed.
  `notes$chunks` reports how many were sent.

- `reader`, `signature`:

  The strategy that ran, and its traversal signature (see
  [`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)).

- `question`:

  The question, as asked.

- `trace`:

  The `gr_trace` (see
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md))
  for this run. From
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  it holds the whole run: ingestion, segmentation and the read. **An
  answer taken from a
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  holds only its own recipe's segmentation and read** (its segmentation
  requests, which `semantic`, `proposition` and `contextual` with
  `context_source = "llm"` bill, the pre-flight check and the reader's
  requests), because each recipe is counted apart. Ingestion and the
  other recipes are in the comparison's own trace, `cmp$trace`: cost or
  save that one as the record of what the comparison did. A trace passed
  in with `trace =` is shared, not copied: this field is that trace
  itself, which still holds every run recorded into it, those before
  this one and those after it. `trace_steps` says which of its steps are
  this run's.

- `trace_steps`:

  Integer `c(first, last)`: the steps of `trace` this run made, or
  `NULL` when no trace was kept.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report
  ([`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md))
  use only these, so an answer read with a trace shared across runs does
  not carry other runs' prompts, calls or cost.

- `recipe`, `document`, `segmentation`:

  Added by
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md):
  the recipe name, the source and ingestion stats, and the chunk
  statistics the reader saw.

## Methods

[`print()`](https://rdrr.io/r/base/print.html) shows the answer, this
run's calls, tokens and cost, where the evidence came from, and, when
the answer is partial, why. If the model reported that the document
contradicts the question's premise,
[`print()`](https://rdrr.io/r/base/print.html) says so above the answer,
as the model's report.
[`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
returns the status, the reasons and the not-found wording
[`print()`](https://rdrr.io/r/base/print.html) shows, as a list for an
app or a report. It leaves out the premise report, so read `premise` for
that.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
serialises the answer (and `premise`, when it was checked) together with
every prompt and response this run made (the steps of its `trace` that
`trace_steps` names; for an answer from
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
its recipe's read alone; see `trace` above).

## See also

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
and
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
which return one,
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
to compare several,
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
to test the sentinel,
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
to build one in a custom reader,
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md),
section "Checking the answer"

[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)

Other reading functions:
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
ans$partial
#> [1] FALSE
ans$evidence[, c("chunk_id", "page", "score")]
#>   chunk_id page score
#> 1        1   NA    NA
```
