# Register a module of any kind

`hr_register()` files a module under a kind, such as `"reader"` or
`"segmenter"`, through the same checks as that kind's own registration
function: `hr_register("reader", ...)` runs what
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
runs, so a reader named `"auto"` or with a malformed `signature` is
refused here as it is there.
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
lists the kinds and what each holds.

## Usage

``` r
hr_register(
  kind,
  name,
  fn,
  ...,
  description = "",
  calls = NULL,
  version = NULL,
  card = NULL
)
```

## Arguments

- kind:

  The kind of module, one string. A kind the package does not know is an
  error of class `hr_unknown_kind`.

- name:

  The module's name, one string. Registering a name again replaces the
  module.

- fn:

  The module's function, with the arguments its kind calls it with (see
  the kind's own registration function). For a protocol, the protocol
  object; for a step, a step or a function of `(input, ctx)`.

- ...:

  The other arguments of the kind's own registration function, by name,
  such as `signature` for a reader or `extensions` for an extractor. A
  segmenter also takes `effort_label`, a function of the segment spec
  that returns the trace label its model requests carry, or `""` when it
  sends none. A run's `effort` setting then reaches the segmenter as the
  effort for that label alone. Without it, the segmenter gets the run's
  whole effort map. A step takes the arguments of
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
  such as `params`, `input` and `output`.

- description:

  One-line description, shown by the kind's listing and by
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md).
  For a protocol, a non-empty description replaces the protocol's own.

- calls:

  The stems of the trace labels the module's model calls carry, for the
  kinds that declare them (readers, segmenters and steps). `NULL` (the
  default) declares the module's name for a reader or a segmenter and no
  stems for a step. Any other value for a kind that does not declare
  calls is an error of class `gr_bad_setting`.

- version:

  The module's own version, one string, kept in the `version` field.
  `NULL` (the default) records `NA`, or, for a step, the step's own
  version.

- card:

  An
  [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)
  describing the module, or `NULL` (the default) for none.
  [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
  reads it back and
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  holds the module to its rules. Registering a name again without a card
  drops the old one.

## Value

Invisibly, `name`.

## Details

The kinds the package brings, in the order
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
lists them:

- from the document layer, each through its own registration function:
  `"extractor"`
  ([`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)),
  `"cleaner"`
  ([`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md)),
  `"segmenter"`
  ([`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)),
  `"reader"`
  ([`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)),
  `"embedder"`
  ([`gr_register_embedder()`](https://elkronos.github.io/harnessr/reference/gr_register_embedder.md))
  and `"protocol"`
  ([`gr_register_protocol()`](https://elkronos.github.io/harnessr/reference/gr_register_protocol.md)).
  For a protocol, `fn` is the protocol object from
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).

- from the core: `"step"`, where `fn` is a step from
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
  or a function of `(input, ctx)` that `hr_register()` passes to
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
  with the name and the arguments in `...`; `"verifier"`, a function of
  `(candidate, ctx)` that returns an
  [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md)
  (see
  [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md));
  and `"context_strategy"`, a strategy
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  runs.

- from the coding-agent layer: `"tool"`, `"sandbox"` and `"loop"` (see
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
  and "A read-only tool for the coding agent" in
  [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)).
  Any layer may register a read-only tool.

[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
adds a kind. The kinds of record the run store keeps are a separate
registry, extended with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md);
they are not modules, and
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
does not list them.

A module registered here records two more fields: `version`, the version
you give, and `contract`, the version of the module contract the package
implements, 0.4 in this release. Every listing shows them as its last
two columns. A module registered through a kind's own function has `NA`
in both, and its conformance check stays advisory.

## See also

[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md),
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Registering any kind with hr_register()"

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
# A segmenter that makes one chunk per line, registered by kind.
hr_register("segmenter", "by_line", description = "one chunk per line",
  version = "1.0.0",
  fn = function(doc, spec, client, trace) {
    new_chunks(strsplit(doc$text, "\n+")[[1]], "by_line", spec)
  })
subset(hr_modules("segmenter"), name == "by_line")[, c("kind", "name", "cost", "contract")]
#>        kind    name cost contract
#> 2 segmenter by_line free      0.4
nrow(gr_segment(gr_example(), list(method = "by_line"))$chunks)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'by_line' (cap 1200 tokens, overlap 0).
#> [1] 32

# A step, registered by kind and listed with its input and output.
hr_register("step", "shout", fn = function(input, ctx) toupper(input),
  input = "answer", output = "state")
hr_modules("step")[, c("name", "input", "output", "version", "contract")]
#>    name  input output version contract
#> 1 shout answer  state   0.0.1      0.4

# A kind the package does not know is refused.
try(hr_register("ranker", "mine", fn = identity))
#> Error in hr_register("ranker", "mine", fn = identity) : 
#>   Unknown kind of module 'ranker'. Kinds you can register: extractor, cleaner, segmenter, reader, embedder, protocol, step, verifier, context_strategy, tool, sandbox, loop.
```
