# Ready-made flows

Four common shapes of
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md).
Give the steps, and each function wires them. The result is a flow like
any other: print it, derive from it or compare it in a benchmark.

## Usage

``` r
hr_flow_revise(
  draft,
  check,
  revise,
  done,
  name,
  ...,
  max_times = 3L,
  at_limit = c("stop", "go_on")
)

hr_flow_route(choose, routes, name, ...)

hr_flow_split(parts, merge, name, ..., split = NULL)

hr_flow_vote(voters, name, ...)
```

## Arguments

- draft, check, revise, choose, split, merge:

  Steps, from
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
  or
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md).
  `split` may be `NULL`.

- done:

  A function of what `check` returned that says whether the draft is
  good enough.

- name, ...:

  The flow's name, and more arguments of
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
  such as `max_usd`, `save_dir` and `workers`. `hr_flow_revise()` has a
  loop, so it needs `max_usd`, the most one run may spend in US dollars.
  The others need it when a step is an agent or `workers` is above 1.

- max_times:

  The most revisions.

- at_limit:

  What happens when the last revision is still not good enough: see
  [`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md).

- routes, parts, voters:

  Named lists of steps.

## Value

An
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
as
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
returns.

## Details

- `hr_flow_revise()`:

  `draft`, then `check`. While `done` says `FALSE` of what `check`
  returned, `revise` gets that and `check` runs again on what `revise`
  returned, at most `max_times`. The result is the draft, or its last
  revision.

- `hr_flow_route()`:

  `choose` returns the name of one of `routes`, and that step alone gets
  the item. A name that is not there is an error.

- `hr_flow_split()`:

  Each of `parts` gets the item, or what `split` returned. `merge` gets
  a named list of what they returned.

- `hr_flow_vote()`:

  Each of `voters` gets the item and gives an answer. The one given most
  often wins.

A vote compares the answers as text, without regard to case or outer
spaces. It returns a list of `answer` (`NA` for a tie), `votes` (the
count of each) and `share` (the winner's part of the votes). Give the
voters different models or jobs: one model asked the same thing may
repeat its own mistake, and through a cache it gives the same reply.

`hr_flow_split()` and `hr_flow_vote()` run their steps at the same time
when you give `workers`.

## See also

[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md),
section "Start from a ready-made shape"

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
say <- function(text) hr_step("say", build = function(p) function(input, ctx) p$text,
                              params = list(text = text),
                              schema = hr_schema(hr_param("text", "string")))
hr_flow_vote(list(a = say("yes"), b = say("Yes"), c = say("no")), name = "vote")$run("Is it?", list())
#> $answer
#> [1] "yes"
#> 
#> $votes
#> yes  no 
#>   2   1 
#> 
#> $share
#> [1] 0.6666667
#> 

hr_flow_route(hr_step("choose", function(input, ctx) if (nchar(input) > 9) "long" else "short"),
              routes = list(short = say("a short one"), long = say("a long one")),
              name = "by-length")$run("hello", list())
#> [1] "a short one"

hr_flow_revise(draft = hr_step("draft", function(input, ctx) input),
               check = hr_step("check", function(input, ctx) input),
               revise = hr_step("revise", function(input, ctx) paste0(input, "!")),
               done = function(x) nchar(x) >= 8, name = "longer", max_usd = 1)$run("hello", list())
#> [1] "hello!!!"
```
