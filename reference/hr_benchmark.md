# Run arms against a reference

Runs every arm on every item of the chosen split(s) of `reference`,
`runs` times, scores each output with `scorer`, and returns one row per
cluster x item x arm x run. Rows are ordered that way, and the runs are
made in the same order.

## Usage

``` r
hr_benchmark(
  arms,
  reference,
  runs = 5,
  client,
  scorer = hr_scorer_exact(),
  split = "test",
  governor = NULL,
  seed = 1
)

# S3 method for class 'hr_bench'
print(x, ...)
```

## Arguments

- arms:

  An
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  or a list of them, with unique names.

- reference:

  An
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md).

- runs:

  The number of times each arm runs on each item: a whole number, at
  least 1. Use 5 or more; fewer warns.

- client:

  The client passed to the arms in `ctx$client`, or `NULL` for arms that
  call no model.

- scorer:

  An
  [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md);
  [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  by default.

- split:

  The split or splits of the reference to run on.

- governor:

  An
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  the whole benchmark is held to, or `NULL` to take the limits from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).

- seed:

  The seed of the arms' private random stream, one number in the range
  [`set.seed()`](https://rdrr.io/r/base/Random.html) takes: at most
  `.Machine$integer.max` either side of 0.

- x:

  An `hr_bench`.

- ...:

  Ignored.

## Value

An object of class `hr_bench`, a data frame with one row per cluster x
item x arm x run and the columns

- `cluster`, `item`, `arm`, `run`, `split`:

  The run, arm and item the row records.

- `correct`:

  `TRUE` or `FALSE`, or `NA` on every run of an item with no label (its
  `failure_kind` is still recorded).

- `outcome`:

  The output as the scorer saw it (see
  [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)).

- `failure_kind`:

  The reason a wrong run was wrong: `"parse_failure"`, `"refusal"`,
  `"not_in_document"`, `"wrong"`, `"budget_stop"` or `"error"`; `NA`
  when it was correct.

- `tokens_in`, `tokens_out`, `tokens_reasoning`, `tokens_cached`:

  The run's prompt and reply tokens over its model calls, and the
  reasoning and cached input tokens among them that the provider
  reported.

- `usd`:

  The run's cost in dollars, every request priced at its own model,
  embeddings included, as
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  prices it: 0 for requests a cache or a recording answered, `NA` when a
  model has no price.

- `usd_provenance`:

  The source of the token counts behind the cost, over the requests that
  were paid for: `"reported"` when the provider reported them all, else
  `"counted"` when they were counted with the model's own tokenizer,
  else `"estimated"`; `"none"` when the run paid for no request, and
  `NA` when a request does not say.

- `seconds`:

  The run's wall-clock time.

- `draw_index`:

  The draw index the run was given: its run number.

- `ledger_id`:

  The `run_id` of the run's own trace, which is kept in
  `attr(x, "traces")` under that name, and which every step the run
  added to the benchmark's trace, `attr(x, "trace")`, carries as
  `ledger_id`.

- `self_judged`:

  Marks a run graded by a judge on the same model as the arm: `TRUE`
  when the scorer's `judge_model` (see
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md))
  equals the model or the served model of one of the run's model
  requests, `FALSE` when the run made model requests with a known model
  and none equals it, and `NA` when the scorer names no judge model or
  the run recorded no model. The requests of a judge the arm called with
  `trace = ctx$trace`
  ([`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md))
  are left out: they graded the run's answers. The match is exact, so
  `"model-x"` and `"model-x-2026-01"` differ. A self-judged run is kept,
  and
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  adds a note about it. A judge from the family of another judged model
  (see `family` in
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md))
  is warned about once, with class `hr_judge_same_family`.

- `reportable`:

  `FALSE` for rows on the dev split, and for every row when the scorer
  is a judge whose admission did not pass (see
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)).

- `priced`, `as_of`, `certain`:

  The provenance of the run's `usd`, over the models its requests used:
  `TRUE` when every one has a price, the oldest month among their
  prices, and `TRUE` when every registry entry is a fact rather than a
  guess (see
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)).
  `NA` for a run that made no request.

- `param.<name>`:

  One column per setting the arms record: the settings of an arm built
  by
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  (`param.recipe`, `param.top_k` and so on) or by
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
  a date or a time as text, `NA` for an arm that does not record that
  setting. A setting whose values are not all single values is written
  as text. A benchmark of arms made by
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  alone has none.

Attributes record the arms (`arms`: name, version, hash, derived_from),
the reference hash, `runs`, `split`, `seed`, the scorer's name, the
scorer's provenance and the traces.
[`print()`](https://rdrr.io/r/base/print.html) shows each arm's accuracy
over the reportable rows, the mean over runs within each item and then
over items, leaving out items with no label; the dev split's accuracy,
when there is one, is shown apart in its own column, and so is the
accuracy of rows scored by a judge that failed admission, in a `triage`
column. It adds failures and cost, with the month of the prices or the
models that have none, and is descriptive only: no interval.

The `scorer_provenance` attribute is a list that says which scorer made
the scores:

- `kind`:

  `"exact"` for
  [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
  `"judge"` for
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
  `"custom"` for any other
  [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md).

- `name`:

  The scorer's name, as in the `scorer` attribute.

- `fn_sha256`:

  The SHA-256 of the scorer function's code.

- `fn_hash_method`:

  The method behind `fn_sha256`: `"deparse"`, the function's arguments
  and body as [`deparse()`](https://rdrr.io/r/base/deparse.html) writes
  them once
  [`utils::removeSource()`](https://rdrr.io/r/utils/removeSource.html)
  has taken out the source references, lines joined with a newline.
  Hashing the code instead of the source text or the serialised function
  keeps the hash the same across sessions, with `options(keep.source)`
  on or off, and with or without byte compiling. Comments and spacing do
  not change it. The function's environment is left out, so two scorers
  with the same code and different captured values share a hash. Two
  things can change it: another R version can write some code
  differently, and [`deparse()`](https://rdrr.io/r/base/deparse.html)
  writes a non-ASCII character in the code by the session's locale, so a
  scorer whose code holds one hashes differently under `LC_ALL=C` and a
  UTF-8 locale. A `\u` escape does not help, since R reads it as the
  character; build the string with
  [`intToUtf8()`](https://rdrr.io/r/base/utf8Conversion.html) to keep
  the code ASCII.

- `config_hash`, `validation_sha256`:

  For a judge: its configuration's hash and its validation record's
  `record_sha256`. `NA` for other scorers.

- `admission_sha256`, `admitted`:

  For a judge with an admission, the admission's `record_sha256` and
  whether it passed. `NA` otherwise.

[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
writes the attribute with the others.

To keep a benchmark, traces included, for a later report or as the
frozen sample of a drift check, save it with
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
and read it back with
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).

## Details

Run `r` of each arm on each item is given `ctx$draw_index = r` (see
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)),
and its `ctx$trace` carries `r` as well, so every request the run makes
through `ctx$call()`, `ctx$call_json()` or a stage called with
`trace = ctx$trace`
([`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
and the like) is sent at the run's draw, and each run is its own entry
in an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
and its own recorded draw in a
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md).
Each request a run makes with a draw index is recorded under the arm's
name as well, so a replay of a benchmark answers each arm with the
replies that arm got, even when two arms sent the same request, and
whether all the arms are replayed or some, in any order.

`hr_benchmark()` refuses an arm whose runs are not distinct draws, with
an error of class `hr_duplicate_draw`. A run of an arm on an item is a
duplicate in three cases: a cache or a recording answered one of its
requests with the same request and draw index as a request of an earlier
run; one of its replies has the provider response id of a reply in an
earlier run; or a recording served a reply without its own draw key (a
repeat after the recording ran out of draws, or a recording made without
per-draw keys). Send every request a run makes at the run's draw index.
An
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
keeps no cache, so under it an arm that leaves the index out is not
refused; under a cache it would be.

Every request is checked against `governor` before it is sent, for the
benchmark as a whole: each run's trace is held to the governor's call,
spending and token limits less what the runs before it used. A run ends
at its first refused request (the `hr_budget_refused` condition is
caught there), is recorded as `failure_kind = "budget_stop"` and counted
wrong (or `NA` on an item with no label, as below). The runs after it
are still started, so every row exists and the refusals are visible;
their requests are refused before anything is sent. With
`governor = NULL` the limits are read from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
when the benchmark starts and apply to the whole benchmark, as they
apply to one run of a reader. Those defaults suit one run (400 calls),
and a benchmark of two arms on 300 items for 5 runs needs several
thousand, so pass a governor sized for the benchmark. If any run is
stopped, `hr_benchmark()` warns (class `hr_budget_stopped`) with the
number of runs stopped, the limits that stopped them, how many of them
count against an arm (runs on the dev split or on items with no label do
not) and the first run stopped. With `governor = NULL` it also gives the
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
values behind those limits.

A reader's pre-flight check that finds the run's limits leave too little
for it raises an error of class `gr_call_cap` or `gr_cost_cap` before
any request. An arm that lets that error through, such as one that calls
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
with `trace = ctx$trace`, has the run recorded as a `"budget_stop"` as
well, with a `budget.preflight` note naming the limit in its trace, as
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
records it.

An arm that raises an error has that run recorded as `"error"`, counted
wrong, with the message in the run's trace. Every run on an item with no
label has `correct = NA`, whatever its `failure_kind`: a failure on it
cannot count against an arm when a success could not count for it. Rows
on the `"dev"` split are marked `reportable = FALSE`: dev is for tuning,
and its scores are not evidence. The reference is locked when scoring
starts (see
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)).

Two arms that resolve to the same configuration warn (class
`hr_same_config`) before anything runs: their differences could only be
run-to-run spread. Arms from
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
resolve alike when their recipes do; any other two arms when everything
but their names is the same.

Fewer than 5 runs warns (class `hr_few_runs`): with fewer, run-to-run
spread cannot be told from the differences between arms, and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
gives such a benchmark point estimates only, without intervals.

The arms run under a private random stream started from `seed`, so an
arm that samples gives the same draws on every call with the same seed,
and the caller's random state is left as it was.

## See also

[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Running a benchmark"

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
ref <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva"),
  cluster = c("a", "a", "b", "b"), split = "test")
capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
cl <- hr_mock_client(function(messages, params) {
  country <- sub("Capital of ", "", messages[[1]]$content)
  capitals[[country]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
bench
#> <hr_bench> 1 arm(s) x 4 item(s) in 2 cluster(s) x 5 run(s); split test; scorer exact_normalised
#>  arm accuracy runs wrong failed budget_stop usd   
#>  ask 0.750    20   5     0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
head(bench[, c("item", "run", "correct", "failure_kind", "draw_index")])
#>   item run correct failure_kind draw_index
#> 1   q1   1    TRUE         <NA>          1
#> 2   q1   2    TRUE         <NA>          2
#> 3   q1   3    TRUE         <NA>          3
#> 4   q1   4    TRUE         <NA>          4
#> 5   q1   5    TRUE         <NA>          5
#> 6   q2   1    TRUE         <NA>          1
```
