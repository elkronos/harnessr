# doc-read-preview.R: the preview reader.


# ---------------------------------------------------------------------------
# preview: planned | 1 + skims + 1 | none
#
# The only reader that decides how to read before reading. Every other reader
# treats all chunks alike: `stuff` sends them all, `map_reduce` answers from
# each in turn, `retrieve` ranks them by similarity. None of them plans.
#
# A skilled analyst handed a 200-page report does not read it uniformly, and
# does not rank its paragraphs by similarity either. They look at the structure,
# work out which parts can bear on the question, read those properly, scan a few
# more, and ignore the rest. That is a different traversal from anything above,
# which is why it gets its own signature rather than a flag on an existing
# reader: selection is `planned`, and the plan is an artifact you can read back.
#
# The obvious objection is that the planner is itself an LLM call about a long
# document, and so prone to exactly the degradation this package exists to
# manage. Three things keep it honest. The outline it sees is built from section
# metadata and short excerpts, never the full text, and is capped at
# `preview_tokens`. Its output is a fixed schema, not prose. And when it fails or
# returns something unparseable, the reader reads everything and says so, rather
# than quietly skipping the document.
# ---------------------------------------------------------------------------

#' The heading of each chunk, NA where it has none. `structural` writes a
#' placeholder there (`.gr_no_section`), which is not a heading.
#' @noRd
chunk_headings <- function(section) {
  sec <- as.character(section)
  sec[!is.na(sec) & (!nzchar(trimws(sec)) | sec %in% .gr_no_section)] <- NA_character_
  sec
}

#' Group chunks into the units a plan is made of.
#'
#' Sections when the segmenter recorded them, contiguous runs of chunks when it
#' did not. `fixed` and `recursive` leave `section` NA on every row, and a
#' planner needs something to point at either way.
#' @noRd
preview_units <- function(d, target = 8L) {
  # A placeholder is not a heading. `seg_structural()` writes the literal
  # "[no section]" where a chunk has none, so a document without headings
  # arrived here with a section column that was entirely placeholder rather
  # than NA. `!all(is.na(sec))` was therefore TRUE, the run-length grouping
  # produced ONE unit spanning the document, and a plan that marked that single
  # unit "skim" sent one truncated excerpt and reported the answer complete:
  # 16% of an 18,000-token document read, `partial = FALSE`.
  sec <- chunk_headings(d$section)
  if (!all(is.na(sec))) {
    # `rle` on the raw column would merge two same-named sections separated by a
    # third. Keying on a run id keeps them apart.
    key <- sec
    key[is.na(key)] <- "none"
    run <- cumsum(c(TRUE, key[-1] != key[-length(key)]))
    units <- unname(split(seq_len(nrow(d)), run))
    # One unit covering everything is not a plan. There is nothing to decide
    # between, and every treatment it can be given applies to the whole
    # document. Fall through to blocks, which is what a document with no
    # structure gets anyway.
    if (length(units) > 1L) return(units)
  }
  # No structure to work with: contiguous blocks, sized so a long document does
  # not produce an outline with one line per chunk.
  n <- nrow(d)
  size <- max(1L, ceiling(n / max(1L, target)))
  unname(split(seq_len(n), ceiling(seq_len(n) / size)))
}

#' The ids of the chunks in a unit, as text. The ids and not the rows: after a
#' retrieval step the chunks are a subset that keeps the ids it had. Ids with
#' gaps are listed as runs, up to six runs; more would crowd the outline.
#' @noRd
preview_unit_ids <- function(d, rows) {
  ids <- sort(unique(as.integer(d$chunk_id[rows])))
  n <- length(ids)
  gaps <- sum(diff(ids) != 1L)
  if (gaps == 0L) return(sprintf("%d-%d", ids[1], ids[n]))
  if (gaps < 6L) agentic_id_text(ids) else sprintf("%d-%d (%d of them)", ids[1], ids[n], n)
}

#' The label a unit is known by, in the plan and in the outline.
#' @noRd
preview_label <- function(d, rows) {
  nm <- unique(chunk_headings(d$section[rows]))
  nm <- nm[!is.na(nm)]
  if (length(nm)) nm[1] else paste("chunks", preview_unit_ids(d, rows))
}

#' One line per unit: what it is, how big, and enough text to judge it by.
#' @noRd
preview_outline <- function(d, units, budget, trace = NULL, spec = list()) {
  first_words <- function(x, n) {
    w <- strsplit(trimws(as_chr1(x)), "[[:space:]]+")[[1]]
    paste(utils::head(w, n), collapse = " ")
  }
  body <- ""
  # Shrink the per-unit excerpt until the whole outline fits, rather than
  # truncating the outline and hiding whole sections from the planner. A section
  # the planner never saw is a section it cannot choose to read.
  for (w in c(40L, 25L, 15L, 8L)) {
    lines <- vapply(seq_along(units), function(i) {
      rows <- units[[i]]
      pg <- d$page[rows]; pg <- pg[!is.na(pg)]
      # page_text(), not "%d": a segmenter may record page labels ("iv") or a
      # fractional page, and "%d" failed on both. Labels have no order to take
      # the least and greatest of, so the first and the last stand for them.
      pages <- if (!length(pg)) "" else if (is.numeric(pg))
        sprintf("pp. %s-%s | ", page_text(min(pg)), page_text(max(pg)))
      else sprintf("pp. %s-%s | ", page_text(pg[1]), page_text(pg[length(pg)]))
      sprintf("[%d] %s | chunks %s | %stokens %d\n    opens: %s\n    ends: %s",
              i, preview_label(d, rows), preview_unit_ids(d, rows), pages,
              sum(d$tokens[rows]),
              first_words(d$text[rows[1]], w),
              first_words(d$text[rows[length(rows)]], w))
    }, character(1))
    body <- paste(lines, collapse = "\n")
    if (hr_count_tokens(body) <= budget) return(body)
  }
  cut_piece(body, budget, "preview.outline", trace, spec, "outline")$text
}

#' Where in a skimmed section the passages of one skim reply are.
#'
#' A skim is sent a whole section and replies with passages from it. Each is
#' looked for in the section's chunks one at a time, in the text a quotation
#' is checked against (reader_source_text()), with the matcher the evidence
#' is verified with (span_match()). A reply one chunk holds whole is one
#' piece, of that chunk. Otherwise the reply is taken passage by passage, as
#' the matcher splits it; a passage several chunks hold goes to the chunk of
#' the passage before it when that is one of them, and to the first otherwise,
#' and neighbouring passages of one chunk are joined again. A passage no
#' single chunk holds (a paraphrase, or a passage that runs across two
#' chunks) is not given to a chunk it was not found in: its `row` is NA, and
#' the caller labels it with the section's chunks.
#' A line of the reply that is only a chunk header copied from the excerpt is
#' dropped when the reply is split.
#' @return A list of pieces, each `list(text, row)`, `row` an index into `d`
#'   or NA.
#' @noRd
preview_locate <- function(text, d, rows) {
  src <- reader_source_text(d)[rows]
  holders <- function(x) which(vapply(src, function(s) isTRUE(span_match(x, s)$verified),
                                      logical(1), USE.NAMES = FALSE))
  h <- holders(text)
  if (length(h)) return(list(list(text = text, row = rows[h[1]])))
  items <- quote_passages(text)$items
  # A chunk header the reply copied from the excerpt ("[chunk 4 p.2]") is the
  # reader's own label, not a passage: it is no evidence, and is left out.
  items <- items[has_content(items) &
                   !grepl("^[[:space:]]*\\[chunks?[[:space:]]+[0-9][^]]*\\][[:space:]]*$", items)]
  if (!length(items)) return(list(list(text = text, row = NA_integer_)))
  at <- rep(NA_integer_, length(items))
  for (i in seq_along(items)) {
    h <- holders(items[i])
    if (!length(h)) next
    before <- if (i > 1L) match(at[i - 1L], rows) else NA_integer_
    at[i] <- rows[if (!is.na(before) && before %in% h) before else h[1]]
  }
  if (all(is.na(at))) return(list(list(text = text, row = NA_integer_)))
  key <- ifelse(is.na(at), -1L, at)
  run <- cumsum(c(TRUE, key[-1L] != key[-length(key)]))
  unname(lapply(split(seq_along(items), run), function(g)
    list(text = paste(items[g], collapse = "\n"), row = at[g[1]])))
}

#' The header a skimmed passage is shown under in the answer prompt: its
#' chunk, or the chunks of its section when no single chunk holds it, in the
#' form a citation of several chunks is read in.
#' @noRd
preview_skim_header <- function(ids) {
  sprintf("[chunk%s %s]", if (length(unique(ids)) == 1L) "" else "s", preview_skim_ids(ids))
}

#' The chunk ids of a skimmed passage as text, as the header and the evidence
#' table's `chunks` column carry them: "4", "2-4", or "2, 3, 7".
#' @noRd
preview_skim_ids <- function(ids) {
  ids <- sort(unique(as.integer(ids)))
  if (length(ids) == 1L) return(as.character(ids))
  if (all(diff(ids) == 1L)) return(sprintf("%d-%d", ids[1], ids[length(ids)]))
  paste(ids, collapse = ", ")
}

#' @noRd
read_preview <- function(chunks, question, client, spec, trace) {
  d <- chunks$chunks
  # Nothing to plan: no request is made, so none can be said to have failed.
  if (!nrow(d)) {
    return(new_answer(.NOT_FOUND, "preview", question, integer(0), trace, partial = TRUE,
                      notes = list(chunks = 0L, reason = "there are no chunks to read")))
  }
  units <- preview_units(d)
  n_units <- length(units)

  outline <- preview_outline(d, units, as.integer(clamp(spec$preview_tokens %||% 1200L, 100, 1e5)),
                              trace, spec)
  schema <- list(type = "object", additionalProperties = FALSE,
                 required = list("sections"),
                 properties = list(sections = list(
                   type = "array",
                   items = list(type = "object", additionalProperties = FALSE,
                                required = list("id", "treatment", "reason"),
                                properties = list(
                                  id = list(type = "integer"),
                                  treatment = list(type = "string",
                                                   enum = list("read", "skim", "skip")),
                                  reason = list(type = "string"))))))

  plan <- gr_call_json(client, list(
    list(role = "system", content = .gr_prompts$preview_system),
    list(role = "user", content = paste0("Question: ", question)),
    list(role = "user", content = paste0("<outline>\n", outline, "\n</outline>")),
    list(role = "user", content = sprintf(
      "Return one entry for each of the %d sections, using the ids shown.", n_units))
  ), schema = schema, schema_name = "reading_plan", model = spec$model,
     max_output = spec$max_answer_tokens, temperature = spec$temperature,
     trace = trace, label = "preview.plan", effort = spec$effort)

  # The default is READ, not skip. An unplanned section is one the planner did
  # not speak about, and the safe reading of silence is "look at it", not "throw
  # it away": a skipped section is never revisited, and this reader must not be
  # able to lose a document's contents to a malformed reply.
  treat <- rep("read", n_units)
  reasons <- rep(NA_character_, n_units)
  degraded <- TRUE
  if (isTRUE(plan$ok)) {
    tab <- json_field(plan$value, "sections", scalar = FALSE)
    # is.atomic() on both columns: an `id` that arrived as an array becomes a
    # LIST column, and as.integer() on a list is an error, not a warning, so
    # suppressWarnings() did not catch it and the reader crashed instead of
    # taking the degraded path three lines below.
    if (is.data.frame(tab) && nrow(tab) && all(c("id", "treatment") %in% names(tab)) &&
        is.atomic(tab$id) && is.atomic(tab$treatment)) {
      ids <- suppressWarnings(as.integer(tab$id))
      tr <- lower_text(trimws(as.character(tab$treatment)))
      # Lengths are equal by construction (columns of one frame), so no
      # recycling here; `ok` is as long as the plan.
      ok <- !is.na(ids) & ids >= 1L & ids <= n_units & tr %in% c("read", "skim", "skip")
      if (any(ok)) {
        # Last entry wins for a duplicated id, matching the registries' rule.
        treat[ids[ok]] <- tr[ok]
        if (!is.null(tab$reason)) reasons[ids[ok]] <- as.character(tab$reason)[ok]
        degraded <- FALSE
      }
    }
  }
  if (degraded) {
    gr_warn(paste0("The preview step returned no usable reading plan, so every section is being ",
                   "read in full (does this endpoint support JSON schema output?). This run is ",
                   "effectively 'stuff', not 'preview'."), class = "gr_preview_degraded")
  }
  # The plan's decision for each section, recorded before any read section is
  # demoted to skim for lack of room, so it is what the plan said. A plan that
  # could not be used decided nothing, and records nothing.
  if (!degraded) {
    hr_signal("gr.preview.skip", treat == "skip", trace,
              refs = list(section = seq_len(n_units), treatment = treat))
  }
  # Each section's word-matching score against the question: BM25 over the
  # section's text, the score rerank prefilters with. Local, so it costs no
  # request. It is what a skip is logged with, and what `unskip_k` reads.
  unit_score <- bm25_scores(vapply(units, function(rows) paste(d$text[rows], collapse = "\n"),
                                   character(1)),
                            question, k1 = as_num1(spec$bm25_k1, 1.5),
                            b = as_num1(spec$bm25_b, 0.75))
  planned_skip <- which(treat == "skip")
  # unskip_k (off at 0): the k sections that match the question's words best
  # are read whatever the plan said, so a plan cannot skip the one section
  # that holds the question's words. A section that shares no word with the
  # question is never unskipped, since a score of 0 ranks nothing.
  unskip_k <- as.integer(as_num1(spec$unskip_k, 0))
  unskipped <- integer(0)
  if (!degraded && unskip_k > 0L && length(planned_skip)) {
    top <- utils::head(order(unit_score, decreasing = TRUE), unskip_k)
    unskipped <- sort(top[unit_score[top] > 0 & treat[top] == "skip"])
    treat[unskipped] <- "read"
  }
  # Each section the plan skipped, with its score and whether unskip_k
  # overrode the plan, so a skip that lost the answer can be found in the
  # trace. Nothing is noted when the plan skipped nothing.
  for (i in planned_skip) {
    trace_note(trace, "preview.skip", list(section = i, label = preview_label(d, units[[i]]),
                                           score = round(unit_score[i], 4),
                                           unskipped = i %in% unskipped))
  }

  # Budget the sections marked `read`, in document order. What does not fit is
  # DEMOTED to skim rather than dropped: the section still gets looked at, for
  # one call, instead of vanishing because the plan was more ambitious than the
  # context window. The planner and the skims judge where the answer is, not
  # whether the question holds, so the premise rule goes only to the answer.
  overhead <- prompt_overhead(question, answer_system(spec$cite, spec$premise), spec$restate,
                              structure = answer_structure(spec))
  bud <- hr_budget(spec$model, reserve_output = spec$max_answer_tokens, overhead = overhead)
  # as.integer(), because `unlist()` on an empty list returns NULL, not
  # integer(0), and `fit_chunks()` reads `order %||% seq_len(nrow(df))`, so a
  # plan that marked every section skip handed it NULL and it read the WHOLE
  # document. The reader silently did the opposite of what the plan said, and
  # charged for it. as.integer(NULL) is integer(0), which `%||%` leaves alone.
  read_rows <- sort(as.integer(unlist(units[treat == "read"], use.names = FALSE)))
  fit <- fit_chunks(d, bud$input, order = read_rows)
  demoted <- integer(0)
  if (length(fit$dropped)) {
    demoted <- which(vapply(units, function(rows) any(rows %in% fit$dropped), logical(1)) &
                     treat == "read")
    treat[demoted] <- "skim"
  }
  # A demoted section is skimmed, whole, and not read as well. The part of it
  # that fitted used to stay in the prompt verbatim while the section was
  # skimmed too, so its chunks went in twice, in a prompt with room for
  # neither.
  keep_rows <- as.integer(setdiff(fit$idx, unlist(units[demoted], use.names = FALSE)))

  # One extraction call per skimmed SECTION, not per chunk. That is what makes
  # this cheaper than `skim`: the plan has already judged these sections
  # unlikely to hold the answer, so they get one look each.
  skim_units <- which(treat == "skim")
  ev_skim <- NULL
  ev_rows <- list()
  ev_head <- character(0)
  ev_unlocated <- logical(0)
  skim_sent <- integer(0)
  failed <- 0L
  skim_error <- NULL
  not_sent <- 0L
  truncated <- 0L
  cut <- 0L
  if (length(skim_units)) {
    skim_model <- spec$skim_model %||% spec$model
    # A skimmed section is cut to half the answer request's room, and to the
    # room of the model the skim is sent to, which may be a smaller one than
    # the answering model's. Sized from the answering model alone, a section
    # that fitted it and not the skim model was refused whole before it was
    # sent, where it should have been cut to fit and the cut counted. Where
    # the skim model has no room at all for this question, the cap stays as
    # it was and the requests fail and are counted, as they did.
    skim_room <- tryCatch(
      hr_budget(skim_model, reserve_output = spec$max_chunk_tokens,
                overhead = prompt_overhead(question, .gr_prompts$extract_system, "never"))$input,
      gr_budget_error = function(e) NA_integer_)
    cap <- max(64L, as.integer(min(bud$input %/% 2L, skim_room, na.rm = TRUE)))
    # The largest section as it is sent, rendered and cut to `cap`, with its
    # reply at the cap; see map_reduce.
    sent <- vapply(units[skim_units], function(rows)
      as.numeric(hr_count_tokens(render_chunks(d[rows, , drop = FALSE]))), numeric(1))
    worst <- batch_item_usd(client, skim_model, min(cap, max_tokens_of(sent)) +
                              prompt_overhead(question, .gr_prompts$extract_system, "never"),
                            spec$max_chunk_tokens)
    res <- gr_lapply(skim_units, function(i, trace) {
      rows <- units[[i]]
      body <- render_chunks(d[rows, , drop = FALSE])
      # What the truncation costs is reported, not swallowed. A skimmed unit
      # too big for one call used to lose its tail silently, so the run said it
      # had looked at a section it had seen half of.
      lost <- 0L
      if (hr_count_tokens(body) > cap) {
        t <- cut_piece(body, cap, "preview.skim", trace, spec, "excerpts",
                       chunk_ids = d$chunk_id[rows])
        body <- t$text; lost <- t$dropped
      }
      r <- hr_call(client, list(
        list(role = "system", content = .gr_prompts$extract_system),
        list(role = "user", content = paste0("Question: ", question)),
        list(role = "user", content = paste0("<excerpt>\n", body, "\n</excerpt>"))
      ), model = skim_model, max_output = spec$max_chunk_tokens,
         temperature = spec$temperature, trace = trace, label = "preview.skim",
         effort = spec$effort)
      if (is_refused(r)) return(list(ok = FALSE, text = "", rows = rows, capped = TRUE))
      list(ok = usable_text(r), text = r$text, rows = rows, lost = lost, cut = reply_partial(r),
           error = unanswered_note(r))
    }, parallel = spec$parallel, label = "preview section", trace = trace,
       client = client, item_usd = worst)

    truncated <- sum(vapply(res, function(r) as.integer(r$lost %||% 0L), integer(1)))
    ok <- vapply(res, function(r) isTRUE(r$ok), logical(1))
    txt <- vapply(res, function(r) as_chr1(r$text), character(1))
    # Not sent is not failed; see map_reduce.
    capped <- vapply(res, function(r) isTRUE(r$capped), logical(1))
    failed <- sum(!ok & !capped)
    not_sent <- sum(capped)
    # Set only when no skim came back; see the return for an empty prompt.
    if (failed > 0L && !any(ok)) skim_error <- res[[which(!capped)[1L]]]$error
    skim_sent <- as.integer(unlist(lapply(res[!capped], function(r) r$rows), use.names = FALSE))
    # NONE in any script's decoration; see skim.
    keep <- ok & !is_none_reply(txt) & has_content(txt)
    # Evidence cut off at the output cap; see skim.
    cut <- sum(keep & vapply(res, function(r) isTRUE(r$cut), logical(1)))
    if (any(keep)) {
      # Each passage goes to the chunk it is found in, not to the section's
      # first: the answer prompt shows it under that chunk's id, so that is
      # the chunk a citing answer cites and a person opens to check it. A
      # passage no single chunk holds is shown under the section's chunks,
      # all of which then count as used. The table has one id to a row, so
      # that row's `chunk_id` is the section's first chunk, and the column
      # `chunks` says where the passage is: the one chunk that holds it, or
      # the section's chunks ("2-4") when no single chunk does.
      pieces <- unlist(lapply(which(keep), function(k) {
        lapply(preview_locate(txt[k], d, res[[k]]$rows), function(p) {
          p$rows <- if (is.na(p$row)) as.integer(res[[k]]$rows) else as.integer(p$row)
          p$section_rows <- res[[k]]$rows
          p
        })
      }), recursive = FALSE)
      pieces <- pieces[vapply(pieces, function(p) has_content(p$text), logical(1))]
      if (length(pieces)) {
        rows1 <- vapply(pieces, function(p) p$rows[1], integer(1))
        # Model-written, so it carries its source and is verified, as `skim`
        # evidence is. The source is the whole section the span was drawn
        # from, which is what the model actually saw, less anything a
        # segmenter wrote.
        src <- vapply(pieces, function(p)
          paste(reader_source_text(d)[p$section_rows], collapse = "\n\n"), character(1))
        ev_skim <- evidence_table(d$chunk_id[rows1],
                                  vapply(pieces, function(p) p$text, character(1)),
                                  d$page[rows1], d$section[rows1],
                                  source_text = src, kind = "extracted",
                                  extra = list(chunks = vapply(pieces, function(p)
                                    preview_skim_ids(d$chunk_id[p$rows]), character(1))))
        ev_rows <- lapply(pieces, function(p) p$rows)
        ev_head <- vapply(ev_rows, function(r) preview_skim_header(d$chunk_id[r]), character(1))
        ev_unlocated <- vapply(pieces, function(p) is.na(p$row), logical(1))
      }
    }
  }

  # The answer prompt is budgeted as a whole. The read rows were fitted to all
  # of it and the skim evidence went in on top, which is exactly when the read
  # rows had filled it (demotion only happens then), so hr_call() cut the
  # reply's room (partial = FALSE, over an answer that could stop mid-sentence)
  # or refused the call. The evidence goes into the room the read rows leave,
  # whole, in document order; what does not fit is left out and counted.
  ev_dropped <- 0L
  if (!is.null(ev_skim) && nrow(ev_skim)) {
    room <- bud$input -
      if (length(keep_rows)) hr_count_tokens(render_chunks(d[keep_rows, , drop = FALSE])) else 0L
    need <- hr_count_tokens(sprintf("%s\n%s", ev_head, ev_skim$text))
    fits <- logical(length(need))
    for (i in seq_along(need)) {
      if (need[i] <= room) { fits[i] <- TRUE; room <- room - need[i] }
    }
    # The chunks of the passages left out, each counted once: two passages
    # of one section may share its chunks.
    ev_dropped <- length(unique(unlist(ev_rows[!fits], use.names = FALSE)))
    ev_skim <- ev_skim[fits, , drop = FALSE]
    ev_rows <- ev_rows[fits]
    ev_head <- ev_head[fits]
    ev_unlocated <- ev_unlocated[fits]
  }

  ev_read <- if (length(keep_rows)) {
    evidence_table(d$chunk_id[keep_rows], reader_source_text(d)[keep_rows], d$page[keep_rows],
                   d$section[keep_rows], kind = "verbatim")
  } else NULL
  ev <- rbind_evidence(list(ev_read, ev_skim))

  # The plan is a first-class artifact, not a log line: what each section was
  # judged to be, and why. "Sections 3 and 5 were not read" is a finding about
  # the answer, and the audit report has to be able to show it.
  plan_tab <- data.frame(
    section = seq_len(n_units),
    label = vapply(units, function(rows) preview_label(d, rows), character(1)),
    chunks = vapply(units, length, integer(1)),
    tokens = vapply(units, function(rows) sum(d$tokens[rows]), integer(1)),
    treatment = treat, reason = reasons, stringsAsFactors = FALSE)
  rownames(plan_tab) <- NULL
  skipped_rows <- as.integer(unlist(units[treat == "skip"], use.names = FALSE))
  trace_note(trace, "preview.plan", list(
    sections = n_units, read = sum(treat == "read"), skimmed = sum(treat == "skim"),
    skipped = sum(treat == "skip"), demoted = length(demoted), degraded = degraded,
    tokens_read = sum(d$tokens[keep_rows]),
    tokens_skipped = sum(d$tokens[skipped_rows])))

  body <- paste(c(
    if (length(keep_rows)) render_chunks(d[keep_rows, , drop = FALSE]),
    if (!is.null(ev_skim) && nrow(ev_skim))
      paste(sprintf("%s\n%s", ev_head, ev_skim$text), collapse = "\n\n")
  ), collapse = "\n\n")

  # What some request was shown: the rows read and the sections a skim was sent
  # for. Every chunk, as it was, took in the sections the plan skipped, which no
  # model saw, so a citation of one could never be caught.
  sent <- unique(d$chunk_id[c(keep_rows, skim_sent)])

  reread_on <- as_chr1(spec$reread_on, "never")
  unlocated <- sum(ev_unlocated)
  extra <- c(if (unskip_k > 0L) list(unskipped = unskipped),
             # Skimmed passages no single chunk holds, shown under their
             # section's chunks. Present only when there are some.
             if (unlocated > 0L) list(skim_unlocated = unlocated))
  # Whether some of the document did not reach a model whole, or its evidence
  # did not reach the answer request: what makes either return partial.
  # Sections the plan skipped are a gap too, until a re-read has covered them.
  skips <- any(treat == "skip")
  gaps <- failed > 0L || not_sent > 0L || degraded || truncated > 0L || cut > 0L || ev_dropped > 0L
  if (!nzchar(trimws(body))) {
    # Nothing was read, so with reread_on = "not_found" the sections that were
    # not read in full are read now, in one answer request.
    rr <- if (identical(reread_on, "not_found"))
      preview_reread(d, units, treat, question, client, spec, trace, bud)
    if (!is.null(rr) && rr$found) {
      return(preview_reread_answer(rr, d, question, trace, spec, n_units, plan_tab, treat,
                                   demoted, failed, degraded, skipped_rows, truncated,
                                   ev_dropped, extra, sent))
    }
    # The same counts the ordinary return carries. Omitting them left
    # `notes$skipped` NULL on exactly the run where everything was skipped,
    # which is the run somebody inspecting that field is looking at.
    return(new_answer(.NOT_FOUND, "preview", question, integer(0), trace,
                      # Every section skimmed and none with evidence is a
                      # not-found like any other, as for `skim`.
                      partial = gaps || (skips && !isTRUE(rr$note$covered)) || preview_reread_gap(rr),
                      chunks_sent = unique(c(sent, rr$sent)),
                      notes = c(list(sections = n_units, plan = plan_tab,
                                     read = sum(treat == "read"), skimmed = sum(treat == "skim"),
                                     skipped = sum(treat == "skip"),
                                     demoted_to_skim = length(demoted), failed_calls = failed,
                                     degraded = degraded,
                                     tokens_skipped = sum(d$tokens[skipped_rows]),
                                     tokens_truncated = truncated,
                                     dropped_chunks = ev_dropped + as_int1(rr$dropped, 0L),
                                     reason = preview_empty_reason(treat, failed, not_sent, ev_dropped)),
                                # With no skim answered and no re-read that was,
                                # there was no reply to read: a failed read.
                                if (is.null(rr$res)) skim_error else unanswered_note(rr$res),
                                if (reply_partial(rr$res)) list(truncated_calls = cut + 1L),
                                extra, if (!is.null(rr)) list(reread = rr$note))))
  }

  res2 <- answer_request(client, answer_messages(question, body, cite = spec$cite, restate = restate_how(spec),
                                          premise = spec$premise,
                                         structure = answer_structure(spec)),
                 spec, trace, "preview.answer", spec$max_answer_tokens,
                 # What the request was shown: the rows read in full and the
                 # passages the skims extracted, which must also be in the
                 # document. Not every chunk: a section the plan skipped
                 # reached no request.
                 sources = c(reader_source_text(d[keep_rows, , drop = FALSE]),
                             if (!is.null(ev_skim)) ev_skim$text),
                 document = reader_source_text(d), closing = TRUE)
  if (usable_text(res2) && reply_partial(res2)) cut <- cut + 1L

  used <- unique(c(d$chunk_id[keep_rows],
                   if (!is.null(ev_skim)) d$chunk_id[as.integer(unlist(ev_rows, use.names = FALSE))]))
  out <- premise_reply(if (usable_text(res2)) res2$text else .NOT_FOUND, spec$premise)
  # reread_on = "not_found": an answer that came back and found nothing in what
  # was read sends the sections that were not read in full, skipped, skimmed
  # or demoted, to one more answer request. A failed answer request is not a
  # not-found and is not retried here. A failed re-read leaves those sections
  # unread, so the answer is partial and carries its error. So do chunks it
  # had no room for.
  rr <- NULL
  reread_error <- NULL
  if (identical(reread_on, "not_found") && usable_text(res2) && is_not_found(out$text)) {
    rr <- preview_reread(d, units, treat, question, client, spec, trace, bud)
    if (!is.null(rr)) extra$reread <- rr$note
    if (!is.null(rr) && rr$found) {
      return(preview_reread_answer(rr, d, question, trace, spec, n_units, plan_tab, treat,
                                   demoted, failed, degraded, skipped_rows, truncated,
                                   ev_dropped, extra[setdiff(names(extra), "reread")],
                                   sent))
    }
    if (!is.null(rr)) sent <- unique(c(sent, rr$sent))
    if (!is.null(rr$res)) {
      reread_error <- unanswered_note(rr$res)
      if (usable_text(rr$res) && reply_partial(rr$res)) cut <- cut + 1L
    }
  }
  # No answer, no evidence; see stuff.
  with_structure(new_answer(out$text, "preview", question, used, trace, premise = out$premise,
             chunks_sent = sent, evidence = if (usable_text(res2)) ev,
             # A run that deliberately did not read part of the document, and
             # did not re-read it either, is partial in the sense the word carries everywhere else here: the
             # answer does not rest on everything that was available.
             # A truncated skim is the same kind of gap as a skipped section:
             # part of the document did not reach any model. It counts here for
             # the same reason `skip` does.
             partial = !res2$ok || gaps || cut > 0L || (skips && !isTRUE(rr$note$covered)) ||
               preview_reread_gap(rr),
             notes = c(list(sections = n_units, plan = plan_tab,
                            read = sum(treat == "read"), skimmed = sum(treat == "skim"),
                            skipped = sum(treat == "skip"), demoted_to_skim = length(demoted),
                            failed_calls = failed, truncated_calls = cut, degraded = degraded,
                            tokens_skipped = sum(d$tokens[skipped_rows]),
                            tokens_truncated = truncated,
                            dropped_chunks = ev_dropped + as_int1(rr$dropped, 0L)),
                       reread_error %||% unanswered_note(res2), extra)), res2)
}

#' Why the answer request had nothing to be asked about: what the plan skipped,
#' the skims that failed or that a limit refused, and the evidence that did
#' not fit; or, with none of these, that the skims found nothing.
#' @noRd
preview_empty_reason <- function(treat, failed, not_sent, ev_dropped) {
  n <- length(treat)
  skipped <- sum(treat == "skip")
  if (skipped == n) return("the plan skipped every section")
  if (failed == n) return("every skim failed")
  why <- c(if (skipped) sprintf("the plan skipped %d of %d sections", skipped, n),
           if (failed) sprintf("%d skim(s) failed", failed),
           if (not_sent) sprintf("a limit refused %d skim(s)", not_sent),
           if (ev_dropped) sprintf("evidence from %d chunk(s) did not fit the answer request",
                                   ev_dropped))
  if (!length(why)) return("no section skimmed held evidence")
  paste0("there was no evidence to answer from: ", paste(why, collapse = "; "))
}

#' Under reread_on = "not_found": the sections the plan did not have read in
#' full (skipped, skimmed or demoted), in document order, fitted whole to one
#' answer request and sent to it. NULL when every section was read. In the
#' note, `covered` says that a reply came back to a request holding all of
#' them, after which no section is one the plan had skipped.
#' @return `list(res, rows, sent, found, text, premise, dropped, note)`.
#' @noRd
preview_reread <- function(d, units, treat, question, client, spec, trace, bud) {
  rows <- sort(as.integer(unlist(units[treat != "read"], use.names = FALSE)))
  if (!length(rows)) return(NULL)
  fit <- fit_chunks(d, bud$input, order = rows)
  log_dropped_chunks(trace, "preview.reread.chunks", d, fit$dropped, spec)
  keep <- sort(as.integer(fit$idx))
  if (!length(keep)) {
    note <- list(sections = sum(treat != "read"), chunks = 0L,
                 dropped_chunks = length(fit$dropped), found = FALSE, covered = FALSE,
                 reason = "no chunk of the sections not read fits one request")
    trace_note(trace, "preview.reread", note)
    return(list(res = NULL, rows = integer(0), sent = integer(0), found = FALSE,
                dropped = length(fit$dropped), note = note))
  }
  res <- answer_request(client, answer_messages(question, render_chunks(d[keep, , drop = FALSE]),
                                         cite = spec$cite, restate = restate_how(spec),
                                         premise = spec$premise,
                                         structure = answer_structure(spec)),
                 spec, trace, "preview.reread", spec$max_answer_tokens,
                 sources = reader_source_text(d[keep, , drop = FALSE]))
  out <- premise_reply(if (usable_text(res)) res$text else .NOT_FOUND, spec$premise)
  found <- usable_text(res) && !is_not_found(out$text)
  note <- list(sections = sum(treat != "read"), chunks = length(keep),
               dropped_chunks = length(fit$dropped), found = found,
               covered = usable_text(res) && !length(fit$dropped))
  trace_note(trace, "preview.reread", note)
  list(res = res, rows = keep, sent = d$chunk_id[keep], found = found, text = out$text,
       premise = out$premise, dropped = length(fit$dropped), note = note)
}

#' Whether a re-read that found nothing left something unread: it failed, its
#' reply was cut off, or some of its chunks did not fit. FALSE with no re-read.
#' @noRd
preview_reread_gap <- function(rr) {
  if (is.null(rr)) return(FALSE)
  rr$dropped > 0L || (!is.null(rr$res) && (!usable_text(rr$res) || reply_partial(rr$res)))
}

#' The answer a re-read found. The re-read sent every section the plan had
#' not read in full, so the answer is partial only when part of them did not
#' fit, a skim failed, the plan could not be used, or a reply was cut off.
#' @noRd
preview_reread_answer <- function(rr, d, question, trace, spec, n_units, plan_tab, treat,
                                  demoted, failed, degraded, skipped_rows, truncated,
                                  ev_dropped, extra, sent) {
  sub <- d[rr$rows, , drop = FALSE]
  cut <- as.integer(reply_partial(rr$res))
  ans <- new_answer(rr$text, "preview", question, sub$chunk_id, trace, premise = rr$premise,
             # `sent` is what was shown before the re-read, which showed more.
             chunks_sent = unique(c(sent, rr$sent)),
             evidence = evidence_table(sub$chunk_id, reader_source_text(sub), sub$page,
                                       sub$section, kind = "verbatim"),
             partial = rr$dropped > 0L || failed > 0L || degraded || truncated > 0L ||
               ev_dropped > 0L || cut > 0L,
             notes = c(list(sections = n_units, plan = plan_tab,
                            read = sum(treat == "read"), skimmed = sum(treat == "skim"),
                            skipped = sum(treat == "skip"), demoted_to_skim = length(demoted),
                            failed_calls = failed, truncated_calls = cut, degraded = degraded,
                            tokens_skipped = sum(d$tokens[skipped_rows]),
                            tokens_truncated = truncated,
                            dropped_chunks = ev_dropped + rr$dropped),
                       extra, list(reread = rr$note)))
  with_structure(ans, rr$res)
}
