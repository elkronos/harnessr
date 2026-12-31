# Core primitives and their callers

Every function the core exports under the `hr_` prefix must have a
caller: a function in the document layer (`R/doc-*.R`) or a test that
uses it. A primitive with neither has no reason to be in the core, and
is removed or moved into a `doc-` file. This file lists each exported
`hr_` function with its callers, and says why the ones the document
layer does not call stay in the core.

The list was made from the installed namespace on 2026-11-22, and the
core functions renamed from gr\_ to hr\_ were added on 2026-11-25:
document layer callers with the boundary test’s parsing
(`tests/testthat/helper-boundary.R`, functions only, plus the schemas
`R/doc-*.R` builds at load), and test callers by searching
`tests/testthat/test-*.R`. A test in
`tests/testthat/test-contract-files.R` fails when an `hr_` export is
missing from the tables below or a row names one that is not exported.
Update this file when an `hr_` export is added, removed or gains or
loses its last caller.

## Called by the document layer

| Function | Callers in the document layer | Tests |
|----|----|----|
| [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md) | `agreement_part()`, `reviewer_summary()` | test-core-stats.R, test-screen-reviewers.R, test-fix2-core-stats-alpha.R |
| [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md) | [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md) | test-core-bench.R, test-core-bench-report.R, test-fix-experiment-arm.R, test-fix2-core-bench-arm.R |
| [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md) | `cost_stuff()`, [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md), [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) and 14 more | test-adversarial.R, test-claims.R and 8 more |
| [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) | `answer_request()`, `ledger_answer()`, `read_ensemble()` and 8 more | test-adversarial.R, test-backend.R and 43 more |
| [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md) | [`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md), [`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md) | test-core-contract.R |
| [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md) | [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md), `doc_arm_run()`, [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) and 4 more | test-adversarial.R, test-cache-replay.R and 27 more |
| [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md) | `read_refine()`, under a read’s `context_policy`; `fit_gap_lines()`, under [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)’s | test-context-policy.R, test-synth-context.R |
| [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md) | `check_context_policy()`, which resolves the `context_policy` of a read and of [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | test-context-policy.R, test-synth-context.R |
| [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md) | the reader cost functions: `cost_extract()`, `cost_map_reduce()` and the rest | test-conformance.R, test-core-schema.R |
| [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md) | [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md), `call_failure()`, `cap_gap_lines()` and 36 more | test-adversarial.R, test-claims.R and 24 more |
| [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md) | `read_escalation()`, under a read’s `effort_mode = "escalate"` | test-effort-escalate.R, test-fix2-core-effort-escalate.R |
| [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md) | `read_ensemble()`, `read_iterative()` and `read_screen()`, which report triggers | test-effort-escalate.R |
| [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md) | `check_embedder()`, `read_iterative()`, `rerank_prefilter()` and 2 more | test-backend.R, test-cache-replay.R and 14 more |
| [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md) | [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md), [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md) | test-question-preview.R |
| [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md) | `batch_item_usd()`, `extract_item_usd()`, [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md) and 3 more | test-compare-cost.R, test-core-ledger-records.R and 15 more |
| [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md) | `screening_recall()` | test-core-stats.R |
| [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md) | `check_client()` | test-adversarial.R, test-audit-header.R and 124 more |
| [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md) | `batch_item_usd()`, `call_failure()`, `extract_item_usd()` and 5 more | test-cache-replay.R, test-context.R and 10 more |
| [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `check_embedder()`, `corpus_key()`, `embed_counter()` and 14 more | test-adversarial.R, test-backend.R and 71 more |
| [`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md) | [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md), the agent layer’s [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | test-config-wiring.R |
| [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md) | the read, segment and ingest schemas (`.gr_read_schema` and the others) | test-core-schema.R, test-settings.R |
| [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md) | `reviewer_summary()`, `screening_recall()` | test-core-stats.R |
| [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md) | [`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md) | test-core-bench.R, test-core-bench-report.R |
| [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md) | `register_doc_layer()`, which adds the six document kinds; the agent layer’s `register_agent_layer()` adds tool, sandbox and loop | test-core-kinds.R, test-registry-modules.R |
| [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md) | `register_doc_layer()`, which adds corpus summaries and label sheets to the run store | test-core-store-kinds.R, test-doc-store-kinds.R |
| [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md) | `label_rubric()`, which checks the rubric [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md) and [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md) take | test-core-rubric.R, test-labels.R |
| [`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md) | the read, segment and ingest schemas | test-core-schema.R, test-settings.R |
| [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md) | test-core-bench.R, test-fix2-core-bench-scorer.R |
| [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md) | [`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md), [`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md) | test-core-scores.R, test-label-studio.R, test-labels.R, test-fix2-core-bench-scores.R |
| [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md) | `read_ensemble()`, `read_iterative()`, `read_preview()` | test-core-signals.R, test-fix-util-store.R |
| [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md) | [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md), [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md) | test-compose.R, test-reading-options.R |
| [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md) | [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md) | test-core.R, test-parallel.R and 1 more |
| [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md) | [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md), `check_reader_governor()`, `claims_cost_stage()` and 10 more | test-adversarial.R, test-backend.R and 71 more |
| [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md) | `audit_cost()`, `corpus_cost()`, [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) and 4 more | test-bench-ctx.R, test-compare-cost.R and 20 more |
| [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md) | `corpus_row()`, [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) and `print.gr_answer()` | test-backend.R, test-cache-replay.R and 8 more |
| [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md) | `cut_piece()`, which the merge, `hierarchical` and `preview` packers call under a `context_policy`, the merges of [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) included | test-context-policy.R, test-synth-context.R |
| [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md) | `cap_gap_lines()`, `screen_opening()` and `seg_contextual()` | test-context-policy.R, test-core.R and 5 more |
| [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md), [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md), [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | test-core-schema.R, test-adversarial.R |

## Entry points the document layer is handed

A person builds a run with these: a client, its cache or replay, the
model registry and the tokenizer. The document layer receives the client
and the trace they make. Reading benchmarks and methods reports also
call
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
directly. Nothing in these functions knows about documents, which is why
they are core.

| Function | Tests | Why it is core |
|----|----|----|
| [`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md) | test-headers.R and test-client-round6.R | Reads the API key a client sends, for any provider. |
| [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md) | test-backend.R, test-cache-replay.R and 20 more | Wraps any R function as a client. |
| [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md) | test-adversarial.R, test-backend.R and 34 more | An on-disk response cache for any client. |
| [`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md) | test-cache-replay.R, test-compat-legacy-keys.R and 2 more | Empties a response cache. |
| [`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md) | test-adversarial.R, test-backend.R and 34 more | Attaches a response cache to any client. |
| [`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md) | test-cache-replay.R, test-compat-legacy-keys.R and 5 more | Counts the entries, hits and misses of a response cache. |
| [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md) | test-backend.R, test-effort.R and 7 more | Wraps an ellmer chat as a client. |
| [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md) | test-core-models-file.R, test-fix-transport.R | Registers models and their prices from a CSV file, for any provider. |
| [`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md) | test-core-names.R | The context window and output cap of any registered model. |
| [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md) | test-hardening.R | Lists the model registry. |
| [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md) | test-adversarial.R, test-backend.R and 57 more | Adds or corrects a model in the registry the budgets and costs read. |
| [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md) | test-adversarial.R, test-backend.R and 22 more | A client that answers from a saved trace, for any run. |
| [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md) | test-adversarial.R, test-core.R and 5 more | Chooses the tokenizer every token count uses. |
| [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md) | test-core-trace-events.R | Lists the events of any trace, its local steps under whatever label they carry, its errors, refusals and budget stop. |
| [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md) | test-core-trace-html.R, test-fix-ui-report.R, test-fix2-core-ledger-json.R | Writes one trace, several traces, a benchmark or a conversation as a single HTML page with no script, for a reader without R. |
| [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md) | test-core-trace-read.R | Reads any trace file back as a trace that takes no new requests. |
| [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md) | test-cache-replay.R, test-core-bench.R and 16 more | Writes any trace to a file that hr_replay_client() reads. |

## Evaluation and shared tools

The tests below exercise each function. Reading benchmarks use
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
and
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md).
Document tools use
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
and
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md).
The agentic reader uses
[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md)
and
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md).
Synthesis uses
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
and quotation checks use
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md).

| Function | Tests | Why it is core |
|----|----|----|
| [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md) | test-core-stats.R | The alternative annotator test: whether model labels can stand in for a person’s, on any labelled items. |
| [`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md) | test-core-signals.R | Applies a signal policy to a recorded signal, for any module. |
| [`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md) | test-core-splits.R | Assigns any reference items to splits by cluster. |
| [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md) | test-core-baseline.R | A cross-fitted text classifier baseline for any labelled items. |
| [`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md) | test-core-baseline.R, test-doc-stop.R | An active-learning screening baseline for any items with text. |
| [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md) | test-core-bench-review.R | Reads the reply text of any benchmark run from its trace, and refuses a trace that keeps none. |
| [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md) | test-core-bench-file.R | Reads any benchmark file back as the benchmark it was saved from. |
| [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md) | test-core-bench-file.R | Writes any benchmark, its column types, attributes and traces to one JSON file. |
| [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | test-core-bench.R, the other test-core-bench files, test-scorer-provenance.R | Runs any arms against a reference set and records the scorer’s provenance. |
| [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md) | test-experiment.R, test-run-metrics.R, test-study-honesty.R, test-fix-experiment-arm.R, test-fix2-core-bench-experiment.R | Runs any arms on any tasks and seeds through a runner function, one line per finished run, resumable and under one budget; the agent layer gives it a runner. |
| [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md) | test-experiment.R, test-fix-calibrate-intervals.R | Turns any experiment into the table [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) reads, on the task and seed pairs every arm finished. |
| [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md) | test-experiment.R, test-fix2-core-bench-experiment.R | Sums any experiment’s runs per arm: success, terminal states, steps, tokens, dollars, cost per solved task; a run of unknown cost is left out of the cost columns and counted in `usd_unknown`. |
| [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md) | test-experiment-preview.R | Runs a few tasks of any experiment in a folder of their own, and measures what a run costs and how often runs disagree. |
| [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md) | test-experiment-preview.R | Says what any experiment would cost and could detect, with no call and nothing written. |
| [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md) | test-experiment.R, test-fix-experiment-arm.R, test-fix2-core-bench-experiment.R | Reads any experiment’s results file, leaving out a line a crash cut off. |
| [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md) | test-experiment-report.R, test-experiment-acted.R, test-experiment.R, test-fix-calibrate-intervals.R | Labels each arm of any experiment against a reference and its rerun, from an interval that allows for the number of arms compared unless `adjust = "none"`: detected, equivalent within a margin, or not detected. |
| [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md) | test-command.R, test-fix3-core-util-hash.R; the agent layer’s [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md) versions task sets with it | A stable SHA-256 hash of any R value, the one the core’s cache keys use. |
| [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md) | test-window-probe.R, test-fix-probe.R, test-fix2-core-transport-probe.R | Measures how much of any model’s window it uses well, priced and capped before any request. |
| [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md) | test-core-signals.R, test-labels.R | Calibrates a self-signal against graded items, for any module. |
| [`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md) | test-core-signals.R | Says whether a calibration record is valid for a run. |
| [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md) | test-compose.R | Runs any steps in order as one arm, and derives a chain by dropping or replacing a step. |
| [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md) | test-flow.R, test-flow-save.R, test-flow-once.R, test-flow-workers.R | Runs any steps as a graph with branches, joins and limited loops as one arm. |
| [`hr_flow_revise()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | test-flow-patterns.R | Wires any three steps as draft, check and revise, up to a limit. |
| [`hr_flow_route()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | test-flow-patterns.R | Sends any item to the one step a choice names. |
| [`hr_flow_split()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | test-flow-patterns.R | Gives any parts of a job to steps of their own and merges what they return. |
| [`hr_flow_vote()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | test-flow-patterns.R | Puts any question to several steps and counts the answers. |
| [`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md) | test-flow-wait.R | Lists the steps of any saved flow that wait for a person. |
| [`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md) | test-graph.R | Keeps what each step of any flow was given and returned, as text, in memory. |
| [`hr_graph()`](https://elkronos.github.io/harnessr/reference/hr_graph.md) | test-graph.R, test-agent-graph.R | Draws any flow, chain or links as a page to explore, and replays a run; other layers draw their objects with it. |
| [`hr_flow_answer()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md) | test-flow-wait.R | Records a person’s answer to any waiting step, with a changed input or a refusal. |
| [`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md) | test-flow.R | Says which steps any step follows, when it runs and how often it goes back. |
| [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md) | test-command.R, test-hardening-secrets.R, test-fix2-core-verify-command.R | Turns any command step’s result into masked text of a set length for a prompt. |
| [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) | test-config.R, test-fix-run-loop.R | One validated run configuration with the evidence and permissions of every setting, for the agent layer and the experiment runner. |
| [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md) | test-config.R | Lists the settings two run configurations differ on, for reports and experiments. |
| [`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md) | [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md) | test-agent-preview.R |
| [`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md) | test-governor-loop.R | The governor a run configuration’s budget caps set, for the agent loop. |
| [`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md) | the agent layer’s [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | The session options a run configuration sets: secret masking and the outbound secret guard. |
| [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md) | test-config.R, test-fix-run-loop.R | A stable hash of a run configuration, recorded with each run so a result traces to its settings. |
| [`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md) | test-config.R | The settings a run profile (laptop, automated, scale) changes. |
| [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md) | test-profiles.R | Lays a registered profile under the settings a person gave, and records it in the hash. |
| [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md) | test-profiles.R | Records a measured profile for a model, task family and objective; it may never change caps, safety or acceptance. |
| [`hr_unregister_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md) | test-profiles.R | Removes a registered profile. |
| [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md) | test-profiles.R | The registered profiles with their measured quality loss. |
| [`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md) | test-profiles.R | The profile a run should use for an objective, within the quality loss it accepts. |
| [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md) | test-context-strategy.R | The hard rules of any run, restated after compaction. |
| [`hr_trace_targets()`](https://elkronos.github.io/harnessr/reference/hr_trace_targets.md) | test-trace-targets.R | Compares each reply with a target for its label, even in a trace without prompts. |
| [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md) | test-cache-sim.R | Lays out any trace’s stored prompts and recorded tokens in order, for the cache simulator and any reader of a run. |
| [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md) | test-cache-sim.R | Replays any trace’s requests against a prefix cache and prices them; it reads only stored prompts, so any layer’s runs can be costed under another cache. |
| [`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md) | test-cache-sim.R | Sets a cache simulation beside the cached tokens a provider reported, so the simulation is judged before its figures are used. |
| [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md) | test-card.R | Describes a module of any kind in a fixed form, which the registry, the conformance check and the indicators read; nothing in it names a kind. |
| [`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md) | test-card.R | Checks that a module of any kind records the events its card declares, from traces alone. |
| [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md) | test-context-strategy.R, test-fix-context.R | Runs a context strategy on any list of messages before a request; the history given is not changed. |
| [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md) | test-context-strategy.R | Reads back the text a context strategy removed, from the prompts a trace stored; any layer that compacts a history needs it to audit what was cut. |
| [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md) | test-context-replay.R, test-fix-context.R | Replays any recorded run under any registered context strategy, offline, and shows which planted strings each request kept. |
| [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md) | test-context-replay.R, test-fix-context.R | Puts several context strategies side by side on one recorded run: tokens, compactions, planted strings kept and cost, with the requests a strategy makes of its own counted in the tokens and the cost. |
| [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md) | test-core-bench-ni.R, test-core-bench-sim.R | A non-inferiority contrast between arms, registered before scoring. |
| [`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md) | test-injection-suite.R | A system prompt line saying that any file, tool output or document is data, not instructions; off by default. |
| [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md) | test-secret-canary.R | The credential variables whose values appear in any text, by name only, so a run withholds output that carries one. |
| [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md) | test-trace-decisions.R | The choices the harness, a model or a person made during any run, read back from its trace with their reasons. |
| [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md) | test-core-bench-drift.R, test-fix2-core-bench-drift.R | Checks an arm for drift against a frozen benchmark. |
| [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md) | test-findings.R | What any experiment’s runs show per arm, read-only: pass rates, costs, unstable and unsolved tasks. |
| [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md) | test-propose-gate.R | Registers a proposed change as a contrast, hashed before it is tested, with its search tasks and budget. |
| [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md) | test-propose-gate.R, test-fix-gates.R, test-fix2-core-improve-gate.R | Decides a proposal on held-out tasks run after it was registered, within its budget; by default it fails when a run of either arm has no score, ended in an error or a budget stop, or was never started. |
| [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md) | test-propose-gate.R, test-fix-gates.R, test-fix2-core-improve-gate.R | Records who accepts a passed gate: a person, or a rule registered with the proposal; changes nothing. |
| [`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md) | test-propose-gate.R, test-study-designer.R | A person states before a study when its gate may be signed without one; the gate must have checked everything. |
| [`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md) | test-decided-by.R | Says whether a person, a rule or a model made a decision, for any record that keeps who decided. |
| [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md) | test-monitor.R, test-fix2-core-bench-experiment.R | Compares two windows of any run log for drift in pass rate, cost and denials; reports or proposes, never applies. |
| [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md) | test-study-designer.R, test-fix2-core-bench-ni.R | A model proposes a hypothesis and arms; the code sizes and prices the study. |
| [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md) | test-proposals-scope.R, test-fix2-core-improve-patch.R | Writes a proposed code change as a patch into a drafts folder; the repository is only read. |
| [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md) | test-effort-escalate.R | Compares any effort policy with fixed efforts on a benchmark, with the non-inferiority test. |
| [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md) | test-effort-escalate.R, test-fix2-core-effort-escalate.R | The effort raises an escalation policy made on any run’s trace. |
| [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | test-pipeline-options.R | Says how far any benchmark’s arms fail on the same items. |
| [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md) | test-core-signals.R, test-fix-gates.R, test-fix2-core-signal-gate.R | Chooses a gate threshold by Learn-then-Test. |
| [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md) | test-core-bench.R, test-claims.R, test-fix-governor-cost.R | Limits on what a run may send, which a benchmark shares across its arms. |
| [`hr_governor_tick()`](https://elkronos.github.io/harnessr/reference/hr_governor_tick.md) | test-governor-loop.R, test-fix-governor-cost.R | Counts a loop step against any run’s step and time limits, and records the refusal past them. |
| [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md) | test-run-watch.R, test-run-stop.R, test-agent-lifecycle.R | Reports any run’s requests, tool calls, questions and spend as they happen, to a function or a file, and changes nothing about the run. |
| [`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md) | test-run-watch.R | Reports one event from any code to the watches in force, and does nothing without one. |
| [`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md) | test-run-stop.R, test-agent-lifecycle.R | Asks any run that has a folder to stop, from any process: the next request is not sent. |
| [`hr_stop_requested()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md) | test-run-stop.R | Says whether the watched run was asked to stop, for any loop to check. |
| [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md) | test-instructions.R | Reads a repository’s instruction files, such as AGENTS.md, in order under a size cap, and keeps their rules as constraints. |
| [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | test-core-judge.R, test-judge-draws.R | Judges any candidates with a model, in more than one order. |
| [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md) | test-judge-admission.R | Says whether a validated judge meets registered thresholds for a scoring or a replacement claim, with a reason per condition. |
| [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md) | test-core-judge.R, test-labels.R, test-judge-rubric.R | A judge configuration. |
| [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md) | test-core-judge.R | Corrects judge scores with a few human labels. |
| [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md) | test-judge-admission.R | Writes down a judge’s thresholds and claim before labelling, with a SHA-256. |
| [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md) | test-judge-admission.R | Reads a judge registration file as plain data and checks its SHA-256. |
| [`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md) | test-judge-admission.R | Writes a judge registration as a canonical JSON file another language can check. |
| [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md) | test-core-judge.R, test-judge-rubric.R, test-judge-validation-file.R | Says whether a validation record still holds for a judge configuration. |
| [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md) | test-core-judge.R, test-labels.R, test-judge-rubric.R, test-judge-admission.R | Validates a judge against blind human labels. |
| [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md) | test-judge-validation-file.R, test-fix-judge-report.R | Runs a judge again on shared items to make a shared validation record a session record. |
| [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md) | test-judge-validation-file.R | Recomputes a shared validation record’s figures from its label table, with no model calls. |
| [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md) | test-judge-validation-file.R | Reads a judge validation file as plain data, checks its SHA-256 and marks the record as from a file. |
| [`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md) | test-judge-validation-file.R | Writes a judge validation record as a canonical JSON file another language can check. |
| [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md) | test-core-bench-ni.R, test-fix2-core-bench-ni.R | The minimum detectable difference of a paired, clustered design. |
| [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md) | test-card.R | Reads back the card a module of any kind was registered with; the core keeps cards apart from the kinds’ own registries. |
| [`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md) | test-card.R | Attaches a card to a module of any kind already registered; the agent layer carded its built-in tools and loop with it, through the core only. |
| [`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md) | test-card.R | Draws the registered modules as an SVG, on or off under a configuration by the cards alone; the printed configuration’s “Modules on:” line uses the same rule. |
| [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md) | test-agent-diagnose.R | Counts each carded module’s events in any trace, by the card alone; [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md) lists it per run. |
| [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md) | test-registry-modules.R | Lists the registered modules of every kind in one table, through each kind’s `get` function; nothing in it names a kind. |
| [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md) | test-core-bench-ni.R, test-fix2-core-bench-ni.R | The number of items needed to detect a given difference. |
| [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md) | test-observation-cap.R, test-fix2-core-context-observation.R | Caps any tool output at a token count, keeping its start and end, and spills the full text to a file. |
| [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md) | test-core-stats.R, test-core-judge.R | Prediction-powered inference on any scores. |
| [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md) | test-core-bench.R | Adds items to a reference set. |
| [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md) | test-registry-modules.R | Registers a module of any kind through the `set` function the kind’s layer gave; the document layer’s kinds run their gr_register\_\*() checks. |
| [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md) | test-core-bench-ni.R, test-core-bench-sim.R, test-fix2-core-bench-ni.R | Registers contrasts with a reference before scoring. |
| [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | test-core-bench-report.R and the other test-core-bench files, test-fix-judge-report.R | Reports a benchmark with intervals. |
| [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md) | test-core-bench-review.R | Draws any benchmark’s outputs for people to review: a stratified random sample with known probabilities for estimates, or an order by priority for triage. |
| [`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md) | test-judge-validation-file.R | Adds a judge validation record to a rubric for sharing, leaving `rubric_sha256` as it was. |
| [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md) | test-core-rubric.R, test-judge-validation-file.R | Reads a rubric file as plain data and checks its SHA-256. |
| [`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md) | test-core-rubric.R | Writes a rubric as a canonical JSON file another language can check. |
| [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | test-core-bench.R, test-core-judge.R, test-fix2-core-bench-scorer.R | A scoring rule for exact matches, for any outputs. |
| [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md) | test-core-judge.R, test-judge-rubric.R, test-admission-gate.R | Scores benchmark runs with a validated judge, gated by its admission. |
| [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md) | test-core-scores-views.R | Krippendorff’s alpha between the raters of any scores, through [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md). |
| [`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md) | test-core-scores-views.R, test-fix2-core-bench-scores.R | Spreads any scores into the items by raters matrix the agreement, alternative annotator and reference functions take. |
| [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md) | test-core-scores-views.R, test-fix2-core-bench-scores.R | One value per item from several raters on any scale; ties and unsettled disagreements stay `NA` and are counted. |
| [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md) | test-core-scores-views.R | Pairs any judge’s verdicts with the consensus of people’s scores for [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md), checking the rubric when the judge has one. |
| [`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md) | test-core-scores.R | Reads human scores from any UTF-8 CSV file into the long table. |
| [`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md) | test-compose.R, test-command.R | Builds a step or a chain again with some settings changed by “step.setting” path, for any steps with schemas. |
| [`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md) | test-compose.R | Lists every setting of a step or a chain by path, with its value, default, range and evidence. |
| [`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md) | test-skill.R | Reads a skill folder a person chose, for a step of any chain; nothing in it knows about documents. |
| [`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md) | test-core-signals.R | What a signal may do, and what happens when it may not. |
| [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md) | test-core-signals.R, test-fix-util-store.R | The self-signals a run recorded. |
| [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | test-command.R, test-settings-table.R, test-fix2-core-verify-command.R | A chain step that runs a program the user names and reads its result, for any chain. |
| [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md) | test-sweep.R | Builds one arm per row of a grid of settings, for any module with a schema. |
| [`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md) | test-sweep.R | Finds the settings of a sweep that changed nothing that was sent. |
| [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md) | test-core-baseline.R | Tf-idf features from any texts, behind the baselines. |
| [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md) | test-tool-keys.R | A tool definition any request may offer a model through `hr_call(tools =)`; the calls come back unrun. |
| [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md) | test-tool-loop.R | A tool definition paired with the function that answers it, marked read-only or not, for any loop that runs tools. |
| [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md) | test-tool-loop.R, test-fix2-core-tool-loop.R | Lets a model call read-only tools until it answers, under caps on steps, dollars and tokens and, on a trace with no governor, the session’s limits, for any reader or check. |
| [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md) | test-trace-events.R, test-fix-ui-report.R | Records a typed event of any run on a trace: a tool call, policy decision, compaction, cap, guard or checkpoint. |
| [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md) | test-verifier-kind.R | What any verifier returns: passed, failed, or error when it could not tell. |
| [`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md) | test-verifier-kind.R | The verdict on a parsed test run, wherever it ran; no expectations, out of memory or an odd ending is an error. |
| [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md) | test-verifier-kind.R | Runs a registered verifier, such as a test suite or a quote check, on any candidate. |

## Conversations, called by the tests only

A person holds a multi-turn chat with these. The document layer reads
documents in single requests and has no conversation to keep, so it
calls none of them. Nothing in them knows about documents: a turn is a
string with a role, a tag and an origin, and each request is an ordinary
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
which is why they are core.

| Function | Tests | Why it is core |
|----|----|----|
| [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md) | test-conversation.R | Adds a turn to any conversation without sending it, such as a tool’s output. |
| [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md) | test-chat-turn.R, test-core-trace-html.R, test-fix2-closing.R | Sends one user turn of any conversation and returns the rows it added, for a chat interface. |
| [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | test-conversation.R | Keeps the turns of a chat with any client, under one trace and one governor. |
| [`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md) | test-conversation-check.R | Builds benchmark arms that play one scripted dialogue under each way of condensing a conversation, with any client. |
| [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md) | test-conversation-check.R | Reads recall, lure intrusion, correction uptake and cost per arm from a dialogue check’s benchmark. |
| [`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md) | test-conversation-ledger.R | Returns the decisions ledger of any conversation, items or the log of changes. |
| [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md) | test-conversation-ledger.R, test-fix2-closing.R | Adds an item to any conversation’s ledger, citing the turns it rests on. |
| [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md) | test-conversation-ledger.R | Changes an item of any conversation’s ledger in place. |
| [`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md) | test-conversation-ledger.R | Asks the conversation’s model for ledger changes and applies those that pass code checks. |
| [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md) | test-conversation-ledger.R | Replaces an item of any conversation’s ledger and keeps the old one, marked. |
| [`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md) | test-conversation-restart.R | Starts any conversation over from one message that carries the user’s own words and the ledger. |
| [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) | test-conversation.R, test-fix2-closing.R | Sends the next user turn of a conversation through [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) and records the reply. |
| [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md) | test-script-client.R, test-conversation-mask.R | An offline client that plays a script of replies and checks each request against its turn, for any multi-turn exchange. |
| [`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md) | test-conversation-mask.R, test-conversation-summary.R | Returns any turn of a conversation by id, a masked or summarised one included. |
| [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md) | test-conversation-mask.R, test-conversation-summary.R | Sends masked or summarised turns of any conversation whole again. |

## The run store, called by the tests only

A person keeps runs and the records they are scored against with these,
after a run returns. The document layer writes nothing to a store, and
no run function takes one. Nothing in them knows about documents: a run
is a trace, a benchmark is an `hr_bench`, and a record is one of the
core’s own classes or a kind another layer registered with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
which is why they are core.

| Function | Tests | Why it is core |
|----|----|----|
| [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md) | test-core-store.R | Opens or creates a store of one side, runs or heldout, for any runs. |
| [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md) | test-core-store.R | Rebuilds any stored benchmark with its runs’ traces for [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md). |
| [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md) | test-core-store-db.R | Reads any store a database holds with the same readers as a directory. |
| [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md) | test-core-store.R, test-core-store-kinds.R, test-doc-store-kinds.R | Reads any stored run, benchmark or record back, checking its hash. |
| [`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md) | test-core-store-db.R | Copies any store into a DBI database, one transaction per object. |
| [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md) | test-core-store.R, test-core-store-kinds.R, test-doc-store-kinds.R | Lists the stored records of any kind. |
| [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md) | test-core-store.R, test-core-store-kinds.R, test-doc-store-kinds.R, test-fix2-core-ledger-json.R | Writes any trace, benchmark, core record or registered kind to a store, refusing calls from inside a module or step. |
| [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md) | test-core-store.R, test-fix-util-store.R | Lists any stored runs, one row each, with their own costs. |
| [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md) | test-core-store.R | Lists the score rows of any stored benchmarks. |
| [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md) | test-core-store.R | Lists the steps of any stored runs. |
| [`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md) | test-core-store-kinds.R | Removes a kind [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md) added, so a package can register it again on its next load; the store’s own kinds cannot be removed. |

## Preparing documents

| Function | Callers | Tests |
|----|----|----|
| [`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) | test-source-locations.R |
| [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) | test-question-preview.R |
| [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) | test-question-preview.R |
| [`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md) | [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md) accepts the result | test-source-locations.R |
| [`gr_locate_quote()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) | test-source-locations.R |
| [`gr_source_projection()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md) | [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) | test-source-locations.R |

## The agent layer’s exports

The coding-agent layer (`R/agent-*.R`, prefix `ag_`) uses only the
core’s exports. Its own exports are listed here so each has a caller on
record; the test above checks only `hr_` names.

| Function | Callers | Tests |
|----|----|----|
| [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md) | a person, then [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | test-agent-lifecycle.R, test-agent-e2e.R |
| [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md) | [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) | test-agent-preview.R |
| [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | a person, `dev/agent-smoke.R` | test-agent-lifecycle.R, test-agent-e2e.R, test-fix-run-loop.R, test-fix2-agent-tool-function.R |
| [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md) | a person, the `harnessr-agent` script | test-agent-cli.R, test-fix2-agent-cli.R |
| [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md) | a person, after runs | test-agent-audit.R, test-fix-audit.R, test-fix2-agent-audit.R |
| [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md) | a person, after runs | test-agent-diagnose.R, test-fix-diagnose-cache.R |
| [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md) | a person, after runs | test-agent-trace-mine.R, test-fix2-agent-trace-mine.R |
| [`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md) | a person, after runs | test-agent-restart-brief.R |
| [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md) | a person, reading a run folder | test-agent-lifecycle.R |
| [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md) | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) at the end of every run | test-agent-report.R, test-agent-e2e.R, test-fix2-agent-report.R |
| [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md) | a person, after a STOP file or an error | test-agent-resume.R, test-fix-run-loop.R, test-fix2-agent-tool-function.R |
| [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md) | a person, to check a run reproduces | test-agent-resume.R, test-fix-run-loop.R |
| [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md) | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md), [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md), [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md) | test-agent-sandbox.R, test-agent-sandbox-container.R, test-fix-sandbox-alias.R, test-fix2-agent-tool-function.R |
| [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md) | a person, once, before a container run | test-agent-sandbox-container.R |
| [`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md) | the seatbelt sandbox, a person reading what it allows | test-agent-seatbelt.R |
| [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md) | a person, before a study, to set a container’s `memory` and the runs at once | test-agent-size.R, test-agent-sandbox-container.R, test-fix2-agent-tool-function.R |
| [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md) | a person, to offer an R function of theirs to the agent through `tools.extra` | test-agent-tool-function.R, test-fix2-agent-tool-function.R |
| [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md) | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | test-agent-policy.R, test-fix-shell-scan.R |
| [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md) | the loop, before every tool call | test-agent-policy.R, test-fix-shell-scan.R |
| [`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md) | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) when `safety.command_allowlist` is on | test-agent-policy.R |
| [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md) | a person, for `ag_run(approve_rules = )` | test-agent-policy.R |
| [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md) | [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md), [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md) | test-run-metrics.R, test-fix2-agent-tool-function.R |
| [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md) | a person, for the `arms` of [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md) | test-harness-edits.R |
| [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md) | a person, for the `arms` of [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md) | test-agent-swarm.R |
| [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md) | a person, for the `parts` of [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md) or the `planner` of [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) | test-agent-swarm-planner.R |
| [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md) | a person, for [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md), or [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md) in a benchmark | test-agent-step.R, test-agent-step-coding.R |
| [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md) | a person, for [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md), or [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md) in a benchmark | test-agent-team.R, test-agent-team-coding.R |
| [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md) | a person | test-agent-flow-design.R, test-agent-flow-design-coding.R |
| [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md) | a person, for [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md), or [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md) in a benchmark | test-agent-flow-design.R |
| [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) | a person | test-agent-swarm-tool.R |
| [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md) | a person, on what [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) returned | test-agent-swarm-tool.R |
| [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a person, to open a folder of notes on a repository | test-agent-notes.R |
| [`ag_notes_add()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a person | test-agent-notes.R |
| [`ag_notes_review()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a person | test-agent-notes.R |
| [`ag_notes_accept()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a person | test-agent-notes.R |
| [`ag_notes_remove()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a person | test-agent-notes.R |
| [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md) | a person, on finished runs | test-agent-notes.R |
| [`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md) | a person, for `knowledge.sources` of [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) | test-agent-notes.R |
| [`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md) | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md), a person | test-prompt-sets.R |
| [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md) | a person, [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md), `dev/build-toy-tasks.R` | test-task-sets.R, test-fix2-agent-tool-function.R |
| [`ag_task_set_write()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md) | a person, `dev/build-toy-tasks.R`, `dev/mine-tasks.R` | test-task-sets.R |
| [`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md) | a person | test-task-sets.R |
| [`ag_task_set_tasks()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md) | [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md) | test-task-sets.R, test-mine-tasks.R |
| [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md) | [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md) | test-task-sets.R |
| [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md) | a person, `dev/mine-tasks.R` | test-mine-tasks.R |
| [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md) | a person, `dev/mine-tasks.R` | test-mine-tasks.R, test-fix2-agent-tool-function.R |
| [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md) | a person, [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md) | test-task-review.R, test-mine-tasks.R, test-fix2-agent-review.R |
| [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md) | a person, with a budget | test-calibrate.R, test-fix-calibrate-intervals.R |

## Without a caller

None. Every exported `hr_` function has a caller in the document layer
or a test.

## Other parts of the core under review

- `tests/testthat/fixtures/boundary/allowed.csv` holds only its header:
  the core makes no call into the document layer. The last three calls
  went with the module registry.
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  reads embedders through the embedder kind’s accessor instead of
  calling `resolve_embedder()` and `lexical_embed()`, and
  `segment_effort()` (`R/core-effort-static.R`) reads a segmenter’s
  `effort_label` through the segmenter kind’s accessor instead of
  calling `segment_effort_label()`, which is deleted.
- `tests/testthat/fixtures/boundary/doc-uses-internal.csv` lists the
  core functions that are not exported and that the document layer still
  uses. The list may only shrink.
- The refactor plan also named an effective-window probe. It is
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  (`R/core-transport-probe.R`), listed above. Everything else in the
  core reads a model’s context window from the model table
  ([`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
  filled by
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md));
  the probe changes that table only when called with `register = TRUE`.
