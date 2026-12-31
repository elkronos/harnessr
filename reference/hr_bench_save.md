# Save a benchmark to a file, and read it back

`hr_bench_save()` writes an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
result to one JSON file with everything it holds: the rows with the type
of every column, the attributes, the benchmark's trace and every run's
trace. `hr_bench_read()` reads the file back as an `hr_bench` that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
and, as the frozen benchmark,
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
use as they use the original.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
on a benchmark writes its rows only.

## Usage

``` r
hr_bench_save(bench, path)

hr_bench_read(x)
```

## Arguments

- bench:

  An `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).

- path:

  The file to write. A missing directory is created.

- x:

  The path of a file `hr_bench_save()` wrote, or its JSON text.

## Value

`hr_bench_save()` returns `path`, invisibly. `hr_bench_read()` returns
an `hr_bench`.

## Details

The file is the shared envelope of harnessr's file formats, written as
canonical JSON: `format` (`"harnessr-bench"`), `hr_schema_version` (1),
`harnessr` (the package version that wrote it) and these fields:

- `class`:

  The benchmark's class, `["hr_bench", "data.frame"]`.

- `attribute_order`:

  The names of the benchmark's attributes in their order, `names`,
  `row.names` and `class` included.

- `rows`:

  `n`, the number of rows; `row_names`, `null` for the usual 1 to `n`,
  else the row names as a typed value; and `columns`, one entry per
  column in order, each with `name`, `type` and `values`. `type` is
  `"logical"`, `"integer"`, `"double"`, `"character"` or `"factor"`, so
  a column of the `param.` settings comes back with the type it had.
  `NA` is `null` in every type. A double that is not a finite number is
  the string `"NaN"`, `"Inf"` or `"-Inf"`. A factor holds its codes as
  integers and its `levels`.

- `attributes`:

  Every attribute but `names`, `row.names`, `class`, `trace` and
  `traces`, as entries of `name` and `value`. A value is typed as a
  column is, with `type`, `values` and, for a named vector or list,
  `names`; a list has `type` `"list"` and holds typed values; a data
  frame (the `arms` table) has `type` `"data.frame"` and the fields of
  `rows`; `NULL` has `type` `"null"`. R gives `dim`, `dimnames`,
  `levels` and `tsp` a meaning of their own, so neither function takes
  an attribute by those names.

- `trace`:

  The benchmark's trace as one string: the JSON text
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes for it, without indents. `null` when the benchmark has no
  trace.

- `traces`:

  `names`, the run ids, and `values`, each run's trace as JSON text in
  the same way, in order.

A trace is kept as text so that it reads back exactly as
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads the file
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes, with its fields in their order. Another program parses the
string as a second JSON document. The traces are read back with the
reader behind
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
so they are records of class `c("hr_trace_saved", "gr_trace")`: nothing
more can be recorded on them, their `source` is the file's name (or
`"<text>"`), and they hold what
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
would give for each trace saved on its own. With
`hr_options(mask_secrets = TRUE)` each trace in the file is masked, as
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
masks one, and records its `masked` count; the rows and attributes are
written as they are.

Every other value in the benchmark comes back
[`identical()`](https://rdrr.io/r/base/identical.html) to what was
saved: the columns with their types and `NA`s, the attributes in their
order, the row names. One exception: the file is canonical JSON, which
writes a CRLF line end inside a string as LF, so a string holding one
reads back with LF. A value the file has no type for, such as a date
column, a list column, a factor with a missing level or an attribute
that holds a function, is refused by `hr_bench_save()` with an error of
class `hr_bench_unsupported` that names it, and a string that is not
valid UTF-8 with class `hr_canonical_unsupported`, before anything is
written.

`hr_bench_save()` writes to a temporary file beside `path` and renames
it, so the path holds the old file or all of the new one. It refuses,
with class `hr_file_too_large`, a file over 256 MB, the most
`hr_bench_read()` reads.

`hr_bench_read()` reads JSON only, never an R serialisation, with the
checks every harnessr file reader makes. Each refusal has class
`hr_file_error` and one of these:

- `hr_file_unreadable`:

  No such file, not UTF-8, or not JSON.

- `hr_file_rds`:

  An RDS or RData file.

- `hr_file_url`:

  A URL; only local files are read.

- `hr_file_too_large`:

  Over 256 MB.

- `hr_file_wrong_format`:

  Not a `"harnessr-bench"` file.

- `hr_file_newer`:

  An `hr_schema_version` above 1, written by a newer harnessr.

- `hr_file_unknown_field`:

  A field this format does not define, at the top level or inside
  `rows`, a column, a typed value or `traces`. Keep fields of your own
  under a top-level `extra` object, which the reader ignores.

- `hr_file_invalid`:

  A field of the wrong type or length, or values that do not fit their
  column type.

A trace in the file that is not a trace raises `gr_replay_unreadable`,
as in
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Keeping a benchmark"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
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
ref <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva"),
  cluster = c("a", "a", "b", "b"), split = "test")
capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
cl <- hr_mock_client(function(messages, params) {
  capitals[[sub("Capital of ", "", messages[[1]]$content)]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
bench <- hr_benchmark(ask, ref, runs = 5, client = cl)

f <- tempfile(fileext = ".json")
hr_bench_save(bench, f)
back <- hr_bench_read(f)
identical(back$correct, bench$correct)
#> [1] TRUE
identical(attr(back, "arms"), attr(bench, "arms"))
#> [1] TRUE
hr_trace_summary(attr(back, "trace"))[, c("calls", "tokens_in")]
#>   calls tokens_in
#> 1    20       145
```
