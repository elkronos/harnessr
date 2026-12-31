# An experiment runner for reading arms

`gr_experiment_runner()` returns the `runner`
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
calls to run one reading arm on one question of a reading set: an arm is
an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
such as
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
makes, and a task is one of
[`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md).
Each run answers the question from the document with the arm, under its
own caps, and is scored by
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
against the set's answers.

## Usage

``` r
gr_experiment_runner(client, max_usd = 0.5, max_calls = 50)
```

## Arguments

- client:

  The client every run uses, or a function `(arm, seed)` that returns
  one.

- max_usd:

  The most one run may spend, in US dollars.

- max_calls:

  The most model calls one run may make.

## Value

A function `(arm, task, seed, run_dir)` returning the run's record:
`correct`, `status` (`"passed"`, `"failed"` or `"budget"`),
`failure_kind`, `spent_usd`, `calls`, `tokens_in`, `tokens_out`,
`tokens_cached`, `seconds`, `evidence_spans`, `evidence_checked` and
`evidence_verified`, plus the partial flag and coverage fields above.

## Details

The runner checks the document before creating the client and again
before saving the answer. A changed or missing file raises
`hr_experiment_changed`. Rebuild older saved task objects with
[`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
to attach the checksum. Unchanged inputs keep their earlier task hashes.
Keep the files stable during a run. These checks cannot detect an edit
undone between them. If the file changes during a run,
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
saves the other results in that batch, counts the affected attempt as
interrupted and stops. Restore the original input before resuming or
start a new experiment with new tasks.

Besides the score, a run records whether the evidence its answer cites
is in the document: `evidence_spans` is how many spans it cites,
`evidence_checked` how many of them are quotations that could be
checked, and `evidence_verified` the share of the checked ones found.
The kinds of span are those of
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md):
a span that is a chunk's own answer and not a quotation (what the
`map_reduce`, `refine` and `hierarchical` readers cite) is not checked,
so `evidence_verified` is `NA` for an answer that cites no quotation, as
it is for one that cites nothing: compare the share between arms only
where both have spans checked. A reader's own passage is compared whole,
and a quotation its reader refused for an extracted value (found, but
not stating the value) stays not found. Unlike
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md),
which checks a span against the chunk it cites, a span here is checked
against the text its reader recorded for it and otherwise against the
whole document as
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
reads it by default: it counts as found when it is anywhere in that
text, which for an arm with another cleaner may not be the text the arm
read. A run also records the tokens and calls it used, and its answer
and trace in `run_dir` (`answer.json`, `trace.json`). It writes its
running spend to `spent_usd.txt`, so a run that fails is still counted
against the experiment's budget. If a paid request has no known price,
the run reports `NA` for spending. See
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
for how the budget counts a run of unknown cost.

For an agentic read of
[`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md),
`answer.json` also records the revision, passage IDs and confirmed UTF-8
byte ranges under `source_views`. Search snippets have no exact
interval. The prepared file must match the experiment input.

`delivered_coverage`, `delivered_whole`, `delivered_cut` and
`delivered_snippet_only` count only results included in a subsequent
request with a successful reply. A read at the step limit can count as a
tool return without reaching such a request. Here `"unseen"` means no
confirmed delivery. A failed request may still have sent text, and a
successful cached reply need not involve a network.

The run records the answer's logical `partial` flag (`NA` if absent).
`chunks_prepared` counts the chunks supplied to
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md).
The agentic reader counts each chunk once. `chunks_whole` counts full
reads and `chunks_cut` counts reads limited to a prefix.
`chunks_snippet_only` counts chunks seen only through search, even if a
short chunk fits in a snippet. A full read takes precedence over both
other views. Overlapping chunks keep their separate IDs. `read_coverage`
is `"empty"` for zero prepared chunks, `"unseen"` when tools returned
none of the prepared text, `"all_prepared_chunks"` when every chunk was
returned whole, and `"incomplete"` for other measured views. It is
`"unknown"` when exposure was not measured. Unavailable counts are `NA`.
Coverage describes the prepared chunks and is recorded separately from
answer accuracy, including on a partial answer.

The seed is the draw index of every request of the run, so a client with
a response cache asks again for each seed and answers a repeat of the
same seed from the cache. Seed 0 is an ordinary request.

Caps are on by default. A person may raise one, or switch it off with
`Inf`, on purpose.

## See also

[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md),
section "The same comparison as an experiment"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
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
writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
set <- gr_reading_set(list(list(
  id = "units", document = "report.txt", question = "How many units?",
  answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
  name = "example", root = root)
runner <- gr_experiment_runner(
  hr_mock_client(function(m, p) "Sheffield produced 12,400 units."))
ex <- hr_experiment(list(fast = gr_arm("fast")), gr_reading_tasks(set, root), runner,
                    dir = tempfile("reading-"))
#> Extracting 'report.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~18 tokens (0 chars removed by cleaning).
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
ex[, c("arm", "task", "correct", "status")]
#>    arm  task correct status
#> 1 fast units    TRUE passed
#> 2 fast units    TRUE passed
#> 3 fast units    TRUE passed
#> 4 fast units    TRUE passed
#> 5 fast units    TRUE passed
unlink(root, recursive = TRUE)
```
