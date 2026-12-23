# agent-run-settings.R: how a run configuration reaches the loop. Every
# setting's default is read from hr_config(), so it is written in one place.

#' The loop's arguments that are a setting as it stands: the argument of
#' ag_loop_ctx(), and the setting it takes. ag_run_ctx() adds those that are
#' worked out from more than one setting.
#' @noRd
.ag_ctx_settings <- c(
  max_output = "model.initial_output_tokens",
  profile = "tools.catalog",
  omit_tools = "tools.omit",
  timeout = "tools.timeout_s",
  observation_cap = "tools.output_tokens",
  strategy = "context.strategy",
  trigger = "context.trigger_fraction",
  keep = "context.keep_fraction",
  recent = "context.keep_recent",
  keep_steps = "context.keep_steps",
  summary_max_output = "context.summary_max_tokens",
  summary_effort = "context.summary_effort",
  max_context = "context.max_tokens",
  feedback_tokens = "tools.feedback_tokens",
  test_filter = "tools.test_filter",
  extra_tools = "tools.extra",
  on_underspecified = "oversight.on_underspecified",
  knowledge_max_tokens = "knowledge.max_tokens",
  effort = "model.effort",
  thinking = "model.thinking",
  thinking_history = "model.thinking_history",
  summary_model = "model.summarizer",
  repair_rounds = "repair.rounds",
  keep_best = "repair.keep_best",
  best_by = "repair.best_by",
  repeat_threshold = "guards.repeat_threshold",
  max_bad = "loop.max_tool_retries",
  continue_truncated = "guards.continue_truncated",
  max_continuations = "guards.max_continuations",
  nudge_empty = "guards.empty_patch",
  search_max_hits = "tools.search_max_hits",
  view_unchanged = "tools.view_unchanged",
  near_budget = "guards.near_budget_fraction")

#' What a configuration that lacks a setting ran with, where that is not
#' today's default. A configuration saved before a setting existed lacks it,
#' and resuming or replaying it must do what the run did: no cap of its own
#' on the context, ignored files left out of the patch, the first prompt
#' texts, no loss of quality for an objective, no instruction files.
#' @noRd
.ag_settings_before <- list(
  context.max_tokens = Inf,
  safety.ignored_files = "flag",
  prompts.set = "2026-12",
  objective.max_quality_loss = 0,
  instructions.files = character(0))

#' One setting of a configuration's `values`: its value, else what applied
#' before the setting existed, else the default hr_config() gives it.
#' @noRd
ag_setting <- function(values, key) {
  v <- values[[key]]
  if (!is.null(v)) return(v)
  if (key %in% names(.ag_settings_before)) return(.ag_settings_before[[key]])
  if (is.null(ag_state$setting_defaults)) ag_state$setting_defaults <- hr_config("laptop")$values
  ag_state$setting_defaults[[key]]
}

#' The arguments of ag_loop_ctx() that are settings as they stand. A setting
#' whose value is NULL is passed as NULL, not left out.
#' @noRd
ag_ctx_settings <- function(values) {
  lapply(.ag_ctx_settings, function(key) ag_setting(values, key))
}
