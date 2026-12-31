# core-bench-scores.R: human scores as a long table, one row per item and
# rater, checked strictly against a scale.
#
# hr_scores() takes a data frame and hr_scores_read() a CSV file. Both collect
# every problem before refusing, so one error lists all of them. Rows whose
# status is not a kept one are counted and left out unchecked. Rater ids can
# be replaced by an HMAC-SHA256 under a key the object never holds. Columns
# not named in the arguments are dropped unless listed in `keep`, so free
# text a rater wrote does not travel with the scores by accident. The long
# table is the record; views such as an items by raters matrix are built
# from it.

#' The columns every `hr_scores` table has, in order.
#' @noRd
.hr_scores_columns <- c("item_id", "rater_id", "value", "status", "started_utc",
                        "completed_utc", "seconds", "row")

#' Human scores as a long table: one row per item and rater
#'
#' `hr_scores()` turns a table of human scores, one row for each item a rater
#' scored, into an `hr_scores` table with fixed column names, checked against
#' a scale. [hr_scores_read()] reads the same from a CSV file. This long table
#' is the record of what people said; matrices and consensus labels are
#' derived from it.
#'
#' `hr_scores()` collects every problem in the rows that count, then raises
#' one error of class `hr_bad_scores` that lists them all, each once. Its
#' `problems` field is a data frame with columns `row`, `item`, `rater`,
#' `value` and `reason`. A value outside the scale is an error and is never
#' changed to fit.
#'
#' - With a `status` column, only rows whose status is one of `keep_status`
#'   become scores. The match ignores case and outer spaces. Other rows,
#'   drafts and skips among them, are counted in the `dropped` attribute by
#'   status as written (`"(empty)"` for a blank one) and not checked. Without
#'   a `status` column every row is kept, and printing says so.
#' - In a kept row, the item, the rater and the value must be filled. Outer
#'   spaces are trimmed; case is kept, so `"Pass"` is not `"pass"`.
#' - `started` and `completed` must read as times: `2026-12-01T10:00:00Z`,
#'   with a space in place of `T`, without seconds, with fractions of a
#'   second, with an offset such as `+01:00` or as a date alone. A time
#'   without `Z` or an offset is read as UTC. A blank time is `NA`.
#' - `seconds` must be a number of zero or more.
#' - A rater may score an item once. With `duplicates = "error"` a second
#'   score for the same item and rater is an error. With
#'   `duplicates = "last"` the score with the latest `completed` time is kept
#'   and the others are dropped and counted. Row order is not a time, so this
#'   needs a `completed` column, and a repeated score whose time is blank, or
#'   equal to the latest, is an error.
#'
#' Rater ids are personal data. With `rater_key`, each id is replaced by the
#' HMAC-SHA256 of its UTF-8 bytes under the key, as 64 lowercase hex digits,
#' so the same rater keeps the same id across files scored with the same key.
#' The key and the original ids are kept nowhere in the result, and the
#' `problems` of an error show the replaced ids too. A plain hash of a name
#' would still identify the person, so there is no option without a key.
#' For the same reason, `source_sha256` of a data frame covers the rater
#' column as the replaced ids. For [hr_scores_read()] it is the hash of the
#' file's bytes, which hold the original ids: someone who can rebuild the
#' whole file, every row and column, can test a guessed id against it.
#'
#' Every column not named in `item`, `rater`, `value`, `status`, `started`,
#' `completed` or `seconds` is dropped unless it is listed in `keep`. Free
#' text, such as a rater's comment, stays out unless you list it in `keep`.
#'
#' @param data A data frame with one row per score.
#' @param item,rater,value The names of the columns that hold the item id,
#'   the rater id and the score.
#' @param scale The allowed values. An [hr_rubric()]: a value must be one of
#'   its levels, and `rubric_sha256` is recorded. A character vector of
#'   allowed values (whole numbers are taken as strings, so `1:5` allows
#'   `"1"` to `"5"`). `"numeric"`: a value must be a number and is stored as
#'   one; anything else, `"high"` or an empty cell, is an error. `NULL`
#'   accepts any value that is filled, as text, and records no scale.
#' @param status `NULL`, or the name of the column that holds each row's
#'   status.
#' @param keep_status The statuses whose rows become scores, matched without
#'   regard to case.
#' @param started,completed `NULL`, or the names of the columns that hold
#'   when the rater started and finished the item.
#' @param seconds `NULL`, or the name of the column that holds the time the
#'   rater spent, in seconds. A time difference (`difftime`) in another unit
#'   is turned into seconds.
#' @param source `NULL`, or one string saying where the scores came from,
#'   such as `"label-studio export 2026-12-01"`.
#' @param keep `NULL`, or the names of other columns to keep. They come after
#'   the fixed columns, as they were in `data`.
#' @param rater_key `NULL`, or a key (one string or a raw vector) under which
#'   rater ids are replaced by their HMAC-SHA256.
#' @param duplicates `"error"` (the default) or `"last"`, what to do with a
#'   second score from one rater for one item.
#' @return An object of class `hr_scores`, a data frame with columns
#'   `item_id`, `rater_id`, `value` (text, or a number with
#'   `scale = "numeric"`), `status` (as written; `NA` without a status
#'   column), `started_utc` and `completed_utc` (date-times in UTC, `NA` when
#'   not given), `seconds`, `row` (the row of `data` the score came from, or
#'   for [hr_scores_read()] the row of the file with the header as row 1) and
#'   any `keep` columns. Attributes:
#'
#'   - `scale`: the rubric, the allowed values, `"numeric"`, or `NULL`;
#'   - `rubric_sha256`: the rubric's hash, when `scale` is a rubric;
#'   - `source_sha256`: for `hr_scores()`, the SHA-256 of the canonical JSON
#'     of the columns it read (an object keyed by column name, each column an
#'     array of its values as given, factors as text, date-times as UTC
#'     text and an infinite number or `NaN` as the text R prints for it;
#'     with `rater_key`, the rater column as the replaced ids); for
#'     [hr_scores_read()], the SHA-256 of the file's bytes;
#'   - `source` (`NA` when not given) and `imported_utc` (when the table was
#'     made, UTC, as text);
#'   - `dropped`: rows left out, counted by status;
#'   - `duplicates_dropped`: repeated scores dropped by `duplicates = "last"`;
#'   - `status_column` and `keep_status`: the status column and the kept
#'     statuses, `NULL` without a status column;
#'   - `rater_hmac`: `TRUE` when rater ids were replaced.
#' @section Errors:
#' Scores that break a rule above are refused with class `hr_bad_scores`,
#' which also carries `dropped`. A column named in the arguments that `data`
#' lacks, or holds twice, is refused the same way, with `row` `NA`. An
#' argument of the wrong form, two of `item`, `rater`, `value`, `status`,
#' `started`, `completed` and `seconds` that name the same column, a `keep`
#' column that is also named in another argument or in the output, and
#' `duplicates = "last"` without `completed` are refused with class
#' `gr_bad_setting`.
#' @seealso [hr_scores_read()], [hr_rubric()], and the views built from the
#'   table: [hr_scores_coders()], [hr_scores_consensus()],
#'   [hr_scores_agreement()], [hr_scores_judge_labels()],
#'   `vignette("judges")`, section "Human scores"
#' @family judges
#' @export
#' @examples
#' raw <- data.frame(
#'   task = c("q1", "q1", "q2", "q2", "q3"),
#'   annotator = c("ana", "ben", "ana", "ben", "ana"),
#'   grade = c("pass", "fail", "pass", "pass", ""),
#'   state = c("submitted", "submitted", "submitted", "submitted", "draft"),
#'   comment = c("", "Too short.", "", "", "Not done yet.")
#' )
#' s <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
#'                scale = c("pass", "fail"), status = "state",
#'                source = "example sheet")
#' s
#' attr(s, "dropped")
#'
#' # A value off the scale is refused, with every problem listed.
#' raw$grade[2] <- "unsure"
#' e <- tryCatch(hr_scores(raw, item = "task", rater = "annotator", value = "grade",
#'                         scale = c("pass", "fail"), status = "state"),
#'               hr_bad_scores = function(e) e)
#' e$problems
#'
#' # Rater ids replaced under a key you keep elsewhere.
#' raw$grade[2] <- "fail"
#' keyed <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
#'                    status = "state", rater_key = "a key kept out of the data")
#' unique(keyed$rater_id)
hr_scores <- function(data, item = "item_id", rater = "rater_id", value = "value",
                      scale = NULL, status = NULL,
                      keep_status = c("submitted", "complete", "completed", "approved"),
                      started = NULL, completed = NULL, seconds = NULL, source = NULL,
                      keep = NULL, rater_key = NULL, duplicates = c("error", "last")) {
  # A kept column stays as it was in `data`, so its class is seen to column by column.
  plain_args(skip = "data")
  scores_make(data = data, item = item, rater = rater, value = value, scale = scale,
              status = status, keep_status = keep_status, started = started,
              completed = completed, seconds = seconds, source = source, keep = keep,
              rater_key = rater_key, duplicates = duplicates)
}

#' Read human scores from a CSV file
#'
#' `hr_scores_read()` reads a CSV file of human scores, one row per item and
#' rater, and passes it to [hr_scores()] with the arguments in `...`. The file
#' must be UTF-8 text, with or without a byte order mark, and with LF or CRLF
#' line ends. Every column is read as text, so ids such as `007` keep their
#' zeros, and an empty cell is a blank. A row whose cells are all empty or
#' hold only spaces is skipped, and so is a line of spaces. The cells are read
#' by [utils::read.csv()] as UTF-8 in every locale, a C locale among them.
#'
#' `source_sha256` is the SHA-256 of the file's bytes, so you can check later
#' that a table came from a given file. `row` is the row a spreadsheet shows,
#' with the header as row 1, and is what the `problems` of an error name.
#'
#' @param path The CSV file.
#' @param ... Arguments to [hr_scores()], by name: `item`, `rater`, `value`,
#'   `scale`, `status` and so on. `source` defaults to the file's name
#'   without its folder.
#' @return An `hr_scores` table, as [hr_scores()] returns.
#' @section Errors:
#' A file that does not exist is refused with class `gr_bad_setting`. These
#' are refused with class `hr_bad_scores`: a file that is empty or not UTF-8
#' text, a row with more or fewer cells than the header (each such row is
#' listed), a quote left open, a quote mark that neither opens nor closes a
#' cell (each such row is listed), and scores that break a rule of
#' [hr_scores()].
#' @seealso [hr_scores()],
#'   `vignette("judges")`, section "Human scores"
#' @family judges
#' @export
#' @examples
#' path <- tempfile(fileext = ".csv")
#' writeLines(c("item_id,rater_id,value,status,completed",
#'              "q1,r1,4,submitted,2026-12-01T10:00:00Z",
#'              "q1,r2,5,submitted,2026-12-01T10:02:00Z",
#'              "q2,r1,3,draft,",
#'              "q2,r2,4,submitted,2026-12-01T10:05:00Z"), path)
#' s <- hr_scores_read(path, scale = "numeric", status = "status",
#'                     completed = "completed")
#' s
#' attr(s, "source_sha256")
#' unlink(path)
hr_scores_read <- function(path, ...) {
  plain_args()
  dots <- plain_values(list(...))
  nms <- names(dots) %||% rep("", length(dots))
  if (length(dots) && !all(nzchar(nms))) {
    scores_setting("Name each argument after `path`, as in hr_scores_read(path, value = \"grade\").")
  }
  odd <- setdiff(nms, setdiff(names(formals(hr_scores)), "data"))
  if (length(odd)) {
    scores_setting(sprintf("hr_scores_read() passes to hr_scores(), which has no argument %s.",
                           paste0("`", odd, "`", collapse = ", ")))
  }
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    scores_setting("`path` must be one file path.")
  }
  if (!file.exists(path) || dir.exists(path)) {
    scores_setting(sprintf("There is no file at '%s'.", path))
  }
  bytes <- readBin(path, "raw", n = max(file.size(path), 0))
  sha <- sha256_hex(bytes)
  body <- if (length(bytes) >= 3L && identical(bytes[1:3], as.raw(c(0xEF, 0xBB, 0xBF)))) {
    bytes[-(1:3)]
  } else {
    bytes
  }
  if (any(body == as.raw(0L)) || !validUTF8(rawToChar(body))) {
    scores_file_refuse("The file is not UTF-8 text. Save it as CSV UTF-8 and read it again.")
  }
  if (!length(body) || !nzchar(trimws(rawToChar(body)))) {
    scores_file_refuse("The file is empty.")
  }
  # A quote left open makes read.csv() read to the end of the file as one
  # cell. In CSV every quote mark is one of a pair, so their count is even.
  if (sum(body == as.raw(0x22)) %% 2L) {
    scores_file_refuse("A quote mark is left open, so the cells after it cannot be told apart.")
  }
  # read.csv() takes a quote mark anywhere in a cell as the start of a
  # quoted part, so `x"y,z"` reads as the one cell `xy,z`. In CSV a quote
  # mark opens a cell, closes it, or sits doubled inside a quoted cell. Each
  # quoted cell that follows those rules becomes one letter; any quote mark
  # left is out of place. Quoted line ends are gone too, so each line left
  # is one row, with the header as row 1.
  unquoted <- gsub("(^|[,\n])\"[^\"]*+(?:\"\"[^\"]*+)*+\"(?=[,\r\n]|$)", "\\1Q",
                   rawToChar(body), perl = TRUE, useBytes = TRUE)
  lines <- strsplit(unquoted, "\n", fixed = TRUE)[[1]]
  stray <- which(grepl("\"", lines, fixed = TRUE))
  if (length(stray)) {
    p <- data.frame(row = stray, item = NA_character_, rater = NA_character_,
                    value = NA_character_,
                    reason = paste("A quote mark is inside a cell. Put the whole cell in quotes",
                                   "and write each quote mark in it twice."),
                    stringsAsFactors = FALSE)
    scores_abort(p, dropped = scores_counts(character(0)))
  }
  # read.csv() wraps a row with more cells than the first rows onto a new
  # row, and takes the first column as row names when the header is one
  # cell short. Both would shift scores silently, so every row must have as
  # many cells as the header. count.fields() gives NA on the first line of a
  # quoted cell that holds a line end, and the record's count on its last.
  # Both readers get the bytes without the mark, from a file of their own:
  # asked to convert the file, read.csv() turns it into the session's
  # encoding, and a C locale has no accented letters.
  text_path <- tempfile(fileext = ".csv")
  on.exit(unlink(text_path, expand = FALSE), add = TRUE)
  writeBin(body, text_path)
  counts <- scores_reading(utils::count.fields(text_path, sep = ",", quote = "\"",
                                               comment.char = "", blank.lines.skip = FALSE))
  counts <- counts[!is.na(counts)]
  # count.fields() counts a line of spaces as one cell, but it is an empty
  # row, and empty rows are skipped below.
  if (length(lines) == length(counts)) {
    counts[-1L][!nzchar(trimws(lines[-1L]))] <- 0L
  }
  wrong <- which(counts[-1L] != counts[1L] & counts[-1L] != 0L)
  if (length(wrong)) {
    p <- data.frame(row = wrong + 1L, item = NA_character_, rater = NA_character_,
                    value = NA_character_,
                    reason = sprintf("The row has %d cell%s; the header has %d.",
                                     counts[wrong + 1L],
                                     ifelse(counts[wrong + 1L] == 1L, "", "s"), counts[1L]),
                    stringsAsFactors = FALSE)
    scores_abort(p, dropped = scores_counts(character(0)))
  }
  d <- scores_reading(utils::read.csv(text_path, encoding = "UTF-8", colClasses = "character",
                                      na.strings = "", check.names = FALSE,
                                      blank.lines.skip = FALSE, strip.white = FALSE))
  names(d) <- mark_utf8(names(d))
  d[] <- lapply(d, mark_utf8)
  rows <- seq_len(nrow(d)) + 1L
  if (nrow(d) && ncol(d)) {
    cells <- as.matrix(d)
    filled <- rowSums(!is.na(cells) & nzchar(trimws(cells))) > 0L
    d <- d[filled, , drop = FALSE]
    rows <- rows[filled]
  }
  if (is.null(dots[["source"]])) dots[["source"]] <- basename(path)
  do.call(scores_make, c(list(data = d, rows = rows, source_sha256 = sha), dots))
}

#' What hr_scores() and hr_scores_read() share. `rows` numbers the rows of
#' `data` for the problems table; `source_sha256` is given by the file reader.
#' @noRd
scores_make <- function(data, item = "item_id", rater = "rater_id", value = "value",
                        scale = NULL, status = NULL,
                        keep_status = c("submitted", "complete", "completed", "approved"),
                        started = NULL, completed = NULL, seconds = NULL, source = NULL,
                        keep = NULL, rater_key = NULL, duplicates = c("error", "last"),
                        rows = NULL, source_sha256 = NULL) {
  if (identical(duplicates, c("error", "last"))) duplicates <- "error"
  if (!is.character(duplicates) || length(duplicates) != 1L || is.na(duplicates) ||
      !duplicates %in% c("error", "last")) {
    scores_setting("`duplicates` must be \"error\" or \"last\".")
  }
  if (!is.data.frame(data)) scores_setting("`data` must be a data frame, one row per score.")
  for (a in c("item", "rater", "value")) scores_column_arg(get(a), a)
  for (a in c("status", "started", "completed", "seconds")) {
    scores_column_arg(get(a), a, optional = TRUE)
  }
  if (!is.character(keep_status) || !length(keep_status) || anyNA(keep_status)) {
    scores_setting("`keep_status` must be the statuses to keep, as strings.")
  }
  if (!is.null(source) && (!is.character(source) || length(source) != 1L || is.na(source))) {
    scores_setting("`source` must be one string, or NULL.")
  }
  if (!is.null(keep) && (!is.character(keep) || anyNA(keep) || !all(nzchar(keep)) ||
                         anyDuplicated(keep))) {
    scores_setting("`keep` must be the names of columns to keep, each once.")
  }
  rater_key <- scores_key(rater_key)
  if (duplicates == "last" && is.null(completed)) {
    scores_setting(paste("`duplicates = \"last\"` needs `completed`, the column that says when",
                         "each score was given: row order is not a time."))
  }
  sc <- scores_scale(scale)

  named <- list(item = item, rater = rater, value = value, status = status, started = started,
                completed = completed, seconds = seconds)
  named <- named[!vapply(named, is.null, logical(1))]
  cols <- unlist(named)
  shared <- unique(cols[duplicated(cols)])
  if (length(shared)) {
    each <- vapply(shared, function(col) {
      args <- paste0("`", names(cols)[cols == col], "`")
      sprintf("%s and %s name the same column, `%s`.",
              paste(utils::head(args, -1L), collapse = ", "), utils::tail(args, 1L), col)
    }, character(1), USE.NAMES = FALSE)
    scores_setting(paste(c(each, "Each argument needs a column of its own."), collapse = " "))
  }
  clash <- intersect(keep, c(unlist(named), .hr_scores_columns))
  if (length(clash)) {
    scores_setting(sprintf(paste("`keep` names %s, which %s already read or written as a fixed",
                                 "column. Keep other columns only."),
                           paste0("`", clash, "`", collapse = ", "),
                           if (length(clash) == 1L) "is" else "are"))
  }
  used <- unique(c(unlist(named, use.names = FALSE), keep))
  n <- nrow(data)
  if (is.null(rows)) rows <- seq_len(n)
  rows <- as.integer(rows)

  # Columns first: without them no row can be read.
  have <- names(data) %||% character(0)
  gone <- setdiff(used, have)
  twice <- intersect(used, have[duplicated(have)])
  if (length(gone) || length(twice)) {
    reason <- c(sprintf("There is no column `%s`.", gone),
                sprintf("The column `%s` appears more than once.", twice))
    p <- data.frame(row = NA_integer_, item = NA_character_, rater = NA_character_,
                    value = NA_character_, reason = reason, stringsAsFactors = FALSE)
    scores_abort(p, dropped = scores_counts(character(0)))
  }

  item_v <- scores_ids(data[[item]])
  rater_v <- scores_ids(data[[rater]])
  item_big <- scores_id_too_large(data[[item]])
  rater_big <- scores_id_too_large(data[[rater]])
  if (!is.null(rater_key)) rater_v <- scores_hmac(rater_v, rater_key)

  if (is.null(source_sha256)) {
    hashed <- scores_hashed_columns(data, used)
    # An unkeyed hash over the original ids would let anyone holding the
    # table confirm a guessed id, so with a key the rater column is hashed
    # as the ids that replace it.
    if (!is.null(rater_key)) hashed[[rater]] <- I(rater_v)
    source_sha256 <- canonical_sha256(hashed)
  }
  value_raw <- data[[value]]
  value_v <- scores_cells(value_raw)

  if (!is.null(status)) {
    status_v <- scores_cells(data[[status]])
    kept <- !is.na(status_v) & fold_answer_case(status_v) %in% fold_answer_case(trimws(keep_status))
    dropped <- scores_counts(ifelse(is.na(status_v), "(empty)", status_v)[!kept])
  } else {
    status_v <- rep(NA_character_, n)
    kept <- rep(TRUE, n)
    dropped <- scores_counts(character(0))
  }
  p_row <- integer(0)
  p_item <- character(0)
  p_rater <- character(0)
  p_value <- character(0)
  p_reason <- character(0)
  flag <- function(i, reason) {
    if (!length(i)) return(invisible())
    p_row <<- c(p_row, rows[i])
    p_item <<- c(p_item, item_v[i])
    p_rater <<- c(p_rater, rater_v[i])
    p_value <<- c(p_value, value_v[i])
    p_reason <<- c(p_reason, rep_len(reason, length(i)))
  }
  k <- which(kept)
  flag(k[is.na(item_v[k])], sprintf("`%s` is empty.", item))
  flag(k[is.na(rater_v[k])], sprintf("`%s` is empty.", rater))
  flag(k[is.na(value_v[k])], sprintf("`%s` is empty.", value))
  # A number of 2^53 or more may already stand for several ids of the file.
  too_large <- paste("`%s` is a number too large to be kept exactly (2^53 or more).",
                     "Read the column as text.")
  flag(k[item_big[k]], sprintf(too_large, item))
  flag(k[rater_big[k]], sprintf(too_large, rater))

  filled <- k[!is.na(value_v[k])]
  out_value <- value_v
  if (sc$kind == "numeric") {
    num <- scores_numbers(value_raw)
    bad <- filled[is.na(num[filled])]
    flag(bad, sprintf("'%s' is not a number.", value_v[bad]))
    out_value <- num
  } else if (sc$kind %in% c("values", "rubric")) {
    bad <- filled[!value_v[filled] %in% sc$values]
    what <- if (sc$kind == "rubric") "a level of the rubric" else "on the scale"
    flag(bad, sprintf("'%s' is not %s (%s).", value_v[bad], what, scores_list(sc$values)))
  }

  times <- list()
  for (a in c("started", "completed")) {
    col <- named[[a]]
    if (is.null(col)) {
      times[[a]] <- scores_utc(rep(NA_real_, n))
      next
    }
    t <- scores_time(data[[col]])
    bad <- k[t$bad[k]]
    flag(bad, sprintf("`%s` '%s' is not a time; write it as 2026-12-01T10:00:00Z.", col,
                      scores_cells(data[[col]])[bad]))
    times[[a]] <- t$time
    times[[paste0(a, "_bad")]] <- t$bad
  }
  if (is.null(seconds)) {
    secs <- rep(NA_real_, n)
  } else {
    took <- data[[seconds]]
    # A time difference may hold minutes or hours, and says which.
    if (inherits(took, "difftime")) units(took) <- "secs"
    secs <- scores_numbers(took)
    txt <- scores_cells(took)
    bad <- k[!is.na(txt[k]) & (is.na(secs[k]) | secs[k] < 0)]
    flag(bad, sprintf("`%s` '%s' is not a number of seconds, zero or more.", seconds, txt[bad]))
  }

  # One score per item and rater.
  pair <- k[!is.na(item_v[k]) & !is.na(rater_v[k]) & !item_big[k] & !rater_big[k]]
  key <- paste(item_v[pair], rater_v[pair], sep = "\u0001")
  n_dup_dropped <- 0L
  if (duplicates == "error") {
    again <- which(duplicated(key))
    first <- pair[match(key[again], key)]
    flag(pair[again], sprintf(paste("item '%s' has a second score from this rater; the first is",
                                    "at row %d. Keep one, or set duplicates = \"last\" with a",
                                    "`completed` column."),
                              item_v[pair[again]], rows[first]))
  } else {
    lose <- integer(0)
    for (g in split(pair, factor(key, levels = unique(key)))) {
      if (length(g) < 2L) next
      tm <- as.numeric(times$completed[g])
      blank <- g[is.na(tm) & !times$completed_bad[g]]
      flag(blank, sprintf(paste("`%s` is empty, so the latest of the repeated scores for this",
                                "item and rater cannot be chosen."), completed))
      if (anyNA(tm)) next
      top <- g[tm == max(tm)]
      if (length(top) > 1L) {
        flag(top[-1L], sprintf(paste("`%s` is the same as at row %d, so the latest of the",
                                     "repeated scores for this item and rater cannot be chosen."),
                               completed, rows[top[1L]]))
        next
      }
      lose <- c(lose, setdiff(g, top))
    }
    n_dup_dropped <- length(lose)
    kept[lose] <- FALSE
  }

  if (length(p_row)) {
    p <- data.frame(row = p_row, item = p_item, rater = p_rater, value = p_value,
                    reason = p_reason, stringsAsFactors = FALSE)
    p <- p[order(p$row, method = "radix"), , drop = FALSE]
    rownames(p) <- NULL
    scores_abort(p, dropped = dropped)
  }

  k <- which(kept)
  out <- data.frame(item_id = item_v[k], rater_id = rater_v[k], value = out_value[k],
                    status = status_v[k], started_utc = times$started[k],
                    completed_utc = times$completed[k], seconds = secs[k], row = rows[k],
                    stringsAsFactors = FALSE)
  for (col in keep) {
    v <- data[[col]]
    # With 'bit64' not loaded, `[` drops the class and leaves the raw bits.
    out[[col]] <- if (inherits(v, "integer64")) structure(unclass(v)[k], class = "integer64") else v[k]
  }
  rownames(out) <- NULL
  attr(out, "scale") <- sc$scale
  if (sc$kind == "rubric") attr(out, "rubric_sha256") <- sc$scale$rubric_sha256
  attr(out, "source_sha256") <- source_sha256
  # Always set, so attr(x, "source") cannot match `source_sha256` by prefix.
  attr(out, "source") <- source %||% NA_character_
  attr(out, "imported_utc") <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  attr(out, "dropped") <- dropped
  attr(out, "duplicates_dropped") <- n_dup_dropped
  attr(out, "status_column") <- status
  attr(out, "keep_status") <- if (!is.null(status)) keep_status
  attr(out, "rater_hmac") <- !is.null(rater_key)
  class(out) <- c("hr_scores", "data.frame")
  out
}

#' @rdname hr_scores
#' @param x An `hr_scores` table.
#' @param n The number of rows to show.
#' @param ... Ignored.
#' @export
print.hr_scores <- function(x, n = 6L, ...) {
  show <- function(s) rubric_show(s)
  cat(sprintf("<hr_scores> %d score%s from %d rater%s on %d item%s\n", nrow(x),
              if (nrow(x) == 1L) "" else "s", length(unique(x$rater_id)),
              if (length(unique(x$rater_id)) == 1L) "" else "s", length(unique(x$item_id)),
              if (length(unique(x$item_id)) == 1L) "" else "s"))
  sc <- attr(x, "scale", exact = TRUE)
  scale_txt <- if (inherits(sc, "hr_rubric")) {
    paste0("rubric", if (!is.null(sc$id)) paste0(" ", show(sc$id)), ", rubric_sha256 ",
           substr(attr(x, "rubric_sha256", exact = TRUE) %||% sc$rubric_sha256, 1, 12))
  } else if (identical(sc, "numeric")) {
    "numeric"
  } else if (is.character(sc)) {
    paste("one of", scores_list(show(sc)))
  } else {
    "none given, any filled value"
  }
  cat(sprintf("  scale: %s\n", scale_txt))
  dropped <- attr(x, "dropped", exact = TRUE) %||% integer(0)
  drop_txt <- if (length(dropped)) {
    sprintf("dropped %d (%s)", sum(dropped),
            paste(sprintf("%s %d", show(names(dropped)), dropped), collapse = ", "))
  } else {
    "dropped none"
  }
  st <- attr(x, "status_column", exact = TRUE)
  if (is.null(st)) {
    cat("  status: no status column, so every row was kept\n")
  } else {
    cat(sprintf("  status: column `%s`, kept %s; %s\n", show(st),
                paste(show(attr(x, "keep_status", exact = TRUE)), collapse = ", "), drop_txt))
  }
  n_dup <- attr(x, "duplicates_dropped", exact = TRUE) %||% 0L
  if (n_dup) cat(sprintf("  repeated scores: %d dropped, the latest kept\n", n_dup))
  if (isTRUE(attr(x, "rater_hmac", exact = TRUE))) {
    cat("  rater ids: HMAC-SHA256 under a key not stored\n")
  }
  src <- attr(x, "source", exact = TRUE)
  cat(sprintf("  source: %s, source_sha256 %s\n",
              if (is.null(src) || is.na(src)) "not given" else paste0("\"", show(src), "\""),
              substr(attr(x, "source_sha256", exact = TRUE) %||% "", 1, 12)))
  if (nrow(x)) {
    plain <- x
    class(plain) <- "data.frame"
    shown <- utils::head(plain, n)
    print(shown, row.names = FALSE)
    if (nrow(x) > nrow(shown)) cat(sprintf("... and %d more row(s)\n", nrow(x) - nrow(shown)))
  }
  invisible(x)
}

#' Part of a scores table. `[` on a data frame drops its attributes when columns
#' are chosen, as subset() does, and agreement was then nominal whatever the
#' scale. Without the columns every view reads, it is a plain table.
#' @noRd
#' @export
`[.hr_scores` <- function(x, ...) {
  out <- NextMethod()
  if (!is.data.frame(out)) return(out)
  own <- attributes(x)
  own <- own[setdiff(names(own), c("names", "row.names", "class"))]
  whole <- all(c("item_id", "rater_id", "value") %in% names(out))
  for (a in names(own)) attr(out, a) <- if (whole) own[[a]]
  if (!whole) class(out) <- setdiff(class(out), "hr_scores")
  out
}

#' @noRd
scores_setting <- function(msg) {
  stop(structure(class = c("gr_bad_setting", "gr_error", "error", "condition"),
                 list(message = msg, call = NULL)))
}

#' Run a CSV reader with its warnings turned into a refusal, so a file it
#' reads only in part is refused. A last line without a line end is not a
#' problem.
#' @noRd
scores_reading <- function(expr) {
  withCallingHandlers(expr, warning = function(w) {
    msg <- conditionMessage(w)
    if (grepl("incomplete final line", msg, fixed = TRUE)) invokeRestart("muffleWarning")
    scores_file_refuse(sprintf("The file cannot be read as CSV: %s", msg))
  })
}

#' A file hr_scores_read() cannot read as a table.
#' @noRd
scores_file_refuse <- function(reason) {
  p <- data.frame(row = NA_integer_, item = NA_character_, rater = NA_character_,
                  value = NA_character_, reason = reason, stringsAsFactors = FALSE)
  scores_abort(p, dropped = scores_counts(character(0)))
}

#' One error for every problem found. The call is left out, so a key passed
#' as a literal never rides in the condition.
#' @noRd
scores_abort <- function(problems, dropped) {
  shown <- utils::head(problems, 8L)
  where <- ifelse(is.na(shown$row), "",
                  sprintf("row %d (item '%s', rater '%s'): ", shown$row,
                          ifelse(is.na(shown$item), "?", shown$item),
                          ifelse(is.na(shown$rater), "?", shown$rater)))
  lines <- paste0(where, shown$reason)
  more <- if (nrow(problems) > nrow(shown)) {
    sprintf("\n... and %d more.", nrow(problems) - nrow(shown))
  } else {
    ""
  }
  msg <- sprintf("%d problem%s in the scores:\n%s%s", nrow(problems),
                 if (nrow(problems) == 1L) "" else "s", paste(lines, collapse = "\n"), more)
  stop(structure(class = c("hr_bad_scores", "gr_error", "error", "condition"),
                 list(message = msg, call = NULL, problems = problems, dropped = dropped)))
}

#' A column-name argument: one non-blank string, or NULL when optional.
#' @noRd
scores_column_arg <- function(x, what, optional = FALSE) {
  if (is.null(x) && optional) return(invisible())
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
    scores_setting(sprintf("`%s` must be the name of one column%s.", what,
                           if (optional) ", or NULL" else ""))
  }
  invisible()
}

#' The HMAC key: NULL, one non-blank string, or a non-empty raw vector.
#' @noRd
scores_key <- function(key) {
  if (is.null(key)) return(NULL)
  if (is.raw(key) && length(key)) return(key)
  if (is.character(key) && length(key) == 1L && !is.na(key) && nzchar(key)) {
    return(utf8_raw(key))
  }
  scores_setting("`rater_key` must be one non-blank string or a raw vector, or NULL.")
}

#' HMAC-SHA256 of each id's UTF-8 bytes under the key; NA stays NA.
#' @noRd
scores_hmac <- function(ids, key) {
  out <- rep(NA_character_, length(ids))
  u <- unique(ids[!is.na(ids)])
  h <- vapply(u, function(id) {
    digest::hmac(key, utf8_raw(id), algo = "sha256", serialize = FALSE)
  }, character(1), USE.NAMES = FALSE)
  out[!is.na(ids)] <- h[match(ids[!is.na(ids)], u)]
  out
}

#' The scale: what it is and the values it allows.
#' @noRd
scores_scale <- function(scale) {
  if (is.null(scale)) return(list(kind = "none", scale = NULL, values = NULL))
  if (inherits(scale, "hr_rubric")) {
    r <- check_rubric(scale, "scale")
    return(list(kind = "rubric", scale = r, values = r$levels))
  }
  if (identical(scale, "numeric")) return(list(kind = "numeric", scale = "numeric", values = NULL))
  scale <- plain_int64(scale)
  if (is.numeric(scale)) {
    if (anyNA(scale) || any(!is.finite(scale)) || any(scale != round(scale))) {
      scores_setting("A numeric `scale` must hold whole numbers; use scale = \"numeric\" for any number.")
    }
    scale <- sprintf("%.0f", scale)
  }
  if (!is.character(scale) || !length(scale) || anyNA(scale)) {
    scores_setting(paste("`scale` must be an hr_rubric(), a character vector of allowed values,",
                         "\"numeric\", or NULL."))
  }
  scale <- trimws(unname(scale))
  if (!all(nzchar(scale))) scores_setting("`scale` must not hold a blank value.")
  if (anyDuplicated(scale)) {
    scores_setting(sprintf("`scale` holds \"%s\" twice.", scale[anyDuplicated(scale)]))
  }
  list(kind = "values", scale = scale, values = scale)
}

#' A column as trimmed text, with blanks as NA. Whole numbers have no decimal
#' point, factors give their labels and logicals TRUE or FALSE. A whole
#' number below 2^53 is written digit for digit. With `exact`, as for an id
#' column, any other number is written so that two different numbers never
#' share a text: as R prints it when that reads back as the same number, and
#' with 17 significant digits otherwise.
#' @noRd
scores_cells <- function(v, exact = FALSE) {
  v <- plain_int64(v)
  if (is.factor(v)) v <- as.character(v)
  if (inherits(v, "POSIXt")) v <- format(v, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  if (is.numeric(v)) {
    num <- as.numeric(v)
    whole <- is.finite(num) & num == round(num) & abs(num) < 2^53
    txt <- with_plain_numbers(as.character(num))
    txt[whole] <- sprintf("%.0f", num[whole])
    if (exact) {
      rest <- which(is.finite(num) & !whole)
      back <- suppressWarnings(as.numeric(txt[rest]))
      lost <- rest[is.na(back) | back != num[rest]]
      txt[lost] <- sprintf("%.17g", num[lost])
    }
    txt[is.na(num)] <- NA_character_
    v <- txt
  }
  v <- as.character(v)
  v <- mark_utf8(trimws(v))
  v[!is.na(v) & !nzchar(v)] <- NA_character_
  v
}

#' An id column as text: scores_cells() with every number kept apart.
#' @noRd
scores_ids <- function(v) scores_cells(v, exact = TRUE)

#' Which cells of an id column hold a number too large to be an id. From
#' 2^53 on a double cannot hold every whole number, so two ids that differ
#' in the file may already be one number here.
#' @noRd
scores_id_too_large <- function(v) {
  # A 64-bit integer holds every digit of the id.
  v <- plain_int64(v)
  if (!is.numeric(v) || is.factor(v) || inherits(v, c("POSIXt", "Date"))) {
    return(rep(FALSE, length(v)))
  }
  num <- as.numeric(v)
  is.finite(num) & abs(num) >= 2^53
}

#' Stop when an id given outside the scores table is too large a number.
#' @noRd
scores_ids_checked <- function(v, arg) {
  big <- scores_id_too_large(v)
  if (any(big)) {
    scores_setting(sprintf(paste("`%s` holds the item id %s, a number too large to be kept",
                                 "exactly (2^53 or more). Give the ids as text."),
                           arg, scores_ids(v)[which(big)[1L]]))
  }
  scores_ids(v)
}

#' A column as numbers: NA where a cell is blank or not a plain decimal
#' number. Hex, Inf and NaN are not numbers here.
#' @noRd
scores_numbers <- function(v) {
  v <- int64_numbers(v)
  if (is.numeric(v) && !is.factor(v)) {
    v <- as.numeric(v)
    v[!is.finite(v)] <- NA_real_
    return(v)
  }
  txt <- scores_cells(v)
  ok <- !is.na(txt) &
    grepl("^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$", txt)
  out <- rep(NA_real_, length(txt))
  out[ok] <- as.numeric(txt[ok])
  out[!is.finite(out)] <- NA_real_
  out
}

#' Date-times in UTC.
#' @noRd
scores_utc <- function(x) as.POSIXct(x, origin = "1970-01-01", tz = "UTC")

#' A column read as times in UTC, with `bad` marking filled cells that are
#' not a time.
#' @noRd
scores_time <- function(v) {
  if (inherits(v, "POSIXt")) {
    t <- scores_utc(as.numeric(as.POSIXct(v)))
    return(list(time = t, bad = rep(FALSE, length(t))))
  }
  txt <- scores_cells(v)
  out <- rep(NA_real_, length(txt))
  bad <- !is.na(txt)
  re <- paste0("^([0-9]{4})-([0-9]{2})-([0-9]{2})",
               "(?:[T ]([0-9]{2}):([0-9]{2})(?::([0-9]{2})([.][0-9]+)?)?)?",
               " ?(Z|[+-][0-9]{2}:?[0-9]{2})?$")
  for (i in which(!is.na(txt))) {
    m <- regmatches(txt[i], regexec(re, txt[i], perl = TRUE))[[1]]
    if (!length(m)) next
    p <- as.list(m[-1])
    num <- function(s, default = 0) if (nzchar(s)) as.numeric(s) else default
    y <- num(p[[1]])
    mo <- num(p[[2]])
    d <- num(p[[3]])
    h <- num(p[[4]])
    mi <- num(p[[5]])
    s <- num(p[[6]]) + num(p[[7]])
    if (mo < 1 || mo > 12 || d < 1 || h > 23 || mi > 59 || s >= 60) next
    day <- as.Date(sprintf("%04d-%02d-01", y, mo))
    month_len <- as.numeric(seq(day, by = "month", length.out = 2L)[2L] - day)
    if (d > month_len) next
    off <- 0
    z <- p[[8]]
    if (nzchar(z) && z != "Z") {
      digits <- gsub(":", "", substring(z, 2), fixed = TRUE)
      oh <- as.numeric(substr(digits, 1, 2))
      om <- as.numeric(substr(digits, 3, 4))
      if (oh > 14 || om > 59) next
      off <- (if (substr(z, 1, 1) == "-") -1 else 1) * (oh * 3600 + om * 60)
    }
    out[i] <- (as.numeric(day) + d - 1) * 86400 + h * 3600 + mi * 60 + s - off
    bad[i] <- FALSE
  }
  list(time = scores_utc(out), bad = bad)
}

#' The columns hr_scores() reads, as canonical JSON takes them: an object keyed
#' by column name, each column an array.
#' @noRd
scores_hashed_columns <- function(data, used) {
  cols <- lapply(used, function(nm) {
    v <- plain_int64(data[[nm]])
    if (is.factor(v)) v <- as.character(v)
    if (inherits(v, "POSIXt")) {
      v <- ifelse(is.na(v), NA_character_,
                  format(v, "%Y-%m-%dT%H:%M:%OS6Z", tz = "UTC"))
    }
    if (inherits(v, "Date")) v <- as.character(v)
    if (is.character(v)) v <- mark_utf8(enc2utf8(label_utf8(v)))
    v <- as.vector(unclass(v))
    if (is.numeric(v) && any(is.nan(v) | is.infinite(v))) {
      # Canonical JSON has no infinite number or NaN; such a cell is written
      # as the text R prints for it.
      odd <- is.nan(v) | is.infinite(v)
      v <- as.list(v)
      v[odd] <- lapply(v[odd], as.character)
      return(v)
    }
    I(v)
  })
  stats::setNames(cols, used)
}

#' Counts of values, sorted by value in C order, as a named integer vector.
#' @noRd
scores_counts <- function(x) {
  if (!length(x)) return(stats::setNames(integer(0), character(0)))
  u <- sort_radix(unique(x))
  stats::setNames(as.integer(table(factor(x, levels = u))), u)
}

#' A short list of values for a message.
#' @noRd
scores_list <- function(v) {
  shown <- utils::head(v, 10L)
  txt <- paste0("\"", shown, "\"", collapse = ", ")
  if (length(v) > length(shown)) txt <- paste0(txt, sprintf(" and %d more", length(v) - 10L))
  txt
}

# Views of the long table ------------------------------------------------
#
# Each view is built from an hr_scores table and never changes it. Items
# and raters come in the order they first appear in the table, so the rows
# of hr_scores_coders() and of hr_scores_consensus() line up, and a
# reference built from both gets each item's label and codes on one row.

#' Human scores as an items by raters matrix
#'
#' `hr_scores_coders()` spreads an [hr_scores()] table into a matrix with one
#' row per item and one column per rater, `NA` where a rater did not score an
#' item. It is the form [hr_agreement()] takes in `coders`,
#' [hr_alt_test()] in `human_labels` and [hr_reference()] in `coders`.
#'
#' Rows are the items and columns the raters, each in the order they first
#' appear in `scores`. [hr_scores_consensus()] lists the items in the same
#' order, so its `value` column and this matrix line up row for row.
#'
#' @param scores An [hr_scores()] table.
#' @return A matrix with item ids as row names and rater ids as column
#'   names: numbers for scores on the `"numeric"` scale, text otherwise.
#' @seealso [hr_scores_consensus()], [hr_scores_agreement()],
#'   [hr_alt_test()],
#'   `vignette("judges")`, section "Views of the scores"
#' @family judges
#' @export
#' @examples
#' s <- hr_scores(data.frame(item_id = c("q1", "q1", "q2", "q2", "q3"),
#'                           rater_id = c("ana", "ben", "ana", "ben", "ben"),
#'                           value = c("pass", "fail", "pass", "pass", "fail")),
#'                scale = c("pass", "fail"))
#' hr_scores_coders(s)
hr_scores_coders <- function(scores) {
  scores_check_table(scores)
  items <- unique(scores$item_id)
  raters <- unique(scores$rater_id)
  empty <- if (is.numeric(scores$value)) NA_real_ else NA_character_
  m <- matrix(empty, nrow = length(items), ncol = length(raters),
              dimnames = list(items, raters))
  m[cbind(match(scores$item_id, items), match(scores$rater_id, raters))] <- scores$value
  m
}

#' One label per item from several raters' scores
#'
#' `hr_scores_consensus()` turns an [hr_scores()] table into one value per
#' item. An item one rater scored takes that score, and an item whose raters
#' agree takes the value they gave, unless you give another in `adjudication`.
#' On a disagreement `rule` decides: `"majority"` takes the value more than half
#' of the raters gave, `"unanimous"` gives `NA`, and `"adjudicated"` takes the
#' value you supply.
#'
#' @details
#' On a disagreement, each rule gives:
#'
#' - `"majority"`: the value more than half of the item's raters gave. With
#'   no such value (a tie, or three raters with three values) the item gets
#'   `NA`.
#' - `"unanimous"`: `NA`.
#' - `"adjudicated"`: the value in `adjudication`, or `NA` when it has none
#'   for the item. It does not fall back on the majority. A value in
#'   `adjudication` also replaces the value of an item the raters agreed on or
#'   one rater scored.
#'
#' An item left `NA` has `conflict = TRUE`, and the `conflicts` attribute
#' counts such items. An unsettled item is not an error: settle them in
#' `adjudication`, or leave them out of what you build from the result.
#'
#' The document layer's [gr_reference_consensus()] settles screening
#' decisions differently. It knows the two levels `"include"` and
#' `"exclude"`, settles a tie as `"include"` so that a reference never drops
#' a record half its reviewers kept, and stops on a disagreement no
#' adjudicator settled. Scores here can be on any scale, and no level of an
#' arbitrary scale is a safe answer to a tie, so a tie stays `NA` and is
#' counted.
#'
#' @param scores An [hr_scores()] table.
#' @param rule The rule that settles a disagreement: `"majority"`, `"unanimous"` or
#'   `"adjudicated"`.
#' @param adjudication For `rule = "adjudicated"`, the adjudicator's value
#'   for each item settled: a data frame with columns `item_id` and `value`,
#'   or a vector named by item id. Each item at most once; `NA` leaves an
#'   item unsettled. A value must be on the scale of `scores`. `NULL` with
#'   the other rules.
#' @param x An `hr_scores_consensus` table.
#' @param n The number of rows to show.
#' @param ... Ignored.
#' @return An object of class `hr_scores_consensus`, a data frame with one
#'   row per item, in the order the items first appear in `scores`, and the
#'   columns `item_id`, `value` (the consensus, of the type of
#'   `scores$value`, `NA` when unsettled), `n_raters` (how many raters
#'   scored the item), `consensus_from` (`"one rater"`, `"unanimous"`,
#'   `"majority"`, `"adjudicated"` or `"none"`) and `conflict` (`TRUE` where
#'   the raters disagreed and the rule left `value` `NA`). Attributes: `rule`,
#'   `conflicts` (the number of rows with `conflict = TRUE`), `disagreements`
#'   (the number of items whose raters gave more than one value), `n_items`
#'   (the number of items both counts are of), the `scale`, `rubric_sha256` and `source_sha256` of `scores`, and
#'   `scores_sha256`, a hash of the items, raters, values and scale read.
#' @section Errors:
#' `adjudication` with a rule other than `"adjudicated"`, of the wrong form,
#' naming an item twice or an item `scores` does not hold, or holding a value
#' off the scale is refused with class `gr_bad_setting`.
#' @seealso [hr_scores_coders()], [hr_scores_judge_labels()],
#'   [hr_reference()],
#'   `vignette("judges")`, section "Views of the scores"
#' @family judges
#' @export
#' @examples
#' s <- hr_scores(data.frame(item_id = rep(c("q1", "q2", "q3"), each = 3),
#'                           rater_id = rep(c("ana", "ben", "cy"), 3),
#'                           value = c("pass", "pass", "fail",
#'                                     "pass", "fail", "unsure",
#'                                     "fail", "fail", "fail")),
#'                scale = c("pass", "fail", "unsure"))
#' hr_scores_consensus(s)
#'
#' # q2 has no majority. The adjudicated rule does not use the majority, so give a
#' # value for each item the raters disagreed on, q1 as well.
#' hr_scores_consensus(s, "adjudicated", adjudication = c(q1 = "pass", q2 = "fail"))
hr_scores_consensus <- function(scores, rule = c("majority", "unanimous", "adjudicated"),
                                adjudication = NULL) {
  plain_args()
  scores_check_table(scores)
  rule <- match.arg(rule)
  if (!is.null(adjudication) && rule != "adjudicated") {
    scores_setting(sprintf(paste("`adjudication` is read with rule = \"adjudicated\" only;",
                                 "this call uses rule = \"%s\"."), rule))
  }
  items <- unique(scores$item_id)
  adj <- scores_adjudication(adjudication, scores, items)
  numeric <- is.numeric(scores$value)
  value <- if (numeric) rep(NA_real_, length(items)) else rep(NA_character_, length(items))
  n_raters <- integer(length(items))
  from <- rep("none", length(items))
  differ <- logical(length(items))
  by_item <- split(scores$value, factor(scores$item_id, levels = items))
  for (i in seq_along(items)) {
    v <- by_item[[i]]
    n_raters[i] <- length(v)
    u <- unique(v)
    if (length(u) == 1L) {
      value[i] <- u
      from[i] <- if (length(v) == 1L) "one rater" else "unanimous"
      next
    }
    differ[i] <- TRUE
    if (rule == "majority") {
      counts <- tabulate(match(v, u), length(u))
      if (max(counts) * 2L > length(v)) {
        value[i] <- u[which.max(counts)]
        from[i] <- "majority"
      }
    }
  }
  if (!is.null(adj)) {
    at <- match(names(adj), items)
    settled <- !is.na(adj)
    value[at[settled]] <- adj[settled]
    from[at[settled]] <- "adjudicated"
  }
  conflict <- is.na(value)
  out <- data.frame(item_id = items, value = value, n_raters = n_raters,
                    consensus_from = from, conflict = conflict, stringsAsFactors = FALSE)
  rownames(out) <- NULL
  attr(out, "rule") <- rule
  attr(out, "conflicts") <- sum(conflict)
  attr(out, "disagreements") <- sum(differ)
  attr(out, "n_items") <- length(items)
  attr(out, "scale") <- attr(scores, "scale", exact = TRUE)
  attr(out, "rubric_sha256") <- attr(scores, "rubric_sha256", exact = TRUE)
  attr(out, "source_sha256") <- attr(scores, "source_sha256", exact = TRUE)
  attr(out, "scores_sha256") <- scores_used_sha256(scores)
  class(out) <- c("hr_scores_consensus", "data.frame")
  out
}

#' @rdname hr_scores_consensus
#' @export
print.hr_scores_consensus <- function(x, n = 6L, ...) {
  k <- nrow(x)
  # Counted from the rows shown: some rows of a table keep the attributes of
  # all of it. The rows do not say where the raters disagreed.
  conflicts <- if (is.null(x$conflict)) attr(x, "conflicts", exact = TRUE) %||% NA_integer_
               else sum(x$conflict, na.rm = TRUE)
  differ <- attr(x, "disagreements", exact = TRUE) %||% NA_integer_
  n_items <- attr(x, "n_items", exact = TRUE) %||% k
  cat(sprintf("<hr_scores_consensus> %d item%s, rule \"%s\"\n", k, if (k == 1L) "" else "s",
              attr(x, "rule", exact = TRUE) %||% "?"))
  if (n_items == k) {
    cat(sprintf("  raters disagreed on %d; %d left NA as a conflict\n", differ, conflicts))
  } else {
    cat(sprintf("  %d left NA as a conflict; raters disagreed on %d of the %d items of the full table\n",
                conflicts, differ, n_items))
  }
  if (k) {
    plain <- x
    class(plain) <- "data.frame"
    shown <- utils::head(plain, n)
    print(shown, row.names = FALSE)
    if (k > nrow(shown)) cat(sprintf("... and %d more row(s)\n", k - nrow(shown)))
  }
  invisible(x)
}

#' Agreement between the raters of human scores
#'
#' `hr_scores_agreement()` computes Krippendorff's alpha between the raters
#' of an [hr_scores()] table, with [hr_agreement()] on the matrix
#' [hr_scores_coders()] builds. Every rule of [hr_agreement()] holds: below
#' 30 pairable items alpha is `NA` and percent agreement is reported in its
#' place, and an item one rater scored is left out.
#'
#' With `level = NULL` the level comes from the scale of `scores`: the
#' rubric's scale (`"nominal"` or `"ordinal"`) for a rubric, `"interval"` for
#' `"numeric"`, and `"nominal"` otherwise. At the ordinal level, scores on a
#' rubric or a list of allowed values are ranked in the order of its levels
#' or values. At the interval and ratio levels, scores on a rubric or a list
#' of allowed values are read as numbers when every level or value is one, as
#' with `scale = 1:5`.
#'
#' @param scores An [hr_scores()] table with at least two raters.
#' @param level `NULL`, or the level of measurement: `"nominal"`,
#'   `"ordinal"`, `"interval"` or `"ratio"`.
#' @param ... Other arguments to [hr_agreement()], by name: `B`, `conf` and
#'   `seed`.
#' @return An `hr_agreement` object of type `"coders"`, as [hr_agreement()]
#'   returns.
#' @seealso [hr_agreement()], [hr_scores_coders()],
#'   `vignette("judges")`, section "Views of the scores"
#' @family judges
#' @export
#' @examples
#' set.seed(2)
#' truth <- sample(c("pass", "fail"), 40, replace = TRUE)
#' other <- ifelse(truth == "pass", "fail", "pass")
#' rater <- function(p) ifelse(runif(40) < p, truth, other)
#' long <- data.frame(item_id = rep(sprintf("q%02d", 1:40), 3),
#'                    rater_id = rep(c("ana", "ben", "cy"), each = 40),
#'                    value = c(rater(0.95), rater(0.9), rater(0.85)))
#' s <- hr_scores(long, scale = c("pass", "fail"))
#' hr_scores_agreement(s, B = 200)
hr_scores_agreement <- function(scores, level = NULL, ...) {
  plain_args()
  scores_check_table(scores)
  sc <- attr(scores, "scale", exact = TRUE)
  if (is.null(level)) {
    level <- if (inherits(sc, "hr_rubric")) sc$scale
             else if (identical(sc, "numeric")) "interval"
             else "nominal"
  }
  m <- hr_scores_coders(scores)
  coders <- m
  order_by <- if (inherits(sc, "hr_rubric")) sc$levels
              else if (is.character(sc) && !identical(sc, "numeric")) sc
  if (identical(level, "ordinal") && !is.null(order_by)) {
    coders <- as.data.frame(lapply(seq_len(ncol(m)), function(j) factor(m[, j], levels = order_by)))
    names(coders) <- colnames(m)
  }
  # A whole-number scale and its scores are kept as text.
  if (is.character(m) && !is.null(order_by) && level %in% c("interval", "ratio") &&
      !anyNA(scores_numbers(order_by))) {
    storage.mode(coders) <- "double"
  }
  hr_agreement(coders = coders, level = level, ...)
}

#' Human labels beside a judge's, for validating the judge
#'
#' `hr_scores_judge_labels()` pairs a judge's verdict on each item with the
#' consensus of people's scores on the same item, in the table
#' [hr_judge_validate()] takes: columns `judge`, `human`, `consistent` and
#' `config_hash`, after `item_id`.
#'
#' The human label is the item's value in [hr_scores_consensus()] under
#' `consensus`. An item left `NA` there, or not scored at all, has `human`
#' `NA`, and [hr_judge_validate()] leaves it out and counts it in
#' `n_dropped`.
#'
#' A judge configuration with a rubric object grades against that rubric, so
#' people's scores must be on the same rubric: `scores` must carry the
#' configuration's `rubric_sha256`. Scores on another rubric, or on a scale
#' that is not a rubric, are refused. A configuration with a string rubric
#' has no `rubric_sha256`, so the scores cannot be checked against it. Then
#' the scores are accepted, the `rubric_check` attribute is `"none"` and a
#' message of class `hr_scores_no_rubric_check` says no rubric check was
#' possible.
#'
#' @param scores An [hr_scores()] table of the people's scores.
#' @param judged The judge's verdicts: a list of [hr_judge()] results named
#'   by item id, or a data frame with columns `item_id` and `judge` and, when
#'   you have them, `consistent` (`FALSE` where the verdict changed with the
#'   order), `outcome` (as [hr_judge()] reports it) and `config_hash`. From a
#'   list, `judge` is each result's `value`, `consistent` is `TRUE` for
#'   `"answered"`, `FALSE` for `"unresolved"` and `NA` for `"failed"`, and
#'   `config_hash` is each result's. Each item at most once.
#' @param consensus The rule for [hr_scores_consensus()] (`"majority"`,
#'   `"unanimous"` or `"adjudicated"`), or an `hr_scores_consensus` table
#'   built from `scores`, such as one with an adjudication. Its items,
#'   raters, values and scale must be those of `scores`, in any order: a
#'   table with some rows left out counts as other scores.
#' @param judge_config The [hr_judge_config()] the verdicts were made under.
#'   Required: a verdict carries its configuration's `config_hash` but not
#'   its `rubric_sha256`, so the rubric check needs the configuration
#'   itself. Rows whose `config_hash` is missing get its hash.
#' @return A data frame with one row per item of `judged`, in its order, and
#'   the columns `item_id`, `judge`, `human`, `consistent` (when `judged` is
#'   a list or has a `consistent` or `outcome` column) and `config_hash`.
#'   Attributes: `rule` (the consensus rule), `conflicts` (judged items whose
#'   raters were left in conflict), `unscored` (judged items no one scored),
#'   `not_judged` (scored items the judge did not judge), `rubric_check`
#'   (`"matched"` or `"none"`) and `imported_utc`, the time `scores` was made,
#'   which [hr_judge_validate()] keeps in its record.
#' @section Errors:
#' Scores whose `rubric_sha256` is missing or differs from a rubric
#' configuration's are refused with class `hr_scores_rubric_mismatch`.
#' `judged` of the wrong form, or naming an item twice, and a consensus table
#' built from other scores are refused with class `gr_bad_setting`.
#' @seealso [hr_judge_validate()], [hr_scores_consensus()],
#'   `vignette("judges")`, section "Views of the scores"
#' @family judges
#' @export
#' @examples
#' r <- hr_rubric("Does the response give the reference's answer?")
#' cfg <- hr_judge_config("mock-judge", r, mode = "grade")
#' set.seed(5)
#' ids <- sprintf("q%03d", 1:120)
#' truth <- rep(c("pass", "fail"), 60)
#' long <- data.frame(item_id = rep(ids, 2), rater_id = rep(c("ana", "ben"), each = 120),
#'                    value = c(truth, ifelse(runif(120) < 0.95, truth, rev(truth))))
#' s <- hr_scores(long, scale = r)
#' verdicts <- data.frame(item_id = ids,
#'                        judge = ifelse(runif(120) < 0.9, truth, rev(truth)))
#' labels <- hr_scores_judge_labels(s, verdicts, judge_config = cfg)
#' head(labels)
#' hr_judge_validate(cfg, labels, B = 200)
#'
#' # A configuration with a string rubric cannot be checked against the scores.
#' plain <- hr_judge_config("mock-judge", "Is the response right?", mode = "grade")
#' labels <- hr_scores_judge_labels(s, verdicts, judge_config = plain)
#' attr(labels, "rubric_check")
hr_scores_judge_labels <- function(scores, judged, consensus = "majority", judge_config) {
  plain_args()
  scores_check_table(scores)
  if (missing(judge_config)) {
    scores_setting(paste("Give `judge_config`, the hr_judge_config() the verdicts were made",
                         "under: its rubric decides which scores can be compared with them."))
  }
  check_judge_config(judge_config)
  cfg_sha <- judge_config[["rubric_sha256", exact = TRUE]]
  sc_sha <- attr(scores, "rubric_sha256", exact = TRUE)
  if (!is.null(cfg_sha)) {
    if (is.null(sc_sha) || !identical(sc_sha, cfg_sha)) {
      msg <- if (is.null(sc_sha)) {
        sprintf(paste("The judge grades against a rubric (rubric_sha256 %s), but the scores",
                      "were not checked against one. Read them with hr_scores(scale = rubric)",
                      "using the same rubric."), substr(cfg_sha, 1, 12))
      } else {
        sprintf(paste("The scores were given on another rubric (rubric_sha256 %s) than the",
                      "one the judge grades against (%s). Compare a judge only with scores",
                      "on its own rubric."), substr(sc_sha, 1, 12), substr(cfg_sha, 1, 12))
      }
      gr_abort(msg, class = c("hr_scores_rubric_mismatch", "gr_bad_setting"))
    }
    rubric_check <- "matched"
  } else {
    rubric_check <- "none"
    message(structure(class = c("hr_scores_no_rubric_check", "message", "condition"),
                      list(message = paste0(
                        "The judge configuration has a string rubric, so no rubric check was ",
                        "possible: nothing shows the people scored on the scale the judge ",
                        "grades on.\n"), call = NULL)))
  }

  if (is.character(consensus) && length(consensus) == 1L && !is.na(consensus)) {
    cons <- hr_scores_consensus(scores, rule = consensus)
  } else if (inherits(consensus, "hr_scores_consensus")) {
    # One file can hold several score columns, so the hash of the source is
    # read only for a consensus saved without the hash of its scores.
    made <- attr(consensus, "scores_sha256", exact = TRUE)
    same <- if (is.null(made)) {
      identical(attr(consensus, "source_sha256", exact = TRUE), attr(scores, "source_sha256", exact = TRUE))
    } else {
      identical(made, scores_used_sha256(scores))
    }
    if (!same) {
      scores_setting(paste("`consensus` was built from other scores than `scores` (their",
                           "hashes differ). Build it from `scores`."))
    }
    cons <- consensus
  } else {
    scores_setting(paste("`consensus` must be a rule (\"majority\", \"unanimous\" or",
                         "\"adjudicated\") or a table from hr_scores_consensus()."))
  }

  jd <- scores_judged(judged)
  at <- match(jd$item_id, cons$item_id)
  human <- cons$value[at]
  out <- data.frame(item_id = jd$item_id, judge = jd$judge, human = human,
                    stringsAsFactors = FALSE)
  if (!is.null(jd$consistent)) out$consistent <- jd$consistent
  hash <- jd$config_hash %||% rep(NA_character_, nrow(out))
  hash[is.na(hash)] <- judge_config$hash
  out$config_hash <- hash
  rownames(out) <- NULL
  attr(out, "rule") <- attr(cons, "rule", exact = TRUE)
  attr(out, "conflicts") <- sum(cons$conflict[at], na.rm = TRUE)
  attr(out, "unscored") <- sum(is.na(at))
  attr(out, "not_judged") <- sum(!cons$item_id %in% jd$item_id)
  attr(out, "rubric_check") <- rubric_check
  attr(out, "imported_utc") <- attr(scores, "imported_utc", exact = TRUE)
  out
}

#' A hash of the scores a view reads: each item, rater and value, whatever the
#' order of the rows, and the scale.
#' @noRd
scores_used_sha256 <- function(scores) {
  cells <- data.frame(item = scores_ids(scores$item_id), rater = scores_ids(scores$rater_id),
                      value = scores_ids(scores$value), stringsAsFactors = FALSE)
  cells <- cells[order(cells$item, cells$rater, cells$value, method = "radix"), , drop = FALSE]
  sc <- attr(scores, "scale", exact = TRUE)
  canonical_sha256(list(item = I(cells$item), rater = I(cells$rater), value = I(cells$value),
                        numeric = is.numeric(scores$value),
                        scale = I(if (inherits(sc, "hr_rubric")) sc$rubric_sha256 else as.character(sc))))
}

#' Stop unless `scores` is an hr_scores table with its fixed columns.
#' @noRd
scores_check_table <- function(scores) {
  if (!inherits(scores, "hr_scores") || !is.data.frame(scores) ||
      !all(c("item_id", "rater_id", "value") %in% names(scores))) {
    scores_setting("`scores` must be a table from hr_scores() or hr_scores_read().")
  }
  invisible(scores)
}

#' The adjudication as values named by item, checked against the items and
#' the scale of `scores`; NULL when none was given.
#' @noRd
scores_adjudication <- function(adjudication, scores, items) {
  if (is.null(adjudication)) return(NULL)
  if (is.data.frame(adjudication)) {
    if (!all(c("item_id", "value") %in% names(adjudication))) {
      scores_setting("An `adjudication` data frame needs the columns `item_id` and `value`.")
    }
    ids <- scores_ids_checked(adjudication$item_id, "adjudication")
    raw <- adjudication$value
  } else if (is.atomic(adjudication) && !is.null(names(adjudication))) {
    ids <- scores_cells(names(adjudication))
    raw <- unname(adjudication)
  } else {
    scores_setting(paste("`adjudication` must be a data frame with columns `item_id` and",
                         "`value`, or a vector named by item id."))
  }
  if (anyNA(ids)) scores_setting("Every `adjudication` entry needs an item id.")
  if (anyDuplicated(ids)) {
    scores_setting(sprintf("`adjudication` settles item '%s' twice.", ids[anyDuplicated(ids)]))
  }
  unknown <- setdiff(ids, items)
  if (length(unknown)) {
    scores_setting(sprintf("`adjudication` names item%s the scores do not hold: %s.",
                           if (length(unknown) == 1L) "" else "s", scores_list(unknown)))
  }
  sc <- scores_scale(attr(scores, "scale", exact = TRUE))
  txt <- scores_cells(raw)
  if (sc$kind == "numeric") {
    val <- scores_numbers(raw)
    bad <- !is.na(txt) & is.na(val)
  } else {
    val <- txt
    bad <- if (sc$kind %in% c("values", "rubric")) !is.na(txt) & !txt %in% sc$values
           else rep(FALSE, length(txt))
  }
  if (any(bad)) {
    scores_setting(sprintf("`adjudication` holds %s, off the scale of the scores%s.",
                           scores_list(unique(txt[bad])),
                           if (length(sc$values)) paste0(" (", scores_list(sc$values), ")")
                           else ""))
  }
  stats::setNames(val, ids)
}

#' A judge's verdicts as columns: item_id, judge and, when known,
#' consistent and config_hash.
#' @noRd
scores_judged <- function(judged) {
  if (is.list(judged) && !is.data.frame(judged)) {
    if (!length(judged) || is.null(names(judged)) ||
        !all(vapply(judged, inherits, logical(1), "hr_judgement"))) {
      scores_setting(paste("`judged` must be a list of hr_judge() results named by item id,",
                           "or a data frame with columns `item_id` and `judge`."))
    }
    ids <- scores_cells(names(judged))
    outcome <- vapply(judged, function(j) as.character(j$outcome)[1], character(1),
                      USE.NAMES = FALSE)
    out <- list(item_id = ids,
                judge = vapply(judged, function(j) as.character(j$value)[1], character(1),
                               USE.NAMES = FALSE),
                consistent = ifelse(outcome == "answered", TRUE,
                                    ifelse(outcome == "unresolved", FALSE, NA)),
                config_hash = vapply(judged, function(j) as.character(j$config_hash)[1],
                                     character(1), USE.NAMES = FALSE))
  } else if (is.data.frame(judged)) {
    judged <- int64_columns(judged)
    if (!all(c("item_id", "judge") %in% names(judged))) {
      scores_setting("A `judged` data frame needs the columns `item_id` and `judge`.")
    }
    ids <- scores_ids_checked(judged$item_id, "judged")
    out <- list(item_id = ids, judge = judged$judge)
    if ("consistent" %in% names(judged)) {
      out$consistent <- as.logical(judged$consistent)
    } else if ("outcome" %in% names(judged)) {
      oc <- as.character(judged$outcome)
      out$consistent <- ifelse(oc %in% "answered", TRUE, ifelse(oc %in% "unresolved", FALSE, NA))
    }
    if ("config_hash" %in% names(judged)) out$config_hash <- as.character(judged$config_hash)
  } else {
    scores_setting(paste("`judged` must be a list of hr_judge() results named by item id,",
                         "or a data frame with columns `item_id` and `judge`."))
  }
  if (anyNA(out$item_id)) scores_setting("Every verdict in `judged` needs an item id.")
  if (anyDuplicated(out$item_id)) {
    scores_setting(sprintf("`judged` holds item '%s' twice.",
                           out$item_id[anyDuplicated(out$item_id)]))
  }
  out
}
