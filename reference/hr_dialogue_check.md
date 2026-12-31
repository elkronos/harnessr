# A test of what a conversation keeps as it condenses its history

Builds a benchmark for
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
that plays one scripted dialogue through an
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
under each way of condensing it and asks about what was planted in its
earlier turns. Each arm is one mode:

- `"none"`:

  The whole history in every request, the ceiling.

- `"mask"`:

  `condense = "mask"`: old tool reports go out as ID stubs.

- `"summary"`:

  `condense = "summary"`: old turns go out as summaries a summariser
  writes.

- `"mask_then_summary"`:

  Masking first, then summaries.

- `"restart"`:

  `restart_trigger`: past the trigger, the history is replaced by one
  message that carries the user's own words.

Every arm gets the same budget, `budget_share` of the dialogue's own
tokens, so the history passes the triggers partway through and each mode
has to condense it.

## Usage

``` r
hr_dialogue_check(
  n_facts = 6L,
  n_lures = 2L,
  correction = TRUE,
  requirement = TRUE,
  filler = 6L,
  n_dialogues = 1L,
  modes = .hr_dialogue_modes,
  ...,
  budget_share = 0.6,
  seed = 1L,
  split = "test"
)

# S3 method for class 'hr_dialogue_check'
print(x, ...)

hr_dialogue_summary(check, bench)
```

## Arguments

- n_facts:

  Facts per dialogue, 2 to 10.

- n_lures:

  How many of the facts get a lure, 0 to `n_facts - 1`. When not given,
  2, or `n_facts - 1` when that is smaller.

- correction:

  Whether the last fact is stated wrongly in the first report and
  corrected by the user in the last round.

- requirement:

  Whether the dialogue starts with a rule the user sets, checked by an
  item of its own.

- filler:

  Neutral sentences per site report, 1 to 12. More filler makes the
  reports, the part masking and summaries fold, longer.

- n_dialogues:

  Dialogues to build, each its own cluster, with its own places and
  values.

- modes:

  The arms to build: any of `"none"`, `"mask"`, `"summary"`,
  `"mask_then_summary"` and `"restart"`. All five by default.

- ...:

  Other arguments of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  that every arm's conversation takes, such as `summary_client`,
  `summary_model`, `summary_tags`, `mask_recent` or `restart_trigger`.
  The check sets `client`, `system`, `trace`, `condense` and `budget`
  itself, and the governor of
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  applies through the run's trace, so `governor` is refused here; pass
  it to
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).
  Only the `"restart"` arm restarts: it takes `restart_trigger`, 0.85
  when not given, and the other arms leave it out.

- budget_share:

  The budget of every arm's conversation, as a share of the dialogue's
  own tokens (the text of its turns, counted with
  [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
  for the conversation's model), above 0 and at most 1; 0.6 by default.

- seed:

  A whole number that fixes the places, values and filler.

- split:

  The split of every item; see
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md).

- x:

  An `hr_dialogue_check`.

- check:

  An `hr_dialogue_check`.

- bench:

  An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result on `check$reference`, run with `check$arms` and `check$scorer`.

## Value

`hr_dialogue_check()` returns an object of class `hr_dialogue_check`, a
list of `reference` (an
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
whose payloads hold the dialogue's turns, its system prompt and the
question), `scorer` (an
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
named `"dialogue"`), `arms` (a list of
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
one per mode, named by mode), `items` (a data frame of `item`,
`dialogue`, `kind` (`"fact"`, `"lure"`, `"correction"` or
`"requirement"`), `source` (`"tool"` when the value that counts was in a
site report, `"user"` when the user wrote it), `round` (the round that
planted it), `question`, `answer`, `lure` and `superseded`) and
`dialogues` (the turns of each dialogue, as data frames of `round`,
`role`, `origin` and `text`).

`hr_dialogue_summary()` returns a data frame with one row per arm, in
the order of `modes`: `fact_recall` (the share of runs on fact, lure and
correction items whose reply holds the value), `tool_recall` (the same
over the values a site report stated), `lure_rate` (the share of runs on
lure items whose reply holds the lure's value), `correction_won` (the
share of runs on correction items that are right), `requirement_kept`
(the share of runs on the requirement item whose reply holds the code),
`tokens_in` and `usd` (the mean input tokens and dollars of a run, every
request of the replayed dialogue and the summariser's included; `usd` is
`NA` when a model has no price), `summaries` and `summaries_failed` (the
mean number of summaries a run made and of summary requests that gave
none, read from the run traces in `attr(bench, "traces")`; `NA` when
those are gone; 0 for an arm that does not summarise) and `runs`.

## Details

A dialogue starts with a rule (with `requirement = TRUE`): "end every
answer with the project code PX-4182". Then comes one round per planted
fact: a tool's site report of `filler` neutral sentences, added with
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
as a refetchable turn, and a user turn sent with
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md).
Odd-numbered facts are stated in the report ("The budget of the Harbour
depot was 41.3 million dollars."); even-numbered ones in the user's own
turn, which is pinned. For the first `n_lures` facts the report also
states the same measure for a near-namesake ("the Harbour depot annexe")
with another value. With `correction = TRUE`, the last fact is stated
with a wrong value in the first report and corrected by the user in the
last round ("Correction: ... The figure of 212 given earlier was
wrong."). The replies to these turns are the model's own.

Each item is the whole dialogue followed by one question: one per fact,
and with `requirement = TRUE` one more, "Which site reports have you
seen so far?", whose answer must carry the project code. Every item
therefore replays the dialogue: an arm sends one request per round, plus
one for the rule and one for the question, and the summary arms send the
summariser's requests as well. `seed` fixes the values by arithmetic,
without the random number generator, so the same call builds the same
check in any session.

The scorer folds case, white space and thousands separators and finds a
value as a whole number or word, so "41.3" is found in "41.3 million"
but not in "141.3". A fact item is right when the reply holds its value.
A lure item is right when it holds the value and not the lure's. A
correction item is right when it holds the corrected value and not the
superseded one. A requirement item is right when it holds the code. The
`outcome` names what was found: `"answer"`, `"lure"`, `"superseded"`,
`"answer+lure"`, `"answer+superseded"` or `"other"`. No model judges a
reply.

Each arm builds its conversation with the run's client and trace
(`ctx$client` and `ctx$trace`; see
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)),
so every request, the summariser's included, is held to the benchmark's
governor, sent at the run's draw and priced in the run's `usd`. A
request of the dialogue that fails ends the run with that failed result,
which is scored as an error. A summary request that fails does not: the
conversation goes on unsummarised, as
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
does, so a summary arm whose summariser always fails scores like the
ceiling. The `summaries` and `summaries_failed` columns of
`hr_dialogue_summary()` show it. The warning of class `hr_pins_overflow`
that a history still over the budget raises is muffled inside the arms:
the check sets a small budget on purpose.

## See also

[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Checking what condensing loses"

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
chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
chk
#> <hr_dialogue_check> 1 dialogue(s), 5 item(s): 2 fact, 1 lure, 1 correction, 1 requirement
#>   each item replays 5 user turn(s) and asks one question
#>   arms: none, mask, summary, mask_then_summary, restart
chk$items[, c("item", "kind", "source", "answer", "lure", "superseded")]
#>              item        kind source  answer  lure superseded
#> 1        g1.lure1        lure   tool   3,565 4,120       <NA>
#> 2        g1.fact2        fact   user  10,237  <NA>       <NA>
#> 3        g1.fact3        fact   tool    42.5  <NA>       <NA>
#> 4  g1.correction4  correction   user     321  <NA>        264
#> 5 g1.requirement5 requirement   user PX-4101  <NA>       <NA>

# A stand-in model that answers from what it was sent: the last value it
# can see for the place asked about, and the project code when it was
# sent the rule.
reader <- hr_mock_client(function(messages, params) {
  text <- paste(vapply(messages, function(m) m$content, ""), collapse = "\n")
  ask <- messages[[length(messages)]]$content
  code <- regmatches(text, regexpr("PX-[0-9]+", text))
  place <- regmatches(ask, regexpr("(?<=of the |to the |did the )[A-Z][A-Za-z ]+?(?= have|[?])",
                                   ask, perl = TRUE))
  if (!length(place)) return(paste("Noted.", code))
  hits <- regmatches(text, gregexpr(paste0(place, " (was|came to) [0-9.,]+"), text))[[1]]
  paste(if (length(hits)) hits[length(hits)] else "Not stated.", code)
})
bench <- suppressWarnings(hr_benchmark(chk$arms[c("none", "mask", "restart")],
                                       chk$reference, runs = 1, client = reader,
                                       scorer = chk$scorer))
hr_dialogue_summary(chk, bench)[, c("arm", "fact_recall", "tool_recall", "lure_rate",
                                    "correction_won", "requirement_kept")]
#>       arm fact_recall tool_recall lure_rate correction_won requirement_kept
#> 1    none         1.0           1         0              1                1
#> 2    mask         0.5           0         0              1                1
#> 3 restart         0.5           0         0              1                1
```
