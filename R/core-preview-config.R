#' Inspect a fixed actor and the limits on a fresh run
#'
#' Read the effective values of a configuration without choosing a profile,
#' opening files, running a tool or calling a client. This supports a fixed
#' actor and the built-in \code{clear_tool_outputs} context strategy.
#' The session can restrict the model and output, even when the run sets
#' all five budget limits. The governor checks the output of each assembled
#' request. A smaller session ceiling does not resize the request.
#' A reasoning model is sent at least \code{hr_options("reasoning_floor")}
#' output tokens, so \code{sent_output} can be above \code{initial_output}.
#' The ceiling is checked against what is sent.
#'
#' A configuration it cannot preview stops with an error of class
#' `hr_preview_unsupported`.
#'
#' @param config A trusted [hr_config()] with all caps on, the controller
#'   off, the quality objective and automatic thinking settings.
#' @param model Optional actor override. Give it when the configuration does not
#'   set `model.actor`: without either, the call stops.
#' @return A list with `format`, `config` (the hash), `role`, `model`,
#'   `model_from`, `effort`, `switch`, `initial_output`, `sent_output`,
#'   `model_output`, `price_known`, `as_of`, `settings` (a hash), `limits`
#'   (`max_steps`, `max_calls`, `max_tokens_total`, `max_cost_usd`,
#'   `max_wall_clock_s`), `output_ceiling`, `actor_allowed`, `reserve_calls` and
#'   `reserve_usd`.
#'
#'   The list holds the configuration hash, actor settings, limits from
#'   [hr_config_governor()], the session model decision and output ceiling,
#'   and the amounts held for a closing request. The model ID is visible.
#'   This checks declarations only. It makes no reservation or admission
#'   decision. The actual prompt may leave less room for a reply.
#' @seealso [ag_run_preview()]
#' @examples
#' client <- hr_mock_client()
#' settings <- hr_preview_config(hr_config("automated"), model = "mock-model")
#' settings$limits
#' @export
hr_preview_config <- function(config, model = NULL) {
  force(config)
  force(model)
  bad <- function(msg) gr_abort(msg, class = "hr_preview_unsupported")
  if (!identical(attr(config, "class"), "hr_config") || typeof(config) != "list" ||
      !preview_config_data(unclass(config)) || !identical(config$version, .hr_config_version)) {
    bad("Use a current configuration from hr_config() with plain settings.")
  }
  v <- config$values
  if (!identical(v[["controller.mode"]], "off") || !identical(v[["objective.goal"]], "quality") ||
      !identical(v[["model.thinking"]], "auto") || !isFALSE(v[["params.model_may_set"]])) {
    bad("Use a fixed actor without automatic profile or parameter changes.")
  }
  if (!identical(v[["context.strategy"]], "clear_tool_outputs") ||
      !identical(registry_get("context_strategy", "clear_tool_outputs",
                              expected_get = context_registry)$fn, context_clear_tool_outputs)) {
    bad("Use the built-in clear_tool_outputs context strategy.")
  }
  actor <- model %||% v[["model.actor"]]
  if (!is.null(attributes(actor)) || !is_nonblank(actor) ||
      !grepl("^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}\\z", actor, perl = TRUE) || is.null(model_exact(actor))) {
    bad("Choose an exact actor with model or model.actor.")
  }
  info <- hr_model_info(actor)
  effort <- v[["model.effort"]]
  if (identical(effort, "provider_default")) effort <- NULL
  initial <- v[["model.initial_output_tokens"]] %||% info$max_output
  call <- hr_preview_call(actor, initial, effort)
  gov <- hr_config_governor(config)
  caps <- gov[c("max_steps", "max_calls", "max_tokens_total", "max_cost_usd", "max_wall_clock_s")]
  cap <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0
  if (length(config$caps_off) || !all(vapply(caps, cap, logical(1)))) {
    bad("This preview needs all five spending and run limits.")
  }
  list(format = 1L, config = hr_config_hash(config), role = "actor",
       model = call$model, model_from = if (is.null(model)) "model.actor" else "model",
       effort = call$effort, switch = FALSE, initial_output = call$max_output,
       sent_output = call$sent_max_output,
       model_output = info$max_output, price_known = call$priced, as_of = call$as_of,
       settings = call$settings, limits = caps, output_ceiling = finite_limit(gov$max_output_tokens),
       actor_allowed = is.null(gov$allowed_models) || actor %in% gov$allowed_models,
       reserve_calls = gov$reserve_calls %||% 0, reserve_usd = gov$reserve_usd %||% 0)
}

#' @noRd
preview_config_data <- function(x) {
  if (is.null(x)) return(TRUE)
  if (is.object(x) || !is.null(dim(x))) return(FALSE)
  if (typeof(x) != "list") {
    return(is.null(attributes(x)) && typeof(x) %in% c("logical", "integer", "double", "character"))
  }
  if (!length(x)) return(is.null(attributes(x)))
  identical(names(attributes(x)), "names") && !anyNA(names(x)) &&
    all(nzchar(names(x))) && !anyDuplicated(names(x)) && all(vapply(x, preview_config_data, logical(1)))
}
