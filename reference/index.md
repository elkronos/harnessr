# Package index

## Core

The harness both layers are built on: calls and clients, the trace of a
run and the reports that read it, models and prices, context, effort,
limits, caching and replay, run configuration, modules and their cards,
composition and measurement. Start with
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
or with
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
to build something first.

### Calls, clients and results

One call to a model, the result it returns and the trace that records
it. Clients for OpenAI-compatible endpoints and the Messages API, any
provider ellmer supports, any function you write, and an offline
stand-in for practice and tests. Signals a run records about its own
work, and the schemas that check settings. See
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
“Parameter schemas” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
for the schemas,
[`vignette("conditions")`](https://elkronos.github.io/harnessr/articles/conditions.md)
for the classes of errors and warnings, and
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
for trace files. The functions that read a trace back are in the next
group, “What a run did”.

- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  : Call a model
- [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  : Define a tool a model may ask to call
- [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md)
  : A tool with the function that runs it
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  : Let a model call read-only tools until it answers
- [`gr_result`](https://elkronos.github.io/harnessr/reference/gr_result.md)
  : The result of one model call
- [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  : Construct a model client
- [`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md)
  : Resolve the API key
- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  : Read documents through an ellmer chat
- [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  : Use any function as the model transport
- [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  : A deterministic offline client for tests, demos and dry runs
- [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  : Embed texts
- [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  [`as.data.frame(`*`<gr_trace>`*`)`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  : Create a run trace
- [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  : Save a trace to a file
- [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  : Read a saved trace
- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  : Serialise an object to JSON
- [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  : Record a self-signal
- [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  : Declare one parameter of a module or spec
- [`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md)
  [`as.data.frame(`*`<hr_schema>`*`)`](https://elkronos.github.io/harnessr/reference/hr_schema.md)
  : Collect parameters into a schema
- [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
  : Validate and resolve settings against a schema

### What a run did

Read a recorded run back: its events and decisions, an HTML report with
a timeline, which modules fired, and what another context strategy or a
prompt cache would have cost.
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
records the typed events the others read. None of these calls a model.
For a coding-agent run see also
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
and
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md).
See
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).

- [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  : Summarise a trace
- [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  : The cost of a run, priced per step
- [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)
  : The requests a trace recorded, in order
- [`hr_trace_targets()`](https://elkronos.github.io/harnessr/reference/hr_trace_targets.md)
  : Compare each reply with an output token target
- [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  : The events of a trace
- [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  : Record a typed event of a run
- [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  : The decisions of a run
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  : Write traces as an HTML report
- [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
  : What each carded module did in a run
- [`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
  : Draw the registered modules and which of them are on
- [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
  : What compaction took out of a run's messages, with its text
- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  : A recorded run's history under a context strategy
- [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  : Context strategies compared on a recorded run
- [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  : What prompt caching would have cost a run
- [`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md)
  : A cache simulation beside what the provider reported

### Models, prices and tokens

The model registry, the prices you set, cost estimates and token counts.
See
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md).

- [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  : List every known model
- [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
  : Look up a model's capabilities
- [`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md)
  : Context and output limits for a model
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  [`print(`*`<hr_window_probe>`*`)`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  : Measure a model's effective context window
- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  : Register a model, or set the prices of a known one
- [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  : Register models from a CSV file
- [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md)
  : Inspect one fixed text request offline
- [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  : Estimate the USD cost of a set of calls
- [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
  : Count tokens in text
- [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md)
  : The active tokenizer
- [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)
  : Choose how tokens are counted, or register your own counter

### Context

How much room a prompt has, fitting its pieces into that room, cutting
one piece, and a conversation that keeps its history, masks or
summarises old turns, keeps a ledger of its decisions and restarts from
one message, with a scripted offline client to test it and a check of
what each way of condensing loses. See
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md).

- [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  : Compute a usable input-token budget for one model call

- [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  : Fit named pieces of text into a token budget

- [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  [`print(`*`<hr_context_policy>`*`)`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  : Rules for what a request keeps when its text does not fit

- [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
  : Cut text to a token count, keeping the part you choose

- [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
  :

  Truncate text to at most `n` tokens

- [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  [`as.data.frame(`*`<hr_conversation>`*`)`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  [`print(`*`<hr_conversation>`*`)`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  : Start a multi-turn conversation

- [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  : Send the next user turn of a conversation

- [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  : Send one user turn and return the rows it added

- [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  : Add a turn to a conversation without sending it

- [`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
  : Get a turn of a conversation by id

- [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  : Send masked or summarised turns whole again

- [`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md)
  : The decisions ledger of a conversation

- [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  : Change a conversation's decisions ledger

- [`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
  : Ask the model for changes to the decisions ledger

- [`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md)
  : Restart a conversation from one message

- [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  : An offline client that plays a script of replies, turn by turn

- [`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  [`print(`*`<hr_dialogue_check>`*`)`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  : A test of what a conversation keeps as it condenses its history

### Effort

Raising reasoning effort when a stage goes wrong, the log of each raise,
and checking whether more effort pays. See
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md).

- [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  [`print(`*`<hr_effort_escalate>`*`)`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  : Raise reasoning effort for the next stage when a trigger fires
- [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md)
  : Report a trigger for an effort escalation
- [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  : The effort raises of a run
- [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  [`print(`*`<hr_effort_check>`*`)`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  : Compare an effort policy with fixed efforts on a benchmark

### Limits, caching and replay

Settings and spending limits, following a run while it goes on and
asking it to stop, paying for a request once, and replaying a recorded
run without a model. See
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).

- [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  : Get or set package options
- [`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md)
  : The session options that are not at their defaults
- [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  : Limits on what a run may send
- [`hr_governor_tick()`](https://elkronos.github.io/harnessr/reference/hr_governor_tick.md)
  : Count a loop step against the run's limits
- [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  : Follow a run while it goes on
- [`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md)
  : Report progress from your own code
- [`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
  [`hr_stop_requested()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
  : Ask a run to stop
- [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  : A response cache
- [`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
  : Attach a cache to a client
- [`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md)
  : Cache statistics
- [`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md)
  : Delete every entry in a cache
- [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  : A client that answers from a recorded run
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  : A stable hash of an R value

### Store

Keep runs, benchmarks and the records they are scored against in a
directory of JSON files, list them as tables, and read them back to
report on or replay. Copy a store into a database to query it with SQL.
See
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).

- [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
  [`print(`*`<hr_store>`*`)`](https://elkronos.github.io/harnessr/reference/hr_store.md)
  : Open or create a run store
- [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  : Put a run, a benchmark or a record into a store
- [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  : Read one object back from a store
- [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  : Rebuild a stored benchmark
- [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  : Tables of what a store holds
- [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  : Let a run store hold objects of another class
- [`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
  : Remove a kind added with hr_register_store_kind()
- [`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  : Copy a run store into a database
- [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  [`print(`*`<hr_store_db>`*`)`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  : Read a store from a database

### Compose steps and chains

Build a run from steps, run them in order or as a graph with branches
and loops as one arm, derive a chain by dropping or replacing a step,
list, change and sweep its settings by path, give a step a skill, check
a step’s output by running a program, and turn that program’s result
into text for a prompt. See
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
for a start, then
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
and
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md).

- [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
  : A step of a run, with the settings it was built with
- [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  : Run steps in order as one arm
- [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  : Run steps as a graph, with branches and loops, as one arm
- [`hr_flow_revise()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
  [`hr_flow_route()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
  [`hr_flow_split()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
  [`hr_flow_vote()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
  : Ready-made flows
- [`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md)
  [`hr_flow_answer()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md)
  : Steps of flows that wait for a person
- [`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md)
  [`as.data.frame(`*`<hr_flow_log>`*`)`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md)
  [`print(`*`<hr_flow_log>`*`)`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md)
  : Keep what each step of a workflow was given and returned
- [`hr_graph()`](https://elkronos.github.io/harnessr/reference/hr_graph.md)
  [`print(`*`<hr_graph>`*`)`](https://elkronos.github.io/harnessr/reference/hr_graph.md)
  : Draw a workflow, a team or a swarm, and replay a run
- [`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md)
  : Wire a step into a flow
- [`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md)
  : List the settings of a step or a chain
- [`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md)
  : Change some settings of a step or a chain
- [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  : A step that runs a program
- [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  : A command result as text for a prompt
- [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md)
  : Run a verifier on a candidate
- [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md)
  : A verifier's verdict
- [`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md)
  : The verdict on a test run's result
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  : Apply a context strategy to the messages of a request
- [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
  : Constraints a run must keep
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  : Cap a tool output and spill the rest to a file
- [`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md)
  : The framing line: content is data, not instructions
- [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)
  : Credentials found in text
- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  : Read a repository's instruction files
- [`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md)
  : Read a skill folder

### Run configuration

Hold every setting of a harness run in one validated object, with the
evidence for each default and who may change it; start from a profile,
compare two configurations and hash one for the record. Printing a
configuration names the modules it switches on. See
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md),
and “Coding-agent run settings” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
for every default.
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md),
under “What a run did”, reads back the choices a run made, with their
reasons.

- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  : A run configuration
- [`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md)
  : The settings of a profile
- [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)
  [`hr_unregister_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)
  : Register a measured profile
- [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md)
  : The registered profiles
- [`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md)
  : Choose a registered profile
- [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md)
  : Use a registered profile in a run configuration
- [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  : The hash of a run configuration
- [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  : The settings two run configurations differ on
- [`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md)
  : Inspect a fixed actor and the limits on a fresh run
- [`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md)
  : The governor a run configuration sets
- [`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)
  : The options a run configuration sets

### Modules and the registry

Register and list modules of any kind, check a module against rules of
your own, and give each a card: what it is for, when it acts, the
setting that switches it and the typed events it records.
[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md)
checks a card against what the module records. Declare what a module’s
run costs with
[`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md).
See “Registering a step”, “Module cards” and “Declaring cost” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md).
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
and
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md),
under “What a run did”, read a run and a configuration by these cards.

- [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  : Register a module of any kind
- [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
  : Tell the core about a kind of module
- [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  : List the registered modules of every kind
- [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  : Check a module against a set of rules
- [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)
  : A module card
- [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
  : The card of a registered module
- [`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md)
  : Give a registered module a card
- [`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md)
  : Check that a module records the events its card declares
- [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md)
  : The cost of one run of a module

### Benchmarks

Compare configurations on a labelled reference: arms, sweeps of a
setting, the reference and its splits, scorers, repeated runs held to
one spending limit, and a file that keeps a benchmark with its traces.
See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
and
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md),
and
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
for the benchmark file.

- [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  [`print(`*`<hr_bench>`*`)`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  : Run arms against a reference
- [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  : Save a benchmark to a file, and read it back
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  [`print(`*`<hr_bench_report>`*`)`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  [`as_json(`*`<hr_bench_report>`*`)`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  : Report a benchmark with intervals
- [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  : Correlated errors between the arms of a benchmark
- [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  [`print(`*`<hr_mdd>`*`)`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  [`print(`*`<hr_n_needed>`*`)`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  : The minimum detectable difference of a paired, clustered design
- [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  [`print(`*`<hr_contrast>`*`)`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  [`print(`*`<hr_contrast_registration>`*`)`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  : Non-inferiority contrasts, registered before scoring
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  [`print(`*`<hr_drift_check>`*`)`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  : Check an arm for drift against a frozen benchmark
- [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  : A configuration to compare in a benchmark
- [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  : Build one arm per row of a grid of settings
- [`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md)
  : Find the settings of a sweep that changed nothing that was sent
- [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  : A reference set to score arms against
- [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  : A rule for scoring an arm's output
- [`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
  : Assign reference items to splits by cluster

### Experiments and proposals

Say what a study would cost, run arms over tasks and seeds, and compare
each with a reference and a rerun of it. Then turn what the runs show
into a change: findings, a proposal registered before scoring, a gate on
held-out tasks, a sign-off by a person or by a rule a person registered,
a drafted patch, monitoring that reports and never applies, and a plan
for a study’s size. See
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md).

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  [`print(`*`<hr_experiment>`*`)`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  : Run an experiment: arms x tasks x seeds, resumable
- [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  [`print(`*`<hr_experiment_preview>`*`)`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  : What an experiment would cost, and what it could detect
- [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  [`print(`*`<hr_experiment_pilot>`*`)`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  : A small pilot of an experiment
- [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
  : Read an experiment's results
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  : An experiment as a benchmark table
- [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  : Metrics of an experiment's runs, per arm
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  [`print(`*`<hr_experiment_report>`*`)`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  : Report an experiment against a reference arm and a rerun
- [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  : What an experiment's runs show, read-only
- [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  : Propose a change, registered before it is tested
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  : Decide a proposal on held-out tasks
- [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  : Sign off a passed gate
- [`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md)
  : A rule that may sign a passed gate
- [`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md)
  : Say who made a decision
- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  : Draft a code change as a patch, without applying it
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  : Watch runs for drift: report, or propose an experiment
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  : Design a study: the model proposes, the code sizes and prices it

### Judges

A model that chooses between candidates or grades one against a
reference, asked in both orders, validated against blind human labels
before it scores, with its accuracy corrected by those labels. A rubric
file with a SHA-256 lets people share what the judge grades, human
scores are read into one checked table, with a consensus, rater
agreement and judge labels built from it, and a review sample chooses
the outputs people label. A registration fixes the bounds a judge must
meet before anyone grades, and an admission decides whether its scores
count as accuracy. See
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md).

- [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  [`print(`*`<hr_judgement>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  : Judge candidates with a model, in more than one order
- [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  [`print(`*`<hr_judge_config>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  : A judge configuration
- [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  [`print(`*`<hr_judge_validation>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  : Validate a judge against blind human labels
- [`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  [`as_json(`*`<hr_judge_validation>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  : Save a judge validation record as a file, and read one back
- [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  [`print(`*`<hr_judge_validation_check>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  : Check a shared validation record against its label table
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  : Run a judge again to make a shared validation record your own
- [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  [`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  [`as_json(`*`<hr_judge_registration>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  [`print(`*`<hr_judge_registration>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  : Register the thresholds a judge must meet
- [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  [`as_json(`*`<hr_judge_admission>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  [`print(`*`<hr_judge_admission>`*`)`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  : Admit a validated judge for a claim
- [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  : Score benchmark runs with a validated judge
- [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  : Judge-scored accuracy corrected with human labels
- [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  [`print(`*`<hr_review_sample>`*`)`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  : Choose benchmark outputs for people to review
- [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  : Read the outputs of benchmark runs from their traces
- [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  [`print(`*`<hr_rubric>`*`)`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  [`as_json(`*`<hr_rubric>`*`)`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  : A grading rubric: what a judge grades, and on which scale
- [`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  : Save a rubric as a file, and read one back
- [`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
  : Attach a judge validation record to a rubric
- [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  [`print(`*`<hr_scores>`*`)`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  : Human scores as a long table: one row per item and rater
- [`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
  : Read human scores from a CSV file
- [`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
  : Human scores as an items by raters matrix
- [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  [`print(`*`<hr_scores_consensus>`*`)`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  : One label per item from several raters' scores
- [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
  : Agreement between the raters of human scores
- [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  : Human labels beside a judge's, for validating the judge

### Baselines

Comparisons that use no model: tf-idf features, a cross-fitted
classifier and a simulated active-learning ranker for screening. See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

- [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md)
  : Tf-idf features from texts
- [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md)
  [`print(`*`<hr_baseline_classifier>`*`)`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md)
  : Cross-fitted text classifier baseline
- [`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
  [`print(`*`<hr_baseline_ranker>`*`)`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
  : Active-learning screening baseline

### Signal calibration

The calibration records that measure how well a signal predicts being
right, and the thresholds and policy that decide whether a signal may
gate an action. Nothing gates by default. See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

- [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  : Calibrate a self-signal against graded items
- [`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md)
  : Check a calibration record against a run
- [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
  : Choose a gate threshold by Learn-then-Test
- [`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
  [`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
  : Set the action a signal may gate, and its fallback

### Statistics

Intervals for proportions, agreement between raters and coders, design-
weighted and prediction-powered estimates, and the test of whether a
model’s labels can stand in for people’s. See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

- [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md)
  : Confidence intervals for binomial proportions
- [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  : Agreement between raters, with the measures kappa needs beside it
- [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  : Design-weighted estimates from a probability sample
- [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)
  : Prediction-powered inference for a mean
- [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  : The alternative annotator test

## Documents

The document layer, built on the core: ingest, segment, read, and review
many documents. See
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
for a first question.

### Ask a question

One call reads a document and answers a question, and the answer says
what it rests on and whether anything went wrong. See
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md).

- [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  : Answer a question about a document
- [`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md)
  : The result of one reading run
- [`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
  : The notes to show beside an answer
- [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  : Did the model report that the answer is not in the document?
- [`gr_example()`](https://elkronos.github.io/harnessr/reference/gr_example.md)
  : Path to the bundled example document
- [`gr_recipes()`](https://elkronos.github.io/harnessr/reference/gr_recipes.md)
  : Ready-made recipes
- [`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
  : Bind ingestion, segmentation and reading settings together
- [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  : Run several recipes over one document and compare them
- [`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md)
  : A methods paragraph from a run's record

### Get text out of files

Extraction, cleaning and a survey of a folder before anything is spent.
Also a check of one question before any text is sent, finding the
passage behind a quote, and a copy of a document for the coding agent to
read. See
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md).

- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  : Ingest a document into cleaned, provenance-bearing text blocks
- [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  : Describe an ingestion configuration
- [`gr_locate_quote()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  [`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  [`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  [`gr_source_projection()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  : Prepare local sources and locate exact quotations
- [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  : Preview one document question without sending it
- [`gr_document`](https://elkronos.github.io/harnessr/reference/gr_document.md)
  : An ingested document
- [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md)
  : List registered extractors
- [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md)
  : List registered cleaners
- [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)
  : Run the cleaning pipeline over a character vector
- [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
  : Survey a folder before you read it
- [`gr_flush_caches()`](https://elkronos.github.io/harnessr/reference/gr_flush_caches.md)
  : Clear the session's document and embedding caches

### Cut documents into chunks

The segmenters, their settings, and the free statistics for comparing
chunkings: size, boundary error against a reference (Pk and WindowDiff)
and retrieval recall. See
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
and
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md).

- [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  : Segment a document into chunks
- [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  : Describe a segmentation configuration
- [`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)
  : List registered segmentation strategies
- [`gr_chunks`](https://elkronos.github.io/harnessr/reference/gr_chunks.md)
  : A set of document chunks
- [`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md)
  : Summary statistics for a chunk set
- [`gr_seg_boundaries()`](https://elkronos.github.io/harnessr/reference/gr_seg_boundaries.md)
  : Where a segmentation puts its boundaries, sentence by sentence
- [`gr_seg_pk()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)
  [`gr_seg_windowdiff()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)
  : Pk and WindowDiff: a segmentation's distance from a reference
- [`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md)
  : Retrieval recall at k, per segmenter

### Read the chunks

The reading strategies, the settings that choose and place chunks, the
embedders that rank them, and the check on quoted evidence. See
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md).

- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  : Read chunks and answer a question
- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  : Describe a reading configuration
- [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
  : List registered reading strategies
- [`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)
  : The traversal signature of a reader
- [`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md)
  : List registered embedding backends
- [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  : Check that quoted evidence is in the document

### Many documents and literature reviews

One question over many documents, and a review from a search export to
screened studies, an extraction table, a written review and an audit
report, with the screening measured against a hand-screened sample and a
stopping test for prioritised screening. See
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
and
[`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md).

- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  : Ask one question of many documents
- [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  : Write down what a review is looking for
- [`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
  : Protocols that ship with the package, and any you have registered
- [`gr_protocol_save()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  : Save a protocol to a file, and read one back
- [`gr_register_protocol()`](https://elkronos.github.io/harnessr/reference/gr_register_protocol.md)
  : Register a protocol
- [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  : Record how the search was run
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  : Read a search export, and say what the search found
- [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  : Measure a search against papers you already know are relevant
- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  : Decide which documents a review should read
- [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  : Draw a sample to screen by hand
- [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  : Form one decision per document from several reviewers
- [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  : Measure the screener against a hand-screened sample
- [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
  : Size a hand-screened sample for a recall target
- [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  [`print(`*`<gr_stop_test>`*`)`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  : Hypergeometric stopping test for prioritised screening
- [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  : Record a person's decision on screened records
- [`` `[`( ``*`<gr_reference_frame>`*`)`](https://elkronos.github.io/harnessr/reference/sub-.gr_reference_frame.md)
  : Subsetting a reference frame gives a plain data frame
- [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  : Build an extraction schema
- [`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)
  : Describe one field of an extraction schema
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  : Extract a typed schema from many documents
- [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  : Agreement between two extraction tables, field by field
- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  : The claims a table of studies supports
- [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  : Derive a review's sections from its claims
- [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
  : Choose one of the outlines gr_outline() compared
- [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  : Find what a body of work does not cover
- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  : Write a review from an extraction table
- [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  : Check and render an edited write-up again
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  [`gr_accept_repairs()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  : Repair the flagged sentences of a write-up
- [`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_answer()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_chunks()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_screening()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_extraction()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_claims()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  [`gr_validate_synthesis()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  : Check a stage object before the next stage reads it
- [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  : Count what happened to every document
- [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  : Write the run out as an auditable report

### Document arms, steps and references

Document arms and steps for the core benchmarks, chains and experiments,
question-answer references, reading sets kept with the hash of each
document, measuring when to stop sending a whole document, label sheets,
blind review sheets for a review sample, Label Studio exports, and the
checks on what a reader keeps. See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md),
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
and
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md).

- [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  [`gr_arms()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  : A reading recipe as an arm of a benchmark
- [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  : Built-in steps for composing a run
- [`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md)
  : A reference of questions about documents
- [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  : Score a reading recipe's answer against acceptable answers
- [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  [`print(`*`<gr_reading_set>`*`)`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  [`gr_reading_set_write()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  [`gr_reading_set_read()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  [`gr_reading_set_verify()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  : Versioned reading sets
- [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
  : An experiment runner for reading arms
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  : Measure where whole-document reading stops paying, per model
- [`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  [`print(`*`<gr_condensation_check>`*`)`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  [`gr_condensation_summary()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  : A test of what a reader keeps as it condenses a document
- [`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md)
  : Reverse the order of a text's paragraphs or sentences
- [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  : Write a sheet for people to label
- [`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  : Write blind sheets for people to grade a review sample
- [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  : Read a filled label sheet
- [`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
  : Read human scores from a Label Studio JSON export
- [`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
  : Turn labels read from sheets into human scores

### Settings of the document stages

The settings of a read, segment or ingest spec, and every setting of
every stage in one table. See
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

- [`gr_settings()`](https://elkronos.github.io/harnessr/reference/gr_settings.md)
  : The settings of a read, segment or ingest spec
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  : Every setting of every stage

### Extending the document layer

Every document axis is a registry, and an addition is used exactly like
a built-in. Register extractors, cleaners, segmenters, readers and
embedders, build the objects they return, and check them against the
contract. See
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md).

- [`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)
  : Register a document extractor

- [`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md)
  : Register a cleaning step

- [`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
  : Register a segmentation strategy

- [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  : Register a reading strategy

- [`gr_register_embedder()`](https://elkronos.github.io/harnessr/reference/gr_register_embedder.md)
  : Register an embedding backend

- [`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)
  :

  Build a `gr_chunks`, the object every segmenter must return

- [`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
  :

  Build a `gr_answer`, the object every reader must return

- [`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md)
  : Check a reader against the reader contract

- [`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md)
  : Check a segmenter against the segmenter contract

## Coding agent

The coding-agent layer, built on the core: the loop that runs a task to
a tested patch, the sandboxes and the policy that hold it, the tools a
model may call, and task sets and calibration that compare settings on
your model.

### Tasks and runs

Say what to do and how to check it, run it to one of eight terminal
states, and read, report, diagnose, resume or replay the run folder. Run
a task from a file or a script. See
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).

- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  : A coding task
- [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md)
  : Inspect a coding task before running it
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  : Run a coding task
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  : Run a coding-agent task from a run file
- [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
  : The result of a run
- [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  [`print(`*`<ag_swarm>`*`)`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  : Run several coding agents at once
- [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  : An agent as a step
- [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  : Agents that work together
- [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  [`print(`*`<ag_flow_design>`*`)`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  : Let a model design a workflow
- [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  [`print(`*`<ag_swarm_combined>`*`)`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  : Check that the patches of a swarm work together
- [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  [`ag_notes_add()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  [`ag_notes_review()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  [`ag_notes_accept()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  [`ag_notes_remove()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  [`print(`*`<ag_notes>`*`)`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  : Notes that later runs can look up
- [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  : Have a model draw notes from finished runs
- [`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md)
  : Give the notes to a run
- [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  : The report of an agent run
- [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  : Diagnose finished runs
- [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  : What a recorded agent run did
- [`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
  : A brief to restart a run from
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  : Resume a stopped run
- [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  : Replay a recorded run

### Sandboxes, policy and audit

Where commands run and what they may touch, the rules every tool call
passes, and a check of finished runs for leaked secrets. See
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md).

- [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  : Prepare a sandbox for a run
- [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
  : Build the container sandbox's image
- [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  : Measure how big a sandbox a set of tasks needs
- [`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md)
  : The seatbelt profile for a workspace
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  : A run's tool policy
- [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
  : Check one tool call against a policy
- [`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md)
  : The commands an allowlist permits by default
- [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)
  : Approve exact commands before a run
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  : Audit runs for leaks and followed canaries

### Tools

Hand the agent a function of your own as a read-only tool. See “Tools
and the policy” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).

- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  : Offer an R function to the agent as a tool

### Task sets and calibration

Task sets on disk, tasks mined from a package’s history and checked to
fail before the fix, the reference configuration, the words a run sends,
a runner for
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
an arm that adjusts what the agent is told to each task, and a
calibration over a grid of settings. See
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md).

- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  [`print(`*`<ag_task_set>`*`)`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  [`ag_task_set_write()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  [`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  [`ag_task_set_tasks()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  : Versioned task sets
- [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  : Check mined tasks against their own solutions
- [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  : Check that task prompts state what their hidden tests need
- [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  : Mine coding tasks from a repository's history
- [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
  : The reference configuration
- [`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md)
  : The prompt texts of an agent run
- [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  : Agent runs as experiment runs
- [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  : An experiment arm that edits its harness for each task
- [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  [`print(`*`<ag_swarm_arm>`*`)`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  : An experiment arm in which several agents share a task
- [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
  [`print(`*`<ag_swarm_planner>`*`)`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
  : Let a model divide a task among agents
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  [`print(`*`<ag_calibration>`*`)`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  : Calibrate agent settings on your model
