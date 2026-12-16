# core-context-replay.R: a recorded run's history under another context
# strategy, with no model calls.
#
# A trace keeps the prompt of every request as it was sent, after whatever
# strategy the run used. hr_context_replay() rebuilds the history the run
# grew, step by step, with the run's own compaction undone (stubs restored
# from the earlier prompts that held them, restatements, summaries and
# snapshots left out), and runs another strategy over it as the loop would:
# the messages it keeps are what the next step grows from. Strings planted
# by the caller show what each strategy keeps; hr_context_compare() puts
# several strategies side by side.

#' Whether a message is something a compaction wrote rather than the run.
#' @noRd
ctx_replay_is_artifact <- function(m) {
  txt <- as_chr1(m$content, "")
  startsWith(txt, .hr_constraints_prefix) || startsWith(txt, .hr_summary_prefix) ||
    startsWith(txt, .hr_snapshot_prefix) || startsWith(txt, .hr_cleared_prefix)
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

#' The messages each recorded prompt adds to the run's history, with the
#' run's own compaction undone: a list, one element per request, of the
#' messages new at that request.
#' @noRd
ctx_replay_new_messages <- function(prompts) {
  seen <- list()
  lapply(prompts, function(prompt) {
    left <- seen
    out <- list()
    for (m in prompt) {
      if (ctx_replay_is_artifact(m)) next
      k <- ctx_replay_key(m)
      if (!is.null(left[[k]]) && left[[k]] > 0L) {
        left[[k]] <- left[[k]] - 1L
        next
      }
      m <- m[intersect(c("role", "content", "tool_calls", "tool_call_id"), names(m))]
      out[[length(out) + 1L]] <- m
      seen[[k]] <<- (seen[[k]] %||% 0L) + 1L
    }
    out
  })
}

#' A recorded run's history under a context strategy
#'
#' `hr_context_replay()` rebuilds, step by step, the history a recorded run
#' grew, and runs a context strategy over it as the agent loop does: at each
#' request the new messages are added to what the strategy kept at the step
#' before, the strategy is applied with [hr_context_apply()], and when it
#' changes the messages, what it keeps is what that request and the later
#' ones grow from. A request sends the kept messages, so a restatement of
#' the constraints stays where the compaction that wrote it put it. The run's own compaction is
#' undone first: a stubbed tool result is restored from the earlier prompt
#' that held it, and the restatements, summaries and snapshots a strategy
#' wrote are left out. A message the run's own strategy dropped before any
#' request sent it cannot be restored, so a trace from a run that compacted
#' is rebuilt from what its prompts held.
#'
#' Nothing here calls a model. A strategy whose card says it makes extra
#' calls (one that writes summaries) is refused unless `client` is a mock
#' client ([hr_mock_client()]), which answers in its place.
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
#' @param client `NULL`, or a mock client for a strategy that writes
#'   summaries.
#' @param ... Passed to [hr_context_apply()], such as `keep` or `recent`.
#' @return A data frame with one row per request: `step`, `tokens` (the
#'   replayed prompt's tokens), `messages`, `compacted` (whether the strategy
#'   changed the messages at that step), and a logical column `plant_<name>`
#'   for each planted string. Its attribute `summary` is a list with
#'   `strategy`, `total_tokens`, `compactions`, `plants` (a data frame of
#'   each plant's `name`, `first_step` it appeared in the history,
#'   `survived`, whether every request from then on kept it, and `kept`,
#'   the share of those requests that did) and `usd` (the cache simulation's
#'   total, `NA` without `prices`). With `prices`, the attribute `cache`
#'   holds the [hr_cache_sim()] result.
#' @seealso [hr_context_compare()], [hr_context_apply()], [hr_cache_sim()]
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
                              task = NULL, plant = NULL, prices = NULL, client = NULL, ...) {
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
  card <- card_get("context_strategy", as_chr1(strategy, ""))
  if (is.null(client) && !is.null(card) && isTRUE(card$extra_calls)) {
    gr_abort(sprintf(paste0("Strategy '%s' asks a model for summaries; give a mock client ",
                            "(hr_mock_client()) to replay it offline."), strategy),
             class = "gr_bad_setting")
  }
  req <- hr_trace_requests(trace)
  if (!nrow(req)) {
    gr_abort("The trace kept no prompts to replay.", class = "gr_bad_setting")
  }
  added <- ctx_replay_new_messages(req$prompt)
  msgs <- list()
  rows <- vector("list", nrow(req))
  prompts <- vector("list", nrow(req))
  for (r in seq_len(nrow(req))) {
    model <- as_chr1(req$model[r], NA_character_)
    msgs <- c(msgs, added[[r]])
    packed <- hr_context_apply(strategy, msgs, budget = budget, trigger = trigger,
                               constraints = constraints, client = client,
                               model = if (is.na(model)) NULL else model, ...)
    # As the agent loop does: the kept history changes only when the
    # strategy changed it, and the request sends the kept history. A
    # restatement of the constraints stays where the last compaction put it.
    if (isTRUE(packed$changed)) msgs <- packed$messages
    sent <- msgs
    prompts[[r]] <- sent
    text <- vapply(sent, function(m) message_count_text(m), character(1))
    row <- data.frame(step = req$step[r],
                      tokens = as.numeric(context_tokens(sent, if (is.na(model)) NULL else model)),
                      messages = length(sent), compacted = isTRUE(packed$changed))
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
  if (!is.null(prices)) {
    sim_req <- req
    sim_req$prompt <- prompts
    cache <- hr_cache_sim(sim_req, prices)
  }
  attr(out, "summary") <- list(strategy = strategy, total_tokens = sum(out$tokens),
                               compactions = sum(out$compacted), plants = plants,
                               usd = if (is.null(cache)) NA_real_ else attr(cache, "summary")$total_usd)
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
#'   `trigger`, `constraints`, `plant`, `prices` and `client`.
#' @return A data frame with one row per strategy: `strategy`,
#'   `total_tokens` (over every replayed request), `compactions`,
#'   `plant_survival` (the share of planted strings that every request
#'   kept once they had appeared, `NA` without plants) and `usd` (the cache
#'   simulation's total, `NA` without `prices`).
#' @seealso [hr_context_replay()]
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
               usd = sm$usd, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}
