# doc-claims-result.R: the claims object and how it prints.

#' `lost` is the study numbers whose batch contributed nothing (cut off at
#' the reply limit, failed, or not sent), and `partial` says whether there
#' are any. `hidden` is the columns withheld from the model as bibliographic,
#' which gr_gaps() withholds too; `unmerged` says the reconcile pass could not
#' run over claims that needed it. `fields` is the extraction's schema, whose
#' declared categories are kept: a cell that says "not applicable" is a value
#' where the schema declares it, and the table alone does not say so.
#' @noRd
new_claims <- function(claims, used, question, dropped, trace, lost = integer(0),
                       hidden = character(0), unmerged = FALSE, values = NULL,
                       unverified = "exclude", declared = character(0), moderators = NULL,
                       fields = NULL) {
  claims <- reindex_claims(claims)
  support <- claim_support_pointers(claim_support_table(claims), values)
  n_sup <- vapply(claims$.support, length, integer(1))
  n_con <- vapply(claims$.contradict, length, integer(1))
  wide <- data.frame(
    claim_id = claims$claim_id, claim = claims$claim, kind = claims$kind,
    moderator = claims$moderator,
    moderator_status = claims$moderator_status %||% rep(NA_character_, nrow(claims)),
    scope = claims$scope,
    n_support = n_sup, n_contradict = n_con,
    # The direction tally's exact sign test, and whether the tally is too
    # small for any split of it to reach p < 0.05.
    sign_p = sign_test(n_sup, n_sup + n_con),
    low_power = sign_test_min(n_sup + n_con) > 0.05,
    note = claims$note, stringsAsFactors = FALSE)
  rownames(wide) <- NULL
  structure(list(claims = wide, support = support, studies = used, question = question,
                 dropped = dropped, partial = length(lost) > 0L, lost = as.integer(lost),
                 unmerged = isTRUE(unmerged), hidden = as.character(hidden),
                 values = values %||% value_status(NULL, used, character(0)),
                 moderators = moderators %||% moderator_tests(claims[0, , drop = FALSE], used),
                 declared = as.character(declared),
                 categories = claims_categories(fields),
                 unverified = claims_unverified(values, unverified),
                 trace = trace), class = "gr_claims")
}

#' The categories a schema declares, by field: a named list, empty for a table
#' that came without a schema.
#' @noRd
claims_categories <- function(fields) {
  out <- lapply(fields %||% list(), function(f) as.character(f$values))
  out[lengths(out) > 0L]
}

#' The unverified values, listed apart from the claims: `study`, `document`,
#' `field`, `value`, `quote` (the quote given, which did not verify, or NA)
#' and `shown`, whether the claims prompt showed it (`unverified = "include"`).
#' @noRd
claims_unverified <- function(values, mode = "exclude") {
  if (!NROW(values)) {
    return(data.frame(study = integer(0), document = character(0), field = character(0),
                      value = character(0), quote = character(0), shown = logical(0),
                      stringsAsFactors = FALSE))
  }
  un <- values[values$status == "unverified", c("study", "document", "field", "value", "quote"),
               drop = FALSE]
  un$shown <- rep(identical(mode, "include"), nrow(un))
  rownames(un) <- NULL
  un
}

#' A sign test p as print() and the audit report give it: four significant
#' digits, so 5 of 5 reads 0.0625 and 1 of 1 reads 1, with a point whatever
#' `OutDec` is.
#' @noRd
format_sign_p <- function(p) {
  ifelse(is.na(p), "NA", trimws(formatC(signif(p, 4), format = "g", digits = 4, decimal.mark = ".")))
}

#' Long form, the shape `$citations` already uses: one row per claim per study.
#' @noRd
claim_support_table <- function(claims) {
  if (!nrow(claims)) {
    return(data.frame(claim_id = integer(0), study = integer(0), role = character(0),
                      stringsAsFactors = FALSE))
  }
  parts <- list()
  for (i in seq_len(nrow(claims))) {
    for (role in c("supports", "contradicts")) {
      v <- if (identical(role, "supports")) claims$.support[[i]] else claims$.contradict[[i]]
      if (!length(v)) next
      parts[[length(parts) + 1L]] <- data.frame(claim_id = claims$claim_id[i], study = v,
                                                role = role, stringsAsFactors = FALSE)
    }
  }
  out <- if (length(parts)) do.call(rbind, parts) else
    data.frame(claim_id = integer(0), study = integer(0), role = character(0),
               stringsAsFactors = FALSE)
  rownames(out) <- NULL
  out
}

#' The support table with where each study's verified values are in its
#' document (study_pointers()): `document_id`, `chunk_ids` and `pages`.
#' Unchanged when `values` has no pointer columns.
#' @noRd
claim_support_pointers <- function(support, values) {
  p <- study_pointers(values)
  if (is.null(p)) return(support)
  at <- match(support$study, p$study)
  support$document_id <- p$document_id[at]
  support$chunk_ids <- p$chunk_ids[at]
  support$pages <- p$pages[at]
  support
}

#' @export
print.gr_claims <- function(x, ...) {
  saved <- x
  x <- gr_upgrade_stage(x)
  cat(sprintf("<gr_claims> %d claim(s) over %d study/studies\n",
              nrow(x$claims), nrow(x$studies)))
  if (nrow(x$claims)) {
    kinds <- table(x$claims$kind)
    cat(sprintf("  kinds: %s\n", paste(sprintf("%s %d", names(kinds), as.integer(kinds)),
                                       collapse = ", ")))
    dis <- sum(x$claims$n_contradict > 0L)
    cat(sprintf("  %d contested, %d of those with a moderator named\n", dis,
                sum(x$claims$n_contradict > 0L & !is.na(x$claims$moderator))))
    single <- sum(x$claims$n_support == 1L)
    if (single) cat(sprintf("  %d resting on a single study\n", single))
    # Ranked by certainty, as a section ranks them (claim_order()), with a
    # claim more of whose studies contradict it than support it last; a claims
    # table saved before the tally existed is ranked from its counts, and
    # gr_upgrade_stage() leaves the column out so the audit report shows the
    # table as it was saved.
    cw <- x$claims
    p <- cw$sign_p %||% sign_test(cw$n_support, cw$n_support + cw$n_contradict)
    low <- sign_test_min(cw$n_support + cw$n_contradict) > 0.05
    against <- claim_against(cw$n_support, cw$n_contradict)
    ord <- order(against, ifelse(against, -p, p), cw$claim_id)
    for (i in utils::head(ord, 5L)) {
      cat(sprintf("  [%d] %s\n", cw$claim_id[i], substr(cw$claim[i], 1, 96)))
      cat(sprintf("      %d of %d studies in its direction, sign test p = %s%s\n",
                  cw$n_support[i], cw$n_support[i] + cw$n_contradict[i],
                  format_sign_p(p[i]), if (isTRUE(low[i])) " (low power)" else ""))
    }
    if (nrow(cw) > 5L) cat(sprintf("  ... and %d more\n", nrow(cw) - 5L))
    mt <- x$moderators
    if (NROW(mt)) {
      cat(sprintf("  %d moderator(s) named, %d declared in advance; see $moderators\n",
                  nrow(mt), sum(mt$declared)))
      for (j in utils::head(seq_len(nrow(mt)), 5L)) {
        cat(sprintf("    claim %d: %s, %s, %d vs %d studies, Fisher p = %s (smallest attainable %s)%s\n",
                    mt$claim_id[j], mt$moderator[j],
                    if (mt$exploratory[j]) "exploratory" else "declared",
                    mt$n_support[j], mt$n_contradict[j], format_sign_p(mt$fisher_p[j]),
                    format_sign_p(mt$min_p[j]),
                    if (!is.na(mt$holm_p[j])) sprintf(", Holm p = %s", format_sign_p(mt$holm_p[j]))
                    else ""))
      }
      cat(paste0("  assess each against the ICEMAN items for effect modification, listed in\n",
                 "  ?gr_claims; harnessr scores none of them\n"))
    }
    if (any(isTRUE_vec(low))) {
      cat(paste0("  low power: a tally of 5 or fewer studies cannot reach p < 0.05 by a sign\n",
                 "  test however it falls, so read it as a count of directions, not as evidence\n",
                 "  of an effect\n"))
    }
  }
  if (nrow(x$dropped)) {
    cat(sprintf("  %d dropped in verification; see $dropped\n", nrow(x$dropped)))
  }
  un <- x$unverified
  if (NROW(un)) {
    cat(sprintf(paste0("  %d unverified value(s) %s; see $unverified\n"), nrow(un),
                if (all(un$shown)) "shown to the model, marked unverified"
                else "left out of the claims prompt"))
  }
  if (length(x$lost)) {
    cat(sprintf(paste0("  PARTIAL: %d of %d studies contributed nothing, their batch cut off, ",
                       "failed or not sent; see $lost\n"),
                length(x$lost), nrow(x$studies)))
  }
  if (isTRUE(x$unmerged)) {
    cat("  UNMERGED: claims from different batches were not reconciled, so one finding may\n")
    cat("  appear as more than one claim\n")
  }
  invisible(saved)
}
