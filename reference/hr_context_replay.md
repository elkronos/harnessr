# A recorded run's history under a context strategy

`hr_context_replay()` rebuilds, step by step, the history a recorded run
grew, and runs a context strategy over it as the agent loop does: at
each request the new messages are added to what the strategy kept at the
step before, the strategy is applied with
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
and when it changes the messages, what it keeps is what that request and
the later ones grow from. A request sends the kept messages, so a
restatement of the constraints stays where the compaction that wrote it
put it.

## Usage

``` r
hr_context_replay(
  trace,
  strategy,
  budget,
  trigger = 0.7,
  constraints = NULL,
  task = NULL,
  plant = NULL,
  prices = NULL,
  client = NULL,
  labels = NULL,
  ...,
  cache_options = list(),
  summary_output_tokens = NULL
)
```

## Arguments

- trace:

  A trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  whose requests kept their prompts.

- strategy:

  The name of a registered context strategy.

- budget:

  The tokens a request may carry, as in
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md).

- trigger:

  The share of `budget` past which the strategy acts.

- constraints:

  An
  [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
  object, or `NULL`.

- task:

  Accepted and not used yet. It is kept for strategies that restate the
  task.

- plant:

  `NULL`, or a named character vector of strings to look for: at each
  step, whether each is in what the request would send.

- prices:

  `NULL`, or prices as
  [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  takes them, to price the replayed requests under a prefix cache.

- client:

  `NULL`, or a mock client for a strategy that writes summaries.

- labels:

  `NULL`, or a regular expression: the requests to replay are those
  whose label matches it. `".*"` replays every request the trace
  recorded; `"."` replays every request that has a label, since a
  request recorded with no label, or an empty one, is matched as the
  empty string. With `NULL`, the agent loop's own requests (labels
  starting `"agent.step."`) when the trace has any, otherwise every
  request except the summary and ledger ones: those labelled
  `"context.summary"` and those whose label ends `".summarise"` or
  `".ledger_propose"`. A request that is history under such a label is
  replayed only when `labels` names it.

- ...:

  Passed to
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
  such as `keep` or `recent`.

- cache_options:

  Named list of
  [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  settings for priced replay. Choose `ttl_s`, `min_prefix`,
  `breakpoints` or `tool_tokens`.

- summary_output_tokens:

  `NULL` (the default) to count the tokens of each reply the mock client
  gave to a request the strategy made, or one number of 0 or more: the
  output tokens to assume for each such request. It comes after `...`,
  so it must be given by its full name.

## Value

A data frame with one row per request: `step`, `tokens` (the replayed
prompt's tokens), `messages`, `compacted` (whether the strategy changed
the messages at that step), `summary_requests` (the requests the
strategy made of its own at that step), `summary_tokens` (the tokens of
their prompts), `summary_output_tokens` (the tokens of their replies,
see `summary_output_tokens`), and a logical column `plant_<name>` for
each planted string. Its attribute `summary` is a list with `strategy`,
`total_tokens` (the prompts of the replayed requests and of the
strategy's own), `request_tokens` (the replayed requests alone),
`summary_requests`, `summary_tokens`, `summary_output_tokens`,
`compactions`, `skipped` (the recorded requests left out of the replay,
see `labels`), `plants` (a data frame of each plant's `name`,
`first_step` it appeared in the history, `survived`, whether every
request from then on kept it, and `kept`, the share of those requests
that did), `usd` (the cache simulation's total plus `summary_usd`, `NA`
without `prices`) and `summary_usd` (what the strategy's own requests
cost, `NA` without `prices`). With `prices`, the attribute `cache` holds
the
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
result for the replayed requests.

## Details

Only the run's own requests are history. A trace also holds the requests
a run made on the side: a strategy that writes summaries records each
request for one under the label `"context.summary"`, a conversation from
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
records its summariser's under `"<label>.summarise"` and those of
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
under `"<label>.ledger_propose"`, and such a prompt (an instruction and
the transcript being folded) was never part of what the agent saw.
`labels` chooses the requests the history is rebuilt from; by default
those are the agent loop's (`"agent.step.<n>"`) when the trace has any,
and otherwise every request but the summary and ledger ones. The
requests left out are counted in the result's `skipped`. A trace whose
requests are all left out is refused.

The run's own compaction is undone first: a stubbed tool result is
restored from the earlier prompt that held it, and the restatements,
summaries and snapshots a strategy wrote are left out. So are the stubs,
summaries, restart messages and ledger blocks a conversation wrote into
the requests after its first. A summary in the first request replayed is
kept, since nothing recorded says it is not the run's task. A message
the run's own strategy dropped before any request sent it cannot be
restored, so a trace from a run that compacted is rebuilt from what its
prompts held. A message with the words of an earlier one is told from it
by its place after what the prompt kept of the one before. When what a
compaction kept and what the run then added read exactly alike, nothing
in the prompt tells them apart, and one of them may be missed.

Nothing here calls a model. A strategy whose card says it makes extra
calls (one that writes summaries) is refused unless `client` is a mock
client
([`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)),
which answers in its place.

The requests a strategy makes of its own during the replay are costed
with the requests it shortens, so that a strategy that buys shorter
prompts with extra model calls is compared on equal terms. Each request
the strategy records on the trace it is given (the built-in
`"clear_then_summary"` records its summary requests) is counted at the
step that made it: its prompt's tokens are in `summary_tokens` and in
`total_tokens`, and with `prices` it is priced as a request that reads
nothing from the cache, its prompt at the input price and its reply at
the output price. The reply's length is the mock client's, which is not
what a model would write: give `summary_output_tokens` for the tokens to
assume for each reply. A strategy that calls a model without recording
the request on the trace cannot be counted.

These requests count against the session caps of
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
such as `max_calls`, over the whole replay. When one of them is refused
at a cap the replay stops with an error, since a replay that went on
would show a strategy that no longer compacts: raise the cap for the
replay.

## See also

[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md),
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md),
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "Another context strategy, offline"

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
tr <- hr_trace()
cl <- hr_mock_client("ok")
long <- strrep("output line\n", 300)
msgs <- list(list(role = "system", content = "You fix bugs."),
             list(role = "user", content = "Fix f. The id is KEY-7."))
for (i in 1:4) {
  invisible(hr_call(cl, msgs, trace = tr, label = paste0("agent.step.", i)))
  id <- paste0("c", i)
  msgs <- c(msgs, list(
    list(role = "assistant", content = "",
         tool_calls = list(list(id = id, name = "view", arguments = "{}"))),
    list(role = "tool", tool_call_id = id, content = paste("result", i, long))))
}
rp <- hr_context_replay(tr, "clear_tool_outputs", budget = 3000, recent = 2,
                        plant = c(key = "KEY-7", first = "result 1"))
rp[, c("step", "tokens", "compacted", "plant_key", "plant_first")]
#>   step tokens compacted plant_key plant_first
#> 1    1     20     FALSE      TRUE       FALSE
#> 2    2    932     FALSE      TRUE        TRUE
#> 3    3   1844     FALSE      TRUE        TRUE
#> 4    4   1012      TRUE      TRUE       FALSE
attr(rp, "summary")$plants
#>    name first_step survived      kept
#> 1   key          1     TRUE 1.0000000
#> 2 first          2    FALSE 0.6666667
```
