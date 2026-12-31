# Decide a proposal on held-out tasks

`hr_gate()` tests a
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
proposal on an experiment run after it was registered, on tasks it was
not found on. For each task it takes the mean result of each arm over
the seeds, and the difference, new minus reference; the mean difference
has a cluster-robust standard error over the tasks' clusters (each task
its own cluster when the runs record none), with a t interval on C - 1
degrees of freedom. The proposal passes when the lower end of the
interval is above minus the margin, and, when its contrast asks for it,
when the new arm also cost less per run.

## Usage

``` r
hr_gate(
  proposal,
  experiment,
  conf = 0.95,
  min_width = c("exact", "none"),
  unscored = c("fail", "drop", "unmatched"),
  errors = c("fail", "drop", "count_wrong"),
  arms = NULL,
  capped = NULL
)
```

## Arguments

- proposal:

  An
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  proposal.

- experiment:

  The gate's experiment: its result, its runs or its folder, with both
  arms of the contrast.

- conf:

  The confidence level of the interval.

- min_width:

  The least half-width of the t interval: `"exact"` (the default), the
  half-width of the exact bound for no variation on the same clusters,
  or `"none"`. See "No variation between clusters". A result with no
  variation uses the exact bound whatever this is.

- unscored:

  What the gate does when a run of either arm has no score, a run the
  experiment was meant to make was not started, or a task or task and
  seed pair is not scored under both arms: `"fail"` (the default) fails
  the gate, `"drop"` decides on the matched pairs, `"unmatched"` counts
  every scored run without matching seeds. See "Runs with no score, and
  runs that ended in an error".

- errors:

  What the gate does with a run of either arm whose `status` is
  `"error"` or `"budget"`: `"fail"` (the default) fails the gate,
  `"drop"` leaves its task and seed pair out, `"count_wrong"` counts it
  as wrong.

- arms:

  The experiment's arms, a named list of
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  objects, or `NULL`. With them the gate checks that the two arms ran
  with these configurations and differ by the proposed `change` alone,
  and stops with class `hr_gate_change_differs` when they do not. Runs
  are matched by their `arm_hash`; when one has none, `change_checked`
  is `FALSE` and `notes` says so.

- capped:

  What to do with runs a cap stopped (status `"budget"`), as in
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md):
  `"as_scored"`, `"drop"` or `"wrong"`. `NULL`, the default, treats them
  as `errors` says. The result records a choice in `$capped`.

## Value

An object of class `hr_gate`: a list with `verdict` (`"pass"` or
`"fail"`), `reasons` (why it failed), `estimate`, `lower`, `upper`,
`min_width`, `interval` (`"t"`, `"t, widened"` or `"exact"`), `tasks`,
`clusters`, `margin`, `cost` (mean cost per run of each arm, over the
runs that say what they cost; `NA` for an arm with none), `spent_usd`
(the sum over the same runs), `spent_usd_all` (only when the experiment
has other arms: the sum over all of them, which is held against the
proposal's `max_usd`), `budget_checked` (whether every run, other arms'
included, said what it cost, so the spend could be held against
`max_usd`), `spend_unknown` (how many of the two arms' runs did not),
`registration_checked` (whether every run carried a start time that
could be compared with the proposal's), `runs_unstamped`,
`heldout_checked` (`FALSE` when the proposal lists no `search_tasks`, so
nothing shows the tasks are new to the change), `change_checked`
(whether `arms` showed that the arms differ by the proposed change
alone, and every run that it was made with them), `caps` (per arm, the
runs a cap stopped and the runs with a cap off, as in
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
`coverage_checked` (whether every run of both arms was made, scored and
used), `runs_unscored` (runs with no score, apart from the next),
`runs_errored` (runs that ended in an error or a budget stop),
`runs_not_started` (runs the experiment was meant to make for the two
arms that have no row), `pairs_dropped` (task and seed pairs, or tasks
when the runs record no seed, left out), `tasks_dropped` (tasks left
out), `tasks_uneven` (tasks whose arms were scored on different runs,
when pairs are not matched), `unscored` and `errors` (the arguments),
`notes`, `proposal_hash` and `hash`. When the proposal records a planned
size, also `planned_tasks`; when it records its seeds, also
`planned_seeds` and `seeds`, the number a task was run on.

## No variation between clusters

When the standard error is zero, most often because both arms pass every
task, a t interval has no width and would pass any margin from two
tasks. The gate then uses an exact bound that depends on how many
clusters there are (`interval` is `"exact"`, and `notes` says so). A
task's difference is never below -1, so the mean difference is at least
minus the share of clusters in which the new arm is worse; the lower end
is minus the one-sided Clopper-Pearson upper bound on that share, at the
level of one end of the interval, and the upper end is the same bound on
the share in which it is better. With no cluster worse the lower end is
`-(1 - ((1 - conf) / 2)^(1 / C))`: at `conf = 0.95` a margin of 0.10
needs 36 clusters and a margin of 0.05 needs 72. Fewer fail, with a
reason that says so.

The same bound is a floor under the t interval (`min_width = "exact"`,
the default). A cluster-robust t interval that rests on one or two
clusters that differ is narrower than the data can support, and without
the floor a result with one task worse could pass on fewer clusters than
a result with none worse (31 clusters with one task worse passed a
margin of 0.10 where 35 all tied fail). So the half-width of the t
interval is never less than `1 - ((1 - conf) / 2)^(1 / C)`, the
half-width the gate gives to a result with no variation on the same `C`
clusters. When the floor is the wider of the two, `interval` is
`"t, widened"` and `notes` says so; the ends are kept within -1 and 1.
The floor uses only `conf` and the number of clusters. With differences
of -1, 0 and 1 it binds only when about three clusters or fewer differ;
with several seeds a task the differences are smaller and it can bind on
ordinary data too. In effect a proposal whose estimate is not above zero
needs the same number of clusters for its margin as a result with no
variation: 36 for 0.10 and 72 for 0.05 at `conf = 0.95`.
`min_width = "none"` keeps the plain t interval, to measure what the
floor costs; `notes` then says when the floor would have been wider.

## How often a worse arm passes

At `conf = 0.95` an arm that is worse by exactly the margin should pass
2.5% of the time. When the reference passes nearly every task and the
new arm only loses tasks, the t interval is too narrow and the true rate
is higher. Counted exactly, for one seed a task and each task its own
cluster, it was 5.3% at 60 tasks, 8.8% at 80 and 5.7% at 200 for a
margin of 0.10, and 5.5% at 150 and 6.1% at 400 for a margin of 0.05.
When the new arm also wins 2% of the tasks it was 3.3% to 4.2%, and at
10% wins about 2.5%. With five seeds a task, simulated, it was 8.6% when
whole tasks were lost, and near or below 2.5% when the losses were
spread over seeds or both arms were noisy. So when a pass is close to
the margin, nearly every difference is a loss and the reference is
almost always right, treat it as weaker evidence than its confidence
level says, and read the lost tasks before you sign. If you expect such
a study, settle on a higher `conf` before it runs.

## Decide once

These rates are for one look at one study of a size fixed beforehand.
Adding tasks or seeds to the same experiment and gating it again until
it passes gives a worse arm more chances. With tasks added, and a true
loss equal to the margin, a pass at some look came in 4% of simulated
studies with two looks, 5.3% with three, 7% with five and 10% with
fourteen, against 2.5% with one. So plan the number of tasks and seeds
first
([`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
gives one), set the proposal's `max_usd` to what that study costs, and
gate it once. After a fail, register a new proposal and test it on new
tasks.

The gate cannot see earlier looks. When the proposal records a planned
size, as one from
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
does, and the gate decides on another number of tasks, or of seeds when
it records them, `notes` says so and a rule may not sign it (see
[`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md)).
A proposal with a rule and no planned size gets a note too.

## What the gate refuses

The gate refuses, with an error, a proposal whose content changed since
it was made (`hr_proposal_changed`), an experiment with a run that
started before the proposal was registered
(`hr_registration_after_scoring`), one that uses a task the change was
found on (`hr_gate_not_heldout`), and one that spent more than the
proposal allowed (`hr_gate_over_budget`).

It also refuses a table that would count some work twice or in two ways:
one that repeats an arm, task and seed (`hr_gate_duplicate_runs`), such
as two overlapping exports bound together, and one where a task carries
more than one `cluster` (`hr_gate_cluster_conflict`). A table with no
`seed`, or none recorded, may hold several rows a task, which are its
runs. A missing or blank `cluster` is filled from the task's other runs.
Columns are read by their exact names, so `started_at` is not taken for
`started`.

A run whose `spent_usd` is missing, not a number or negative does not
say what it cost, and a table with no `spent_usd` column, or one whose
column is neither numbers nor text, says it for no run. A factor is read
by its labels. A `spent_usd` of `Inf` is refused as over the budget.
Such a run is never counted as free in silence: the known spend is still
held against `max_usd`, the gate still decides, with `budget_checked`
`FALSE`, the count in `spend_unknown` and a line in `notes`, and
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries `budget_checked` into the signature. When the contrast asks that
the new arm cost less (`cost_test = TRUE`) and either arm has such a
run, the gate fails: the cost per run is not known for every run, so the
arms' costs cannot be compared.

Each run's `started` stamp is read as ISO 8601 with its UTC offset, such
as `-0600` (one with no offset as UTC), as a date-time, or, when it is a
number, as seconds since 1970 in UTC. A stamp with no fraction of a
second, as
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
writes them, says only which second the run started in, so it is
compared with the second the proposal was registered in: a run in the
same second is accepted. A number or date-time with no fractional part
is likewise taken as cut to the second, while text with a written
fraction, even `.000`, claims that precision and is compared exactly. A
stamp that is present but cannot be read is refused
(`hr_gate_started_unreadable`), since the check cannot be made on it.
Runs with no stamp, or no `started` column, cannot be checked: the gate
still decides, with `registration_checked` `FALSE`, the count in
`runs_unstamped` and a line in `notes`, and
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries `registration_checked` into the signature.

## Runs with no score, and runs that ended in an error

The arms are compared on the same work. A task and seed pair counts only
when both arms have a score on it (`correct` is not `NA`); without a
`seed` column the pair is the task. Each task's difference is taken over
its matched pairs. A score on part of the held-out tasks is not a score
on them, since the tasks an arm was not scored on are seldom a random
part, so by default (`unscored = "fail"`) the gate fails when any run of
the two arms has no score or any pair or task is left out. The estimate
and interval are still given, on the matched pairs. `unscored = "drop"`
decides on the matched pairs. `unscored = "unmatched"` is the behaviour
before these checks: every scored run counts, and an arm's task mean is
over the seeds that arm was scored on.

A run whose `status` is `"error"` or `"budget"` was not scored on what
the arm can do:
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
records a runner that raised an error as `correct = FALSE`. Counted as
wrong, a task that errored under both arms adds a difference of exactly
0, which pulls the estimate toward 0 and narrows the interval. By
default (`errors = "fail"`) the gate fails when the two arms have any
such run; the estimate and interval are given without those runs' pairs.
`errors = "drop"` leaves those pairs out and decides on the rest,
whatever `unscored` is. `errors = "count_wrong"` counts them as wrong,
even one whose `correct` is `TRUE`.

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
keeps such runs and does not repeat them, so calling it again in the
same folder changes nothing. Once the cause is mended, make the study
again in a new folder, under the same proposal, and gate that folder
alone. Do this because of the errors, once, and not because of what the
first folder showed: making a study again until it passes is a second
look, as above. Keep the first folder and report it. Every run is made
and paid for again, and `max_usd` is held against the new folder only,
so add what the first one spent yourself. A person may instead sign a
gate that passes with `errors = "drop"` or `"count_wrong"`; a sign-off
rule may not, as it asks that every run was scored and used.

A run that was never started has no row, so the rows alone cannot show
that it is missing.
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
queues its runs seed by seed and task by task, so a budget that stops it
leaves whole tasks out of both arms, and the tasks that did run would be
matched and complete. The gate therefore reads what the experiment was
meant to run: the `not_started` attribute of an
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
result, and the tasks and seeds in the folder's `experiment.json` (the
`manifest` attribute of
[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)),
each expected under both arms, apart from the proposal's `search_tasks`.
A run that was expected and has no row is counted in `runs_not_started`,
and its pair and task are left out and fall under `unscored` like any
other pair with no score: `"fail"` fails the gate, `"drop"` and
`"unmatched"` decide on the rest with a note. A folder lists every task
and seed any of its calls ran, so a folder that also holds other tasks
for other arms fails by default; give the gate the rows as a plain data
frame, which has no such record and is judged on its rows alone, or use
`unscored = "drop"`.

Whatever the choice, the result counts what was left out
(`runs_unscored`, `runs_errored`, `runs_not_started`, `pairs_dropped`,
`tasks_dropped`, `tasks_uneven`), `notes` says it, and
`coverage_checked` is `FALSE` unless every run of both arms was made,
scored and used;
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries `coverage_checked` into the signature. When fewer than two tasks
are left the gate stops with an error.

## References

Clopper, C. J. and Pearson, E. S. (1934). The use of confidence or
fiducial limits illustrated in the case of the binomial. *Biometrika*,
26(4), 404-413.
[doi:10.1093/biomet/26.4.404](https://doi.org/10.1093/biomet/26.4.404)

## See also

[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "The gate"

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
p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
                change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
                search_tasks = "s1", max_usd = 5)
runs <- data.frame(arm = rep(c("short", "long"), 40), task = rep(paste0("h", 1:40), each = 2),
                   correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40))
g <- hr_gate(p, runs)
g
#> <hr_gate> short: PASS
#>   new minus reference +0.000, 95% interval [-0.088, +0.088], margin 0.1; 40 task(s), 40 cluster(s)
#>   note: the difference does not vary between clusters, so the interval is an exact bound on 40 cluster(s), not a t interval
#>   note: 80 of 80 run(s) carry no start time, so the gate could not check that they were made after the proposal was registered
hr_signoff(g, by = "A. Person")
#> <hr_signoff> short, signed by A. Person at 2026-12-31T21:04:05.941Z
#>   gate c7c3e2537971
#>   note: the gate could not check that every run was made after the proposal was registered
```
