#' harnessr: compose, budget, cache, record and check model calls
#'
#' harnessr has a core and two layers on it.
#'
#' The general core sends model calls and limits what they spend: clients
#' for an API, a local backend or [ellmer](https://ellmer.tidyverse.org) (see
#' [hr_client()], [hr_backend_client()], [hr_ellmer_client()], and
#' [hr_mock_client()] for offline work), spending and call limits checked
#' before each request ([hr_options()]), a response cache ([hr_cache()]),
#' recordings that replay offline ([hr_replay_client()]), a trace of every
#' call ([hr_trace()]), one validated configuration for a run ([hr_config()])
#' and a registry of modules, some with a card that says when they act and
#' what they record ([hr_card()]). See
#' `vignette("core")`.
#'
#' The coding-agent layer, built on that core, runs a model on a task in a
#' copy of a repository, with tools, a policy, a sandbox and hard limits, and
#' checks the change with the repository's tests: see [ag_run()] and
#' `vignette("agent")`. The core never calls either layer, and the two meet
#' only through the core's registry, where tools pass between them.
#'
#' The document layer, also built on the core, controls how a model reads a
#' document. It splits the three decisions that most affect answer quality
#' into separate axes you can swap:
#'
#' \describe{
#'   \item{\strong{ingest}}{bytes to clean text: which extractor, which cleaning
#'     steps. See [gr_ingest()], [gr_ingest_spec()], [gr_cleaners()]; it returns
#'     a [gr_document].}
#'   \item{\strong{segment}}{text to chunks: where the boundaries fall, how big,
#'     how much overlap. See [gr_segment()], [gr_segment_spec()],
#'     [gr_segmenters()]; it returns [gr_chunks].}
#'   \item{\strong{read}}{chunks to an answer: which chunks reach the model, in
#'     what call pattern. See [gr_read()], [gr_read_spec()], [gr_readers()]; it
#'     returns a [gr_answer].}
#' }
#'
#' Over a set of documents it also screens ([gr_screen()]), extracts fields
#' ([gr_extract()]) and synthesises what was found ([gr_synthesise()]).
#'
#' harnessr was called readgpt up to version 0.6.0. The rename changed no
#' request, cache key or recording.
#'
#' Any ingest x any segmenter x any reader composes. [gr_recipe()] binds one of
#' each into a named pipeline; [answer_document()] runs one; [gr_compare()] runs
#' several over one document and reports how they differ.
#'
#' @section Getting started:
#' One call, with a record of it. A mock client answers offline; swap in
#' [hr_client()] and a key for a real model.
#' ```r
#' client <- hr_mock_client(function(model, prompt) "Paris.")
#' tr <- hr_trace()
#' hr_call(client, "What is the capital of France?", trace = tr)$text
#' hr_trace_summary(tr)   # calls, tokens, errors and time, in one row
#' ```
#'
#' A coding task in a repository, checked with its tests. This one asks a real
#' model, so it needs a key, the container sandbox and the model's prices.
#' harnessr ships no prices, and [ag_run()] refuses a real model without them,
#' because its dollar cap could not act. The examples of [ag_run()] run one
#' offline with a scripted client.
#' ```r
#' # Illustrative prices per 1M tokens: use your provider's current ones.
#' hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
#' task <- ag_task(".", "Fix the failing test.", test = "testthat")
#' model <- hr_client(model = "claude-sonnet-5-5", api = "messages")
#' res <- ag_run(task, model, hr_config("automated"),
#'               model = "claude-sonnet-5-5", sandbox = "container",
#'               run_dir = "runs/fix-test")
#' res                    # the terminal state, why it stopped, the patch
#' ```
#'
#' A question of one document.
#' ```r
#' Sys.setenv(OPENAI_API_KEY = "sk-...")
#'
#' # Without a key, everything below works offline against hr_mock_client() and the
#' # bundled document at gr_example().
#'
#' # One question, one pipeline.
#' ans <- answer_document("report.pdf", "What was Q3 revenue?", recipe = "needle")
#' ans$answer
#' ans$partial          # TRUE means something degraded; check this first
#'
#' # Compare pipelines on this document before you choose one.
#' cmp <- gr_compare("report.pdf", "What was Q3 revenue?",
#'                   c("fast", "needle", "thorough"))
#' cmp$summary
#' ```
#'
#' @section Choosing a reading strategy:
#' \tabular{ll}{
#'   \strong{your document} \tab \strong{start with} \cr
#'   fits in one context window \tab `"fast"` \cr
#'   one fact buried in a long report \tab `"needle"` \cr
#'   needs every mention found \tab `"thorough"` \cr
#'   long, with headings, needs a synthesis \tab `"survey"` \cr
#'   scanned PDF, forms, invoices \tab `"scanned"` \cr
#'   an argument that develops across the text \tab `"narrative"` \cr
#'   multi-hop question over a paper \tab `"research"` \cr
#'   high stakes, want cross-checking \tab `"consensus"` \cr
#'   short, and you want every sentence weighed \tab `"precise"` \cr
#' }
#'
#' `"legacy"` is the tenth: it reproduces the previous release's ingestion
#' and chunking, so you can measure a change in behaviour against old
#' results.
#'
#' See [gr_recipes()] for what each one configures. If you are unsure,
#' `gr_compare()` two or three on your own document and read `cmp$summary`.
#'
#' @section Cost control:
#' Two limits are on by default, both [hr_options()]: `max_cost_usd` (5) and
#' `max_calls` (400). Before the first request, a run is refused with a classed
#' error naming the option to change when it would need more calls than
#' `max_calls`, or when its reader sends every chunk and sending them would cost
#' more than `max_cost_usd`. Both are checked again before every request, so a
#' run that reaches either one stops and returns a `partial` answer rather than
#' continuing to spend. A batch cannot stop part way, so harnessr holds a
#' parallel read that sends batches to its worst case instead; see
#' [hr_options()].
#'
#' The dollar limit needs prices, and harnessr ships none. Until you set a
#' model's prices with [hr_register_model()] or [hr_load_models()], harnessr
#' sends its requests with a warning and records their cost as `NA`. Then
#' `max_calls` limits the run, and `max_tokens_total` when you set it.
#' `hr_options(allow_unpriced = FALSE)` refuses such requests. [ag_run()]
#' refuses a real model without prices unless you pass `allow_uncapped = TRUE`.
#' Prices last for the R session, so set them in each one.
#'
#' A coding-agent run takes its caps from its run configuration instead
#' ([hr_config()]): 100 steps, 120 calls, 3 US dollars, 1800 seconds and 2
#' million tokens by default. The run stops at the first one reached and
#' ends `"budget"`. A cap switched off is listed in the configuration's
#' `$caps_off`, in run.json and in the run's report.
#'
#' Preview segmentation for free before committing to a reader:
#' ```r
#' doc <- gr_ingest("report.pdf")
#' gr_chunk_stats(gr_segment(doc, list(method = "sentence", max_tokens = 400)))
#' ```
#'
#' @section Diagnosing an answer:
#' harnessr records every degradation in the answer. See [gr_answer] for the
#' full object:
#' ```r
#' ans$partial     # whether anything degraded
#' ans$notes       # the reasons: dropped_chunks, failed_calls, error, degraded_to_bm25
#' print(ans$trace)          # calls, tokens, first error
#' as_json(ans)              # every prompt and response from this one run
#' ```
#' An answer taken from a [gr_compare()] carries its own recipe's segmentation
#' and read only; the comparison's `cmp$trace` has the ingestion and every
#' recipe.
#'
#' @section Seeing what a run did:
#' Every run records into a trace. [hr_trace_summary()] and
#' [hr_trace_cost()] give its numbers, [hr_trace_events()] its events in
#' order, and [hr_trace_html()] one HTML page, with a timeline under
#' `timeline = TRUE`. A harness records typed events with
#' [hr_trace_event()]: tool calls, policy decisions, compactions, caps,
#' guards, run setup and repair rounds. [hr_module_indicators()] counts them
#' by module card, and printing an [hr_config()] lists the modules it
#' switches on in its "Modules on:" line. For coding-agent runs,
#' [ag_report()] writes the page of one run, [ag_diagnose()] reads a folder
#' of runs for what went wrong, and [ag_replay()], [hr_context_replay()] and
#' [hr_cache_sim()] replay a recorded run offline. See `vignette("observe")`.
#'
#' @section Extending it:
#' Each axis is a registry, so additions behave exactly like built-ins:
#' [gr_register_extractor()], [gr_register_cleaner()],
#' [gr_register_segmenter()], [gr_register_reader()], [hr_register_model()].
#' [hr_register()] registers a module of any kind, and [ag_tool()] offers an
#' R function of your own to the coding agent as a read-only tool. See
#' `vignette("extending")`.
#'
#' @seealso [answer_document()], [hr_call()], [ag_run()], [hr_config()],
#'   [hr_trace_html()], [hr_options()]
#' @keywords internal
"_PACKAGE"


#' The result of one reading run
#'
#' Returned by [gr_read()] and, with three extra fields, by [answer_document()].
#'
#' @section Fields:
#' \describe{
#'   \item{`answer`}{Character(1). Always a single string. The sentinel
#'     `"NOT_IN_DOCUMENT"` means the model reported the document does not
#'     contain the answer. Test it with `is_not_found()`-style matching rather
#'     than substring search.}
#'   \item{`premise`}{Present only when the read spec checked the question's
#'     premise (`premise = TRUE` in [gr_read_spec()]). `NA` when the model
#'     reported nothing in the document contradicting the question; otherwise
#'     the sentence in which it said what the document states instead, which
#'     is then `answer` as well, so `is_not_found()` is `FALSE`. It records
#'     the model's verdict; harnessr makes no check of its own. Absent
#'     (`NULL`) for a spec
#'     that did not ask, and for `screen` and `extract`, which answer no
#'     question.}
#'   \item{`outcome`}{Character(1), set by [gr_read()]: `"answered"`, an
#'     answer not marked partial; `"partial"`, an answer marked partial;
#'     `"not_found"`, `NOT_IN_DOCUMENT` from a run that read what it meant
#'     to; `"refused"`, `NOT_IN_DOCUMENT` from a run a limit stopped; or
#'     `"failed"`, `NOT_IN_DOCUMENT` from a run that got no reply to read
#'     (every model request it made failed, or the notes give an `error`),
#'     whichever reader made it. [is_not_found()]
#'     reads it when given the answer. Under `answer_format = "schema"` in
#'     [gr_read_spec()] the model reports the answered or not-found part in a
#'     schema field, and `notes$structured` keeps what it said.}
#'   \item{`premise_verdict`}{Present only under `premise = TRUE` with
#'     `premise_verdict = "structured"` in [gr_read_spec()], for readers whose
#'     answering request is structured, and for an ensemble only one such
#'     member of which answered: a list with `premise_status`
#'     (`"holds"` or `"contradicted"`), `quote` (the passage the model gave
#'     for a contradiction, or `NA`) and `quote_verified` (whether the quote
#'     was found in the excerpts sent, by the check [gr_verify_evidence()]
#'     uses, and, where those were passages or summaries a model wrote, in
#'     the document too; `NA` without a quote).}
#'   \item{`partial`}{Logical(1). `TRUE` when anything degraded: a call failed,
#'     chunks were dropped, a cap was hit, a strategy fell back, text was cut to
#'     fit, or pages of the document never became text (a scan read without
#'     OCR). **Check this before trusting an answer.**}
#'   \item{`notes`}{List. The reasons the answer is partial, and per-reader
#'     detail:
#'     `dropped_chunks`, `failed_calls`, `error`, `merge_levels`,
#'     `degraded_to_bm25`, `stop_reason`, `call_cap_reached`, `cost_cap_reached`,
#'     `summaries_truncated`, and so on. Three can be set for every reader:
#'     `cited_unknown`, chunk ids the answer cited that were never sent;
#'     `unverified_evidence`, the number of quoted spans that are not in the
#'     chunk they claim to come from; and `unread_pages`, the pages that never
#'     became text. Any of them makes the answer `partial`.}
#'   \item{`warnings`}{Character. The warnings harnessr raised while it
#'     ingested, cut and read the document, named by class. The warnings
#'     still print as they happen; this copy stays with the answer, including
#'     when the document came from the ingestion cache and nothing was raised
#'     again.}
#'   \item{`evidence`}{Data frame or `NULL`, with columns `chunk_id`, `text`,
#'     `page`, `section`, `score`, `kind`. **The content of `text` depends on the reader**:
#'     verbatim chunk text for `stuff`, `retrieve`, `rerank` and `iterative`;
#'     model-extracted passages for `skim`; for `preview`, verbatim chunk text
#'     for the sections it read in full and model-extracted passages for those
#'     it skimmed; per-chunk model answers for `map_reduce`. `refine` and
#'     `hierarchical` return `NULL`. `page` is populated only for PDF sources,
#'     and `score` only for `retrieve` and `rerank`. For `retrieve` it is the
#'     cosine similarity, or a blend of cosine and word matching when the
#'     embeddings are lexical, as they are offline, or a rank-fusion score
#'     under `fusion = "rrf"`. For `rerank` it is the model's score from 0 to
#'     10, or the score of the first ranking, mostly word matching, when no
#'     model score was usable (warning `gr_rerank_degraded`). Compare scores
#'     within one answer only. Model-written evidence (`skim`, and the skimmed
#'     sections of `preview`) gets
#'     three more columns: `source_text`, the chunk the span
#'     claims to quote, plus `verified` and `match` from checking one against
#'     the other; see [gr_verify_evidence()]. So does the evidence of `agentic`
#'     for a chunk a model rewrote while segmenting, when only part of the
#'     chunk was shown. Readers whose evidence is verbatim
#'     chunk text do not carry them, because the span and its source are the
#'     same string. `kind` says what that row holds (`"verbatim"`,
#'     `"extracted"` or `"answer"`) per row, because an `ensemble` mixes them.}
#'   \item{`chunks_used`}{Integer vector of `chunk_id`s that contributed to the answer. For the
#'     per-chunk readers this is a subset of the chunks sent: a chunk
#'     that answered `NOT_IN_DOCUMENT` was read and paid for but is not listed.
#'     `notes$chunks` reports how many were sent.}
#'   \item{`reader`, `signature`}{The strategy that ran, and its traversal
#'     signature (see [gr_reader_signature()]).}
#'   \item{`question`}{The question, as asked.}
#'   \item{`trace`}{The `gr_trace` (see [hr_trace()]) for this run. From [answer_document()] it
#'     holds the whole run: ingestion, segmentation and the read. **An answer
#'     taken from a [gr_compare()] holds only its own recipe's segmentation and
#'     read** (its segmentation requests, which `semantic`, `proposition` and
#'     `contextual` with `context_source = "llm"` bill, the pre-flight check and
#'     the reader's requests), because each recipe is counted apart. Ingestion
#'     and the other recipes are in the comparison's own trace, `cmp$trace`:
#'     cost or save that one as the record of what the comparison did. A trace
#'     passed in with `trace =` is shared, not copied: this field is that trace
#'     itself, which still holds every run recorded into it, those before this
#'     one and those after it. `trace_steps` says which of its steps are this
#'     run's.}
#'   \item{`trace_steps`}{Integer `c(first, last)`: the steps of `trace` this
#'     run made, or `NULL` when no trace was kept. [as_json()], `print()` and
#'     the audit report ([gr_audit_report()]) use only these, so an answer read
#'     with a trace shared across runs does not carry other runs' prompts,
#'     calls or cost.}
#'   \item{`recipe`, `document`, `segmentation`}{Added by [answer_document()] and
#'     [gr_compare()]: the recipe name, the source and ingestion stats, and the
#'     chunk statistics the reader saw.}
#' }
#'
#' @section Methods:
#' `print()` shows the answer, this run's calls, tokens and cost, where the
#' evidence came from, and, when the answer is partial, why. If the model
#' reported that the document contradicts the question's premise, `print()`
#' says so above the answer, as the model's report. [gr_answer_notes()] returns the
#' status, the reasons and the not-found wording `print()` shows, as a list
#' for an app or a report. It leaves out the premise report, so read
#' `premise` for that. [as_json()]
#' serialises the answer (and `premise`, when it was checked) together with
#' every prompt and response this run made
#' (the steps of its `trace` that `trace_steps` names; for an answer from
#' [gr_compare()], its recipe's read alone; see `trace` above).
#' @seealso [answer_document()] and [gr_read()] which return one, [gr_compare()]
#'   to compare several, [is_not_found()] to test the sentinel, [as_json()],
#'   [new_answer()] to build one in a custom reader,
#'   `vignette("harnessr")`, section "Checking the answer"
#' @family reading functions
#' @name gr_answer
#' @seealso [gr_read()], [answer_document()], [as_json()]
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#' ans$partial
#' ans$evidence[, c("chunk_id", "page", "score")]
NULL


#' A set of document chunks
#'
#' Returned by [gr_segment()]. Summarise with [gr_chunk_stats()].
#'
#' @section Fields:
#' \describe{
#'   \item{`chunks`}{Data frame, one row per chunk, with columns `chunk_id`,
#'     `text`, `tokens`, `chars`, `page`, `section`, `block_id`, and sometimes
#'     `source_text`, `table_id` and `table_rows`.}
#'   \item{`chunks$table_id`, `chunks$table_rows`}{Set by `paragraph` for a
#'     document with a table: the table a chunk's rows come from (its number
#'     in the document, as in the blocks of [gr_ingest()]) and which rows, as
#'     `"2-21"`. `NA` for a chunk with no table row, or with rows of two
#'     tables. Provenance only: nothing is added to `text`.}
#'   \item{`chunks$source_text`}{Optional. The document text a chunk was made
#'     from, for a segmenter that puts text of its own into `text`:
#'     `proposition` fills it with the passage the propositions were written
#'     from, and `contextual` with the chunk's body without the bracketed
#'     context line. `NA`, or no such column, means `text` is the document's
#'     own. A quotation from a chunk is checked against `source_text` when it
#'     is there and not `NA`, and against `text` otherwise, so what the
#'     segmenter wrote cannot verify a quote. A chunk split to fit the token
#'     cap keeps the `source_text` of the chunk it was cut from. A custom
#'     segmenter that writes into `text` should set it with [new_chunks()]'s
#'     `source_text`, or quotes are checked against what it wrote.}
#'   \item{`method`}{The segmenter that ran. **If a segmenter fell back this
#'     records the fallback**, e.g. `"semantic->paragraph"` when no client was
#'     supplied, or `"page->paragraph"` for a source with no page provenance.}
#'   \item{`spec`}{The [gr_segment_spec()] used.}
#'   \item{`extra`}{Method-specific detail: `boundaries` and
#'     `embedding_source` for `semantic`, `propositions` for `proposition`,
#'     `context_source` for `contextual` (`"metadata"` or `"llm"`, the one that
#'     ran, so `"metadata"` when `"llm"` was asked for without a client) and,
#'     for `"llm"`, `blurbs_missing` (chunks left without a context line) and
#'     `blurbs_at_limit` (of those, how many were skipped at the run's call or
#'     cost limit), `cap_enforced` when oversized chunks had to be split.}
#'   \item{`trace`}{Set only when [gr_segment()] was called without a `trace`
#'     and so made its own: the `gr_trace` (see [hr_trace()]) it recorded into, holding the
#'     requests the segmenter made (embeddings for `semantic`, model calls for
#'     `proposition` and for `contextual` with `context_source = "llm"`),
#'     which were held to `hr_options(max_calls =, max_cost_usd =)`. If you
#'     pass a `trace`, [gr_segment()] records them there instead, and this
#'     field is absent.}
#' }
#'
#' @section Methods:
#' `print()` shows the method, the chunk count and the token distribution;
#' [gr_chunk_stats()] returns the same as a one-row data frame you can `rbind`;
#' [as_json()] serialises the spec, the stats and every chunk.
#' @seealso [gr_segment()] which returns one, [gr_chunk_stats()],
#'   [gr_segmenters()], [as_json()], [new_chunks()] to build one in a custom
#'   segmenter,
#'   `vignette("segment")`, section "What segmentation produces"
#' @family segmentation functions
#' @name gr_chunks
#' @seealso [gr_segment()], [gr_chunk_stats()], [gr_segmenters()]
#' @examples
#' ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
#' ch$method
#' head(ch$chunks[, c("chunk_id", "tokens", "section")])
NULL


#' An ingested document
#'
#' Returned by [gr_ingest()].
#'
#' @section Fields:
#' \describe{
#'   \item{`blocks`}{Data frame of cleaned text blocks with provenance:
#'     `text`, `page`, `section`, `kind`, `block_id`, `table_id`,
#'     `table_rows`, and `ocr_confidence` when a PDF page was OCR-ed. `page`
#'     is set only by the PDF extractor; `kind` is one of `"body"`,
#'     `"heading"`, `"code"`, `"table"`, `"footnote"`, `"ocr"` (text that came
#'     from OCR: a PDF page's blocks other than its headings, a Word file's
#'     images, an image file). `table_id` and `table_rows` say which table a
#'     `"table"` block is a row of and which rows it holds (see
#'     [gr_ingest()]). `ocr_confidence` is tesseract's mean word confidence,
#'     0 to 100, for the page an `"ocr"` block of a PDF came from, `NA` for
#'     other blocks.}
#'   \item{`text`}{All blocks joined with blank lines.}
#'   \item{`source`}{Absolute path, the web address a document was fetched
#'     from, or `"<inline text>"` when the input was a string of text.}
#'   \item{`spec`}{The [gr_ingest_spec()] used.}
#'   \item{`stats`}{`blocks`, `chars`, `chars_removed`, `tokens`, `pages`,
#'     `clean_steps`, `clean_log` (characters removed per cleaning step, useful
#'     when cleaning ate more than you expected) and `unread_pages` (pages that
#'     never became text, such as scanned pages read without OCR; an answer
#'     drawn from the document is marked partial when there are any). For a PDF
#'     whose running heads and feet were dropped, also `running_lines`: one row
#'     per line dropped, with its `page` and `text` (`chars_removed` does not
#'     count them).}
#'   \item{`warnings`}{Character. The warnings harnessr raised while
#'     extracting and cleaning, named by class. Kept with the document, so a
#'     copy served from the ingestion cache still carries them.}
#' }
#'
#' @section Methods:
#' `print()` shows the source, block count and token total; [as_json()]
#' serialises the stats and every block with its provenance.
#' @seealso [gr_ingest()] which returns one, [gr_ingest_spec()],
#'   [gr_extractors()], [gr_cleaners()], [as_json()], [gr_segment()] for the
#'   next axis,
#'   `vignette("ingest")`, section "What ingestion produces"
#' @family ingest functions
#' @name gr_document
#' @seealso [gr_ingest()], [gr_ingest_spec()], [gr_cleaners()]
#' @examples
#' doc <- gr_ingest(gr_example())
#' doc$stats$tokens
#' vapply(doc$stats$clean_log, function(s) s$chars_removed, integer(1))
NULL


#' The result of one model call
#'
#' Returned by [hr_call()]. [hr_call()] never hands you `NULL` or
#' `character(0)` where a string is expected. `vignette("core")` shows each
#' field on a worked call.
#'
#' @section Fields:
#' \describe{
#'   \item{`ok`}{Logical(1). `FALSE` for transport failures, HTTP errors, and
#'     **successful calls that returned no text** (a refusal or content filter).}
#'   \item{`text`}{Character(1), always. `""` when `ok` is `FALSE`. Never `NULL`,
#'     never `character(0)`, and newlines are preserved.}
#'   \item{`error`}{Character or `NULL`. The error message, with the HTTP body
#'     for API-side errors.}
#'   \item{`usage`}{List with `input` and `output` token counts and their
#'     `provenance`: `"reported"` by the provider, `"counted"` here with the
#'     `"tiktoken"` tokenizer or as a zero for a request that failed or was
#'     not sent, or `"estimated"` with another tokenizer. `reasoning` and
#'     `cached_input` are added when the provider reports them, as parts of
#'     `output` and `input`.}
#'   \item{`status`, `finish_reason`, `retryable`, `model`, `raw`}{HTTP status,
#'     the API's stop reason (`"length"` for a reply cut off at the output cap,
#'     whatever the provider called it, and `NA` when the client reports none),
#'     whether a retry could help, the model id the call asked for, and the
#'     parsed response body.}
#'   \item{`incomplete`}{`TRUE`, and there only then, when `ok` is `TRUE` and
#'     `finish_reason` says that the reply is not whole: it was cut off at the
#'     output cap, or the provider ended it early (a content filter, an error,
#'     a paused turn).}
#'   \item{`cached`}{`TRUE` when the reply came from an [hr_cache()] or an
#'     [hr_replay_client()] rather than the network.}
#'   \item{`served_model`, `response_id`, `fingerprint`}{The provider's report
#'     on its reply: the model that answered, its response id and its
#'     system fingerprint. `NA` where it said nothing.}
#'   \item{`attempts`}{Requests sent for this reply, retries included: 0 for a
#'     reply from a cache or a recording, `NA` when the transport does not
#'     say.}
#' }
#'
#' A request the run's limits did not send (see [hr_governor()]) also carries
#' `refused = TRUE` and the condition in `refusal`.
#'
#' @section Methods:
#' `print()` shows `ok`, the model, the token usage and either the text or the
#' error.
#' @seealso [hr_call()] which returns one, [hr_client()], [hr_mock_client()],
#'   `vignette("core")`, section "The result"
#' @name gr_result
#' @seealso [hr_call()], [hr_client()], [hr_mock_client()]
#' @examples
#' res <- hr_call(hr_mock_client(function(m, p) "hello"), "hi")
#' c(ok = res$ok, text = res$text)
NULL
