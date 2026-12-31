# Versioned reading sets

A reading set is a frozen list of questions over documents that reading
experiments are measured on. `gr_reading_set()` builds one from question
specifications and gives it a version, the first 12 characters of the
hash of its content: change a question, an answer, a quote or a document
and the set gets a new version. `gr_reading_set_write()` saves it as
`<name>-<version>.json`, and `gr_reading_set_read()` reads it back and
refuses a file whose content no longer matches its version (class
`gr_reading_set_changed`). `gr_reading_set_verify()` checks every
question against its document, and `gr_reading_tasks()` turns the set
into tasks for
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
with
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md).

## Usage

``` r
gr_reading_set(specs, name, root)

# S3 method for class 'gr_reading_set'
print(x, ...)

gr_reading_set_write(set, dir)

gr_reading_set_read(path)

gr_reading_set_verify(set, root, spec = NULL)

gr_reading_tasks(set, root)
```

## Arguments

- specs:

  A list of question specifications.

- name:

  The set's name: letters, digits, `.`, `_` and `-`.

- root:

  The folder the documents' paths are relative to.

- x:

  A `gr_reading_set`.

- ...:

  Ignored.

- set:

  A `gr_reading_set`.

- dir:

  The folder to write the set's file into.

- path:

  The path of a set's file.

- spec:

  The ingest specification the documents are read with, as
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  takes it; `NULL` for the defaults. Quotes are checked against the text
  it gives, so check with the ingestion the arms use.

## Value

`gr_reading_set()` and `gr_reading_set_read()` return an object of class
`gr_reading_set`, a list of `name`, `version`, `documents` (a named list
of MD5s) and `specs`. `gr_reading_set_write()` returns the file's path.
`gr_reading_set_verify()` returns a data frame, one row per question:
`id`, `document`, `document_ok` (found, with the recorded MD5),
`quote_verified` (found verbatim in the document's text; `NA` for an
unanswerable question), `answer_in_quote` and `ok`; it warns (class
`gr_reading_set_unverified`) when a row is not `ok`.
`gr_reading_tasks()` returns a named list of tasks. Each has a `hash`
made of its question, answers and quote, the set's name and version, and
the content of its document as it is under `root`, and not of where
`root` is:
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
records a task under it, so an experiment, or a
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
resumes after the document folder moved and refuses a question or a
document that changed.

## Details

A specification is a list with `id`, `document` (the document's path
relative to `root`), `question`, `answers` (the accepted answers, or
`"NOT_IN_DOCUMENT"` for a question the document does not answer) and,
for an answerable question, `quote`: one to three sentences of the
document that hold the answer, copied verbatim. Optional: `kind` (such
as `"number"`, `"name"`, `"phrase"`, `"unanswerable"`), `where` (a note
on where in the document the answer is) and `cluster` (the document by
default); each is one string, or a number, which is kept as text. The
set records each document's MD5, read from `root` when it is built.

The documents are not copied into the set: a set over private documents
can be kept and shared without them, and is useful only where they are.

## See also

[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md),
section "The same comparison as an experiment"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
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
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
root <- tempfile("docs-")
dir.create(root)
writeLines(c("Sheffield produced 12,400 units in 2024.",
             "Revenue was 45.2 million dollars."), file.path(root, "report.txt"))
set <- gr_reading_set(list(
  list(id = "units", document = "report.txt", question = "How many units did Sheffield make?",
       answers = "12,400", quote = "Sheffield produced 12,400 units in 2024."),
  list(id = "ceo", document = "report.txt", question = "Who is the chief executive?",
       answers = "NOT_IN_DOCUMENT")), name = "example", root = root)
set
#> <gr_reading_set> example, version 59549e82b172, 2 question(s) over 1 document(s), 1 unanswerable
#>   units                        How many units did Sheffield make?
#>   ceo                          Who is the chief executive?
gr_reading_set_verify(set, root)
#>      id   document document_ok quote_verified answer_in_quote   ok
#> 1 units report.txt        TRUE           TRUE            TRUE TRUE
#> 2   ceo report.txt        TRUE             NA              NA TRUE
unlink(root, recursive = TRUE)
```
