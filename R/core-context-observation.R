# core-context-observation.R: the cap on one tool output.
#
# A tool can print far more than a model needs: a test log, a file listing,
# a build. hr_observation_cap() keeps the start and the end of such an output
# within a token cap, cut on line boundaries so a record is never split, and
# writes the whole output to a file the stub names. Nothing is lost without a
# trace: the stub says how much was cut and where the rest is, and the result
# says it was cut.

#' Cap a tool output and spill the rest to a file
#'
#' `hr_observation_cap()` returns `text` unchanged when it is within `n`
#' tokens. Otherwise it keeps whole lines from the start and from the end, up
#' to about half the cap each, and puts a line between them that says how
#' many lines and tokens were cut and, with `dir`, the file the full output
#' was written to. That line counts toward the cap; with a long folder path
#' and a small cap it can take most of it. When no whole line fits, the text
#' is cut inside a line instead, with [hr_truncate()], and the line that says
#' what was cut still sits where the cut is. The same is done at one end when
#' the lines that fit there leave more than half of its room unused, as when a
#' short line comes before or after a very long one: the rest of the room is
#' filled from the line that did not fit.
#'
#' @param text The output, one string.
#' @param n The cap in tokens. `Inf` keeps every output whole.
#' @param keep Which part to keep: `"both"` (start and end), `"head"` or
#'   `"tail"`.
#' @param dir A folder to write the full output to, such as the run's
#'   folder, or `NULL` to keep no copy. The file is named by a hash of the
#'   output, so the same output is written once.
#' @param model The model whose tokenizer counts the tokens.
#' @return The text to send, a string with the attributes `truncated`
#'   (`TRUE` or `FALSE`), `tokens` (the tokens of the full output) and
#'   `spill` (the path of the full copy, or `NA`).
#' @seealso [hr_truncate()], [hr_context_apply()],
#'   `vignette("context")`, section "Context strategies"
#' @family harness
#' @export
#' @examples
#' log <- paste(sprintf("test %d ... ok", 1:400), collapse = "\n")
#' out <- hr_observation_cap(log, 200, dir = tempdir())
#' cat(out)
#' attr(out, "truncated")
#' length(readLines(attr(out, "spill"), warn = FALSE))
hr_observation_cap <- function(text, n = 2000, keep = c("both", "head", "tail"), dir = NULL,
                               model = NULL) {
  plain_args()
  keep <- match.arg(keep)
  if (!is.numeric(n) || length(n) != 1L || is.na(n) || n < 1) {
    gr_abort("`n` must be one number of tokens, 1 or more, or Inf.", class = "gr_bad_setting")
  }
  if (!is.null(dir) && !is_nonblank(dir)) {
    gr_abort("`dir` must be a folder path or NULL.", class = "gr_bad_setting")
  }
  text <- mark_utf8(as_chr1(text, ""))
  full <- as.integer(hr_count_tokens(text, model = model))
  done <- function(out, truncated, spill = NA_character_) {
    structure(out, truncated = truncated, tokens = full, spill = spill)
  }
  if (is.infinite(n) || full <= n) return(done(text, FALSE))
  # The cut below splits the text into lines, and strsplit() gives NA for a
  # string with a byte that is not valid UTF-8, such as a Latin-1 file or raw
  # program output. Such a text is repaired first, as hr_truncate() does; the
  # spill file and its name still come from the bytes as they arrived.
  raw_text <- text
  if (!validUTF8(text)) text <- to_utf8(text)
  spill <- NA_character_
  if (!is.null(dir)) {
    dir.create(dir, recursive = TRUE, showWarnings = FALSE)
    spill <- file.path(dir, paste0("observation-", substr(hr_hash(raw_text), 1L, 16L), ".txt"))
    # A link at the file's name is removed, not written through or read: the
    # file is this function's own, and the folder may be one a model can
    # write to.
    if (path_link(spill) != "none") {
      # unlink() leaves a symbolic link where it is on Windows.
      suppressWarnings(file.remove(spill))
      # One that cannot be removed is left, and the copy gets another name.
      if (path_link(spill) != "none") {
        spill <- temp_path("observation-", dir = dir, fileext = ".txt")
      }
    }
    if (!spill_write(charToRaw(keep_utf8(raw_text)), spill)) spill <- NA_character_
  }
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  tok <- hr_count_tokens(lines, model = model) + 1L
  note <- function(n_lines, n_tokens) {
    sprintf("[... %sabout %d tokens, cut here. %s]",
            if (n_lines > 0L) sprintf("%d lines, ", n_lines) else "", n_tokens,
            if (is.na(spill)) "No full copy was kept."
            else sprintf("The full output is in %s.", spill))
  }
  room <- max(n - as.integer(hr_count_tokens(note(99999L, 999999L), model = model)) - 2L, 2L)
  head_room <- switch(keep, both = room %/% 2L, head = room, tail = 0L)
  tail_room <- room - head_room
  h <- 0L
  used <- 0L
  while (h < length(lines) && used + tok[h + 1L] <= head_room) {
    h <- h + 1L
    used <- used + tok[h]
  }
  head_left <- head_room - used
  t <- 0L
  used <- 0L
  while (t < length(lines) - h && used + tok[length(lines) - t] <= tail_room) {
    t <- t + 1L
    used <- used + tok[length(lines) - t + 1L]
  }
  tail_left <- tail_room - used
  if (h + t == 0L) {
    # One line, or lines each longer than the room: cut inside the text.
    if (!identical(keep, "both")) {
      inner <- hr_truncate(text, room, keep = keep, marker = "")
      cut <- full - as.integer(hr_count_tokens(inner, model = model))
      out <- if (identical(keep, "tail")) paste(note(0L, cut), inner, sep = "\n")
             else paste(inner, note(0L, cut), sep = "\n")
      return(done(out, TRUE, spill))
    }
    # "both": the start and the end are cut here, not by hr_truncate() with
    # keep = "both", so the note goes between them, where the cut is. A note
    # after the end told the reader the output stopped there and left the
    # gap in the middle unmarked.
    first <- hr_truncate(text, max(room %/% 2L, 1L), keep = "head", marker = "")
    if (!nzchar(first)) first <- hr_truncate(text, room, keep = "head", marker = "")
    rest <- substr(text, nchar(first) + 1L, nchar(text))
    last <- hr_truncate(rest, max(room - as.integer(hr_count_tokens(first, model = model)), 0L),
                        keep = "tail", marker = "")
    # The end is a suffix of the text, so what lies between is what was cut.
    cut <- as.integer(hr_count_tokens(
      substr(text, nchar(first) + 1L, nchar(text) - nchar(last)), model = model))
    parts <- c(first, note(0L, cut), last)
    return(done(paste(parts[nzchar(parts)], collapse = "\n"), TRUE, spill))
  }
  cut_lines <- length(lines) - h - t
  middle <- lines[seq.int(h + 1L, length.out = cut_lines)]
  # A side that stopped at a line longer than the room it had left, with more
  # than half of its room unused, takes a part of that line: the start of the
  # line after the head, the end of the line before the tail. One token is
  # kept for the line break, as in `tok`.
  first <- last <- ""
  if (cut_lines > 0L && head_left > head_room / 2) {
    first <- hr_truncate(middle[1L], head_left - 1L, keep = "head", marker = "")
    middle[1L] <- substr(middle[1L], nchar(first) + 1L, nchar(middle[1L]))
  }
  if (cut_lines > 0L && tail_left > tail_room / 2) {
    last <- hr_truncate(middle[cut_lines], tail_left - 1L, keep = "tail", marker = "")
    middle[cut_lines] <- substr(middle[cut_lines], 1L, nchar(middle[cut_lines]) - nchar(last))
  }
  # The cut text counted as one text, as `full` is. The per-line counts in
  # `tok` are for fitting lines in the room: each carries the tokenizer's own
  # framing and a line break, so their sum overstated the cut, by close to
  # two thirds on a log of short lines.
  cut_tokens <- as.integer(hr_count_tokens(
    paste(middle, collapse = "\n"), model = model))
  # The note counts the lines cut whole.
  out <- c(lines[seq_len(h)], first[nzchar(first)],
           note(max(cut_lines - nzchar(first) - nzchar(last), 0L), cut_tokens), last[nzchar(last)],
           lines[seq.int(length(lines) - t + 1L, length.out = t)])
  done(paste(out, collapse = "\n"), TRUE, spill)
}

#' Put `bytes` in the file `path`, unless it holds them already: a file of that
#' name may be one a crash cut short. They are written beside it and renamed.
#' Returns whether the file holds them now.
#' @noRd
spill_write <- function(bytes, path) {
  holds <- function() {
    isTRUE(file.size(path) == length(bytes)) && !dir.exists(path) &&
      identical(tryCatch(readBin(path, "raw", length(bytes)), error = function(e) NULL), bytes)
  }
  if (holds()) return(TRUE)
  tmp <- temp_path(".observation-", dir = dirname(path))
  on.exit(unlink(tmp, expand = FALSE), add = TRUE)
  con <- file(tmp, open = "wb")
  tryCatch(writeBin(bytes, con), finally = close(con))
  # Another worker may have put the same output there, and be reading it.
  if (!isTRUE(suppressWarnings(file.rename(tmp, path))) && !holds() && !dir.exists(path)) {
    suppressWarnings(file.copy(tmp, path, overwrite = TRUE))
  }
  holds()
}
