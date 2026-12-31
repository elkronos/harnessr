#' Inspect a coding task before running it
#'
#' Show what the built-in coding loop can do with a fixed configuration.
#' This reads the task and settings in memory. It does not inspect the
#' repository, resolve a Git reference, read knowledge files, create a
#' sandbox, run tests or contact a model. It takes no client. The provider,
#' state of the repository, isolation and final cost remain unchecked.
#'
#' Both built-in tool sets include shell commands. A command can read and
#' change files even if there is no separate edit tool. Neither tool set
#' provides a read-only run. Turning off automatic patch application controls
#' a separate step after the run.
#'
#' This preview supports the built-in \code{react_min} loop with a fixed
#' actor, the quality objective, the controller off and the default
#' \code{clear_tool_outputs} context strategy. It declines extra tools,
#' automatic profile selection and settings that would require a client to
#' interpret. Use trusted task and configuration objects.
#'
#' The preview lists tool names and checks their registered functions.
#' It does not inspect tool descriptions or validate a sandbox on this
#' computer. Reference tools appear separately in `conditional_tools`
#' because the preview never opens the reference files. Output settings
#' describe what the loop can request before the governor checks a call.
#'
#' For a task with tests and an observed or adaptive repair policy, the
#' `repair` field shows the configured limits, task size and whether the
#' test format can supply counts. Actual failures are unknown until a run.
#'
#' @param task A task from [ag_task()].
#' @param config A configuration from [hr_config()].
#' @param model An explicit actor model as in [ag_run()]. This overrides
#'   \code{model.actor}. Set one of the two to an exact chat model ID.
#' @return An \code{ag_run_preview} list with task and configuration
#'   hashes, the public model ID, requested settings, tools, possible
#'   effects, limits and patch delivery condition. Paths, commands and
#'   task text stay out of the record. Keep it private if inputs are easy
#'   to guess. A preview cannot approve or start a run.
#' @seealso [ag_run()] to make the run, [ag_task()], [hr_config()],
#'   [hr_preview_config()],
#'   `vignette("agent")`, section "A run"
#' @family agent
#' @examples
#' client <- hr_mock_client()
#' task <- ag_task(tempdir(), "Explain the change to the parser.")
#' config <- hr_config("automated", model.actor = "mock-model")
#' ag_run_preview(task, config)
#' length(client$calls())
#' @export
ag_run_preview <- function(task, config, model = NULL) {
  force(task)
  force(config)
  force(model)
  bad <- function(msg) ag_abort(msg, "ag_preview_unsupported")
  if (!identical(attr(task, "class"), "ag_task") || typeof(task) != "list" ||
      !ag_preview_plain(unclass(task))) bad("Use an unchanged task from ag_task().")
  item <- unclass(task)
  if (!ag_is_string(item[["repo"]]) ||
      !identical(item[["hash"]], hr_hash(item[setdiff(names(item), c("repo", "hash"))]))) {
    bad("This task changed. Rebuild it with ag_task().")
  }
  plan <- hr_preview_config(config, model)
  v <- config$values
  if (!identical(v[["loop.kind"]], "react_min") ||
      !identical(ag_state$loops$react_min$fn, ag_loop_react_min) ||
      !identical(v[["verifier.kind"]], "tests") || length(v[["verifier.extra"]]) ||
      length(v[["tools.extra"]])) {
    bad("Use the built-in loop, tests and tools.")
  }
  if (!is.null(v[["scratch.file"]])) ag_scratch_rel(v[["scratch.file"]])
  sandbox <- v[["safety.sandbox"]]
  if (!ag_is_string(sandbox) || !sandbox %in% c("auto", "copy", "container")) {
    bad("Use an automatic, copy or container sandbox setting.")
  }
  choices <- if (sandbox == "auto") c("copy", "container") else sandbox
  builtin <- list(copy = sandbox_copy, container = sandbox_container)
  for (name in choices) {
    if (!identical(ag_state$sandboxes[[name]]$fn, builtin[[name]])) {
      bad("A sandbox implementation has been replaced.")
    }
  }
  flags <- c("safety.network", "safety.apply_patch", "safety.command_allowlist",
             "guards.continue_truncated")
  for (name in flags) ag_check_flag(v[[name]], name)
  ag_check_flag(config$automated, "automated")
  catalog <- v[["tools.catalog"]]
  profiles <- ag_tool_profiles(v[["tools.omit"]])
  if (!ag_is_string(catalog) || !catalog %in% names(profiles)) bad("Unknown tool set.")
  tools <- profiles[[catalog]]
  if (!length(tools)) bad("tools.omit leaves the catalog empty.")
  refs <- length(v[["knowledge.sources"]])
  conditional <- if (refs) vapply(ag_knowledge_tools(), "[[", "", "name") else character(0)
  for (name in c(tools, conditional)) {
    entry <- ag_state$tools[[name]]
    if (!identical(entry$name, name) || !ag_is_builtin_tool(entry) ||
        !identical(attr(entry$tool, "class"), "hr_tool") ||
        !identical(unclass(entry$tool)[["name"]], name)) bad("A built-in tool has been replaced.")
  }
  plan$repair <- ag_repair_settings(item, v)
  tests <- !is.null(item[["test"]])
  hidden <- length(item[["hidden"]]) > 0L
  apply <- v[["safety.apply_patch"]]
  # A cut-off reply with no usable text can raise the next setting.
  # Show the first sequence only. A usable answer can reset the counter.
  n <- v[["guards.max_continuations"]]
  if (!is.numeric(n) || length(n) != 1L || !is.finite(n) || !n %in% 0:5) {
    bad("Use a continuation limit between zero and five.")
  }
  n <- if (v[["guards.continue_truncated"]]) {
    min(n, plan$limits$max_calls - 1, plan$limits$max_steps - 1)
  } else 0L
  retry <- pmin(plan$initial_output * 2^seq_len(n), plan$model_output)
  retry <- unique(retry[retry > plan$initial_output])
  structure(c(plan, list(task = item$hash, location = hr_hash(item$repo),
                          revision_checked = FALSE, destination = "unknown",
                          retry_output = retry, estimate_usd = NA_real_,
                          automated = config$automated, sandbox = sandbox,
                          network_requested = v[["safety.network"]], tools = tools,
                          conditional_tools = conditional, knowledge_inputs = refs,
                          instructions = length(v[["instructions.files"]]),
                          command_allowlist = v[["safety.command_allowlist"]],
                          can_run_commands = "bash" %in% tools, read_only = FALSE,
                          has_tests = tests, has_hidden_tests = tests && hidden,
                          may_remove_replaced_files = hidden && identical(item$replaced, "remove"),
                          apply_requested = apply, apply_after_pass = tests && apply)),
            class = "ag_run_preview")
}

#' @noRd
ag_preview_plain <- function(x) {
  if (is.null(x)) return(TRUE)
  if (is.object(x) || !is.null(dim(x))) return(FALSE)
  if (typeof(x) != "list") {
    return(is.null(attributes(x)) && typeof(x) %in% c("logical", "integer", "double", "character"))
  }
  if (!length(x)) return(is.null(attributes(x)))
  identical(names(attributes(x)), "names") && !anyNA(names(x)) &&
    all(nzchar(names(x))) && !anyDuplicated(names(x)) && all(vapply(x, ag_preview_plain, logical(1)))
}

#' @export
print.ag_run_preview <- function(x, ...) {
  effort <- x$effort %ag||% "omitted"
  cat(sprintf("Actor %s from %s, effort %s. Provider unchecked.\n", x$model, x$model_from, effort))
  if (!x$actor_allowed) cat("The session blocks this actor.\n")
  # A reasoning model is sent at least what the first request is raised to.
  tokens <- function(asked) {
    sent <- pmax(asked, x$sent_output %ag||% x$initial_output)
    ifelse(sent > asked, sprintf("%.0f (sent as %.0f)", asked, sent), sprintf("%.0f", asked))
  }
  cat(sprintf("Initial output setting %s tokens.\n", tokens(x$initial_output)))
  if (length(x$retry_output)) {
    cat(sprintf("After empty cut-off replies the first retries can request %s tokens, subject to limits.\n",
                paste(tokens(x$retry_output), collapse = ", ")))
  }
  if (!is.null(x$output_ceiling)) {
    cat(sprintf("The session refuses requests above %.0f output tokens.\n", x$output_ceiling))
  }
  if (!is.null(x[["repair"]])) {
    r <- x$repair
    cap <- if (!r$patience) "automatic (1 or 2)" else as.character(r$patience)
    if (r$rounds == 0L) {
      cat("Repair decisions are inactive. No repair rounds allowed.\n")
    } else if (!r$counts) {
      cat("Repair decisions are inactive. Exit codes alone cannot identify repeated failures.\n")
    } else {
      cat(sprintf("Repair policy %s. At most %d repairs. Repeat limit %s.\n",
                  r$policy, r$rounds, cap))
    }
    if (r$counts && r$proposals && r$policy == "adaptive" && r$rounds > 0L) {
      cat("The actor can suggest a difficulty and a visible test count to track.\n")
    }
  }
  if (x$can_run_commands) cat("Shell commands can read and change files. This run cannot be read-only.\n")
  cat("The actor may receive the task, code, instructions, tool output and visible test results.\n")
  if (x$knowledge_inputs) cat("The actor may also receive text from eligible reference files.\n")
  cat(sprintf("Sandbox setting %s. Isolation and repository revision unchecked.\n", x$sandbox))
  if (x$may_remove_replaced_files) {
    cat("Setup can remove files in the sandbox that hidden tests replace.\n")
  }
  if (!x$has_tests) cat("No test command. The task cannot pass or apply a patch automatically.\n")
  else if (x$apply_after_pass) cat("A passing run can apply a nonempty patch to the original repository.\n")
  else cat("Automatic patch application is off.\n")
  amount <- ag_usd_text(x$limits$max_cost_usd, digits = 15L)
  cat(sprintf("Configured budget of %s US dollars and %.0f calls. Total cost unknown.\n",
              amount, x$limits$max_calls))
  if (!x$price_known) {
    cat("Price missing. A real run stops by default because it cannot enforce the dollar limit.\n")
  }
  cat("Nothing started or approved.\n")
  invisible(x)
}
