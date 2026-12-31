# Non-inferiority contrasts, registered before scoring

`hr_contrast()` states that arm `new` is not worse than arm `reference`
by more than `margin` in accuracy and, with `cost_test = TRUE`, that it
is cheaper. `hr_register_contrasts()` fixes a set of contrasts against
an
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
before any benchmark scores it, with the design MDD from
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
tests them.

## Usage

``` r
hr_contrast(new, reference, margin, confirmatory = TRUE, cost_test = TRUE)

hr_register_contrasts(plan, contrasts, mdd)

# S3 method for class 'hr_contrast'
print(x, ...)

# S3 method for class 'hr_contrast_registration'
print(x, ...)
```

## Arguments

- new:

  The name of the arm under test.

- reference:

  The name of the arm it is compared with.

- margin:

  The non-inferiority margin Delta, as a proportion (0.08 for 8 points),
  in (0, 1). Pre-register it as min(0.5 x M1, the practical loss
  threshold), with M1 the reference's advantage over a minimal baseline
  from a pilot on the dev split.

- confirmatory:

  `TRUE` for a confirmatory contrast, in the Holm family and held to the
  MDD; `FALSE` for an exploratory one.

- cost_test:

  `TRUE` if the verdict also needs `new` to be cheaper than `reference`.

- plan:

  The
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  the benchmark will score, before it is scored.

- contrasts:

  An `hr_contrast` or a list of them.

- mdd:

  An
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  for the planned design.

- x:

  An `hr_contrast` or `hr_contrast_registration`.

- ...:

  Ignored.

## Value

`hr_contrast()` returns an object of class `hr_contrast`, a list of its
arguments. `hr_register_contrasts()` returns an object of class
`hr_contrast_registration`, a list with `contrasts` (a data frame with
`new`, `reference`, `margin`, `confirmatory`, `label`, `cost_test` and
`mdd_design`, the MDD each contrast is held to), `mdd` (the
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
after Holm over the confirmatory contrasts), `mdd_single` (the same
design without the Holm adjustment), `alpha`, `power`, `n_confirmatory`,
`reference_hash`, `registered_at` and `hash`.

## Details

**Registration.** A confirmatory contrast whose margin is below the
design MDD at 80% power (or the design's own, when that is higher) after
Holm over the confirmatory contrasts is refused with an error of class
`hr_margin_below_mdd`: a non-inferiority claim at a margin finer than
the design can detect says more than the items hold. Registering it with
`confirmatory = FALSE` labels it exploratory instead; it is then tested
at the unadjusted alpha and stays out of the Holm family. The MDD
checked is `mdd` recomputed with `n_contrasts` raised to the number of
confirmatory contrasts when it was lower, `holm = TRUE`, `power` raised
to 0.8 when it was lower, `alpha` lowered to 0.025 when it was higher,
and `zero_floor = TRUE`;
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
tests at that alpha. So where a run with no discordant item is likely, a
margin inside the bound the report gives such a run is refused too, and
the error says so: the design could not pass it with arms that agree.
The design may not hold more items or clusters than the reference has on
the test and final splits (an error of class `gr_bad_setting`).

A reference that a benchmark has begun to score in this session, or one
rebuilt with the same content, is refused, with an error of class
`hr_registration_after_scoring`, since a margin chosen after the results
are seen is not pre-registered. The registration records the reference's
hash, the time and a SHA-256 hash of its own content;
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
refuses a registration whose content no longer matches its hash or that
names another reference.

**How often a worse arm passes.** At a one-sided alpha of 0.025 an arm
that is worse by exactly the margin should pass the accuracy test 2.5%
of the time. When the reference is right on nearly every item and the
new arm only loses items, the cluster-robust t bound is too close to the
estimate and the true rate is higher. Simulated with one item per
cluster and one run an item, it was 5.8% at 100 and at 200 items for a
margin of 0.10, and 6.4% at 400 and 4.4% at 1000 items for a margin of
0.05. For 200 items and a margin of 0.10 it fell to 3.5% when the new
arm also won 2% of the items, 2.8% at 5% and 2.6% at 10%. With five runs
an item it was 3.8% to 6.4% when whole items were lost. The report
prints Tango's interval beside the verdict: when it does not agree with
a pass of this shape, treat the pass as weak.

## See also

[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "A registered test"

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
ref <- hr_reference(paste0("q", 1:480), labels = rep("yes", 480),
                    cluster = rep(paste0("doc", 1:80), each = 6), split = "test")
design <- hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2)
design$mdd
#> [1] 0.08188689

# A 10-point margin can be registered; a 5-point one only as exploratory.
reg <- hr_register_contrasts(ref, list(
  hr_contrast("short", "long", margin = 0.10),
  hr_contrast("skim", "long", margin = 0.05, confirmatory = FALSE)), design)
reg
#> <hr_contrast_registration> 2 contrast(s), 1 confirmatory; registered 2026-12-31T21:03:43.336Z
#>  contrast      label        margin mdd cost_test
#>  short vs long confirmatory 10.0   8.2 yes      
#>  skim vs long  exploratory  5.0    8.2 yes      
#>   Margins and MDD in points; reference db69600f91ae; hash a2ad3495b151
try(hr_register_contrasts(ref, hr_contrast("skim", "long", margin = 0.05), design))
#> Error in hr_register_contrasts(ref, hr_contrast("skim", "long", margin = 0.05),  : 
#>   The margin of skim vs long (5.0 points) is below the design MDD of 8.2 points (80% power, one-sided alpha 0.025 after Holm over 1 contrast(s)), so the design cannot support a non-inferiority claim at it. Widen the margin, enlarge the design, or register the contrast with confirmatory = FALSE as exploratory.
```
