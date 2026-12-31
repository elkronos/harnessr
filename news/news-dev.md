# Version dev

## harnessr 0.9.0.9001

### In short

- New: workflows
  ([`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)),
  agents as steps
  ([`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)),
  teams and swarms of agents
  ([`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)),
  notes between coding runs
  ([`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)),
  and five guides: `first-harness`, `workflows`, `swarms`, `conditions`
  and `review-check`.
- No argument, option or run setting of 0.9.0 has another default value.
  Many faults are fixed, so some results differ from 0.9.0’s. The
  entries below say which.
- When you upgrade: finish a running experiment first, since
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses to go on under another version of harnessr unless you pass
  `changed = "warning"` or `changed = "allow"`. Give a client the
  address your provider answers at, since it no longer follows a
  redirect to another host. Register a price for the model that writes a
  coding run’s summaries, if it is another one than the run’s own.
- Coming from an older version?
  [`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
  says what to change in your code.

### Guides, workflows and teams

- The documentation is arranged by what you want to do: get started,
  build your own harness, test what works, then the parts of each layer
  and the appendices.
  [`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
  is a new guide that builds a small harness, changes a part and
  compares the versions.
  [`vignette("conditions")`](https://elkronos.github.io/harnessr/articles/conditions.md)
  lists common errors and warnings by class, and
  [`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md)
  covers checking a review against people. The guides on composing,
  extending, evaluating, reviewing and the coding agent are put in a new
  order, and some sections moved between them. The website’s map of
  functions starts with “What you can build”: five goals with their
  steps, the parts you can exchange and code that runs offline.
- The guides are corrected against the code.
  [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
  is a new guide to building a workflow, and
  [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)
  one to running several agents at once.
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  is about steps and chains again.
- [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  runs steps as a graph and returns an arm, as
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  does.
  [`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md)
  says which steps a step follows, when it runs, and whether it goes
  back to an earlier step. A loop needs `max_times`, and a flow with one
  needs `max_usd`. Chains are unchanged.
- [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  lets agents from
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  work together by sending messages, in rounds, within one budget: a
  lead with subagents, peers who all hear each other, or a network with
  the links you give. Git merges the patches of its coding agents and
  the harness tests the result. A team is a step, so it can go in a flow
  and be compared with one agent.
- [`hr_graph()`](https://elkronos.github.io/harnessr/reference/hr_graph.md)
  draws a workflow, a team or a swarm on a page you can explore, and
  replays a run on it: select a box to read about it and what it was
  given and said. `edit = TRUE` lets you change a team in the drawing
  and copy the code for it.
  [`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
  in the context of a run as `flow_log`, keeps what each step was given
  and returned.
  [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
  and
  [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)
  have such graphs in place of drawings in text.
- [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  lets a model put a workflow together from parts you give: which parts,
  in what order, with which branches, loops and teams, and what each
  agent is asked to do. You see the design before anything runs. It
  cannot change a part’s tools or limits, and one that breaks a rule is
  refused whole.
  [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  designs for each item of a benchmark.
- `ag_step(start = "patch")` lets a coding agent start with the patch of
  the step before it applied. A repair that starts over goes back to
  that patch too.
- [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  makes an agent a step of a flow or a chain, with its own job, model,
  tools and limits: one that answers, one with read-only tools, or a
  coding agent in its own sandbox. What it spends counts toward the
  flow’s `max_usd`, which a flow with an agent needs.
- `hr_flow(save_dir = )` saves each finished step. Run the flow on the
  same item after an error or a crash and it goes on from there, with
  all its attempts held to one `max_usd`. A step whose code, settings or
  input changed runs again.
- `hr_flow(workers = )` runs steps that do not depend on each other at
  the same time, each held to an equal share of what the flow has left.
- `hr_node(wait_for = "person")` stops a flow until a person answers.
  [`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md)
  lists what waits and
  [`hr_flow_answer()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md)
  approves it, changes it or refuses it.
- Ready-made flows:
  [`hr_flow_revise()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
  [`hr_flow_route()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
  [`hr_flow_split()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md)
  and
  [`hr_flow_vote()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md).
  `hr_node(input = "item")` gives a step the flow’s item.
- `dev/ci/before-push.R` looks for the kinds of mistake that have failed
  checks on GitHub, and a git hook refuses to push a commit that has not
  passed it.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  flags unsupported figures and possible contradictions in the current
  text. It records unreadable replies, request costs and reasoning
  effort. The whole-draft comparison now takes one pass without flag
  labels.
- [`gr_accept_repairs()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  checks selected suggestions against the current draft and evidence
  before applying them together.
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  shows the edits, the current text and the cost of each repair.
- Quote insertions require an exact match, including case. A missing
  move destination can no longer select text inserted earlier in the
  round.

### Statistics and evaluation

- Columns of class `integer64`, which data.table, readr and database
  drivers return, are read as their values.
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md),
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
  [`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
  and
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  read the bits of the number instead, so a 1 counted as 0.
- A blank human label is missing, as `NA` is.
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  counted a blank cell of a labelling sheet as a negative, which could
  pass the minimum number of negatives and move the specificity. A
  validation made from such labels no longer agrees with them when it is
  checked: run it again.
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  and
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  took it for a category, and
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  scored the item as wrong.
- [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  warns (class `hr_label_off_scale`) when a human label is not one of
  the judge’s grades, such as `"Pass"` for `"pass"`. It still counts as
  negative.
- Two arms, or two sessions, with the same number of right runs in every
  cluster have a cluster variance of 0, whichever items the runs are on.
  Rounding in the last bit could give
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  an interval of no width, a passed non-inferiority test, a different
  rank, and
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  a detected change.
- `hr_alt_test(metric = "neg_rmse")` counts tied errors as ties for both
  whatever the unit of the labels. Labels in tenths could change the
  verdict.
- The interval for the cost or tokens per correct item in
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  counts the cluster resamples with nothing correct. They were left out,
  so the upper bound of an arm that is rarely right was too low. It can
  now be `Inf`, with a note.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  refuse a `correct` column with a value other than 0, 1, `TRUE`,
  `FALSE` or `NA`. A partial score of 0.4 counted as right.
- A blank cluster is refused, as `NA` is, by
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md)
  and
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md).
  An unfilled cluster column in a CSV file made one cluster of every
  such item, and most intervals came out too narrow.
- A seed gives the same draw whatever
  [`RNGkind()`](https://rdrr.io/r/base/Random.html) the session has.
  Intervals, splits and samples used the session’s generators, so
  [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  could refuse an honest record made in another session. Nothing changes
  under R’s default generators. In a session with others,
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  draws another sample from the same seed than before.
- `hr_experiment(workers = 2)` or more keeps
  `hr_options(offline_only = TRUE)` on in its worker sessions, whatever
  `worker_setup` does. The workers started with it off, so a runner
  could reach a real model from a session set to refuse that.
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  runs its experiments the same way.
- Those workers also start with this session’s spending limits where
  they are stricter than the defaults: `max_cost_usd`, `max_calls`,
  `max_tokens_total`, `max_output_tokens`, `allowed_models` and
  `allow_unpriced = FALSE`. A limit of 1 US dollar was the default 5 in
  a worker. `worker_setup` may still set others. A limit raised or
  removed in this session is not sent.
- Columns of class `integer64` are read as their values in more places:
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
  [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md),
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
  the text baselines and experiment reports. In the document layer:
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md),
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md),
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md),
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md),
  [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md),
  [`gr_seg_pk()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)
  and
  [`gr_seg_windowdiff()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md).
  Some gave wrong numbers with no message.
- Two arms or steps whose settings hold different functions made by one
  function have different hashes, so an experiment no longer mixes them.
  An arm or step that reads a setting from an environment by name
  (`s$prompt`) has a new hash when that setting changes. An arm given as
  a plain list that holds a function made by another function has the
  same hash in every session, so its experiment can go on after a
  restart. Hashes of arms with such settings change once: a folder
  started with one is refused as changed.
- `hr_experiment(workers = )` sends every run to a worker, also one that
  goes alone, so `worker_setup` applies to all. Workers of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  and
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  get the workspace functions and values that the runner, arms, tasks
  and `worker_setup` name, and look for packages in the session’s
  library paths.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  no longer writes a key or a header value from the runner’s details to
  `experiment.json`. Values an earlier version wrote are replaced at the
  next call.
- A run of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  whose worker died without saying what it spent has an unknown cost,
  not 0. It counts as `run_usd` against `max_usd`, with a warning.
- The detectable difference in
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  counts only tasks that have a score, and takes unequal cluster sizes
  into account, as
  [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  now does. It is larger for such designs, so fewer experiments are
  called equivalent. The report says that a changed setting never acted
  only when it could read the trace of every run of both arms.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  gains `cluster`, `inclusion_prob` and `ceiling`. It stops before any
  request when the shared record was made with one of them and you do
  not give it.
- [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  gains `positive`, the grade that counts as positive. Its `config_hash`
  can then match any grading configuration, and a schema whose verdict
  has no `enum` works.
- [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  scores an item with a blank label `NA`, as
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  documents, instead of stopping the benchmark.
- [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
  [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  and the other scorers that read text accept a single number, factor or
  logical in an output, as they do in a label. A correct numeric answer
  was a `"parse_failure"`.
- With `hr_options(secret_guard = TRUE)`, a judge request that carries a
  credential fails its own run (outcome `"judge_failed"`, one warning of
  class `hr_judge_secret_outbound`) and no longer ends
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  records it in `review_error` and keeps the other reviews.
- `hr_judge_validate(cluster = )` gives no interval for a statistic that
  is the same in every resample of clusters, and
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  say so. A judge with no errors showed \[1.000, 1.000\].
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  gives pass^k a Korn-Graubard interval, with a note, for an arm with
  the same value in every cluster.
- [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  and
  [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  match the rows of `coders` to the items by row name, and refuse row
  names that are not the item ids.
- The help of
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  and the judges vignette say to keep only the reportable rows before
  calling
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).
  With the development rows left in, the estimate was biased.
- [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  turns a time difference in `seconds` into seconds, where it took
  minutes or hours as seconds. A table it returns keeps its scale after
  [`subset()`](https://rdrr.io/r/base/subset.html) or a selection of
  columns, so
  [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
  no longer falls back to the nominal level.
- [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  refuses a consensus built from another score column, or from only some
  of the rows of `scores`.
- [`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
  accepts dates and date-times as item ids and clusters.
- [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  record a whole number used as an item id, cluster or stratum in plain
  digits, not as `"1e+05"`. A reference with such a cluster or stratum
  gets a new hash.
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  reads a saved trace that holds an infinite value.
- `hr_design_study(base = )` keeps a registered profile applied to
  `base` in both arms, and stops before the paid request when that
  profile has changed or is gone.
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  accepts such a base.
- `hr_gate(arms = )` compares the proposed change with the value the arm
  holds. A value such as `1e5` or `"window"` is accepted; a nearly equal
  number, or a map with the same values under other names, is refused.
- [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  and a printed configuration show a map setting as `name=value`, and
  write out all digits when two different values would print alike.
- [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  names the power the design MDD was computed at when it refuses a
  margin, instead of always saying 80%.
- [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  accepts one cluster, split or inclusion probability for all items when
  the value carries a name.
- Printing an
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  shows each pair’s own simultaneous interval when arm names hold
  spaces.
- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes an infinite cost per correct or solved item as the string
  `"Inf"` in every table that holds one
  ([`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)),
  so it no longer reads as a cost that is not known, which stays `null`.
- [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  refuses a seed that [`set.seed()`](https://rdrr.io/r/base/Random.html)
  cannot take before it locks the reference, and the baselines,
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
  [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  and
  [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  (`task_seed`) refuse one with class `gr_bad_setting`.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  with `base` checks `search_tasks` and every listed setting value
  before it asks the model, and a margin wider than the sign-off rule
  allows, or a missing hypothesis, gives a design that is not runnable
  instead of an error.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  refuses a setting given twice, before it sends the request, a design
  whose arm gives one twice, and two arms that hold the same settings in
  another order.
- The warning about runs stopped by a benchmark’s limits says when they
  are not counted because the judge failed admission.
- Printing some rows of a benchmark says that the cost is of the whole
  benchmark, and counts the runs from the rows shown.
- Printing some rows of an
  [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  table counts the conflicts in those rows and says that the
  disagreements are of the full table.
- [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
  computes interval and ratio agreement for scores on a whole-number
  scale such as `1:5`, or a rubric whose levels are numbers.
- [`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
  reads a UTF-8 file with accented letters in a C locale.
- [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  accepts settings that agree to 7 significant digits: the arms whose
  names would be the same get more digits, and
  [`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md)
  shows such values apart.
- [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  gives an arm a time difference with its unit, and the arm’s name, its
  `param.` column and its print show it (“5 mins”, not 5). A swept date
  or time is readable text in that column, a time with its time zone,
  where it was a bare number, and a column that holds both single
  numbers and vectors is written to 15 significant digits.
- [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  keeps two rows that differ only in the unit of a time difference or
  the time zone of a date-time, where it dropped the second as a repeat,
  and
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  no longer warns that such arms have the same configuration.
- [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  give arms that differ only in text row names, dimnames, the declared
  time zone of a `POSIXct` or another attribute of a setting different
  hashes. An arm, task or flow step with such a value gets a new hash
  once. What a data.table or a Matrix object stores when it is only used
  does not count.
- [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  accepts a list with dimensions among its `params`.
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  counts the dimensions of a list.
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  gives a date-time without a time zone of its own, in an arm or a task
  too, the same hash in every session, so an experiment can go on in
  another time zone. Hashes of date-times made outside UTC change once.
  The zone of a `POSIXlt` is never part of the hash of an arm or a task,
  since R writes the session’s zone into one made without a zone.
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  and
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  tell apart functions whose constants differ past 15 digits, and
  [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  tells `f(x)` from `f("x")`. A call, a formula or an expression has one
  hash whatever its place in a file, `options(keep.source)` and the
  locale. Hashes of calls, formulas and such functions change; other
  functions keep theirs.
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  tells apart two package versions, two lists that differ more than 32
  levels down and two large `integer64` ids, so
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  and
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  refuse an arm or a reference that changed only there. Hashes of such
  values change. A benchmark an earlier version saved is still accepted,
  though its hash cannot show such a change. One is refused, so that a 0
  changed to `NA` is seen: a hash made without ‘bit64’ of a value whose
  only `integer64` numbers are `NA`, or `NA` and 0. Make such a
  reference or benchmark again.
- [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md)
  and the baselines read a Latin, Greek or Cyrillic word as one term
  however its accents are stored and in whatever order, and keep the
  vowel signs of scripts such as Hindi in their word.
- [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md),
  [`hr_flow_vote()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
  [`hr_flow_route()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
  `keep_status` in
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  and the scoring of answers ignore the case of accented and non-Latin
  letters in a C locale too.
- Seeded results are the same in every locale: the intervals of
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md),
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
  the row order of an agreement table and of
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
  and the folds, classes and accuracy of
  [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md).
  For a given seed they can change once in locales other than C.
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  notes budget stops and errors in the frozen runs, as it did for the
  live ones.
- [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  tests a comparator named twice once, so the repeat no longer makes the
  test stricter.
- An
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  whose registration has no contrast for the candidate prints the
  candidate’s name and says that none matched; the result has a new
  element `candidate`.
- [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  counts a rerun named twice in `reruns` once.
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  leaves every arm that repeats the reference out of the family of
  comparisons, marks each as a rerun and names the further ones in a
  note.
- The `p_disc` column of
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  is 0 when no pair of runs differs; the detectable difference is
  unchanged.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses a registered contrast given again with another `confirmatory`
  or `cost_test`, as it did for another margin.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  writes the finished runs of a batch before it starts new workers in
  place of one that died, so a failed restart no longer loses them.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  no longer reads a worker’s record before it is fully written, which
  could record a finished run as failed.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  and
  [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  refuse arm names or task ids that differ only in case, which share a
  run folder on macOS and Windows; an experiment that already has both
  warns (class `hr_experiment_case`).
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  reads a cost given as text the same way whether or not the run’s
  `correct` is valid, and takes more than one cost as unknown.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  leaves out a value the runner returned without a name and warns (class
  `hr_experiment_unnamed`), where it added a column of `NA`.
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  stops when `arms` names an arm the results do not have.
- `run_usd` of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  and
  [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  may be given for each task, as a vector named by task id.
- [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  refuses a `by` column that the table computes itself, such as `usd` or
  `runs`, where it replaced the group’s value.
- [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  passes a judge whose kappa is below the human kappa by exactly the
  margin, whatever the rounding.
- [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  refuses a candidate named ‘tie’ in mode “pairwise”, since it could not
  be told from a tie.
- [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  reports a label table with no positive label in `note` where it
  stopped with an error; the error from
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  now also has class `hr_judge_too_few_labels`.
- A two-order judge without swap results is no longer described as asked
  in one order.
- [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  puts `>` before a line of an answer that starts like a section of the
  judge’s prompt, so an answer cannot pass for the reference or another
  candidate.
- [`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
  no longer acts on a value outside 0 to 1 when the calibration used
  `method = "none"`; the value takes the policy’s `on_fail` route.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  matches seeds and task ids whether they are held as integers or
  doubles, so a seed of 100000 no longer makes every run count as not
  started.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  holds the spend of every arm of the experiment against the proposal’s
  `max_usd`, gives the whole spend as `spent_usd_all` when there are
  other arms, and sets `budget_checked` to `FALSE` when a run of any arm
  does not say what it cost.
- `hr_gate(capped = "wrong")` sets `coverage_checked` to `FALSE` when a
  run a cap stopped had no score.
- [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  refuses `strata` that give one item two different strata.
- [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  and
  [`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md)
  refuse a `key` that gives a field twice. The first was used before.
- Counts above 2147483647 are held at that number, where they became
  `NA` or stopped with an unclear error, in
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  (`orders`),
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  (`n_pos_min`, `n_neg_min`),
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  (`n_contrasts`),
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md)
  (`k`),
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  (`min_errors`, `isotonic_min_items`, `min_clusters`),
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md),
  [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md)
  and
  [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md).
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  refuses such a number of `runs`, and
  [`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
  names the counts when `seed_n` is that large.
- Printing a rubric, and the scores and judge records that show its
  text, writes every character that a terminal may leave out as a
  visible escape code: invisible characters, line separators, marks that
  reorder text, variation selectors and blank letters. Emoji that hold
  U+FE0F or U+200D show those codes too.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  records a hash of the `extra_body` of a client in the runner’s
  details, and refuses a restart in which it changed, as it does for
  another model or host.
- A task’s `cluster`, `family`, `size`, `split` and `tags` in
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  and a question’s `cluster`, `kind` and `where` in
  [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
  may be numbers or factors and are recorded as text. They were left out
  without a word, so related tasks counted as independent and a report
  could call a difference detected when it was not. A study that an
  earlier version started goes on with the corrected values, so its
  report may change.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses a task’s `cluster` with several values, and a task or a
  plain-list arm that gives a field twice, as
  `c(base, list(effort = "high"))` does when `base` has `effort`. In a
  folder that has started it warns instead. A runner’s result that gives
  a field twice with different values is recorded as an error, and a
  scorer’s result that does so for `correct`, `failure_kind` or
  `outcome` stops the benchmark. The first value was used without a
  message.
- A runner of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  may return a time difference, recorded in seconds, or a value of
  another class. A run whose result cannot be written is recorded as an
  error with its cost, and the experiment goes on. Both stopped it and
  lost the paid run.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses an arm name or task id over 255 characters before any run, and
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  shortens the name of an arm that sets many settings, which could be
  too long for a folder.
- Functions that take data read 64-bit integers (class `integer64`) as
  their values whether or not ‘bit64’ is loaded, and so are the results
  of a runner, a scorer, an arm or a function of yours. A `sens_min` of
  1 in
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  was read as almost 0. References, contrasts, benchmarks, experiments,
  judge validations and saved flows made with such integers are still
  accepted, also an arm or a reference saved with
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html) against a new
  benchmark or experiment. Not yet recognised is an arm that
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  made from a chain or a flow with them in a step’s settings.
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  gives a 64-bit integer one hash whether or not ‘bit64’ is loaded.
  References, experiments, proposals, gates, sign-offs, judge
  validations and flows saved by an earlier version are still accepted
  where the hash of the same content has changed.
- A value left in the workspace with the name of a local variable no
  longer changes the hash of an arm, a step or a chain. A leftover
  function of that name still can, and so can a value when the code uses
  [`eval()`](https://rdrr.io/r/base/eval.html),
  [`with()`](https://rdrr.io/r/base/with.html),
  [`do.call()`](https://rdrr.io/r/base/do.call.html) or another function
  that may look past its own variables (see
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)).
- [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  gives settings that differ only in a time zone, a type, an attribute
  or the values of a closure names and `param.<name>` values of their
  own, where it stopped with an error. The column of a date-time has its
  offset and time zone, and one that mixes numbers and text writes
  100000 as the arm’s name does.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  counts arms with as many correct runs in a resample as tied, so the
  frontier share and the ranks no longer turn on the last digit of a
  sum.
- `hr_experiment_report(compare_at = )` gives an arm whose runs cost
  nothing, or nearly nothing, all of its recorded runs, not one.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  gains `cost_test`. A design made with `base` says when its registered
  comparison also needs the new arm to cost less, and
  `cost_test = FALSE` leaves that out.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  refuses blank responses and references before it sends a request, and
  names the rows.
- [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
  gives an enum parameter set to `NULL` its default, not its first
  choice.
- A round number such as 100000 is read as its digits, not as 1e+05, in
  flow votes and routes, baseline labels, signals and calibration keys.
  A calibration saved with the old form is still accepted.
- The printed forms of
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
  and the messages about a design, show large counts with every digit.
  The sentences kept by a gate, a monitor, an admission, an experiment’s
  findings and report, a study design and a refused retry are the same
  whatever the `OutDec`, `scipen` and `digits` options say.
- A printed
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  says its search tasks are those the change was found on. It called
  them held out, which is what the tasks that test it are.
- The error of
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  for a `base` it cannot sweep names
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  and
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  beside
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md).
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses arm names or task ids it cannot name folders by with a line of
  names to use instead. The arms of
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  have such names.
- A printed
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  says how many runs of an arm ended in an error and, when the column
  `error` holds the message, why the first did. An arm whose every run
  failed read as “0 of 2 solved”.
- The help of
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  says that a bound of a rate near 0 or 1 can lie outside that range,
  and why it is returned as computed.

### Screening and records

- `concurrent` in
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  keeps `max_total_calls`, `max_total_usd` and a governor’s limits when
  a document’s read fails and a copy of it is read instead. The answers
  of its group that were not recorded yet were left out of the count, so
  the run could pass the limit without a word. A copy with no room left
  is now marked `"skipped"`, with a warning.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  keeps a RIS record whose `TY` line is missing or misspelled and a
  PubMed record whose `PMID` line is missing, with a warning (class
  `gr_export_mended`). Such a record was dropped, or joined to the one
  before it, and “records identified” counted one less.
- [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  refuses a `document_id` that two records share, as two editorials with
  no abstract do. It settled the first of them and left the other,
  without a word.
- `gr_screen(unclear = "second_model")` looks for the second model’s key
  before the first request. A missing key stopped the call after every
  record had been read and paid for, and no decision was returned.
- A `store` used inside a benchmark arm keeps each run’s answer apart.
  Every later run restored the first run’s answer, so
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  counted one reply as several and saw no spread between runs. Stores
  used outside a benchmark keep their keys.
- `gr_records(screening$forward, files =)` remembers the records the
  screening of abstracts did not keep. The file of an excluded paper
  could go to a kept one with the same first author and year. A file
  that is an excluded record’s now goes to none, and one that fits both
  goes to the kept record with a warning (class `gr_file_contested`).
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  keeps two records with one DOI apart when their titles and first
  authors both differ, and warns (class `gr_shared_doi`). The abstracts
  of a conference supplement often share its DOI. They were merged into
  one record, which could take the abstract of another work. It also
  warns when it merges records on a DOI although their titles differ.
- `gr_screen(concurrent = )` goes on when a worker process is killed,
  under `on_error = "continue"`. It ended with an error and returned
  none of the decisions made so far. The group’s documents and the rest
  are now screened one at a time, with a warning (class
  `gr_group_lost`), and the requests that were lost stay counted.
- A read with the skim, refine or hierarchical reader whose every
  request failed has the outcome `"failed"` on a trace that already held
  steps and after
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md).
  It said `"not_found"`, so an outage read as a document that does not
  say.
- `gr_extract(require_quote = TRUE)` lists a discarded value in
  `unknown_fields`. It was recorded as not reported, so
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  scored it as agreement with a reviewer who had left the field empty.
- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  tell a value that could not be read from one the document does not
  report. Both were sent to the model as “not reported”, and
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  counted both as studies that do not report the field. The prompt now
  says “unknown”, the status in `$values` is `"unknown"`, and a gap
  names how many studies are unknown. Requests without such a value are
  unchanged.
- A quotation of more than 10,000 bytes no longer fails the document
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  read it from, or a revision in
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).
- [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  warns when judged records have no screening decision, as after an
  early stop, a cap or a failed request. It left them out without a
  word, so recall could read 100% with the target met while eligible
  records were unread. They are still not counted as exclusions;
  `$undecided`, the print and the audit report count them. The target is
  no longer called met when counting them as not kept would miss it, or
  when the sheet is a sample, which cannot say how many there are.
  Records that nobody judged either are counted in
  `$undecided$not_judged` and named in the print, and a target that is
  met while there are some comes with a warning.
- [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  refuses a key it does not know, naming it and the keys it reads. A
  file with “exclusion” for “exclude” was read without its exclusion
  criteria and without a word. A file with “includes” or “excludes”,
  which worked by accident, has to be corrected, and notes under a key
  of their own removed.
- Sheets for people, from
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  and
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
  put an apostrophe before text a spreadsheet would run as a formula,
  such as a title that begins with “=”. Reading the sheet takes it off.
- [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
  [`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  and
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  stop instead of writing over a sheet that a person has begun to fill
  in. `overwrite = TRUE` replaces it.
- [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  refuses an extraction field whose name starts with `model_`, which
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  would skip. `gr_read_labels(items = )` joins an item column called
  `reviewer` as `model_reviewer`, so it is not taken for the person who
  filled in the sheet.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  finds duplicates and files for titles that carry HTML markup or
  entities, and treats “&”, “and” and a dropped “&” in a title as the
  same.
  [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  finds known papers among such titles.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  gives the same duplicates whatever the order of the exports. A record
  without a DOI is merged with one that has a DOI only when neither
  could as well be another work of that title.
- A BibTeX field that uses an `@string` macro is imported as the macro’s
  text, not its name. LaTeX formatting such as `\emph{...}` is taken out
  of fields, “and others” becomes “et al.”, and text such as
  `@mention{user}` inside a field is no longer a record of its own.
- [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  gives in `$seeds$record_id` the matched record’s own id when the
  records are a subset, and counts a seed and its copy once when the
  other rows of `duplicate_of` are blank, as in a table read back from a
  CSV file.
- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  keep the studies of an extraction table whose `duplicate_of` is blank.
  With `include_unclear = TRUE` they admit rows whose extraction was
  incomplete.
- [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  matches named `dates` to the databases by name, and refuses names that
  are not the databases’.
- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  with `concurrent` above 1 counts what a failed or waiting segmentation
  cost against `max_total_usd`, `max_total_calls` and the run’s
  governor. With `on_error = "stop"` it saves the answers already
  received for the group before it raises the error.
- A `store` reads a document again when the tokenizer registered under
  the same name with
  [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)
  has changed.
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  reads “Not reported.” and “N/A.” with a full stop as not reported. An
  author field such as “Not stated.” names no author, so a review no
  longer cites “(stated., 2019)”.
- [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  counts a cell that says “not stated”, “N/A” or the like as missing,
  and
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  no longer takes one as a moderator that explains a disagreement,
  unless the schema declares that category.
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  keeps the declared categories in `$categories`.
- [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  compares factor columns as their text, and a declared value such as
  “not applicable” as a value and not as a missing one.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  with a `store` restores the result of a file whose name is not ASCII
  when the session’s locale differs from the one that wrote it, such as
  a scheduled run in a C locale, and of a run with two registered
  models. It read and paid for the document again. A store written with
  two such models in a locale that sorts their ids differently is read
  again once.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  with a `store` reads an edited file again when its path is 1000 bytes
  or longer, and such a file is labelled by its name.
- In
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)’s
  summary a duplicate that made no request has `NA` in `priced`, `as_of`
  and `certain`.
- [`print()`](https://rdrr.io/r/base/print.html) of an extraction counts
  a document that contradicted itself once when the corpus holds a copy
  of it.
- A document stored by
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  with a custom module is read again when the module’s code changed only
  past the 15th digit of a number.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  reads an export file named twice once, and still matches a document
  whose path is given twice in `files`.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  finds the file of a record whose link writes the file name with
  percent escapes, such as `My%20Paper.pdf`.
- Matching records to files again no longer lists a file that a record
  keeps among `unmatched_files`.
- [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  keeps the names given to `limits` and `other`, as “name: value”.
- BibTeX authors joined by AND in capitals are read as separate authors.
- In a BibTeX record, page dashes and wrapped lines are read as hyphens
  and spaces, and a tie (“~”) as a space after any character. An address
  such as <http://x.org/a~b> and an approximate number such as ~50 keep
  theirs.
- [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  fills a seed’s blank fields, such as its DOI, from its copies before
  it looks for the paper.
- Reviewer names such as T, F or 01 stay as written when a reference
  sheet is read from a CSV file.
- [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  with several reviewers names the columns the sheet has in its message.
- The `decided` attribute of
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  counts only the documents the reviewers disagreed on.
- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  recognises a criterion quoted with the full stop after the closing
  quotation mark.
- [`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  refuses the reviewer id ‘assignment’, whose sheet was overwritten by
  the assignment file.
- [`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
  keeps task, annotation and user ids above 2^53 apart; they were
  rounded, so two tasks could become one.
- [`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
  finds the one field of an extraction sheet that was read with `items`,
  without `decision`;
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  records an extraction sheet’s fields in a `fields` attribute.
- [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  counts items, not rows, when it says whether there are enough labels
  to validate a judge, and gives the counts by item when several
  reviewers labelled the same items.
- [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  keeps an outline section whose description is blank, with the heading
  as its description.
- [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  accepts a field written as a plain string, and refuses a field, search
  or database of the wrong kind with class `gr_bad_protocol`.
- [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  tidies its `closing` heading as it does the model’s, so a closing
  heading with outer spaces or leading \# marks no longer appears twice.
- [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md),
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md),
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md),
  [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
  `figure_bands`, the settings passed to a recipe (as in
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  and
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md))
  and a recipe given as a list refuse an option, level, role, setting or
  field given twice. The first was used and the second ignored.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  takes a record’s year from the next field that has one when the first
  holds text such as “in press”. It reads a DOI given as a web address
  without the query or fragment after it, so the record matches a copy
  with the plain DOI, and keeps the `#` that ends an older DOI.
- [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  and
  [`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  with `blind = FALSE` stop when two columns would share a name on the
  sheet, such as `score` and `model_score`. One was left out without a
  message.
- [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  writes its rule in a `consensus_rule` column, so
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  no longer reports a sheet saved to a file and read back as “consensus
  by hand” when the reviewers agreed.
- [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  matches a document id such as 100000 that R prints as 1e+05.
- [`print()`](https://rdrr.io/r/base/print.html) of
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  say that recall is exact when every screened record was judged,
  instead of an interval with equal ends.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  say how many readable files in subfolders they leave out when
  `recursive` is `FALSE`.

### Requests, replies and cost

- An escaped NUL (`\u0000`) in a reply no longer cuts the text short.
  The JSON parser ended the string there without a word, so
  `"12\u000065 years"` was read, and could be verified, as “12”. The
  character is now read as U+FFFD, so the text keeps its length and a
  quotation or value that holds one fails its check. This covers the
  provider’s reply, JSON the model wrote and the arguments of a tool
  call.

- A reply that gives `prompt_tokens` with Anthropic’s cache counts
  beside it, as some gateways send, no longer has its cached tokens
  counted twice. Its recorded tokens and cost were too high.

- A client no longer follows a redirect to another host. The request
  took its `x-api-key` or custom key header with it and, on a 307 or
  308, its text. The call now fails and names the address, for model
  calls and embeddings alike. A 307 or 308 within the same scheme, host
  and port, or from http to https on the same host, is still followed.

- Tokens written to a prompt cache are priced at 1.25 times `input_usd`,
  the rate Anthropic bills a five-minute write at, when the model has no
  `cache_write_usd`. They were priced as plain input, so the recorded
  cost was too low and a spending limit could be passed. The first such
  write warns, once per model (class `hr_cache_write_price`). Recorded
  costs of runs with Anthropic’s prompt cache are higher than before,
  and such a run may stop earlier at the same limit. A registered
  `cache_write_usd` is used as before.

- A reply the provider ended early (finish reason `content_filter`,
  `error`, `pause_turn`, or a Responses API status such as `failed` or
  `cancelled`) is no longer taken for a whole one. It keeps its text and
  finish reason, carries `incomplete = TRUE` as a reply cut off at the
  output cap now does, warns once for each model and reason (class
  `hr_reply_incomplete`), and makes an answer partial. It is not written
  to an
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md),
  and one stored there by an earlier version is asked again.

- A replay tells apart calls that differ in the fields passed in the
  `...` of
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  (`seed`, `top_p`, `stop`). They were left out of the replay key, so a
  call with one seed was answered with the reply to another and no miss
  was counted. The key of a call without such fields is what it was. An
  older recording still replays where its steps show the same fields,
  warns (`hr_legacy_key`) where they cannot show them, and otherwise
  misses. A call without such fields takes the replies recorded without
  them first, and warns when it is given another. A client’s own
  `extra_body` is still not compared, and the help now says so.

- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  keeps a user message that begins “Constraints that still hold:”. It
  was taken for the package’s own restatement and dropped, with
  `changed` false and nothing in `changes`. Only an untagged message
  that is nothing but that line and a list is still read as one, and
  only when `constraints` are given.

- Removing the sandbox of
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  no longer changes the rights on files outside it. A link the run had
  made, or the repository held, to a folder or a file of the user’s left
  that folder or file open to every account of the machine (mode 777).

- A parallel batch stopped by Ctrl+C no longer leaves its temporary
  folder behind when another Ctrl+C, or a worker’s last note, comes
  while it cleans up.

- The guides say which version of `future` parallel requests need:
  1.40.0 or later. With an older one, Ctrl+C in a parallel batch can be
  taken for the failure of one request, and the run goes on.

- On R 4.5 and later a command, a git call or a sandbox works again in a
  C locale when a file name or an argument has a letter that is not
  ASCII. That R refuses such a command.

- On Windows in a C locale, files whose names are not ASCII are listed,
  written, unpacked and given to commands under their own names. R
  garbled or refused such a name there.

- A link in a knowledge folder that leads to a file of the same folder
  is read on Windows.

- [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  stores `dates` without names on R before 4.3 too.

- Text that is not ASCII is kept in a C locale. Names of files in a
  coding agent’s tools, protected paths, run records, notes, commits,
  patches, task sets, experiment results and replies were written with
  codes such as `<c3>`, and the check for secrets could miss a
  credential. Rubrics, the terms of
  [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md)
  and the hashed ids of
  [`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
  are the same as in a UTF-8 locale, and an experiment whose settings
  hold such text can go on.

- A flow, an agent step, a team, a design, a task review, a reading run
  or a share of a swarm whose dollar limit is at or below the session’s
  `reserve_usd` now runs. It stopped with a reserve error. The reserve
  is held back once, from the run’s own limit, and a run that has spent
  into it ends on its budget.

- What an agent step, a team, a designed workflow, a judge or a document
  stage had sent in a parallel worker is counted even when the worker’s
  process dies first. For a step with a trace of its own,
  `ctx$add_trace(trace, later = TRUE)` tells the run of it before its
  first request.

- `ctx$left()$governor` holds what is left of the session’s limits when
  the run’s trace has no governor. It gave each step the full limits.

- `hr_flow(save_dir = )` keeps the result of each step that finished
  when the process of a step beside it dies. It knows an identical item
  again in another locale or version of R, or read from a file. A step
  runs again, and a person is asked again, when the `input` setting or
  the form of its input changed. With workers, `max_usd` counts a step
  that was run again after its share refused it. Flows saved by an
  earlier development version start again once, with their spending
  counted.

- A step can settle a value for the whole run with
  `ctx$once(key, make)`, also when the run goes on from `save_dir`.

- Ctrl+C stops the run. While a command step or an agent’s command ran,
  or a team’s merged change was tested, it was taken for the command’s
  failure. A benchmark, an experiment, a calibration or a swarm recorded
  a wrong answer and went on to the next paid run.

- A command that exits with code 124 by itself is reported as failed
  with that code. Only one that reached its time limit is a timeout.

- A parallel batch with a client of `api = "messages"` has its key when
  it is set with `options(harnessr.api_key = )`, or in
  `ANTHROPIC_API_KEY` after the workers started.
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  sends the option to its workers too, and stops before its first run
  when the client has no key.

- An empty `api_key` given to
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  or
  [`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md)
  is no longer replaced by the environment’s key. The run stops with a
  `gr_auth_error`, unless the client has headers of its own.

- `hr_options(secret_guard = TRUE)` also checks the JSON schema, its
  name and the extra body fields of a request, and the error names the
  part that holds the credential. The automated profiles turn this
  option on.

- A credential that `command_env_keep` shows to programs is still masked
  by `mask_secrets`, refused by `secret_guard` and found by
  [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md).

- A store made with `mask = TRUE` masks the name and tags of a run or
  benchmark too, and refuses a record whose name or tags hold a
  key-shaped string.
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  continues the snapshot with the same name and tags when a run is put
  again.

- A trace no longer stores the user name, password or query of
  `api_base` or of a client’s `base_url`, and
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  hides those of a web address in events and titles. Traces saved
  earlier are not changed.

- [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
  and
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  refuse a setting, or an entry of a map setting, given twice. The first
  value won without a word, limits included.
  [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
  leaves an optional number with a bound and no default as `NULL`.

- `hr_options(offline_only = TRUE)` also stops a client’s own `embed`
  function, and
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  falls back to lexical vectors with a warning.

- [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  sends texts to a client’s own `embed` function in groups of
  `batch_size` and keeps the vectors for the session, so the same texts
  are not paid for again.

- The check before a read starts counts embedding requests by the
  embedder the read or its recipe names, and those of a client’s own
  `embed` function. A `max_calls` too small for them refuses the read
  before anything is sent, and a recipe with `embedder = "lexical"` is
  not refused for them.

- An array in `extra_body` or in a call’s extra fields, such as `tools`,
  is added to the array the request already has. It was dropped without
  a message. This holds however the array is written: a vector of two or
  more values or in [`I()`](https://rdrr.io/r/base/AsIs.html), or a
  matrix or data frame, whose rows are added. One bare value replaces.

- A matrix of `integer64` in those fields is sent row by row, not as one
  flat array, and long `integer64` values keep every digit in Messages
  requests too.

- A long `integer64` value in a JSON schema, given to
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  or
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
  or kept in the `params` of an arm or a step, is sent as a number with
  every digit, in a vector such as `enum` too. A reply is held to such
  an `enum` value digit for digit.

- A tool whose schema has `properties = list()`, or another empty
  schema, is sent with an empty object in place of an empty array.

- Under
  [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
  a parallel batch is raised, counted and logged as the same requests
  made in turn. Such runs may send another effort than before, so their
  cache and replay keys can change.
  [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  and
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  list the raises made on traces folded into a run’s trace.

- The `"state_snapshot"` strategy keeps a person’s own message that
  opens with “State of the work so far:”. After
  [`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
  the model is told when every item of the decisions ledger is dropped.

- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  leave out the requests that asked for ledger entries, and no longer
  count stubs, summaries and restart messages beside the turns they
  stand for.

- A conversation, a restart or a printed agent step no longer fails on
  bytes that are not UTF-8.

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  keeps the rules after a fenced code block that contains a `#` comment,
  and takes no line of such a block for a rule.

- In
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
  a conversation shows only its own requests and changes when several
  share a trace or a label, `text = "none"` withholds the owner’s name
  in its label, and a run is ok when a fallback recovered from its only
  errors.

- [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  lists `code`, a hash of the code you registered and the values it
  reads, for agent tools, sandboxes, loops, verifiers and context
  strategies. It is `NA` for a built-in one.

- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  and the hidden files of
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  refuse a path that leaves the repository by backslashes.

- `R CMD build` leaves out every file that `.gitignore` names as a
  secret, such as `.env` and `*.pem`.

- `hr_tool_loop(continue_cut = TRUE)` returns the whole of a continued
  reply when the model calls a tool before it goes on, including what it
  wrote beside every call on the way.

- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  returns the text of the model’s last reply when a cap or an error ends
  the loop, where it returned an empty string.

- A backend or mock handler that returns a successful `gr_result` with
  no text and no tool calls is reported as a failed call (“empty
  completion”), as one that returns an empty string already was.

- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  puts the limits of a JSON schema that an ellmer type cannot carry
  (`minimum`, `maximum`, `pattern`, `minItems`, `maxItems`, an `enum` of
  numbers) into the field’s description, where they were dropped.

- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  treats the fields of a schema with no `required` list as optional,
  where it made every one required.

- [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  scales the vectors of a client’s own embed function to length 1, as
  its help says, so their cross-product is cosine similarity.

- A Responses API reply with an empty `output_text` is read from its
  `output`, where it was reported as having no text.

- A chat reply with an empty `refusal` field keeps its answer, where it
  was reported as a refusal.

- A JSON reply in a code fence is read whatever the case of the fence’s
  label, such as `JSON`.

- A tool call whose name or arguments you changed in an assistant
  message that carries thinking is sent as you changed it, without the
  thinking, where the original call was sent.

- `hr_mock_client(mode = "at_cap")` keeps the tool calls and thinking of
  the handler’s reply.

- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  warns (class `hr_probe_lengths_skipped`) and names the lengths you
  gave that do not fit the model’s window, also those past the largest
  integer.

- [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  over an existing file, a sandbox write over a private one, and a test
  run’s changed or deleted private file that is put back no longer hold
  the text for a moment in a file other users can read.

- Saving a trace read back from a masked file keeps its count of masked
  strings, where the count became 0 or was left out.

- `hr_set_tokenizer("tiktoken", fn)` works without Python’s tiktoken,
  and the counts of such a function are recorded as estimated.

- Counts written with a comma for thousands, as in
  [`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md),
  [`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  and a printed
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
  no longer give warnings in a session with `options(OutDec = ",")`.

- [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  gives the same detail text for a trace and its saved file, with whole
  numbers in full (100000, not 1e+05), whatever the session’s number
  options are.

- The pages of
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  and
  [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  write costs and times with a decimal point whatever `options(OutDec)`
  is.

- The settings recorded by a review stage, a recipe’s trace and an agent
  run, the text of
  [`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
  and the reasons and notes stored with claims, calibrations, screenings
  and refused requests are written the same whatever `options(OutDec)`
  and `options(scipen)` are, and settings to 15 significant digits.

- In a flow that waits for a person, a refusal about an earlier input is
  removed when the step asks again, so
  [`hr_flow_answer()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md)
  can change the new refusal.

- [`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md)
  can change a step’s setting named `x`.

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  finds the files of a pattern when the repository’s path holds
  characters such as `[`.

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  reads the rules under headings such as “Rules:”, “Rules \##”,
  “**Rules**” and “2. Rules”, and no longer takes a horizontal rule such
  as `* * *` for a constraint.

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  refuses a file with a NUL byte, such as one saved as UTF-16, with an
  error of class `hr_bad_instructions` that names the file.

- [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  shortens or leaves out its notice when the pinned pieces leave too
  little room, so the result stays within the budget whenever the pinned
  pieces fit.

- The trace report no longer says another model answered when a
  “-latest” alias, or an alias the package knows, was answered by the
  version it names.

- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  takes the `na`, `null`, `auto_unbox` and `force` arguments of
  [`jsonlite::toJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html),
  which used to stop with an error.

- Registering a module again through its kind’s own function, such as
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
  drops the card of the module it replaces, as
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  does.

- A trace records an option that was set to `NULL`, such as
  `price_max_age_days`, as changed from its default.

- [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) of an
  [`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md)
  shows the default an enum was given instead of always its first
  choice.

- [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  starts its first event on a new line of `progress.jsonl` when a crash
  had cut off the last one.

- [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  no longer reports `ok = FALSE` for a run left with
  [`return()`](https://rdrr.io/r/base/function.html): the `run_end`
  event then has no `ok`, and its note says the run was left before its
  end.

- When one
  [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  runs inside another, requests made by the inner listener are no longer
  reported or counted by the outer one.

- [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  reports an embeddings request when it is sent as well as when it ends.

- With `mask_secrets` on, a key used as a name in a list, as a row name
  of a data frame or as a factor level, in a slot of an S4 object, or
  inside a trace or an answer held in an event is masked and counted in
  saved traces, stores, benchmark files and reports.

- [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
  and with it
  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  and the check at the end of a run, finds a credential’s value inside
  JSON text, where its quotes and backslashes are escaped; masking and
  saved flow results look for that form too.

- [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  places a request with no start time beside its neighbours, where it
  was placed seconds from zero.

- [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  takes requests in the order of their start times, so none reads a
  cache entry that a later one wrote.

- A local step of a trace records its time in UTC (`ended_utc`), and
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  places an error by the time its own request ended, so both, and
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
  are right when the clocks change during a run.

- [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  holds each step’s cached and written tokens to that step’s own input,
  so its total is the sum of the `usd` column of
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on the
  trace.

- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  keeps a first message that opens with “Summary of earlier work:” as
  part of the history, where it was left out as if the run’s own
  compaction had written it.

- [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
  returns an empty string for text that is only white space, as its help
  says.

- Token totals above 2147483647 are kept when a trace is saved and read
  back, and in
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  benchmark rows, corpus summaries and reports, where they were shown as
  2147483647 or as missing.

- [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
  holds an integer parameter with no bounds at 2147483647 and warns when
  a larger value is given, where it used the default without a word.

- `hr_conversation(condense = "mask")` accepts a budget above
  2147483647, and
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  such limits. Both failed on a missing value.
  [`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  and the decisions ledger refuse an id that large without a coercion
  warning, and the ledger names the id it was given.

- [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  adds the names in `replies` to `on` when `on` is not given, so a reply
  trigger with a name of your own raises the next stage; when a given
  `on` leaves one out, a warning says so.

- [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  no longer counts a raised request that a cap refused, and gives
  `resolved` as `NA` when the raised stage sent no request.

- [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  settles a raise correctly when a trigger’s name holds a comma and a
  space.

- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  takes a named list of paths as several traces also when a name starts
  with “steps” or “run_id”.

- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  raises `hr_report_unsupported` for a trace file that does not exist,
  and says which entry it was.

- [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  no longer ends in a “failures:” line with nothing under it.

- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  writes the full copy of an output again when the file it finds was cut
  short, and so does the coding agent for the copy in its run folder.

- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  refuses a path given twice, also when it is written in two ways, where
  it drafted only the first content. It refuses a path that passes
  through a linked folder of the repository, where it could copy a file
  from outside the repository into the patch, a deletion of a file the
  repository does not have, and a name that a draft in the folder
  already has.

- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  writes patches that `git apply` takes for a deleted or replaced
  symbolic link (not on Windows) and for a deleted or replaced binary
  file.

- [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  checks every rule it is given, also when two share a name.

- [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  refuses two filters on one column, where the second was ignored; give
  several values as `name = c("a", "b")`.

- A name given twice is refused, where the first was used and the rest
  ignored with no message: a request field in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  or `hr_client(extra_body = )`, also inside a nested object; a
  parameter of
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md);
  a price of
  [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md);
  a custom setting of
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  or
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md);
  a field of
  [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md)
  or `hr_options(actor = )`; a name in the `meta` of
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md);
  a setting of
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
  or
  [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md);
  a setting in the `change` of
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md);
  and an arm in the `arms` of
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md).

- A name given twice is refused in a message, an output schema, a tool’s
  parameters, a script client’s turn, the `titles` and `scores` of
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  the `refs` of
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
  the `ctx` of
  [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
  the `sends` of
  [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md),
  and the evidence of a profile or a parameter.

- A saved step of
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  runs again when the `extra_body` of the client changed, for example
  another reasoning effort. The saved reply of the other setting was
  returned.

- A whole number above 2^53, such as a long post id, keeps every digit
  in a model’s tool call, in
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and other schema replies, in
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  in saved traces and in the HTML report. It reaches your tool function
  as text. It came out as a neighbouring number, and the
  “state_snapshot” context strategy could take two tool calls for one.

- `gr_field(type = "enum")` accepts 64-bit integers as its values.

- Replaying a context strategy over a trace counts a message whose words
  were already said before a compaction as the new message it is.

- The workers of a parallel batch and of `hr_flow(workers = )` know the
  verifiers, context strategies, profiles, model cards, store kinds and
  coding-agent modules registered in the session. A layer can send its
  own with the `workers` field of
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md).
  The workers of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  still need them registered in `worker_setup`.

- With `save_dir`, a flow keeps a value from `ctx$once()` for the step
  that made it, and makes it again once that step’s settings, code or
  input changed, so an arm of a benchmark no longer gets another arm’s
  value. That holds too for a value made from `ctx$params`, `ctx$arm` or
  `ctx$item_id`. A saved step that read such a value is used only in a
  run of the same arm where the value is the same. A step with
  `save = FALSE` makes its value anew each time it runs.
  `ctx$once(key, make, shared = TRUE)` keeps one value for the whole
  folder, apart from the value of the same key without `shared`; its
  `make` is refused when it asks for a value that is not shared. With
  several workers, a finished step that only read a value can run again
  after a step beside it failed or `workers` changed (see
  [`?hr_flow`](https://elkronos.github.io/harnessr/reference/hr_flow.md)).
  In a folder where an earlier development version kept such a value,
  each step runs again once.

- `ctx$once()` refuses a key that holds an environment, an S4 object or
  an external pointer, since another one of that class would have got
  its answer. A step whose key has the value of a credential in it is
  not saved, with a warning of class `hr_flow_unsaved`.

- In a benchmark, a step of `hr_flow(save_dir = )` that reads
  `ctx$params`, `ctx$arm` or `ctx$item_id` has a saved result for each
  arm or item. It got what the first arm had saved. A step of yours that
  uses `ctx` in another way than `ctx$name`, as in `arm$run(input, ctx)`
  or in a generic of yours that is given `ctx`, may read any of them, so
  it now runs once for each arm and item. What an earlier version saved
  for such a step is used when it can be told whose it is: a value of
  `ctx$once()` in it says so, or only one arm ran in the folder. It then
  belongs to the first item that asks for it.

- Without a key, a client with `api = "messages"` names
  `ANTHROPIC_API_KEY`, the variable it reads, and no longer
  `OPENAI_API_KEY`.

- A request for an OpenAI model to Anthropic’s address, or a Claude
  model to OpenAI’s, is refused before it is sent (class
  `hr_provider_mismatch`), also when the model is the default one that
  `hr_client(api = "messages")` was left with. Name a model in
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  or in the call. A gateway is not checked.

- [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  refuses an `enum` whose `default` is not one of its `choices`. The
  error came only when a user of the module left the parameter out.

- A request or a read refused by a limit names what set it: `max_usd` or
  `max_tokens` of
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
  `max_usd` of a flow, an agent step, a team,
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
  [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md),
  [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md),
  the planner of
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  or
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
  a cap of
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  or a governor on the trace. It always named
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
  which then changed nothing. A limit that no setting raises, as the 5
  US dollars of the “agentic” reader, is said to be fixed.

- An error in the code of a step of
  [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
  or in its `when`, names the flow and the step. It read “Error in
  job$`fn(job`$x, ctx)”.

- [`print()`](https://rdrr.io/r/base/print.html) of a flow shows its
  wiring: each step in order, what it follows, its condition, its loop
  and the limits. For a chain it lists the steps.

- [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  no longer warns about “strings not representable in native encoding”
  in a C locale. The warning was about the package’s own code, and no
  text of a trace was changed.

### Reading, checking and writing

- A quotation that starts just after a sign the document writes with a
  space, as a word or before a currency mark no longer verifies in the
  wordings the check knows: “0.41 points” is not a quotation of “minus
  0.41 points” or of “from - 0.41 points”. A hyphen with a space before
  a whole number, after a word it does not know (“remained - 12 mm Hg”),
  can still be missed. Some quotations that verified are now refused: a
  decimal after a bullet (“- 2.5 mg daily”) or after a word and a dash,
  and many after a true minus sign (U+2212) used as a bullet or a dash.
  Include the dash in the quotation, or check these by eye.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  and
  [`gr_accept_repairs()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  refuse a quotation cut inside a word or a number, or just after its
  sign. “Enrolled 120” was inserted as the words of a study that
  enrolled 1204.
- The sign check excuses a sign only where the sentence says that the
  figure itself is a fall (“fell by 0.41”, “a reduction of 0.41”, “0.41
  points lower”). Words such as “lower back pain”, “less than 5%
  missing” and “weight loss trials” had switched it off for every figure
  in the sentence, in extraction, in revisions and in propositions.
- A soft hyphen (U+00AD) beside a number is read as a hyphen. Some PDF
  fonts use it for every hyphen and minus, and the default cleaning
  deleted it: a difference of -0.41 was read as 0.41 and “12-15 years”
  as 1215 years. Inside a word it is still removed. Requests change only
  for documents that have one.
- Merged cells of a table in an HTML page or a Word file keep the cells
  after them in their columns. They moved left, so a value of one arm
  was read under the other. A cell merged down is repeated in each row
  it covers. Requests change only for documents with merged cells.
- A MathML formula in an HTML page is read with its structure: “1/2”,
  “10^6”, “sqrt(16)”. Its numbers were run together, so a fraction 1/2
  read “12”. Requests change only for pages with such a formula.
- The parts of one written number no longer verify as values: 200 from
  “1’200” or from a number grouped by a thin space, 3.2 or 5 from “3.2 x
  10^-5”, 2 from “2 1/2 tablets”. The 5.6 of “5.6 x 10^9/L” still does,
  as the count in that unit. In an English sentence “132,6 mmHg” is
  132.6, and not 132 or 6; “arms 1,2 and 3” is still a list.
- The figure check on a written review reads a decimal comma and a
  middle dot. “0,61” was not checked at all, and “13,4” was checked as
  13.
- “45.2 billion” is no longer backed by a row, a draft or a quotation
  that says “45.2 million”, and
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  refuses a rewrite that changes a number’s scale or drops its percent
  sign.
- A revision pass (`coherence =`) that turns a claim round is discarded
  with a `gr_revision_reversed` warning: a “not” taken out or put in,
  “higher” for “lower”, or the two sides of a comparison exchanged. One
  that gives a claim to another study is discarded too. The check
  compares words, in English, so a reversal said in quite other words
  can still pass.
- Bullets, table rows and paragraphs without a full stop are checked as
  sentences of their own in a write-up, so a figure given to the wrong
  study or an uncited item in a list is flagged. List items marked
  (1), a) or iv) are too.
- A sentence whose full stop stands inside a quote mark or a bracket
  ends there, so it no longer borrows the citation of the next one.
  Abbreviations such as “a.m.” and “b.i.d.” no longer cut a cited
  sentence in two.
- The figure check reads “no more than 120” as an upper bound and “no
  fewer than 120” as a lower bound. It checks a figure after words such
  as “this study” or “in the placebo-controlled study”, which it took
  for a study number.
- Words such as “fewer”, “tendon” and “appearance”, and “May” before a
  day or a year, no longer count as hedges when a revision or a
  contradiction is checked.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  finds and offers a flagged sentence that runs over a line break. A
  quotation it inserts into an author-year write-up begins “The study
  reports:” and no longer names an internal study number.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  and
  [`gr_accept_repairs()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  no longer refuse a sound edit because the draft already holds a
  citation that cannot be verified. They refuse one that writes such a
  citation once more, or carries it into a section that was not shown
  the study.
- [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  checks a subheading inside a section against that section’s studies,
  and no longer reads rendered citation numbers and years as figures. A
  citation that
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  refused for a batch of studies stays a marker, and the refused studies
  are in `$section_refused`.
- `$uncited$shown` and `$section_studies` of a
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  result no longer list studies whose request was never sent.
- A citation with a number above 2147483647 is reported as unknown and
  no longer stops the read or the write-up.
- The quote verifier refuses a number cut out of a longer one whose
  thousands are grouped with apostrophes or no-break spaces. A quotation
  with the micro sign verifies against a source that has the Greek
  letter mu, and the reverse.
- The prompts and the audit report call a claim contested only when a
  study contradicts it.
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  keeps the closing section last, with its own brief, when the model
  proposes a section with the same heading.
- Chunks of Chinese, Japanese and other text written without spaces hold
  the document’s own text, with no space added between sentences, so a
  quotation across a sentence end is found. The fixed and recursive
  segmenters honour `overlap_tokens` for such text. Its chunks change.
- [`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md)
  is held to what its trace has left as well as to the governor it is
  given. With `client = NULL` it ranks with the lexical embedder
  whatever the session’s option says.
- In a Word equation, a part of a fraction keeps its parentheses in
  x/((n1 - 1)
  - (n2 - 1)), and a number beside a fraction, a superscript or a
    subscript is kept apart from it: two and a half reads “2 1/2” and
    not “21/2”. The same holds after a MathML formula on a web page.
- Equations, symbols, hyphens and note citations that a tracked change
  deleted from a Word file are no longer read.
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  warns with class `gr_ocr_unavailable` when a Word file has images that
  are not read because tesseract is not installed.
- One invalid byte in a web page declared as UTF-8 no longer garbles
  every accented letter on the page.
- The `captions` cleaner keeps a sentence about a table or figure
  numbered by chapter, such as “Table 3.2 shows …”.
- An agentic read stopped by its tool loop’s own step, cost or token
  limit has the outcome `"refused"`, not `"not_found"`. The reader shows
  the search result an answer cites as its evidence, and marks the
  answer partial when the search showed only the opening of that chunk.
- The preview reader names the chunks of a section by their ids after a
  retrieval step. It no longer marks a not-found answer partial when
  every section was skimmed, and its reason says what was skipped,
  failed or did not fit.
- An answer of the preview reader or of an ensemble no longer reports a
  citation of a chunk that a second read or a member did send as one
  never sent.
- The refine reader asks for citations in every request with
  `cite = TRUE`. With `refine_state = "ledger"` and `premise = TRUE` it
  reports a contradiction of the question, where it was counted as a
  failed call.
- Furigana and other ruby readings in Word and HTML files are left out
  of the text and no longer joined to the word they annotate.
- An absolute-position tab in a Word file is read as a space.
- Text that a Word run holds only in its compatibility fallback, such as
  some emoji and symbols, is read.
- Digits, brackets, punctuation and further signs inserted from the
  Symbol font in a Word file are read as what they show, not as a space.
- In a Word or MathML equation, a fraction with a superscript or
  subscript is written in brackets, as in (2/3)^3, and so is a product
  under a fraction bar: 1 over 2n reads `1/(2n)` and not `1/2n`.
- A web page that wrongly declares itself UTF-16 or UTF-32 is read as
  the single-byte or UTF-8 text it is, not as unrelated characters.
- [`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)
  accepts extensions with or without the leading dot; one given with its
  dot was listed and never used.
- An extractor registered again under its own name is now the last
  registration for its extensions, in
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  and in
  [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md).
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  encodes the raw spaces in a web address that already holds an encoded
  character, instead of failing to fetch it.
- [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
  gives the bytes of a status row that holds a file of unknown size,
  instead of `NA`.
- The `urls` cleaner leaves the punctuation, closing brackets and
  Chinese, Japanese or Korean text that follow an address.
- The `references`, `page_numbers` and `captions` cleaners work on text
  with Windows line ends given to
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md).
- The running-head options `header_max_chars` and `header_min_repeats`
  warn and use their default when the value cannot be read as a number,
  and accept one of any size, `Inf` included.
- Segmenting a very long document with `packing = "balanced"` no longer
  stops with an integer overflow.
- The `table_id` and `table_rows` of a chunk count the table rows it
  opens with as overlap.
- The overlap a chunk opens with keeps its line breaks, so table rows
  and list items stay on their own lines.
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  with overlap no longer stops with an invalid UTF-8 error, or opens a
  chunk with stray characters, when a paragraph ends in a no-break or
  ideographic space.
- Under `context_source = "llm"`, sibling headings below a skipped
  heading level are no longer sent as nested under each other.
- A second
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  keeps the first one’s note that no chunk reached `min_score` or that
  embeddings fell back to word matching.
- Printing a
  [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  shows the settings of an ingest or segment step, and a read step’s
  reader, when they differ from the defaults.
- The rerank reader counts a relevance score outside 0 to 10 as no
  score, instead of ranking chunks on the wrong scale.
- The rerank, preview and hierarchical readers no longer report failed
  requests when they are given no chunks, and preview no longer sends a
  request.
- [`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)
  names the default members, `retrieve` and `map_reduce`, for an
  ensemble that sets none.
- The `hierarchical` reader no longer lists a chunk whose summary failed
  in `chunks_used`.
- `map_reduce` reports a citation of a chunk that a limit kept from
  being sent in `notes$cited_unknown`.
- With `reread_on = "not_found"`, a `preview` answer is no longer
  partial for sections the plan skipped once the re-read has sent them
  all and found nothing; a re-read that was cut off or left chunks out
  makes it partial and says why.
- An ensemble that only one member answered keeps that member’s
  `$premise_verdict`, with its quote and whether it was found, and its
  `notes$structured`.
- Printing an answer says “text placed in no chunk” for evidence with no
  chunk, instead of “chunk NA”, and keeps the page and section of the
  other chunks.
- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  of an answer writes the notes that hold a list (`chunks_read`,
  `chunks_cut`, `findings_cited`, `clean_members`, `answered_by`,
  `unskipped`, `sign_mismatch`, `model_picks`, `agreement` and
  `criteria_status`) as arrays at every length, and the `answered` count
  of `map_reduce` as a number.
- The quote and entailment verifiers return “error” for a missing
  source, where they read it as the text “NA”.
- The quote verifier refuses a quote cut out of a contraction such as
  “can’t” or out of a letter with a combining accent.
- `quote_status` is “verbatim” for a word-for-word quotation from
  Chinese, Japanese or Thai text whose clause goes on beside it; a
  quotation that drops a negation written right beside it is still
  “unverified”.
- A quotation with an escaped emoji or another character written as two
  JSON escapes is compared as that character.
- `gr_verify_evidence(entailment = TRUE)` has its entailment column for
  an answer with no evidence too.
- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  and
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  count a study as a verified record when a quote for any extracted
  field verified, authors, year and title included, also when other
  values were dropped by `require_quote = TRUE` or could not be read.
  The write-up keeps these studies’ numbers in `$verified_records`.
- [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  accept a claims object whose table has only `claim_id`, `claim` and
  `kind`: the study counts come from its support table, and the
  moderator and scope are `NA`.
- [`gr_validate_claims()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  refuses a support row with no claim or no study, so
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  stops before any request and not after its paid calls.
- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  refuses `prominence` shares under names other than `top` and `middle`,
  which it used to read by position.
- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  stop with an error when `bib` names a role that does not exist.
- [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  with a `max_sections` above 2147483647 tells the model a number of
  sections, where it sent “Use at most NA sections.”
- A year or citation of “NR”, “not reported” or the like counts as
  missing, so it is no longer printed in a citation or the reference
  list; “n.d.” and “in press” are still used as years.
- [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  goes back to markers, with a warning, for a saved author-year write-up
  whose table does not give every study a citation key.
- A valid citation beside an unknown one is now rendered, and only the
  unknown marker is left as written.
- [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  no longer reports a citation it has rendered as left as a marker.
- Sentences that say studies contradict, conflict, disagreed or differed
  are no longer flagged as hiding a contradiction.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  now offers a flagged sentence that starts with a less-than sign, such
  as “\<5% of people dropped out”, for repair.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  refuses to insert a quotation of more than one sentence, which used to
  add a flagged sentence.
- A revision that writes “all-cause mortality” is no longer refused as a
  universal claim.
- [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  and the audit report count moderators cleared because they do not
  separate the studies.
- [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  counts citations to rows that do not exist right after the flow table,
  before the results.
- [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  no longer lists a stated gap as an unreplicated finding too.
- [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  matches declared categories to the table whatever the case and the
  space around them.
- The reason a moderator was cleared gives its values in full, to 15
  digits.
- The settings recorded for a write-up now include `style`, `references`
  and the bibliographic columns, and those for claims include the
  bibliographic columns.
- The audit report gives one prompt id for each revision pass that ran,
  made from the prompt that pass sent.
- `gr_compare(on_error = "continue")` records a first recipe whose own
  ingestion settings fail and runs the others.
- The scorer of
  [`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  no longer reads a chunk citation such as “\[chunk 248\]” as a value.
- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  gains `state_direction`: with `TRUE`, the model states each claim’s
  direction of effect when claims from several batches are merged, and
  findings that differ in it are kept apart in any wording. It is off by
  default, and its accuracy has not been measured.
- `gr_synthesise(cite_style = "numeric")` gives numeric citations for a
  table with no bibliographic column too, with a reference list of the
  documents. It fell back to `[study N]` markers.
- A reference whose title ends in a question or exclamation mark is
  printed without a full stop after it.
- A species name such as “E. coli” or an abbreviation such as “etc.”
  within a sentence no longer cuts the sentence in
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  and
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md).
  A sentence that ends inside bold or italic marks is one of its own, so
  an uncited claim no longer takes the citation of the next. One that
  may be a heading has the flag “bold or italic text, cites no study”
  and is not repaired.
- A quotation with an elision verifies when the words left out hold an
  initial, a species name such as “S. aureus” or a titled name within
  one sentence.
- The figures check takes a number after the word “study” for a citation
  only where the table has that study, so an invented count there is
  reported. It reads numbers grouped with an apostrophe (“3’500”) or in
  the Indian style (“1,20,000”) whole, and both numbers of “45-50%” as
  percentages.
- A letter that scales an amount of money, as in `$1.2 B`, `1.2 M USD`
  or `2.5 tn`, is read as its scale by
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  the quotation checks and the figures check.
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  stored such an answer as a verified 1.2. It is now missing and
  counted, as “1.2 billion” is, and a value of 1200000000 is verified by
  `$1.2 B`. Any answer to a number field with a K, M, B or T after the
  number, as in “1.4T tokens”, “85k” or “3 T”, with or without a space,
  is missing too, unless the field or the quotation shows that the
  letter is a unit or part of a name (“3 T” for a field strength, “5 M
  NaCl”, “40 B cells”, “Zone 2B”). Name the quantity in the field’s
  description, with its unit or currency: a field that names none has
  more such answers missing. The words are looked for in English only.
- [`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)
  has a new last argument, `scale`: “one”, “thousand”, “million”,
  “billion” or “trillion”, for a number or integer field. The model is
  then told how to write the number, and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  verifies it only at that scale. A plain 1.2 beside a quotation of
  `$1.2B` was stored as verified in every field. It is now verified only
  in a field in billions, by `scale` or by a description such as “in
  billions” or “(USD bn)”, and 1200 only in one in millions. In a field
  that names no scale only the full 1200000000 is verified. Any other
  value is kept, not verified and counted, and `require_quote = TRUE`
  drops it. Where it is the quoted amount at another scale, as 1.2 and
  1200 are there, a warning of class `gr_extract_scale_mismatch` says
  so; a number that is wrong at every scale, such as 120, has no such
  warning. A number with a K, M, B or T that nothing shows to be a unit,
  such as 18 beside “18 M, 28 F”, is not verified either: name the unit
  in the description. A scale that is not at the number, as in the
  heading of a table, is not seen. Fields without `scale` send the same
  requests as before.
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  shows the scale of a field, and says so where the extraction used
  another than the protocol gives.
- A minus sign, a bound such as “\<” or a currency mark is read with its
  number across a no-break or thin space, as typeset PDFs write it.
- With `refine_state = "ledger"`, a DROP line drops every finding it
  lists, as in `DROP 1, 2, and 3` or `DROP 1; 3`, and a part it could
  not read is counted as an ignored edit.
- `gr_route_calibrate(apply = TRUE)` can be run again with the same
  `dir`: the options it sets itself no longer count as a changed setup.
- The saved record of an answer read on a shared trace has the limit,
  the refusals and the cost of that answer’s own run only.
- The recursive segmenter with `overlap_tokens` no longer puts spaces
  inside words, numbers and addresses, so quotations copied from the
  document are found in its chunks. The structural one keeps a heading
  too long for `max_tokens` whole once and shortens it where it repeats.
- The `agentic` reader’s evidence for a chunk it saw only in part ends
  where the text it was shown ends. For a chunk a model rewrote while
  segmenting, that evidence is an “extracted” row checked against the
  document.
- A document without headings is planned by ranges such as `chunks 1-4`,
  and no longer listed as one section called `[no section]`.
- The cleaning log of
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)
  and
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  has an entry for each run of a step that is listed twice.
- [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
  and the agentic reader’s `read_chunk` tool refuse a number past the
  integer range by name.
- [`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)
  refuses an unknown `type` with class `gr_bad_field`, as it does the
  other mistakes in a field.
- `answer_document(max_cost_usd = )` and the like are still refused, now
  with where to set the limit.
- A `max_tokens` below the overlap of the recipe is what the warning
  names, not an `overlap_tokens` you did not set.
- The `gr_duplicate_recipe` warning of
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  gives the reason that was checked: identical read settings.
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  takes less than half the time, with the same result.

### Coding agent

- **An arm in which several agents share a task.**
  [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  makes an arm for
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  that gives each part of a task, as you divide it, to a separate agent.
  It merges their patches and lets the task’s own tests judge the
  result. The whole arm is held to one configuration’s caps, so it can
  be compared with one agent at the same limits. The agents do not talk
  to each other, and a patch that conflicts is left out and named.
  Whether this beats one agent has not been measured, and nothing uses
  it otherwise.
- **A model may divide the task, when you allow it.** Give
  `ag_swarm_planner(max_agents = 4)` as the `parts` of
  [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
  and a model decides for each task whether to use one agent or several,
  how many, and what each does. A plan above your limit is refused, and
  one agent does the task. The planner’s request counts toward the arm’s
  caps.
- **Several coding agents at once.**
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  runs a list of tasks, up to four at a time, each in its own sandbox
  from the same commit, under one budget you must give. It returns a
  table that puts failures and overlaps first. The same call again runs
  only what did not finish, and `retry` names what to try again. With a
  `planner`, a model divides one task among agents.
- **Do their patches work together?**
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  merges the patches of a swarm as git would, runs your test on the
  result and, with `deliver = "branch"`, gives you one branch when
  everything merged and passed. It makes no model call.
- **Notes that later runs can look up.**
  [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  has a model draw short notes on your repository from finished runs.
  You review them, and
  [`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md)
  gives those you accepted to a run through `knowledge.sources`. A note
  is left out once a file it is about has changed. Accepting without
  review is off unless you turn it on with
  `ag_notes(accept = "tests_passed")`. An experiment refuses notes that
  may give away its answers. Whether notes help is not measured yet.
- The record of an experiment’s run that had `knowledge.sources` gains
  `knowledge_calls`, how often the agent looked something up.
- A file whose name is not ASCII and sorts first no longer stops a
  coding run,
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
  the `view` tool,
  [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  with a pattern, the document tools or a merge of claims. R refused to
  sort such names when they carried no encoding mark.
- A coding run saves each reply, with its cost and its place in the call
  count, before the reply’s tools or the tests run. A run killed there,
  in its first step too, resumes with that call counted against its
  caps. The model is told which tool calls were cut off, and a final
  reply goes straight to its tests without being asked for again.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  finishes a run that was killed after it ended and before its
  `result.json` was written. Such a run could be neither resumed nor
  read. No model is asked to go on, and a branch or a patch delivered
  before the kill is not delivered again.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  says which new files it could not put back: those the patch does not
  hold, such as a binary file a `.gitignore` covers. The model is told
  their names, the trace has an event, and the result and the report
  list them as `ignored_lost`. They were dropped without a word before.
- The tests that decide a coding run no longer see the files the harness
  leaves out of every patch: `.harnessr/`, `.RData`, `.Rhistory`, an
  `.Rcheck` folder and what testthat leaves behind. A run could pass
  because of one. `ignored_files` lists those a run made, as its help
  said.
- A file the user may not read, such as one a command left with mode
  000, no longer makes
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  stop with no result. The run ends `"error"`, its `stop_reason` names
  the file, and the rest of the change and every paid call are kept.
- Tool arguments and model replies that are not JSON are only parsed. A
  short one that was a web address was requested, and one that named a
  file was opened, by the R process itself, outside the sandbox and
  before the policy saw the call. The same held for a line of an
  experiment’s record and for the text of a protocol file.
- A run that leaves a folder it may not read ends in an error that names
  the folder. git passes over one with a warning, so the run ended
  “passed” with a patch that lacked it.
- All runs of a task in an
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  with an agent runner, in
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  and in
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  start from one commit, so a branch that moves no longer gives arms
  different code. It is kept in `start-commits.json`, and notes in
  `knowledge.sources` are checked against it. The coding steps and teams
  of one flow or benchmarked chain start from one commit too.
- A saved coding step runs again, a swarm folder is refused as changed,
  and an experiment arm counts as another when a tool, loop, sandbox,
  verifier or context strategy its configuration names was registered
  again with other code or values, or when a prompt set of your own has
  other texts. A folder started earlier with such a setting is refused
  once.
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuses a run whose prompt set changed, with class
  `ag_config_mismatch`.
- [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  hashes a `parts` function made by another function by its code and the
  values it reads, so an interrupted experiment can go on.
- What a test run changes, deletes or replaces in the workspace is put
  back, so it is no longer in a coding agent’s patch and no longer ends
  the run in an error. A protected file that cannot be put back is named
  in the verdict, and that test result does not count. With
  `verifier.baseline = TRUE` this holds for the tests run before the
  model starts.
- A test run that replaces a hidden test file, or one the model added,
  with a folder or a link is reported as having changed its tests. A
  test file the model adds under the name of a hidden test is not
  reported as tampering, and stays out of the patch.
- The protected-path rule sees a write by a command that `env -C`,
  `sudo -D`, `git -C`, `git --work-tree` or `parallel --wd` runs in a
  protected folder. Putting a protected path back also removes a new
  ignored folder that is a git repository of its own.
- [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
  hears every rule: one that allows a call no longer keeps a later rule
  from denying it or asking about it.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuses a run that another process is still working on, with an error
  of class `ag_run_busy`. Of two processes that resume one killed run at
  the same moment, only one gets it.
- A run that was resumed and then killed no longer gives its result from
  before the resume.
  [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
  and
  [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  stop,
  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  lists it as unfinished and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  gives no status.
- A provider failure after an earlier refused request ends a run as an
  error and not as a budget stop, so `loop.auto_resume` can act on it.
- A final reply that was cut off and continued is kept whole in
  `final_text`. Its questions and assumptions are found under more
  headings, such as “Questions (2):” and “Open questions:”, and on the
  heading’s own line. A restart brief lists the questions a run stopped
  with.
- A run with a dollar cap is refused, unless `allow_uncapped = TRUE`,
  when the model that writes its summaries or the reviewer of
  [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)
  has no registered price.
- [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  and designed flows check the model a coding agent will ask,
  `model.actor` included, against the allowed models and for a price.
  The agent keeps to the time, the reply size and the models the flow’s
  trace allows. A run that ends in an error is a failed step
  (`ag_step_failed`), so a saved flow tries it again.
- A lead of an
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  may number its job lines, and may give one job to several agents on
  one line. An agent that reaches a limit of its own is reported as
  failed, and no longer ends the team as if its money had run out.
- [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  refuses a design whose jobs hold characters that do not show, or whose
  result steps would all be skipped together, before anything is spent
  on it.
- A refused
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  call no longer changes the tasks that
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  uses. Every planner request that was cut off counts toward `max_usd`.
  An interrupted swarm also asks agents that had resumed by themselves
  to stop.
- A swarm planner sees the whole repository’s files when a task names a
  folder in it, and not the names of files the hidden tests replace. It
  may name a part “prompt”.
- Notes proposed from a run whose task names a folder inside a
  repository are kept.
  [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  works when `max_usd` is below the session’s `reserve_usd`.
- [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  checks a task set when it is given a folder inside the repository, and
  reports a new operator, or a new function that the hidden tests pass
  by name. It,
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  and the checks on patches work when the temporary folder is inside a
  git repository.
- [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  no longer takes a context summary, an approval review or a ledger
  proposal for the agent’s reply.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  uses a map setting of the grid, such as `controller.rules`, in place
  of the base’s map, where it joined the two. It proposes a map whose
  entries moved to other names, and shows maps as `name=value` and an
  empty value as `(none)`.
- A function made a tool with
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  gets a JSON object as a named list, with its types. A tool whose
  schema gives an argument a list of types, such as string or null, no
  longer ends the run.
- `search_docs` and `read_document` show the accented letters of Latin-1
  and Windows-1252 files. Each was a question mark.
- A passed patch is applied to a checkout whose line ends come from
  `core.autocrlf` or `core.eol` in the user’s own git settings.
- Agent steps, workflow designs, swarm planners and edits arms whose
  clients differ only in `extra_body` are no longer taken for the same
  configuration; saved work made with such a client runs again once.
- [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  returns `passed = NA`, not `FALSE`, for a coding agent whose task has
  no test.
- [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  holds each run at the dollar cap of its own configuration, so a cheap
  task starts when its own cap fits `max_usd`.
- A patch that moves a file whose name is not ASCII, or that git writes
  quoted, is now checked against the protected files and listed in the
  overlaps of a swarm.
- The merged test of
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  and of a team of coding agents may take as long as the longest
  `tools.timeout_s` of its parts, and has the network only when every
  part had it.
- The cached, cache-write and reasoning tokens, `refusals` and
  `governor_refusals` in the records of
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  and
  [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  cover every run of the arm and the requests of the editor and the
  planner.
- [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
  counts the steps and tokens of a part named ‘merged’ in its totals.
- [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  no longer stops when the configuration already has a knowledge file
  named `task-notes.md`.
- A crash while
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  saves its plan no longer leaves a swarm that cannot be continued, and
  a `swarm.rds` that cannot be read is named in the error.
- The cost of a swarm includes its interrupted attempts when a crash cut
  off a line of their record, and is unknown rather than too low when
  the record cannot be read.
- An agent in a team no longer loses the end of its last message when
  its input is shortened, and the note on a shortened task states its
  real length.
- An empty JSON array reaches a function offered with
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  as an empty vector of its item type, not as a list.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  offers an argument whose default is `T` or `F` as a boolean.
- A list returned by an
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  function is read by its whole names, so `list(text_width = , n = )`
  goes back to the model as it prints.
- The default version of an
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  is the same in every locale when its code holds text that is not
  ASCII, so its runs can be resumed in another one, and it changes when
  only a digit past the 15th of a number does. The version of such tools
  changes once.
- The edit tool refuses an `old_text` that occurs at overlapping places
  in a file.
- Tidying after a test run removes every empty folder the run made,
  nested ones too and also when it left no file in them, and leaves
  folders that were there before.
- The search tool numbers lines as the view tool does in a file that
  holds a lone carriage return.
- Command output just under 64 KB is no longer reported as cut, and
  keeps its first line in the bash tool and in
  [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md);
  a command result says in `stdout_cut` and `stderr_cut` whether it was
  cut.
- With `tools.view_unchanged`, repeating a view that failed gives the
  error again and not a note that the file has not changed.
- The person’s global git attributes no longer change a patch from
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  or the diff of a sandbox. A passed run’s patch still fits a checkout
  whose line ends come from those attributes or the machine’s own.
- A link inside a folder of `knowledge.sources` that leads outside that
  folder is no longer followed: the files behind it are left out, and
  the knowledge tools name the link.
- [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
  denies a tool call that gives an argument more than once, by the new
  rule `repeated_argument`, and the agent’s tools and
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  answer such a call with an error.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
  [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  and
  [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  refuse an argument, configuration or field given twice.
- [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)
  no longer refuses a list because a given name is the same as the id of
  an unnamed command.
- [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)
  refuses commands that name `.Renviron`, `.npmrc`, `.pypirc`,
  `.pgpass`, `.docker`, `.config/gh` and other credential files, also on
  a list made before.
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  takes a path that starts with two backslashes as a Windows network
  path and not as one relative to the run file.
- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  accepts text marked as Latin-1 and keeps it as UTF-8.
- A run whose tests passed but that `safety.ignored_files = "fail"`
  failed has the new failure kind “ignored_files” instead of
  “tests_failed”.
- A resumed run whose cap was already used up has the same
  `failure_kind` and `cap_hit` as any other run that cap stopped, such
  as `cap:max_calls`.
- The printed
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  result counts runs with no readable result in its status line, as “no
  result”.
- The `repeat_views` count of
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  treats `R/a.R` and `./R/a.R` as one file and no longer starts again
  after an edit that failed or a command a rule refused. It leaves out a
  view whose own request is not on the trace, and one with an edit or
  create in between whose request is not there.
- [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  no longer reports two tool calls as repeats, or as failing twice with
  the same arguments, when the requests that made them are not on the
  trace.
- [`ag_notes_add()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
  [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  and the check of a designed flow refuse more characters that do not
  show, such as the combining grapheme joiner and the Hangul fillers.
- [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
  accepts a `max_agents`, and
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  a `pairing_tasks`, above 2147483647.
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  names the limit of a reply that was cut when `max_output` is that
  large, where it said “NA tokens”.
- `run-tests.sh` writes the log of its install step to a new file of its
  own in `TMPDIR` (or `/tmp`), removes it after a successful install,
  and keeps it and names it when the install fails.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  goes on from the latest state of a run whose checkpoint could not be
  written or replaced, as when another program holds the file open. The
  save is tried again, the run then ends as an error, and the state
  stays in the run folder as `.checkpoint.rds`. This holds for a first
  checkpoint and for a run killed just before the save ended. The caps
  count everything the run used; a later resume counted too little.
- A run that fails before its first step, while its sandbox,
  instructions or baseline are made ready, leaves a `report.html`.
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  and
  [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  refuse such a run with class `ag_not_resumable` and say that a new run
  is needed.
- An agent that starts from a patch and finishes without adding to it is
  asked once more, as one that starts from the commit is. When a cap
  leaves no room for that request, the work goes on to its tests and the
  run does not end as out of budget.
- [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  leaves no folder behind when making the sandbox fails or is
  interrupted, and
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  removes its workspace after an error or an interrupt.
- [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  works from a commit that has no files, and a repository with a very
  long path no longer makes every sandbox warn about pax extended
  headers.
- The container sandbox starts a command after any number of files
  changed. With well over a thousand the command could not start.
- The command rules of
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  judge what `sed`, `git`, `sort`, `rg` and `make` are told to run: the
  `e` command of `sed`, a git alias that starts with `!`,
  `git bisect run`, `git rebase -x`, `git difftool -x`,
  `sort --compress-program`, `rg --pre` and `make SHELL=`, also behind
  short options that stand together, as in `git rebase -ix`. A `sed`
  command that runs the text it has made is denied in an automated run.
  A usual shell given to `make`, with its options, is allowed. The rule
  on protected files does not read these commands.
- The policy judges the command behind `xvfb-run`, `strace`, `ltrace`,
  `fakeroot`, `setarch`, `unshare`, `numactl`, `prlimit`, `systemd-run`,
  `pkexec`, `runuser` and `su -c`.
- The rule on protected files denies a `find` that deletes or changes
  such a file it looks for by name, path or regular expression, as in
  `find . -name DESCRIPTION -delete`, and a `git checkout` or
  `git restore` of another commit over a folder that holds one. A `find`
  that leaves the protected files out, or only copies them elsewhere, is
  allowed.
- The rule on protected files sees the destination of `cp`, `ln`,
  `install`, `rsync` and `scp` when an option with a value stands behind
  it, and every form of `sed -i`, `perl -i` and `ruby -i`. It no longer
  denies `touch -r`, `chmod --reference` or `chown --reference` for a
  protected file that is only read.
- `ag_policy(protected = )` matches a path given with a leading `./`, a
  doubled slash or backslashes, and refuses `./` alone.
- The network rule covers `git submodule add` and `update`,
  `git ls-remote`, `docker pull`, `go install` of a version, the
  fetching commands of the common package managers, such as `npm ci`,
  `yarn add`, `uv sync` and `apt-get update`, also through `python -m`,
  and runners that download, such as `npx` and `uvx`.
- The irreversible rule reads braces, so `rm -rf` on `/{etc,usr}` is
  denied. It judges `find -exec rm`, and `find` piped to `xargs rm`, by
  the folder the search starts from, as it does `find -delete`.
- The questions and assumptions of a run’s result include the items
  after a wrapped line or a blank line in the model’s list. A list that
  says there are none is read as empty when that item wraps, and a
  numbered heading after the list is not taken for a question.
- `ag_notes(max_notes = )` applies a lower limit at once: the oldest
  notes the rule accepted are deleted, and a message says when a
  person’s notes are above it.
  [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  reports a note that `max_notes` took off again as removed, not as
  accepted.
- A damaged `settings.json` in a notes folder, or `.notes.json` in a
  folder given to runs, gives an error that names the file.
- Two notes that differ only in letter case are two notes. New notes get
  other ids than earlier versions gave, and notes kept or removed under
  the old ids are still known.
- `ag_report(mask = FALSE)` no longer stops when the patch holds bytes
  that are not UTF-8.
- [`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
  and the evidence given to an editor of the harness no longer take a
  reviewer’s request for the agent’s, which lost the last test result. A
  brief cuts a very long first or last line of a test result instead of
  dropping it, and restated constraints of several lines are read back
  whole.
- [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  says which limit held a review back, instead of always naming the
  spending cap. With `apply = "state"` it takes the `unstated_names` tag
  off a task once its names are stated in the prompt.
- A run puts back any number of protected files a command changed. A few
  thousand of them ended the run in an error and left them changed. The
  message to the model names the first 50.
- The `protected_write` rule of
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  also reads the commands that git, sed, make, sort and rg are told to
  run, such as `git bisect run rm tests/a.R`. The help says which forms
  the shell rules do not read.
- A command too long for the system to start is reported as an error
  that says so, by
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  and by the bash tool. It read as exit code 127 with no reason.
- [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
  skips a folder whose result.json is not of a run, where it stopped
  with an error.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  records in run.json the approval list it was given.
- Amounts of money, and the values of a configuration in its print,
  [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md),
  refusals and reports, are shown in plain digits, such as 0.00004 and
  100000 and not 4e-05 and 1e+05.
- Printing some rows of an
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  says that the cost is of the whole swarm.
- A Markdown heading underlined with `=` or `-` in an instruction file
  is read as a heading.
- [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  reports the requests and tool calls of
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  runs in worker processes when their batch returns.
- [`print()`](https://rdrr.io/r/base/print.html) of
  [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
  says that the tests failed, not `repair_rounds`, and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  no longer counts a merge as a run.
- A module card prints that its changes are against the defaults, the
  start-up message names only what the missing packages are for, and
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  says where the context strategy `"summary"` works.
- In the example of
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
  the agent that corrects a sentence is given it.
