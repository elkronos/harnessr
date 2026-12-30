# doc-synth-values.R: each extracted value's check, carried into the claims
# and the write-up, and each sentence of a write-up linked to a verified
# record.
#
# gr_extract() checks every value against the sentence it came from, and
# records the result in `$evidence`. The claims and synthesis prompts used to
# show the values alone, so a value whose quote did not verify reached a claim
# exactly as one whose quote did. These helpers carry the check forward.

#' The statuses a value can have, as `$values` reports them.
#' @noRd
.gr_value_status <- c("verified", "unverified", "not reported", "unknown")

#' Which cells of a field are empty although the document gave a value, by row:
#' those gr_extract() names in `unknown_fields`. FALSE for a table without it.
#' @noRd
unknown_cells <- function(tab, field) {
  named <- tab[["unknown_fields"]]
  if (is.null(named)) return(rep(FALSE, nrow(tab)))
  is.na(tab[[field]]) & vapply(strsplit(as.character(named), ",", fixed = TRUE),
                               function(f) field %in% trimws(f), logical(1))
}

#' Each extracted value's status and quote, one row per study and field.
#'
#' `extraction` is what gr_claims() or gr_synthesise() was given. Only a
#' gr_extraction carries `$evidence`; a bare table has no quotes, and its
#' values get no status (NA), which render_studies() shows with no check or quote. Only the
#' schema's fields get a status: a column joined from the records (a title, a
#' DOI) was never extracted, so there is nothing to verify.
#'
#' A value is "verified" when any quote given for it verified, "unverified"
#' when none did or none was given, "unknown" when the cell is NA although the
#' document gave a value (unknown_cells()), and else "not reported".
#' `quote` is the verified quote, else the closest one given, else NA.
#' `document_id`, `chunk_id` and `page` point at where that quote is in the
#' document, from the same evidence row, NA when there is none, so a
#' claim or a sentence resting on the value can be traced to the passage.
#' @noRd
value_status <- function(extraction, used, fields) {
  empty <- data.frame(study = integer(0), document = character(0), field = character(0),
                      value = character(0), status = character(0), quote = character(0),
                      document_id = character(0), chunk_id = integer(0), page = integer(0),
                      stringsAsFactors = FALSE)
  if (!inherits(extraction, "gr_extraction") || !nrow(used)) return(empty)
  ev <- extraction$evidence
  schema <- names(extraction$fields %||% list())
  fields <- intersect(fields, schema)
  if (!length(fields)) return(empty)
  if (!is.data.frame(ev)) ev <- data.frame(document = character(0), field = character(0))
  key_used <- if (!is.null(used[["document_id"]]) && !all(is.na(used[["document_id"]])))
    as.character(used[["document_id"]]) else
      as.character(study_documents(used) %||% rep(NA, nrow(used)))
  key_ev <- if (!is.null(ev$document_id) && !is.null(used[["document_id"]]) &&
                !all(is.na(used[["document_id"]])))
    as.character(ev$document_id) else as.character(ev$document %||% rep(NA, nrow(ev)))
  verified <- isTRUE_vec(ev[["verified"]] %||% rep(NA, nrow(ev)))
  score <- suppressWarnings(as.numeric(ev[["match"]] %||% rep(NA_real_, nrow(ev))))
  # The evidence row the quote comes from: the first verified one, else the
  # closest given, the first of those on a tie. Sorted so, the first row of a
  # study and field is the one, and match() finds it for all of them at once.
  by_rank <- order(!verified, ifelse(verified, 0, -ifelse(is.na(score), -1, score)),
                   seq_len(nrow(ev)))
  by_rank <- by_rank[!is.na(key_ev[by_rank])]
  ev_field <- as.character(ev$field)[by_rank]
  cols <- lapply(fields, function(f) {
    cell <- used[[f]]
    here <- by_rank[ev_field %in% f]
    at <- here[match(key_used, key_ev[here])]
    given <- !is.na(cell)
    at[!given] <- NA_integer_
    pick <- function(col) if (is.null(ev[[col]])) rep(NA, length(at)) else ev[[col]][at]
    quote <- as.character(pick("quote"))
    quote[!is.na(quote) & !nzchar(trimws(quote))] <- NA_character_
    list(value = vapply(seq_along(cell), function(i) as_chr1(cell[i], NA_character_),
                        character(1)),
         status = ifelse(!given, ifelse(unknown_cells(used, f), "unknown", "not reported"),
                         ifelse(!is.na(at) & verified[at], "verified", "unverified")),
         quote = quote,
         document_id = as.character(pick("document_id")),
         chunk_id = suppressWarnings(as.integer(pick("chunk_id"))),
         page = suppressWarnings(as.integer(pick("page"))))
  })
  # One row per study and field, a study's fields together.
  weave <- function(what) as.vector(t(do.call(cbind, lapply(cols, `[[`, what))))
  out <- data.frame(study = rep(used$study, each = length(fields)),
                    field = rep(fields, times = nrow(used)), value = weave("value"),
                    status = weave("status"), quote = weave("quote"),
                    document_id = weave("document_id"), chunk_id = weave("chunk_id"),
                    page = weave("page"), stringsAsFactors = FALSE)
  out$document <- if (is.null(study_documents(used))) NA_character_ else
    as.character(study_documents(used))[match(out$study, used$study)]
  out <- out[, names(empty), drop = FALSE]
  rownames(out) <- NULL
  out
}

#' The values a prompt withholds: the unverified ones, when `exclude` is TRUE.
#' A list, by study number as a string, of the fields withheld for it.
#' @noRd
withheld_values <- function(values, exclude) {
  if (!isTRUE(exclude) || !NROW(values)) return(list())
  un <- values[values$status == "unverified", , drop = FALSE]
  if (!nrow(un)) return(list())
  split(un$field, as.character(un$study))
}

#' The table with the withheld cells set to NA, which is what the model was
#' shown of them: a moderator is checked against that, not against values the
#' prompt left out.
#' @noRd
blank_withheld <- function(used, withheld) {
  for (s in names(withheld)) {
    i <- match(as.integer(s), used$study)
    for (f in withheld[[s]]) used[[f]][i] <- NA
  }
  used
}

#' The studies with at least one value whose quote verified, by number, from
#' the extraction's evidence. Every field of the schema counts, the ones a
#' prompt does not show (authors, year, title) included, which `$values` leaves
#' out. NULL for a table with no evidence to say it.
#' @noRd
verified_records <- function(extraction, used) {
  if (!inherits(extraction, "gr_extraction") || !is.data.frame(extraction$evidence)) return(NULL)
  all <- value_status(extraction, used, names(used))
  if (!nrow(all)) return(NULL)
  sort(unique(as.integer(all$study[all$status %in% "verified"])))
}

#' Whether each study is a verified record: one with at least one value whose
#' quote verified. `records` (verified_records()) decides when there is one.
#' A bare table has only its counts, `n_filled - n_unverified > 0`, which can
#' miss a record: n_unverified also counts values that were dropped or could
#' not be read, and n_filled does not. A write-up saved before the records
#' were kept is judged by its counts and `values` together. NA with none of
#' these. Named by study number.
#' @noRd
study_verified <- function(used, values = NULL, records = NULL) {
  if (!is.null(records)) {
    v <- used$study %in% records
  } else {
    v <- rep(NA, nrow(used))
    if (!is.null(used[["n_filled"]]) && !is.null(used[["n_unverified"]])) {
      filled <- suppressWarnings(as.numeric(used[["n_filled"]]))
      unver <- suppressWarnings(as.numeric(used[["n_unverified"]]))
      v <- filled - unver > 0
    }
    if (NROW(values)) v <- isTRUE_vec(v) | used$study %in% values$study[values$status %in% "verified"]
  }
  stats::setNames(as.logical(v), as.character(used$study))
}

#' Where each study's verified values are in its document: one row per study
#' with `study`, `document_id` (the first given), `chunk_ids` and `pages`
#' (the sorted distinct chunk ids and pages of its verified values,
#' comma-joined, or NA). From value_status(); NULL when `values` has no
#' pointer columns (a table made before they existed).
#' @noRd
study_pointers <- function(values) {
  if (!NROW(values) || is.null(values$chunk_id)) return(NULL)
  join <- function(v) {
    v <- sort(unique(v[!is.na(v)]))
    if (length(v)) paste(v, collapse = ", ") else NA_character_
  }
  studies <- sort(unique(values$study))
  rows <- lapply(studies, function(s) {
    v <- values[values$study == s, , drop = FALSE]
    ok <- v[v$status %in% "verified", , drop = FALSE]
    ids <- v$document_id[!is.na(v$document_id)]
    data.frame(study = s, document_id = if (length(ids)) ids[1] else NA_character_,
               chunk_ids = join(ok$chunk_id), pages = join(ok$page),
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

#' Every sentence of a marked write-up, linked to the verified records it
#' cites, or flagged.
#'
#' One row per sentence (measured_sentences(): a run of markers after the full
#' stop belongs to the sentence before it): `section` (the heading it stands
#' under, NA before the first), `sentence`, `studies` (the studies it cites
#' that exist, comma-joined, or NA), `verified` (those of them that are
#' verified records), `linked` (TRUE when it cites at least one verified
#' record; NA when the table cannot say which records are verified) and
#' `flag`, why a sentence is not linked: "cites no study", "cites no verified
#' record", "bold or italic text, cites no study" (emphasis_leads(), which is
#' no defect), or NA. With `pointers` (study_pointers()), three more columns say
#' where the verified records it cites hold their verified values:
#' `document_ids`, `chunk_ids` (as "study:chunk", so a chunk is told from
#' another document's) and `pages` (as "study:page"), comma-joined, or NA.
#' @noRd
sentence_links <- function(text_marked, used, verified, word = "study", pointers = NULL) {
  empty <- data.frame(section = character(0), sentence = character(0), studies = character(0),
                      verified = character(0), linked = logical(0), flag = character(0),
                      stringsAsFactors = FALSE)
  pc <- figure_pieces(text_marked)
  rows <- lapply(seq_along(pc$text), function(k) {
    sents <- measured_sentences(pc$text[k], word)
    sents <- sents[nzchar(trimws(sents))]
    if (!length(sents)) return(NULL)
    leads <- emphasis_leads(pc$text[k], word)
    do.call(rbind, lapply(sents, function(s) {
      ids <- intersect(cited_ids(s, word), used$study)
      ok <- verified[as.character(ids)]
      good <- ids[isTRUE_vec(ok)]
      linked <- if (!length(ids)) FALSE else if (length(good)) TRUE else
        if (anyNA(ok)) NA else FALSE
      row <- data.frame(section = pc$heading[k], sentence = trimws(s),
                 studies = if (length(ids)) paste(sort(ids), collapse = ", ") else NA_character_,
                 verified = if (length(good)) paste(sort(good), collapse = ", ") else NA_character_,
                 linked = linked,
                 flag = if (!length(ids) && trimws(s) %in% leads) .gr_emphasis_flag
                        else if (!length(ids)) "cites no study"
                        else if (isFALSE(linked)) "cites no verified record" else NA_character_,
                 stringsAsFactors = FALSE)
      if (!is.null(pointers)) row <- cbind(row, sentence_pointers(sort(good), pointers))
      row
    }))
  })
  out <- do.call(rbind, rows)
  if (is.null(out)) {
    if (!is.null(pointers)) {
      empty$document_ids <- character(0)
      empty$chunk_ids <- character(0)
      empty$pages <- character(0)
    }
    return(empty)
  }
  rownames(out) <- NULL
  out
}

#' The pointer columns of one sentence: where the verified studies it cites
#' hold their verified values, each chunk and page prefixed by its study.
#' @noRd
sentence_pointers <- function(studies, pointers) {
  p <- pointers[match(studies, pointers$study), , drop = FALSE]
  p <- p[!is.na(p$study), , drop = FALSE]
  tagged <- function(col) {
    parts <- unlist(lapply(seq_len(nrow(p)), function(i) {
      v <- p[[col]][i]
      if (is.na(v)) character(0) else paste0(p$study[i], ":", strsplit(v, ", ", fixed = TRUE)[[1]])
    }))
    if (length(parts)) paste(parts, collapse = ", ") else NA_character_
  }
  ids <- unique(p$document_id[!is.na(p$document_id)])
  data.frame(document_ids = if (length(ids)) paste(ids, collapse = ", ") else NA_character_,
             chunk_ids = tagged("chunk_ids"), pages = tagged("pages"),
             stringsAsFactors = FALSE)
}
