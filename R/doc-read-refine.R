# doc-read-refine.R: the refine reader.

# ---------------------------------------------------------------------------
# refine: all | N | forward
# Strictly sequential: build a draft from the first chunk, then revise it
# against each subsequent chunk. Order matters, cannot be parallelised, and it
# is the only strategy where late evidence can overturn an early conclusion.
# ---------------------------------------------------------------------------

#' What the revision and ledger prompts gain under `cite = TRUE`. The first
#' draft's prompt asks for citations itself (answer_system()).
#' @noRd
.gr_refine_cite <- list(
  draft = paste0(
    " Cite the excerpt behind every claim you add with its bracketed id, e.g. [chunk 3], and ",
    "keep the citations the draft already has on the claims you keep."),
  ledger = paste0(
    " End every finding you add or replace with the bracketed id of the excerpt behind it, ",
    "e.g. [chunk 3], and keep the ids of a finding you replace where they still support it."))

#' @noRd
read_refine <- function(chunks, question, client, spec, trace) {
  d <- chunks$chunks
  draft <- NULL; used <- integer(0); revisions <- 0L; failures <- 0L; truncated <- 0L
  # refine_state = "ledger": the state is a list of findings, not a draft.
  is_ledger <- identical(spec$refine_state, "ledger")
  ledger <- character(0)
  cut <- 0L
  dropped <- 0L
  # Ledger replies: lines that were neither an edit nor NONE, and edits that
  # named a finding the ledger does not have or carried no text.
  unparsed <- 0L
  ignored <- 0L
  # The draft grows with every revision, so unlike the other readers this one
  # can outgrow the context window mid-run. Budget for it explicitly.
  # Two different system prompts go out of this reader (answer_messages() for
  # the first chunk, refine_system for every revision after it), so budget
  # against the longer of the two rather than whichever is named here.
  # Both with the premise rule when the spec checks it, since both carry it.
  refine_system <- refine_system_prompt(spec$premise, spec$cite)
  overhead <- max(prompt_overhead(question, refine_system, spec$restate),
                  prompt_overhead(question, answer_system(spec$cite, spec$premise), spec$restate),
                  if (is_ledger) prompt_overhead(question,
                                                 ledger_system_prompt(spec$premise, spec$cite),
                                                 "never"))
  bud <- hr_budget(spec$model, reserve_output = spec$max_answer_tokens, overhead = overhead)
  p <- progress_start(nrow(d), "chunk", trace)
  with_progress(p, for (i in seq_len(nrow(d))) {
    if (i > 1L) progress_tick(p, i - 1L)
    excerpt <- render_chunks(d[i, , drop = FALSE])
    # Halve the budget between the running draft and the incoming excerpt.
    # The cuts are counted once the request is known to have gone out.
    half <- max(as.integer(bud$input / 2), 64L)
    # Each cut goes into the trace with the tokens it dropped: the draft's cut
    # loses its end, which no later revision can see again. The counts on the
    # answer are added only once the request is known to have gone out.
    cuts <- 0L
    cut_tokens <- 0L
    kept_draft <- draft
    kept_ledger <- ledger
    fit <- NULL
    if (!is.null(spec$context_policy)) {
      # Under a context policy the draft (or ledger) and the excerpt share the
      # input budget, and the policy decides which is cut and which part of
      # it is kept, in place of an even split.
      state_name <- if (is_ledger) "ledger" else "draft"
      have <- if (is_ledger) ledger_text(ledger) else draft
      pieces <- stats::setNames(c(as_chr1(have, ""), excerpt), c(state_name, "excerpt"))
      # A policy whose pinned pieces do not fit cannot be followed: the
      # request would be refused as too long. Its own cuts are not made, and
      # the even split below cuts the pieces instead.
      # Two pieces and no titles: the policy's marker applies, and no room
      # is set aside for stubs or a subset line, which this prompt does not
      # carry.
      pol <- spec$context_policy
      pol$overflow <- NULL
      pol$disclose_subset <- NULL
      fit <- hr_context_fit(pieces, bud$input, pol, trace = NULL, where = "refine")
      if (!isTRUE(fit$fits)) {
        policy_unfit_warning(trace, "refine", intersect(spec$context_policy$pin, names(pieces)),
                             fit$tokens, bud$input)
        fit <- NULL
      } else if (length(fit$cut)) {
        fit <- hr_context_fit(pieces, bud$input, pol, trace = trace, where = "refine")
      }
    }
    if (!is.null(fit)) {
      cuts <- length(fit$cut); cut_tokens <- as.integer(fit$tokens_dropped)
      excerpt <- fit$pieces[["excerpt"]]
      if (state_name %in% fit$cut) {
        if (is_ledger) {
          # A finding the cut went through is dropped whole.
          ledger <- ledger_whole(ledger, fit$pieces[["ledger"]])
          cut_tokens <- cut_tokens + as.integer(max(hr_count_tokens(fit$pieces[["ledger"]]) -
                                                      hr_count_tokens(ledger_text(ledger)), 0))
        } else {
          draft <- fit$pieces[["draft"]]
        }
      }
    } else {
      if (hr_count_tokens(excerpt) > half) {
        t <- truncate_logged(excerpt, half, "refine.excerpt", trace, chunk_id = d$chunk_id[i])
        excerpt <- t$text; cuts <- cuts + 1L; cut_tokens <- cut_tokens + t$dropped
      }
      if (!is.null(draft) && hr_count_tokens(draft) > half) {
        t <- truncate_logged(draft, half, "refine.draft", trace, chunk_id = d$chunk_id[i])
        draft <- t$text; cuts <- cuts + 1L; cut_tokens <- cut_tokens + t$dropped
      }
      if (is_ledger && length(ledger) && hr_count_tokens(ledger_text(ledger)) > half) {
        t <- truncate_logged(ledger_text(ledger), half, "refine.ledger", trace,
                             chunk_id = d$chunk_id[i], marker = "")
        all_tokens <- hr_count_tokens(ledger_text(ledger))
        ledger <- ledger_whole(ledger, t$text); cuts <- cuts + 1L
        cut_tokens <- cut_tokens + as.integer(max(all_tokens -
                                                    hr_count_tokens(ledger_text(ledger)), 0))
      }
    }
    # The draft as this request carries it, for the state length below.
    state_in <- if (is_ledger) hr_count_tokens(ledger_text(ledger))
                else if (is.null(draft)) 0L else hr_count_tokens(draft)
    from <- length(trace$steps)
    msgs <- if (is_ledger) {
      ledger_messages(question, ledger, excerpt, spec$premise, spec$cite)
    } else if (is.null(draft)) {
      answer_messages(question, excerpt, cite = spec$cite, restate = restate_how(spec),
                      premise = spec$premise)
    } else {
      # A draft that is a premise verdict is carried forward as it came, with
      # its sentinel, so the next revision can see it is one (read-premise.R).
      list(
        list(role = "system", content = refine_system),
        list(role = "user", content = paste0("Question: ", question)),
        list(role = "user", content = paste0("<draft>\n", draft, "\n</draft>")),
        list(role = "user", content = paste0("<new_excerpt>\n", excerpt, "\n</new_excerpt>")),
        list(role = "user", content = paste0(
          "Return the revised answer. If the excerpt adds nothing, return the draft unchanged. ",
          "If neither the draft nor the excerpt answers the question, return exactly ", .NOT_FOUND, "."))
      )
    }
    step_label <- if (if (is_ledger) i == 1L else is.null(draft)) "refine.draft" else "refine.revise"
    res <- hr_call(client, msgs, model = spec$model, max_output = spec$max_answer_tokens,
                   temperature = spec$temperature, trace = trace,
                   label = step_label, effort = spec$effort)
    # A limit ends the pass, with the draft as it was before this chunk.
    if (is_refused(res)) { draft <- kept_draft; ledger <- kept_ledger; break }
    truncated <- truncated + cuts
    dropped <- dropped + cut_tokens
    # The state length at every step: the draft sent and the draft carried on,
    # which is the old one when the reply was unusable. A draft that shrinks
    # sharply in one revision is the collapse a whole rewrite can cause.
    if (is_ledger) {
      # The reply is a list of edits to the ledger; the code applies them, so
      # an item no edit names is carried forward word for word.
      if (!usable_text(res)) {
        trace_state(trace, from, step_label, tokens_in = state_in, tokens_out = state_in)
        failures <- failures + 1L; next
      }
      before <- ledger
      edits <- ledger_edits(ledger, if (isTRUE(spec$premise)) ledger_premise(res$text) else res$text)
      unparsed <- unparsed + edits$unparsed
      ignored <- ignored + edits$ignored
      # A reply from which no edit took effect and that does not say NONE:
      # lines the code could not read, or edits it read but could not apply
      # (no text, or a finding the ledger does not have). Whatever the model
      # found is lost, so the chunk counts as not read, as a failed call
      # does, and the answer is partial. Stray lines beside an applied edit
      # or a NONE are counted in the notes and the chunk counts as read.
      if (edits$applied == 0L && edits$none == 0L && (edits$unparsed + edits$ignored) > 0L) {
        trace_state(trace, from, step_label, tokens_in = state_in, tokens_out = state_in)
        failures <- failures + 1L; next
      }
      ledger <- edits$ledger
      trace_state(trace, from, step_label, tokens_in = state_in,
                  tokens_out = hr_count_tokens(ledger_text(ledger)))
      if (reply_partial(res)) cut <- cut + 1L
      used <- c(used, d$chunk_id[i])
      if (i > 1L && !identical(before, ledger)) revisions <- revisions + 1L
      if (spec$delay_between_calls > 0) Sys.sleep(spec$delay_between_calls)
      next
    }
    trace_state(trace, from, step_label, tokens_in = state_in,
                tokens_out = if (usable_text(res)) hr_count_tokens(res$text) else state_in)
    if (!usable_text(res)) { failures <- failures + 1L; next }
    # A draft cut off at the output cap is carried forward as the draft, so
    # whatever it lost is lost from every revision after it.
    if (reply_partial(res)) cut <- cut + 1L
    used <- c(used, d$chunk_id[i])
    if (is.null(draft)) { draft <- res$text } else {
      if (!identical(trimws(res$text), trimws(draft))) revisions <- revisions + 1L
      draft <- res$text
    }
    if (spec$delay_between_calls > 0) Sys.sleep(spec$delay_between_calls)
  })
  answer_failed <- NULL
  if (is_ledger) {
    fin <- ledger_answer(ledger, question, client, spec, trace)
    if (isTRUE(fin$failed)) failures <- failures + 1L
    if (isTRUE(fin$cut)) cut <- cut + 1L
    draft <- fin$text
    answer_failed <- fin$error
  }
  # The last draft is the verdict: a premise flag that a later excerpt
  # overturned is gone from it, as any other revised claim is.
  # Findings joined because the ledger's last request failed are no verdict,
  # as for a map_reduce merge that gave up, though the first may open with the
  # sentinel.
  out <- if (is_ledger && isTRUE(fin$joined)) {
    list(text = draft, premise = if (isTRUE(spec$premise)) NA_character_)
  } else premise_reply(draft %||% .NOT_FOUND, spec$premise)
  new_answer(out$text, "refine", question, used, trace,
             # A cut excerpt or draft is text no request saw. `preview` applies
             # the same rule to a truncated skim.
             partial = failures > 0 || length(used) < nrow(d) || truncated > 0L || cut > 0L,
             notes = c(list(chunks = nrow(d), visited = length(used),
                            revisions = revisions, failed_calls = failures,
                            truncated_calls = cut, truncations = truncated,
                            tokens_truncated = dropped,
                            ledger_items = if (is_ledger) length(ledger),
                            ledger_unparsed_lines = if (is_ledger) unparsed,
                            ledger_ignored_edits = if (is_ledger) ignored),
                       if (is_ledger && isTRUE(fin$cite_dropped)) list(cite_dropped = TRUE),
                       answer_failed),
             premise = out$premise)
}

# ---------------------------------------------------------------------------
# refine_state = "ledger"
# The state carried down the document is a numbered list of findings. Each
# request is shown the list and one excerpt and replies with edits: ADD a
# finding, REPLACE finding n when the excerpt corrects it, DROP finding n when
# the excerpt shows it wrong. The code applies the edits, so a finding no
# edit names is carried forward word for word, and a corrected one is
# replaced rather than annotated. One last request answers from the list.
# ---------------------------------------------------------------------------

#' The system prompt of a ledger edit, with the citation rule and the premise
#' rule when asked.
#' @noRd
ledger_system_prompt <- function(premise = FALSE, cite = FALSE) {
  paste0(.gr_prompts$refine_ledger_system, if (isTRUE(cite)) .gr_refine_cite$ledger,
         if (isTRUE(premise)) .gr_premise_prompts$ledger)
}

#' A ledger as the numbered list a request carries.
#' @noRd
ledger_text <- function(ledger) {
  if (!length(ledger)) return("")
  paste(sprintf("%d. %s", seq_along(ledger), ledger), collapse = "\n")
}

#' A numbered list read back into a ledger, as after a cut.
#' @noRd
ledger_from_text <- function(text) {
  lines <- trimws(strsplit(as_chr1(text, ""), "\n", fixed = TRUE)[[1]])
  lines <- lines[grepl("^[0-9]+\\.\\s+\\S", lines)]
  sub("^[0-9]+\\.\\s+", "", lines)
}

#' The findings of a ledger that a cut of its text kept whole. A numbered
#' line the cut went through is a finding cut short, and is dropped, so every
#' finding carried forward is one the ledger holds word for word.
#' @noRd
ledger_whole <- function(ledger, text) {
  kept <- ledger_from_text(text)
  kept[kept %in% ledger]
}

#' The messages of one ledger edit.
#' @noRd
ledger_messages <- function(question, ledger, excerpt, premise = FALSE, cite = FALSE) {
  list(
    list(role = "system", content = ledger_system_prompt(premise, cite)),
    list(role = "user", content = paste0("Question: ", question)),
    list(role = "user", content = paste0("<ledger>\n",
                                         if (length(ledger)) ledger_text(ledger) else "(empty)",
                                         "\n</ledger>")),
    list(role = "user", content = paste0("<new_excerpt>\n", excerpt, "\n</new_excerpt>")),
    list(role = "user", content = paste0(
      "Reply with the edits, one per line: ADD: <finding>, REPLACE <n>: <finding>, or ",
      "DROP <n>. Reply NONE if the excerpt changes nothing.")))
}

#' A ledger reply with each line that gives the premise verdict bare
#' ("FALSE_PREMISE: ...") turned into the ADD that was asked for. A verdict
#' whose sentence is on the next line takes that line. One that says the
#' premise is false and the document silent at once found nothing, as
#' premise_reply() reads it. Every other line is as it was.
#' @noRd
ledger_premise <- function(reply) {
  lines <- trimws(strsplit(as_chr1(reply, ""), "\n", fixed = TRUE)[[1]])
  lines <- lines[nzchar(lines)]
  for (i in seq_along(lines)) {
    corr <- premise_correction(lines[i])
    if (is.null(corr)) next
    if (identical(corr, .gr_premise_unstated) && i < length(lines) &&
        ledger_edits(character(0), lines[i + 1L])$recognised == 0L) {
      corr <- premise_correction(paste(lines[i], lines[i + 1L]))
      lines[i + 1L] <- ""
    }
    lines[i] <- if (is_not_found(corr)) "NONE" else paste("ADD:", premise_finding(corr))
  }
  paste(lines, collapse = "\n")
}

#' Read a reply's edits and apply them to a ledger.
#'
#' One edit per line: `ADD: <finding>`, `REPLACE <n>: <finding>`, `DROP <n>`,
#' or `NONE`. The forms a model commonly wraps these in are read too: a
#' bullet or a list number before the edit (`- ADD:`, `1. ADD:`), markdown
#' emphasis around the keyword or the whole line (`**ADD:** x`, `**ADD: x**`),
#' a dash with white space on both sides in place of the colon after REPLACE's
#' number (`REPLACE 3 - x`), and several numbers or a range on one DROP line
#' (`DROP 1 and 2`, `DROP 1, 2`, `DROP 1-3`, `DROP 1 to 3`). A list may also be
#' written `1, 2, and 3`, `1; 2`, `1/2`, `1 + 2` or `1 and finding 2`, when only
#' a remark follows it: in `DROP 2; finding 3 covers it` the 3 is not in the
#' list. A number left out so, or behind an `or`, is counted once a line as
#' ignored. Numbers always name findings as the request
#' showed them, whatever the order of the lines.
#'
#' A finding's own text is kept word for word, its markdown included. Only
#' the markers that belong to a wrapped keyword are taken off: those directly
#' after the colon (`**ADD:** x`), and, when the line opened with emphasis
#' that was not closed next to the keyword, the same markers at its end
#' (`**ADD: x**`).
#'
#' Nothing is guessed: a line that is none of these is left out and counted.
#' @return A list: `ledger`, the ledger after the edits; `applied`, the edits
#'   that changed it or added to it; `ignored`, edits that were read but named
#'   a finding the ledger does not have, or carried no text; `none`, the NONE
#'   lines; `recognised`, the lines read as an edit or as NONE; `unparsed`,
#'   the non-blank lines that were neither.
#' @noRd
ledger_edits <- function(ledger, reply) {
  lines <- trimws(strsplit(as_chr1(reply, ""), "\n", fixed = TRUE)[[1]])
  lines <- lines[nzchar(lines)]
  n <- length(ledger)
  keep <- rep(TRUE, n)
  out <- ledger
  added <- character(0)
  applied <- 0L; ignored <- 0L; none <- 0L; unparsed <- 0L
  em <- "[*_`]*"
  # A bullet, then a list number, then emphasis, each optional. The list
  # number is taken off only when a keyword follows it, so a line that is
  # prose starting with a number stays what it is.
  lead <- paste0("^(?:[-+]\\s*|\\*\\s+)?(?:\\(?[0-9]+[.)]\\s+)?(?=", em,
                 "\\s*(?:ADD|REPLACE|DROP|NONE)\\b)")
  # The finding after a keyword. `rest` is the line after the keyword's
  # separator, untrimmed; `opening` the emphasis markers the line opened with
  # ("" for none); `kw_closed` whether markers sat between the keyword and
  # its separator (`**ADD**: x`), which closes that emphasis there.
  finding <- function(rest, opening, kw_closed) {
    if (grepl("^[*_`]+(\\s|$)", rest)) {
      rest <- sub("^[*_`]+", "", rest)
    } else if (nzchar(opening) && !kw_closed) {
      rest <- trimws(rest, "right")
      closing <- paste(rev(strsplit(opening, "", fixed = TRUE)[[1]]), collapse = "")
      if (endsWith(rest, closing)) rest <- substr(rest, 1L, nchar(rest) - nchar(closing))
    }
    trimws(rest)
  }
  # The part of `ln` that `pattern` matches at its start ("" for none), and
  # what follows.
  split_at <- function(pattern, ln) {
    head <- c(regmatches(ln, regexpr(pattern, ln, perl = TRUE, ignore.case = TRUE)), "")[1L]
    list(head = head, rest = substr(ln, nchar(head) + 1L, nchar(ln)))
  }
  sep_add <- paste0("^ADD", em, "\\s*:")
  # A colon, or a dash with white space on both sides: `REPLACE 2 -5 degrees`
  # is not a replacement.
  sep_replace <- paste0("^REPLACE", em, "\\s+#?([0-9]+)", em,
                        "(?:\\s*:|\\s+(?:-|\u2013|\u2014)(?=", em, "(?:\\s|$)))")
  drop_item <- "#?[0-9]+(?:\\s*(?:-|\u2013|\u2014|to\\b|through\\b)\\s*#?[0-9]+)?"
  drop_nums <- paste0("^((?:\\s*(?:,|&|and\\b)?\\s*", drop_item, ")+)")
  # What may follow such a list: more numbers behind another separator. The
  # group is atomic, so a number or a range is taken whole or not at all, and
  # the list has to end there: at the end of the line, a remark in brackets
  # that closes it, a full stop, a colon, a dash with a space on both sides, or
  # a reason. `or` is not a separator: it does not say which one goes.
  gap <- "[*_`\\s]*"
  drop_word <- "(?:(?:findings?|items?|numbers?|no[.]?)\\s*)*"
  drop_sep <- paste0("(?:", gap, "(?:[,;/&+]|(?:and|plus|also|as\\s+well\\s+as)\\b))+", gap)
  drop_tail <- paste0("^(?>(?:(?:", drop_sep, drop_word, "|\\s+)", drop_item, "(?![0-9]))+)",
                      "(?=", gap, "(?:[.!]?", gap, "$|\\([^()]*\\)[.!]?", gap, "$|[.](?![0-9])|:|",
                      "(?:because|since)\\b)|\\s+(?:-|\u2013|\u2014)\\s)")
  # A further number, or another edit, in what is left of the line.
  drop_more <- paste0("^", gap, "(?:\\([^()]*\\)", gap, ")?(?:", gap,
                      "(?:[,;/&+]|[.]{2,}|\u2026|\u2010|\u2011|\u2012|\u2212|",
                      "(?:and|or|plus|also|then|as\\s+well\\s+as|thru|until|up\\s+to)\\b))+", gap,
                      "(?:(?:(?:DROP|REPLACE)", em, "\\s*:?\\s*)?", drop_word, "[(\\[]?#?[0-9]|ADD", em, "\\s*:)")
  for (ln in lines) {
    ln <- sub(lead, "", ln, perl = TRUE, ignore.case = TRUE)
    opening <- ""
    if (grepl("^[*_`]+\\s*(?:ADD|REPLACE|DROP|NONE)\\b", ln, perl = TRUE, ignore.case = TRUE)) {
      opening <- regmatches(ln, regexpr("^[*_`]+", ln))
      ln <- sub("^[*_`]+\\s*", "", ln)
    }
    if (grepl(paste0("^NONE", em, "[.]?", em, "$"), ln, ignore.case = TRUE)) {
      none <- none + 1L
    } else if (grepl(sep_add, ln, ignore.case = TRUE)) {
      at <- split_at(sep_add, ln)
      f <- finding(at$rest, opening, grepl("[*_`]", at$head))
      if (nzchar(f)) { added <- c(added, f); applied <- applied + 1L } else ignored <- ignored + 1L
    } else if (grepl(sep_replace, ln, ignore.case = TRUE, perl = TRUE)) {
      at <- split_at(sep_replace, ln)
      k <- suppressWarnings(as.integer(sub(sep_replace, "\\1", at$head,
                                           ignore.case = TRUE, perl = TRUE)))
      f <- finding(at$rest, opening, grepl("[*_`]", at$head))
      if (!is.na(k) && k >= 1L && k <= n && nzchar(f)) {
        out[k] <- f; applied <- applied + 1L
      } else ignored <- ignored + 1L
    } else if (grepl(paste0("^DROP", em, "\\s*:?\\s*#?[0-9]"), ln, ignore.case = TRUE)) {
      rest <- sub(paste0("^DROP", em, "\\s*:?"), "", ln, ignore.case = TRUE)
      at <- split_at(drop_nums, rest)
      nums <- at$head
      tail <- split_at(drop_tail, at$rest)$head
      if (nzchar(tail)) nums <- paste0(nums, tail)
      else if (grepl(drop_more, at$rest, perl = TRUE, ignore.case = TRUE)) ignored <- ignored + 1L
      items <- regmatches(nums, gregexpr(drop_item, nums, perl = TRUE, ignore.case = TRUE))[[1]]
      for (item in items) {
        ks <- suppressWarnings(as.integer(regmatches(item, gregexpr("[0-9]+", item))[[1]]))
        if (length(ks) == 2L) {
          # A range: every finding from the first number to the second. One
          # that runs backwards, or past what the ledger holds, is counted
          # once as ignored for the part that names nothing.
          if (anyNA(ks) || ks[2] < ks[1]) { ignored <- ignored + 1L; next }
          if (ks[1] < 1L || ks[2] > n) ignored <- ignored + 1L
          ks <- if (ks[1] <= n && ks[2] >= 1L) seq.int(max(ks[1], 1L), min(ks[2], n)) else integer(0)
        }
        for (k in ks) {
          if (!is.na(k) && k >= 1L && k <= n && keep[k]) {
            keep[k] <- FALSE; applied <- applied + 1L
          } else ignored <- ignored + 1L
        }
      }
    } else {
      unparsed <- unparsed + 1L
    }
  }
  list(ledger = c(out[keep], added), applied = applied, ignored = ignored, none = none,
       recognised = applied + ignored + none, unparsed = unparsed)
}

#' Apply a reply's edits to a ledger and return the ledger. Lines that are
#' not edits are left out; an edit that names a finding the ledger does not
#' have is left out too. ledger_edits() counts both.
#' @noRd
ledger_apply <- function(ledger, reply) ledger_edits(ledger, reply)$ledger

#' The answer from a finished ledger: one request, or NOT_IN_DOCUMENT with
#' none when the ledger is empty.
#' @noRd
ledger_answer <- function(ledger, question, client, spec, trace) {
  if (!length(ledger)) return(list(text = .NOT_FOUND))
  # Asked for only when a finding carries a chunk id: with none, the model
  # could only invent them (see skim).
  cite <- isTRUE(spec$cite) && length(cited_chunks(ledger_text(ledger))) > 0L
  cite_dropped <- isTRUE(spec$cite) && !cite
  res <- hr_call(client, answer_messages(question, ledger_text(ledger), cite = cite,
                                         label = "Findings", restate = restate_how(spec),
                                         premise = spec$premise),
                 model = spec$model, max_output = spec$max_answer_tokens,
                 temperature = spec$temperature, trace = trace, label = "refine.answer",
                 effort = spec$effort, closing = TRUE)
  if (is_refused(res) || !usable_text(res)) {
    return(list(text = paste(ledger, collapse = "\n"), joined = TRUE, failed = !is_refused(res),
                error = unanswered_note(res), cite_dropped = cite_dropped))
  }
  list(text = res$text, cut = reply_partial(res), cite_dropped = cite_dropped)
}
