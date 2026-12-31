# core-conversation-ledger.R: the decisions ledger of a conversation.
#
# With hr_conversation(ledger = TRUE), a conversation keeps an itemised
# record of what it has settled: requirements, decisions, facts and open
# questions, each citing the turns it rests on. The ledger changes only by
# deltas (add, edit, supersede), never by a whole rewrite, and a superseded
# item is marked and kept. The caller writes deltas with hr_ledger_add(),
# hr_ledger_edit() and hr_ledger_supersede(). hr_ledger_propose() asks the
# model for deltas in a fixed JSON form; code checks each one before it is
# applied, and records the ones it rejects with the reason. The model
# proposes; code decides. Each delta, applied or rejected, is a
# "conversation.ledger" step in the trace.
#
# Each request of the conversation carries the active items and open
# questions as one message just before the newest user turn. The ledger is
# not a turn: the stored history never holds it.

#' The statuses a ledger item may have.
#' @noRd
.hr_ledger_status <- c("active", "open_question", "superseded", "dropped")

#' The kinds of delta.
#' @noRd
.hr_ledger_ops <- c("add", "edit", "supersede")

#' The schema of a proposal's reply. Every field is required and nullable,
#' as strict structured output asks; code checks each delta after parsing.
#' @noRd
.hr_ledger_schema <- list(
  type = "object", additionalProperties = FALSE, required = list("deltas"),
  properties = list(deltas = list(type = "array", items = list(
    type = "object", additionalProperties = FALSE,
    required = list("op", "id", "text", "status", "turns", "reason", "rejected"),
    properties = list(
      op = list(type = "string", enum = list("add", "edit", "supersede")),
      id = list(type = c("integer", "null")),
      text = list(type = c("string", "null")),
      status = list(type = c("string", "null")),
      turns = list(type = "array", items = list(type = "integer")),
      reason = list(type = c("string", "null")),
      rejected = list(type = c("string", "null")))))))

#' The instructions of a proposal request. Fixed: the documentation of
#' hr_ledger_propose() quotes it.
#' @noRd
.hr_ledger_instructions <- paste(
  "You keep the decisions ledger of a conversation: the requirements, decisions, facts and",
  "open questions it has settled. Read the new turns below and propose changes to the",
  "ledger. Reply with JSON only, in the form {\"deltas\": [...]}. Each delta has the fields",
  "op, id, text, status, turns, reason and rejected.",
  "op \"add\" adds an item: give its text and status (\"active\" or \"open_question\"), and",
  "id null.",
  "op \"edit\" changes item id: give the new text, or the new status (\"active\",",
  "\"open_question\" or \"dropped\"), and null for what stays.",
  "op \"supersede\" replaces item id with a new item: give the new item's text.",
  "turns lists the ids of the turns the item rests on; every delta cites at least one.",
  "reason says why; rejected names an option the conversation turned down; null when there",
  "is none.",
  "Copy figures, quotes, ids and constraints verbatim. Do not add an item the ledger",
  "already holds. Do not change an item marked locked. Reply {\"deltas\": []} when",
  "nothing changed.")

#' The ledger's state for a new conversation, or NULL when it keeps none.
#' @noRd
conv_ledger_new <- function(ledger, propose) {
  if (!isTRUE(ledger)) return(NULL)
  list(items = list(), log = list(), next_id = 1L, seen = -1L, propose = isTRUE(propose))
}

#' The ledger settings of hr_conversation(), checked.
#' @noRd
check_ledger_settings <- function(ledger, propose) {
  flag <- function(x) is.logical(x) && length(x) == 1L && !is.na(x)
  if (!flag(ledger)) gr_abort("`ledger` must be TRUE or FALSE.", class = "gr_bad_setting")
  if (!flag(propose)) gr_abort("`ledger_propose` must be TRUE or FALSE.", class = "gr_bad_setting")
  if (propose && !ledger) {
    gr_abort("`ledger_propose = TRUE` needs `ledger = TRUE`.", class = "gr_bad_setting")
  }
  invisible(TRUE)
}

#' A conversation that keeps a ledger, or an error.
#' @noRd
conv_ledger_need <- function(conv) {
  check_conversation(conv)
  if (is.null(conv$ledger)) {
    gr_abort("This conversation keeps no ledger. Start it with hr_conversation(ledger = TRUE).",
             class = "gr_bad_setting")
  }
  conv
}

#' An item id as an integer, or as it is when past the integer range: no item
#' has such an id, and a refusal can then name the one that was given.
#' @noRd
conv_ledger_id <- function(id) {
  if (abs(id) > .Machine$integer.max) as.numeric(id) else as.integer(id)
}

#' The position of item `id` in the ledger, or NA.
#' @noRd
conv_ledger_index <- function(conv, id) {
  ids <- vapply(conv$ledger$items, function(it) it$id, integer(1))
  if (is.null(id) || length(id) != 1L || is.na(id)) return(NA_integer_)
  match(conv_ledger_id(id), ids)
}

#' Turn ids, as a sorted integer vector, or NULL when `x` is not whole
#' numbers.
#' @noRd
conv_ledger_turn_ids <- function(x) {
  x <- unlist(x, use.names = FALSE)
  if (is.null(x) || (is.list(x) && !length(x))) return(integer(0))
  if (!is.numeric(x) || anyNA(x) || any(x != round(x)) || any(abs(x) > .Machine$integer.max)) {
    return(NULL)
  }
  sort(unique(as.integer(x)))
}

#' One string, or NULL for a NULL or blank value.
#' @noRd
conv_ledger_text <- function(x) {
  if (is.null(x) || !is_one_text(x)) return(NULL)
  mark_utf8(trimws(repair_utf8(x)))
}

#' Whether a ledger item is a pinned requirement: it rests on a pinned turn
#' the user wrote.
#' @noRd
conv_ledger_pinned <- function(conv, item) {
  any(vapply(conv$turns, function(t) {
    t$id %in% item$turns && identical(t$origin, "user") && identical(t$tag, "pinned")
  }, logical(1)))
}

#' Why a delta cannot be applied, or NULL when it can. `by` is "caller" or
#' "model": the model may not touch a locked item, and may not change the
#' text or status of a pinned requirement or supersede it.
#' @noRd
conv_ledger_check <- function(conv, d, by) {
  if (!is.character(d$op) || length(d$op) != 1L || is.na(d$op) || !d$op %in% .hr_ledger_ops) {
    return("the op is not add, edit or supersede")
  }
  if (is.null(d$turns)) return("its turns are not turn ids")
  if (!length(d$turns)) return("it cites no turn")
  have <- vapply(conv$turns, function(t) t$id, integer(1))
  gone <- setdiff(d$turns, have)
  if (length(gone)) {
    return(sprintf("it cites turn %s, which the conversation does not have",
                   paste(gone, collapse = ", ")))
  }
  if (!is.null(d$status_raw) && is.null(d$status)) return("its status is not one string")
  if (d$op == "add") {
    if (is.null(d$text)) return("an add needs text")
    if (!is.null(d$status) && !d$status %in% c("active", "open_question")) {
      return("an add's status must be \"active\" or \"open_question\"")
    }
    return(NULL)
  }
  if (is.null(d$id)) return(sprintf("a %s must name an item id", d$op))
  i <- conv_ledger_index(conv, d$id)
  if (is.na(i)) return(sprintf("item %.0f does not exist", d$id))
  it <- conv$ledger$items[[i]]
  if (identical(it$status, "superseded")) {
    return(sprintf("item %d is already superseded by item %d", it$id, it$superseded_by))
  }
  if (by == "model" && isTRUE(it$locked)) return(sprintf("item %d is locked by the caller", it$id))
  changes <- FALSE
  if (d$op == "edit") {
    if (is.null(d$text) && is.null(d$status) && is.null(d$reason) && is.null(d$rejected) &&
        is.null(d$lock) && !length(setdiff(d$turns, it$turns))) {
      return("an edit must change something")
    }
    if (!is.null(d$status) && !d$status %in% c("active", "open_question", "dropped")) {
      return("an edit's status must be \"active\", \"open_question\" or \"dropped\"")
    }
    changes <- (!is.null(d$text) && !identical(d$text, it$text)) ||
      (!is.null(d$status) && !identical(d$status, it$status))
  } else {
    if (is.null(d$text)) return("a supersede needs the new item's text")
    if (!is.null(d$status) && !d$status %in% c("active", "open_question")) {
      return("a supersede's status must be \"active\" or \"open_question\"")
    }
    changes <- TRUE
  }
  # Code cannot tell whether a turn the model cites changes the requirement,
  # so only the caller may change one.
  if (by == "model" && changes && conv_ledger_pinned(conv, it)) {
    return(sprintf(paste0("item %d is a pinned requirement; a proposal may not change its ",
                          "text or status or supersede it"), it$id))
  }
  NULL
}

#' Apply a delta that passed conv_ledger_check(). Returns the id of the item it
#' added, or NA for an edit.
#' @noRd
conv_ledger_apply <- function(conv, d, by) {
  L <- conv$ledger
  item <- function(id) list(
    id = id, text = d$text, status = d$status %||% "active", turns = d$turns,
    superseded_by = NA_integer_, reason = d$reason %||% NA_character_,
    rejected = d$rejected %||% NA_character_, locked = isTRUE(d$lock), by = by)
  new_id <- NA_integer_
  if (d$op == "add") {
    new_id <- L$next_id
    L$items[[length(L$items) + 1L]] <- item(new_id)
    L$next_id <- new_id + 1L
  } else {
    i <- conv_ledger_index(conv, d$id)
    it <- L$items[[i]]
    if (d$op == "edit") {
      if (!is.null(d$text)) it$text <- d$text
      if (!is.null(d$status)) it$status <- d$status
      if (!is.null(d$reason)) it$reason <- d$reason
      if (!is.null(d$rejected)) it$rejected <- d$rejected
      if (!is.null(d$lock)) it$locked <- isTRUE(d$lock)
      it$turns <- sort(unique(c(it$turns, d$turns)))
      L$items[[i]] <- it
    } else {
      new_id <- L$next_id
      it$status <- "superseded"
      it$superseded_by <- new_id
      L$items[[i]] <- it
      L$items[[length(L$items) + 1L]] <- item(new_id)
      L$next_id <- new_id + 1L
    }
  }
  conv$ledger <- L
  new_id
}

#' Record a delta, applied or not, in the ledger's log and the trace.
#' @noRd
conv_ledger_record <- function(conv, d, by, applied, why = NULL, new_id = NA_integer_) {
  L <- conv$ledger
  entry <- list(
    seq = length(L$log) + 1L, by = by, op = as_chr1(d$op, NA_character_),
    id = as_int1(d$id), new_id = as.integer(new_id),
    applied = applied, why = why %||% NA_character_,
    turns = if (is.null(d$turns)) integer(0) else d$turns,
    text = d$text %||% NA_character_)
  L$log[[length(L$log) + 1L]] <- entry
  conv$ledger <- L
  conversation_note(conv, "conversation.ledger", list(
    op = entry$op, id = entry$id, new_id = entry$new_id, by = by, applied = applied,
    why = entry$why, turns = entry$turns))
  invisible(entry)
}

#' Check, apply and record one delta. Returns the log entry.
#' @noRd
conv_ledger_delta <- function(conv, d, by) {
  why <- conv_ledger_check(conv, d, by)
  if (!is.null(why)) return(conv_ledger_record(conv, d, by, FALSE, why))
  new_id <- conv_ledger_apply(conv, d, by)
  conv_ledger_record(conv, d, by, TRUE, new_id = new_id)
}

#' A caller's delta, built from the arguments of hr_ledger_add() and the
#' others. Errors name the argument; the checks of conv_ledger_check() follow.
#' @noRd
conv_ledger_caller_delta <- function(op, id = NULL, text = NULL, status = NULL, turns = NULL,
                                reason = NULL, rejected = NULL, lock = NULL) {
  one_or_null <- function(x, arg) {
    if (!is.null(x) && !is_one_text(x)) {
      gr_abort(sprintf("`%s` must be NULL or one non-empty string.", arg),
               class = "gr_bad_setting")
    }
  }
  one_or_null(text, "text")
  one_or_null(reason, "reason")
  one_or_null(rejected, "rejected")
  if (!is.null(status) && (!is.character(status) || length(status) != 1L || is.na(status))) {
    gr_abort("`status` must be NULL or one string.", class = "gr_bad_setting")
  }
  if (!is.null(lock) && (!is.logical(lock) || length(lock) != 1L || is.na(lock))) {
    gr_abort("`lock` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  ids <- conv_ledger_turn_ids(turns)
  if (is.null(turns) || !length(turns) || is.null(ids)) {
    gr_abort("`turns` must be one or more turn ids: the turns the item rests on.",
             class = "gr_bad_setting")
  }
  if (!is.null(id) && (!is.numeric(id) || length(id) != 1L || is.na(id) || id != round(id))) {
    gr_abort("`id` must be one item id.", class = "gr_bad_setting")
  }
  list(op = op, id = if (is.null(id)) NULL else conv_ledger_id(id), text = conv_ledger_text(text),
       status = status, turns = ids, reason = conv_ledger_text(reason),
       rejected = conv_ledger_text(rejected), lock = lock)
}

#' Apply a caller's delta, or stop with the reason it cannot be applied.
#' @noRd
conv_ledger_caller_apply <- function(conv, d) {
  why <- conv_ledger_check(conv, d, "caller")
  if (!is.null(why)) {
    gr_abort(sprintf("The ledger cannot take this %s: %s.", d$op, why), class = "gr_bad_setting")
  }
  new_id <- conv_ledger_apply(conv, d, "caller")
  conv_ledger_record(conv, d, "caller", TRUE, new_id = new_id)
}

#' The items of the ledger a request carries: the active ones and the open
#' questions, in id order.
#' @noRd
conv_ledger_live <- function(conv) {
  Filter(function(it) it$status %in% c("active", "open_question"), conv$ledger$items)
}

#' One item as a line of the ledger block.
#' @noRd
conv_ledger_line <- function(it, locked = FALSE) {
  turns <- if (length(it$turns) == 1L) sprintf("turn %d", it$turns) else
    sprintf("turns %s", paste(it$turns, collapse = ", "))
  if (!is.na(it$reason)) turns <- paste0(turns, "; reason: ", it$reason)
  if (!is.na(it$rejected)) turns <- paste0(turns, "; rejected: ", it$rejected)
  if (locked && isTRUE(it$locked)) turns <- paste0(turns, "; locked")
  sprintf("[%d] %s (%s)", it$id, it$text, turns)
}

#' The ledger as the text a request carries, or NULL when the conversation
#' keeps no ledger or it has no active item and no open question.
#' @noRd
conv_ledger_block <- function(conv, locked = FALSE) {
  if (is.null(conv$ledger)) return(NULL)
  live <- conv_ledger_live(conv)
  if (!length(live)) return(NULL)
  open <- vapply(live, function(it) identical(it$status, "open_question"), logical(1))
  lines <- "Decisions ledger: what this conversation has settled so far, each item with the turns it rests on."
  if (any(!open)) lines <- c(lines, vapply(live[!open], conv_ledger_line, "", locked = locked))
  if (any(open)) {
    lines <- c(lines, "Open questions:", vapply(live[open], conv_ledger_line, "", locked = locked))
  }
  mark_utf8(paste(lines, collapse = "\n"))
}

#' The form of a block conv_ledger_block() writes, or of .hr_ledger_emptied, for
#' a replay that undoes it.
#' @noRd
.hr_ledger_block_form <- paste0("^Decisions ledger: (what this conversation has settled so far, each item with ",
                                "the turns it rests on\\.\n(Open questions:\n)?\\[[0-9]+\\] |",
                                "the ledger is now empty\\. The items the message at the restart of this ",
                                "conversation lists no longer hold\\.$)")

#' What a request carries in place of the ledger when a restart message
#' holds one and every item of it has been dropped since.
#' @noRd
.hr_ledger_emptied <- paste("Decisions ledger: the ledger is now empty. The items the message",
                            "at the restart of this conversation lists no longer hold.")

#' The ledger block put into a packed request, as one user message just
#' before the newest turn. Earlier requests' blocks are not kept, so a
#' prompt cache matches only up to where the previous request put its block.
#' @noRd
conv_ledger_insert <- function(messages, block) {
  if (is.null(block)) return(messages)
  n <- length(messages)
  c(messages[seq_len(n - 1L)], list(list(role = "user", content = block)), messages[n])
}

#' The message of a proposal request: the instructions, the ledger as it
#' stands and the turns added since the last proposal that got a reply.
#' @noRd
conv_ledger_propose_message <- function(conv, turns) {
  now <- conv_ledger_block(conv, locked = TRUE) %||% "The ledger is empty."
  shown <- vapply(turns, function(t) {
    sprintf("Turn %d (%s, written by %s, %s):\n%s", t$id, t$role, t$origin, t$tag, t$text)
  }, character(1))
  mark_utf8(paste(c(.hr_ledger_instructions, "", "The ledger now:", now, "", "New turns:",
                    paste(shown, collapse = "\n\n")), collapse = "\n"))
}

#' A delta of a proposal's reply, parsed with simplifyVector = FALSE, as
#' conv_ledger_check() reads it.
#' @noRd
conv_ledger_model_delta <- function(x) {
  if (!is.list(x)) x <- list()
  get <- function(nm) x[[nm, exact = TRUE]]
  id <- get("id")
  id <- if (is.numeric(id) && length(id) == 1L && !is.na(id) && id == round(id)) conv_ledger_id(id)
  status <- get("status")
  list(op = as_chr1(get("op"), NA_character_), id = id, text = conv_ledger_text(get("text")),
       status = if (is.character(status) && length(status) == 1L && !is.na(status)) status,
       status_raw = status, turns = conv_ledger_turn_ids(get("turns")),
       reason = conv_ledger_text(get("reason")), rejected = conv_ledger_text(get("rejected")),
       lock = NULL)
}

#' The deltas of a proposal's reply, parsed with arrays kept as lists.
#' @noRd
conv_ledger_parse <- function(text) {
  text <- gsub("^\\s*```(?i:json)?\\s*|\\s*```\\s*$", "", as_chr1(text), perl = TRUE)
  text <- json_nul_marked(text)
  val <- tryCatch(suppressWarnings(jsonlite::parse_json(text, simplifyVector = FALSE)),
                  error = function(e) NULL)
  deltas <- if (is.list(val)) val[["deltas", exact = TRUE]]
  if (!is.list(deltas)) list() else deltas
}

#' The log of a ledger as a data frame.
#' @noRd
conv_ledger_log_frame <- function(log) {
  data.frame(
    seq = vapply(log, function(e) e$seq, integer(1)),
    by = vapply(log, function(e) e$by, character(1)),
    op = vapply(log, function(e) e$op, character(1)),
    id = vapply(log, function(e) e$id, integer(1)),
    new_id = vapply(log, function(e) e$new_id, integer(1)),
    applied = vapply(log, function(e) e$applied, logical(1)),
    why = vapply(log, function(e) e$why, character(1)),
    turns = vapply(log, function(e) paste(e$turns, collapse = ","), character(1)),
    text = vapply(log, function(e) e$text, character(1)),
    stringsAsFactors = FALSE)
}

#' The decisions ledger of a conversation
#'
#' `hr_ledger()` returns the items of a conversation's decisions ledger, or
#' the log of every change proposed to it. A conversation keeps a ledger
#' when it is started with `hr_conversation(ledger = TRUE)`; see "Decisions
#' ledger" in [hr_conversation()].
#'
#' @param conv An [hr_conversation()] started with `ledger = TRUE`.
#' @param what `"items"` (the default) for the items, or `"deltas"` for the
#'   log of changes.
#' @return With `what = "items"`, a data frame with one row per item in id
#'   order, superseded and dropped items included: `id`, `text`, `status`
#'   (`"active"`, `"open_question"`, `"superseded"` or `"dropped"`), `turns`
#'   (a list column of the turn ids the item rests on), `superseded_by` (the
#'   id of the item that replaced it, or `NA`), `reason`, `rejected`,
#'   `locked` and `by` (`"caller"` or `"model"`, who added it). With
#'   `what = "deltas"`, one row per change in the order it came: `seq`,
#'   `by`, `op` (`"add"`, `"edit"`, `"supersede"`, or `"proposal"` for a
#'   proposal request that brought no deltas to check), `id` (the item it
#'   names), `new_id` (the item it added), `applied`, `why` (the reason it
#'   was rejected, or `NA`), `turns` (the turn ids it cites, comma
#'   separated) and `text`.
#' @seealso [hr_ledger_add()], [hr_ledger_propose()], [hr_conversation()],
#'   `vignette("context")`, section "A decisions ledger"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Noted.")
#' conv <- hr_conversation(cl, ledger = TRUE)
#' hr_say(conv, "Report every figure in euros.")$ok
#' hr_ledger_add(conv, "Report every figure in euros.", turns = 1)
#' hr_ledger(conv)[, c("id", "text", "status", "by")]
#' hr_ledger(conv, "deltas")[, c("seq", "op", "applied")]
hr_ledger <- function(conv, what = c("items", "deltas")) {
  plain_args()
  conv_ledger_need(conv)
  if (identical(what, c("items", "deltas"))) what <- "items"
  if (!is.character(what) || length(what) != 1L || is.na(what) ||
      !what %in% c("items", "deltas")) {
    gr_abort("`what` must be \"items\" or \"deltas\".", class = "gr_bad_setting")
  }
  if (what == "deltas") return(conv_ledger_log_frame(conv$ledger$log))
  items <- conv$ledger$items
  out <- data.frame(
    id = vapply(items, function(it) it$id, integer(1)),
    text = vapply(items, function(it) it$text, character(1)),
    status = vapply(items, function(it) it$status, character(1)),
    stringsAsFactors = FALSE)
  out$turns <- lapply(items, function(it) it$turns)
  out$superseded_by <- vapply(items, function(it) it$superseded_by, integer(1))
  out$reason <- vapply(items, function(it) it$reason, character(1))
  out$rejected <- vapply(items, function(it) it$rejected, character(1))
  out$locked <- vapply(items, function(it) isTRUE(it$locked), logical(1))
  out$by <- vapply(items, function(it) it$by, character(1))
  out
}

#' Change a conversation's decisions ledger
#'
#' You write the decisions ledger of a conversation started with
#' `hr_conversation(ledger = TRUE)` with these functions. Each change is one delta:
#' `hr_ledger_add()` adds an item, `hr_ledger_edit()` changes one, and
#' `hr_ledger_supersede()` replaces one with a new item and marks the old
#' one `"superseded"`. Nothing is deleted. Every item cites the turns it
#' rests on, by id. Each change is recorded in `hr_ledger(conv, "deltas")`
#' and as a `"conversation.ledger"` step in the trace, and the next request
#' carries the ledger as it then stands. See "Decisions ledger" in
#' [hr_conversation()].
#'
#' A change the ledger cannot take is an error of class `gr_bad_setting`
#' that says why: an item that does not exist or is already superseded, a
#' turn the conversation does not have, no turn cited, or a status the
#' change may not set. You may change an item you locked; a model's
#' proposal may not (see [hr_ledger_propose()]).
#'
#' @param conv An [hr_conversation()] started with `ledger = TRUE`.
#' @param text The item's text, one string. For `hr_ledger_edit()`, `NULL`
#'   (the default) keeps the text.
#' @param turns The ids of the turns the item rests on, one or more, as
#'   `as.data.frame(conv)$id` shows them. For `hr_ledger_edit()`, they are
#'   added to the turns the item already cites.
#' @param status For `hr_ledger_add()` and `hr_ledger_supersede()`,
#'   `"active"` (the default) or `"open_question"`. For `hr_ledger_edit()`,
#'   `NULL` (the default) to keep it, or `"active"`, `"open_question"` or
#'   `"dropped"`.
#' @param reason `NULL` (the default), or why the item holds, one string.
#'   The request carries it with the item, word for word.
#' @param rejected `NULL` (the default), or an option the conversation
#'   turned down, one string, carried with the item word for word.
#' @param lock For `hr_ledger_add()` and `hr_ledger_supersede()`, `TRUE` to
#'   keep a model's proposals from changing the item; `FALSE` by default.
#'   For `hr_ledger_edit()`, `NULL` (the default) to leave it as it is.
#' @param id The id of the item to change, as `hr_ledger(conv)$id` shows it.
#' @return The id of the item added (by `hr_ledger_add()` and
#'   `hr_ledger_supersede()`) or changed (by `hr_ledger_edit()`), invisibly.
#' @seealso [hr_ledger()], [hr_ledger_propose()], [hr_conversation()],
#'   `vignette("context")`, section "A decisions ledger"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Noted.")
#' conv <- hr_conversation(cl, ledger = TRUE)
#' hr_say(conv, "Report every figure in euros.")$ok
#' hr_ledger_add(conv, "Report every figure in euros.", turns = 1, lock = TRUE)
#' hr_say(conv, "Which year is the baseline?")$ok
#' hr_ledger_add(conv, "Which year is the baseline?", turns = 3,
#'               status = "open_question")
#' hr_say(conv, "Use 2023 as the baseline.")$ok
#' hr_ledger_supersede(conv, 2, "The baseline year is 2023.", turns = 5,
#'                     rejected = "2022")
#' hr_ledger(conv)[, c("id", "text", "status", "superseded_by")]
#'
#' # The next request carries the active items just before the new turn.
#' hr_say(conv, "Go on.")$ok
#' cat(cl$calls()[[4]]$messages[[7]]$content)
hr_ledger_add <- function(conv, text, turns, status = "active", reason = NULL,
                          rejected = NULL, lock = FALSE) {
  plain_args()
  conv_ledger_need(conv)
  if (missing(turns)) turns <- NULL
  if (!is_one_text(text)) gr_abort("`text` must be one non-empty string.", class = "gr_bad_setting")
  d <- conv_ledger_caller_delta("add", text = text, status = status, turns = turns, reason = reason,
                           rejected = rejected, lock = lock)
  invisible(conv_ledger_caller_apply(conv, d)$new_id)
}

#' @rdname hr_ledger_add
#' @export
hr_ledger_edit <- function(conv, id, text = NULL, status = NULL, turns = NULL, reason = NULL,
                           rejected = NULL, lock = NULL) {
  plain_args()
  conv_ledger_need(conv)
  if (is.null(turns)) {
    i <- if (is.numeric(id) && length(id) == 1L && !is.na(id)) conv_ledger_index(conv, id) else NA
    if (is.na(i)) {
      gr_abort("`id` must be the id of an item of the ledger.", class = "gr_bad_setting")
    }
    turns <- conv$ledger$items[[i]]$turns
  }
  d <- conv_ledger_caller_delta("edit", id = id, text = text, status = status, turns = turns,
                           reason = reason, rejected = rejected, lock = lock)
  conv_ledger_caller_apply(conv, d)
  invisible(as.integer(id))
}

#' @rdname hr_ledger_add
#' @export
hr_ledger_supersede <- function(conv, id, text, turns, status = "active", reason = NULL,
                                rejected = NULL, lock = FALSE) {
  plain_args()
  conv_ledger_need(conv)
  if (missing(turns)) turns <- NULL
  if (!is_one_text(text)) gr_abort("`text` must be one non-empty string.", class = "gr_bad_setting")
  d <- conv_ledger_caller_delta("supersede", id = id, text = text, status = status, turns = turns,
                           reason = reason, rejected = rejected, lock = lock)
  invisible(conv_ledger_caller_apply(conv, d)$new_id)
}

#' Ask the model for changes to the decisions ledger
#'
#' `hr_ledger_propose()` sends one request that asks the conversation's
#' model for deltas to its decisions ledger, then checks each delta in code
#' and applies the ones that pass, in the order the reply lists them. With
#' `hr_conversation(ledger_propose = TRUE)`, [hr_say()] calls it after each
#' reply.
#'
#' The request is one user message, sent through [hr_call()] under the
#' conversation's model and trace, with the label `"<label>.ledger_propose"`
#' and a JSON schema, so the governor, a cache and a replay apply to it. The
#' message holds these fixed instructions, the active items and open
#' questions with their ids (a locked item marked "locked"), and the turns
#' added since the last proposal that got a usable reply, each with its id,
#' role, origin and tag:
#' \preformatted{You keep the decisions ledger of a conversation: the requirements,
#' decisions, facts and open questions it has settled. Read the new turns
#' below and propose changes to the ledger. Reply with JSON only, in the
#' form {"deltas": [...]}. Each delta has the fields op, id, text, status,
#' turns, reason and rejected. op "add" adds an item: give its text and
#' status ("active" or "open_question"), and id null. op "edit" changes
#' item id: give the new text, or the new status ("active",
#' "open_question" or "dropped"), and null for what stays. op "supersede"
#' replaces item id with a new item: give the new item's text. turns lists
#' the ids of the turns the item rests on; every delta cites at least one.
#' reason says why; rejected names an option the conversation turned down;
#' null when there is none. Copy figures, quotes, ids and constraints
#' verbatim. Do not add an item the ledger already holds. Do not change an
#' item marked locked. Reply {"deltas": []} when nothing changed.}
#'
#' `hr_ledger_propose()` rejects a delta, and records the reason, when it
#' cites no turn or a turn the conversation does not have, names an item that does not
#' exist or is already superseded, touches an item you locked, sets a status
#' its op may not set, or changes a pinned requirement. A pinned requirement
#' is an item that rests on a pinned turn you wrote. The model may cite more
#' turns for it or give a reason, but may not change its text or status or
#' supersede it, even when it cites a later turn of yours: code cannot tell
#' whether that turn changes the requirement. When you change a requirement,
#' change the item with [hr_ledger_edit()] or [hr_ledger_supersede()].
#'
#' A request that is refused or fails, or a reply that is not the JSON
#' asked for, changes nothing. `hr_ledger_propose()` records it as one
#' rejected row with op `"proposal"` and the reason, and the next proposal shows the same turns
#' again.
#'
#' @param conv An [hr_conversation()] started with `ledger = TRUE`.
#' @param ... Other arguments of [hr_call()], such as `max_output` or
#'   `effort`. The conversation sets `client`, `messages`, `model`, `trace`,
#'   `label`, `schema` and `schema_name` itself.
#' @return The rows of `hr_ledger(conv, "deltas")` this proposal added, a
#'   data frame with no rows when there were no new turns to show and no
#'   request went out.
#' @seealso [hr_ledger()], [hr_ledger_add()], [hr_conversation()],
#'   `vignette("context")`, section "A decisions ledger"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_script_client(list(
#'   "Noted: every figure in euros.",
#'   paste0('{"deltas": [{"op": "add", "id": null, "text": "Report every figure ',
#'          'in euros.", "status": "active", "turns": [1], "reason": null, ',
#'          '"rejected": null}, {"op": "edit", "id": 7, "text": "Drop it.", ',
#'          '"status": null, "turns": [1], "reason": null, "rejected": null}]}')
#' ))
#' conv <- hr_conversation(cl, ledger = TRUE)
#' hr_say(conv, "Report every figure in euros.")$ok
#' hr_ledger_propose(conv)[, c("op", "id", "applied", "why")]
#' hr_ledger(conv)[, c("id", "text", "by")]
hr_ledger_propose <- function(conv, ...) {
  conv_ledger_need(conv)
  owned <- c(.hr_conversation_owned, "schema", "schema_name")
  bad <- intersect(names(list(...)), owned)
  if (length(bad)) {
    gr_abort(sprintf("The conversation sets %s itself; do not pass %s to hr_ledger_propose().",
                     paste0("`", owned, "`", collapse = ", "),
                     paste0("`", bad, "`", collapse = ", ")),
             class = "gr_bad_setting")
  }
  start <- length(conv$ledger$log)
  new <- Filter(function(t) t$id > conv$ledger$seen, conv$turns)
  if (!length(new)) return(conv_ledger_log_frame(list()))
  msg <- conv_ledger_propose_message(conv, new)
  out <- gr_call_json(conv$client, list(list(role = "user", content = msg)),
                      schema = .hr_ledger_schema, schema_name = "ledger_deltas",
                      model = conv$model, trace = conv$trace,
                      label = paste0(conv$label, ".ledger_propose"), ...)
  proposal <- list(op = "proposal", id = NULL, turns = integer(0))
  if (!isTRUE(out$result$ok)) {
    why <- if (isTRUE(out$result[["refused", exact = TRUE]])) {
      paste("the governor refused the request:", as_chr1(out$result$error, "refused"))
    } else {
      paste("the request failed:", as_chr1(out$result$error, "no reply"))
    }
    conv_ledger_record(conv, proposal, "model", FALSE, why)
  } else if (!isTRUE(out$ok)) {
    conv_ledger_record(conv, proposal, "model", FALSE,
                  paste("the reply was not the JSON asked for:", as_chr1(out$problem, "?")))
  } else {
    for (raw in conv_ledger_parse(out$result$text)) {
      conv_ledger_delta(conv, conv_ledger_model_delta(raw), "model")
    }
    conv$ledger$seen <- max(vapply(new, function(t) t$id, integer(1)))
  }
  log <- conv$ledger$log
  conv_ledger_log_frame(log[seq.int(start + 1L, length.out = length(log) - start)])
}
