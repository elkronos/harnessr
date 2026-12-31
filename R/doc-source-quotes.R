#' @noRd
source_chunk_map <- function(chunks) {
  if (!is.list(chunks$extra)) return(NULL)
  map <- chunks$extra[["source_map"]]
  if (inherits(map, "gr_source_map")) map
}

# Keep a record of the longest prefix shown by a read tool. A search
# snippet may be an interior fragment and cannot stand in for that prefix.

#' @noRd
source_read_views <- function(map, data, seen) {
  ids <- data$chunk_id
  whole <- ids %in% seen$read
  cut <- !whole & ids %in% as.integer(names(seen$part))
  count <- integer(length(ids))
  count[whole] <- nchar(data$text[whole])
  if (any(cut)) {
    count[cut] <- as.integer(unlist(seen$part[as.character(ids[cut])], use.names = FALSE))
  }
  kind <- rep("unseen", length(ids))
  kind[ids %in% seen$searched] <- "snippet"
  kind[cut] <- "cut"
  kind[whole] <- "whole"
  bytes <- nchar(enc2utf8(substr(data$text, 1L, count)), type = "bytes")
  structure(list(map = map, characters = count, kind = kind, bytes = bytes,
                 digest = hr_hash(list(map, count, kind, bytes))), class = "gr_source_views")
}

#' @noRd
source_view_bytes <- function(chunks, answer) {
  text <- chunks$chunks$text
  if (is.null(answer)) return(nchar(enc2utf8(text), type = "bytes"))
  views <- if (inherits(answer, "gr_answer")) answer[["source_views"]]
  if (!source_views_valid(views) || !identical(views$map, chunks$extra$source_map) ||
      !is.integer(views$characters) || length(views$characters) != length(text) ||
      anyNA(views$characters) || any(views$characters < 0L | views$characters > nchar(text))) {
    gr_abort("Use an agentic answer from these prepared chunks.", class = "gr_stale_source")
  }
  views$bytes
}

#' @noRd
source_views_valid <- function(x) {
  inherits(x, "gr_source_views") &&
    identical(x$digest, hr_hash(list(x$map, x$characters, x$kind, x$bytes)))
}

#' Only the part of a mapped interval that reached a successful request
#' belongs in the experiment record. Snippets have no exact span.
#' @noRd
source_experiment_views <- function(out, path) {
  views <- if (inherits(out, "gr_answer")) out[["source_views"]]
  if (!inherits(views, "gr_source_views")) return(NULL)
  map <- views$map
  if (!source_views_valid(views) || !identical(map$revision, source_digest(path))) {
    gr_abort("The prepared evidence does not match the experiment input.", class = "gr_stale_source")
  }
  passages <- lapply(seq_along(map$passages), function(i) {
    s <- map$intervals[[i]]
    s <- s[s$view_first <= views$bytes[i], , drop = FALSE]
    s$last <- s$last - pmax.int(0L, s$view_last - views$bytes[i])
    list(passage_id = map$passages[i], kind = views$kind[i], bytes = views$bytes[i],
         intervals = s[c("first", "last", "overlap")])
  })
  list(source_id = map$source_id, revision = map$revision, prepared = map$prepared,
       representation = map$representation, passages = passages)
}

#' A zero-width lookahead preserves overlapping matches. Encode the literal
#' bytes as hex escapes so that even a quote containing a regex is literal.
#' Split long patterns to stay below the regex engine's compiled size limit.
#' @noRd
source_hits <- function(text, needle) {
  text <- enc2utf8(text)
  n <- length(needle)
  if (n > nchar(text, type = "bytes")) return(integer())
  for (offset in seq.int(0L, n - 1L, by = 4096L)) {
    bytes <- needle[seq.int(offset + 1L, min(n, offset + 4096L))]
    pattern <- paste0("(?=", paste0("\\x", as.character(bytes), collapse = ""), ")")
    pos <- gregexpr(pattern, text, perl = TRUE, useBytes = TRUE)[[1L]]
    pos <- as.integer(pos[pos > offset]) - offset
    hits <- if (!offset) pos else intersect(hits, pos)
    if (!length(hits)) break
  }
  hits
}

#' Match only contiguous mapped bytes, including an unchanged separator at
#' an overlap boundary. A join that changes whitespace breaks the run.
#' @noRd
source_passage_hits <- function(passage, hits, width, shown) {
  if (!shown || !length(hits)) return(NULL)
  s <- passage$intervals
  starts <- c(TRUE, s$first[-1L] != s$last[-nrow(s)] + 1L |
                     s$view_first[-1L] != s$view_last[-nrow(s)] + 1L)
  ends <- c(starts[-1L], TRUE)
  left <- s$first[starts]
  right <- s$last[ends] - pmax.int(0L, s$view_last[ends] - shown) - (width - 1L)
  from <- findInterval(left - 1L, hits) + 1L
  to <- findInterval(right, hits)
  keep <- to >= from
  if (!any(keep)) return(NULL)
  ix <- sequence(to[keep] - from[keep] + 1L, from[keep])
  first <- hits[ix]
  data.frame(passage_id = passage$passage_id, chunk_id = passage$chunk_id,
             first = first, last = first + (width - 1L),
             overlap = s$overlap[findInterval(first, s$first)], stringsAsFactors = FALSE)
}

#' @noRd
source_index <- function(x) {
  is.numeric(x) && length(x) == 1L && is.null(dim(x)) && is.finite(x) &&
    x > 0 && x <= .Machine$integer.max && x == floor(x)
}

#' @noRd
source_check_reference <- function(rows, reference) {
  if (is.data.frame(reference) && nrow(reference) == 1L &&
      !anyDuplicated(names(reference)) && all(names(rows) %in% names(reference)) &&
      source_index(reference$first) && source_index(reference$chunk_id)) {
    row <- rows[rows$first == reference$first & rows$chunk_id == reference$chunk_id, , drop = FALSE]
    if (nrow(row) == 1L && all(vapply(names(row), function(k) {
      identical(row[[k]], reference[[k]])
    }, logical(1)))) return(row)
  }
  gr_abort("This reference does not identify an exact, visible match in this preparation.",
           class = "gr_stale_source")
}

#' @rdname gr_prepare_sources
#' @export
gr_locate_quote <- function(sources, source, quote, chunk_id = NULL, first = NULL,
                            reference = NULL, mode = c("current", "snapshot"), answer = NULL) {
  whole_args()
  mode <- match.arg(mode)
  x <- source_lookup(sources, source, mode)
  if (!is_nonblank(quote) || !validUTF8(enc2utf8(quote)) ||
      (!is.null(chunk_id) && !source_index(chunk_id)) ||
      (!is.null(first) && !source_index(first))) {
    gr_abort("Use a nonblank quote and positive whole numbers for locations.",
             class = "gr_bad_setting")
  }
  map <- x$saved$chunks$extra$source_map
  shown <- source_view_bytes(x$saved$chunks, answer)
  needle <- charToRaw(enc2utf8(quote))
  hits <- source_hits(x$saved$text, needle)
  passages <- x$item$passages
  matches <- lapply(seq_along(passages), function(i) {
    source_passage_hits(passages[[i]], hits, length(needle), shown[i])
  })
  empty <- data.frame(passage_id = character(), chunk_id = integer(), first = integer(),
                      last = integer(), overlap = logical())
  found <- do.call(rbind, c(list(empty), matches))
  n <- nrow(found)
  rows <- data.frame(source_id = rep(map$source_id, n), revision = rep(map$revision, n),
                     prepared = rep(map$prepared, n), representation = rep(map$representation, n),
                     found, stringsAsFactors = FALSE)
  incomplete <- any(shown < nchar(enc2utf8(x$saved$chunks$chunks$text), type = "bytes")) ||
    any(!hits %in% found$first)
  possible <- length(hits)
  if (!is.null(chunk_id)) {
    rows <- rows[rows$chunk_id == chunk_id, , drop = FALSE]
    if (nrow(rows) && possible > 1L) {
      passage <- passages[[match(chunk_id, x$saved$chunks$chunks$chunk_id)]]
      possible <- nrow(source_passage_hits(passage, hits, length(needle), Inf))
    }
  }
  if (!is.null(first)) rows <- rows[rows$first == first, , drop = FALSE]
  if (!is.null(reference)) rows <- source_check_reference(rows, reference)
  distinct <- length(unique(rows$first))
  status <- if (distinct > 1L) "ambiguous"
            else if (distinct && (!is.null(first) || !is.null(reference) ||
                                  possible == 1L)) "located"
            else if (incomplete) "incomplete"
            else "not_found"
  rownames(rows) <- NULL
  attr(rows, "status") <- status
  attr(rows, "incomplete") <- incomplete
  attr(rows, "mode") <- mode
  rows
}
