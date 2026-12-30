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
#' [hr_chain()]. Each agent can have its own model, tools and limits.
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
#' A coding agent always starts from its task's commit. It reads an earlier
#' agent's patch, and does not start with it applied. It is never given a
#' task's hidden tests, and `passed` says nothing about them.
#'
#' @section Limits:
#' `max_usd` holds each time the step runs, and so do the caps of `config`. In a
#' flow a coding agent also gets no more than the flow has left, and what it used
#' is counted there. A flow with an agent needs `max_usd` of its own. In a chain,
#' the step's own limits and those of the benchmark hold it.
#'
#' A coding agent whose model has no registered price is refused, since a limit
#' in dollars could not hold it. One that replies from a cache replays an
#' earlier run whose requests were the same.
#'
#' @param name The step's name.
#' @param job What the agent is to do, one string.
#' @param model The agent's model, or `NULL` for the client's own.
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
#' @param max_input_chars The most characters given to the agent from the steps
#'   before it.
#' @param version The step's version, one string.
#' @return A step (see [hr_step()]). It returns an object of class
#'   `ag_step_result`, a list of `name`, `text` (the agent's reply), `status` (as
#'   [ag_run()] and [hr_tool_loop()] name it), `passed` (whether a coding agent's
#'   tests passed; `NA` for others), `patch` and `run_dir` (for a coding agent)
#'   and `spent_usd`. A request that failed or was refused is an error of class
#'   `ag_step_failed`.
#' @seealso [hr_flow()], [hr_node()], [ag_run()], [hr_tool_loop()]
#' @family agent
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) {
#'   if (grepl("Review", m[[1]]$content)) "APPROVED" else "Revenue rose to 45.2 million."
#' })
#' flow <- hr_flow(
#'   writer = ag_step("writer", "Write one sentence about revenue."),
#'   reviewer = ag_step("reviewer", "Review the sentence. Say APPROVED or what is wrong."),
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
                    max_input_chars = 50000L, version = "0.0.1") {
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
  } else if (!is.null(task) || !is.null(run_dir)) {
    ag_abort("`task` and `run_dir` are for a coding agent: give `config` too.", "gr_bad_setting")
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
  fixed <- list(kind = kind, config = if (!is.null(config)) hr_config_hash(config),
                tools = lapply(tools, `[[`, "tool"),
                client = if (is.list(client)) list(client[["api"]], client[["base_url"]], client[["model"]]))
  # In an environment, which a step's fingerprint does not look into: a new
  # folder, or the same client made again, is the same step.
  own <- list2env(list(client = client, run_dir = run_dir), parent = emptyenv())
  schema <- hr_schema(
    hr_param("job", "string", required = TRUE, help = "What the agent is to do."),
    hr_param("model", "string", help = "The agent's model."),
    hr_param("max_usd", "number", default = 1, min = 0, help = "The most one run of the step may spend."),
    hr_param("max_steps", "integer", default = 8L, min = 1, max = 1000,
             help = "The most requests an agent with tools may make."),
    hr_param("max_input_chars", "integer", default = 50000L, min = 100, max = 10000000,
             help = "The most characters given from the steps before."))
  build <- function(p) {
    function(input, ctx) {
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
      if (kind == "coding") return(ag_step_coding(agent, config, task, own$run_dir, input, ctx))
      ag_step_asking(agent, tools, input, ctx)
    }
  }
  step <- hr_step(name, build = build, params = c(given, fixed), schema = schema, version = version)
  class(step) <- c("ag_step", "hr_step_agent", class(step))
  step
}

#' @export
print.ag_step_result <- function(x, ...) {
  cat(sprintf("<ag_step_result> %s: %s, %s US dollars\n", x$name, x$status,
              if (is.na(x$spent_usd)) "unknown" else format(round(x$spent_usd, 4), scientific = FALSE)))
  if (nzchar(x$text)) cat(strtrim(x$text, 500L), "\n", sep = "")
  if (nzchar(x$patch %ag||% "")) cat(sprintf("  patch: %d line(s)\n", length(strsplit(x$patch, "\n")[[1]])))
  invisible(x)
}

#' What an agent step returns.
#' @noRd
ag_step_result <- function(agent, text, status, spent, passed = NA, patch = NULL, run_dir = NULL) {
  structure(list(name = agent$name, text = paste(as.character(text), collapse = "\n"),
                 status = status, passed = passed, patch = patch, run_dir = run_dir,
                 spent_usd = spent), class = "ag_step_result")
}

#' An agent that answers, with tools to look things up or without. It sends
#' its requests on a trace of its own, held to the step's limit and to what the
#' run has left, which is then added to the run's.
#' @noRd
ag_step_asking <- function(agent, tools, input, ctx) {
  p <- agent$p
  gov <- if (is.function(ctx$left)) ctx$left()$governor else hr_governor()
  gov$max_cost_usd <- min(gov$max_cost_usd %ag||% Inf, p$max_usd)
  tr <- hr_trace(governor = gov, purpose = "agent step")
  tr$draw_index <- ctx$trace$draw_index
  on.exit(if (is.function(ctx$add_trace)) ctx$add_trace(tr))
  text <- ag_step_input(input, p$max_input_chars)
  messages <- list(list(role = "system", content = hr_data_framing(p$job)),
                   list(role = "user", content = if (nzchar(text)) text else "Begin."))
  if (is.null(tools)) {
    res <- hr_call(agent$client, messages, model = p$model, trace = tr, label = agent$name)
    status <- if (!isTRUE(res$ok)) "failed" else if (isTRUE(res$incomplete)) "cut_off" else "answered"
  } else {
    res <- hr_tool_loop(agent$client, messages, tools, model = p$model, max_steps = p$max_steps,
                        max_usd = p$max_usd, trace = tr, label = agent$name)
    status <- res$stop
  }
  if (!status %in% c("answered", "cut_off")) {
    why <- res$error %ag||% NA_character_
    ag_step_fail(agent$name, if (is.na(why)) paste("it stopped at its limit on", status) else why)
  }
  ag_step_result(agent, res$text, status, tr$spent_usd %ag||% 0)
}

#' A coding agent: one ag_run() of the task, from its commit, with no more than
#' the run has left.
#' @noRd
ag_step_coding <- function(agent, config, task, run_dir, input, ctx) {
  p <- agent$p
  found <- if (is.function(task)) task(input, ctx) else
    if (inherits(input, "ag_task")) input else ctx$item
  if (!inherits(found, "ag_task")) {
    ag_abort(sprintf(paste("Agent step '%s' has no task: give `task`, a function that returns an",
                           "ag_task(), or give the flow one as its item."), agent$name), "gr_bad_setting")
  }
  left <- if (is.function(ctx$left)) ctx$left() else list(usd = Inf, calls = Inf, tokens = Inf)
  asker <- list(client = agent$client, model = p$model %ag||% ag_client_model(agent$client))
  allowed <- left$governor$allowed_models
  if (!is.null(allowed) && !isTRUE(asker$model %in% allowed)) {
    ag_step_fail(agent$name, "its model is not one the run allows")
  }
  most <- c(budget.max_usd = min(p$max_usd, left$usd), budget.max_calls = left$calls,
            budget.max_tokens = left$tokens)
  for (k in names(most)) {
    config$values[[k]] <- min(config$values[[k]] %ag||% Inf, most[[k]])
    if (config$values[[k]] <= 0) ag_step_fail(agent$name, "the run has nothing left to spend")
  }
  # Named as given, so a profile chosen for the task cannot put them back.
  config$given <- union(config$given, names(most))
  ag_arm_priced(asker, config, "step")
  text <- if (inherits(input, "ag_task")) "" else ag_step_input(input, p$max_input_chars)
  own <- ag_swarm_part_task(found, found$id, list(
    prompt = paste0(p$job, "\n\n# The task\n\n", found$prompt,
                    if (nzchar(text)) paste0("\n\n", hr_data_framing(), "\n\n", text)),
    test = found$test, test_parse = found$test_parse %ag||% "testthat"))
  if (is.null(run_dir)) run_dir <- ctx$temp_dir %ag||% tempdir()
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  dir <- tempfile(paste0(gsub("[^A-Za-z0-9_-]", "-", agent$name), "-"), tmpdir = run_dir)
  # Added whether the run ends or fails, from what it saved.
  on.exit(if (is.function(ctx$add_trace)) {
    for (f in list.files(dir, "^trace(-resume-[0-9]+)?[.]json$", full.names = TRUE)) ctx$add_trace(hr_trace_read(f))
  })
  res <- ag_run(own, agent$client, config, model = p$model, run_dir = dir)
  ag_step_result(agent, res$final_text %ag||% "", res$status, res$spent_usd,
                 passed = identical(res$status, "passed"), patch = res$patch, run_dir = res$run_dir)
}

#' @noRd
ag_step_fail <- function(name, why) {
  ag_abort(sprintf("Agent step '%s' did not finish: %s.", name, sub("[.]$", "", why)), "ag_step_failed")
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
    tryCatch(as.character(jsonlite::toJSON(named(x), auto_unbox = TRUE, digits = NA, null = "null",
                                           force = FALSE)),
             error = function(e) {
               ag_abort(sprintf(paste("What the step before returned (%s) cannot be written as text for an",
                                      "agent. Put a step before it that returns text."), class(x)[1]),
                        "gr_bad_setting")
             })
  }
  text <- one(input)
  if (nchar(text) <= max) return(text)
  paste0(substr(text, 1L, max), sprintf("\n[cut: %d characters in all; %d are shown]", nchar(text), max))
}
