# core-ui-report-conversation.R: the conversation section of hr_trace_html().
#
# A conversation's trace holds its requests and the conversation.* steps
# that record each change to the history. Those steps name the turns a
# change touched, and a change that comes with a request is recorded after
# it, so they cannot say which turns a given request carried. hr_say()
# therefore records in each request step the turns it carried, those it sent
# as a stub or inside a summary, and the restart in force
# (conversation_mark_request() in core-conversation.R). This section reads
# those records for the history of each request, and the live conversation
# for the turns and the ledger as they stand now. It makes no request: the
# token counts are local, and the ledger is read, never proposed.

#' Whether `conv` was recorded in the trace of `rp`.
#' @noRd
report_conversation_here <- function(conv, rp) {
  if (is.null(conv) || is.null(rp) || !inherits(conv$trace, "gr_trace")) return(FALSE)
  id <- as_chr1(conv$trace$run_id, NA_character_)
  !is.na(id) && identical(id, rp$run_id_raw)
}

#' The conversation section for a conversation whose trace is not among the
#' traces of the report: its trace is prepared as a trace of the report
#' would be, masked and with the same withheld values, and the section says
#' so.
#' @noRd
report_conversation_apart <- function(conv, text) {
  rp <- report_prepare(list(input = conv$trace, path = NA_character_, role = "trace"), text)
  report_conversation(conv, rp, apart = TRUE)
}

#' The conversation section. `rp` is the prepared trace the conversation was
#' recorded in, whose masked steps give the history of each request and the
#' changes. Headings sit one level under the trace's own sections: h2 in a
#' report of one trace, h3 inside a trace's section of a report of several.
#' @noRd
report_conversation <- function(conv, rp, apart = FALSE) {
  level <- if (identical(rp$h, "h2")) 2L else 3L
  h <- function(l, t) sprintf("<h%d>%s</h%d>", l, esc(t), l)
  cap <- rp$cap
  turns <- as.data.frame(conv)
  ledger <- if (!is.null(conv$ledger)) {
    list(items = hr_ledger(conv, "items"), deltas = hr_ledger(conv, "deltas"))
  }
  # Every string the section can show from the conversation, masked before
  # it is escaped, as the trace is.
  m <- mask_secrets_walk(list(
    label = as_chr1(conv$label, "conversation"), text = turns$text,
    item_text = ledger$items$text, item_reason = ledger$items$reason,
    item_rejected = ledger$items$rejected, delta_why = ledger$deltas$why,
    delta_text = ledger$deltas$text))
  v <- m$value
  turns$text <- v$text
  if (!is.null(ledger)) {
    ledger$items$text <- v$item_text
    ledger$items$reason <- v$item_reason
    ledger$items$rejected <- v$item_rejected
    ledger$deltas$why <- v$delta_why
    ledger$deltas$text <- v$delta_text
  }
  run_id <- as_chr1(rp$trace$run_id, "not recorded")
  rows <- c(
    "Label" = report_withhold(v$label, rp),
    "Recorded in" = if (apart) {
      sprintf("trace %s, which is not among the traces above", run_id)
    } else {
      sprintf("trace %s", run_id)
    },
    "Condensing" = as_chr1(conv$condense, "none"),
    "Requests that went out" = as.character(as_int1(conv$requests, 0L)),
    "Restarts" = as.character(length(conv$restarts)),
    "Decisions ledger" = if (is.null(ledger)) "not kept" else "kept",
    "Masking" = sprintf("masked in this section: %d", as.integer(m$n)),
    "Text" = if (identical(rp$text, "none")) {
      "left out: the text of each turn and of the ledger"
    } else {
      "collapsed: the text of each turn is in a closed disclosure"
    })
  c(h(level, "Conversation"),
    "<p>The turns and the ledger as they stand now, then what each request carried.</p>",
    "<dl>", sprintf("<dt>%s</dt><dd>%s</dd>", esc(names(rows)), esc(rows)), "</dl>",
    report_conversation_turns(turns, rp, level + 1L, cap, conv$restart),
    report_conversation_requests(rp, turns, report_withhold_label(v$label, rp), level + 1L,
                                 conv$restarts, conv$number),
    report_conversation_changes(rp, level + 1L, conv$number),
    if (!is.null(ledger)) report_conversation_ledger(ledger, rp, level + 1L))
}

#' The turns as they stand now. "in the last request" is the `sent` column
#' of as.data.frame(conv): it describes the last request only, so it is not
#' called "sent". `restart` is the restart in force, whose message stands
#' for the turns it covers.
#' @noRd
report_conversation_turns <- function(turns, rp, level, cap, restart = NULL) {
  h <- sprintf("<h%d>Turns</h%d>", level, level)
  if (!nrow(turns)) return(c(h, "<p class=\"sub\">The conversation has no turns.</p>"))
  ids <- function(v) as.integer(unlist(v, use.names = FALSE))
  covered <- turns$id %in% ids(restart$covered)
  quoted <- turns$id %in% ids(restart$carried)
  n <- as_int1(restart$n, 0L)
  now <- ifelse(covered & quoted, sprintf("quoted in the message of restart %d", n),
                ifelse(covered, sprintf("left out: restart %d stands for it", n),
                       ifelse(turns$summarised, "in a summary",
                              ifelse(turns$masked, "masked", "whole"))))
  df <- data.frame(id = turns$id, role = turns$role, origin = turns$origin, tag = turns$tag,
                   tokens = turns$tokens,
                   "in the last request" = ifelse(turns$sent, "yes", "no"),
                   now = now, check.names = FALSE, stringsAsFactors = FALSE)
  text <- if (identical(rp$text, "collapsed")) {
    unlist(lapply(seq_len(nrow(turns)), function(i) {
      c(sprintf("<details><summary>Text of turn %d (%s)</summary>", turns$id[i],
                esc(turns$role[i])),
        sprintf("<pre>%s</pre>", esc(turns$text[i])), "</details>")
    }))
  }
  c(h,
    paste0("<p>\"now\" says how the next request would send each turn before any new ",
           "masking: whole, masked to a stub, inside a summary, quoted in a restart's ",
           "message, or left out because that message stands for it.</p>"),
    report_table(df, paste0(cap, "Turns of the conversation"), numeric_cols = c("id", "tokens")),
    text)
}

#' What each request carried, from the turns its trace step recorded. A turn
#' a restart covers and quotes is carried inside the restart's message;
#' `restarts` are the conversation's restarts, which say which turns those
#' are. `label` is the conversation's label as the steps of `rp$trace` hold
#' it, which is not one to print. `number` is conversation_number(), NULL for
#' a conversation that has none yet.
#' @noRd
report_conversation_requests <- function(rp, turns, label, level, restarts = list(), number = NA) {
  h <- sprintf("<h%d>What each request carried</h%d>", level, level)
  steps <- rp$trace$steps
  at <- which(vapply(steps, function(s) {
    is.list(s) && !identical(s$kind, "local") &&
      identical(as_chr1(s$label, NA_character_), label) &&
      is.list(s$detail) && !is.null(s$detail$turns) && report_conversation_own(s, number)
  }, logical(1)))
  if (!length(at)) {
    return(c(h, paste0("<p class=\"sub\">No request in this trace records the turns it ",
                       "carried: the conversation has sent none, or the trace was written ",
                       "before harnessr recorded them. The changes below are what the trace ",
                       "holds.</p>")))
  }
  ids_of <- function(v) as.integer(unlist(v, use.names = FALSE))
  out <- lapply(seq_along(at), function(k) {
    st <- steps[[at[k]]]
    d <- st$detail
    carried <- ids_of(d$turns)
    masked <- ids_of(d$masked)
    summarised <- ids_of(d$summarised)
    restart <- as_int1(d$restart, 0L)
    rec <- if (restart > 0L && restart <= length(restarts)) restarts[[restart]]
    quoted <- carried %in% ids_of(rec$covered)
    how <- ifelse(quoted, "quoted in the restart message",
                  ifelse(carried %in% summarised, "in a summary",
                         ifelse(carried %in% masked, "masked: sent as a stub", "whole")))
    pos <- match(carried, turns$id)
    df <- data.frame(turn = carried, role = turns$role[pos], tag = turns$tag[pos],
                     "sent as" = how, check.names = FALSE, stringsAsFactors = FALSE)
    ok <- isTRUE(st$ok)
    n <- as_int1(st$step, at[k])
    word <- if (ok) "ok" else "failed"
    after <- if (restart > 0L) {
      sprintf("after restart %d, whose message stood for the turns before it", restart)
    } else {
      "no restart"
    }
    line <- sprintf(paste0("Request %d, step %d: <span class=\"status %s\">%s</span>, ",
                           "%d turn(s): %d whole, %d masked, %d in a summary, %d quoted; %s"),
                    k, n, word, word, length(carried), sum(how == "whole"),
                    sum(how == "masked: sent as a stub"), sum(how == "in a summary"),
                    sum(quoted), after)
    c("<details>", sprintf("<summary>%s</summary>", line),
      report_table(df, sprintf("%sTurns carried by request %d", rp$cap, k),
                   numeric_cols = "turn"),
      "</details>")
  })
  c(h,
    sprintf(paste0("<p>%d request(s), in the order they were sent. Each lists the turns it ",
                   "carried as it sent them, which can differ from how the turns stand now.</p>"),
            length(at)),
    unlist(out))
}

#' Whether a step is that of the conversation with this number, NA for any
#' conversation. A step written before harnessr numbered them can be any
#' conversation's.
#' @noRd
report_conversation_own <- function(step, number) {
  if (identical(number, NA)) return(TRUE)
  of <- if (is.list(step$detail)) step$detail[["conversation", exact = TRUE]]
  is.null(of) || identical(as_int1(of, NA_integer_), number)
}

#' The conversation.* steps of the trace: the changes to the history. Under
#' text = "none" the detail is left out, as in the events table; the turn ids
#' each change touched are numbers and stay.
#' @noRd
report_conversation_changes <- function(rp, level, number = NA) {
  steps <- rp$trace$steps
  at <- which(vapply(steps, function(s) {
    is.list(s) && identical(s$kind, "local") &&
      startsWith(as_chr1(s$label, ""), "conversation.") && report_conversation_own(s, number)
  }, logical(1)))
  h <- sprintf("<h%d>Changes to the history</h%d>", level, level)
  if (!length(at)) {
    return(c(h, "<p class=\"sub\">The trace records no change to the history.</p>"))
  }
  ids <- function(d) {
    v <- suppressWarnings(as.integer(unlist(d$turns, use.names = FALSE)))
    if (!length(v) || anyNA(v)) {
      through <- as_int1(d$through, NA_integer_)
      return(if (is.na(through)) NA_character_ else sprintf("through %d", through))
    }
    paste(v, collapse = ", ")
  }
  df <- data.frame(
    step = vapply(at, function(i) as_int1(steps[[i]]$step, i), integer(1)),
    label = vapply(at, function(i) as_chr1(steps[[i]]$label, NA_character_), character(1)),
    epoch = vapply(at, function(i) {
      d <- steps[[i]]$detail
      if (is.list(d)) as_int1(d$epoch, NA_integer_) else NA_integer_
    }, integer(1)),
    turns = vapply(at, function(i) {
      d <- steps[[i]]$detail
      if (is.list(d)) ids(d) else NA_character_
    }, character(1)),
    stringsAsFactors = FALSE)
  if (identical(rp$text, "collapsed")) {
    df$detail <- vapply(at, function(i) {
      parts <- event_parts(steps[[i]]$detail)
      if (!length(parts)) NA_character_ else paste(parts, collapse = "; ")
    }, character(1))
  }
  c(h,
    paste0("<p>Masks, summaries, restarts and ledger changes, in the order the trace ",
           "recorded them. A change that came with a request is recorded after it.</p>"),
    report_table(df, paste0(rp$cap, "Changes to the conversation's history"),
                 numeric_cols = c("step", "epoch")))
}

#' The decisions ledger: a count by status, with all four statuses named,
#' the items and the log of changes. Text, reasons and rejected options only
#' under text = "collapsed".
#' @noRd
report_conversation_ledger <- function(ledger, rp, level) {
  words <- c(active = "active", open_question = "open question", superseded = "superseded",
             dropped = "dropped")
  it <- ledger$items
  counts <- vapply(names(words), function(s) sum(it$status %in% s), integer(1))
  head <- c(sprintf("<h%d>Decisions ledger</h%d>", level, level),
            sprintf("<p>Items by status: %s.</p>",
                    paste(sprintf("%s %d", words, counts), collapse = "; ")))
  items <- if (nrow(it)) {
    df <- data.frame(id = it$id, status = unname(words[it$status]),
                     turns = vapply(it$turns, function(t) paste(t, collapse = ", "), character(1)),
                     superseded_by = it$superseded_by,
                     locked = ifelse(it$locked, "yes", "no"), by = it$by,
                     stringsAsFactors = FALSE)
    if (identical(rp$text, "collapsed")) {
      df$text <- it$text
      df$reason <- it$reason
      df$rejected <- it$rejected
    }
    report_table(df, paste0(rp$cap, "Items of the decisions ledger"),
                 numeric_cols = c("id", "superseded_by"))
  } else {
    "<p class=\"sub\">The ledger has no items.</p>"
  }
  dl <- ledger$deltas
  deltas <- if (nrow(dl)) {
    df <- data.frame(seq = dl$seq, by = dl$by, op = dl$op, id = dl$id, new_id = dl$new_id,
                     applied = ifelse(dl$applied, "yes", "no"), turns = dl$turns,
                     stringsAsFactors = FALSE)
    if (identical(rp$text, "collapsed")) {
      df$why <- dl$why
      df$text <- dl$text
    }
    report_table(df, paste0(rp$cap, "Changes to the decisions ledger"),
                 numeric_cols = c("seq", "id", "new_id"))
  }
  c(head, items, deltas)
}

#' The conversation.* steps of a trace when the report has no conversation
#' for it: only the changes are listed.
#' @noRd
report_conversation_events <- function(rp) {
  has <- any(vapply(rp$trace$steps, function(s) {
    is.list(s) && identical(s$kind, "local") &&
      startsWith(as_chr1(s$label, ""), "conversation.")
  }, logical(1)))
  if (!has) return(NULL)
  level <- if (identical(rp$h, "h2")) 2L else 3L
  c(sprintf("<h%d>Conversation</h%d>", level, level),
    paste0("<p>The trace holds steps of a conversation. Pass the conversation to ",
           "hr_trace_html() as conversation to see its turns, its ledger and what each ",
           "request carried.</p>"),
    report_conversation_changes(rp, level + 1L))
}
