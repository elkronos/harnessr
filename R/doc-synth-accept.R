# A proposal names an exact draft and evidence snapshot. Session state,
# including mutable traces, does not determine whether the text still fits.
repair_revision <- function(x) {
  fields <- c("text_marked", "text", "studies", "values", "question", "sections",
              "section_studies", "claim_sections", "figure_bands", "cite_style",
              "bib_columns", "style", "gaps", "closing", "sentences", "figures",
              "contradictions", "repair_history")
  hr_hash(list(x[intersect(names(x), fields)],
               x$claims[c("claims", "support", "studies", "values")]))
}

repair_proposal_id <- function(x) {
  hr_hash(x[c("revision", "operations", "changes", "mode", "cost", "effort", "problem",
              "shared_window", "rounds", "flagged_before", "flagged_after")])
}

repair_record <- function(x, out) {
  entry <- out[c("mode", "rounds", "changes", "cost", "problem", "effort", "revision",
                 "proposal_id", "flagged_before", "flagged_after")]
  x$repair_history <- c(x[["repair_history", exact = TRUE]], list(entry))
  x
}

# The synthesis with the citations its text already has that cannot be
# verified, for comparing an edit with. A write-up never rechecked has no
# record of them, and each one counted as added by the edit.
repair_baseline <- function(x) {
  if (is.null(x[["recheck", exact = TRUE]])) {
    x$recheck <- suppressWarnings(gr_recheck(x), classes = c("gr_synth_unbacked_figures",
                                                             "gr_recheck_citations"))$recheck
  }
  x
}

# Compare a candidate to the last accepted state, never to an older draft.
# An editor may keep a figure that is still unbacked. It stays flagged.
repair_candidate <- function(op, pieces, flagged, x, mode, ids) {
  res <- repair_apply(op, pieces, flagged, x, mode, ids)
  if (!is.na(res$check)) return(res)
  updated <- suppressWarnings(gr_recheck(x, paste(res$pieces, collapse = "")),
                              classes = c("gr_synth_unbacked_figures", "gr_recheck_citations"))
  for (field in c("unknown", "unsupplied", "unparsed")) {
    if (length(setdiff(updated$recheck[[field]], x$recheck[[field]]))) {
      res$check <- "the edit adds a citation that cannot be verified in this section"
    }
  }
  conflicts <- function(syn) {
    tab <- syn$contradictions
    if (NROW(tab)) paste(tab$section, tab$sentence, tab$claim_id, tab$study, sep = "\r")
  }
  old <- conflicts(x)
  new <- conflicts(updated)
  if (length(new) > length(old) || length(setdiff(new, old))) {
    res$check <- "the edit introduces a possible contradiction"
  }
  res$updated <- updated
  res
}

#' @rdname gr_repair
#' @export
gr_accept_repairs <- function(repair, synthesis, rows) {
  x <- gr_validate_synthesis(synthesis)
  if (!inherits(repair, "gr_repair") || !identical(repair$mode, "suggest") ||
      !is.null(repair$problem) || !identical(repair$proposal_id, repair_proposal_id(repair)) ||
      !identical(repair$revision, repair_revision(x))) {
    gr_abort("The draft, evidence or proposal has changed. Request new suggestions.",
             class = "gr_repair_stale")
  }
  tab <- repair$changes
  if (!is.numeric(rows) || !is.null(dim(rows)) || anyNA(rows) || anyDuplicated(rows) ||
      !all(rows %in% which(tab$status == "suggested"))) {
    gr_abort("Choose each suggested row at most once.", class = "gr_bad_setting")
  }
  if (!length(rows)) return(x)
  x <- repair_baseline(x)
  pieces <- sentence_spans(x$text_marked)
  ids <- seq_along(pieces)
  flagged <- repair_flagged(pieces, x)
  for (i in sort(as.integer(rows))) {
    step <- repair_candidate(repair$operations[[i]], pieces, flagged, x, "suggest", ids)
    if (!is.na(step$check) || !identical(step$before, tab$before[i]) ||
        !identical(step$after, tab$after[i])) {
      gr_abort(sprintf("Suggestion %d conflicts with the selection. No edits applied.", i),
               class = "gr_repair_conflict")
    }
    x <- step$updated
    ids <- step$ids
    pieces <- step$pieces
    flagged <- step$flagged
  }
  # After reopening, the caller may supply the original, still growing
  # trace or the frozen copy from the proposal. Remove only the exact
  # requests that are already priced in this entry. Leave the caller's
  # trace and any subsequent requests intact.
  window <- repair$shared_window
  if (length(window$index) && max(window$index) <= length(x$trace$steps) &&
      identical(window$id, hr_hash(x$trace$steps[window$index]))) {
    x$trace <- trace_slice(x$trace, -window$index)
  }
  repair$changes$status[rows] <- "applied"
  repair$flagged_after <- repair_flag_count(x)
  repair_record(x, repair)
}
