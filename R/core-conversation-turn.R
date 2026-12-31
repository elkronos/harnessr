# core-conversation-turn.R: one user turn of a chat, for an interface that
# shows a conversation one exchange at a time.
#
# hr_chat_turn() is hr_say() with the rules a chat window needs: one turn
# sends one request, a request that does not come back is an error the
# window can show, and the result is the rows the window adds, in the shape
# of as.data.frame(conv). It adds no state of its own: the conversation is
# an environment, and hr_say() updates it in place.

#' Send one user turn and return the rows it added
#'
#' `hr_chat_turn()` sends `text` as the next user turn of `conv` and
#' returns the turns the exchange added: your turn and the reply, as rows of
#' `as.data.frame(conv)`. Use it to build a chat interface on a
#' conversation: each call gives the rows to append to the transcript, and
#' [hr_trace_html()] with `conversation = conv` saves a report of the whole
#' exchange.
#'
#' The conversation is an environment, so `hr_chat_turn()` updates `conv`
#' in place, as [hr_say()] does. You keep using the same object.
#'
#' One turn sends one request. The request goes through [hr_say()], under
#' the conversation's model, trace, label and governor. A conversation that
#' would add requests of its own is refused with an error of class
#' `gr_bad_setting`: one that summarises old turns (`condense = "summary"`
#' or `"mask_then_summary"`) or asks the model for ledger changes after each
#' reply (`ledger_propose = TRUE`). Use [hr_say()] for those. The defaults
#' of [hr_conversation()] (`condense = "none"`, `ledger = FALSE`, no
#' summariser) send each turn as one request that carries the whole
#' history.
#'
#' When the request fails or the governor refuses it, `hr_chat_turn()`
#' stops with an error of class `hr_chat_turn_failed` whose message starts
#' with "The turn was not answered:" followed by the request's error.
#' [hr_say()] has already taken your turn out of the history again, so the
#' turns and their text are as they were before the call and the next
#' `hr_chat_turn()` continues from the last reply. A request that went out
#' and failed still counts: it adds one to `conv$requests`, its step stays
#' in the trace, and `sent` in `as.data.frame(conv)` marks the turns it
#' carried. A refused request did not go out, so `conv$requests` and `sent`
#' stay as they were. An error [hr_call()] throws, such as an
#' `hr_script_mismatch` from [hr_script_client()], reaches you as it is,
#' with the same clean-up.
#'
#' @param conv An [hr_conversation()]. It is updated in place.
#' @param text Your turn, one non-empty string.
#' @return A data frame with one row per turn the exchange added, oldest
#'   first: your turn, then the reply. Its columns are those of
#'   `as.data.frame(conv)` (see [hr_conversation()]): `id`, `role`,
#'   `origin`, `tag`, `tokens`, `sent`, `masked`, `summarised` and `text`.
#'   `sent` describes the last request only, so it is `TRUE` for your turn
#'   and `FALSE` for the reply, which came back from that request; read it
#'   again from `as.data.frame(conv)` after a later turn. The [gr_result]
#'   of the request, with its usage and cost, is attached as the attribute
#'   `"result"`. The error of class `hr_chat_turn_failed` carries that
#'   result as `result`.
#' @seealso [hr_conversation()], [hr_say()], [hr_script_client()],
#'   [hr_trace_html()],
#'   `vignette("context")`, section "One turn at a time"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_script_client(list(
#'   "Noted: every figure in euros.",
#'   "Revenue was 4.2 million euros."
#' ))
#' conv <- hr_conversation(cl, system = "Answer in one sentence.")
#' hr_chat_turn(conv, "Report every figure in euros.")[, c("id", "role", "sent", "text")]
#' hr_chat_turn(conv, "What was revenue?")[, c("id", "role", "sent", "text")]
#'
#' # The conversation was updated in place: it holds both exchanges.
#' nrow(as.data.frame(conv))
#'
#' # A failed request is an error, and your turn is taken out of the history.
#' down <- hr_script_client(list(list(status = 400)))
#' quiet <- hr_conversation(down)
#' err <- tryCatch(hr_chat_turn(quiet, "Hello?"), hr_chat_turn_failed = function(e) e)
#' conditionMessage(err)
#' nrow(as.data.frame(quiet))
#'
#' # Save a report of the exchange.
#' page <- hr_trace_html(conv$trace, path = tempfile(fileext = ".html"), conversation = conv)
#' file.exists(page)
hr_chat_turn <- function(conv, text) {
  check_conversation(conv)
  if (!is_one_text(text)) gr_abort("`text` must be one non-empty string.", class = "gr_bad_setting")
  if (!identical(conv$condense, "none") && !identical(conv$condense, "mask")) {
    gr_abort(sprintf(paste0("hr_chat_turn() sends one request per turn, and a conversation with ",
                            "condense = \"%s\" adds summary requests. Use hr_say()."),
                     conv$condense),
             class = "gr_bad_setting")
  }
  if (isTRUE(conv$ledger$propose)) {
    gr_abort(paste0("hr_chat_turn() sends one request per turn, and a conversation with ",
                    "ledger_propose = TRUE adds a request after each reply. Use hr_say()."),
             class = "gr_bad_setting")
  }
  before <- vapply(conv$turns, function(t) t$id, integer(1))
  res <- hr_say(conv, text)
  if (!isTRUE(res$ok)) {
    why <- as_chr1(res$error, "the request did not return a reply")
    gr_abort(sprintf("The turn was not answered: %s", why), class = "hr_chat_turn_failed",
             result = res)
  }
  rows <- as.data.frame(conv)
  rows <- rows[!rows$id %in% before, , drop = FALSE]
  rownames(rows) <- NULL
  attr(rows, "result") <- res
  rows
}
