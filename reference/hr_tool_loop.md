# Let a model call read-only tools until it answers

`hr_tool_loop()` sends `messages` with the tools offered, runs each tool
call the reply asks for, adds the results to the conversation and asks
again, until the model replies without a tool call or a cap is reached.
It is the small loop a reader or a check needs; the coding agent has its
own, with a sandbox and a policy.

## Usage

``` r
hr_tool_loop(
  client,
  messages,
  tools,
  model = NULL,
  max_steps = 8L,
  max_usd = 0.5,
  max_tokens = 2e+05,
  max_output = NULL,
  max_result_chars = 8000L,
  trace = NULL,
  label = "tool_loop",
  effort = NULL,
  temperature = NULL,
  continue_cut = FALSE
)
```

## Arguments

- client:

  A client.

- messages:

  The conversation to start from: a list of messages with `role` and
  `content`.

- tools:

  A list of tools from
  [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
  or one tool.

- model:

  The model, or `NULL` for the client's.

- max_steps:

  The most model requests the loop makes.

- max_usd:

  The most the loop may spend, in US dollars. It holds only for a model
  with a registered price. The built-in models have none, so set the
  prices with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  first. Without a price harnessr sends the requests, with a warning of
  class `hr_unpriced_model`, and the loop stops at `max_steps`,
  `max_tokens` or another limit of the trace. With
  `hr_options(allow_unpriced = FALSE)` it refuses them.

- max_tokens:

  The most tokens, prompt and reply, the loop may use.

- max_output:

  The output cap of each request, or `NULL` for the default. The dollar
  and token caps count every request at this cap before it is sent, so
  set it, for example to 2000. With `NULL`, a model with a large maximum
  output can pass `max_usd` on the first request, and the loop then
  stops with `"cost"` after 0 steps.

- max_result_chars:

  The longest tool result handed back to the model.

- trace:

  A `gr_trace` to record into, or `NULL` for a new one.

- label:

  The label of the requests; each is `<label>.<step>`.

- effort:

  Reasoning effort for every request of the loop, or `NULL` (the
  default) to send none; the same values as `effort` in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  including a map named by label prefix, which matches `<label>.<step>`.

- temperature:

  The sampling temperature of every request of the loop, or `NULL` (the
  default) for the session's, as in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  which also drops it for a model that takes none.

- continue_cut:

  Whether to ask once for the rest of a reply that was cut off at the
  output cap, and return the two joined. When the model calls tools
  before it is done, what it writes beside each call is part of the
  joined text. `FALSE` by default: the loop stops with `"cut_off"`.

## Value

A list of class `hr_tool_loop`:

- `text`:

  The model's last reply, `""` when it gave none. When `stop` names a
  cap or an error, that is what the model wrote beside its last tool
  call, not an answer.

- `stop`:

  Why the loop ended: `"answered"`, `"cut_off"` (the reply ended at the
  output cap, or the provider ended it early, so `text` is not all of
  it), `"steps"`, `"cost"`, `"tokens"`, another limit of the trace's
  governor, or `"error"` when a request failed.

- `steps`:

  The model requests made.

- `calls`:

  A data frame with one row per tool call: `step`, `name`, `arguments`
  (as the model wrote them), `ok` and `chars` (of the result).

- `messages`:

  The conversation as it ended.

- `error`:

  The failed request's error, or `NA`.

- `trace`:

  The trace.

## Details

Only read-only tools run here: a tool made with `read_only = FALSE` is
refused with an error of class `gr_bad_setting` before anything is sent.
A call to a tool that was not offered, a call whose arguments are not a
JSON object, and a tool that raises an error each get their error as the
call's result, so the model can correct itself; none of them stops the
loop. A result longer than `max_result_chars` is cut, and says so. A
result with bytes that are not valid UTF-8 is converted before it is
handed back.

Three caps stop the loop, each on by default: `max_steps` model
requests, `max_usd` US dollars and `max_tokens` tokens, counted from
when the loop starts. The dollar cap needs a registered price (see
`max_usd`). The dollar and token caps are added to the trace's governor
while the loop runs, so a request that would pass them is refused before
it is sent, and the trace records the refusal as for any request; the
loop then stops. The trace's other limits hold as well: those of its
governor, or on a trace without one the session's, from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
as they are when the loop starts. For a loop held only by its own caps,
give it a trace whose governor sets the others to `Inf`. Each tool call
is recorded as a `"tool"` event and a cap reached as a `"cap"` event
(see
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)).

## See also

[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "Tool calls"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md),
[`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md),
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md),
[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md),
[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md),
[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md),
[`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md),
[`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md),
[`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md),
[`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md),
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md),
[`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md),
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md),
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md),
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md),
[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md),
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md),
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md),
[`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md),
[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md),
[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
[`hr_flow_patterns`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
[`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_graph.ag_team()`](https://elkronos.github.io/harnessr/reference/hr_graph.md),
[`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md),
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md),
[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md),
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md),
[`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md),
[`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md),
[`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md),
[`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md),
[`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md),
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md),
[`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md),
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
[`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md),
[`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md),
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md),
[`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md),
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
add <- hr_tool_fn(
  hr_tool("add", "Add two numbers.",
          list(type = "object",
               properties = list(a = list(type = "number"), b = list(type = "number")),
               required = list("a", "b"))),
  function(args) as.character(args$a + args$b))
cl <- hr_script_client(list(
  list(reply = "", tool_calls = list(list(id = "c1", name = "add",
                                          arguments = '{"a": 2, "b": 3}'))),
  "The sum is 5."))
out <- hr_tool_loop(cl, list(list(role = "user", content = "What is 2 + 3?")), add,
                    model = "mock-model")
out$text
#> [1] "The sum is 5."
out$calls
#>   step name        arguments   ok chars
#> 1    1  add {"a": 2, "b": 3} TRUE     1
```
