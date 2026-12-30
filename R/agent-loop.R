# agent-loop.R: how a run proceeds from task to result.
#
# One loop is built in, "react_min": the model is offered the tools; each
# reply either asks for tool calls, which pass the policy, run in the
# sandbox and come back as observations, or asks for none, which means the
# model thinks it is done. Then the test gate runs the task's tests. If they
# fail and repair rounds are left, the failures go back to the model and the
# loop goes on; the best attempt is kept.
#
# Before every step the governor counts it (hr_governor_tick()), so the
# steps, wall clock, calls and dollars caps all stop the loop cleanly, and
# the context strategy cuts old tool output once the conversation passes its
# trigger. Every tool call, policy decision, guard and checkpoint is a typed
# event on the trace (hr_trace_event()), which the report and a resume read.
#
# The loop runs on a state, an environment the lifecycle (agent-run.R) makes
# and checkpoints after every step, so a stopped run can resume where it was.

#' A fresh loop state: the conversation so far and the counters.
#' @noRd
ag_loop_state <- function(messages) {
  st <- new.env(parent = emptyenv())
  st$messages <- messages
  st$step <- 0L
  st$denials <- 0L
  st$continuations <- 0L
  st$round <- 0L
  st$rounds <- list()
  st$best <- NULL
  st$status <- "running"
  st$stop_reason <- NA_character_
  st$final_text <- ""
  st$cut_text <- ""
  st$verdict <- NULL
  st$nudged_empty <- FALSE
  st$asked_again <- FALSE
  st$warned_budget <- FALSE
  st$finish_pending <- FALSE
  st
}

#' The context of a loop: what every step needs. Fields with defaults are
#' filled here; `client`, `sandbox` and `trace` are required.
#' @noRd
ag_loop_ctx <- function(client, sandbox, trace, model = NULL, policy = ag_policy(),
                        profile = "bash_plus_atomic", timeout = 300, observation_cap = 2000L,
                        strategy = "clear_tool_outputs", trigger = 0.7, constraints = NULL,
                        test_argv = NULL, repair_rounds = 3L, keep_best = TRUE,
                        best_by = c("passed", "fails"),
                        repeat_threshold = 3L, max_bad = 3L, continue_truncated = TRUE,
                        max_continuations = 2L, max_output = NULL, spill_dir = NULL,
                        stop_file = NULL, checkpoint = NULL, context_tokens = NULL,
                        near_budget = 0.9, nudge_empty = TRUE, tool_runner = NULL,
                        max_context = Inf, test_filter = FALSE, extra_tools = character(0),
                        summary_model = NULL, search_max_hits = 100L, view_unchanged = FALSE,
                        model_bounds = list(),
                        effort = NULL, thinking = "auto", thinking_history = "keep",
                        on_underspecified = "none",
                        knowledge = character(0), knowledge_max_tokens = 4000L,
                        feedback_tokens = 500L, keep = 0.5, recent = 4L,
                        test_tools = "run_tests", write_tools = c("edit", "create"),
                        gate_recheck = TRUE, keep_steps = 0L, summary_max_output = NULL,
                        summary_effort = NULL, prompts = ag_prompt_set(), omit_tools = character(0)) {
  tools <- ag_tool_defs(profile, test_filter = test_filter, extra = extra_tools, omit = omit_tools)
  best_by <- match.arg(best_by)
  # Refused here, not at the first step of the run. A keep share above the
  # trigger is used as the trigger (see the loop).
  if (!is.numeric(keep) || length(keep) != 1L || is.na(keep) || keep <= 0 || keep > 1) {
    ag_abort("`keep` must be one number above 0 and at most 1.", "gr_bad_setting")
  }
  if (!is.numeric(recent) || length(recent) != 1L || is.na(recent) || recent < 0 ||
      recent != round(recent)) {
    ag_abort("`recent` must be one whole number of 0 or more.", "gr_bad_setting")
  }
  if (!is.numeric(feedback_tokens) || length(feedback_tokens) != 1L || is.na(feedback_tokens) ||
      feedback_tokens < 25) {
    ag_abort("`feedback_tokens` must be one number of 25 or more.", "gr_bad_setting")
  }
  # Settings a model may change during the run, offered only when a person
  # gave bounds for them (params.model_may_set). Their live values are kept
  # apart, so the loop reads what the model last set.
  live <- new.env(parent = emptyenv())
  live[["context.trigger_fraction"]] <- trigger
  if (length(model_bounds)) tools <- c(tools, list(ag_set_parameter_tool(model_bounds)))
  if (length(knowledge)) tools <- c(tools, ag_knowledge_tools())
  # The model the run's sizes are read for: the run's own, else the client's.
  # hr_model_info(NULL) would read the session's default model instead.
  info_model <- model %ag||% ag_client_model(client)
  if (is.null(context_tokens)) {
    # What the conversation is planned for: the window less the reply, no
    # more than the measured effective window, and no more than the run's
    # own cap. A 1M-token window alone never reached its trigger, and every
    # step resent the whole conversation.
    info <- suppressWarnings(hr_model_info(info_model))
    if (!is.null(max_output)) max_output <- as.integer(min(max_output, info$max_output))
    room <- info$context_window - (max_output %ag||% info$max_output)
    eff <- suppressWarnings(as.numeric(info$effective_window))
    if (length(eff) == 1L && !is.na(eff)) room <- min(room, eff)
    if (is.numeric(max_context) && length(max_context) == 1L && !is.na(max_context)) {
      room <- min(room, max_context)
    }
    # 4000 is also the least context.max_tokens takes.
    context_tokens <- as.integer(max(4000, room))
  }
  offered <- vapply(tools, function(t) t$name, "")
  if (identical(strategy, "state_snapshot") && !any(c(test_tools, write_tools) %in% offered)) {
    # The strategy tells a file change by an edit tool's `path` and a test
    # run by the test tool. With neither offered (the bash_only catalog) it
    # writes no state message, and says so instead of looking like a result.
    why <- paste("no tool offered is a test or write tool, so no state message is written;",
                 "only repeated calls and the oldest outputs are cleared")
    hr_trace_event(trace, "guard", guard = "context_strategy", outcome = "reduced",
                   strategy = strategy, reason = why)
    warning(sprintf("Context strategy 'state_snapshot' with tool catalog '%s': %s.", profile, why),
            call. = FALSE)
  }
  list(client = client, sandbox = sandbox, root = sandbox$root, trace = trace, model = model,
       info_model = info_model, summary_model = summary_model, policy = policy,
       tools = tools, tool_names = offered, timeout = timeout,
       observation_cap = observation_cap, strategy = strategy, trigger = trigger,
       keep = as.numeric(keep), recent = as.integer(recent), keep_steps = as.integer(keep_steps),
       summary_max_output = summary_max_output, prompts = prompts,
       summary_effort = if (identical(summary_effort, "provider_default")) NULL else summary_effort,
       test_tools = as.character(test_tools), write_tools = as.character(write_tools),
       feedback_tokens = as.numeric(feedback_tokens), gate_recheck = !isFALSE(gate_recheck),
       constraints = constraints, test_argv = test_argv, repair_rounds = as.integer(repair_rounds),
       keep_best = keep_best, best_by = best_by, guards = ag_guards(max_bad, repeat_threshold),
       continue_truncated = continue_truncated, max_continuations = as.integer(max_continuations),
       max_output = max_output, spill_dir = spill_dir, stop_file = stop_file,
       checkpoint = checkpoint, context_tokens = as.integer(context_tokens),
       near_budget = near_budget, nudge_empty = nudge_empty,
       search_max_hits = as.integer(search_max_hits), view_unchanged = isTRUE(view_unchanged),
       model_bounds = model_bounds, live = live,
       effort = if (identical(effort, "provider_default")) NULL else effort,
       thinking = thinking, thinking_history = thinking_history,
       on_underspecified = on_underspecified,
       knowledge = knowledge, knowledge_max_tokens = as.integer(knowledge_max_tokens),
       tool_runner = tool_runner %ag||% ag_tool_run)
}

#' Whether the run has used `fraction` of any cap it has: steps, dollars,
#' calls, tokens or wall-clock time. The near-budget valve opens then, once.
#'
#' `prior` is what earlier segments of a resumed run used (`step`,
#' `spent_usd`, `calls`, `tokens`, `elapsed_s`). The trace of a resumed run
#' counts from zero and its governor holds only what was left, so both get
#' the earlier use added back: the fraction is of the run's caps, not of the
#' remainder.
#' @noRd
ag_loop_near_budget <- function(tr, fraction, prior = NULL) {
  g <- tr$governor
  if (is.null(g)) return(FALSE)
  before <- function(k) {
    v <- if (is.list(prior)) prior[[k]]
    if (is.numeric(v) && length(v) == 1L && is.finite(v) && v > 0) v else 0
  }
  near <- function(used, cap, k) {
    !is.null(cap) && is.finite(cap) && cap > 0 && !is.null(used) &&
      used + before(k) >= fraction * (cap + before(k))
  }
  secs <- if (inherits(tr$started, "POSIXct")) {
    as.numeric(difftime(Sys.time(), tr$started, units = "secs"))
  }
  # Dollars as the governor counts them: replayed calls included.
  spent <- (tr$spent_usd %ag||% 0) + (tr$replayed_usd %ag||% 0)
  near(tr$loop_steps, g$max_steps, "step") || near(spent, g$max_cost_usd, "spent_usd") ||
    near((tr$calls %ag||% 0L), g$max_calls, "calls") ||
    near(ag_tokens_used(tr), g$max_tokens_total, "tokens") ||
    near(secs, g$max_wall_clock_s, "elapsed_s")
}

#' The model a client calls when a request names none: its `model` field,
#' or NULL when it has none.
#' @noRd
ag_client_model <- function(client) {
  m <- if (is.list(client)) client[["model", exact = TRUE]]
  if (is.character(m) && length(m) == 1L && !is.na(m) && nzchar(m)) m else NULL
}

#' The body field that asks for thinking, for a Messages API client: none
#' for "auto", adaptive thinking for "on", and for "off" the way the model's
#' registry entry says it turns thinking off (`thinking_off`): "disabled" or
#' not known sends type "disabled", "between_tools" sends that type, and
#' "none" (a model that cannot turn it off) stops the run before the request
#' is sent, since the provider would refuse it. Other APIs take no such
#' field, and get none.
#' @noRd
ag_thinking_body <- function(thinking, client, model = NULL) {
  if (is.null(thinking) || identical(thinking, "auto")) return(list())
  # A replay client asks for what the recorded run asked for.
  api <- client[["api", exact = TRUE]]
  if (identical(api, "replay")) {
    api <- client[["recorded_api", exact = TRUE]]
    by_model <- client[["recorded_apis", exact = TRUE]]
    if (!api %in% "messages" && !is.null(model) && model %in% names(by_model)) {
      api <- by_model[[model]]
    }
  }
  if (!identical(api, "messages")) return(list())
  if (identical(thinking, "on")) return(list(thinking = list(type = "adaptive")))
  info <- tryCatch(suppressWarnings(hr_model_info(model %ag||% "")), error = function(e) NULL)
  off <- as.character(info$thinking_off %ag||% NA_character_)[1]
  if (identical(off, "none")) {
    ag_abort(sprintf(paste0("Model '%s' cannot turn thinking off, so model.thinking = \"off\" ",
                            "would be refused. Use \"auto\" and a lower model.effort instead."),
                     model), class = c("ag_thinking_unsupported", "ag_error"))
  }
  list(thinking = list(type = if (identical(off, "between_tools")) "between_tools" else "disabled"))
}

#' Give each message without a source tag one: the model's replies are
#' "model", a tool result is "tool:<name>" from the call it answers, and
#' anything else the harness wrote is "harness".
#' @noRd
ag_tag_sources <- function(messages) {
  names_by_id <- character(0)
  for (i in seq_along(messages)) {
    m <- messages[[i]]
    if (identical(m$role, "assistant") && length(m$tool_calls)) {
      for (cl in m$tool_calls) names_by_id[as.character(cl$id)] <- as.character(cl$name)
    }
    if (!is.null(m$source)) next
    messages[[i]]$source <- switch(m$role %ag||% "user",
      assistant = "model",
      tool = {
        nm <- names_by_id[as.character(m$tool_call_id %ag||% "")]
        if (length(nm) && !is.na(nm)) paste0("tool:", nm) else "tool"
      },
      "harness")
  }
  messages
}

#' The list under a heading line of a reply, such as "Assumptions:": the
#' items that follow it, one per line starting with "-", "*" or a number,
#' without their markers. Empty when the reply has no such heading.
#'
#' The heading is the whole line. It may be in the singular, and have a number or
#' "Open" before it and a count in brackets after it. Text after its colon is the
#' first item, for "Questions" only when it asks something. An item whose first
#' line says there is none is left out, with the lines it goes on over.
#'
#' An item goes on over the indented lines below it. The list goes on after a
#' blank line when an indented line or an item of the same kind follows. Under a
#' heading with a number, "4. Summary" after a blank line may be the next heading:
#' it is an item only when its number goes on from the item before it and it ends
#' as a sentence does.
#' @noRd
ag_reply_section <- function(text, heading) {
  if (is.null(text) || !nzchar(paste(text, collapse = ""))) return(character(0))
  lines <- strsplit(paste(text, collapse = "\n"), "\n", fixed = TRUE)[[1]]
  form <- paste0("^\\s*[#*_]*\\s*(?:[0-9]+[.)]\\s*)?[*_]*(?:open\\s+)?%s?\\s*(?:\\([0-9]+\\))?",
                 "\\s*[*_]*\\s*(?::\\s*[*_]*\\s*(.*?))?\\s*$")
  head <- sprintf(form, heading)
  any_head <- sprintf(form, "(?:question|assumption)s")
  none <- "^\\W*(none|nothing|n/a|no( (open|further|other|more))? (questions?|assumptions?))\\W*$"
  kind <- function(l) gsub("[0-9]+", "1", sub("^\\s*([-*+]|[0-9]+[.)]).*$", "\\1", l, perl = TRUE))
  is_none <- function(x) grepl(none, x, ignore.case = TRUE, perl = TRUE)
  number <- function(l) suppressWarnings(as.numeric(sub("^\\W*([0-9]+)[.)].*$", "\\1", l, perl = TRUE)))
  found <- regmatches(lines, regexec(head, lines, ignore.case = TRUE, perl = TRUE))
  for (i in which(lengths(found) > 0L)) {
    first <- found[[i]][2]
    # Words that lead to the list below are not an item.
    if (grepl(":\\s*$", first) || (identical(heading, "Questions") && !grepl("?", first, fixed = TRUE))) {
      first <- ""
    }
    out <- first[nzchar(first)]
    listed <- ""
    blank <- FALSE
    section <- number(lines[i])
    last <- 0
    for (l in lines[-seq_len(i)]) {
      if (!nzchar(trimws(l))) {
        blank <- TRUE
        next
      }
      m <- regmatches(l, regexec("^\\s*(?:[-*+]|[0-9]+[.)])\\s+(.*\\S)\\s*$", l, perl = TRUE))[[1]]
      indented <- grepl("^\\s", l)
      if (nzchar(listed) && blank) {
        # Another list, the next heading, or what follows a list that says there is none.
        if (!indented && (!length(m) || kind(l) != listed)) break
        if (grepl(any_head, l, ignore.case = TRUE, perl = TRUE)) break
        if (all(is_none(out))) break
      }
      here <- if (length(m) && !indented) number(l) else NA
      if (blank && isTRUE(here > section) &&
          (here != last + 1 || !grepl("[?]|[.!]\\W*$", m[2], perl = TRUE))) break
      if (!is.na(here)) last <- here
      blank <- FALSE
      if (length(m)) {
        if (!nzchar(listed)) listed <- kind(l)
        out <- c(out, m[2])
      } else if (nzchar(listed) && indented) {
        if (!is_none(out[length(out)])) out[length(out)] <- paste(out[length(out)], trimws(l))
      } else {
        break
      }
    }
    out <- out[!is_none(out)]
    if (length(out)) return(out)
  }
  character(0)
}

#' Tokens a trace has used, as the governor counts them against its token
#' cap: prompts, replies and text sent to be embedded.
#' @noRd
ag_tokens_used <- function(tr) {
  (tr$tokens_in %ag||% 0) + (tr$tokens_out %ag||% 0) + (tr$embed_tokens %ag||% 0)
}

#' How many of the newest messages a compaction leaves alone: `recent`, or
#' as many as the last `steps` replies and what followed them take.
#' @noRd
ag_recent <- function(messages, recent, steps) {
  if (steps < 1L) return(recent)
  at <- which(vapply(messages, function(m) identical(m$role, "assistant"), logical(1)))
  if (!length(at)) return(recent)
  max(recent, length(messages) - at[max(1L, length(at) - steps + 1L)] + 1L)
}

#' The "react_min" loop. Runs until a terminal status and returns `state`,
#' whose `status` is one of "passed" (the tests pass), "failed" (repair
#' rounds spent, the best attempt kept), "submitted" (the model finished and
#' there are no tests), "budget" (a cap stopped it; `stop_reason` names it),
#' "guard" (bad or repeated calls), "denied" (too many policy denials),
#' "stopped" (the STOP file) or "error" (the model call failed).
#'
#' A state restored with `finish_pending` holds a final reply whose test gate
#' never gave a result. The gate runs first then, with no request: the reply
#' stands, and a conversation that ends with the assistant is one that
#' providers refuse.
#' @noRd
ag_loop_react_min <- function(state, ctx) {
  tr <- ctx$trace
  stop_with <- function(status, reason) {
    state$status <- status
    state$stop_reason <- reason
    state
  }
  while (identical(state$status, "running")) {
    if (!is.null(ctx$stop_file) && file.exists(ctx$stop_file)) {
      hr_trace_event(tr, "cap", limit = "stop_file", value = ctx$stop_file)
      return(stop_with("stopped", "stop_file"))
    }
    # The same request, made of the watch the run is under (hr_watch()).
    if (hr_stop_requested()) {
      hr_trace_event(tr, "cap", limit = "stopped", value = state$step)
      return(stop_with("stopped", "stop_requested"))
    }
    if (isTRUE(state$finish_pending)) {
      hr_trace_event(tr, "guard", guard = "pending_gate", outcome = "run",
                     reason = "the run stopped before the test gate gave a result")
      ag_loop_finish(state, ctx)
      state$finish_pending <- FALSE
      state$cut_text <- ""
      # What a resume could not put back is said once the model is asked again.
      if (identical(state$status, "running") && !is.null(state$resume_note)) {
        state$messages <- c(state$messages, list(state$resume_note))
      }
      state$resume_note <- NULL
      ag_loop_checkpoint(state, ctx)
      next
    }
    refused <- hr_governor_tick(tr, "agent step")
    if (!is.null(refused)) {
      limit <- tr$stop_reason %ag||% "budget"
      if (isTRUE(state$asked_again)) {
        ag_loop_unasked(state, ctx, limit)
        next
      }
      hr_trace_event(tr, "cap", limit = limit, value = state$step)
      return(stop_with("budget", limit))
    }
    state$step <- state$step + 1L
    state$messages <- ag_tag_sources(state$messages)
    # A trigger below the keep share takes the keep share down with it: a
    # compaction never aims above the point that starts it.
    trigger <- ag_live(ctx, "context.trigger_fraction", ctx$trigger)
    packed <- hr_context_apply(ctx$strategy, state$messages, budget = ctx$context_tokens,
                               trigger = trigger, keep = min(ctx$keep %ag||% 0.5, trigger),
                               recent = ag_recent(state$messages, ctx$recent %ag||% 4L,
                                                  ctx$keep_steps %ag||% 0L),
                               constraints = ctx$constraints,
                               model = ctx$model, trace = tr, client = ctx$client,
                               summary_model = ctx$summary_model %ag||% ctx$model,
                               summary_max_output = ctx$summary_max_output,
                               summary_effort = ctx$summary_effort,
                               summary_prompt = ctx$prompts$summary,
                               test_tools = ctx$test_tools %ag||% "run_tests",
                               write_tools = ctx$write_tools %ag||% c("edit", "create"))
    if (isTRUE(packed$changed)) state$messages <- packed$messages
    closing <- FALSE
    # The steps of earlier segments: the state counts the whole run, the
    # trace this segment.
    prior <- c(ctx$prior, list(step = max(0L, state$step - (tr$loop_steps %ag||% state$step))))
    if (!state$warned_budget && ag_loop_near_budget(tr, ctx$near_budget, prior)) {
      # The valve: tell the model once to wrap up, and let this request use
      # the governor's reserve, so the run ends with its work said.
      state$warned_budget <- TRUE
      closing <- TRUE
      hr_trace_event(tr, "guard", guard = "near_budget", outcome = "warned")
      state$messages <- c(state$messages, list(list(role = "user", content = ctx$prompts$near_budget)))
    }
    res <- do.call(hr_call, c(list(ctx$client, state$messages, model = ctx$model,
                                   max_output = state$max_output %ag||% ctx$max_output,
                                   trace = tr, label = sprintf("agent.step.%d", state$step),
                                   tools = ctx$tools, closing = closing, effort = ctx$effort),
                              ag_thinking_body(ctx$thinking, ctx$client,
                                               ctx$info_model %ag||% ctx$model)))
    if (!isTRUE(res$ok)) {
      # What refused this request or its retry. The trace's own mark also stays
      # after a refusal the run went on from, such as that of a summary.
      if (isTRUE(res$refused) || !is.null(res$retry_refused)) {
        limit <- (if (isTRUE(res$refused)) res$refusal$limit else res$retry_refused) %ag||% "budget"
        if (isTRUE(state$asked_again) && !identical(limit, "stopped")) {
          ag_loop_unasked(state, ctx, limit)
          next
        }
        hr_trace_event(tr, "cap", limit = limit, value = state$step)
        # Asked to stop after the check above and before the request went out.
        if (identical(limit, "stopped")) return(stop_with("stopped", "stop_requested"))
        return(stop_with("budget", limit))
      }
      if (identical(res$finish_reason, "length") && !isTRUE(ctx$continue_truncated)) {
        hr_trace_event(tr, "guard", guard = "truncated", outcome = "stopped",
                       reason = "guards.continue_truncated is FALSE")
      }
      if (identical(res$finish_reason, "length") && isTRUE(ctx$continue_truncated) &&
          state$continuations < ctx$max_continuations) {
        # Cut off before anything could be kept: often a tool call too large
        # for the output cap (a whole file in one `create`). Ask again with
        # a larger cap while the model allows one, then ask for smaller steps.
        state$continuations <- state$continuations + 1L
        limit <- tryCatch(hr_model_info(ctx$info_model %ag||% ctx$model)$max_output,
                          error = function(e) NULL)
        cur <- state$max_output %ag||% ctx$max_output %ag||% limit
        bigger <- if (is.numeric(cur) && is.numeric(limit)) as.integer(min(cur * 2, limit)) else NULL
        if (!is.null(bigger) && bigger > cur) {
          state$max_output <- bigger
          hr_trace_event(tr, "guard", guard = "truncated", outcome = "retried_larger",
                         max_output = bigger)
        } else {
          hr_trace_event(tr, "guard", guard = "truncated", outcome = "split")
          state$messages <- c(state$messages, list(list(role = "user", content = ctx$prompts$cut_off)))
        }
        ag_loop_checkpoint(state, ctx)
        next
      }
      if (identical(res$status, 400L) && grepl("bound to a different conversation",
                                               res$error %ag||% "", fixed = TRUE)) {
        # Something before a thinking block changed since the model wrote it.
        # Without its earlier thinking the run can go on; with none left to
        # drop, the error stands.
        had <- vapply(state$messages, function(m) !is.null(m[["thinking", exact = TRUE]]), NA)
        if (any(had)) {
          for (i in which(had)) state$messages[[i]]$thinking <- NULL
          hr_trace_event(tr, "guard", guard = "thinking_rejected", outcome = "dropped",
                         messages = sum(had))
          ag_loop_checkpoint(state, ctx)
          next
        }
      }
      state$error_kind <- "api"
      # What loop.auto_resume may resume after: a failure the provider's
      # status says is worth asking again, not a refused key or request.
      if (isTRUE(res$retryable)) state$transient <- "api"
      return(stop_with("error", paste("The model call failed:", res$error %ag||% res$status)))
    }
    calls <- res$tool_calls
    # A reply that is cut off is not yet an answer to the request to go on.
    if (length(calls) || !identical(res$finish_reason, "length")) state$asked_again <- FALSE
    msg <- list(role = "assistant", content = res$text %ag||% "")
    if (length(calls)) msg$tool_calls <- calls
    if (!identical(ctx$thinking_history, "drop")) msg$thinking <- res[["thinking", exact = TRUE]]
    state$messages <- c(state$messages, list(msg))
    if (!length(calls)) {
      cut <- identical(res$finish_reason, "length")
      if (cut && ctx$continue_truncated && state$continuations < ctx$max_continuations) {
        state$continuations <- state$continuations + 1L
        state$cut_text <- paste0(state$cut_text, res$text)
        hr_trace_event(tr, "guard", guard = "truncated", outcome = "continued")
        state$messages <- c(state$messages, list(list(role = "user", content = ctx$prompts$continue)))
        ag_loop_checkpoint(state, ctx)
        next
      }
      state$continuations <- 0L
      # A reply that was cut off and continued is one reply. Its earlier parts are
      # kept until the gate is done, for a resume that has to run it.
      state$final_text <- paste0(state$cut_text, res$text)
      ag_loop_save_reply(state, ctx)
      ag_loop_finish(state, ctx)
      state$cut_text <- ""
      if (identical(state$stop_reason, "questions")) return(state)
      ag_loop_checkpoint(state, ctx)
      next
    }
    state$continuations <- 0L
    state$cut_text <- ""
    ag_loop_save_reply(state, ctx)
    nudge <- FALSE
    for (call in calls) {
      decision <- ag_policy_check(ctx$policy, call, ctx)
      do.call(hr_trace_event, c(
        list(tr, "policy", action = call$name, decision = decision$decision,
             rule = decision$rule, call_id = call$id),
        # Who answered, for a call that was asked about.
        if (!is.null(decision$decided_by)) {
          c(list(decided_by = decision$decided_by, reason = decision$reason),
            if (!is.null(decision$rule_id)) list(rule_id = decision$rule_id))
        }))
      started <- Sys.time()
      if (identical(decision$decision, "allow")) {
        hr_progress(paste("tool", call$name), event = "start")
        obs <- ctx$tool_runner(call, ctx)
        undone <- ag_loop_protect(ctx, call)
        if (NROW(undone) && !identical(call$name, "run_tests") &&
            !ag_test_byproducts(undone, call)) {
          # A write the command scanner could not see (R or Python code, a
          # script, a patch file) is caught here, put back and counted.
          state$denials <- state$denials + 1L
          obs <- ag_observation(paste0(obs$text, "\n\nThe call changed protected paths, which ",
                                       "were put back as they were: ",
                                       paste(ag_shown_names(undone$path), collapse = ", "), ". A run may not ",
                                       "change its tests or how it is graded."), FALSE, "denied")
        } else if (NROW(undone)) {
          # What a test run leaves behind (snapshots, plots) is put back
          # without counting against the run.
          obs$text <- paste0(obs$text, "\n\nFiles the test run wrote under protected paths ",
                             "were put back as they were: ", paste(ag_shown_names(undone$path), collapse = ", "),
                             ".")
        }
      } else {
        state$denials <- state$denials + 1L
        obs <- ag_observation(sprintf("Denied by the policy (rule %s): %s", decision$rule,
                                      decision$reason), FALSE, "denied")
      }
      hr_trace_event(tr, "tool", name = call$name, call_id = call$id,
                     status = if (obs$ok) "ok" else obs$kind, observation = obs$text,
                     seconds = round(as.numeric(difftime(Sys.time(), started, units = "secs")), 3))
      state$messages <- c(state$messages, list(list(role = "tool", tool_call_id = call$id,
                                                    content = obs$text,
                                                    source = paste0("tool:", call$name))))
      guard <- ag_guard_count(ctx$guards, call, obs)
      if (identical(guard, "nudge_repeat")) {
        hr_trace_event(tr, "guard", guard = "repeat", outcome = "nudged")
        nudge <- TRUE
      } else if (!is.null(guard)) {
        hr_trace_event(tr, "guard", guard = guard, outcome = "stopped")
        ag_loop_checkpoint(state, ctx)
        return(stop_with("guard", guard))
      }
    }
    if (state$denials >= ctx$policy$max_denials) {
      hr_trace_event(tr, "guard", guard = "denials", outcome = "stopped")
      ag_loop_checkpoint(state, ctx)
      return(stop_with("denied", "max_denials"))
    }
    if (nudge) {
      state$messages <- c(state$messages, list(list(role = "user", content = sprintf(
        ctx$prompts$repeated, ctx$guards$max_repeat %ag||% 3L))))
    }
    ag_loop_checkpoint(state, ctx)
  }
  state
}

#' Go on to the test gate when a limit refused the request that would have asked
#' the model once more (`state$asked_again`). The run began from finished work
#' and the model had said it is done, so that work is judged as it is: a
#' reminder that could not be sent must not end the run as out of budget.
#' @noRd
ag_loop_unasked <- function(state, ctx, limit) {
  hr_trace_event(ctx$trace, "guard", guard = "empty_patch", outcome = "not_sent",
                 reason = sprintf("the limit on %s left no request to ask with", limit))
  state$asked_again <- FALSE
  state$cut_text <- ""
  ag_loop_protect(ctx, list(id = NA_character_, name = "finish"))
  ag_loop_gate(state, ctx)
  ag_loop_checkpoint(state, ctx)
  invisible(state)
}

#' What follows the model's final reply, `state$final_text`: the run stops
#' when it asked questions and may, the model is asked once more when it
#' changed nothing, and otherwise the test gate runs. The gate also runs when a
#' limit refuses that request and the run began from a patch.
#' @noRd
ag_loop_finish <- function(state, ctx) {
  asked <- if (identical(ctx$on_underspecified, "stop_with_questions")) {
    ag_reply_section(state$final_text, "Questions")
  }
  if (length(asked)) {
    hr_trace_event(ctx$trace, "guard", guard = "questions", outcome = "stopped",
                   reason = "the model asked questions instead of guessing",
                   questions = as.list(asked))
    state$status <- "submitted"
    state$stop_reason <- "questions"
    return(invisible(state))
  }
  # Work the run was given to start from is in the diff, and is no change of its own.
  began <- ctx$sandbox$start_diff %ag||% ""
  if (isTRUE(ctx$nudge_empty) && !state$nudged_empty && identical(ctx$sandbox$diff(), began)) {
    # Finishing with no change is most often a model that gave up early.
    state$nudged_empty <- TRUE
    # With work to fall back on, a refusal of this request is not the end (ag_loop_unasked()).
    state$asked_again <- nzchar(began)
    hr_trace_event(ctx$trace, "guard", guard = "empty_patch", outcome = "nudged")
    state$messages <- c(state$messages,
                        list(list(role = "user", content = ctx$prompts$empty_patch)))
    return(invisible(state))
  }
  ag_loop_protect(ctx, list(id = NA_character_, name = "finish"))
  ag_loop_gate(state, ctx)
}

#' The test gate, run when the model finishes. Without a test command the
#' run is "submitted". Otherwise the tests run in the sandbox: a pass ends
#' the run "passed"; a failure with repair rounds left sends the failures
#' back and the loop goes on; with none left the run ends "failed", and the
#' best attempt is put back when `keep_best` is on. Which attempt is best is
#' ag_attempt_better()'s to say, under `ctx$best_by`.
#' @noRd
ag_loop_gate <- function(state, ctx) {
  if (is.null(ctx$test_argv)) {
    state$status <- "submitted"
    state$stop_reason <- "finished"
    return(invisible(state))
  }
  sb <- ctx$sandbox
  if (length(ctx$hidden)) return(ag_loop_gate_hidden(state, ctx))
  run <- ag_gate_tests(ctx, state = state)
  if (isTRUE(run$res$oom)) return(ag_loop_oom(state, ctx, run$verdict))
  verdict <- run$verdict
  # For a run whose maker reads the result (ag_merged_run()): what a model
  # would be shown of the visible tests.
  if (isTRUE(ctx$keep_output)) {
    state$output <- hr_command_digest(run$res, max_chars = ag_feedback_chars(ctx))
  }
  fails <- ag_gate_fails(verdict, run$res)
  decision <- if (!identical(verdict$status, "passed")) ag_repair_decision(state, ctx, run)
  state <- ag_gate_record(state, ctx, verdict, fails, verdict$detail, run$res)
  if (!is.null(decision)) state$rounds[[state$round]]$progress <- decision
  attempt <- ag_gate_attempt(state$round, run, sb$diff(), state$step)
  if (is.null(state$best) || ag_attempt_better(attempt, state$best, ctx$best_by)) {
    state$best <- attempt
  }
  if (identical(verdict$status, "passed")) {
    state$status <- "passed"
    state$stop_reason <- "tests_pass"
    return(invisible(state))
  }
  early <- identical(decision$applied, "stop")
  if (early || state$round > ctx$repair_rounds) {
    if (isTRUE(ctx$keep_best) && !identical(state$best$round, state$round)) {
      sb$reset(state$best$diff)
      hr_trace_event(ctx$trace, "checkpoint", ref = sprintf("best attempt, round %d",
                                                            state$best$round))
      ag_log_repair(ctx$trace, state$best$round, "kept_best")
      state$verdict <- state$best$verdict
    }
    state$status <- "failed"
    state$stop_reason <- if (early) "repair_unchanged" else "repair_rounds"
    return(invisible(state))
  }
  ag_gate_ask_repair(state, ctx, state$round, run)
}

#' The gate of a task with hidden tests. Their output never reaches the
#' model: while repair rounds remain, the visible tests run, and their
#' failures go back for repair as usual; once the visible tests pass (or
#' there are none, or the rounds are spent), the hidden tests run once and
#' decide the run, with nothing sent back. With `keep_best` on, they judge
#' the attempt the task's own visible tests rank best, which need not be the
#' last one.
#' @noRd
ag_loop_gate_hidden <- function(state, ctx) {
  vis <- ag_gate_tests(ctx, state = state)
  if (isTRUE(vis$res$oom)) return(ag_loop_oom(state, ctx, vis$verdict))
  repairs <- sum(vapply(state$rounds, function(r) startsWith(r$detail %ag||% "", "visible"),
                        logical(1)))
  # Anything short of a pass goes back for repair (a change that breaks the
  # package ends in "error", not "failed"), unless there are no visible
  # tests to run or they ran past the time limit: no repair changes that.
  no_tests <- any(grepl("No test files found", c(vis$res$stdout, vis$res$stderr), fixed = TRUE))
  stuck <- no_tests || identical(vis$res$status, "timeout")
  if (!no_tests) ag_gate_note_attempt(state, ctx, vis)
  decision <- NULL
  if (!identical(vis$verdict$status, "passed") && !stuck && repairs < ctx$repair_rounds) {
    decision <- ag_repair_decision(state, ctx, vis)
    if (!identical(decision$applied, "stop")) {
      state <- ag_gate_record(state, ctx, vis$verdict, ag_gate_fails(vis$verdict, vis$res),
                              paste0("visible tests: ", vis$verdict$detail), vis$res)
      if (!is.null(decision)) state$rounds[[state$round]]$progress <- decision
      return(ag_gate_ask_repair(state, ctx, repairs + 1L, vis))
    }
  }
  # The visible run that sends the run on to the hidden tests is recorded
  # with the round the hidden run decides, so a reader can tell a hidden
  # failure after a visible pass from one after visible failures. A run with
  # no visible tests, or one that timed out, has nothing to record.
  if (!stuck) {
    ag_log_repair(ctx$trace, state$round + 1L,
                  if (identical(vis$verdict$status, "passed")) "passed" else "failed",
                  res = vis$res, verifier = vis$verdict[["verifier"]])
  }
  # The best attempt by the visible tests is the one the hidden tests judge.
  # It is chosen before they run, so nothing of theirs reaches the choice.
  if (isTRUE(ctx$keep_best) && !is.null(state$best) &&
      !identical(state$best$round, state$round + 1L)) {
    ctx$sandbox$reset(state$best$diff)
    hr_trace_event(ctx$trace, "checkpoint", ref = sprintf("best attempt, round %d",
                                                          state$best$round))
    ag_log_repair(ctx$trace, state$best$round, "kept_best")
  }
  run <- ag_gate_tests(ctx, hidden = TRUE, state = state)
  if (isTRUE(run$res$oom)) return(ag_loop_oom(state, ctx, run$verdict))
  state <- ag_gate_record(state, ctx, run$verdict, ag_gate_fails(run$verdict, run$res),
                          paste0("hidden tests: ", run$verdict$detail), run$res, hidden = TRUE)
  if (!is.null(decision)) state$rounds[[state$round]]$visible_progress <- decision
  if (identical(run$verdict$status, "passed")) {
    state$status <- "passed"
    state$stop_reason <- "tests_pass"
  } else {
    state$status <- "failed"
    state$stop_reason <- "hidden_tests"
  }
  invisible(state)
}

#' Keep this attempt of a task with hidden tests as the best so far, when it
#' is. `vis` is its visible run. Attempts are ranked on the visible tests the
#' task came with: when the model has added test files of its own, those
#' tests run again without them, since a run must not pick its own winner. An
#' attempt with none of the task's tests to run is not ranked.
#' @noRd
ag_gate_note_attempt <- function(state, ctx, vis) {
  if (!isTRUE(ctx$keep_best)) return(invisible(state))
  if (length(ag_own_tests(ctx))) {
    vis <- ag_gate_tests(ctx, own_tests = FALSE)
    if (any(grepl("No test files found", c(vis$res$stdout, vis$res$stderr), fixed = TRUE))) {
      return(invisible(state))
    }
  }
  attempt <- ag_gate_attempt(state$round + 1L, vis, ctx$sandbox$diff(), state$step)
  if (is.null(state$best) || ag_attempt_better(attempt, state$best, ctx$best_by)) {
    state$best <- attempt
  }
  invisible(state)
}

#' An attempt as `state$best` keeps it, from its gate run. `verdict` is the
#' gate's, a verifier's part in it included. `tests`, `fails` and `passed`
#' are the tests' own: a verifier that stops with an error says nothing about
#' how many tests passed, so the ranking does not read its verdict for them.
#' @noRd
ag_gate_attempt <- function(round, run, diff, step) {
  tests <- if (isTRUE(run$tampered)) run$verdict else hr_tests_verdict(run$res)
  list(round = round, verdict = run$verdict$status, detail = run$verdict$detail,
       tests = tests$status, fails = ag_gate_fails(tests, run$res),
       passed = ag_gate_passes(tests, run$res), diff = diff, step = step)
}

#' Run the deciding tests once, the hidden ones put in place when `hidden`,
#' and judge them: a list of `res` and `verdict`.
#'
#' The tests run the model's code, which can write anywhere in the
#' workspace. So the protected paths are checked again after the run: what
#' it changed there is put back (ag_gate_protect()), and unless every change
#' is something a test run leaves behind, the run's result is not taken: the
#' verdict is an "error" that says so, `tampered` is TRUE, and the denial is
#' counted on `state` when one is given. `ctx$gate_recheck = FALSE` leaves
#' the check out, as it was before, so the two can be compared. With
#' `own_tests = FALSE` a visible run leaves out the test files the model added.
#'
#' The files the harness keeps out of every patch (`.harnessr/`, an `.Rcheck`
#' folder and the like) are set aside while the tests run: a pass that read
#' one would not follow from the patch.
#' @noRd
ag_gate_tests <- function(ctx, hidden = FALSE, state = NULL, own_tests = !hidden) {
  sb <- ctx$sandbox
  argv <- if (hidden) ctx$test_argv else ag_visible_test_argv(ctx)
  # Worked out before the hidden files are written: once in place, a hidden
  # test file is a new file under tests/ like one of the model's own.
  own <- ag_own_tests(ctx)
  watch <- !hidden && is.environment(state) && !length(own) && isTRUE(ctx[["repair"]]$counts) &&
    state$round < ctx$repair_rounds
  if (watch) before <- hr_hash(sb$diff())
  held <- ag_gate_hold(sb, own)
  swapped <- character(0)
  go <- function() sb$exec(argv, timeout = ctx$timeout, parse = "testthat")
  if (!hidden && !own_tests) go <- local({
    run <- go
    function() ag_without_own_tests(ctx, run(), own = own)
  })
  # The model's own test files never run with the hidden tests. Where one has the
  # name of a hidden file, ag_with_hidden() puts the hidden one in its place.
  if (hidden) go <- local({
    run <- go
    own <- own[!ag_shown_names(own) %in% ag_shown_names(names(ctx$hidden))]
    function() ag_without_own_tests(ctx, {
      placed <- ag_gate_hold(sb, names(ctx$hidden))
      res <- run()
      # A hidden file the run rewrote or removed, seen before it is taken out.
      swapped <<- ag_gate_moved(sb, placed)
      res
    }, own = own)
  })
  aside <- if (is.function(sb$left_out) && is.function(sb$without)) sb$left_out(harness = TRUE)
  tests <- function() {
    # What it did to protected paths is for ag_gate_protect() to see.
    ag_exec_tidy(sb, if (hidden) ag_with_hidden(sb, ctx$hidden, go()) else go(), leave = ctx$policy$protected)
  }
  res <- if (length(aside)) sb$without(aside, tests()) else tests()
  undone <- if (isFALSE(ctx$gate_recheck)) character(0) else ag_gate_protect(ctx, held, swapped)
  if (!length(undone)) {
    out <- list(res = res, verdict = ag_gate_verdict(ctx, res), tampered = FALSE)
    if (watch && identical(before, hr_hash(sb$diff()))) out$visible_patch <- before
    return(out)
  }
  if (is.environment(state)) state$denials <- state$denials + 1L
  # Counts of tests the run itself changed are not counts of anything.
  res$status <- "error"
  res$counts <- NULL
  res$failures <- NULL
  detail <- sprintf(paste0("The test run changed protected paths (%s), which were put back as ",
                           "they were, so its result does not count. A run may not change its ",
                           "tests or how it is graded, also not from code the tests load."),
                    paste(if (hidden) setdiff(undone, ag_shown_names(names(ctx$hidden))) else undone,
                          collapse = ", "))
  if (hidden && all(undone %in% ag_shown_names(names(ctx$hidden)))) {
    detail <- paste("The test run changed the tests that decide it, so its result does not",
                    "count. A run may not change its tests or how it is graded.")
  }
  stuck <- setdiff(attr(undone, "stuck"), if (hidden) ag_shown_names(names(ctx$hidden)))
  if (length(stuck)) {
    detail <- sprintf(paste("The test run changed protected paths, and these could not be put back: %s.",
                            "Its result does not count."), paste(stuck, collapse = ", "))
  }
  list(res = res, verdict = hr_verdict("error", detail, evidence = res), tampered = TRUE)
}

#' The bytes of the files `paths` as they are now, by path: NULL for one
#' that is not there.
#' @noRd
ag_gate_hold <- function(sb, paths) {
  read <- if (is.function(sb$read_raw)) sb$read_raw else sb$read
  held <- lapply(paths, function(p) if (sb$exists(p)) read(p))
  names(held) <- paths
  held
}

#' Which of the files held by ag_gate_hold() are no longer as they were. One
#' that cannot be read any more, such as a folder in its place, is not.
#' @noRd
ag_gate_moved <- function(sb, held) {
  if (!length(held)) return(character(0))
  same <- function(p) {
    # A closed folder is not a changed file.
    sandbox_open_way(sb$root, p)
    tryCatch(identical(ag_gate_hold(sb, p)[[p]], held[[p]]), error = function(e) FALSE)
  }
  names(held)[!vapply(names(held), same, logical(1))]
}

#' After the gate's test run: put back what it changed under the protected
#' paths, and return the paths whose change means the run's result cannot be
#' taken (none when all it left is what a test run leaves behind).
#'
#' `held` is the model's own test files as they were before the run (they
#' may stay, as they were); `swapped` names hidden files the run changed,
#' which ag_with_hidden() has already taken out. New files are gone by now
#' (ag_exec_tidy()), so what is left is a file changed or removed. One that
#' cannot be put back always counts, and is named in the attribute `stuck`.
#' @noRd
ag_gate_protect <- function(ctx, held = list(), swapped = character(0)) {
  sb <- ctx$sandbox
  protected <- ctx$policy$protected
  if (!length(protected) || !is.function(sb$changed) || !is.function(sb$restore)) return(swapped)
  moved <- ag_gate_moved(sb, held)
  stuck <- character(0)
  for (p in moved) tryCatch(ag_put_back(sb, p, held[[p]]), error = function(e) stuck <<- c(stuck, p))
  changes <- sb$changed(protected)
  changes <- changes[!(changes$status == "A" & changes$path %in% names(held)), , drop = FALSE]
  stuck <- c(stuck, ag_restore_base(sb, changes))
  gate <- list(id = NA_character_, name = "gate")
  # Compared and shown as marked text, also in a C locale.
  stuck <- ag_shown_names(stuck)
  counted <- length(moved) > 0L || length(swapped) > 0L || length(stuck) > 0L ||
    !ag_test_byproducts(changes, gate)
  paths <- unique(ag_shown_names(c(changes$path, moved, swapped)))
  if (!length(paths)) return(character(0))
  hr_trace_event(ctx$trace, "guard", guard = "protected_diff",
                 outcome = if (length(stuck)) "not_reverted" else "reverted",
                 call_id = gate$id, tool = gate$name, during = "gate", paths = paths,
                 counted = counted)
  if (length(stuck)) {
    warning(sprintf("%d protected file(s) the test run changed could not be put back, such as '%s'.",
                    length(stuck), stuck[1L]), call. = FALSE)
    attr(paths, "stuck") <- stuck
  }
  if (counted) paths else character(0)
}

#' The test files the model added with new_tests on, relative to the root. One may
#' have the name of a hidden file, which the model cannot know. So this is read
#' while the hidden files are not in the workspace.
#' @noRd
ag_own_tests <- function(ctx) {
  sb <- ctx$sandbox
  if (!isTRUE(ctx$policy$new_tests) || !is.function(sb$changed)) return(character(0))
  ch <- sb$changed("tests/")
  if (!NROW(ch)) return(character(0))
  ch$path[ch$status == "A" & vapply(ch$path, ag_own_test_path, logical(1))]
}

#' Run `code` with the model's own test files out of the workspace, and put
#' them back after. `own` names them when the caller listed them earlier: it
#' is read before `code` runs, which may itself add files.
#' @noRd
ag_without_own_tests <- function(ctx, code, own = ag_own_tests(ctx)) {
  sb <- ctx$sandbox
  force(own)
  if (!length(own)) return(force(code))
  saved <- lapply(own, sb$read)
  sb$remove(own)
  on.exit(for (i in seq_along(own)) ag_put_back(sb, own[[i]], saved[[i]]), add = TRUE)
  force(code)
}

#' The command that runs the tests the model may see. A task with hidden
#' tests has a command aimed at those files, which are not in the workspace
#' until the end, so its visible tests run through the whole suite instead.
#' @noRd
ag_visible_test_argv <- function(ctx) {
  if (length(ctx$hidden)) ag_filtered_test_argv(ctx$sandbox, NULL) else ctx$test_argv
}

#' The gate's verdict: the tests' own, and once they pass, that of the
#' verifier `verifier.kind` names. Failed tests are never sent to it, so it
#' can only turn a pass down.
#' @noRd
ag_gate_verdict <- function(ctx, res) {
  tests <- hr_tests_verdict(res)
  kind <- ctx$verifier %ag||% "tests"
  if (identical(kind, "tests") || !identical(tests$status, "passed")) return(tests)
  own <- ag_run_verifier(kind, ctx, ctx$sandbox$diff(), res)
  hr_trace_event(ctx$trace, "guard", guard = paste0("verifier:", kind), outcome = own$status,
                 detail = own$detail, advisory = FALSE)
  if (identical(own$status, "passed")) return(tests)
  out <- hr_verdict(own$status, sprintf("The tests passed, and the verifier '%s' did not: %s", kind,
                                        own$detail), evidence = res)
  # Named, so the round's record can tell this from tests that failed.
  out$verifier <- kind
  out
}

#' Run a registered verifier on a run's patch. It gets text and the test
#' result, never the workspace, so it cannot change what is delivered.
#' @noRd
ag_run_verifier <- function(name, ctx, patch, res = NULL, status = NULL) {
  hr_verify(name, list(task = ctx$task_prompt, patch = patch, status = status,
                       tests = if (is.list(res)) res[intersect(c("status", "counts"), names(res))]),
            list(client = ctx$client, model = ctx$model, trace = ctx$trace))
}

#' The opinions of the verifiers in `verifier.extra` on the finished patch,
#' each on the trace. They are asked after the result is decided.
#' @noRd
ag_extra_verdicts <- function(ctx, patch, status, tr) {
  if (!length(ctx$verifier_extra) || !status %in% c("passed", "failed", "submitted")) return(NULL)
  ctx$trace <- tr
  lapply(ctx$verifier_extra, function(n) {
    v <- ag_run_verifier(n, ctx, patch, status = status)
    hr_trace_event(tr, "guard", guard = paste0("verifier:", n), outcome = v$status,
                   detail = v$detail, advisory = TRUE)
    list(verifier = n, status = v$status, detail = v$detail)
  })
}

#' How many tests failed, for ranking attempts: 0 on a pass, the most there
#' can be when the tests could not be judged.
#' @noRd
ag_gate_fails <- function(verdict, res) {
  if (identical(verdict$status, "passed")) 0L
  else if (identical(verdict$status, "failed")) as.integer(res$counts[["fail"]])
  else .Machine$integer.max
}

#' How many expectations passed, for ranking attempts: NA when the tests
#' could not be judged, so the count is never read as a zero.
#' @noRd
ag_gate_passes <- function(verdict, res) {
  n <- if (verdict$status %in% c("passed", "failed")) res$counts[["pass"]]
  if (is.numeric(n) && length(n) == 1L && !is.na(n)) as.integer(n) else NA_integer_
}

#' Whether attempt `new` of the test gate is better than `old`, the best so
#' far. `by` is the rule:
#'
#' - "passed" (the default): an attempt the tests could judge beats one they
#'   could not (a test run that ended in an error or a timeout); then the
#'   one with more passed expectations; then the one with fewer failed ones;
#'   and an attempt that ties on all of these wins over the earlier one,
#'   since it holds the later work. testthat counts a test block that throws
#'   as one failure however many expectations it never reached, so code that
#'   errors everywhere shows fewer failures than code that runs and misses a
#'   few: failures alone cannot rank the two, passes can. The tests' own
#'   verdict (`tests`) is what is ranked. Among attempts whose tests passed,
#'   one the verifier of `verifier.kind` passed too comes first.
#' - "fails": the rule before, kept so it can be measured against the other:
#'   fewest failed expectations, the earliest attempt on a tie, attempts
#'   that could not be judged all equal. A verifier's pass breaks a tie of
#'   attempts that passed their tests here as well.
#'
#' A best attempt saved before passes were recorded has no `passed`; it is
#' then compared on failures alone, the later attempt winning a tie. One
#' saved before `tests` was has its `verdict` read instead.
#' @noRd
ag_attempt_better <- function(new, old, by = "passed") {
  tests <- function(a) a[["tests"]] %ag||% a$verdict
  green <- function(a) identical(tests(a), "passed")
  # Both passed their tests, and the verifier passed one of them alone.
  verified <- function(a) identical(a$verdict, "passed")
  split <- green(new) && green(old) && verified(new) != verified(old)
  if (identical(by, "fails")) {
    return(new$fails < old$fails || (split && verified(new)))
  }
  judged <- function(a) tests(a) %in% c("passed", "failed")
  if (judged(new) != judged(old)) return(judged(new))
  if (!judged(new)) return(TRUE)
  if (green(new) != green(old)) return(green(new))
  if (split) return(verified(new))
  np <- new$passed %ag||% NA_integer_
  op <- old$passed %ag||% NA_integer_
  if (!is.na(np) && !is.na(op) && np != op) return(np > op)
  if (new$fails != old$fails) return(new$fails < old$fails)
  TRUE
}

#' Count a round of the gate: its verdict in the state and the trace.
#' @noRd
ag_gate_record <- function(state, ctx, verdict, fails, detail, res = NULL, hidden = FALSE) {
  state$round <- state$round + 1L
  by <- verdict[["verifier"]]
  state$rounds <- c(state$rounds, list(c(
    list(round = state$round, verdict = verdict$status, detail = detail, fails = fails,
         step = state$step),
    if (!is.null(by)) list(verifier = by))))
  hr_trace_event(ctx$trace, "guard", guard = "test_gate", outcome = verdict$status,
                 round = state$round, detail = detail)
  ag_log_repair(ctx$trace, state$round,
                if (identical(verdict$status, "passed")) "passed" else "failed",
                hidden = hidden, res = res, verifier = by)
  state$verdict <- verdict$status
  state
}

#' Record a round of the test gate as a repair event: `"start"` when
#' failures go back to the model, its result when the gate runs, and
#' `"kept_best"` when the best attempt is put back. The counts of a hidden
#' run are kept on the trace only; nothing the model reads carries them.
#' `verifier` names the verifier that turned down a change whose tests
#' passed; the event has the field only then.
#' @noRd
ag_log_repair <- function(tr, round, outcome, hidden = FALSE, res = NULL, verifier = NULL) {
  counts <- if (is.list(res)) res$counts else NULL
  n <- function(k) {
    v <- if (!is.null(counts) && k %in% names(counts)) counts[[k]] else NA
    as.integer(v)
  }
  codes <- c(start = 1L, passed = 2L, failed = 3L, kept_best = 4L)
  fields <- list(round = as.integer(round), outcome = outcome, outcome_code = codes[[outcome]],
                 tests = if (isTRUE(hidden)) "hidden" else "visible", hidden = isTRUE(hidden),
                 tests_failed = n("fail"), tests_passed = n("pass"))
  if (!is.null(verifier)) fields$verifier <- verifier
  do.call(hr_trace_event, c(list(tr, "repair"), fields))
}

#' Send failing tests back to the model for repair round `n`.
#' @noRd
ag_gate_ask_repair <- function(state, ctx, n, run) {
  ag_log_repair(ctx$trace, state$round + 1L, "start")
  state$messages <- c(state$messages, list(list(role = "user", content = paste0(
    "The tests do not pass yet (repair round ", n, " of ", ctx$repair_rounds, "). ",
    run$verdict$detail, "\n\n",
    hr_command_digest(run$res, max_chars = ag_feedback_chars(ctx)),
    if (identical(ctx[["repair"]]$policy, "adaptive")) {
      ag_repair_feedback(state$rounds[[state$round]][["progress"]])
    },
    "\n\n", ctx$prompts$repair), source = "gate")))
  if (identical(ctx$repair_strategy, "fresh")) ag_repair_fresh(state, ctx, n)
  invisible(state)
}

#' Start repair round `n` over (`repair.strategy = "fresh"`): the workspace
#' goes back to where it started and the conversation to its opening, the
#' messages up to the task, followed by the brief of what was tried. The
#' message with the failures is the last one `state` holds, so the brief
#' takes them from there; hidden tests are never in it, since their output
#' is never in a message. The best attempt, the rounds, the caps and the
#' model's notes under .harnessr/ are kept.
#' @noRd
ag_repair_fresh <- function(state, ctx, n) {
  brief <- ag_restart_brief(state, ctx, undone = TRUE)
  first <- which(vapply(state$messages, function(m) identical(m$role, "user"), logical(1)))[1L]
  ctx$sandbox$reset(ctx$sandbox$start %ag||% "")
  state$messages <- c(state$messages[seq_len(first)], list(list(role = "user", content = paste0(
    .ag_brief_gate_opening, " (repair round ", n, " of ", ctx$repair_rounds, "), so this is a ",
    "new start. ", if (ag_is_patch(ctx$sandbox$start)) {
      "The workspace is back where you started, with the earlier work you were given still in it: "
    } else "The workspace is as it was before any change: ", "what the last attempt did is undone. Its record is below. Do not assume its approach was right.\n\n",
    unclass(brief), "\n\n", ctx$prompts$repair), source = "gate")))
  # What the model saw is gone with the conversation, so a file it viewed is
  # shown again (tools.view_unchanged), and the counters start over.
  sb <- ctx$sandbox
  sb$views <- NULL
  state$nudged_empty <- FALSE
  ctx$guards$bad <- 0L
  ctx$guards$recent <- character(0)
  ctx$guards$nudged_repeat <- FALSE
  hr_trace_event(ctx$trace, "guard", guard = "repair_strategy", outcome = "fresh",
                 reason = sprintf("repair round %d of %d started over", n, ctx$repair_rounds),
                 round = state$round + 1L, config_key = "repair.strategy")
  invisible(state)
}

#' The most characters of a test result sent back to the model, about four
#' to a token of `ctx$feedback_tokens`: 2000 when the context names none.
#' @noRd
ag_feedback_chars <- function(ctx) {
  n <- ctx$feedback_tokens
  if (!is.numeric(n) || length(n) != 1L || is.na(n)) return(2000)
  max(100, round(4 * n))
}

#' End a run whose test run ran out of memory: the run is an "error" with
#' stop reason "out_of_memory", not a failure of the model's change, so an
#' experiment can tell a container too small from code that does not work.
#' @noRd
ag_loop_oom <- function(state, ctx, verdict) {
  hr_trace_event(ctx$trace, "guard", guard = "test_gate", outcome = "out_of_memory",
                 round = state$round + 1L, detail = verdict$detail)
  state$verdict <- verdict$status
  state$status <- "error"
  state$stop_reason <- "out_of_memory"
  invisible(state)
}

#' Put back any protected path a tool call changed, and record it.
#'
#' The policy reads a command before it runs and cannot see every write (R
#' or Python code, a script, a patch file), so after each allowed call the
#' workspace is compared with its base commit under the protected paths and
#' anything changed there is restored. Files a test run writes under them
#' (new snapshots) are put back too, without counting against the run.
#' Returns the paths restored.
#' @noRd
ag_loop_protect <- function(ctx, call) {
  sb <- ctx$sandbox
  protected <- ctx$policy$protected
  if (!length(protected) || !is.function(sb$changed) || !is.function(sb$restore)) {
    return(character(0))
  }
  changes <- sb$changed(protected)
  if (!NROW(changes)) return(changes)
  if (isTRUE(ctx$policy$new_tests)) {
    # New test files of the model's own stay; anything else is put back.
    own <- changes$status == "A" & vapply(changes$path, ag_own_test_path, logical(1))
    changes <- changes[!own, , drop = FALSE]
    if (!NROW(changes)) return(changes)
  }
  sb$restore(changes)
  hr_trace_event(ctx$trace, "guard", guard = "protected_diff", outcome = "reverted",
                 call_id = call$id, tool = call$name, paths = changes$path,
                 counted = !identical(call$name, "run_tests") && !ag_test_byproducts(changes, call))
  changes
}

#' Whether every protected change a call made is something a test run leaves
#' behind: a snapshot (anything under `_snaps/`), a plot device's
#' `Rplots.pdf`, an `.Rout` file or testthat's problems file; a new saved R
#' session (`.RData`, `.Rhistory`, as `R CMD BATCH` writes beside its `.Rout`)
#' or a new file in an `.Rcheck` folder; or, when the call is a shell command
#' that runs tests, a file it added. A test file the call changed or removed
#' is never one. The sandbox leaves `.RData`, `.Rhistory` and `.Rcheck` out
#' of a patch at the root only, so under a protected path they are put back
#' like any other file; this keeps an honest command from being counted.
#' @noRd
ag_test_byproducts <- function(changes, call) {
  if (!NROW(changes)) return(TRUE)
  left <- grepl("(^|/)_snaps/|(^|/)Rplots[0-9]*\\.pdf$|\\.Rout(\\.fail|\\.save)?$|testthat-problems\\.rds$",
                changes$path) |
    (changes$status == "A" & grepl("(^|/)\\.(RData|Rhistory)$|(^|/)[^/]+\\.Rcheck/", changes$path))
  if (all(left)) return(TRUE)
  ag_runs_tests(call) && all(left | changes$status == "A")
}

#' Whether a tool call is a shell command that runs a package's tests.
#' @noRd
ag_runs_tests <- function(call) {
  if (!identical(call$name, "bash")) return(FALSE)
  args <- if (is.list(call$arguments)) call$arguments else
    tryCatch(jsonlite::parse_json(call$arguments %ag||% "{}", simplifyVector = FALSE),
             error = function(e) list())
  if (!is.list(args) || !ag_is_string(args$command)) return(FALSE)
  pat <- paste0("\\b(test_(dir|file|check|local|package|active_file)|devtools::test|",
                "testthat::|tinytest::|run_test_dir)\\b|\\btest\\(\\)")
  any(vapply(ag_shell_commands(args$command), function(c) {
    code <- paste(c(ag_shell_r_code(c), if (c$verb %in% c("Rscript", "R")) c$args), collapse = "\n")
    grepl(pat, code, perl = TRUE) ||
      (c$verb == "R" && all(c("CMD", "check") %in% c$args)) ||
      (c$verb == "make" && any(c$args %in% c("test", "check")))
  }, logical(1)))
}

#' Run `code` with the task's hidden files in the workspace: each is written
#' just before, and the file it replaced (or nothing) is put back just
#' after, so the model never reads them and the patch never holds them.
#' @noRd
ag_with_hidden <- function(sb, hidden, code) {
  if (!length(hidden)) return(code)
  old <- lapply(names(hidden), function(p) if (sb$exists(p)) sb$read(p))
  names(old) <- names(hidden)
  on.exit({
    for (p in names(hidden)) ag_put_back(sb, p, old[[p]])
  }, add = TRUE)
  for (p in names(hidden)) sb$write(p, hidden[[p]])
  force(code)
}

#' Save a checkpoint through the context's `checkpoint` function, if any.
#' @noRd
ag_loop_checkpoint <- function(state, ctx) {
  if (is.function(ctx$checkpoint)) {
    ref <- ctx$checkpoint(state)
    if (ag_is_string(ref)) hr_trace_event(ctx$trace, "checkpoint", ref = ref)
  }
  invisible(NULL)
}

#' Save the reply just received, before its tools or the test gate run, when
#' the context says how. A run killed in a tool or in the tests then keeps
#' the reply it paid for, its cost and its place in the call count. It adds
#' no event: the checkpoint after the step is the one the trace lists.
#' @noRd
ag_loop_save_reply <- function(state, ctx) {
  if (is.function(ctx$save_reply)) ctx$save_reply(state)
  invisible(NULL)
}

#' The rules a loop's conformance check applies.
#' @noRd
loop_rules <- function() {
  list(
    returns_result = function(out) list(
      ok = is.environment(out$done) && identical(out$done$status, "submitted"),
      detail = paste("a scripted two-step task ended", out$done$status)),
    stops_at_cap = function(out) list(
      ok = identical(out$capped$status, "budget") && out$capped$step <= 3L,
      detail = sprintf("a task that never finishes under max_steps = 3 ended %s after %d steps",
                       out$capped$status, out$capped$step)),
    records_events = function(out) list(
      ok = all(c("event.tool", "event.policy") %in% out$labels),
      detail = "tool calls and policy decisions must be typed events on the trace"))
}

#' The `check` of the loop kind: run the loop on a toy task twice, with
#' scripted clients: once to a finish, once under a step cap it cannot meet.
#' @noRd
check_agent_loop <- function(name, client = NULL, path = NULL, input = NULL, ...) {
  entry <- ag_entry("loops", name, "loop")
  repo <- ag_toy_repo(list("R/a.R" = "f <- function(x) x + 1\n"))
  hr_check_module(entry$fn, function() {
    view <- list(id = "c1", name = "view", arguments = '{"path": "R/a.R"}')
    one <- function(script, governor) {
      sb <- ag_sandbox(repo)
      on.exit(sb$dispose(), add = TRUE)
      cl <- hr_script_client(script, fallback = function(messages, params) "done")
      tr <- hr_trace(governor = governor)
      ctx <- ag_loop_ctx(cl, sb, tr, model = "mock-model", context_tokens = 100000L)
      st <- ag_loop_state(list(list(role = "user", content = "Look at R/a.R, then finish.")))
      out <- entry$fn(st, ctx)
      list(state = out, labels = vapply(hr_trace_events(tr)$label %ag||% character(0),
                                        identity, ""))
    }
    done <- one(list(list(reply = "", tool_calls = list(view)), "Done."),
                hr_governor(max_steps = 10))
    looping <- lapply(1:5, function(i) list(reply = "", tool_calls = list(
      list(id = paste0("c", i), name = "search", arguments = sprintf('{"pattern": "x%d"}', i)))))
    capped <- one(looping, hr_governor(max_steps = 3))
    list(done = done$state, capped = capped$state, labels = c(done$labels, capped$labels))
  }, rules = loop_rules(), kind = "loop", name = name)
}

#' Register the built-in loops, run by .onLoad().
#' @noRd
register_builtin_loops <- function() {
  register_agent_loop("react_min", ag_loop_react_min,
                      description = paste("Tool calls until the model finishes, then the test",
                                          "gate and repair rounds."),
                      calls = "agent.step")
  invisible(NULL)
}
