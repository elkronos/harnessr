# core-context-replay.R: a recorded run's history under another context
# strategy, with no model calls.
#
# A trace keeps the prompt of every request as it was sent, after whatever
# strategy the run used. hr_context_replay() rebuilds the history the run
# grew, step by step, from the loop's own requests (a request the run made
# on the side, such as the one that wrote a summary, is not history), with
# the run's own compaction undone (stubs restored from the earlier prompts
# that held them, restatements, summaries and snapshots left out), and runs
# another strategy over it as the loop would: the messages it keeps are what
# the next step grows from. Strings planted by the caller show what each
# strategy keeps; hr_context_compare() puts several strategies side by side.

#' Whether a message is something a compaction wrote rather than the run.
#'
#' A constraint may run over several lines, so a restatement is known by its
#' first two, but in the `first` prompt only by its whole form: nothing was
#' compacted yet, and such a message is more likely a person's own. A summary
#' has no form past its opening, so in the `first` prompt it is kept. A
#' snapshot is known by its whole form in every prompt, and a cleared result's
#' stub by its opening and the tool's role. What
#' hr_conversation() writes is known by its fixed text, beside the functions
#' that write it, and only after the `first` prompt.
#' @noRd
ctx_replay_is_artifact <- function(m, first = FALSE) {
  txt <- as_chr1(m$content, "")
  (if (first) context_constraints_form(txt) else startsWith(txt, paste0(.hr_constraints_prefix, "\n- "))) ||
    (!first && startsWith(txt, .hr_summary_prefix)) || context_snapshot_form(txt) ||
    (identical(m$role, "tool") && startsWith(txt, .hr_cleared_prefix)) ||
    # By bytes, since a tool's output may be no valid text.
    (!first && any(vapply(ctx_replay_conversation_forms(), grepl, NA, x = txt, perl = TRUE, useBytes = TRUE)))
}

#' The forms of the messages a conversation writes into its requests: a masked
#' turn's stub, a summary, a restart and the ledger. A function, since the files
#' they are in load later than this one.
#' @noRd
ctx_replay_conversation_forms <- function() {
  c(.hr_mask_stub_form, .hr_conversation_summary_form, .hr_restart_form, .hr_ledger_block_form)
}

#' A message's identity for the replay: role, call id, calls and text.
#' @noRd
ctx_replay_key <- function(m) {
  calls <- m[["tool_calls", exact = TRUE]]
  paste(as_chr1(m$role, ""), as_chr1(m[["tool_call_id", exact = TRUE]], ""),
        paste(vapply(calls %||% list(), function(cl) as_chr1(cl$id, ""), character(1)),
              collapse = ","),
        as_chr1(m$content, ""), sep = "\r")
}

#' The label of the request a strategy makes to have a summary written, the
#' ending of the label a conversation gives its summariser's requests
#' ("<label>.summarise", see hr_conversation()), the ending of those that ask
#' for ledger entries ("<label>.ledger_propose", see hr_ledger_propose()), and
#' the labels of the agent loop's own requests.
#' @noRd
.hr_replay_summary_label <- "context.summary"
.hr_replay_summarise_suffix <- ".summarise"
.hr_replay_ledger_suffix <- ".ledger_propose"
.hr_replay_loop_labels <- "^agent\\.step\\."

#' Whether a request's label marks it as one the harness made on the side: for
#' a summary, or for ledger entries.
#' @noRd
ctx_replay_is_side <- function(label) {
  label[is.na(label)] <- ""
  label == .hr_replay_summary_label | endsWith(label, .hr_replay_summarise_suffix) |
    endsWith(label, .hr_replay_ledger_suffix)
}

#' Which recorded requests a replay grows the history from. With `labels`
#' `NULL`: the agent loop's own requests when the trace has any, otherwise
#' every request but the ones made on the side. Otherwise the
#' requests whose label matches the regular expression `labels`; a request
#' with no label is matched as the empty string.
#' @noRd
ctx_replay_pick <- function(label, labels = NULL) {
  label[is.na(label)] <- ""
  if (is.null(labels)) {
    loop <- grepl(.hr_replay_loop_labels, label)
    return(if (any(loop)) loop else !ctx_replay_is_side(label))
  }
  if (!is.character(labels) || length(labels) != 1L || is.na(labels) || !nzchar(labels)) {
    gr_abort("`labels` must be `NULL` or one regular expression.", class = "gr_bad_setting")
  }
  tryCatch(suppressWarnings(grepl(labels, label)), error = function(e) {
    gr_abort(sprintf("`labels` is not a regular expression: %s", conditionMessage(e)),
             class = "gr_bad_setting")
  })
}

#' The messages each recorded prompt adds to the run's history, with the
#' run's own compaction undone: a list, one element per request, of the
#' messages new at that request.
#'
#' A message is new when the prompt holds more copies of it than were seen
#' before. That alone would lose one whose words were said before, once a
#' compaction took the earlier copies out, so what stands after the part a
#' prompt kept of the one before is new too: see ctx_replay_grown(). `replies`
#' is what each request was answered.
#' @noRd
ctx_replay_new_messages <- function(prompts, replies = NULL) {
  seen <- list()
  keys <- lapply(prompts, function(prompt) vapply(prompt, ctx_replay_key, ""))
  lapply(seq_along(prompts), function(i) {
    prompt <- prompts[[i]]
    # Told apart from a prompt sent before only by what is new in it.
    before <- keys[seq_len(i - 1L)]
    again <- any(vapply(before, identical, NA, keys[[i]]))
    grown <- if (i > 1L && !again) ctx_replay_grown(prompt, keys[[i]], before, as_chr1(replies[i - 1L], "")) else
      list(from = Inf, shared = Inf)
    left <- seen
    out <- list()
    adds <- FALSE
    for (j in seq_along(prompt)) {
      m <- prompt[[j]]
      k <- keys[[i]][[j]]
      if (is.null(seen[[k]]) && ctx_replay_is_artifact(m, i == 1L)) next
      if (j < grown$from && !adds && !is.null(left[[k]]) && left[[k]] > 0L) {
        left[[k]] <- left[[k]] - 1L
        next
      }
      # New messages stand together at the end.
      if (j > grown$shared) adds <- TRUE
      m <- m[intersect(c("role", "content", "tool_calls", "tool_call_id", "thinking"),
                       names(m))]
      out[[length(out) + 1L]] <- m
      seen[[k]] <<- (seen[[k]] %||% 0L) + 1L
    }
    out
  })
}

#' Where a prompt goes on from the one before it. From `from` on every message
#' is new: what follows the whole of the prompt before, or the reply to it and
#' what follows that, or the newest message when a compaction dropped the reply.
#' After `shared`, the last message the two share in order,
#' every message is new once one is. `before` holds the keys of the earlier
#' prompts. One that goes on from an older prompt is part of another
#' conversation in the same trace, so nothing is said of it.
#' @noRd
ctx_replay_grown <- function(prompt, key, before, reply) {
  holds <- function(old) length(old) < length(key) && identical(old, key[seq_along(old)])
  last <- before[[length(before)]]
  if (holds(last)) return(list(from = length(last) + 1L, shared = Inf))
  if (any(vapply(before, holds, NA))) return(list(from = Inf, shared = Inf))
  said <- which(vapply(prompt, function(m) identical(m$role, "assistant"), NA))
  from <- if (length(said) && has_visible(reply) &&
              identical(as_chr1(prompt[[max(said)]]$content, ""), reply)) max(said) else Inf
  # Where a compaction dropped the reply too, the newest message still answers it.
  own <- vapply(prompt, ctx_replay_is_artifact, NA)
  if (is.infinite(from) && has_visible(reply) && any(own) && !all(own)) {
    newest <- max(which(!own))
    if (prompt[[newest]]$role %in% c("user", "tool")) from <- newest
  }
  # The longest run of messages both hold in the same order, and of those that
  # are as long the one that ends first.
  most <- integer(length(key))
  for (k in last) most <- cummax(pmax(most, (key == k) * (c(0L, most[-length(most)]) + 1L)))
  list(from = from, shared = if (any(most > 0L)) match(max(most), most) else 0L)
}

#' A recorded run's history under a context strategy
#'
#' `hr_context_replay()` rebuilds, step by step, the history a recorded run
#' grew, and runs a context strategy over it as the agent loop does: at each
#' request the new messages are added to what the strategy kept at the step
#' before, the strategy is applied with [hr_context_apply()], and when it
#' changes the messages, what it keeps is what that request and the later
#' ones grow from. A request sends the kept messages, so a restatement of
#' the constraints stays where the compaction that wrote it put it.
#'
#' Only the run's own requests are history. A trace also holds the requests
#' a run made on the side: a strategy that writes summaries records each
#' request for one under the label `"context.summary"`, a conversation from
#' [hr_conversation()] records its summariser's under `"<label>.summarise"`
#' and those of [hr_ledger_propose()] under `"<label>.ledger_propose"`, and
#' such a prompt (an instruction and the transcript being folded) was never
#' part of what the agent saw. `labels` chooses the requests the history is
#' rebuilt from; by default those are the agent loop's
#' (`"agent.step.<n>"`) when the trace has any, and otherwise every request
#' but the summary and ledger ones. The requests left out are counted in the result's
#' `skipped`. A trace whose requests are all left out is refused.
#'
#' The run's own compaction is undone first: a stubbed tool result is
#' restored from the earlier prompt that held it, and the restatements,
#' summaries and snapshots a strategy wrote are left out. So are the stubs,
#' summaries, restart messages and ledger blocks a conversation wrote into the
#' requests after its first. A summary in the first request replayed is kept,
#' since nothing recorded says it is not the run's task. A message the
#' run's own strategy dropped before any request sent it cannot be restored,
#' so a trace from a run that compacted is rebuilt from what its prompts
#' held. A message with the words of an earlier one is told from it by its
#' place after what the prompt kept of the one before. When what a compaction
#' kept and what the run then added read exactly alike, nothing in the prompt
#' tells them apart, and one of them may be missed.
#'
#' Nothing here calls a model. A strategy whose card says it makes extra
#' calls (one that writes summaries) is refused unless `client` is a mock
#' client ([hr_mock_client()]), which answers in its place.
#'
#' The requests a strategy makes of its own during the replay are costed
#' with the requests it shortens, so that a strategy that buys shorter
#' prompts with extra model calls is compared on equal terms. Each request
#' the strategy records on the trace it is given (the built-in
#' `"clear_then_summary"` records its summary requests) is counted at the
#' step that made it: its prompt's tokens are in `summary_tokens` and in
#' `total_tokens`, and with `prices` it is priced as a request that reads
#' nothing from the cache, its prompt at the input price and its reply at
#' the output price. The reply's length is the mock client's, which is not
#' what a model would write: give `summary_output_tokens` for the tokens to
#' assume for each reply. A strategy that calls a model without recording
#' the request on the trace cannot be counted.
#'
#' These requests count against the session caps of [hr_options()], such as
#' `max_calls`, over the whole replay. When one of them is refused at a cap
#' the replay stops with an error, since a replay that went on would show a
#' strategy that no longer compacts: raise the cap for the replay.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()] whose
#'   requests kept their prompts.
#' @param strategy The name of a registered context strategy.
#' @param budget The tokens a request may carry, as in [hr_context_apply()].
#' @param trigger The share of `budget` past which the strategy acts.
#' @param constraints An [hr_constraints()] object, or `NULL`.
#' @param task Accepted and not used yet. It is kept for strategies that
#'   restate the task.
#' @param plant `NULL`, or a named character vector of strings to look for:
#'   at each step, whether each is in what the request would send.
#' @param prices `NULL`, or prices as [hr_cache_sim()] takes them, to price
#'   the replayed requests under a prefix cache.
#' @param cache_options Named list of [hr_cache_sim()] settings for priced
#'   replay. Choose `ttl_s`, `min_prefix`, `breakpoints` or `tool_tokens`.
#' @param client `NULL`, or a mock client for a strategy that writes
#'   summaries.
#' @param labels `NULL`, or a regular expression: the requests to replay
#'   are those whose label matches it. `".*"` replays every request the
#'   trace recorded; `"."` replays every request that has a label, since a
#'   request recorded with no label, or an empty one, is matched as the
#'   empty string. With `NULL`, the agent loop's own requests (labels
#'   starting `"agent.step."`) when the trace has any, otherwise every
#'   request except the summary and ledger ones: those labelled
#'   `"context.summary"` and those whose label ends `".summarise"` or
#'   `".ledger_propose"`. A request that is history
#'   under such a label is replayed only when `labels` names it.
#' @param ... Passed to [hr_context_apply()], such as `keep` or `recent`.
#' @param summary_output_tokens `NULL` (the default) to count the tokens of
#'   each reply the mock client gave to a request the strategy made, or one
#'   number of 0 or more: the output tokens to assume for each such request.
#'   It comes after `...`, so it must be given by its full name.
#' @return A data frame with one row per request: `step`, `tokens` (the
#'   replayed prompt's tokens), `messages`, `compacted` (whether the strategy
#'   changed the messages at that step), `summary_requests` (the requests
#'   the strategy made of its own at that step), `summary_tokens` (the
#'   tokens of their prompts), `summary_output_tokens` (the tokens of their
#'   replies, see `summary_output_tokens`), and a logical column
#'   `plant_<name>` for each planted string. Its attribute `summary` is a
#'   list with `strategy`, `total_tokens` (the prompts of the replayed
#'   requests and of the strategy's own), `request_tokens` (the replayed
#'   requests alone), `summary_requests`, `summary_tokens`,
#'   `summary_output_tokens`, `compactions`, `skipped` (the recorded
#'   requests left out of the replay, see `labels`), `plants` (a data frame
#'   of each plant's `name`, `first_step` it appeared in the history,
#'   `survived`, whether every request from then on kept it, and `kept`,
#'   the share of those requests that did), `usd` (the cache simulation's
#'   total plus `summary_usd`, `NA` without `prices`) and `summary_usd`
#'   (what the strategy's own requests cost, `NA` without `prices`). With
#'   `prices`, the attribute `cache` holds the [hr_cache_sim()] result for
#'   the replayed requests.
#' @seealso [hr_context_compare()], [hr_context_apply()], [hr_cache_sim()],
#'   `vignette("observe")`, section "Another context strategy, offline"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client("ok")
#' long <- strrep("output line\n", 300)
#' msgs <- list(list(role = "system", content = "You fix bugs."),
#'              list(role = "user", content = "Fix f. The id is KEY-7."))
#' for (i in 1:4) {
#'   invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
#'   id <- paste0("c", i)
#'   msgs <- c(msgs, list(
#'     list(role = "assistant", content = "",
#'          tool_calls = list(list(id = id, name = "view", arguments = "{}"))),
#'     list(role = "tool", tool_call_id = id, content = paste("result", i, long))))
#' }
#' rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 3000, recent = 2,
#'                         plant = c(key = "KEY-7", first = "result 1"))
#' rp[, c("step", "tokens", "compacted", "plant_key", "plant_first")]
#' attr(rp, "summary")$plants
hr_context_replay <- function(trace, strategy, budget, trigger = 0.7, constraints = NULL,
                              task = NULL, plant = NULL, prices = NULL, client = NULL,
                              labels = NULL, ..., cache_options = list(), summary_output_tokens = NULL) {
  plain_args()
  if (length(cache_options) &&
      (!is.list(cache_options) || is.null(names(cache_options)) || anyDuplicated(names(cache_options)) ||
       !all(names(cache_options) %in% c("ttl_s", "min_prefix", "breakpoints", "tool_tokens")) ||
       is.null(prices))) {
    gr_abort("Supply prices and name each cache setting once in cache_options.",
             class = "gr_bad_setting")
  }
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  if (!is.null(plant) && (!is.character(plant) || !length(plant) || is.null(names(plant)) ||
                          any(!nzchar(names(plant))) || anyDuplicated(names(plant)) ||
                          anyNA(plant) || any(!nzchar(plant)))) {
    gr_abort("`plant` must be a named character vector of non-empty strings.",
             class = "gr_bad_setting")
  }
  if (!is.null(client) && !identical(client$api, "mock")) {
    gr_abort("`client` must be a mock client (hr_mock_client()): a replay makes no model calls.",
             class = "gr_bad_setting")
  }
  if (!is.null(summary_output_tokens) &&
      (!is.numeric(summary_output_tokens) || length(summary_output_tokens) != 1L ||
       is.na(summary_output_tokens) || !is.finite(summary_output_tokens) ||
       summary_output_tokens < 0)) {
    gr_abort("`summary_output_tokens` must be NULL or one number of 0 or more.",
             class = "gr_bad_setting")
  }
  card <- card_get("context_strategy", as_chr1(strategy, ""))
  if (is.null(client) && !is.null(card) && isTRUE(card$extra_calls)) {
    gr_abort(sprintf(paste0("Strategy '%s' asks a model for summaries; give a mock client ",
                            "(hr_mock_client()) to replay it offline."), strategy),
             class = "gr_bad_setting")
  }
  # As hr_trace_requests() takes them.
  is_request <- function(s) {
    is.list(s) && is.list(s[["prompt", exact = TRUE]]) && length(s$prompt) &&
      is.null(s[["kind", exact = TRUE]])
  }
  req <- hr_trace_requests(trace)
  if (!nrow(req)) {
    gr_abort("The trace kept no prompts to replay.", class = "gr_bad_setting")
  }
  # Only the run's own requests are its history: a request made on the
  # side (the one that wrote a summary) is not something the agent said.
  pick <- ctx_replay_pick(req$label, labels)
  if (!any(pick)) {
    seen <- paste(utils::head(unique(req$label), 8L), collapse = ", ")
    if (is.null(labels)) {
      # Without `labels` only side requests are left out when the trace
      # has no loop requests, so this trace holds nothing else.
      gr_abort(sprintf(paste0("The trace holds only summary requests or ledger proposals, ",
                              "so there is no history to replay. Its labels: %s. ",
                              "To replay them all the same, name ",
                              "them with `labels`."), seen),
               class = "gr_bad_setting")
    }
    gr_abort(sprintf("`labels` matches no request of the trace. Its labels: %s.", seen),
             class = "gr_bad_setting")
  }
  skipped <- sum(!pick)
  req <- req[pick, , drop = FALSE]
  rownames(req) <- NULL
  replies <- vapply(Filter(is_request, trace$steps), function(s) as_chr1(s[["response", exact = TRUE]], ""), "")
  added <- ctx_replay_new_messages(req$prompt, replies[pick])
  msgs <- list()
  rows <- vector("list", nrow(req))
  prompts <- vector("list", nrow(req))
  # The strategy's own requests are recorded on a private trace of the
  # replay, so they can be counted: a strategy that makes model calls is
  # costed with them. The recorded trace is never written to.
  side <- hr_trace()
  for (r in seq_len(nrow(req))) {
    model <- as_chr1(req$model[r], NA_character_)
    msgs <- c(msgs, added[[r]])
    seen_steps <- length(side$steps)
    packed <- hr_context_apply(strategy, msgs, budget = budget, trigger = trigger,
                               constraints = constraints, client = client,
                               model = if (is.na(model)) NULL else model, trace = side, ...)
    # The private trace is held to the session caps like any other. A
    # request refused at a cap is never recorded, so the strategy would be
    # costed as one that stopped compacting: stop here instead.
    if (isTRUE(side$budget_stop) || length(side$refusals)) {
      gr_abort(sprintf(paste0(
        "The strategy's own requests in this replay reached a session cap (%s) at step %s, ",
        "so later ones were refused and the replay would not show what the strategy does. ",
        "Raise the cap with hr_options() for the replay."),
        as_chr1(side$stop_reason, "budget"), req$step[r]), class = "gr_bad_setting")
    }
    own <- Filter(is_request, side$steps[seq_len(length(side$steps) - seen_steps) + seen_steps])
    own_in <- sum(vapply(own, function(s) {
      as.numeric(context_tokens(s$prompt, if (is.na(model)) NULL else model))
    }, numeric(1)))
    own_out <- if (!is.null(summary_output_tokens)) length(own) * summary_output_tokens else {
      sum(vapply(own, function(s) {
        as.numeric(sum(hr_count_tokens(as_chr1(s[["response", exact = TRUE]], ""),
                                       model = if (is.na(model)) NULL else model)))
      }, numeric(1)))
    }
    # As the agent loop does: the kept history changes only when the
    # strategy changed it, and the request sends the kept history. A
    # restatement of the constraints stays where the last compaction put it.
    if (isTRUE(packed$changed)) msgs <- packed$messages
    sent <- msgs
    prompts[[r]] <- sent
    text <- vapply(sent, function(m) message_count_text(m), character(1))
    row <- data.frame(step = req$step[r],
                      tokens = as.numeric(context_tokens(sent, if (is.na(model)) NULL else model)),
                      messages = length(sent), compacted = isTRUE(packed$changed),
                      summary_requests = length(own), summary_tokens = own_in,
                      summary_output_tokens = own_out)
    for (nm in names(plant)) {
      row[[paste0("plant_", nm)]] <- any(grepl(plant[[nm]], text, fixed = TRUE))
    }
    rows[[r]] <- row
  }
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  # Where each plant first entered the history the run grew.
  full <- list()
  first <- stats::setNames(rep(NA_integer_, length(plant)), names(plant))
  for (r in seq_along(added)) {
    full <- c(full, added[[r]])
    txt <- vapply(full, function(m) message_count_text(m), character(1))
    for (nm in names(plant)) {
      if (is.na(first[[nm]]) && any(grepl(plant[[nm]], txt, fixed = TRUE))) first[[nm]] <- r
    }
  }
  plants <- data.frame(name = names(plant) %||% character(0),
                       first_step = unname(out$step[first]) %||% integer(0),
                       survived = logical(length(plant)), kept = numeric(length(plant)),
                       stringsAsFactors = FALSE)
  for (i in seq_along(plant)) {
    nm <- names(plant)[i]
    if (is.na(first[[nm]])) {
      plants$survived[i] <- NA
      plants$kept[i] <- NA_real_
      next
    }
    since <- out[[paste0("plant_", nm)]][seq.int(first[[nm]], nrow(out))]
    plants$survived[i] <- all(since)
    plants$kept[i] <- mean(since)
  }
  cache <- NULL
  summary_usd <- NA_real_
  if (!is.null(prices)) {
    sim_req <- req
    sim_req$prompt <- prompts
    cache <- do.call(hr_cache_sim, c(list(requests = sim_req, prices = prices), cache_options))
    # The strategy's own requests: nothing read from the cache, the prompt
    # at the input price and the reply at the output price. With no such
    # request the cost is 0 whatever the prices; an unknown price leaves NA.
    p <- attr(cache, "summary")$prices
    summary_usd <- if (!sum(out$summary_requests)) 0 else {
      (sum(out$summary_tokens) * as.numeric(p$input_usd) +
         sum(out$summary_output_tokens) * as.numeric(p$output_usd)) / 1e6
    }
  }
  attr(out, "summary") <- list(strategy = strategy,
                               total_tokens = sum(out$tokens) + sum(out$summary_tokens),
                               request_tokens = sum(out$tokens),
                               summary_requests = sum(out$summary_requests),
                               summary_tokens = sum(out$summary_tokens),
                               summary_output_tokens = sum(out$summary_output_tokens),
                               compactions = sum(out$compacted), skipped = skipped,
                               plants = plants,
                               usd = if (is.null(cache)) NA_real_
                                     else attr(cache, "summary")$total_usd + summary_usd,
                               summary_usd = summary_usd)
  if (!is.null(cache)) attr(out, "cache") <- cache
  out
}

#' Context strategies compared on a recorded run
#'
#' `hr_context_compare()` replays a run under each strategy with
#' [hr_context_replay()] and puts the results side by side.
#'
#' @param trace A trace whose requests kept their prompts.
#' @param strategies The names of registered context strategies.
#' @param ... Passed to [hr_context_replay()]: `budget` and, as needed,
#'   `trigger`, `constraints`, `plant`, `prices`, `client`, `labels` and
#'   `summary_output_tokens`.
#' @return A data frame with one row per strategy: `strategy`,
#'   `total_tokens` (the prompts of every replayed request and of the
#'   requests the strategy made of its own), `compactions`,
#'   `plant_survival` (the share of planted strings that every request
#'   kept once they had appeared, `NA` without plants), `usd` (the cache
#'   simulation's total plus the cost of the strategy's own requests, `NA`
#'   without `prices`), `summary_requests` (the requests the strategy made
#'   of its own) and `summary_tokens` (the tokens of their prompts, counted
#'   in `total_tokens`).
#' @seealso [hr_context_replay()],
#'   `vignette("observe")`, section "Another context strategy, offline"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client("ok")
#' long <- strrep("output line\n", 300)
#' msgs <- list(list(role = "user", content = "Fix f."))
#' for (i in 1:4) {
#'   invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
#'   id <- paste0("c", i)
#'   msgs <- c(msgs, list(
#'     list(role = "assistant", content = "",
#'          tool_calls = list(list(id = id, name = "view", arguments = "{}"))),
#'     list(role = "tool", tool_call_id = id, content = paste("result", i, long))))
#' }
#' hr_context_compare(tr, c("none", "clear_tool_outputs"), budget = 3000,
#'                    plant = c(first = "result 1"))
hr_context_compare <- function(trace, strategies, ...) {
  plain_args()
  if (!is.character(strategies) || !length(strategies) || anyNA(strategies)) {
    gr_abort("`strategies` must name registered context strategies.", class = "gr_bad_setting")
  }
  rows <- lapply(strategies, function(s) {
    rp <- hr_context_replay(trace, s, ...)
    sm <- attr(rp, "summary")
    surv <- sm$plants$survived
    data.frame(strategy = s, total_tokens = sm$total_tokens, compactions = sm$compactions,
               plant_survival = if (length(surv) && any(!is.na(surv))) mean(surv, na.rm = TRUE)
                                else NA_real_,
               usd = sm$usd, summary_requests = sm$summary_requests,
               summary_tokens = sm$summary_tokens, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}
