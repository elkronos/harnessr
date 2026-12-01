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
#' The checks are strict. Every problem in the rows that count is collected,
#' and then one error of class `hr_bad_scores` lists them all, each once. Its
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
#' text, such as a rater's comment, leaves only when you ask for it.
#'
#' @param data A data frame with one row per score.
#' @param item,rater,value The names of the columns that hold the item id,
#'   the rater id and the score.
#' @param scale What a value may be. An [hr_rubric()]: a value must be one of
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
#'   rater spent, in seconds.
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
#' @seealso [hr_scores_read()], [hr_rubric()]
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
#' hold only spaces is skipped, and so is a line of spaces. The file is read with
#' `utils::read.csv(fileEncoding = "UTF-8-BOM", colClasses = "character")`.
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
#' @seealso [hr_scores()]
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
  dots <- list(...)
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
  counts <- scores_reading(utils::count.fields(path, sep = ",", quote = "\"",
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
  d <- scores_reading(utils::read.csv(path, fileEncoding = "UTF-8-BOM", colClasses = "character",
                                      na.strings = "", check.names = FALSE,
                                      blank.lines.skip = FALSE, strip.white = FALSE))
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

  item_v <- scores_cells(data[[item]])
  rater_v <- scores_cells(data[[rater]])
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
    kept <- !is.na(status_v) & tolower(status_v) %in% tolower(trimws(keep_status))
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
    secs <- scores_numbers(data[[seconds]])
    txt <- scores_cells(data[[seconds]])
    bad <- k[!is.na(txt[k]) & (is.na(secs[k]) | secs[k] < 0)]
    flag(bad, sprintf("`%s` '%s' is not a number of seconds, zero or more.", seconds, txt[bad]))
  }

  # One score per item and rater.
  pair <- k[!is.na(item_v[k]) & !is.na(rater_v[k])]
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
  for (col in keep) out[[col]] <- data[[col]][k]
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
#' point, factors give their labels and logicals TRUE or FALSE.
#' @noRd
scores_cells <- function(v) {
  if (is.factor(v)) v <- as.character(v)
  if (inherits(v, "POSIXt")) v <- format(v, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  if (is.numeric(v)) {
    txt <- ifelse(is.finite(v) & v == round(v) & abs(v) < 1e15, sprintf("%.0f", v),
                  as.character(v))
    txt[is.na(v)] <- NA_character_
    v <- txt
  }
  v <- as.character(v)
  v <- mark_utf8(trimws(v))
  v[!is.na(v) & !nzchar(v)] <- NA_character_
  v
}

#' A column as numbers: NA where a cell is blank or not a plain decimal
#' number. Hex, Inf and NaN are not numbers here.
#' @noRd
scores_numbers <- function(v) {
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
    v <- data[[nm]]
    if (is.factor(v)) v <- as.character(v)
    if (inherits(v, "POSIXt")) {
      v <- ifelse(is.na(v), NA_character_,
                  format(v, "%Y-%m-%dT%H:%M:%OS6Z", tz = "UTC"))
    }
    if (inherits(v, "Date")) v <- as.character(v)
    if (is.character(v)) v <- mark_utf8(enc2utf8(v))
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
  u <- sort(unique(x), method = "radix")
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
