# core-run-config.R: one versioned run configuration with profiles and a hash.
#
# A run configuration holds every setting of a harness run in one object:
# its value, where the default comes from (evidence with a basis and a
# confidence), and who may change it. It is built from a schema of
# hr_param()s, so validation, bounds and the tighten-only rule are the
# schema's. Nothing in the package reads a configuration unless a function
# is handed one, so existing calls behave as before.

#' The version of the configuration schema. A change to a parameter's name,
#' type, default or meaning changes it.
#' @noRd
.hr_config_version <- "0.3"

#' Evidence for a configuration default, with its basis and confidence.
#' @noRd
ev_config <- function(status, source, basis, confidence = "low") {
  list(status = status, source = source, basis = basis, confidence = confidence)
}

#' Build the configuration schema: each parameter with its section (the part of
#' the name before the dot), its starting value and the evidence for it.
#' Starting values follow common practice in coding agents; a value with no
#' common practice is a guess, labelled as one.
#' @noRd
config_schema_build <- function() hr_schema(
  # Model choices. NULL means the client's own model.
  hr_param("model.actor", "string", default = NULL,
           help = "The model that runs the loop; NULL uses the client's model.",
           evidence = ev_config("untested", "a choice: the client's own model", "inferred")),
  hr_param("model.summarizer", "string", default = NULL,
           help = "The model that writes summaries; NULL uses the actor's model.",
           evidence = ev_config("cited",
                                "common practice: the actor's model unless one is set",
                                "inferred")),
  hr_param("model.effort", "enum",
           choices = c("provider_default", "none", "minimal", "low", "medium", "high",
                       "xhigh", "max"),
           resolve = config_resolve_effort,
           help = paste("Reasoning effort the actor's requests ask for. provider_default sends",
                        "none, so requests are as they were; a reasoning model only, and",
                        "only a level the model's registry entry lists, where it lists any.",
                        "A level not among the choices is kept with a warning, since a",
                        "provider can add levels."),
           evidence = ev_config("cited",
                                "common practice; the effect of effort depends on the model, so none is sent by default",
                                "inferred")),
  hr_param("model.thinking", "enum", choices = c("auto", "on", "off"),
           help = paste("Whether the actor's requests ask for thinking: auto sends nothing, on",
                        "asks for adaptive thinking, off turns it off. Read by the Messages",
                        "API; other APIs take model.effort only."),
           evidence = ev_config("cited",
                                "common practice; auto leaves the API's default",
                                "inferred")),
  hr_param("model.thinking_history", "enum", choices = c("keep", "drop"),
           help = paste("Whether the actor's reasoning goes back to it with each tool result:",
                        "keep sends it as the Messages API asks, drop leaves it out, so a study",
                        "can measure what it is worth. Other APIs carry none."),
           evidence = ev_config("cited",
                                paste("the Messages API documentation: without the thinking blocks",
                                      "the model loses the reasoning that led to its calls"),
                                "inferred")),
  hr_param("model.initial_output_tokens", "integer", default = NULL, min = 1,
           max = .Machine$integer.max,
           resolve = function(value, param, params) {
             if (is.null(value)) return(NULL)
             if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
                 value < 1 || value > param$max || value != floor(value)) {
               gr_abort("Use a positive integer for model.initial_output_tokens.",
                        class = "gr_bad_setting")
             }
             as.integer(value)
           },
           help = paste("How many reply tokens to reserve per step. NULL uses the model's",
                        "limit. The truncation guard can raise this amount on a retry,",
                        "up to that limit. The run's spending caps still apply."),
           evidence = ev_config("untested", "Use the provider limit unless the user sets a smaller reservation.",
                                "practice")),
  # The loop.
  hr_param("loop.kind", "enum", choices = "react_min",
           resolve = config_resolve_module("loop"),
           help = paste("The control loop: one model-directed tool loop, or the name of a",
                        "loop registered with hr_register(\"loop\", ...)."),
           evidence = ev_config("cited", "common practice: a minimal tool loop", "inferred")),
  hr_param("loop.max_tool_retries", "integer", default = 3L, min = 0, max = 10,
           help = paste("Malformed tool calls in a row before the run stops. 0 stops at the",
                        "first, as 1 does; a well-formed call never stops the run this way."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("loop.trace_save", "enum", choices = c("throttled", "every_step", "end"),
           help = paste("When the trace is written to the run folder: throttled = with the",
                        "checkpoint after a step, unless the last write took more than 0.05",
                        "seconds and more than 2% of the time since it, and at the end;",
                        "every_step = with every checkpoint, which rewrites the whole trace",
                        "each step; end = at the end only, so a run that is killed leaves no",
                        "trace (the rule before the key existed). The time a write takes is",
                        "not counted in the run's seconds."),
           evidence = ev_config("untested",
                                paste("guess: a killed run should leave its trace, at a cost",
                                      "that stays a small share of the run's time"),
                                "guess")),
  hr_param("loop.auto_resume", "integer", default = 0L, min = 0, max = 3,
           help = paste("How many times a run resumes by itself from its checkpoint after a",
                        "failure that may pass: a provider error worth asking again, or an",
                        "error of the sandbox. The caps cover all of it together. 0 leaves",
                        "resuming to a person."),
           evidence = ev_config("untested",
                                paste("guess: a run that lost its provider can often finish from",
                                      "its checkpoint"),
                                "guess")),
  # Tools.
  hr_param("tools.catalog", "enum", choices = c("bash_plus_atomic", "bash_only"),
           help = "The tools the model may call.",
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("tools.omit", "string_vector", default = character(0), who = "locked",
           help = "Built-in tools to leave out of the selected catalog. Keep at least one.",
           evidence = ev_config("untested", "offer the full catalog unless restricted", "guess")),
  hr_param("tools.extra", "string_vector", default = character(0),
           help = paste0("Registered read-only tools to offer beyond the catalog, by name: ",
                         "tools another layer or package adds with hr_register(\"tool\", ...)."),
           evidence = ev_config("untested", paste0("none offered by default; a tool is offered ",
                                                   "only after an experiment arm shows it helps"),
                                "guess")),
  hr_param("tools.test_filter", "boolean", default = FALSE,
           help = paste0("Whether run_tests takes a `filter`, so the model can run only the ",
                         "tests that cover a change, and is told it can."),
           evidence = ev_config("untested",
                                "guess: off until an experiment arm shows it helps",
                                "guess")),
  hr_param("tools.view_unchanged", "boolean", default = FALSE,
           help = paste0("Whether view, asked again for the same lines of a file that has not ",
                         "changed, says so in one line instead of repeating them. Asked a ",
                         "third time, it shows them."),
           evidence = ev_config("untested",
                                "guess: off until an experiment arm shows it helps",
                                "guess")),
  hr_param("tools.output_tokens", "integer", default = 2000L, min = 200, max = 1e5,
           help = "Tokens of a tool's output kept inline, head and tail; the rest goes to a file.",
           evidence = ev_config("cited", "common practice", "tested")),
  hr_param("tools.feedback_tokens", "integer", default = 500L, min = 25, max = 20000,
           help = "Tokens of a failed test run's output a repair round is shown, at most.",
           evidence = ev_config("untested", "guess, as before", "guess")),
  hr_param("tools.search_max_hits", "integer", default = 100L, min = 1, max = 10000,
           help = "Matching lines the search tool returns before it says there are more.",
           evidence = ev_config("untested", "guess, the value fixed in the code before 0.2",
                                "guess")),
  hr_param("tools.timeout_s", "number", default = 300, min = 1, max = 86400,
           help = "Seconds a single tool call may run, a day (86400) at most.",
           evidence = ev_config("untested", "guess, checked by the cap-hit rate in calibration",
                                "guess")),
  # Context.
  hr_param("context.strategy", "enum",
           choices = c("clear_tool_outputs", "clear_then_summary", "state_snapshot", "none"),
           resolve = config_resolve_module("context_strategy"),
           help = paste("How old context is cut when the window fills: one of the choices,",
                        "or the name of a strategy registered with",
                        "hr_register(\"context_strategy\", ...) that works on messages."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("context.trigger_fraction", "number", default = 0.7, min = 0.5, max = 0.95,
           who = "llm_within_bounds",
           help = paste("Share of the model's window at which the harness compacts. A model",
                        "may change it during a run only within params.model_bounds."),
           evidence = ev_config("untested", "guess", "guess")),
  hr_param("context.max_tokens", "number", default = 240000, min = 4000, max = Inf,
           resolve = config_resolve_window,
           help = paste0("Most tokens the conversation is planned for, whatever the window: ",
                         "compaction triggers at its trigger share. \"window\" (or Inf) ",
                         "plans for the model's whole window: the measured effective window ",
                         "when there is one, else the listed window, less the reply. ",
                         "At least 4000: a smaller value is raised to it. A model ",
                         "whose window is smaller gets its window less the reply. The ",
                         "default budget.max_tokens can end a run before its prompt ",
                         "gets this far: see that setting."),
           evidence = ev_config("untested",
                                paste("common practice: at the default trigger share,",
                                      "compaction starts near 168,000 tokens, close to where",
                                      "widely used coding agents compact"),
                                "guess")),
  hr_param("context.keep_fraction", "number", default = 0.5, min = 0.1, max = 0.95,
           help = paste("Share of the planned window a compaction cuts down to. Above",
                        "context.trigger_fraction it is used as that share."),
           evidence = ev_config("untested", "guess", "guess")),
  hr_param("context.keep_recent", "integer", default = 4L, min = 0, max = 1000,
           help = "The newest messages a compaction never cuts.",
           evidence = ev_config("untested", "guess", "guess")),
  hr_param("context.keep_steps", "integer", default = 0L, min = 0, max = 100,
           help = paste("The newest whole steps (a reply and its tool results) a compaction",
                        "never cuts. The larger of this and context.keep_recent applies; 0",
                        "counts messages only."),
           evidence = ev_config("untested",
                                paste("keeping the last two whole steps cut re-reading in one",
                                      "study; the best number depended on the agent"),
                                "guess")),
  hr_param("context.summary_max_tokens", "integer", default = NULL, min = 100, max = 1e5,
           resolve = config_resolve_optional_whole,
           help = paste("Most tokens a compaction summary may take; NULL is the client's own",
                        "cap. A summary cut off there is not used."),
           evidence = ev_config("untested", "the client's cap, as before", "guess")),
  hr_param("context.summary_effort", "enum",
           choices = c("provider_default", "none", "minimal", "low", "medium", "high",
                       "xhigh", "max"),
           resolve = config_resolve_effort,
           help = "Reasoning effort a compaction summary is asked for, as model.effort.",
           evidence = ev_config("untested", "sends none, as before", "guess")),
  hr_param("context.restate_task", "boolean", default = TRUE, who = "locked",
           help = paste("Repeat the original task alongside hard constraints after compaction.",
                        "Turning this off still repeats the rule about tests."),
           evidence = ev_config("untested", "repeat the task as before", "guess")),
  hr_param("context.restate_constraints", "boolean", default = TRUE, tighten_only = "higher",
           help = paste("Whether hard constraints are restated after compaction. Tighten-only:",
                        "an automated run cannot switch it off."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("prompts.set", "string", default = "2026-12.2",
           help = paste("The wording of an agent run's own messages: a set that ships or one",
                        "registered with ag_prompt_set(). run.json records the set and a hash",
                        "of its texts. \"2026-12\" is the wording up to 0.8.0."),
           evidence = ev_config("untested",
                                paste("the sentences describe the sandbox as it is; how much the",
                                      "wording changes results is not measured"),
                                "guess")),
  # Acceptance and repair.
  hr_param("verifier.kind", "enum", choices = "tests", resolve = config_resolve_verifier,
           help = paste("What accepts a result: the project's tests. The name of a verifier you",
                        "registered adds it to them: a result must then pass the tests and that",
                        "verifier. Nothing takes the tests' place."),
           evidence = ev_config("cited",
                                "common practice: the repository's own tests",
                                "inferred")),
  hr_param("verifier.extra", "string_vector", default = character(0),
           resolve = config_resolve_verifiers,
           help = paste("Verifiers you registered that look at the finished patch and give an",
                        "opinion. It is recorded and changes nothing: not the result, and not",
                        "what the model sees."),
           evidence = ev_config("cited", "model reviewers pass many wrong patches, so they advise",
                                "inferred")),
  hr_param("verifier.baseline", "boolean", default = FALSE,
           help = paste("Whether the tests that decide the run (hidden tests when the task has",
                        "them) run once on the untouched workspace before the model starts.",
                        "Hidden tests that already pass mark the task invalid. Off by default:",
                        "ag_task_set_verify() checks mined tasks once, and this costs a test run",
                        "per run."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("repair.rounds", "integer", default = 3L, min = 0, max = 5,
           help = "Repair rounds after a failed test run.",
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("repair.policy", "enum", choices = c("fixed", "observe", "adaptive"), who = "locked",
           help = paste("Keep the fixed repair limit, observe what an adaptive rule would do,",
                        "or use it to stop repeated visible failures on an unchanged patch.",
                        "All three modes respect repair.rounds and the final test gate."),
           evidence = ev_config("untested", "compare with fixed rounds on the same tasks", "guess")),
  hr_param("repair.patience", "integer", default = 0L, min = 0, max = 5, who = "locked",
           help = paste("Consecutive exact repeats before stopping under adaptive repair.",
                        "Zero lets the harness choose one or two repeats from the first visible result."),
           evidence = ev_config("untested", "depends on the task and model", "guess")),
  hr_param("repair.proposals", "boolean", default = FALSE, who = "locked",
           help = paste("Accept a difficulty estimate and a preferred test count from the actor.",
                        "Only adaptive mode requests the proposal. It cannot raise a limit."),
           evidence = ev_config("untested", "an optional forecast checked against visible tests", "guess")),
  hr_param("repair.strategy", "enum", choices = c("continue", "fresh"),
           help = paste("How a repair round starts: continue = the conversation and the changes",
                        "go on; fresh = the workspace goes back to its starting commit and a new",
                        "conversation begins from the task and a brief of what was tried."),
           evidence = ev_config("untested",
                                paste("continue is what repair did before the key existed;",
                                      "the two have not been compared here"),
                                "guess")),
  hr_param("repair.keep_best", "boolean", default = TRUE,
           help = "Whether the best candidate is kept when repair runs out.",
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("repair.best_by", "enum", choices = c("passed", "fails"),
           help = paste("How attempts are ranked when repair runs out: passed = most passed",
                        "expectations, then fewest failed, the later attempt on a tie;",
                        "fails = fewest failed alone, the earliest on a tie (the rule before",
                        "the key existed)."),
           evidence = ev_config("untested",
                                paste("guess: passed expectations tell code that runs from",
                                      "code that throws in every test"),
                                "guess")),
  # Guards.
  hr_param("guards.repeat_threshold", "integer", default = 3L, min = 2, max = 20,
           help = paste("Identical tool calls in a row before the model is warned. It is",
                        "warned once in a run: after the warning, that many identical calls",
                        "in a row, of the same call or of another, stop the run with status",
                        "guard."),
           evidence = ev_config("untested", "guess", "guess")),
  hr_param("guards.near_budget_fraction", "number", default = 0.9, min = 0.5, max = 1,
           help = paste("Share of any cap at which the model is told, once, to finish now;",
                        "that request may use the governor's reserve."),
           evidence = ev_config("untested", "practice, untested", "practice")),
  hr_param("guards.continue_truncated", "boolean", default = TRUE,
           help = paste("Whether a reply cut at the output cap is followed up: a cut text",
                        "reply is asked to continue, and a cut request that kept nothing",
                        "(often a tool call too large for the cap) is sent again with a",
                        "larger output cap, or the model is asked for smaller steps. FALSE:",
                        "a cut text reply is the final reply, and a cut request that kept",
                        "nothing ends the run as an error."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("guards.max_continuations", "integer", default = 2L, min = 0, max = 5,
           help = paste("Times in a row a cut reply is followed up (continued, or sent again",
                        "with a larger cap) before the run takes the reply as it is or stops.",
                        "Read only while guards.continue_truncated is TRUE."),
           evidence = ev_config("untested", "practice, untested", "practice")),
  hr_param("guards.empty_patch", "boolean", default = TRUE,
           help = paste("Whether a model that finishes with no change to any file is asked",
                        "once to make one."),
           evidence = ev_config("untested", "practice, untested", "practice")),
  # Budgets. Each cap is on by default; Inf switches it off, which the
  # configuration reports.
  hr_param("budget.max_steps", "number", default = 100, min = 1, max = Inf,
           help = "Loop steps per run; Inf switches the cap off.",
           evidence = ev_config("untested", "guess, generous for one task", "guess")),
  hr_param("budget.max_usd", "number", default = 3, min = 0, max = Inf,
           help = "Dollars per run; Inf switches the cap off.",
           evidence = ev_config("untested", "guess, generous for one task", "guess")),
  hr_param("budget.max_wall_clock_s", "number", default = 1800, min = 1, max = Inf,
           help = "Seconds per run; Inf switches the cap off.",
           evidence = ev_config("untested", "guess, generous for one task", "guess")),
  hr_param("budget.max_calls", "number", default = 120, min = 1, max = Inf,
           help = "Model calls per run; Inf switches the cap off.",
           evidence = ev_config("untested", "guess: steps plus repair and summary calls", "guess")),
  hr_param("budget.max_tokens", "number", default = 2e6, min = 1, max = Inf,
           help = paste("Tokens per run, prompts and replies together; Inf switches the cap",
                        "off. Each request's whole prompt counts, so a long run reaches it",
                        "sooner than its prompt size suggests: at the defaults, a run whose",
                        "prompt grows by under about 7000 tokens a step ends on this cap",
                        "before the prompt reaches the point where context.strategy starts",
                        "(context.max_tokens times context.trigger_fraction). Raise it to",
                        "compare context strategies on long runs."),
           evidence = ev_config("untested", "guess, generous for one task", "guess")),
  # How requests are sent. Each is the client's own unless set here.
  hr_param("transport.max_retries", "integer", default = NULL, min = 0, max = 10,
           resolve = config_resolve_optional_whole,
           help = "Retries of a failed request; NULL is the client's own number.",
           evidence = ev_config("untested", "the client's, as before", "guess")),
  hr_param("transport.timeout_s", "integer", default = NULL, min = 1, max = 3600,
           resolve = config_resolve_optional_whole,
           help = "Seconds a request may take; NULL is the client's own limit.",
           evidence = ev_config("untested", "the client's, as before", "guess")),
  hr_param("transport.cache_ttl", "enum", choices = c("client", "5m", "1h", "none"),
           help = paste("How long the provider keeps the prompt cache, as `prompt_cache` of",
                        "hr_client(). Read by the Messages API."),
           evidence = ev_config("untested", "the client's, as before", "guess")),
  hr_param("transport.cache_marks", "enum", choices = c("client", "both", "prefix"),
           help = paste("What the prompt cache is asked to hold: the tools and system prompt",
                        "with the conversation (both), or the first two alone (prefix), as",
                        "`cache_marks` of hr_client(). Read by the Messages API."),
           evidence = ev_config("untested", "the client's, as before", "guess")),
  # Safety. Tighten-only: an automated run may only make these safer.
  hr_param("safety.sandbox", "enum", choices = c("auto", "container", "copy"),
           resolve = config_resolve_sandbox,
           help = paste("Where commands run; auto picks the container for a real model and",
                        "the copy for an offline (mock or replay) client. The scale profile",
                        "sets container, but a value you give replaces it: this is not a",
                        "tighten-only setting. ag_run() refuses copy for a real model in",
                        "every profile. A kind you registered may be named too, and runs",
                        "only when you also pass it to ag_run() as `sandbox`."),
           evidence = ev_config("cited", "common practice: the run is isolated", "inferred")),
  hr_param("safety.sandbox_image", "string", default = NULL, who = "locked",
           help = paste("The image a container sandbox runs; NULL is the one",
                        "ag_sandbox_image() builds."),
           evidence = ev_config("untested", "the image that ships", "guess")),
  hr_param("safety.sandbox_memory", "number", default = 4, min = 0.25, max = 1024,
           tighten_only = "lower",
           help = paste("Memory of a container sandbox, in gigabytes. An automated run may",
                        "only lower it; `memory` of ag_run() is a person's own value."),
           evidence = ev_config("untested", "the container's size as before", "guess")),
  hr_param("safety.sandbox_cpus", "number", default = Inf, min = 0.1, max = Inf,
           tighten_only = "lower",
           help = paste("CPUs a container sandbox may use; Inf sets no limit. An automated run",
                        "may only lower it."),
           evidence = ev_config("untested", "no limit, as before", "guess")),
  hr_param("safety.command_allowlist", "boolean", default = FALSE, tighten_only = "higher",
           help = paste("Whether shell commands must be on a list of known commands; others,",
                        "and interpreters given inline code (Rscript -e, python -c, sh -c),",
                        "ask a person, so an automated run denies them. Off: known risks are",
                        "denied and the rest allowed."),
           evidence = ev_config("cited",
                                "common practice; off until its cost to useful runs is measured",
                                "inferred")),
  hr_param("safety.allowlist_only", "string_vector", default = character(0), who = "locked",
           help = paste("Commands to keep of the built-in list when safety.command_allowlist",
                        "is on: it can only narrow the list. Empty keeps them all."),
           evidence = ev_config("untested", "the whole list, as before", "guess")),
  hr_param("safety.network", "boolean", default = FALSE, tighten_only = "lower",
           help = paste("What the command policy does with a command that would use the",
                        "network: FALSE denies it; TRUE asks a person, so an unattended or",
                        "automated run still denies it. The container and seatbelt sandboxes",
                        "deny network use whatever this says."),
           evidence = ev_config("cited", "common practice: no network in the sandbox", "inferred")),
  hr_param("safety.new_tests", "boolean", default = FALSE, tighten_only = "lower",
           help = paste("Whether the model may add test files of its own: new files named",
                        "tests/testthat/test-*.R, made with the create tool. Existing tests",
                        "stay protected. Its files run in the visible test rounds, are taken",
                        "out before the hidden tests run, and are left out of the patch; the",
                        "run lists them in result.json and its report. Off: tests/ is",
                        "protected whole."),
           evidence = ev_config("untested",
                                "guess: off until an experiment arm shows it helps",
                                "guess")),
  hr_param("safety.ignored_files", "enum", choices = c("include", "flag", "fail"),
           help = paste("What a run does with new text files that the repository's .gitignore",
                        "covers, which git leaves out of a patch: include = they are put in",
                        "the patch, up to 20 files and 256 KB together, so a run that passed",
                        "with them can be rebuilt from its patch; flag = they are left out",
                        "and listed as ignored_files (the rule before the key existed); fail",
                        "= a run that would end \"passed\" with such a file ends \"failed\".",
                        "Files past the limits, binary files and what a test run leaves",
                        "behind are never put in the patch; ignored_files lists them."),
           evidence = ev_config("untested",
                                paste("guess: a pass should follow from the patch alone; the",
                                      "limits keep build output out of it"),
                                "guess")),
  hr_param("safety.unattended", "boolean", default = FALSE, tighten_only = "higher",
           help = paste("Whether no person is there to ask: every action the policy would",
                        "ask about is denied. Automated profiles are always unattended.",
                        "Nothing approves an action automatically."),
           evidence = ev_config("cited",
                                "common practice: a person approves what the policy asks about",
                                "inferred")),
  hr_param("safety.mask_secrets", "boolean", default = TRUE, tighten_only = "higher",
           help = paste("Whether key-shaped strings are masked in what the run stores: the",
                        "saved trace and the output a command keeps. The run's report.html",
                        "masks them whatever this says."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("safety.data_framing", "boolean", default = FALSE,
           help = "Whether the system prompt says that content is data, not instructions.",
           evidence = ev_config("untested",
                                "untested; off until the injection suite shows a benefit",
                                "guess")),
  hr_param("safety.secret_guard", "boolean", default = TRUE, tighten_only = "higher",
           help = "Whether a request carrying a credential's value is refused before sending.",
           evidence = ev_config("cited",
                                "a deterministic check that makes no extra calls; on in every profile since 0.2",
                                "inferred")),
  hr_param("safety.max_denials", "integer", default = 5L, min = 1, max = 50,
           tighten_only = "lower",
           help = "Denied actions before the run stops.",
           evidence = ev_config("untested", "guess", "guess")),
  hr_param("safety.apply_patch", "boolean", default = FALSE, tighten_only = "lower",
           help = paste("Whether the patch of a run that ends \"passed\" is applied to your",
                        "own tree; no other status applies one, and an automated run never",
                        "does."),
           evidence = ev_config("cited",
                                "common practice: a person reviews the patch",
                                "practice")),
  # Objectives: which registered profile a run uses. quality is the
  # reference and uses none.
  hr_param("objective.goal", "enum", choices = c("quality", "balanced", "cost", "speed"),
           help = paste("What a run optimises: quality is the reference configuration;",
                        "balanced, cost and speed use a registered profile measured for the",
                        "model and task family (hr_register_profile()). Caps are never traded."),
           evidence = ev_config("cited",
                                "a choice; no profile is registered until one is measured",
                                "inferred")),
  hr_param("objective.max_quality_loss", "number", default = 0.02, min = 0, max = 1,
           help = paste("The most quality loss, as a share of the reference's pass rate, a",
                        "profile may have shown to be used for a balanced, cost or speed run."),
           evidence = ev_config("untested", "guess, inside the measured rerun noise", "guess")),
  hr_param("controller.mode", "enum", choices = c("off", "rules"),
           help = paste("off: the objective chooses the profile. rules: controller.rules maps",
                        "the task's family (and size) to a registered profile, chosen once at",
                        "the start of the run and logged as a decision."),
           evidence = ev_config("cited",
                                "untested: no rules controller has been measured, so off",
                                "inferred")),
  hr_param("controller.rules", "named_map", default = list(),
           help = paste("The rules table: names are \"family:size\", \"family\" or \"*\",",
                        "tried in that order; each value is a registered profile's name."),
           evidence = ev_config("untested", "a choice, not a tuned value", "guess")),
  # Oversight.
  hr_param("oversight.on_underspecified", "enum",
           choices = c("none", "proceed_with_assumptions", "stop_with_questions"),
           help = paste("What the model is told to do with a task that leaves things open:",
                        "none adds nothing, so requests are as they were;",
                        "proceed_with_assumptions asks it to list its assumptions when it",
                        "finishes; stop_with_questions asks it to stop with its questions",
                        "instead of guessing. The report shows either list."),
           evidence = ev_config("cited",
                                "untested; none until the extra line is measured",
                                "inferred")),
  hr_param("oversight.self_confidence", "boolean", default = FALSE,
           help = paste("Whether the model is asked to end its final message with",
                        "'Confidence: N/5', how likely it thinks its change is to pass the",
                        "tests. Logged only: the run records it as the signal",
                        "ag.self_confidence and in result.json, and nothing acts on it.",
                        "Calibrate with hr_calibrate_signal() before trusting it. On adds",
                        "one sentence to the system prompt, so requests change."),
           evidence = ev_config("cited",
                                "stated confidence is overconfident; logged to calibrate first",
                                "inferred")),
  # Instructions and memory.
  hr_param("instructions.files", "string_vector", default = c("AGENTS.md", "CLAUDE.md"),
           help = paste("Instruction files read from the repository, in order: names, paths",
                        "inside it such as .github/copilot-instructions.md, or patterns such",
                        "as .cursor/rules/*."),
           evidence = ev_config("cited", "common practice", "inferred")),
  hr_param("knowledge.sources", "string_vector", default = character(0),
           help = paste("Files or folders of reference material a person curated, offered",
                        "read-only through the search_knowledge and read_knowledge tools.",
                        "A link that leads outside its folder is left out.",
                        "Empty: no such tools."),
           evidence = ev_config("cited",
                                "a curated set offered read-only; search is plain text, as CONTRIBUTING rules out a vector database",
                                "inferred")),
  hr_param("knowledge.max_tokens", "integer", default = 4000L, min = 200, max = 1e5,
           help = "Tokens one read_knowledge call returns at most.",
           evidence = ev_config("untested", "guess, as tools.output_tokens", "guess")),
  hr_param("scratch.file", "string", default = NULL,
           help = paste("A notes file the model may keep across the run, under .harnessr/",
                        "in the workspace, named in its instructions and kept out of the",
                        "patch. NULL: none."),
           evidence = ev_config("cited", "untested on a single-task run, so off", "inferred")),
  hr_param("instructions.precedence", "enum", choices = c("none", "task_first", "project_first"),
           help = paste("What the model is told wins when the task and the repository's",
                        "instruction files disagree, reference material last. none adds no",
                        "line, so requests are as they were."),
           evidence = ev_config("cited", "untested; none keeps requests as they were", "inferred")),
  # Self-improvement. Off: nothing reviews, proposes or drafts. No value
  # applies a change.
  hr_param("improve.mode", "enum", choices = c("off", "report", "propose"),
           help = paste("What the drift monitor does with a run log when handed this",
                        "configuration (hr_monitor(config = )): off, report what drifted, or",
                        "also propose an experiment to test it. No value applies a change."),
           evidence = ev_config("untested", paste(
             "a choice: runs over time are not randomised, so a drift can start an",
             "experiment but not justify a change"), "guess")),
  hr_param("improve.propose_tools", "boolean", default = FALSE, who = "locked",
           help = paste("Whether hr_draft_patch(config = ) may draft a new or changed tool,",
                        "with its tests, for a person to review. A model never registers one",
                        "itself."),
           evidence = ev_config("untested", paste(
             "a choice: a tool a model wrote is reviewed as a patch before anyone",
             "registers it"), "guess")),
  hr_param("instructions.max_tokens", "integer", default = 4000L, min = 0, max = 1e5,
           help = "Tokens of instruction files kept; a longer file is refused.",
           evidence = ev_config("untested", "guess", "guess")),
  # Who may set what. Off by default: models set no parameters. A person may
  # allow it for testing, for settings marked llm_within_bounds, inside
  # bounds they give. Locked: a model's overlay cannot turn it on. Not
  # tighten-only, so an experiment under the automated profile can test it,
  # but only when a person sets it in hr_config().
  hr_param("params.model_may_set", "boolean", default = FALSE, who = "locked",
           help = paste("Whether the model may change settings marked llm_within_bounds during",
                        "a run, through the set_parameter tool, inside params.model_bounds."),
           evidence = ev_config("cited",
                                "a choice: off by default; a person may allow it for testing",
                                "inferred")),
  hr_param("params.model_bounds", "named_map", default = list(), who = "locked",
           help = paste("The bounds a model may set each setting within: a number pair",
                        "c(low, high) for a number, the allowed choices for a choice. Never",
                        "wider than the setting's own range. Empty: nothing may be set."),
           evidence = ev_config("untested", "a choice, not a tuned value", "guess"))
)

#' context.max_tokens: "window" (Inf) for the model's whole window, else a
#' number, read by the number rule as any other.
#' @noRd
config_resolve_window <- function(value, param, params) {
  if (identical(value, "window")) return(Inf)
  if (is.character(value)) {
    gr_abort(sprintf("`%s` must be \"window\" or a number.", param$name),
             class = "gr_bad_setting")
  }
  param_resolve(value, param, params)
}

#' The rule of a setting that names a registered module: one of the built-in
#' choices, read as any enum is, or the exact name of a module of `kind`
#' registered when the configuration is built. The registry is read here,
#' not in the schema, which is built once. A kind no layer has registered
#' yet, as while the package loads, adds no names.
#' @noRd
config_resolve_module <- function(kind) {
  force(kind)
  function(value, param, params) {
    get <- hr_state$kind_access[[kind]]$get
    reg <- if (is.function(get)) get() else list()
    # Only an entry a run can use: a context strategy registered for
    # conversations alone has no `fn`.
    known <- names(reg)[vapply(reg, function(e) is.function(e$fn), logical(1))]
    if (is.character(value) && length(value) == 1L && !is.na(value) &&
        !value %in% param$choices && value %in% known) {
      return(value)
    }
    tryCatch(param_resolve(value, param, params), gr_bad_setting = function(e) {
      gr_abort(sprintf("`%s` must be one of %s.", param$name,
                       paste0("\"", union(param$choices, known), "\"", collapse = ", ")),
               class = "gr_bad_setting")
    })
  }
}

#' safety.sandbox: a kind that ships, or one a person registered. The
#' trial "seatbelt" kind is passed to ag_run() only.
#' @noRd
config_resolve_sandbox <- function(value, param, params) {
  one <- is.character(value) && length(value) == 1L && !is.na(value)
  if (one && !value %in% param$choices && !identical(value, "seatbelt")) {
    get <- hr_state$kind_access$sandbox$get
    if (is.function(get) && value %in% names(get())) return(value)
  }
  param$resolve <- NULL
  param_resolve(value, param, params)
}

#' The verifiers a person registered. The built-in ones each take a candidate
#' of their own form (a command, a quote), not a finished patch.
#' @noRd
config_own_verifiers <- function() {
  setdiff(names(hr_state$verifiers), c("tests", "quote", "entailment"))
}

#' verifier.kind: the tests, or a registered verifier beside them.
#' @noRd
config_resolve_verifier <- function(value, param, params) {
  if (is.character(value) && length(value) == 1L && !is.na(value) &&
      value %in% config_own_verifiers()) {
    return(value)
  }
  param$resolve <- NULL
  param_resolve(value, param, params)
}

#' verifier.extra: names of registered verifiers.
#' @noRd
config_resolve_verifiers <- function(value, param, params) {
  param$resolve <- NULL
  value <- unique(param_resolve(value, param, params))
  if (length(off <- setdiff(value, config_own_verifiers()))) {
    gr_abort(sprintf(paste("`verifier.extra` names no verifier you registered: %s.",
                           "Register one with hr_register(\"verifier\", ...)."),
                     paste(off, collapse = ", ")), class = "gr_bad_setting")
  }
  value
}

#' A whole number within its bounds, or NULL for "not set".
#' @noRd
config_resolve_optional_whole <- function(value, param, params) {
  if (is.null(value)) return(NULL)
  if (!is.numeric(value) || length(value) != 1L || !is.finite(value) || value != floor(value) ||
      value < param$min || value > param$max) {
    gr_abort(sprintf("`%s` must be NULL or one whole number from %s to %s.", param$name,
                     plain_show(param$min), format(param$max, scientific = FALSE)),
             class = "gr_bad_setting")
  }
  as.integer(value)
}

#' model.effort: one of the levels harnessr knows, read as any enum is, or
#' another level, kept with the warning hr_call() gives for it, since
#' providers add levels faster than this package ships.
#' @noRd
config_resolve_effort <- function(value, param, params) {
  one <- is.character(value) && length(value) == 1L && !is.na(value) && is_nonblank(value)
  # A value that starts a known level is read by the enum rule, which
  # completes it or says it is ambiguous.
  if (one && !any(startsWith(param$choices, value))) {
    return(unname(check_effort(value, param$name)))
  }
  param_resolve(value, param, params)
}

#' Prefixes of the settings a model may never be allowed to set: safety,
#' budgets, acceptance, tests, repair and who-may-set-what itself.
#' @noRd
.hr_config_never_model <- c("safety.", "budget.", "verifier.", "repair.", "params.",
                            "experiment.", "guards.")

#' The configuration schema, built on first use: the package's files load in
#' name order, and this one loads before the helpers hr_param() needs.
#' @noRd
config_schema <- local({
  schema <- NULL
  function() {
    if (is.null(schema)) schema <<- config_schema_build()
    schema
  }
})

#' Settings each profile changes from the schema defaults.
#' @noRd
.hr_config_profiles <- list(
  laptop = list(),
  automated = list(),
  scale = list(safety.sandbox = "container")
)

#' The profiles under which a run is automated: no person is asked, and
#' tighten-only settings may not be loosened.
#' @noRd
.hr_config_automated <- c("automated", "scale")

#' The budget parameters, which a value of Inf switches off.
#' @noRd
.hr_config_caps <- c("budget.max_steps", "budget.max_usd", "budget.max_wall_clock_s",
                     "budget.max_calls", "budget.max_tokens")

#' The short names `caps =` takes, and the setting each sets. Minutes are
#' turned into seconds.
#' @noRd
.hr_config_cap_names <- c(usd = "budget.max_usd", steps = "budget.max_steps",
                          minutes = "budget.max_wall_clock_s", calls = "budget.max_calls",
                          tokens = "budget.max_tokens")

#' The settings a `caps =` argument stands for, as a named list.
#' @noRd
config_caps <- function(caps) {
  if (is.null(caps)) return(list())
  if (identical(caps, "off")) {
    return(stats::setNames(rep(list(Inf), length(.hr_config_caps)), .hr_config_caps))
  }
  if (!is.list(caps) || !length(caps) || is.null(names(caps)) ||
      !all(names(caps) %in% names(.hr_config_cap_names)) || anyDuplicated(names(caps))) {
    gr_abort(sprintf(paste0("`caps` must be \"off\" or a named list of %s, as ",
                            "`caps = list(usd = 1, minutes = 10)`."),
                     paste(names(.hr_config_cap_names), collapse = ", ")),
             class = "gr_bad_setting")
  }
  out <- list()
  for (nm in names(caps)) {
    v <- caps[[nm]]
    if (identical(v, "off")) v <- Inf
    if (!is.numeric(v) || length(v) != 1L || is.na(v)) {
      gr_abort(sprintf("`caps$%s` must be one number, Inf or \"off\".", nm),
               class = "gr_bad_setting")
    }
    out[[.hr_config_cap_names[[nm]]]] <- if (identical(nm, "minutes")) v * 60 else v
  }
  out
}

#' A run configuration
#'
#' `hr_config()` builds one validated object that holds every setting of a
#' harness run: its value, the evidence for its default and who may change
#' it. Start from a profile, lay a model's overlay on top, then your own
#' values; each layer wins over the one before.
#'
#' Almost every default is a starting value inferred from the literature,
#' not one tested on your models; [print()] shows each setting's basis and
#' groups the guesses. The second printed line, "Modules on:", names every
#' registered module with a card (see [hr_card()]) that the configuration
#' switches on, with its kind; [hr_module_graph()] draws the same as
#' a picture. Caps are on by default. Set a cap to `Inf` to switch
#' it off: the configuration lists it in `$caps_off`, and its print says so.
#' `caps =` sets several at once by short name, and `caps = "off"` switches
#' them all off.
#'
#' In an automated profile (`"automated"` or `"scale"`), a setting declared
#' tighten-only, such as `safety.network` or `safety.mask_secrets`, may only
#' be made safer than its default, or than the profile sets it; a looser
#' value is an error of class `hr_loosened`. `safety.sandbox` is not
#' tighten-only: the `"scale"` profile sets it to `"container"`, and a value
#' you give replaces that; [ag_run()] refuses the copy sandbox for a real
#' model in every profile. Every profile turns
#' `safety.secret_guard` on (see [hr_config_options()]). A run configuration
#' wins over [hr_options()] for the run it is handed to.
#'
#' `names(hr_config()$values)` lists every setting, and printing a configuration
#' shows each with its value. The default caps are the same in every profile:
#' 100 steps (`budget.max_steps`), 120 calls (`budget.max_calls`), 3 US dollars
#' (`budget.max_usd`), 1800 seconds (`budget.max_wall_clock_s`; `caps` takes it
#' as `minutes`) and 2 million tokens (`budget.max_tokens`).
#'
#' `"automated"` has the settings of `"laptop"` and marks the run as one nobody
#' watches: you cannot loosen a tighten-only setting, and [ag_run()] denies an
#' action that needs a person's approval without asking. `"scale"` is the same
#' with `safety.sandbox = "container"`.
#'
#' A name in `tools.extra` must be a registered tool (see
#' `hr_modules("tool")`): an unknown name is an error of class
#' `gr_unknown_method`, as it is when a run starts.
#'
#' @param profile `"laptop"`, `"automated"` or `"scale"`.
#' @param ... Settings by name, such as `budget.max_usd = 1`. A setting given
#'   twice is an error, here and in `overlay`.
#' @param overlay A named list of settings for a model, applied before `...`.
#'   It may change a cap but not switch one off: a cap set to `Inf` or
#'   `"off"` in it is an error of class `hr_cap_off_refused`. A cap it
#'   raises above the profile's value is listed in `$caps_raised` and in
#'   the print, since a very large cap limits nothing. It is kept in
#'   `$overlay`, so [hr_config_profile_apply()] lays it on again over a
#'   profile's settings.
#' @param caps Several budget caps at once: a named list of `usd`, `steps`,
#'   `minutes`, `calls` and `tokens` (each a number, or `Inf` or `"off"` to
#'   switch that cap off), or `"off"` to switch them all off. Applied after
#'   the overlay; a cap also set by name in `...` is an error. `NULL`, the
#'   default, leaves the caps as the profile sets them.
#' @return An object of class `hr_config`: a list with `version`, `profile`,
#'   `automated`, `values` (one resolved value per setting), `set` (the names
#'   set by the profile, the overlay or you), `caps_off` (the caps set to
#'   `Inf`), `caps_raised` (the caps the overlay raised above the profile's
#'   value, where you did not set them yourself), `safety_loosened` (the
#'   safety settings looser than their defaults), `given` (the names you set,
#'   by name or through `caps`) and, when one was given, `overlay`.
#' @seealso [hr_config_hash()], [hr_config_diff()], [hr_config_profile()];
#'   [hr_module_graph()] and [hr_card()] for the modules a configuration
#'   switches on, [hr_decisions()] for the choices a run made, and
#'   [ag_run()], which takes one;
#'   `vignette("configuration")`, section "Building a configuration"
#' @family harness
#' @export
#' @examples
#' cfg <- hr_config("laptop", budget.max_usd = 1)
#' cfg$values$budget.max_usd
#' hr_config_hash(cfg)
#'
#' # The first two printed lines: the profile and hash, then the modules the
#' # configuration switches on. The settings follow.
#' head(capture.output(print(hr_config("laptop", context.strategy = "none"))), 2)
#'
#' # A cap switched off is listed.
#' hr_config("laptop", budget.max_steps = Inf)$caps_off
#'
#' # Several caps at once, and all of them off.
#' hr_config("laptop", caps = list(usd = 1, minutes = 10))$values$budget.max_wall_clock_s
#' hr_config("laptop", caps = "off")$caps_off
hr_config <- function(profile = c("laptop", "automated", "scale"), ..., overlay = NULL,
                      caps = NULL) {
  plain_args()
  profile <- tryCatch(match.arg(profile), error = function(e) {
    gr_abort(sprintf("`profile` must be one of %s.",
                     paste0("\"", names(.hr_config_profiles), "\"", collapse = ", ")),
             class = "gr_bad_setting")
  })
  user <- plain_values(list(...))
  if (length(user) && (is.null(names(user)) || any(!nzchar(names(user))))) {
    gr_abort("Settings passed to hr_config() must be named, as `budget.max_usd = 1`.",
             class = "gr_bad_setting")
  }
  if (!is.null(overlay) && (!is.list(overlay) || (length(overlay) && is.null(names(overlay))))) {
    gr_abort("`overlay` must be a named list of settings.", class = "gr_bad_setting")
  }
  config_check_once(user, "to hr_config()")
  config_check_once(overlay, "in `overlay`")
  cap_values <- config_caps(caps)
  both <- intersect(names(cap_values), names(user))
  if (length(both)) {
    gr_abort(sprintf("%s is set both in `caps` and by name; set it once.",
                     paste(both, collapse = ", ")), class = "gr_bad_setting")
  }
  # An overlay is written for a model, not by the person running it, so it
  # may change a cap but never switch one off.
  off <- names(overlay)[names(overlay) %in% .hr_config_caps &
                          vapply(overlay, function(v) {
                            is.numeric(v) && length(v) == 1L && is.infinite(v) ||
                              identical(v, "off")
                          }, logical(1))]
  if (length(off)) {
    gr_abort(sprintf(paste0("An overlay may not switch a cap off (%s). Switch it off yourself, ",
                            "by name or with `caps`."), paste(off, collapse = ", ")),
             class = c("hr_cap_off_refused", "gr_bad_setting"))
  }
  user <- config_renamed(user)
  values <- .hr_config_profiles[[profile]]
  for (layer in list(overlay %||% list(), cap_values, user)) {
    for (nm in names(layer)) values[nm] <- list(layer[[nm]])
  }
  values <- config_renamed(values)
  config_check_who(overlay %||% list())
  automated <- profile %in% .hr_config_automated
  values <- config_plain_values(values)
  resolved <- hr_validate(config_schema(), values, loosen = !automated)
  # A count: the governor takes whole numbers only, and refused a run whose
  # configuration had been accepted.
  for (nm in c("budget.max_steps", "budget.max_calls", "budget.max_tokens")) {
    v <- resolved[[nm]]
    if (is.finite(v) && v != round(v)) {
      gr_abort(sprintf("`%s` must be a whole number, or Inf; got %s.", nm, plain_show(v)),
               class = "gr_bad_setting")
    }
  }
  # In an automated run a tighten-only value the profile sets is a floor as
  # the default is: your own settings and the overlay may not loosen it.
  if (automated) {
    prof <- .hr_config_profiles[[profile]]
    for (p in config_schema()) {
      if (is.null(p$tighten_only) || !p$name %in% names(prof)) next
      floor_p <- p
      floor_p$default <- prof[[p$name]]
      if (param_looser(resolved[[p$name]], floor_p)) {
        gr_abort(sprintf("`%s` may only be made %s than the %s profile sets it (%s) here.",
                         p$name, if (identical(p$tighten_only, "lower")) "lower" else "higher",
                         profile, plain_show(prof[[p$name]])),
                 class = c("hr_loosened", "gr_bad_setting"))
      }
    }
  }
  resolved[["params.model_bounds"]] <- config_check_bounds(resolved[["params.model_bounds"]])
  config_check_extra_tools(resolved[["tools.extra"]])
  caps_off <- .hr_config_caps[vapply(.hr_config_caps, function(n) {
    is.infinite(resolved[[n]])
  }, logical(1))]
  # A cap the overlay raised, where the person set none: it is not off, but
  # nothing bounds how far an overlay raises it, so the configuration says.
  mine <- union(names(user), names(cap_values))
  caps_raised <- .hr_config_caps[vapply(.hr_config_caps, function(n) {
    if (!n %in% names(overlay) || n %in% mine) return(FALSE)
    before <- .hr_config_profiles[[profile]][[n]] %||% config_schema()[[n]]$default
    isTRUE(resolved[[n]] > before)
  }, logical(1))]
  # Safety settings looser than their defaults: a laptop run may set them so,
  # and says it did.
  loosened <- names(Filter(function(p) {
    startsWith(p$name, "safety.") && !is.null(p$tighten_only) && param_looser(resolved[[p$name]], p)
  }, config_schema()))
  out <- list(version = .hr_config_version, profile = profile, automated = automated,
              values = resolved, set = names(values), caps_off = caps_off,
              caps_raised = caps_raised, safety_loosened = loosened %||% character(0),
              given = union(names(user), names(cap_values)))
  # The overlay is kept so hr_config_profile_apply() can lay it on again
  # over a profile's values. It is not hashed: its effect is in `values`.
  if (length(overlay)) out$overlay <- overlay
  structure(out, class = "hr_config")
}

#' Settings without names on their vectors, which have no form in the hash:
#' a named vector given for a map is the list it stands for, and elsewhere
#' the names mean nothing and are dropped. So is the class of a string, flag
#' or number, such as a path from fs, at any depth.
#' @noRd
config_plain_values <- function(values) {
  schema <- config_schema()
  for (nm in names(values)) {
    v <- config_plain_class(values[[nm]])
    if (is.atomic(v) && !is.null(names(v))) {
      map <- identical(schema[[nm]]$type, "named_map")
      v <- if (map) as.list(v) else unname(v)
    }
    if (is.list(v)) v[] <- lapply(v, config_plain_names)
    values[nm] <- list(v)
  }
  values
}

#' `v` without the class of any string, flag or number in it. A factor, a date
#' or a time span is not one of these: it keeps its class and is refused later.
#' @noRd
config_plain_class <- function(v) {
  if (is.list(v)) {
    if (!is.object(v)) v[] <- lapply(v, config_plain_class)
    return(v)
  }
  plain <- is.character(v) || is.logical(v) || (is.numeric(v) && !inherits(v, "integer64"))
  # I() is left: the hash writes such a value as a list, on purpose.
  if (plain && is.object(v) && !identical(class(v), "AsIs")) unclass(v) else v
}

#' `v`, an entry of a list, without names on the vectors in it.
#' @noRd
config_plain_names <- function(v) {
  if (is.atomic(v)) return(unname(v))
  if (is.list(v) && !is.object(v)) v[] <- lapply(v, config_plain_names)
  v
}

#' Refuse a tools.extra name no layer registered as a tool. The tool kind is
#' a core registry (hr_modules("tool")); before a layer has registered the
#' kind, as while the package loads, there is nothing to check against.
#' @noRd
config_check_extra_tools <- function(extra) {
  if (!length(extra)) return(invisible(NULL))
  get <- hr_state$kind_access$tool$get
  if (!is.function(get)) return(invisible(NULL))
  known <- names(get()) %||% character(0)
  unknown <- setdiff(unique(extra), known)
  if (length(unknown)) {
    gr_abort(sprintf(paste0("`tools.extra` names %s, which no layer registered as a tool. ",
                            "Registered: %s."),
                     paste0("'", unknown, "'", collapse = ", "),
                     paste(sort(known), collapse = ", ")),
             class = c("gr_unknown_method", "gr_bad_setting"))
  }
  invisible(NULL)
}

#' Refuse a model overlay that sets a locked setting, and a schema that lets
#' a model set what it may never set.
#' @noRd
config_check_who <- function(overlay) {
  p <- config_schema()
  bad <- names(p)[vapply(p, function(x) {
    x$who %in% c("llm_within_bounds", "both") &&
      any(startsWith(x$name, .hr_config_never_model))
  }, logical(1))]
  if (length(bad)) {
    gr_abort(sprintf("%s may never be set by a model.", paste(bad, collapse = ", ")),
             class = "gr_bad_setting")
  }
  locked <- intersect(names(overlay), names(p)[vapply(p, function(x) {
    identical(x$who, "locked")
  }, logical(1))])
  if (length(locked)) {
    gr_abort(sprintf(paste("%s is locked: a model's overlay may not set it; set it in",
                           "hr_config() yourself."), paste(locked, collapse = ", ")),
             class = c("hr_locked_setting", "gr_bad_setting"))
  }
  invisible(NULL)
}

#' Check `params.model_bounds`: each name a setting marked llm_within_bounds
#' or both, each bound inside the setting's own range or choices. Returns
#' the bounds as a named list.
#' @noRd
config_check_bounds <- function(bounds) {
  bounds <- as.list(bounds %||% list())
  if (!length(bounds)) return(list())
  p <- config_schema()
  for (k in names(bounds)) {
    x <- p[[k]]
    if (is.null(x) || !x$who %in% c("llm_within_bounds", "both")) {
      may <- names(p)[vapply(p, function(q) q$who %in% c("llm_within_bounds", "both"),
                             logical(1))]
      gr_abort(sprintf("params.model_bounds names %s, which a model may not set. It may: %s.",
                       k, paste(may, collapse = ", ")), class = "gr_bad_setting")
    }
    b <- bounds[[k]]
    if (x$type %in% c("number", "integer")) {
      ok <- is.numeric(b) && length(b) == 2L && !anyNA(b) && b[1] <= b[2] &&
        b[1] >= (x$min %||% -Inf) && b[2] <= (x$max %||% Inf)
      if (!ok) {
        gr_abort(sprintf(paste("params.model_bounds$%s must be c(low, high) inside the",
                               "setting's range, %s to %s."), k, plain_show(x$min %||% -Inf),
                         plain_show(x$max %||% Inf)), class = "gr_bad_setting")
      }
      bounds[[k]] <- as.numeric(b)
    } else if (identical(x$type, "enum")) {
      if (!is.character(b) || !length(b) || !all(b %in% x$choices)) {
        gr_abort(sprintf("params.model_bounds$%s must be some of the choices: %s.", k,
                         paste(x$choices, collapse = ", ")), class = "gr_bad_setting")
      }
      bounds[[k]] <- unique(b)
    } else {
      gr_abort(sprintf("params.model_bounds cannot bound %s, a %s setting.", k, x$type),
               class = "gr_bad_setting")
    }
  }
  bounds[order(names(bounds))]
}

#' Settings renamed in a release: the old names, and the new name of each.
#' `safety.auto_approve` (0.1) never approved anything: TRUE removed the
#' person, so every ask was denied. It is `safety.unattended` now.
#' @noRd
.hr_config_renamed <- c(safety.auto_approve = "safety.unattended")

#' Refuse a setting given twice in one layer, an old name and its new one
#' included: one of the two would be dropped unseen, and it may be the
#' tighter cap.
#' @noRd
config_check_once <- function(layer, where) {
  nms <- names(layer)
  old <- nms %in% names(.hr_config_renamed)
  nms[old] <- .hr_config_renamed[nms[old]]
  twice <- unique(nms[duplicated(nms) & nzchar(nms)])
  if (length(twice)) {
    gr_abort(sprintf("%s given more than once %s; set each once.",
                     paste0("`", twice, "`", collapse = ", "), where), class = "gr_bad_setting")
  }
}

#' Settings under a renamed setting's old name, mapped to the new name with
#' a warning.
#' @noRd
config_renamed <- function(values) {
  for (old in intersect(names(.hr_config_renamed), names(values))) {
    new <- .hr_config_renamed[[old]]
    warning(structure(class = c("hr_setting_renamed", "warning", "condition"), list(
      message = sprintf("`%s` is renamed `%s`; the old name will stop working in a later release.",
                        old, new), call = NULL)))
    if (!new %in% names(values)) values[new] <- values[old]
    values[[old]] <- NULL
  }
  values
}

#' The settings of a profile
#'
#' Shows which settings a profile of [hr_config()] changes from the defaults.
#'
#' @param profile `"laptop"`, `"automated"` or `"scale"`.
#' @return A named list of the settings the profile changes from the defaults.
#'   It is empty for `"laptop"` and for `"automated"`, which has the same
#'   settings and marks the run as automated (see [hr_config()] for what that
#'   changes). `"scale"` is marked as automated too, and sets `safety.sandbox`
#'   to `"container"`.
#' @seealso [hr_config()],
#'   `vignette("configuration")`, section "Profiles"
#' @family harness
#' @export
#' @examples
#' hr_config_profile("scale")
hr_config_profile <- function(profile = c("laptop", "automated", "scale")) {
  profile <- tryCatch(match.arg(profile), error = function(e) {
    gr_abort(sprintf("`profile` must be one of %s.",
                     paste0("\"", names(.hr_config_profiles), "\"", collapse = ", ")),
             class = "gr_bad_setting")
  })
  .hr_config_profiles[[profile]]
}

#' The hash of a run configuration
#'
#' A canonical SHA-256 of the schema version and every resolved value, so
#' two configurations with the same settings have the same hash whatever
#' order the settings were given in. A run records it, so a result can be
#' traced to the exact settings that made it. An automated configuration
#' (see [hr_config()]) and a registered profile laid on with
#' [hr_config_profile_apply()] are part of the hash too, since they change
#' what a run does.
#'
#' @param config An `hr_config`.
#' @return A string of 64 hexadecimal characters.
#' @seealso [hr_config()],
#'   `vignette("configuration")`, section "Hashes, differences and options"
#' @family harness
#' @export
#' @examples
#' identical(hr_config_hash(hr_config(budget.max_usd = 1, repair.rounds = 2L)),
#'           hr_config_hash(hr_config(repair.rounds = 2L, budget.max_usd = 1)))
hr_config_hash <- function(config) {
  config_check(config)
  vals <- config$values
  # Settings added after configurations were first hashed count only when
  # they are not at their default, so a configuration made before they
  # existed, and one that leaves them alone, keeps its hash.
  defaults <- config_late_defaults()
  for (nm in intersect(names(defaults), names(vals))) {
    if (identical(vals[[nm]], defaults[[nm]])) vals[[nm]] <- NULL
  }
  vals <- vals[sort(names(vals), method = "radix")]
  # Inf has no JSON form; it is hashed as a marker string.
  vals <- lapply(vals, function(v) if (is.numeric(v) && length(v) == 1L && is.infinite(v)) "Inf" else v)
  # An automated run behaves differently with the same values (its policy
  # denies what a person would be asked), and a registered profile chosen
  # for the run is part of what ran: both are hashed. A configuration with
  # neither hashes as before.
  canonical_sha256(c(list(version = config$version, values = vals),
                     if (isTRUE(config$automated)) list(automated = TRUE),
                     if (!is.null(config$applied_profile)) {
                       list(applied_profile = config$applied_profile)
                     }))
}

#' The settings added after configurations were first hashed, with their
#' defaults: hr_config_hash() leaves each out while it is at its default.
#' @noRd
config_late_defaults <- function() {
  list(improve.mode = "off", improve.propose_tools = FALSE, tools.view_unchanged = FALSE,
       safety.new_tests = FALSE, oversight.self_confidence = FALSE,
       repair.policy = "fixed", repair.patience = 0L, repair.proposals = FALSE,
       repair.strategy = "continue", repair.best_by = "passed", loop.trace_save = "throttled",
       safety.ignored_files = "include", model.initial_output_tokens = NULL,
       model.thinking_history = "keep", context.keep_fraction = 0.5,
       tools.omit = character(0), context.restate_task = TRUE, context.keep_recent = 4L, context.keep_steps = 0L,
       context.summary_max_tokens = NULL,
       context.summary_effort = "provider_default", prompts.set = "2026-12.2",
       safety.sandbox_image = NULL, safety.sandbox_memory = 4, safety.sandbox_cpus = Inf,
       safety.allowlist_only = character(0), tools.feedback_tokens = 500L,
       transport.max_retries = NULL, transport.timeout_s = NULL,
       transport.cache_ttl = "client", transport.cache_marks = "client",
       verifier.extra = character(0), loop.auto_resume = 0L)
}

#' The governor a run configuration sets
#'
#' The five budget caps of a run configuration as an [hr_governor()]:
#' `budget.max_calls`, `budget.max_usd`, `budget.max_steps`,
#' `budget.max_wall_clock_s` and `budget.max_tokens` (as `max_tokens_total`).
#' A cap set to `Inf` is no limit. The other limits (the per-reply token
#' ceiling, the allowed models, the reserves) come from [hr_options()] as
#' they would for any governor. When a run is given only a part of its caps,
#' such as a part of a swarm or what an arm has left, it holds back no more
#' than that part can cover.
#'
#' @param config An `hr_config`.
#' @return An `hr_governor`.
#' @seealso [hr_config()], [hr_governor_tick()],
#'   `vignette("configuration")`, section "Caps"
#' @family harness
#' @export
#' @examples
#' hr_config_governor(hr_config(budget.max_usd = 1))
hr_config_governor <- function(config) {
  config_check(config)
  v <- config$values
  lim <- function(x) if (is.finite(x)) x else NULL
  # What lowered the caps to a remainder or a share says in `reserve` how much
  # of it may be held back. A configuration as given has none, and a reserve
  # above its caps is refused.
  most <- config[["reserve"]]
  hold <- function(k) min(hr_options(paste0("reserve_", k)), most[[k]] %||% Inf)
  # What a refusal names. What lowered a cap may say in `set_by` what did, or NA
  # for the limits of the run around it.
  by <- c(max_calls = "budget.max_calls of the run's hr_config()",
          max_cost_usd = "budget.max_usd of the run's hr_config()",
          max_tokens_total = "budget.max_tokens of the run's hr_config()",
          max_output_tokens = "hr_options(max_output_tokens =)")
  by[names(config[["set_by"]])] <- config[["set_by"]]
  gov <- hr_governor(max_calls = lim(v$budget.max_calls), max_cost_usd = lim(v$budget.max_usd),
                     reserve_calls = hold("calls"), reserve_usd = hold("usd"),
                     max_steps = lim(v$budget.max_steps),
                     max_wall_clock_s = lim(v$budget.max_wall_clock_s),
                     max_tokens_total = lim(v$budget.max_tokens %||% Inf))
  governor_set_by(gov, by[!is.na(by)])
}

#' The options a run configuration sets
#'
#' The settings of a run configuration that [hr_options()] carries, as a list
#' to pass to it: `mask_secrets` from `safety.mask_secrets` and
#' `secret_guard` from `safety.secret_guard`. Both are tighten-only, so an
#' automated profile can only turn them on; `secret_guard` is on by default
#' in every profile.
#'
#' @param config An `hr_config`.
#' @return A named list: `mask_secrets` and `secret_guard`, each `TRUE` or
#'   `FALSE`.
#' @seealso [hr_config()], [hr_config_governor()], [hr_options()],
#'   `vignette("configuration")`, section "Hashes, differences and options"
#' @family harness
#' @export
#' @examples
#' hr_config_options(hr_config("automated"))
#' old <- hr_options(hr_config_options(hr_config("automated")))
#' # ... the run ...
#' hr_options(old)
hr_config_options <- function(config) {
  config_check(config)
  v <- config$values
  list(mask_secrets = isTRUE(v$safety.mask_secrets),
       secret_guard = isTRUE(v$safety.secret_guard))
}

#' The settings two run configurations differ on
#'
#' Two configurations with different hashes ([hr_config_hash()]) differ on at
#' least one row. Besides the settings, the hash covers three things a run
#' also depends on, shown under their own names: `automated` (whether the
#' profile is an automated one), `applied_profile` (a registered profile laid
#' on) and `version` (of the settings' schema).
#'
#' @param a,b Two `hr_config` objects.
#' @return A data frame with columns `setting`, `a` and `b`, one row per
#'   setting whose value differs, values shown as text. No rows when they
#'   agree.
#' @seealso [hr_config()],
#'   `vignette("configuration")`, section "Hashes, differences and options"
#' @family harness
#' @export
#' @examples
#' hr_config_diff(hr_config(), hr_config(budget.max_usd = 1))
hr_config_diff <- function(a, b) {
  d <- with_plain_numbers(config_diff(a, b))
  d$a <- plain_digits(d$a)
  d$b <- plain_digits(d$b)
  d
}

#' hr_config_diff() with the values as experiment.json saves them, where a
#' number may read 1e+05.
#' @noRd
config_diff <- function(a, b) {
  config_check(a, "a")
  config_check(b, "b")
  # Everything hr_config_hash() reads. A setting newer than a saved
  # configuration is at its default there, as the hash takes it.
  hashed <- function(x) {
    vals <- x$values
    for (n in setdiff(names(config_late_defaults()), names(vals))) {
      vals[n] <- list(config_late_defaults()[[n]])
    }
    vals["automated"] <- list(isTRUE(x$automated))
    vals["applied_profile"] <- list(x$applied_profile)
    vals["version"] <- list(x$version)
    vals
  }
  va <- hashed(a)
  vb <- hashed(b)
  nms <- unique(c(names(config_schema()), names(va), names(vb)))
  differ <- nms[!vapply(nms, function(n) identical(va[[n]], vb[[n]]), logical(1))]
  a <- vapply(differ, function(n) config_show(va[[n]]), character(1))
  b <- vapply(differ, function(n) config_show(vb[[n]]), character(1))
  # Two values that differ and read the same are written out in full.
  alike <- a == b
  a[alike] <- vapply(differ[alike], function(n) config_show_full(va[[n]]), character(1))
  b[alike] <- vapply(differ[alike], function(n) config_show_full(vb[[n]]), character(1))
  data.frame(setting = differ, a = a, b = b,
             stringsAsFactors = FALSE, row.names = NULL)
}

#' @noRd
config_check <- function(x, arg = "config") {
  if (!inherits(x, "hr_config")) {
    gr_abort(sprintf("`%s` must come from hr_config().", arg), class = "gr_bad_setting")
  }
  invisible(x)
}

#' A setting's value as short text. A map is shown as name=value: without the
#' names, two maps with the same values under others read the same.
#' @noRd
config_show <- function(v) {
  if (is.null(v)) return("NULL")
  if (is.character(v)) return(paste(v, collapse = ", "))
  if (is.list(v) && length(v) && !is.null(names(v))) {
    return(paste0(names(v), "=", format(v, trim = TRUE), collapse = ", "))
  }
  paste(format(v, trim = TRUE), collapse = ", ")
}

#' config_show() for a person to read: 100000, where saved text has 1e+05.
#' @noRd
config_show_plain <- function(v) plain_digits(with_plain_numbers(config_show(v)))

#' A setting's value as text with what config_show() leaves out: the names of
#' a map and every digit of a number.
#' @noRd
config_show_full <- function(v) {
  if (!length(v)) return(config_show(v))
  parts <- vapply(seq_along(v), function(i) {
    x <- v[[i]]
    if (is.list(x)) return(paste0("(", config_show_full(x), ")"))
    if (!is.double(x)) return(config_show(x))
    paste(vapply(x, function(d) {
      s <- format(d, digits = 15, trim = TRUE)
      if (is.finite(d) && as.numeric(s) != d) format(d, digits = 17, trim = TRUE) else s
    }, character(1)), collapse = ", ")
  }, character(1))
  if (!is.null(names(v))) parts <- paste0(names(v), "=", parts)
  paste(parts, collapse = ", ")
}

#' The rows of a configuration as a data frame: setting, value, basis,
#' confidence, who may change it, and whether it was set.
#' @noRd
config_table <- function(config) {
  p <- config_schema()
  data.frame(
    setting = names(p),
    value = vapply(names(p), function(n) config_show_plain(config$values[[n]]), character(1)),
    basis = vapply(p, function(x) evidence_basis(x$evidence), character(1)),
    confidence = vapply(p, function(x) x$evidence$confidence %||% NA_character_, character(1)),
    who = vapply(p, function(x) x$who, character(1)),
    set = names(p) %in% config$set,
    stringsAsFactors = FALSE, row.names = NULL)
}

#' @export
format.hr_config <- function(x, ...) {
  tab <- config_table(x)
  line <- function(r) {
    sprintf("  %-30s %-22s %s%s", tab$setting[r], tab$value[r], tab$basis[r],
            if (tab$set[r]) " (set)" else "")
  }
  guess <- tab$basis == "guess"
  c(sprintf("<hr_config %s> profile %s%s, hash %s", x$version, x$profile,
            if (x$automated) " (automated)" else "", substr(hr_config_hash(x), 1, 12)),
    if (length(x$caps_off)) sprintf("Caps switched off: %s", paste(x$caps_off, collapse = ", ")),
    if (length(x$caps_raised)) {
      sprintf("Caps raised by the overlay: %s",
              paste(sprintf("%s = %s", x$caps_raised,
                            vapply(x$caps_raised, function(n) config_show_plain(x$values[[n]]),
                                   character(1))), collapse = ", "))
    },
    if (length(x$safety_loosened)) {
      sprintf("Safety settings looser than their defaults: %s",
              paste(x$safety_loosened, collapse = ", "))
    },
    config_modules_line(x$values),
    "Settings with evidence:",
    vapply(which(!guess), line, character(1)),
    "Settings that are guesses, to calibrate:",
    vapply(which(guess), line, character(1)))
}

#' The "Modules on:" line of a printed configuration: every carded module
#' its settings switch on, grouped by kind. NULL when there is none.
#' @noRd
config_modules_line <- function(values) {
  on <- config_modules_on(values)
  if (!nrow(on)) return(NULL)
  kinds <- unique(on$kind)
  sprintf("Modules on: %s", paste(vapply(kinds, function(k) {
    sprintf("%s (%s)", paste(on$name[on$kind == k], collapse = ", "), k)
  }, character(1)), collapse = "; "))
}

#' @export
print.hr_config <- function(x, ...) {
  cat(format(x, ...), sep = "\n")
  invisible(x)
}
