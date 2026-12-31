# Compare an effort policy with fixed efforts on a benchmark

Tests whether the `candidate` arm (an
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
policy, say) is non-inferior to each of the `comparators` (fixed
efforts, say), with
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)'s
non-inferiority test at `margin` and Holm's procedure over the
comparisons, and reports what each arm cost, the requests sent at a
raised effort included.

## Usage

``` r
hr_effort_check(
  bench,
  candidate,
  comparators = NULL,
  margin = 0.05,
  registration = NULL,
  cost_test = TRUE,
  B = 2000,
  seed = 1,
  budget_stops = c("withhold", "drop_items", "count_wrong"),
  min_runs = 5L
)

# S3 method for class 'hr_effort_check'
print(x, ...)
```

## Arguments

- bench:

  An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result.

- candidate:

  The arm under test, one name.

- comparators:

  The arms it is compared with; every other arm when `NULL`.

- margin:

  The non-inferiority margin, a proportion in (0, 1).

- registration:

  `NULL`, or an
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  result.

- cost_test:

  `TRUE` if a verdict also needs `candidate` to be cheaper (for
  contrasts built here).

- B, seed:

  Bootstrap resamples and seed, passed to
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).

- budget_stops:

  What the test does when a run of an arm the registration names
  (without one: `candidate` or a comparator) ended in a budget stop,
  passed to
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md):
  `"withhold"` (the default, the comparisons are not tested),
  `"drop_items"` or `"count_wrong"`. See "Budget stops" there. A
  comparison that was not tested has an `NA` verdict and prints as "not
  tested" with the reason.

- min_runs:

  Minimum runs for inference, passed to
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).

- x:

  An `hr_effort_check`.

- ...:

  Ignored.

## Value

An object of class `hr_effort_check`, a list of

- `contrasts`:

  One row per comparison: `new`, `reference`, `label`, `margin`,
  `estimate`, `lower`, `level`, `accuracy_holds`, `cost_diff`,
  `cost_upper`, `cost_holds`, `verdict` and `p_value`, from
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)'s
  `ni` table. `verdict` is `NA` when the comparison was not tested
  (budget stops, or a report with no intervals); the reason is in
  `report$notes`.

- `cost`:

  One row per arm: `arm`, `accuracy` (the mean of `correct` over
  reportable rows), `usd` (mean per run, `NA` when a run has no price),
  `calls` (model requests per run), `escalations` (raises per run),
  `escalated_calls` (requests per run sent at a raised effort) and
  `resolved` (the share of raises whose stage fired none of the same
  triggers again, `NA` with none), then `priced`, `as_of` and `certain`,
  where `usd`'s prices came from, as in
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)'s
  `cost` table.

- `best_fixed`:

  The most accurate comparator.

- `post_hoc`:

  `TRUE` when no registration was given.

- `report`:

  The
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  the contrasts come from.

- `candidate`:

  The arm under test, also when `registration` has no contrast of it
  with a comparator and `contrasts` is empty.

## Details

With a `registration` from
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
made before the benchmark ran, its contrasts with `candidate` as `new`
are the ones tested, at their registered margins, and the result is
confirmatory. Without one, the contrasts are built here from
`candidate`, `comparators` and `margin`, all confirmatory so Holm's
procedure covers them, and the result is marked post hoc
(`post_hoc = TRUE`): the margin was stated after the benchmark was
scored, so treat it as grounds to run a registered comparison. Either
way the benchmark's rows must be on the test or final split, as
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
requires for a test.

The cost table reads each run's trace: the requests it sent, the raises
an escalation policy made
([`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md))
and the requests the raised stages sent. Its `usd` is the run's cost
from the benchmark, which already counts every request, raised or not.

## See also

[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md),
section "Testing whether more effort pays: `hr_effort_check()`"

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
ref <- hr_reference(sprintf("q%02d", 1:40), labels = rep("yes", 40),
                    cluster = sprintf("c%02d", rep(1:20, each = 2)), split = "test")
arm_at <- function(name, effort) {
  hr_arm(name, function(item, ctx) {
    tr <- ctx$trace
    a <- hr_call(ctx$client, paste("first", item), model = "gpt-5.6-luna", trace = tr,
                 label = "task.draft", effort = effort)
    b <- hr_call(ctx$client, paste("final", item), model = "gpt-5.6-luna", trace = tr,
                 label = "task.final", effort = effort)
    b$text
  })
}
# Four hard items: the first step finds nothing at low effort, and the
# answer is wrong unless the final step reasons at high effort.
cl <- hr_mock_client(function(m, p) {
  hard <- grepl("q0[1-4]", m[[1]]$content)
  if (grepl("first", m[[1]]$content) && hard) return("NOT_IN_DOCUMENT")
  if (hard && identical(p$effort, "low")) "no" else "yes"
})
esc <- hr_effort_escalate(replies = c(not_in_document = "NOT_IN_DOCUMENT"))
arms <- list(arm_at("low", "low"), arm_at("high", "high"), arm_at("escalate", esc))
bench <- hr_benchmark(arms, ref, runs = 5, client = cl,
                      governor = hr_governor(max_calls = 2000, max_cost_usd = 5))
chk <- hr_effort_check(bench, "escalate", margin = 0.1, cost_test = FALSE, B = 200)
chk
#> <hr_effort_check> escalate against low, high (post hoc: no registration)
#>   vs low          margin 10.0 pts, difference +10.0 pts, lower bound -6.7: non-inferior
#>   vs high         margin 10.0 pts, difference +0.0 pts, lower bound -9.9: non-inferior
#>   best fixed comparator: high
#>       arm accuracy usd calls escalations escalated_calls resolved priced as_of
#>       low      0.9  NA     2         0.0             0.0       NA  FALSE  <NA>
#>      high      1.0  NA     2         0.0             0.0       NA  FALSE  <NA>
#>  escalate      1.0  NA     2         0.1             0.1        1  FALSE  <NA>
#>  certain
#>     TRUE
#>     TRUE
#>     TRUE
#>   usd is NA for low, high, escalate: no price set for a model of those arms (set one with hr_register_model() or hr_load_models())
```
