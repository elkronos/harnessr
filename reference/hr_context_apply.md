# Apply a context strategy to the messages of a request

`hr_context_apply()` runs a registered context strategy on a list of
messages and returns what the next request should carry. The messages
given are not changed; keep the full history and apply the strategy
again before each request.

## Usage

``` r
hr_context_apply(
  strategy,
  messages,
  budget,
  trigger = 0.7,
  keep = 0.5,
  recent = 4L,
  constraints = NULL,
  client = NULL,
  model = NULL,
  trace = NULL,
  summary_model = NULL,
  summary_max_output = NULL,
  test_tools = "run_tests",
  write_tools = c("edit", "create"),
  summary_effort = NULL,
  summary_prompt = NULL
)
```

## Arguments

- strategy:

  The name of a registered context strategy.

- messages:

  A list of messages, as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes them. A message may carry a `source`, one string naming where
  its text came from (such as `"task"` or `"tool:bash"`); it is kept
  here, never sent. A summary a strategy writes has source `"summary"`,
  a restatement `"constraints"`.

- budget:

  The tokens a request may carry: the model's context window less its
  output cap. The trigger and keep shares are of this.

- trigger:

  The share of `budget` past which the strategy acts.

- keep:

  The share of `budget` it cuts down to. At most `trigger`.

- recent:

  The newest messages that are never cut.

- constraints:

  An
  [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
  object, or `NULL`.

- client:

  A client, for strategies that ask a model to summarise.

- model:

  The model whose tokenizer counts the messages.

- trace:

  A trace the summary request, and a compaction event when the messages
  changed (see
  [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)),
  are recorded in, or `NULL`.

- summary_model:

  The model that writes a summary, or `NULL` for the client's own.

- summary_max_output:

  `NULL` (the default) for the client's output cap, or the most tokens
  the summary request of `"clear_then_summary"` may write. A summary cut
  off at the cap is not used.

- test_tools:

  The names of the tools whose calls are test runs, for
  `"state_snapshot"`. `"run_tests"` by default, the coding agent's tool.
  A name must match in full. `character(0)` for none.

- write_tools:

  The names of the tools that change the file their `path` argument
  names, for `"state_snapshot"`: a call of one makes the earlier results
  on that file stale. `c("edit", "create")` by default, the coding
  agent's tools. `character(0)` for none.

- summary_effort:

  The reasoning effort the summary request asks for, as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes it, or `NULL` (the default) for none.

- summary_prompt:

  The instructions of the summary request, or `NULL` (the default) for
  the ones that ship.

## Value

A list with `messages`, the messages to send; `changed`, whether any
were cut; `tokens_before` and `tokens_after`; `events`, a list of the
decisions made, each a list with `point` ("compaction"), `choice`, and
the numbers behind it; and `changes`, one list for each message given
that is gone or whose text changed: its `index`, `role`, `source`,
`call_id`, `tokens`, the `sha256` of its text (with CRLF line ends read
as LF), and `action` (`"removed"`, `"stubbed"` or `"summarised"`). The
compaction event on `trace` carries the same `changes`, with
`request_ref`, the label of the last request recorded before it, whose
prompt held them in full; read their text back with
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md).

## Details

Nothing happens below the trigger: a strategy acts only when the
messages pass `trigger` of `budget` tokens, and then cuts until they are
at or under `keep` of it, or nothing more may be cut. The system message
and the last `recent` messages are never cut, and a tool result stays
with the call it answers.

- `"none"`:

  Sends every message as it is.

- `"clear_tool_outputs"`:

  Replaces the oldest tool results with a stub that names the call's id
  and the tokens left out. The call and its id stay, so the model can
  ask for the output again.

- `"clear_then_summary"`:

  Clears tool outputs first. If the messages are still over `keep`, the
  oldest are folded into one summary message written by `client`. The
  trigger is decided once, on the messages given: clearing that brings
  them under `trigger` but not under `keep` does not stop the fold. The
  summary is used only when it is complete and shorter than the messages
  it replaces. Without a client, or when the summary request fails, is
  cut off at the output cap (`summary_max_output`, or the client's own)
  or comes back no shorter, it stops after clearing and says so in an
  event with choice `"summary_skipped"` and the `reason`. With a
  `trace`, a summary that was paid for and not used is logged once as a
  `"guard"` event, and no other is asked for until the part to fold is a
  quarter larger.

- `"state_snapshot"`:

  Clears first the tool results a later call made stale. A result is
  stale when a later call is the same call again (the same tool with the
  same arguments), when the call named a file in its `path` argument and
  a later call of a tool in `write_tools` names the same file. A test
  run (a call of a tool in `test_tools`) is stale only when the same
  test run, with the same arguments, came later: a later run of other
  tests does not replace it. Two reads of one file with different
  arguments, such as two line ranges, are both kept, and so are two test
  runs with different arguments. Then, if the messages are still over
  `keep`, the oldest results go as in `"clear_tool_outputs"`. Last, one
  user message (source `"snapshot"`) states the current state: each file
  the calls touched, with the last call that did, and the start of the
  last test run's result, read before anything is cleared. When that
  result was already cleared at an earlier request, the line is carried
  over from the snapshot written then, or says that the result was
  cleared. A snapshot from an earlier request is replaced.

When the messages change and `constraints` holds any, one user message
at the end restates them. A restatement from an earlier request is
dropped first, so there is only ever one.

## See also

[`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
for a conversation that condenses its own history,
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Context strategies"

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
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
msgs <- list(
  list(role = "user", content = "Fix the bug."),
  list(role = "assistant", content = "",
       tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
  list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
  list(role = "assistant", content = "Found it."))
out <- hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1,
                        constraints = hr_constraints("Never edit tests/."))
out$messages[[3]]$content
#> [1] "[Tool output cleared: the result of call c1, 1003 tokens, was left out to save room. Call the tool again to see it.]"
out$messages[[5]]$content
#> [1] "Constraints that still hold:\n- Never edit tests/."
```
