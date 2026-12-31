# Design a study: the model proposes, the code sizes and prices it

`hr_design_study()` asks a model for one hypothesis about a change and
the two arms that test it, as a JSON object. The code then sizes the
study from the margin and `p_disc`, the share of tasks on which two runs
disagree (measured beforehand, such as the flip rate between reruns of
the reference), and prices it at `run_usd` a run for both arms over
`seeds` seeds. It runs nothing: the result is a design to approve or
not. With `base` it also carries the registered proposal and the
arguments of
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
so that a caller can run it as it is.

## Usage

``` r
hr_design_study(
  client,
  goal,
  settings,
  p_disc,
  tasks_available,
  run_usd,
  max_usd,
  margin = 0.05,
  seeds = 1L,
  model = NULL,
  trace = NULL,
  power = 0.8,
  size_by = c("gate", "formula"),
  base = NULL,
  search_tasks = character(0),
  signoff_rule = NULL,
  cost_test = TRUE
)
```

## Arguments

- client:

  The client that proposes.

- goal:

  What the study should find out, in a sentence.

- settings:

  A named list of the settings the arms may differ in, with their
  allowed values, each setting once: the model picks from these and
  nothing else.

- p_disc:

  The measured share of tasks on which runs disagree, in (0, 1).

- tasks_available:

  How many held-out tasks there are.

- run_usd:

  The most one run costs, in US dollars.

- max_usd:

  The budget of the study, in US dollars. Fixed here: the model cannot
  change it.

- margin:

  The margin when the model's is unusable.

- seeds:

  Seeds per arm and task, a whole number of 1 or more.

- model:

  The model, or `NULL` for the client's.

- trace:

  A `gr_trace` to record the request in, or `NULL`.

- power:

  The chance that the gate passes equal arms, in (0, 1).

- size_by:

  `"gate"` (the default) to size the study by the gate's own rule, or
  `"formula"` for the closed form of
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  alone.

- base:

  An
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  both arms start from, or `NULL` (the default). With one, every name in
  `settings` must be a setting of
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  every value listed one it accepts, and a runnable design carries
  `spec`, ready to run.

- search_tasks, signoff_rule:

  Passed to
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  for `spec`. A rule's `min_conf` and `min_clusters` also set the least
  size of the study. With a rule, `search_tasks` may not be empty and
  `settings` may list only what a profile may hold (see
  [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)).
  Both are checked before the model is asked.

- cost_test:

  Whether the comparison registered in `spec` also needs the new arm to
  cost less per run than the reference, as in
  [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md).
  `TRUE` is the default; the design's `note` then says so. Give `FALSE`
  when the goal is accuracy alone: a registered comparison cannot be
  changed once there are results. Only used with `base`.

## Value

An object of class `hr_study_design`: a list with `hypothesis`, `new`
and `reference` (each a name and settings), `margin`, `n_tasks`,
`seeds`, `runs`, `cost_usd`, `max_usd`, `runnable`, `why` (when not
runnable) and `rationale`, then `size_by`, `set_by`, `n_formula` (the
closed form, rounded up), `n_floor` (the tasks the gate needs for the
margin when no task differs), `power` (the gate's exact power at
`n_tasks` under the model above, `NA` when the design is too large to
enumerate), `power_target`, `expected_discordant` and `note`. With
`base` it also has `cost_test`, and `spec`, `NULL` when the design is
not runnable: a list with `proposal` (the registered
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
proposal, which records `n_tasks` and `seeds` as its planned size: run
that many and gate them once, since a sign-off rule refuses any other
number), `experiment` (the `arms`, `seeds`, `max_usd`, `run_usd` and
`contrasts` of
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md))
and `n_tasks`. Making it runs and spends nothing. Add your tasks, runner
and folder:
`do.call(hr_experiment, c(d$spec$experiment, list(tasks = , runner = , dir = )))`.

## Details

The design is `runnable` only when the tasks it needs are available, its
cost fits `max_usd` and its two arms have names that differ, as
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
needs. With `base` it must also state a hypothesis, and with a
`signoff_rule` its margin may not be wider than the rule's `max_margin`.
A model's margin outside (0, 1) is replaced by `margin`.

The call sends the model a request, which a paid API bills. It makes no
run of the study. A reply it cannot use is an error of class
`hr_design_failed`: one it cannot read, one that changes a setting not
in `settings` or gives it a value not listed, or one whose two arms are
the same. Call it again, or narrow `settings`.

## How the study is sized

With `size_by = "gate"`, the default, the number of tasks is the fewest
at which the accuracy test of
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
with its defaults passes equal arms with probability `power`. When the
comparison also needs the new arm to cost less (`cost_test`), that is a
second condition, which `power` does not cover: arms of equal accuracy
and equal cost fail it. The search starts at the larger of two bounds:
the closed form of
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
and the tasks the gate needs for the margin when no task differs (36 for
a margin of 0.10 and 72 for 0.05), since the gate never gives an
interval narrower than that. From there the power is computed exactly,
not simulated: each task is taken as its own cluster with one paired
difference, discordant with probability `p_disc` and then as often
better as worse, and the gate's rule is applied to every count of better
and worse tasks. Tasks are added until the power reaches `power` (one at
a time, or 1% at a time above 100 tasks). `set_by` says which bound set
the size: `"formula"`, `"floor"`, `"power"` or, below, `"rule"`. More
than one seed a task makes the differences smaller than this model takes
them, so the size is then on the safe side.

The closed form alone is far too small when the arms mostly agree: at a
margin of 0.10 and `p_disc = 0.02` it gives 18 tasks, with which the
gate passes equal arms about 1% of the time. `size_by = "formula"` keeps
that earlier sizing, to compare; the design then still reports the
gate's `power` at it. A design that expects fewer than 5 discordant
tasks carries a `note`.

With a `signoff_rule` the study is sized so that the rule can sign it:
at the rule's `min_conf`, and on at least its `min_clusters` tasks, each
taken as its own cluster. When `min_clusters` raised the size, `set_by`
is `"rule"`. When `min_conf` is above 0.95, `note` says that the size is
for that level: give it to
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
as `conf`. `size_by = "formula"` never raises the size to
`min_clusters`; a design with fewer tasks is then not runnable. If your
tasks share clusters, `min_clusters` needs more tasks.

## See also

[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Designing a study"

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
client <- hr_mock_client(function(messages, params) {
  '{"hypothesis": "A short prompt passes as often.",
    "new": {"name": "short", "settings": {"prompt": "short"}},
    "reference": {"name": "long", "settings": {"prompt": "long"}},
    "margin": 0.1, "rationale": "It costs less."}'
})
hr_design_study(client, "Is a short prompt enough?",
                settings = list(prompt = list("short", "long")), p_disc = 0.15,
                tasks_available = 300, run_usd = 0.2, max_usd = 100)
#> <hr_study_design> short vs long, margin 0.1
#>   A short prompt passes as often.
#>   120 task(s) x 1 seed(s) x 2 arms = 240 runs, up to 48 US dollars (budget 100)
#>   Size set by the closed form of hr_n_needed(); the gate passes equal arms 80% of the time
#>   Runnable once a person approves it.
```
