# One-based, inclusive UTF-8 byte locations in the extracted text.
# Only the greedy paragraph packer is supported. No registered segmenter,
# client or file read is involved once the document has been ingested.

#' @noRd
source_chunks <- function(doc, spec) {
  if (!inherits(doc, "gr_document") || !identical(doc$spec$clean, "none") ||
      !inherits(spec, "gr_segment_spec") || !identical(spec$method, "paragraph") ||
      spec$min_tokens != 0L || pack_balanced(spec) ||
      identical(spec[["table_packing"]], "grouped") || !identical(hr_tokenizer(), "heuristic")) {
    gr_abort(paste("Source locations need clean = 'none', greedy paragraph packing with",
                   "min_tokens = 0, ordinary table rows and the heuristic tokenizer."),
             class = "gr_bad_setting")
  }
  if (!identical(enc2utf8(paste(doc$blocks$text, collapse = "\n\n")), enc2utf8(doc$text))) {
    source_unmapped()
  }
  result <- paragraph_chunks(doc$blocks, spec, source = doc)
  d <- result$chunks$chunks
  if (!nrow(d) || nrow(d) != length(result$intervals) || any(d$tokens > spec$max_tokens)) {
    source_unmapped()
  }
  result$chunks$warnings <- doc$warnings %||% character(0)
  result$chunks$unread_pages <- doc$stats$unread_pages %||% integer(0)
  result
}

#' @noRd
source_unmapped <- function() {
  gr_abort("The packed text cannot be mapped exactly to the extracted document.",
           class = "gr_source_unmapped")
}

# The Unicode whitespace characters, as whole UTF-8 byte sequences.
# Byte matches give offsets directly, even for mixed-width spaces. Extracting
# each match separately by character position repeatedly scans a long string.
.gr_source_space <- paste0(
  "(?:[ \\t-\\r]|",
  paste(intToUtf8(c(0x85, 0xa0, 0x1680, 0x2000:0x200a, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000),
                  multiple = TRUE), collapse = "|"), ")+")

#' @noRd
source_width <- function(x) {
  nchar(gsub(.gr_source_space, "", x, perl = TRUE, useBytes = TRUE), "bytes")
}

#' Splitting and joining preserve the order of non-space bytes. Index
#' runs of them so a split word has a location even when every word is
#' identical. Each run starts at byte at + shift in the original string.
#' @noRd
source_runs <- function(text) {
  gap <- gregexpr(.gr_source_space, text, perl = TRUE, useBytes = TRUE)[[1L]]
  n <- nchar(text, "bytes")
  if (gap[1L] < 0L) return(list(at = 1L, shift = 0L, size = n))
  width <- attr(gap, "match.length")
  starts <- c(1L, gap + width)
  keep <- starts <= c(gap - 1L, n)
  if (!any(keep)) source_unmapped()
  shift <- c(0L, cumsum(width))
  list(at = (starts - shift)[keep], shift = shift[keep], size = n - sum(width))
}

#' Index the pieces emitted by hard_split() before packing them. Check
#' each block's final piece against that block's own end position.
#' @noRd
source_unit_index <- function(doc, units, origin) {
  pieces <- source_width(units)
  ends <- cumsum(pieces)
  if (!identical(ends[!duplicated(origin, fromLast = TRUE)],
                 cumsum(source_width(doc$blocks$text)))) source_unmapped()
  runs <- source_runs(doc$text)
  list(bytes = charToRaw(enc2utf8(doc$text)), runs = runs, before = ends - pieces,
       end = ends, end_run = findInterval(ends, runs$at))
}

#' Convert one range of non-space bytes to their original positions.
#' At most one run per byte. Only inspect the runs this chunk can reach.
#' @noRd
source_positions <- function(runs, first, last, end_run) {
  if (first < 1L || last > runs$size || first > last) source_unmapped()
  idx <- seq.int(max(1L, end_run - (last - first)), end_run)
  more <- idx[runs$at[idx] > first]
  sizes <- diff(c(first - 1L, runs$at[more] - 1L, last))
  start <- end_run - length(more)
  seq.int(first, last) + rep.int(runs$shift[start:end_run], sizes)
}

#' At flush the buffer holds the exact overlap tail followed by pieces
#' i through j. Anchor the tail at the beginning of piece i, even when
#' it reaches back across several pieces or cuts a word.
#' @noRd
source_chunk_intervals <- function(index, i, j, text, tail, previous) {
  carried <- source_width(tail)
  first <- index$before[i] + 1L - carried
  source <- index$bytes
  view <- charToRaw(enc2utf8(text))
  runs <- source_runs(text)
  if (runs$size != index$end[j] - first + 1L) source_unmapped()
  v <- source_positions(runs, 1L, runs$size, length(runs$at))
  s <- source_positions(index$runs, first, index$end[j], index$end_run[j])
  if (!identical(view[v], source[s])) source_unmapped()

  # Include exact leading indentation and trailing whitespace. Only the
  # bytes between these known anchors can belong to this view.
  n <- length(v)
  lo <- s[1L] - v[1L] + 1L
  hi <- s[n] - v[n] + length(view)
  if (lo < 1L || hi > length(source) ||
      !identical(view[1L:v[1L]], source[lo:s[1L]]) ||
      !identical(view[v[n]:length(view)], source[s[n]:hi])) source_unmapped()

  # Preserve unchanged separators. A changed or inserted separator breaks
  # the copy. Check bytes too: a tab and a space have the same width.
  dv <- diff(v)
  ds <- diff(s)
  cuts <- dv != ds
  check <- which(!cuts & dv > 1L)
  cuts[check] <- vapply(check, function(k) {
    !identical(view[v[k]:v[k + 1L]], source[s[k]:s[k + 1L]])
  }, logical(1))
  at <- which(cuts)
  left <- c(1L, v[at + 1L])
  right <- c(v[at], length(view))
  origin <- c(lo, s[at + 1L])

  # An earlier join may itself have replaced a separator. Normalizing
  # the carried tail can restore its original spelling by coincidence.
  # Only bytes actually mapped in the previous view can be carried.
  copied <- nchar(tail, "bytes")
  if (copied > 0L) {
    pos <- seq_len(copied)
    row <- findInterval(pos, left)
    src <- pos + (origin - left)[row]
    prev <- findInterval(src, previous$first)
    keep <- pos <= right[row] & src <= c(0L, previous$last)[prev + 1L]
    if (!any(keep)) source_unmapped()
    pos <- pos[keep]
    src <- src[keep]
    breaks <- which(diff(pos) != 1L | diff(src) != 1L)
    fresh <- which(right > copied)
    begin <- pmax(left[fresh], copied + 1L)
    origin <- c(src[c(1L, breaks + 1L)], origin[fresh] + (begin - left[fresh]))
    left <- c(pos[c(1L, breaks + 1L)], begin)
    right <- c(pos[c(breaks, length(pos))], right[fresh])
  }
  data.frame(view_first = left, view_last = right, first = origin,
             last = origin + (right - left), overlap = right <= copied)
}
