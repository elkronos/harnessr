# A configuration to compare in a benchmark

An arm is one way of answering the items of a reference: a prompt, a
model, a reading recipe, a baseline that calls no model at all. It is a
function `run(item, ctx)` that returns the arm's output for one item,
which the benchmark's scorer then compares with the item's label.

## Usage

``` r
hr_arm(name, run, params = list(), derived_from = NULL, version = "0.0.1")
```

## Arguments

- name:

  The arm's name: one non-blank string, unique within a benchmark.

- run:

  A function of `(item, ctx)` returning the arm's output for one item:
  what the scorer is given (see
  [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)).
  `item` is the item's payload from
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md).

- params:

  A named list of the settings that make this arm what it is, each name
  given once. They are recorded with the benchmark and reach `run` as
  `ctx$params`. A 64-bit integer in it (class `integer64`) becomes an
  ordinary number, or text when a number could not hold every digit. In
  a setting that is a JSON schema such a long one keeps its class, so
  the model is sent a number.

- derived_from:

  The name of the arm this one is built from (for an arm that reuses
  another's draws offline), or `NULL`.

- version:

  The arm's version, one string. Change it when the arm's behaviour
  changes, so results from before and after can be told apart.

## Value

An object of class `hr_arm`: a list of `name`, `run`, `params`,
`derived_from`, `version` and `hash`, a SHA-256 hash of the other five
that changes when the arm's code, settings or version do. The code is
hashed as text, with the values it names where it would find them: in
the environment it was made in (the workspace for an arm written at top
level, or the function of yours that built it) and in the environments
around that one, out to the workspace. A helper function of yours found
that way is hashed the same way, with the values it reads in turn, and
so is a function in `params` or in a plain list the code reads. A
function inside an object with a class, such as a client, is hashed by
its code alone, since what it keeps changes as it is used. The row names
and other attributes of a value count too, except row names that are
numbers, attributes that hold an environment, and what a value stores
when it is only used, such as the index of a data.table. An arm that
reads a global prompt therefore has a new hash when that prompt changes,
whether it reads it itself, through a helper, or from inside a function
that built the arm, and the same arm has the same hash in every session
and after [`saveRDS()`](https://rdrr.io/r/base/readRDS.html). A function
from a package is hashed by its code and the package's name, and what it
reads inside the package is not followed. A name is looked up this way
where the code may read it from outside: not an argument, and not a
variable the code has given a value by then, so a value left in the
workspace with the name of a local variable is no part of the hash. Code
that uses [`rm()`](https://rdrr.io/r/base/rm.html),
[`eval()`](https://rdrr.io/r/base/eval.html),
[`with()`](https://rdrr.io/r/base/with.html),
[`do.call()`](https://rdrr.io/r/base/do.call.html) or
[`globalenv()`](https://rdrr.io/r/base/environment.html) and the like
may look past its own variables, so there every name counts. A function
of yours counts whatever the code gave its name, since R passes over
what is no function when it looks for one: `score` in `score(x)` or
`sapply(x, score)` may be yours even when the code has a number of that
name. So a function left in the workspace with the name of a local
variable can give the same arm another hash: remove it, or give the
variable another name. A value the code assigns with `<<-` (a call
counter, a log, a cache) is its state, not a setting, and is not hashed,
whichever of the functions the arm reaches assigns it, so using a helper
before the arm is built does not change the hash. Of an environment `s`
that the code finds by name, the parts it reads as `s$prompt` or
`s[["prompt"]]` are hashed, except those the arm's code also assigns,
which are state too. A part that only other code changes, such as your
runner, counts as a setting: give the environment a class to leave it
out. Nothing in an environment is seen when the code uses it any other
way (hands it whole to a function, or makes the name of a part as it
runs), when it has a class, or when it sits in `params`, in a list or in
another environment (`s$sub$prompt`). A value the code reaches some
other way (with [`get()`](https://rdrr.io/r/base/get.html), from a file,
from an option) is not seen either: change `version` when such a value
changes.

## Details

`ctx` is a list with

- `client`:

  The client given to
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).

- `trace`:

  An
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  of this run alone. Every request the arm makes must be recorded into
  it (`hr_call(..., trace = ctx$trace)`): it is how the benchmark counts
  the run's tokens, dollars and refusals, and how it holds the run to
  the benchmark's limits. It carries the run's draw index and the arm's
  name as its draw scope, so a stage called with `trace = ctx$trace`
  ([`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  and the like) sends every request at the run's draw without being
  given `draw_index`.

- `governor`:

  The
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  the run is held to: the benchmark's limits less what earlier runs
  used. It is already attached to `trace`.

- `draw_index`:

  The run number, 1 to `runs`. Every request recorded in `ctx$trace` is
  sent at it unless the request names another draw index, so each run is
  its own draw: under an
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  or a
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  a request sent at one fixed draw index answers every run with the same
  stored reply, and the benchmark refuses such an arm.

- `call`:

  A shortcut, `ctx$call(messages, ...)`, for
  `hr_call(ctx$client, messages, ..., trace = ctx$trace, draw_index = ctx$draw_index)`.

- `call_json`:

  A structured call, `ctx$call_json(messages, schema, ...)`, sent as
  `call` sends one: with the benchmark's client, recorded in
  `ctx$trace`, held to its governor and at the run's draw. `schema` is a
  JSON schema (a list) the reply must meet, and `...` takes the other
  arguments of
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  such as `model`, `label` and `schema_name`. It returns the parsed
  reply, a list, when the request succeeded and the reply meets the
  schema. Otherwise it returns a failed
  [gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
  (`ok = FALSE`): the request's own result when the request failed, or
  the reply's result with the reason in `error` when the reply does not
  meet the schema. An arm that returns that result is scored as an
  error.

- `judge`:

  A judgement, `ctx$judge(candidates, ...)`, for
  `hr_judge(candidates, ctx$client, ..., trace = ctx$trace)`. `...`
  takes the other arguments of
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  and must include `rubric`. The judge's requests go out at the run's
  draw, are held to the run's governor and are folded into `ctx$trace`,
  so their cost is in the run's `usd` once. It returns the `hr_judge`
  result.

- `note`:

  A signal about this run, `ctx$note(name, value, refs = NULL)`, for
  `hr_signal(name, value, trace = ctx$trace, item_id = ctx$item_id, refs = refs)`.
  It sends no request.
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  given the benchmark reads the notes back, with the arm, run and item
  of each.

- `left`, `add_trace`:

  For requests sent outside `ctx`: `ctx$left()` says what the run may
  still use, and `ctx$add_trace(trace)` adds a trace of your own to the
  run's, or with `later = TRUE` says that you will. See
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md).

- `item_id`, `arm`, `run`, `params`:

  The item's id, the arm's name, the run number and the arm's `params`.

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "A runner for any arm"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md),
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
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
short <- hr_arm("short", function(item, ctx) {
  ctx$call(paste("Answer in one word:", item))$text
}, params = list(prompt = "one word"))
short
#> <hr_arm short> version 0.0.1
#>   params: prompt = one word 
#>   hash: 8c436eb80f4b
```
