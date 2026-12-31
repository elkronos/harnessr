# doc-corpus-run.R: one question, many documents.
#
# WHY THIS FILE EXISTS
# `answer_document()` reads one document and `gr_compare()` runs several recipes
# over one document. Neither is the shape of the work people actually have,
# which is a folder of two hundred PDFs and one question (or ten questions,
# asked one at a time).
#
# Writing that loop yourself is easy and wrong in four specific ways, all of
# which only show up an hour in:
#
#   1. One unreadable file kills the run. `lapply()` propagates the error and
#      the previous hundred and ninety-nine answers go with it.
#   2. There is no way to resume. Restarting re-reads everything, and with a
#      response cache that is cheap but not free: it still re-extracts,
#      re-cleans and re-chunks every document.
#   3. Budgets do not compose. `max_calls` is per run, so a naive loop either
#      shares one budget (and the first long document starves the rest) or has
#      no total cap at all.
#   4. You cannot see what anything cost. A trace per document, discarded.
#
# So this is a loop with the four things a loop needs: isolation, a store,
# per-document budgets under a corpus-wide ceiling, and accounting.

#' Which limit stopped the read behind an answer, in words, or NULL.
#'
#' Every limit the governor has counts, a name this does not know included:
#' what a limit kept from being sent was not read, so an empty answer is not a
#' finding. `limit` names it and `fix` says what lets the document be read.
#'
#' One refusal does not count: an allow-list that leaves out only the embedding
#' model. The chunks are then ranked on lexical vectors, as on an endpoint with
#' no embeddings (see failed_note()), and every model request was sent.
#' @noRd
limit_note <- function(ans) {
  n <- as.list(ans$notes %||% list())
  cost <- n[["cost_cap_reached", exact = TRUE]]
  calls <- n[["call_cap_reached", exact = TRUE]]
  if (identical(n[["limit_refused", exact = TRUE]], "stopped")) return(list(stopped = TRUE))
  # A governor on the trace is read in place of the options. One that an
  # argument made says so (governor_set_by()).
  gov <- if (inherits(ans[["trace", exact = TRUE]], "gr_trace")) ans[["trace"]][["governor"]]
  by <- attr(gov, "set_by", exact = TRUE)
  raise <- function(o) {
    if (o %in% names(by)) return(paste("raise", by[[o]]))
    sprintf(if (is.null(gov)) "raise hr_options(%s =)" else "raise %s in the hr_governor() of `trace`", o)
  }
  if (!is.null(cost)) {
    return(list(limit = sprintf("$%s spending limit",
                                doc_plain_numbers(format(cost, scientific = FALSE))),
                fix = raise("max_cost_usd")))
  }
  if (!is.null(calls)) {
    return(list(limit = sprintf("%s-request limit", format(calls, scientific = FALSE)),
                fix = raise("max_calls")))
  }
  why <- n[["limit_refused", exact = TRUE]]
  if (is.null(why)) return(NULL)
  why <- as_chr1(why, "")
  if (identical(why, "model") && only_embeddings_refused(ans)) return(NULL)
  switch(why,
         tokens = list(limit = "token limit", fix = raise("max_tokens_total")),
         output = list(limit = "limit on a reply's length",
                       fix = paste(raise("max_output_tokens"), "or ask for shorter replies")),
         model = list(limit = "list of allowed models",
                      fix = "add the model to hr_options(allowed_models =)"),
         wall_clock = list(limit = "time limit",
                           fix = "run it again, or raise hr_governor(max_wall_clock_s =)"),
         steps = list(limit = "step limit", fix = "raise hr_governor(max_steps =)"),
         list(limit = sprintf("'%s' limit", why), fix = "raise that limit"))
}

#' Whether every request the run behind an answer was refused was an
#' embeddings request. FALSE when the trace does not say.
#' @noRd
only_embeddings_refused <- function(ans) {
  # This run's refusals only: the trace may hold other reads.
  tr <- if (inherits(ans, "gr_answer")) answer_trace(ans) else ans[["trace", exact = TRUE]]
  refused <- if (inherits(tr, "gr_trace")) tr$refusals else NULL
  length(refused) > 0L && all(vapply(refused, function(r) {
    is.list(r) && identical(r[["label", exact = TRUE]], "embed.request")
  }, logical(1)))
}

#' Which requests failed in the read behind an answer, in words, or NULL.
#'
#' Two records, because neither holds every failure. The trace has each request
#' that came back failed (a transport error, a 5xx or 429 after its retries, a
#' refusal, a handler error), wherever in the pipeline it was made. The reader's
#' notes also count replies that arrived and could not be read, such as prose
#' where JSON was asked for, which the trace records as successful requests. The
#' two overlap, so the larger count is taken, not the sum.
#'
#' A trace error marked `recovered = TRUE` is left out: the pipeline got round
#' it without losing input, as hr_embed() does when an embeddings request fails
#' and it ranks on lexical vectors instead. The document was read in full, and
#' the answer already says it is partial where the fallback degrades it. Counted,
#' it made every document "failed" and kept it out of the store on any endpoint
#' with no embeddings, run after run.
#' @noRd
failed_note <- function(ans, trace = NULL) {
  n <- as.list(ans$notes %||% list())
  num <- function(k) {
    v <- suppressWarnings(as.numeric(n[[k, exact = TRUE]]))
    if (length(v) == 1L && !is.na(v)) v else 0
  }
  errs <- if (inherits(trace, "gr_trace")) trace$errors else list()
  errs <- Filter(function(e) !(is.list(e) && isTRUE(e[["recovered", exact = TRUE]])), errs)
  failed <- max(num("failed_calls") + num("scoring_failures") + num("failed_summaries") +
                  isTRUE(n[["failed_call", exact = TRUE]]),
                length(errs))
  if (failed <= 0) return(NULL)
  first <- as_chr1(n[["error", exact = TRUE]], "")
  if (!nzchar(first) && length(errs)) first <- as_chr1(errs[[1]]$error, "")
  sprintf("%s request(s) failed, so the document was not read in full%s",
          format(failed, scientific = FALSE),
          if (nzchar(first)) sprintf(" (first error: %s)", substr(report_url_text(first), 1, 200)) else "")
}

#' What one document's read cost, for its row and for the corpus ceiling.
#'
#' `usd` is the row's `cost_usd`: NA when any model in the read has no
#' registered price, because a total that silently omits one is what
#' hr_trace_cost() exists to prevent. `priced` is what the priced models cost, a
#' floor under `usd`. The unpriced models are split into those that made only
#' embeddings requests (`unpriced_embed`) and the rest (`unpriced`).
#'
#' The split is for `max_total_usd`. Embeddings requests are recorded and priced
#' like any other, and the registry does not price every embedding model, so an
#' unregistered one (text-embedding-ada-002, a gateway's own) made every
#' document's cost unknown and switched off a ceiling that had held on the chat
#' spend before embeddings were counted at all. An embeddings request costs a
#' small fraction of the chat requests that read the same chunks, so the ceiling
#' is held to the priced spend and the run says once what that leaves out. An
#' unpriced chat model still makes the ceiling unenforceable, as it always has:
#' without the model doing the reading, a floor bounds almost nothing.
#' @noRd
corpus_cost <- function(trace) {
  cost <- hr_trace_cost(trace)
  unpriced <- cost$model[is.na(cost$usd)]
  # The steps hr_trace_cost() prices, so the models line up with its rows.
  steps <- Filter(function(s) !identical(s$kind, "local") && !is.null(s$tokens), trace$steps)
  model <- vapply(steps, function(s) as_chr1(s$model, "unknown"), character(1))
  embed <- vapply(steps, function(s) identical(s$label, "embed.request"), logical(1))
  only_embed <- unpriced[vapply(unpriced, function(m) all(embed[model == m]), logical(1))]
  list(usd = sum(cost$usd), priced = sum(cost$usd, na.rm = TRUE),
       unpriced_embed = only_embed, unpriced = setdiff(unpriced, only_embed))
}

#' "model 'a' has" or "models 'a', 'b' have", for the ceiling warnings.
#' @noRd
corpus_models_have <- function(models) {
  if (length(models) == 1L) sprintf("model '%s' has", models)
  else sprintf("models %s have", paste0("'", models, "'", collapse = ", "))
}

#' Ask one question of many documents
#'
#' The counterpart to [gr_compare()]: that runs several recipes over one
#' document, this runs one recipe over many. Returns one tidy row per document,
#' so the result is a data frame you can write out or join.
#'
#' @param sources A character vector of file paths, or a single directory, or
#'   raw text, or a [gr_records()] or a [gr_screen()] result, either of which
#'   also carries the search forward to the audit. A directory, and a vector of
#'   paths that all exist, are both filtered to the extensions some registered
#'   extractor claims, so which files are picked up follows [gr_extractors()],
#'   including any you registered yourself. Raw text, a mixed vector and a
#'   `list()` of sources are passed through untouched, and a web address is
#'   downloaded as [gr_ingest()] downloads one.
#' @param question The question, asked of every document.
#' @param recipe One recipe, applied to every document.
#' @param client An [hr_client()]. `NULL` (the default) builds one from the
#'   session's settings: the requests go to your provider and are billed, and
#'   without an API key the call stops with an error of class `gr_auth_error`.
#'   To try the call for free, give an [hr_mock_client()]. Wrap the client in
#'   [hr_cache_client()] for a long run: with a durable cache directory, a
#'   restart pays for nothing it has already answered.
#'   A closure-backed client ([hr_backend_client()] or
#'   [hr_mock_client()]) reuses a cache or a `store` across sessions only if it
#'   was given a stable `id`; see [hr_backend_client()] for why.
#' @param store Optional directory. Each document's result is written there as
#'   it completes and restored on a later run instead of being read again. An
#'   interrupted run then resumes where it stopped. Only a document
#'   read in full is written, so one that failed (see `status` below) is read
#'   again by the next run. An entry is restored only for the same document,
#'   question, recipe, tokenizer and client configuration: model, endpoint,
#'   `extra_body`, embedding model and embedder. A file is the same document
#'   when its path, size and content are, whatever its modification time or
#'   the session's time zone. For older entries, local text and Markdown
#'   are checked for embedded NULs before reuse. Affected files go through
#'   ingestion again, as do older entries for compressed UTF-16 or UTF-32
#'   files. The code of a cleaner, extractor, segmenter, reader, embedder or
#'   tokenizer you registered counts too, so documents are read again once you
#'   correct it.
#'   For a web address, every extractor you registered counts, unless the
#'   recipe names one. Values such a function captures and helpers it calls
#'   are not seen: after changing one, use a new store. A result that cannot
#'   be written gives one warning a run, and its document is read again by the
#'   next run. An entry that is not plain data, as a file planted in a shared
#'   directory could be, is ignored and the document read again.
#' @param on_error `"continue"` (default) records the failure and moves on;
#'   `"stop"` aborts. With `"continue"`, one unreadable file does not stop the
#'   run.
#' @param max_total_usd Stop once the run has spent this much, in US dollars:
#'   25 when `NULL`, the default, and no limit when `Inf`. The 25 is five times
#'   the default limit for one document. The run says so before it starts, and
#'   with `Inf` the result and its printout record that the ceiling is off. At
#'   the ceiling the run marks the remaining documents `"skipped"`, except any
#'   restored from `store`, which costs nothing. This is a *corpus* ceiling and is separate
#'   from `hr_options(max_cost_usd =)`, which is a limit per document.
#'   It needs a model with a registered price: against one without, cost is
#'   *unknown* rather than zero, the ceiling cannot be enforced, and you get a
#'   `gr_corpus_cost_unknown` warning. The one
#'   exception is an embedding model with no price (the chat model priced):
#'   the ceiling is then checked against the priced spend, which leaves out
#'   only the embeddings requests, and a `gr_corpus_cost_floor` warning names
#'   the model and says how to register it. `cost_usd` stays `NA` either way,
#'   since what those documents cost in full is not known.
#' @param max_total_calls Stop *before* a document once the run has made this
#'   many requests, marking the rest `"skipped"`, except any restored from
#'   `store`, which makes no request. Requests are counted as
#'   `hr_options(max_calls =)` counts them: model calls and requests to an
#'   embeddings endpoint alike, so a document read with `"needle"` through an
#'   API embedder spends more of it than its model calls alone, and more than
#'   the "model calls" a printed trace shows. The counterpart to
#'   `max_total_usd` for runs whose model has no registered price, and the only
#'   ceiling that bounds the run rather than each document:
#'   `hr_options(max_calls =)` is per document, so a corpus can make
#'   `length(sources)` times that many. It is checked before each document, so
#'   the run can overshoot by at most one document's calls, as `max_total_usd`
#'   can overshoot by one document's cost.
#' @param keep_answers Keep every [gr_answer] in the result. Set `FALSE` for a
#'   large corpus, where holding every trace and evidence table can exhaust
#'   memory.
#' @param recursive Descend into subdirectories when `sources` is a directory.
#'   When it is `FALSE`, a message counts the readable files left out there.
#' @param trace An [hr_trace()] to fold this run's accounting into, so several
#'   stages of one review add up to one figure. It is a *parent*: this run still
#'   gets its own trace, which is what `$trace` returns and what
#'   `hr_options(max_calls =)` is measured against. Running a stage directly on a
#'   shared trace would charge the previous stage's calls against this one's
#'   ceiling. Omit it and there is no parent.
#' @param ... Overrides applied to the recipe, as in [answer_document()].
#' @return An object of class `gr_corpus`: `summary` (one row per document),
#'   `answers` (named list, empty when `keep_answers = FALSE`), `sources` (the
#'   sources as read, aligned row for row with `summary`; `summary$document` is
#'   a display label and cannot be turned back into a path), `records` (the
#'   [gr_records()] the corpus came from, or `NULL`), `trace` (every call
#'   made *this run*), `store` and `unenforced` (the ceilings given that could
#'   not act, as `max_total_usd` cannot for a model with no price; empty when
#'   each did), and `max_total_usd` (the ceiling held to: `Inf` when it was
#'   switched off, `NA` when the model has no price, so it could not act).
#'
#' @section The summary:
#' `document`, `document_id`, `answer`, `not_found`, `partial`, `reader`,
#' `chunks`, `chunks_used`, `calls`, `cached`, `tokens_in`, `tokens_out`,
#' `cost_usd`, `seconds`, `status`, `duplicate_of`, `error`, `warnings`,
#' `priced`, `as_of`, `certain`.
#'
#' `warnings` holds what harnessr warned about while reading that document,
#' joined with `" | "`, or `NA` when it raised nothing. The warnings still print
#' as they happen; this column ties each one to its document.
#'
#' `priced`, `as_of` and `certain` say where `cost_usd`'s prices came from, as
#' in [hr_trace_cost()]: `priced` is `TRUE` when every model the document's
#' requests were billed to has a price, `as_of` is the oldest month among those
#' prices, and `certain` is `TRUE` when every model's registry entry is a fact.
#' All three are `NA` for a document with no requests, and for a row restored
#' from a store written before these columns existed.
#'
#' With `premise = TRUE` in the recipe's read spec (see [gr_read_spec()]) there
#' is one more column, after `certain`: `premise`, the sentence in which the
#' model said what the document states instead of the question's premise, or
#' `NA` when it reported nothing contradicting it. Such a row's `answer` is that
#' sentence and its `not_found` is `FALSE`.
#'
#' If the sources come from a [gr_records()], or a [gr_screen()] result
#' that carries one, there is one more column, last: `identity`, whether the
#' file is the paper its record names. `gr_read_many()` searches the first
#' 6,000 characters of the cleaned text for the record's DOI, as a whole DOI, and for its
#' title, compared as deduplication compares titles (letters and digits only,
#' case and accents folded, HTML markup such as `<i>` taken out of the
#' record's title). If the recipe's cleaning removes digits
#' (`remove_numbers`, as the legacy preset does), the DOI is not looked for
#' and the title is compared without its digits. `TRUE` when either is there; `FALSE` when the record has
#' a title of 12 or more letters or digits and neither is there, which warns
#' with class `gr_identity_mismatch` and adds the warning to `warnings`; `NA`
#' when there was nothing to check (no text, a skipped row, a record with
#' only a DOI the opening does not print, or a short title). A record matched
#' to its file by first author and year is the case this catches: another
#' paper by the same author in the same year. Nothing is dropped and
#' [gr_flow()] counts the same; the column says which documents to check by
#' hand. A row restored from `store` keeps its check only when the run that
#' stored it checked the file against the same record (the same title and
#' DOI). Otherwise its `identity` is `NA`, the stored mismatch warning is
#' taken out of `warnings`, and a note there says that the check needs the
#' document read again, because the store does not keep the document's text.
#' A run over files alone has no `identity` column, even for a row it restores
#' from a store that a run over a [gr_records()] wrote, and that row loses the
#' stored mismatch warning.
#'
#' `document` is a filename and `document_id` is the hash of the cleaned text
#' (and of the pages that never became text, when there are any). Cite with the
#' second: a filename changes when the file is renamed, collides between
#' folders, and does not exist at all for a document passed as text, while the
#' id is the same string for the same document in every run and on every machine
#' with the same OCR setup. Two copies of one paper share an id, which is the
#' same fact as the duplicate detection below.
#'
#' `status` is `"ok"`, `"failed"`, `"skipped"` (the corpus ceiling was reached
#' first), `"restored"` (read from `store`, not re-read now) or `"duplicate"`
#' (see below). A document that a limit stopped before it
#' was read in full is `"failed"` too, with the limit in `error` and its partial
#' answer in `answers`; it is not written to `store`, so a resumed run with a
#' higher limit reads it again. That holds for every limit: `max_calls`,
#' `max_cost_usd`, `max_tokens_total`, `max_output_tokens` and `allowed_models`
#' (see [hr_options()]), and the time and step limits of [hr_governor()]. An
#' entry that an earlier version stored for such a document is not restored
#' either. One refusal does not count: when `allowed_models` leaves out only
#' the embedding model, the chunks are ranked on lexical vectors and the answer
#' is `partial`. A document is also `"failed"` when one of its
#' model requests failed (a network error, a 5xx or 429 after the retries, a refusal, a reply
#' that was not the JSON asked for): `error` says how many and gives the first
#' error, the partial answer is in `answers`, and a resumed run reads it again
#' rather than restoring what the failure left. A request the pipeline recovered
#' from does not count: an embeddings request that failed and was replaced by
#' lexical vectors leaves the document `"ok"` and stored. `partial` is set when
#' those vectors ranked the chunks the reader sent (`retrieve`, `rerank`,
#' `iterative`), but not when they only placed a semantic segmenter's cuts;
#' that, like a proposition batch kept as written, shows in `warnings`, and a
#' contextual header that could not be written only in the trace's `errors`
#' (see [hr_trace()]). A row that a
#' limit or a failed request stopped keeps `document_id`, `reader` and the chunk
#' counts, since the text was read; only `answer` and `not_found` are left `NA`.
#' A restored row keeps the numbers from when that document was first read, so
#' its `cost_usd` is what it cost then, not what this run spent. Take the run's
#' own spend from `hr_trace_cost(x$trace)`, not from the column's sum.
#'
#' @section Documents that are the same document:
#' The same paper reaches you from three databases under three filenames. Each
#' source is extracted and cleaned, and a document whose cleaned text (and set
#' of unread pages) is identical to one already read this run is not read
#' again: its row is filled in from the first copy, except for `warnings`
#' and what it cost, which are its own; `status` is `"duplicate"` and `duplicate_of`
#' names the row it repeats. Each run decides this afresh, for a restored
#' row too: a copy whose first copy is not in this run is the first copy
#' now. Nothing is dropped (every source you passed still
#' has a row), so `subset(x$summary, is.na(duplicate_of))` is the deduplicated
#' set and `sum(!is.na(x$summary$duplicate_of))` is the number to report as
#' removed.
#'
#' An [hr_cache_client()] already makes the second copy's calls free. This
#' check keeps the copy from appearing in the results as a second, independent
#' document, which would count one study twice in a synthesis.
#'
#' The comparison is exact, on cleaned text. Two typesettings of one paper are
#' two documents here; matching those needs bibliographic metadata, not text.
#'
#' @section Budgets:
#' Every document gets its own trace, so `hr_options(max_calls =)` and
#' `hr_options(max_cost_usd =)` apply per document exactly as they would if you
#' read it alone. One enormous document therefore cannot starve the rest.
#'
#' Limits per document leave the run itself unbounded: two
#' hundred documents under a 400-call ceiling is a *corpus* ceiling of eighty
#' thousand calls. The run-level ceilings are `max_total_calls`, checked before
#' each document, and `max_total_usd`, checked after each one because what a
#' document costs is not knowable until it has been read. The second is on by
#' default. With no `max_total_calls` either, the run says once how many calls
#' it may make rather than leaving you to multiply.
#'
#' @section One document at a time:
#' It reads documents one at a time. The per-worker traces of the parallel
#' helper could carry the accounting, but duplicate detection, the resume store
#' and both run-level ceilings depend on order, and a parallel loop would have
#' to serialise on each of them. Within a document,
#' `hr_options(parallel = TRUE)` already applies. [gr_screen()], whose requests
#' do not depend on one another, can send several at once: see its
#' `concurrent`.
#'
#' @seealso [answer_document()], [gr_compare()], [hr_cache_client()],
#'   [hr_trace_cost()],
#'   `vignette("review")`, section "Reading many documents"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#'
#' a <- tempfile(fileext = ".txt"); writeLines("Revenue was 45.2 million.", a)
#' b <- tempfile(fileext = ".txt"); writeLines("Revenue was 51.8 million.", b)
#'
#' out <- gr_read_many(c(a, b), "What was revenue?", "fast", client = cl)
#' out$summary[, c("document", "answer", "not_found", "status")]
#'
#' # A missing file gives one bad row, and the run goes on.
#' bad <- gr_read_many(c(a, "no-such-file.txt"), "What was revenue?", "fast", client = cl)
#' bad$summary[, c("document", "status", "error")]
#'
#' # The run's cost, counting only the calls it sent.
#' hr_trace_cost(out$trace)
gr_read_many <- function(sources, question, recipe = "thorough", client = NULL,
                         store = NULL, on_error = c("continue", "stop"),
                         max_total_usd = NULL, max_total_calls = NULL,
                         keep_answers = TRUE, recursive = FALSE, trace = NULL, ...) {
  whole_args()
  on_error <- match.arg(on_error)
  read_corpus(sources, question, recipe, client, store, on_error, max_total_usd,
              max_total_calls, keep_answers, recursive, trace, overrides = list(...))
}

#' The work of gr_read_many(). `stop_when`, when given, is asked before each
#' document that would be read, with the rows and answers so far and how many
#' sources there are: a string it returns ends the reading, and is the reason
#' in the row of every document left. With `concurrent` above 1, the documents
#' are read in groups by read_ahead(), and the loop takes each one's answer in
#' its turn. It is for readers whose requests do not depend on one another.
#' `also_client` is a client a later stage sends to: its key is looked for with
#' the run's own, before the first request.
#' @noRd
read_corpus <- function(sources, question, recipe, client, store, on_error, max_total_usd,
                        max_total_calls, keep_answers, recursive, trace, overrides,
                        stop_when = NULL, concurrent = 1L, also_client = NULL) {
  if (!is_nonblank(question)) gr_abort("`question` must be a non-empty string.")
  # Labelled UTF-8 when it is, before anything keeps or pastes it. A question
  # read from a file without an encoding is marked "unknown", and in a C
  # locale the traces wrote it to JSON as "caf<c3><a9>", as paste() writes it
  # beside document text.
  question <- mark_utf8(question)
  sources <- corpus_sources(sources, recursive = recursive)
  if (!length(sources)) {
    below <- attr(sources, "below") %||% character(0)
    gone <- attr(sources, "skipped") %||% character(0)
    if (isTRUE(attr(sources, "screened_out"))) {
      gr_abort(paste0("Screening kept no documents, so there is nothing to read. `$table` says ",
                      "why each one was excluded, and `$summary` says which could not be read ",
                      "at all."), class = "gr_no_sources")
    }
    if (isTRUE(attr(sources, "no_files"))) {
      gr_abort(paste0("None of these records has a document to read. Download the full texts ",
                      "and match them with gr_records(records, files = \"folder\"). To screen ",
                      "titles and abstracts, use gr_screen(records, screen_on = \"abstracts\")."),
               class = "gr_no_sources")
    }
    gr_abort(paste0(
      # "Pass file paths" is not useful advice to somebody who just passed file
      # paths. When every one of them was filtered, say that instead.
      if (length(gone)) sprintf(
        "Every one of the %d file(s) given was skipped: no registered extractor claims %s. ",
        length(gone),
        paste(sprintf("%s (%d)", ifelse(nzchar(names(sort(table(tolower(tools::file_ext(gone))),
                                                           decreasing = TRUE))),
                                        names(sort(table(tolower(tools::file_ext(gone))),
                                                   decreasing = TRUE)), "(no extension)"),
                      as.integer(sort(table(tolower(tools::file_ext(gone))), decreasing = TRUE))),
              collapse = ", "))
      else "`sources` is empty. ",
      "Pass file paths, a directory containing files ",
                    "some extractor handles (see gr_extractors()), or raw text.",
                    # The commonest cause by far, and the old message did not
                    # mention the argument that fixes it.
                    if (length(below)) sprintf(
                      " %d readable file(s) are in subdirectories of that folder; pass recursive = TRUE to include them.",
                      length(below)) else "",
                    " gr_inventory() reports what is there and why each file was or was not taken."),
             class = "gr_no_sources")
  }
  rec <- apply_overrides(as_recipe(recipe), overrides)
  # Whether every row gets a `premise` column (corpus_row()): decided by the
  # recipe, so failed and skipped rows have it too and the rows bind.
  check_premise <- isTRUE(rec$read$premise)
  client <- client %||% hr_client(model = rec$read$model)
  # Checked at the first document that has to be READ, not here: a run whose
  # every document is already in `store` sends no request and needs no key.
  credentials_checked <- FALSE
  root <- attr(sources, "root")
  # Titles and abstracts from a record set (abstract_sources()), not documents.
  abstracts <- isTRUE(attr(sources, "abstracts"))
  labels <- if (abstracts) attr(sources, "labels") else
    make.unique(vapply(sources, corpus_label, character(1),
                       root = root, USE.NAMES = FALSE), sep = "#")
  # Carried through so gr_extract()'s table can join to bibliographic fields the
  # export supplied, rather than to ones a model read off a title page.
  from_records <- attr(sources, "record_set")
  # Only with records to check against, so a run over files alone keeps the
  # columns it had.
  check_identity <- inherits(from_records, "gr_records") && !abstracts

  # A given trace is the PARENT, and this run still gets its own. This function
  # already uses the same arrangement for each document below. Running
  # directly on a shared trace would charge the previous stage's calls against
  # this one's per-document `max_calls`, and would leave every stage's `$trace`
  # reporting the whole review's cost instead of its own.
  parent <- as_parent_trace(trace)
  max_total_calls <- as_call_ceiling(max_total_calls)
  # Same treatment: gated on is.finite() at the point of use, this failed open
  # for NA and for a value read from a config file as text. Once the notice
  # below was gated on it as well, a silently unenforced ceiling also silenced
  # the line that would have said the run was uncapped.
  # NULL is the default ceiling; only Inf, given on purpose, is no ceiling.
  default_usd <- is.null(max_total_usd)
  max_total_usd <- as_usd_ceiling(max_total_usd %||% .hr_batch_usd)
  # Held to the given trace's governor, less what that trace has spent, so a
  # user's hr_governor() covers this run as it covers a single read.
  trace <- hr_trace(meta = list(recipe = rec$name, question = question,
                                documents = length(sources)),
                    governor = fork_governor(parent))
  # Each request is the draw of the run the parent is (trace_inherit_draw()).
  trace_inherit_draw(trace, parent, follow = parent)
  # on.exit, not a line at the end: a run that aborts part-way (a cost cap, an
  # unreadable file under on_error = "stop") has still spent whatever it spent,
  # and a parent that loses it reports a review as cheaper than it was.
  if (!is.null(parent)) on.exit(trace_absorb(parent, trace), add = TRUE)
  # What the per-document ceiling does NOT bound, said once, before the money is
  # spent. `max_calls` is per document by design, so that one enormous document
  # cannot starve the rest. That makes the run's own exposure the product of
  # the two, and nothing said so. Only when NEITHER run-level ceiling is set: a
  # caller who set one has already thought about this.
  if (default_usd && length(sources) > 1L) {
    gr_msg(sprintf(paste0("This run stops once it has spent %s US dollars in all, the default. ",
                          "Set `max_total_usd` to change that; Inf switches it off."),
                   format(max_total_usd, scientific = FALSE)))
  }
  if (is.null(max_total_calls) && (default_usd || is.null(max_total_usd)) && length(sources) > 1L) {
    # Doubles, not integers: 3L * 1000000000L overflows to NA, and the notice
    # then announced a worst case of "NA call(s)".
    cap <- hr_options("max_calls")
    cap <- if (length(cap) != 1L || !is.numeric(cap) || !is.finite(cap)) NA_real_ else as.numeric(cap)
    gr_msg(if (is.na(cap)) sprintf(
      paste0("%d document(s), and hr_options(max_calls) is not set, so nothing bounds how many ",
             "calls this run makes. Pass max_total_calls = to cap it."), length(sources))
      else sprintf(
      paste0("%d document(s), and hr_options(max_calls) is %s PER DOCUMENT, so this run may make ",
             "up to %s call(s). Pass max_total_calls = to cap the run."),
      length(sources), format(cap, scientific = FALSE, trim = TRUE),
      format(length(sources) * cap, scientific = FALSE, trim = TRUE)))
  }
  if (!is.null(store)) {
    store <- as_chr1(store)
    if (!dir.exists(store) && !dir.create(store, recursive = TRUE, showWarnings = FALSE)) {
      gr_abort(sprintf("Could not create the store directory '%s'.", store))
    }
  }

  rows <- vector("list", length(sources))
  answers <- list()
  # Each source's store key, so a duplicate can find its first copy's entry.
  keys <- rep(NA_character_, length(sources))
  spent <- 0
  # The priced part of `spent`, and the models left out of it: what
  # `max_total_usd` is held to when the only models without a price made
  # embeddings requests. See corpus_cost().
  spent_priced <- 0
  # What the calls a replay answered from a recording cost when they were
  # recorded. Nothing is spent on them, so it is in neither figure above, but
  # it counts against `max_total_usd` as it counts against max_cost_usd (see
  # budget_spent()): otherwise a replay of a run the ceiling stopped never
  # reached it, went past the document the run stopped at, and asked for calls
  # the recording does not hold. It is non-zero only when replaying such a run.
  replayed <- 0
  unpriced_embed <- character(0)
  unpriced_chat <- character(0)
  stopped <- FALSE
  stopped_why <- NULL
  warned_unpriced <- NULL
  warned_floor <- NULL
  # A result that is not in the store is paid for again by the next run, so the
  # first one that cannot be written is reported. The run goes on: its answers
  # are in the value it returns.
  store_failed <- FALSE
  save_result <- function(...) {
    saved <- corpus_save(store, ...)
    if (isTRUE(saved) || store_failed) return(invisible(NULL))
    store_failed <<- TRUE
    why <- attr(saved, "reason", exact = TRUE)
    gr_warn(sprintf(paste0("A result could not be written to the store '%s'%s. The run continues, ",
                           "but a later run reads again, and pays for, every document that is ",
                           "not in the store."),
                    store, if (is.null(why)) "" else sprintf(" (%s)", why)),
            class = "gr_store_unwritable")
  }
  # Cleaned-text hash -> index of the first source that had it.
  seen <- new.env(parent = emptyenv())
  # The first source with this text, or NULL. Never for abstracts:
  # gr_records() has already said which records are one work, and two works
  # with one title and no abstract ("Editorial") are still two.
  first_with <- function(h) {
    if (is.null(h) || abstracts) NULL else mget(h, envir = seen, ifnotfound = list(NULL))[[1]]
  }

  concurrent <- can_read_ahead(concurrent)
  # What read_ahead() has read and the loop has not taken yet, by index. A run
  # that ends before it takes them has paid for them all the same.
  ahead <- list()
  ahead_from <- 1L
  uncounted <- FALSE
  if (concurrent > 1L) {
    on.exit(for (a in ahead) if (a$trace$calls > 0L) trace_absorb(trace, a$trace),
            add = TRUE, after = FALSE)
  }
  # The error of a document that stops the run (`on_error = "stop"`), kept while
  # answers of its group wait: they are paid for, so the loop takes and saves
  # them first, reads nothing more, and then raises it.
  held <- NULL
  answers_wait <- function() any(vapply(ahead, function(a) !is.null(a$answer), logical(1)))
  # Quietly: the loop restores it again in its turn, and warns then.
  in_store <- function(j) {
    if (!is.null(store)) {
      suppressWarnings(corpus_restore(store, corpus_key(sources[[j]], question, rec, client,
                                                          trace[["draw_index"]])))
    }
  }

  for (i in seq_along(sources)) {
    if (!is.null(held) && !answers_wait()) stop(held)
    src <- sources[[i]]
    lab <- labels[[i]]

    # The store first: restoring a document makes no call, so no ceiling has
    # anything to stop there. Checked after the ceilings, a resumed run with a
    # new paper and max_total_calls = 1 spent the one call on the new paper and
    # marked every paper already in the store "skipped", with no values.
    key <- if (is.null(store)) NULL else corpus_key(src, question, rec, client,
                                                    trace[["draw_index"]])
    if (!is.null(key)) keys[[i]] <- key
    restored <- if (is.null(key)) NULL else corpus_restore(store, key)
    if (!is.null(restored) && !(restored$text_checked && restored$wide_text_checked) &&
        !corpus_legacy_text_ok(src, rec$ingest, nul_checked = restored$text_checked)) {
      restored <- NULL
    }
    # The record this run pairs the source with, and what a stored check must
    # have been made against to hold in this run (see restored_identity()).
    src_record <- if (check_identity) source_record(src, from_records) else NULL
    checked_against <- identity_fingerprint(src_record, check_identity)
    if (!is.null(restored)) {
      gr_msg(sprintf("[%d/%d] %s, restored from store", i, length(sources), lab))
      restored$row$document <- lab
      restored$row$status <- "restored"
      if (is.null(restored$row$document_id)) {
        restored$row$document_id <- as_chr1(restored$doc_hash, NA_character_)
      }
      if (is.null(restored$row[["warnings", exact = TRUE]])) {
        restored$row$warnings <- NA_character_
      }
      # A store written before the price columns: unknown, in their place
      # after `warnings`, so the rows bind.
      if (is.null(restored$row[["priced", exact = TRUE]])) {
        at <- seq_len(match("warnings", names(restored$row)))
        restored$row <- cbind(restored$row[at],
                              data.frame(priced = NA, as_of = NA_character_, certain = NA,
                                         stringsAsFactors = FALSE),
                              restored$row[-at])
      }
      if (check_premise && is.null(restored$row[["premise", exact = TRUE]])) {
        restored$row$premise <- answer_premise(restored$answer)
      }
      # The store key does not depend on the record set, so the check the
      # entry was saved with holds only for the record it was made against.
      restored$row <- restored_identity(restored$row, restored$identity_of, src_record,
                                        check_identity, lab)
      # A restored document is never ingested, so its text is not available to
      # hash here. The hash travels in the store entry instead. Otherwise a
      # resumed run would restore the first copy and then pay to read the second,
      # reporting the pair as two independent documents. Entries written before
      # this existed carry no hash and simply do not seed the set.
      # First occurrence wins, and a row that is itself a duplicate never
      # becomes the anchor. Otherwise a third copy would be reported as a
      # duplicate of a duplicate and the chain would have to be followed to find
      # the document actually read.
      #
      # Whether it is a duplicate is decided in THIS run, from the hash. The
      # `duplicate_of` it was saved with names a row of the run that saved it:
      # kept as it was, a copy whose first copy is not in this run (dropped
      # from the corpus, or replaced) named a document that is not here, no row
      # of the study had duplicate_of NA, and the study fell out of the
      # distinct set. And a first copy restored after its duplicate was
      # counted twice.
      h <- restored$doc_hash
      prior <- first_with(h)
      restored$row$duplicate_of <- if (!is.null(prior)) labels[[prior]] else
        if (!is.null(h)) NA_character_ else
          corpus_stored_duplicate(restored$row[["duplicate_of", exact = TRUE]],
                                  labels[seq_len(i - 1L)])
      if (!is.null(h) && is.null(prior)) assign(h, i, envir = seen)
      rows[[i]] <- restored$row
      # A copy saved without its answer takes its first copy's.
      kept <- restored$answer %||% if (!is.null(prior)) answers[[labels[[prior]]]]
      if (keep_answers && !is.null(kept)) answers[[lab]] <- kept
      next
    }

    # Read already, and paid for: no limit has anything left to stop. One that
    # was only prepared has no answer, and every limit still holds for it.
    pre <- ahead[[as.character(i)]]
    ahead[[as.character(i)]] <- NULL
    answered <- !is.null(pre$answer)
    if (!answered && !stopped && hr_stop_requested()) {
      stopped <- TRUE
      stopped_why <- "the run was asked to stop before this document"
      # As the cost ceiling below is, so a saved trace says it was cut short.
      trace$budget_stop <- TRUE
      trace$stop_reason <- "stopped"
      gr_warn(sprintf(paste0("Stopped before document %d of %d, as asked. The remaining documents ",
                             "are marked 'skipped', except those restored from `store`."),
                      i, length(sources)), class = "gr_corpus_stopped")
    }
    if (!stopped && !is.null(stop_when)) {
      stopped_why <- stop_when(rows[seq_len(i - 1L)], answers, length(sources))
      if (!is.null(stopped_why)) {
        stopped <- TRUE
        gr_msg(sprintf("Stopped before document %d of %d: %s", i, length(sources), stopped_why))
      }
    }

    # Checked BEFORE the document, not after it: a call ceiling that is only
    # noticed once the calls are made is not a ceiling. (The cost one below can
    # only be checked afterwards, since what a document costs is not knowable
    # until it has been read. That is why they are enforced in different
    # places.)
    if (!answered && !stopped && !is.null(max_total_calls) && trace$calls >= max_total_calls) {
      stopped <- TRUE
      # Named as requests, with the two kinds apart: the ceiling counts
      # embeddings requests as hr_options(max_calls =) does, and "3 call(s)"
      # beside a trace that printed "1 model calls" read as a miscount.
      embed <- as.integer(hr_trace_summary(trace)$embed_calls)
      gr_warn(sprintf(paste0("Stopped before document %d of %d: the run has made %d request(s)%s, ",
                             "at or above the %s `max_total_calls` ceiling, which counts ",
                             "embeddings requests as well as model calls. The remaining ",
                             "documents are marked 'skipped', except those restored from ",
                             "`store`, which costs nothing."),
                      i, length(sources), trace$calls,
                      if (embed > 0L) sprintf(" (%s)", format_call_counts(trace)) else "",
                      format(max_total_calls, scientific = FALSE, trim = TRUE)),
              class = "gr_corpus_call_cap")
    }
    if (stopped && !answered) {
      if (!is.null(pre) && pre$trace$calls > 0L) trace_absorb(trace, pre$trace)
      rows[[i]] <- corpus_row(lab, status = "skipped",
                              error = stopped_why %||%
                                "corpus ceiling reached before this document",
                              premise = check_premise)
      next
    }

    # Before this document is ingested: without a key it, and every document
    # after it, would be read and then fail at its first request, and the run
    # would report a folder of failures instead of the one thing that is wrong.
    if (!credentials_checked) {
      stop_if_no_credentials(client)
      if (!is.null(also_client)) stop_if_no_credentials(also_client)
      credentials_checked <- TRUE
    }
    if (concurrent > 1L && is.null(pre) && i >= ahead_from) {
      got <- read_ahead(i, sources, labels, question, rec, client, trace, concurrent,
                        usd_left = if (!is.null(max_total_usd)) {
                          max_total_usd - spent_priced - replayed
                        },
                        calls_left = if (!is.null(max_total_calls)) max_total_calls - trace$calls,
                        stored = in_store, is_copy = function(h) !is.null(first_with(h)),
                        copies = !abstracts, on_error = on_error)
      ahead <- got$read
      if (!is.null(got$lost)) {
        # A worker that was killed may be killed again, for the same reason.
        concurrent <- 1L
      }
      # Paid for with no document's row to carry it.
      for (cost in c(got$failed, if (!is.null(got$lost)) list(got$lost))) {
        uncounted <- TRUE
        spent <- spent + cost$usd
        spent_priced <- spent_priced + cost$priced
        replayed <- replayed + cost$replayed
        unpriced_chat <- union(unpriced_chat, cost$unpriced)
        unpriced_embed <- setdiff(union(unpriced_embed, cost$unpriced_embed), unpriced_chat)
      }
      ahead_from <- got$upto + 1L
      pre <- ahead[[as.character(i)]]
      ahead[[as.character(i)]] <- NULL
      answered <- !is.null(pre$answer)
    }
    # With what the run has spent so far, so a long run shows its cost as it
    # goes. Left off when nothing has been spent, and when a model with no
    # registered price makes the figure unknown.
    gr_msg(sprintf("[%d/%d] %s%s", i, length(sources), lab,
                   if (!is.na(spent) && spent > 0) sprintf(" ($%.4f spent so far)", spent)
                   else if (!length(unpriced_chat) && spent_priced > 0)
                     sprintf(" (at least $%.4f spent so far)", spent_priced)
                   else ""))
    started <- Sys.time()
    # One trace per document, folded into the parent afterwards. Without a
    # governor, `hr_options(max_calls =)` is a limit per document: sharing the
    # parent outright would count earlier documents against later ones, so the
    # same document would answer differently depending on its position in the
    # corpus, the bug gr_compare() had between recipes. With a governor, the
    # forked one holds its call, spending and token limits less what the
    # documents before this one used, so they bound the whole run.
    sub <- pre$trace %||% corpus_doc_trace(trace, rec, question, lab)
    # Prepared with a group and left out of it, this document is still held to
    # what the group has since spent.
    if (!is.null(pre) && !answered) sub$governor <- fork_governor(trace)
    # Others of a group still wait: this document was passed over as a copy of
    # one whose read then failed, could not be prepared, or is in a group that
    # was not sent. What they cost is not on the run's trace yet, and it counts
    # against every limit all the same.
    waiting <- if (answered) c(calls = 0, usd = 0) else ahead_cost(ahead)
    if (waiting[["calls"]] > 0) sub$governor <- ahead_governor(trace, ahead)
    # Nor were the ceilings above checked with what a group just lost, or paid
    # for documents it could not prepare, counted.
    recheck <- waiting[["calls"]] > 0 || (uncounted && !answered)
    uncounted <- FALSE
    # What the run spent before this document, so the progress line gives the
    # run's total and not this document's. NA when that is unknown.
    sub$spent_before <- spent

    # What a document raised before it failed has no answer to travel on, so it
    # is recorded here for its row.
    doc_rec <- warning_recorder()
    # What this document's ingestion recorded. Reset for every document: `doc`
    # below still holds the previous one when this ingestion fails.
    doc_w <- NULL
    # Whether the file is the paper its record names: NA until the text is in.
    ident <- NA
    out <- withCallingHandlers(tryCatch({
      # Raised here, where this document's recorder hears it.
      for (w in pre$warnings) warning(w)
      doc <- pre$doc %||% gr_ingest(src, rec$ingest, trace = sub)
      # From the document, not from what was raised just now: a document served
      # from the ingestion cache raises nothing a second time.
      doc_w <- doc$warnings
      # Before anything is read: a wrong file is worth knowing about whatever
      # happens to its answer. It warns and goes on; nothing is dropped.
      if (check_identity) {
        ident <- check_record_identity(doc$text, src_record, lab,
                                       steps = doc$stats$clean_steps)
        if (!is.null(attr(ident, "message"))) {
          gr_warn(attr(ident, "message"), class = "gr_identity_mismatch")
          attr(ident, "message") <- NULL
        }
      }
      # Identity is the CLEANED text, not the bytes: the same paper exported by
      # two databases differs in metadata and whitespace and is the same
      # document. Hashing before segmentation also means the check costs one
      # local ingest rather than one read.
      h <- corpus_text_hash(doc)
      prior <- first_with(h)
      if (!is.null(prior)) {
        structure(list(of = prior, hash = h, warnings = doc$warnings),
                  class = "gr_corpus_duplicate")
      } else if (recheck && !is.null(max_total_calls) &&
                 trace$calls + sub$calls + waiting[["calls"]] >= max_total_calls) {
        structure(list(limit = "max_total_calls", warnings = doc$warnings),
                  class = "gr_corpus_no_room")
      } else if (recheck && !is.null(max_total_usd) && !length(unpriced_chat) &&
                 spent_priced + replayed + waiting[["usd"]] >= max_total_usd) {
        structure(list(limit = "max_total_usd", warnings = doc$warnings),
                  class = "gr_corpus_no_room")
      } else {
        ch <- pre$chunks %||% gr_segment(doc, segment_for_read(rec$segment, rec$read),
                                         client = client, trace = sub)
        if (inherits(pre$answer, "condition")) stop(pre$answer)
        a <- finish_answer(pre$answer %||% gr_read(ch, question, client, rec$read, trace = sub),
                           doc, ch, rec$name)
        attr(a, "doc_hash") <- h
        a
      }
    }, error = function(e) {
      # Not this document's failure: every document after it would fail the
      # same way, so the run stops here rather than recording each one.
      if (inherits(e, "gr_auth_error")) stop(e)
      if (identical(on_error, "stop")) {
        if (is.null(held) && !answers_wait()) stop(e)
        if (is.null(held)) held <<- e
        return(e)
      }
      gr_warn(sprintf("Document '%s' failed: %s", lab, conditionMessage(e)),
              class = "gr_document_failed")
      e
    },
    # `finally`, not a line after this call: on_error = "stop" and an
    # authentication error rethrow, and the calls this document had already
    # made, and paid for, were then missing from the run's trace, and from the
    # parent the on.exit above folds it into.
    finally = trace_absorb(trace, sub)), gr_warning = doc_rec$record)

    secs <- round(as.numeric(difftime(Sys.time(), started, units = "secs")) +
                    as_num1(pre$seconds, 0), 2)
    # NOT na.rm = TRUE. hr_trace_cost() returns NA for a model with no registered
    # price precisely so that a total cannot quietly omit it; dropping the NA here
    # turned "we do not know what this cost" into "$0.0000", which then made
    # `max_total_usd` unenforceable while the run reported itself free.
    if (!is.null(held)) {
      stopped <- TRUE
      stopped_why <- "the run stopped at a document that failed"
    }
    doc_cost <- corpus_cost(sub)
    cost <- doc_cost$usd
    spent <- spent + cost
    spent_priced <- spent_priced + doc_cost$priced
    replayed <- replayed + as_num1(sub$replayed_usd, 0)
    unpriced_chat <- union(unpriced_chat, doc_cost$unpriced)
    unpriced_embed <- setdiff(union(unpriced_embed, doc_cost$unpriced_embed), unpriced_chat)

    if (inherits(out, "condition")) {
      raised <- doc_rec$get()
      # The failure is the row's `status` and `error`; repeating it as a warning
      # would say it twice.
      raised <- raised[names(raised) != "gr_document_failed"]
      rows[[i]] <- corpus_row(lab, status = "failed", error = conditionMessage(out),
                              trace = sub, seconds = secs, cost = cost,
                              warnings = c(doc_w, raised), premise = check_premise)
    } else if (inherits(out, "gr_corpus_no_room")) {
      # Not `stopped`: the answers that wait are paid for and are still taken.
      why <- sprintf("the requests already sent used up `%s`", out$limit)
      trace$budget_stop <- TRUE
      trace$stop_reason <- if (identical(out$limit, "max_total_usd")) "cost" else "calls"
      gr_warn(sprintf("Document '%s' is marked 'skipped': %s.", lab, why),
              class = if (identical(out$limit, "max_total_usd")) "gr_corpus_cost_cap" else
                "gr_corpus_call_cap")
      rows[[i]] <- corpus_row(lab, status = "skipped", error = why, trace = sub, seconds = secs,
                              cost = cost, warnings = c(doc_w, doc_rec$get()),
                              premise = check_premise)
    } else if (inherits(out, "gr_corpus_duplicate")) {
      first <- labels[[out$of]]
      gr_msg(sprintf("[%d/%d] %s has the same text as '%s' and is not read again",
                     i, length(sources), lab, first))
      # The first copy's row, relabelled. Its answer, reader and chunk counts
      # describe this content too; its call counts and cost do not, because this
      # run made no calls for it.
      r <- rows[[out$of]]
      r$document <- lab
      r$status <- "duplicate"
      r$duplicate_of <- first
      # Its own warnings, not the first copy's: two files with the same text can
      # still have been read with different problems.
      r$warnings <- corpus_warnings(out$warnings)
      r[c("calls", "cached", "tokens_in", "tokens_out")] <- 0L
      r$cost_usd <- cost
      # Where its own cost's prices came from: NA when it made no request.
      r[c("priced", "as_of", "certain")] <-
        cost_prices(hr_trace_cost(sub))[c("priced", "as_of", "certain")]
      r$seconds <- secs
      # Its own file's check, not the first copy's.
      rows[[i]] <- r
      if (check_identity) rows[[i]] <- identity_row(rows[[i]], ident, doc_rec)
      # With keep_answers = FALSE the first copy's answer is in the store alone.
      # Saved without it, this copy came back with no answer on a later run.
      dup_answer <- answers[[first]]
      if (is.null(dup_answer) && !is.null(key)) {
        dup_answer <- corpus_restore(store, keys[[out$of]])$answer
      }
      if (keep_answers && !is.null(dup_answer)) answers[[lab]] <- dup_answer
      # Saved under its OWN key, so a resumed run restores it instead of paying
      # to rediscover that it is a duplicate.
      if (!is.null(key)) save_result(key, rows[[i]], dup_answer, out$hash,
                                     identity_of = checked_against)
    } else if (!is.null(stopped_by <- limit_note(out))) {
      # Not read in full, so not a result: reported and handled as a failure,
      # kept out of the store so a resumed run with a higher limit reads it
      # again, and left out of the duplicate check for the same reason. The
      # partial answer stays in `answers`.
      why <- if (isTRUE(stopped_by$stopped)) {
        "the run was asked to stop before the document was read in full"
      } else {
        sprintf("stopped at the %s before the document was read in full; %s",
                stopped_by$limit, stopped_by$fix)
      }
      gr_warn(sprintf("Document '%s' failed: %s.", lab, why), class = "gr_document_failed")
      rows[[i]] <- corpus_unfinished_row(lab, out, why, sub, secs, cost, premise = check_premise)
      if (keep_answers) answers[[lab]] <- out
    } else if (!is.null(why <- failed_note(out, sub))) {
      # The same treatment, for the same reason. A request that failed is a
      # property of the moment (an outage, a rate limit, a key since fixed),
      # and this answer is what was left without it: NOT_IN_DOCUMENT, an
      # "unclear" nobody decided, a record with empty fields. Reported as "ok"
      # and saved, it came back "restored" on every later run with no call
      # made, long after the provider had recovered.
      gr_warn(sprintf("Document '%s' failed: %s.", lab, why), class = "gr_document_failed")
      rows[[i]] <- corpus_unfinished_row(lab, out, why, sub, secs, cost, premise = check_premise)
      if (keep_answers) answers[[lab]] <- out
    } else {
      rows[[i]] <- corpus_row(lab, status = "ok", answer = out, trace = sub,
                              seconds = secs, cost = cost,
                              document_id = attr(out, "doc_hash"), premise = check_premise)
      # Before the store saves the row, so a resumed run restores the check.
      if (check_identity) rows[[i]] <- identity_row(rows[[i]], ident, doc_rec)
      if (keep_answers) answers[[lab]] <- out
      assign(attr(out, "doc_hash"), i, envir = seen)
      if (!is.null(key)) save_result(key, rows[[i]], out, attr(out, "doc_hash"),
                                     identity_of = checked_against)
    }

    # A document whose read failed after its text came in was still checked.
    if (check_identity && is.null(rows[[i]][["identity", exact = TRUE]])) {
      rows[[i]] <- identity_row(rows[[i]], ident, doc_rec)
    }

    # A ceiling on a cost nobody can compute is not a ceiling. Say so once,
    # rather than letting an unpriced model run past a limit the user set.
    if (!is.null(max_total_usd) && length(unpriced_chat) && is.null(warned_unpriced)) {
      warned_unpriced <- TRUE
      hr_trace_event(trace, "cap", limit = "max_total_usd", value = "not enforced",
                     reason = sprintf("%s no registered price", corpus_models_have(unpriced_chat)))
      # A ceiling nobody gave is reported as the message it was set with, not
      # as a warning about a setting the caller never touched.
      say <- if (default_usd) function(msg, class) gr_msg(msg) else gr_warn
      say(sprintf(paste0("`max_total_usd` cannot be enforced: %s no registered price, so ",
                             "what it costs is unknown rather than zero. Set its prices with ",
                             "hr_register_model(input_usd =, output_usd =) or hr_load_models(), ",
                             "or drop the ceiling. ",
                             "The run continues, uncapped."), corpus_models_have(unpriced_chat)),
              class = "gr_corpus_cost_unknown")
    }
    enforced <- !is.null(max_total_usd) && !length(unpriced_chat)
    # Held to the priced spend, and said once, when only an embedding model has
    # no price. See corpus_cost() for why that is not the case above.
    if (enforced && length(unpriced_embed) && is.null(warned_floor)) {
      warned_floor <- TRUE
      gr_warn(sprintf(paste0("`max_total_usd` is checked against the spend that has a price: ",
                             "embedding %s no registered price, so %s requests are not counted ",
                             "and the run can pass the ceiling by what they cost. Set its price ",
                             "with hr_register_model('%s', input_usd =), which keeps the ",
                             "model's limits, or with hr_load_models(), to count them."),
                      corpus_models_have(unpriced_embed),
                      if (length(unpriced_embed) == 1L) "its" else "their", unpriced_embed[[1]]),
              class = "gr_corpus_cost_floor")
    }
    # Not while a group already read is still being taken in: those documents
    # are not skipped, and the count of those that are would be wrong.
    unread <- vapply(ahead, function(a) is.null(a$answer), logical(1))
    if (is.null(held) && enforced && all(unread) && spent_priced + replayed >= max_total_usd) {
      stopped <- TRUE
      if (i < length(sources)) {
        # On the run's trace, as a limit that stops a read is on the read's: a
        # saved corpus trace then says the run was cut short, and a replay of
        # it counts its replayed calls (above) and stops at this document too.
        trace$budget_stop <- TRUE
        trace$stop_reason <- "cost"
        gr_warn(sprintf(paste0("Stopped after %d of %d documents: the run has %s ",
                               "$%.4f, at or above the $%.4f `max_total_usd` ceiling. The ",
                               "remaining documents are marked 'skipped', except those ",
                               "restored from `store`, which costs nothing."),
                        i, length(sources),
                        if (replayed > 0) "counted what the replayed calls cost when recorded,"
                        else if (length(unpriced_embed)) "spent at least" else "spent about",
                        spent_priced + replayed, max_total_usd),
                class = "gr_corpus_cost_cap")
      }
    }
  }

  if (!is.null(held)) stop(held)

  # Every row has the column, so they bind: a skipped row and a failed one
  # say NA, and so does a restored one whose stored check was not made
  # against this run's record (see restored_identity()). A run without a
  # record set has no column.
  rows <- lapply(rows, function(r) {
    if (!check_identity) r$identity <- NULL
    else if (is.null(r[["identity", exact = TRUE]])) r$identity <- NA
    r
  })
  structure(list(summary = do.call(rbind, rows), answers = answers,
                 # The sources as they were actually read, aligned row for row
                 # with `summary`. `summary$document` is a LABEL (a basename,
                 # made unique with a suffix when two folders hold the same
                 # filename), so there is no way back from it to the file. Any
                 # caller that wants to feed a subset of a corpus into the next
                 # stage needs the paths, not the labels.
                 sources = simplify_sources(sources),
                 # The search that produced the corpus, carried rather than
                 # discarded. gr_audit_report() asks for it at the very end, and
                 # a user who does not remember to re-supply the same object
                 # gets a report whose search section reads "Not recorded" and a
                 # flow diagram that begins at "sources given".
                 records = from_records,
                 trace = trace, store = store,
                 # The ceilings that could not act in this run, by name.
                 unenforced = if (isTRUE(warned_unpriced) && !default_usd) "max_total_usd"
                              else character(0),
                 max_total_usd = if (isTRUE(warned_unpriced)) NA_real_ else max_total_usd %||% Inf),
            class = "gr_corpus")
}

#' Say in a printout that a run had no total spending limit, or one that
#' could not act. A limit that acted, or none recorded, prints nothing.
#' @noRd
cat_total_limit <- function(held) {
  if (identical(held, Inf)) cat("  no total spending limit (max_total_usd = Inf)\n")
  if (identical(held, NA_real_)) cat("  the total spending limit could not act: no registered price\n")
}

#' @export
print.gr_corpus <- function(x, ...) {
  s <- x$summary
  tab <- table(factor(s$status,
                      levels = c("ok", "restored", "duplicate", "failed", "skipped")))
  cat(sprintf("<gr_corpus> %d document(s): %s\n", nrow(s),
              paste(sprintf("%d %s", as.integer(tab), names(tab))[tab > 0L], collapse = ", ")))
  dup <- sum(!is.na(s$duplicate_of))
  if (dup) cat(sprintf("  %d repeated a document already read (see duplicate_of)\n", dup))
  cat_total_limit(x[["max_total_usd", exact = TRUE]])
  done <- s$status %in% c("ok", "restored", "duplicate")
  if (any(done)) {
    cat(sprintf("  %d answered, %d found nothing, %d partial\n",
                sum(done), sum(s$not_found[done], na.rm = TRUE),
                sum(s$partial[done], na.rm = TRUE)))
    # Counted among the answered, and said apart: the answer to a loaded
    # question is a correction, and a run over a folder should say how many.
    contra <- if (is.null(s[["premise"]])) 0L else sum(!is.na(s$premise[done]))
    if (contra) {
      cat(sprintf(paste0("  %d where the model reports the document contradicts the question's ",
                         "premise (see the `premise` column)\n"), contra))
    }
  }
  cat(sprintf("  this run: %s, %s\n", format_call_counts(x$trace),
              format_trace_cost(x$trace)))
  if (length(x$unenforced)) {
    cat(sprintf("  ! %s could not act: a model has no registered price, so the run had no dollar ceiling\n",
                paste(x$unenforced, collapse = ", ")))
  }
  wrong <- if (is.null(s[["identity"]])) 0L else sum(s$identity %in% FALSE)
  if (wrong) {
    cat(sprintf(paste0("  ! %d document(s) may not be the paper their record names: the opening ",
                       "has neither its title nor its DOI (see the `identity` column)\n"), wrong))
  }
  warned <- if (is.null(s$warnings)) 0L else sum(!is.na(s$warnings))
  if (warned) {
    cat(sprintf("  %d document(s) raised warnings (see the `warnings` column)\n", warned))
  }
  if (!is.null(x$store)) cat(sprintf("  store: %s\n", x$store))
  invisible(x)
}

# --- internals -------------------------------------------------------------

#' Name a document for the summary.
#'
#' `source_label()` calls anything that is not an existing file "<inline text>",
#' which is right for a trace and useless here: a corpus with three missing
#' files would show three rows called "<inline text>" and no way to tell which
#' path failed. A source that *looks* like a path is named by its basename even
#' when it does not exist, because a row saying a file is missing has to say
#' which file.
#'
#' The length guard is not decoration. `basename()` is bounded by PATH_MAX, and
#' raw document text passed as a source is a single long string. Handing that
#' to `basename()` warns about an expanded path of 1200 characters, which is how
#' this was found in the first place.
#' @noRd
corpus_label <- function(source, inline = "<inline text>", root = NULL) {
  if (!is.character(source) || length(source) != 1L || is.na(source)) return(inline)
  # The address without its scheme: a file name alone would make two sites'
  # report.pdf one label. And as url_shown() shows it, without a user name and
  # password and with the query as a fingerprint: the label is summary$document,
  # the name in `answers` and in every table built on them, and a presigned
  # link's query holds its credentials. Two links that differ only in the
  # query keep different fingerprints, so their rows stay apart. The store is
  # keyed by the address itself (corpus_key()), not by this.
  if (is_url(source)) return(sub("^https?://", "", url_shown(trimws(source)), ignore.case = TRUE))
  if (grepl("\n", source, fixed = TRUE)) return(inline)
  if (nchar(source, type = "bytes") >= .gr_path_bytes) return(inline)
  if (file.exists(source)) {
    # Keep the folder a file came from. `basename()` turned 2019/report.txt and
    # 2020/report.txt into one name, and make.unique() then separated them as
    # "report.txt" and "report.txt#1", discarding the meaningful half and
    # replacing it with an index that depends on sort order. A reviewer who
    # filed by year had that year thrown away and could not tell the rows apart.
    if (!is.null(root) && nzchar(root)) {
      rel <- relative_path(source, root)
      if (!is.na(rel)) return(rel)
    }
    return(basename(source))
  }
  # Text this long that names no file is text, not a path gone missing.
  if (nchar(source, type = "bytes") >= 1000L) return(inline)
  looks_like_path <- grepl("[/\\\\]", source) || nzchar(tools::file_ext(source))
  if (looks_like_path) basename(source) else inline
}

#' The file extensions some registered extractor claims.
#' @noRd
known_extensions <- function() {
  ext <- unlist(strsplit(gr_extractors()$extensions, ",\\s*"), use.names = FALSE)
  tolower(unique(trimws(ext[nzchar(ext)])))
}

#' File paths in one order on every machine.
#'
#' `sort()` follows the locale's collation, so a folder of adams, Baker and
#' Evora came out in one order under en_US and in another under C (cron, Docker,
#' R CMD check). That order is the corpus's row order, and a synthesis numbers
#' its studies by row: `[study 4]` named a different paper on the reader's
#' machine, and a shipped trace no longer replayed. Radix order compares UTF-8
#' bytes, whatever the locale.
#'
#' Labelled with mark_utf8(), not converted with enc2utf8(). `list.files()`
#' returns names marked "unknown", and in a C or POSIX locale (cron, a minimal
#' container) enc2utf8() rewrites their non-ASCII bytes as the text
#' "<c3><89>", so Evora with an accent sorted before "B" there and after "z"
#' everywhere else.
#' @noRd
corpus_sort_paths <- function(x) x[order(mark_utf8(x), method = "radix")]

# The most a batch spends in all when nobody says otherwise, in US dollars:
# five documents at the default limit for one. A typical report costs cents,
# so an ordinary folder ends well below it.
.hr_batch_usd <- 25

#' A run-level call ceiling, or nothing.
#'
#' `is.finite()` alone failed OPEN: NA, Inf, and a character value read from a
#' config file all made it FALSE, so the ceiling was skipped silently and the
#' notice that would have said the run was uncapped was suppressed at the same
#' time, because that was gated on `is.null()`.
#' @noRd
as_ceiling <- function(x, arg, whole = FALSE) {
  if (is.null(x)) return(NULL)
  if (length(x) != 1L || !is.numeric(x) || is.na(x)) {
    gr_abort(sprintf(paste0("`%s` must be a single number, or NULL for no ceiling. A ceiling that ",
                            "cannot be compared is not a ceiling."), arg),
             class = "gr_bad_ceiling")
  }
  # The sign test comes FIRST, so -Inf is refused rather than falling into the
  # "no ceiling" branch below. max(integer(0)) is -Inf, so a ceiling computed
  # from an empty set meant "unlimited".
  if (x < 0) gr_abort(sprintf("`%s` cannot be negative.", arg), class = "gr_bad_ceiling")
  # Inf is a legitimate way to say "no ceiling", and saying it that way should
  # not cost the notice that the run is uncapped.
  if (!is.finite(x)) return(NULL)
  # A DOUBLE, floored, not as.integer(). as.integer(1e10) is NA with a warning,
  # and the loop guard then compared against NA, so `if` threw a bare
  # simpleError: the exact failure this function exists to prevent, reintroduced
  # by the coercion meant to fix it. Whole, so the message and the comparison
  # agree: 1.5 compared as 1.5 and printed as 1 said a run had stopped at a
  # ceiling it had not reached.
  if (whole) floor(x) else x
}

#' @noRd
as_call_ceiling <- function(x, arg = "max_total_calls") as_ceiling(x, arg, whole = TRUE)

#' @noRd
as_usd_ceiling <- function(x, arg = "max_total_usd") as_ceiling(x, arg, whole = FALSE)

#' Expand a directory to the files some extractor handles.
#'
#' Carries what it decided on the result: `root` (so labels can keep the folder
#' a file came from), `skipped` (files no extractor claims) and `below` (files
#' that exist further down and were not scanned). Silently returning only the
#' survivors is how a directory of 200 `.doc` files reads as an empty corpus.
#' @noRd
corpus_sources <- function(sources, recursive = FALSE, quiet = FALSE) {
  # A screening result names the documents that survived screening AND the search
  # that found them. Hanging the record set off `included` instead would have
  # made print(screened$included) dump the whole record set under a list of file
  # paths, which is the thing a user looks at most.
  if (inherits(sources, "gr_screening")) {
    rs <- sources$records
    # A screening of abstracts kept records, not files. What can be read is
    # the documents found for them, never the abstracts it screened.
    # Unclear records are a deferral, not an exclusion, so they are read with
    # the included ones. Said each time, since they cost requests too.
    # A screening saved by a version with no `forward` has only `included`.
    kept <- sources[["forward", exact = TRUE]]
    has_forward <- !is.null(kept)
    if (!has_forward) kept <- sources$included
    on_records <- inherits(kept, "gr_records")
    inc <- if (on_records) kept else as.character(kept %||% character(0))
    t <- sources$table
    n_unclear <- if (is.data.frame(t)) {
      sum(!is.na(t$decision) & t$decision == "unclear" & is.na(t$duplicate_of))
    } else 0L
    # Not for records screened on abstracts: they may have no file to read yet.
    if (!quiet && n_unclear && has_forward && !on_records) {
      gr_msg(sprintf(paste0("Reading %d record(s) screened as 'unclear' with the included ones. ",
                            "Pass `screening$included` to leave them out, or settle them with ",
                            "gr_resolve() first."), n_unclear))
    } else if (!quiet && n_unclear && !has_forward) {
      gr_warn(sprintf(paste0("%d record(s) screened as 'unclear' are not read: this screening ",
                             "has no `forward`, which versions before 0.7.0 did not write. ",
                             "Settle them with gr_resolve() first, or screen again."),
                      n_unclear),
              class = "gr_unclear_dropped")
    }
    # Explicitly, not by falling through: the file-vector branch below requires
    # every path to exist, so one moved or deleted file dropped the record set
    # and the search vanished from the audit.
    none <- if (on_records) !nrow(inc$records) else !length(inc)
    out <- if (none) structure(character(0), screened_out = TRUE) else
      corpus_sources(inc, recursive = recursive, quiet = quiet)
    if (inherits(rs, "gr_records") && !on_records) attr(out, "record_set") <- rs
    return(out)
  }
  # A record set names the documents a search actually retrieved, which is a
  # better answer to "what is the corpus" than a folder listing: it excludes
  # duplicates, and it knows which records have no document rather than being
  # unable to represent them.
  if (inherits(sources, "gr_records")) {
    r <- sources$records
    keep <- is.na(r$duplicate_of) & !is.na(r$file)
    out <- r$file[keep]
    attr(out, "root") <- NULL
    attr(out, "no_files") <- !length(out) && nrow(r) > 0L
    # The whole record set, not just its rows: the search strategy lives on the
    # object, and the audit's "The search" section is built from it.
    attr(out, "record_set") <- sources
    return(out)
  }
  if (is.character(sources) && length(sources) == 1L && !is.na(sources) &&
      dir.exists(sources)) {
    ext <- known_extensions()
    files <- doc_list_files(sources, full.names = TRUE, recursive = recursive, no.. = TRUE)
    files <- files[!dir.exists(files)]
    keep <- tolower(tools::file_ext(files)) %in% ext
    skipped <- corpus_sort_paths(files[!keep])
    # Files sitting further down that a non-recursive scan never looked at. The
    # single most likely reason a directory looks empty.
    below <- if (recursive) character(0) else {
      deep <- doc_list_files(sources, full.names = TRUE, recursive = TRUE, no.. = TRUE)
      deep <- deep[!dir.exists(deep)]
      deep <- setdiff(deep, files)
      corpus_sort_paths(deep[tolower(tools::file_ext(deep)) %in% ext])
    }
    if (!quiet && length(skipped)) {
      by_ext <- sort(table(tolower(tools::file_ext(skipped))), decreasing = TRUE)
      nm <- names(by_ext); nm[!nzchar(nm)] <- "(no extension)"
      gr_warn(sprintf(paste0("%d file(s) in '%s' were skipped: no registered extractor claims ",
                             "%s. See gr_extractors(), gr_inventory() for the full picture, or ",
                             "gr_register_extractor() to add one."),
                      length(skipped), sources,
                      paste(sprintf("%s (%d)", nm, as.integer(by_ext)), collapse = ", ")),
              class = "gr_sources_skipped")
    }
    out <- corpus_sort_paths(files[keep])
    # With no file here the caller stops, and says so then.
    if (!quiet && length(out) && length(below)) {
      gr_msg(sprintf(paste0("%d readable file(s) in subdirectories of '%s' are not read. Pass ",
                            "recursive = TRUE to include them."), length(below), sources))
    }
    attr(out, "root") <- sources
    attr(out, "skipped") <- skipped
    attr(out, "below") <- below
    return(out)
  }
  # A vector of paths that all exist gets the SAME filter a directory gets.
  # Without this, one corpus behaved two ways: gr_read_many(dir) skipped the
  # files no extractor claims and said so, while gr_read_many(list.files(dir))
  # handed each of them to an extractor and recorded a failed row. The second
  # form is what every pipeline uses (gr_extract(screened$included) is a
  # character vector), so the stage that reads the most documents was the one
  # getting the worse behaviour.
  if (is.character(sources) && length(sources) && !anyNA(sources) &&
      all(nzchar(sources)) && all(file.exists(sources)) && !any(dir.exists(sources))) {
    ext <- known_extensions()
    keep <- tolower(tools::file_ext(sources)) %in% ext
    skipped <- corpus_sort_paths(sources[!keep])
    if (!quiet && length(skipped)) {
      by_ext <- sort(table(tolower(tools::file_ext(skipped))), decreasing = TRUE)
      nm <- names(by_ext); nm[!nzchar(nm)] <- "(no extension)"
      gr_warn(sprintf(paste0("%d of the %d file(s) given were skipped: no registered extractor ",
                             "claims %s. See gr_extractors(), gr_inventory() for the full ",
                             "picture, or gr_register_extractor() to add one."),
                      length(skipped), length(sources),
                      paste(sprintf("%s (%d)", nm, as.integer(by_ext)), collapse = ", ")),
              class = "gr_sources_skipped")
    }
    out <- sources[keep]
    attr(out, "skipped") <- skipped
    # gr_screen() puts the record set on `included`, so the search survives the
    # hand-off to gr_extract(). That function takes a character vector, not the
    # gr_records, and so could never have carried it otherwise.
    rs <- attr(sources, "record_set")
    if (inherits(rs, "gr_records")) attr(out, "record_set") <- rs
    return(out)
  }
  if (is.list(sources)) return(sources)
  as.list(as.character(sources))
}

#' One row of the summary, from an answer or from a failure.
#' @noRd
corpus_row <- function(document, status, answer = NULL, trace = NULL, error = NA_character_,
                       seconds = NA_real_, cost = NA_real_, document_id = NA_character_,
                       warnings = NULL, premise = FALSE) {
  seg <- if (is.null(answer)) list() else (answer$segmentation %||% list())
  s <- if (is.null(trace)) NULL else hr_trace_summary(trace)
  row <- data.frame(
    document    = as_chr1(document),
    # The stable half of a citation. `document` is a filename: it changes when
    # the file is renamed, it collides between folders (make.unique() then
    # appends "#1", which depends on the order you passed the sources in), and
    # it says nothing about a document passed as text. This is the hash of the
    # cleaned text, so it is the same string for the same document in every run,
    # on every machine, under any name. It is also identical for two copies of
    # it, which is what makes duplicate detection and this column the same fact.
    document_id = as_chr1(document_id, NA_character_),
    answer      = if (is.null(answer)) NA_character_ else as_chr1(answer$answer),
    not_found   = if (is.null(answer)) NA else is_not_found(answer$answer),
    partial     = if (is.null(answer)) NA else isTRUE(answer$partial),
    reader      = if (is.null(answer)) NA_character_ else as_chr1(answer$reader, NA_character_),
    chunks      = as_int1(seg$n, NA_integer_),
    chunks_used = if (is.null(answer)) NA_integer_ else length(answer$chunks_used),
    calls       = if (is.null(s)) NA_integer_ else as.integer(s$calls),
    cached      = if (is.null(s)) NA_integer_ else as.integer(s$cached),
    tokens_in   = if (is.null(s)) NA_integer_ else doc_token_count(s$tokens_in),
    tokens_out  = if (is.null(s)) NA_integer_ else doc_token_count(s$tokens_out),
    cost_usd    = as.numeric(cost),
    seconds     = as.numeric(seconds),
    status      = as_chr1(status),
    # The durable marker. `status` is overwritten with "restored" when a row
    # comes back from a store, so filtering duplicates out has to key on this
    # column, which survives the round trip.
    duplicate_of = NA_character_,
    error       = as_chr1(error, NA_character_),
    # Last, so code that reads the columns by position still finds them where
    # they were. What the document raised while it was read: a warning printed
    # during a run over two hundred files cannot be tied to any of them.
    warnings    = corpus_warnings(warnings %||% answer[["warnings", exact = TRUE]]),
    stringsAsFactors = FALSE
  )
  # Where `cost_usd`'s prices came from, after `warnings`, as gr_compare()
  # gives them for a recipe.
  prices <- cost_prices(if (inherits(trace, "gr_trace")) hr_trace_cost(trace))
  row$priced <- prices$priced
  row$as_of <- prices$as_of
  row$certain <- prices$certain
  # After the price columns, and only for a recipe that checks the question's premise
  # (`premise`, whether it does): every row of a run has the same recipe, so
  # the rows bind, and a run that did not check keeps the columns it had. What
  # the model said the document states instead, or NA.
  if (isTRUE(premise)) row$premise <- answer_premise(answer)
  row
}

#' The row for a document that was read but not in full: a limit stopped it, or
#' a request failed.
#'
#' Its answer is not a result, so `answer` and `not_found` stay NA and the
#' partial answer lives in `answers` alone. Everything else the read did
#' establish is kept: the text was ingested and hashed, so `document_id` is as
#' much a fact as for a finished read, and gr_extract() and gr_screen() cite and
#' join these rows by it. The reader and chunk counts say how far it got. Left
#' out of `seen` and the store by the caller, not here.
#' @noRd
corpus_unfinished_row <- function(document, ans, why, trace, seconds, cost, premise = FALSE) {
  row <- corpus_row(document, status = "failed", answer = ans, trace = trace, error = why,
                    seconds = seconds, cost = cost,
                    document_id = attr(ans, "doc_hash") %||% NA_character_,
                    warnings = ans$warnings, premise = premise)
  row$answer <- NA_character_
  row$not_found <- NA
  # Not a result either way, so no verdict: the partial answer keeps it.
  if (isTRUE(premise)) row$premise <- NA_character_
  row
}

#' A summary row with its `identity` check, and the mismatch warning in its
#' `warnings` cell when the check failed and the cell does not hold it yet: an
#' answered row takes its warnings from the answer, which the check is not
#' part of.
#' @noRd
identity_row <- function(row, ident, rec) {
  row$identity <- ident
  if (identical(ident, FALSE)) {
    got <- rec$get()
    m <- unname(got[names(got) == "gr_identity_mismatch"])
    w <- row$warnings
    have <- if (is.na(w)) character(0) else strsplit(w, " | ", fixed = TRUE)[[1]]
    row$warnings <- corpus_warnings(c(have, m))
  }
  row
}

#' One document's warnings as one summary cell, or NA when there were none.
#' @noRd
corpus_warnings <- function(w) {
  w <- unique(as.character(w %||% character(0)))
  w <- w[!is.na(w) & nzchar(w)]
  if (!length(w)) NA_character_ else paste(w, collapse = " | ")
}

#' Give the sources back in the shape they arrived in.
#'
#' `corpus_sources()` works in a list so that a mixed set (paths and raw text
#' together) survives. Handing that back to a caller who passed a plain
#' character vector is a small surprise with a long tail: `basename(x$sources)`
#' and `file.exists(x$sources)` both do the wrong thing on a list of strings.
#' @noRd
simplify_sources <- function(x) {
  # Attributes stripped: `$sources` is a list of paths a user prints and
  # subsets, and carrying `record_set` on it made print() dump the whole record
  # set underneath. That objection moved the record set off `$included` in
  # the first place.
  if (!is.list(x)) return(`attributes<-`(x, NULL))
  if (all(vapply(x, function(e) is.character(e) && length(e) == 1L, logical(1)))) {
    unlist(x, use.names = FALSE)
  } else x
}
