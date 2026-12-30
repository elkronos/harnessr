# All articles

harnessr has a core and two layers on it. The core, the `hr_` functions,
sends requests to a model, holds them to limits and keeps the record of
each one. The document layer, the `gr_` functions, reads files, cuts
them into chunks and asks questions of them through the core. The
coding-agent layer, the `ag_` functions, runs a model on a task in a
copy of a repository, also through the core. The table says where to
start for each goal. Below it, each paragraph names one guide and the
functions it shows. Every guide runs offline with no API key, and once
the package is installed each one is also in R as `vignette("name")`.
This page describes the version below:

``` r

packageVersion("harnessr")
#> [1] '0.9.0.9001'
```

## Where to start

| I want to | Start with | Then |
|----|----|----|
| call a model with limits and a record | [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md) | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md), [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md) |
| ask a question of one document | [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md) (Get started) | [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md) |
| review a folder of documents | [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) |
| run a coding agent on a repository | [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) | [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md), [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md), [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md) |
| see what a run did, what it cost and why it failed | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md), [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| see which modules a configuration switches on, and whether they fired | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md), [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md) |
| replay a recorded run offline | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md), [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| compare settings before changing one | [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md) | [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md), [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md) |
| follow a long run while it goes on, or ask it to stop | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md) | [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md) |
| let a rule or a model take over a step that waits for me | [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md) | [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md), [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) |
| add a reader, tool or step of my own | [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md) | [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md) |

On the website, the [map of
harnessr](https://elkronos.github.io/harnessr/articles/map.md) shows the
main functions of each layer; choose one for what it does, its arguments
and the guide section that explains it.

## Get started

**Get started with harnessr**,
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md).
Start here. It gives the four ideas behind the package, then installing
it, connecting to a model and practising offline with
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md).
After the core in brief comes a first question about a document with
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
checked from start to finish: what the answer rests on, what it cost and
which recipe to choose. A glossary closes it.

## Core

**The core: calls, clients and results**,
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md).
One call to a model with
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and what its result holds, every kind of client
([`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md),
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md),
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md))
and the trace that records a run
([`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md))
and the typed events a harness adds to it
([`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)).
Later sections cover structured replies and the schemas that check
settings, running a program to check a reply and the credentials that
program cannot see, signals, and errors by class.

**Models, prices and tokens**,
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md).
The model registry
([`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)),
adding a model with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
or
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
setting the prices you pay, cost estimates with
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
models with no price or old prices, and counting tokens with
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
and a tokenizer of your choice.

**Context: budgets, fitting and cutting**,
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md).
The room a prompt has
([`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)),
fitting its pieces into that room
([`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)),
cutting one piece
([`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)),
and what the provider does with a prompt that is too long. Conversations
([`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md))
keep, mask or summarise their history, keep a decisions ledger and
restart from one message.

**Effort: how hard the model reasons**,
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md).
The models that take a reasoning effort, setting it per call or per
stage, and its effect on cost and the cache. Effort can also rise only
when a stage goes wrong
([`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)),
and
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
tests whether that pays.

**Limits, caching and replay**,
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).
The record a document run keeps, the spending limits harnessr checks
every request against, a governor for a benchmark or a batch
([`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)),
paying once with a cache
([`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md),
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)),
repeated draws, following a run while it goes on and stopping it
([`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md),
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)),
replaying a run from its trace with
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
and what each recipe costs.

**What a run did**,
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).
Reading a recorded run back, with no model. What it did: its events and
the choices it made
([`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md),
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)),
and one HTML page with a timeline of its steps
([`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
with `timeline = TRUE`). What it cost, request by request
([`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)),
and what a prompt cache would have cost
([`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)).
Which modules the configuration switched on, how often each fired
([`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md))
and a drawing of them
([`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)).
The same run under another context strategy
([`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)).
And why a coding-agent run failed
([`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
for one run,
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for a folder of them).

**Saving and sharing runs**,
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).
Keeping runs past the session and handing them on. Trace files
([`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)),
the HTML report of a run or a benchmark
([`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)),
with a timeline of a run’s steps (`timeline = TRUE`), a methods
paragraph for a paper
([`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md)),
the benchmark file
([`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md))
and the rubric, validation and registration files a judge needs. A run
store
([`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md))
keeps runs on one side and what they are scored against on the other,
can keep numbers without text (`content = "none"`), and
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
copies it into a database. The last section gives the rules every newer
file format follows, with test vectors.

**Composing steps into chains**,
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md).
Steps of your own and the built-in ones
([`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)),
chains run as one arm
([`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)),
branches and loops
([`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)),
registering a step and checking a module, and deriving a chain by
dropping or replacing a step. It also lists and sweeps settings by path
([`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)),
defines skills
([`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md))
and builds a draft, check and revise chain for code a model writes.

**Measuring and comparing configurations**,
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).
Reference sets and their splits
([`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)),
label sheets
([`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)),
arms and scorers, and a benchmark run under one spending limit
([`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)).
Then the report and its intervals
([`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)),
errors the arms share, and planning the size of a comparison and testing
non-inferiority
([`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)).
The rest covers checks that run a program
([`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md))
and how the code under test can forge them, baselines that use no model,
drift
([`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)),
calibrating signals and gate thresholds, and the statistics underneath.

**Judges and human review**,
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md).
A model judge
([`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)),
validating it against blind human labels
([`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)),
scoring a benchmark with it
([`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md))
and correcting its accuracy with people’s grades
([`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)).
On the human side, it covers choosing the outputs people label
([`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)),
rubrics
([`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)),
sharing and checking a validation record, and human scores read from a
table, a CSV, a label sheet or Label Studio
([`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)),
with their consensus and agreement. It ends with blind review sheets
([`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md))
and with registering a claim and admitting a judge
([`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)).

**Comparing methods and settings**,
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md).
Worked comparisons built from the evaluate and judges guides: readers on
the same questions, segmenters and chunk sizes, one setting swept over
its values, screening settings, and a judge against people’s labels,
each with its report, and a closing list of the limits those reports
share.

**Choosing how much to automate**,
[`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md).
Every step that waits for a person, and the option that lets a rule or a
model take it: commands approved beforehand
([`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)),
unclear screenings
([`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)),
a signature by rule
([`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md))
and the rest. How to choose, what always needs a person, and how a run
records who decided
([`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md)).

**Settings reference**,
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).
Every setting of every stage in one table
([`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)),
with its default and where the default came from, and the extractors,
cleaners, segmenters, readers, embedders and recipes. A setting with a
walkthrough links to the guide section that tests it. “Where defaults
come from” says which defaults are provisional, and the coding agent’s
run settings
([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md))
are listed with their values.

## Documents

**Getting text out of files**,
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md).
The files
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
reads: PDFs, Word files, web pages and scans with OCR; sections and
headings; every cleaner
([`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
[`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md));
and surveying a folder with
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
before you spend anything.

**Cutting documents into chunks**,
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md).
The segmenters
([`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)),
chunk size, overlap, minimum size and context lines, segmenters that
call a model, and comparing chunkings with
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md),
[`gr_seg_pk()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)
and
[`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md).

**Choosing how the model reads**,
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md).
The reading strategies
([`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md))
and the recipes built on them, what each costs, choosing and placing
chunks, embeddings, citations and checking the evidence an answer quotes
([`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)),
questions that assume something false, and the first checks to make when
an answer surprises you.

**Many documents and literature reviews**,
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md).
One question over many documents
([`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)),
and a review from a search export to an audit report: the protocol,
screening
([`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md))
with calibration and recall against a hand-screened sample, several
reviewers, extraction
([`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)),
claims, synthesis
([`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md))
and the audit report
([`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)).

**Extending harnessr**,
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md).
Registering your own extractors, cleaners, segmenters, readers and
embedders
([`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
and the others), declaring their calls and cost
([`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md)),
registering a module of any kind with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
and checking it against the contract
([`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)).
The kinds beyond documents are here too: a read-only tool for the coding
agent
([`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)),
a verifier, sandboxes and loops, and a kind of object in the run store
([`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)).
A module card
([`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md))
says what a module is for, the setting that switches it and the events
it records;
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
counts from a trace how often each fired, and
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
draws which are on.

## Coding agent

**Coding agent: runs from task to patch**,
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
A coding task
([`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md))
run to a terminal state
([`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)):
the sandbox
([`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)),
the tools, the policy on every call
([`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)),
the test gate and repair rounds, the caps, stopping a run
([`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
or a STOP file), resuming it
([`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)),
replaying it
([`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)),
the run folder and its report
([`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)),
why a run did not pass, reading one finished run
([`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md))
or a folder of them
([`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)),
several agents at once and whether their patches work together
([`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)),
notes from earlier runs
([`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)),
and the container a real-model run needs
([`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)).

**How the coding agent works**,
[`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md).
One run followed from start to end, with a diagram of each stage: making
the sandbox, one tool call, trimming the conversation
([`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)),
the test gate and repair, the patch, and going on after a stop
([`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)).
Each stage lists the settings that change it, and a table says which
file holds it.

**Run configuration: profiles, caps and who sets what**,
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md).
The settings a coding-agent run reads
([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)),
with their defaults and the “Modules on:” line a printed configuration
shows above its settings; the three profiles
([`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md));
the hash that names a configuration
([`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md))
and the difference between two
([`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md));
the caps a run holds to
([`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md))
and how a person switches one off on purpose; settings that may only be
made stricter; and settings a model may set.

**Coding agent safety: policy, sandboxes and caps**,
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md).
The policy rules
([`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)),
the check of protected paths after every call, what the copy, container
and macOS sandboxes each isolate, the credentials hidden from commands,
auditing runs with canaries
([`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)),
and running the agent from a script
([`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)).

**Experiments, calibration and proposals**,
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md).
What a study would cost before you run it
([`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)),
comparing settings over tasks and seeds and at equal spend
([`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
an arm that adjusts what the agent is told to each task
([`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)),
an arm in which several agents share a task
([`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)),
divided by you or by a model
([`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)),
task sets and tasks mined from a package’s history
([`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)),
calibration
([`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)),
and the path from runs to a change: findings
([`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)),
a proposal registered before scoring
([`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)),
a held-out gate
([`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)),
sign-off
([`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)),
a drafted patch
([`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)),
monitoring
([`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md))
and planning a study
([`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)).

## Upgrade

**Upgrading from older versions**,
[`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md).
The old names from readgpt and v1, the names that replace them, and the
behaviour that changed.
