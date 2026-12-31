# core-conversation-mask.R: masking old turns of a conversation to ID stubs.
#
# With condense = "mask", a request whose history passes a share of the input
# budget replaces old turns with a stub that names the turn's id, a title and
# how many tokens were left out. The numbers the caller set and the turns'
# tags decide which turns go; no model takes part. A masked turn stays masked
# in later requests, so the prompt changes only when the trigger is passed or
# a turn is unmasked, and each request in between starts with the one before
# it. The stored turns never change: hr_turn() returns a masked turn, and
# hr_unmask() sends it whole again.

#' The condensing modes of a conversation.
#' @noRd
.hr_condense_modes <- c("none", "mask", "summary", "mask_then_summary")

#' The tags masking may replace, in the order it replaces them.
#' @noRd
.hr_mask_tags <- c("refetchable", "verbatim")

#' Who wrote a masked turn, as its stub says it.
#' @noRd
.hr_mask_from <- c(user = "from the user", assistant = "from the assistant",
                   tool = "from a tool", harness = "from the harness")

#' A share as a whole percentage, such as "85%".
#' @noRd
fmt_share <- function(x) sprintf("%s%%", format(round(100 * x, 1), trim = TRUE))

#' The masking settings of hr_conversation(), checked, as one list.
#' @noRd
check_mask_settings <- function(condense, trigger, keep, recent, tags, budget) {
  if (!is.character(condense) || length(condense) != 1L || is.na(condense) ||
      !condense %in% .hr_condense_modes) {
    gr_abort(sprintf("`condense` must be one of %s.",
                     paste0("\"", .hr_condense_modes, "\"", collapse = ", ")),
             class = "gr_bad_setting")
  }
  one_share <- function(x) is.numeric(x) && length(x) == 1L && !is.na(x) && x > 0 && x <= 1
  if (!one_share(trigger)) {
    gr_abort("`mask_trigger` must be one number above 0 and at most 1.", class = "gr_bad_setting")
  }
  if (!one_share(keep) || keep > trigger) {
    gr_abort("`mask_keep` must be one number above 0 and at most `mask_trigger`.",
             class = "gr_bad_setting")
  }
  if (!is.numeric(recent) || length(recent) != 1L || is.na(recent) || recent < 0 ||
      recent != round(recent) || recent > .Machine$integer.max) {
    gr_abort("`mask_recent` must be one whole number of 0 or more.", class = "gr_bad_setting")
  }
  if (!is.character(tags) || !length(tags) || anyNA(tags) || !all(tags %in% .hr_mask_tags)) {
    gr_abort(paste0("`mask_tags` must be \"refetchable\", \"verbatim\" or both. ",
                    "Pinned turns are never masked."), class = "gr_bad_setting")
  }
  if (!is.null(budget) && (!is.numeric(budget) || length(budget) != 1L || is.na(budget) ||
                           !is.finite(budget) || budget < 1)) {
    gr_abort("`budget` must be NULL or one positive number of tokens.", class = "gr_bad_setting")
  }
  list(condense = condense, trigger = as.numeric(trigger), keep = as.numeric(keep),
       recent = as.integer(recent), tags = .hr_mask_tags[.hr_mask_tags %in% tags],
       budget = if (is.null(budget)) NULL else as.integer(min(floor(budget), .Machine$integer.max)))
}

#' The title a stub shows for a turn: the one given, or the start of the
#' turn's first non-blank line, cut at a word under 60 characters.
#' @noRd
mask_title <- function(turn) {
  title <- turn$title
  if (is.null(title)) {
    lines <- trimws(strsplit(turn$text, "\n", fixed = TRUE)[[1]])
    title <- gsub("[[:space:]]+", " ", lines[nzchar(lines)][1])
    if (nchar(title) > 60L) {
      cut <- substr(title, 1L, 57L)
      at <- regexpr("[[:space:]][^[:space:]]*$", cut)
      if (at > 20L) cut <- substr(cut, 1L, at - 1L)
      title <- paste0(cut, "...")
    }
  }
  gsub("\"", "'", gsub("[[:space:]]+", " ", title))
}

#' The stub that takes a masked turn's place. It names the turn's id, the
#' tokens left out and who wrote them, so the model can see what is missing
#' and ask for it. The code that masks writes it; nothing infers it later.
#' @noRd
mask_stub <- function(turn, tokens) {
  from <- if (turn$origin %in% names(.hr_mask_from)) .hr_mask_from[[turn$origin]] else
    "from the conversation"
  sprintf("[turn %d omitted: \"%s\" (%d tokens %s). Ask for turn %d by id to see it again.]",
          turn$id, mask_title(turn), as.integer(tokens), from, turn$id)
}

#' The form of a stub mask_stub() writes, for a replay that undoes it.
#' @noRd
.hr_mask_stub_form <- paste0("^\\[turn [0-9]+ omitted: \"[^\"]*\" \\([0-9]+ tokens from [a-z ]+\\)\\. ",
                             "Ask for turn [0-9]+ by id to see it again\\.\\]$")

#' The turn ids a text names as "turn 7" or "turn #7", or after the plural as
#' a list ("turns 3 and 7", "turns 3, 5, or 7") or a range ("turns 3 to 7",
#' "turns 3-7"). `known` are the ids of the conversation's turns: a range names
#' those of them between its ends, however far it reaches. The singular names
#' one turn, since "turn 3 to 5 minutes" is no range.
#' @noRd
mask_named_ids <- function(text, known = integer(0)) {
  one <- "#?\\s*[0-9]+"
  to <- "(?:\\s*[-\u2013\u2014]\\s*|\\s+(?:to|through|thru)\\s+)"
  part <- sprintf("%s(?:%s%s)?", one, to, one)
  sep <- "(?:\\s*,\\s*(?:(?:and|or)\\s+)?|\\s+(?:and|or|&)\\s+)"
  pattern <- sprintf("(?i)\\bturn\\s*%s|\\bturns\\s*%s(?:%s%s)*", one, part, sep, part)
  find <- function(p, x) regmatches(x, gregexpr(p, x, perl = TRUE))
  ids <- lapply(unlist(find(paste0("(?i)", part), find(pattern, text)[[1]])), function(p) {
    ends <- as.numeric(find("[0-9]+", p)[[1]])
    if (length(ends) < 2L) return(ends)
    c(ends[1L], sort(known[known > min(ends) & known < max(ends)]), ends[2L])
  })
  ids <- unique(as.numeric(unlist(ids)))
  as.integer(ids[ids <= .Machine$integer.max])
}

#' The input budget masking measures the history against.
#' @noRd
mask_budget <- function(conv, max_output) {
  if (!is.null(conv$mask$budget)) return(conv$mask$budget)
  hr_budget(conversation_model(conv), reserve_output = max_output)$input
}

#' Unmask turns `ids` in a copy of a conversation's state: `turns` and
#' `epoch`. Returns the new turns and epoch, the ids that were masked and the
#' trace note that records the change, or NULL when no turn was masked.
#' @noRd
mask_lift_state <- function(turns, epoch, ids, how, model) {
  at <- which(vapply(turns, function(t) t$id %in% ids && isTRUE(t$masked), logical(1)))
  if (!length(at)) return(list(turns = turns, epoch = epoch, lifted = integer(0), note = NULL))
  for (i in at) {
    turns[[i]]$masked <- FALSE
    turns[[i]]$unmasked <- turns[[i]]$unmasked + 1L
    # Sent whole in the next request at least, so unmasking it is not undone
    # before anyone sees it.
    turns[[i]]$hold <- TRUE
  }
  epoch <- epoch + 1L
  lifted <- vapply(turns[at], function(t) t$id, integer(1))
  added <- sum(hr_count_tokens(vapply(turns[at], function(t) t$text, character(1)),
                               model = model))
  list(turns = turns, epoch = epoch, lifted = lifted,
       note = list(label = "conversation.unmask",
                   detail = list(epoch = epoch, turns = lifted, how = how,
                                 tokens_added = added)))
}

#' Unmask turns `ids` of `conv`, record it in the trace and start a new
#' epoch. Returns the ids that were masked.
#' @noRd
mask_lift <- function(conv, ids, how) {
  st <- mask_lift_state(conv$turns, conv$epoch, ids, how, conversation_model(conv))
  if (!length(st$lifted)) return(integer(0))
  conv$turns <- st$turns
  conv$epoch <- st$epoch
  conversation_note(conv, st$note$label, st$note$detail)
  st$lifted
}

#' Apply the changes a packed request made to the masks: the masked and
#' unmasked marks, the epoch and the trace notes. hr_say() calls it once the
#' request has a reply, so a request that is refused, fails or throws leaves
#' the conversation as it was. Hold marks are cleared: the request that
#' carried the unmasked turns whole went out. Under the summary modes the
#' commit also carries the summaries (core-conversation-summary.R): which
#' summary each turn is in, and the summaries in force.
#' @noRd
mask_commit <- function(conv, packed) {
  ch <- packed$commit
  if (is.null(ch)) return(invisible(conv))
  ids <- vapply(conv$turns, function(t) t$id, integer(1))
  for (t in ch$turns) {
    i <- match(t$id, ids)
    if (is.na(i)) next
    conv$turns[[i]]$masked <- isTRUE(t$masked)
    conv$turns[[i]]$unmasked <- t$unmasked
    if (!is.null(ch$folds)) conv$turns[[i]]$fold <- t$fold
  }
  if (!is.null(ch$folds)) {
    # Under a restart the commit holds only the turns after it, and the
    # summaries of the turns it covers stay dropped.
    kept <- vapply(ch$turns, function(t) t$id, integer(1))
    conv$folds <- Filter(function(f) any(f$turns %in% kept), ch$folds)
    conv$fold_count <- ch$fold_count
  }
  for (i in seq_along(conv$turns)) conv$turns[[i]]$hold <- NULL
  conv$epoch <- ch$epoch
  for (n in ch$notes) conversation_note(conv, n$label, n$detail)
  invisible(conv)
}

#' The packed view of a conversation under condense = "mask".
#'
#' The stage order: a masked turn the new user turn names is unmasked; below
#' the trigger nothing more changes; past it, the oldest turns that may be
#' masked are replaced by stubs until the history is at or under the keep
#' share. hr_say() reports a history still over the budget, and sends it.
#'
#' The conversation is not changed here. The masks, the epoch and the trace
#' notes this request would bring are returned as `commit`, for
#' mask_commit() to apply once the request has a reply. `extra` is the
#' tokens the request carries beside the turns, the ledger block and the
#' restart message, which count toward the trigger and the keep share but
#' are never masked. `turns` are the turns the request may send, those after
#' a restart, and `epoch` the epoch they start from. `fixed`, under
#' condense = "mask_then_summary", gives the tokens each turn a summary
#' stands for counts in the view, NA for the others; those turns are never
#' masked (core-conversation-summary.R). Besides the messages, the result
#' gives each turn's tokens in the view (`view`) and whether it is masked.
#' @noRd
mask_pack <- function(conv, max_output = NULL, extra = 0L, turns = conv$turns,
                      epoch = conv$epoch, fixed = NULL) {
  m <- conv$mask
  model <- conversation_model(conv)
  newest <- turns[[length(turns)]]
  named <- mask_named_ids(newest$text, vapply(turns, function(t) t$id, integer(1)))
  st <- mask_lift_state(turns, epoch, setdiff(named, newest$id), "reference", model)
  turns <- st$turns
  epoch <- st$epoch
  notes <- if (is.null(st$note)) list() else list(st$note)
  budget <- mask_budget(conv, max_output)
  ids <- vapply(turns, function(t) t$id, integer(1))
  full <- hr_count_tokens(vapply(turns, function(t) t$text, character(1)), model = model)
  stubs <- vapply(seq_along(turns), function(i) mask_stub(turns[[i]], full[i]), character(1))
  stub_tokens <- hr_count_tokens(stubs, model = model)
  masked <- vapply(turns, function(t) isTRUE(t$masked), logical(1))
  view <- ifelse(masked, stub_tokens, full)
  folded <- if (is.null(fixed)) logical(length(turns)) else !is.na(fixed)
  view[folded] <- fixed[folded]
  if (sum(view) + extra > m$trigger * budget) {
    n <- length(turns)
    # The newest batch: the turns added since the last request that got a
    # reply.
    protected <- vapply(turns, function(t) t$batch == conv$replies, logical(1))
    if (m$recent > 0L) protected[seq.int(max(1L, n - m$recent + 1L), n)] <- TRUE
    protected[ids %in% named] <- TRUE
    protected[vapply(turns, function(t) isTRUE(t$hold), logical(1))] <- TRUE
    tags <- vapply(turns, function(t) t$tag, character(1))
    ok <- !masked & !folded & !protected & tags %in% m$tags & stub_tokens < full
    cand <- which(ok)
    # Refetchable turns first, then turns never unmasked before, then the
    # oldest.
    refetched <- vapply(turns, function(t) t$unmasked, integer(1))
    cand <- cand[order(match(tags[cand], .hr_mask_tags), refetched[cand] > 0L, ids[cand])]
    goal <- m$keep * budget
    chosen <- integer(0)
    for (i in cand) {
      if (sum(view) + extra <= goal) break
      view[i] <- stub_tokens[i]
      masked[i] <- TRUE
      chosen <- c(chosen, i)
    }
    if (length(chosen)) {
      for (i in chosen) turns[[i]]$masked <- TRUE
      epoch <- epoch + 1L
      before <- sum(view) + extra + sum(full[chosen] - stub_tokens[chosen])
      notes[[length(notes) + 1L]] <- list(label = "conversation.mask", detail = list(
        epoch = epoch, turns = ids[chosen],
        tokens_saved = sum(full[chosen] - stub_tokens[chosen]),
        tokens_before = before, tokens_after = sum(view) + extra, budget = budget,
        trigger = m$trigger, keep = m$keep))
    }
  }
  list(messages = lapply(seq_along(turns), function(i) {
    list(role = turns[[i]]$role, content = if (masked[i]) stubs[i] else turns[[i]]$text)
  }), ids = ids, tokens = as.integer(sum(view) + extra), budget = as.integer(budget),
  view = as.integer(view), masked = masked,
  commit = list(turns = turns, epoch = epoch, notes = notes))
}

#' Get a turn of a conversation by id
#'
#' `hr_turn()` returns the stored text of one turn. A turn that masking or
#' a summary left out of the requests is stored whole, and `hr_turn()`
#' returns the text a stub or a summary stands for. See "Masking old turns" and
#' "Summarising old turns" in [hr_conversation()].
#'
#' @param conv An [hr_conversation()].
#' @param id The turn's id, as `as.data.frame(conv)$id` and the stubs show
#'   it: 0 for the system prompt, then 1, 2, ... in the order the turns were
#'   added.
#' @return The turn's text, one string, as it was added.
#' @seealso [hr_unmask()], [hr_conversation()],
#'   `vignette("context")`, section "Masking old turns"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Noted.")
#' conv <- hr_conversation(cl, condense = "mask", budget = 120, mask_recent = 0)
#' hr_add_turn(conv, paste("Log:", strrep("all rows passed; ", 24)), origin = "tool")
#' hr_say(conv, "Read the log.")$ok
#' hr_say(conv, "Next step?")$ok
#' # Turn 1 went out as a stub, and is stored whole.
#' cl$calls()[[2]]$messages[[1]]$content
#' hr_turn(conv, 1)
hr_turn <- function(conv, id) {
  plain_args()
  check_conversation(conv)
  i <- conversation_turn_index(conv, id)
  conv$turns[[i]]$text
}

#' Send masked or summarised turns whole again
#'
#' `hr_unmask()` takes turns out of the mask, so the next request sends
#' them whole. Naming a turn in the text of [hr_say()], as "turn 7", in a
#' list such as "turns 3 and 7" or in a range such as "turns 3 to 7",
#' unmasks it the same way. Either changes
#' the request at that turn, so it starts a new epoch and is recorded in the
#' trace as a `"conversation.unmask"` step. The next request sends an
#' unmasked turn whole, whatever the trigger. After that, when the
#' history passes the trigger, it is masked again only after the turns that
#' were never unmasked. See "Masking old turns" in [hr_conversation()].
#'
#' A turn that a summary stands for is restored the same way: the summary
#' is dropped and every turn it stood for is sent whole again, recorded as
#' a `"conversation.summary_drop"` step. See "Summarising old turns" in
#' [hr_conversation()].
#'
#' @param conv An [hr_conversation()].
#' @param id One or more turn ids. Turns that are neither masked nor in a
#'   summary are left as they are.
#' @return The ids of the turns that were masked or summarised and now are
#'   not, invisibly, in order.
#' @seealso [hr_turn()], [hr_conversation()],
#'   `vignette("context")`, section "Masking old turns"
#' @family conversation functions
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) "Noted.")
#' conv <- hr_conversation(cl, condense = "mask", budget = 120, mask_recent = 0)
#' hr_add_turn(conv, paste("Log:", strrep("all rows passed; ", 24)), origin = "tool")
#' hr_say(conv, "Read the log.")$ok
#' hr_say(conv, "Next step?")$ok
#' as.data.frame(conv)$masked
#' hr_unmask(conv, 1)
#' as.data.frame(conv)$masked
hr_unmask <- function(conv, id) {
  plain_args()
  check_conversation(conv)
  if (!is.numeric(id) || !length(id) || anyNA(id)) {
    gr_abort("`id` must be one or more turn ids.", class = "gr_bad_setting")
  }
  for (one in id) conversation_turn_index(conv, one)
  id <- as.integer(id)
  invisible(sort(unique(c(mask_lift(conv, id, "caller"), summary_lift(conv, id, "caller")))))
}

#' The position in the history of the turn with id `id`, or an error.
#' @noRd
conversation_turn_index <- function(conv, id) {
  ok <- is.numeric(id) && length(id) == 1L && !is.na(id) && id == round(id) &&
    abs(id) <= .Machine$integer.max
  ids <- vapply(conv$turns, function(t) t$id, integer(1))
  i <- if (ok) match(as.integer(id), ids) else NA_integer_
  if (is.na(i)) {
    gr_abort(sprintf("`id` must be the id of a turn of the conversation: %s.",
                     if (length(ids)) paste(ids, collapse = ", ") else "it has none"),
             class = "gr_bad_setting")
  }
  i
}
