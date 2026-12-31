# doc-read-ensemble.R: the ensemble reader.

# ---------------------------------------------------------------------------
# ensemble: ensemble | sum+1 | none
# Runs several DIFFERENT readers and adjudicates. Distinct only if its members
# are distinct. That is enforced, because the old "MultiPass" was just
# Retrieval + Chunked re-run verbatim and merged.
# ---------------------------------------------------------------------------
#' The readers an ensemble runs when its spec names none.
#' @noRd
.gr_ensemble_members <- c("retrieve", "map_reduce")

#' @noRd
read_ensemble <- function(chunks, question, client, spec, trace) {
  members <- spec$members %||% .gr_ensemble_members
  members <- unique(members[nzchar(members)])
  if ("ensemble" %in% members) {
    gr_abort("An ensemble cannot contain 'ensemble'.", class = "gr_bad_ensemble")
  }
  if (length(members) < 2L) {
    gr_abort(paste0("An ensemble needs at least two DISTINCT members; got ",
                    if (!length(members)) "none." else sprintf("only '%s'.", members[1]),
                    " See gr_readers() for the available strategies and their signatures."),
             class = "gr_bad_ensemble")
  }
  sigs <- vapply(members, function(m) gr_reader_signature(m), character(1))
  if (anyDuplicated(sigs)) {
    dup <- members[duplicated(sigs) | duplicated(sigs, fromLast = TRUE)]
    gr_abort(sprintf(paste0("Ensemble members %s share the traversal signature '%s', so they would ",
                            "issue the same calls and produce the same answer at temperature 0. ",
                            "Pick members with different signatures; see gr_readers()."),
                     paste(sprintf("'%s'", dup), collapse = " and "), sigs[duplicated(sigs)][1]),
             class = "gr_bad_ensemble")
  }

  # Distinct signatures guarantee the members traverse differently *when there is
  # something to traverse*. On a one-chunk document every selection strategy
  # selects the same single chunk and every reader issues the same prompt, so
  # 'stuff' and 'rerank' return byte-identical answers however different their
  # signatures are. Say so rather than presenting agreement as corroboration.
  if (nrow(chunks$chunks) <= 1L) {
    gr_warn(paste0("This document produced ", nrow(chunks$chunks), " chunk(s). Every ensemble ",
                   "member will read the same text and issue the same prompt, so their ",
                   "agreement carries no independent evidence. Lower `max_tokens` in the ",
                   "segment spec, or use a single reader."),
            class = "gr_ensemble_degenerate")
  }

  # Whether each member's own requests came to a failed read (answer_outcome()).
  failed_read <- logical(0)
  results <- lapply(members, function(m) {
    from <- length(trace$steps)
    sub <- spec; sub$reader <- m; sub$members <- NULL
    r <- registry_get("reader", m)
    ans <- tryCatch(whole_object(r$fn(chunks, question, client, sub, trace)),
             error = function(e) {
               # A missing key fails every member the same way; recording it as
               # one member's failure would let the run carry on to the next.
               # Re-raised from inside this handler: a separate `gr_auth_error =`
               # handler would re-raise into this one and be recorded after all.
               if (inherits(e, "gr_auth_error")) stop(e)
               new_answer(.NOT_FOUND, m, question, integer(0), trace, partial = TRUE,
                          notes = list(error = conditionMessage(e)))
             })
    steps <- utils::tail(trace$steps, length(trace$steps) - from)
    failed_read[m] <<- identical(answer_outcome(ans, steps), "failed")
    ans
  })
  names(results) <- members
  usable <- vapply(results, function(r) !is_not_found(r$answer), logical(1))
  # The members' failed requests, of every kind they count, summed here:
  # print() and partial_reasons() read the answer's own notes, not the
  # members'.
  member_count <- function(r, k) as_num1(as.list(r$notes %||% list())[[k, exact = TRUE]], 0)
  failed <- sum(vapply(results, function(r) {
    member_count(r, "failed_calls") + member_count(r, "scoring_failures") +
      member_count(r, "failed_summaries")
  }, numeric(1)))
  if (!any(usable)) {
    # With every member's read failed, no reply said the document lacks the
    # answer, and the ensemble's read failed too. One clean member is enough
    # for a not-found.
    error <- if (all(failed_read)) {
      said <- lapply(results, function(r) as.list(r$notes)[["error", exact = TRUE]])
      as_chr1(Filter(is_nonblank, said)[1L][[1L]], "every member's read failed")
    }
    # Partial when a member's read was, as for an answer. Members that all read
    # what they set out to and found nothing give a not-found like their own.
    # A clean member is one that lost no request, partial or not: a not-found
    # from `iterative`, or from `retrieve` with no embeddings, always is.
    clean <- !failed_read & vapply(results, function(r) is.null(failed_note(r)), logical(1))
    whole <- !vapply(results, function(r) isTRUE(r$partial), logical(1))
    return(new_answer(.NOT_FOUND, "ensemble", question, integer(0), trace,
                      partial = !all(clean & whole),
                      notes = c(list(members = members, failed_calls = failed,
                                     clean_members = members[clean],
                                     reason = "no member produced an answer"),
                                if (!is.null(error)) list(error = error))))
  }
  # Replies a member took cut off at the output cap are in what it answered,
  # and so in what is adjudicated here.
  member_cut <- function(r) as_num1(as.list(r$notes %||% list())[["truncated_calls"]], 0)
  cut <- as.integer(sum(vapply(results[usable], member_cut, numeric(1))))
  # The chunks a member put in front of the model, which is what a citation in
  # its answer, or in the adjudication of it, is checked against. A reader that
  # did not say (new_answer(chunks_sent =)), or left some out, sent at least
  # what it used.
  member_sent <- function(r) union(attr(r, "chunks_sent", exact = TRUE), r$chunks_used)
  # Members whose reply was a premise verdict: their answer is the correction,
  # and only the field says it is one.
  flagged <- isTRUE(spec$premise) & vapply(results, premise_flagged, logical(1)) & usable
  premise_notes <- if (isTRUE(spec$premise)) list(premise_members = members[flagged])
  if (sum(usable) == 1L) {
    hr_signal("gr.ensemble.adjudicate", "single member", trace,
              refs = list(members = length(members), answered = 1L))
    only <- results[[which(usable)]]
    ans <- new_answer(only$answer, "ensemble", question, only$chunks_used, trace,
                      chunks_sent = member_sent(only), evidence = only$evidence, partial = TRUE,
                      notes = c(list(members = members, adjudication = "single member answered",
                                     answered_by = members[usable], truncated_calls = cut,
                                     failed_calls = failed), premise_notes),
                      premise = only[["premise", exact = TRUE]])
    # The member's reply is the ensemble's, so what with_structure() kept of
    # it, the quote behind a verdict and its check, goes with it.
    ans$notes$structured <- as.list(only$notes)[["structured", exact = TRUE]]
    ans$premise_verdict <- only[["premise_verdict", exact = TRUE]]
    return(ans)
  }
  # A member that reported the premise false goes to the adjudication as a
  # finding that says so, with the sentinel the merge rule looks for; without
  # it, the correction would read as one more answer to the question asked.
  # Members that answered differently are a trigger for effort_mode =
  # "escalate", which then sends the adjudication raised; recorded only
  # under it.
  said <- unique(lower_text(trimws(vapply(results[usable], function(r) as_chr1(r$answer, ""),
                                       character(1)))))
  if (length(said) > 1L) hr_effort_event(trace, "disagreement", members = members[usable])
  findings <- vapply(results[usable], function(r) {
    if (premise_flagged(r) && isTRUE(spec$premise)) premise_finding(r$premise) else r$answer
  }, character(1))
  # Under a context policy with order_merges = TRUE, the members' answers are
  # placed by context_order; otherwise in member order.
  at <- merge_order(length(findings), spec)
  body <- paste(sprintf("<finding source=\"%s\">\n%s\n</finding>", members[usable][at],
                        findings[at]), collapse = "\n\n")
  # The adjudication is a request like the members' own, checked by the
  # governor before it is sent.
  res <- hr_call(client, list(
    list(role = "system", content = paste0(
      merge_system_prompt(spec$premise),
      " These findings come from different reading strategies over the same document. Where they ",
      "agree, state it once. Where they conflict, say which strategy found what and which claim ",
      "has the more specific support.")),
    list(role = "user", content = body),
    list(role = "user", content = paste0("Question: ", question))
  ), model = spec$model, max_output = spec$max_answer_tokens, temperature = spec$temperature,
     trace = trace, label = "ensemble.adjudicate", effort = spec$effort, closing = TRUE)
  # How the members were settled. The values name the outcome, not the
  # notes' older wording, and nothing below reads the signal back.
  hr_signal("gr.ensemble.adjudicate", if (res$ok) "model" else "concatenated", trace,
            refs = list(members = length(members), answered = sum(usable)))

  ev <- rbind_evidence(lapply(results[usable], function(r) r$evidence))

  # Observed, not assumed, distinctness. Two members that read the same chunks
  # and returned the same text did not corroborate each other. They were the
  # same run twice. Record which, so `gr_compare()` and the report can say so.
  ans <- vapply(results[usable], function(r) trimws(as_chr1(r$answer)), character(1))
  seen <- vapply(results[usable], function(r) paste(sort(unique(r$chunks_used)), collapse = ","),
                 character(1))
  fp <- paste(ans, seen, sep = "")
  collapsed <- if (anyDuplicated(fp)) {
    unname(lapply(split(members[usable], factor(fp, levels = unique(fp))),
                  function(g) g)[vapply(split(fp, factor(fp, levels = unique(fp))), length, integer(1)) > 1L])
  } else list()
  if (length(collapsed)) {
    gr_warn(sprintf(paste0("Ensemble members %s read the same chunks and returned the same answer. ",
                           "Their agreement is not independent corroboration."),
                    paste(vapply(collapsed, function(g) paste(sprintf("'%s'", g), collapse = " and "),
                                 character(1)), collapse = "; ")),
            class = "gr_ensemble_degenerate")
  }

  if (res$ok && reply_partial(res)) cut <- cut + 1L
  # A member's own flag is part of what is adjudicated. Left out, a map_reduce
  # member that read 3 of 10 chunks (7 requests failed) was merged with the
  # other member's answer and the ensemble said it rested on the whole
  # document.
  member_partial <- members[usable][vapply(results[usable], function(r) isTRUE(r$partial),
                                           logical(1))]
  # The adjudication's reply is the verdict. Answers joined because it failed
  # are none, as for a map_reduce merge that gave up; `premise_members` names
  # the members that flagged it either way. Joined from the findings, which
  # keep the sentinel on a member's correction, as a map_reduce merge that
  # gave up keeps it: from the answers, the correction read as one more answer
  # to the question asked. Without the check the two are the same text.
  out <- if (res$ok) premise_reply(res$text, spec$premise)
         else list(text = paste(trimws(findings), collapse = "\n\n---\n\n"), premise = NULL)
  new_answer(out$text,
             "ensemble", question,
             unique(unlist(lapply(results[usable], function(r) r$chunks_used))), trace,
             chunks_sent = unique(unlist(lapply(results, member_sent))), evidence = ev,
             partial = !res$ok || any(!usable) || cut > 0L || length(member_partial) > 0L,
             notes = c(list(members = members, signatures = unname(sigs), truncated_calls = cut,
                            answered = members[usable],
                            adjudication = if (res$ok) "llm" else "concatenated",
                            collapsed_members = collapsed,
                            failed_calls = failed, partial_members = member_partial,
                            member_notes = lapply(results, function(r) r$notes)),
                       premise_notes,
                       if (length(member_partial))
                         list(reason = sprintf("member(s) %s returned a partial answer",
                                               paste(sprintf("'%s'", member_partial),
                                                     collapse = ", ")))),
             premise = out$premise)
}
