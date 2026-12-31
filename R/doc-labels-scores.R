# doc-labels-scores.R: labels read from sheets, as the core's long table of
# human scores.
#
# gr_read_labels() returns one row per sheet row, in the columns of its kind.
# hr_scores() keeps human scores as one row per item and rater, checked
# against a scale, with a hash of where they came from. This turns the first
# into the second, so labels collected on sheets meet the same checks as
# scores from anywhere else and keep the hash of the files they came from.

#' The decision column each kind of sheet gives as the score by default.
#' @noRd
.gr_labels_score_column <- c(qa = "answerable", screening = "human_decision",
                             calibration = "answerable", judge = "verdict",
                             pairwise = "preferred")

#' Turn labels read from sheets into human scores
#'
#' `gr_labels_scores()` turns what [gr_read_labels()] returns into an
#' [hr_scores()] table: one row per item and reviewer, with `item_id` from
#' the sheet, `rater_id` from its `reviewer` column and `value` from one
#' decision column. Every value passes [hr_scores()]'s checks, as scores
#' from a CSV file or a data frame do.
#'
#' @section Which column is the score:
#' By default, the first decision column of the sheet's kind: `answerable`
#' for `"qa"` and `"calibration"`, `human_decision` for `"screening"`,
#' `verdict` for `"judge"` and `preferred` for `"pairwise"`. An extraction
#' sheet has one column per field, so name the field in `decision`, unless
#' the sheet has only one. Any other column of `labels`, such as
#' `"correct"` on a calibration sheet, can be named too.
#'
#' Yes-or-no columns (`answerable`, `correct`) become `"yes"` and `"no"`.
#' The scale is set from the column: a judge sheet read with `rubric` has
#' the rubric as its scale, so the scores carry its `rubric_sha256`; read
#' with `levels`, those levels; otherwise `"pass"` and `"fail"`.
#' `human_decision` has `"include"` and `"exclude"`, `preferred` has `"A"`,
#' `"B"` and `"tie"`, and a yes-or-no column `"yes"` and `"no"`. Other
#' columns, such as extraction fields, have no scale and take any text.
#'
#' Rows not yet labelled, with the column empty, are left out and counted
#' in the `dropped` attribute under `"not labelled"`; the others have the
#' status `"labelled"`. A sheet read without a `reviewer` column, one sheet
#' for one person, gives every score the rater id `"1"`.
#'
#' @section Where the scores came from:
#' `source_sha256` is built from the `sources` attribute [gr_read_labels()]
#' sets. Read from one file, it is that file's SHA-256, the same value
#' [hr_scores_read()] gives for a file. Read from several, it is the SHA-256
#' of the text made of each file's SHA-256 in lower-case hex, sorted, each
#' followed by a line feed (`"\n"`), so the order the files were read in
#' does not change it. Labels read from a data frame have no file; then
#' `source_sha256` is the one [hr_scores()] computes over the columns it
#' was given. `source` names the kind of sheet and the files.
#'
#' Only the files that rows of `labels` came from count. Subset the labels,
#' say to one reviewer with `labels[labels$reviewer == "r01", ]`, and the
#' scores name and hash that reviewer's file alone, as if it had been read
#' by itself. A subset that keeps rows from every file still names them
#' all, and each file's hash covers the whole file, as [hr_scores_read()]
#' hashes a file whatever rows it keeps. Rows that cannot be matched to a
#' file, such as rows added to `labels` by hand, leave every file in.
#'
#' Rater ids are personal data. Write sheets with pseudonymous reviewer ids,
#' such as `gr_label_sheet(reviewers = c("r01", "r02"))`, or replace the ids
#' with [hr_scores()]'s `rater_key` on a table you build yourself.
#'
#' @param labels A data frame returned by [gr_read_labels()], with its
#'   `label_kind` and `sources` attributes.
#' @param decision `NULL` for the kind's default, or the name of the column
#'   of `labels` that holds the score; see "Which column is the score".
#' @return An `hr_scores` table, as [hr_scores()] returns, with `status`
#'   `"labelled"` on every row and `source_sha256` as described in "Where
#'   the scores came from".
#' @section Errors:
#' `labels` that did not come from [gr_read_labels()], and a `decision`
#' that is not one column of `labels`, are refused with class
#' `gr_bad_setting`. A value off the scale is refused by [hr_scores()] with
#' class `hr_bad_scores`.
#' @seealso [gr_read_labels()], [gr_label_sheet()], [hr_scores()],
#'   `vignette("judges")`, section "Scores from label sheets"
#' @family reference sets
#' @export
#' @examples
#' r <- hr_rubric("Does the summary keep the source's main finding?",
#'                levels = c("kept", "blurred", "lost"), pass_levels = "kept",
#'                id = "finding-kept")
#' items <- data.frame(item_id = c("s1", "s2", "s3"),
#'                     candidate = c("Revenue rose 4%.", "Revenue rose.", "Costs fell."))
#' path <- file.path(tempdir(), "graded.csv")
#' gr_label_sheet("judge", items, path = path, rubric = r,
#'                reviewers = c("r01", "r02"))
#'
#' # Two people fill in their sheets; here the filling is simulated.
#' files <- file.path(tempdir(), c("graded_r01.csv", "graded_r02.csv"))
#' fill <- function(file, verdicts) {
#'   s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
#'   s$verdict <- verdicts
#'   write.csv(s, file, row.names = FALSE, na = "")
#' }
#' fill(files[1], c("kept", "blurred", "lost"))
#' fill(files[2], c("kept", "kept", ""))
#'
#' labels <- gr_read_labels(files, "judge", rubric = r)
#' scores <- gr_labels_scores(labels)
#' scores
#' attr(scores, "rubric_sha256") == r$rubric_sha256
#' attr(scores, "dropped")
#' unlink(c(files, file.path(tempdir(), "graded_instructions.txt")))
gr_labels_scores <- function(labels, decision = NULL) {
  kind <- attr(labels, "label_kind", exact = TRUE)
  if (!is.data.frame(labels) || !is.character(kind) || length(kind) != 1L ||
      !kind %in% names(.gr_label_kinds) || is.null(labels[["item_id"]])) {
    gr_abort("`labels` must be a data frame gr_read_labels() returned, with its attributes.",
             class = "gr_bad_setting")
  }
  if (is.null(decision)) {
    if (kind == "extraction") {
      fields <- attr(labels, "fields", exact = TRUE)
      # Labels read by an earlier version do not say which columns are fields.
      fields <- if (is.character(fields)) intersect(fields, names(labels)) else {
        setdiff(names(labels), c("item_id", "reviewer", "document", "document_id",
                                 "title", "note", .gr_label_design,
                                 grep("^model_", names(labels), value = TRUE)))
      }
      if (length(fields) != 1L) {
        gr_abort(sprintf(paste("An extraction sheet has a column per field; name the one to",
                               "score in `decision`, such as decision = \"%s\"."),
                         if (length(fields)) fields[1] else "field"), class = "gr_bad_setting")
      }
      decision <- fields
    } else {
      decision <- .gr_labels_score_column[[kind]]
    }
  }
  if (!is.character(decision) || length(decision) != 1L || is.na(decision) ||
      !decision %in% names(labels) || decision %in% c("item_id", "reviewer")) {
    gr_abort("`decision` must name one decision column of `labels`.", class = "gr_bad_setting")
  }
  v <- labels[[decision]]
  scale <- NULL
  if (is.logical(v)) {
    v <- ifelse(v, "yes", "no")
    scale <- c("yes", "no")
  } else if (kind == "judge" && decision == "verdict") {
    scale <- attr(labels, "rubric", exact = TRUE) %||% attr(labels, "levels", exact = TRUE) %||%
      c("pass", "fail")
  } else if (decision == "human_decision") {
    scale <- c("include", "exclude")
  } else if (kind == "pairwise" && decision == "preferred") {
    scale <- c("A", "B", "tie")
  }
  v <- as.character(v)
  rater <- if (is.null(labels[["reviewer"]])) rep("1", nrow(labels))
           else as.character(labels[["reviewer"]])
  filled <- !is.na(v) & nzchar(trimws(v))
  data <- data.frame(item_id = as.character(labels[["item_id"]]), rater_id = rater, value = v,
                     status = ifelse(filled, "labelled", "not labelled"),
                     stringsAsFactors = FALSE)

  src <- attr(labels, "sources", exact = TRUE)
  files <- if (is.data.frame(src) && nrow(src) && !anyNA(src$sha256)) src else NULL
  if (!is.null(files) && nrow(files) > 1L && nrow(labels)) {
    # Rows subset out of the labels keep the whole `sources`; keep only the
    # files the rows still here came from.
    of <- attr(labels, "source_rows", exact = TRUE)
    at <- if (is.integer(of) && !is.null(names(of))) of[match(label_row_keys(labels), names(of))]
    if (length(at) && !anyNA(at) && all(at >= 1L & at <= nrow(files))) {
      files <- files[sort(unique(at)), , drop = FALSE]
    }
  }
  source <- sprintf("%s label sheet%s%s", kind,
                    if (!is.null(files) && nrow(files) > 1L) "s" else "",
                    if (is.null(files)) " (a data frame)"
                    else paste0(": ", paste(basename(files$path), collapse = ", ")))
  out <- hr_scores(data, scale = scale, status = "status", keep_status = "labelled",
                   source = source)
  if (!is.null(files)) {
    sha <- tolower(files$sha256)
    attr(out, "source_sha256") <- if (length(sha) == 1L) sha else {
      digest::digest(paste0(sort(sha, method = "radix"), "\n", collapse = ""),
                     algo = "sha256", serialize = FALSE)
    }
  }
  out
}
