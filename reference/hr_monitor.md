# Watch runs for drift: report, or propose an experiment

`hr_monitor()` compares the last `window` runs with the `window` runs
before them, in the order given: the pass rate (a difference of two
proportions with a Wald interval, or a Newcombe interval when
`pass_interval` asks for one), the mean cost per run and the mean
denials per run (Welch intervals). A metric drifted when its interval
leaves out zero.

## Usage

``` r
hr_monitor(
  runs,
  window = 20L,
  mode = c("report", "propose", "off"),
  conf = 0.95,
  config = NULL,
  pass_interval = c("wald", "newcombe"),
  min_known = NULL
)
```

## Arguments

- runs:

  A data frame of runs, oldest first, with `passed` or `correct`
  (`passed` is used when both are there), and optionally `spent_usd` and
  `denials`. Columns are found by their exact name. The outcome column
  is logical, or the numbers 0 and 1, or the text `TRUE` and `FALSE`;
  `NA` is a run with no known outcome. Anything else, such as `"pass"`
  and `"fail"` or a partial score between 0 and 1, is refused (class
  `gr_bad_setting`): turn it into `TRUE` and `FALSE` first. `spent_usd`
  and `denials` are numbers; a value that is not a number is refused the
  same way. An infinite or negative value is counted as unknown, like
  `NA`, with a warning that says how many.

- window:

  How many runs each window holds, a whole number of 2 or more. `runs`
  needs at least twice as many rows, 40 at the default. Fewer is an
  error of class `gr_bad_setting`.

- mode:

  `"report"`, `"propose"` or `"off"`. When not given, the `improve.mode`
  of `config`, or `"report"` without one.

- conf:

  The confidence level of the intervals, a number strictly between 0 and
  1.

- config:

  A run configuration from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  or `NULL`. Its `improve.mode` sets `mode` when `mode` is not given.
  That setting is `"off"` by default, so with a configuration that does
  not set it `hr_monitor()` returns `NULL` and reports nothing. Give
  `mode` to get a report.

- pass_interval:

  The interval for the change in pass rate: `"wald"` (the default), or
  `"newcombe"`, the hybrid score interval built from the Wilson interval
  of each window (Newcombe 1998, method 10), which does not collapse to
  a point when a pass rate is 0 or 1.

- min_known:

  The fewest known (non-missing) values each window must have before a
  zero-width interval may count as a drift: a whole number of at least
  1, or `NULL` (the default) for the floor that matches `conf`. That
  floor is the smallest count `n` at which two constant windows of `n`
  values that differ are significant at level `1 - conf` under an exact
  two-sided permutation test, whose p-value is `2 / choose(2 * n, n)`
  (for the pass rate this is Fisher's exact test of all passing against
  all failing): 3 at `conf = 0.9`, 4 at 0.95, 5 at 0.99. It is chosen so
  that a zero-width interval is not trusted where an exact test at the
  same level would not reject. `min_known = 1` lets every zero-width
  interval count. The cost and denial metrics need two known values in
  each window to have an interval at all, whatever `min_known` is.

## Value

An object of class `hr_monitor`: a list with `table` (one row per
metric: `metric`, `before`, `recent`, `change`, `lower`, `upper`,
`drifted`), `drifted` (the metrics that drifted), `undecided` (the
metrics that were not judged: a zero-width interval that leaves out zero
but has fewer than `min_known` known values in a window, or no interval
at all because a window has too few known values), `min_known` (the
floor used), `proposals` (under `"propose"`, a data frame of `metric`
and `hypothesis`), `mode` and `window`. `NULL`, invisibly, under
`"off"`.

## Details

An interval can have no width: the Wald interval when every run of each
window passed or every run failed, a Welch interval when the value is
the same for every run of each window. Such an interval is the change
itself, so it leaves out zero whenever the two windows differ, and the
metric drifted: all passing then all failing is a drift, and so is a
constant cost that became another constant cost.

A zero-width interval claims more certainty than a few runs can give:
two known costs of 0.1 followed by two of 0.2 give the interval 0.1 to
0.1. So a zero-width interval counts as a drift only when each window
has at least `min_known` known (non-missing) values of the metric. With
fewer, the metric is not marked as drifted, no proposal is drafted from
it, and it is listed in `undecided` and named in the printed report: the
monitor could not judge it. The table still shows the change and the
interval as computed. `min_known` applies to zero-width intervals only;
an interval with width already reflects how many values it was built
from. For the pass rate, `pass_interval = "newcombe"` gives an interval
that keeps its width at 0 and 1, so it never needs the floor.

A metric can have no interval at all: the pass rate when a window has no
known outcome, the cost or the denials when a window has fewer than two
known values. Such a metric keeps its row in the table, with `NA` for
the interval, is not marked as drifted, and is listed in `undecided` and
named in the printed report: the monitor could not compare the windows.

With `mode = "report"` the result says what drifted. With
`mode = "propose"` it also drafts, for each drift, a hypothesis to test
with
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
and
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md):
the runs it saw were not randomised, so they can suggest an experiment
but not justify a change. With `mode = "off"` it does nothing. There is
no mode that applies a change; `"apply"` is refused.

## References

Newcombe, R. G. (1998). Interval estimation for the difference between
independent proportions: comparison of eleven methods. *Statistics in
Medicine*, 17(8), 873-890.
[doi:10.1002/(SICI)1097-0258(19980430)17:8\<873::AID-SIM779\>3.0.CO;2-I](https://doi.org/10.1002/%28SICI%291097-0258%2819980430%2917%3A8%3C873%3A%3AAID-SIM779%3E3.0.CO%3B2-I)

## See also

[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
for drift of a frozen benchmark,
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Watching for drift"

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
runs <- data.frame(passed = c(rep(TRUE, 18), FALSE, FALSE, rep(c(TRUE, FALSE), 10)),
                   spent_usd = c(rep(0.1, 20), rep(0.2, 20)))
hr_monitor(runs, window = 20)
#> <hr_monitor> report, two windows of 20 runs: drifted: pass_rate, usd_per_run
#>       metric before recent change  lower  upper drifted
#>    pass_rate    0.9    0.5   -0.4 -0.656 -0.144    TRUE
#>  usd_per_run    0.1    0.2    0.1  0.100  0.100    TRUE

# The mode a run configuration sets.
hr_monitor(runs, window = 20, config = hr_config(improve.mode = "propose"))$proposals
#>        metric
#> 1   pass_rate
#> 2 usd_per_run
#>                                                                                                                                                          hypothesis
#> 1    Over the last 20 runs the pass rate moved from 0.9 to 0.5. Test, on held-out tasks, whether the configuration of the recent runs differs from the earlier one.
#> 2 Over the last 20 runs the cost per run moved from 0.1 to 0.2. Test, on held-out tasks, whether the configuration of the recent runs differs from the earlier one.
```
