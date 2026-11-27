# core-conversation.R: a multi-turn chat whose history the package keeps.
#
# A conversation holds every turn it has seen, each with a tag that says how
# a later condensing step may treat it, and an origin that says who wrote it.
# Each hr_say() adds the user's turn, packs the history into the messages of
# one request and sends them through hr_call(), so the conversation's one
# governor, its one trace, the cache and replay apply to every turn as they
# do to any call. Packing is a view: it never edits the stored turns. With
# condense = "none" it packs the whole history, which is what a caller
# building the message list by hand sends; condense = "mask" replaces old
# turns with ID stubs (core-conversation-mask.R). Later condensing modes are
# added to conversation_pack() and leave the stored turns as they are. With
# ledger = TRUE the request also carries the decisions ledger
# (core-conversation-ledger.R), which is not a turn. A restart
# (core-conversation-restart.R) replaces the turns it covers with one
# message in every later request.

#' The tags a turn may carry, in the order of how much a condensing step may
#' do to them: nothing, drop it whole, or replace it with a stub.
#' @noRd
.hr_turn_tags <- c("pinned", "verbatim", "refetchable")

#' Who wrote a turn: the caller's system prompt, the user, the model, a tool
#' whose output the caller passed in, or the harness itself.
#' @noRd
.hr_turn_origins <- c("system", "user", "assistant", "tool", "harness")

#' The arguments of hr_call() that a conversation sets itself.
#' @noRd
.hr_conversation_owned <- c("client", "messages", "model", "trace", "label")

#' Start a multi-turn conversation
#'
#' A conversation keeps every turn of a chat with a model and sends each new
#' user turn with the history before it. [hr_say()] adds a turn, sends the
#' request through [hr_call()] and records the reply. The history is always
#' kept whole; what a request sends is a view of it, built anew for each
#' request. By default that view is the whole history in order, the same
#' messages you would send by building the list by hand, so the request,
#' its cache key and its replay key are the same as for that list. With
#' `condense = "mask"`, old turns go out as ID stubs; see "Masking old
#' turns" below.
#'
#' Every turn carries a tag that says what a condensing step may do to it:
#' \describe{
#'   \item{`"pinned"`}{Always sent whole and never condensed. The default
#'     for the user's turns, which carry the requirements and instructions.
#'     The system prompt is always pinned.}
#'   \item{`"verbatim"`}{Never reworded. A condensing step may leave it out
#'     only as a whole. The default for the model's replies, which carry the
#'     figures, quotes and IDs a later turn may rely on.}
#'   \item{`"refetchable"`}{Content you could supply again, such as tool
#'     output or a document excerpt. The first candidate for condensing.
#'     The default for a turn added with [hr_add_turn()].}
#' }
#' Each turn also records its origin: `"system"`, `"user"`, `"assistant"`,
#' `"tool"` or `"harness"`. The tag says how a turn may be condensed; the
#' origin says who wrote it.
#'
#' @section Masking old turns:
#' With `condense = "mask"`, a request whose history passes `mask_trigger`
#' of the input budget replaces the oldest turns with a tag in `mask_tags`
#' by a stub, oldest first, until the history is at or under `mask_keep` of
#' the budget. The budget is `budget` tokens, or with `budget = NULL` the
#' `input` of [hr_budget()] for the conversation's model, reserving the
#' request's `max_output` when [hr_say()] is given one. A stub reads
#' \preformatted{[turn 7 omitted: "<title>" (1200 tokens from a tool). Ask for turn 7 by id to see it again.]}
#' It keeps the turn's role, so the messages alternate as before. The title
#' is the one given to [hr_add_turn()], or the start of the turn's first
#' line.
#'
#' These turns are never masked: pinned turns (the system prompt included),
#' turns tagged outside `mask_tags`, the turns added since the last request
#' that got a reply (the newest batch: the reply to it, turns added with
#' [hr_add_turn()] and the user's new turn), the newest `mask_recent` turns,
#' and any turn the new user turn names as "turn 7" or in a list such as
#' "turns 3 and 7". A masked turn the new user turn names is sent whole
#' again from that request on. A turn is masked only when its stub is
#' shorter. No model takes part in any of this: the numbers you set and the
#' tags decide.
#'
#' Masking changes a request only at two points: when the history passes
#' the trigger, and when a turn is unmasked. A masked turn stays masked in
#' the requests after it, so between those points each request starts with
#' the messages of the one before, byte for byte, and a provider's prompt
#' cache keeps matching. Each change starts a new epoch and is recorded in
#' the trace as a `"conversation.mask"` or `"conversation.unmask"` step,
#' with the turns, the epoch and the tokens saved or added. A change a
#' request brings counts once that request gets a reply, and its step comes
#' after the request's own. A history still
#' over the budget after masking raises a warning of class
#' `hr_pins_overflow`, a subclass of `hr_conversation_unfit`, and is sent as
#' it is: nothing the rules keep is dropped or condensed to make it fit.
#'
#' The stored turns never change: [hr_turn()] returns a masked turn's text,
#' and [hr_unmask()] sends it whole again from the next request on. An
#' unmasked turn, by [hr_unmask()] or by name, is sent whole in the next
#' request whatever the trigger says, and is masked again only after the
#' turns that were never unmasked.
#'
#' @section Decisions ledger:
#' With `ledger = TRUE`, the conversation keeps an itemised ledger of what
#' it has settled: requirements, decisions, facts and open questions. Each
#' item has an id, its text, a status (`"active"`, `"open_question"`,
#' `"superseded"` or `"dropped"`), the ids of the turns it rests on, and
#' optionally a reason and an option the conversation rejected. The ledger
#' changes only by deltas: [hr_ledger_add()], [hr_ledger_edit()] and
#' [hr_ledger_supersede()] for you, and [hr_ledger_propose()] for the
#' model, whose deltas code checks before applying any of them. Nothing is
#' rewritten whole or deleted: a superseded item is marked, names the item
#' that replaced it and stays in [hr_ledger()]. Each delta, applied or
#' rejected, is a `"conversation.ledger"` step in the trace. With
#' `ledger_propose = TRUE`, [hr_say()] asks the model for deltas after each
#' reply, one more request per turn.
#'
#' Each request carries the active items and open questions as one user
#' message just before the new user turn, headed "Decisions ledger:", with
#' each item's id, text, turns, reason and rejected option. Superseded and
#' dropped items are left out of it, not annotated. A ledger with no active
#' item and no open question sends nothing. The ledger is not a turn: the
#' history never stores it, so the messages before it are the history the
#' previous request sent and a provider's prompt cache matches up to it.
#' Under masking its tokens count toward the trigger and the keep share,
#' and it is never masked.
#'
#' @section Restarting:
#' [hr_restart()] starts a fresh request history: from the next request
#' on, the turns it covers are not sent, and one user message after the
#' system prompt takes their place. The message carries your pinned turns
#' word for word (only turns whose origin is `"user"`, newest first within
#' `restart_chars` characters, shown oldest first), the ledger when the
#' conversation keeps one, and a note of the turns left out by id. The turns
#' added since the last reply, that reply included, are sent whole after
#' it. With `restart_trigger`, [hr_say()] restarts by itself when a
#' request, after masking, passes that share of the budget, and a restart
#' made this way counts only once the request gets a reply. The stored
#' history never changes, and each restart is a `"conversation.restart"`
#' step in the trace. See [hr_restart()].
#'
#' A conversation has one trace and one governor. Every request is an
#' ordinary [hr_call()] recorded in `trace` under `label`, so the governor's
#' limits and reserves, an [hr_cache_client()] and an [hr_replay_client()]
#' apply to each turn as to any other call. With `trace = NULL` the
#' conversation starts its own, as `hr_trace(governor = governor)`. Given a
#' trace with no governor and a `governor`, the governor is attached to that
#' trace. A trace that already has a different governor is an error.
#'
#' The conversation is an environment: [hr_say()] and [hr_add_turn()] change
#' it in place. `as.data.frame()` lists its turns, and `$trace` is its
#' trace.
#'
#' @param client A client from [hr_client()], [hr_mock_client()] or another
#'   client constructor.
#' @param system `NULL` (the default) for no system prompt, or one string,
#'   sent first in every request as a `"system"` message. It is turn 0 and
#'   pinned.
#' @param model `NULL` (the default) for the client's model, or a model id
#'   every request of the conversation uses.
#' @param governor `NULL` (the default), or an [hr_governor()] whose limits
#'   hold for the whole conversation.
#' @param trace `NULL` (the default) to start a new trace, or a trace from
#'   [hr_trace()] to record the conversation's requests in.
#' @param label The label of each request in the trace; `"conversation"` by
#'   default.
#' @param condense How a request is built from the history: `"none"` (the
#'   default) sends the whole history, `"mask"` replaces old turns with ID
#'   stubs once the history passes `mask_trigger`. See "Masking old turns".
#' @param mask_trigger The share of the budget, above 0 and at most 1, that
#'   the history must pass before turns are masked; 0.85 by default.
#' @param mask_keep The share of the budget, above 0 and at most
#'   `mask_trigger`, that masking brings the history down to; 0.5 by
#'   default.
#' @param mask_recent How many of the newest turns are never masked, a
#'   whole number of 0 or more; 4 by default. The turns added since the last
#'   reply are never masked whatever its value.
#' @param mask_tags The tags of the turns masking may replace:
#'   `"refetchable"` (the default), or `c("refetchable", "verbatim")` to
#'   also leave out verbatim turns, each as a whole. Refetchable turns go
#'   first. Pinned turns are never masked.
#' @param budget `NULL` (the default) for the input room [hr_budget()]
#'   gives the conversation's model, or a positive number of tokens. Read
#'   only when `condense = "mask"` or `restart_trigger` is set.
#' @param ledger `FALSE` (the default), or `TRUE` to keep a decisions
#'   ledger and send it with each request. See "Decisions ledger".
#' @param ledger_propose `FALSE` (the default), or `TRUE` for [hr_say()]
#'   to ask the model for changes to the ledger after each reply, with
#'   [hr_ledger_propose()]. Needs `ledger = TRUE`.
#' @param restart_trigger `NULL` (the default) for no restart unless you
#'   call [hr_restart()], or the share of the budget, above 0 and at most
#'   1, a request must pass for [hr_say()] to restart first. See
#'   "Restarting".
#' @param restart_chars How many characters of your pinned turns a restart
#'   message may carry, a whole number of 0 or more; 8000 by default.
#' @param x An `hr_conversation`.
#' @param row.names Optional row names for the result.
#' @param optional,... Ignored.
#' @return `hr_conversation()` returns an environment of class
#'   `hr_conversation`. `as.data.frame()` returns one row per turn, oldest
#'   first, with `id` (0 for the system prompt, then 1, 2, ... in the order
#'   the turns were added), `role`, `origin`, `tag`, `tokens` (counted with
#'   the session's tokenizer for the conversation's model), `sent` (whether
#'   the turn was in the last request that went out, whole or as a stub),
#'   `masked` (whether it is masked, so the next request carries its stub)
#'   and `text` (the stored text, never the stub).
#' @seealso [hr_say()], [hr_add_turn()], [hr_turn()], [hr_unmask()],
#'   [hr_ledger()], [hr_restart()], [hr_call()], [hr_governor()]
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) {
#'   paste("Reply to:", messages[[length(messages)]]$content)
#' })
#' conv <- hr_conversation(cl, system = "Answer in one sentence.")
#' hr_say(conv, "Use metric units throughout.")$text
#' hr_say(conv, "How far is it from Paris to Lyon?")$text
#' conv
#' as.data.frame(conv)[, c("id", "role", "tag", "tokens", "sent")]
#'
#' # The second request carried the whole history.
#' length(cl$calls()[[2]]$messages)
#'
#' # Masking: past 85% of a 140-token budget, old tool output becomes a stub.
#' small <- hr_conversation(cl, condense = "mask", budget = 140, mask_recent = 0)
#' hr_add_turn(small, paste("Tool log:", strrep("row ok; ", 30)), origin = "tool",
#'             title = "tool log")
#' hr_say(small, "Summarise the log.")$ok
#' hr_say(small, "Anything else?")$ok
#' cl$calls()[[4]]$messages[[1]]$content
#' as.data.frame(small)[, c("id", "tag", "tokens", "masked")]
#'
#' # A decisions ledger, sent with each request just before the new turn.
#' led <- hr_conversation(cl, ledger = TRUE)
#' hr_say(led, "Report every figure in euros.")$ok
#' hr_ledger_add(led, "Report every figure in euros.", turns = 1)
#' hr_say(led, "What was revenue?")$ok
#' cl$calls()[[length(cl$calls())]]$messages[[3]]$content
hr_conversation <- function(client, system = NULL, model = NULL, governor = NULL,
                            trace = NULL, label = "conversation", condense = "none",
                            mask_trigger = 0.85, mask_keep = 0.5, mask_recent = 4L,
                            mask_tags = "refetchable", budget = NULL, ledger = FALSE,
                            ledger_propose = FALSE, restart_trigger = NULL,
                            restart_chars = 8000L) {
  if (!inherits(client, "gr_client")) {
    gr_abort("`client` must come from hr_client(), hr_mock_client() or another client constructor.",
             class = "gr_bad_setting")
  }
  if (!is.null(system) && !is_one_text(system)) {
    gr_abort("`system` must be NULL or one non-empty string.", class = "gr_bad_setting")
  }
  if (!is.null(model) && !is_one_text(model)) {
    gr_abort("`model` must be NULL or one model id.", class = "gr_bad_setting")
  }
  if (!is_one_text(label)) gr_abort("`label` must be one non-empty string.", class = "gr_bad_setting")
  if (!is.null(governor) && !inherits(governor, "hr_governor")) {
    gr_abort("`governor` must come from hr_governor(), or be NULL.", class = "gr_bad_setting")
  }
  if (!is.null(trace) && !inherits(trace, "gr_trace")) {
    gr_abort("`trace` must come from hr_trace(), or be NULL.", class = "gr_bad_setting")
  }
  mask <- check_mask_settings(condense, mask_trigger, mask_keep, mask_recent, mask_tags, budget)
  check_ledger_settings(ledger, ledger_propose)
  restart <- check_restart_settings(restart_trigger, restart_chars)
  if (is.null(trace)) {
    trace <- hr_trace(governor = governor)
  } else if (!is.null(governor)) {
    has <- trace[["governor"]]
    if (is.null(has)) {
      trace$governor <- governor
    } else if (!identical(has, governor)) {
      gr_abort(paste0("`trace` already has a governor. Give the conversation's governor to ",
                      "hr_trace(governor = ) or to hr_conversation(), not a different one to each."),
               class = "gr_bad_setting")
    }
  }
  e <- new.env(parent = emptyenv())
  e$client <- client
  e$model <- model
  e$label <- label
  e$trace <- trace
  e$turns <- list()
  e$next_id <- 1L
  e$requests <- 0L
  # The requests that got a reply. A turn's `batch` is this count when it
  # was added, so the newest batch is the turns added since the last reply.
  e$replies <- 0L
  # The ids of the turns the last request that went out carried.
  e$last_sent <- integer(0)
  # How a request is built from the history: "none", the whole history, or
  # "mask", old turns replaced with ID stubs (core-conversation-mask.R).
  e$condense <- mask$condense
  e$mask <- mask
  # Each change masking makes to the requests starts a new epoch.
  e$epoch <- 0L
  # The tokens and budget of the last request that went out.
  e$last_tokens <- NA_integer_
  e$last_budget <- NA_integer_
  # The decisions ledger (core-conversation-ledger.R), or NULL when the
  # conversation keeps none.
  e$ledger <- conv_ledger_new(ledger, ledger_propose)
  # Restarts (core-conversation-restart.R): the settings, the current
  # restart, whose message replaces the turns it covers, and every restart
  # so far.
  e$restart_set <- restart
  e$restart <- NULL
  e$restarts <- list()
  conv <- structure(e, class = "hr_conversation")
  if (!is.null(system)) conversation_add(conv, system, "system", "system", "pinned", id = 0L)
  conv
}

#' Whether `x` is one non-empty string.
#' @noRd
is_one_text <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
}

#' A turn tag, checked.
#' @noRd
check_turn_tag <- function(tag, arg = "tag") {
  if (!is.character(tag) || length(tag) != 1L || is.na(tag) || !tag %in% .hr_turn_tags) {
    gr_abort(sprintf("`%s` must be one of %s.", arg,
                     paste0("\"", .hr_turn_tags, "\"", collapse = ", ")),
             class = "gr_bad_setting")
  }
  tag
}

#' A conversation, checked.
#' @noRd
check_conversation <- function(conv) {
  if (!inherits(conv, "hr_conversation")) {
    gr_abort("`conv` must come from hr_conversation().", class = "gr_bad_setting")
  }
  conv
}

#' Add one turn to a conversation's history and return its id.
#' @noRd
conversation_add <- function(conv, text, role, origin, tag, id = NULL, title = NULL,
                             finish = NA_character_) {
  if (is.null(id)) {
    id <- conv$next_id
    conv$next_id <- id + 1L
  }
  conv$turns[[length(conv$turns) + 1L]] <- list(
    id = as.integer(id), role = role, origin = origin, tag = tag,
    text = mark_utf8(text), batch = conv$replies, title = title, masked = FALSE,
    unmasked = 0L, finish = finish)
  id
}

#' Remove the turn with id `id` from the history, and give its id back when
#' it was the last one handed out, so ids stay consecutive.
#' @noRd
conversation_drop <- function(conv, id) {
  keep <- vapply(conv$turns, function(t) t$id != id, logical(1))
  conv$turns <- conv$turns[keep]
  if (identical(conv$next_id, id + 1L)) conv$next_id <- id
  invisible(conv)
}

#' The view of the history one request sends: the messages, the ids of the
#' turns they come from and their tokens. With `condense = "none"` it is the
#' whole history in order, one message per turn, the text as stored. With
#' `"mask"`, mask_pack() first masks old turns when the history passes the
#' trigger, and a masked turn is sent as its stub. `max_output` is the
#' request's output cap, which the budget reserves. After a restart
#' (core-conversation-restart.R), the turns it covers are left out and its
#' message follows the system prompt; `restart` is the current restart, or
#' one hr_say() is about to make.
#' @noRd
conversation_pack <- function(conv, max_output = NULL, restart = conv$restart) {
  block <- conv_ledger_block(conv)
  turns <- conv$turns
  head <- NULL
  if (!is.null(restart)) {
    # The restart message carries the ledger of its time; the request
    # repeats it only once it has changed.
    if (identical(block, restart$ledger)) block <- NULL
    turns <- Filter(function(t) !t$id %in% restart$covered, turns)
    head <- restart$text
  }
  if (identical(conv$condense, "mask")) {
    beside <- c(block, head)
    extra <- if (is.null(beside)) 0L else
      as.integer(sum(hr_count_tokens(beside, model = conversation_model(conv))))
    packed <- mask_pack(conv, max_output, extra, turns = turns,
                        epoch = max(conv$epoch, restart$epoch))
  } else {
    packed <- list(messages = lapply(turns, function(t) list(role = t$role, content = t$text)),
                   ids = vapply(turns, function(t) t$id, integer(1)), tokens = NA_integer_,
                   budget = NA_integer_)
  }
  packed$messages <- restart_insert(packed$messages, head)
  if (!is.null(restart)) packed$ids <- sort(c(packed$ids, restart$carried))
  packed$messages <- conv_ledger_insert(packed$messages, block)
  packed
}

#' Send the next user turn of a conversation
#'
#' `hr_say()` adds `text` to the conversation as a user turn, sends the
#' history through [hr_call()] and adds the reply as an assistant turn. The
#' request goes out under the conversation's model, trace and label, so the
#' trace's governor, a cache and a replay apply to it as to any call.
#'
#' When the request fails or the governor refuses it (`ok = FALSE`), or
#' [hr_call()] throws an error, the user's turn is taken out of the history
#' again and no reply is added. The masks, the epoch and the trace steps
#' masking would have made are left out too, so calling `hr_say()` again
#' with the same text sends the same request. A
#' reply cut off at the output cap has `ok = TRUE` and is kept, with
#' `finish_reason = "length"` on the result.
#'
#' With `hr_conversation(restart_trigger = )`, a request over that share
#' of the budget is first rebuilt from a restart (see [hr_restart()]), which
#' counts only once the request gets a reply.
#'
#' In a conversation that keeps a ledger, the request carries it just
#' before the user's turn. With `ledger_propose = TRUE`, a reply is
#' followed by [hr_ledger_propose()], one more request; see "Decisions
#' ledger" in [hr_conversation()].
#'
#' @param conv An [hr_conversation()].
#' @param text The user's turn, one string.
#' @param tag The user turn's tag: `"pinned"` (the default), `"verbatim"`
#'   or `"refetchable"`. See [hr_conversation()].
#' @param reply_tag The reply's tag: `"verbatim"` (the default), `"pinned"`
#'   or `"refetchable"`.
#' @param ... Other arguments of [hr_call()], such as `max_output`,
#'   `temperature`, `effort` or `closing`. The conversation sets `client`,
#'   `messages`, `model`, `trace` and `label` itself.
#' @return The [gr_result] of the request, as [hr_call()] returns it.
#' @seealso [hr_conversation()], [hr_add_turn()], [hr_call()]
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) {
#'   sprintf("I have seen %d message(s).", length(messages))
#' })
#' conv <- hr_conversation(cl)
#' hr_say(conv, "Report every figure in euros.")$text
#' hr_say(conv, "What was revenue in 2024?")$text
#'
#' # A refused request leaves the history as it was.
#' tight <- hr_conversation(cl, governor = hr_governor(max_calls = 1))
#' hr_say(tight, "First question.")$ok
#' hr_say(tight, "Second question.")$ok
#' nrow(as.data.frame(tight))
hr_say <- function(conv, text, tag = "pinned", reply_tag = "verbatim", ...) {
  check_conversation(conv)
  if (!is_one_text(text)) gr_abort("`text` must be one non-empty string.", class = "gr_bad_setting")
  tag <- check_turn_tag(tag)
  reply_tag <- check_turn_tag(reply_tag, "reply_tag")
  dots <- names(list(...))
  owned <- intersect(dots, .hr_conversation_owned)
  if (length(owned)) {
    gr_abort(sprintf("The conversation sets %s itself; do not pass %s to hr_say().",
                     paste0("`", .hr_conversation_owned, "`", collapse = ", "),
                     paste0("`", owned, "`", collapse = ", ")),
             class = "gr_bad_setting")
  }
  id <- conversation_add(conv, text, "user", "user", tag)
  # Until a reply is recorded, any way out (a refusal, a failed request or
  # an error hr_call() throws) takes the user's turn out again.
  replied <- FALSE
  on.exit(if (!replied) conversation_drop(conv, id), add = TRUE)
  max_output <- list(...)[["max_output"]]
  packed <- conversation_pack(conv, max_output)
  # A restart the trigger calls for is made in the request's view first and
  # kept only once the request gets a reply, as masks are.
  restart <- restart_due(conv, packed, max_output)
  if (!is.null(restart)) packed <- conversation_pack(conv, max_output, restart = restart)
  res <- hr_call(conv$client, packed$messages, model = conv$model, trace = conv$trace,
                 label = conv$label, ...)
  refused <- isTRUE(res[["refused", exact = TRUE]])
  if (!refused) {
    conv$requests <- conv$requests + 1L
    conv$last_sent <- packed$ids
    conv$last_tokens <- packed$tokens
    conv$last_budget <- packed$budget
  }
  if (isTRUE(res$ok)) {
    # A restart, masks, the epoch and their trace notes count only for a
    # request that got a reply, so a retry after a failure sends the same
    # request.
    if (!is.null(restart)) restart_commit(conv, restart)
    mask_commit(conv, packed)
    conv$replies <- conv$replies + 1L
    conversation_add(conv, res$text, "assistant", "assistant", reply_tag,
                     finish = as_chr1(res$finish_reason, NA_character_))
    replied <- TRUE
    if (isTRUE(conv$ledger$propose)) hr_ledger_propose(conv)
  } else {
    conv$last_sent <- setdiff(conv$last_sent, id)
  }
  # Warned last, once the history is settled, and only for a request that
  # went out.
  if (!refused && !is.na(packed$budget) && packed$tokens > packed$budget) {
    gr_warn(sprintf(paste0("The conversation's history is %d tokens after masking, over the ",
                           "budget of %d. Pinned turns, the newest turns and turns outside ",
                           "`mask_tags` are never masked. The request is sent as it is."),
                    packed$tokens, packed$budget),
            class = c("hr_pins_overflow", "hr_conversation_unfit"))
  }
  res
}

#' Add a turn to a conversation without sending it
#'
#' `hr_add_turn()` puts a turn into the history without a request. Use it
#' for content the next [hr_say()] should see: a tool's output, a document
#' excerpt, or an earlier exchange you want the conversation to start from.
#' The turn is sent with the history from the next request on.
#'
#' @param conv An [hr_conversation()].
#' @param text The turn's text, one string.
#' @param role `"user"` (the default) or `"assistant"`.
#' @param tag The turn's tag: `"refetchable"` (the default), `"verbatim"` or
#'   `"pinned"`. See [hr_conversation()].
#' @param origin Who wrote the turn: `NULL` (the default) for the role's
#'   own origin (`"user"` or `"assistant"`), or `"tool"` or `"harness"`.
#' @param title `NULL` (the default), or a short string a stub shows in
#'   the turn's place when masking leaves it out. With `NULL` the stub shows
#'   the start of the turn's first line.
#' @return The new turn's id, invisibly.
#' @seealso [hr_conversation()], [hr_say()], [hr_turn()]
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Revenue was 4.2 million.")
#' conv <- hr_conversation(cl)
#' hr_add_turn(conv, "Annual report excerpt: revenue was 4.2 million euros.",
#'             origin = "tool")
#' hr_say(conv, "What was revenue?")$text
#' as.data.frame(conv)[, c("id", "role", "origin", "tag")]
hr_add_turn <- function(conv, text, role = c("user", "assistant"), tag = "refetchable",
                        origin = NULL, title = NULL) {
  check_conversation(conv)
  if (!is_one_text(text)) gr_abort("`text` must be one non-empty string.", class = "gr_bad_setting")
  role <- if (identical(role, c("user", "assistant"))) "user" else role
  if (!is.character(role) || length(role) != 1L || is.na(role) ||
      !role %in% c("user", "assistant")) {
    gr_abort("`role` must be \"user\" or \"assistant\".", class = "gr_bad_setting")
  }
  tag <- check_turn_tag(tag)
  if (is.null(origin)) origin <- role
  if (!is.character(origin) || length(origin) != 1L || is.na(origin) ||
      !origin %in% c(role, "tool", "harness")) {
    gr_abort(sprintf("`origin` must be NULL, \"%s\", \"tool\" or \"harness\".", role),
             class = "gr_bad_setting")
  }
  if (!is.null(title) && !is_one_text(title)) {
    gr_abort("`title` must be NULL or one non-empty string.", class = "gr_bad_setting")
  }
  invisible(conversation_add(conv, text, role, origin, tag, title = title))
}

#' @rdname hr_conversation
#' @export
as.data.frame.hr_conversation <- function(x, row.names = NULL, optional = FALSE, ...) {
  turns <- x$turns
  text <- vapply(turns, function(t) t$text, character(1))
  ids <- vapply(turns, function(t) t$id, integer(1))
  out <- data.frame(
    id = ids,
    role = vapply(turns, function(t) t$role, character(1)),
    origin = vapply(turns, function(t) t$origin, character(1)),
    tag = vapply(turns, function(t) t$tag, character(1)),
    tokens = if (length(text)) hr_count_tokens(text, model = conversation_model(x)) else
      integer(0),
    sent = ids %in% x$last_sent,
    masked = vapply(turns, function(t) isTRUE(t$masked), logical(1)),
    text = text,
    stringsAsFactors = FALSE)
  if (!is.null(row.names)) rownames(out) <- row.names
  out
}

#' The model a conversation's requests use.
#' @noRd
conversation_model <- function(conv) {
  as_chr1(conv$model %||% conv$client$model, NA_character_)
}

#' @rdname hr_conversation
#' @export
print.hr_conversation <- function(x, ...) {
  d <- as.data.frame(x)
  cat(sprintf("<hr_conversation> %d turn(s), %d request(s), model %s\n", nrow(d),
              as.integer(x$requests), conversation_model(x)))
  counts <- vapply(.hr_turn_tags, function(t) sum(d$tag == t), integer(1))
  cat(sprintf("  tags:         %s\n", paste(names(counts), counts, collapse = ", ")))
  cat(sprintf("  history:      %d tokens\n", sum(d$tokens)))
  if (any(d$sent)) {
    sent_tokens <- if (is.na(x$last_tokens)) sum(d$tokens[d$sent]) else x$last_tokens
    cat(sprintf("  last request: %d tokens in %d turn(s)\n", as.integer(sent_tokens),
                sum(d$sent)))
  }
  if (identical(x$condense, "mask")) {
    m <- x$mask
    room <- if (is.null(m$budget)) "the budget" else sprintf("%d tokens", as.integer(m$budget))
    cat(sprintf("  condensing:   mask above %s of %s, down to %s\n",
                fmt_share(m$trigger), room, fmt_share(m$keep)))
    cat(sprintf("  masked:       %d turn(s), epoch %d\n", sum(d$masked), as.integer(x$epoch)))
  } else {
    cat(if (length(x$restarts)) "  condensing:   none; each request sends the history since the restart\n"
        else "  condensing:   none; each request sends the whole history\n")
  }
  if (!is.null(x$restart_set$trigger)) {
    cat(sprintf("  restart:      above %s of the budget, carrying up to %d characters\n",
                fmt_share(x$restart_set$trigger), x$restart_set$chars))
  }
  if (length(x$restarts)) {
    cat(sprintf("  restarts:     %d, the last after turn %d\n", length(x$restarts),
                as.integer(x$restart$through)))
  }
  if (!is.null(x$ledger)) {
    st <- vapply(x$ledger$items, function(it) it$status, character(1))
    cat(sprintf("  ledger:       %d active, %d open, %d superseded, %d dropped%s\n",
                sum(st == "active"), sum(st == "open_question"), sum(st == "superseded"),
                sum(st == "dropped"), if (x$ledger$propose) "; the model proposes changes" else ""))
  }
  if (nrow(d)) {
    shown <- utils::tail(seq_len(nrow(d)), 6L)
    if (nrow(d) > length(shown)) cat(sprintf("  ... %d earlier turn(s)\n", nrow(d) - length(shown)))
    for (i in shown) {
      one <- gsub("[[:space:]]+", " ", d$text[i])
      if (nchar(one) > 50L) one <- paste0(substr(one, 1L, 47L), "...")
      cat(sprintf("  %3d %-9s %-11s %s%s\n", d$id[i], d$role[i], d$tag[i],
                  if (d$masked[i]) "(masked) " else "", one))
    }
  }
  invisible(x)
}
