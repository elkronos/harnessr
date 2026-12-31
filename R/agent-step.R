# agent-step.R: an agent with one job, as a step of a chain or a flow.
#
# hr_flow() in the core decides which step runs when. This file makes a step
# out of an agent: a model given a job, or one that also looks things up with
# read-only tools, or a coding agent run by ag_run() in its own sandbox. What
# an earlier step returned reaches the agent as text marked as data. A coding
# agent's requests are counted against the flow's limits through ctx$left()
# and ctx$add_trace().

#' An agent as a step
#'
#' `ag_step()` gives an agent one job and makes it a step for [hr_flow()] or
#' for an [hr_chain()] in a benchmark. Each agent can have its own model, tools
#' and limits. A chain run by hand takes one only without a trace of its own.
#'
#' @section Kinds of agent:
#' \describe{
#'   \item{Given `config`}{A coding agent, run by [ag_run()] in a sandbox of its
#'     own. It needs a task: what `task` returns, or else the step's input or
#'     the flow's item when that is an [ag_task()]. Its prompt is `job`, then the
#'     task's.}
#'   \item{Given `tools`}{A model that may call them, by [hr_tool_loop()]. They
#'     must be read-only.}
#'   \item{Given neither}{A model that answers once.}
#' }
#'
#' @section What it is given:
#' `job`, and what the steps it follows returned, as text marked as data and not
#' instructions. An agent's result is given as its text and its patch, a string
#' as it is, and anything else as JSON. Text over `max_input_chars` is cut, and
#' the cut is named.
#'
#' A coding agent starts from its task's commit and reads an earlier agent's
#' patch. The commit is what the task's `ref` named when a step of the run first
#' needed it, so a branch that moves meanwhile changes nothing. To go on from a
#' newer commit, have `task` return a task with that commit as its `ref`.
#'
#' With `start = "patch"` an agent starts with the earlier patch applied, and its
#' own patch then holds both. That needs exactly one patch among what it was given,
#' or none, and one that changes a protected file is refused. It is never given a
#' task's hidden tests, and `passed` says nothing about them.
#'
#' @section Limits:
#' `max_usd` holds each time the step runs, and so do the caps of `config`. In a
#' flow a coding agent also gets no more than the flow has left, its time among
#' it, and what it used is counted there. It may ask only the models the flow's
#' trace allows. A flow with an agent needs `max_usd` of its own. In a chain,
#' the step's own limits and those of the benchmark hold it.
#'
#' An agent whose model has no registered price is refused, since a limit
#' in dollars could not hold it. One that replies from a cache replays an
#' earlier run whose requests were the same.
#'
#' @param name The step's name.
#' @param job What the agent is to do, one string.
#' @param model The agent's model, or `NULL` for the `model.actor` of `config`,
#'   or else the client's own.
#' @param config An [hr_config()], for a coding agent. One with
#'   `safety.apply_patch` on is refused.
#' @param tools A list of [hr_tool_fn()] tools, for an agent that looks things up.
#' @param max_usd The most one run of the step may spend, in US dollars.
#' @param max_steps The most requests an agent with `tools` may make.
#' @param client A client for this agent alone, or `NULL` for the run's.
#' @param task `NULL`, or a function of `(input, ctx)` that returns the
#'   [ag_task()] a coding agent works on.
#' @param run_dir A folder for a coding agent's run folders, one for each time it
#'   runs, or `NULL` for a temporary one.
#' @param start Where a coding agent starts: `"commit"`, or `"patch"`, the commit
#'   with the patch of the step before it applied.
#' @param max_input_chars The most characters given to the agent from the steps
#'   before it.
#' @param version The step's version, one string. The code of the tools that
#'   `config` names in `tools.extra`, and the texts of a prompt set of your own,
#'   as registered when the step is made, are part of the step's identity.
#' @return A step (see [hr_step()]). It returns an object of class
#'   `ag_step_result`, a list of `name`, `text` (the agent's reply), `status` (as
#'   [ag_run()] and [hr_tool_loop()] name it), `passed` (whether a coding agent's
#'   tests passed; `NA` for others, and for a task with no test), `patch` and `run_dir` (for a coding agent),
#'   `spent_usd`, and `offline` (whether all of a coding agent's patch came
#'   from offline clients). A
#'   request that failed or was refused is an error of class `ag_step_failed`, and
#'   so is a coding agent's run that ended in an error or that a person asked to
#'   stop. Ctrl+C in a coding agent's run stays an interrupt: it ends the flow,
#'   and a benchmark or an experiment that runs it.
#' @seealso [hr_flow()], [hr_node()], [ag_run()], [hr_tool_loop()],
#'   `vignette("workflows")`, section "Use agents as steps"
#' @family agent
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) {
#'   if (grepl("Review", m[[1]]$content)) "APPROVED" else "Revenue rose to 45.2 million."
#' })
#' flow <- hr_flow(
#'   writer = ag_step("writer", "Write one sentence about revenue."),
#'   # The step after the reviewer sees only the review, so the review repeats the sentence.
#'   reviewer = ag_step("reviewer", paste("Review the sentence. Repeat it, then say APPROVED or",
#'                                        "what is wrong.")),
#'   rewrite = hr_node(ag_step("rewrite", "Correct the sentence as the review asks."),
#'                     back_to = "reviewer", max_times = 2,
#'                     when = function(x) !grepl("APPROVED", x$text)),
#'   final = hr_step("final", function(input, ctx) {
#'     corrected <- ctx$results[["rewrite"]]
#'     if (is.null(corrected)) ctx$results$writer$text else corrected$text
#'   }),
#'   name = "write-and-review", max_usd = 1)
#' tr <- hr_trace()
#' flow$run("2024", list(client = cl, trace = tr))
ag_step <- function(name, job, model = NULL, config = NULL, tools = NULL, max_usd = 1,
                    max_steps = 8L, client = NULL, task = NULL, run_dir = NULL,
                    max_input_chars = 50000L, start = c("commit", "patch"), version = "0.0.1") {
  ag_plain_args()
  start <- tryCatch(match.arg(start), error = function(e) {
    ag_abort("`start` must be \"commit\" or \"patch\".", "gr_bad_setting")
  })
  if (!ag_is_string(name)) ag_abort("`name` must be one non-empty string.", "gr_bad_setting")
  if (!is.null(config)) {
    if (!inherits(config, "hr_config")) ag_abort("`config` must come from hr_config().", "gr_bad_setting")
    if (!is.null(tools)) {
      ag_abort("Give `config` or `tools`, not both: a coding agent's tools are set in its configuration.",
               "gr_bad_setting")
    }
    if (isTRUE(config$values[["safety.apply_patch"]])) {
      ag_abort(paste("An agent step does not take a configuration with safety.apply_patch on: it",
                     "would change your working tree before the steps after it had looked."),
               "gr_bad_setting")
    }
  } else if (!is.null(task) || !is.null(run_dir) || start != "commit") {
    ag_abort("`task`, `run_dir` and `start` are for a coding agent: give `config` too.", "gr_bad_setting")
  }
  if (inherits(tools, "hr_tool_fn")) tools <- list(tools)
  if (!is.null(tools)) {
    fine <- is.list(tools) && length(tools) &&
      all(vapply(tools, function(t) inherits(t, "hr_tool_fn") && isTRUE(t$read_only), NA))
    if (!fine) ag_abort("`tools` must be read-only tools from hr_tool_fn().", "gr_bad_setting")
  }
  if (!is.null(task) && !is.function(task)) {
    ag_abort("`task` must be NULL or a function of (input, ctx).", "gr_bad_setting")
  }
  if (!is.null(run_dir) && !ag_is_string(run_dir)) {
    ag_abort("`run_dir` must be NULL or one folder.", "gr_bad_setting")
  }
  if (!is.numeric(max_usd) || length(max_usd) != 1L || !is.finite(max_usd) || max_usd <= 0) {
    ag_abort("`max_usd` must be one number above 0.", "gr_bad_setting")
  }
  given <- list(job = job, max_usd = max_usd, max_steps = max_steps,
                max_input_chars = max_input_chars)
  given$model <- model
  kind <- if (!is.null(config)) "coding" else if (!is.null(tools)) "tools" else "answer"
  # What the step's identity covers beyond its settings.
  fixed <- list(kind = kind, start = start, config = if (!is.null(config)) ag_config_key(config),
                tools = lapply(tools, `[[`, "tool"),
                client = ag_client_key(client))
  # Out of the step's fingerprint: a new folder, or the same client made
  # again, is the same step.
  own <- ag_own(list(client = client, run_dir = run_dir))
  schema <- hr_schema(
    hr_param("job", "string", required = TRUE, help = "What the agent is to do."),
    hr_param("model", "string", help = "The agent's model."),
    hr_param("max_usd", "number", default = 1, min = 0, help = "The most one run of the step may spend."),
    hr_param("max_steps", "integer", default = 8L, min = 1, max = 1000,
             help = "The most requests an agent with tools may make."),
    hr_param("max_input_chars", "integer", default = 50000L, min = 100, max = 10000000,
             help = "The most characters given from the steps before."))
  # `also` is for a team: a longer job, and the patch to go on from.
  turn <- function(p, input, ctx, also = list()) {
    if (inherits(ctx$trace, "gr_trace") && !is.function(ctx$add_trace)) {
      ag_abort(sprintf(paste("Agent step '%s' cannot add its requests to this trace. Run it in",
                             "hr_flow() or hr_benchmark()."), name), "gr_bad_setting")
    }
    cl <- own$client %ag||% ctx$client
    if (is.null(cl)) {
      ag_abort(sprintf("Agent step '%s' has no client: give `client`, or run it with one.", name),
               "gr_bad_setting")
    }
    agent <- list(name = ctx$step %ag||% name, p = p, client = cl)
    if (!is.null(also$job)) agent$p$job <- also$job
    if (kind == "coding") {
      if (!is.null(also$job)) {
        agent$start <- also$start
        agent$start_offline <- also$start_offline
      } else if (start == "patch") {
        from <- ag_step_patch(input, name)
        agent$start <- from$patch
        agent$start_offline <- from$offline
      }
      which <- if (is.null(also$task)) task else function(input, ctx) also$task
      return(ag_step_coding(agent, config, which, own$run_dir, input, ctx))
    }
    ag_step_asking(agent, tools, input, ctx)
  }
  about <- list(kind = kind, turn = turn, config = config, start = start,
                own_task = !is.null(task) || !is.null(run_dir), task = task,
                client = function() own$client)
  # On what `build` returns, so a step that hr_set() builds again has it too.
  build <- function(p) structure(function(input, ctx) turn(p, input, ctx), ag_agent = about)
  step <- hr_step(name, build = build, params = c(given, fixed), schema = schema, version = version)
  class(step) <- c("ag_step", "hr_step_agent", class(step))
  step
}

#' @export
print.ag_step_result <- function(x, ...) {
  cat(sprintf("<ag_step_result> %s: %s, %s US dollars\n", x$name, x$status,
              if (is.na(x$spent_usd)) "unknown" else ag_usd_text(round(x$spent_usd, 4))))
  if (nzchar(x$text)) cat(strtrim(x$text, 500L), "\n", sep = "")
  if (nzchar(x$patch %ag||% "")) {
    # As bytes: a changed file need not be UTF-8.
    n <- length(strsplit(x$patch, "\n", fixed = TRUE, useBytes = TRUE)[[1]])
    cat(sprintf("  patch: %d line(s)\n", n))
  }
  invisible(x)
}

#' What a step holds that is no part of its identity, in an environment with
#' a class: a step's fingerprint does not look into one (see hr_arm()).
#' @noRd
ag_own <- function(x) structure(list2env(x, parent = emptyenv()), class = "ag_own")

#' What of a client is part of the identity of what asks it. The fields of
#' `extra_body` go into every request and change the reply. They may hold
#' something private, so they are there as a hash, and only when there are any.
#' @noRd
ag_client_key <- function(client) {
  if (is.list(client)) c(list(client[["api"]], client[["base_url"]], client[["model"]]), ag_client_extra(client))
}

#' @noRd
ag_client_extra <- function(client) {
  extra <- if (is.list(client)) client[["extra_body", exact = TRUE]]
  if (length(extra)) list(extra_body = hr_hash(extra))
}

#' What an agent step returns.
#' @noRd
ag_step_result <- function(agent, text, status, spent, passed = NA, patch = NULL, run_dir = NULL,
                           offline = NA) {
  structure(list(name = agent$name, text = paste(as.character(text), collapse = "\n"),
                 status = status, passed = passed, patch = patch, run_dir = run_dir,
                 spent_usd = spent, offline = offline), class = "ag_step_result")
}

#' What the run has left for an agent: a governor, and its dollars, calls and
#' tokens. The run's reserve for closing requests is taken out here, once, so an
#' agent's own limit has none to hold back.
#' @noRd
ag_run_left <- function(ctx) {
  left <- if (is.function(ctx$left)) ctx$left() else {
    list(governor = hr_governor(), usd = Inf, calls = Inf, tokens = Inf)
  }
  for (k in c("usd", "calls")) {
    cap <- if (k == "usd") "max_cost_usd" else "max_calls"
    keep <- left$governor[[paste0("reserve_", k)]] %ag||% 0
    limit <- left$governor[[cap]]
    if (!is.null(limit)) left$governor[[cap]] <- max(limit - keep, 0)
    left[[k]] <- max(left[[k]] - keep, 0)
    left$governor[paste0("reserve_", k)] <- list(NULL)
  }
  left
}

#' Tell the run of a trace of the agent's own before its first request, so that
#' what it sends is counted even if the process ends before it is added.
#' @noRd
ag_trace_begun <- function(ctx, own) {
  if (is.function(ctx$add_trace) && "later" %in% names(formals(ctx$add_trace))) ctx$add_trace(own, later = TRUE)
}

#' An agent that answers, with tools to look things up or without. It sends
#' its requests on a trace of its own, held to the step's limit and to what the
#' run has left, which is then added to the run's.
#' @noRd
ag_step_asking <- function(agent, tools, input, ctx) {
  p <- agent$p
  # As for a coding agent: a limit in dollars cannot hold a model with no price.
  ag_arm_priced(list(client = agent$client, model = p$model %ag||% ag_client_model(agent$client)),
                list(values = list(budget.max_usd = p$max_usd)), paste("step", agent$name))
  gov <- ag_run_left(ctx)$governor
  # The agent's own limits, those a looser one of the run would not lift.
  loop_tokens <- if (is.null(tools)) Inf else formals(hr_tool_loop)$max_tokens
  own_cap <- c(cost = p$max_usd <= (gov$max_cost_usd %ag||% Inf),
               tokens = is.finite(loop_tokens) && loop_tokens <= (gov$max_tokens_total %ag||% Inf))
  gov$max_cost_usd <- min(gov$max_cost_usd %ag||% Inf, p$max_usd)
  if (own_cap[["cost"]]) {
    attr(gov, "set_by")["max_cost_usd"] <- sprintf("`max_usd` of the agent step '%s'", agent$name)
  }
  tr <- hr_trace(governor = gov, purpose = "agent step")
  tr$draw_index <- ctx$trace$draw_index
  ag_trace_begun(ctx, tr)
  on.exit(if (is.function(ctx$add_trace)) ctx$add_trace(tr))
  text <- ag_step_input(input, p$max_input_chars)
  messages <- list(list(role = "system", content = hr_data_framing(p$job)),
                   list(role = "user", content = if (nzchar(text)) text else "Begin."))
  if (is.null(tools)) {
    res <- hr_call(agent$client, messages, model = p$model, trace = tr, label = agent$name)
    status <- if (!isTRUE(res$ok)) "failed" else if (isTRUE(res$incomplete)) "cut_off" else "answered"
  } else {
    res <- hr_tool_loop(agent$client, messages, tools, model = p$model, max_steps = p$max_steps,
                        max_usd = p$max_usd,
                        max_tokens = structure(loop_tokens, set_by = "fixed by ag_step()"),
                        trace = tr, label = agent$name)
    status <- res$stop
  }
  if (!status %in% c("answered", "cut_off")) {
    why <- res$error %ag||% NA_character_
    # What refused it, if anything did: a person, a limit on what may be spent, or
    # something more money would not change, such as a model not allowed.
    limit <- if (!is.null(tools)) status else if (isTRUE(res$refused)) res$refusal$limit
    if (identical(limit, "stopped")) ag_step_fail(agent$name, "it was asked to stop", "ag_step_stopped")
    refused <- isTRUE(limit %in% c("cost", "calls", "tokens", "wall_clock", "budget"))
    ag_step_fail(agent$name, if (is.na(why)) paste("it stopped at its limit on", status) else why,
                 if (refused) ag_step_short(own_cap, limit))
  }
  ag_step_result(agent, res$text, status, tr$spent_usd %ag||% 0)
}

#' The model an agent asks: its own, or else that of its configuration, or else
#' the client's. As ag_run() works it out.
#' @noRd
ag_step_model <- function(own, config, client) {
  own %ag||% config$values[["model.actor"]] %ag||% ag_client_model(client)
}

#' The limits of `gov`, the governor of the run around a coding agent, that ag_run() reads from
#' the options: those that are stricter than the session's, as options to set.
#' @noRd
ag_step_options <- function(gov) {
  out <- list()
  allowed <- hr_options("allowed_models")
  if (!is.null(gov$allowed_models)) {
    out$allowed_models <- if (is.null(allowed)) gov$allowed_models else intersect(gov$allowed_models, allowed)
  }
  most <- gov$max_output_tokens %ag||% Inf
  if (is.finite(most)) out$max_output_tokens <- min(most, hr_options("max_output_tokens") %ag||% Inf)
  if (isFALSE(gov$allow_unpriced)) out$allow_unpriced <- FALSE
  out
}

#' A coding agent: one ag_run() of the task, from its commit, with no more than
#' the run has left.
#' @noRd
ag_step_coding <- function(agent, config, task, run_dir, input, ctx) {
  p <- agent$p
  found <- if (is.function(task)) task(input, ctx) else
    if (inherits(input, "ag_task")) input else if (inherits(ctx$item, "ag_task")) ctx$item else ctx$task_item
  if (!inherits(found, "ag_task")) {
    ag_abort(sprintf(paste("Agent step '%s' has no task: give `task`, a function that returns an",
                           "ag_task(), or give the flow one as its item."), agent$name), "gr_bad_setting")
  }
  # A `ref` that names nothing is left for the run to report.
  found$ref <- tryCatch(ag_step_ref(found, ctx), ag_sandbox_error = function(e) found$ref)
  left <- ag_run_left(ctx)
  config$reserve <- list(usd = 0, calls = 0)
  asker <- list(client = agent$client, model = ag_step_model(p$model, config, agent$client))
  limits <- ag_step_options(left$governor)
  allowed <- limits$allowed_models
  if (!is.null(allowed) && !(isTRUE(asker$model %in% allowed) &&
                               all(config$values[["model.summarizer"]] %in% allowed))) {
    ag_step_fail(agent$name, "its model is not one the run allows")
  }
  most <- c(budget.max_usd = min(p$max_usd, left$usd), budget.max_calls = left$calls,
            budget.max_tokens = left$tokens)
  seconds <- left$governor$max_wall_clock_s
  if (!is.null(seconds)) {
    # The smallest number there is stands for no time (fork_governor()).
    if (seconds <= .Machine$double.eps) ag_step_fail(agent$name, "the run had no time left", "ag_step_budget")
    most[["budget.max_wall_clock_s"]] <- seconds
  }
  # The agent's own limits, those a looser one of the run would not lift.
  own_cap <- vapply(names(most), function(k) {
    mine <- min(config$values[[k]] %ag||% Inf, if (k == "budget.max_usd") p$max_usd)
    offered <- if (k == "budget.max_usd") left$usd else most[[k]]
    is.finite(mine) && mine <= offered
  }, NA)
  names(own_cap) <- c(budget.max_usd = "cost", budget.max_calls = "calls", budget.max_tokens = "tokens",
                      budget.max_wall_clock_s = "wall_clock")[names(most)]
  # What a refusal names: this step, the agent's configuration or the run around it.
  limit <- c(budget.max_usd = "max_cost_usd", budget.max_calls = "max_calls", budget.max_tokens = "max_tokens_total")
  outer <- names(limit)[!own_cap[c("cost", "calls", "tokens")]]
  around <- attr(left$governor, "set_by", exact = TRUE) %ag||% character(0)
  by <- stats::setNames(around[limit[outer]], limit[outer])
  if (own_cap[["cost"]] && p$max_usd <= (config$values[["budget.max_usd"]] %ag||% Inf)) {
    by[["max_cost_usd"]] <- sprintf("`max_usd` of the agent step '%s'", agent$name)
  }
  config$set_by <- by
  for (k in names(most)) {
    config$values[[k]] <- min(config$values[[k]] %ag||% Inf, most[[k]])
    if (config$values[[k]] <= 0) {
      ag_step_fail(agent$name, "the run has nothing left to spend", "ag_step_budget")
    }
  }
  # Named as given, so a profile chosen for the task cannot put them back.
  config$given <- union(config$given, names(most))
  ag_arm_priced(asker, config, "step")
  text <- if (inherits(input, "ag_task")) "" else ag_step_input(input, p$max_input_chars)
  own <- ag_swarm_part_task(found, found$id, list(
    prompt = paste0(p$job, "\n\n# The task\n\n", found$prompt,
                    if (nzchar(text)) paste0("\n\n", hr_data_framing(), "\n\n", text)),
    test = found$test, test_parse = found$test_parse %ag||% "testthat"))
  # A real model's code runs only where it is isolated, whoever goes on with it.
  if (ag_is_patch(agent$start) && !isTRUE(agent$start_offline) && ag_offline_client(agent$client)) {
    kind <- ag_preflight(agent$client, config, NULL, model = asker$model)$sandbox
    if (!isTRUE(ag_entry("sandboxes", kind, "sandbox")$isolates)) {
      ag_abort(sprintf(paste("Agent step '%s' has an offline client and would start from a patch a real model",
                             "wrote, which the '%s' sandbox does not isolate. Set safety.sandbox to",
                             "\"container\", or leave `start`."), agent$name, kind), "ag_unsafe")
    }
  }
  own$start <- ag_step_start(agent$start, found, agent$name, isTRUE(config$values[["safety.new_tests"]]))
  if (is.null(run_dir)) run_dir <- ctx$temp_dir %ag||% tempdir()
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  dir <- ag_temp_path(paste0(gsub("[^A-Za-z0-9_-]", "-", agent$name), "-"), dir = run_dir)
  # Added whether the run ends or fails, from what it saved.
  on.exit(if (is.function(ctx$add_trace)) {
    for (f in ag_list_files(dir, "^trace(-resume-[0-9]+)?[.]json$", full.names = TRUE)) ctx$add_trace(hr_trace_read(f))
  })
  # ag_run() makes the traces, so it is told who asks.
  was <- ag_state$run_begun
  on.exit(ag_state$run_begun <- was, add = TRUE)
  ag_state$run_begun <- list(dir = dir, tell = function(tr) ag_trace_begun(ctx, tr))
  # A model a profile brings in, and a reply's size, are held to by the run itself.
  if (length(limits)) {
    before <- hr_options(limits)
    on.exit(hr_options(before), add = TRUE)
  }
  res <- ag_run(own, agent$client, config, model = p$model, run_dir = dir)
  ag_step_not_stopped(res, agent$name)
  # No request was sent, so any patch is the one it started from.
  if (identical(res$status, "budget") && !isTRUE(res$calls > 0)) {
    # What more money would not change.
    if (identical(res$stop_reason, "model")) ag_step_fail(agent$name, "its model is not one the run allows")
    if (identical(res$stop_reason, "unpriced")) ag_step_fail(agent$name, "its model has no registered price")
    if (identical(res$stop_reason, "output")) {
      ag_step_fail(agent$name, "its reply could be longer than the run allows")
    }
    ag_step_fail(agent$name, "what is left does not cover its first request",
                 ag_step_short(own_cap, res$stop_reason))
  }
  if (identical(res$status, "error")) ag_step_fail(agent$name, res$stop_reason %ag||% "its run ended in an error")
  ag_step_result(agent, res$final_text %ag||% "", res$status, res$spent_usd,
                 passed = if (is.null(own$test)) NA else identical(res$status, "passed"),
                 patch = res$patch, run_dir = res$run_dir,
                 offline = ag_offline_client(agent$client) &&
                   (!ag_is_patch(agent$start) || isTRUE(agent$start_offline)))
}

#' The commit a task starts from: what its `ref` named when a step of this run
#' first asked. A branch that moves between two steps must not give them different
#' code, and neither must a change of one step's settings between two attempts.
#' @noRd
ag_step_ref <- function(task, ctx) {
  if (grepl("^[0-9a-f]{40}$", task$ref)) return(task$ref)
  make <- function() ag_commit_of(task$repo, task$ref)
  once <- ctx$once
  if (!is.function(once)) return(make())
  key <- list("ag_task commit", task$repo, task$ref)
  # A caller's own may take the two alone.
  if (any(c("shared", "...") %in% names(formals(once)))) once(key, make, shared = TRUE) else once(key, make)
}

#' The one result with a patch among what a step was given, or NULL.
#' @noRd
ag_step_patch <- function(input, name) {
  all <- if (inherits(input, "ag_step_result")) list(input) else if (is.list(input)) input
  had <- Filter(function(x) inherits(x, "ag_step_result") && ag_is_patch(x$patch), all)
  if (length(had) > 1L) {
    ag_abort(sprintf(paste("Agent step '%s' starts from a patch, and it was given %d. Have it follow one",
                           "coding agent."), name, length(had)), "gr_bad_setting")
  }
  if (length(had)) had[[1L]]
}

#' A patch an agent may start from, for its task's `start`: one that leaves protected files alone.
#' What starts in the workspace would pass for the repository's own.
#' @noRd
ag_step_start <- function(patch, task, name, new_tests = FALSE) {
  if (!ag_is_patch(patch)) return(NULL)
  files <- ag_swarm_files(patch)
  hit <- files[vapply(files, ag_policy_under, NA,
                      ag_policy_clean(unique(c(ag_protected_default(), task$protected))))]
  if (new_tests) hit <- hit[!vapply(hit, ag_own_test_path, NA)]
  if (length(hit)) {
    ag_step_fail(name, sprintf("the patch it would start from changes a protected file, %s", hit[1L]))
  }
  jsonlite::base64_enc(ag_text_bytes(patch))
}

#' The class of a step refused on a limit: `own_cap` says, by limit, whether it was the agent's
#' own, which a team tells apart from its money running out.
#' @noRd
ag_step_short <- function(own_cap, limit) {
  c(if (isTRUE(own_cap[as.character(limit)][[1L]])) "ag_step_own_limit", "ag_step_budget")
}

#' @noRd
ag_step_fail <- function(name, why, class = NULL) {
  ag_abort(sprintf("Agent step '%s' did not finish: %s.", name, sub("[.]$", "", why)),
           c(class, "ag_step_failed"))
}

#' End a step whose run a person stopped: that stops what comes after it too.
#' ag_run() returns a run that Ctrl+C ended as a result. Here it is an interrupt
#' again, since a caller such as hr_benchmark() records an error and goes on.
#' @noRd
ag_step_not_stopped <- function(res, name) {
  if (identical(res$stop_reason, "interrupt")) {
    signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    invokeRestart("abort")
  }
  if (identical(res$status, "stopped")) ag_step_fail(name, "it was asked to stop", "ag_step_stopped")
  invisible(res)
}

#' Text a model can be sent: bytes that are not UTF-8, which a patch may hold,
#' are written as their codes.
#' @noRd
ag_valid_text <- function(x) {
  known <- Encoding(x) != "bytes"
  x[known] <- vapply(x[known], ag_enc2utf8, "", USE.NAMES = FALSE)
  bad <- !validUTF8(x)
  x[bad] <- iconv(x[bad], "UTF-8", "UTF-8", sub = "byte")
  x
}

#' What the steps before an agent returned, as one text of at most `max`
#' characters. Results of several steps are named by their step.
#' @noRd
ag_step_input <- function(input, max) {
  # JSON has no names for a vector's values, so one with names is written as a list.
  named <- function(x) {
    if (is.object(x)) return(x)
    if (is.atomic(x) && !is.null(names(x))) x <- as.list(x)
    if (is.list(x)) x[] <- lapply(x, named)
    x
  }
  one <- function(x) {
    if (is.null(x)) return("")
    if (inherits(x, "ag_task")) return(x$prompt)
    if (inherits(x, "ag_step_result")) {
      return(paste0(sprintf("Reply of '%s' (%s):\n", x$name, x$status), x$text,
                    if (nzchar(x$patch %ag||% "")) paste0("\n\nIts patch:\n", x$patch)))
    }
    if (is.character(x) && is.null(names(x))) return(paste(x, collapse = "\n"))
    if (is.list(x) && !is.object(x) && any(vapply(x, inherits, NA, c("ag_step_result", "ag_task")))) {
      return(paste(sprintf("## %s\n\n%s", names(x) %ag||% seq_along(x), vapply(x, one, "")),
                   collapse = "\n\n"))
    }
    tryCatch(as.character(jsonlite::toJSON(ag_marked(named(x)), auto_unbox = TRUE, digits = NA, null = "null",
                                           force = FALSE)),
             error = function(e) {
               ag_abort(sprintf(paste("What the step before returned (%s) cannot be written as text for an",
                                      "agent. Put a step before it that returns text."), class(x)[1]),
                        "gr_bad_setting")
             })
  }
  text <- ag_valid_text(one(input))
  if (nchar(text) <= max) return(text)
  paste0(substr(text, 1L, max), sprintf("\n[cut: %d characters in all; %d are shown]", nchar(text), max))
}
