# doc-read-retrieve.R: the retrieve reader.

# ---------------------------------------------------------------------------
# retrieve: topk | 1 | none
# Embed once, rank by cosine similarity, answer from the top k only. The cheapest
# strategy on a large corpus, and the only one whose answer request does not grow
# with document length. Every chunk is embedded once.
# ---------------------------------------------------------------------------
#' How the retrieve reader scores chunk texts for a question: cosine
#' similarity of their embeddings, blended with BM25 by `lexical_blend` when
#' the embeddings are lexical. Returns the scores, the embedding matrix
#' (question first), its source and whether it fell back to lexical.
#' gr_seg_recall() ranks with this too, so both rank alike.
#' @noRd
retrieve_scores <- function(texts, question, client, spec, trace) {
  emb <- hr_embed(client, c(question, texts), trace = trace,
                  embedder = spec[["embedder", exact = TRUE]])
  src <- attr(emb, "embedding_source") %||% "api"
  scores <- if (nrow(emb) >= 2L) cosine_against(emb[-1, , drop = FALSE], emb[1, ])
            else rep(0, length(texts))
  # Blend in BM25 on the offline path, so it is at least a real lexical
  # retriever (fuse_scores()).
  scores <- fuse_scores(scores, texts, question, spec, lexical = identical(src, "lexical"))
  list(scores = scores, emb = emb, source = src,
       degraded = isTRUE(attr(emb, "embedding_fallback")))
}

#' The chunks `retrieve` selects, in rank order: scored by retrieve_scores(),
#' floored by `min_score`, and picked by mmr_select() up to `top_k`. Shared
#' with gr_step_retrieve(), which returns them without an answer request.
#' @return `list(keep, scores, source, degraded, k, mmr)`; `keep` are row
#'   indices of `d`.
#' @noRd
retrieve_select <- function(d, question, client, spec, trace) {
  ranked <- retrieve_scores(d$text, question, client, spec, trace)
  emb <- ranked$emb
  scores <- ranked$scores
  k <- as.integer(clamp(spec$top_k, 1, nrow(d)))
  min_score <- as_num1(spec$min_score, -Inf)
  # The floor is applied BEFORE selection, not after. Applied after, a chunk
  # below the floor could still displace one above it and then be dropped,
  # leaving fewer chunks than asked for and no way to see why.
  rel <- scores
  if (min_score > -Inf) rel[rel < min_score] <- -Inf
  chunk_emb <- if (nrow(emb) >= 2L) emb[-1, , drop = FALSE] else NULL
  lambda <- as_num1(spec$mmr, 1)
  keep <- mmr_select(mmr_relevance(rel, spec, lambda), chunk_emb, k, lambda)
  # head(), not [1]: of no scores that is nothing rather than NA, and d[NA, ]
  # is a row of NAs that fits any budget. Recorded, because a min_score that
  # passed no chunk otherwise left the run looking like an ordinary top-1.
  below <- !length(keep) && min_score > -Inf && length(scores) > 0L
  if (!length(keep)) keep <- utils::head(order(scores, decreasing = TRUE), 1L)
  list(keep = keep, scores = scores, source = ranked$source, degraded = ranked$degraded,
       k = k, mmr = lambda, below_min_score = below)
}

#' @noRd
read_retrieve <- function(chunks, question, client, spec, trace) {
  d <- chunks$chunks
  # Nothing to rank. Carried on, the top-1 fallback below took order() of no
  # scores, which is NA, and `[chunk NA]\nNA` went out as the only excerpt: the
  # model answered from its own prior, partial = FALSE.
  if (!nrow(d)) {
    return(new_answer(.NOT_FOUND, "retrieve", question, integer(0), trace, partial = TRUE,
                      notes = list(chunks = 0L, reason = "there are no chunks to read")))
  }
  sel <- retrieve_select(d, question, client, spec, trace)
  src <- sel$source
  degraded_embed <- sel$degraded
  scores <- sel$scores
  k <- sel$k
  lambda <- sel$mmr
  keep <- sel$keep

  overhead <- prompt_overhead(question, answer_system(spec$cite, spec$premise), spec$restate,
                              structure = answer_structure(spec))
  bud <- hr_budget(spec$model, reserve_output = spec$max_answer_tokens, overhead = overhead)
  fit <- fit_chunks(d, bud$input, order = keep)
  log_dropped_chunks(trace, "retrieve.chunks", d, fit$dropped, spec)
  # Fit first, then arrange: what gets in is a relevance question, where it sits
  # in the prompt is a positional-attention one, and answering them in the other
  # order would let placement decide what gets dropped.
  fit$idx <- arrange_context(fit$idx, spec$context_order)
  sub <- d[fit$idx, , drop = FALSE]
  if (!nrow(sub)) {
    return(new_answer(.NOT_FOUND, "retrieve", question, integer(0), trace, partial = TRUE,
                      notes = list(reason = "top-ranked chunk does not fit the context window")))
  }
  trace_note(trace, "retrieve.rank",
             list(k = k, kept = nrow(sub), embedding_source = src,
                  mmr = lambda, context_order = as_chr1(spec$context_order, "relevance"),
                  top_scores = round(utils::head(sort(scores, decreasing = TRUE), 5), 4)))
  # Checked by the governor, as every request is: as an ensemble member this
  # can run after another member has spent the budget.
  res <- answer_request(client, answer_messages(question, render_chunks(sub), cite = spec$cite,
                                         restate = restate_how(spec), premise = spec$premise,
                                         structure = answer_structure(spec)),
                 spec, trace, "retrieve.answer", spec$max_answer_tokens,
                 sources = reader_source_text(sub))
  cut <- as.integer(res$ok && reply_partial(res))
  out <- premise_reply(if (res$ok) res$text else .NOT_FOUND, spec$premise)
  with_structure(new_answer(out$text, "retrieve", question, sub$chunk_id, trace, premise = out$premise,
             evidence = if (res$ok) evidence_table(sub$chunk_id, reader_source_text(sub), sub$page,
                                                   sub$section, scores[fit$idx],
                                                   kind = "verbatim"),
             partial = !res$ok || length(fit$dropped) > 0 || degraded_embed || cut > 0L,
             notes = c(list(chunks = nrow(d), top_k = k, used = nrow(sub), truncated_calls = cut,
                            embedding_source = src, embedding_fallback = degraded_embed,
                            mmr = lambda,
                            context_order = as_chr1(spec$context_order, "relevance"),
                            error = res$error),
                       # Only when min_score passed no chunk and the best one
                       # was read anyway, so a default answer keeps the notes
                       # it had.
                       if (isTRUE(sel$below_min_score)) list(below_min_score = TRUE))), res)
}

#' The one ranking `retrieve` and `iterative` both use: embedding similarity
#' fused with BM25 word matching, by `spec$fusion`.
#'
#' `"default"` keeps each reader's 0.6.0 ranking: the cosine scores as they
#' are, blended with min-max scaled BM25 by `lexical_blend` when `lexical` is
#' TRUE. `retrieve` passes `lexical = TRUE` when its embeddings are lexical;
#' `iterative` never blended, and passes FALSE, so its ranking is unchanged.
#' On the same scores, texts and query the two then rank alike whenever the
#' embeddings are not lexical.
#'
#' `"rrf"` is reciprocal rank fusion:
#' each chunk scores the sum of `1 / (rrf_k + rank)` over the rankings it
#' appears in, the cosine ranking and the BM25 ranking, with ties sharing the
#' better rank. Every chunk is in the cosine ranking. A chunk is in the BM25
#' ranking only when it shares a word with the query (a BM25 score above 0):
#' a chunk with no match gets nothing from that list, as in the published
#' method, where the sum runs over the lists a document was retrieved in.
#' Ranking the unmatched chunks too would tie them all just below the last
#' match, and give them almost the lexical score of the best one. Both
#' readers fuse the same way under it, whatever the embeddings, so they rank
#' alike.
#' @return Numeric scores, one per text, higher is better.
#' @noRd
fuse_scores <- function(dense, texts, query, spec, lexical = FALSE) {
  fusion <- as_chr1(spec$fusion, "default")
  bm25 <- function() bm25_scores(texts, query, k1 = as_num1(spec$bm25_k1, 1.5),
                                 b = as_num1(spec$bm25_b, 0.75))
  if (identical(fusion, "rrf")) {
    if (!length(dense)) return(dense)
    lex <- bm25()
    return(rrf_scores(list(dense, lex), as_num1(spec$rrf_k, 60),
                      retrieved = list(NULL, is.finite(lex) & lex > 0)))
  }
  if (!isTRUE(lexical)) return(dense)
  w <- as_num1(spec$lexical_blend, 0.5)
  w * dense + (1 - w) * scale01(bm25())
}

#' The relevance mmr_select() weighs against cosine similarity. Under
#' `fusion = "rrf"` with `mmr < 1`, the fused scores, which lie between 0 and
#' `2 / (rrf_k + 1)` (about 0.033 at k = 60), are rescaled to [0, 1] over the
#' chunks still eligible, so relevance and redundancy are on one scale.
#' Unscaled, the redundancy term outweighed relevance after the first pick,
#' and `mmr = 0.7` chose off-topic chunks. The order is unchanged, so plain
#' top-k (`mmr = 1`) picks the same chunks either way. At the default fusion
#' the scores go through as they are, as they always have.
#' @noRd
mmr_relevance <- function(rel, spec, lambda = as_num1(spec$mmr, 1)) {
  if (!identical(as_chr1(spec$fusion, "default"), "rrf") || !is.finite(lambda) ||
      lambda >= 1) return(rel)
  ok <- is.finite(rel)
  if (any(ok)) rel[ok] <- scale01(rel[ok])
  rel
}

#' Reciprocal rank fusion of several score vectors over the same items:
#' `sum(1 / (k + rank))`, rank 1 the highest score, ties at the lowest rank
#' they share. A non-finite score ranks last.
#'
#' `retrieved`: NULL, or a list with one entry per score vector, each NULL
#' (every item is in that list) or a logical vector marking the items that
#' list retrieved. An item a list did not retrieve gets nothing from it and
#' takes no rank in it, which is the published definition: the sum runs over
#' the lists an item appears in. With NULL every item is ranked in every
#' list.
#' @noRd
rrf_scores <- function(scores, k = 60, retrieved = NULL) {
  out <- numeric(length(scores[[1]]))
  for (j in seq_along(scores)) {
    s <- as.numeric(scores[[j]])
    s[!is.finite(s)] <- -Inf
    inn <- if (j <= length(retrieved)) retrieved[[j]] else NULL
    if (is.null(inn)) {
      out <- out + 1 / (k + rank(-s, ties.method = "min"))
      next
    }
    inn <- !is.na(inn) & as.logical(inn)
    if (any(inn)) out[inn] <- out[inn] + 1 / (k + rank(-s[inn], ties.method = "min"))
  }
  out
}

#' @noRd
scale01 <- function(x) {
  if (!length(x)) return(x)
  r <- range(x, na.rm = TRUE)
  if (!is.finite(r[1]) || diff(r) == 0) return(rep(0.5, length(x)))
  (x - r[1]) / diff(r)
}
