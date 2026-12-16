# agent-cards.R: the cards of the agent layer's built-in tools and loop.
# Each card says what the module is for, when it acts, what it may change,
# the typed events recorded about it and the setting that switches it. The
# tools are offered through tools.catalog, or through their own settings;
# the loop through loop.kind. Cards are attached with hr_set_module_card(),
# a core export, after the modules are registered.

#' A card for one of the built-in tools. The loop records a `tool` event
#' for every call.
#' @noRd
ag_tool_card <- function(purpose, effect, switch, default, untrusted_input = TRUE,
                         changes_requests = FALSE, out_of_scope = NA_character_,
                         switch_values = character(0), requires = character(0)) {
  hr_card(purpose = purpose, trigger = "model", effect = effect,
          changes_requests = changes_requests, extra_calls = FALSE, events = "tool",
          switch = switch, default = default, out_of_scope = out_of_scope,
          indicators = c("status", "seconds"), untrusted_input = untrusted_input,
          revalidate_on_model_change = FALSE, switch_values = switch_values,
          requires = requires)
}

#' Attach the cards of the built-in tools and loop, run by .onLoad().
#' @noRd
register_builtin_agent_cards <- function() {
  cat_sw <- "tools.catalog"
  set <- function(kind, name, card) {
    # A tool of the catalog is on in the tool sets that hold it.
    if (identical(card$switch, cat_sw)) {
      profiles <- ag_tool_profiles()
      card$switch_values <- names(profiles)[vapply(profiles, function(p) name %in% p, logical(1))]
    }
    hr_set_module_card(kind, name, card)
  }
  set("tool", "bash", ag_tool_card(
    "Runs a shell command in the workspace, with no network, and returns its exit code and output.",
    "changes_state", cat_sw, "on",
    out_of_scope = "Network access; commands outside the workspace."))
  set("tool", "search", ag_tool_card(
    "Searches the workspace's text files for a string or a regular expression.",
    "read_only", cat_sw, "on"))
  set("tool", "view", ag_tool_card(
    "Shows a file's numbered lines, or a folder's entries.",
    "read_only", cat_sw, "on"))
  set("tool", "edit", ag_tool_card(
    "Replaces one exact string in a file of the workspace.",
    "changes_state", cat_sw, "on",
    out_of_scope = "Protected files, such as the task's tests."))
  set("tool", "create", ag_tool_card(
    "Writes a new file in the workspace; an existing file is not replaced.",
    "changes_state", cat_sw, "on",
    out_of_scope = "Replacing an existing file."))
  set("tool", "run_tests", ag_tool_card(
    "Runs the task's visible tests and returns the verdict and a digest of the output.",
    "read_only", cat_sw, "on",
    out_of_scope = "Hidden tests: they run only at the gate, and their output never reaches the model."))
  set("tool", "set_parameter", ag_tool_card(
    "Lets the model change a setting within the bounds a person gave, with a reason.",
    "changes_state", "params.model_may_set", "off", untrusted_input = FALSE,
    changes_requests = TRUE, requires = "params.model_bounds",
    out_of_scope = "Caps and safety settings; settings a person did not list."))
  set("tool", "search_knowledge", ag_tool_card(
    "Searches the reference material a person provided, read-only.",
    "read_only", "knowledge.sources", "off", changes_requests = TRUE, switch_values = "*"))
  set("tool", "read_knowledge", ag_tool_card(
    "Reads a file of the reference material a person provided, in parts.",
    "read_only", "knowledge.sources", "off", changes_requests = TRUE, switch_values = "*"))
  set("loop", "react_min", hr_card(
    purpose = paste("Calls tools until the model finishes, then runs the test gate and the",
                    "repair rounds; the hidden tests, if any, decide the run."),
    trigger = "always", effect = "changes_state", changes_requests = FALSE,
    extra_calls = FALSE,
    events = c("tool", "policy", "compaction", "cap", "guard", "checkpoint", "parameter",
               "repair"),
    switch = "loop.kind", default = "on",
    indicators = c("steps", "rounds", "stop_reason", "failure_kind"),
    untrusted_input = TRUE, uses_hidden_tests = TRUE, revalidate_on_model_change = TRUE,
    evidence = "The only loop, and the default."))
  invisible(NULL)
}
