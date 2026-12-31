# doc-corpus-ahead.R: read a group of documents at once, for a loop that takes
# their answers one at a time.
#
# WHY IT IS SPLIT THIS WAY
# Duplicate detection, the resume store and the run's ceilings in read_corpus()
# all depend on order, so the loop stays as it is. What can overlap is the
# waiting: a screening request does not depend on the reply to another. So a
# group of documents is prepared here in order, their requests go out through
# gr_lapply(), and the loop then finds each answer ready, with the trace of
# what it cost, and records it as if it had just been read.
#
# A batch cannot be stopped part way, so a group has to fit inside every limit
# before it is sent, with each reply priced at its longest. Near a limit no
# group fits and the loop reads one document at a time, as it always has.

# Documents in a group for each request in flight. The workers are started for
# each group, which takes about a second, so a group has to be worth it; an
# interrupted group loses its replies, so it should not be the whole run.
.gr_ahead_each <- 10L

#' How many documents may be read at once here: `concurrent`, or 1, with a
#' warning, when the packages that run workers are missing.
#' @noRd
can_read_ahead <- function(concurrent) {
  if (concurrent <= 1L) return(1L)
  if (requireNamespace("future", quietly = TRUE) &&
      requireNamespace("future.apply", quietly = TRUE)) return(concurrent)
  gr_warn(paste0("`concurrent` needs the 'future' and 'future.apply' packages; reading one ",
                 "document at a time instead."), class = "gr_parallel_unavailable")
  1L
}

#' A document's own trace, held to what the run's governor has left.
#' @noRd
corpus_doc_trace <- function(trace, rec, question, label) {
  sub <- hr_trace(meta = list(recipe = rec$name, question = question, source = label),
                  governor = fork_governor(trace))
  trace_inherit_draw(sub, trace, follow = trace)
  sub
}

#' What a trace adds to a corpus run's own counters: its cost as corpus_cost()
#' splits it, and what its replayed calls cost when they were recorded.
#' @noRd
corpus_spend <- function(trace) {
  c(corpus_cost(trace), list(replayed = as_num1(trace$replayed_usd, 0)))
}

#' What the documents of a group the loop has not taken yet have cost, those
#' only segmented included: requests, and US dollars where a price is known.
#' They are on their own traces, so the run's trace does not show them.
#' @noRd
ahead_cost <- function(ahead) {
  calls <- usd <- 0
  for (a in ahead) if (as_num1(a$trace$calls, 0) > 0) {
    calls <- calls + as_num1(a$trace$calls, 0)
    cost <- corpus_spend(a$trace)
    usd <- usd + cost$priced + cost$replayed
  }
  c(calls = calls, usd = usd)
}

#' The run's governor for a document read by itself while others of a group
#' wait: what the run has left, less what those used.
#' @noRd
ahead_governor <- function(trace, ahead) {
  gov <- fork_governor(trace)
  for (a in ahead) if (as_num1(a$trace$calls, 0) > 0) gov <- governor_less(gov, a$trace)
  gov
}

#' A governor less what `trace` used of its limits, or NULL without one. The
#' time limit is a clock and not a sum, so it stays as it is.
#' @noRd
governor_less <- function(gov, trace) {
  if (is.null(gov)) return(NULL)
  own <- trace$governor
  on.exit(trace$governor <- own)
  trace$governor <- gov
  out <- fork_governor(trace)
  out$max_wall_clock_s <- gov$max_wall_clock_s
  out
}

#' The hash two sources with the same cleaned text share.
#' @noRd
corpus_text_hash <- function(doc) {
  h <- gr_hash(list("readgpt-doc-v1", key_text(doc$text)))
  # A document with pages that never became text is not a copy of one that
  # was read in full, even when the text that did come out is the same.
  # Documents read in full keep the hash they always had.
  if (length(doc$stats$unread_pages)) h <- gr_hash(list(h, doc$stats$unread_pages))
  h
}

#' Ingest and segment one source, keeping its warnings for the loop to raise.
#'
#' NULL when it is a copy (`is_copy(hash)`), which nothing should segment, or
#' when it fails: the loop then reads it as usual and reports what happened.
#' A failure after a segmenter's own requests leaves their cost with `trace`,
#' and on `sub` for the caller to count against the run's ceilings.
#' @noRd
prepare_document <- function(src, rec, client, trace, sub, is_copy) {
  held <- list()
  out <- tryCatch(withCallingHandlers({
    doc <- gr_ingest(src, rec$ingest, trace = sub)
    h <- corpus_text_hash(doc)
    if (!is_copy(h)) {
      list(doc = doc, hash = h,
           chunks = gr_segment(doc, segment_for_read(rec$segment, rec$read), client = client,
                               trace = sub))
    }
  }, warning = function(w) {
    held[[length(held) + 1L]] <<- w
    invokeRestart("muffleWarning")
  }), error = function(e) NULL)
  if (is.null(out)) {
    if (sub$calls > 0L) trace_absorb(trace, sub)
    return(NULL)
  }
  c(out, list(trace = sub, warnings = held))
}

#' The function a group's items run: one document's read, with the trace of it.
#'
#' Made here, so that it carries only what it uses. Written inside
#' read_ahead(), it took that function's frame to every worker: all the
#' documents, and the run's trace with every step so far.
#' @noRd
ahead_reader <- function(question, client, spec) {
  force(question); force(client); force(spec)
  here <- Sys.getpid()
  function(ch, trace) {
    # In a worker the trace is this document's alone. In this process it may
    # be the whole group's, so the document gets one of its own.
    own <- trace
    if (Sys.getpid() == here) {
      own <- hr_trace(governor = fork_governor(trace))
      trace_inherit_draw(own, trace)
      on.exit(trace_absorb(trace, own), add = TRUE)
    }
    started <- Sys.time()
    answer <- tryCatch(gr_read(ch, question, client, spec, trace = own), error = function(e) {
      # Every other document would fail the same way, so the group ends here.
      if (inherits(e, "gr_auth_error")) stop(e)
      e
    })
    list(answer = answer, trace = own,
         seconds = as.numeric(difftime(Sys.time(), started, units = "secs")))
  }
}

#' The most calls and US dollars reading one prepared document can take. The
#' prompt around the excerpt is counted from what screening puts there.
#' @noRd
screen_worst <- function(chunks, question, client, spec) {
  n <- max(1L, as_int1(spec[["samples"]], 1L))
  shown <- sum(chunks$chunks$tokens)
  cap <- as_int1(spec[["screen_tokens"]], NA_integer_)
  if (!is.na(cap)) shown <- min(shown, cap)
  include <- as.character(spec[["include"]])
  exclude <- as.character(spec[["exclude"]])
  schema <- as_json(screen_schema_per_criterion(include, exclude))
  around <- sum(hr_count_tokens(c(.gr_prompts$screen_system, .gr_per_criterion_instruction,
                                  question, include, exclude, schema)))
  # Room for the headings and the note about a cut excerpt.
  tokens <- shown + around + 200
  usd <- batch_item_usd(client, spec$model %||% client$model, tokens, spec$max_answer_tokens)
  c(calls = n, usd = n * as_num1(usd, 0),
    tokens = n * (tokens + as_num1(spec$max_answer_tokens, 0)))
}

#' Read the documents from `from` on, as many at once as `concurrent` and the
#' limits allow.
#'
#' `stored(j)` gives what the store holds for a source, which needs no reading,
#' or NULL, and `is_copy(hash)` says a text was read already; under `copies`, a
#' text met twice in the group is read once too. The loop deals with all of
#' those.
#'
#' Returns `read`, a list by index of what the loop needs for each document
#' (`doc`, `hash`, `chunks`, `trace`, `warnings`, `answer` or the error it ended
#' with, `seconds`), and `upto`, the last source in it or passed over. One that
#' was prepared and did not fit is in it without an `answer`: the loop reads
#' it, and nothing its segmenter was paid for is paid for again. `failed` is
#' what documents that could not be prepared cost all the same (corpus_spend()
#' of each). That is on the run's trace already, and in no other count.
#'
#' A group whose worker process was killed has no answers either. Under
#' `on_error = "continue"` its documents are in `read` without one and `lost`
#' is what the lost requests are known to have cost, so the loop reads them one
#' at a time. Otherwise the error is the run's.
#' @noRd
read_ahead <- function(from, sources, labels, question, rec, client, trace, concurrent,
                       usd_left = NULL, calls_left = NULL, stored, is_copy, copies = TRUE,
                       on_error = "stop") {
  gov <- fork_governor(trace)
  # What is left of each limit on the run. Limits that hold for one document
  # at a time (no governor) are not the group's to share.
  least <- function(...) min(Inf, vapply(list(...), as_num1, numeric(1), Inf), na.rm = TRUE)
  limits <- function() {
    c(calls = least(gov$max_calls, calls_left), usd = least(gov$max_cost_usd, usd_left),
      tokens = least(gov$max_tokens_total))
  }
  room <- limits()
  paid <- FALSE
  failed <- list()
  ready <- list()
  most <- c(calls = 0, usd = 0, tokens = 0)
  hashes <- character(0)
  copy <- function(h) is_copy(h) || (copies && h %in% hashes)
  spare <- NULL
  j <- from
  while (j <= length(sources) && length(ready) < concurrent * .gr_ahead_each) {
    # What preparing the documents before this one cost is gone from the group's
    # room, so that a segmenter that asks a model cannot pass a limit here.
    if (paid && any(room <= 0)) break
    held <- stored(j)
    hashes <- c(hashes, held$doc_hash)
    d <- NULL
    if (is.null(held)) {
      own <- corpus_doc_trace(trace, rec, question, labels[[j]])
      if (paid && !is.null(gov)) {
        time <- own$governor$max_wall_clock_s
        own$governor <- gov
        own$governor$max_wall_clock_s <- time
      }
      d <- prepare_document(sources[[j]], rec, client, trace, own, copy)
      if (own$calls > 0L) {
        paid <- TRUE
        cost <- corpus_spend(own)
        if (is.null(d)) failed <- c(failed, list(cost))
        if (!is.null(gov)) gov <- governor_less(gov, own)
        if (!is.null(calls_left)) calls_left <- calls_left - own$calls
        if (!is.null(usd_left)) usd_left <- usd_left - cost$priced - cost$replayed
        room <- limits()
      }
    }
    if (!is.null(d)) {
      # Shares are equal, so each document needs room for the largest.
      needs <- pmax(most, screen_worst(d$chunks, question, client, rec$read)[names(most)])
      if (any((length(ready) + 1L) * needs > room)) {
        spare <- stats::setNames(list(d), j)
        break
      }
      most <- needs
      ready[[as.character(j)]] <- d
      hashes <- c(hashes, d$hash)
    }
    j <- j + 1L
  }
  out <- list(read = c(ready, spare), upto = if (is.null(spare)) j - 1L else j, failed = failed)
  n <- length(ready)
  # The last preparations may have used room the group was counted into.
  if (n < 2L || (paid && any(n * most > room))) return(out)

  # Without a governor each document has the limits for one read, so the group
  # has that many times them, and each item's equal share is its own.
  if (is.null(gov)) {
    times <- function(name) {
      v <- hr_options(name)
      if (is.null(v)) NULL else n * v
    }
    gov <- hr_governor(max_calls = times("max_calls"), max_cost_usd = times("max_cost_usd"),
                       max_tokens_total = times("max_tokens_total"))
    limits <- c("max_calls", "max_cost_usd", "max_tokens_total", "max_output_tokens")
    attr(gov, "set_by") <- stats::setNames(sprintf("hr_options(%s =)", limits), limits)
  }
  group <- hr_trace(meta = trace$meta, governor = gov)
  trace_inherit_draw(group, trace)
  # A group that ends early leaves the count of what it sent on its trace, and
  # nothing else will hand that to the run.
  taken <- FALSE
  on.exit(if (!taken) {
    trace_absorb(trace, group)
    for (d in out$read) trace_absorb(trace, d$trace)
  }, add = TRUE)
  got <- tryCatch(
    gr_lapply(lapply(unname(ready), `[[`, "chunks"), ahead_reader(question, client, rec$read),
              parallel = TRUE, workers = concurrent, label = "document", trace = group,
              client = client),
    error = function(e) {
      # A bad key fails every document, so it ends the run as it always does.
      if (identical(on_error, "stop") || inherits(e, "gr_auth_error")) stop(e)
      e
    })
  if (inherits(got, "condition")) {
    gr_warn(sprintf(paste0("A group of %d documents was read in parallel and its replies were ",
                           "lost: %s. Its %d request(s) are counted. These documents and the ",
                           "rest are read one at a time."), n,
                    sub("[.[:space:]]*(\n.*)?$", "", conditionMessage(got)),
                    as.integer(group$calls)), class = "gr_group_lost")
    taken <- TRUE
    trace_absorb(trace, group)
    out$lost <- corpus_spend(group)
    return(out)
  }
  taken <- TRUE

  for (k in seq_len(n)) {
    d <- out$read[[k]]
    trace_absorb(d$trace, got[[k]]$trace)
    d$answer <- got[[k]]$answer
    if (inherits(d$answer, "gr_answer")) d$answer$trace <- d$trace
    d$seconds <- got[[k]]$seconds
    out$read[[k]] <- d
  }
  out
}
