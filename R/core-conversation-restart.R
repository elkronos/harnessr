# core-conversation-restart.R: restarting a conversation from one message.
#
# A restart starts a fresh request history. The turns it covers are no longer
# sent; one user message takes their place, right after the system prompt. It
# joins the user's own pinned turns word for word, the decisions ledger as it
# stands, and a note of the turns left out, by id. Only turns whose origin is
# "user" are carried: text a tool or the harness put in never passes for the
# user's words. The turns are chosen newest first within a character budget,
# and the stored history never changes. hr_restart() restarts at once;
# hr_conversation(restart_trigger = ) makes hr_say() restart when a request
# passes a share of the budget. Each restart is a "conversation.restart"
# step in the trace and starts a new epoch.

#' The newest user turn is cut only when the cut keeps at least this many
#' characters: a fragment can reverse the meaning of the whole.
#' @noRd
.hr_restart_min_cut <- 400L

#' Who wrote a turn the restart leaves out, as its note says it.
#' @noRd
.hr_restart_from <- c(assistant = "from the assistant", tool = "from a tool",
                      harness = "from the harness", user = "from the user")

#' The restart settings of hr_conversation(), checked, as one list.
#' @noRd
check_restart_settings <- function(trigger, chars) {
  if (!is.null(trigger) && (!is.numeric(trigger) || length(trigger) != 1L || is.na(trigger) ||
                            trigger <= 0 || trigger > 1)) {
    gr_abort("`restart_trigger` must be NULL or one number above 0 and at most 1.",
             class = "gr_bad_setting")
  }
  list(trigger = if (is.null(trigger)) NULL else as.numeric(trigger),
       chars = check_restart_chars(chars, "restart_chars"))
}

#' A character budget for the user's words, checked.
#' @noRd
check_restart_chars <- function(chars, arg = "chars") {
  if (!is.numeric(chars) || length(chars) != 1L || is.na(chars) || chars < 0 ||
      chars != round(chars) || chars > .Machine$integer.max) {
    gr_abort(sprintf("`%s` must be one whole number of 0 or more.", arg),
             class = "gr_bad_setting")
  }
  as.integer(chars)
}

#' Turn ids as text: "turn 3", "turns 2, 4 and 6", "turns 2 to 9 and 12".
#' @noRd
restart_fmt_ids <- function(ids) {
  ids <- sort(unique(as.integer(ids)))
  if (length(ids) == 1L) return(sprintf("turn %d", ids))
  runs <- split(ids, cumsum(c(1L, diff(ids) != 1L)))
  parts <- vapply(runs, function(r) {
    if (length(r) >= 3L) sprintf("%d to %d", r[1], r[length(r)]) else paste(r, collapse = ", ")
  }, character(1), USE.NAMES = FALSE)
  if (length(parts) == 1L) return(paste("turns", parts))
  sprintf("turns %s and %s", paste(parts[-length(parts)], collapse = ", "), parts[length(parts)])
}

#' The first `room` characters of `text`, cut at the last space so no word is
#' split, with the trailing space dropped. "" when the room holds no space
#' after the first character, since any cut there would split a word.
#' @noRd
restart_cut <- function(text, room) {
  head <- substr(text, 1L, room)
  at <- regexpr("[[:space:]][^[:space:]]*$", head)
  if (at <= 1L) return("")
  sub("[[:space:]]+$", "", substr(head, 1L, at - 1L))
}

#' The restart of `conv` as it stands now, without changing anything, or
#' NULL when it would cover no turn the current restart does not.
#'
#' It covers every turn but the system prompt and the newest batch (the
#' turns added since the last reply, that reply included), which stay after
#' the restart message and are sent whole. Of the covered turns, the pinned
#' ones the user wrote are carried word for word, chosen newest first: a
#' turn that fits in the room left is carried whole; the first that does not
#' ends the choice, so an older turn is never carried without the newer
#' ones. The newest is cut at a word, with a marker, when it alone is
#' over the room, the room is at least .hr_restart_min_cut characters and
#' the cut keeps at least that many; otherwise it is left out.
#' The carried turns are shown oldest first.
#' @noRd
restart_plan <- function(conv, chars, how, detail = list()) {
  turns <- conv$turns
  covered <- Filter(function(t) !identical(t$role, "system") && t$batch < conv$replies, turns)
  if (!length(covered)) return(NULL)
  ids <- vapply(covered, function(t) t$id, integer(1))
  through <- max(ids)
  if (!is.null(conv$restart) && through <= conv$restart$through) return(NULL)
  words <- Filter(function(t) identical(t$origin, "user") && identical(t$tag, "pinned"), covered)
  words <- rev(words)
  room <- chars
  quotes <- list()
  cut <- NA_integer_
  for (k in seq_along(words)) {
    t <- words[[k]]
    n <- nchar(t$text)
    if (n <= room) {
      quotes[[length(quotes) + 1L]] <- list(id = t$id, text = t$text, cut = FALSE)
      room <- room - n
      next
    }
    if (k == 1L && room >= .hr_restart_min_cut) {
      head <- restart_cut(t$text, room)
      if (nchar(head) >= .hr_restart_min_cut) {
        quotes[[1L]] <- list(id = t$id, text = head, cut = TRUE, left = n - nchar(head))
        cut <- t$id
      }
    }
    break
  }
  quotes <- rev(quotes)
  carried <- vapply(quotes, function(q) q$id, integer(1))
  left_out <- setdiff(ids, carried)
  ledger <- conv_ledger_block(conv)
  rec <- list(
    n = length(conv$restarts) + 1L, how = how, through = through, covered = ids,
    carried = carried, cut = cut, left_out = left_out, quotes = quotes, ledger = ledger,
    chars = chars, epoch = conv$epoch + 1L, detail = detail)
  rec$text <- restart_message(rec, covered, words)
  rec
}

#' The restart message: the user's words, the ledger and the note of what was
#' left out. Fixed text; the help of hr_restart() quotes it.
#' @noRd
restart_message <- function(rec, covered, words) {
  lines <- sprintf(paste0("This conversation was restarted after turn %d. Its earlier turns ",
                          "are not sent again; this message carries what they settled."),
                   rec$through)
  if (length(rec$quotes)) {
    shown <- vapply(rec$quotes, function(q) {
      if (isTRUE(q$cut)) {
        sprintf("[turn %d] %s [cut here: %d more characters of turn %d left out]", q$id, q$text,
                as.integer(q$left), q$id)
      } else {
        sprintf("[turn %d] %s", q$id, q$text)
      }
    }, character(1))
    lines <- c(lines, "", "What the user wrote, word for word, oldest first:", shown)
  }
  if (!is.null(rec$ledger)) lines <- c(lines, "", rec$ledger)
  gone <- Filter(function(t) t$id %in% rec$left_out, covered)
  if (length(gone)) {
    origin <- vapply(gone, function(t) t$origin, character(1))
    gid <- vapply(gone, function(t) t$id, integer(1))
    unfit <- gid %in% vapply(words, function(t) t$id, integer(1))
    groups <- list(
      list(ids = gid[origin == "user" & unfit],
           label = sprintf("from the user, which did not fit in %d characters", rec$chars)),
      list(ids = gid[origin == "user" & !unfit], label = "from the user, not pinned"),
      list(ids = gid[origin == "assistant"], label = .hr_restart_from[["assistant"]]),
      list(ids = gid[origin == "tool"], label = .hr_restart_from[["tool"]]),
      list(ids = gid[origin == "harness"], label = .hr_restart_from[["harness"]]))
    said <- vapply(Filter(function(g) length(g$ids) > 0L, groups), function(g) {
      paste(restart_fmt_ids(g$ids), g$label)
    }, character(1))
    lines <- c(lines, "", sprintf("Left out of this message: %s.", paste(said, collapse = "; ")))
  }
  open <- Filter(function(t) identical(t$finish, "length"), covered)
  for (t in open) {
    lines <- c(lines, sprintf("Did not complete: turn %d, a reply cut off at the output cap.",
                              t$id))
  }
  early <- Filter(function(t) {
    !identical(t$finish, "length") && finish_incomplete(t$finish)
  }, covered)
  for (t in early) {
    lines <- c(lines, sprintf("Did not complete: turn %d, a reply the provider ended early.", t$id))
  }
  mark_utf8(paste(lines, collapse = "\n"))
}

#' Apply a restart: the covered turns lose their masks and summaries, the
#' restart becomes the current one, a new epoch starts and the trace records
#' it.
#' @noRd
restart_commit <- function(conv, rec) {
  for (i in seq_along(conv$turns)) {
    if (conv$turns[[i]]$id %in% rec$covered) {
      conv$turns[[i]]$masked <- FALSE
      conv$turns[[i]]$hold <- NULL
      conv$turns[[i]]$fold <- NULL
    }
  }
  conv$folds <- Filter(function(f) !all(f$turns %in% rec$covered), conv$folds)
  conv$restart <- rec
  conv$restarts[[length(conv$restarts) + 1L]] <- rec
  conv$epoch <- rec$epoch
  tokens <- as.integer(hr_count_tokens(rec$text, model = conversation_model(conv)))
  conversation_note(conv, "conversation.restart", c(list(
    restart = rec$n, epoch = rec$epoch, how = rec$how, through = rec$through,
    carried = rec$carried, cut = rec$cut, left_out = rec$left_out,
    ledger = !is.null(rec$ledger), tokens = tokens), rec$detail))
  invisible(conv)
}

#' The form of a message restart_message() writes, for a replay that undoes it.
#' @noRd
.hr_restart_form <- paste0("^This conversation was restarted after turn [0-9]+\\. Its earlier turns ",
                           "are not sent again; this message carries what they settled\\.(\n|$)")

#' The restart message put into a packed request, right after the system
#' prompt, or first when there is none.
#' @noRd
restart_insert <- function(messages, text) {
  if (is.null(text)) return(messages)
  at <- if (length(messages) && identical(messages[[1]]$role, "system")) 1L else 0L
  append(messages, list(list(role = "user", content = text)), after = at)
}

#' The restart hr_say() makes before sending `packed`, or NULL. It restarts
#' when the request passes `restart_trigger` of the budget and a restart
#' would cover a turn the current one does not.
#' @noRd
restart_due <- function(conv, packed, max_output) {
  set <- conv$restart_set
  if (is.null(set$trigger)) return(NULL)
  budget <- mask_budget(conv, max_output)
  tokens <- packed$tokens
  if (is.na(tokens)) {
    text <- vapply(packed$messages, function(m) as_chr1(m$content, ""), character(1))
    tokens <- as.integer(sum(hr_count_tokens(text, model = conversation_model(conv))))
  }
  if (tokens <= set$trigger * budget) return(NULL)
  restart_plan(conv, set$chars, "trigger",
               list(tokens_before = tokens, budget = as.integer(budget), trigger = set$trigger))
}

#' Restart a conversation from one message
#'
#' `hr_restart()` starts a fresh request history. From the next request on,
#' the turns it covers are not sent; one user message, right after the system
#' prompt, takes their place. It joins three things:
#' \itemize{
#'   \item the pinned turns you wrote, word for word, each with its turn id;
#'   \item the decisions ledger as it stands, when the conversation keeps
#'     one (see "Decisions ledger" in [hr_conversation()]);
#'   \item a note of the turns left out, by id and by who wrote them, and a
#'     fixed line for each reply cut off at the output cap or ended early by
#'     the provider.
#' }
#' The restart covers every turn but the system prompt and the turns added
#' since the last reply, that reply included, which follow the restart
#' message and are sent whole. With `hr_conversation(restart_trigger = )`,
#' [hr_say()] restarts by itself when a request passes that share of the
#' budget.
#'
#' Only turns whose origin is `"user"` and whose tag is `"pinned"` are
#' carried. Text a tool or the harness put in is never carried as the user's
#' words, even when pinned. The turns are chosen newest first within `chars`
#' characters: each turn that fits is carried whole, and the first that does
#' not ends the choice, so an older turn is never carried without the newer
#' ones. When the newest alone is over `chars`, it is cut at a word and
#' marked, but only when the cut keeps at least 400 characters; otherwise,
#' as for a long turn with no space in the room, it is left out, since a
#' fragment can reverse the meaning of the whole. The
#' carried turns are shown oldest first. The message the example below
#' sends reads:
#' \preformatted{This conversation was restarted after turn 4. Its earlier turns are
#' not sent again; this message carries what they settled.
#'
#' What the user wrote, word for word, oldest first:
#' [turn 1] Report every figure in euros.
#' [turn 4] Change of plan: US dollars.
#'
#' Left out of this message: turn 2 from the assistant; turn 3 from a tool.}
#'
#' A turn cut to fit ends with a marker in square brackets that gives the
#' characters of that turn left out. The ledger follows the user's words
#' under its own heading, and each reply cut off at the output cap adds the
#' line "Did not complete: turn K, a reply cut off at the output cap."
#' One the provider ended early gets a line that says so.
#'
#' The stored history never changes: `as.data.frame(conv)` lists every
#' turn and [hr_turn()] returns any of them. Each later restart is built
#' again from the whole stored history. Each
#' restart starts a new epoch and is recorded in the trace as a
#' `"conversation.restart"` step with the turns it carried, cut and left
#' out. In a conversation that keeps a ledger, the request after a restart
#' does not repeat the ledger before the new turn; once the ledger changes,
#' each request carries it there again, as it then stands, while the
#' restart message keeps the ledger of its time until the next restart. When
#' the ledger has been emptied, each request says there that the restart
#' message's items no longer hold.
#'
#' @param conv An [hr_conversation()].
#' @param chars `NULL` (the default) for the conversation's
#'   `restart_chars`, or the number of characters of your words the message
#'   may carry, a whole number of 0 or more.
#' @return A list, invisibly: `n` (the restart's number), `through` (the id
#'   of the newest turn it covers), `text` (the restart message), `quotes`
#'   (a data frame of the carried turns, oldest first: `id`, `text` as
#'   carried, and `cut`) and `left_out` (the ids of the covered turns it
#'   does not carry). `NULL`, invisibly, when there is no turn to cover
#'   beyond the last restart; nothing changes then.
#' @seealso [hr_conversation()], [hr_say()], [hr_turn()], [hr_ledger()],
#'   `vignette("context")`, section "Restarting from one message"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Noted.")
#' conv <- hr_conversation(cl, system = "Answer briefly.")
#' hr_say(conv, "Report every figure in euros.")$ok
#' hr_add_turn(conv, "Sales table: 2024, 4.2 million.", origin = "tool")
#' hr_say(conv, "Change of plan: US dollars.")$ok
#' r <- hr_restart(conv)
#' r$quotes
#' hr_say(conv, "What was revenue?")$ok
#'
#' # The request: the system prompt, the restart message, the last reply
#' # and the new turn.
#' msgs <- cl$calls()[[3]]$messages
#' vapply(msgs, function(m) m$role, "")
#' cat(msgs[[2]]$content)
hr_restart <- function(conv, chars = NULL) {
  plain_args()
  check_conversation(conv)
  chars <- if (is.null(chars)) conv$restart_set$chars else check_restart_chars(chars)
  rec <- restart_plan(conv, chars, "caller")
  if (is.null(rec)) return(invisible(NULL))
  restart_commit(conv, rec)
  invisible(restart_result(rec))
}

#' What hr_restart() returns for a restart.
#' @noRd
restart_result <- function(rec) {
  quotes <- data.frame(
    id = vapply(rec$quotes, function(q) q$id, integer(1)),
    text = vapply(rec$quotes, function(q) q$text, character(1)),
    cut = vapply(rec$quotes, function(q) isTRUE(q$cut), logical(1)),
    stringsAsFactors = FALSE)
  list(n = rec$n, through = rec$through, text = rec$text, quotes = quotes,
       left_out = rec$left_out)
}
