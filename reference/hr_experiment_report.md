# Report an experiment against a reference arm and a rerun

Compares every arm of an
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
with the `reference` arm, on the tasks and seeds every arm finished,
through
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
and labels each comparison:

- `"detected: better"` / `"detected: worse"`:

  The family interval of the difference in solved share leaves out 0.

- `"equivalent within margin"`:

  The family interval lies inside (-`margin`, `margin`) and `margin` is
  at least the design MDD.

- `"not detected"`:

  Neither. When `margin` is below the design MDD the row says so: at
  this many tasks an equivalence claim at that margin would say more
  than the tasks hold, so it is never made.

- `"descriptive only"`:

  Fewer than `min_runs` seeds, or one cluster: no interval.

## Usage

``` r
hr_experiment_report(
  x,
  reference,
  rerun = NULL,
  margin = 0.1,
  icc = NULL,
  conf = 0.95,
  B = 2000,
  seed = 1,
  min_runs = 5L,
  balance = c("seeds", "tasks"),
  adjust = c("bonferroni", "none"),
  mdd_from = c("tasks", "runs"),
  compare_at = c("run", "usd", "tokens"),
  at = NULL,
  accept = NULL,
  outcome = NULL,
  by = NULL,
  capped = c("as_scored", "drop", "wrong"),
  acted = TRUE
)

# S3 method for class 'hr_experiment_report'
print(x, ...)
```

## Arguments

- x:

  An
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  or
  [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
  result.

- reference:

  The name of the reference arm.

- rerun:

  The name of the rerun arm. `NULL`, the default, takes the arm with the
  reference's own hash, when there is one, and says so in a warning
  (class `hr_no_rerun`).

- margin:

  The equivalence margin, a share in (0, 1): 0.05 for cheap components,
  0.10 at laptop scale. Left out, a comparison registered with
  `hr_experiment(contrasts = )` is read at its registered margin and any
  other at 0.10. Given, it holds for every comparison; one registered at
  another margin is then not the registered test, so its `registered` is
  `FALSE` and a note names both margins.

- icc:

  The intra-cluster correlation for
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
  needed only when some cluster holds more than one task.

- conf:

  The confidence level.

- B:

  Bootstrap resamples for
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).

- seed:

  The seed of the resamples.

- min_runs:

  The fewest seeds for intervals, as in
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).

- balance:

  What gives way when the tasks do not all have the same seeds, as after
  a budget stop inside a seed: `"seeds"` (the default) leaves out the
  seeds some task lacks, `"tasks"` the tasks that lack some seed. Passed
  to
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md);
  what was left out is in `notes`. `capped = "drop"` changes what
  happens when it is not given.

- adjust:

  How the labels and the MDD allow for several arms: `"bonferroni"` (the
  default) takes the comparisons other than the rerun as one family,
  `"none"` takes each comparison on its own. See "The family" above.

- mdd_from:

  The variance the design MDD rests on: `"tasks"` (the default) is that
  of each task's difference in solved share over its seeds, the quantity
  the interval is on; `"runs"` is the share of task and seed pairs that
  differ, the earlier behaviour. See the design MDD above.

- compare_at:

  `"run"` (the default) compares one run with one run. `"usd"` and
  `"tokens"` add `matched`: the arms at equal spend, for a method that
  costs more than the one it is compared with. On each task both arms
  get the same budget; an arm makes as many of its recorded runs as fit
  at their mean cost on that task, at least one, and all of them when
  they cost nothing and the budget is above 0; it stops at the first it
  accepts and is scored on that one. As the mean decides, a try can cost
  more than the budget on one task and less on another; `matched` has
  the mean `budget`, `spent` and `reference_spent`, and a note counts
  the tasks that went over. It takes several seeds for the cheaper arm
  to use what the dearer one spends. Seeds are used in order, in full
  tries: of 5 seeds at 2 runs a try the fifth is not used, and a note
  says so.

- at:

  The budget of a task for `compare_at`, in US dollars or tokens. `NULL`
  is what one run of the dearer arm costs on that task.

- accept:

  The name of a logical column that says a run looked good from what the
  run itself could see. `NULL` accepts a run that passed. The coding
  agent's results also tell a run that failed only hidden tests, which
  is accepted too, so the hidden tests choose nothing. Other runners'
  results say only whether the answer was right, and an arm that may
  stop at its first right answer is scored on the best of its runs. When
  that changed a score (the runs of a try were not all right or all
  wrong), the row of `matched` keeps its estimate, has `gold_picked`
  `TRUE` and no interval, and a warning (class `hr_accept_correct`) and
  a note say so: it is what the cheaper arm could reach if it knew which
  run was right. Name a column to get a fair comparison, or give
  `accept = "correct"` when a run can see its own result, as with a test
  it runs itself.

- outcome:

  Names of logged number or `TRUE`/`FALSE` columns to compare as well,
  such as `"steps"` or `"spent_usd"`, or `NULL`. A task with a run that
  lacks the number is left out of that comparison, and a note counts it.
  A `TRUE`/`FALSE` or 0/1 column is a share, whose interval is never
  narrower than the number of tasks allows. Any other number gets a
  plain t interval, which has no width when every task shows the same
  difference.

- by:

  A column to break the results down by, such as `"family"`, `"size"` or
  `"split"`, which a task's own fields of those names fill.

- capped:

  What to do with runs a cap stopped (status `"budget"`): `"as_scored"`
  (the default) leaves their scores, `"drop"` leaves out their task and
  seed under every arm, `"wrong"` counts them as not solved.
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  takes the same choice. The report needs the same seeds on every task,
  so `"drop"` takes more than that one pair: when `balance` is not
  given, the whole task goes, and the other tasks keep their seeds. When
  leaving out the seeds of the capped runs keeps more runs, as when a
  cap stopped most tasks on one seed, those seeds go instead. Tasks that
  hit a cap are often the hard ones, so what is left can be an easier
  set.

- acted:

  Whether to read the runs' traces for the settings each arm changed,
  and say in how many runs they did anything. `FALSE` skips the reading,
  which takes a while for many long runs. No score, interval or label
  depends on it.

- ...:

  Ignored.

## Value

An object of class `hr_experiment_report`, a list with

- `comparisons`:

  One row per arm other than the reference: `arm`, `reference`, `rerun`
  (whether it is a rerun of the reference), `estimate`, `lower`,
  `upper`, `p_disc`, `mdd`, `margin`, `margin_below_mdd`, `label`,
  `usd_per_solved` of the arm and `reference_usd_per_solved` (`Inf` when
  the arm cost something and solved nothing, `NA` when its cost is not
  known;
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes these as the string `"Inf"` and as `null`), and `lower_family`,
  `upper_family` (the interval the label is read from), `family` (the
  number of comparisons it allows for) and `diff_var` (the variance the
  MDD rests on).

- `rerun`:

  `flip_rate` and `estimate` of the rerun against the reference, or
  `NULL`.

- `caps`:

  One row per arm: `runs`, `capped` (runs a cap stopped) and
  `capped_by`, `caps_off_runs` and `caps_off` (runs with a cap off or
  unable to act, and which), and `usd_cap_unenforced` (runs whose dollar
  cap could not act, as the model has no price). Scores do not depend on
  it; `notes` says it in words.

- `metrics`:

  [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  of the runs compared.

- `report`:

  The
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  behind it.

- `notes`:

  What was left out and why, and how to read the labels.

- `acted`:

  For arms made with
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  one row per arm and setting it changed: `runs` read, `acted_runs`, the
  same two for the reference, and `result`: `"acted"`, `"never acted"`
  (in no run of either arm, since a setting switched off shows in the
  reference's) or `"cannot tell"` (no recorded event shows it, or a
  trace is missing). `NULL` for other arms. `comparisons$never_acted` is
  `TRUE` for an arm none of whose changes ever acted: its result says
  nothing about them.

- `matched`, `outcomes`, `groups`:

  The tables `compare_at`, `outcome` and `by` ask for, or `NULL`. With
  contrasts registered on the experiment, `comparisons` also has
  `registered` (whether the row is a registered comparison at its
  registered margin), `registered_after_runs` and `registered_margin`.

## Details

**The family.** With `adjust = "bonferroni"` (the default) the
comparisons other than the rerun are one family of k, and a label is
read from the family interval: the interval of
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
at level 1 - (1 - `conf`) / k, in `lower_family` and `upper_family`.
That is the Bonferroni level, the one Holm's procedure applies in the
worst case and the one the design MDD below is computed at, so the
chance that any of the k labels says detected when no arm differs from
the reference is at most 1 - `conf`. `lower` and `upper` stay the
interval of each comparison on its own, at `conf`; with one comparison,
and for the rerun, the two intervals are the same.
[`print()`](https://rdrr.io/r/base/print.html) shows the family
interval, the one the label beside it was read from. With
`adjust = "none"` every label is read from the interval at `conf` and
the MDD is that of one comparison: each label then holds for its own
comparison only, a note says so, and with several arms the chance that
some label says detected by chance alone is above 1 - `conf`.

The `rerun` arm is the reference's configuration run again under another
name. Its comparison with the reference measures rerun noise: the report
gives the share of task and seed pairs whose outcome flipped between the
two, and a difference no larger than the rerun's is read as noise. An
experiment without a rerun arm warns (class `hr_no_rerun`), and a rerun
arm whose hash differs from the reference's warns (class
`hr_rerun_differs`). Every other arm with the reference's hash is a
rerun too: it is outside the family, and a note names it.

The design MDD comes from
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
with the scored tasks as items, their clusters and how much those differ
in size (`cv`), one-sided alpha `(1 - conf) / 2`, power 0.8 and Holm
over the comparisons other than the rerun (one comparison with
`adjust = "none"`). The variance it is given (as `p_disc`) is that of
the quantity the interval is on: with `mdd_from = "tasks"` (the default)
the mean square of each task's difference in solved share over its
seeds, in the column `diff_var` (at least one differing pair's worth).
With one seed that is the share of tasks on which the arms differ; with
several seeds and run-to-run noise it is smaller, as the seeds average
the noise out. The column `p_disc` stays the share of task and seed
pairs on which the two arms' outcomes differ. `mdd_from = "runs"` gives
that share to
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
instead, as before: the MDD of a design with one seed per task, too
large for this one by up to the square root of the seeds. Clustered
tasks (more than one per cluster) need `icc`: without it there is no
MDD, no comparison is called equivalent, and a note says so.

## See also

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Reading an experiment"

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
set.seed(1)
tasks <- stats::setNames(lapply(1:20, function(i) list(p = runif(1))), paste0("t", 1:20))
runner <- function(arm, task, seed, run_dir) {
  list(correct = stats::runif(1) < min(1, task$p + arm$lift), spent_usd = 0.01)
}
arms <- list(ref = list(lift = 0), ref_rerun = list(lift = 0, again = TRUE),
             better = list(lift = 0.4))
ex <- hr_experiment(arms, tasks, runner, tempfile("exp-"), seeds = 1:5)
rpt <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200))
rpt
#> <hr_experiment_report> 2 arm(s) against 'ref', 20 task(s), 5 seed(s)
#>   ref_rerun           +6.0 points [ -7.6, +19.6]  MDD 19.1  not detected (rerun)
#>   better             +34.0 points [+20.7, +47.3]  MDD 28.9  detected: better
#>   The rerun arm's configuration differs from the reference's. 
#>   At 20 task(s) the smallest difference the design detects is 19.1
#>     points, above the 10-point margin, so no comparison is called
#>     equivalent: "not detected" there means the experiment is too small
#>     to tell, not that the arms are alike. 
#>   The rerun flipped 42% of task and seed pairs; a difference no larger
#>     than the rerun's (+6.0 points) is noise. 
#>   Run-to-run variance is 68% of the total, above 10%: use runs = 10. 
#>   Cost, pass^k, frontier share and rank intervals come from the cluster
#>     bootstrap, which can undercover below 300 items or 30 clusters;
#>     read them as rough. 
#>   The frontier share (how often an arm is on the cost-accuracy frontier
#>     over resamples) is an extension, not a published standard. 
```
