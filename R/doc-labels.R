# doc-labels.R: sheets for people to label, and reading them back.
#
# Every number the harness reports rests on a set somebody labelled by hand:
# the answers to the QA questions, the screening reference, the extracted
# fields, the graded set a signal is calibrated on, the verdicts a judge is
# checked against. Those labels are slow to collect and easy to spoil. A
# person shown the model's answer tends to agree with it, a row deleted in a
# spreadsheet silently drops an item, and "Yes " or "maybe" in a yes-or-no
# column turns into a missing value that nobody notices until the figures
# look odd. So the sheets are written blind by default, carry an id per row,
# and are read back strictly: a value that is not one of the allowed ones
# stops the read and names the row.

#' What each kind of sheet holds: the item columns copied onto it when
#' present (`context`), the ones it cannot do without (`need`), and the
#' columns a person fills in (`decisions`), the first of which says whether
#' the row has been labelled. `note` is the free-text column.
#' @noRd
.gr_label_kinds <- list(
  qa = list(context = c("document", "document_id", "title", "question"),
            need = c("document", "question"),
            decisions = c("answerable", "answer", "quote"), note = "note"),
  screening = list(context = c("document", "document_id", "title", "authors", "year",
                               "journal", "abstract"),
                   need = "document", decisions = "human_decision", note = "human_note"),
  extraction = list(context = c("document", "document_id", "title"),
                    need = "document", decisions = character(0), note = "note"),
  calibration = list(context = c("document", "document_id", "title", "question"),
                     need = c("document", "question"),
                     decisions = c("answerable", "answer"), note = "note"),
  judge = list(context = c("document", "document_id", "question", "criterion", "candidate"),
               need = "candidate", decisions = "verdict", note = "note"),
  pairwise = list(context = c("document", "document_id", "question", "criterion"),
                  need = c("candidate_a", "candidate_b"), decisions = "preferred",
                  note = "note")
)

#' The columns a pairwise sheet carries in place of its items' candidates:
#' the two texts in the order shown, and the key that says which is which.
#' @noRd
.gr_pairwise_cols <- c("text_1", "text_2", "order_key")

#' Item columns about how the item was sampled or assigned. They are never
#' written to a sheet (the stratum or inclusion probability of a screening
#' row says what the model decided), and gr_read_labels() joins them back
#' from `items`.
#' @noRd
.gr_label_design <- c("cluster", "split", "stratum", "strata", "inclusion_prob", "weight",
                      "frame_n", "screened_n", "sampled_from")

#' Write a sheet for people to label
#'
#' Writes a CSV with one row per item, an `item_id` column, the columns a
#' person needs to judge the item, and empty columns for their decisions,
#' with a short instructions file beside it. Read the filled sheet back with
#' [gr_read_labels()].
#'
#' @section Kinds of sheet:
#' \describe{
#'   \item{`"qa"`}{Questions about documents. Items need `document` and
#'     `question`. The person fills `answerable` (yes or no: is the answer in
#'     the document), `answer` (required when answerable) and `quote` (the
#'     passage that gives it).}
#'   \item{`"screening"`}{Records to judge for eligibility. Items need
#'     `document`; `title`, `authors`, `year`, `journal` and `abstract` are
#'     copied when present. The person fills `human_decision` (include or
#'     exclude) and `human_note`, the columns [gr_calibrate()] reads.}
#'   \item{`"extraction"`}{Documents to extract fields from. Items need
#'     `document`, one row per document, and `fields` names the fields. The
#'     person fills one column per field, writing "not reported" when the
#'     document does not report it.}
#'   \item{`"calibration"`}{The graded set a signal is calibrated on. Items
#'     need `document` and `question`, and must include questions the
#'     document cannot answer. The person fills `answerable` and `answer`, and
#'     on a sheet with `blind = FALSE`, `correct` (yes or no: is the model's
#'     answer, shown beside it, right).}
#'   \item{`"judge"`}{Candidates a judge scores, to validate the judge
#'     against. Items need `candidate`, the text being judged, and may give
#'     `question` or `criterion`. The person fills `verdict` (pass or fail).
#'     With `rubric`, `verdict` takes one of the rubric's levels instead; see
#'     "Judge sheets with a rubric".}
#'   \item{`"pairwise"`}{Two texts to compare, to validate a pairwise judge
#'     against. Items need `candidate_a` and `candidate_b`, and may give
#'     `question` or `criterion`. The sheet shows them as `text_1` and
#'     `text_2`, in an order drawn for each row, so the person cannot tell
#'     which candidate is which; the order is kept in `order_key`, an opaque
#'     key tied to the row's id. The person fills `preferred` with 1, 2 or
#'     tie, and [gr_read_labels()] gives it back in candidate order as
#'     `"A"`, `"B"` or `"tie"`.}
#' }
#' Every sheet also has a free-text `note` column (`human_note` for
#' screening).
#'
#' @section Blind sheets:
#' With `blind = TRUE` only the columns listed above for the kind are copied
#' from `items`; nothing else is, so no model output, score, verdict or
#' sampling detail reaches the sheet by accident. With `blind = FALSE` the
#' other columns are copied too, each named `model_<name>` unless it already
#' starts with `model_`. Two that would get one name, such as `score` and
#' `model_score`, stop with an error of class `gr_bad_setting` that names them,
#' unless they hold the same values. Columns about how items were sampled or assigned
#' (`cluster`, `split`, `stratum`, `strata`, `inclusion_prob`, `weight`,
#' `frame_n`, `screened_n`, `sampled_from`) are never written, except on a
#' screening sheet. There a blind sheet carries the frame as the opaque key a
#' blind [gr_reference()] sheet carries, made from plain frame names when
#' `items` has them (a stacked frame also needs `stratum`, `inclusion_prob`,
#' `frame_n` and `screened_n`), so the sheet read back without `items` still
#' tells [gr_calibrate()] what was sampled; with `blind = FALSE` the columns
#' are written as they are. Give the same `items` to [gr_read_labels()] to
#' join the rest back.
#'
#' A pairwise sheet is blind to order whatever `blind` says: `candidate_a`
#' and `candidate_b` are never written as they are, only as `text_1` and
#' `text_2` behind the key. The order of a row comes from a SHA-256 digest of
#' its id and its two texts, so writing the sheet again gives the same order.
#'
#' Calibration grading needs the model's answer, so a blind calibration sheet
#' has no `correct` column: the person records the reference answer, and the
#' model's answers are scored against it afterwards.
#'
#' @section Judge sheets with a rubric:
#' `gr_label_sheet("judge", items, rubric = r)` takes the verdicts from the
#' [hr_rubric()] `r`: the person writes one of its levels in `verdict`. The
#' instructions file gives the levels, the criterion, each level's anchor,
#' the levels that count as a pass and the worked examples, so the person
#' grades by the text the judge reads. The sheet gains two columns, filled
#' on every row: `rubric_id` (the rubric's `id`, empty when it has none) and
#' `rubric_sha256`.
#'
#' An [hr_rubric()] grades a response against a reference answer, so give
#' `items` a `reference` column holding it. With `rubric`, that column goes
#' on the sheet beside `candidate`, on a blind sheet too, and the
#' instructions tell the person to grade against it. Without the column the
#' sheet has no reference to grade against. Read it back with
#' `gr_read_labels(files, "judge", rubric = r)`, where `files` are the
#' sheets written, the CSV files in `attr(sheet, "paths")`. It checks each
#' verdict against the levels and each row's hash against `r`.
#'
#' @section Several reviewers:
#' With `reviewers = k` above 1, each reviewer gets a sheet of their own,
#' `<name>_r1.csv` to `<name>_r<k>.csv`, with a `reviewer` column already
#' filled, so that no reviewer sees another's decisions. [gr_read_labels()]
#' reads them together.
#'
#' `reviewers` can instead be the reviewers' ids, such as
#' `c("r01", "r02")`. Each gets `<name>_<id>.csv`, and the `reviewer` column
#' holds the id, so the labels read back say who gave them; this holds for
#' a single id too. An id becomes part of a file name, so it may hold only
#' ASCII letters (a to z, A to Z), digits, `.`, `_` and `-`, must start with
#' a letter or digit, and must differ from the others in more than case. An
#' accented letter is refused. An id is personal data
#' when it names a person: use a code, and keep the list of who is who
#' elsewhere.
#'
#' @section How many items each set needs:
#' harnessr's development plan budgets these sizes for its own evaluation;
#' treat them as a starting point.
#' \describe{
#'   \item{QA}{About 480 questions over 88 documents, plus 88 explanatory
#'     questions, labelled by two people and adjudicated, with quotes. At an
#'     intraclass correlation of 0.2 for the paired difference between two
#'     settings within a document, this supports about an 8 point margin before a Holm correction; a contrast that sets a default needs
#'     about 136 scored documents, or a margin of about 10.5 points.}
#'   \item{Screening reference}{7 to 9 reviews, about 200 eligible and 1,800
#'     ineligible records, with two blind reviewers on one recent review. See
#'     [gr_screen_sample_size()] for the sample a recall target needs.}
#'   \item{Extraction}{60 documents by 10 fields, two people, with
#'     Krippendorff's alpha per field at its level of measurement
#'     ([gr_extract_agreement()]).}
#'   \item{Calibration graded set}{Sized from the error count it needs, not
#'     from the QA set: n >= 100 / (1 - accuracy) items, so that about 100 are
#'     wrong, with accuracy from a pilot. At 85% accuracy that is about 670
#'     items, on top of the QA set; at 80-90% accuracy the 480 QA questions
#'     hold only about 48 to 96 errors.}
#'   \item{Judge validation}{100 to 200 blind labels with at least 50
#'     positive and 50 negative items, plus 50 labelled by two people for the
#'     agreement between them. A bare total is not enough: at 10% prevalence
#'     100 labels hold 10 positives.}
#' }
#' The default shares of [hr_assign_splits()] put 10% of documents in `dev`,
#' 10% in `exploratory`, 30% in `calibration` and 50% in `test`.
#'
#' @section The file:
#' The CSV is UTF-8 with a byte-order mark, as [gr_reference()] writes it, so
#' a spreadsheet opens accented text correctly; save it back as "CSV UTF-8".
#' Leave a decision empty only for an item not yet labelled.
#'
#' A sheet a person has begun to fill is never written over by chance: when a
#' file about to be written exists and holds text in any column a person
#' fills, or is not a sheet that can be read, the call stops with an error of
#' class `gr_bad_setting` that names it, and writes nothing. A sheet nobody has
#' filled is replaced. `overwrite = TRUE` replaces the file whatever it holds.
#'
#' @param kind `"qa"`, `"screening"`, `"extraction"`, `"calibration"`,
#'   `"judge"` or `"pairwise"`; see "Kinds of sheet".
#' @param items A data frame with one row per item. Its ids come from an
#'   `item_id` column, else an `id` column; without either they are made
#'   from the kind and the row number (`"qa-0001"`), so pass the same rows in
#'   the same order to [gr_read_labels()]. Column names are matched exactly:
#'   a column such as `ideal_answer` is never taken for `id`, so reference
#'   answers cannot reach a blind sheet as ids.
#' @param path Where to write the CSV. `NULL` returns the sheet without
#'   writing. The instructions go to `<name>_instructions.txt` beside it.
#' @param blind Leave model output out of the sheet; see "Blind sheets".
#' @param reviewers How many people label each item, a whole number of at
#'   least 1, or their ids as a character vector; see "Several reviewers".
#' @param fields For `kind = "extraction"`, the fields: names, a [gr_fields()]
#'   schema or a [gr_protocol()]. A schema's descriptions and allowed values
#'   go into the instructions. A field may not be named like one of the
#'   sheet's own columns, nor start with `model_`.
#' @param rubric For `kind = "judge"`: `NULL` for pass or fail, or an
#'   [hr_rubric()] whose levels and text the sheet uses; see "Judge sheets
#'   with a rubric".
#' @param overwrite `TRUE` to replace a sheet that a person has filled in; the
#'   default stops instead. See "The file".
#' @return The sheet as a data frame (several reviewers' sheets stacked, with
#'   their `reviewer` column), invisibly when written; then its `paths`
#'   attribute holds the files written.
#' @seealso [gr_read_labels()], [hr_assign_splits()], [gr_reference()],
#'   `vignette("evaluate")`, section "Label sheets"
#' @family reference sets
#' @export
#' @examples
#' qa <- data.frame(document = c("a.pdf", "a.pdf", "b.pdf"),
#'                  question = c("What was revenue?", "Who audited it?",
#'                               "When did the trial start?"),
#'                  model_answer = c("45.2 million", "Not stated", "2019"))
#' gr_label_sheet("qa", qa)
#'
#' path <- file.path(tempdir(), "qa-labels.csv")
#' gr_label_sheet("qa", qa, path = path)
#' readLines(sub("[.]csv$", "_instructions.txt", path))
gr_label_sheet <- function(kind = c("qa", "screening", "extraction", "calibration", "judge",
                                    "pairwise"),
                           items, path = NULL, blind = TRUE, reviewers = 1, fields = NULL,
                           rubric = NULL, overwrite = FALSE) {
  whole_args()
  kind <- match.arg(kind)
  rubric <- label_rubric(rubric, kind)
  if (!isTRUE(blind) && !isFALSE(blind)) {
    gr_abort("`blind` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  rater_ids <- if (is.character(reviewers)) label_reviewer_ids(reviewers)
  rv <- if (!is.null(rater_ids)) length(rater_ids) else suppressWarnings(as.numeric(reviewers))
  if (length(rv) != 1L || is.na(rv) || !is.finite(rv) || rv < 1 || rv != floor(rv)) {
    gr_abort(paste("`reviewers` must be a single whole number of at least 1, or the",
                   "reviewers' ids as a character vector."), class = "gr_bad_setting")
  }
  # One sheet with no `reviewer` column, as before ids were taken, only for
  # a number: an id always names its own file and fills the column.
  single <- rv == 1 && is.null(rater_ids)
  if (!is.data.frame(items) || !nrow(items)) {
    gr_abort("`items` must be a data frame with one row per item.", class = "gr_bad_setting")
  }
  items <- whole_columns(items)
  if (!is.null(path) && (!is.character(path) || length(path) != 1L || is.na(path) ||
                         !nzchar(path))) {
    gr_abort("`path` must be one file path, or NULL.", class = "gr_bad_setting")
  }
  if (!isTRUE(overwrite) && !isFALSE(overwrite)) {
    gr_abort("`overwrite` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  spec <- label_spec(kind, fields, blind)
  miss <- setdiff(spec$need, names(items))
  if (length(miss)) {
    gr_abort(sprintf("A %s sheet needs `items` column(s) %s.", kind,
                     paste(sprintf("`%s`", miss), collapse = ", ")), class = "gr_bad_setting")
  }
  for (col in spec$need) {
    v <- trimws(as.character(items[[col]]))
    blank <- which(is.na(v) | !nzchar(v))
    if (length(blank)) {
      gr_abort(sprintf("Item %d has no `%s`.", blank[1], col), class = "gr_bad_setting")
    }
  }
  if (kind == "extraction" && anyDuplicated(as.character(items[["document"]]))) {
    gr_abort(sprintf("An extraction sheet has one row per document; '%s' appears twice.",
                     items[["document"]][anyDuplicated(as.character(items[["document"]]))]),
             class = "gr_bad_setting")
  }
  ids <- label_ids(items, kind)

  sheet <- data.frame(item_id = ids, stringsAsFactors = FALSE)
  ctx <- intersect(spec$context, names(items))
  # A rubric grades against a reference answer, and the person needs it as
  # much as the judge does. It is the reference, not model output, so a
  # blind sheet keeps it.
  if (!is.null(rubric) && "reference" %in% names(items)) ctx <- c(ctx, "reference")
  for (col in ctx) sheet[[col]] <- items[[col]]
  if (kind == "pairwise") {
    a <- as.character(items[["candidate_a"]])
    b <- as.character(items[["candidate_b"]])
    swap <- vapply(seq_along(ids), function(i) pair_swapped(ids[i], a[i], b[i]), logical(1))
    sheet$text_1 <- ifelse(swap, b, a)
    sheet$text_2 <- ifelse(swap, a, b)
    sheet$order_key <- vapply(seq_along(ids), function(i) pair_key(ids[i], swap[i]),
                              character(1))
  }
  if (kind == "screening" && !is.null(items[["sampled_from"]])) {
    # gr_calibrate() needs the frame, and a sheet read back without `items`
    # has nothing else to give it. A blind sheet carries it as the opaque key
    # gr_reference(blind = TRUE) writes, made here from plain frame names, so
    # it says nothing to the person reading it.
    if (blind) {
      keys <- label_frame_keys(items)
      if (is.null(keys)) {
        gr_warn(paste0("The items' `sampled_from` cannot be written as a key (a stacked ",
                       "frame needs `stratum`, `inclusion_prob`, `frame_n` and `screened_n`), ",
                       "so it is left off the sheet. Pass the same `items` to ",
                       "gr_read_labels() to join it back."), class = "gr_labels_missing")
      } else {
        sheet$sampled_from <- keys
      }
    } else {
      sheet$sampled_from <- items[["sampled_from"]]
      for (col in intersect(c("stratum", "inclusion_prob", "frame_n", "screened_n"),
                            names(items))) {
        sheet[[col]] <- items[[col]]
      }
    }
  }
  if (!blind) {
    rest <- setdiff(names(items), c("item_id", "id", spec$context, .gr_label_design,
                                    spec$need, names(sheet)))
    named <- label_model_names(items, rest, "items")
    for (nm in setdiff(names(named), names(sheet))) sheet[[nm]] <- items[[named[[nm]]]]
  }
  if (!is.null(rubric)) {
    # Written on every row, so a row copied into another sheet still says
    # which rubric it was labelled under, and gr_read_labels(rubric = )
    # checks it.
    sheet$rubric_id <- rep(rubric$id %||% NA_character_, nrow(sheet))
    sheet$rubric_sha256 <- rep(rubric$rubric_sha256, nrow(sheet))
  }
  for (col in c(spec$decisions, spec$note)) sheet[[col]] <- NA_character_
  rownames(sheet) <- NULL

  sheets <- lapply(seq_len(rv), function(k) {
    if (single) return(sheet)
    who <- if (is.null(rater_ids)) as.character(k) else rater_ids[k]
    cbind(sheet[, "item_id", drop = FALSE], reviewer = rep(who, nrow(sheet)),
          sheet[, -1L, drop = FALSE], stringsAsFactors = FALSE)
  })
  out <- if (single) sheet else do.call(rbind, sheets)
  rownames(out) <- NULL
  attr(out, "label_kind") <- kind
  if (is.null(path)) return(out)

  stem <- sub("[.]csv$", "", path, ignore.case = TRUE)
  files <- if (!is.null(rater_ids)) sprintf("%s_%s.csv", stem, rater_ids)
           else if (rv == 1) paste0(stem, ".csv") else sprintf("%s_r%d.csv", stem, seq_len(rv))
  if (!overwrite) check_unfilled(files, sheet, kind)
  for (k in seq_len(rv)) write_reference_csv(sheets[[k]], files[k])
  guide <- paste0(stem, "_instructions.txt")
  writeLines(enc2utf8(label_instructions(kind, spec, blind, rv, files, rubric,
                                                  reference = "reference" %in% ctx)),
             guide,
             useBytes = TRUE)
  gr_msg(sprintf("Wrote %d item(s) to %s, with instructions in '%s'. Read the filled %s back with gr_read_labels().",
                 nrow(sheet), paste(sprintf("'%s'", files), collapse = ", "), guide,
                 if (length(files) == 1L) "sheet" else "sheets"))
  attr(out, "paths") <- c(files, guide)
  invisible(out)
}

#' Stop when writing a sheet over any of `files` would erase what a person
#' typed there. `sheet` is the sheet to be written, whose empty columns are the
#' ones a person fills.
#'
#' The sheet on disk may have been written with other settings: other fields,
#' or several reviewers' decision columns. So any text counts that is not in a
#' column the package fills itself: the kind's item columns, the design
#' columns, a `model_` column, one of `own`, or one that `sheet` has filled. A
#' file that is not a sheet is not replaced either, unless it is empty.
#' @noRd
check_unfilled <- function(files, sheet, kind, own = character(0)) {
  has_text <- function(v) any(!is.na(v) & nzchar(trimws(as.character(v))))
  filled <- vapply(sheet, has_text, NA)
  ours <- c("item_id", "reviewer", .gr_label_kinds[[kind]]$context, .gr_label_design,
            .gr_pairwise_cols, "candidate", "reference", "rubric_id", "rubric_sha256", own)
  ours <- c(setdiff(ours, names(sheet)[!filled]), names(sheet)[filled])
  for (f in files[file.exists(files)]) {
    if (file.size(f) %in% 0) next
    advice <- "Give another `path`, or set `overwrite = TRUE` to replace the file."
    old <- tryCatch(suppressWarnings(read_reference_csv(
      f, na.strings = "", colClasses = "character", check.names = FALSE)), error = function(e) NULL)
    if (!any(c("item_id", "document") %in% names(old))) {
      gr_abort(sprintf("'%s' exists and cannot be read as a sheet. %s", f, advice),
               class = "gr_bad_setting")
    }
    typed <- which(vapply(old, has_text, NA) & !names(old) %in% ours &
                     !(startsWith(names(old), "model_") & !names(old) %in% names(sheet)[!filled]))
    if (length(typed)) {
      gr_abort(sprintf(paste("'%s' has been filled in (column `%s`), and writing the sheet again",
                             "would erase that. %s"), f, names(old)[typed[1]], advice),
               class = "gr_bad_setting")
    }
  }
  invisible(NULL)
}

#' Read a filled label sheet
#'
#' Reads one or more sheets written by [gr_label_sheet()], checks every
#' value and id, and returns the labels in the form the package's
#' comparisons take: a screening reference for [gr_calibrate()], a table for
#' [gr_extract_agreement()], calibration labels, or labels to compare a
#' judge's verdicts with in [hr_agreement()] or [hr_judge_validate()]. A
#' pairwise sheet comes back in candidate order: `preferred` is `"A"`,
#' `"B"` or `"tie"`, whichever order the row was shown in, so it can be set
#' beside a pairwise judge's verdicts and validated with
#' `hr_judge_validate(positive = "A")`, where a tie counts as negative. A calibration sheet written
#' with `blind = FALSE` gives a graded set [hr_calibrate_signal()] takes,
#' with or without `items`: without them, the sheet's `model_score` column
#' is read back as the number `score`. A blind one gives reference answers;
#' score the model's answers against them to make the `correct` column it
#' needs.
#'
#' @section What is checked:
#' * Every row has an `item_id`, and no id appears twice for one reviewer.
#'   With `items`, every id is one of the items', and an item missing from
#'   the sheets is reported with a warning of class `gr_labels_missing`.
#' * With `assignment`, every row was assigned to the reviewer who filled it,
#'   and an assigned item missing from that reviewer's sheet is reported
#'   with a warning of class `gr_labels_missing`. Reviewers given different
#'   items, as [gr_review_sheet()] deals them, then read back with no
#'   warning, where without `assignment` each reviewer is expected to have
#'   every item.
#' * Yes-or-no columns (`answerable`, `correct`) hold yes, no, y, n, true,
#'   false, 1 or 0, in any case. `human_decision` holds include or exclude,
#'   `verdict` pass or fail, and `preferred` 1, 2 or tie.
#' * With `rubric` or `levels`, `verdict` holds one of those levels instead
#'   of pass or fail. Case is ignored when no two levels differ in case
#'   alone (then `"Good"` reads as `"good"`); otherwise a verdict must match
#'   a level exactly. Each verdict comes back spelled as the level is. With
#'   `rubric`, a sheet that has a `rubric_sha256` column, as
#'   `gr_label_sheet(rubric = )` writes, must hold the rubric's hash on
#'   every row, so labels made under one rubric are not read as another's.
#' * A pairwise row's `order_key` is a key [gr_label_sheet()] wrote for that
#'   row's `item_id`; a key edited, lost or moved to another row is an
#'   error.
#' * An answerable QA or calibration item has an `answer`, and one that is
#'   not answerable has none; an item whose
#'   `answerable` is empty has no other decision filled; a calibration sheet
#'   with a `correct` column has it filled on every labelled row.
#' * An extraction row with any field filled has every field filled (with
#'   "not reported" where the document does not report it), and with a
#'   schema each value reads as its field's type: a whole number, a number,
#'   yes or no, or one of an `enum` field's values.
#'
#' Every value that fails is collected, and the error, of class
#' `gr_bad_labels`, names the sheet, the row (counting the header as row 1,
#' as a spreadsheet does) and the item. Its `problems` field holds them all.
#' A row whose first decision column is empty is an item not yet labelled: it
#' is returned with its decisions `NA`, and counted.
#'
#' @param path One or more CSV files written by [gr_label_sheet()] (one per
#'   reviewer), or the sheet as a data frame.
#' @param kind The kind the sheet was written as.
#' @param items The items the sheet was written from. Optional; with them,
#'   ids are checked against the items and the items' other columns
#'   (`cluster`, `split`, `inclusion_prob`, a signal's `score` and so on) are
#'   joined to the labels by `item_id`.
#' @param fields For `kind = "extraction"`: names, a [gr_fields()] schema or
#'   a [gr_protocol()]. A schema also checks each value's type. `NULL` takes
#'   every column of the sheet that is not an id, item, model or note column.
#' @param rubric For `kind = "judge"`: `NULL`, or the [hr_rubric()] the sheet
#'   was written with. Its levels are the verdicts allowed; see "What is
#'   checked".
#' @param levels For `kind = "judge"` without a rubric: `NULL`, or the
#'   verdicts allowed, two or more distinct strings (whole numbers are taken
#'   as strings). `NULL` for both keeps pass or fail.
#' @param assignment `NULL`, or the assignment file [gr_review_sheet()]
#'   wrote beside the sheets (its path, or the `assignment` attribute of the
#'   sheet it returned): which reviewer grades which item. With it, the
#'   check for missing items follows the assignment; see "What is checked".
#' @return A data frame with one row per sheet row: `item_id`, `reviewer`
#'   when there are several, the item columns, the decisions and the note,
#'   then any columns joined from `items`. An item column named like one of
#'   the sheet's decision or note columns (`answer`, `verdict` and so on,
#'   often the model's own output), or named `reviewer`, is joined as
#'   `model_<name>`, unless the sheet already has a column of that name. `answerable` and `correct` are
#'   logical; `human_decision` and `verdict` are lower case; extraction values
#'   are text as written. A pairwise result has `preferred` as `"A"`, `"B"`
#'   or `"tie"` in candidate order and `shown_first`, the candidate shown as
#'   `text_1`. A calibration result has a `cluster` column (from
#'   `items`, else `document`), and a `correct` column only when the sheet
#'   was written with `blind = FALSE`; only then is it ready for
#'   [hr_calibrate_signal()]. Its `score` comes from `items` when they are
#'   given, else from the sheet's `model_score` (yes and no, or `TRUE` and
#'   `FALSE`, read as 1 and 0; left out when a value is not a number).
#'   Attributes: `label_kind`; `unlabelled`, the number of rows not yet
#'   labelled; and `sources`, a data frame with one row per file read:
#'   `path` as given, `sha256` (the SHA-256 of the file's bytes, as
#'   `sha256sum` prints it) and `read_utc` (when it was read, UTC, as text
#'   such as `"2026-12-01T10:00:00Z"`). A sheet given as a data frame has one
#'   row there, with `path` and `sha256` `NA`. `source_rows` gives each
#'   row's file, as a row number of `sources`, named by the row's reviewer
#'   and item id. With `assignment`, its columns other than `item_id`,
#'   `reviewer` and `sheet` (the run and draw behind each row, such as
#'   `row`, `arm` and `inclusion_prob`) are joined by `item_id`, after any
#'   joined from `items`. With `rubric`, the `rubric`
#'   attribute holds it, and with `rubric` or `levels`, the `levels`
#'   attribute holds the verdicts allowed. For an extraction sheet, the
#'   `fields` attribute names its field columns. [gr_labels_scores()] reads
#'   all three.
#' @seealso [gr_label_sheet()], [gr_review_sheet()], [gr_labels_scores()],
#'   [gr_calibrate()], [gr_extract_agreement()], [hr_calibrate_signal()],
#'   [hr_agreement()],
#'   `vignette("evaluate")`, section "Label sheets"
#' @family reference sets
#' @export
#' @examples
#' qa <- data.frame(document = c("a.pdf", "a.pdf", "b.pdf"),
#'                  question = c("What was revenue?", "Who audited it?",
#'                               "When did the trial start?"))
#' path <- file.path(tempdir(), "qa-read.csv")
#' gr_label_sheet("qa", qa, path = path)
#'
#' # A person fills it in; here the filling is simulated.
#' sheet <- read.csv(path, fileEncoding = "UTF-8-BOM")
#' sheet$answerable <- c("yes", "no", "yes")
#' sheet$answer <- c("45.2 million dollars", NA, "March 2019")
#' write.csv(sheet, path, row.names = FALSE, na = "")
#'
#' gr_read_labels(path, "qa", items = qa)
#' unlink(path)
gr_read_labels <- function(path, kind, items = NULL, fields = NULL, rubric = NULL,
                           levels = NULL, assignment = NULL) {
  whole_args()
  kinds <- names(.gr_label_kinds)
  if (missing(kind) || !is.character(kind) || length(kind) != 1L || !kind %in% kinds) {
    gr_abort(sprintf("`kind` must be one of %s.", paste(sprintf("'%s'", kinds), collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (!is.null(items) && (!is.data.frame(items) || !nrow(items))) {
    gr_abort("`items` must be the data frame the sheet was written from, or NULL.",
             class = "gr_bad_setting")
  }
  if (!is.null(items)) items <- whole_columns(items)
  rubric <- label_rubric(rubric, kind)
  vocab <- label_levels(rubric, levels, kind)
  assigned <- if (!is.null(assignment)) label_assignment(assignment)
  spec <- label_spec(kind, fields, blind = TRUE, need_fields = FALSE)
  d <- label_read_sheets(path)
  sources <- attr(d, "sources")
  if (!"item_id" %in% names(d)) {
    gr_abort(paste0("The sheet has no `item_id` column; read it from a sheet gr_label_sheet() wrote.",
                    if (any(grepl("item_id.?;", names(d)))) paste0(
                      " Its columns are separated by semicolons: save it again with commas.")),
             class = "gr_bad_labels")
  }
  known <- c("item_id", "reviewer", spec$context, .gr_label_design, spec$note,
             ".sheet", ".row", "correct", "answerable", "answer", "quote", "human_decision",
             "verdict", "preferred", .gr_pairwise_cols)
  if (kind == "extraction") {
    if (!length(spec$fields)) {
      spec$fields <- setdiff(names(d), c(known, grep("^model_", names(d), value = TRUE)))
    }
    if (!length(spec$fields)) {
      gr_abort("The sheet has no field columns to read.", class = "gr_bad_labels")
    }
    spec$decisions <- spec$fields
  }
  miss <- setdiff(spec$decisions, names(d))
  if (length(miss)) {
    gr_abort(sprintf("This is not a %s sheet: it has no column(s) %s.", kind,
                     paste(sprintf("`%s`", miss), collapse = ", ")), class = "gr_bad_labels")
  }
  if (kind == "calibration" && "correct" %in% names(d)) spec$decisions <- c(spec$decisions, "correct")
  if (kind == "pairwise" && !"order_key" %in% names(d)) {
    gr_abort("This is not a pairwise sheet: it has no column `order_key`.",
             class = "gr_bad_labels")
  }
  for (col in intersect(c("item_id", "reviewer", spec$decisions, spec$note,
                          if (kind == "pairwise") "order_key"), names(d))) {
    v <- trimws(d[[col]])
    v[!is.na(v) & !nzchar(v)] <- NA_character_
    d[[col]] <- v
  }

  probs <- list()
  flag <- function(rows, msg) {
    if (length(rows)) {
      probs[[length(probs) + 1L]] <<- data.frame(sheet = d[[".sheet"]][rows],
                                                 row = d[[".row"]][rows],
                                                 item_id = d[["item_id"]][rows], problem = msg,
                                                 stringsAsFactors = FALSE)
    }
  }
  flag(which(is.na(d[["item_id"]])), "`item_id` is empty.")
  rv_key <- if (is.null(d[["reviewer"]])) rep("", nrow(d))
            else ifelse(is.na(d[["reviewer"]]), "", d[["reviewer"]])
  key <- paste(rv_key, d[["item_id"]], sep = "\u0001")
  dup <- which(!is.na(d[["item_id"]]) & duplicated(key))
  flag(dup, sprintf("item '%s' appears more than once%s.", d[["item_id"]][dup],
                    ifelse(nzchar(rv_key[dup]), sprintf(" for reviewer %s", rv_key[dup]), "")))
  if (!is.null(d[["reviewer"]])) flag(which(is.na(d[["reviewer"]])), "`reviewer` is empty.")
  item_ids <- if (!is.null(items)) label_ids(items, kind) else NULL
  if (!is.null(item_ids)) {
    bad <- which(!is.na(d[["item_id"]]) & !d[["item_id"]] %in% item_ids)
    flag(bad, sprintf("item '%s' is not one of `items`.", d[["item_id"]][bad]))
  }
  if (!is.null(assigned)) {
    # A row is checked against the reviewer the assignment gave it to; a
    # sheet with no `reviewer` column only against the assignment's items.
    ok <- if (is.null(d[["reviewer"]])) d[["item_id"]] %in% assigned$item_id
          else paste(rv_key, d[["item_id"]], sep = "\u0001") %in%
            paste(assigned$reviewer, assigned$item_id, sep = "\u0001")
    bad <- which(!is.na(d[["item_id"]]) & !ok)
    flag(bad, sprintf("item '%s' is not assigned to %s in the assignment.", d[["item_id"]][bad],
                      ifelse(nzchar(rv_key[bad]), sprintf("reviewer %s", rv_key[bad]),
                             "any reviewer")))
  }

  check_set <- function(col, allowed, what) {
    v <- lower_text(d[[col]])
    bad <- which(!is.na(v) & !v %in% allowed)
    flag(bad, sprintf("`%s` must be %s; found '%s'.", col, what, d[[col]][bad]))
    v
  }
  yes_no <- function(col) {
    v <- check_set(col, c(.gr_true_words, .gr_false_words), "yes or no")
    out <- rep(NA, length(v))
    out[v %in% .gr_true_words] <- TRUE
    out[v %in% .gr_false_words] <- FALSE
    out
  }
  labelled <- switch(kind,
    qa = , calibration = {
      ans <- yes_no("answerable")
      need <- which(ans %in% TRUE & is.na(d[["answer"]]))
      flag(need, "`answerable` is yes but `answer` is empty.")
      flag(which(ans %in% FALSE & !is.na(d[["answer"]])),
           "`answerable` is no but `answer` is filled; clear one of them.")
      others <- intersect(c("answer", "quote", "correct"), names(d))
      filled <- Reduce(`|`, lapply(others, function(c) !is.na(d[[c]])))
      early <- which(is.na(d[["answerable"]]) & filled)
      flag(early, "`answerable` is empty but other decisions are filled.")
      if ("correct" %in% spec$decisions) {
        d[["correct"]] <- yes_no("correct")
        flag(which(!is.na(d[["answerable"]]) & is.na(d[["correct"]])), "`correct` is empty.")
      }
      d[["answerable"]] <- ans
      !is.na(d[["answerable"]])
    },
    screening = {
      d[["human_decision"]] <- check_set("human_decision", .gr_reference_decisions,
                                    "include or exclude")
      !is.na(d[["human_decision"]])
    },
    judge = {
      if (is.null(vocab)) {
        d[["verdict"]] <- check_set("verdict", c("pass", "fail"), "pass or fail")
      } else {
        d[["verdict"]] <- label_match_levels(d[["verdict"]], vocab, function(rows, found) {
          flag(rows, sprintf("`verdict` must be one of %s; found '%s'.",
                             paste(sprintf("'%s'", vocab), collapse = ", "), found))
        })
      }
      if (!is.null(rubric) && "rubric_sha256" %in% names(d)) {
        h <- trimws(d[["rubric_sha256"]])
        flag(which(!is.na(d[["item_id"]]) & (is.na(h) | h != rubric$rubric_sha256)),
             sprintf(paste("`rubric_sha256` is not the rubric's (%s): the sheet was written",
                           "for another rubric, or the cell was edited."),
                     substr(rubric$rubric_sha256, 1L, 12L)))
      }
      !is.na(d[["verdict"]])
    },
    pairwise = {
      v <- check_set("preferred", c("1", "2", "tie"), "1, 2 or tie")
      swap <- vapply(seq_len(nrow(d)), function(i) {
        pair_unkey(d[["order_key"]][i], d[["item_id"]][i])
      }, logical(1))
      flag(which(!is.na(d[["item_id"]]) & is.na(swap)),
           "`order_key` is not the key written for this row; restore it from the sheet as written.")
      first <- ifelse(swap, "B", "A")
      second <- ifelse(swap, "A", "B")
      d[["shown_first"]] <- first
      d[["preferred"]] <- ifelse(is.na(v), NA_character_,
                                 ifelse(v == "tie", "tie", ifelse(v == "1", first, second)))
      !is.na(v)
    },
    extraction = {
      cells <- as.data.frame(lapply(d[spec$fields], function(v) !is.na(v)))
      any_filled <- rowSums(cells) > 0
      for (f in spec$fields) {
        gap <- which(any_filled & is.na(d[[f]]))
        flag(gap, sprintf("`%s` is empty; write 'not reported' if the document does not report it.", f))
        fd <- spec$schema[[f]]
        if (is.null(fd)) next
        v <- d[[f]]
        bad <- which(!is.na(v) & vapply(v, function(x) {
          is.null(agreement_read(x, fd)) && !is_one_of_words(x, .gr_unreported_words)
        }, logical(1)))
        flag(bad, sprintf("`%s` must be %s; found '%s'.", f, label_type_words(fd), v[bad]))
      }
      any_filled
    })

  if (length(probs)) {
    p <- do.call(rbind, probs)
    p <- p[order(p$sheet, p$row), , drop = FALSE]
    rownames(p) <- NULL
    shown <- utils::head(p, 8L)
    lines <- sprintf("%s row %d (item '%s'): %s", shown$sheet, shown$row,
                     ifelse(is.na(shown$item_id), "?", shown$item_id), shown$problem)
    more <- if (nrow(p) > nrow(shown)) sprintf("\n... and %d more.", nrow(p) - nrow(shown)) else ""
    gr_abort(sprintf("%d value(s) in the %s sheet cannot be read:\n%s%s", nrow(p), kind,
                     paste(lines, collapse = "\n"), more),
             class = "gr_bad_labels", problems = p)
  }

  if (!is.null(assigned)) {
    # The assignment says who grades what, so a reviewer who was given only
    # some of the items is complete with those.
    have <- if (is.null(d[["reviewer"]])) assigned$item_id %in% d[["item_id"]]
            else paste(assigned$reviewer, assigned$item_id, sep = "\u0001") %in% key
    if (!all(have)) {
      i <- which(!have)[1]
      gr_warn(sprintf(paste("%d assigned item(s) are missing from the sheets, starting with",
                            "'%s' for reviewer %s."),
                      sum(!have), assigned$item_id[i], assigned$reviewer[i]),
              class = "gr_labels_missing")
    }
  } else if (!is.null(item_ids)) {
    groups <- if (is.null(d[["reviewer"]])) list(d[["item_id"]])
              else split(d[["item_id"]], d[["reviewer"]])
    lost <- unique(unlist(lapply(groups, function(g) setdiff(item_ids, g))))
    if (length(lost)) {
      gr_warn(sprintf("%d item(s) are missing from the %s, starting with '%s'.", length(lost),
                      if (length(groups) > 1L) "reviewers' sheets" else "sheet", lost[1]),
              class = "gr_labels_missing")
    }
  } else if (!is.null(d[["reviewer"]])) {
    groups <- split(d[["item_id"]], d[["reviewer"]])
    all_ids <- unique(d[["item_id"]])
    short <- names(groups)[vapply(groups, function(g) length(setdiff(all_ids, g)) > 0L,
                                  logical(1))]
    if (length(short)) {
      gr_warn(sprintf("Reviewer(s) %s do not have every item the others have.",
                      paste(short, collapse = ", ")), class = "gr_labels_missing")
    }
  }

  cols <- c("item_id", if (!is.null(d[["reviewer"]])) "reviewer",
            setdiff(names(d), c("item_id", "reviewer", spec$decisions, spec$note,
                                ".sheet", ".row")),
            spec$decisions, intersect(spec$note, names(d)))
  out <- d[, cols, drop = FALSE]
  if (!is.null(items)) {
    at <- match(out[["item_id"]], item_ids)
    # An item column named like a decision is usually the model's own output
    # (its answer, or a judge's verdict), the thing the labels are compared
    # with, so it comes back as model_<name>, as a blind = FALSE sheet names it.
    # `reviewer` too: it says who graded the row, not where the item is from.
    own <- c("reviewer", spec$decisions, "correct", spec$note)
    for (col in setdiff(names(items), c("item_id", "id"))) {
      nm <- if (col %in% own) paste0("model_", col) else col
      if (!nm %in% names(out)) out[[nm]] <- items[[col]][at]
    }
  }
  if (!is.null(assigned)) {
    # The run and draw behind each row, the same for every reviewer of it.
    first <- assigned[!duplicated(assigned$item_id), , drop = FALSE]
    at <- match(out[["item_id"]], first$item_id)
    for (col in setdiff(names(first), c("item_id", "reviewer", "sheet"))) {
      if (!col %in% names(out)) out[[col]] <- first[[col]][at]
    }
  }
  if (kind == "calibration" && is.null(out[["cluster"]])) out[["cluster"]] <- out[["document"]]
  # A blind = FALSE sheet writes the signal's `score` as `model_score`, as
  # text once it has been through a CSV. Read back without `items`, that is
  # the only copy, so it is restored as the number hr_calibrate_signal() reads.
  if (kind == "calibration" && is.null(out[["score"]]) && !is.null(out[["model_score"]])) {
    sc <- label_score(out[["model_score"]])
    if (!is.null(sc)) out[["score"]] <- sc
  }
  rownames(out) <- NULL
  n_empty <- sum(!labelled)
  attr(out, "label_kind") <- kind
  attr(out, "unlabelled") <- n_empty
  attr(out, "sources") <- sources
  # Each row's file, keyed by reviewer and item, which are unique by now. A
  # subset of the rows keeps the whole `sources`; gr_labels_scores() matches
  # the rows it is given against these keys and hashes only their files.
  source_rows <- attr(d, "source_index")
  names(source_rows) <- label_row_keys(out)
  attr(out, "source_rows") <- source_rows
  if (!is.null(rubric)) attr(out, "rubric") <- rubric
  if (!is.null(vocab)) attr(out, "levels") <- vocab
  # Which columns are fields, and not joined from `items` or `assignment`.
  if (kind == "extraction") attr(out, "fields") <- spec$fields
  msg <- sprintf("Read %d row(s): %d labelled, %d not yet labelled.", nrow(out),
                 nrow(out) - n_empty, n_empty)
  # Advice on numbers of labels is about items, and several reviewers give an
  # item several rows. One they disagree on counts on both sides.
  n_items <- function(rows) length(unique(out[["item_id"]][rows]))
  by_item <- function(is_pos, is_neg, words) {
    n <- c(n_items(is_pos), n_items(is_neg))
    list(few = min(n) < 50L,
         text = if (n[1] == sum(is_pos) && n[2] == sum(is_neg)) ""
                else sprintf(" By item: %d with %s, %d with %s.", n[1], words[1], n[2], words[2]))
  }
  if (kind == "pairwise") {
    n_a <- sum(out[["preferred"]] %in% "A")
    n_b <- sum(out[["preferred"]] %in% "B")
    n_tie <- sum(out[["preferred"]] %in% "tie")
    msg <- paste0(msg, sprintf(" %d prefer A, %d B, %d tie.", n_a, n_b, n_tie))
    each <- by_item(out[["preferred"]] %in% "A", out[["preferred"]] %in% c("B", "tie"),
                    c("A", "B or tie"))
    msg <- paste0(msg, each$text)
    if (each$few) {
      msg <- paste0(msg, " Validating a judge with positive = \"A\" needs at least 50 A and ",
                    "50 B or tie.")
    }
  }
  if (kind == "judge" && is.null(vocab)) {
    n_pass <- sum(out[["verdict"]] %in% "pass")
    n_fail <- sum(out[["verdict"]] %in% "fail")
    msg <- paste0(msg, sprintf(" %d pass, %d fail.", n_pass, n_fail))
    each <- by_item(out[["verdict"]] %in% "pass", out[["verdict"]] %in% "fail", c("pass", "fail"))
    msg <- paste0(msg, each$text)
    if (each$few) msg <- paste0(msg, " Validating a judge needs at least 50 of each.")
  } else if (kind == "judge") {
    n_each <- vapply(vocab, function(l) sum(out[["verdict"]] %in% l), integer(1))
    msg <- paste0(msg, " ", paste(sprintf("'%s' %d", vocab, n_each), collapse = ", "), ".")
    if (!is.null(rubric)) {
      n_pass <- sum(out[["verdict"]] %in% rubric$pass_levels)
      n_fail <- sum(!is.na(out[["verdict"]])) - n_pass
      msg <- paste0(msg, sprintf(" %d in a pass level, %d not.", n_pass, n_fail))
      in_pass <- out[["verdict"]] %in% rubric$pass_levels
      each <- by_item(in_pass, !is.na(out[["verdict"]]) & !in_pass,
                      c("a pass level", "another level"))
      msg <- paste0(msg, each$text)
      if (each$few) msg <- paste0(msg, " Validating a judge needs at least 50 of each.")
    }
  }
  gr_msg(msg)
  out
}

#' A rubric given to a judge sheet, checked: an hr_rubric whose
#' `rubric_sha256` still describes it. NULL stays NULL. The check rebuilds the
#' rubric with hr_rubric() from the parts its hash covers.
#' @noRd
label_rubric <- function(rubric, kind) {
  if (is.null(rubric)) return(NULL)
  if (kind != "judge") {
    gr_abort(sprintf("`rubric` is for a judge sheet, not a %s sheet.", kind),
             class = "gr_bad_setting")
  }
  if (!inherits(rubric, "hr_rubric") || !is.character(rubric$rubric_sha256) ||
      length(rubric$rubric_sha256) != 1L) {
    gr_abort("`rubric` must come from hr_rubric() or hr_rubric_read().", class = "gr_bad_setting")
  }
  again <- tryCatch(suppressWarnings(hr_rubric(
    rubric$criterion, levels = rubric$levels, anchors = rubric$anchors, scale = rubric$scale,
    pass_levels = rubric$pass_levels, examples = rubric$examples)$rubric_sha256),
    error = function(e) NA_character_)
  if (!identical(again, rubric$rubric_sha256)) {
    gr_abort(paste("`rubric` was changed after it was built, so its `rubric_sha256` no longer",
                   "describes it. Build it again with hr_rubric()."),
             class = "hr_rubric_hash_mismatch")
  }
  rubric
}

#' The verdicts a judge sheet allows: the rubric's levels, else `levels`
#' checked as hr_rubric() checks them (whole numbers become strings), else
#' NULL for the default pass or fail.
#' @noRd
label_levels <- function(rubric, levels, kind) {
  if (is.null(levels)) return(if (!is.null(rubric)) rubric$levels)
  if (!is.null(rubric)) {
    gr_abort("Give `rubric` or `levels`, not both: a rubric holds its levels.",
             class = "gr_bad_setting")
  }
  if (kind != "judge") {
    gr_abort(sprintf("`levels` is for a judge sheet, not a %s sheet.", kind),
             class = "gr_bad_setting")
  }
  if (is.numeric(levels) && !anyNA(levels) && all(is.finite(levels)) &&
      all(levels == round(levels))) {
    levels <- format(levels, scientific = FALSE, trim = TRUE)
  }
  if (!is.character(levels) || anyNA(levels) || !all(nzchar(trimws(levels)))) {
    gr_abort("`levels` must be the verdicts allowed: strings or whole numbers, none blank.",
             class = "gr_bad_setting")
  }
  levels <- trimws(unname(levels))
  if (length(levels) < 2L || anyDuplicated(levels)) {
    gr_abort("`levels` must hold two verdicts or more, each once.", class = "gr_bad_setting")
  }
  levels
}

#' Verdicts matched to the allowed levels and returned in the levels'
#' spelling. Case is ignored only when no two levels differ in case alone;
#' otherwise a verdict must match exactly. `bad(rows, found)` is called with
#' the rows that match no level.
#' @noRd
label_match_levels <- function(v, levels, bad) {
  low <- lower_text(levels)
  at <- if (anyDuplicated(low)) match(v, levels) else match(lower_text(v), low)
  rows <- which(!is.na(v) & is.na(at))
  bad(rows, v[rows])
  levels[at]
}

#' The columns of one kind of sheet, with the extraction fields resolved.
#' `schema` is the gr_fields schema when one was given, for the type check.
#' @noRd
label_spec <- function(kind, fields, blind, need_fields = TRUE) {
  spec <- .gr_label_kinds[[kind]]
  spec$fields <- character(0)
  spec$schema <- NULL
  if (kind == "calibration" && !blind) spec$decisions <- c(spec$decisions, "correct")
  if (kind != "extraction") return(spec)
  if (!is.null(fields) && !is.character(fields) &&
      !inherits(fields, c("gr_fields", "gr_protocol"))) {
    gr_abort("`fields` must be field names, a gr_fields() schema or a gr_protocol().",
             class = "gr_bad_setting")
  }
  schema <- if (inherits(fields, "gr_protocol")) fields$fields
            else if (inherits(fields, "gr_fields")) fields else NULL
  nms <- if (is.character(fields)) unique(fields) else names(schema)
  if (need_fields && !length(nms)) {
    gr_abort("An extraction sheet needs `fields`: names, a gr_fields() schema or a gr_protocol().",
             class = "gr_bad_setting")
  }
  if (length(nms) && (anyNA(nms) || any(!nzchar(nms)))) {
    gr_abort("Every field needs a name.", class = "gr_bad_setting")
  }
  # The other kinds' decision columns too: a sheet read back without `fields`
  # takes every column that is not one of these as a field, so a field named
  # `answer` would be skipped there without a word.
  clash <- intersect(nms, c("item_id", "reviewer", spec$context, spec$note, .gr_label_design,
                            "answerable", "answer", "quote", "correct", "human_decision",
                            "human_note", "verdict", "preferred", "shown_first",
                            .gr_pairwise_cols, ".sheet", ".row"))
  # Nor does it take a `model_` column. A sheet already written with such a
  # field can still be read by naming it in `fields`.
  if (need_fields) clash <- union(clash, nms[startsWith(nms, "model_")])
  if (length(clash)) {
    gr_abort(sprintf("Field name(s) %s clash with the sheet's own columns.",
                     paste(sprintf("'%s'", clash), collapse = ", ")), class = "gr_bad_setting")
  }
  spec$fields <- nms
  spec$schema <- schema
  spec$decisions <- nms
  spec
}

#' The columns `cols` of a table as an open sheet names them, `model_<name>`:
#' the column behind each sheet name, by that name. Two columns that would
#' share a name are refused, since only one of them could be on the sheet and
#' nothing would say so; two that hold the same values lose nothing. `arg`
#' names the table in the message.
#' @noRd
label_model_names <- function(tab, cols, arg) {
  nms <- ifelse(startsWith(cols, "model_"), cols, paste0("model_", cols))
  for (k in which(duplicated(nms))) {
    first <- cols[match(nms[k], nms)]
    if (identical(as.character(tab[[first]]), as.character(tab[[cols[k]]]))) next
    gr_abort(sprintf(paste("With `blind = FALSE` the columns `%s` and `%s` of `%s` would both be",
                           "`%s` on the sheet, which can hold only one. Rename or drop one."),
                     first, cols[k], arg, nms[k]), class = "gr_bad_setting")
  }
  keep <- !duplicated(nms)
  stats::setNames(as.list(cols[keep]), nms[keep])
}

#' Reviewer ids checked for use in a file name: each one ASCII letters, digits,
#' `.`, `_` or `-`, starting with a letter or digit, and no two the same,
#' ignoring case (as Windows and macOS file names do). So no id can hold a
#' path separator, be empty or name another reviewer's file.
#' @noRd
label_reviewer_ids <- function(ids) {
  if (!length(ids) || anyNA(ids)) {
    gr_abort("`reviewers` must hold at least one id, with none missing.",
             class = "gr_bad_setting")
  }
  ids <- unname(ids)
  bad <- ids[!grepl("^[A-Za-z0-9][A-Za-z0-9._-]*$", ids)]
  if (length(bad)) {
    gr_abort(sprintf(paste("Reviewer id '%s' cannot be part of a file name. Use ASCII letters",
                           "(a to z, A to Z), digits, '.', '_' or '-', starting with a letter or",
                           "digit, and no spaces or path separators."), bad[1]),
             class = "gr_bad_setting")
  }
  twice <- anyDuplicated(tolower(ids))
  if (twice) {
    gr_abort(sprintf("Reviewer id '%s' appears more than once (ignoring case).", ids[twice]),
             class = "gr_bad_setting")
  }
  ids
}

#' The frame of each screening item as the key a blind gr_reference() sheet
#' carries: a key already is one, a plain "excluded", "kept" or "all" becomes
#' frame_key() over the rows of that frame, and a plain "stacked" row
#' becomes stacked_key() from its stratum and inclusion probability. NULL
#' when a row cannot be keyed; an empty `sampled_from` stays empty.
#' @noRd
label_frame_keys <- function(items) {
  raw <- as.character(items[["sampled_from"]])
  plain <- lower_text(trimws(raw))
  out <- rep(NA_character_, length(raw))
  int_col <- function(col, i) {
    v <- if (is.null(items[[col]])) NA else suppressWarnings(as.numeric(items[[col]][i]))
    if (is.na(v)) NA_integer_ else as.integer(round(v))
  }
  docs <- as.character(items[["document"]])
  for (i in seq_along(raw)) {
    if (is.na(raw[i]) || !nzchar(plain[i])) next
    if (!is.null(frame_unkey(raw[i]))) {
      out[i] <- raw[i]
    } else if (plain[i] == "stacked") {
      st <- if (is.null(items[["stratum"]])) NA else lower_text(trimws(items[["stratum"]][i]))
      p <- if (is.null(items[["inclusion_prob"]])) NA
           else suppressWarnings(as.numeric(items[["inclusion_prob"]][i]))
      size <- int_col("frame_n", i)
      scr <- int_col("screened_n", i)
      if (is.na(st) || !st %in% c("kept", "excluded") || is.na(p) || is.na(size) ||
          is.na(scr)) {
        return(NULL)
      }
      out[i] <- stacked_key(st, size, as.integer(round(p * size)), scr, docs[i])
    } else if (!plain[i] %in% c("excluded", "kept", "all")) {
      return(NULL)
    }
  }
  # One key per frame and size, salted with its own rows' documents as
  # gr_reference() salts it.
  todo <- which(is.na(out) & !is.na(raw) & nzchar(plain))
  if (length(todo)) {
    fn <- vapply(todo, function(i) int_col("frame_n", i), integer(1))
    sn <- vapply(todo, function(i) int_col("screened_n", i), integer(1))
    grp <- paste(plain[todo], fn, sn, sep = ":")
    for (g in unique(grp)) {
      at <- todo[grp == g]
      j <- which(grp == g)[1]
      out[at] <- frame_key(plain[todo[j]], fn[j], sn[j], docs[at])
    }
  }
  out
}

#' Whether a pairwise row shows candidate B first: a bit of the SHA-256
#' digest of the row's id and its two texts, so the order is fixed for the
#' row, needs no random state, and is about even over many rows.
#' @noRd
pair_swapped <- function(id, a, b) {
  h <- hr_hash(list("harnessr-pair-order", as.character(id), as.character(a), as.character(b)))
  strtoi(substr(h, 1L, 1L), 16L) %% 2L == 1L
}

#' The order key of a pairwise row: which candidate is shown first, and a
#' digest of the row's id, masked as frame_key() masks a frame. Both orders
#' give keys of one length.
#' @noRd
pair_key <- function(id, swapped) {
  tag <- substr(hr_hash(list("harnessr-pair-id", as.character(id))), 1L, 12L)
  payload <- as.integer(charToRaw(sprintf("pair:%s:%s", if (swapped) "ba" else "ab", tag)))
  nonce <- substr(hr_hash(list("harnessr-pair-key", as.character(id))), 1L, 8L)
  body <- bitwXor(payload, frame_pad(nonce, length(payload)))
  paste0("pk", nonce, paste(sprintf("%02x", body), collapse = ""))
}

#' Whether the key says the row was shown with B first: TRUE or FALSE, or NA
#' when it is not a pairwise key written for this id.
#' @noRd
pair_unkey <- function(key, id) {
  key <- lower_text(trimws(as_chr1(key, "")))
  if (is.na(id) || !grepl("^pk[0-9a-f]{8}([0-9a-f]{2})+$", key)) return(NA)
  hex <- substring(key, 11L)
  at <- seq(1L, nchar(hex) - 1L, by = 2L)
  body <- strtoi(substring(hex, at, at + 1L), 16L)
  plain <- bitwXor(body, frame_pad(substr(key, 3L, 10L), length(body)))
  if (any(plain < 32L | plain > 126L)) return(NA)
  m <- regmatches(rawToChar(as.raw(plain)),
                  regexec("^pair:(ab|ba):([0-9a-f]{12})$", rawToChar(as.raw(plain))))[[1]]
  if (!length(m)) return(NA)
  if (!identical(m[3], substr(hr_hash(list("harnessr-pair-id", as.character(id))), 1L, 12L))) {
    return(NA)
  }
  identical(m[2], "ba")
}

#' A model_score column read back as a number: yes/no words (TRUE and FALSE
#' as a CSV writes them) as 1 and 0, else the number; NULL when any filled
#' value is neither.
#' @noRd
label_score <- function(x) {
  v <- trimws(as.character(x))
  v[!is.na(v) & !nzchar(v)] <- NA_character_
  lw <- lower_text(v)
  if (all(is.na(lw) | lw %in% c(.gr_true_words, .gr_false_words))) {
    return(ifelse(is.na(lw), NA_real_, as.numeric(lw %in% .gr_true_words)))
  }
  num <- suppressWarnings(as.numeric(v))
  if (any(!is.na(v) & is.na(num))) return(NULL)
  num
}

#' The id of each item: its `item_id` column, else its `id` column, else
#' the kind and the row number. Checked for blanks and repeats.
#' @noRd
label_ids <- function(items, kind) {
  ids <- if (!is.null(items[["item_id"]])) items[["item_id"]]
         else if (!is.null(items[["id"]])) items[["id"]]
         else sprintf("%s-%s", kind, formatC(seq_len(nrow(items)),
                                             width = max(4L, nchar(nrow(items))), flag = "0"))
  ids <- trimws(label_column_text(ids))
  blank <- which(is.na(ids) | !nzchar(ids))
  if (length(blank)) gr_abort(sprintf("Item %d has no id.", blank[1]), class = "gr_bad_setting")
  if (anyDuplicated(ids)) {
    gr_abort(sprintf("Item id '%s' appears more than once.", ids[anyDuplicated(ids)]),
             class = "gr_bad_setting")
  }
  ids
}

#' A column as text, a number in full: as.character() writes 100000 as "1e+05".
#' @noRd
label_column_text <- function(v) {
  if (is.numeric(v) && !is.object(v)) label_text(v) else as.character(v)
}

#' A 64-bit integer vector, the class data.table, readr and database drivers
#' return, as ordinary numbers: integers when they fit, as read.csv() gives
#' them, else doubles, and text when one is past the 15 digits a double keeps.
#' Anything else is returned as it is. The class stores the bits of its numbers
#' in a double, so with 'bit64' not loaded as.character() and as.numeric() read
#' a tiny fraction, and `[` and `[[` drop the class. So a vector is read here
#' before any of these touch it.
#' @noRd
whole_numbers <- function(v) {
  if (!inherits(v, "integer64")) return(v)
  txt <- label_text(v)
  num <- as.numeric(txt)
  most <- max(0, abs(num), na.rm = TRUE)
  if (most >= 1e15) txt else if (most > .Machine$integer.max) num else as.integer(num)
}

#' A data frame with each 64-bit integer column as whole_numbers() gives it.
#' @noRd
whole_columns <- function(df) {
  for (i in which(vapply(df, inherits, logical(1), "integer64"))) df[[i]] <- whole_numbers(df[[i]])
  df
}

#' Every 64-bit integer vector in `v` as whole_numbers() gives it: `v` itself,
#' the columns of a data frame and the entries of a plain list. An object that
#' is neither is left as it is.
#' @noRd
whole_values <- function(v, depth = 0L) {
  if (inherits(v, "integer64")) return(whole_numbers(v))
  if (!is.list(v) || depth > 16L || (is.object(v) && !inherits(v, c("data.frame", "AsIs")))) return(v)
  parts <- unclass(v)
  hit <- FALSE
  for (i in which(vapply(parts, function(e) is.list(e) || inherits(e, "integer64"), NA))) {
    new <- whole_values(parts[[i]], depth + 1L)
    if (identical(new, parts[[i]])) next
    parts[[i]] <- new
    hit <- TRUE
  }
  if (!hit) return(v)
  oldClass(parts) <- oldClass(v)
  parts
}

#' An object a registered function built, with the 64-bit integers it holds as
#' ordinary numbers; anything else as whole_values() gives it.
#' @noRd
whole_object <- function(x) {
  if (!is.list(x)) return(whole_values(x))
  bare <- unclass(x)
  out <- whole_values(bare)
  if (identical(out, bare)) return(x)
  oldClass(out) <- oldClass(x)
  out
}

#' The first line of every export of this layer that takes data: the arguments
#' the caller gave, with their 64-bit integers as ordinary numbers, before `[`
#' or as.character() can read the bits of one as a tiny fraction. The core has
#' plain_args() for its own.
#' @noRd
whole_args <- function(env = parent.frame()) {
  for (k in setdiff(ls(env, all.names = TRUE, sorted = FALSE), "...")) {
    if (eval(call("missing", as.name(k)), env)) next
    old <- get(k, envir = env, inherits = FALSE)
    if (!is.list(old) && !inherits(old, "integer64")) next
    new <- whole_values(old)
    if (!identical(new, old)) assign(k, new, envir = env)
  }
  invisible(NULL)
}

#' Read the sheets as text, every column, and stack them, with the file and
#' spreadsheet row of each row in `.sheet` and `.row`. Sheets without a
#' `reviewer` column are numbered in the order given when there are several.
#' The `sources` attribute holds each file's path, the SHA-256 of its bytes
#' and the time it was read; a data frame has one row with `NA` path and hash.
#' @noRd
label_read_sheets <- function(path) {
  if (is.data.frame(path)) {
    d <- as.data.frame(lapply(whole_columns(path), function(v) {
      v <- if (is.factor(v)) as.character(v) else v
      if (is.logical(v)) ifelse(v, "yes", "no") else label_column_text(v)
    }), stringsAsFactors = FALSE, optional = TRUE)
    sheets <- list(d)
    names_of <- "the sheet"
    sources <- data.frame(path = NA_character_, sha256 = NA_character_,
                          stringsAsFactors = FALSE)
  } else {
    if (!is.character(path) || !length(path) || anyNA(path)) {
      gr_abort("`path` must be the sheet file(s) gr_label_sheet() wrote, or a data frame.",
               class = "gr_bad_setting")
    }
    gone <- path[!file.exists(path)]
    if (length(gone)) {
      gr_abort(sprintf("No sheet at '%s'.", gone[1]), class = "gr_bad_setting")
    }
    sheets <- lapply(path, function(p) {
      # Blank lines are kept so that row numbers match the spreadsheet's;
      # rows with every cell empty are dropped below, once numbered.
      read_reference_csv(p, na.strings = "", colClasses = "character", check.names = FALSE,
                         blank.lines.skip = FALSE)
    })
    names_of <- basename(path)
    # The bytes as they are on disk, before any reading, so the hash matches
    # what sha256sum or digest::digest(file = ) gives for the file.
    sources <- data.frame(path = path,
                          sha256 = vapply(path, function(p) {
                            digest::digest(p, algo = "sha256", file = TRUE)
                          }, character(1), USE.NAMES = FALSE),
                          stringsAsFactors = FALSE)
  }
  sources$read_utc <- rep(format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), nrow(sources))
  for (i in seq_along(sheets)) {
    s <- sheets[[i]]
    if (!ncol(s)) gr_abort(sprintf("'%s' is empty.", names_of[i]), class = "gr_bad_labels")
    filled <- vapply(s, function(v) any(!is.na(v) & nzchar(trimws(v))), NA)
    unnamed <- is.na(names(s)) | !nzchar(trimws(names(s)))
    if (any(unnamed & filled)) {
      gr_abort(sprintf("Column %d of '%s' holds text but has no name in the header row.",
                       which(unnamed & filled)[1], names_of[i]), class = "gr_bad_labels")
    }
    s <- s[!unnamed]
    if (!ncol(s)) gr_abort(sprintf("'%s' is empty.", names_of[i]), class = "gr_bad_labels")
    cells <- as.matrix(s)
    s$.row <- seq_len(nrow(s)) + 1L
    s <- s[rowSums(!is.na(cells) & nzchar(trimws(cells))) > 0L, , drop = FALSE]
    if (length(sheets) > 1L && is.null(s[["reviewer"]])) s$reviewer <- rep(as.character(i), nrow(s))
    s$.sheet <- rep(names_of[i], nrow(s))
    s$.source <- rep(i, nrow(s))
    sheets[[i]] <- s
  }
  all_cols <- unique(unlist(lapply(sheets, names)))
  sheets <- lapply(sheets, function(s) {
    for (col in setdiff(all_cols, names(s))) s[[col]] <- rep(NA_character_, nrow(s))
    s[, all_cols, drop = FALSE]
  })
  d <- do.call(rbind, sheets)
  rownames(d) <- NULL
  # Which file each row came from, by its row of `sources`. Kept as an
  # attribute, so the columns stay as they were.
  attr(d, "source_index") <- d$.source
  d$.source <- NULL
  attr(d, "sources") <- sources
  d
}

#' One key per row of read labels: reviewer and item id, which no two rows
#' share once gr_read_labels() has checked them.
#' @noRd
label_row_keys <- function(d) {
  rv <- if (is.null(d[["reviewer"]])) rep("", nrow(d)) else as.character(d[["reviewer"]])
  paste(rv, as.character(d[["item_id"]]), sep = "\u0001")
}

#' What a field's value must be, in words, for an error message.
#' @noRd
label_type_words <- function(field) {
  switch(field$type,
         integer = "a whole number or 'not reported'",
         number = "a number or 'not reported'",
         boolean = "yes, no or 'not reported'",
         enum = sprintf("one of %s, or 'not reported'",
                        paste(sprintf("'%s'", field$values), collapse = ", ")),
         "text or 'not reported'")
}

#' The instructions file for a sheet, as lines of text.
#' @noRd
label_instructions <- function(kind, spec, blind, reviewers, files, rubric = NULL,
                               reference = FALSE) {
  what <- switch(kind,
    qa = c("Each row is a question about one document. Read the document and fill in:",
           "  answerable  yes or no: does the document answer the question?",
           "  answer      the answer, in your own words (required when answerable is yes)",
           "  quote       the passage of the document that gives the answer"),
    screening = c("Each row is a record to judge against the review's eligibility criteria. Fill in:",
                  "  human_decision  include or exclude",
                  "  human_note      why, briefly, when the decision was not obvious"),
    extraction = c("Each row is one document. Fill in every field column; write 'not reported'",
                   "when the document does not report the field. The fields:",
                   label_field_lines(spec)),
    calibration = c("Each row is a question about one document. Some questions cannot be answered",
                    "from their document; that is on purpose. Fill in:",
                    "  answerable  yes or no: does the document answer the question?",
                    "  answer      the answer (required when answerable is yes)",
                    if ("correct" %in% spec$decisions)
                      "  correct     yes or no: is the model's answer, shown in the model_ columns, right?"),
    judge = if (is.null(rubric)) {
      c("Each row is a candidate text to judge. Fill in:",
        "  verdict  pass or fail, judged against the question or criterion given")
    } else {
      label_rubric_lines(rubric, reference)
    },
    pairwise = c("Each row shows two texts, text_1 and text_2, to compare against the question",
                 "or criterion given. Their order was drawn for each row; it says nothing about",
                 "where either text came from. Fill in:",
                 "  preferred  1 if text_1 is better, 2 if text_2 is better, tie if neither is",
                 "Do not edit order_key: it is how the sheet is read back."))
  c(sprintf("Labelling instructions: %s sheet", kind),
    "",
    what,
    "",
    sprintf("Use the `%s` column for anything worth recording about a row.", spec$note),
    "Leave a row's decisions empty only if you have not labelled it yet.",
    "Do not change, add or delete `item_id` values or rows.",
    if (blind) "The sheet is blind: it does not show what the model said. Do not look it up."
    else "The sheet shows the model's output in the model_ columns. Judge the item on its own merits.",
    if (reviewers > 1) c("",
      sprintf("There is one sheet per reviewer (%s). Fill only your own and do not", paste(basename(files), collapse = ", ")),
      "compare decisions until every sheet is done."),
    "",
    "Save the file as CSV UTF-8, keeping its name and columns.",
    "Read it back in R with gr_read_labels().")
}

#' The judge instructions under a rubric: the verdicts allowed, the
#' criterion, each level's anchor, the pass levels, the worked examples and
#' the rubric's id and hash. Text from the rubric keeps its line breaks,
#' indented under its heading. `reference` says whether the sheet has a
#' `reference` column; without one the instructions say the sheet lacks it.
#' @noRd
label_rubric_lines <- function(rubric, reference = FALSE) {
  indent <- function(x, by = "    ") paste0(by, gsub("
", paste0("
", by), x, fixed = TRUE))
  anchors <- rubric$anchors
  grades <- vapply(rubric$levels, function(l) {
    a <- if (length(anchors) && !is.na(anchors[l]) && nzchar(anchors[l])) anchors[[l]] else ""
    if (nzchar(a)) sprintf("  %s\n%s", l, indent(a)) else sprintf("  %s", l)
  }, character(1), USE.NAMES = FALSE)
  ex <- rubric$examples
  examples <- if (nrow(ex)) {
    c("", "Worked examples:",
      unlist(lapply(seq_len(nrow(ex)), function(i) {
        part <- function(name, v) if (nzchar(v)) c(sprintf("  %s:", name), indent(v))
        c(sprintf("Example %d, verdict %s", i, ex$grade[i]), part("input", ex$input[i]),
          part("output", ex$output[i]), part("why", ex$why[i]))
      })))
  }
  c(if (reference) {
      c("Each row is a candidate text to grade against the reference answer in its",
        "`reference` column, by the rubric below. Fill in:")
    } else {
      c("Each row is a candidate text to judge against the rubric below. The rubric grades",
        "against a reference answer, and this sheet has no `reference` column: ask for the",
        "references before you start. Fill in:")
    },
    sprintf("  verdict  one of: %s", paste(rubric$levels, collapse = ", ")),
    "",
    sprintf("Rubric%s, rubric_sha256 %s",
            if (is.null(rubric$id)) "" else sprintf(" '%s'%s", rubric$id,
              if (is.null(rubric$version)) "" else sprintf(" version %s", rubric$version)),
            rubric$rubric_sha256),
    "The rubric_id and rubric_sha256 columns say which rubric the sheet uses. Do not edit them.",
    "",
    "Criterion:", indent(rubric$criterion),
    "",
    "Verdicts:", grades,
    "",
    sprintf("Verdicts that count as a pass: %s", paste(rubric$pass_levels, collapse = ", ")),
    examples)
}

#' One line per extraction field: its name, type and description.
#' @noRd
label_field_lines <- function(spec) {
  vapply(spec$fields, function(f) {
    fd <- spec$schema[[f]]
    if (is.null(fd)) return(sprintf("  %s", f))
    type <- if (identical(fd$type, "enum")) paste(fd$values, collapse = " / ") else fd$type
    sprintf("  %s (%s): %s", f, type, fd$description)
  }, character(1), USE.NAMES = FALSE)
}
