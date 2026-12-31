# doc-segment-core.R: AXIS 2 machinery. The chunk object and shared packing
# logic.
#
# WHY THIS FILE EXISTS
# The old repository had three chunkers (`chunk_text_naive`, `chunk_text_semantic`,
# `chunk_text_minimal`) with copy-pasted, subtly divergent logic and no shared
# guarantees:
#
#   * `chunk_text_semantic()` did `for (i in 2:length(paragraphs))`. With one
#     paragraph that is `c(2, 1)`, so `paragraphs[2]` is NA and the function died
#     with "missing value where TRUE/FALSE needed". That was the DEFAULT
#     code path, because `answer_question()`'s default mode vector includes
#     "Semantic".
#   * `chunk_text_semantic()` never enforced its own token limit: an oversized
#     paragraph was emitted whole, 50x over the cap.
#   * `chunk_text_naive()` returned `NULL` (not `character(0)`) when nothing
#     survived, and `parse_text()` cached and returned that NULL.
#   * `chunk_text_minimal()` split on the literal "\n\n" while the others split
#     on `\n{2,}`, so identical documents chunked differently depending on which
#     code path reached them.
#   * All three divided by a caller-supplied limit with no guard: a zero limit
#     produced `ceiling(n/0) = Inf` and a negative limit produced negative group
#     indices, which `split()` orders ascending. The document then reached the
#     model BACKWARDS in blocks.
#   * None supported overlap, none carried provenance, none reported anything.
#
# Everything here funnels through `new_chunks()`, which enforces the shape
# invariants once: non-empty, ordered, provenance-carrying and reportable. The
# TOKEN CAP is enforced separately, by `gr_segment()`, after the segmenter
# returns, so a registered segmenter that ignores the cap is corrected rather
# than trusted.

#' Build a `gr_chunks`, the object every segmenter must return
#'
#' Exported because it is part of the extension API: [gr_segment()] rejects
#' anything that does not inherit `"gr_chunks"`, so a custom segmenter
#' registered with [gr_register_segmenter()] cannot be written without this.
#' Using it also gets you the shared invariants for free (blank units dropped,
#' `chunk_id` assigned in order, tokens and characters measured, provenance
#' recycled to match), so your segmenter behaves like the built-ins wherever
#' the rest of the package touches it.
#'
#' `new_chunks()` does not enforce the token cap. [gr_segment()] checks it after your
#' function returns and re-splits anything oversized, so a segmenter that
#' ignores `spec$max_tokens` produces a warning and correct chunks rather than
#' an HTTP 400.
#'
#' @param text Character vector of chunk texts. Blank entries are dropped.
#' @param method Your segmenter's name. Record a fallback here if you took one
#'   (`"semantic->paragraph"`); [gr_chunk_stats()] surfaces it.
#' @param spec The `gr_segment_spec` passed to your segmenter.
#' @param page,section,block_id Provenance, one value per chunk or one recycled
#'   value. Leave as `NA` rather than guessing: wrong provenance sends a reader
#'   to the wrong page with full confidence.
#' @param extra Named list of segmenter-specific detail, kept on `$extra`.
#' @param source_text For a segmenter that puts text a model wrote into a
#'   chunk (a context line, a rewrite): the document text each chunk was made
#'   from, one value per chunk or one recycled value. It becomes the
#'   `source_text` column, which is what quotes from the chunk are checked
#'   against. `NA`, or leaving it out, says the chunk's `text` is the
#'   document's own.
#' @return A [gr_chunks].
#' @seealso [gr_register_segmenter()], [gr_chunks], [gr_segment()],
#'   [gr_chunk_stats()], [new_answer()],
#'   `vignette("extending")`, section "Cutting text up: segmenters"
#' @family segmentation functions
#' @export
#' @examples
#' # One chunk per bullet, with the source block recorded.
#' doc <- gr_ingest("Findings:\n\n- Revenue rose.\n- Costs fell.\n- Margin widened.")
#' ch <- new_chunks(trimws(strsplit(doc$text, "\n(?=-)", perl = TRUE)[[1]]),
#'                  method = "by_bullet", spec = gr_segment_spec(max_tokens = 100),
#'                  block_id = 1L)
#' gr_chunk_stats(ch)
new_chunks <- function(text, method, spec, page = NA_integer_, section = NA_character_,
                       block_id = NA_integer_, extra = list(), source_text = NULL) {
  whole_args()
  text <- vapply(text %||% character(0), as_chr1, character(1), USE.NAMES = FALSE)
  keep <- has_content(text)
  text <- text[keep]
  rep_to <- function(v) {
    v <- if (length(v) == 1L) rep(v, length(keep)) else v
    if (length(v) != length(keep)) v <- rep(v, length.out = length(keep))
    v[keep]
  }
  n <- length(text)
  df <- data.frame(
    chunk_id = seq_len(n),
    text = text,
    tokens = if (n) hr_count_tokens(text) else integer(0),
    chars = if (n) nchar(text) else integer(0),
    page = rep_to(page),
    section = rep_to(section),
    block_id = rep_to(block_id),
    stringsAsFactors = FALSE
  )
  # Only when given, so a chunk set whose text is all the document's own looks
  # as it always has. as.character(): an all-NA vector is logical.
  if (!is.null(source_text)) df$source_text <- as.character(rep_to(source_text))
  structure(list(chunks = df, method = method, spec = spec, extra = extra),
            class = "gr_chunks")
}

#' Greedy packing of units into chunks under a token cap, with optional overlap.
#'
#' Shared by every segmenter, so overlap, minimum size and the hard cap behave
#' identically no matter which segmentation strategy you pick.
#'
#' Besides the text and its provenance, `span` gives, for each chunk, the first
#' and last of the caller's `units` it was packed from (overlap carried in from
#' the chunk before is not counted), for a segmenter that has to say where a
#' chunk came from in terms the provenance columns cannot hold. The provenance
#' itself does count the overlap: a chunk that opens with a sentence carried
#' from page 3 is not wholly from page 4. So does `opens` in `span`, the first
#' unit the chunk holds text of.
#'
#' `overlap_room` says whether a unit over the cap is cut into pieces that
#' leave room for the overlap tail (the default) or into pieces that fill the
#' cap, which leaves no overlap between them.
#'
#' `tight` says, for each unit, that it follows the one before with no space
#' between them (see tight_units()), so the two are joined with none.
#' @noRd
pack_units <- function(units, max_tokens, overlap_tokens = 0L, min_tokens = 0L,
                       joiner = "\n\n", meta = NULL, can_split = TRUE, balanced = FALSE,
                       runt_forward = FALSE, overlap_room = TRUE, source = NULL, tight = NULL) {
  if (isTRUE(balanced)) {
    return(pack_units_balanced(units, max_tokens, overlap_tokens, min_tokens, joiner, meta,
                               can_split, runt_forward, tight))
  }
  tight <- tight %||% logical(length(units))
  units <- vapply(units %||% character(0), as_chr1, character(1), USE.NAMES = FALSE)
  keep <- has_content(units)
  units <- units[keep]
  tight <- tight[keep]
  origin <- which(keep)
  if (!is.null(meta)) meta <- meta[keep, , drop = FALSE]
  if (!length(units)) {
    return(list(text = character(0), meta = meta[0, , drop = FALSE],
                span = data.frame(first = integer(0), last = integer(0), opens = integer(0))))
  }
  max_tokens <- as.integer(clamp(max_tokens, 16, Inf))
  overlap_tokens <- as.integer(clamp(overlap_tokens, 0, max_tokens - 1L))
  min_tokens <- as.integer(clamp(min_tokens, 0, max_tokens))

  # Any single unit that exceeds the cap is hard-split first, so the packer only
  # ever deals with units that can fit. `can_split = FALSE` (used by the `page`
  # segmenter, where a chunk boundary is semantically meaningful) keeps the unit
  # whole but reports the overflow instead of silently emitting it.
  exploded <- list(); emeta <- list(); eorigin <- integer(0); etight <- logical(0)
  utk <- hr_count_tokens(units)
  for (i in seq_along(units)) {
    tks <- utk[i]
    if (tks <= max_tokens || !can_split) {
      exploded[[length(exploded) + 1L]] <- units[i]
      emeta[[length(emeta) + 1L]] <- if (is.null(meta)) NULL else meta[i, , drop = FALSE]
      eorigin <- c(eorigin, origin[i]); etight <- c(etight, tight[i])
    } else {
      # hard_split() fills each piece to the cap, and the overlap tail is
      # trimmed to what still fits beside the next unit, so full pieces left
      # no room and the overlap asked for was dropped between them. Cut the
      # pieces short by the overlap, but never under half the cap. With no
      # overlap this is the cap itself. `overlap_room = FALSE` cuts at the cap
      # as before.
      room <- max_tokens
      if (isTRUE(overlap_room)) room <- max(max_tokens - overlap_tokens, max_tokens %/% 2L)
      parts <- hard_split(units[i], room, keep_lines = isTRUE(overlap_room))
      etight <- c(etight, tight[i], tight_units(units[i], parts)[-1L])
      for (p in parts) {
        exploded[[length(exploded) + 1L]] <- p
        emeta[[length(emeta) + 1L]] <- if (is.null(meta)) NULL else meta[i, , drop = FALSE]
        eorigin <- c(eorigin, origin[i])
      }
    }
  }
  units <- unlist(exploded, use.names = FALSE)
  origin <- eorigin
  tight <- etight
  # Only the source pilot asks for locations. Keep the split pieces'
  # positions here, before origin is reduced to a block range per chunk.
  if (!is.null(source)) {
    locations <- source_unit_index(source, units, origin)
    intervals <- list()
  }
  meta <- if (is.null(meta)) NULL else do.call(rbind, emeta)
  utk <- hr_count_tokens(units)

  out <- character(0); own <- character(0); out_meta <- list(); out_span <- list()
  buf <- character(0); buf_tokens <- 0L; buf_start <- 1L
  # `from[k]` is the earliest unit `buf[k]` holds text of. `carried` says that
  # buf[1] is the overlap tail copied from the chunk before, which is not this
  # chunk's own text: a runt merged backward takes only its own text (`own`),
  # because its host already ends with that tail.
  from <- integer(0); carried <- FALSE
  # Which of `buf` are joined with no space, and the same for the first new
  # unit of each chunk, which a runt merged backward starts with.
  buf_tight <- logical(0); out_tight <- logical(0)
  flush <- function(end_idx) {
    if (!length(buf)) return(invisible(NULL))
    k <- length(out) + 1L
    end <- max(end_idx, buf_start)
    out[[k]] <<- join_units(buf, buf_tight, joiner)
    own[[k]] <<- if (carried) join_units(buf[-1L], buf_tight[-1L], joiner) else out[[k]]
    out_tight[k] <<- tight[buf_start]
    # `lst[[k]] <- NULL` DELETES rather than appends, so with no meta the list
    # never grew and the runt-merge loop below indexed past its end. Store a
    # placeholder so positions stay aligned with `out`. The provenance runs
    # from the first unit the carried tail came from, not from the first new
    # unit: leaving the tail out made a chunk that opens on page 3 and runs on
    # to page 4 claim page 4, where meta_over() says NA.
    out_meta[[k]] <<- if (is.null(meta)) NA else meta_over(meta, from[1L], end)
    out_span[[k]] <<- origin[c(buf_start, end, from[1L])]
    if (!is.null(source)) {
      intervals[[k]] <<- source_chunk_intervals(
        locations, buf_start, end, out[[k]], if (carried) buf[1L] else "",
        if (carried) intervals[[k - 1L]])
    }
    invisible(NULL)
  }
  i <- 1L
  repeat {
    done <- i > length(units)
    if (length(buf) && (done || buf_tokens + utk[i] > max_tokens)) {
      # The running sum bounds the joined text's count only for a tokenizer
      # that never counts two texts joined as more than the two apart. 'chars'
      # does (it counts the joiner), and so may a custom one; a chunk packed on
      # the sum then went over the cap and was re-cut by gr_segment(), losing
      # its overlap. Measure the chunk once as it is finished and hand back
      # trailing units until it fits. For the default tokenizer this never
      # fires, and it costs one count per chunk.
      while (length(buf) > carried + 1L &&
             hr_count_tokens(join_units(buf, buf_tight, joiner)) > max_tokens) {
        buf <- buf[-length(buf)]; from <- from[-length(from)]
        buf_tight <- buf_tight[-length(buf_tight)]
        i <- i - 1L; done <- FALSE
      }
      flush(i - 1L)
      if (done) break
      tks <- utk[i]
      buf_prev <- buf; from_prev <- from; tight_prev <- buf_tight
      buf <- character(0); from <- integer(0); buf_tight <- logical(0); carried <- FALSE; buf_tokens <- 0L
      # Carry the tail of the finished chunk forward as overlap context.
      if (overlap_tokens > 0L) {
        # Trim the carried-over tail so tail + the incoming unit still fits.
        # Without this the chunk could reach 2 * max_tokens - 1, and the
        # cap-enforcement pass in gr_segment() would then re-cut it on token
        # boundaries and shred the very overlap this is here to create.
        # Measured joined to the unit, for the same reason as above.
        joined <- join_units(buf_prev, tight_prev, joiner)
        want <- min(overlap_tokens, max(max_tokens - tks, 0L))
        tail_of <- function(n) if (n > 0L) tail_gap(tail_by_tokens(joined, n), joined, joiner) else ""
        tail_txt <- tail_of(want)
        while (nzchar(tail_txt)) {
          excess <- hr_count_tokens(join_units(c(tail_txt, units[i]), c(FALSE, tight[i]), joiner)) -
            max_tokens
          if (excess <= 0L) break
          want <- want - excess
          tail_txt <- tail_of(want)
        }
        if (nzchar(tail_txt)) {
          buf <- tail_txt; from <- from_prev[tail_start(buf_prev, tail_txt)]; carried <- TRUE
          buf_tight <- FALSE
          buf_tokens <- hr_count_tokens(tail_txt)
        }
      }
      buf_start <- i
    }
    if (done) break
    if (!length(buf)) buf_start <- i
    buf <- c(buf, units[i]); from <- c(from, i); buf_tight <- c(buf_tight, tight[i])
    buf_tokens <- buf_tokens + utk[i]
    i <- i + 1L
  }

  # Merge runt chunks forward so a stray one-line paragraph does not become its
  # own API call.
  if (min_tokens > 0L && length(out) > 1L) {
    merged <- character(0); mmeta <- list(); mspan <- list(); mown <- character(0)
    mtight <- logical(0)
    for (j in seq_along(out)) {
      tks <- hr_count_tokens(out[[j]])
      # Measure the JOINED text, not the sum of the two counts. Every estimate
      # carries a fixed per-call allowance, so adding two counts double-counts
      # it and reported a merge as over-cap when the merged text fit. Runts
      # that could have been absorbed became their own billed API call.
      # Only the runt's OWN text joins its host: it opens with an overlap tail
      # copied from the end of the host, and merging that too put the same
      # sentences twice in a row inside one chunk, and any reader that tallies
      # or lists what it finds counted them twice.
      glue <- function(a) join_units(c(a, own[[j]]), c(FALSE, out_tight[j]), joiner)
      cand <- if (length(merged)) glue(merged[[length(merged)]]) else ""
      if (length(merged) && tks < min_tokens && hr_count_tokens(cand) <= max_tokens) {
        merged[[length(merged)]] <- cand
        mown[[length(merged)]] <- glue(mown[[length(merged)]])
        # The absorbed runt's provenance has to be folded in too. Keeping only
        # the host chunk's meta made the merged chunk claim a page it now only
        # partly comes from: the same lie, arrived at from the other side.
        mmeta[[length(merged)]] <- combine_meta(mmeta[[length(merged)]],
                                                if (j <= length(out_meta)) out_meta[[j]] else NA)
        mspan[[length(merged)]] <- c(mspan[[length(merged)]][1], out_span[[j]][2],
                                      mspan[[length(merged)]][3])
      } else {
        merged[[length(merged) + 1L]] <- out[[j]]
        mown[[length(merged)]] <- own[[j]]
        mtight[length(merged)] <- out_tight[j]
        mmeta[[length(merged)]] <- if (j <= length(out_meta)) out_meta[[j]] else NA
        mspan[[length(merged)]] <- out_span[[j]]
      }
    }
    # runt_merge = "both": the first chunk has no chunk before it, so a runt
    # there was never merged. It is merged forward, into the start of the
    # second, when the two fit the cap. Only the second's own text follows
    # it: the overlap the second opens with is the runt's own end.
    if (isTRUE(runt_forward) && length(merged) > 1L &&
        hr_count_tokens(merged[[1]]) < min_tokens) {
      cand <- join_units(c(merged[[1]], mown[[2]]), c(FALSE, mtight[2]), joiner)
      if (hr_count_tokens(cand) <= max_tokens) {
        merged[[2]] <- cand
        mmeta[[2]] <- combine_meta(mmeta[[1]], mmeta[[2]])
        mspan[[2]] <- c(mspan[[1]][1], mspan[[2]][2], mspan[[1]][3])
        merged <- merged[-1L]; mmeta <- mmeta[-1L]; mspan <- mspan[-1L]
      }
    }
    out <- merged; out_meta <- mmeta; out_span <- mspan
  }
  out <- unlist(out, use.names = FALSE) %||% character(0)
  keep_meta <- Filter(function(m) is.data.frame(m), out_meta)
  meta_out <- if (is.null(meta) || !length(keep_meta)) NULL else do.call(rbind, keep_meta)
  # Provenance is worse than useless when it is off by one: a chunk that claims
  # to come from page 4 when it came from page 7 sends the reader to the wrong
  # place with full confidence. If the rows and the chunks ever disagree, drop
  # the provenance rather than emit a plausible-looking lie.
  if (!is.null(meta_out) && nrow(meta_out) != length(out)) meta_out <- NULL
  span <- data.frame(first = vapply(out_span, `[`, integer(1), 1L),
                     last = vapply(out_span, `[`, integer(1), 2L),
                     opens = vapply(out_span, `[`, integer(1), 3L))
  result <- list(text = out, meta = meta_out, span = span)
  if (!is.null(source)) result$intervals <- intervals
  result
}

#' pack_units() under packing = "balanced".
#'
#' The greedy packer fills each chunk to the cap and leaves the remainder in
#' the last, so 1,250 tokens under a 500 cap become 500, 500 and 250. This
#' keeps the number of chunks the greedy packer makes, k, and evens their
#' sizes: units are cut into k runs at the unit boundaries nearest to each
#' k-th of the total, and each run is one chunk. When one of those runs does
#' not fit the cap, the runs come from balanced_min_max_ends() instead, and
#' are kept only when their sizes are closer together than the greedy
#' chunks'. With overlap, each chunk after the first opens with the tail of
#' the one before when it still fits, as the greedy packer does. When a unit
#' had to be split for the cap, or no k runs fit, the greedy chunks are kept.
#' @noRd
pack_units_balanced <- function(units, max_tokens, overlap_tokens, min_tokens, joiner, meta,
                                can_split, runt_forward, tight = NULL) {
  base <- pack_units(units, max_tokens, overlap_tokens, min_tokens, joiner = joiner,
                     meta = meta, can_split = can_split, runt_forward = runt_forward,
                     tight = tight)
  k <- length(base$text)
  if (k <= 1L) return(base)
  max_tokens <- as.integer(clamp(max_tokens, 16, Inf))
  u <- vapply(units %||% character(0), as_chr1, character(1), USE.NAMES = FALSE)
  keep <- has_content(u)
  origin <- which(keep)
  u <- u[keep]
  tight <- (tight %||% logical(length(keep)))[keep]
  m <- if (is.null(meta)) NULL else meta[keep, , drop = FALSE]
  utk <- hr_count_tokens(u)
  if (any(utk > max_tokens) || length(u) < k) return(base)
  overlap_tokens <- as.integer(clamp(overlap_tokens, 0, max_tokens - 1L))
  # The chunks for runs that end at `ends`, or NULL when a run does not fit.
  build <- function(ends) {
    if (is.null(ends)) return(NULL)
    starts <- c(1L, utils::head(ends, -1L) + 1L)
    own <- vapply(seq_len(k), function(g) {
      join_units(u[starts[g]:ends[g]], tight[starts[g]:ends[g]], joiner)
    }, character(1))
    if (any(hr_count_tokens(own) > max_tokens)) return(NULL)
    text <- own
    from <- starts
    if (overlap_tokens > 0L) {
      for (g in seq_len(k)[-1L]) {
        opened <- function(tail_txt) join_units(c(tail_txt, own[g]), c(FALSE, tight[starts[g]]), joiner)
        want <- min(overlap_tokens, max(max_tokens - hr_count_tokens(own[g]), 0L))
        tail_of <- function(n) {
          if (n > 0L) tail_gap(tail_by_tokens(own[g - 1L], n), own[g - 1L], joiner) else ""
        }
        tail_txt <- tail_of(want)
        while (nzchar(tail_txt) && hr_count_tokens(opened(tail_txt)) > max_tokens) {
          want <- want - 1L
          tail_txt <- tail_of(want)
        }
        if (nzchar(tail_txt)) {
          text[g] <- opened(tail_txt)
          # Provenance runs from the first unit the tail reaches back into, as
          # in pack_units(): a tail longer than the last unit of the run before
          # carries text from the units ahead of it, which may be another page.
          run <- starts[g - 1L]:ends[g - 1L]
          from[g] <- run[tail_start(u[run], tail_txt)]
        }
      }
    }
    out_meta <- if (is.null(m)) NULL else
      do.call(rbind, lapply(seq_len(k), function(g) meta_over(m, from[g], ends[g])))
    list(text = text, meta = out_meta,
         span = data.frame(first = origin[starts], last = origin[ends], opens = origin[from]))
  }
  out <- build(balanced_nearest_ends(utk, k))
  if (!is.null(out)) return(out)
  out <- build(balanced_min_max_ends(utk, k))
  spread <- function(x) diff(range(hr_count_tokens(x$text)))
  if (!is.null(out) && spread(out) < spread(base)) out else base
}

#' Where k runs of units end when each cut is the unit boundary nearest to
#' its share of the total tokens.
#'
#' The cut after run g is the boundary nearest to g/k of the total, kept in
#' order and leaving each run at least one unit. NULL when no such cut is
#' left.
#' @noRd
balanced_nearest_ends <- function(utk, k) {
  # In doubles: tokens times chunks passes the integer range on a long text.
  utk <- as.numeric(utk)
  cum <- cumsum(utk)
  ends <- integer(0)
  for (g in seq_len(k - 1L)) {
    lo <- if (length(ends)) ends[length(ends)] + 1L else 1L
    hi <- length(utk) - (k - g)
    if (lo > hi) return(NULL)
    cand <- lo:hi
    ends <- c(ends, cand[which.min(abs(cum[cand] - g * cum[length(cum)] / k))])
  }
  c(ends, length(utk))
}

#' Where k runs of units end when the largest run is as small as it can be.
#'
#' The cuts at the nearest share of the total can leave one run over the cap
#' when units are large next to it, so the greedy chunks were kept, last
#' chunk short and all. This finds the smallest size, by the units' summed
#' counts, at which filling runs in order makes at most k of them (a binary
#' search: the number of runs only falls as the size grows), then splits the
#' largest run that holds two or more units until there are k. Splitting
#' never makes the largest run larger. NULL when the units cannot make k
#' runs.
#' @noRd
balanced_min_max_ends <- function(utk, k) {
  n <- length(utk)
  if (n < k) return(NULL)
  utk <- as.numeric(utk)
  fill <- function(cap) {
    ends <- integer(0); run <- 0
    for (i in seq_len(n)) {
      if (run > 0 && run + utk[i] > cap) { ends <- c(ends, i - 1L); run <- 0 }
      run <- run + utk[i]
    }
    c(ends, n)
  }
  lo <- max(utk); hi <- sum(utk)
  while (lo < hi) {
    mid <- (lo + hi) %/% 2
    if (length(fill(mid)) <= k) hi <- mid else lo <- mid + 1
  }
  ends <- fill(lo)
  cum <- c(0, cumsum(utk))
  while (length(ends) < k) {
    starts <- c(1L, utils::head(ends, -1L) + 1L)
    size <- cum[ends + 1L] - cum[starts]
    size[ends == starts] <- -Inf
    g <- which.max(size)
    cand <- starts[g]:(ends[g] - 1L)
    cut <- cand[which.min(abs(cum[cand + 1L] - cum[starts[g]] - size[g] / 2))]
    ends <- sort(c(ends, cut))
  }
  ends
}

#' Units joined with `joiner`, but with nothing before a unit that is `tight`.
#' @noRd
join_units <- function(units, tight, joiner) {
  if (!any(tight[-1L])) return(paste(units, collapse = joiner))
  sep <- ifelse(tight, "", joiner)
  sep[1L] <- ""
  paste0(sep, units, collapse = "")
}

#' The overlap tail of `text` with the space it needs before the unit after it.
#'
#' With `joiner = ""` each unit holds its own separator, and the tail is cut
#' without the white space `text` ended with, so its last word would run into
#' the next one. Where `text` ended in none, as in a number cut after its
#' decimal point, the tail gets none.
#' @noRd
tail_gap <- function(tail_txt, text, joiner) {
  if (nzchar(joiner) || !nzchar(tail_txt)) return(tail_txt)
  spaced <- function(x) grepl("[[:space:]]$", x)
  if (spaced(text) && !spaced(tail_txt)) paste0(tail_txt, " ") else tail_txt
}

#' Which of `units`, cut from `text` in order with only white space dropped
#' between them, follow the one before with no space in the text.
#'
#' Chinese and Japanese put no space after a sentence, so joining two of their
#' sentences with one wrote text the document does not have, and a quotation
#' copied from the document across that point was not found in the chunk. The
#' units are placed by counting the characters that are not white space. All
#' `FALSE` for a text in no script written without spaces, or where the counts
#' do not agree.
#' @noRd
tight_units <- function(text, units) {
  n <- length(units)
  out <- logical(n)
  text <- as_chr1(text)
  if (n < 2L || !validUTF8(text)) return(out)
  text <- mark_utf8(text)
  if (!grepl(.gr_unspaced_script, text, perl = TRUE)) return(out)
  ends <- cumsum(nchar(gsub("[[:space:]]+", "", units)))
  solid <- which(!grepl("^[[:space:]]$", strsplit(text, "", fixed = TRUE)[[1]]))
  if (ends[n] != length(solid)) return(out)
  cut <- ends[-n]
  inside <- cut > 0L & cut < length(solid)
  out[-1L][inside] <- solid[cut[inside] + 1L] - solid[cut[inside]] == 1L
  out
}

#' The first of `units` that the overlap tail cut from the end of their joined
#' text reaches back into. Counted in bytes that are not white space, which neither
#' the joiner nor the cut changes.
#' @noRd
tail_start <- function(units, tail_txt) {
  need <- source_width(tail_txt)
  k <- length(units); have <- source_width(units[k])
  while (k > 1L && have < need) { k <- k - 1L; have <- have + source_width(units[k]) }
  k
}

#' Provenance for a chunk built from units `from:to`.
#'
#' A chunk that packs three paragraphs from two pages used to report the FIRST
#' one's page, which is right for the opening sentence and wrong for everything
#' after it. It is wrong in the most expensive way, because a citation that
#' names a specific page is checked by turning to that page. Where the units
#' agree the value stands; where they do not, the honest answer is that this
#' chunk is not from one page, and `NA` says so.
#'
#' The precise answer, which page a particular QUOTE is on, needs the quote,
#' and is resolved later by `resolve_evidence_pages()`. This is the fallback for
#' everything that has no quote to work from.
#' @noRd
meta_over <- function(meta, from, to) {
  row <- meta[from, , drop = FALSE]
  if (to <= from) return(row)
  span <- meta[from:to, , drop = FALSE]
  for (nm in names(row)) {
    v <- span[[nm]]
    u <- unique(v[!is.na(v)])
    if (length(u) > 1L) row[[nm]] <- NA
  }
  row
}

#' @noRd
combine_meta <- function(a, b) {
  if (!is.data.frame(a)) return(if (is.data.frame(b)) b else a)
  if (!is.data.frame(b)) return(a)
  for (nm in intersect(names(a), names(b))) {
    if (!identical(a[[nm]], b[[nm]])) a[[nm]] <- NA
  }
  a
}

#' Split one oversized unit at the best available boundary.
#'
#' Tries sentences, then words, then characters. The character level is what
#' makes the cap enforceable for text with no usable whitespace. Never divides by
#' a non-positive number, and always makes progress, so it cannot loop forever or
#' reverse the text.
#'
#' Every piece fits the cap as measured. A word still over the cap on its own
#' (a base64 blob, a long URL) goes down to characters; the old version gave it
#' back alone and whole whenever its sentence had other words. And a piece
#' packed on the sum of its parts' counts is checked as joined: the sum bounds
#' the joined count only for a tokenizer that never counts two texts joined as
#' more than the two apart, and 'chars' counts the joining spaces. Either way
#' gr_segment() ran this once and passed what came back, over the cap.
#'
#' Pieces are packed on the count of the joined text (`pack = "joined"`).
#' Packing on the sum of the parts' counts filled a piece of words to under a
#' third of the cap with the default tokenizer, which rounds every word up: a
#' page of list lines or table rows with no sentence ends became about three
#' times as many chunks as it needed. `pack = "sum"` keeps that earlier
#' packing so the two can be compared.
#' @noRd
hard_split <- function(text, max_tokens, pack = c("joined", "sum"), keep_lines = TRUE) {
  pack <- match.arg(pack)
  text <- as_chr1(text)
  max_tokens <- as.integer(clamp(max_tokens, 16, Inf))
  if (hr_count_tokens(text) <= max_tokens) return(text)

  # A unit still too large on its own. Word granularity first; if the unit has
  # no usable whitespace (base64, a data URI, a long URL, a CJK run, a
  # minified line) fall through to CHARACTERS. Without that last resort the
  # token cap was unenforceable: hard_split returned the oversized text
  # unchanged and gr_segment's "enforcement" pass re-ran the same function
  # and got the same result back.
  split_one <- function(u) {
    w <- words_of(u)
    if (length(w) <= 1L) return(split_by_budget(strsplit(u, "", fixed = TRUE)[[1]], "", max_tokens))
    pieces <- split_by_budget(w, " ", max_tokens)
    big <- hr_count_tokens(pieces) > max_tokens
    if (!any(big)) return(pieces)
    unlist(lapply(seq_along(pieces), function(k) if (big[k]) split_one(pieces[k]) else pieces[k]),
           use.names = FALSE)
  }
  # The longest run of units that fits the cap as joined, then the next. A
  # unit over the cap on its own goes to split_one().
  emit_joined <- function(units, joiner, tight = logical(length(units))) {
    out <- list(); pos <- 1L; n <- length(units)
    while (pos <= n) {
      run <- function(m) {
        ix <- pos:(pos + m - 1L)
        join_units(units[ix], tight[ix], joiner)
      }
      k <- longest_fit(n - pos + 1L, function(m) hr_count_tokens(run(m)) <= max_tokens)
      if (k < 1L) {
        out[[length(out) + 1L]] <- split_one(units[pos])
        pos <- pos + 1L
        next
      }
      out[[length(out) + 1L]] <- run(k)
      pos <- pos + k
    }
    out <- unlist(out, use.names = FALSE)
    out[has_content(out)]
  }
  emit_sum <- function(units, joiner, tight = logical(length(units))) {
    ut <- hr_count_tokens(units)
    out <- list(); buf <- integer(0); tks <- 0L
    joined <- function(ix) join_units(units[ix], tight[ix], joiner)
    # Emit the buffer, or when it measures over the cap joined, the longest
    # leading run of it that fits; the rest stays buffered for the next piece,
    # so a tokenizer that counts joiners costs a unit per piece, not a runt.
    close_some <- function() {
      piece <- joined(buf)
      n <- if (hr_count_tokens(piece) <= max_tokens) length(buf) else
        max(longest_fit(length(buf), function(m)
          hr_count_tokens(joined(buf[seq_len(m)])) <= max_tokens), 1L)
      out[[length(out) + 1L]] <<- if (n == length(buf)) piece else joined(buf[seq_len(n)])
      buf <<- buf[-seq_len(n)]; tks <<- sum(ut[buf])
      invisible(NULL)
    }
    for (k in seq_along(units)) {
      while (length(buf) && tks + ut[k] > max_tokens) close_some()
      if (ut[k] > max_tokens) {
        out[[length(out) + 1L]] <- split_one(units[k])
        next
      }
      buf <- c(buf, k); tks <- tks + ut[k]
    }
    while (length(buf)) close_some()
    out <- unlist(out, use.names = FALSE)
    out[has_content(out)]
  }

  emit <- if (identical(pack, "sum")) emit_sum else emit_joined
  s <- sentences_of(text)
  if (length(s) > 1L) return(emit(s, " ", tight_units(text, s)))
  # Keep rows when they meet the same 80% fill target as word packing.
  # The legacy overlap and sum modes retain their original cuts.
  if (keep_lines && pack == "joined" && grepl("\n", text, fixed = TRUE)) {
    lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
    pieces <- emit_joined(lines, "\n")
    if (length(pieces) && all(hr_count_tokens(utils::head(pieces, -1L)) >= 0.8 * max_tokens)) {
      return(pieces)
    }
  }
  emit(words_of(text), " ")
}

#' The largest `k` in `1:n` for which `ok(k)` holds, where `ok` holds up to
#' some point and fails after it (a longer run of text counts more tokens).
#'
#' Doubles `k` until `ok` fails, then bisects, so it costs O(log k) calls
#' rather than the k of growing a run one unit at a time. That approach
#' re-counted the whole run at each step, so it was quadratic. The answer
#' always passed `ok()` itself, so a tokenizer that is not quite monotone can
#' cost length, never the cap. 0 when `ok(1)` fails.
#' @noRd
longest_fit <- function(n, ok) {
  n <- as.integer(n)
  if (is.na(n) || n < 1L || !ok(1L)) return(0L)
  lo <- 1L; hi <- 2L
  while (hi <= n && ok(hi)) { lo <- hi; hi <- hi * 2L }
  hi <- min(hi - 1L, n)
  while (lo < hi) {
    mid <- (lo + hi + 1L) %/% 2L
    if (ok(mid)) lo <- mid else hi <- mid - 1L
  }
  lo
}

#' Greedily pack atomic units into groups that each fit the token budget.
#'
#' Unlike the fixed-stride slicing it replaces, this measures each group as
#' joined, so a group can never exceed `max_tokens` however the units
#' tokenize. A single unit that still does not fit is emitted alone. At
#' character granularity that means one character, which always fits. Each
#' group is found by longest_fit(), not by re-measuring after every unit, so a
#' blob split into characters costs O(n log n), not O(n^2).
#' @noRd
split_by_budget <- function(units, joiner, max_tokens) {
  units <- units[nzchar(units)]
  if (!length(units)) return(character(0))
  out <- list(); pos <- 1L; n <- length(units)
  while (pos <= n) {
    k <- longest_fit(n - pos + 1L, function(m)
      hr_count_tokens(paste(units[pos:(pos + m - 1L)], collapse = joiner)) <= max_tokens)
    k <- max(k, 1L)
    out[[length(out) + 1L]] <- paste(units[pos:(pos + k - 1L)], collapse = joiner)
    pos <- pos + k
  }
  out <- unlist(out, use.names = FALSE)
  out[nzchar(out)]
}

#' Scripts written without spaces between words. A paragraph of them is one
#' "word" to a whitespace split.
#' @noRd
.gr_unspaced_script <- "[\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Thai}\\p{Lao}\\p{Khmer}\\p{Myanmar}]"

#' Take the last `n` tokens of a string, snapped to a sentence boundary when one
#' is close by (so overlap does not begin mid-sentence).
#'
#' Text written without spaces (Chinese, Japanese, Thai) is cut inside its last
#' "word" when not even that fits, as hr_truncate_tokens() does. The word-level
#' search found no word that fitted and returned "", so overlap silently did
#' nothing for those scripts. Latin text keeps whole words: a word longer than
#' the whole overlap is carried as nothing rather than as a fragment.
#'
#' The sentences and words say only where to cut. What is returned, and
#' measured, is the end of `text` as it is written: joined again with spaces,
#' two table rows or list items came out as one line.
#' @noRd
tail_by_tokens <- function(text, n) {
  text <- as_chr1(text)
  n <- as.integer(clamp(n, 0, Inf))
  if (n <= 0L || !nzchar(text)) return("")
  if (hr_count_tokens(text) <= n) return(text)
  # A piece can be only a no-break or ideographic space, which has no width: it
  # is no place to cut.
  solid <- function(x) x[source_width(x) > 0L]
  w <- solid(words_of(text))
  if (!length(w)) return("")
  # The end of `text` that holds its last `width` bytes other than spaces,
  # which are the same however the pieces were split.
  bytes <- charToRaw(text)
  runs <- source_runs(text)
  at <- function(k) k + runs$shift[findInterval(k, runs$at)]
  end_of <- function(width) {
    out <- rawToChar(bytes[at(runs$size - width + 1L):at(runs$size)])
    Encoding(out) <- Encoding(text)
    out
  }
  s <- solid(sentences_of(text))
  if (length(s) > 1L) {
    acc <- ""
    for (width in cumsum(rev(source_width(s)))) {
      cand <- end_of(width)
      if (hr_count_tokens(cand) > n) break
      acc <- cand
    }
    if (nzchar(acc)) return(acc)
  }
  widths <- cumsum(rev(source_width(w)))
  lo <- longest_fit(length(w), function(m) hr_count_tokens(end_of(widths[m])) <= n)
  if (lo > 0L) return(end_of(widths[lo]))
  last <- mark_utf8(w[length(w)])
  if (length(w) > 1L && !grepl(.gr_unspaced_script, last, perl = TRUE)) return("")
  ch <- strsplit(last, "", fixed = TRUE)[[1]]
  k <- longest_fit(length(ch), function(m)
    hr_count_tokens(paste(utils::tail(ch, m), collapse = "")) <= n)
  if (k == 0L) "" else paste(utils::tail(ch, k), collapse = "")
}

#' @export
print.gr_chunks <- function(x, ...) {
  d <- x$chunks
  cat(sprintf("<gr_chunks> method=%s  n=%d\n", x$method, nrow(d)))
  if (nrow(d)) {
    # `%s` and format(): median() averages the two middle values on an
    # even-length vector, so it returns a DOUBLE, and sprintf("%d", 27.5) is an
    # error rather than a coercion. gr_segment() auto-prints at top level, so
    # the canonical interactive call failed on any document whose two middle
    # chunks had token counts of different parity, about one in four.
    cat(sprintf("  tokens: min %d / median %s / mean %.0f / max %d / total %d\n",
                min(d$tokens), format(stats::median(d$tokens)), mean(d$tokens),
                max(d$tokens), sum(d$tokens)))
    cap <- x$spec$max_tokens %||% NA
    if (!is.na(cap)) cat(sprintf("  cap=%d  over-cap chunks: %d\n", cap, sum(d$tokens > cap)))
    if (!all(is.na(d$section))) {
      cat(sprintf("  sections: %d distinct\n", length(unique(stats::na.omit(d$section)))))
    }
    cat(sprintf("  first: %s\n", substr(d$text[1], 1, 100)))
  }
  invisible(x)
}

#' Summary statistics for a chunk set
#'
#' Use it to compare segmentation strategies before you spend any API budget.
#'
#' @param chunks A [gr_chunks] object.
#' @return A one-row data frame: `method`, `n`, `total_tokens`, `min`, `median`,
#'   `mean`, `max`, `over_cap`. `method` reports any fallback that occurred.
#'   `total_tokens` exceeds the document's own token count when overlap is on;
#'   the difference is the text overlap repeats.
#' @seealso [gr_segment()], [gr_segmenters()],
#'   `vignette("segment")`, section "Comparing segmentations"
#' @family segmentation functions
#' @export
#' @examples
#' doc <- gr_ingest(gr_example())
#'
#' # The tokens overlap adds, before any model call.
#' do.call(rbind, lapply(c(0, 30, 60), function(ov)
#'   gr_chunk_stats(gr_segment(doc, list(method = "sentence", max_tokens = 120,
#'                                       overlap_tokens = ov)))))
gr_chunk_stats <- function(chunks) {
  stopifnot(inherits(chunks, "gr_chunks"))
  d <- chunks$chunks
  if (!nrow(d)) {
    return(data.frame(method = chunks$method, n = 0L, total_tokens = 0L,
                      min = NA_integer_, median = NA_real_, mean = NA_real_,
                      max = NA_integer_, over_cap = 0L, stringsAsFactors = FALSE))
  }
  cap <- chunks$spec$max_tokens %||% Inf
  data.frame(method = chunks$method, n = nrow(d), total_tokens = sum(d$tokens),
             min = min(d$tokens), median = stats::median(d$tokens),
             mean = round(mean(d$tokens), 1), max = max(d$tokens),
             over_cap = sum(d$tokens > cap), stringsAsFactors = FALSE)
}

#' @export
as_json.gr_chunks <- function(x, pretty = TRUE, ...) {
  as_json.default(list(method = x$method, spec = unclass(x$spec),
                       stats = as.list(gr_chunk_stats(x)), chunks = x$chunks),
                  pretty = pretty, ...)
}
