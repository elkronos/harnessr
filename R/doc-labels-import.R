# doc-labels-import.R: human scores from a labelling tool's export.
#
# gr_read_label_studio() reads the JSON export of a Label Studio project and
# hands one row per annotation to hr_scores(), so every check of the long
# table applies. Only the documented fields of an annotation are read. A
# shape the reader does not know stops it with a classed error rather than
# being guessed at. Model predictions, drafts, reviews and the task's data are
# never read into the result: a prediction is a model's guess, not a person's
# score, and the task's data can hold the source document itself. An email
# that names a rater is replaced by its HMAC under `rater_key`, or the read
# stops; the email itself is kept nowhere.

#' Read human scores from a Label Studio JSON export
#'
#' `gr_read_label_studio()` reads the JSON export of a Label Studio project,
#' a list of tasks with their annotations, and returns the scores one control
#' tag gave as an [hr_scores()] table: one row per annotation, checked by
#' every rule of [hr_scores()].
#'
#' Each annotation becomes one row:
#'
#' - `item_id` is the task's `id`, as text.
#' - `rater_id` comes from `completed_by`. A user id, a whole number, is
#'   kept as text, such as `"10"`. A `completed_by` that is null is a
#'   problem, since the rater is not known. An object (`{"email": ...}`, the
#'   form Label Studio takes on import) or text holding an email address
#'   needs `rater_key`: the email, trimmed and in lower case, is replaced by
#'   its HMAC-SHA256 under the key. [hr_scores()] hashes a rater id as
#'   written and does not change its case, so scores you read from a CSV get
#'   the same ids under the same key only when the CSV holds the emails in
#'   lower case. Without a key the read stops with class `gr_rater_email`.
#' - `value` comes from the entries of `result` whose `from_name` is
#'   `from_name`. For a `choices` tag it is the one entry of
#'   `value$choices`; more than one choice, or none, is a problem. For a
#'   `rating` tag it is `value$rating`, as text (`"4"`). Any other tag type
#'   stops the read with class `gr_label_studio_tag`. An annotation with no
#'   entry for `from_name`, or with more than one, is a problem.
#' - `status` is `"cancelled"` when `was_cancelled` is true and
#'   `"submitted"` otherwise. Cancelled annotations are counted in the
#'   `dropped` attribute and not checked, unless `keep_cancelled = TRUE`.
#'   A skipped task is a cancelled annotation with no score: no result for
#'   `from_name`, or a `choices` result with no choice. It is dropped and
#'   counted as cancelled even with `keep_cancelled = TRUE`.
#' - `completed_utc` is `completed_at`, or `updated_at` when `completed_at`
#'   is missing or null. `started_utc` is `NA`: the export has no start time.
#' - `seconds` is `lead_time`.
#' - `row` is the annotation's place in the export, counting every
#'   annotation of every task in file order from 1. The problems of an error
#'   name rows the same way.
#' - `annotation_id` is the annotation's `id`, as text, `NA` when it has
#'   none.
#'
#' The reader never reads `predictions`, `drafts` or `reviews`, so a model's
#' guess never becomes a human score, and the task's `data` is not kept.
#' `source` is `path`, and `source_sha256` is the SHA-256 of the file's
#' bytes. All other attributes are those of [hr_scores()]; the table also
#' carries `from_name`.
#'
#' The fields read were checked against Label Studio's description of its
#' export, "Label Studio JSON format of annotated tasks" (the
#' `task_format.md` page of its documentation, as of December 2026): task
#' `id` and `annotations`; per annotation `id`, `completed_by`,
#' `completed_at`, `updated_at`, `lead_time`, `was_cancelled` and `result`;
#' per result `from_name`, `type` and `value`. That page lists
#' `completed_at` but its example leaves it out, so `updated_at` stands in.
#'
#' @param path The JSON file Label Studio exported: an array of tasks, as
#'   UTF-8 text.
#' @param from_name The name of the control tag whose results are the
#'   scores, the `name` of a `<Choices>` or `<Rating>` tag in the labelling
#'   configuration.
#' @param rubric `NULL`, or an [hr_rubric()]. Each value must be one of its
#'   levels, as with `hr_scores(scale = rubric)`, and `rubric_sha256` is
#'   recorded. With `NULL` any value is accepted, as text.
#' @param rater_key `NULL`, or a key (one string or a raw vector) under which
#'   rater ids and emails are replaced by their HMAC-SHA256. Required when
#'   any rater is named by email.
#' @param keep_cancelled `FALSE` (the default) drops cancelled annotations
#'   and counts them; `TRUE` keeps them as scores with status
#'   `"cancelled"`. A cancelled annotation with no score for `from_name`, a
#'   skipped task, is dropped and counted either way.
#' @return An `hr_scores` table, as [hr_scores()] returns, with the extra
#'   column `annotation_id` and the attribute `from_name`.
#' @section Errors:
#' These stop the read, and none of them shows an email:
#' - class `gr_bad_setting`: an argument of the wrong form, a file that does
#'   not exist, or a `from_name` that no result in the export has (the
#'   message lists the names it found);
#' - class `gr_label_studio_shape`: a file that is not UTF-8 JSON, or a
#'   field whose shape the reader does not know, such as a single task in
#'   place of a list, an `id` missing from a task, or a `completed_by` that is
#'   text but not an email;
#' - class `gr_label_studio_tag`: a result for `from_name` whose `type` is
#'   not `choices` or `rating`;
#' - class `gr_rater_email`: a rater named by email without `rater_key`;
#' - class `hr_bad_scores`: annotations that break a rule above or a rule of
#'   [hr_scores()]. Its `problems` table lists each, with `row` as above.
#' @seealso [hr_scores()], [hr_rubric()], [gr_read_labels()],
#'   `vignette("judges")`, section "Label Studio exports"
#' @family judges
#' @export
#' @examples
#' path <- tempfile(fileext = ".json")
#' writeLines('[
#'   {"id": 1, "data": {"text": "Revenue came to 45.2 million."},
#'    "annotations": [
#'      {"id": 11, "completed_by": 10, "was_cancelled": false, "lead_time": 6.5,
#'       "completed_at": "2026-12-01T10:00:00Z",
#'       "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
#'                   "value": {"choices": ["pass"]}}]},
#'      {"id": 12, "completed_by": 11, "was_cancelled": true, "lead_time": 2,
#'       "updated_at": "2026-12-01T10:05:00Z", "result": []}],
#'    "predictions": [
#'      {"result": [{"from_name": "grade", "to_name": "text", "type": "choices",
#'                   "value": {"choices": ["fail"]}}]}]}
#' ]', path)
#' s <- gr_read_label_studio(path, from_name = "grade")
#' s
#' attr(s, "dropped")
#'
#' # Raters named by email need a key; the email is replaced by its HMAC.
#' txt <- sub('"completed_by": 10', '"completed_by": {"email": "ana@example.org"}',
#'            readLines(path), fixed = TRUE)
#' writeLines(txt, path)
#' e <- tryCatch(gr_read_label_studio(path, "grade"),
#'               gr_rater_email = function(e) conditionMessage(e))
#' e
#' gr_read_label_studio(path, "grade", rater_key = "a key kept elsewhere")$rater_id
#' unlink(path)
gr_read_label_studio <- function(path, from_name, rubric = NULL, rater_key = NULL,
                                 keep_cancelled = FALSE) {
  whole_args()
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    ls_abort("`path` must be one file path.", "gr_bad_setting")
  }
  if (!is.character(from_name) || length(from_name) != 1L || is.na(from_name) ||
      !nzchar(trimws(from_name))) {
    ls_abort("`from_name` must be the name of one control tag, such as \"grade\".",
             "gr_bad_setting")
  }
  if (!is.null(rubric) && !inherits(rubric, "hr_rubric")) {
    ls_abort("`rubric` must come from hr_rubric() or hr_rubric_read(), or be NULL.",
             "gr_bad_setting")
  }
  if (!is.logical(keep_cancelled) || length(keep_cancelled) != 1L || is.na(keep_cancelled)) {
    ls_abort("`keep_cancelled` must be TRUE or FALSE.", "gr_bad_setting")
  }
  key <- ls_key(rater_key)
  if (!file.exists(path) || dir.exists(path)) {
    ls_abort(sprintf("There is no file at '%s'.", path), "gr_bad_setting")
  }

  bytes <- readBin(path, "raw", n = max(file.size(path), 0))
  sha <- digest::digest(bytes, algo = "sha256", serialize = FALSE)
  body <- if (length(bytes) >= 3L && identical(bytes[1:3], as.raw(c(0xEF, 0xBB, 0xBF)))) {
    bytes[-(1:3)]
  } else {
    bytes
  }
  if (any(body == as.raw(0L)) || !validUTF8(rawToChar(body))) {
    ls_shape("The file is not UTF-8 text.")
  }
  txt <- rawToChar(body)
  Encoding(txt) <- "UTF-8"
  if (!nzchar(trimws(txt))) ls_shape("The file is empty.")
  # parse_json() reads the text it is given; fromJSON() would take a short
  # string as a file name or a web address. The parser's own message can
  # quote the file, an email included, so it is not passed on. A whole number
  # above 2^53 is kept as text: as a double, two different ids become one.
  tasks <- tryCatch(jsonlite::parse_json(txt, simplifyVector = FALSE, bigint_as_char = TRUE),
                    error = function(e) NULL)
  if (is.null(tasks)) ls_shape("The file is not JSON. Export the project as JSON.")
  if (!is.list(tasks) || !is.null(names(tasks))) {
    ls_shape(paste("The file is not a list of tasks. Label Studio's JSON export is an",
                   "array of tasks, each with its `annotations`."))
  }

  rows <- list()
  emails <- character(0)
  names_seen <- character(0)
  n <- 0L
  for (i in seq_along(tasks)) {
    task <- tasks[[i]]
    if (!ls_object(task)) ls_shape(sprintf("Task %d is not a JSON object.", i))
    task_id <- ls_scalar_id(task[["id"]])
    if (is.na(task_id)) {
      ls_shape(sprintf("Task %d has no `id`, a whole number or text.", i))
    }
    anns <- task[["annotations"]]
    if (is.null(anns)) {
      ls_shape(sprintf("Task %s needs an annotations array. Use a full JSON export, not JSON-MIN.", task_id))
    }
    if (!is.list(anns) || !is.null(names(anns))) {
      ls_shape(sprintf("The `annotations` of task %s are not a list.", task_id))
    }
    for (a in anns) {
      n <- n + 1L
      where <- sprintf("Annotation %d (task %s)", n, task_id)
      if (!ls_object(a)) ls_shape(sprintf("%s is not a JSON object.", where))
      rater <- ls_rater(a[["completed_by"]], where)
      if (identical(rater$kind, "email")) {
        emails <- c(emails, sprintf("annotation %d (task %s)", n, task_id))
      }
      cancelled <- a[["was_cancelled"]]
      if (is.null(cancelled)) cancelled <- FALSE
      if (!is.logical(cancelled) || length(cancelled) != 1L || is.na(cancelled)) {
        ls_shape(sprintf("%s has a `was_cancelled` that is not true or false.", where))
      }
      lead <- a[["lead_time"]]
      if (is.null(lead)) {
        lead <- NA_real_
      } else if (!is.numeric(lead) || length(lead) != 1L) {
        ls_shape(sprintf("%s has a `lead_time` that is not a number of seconds.", where))
      }
      done <- NA_character_
      for (f in c("completed_at", "updated_at")) {
        v <- a[[f]]
        if (is.null(v)) next
        if (!is.character(v) || length(v) != 1L) {
          ls_shape(sprintf("%s has a `%s` that is not a time written as text.", where, f))
        }
        if (is.na(done)) done <- v
      }
      result <- a[["result"]]
      if (is.null(result)) result <- list()
      if (!is.list(result) || !is.null(names(result))) {
        ls_shape(sprintf("%s has a `result` that is not a list.", where))
      }
      mine <- list()
      for (r in result) {
        if (!ls_object(r) || !is.character(r[["from_name"]]) || length(r[["from_name"]]) != 1L) {
          ls_shape(sprintf("%s has a result without a `from_name`.", where))
        }
        names_seen <- c(names_seen, r[["from_name"]])
        if (identical(r[["from_name"]], from_name)) mine <- c(mine, list(r))
      }
      got <- ls_value(mine, from_name, where)
      ann_id <- ls_scalar_id(a[["id"]])
      rows[[n]] <- list(task = task_id, rater = rater$id, value = got$value,
                        cancelled = cancelled, completed = done, lead = as.numeric(lead),
                        annotation_id = ann_id, problem = got$problem, empty = got$empty,
                        rater_null = identical(rater$kind, "null"))
    }
  }

  if (length(emails) && is.null(key)) {
    ls_abort(sprintf(paste("%d annotation%s name%s the rater by email in `completed_by`;",
                           "the first is %s. An email is personal data, so pass",
                           "`rater_key` and the email is replaced by its HMAC-SHA256."),
                     length(emails), if (length(emails) == 1L) "" else "s",
                     if (length(emails) == 1L) "s" else "", emails[1]),
             "gr_rater_email")
  }
  names_seen <- unique(names_seen)
  if (length(names_seen) && !from_name %in% names_seen) {
    ls_abort(sprintf("No result in the export has `from_name` \"%s\". The names found are %s.",
                     from_name, paste0("\"", utils::head(names_seen, 10L), "\"", collapse = ", ")),
             "gr_bad_setting")
  }

  pick <- function(f, empty) if (n) vapply(rows, function(r) r[[f]], empty) else empty[0]
  d <- data.frame(task = pick("task", character(1)),
                  completed_by = pick("rater", character(1)),
                  value = pick("value", character(1)),
                  was_cancelled = ifelse(pick("cancelled", logical(1)), "cancelled", "submitted"),
                  completed_at = pick("completed", character(1)),
                  lead_time = pick("lead", numeric(1)),
                  annotation_id = pick("annotation_id", character(1)),
                  stringsAsFactors = FALSE)
  # A skipped task is a cancelled annotation with no score in it. It is
  # dropped and counted as cancelled even when cancelled annotations are kept.
  skipped <- d$was_cancelled == "cancelled" & pick("empty", logical(1))
  counted <- (keep_cancelled | d$was_cancelled != "cancelled") & !skipped
  problem <- pick("problem", character(1))
  problem[pick("rater_null", logical(1))] <- "`completed_by` is null, so the rater is not known."
  problem[!counted] <- NA_character_
  ok <- is.na(problem) & !(keep_cancelled & skipped)
  keep_status <- if (keep_cancelled) c("submitted", "cancelled") else "submitted"
  idx <- which(ok)

  res <- tryCatch(
    hr_scores(d[ok, , drop = FALSE], item = "task", rater = "completed_by", value = "value",
              scale = rubric, status = "was_cancelled", keep_status = keep_status,
              completed = "completed_at", seconds = "lead_time", source = path,
              keep = "annotation_id", rater_key = rater_key),
    hr_bad_scores = function(e) e
  )

  mine <- which(!ok & !(keep_cancelled & skipped))
  p_own <- data.frame(row = mine, item = d$task[mine],
                      rater = ls_hmac(d$completed_by[mine], key),
                      value = d$value[mine], reason = problem[mine],
                      stringsAsFactors = FALSE)
  n_skipped <- if (keep_cancelled) sum(skipped) else 0L
  if (inherits(res, "hr_bad_scores")) {
    p <- res$problems
    p$row <- idx[p$row]
    # hr_scores() counts rows of the table it was given; the export counts
    # annotations, so the row a duplicate points back to is renumbered.
    for (j in grep("the first is at row [0-9]+", p$reason)) {
      first <- as.integer(sub(".*the first is at row ([0-9]+).*", "\\1", p$reason[j]))
      p$reason[j] <- sub("the first is at row [0-9]+",
                         sprintf("the first is annotation %d", idx[first]), p$reason[j])
    }
    # hr_scores() suggests `duplicates = "last"`, which this reader does not take.
    p$reason <- sub(" Keep one, or set duplicates = \"last\" with a `completed` column.",
                    " Keep one annotation per rater for each task.", p$reason, fixed = TRUE)
    ls_scores_abort(rbind(p, p_own), ls_add_skipped(res$dropped, n_skipped))
  }
  if (nrow(p_own)) {
    ls_scores_abort(p_own, ls_add_skipped(attr(res, "dropped", exact = TRUE), n_skipped))
  }

  res$row <- idx[res$row]
  attr(res, "dropped") <- ls_add_skipped(attr(res, "dropped", exact = TRUE), n_skipped)
  attr(res, "source_sha256") <- sha
  attr(res, "from_name") <- from_name
  res
}

#' Stop with a classed error. The call is left out, so a key passed as a
#' literal never rides in the condition.
#' @noRd
ls_abort <- function(msg, class) {
  stop(structure(class = unique(c(class, "gr_error", "error", "condition")),
                 list(message = msg, call = NULL)))
}

#' A shape of the export the reader does not know.
#' @noRd
ls_shape <- function(msg) {
  ls_abort(paste(msg, "gr_read_label_studio() reads the fields Label Studio documents for",
                 "its JSON export, and stops on anything else."),
           c("gr_label_studio_shape", "gr_label_studio"))
}

#' One error of class hr_bad_scores listing every problem, as hr_scores()
#' gives, with rows in export order.
#' @noRd
ls_scores_abort <- function(problems, dropped) {
  problems <- problems[order(problems$row, method = "radix"), , drop = FALSE]
  rownames(problems) <- NULL
  shown <- utils::head(problems, 8L)
  where <- ifelse(is.na(shown$row), "",
                  sprintf("annotation %d (task '%s', rater '%s'): ", shown$row,
                          ifelse(is.na(shown$item), "?", shown$item),
                          ifelse(is.na(shown$rater), "?", shown$rater)))
  more <- if (nrow(problems) > nrow(shown)) {
    sprintf("\n... and %d more.", nrow(problems) - nrow(shown))
  } else {
    ""
  }
  msg <- sprintf("%d problem%s in the Label Studio scores:\n%s%s", nrow(problems),
                 if (nrow(problems) == 1L) "" else "s",
                 paste(paste0(where, shown$reason), collapse = "\n"), more)
  stop(structure(class = c("hr_bad_scores", "gr_error", "error", "condition"),
                 list(message = msg, call = NULL, problems = problems, dropped = dropped)))
}

#' The `dropped` counts of hr_scores() with the skipped annotations that
#' `keep_cancelled = TRUE` left out added under "cancelled".
#' @noRd
ls_add_skipped <- function(dropped, n) {
  if (!n) return(dropped)
  dropped[["cancelled"]] <- sum(dropped[names(dropped) == "cancelled"]) + n
  dropped[order(names(dropped), method = "radix")]
}

#' A JSON object: a named list.
#' @noRd
ls_object <- function(x) is.list(x) && (length(x) == 0L || !is.null(names(x)))

#' An id as text: a whole number or a non-blank string; NA when missing.
#' Anything else is a shape the reader does not know.
#' @noRd
ls_scalar_id <- function(x) {
  if (is.null(x)) return(NA_character_)
  if (is.numeric(x) && length(x) == 1L && is.finite(x) && x == round(x)) {
    return(sprintf("%.0f", x))
  }
  if (is.character(x) && length(x) == 1L && nzchar(trimws(x))) return(trimws(x))
  ls_shape("An `id` is not a whole number or text.")
}

#' The rater of an annotation from `completed_by`: a user id, null, or an
#' email (an object with `email`, or text holding an address).
#' @noRd
ls_rater <- function(x, where) {
  email_re <- "[^@[:space:]]+@[^@[:space:]]+"
  if (is.null(x)) return(list(kind = "null", id = NA_character_))
  if (is.numeric(x) && length(x) == 1L && is.finite(x) && x == round(x)) {
    return(list(kind = "id", id = sprintf("%.0f", x)))
  }
  # A whole number above 2^53, which comes as text; see the parse_json() call.
  if (is.character(x) && length(x) == 1L && grepl("^-?[0-9]{16,}$", x)) {
    return(list(kind = "id", id = x))
  }
  if (is.character(x) && length(x) == 1L && grepl(email_re, x)) {
    return(list(kind = "email", id = tolower(trimws(x))))
  }
  if (ls_object(x) && length(x)) {
    e <- x[["email"]]
    if (is.character(e) && length(e) == 1L && grepl(email_re, e)) {
      return(list(kind = "email", id = tolower(trimws(e))))
    }
    ls_shape(sprintf("%s has a `completed_by` object without an `email` address.", where))
  }
  ls_shape(sprintf(paste("%s has a `completed_by` that is not a user id (a whole number),",
                         "null or an email."), where))
}

#' The score in an annotation's results for one control tag, or the reason
#' there is none.
#' @noRd
ls_value <- function(mine, from_name, where) {
  none <- function(reason, empty = FALSE) {
    list(value = NA_character_, problem = reason, empty = empty)
  }
  if (!length(mine)) {
    return(none(sprintf("There is no result for `from_name` \"%s\".", from_name), TRUE))
  }
  types <- vapply(mine, function(r) {
    t <- r[["type"]]
    if (!is.character(t) || length(t) != 1L) {
      ls_shape(sprintf("%s has a result for \"%s\" without a `type`.", where, from_name))
    }
    t
  }, character(1))
  odd <- setdiff(types, c("choices", "rating"))
  if (length(odd)) {
    ls_abort(sprintf(paste("The results for `from_name` \"%s\" are of type \"%s\".",
                           "gr_read_label_studio() reads a `choices` or a `rating` tag, one",
                           "score per annotation."), from_name, odd[1]),
             c("gr_label_studio_tag", "gr_label_studio"))
  }
  if (length(mine) > 1L) {
    return(none(sprintf("There are %d results for `from_name` \"%s\"; a score is one.",
                        length(mine), from_name)))
  }
  r <- mine[[1]]
  v <- r[["value"]]
  if (!ls_object(v)) ls_shape(sprintf("%s has a result whose `value` is not an object.", where))
  if (types == "choices") {
    ch <- v[["choices"]]
    if (!is.list(ch) || !is.null(names(ch)) ||
        !all(vapply(ch, function(x) is.character(x) && length(x) == 1L, logical(1)))) {
      ls_shape(sprintf("%s has a `choices` result whose `value$choices` is not a list of text.",
                       where))
    }
    ch <- unlist(ch, use.names = FALSE)
    if (!length(ch)) return(none("No choice is made.", TRUE))
    if (length(ch) > 1L) {
      return(list(value = paste(ch, collapse = ", "),
                  problem = sprintf("%d choices are made; a score is one choice.", length(ch)),
                  empty = FALSE))
    }
    return(list(value = ch, problem = NA_character_, empty = FALSE))
  }
  rt <- v[["rating"]]
  if (!is.numeric(rt) || length(rt) != 1L || !is.finite(rt)) {
    ls_shape(sprintf("%s has a `rating` result whose `value$rating` is not a number.", where))
  }
  list(value = if (rt == round(rt)) sprintf("%.0f", rt) else as.character(rt),
       problem = NA_character_, empty = FALSE)
}

#' The rater key: NULL, one non-blank string, or a non-empty raw vector, as
#' hr_scores() takes it.
#' @noRd
ls_key <- function(key) {
  if (is.null(key)) return(NULL)
  if (is.raw(key) && length(key)) return(key)
  if (is.character(key) && length(key) == 1L && !is.na(key) && nzchar(key)) {
    return(charToRaw(enc2utf8(mark_utf8(key))))
  }
  ls_abort("`rater_key` must be one non-blank string or a raw vector, or NULL.", "gr_bad_setting")
}

#' Rater ids for the problems table: replaced by their HMAC-SHA256 under the
#' key, as hr_scores() replaces them, when there is a key.
#' @noRd
ls_hmac <- function(ids, key) {
  if (is.null(key)) return(ids)
  vapply(ids, function(id) {
    if (is.na(id)) return(NA_character_)
    digest::hmac(key, charToRaw(enc2utf8(mark_utf8(id))), algo = "sha256", serialize = FALSE)
  }, character(1), USE.NAMES = FALSE)
}
