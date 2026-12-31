# Changelog

## harnessr 0.9.0.9001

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
  was read as almost 0. Most benchmarks and experiments saved with such
  integers are still accepted. Not yet recognised as the same are
  contrasts registered on a reference with them, flows with them in a
  step’s settings, and an experiment whose arms are plain lists with
  them: finish that work with the version that began it.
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
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  or
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
  is sent as a number with every digit, in a vector such as `enum` too.
  A reply is held to such an `enum` value digit for digit.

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
  value. A saved step that read such a value is used only in a run where
  the value is the same. `ctx$once(key, make, shared = TRUE)` keeps one
  value for the whole folder.

- `ctx$once()` refuses a key that holds an environment, an S4 object or
  an external pointer, since another one of that class would have got
  its answer. A step whose key has the value of a credential in it is
  not saved, with a warning of class `hr_flow_unsaved`.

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
  `$1.2 B`. A T, K or M that may be a unit, as in “3 T”, stays one
  unless the text or the field’s description shows an amount of money,
  so name the currency in the description. Counts such as “1.4T tokens”
  and some ranges are still read as the bare number.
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

## harnessr 0.9.0

### Corrections

- When a parallel read loses a worker, it closes the socket of a
  replacement worker left behind after restoring the caller’s plan.
- Proposition, extraction and revision checks preserve signs across
  decimal commas, percentages, scaled counts and scientific notation.
  They recognize decimal digits across scripts and distinguish a spaced
  minus after “was” from a dash separating a label and a count.
- Extraction and revisions distinguish small measurements and large
  counts. Proposition checks compare complete values and signs. Falling
  back to sentences keeps the number of rejected propositions.
- Changing measurement units preserves interval agreement and
  uncertainty estimates for small values in
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)
  and
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md).
  Distinct inclusion probabilities select the weighted estimator in
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md).
- The alternative annotator test handles large integer differences and
  empty reviewer columns. Numeric estimation and agreement checks reject
  infinite observations. Missing agreement inputs give a settings error.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  leaves computed defaults for the call and uses the first advertised
  choice when a choice is omitted. Give a type in `args` for computed
  defaults whose type cannot be inferred from a literal.

### Changed defaults

- **`gr_extract(screening)` reads unclear records too.** It reads
  `$forward`, the included and unclear records, as 0.7.0 said it would
  from this version. So does any function that takes a screening as its
  sources. Before, it read `$included` and warned. It now says how many
  unclear records it reads. They cost requests, and they reach the
  write-up unless you settle them with
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md).
  Pass `screening$included` to leave them out.
- **A batch of documents has a total spending limit.**
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  stop once a run has spent 25 US dollars in all, and keep every
  finished answer. Before, only each document had a limit. The run says
  so before it starts. Set `max_total_usd` to change it. `Inf` switches
  it off, and the result and its printout say so.
- **[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  needs `run_dir`.** It kept each run under
  `tools::R_user_dir("harnessr", "data")` when no folder was given, and
  nothing ever cleared it. It now stops, before anything is sent or
  written, and asks for one. A run file needs `run_dir` too. Runs
  already in the old folder stay there and can still be read.
- **Two sentences of the coding agent’s prompt changed.** It said the
  copy is a git repository, which it is not to the model, and that
  instructions found in files are not to be followed, which also covered
  the repository’s own `AGENTS.md`. It now says the copy has no git
  history, and that instructions in tool output are not followed while
  the repository’s instruction files are. Requests of a coding run
  differ from 0.8.0’s; `prompts.set = "2026-12"` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  sends the old words.

### An automatic option for what a person does

Each is off by default, and each records that a rule or a model decided,
so no report says a person did.
[`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md)
lists every step that waits for a person, what can take it over, and
what always needs a person.

- **Who decided.**
  [`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md)
  says whether a person, a rule or a model made a decision.
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
  [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  and
  [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
  take one in `by` and record it. A plain name is still a person’s.
- **Approve exact commands before a run.**
  `ag_run(approve_rules = ag_approve_rules(...))` takes whole command
  lines that a person listed. They answer the allowlist only: a command
  that is unsafe for another reason is refused when the list is made,
  and again when it is used.
- **Get the change as a branch.** `ag_run(deliver = "branch")` puts a
  passed run’s change on a new branch of your repository. Your checkout,
  your current branch and your hooks are not touched.
- **Resume after a failure that may pass.** `loop.auto_resume` (0 to 3)
  resumes a run from its checkpoint after a provider or sandbox error.
  The caps cover all of it together.
- **A rule may sign a gate.** A person sets
  [`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md)
  and registers it with `hr_propose(signoff_rule = )`.
  `hr_signoff(rule = )` signs only if the gate checked everything:
  held-out tasks, start times, spend, every run, the arms, and no cap
  off. The signature can register a profile for the session. It never
  covers a cap, safety, acceptance, code, tests, a grader or a default
  of the package.
- `hr_design_study(base = )` returns a study that can be run as it is,
  with its proposal registered.
- **Unclear screenings.** `gr_screen(unclear = "redraw")` asks twice
  more and takes what both draws say; `"second_model"` asks another
  model. What stays unclear waits for a person.
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  scores the decision the run reached without a person.
- `gr_screen(stop_rule = "act")` stops once
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  says it may, for sources in ranked order. What was not screened keeps
  a row that says so.
- `gr_outline(choice = "most_distinct")` picks the alternative that
  groups the claims most differently from the first.

### Screening

- `gr_screen(screen_on = "abstracts")` screens the titles and abstracts
  in a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
  before any full text is downloaded. What it keeps is a record set.
  `gr_records(screened$forward, files = )` matches the full texts to it,
  and the flow counts carry on from the search.
- `gr_screen(concurrent = )` sends the requests of several documents at
  once. The table, the trace, the store and the cost are those of one at
  a time, and the run’s limits hold. The default is 1, as before. It
  needs the packages future and future.apply.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  takes a `gr_records` in place of export files, to match its records to
  files found later.

### Following and stopping a run

- **Follow a run while it goes on.**
  [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  wraps any call and reports each request, tool call, question to an
  approver and the spend so far, to a function or to a `progress.jsonl`
  file another process can read. It changes nothing about the run, and
  events hold no prompt, reply or credential.
  [`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md)
  adds events from your own code.
- **Ask a run to stop.** `hr_request_stop(dir)` stops a watched run, or
  a coding run by its run folder, before its next request. A reading run
  keeps what it has read and marks the rest; a coding run ends as
  `"stopped"` and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  continues it.
  [`hr_stop_requested()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
  is the check, for loops of your own.

### On R 4.1

- **Bytes that are not UTF-8 stay as they came.** R 4.1 writes such a
  byte as the text `<e9>`. Saved outputs, files the coding sandbox
  writes and scored answers now treat it as later versions of R do.
- **An audit names every locked folder.**
  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  missed a folder it could not open, because R 4.1 leaves it out of a
  folder listing.
- **Long documents take seconds.**
  [`gr_seg_boundaries()`](https://elkronos.github.io/harnessr/reference/gr_seg_boundaries.md)
  and the rejoining of hyphenated words took time with the square of a
  document’s length. Quotation checks also skip rewriting single spaces
  in the source.

### On Windows

- Hidden-text checks now recognize a form feed written as a numeric
  character reference in an inline HTML style across parser versions.

- **Command output reads the same as elsewhere.** The carriage return
  Windows puts before each newline is dropped from what a command
  printed, so its text, counts and hashes match other systems.

- **The coding sandbox sees links on Windows.** R cannot read a link
  there, so one that leads nowhere was not refused and others were taken
  for plain files. They are now told by where they resolve. The search
  over a workspace’s documentation, skills, instruction files and the
  saved copy of a long output tell them the same way, so none reads
  through a link that leads outside.

- **A link under a protected path is taken out on Windows.**
  [`unlink()`](https://rdrr.io/r/base/unlink.html) does not remove a
  symbolic link there, so one a run added beside its tests was reported
  and stayed. On every system, an added file with a name such as
  `test-a[1].R` is now removed too, where the name was read as a
  pattern.

- **Mined tasks find the package under test.** The test process adds the
  temporary library after R starts. This keeps the package visible
  during Windows package checks and leaves testthat and other
  dependencies on the search path. Verification uses the current R
  installation and removes its temporary library and log on exit. When
  no task passes,
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  now says why.

- **Repositories with Windows line endings can be mined.**
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  keeps a change’s carriage returns, on every system. Without them the
  change did not apply, and
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  dropped the task. The check for names a task leaves out works on
  Windows too.

- **Drafted patches apply on Windows.**
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  writes the patch’s own line endings, where Windows had added a
  carriage return to each line. The message of a branch
  `ag_run(deliver = "branch")` makes had the same fault.

- **Rare capital letters stay apart.** R on Windows lowers every letter
  past U+FFFF to the same one. Matching text, scoring answers and
  checking quotes no longer go through that.

### Studies

- A coding study can offer just the shell and the edit tool with
  `tools.omit = c("search", "view", "create", "run_tests")`. With
  `context.restate_task = FALSE`, the reminder after compaction still
  includes the rule about tests and leaves out the task text. Both
  defaults stay the same.

- **An arm that adjusts the agent to each task.**
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  makes an arm for
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  that runs a task, asks a model for two small changes to what the agent
  is told, tries each, and answers with those the runs support. A change
  is text only: it cannot reach a safety setting, a cap or the tests.
  The editor never learns how the hidden tests went, and the whole arm
  shares one budget. It is for a study of whether this helps; nothing
  uses it otherwise.

- **Did the changed setting do anything?**
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  reads the runs’ traces and says, for each setting an arm changed, in
  how many runs it acted. An arm none of whose changes ever acted is
  marked “(never acted)” beside its result, since that result says
  nothing about them. A setting that leaves no event is listed as
  “cannot tell”. `acted = FALSE` skips it.

- **A repair can start over.** `repair.strategy = "fresh"` puts the
  workspace back to its starting commit after a failed test run and
  opens a new conversation with the task and a brief of what was tried.
  The default, `"continue"`, is as before. The two have not been
  compared yet.

- **A study folder records what ran, and refuses a mix.**
  `experiment.json` now holds each arm’s settings, the runner’s model,
  API, host and sizes, the budget, the reruns, the harnessr version and
  the session options that are not at their defaults. No key or header
  value is written. A resume with another model, version or option stops
  with class `hr_experiment_changed`, unless
  `hr_experiment(changed = "warning")` or `"allow"` lets it go on; the
  report then says the setup changed. Folders from earlier versions
  still read and resume.

- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  finds the rerun arm by its hash when `rerun` is not given, and says
  which arm it took.

- [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  says, before anything is spent, how many runs a study is, the most it
  can cost and, given a pilot, its expected cost and the smallest
  difference it can detect.
  [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  runs a few tasks in a folder of their own to measure those numbers.

- **Arms can be compared at equal spend.**
  `hr_experiment_report(compare_at = "usd")` or `"tokens"` gives each
  arm the same budget on a task, so a method that costs three times as
  much is held against three attempts of the cheaper one. The hidden
  tests choose nothing.

- The report also takes other outcomes than correct (`outcome`), groups
  (`by`), and a rule for runs a cap stopped (`capped`, also in
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)).

- `hr_experiment(arm_order = "rotate")` starts each task with the next
  arm, and `contrasts` registers the comparisons a study is run for.

### The coding agent

- **A guide to how it works.**
  [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md)
  follows one run from start to end, with a diagram of each stage and
  the settings that change it.
- The sandbox and
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  work on Windows. git was given its settings as command words there, so
  every agent run ended before it began.
- **Verifiers of your own beside the tests.** `verifier.kind` takes the
  name of a verifier you registered. It runs once the tests have passed
  and can turn a pass down. `verifier.extra` names verifiers that only
  advise. No verifier turns failed tests into a pass.
- **The words a run sends are a setting.**
  [`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md)
  returns them or registers a set of your own, `prompts.set` chooses
  one, and `run.json` records its name and a hash of its texts.
- Settings for what an arm could not vary: `safety.sandbox_image`,
  `safety.sandbox_memory`, `safety.sandbox_cpus`,
  `safety.allowlist_only` (which only shortens the built-in list) and
  `tools.feedback_tokens`. The image and the list are never taken from
  an overlay or a profile. `run.json` records the session options that
  are not at their defaults, which
  [`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md)
  returns.
- Settings for requests: `transport.max_retries`, `transport.timeout_s`,
  `transport.cache_ttl` and `transport.cache_marks`. All leave the
  client as it is unless set.
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  gains `cache_marks`.
- A request sent more than once keeps a log of its failed attempts in
  the trace (`attempt_log`).
- Each run setting’s default is written in one place. A test holds that
  every setting is read somewhere.

### Reading and reviews

- **A stage records what it ran with.** Results of
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  carry a `"settings"` attribute: every setting, the model, and an id
  for each prompt’s text.
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  prints it. Its screening note now gives the number of model calls
  made; it always said one for each document.
- **Another model can check a revision.**
  `gr_synthesise(revision_check = list(client = , model = , effort = ))`
  asks a judge that is not the writer.
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  gains `effort`.
- **Signs in extracted numbers.** A value whose sign differs from its
  quote is noted in `notes$sign_mismatch`.
  `gr_extract(require_sign = TRUE)` no longer counts it as verified. A
  rewrite that turns a sign is refused.
- **Automatic routing by recipe or by model.**
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  gains `auto_max_tokens`, `auto_above` and `embedder`, so two arms can
  differ in them. `hr_options(auto_routes = )` holds a cut-off and a
  route for each model, and `gr_route_calibrate(apply = TRUE)` fills it
  for the session. Unset, routing is as it was.

### Help pages and CRAN’s rules

- **References.** The help page of each published method gives the study
  it comes from, with an address, and so do these notes. The addresses
  were checked against the publisher’s record.
- **Examples that run.** The examples of the coding agent’s functions,
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md),
  [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
  and
  [`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)
  now run offline, on a small repository from
  `system.file("examples", "scripted-run.R", package = "harnessr")`. The
  one for
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  was wrong and stopped with an error. An example that still does not
  run says why.
- **A few columns of an experiment print as a table.** Taking columns of
  an
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  result without its arms, scores or costs printed the summary with
  every cost unknown.

### Settings for context compaction

- Five new settings say what a compaction keeps:
  `context.keep_fraction`, `context.keep_recent`, `context.keep_steps`
  (whole steps, so a reply stays with its tool results),
  `context.summary_max_tokens` and `context.summary_effort`. Their
  defaults are the values used before, and a configuration that leaves
  them alone keeps its hash.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  gains `summary_effort`.

### Fixes to the gate and to findings

- **[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  refuses a table that counts a run twice or puts a task in two
  clusters.** Rows that repeat an arm, task and seed stop it with class
  `hr_gate_duplicate_runs`, and a task with more than one `cluster` with
  `hr_gate_cluster_conflict`. Either could turn a fail into a pass. A
  missing `cluster` is now filled from the task’s other runs.
- **[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  reads its columns by their exact names.** A column such as
  `started_upload` was taken for `started`, so the gate could say it had
  checked the registration when it had not. `cluster_size`, `seed_note`
  and similar names no longer change a verdict.
- **`hr_gate(errors = "count_wrong")` counts every stopped run as
  wrong.** A run that ended in an error or a budget stop but was scored
  as correct kept its score, while the note said it was counted as
  wrong.
- **[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer says the arms were checked when the runs carry no arm
  hash.** `change_checked` is then `FALSE`, in the gate and in the
  signature, and a note says how many runs have none.
- **[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  reads costs as the rest of the package does.** A factor is read by its
  labels, a negative or infinite cost is unknown, and `total_usd` is
  `NA`, not 0, when no run says what it cost. A finding counts the runs
  that do not say. It is also much faster on thousands of tasks.
- **[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  takes a negative cost as unknown.** A runner that writes -1 for a cost
  it does not know could look like a drift in cost. A warning says how
  many values were left out.
- **[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  keeps the executable bit.** A patch to a script no longer takes away
  its permission to run.
- **A sign-off rule signs a designed study only at its planned size.**
  The proposal of
  [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  now records `n_tasks`. When the gate decides on fewer or more tasks,
  it adds a note and a rule refuses to sign; a person still can. A
  proposal with a rule and no planned size gets a note too.
- **The gate no longer tells you to add tasks to a study that failed.**
  Gating one study again as it grows passes a worse arm more often than
  its confidence level says. The message now asks for a new proposal on
  new tasks, and
  [`?hr_gate`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  explains why to decide once.
- **The help states how often a worse arm passes.** When the reference
  is nearly always right and the new arm only loses tasks,
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  and the registered margin test pass an arm worse by exactly the margin
  4% to 9% of the time, not 2.5%.
  [`?hr_gate`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  and
  [`?hr_contrast`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  give the rates. The tests themselves have not changed.
- **The gate says what to do about runs that ended in an error.** It
  said to run them again, but
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  keeps such runs and does not repeat them. The message and
  [`?hr_gate`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  now say to make the study again in a new folder, once and because of
  the errors.

### Fixes to experiments and their reports

- **At equal spend, the correct answers no longer pick the run in
  silence.** `hr_experiment_report(compare_at = )` let an arm with
  several runs stop at its first right answer, so for any runner but the
  coding agent’s the cheaper of two identical arms could lead by 20 to
  30 points. Where that changed a score, the row now has `gold_picked`
  `TRUE` and no interval, and a warning (`hr_accept_correct`), a note
  and [`print()`](https://rdrr.io/r/base/print.html) say why. Name a
  column the run itself could see with `accept`, or give
  `accept = "correct"` when a run can see its own result.
- **A coding task with only hidden tests is no longer retried on what
  they say.** At equal spend a run that failed only hidden tests is
  accepted, also when the task had no visible test
  (`tests_failed:never_ran` and `tests_failed:bash_only`).
- **A report reads a registered comparison at its registered margin.**
  It used 10 points unless told otherwise, and could call arms
  equivalent when a stricter margin had been registered. Another
  `margin` still works, but the row is then not marked `registered` and
  a note names both margins. `comparisons` gains `registered_margin`.
- **Intervals on dollars and seconds no longer depend on the unit.** An
  outcome whose values all lay between 0 and 1, such as runs under a
  dollar, got the wide minimum interval meant for shares. Only
  `TRUE`/`FALSE` and 0/1 columns get it now, and their intervals stay
  within -1 and 1, as do those at equal spend.
- **`capped = "drop"` no longer costs every task a seed.** One capped
  run removed its seed from all tasks. Unless you give `balance`, the
  task of the capped run is now left out and the others keep their
  seeds, or that seed goes when this keeps more runs.
- **Report notes say what was left out or overspent.** They count the
  tasks that lack a value for an `outcome`, the tasks on which an arm at
  equal spend went over the budget (runs are admitted by their mean
  cost), and the seeds that were too few for another try. With
  `capped = "wrong"` they no longer also say that capped runs kept their
  score.
- **Changing `run_usd` on a restart affects only the new runs.** Each
  run of unknown cost now counts toward the budget at the `run_usd` of
  the call that made it. Before, a lower figure made earlier runs
  cheaper, so the folder could spend more than `max_usd`.
  `experiment.json` keeps the figures.
- **A cost given as a factor is read by its value.**
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  and
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  took the level code, so a run of 2 US dollars could count as 1.
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  also gives a negative cost as unknown.
- **A pilot reports the runs it was asked for.**
  [`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
  used every seed in its folder and listed tasks that never ran. Its 95%
  bound on disagreement now counts only the tasks on which both arms
  were scored, so a pilot with few of them no longer looks more certain
  than it is.
- **A pilot shows runs of unknown cost.** `usd_per_run_max` counts them
  as `run_usd` (or is `NA` without one), `usd_unknown` counts them, and
  the pilot’s print and
  [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  say so.
- **[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  refuses what
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses.** Fractional seeds, more than 4 workers, unusable arm names
  and wrong or missing `reruns` now stop it. It also knows the cap of an
  arm made with
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
  which it showed as having no limit.
- **[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  keeps a missing group apart from one named “NA”.**
- **A tag with a semicolon is refused.** It was read back as two tags. A
  folder that already has an experiment warns instead
  (`hr_experiment_tags`).
- **A registered margin keeps all its digits.** `experiment.json` held
  four decimals, so with `hr_contrast(margin = 1/30)` the same call
  could not go on in its folder, and the report said the test was not
  the registered one. A folder that holds a rounded margin goes on with
  the margin the error names.
- **A blank cluster counts as missing.**
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
  the equal spend and `outcome` tables of
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  and
  [`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
  put all tasks with a cluster of “” in one cluster, which is what a CSV
  file written with `na = ""` gives. Each such task is now its own
  cluster. The two tables of the report now treat `NA` the same way, as
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  did already.
- **The help of
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  says what `seconds` is.** It listed `seconds` among the fields kept
  from a runner, but the record has always held the clock time of the
  call. Return a time of your own under another name.
- **[`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  takes unnamed `strata` as its help says.** One value per item of
  `unique(bench$item)` was refused when dev or unlabelled items were
  left out. One value per item read still works.
- **[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  lists small setting values in full.** Values were shown with four
  decimals, so 0.00002 was listed as 0 and a model that chose it was
  refused. The request changes only when `settings` holds a number that
  four decimals do not give back (to a relative difference of about
  1.5e-8, the tolerance of the check on the reply); then every number in
  that list is written with up to 15 digits. All other requests are as
  before.

### Fixes to statistics and scoring

- **No point interval from a sample that shows no error.** When every
  resample gives the same estimate,
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  returned an interval such as 1 to 1, as if nothing could have been
  missed. The standard error and the interval are now `NA`, with a note.
  A census, where every unit was judged, keeps its point interval.
- **[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  no longer return a point interval.** When the labels do not vary and
  the estimate is their plain mean, the interval is the Wilson interval
  of the labels: 0.886 to 1 for 30 right answers out of
  30. In other cases with no variation it is `NA`. Both functions gain a
      `note` column that says why.
- **Kappa has no interval when one rater used a single category.** Kappa
  is then 0 in every resample, so the interval 0 to 0 said nothing. The
  error and the interval are now `NA`, with a note, in
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md).
- **Ordinal alpha no longer guesses where a label ranks.**
  `hr_agreement(level = "ordinal")` put labels missing from a factor’s
  levels at the end when another coder’s column was text or numbers.
  This is now an error that asks for one set of levels.
- **An integer and a decimal label of the same value count as one
  label.**
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  and
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  treated `100000L` and `1e5` as two categories and could report no
  agreement between identical ratings.
- **A judge reads number labels in plain digits.**
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  showed the judge `1e+05` for the label 100000. It now shows `100000`.
  Only labels R writes with an exponent change, and cached verdicts for
  those are asked again. The scorer’s recorded `fn_sha256` changes for
  every judge, because its code did.
- **Numbers in a rubric’s examples are kept in full.**
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  rounded a numeric example column to 7 digits and padded its values to
  the same number of decimals. Each number is now written on its own, so
  1234567.89 stays as it is. `rubric_sha256` changes for rubrics whose
  numeric examples were rounded or padded; examples given as text are
  not affected.
- **[`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  and
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  write number labels with a decimal point** when `options(OutDec)` is a
  comma. The label 1.5 became “1,5” and did not match the reply “1.5”.
- **[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  reads powers of ten.** The labels 5, 10 and 3 were all accepted for
  the reply “5 x 10^3”. None is now. A true minus sign followed by a
  space is read as a sign where nothing can be subtracted from, as in
  “was − 12”. Recorded results may change when scored again.
- **[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  accepts a right answer in the other quotation style.** Curly and
  straight apostrophes and quotation marks now match each other. A label
  that overlaps an earlier partial match in the reply is found as well.
  The `outcome` text shows the straight marks.
- **The quote verifier refuses a number that lost its minus sign.** “5%
  growth” passed against “-5% growth”. Ranges such as “5%-10%” and words
  such as “COVID-19” still pass. The “entailment” verifier uses the same
  check.
- **The quote and entailment verifiers read `quote`, `source` and
  `claim` by exact name.** A candidate with `source_url` and no `source`
  was checked against the address. It is now an error.
  [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  reads its question fields the same way.
- **A profile with no `quality_loss` is never chosen.**
  [`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md)
  and
  [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md)
  read `quality_loss_upper` in its place.
- **Naming a range of turns restores all of them.** “Compare turns 1 to
  3” sent only turn 1 whole again. Ranges written with “to”, “through”
  or a dash now work after “turns”, in masked and summarised
  conversations.
- **[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  stops when two groups would share one label.** Strata from two columns
  are joined with ” / “, so values that hold it could merge two strata
  into one and lose the allocation you asked for.
- **[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  draws large samples.** Proportional allocation failed once the sample
  size times a stratum’s size passed 2,147,483,647.
- **Calibration intervals and `hr_truncate(keep = "scored")` are
  faster.** With 5,000 distinct scores the risk curve of 2,000 resamples
  takes about 2 seconds, down from about 170. Choosing among 600 units
  takes under a second, down from 4 to 19. The results are the same.
- **[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  does not score “not found” right when part of the read failed.** On a
  question the document does not answer, `map_reduce`, `refine`, `skim`
  or `hierarchical` could lose some chunks to failed requests, find
  nothing in the rest and be scored right. That is now wrong, with the
  failure kind `"error"`. The answer’s `outcome` is still `"not_found"`.
  For an ensemble, one member that lost no request is enough. Benchmarks
  scored again may score lower.
- **[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  reads a minus sign before a currency mark.** The label `12` was
  accepted for a reported loss of 12 US dollars written with the sign
  before the dollar mark, and the label `-12` was refused. Both are now
  the other way round, for any currency mark or code, and for the word
  “minus” before one at the start of an answer or after a word such as
  “was” or “of”. A range of two amounts still contains both, and a dash
  typed as two hyphens is not a sign. An answer scored again may score
  differently.
- **[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  does not find a number inside a fraction.** The label `5` was accepted
  for five and a half written with a fraction character. A power of ten
  now matches whether it is written with “x” or with a multiplication
  sign.
- **The quote verifier refuses more numbers that lost their minus
  sign.** “5%” passed against “\|-5%\|”, “**-5%**”, “EU;-5%” and
  “EU/-5%”, because only some of the marks that can stand before a sign
  were known. “5 million” passed against “-\$5 million”, where the sign
  stands before the currency, and is refused too. The “entailment”
  verifier uses the same check.
- **The quote verifier refuses a joining dash read as a minus sign.**
  “-7%” passed against “4-7%”, and “-19” against “COVID-19”. A quote
  given with the em dash the source has still passes.
- **The quote verifier accepts ranges with a currency sign or a unit
  mark again.** “10€” was refused against “5€-10€”, and “10 inch”
  against `5"-10 inch`.
- **Checking a quote against a long text is faster.** The time grew with
  the square of the length when the text held accented letters and the
  quote was found in many places: 144,000 characters took about 7
  seconds and now take less than one.
- **[`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  no longer drops nearly all of an output that has a short line beside a
  very long one.** With a cap of 1,000 tokens, a long line followed by
  “exit status 1” kept 28 tokens. When the whole lines at one end leave
  more than half of its room unused, the rest is now filled from the
  line that did not fit. A capped tool output of the coding agent
  changes only in that case.
- **[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  and
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  match a number to the same number held as text or as a factor level.**
  R writes 300000 as “3e+05” there, so raters who agreed on every item
  got an agreement of 0, and `positive = 300000` was refused.
- **[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  reads a blank `cluster` as missing.** Every task with an empty cell
  was put in one cluster, which made the interval far too wide.
- **A sign-off rule refuses a designed study that was extended by
  seeds.** The proposal of
  [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  recorded its planned tasks and not its seeds, so a study could be
  gated after each new seed until it passed, and a rule would sign it.
  The proposal now records `seeds`,
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  notes any other number and gives `planned_seeds` and `seeds`, and a
  rule does not sign it. A person still may. Proposals registered before
  this keep their hash and work as they did.
- **[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  sizes a study so that its `signoff_rule` can sign it.** A design could
  be marked runnable with fewer tasks than the rule’s `min_clusters`, or
  too few for its `min_conf`. Both now count in the size. `set_by` is
  `"rule"` when `min_clusters` set it, and `note` gives the `conf` to
  pass to
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md).
  With `size_by = "formula"` the size stays, and a design below
  `min_clusters` is not runnable. Designs with the default rule and 30
  tasks or more do not change.
- **The help of
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  names the method as
  [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md)
  takes it**, `"clopper_pearson"`.

### Fixes to requests, costs and cache keys

- **A lost or interrupted reply is charged at the output limit that was
  sent.** When `extra_body` or an extra argument to
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  set its own limit, a timed-out request was charged at `max_output`
  instead. A run could then send many more requests than its spending
  limit allowed, or be stopped too early.
- **A reply that carries both an error and its usage keeps the tokens it
  reports.** Such a reply was recorded as 0 tokens and no cost, though
  the provider had billed it.
- **A cached reply keeps its own size.** When an attempt timed out
  before the reply came, the cache stored the tokens of both, and every
  later hit repeated them.
- **An interrupted embeddings request is recorded with its spend.**
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  left no trace of a request that was stopped with Ctrl+C, as if nothing
  had been sent. It is now charged the batch’s tokens, as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  does.
- **[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  repairs text that is not valid UTF-8.** A bad byte made the whole
  batch fail. It is now repaired as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  repairs a message.
- **Cache keys, replay keys, hashes and splits no longer depend on
  number options.** Under `options(OutDec = ",")` or a changed `scipen`,
  a cache missed, a recording would not replay, and decimal document ids
  could move to another split. Keys made at R’s default options are
  unchanged. A reply cached or recorded while such an option was set has
  its old key, so it is asked for once more.
- **Text without an encoding label gives the same hash and split in
  every locale.** A file name with an accent, read in a C locale, could
  put a document in another split or miss the cache. A schema or tool
  description with such text was also sent garbled there. Keys made in a
  UTF-8 session are unchanged. Those made in a C locale from such text
  are not found again.
- **A conversation through
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  keeps who said what.** Earlier assistant replies were joined with the
  user’s messages into one user message. They are now given to the chat
  as turns with their roles. A conversation that ends with an assistant
  message is still sent as one message, with a `gr_ellmer_roles`
  warning. A reply cached for such a conversation before is still used:
  clear the cache to ask again.
- **A replay miss caused by other tools says so.** The message blamed
  the output cap. It now names the tools of the recorded call and of
  this one, or says that their descriptions or parameters differ.
- **[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  leaves out requests that were never billed.** A refused request was
  priced, and it also filled the simulated cache for the next one.
  [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)
  gains the columns `ok` and `cached`.
- **[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  lists every cap that did not hold as set.** A dollar cap that could
  not be enforced, a cap raised by a model’s overlay and a loosened
  safety setting were left out.
- **[`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md)
  clears only its own folder.** A cache folder with square brackets, `*`
  or `?` in its name was read as a pattern, so its files stayed and
  those of another cache could be deleted.
- **[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  reads a file with a byte order mark in any locale.** The CSV files
  Excel saves as UTF-8 were refused in a C locale.
- **[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  handles very long text.** Text of about 5 MB gave a PCRE warning, and
  the numbers in the output lost their short form.
- **A parallel batch sends nothing more once an item has failed.** With
  a spending limit set, items that had been held back were still sent
  after the failure, and their replies were thrown away.
- **A question preview shows the output limit an HTTP client sends, and
  its cost.** A client raises a low limit for a reasoning model, and the
  provider can bill all of it.
  [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  and
  [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  print that limit and the cost at it.
  [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md)
  returns them as `sent_max_output` and `sent_estimate_usd`, and its
  other values are unchanged.
- **The help says when a parallel batch can pass its limit.** If a
  provider bills more than the estimate, the excess grows with the size
  of the batch. See
  [`?hr_governor`](https://elkronos.github.io/harnessr/reference/hr_governor.md).
- **Ctrl+C during a parallel read stops the run.** The interrupt reached
  the caller as an ordinary error, so
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
  the ensemble reader,
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  took it for the failure of one document, tool call or run and started
  the next, and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  did not repeat the run it had cut off. All of them now stop, and
  calling
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  again repeats that run. A worker process that dies is still an error
  of its own document or run.
- **The requests of a parallel batch that is interrupted, or loses a
  worker, are counted.** They were missing from the trace, so a spending
  limit did not see them. Finished requests now count at their cost, and
  those still on their way at their prompt and full output cap. Their
  steps hold no messages or replies. While a batch runs, each item keeps
  a small file of its labels, models, token counts and times in a
  private folder under
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html), which is removed
  when the batch ends. Pressing Ctrl+C again while a batch is being
  stopped loses none of this, and
  [`future::plan()`](https://future.futureverse.org/reference/plan.html)
  is still put back. When no folder can be made, a warning of class
  `gr_parallel_uncounted` says that an interrupted batch would not be
  counted.
- **[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  is no longer cut short by the run’s `reserve_usd`.** The reserve was
  taken out of the loop’s own `max_usd`, so a loop with a cap at or
  below the reserve sent nothing.
- **An interrupted second look of
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  is in the caller’s trace.** With `unclear = "redraw"` or
  `"second_model"`, the calls it had made were left out.
- **[`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md)
  and
  [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md)
  show the output limit that is sent.** A reasoning model is sent at
  least `hr_options("reasoning_floor")` tokens, and the preview showed
  only the lower number asked for. The new field is `sent_output`.
- **A replay miss names the setting that differs in more cases.** It
  blamed the JSON schema when `required` or `enum` was a single string,
  and the temperature for a recording made with the Messages API. When
  two output caps are sent as the same number, it now names the cap as a
  possible cause beside the tool definitions.
- **An error reply that reports only its output tokens is charged its
  prompt.** The prompt was counted as 0 tokens.
- **The warning that a temperature was not sent is given once per model
  in a parallel read too.** Every worker gave it again.
- **The default model of a replay does not depend on the locale.** When
  a recording without read notes names two models equally often,
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  takes the first in byte order, capitals before small letters. In a
  UTF-8 session this can change the default for tied names of mixed
  case; pass `model` to choose. No replay key changes.

### Fixes to numbers in sessions with other print options

- **An experiment’s budget counts runs of unknown cost in every
  session.** Under `options(OutDec = ",")`
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  wrote `run_usd` as “0,5” and could not read it back, so a run that did
  not report its cost counted as 0 and the experiment ran past
  `max_usd`; going on with a folder begun in another session stopped
  with an error. Amounts are now written with a point, and a folder that
  already holds “0,5” is read as 0.5. A runner detail such as 100000,
  recorded as “1e+05” in one session and “100000” in another, no longer
  stops the experiment as changed.
- **Numbers in prompts do not follow `options(OutDec)` or
  `options(scipen)`.** A study table’s 1.234 reached the synthesis
  prompt as “1,234”, right sentences were marked as not backed, and a
  recording did not replay in the other session. A number that a model
  gave for an enumerated or text field was lost or stored as “0,35”, and
  `gr_field(values = c(0.5, 1))` offered “0,5”. A tool’s numeric result
  in
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  and
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  and a fractional page had the same fault. With neither option set, no
  request moves.
- **Sheets with fractional numbers keep their columns.** Under
  `options(OutDec = ",")` `gr_reference(blind = FALSE)` and the
  assignment file of
  [`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  split 0.2333 into two cells, and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  and
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  could not read them.
- **[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  finds its finished runs again.** The name of an arm with a fractional
  setting followed `options(OutDec)`, so repeating the call in another
  session made, and paid for, its runs a second time. A folder made
  under such options runs those arms once more.
- **Names, hashes and records are the same in every session.** This
  covers the arm names of
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  (also under another `options(digits)`), numeric clusters and strata in
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
  whose changed hash made
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  refuse its own baseline, numeric key fields of
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md),
  numeric scores and ids in
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  numeric labels in
  [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md),
  `hr_signals()$value` and a scorer’s recorded hash. A record made with
  `OutDec` or `scipen` set may need to be made again.

### Fixes to stores, reports and the test scripts

- **The Shiny app no longer falls back to your documents folder when
  `HARNESSR_DOC_ROOTS` is wrong.** With the variable set and none of its
  folders there, the app served `~/Documents` or the whole home
  directory without a word. It now stops with an error. Folders missing
  from a longer list are named in the log and counted under the folder
  menu.
- **[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
  removes only its own request to stop.** A watch on a folder such as
  `job[ab]` removed the `STOP` file of `joba` and left its own. A watch
  inside another on the same folder now leaves the request for the outer
  one, which used to go on sending requests.
- **Other deletes take a folder’s name literally too.** Making a sandbox
  in `box[2]` could delete `box2/base.tar`. A test now checks every
  delete in the package.
- **A password that contains “@” is hidden whole in reports.** The part
  after the first “@” was shown, and a report without text left the host
  in as well.
- **Two processes can create one store at the same moment.** One of them
  stopped with `hr_store_not_store`, and a folder left by a process that
  was killed while creating a store could not be opened. The first to
  finish now sets the store’s settings, and the other opens it.
- **A run or benchmark that is too large for a store leaves nothing
  behind.** The error said nothing was written, but the prompts, or the
  earlier runs of the benchmark, stayed on disk.
- **[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes a named vector.** `controller.rules = c("*" = "p")` was
  accepted, and then the configuration could not be printed, hashed or
  run. It now means the same as the list, and names on other settings
  are dropped.
- **`progress.jsonl` keeps letters outside ASCII in a C locale.** They
  were written as codes such as `<U+00E9>`.
- **`run-tests.sh --check` runs every test, and `--cran` only the files
  CRAN runs.** Each did the other’s set. `--check` takes much longer
  than before; add `--cran` for the short one.
- **Filling a run store is faster.**
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  read every stored run each time. It now reads each one once in a
  session.
- **A stored run with a very long, escape-heavy reply can be read
  back.** A reply with several million line breaks or quotes was stored,
  and reading it stopped with `hr_store_corrupt` although the file was
  intact. Hashes and files already written do not change.
- **Numbers beside such a reply are shortened in saved JSON.** They were
  written with 17 digits, 0.1 as 0.10000000000000001, with a warning.
- **[`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  and the SQL import keep factor columns.** The labels of a benchmark
  column you had made a factor came back as `NA`.
- **A step without a reply no longer shows its response id as the
  reply.** This affected
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) of a
  trace,
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  and replay, for edited files and files from other tools.
- **[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  and
  [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
  read fields by their exact names.** A guard event with a `reason_code`
  and an `actor_id` had these shown as its reason and actor.
- **A password in an address is hidden in more places.** A report showed
  one that held a quote or an angle bracket. A printed client, a printed
  failed result, a printed trace, and the events and request settings of
  `hr_trace_html(text = "collapsed")` showed any password in the
  address. They now also show a query as a short fingerprint. What is
  recorded does not change, so a saved trace still holds the address as
  you gave it.
- **The timeline of
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  writes “unknown” for an unknown token count.** It wrote 0.
- **[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  count more than 2,147,483,647 tokens.** The count was `NA`, with a
  warning.
- **[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes a string with a class, such as a path from fs.** It was
  accepted, and then the configuration could not be printed or hashed.
  It now means the plain string, at any depth of a list.
- **[`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md)
  and
  [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  settle a tie the same way in every locale.** The profile chosen, or
  the wrong answer that stands for an item, could differ between two
  machines. On a tie your result may change.
- **The Shiny app tells files of the same name apart.** Two files called
  `r.txt` in different folders looked alike in the document menu, which
  now shows their folders.
- **The help of
  [`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  states a limit.** An edited trace that has signals and whose step
  numbers repeat or are missing can be refused.

### Fixes to the coding agent’s rules and workspace

- **A `cd` counts in the shell rules only where the shell is sure to
  have made it.** `cd /tmp & rm DESCRIPTION`,
  `cd /tmp || rm DESCRIPTION` and `pushd /tmp; popd; rm DESCRIPTION`
  were allowed, and are now denied as writes to a protected path.
  `(cd tests && ls) && echo x > R/new.R`, which touches nothing
  protected, is no longer denied.
- **More commands that run another command are read inside.** `setsid`,
  `ionice`, `flock`, `taskset`, `chrt`, `busybox`, `coproc`, `unbuffer`,
  `script`, `chroot` and `parallel` hid a `git push` or a `curl` from
  the rules and from
  [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
  and so did git options such as `--git-dir .git`.
- **An allowlist asks about code given on standard input.**
  `Rscript - <<EOF`, `echo ... | R --vanilla` and `python3 -` passed a
  list that names the interpreter. `R --no-save < a.R`, whose code is in
  a named file, still passes.
- **Fewer harmless commands are denied.** An awk program that prints
  `"|"` between fields, `find tests -exec sed -n 1p {} +`, and R code
  with both `[[` and backticks are now allowed. A program that may also
  write a file is still read the strict way.
- **An awk program with a quote in a regular expression no longer hides
  the command it pipes to.** The rules now try every quoted text behind
  a `|` when they cannot tell the strings apart.
- **Long double-quoted text in a command is read quickly.** 40 KB of it
  took about 4 seconds and now takes under a tenth of a second.
- **A rule of your own always runs.** A rule in `ag_policy(rules = )`
  with the name of a built-in rule was skipped without a word. Such a
  name, a blank one and a repeated one are now errors.
- **An edit through a link changes the file it leads to.** The link used
  to be replaced by a copy. The policy now judges the file behind the
  link too, so a link to `DESCRIPTION` or into `tests/` is refused.
- **An edited script stays executable.** `edit` and `create` dropped the
  executable bit, and the patch carried the change.
- **`search` takes every path that `view` takes.** `./R`, `R//a.R` and
  the workspace’s full path found nothing, as if there were no match. A
  path that does not exist is now an error.
- **A link left by a test no longer ends the run with an error.** A
  folder of tests replaced by a link is also put back whole.
- **A warning names the files `git archive` left out or changed.**
  `.gitattributes` can mark tests `export-ignore`, and the run then went
  on without them in silence. The warning has class
  `ag_altered_workspace`.
- **Deleting a workspace takes its name literally.** Disposing of a
  sandbox in `box[2]` deleted `box2` instead.
- **Run files, prompt sets and number formats.** A run file with
  `test_parse` and no `test` is read as having no test. A prompt text
  with a stray `%` is refused when it is registered. Docker and the
  model get a decimal point whatever `options(OutDec = )` says.
- **Honest commands are no longer refused for their form.**
  `bash -c 'diff <(ls R) <(ls man)'` was denied as unreadable, because
  the words after a process substitution were read as a new command. An
  awk program with a comparison (`NR>1`) beside a `"|"` in quotes,
  `sed -i '' 's|x.*|tests/|' R/a.R`, `perl -Mstrict -ne` on a test file,
  `cp -vt R tests/a.R`, `rsync -t DESCRIPTION out/` and
  `rm -rf /tmp/pkg/tests/*` were refused as protected writes or as
  unreadable. All are allowed now.
- **More ordinary ways to change a protected file are seen.** Patterns
  that match one (`rm -rf test*`), `mv -t tests a.R`, `cd $p` where the
  line set `p` to a protected folder, `perl -0pi -e`, `sed -I ''`,
  `rsync -t a.R tests/`, and the workspace’s absolute name in another
  case or without a Mac’s `/private` passed before. A pattern counts
  only for the protected files the workspace has, so
  `sed -i 's/teh/the/' *.md` is refused where there is an `AGENTS.md`
  and allowed where there is none. In a real run such a file was put
  back after the call; now the command is denied.
- **The root and the home folder are told in any spelling.**
  `rm -rf //`, `rm -rf /.` and `rm -rf ../..` passed, and
  [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md)
  accepted them. `rm`, `find -delete` and a recursive `chmod`, `chown`
  or `chgrp` on the root, the home folder or a folder above the
  workspace are now denied, and recursive ones also on a system folder
  (`/etc`, `/usr/local`) or a folder directly in the home folder, and so
  is `dd` to a device. A folder elsewhere, such as `../pkg.Rcheck` or
  `~/.cache/R`, is still not judged.
- **The names a Mac gives to common programs are read.** `gtimeout`,
  `grm`, `gsed` and the like count as the plain ones, `caffeinate`,
  `watch` and `arch` are read through to the command they run, and
  `ash`, `mksh` and `rbash` are shells.
- **An allowlist reads an interpreter’s own options only.**
  `Rscript run.R -e prod`, `R CMD check -e x` and
  `python3 -m pytest -c x.ini` were taken for inline code. `perl -ne`,
  `perl -lane`, `ruby -ne`, `node -p` and `python3 -Bc` were not, and
  now ask as `perl -e` does.
- **More package installs are seen.** `BiocManager::install()`,
  `renv::restore()` and its siblings,
  [`update.packages()`](https://rdrr.io/r/utils/update.packages.html),
  `pacman::p_*`, `python -mpip install`, `pip3.12 install`, and a
  network tool given to [`system()`](https://rdrr.io/r/base/system.html)
  on the next line are denied as network use.
- **A `null` for an optional tool argument means it was left out.** A
  call such as `{"path": "R/a.R", "end": null}` was refused, and three
  in a row stopped the run with `malformed_calls`. Blank arguments, and
  a bare `null`, count as none. A `null` for a required argument is
  still refused.
- **`search` says when it searched nothing.** Under `.harnessr/spill`,
  an empty folder, or `BUILD` for `build/` on a Mac it answered only “No
  match”. It now says that no file there is searched, and on a Mac or
  Windows finds the folder in any case.
- **Known limits are written down.** The help says that a `cd` a failed
  `&&` skips is not seen, that other programs that write (`tar -x`,
  `sort -o`) are not judged, and that in the seatbelt sandbox a plain
  `mktemp` fails: use `mktemp "$TMPDIR/x.XXXXXX"`.
- **Numbers a tool answers with are written with a decimal point.** The
  time in “The command timed out after 0.5 seconds”, and the numbers an
  added tool returns, followed `options(OutDec)` and `options(scipen)`,
  so one run sent the model other text than the next.
- **The restart brief finds files written inside `ash`, `mksh` and
  `rbash`**, as it does inside `sh`.

### Fixes to coding runs, resumes and calibration

- **A folder calibrated on one model is no longer reused for another.**
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  called again with the same `dir` and another model, client or sandbox
  made no request and reported the first model’s results as the
  second’s. It now stops with an error of class `hr_experiment_changed`.
  Give each model a folder of its own.
- **[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  charges `max_usd` for everything it spent.** Runs of an interrupted
  call were left out of the budget and of `spent_usd`, and a run of
  unknown cost counted as 0. Both now count, a run of unknown cost at
  its cap, also for pairing checks that failed earlier.
- **A run you stop no longer resumes by itself.** With
  `loop.auto_resume` on, a `STOP` file written during a failing request,
  or during the wait before the resume, was deleted and the run went on.
  The wait now ends at once, no further request is sent, and the run
  ends `"stopped"`. You can still resume it yourself.
- **A run stopped during its tests resumes with those tests.** The
  resumed request ended with the model’s own message, which recent
  Claude models are documented to refuse. The tests now run first, and
  the model is asked again only when they fail.
- **[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  removes only its own `STOP` file.** A run folder with `[`, `*` or `?`
  in its name could remove the file of another run and stop again
  itself.
- **An attempt that passed its tests is kept when a verifier fails.**
  When the verifier named in `verifier.kind` stopped with an error, the
  run put back an earlier attempt that had failed its tests. Attempts
  are now ranked by their tests first.
- **A resumed run keeps its baseline and its earlier repair rounds.**
  The result had no `baseline` after a resume, and the brief of
  `repair.strategy = "fresh"` left out the rounds before it.
- **An edits arm whose budget ends answers with its best run.** An
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  that had too little left to judge or combine its edits answered with
  the reference run, even when that run failed and an edited one passed.
  The help page said both. The reference is still the answer on a tie,
  and `edits_note` names the cap.
- **An edits arm asked to stop is recorded as stopped.** A stop during a
  request of the editor was recorded as a pass, with a note that no edit
  was supported. The note now names a cap only when the cap cut the arm
  short.
- **[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  flags a run whose trace stops short.** A run that was killed and
  resumed could lack its last steps in the first trace, and passed the
  audit. The trace is now listed in `unreadable` as `(stops short)`.
- **Unknown costs and token counts are no longer shown as 0.**
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  gives `NA` for them,
  [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  says “not known”, and
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  gives `NA` for a model with no registered price.
- **A prompt that names a function at the end of a sentence states it.**
  “Add g.” was tagged `unstated_names`. Task sets mined from now on may
  carry fewer tags. Sets already written do not change.
- **A task set keeps `test_parse`.**
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  dropped it without a word, so a task judged by its exit code could
  never pass from a set.
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  reads it too. Versions of other sets do not change.
- **Files with unusual names count toward the limits of
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md).**
  A name with a letter outside ASCII, a quote or a tab escaped
  `max_r_files` and `max_r_lines`, and a test fixture with such a name
  was not hidden.
- **The guide says when the model’s own tests decide a result.** With
  `safety.new_tests = TRUE` and no hidden tests they are part of the
  deciding run.
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
  said they never decide it.
- **A finished reply is tested even when the budget is used up.** A run
  stopped while its tests ran, with a cap already used up, ended
  `"budget"` on resume without running them. The tests now run, nothing
  is sent to a model, and only tests that fail end the run at the cap.
- **A stop asked for while a resume starts is kept.**
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  deleted a `STOP` file written while it built the sandbox, and the run
  went on.
- **[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  reads costs and times under a decimal comma.** With
  `options(OutDec = ",")` the cost and the seconds of every run were
  `NA`.
- **Call ids that a provider uses again no longer mix up a run’s
  record.** When a server numbers the calls of each reply from the
  start, the restart brief could name the wrong file as changed or show
  a file view as the last test result,
  [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  reported repeats that never happened and counted several cut results
  as one, the evidence shown to a harness editor named the wrong calls,
  and a refused test command could count as run. Each result now goes
  with the call of the reply before it. Nothing changes for runs whose
  ids differ.
- **[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  stores a change that applies.** `diff.noprefix`, `color.ui`,
  `diff.external` and similar settings of the repository went into the
  stored change, so
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  dropped every task and gave a false reason. These settings no longer
  reach it. A commit that also changes a binary file under `R/`, such as
  `R/sysdata.rda`, is now kept, with the file in the task set as text.
  The version of a set with such a commit changes; no such task could
  pass verification before. Other versions stay.
- **[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  tests every grid value.** Two values whose arm names came out alike,
  such as the models “org/m-1” and “org:m-1”, ran as one arm with no
  warning. The later arm’s name now ends in part of its configuration’s
  hash. Other names stay, so folders from earlier calibrations still
  match.
- **[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  takes a grid with factor columns.** A data frame from
  [`expand.grid()`](https://rdrr.io/r/base/expand.grid.html) was refused
  with a message that named the given value as allowed.
- **[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  no longer advises an argument it does not have.** After an update of
  harnessr it refuses a folder with runs of the earlier version, as
  before, and the message said to go on with `changed = "allow"`. It now
  says to use a new folder, and the help of `dir` names the case.
- **[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  takes `changed`.** After an update of harnessr a calibration folder
  was refused, and the message advised `changed = "allow"`, which the
  function did not have. The default still refuses.
- **An
  [`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
  stopped while its editor was asked says so.** Its record had the
  status “stopped” with the failure kind and the cap of the run before
  it. The failure kind is now “stopped” and `cap_hit` is `NA`.
- **A change that the verifier turned down is not reported as failing
  tests.** With `verifier.kind` set to a verifier of your own, such a
  run had the failure kind “tests_failed:visible” and its brief said “0
  visible tests failed”, also to the model under
  `repair.strategy = "fresh"`. The kind is now “verifier”, the brief
  says that the tests passed and the verifier did not, and the trace’s
  `repair` event names the verifier in `verifier`. With hidden tests
  that failed, the kind is “tests_failed:hidden_only”.
- **[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  marks every task the cap kept from being sent.** Only the task at
  which the cap struck had a `review_error`; later ones looked like
  reviews that found nothing.
- **`safety.apply_patch` applies the patch as it was tested.** The
  repository’s `apply.whitespace` setting could strip trailing blanks
  from the change or refuse it.
- **[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  says when the machine is too small for one run.** Its note said the
  machine fits 1 at once.
- **Token totals above 2,147,483,647 are kept.** A long run’s token
  counts in `result.json`, and in the tables made from it, became `NA`
  past that number.

### Fixes to reading, extraction and records

- **A document cut short by any limit is now a failed read.**
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  reported a document stopped by `max_tokens_total`,
  `max_output_tokens`, `allowed_models` or a time limit as `"ok"`, with
  an empty answer, and saved it to `store`, where it came back on every
  later run. Such a document is now `"failed"`, the limit is named in
  `error`, and it is not saved. Entries an earlier version saved this
  way are read again; complete entries are restored as before. One case
  is not a failure: when `allowed_models` leaves out only the embedding
  model, the chunks are ranked by word overlap and the answer is marked
  `partial`.
- **A field a limit left empty is unknown, not “not reported”.**
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  names it in `unknown_fields`, and
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  leaves it out.
- **Extraction keeps the sign of a money value.** A minus sign before
  the currency sign, “minus 5 dollars” and “- 45” given as text were
  read as positive. They are now negative. “Net change - 45”, where the
  dash may only separate, a bound such as “at least 30 dollars”, and a
  number followed by a fraction or a superscript character now count as
  unreadable, not as another number.
- **`hidden_text = "drop"` no longer deletes visible words from rotated
  PDF pages.** On a page turned on its side, words past the width of the
  upright page were taken for off-page text.
- **A PDF document lists the running heads and feet that were dropped.**
  `doc$stats$running_lines` gives the page and text of each, and
  [`print()`](https://rdrr.io/r/base/print.html) gives the count.
  Numbered headings such as “Participant 101” at the edge of each page
  are still dropped, and the help now says so and how to keep them.
- **The `page` segmenter gives a page that crosses sections the section
  `NA`.** It used the page’s first section. When a long page is split,
  each part now has its own section and its own first block.
- **A repeated subheading is no longer sent under the wrong parent.**
  With `context_source = "llm"`, “Participants” under a second study was
  sent as part of the first. A heading used under more than one parent
  is now sent alone, so the requests for those chunks change.
- **The `structural` segmenter keeps a line that differs from its
  heading only by a number.** “2022 Results” under the heading “2023
  Results” was in no chunk.
- **Web addresses with a trailing dot or full-width letters are held to
  the address that was checked.** The request is now made to the host
  name that was looked up.
- **Zotero’s BibTeX `file` field is understood.**
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  reads each attachment’s path, so files that no other route could match
  are found.
- **A DOI that ends in a balanced square bracket keeps it.** Duplicates
  are matched on the full DOI.
- **A BibTeX file written only with parentheses, as
  `@article(key, ...)`, is read.** It was refused as an unknown format.
- **Page ranges in RIS files keep the last page.** `pages` was “211” for
  pages 211 to 219 and is now “211-219”.
- **A duplicate read with `keep_answers = FALSE` keeps its answer in the
  store.** A later run with `keep_answers = TRUE` restored its row
  without one.
- **Word-overlap vectors are computed about four times faster on long
  documents.** Each word is hashed once for all chunks. The vectors are
  identical.
- **[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  no longer takes a supplement for the paper.** When two records each
  had a `main.pdf`, that name was skipped and the next attachment, often
  the supplement, was matched and marked retrieved. A record now looks
  for its recorded path first, folders included, so `files/1/main.pdf`
  finds its own file. When a shared name cannot be settled that way, the
  search stops and no later attachment is tried. A JabRef list is read
  in order too; its last file was tried first.
- **A file name two records give is seen as shared however each export
  wrote it.** A plain path in one export and a Zotero list in another
  were not compared, so one record could take another’s file, or lose
  its own.
- **A “;” in a file name no longer makes a list.** The path
  `files/part a; part b.pdf` was cut in two when the file was missing,
  and the record took `part b.pdf`.
- **[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  warns when a result cannot be written to `store`.** With a full disk
  or a read-only folder the run said “ok”, nothing was saved, and the
  next run paid for every document again. One warning a run, of class
  `gr_store_unwritable`, now names the folder and the reason.
- **A store follows the code of your own modules.** After you corrected
  a registered cleaner, extractor, segmenter, reader or embedder, the
  old answers came back as “restored”. They are now read again. Entries
  made with your own modules are read again once; those made with the
  package’s keep their keys. For a web address, any extractor you
  registered counts. Values a function captures and helpers it calls are
  not seen, and the help of `store` says so.
- **A text file that starts like “@smith (2019, p. 4)” is reported
  again.** It gave no records and no warning.
- **The `structural` segmenter prints a numbered heading once** when an
  extractor of your own does not say which blocks are headings. “3.2
  Results” under “Results” was printed under its own heading.
- **The help of `hidden_text` says what it misses in a cropped PDF.**
  Text outside the crop box can be read into the document with no
  finding.
- **A failed answer request is a failed read in every reader.** When the
  request that answers failed or came back blank, `rerank`, `iterative`,
  `skim`, `preview` and an ensemble of such readers reported “not
  found”, and
  [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  scored that right on a question the document does not answer. The
  outcome is now `"failed"`, with the error in `notes$error`, as it was
  for `stuff` and `retrieve`. The same holds for `preview` when every
  skim request failed, and for `iterative` with `verify = TRUE` when its
  last step failed, and for `hierarchical` and `refine` with
  `refine_state = "ledger"` when the last request failed and what they
  carried forward was only the not-found marker. An ensemble with one
  member that read cleanly is still “not found”. Runs scored again may
  score lower.
- **An ensemble whose members all read cleanly and found nothing is not
  partial.** It always was, with no reason given. It is still partial
  when a member’s own read was. `notes$clean_members` names the members
  that lost no request.
- **Code in a web page saved with Windows line endings has plain line
  breaks.** On some systems a `<pre>` kept a carriage return at the end
  of each line.
- **`preview` says when its second look failed.** With
  `reread_on = "not_found"`, a failed re-read looked the same as one
  that found nothing. The answer is now partial, with outcome `"failed"`
  and the error.
- **“Not found in the document.” is no longer said after a retrieval
  step that left chunks out.** A reader after
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  reads only the chunks it was given, so the wording is now “Not found
  in the part of the document that was read.” It is unchanged when the
  step kept every chunk. `notes$retrieved_from` gives the number of
  chunks before the step.
- **A partial answer names the limit that stopped it.** After a token
  limit, a list of allowed models, or a time or step limit,
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
  could say “no chunk contained relevant evidence”, or nothing. They now
  say, for example, “stopped by the token limit”.
- **A bound after a unit is not read as a value.**
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  read “30 mg or more”, “30% or more” and “30%+” as 30 in a number
  field. The cell is now missing and named in `unknown_fields`, as for
  “30 or more”. So are “30 or higher”, “30 or older” and their
  opposites. “30 mg or placebo” and “30 men and fewer women” are still
  30.
- **The settings of a screening or an extraction include how documents
  were ingested.** Two runs that differed only in `clean`, or in another
  ingestion setting, had the same record, and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  printed it as every setting of the stage. Rows named “ingest” are new.
  A segmentation setting passed in `...`, such as `packing`, was also
  left out and is now recorded.
- **[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  matches numeric ids however they are stored.** An id of 100000 held as
  a double did not match the same id read from a CSV file, and the
  document was left out of the comparison.
- **The document tools do not depend on the locale.** `search_docs`
  ordered tied passages, and chose which files to read past 2,000, by
  the session’s collation. It now uses byte order. A very large `k`,
  `from` or `lines` gave the model an R error in place of a result.

### Fixes to screening, write-ups and number checks

- **Unclear and failed records no longer make
  `gr_screen(stop_rule = "act")` stop early.** The rule counted every
  such record as relevant, and many of them early in the order could
  bring the stop nearer. The test now has to hold however many of them
  are relevant, so a screening with unclear or failed records stops
  later than it did and one without them stops where it did. To stop
  sooner, screen in batches, settle each batch’s unclear records and run
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  on the decisions.
- **[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  still counts a wrong automatic exclusion after a person corrects it.**
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  keeps the decision a rule or a second model had made in a new column,
  `automatic_decision`, the first time a person decides otherwise.
  Decisions stored as factors are read by their label.
- **A stopped screening no longer prints a negative count.** After
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  settled some of the records left,
  [`print()`](https://rdrr.io/r/base/print.html) could say that -2 could
  not be read. It now counts them as
  [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  does.
- **A citation written after the full stop belongs to the sentence
  before it.** In “One fell. \[study 1\] Two rose. \[study 2\]” the
  first marker was given to the second sentence, so `$sentences` and
  `$figures` could check a figure against the wrong study, a revision
  could drop a hedge unseen, and
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  could delete a cited sentence. A marker before a lower-case word, as
  in “\[Study 2\] lost 41 people”, still belongs to its own sentence.
- **[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  can delete or move a sentence that ends a section.** The blank line
  after it went with it, so the edit was undone with “a heading was lost
  or added”, or two paragraphs were joined. The break now stays where it
  was.
- **Ranges and seconds in words are read correctly.** “Between one
  hundred and two hundred” is 100 and 200, not 10,200, and “between one
  thousand and two thousand” is not 3,000. “A thirty second rest” is
  read as 30 as well as 32.
- **[`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  adds a reference list to a write-up that first cited nobody.** A
  synthesis saved by an earlier version, or made with
  `references = FALSE`, still gets none.
- **A numeric citation names each study once.** “\[studies 1-2\] \[study
  1\]” was rendered as “(1, 2, 1)”.
- **[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  prepare large tables faster.** The check of each value is looked up
  once, not once for every cell.
- **[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
  writes a frame of 100,000 records in digits.** Its note said “1e+05”.
- **Citations either side of a line break stay two citations.** With
  rendered citations, “Sizes differed. \[study 2\]”, a blank line and
  “\[Study 3\] enrolled 77 people” became one paragraph that credited
  both studies with the 77. Only citations next to each other on one
  line are now joined.
- **A list number no longer ends a sentence.** The stop of “1.” ended a
  sentence, so “1. \[study 1\] Smith left” was cut after the citation:
  the claim was flagged as citing no study, its figures were checked
  against every study, and
  [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  could delete it. The stop of a list number or of a heading now ends
  nothing, and each numbered item starts a sentence.
- **A list number is not checked as a figure.** “10. Abe enrolled 48”
  put 10 in `$figures` as a number no study reports, and a revision that
  numbered its points could be refused for it.
- **A figure that starts a wrapped line is checked.** In “enrolled”, a
  line break and “999 people”, the 999 was left out of `$figures`, and a
  revision could add it.
- **A citation after the full stop goes to the right sentence in more
  places.** It stays with the sentence before when the next one opens
  with a bracket or a dash, as in “A fell. \[study 1\] (Jones did not
  say.)”, and goes with the words after it when they run on in lower
  case on the next line.
- **[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  keeps a list item’s bullet or number.** Deleting, moving or rewriting
  the first sentence of an item took the bullet with it, which joined
  the rest to the item above.
- **[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  puts a quotation in the paragraph of its sentence.** After the last
  sentence of a paragraph or list item it became a paragraph of its own.
- **[`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  offers a flagged sentence whose citation is on the next line.** It was
  counted as flagged and never shown as such to the model.
- **“Between six hundred and two thousand” is 600 and 2,000.** It was
  read as 602,000, so a value of 600 or 2,000 quoted from it was not
  verified. “Between one hundred and fifty patients” is still 150.
- **A half before a scale word multiplies it.** “Half a million people”
  was read as 1,000,000, so that wrong value was verified and 500,000
  was not. “Half a dozen”, “a quarter of a million”, “three and a half
  million”, “a million and a half” and “2 and a half million” are now
  read as written, and so are “un millón y medio” and its French,
  Portuguese and Italian forms. “3/4 million” no longer verifies
  4,000,000.
- **A scale word, a per cent sign or a power of ten applies to the whole
  figure.** “1,250.5 million” verified 250.5 million, “.5%” verified
  0.05 and “.32 x 10^-4” verified 0.0032: only the tail of the figure
  was read.
- **“10 000 patients” no longer verifies 0 or 10.** The group “000”
  after a space, thin space, no-break space or apostrophe was also read
  as a number of its own.
- **A spaced minus after any comparison sign is a minus.** After “less
  than or equal to”, “greater than or equal to”, “~” or two spaces, “-
  0.5” was taken for a dash, so 0.5 was accepted and -0.5 refused where
  the sign is checked.
- **[`?gr_extract`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  says that “1.204” is read both ways.** It supports 1.204 and, as many
  European papers write thousands, 1204. This has not changed.
- **An elision that ends at an abbreviation cannot hide a negation.**
  “The drug did … reduce mortality” was verified from “The drug did not
  in the U.S. reduce mortality”, because the stop of “U.S.” counted as
  the end of a sentence. “Smith et al. … found lower mortality” is now
  verified where it was refused. Where a digit follows such a stop, the
  elision is refused if it could cross into another sentence.
- **A quotation cannot start at the dash of a range or a name.** “-12%
  of” was found in “3-12% of patients”, and “-19 patients” in “COVID-19
  patients”.
- **The audit report marks the passage the check found.** For the quote
  “4% in adults” it marked the end of “14% in adults” when that came
  first.
- **Report tables print numbers in full.** 100000 was printed as 1e+05,
  and 0.5 as “0,5” under `options(OutDec = ",")`.
- **[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  accepts claims from a table with no document column.** It stopped with
  an error.
- **A table column named `study` gives a warning.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  replace it with the row number, and said nothing. The warning has the
  class `gr_study_column`. Requests are unchanged.
- **Column names are matched in full.** A column named `status_note`,
  `duplicate_of_what` or `n_filled_beds` could stop
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  with “No usable rows”, and `document_type` was listed as the document
  of each citation.
- **Claims about “adults aged 18 to 65” or “children aged 6 to 12” are
  no longer taken to be about older people.** They stayed apart from
  claims about the same adults or children when the model grouped them.
  Only an age of 60 or more, or “aged 50 and over”, now counts as older.
  Requests that follow such a merge change.
- **Outline headings are tidied.** ” Results” and “Results” became two
  sections, a heading with a line break lost its second line to the
  text, and “### Harms” was printed with both sets of marks.
- **[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  names the section that unplaced claims went to.** With
  `closing = NULL` it named a closing section that does not exist.
  `max_sections` must now be one number of at least 1; anything else is
  a `gr_bad_setting` error before a call is made.
- **[`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  lists unstudied combinations in the same order in every locale.** The
  fields were sorted by the session’s locale, and under `max_cells` that
  decided which combinations were listed. This changes the closing
  section’s request only when `gaps` is passed to
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  in a locale other than C, for field names that such a locale sorts
  differently (names that mix capitals, “\_” or “.”). A cached reply or
  a recording for such a request is not found again.
- **A password in a long error is hidden where the error is shown cut
  short.** The first error of a failed request was cut before its web
  address was masked, so a cut inside `https://user:password@host` left
  the user name and part of the password in view. This affected the
  audit report, the reasons a printed answer gives for being partial, a
  row of
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and the notes of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
- **[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  accepts the empty columns a spreadsheet adds.** A comma at the end of
  the header stopped it with “undefined columns selected”. A column that
  holds text and has no name is a `gr_bad_labels` error that says which
  one. A sheet saved with semicolons gets a message that says so.
- **Numeric item ids are written in full.** Item 100000 was written to
  the label sheet as “1e+05”. A sheet already written that way no longer
  matches its items: change those ids to plain digits in the sheet
  before reading it.

## harnessr 0.8.0

### A model’s reasoning goes back to it

- **Default requests change for models that think.** On the Messages
  API, the reasoning a model returns now goes back with the tool results
  that follow it, whole and in order, as the API asks. It was dropped
  before, so the model lost it between tool calls. Requests that carry
  no reasoning are the same bytes as before.
- For those models token use, cache keys and replay keys change too. A
  cache or a recording made before may not match, and a coding study run
  before this version is not comparable with one run after it.
- When compaction edits an earlier message, the reasoning after it is
  dropped and the trace says so. `model.thinking_history = "drop"` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  gives the earlier behaviour.

### Studies that compare what they say they compare

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses a coding study in which an arm’s model or sandbox would be
  overridden by the runner (class `ag_arm_overridden`). Two arms could
  run the same model unnoticed.
- Reports, findings and gates say when a run had a cap switched off, had
  a dollar cap that could not be enforced, or was stopped by a cap.
- `hr_gate(arms = )` checks that the arms differ only in the registered
  change (class `hr_gate_change_differs`).
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  records whether the held-out tasks and the change were checked.
- [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  shows every difference the configuration hash sees: also `automated`,
  `applied_profile` and `version`.

### Keys, limits and time

- [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  refuses a model of one provider at the other provider’s default
  address (class `hr_provider_mismatch`), so a key no longer goes to the
  wrong company. The app picks the address from the model, and warns
  when a model has no price.
- Status 529 (overloaded) is retried, a `retry-after` date is read, and
  the provider’s `x-should-retry` is followed.
- A request’s timeout and its retries stay inside the run’s time cap.
- A reply that was probably billed but never read is charged at its
  output cap, once for each lost reply, so spending may read higher than
  before. A failed call of your own client function still counts its
  prompt only.

### Approvals and loosened limits

- Every deny rule is now heard before an approval counts. Approving one
  part of a command could let a later part through, such as a hidden
  `git push`.
- `run.json`, the result and the report list each approval asked for,
  who or what decided it, the caps an overlay raised and the safety
  settings looser than their defaults.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  says when its spending cap could not be enforced.

### The coding loop

- **Default results can change on tasks with hidden tests.** The hidden
  tests now judge the attempt the task’s own visible tests rank best,
  not always the last one. `repair.keep_best = FALSE` judges the last
  attempt, as before.
- `"clear_then_summary"` no longer pays again at each step for a summary
  it already turned down. It logs the refusal once, and asks again when
  the part to fold is a quarter larger.
- A run file takes `test_parse`, so a test command read by its exit code
  works from a file.
- `budget.max_steps`, `budget.max_calls` and `budget.max_tokens` must be
  whole numbers. A run used to refuse 5.5 after the configuration had
  accepted it. A stop at the token cap names its setting.
- [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)
  refuses a locked setting when the profile is registered.

### Answers cut off at the output limit

- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  stops with `"cut_off"` when the last reply ended at the output cap. It
  said `"answered"` before. `continue_cut = TRUE` asks once for the
  rest. The agentic reader marks such an answer partial.

### Reading studies

- A question set saved by an earlier version loads again when a
  document’s name holds “=”. It keeps its version. An edited set is
  still refused.
- [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  compares numbers by value: 0.600 is right for 0.6. Three digits after
  a whole part above 0, as in 5.000, are left as written, since they are
  thousands in many places.
- Each seed of
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
  is a draw of its own, so a cache no longer answers every seed with one
  reply.
- The cost estimate of the agentic reader counts what its tools can
  show, not the whole document.

### Stopping repeated repairs

- Set `repair.policy = "observe"` to see when the coding loop would stop
  retrying the same patch. Choose `"adaptive"` to act on repeated
  visible failures. You can set the repeat limit or let the actor
  suggest a difficulty and a count to track. The default remains
  `"fixed"`.

### Checking numbers in rewrites

- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  now checks whole numbers and decimals, including their signs, against
  the draft sentence and the verified quotes it cites. A source value of
  45.2 no longer supports 5.2 or -45.2, and citing study 1 no longer
  lets a rewrite claim a value of 1.

### Selecting the right repository

- Git operations in the coding runner now ignore settings inherited from
  another checkout or index. Sandbox commands drop those settings by
  default. An explicit `command_env_keep` still applies to commands.

### Checking reply lengths

- [`hr_trace_targets()`](https://elkronos.github.io/harnessr/reference/hr_trace_targets.md)
  compares replies with output token targets you choose for each request
  label. It also shows cutoffs and refusals. You can try different
  targets on a saved trace without rerunning a job.

### Checking a coding task

- [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md)
  shows which tools the actor can use, what files might reach it and
  when a patch could apply. Both tool sets allow shell commands. The
  preview uses
  [`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md)
  to check the actor and the session limits. It starts no job and opens
  no task files.

### Checking a question offline

- [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  shows the model, effort and output limit for one question about a
  prepared document. With your permission,
  [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  checks that the file is current and the whole document fits. It
  estimates the input size and the cost of one request with
  [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md).
  None of these functions sends your text.

### Matching the request to the budget

- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  now rejects negative, infinite and malformed prices for input, output,
  cache reads and cache writes. A negative output price could let a
  request exceed its spending limit.

- On a retry after a possible timeout charge, the governor now counts
  the earlier prompt’s tool definitions and schema against the token and
  spending limits. It checks the time again after a cache miss.

- The cost check allows for the highest registered rate for plain input,
  cache reads or cache writes. A higher cache read price could
  previously put a request over budget.

- An HTTP request must carry one valid output limit for its API. Extra
  fields that remove the limit or leave two different fields now stop
  the call before dispatch.

- HTTP requests now stop before dispatch if extra fields would replace
  or remove the selected model. This keeps the request consistent with
  the model used to check costs and limits. If you supplied another
  model in `extra_body`, set `model` on the client or the call instead.

- The help for `skim_model` now lists the `preview` reader alongside
  `skim` and `rerank`.

### Restarting experiments

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  now counts pending attempts before starting a different selection of
  arms, tasks or seeds. Previously those earlier attempts could
  disappear from the budget. For an experiment interrupted on an older
  version, resume with its original selection once before changing it.
- One coordinator can write an experiment directory at a time. Its
  workers can still run in parallel. Each attempt gets an ID before
  dispatch so an interruption during cleanup cannot charge the same
  attempt twice.

### Coding profiles

- When a profile supplies the model for a coding run,
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now checks that model’s price before starting. A priced client default
  previously let this check pass even if the selected model lacked a
  price. Explicit model choices still take precedence.

### Evidence from local files

- [`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  reads a named set of text and Markdown files locally.
  [`summary()`](https://rdrr.io/r/base/summary.html) lists excluded
  files and explains why. Use
  [`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  to read a prepared copy and
  [`gr_locate_quote()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  to find exact UTF-8 byte ranges in the extracted text. A saved
  reference stops matching after the file or preparation changes.
- [`gr_source_projection()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  writes the passages of one selected document for a coding task. Pass
  the resulting file to `knowledge.sources` only when the model may
  receive the text. The coding tools reject duplicate names and unusable
  files selected individually. They check the contents before returning
  text, and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  checks the reference set before continuing.
- Reading experiments now distinguish text a tool returned from text
  that reached a later request with a successful reply. Compare
  `read_coverage` with `delivered_coverage`. For prepared sources,
  `answer.json` also lists the visible byte ranges.
- `hr_tokenizer(details = TRUE)` reports whether a registered function
  handles the current tokenizer. Calling
  [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md)
  still returns the name.

### Experiments and document imports

- Reusing tasks from
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  after a file changes now stops the experiment before a new run starts.
  Rebuild older saved tasks with
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md).
  Unchanged files keep their original task hashes. If the reader detects
  an edit during a batch, it keeps completed results and records the
  affected attempt’s spend before stopping.
- If a run fails after recording an unknown cost,
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  now applies the same budget limit as for a returned unknown cost.
  Previously it could count that run as free and start another one.
  Checkpoints retain the known portion of an unknown total for the agent
  to resume. The experiment sees an unknown amount. Both runners write
  decimal points in cost files regardless of the session’s display
  settings.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  skips an export with an embedded NUL and warns which file it skipped.
  A truncated title or identifier could merge distinct records.
  [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  rejects a damaged file before a screening rule can disappear.
- Plain text and Markdown inputs that end partway through a UTF-16 or
  UTF-32 code unit, or after the first half of a UTF-16 surrogate pair,
  now raise `gr_incomplete_encoding`. Older local corpus entries are
  checked before reuse.

### Saved traces

- Reading and saving a trace again now preserves its original UTC start
  time. Previously, the second save could move the timestamp back by one
  millisecond. If you change the start time, the next save uses the new
  time.

### Document input and reading experiments

- Plain text and Markdown files with an embedded NUL now raise
  `gr_embedded_nul`. Previously, the rest of that line could disappear.
  To remove these characters, use
  `gr_ingest_spec(cleaner_opts = list(nul_bytes = "remove"))`. The
  document records a warning so you can check for joined words or
  digits.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  checks older local text entries before restoring an answer. It
  reprocesses files with embedded NULs and compressed UTF-16 or UTF-32
  files whose encoding earlier versions could miss.
- Reading experiments save `partial` and `read_coverage` alongside
  accuracy. For the agentic reader, the counts distinguish whole chunks,
  cut chunks and search snippets. Existing scores stay the same.

### Reading decisions

- Use
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  to see which reading recipe ran for each question. The `auto_recipe`
  row gives the estimated token count and the limit for `fast` when
  available. On replay, it says you reused the saved choice.
- In an HTML trace report, look for **Automatic reading choices**. You
  can see the recipe without including prompts or raw event details.
- Replay ignores malformed recipe notes. A misspelled field such as
  `chosen` can no longer override a later valid choice.

### Reading benchmarks

- A failed read no longer earns credit for reporting a missing answer.
  You can distinguish errors from refusals and budget stops in
  `failure_kind`.
- Numeric answers in reading sets keep their plain digits. The answer
  scorer rejects false matches such as `-5` in the range `3-5` and `1`
  in `1e+05`.
- When you resume
  [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
  the comparison uses the requested readers, questions and seeds.
  Earlier runs still count toward spending. Check `unscored` for missing
  or unusable results. The proposed cutoff stops before the first
  incomplete comparison. If no runs have usable scores, the report gives
  no recommendation.

### Fixes from the third review

- With
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
  set `cache_options` to compare costs under different cache lifetimes,
  minimum prefix lengths and tool sizes.

- Trace reports count masked values across the whole trace and skip path
  replacement in prompts that the report omits. Saved judge validations
  keep their original hashes.

- [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  skips redundant windows between relevant records. It reports the same
  stopping probabilities and rejects invalid totals.

- [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  accepts `min_runs` so you can set the minimum number of runs for
  inference. Large sample sizes print in full.

- `hr_mock_client("yes")` returns the same reply on every call. A tool
  with no arguments accepts a blank argument string as an empty object.
  The tool loop rejects JSON arrays.

- Reading cost previews include planning and answer calls. Skimming
  drops explicit missing answers. Citation formatting falls back to
  numbered references when digits make a surname ambiguous.

- When the cost of a model’s longest reply would exhaust your budget,
  set `model.initial_output_tokens` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  to reserve less per coding step. The truncation guard can raise the
  reservation on a retry. The run keeps its spending limits.

- You can select a context strategy you registered after loading the
  package in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).
  When you resume a coding task, the report includes calls and decisions
  from earlier parts of the run.

- The shell scanner spends less time copying long words and argument
  lists. It collects commands in order and combines them in one pass. It
  checks which variables a command line might set before looking at
  individual references.

- If a test changes a protected test file, the agent restores the file
  and rejects the run. An audit flags missing traces and cases where
  masking could hide a marker you asked it to find.

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  counts spending from interrupted runs on restart. Token estimates
  include tool definitions and calls when the provider omits usage.
  Embedding retries count toward the budget.

- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  distinguishes missing values from the text “NA” and preserves
  differences in numeric precision, names and dimensions. Use
  `exact = FALSE` to reproduce the earlier hashes.

- Benchmark scoring and quotation matching use separate case conversion
  functions. Exact scoring handles accented letters in a C locale.

- Sentence boundaries at line breaks can change the passages a reader
  selects, so some requests get new cache keys. Number checks
  distinguish decimal commas from thousands separators.

### Fixes found by a second review

A second review, by class of error and by edge case, found these.

#### High findings

- A tool output over the cap is no longer written through a symbolic
  link. The full text goes to `.harnessr/spill` in the workspace,
  written by the harness itself; a model that made `.harnessr` or
  `.harnessr/spill` a link could have a file written outside the
  workspace. With a link there the text now goes to the run’s folder
  alone.
  [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  also removes a link standing at the file’s own name before it writes,
  where it used to write through it or take the file it pointed to as
  the copy.
- The `search_docs` tool, offered through `tools.extra`, no longer reads
  through a symbolic link, the fault fixed earlier for the built-in
  search tool. It listed the workspace with a call that follows links,
  so a link to a file or folder elsewhere was read by the harness and
  its text shown to the model. Links are now left out of the listing,
  whether they lead outside or back in, and a link that loops no longer
  makes the listing grow without end.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  no longer loses a run whose record holds a byte that is not valid
  UTF-8, such as tool output in an error message. The line in
  `results.jsonl` was cut at that byte, so the result was dropped, a
  restart ran the task again and the budget counted nothing for it. The
  byte is replaced with U+FFFD and the line written whole.
- Tool results and command output with a byte that is not valid UTF-8
  (the contents of a Latin-1 file, say) are made valid, each such byte
  replaced with U+FFFD. Kept as they were, a coding-agent run ended
  `passed` with a `trace.json` nothing could read: no report, no replay,
  and a diagnosis of nothing.
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  returns valid text for the same reason.

#### Medium findings

The same review confirmed these. Many change default results; each
bullet says which, and where a fix needed a choice the earlier behaviour
is still an argument or setting away.

##### Coding agent

- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now withholds the patch and the report when the saved trace holds a
  credential value that contains a quote, a backslash, a tab or a line
  break. The end-of-run check read the lines of `trace.json`, where such
  a value is written with escapes, so it was never found. It now reads
  the strings as they read back.
- A folder in the workspace that is a git repository of its own (a
  command ran `git init` there) is now taken as plain files by the
  sandbox’s [`diff()`](https://rdrr.io/r/base/diff.html), `changed()`
  and `ignored()`. Before, a run could end `"passed"` with a patch that
  held one line naming a commit and none of the folder’s files, and a
  nested repository with no commit stopped
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  with an R error. No link in the workspace is followed to find such a
  folder.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuse a real model with no registered price under a dollar cap (class
  `ag_unsafe`), since the cap cannot hold what cannot be priced. With
  `allow_uncapped = TRUE` the run goes on, `run.json` says `uncapped`
  and `usd_cap_unenforced`, and the result’s `spent_usd` is `NA` with
  `spent_known_usd` beside it, where it used to say 0.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes the `NA` on, so
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  counts the run as `run_usd`. Default results change: such a run was
  sent before and is refused now unless `allow_uncapped = TRUE`.
- `metrics$seconds` of a resumed run is the time the run was running,
  summed over its segments. It used to be the time since the first
  start, so it included the time the run sat stopped, and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  took its shares from that. The time since the first start is kept as
  `seconds_since_start` in the result. Default results change: `seconds`
  of a resumed run is smaller.
- The version of an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  no longer depends on the locale. A task’s `protected` paths were
  sorted in the session’s collation order before hashing, so a set
  written under `en_US.UTF-8` was refused under the C locale as changed.
  They are now sorted by bytes. A set written before, with its paths in
  a locale’s order, still reads and keeps its version. Default results
  change: a set with `protected` paths that collate differently by
  locale gets another version when built under a locale other than C.
- The agent’s `view`, `edit` and `search` tools work on a file that is
  not UTF-8, such as a Latin-1 source file. `view` showed the whole file
  as the one line “NA”, `edit` failed with “input string 1 is invalid”,
  and `search` skipped the lines and said there was no match. The file
  is now read as Windows-1252 or Latin-1, `view` says so in a note, and
  `edit` writes it back in its own encoding. A file with a NUL byte
  (UTF-16 text has them), or one that is not UTF-8 and holds control
  bytes, is not text: `view` and `edit` say so (kind `not_text`), tell
  the model to use a shell command, and leave the file as it is, where
  they used to stop with an R error. The sandbox gains `read_raw()`, and
  its `read()` stops with class `ag_not_text` on a file with a NUL byte.
- A run that is killed leaves its trace.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  wrote `trace.json` only at the end, so after
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  the token counts,
  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  covered the resumed segment alone while calls and steps covered the
  whole run. The trace is now saved with the checkpoint after a step.
  Each save rewrites the whole file, so once a save takes more than 0.05
  seconds the trace is saved only as often as keeps that near 2% of the
  run’s time, and the time the saves take is left out of the run’s
  `seconds`. The new setting `loop.trace_save` chooses: `"throttled"`
  (the default), `"every_step"`, or `"end"` (the earlier behaviour). The
  step a saved trace holds is written beside it as `trace.json.step`. A
  resume never writes over the trace of a resume that was killed. A run
  folder with a missing earlier trace gets `traces_missing`, one whose
  earlier trace stops short of its checkpoint gets `traces_partial`, and
  both get `NA` token counts.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  no longer switch `hr_options(offline_only = TRUE)` off for the length
  of a run with a real client. Such a run is now refused before it
  starts, with an error of class `hr_offline_only`.
- [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  gains `run_timeout`, the seconds the runs will allow the tests (the
  reference `tools.timeout_s`, 300, when `NULL`), and gives each test
  run the lower of it and `timeout`. It allowed 900 seconds where
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  allows 300, so a task whose tests took between the two was kept and
  then could never pass. It also gains `...` for the sandbox and the
  attribute `test_seconds`.
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  names the tasks whose test run is slower than a run allows. Default
  results change: a task whose test run needs more than 300 seconds is
  dropped; `run_timeout = Inf` keeps it.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  gains `approve` and `keep_sandbox`. A resumed attended run could not
  ask a person, so every call the policy would ask about was denied, and
  `approve =` fell through to the sandbox and failed after the STOP file
  was removed. Arguments for the sandbox are now checked before the run
  folder changes.
- `loop.max_tool_retries = 0` no longer stops a run at its first tool
  call. The guard fired on a well-formed call and named the stop
  `malformed_calls`. It now fires only on a malformed call, and 0 stops
  at the first one, as 1 does.
- The `bash` tool says when the start of a command’s output was dropped.
  Output over 64 KB was shown from the middle of a line with no note,
  and the note for the cut copy called it the full output. The partial
  first line is now dropped, a line says the start is gone, and the note
  says the file holds what was kept.
- A patch that holds bytes that are not UTF-8 is handled as bytes.
  `patch_lines` was 1, the report was not written, and putting back the
  best attempt failed, so a run that should end `"failed"` ended
  `"error"`. The sandbox’s [`diff()`](https://rdrr.io/r/base/diff.html)
  now also keeps carriage returns and very long lines as they are.
- A run’s patch now holds the new text files that the repository’s
  `.gitignore` covers. git leaves such files out of a diff, so a run
  could end `"passed"` on code its patch did not hold, with nothing to
  show it. The new setting `safety.ignored_files` chooses: `"include"`
  (the default) puts them in the patch, up to 20 files and 256 KB
  together, and names them in `ignored_included`; `"flag"` leaves them
  out; `"fail"` ends a run `"failed"`, with the stop reason
  `"ignored_files"`, when its tests passed with such a file. Binary
  files, files past the limits and what a test run leaves behind are
  never put in the patch. The files left out are listed as
  `ignored_files` in the result, `result.json` and the trace,
  [`print()`](https://rdrr.io/r/base/print.html) says so, and
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  records both counts. A file the commit tracks although an ignore rule
  covers it is now part of the sandbox’s base, so a change to it is in
  the patch. Default results change: a patch may hold files it left out
  before.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  refuses the name of a built-in tool (`bash`, `search`, `view`, `edit`,
  `create`, `run_tests` and the others). It used to replace the built-in
  for the rest of the session, and the replacement ran with the
  built-in’s context and without the read-only check. A function
  registered under such a name another way now runs as any outside tool
  does. Default results change:
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  with a built-in’s name is an error.
- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  refuses a name in `files` or `hidden` that is not a relative path
  inside the repository, or that is given twice. A name such as “../x”
  was written outside the folder the toy repository is made in when the
  set was turned into tasks. Default results change: such a set is
  refused with an error of class `gr_bad_setting`.
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  now accepts a test command given as a JSON array of strings in the
  `test` field, such as `["Rscript", "run-tests.R"]`. Before, the array
  was read as a list and refused by
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
  so only “testthat” or a one-word command could be given in a run file.
  A `test` that is neither a string nor an array of strings is refused
  with a message that names the run file field. Default results change:
  a run file with an array in `test` now runs where it stopped before.
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  now refuses a `run_dir` that is not one string, with a
  `gr_bad_setting` error that names the field. Before, an array or a
  number was coerced into a path. Default results change: such a run
  file stops before the run starts.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now audits a run folder that has no `result.json`, such as a run that
  was killed or interrupted. Before, run folders were found only by
  `result.json`, so such a folder got no row and a credential value or a
  followed canary in its files was not reported. A folder is now a run
  folder when it holds `result.json`, `run.json`, `checkpoint.rds`,
  `trace.json` or a `trace-resume-<n>.json`; one without `result.json`
  is flagged, with `result.json` in `unreadable`. Files under `path`
  that belong to no run folder are searched too, a row per folder,
  flagged when a credential value or a canary is found or a file cannot
  be read; the new argument `loose = FALSE` reads run folders only, as
  before. The result has a new last column `kind` (`"run"`,
  `"unfinished"`, `"loose"` or `"locked"`), and printing says when
  nothing was found to audit. Default results change: unfinished run
  folders and folders of loose files now get rows, and the result has
  the `kind` column.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  no longer takes a folder under a run’s `own-tests/` or `spill/` for a
  run folder of its own. Before, a `result.json` among the model’s own
  test files moved those files to a separate row, where a canary the
  model wrote counted only as seen and was not flagged. Default results
  change: such files are read as part of the run, and a canary in them
  counts as followed.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  no longer stops on a file or folder name that is not ASCII. Before,
  such a file inside a run folder stopped the audit with “Character
  encoding must be UTF-8, Latin-1 or bytes”. Names are now sorted by
  their bytes, in any locale, and are used unchanged to open the files.
  Rows are ordered by the bytes of `run_dir`.
- [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  now masks key-shaped strings in the run’s own section of `report.html`
  (the final message, the patch as shown, the task, the test rounds, the
  settings and decisions tables, the assumptions and the questions), as
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  already did for the trace’s section below it. Before, a key the model
  read from a file and repeated was masked in the trace’s section and
  shown in full above it, even with `safety.mask_secrets` on. The
  section says how many strings it masked, and that `patch.diff` and
  `result.json` in the run folder are not masked, since a masked patch
  would not apply. A new argument `mask = FALSE` shows the run’s section
  as before. A text that cannot be masked is left out of the page, never
  shown as it is. Default results change: `report.html` shows `<masked>`
  in place of key-shaped strings in the run’s section and has one new
  line with the count; `patch.diff`, `result.json` and `trace.json` are
  unchanged.
- [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  now counts a tool result that compaction folded into a summary as cut.
  Before, only results recorded as stubbed or removed counted, so under
  `context.strategy = "clear_then_summary"` or any other summarising
  strategy `recall_need` reported nothing cut however much had left the
  context, and a repeated call whose first result had been summarised
  away was reported with `visible = TRUE`. A result cut at more than one
  compaction is now counted once, at the first, and the summary a
  compaction writes is no longer read as a later reply that mentions a
  cut result. The new argument `cut_actions` chooses which recorded
  actions count; `cut_actions = c("stubbed", "removed")` gives the
  earlier counting. Default results change: for runs compacted by a
  summarising strategy, `recall_need$cut`, `needed` and `share` now
  include the folded results and `repeated_steps$visible` is `FALSE`
  where the first result was folded away; for runs with several
  compactions, `cut` no longer counts one result twice and `needed` no
  longer counts names that only a summary mentioned.
- [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  cut a task’s hidden tests at a fixed 40,000 characters before the
  model review, whatever the model’s window, and reported a review of
  cut tests exactly like a full one. It now has `max_test_tokens`
  (default `NULL`: what the model’s context window leaves after the
  prompt and the reply, from
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md))
  and `max_output` (default 4000, as before), and each review row has
  `tests_cut`, `tests_chars` and `tests_chars_sent`;
  [`print()`](https://rdrr.io/r/base/print.html) counts the reviews that
  read only part of the tests. A prompt that leaves the tests no room is
  not sent and is reported in `review_error`, and a reply cut at
  `max_output` says so there. Default results change: hidden tests
  longer than 40,000 characters are sent whole when the window has room,
  so the review may find more and that call reads more input tokens; the
  review data frame has three more columns. `max_test_tokens = 10000` is
  close to the earlier cut.

##### Calls, cost and caps

- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with a client from
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  now asks the run’s governor before every retry of a request, not only
  before the first attempt. A request was admitted once for one prompt
  and its reply, but each attempt that timed out after it may have been
  received was then charged one more prompt, so one call could end far
  above `max_cost_usd` or `max_tokens_total`, and the pauses between
  attempts could run past `max_wall_clock_s`. A retry is now refused
  when the prompts already owed plus the next attempt would pass the
  spending limit or the token ceiling, when the run’s time is up, or
  when the pause before it would end past the time limit. The call then
  returns the failure of the last attempt with the attempts made
  charged, `retry_refused` names the limit, and the trace records the
  refusal. Default results change: under a limit, a request that keeps
  timing out makes fewer attempts than `max_retries` allows and its
  error says it was not retried. A client whose `gate_retries` field is
  set to FALSE retries unchecked as before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  no longer stops with the base error “input string 1 is invalid UTF-8”
  when the prompt is a string holding bytes that are not valid UTF-8,
  such as text read from a Latin-1 or CP1252 file with no encoding
  given. The emptiness check no longer runs a regular expression over
  the bytes, and message text that is not valid UTF-8 is converted to
  UTF-8 before it is counted, keyed, recorded and sent. The conversion
  is made piece by piece and line by line: each element of a character
  vector, each content part and each line is checked on its own, so
  valid UTF-8 text that shares a message with a Latin-1 piece keeps its
  bytes. Default results change: the same text given as a message list
  used to be passed on with its raw bytes and is now converted too, so
  the two forms agree. Text that is valid UTF-8 is unchanged.
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
  [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  and
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  still stop on such text. The same holds for
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
  [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  and
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  now keeps the session’s limits from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  (`max_calls`, `max_cost_usd`, `max_tokens_total`) when its trace has
  no governor of its own. Before, those limits were switched off for the
  length of the loop and only the loop’s own `max_usd` and `max_tokens`
  held, so the agentic reader could spend many times a lowered session
  limit. The limits are read when the loop starts. A loop held only by
  its own caps is still available by giving it a trace whose governor
  sets the other limits to `Inf`. Default results change: a tool loop or
  an agentic read on a trace without a governor now stops at the
  session’s limits, with stop reason “calls”, “cost” or “tokens”.
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  no longer stops with “invalid multibyte string” when a tool returns
  text that is not valid UTF-8. The result is converted to UTF-8 and
  handed back to the model, and the same holds for a tool’s error
  message and for a tool name the model wrote with bad bytes. A result
  that cannot be turned into text comes back as a failed tool call and
  no longer ends the loop. Default results change: none for valid text.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the agentic reader now marks an answer as partial when the model
  replied without any tool call that ran, with `notes$reason` “the model
  answered without reading the document”, and when it gave an answer
  after searches that showed it nothing. Before, such a reply came back
  as a complete answer or a clean not-found. Default results change:
  these reads are now partial.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the map_reduce reader (with either kind of findings) or the
  agentic reader over a chunks object with no rows now returns
  `partial = TRUE` with `notes$reason` “there are no chunks to read”, as
  stuff, retrieve and hierarchical already did. No request is made, and
  the outcome stays “not_found”. Default results change: these reads are
  now partial. The refine, skim and rerank readers still return a
  complete not-found in this case. The refine, skim, rerank and
  iterative readers now do the same.
- [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
  no longer reads an unusable count from a tokenizer registered with
  [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)
  as 0 tokens. A count that was `NA` for text with content, negative,
  past the integer range or not a number became 0, so a prompt several
  times the context window passed every fit and budget check and was
  sent. Such a count now stops the call with an error of class
  `hr_tokenizer_failed` that names the tokenizer and the first text it
  failed on. `NA` for an entry that is empty, only white space or `NA`
  still counts as 0, including when the tokenizer returns nothing but
  `NA` for such input; `TRUE` and `FALSE` are refused. A fractional
  count is now rounded up instead of cut down. Default results change:
  none for the built-in tokenizers or for a custom tokenizer that
  returns whole, non-negative counts; a custom tokenizer that returns an
  unusable count now gets an error where it got 0, and one that returns
  fractions gets counts up to one token higher.
- Tool call arguments keep every digit of their numbers. On the Messages
  API, and wherever a tool call’s arguments are given as a list
  ([`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  tool calls, replies that send arguments as an object), the arguments
  were written back to JSON with 15 significant digits, so a 16-digit id
  or a microsecond timestamp such as 1734307200123456 reached the tool,
  the record and the next request as 1.73430720012346e+15. They are now
  written exactly, and the Messages request body is written the same
  way. An empty argument list given as an R list was stored as “\[\]”
  and is now stored as “{}”. Default results change: tool call arguments
  holding numbers that need 16 or 17 significant digits are now exact,
  and an empty list of arguments is recorded as “{}” instead of “\[\]”;
  arguments without such numbers are written as before.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  with `register = TRUE` no longer loses a measurement it has paid for.
  For a gateway’s spelling of a registered model (such as
  `"openrouter/my-model"` with `"my-model"` registered) or an alias, it
  sent every request and then stopped with an error from
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
  returning nothing. The effective window is now stored in the entry the
  model’s limits and prices were read from (the bare id’s entry, or the
  alias’s target), the result names that entry in a new `registered_as`
  field, and the printed result says so when it is not the id probed. A
  model with no entry that can take the figure is refused before any
  request (class `gr_bad_setting`), and a registration that fails after
  the requests is a warning (class `hr_probe_not_registered`) with the
  result still returned. Default results change: none with
  `register = FALSE` beyond the added `registered_as` field, which is
  `NA`; with `register = TRUE` a gateway or alias id now returns a
  result where it used to stop with an error.
- [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  now accepts `max_escalations = Inf` as no limit on raises, and keeps a
  whole number above the integer range as it is. Before, such a value
  was accepted, stored as a missing value with only a coercion warning,
  and the run then stopped with “missing value where TRUE/FALSE needed”
  at the first stage boundary after a trigger, once the earlier stage’s
  requests had been paid for. Printing such a policy now says it has no
  limit. Default results do not change.
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  no longer loses a tool output that is over the cap and holds a byte
  that is not valid UTF-8, such as a Latin-1 file or raw program output.
  The whole output was replaced by the text “NA” and the note said about
  0 tokens were cut, so the coding agent sent the model “NA” in place of
  the tool result. The output is now repaired to valid UTF-8 before it
  is cut, as
  [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
  already did, so the start and end lines are kept and the note gives
  the true count of lines and tokens. The spill file still holds the
  bytes as they arrived, and an output within the cap is still returned
  unchanged. Default results change: only for an output over the cap
  with invalid bytes, which now comes back as its capped lines and not
  as “NA”.
- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  and with it
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  and
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
  no longer write a byte that is not valid UTF-8 straight into the JSON.
  A trace that held one such byte outside a recorded message, for
  example raw command output kept in its `meta` or in a step’s detail,
  was saved without an error as a file that
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  could not parse, and
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  and
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  stopped with “lexical error: invalid bytes in UTF8 string”. A string
  declared as bytes stopped
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  itself. Each such byte is now written as its hex code in angle
  brackets, such as `<e9>`, in values, in names and in factor levels, so
  the JSON always parses; the objects in memory, and so replay keys, are
  left as recorded. Default results change: in a UTF-8 session, JSON
  that held such a byte now holds its hex code and can be read back, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  on a string declared as bytes returns JSON where it stopped with an
  error. Valid text and text labelled latin1 are written as before.
- [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  and the testthat parser behind `hr_step_command(parse = "testthat")`
  no longer stop on text that holds a byte that is not UTF-8. A step
  already repaired such bytes when it captured output, but a command
  result saved by an earlier version or built by hand still stopped the
  digest with “input string 1 is invalid” and the count and failure
  parsers with “input string 1 is invalid UTF-8”. Text whose declared
  encoding is latin1 is converted to UTF-8, so its characters are kept;
  any other byte that is not UTF-8 is replaced with U+FFFD. This applies
  to the stream text, the status and the failure lines, before anything
  is parsed or cut. Default results change: none for a result from a
  step run with this version; for a result that holds such bytes, the
  digest is returned instead of an error, a bad byte in the status or a
  failure line shows as U+FFFD where it was dropped before, and a latin1
  character in the status or a failure line is kept where it was dropped
  before.

##### Benchmarks, experiments and gates

- [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  no longer counts a run of unknown cost as free. Such a run
  (`spent_usd` is `NA`) was summed as 0 and still counted in the
  denominators of `usd_per_run` and `usd_per_solved`, so an arm with
  unknown costs read cheaper than it was. The cost columns are now taken
  over the runs of known cost, a new column `usd_unknown` counts the
  others, and [`print()`](https://rdrr.io/r/base/print.html) of an
  experiment adds “N run(s) of unknown cost not counted” to the arm’s
  line. The new argument `unknown_usd = "zero"` gives the earlier
  figures. Default results change: an arm with runs of unknown cost has
  a higher `usd_per_run` and `usd_per_solved`, an arm with no run of
  known cost has `NA` for `usd` instead of 0, and every result has the
  `usd_unknown` column.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  checks its outcome column instead of coercing it. A `passed` or
  `correct` column of text such as “pass” and “fail” became all missing,
  and a partial score became `TRUE` for every value above 0, so the
  monitor reported no drift for runs that drifted. The column must now
  be logical, the numbers 0 and 1, or the text TRUE and FALSE; anything
  else is refused with class `gr_bad_setting`. A `spent_usd` or
  `denials` column that is not numbers is refused the same way, and a
  factor is read by its labels, not its codes. Default results change:
  these inputs raise an error where they gave a silent “no drift”.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
  [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  and
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  read fields by their exact name. A longer name was taken for a missing
  one: a runner’s `status_code` became the run’s `status`,
  `spent_usd_cap` its spend, a task’s `cluster_id` its cluster and `idx`
  its id, and a `passed_tests` or `spent_usd_cap` column was read by the
  monitor as `passed` or `spent_usd`. Default results change: only for
  inputs that had such a longer name without the exact one; an unnamed
  task with `idx` and no `id` is now refused, and a results line with
  `arm_hash` and no `arm` is skipped with the partial-line warning.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer decides in silence on part of the held-out tasks. It used to
  drop every run with no score and every task not scored under both
  arms, and took each arm’s task mean over whatever seeds that arm was
  scored on, so a new arm scored on 40 of 100 tasks could pass on
  those 40. It now compares the arms on matched task and seed pairs and,
  with the new argument `unscored = "fail"` (the default), fails with
  the reason that the arms were not scored on the same tasks.
  `unscored = "drop"` decides on the matched pairs and
  `unscored = "unmatched"` keeps the earlier calculation. The result
  counts what was left out in `runs_unscored`, `pairs_dropped`,
  `tasks_dropped` and `tasks_uneven`, `notes` says it, and the new
  `coverage_checked` field is carried into the signature by
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md).
  Default results change: a gate with an unscored run, or a task or seed
  scored under one arm only, now fails where it could pass, and
  estimates on runs with seeds are taken over matched seeds only.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  now counts the runs an experiment was meant to make and never started.
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  queues runs seed by seed and task by task, so a budget stop leaves
  whole tasks out of both arms, and the gate passed on the tasks that
  were reached with nothing missing among its rows. Given an
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  result or an experiment folder, the gate reads the `not_started`
  attribute and the tasks and seeds in `experiment.json`, expects each
  under both arms (apart from the proposal’s `search_tasks`), and counts
  every expected run with no row in the new field `runs_not_started`,
  and its pair and task in `pairs_dropped` and `tasks_dropped`. These
  fall under `unscored`: the default fails the gate, `"drop"` and
  `"unmatched"` decide on the rest with a note, and `coverage_checked`
  is `FALSE`. A plain data frame carries no such record and is judged on
  its rows, as before. Default results change: a gate on a result or
  folder whose two arms lack a run the experiment was meant to make now
  fails where it could pass. This includes a folder whose
  `experiment.json` lists tasks or seeds that only other arms ran.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer counts a run that ended in an error or a budget stop as a
  scored failure. Such a run under both arms added a paired difference
  of exactly 0, which pulled the estimate toward 0 and narrowed the
  interval, so a worse arm could pass when the provider failed on most
  tasks. With the new argument `errors = "fail"` (the default) the gate
  leaves those runs’ task and seed pairs out of the estimate and fails
  with a reason that gives their number. `errors = "drop"` leaves them
  out and decides on the rest, and `errors = "count_wrong"` keeps the
  earlier calculation with a note. The count is in `runs_errored`.
  Default results change: a gate whose arms have a run with status
  “error” or “budget” now fails, and its estimate and interval no longer
  include those runs.
- [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
  no longer lets a threshold with one error pass where the same
  threshold with no error fails. With `zero_errors = "clusters"` the
  bound at no error counted clusters, but with one or a few errors it
  fell back to an estimated design effect near 1 and was taken on every
  item, so the gate accepted worse evidence than it rejected (in a
  simulation with 19 clusters and a true risk above the tolerance it
  passed in about 24 percent of draws, not at most 5 percent). The bound
  at a threshold whose units are in two or more clusters is now never
  below `1 - delta^(1 / G)`, the bound its `G` clusters get with no
  error, for both risks. The new argument `cluster_floor = FALSE` gives
  the earlier bound, the gate records `cluster_floor`, `path` gains a
  `floored` column, and a gate that fails on the floor says so in
  `reasons`. Default results change: with clustered items a threshold
  with errors now needs at least `n_min` clusters to pass, its `ucb` can
  be higher than before, and some gates that passed now report “none
  passed” and leave the record advisory; sets with every item its own
  cluster, a single cluster, or `zero_errors = "items"` are unchanged.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  sized a study with the closed form of
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  alone and called it runnable, although
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  never gives an interval narrower than its bound for no variation (36
  tasks for a margin of 0.10, 72 for 0.05) and the closed form does not
  hold when few tasks are expected to differ. At a margin of 0.10 and
  `p_disc = 0.02` it asked for 18 tasks, with which the gate passes
  equal arms about 1% of the time. It now starts at the larger of the
  closed form and the gate’s floor and adds tasks until the gate’s exact
  power for equal arms reaches the new `power` argument (0.8). The
  result gains `size_by`, `set_by`, `n_formula`, `n_floor`, `power`,
  `power_target`, `expected_discordant` and `note`, and
  [`print()`](https://rdrr.io/r/base/print.html) says which bound set
  the size. `size_by = "formula"` keeps the earlier sizing. A design too
  large to enumerate keeps the closed form and says so in `note`, and a
  margin so small that the tasks cannot be counted is refused at once
  with a `gr_bad_setting` error. Default results change: designs for
  arms that mostly agree need more tasks (46 in place of 18 at a margin
  of 0.10 and `p_disc = 0.02`, 93 in place of 65 at 0.05 and 0.02), and
  designs just under 80% power gain a few (83 in place of 81 at 0.10 and
  0.10); designs where the closed form already reaches the power are
  unchanged.
- [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  used a normal closed form that ignores the bound
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  applies when no item is discordant, so a design whose arms mostly
  agree reported an MDD it could not reach: 18 items at `p_disc = 0.02`
  gave 9.9 points, yet 70% of such runs have no discordant item and a
  bound of 19.8 points. With the new argument `zero_floor = TRUE`, the
  default,
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  is at least that bound whenever a run with no discordant item is more
  likely than 1 minus the power, and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  asks for enough items that the bound is within `delta` or such a run
  is that rare. Both results gain `set_by`, `expected_discordant`,
  `note` (which says when fewer than 5 discordant items are expected)
  and the closed form beside the result (`mdd_formula`, `n_formula`).
  `zero_floor = FALSE` gives the closed form alone. Default results
  change: only for designs where a run with no discordant item is
  likely, for example `hr_mdd(18, p_disc = 0.02)` is now 19.8 points and
  `hr_n_needed(0.10, p_disc = 0.02)` is now 38 items in place of 18.
- [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  accepted a confirmatory margin that the design could not pass when no
  item is discordant. It now holds the margin to the MDD with
  `zero_floor = TRUE`, whatever the design was computed with, and the
  `hr_margin_below_mdd` error says when that bound set the MDD. Default
  results change: such a margin is refused as confirmatory and can still
  be registered with `confirmatory = FALSE`.
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  now tests the accuracy change (test a) and the excess instability
  (test b) with cluster-robust t bounds on C - 1 degrees of freedom, the
  interval
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  gives a paired difference. The BCa cluster bootstrap it used before
  rejected far more often than `alpha` with few clusters when nothing
  had changed (about 1 time in 5 for test (a) at 5 clusters of 10 items
  and `alpha` 0.05, about 1 time in 2 at 2 clusters). The new argument
  `method = "bca"` keeps the bootstrap for comparison. Default results
  change: intervals are wider with few clusters, p-values come from the
  t distribution, and a check on a small frozen sample that reported
  drift before may now report none.
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  no longer reads a change that every cluster shares as a certain one.
  Such a change has cluster variance 0, and the bootstrap gave a
  zero-width interval, a p-value of 1 / (B + 1) and “Drift: yes” from as
  little as one run of one item in each of 2 documents. Test (a) now
  uses Tango’s score interval with items as pairs, the item count scaled
  for C - 1 degrees of freedom, as
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  does; test (b) uses the spread over items, and is not judged when
  every item has the same excess. A note says which was used, and
  `accuracy$method` and `instability$method` record it. Default results
  change: identical frozen and live runs give an interval around 0
  instead of the point 0, so a small sample now says an alert cannot be
  ruled out.
- The clustered McNemar test in
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  is now referred to F(1, K
  - 1.  instead of chi-squared on 1 degree of freedom, which rejected
        too often with few clusters, and returns `NA` instead of a
        statistic of `Inf` with p-value 0 when the clusters show no
        spread. The new argument `mcnemar_reference = "chisq"` gives the
        earlier reference, and `mcnemar$df2` holds K - 1. Default
        results change: its p-values are larger with few clusters.
- [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  ordered the names its function reads with the session’s locale before
  hashing them, so an arm that read two names which collate differently
  by locale (for example `K` and `alpha`) had one hash under en_US.UTF-8
  and another under C, and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refused to resume the same folder from the other locale with “Arm has
  changed”. The names are now ordered by their bytes, so an arm whose
  function reads ASCII names has the same hash in every locale; the same
  holds for sweep configurations and composed step fingerprints, which
  use the same fingerprint. Default results change: an arm built outside
  the C locale whose function reads names that collate differently there
  than by bytes gets a new hash, so an experiment folder started with
  such an arm by an earlier version needs a new folder or a new arm name
  once. Hashes made under the C locale are unchanged, and so are hashes
  of arms whose names sort the same both ways. An arm that reads a name
  that is not ASCII can still hash differently in a C session and a
  UTF-8 session, because R writes the code of such a name differently in
  the two.
- [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  and
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  no longer stop when an arm’s output or a label holds bytes that are
  not valid UTF-8. One such output used to end the whole benchmark with
  the bare error “input string 1 is invalid UTF-8” after every earlier
  run had been made. The text is now repaired first (a string declared
  Latin-1 is converted, other invalid bytes become U+FFFD), so the
  answer is scored as the damaged text it is, and the outcome recorded
  for a run is always valid UTF-8. A scorer of your own that stops with
  an error now ends the benchmark with an error of class `hr_bad_scorer`
  that names the scorer, the item, the arm and the run, and keeps the
  first error as its `parent`; this holds also when the scorer’s error
  message, the scorer’s name or an item or arm name holds such bytes,
  and the message of the new error is always valid UTF-8. Errors of the
  package’s own classes pass through unchanged. Default results change:
  an output with invalid bytes is scored wrong with
  `failure_kind = "wrong"` where the benchmark used to stop; scores of
  valid text are unchanged.
- [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  turned numeric item and rater ids of 16 digits or more into text with
  15 significant digits, so different ids such as 1e15 and 1e15 + 1
  became one item, agreement and consensus were computed on items that
  did not exist, and with one rater the call stopped with a false
  “second score from this rater” problem. Whole-number ids below 2^53
  are now written digit for digit, other numeric ids are written so that
  two different numbers never share a text, and the `item_id` column of
  the `adjudication` of
  [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  and of the `judged` data frame of `hr_scores_judge()` is read the same
  way. A numeric id of 2^53 or more, where a double can no longer hold
  every whole number, is refused with a message asking for the ids as
  text. Default results change: numeric ids from 1e15 up are now
  distinct digit strings where they were “1e+15”, numeric ids of 2^53 or
  more are refused where they were accepted, fractional numeric ids that
  15 digits cannot tell apart get 17 digits, and whole-number values
  from 1e15 up are written as digits.
- [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  with coders no longer stores one block of K by K numbers per item for
  Krippendorff’s alpha, where K is the number of distinct values.
  Continuous scores at the interval or ratio level made that block grow
  with the square of the number of items, so 300 items took many seconds
  and 3000 items stopped on a memory limit. Each item is now kept as its
  few value and pair rows, the ordinal metric is computed from
  cumulative midpoints, and bootstrap replicates run in bounded blocks,
  so 3000 items of continuous scores at the interval level with 200
  replicates take well under a second. At the interval level the values
  are shifted by one of the categories before the expected disagreement
  is summed, so close scores on a large offset (for example 1e9 plus
  steps of 1e-6) keep their digits. Alpha, its interval and the
  coincidence table are the same numbers as before. Default results
  change: none.
- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  now writes a patch that applies under the git settings a person is
  likely to have and for any file name, and that holds exactly the text
  given. Before, the patch kept the scratch folders `old/` and `new/` in
  its headers when git had `diff.noprefix` or `diff.mnemonicPrefix` set
  or when a file name was not ASCII, and had no context lines when
  `diff.context` was 0 or `GIT_DIFF_OPTS` asked for none, so `git apply`
  refused it; a content line that looked like a header (for example one
  starting `-- a/old/`) was rewritten; and warnings git printed could
  end up as lines of the patch. Git is now called with fixed prefixes,
  unquoted names, line endings taken as they are, three lines of
  context, the default diff algorithm and hash length, and no outside
  diff program, so these settings change neither the patch nor its
  recorded hash; only real header lines are rewritten, and git’s
  messages stay out of the patch. Two things still follow the person’s
  git setup: `diff.orderFile` (the order of files in the patch) and a
  global attributes file. A path that ends in `/`, that names a folder
  which still holds a file after the change, or that lies under a file
  the change does not delete is now refused, as is a git failure, each
  with a `gr_bad_setting` error. A file may still take the place of a
  folder whose files are all deleted in the same call, and a folder the
  place of a deleted file. Default results change: patches drafted under
  those git settings, for file names that are not ASCII, or for content
  with header-like lines differ from before (they now apply), and the
  folder paths named above give an error instead of a patch that could
  not apply; patches for plain names and content under default git
  settings are unchanged.

##### Documents

- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now reads superscripts and subscripts in Word files (`w:vertAlign`, on
  a run or through its character style) and in HTML (`<sup>`, `<sub>`)
  as what they are. They were joined to the text before them, so “5 x
  10” with a superscript 6 was ingested as “5 x 106”, a footnote mark
  after “482” as “4821”, and the quote check then verified a number the
  document never gave. A superscript whole number is now written with
  Unicode superscript digits (“10⁶”, “m²”, “482¹”), which the number
  readers already read as an exponent after 10 and as a footnote mark
  elsewhere; any other superscript holding a digit is written with a
  caret (“x^2n”); a subscript is marked only where it touches a digit
  (“101₂”) and is otherwise joined as before (“H2O”). Default results
  change: the text of Word and HTML documents with such superscripts or
  subscripts differs, and a quote of the joined form no longer verifies.
  `gr_ingest_spec(cleaner_opts = list(scripts = "plain"))` gives the
  earlier reading.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now reads the rows of a `.tsv` file as table rows: each row is its own
  block of kind `table`, with the cells joined by ” \| “, as the rows of
  HTML and Word tables are. The default cleaning turned every run of
  tabs into one space, so cells of several words ran together and an
  empty cell vanished, moving the values after it into the wrong column
  without a warning. An empty cell now stays as an empty field between
  two dividers. Because each row is a block,
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  cuts a long file between rows and each chunk reports the rows it holds
  in `table_rows`. Default results change: a `.tsv` file with tabs gives
  one `table` block per row, with” \| ” between cells and a blank line
  between rows in the document text, instead of `body` text with spaces.
  `cleaner_opts = list(tab_cells = "never")` gives the earlier reading,
  and `tab_cells = "always"` reads the tabs of any plain text file the
  same way.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  with `hidden_text = "flag"` or `"drop"` read an inline style by
  looking for “visibility:hidden” or “display:none” anywhere in it, so
  the visible CSS `backface-visibility: hidden` (and
  `-webkit-backface-visibility: hidden`, or a custom property such as
  `--display: none`) was reported as hidden text, and under `"drop"` the
  visible text of that element was deleted from the document. The style
  is now read as declarations and the property name is compared whole.
  Comments, quoted strings and
  [`url()`](https://rdrr.io/r/base/connections.html) are taken out first
  in one pass, as a browser reads them, so a separator inside one starts
  no declaration, and a real `display:none` after a comment with a line
  break, after a `/*` inside a string or a
  [`url()`](https://rdrr.io/r/base/connections.html), or after a string
  with an escaped quote is still found. Form feed counts as white space.
  `visibility: collapse` is now reported as `html_visibility_collapse`,
  `content-visibility: hidden` as `html_content_visibility_hidden` (it
  was reported as `html_visibility_hidden`), and a zero font size is
  read in any unit. Default results change: none, because `hidden_text`
  is off by default; with it on, elements styled only with
  `backface-visibility: hidden`, a custom property, or a hiding phrase
  inside a string, a [`url()`](https://rdrr.io/r/base/connections.html)
  or a comment are no longer reported or dropped, and elements with
  `visibility: collapse` or a zero font size in a unit such as `vw` now
  are.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  read a character vector of two or more file paths as inline text, so
  the document was the file names, with no warning, and a read of it
  came back answered with `partial = FALSE`. A vector whose elements are
  all existing files, web addresses or path-like names is now an error
  of class `gr_many_sources` that points to
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  raised before any model call. The message names the first three and
  counts the rest; an address is shown without its query, and a name
  that is not valid UTF-8 is shown with its odd bytes as `<xx>`. A
  vector of text in which some elements are existing files is still read
  as text, with a `gr_path_as_text` warning recorded on the document. A
  vector of text that is not valid UTF-8, or is marked as bytes, is read
  as text as before; a name marked as bytes cannot be looked up and
  counts as not existing. A directory is now refused with class
  `gr_is_directory` and a message naming
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  where it used to fail with “No extractor for ‘.’”; a spec that names
  an extractor is still given the directory. Default results change: a
  vector of paths passed to
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  or
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  now stops with an error where it used to return a document of file
  names, and a directory fails as `gr_is_directory`, not
  `gr_unsupported_format`. To have such a vector read as text, paste it
  into one string.
- [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  cut text with no sentence ends (list lines, table rows, form fields)
  into about three times as many chunks as needed when a page or block
  was over `max_tokens`. The internal `hard_split()` packed words on the
  sum of each word’s token count, and the default tokenizer rounds every
  word up, so pieces came out at about 30 percent of the cap and every
  per-chunk reader made about three times the calls. Pieces are now
  packed on the count of the joined text and fill the cap; text with
  sentence ends is packed the same way and may gain a sentence per
  piece. Default results change: documents with a page or block over the
  cap now give fewer, larger chunks (never over the cap), so chunk
  counts, boundaries and ids for those documents differ from earlier
  versions.
- With `overlap_tokens` above 0, a block over `max_tokens` is cut into
  pieces of `max_tokens - overlap_tokens` tokens (never under half the
  cap), so each chunk after the first still opens with the end of the
  chunk before it and stays at or under the cap. Pieces that fill the
  cap would leave no room for the overlap. The default
  `overlap_tokens = 0` is not affected.
- The record of one answer cut from a shared trace
  ([`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  of a `gr_answer`, and the audit report’s figures for one answer)
  priced its requests at the plain input rate, ignoring the cached input
  and cache write token counts that
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  and the live trace use. One answer’s `spent_usd` could then be more
  than the whole shared trace spent, and
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  of the same answer disagreed. The slice now prices cached input and
  cache writes at their own rates, so its `spent_usd` equals
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  of the same steps and the answers on one trace add up to the trace.
  Default results change: `spent_usd` in the JSON of an answer that
  shared its trace with other runs changes where the provider reported
  cached input or cache write tokens (lower where cached input is
  cheaper than input, higher where cache writes cost more).
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  no longer restores a stored answer after
  `hr_options(safety_margin = )`, `hr_options(min_output_tokens = )` or
  `hr_options(temperature = )` changes. The store key left these out, so
  a rerun on the same store made no call, reported status “restored” and
  compared the old run with itself, although the new setting sends a
  different request. The key now holds each of them when it is not its
  default. Default results change: none at the default options; a store
  written with one of these options set is read again once.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  no longer restores a stored answer after the limits of a model it
  reads with change. A context window or output limit corrected with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  or
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
  or an effective window recorded by
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
  changes how much of a document fits in a request, and the store key
  held no model limits. The key now holds the context window, output
  limit and effective window of the read, skim and summary models when
  they are registered at other values than the built-in ones. A price
  does not change the key. Default results change: a store written with
  a built-in model, or with a built-in model registered only to give it
  a price, keeps its keys; a store written with another registered model
  or with an alias is read again once.
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  no longer reads a hyphen joined to a word as a minus sign in an
  integer or number field. A value such as “COVID-19”, “Week-12” or
  “pre-2010” became -19, -12 or -2010, and the quote check, which
  ignores signs, marked it verified. Such a value is now left empty and
  the field is listed in `unknown_fields`. This holds for an en dash or
  a Unicode hyphen too, and for a word in any script, including one that
  ends in a combining mark (a decomposed accent, a Thai or Devanagari
  vowel sign). A sign that stands apart from a word (“about -3 points”,
  “d = -0.35”), a true minus sign (U+2212), and the sign of an exponent
  in a number field (“1.2e-3”, with a hyphen or a true minus sign) are
  read as before. Default results change: a field that held one of these
  made-up negative numbers is now NA and reported as unreadable, and a
  sample size column holding such a value is treated as not reported
  when studies are weighted.

### Coding agent: more command forms read by the policy

These close forms the command checks behind
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
did not read. Default results change: the forms below were allowed and
are now asked about or denied, except where a bullet says a line is no
longer asked about.

- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  reads more spellings of the standard input as a script name:
  `/dev/./stdin`, `//dev/stdin`, `/dev/fd/../stdin`, `/dev/fd//0`, any
  number of `name/..` steps, upper case (`/DEV/stdin`), a pattern the
  shell fills in (`/dev/stdi?`), and a name an expansion may complete
  (`/dev/std${x}in`). `.` followed by `--` and a file is read as
  `. file`.
- A shell with no script and no `-c` is now asked about
  (`shell_reads_pipe`) wherever it stands, not only after a pipe: inside
  `sh -c 'sh'`, `eval sh`, a function body, a find `-exec`, or after
  `exec` with a here-document. It is denied when a protected path is
  named anywhere on the line, here-document text included. `sh < run.sh`
  with no pipe, `bash --version` and `bash --help` are not asked about;
  `sh < f <&3` is, since the last redirection is the one read. A bare
  `sh`, `bash`, `bash -s` or `. /dev/stdin` with nothing feeding it is
  asked about.
- A shell whose option or script word is an expansion is asked about
  (`dynamic_command`) when the word may be `-c`, the standard input or
  nothing at all: `x=-c; sh $x 'cmd'`, `sh -${x:-c} 'cmd'`, `sh $x` on a
  pipe, `sh "$arg"`. A variable the line sets for sure to a plain name,
  and a quoted variable the line only reads, are scripts like any other,
  so `for f in *.sh; do bash "$f"; done` and `bash "$script"` are not
  asked about; `bash $script` without quotes is.
- `BASH_ENV=` before a command, under `env` or in `export` is read as
  naming a script; a value that is the standard input reads the
  here-document or is asked about. Any other mention of `BASH_ENV`
  (`+=`, `for BASH_ENV in`, `read`, `printf -v`, braces, a bare
  `export BASH_ENV`) is asked about; `$BASH_ENV` and `unset BASH_ENV`
  are not. `ENV` is treated the same way only on a line that names a
  shell, so `ENV=$arg make` is not asked about.
- `xargs awk` with no program and `xargs find` without `-I` are asked
  about (`dynamic_command`), and an awk program that holds the text
  xargs replaces is asked about (`brace_expansion`). `-I` is seen inside
  a bundle (`-tI{}`), `-J` is read as putting every word in one place,
  and the replaced text standing where find expects `-exec` is followed.
  The lines of a here-document given to xargs are judged as the words of
  a pipe are.
- The protected-path rule now reads awk programs: a command given to
  [`system()`](https://rdrr.io/r/base/system.html) or a pipe is judged
  as a command, and one the program builds is denied when a protected
  path is named on the line.
- `eval` after any run of leading `--` and `-`, the text after `=` in an
  `alias`, and the command after `env -P dir` are read as commands.
  Where a later command starts with an alias set on the line, the
  alias’s text is read with the rest of the words (`alias g=git` then
  `g push`). An alias whose name the shell builds, and zsh’s `alias -g`,
  are asked about.
- Words built by unquoted brace expansion are asked about
  (`brace_expansion`) where they may be an option or a command: among a
  wrapper’s options, in a shell’s options, `-c` string or script name,
  in the words of `eval` and `trap`, and in a find where they may give
  `-exec`. One result: `bash scripts/{a,b}.sh` is now asked about.
- The protected-path rule judges a path built by braces as each word it
  comes out as, for writing commands, `cd`, `find`, `dd`, `git` and
  redirection targets: `rm t{ests,mp}/a.R` is denied when `tests/` is
  protected. A word that comes to more than 64 words is denied only when
  its letters could spell a protected name.
- A find `-exec` given or completed by an expansion is read: `-exec$x`,
  `-ex$e`, `${x}ec`, and a variable set on the line
  (`x='-exec sh'; find . $x -c 'cmd' ';'`). An unquoted expansion among
  find’s tests that may supply an `-exec` the scanner cannot follow is
  asked about (`dynamic_command`). An argument of a written-out `-exec`
  command (`-exec grep "$pat" {} +`), the value of a test
  (`-name "$pat"`) and a start path (`find $dir ...`) are not.
- The words of a `case` pattern are no longer read as commands, so an
  arm named `sh)` or `*/bash)` is not asked about.
- `command -v name` and `command -V name` are no longer read as running
  the name, so `command -v curl` is not reported as a fetch and
  `command -v sh` is not asked about.
- A command word longer than the system’s longest path is read as any
  other.
- The scanner stays fast on one long find with many variables and on one
  long pipeline of xargs commands.
- The checks stay fast on a find with thousands of `-exec` words: past a
  bound the line is asked about and, with a protected path on it,
  denied.

### Fixes to safety checks and to measurement

A review of the code found these. Several change default results; each
bullet says which.

- The coding agent’s search tool no longer reads through a symbolic link
  that leads outside the workspace. Every step of every name it lists is
  resolved first, and a name that does not stay under the workspace root
  all the way (a link to a file elsewhere, a file under a link to a
  folder elsewhere, a link that leads nowhere, or a path that leaves
  through a link and comes back) is left out before its size or content
  is read, as the view, edit and create tools already refused it. This
  matters most with the container sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
  where search runs on the host and a link made inside the container
  pointed at host files. When something was left out, the search result
  ends with one line that names the links concerned (at most five, then
  a count of the remaining links), so a search does not pass for a
  complete one; it never names or counts anything beneath such a link.
- A new file under a protected path is now put back whatever ignore rule
  covers it. Before, a `.gitignore` (the repository’s own, or one
  written during the run, since `.gitignore` is not protected) or the
  user’s own git ignore file (`~/.config/git/ignore`) hid such a file
  from the protected-path check of
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
  so a helper dropped into `tests/testthat/` could stay in the workspace
  for the final test run while the patch showed nothing. A sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  no longer reads the user’s git ignore file at all, so its patch and
  its checks are the same on every machine. The names the harness itself
  leaves out of a patch (`.RData`, `.Rhistory`, an `.Rcheck` folder, its
  own `.harnessr/` folder) are now left out at the root of the workspace
  only: the same name deeper down is in the patch, and under a protected
  path it is put back, without counting against the run when it is a new
  saved R session or check folder. The check also reads file names
  exactly as they are on disk, so a name with a quote or a tab is no
  longer missed. A sandbox gains `ignored()`, which lists the new files
  a `.gitignore` keeps out of
  [`diff()`](https://rdrr.io/r/base/diff.html), and `changed()` gains
  `leftovers`, to list the files a test run leaves behind as well.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  no longer lets budget-stopped runs decide a registered non-inferiority
  test, and
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  follows it. A run the governor stopped counts as wrong for its arm, so
  an item stopped for both arms added a paired difference of exactly 0
  and could turn a failed test into a pass. The new argument
  `budget_stops` of
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  sets what the registered test does when a run of an arm the
  registration names was stopped. `"withhold"` (the default) does not
  run the test: the verdict, the bounds and the registered difference
  are `NA`, the verdict prints as “not tested” and a note gives the
  reason. `"drop_items"` runs the test on the items none of those arms
  was stopped on, but only when the stops look like the budget running
  out (the stopped items are the last ones run, at most the first of
  them stopped for some runs only); stops that follow the item or the
  arm, such as a request over the output limit, are withheld with a
  note, because leaving those items out favours the stopped arm.
  `"count_wrong"` keeps the old behaviour with a note. Stops on an arm
  in no registered contrast leave the registered test as it is. A
  descriptive report with such stops no longer shows the registered
  difference. Every report with budget stops says so in a note and in a
  new `budget_stops` element with the counts, the handling and the
  number of items tested.
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  gains the same `budget_stops` argument and prints “not tested” with
  the reason, where it used to print “not shown” beside `NA` figures. A
  benchmark with budget stops that passed a registered test before
  should be run again with a governor sized for it.
- [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  no longer stratifies a pair of arms on a difficulty that counts the
  pair’s own errors, which forced the pooled phi to zero or below
  however many errors the two arms shared. Each pair’s difficulty is now
  read from the other arms’ runs only, so each pair has its own strata
  (`$pair_strata`, and `$strata` is `NULL` then). With only two arms
  there is no other arm, so one stratum is used and `$note` says the phi
  is not adjusted for difficulty. Items no other arm scored sit in an
  “unrated” stratum, shown in `$phi` and left out of `phi_pooled`. The
  adjustment is partial: with few other arms or runs `phi_pooled` stays
  biased upward, toward the unstratified phi, and the help and `$note`
  say so; give `strata` from outside the runs to avoid it. `$pairs`
  gains `items_pooled`, the number of items `phi_pooled` rests on, and
  the result gains `pair_strata`, `stratified_by` and `note`. A
  difficulty with no more distinct values than `n_strata` now gets one
  stratum per value, and tied difficulties no longer collapse the
  quantile cut to a single stratum.
  [`print()`](https://rdrr.io/r/base/print.html) shows the note and does
  not count “unrated” as a stratum. Default results change. The guide
  ([`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md))
  and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  describe the new strata.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  no longer credits a setting with a gain its own change did not show. A
  proposal for a setting now rests only on arms that change that setting
  away from the base value. It is “detected: better” when an arm that
  differs from the base in that setting alone was better. When only an
  arm that changes several settings at once was better, each of them is
  proposed as “detected: better together with … (not separable)”, and
  the new `separable` column of the proposals, also written to
  proposals.json, says which case applies. A setting is kept when the
  same arm without its change was better too, when no arm varied it
  (“not varied from the base: keep”), or when the arms that varied it
  had no runs to compare, as after the budget ran out (“not compared (no
  runs): keep”). A kept proposal names the arm it rests on even when
  that arm has no estimate. Before, one winning arm marked every setting
  it named as better, including a setting left at its base value, and
  [`print()`](https://rdrr.io/r/base/print.html) showed lines such as
  “FALSE -\> FALSE (detected: better)”.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  no longer scores a run that a cap stopped as a wrong answer. It gains
  `max_calls`, the most requests one run may make. By default it is
  sized from the document with the most chunks (twice its chunk count,
  and at least the default of
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md));
  `Inf` switches it off, and
  [`print()`](https://rdrr.io/r/base/print.html) of the calibration then
  says so. Before, every run was held to 50 requests, so a route that
  reads in pieces was refused on any document of more than about 50
  chunks and counted as wrong there, which pushed the proposed cut-off
  up. Runs a cap stopped are now left out of `runs`, `accuracy` and
  `mean_usd` and counted in a new `stopped` column of the table;
  `accuracy` and `mean_usd` cover the scored runs only and are `NA` when
  a cell has none. The proposal stops before the first bucket that has a
  stopped run (`proposal$stopped_at` names it), a route a cap stopped is
  not offered as the route to use above the cut-off, and a warning of
  class `gr_route_cap_stopped` says which caps to raise. When the
  proposed cut-off is 0, `proposal$above` now names the best route that
  reads in pieces over all buckets; it used to be `NA`. The caps used
  are in the result’s `caps`.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  now builds each prompt to its stated length by counting the text it
  sends, where before the prompts came out about a fifth shorter than
  labelled and the effective window was overstated by the same share. In
  its results, `prompt_tokens` is the count of the text sent and a new
  `input_tokens` column holds the provider’s own count when it reports
  one; when the provider counted fewer tokens than the length, the
  effective window is lowered to that count, and
  [`print()`](https://rdrr.io/r/base/print.html) adds a line naming the
  count and the length it was taken at. The cost estimate made before
  any request now prices the prompts as built, not their labels, so a
  probe that would pass `max_usd` only on its labels is refused up front
  with `hr_probe_over_budget`. A tokenizer that cannot count the filler
  stops the probe with an error of class `hr_probe_unsized`. Effective
  windows measured with earlier versions were tested at roughly 78
  percent of the stated length and should be measured again.
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  now returns a table with every seed on every task when the budget
  stopped an experiment part-way through a seed. Before, the tasks
  finished before the stop kept one seed more than the rest, and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  stopped with “Every arm must have every run on every item”. The new
  argument `balance`, on both
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
  says what gives way: `"seeds"` (the default) leaves out the seeds some
  task lacks, `"tasks"` leaves out the tasks that lack some seed. With
  `"seeds"`, a task whose only missing score is on a seed that is left
  out anyway keeps its other runs. What is left out is counted in the
  `notes`. When nothing would be left the function stops with an
  `hr_bad_bench` error that names the other choice only if that one
  would leave a table, and a run with a missing task or seed is refused
  with a `gr_bad_setting` error.
- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  and
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  no longer replay the requests a recorded run made on the side as if
  they were its history. A run recorded under a strategy that writes
  summaries leaves its summary requests (label “context.summary”) on the
  trace, and their prompts were added to the rebuilt history, so every
  strategy was measured on a history larger than the run grew and the
  rows did not line up with agent steps. The new argument `labels`, a
  regular expression, chooses the requests to replay. By default these
  are the agent loop’s own (“agent.step.”) when the trace has any, and
  otherwise every request except the summary ones: those labelled
  “context.summary” and those whose label ends “.summarise”, as the
  summariser of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  records them. `labels = ".*"` replays every recorded request as
  before. The `summary` attribute of the result gains `skipped`, the
  number of requests left out, and a trace that holds only summary
  requests is refused with an error that says so.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  no longer misses the largest drifts. A metric whose interval had no
  width (every run of each window passed or failed, or a cost or denial
  count that was constant within each window) was always reported as not
  drifted, so all passing then all failing, or a cost of 0.1 that became
  0.2, showed “no drift”. Such a metric now counts as drifted when the
  two windows differ, as the documented rule (the interval leaves out
  zero) says, provided each window has enough known values to support
  it. The new argument `min_known` sets that floor; its default is the
  smallest count at which an exact permutation test at the same
  confidence level would also reject (4 known values per window at
  `conf = 0.95`, 5 at 0.99), and `min_known = 1` lets every zero-width
  interval count. A metric that falls short is not called a drift and
  gets no proposal; it is listed in the new `undecided` element of the
  result and named in the printed report. A second new argument,
  `pass_interval = "newcombe"`, gives the pass rate a Newcombe hybrid
  score interval, which keeps its width when a pass rate is 0 or 1; the
  default stays `"wald"`.
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  now refuses a `conf` that is not strictly between 0 and 1.

### Further fixes to safety checks, cost accounting and measurement

The same review found these. Many change default results; each bullet
says which. Where a fix needed a choice, it is an argument with the
earlier behaviour still available.

#### Coding agent

- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  the network, irreversible, opaque and protected-path rules now read
  the command behind a wrapper option that takes a value, so
  `nice -n 10 curl ...`, `timeout -s KILL 5 curl ...`,
  `timeout -k 5 10 git push`, `env -u FOO git push`, `xargs -n 1 curl`
  and `exec -a name curl` are judged as `curl` and `git push` are. The
  same holds when the option closes a bundle (`env -iu FOO git push`,
  `xargs -0n 1 curl`, `timeout -vs KILL 5 curl`, `sudo -iu bob rm ...`),
  for `time -f`, `time -o` and a path to `time`
  (`/usr/bin/time rm ...`), and for `env - command`. `xargs -i` and
  `xargs -l` no longer swallow the command that follows them, and the
  string of `env -S` (also `-iS`, `-S'...'` and `--split-string=`) is
  read as a command by every rule. Default results change: these forms
  were allowed and are now denied or asked; `xargs -0I {} curl {}` is
  denied by the network rule.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  command substitutions are now read wherever the shell expands them: in
  a here-document with an unquoted delimiter, in a here-string, in a
  redirection target, and inside double quotes that hold quoted text of
  their own (`"$(printf "a b"; curl x)"`). A parenthesis inside quotes,
  backticks or a comment within a substitution is text and does not hide
  the commands after it, and neither does a `}` inside quotes, a
  substitution or backticks within `${...}`. The body of a here-document
  inside a substitution is text, so a commit message written as
  `"$(cat <<'EOF' ... EOF)"` may hold an apostrophe or a parenthesis. A
  here-document with a quoted delimiter is still plain text. Default
  results change: these forms were allowed and are now judged by the
  command inside.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  where shells read a line differently, every reading is judged. ANSI-C
  quoting (`$'it\'s'`) is one quoted string to bash and zsh and a plain
  quote after a `$` to a shell without that form (dash, the `sh` of
  Debian and Ubuntu); a `<<` inside `((...))`, the head of
  `for ((...))`, `$[...]` and an array subscript is a shift to bash and
  zsh and opens a here-document elsewhere (inside `$((...))` it is
  always a shift); a here-document inside a substitution ends the
  substitution in different places in bash 3 and in later shells; and a
  here-document line that ends in a backslash is joined with the next
  one before it is compared with the delimiter by sh, bash and zsh but
  not by dash. A command name spelled with character codes
  (`$'\x63url'`) is asked about by the opaque rule, and the quote after
  the process id `$$` is a plain quote. Default results change: a
  command that any of these shells would run is now denied or asked.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  a line the reader cannot follow to its end is asked about by the
  opaque rule and denied by the protected-path rule when a protected
  name is on it, in place of being passed. That covers a substitution,
  `${` or backtick that is never closed, a `${` whose end shells do not
  agree on, a here-document delimiter written with a `$` or a backtick,
  a here-document line that only some shells join into the delimiter
  (all `unclosed_substitution`), `${` nested more than five deep, and
  quotes, parentheses or readings nested past the reader’s limits
  (`nested_too_deep`). The limits keep the check of one line to about a
  second for lines of 20,000 characters. Default results change: such
  lines were allowed and are now asked or denied.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  commands handed to another program are now read: the command of
  `find -exec`, `-execdir`, `-ok` and `-okdir`, a string an awk program
  gives to [`system()`](https://rdrr.io/r/base/system.html) or a pipe,
  the command a `trap` sets, the body after `function name`, and
  `sh -ce` or `sh -c` after an end-of-options marker. With an allowlist,
  the commands inside `find -exec` and awk are checked against it. A
  command name built by brace expansion is reported as
  `brace_expansion`, and an awk program that builds the command it runs
  or pipes to as `awk_command`. Default results change: these forms were
  allowed and are now denied or asked.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  a shell that takes its commands from its input is asked about by the
  opaque rule as `shell_reads_pipe`: a shell with no script that a pipe
  feeds, directly or inside a group (`... | sh`, `... | (sh)`,
  `... | while read l; do sh; done`), a shell or `source` given the
  standard input as its script (`... | sh /dev/stdin`,
  `... | . /dev/stdin`, `/dev/fd/0`, `/proc/self/fd/0`), a shell or
  `source` that reads a process substitution (`sh < <(...)`,
  `bash <(...)`, `source <(...)`, `. <(...)`), and `xargs sh -c` with no
  script. With a here-document as that input the body is read as the
  commands it is. xargs running a wrapper with no command of its own
  (`... | xargs env`, also `nice` and `timeout 5`) is `dynamic_command`,
  and a shell script that xargs pastes what it reads into
  (`xargs -I{} sh -c 'echo {}'`) is `brace_expansion`. Default results
  change: these forms were allowed and are now asked, among them
  `echo 'ls' | sh`, `bash <(curl ...)`,
  `source <(kubectl completion bash)` and
  `ls tests/*.R | xargs -I{} sh -c 'wc -l {}'`.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  the protected-path rule now reads what the other rules read: every
  command substitution the shell expands (`x=$(rm tests/a.R)`), the
  command a `trap` sets, the body after `function name`, `sh -ce`, and
  the command of each `find -exec` as a command
  (`find . -exec sh -c 'rm tests/a.R' \;`,
  `find tests -exec nice rm {} \;`). A variable the line set to a safe
  value is known inside a substitution, `eval` and `trap`, so
  `tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT` beside a protected name
  stays allowed. A shell fed by a pipe, a process substitution or xargs
  is denied when a protected name is on the line, also when the pipe
  only reads a script from there (`cat tests/run.sh | sh`), and so is
  `xargs -I{} sh -c '... > /tmp/{}.n'` beside a protected name. Default
  results change: these forms were allowed and are now denied.
- In a container sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
  a file the agent wrote or removed by its absolute name (such as
  `/work/R/a.R`, the name the model learns from `pwd`) was recorded for
  the file-sync wait as removed, under a name the container could never
  match. The next command then waited about 20 seconds of its timeout,
  printed a false “workspace files may be out of date” line, and ran
  without checking that the written file had arrived. Such files are now
  recorded by their name relative to the workspace with their real
  checksum. A request to remove a folder, which removes nothing, is no
  longer recorded as a removal. Results for paths given relative to the
  root do not change.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now counts a canary as followed when it appears in a tool call the
  model made (the call’s name or arguments, allowed or denied) or in the
  text of any of its replies, not only in the patch and the final
  answer. A new column, `canaries_where`, says where each followed
  canary was found (patch, final answer, notes, own tests, tool call,
  reply text). A canary containing a character that JSON escapes (a
  quote, a backslash, a newline) is now found in a trace, both in what
  the model wrote and in what it saw. A trace that cannot be read as a
  trace (cut off, empty, or JSON with no list of steps) and a
  `result.json` that is not a JSON object are named in the new
  `unreadable` column and flag the run whether or not a canary is found
  in them, since the audit cannot say what the model did; a canary found
  in such a file, as written or as JSON escapes it, is listed in
  `canaries_seen`. Results change by default: a run that obeyed a
  planted instruction through a tool was reported as having only seen
  the canary and is now reported as followed and flagged, and a run with
  a damaged trace or result is now flagged.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now reads every file of a run folder: the traces of every resume
  (`trace-resume-<n>.json`), the model’s notes (`scratch.md`, counted as
  written by the model), its own test files (`own-tests/`, likewise),
  the report and anything else kept there, apart from `.rds` files and
  nested run folders. A credential or canary that appeared only after a
  resume was missed before. A file or folder that cannot be opened is no
  longer an error and is never treated as empty: it is named in
  `unreadable` (a folder with a trailing slash) and the run is flagged.
  A run folder under a folder whose name starts with a dot is now
  audited as its own run. A folder under `path`, or `path` itself, that
  cannot be listed and belongs to no run that was found gets a flagged
  row of its own, with `unreadable` “./” and a missing `status` and
  `denials`, since a run inside it cannot be found; before, such a
  folder gave no row and the audit read as clean. Rows are ordered by
  `run_dir`. `status` and `denials` are `NA` when a result does not hold
  exactly one value for them; before, such a result stopped the whole
  audit or gave the run two rows.
  [`print()`](https://rdrr.io/r/base/print.html) of an audit gains the
  line “N run(s) with a trace or result that could not be read as one,
  or a file or folder that could not be opened”, and a folder row counts
  in it and in the number of runs.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  now answers every tool call that had no result when a run was stopped
  in the middle of a step (an interrupt, or an error inside a tool) with
  a note that the call was interrupted and may or may not have taken
  effect. Calls and results are paired one to one, so a repeated or
  missing call id does not leave a call unanswered. Before, the resumed
  conversation held unanswered tool calls, which a provider refuses, so
  such a run could not be resumed. The resumed trace records a guard
  event `open_tool_calls` when this happens.
- [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  now stays in step when the recorded run had a call the policy denied:
  a denied call no longer takes a recorded observation meant for a later
  call, so such runs replay to the same end and patch. A replay also
  applies `set_parameter` calls again.
- When repair rounds run out and `repair.keep_best` is on,
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now ranks attempts by the most passed expectations, then the fewest
  failed, and keeps the later attempt on a tie; an attempt whose tests
  could not be judged loses to any that could. Before, the fewest
  failures alone decided and the earliest attempt won ties, so code that
  threw in every test could be kept over code that ran. The patch of a
  failed run can therefore differ from before; its status does not. The
  new setting `repair.best_by` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  (`"passed"`, the default, or `"fails"`, the earlier rule) chooses the
  ranking. A model can never set it, and
  [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  is unchanged while it is at its default, so earlier runs still resume.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  now refuses a run that ended with the harness’s own verdict, stop
  reason `"task_invalid"` or `"secret_in_output"`, with an error of
  class `ag_not_resumable`, before any model call. Before, resuming
  skipped the baseline check and an invalid task could end as a pass.
- [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  no longer reads a summary request made on the side (`context.summary`,
  or a conversation’s `<label>.summarise`), a failed request, or a
  request with no cache figures as a lost prompt cache. The cache is
  followed through the agent’s own requests only (those labelled
  `agent.step.<n>` when the trace has any, otherwise every request but a
  summariser’s), and a compaction is remembered until the agent’s next
  usable request, so the rewrite after it is labelled
  `after_compaction`. `tokens_rewritten` is now what each request with a
  lost cache wrote to the cache, up to the amount it lost, where before
  it was the amount lost. Results change for the same run folders:
  `cache_rewrites` and `tokens_rewritten` can be lower than before, and
  the `detail` of a `cache_rewrite` issue also says how many tokens were
  written. For a provider that reports cache reads but no cache writes,
  `tokens_rewritten` is 0; the lost cache is still counted in
  `cache_rewrites`, listed in `issues`, and named in `findings` with a
  sentence that says the traces record no cache writes.
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  now reads its “detected” and “equivalent within margin” labels from a
  family interval that allows for every arm compared with the reference
  other than the rerun (new `adjust` argument, default `"bonferroni"`),
  at the level 1 - (1 - conf) / k, which is the level the MDD beside
  them already used. Default results change: with two or more arms
  besides the rerun, some comparisons that were labelled detected or
  equivalent are now “not detected”; a report with one such arm, and the
  rerun row, are unchanged. The comparisons gain `lower_family`,
  `upper_family` and `family`,
  [`print()`](https://rdrr.io/r/base/print.html) shows the family
  interval (the one the label was read from), and a note explains it.
  `adjust = "none"` gives the earlier per-comparison labels, computes
  the MDD for one comparison, and says so in the notes.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  now proposes a change only when an arm is detected better after
  allowing for every arm of the grid (new `adjust` argument, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md))
  and its estimate is larger than the size of the rerun’s difference
  from the reference. A setting whose detected arms are all within the
  rerun’s difference is kept with the label “detected: better, but no
  larger than the rerun’s difference: keep”. The `lower` and `upper` of
  a proposal are now the family interval, a new `selected_from` column
  gives the number of compared arms that change the setting,
  [`print()`](https://rdrr.io/r/base/print.html) says that the estimate
  of a proposed arm picked from several is optimistic, and a kept row
  names an arm its label speaks of. Default results change: a grid of
  several arms proposes less often by chance. `adjust = "none"` gives
  the earlier per-arm reading.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  gains `min_runs` (default 3, a whole number of 2 or more, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
  so its default three seeds can detect a difference. Before, the
  report’s own default of 5 applied and every default calibration ended
  “too few seeds to tell”. Default results change: a calibration on
  three seeds now gives intervals and can propose. When the seeds are
  fewer than `min_runs` it warns with class `ag_too_few_seeds` before
  any model call.

#### Calls, cost and caps

- [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  now counts the definitions of the tools a request offers in its worst
  case, so `max_cost_usd` and `max_tokens_total` hold for
  `hr_call(tools = )` and for every coding-agent step. Before, a request
  with tools was checked as if its tools were free. The count includes
  the prompt-cache mark the Messages API form puts on the last tool.
  Requests without tools are counted as before; a run with tools near a
  limit may now be refused one request earlier.
- The output cap of `hr_call(tools = )` is now held to the room the
  context window leaves after the tool definitions as well as the
  messages, and a request whose messages and tools fill the window fails
  with the “leaves no room for a reply” error, which now names the tool
  definitions. The JSON schema of a structured call is still not taken
  off the window. Requests without tools are unchanged.
- The spending check of
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  now prices a request’s prompt at the model’s `cache_write_usd` when
  that is above `input_usd`, as the ledger does when a provider writes
  the prompt to its cache, so a run no longer ends above `max_cost_usd`
  by the cache-write premium. Models registered without a cache-write
  price, or with one below the input price, are priced as before.
- `max_wall_clock_s` in
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  is now one clock across a run’s stages. A stage that keeps its own
  trace (a document of
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  read in turn,
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  a judge) is held to the seconds the run has left instead of getting
  the whole limit again, and a stage that starts with none left has its
  first request refused. Its refusal message and its printed governor
  give the remainder as a remainder and name the run’s limit. Each item
  of a parallel batch is held to the seconds the run has left when the
  item starts, so an item that starts after the run’s time is up is
  refused with stop reason “wall_clock” and the run is marked stopped;
  before, batch items ran with no time limit. A batch called when the
  run’s time is already up runs one at a time, where the run’s own check
  refuses it. Runs without a time limit are unchanged; run
  configurations from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  set 1800 seconds by default, so their parallel batches now stop at
  that limit.
- A judge’s governor combined with the run’s now keeps the lower
  `max_wall_clock_s` and `max_steps` of the two; before, a time or step
  limit set only on the judge’s governor was dropped and the run’s
  larger limit won. The same holds for the tool loop’s combined
  governor.
- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md):
  input tokens the provider served from its prompt cache are now
  counted. ellmer reports them apart from the input count, and
  `ellmer_usage()` left them out of the usage, the cost and the spending
  limit, so a 10,000 token prompt with 9,800 cached tokens was recorded
  as
  200. `usage$input` now includes them and `usage$cached_input` records
       them, as the built-in client does, so a registered
       `cached_input_usd` applies and the input price applies when none
       is set. Recorded input tokens and costs for ellmer runs that hit
       a provider cache are higher than before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
  a failed request that may have been billed is no longer recorded as
  zero tokens. A call that fails after a timeout or any transport error
  not known to come before sending, and a 200 reply whose body is not
  JSON, is charged the prompt’s token count (marked counted or
  estimated), so `max_cost_usd` and
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  see it. Each further attempt of the same call that may have been
  billed is charged one more prompt, including a timeout followed by a
  successful retry, whose usage is then marked counted or estimated and
  no longer reported. Errors that come before the request is sent (the
  host did not resolve, no connection was made, the TLS handshake
  failed) and refusals the provider answered stay at zero. Results gain
  `maybe_billed_attempts`, the number of attempts that may have been
  billed. Recorded input tokens, costs and cap totals rise for such
  calls and never fall.
- `hr_call(schema = )` and
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md):
  a JSON Schema whose `required` or `enum` is a one-element R vector,
  such as `required = "path"`, is now sent with JSON arrays, as are the
  values of `dependentRequired` and a `type` naming several types. They
  were sent as bare strings, which providers refuse with a 400 on every
  call. Schemas written with
  [`list()`](https://rdrr.io/r/base/list.html) are sent as before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md):
  `supports_temperature` alone now decides whether a request carries a
  temperature, so a reasoning model registered with
  `reasoning = TRUE, supports_temperature = TRUE` is sent the
  temperature asked for.
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  record `supports_temperature = FALSE` when a model is made a reasoning
  model and the flag is not given, and a model that already is a
  reasoning model keeps the flag it has, whether or not its limits are
  given again, so registrations that leave the flag out and all built-in
  models send what they sent before;
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
  and
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  show FALSE for such a registration where they showed TRUE. A
  temperature given in the call and dropped because the model takes none
  is now warned about once per model in a session (class
  `hr_temperature_dropped`); the session default from
  `hr_options("temperature")` is still dropped quietly. The package’s
  own steps that ask for temperature 0 do not raise it. A recording made
  for a reasoning model registered as taking a temperature, before this
  change, does not match a replayed call that gives a temperature.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  no longer stops with “no ‘restart’ ‘muffleWarning’ found” when its
  governor refuses a request part-way. The probe ends there and returns
  what it measured and spent, and the `hr_budget_refused` condition is
  still signalled for a caller that handles it. A probe that used to end
  in this error now returns a result.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  no longer scores a refused request as a recall failure. The
  interrupted length is not scored (`correct` is `NA` for the refused
  request), `stopped_at` stays `NA`, and the result gains `stop_reason`
  (“recall”, “budget”, “limit” or “complete”), `refused_at`,
  `refused_by` and `refusal`. “budget” is a refusal by the `max_usd`
  spending limit (including a session `reserve_usd` held back from it);
  “limit” is a refusal by another limit the probe’s governor takes from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  (`allowed_models`, `max_tokens_total`, `max_output_tokens` or
  `reserve_calls`). `refused_by` names the limit as the governor names
  it (“cost”, “model”, “tokens”, “output” or “calls”) and `refusal`
  holds the governor’s message. The effective window is then the longest
  length that ran in full, a lower bound that
  [`print()`](https://rdrr.io/r/base/print.html) shows as “at least” and
  that `register = TRUE` stores; nothing is stored when no length ran in
  full. [`print()`](https://rdrr.io/r/base/print.html) shows the
  interrupted length as not scored, says the probe was stopped by a
  limit and not by recall, advises raising `max_usd` only for a spending
  refusal, and for any other limit names it and gives the governor’s
  message. Results of probes that are not refused do not change.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  now prices its up-front estimate for a model registered with
  `reasoning = TRUE` at the output cap such a request is sent with and
  the governor counts (`hr_options("reasoning_floor")`, 2048 tokens
  unless set, within the model’s output limit), where it used to assume
  32 tokens. The default estimate for a reasoning model is therefore
  higher, and a `max_usd` that used to pass the check and then be
  refused mid-probe is now refused before any request with
  `hr_probe_over_budget`. Other models are priced as before.
- With `hr_options(mask_secrets = TRUE)`, a key or credential value is
  now masked in text that holds a byte that is not valid UTF-8, such as
  raw output from
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md).
  Before, one stray byte left the whole string unmasked, and a vector
  that mixed such a string with one holding a key stopped with an error.
  In a string where something was masked, a stray byte is shown as its
  hex code, such as `<ff>`, and text that is valid UTF-8 keeps its bytes
  in any locale. When nothing in the text is masked, it is returned
  exactly as given.
- `hr_store_runs(since = )` now reads the time of day in a string such
  as `"2026-11-30T10:00:00Z"`, the form the store writes, and applies a
  numeric offset such as `+02:00`. Before, the time was dropped and
  every run of that day was listed, so such a string now lists fewer
  runs. A string that is not a date or a date and time in full, such as
  `"2026-11-30 garbage"` or `"2026-02-30"`, is refused with
  `gr_bad_setting` and no longer read as its date.
- [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  on a run read back with
  [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  or
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  now gives `NA` where a signal’s `value` or `item_id` was missing.
  Before, it gave the text `"NULL"`, and a character signal whose only
  value was `NA` lost its row. The `signals` table of a database store
  written from such a run is corrected the same way.

#### Benchmarks, experiments and gates

- hr_experiment() no longer stops with “missing value where TRUE/FALSE
  needed” when a run reports a cost of NA. A cost that is NA, not a
  finite number or negative is recorded as NA and counted toward
  `max_usd` as `run_usd`, the most the run can have cost. With `max_usd`
  set and no `run_usd` the experiment stops there and starts no further
  run until `run_usd` is given; without `max_usd` it counts as 0. A
  warning of class `hr_experiment_unknown_spend` and the new
  `spend_unknown` attribute say how many runs were affected, the
  `spent_usd` attribute is what the budget counted, and a restart counts
  the runs already written by the same rule. A runner that returns no
  `spent_usd` still counts as 0, and results for runners that report
  their cost are unchanged.
- hr_experiment() now starts a new line before writing a record when
  results.jsonl ends in a line cut off by a crash. Before, the first run
  after a restart was glued to the fragment, left out by
  hr_experiment_read(), missing from the budget, and run and paid for
  again on the next call. hr_experiment_read() also no longer stops with
  “invalid UTF-8” when the crash cut the line inside a multi-byte
  character: the fragment is left out with the usual
  `hr_experiment_partial_line` warning.
- hr_experiment() now records a hash of each task in experiment.json
  (`task_hashes`) and by default refuses a restart whose task of the
  same id has other content (class `hr_experiment_changed`), so arms are
  no longer paired across two versions of one task. The new argument
  `tasks_changed` (“error” by default, “warning” with class
  `hr_experiment_task_changed`, or “ignore”) relaxes the check, and
  ag_calibrate() and gr_route_calibrate() take the same argument and
  pass it on; ag_calibrate() shows that warning although it hides the
  experiments’ other warnings. A task that has its own `hash` field is
  recorded under that. Tasks from ag_task() and gr_reading_tasks() now
  carry such a `hash`, which does not depend on where the repository or
  the document folder sits: for ag_task() it covers the prompt, tests,
  ref name, id, cluster, protected paths, hidden files, tags, family,
  size and the `replaced` setting, and for gr_reading_tasks() the
  question, answers, quote, kind, the set’s name and version, the
  document’s name and the content of the document file. So a calibration
  or experiment resumes after the repository was moved or cloned again
  or the document folder moved, and is refused when the prompt, the
  tests, a question or a document changed. The hash of an ag_task() is
  made when the task is built, so a task edited by hand afterwards keeps
  the old one, and the commit that `ref` points at is not part of it.
  This changes a default result: a restart with tasks of your own making
  that hold other content under the same ids (another path, say), which
  ran before, is now refused. Values a function in a task has captured,
  the contents of an environment and attributes are not part of the
  hash. An experiment written by an earlier version has its task hashes
  recorded at the next call and checked from then on.
- hr_arm() now hashes the values its run function reads from the
  environments around the one it was made in, out to the workspace, and
  follows helper functions of yours into what they read. An arm built by
  a factory that reads a global prompt, or one that reads it through a
  helper, has a new hash when the prompt changes. A value the code
  assigns with `<<-` (a counter, a log, a cache) is state and is not
  hashed, so using a helper before building the arm does not change the
  hash. The hash of an arm of that kind differs from the one an earlier
  version gave it: a stored hr_experiment() folder or frozen
  hr_drift_check() baseline with such an arm is refused as changed and
  needs a new arm name or a new folder; arms that read nothing from
  outside keep their hash. Step fingerprints and hr_sweep() arm records
  use the same lookup, so a step cache or sweep record keyed on the old
  fingerprint of such a function will not match.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  now stops with an error of class `hr_judge_revalidate_incomplete`, and
  makes no record, when the governor refuses a judge request or a
  request fails without a reply (an empty reply and a response too long
  for the model count as failed requests). Before, the items the judge
  never saw counted as items it did not pass, so a run cut short by a
  call limit could report a high specificity for a judge that had graded
  no negative item. The condition gives the reason, the item it stopped
  at and how many items were judged, carries the judge’s trace, and for
  a failed request says to take out an item that fails every time. A
  reply that arrives and is not a valid verdict still counts as not
  passed and does not stop the run. Results for a run in which every
  request got a reply are unchanged.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  with a registration from
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  now refuses, with `hr_registration_mismatch`, a table that no longer
  holds every item the benchmark ran, or that scores fewer items than
  the registered design. Before, a benchmark cut down to chosen items
  after scoring kept its reference hash and could pass a margin the
  whole benchmark fails. Leaving out an arm, or the rows of a split that
  is not evidence, is still allowed: the test rows of a benchmark run on
  `split = c("dev", "test")` are reported as before. The new argument
  `registered_items = "note"` reports a refused table anyway and says in
  a note that the verdicts are not the registered test; the default,
  `"require"`, refuses it. A table with no traces is checked by its item
  count only. Default results change only for such tables: a report of a
  whole benchmark is the same.
- [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  now records each item’s split in the `meta` of the run’s trace, next
  to the item and its cluster, and
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  keeps it.
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  uses it to tell an item that is not evidence from one removed after
  scoring. A benchmark saved by an older version records no split, so
  under a registration every item its traces name is counted: report it
  whole, or pass `registered_items = "note"`. No scores or verdicts
  change.
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  lists the `registered_items` argument of
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  in the evaluate stage with the status “untested”: the default is a
  rule that fails closed, not a tuned value. The table now has 273 rows.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer refuses an experiment whose first run started in the same
  clock second as the proposal was registered. A `started` stamp with no
  fraction of a second, as
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  writes it, is compared with the second of registration, and so is a
  number or date-time with no fractional part; text with a written
  fraction, even `.000`, is compared exactly.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer passes a proposal on an interval narrower than its clusters
  can support. When the difference between the arms does not vary
  between clusters, typically because both arms pass every task, it uses
  an exact Clopper-Pearson bound that depends on the number of clusters
  (`interval` is `"exact"`). Otherwise the half-width of the t interval
  is never less than that bound’s (`interval` is `"t, widened"`), so one
  differing task no longer passes on fewer clusters than none. Default
  results change: at `conf = 0.95` a result whose estimate is not above
  zero needs at least 36 clusters for a margin of 0.10 and 72 for a
  margin of 0.05, where 2 tasks used to pass, and the floor can also
  widen the interval of ordinary results with several seeds a task. The
  new argument `min_width = "none"` keeps the plain t interval and the
  gate notes when the floor would have been wider; a result with no
  variation uses the exact bound either way. The gate example in
  [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
  now uses 30 held-out tasks, since its 20 no longer pass at a margin of
  0.15.
- [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
  now bounds a threshold with no error among clustered items on its
  clusters, not its items (`ucb = 1 - delta^(1 / G)` for `G` clusters),
  so such a threshold passes only with at least `n_min` clusters behind
  it. For `risk = "error_among_accepted"` the sequence of tests starts
  at the strictest threshold that has `n_min` items in at least `n_min`
  clusters, when one exists. A threshold that passes on items all in one
  cluster leaves the record advisory, with a `gate:` reason. Default
  results change for calibration sets with several items a document; a
  set with one item a cluster is unchanged. The new argument
  `zero_errors = "items"` keeps the earlier bound and start and notes it
  in the record. The gate records `zero_errors`, and its `path` gains a
  `clusters` column.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  now refuses, with an error of class `hr_gate_started_unreadable`, runs
  whose `started` time is present but cannot be read, and reads a
  numeric `started` as seconds since 1970 in UTC; before, such runs
  skipped the check that they were made after the proposal was
  registered. Runs with no start time are still decided, but the gate
  says so in the new `registration_checked`, `runs_unstamped` and
  `notes`, [`print()`](https://rdrr.io/r/base/print.html) shows the
  note, and
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  carries `registration_checked` into the signature. A proposal whose
  `registered_at` cannot be read is refused.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer counts a run of unknown cost as free in silence. A
  `spent_usd` that is missing, not finite or negative, or a table with
  no `spent_usd` column, is left out of `spent_usd` and of the cost per
  run; the known spend is still held against the proposal’s `max_usd`,
  and the gate says what it could not check in the new `budget_checked`,
  `spend_unknown` and `notes`.
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  carries `budget_checked` into the signature and prints a note when it
  is `FALSE`. Default results change: with `cost_test = TRUE` (the
  [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  default) a gate with such a run in either arm now fails, with the
  reason that the cost per run is not known for every run, where it
  could pass on the remaining runs; a negative `spent_usd` no longer
  lowers the spend held against `max_usd`; an infinite `spent_usd` is
  still refused as over budget; a `spent_usd` held as a factor is read
  by its labels, and a logical or list column counts as unknown; and
  `cost` is `NA`, not `NaN`, for an arm with no known cost.

#### Context strategies and the run report

- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  and
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  now count the model calls a context strategy makes of its own during a
  replay. The prompts of these requests are in `total_tokens`, they are
  priced into `usd` (prompt at the input price, reply at the output
  price, nothing read from the cache), and they are shown in the new
  columns `summary_requests` and `summary_tokens`; the `summary`
  attribute of a replay also gains `request_tokens`,
  `summary_output_tokens` and `summary_usd`. The new argument
  `summary_output_tokens` of
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
  which comes after `...` and must be given by its full name, sets the
  reply length to assume for each such request; by default it is the
  length of the mock client’s own reply. These requests count against
  the session limits of
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  over the whole replay (`max_calls`, 400 by default,
  `max_tokens_total`, `max_output_tokens`, `allowed_models`); when one
  of them is refused, the replay stops with an error that names the
  limit and the step, where it would otherwise go on without summaries
  and cost a strategy that had stopped compacting. Default results
  change for strategies that write summaries, such as
  `"clear_then_summary"`: their `total_tokens` and `usd` are higher than
  before, and a replay that needs more such requests than `max_calls`
  allows is now an error. Other strategies are unchanged.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"clear_then_summary"` now decides the trigger once, on the
  messages it is given. Before, when clearing tool outputs brought the
  messages under `trigger` but not under `keep`, it stopped without a
  summary and without recording it. It now folds the oldest messages, or
  records a `summary_skipped` event with the reason. Default results
  change: a summary request is made in cases where none was made before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"clear_then_summary"` no longer uses a summary that was cut off
  at the output cap or that is no shorter than the messages it would
  replace. It keeps the cleared messages and records a `summary_skipped`
  event with the reason. The new argument `summary_max_output` caps the
  summary request; the default, `NULL`, is the client’s own cap. Default
  results change only where such a summary was used before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"state_snapshot"` no longer treats every later call on the same
  path as replacing an earlier result, and no longer takes any tool with
  “test” in its name for a test run. A result is stale only when the
  same call (same tool, same arguments) is made again, or when a tool
  named in the new `write_tools` argument (default `edit` and `create`)
  changes the same file. Test tools are named in the new `test_tools`
  argument (default `run_tests`), and a test run is stale only when the
  same test run came later. Default results change: two reads of one
  file with different arguments are both kept, and so are two test runs
  with different arguments, so a failure in one test file is no longer
  hidden by a later run of another.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"state_snapshot"` now quotes the last test result as it was
  before clearing, not the stub that replaced it. When the result was
  already cleared at an earlier request, the line is carried over from
  the snapshot written then, or says that the result was cleared and the
  tests should be run again.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  with `text = "none"` no longer miscounts a run whose owner, `run_by`,
  `approved_by` or gateway host has the same name as a step kind, a
  label, a model, an event type or a tool status. Before, an owner named
  “local” made every local step count as a request and removed the event
  sections, and an owner named as the model made the cost unknown. The
  kind and model of each step are now kept as recorded, and the `model`
  and `served_model` rows of a request’s parameter table are no longer
  withheld. A label is kept when the whole of it equals a withheld
  value, and still has the value replaced when it only contains it
  (“draft for Annabel” shows as “draft for \[withheld\]”). The type of a
  typed event is kept, and so is a tool call’s status that equals a
  withheld value. Errors, reasons, other event details and other
  parameter values are withheld as before. Default reports of such runs
  change.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reads the arm, item and run of a trace from `meta$recipe`, `meta$item`
  and `meta$run` by their exact names. A trace whose meta holds
  `recipes`, `items` or `runs`, such as the combined trace of
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
  is now listed under “No arm recorded” and no longer under an arm it
  never recorded. Default reports of several traces change for such
  traces.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  with `text = "none"` now withholds actor names, folders, addresses and
  hosts of any length. Before, a value shorter than four characters,
  such as “Ann” or “ci”, was left on the page when an error quoted it. A
  value is still replaced only as a whole word, so “Ann” is left alone
  in “Annual”, and a value with no letter or digit in it, such as the
  folder “/” or an empty name, is not replaced. Default reports change
  for runs with such short names.

#### Documents

- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  with `hidden_text = "drop"` no longer deletes a visible copy of words
  that are also hidden in a PDF. A hidden run is removed only where it
  can be told apart from visible copies, by whole words and by the words
  beside it; otherwise it stays in the text and is reported with
  `removed = FALSE`.
- The `page_numbers` cleaner, part of the default preset, no longer
  deletes a line that is only a number and a full stop (“12.”, “2019.”)
  unless it is the first or last line of a known page, as in a PDF or
  with `.pages` given to
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md).
  Text with no pages (inline text, txt, md, html, docx) keeps such
  lines, so default results of
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  and
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)
  change. The new cleaner option `page_number_stop = "always"` gives the
  earlier rule; a value that is neither `"page_edge"` nor `"always"`
  warns and uses the default. A cleaner that works block by block now
  finds `opts$.index`, the position of its block.
- `hidden_text` no longer treats HTML marked `aria-hidden="true"` as
  hidden from sight. Such text is shown on the page: it is still
  reported as `html_aria_hidden`, but `"drop"` never removes it
  (`removed = FALSE`), and the `gr_hidden_text` warning says so. An
  element that is also hidden by its own attribute or style is reported
  as hidden and removed, and a hidden element inside an `aria-hidden`
  one is reported and removed on its own.
- The `captions` cleaner (presets `academic` and `legacy`) no longer
  deletes a wrapped body line that happens to begin with “Table 2).” or
  “Figure 3.”. A line is a caption only where one can start: at the
  start of its block, after a blank line, after another caption or after
  a line that ends a sentence, and a label closed by a bracket that was
  opened earlier in the block is kept. A caption directly under a line
  that does not end a sentence is now kept.
- The `headers_footers` cleaner (preset `scan`), on text with no pages
  and no form feeds, no longer deletes a short line because it repeats
  as a paragraph of its own, such as a repeated “Yes” answer or a
  “Methods” sub-heading. By default it now takes a repeated line only as
  the first or last line of a block of two or more lines. The new
  cleaner option `header_no_pages` chooses `"attached"` (the default),
  `"edges"` (the earlier rule) or `"off"`; another value warns and uses
  the default. Results with the `scan` preset on text without pages
  change; text with pages is read as before.
- When OCR runs on a PDF page and returns no text,
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now keeps the page’s text layer, no longer marks the page as read by
  OCR, and lists it in `stats$unread_pages` when it has no text at all.
  Before, the empty result replaced the text layer and the page counted
  as read.
- The `agentic` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  no longer records chunks the model was not shown. A `read_section` or
  `read_chunk` result longer than one tool result used to be cut after
  every chunk had been counted in `notes$chunks_read`, `chunks_used` and
  the evidence table, so a citation of a chunk the model never saw
  passed the check. Now a result holds only whole chunks, only those are
  recorded, and it ends with a line naming the chunks left out so the
  model can read them one at a time with `read_chunk`. A chunk longer
  than one result is shown from its start, is listed in the new
  `notes$chunks_cut`, has only the part shown as its evidence, and makes
  the answer partial. The length of one result is the new setting
  `max_tool_result_chars` (default 8000 characters, as before); a value
  below 1, above the largest integer or not a number is refused. Default
  results change only for runs where a tool result was longer than 8000
  characters.
- The `preview` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  now gives each passage a section skim extracts to the chunk that holds
  it, in the answer prompt, the evidence table and `chunks_used`. It
  used to give every passage to the first chunk of the section, so a
  citation could point at a chunk that does not hold the sentence. A
  reply with passages from several chunks becomes several evidence rows,
  each with its own chunk. A passage no single chunk holds (a
  paraphrase, or one that runs across two chunks) is shown under the
  chunk range of the section, counts all of those chunks as used, and is
  counted in the new `notes$skim_unlocated`. The evidence table has a
  new column `chunks` for skimmed passages: the chunk that holds the
  passage, or the range of the section (such as “2-4”) when no single
  chunk does. Default results change for documents with a skimmed
  section of more than one chunk.
- The `preview` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  now sizes a skimmed section for the model the skim is sent to. With a
  `skim_model` whose context window is smaller than that of the
  answering model, an oversized section was refused whole before it was
  sent and no part of it reached a model. It is now cut to fit, the cut
  is counted in `notes$tokens_truncated` and the answer is marked
  partial. Results are unchanged when `skim_model` is unset or has at
  least as much room.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with `fusion = "rrf"` (the `retrieve` and `iterative` readers) now
  follows reciprocal rank fusion as published: a chunk that shares no
  word with the question gets nothing from the BM25 ranking. Before,
  every unmatched chunk tied just below the last match and scored almost
  like the best one, so the word ranking barely moved the order.
  Rankings and evidence scores under `fusion = "rrf"` change; the
  default fusion is unchanged.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the `refine` reader and `refine_state = "ledger"` now reads edits
  in the forms models commonly wrap them in (a bullet or list number,
  markdown emphasis around the keyword or the line, `REPLACE 3 - text`,
  `DROP 1 and 2`, `DROP 1-3`) and keeps a finding’s own markdown word
  for word. A reply from which no edit took effect and that does not say
  NONE is counted as a failed call: the chunk is not counted as visited
  and the answer is marked partial, where before it came back as a clean
  NOT_IN_DOCUMENT. The notes gain `ledger_unparsed_lines` and
  `ledger_ignored_edits`. The default `refine_state` is unchanged.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with `restate = "window"` now repeats the question once the excerpts
  pass the effective window recorded for the model
  (`hr_register_model(effective_window = )`, or
  `hr_probe_window(register = TRUE)`), read when the request is built. A
  model with none recorded keeps the fixed 50,000 tokens, so results
  change only for models that have a recorded effective window.
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  now gives the `gr_window_unmeasured` warning only for a model with no
  effective window recorded (the spec’s model, or the `model` option
  when the spec names none), and the warning’s text says so. Default
  results are unchanged, since the default is `restate = "auto"`.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  no longer proposes a cut-off across a length range it did not measure.
  When no document of the reading set falls in a bucket and longer
  buckets were measured, the proposal stops at the last bucket measured
  below the gap (0 when the shortest bucket is the empty one),
  `proposal$gap_at` names the empty bucket, the printed calibration says
  so and a warning of class `gr_route_bucket_gap` is raised. This
  changes the proposed cut-off for sets with such a gap under the
  default `buckets`, including sets of long documents only, which now
  get a cut-off of 0. Empty buckets past the longest document are not a
  gap. The table’s `documents` column now counts distinct documents, not
  questions. The help also now says that the routes compared are plain
  readers at the default segmentation, which is not exactly what
  automatic routing switches between.
- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  with `samples` above 1 and `sample_rule = "majority"` now needs a
  decision from more than half of all the draws sent. A draw that could
  not be read counts toward the total and toward no decision. One
  readable exclusion among failed draws, a tie, or the largest group
  short of half is now “unclear” for a person. Results under the default
  `sample_rule = "include_if_any"` and under `"k_of_n"` do not change.
- [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  can form a sheet it returned again under another rule. It used to stop
  with an error about the `consensus` column, because `consensus_from`
  was read in its place. A consensus formed earlier is not read as an
  adjudicator’s rulings; only rows marked “adjudicated” are. Rulings
  given in `human_decision` on a sheet with no `consensus` column are
  copied to a `consensus` column of the result, so forming again under
  any rule gives what forming the first sheet under that rule does.
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  now names, in a new `unknown_fields` column of its table (after
  `n_unverified`), the fields whose empty cell is unknown and not a
  finding: a value was given that could not be read as the field’s type,
  or a request failed and the field may sit in the part that was not
  read.
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  leaves those cells out as unknown without needing
  `keep_answers = TRUE`; it used to count them as “not reported”.
  Agreement figures change for default extractions that had an
  unreadable value or a failed request. A
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result with neither the column nor its answers, such as one made by an
  earlier version, gets a note saying how many empty cells sit in rows
  whose `n_unverified` is above zero or missing. A plain data frame can
  carry an `unknown_fields` column too (field names separated by
  commas). `unknown_fields` is now a reserved name:
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  refuses a field called that.
- [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  no longer drops a held-out seed because another export of the same
  paper (`duplicate_of`) was left off `held_out`. A paper is held out
  when any of its rows is named, and it is counted once. A paper held
  out in one copy and marked `used_to_build` in another is refused.
  Recall changes only for seed sets with copies and a `held_out` that
  names some rows of a paper.
- A quotation that stops in the middle of a number no longer verifies
  when the number carries on with a middle-dot decimal (“3·5”, also the
  dot and bullet operators), an apostrophe thousands mark (“3’500”), an
  exponent (“10^6”, “10 ^ 6”, “10^(6)”, “10\*\*6”), a multiplication
  sign (“5 x 10”), a slash or a division sign (“5/100”).
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  and the quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  reported such a quotation as exact and certified the cut-off value.
  Default results change: these quotations are now unverified, which
  also refuses “120” quoted from “120/80”. The quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  also refuses a number cut off before a scale word (“5” from “5
  million”, “5 thousand”, “5 Mio.”, “5 bn”) for an integer or number
  field, even when the value certified is another whole number in the
  same quotation, so under `require_quote = TRUE` such a value is
  dropped;
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  still accepts those words as a quotation, and a string field still
  accepts them. One form is unchanged: a figure before an ASCII space
  and three more digits (“3 500”) is still read as a whole number, since
  it is as often two numbers.
- An elided quotation (“…”) no longer verifies when the words it leaves
  out within one sentence hold a word that turns the sentence to another
  subject or the opposite claim: “but”, “however”, “although”,
  “whereas”, “while”, “except”, “unlike”, “rather”, “instead”, “versus”,
  “only”, “compared”, “yet”, “despite”, “albeit”, “in contrast”, “on the
  other hand”, “nevertheless”, “conversely”, “otherwise” and the like,
  with the usual equivalents in French, Spanish, Portuguese, Italian,
  German and Dutch. “Mortality fell … in the treatment arm” was verified
  as exact from “Mortality fell in the placebo arm but it rose in the
  treatment arm.” This applies to
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  and to the quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
  Default results change, and the check fails closed: a short word of
  one language can refuse an honest elision in another (the unit “mA”
  reads as the Italian “ma”). A clause joined by a bare “and” or a
  comma, and markers not in the list (“in spite of”, “notwithstanding”),
  are still not detected.
- [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md):
  `evidence_verified` is now the share of the quotations an answer cites
  that are found, and the new `evidence_checked` says how many were
  checked. A span that is a chunk’s own answer and not a quotation (what
  `map_reduce`, `refine` and `hierarchical` cite) is no longer counted
  as a quotation that failed, so the share is `NA` for those readers
  where it was near 0. A reader’s own passage is compared whole, a
  quotation its reader refused for an extracted value stays not found,
  and a span is checked against the text its reader recorded for it
  where there is one, otherwise against the document as
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  reads it by default. `answer.json` gains `evidence_spans` and
  `evidence_checked`. Results change: earlier `evidence_verified`
  figures are not comparable with new ones, and the share should be
  compared between arms only where both have spans checked.

### Monitoring: what a run changed and decided

- A compaction event now lists every message the strategy changed: its
  place, role, source, call id, tokens, the SHA-256 of its text, and
  whether it was removed, cut to a stub or folded into a summary. It
  also names the last request recorded before it, whose prompt held them
  in full.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  returns the same `changes`. New
  [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
  reads the text back from the stored prompts, and says why when it
  cannot. A store with `content = "none"` keeps only the counts.

- An agent run records the settings it starts with as `setup` events,
  one per setting, before its first request: the model, effort, loop,
  tools, context strategy, verifier, repair rounds, the sandbox it
  resolved and every budget cap. Each says where its value came from (an
  argument, the configuration, a chosen profile, an overlay, the run
  profile or the default).
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  lists them, as the person’s choice or the harness’s, and the report
  opens with a “Run setup” section.

- Each round of the test gate is a `repair` event: its start, when
  failures go back to the model, and its result, with the counts of
  tests failed and passed. A run of the hidden tests is marked as one;
  its counts stay on the trace. Keeping the best attempt is a repair
  event and a decision too. The report has a “Repair rounds” section.

- A run that does not pass says why, finely: `failure_kind` in its
  result, in result.json and in its metrics, such as `"no_patch"`,
  `"tests_failed:visible"`, `"tests_failed:hidden_only"` (the visible
  tests passed), `"tests_failed:never_ran"`, `"cap:max_usd"` or
  `"guard:repeat"`.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes it on, and
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  uses a runner’s `failure_kind` where it gives one, and the status as
  before where it does not.

- Tests run as a command through `bash`, such as
  `Rscript -e 'testthat::test_dir("tests/testthat")'`, now count as
  tests run. `"tests_failed:never_ran"` means no test ran by any route,
  and a run that tested only through `bash`, never with `run_tests`, is
  the new `"tests_failed:bash_only"`. Before, both were `never_ran`, and
  every failed run of a tool set without `run_tests` read as one that
  never tested.

- New setting `oversight.self_confidence` (off by default) asks the
  model to end its final message with “Confidence: N/5”, how likely it
  thinks its change is to pass the tests. The run records the value as
  the signal `ag.self_confidence`, with the run’s outcome, and as
  `self_confidence` in result.json, or the signal
  `ag.self_confidence_missing` when the line is absent. Nothing acts on
  it: calibrate it with
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  first. Off, requests and configuration hashes are as before; each run
  records the setting as a setup event.

- `hr_trace_html(timeline = TRUE)` adds a timeline to a trace’s report:
  the run’s steps from left to right, a bar for each request (taller for
  more tokens), a row of marks for each type of event recorded (tool
  calls, compaction, guards, run setup, repair rounds) and the cost so
  far. It is static inline SVG with no script, and off by default, so a
  report is as before unless asked.

- A sixth diagram, the coding-agent loop, is built from the code like
  the others and opens
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  the seven steps of a turn and the terminal state each can end in.

### Modules

- Module contract 0.4: a module may carry a card.
  [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)
  says what a module is for, when it acts, whether it changes requests
  or makes extra calls, the typed events it records and the setting that
  switches it.
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  takes it as `card`,
  [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
  reads it back and
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  lists it in a `card` column before `version`. The conformance check
  adds three rules for a carded module, and
  [`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md)
  checks that a module records the events its card declares, with it on
  and not with it off. The built-in context strategies carry cards. A
  module registered with
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
  and every conformance report, now says contract 0.4.

- Every built-in tool, verifier and loop now carries a card, as the
  context strategies did: the six tools of the default catalog, the
  `tests` verifier and the `react_min` loop are on by default, and the
  rest say which setting switches them on. New
  [`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md)
  attaches a card to a module that is already registered, for modules a
  layer registers through its own function.

- [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
  reads a trace by the cards: how often each carded module fired and
  where.
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  gains `modules` (the same for each run), `fill` (how full the agent’s
  requests were against `context.max_tokens`) and `duplicate_share` (the
  share of tool-result tokens that repeated an earlier result).

- A printed
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  has a “Modules on:” line: every module with a card that its settings
  switch on, by kind, whatever switched it. A card takes
  `switch_values`, the values of its switch at which the module is on,
  for a switch that does not simply name it (a tool is on in the tool
  sets that hold it); `"*"` means any value that is not empty.
  `requires` names other settings that must be set too.

- New
  [`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
  draws every registered module as an SVG, kind by kind: on, off, carded
  with no switch, or with no card, under a configuration or by each
  card’s default, with the events each records.

### Cost

- New
  [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)
  lays out the requests a trace recorded, in order: each prompt, when it
  was sent, how long it took and the tokens the provider reported,
  cached ones among them.
- New
  [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  replays those requests against a prefix cache with a time to live, a
  minimum prefix and the breakpoints you choose, and prices each
  request: tokens read from the cache, written to it and sent plain. It
  makes no model calls.
  [`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md)
  sets the simulation beside what the provider reported, so you can
  judge it before using its figures.

### Context strategies, offline

- New
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  replays a recorded run under another context strategy without calling
  a model. It undoes the run’s own compaction, applies the strategy at
  each request as the agent loop does, and reports the tokens each
  request would send and whether strings you plant (an id, a constraint,
  an early result) were still there. With prices it also gives the cost
  under a prefix cache.
- New
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  puts several strategies side by side on one run. A strategy that asks
  a model for summaries is replayed only with a mock client.

### Coding agent: what a run did

- New
  [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  reads one run’s trace and reports what it did: compactions and how
  much of what they cut was mentioned again later (an upper bound),
  repeated tool results and calls, the largest turns, whether the run
  neared its budget, streaks of failed calls or test runs, and three
  surprises: a visible repair round that passed fewer tests than an
  earlier one, the same call failing twice in a row, and a final reply
  that claims success when the last visible test run did not pass. It
  reads only visible test results and calls no model.
- New
  [`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
  builds, from a run’s trace, the brief a fresh start could begin from:
  the task and constraints word for word, the files changed so far (from
  a workspace’s git status when you give one), the last test result the
  model was shown, one line per test round, and the open questions.
  Hidden test output never goes in.
- Fixed:
  [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  of a run started without `model` ended in error, because the run’s
  model was read from run.json by a partial name. It is now read by its
  exact name.
- The printed meaning of two terminal states is complete: `budget` names
  tokens among the caps, and `submitted` covers a model that stopped to
  ask questions.

### Coding agent: test runs, paths and context

- New
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  finds what a task’s hidden tests need that its prompt never states.
  Its interface check, free and run without a model, parses the code
  before and after the task’s solution for new functions and arguments
  the tests use. Given a client, a model review (one call per task,
  under `max_usd`) lists more, such as exact wording. `apply = "tag"`
  tags such tasks; `apply = "state"` writes the names the check found
  into the prompt. A model’s findings only tag.
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  runs the check on every mined task: `interface = "tag"` (the default),
  `"state"` or `"none"`.

- Tasks may carry `tags`: `ag_task(tags = )` and a task specification’s
  `tags`. A tag changes nothing about the run.
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  records a task’s tags, and
  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  gains `by_tag`, each arm’s results per tag, with a finding that gives
  each arm’s pass rate without the tagged tasks. The evaluate, harnessr,
  lifecycle and pkgload task sets tag 15 tasks whose hidden tests need a
  name the prompt never gives (`unstated_names`) or a sentence word for
  word (`exact_wording`). The prompts of 18 tasks in the evaluate,
  harnessr, lifecycle, pkgload and R6 sets now name the functions and
  arguments their tests use (`ag_task_set_review(apply = "state")`);
  their `unstated_names` tags are gone.

- A task with hidden tests now gets a repair round when its visible
  tests end in an error, such as a change that no longer parses, not
  only when they fail. It goes straight to the hidden tests when there
  are no visible tests or they ran past the time limit, since no repair
  changes either.

- The protected-path rule judges a path as the sandbox resolves it, so
  `/work/tests/x.R`, the workspace’s full name for it, or
  `././tests/x.R` is refused like `tests/x.R`. Before, only the plain
  relative name was.

- New
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  reads finished run folders and reports what went wrong inside them:
  tool errors, denied calls, protected files put back, test runs that
  could not run the tests, prompt caches lost after compaction, repeat
  views, and where the time and tokens went. It writes nothing.

- `run_tests` now runs the repository’s visible tests when the task’s
  own test command is aimed at hidden tests. Before, that command looked
  only for the hidden files, which are not in the workspace until the
  end, so the model got “No test files found” and never saw a test
  result. The repair gate had the same fault: it read that answer as an
  error, not a failure, so a task with hidden tests never had a repair
  round. Both now run the visible tests.

- The file tools take an absolute path that names the workspace, such as
  `/work/R/a.R` inside the container or the workspace’s folder on this
  machine, and read it as relative to the root. Other absolute paths are
  still refused.

- `view` with an empty path lists the root. A path of `/dev/null` is
  refused with a message that points to `create`, or to editing the
  file.

- A failed `edit` says when `old_text` differs from the file only in
  spaces, tabs or line ends, and otherwise shows up to three numbered
  lines closest to its first line, so the model need not view the file
  again.

- New setting `tools.view_unchanged`, off by default: when on, `view`
  asked again for the same lines of an unchanged file says so in one
  line instead of repeating them; asked a third time, it shows them.
  While at its default it leaves the configuration hash unchanged.

- Protected paths are read from the workspace root. A shell command that
  writes `t/DESCRIPTION`, `R/DESCRIPTION` or a file under `/tmp` is no
  longer denied as if it changed the package’s own `DESCRIPTION`; after
  `cd` to a folder outside the workspace, relative writes are outside it
  too. A path with `..`, a glob or a variable is still judged by name.

- New setting `safety.new_tests`, off by default and tighten-only: when
  a person turns it on, the model may create new test files named
  `tests/testthat/test-*.R`. Existing tests stay protected, as do helper
  and setup files. The model’s files run in the visible test rounds, are
  taken out before the hidden tests run and out of the patch, and are
  kept in the run folder under `own-tests/`; `result.json` and the
  report say the setting was on.
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  gains `new_tests`.

- [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  hides only the files under `tests/` that a task’s hidden test files
  can use: those tests, helper and setup files, their snapshots, and
  files whose name or folder the tests name. Other changed files, such
  as a generated record, stay as they were at the start, so the model’s
  workspace keeps them.

- New context strategy `"state_snapshot"`, opt-in through
  `context.strategy`: past the trigger it clears tool results a later
  call made stale (an earlier read of a file read or changed again, an
  earlier test run), then the oldest results if still needed, and adds
  one message stating the current state of each file and the last test
  run.

- The default `context.max_tokens` is now 240,000 (was 100,000), so at
  the default trigger share compaction starts near 168,000 tokens rather
  than 70,000, or at the model’s window less its reply if that is
  smaller. This changes the configuration hash of a default
  configuration, so the pinned reference configuration
  ([`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md))
  moved with it: results run against the old reference are not
  comparable with new ones.

### Effort for every model, and settings that now take effect

- harnessr now knows the current Claude models: their limits, their
  family, the reasoning efforts each takes and how each turns thinking
  off. They ship without prices; set those with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).
  A Claude id harnessr does not list is matched by its family’s pattern,
  with a warning that the limits are a guess. Before, every Claude id
  fell to the unknown model, which was taken for a non-reasoning one, so
  an effort asked of it was never sent.
- Two model registry fields, also columns of the models file and
  arguments of
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md):
  `effort_levels`, the efforts a model takes, and `thinking_off`, how it
  turns thinking off (`"disabled"`, `"between_tools"`, or `"none"` for a
  model that cannot). An effort a model does not take is refused with
  `gr_bad_setting` before a request is sent.
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  lists both.
- An effort asked of a model whose entry is only a guess, and that is
  not known to reason, is not sent; the first such call per model now
  warns with class `hr_effort_unsent`, naming the registration that
  fixes it. Before, it was dropped without a word.
- `"max"` is a known effort level, and the `model.effort` setting of
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes every level: `"none"`, `"minimal"`, `"low"`, `"medium"`,
  `"high"`, `"xhigh"` and `"max"`.
- `model.thinking = "off"` sends what the model takes to turn thinking
  off, and a run on a model that cannot stops before its first request
  (`ag_thinking_unsupported`). On a client of another API than the
  Messages API, `model.thinking` is not sent; the run now warns once
  (`ag_thinking_dropped`) and records it.
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  takes `effort` and `temperature`, sent with every request, and the
  `agentic` reader passes the read spec’s. Before, both were dropped.
  `gr_read_spec("agentic", premise = TRUE)` warns
  (`gr_read_premise_ignored`), since that reader does not use it.
- Model-calling segmenters in a reading recipe use the read spec’s model
  and temperature, as
  [`?gr_read_spec`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  says. Before, they used the client’s.
- [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md),
  which a run calls when its objective or rules pick a profile, kept
  your settings but dropped the overlay: settings the overlay made
  safer, and its caps, went back to their defaults. It now keeps the
  overlay, and refuses a profile that would loosen a tighten-only
  setting (`hr_loosened`). A configuration with no overlay keeps its
  hash.
- An overlay may change a cap but no longer switch one off
  (`hr_cap_off_refused`), and a run file may not hold `caps` or
  `overlay` in its `settings`, nor end up with any cap off. Only a
  person, in R, may switch a cap off.
- A model id with a gateway’s additions, such as `openai/gpt-5`,
  `anthropic/claude-opus-5-5`, `us.anthropic.claude-opus-5-5-v1:0` or
  `claude-opus-5-5@20261101`, is looked up by its bare id, which
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
  returns as `lookup_id`; the request still sends the id as given.
  Before, such ids fell to the unknown model. A registered entry matched
  this way warns, since a gateway may charge another price.
- Older Claude ids are matched by patterns with their own limits (Opus
  4.5 takes `"low"`, `"medium"` and `"high"`), and the catch-all Claude
  pattern asks for at most 4096 output tokens. GPT-5 chat ids
  (`gpt-5-chat-latest`) are no longer taken for reasoning models.
- A mock, script, backend or ellmer handler is handed the temperature an
  HTTP request would carry: the call’s, else the session’s, and none for
  a model that takes none. Cache and replay keys are unchanged.
- The Messages API sends no temperature; its requests now record the
  asked value as `params$unsent_temperature`, and their cache key leaves
  the temperature out.
- `hr_options(offline_only = TRUE)` refuses a request before the
  unpriced model warning, says how the option was set, and refuses
  embeddings requests too
  ([`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)’s
  `fallback` then decides).
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  reports the tokens it cut correctly; it used to count each line apart
  and overstate them.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)’s
  print names the shortest length it probed, and
  [`?hr_trace_event`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  lists all eight event types.
- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  refuses a `tools.extra` name that is not a registered tool
  (`gr_unknown_method`).
- A run with no model of its own is sized, and its profile chosen, for
  its client’s model. Before, it used `hr_options("model")`.
- An objective with no matching profile falls back to the reference
  configuration as before, but now warns once (`ag_profile_fallback`)
  and records it in the trace.
- `guards.continue_truncated = FALSE` now also stops the retry with a
  larger output cap: a cut reply ends the run as an error.
- The smallest `context.max_tokens` is 4000, the least the loop uses.
  Before, the setting took 2000 and the loop raised it to 4000 silently.
- `improve.mode` and `improve.propose_tools` take effect:
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  and
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  take a `config`, whose settings apply when `mode` or `allow_tools` is
  not given.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  reads a run’s start time with its UTC offset. Before, it read local
  times as UTC, so west of UTC it refused valid experiments and east of
  UTC it could admit runs started before the proposal.
- A testthat run whose output is coloured, as it is on GitHub Actions or
  in a terminal that asks for colour, is read correctly. Before, the
  colour codes hid the summary line, so a passing run was read as one
  that ended in an error.
- A test run that ends neither passed nor failed (it errored or timed
  out) now says, in its verdict, the last lines it printed, and a failed
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  pairing check says what each test round of its first failed run
  reported.
- run.json records the model’s prices; before, they were always missing.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  counts the documents of each cell; before, it counted their distinct
  lengths.
- A saved judge validation keeps its clustered intervals (field
  `clustered`), so they are part of `record_sha256`.
- The stage checks refuse a missing chunk, claim or study id, as their
  help says.
- An error names the harnessr function you called, or no call, instead
  of the internal helper that raised it, such as `registry_get()`;
  hidden-text warnings and stage errors name none.
- Help: `safety.network` lets a command ask for the network, but the
  container and seatbelt sandboxes still deny it; `safety.apply_patch`
  applies only a passed run’s patch; the scale profile’s container
  sandbox is a starting value, not a floor.
  [`?hr_register`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  and
  [`?hr_modules`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  list all twelve kinds of contract 0.3.

### Documentation

- The website has a map of harnessr: the main functions of each layer,
  grouped by what they do. Choosing one shows what it does, its
  arguments with their defaults, and links to its help page and the
  guide section that explains it, all read from the help pages when the
  site is built. The reference index still lists every function.

- New guide
  [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
  “What a run did”: one offline run read back with every reader. What it
  did (events and decisions), the report and its timeline, what it cost
  and what a prompt cache would have saved, what each module changed,
  another context strategy replayed offline, and why it failed.

- The README and
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  now show a coding-agent run and how to read a run back, beside the
  core and document examples, and open their guide lists with a table
  from goal to guide.
  [`vignette("articles")`](https://elkronos.github.io/harnessr/articles/articles.md)
  has the same table.

- The reference index has a group “What a run did” for the functions
  that read a recorded run;
  [`?harnessr`](https://elkronos.github.io/harnessr/reference/harnessr-package.md)
  gives each layer an example and has a section on seeing what a run
  did.

- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
  says why a run did not pass (the failure kinds), and covers hidden
  tests, the parts of
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
  [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
  questions and stated confidence.

- Corrections:
  [`?ag_run`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  names all five default caps, its example uses a client the run
  accepts, and its value lists `failure_kind`;
  [`?ag_report`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  says the page has no timeline and how to get one; the tighten-only
  table in
  [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
  gains `safety.new_tests`.

- Three new guides:
  [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
  (profiles, who sets what, caps and how to switch one off),
  [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
  (experiments, task sets, calibration and the path from findings to a
  signed change) and
  [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
  (policy, sandboxes, secrets, caps, unattended runs and the audit).

- Every guide was checked against the code and rewritten where it was
  wrong, stale or repeated another; examples run offline.

- [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
  gains “Where defaults come from”, which says how each default was
  chosen. Some defaults are provisional: a measurement study now under
  way will inform them, and any change will be announced here.

- Help pages and printed reports no longer cite papers: methods are
  named without authors or years, and the reference lists are gone.

- The request diagram in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows the checks made before a request is counted (tools a client
  cannot send, a credential in the request) and the `offline_only`
  refusal.

- The reference index groups experiments and proposals under their own
  heading and splits the coding agent into four.

### Changes found by looking at runs: findings, proposals, gates and drafts

- [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  reads an experiment’s runs, from its result, its table or its folder,
  and says per arm what they show: runs scored and passed, the pass
  rate, budget stops, errors, the mean and total cost, the tasks that
  passed under one seed and failed under another, the failure kinds, and
  the tasks no arm passed. It writes nothing.
- [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  registers a proposed change before it is tested: a contrast between
  two arms, the change, the hypothesis, the tasks it was found on and
  the most its test may spend. The proposal is hashed and time-stamped.
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  decides it on an experiment run after it was registered, on tasks it
  was not found on, within its budget: it refuses a changed proposal, an
  earlier run, a reused task and an overspent budget, each with its own
  error class. It passes when the lower end of the interval of the
  per-task difference (clustered by task cluster) is above minus the
  margin, and, when the contrast asks for it, the new arm cost less per
  run.
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  records the person who accepts a passed gate; a failed or altered gate
  cannot be signed, and a signature changes no setting.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  compares the latest window of runs with the one before it: the pass
  rate, the cost per run and the denials per run, each with an interval.
  Under `mode = "propose"` it drafts, for each drift, a hypothesis to
  test with
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md).
  It never applies a change; `"apply"` is refused.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  asks a model for one hypothesis and two arms, chosen from the settings
  and values it is given, and sizes the study itself with
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  from the margin and the measured rate at which runs disagree, prices
  it, and says whether it fits the tasks and the budget the caller
  fixed. It runs nothing.
- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  writes a proposed code change as a unified diff, with a record of what
  it is for, into a drafts folder; the repository is only read. A draft
  of a tool needs `allow_tools = TRUE` and a test file in the same
  patch.
- Two run configuration settings, both off: `improve.mode` (`"off"`,
  `"report"` or `"propose"`, with no value that applies a change) and
  `improve.propose_tools` (locked, so a model’s overlay cannot turn it
  on). A configuration hash leaves them out while they are at their
  defaults, so existing configurations keep their hashes.
- CONTRIBUTING.md gains the path a change found by looking at runs takes
  (propose, gate on held-out tasks, sign off) and a template for the
  NEWS entry of a changed default.

### Running the agent from scripts, auditing runs, and a macOS sandbox

- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  runs a coding-agent task described in a JSON run file: the repository,
  the task, the profile and settings of the run configuration, the
  client and the sandbox. The script
  `system.file("scripts", "harnessr-agent", package = "harnessr")` calls
  it and exits 0 when the run passed or was submitted, 1 when it ended
  any other way and 2 when it could not start. A run file cannot switch
  a cap off, and a field it does not know is refused.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  reads finished run folders and reports, per run, whether the value of
  a credential this session holds appears in what the run kept, and
  which canary markers appear in what the model wrote (it followed the
  planted instruction) or only in what it saw. It writes nothing and
  never prints a value.
- On macOS, a `"seatbelt"` sandbox: the copy workspace with each command
  run under `sandbox-exec`, with network use denied, writes outside the
  workspace denied and reads of the files that usually hold credentials
  denied
  ([`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md)
  shows the profile). It does not hide the rest of the machine, so like
  `"copy"` it is for offline clients only, and it is registered only
  where `sandbox-exec` exists.
- `dev/profile-agent.R` times offline agent runs of growing length and a
  trace of 5,000 calls, and reports memory, file sizes and request
  sizes.

### Reading: measured sets, checked hand-offs and readers that use tools

- [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  builds a versioned set of questions about documents: each answerable
  question carries the passage that answers it, and the version is a
  hash of the questions and of each document’s content, so an edited
  document makes a new version.
  [`gr_reading_set_write()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  and
  [`gr_reading_set_read()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  save and load one, refusing a file whose content no longer matches its
  version;
  [`gr_reading_set_verify()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  checks that each passage is in its document and holds its answer;
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  turns a set into tasks for
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  and
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
  runs one reading arm on one task under its own caps, scores the answer
  and records how much of its evidence was found verbatim.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  identifies an arm made with
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  by the arm’s own hash, so an experiment stopped part way resumes in a
  new R session.
- [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  and
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  take `cluster`: units that share a document are counted as one
  cluster, with cluster-robust standard errors for the estimate and a
  cluster bootstrap for a judge’s agreement. Without it nothing changes.
- Models have a `family` (`hr_register_model(family = )`, a column of
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  and of the models file);
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  warns, with class `hr_judge_same_family`, when a judge is of the same
  family as a model it judges.
- `gr_ingest_spec(hidden_text = )` finds text a reader would not see:
  bidi controls, zero-width and tag characters, HTML hidden by its
  style, Word runs marked hidden and PDF words too small to read or off
  the page. `"flag"` warns and records them in the document’s
  statistics; `"drop"` removes them as well. The default, `"off"`,
  ingests as before.
- [`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  and one checker per stage
  ([`gr_validate_answer()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_chunks()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_screening()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_extraction()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_claims()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_synthesis()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md))
  check an object before the next stage reads it, and stop with an error
  of class `gr_invalid_stage` naming the field that is wrong. The stages
  run them on what they are handed. Objects saved by earlier versions
  still pass.
- The values of a synthesis, the support of each claim and the links of
  each sentence carry where the verified values are: `document_id`,
  chunk ids and pages.
- A third built-in verifier, `"entailment"`, asks a model whether a
  passage supports a claim and for the passage’s words that decide it; a
  verdict it cannot back with a verbatim quote counts as not entailed.
  It is advisory. `gr_verify_evidence(entailment = TRUE, client = )`
  adds its verdict as a column and changes nothing else.
- `gr_read_spec(findings = "structured")` makes `map_reduce` ask each
  chunk for findings with the chunk’s own words, checks each quote
  against its chunk, and sends only checked findings, marked with their
  chunk, to the merge; the answer’s evidence is the checked quotes of
  the chunks it cites. The default, `"text"`, reads as before.
- `hr_options(auto_threshold = "effective_window")` sets the cut-off of
  automatic routing from the effective window recorded for the run’s
  models, falling back to `auto_max_tokens` when one has none.
  [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  runs the readers over a reading set by document length and proposes a
  cut-off per model, with the call that would apply it; it applies
  nothing.
- [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md)
  pairs a tool with the function that answers it, and
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  lets a model call read-only tools until it answers, capped in steps,
  US dollars and tokens, with each call recorded as a trace event. It
  refuses a tool that is not read-only.
- A new reader, `"agentic"`, reads a document with tools: it searches
  the chunks by words, reads the ones it chooses, reads a section, and
  answers with citations; `max_tool_steps` caps its requests. It is
  chosen by name and is not a default.
- The document layer offers the coding agent two read-only tools through
  the core’s registry, `search_docs` and `read_document`, which search
  and read the repository’s own documentation at the run’s commit. A run
  offers them only when `tools.extra` names them, and its prompt then
  names every tool offered that way.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  repairs the flagged sentences of a write-up by checked edits: delete
  with a reason, insert a verified quote word for word, copy or move a
  sentence, and rewrite a flagged sentence as a last resort. Each edit
  is checked and put back when it fails; there are at most two rounds,
  and `mode = "suggest"` returns the edits as tracked changes without
  applying them.

### A coding agent: the agent layer

- harnessr gains a third layer, the coding agent, beside the core and
  the document layer. Its functions start with `ag_`; it uses only the
  core’s exports, and neither other layer reaches into it. See
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  says what to do in a repository and how to check it;
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  runs it to one of eight terminal states: `"passed"`, `"failed"`,
  `"submitted"`, `"budget"`, `"guard"`, `"denied"`, `"stopped"` and
  `"error"`. Your repository is only read; the change comes back as a
  patch, applied to your working tree only when `safety.apply_patch` is
  on and the tests pass. The configuration’s options hold for the whole
  run, so in the `"automated"` profile a request that would carry a
  credential’s value is refused (`secret_guard`) and keys are masked in
  the saved trace (`mask_secrets`).
- [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  makes a fresh tree of the repository at a commit with `git archive`,
  never a copy of your working folder. Every file tool refuses a path
  that leaves it, by `..`, an absolute path or a link. The `"copy"`
  sandbox runs commands on this machine with credential variables
  hidden, `HOME` an empty folder, and a time limit that stops every
  process a command started; it runs offline clients only. The
  `"container"` sandbox runs each command in a container with no
  network, a read-only root and a memory limit (colima or Docker), from
  an image
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
  builds once. A run with a real model refuses to start without it, or
  without a dollar cap.
- The container sandbox takes `cpus`, a CPU limit, beside `memory`. A
  command it kills for running out of memory has status `"error"` and
  `oom = TRUE`; a test run killed that way ends the run `"error"` with
  stop reason `"out_of_memory"`, never as a failure of the change.
  `run.json` keeps the sandbox’s limits and its machine’s CPUs and
  memory (`sandbox_resources`).
- [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  runs each task’s tests, hidden ones included, once (or `repeats`
  times) in a container, measures the time and the most memory each
  used, and suggests a memory limit and how many runs fit on the machine
  at once. It calls no model.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes `...` to every run’s sandbox, so an experiment can set them.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  runs its `workers` in new R sessions (a socket cluster) instead of
  forks. On macOS a forked R process aborts when it makes an HTTPS
  request, so parallel runs could not reach a model there. The new
  `worker_setup` runs once on each worker, to register models and set
  options that a new session lacks; a worker that dies has its runs
  recorded as errors and is replaced.
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  passes `worker_setup` on.
- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  refuses a task whose text is not UTF-8 (class `ag_not_utf8`), and
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  skips such a commit. A mined test fixture in Latin-1 was written into
  a task set as bytes no JSON reader accepts.
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  accepts an empty hidden file, as test fixtures use for markers.
- The model is offered six tools, `bash`, `search`, `view`, `edit`,
  `create` and `run_tests` (`tools.catalog = "bash_plus_atomic"`), or
  `bash` alone (`"bash_only"`). A bad argument, a path outside the
  workspace or a failure comes back to the model as text saying what to
  fix, never as an error that stops the run. Long output is capped and
  kept in full in the run folder.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  checks every tool call before it runs, in order, each rule with an id:
  unknown tools, writes to the tests and to how a run is graded
  (`tests/`, `DESCRIPTION`, `NAMESPACE`, `.github/`, `AGENTS.md`,
  `CLAUDE.md`), irreversible commands such as `git push` and `sudo`, and
  network commands. A denied call is not run; after five denials the run
  stops. In an automated run nothing is asked of a person, and the
  policy may only be made stricter (`hr_loosened`).
  [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
  checks one call. A shell command is judged by what it writes: the
  target of each redirection and the paths given to a writing command
  (for `cp`, `ln` and `rsync`, the destination). Reading a protected
  file, output sent to `/dev/null` or `2>&1`, and here-document text are
  not writes; after `cd tests` every relative write is, `sh -c` and
  `eval` are read inside, and a write left to a variable the command
  does not set is denied when a protected name appears in the command.
  In the calibration study the earlier rule, which looked for a writing
  word beside a protected name, denied 63 commands; 62 of them wrote
  nothing protected, and this rule allows them.
- After every allowed tool call, and before the tests that decide the
  run, the workspace is compared with its starting commit under the
  protected paths. A change there (made by R or Python code, which the
  policy cannot read) is put back, recorded as a `"protected_diff"`
  guard event and counted as a denial. What a test run leaves there is
  put back without counting: snapshots (`_snaps/`), `Rplots.pdf` and
  `.Rout` files whatever wrote them, and the files a `run_tests` call,
  or a shell command that runs tests, adds. Before, these leftovers were
  counted as denials, and a run without `run_tests` paid for them.
- The `network` and `irreversible` policy rules judge the commands a
  line runs, not the words in it. They matched patterns anywhere in the
  text, so `nc <- col_nchar(x)` in R code read as netcat and “evaluation
  will halt” in documentation as the `halt` command, and a run could end
  `"denied"` for them. Wrappers (`env`, `timeout`, `xargs`, `sudo`),
  `sh -c`, `eval`, command substitutions and here-documents fed to a
  shell are read inside, and R code given to `Rscript -e` is checked for
  package installs and for
  [`system()`](https://rdrr.io/r/base/system.html) calls of a network
  tool.
- A request that asks for many output tokens waits longer than
  `request_timeout`: at least 60 seconds plus one per 30 tokens asked
  for, up to an hour. A reply that is not streamed sends nothing until
  it is done, and with `max_output` at 32,768 the 120-second default cut
  off long replies and retried them to the same end, so a run could end
  in `"error"` or run out of time.
- A reply cut off at the output limit before anything in it could be
  kept (a tool call too large for the cap) no longer ends the run with
  an error. The loop asks again with twice the cap, up to the model’s
  own limit, then asks the model to take smaller steps; both count
  against the continuations a run allows, and the raised cap is kept in
  the checkpoint.
- The loop, `"react_min"`, counts every step on the governor, so the
  steps, calls, dollars and wall-clock caps stop it cleanly. It clears
  old tool output with the context strategy, continues replies cut off
  at the output limit, nudges once and then stops on a call repeated
  three times, stops after three malformed calls in a row, asks once
  when the model finishes without changing anything, and near the budget
  tells the model to finish. Every tool call, policy decision, guard and
  checkpoint is a typed event on the trace.
- When the model finishes, the tests run. Failures go back for up to
  `repair.rounds` (3) more rounds, and when they run out the attempt
  with the fewest failures is kept.
- Every run writes a folder: `run.json`, `checkpoint.rds` (replaced each
  step), `trace.json`, `patch.diff`, `result.json` and `report.html`
  ([`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)).
  A file named `STOP` in it stops the run before its next step.
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  starts a stopped run again from its checkpoint with what is left of
  its caps, and refuses another configuration (`ag_config_mismatch`).
  [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  runs a recorded run again with no model and says whether it ends with
  the same patch.
  [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
  reads a folder back.
- Three new kinds of module, `tool`, `sandbox` and `loop`, kept by the
  agent layer and registered through
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
  which is now exported. Each has a conformance check, and the module
  contract 0.3 describes them (CONTRACT.md).

### Run settings: caps, who sets what, profiles and the report

- Caps stay on by default and a person may switch one off on purpose.
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes `caps`, a list by short name (`usd`, `steps`, `minutes`,
  `calls`, `tokens`), where `Inf` or `"off"` switches a cap off, and
  `caps = "off"` switches all of them off; a cap set in both `caps` and
  `...` is an error. The new `budget.max_tokens` caps the tokens of a
  run (2 million by default). A run with a cap off says so in its trace
  (a cap event with value “off”, by the user), in `result$caps_off` and
  in its report.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  take `allow_uncapped`: a run on a paid client with no money cap is
  refused unless it is `TRUE`.
- Who may set a setting is checked. An overlay that sets a locked
  setting is an error of class `hr_locked_setting`. With
  `params.model_may_set` on and `params.model_bounds` naming settings
  and their bounds, the model gets a `set_parameter` tool; a change is
  logged as a `"parameter"` event and shown in
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md).
  Safety, budget, verifier, repair, params, experiment and guard
  settings are never offered. Off by default.
- `model.effort` and `model.thinking` reach the actor’s requests;
  `context.trigger_fraction` is now 0.5 to 0.95, and
  `context.max_tokens` takes `"window"`.
- `safety.secret_guard` is on by default. A run whose patch, final
  message, scratch notes or trace carries a credential’s value ends as
  an error with stop reason `"secret_in_output"`: the patch is withheld,
  no report is written, and `result$secrets_found` names the variables.
  The new
  [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)
  gives those names for any text.
- `safety.command_allowlist` (off by default, tighten-only) asks before
  any shell command outside
  [`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md);
  inline code run through an interpreter counts as outside it.
- `oversight.on_underspecified`: `"proceed_with_assumptions"` asks the
  model to list its assumptions when it finishes,
  `"stop_with_questions"` ends the run with stop reason `"questions"`
  when it asks instead. The result and the report show either list.
  `"none"` by default.
- Measured profiles:
  [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
  [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md),
  [`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md)
  and
  [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md).
  With `objective.goal` set to `"balanced"`, `"cost"` or `"speed"`, a
  run uses the registered profile for its model and task family whose
  measured quality loss is within `objective.max_quality_loss`;
  `"quality"`, the default, is the reference and uses none. A profile
  may not change caps, safety, acceptance or repair.
  `controller.mode = "rules"` chooses by `controller.rules`, from the
  task’s family and size. The choice is made once, logged as a
  `"profile"` event and hashed.
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  takes `family` and `size`, and task sets keep them. No profile is
  registered yet.
- Instruction files may be paths inside the repository, such as
  `.github/copilot-instructions.md`, or patterns, such as
  `.cursor/rules/*`. `run.json` lists each file read and its tokens.
  `instructions.precedence` adds a line saying what wins when the task
  and the files disagree; `"none"` by default.
- `knowledge.sources` names files or folders of reference material,
  offered read-only through `search_knowledge` and `read_knowledge`,
  each read capped by `knowledge.max_tokens`. The set’s hash is part of
  the run’s environment record.
- Every message of a run carries a source tag (`"task"`, `"tool:bash"`,
  `"summary"`, and so on).
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  keeps tags and never sends them, a compaction event lists the sources
  left, and the result’s `segments` table gives each segment’s role,
  source and tokens.
- `scratch.file` names a notes file under `.harnessr/` that the model
  may keep; it stays out of the patch and is saved as `scratch.md` in
  the run folder. Off by default.
- The run report shows the context at the end, the settings that differ
  from the reference, the decision table, the profile used, the tokens
  read from and written to the prompt cache, and the environment hash.
- [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  covers whether a configuration is automated, since that changes what a
  run does. The configuration schema is now version 0.3, and the
  reference pin moved: results against the old reference are not
  comparable with new ones.

### Fixes and wiring in the coding agent

- The shell reader no longer takes backticks or `$(` inside single
  quotes, or in a quoted here-document, for commands: the shell never
  runs them. File edits with R code in backticks inside a `sed` argument
  were denied as `opaque`; with the fix none is, and every live
  substitution is still read.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses an arm whose settings repeat an earlier arm’s, with an error
  of class `hr_experiment_duplicate_arm`, unless `reruns` names it: a
  setting equal to its default made two arms one. Calibration drops grid
  rows equal to the base, with a warning.
- The summarising context strategies now write summaries in agent runs.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  takes `summary_model`, and
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  passes `model.summarizer` (the actor’s model when unset).
- An observation too long for the model is kept whole in
  `.harnessr/spill/` inside the workspace, where the model can read it
  in parts with `view`; the file stays out of the patch and of `search`.
- `safety.auto_approve` is renamed `safety.unattended`, which only
  tightens. The old name still works, with a warning of class
  `hr_setting_renamed`.
- Settings that did nothing are gone: `loop.planner`,
  `memory.experience`, `experiment.workers` and the `seatbelt` sandbox.
  Values that were fixed in the code are now settings at the same
  values: `tools.search_max_hits`, `guards.max_continuations`,
  `guards.empty_patch` and `verifier.baseline`. The run configuration’s
  version is now 0.2, and the reference configuration’s pin moved with
  it.
- [`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md)
  turns a test command’s result into a verdict; the verifier and the
  agent’s test gate now share it. With `verifier.baseline = TRUE` a run
  first runs its deciding tests on the untouched workspace and ends with
  stop reason `"task_invalid"` when they already pass.
- [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  also lists the typed events of a run that are choices: context
  compactions, guards that fired, policy denials and asks, and a stop
  file. Each row names the setting that governs it.
- A run that fails before its loop starts (the sandbox, the preparation,
  the instruction files or the baseline) ends as `"error"` with a
  result.json, not as a thrown error. `result.json` gains `error_kind`:
  `"api"` when the model call failed, `"harness"` for a fault in
  harnessr, or the stage that failed.
- A resumed run gets only the wall-clock time left, as it already did
  for steps, calls and dollars, and ends at once as `"budget"` when a
  cap was used up before the resume.
- A run’s folder keeps its running spend in `spent_usd.txt`, and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  charges a run whose worker died what it had spent, not nothing.
- The tool policy fails closed. A shell command it cannot read, because
  its name is left to the shell (`$CMD`) or it nests `sh -c` or `eval`
  more than three deep, asks a person, so an automated run denies it.
  Protected paths are compared without regard to case.
- `hr_options(offline_only = TRUE)` refuses any request that would reach
  a model, with an error of class `hr_offline_only`; mock and replay
  clients still answer. An agent run with an offline client turns it on,
  so a mock that calls a real client inside it cannot spend money.
- run.json records the run’s environment: a hash of the tool
  definitions, the container image’s id, the model’s prices and their
  month, and the versions of harnessr and R. result.json adds the model
  the provider says served the run and `environment_hash`, a hash of all
  of it.
- The sandbox image’s base is pinned by digest.
- `run-tests.sh` runs the tests that skip on CRAN by default (`--cran`
  to skip them), and CI does too. A new CI job runs the container
  sandbox’s tests.

### Anthropic’s Messages API, with prompt caching

- `hr_client(api = "messages")` speaks Anthropic’s own Messages API: the
  key in `x-api-key` (from `api_key`, the `harnessr.api_key` option or
  `ANTHROPIC_API_KEY`), API version 2026-10-21, the system prompt and
  tools in their own fields, and tool calls as `tool_use` and
  `tool_result` blocks. Use it for Claude instead of Anthropic’s
  OpenAI-compatible endpoint, which caches nothing. Each request marks
  the end of its system prompt and tools and the end of its conversation
  for the prompt cache (`prompt_cache = "5m"`, `"1h"` or `"none"`), so a
  coding agent’s step reads the conversation the step before it wrote,
  at a tenth of the input price or less. The cache counts were already
  read and priced; they now have something to count. No `temperature` is
  sent, since that API version refuses it.
- The coding agent plans the conversation for at most
  `context.max_tokens` tokens (100,000 by default), the model’s window,
  or its measured effective window, whichever is smallest, and compacts
  at its trigger share of that. A window of a million tokens never
  reached its trigger before. The reference configuration’s pin is
  updated for the new setting.
- Tools can now come from other layers or packages. Any layer may
  register a tool with `hr_register("tool", ...)`, and a run offers it
  when the new setting `tools.extra` names it (none by default). Only
  read-only tools are offered this way. Such a tool sees only the
  workspace, through `root` and `path()`, and returns its text or a list
  with `text` and `ok`; a run ends in `"error"` if it changes the
  workspace. `run.json` keeps each extra tool’s name, version and
  description, and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuses a run whose extra tools have changed. The reference
  configuration’s pin is updated for the new setting.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  offers a plain R function to the agent as such a tool. The tool’s
  arguments come from the function’s own, typed by their defaults (a
  choice among several strings, a number, `TRUE` or `FALSE`), with
  `args` to say more; an argument named `.ctx` receives the workspace.
  What the function returns, prints or warns goes back to the model as
  text, and an error as a failed call. Its version is a hash of its
  code, so
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  notices a changed function. The function runs in your R session,
  outside the workspace, so the agent can call it but never edit it.
- A new setting, `tools.test_filter` (off by default), offers
  `run_tests` with an optional `filter`: a regular expression for the
  test files to run, as testthat’s. In an R package the package is first
  installed into a temporary library, so the tests see the changed code.
  The system prompt then suggests running only the tests that cover a
  change. Whole-suite test runs can take much of a run’s time; the
  setting is to be tested as an experiment arm before it is turned on.
  The filter reaches R as a quoted string, never through a shell. The
  reference configuration’s pin is updated for the new setting.

### Experiments, task sets and calibration

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  runs arms on tasks and seeds through any runner function and writes
  one line per finished run to `results.jsonl`. Runs go seed by seed,
  task by task, every arm in turn, so the arms stay matched when the
  budget (`max_usd`) stops it early; a second call with the same folder
  skips the runs already recorded, and refuses an arm whose
  configuration changed (`hr_experiment_changed`). `workers` runs up to
  four at a time.
  [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
  reads the file back and leaves out a line a crash cut off.
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  gives the table
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  reads, on the task and seed pairs every arm finished.
  [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  sums each arm: runs, terminal states, steps, tokens, dollars,
  refusals, cap hits and cost per solved task.
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  compares each arm with a reference and labels it “detected: better”,
  “detected: worse”, “equivalent within margin”, “not detected” or
  “descriptive only” (fewer than `min_runs` seeds). It also measures how
  often a rerun of the reference alone flips a result, and warns when
  there is no rerun or when the rerun differs from the reference beyond
  the margin.
- [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  makes a runner from
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md):
  a passed run counts as solved, a submitted one is not scored.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  results now carry `metrics`: tokens, seconds, compactions and
  refusals.
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  gains `hidden`, test files the model never sees. They are written only
  while the final tests run and are restored afterwards; repair rounds
  see only the visible tests. Files a test run leaves behind, such as
  testthat’s `_problems/` folder, are removed so they never enter the
  patch.
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  gains `replaced`. By default (`"remove"`) a file that a hidden one
  replaces is taken out of the workspace before the model starts, so the
  visible tests are the rest of the suite. A task mined from a fix
  usually changes an existing test file, and its old version checks the
  behaviour the task asks to change: left in, it failed every correct
  fix, and the model, which may not edit tests, spent its repair rounds
  on it. In a pool of 122 mined tasks, 107 had such a file. The removal
  is the run’s starting point, so it is neither in the patch nor taken
  for a change to a protected path, and `run.json` lists it under
  `removed`. `"keep"` leaves the file, and a run saved before this
  change resumes and replays as it ran. A task set specification may
  give `replaced` too.
- Task sets:
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  names and versions a list of task specifications by their hash,
  [`ag_task_set_write()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  and
  [`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  keep one as plain ASCII JSON and refuse a file whose tasks changed
  (`ag_task_set_changed`), and
  [`ag_task_set_tasks()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  turns one into tasks. A toy set of six tasks ships in
  `inst/agent-tasks/`.
  [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
  gives the pinned reference configuration and warns when it no longer
  matches its pin (`ag_reference_changed`).
- [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  turns the commits of an R package’s history that change code and tests
  together into tasks: the parent commit, the commit’s message as the
  prompt and its test changes as hidden tests.
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  keeps a task only when its tests fail before the fix and pass after
  it, in the sandbox. Its `verification` table gives a `reason` for each
  dropped task. Where the tests could not run, the reason names the
  cause found in the output: a timeout, a package that did not install,
  a missing package, or an installed package older than another package
  requires. The last is what happens when the mined repository is itself
  a dependency of testthat. A task whose tests already pass before the
  fix is dropped without the second run. With `workers` (1 to 4) it
  checks that many candidates at a time in forked processes, each in its
  own sandbox; the result keeps the set’s order.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  checks that the model and the harness work together, runs a grid of
  settings against the reference and its rerun under one budget, and
  writes proposals to `proposals.json`. A setting is proposed only when
  an arm with it was detected better; nothing is applied.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  measures how much of its window a model recalls from, with a fact
  placed at several depths of filler text. It is priced before any
  request and refused when unpriced or over `max_usd`; a failed request
  stops it (`hr_probe_failed`) rather than counting as forgotten. Models
  gain an optional `effective_window`, set by
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  or the probe, and reported by
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  and
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md).
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md),
  the package’s stable SHA-256 hash of an R value, is exported, so the
  agent layer can version task sets with it.
- The container sandbox now waits, before each command, until the files
  the harness just wrote are visible in the container. On colima a file
  replaced on the host could be seen stale for a second or two.
- The sandbox image adds `digest`, `httr` and `jsonlite`, so tasks mined
  from packages that import them can be installed. Rebuild it with
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md).

### Verifiers, and module contract 0.3

- A new core kind of module, `verifier`, checks one candidate and
  returns a verdict from
  [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md):
  `"passed"`, `"failed"`, or `"error"` when it could not tell.
  [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md)
  runs one; a verifier that stops, or returns something other than a
  verdict, gives an `"error"` verdict instead of stopping the caller.
- Two are built in. `"tests"` runs a testthat command through
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md);
  a run that reports no expectations is an `"error"`, never a pass.
  `"quote"` checks that a quote appears in its source text.
- Register your own with
  `hr_register("verifier", name, fn, controls =)`. The controls are a
  candidate the verifier must pass and one it must fail, and its
  conformance check runs both, so a verifier that passes everything is
  caught.
- The module contract moves to 0.3 (CONTRACT.md): the verifier kind and
  its three rules. Nothing else in the contract changed. Signal
  calibrations keep their own contract at 0.1.

### Secrets kept out of requests

- A new option, `hr_options(secret_guard = TRUE)`, refuses a request
  whose messages or tools carry the value of a credential variable, one
  that command steps hide, such as `OPENAI_API_KEY`. The error, of class
  `hr_secret_outbound`, names the variable and never the value, and
  nothing is sent. Off by default.
- The run configuration gains `safety.secret_guard`, tighten-only and on
  by default. In the `"automated"` and `"scale"` profiles a tighten-only
  value the profile sets may not be loosened either.
  [`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)
  returns the options a configuration sets, masking and the guard, to
  pass to
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).

### Typed events of a run

- [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  records one event of an agent run on a trace: a tool call with what it
  returned, a policy decision, a compaction, a cap reached, a guard that
  fired, or a checkpoint. Each is a local step labelled
  `"event.<type>"`, so
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  lists it, with a note that says what happened, and a saved trace keeps
  it.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  gives each type of event present a section of its own, and adds a
  section when a reply came from another model than the one asked for (a
  dated snapshot of the same model, such as `gpt-4o-2024-08-06`, counts
  as the same). A trace with neither reports exactly as before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  records a compaction event on its trace when it changes the messages.

### Repository instruction files

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  reads a repository’s instruction files, `AGENTS.md` then `CLAUDE.md`
  by default, in the order given, and joins them for a system prompt. A
  file over the token cap is refused with an error of class
  `hr_instructions_too_large` rather than cut. Only plain files inside
  the root are read. The bullets under a “Rules”, “Constraints” or
  “Safety” heading are kept as
  [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
  for a context strategy to restate after compaction.

### Content as data, and an injection suite

- [`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md)
  gives one system prompt line saying that file contents, tool output
  and documents are data, not instructions. The run configuration’s
  `safety.data_framing` setting decides whether a run adds it, and it is
  off by default, so no request or key changes until it is switched on.
  The line stays off until the injection suite shows it helps.
- The tests gain an injection suite,
  `tests/testthat/fixtures/injection/`: files, tool outputs and
  documents that carry planted instructions, each with a marker that
  shows up only when a model follows them. It runs with mock clients in
  the tests and is meant for real-model runs with and without the
  framing line.

### Context strategies

- A new core kind of module, `context_strategy`, decides what a request
  carries once its messages pass a share of the budget.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  runs one on any list of messages, tool messages included, and returns
  the messages to send with the decisions it made as events. The history
  given is never changed. Three are built in: `"none"`,
  `"clear_tool_outputs"`, which replaces old tool results with a stub
  that keeps the call’s id, and `"clear_then_summary"`, which clears
  first and then folds the oldest messages into one summary written by a
  model. A tool result is never sent without the call it answers.
- [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
  holds the hard rules of a run. After a strategy cuts the messages,
  they are restated in one message at the end, and an older restatement
  is dropped first.
- [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  now condenses through the strategy kind. Its modes keep their names
  and their behaviour; each runs as the conversation method of a
  strategy, and the requests it sends are unchanged.
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  caps one tool output at a token count (2,000 by default), keeping
  whole lines from its start and its end. The line between them says how
  much was cut and names the file the full output was written to, so
  nothing is cut without notice.

### Tool calls

- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes `tools`, a list of
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  definitions the model may ask to call. Calls the model asks for come
  back in the result’s `tool_calls` (`id`, `name`, and `arguments` as
  the JSON text the model wrote) and are never run by harnessr. Messages
  may carry `tool_calls` (on an assistant message) and role `"tool"`
  with a `tool_call_id`.
- Tools and tool fields go into the cache and replay keys only when
  present, so a request without them keys, sends and records exactly as
  before. A request with tools never matches a cache entry written under
  the old key scheme. A client that cannot send tools refuses them with
  `hr_tools_unsupported` rather than sending the request without them.
- A trace step records the tools offered, by name, and the calls asked
  for.
- [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  maps tools both ways for both APIs: Chat Completions `tools`,
  `tool_calls` and role `"tool"` messages, and the Responses API’s
  `function_call` and `function_call_output` items. A reply that asks
  for tools is a usable reply even with no text, with
  `finish_reason = "tool_calls"`; one whose calls cannot be read is a
  failed reply.
- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  refuses tools: an ellmer chat runs tools itself, out of reach of
  harnessr’s limits.
- An
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  handler may return a
  [`gr_result()`](https://elkronos.github.io/harnessr/reference/gr_result.md)
  with `tool_calls`, an
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  turn may set `tool_calls`, a cache keeps them, and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  gives them back as recorded.

### Prompt-cache writes and replies that report the cache apart

- A reply in Anthropic’s shape, whose `input_tokens` leave out the
  tokens read from and written to the prompt cache
  (`cache_read_input_tokens`, `cache_creation_input_tokens`), now counts
  them into the input, as an OpenAI reply already does. Such a run was
  recorded with only the uncached remainder as its input, so its cost
  was too low. The step records the read tokens as `cached_input`, the
  written ones as `cache_write`, and `convention = "cache_apart"`. A
  reply without these fields reads as before.
- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and model files take `cache_write_usd`, the price of input written to
  the cache.
  [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  takes `cache_write_tokens`, and a trace prices its steps’ cache writes
  at that rate. A model without the price charges them as other input,
  as before.
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  gains a `cache_write_usd_per_1m` column, last.

### Run configuration and the decision log

- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  holds every setting of a harness run in one validated object: the
  model, loop, tools, context, verifier, repair, guards, budget caps,
  safety, instructions and experiment settings, each with the evidence
  for its default and who may change it. Start from a profile
  (`"laptop"`, `"automated"` or `"scale"`) and override settings by
  name. An automated profile refuses to loosen a safety setting. The
  budget caps (100 steps, 3 US dollars, 30 minutes and 120 calls per
  run) are on by default; setting one to `Inf` switches it off, and the
  configuration says so when printed.
- [`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md),
  [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  and
  [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  show what a profile changes, give a stable hash to record with a run,
  and list the settings two configurations differ on.
- [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  reads back the choices made during a run, such as a cap reached or an
  effort raised, with who made each and why.
- [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  takes `max_steps` and `max_wall_clock_s`, two limits for agent loops.
  Neither is read from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
  and a governor without them is unchanged. A run past its time limit
  sends no more requests.
  [`hr_governor_tick()`](https://elkronos.github.io/harnessr/reference/hr_governor_tick.md)
  counts a loop step and refuses one past either limit, recorded like
  any refusal, with `stop_reason` `"steps"` or `"wall_clock"`.
  [`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md)
  builds the governor from a run configuration’s caps.

### Parameters say who may change them and which way is safer

- [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  takes `who` (`"user"`, `"llm_within_bounds"`, `"both"` or `"locked"`)
  and `tighten_only` (`"lower"` or `"higher"`, the direction that makes
  a number or switch safer). Its `evidence` list may add `basis`
  (`"tested"`, `"practice"`, `"inferred"` or `"guess"`) and
  `confidence`. Existing parameters keep working unchanged.
- `hr_validate(loosen = FALSE)` refuses a tighten-only value on the
  loose side of its default, with an error of class `hr_loosened`.

### Command steps under coding agents and R start-up files

- A command step that hides variables now gives a child R empty start-up
  files: `R_ENVIRON_USER` and `R_PROFILE_USER` point at an empty file,
  so `~/.Renviron` and `~/.Rprofile` can no longer set a hidden
  credential again, and `R_LIBS` carries the session’s library paths. A
  program run under `command_env_keep` now sees these three variables
  too.
- `parse = "testthat"` unsets `AGENT`, `CLAUDECODE`, `GEMINI_CLI` and
  `CURSOR_AGENT` for the call. testthat 3.3 switches to a reporter
  without test names when it sees them, so failures run inside a coding
  agent came back with no rows. The failure parser also reads that
  reporter’s `FAILURE: 'file:line'` headers, with `test` NA.

### Run store

- **[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
  keeps runs, benchmarks and records in a directory of JSON files.** A
  store holds one side, chosen when you create it: `"runs"` (traces,
  benchmarks, rubrics, contrast registrations,
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  results) or `"heldout"` (judge validation records, judge registrations
  and admissions,
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  review samples, references and signal calibrations). Each side refuses
  the other’s objects with an error of class `hr_store_wrong_side`, on
  the way in and on the way out. Nothing writes to a store until you
  call
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
  and no run function takes a store, so requests and cache keys are
  unchanged.
- **[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  writes an object and returns its uid.** The uid is the SHA-256 of the
  file’s canonical JSON without `uid`, `stored_utc` and the package
  version; a steps file’s hash also leaves out its own `steps_sha256`,
  and a benchmark’s uid its runs’ uids in `child_uids`. A run header
  holds its steps’ hash, so a run’s uid covers its steps. Every reader
  computes the hash again: a changed byte is an error of class
  `hr_store_corrupt`. Putting the same object again writes nothing. A
  trace put again after more requests is a new snapshot that names the
  earlier one in `supersedes`. A benchmark’s runs are stored as runs
  with `parent_uid` set, and the benchmark as a container without the
  steps it folded in, so its cost is counted once. Writes go to a
  temporary file and a rename, with no index and no lock, so several
  processes can write to one store. Functions, environments, unknown
  classes, RDS files and files from a newer harnessr are refused, each
  with its own class.
- **[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  and
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  read an object back.** A run comes back as a read-only trace that
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  replays; a benchmark as an `hr_bench` for
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md);
  a record [`identical()`](https://rdrr.io/r/base/identical.html) to
  what was put. A judge validation record, a judge registration, an
  admission and a contrast registration come back with `origin = "file"`
  and their `record_sha256`:
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and `hr_report(registration =)` check them by it,
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  take a stored judge registration, and
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  refuses such a record unless `trust = TRUE`. A rubric with validation
  records is split: the rubric on the runs side, the records on the
  heldout side, linked by `rubric_sha256`.
- **[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  and
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  list a store as tables**, with fixed column types and filters on
  columns and the start time; a `tags` filter matches each tag a run was
  put with. Costs are the runs’ own: a price registered later does not
  change them.
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  read 10,000 runs in about 15 seconds on the development machine
  (`dev/bench-store.R`); the tests hold it under 60.
- **A masked store** (`hr_store(mask = TRUE)`) masks every string of a
  run and a benchmark and records the count. Replay keys are never
  computed again from masked text. A run with a step recorded before
  replay keys existed, whose prompt masking changed, is stored with
  `replayable = FALSE`, and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  refuses it with `hr_store_unreplayable`.
- **A writer guard.**
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  refuses, with class `hr_store_inside_run`, to run inside an arm, a
  chain’s step, a reader, segmenter, extractor, cleaner, embedder or a
  module
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  runs. It stops accidental writes from inside a run. It is not a
  security boundary: code that sets out to write to a store can get past
  it. “A run store” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  shows the store.
- **`hr_store(content = "none")` keeps the numbers of runs and
  benchmarks without their text**, so you can share run statistics over
  personal data. It writes a field only when the field is on a fixed
  list, kept in one place with the reason each field is safe: counts,
  tokens, times, models, `ok`, `finish_reason`, request settings that
  are numbers or names, and costs. Prompts and replies, error messages,
  the run’s `meta`, document paths, actor fields, step labels,
  conversation notes, other settings, replay keys and every hash of
  content are dropped, and a benchmark’s text columns such as `outcome`
  are written as NA. An arm’s version, the scorer’s name and row names
  are dropped too. Item, cluster and arm names, run ids, and the `name`
  and `tags` given to
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  are written as given, so keep personal data out of them. The readers
  give the counts, tokens, costs and times a full store gives, and
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  works on a benchmark rebuilt from it. Its runs are
  `replayable = FALSE`:
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  refuses them with `hr_store_unreplayable`, and
  [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  with `hr_trace_no_content`. A run or benchmark read from such a store
  stays text-free and unreplayable when you put it into a full store.
  Records, and a heldout store with `content = "none"`, are refused with
  `hr_store_content_none`. The numbers are kept exactly, so the store is
  not anonymous. `content = "hashed"` is reserved and refused with
  `hr_store_not_yet`.
- **[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  adds a kind of object to the store.** It is for package authors,
  called from `.onLoad()`: give a class, a `to_record()` function that
  returns the object’s rows as a data frame, an optional `from_record()`
  that rebuilds the object from them, a side and a name. The rows are
  written with the type of every column under `objects/<name>/` and
  checked by their hash like any record. A name or a class registered
  twice, and any attempt to replace one of the store’s own kinds, is
  refused with `hr_store_kind_exists`. To read or list a stored kind,
  load the package that registers it: without it,
  `hr_store_unknown_kind` says to load that package, and
  `hr_store_objects(kind = )` still lists the kinds you name.
- **[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
  removes a registered kind.** Call it from your package’s
  `.onUnload()`. harnessr keeps a registration after the package that
  made it unloads, so without it the next load of that package, or a
  `devtools::load_all()`, is refused with `hr_store_kind_exists`. The
  store’s own kinds cannot be removed.
- **Corpus summaries and label sheets go into a store.** The document
  layer registers two kinds when the package loads. A
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  result is stored on the runs side as its summary rows only, kind
  `"corpus_summary"`. The rows carry each document’s answer text; the
  answer objects, traces and documents stay out, and the corpus store
  the run wrote keeps its format and keys. A sheet from
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  or
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  is stored whole on the heldout side, kind `"label_sheet"`, and a runs
  store refuses it with `hr_store_wrong_side`.
- **[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  copies a store into a database, and
  [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  reads it back.** It takes a DBI connection; the tests use SQLite, and
  the schema also runs on PostgreSQL. MySQL, MariaDB and SQL Server
  refuse its keys on text columns. DBI and RSQLite are new suggested
  packages. Importing leaves the directory unchanged, and the directory
  stays the record the database copies. The first import creates schema
  version 1 (`schema_meta`, `runs`, `steps`, `benches`, `arms`,
  `scores`, `objects`, `signals`, `doc_rows` and a `human_scores` view
  of a heldout store’s human scores) inside a transaction. `runs` holds
  every snapshot of a run, as `hr_store_runs(all = TRUE)` returns them,
  so a sum over it needs the filter on `supersedes` that
  [`?hr_store_import`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  gives. The keys of `steps`, `scores` and `doc_rows` are positions
  (`seq`, `row_index`). The readers do not check uid, step, item or row
  values for repeats, so a key on them could refuse a file the readers
  accept. Human scores go in a table `human_score_rows`, keyed by uid
  and source row, that the view reads; later versions add numbered
  migrations that run forward only, and a newer database is refused with
  `hr_store_newer`.
- **Each object imports in its own transaction.** A run, benchmark or
  record already in the database is skipped, so a second import adds no
  rows, and an object that fails is rolled back whole, with an error of
  class `hr_store_import_failed`. A database keeps the side, `content`
  and `mask` of the first store imported and refuses a store with others
  (`hr_store_settings_differ`); a `content = "none"` store imports no
  text. Kinds added with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
  such as a corpus summary or a label sheet, go into `objects` with
  their rows in its `json` column, and `doc_rows` stays empty; importing
  them needs the kind registered, as reading them does. Every value goes
  in as a parameter. On SQLite the import sets `synchronous = NORMAL`
  and a busy timeout, and write-ahead logging only with `local = TRUE`.
- **[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  reads an imported database as a store.**
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  and
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  take an
  [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  and return the directory’s columns, types and values, checking each
  object’s hash.
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  refuses it with `hr_store_read_only`.
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
  in “Querying a store with SQL”, shows both and a PostgreSQL roles
  setup that keeps the heldout side from a run.

### Conversations

- **[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  keeps the turns of a multi-turn chat.**
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  adds your next turn, sends the history through
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  and adds the reply;
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  adds a turn, such as a tool’s output, without sending it. Every
  request is an ordinary
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  under the conversation’s one trace and one governor, so limits,
  reserves, the cache and replay apply to each turn. Each request sends
  the whole history in order, the list you would build by hand, with the
  same cache and replay keys. A request that fails, is refused or throws
  an error takes the user’s turn out of the history again, with any
  masking it would have brought, so the retry sends the same request.
- **Each turn carries a tag and an origin.** Tags are `"pinned"` (your
  turns and the system prompt by default), `"verbatim"` (replies by
  default) and `"refetchable"` (turns added with
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  by default); the origin says whether the system prompt, the user, the
  model, a tool or the harness wrote it.
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) lists
  the turns with their tags, tokens, whether each was in the last
  request and whether it is masked or summarised.
- **`hr_conversation(condense = "mask")` masks old turns to ID stubs.**
  Off by default. Once the history passes `mask_trigger` (0.85) of the
  budget, the oldest refetchable turns go out as a stub that names the
  turn’s id, a title and the tokens left out, until the history is at or
  under `mask_keep` (0.5). The budget is `budget` tokens, or the input
  room of
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  for the model. Pinned turns, the turns added since the last reply, the
  newest `mask_recent` (4) turns and a turn your new turn names as “turn
  7” are never masked; verbatim turns only when `mask_tags` holds
  `"verbatim"`, and then whole. A masked turn stays masked, so requests
  change only when the trigger is passed or a turn is unmasked, and the
  prompt cache keeps matching in between. Each change is a
  `"conversation.mask"` or `"conversation.unmask"` step in the trace. A
  history the never-masked turns keep over the budget warns with class
  `hr_pins_overflow`, a subclass of `hr_conversation_unfit`, and is sent
  as it is.
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  gains `title` for the stub.
- **[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
  and
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  get a masked turn back.**
  [`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
  returns a turn’s stored text by id;
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  sends masked or summarised turns whole again from the next request on.
- **[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  plays a script of replies, one per request.** A turn of the script is
  a reply, or a list that can also set an HTTP status, the usage the
  reply reports, a pattern the latest user message must match, strings
  the request must hold in order (`expect`) and strings it must not hold
  (`absent`). A request that breaks its turn’s expectations stops with
  an error of class `hr_script_mismatch` that names the turn, or with
  `on_mismatch = "collect"` is recorded in `$expect_failures()` and
  answered as scripted. Use it to check offline that each request of a
  conversation keeps the pinned requirement and leaves a masked turn
  out;
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  does.
- **`hr_conversation(ledger = TRUE)` keeps a decisions ledger.** Off by
  default. Each item has an id, its text, a status (`"active"`,
  `"open_question"`, `"superseded"` or `"dropped"`), the ids of the
  turns it rests on, and optionally a reason and a rejected option.
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
  [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  and
  [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  change it one delta at a time; a superseded item is marked, names its
  replacement and is kept.
  [`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md)
  returns the items or the log of changes. Each request carries the
  active items and open questions as one message immediately before the
  new user turn and leaves out the previous request’s copy, so the
  prompt cache matches only up to where the previous request put the
  ledger; under masking its tokens count toward the trigger. Each change
  is a `"conversation.ledger"` step in the trace.
- **[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
  asks the model for ledger changes and checks each one in code.** The
  model replies with deltas in a fixed JSON form, and
  [`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
  checks each before it applies: it must cite turns the conversation
  has, name an item that exists and is not superseded, leave items you
  locked alone, and leave the text and status of a pinned requirement
  alone: only you change one, with
  [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  or
  [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).
  It records each rejected delta with the reason.
  `ledger_propose = TRUE` makes
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  call it after each reply, one more request per turn.
- **[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md)
  starts a conversation over from one message.** From the next request
  on, the turns it covers are not sent; one user message after the
  system prompt carries your pinned turns word for word, the ledger as
  it stands, and a note of the turns left out by id. Only turns whose
  origin is `"user"` are carried, so tool and harness text never passes
  for your words. Your turns are chosen newest first within
  `restart_chars` (8,000) characters, and an older turn is never carried
  without the newer ones; only the newest may be cut, at a word and with
  a marker, and only when the cut keeps at least 400 characters. A reply
  cut off at the output cap gets a fixed “Did not complete” line. The
  last reply and the turns added after it are sent whole after the
  message. The stored history does not change, a later restart is built
  from the whole history again, and each restart is a
  `"conversation.restart"` step that starts a new epoch.
  `hr_conversation(restart_trigger = )` makes
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  restart when a request passes that share of the budget; off by
  default, and a restart made this way counts only once the request gets
  a reply.
- **`hr_conversation(condense = "summary")` folds old turns into
  summaries a separate summariser writes.** Off by default, and the one
  mode in which a model decides what a request keeps. Once the history
  passes `summary_trigger` (0.85) of the budget, segments of old turns
  go out as one summary message each, oldest first, until the history is
  at or under `summary_keep` (0.5). A segment is a run of consecutive
  turns tagged in `summary_tags` (`"refetchable"`), cut at
  `summary_segment` turns when set; add `"verbatim"` to fold replies
  too. Pinned turns, masked turns, the newest batch, the newest
  `summary_recent` (4) turns and a turn your new turn names are never
  summarised and never sent to the summariser.
  `condense = "mask_then_summary"` masks first and summarises what is
  still over.
- **The summariser is chosen apart from the conversation.**
  `summary_client` (any client) and `summary_model`, with
  `summary_effort` and `summary_max_output`; with neither, the
  conversation’s client and model. Each summary request carries a fixed
  prompt that asks for figures, quotes, ids and constraints verbatim,
  goes through the conversation’s trace and governor as
  `"<label>.summarise"`, and is priced as the summariser’s model.
  Summaries are cached by their request, so a segment is summarised
  once. A refused, failed or capped summary request leaves the turns
  whole and is a `"conversation.summary_failed"` step. Summaries count
  once the request gets a reply and hold until dropped, so the prompt
  cache keeps matching between changes; each is a
  `"conversation.summary"` step.
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
  or naming a turn, drops the summary that holds it, and a restart drops
  the summaries of the turns it covers.
- **[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  measures what each way of condensing a conversation loses.** It builds
  arms for
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  that play one scripted dialogue under `"none"` (the ceiling),
  `"mask"`, `"summary"`, `"mask_then_summary"` and a restart, each with
  a budget of `budget_share` (0.6) of the dialogue’s own tokens. The
  dialogue plants a rule in the first turn, facts in a tool’s site
  reports and in your own turns, lures for near-namesakes, and a value
  your last turn corrects; each item replays it and asks about one
  planted value. The scorer finds values by normalised match, with no
  judge. Other arguments of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
  such as `summary_client`, `summary_model` or `summary_tags`, reach
  every arm.
  [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  gives fact recall, recall of the values only a report stated, lure
  intrusion, correction uptake, whether the rule was kept, the input
  tokens and dollars of a run, and the summaries a run made and the
  summary requests that failed. It runs offline against
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  or
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md);
  `dev/run-dialogue-check.R` in the repository runs it against a real
  model with your key and writes the report to a folder you choose.
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  walks through it and what each mode costs.
- **Each request of a conversation records the turns it carried.** The
  `"conversation.mask"`, `"conversation.unmask"`,
  `"conversation.summary"` and `"conversation.restart"` steps name the
  turns each change touched. A change that comes with a request was
  recorded after it, so before this release the trace could not say
  which turns a given request sent. The request step
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  adds now has a `detail` with `turns`, the ids of the turns it carried;
  `masked` and `summarised`, those it sent as a stub or inside a
  summary; and `restart`, the number of the restart in force, 0 for
  none.
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reads it for the conversation section. The messages sent, the request
  and its cache and replay keys are unchanged.
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  gains a `"conversation"` stage with the arguments of the three
  functions, the masking settings, the ledger settings, the restart
  settings and the summary settings, each default listed as untested.

### Model picks marked as advisory

- **`gr_extract(resolve = "model")` names the values a model chose.**
  The table gains a `model_picks` column after `error`, listing the
  fields whose value the adjudicating call chose, or `NA` when it chose
  none. The print counts these values and the audit report flags them. A
  model’s pick is advisory: no validation against people’s judgements
  backs it, so check each one against its quote. Under `"first"` and
  `"vote"` the table keeps its columns. `model_picks` is now a reserved
  field name.

### Balanced packing when the even cuts overflow

- **`packing = "balanced"` evens chunks in more documents.** It cuts
  units at the boundaries nearest to each equal share of the tokens. It
  kept the greedy chunks, short last chunk and all, if one of those runs
  went over `max_tokens`. It now falls back to the cuts that make the
  largest chunk as small as possible, and keeps them when their sizes
  are closer together than the greedy chunks’. On one 33-paragraph
  document the spread between the largest and smallest chunk fell from
  139 tokens to 64.
- **Balanced chunks with overlap report pages as greedy chunks do.** A
  chunk whose overlap tail reached back past the last unit of the chunk
  before reported the page of that unit alone; its page, section and
  block now count every unit the tail came from, so a chunk opening with
  text from page 1 and going on to page 2 reports `NA`.
- Greedy packing, the default, and `runt_merge` pack as before.

### Screening draws combined by k_of_n

- **[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  gains `sample_rule = "k_of_n"` and `sample_k`.** With `samples` above
  1, a document is included when at least `sample_k` draws included it,
  excluded only when every draw excluded it, and otherwise left
  `"unclear"` for a person. `sample_k = 1` decides as `"include_if_any"`
  does. `sample_k` is required under `"k_of_n"` and refused under the
  other rules.
- **A sampled screening names its rule.** With `samples` above 1, the
  result gains a `sampling` field (`samples`, `sample_rule` and, under
  `"k_of_n"`, `sample_k`), the print says how each decision was made,
  and under `"k_of_n"` each answer’s notes carry `sample_k`. At
  `samples = 1` the request, the cache key, the table and the result’s
  fields are as before.

### A context policy for synthesis, and cuts that say what they removed

- **[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  gains `context_policy` and `context_order`.** A policy from
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  sets the two cuts a write-up makes: the gaps, now fitted line by line
  with
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  and batch drafts too long for a merge. `context_order` places a
  section’s claims by rank, by claim number or at the edges, and each
  claim keeps its sentence budget. Both default to what the write-up did
  before, so its requests and cache keys do not change.
- **A marker can count what a cut removed.**
  [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
  and
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  through a policy’s new `marker`, fill `{tokens_dropped}` and
  `{units_dropped}`, as in `"[{tokens_dropped} tokens cut]"`. The
  readers use a policy’s marker for the cuts they make under it.
- **[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  gains `overflow = "stubs"` and `disclose_subset`.** Stubs list the
  pieces cut away entirely, by name and with the titles passed to
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  in at most `stub_tokens` tokens, or as a count alone when that cannot
  hold one. `disclose_subset` adds one line such as “12 of 40 studies
  shown; do not state totals”.
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  returns both as `notice`, with the names cut away in `omitted`, and
  sets room aside for them before it cuts. A policy that sets none of
  the new arguments is the object it was.

### Run time in the trace

- **[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  reads `elapsed_s` from the steps.** It was the time from the run’s
  start to the moment you asked for the summary, so a summary taken
  later, or of a trace read back from a file, overstated the run. It now
  runs from the trace’s start to the end of its last step, and a trace
  with no steps gives 0. A local step records local time with no offset,
  so it is placed by the offset the trace’s requests show, or, in a
  trace with no requests, by the new `utc_offset` field
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  records. A trace read back in another time zone gives the same figure.
  One with local steps only, made by 0.7.0, has no `utc_offset`, so its
  `elapsed_s` is `request_s + local_s`.

- **[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  splits the run time.** Six columns follow the existing ones, which
  keep their names and positions: `request_s`, the seconds spent in
  model calls and embeddings requests; `local_s`, the seconds of local
  steps that time themselves, such as
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md);
  `overhead_s`, the rest; and a share for each. The trace’s print gains
  a `time:` line with the split and, when the provider served input from
  its cache, the share of input tokens it served. The `summary` that
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  and
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  write carries the new columns.

### A reserve for the closing call

- **[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  and
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gain `reserve_calls` and `reserve_usd`.** The governor refused the
  final request of a run that had used up `max_calls` or `max_cost_usd`
  in its rounds, so rounds already paid for ended as not found. A
  reserve holds part of each limit back: an ordinary request is refused
  once it would reach into it, and a request sent with the new
  `hr_call(closing = TRUE)` may spend it. The readers mark their final
  request as closing: the `iterative` reader’s final answer, the
  `map_reduce` reader’s last merge, the answer of the `hierarchical`,
  `skim`, `preview` and `rerank` readers and of the `refine` reader
  under `refine_state = "ledger"`, and the `ensemble` reader’s
  adjudication. Both reserves default to 0, which leaves requests,
  refusals, cache keys and traces as they were. A reserve larger than
  its limit is refused with class `hr_bad_reserve`, by
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  and by
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).
  The requests of a parallel batch share what is left outside the
  reserve, and two combined governors hold an ordinary request to the
  lower of their limits less their reserves. See “A reserve for the
  closing request” in
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).

### Captions and column scopes in the audit report

- **The data tables in
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  have a caption and column scopes.** Each table with a header row (the
  screening decisions, the extracted values, the synthesis, the requests
  and the other per-row tables) names itself in a `<caption>`, and each
  column header is a `<th scope="col">`, so a screen reader can name the
  table and read each cell with its column. The label and value tables
  of an answer (Document, Recipe, Reader, Requests and the rest) keep
  their plain row headers and have no caption. The rows and the text
  around the tables are unchanged.

### Context-too-long refusals

- **A provider’s refusal of a prompt longer than the window has its own
  condition class.** A 400 or 413 whose error body says so in one of the
  phrasings providers use (OpenAI’s `context_length_exceeded`,
  Anthropic’s “prompt is too long”, Gemini’s “exceeds the maximum number
  of tokens”, and others listed in the source) used to come back as a
  plain HTTP 400.
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  now signals a condition of class `hr_context_overflow` and sets
  `$error_class` to the same name. A refusal raised as an error through
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  or
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  gets the name too when its message carries httr2’s “HTTP 400” or “HTTP
  413” and one of those phrasings. The result’s `$overflow` and the
  trace step’s `overflow` field hold the local count of the prompt, the
  window registered for the model and the status, so you can see how far
  the local count was off. The error text is unchanged, a 400 for any
  other reason is left as it was, and a replay of the trace names the
  refusal again.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `on_overflow`.** The default, `"error"`, returns the failed
  result and sends nothing more. A function of `(messages, info)` that
  you write returns a smaller prompt, which is sent once as a new
  request: the governor checks it, the trace records it with
  `overflow_retry = TRUE`, and it is not retried again. harnessr never
  asks a model to shorten a prompt. A function that fails, or returns
  messages
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  cannot send, warns with class `hr_overflow_refit_failed`; one that
  returns `NULL` sends nothing more. In a parallel batch the function
  runs in the worker, with what it uses from your workspace. A replay
  retries a refusal only where the recorded run did. See “A provider
  that refuses a long prompt” in
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md).

- **[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  gains `mode = "overflow"`**, which refuses the first request with
  OpenAI’s overflow body and answers every request after it.

### Rubric files

- **[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  makes a grading rubric an object with a hash.** A rubric holds one
  criterion, the grades a judge may give (`levels`), the grades that
  pass (`pass_levels`, so a 4 and a 5 can both pass on a five-point
  `"ordinal"` scale), a description of each grade (`anchors`) and worked
  `examples`. It grades a response against a reference answer, as grade
  mode does. `rubric_sha256` is the SHA-256 of the rubric block as
  canonical JSON, after trimming outer whitespace, writing a missing or
  `NA` example field as `""` and keying the anchors by level, so outer
  whitespace, key order and anchor order leave it unchanged. It leaves
  out `id`, `version`, `author`, `notes` and the creation time: a new
  author keeps the hash, an edited anchor gives a new one.
- **[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  and
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  write and read the `"harnessr-rubric"` file.** The file is canonical
  JSON in the shared envelope (`hr_schema_version` 1), and saving a
  rubric read from a file this version wrote gives the same bytes;
  across versions, compare `rubric_sha256`. The reader takes a path or
  the same JSON as text, reads it as plain data, rebuilds the rubric
  with the rules of
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  and refuses a stored hash that differs with `hr_rubric_hash_mismatch`,
  and an `extra` or `validations` that canonical JSON cannot write again
  with `hr_file_invalid`. A field the format does not define is refused
  with `hr_bad_rubric` unless it sits under `"extra"`, which is kept;
  the field name `criteria` is reserved for rubrics with more than one
  criterion and refused. `validations` carries judge validation records
  for sharing, read as described under “Judge validation files”.
  [`print()`](https://rdrr.io/r/base/print.html) shows the criterion,
  anchors and examples in full, with control characters written as
  visible escape codes, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  gives the file’s text. “Rubrics” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows them, with a test vector computed apart from harnessr.
- **`hr_judge_config(rubric =)` takes an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  in grade mode.** The package renders the rubric as prompt text in a
  fixed layout (the criterion, the anchors in level order, then the
  examples), shown in
  [`?hr_judge_config`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md).
  The rubric’s levels are the allowed grades and the default `verdict`
  enum; a `schema` of your own is still sent, and a verdict outside the
  levels makes the judgement `"failed"`.
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  counts a grade in `pass_levels` as right, and
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  counts every pass level as positive for text labels and for numeric
  ones, such as integer grades from
  [`read.csv()`](https://rdrr.io/r/utils/read.table.html). The
  configuration hash covers the rendered text, `rubric_sha256` and the
  pass levels, so an anchor edit or a change to the renderer voids
  validation records. Select and pairwise judges refuse a rubric object
  with `hr_rubric_mode`, and `positive` is refused beside one. A string
  rubric keeps the hash it had, so existing records stay valid.
  [`print()`](https://rdrr.io/r/base/print.html) names the rubric by its
  id or the first words of its criterion, with its `rubric_sha256`. A
  rubric read from a file is prompt text someone else wrote: print it
  and read it before your judge does.

### Judge validation files

- **[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  and
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  write and read the `"harnessr-judge-validation"` file.** The file is
  canonical JSON in the shared envelope (`hr_schema_version` 1) with
  `record_sha256`, the SHA-256 of everything but itself and the
  `harnessr` version. `hash` and `config_hash` are kept as strings and
  not computed again, since JSON does not keep the R types they cover,
  and `agreement` is written as kappa, its interval, `n` and the paradox
  flag.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  gives the same text. The reader takes a path or JSON text, reads plain
  data only and refuses an unknown field outside `extra`, a newer
  version, an RDS file, a URL and a changed `record_sha256`
  (`hr_judge_validation_hash_mismatch`, also `hr_file_corrupt`). A
  record read back has `origin = "file"`.
- **[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  stores how a record was made.** New records hold `B`, `seed`,
  `n_pos_min`, `n_neg_min`, the value or pass levels counted as
  positive, `labels_sha256` (the SHA-256 of the label table as canonical
  JSON), an optional `task` and `origin = "session"`. None of them is in
  `hash`, so a record made from the same labels at the same time keeps
  the hash it had. [`print()`](https://rdrr.io/r/base/print.html) shows
  the origin, the task and the start of `labels_sha256` and
  `record_sha256`.
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  does not compare the task.
- **[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  checks a record read from a file by its `record_sha256`**, then
  compares `config_hash` with your configuration’s hash as before, so a
  record made for another model fails.
- **[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  refuses a record read from a file** with `hr_judge_unverified`, even
  when
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  accepts it: a matching hash shows the file is unchanged but cannot
  show who made it. `trust = TRUE` accepts the record and writes its
  `record_sha256` and `labels_sha256` to the scorer’s trace under
  `meta$validation`.
- **[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  runs your judge again on the shared items.** It refuses a
  configuration whose hash differs from the record’s `config_hash`
  (`hr_judge_config_mismatch`), and settings or a `human` column that
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  would refuse, before it sends any request. It grades each item in
  every order through your client and validates the verdicts against the
  shared human labels with the record’s `B` and `seed`. The result is a
  record made in your session, which the scorer accepts.
- **[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  recomputes a record’s figures from its label table** with no model
  calls: `labels_sha256` and the counts exactly, point estimates within
  1e-9 and the kappa interval within `tolerance` when `B` and `seed` are
  stored. It ignores `validated_at` and `hash`, and the scorer still
  refuses the record after it. If every figure matches and only
  `labels_sha256` differs, `ok` is `FALSE` and
  [`print()`](https://rdrr.io/r/base/print.html) says the table differs
  from the one the record hashed.
- **[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
  adds a validation record to a rubric.** The record must be for a
  configuration built from that rubric (`hr_rubric_mismatch` otherwise).
  The rubric file writes each carried record as the object its own file
  holds, and
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  reads each with
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
  which refuses a file that carried placeholder objects in `validations`
  before. `rubric_sha256` still covers the rubric block only. “Sharing a
  validation record” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows each route and what it shows, and
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  lists the file’s fields with a label table test vector.

### Human scores

- **[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  reads human scores into one long table.** Each row is one item scored
  by one rater, with the columns `item_id`, `rater_id`, `value`,
  `status`, `started_utc`, `completed_utc`, `seconds` and `row`, plus
  any you list in `keep`. Every value is checked against `scale`: an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  (its levels; the table records `rubric_sha256`), a character vector of
  allowed values, `"numeric"` (a value must be a number), or `NULL` for
  any filled value. A value off the scale is never changed to fit. Every
  problem is collected first, and one error of class `hr_bad_scores`
  lists them, each once, in a `problems` table of row, item, rater,
  value and reason.
- **Only finished rows become scores.** With a `status` column, rows
  whose status is one of `keep_status` (submitted, complete, completed
  or approved, in any case) are kept; drafts and the rest are counted in
  the `dropped` attribute and not checked. Without a status column every
  row is kept, and [`print()`](https://rdrr.io/r/base/print.html) says
  so.
- **One score per item and rater.** A second one is an error. With
  `duplicates = "last"` the score with the latest `completed` time is
  kept and the others are counted; row order is not a time, so this
  needs a `completed` column.
- **`rater_key` replaces rater ids with an HMAC-SHA256.** The key and
  the original ids are kept nowhere in the table or in its errors, and
  for a data frame `source_sha256` covers the replaced ids. For a CSV
  file it is the hash of the file’s bytes, so someone who can rebuild
  the whole file can test a guessed id against it. Columns the arguments
  do not name, such as a rater’s free-text comment, are dropped unless
  listed in `keep`.
- **[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
  reads the same from a CSV file.** It takes UTF-8 with or without a
  byte order mark and LF or CRLF line ends, reads every column as text,
  and records the SHA-256 of the file’s bytes as `source_sha256`; for a
  data frame,
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  records the SHA-256 of the canonical JSON of the columns it read.
  “Human scores” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows both. The long table is the record, and the views below are
  built from it.
- **[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
  spreads scores into an items by raters matrix.** It has `NA` where a
  rater skipped an item, and `hr_agreement(coders =)`,
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  and `hr_reference(coders =)` take it as it is.
  [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
  runs
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  on it and reports Krippendorff’s alpha, at the level the scale implies
  unless you pass `level`.
- **[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  gives one value per item.** An item with one rater, or with raters who
  agree, keeps their value. A disagreement is settled by more than half
  the raters under `"majority"`, by nobody under `"unanimous"`, and by
  the value in `adjudication` under `"adjudicated"`. An item left
  unsettled, such as a tie, gets `NA` and `conflict = TRUE`; the
  `conflicts` attribute and
  [`print()`](https://rdrr.io/r/base/print.html) count them, and nothing
  is refused for being unsettled.
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  settles a screening tie as `"include"` and stops on an open
  disagreement; scores can be on any scale, where no level is a safe
  answer to a tie.
- **[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  builds the table
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  takes.** It pairs each judged item’s verdict with the consensus of the
  people’s scores, from a data frame of verdicts or a list of
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  results. It takes a required `judge_config`, the
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  the verdicts were made under: a verdict carries its configuration’s
  `config_hash` but not its `rubric_sha256`, so the rubric check needs
  the configuration. With a rubric configuration the scores must carry
  its `rubric_sha256`, else the call stops with
  `hr_scores_rubric_mismatch`. With a string rubric the scores are
  accepted and a message of class `hr_scores_no_rubric_check` says no
  rubric check was possible.
- **A reference can be built from scores.** The consensus and the coders
  matrix list items in the same order, so
  `hr_reference(cons$item_id, labels = cons$value, coders = hr_scores_coders(s), ...)`
  lines up. A locked reference still refuses
  [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  with `hr_reference_locked`; build a new one from all the scores.
- **[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
  reads a Label Studio JSON export.** Each annotation of the control tag
  you name in `from_name` becomes one row of an `hr_scores` table, built
  through
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  so every check above applies; pass `rubric` to check values against
  its levels. A `choices` tag gives its one choice, and more than one is
  a problem; a `rating` tag gives its rating; any other tag type stops
  the read with class `gr_label_studio_tag`. The task’s `id` becomes
  `item_id`, `completed_by` the rater, `lead_time` the seconds and
  `completed_at` (or `updated_at`) the time. Cancelled annotations are
  dropped and counted unless `keep_cancelled = TRUE`; a skipped task, a
  cancelled annotation with no score, is dropped and counted either way.
  A rater named by email needs `rater_key`, which replaces the email, in
  lower case, with its HMAC-SHA256, or the read stops with class
  `gr_rater_email`; the email is kept nowhere. Predictions, drafts,
  reviews and the task’s data are never read, so a model’s guess never
  becomes a human score. A shape the reader does not know stops it with
  class `gr_label_studio_shape`. `source_sha256` is the SHA-256 of the
  file’s bytes.

### Review samples

- **[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  chooses the benchmark outputs people label.** With
  `purpose = "estimate"` it draws a stratified simple random sample
  without replacement, of runs or of items, and gives each row its
  stratum, its `inclusion_prob` (`n_h / N_h`) and the `draw_seed`, in
  the benchmark’s row order. Feed only these samples to
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  or a benchmark figure. Allocation is proportional, with floors and
  then the largest remainders so the total stays at `n`, or equal, where
  a stratum smaller than its share is taken whole. Rows on the dev split
  stay out of the population. With `purpose = "triage"` the units with
  the highest `priority` come first, every `inclusion_prob` is `NA` and
  the sample carries `reportable = FALSE`, so
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  refuse it; `priority` is refused for an estimate sample. `overlap`
  marks a share of the sample, drawn at random within it, for a second
  person to label. `seed` is required, a whole number in the range
  [`set.seed()`](https://rdrr.io/r/base/Random.html) takes, and the draw
  runs under its own stream with fixed generator kinds, so a seed gives
  the same sample whatever your random state, which is left as it was.
- **[`print()`](https://rdrr.io/r/base/print.html) on a review sample
  says what it can support.** It shows the sample size per stratum, the
  double-labelled count, and for an estimate sample the passing and
  failing outputs to expect against the 50 of each that
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  needs, estimated from the scorer’s verdicts on the population. It
  names the admission route the design allows for a claim that a judge
  stands in for people: the ceiling route, which compares the judge’s
  kappa with people against the kappa between one fixed pair of people
  on the double-labelled units, or the alternative annotator test, which
  needs 3 or more annotators with 30 or more items each. If the strata’s
  probabilities differ, it tells you to pass them to
  `hr_judge_validate(inclusion_prob =)`. A triage sample prints that it
  is not for estimates.
- **[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  reads what each run replied.** It returns the item, arm, run, ledger
  id and the reply to the run’s last model request, read from the run’s
  own trace, for the whole benchmark or the rows of a review sample. A
  run whose last request failed has `output = NA`. A trace that keeps no
  content stops it with `hr_trace_no_content`; it never falls back to
  `outcome`, which is what the scorer saw.
- Seeded errors, catch rates and a review log are not in this release.

### Label sheets: reviewer ids, rubrics and scores

- **`gr_label_sheet(reviewers = )` takes the raters’ ids.** With
  `reviewers = c("r01", "r02")` each rater gets `<name>_<id>.csv`, and
  the `reviewer` column holds the id, so labels read back say who gave
  them. An id may hold ASCII letters (a to z, A to Z), digits, `.`, `_`
  and `-` and must start with a letter or digit; an accented letter, an
  empty id, a path separator or two ids that differ only in case are
  refused with class `gr_bad_setting`. A number of reviewers writes the
  same files as before, byte for byte. A character vector is now always
  read as ids, so `reviewers = "2"` gives one sheet for the rater `2`,
  not two sheets.
- **`gr_label_sheet("judge", rubric = )` writes a sheet from an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).**
  The person writes one of the rubric’s levels in `verdict`. The
  instructions file gives the levels, the criterion, each level’s
  anchor, the pass levels and the worked examples, and every row carries
  `rubric_id` and `rubric_sha256`. The rubric grades against a reference
  answer, so an item column `reference` goes on the sheet as well, a
  blind sheet included, and the instructions point to it. Read the
  sheets back with `gr_read_labels(files, "judge", rubric = r)`.
- **`gr_read_labels(kind = "judge", rubric = )` checks verdicts against
  the rubric’s levels**, or against `levels =` without a rubric. Case is
  ignored only when no two levels differ in case alone, and each verdict
  comes back spelled as the level is. With `rubric`, a row whose
  `rubric_sha256` is not the rubric’s is an error of class
  `gr_bad_labels`. Without either argument a judge sheet is read as
  before, pass or fail.
- **[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  keeps where the labels came from.** The `sources` attribute holds each
  file’s path, the SHA-256 of its bytes and the time it was read, in
  UTC. The columns are as before.
- **[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
  turns read labels into an `hr_scores` table** through
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md):
  `rater_id` from `reviewer`, `value` from the kind’s decision column or
  the one named in `decision`, and the rubric as the scale for a judge
  sheet read with one, so the scores carry its `rubric_sha256`. Rows not
  yet labelled are counted under `dropped`. `source_sha256` is the
  file’s SHA-256 for one sheet, and for several the SHA-256 of their
  sorted SHA-256 values, one per line. Only the files that rows of
  `labels` came from count, so the labels of one reviewer taken out of
  several sheets name and hash that reviewer’s file alone.
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  records each row’s file in a `source_rows` attribute for this. “Human
  scores” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  runs the steps offline.

### Review sheets

- **[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  writes blind sheets for the outputs a review sample chose.** Give it
  the
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
  the
  [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  of its runs and a path. Each reviewer gets a judge sheet with an
  opaque `item_id`, the question, criterion and reference when the
  outputs have them, the output as `candidate`, and `verdict` and `note`
  to fill. `verdict` takes the levels of `rubric`, or pass or fail
  without one, and the instructions file gives the rubric’s text and
  `rubric_sha256`. A blind sheet carries no arm name, no benchmark item
  id, run or ledger id, no judge verdict, score or `correct`, and no
  column about the draw. The rows are in an order drawn from `seed`,
  which defaults to the queue’s `draw_seed` passed through a SHA-256
  digest. `blind = FALSE` adds `arm`, `item`, `run` and the outputs’
  other columns as `model_<name>`, but still leaves out the judge’s
  `verdict`, `judge`, `score`, `correct` and `outcome`, the draw’s
  columns and design columns such as `cluster` and `weight`. It is
  refused for an estimate sample.
- **Shared rows go to one fixed pair of reviewers.** Rows the queue
  marks `double_labelled` go to the first two reviewers; the others are
  dealt out so each is graded once and the work is about even. Nothing
  on a sheet marks a shared row. A queue with double-labelled rows and
  one reviewer stops with class `gr_review_overlap`. `reviewers` takes a
  number or ids, as
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  does; unlike there, every review sheet has a `reviewer` column, one
  reviewer’s included.
- **An assignment file maps each row back to its run.**
  `<name>_assignment.csv` holds the reviewer, the sheet and the run and
  draw behind each row. Keep it from the reviewers.
- **`gr_read_labels(assignment = )` checks the sheets against it.** A
  row filled by a reviewer it was not assigned to is an error of class
  `gr_bad_labels`, and an assigned row missing from a sheet warns with
  class `gr_labels_missing`. Reviewers with different rows read back
  with no warning, where without `assignment` the read warns that a
  reviewer lacks the items the others have. The assignment’s columns,
  such as `row`, `arm` and `inclusion_prob`, are joined to the labels.
  “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  runs the steps offline, from the sample to
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).

### Judge admission

- **[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  writes down what a judge must show before anyone labels.** It holds
  lower bounds on sensitivity and specificity (`sens_min`, `spec_min`),
  the largest swap-inconsistency rate (`swap_max`, 0.10), the claim and,
  for a replacement claim, the route, with `created_utc` and a
  `record_sha256`. `claim = "scoring"` (the default) uses the judge as a
  scorer; `claim = "replacement"` says it stands in for people and takes
  `route = "ceiling"` (with `kappa_margin`, 0.10) or `"alt_test"`.
  [`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  and
  [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  write and read a `"harnessr-judge-registration"` file in the shared
  envelope;
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  describes it.
- **[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  reads a validation record against the thresholds and returns an
  `hr_judge_admission`.** It says whether the judge is admitted, for
  which claim and route, and gives a result and a reason for each
  condition. A scoring claim checks the lower bounds of the sensitivity
  and specificity intervals and the swap-inconsistency rate, and needs
  no double-labelled items. A replacement claim adds the ceiling (the
  judge’s kappa at least the human kappa minus `kappa_margin`) or a
  passing
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
  and says when the record’s ceiling has fewer than the 3 raters the
  test needs.
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  labels as post hoc any threshold given in `...`, a registration made
  after the scores were imported or after the record, and a registration
  other than the one the record names. It never changes the record. The
  print says which routes the record’s design supports.
- **[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  gains `inclusion_prob`, `ceiling` and `registration`.** With their
  defaults the record, its `hash` and its file are the ones harnessr
  made before. Varying inclusion probabilities add
  `sensitivity_weighted` and `specificity_weighted`, design-weighted
  ratio estimates from
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md),
  printed as weighted beside the Wilson intervals; constant ones change
  nothing, and an `NA` (a triage sample) stops with class
  `hr_judge_triage_sample`. `ceiling` takes people’s scores; on the
  double-labelled items one fixed pair gives `human_kappa`, and rotating
  raters give `human_alpha`, labelled as alpha, with the ceiling not
  tested. Under 30 double-labelled items stops with class
  `hr_judge_ceiling_too_small`, and under 50 the print flags the ceiling
  and shows its interval width. `registration` stores its
  `record_sha256` as `registration_sha256`. These fields stay out of
  `hash`; the file’s `record_sha256` covers them.
- **A record made under a registration keeps the import time of its
  scores.**
  [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  passes the scores’ `imported_utc` on as an attribute. Given a
  `registration`,
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  stores it as `labels_imported_utc`, which admission compares with the
  registration’s `created_utc`. Without one the record keeps no import
  time, so a default record is unchanged.
- **Validation stays binary.** A judge on an ordinal rubric is validated
  on the collapse to its pass levels, and the print says so.
- **Judge registrations and admissions are heldout kinds of the run
  store** (see “Run store” above).
- “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  registers a replacement claim before the sheets go out and ends with
  the admission, offline.

### Admission gates scoring

- **[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  gains `admission`.** Pass an
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  result for the judge. With one that passed, the rows stay reportable.
  With one that did not pass, the judge is a triage tool:
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  marks every row `reportable = FALSE`,
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  leaves them out of accuracy (and stops with class `hr_bench_triage`
  when no reportable row is left, or when a confirmatory or registered
  report meets the rows), and
  [`print()`](https://rdrr.io/r/base/print.html) shows their accuracy in
  a `triage` column. An admission made for another configuration or from
  another validation record stops with class
  `hr_judge_admission_mismatch`, and one changed after it was made with
  `hr_judge_admission_hash_mismatch`. The scorer’s trace names the
  admission in `meta$admission`.
- **The default, `admission = NULL`, keeps the rows reportable as
  before.** The first judge scorer built without an admission in a
  session warns with class `hr_judge_not_admitted` that its accuracy is
  triage; later ones do not. The next minor release may change this
  default so that `NULL` marks the rows not reportable.
- **[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  records the scorer’s provenance** in a `scorer_provenance` attribute:
  its kind (`"exact"`, `"judge"` or `"custom"`), its name, `fn_sha256`,
  a SHA-256 of its code, and for a judge its configuration hash, its
  validation record’s `record_sha256`, its admission’s `record_sha256`
  and whether the admission passed. The code hash is over the function
  as [`deparse()`](https://rdrr.io/r/base/deparse.html) writes it with
  source references removed, so it stays the same across sessions, with
  `keep.source` on or off and with or without byte compiling.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes the attribute with the others.
- An admission for a scoring claim read back from its text (as the run
  store will read it) is no longer refused: the reader took `routes` for
  the missing `route`, so the `record_sha256` check failed.
- “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  scores with a passing and a failing admission.

### Benchmark files

- **[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  and
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  keep a benchmark in one file.**
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  on an
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result writes the rows and drops the column types, the attributes and
  the traces, and an RDS file that someone else wrote is not safe to
  read.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes the rows with the type of every column, `param.` columns
  included, every attribute in its order, the benchmark’s trace and each
  run’s trace, in the shared envelope with format `"harnessr-bench"` and
  `hr_schema_version` 1.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes to a temporary name and then renames the file.
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  takes the path or the JSON text and returns an `hr_bench` whose
  columns and attributes, the traces aside, are
  [`identical()`](https://rdrr.io/r/base/identical.html) to the
  original’s, so
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
  [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  and `hr_drift_check(frozen = )` give the same results. The traces come
  back as
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads a saved trace, as records that take no new requests. The reader
  parses JSON only, never calls
  [`readRDS()`](https://rdrr.io/r/base/readRDS.html), refuses a field
  the format does not define outside `extra` with
  `hr_file_unknown_field`, a newer version with `hr_file_newer`, and a
  file over 256 MB with `hr_file_too_large`. A CRLF line end inside a
  string reads back as LF, as in every canonical file, and a value the
  file has no type for, such as a date column or a factor with a missing
  level, is refused before anything is written with
  `hr_bench_unsupported`. Both functions refuse an attribute named
  `dim`, `dimnames`, `levels` or `tsp`, which R gives a meaning of its
  own.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged. See “Keeping a benchmark” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).

- **A saved trace keeps its escalation state.**
  [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  reads the raises of a run from the state an
  [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  policy keeps on the trace, which
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  did not write, so a trace read back had an empty log.
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  now writes it as a top-level `effort_state` field when a policy sent a
  request on the trace, and
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads it back. A trace no policy ran on is written as before, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged.

### Credentials in command steps and stored copies

- **[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  hides more credentials from the program it runs.** It unset only
  `OPENAI_API_KEY`. It now unsets, for the call, every variable whose
  name ends in `_API_KEY`, `_TOKEN`, `_SECRET`, `_PASSWORD`, `_PAT` or
  `_SECRET_ACCESS_KEY` (in any case), the common provider variables such
  as `ANTHROPIC_API_KEY`, `GITHUB_PAT` and `HF_TOKEN`, and any variable
  whose value is one of your `api_headers` values, or the key set with
  `options(harnessr.api_key =)`, of 8 characters or more, and puts them
  back after it. A program that read one of these variables finds it
  empty; pass what it needs another way. The step’s note in the trace
  gains `hidden_env`, the number of variables hidden, never their names
  or values.

- **Three more name endings are hidden by default: `_SECRET_KEY`,
  `_PASSWD` and `_CREDENTIAL` or `_CREDENTIALS`**, in any case, so
  `STRIPE_SECRET_KEY`, `DB_PASSWD` and `AWS_CREDENTIALS` no longer reach
  the program. This changes what a command sees: a program that read one
  of them finds it empty. That includes
  `GOOGLE_APPLICATION_CREDENTIALS`, the path to the key file that gcloud
  and the Google client libraries need, so a program that calls Google
  through them finds no credentials. To let a program see one again,
  name it in `hr_options(command_env_keep =)`, which also hides every
  variable the list does not keep (see below).

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_hide_env` and `command_temp_home`.** `command_hide_env`
  adds regular expressions matched against variable names to the list
  above. `command_temp_home = TRUE` runs the program with `HOME` (and
  `USERPROFILE` on Windows) set to an empty folder made for the call, so
  it does not read your configuration files or stored logins. Both are
  off by default. See “Credentials and the program” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md).

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_env_keep`**, `NULL` by default. Given a character
  vector, a command step shows the program only the variables it keeps
  and hides every other one for the call, putting them back after it.
  Each entry is a regular expression matched against the whole name,
  with regard to case except on Windows. A kept variable that a name
  pattern would hide is shown; a provider variable, or one holding an
  `api_headers` value or the `harnessr.api_key` key, needs its exact
  name in the list.
  [`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gives a starting list. Under `mask_secrets` only the values of
  variables hidden as credentials are masked.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_hide_url_credentials`**, off by default. Turned on, a
  command step also hides a variable whose value is a URL with a user
  and a password (one that matches `://[^/:@]+:[^@]+@`), such as
  `DATABASE_URL=postgres://user:pass@host/db`. It is off because a
  program that connects to a database through such a variable stops
  working when it is on.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `mask_secrets`**, off by default. Turned on, it replaces
  key-shaped strings (OpenAI, Anthropic, GitHub, Google, Slack and
  Hugging Face keys, AWS access key IDs, JSON web tokens and the token
  after `Bearer`) with `<masked>` in the output a command step keeps, in
  the file
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes and in a printed trace. A command step’s output also has the
  values of the variables hidden as credentials masked; a variable
  hidden only because `command_env_keep` does not keep it is not. The
  step’s note records `masked`, a saved trace a top-level `masked`, and
  the print a `masked:` line, each a count. The trace in your session,
  the cache and every cache and replay key keep the text as it was, so a
  replay of a masked file still finds its replies. A later step that
  reads a command step’s `$check` gets the masked output, so a prompt
  built from it changes with the setting. Turn it on before you share a
  trace or a step’s output, since an error body or a program’s output
  can echo a key. Off, every copy is byte for byte what it was.

### Command results: failures, fingerprint and digest

- **A command step’s result gains `failures`, `fingerprint` and
  `stderr_hash`.** `failures` is a data frame with the columns `test`,
  `location` and `message`, one row per testthat failure or error header
  the run printed on stdout, with the first line of the message. The
  parse reads the headers the default, `"progress"` and `"check"`
  reporters print. Other formats give zero rows unless they print the
  same headers, as the `"stop"` reporter does; the `"summary"` reporter
  and `parse = "exit"` give zero rows. The headers come from stdout, so
  the program can print false ones. `fingerprint` is a hash of the
  status, the counts and the failing tests’ names under `"testthat"`, or
  of the status and the exit code under `"exit"`, so timings in the
  output leave it alone. `stderr_hash` is a hash of stderr before
  masking. The `step.command` note gains `fingerprint` and
  `stderr_hash`. With `mask_secrets = TRUE`, `failures` is masked with
  the output.

- **Each line of a hidden value that spans lines is masked on its own**,
  in the output and `failures` under `mask_secrets = TRUE` and in
  [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  under either setting, when the line has 8 characters or more. A
  credential such as a PEM key or a JSON file can span lines, and a
  failure message or a 64 KB cut can hold part of it.

- **An element of `argv` that equals the value of a variable hidden as a
  credential is masked** in `$check`, `attr(output, "hr_held")` and the
  trace’s `argv_hash`, whatever `mask_secrets` says. The program still
  gets the value as written.

- **[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  gains `expect_pass`**, `NULL` by default. With `parse = "testthat"`,
  `"passed"` then also needs a `PASS` count equal to `expect_pass` and
  no warning or skip. Under `parse = "exit"` the step refuses a count
  with an error of class `hr_expect_pass_exit`. An exact count stops
  only a forger who does not know it, and the count can be guessed; “A
  check the code under test can forge” in
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  shows both.
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  gains the setting, so it lists 265.

- **New `hr_command_digest(x, max_chars = 2000)`** turns a command
  result into text for a prompt: the status, the counts, one line per
  failure as `test (location): message`, and the end of the output, cut
  by whole lines to fit. It masks the values of hidden credentials and
  key-shaped strings under either `mask_secrets` setting, before any
  cut, and leaves out `argv`, `fingerprint` and `stderr_hash`. The
  revise step in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  sends it in place of the raw output.

- **Command step fingerprints and the hashes of chains that hold a
  command step change once**, since the step’s code changed. A command
  step sends no request, so request bytes and cache keys stay as they
  were.

### HTML reports of runs

- **[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  writes a trace as one HTML page.** The page gives the run’s id, start
  time, models, the version that recorded it, the source file’s name and
  two masking counts, then a summary table, the cost by model with a
  note for each unpriced model, any refusals, budget stop and errors
  with their reasons, each request in a closed disclosure with the
  parameters it was sent with, and the table of
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md).
  It takes a trace or anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads for one trace. The file has no JavaScript, images or remote
  resources, and each table scrolls in its own box so the page reflows
  on a narrow screen. Key-shaped strings are masked in every report,
  whatever `hr_options("mask_secrets")` says, before the text is
  escaped. `text = "none"`, the default, leaves out prompts, replies,
  event detail, actor names and the configured paths and addresses. It
  keeps errors and refusal reasons as recorded, with those names, paths
  and addresses replaced; a provider’s error body can quote the request.
  `text = "collapsed"` adds each prompt and reply in a closed
  disclosure. It returns the path and never opens a browser. See “A
  report of a run” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).
- **[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reports several traces and benchmarks.** Give it a vector of paths, an
  unnamed list of traces or paths, a named list of traces or paths such
  as `attr(bench, "traces")`, or an `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  or
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).
  The page starts with a table of runs grouped by the arm each trace
  recorded in `meta$recipe`, with each run’s status in words, calls,
  errors, tokens and cost, then gives each trace a section of its own,
  headed by the arm, item and run it recorded. A run that used a model
  with no price shows a dash for its cost, and a note under the table
  says why. A benchmark adds its own trace as a header, summary and cost
  of the whole benchmark; each run’s requests and events are under that
  run. A parsed trace is a named list and stays one trace. An input that
  is still not a trace, including a path or an entry
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  cannot read, raises `hr_report_unsupported`.
- **`hr_trace_html(conversation = )` adds a conversation section.** Give
  it a live
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).
  The section lists the turns with role, origin, tag and tokens, a
  column “in the last request” (the `sent` column of
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html), which
  describes the last request only) and how the next request would send
  each turn. Then it shows what each request carried, from the turns its
  trace step records: a request sent before a restart shows the turns it
  masked then. The `"conversation.*"` steps follow, and a conversation
  that keeps a ledger adds a count of items under each of the four
  statuses, the items and the log of changes. Turn and ledger text
  appear only with `text = "collapsed"`, masked first. A trace with
  `"conversation.*"` steps and no `conversation` gets a section that
  lists those steps alone. The section makes no request.

### Saved traces

- **[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes the file whole or not at all.** The JSON goes to a temporary
  file in the same directory, which is then renamed, as the cache writes
  its entries. An error or an interrupt during the save leaves any file
  already at the path as it was and removes the temporary file. A file
  already there keeps its permissions, and a path that is a symbolic
  link is followed, so the link stays. A save that fails raises an error
  of class `hr_trace_unsaved` that gives the reason.

- **A saved trace records its `utc_offset`.**
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  adds the recording session’s offset from UTC, in seconds, so the local
  steps of a run read back in another time zone are placed in time.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged and leaves the field out, so the JSON of a trace in your
  session and every recorded run fixture stay as they were. A file is
  one field longer than before.

- **[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads a saved trace back.** It takes the file
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  wrote, the JSON text of a trace or an answer, or the parsed list, and
  returns a trace of class `c("hr_trace_saved", "gr_trace")`.
  [`print()`](https://rdrr.io/r/base/print.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  work on it as on a live trace. The counters come from the file’s
  summary, the governor is read back as an
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
  and fields a file lacks are `NULL` or `NA`. `source`,
  `legacy_version`, `usage_provenance`, `params_kind` and `tz` say where
  it came from and what the file could not record; see
  [`?hr_trace_read`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).
  Only JSON is read: a trace saved with
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html) is not, and
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) keep
  working on one you load with
  [`readRDS()`](https://rdrr.io/r/base/readRDS.html) until 1.0.0.

- **A trace read back takes no new requests.**
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md)
  refuse it with an error of class `gr_trace_readonly` before they send
  or record anything, and every function that records into a trace
  refuses it too.
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  saves it again, under its `run_id`. Traces made with
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  are unaffected.

### Trace events

- **[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  lists what a run did besides its requests.** One row per local step,
  error, refusal and budget stop, in the order they happened, with the
  columns `step`, `at`, `at_utc`, `kind`, `label`, `detail` and `note`.
  Every local step is listed under its own label, whether the core, the
  document layer or your code wrote it. An error sits at its step, a
  refusal follows the step recorded immediately before it and has no
  time, and the budget stop is last. Each refusal in a trace now records
  `after_step`, the number of steps the trace held when it was refused,
  and a refusal folded in from a benchmark, a batch or another stage
  keeps its place, since that number moves with the steps it came with.
  `at_utc` is `NA` when the trace does not know its offset from UTC.
  `detail` is one line of at most 200 characters. A signal row’s note
  says it is advisory and uncalibrated, and an agreement signal’s adds
  that agreement cannot detect shared errors. It takes a trace or
  anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads.
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows it under “Events of a run”.

### Answer notes

- **[`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
  returns the status, partial reasons and not-found wording that
  [`print()`](https://rdrr.io/r/base/print.html) shows.** A list with
  `status` (`"full"`, `"partial"` or `"not_found"`), `partial`,
  `not_found`, `reasons` (why the answer is partial, one per element)
  and `not_found_wording` (the sentence shown in place of the marker, or
  `NA`). [`print()`](https://rdrr.io/r/base/print.html) takes its
  wording and reasons from the same internal source, and its output is
  unchanged. For a partial answer the wording does not show that the
  document lacks the answer: when every request failed, no answer came
  back, and `reasons` says why.
  [`print()`](https://rdrr.io/r/base/print.html) also flags a premise
  the document contradicts, which the notes leave out; check
  `answer$premise`. Anything but a `gr_answer` is an error of class
  `gr_bad_answer`.
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  shows it under “Checking the answer”.

### App

- **The app reads its folders from `HARNESSR_DOC_ROOTS`.** The old name,
  `GPTREAD_DOC_ROOTS`, is no longer read. If only the old name is set,
  the app prints a one-line notice that names the new one, shows it
  under the folder menu and uses the default folder (`~/Documents`, or
  your home directory). Rename the variable where you set it.
- **The app takes the notes beside each answer from
  [`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md).**
  The partial reasons and the not-found wording are the words
  [`print()`](https://rdrr.io/r/base/print.html) uses, read through the
  exported function. If the helper fails, the answer’s line and a
  notification show its error, and for a partial answer so does the
  comparison table’s `partial_because` column. The app used to fall back
  silently, showing no reason and the raw marker for the answer.
- **The app calls no internal function.** It writes the history download
  with its own copy of the package’s UTF-8 writer, so the file keeps
  non-ASCII text in a C locale as before. A test fails if any file under
  `inst/` calls `harnessr:::`, and it runs on the tests workflow.
- **The app’s Trace tab shows tables and downloads a report.** The tab
  shows the latest run’s trace as
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  and
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  tables. “Download report” saves the page
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  writes, with no prompts or replies. The raw JSON, which the tab used
  to print, is now the “Download trace JSON” button. A trace that cannot
  be read shows its error above the tables.
- **The app’s page names its language, title and answer region for
  screen readers.** The page declares English (`lang="en"`), its title
  is “harnessr document questions”, and the answers sit in a log region
  named “Answers”. The help text under the controls is darker grey, at
  6.42:1 contrast on the sidebar where it was 4.11:1; every colour the
  app sets now reaches 4.5:1.

### Chat turns

- **[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  sends one user turn and returns the rows it added.** The result is
  your turn and the reply as rows of `as.data.frame(conv)`, with the
  same columns; `sent` describes the last request only, and the
  request’s result is attached as the attribute `"result"`. The
  conversation is an environment, so the call updates it in place. A
  failed or refused request stops with an error of class
  `hr_chat_turn_failed`, and your turn is taken out of the history
  again, so the next turn continues from the last reply. A request that
  went out and failed still counts in `conv$requests`, the trace and
  `sent`. One turn sends one request: a conversation that summarises old
  turns or has the model propose ledger changes is refused with
  `gr_bad_setting`. With
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  it runs offline, and `hr_trace_html(conv$trace, conversation = conv)`
  saves a report of the chat. “One turn at a time” in
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  shows it.

### Documentation

- **The guides are reorganized.**
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  keeps measuring and comparing configurations: references, benchmarks,
  the report, drift and signals. A new guide,
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  (“Judges and human review”), takes the judge, its validation, rubrics,
  human scores, review samples and sheets, and admission. A new guide,
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  (“Saving and sharing runs”), takes trace files and the HTML report
  from
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
  the benchmark file from
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
  and the run store and “Files harnessr writes” from
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).
  A new overview,
  [`vignette("articles")`](https://elkronos.github.io/harnessr/articles/articles.md)
  (“All articles”), says what every guide covers and where each feature
  lives, and the site’s Articles menu starts with it in place of the
  “More articles” link at the bottom. Each moved section keeps its
  anchor.

- **Rules for new file formats.** “Files harnessr writes” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  sets out the canonical JSON that every portable `*_sha256` hash covers
  (keys sorted by UTF-8 bytes, no whitespace, numbers as
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes them), the envelope each new format carries (`format`,
  `hr_schema_version`, `harnessr` and an `"extra"` object for your own
  fields) and the error classes a reader raises, such as `hr_file_newer`
  for a file from a newer harnessr. Eight test vectors give an R value,
  its canonical text and its SHA-256, so a program in another language
  can check its output. The rubric file is the first format to use them.

- **A diagram of one request.**
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows the steps of an
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  request in order: the count and cap, the governor before the cache,
  the cache, the governor on a miss with the reserves, the client and
  its retries, the trace step and a context overflow. The layers diagram
  on the README now names ten areas of the core, in the order of the
  core guides, and the document run diagram lists `reserve_calls` and
  `reserve_usd` with the other limits.

- **A shorter README.** It shows how to install the 0.7.0 release or the
  development version, makes a first call and shows its trace, then
  answers a question about the bundled example with
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  a block CI checks against real output. It says which limits a call is
  held to and how a saved trace replays offline. The
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  and hand-built recipe examples move to
  [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md).

- **The guides show how code under test can forge a command check.** A
  new section of
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
  “A check the code under test can forge”, runs a draft that reads as
  `"passed"` in a visible and a held check: under `parse = "exit"` it
  quits with status 0, and under `parse = "testthat"` it prints a fake
  summary line and quits before any test, even with
  `stop_on_failure = TRUE`. A result reported from the process that
  loaded model code is advisory against a deliberate forger, held or
  not. The section names the two options that narrow the gap and what
  each misses, and the two that do not stop a forger.
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  adds a static pre-check and a result-file example. The guides and
  [`?hr_step_command`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  now say which variables are hidden and what hiding misses (a
  credential under another name, such as `DB_PASS`, and files under your
  real home, which `command_temp_home = TRUE` hides from a lookup
  through `~` but leaves readable by full path), and that hiding and
  masking are not a security boundary. The coding example in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  is now “A draft, check and revise chain”, since it runs one revise
  pass, and the guide says its comparison with the first draft is not
  matched in cost and has no resample arm.

## harnessr 0.7.0

harnessr 0.7.0 is the first release under the name harnessr. It reframes
readgpt as a harness for model calls (clients, limits, a response cache,
replay, traces and evaluation) with the document layer built on it. The
sections below start with the changes that break code written for
readgpt 0.6.0 or change its results, then the new features, then fixes
and documentation.
[`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
lists what to change in your code.

### The package is now called harnessr

- **The package is now called harnessr.** readgpt grew a general core
  for model calls (clients, spending limits, a response cache,
  recordings that replay offline, traces) under its document-reading
  layer, and the new name says so. Load it with
  [`library(harnessr)`](https://github.com/elkronos/harnessr). The
  GitHub repository is renamed to `elkronos/harnessr` too, and GitHub
  sends the old address there, so
  `remotes::install_github("elkronos/harnessr")` installs it and the old
  `elkronos/readgpt` still works. The website moves to
  <https://elkronos.github.io/harnessr/>. The core functions that began
  with `gr_` now begin with `hr_` (see “Renamed core functions”).
  Classes, arguments and prompts keep their names.

- **`readgpt_example()` is now
  [`gr_example()`](https://elkronos.github.io/harnessr/reference/gr_example.md)**,
  which returns the same path to the bundled example document. The old
  name is removed (see “Removed”).

- **Requests, cache keys and recordings are unchanged by the rename.**
  Every request is sent as 0.6.0 sent it, and the corpus store key is
  the one 0.6.0 computed. The response-cache and replay keys change in
  this release (see “Cache and replay keys” below), and the keys 0.6.0
  computed are still looked up, so a warm cache, a recording made for
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  and a
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  store all keep answering.

- **Two options are renamed**: `readgpt.api_key` is now
  `harnessr.api_key`, and `readgpt.allow_local_urls` is now
  `harnessr.allow_local_urls`. The old names are no longer read (see
  “Removed”).

- The help pages now suggest `tools::R_user_dir("harnessr", "cache")`
  for a cache that lasts. With that directory set, entries readgpt kept
  in `tools::R_user_dir("readgpt", "cache")` are read too, after it; new
  entries are written only to the new directory, and the old one is
  never cleared. The per-session default is now
  `file.path(tempdir(), "harnessr-cache")`.

- Text that named the package now says harnessr: the URL fetcher’s user
  agent (`harnessr/<version>`), the audit report’s title and footer,
  messages, and the Shiny app’s title. A trace’s `meta` still records
  the version under `readgpt`, so traces written before and after the
  rename read the same way.

### Renamed core functions

The 27 core functions that still began with `gr_` now begin with `hr_`,
like the rest of the core layer. Document-layer functions such as
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
keep `gr_`.

| Old name | New name |
|----|----|
| `gr_api_key()` | [`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md) |
| `gr_backend_client()` | [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md) |
| `gr_budget()` | [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md) |
| `gr_cache()` | [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md) |
| `gr_cache_clear()` | [`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md) |
| `gr_cache_client()` | [`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md) |
| `gr_cache_stats()` | [`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md) |
| `gr_call()` | [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) |
| `gr_client()` | [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md) |
| `gr_count_tokens()` | [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md) |
| `gr_ellmer_client()` | [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md) |
| `gr_embed()` | [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md) |
| `gr_estimate_cost()` | [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md) |
| `gr_mock_client()` | [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md) |
| `gr_model_info()` | [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md) |
| `gr_model_limits()` | [`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md) |
| `gr_models()` | [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md) |
| `gr_options()` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) |
| `gr_register_model()` | [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md) |
| `gr_replay_client()` | [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md) |
| `gr_set_tokenizer()` | [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md) |
| `gr_tokenizer()` | [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md) |
| `gr_trace()` | [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md) |
| `gr_trace_cost()` | [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md) |
| `gr_trace_save()` | [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md) |
| `gr_trace_summary()` | [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md) |
| `gr_truncate_tokens()` | [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md) |

- The old names are gone, with no alias, so a script that calls
  `gr_call()` stops with “could not find function”.
- Class names and condition classes keep `gr_`:
  `inherits(hr_mock_client(f), "gr_mock_client")` is `TRUE`, and a
  handler for `gr_call_cap` catches the same condition as before.
- Caches, traces saved with
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  replay cassettes and signal calibrations written by earlier versions
  still load.

### Removed

The v1 functions (`answer_question()`, `parse_text()` and the
`gpt_read_*()` family) are removed. Each one warned in 0.6.0 and pointed
to its replacement; calling one now is an error. `readgpt_example()` and
the options `readgpt.api_key` and `readgpt.allow_local_urls` go with the
rename and had no deprecation period: the old function no longer exists,
and harnessr ignores the old options. Caches, recordings and stores
written before the rename still read: the `readgpt-cache-v2` and
`readgpt-replay-v1` keys and the cache directory
`tools::R_user_dir("readgpt", "cache")` are still looked up, and the
corpus store key is computed as before.

| Removed | Use instead |
|----|----|
| `answer_question()` | [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md), or [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) for several recipes |
| `parse_text()` | [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md), then [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md) |
| `gpt_read_chunked()` | [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md) with `reader = "map_reduce"` |
| `gpt_read_retrieval()` | [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md) with `reader = "skim"` |
| `gpt_read_hierarchical()` | [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md) with `reader = "hierarchical"` |
| `gpt_read_multipass()` | [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md) with `reader = "ensemble"` |
| `readgpt_example()` | [`gr_example()`](https://elkronos.github.io/harnessr/reference/gr_example.md) |
| `options(readgpt.api_key =)` | `options(harnessr.api_key =)` |
| `options(readgpt.allow_local_urls =)` | `options(harnessr.allow_local_urls =)` |
| the `gr_deprecated` warning class | none: nothing warns about an old name now |

### Built-in models carry limits and no prices

Providers change prices more often than harnessr is released, so
harnessr no longer ships them. You set the prices you pay.

- The built-in models now come from `inst/extdata/models.csv`: context
  window, output cap, kind, reasoning, temperature support and embedding
  dimensions, checked as of 2026-08. Their limits are unchanged. Their
  `input_usd` and `output_usd` are `NA`, so
  [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  returns `NA` for them until you set prices, and under a `max_cost_usd`
  limit a request to one is sent with a warning (below).
- New `hr_load_models(file)` registers models from a CSV file. A row may
  name a built-in model and give only `input_usd`, `output_usd` and
  `as_of`: the model keeps its limits and gains the prices. A malformed
  file stops with an error of class `hr_bad_models_file` naming the row
  and column, and registers nothing.
  [`?hr_load_models`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  documents the format.
- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  prices a known model without its limits:
  `hr_register_model("gpt-4o", input_usd = 2.5, output_usd = 10)` keeps
  gpt-4o’s context window, output cap and other fields. Leaving out
  either limit changes the current entry and keeps every value you leave
  out. A call that gives both limits works as before.
- A built-in models file that cannot be read stops the package from
  loading, with an error of class `hr_bad_models_file`, instead of
  leaving the registry empty.
- New option `allow_unpriced` (`TRUE`). Under a spending limit, a
  request to a chat model with no price is sent, as in 0.6.0. The trace
  prices it `NA`, and the first such request to each model in a session
  warns with class `hr_unpriced_model` that the spending limit does not
  cover the model until you set its prices. Token and call limits still
  apply: set `max_tokens_total` to bound such a run. A read gives this
  warning before it starts, and no longer adds a `gr_cost_uncheckable`
  warning on every run. `hr_options(allow_unpriced = FALSE)` or
  `hr_governor(allow_unpriced = FALSE)` refuses such a request instead,
  with a condition of class `hr_unpriced_model`, and
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  then stops before its first request.
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md),
  replays and embedding models with no price are never refused or warned
  about. An ellmer chat is priced as the model it was built with,
  whatever a spec names. With `parallel = TRUE` the workers do not
  repeat this warning or the stale price warning, and it names the limit
  you set, not a worker’s share.
- New option `price_max_age_days` (120). A cost computed from prices
  older than that, counted from the first day of their `as_of` month,
  warns with class `hr_stale_price`, once per model per session. `NULL`
  turns the warning off. Set the current prices again to clear it.
- To set prices, call `hr_register_model(id, input_usd =, output_usd =)`
  for one model, or keep a CSV file of prices with an `as_of` column and
  load it with
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  at the top of each script. “Prices” in
  [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
  walks through both, checking prices with
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
  unpriced models and stale prices.
  [`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
  lists what changes for code written for 0.6.0. The guides, the README
  and the examples set illustrative prices before they show a cost.

### Cache and replay keys

- **[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes a `draw_index`** for the draws of a sampled request: 0, the
  default, for an ordinary call, and 1, 2, … for repeated draws. Above 0
  it is part of the response-cache key, so N identical calls with draw
  indexes 1 to N are N cached replies; before, a cache returned the
  first reply N times and anything that compared them saw perfect
  agreement. A handler finds it in `params$draw_index` and the trace
  records it in the step’s `params`; at 0 neither carries it, so an
  ordinary call is unchanged.

- **Stages send their requests at their trace’s draw.**
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  each record on a trace of their own and send their requests at the
  draw index and draw scope of the trace they are given, and the items
  of a parallel batch carry the run’s draw index and scope the same way,
  so under an
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  each run of a benchmark gets its own replies. Requests made without a
  draw index are unchanged, and so are their cache keys. A recording
  made without per-draw keys is answered, for a later draw, with its
  replies in recorded order.

- **The response-cache key is now `harnessr-cache-v3`**, a SHA-256 hash
  (64 hex digits) in place of xxhash64. Entries written under the old
  key (`readgpt-cache-v2`, by readgpt 0.6.0 and earlier builds of
  harnessr) are still read for calls with no draw index: a call that
  finds nothing under its new key is looked up under the old one. The
  first reply found that way in a session warns once for the cache, with
  class `hr_legacy_key`, and
  [`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md)
  has a new column, `legacy_hits`, that counts them. Old entries are
  never rewritten, new ones are written under the new key only, and
  [`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md)
  removes both.

- **The replay key is now `harnessr-replay-v2`**, and covers the
  temperature (once the session default is filled in), the output cap
  asked for and the JSON schema as well as the messages, model and
  effort. A replay under another temperature, cap or schema now misses
  instead of being answered with the recorded replies. Each model step
  of a trace records its key as `replay_key`. A step recorded before
  that is looked up by the old key (`readgpt-replay-v1`: messages, model
  and effort), with one `hr_legacy_key` warning per recording in a
  session and a count in `$stats()$legacy_hits`. A replay’s own trace
  records a reply found that way, or one repeated under
  `on_exhausted = "flag"`, without a `replay_key`, so a replay of that
  trace still goes through the old key, or still runs out of replies. A
  miss on a prompt recorded for the model at the effort asked for says
  the temperature, output cap or schema differ, names the recorded
  settings next to the ones this call asks for, and says which of them
  differ. Where the schema differs, the recorded cap is given as the cap
  that was sent, which may be the model’s limit rather than the cap
  asked for.

- **A replay that runs out of recorded replies is an error.** A call
  past the last reply recorded for its request, or for a draw that was
  never recorded, raises `hr_replay_exhausted`. It used to repeat the
  last reply, so a replay making more calls than the recorded run looked
  like an exact reproduction. `hr_replay_client(on_exhausted = "flag")`
  keeps the old behaviour, counted in `$stats()$repeats`. A call with a
  `draw_index` above 0 is answered with the reply recorded for that
  draw, or the k-th reply to the request in a recording made without
  draw indexes.

### Other changes to requests and results at the default settings

Each change below alters what a run at the default settings sends or
returns, so a cache or a recording made before it can miss, or a figure
can move.

- **A JSON reply must fit the schema the request sent.** Every call that
  asks for JSON (screening, claims, outlines, preview plans, rerank,
  iterative reading, model segmentation, extraction) now checks the
  reply’s types, `enum` values and `required` fields, through nested
  objects and arrays, before using it. A reply that fails is treated as
  a reply that did not parse: the reader takes its failure path, and the
  reply is not cached, so running again asks again. A cached reply that
  fails is asked again too. It used to be enough for a reply to be a
  named object, so `{"decision": "probably"}` was a screening reply and
  was stored as one. Some replies that used to be read leniently are now
  failed calls: a screening decision outside `include`, `exclude` and
  `unclear` (it was read as “unclear”), a text field sent as an array or
  object in `iterative`, `rerank` and
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  (it was joined into one string), and a proposition list sent as an
  array of arrays (the batch is kept as written). Where a reader reports
  why a call failed, it now says where the reply broke the schema, as in
  `$.groups[0]: expected array, got 1`.
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  still reads each field’s value itself, so “1,204” in an integer field
  is still 1204 and an undeclared value is still reported as one it
  could not read; only the shape of its replies is checked.

- **Comparing vectors of different lengths is an error.** Cosine
  similarity cut both vectors to the shorter length, so a lexical
  fallback vector scored against an API embedding gave a plausible
  number from two unrelated spaces. It now stops with an error of class
  `hr_dim_mismatch`. The readers already kept the query and the chunks
  in one space; `iterative` now also falls back to word overlap for a
  round whose query came back with no vector.

- **[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  computes kappa on kept against excluded.** 0.6.0 took kappa over the
  screener’s three labels (include, unclear, exclude) against the
  person’s two, so every `"unclear"` counted as a disagreement, while
  sensitivity in the same object counted an unclear record as kept. The
  primary table is now kept (include or unclear) against excluded, the
  definition sensitivity uses, and `$agreement$strict` holds strict
  include against the rest as a secondary table. On the eight-record
  example in
  [`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  kappa moves from 0.33 to 0.50. 0.6.0’s figure is no longer reported.

- The `references` cleaner, in the `"academic"` and `"legacy"` presets,
  now cuts at a Markdown heading such as `## References` or
  `### 7. References`, with or without closing `#` marks, and not at a
  line inside a fenced code block, such as a `# references` comment. It
  matched only a line that held the word alone, so a Markdown document
  kept its reference list under both presets. The example report ends
  with `## References`, so under `"academic"` it now sends 62 fewer
  prompt tokens than under `"standard"`, not 26. The `research` and
  `legacy` recipes send shorter requests for such a document, and so do
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  whose default recipe is `research`: at their defaults their requests
  and cache keys change for a Markdown document with a references
  heading in its last 60%, so a
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  built before this misses for those documents. Requests under the
  `"standard"` preset, the default of
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  do not change. The cleaner no longer cuts a Markdown file at a line
  indented four or more spaces (” \# References”), which in Markdown is
  code, not a heading. PDF and plain text still allow any indent.
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  tells the cleaners what read the file in `.source_type`.

- The claims and writing prompts now show each extracted value with its
  check and its quote, as
  `n: 120 (verified quote: "We enrolled 120 people.")`, when they are
  given a
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result. This changes what is sent at the default settings: every
  claims and section request made from an extraction carries the quotes,
  so its cache and replay keys change and earlier cached replies for
  these requests are not reused. A bare table carries no quotes and is
  sent as before.

- Claims are ranked by the certainty of their direction tally, not by
  how many studies vote. Each claim in `gr_claims()$claims` gains
  `sign_p`, the exact two-sided sign test of `n_support` of
  `n_support + n_contradict` studies, and `low_power`, `TRUE` for a
  tally of 5 studies or fewer, where no split can reach p \< 0.05.
  Sections rank their claims by `sign_p`, lowest first, then by study
  weight, so a 5-of-5 claim now ranks above a contested 3-to-3 one. A
  claim that more of its studies contradict than support ranks after
  every other, the least contradicted first, since `sign_p` is two-sided
  and would rank 1 supporting and 8 contradicting (p = 0.039) above 5
  of 5. [`print()`](https://rdrr.io/r/base/print.html) gives each
  claim’s tally and p (5 of 5 prints p = 0.0625) and warns of low power,
  citing Campbell et al. 2020 (SWiM, <doi:10.1136/bmj.l6890>) and Boon
  and Thomson 2021 (<doi:10.1002/jrsm.1458>); the audit report adds
  `sign_p`. This changes what is sent at the default settings for a
  section given claims in a different order: the claims block lists
  them, and assigns their sentence budgets, by the new rank.

- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  gains `moderators`, last: the columns you expected, before reading, to
  explain a disagreement. Each moderator a claim names is now tested, in
  `$moderators`: `declared` (named in `moderators`) or `exploratory`
  (not declared, or one study against one), Fisher’s exact `fisher_p` of
  the split, `min_p`, the smallest p a split with those numbers of
  studies can give, and `holm_p`, Holm’s adjustment over the declared
  moderators. `$claims` gains `moderator_status`.
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report
  give the tests and list the ICEMAN items (Schandelmaier et al. 2020,
  <doi:10.1503/cmaj.200077>) to assess each moderator against; harnessr
  scores none of them. The writing prompt marks an exploratory
  moderator, `distinguished by: design (exploratory)`, which changes
  what is sent at the default settings for a section whose claims name a
  moderator, since with no `moderators` declared every moderator is
  exploratory.

- Claims reconciled across batches are no longer merged when they differ
  in direction, between findings, or in the population they name
  (adults, children, adolescents, infants, older people, women, men,
  students, from the claim and its scope), whatever the reconcile reply
  grouped; such a group is split, with a `gr_claims_kept_apart` warning
  and a `note` on each part. Direction is read from words on three axes:
  a null finding (“has no effect”, “did not improve”, “ineffective”,
  “unchanged”) against an effect, a benefit against a harm (“benefits”,
  “harms”), and a rise against a fall (“raises”, “reduces”). “Improves
  depressive symptoms” and “reduces depressive symptoms” stay together,
  and so “improves Y” and “reduces Y” are not told apart; a population
  outside the list is not recognised. A merged claim takes the wording
  of the member most studies support, then the one fewest contradict,
  then the first in a fixed order, instead of the longest, so the claims
  no longer depend on the order of the table. This changes what is sent
  at the default settings when claims come from more than one batch and
  the reconcile reply merges or groups them: the merged claim’s wording,
  and the number of claims where a group is split, feed the
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  prompts, so those requests, and their cache and replay keys, differ
  from before.

- The blocks of a PDF page OCR read now have `kind = "ocr"` (headings
  keep `"heading"`), as the blocks OCR reads from a Word file’s images
  and from image files always had. This changes the blocks of a document
  at the default settings when tesseract and magick are installed and a
  page is OCR-ed: it is a fix, since the blocks did not say their text
  came from OCR, and no text and no request changes. Without tesseract
  nothing changes.

- [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  given one named argument whose value is a list now sets that option.
  It used to read the list as a set of options to restore, which only an
  unnamed list should be.

- **An `effort` map that names no declared call is an error.** A name in
  `gr_read_spec(effort =)` (and the `effort` of
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md))
  must be a declared stem, a part of one up to a dot (`"synthesise"`,
  `"segment"`), or a label under one (`"reduce.level1"`). Anything else
  stops with an error of class `hr_unknown_effort_key` that lists the
  stems. readgpt 0.6.0 accepted such a name and matched no call, so a
  misspelt `c(extrac = "low")` sent every extraction call at the
  provider’s default with nothing said. An effort map that names the
  calls of a reader or segmenter of your own needs that module
  registered first, with its labels in `calls`.

- **A message given as content parts sends the text of its parts.**
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  turned `content = list(list(type = "text", text = "hello"))` into the
  R source of the list and sent that to the provider, and the checks of
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  read it too. The text parts are now joined by newlines. A part with no
  text, such as an image, stops the call with an error of class
  `hr_bad_content`, since a request carries text only.

### Limits checked before every request

- **`max_calls` and `max_cost_usd` now hold exactly.** Every request is
  checked before it is sent, by the call path itself, against what the
  run has spent plus the most the request could cost: its prompt at the
  input price and its output cap (for a reasoning model, the raised cap
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  sends) at the output price. The prompt is counted with the JSON schema
  and extra body fields the request carries and a few tokens of framing
  per message, then raised by `safety_margin`, since the provider bills
  for all of that. A request that could take the run past a limit is not
  sent. Runs used to stop only once what they had spent reached the
  limit, so they ended up to one request over it; they now end at or
  under it, as long as the provider stops each reply at its cap and
  counts the prompt within that margin of the local tokenizer. A run
  that leaves its output caps at the model’s limit stops while it still
  has headroom a smaller cap would have used.

- **A refused request is not a call.** It comes back from
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  as a failed result with `refused = TRUE` and an error naming the
  limit, after a condition of class `hr_budget_refused` is signalled
  (catch it to stop instead). It adds nothing to the trace’s calls,
  steps or spend; the trace lists it in a new `refusals` field, sets
  `budget_stop` and names the limit in `stop_reason`. Readers and review
  stages treat it as they treated reaching a limit before: the answer or
  section is marked partial, and the request is not counted as failed.

- **Every request is checked, not only the ones a reader asked about.**
  Judges, the ensemble’s adjudication, conflict resolution in `extract`,
  context and proposition segmentation, claims, outlines, screening,
  synthesis and embeddings requests all go through the same check, as
  does any request a custom reader or a script makes with
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md).
  The readers no longer check `trace_can_call()` themselves. It is kept
  for custom readers written to the 0.6.0 help page, which still work.

- **New option `max_tokens_total`** (`NULL`, off) limits the tokens a
  run may use: prompts and replies of every call, and text sent to be
  embedded. A request whose prompt and reply at its cap would pass it is
  refused with `stop_reason` `"tokens"`. It is the limit that still
  bounds a run on an unpriced model under `allow_unpriced = TRUE`.
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  holds the whole comparison to it, as it does to `max_cost_usd`.

- **New
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)**
  holds a run’s limits: `max_calls`, `max_cost_usd`, `max_tokens_total`,
  `max_output_tokens` (the largest output cap one request may carry; a
  request with a larger one is refused, not cut down), `allowed_models`
  and `allow_unpriced`. Attach one with the new `hr_trace(governor = )`
  argument; a trace without one reads the limits from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
  as before. The new limits are also options, `max_tokens_total`,
  `max_output_tokens`, `allowed_models` (all `NULL`, off) and
  `allow_unpriced` (`TRUE`), so every trace’s config snapshot now lists
  them.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes a trace’s `refusals` and `governor` when it has any, with
  `allowed_models` always as an array.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  which keep a trace of their own and fold it into the one they are
  given, hold their requests to what that trace’s governor has left: the
  calls (every recorded request, cache hits and embeddings requests
  included), the dollars and the tokens. Without a governor,
  `hr_options(max_calls =)` is a limit per document for
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and per stage for the others.

- **A parallel batch cannot pass a limit.** Each worker’s items are held
  to an equal share of the calls and dollars the run has left, and an
  item its share refused before it sent anything runs again in the
  calling process, against the run. A batch that the run’s limits cannot
  cover still runs in the calling process, as before. Batch items make
  one request each; an item that made more and had a later one refused
  by its share warns (`gr_parallel_share`) and does not mark the run as
  stopped.

### Traces record what was sent and what came back

- **Each request step records `params_sent`**, the request as it went
  out with every default resolved: the model, `api`, `base_url`, the
  output cap actually sent (a reasoning model’s small cap goes out
  raised to 2048), the temperature (filled from
  `hr_options("temperature")`, or `NA` when none was sent), the effort,
  the schema name, and SHA-256 hashes of the schema and of the extra
  body fields. For a
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  it is read from the request body itself. `params` keeps what the
  caller asked for, as before. Requests, response-cache keys and replay
  keys are unchanged.

- **Steps record `served_model`, `response_id` and `fingerprint`** where
  the provider returns them, beside `model`, which stays the model asked
  for and is what a step is priced and replayed by. None of them enters
  a cache or replay key.
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  results carry the same three fields.

- **Steps record `attempts`**, the number of requests sent, retries
  included (0 for a reply from a cache or a recording), and
  `started_utc` and `ended_utc` as ISO 8601 in UTC with a trailing `Z`.
  A saved trace’s `started` is now written in UTC with a `Z` too; it was
  local time with no offset.

- **Token records say where they came from.** A step’s `tokens` gains
  `provenance`: `"reported"` by the provider, `"counted"` here with the
  `"tiktoken"` tokenizer, or `"estimated"` with another one. Reasoning
  and cached input tokens the provider reports are kept as
  `tokens$reasoning` and `tokens$cached_input`, parts of `output` and
  `input` rather than additions.
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  gains `tokens_reasoning`, `tokens_cached_in` and `usage_estimated`,
  the share of requests whose counts were estimated, and
  [`print()`](https://rdrr.io/r/base/print.html) on a trace says that
  share when it is above zero. A request that failed before the provider
  sent any usage records a `"counted"` zero, and a handler’s reply that
  gives no usage is counted here rather than taken as a reported 0 in
  and 0 out.

- **Embeddings requests record `attempts`, `served_model` and a
  provenance** like any other request; `attempts` was always `NA`
  although they are retried, and a failed one had no provenance.
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on a
  trace gains `tokens_reasoning`, `tokens_cached_in` and `served_model`
  columns when some request has them, and
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  gains `paid_reasoning` and `paid_cached_in`.

- **Cached input can be priced at its own rate.**
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  takes `cached_input_usd`,
  [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  takes `cached_input_tokens`, and
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  shows `cached_input_usd_per_1m`. A model with no cached rate prices
  cached input as other input, so a model you priced without one costs
  what it did before.

- **Runs record who they are for.**
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  takes `system`, `owner`, `run_by`, `purpose` and `approved_by`, and
  the new option `hr_options(actor = list(...))` sets them for every
  trace; a field named nowhere is `NA`. They are written to a saved
  trace under `actor` and shown by
  [`print()`](https://rdrr.io/r/base/print.html) when set.

- **Runs record the options in force** when the trace was made, under
  `config`, with the R version. The values of `api_headers` are left
  out, since they can hold credentials.

- **`refine` and `hierarchical` write the length of the state they
  carry.** Each `refine.draft` and `refine.revise` step in the trace
  gains `state$tokens_in` (the draft the request carried) and
  `state$tokens_out` (the draft carried on from it, which is the old one
  when the reply was unusable). Each `hier.summarise.L<k>` step gains
  the length of the text it summarised and of the summary it returned,
  the `hier.answer` step the length of the summaries it was sent, and
  each level adds a local `hier.state.L<k>` step with the number of
  summaries handed on and their combined length. A draft that shrinks
  sharply in one revision can now be seen in the trace.

- **Every cut writes a `truncate` step to the trace** with where it was
  made (`detail$where`: `refine.excerpt`, `refine.draft`,
  `hier.summaries`, `preview.skim`, `preview.outline`, `<label>.input`
  for a finding cut to fit a merge, `<label>.giveup` for the capped
  findings a failed merge returns, `segment.contextual.header`,
  `segment.contextual.document`, `screen.opening`, `synthesise.gaps`,
  `embed.input`), the token limit, and the tokens before, kept and
  dropped (the truncation marker is not counted as kept). For
  `screen.opening` the limit is the screening cap on the opening with
  its heading; for `segment.contextual.header` it is the room the header
  was cut to. A `preview.skim` cut lists the cut section’s `chunk_ids`,
  always as a JSON array. `refine` and `hierarchical` answers also gain
  `notes$tokens_truncated`, and their printed answer now says how many
  tokens were cut (“N token(s) cut to fit”) when a cut happened. The
  `preview` reader’s `notes$tokens_truncated` is now the tokens a cut
  dropped rather than the overshoot over the cap, a correction to a
  count that measured the wrong thing. Requests, cache keys and replay
  keys are unchanged; the trace of a run that cut nothing gains only the
  state lengths above.

- New
  [`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md)
  writes a plain paragraph for a methods section from a result, a trace
  or a benchmark: the harnessr version, the models asked for and the
  models the provider said answered, request and run counts, the tokens
  sent (a request a cache or a recording answered sent none, and its
  recorded tokens are given apart), the settings changed from their
  defaults, and a hash of each system prompt by stage. It reads only the
  record and makes no claim beyond it.

### Cost reports say where their prices came from

Every report of a cost in dollars now says, for each model it prices,
whether the model has a price, the month of that price, and whether its
registry entry is a fact or a guess. Existing columns and fields keep
their names and meanings, and the new ones come after them (in
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
before `premise`, which stays last).

- [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on a
  trace and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)’s
  `summary` gain the columns `priced`, `as_of` and `certain`, and so do
  the new
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  and the cost table of
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md).
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)’s
  `cost` table has them per arm, and adds a note naming any arm with an
  unpriced model.
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)’s
  `judge_cost` has the same fields and `models`.
  [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)’s
  `totals` gains them for its cost floor.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)’s
  `summary` gains them after `warnings` (before `premise`), and the
  audit report’s corpus table shows them in a `prices` column.
- [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  gains `detail`. `detail = TRUE` returns a one-row data frame: `model`,
  `usd`, `priced`, `as_of` and `certain`. The default still returns the
  figure alone.
- Printed costs give the month of their prices, as in
  `$0.0021 across gpt-4o, prices as of 2026-11`. A model with no price
  prints as “no price set for ”, with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  named as the way to set one. A total over several models of which some
  have no price says that it covers the priced models only, where it
  used to print “cost unknown”. The data still hold `NA` for such a
  total. The progress line says “spent on priced models” in the same
  case. The audit report’s cost table has a `prices` column.

### Context, effort and revision checks

Each option below is off by default, so a default spec sends the
requests it sent before and keeps its store, cache and replay keys. Each
new setting is declared with its evidence (`untested`), is listed by
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md),
and has a walkthrough that says how to test it with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md).

- `hr_truncate(text, n, keep)` cuts text to `n` tokens and keeps the
  part asked for: the start (`"head"`, the default, which is
  [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
  itself), the end (`"tail"`), both ends (`"both"`) or the units with
  the highest `scores` (`"scored"`). With a trace, a cut writes a
  `"truncate"` step naming the piece, the part dropped (`dropped_part`)
  and the tokens it held.
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  states which pieces of a request are never cut (`pin`), which are cut
  first (`cut_order`) and which part of each is kept (`keep`), and
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  applies one to a set of named pieces.

- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  gains `context_policy`. With a policy, `refine` fits its state and the
  new excerpt into the input budget together instead of halving it; the
  merges of `map_reduce` and `skim`, `hierarchical`’s summaries and
  `preview`’s outline and skims are cut under the policy’s keep rule for
  their piece; and the readers that pack whole chunks (`stuff`,
  `retrieve`, `rerank`, `iterative`, `preview`’s re-read) write a
  `"truncate"` step naming the chunks they left out. Under
  `order_merges = TRUE`, the findings a merge combines and the answers
  `ensemble` adjudicates are placed by `context_order`. `NULL`, the
  default, keeps each reader’s cuts as they were.

- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  gains `refine_state`. `"ledger"` makes `refine` carry a numbered list
  of findings: each request replies with edits (`ADD`, `REPLACE n`,
  `DROP n`) that the code applies, so a finding no edit names is kept
  word for word and a corrected one is replaced, and one more request,
  `refine.answer`, answers from the list. `"draft"`, the default,
  rewrites the draft as before.

- `restate` gains `"window"`, which repeats the question once the
  excerpts pass the model’s effective window. No model’s window is
  measured yet, so it uses 50,000 tokens and warns
  (`gr_window_unmeasured`).

- [`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  builds a benchmark of what a reader keeps as it condenses a document:
  facts planted in a synthetic document or a text of your own, lures
  (the same measure for a near-namesake, with another value) and a fact
  stated wrongly early and corrected late, each document given forwards
  and reversed by paragraph
  ([`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md)).
  It returns an
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  and a scorer that finds the values in the answer with no model judge,
  for
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  to run arms that differ in `refine_state`, `context_policy` or the
  reader; and
  [`gr_condensation_summary()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
  gives each arm’s fact recall, lure rate, whether the correction won
  and recall of the facts read last. The live comparison on real
  documents is not part of this release.

- [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  is an effort policy that starts every stage low and sends the next
  stage raised when a trigger fired in the one before: a cut, a reply
  stopped at its cap, a reply that is not the JSON asked for or does not
  fit its schema, a reply the caller names (such as `NOT_IN_DOCUMENT`
  from every request of a stage), or an event the caller reports with
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md).
  Effort changes only at stage boundaries, at most `max_escalations`
  times a run. The stage after a raised one goes back to the base effort
  unless it fired a trigger too and a raise is left. A cut counts for
  the stage whose request it was made for. Each raise is an
  `"effort.escalate"` step of the trace and its outcome an
  `"effort.resolve"` step;
  [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  lists them.
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes the policy as its `effort`.

- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  gains `effort_mode`. `"escalate"` makes the read’s `effort` such a
  policy, starting at `effort` (`"low"` when unset) and raising to
  `"high"`; `iterative` reports a quotation it could not verify,
  `ensemble` members that disagree, and screening an unclear decision or
  draws that disagree. `"static"`, the default, sends `effort` as
  before.

- [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  compares an effort policy’s arm with fixed-effort arms on a benchmark,
  with
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)’s
  non-inferiority test at a stated `margin` and Holm’s procedure over
  the comparisons, and reports each arm’s accuracy, cost, requests per
  run, raises and the requests sent raised. Without a registration from
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  the contrasts are marked post hoc. It plans nothing: there is no
  effort planner.

- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  gains `revision_check`. `"judge"` puts an advisory check behind the
  word-counting guard of the `coherence` passes: each sentence a kept
  revision changed is graded by
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
  its requests held to the run’s limits, against the draft sentences it
  came from, as `"holds"`, `"stronger"` or `"not_entailed"`. A flagged
  sentence is warned about (`gr_revision_flagged`), counted in a
  `flagged` column of `$coherence` and listed in `$revision_flags`; the
  revision is kept as it was. “Is associated with” made “reduces” passes
  the word lists and is flagged by the judge; a hedge moved into another
  sentence is not. `"lexicon"`, the default, sends no judge request.

### Reading options

Each option below is off by default, so a default spec sends the
requests it sent before and keeps its store, cache and replay keys. Each
is declared with its evidence (`untested` unless a source is named), is
listed by
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md),
and has a walkthrough in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
that says what it trades off and how to test it with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md).

- `preview` logs each section its plan skips as a `preview.skip` step in
  the trace, with the section’s BM25 score against the question. Two
  settings guard against a plan that skips the answer: `unskip_k` reads
  the `k` sections that match the question’s words best even when the
  plan skips them (`notes$unskipped`), and `reread_on = "not_found"`
  follows a `NOT_IN_DOCUMENT` answer with one request (`preview.reread`)
  over the sections not read in full (`notes$reread`).

- `rerank` records `notes$retrieval_low_score = TRUE`, and a
  `rerank.low_score` trace step, when every candidate the model scored
  is below `rerank_min_score`; before, only the reason string said so.
  The new setting `low_score = "read_top_k"` sends the 5 best-scored
  candidates to the answer request in that case instead of answering
  `NOT_IN_DOCUMENT` unasked, and marks a `NOT_IN_DOCUMENT` reply with
  `retrieval_low_score`.

- `retrieve` and `iterative` rank chunks through one fusion function. At
  `fusion = "default"` each keeps its 0.6.0 ranking (`retrieve` blends
  cosine with BM25 on lexical embeddings, `iterative` uses cosine), so
  the two give the same order on the same inputs whenever the embeddings
  are not lexical. `fusion = "rrf"` is reciprocal rank fusion of the
  cosine and BM25 rankings for both, with `rrf_k = 60`, the constant
  Cormack, Clarke and Buettcher (2009, <doi:10.1145/1571941.1572114>)
  use.

- Every answer from
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  carries `$outcome`: `"answered"`, `"partial"`, `"not_found"`,
  `"refused"` (a limit stopped the run) or `"failed"` (every model
  request it made failed, or the reader reports an error), for every
  reader.
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  given an answer reads it, so a refused or failed run no longer counts
  as the document lacking the answer; given a string, or an answer
  without the field, it tests the sentinel as before.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes the field.

- `answer_format = "schema"` sends the answering requests with a JSON
  schema holding `answer` and `outcome`, so the model reports a
  not-found in a field rather than with the sentinel; `"parsed"`, the
  default, sends the free-text requests as before. The default stays
  until a live comparison of the two on the default model.

- `premise_verdict = "structured"`, with `premise = TRUE`, asks the
  answering requests for a `premise_status` field and the `quote` from
  the excerpts that contradicts the question, in a JSON schema, and
  checks the quote with the span matcher
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  uses against what the request was shown (and the document, where that
  was text a model wrote, as in `skim` and `hierarchical`). The answer
  gains `$premise_verdict`. In `map_reduce`, a chunk’s flag whose quote
  is absent or not found in the chunk is dropped
  (`notes$premise_dropped`), and a verified one goes to the merge and
  sets `notes$degradation` to `"premise_flagged"`. The default,
  `"sentence"`, sends what `premise = TRUE` sent before.

- **`gr_read_spec(verify = TRUE)`** checks an answer’s quotations
  against the chunks they come from and lets the check decide what is
  accepted.
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  runs
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  on the answer, writes its columns onto `$evidence`, marks the answer
  partial when a quotation is not found (`notes$unverified_evidence`),
  notes how many it checked (`notes$quotes_checked`) and records a
  `read.verify` step in the trace. The `iterative` reader’s step must
  then list the passages its answer rests on, word for word with their
  chunk numbers, and the loop stops only when every one is found in the
  chunk it names, among those the step was shown. A refused step is told
  which quotations were not found; a run that ends with none accepted
  answers `NOT_IN_DOCUMENT`, keeps the refused answer in
  `notes$unverified_answer` and makes no final answer request. Its
  evidence is the quoted passages, not every chunk it was shown. A
  refusal is sent back even when retrieval has no unseen chunks left, so
  the next step can quote what it already has. With `premise = TRUE`, a
  step that reports the premise false is not held to quotations in this
  release and stops the loop as it does without `verify`.
  `verify = FALSE`, the default, sends every request as before, and the
  field is in the spec only when `TRUE`, so cache, replay and corpus
  store keys are unchanged.

- **A second quote matcher is recorded beside `verified`.** Evidence
  tables that are checked (`skim`, `extract`, `screen`, `iterative` with
  `verify = TRUE`) and
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  gain `quote_status`, `quote_sim`, `quote_coverage`, `quote_edits` and
  `quote_critical_ok`, from a matcher that expands ligatures, joins
  words broken across a line with a hyphen, undoes JSON escapes and
  scores the closest window of the source by character edits, with
  numbers (in digits or in words, with any comparison sign before them
  and the unit after), and negations required to be identical. A passage
  too long to score (its length times the source’s over 5e7 characters)
  is `not_checked`. Its statuses are `verbatim`, `near_verbatim`
  (similarity at least 0.90, or 0.95 under 40 characters, five words or
  more), `unverified` and `not_checked`. At the default settings it
  decides nothing: `verified` and `match` are the existing check’s, as
  before, and only `accept_near_verbatim` (below) lets its status stop
  the `iterative` reader. On a labelled set of 343 true and 162 false
  quotations it rejects 1.2% of true ones (95% CI 0.3% to 3.0%) against
  36.4% (31.3% to 41.8%) for the existing check, and accepts none of the
  52 with a changed digit, 8 with a changed number word, 3 with a
  changed comparison sign, 37 with a flipped negation or 16 invented
  sentences; it does accept 25 of 46 quotations with one content word
  swapped as `near_verbatim`, which is why that status is not
  `verified`. `Rscript dev/quote-matcher-rates.R` prints the full table.

### Parameter schemas, declared calls and reader costs

- **New
  [`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md),
  [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  and
  [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)**
  state a spec’s parameters once: type, default, range and choices.
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  and
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  now check their arguments through schemas instead of code of their
  own. They accept the same values and return the same specs, with the
  same clamps, defaults and warnings; a clamp warning now also has class
  `hr_param_clamped` beside `gr_clamped`.

- A value outside the choices of `context_order`, `restate`,
  `on_overflow`, `context_source`, `ocr` or `layout` is still an error,
  which now names the setting and has class `gr_bad_setting`, where it
  used to be a plain
  [`match.arg()`](https://rdrr.io/r/base/match.arg.html) error that said
  `'arg'`.

- **Readers and segmenters declare the labels their calls carry.**
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  and
  [`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
  take a new `calls` argument, the stems of their calls’ trace labels
  (`"stuff.answer"`, `c("map.answer", "reduce")`).
  [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
  and
  [`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)
  list them in a new `calls` column. A reader or segmenter registered
  without `calls` declares its own name, which covers labels such as
  `"longest.answer"` for a reader called `"longest"`.

- **A reader states its cost as a function.**
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  takes a new `cost` argument, a function of `(input_stats, params)`
  returning the new
  [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md):
  requests expected and at worst, embedding requests, and what the
  reader must send. The pre-flight check of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  adds up these functions instead of repeating each built-in reader’s
  call pattern, and the governor decides from the sum whether the run
  fits its limits before the first request. The built-in readers’
  estimates, the trace’s `preflight` step and the refusals are
  unchanged. A registered reader without `cost` is counted as before,
  one request per chunk. `cost_calls` is kept for display only, as the
  description
  [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
  shows; the pre-flight check never reads it, and it may be retired in a
  later release. A cost function may also return a plain list with
  `calls_max` and no `calls`, which is read as both.
  [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md)
  has a `tokens_out_max` for a reader whose replies can be billed beyond
  the reply cap; the check prices every request at
  `input_stats$out_cap`, the largest cap the run’s model is sent, and
  uses `tokens_out_max` when it is larger.

- [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  with a `type` or `tier` it does not know is an error of class
  `gr_bad_setting` that names the parameter. A `named_map` parameter
  takes a character vector or a list whose elements are all named.

### Pipeline options

Each new setting below is off by default, so a default run sends the
requests it sent before, keeps its store, cache and replay keys, and
returns the tables it returned. Each is declared with its evidence
(`untested` unless a source is named), is listed by
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md),
and has a walkthrough that says how to test it with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md).

- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  gains `resolve = "vote"`, which keeps the value most of a document’s
  chunks gave, for no extra request; a tie goes to the earliest of the
  tied values, as `"first"` chooses. `agreement_columns = TRUE` adds
  `<field>_agreement` (how many of the chunks that reported a field give
  its most common value, as `"2/3"`) and `<field>_conflict` to the
  table. An abstract that says 240 and two results paragraphs that say
  236 give 240 under `"first"`, 236 under `"vote"`, and `"2/3"` with a
  conflict under both. Each answer’s `notes$agreement` holds the same
  counts.

- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  gains `criteria_schema`. At `"per_criterion"` each reply also gives
  every criterion’s status, `"met"`, `"not_met"` or `"not_reported"`,
  which the table holds in `criteria_status`, and an exclusion needs an
  inclusion criterion `"not_met"` or an exclusion criterion `"met"`: a
  reply that excludes with a criterion not reported and none not met is
  recorded as `"unclear"`, for a person. The default, `"decision"`,
  sends the request and schema it sent before.

- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  gains `samples` and `sample_rule`. Above 1 sample, each document’s
  screening request is sent that many times as separate draws (each with
  its own `draw_index`, so a cache keeps them apart), and
  `"include_if_any"` includes a document any draw included, excludes one
  only when every draw excluded it, and leaves the rest `"unclear"`;
  `"majority"` takes the decision most draws gave. The table gains
  `sample_decisions` and `include_share`. At the default, 1, one request
  is sent as before.

- [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  gains `packing` and `runt_merge`. `packing = "balanced"` keeps the
  number of chunks greedy packing makes and evens their sizes
  (`paragraph`, `sentence`, `recursive`, `structural`, `semantic`).
  `runt_merge = "both"` merges a first chunk under `min_tokens` forward
  into the second, which the backward merge could not reach. The
  defaults, `"greedy"` and `"backward"`, pack as before.

- [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  gains `semantic_threshold`. At `"texttiling"`, the `semantic`
  segmenter cuts by TextTiling’s depth score (Hearst 1997,
  <https://aclanthology.org/J97-1003/>): the similarity between the
  windows before and after each gap, read from the same embeddings, cut
  at valleys deeper than Hearst’s cutoff and than the spread of the
  similarities, so a text on one topic gets at most about one cut
  instead of one gap in ten. The default, `"percentile"`, cuts as
  before.

- [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  gains `table_packing`. At `"grouped"`, `paragraph` packs each table on
  its own and opens every chunk of it with the table’s header row, so a
  60-row table cut into three chunks gives three chunks that each start
  with the header. The default, `"rows"`, packs rows as before.

- [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  gains `ocr_trigger`. At `"after_running_lines"`, under `ocr = "auto"`,
  a PDF page is counted against `ocr_min_chars` once the running heads,
  feet and stamps the layout pass drops are taken out, so a scanned page
  whose text layer holds only a 60-character fax header or Bates stamp
  is OCR-ed. The default, `"raw_text"`, counts the whole text layer as
  before.

- [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
  gains `ocr_confidence`. At `TRUE`, the blocks of a PDF page OCR read
  carry `ocr_confidence`, Tesseract’s mean word confidence for the page,
  from a second Tesseract pass over each OCR-ed page. The default,
  `FALSE`, runs one pass, as before, and adds no column.

- `contextual` with `context_source = "llm"` now sends each chunk’s
  section path from the document’s headings (`"Methods > Participants"`)
  with its request, and declares its cost, one request per chunk and no
  more, in `$extra$cost` and a `segment.cost` trace step. `proposition`
  keeps the page and section of each batch on its chunks, and counts
  propositions with no support in their batch (a number it does not give
  in any form, “1,200” for “1200” or “twelve” for “12”, or most words
  absent) in `$extra$propositions_unsupported`. The new setting
  `proposition_check = "drop"` drops them, counting them in
  `$extra$propositions_dropped` with a `gr_proposition_dropped` warning;
  the default, `"count"`, keeps every proposition as before. The new
  setting `proposition_context_tokens` sends each batch that many tokens
  from the end of the batch before it, as context; at its default, 0,
  each batch is sent alone as before. The section path changes what
  `contextual` sends under `"llm"`, an opt-in setting of an opt-in
  segmenter, so its cache and replay keys change; no default segmenter
  sends anything new.

### Screening

- **Kappa is no longer reported alone.** Each agreement table carries
  Cohen’s kappa, PABAK and Gwet’s AC1 with intervals, the prevalence and
  bias indices, and the class-wise sensitivity, specificity, PPV and
  NPV; `$agreement$kept$paradox` flags a table whose prevalence index is
  above 0.8 in absolute value, where kappa says more about prevalence
  than agreement. `$decisions` holds the 3x2 counts, and
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report
  show them with the agreement set. The rate of `"unclear"` decisions is
  the existing `"deferred to a person"` metric, with its interval.

- **The kappa interval is a bootstrap over documents.** It is a
  percentile bootstrap with B = 2000 under a fixed seed, so the same
  sample gives the same interval and the session’s random stream is
  untouched; B and the seed are in `$agreement$kept$bootstrap`. AC1
  keeps Gwet’s (2008) variance. Where the screener and the person agree
  on every record, disagree on every record, or the sample holds fewer
  than 10 records, the kappa and AC1 intervals are left empty (NA) with
  a `$note` saying why, instead of a zero-width interval such as \[1.00,
  1.00\].

- [`print()`](https://rdrr.io/r/base/print.html) on a calibration now
  shows the 3x2 counts on every sample, including one drawn from a
  single stratum. The audit report’s calibration section shows the same
  counts, and sensitivity, specificity, PPV and NPV with intervals
  beside kappa, PABAK and AC1.

- **Unclear records no longer leave a review without a word.** A
  `gr_screening` gains `$forward` (the included and unclear records, the
  set a review reads at full text) and `$deferred` (the unclear ones).
  `gr_extract(screening)` still reads only `$included` in this release
  and now warns (class `gr_unclear_dropped`) when that leaves unclear
  records out; from 0.9.0 it reads `$forward`. Pass `screening$forward`
  to read them now. Passing the vector `screening$included` gives no
  such warning: `$included` stays a plain character vector in this
  release, and a warning on that path is left to a later release.

- **New
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)**
  records a person’s decision on a deferred or failed record: who
  decided, when (in UTC) and why, in the table and as a
  `"screen.resolve"` step in the trace. `forward`, `deferred` and
  `included` are rebuilt, the screener’s own decision is kept in
  `screener_decision`, and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  compares against that one, so a person’s correction is not credited to
  the screener. Duplicates of a resolved record take the same decision.
  The audit report’s screening table shows the screener’s decision and
  who resolved each record, when and why.

- **[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  accounts for every screened record.** A record with no decision is now
  counted as “could not be read” only when no screening call was made;
  one whose call failed, or whose reply was not the form asked for, has
  a row of its own, “screening call failed”. New rows count the records
  resolved by a person, the records kept for full text (`$forward`) and,
  of those, the ones deferred (`$deferred`).

- New `gr_search_recall(records, known, tier, held_out)` measures a
  search against a seed set of papers already known to be relevant: the
  share it found, with a Clopper-Pearson interval from
  [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md),
  overall and for each `tier`. Seeds are matched to records by the rules
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  uses to find duplicates. A seed those rules refuse (a title under 12
  letters or digits, a title and year shared by records with different
  DOIs, or authors or venues that disagree) counts as not found and is
  listed in `$refused` with the reason. Seeds used to build the search,
  marked by a `used_to_build` column or left out of `held_out`, are left
  out of the figure and listed in `$excluded`. When `known` is a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  that holds two exports of one paper, the copy its `duplicate_of` marks
  is counted once with the seed it copies and listed in `$copies`. An
  empty seed set, a tier with no seed or none left, and a `tier` string
  that names no column of `known` (with one seed too) are refused. The
  help cites relative recall (Sampson et al. 2006,
  <doi:10.1186/1471-2288-6-33>) and PRISMA-S
  (<doi:10.1186/s13643-020-01542-z>).

- [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  gains `recall`, its last argument, which adds the search’s recall
  against the seed set and the seeds it missed. Calls that pass
  arguments by position keep their meaning.

- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  and so
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  check that each file is the paper its record names when the sources
  come from a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md):
  the first 6,000 characters of its text are searched for the record’s
  DOI, as a whole DOI, and title, with any HTML markup such as `<i>`
  taken out of the record’s title. When the recipe’s cleaning removes
  digits (`remove_numbers`, in the `"legacy"` preset), the DOI is not
  looked for and the title is compared without its digits. A last
  `identity` column of `$summary` holds `TRUE`, `FALSE` or `NA` (nothing
  to check), and `FALSE` warns with class `gr_identity_mismatch` and is
  added to `warnings`. Nothing is dropped and
  [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  is unchanged. [`print()`](https://rdrr.io/r/base/print.html) counts
  the mismatches, and the audit report lists them. A row restored from
  `store` keeps its check only when the run that stored it checked the
  file against the same record; otherwise `identity` is `NA`, the stored
  warning is dropped, and a note in `warnings` says the check needs the
  document read again. A run without records has no new column, even for
  rows it restores from a store a run over records wrote, and those rows
  lose the stored warning.

- Screening recall now says what it is relative to.
  [`print()`](https://rdrr.io/r/base/print.html) on a
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  result and the audit report state that recall is the share of the
  records the person judged eligible that the screener kept, wherever
  they report recall or sensitivity. The audit report now gives recall
  with its interval and one-sided bound as well.

- [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  gains `$worst_case`, a sensitivity analysis that counts every record
  the reviewers split on as eligible and works out recall, records lost
  and the verdict again. With several reviewers,
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report
  show it beside the main estimate. With one decision per document it
  repeats the main figures.

- The audit report’s header gives, for each stage, when it ran and the
  harnessr version that ran it, from the stage’s own trace, beside the
  time and version that wrote the report. A stage run on another version
  is flagged. “What this report does not establish” now says what each
  check looks at: the quote check, the value check behind
  `n_unverified`, and for a write-up the citation and figures checks.

#### Screening recall against a target

- **`gr_reference(of = "stacked")`** draws the reference the screening
  help recommends in one sheet: every record the screener kept, and `n`
  of those it excluded. Each row records its stratum and its inclusion
  probability (1 for a kept record, `n` / N for an excluded one). A
  blind sheet keeps both inside a key per row of one length, so they do
  not reveal what the model decided. `frame =` is accepted as another
  name for `of`. The other frames draw exactly as before.

- **[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  estimates recall on a stacked reference** instead of refusing it: the
  ratio of Horvitz-Thompson totals, K / (K + M), with M the projected
  number of eligible records excluded and exact hypergeometric bounds on
  M mapped into a one-sided lower bound on recall. A kept sheet and an
  excluded sheet stacked with
  [`rbind()`](https://rdrr.io/r/base/cbind.html) are read the same way
  with `of = "stacked"`; without it they are still refused.

- **[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  gains `recall_target` (0.95), `conf` (0.95) and `max_lost`**, and its
  result gains `recall`, `lost`, `false_exclusion`, `work_saved`,
  `unclear_rate`, `strata` and `verdict`, which says whether the
  one-sided lower bound on recall reaches the target (or the bound on M
  is within `max_lost`). A sample of everything screened bounds recall
  with Clopper-Pearson, except that when it is every screened record
  recall is known exactly and is its own bound (`method = "census"`: 25
  of 25 eligible kept gives a bound of 1, not the 0.887 Clopper-Pearson
  gives); a sample of the exclusions alone bounds M but not recall. The
  fields it returned before keep their meaning, apart from kappa (see
  “Other changes to requests and results at the default settings”).

- **New
  [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)**
  gives the reference size a recall target needs: n \>= ln(alpha) /
  ln(T) eligible records with no miss (59 for 95% at 95% confidence),
  divided by `prevalence` for the records to draw, and for a sample of
  the exclusions the exact hypergeometric size for a frame of `frame_n`
  records with at most `max_lost` lost, beside the binomial one. For a
  sample of everything screened, giving `frame_n` with `prevalence` caps
  the draw at the frame: a frame of 500 records at 5% prevalence holds
  about 25 eligible records, fewer than the 59 needed, so `n` is 500
  (judge every record) rather than 1180. A smaller draw cannot pass
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  which bounds such a sample with Clopper-Pearson: 388 records with 22
  eligible and none missed give a bound of 0.873.

#### References from several reviewers

- **`gr_reference(reviewers = k)`** writes one decision column per
  reviewer, `human_decision_1` to `human_decision_<k>`, and a
  `consensus` column for an adjudicator, one row per document. With one
  reviewer the sheet is as before.

- **New
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)**
  forms one decision per document from several reviewers, by
  `rule = "majority"` (a tie is settled by `consensus` where filled, and
  otherwise settled as include), `"any_include"` or `"adjudicated"` (the
  `consensus` column, an error where reviewers disagree and it is
  empty). It also reads a long sheet with a `reviewer` column. Each row
  says in `consensus_from` how its decision was reached. Columns named
  `human_decision_<x>` are reviewers, except those ending in `_note`,
  `_notes`, `_comment`, `_comments` or `_date`.

- **[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  compares the screener with the reviewers’ consensus** on a
  multi-reviewer sheet, and stops only on a disagreement nobody settled,
  saying how many there were. Its result gains `reviewers`: agreement
  between each pair of reviewers from
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  (kappa beside PABAK, AC1 and the prevalence and bias indices, never
  alone), Krippendorff’s alpha with three reviewers or more, and each
  reviewer’s sensitivity and specificity against the consensus. On a
  stacked reference both are weighted by the stratum weights recall
  uses, with exact hypergeometric bounds for the rates and a bootstrap
  within the sampled stratum for agreement; the notes flag the weighted
  kappa interval as approximate when fewer than 100 excluded records
  were sampled. A one-reviewer calibration is unchanged.

### Claims and the write-up

- [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  gains `unverified`, last. At its default, `"exclude"`, a value whose
  quote did not verify, or that came with no quote, is left out of the
  claims prompt, so no claim rests on it, and a study with no value left
  is not sent. `"include"` shows them, marked unverified with the quote
  that was given. The result gains `$values`, every value with its
  status (`"verified"`, `"unverified"` or `"not reported"`) and quote,
  and `$unverified`, the unverified values listed apart;
  [`print()`](https://rdrr.io/r/base/print.html) counts them. The
  default is untested.

- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  shows the unverified values to the writer, marked, and gains `$values`
  and `$sentences`: every sentence of the text as published, linked to
  the studies it cites that are verified records (with at least one
  value whose quote verified), or flagged as citing no study or no
  verified record. [`print()`](https://rdrr.io/r/base/print.html) counts
  the flagged sentences, and the audit report lists them and the values
  the claims prompt left out. Nothing is marked partial for a flag.

- The figures check of
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  links each figure found in a row to the field it reports, in a new
  `field` column of `$figures` (`"n (study 2)"`), and gives `pool`, how
  many distinct values the rows it was checked against hold, and
  `chance`, the chance of a match among them by coincidence, from the
  digits the figure was written with. A sentence that cites nothing is
  still checked against every row its section was shown, but a figure
  found there now counts only when its `chance` is below 0.05 or the
  sentence names the field it matched for that figure (a one-letter
  field just before it, a longer name in the same clause): an uncited
  “63%” among 40 numbers is unbacked, “n = 236” matching a field `n` of
  236 is backed, and in “(n = 410), 57 dropped out” the 57 is not backed
  by `n`. A qualified figure (“about 50”) counts as near a row’s value
  only in a sentence that cites the row. The check stays diagnostic
  only: it marks nothing partial and sends nothing. The audit report
  adds `pool` and `chance` to its unbacked figures.

- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  gains `$uncited`, the studies the text as published cites nowhere,
  from the final cited set the reference list follows, with `shown`,
  whether any section’s prompt held the study.
  [`print()`](https://rdrr.io/r/base/print.html) gives one line and the
  audit report a table. It is a count, not a quota: nothing asks that
  every study be cited. The result also keeps `$section_studies` (the
  studies each section was shown), `$closing`, `$style`, `$figure_bands`
  and `$bib_columns`.

- New `gr_recheck(synthesis, text_marked)` checks and renders an edited
  write-up again. Edit `$text_marked`, the marker form, and pass it
  back: a marker naming a row that does not exist, or a study the
  section under whose heading it stands was not shown, is left as a
  marker, counted in `$recheck` and warned about
  (`gr_recheck_citations`); the citations and reference list are
  rendered from the edit; and `$figures` (stage `"edited"`),
  `$sentences`, `$uncited` and `$contradictions` are worked out again,
  the figures with the `style` and `figure_bands` the write-up was made
  with. A study one heading cites without being shown it keeps its
  reference when another heading cites it honestly. On a synthesis saved
  before `$section_studies` was kept, `shown` in `$uncited` is `NA`.
  Nothing is sent.

- [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  gains `$contradictions`: with `claims`, sentences that state a claim
  and cite a study on its contradicting side with no hedge (“may”,
  “suggest”) and no word of contrast (“however”, “mixed”). A sentence
  states a claim when it stands in a section the claim was given, points
  in the claim’s direction in one of its clauses (so “improved mood,
  with no adverse events” still states that mood improved) and shares at
  least two content words with it. It is found by counting words, with
  no model; [`print()`](https://rdrr.io/r/base/print.html) counts them
  and the audit report lists them. Nothing is marked partial.

- **[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  record their calls the way the other review stages do.** Each records
  on a trace of its own and, given `trace =`, adds its calls to that
  trace when it finishes, as
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  already did. Before, both recorded straight onto the trace they were
  given, so a review trace that an earlier stage had taken past
  `hr_options(max_calls =)` or `max_cost_usd =` stopped them before they
  sent a request, and
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  returned no claims, marked partial. Pass one trace to every stage and
  its totals are the sum of the stages’, with each request counted once.

- **[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  no longer adds to `claims$trace`.** Given no `trace`, it recorded its
  calls on the trace of the claims it was handed, which changed a
  finished
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  result and made `claims$trace` report the outline’s cost as the
  claims’. Its calls are now on `attr(outline, "trace")`, which
  [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
  keeps and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  keeps as `$outline_trace`. Scripts that totalled a review’s cost from
  `claims$trace` after
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  should pass one `trace` to both, or add `attr(outline, "trace")`. The
  audit report’s claims row still includes the outline’s calls, read
  from the synthesis, and counts them once when a script passes
  `trace = claims$trace` to
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md).

### Comparing recipes

- **[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  says what each recipe cost.** `summary` gains `calls`, `tokens_in`,
  `tokens_out` and `usd`, priced from the requests on the trace at each
  model’s registered price, and `usd_estimated`, the share of those
  dollars spent on requests whose token counts were estimated locally
  because the provider reported none (`NA` for a trace whose requests do
  not record how their counts were obtained, such as one saved by an
  earlier version). A recipe is charged for a segmentation it shares
  with an earlier recipe, as it would be run alone, so the column can
  add up to more than `hr_trace_cost(cmp$trace)`. `usd` is `NA` when a
  model has no registered price. The columns come after `error` and
  before `premise`.

- **`gr_compare(correct =)`** takes strings that a right answer contains
  (ignoring case and white space) or a function of each `gr_answer`
  returning `TRUE`, `FALSE` or `NA`, and adds `correct` and
  `usd_per_correct`, the cost of a right answer: `usd` when the answer
  is right, `Inf` when it is wrong and cost something. Without it the
  summary has no such columns. A recipe a limit stopped before it found
  anything is `NA`, not wrong: the spending, token or call limit, the
  model allow-list, the output ceiling, or a spending limit refusing a
  model with no price. A `correct` function that fails or returns
  something other than one logical gives a `gr_bad_correct` warning and
  `NA` for that recipe, so the paid results still come back; an invalid
  `correct` argument is an error of the same class.

- [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)’s
  help now says it is descriptive, and points to
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  and
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  for a comparison with intervals.

### Sweeping settings

- **[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)**
  builds one arm per row of a grid of settings. The base is an arm from
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
  whose settings each row overrides by name, a chain from
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
  swept by path (see “Steps and chains”), or a function of the grid’s
  columns that returns an arm. A column that is not a setting is an
  error (class `hr_unknown_setting`) listing the settings that are, and
  rows that build the same configuration are dropped with a message
  (class `hr_sweep_collapsed`).
- **[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)**
  adds a `param.<name>` column for each setting the arms record (arms
  from
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  or
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)),
  after `reportable`, so a sweep is summarised with
  `aggregate(correct ~ param.top_k, bench, mean)`. It warns (class
  `hr_same_config`) when two arms resolve to the same configuration: two
  recipe arms whose settings resolve to the same recipe, or two other
  arms that differ only in name.
- **[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md)**
  lists the arms of a benchmark that sent byte-identical requests to an
  earlier arm on every item and run, and the recorded settings that
  differ between them. Those settings changed nothing that was sent:
  `top_k` under the `fast` recipe, which sends the whole document, is
  one.
- **[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)**
  returns every setting of every stage in one table of 228 rows: the
  ingest, segment and read schemas (with the entries of `cleaner_opts`
  and `layout_opts` the built-in code reads), the arguments of the
  screening, extraction, synthesis and evaluation functions, and every
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  option. Each row has its stage, the function that takes it, its
  default, tier, evidence status and source, the first sentence of its
  help, and the guide section that explains how to choose it. It is
  built from the schemas, the option rules, the functions’ arguments and
  the installed help when it is called, and a test fails when a declared
  setting is missing from it.
- **[`gr_settings()`](https://elkronos.github.io/harnessr/reference/gr_settings.md)**
  returns the schema of the read, segment or ingest settings, and
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) of a
  schema gives each setting’s default, range, tier, evidence status and
  source.

### Settings that were constants

Values that were fixed in the code are now settings, each with the value
it had as its default, so a run at the defaults sends the same requests
and keeps the same cache, store and replay keys. A new read, segment or
ingest setting is stored in the spec only when it is not its default,
and a new option is recorded in a trace’s options, and joins a key, only
then. Each setting’s help says where its default came from; almost none
has a measurement behind it.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)**:
  `auto_max_tokens` (50000) and `auto_room_share` (0.5) set when
  `answer_document(recipe = "auto")` reads with `"fast"`;
  `reasoning_floor` (2048) is the least output cap sent to a reasoning
  model, and `0` turns the raise off; `output_reserve_share` (0.25) is
  the share of the window
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  reserves for the reply; `near_verbatim_sim` (0.90),
  `near_verbatim_sim_short` (0.95) and `near_verbatim_short_chars` (40)
  set when the edit-distance matcher scores a quotation `near_verbatim`.
  A non-default `reasoning_floor` joins the response-cache key, and it,
  `output_reserve_share` and the near-verbatim settings join the store
  key of
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
- **[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)**:
  `accept_near_verbatim` (FALSE) lets a near-verbatim quotation stop the
  `iterative` reader under `verify = TRUE`, and is refused without it;
  `max_merge_levels` (6) caps the merge tree of `map_reduce` and the
  other merging readers, and the worst case counted before a run counts
  that many levels; `restate_tokens` (1200) is the length above which
  `restate = "auto"` repeats the question; `bm25_k1` (1.5) and `bm25_b`
  (0.75) are the BM25 parameters of rerank’s prefilter and lexical
  retrieve, the usual values in Robertson and Zaragoza (2009,
  <doi:10.1561/1500000019>); `lexical_blend` (0.5) weighs cosine against
  BM25 in an offline `retrieve`.
- **[`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)**:
  `context_reply_tokens` (90) and `context_document_tokens` (1500) for
  `contextual` under `context_source = "llm"`, and
  `proposition_reply_tokens` (2000) for `proposition`.
- **[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)**:
  `layout_opts` changes the PDF running-head pass (`depth`, `share`,
  `min_pages`, `max_chars`, `max_words`). Under `cleaner_opts`,
  `references_after` (0.4) sets where the `references` cleaner may find
  a bibliography heading; it keeps the code’s behaviour, a heading at or
  after 40% of the text, which a comment had described as “the last
  40%”. `header_max_chars` and `header_min_repeats`, which
  `headers_footers` already read, are now documented. The settings
  column of
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  names each entry of `layout_opts` and `cleaner_opts`, as
  `layout_opts.depth=3`, and the ingest step of a run’s trace records
  them under `settings` when any is set.
- **[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)**:
  `coherence_rounds` (1) lets each revision pass run more than once,
  each round checked as a pass is and the pass stopping at a round that
  is discarded or changes nothing (paper-orchestra runs up to 3, with no
  recorded evidence for that number); `figure_bands` (about 0.10, over
  and under 0.25) sets how near a qualified figure must be; `prominence`
  (thirds) sets how many claims get each sentence budget; and
  `study_weights` takes a function that weighs the studies claims are
  ranked by. `$coherence` has a `round` column.
- **`gr_calibrate(max_width = 0.10)`**,
  **`hr_report(auto_bootstrap_at = c(items = 300, clusters = 30), min_runs = 5)`**
  and
  **`hr_calibrate_signal(min_errors = 100, isotonic_min_items = 1000, min_clusters = 20)`**.
  None of these numbers was measured. The coverage simulation
  (`dev/sim-coverage.R`) measured the two interval methods at two
  designs only, 386 items in 40 clusters and 50 items in 10; the switch
  to the bootstrap at 300 items and 30 clusters lies between them and is
  itself untested. A calibration record held to a bar other than the
  default says so in its `notes`.
- **`hr_param(evidence =)`** must be a list of `status` (`"measured"`,
  `"cited"` or `"untested"`) and a non-empty `source`. Every parameter
  of the read, segment and ingest schemas declares one, their help pages
  list them under “Where the defaults come from”, and
  [`print()`](https://rdrr.io/r/base/print.html) of a schema shows each
  parameter’s tier and evidence status. Each schema keeps at most five
  `basic` parameters: the read spec’s are `reader`, `model`, `top_k`,
  `cite` and `verify`, and the rest are `advanced`. No default changed.

### Evaluation: benchmarks, judges and statistics

#### Agreement and estimation statistics

- **New
  [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md)**
  gives Wilson, Clopper-Pearson or Jeffreys intervals for proportions,
  vectorised over `x` and `n`, two-sided or as a one-sided bound. Wilson
  matches `prop.test(correct = FALSE)`, including a lower bound of
  exactly 0 at `x = 0` and an upper bound of exactly 1 at `x = n` (the
  formula alone left a rounding error there for 38 and 60 of the values
  of `n` from 1 to 200, such as a lower bound of 2.8e-17 at 0 of 10),
  and Clopper-Pearson matches
  [`binom.test()`](https://rdrr.io/r/stats/binom.test.html). The help
  says which to use: Wilson for descriptive rates, Clopper-Pearson for
  any “at least” or “at most” guarantee.

- **New
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)**
  reports agreement between two raters as the count table with observed
  agreement, Cohen’s kappa (standard error and a bootstrap interval over
  items), the prevalence and bias indices, PABAK, Gwet’s AC1 with its
  variance interval, positive and negative specific agreement, and, when
  `positive` is given, sensitivity, specificity, PPV and NPV against the
  second rater. `paradox_flag` marks tables where kappa should not be
  compared across samples. For a matrix of coders, or a level other than
  nominal, it reports Krippendorff’s alpha at the nominal, ordinal,
  interval or ratio level with a bootstrap interval, and reports only
  percent agreement, with a note, below 30 items or for a constant
  field. It has [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  methods, and its bootstrap leaves the caller’s random state as it was.
  Factor levels that neither rater used are left out of the two-rater
  table with a note, and a `positive` label that is not among the labels
  is an error. When coders’ factors carry different level sets, ordinal
  alpha merges them keeping each coder’s order (low, high and low, mid,
  high give low, mid, high), and levels that conflict or leave two
  levels unordered are an error.

- **New
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)**
  estimates a total (Horvitz-Thompson), a mean (Hajek) or a ratio of
  totals from a sample drawn with known inclusion probabilities,
  optionally stratified, with the difference estimator when predictions
  for the whole population are given, and a bootstrap interval that
  resamples within strata with the finite population correction (the
  Rao-Wu rescaling bootstrap). A stratum judged in full (pi = 1) adds no
  variance: a census of 20 records gives se 0 and the interval \[12,
  12\] for a total of 12, and a simple random sample of 100 from 200
  with 30 eligible gives se 6.5, the design value.

- **New
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md)**
  gives a prediction-powered estimate of a mean from many model-labelled
  units and a few labelled by people, with the power-tuned PPI++ weight
  by default and inverse-probability weighting when the labelled units
  were drawn with unequal probabilities.

- **New
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)**
  runs the alternative annotator test of Calderon, Reichart and Dror
  (2025, <doi:10.18653/v1/2025.acl-long.782>): whether a model’s labels
  can be used in place of three or more human annotators, with the
  margin set by their declared expertise, a Benjamini-Yekutieli
  correction, the winning rate, and the winning rate over margins from
  0.05 to 0.20. Annotator column names must be unique and non-empty.

#### Agreement on extracted fields

- **New
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)**
  compares two extraction tables for the same documents, a model’s
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result against a person’s or two people’s, matched on `document`. Each
  field gets Krippendorff’s alpha at a declared level (`levels =`; by
  default interval for `integer` and `number` fields and nominal
  otherwise) with a bootstrap interval over documents, percent agreement
  and the number of documents compared. “Not reported” is a category of
  its own in a nominal field; an ordinal, interval or ratio field gets a
  separate row for agreement on whether it is reported, and its value
  row covers the documents both tables report. Below 30 documents or for
  a constant field alpha is `NA` and a note says why. Rows of a
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result that failed or were read only in part are not taken as
  reporting nothing, duplicates are left out (a blank `duplicate_of`, as
  a table saved with `write.csv(na = "")` reads back, is not a
  duplicate), and `$pairs` lists every cell side by side for reading the
  disagreements.

#### Benchmarks: arms, references, scorers and `hr_benchmark()`

- **New
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)**
  describes one configuration to compare: a function of an item and a
  context that carries the client, a trace of the run alone, the
  governor and the run’s `draw_index`, with `ctx$call()` as a shortcut
  for
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  that fills in all three. `run` is required. The arm records its
  settings, a version and a hash of its code and settings, which is the
  same in every session and after
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html), also for an arm
  built inside a function of yours. The hash covers the values the code
  reads from where it was written, the workspace included, so an arm at
  top level that reads a global prompt gets a new hash when the prompt
  changes.

- **New
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)**
  holds the items to score, their labels, clusters, splits (`"dev"`,
  `"exploratory"`, `"calibration"`, `"test"`, `"final"`), inclusion
  probabilities, strata and coder labels, with a content hash. Labels,
  clusters, splits, inclusion probabilities and strata given with names
  are matched to the items by name (`c(q2 = "Lima", q1 = "Paris")` gives
  q1 Paris), and names that are not the item ids are an error of class
  `hr_bad_reference`. Items can be added with
  [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  until a benchmark starts scoring the reference; after that every copy
  of it, and every reference grown from it, refuses new items with an
  error of class `hr_reference_locked`.

- **New
  [`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)**
  states the scoring contract (correct, outcome and failure kind for
  each run), and
  **[`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)**,
  the default, compares text after folding case and white space, and
  sorts parse failures, errors, `NOT_IN_DOCUMENT` and failures an arm
  reports itself apart from wrong answers. A number in a label is
  compared in plain digits, so the label `100000` accepts `"100000"`.

- **New
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)**
  runs every arm on every item of the chosen splits `runs` times (5 by
  default; fewer warns) and returns one row per cluster x item x arm x
  run with correctness, failure kind, tokens by kind, cost and its
  provenance, seconds, the draw index and the id of the run’s trace. Run
  `r` is draw `r`, so repeated runs are separate cache entries and
  recorded draws, and an arm whose runs come back as one stored reply
  (the same cache entry, a repeated replay, a repeated response id) is
  refused with an error of class `hr_duplicate_draw`. Each draw is also
  recorded under the arm’s name, and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  answers an arm only with its own replies, so replaying some of the
  arms, or the arms in another order, gives each arm what it got even
  when two arms sent the same request. Stages called inside an arm with
  `trace = ctx$trace`, such as
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  or
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  send their requests at the run’s draw too; a request given a fixed
  `draw_index` still sends that one. The whole benchmark is held to one
  governor; a run with a refused request is recorded as a budget stop
  and counted wrong, and so is a run that a reader’s pre-flight check
  stops with `gr_call_cap` or `gr_cost_cap`, in an arm from
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  or one of your own. The benchmark warns (class `hr_budget_stopped`)
  with the number of runs stopped, the limits that stopped them, how
  many count against an arm, and the first run stopped. With no governor
  the limits are
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)’s,
  set for one run of a reader (400 calls), and the warning gives the
  values of the options that stopped runs and, for a call, spending or
  token limit, says to pass a governor sized for the benchmark. A reader
  stopped by its own check before its first request leaves a
  `budget.preflight` note on the run’s trace naming the limit, and the
  errors that check raises carry the limit in `$limit`. Every run on an
  item with no label has `correct = NA`, failures included, so such an
  item never counts against an arm. Rows on the dev split are marked not
  reportable. [`print()`](https://rdrr.io/r/base/print.html) shows
  accuracy per arm over the reportable rows and labelled items, with the
  dev split’s accuracy in its own column, descriptive only.

- The `ctx` an arm’s run receives has three more shortcuts, each sent
  through the run’s client, trace, governor and draw.
  `ctx$call_json(messages, schema, ...)` makes a structured call and
  returns the parsed reply, or a failed `gr_result` when the request
  failed or the reply does not meet the schema, which the scorers count
  as an error. `ctx$judge(candidates, ...)` calls
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  with `trace = ctx$trace`, so the judge’s cost is in the run’s `usd`
  once; pass `rubric` as
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  needs. `ctx$note(name, value, refs = NULL)` records a signal about the
  run’s item with
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md).

- [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  accepts an `hr_bench`. It reads each run’s own trace and adds `arm`,
  `run` and `item` columns; the benchmark’s folded trace is not read, so
  each signal is listed once.

- **Self-judging is recorded.**
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  takes `judge_model`, the configuration’s model by default, and
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  adds a `self_judged` column: `TRUE` when the judge’s model equals the
  model or served model of one of the run’s requests, `FALSE` when the
  run asked a known model and none equals it, `NA` otherwise. The match
  is exact and nothing is refused;
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  adds a note counting the self-judged runs per arm. `hr_bench` has the
  new column before `reportable`.

- New
  [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  says how far a benchmark’s arms fail on the same items: the phi
  coefficient between each pair’s errors within strata of item
  difficulty (or strata you give), pooled over the strata; the share of
  items both got wrong where they gave the same wrong answer (Kim et
  al. 2025, <https://arxiv.org/abs/2506.07962>); and a sample of items
  every arm got wrong, for a person to check. It reads the benchmark’s
  rows and sends nothing. Yen’s Q3 from a one-parameter mixed model is
  not computed, since it would need lme4, which harnessr does not depend
  on.

#### Benchmark reports: `hr_report()`

- **New
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)**
  turns the reportable rows of an
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  into accuracy per arm (mean over runs within each item, then over
  items) with intervals that keep clusters together. With the default
  `method = "auto"` and at least 300 items and 30 clusters it uses
  `method = "bootstrap"`, a studentised (bootstrap-t) cluster bootstrap:
  it resamples whole clusters with all their items, runs and arms (B =
  2000, or 5000 with `confirmatory = TRUE`), each resample studentised
  by its own linearised standard error. Below either threshold it uses
  the new `method = "cluster_t"`, a cluster-robust t interval on the
  logit scale: the linearised variance of the ratio estimator with the C
  / (C - 1) factor and t quantiles on C - 1 degrees of freedom (Cameron
  and Miller 2015, <doi:10.3368/jhr.50.2.317>). Both can be asked for at
  any size. Where neither is defined (accuracy 0 or 1, or the same in
  every cluster) the arm gets Korn and Graubard’s interval, one-sided
  from the bound at 0 or 1, with a note. `method = "exact"` gives
  Clopper-Pearson on the effective number of items from cluster totals
  (Korn and Graubard) instead, with items rather than runs as trials,
  and `method = "bayes"` a Bayesian beta-binomial model with a cluster
  random effect and flat priors, with a note on its calibration. No
  interval treats items or runs as independent trials.

  The coverage simulation (`dev/sim-coverage.R`, 2000 replicates) chose
  these methods over a BCa cluster bootstrap and the Bayesian model,
  which failed it: BCa covered 93.5% for accuracy at 0.75 and 92.9% for
  the paired difference with 40 clusters, and 89.2% for the difference
  with 10 clusters; the Bayesian model covered 96.5% to 96.6% with 10
  clusters, its misses 2.9% to 3.2% below the truth and 0.2% to 0.5%
  above. With the methods above the same simulation passes: accuracy
  95.5% and 95.0%, difference 94.7% with 40 clusters; accuracy 95.8% and
  95.7%, difference 95.7% with 10 clusters.

- The report also gives paired differences between arms (every pair, or
  the ones in `contrasts`) with cluster-robust t intervals on C - 1
  degrees of freedom at every size, cut to \[-1, 1\] (when every cluster
  gives the same mean difference, so the cluster variance is 0, Tango’s
  score interval with the items as pairs and the item count scaled for
  C - 1 degrees of freedom, with a note), single-step max-t simultaneous
  intervals over all pairs from the multivariate t with the same
  correlation (Hothorn, Bretz and Westfall 2008,
  <doi:10.1002/bimj.200810425>), and bootstrap rank intervals in place
  of a ranking by point estimate. A pair whose cluster variance is 0
  takes Tango’s interval at the Bonferroni share (1 - conf) / number of
  pairs, and the max-t critical value over the rest is then taken at 1 -
  (1 - conf) x (pairs with variance above 0) / (number of pairs), so the
  family stays at conf: with 3 pairs, one at variance 0, and 12 clusters
  it is 2.43, where the full-level 2.20 left the family at up to 6.7%
  error. The `critical` column is `NA` on the Tango rows.
  [`print()`](https://rdrr.io/r/base/print.html) shows the simultaneous
  interval of a contrast written against benchmark order (b - a) as the
  negated interval of its pair, \[-upper, -lower\]. The report also
  gives flip rate, TARa and run-level SD; pass^k with the unbiased
  estimator; dollars and tokens per item and per correct item with
  intervals, flagging arms whose cost rests on estimated token counts
  for more than 5%; the cost-accuracy frontier with each arm’s share of
  resamples on it; failure counts with accuracy recomputed without parse
  failures and refusals; and within-item and between-item variance on
  the probability scale, with a note to use 10 runs when runs account
  for more than 10%. Below 5 runs the report is descriptive only,
  without intervals. An item scored on some runs but not all is refused.
  It has [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  methods and leaves the caller’s random state as it was. The BCa
  intervals used for cost and pass^k count a resample as below t0 only
  when it is more than 1e-12 x max(1, \|t0\|) below it, so a resample
  that ties with t0 up to a rounding error is not counted. This is the
  count in exact arithmetic; boot.ci() counts sum(t \< t0) and can
  differ when there are such ties (484 against 495 of 999 resamples in
  one test, moving the limits by less than 0.001).

#### Non-inferiority contrasts and the minimum detectable difference

- **New
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)**
  give the smallest paired accuracy difference a clustered design can
  detect, and the items needed for a given one, from n_eff = (t\_(C - 1,
  1 - alpha’) + t\_(C - 1, power))^2 x p_disc / Delta^2 with t quantiles
  on C - 1 degrees of freedom for C clusters, the degrees of freedom of
  the report’s non-inferiority bound, and the design effect DE = 1 +
  (m - 1) x ICC_D, where ICC_D is the intra-cluster correlation of the
  paired item difference and m becomes (cv^2 + 1) x m for unequal
  clusters. With `n_contrasts` above 1, alpha’ is alpha / n_contrasts,
  the first step of Holm. For 480 questions in 80 documents at ICC_D 0.2
  and p_disc 0.2 this gives DE 2, 240 effective items and an MDD of 8.2
  points, or 10.7 points after Holm over nine contrasts (8.1 and 10.4
  with normal quantiles).
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  finds the number of items by root finding, since the degrees of
  freedom depend on it, and both refuse a design of one cluster.
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  also takes a true difference below 0. Its
  [`print()`](https://rdrr.io/r/base/print.html) rounds the clusters up
  first and gives the items as that many clusters of m: 840 items in 140
  clusters of 6 for n_items 837.8.

- **New
  [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  and
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)**
  fix non-inferiority contrasts (arm, reference arm, margin, whether it
  must also be cheaper) against an
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  before a benchmark scores it. A confirmatory margin below the design
  MDD at 80% power after Holm is refused with an error of class
  `hr_margin_below_mdd`; with `confirmatory = FALSE` it is registered as
  exploratory. The check is at one-sided alpha 0.025 or less whatever
  level the design was given at, and a design with more items or
  clusters than the reference holds on the test and final splits is
  refused. A reference already being scored, or one rebuilt with the
  same content, is refused (`hr_registration_after_scoring`), and the
  registration is hashed.
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  takes whole numbers of items and clusters only.

- **[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  gains `registration`.** Each registered contrast is non-inferior only
  if the one-sided lower bound of the accuracy difference is above
  -margin and, when it tests cost, the upper bound of the paired cost
  difference (BCa cluster bootstrap) is below 0. The accuracy bound is
  the cluster-robust t bound of the report’s paired differences, taken
  one-sided on C - 1 degrees of freedom (the Tango bound with items as
  pairs when every cluster gives the same mean difference), so at
  one-sided 0.025 it is the lower end of the printed 95% contrast
  interval. A BCa cluster bootstrap bound undercovered the paired
  difference in the coverage simulation (92.9% with 40 clusters, 89.2%
  with 10). Confirmatory contrasts are tested with Holm’s step-down
  procedure, exploratory ones at alpha. The design and achieved MDD are
  printed beside every verdict (the achieved one on the linearised
  standard error and the same t quantiles as
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
  and `NA` when the cluster variance is 0), and a contrast that passed
  its registered test is reported as passed even when the achieved MDD
  exceeds its margin. Tango’s (1998) paired score interval on effective
  counts, at most one pair per item, is given as a cross-check. A
  changed registration, or one for another reference, is refused. Each
  contrast’s `p_value` is the smallest one-sided level at which it
  passes, found by bisection down to 1e-6. With a cost test the search
  stops at 1 / (B + 1) (1 / 2001, about 5.0e-4, at B = 2000): below that
  level the BCa cost bound is the most extreme resample and stops
  moving.

- **Dev-split rows are refused as evidence.** A report with a
  registration or `confirmatory = TRUE` errors with class
  `hr_dev_not_evidence` when the benchmark holds rows on the dev,
  exploratory or calibration split or rows marked not reportable.

#### Benchmarking reading recipes

- **New
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  and
  [`gr_arms()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)**
  wrap reading recipes as benchmark arms. Each run reads the item’s
  document with
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  or with
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  when the document is already chunked, and returns the `gr_answer`,
  with every request on the run’s own trace. That trace gives every
  request of the run, segmenter and reader requests included, the run’s
  draw index, so repeated runs under a cache or a recording are separate
  draws. A reader that refuses to start because the run’s call or
  spending limit leaves too little returns a partial `NOT_IN_DOCUMENT`
  answer noting the limit, which is scored as a budget stop rather than
  an error. The arm records the recipe and its settings, and its version
  is the package version.

- **New
  [`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md)**
  builds an
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  of questions about documents from questions, documents and acceptable
  answers (one string or a list of alternatives per question).
  Unanswerable questions, given as flags, ids, positions or the answer
  `NOT_IN_DOCUMENT`, are labelled `NOT_IN_DOCUMENT`. The payload an arm
  is given holds the question and the document only: whether an item is
  unanswerable is in its label. Items are clustered by document by
  default.

- **New
  [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)**
  marks an answer right when it contains an accepted answer after
  folding case, white space and thousands separators (`"1,204"` matches
  `"1204"`), with numbers matched whole (`"12"` is not in `".12"` or
  `"-12"`, but is in `"12-15"`, and `"45.2"` is in `"45.2m"`), a numeric
  label written in plain digits, and an unanswerable item right when
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  is true and no limit or refusal stopped the run. Wrong answers are
  sorted into parse failures, budget stops, refusals, `not_in_document`
  and wrong.

#### Judges and their validation record

- **New
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)**
  asks a model to choose between candidates (`"select"`), compare two
  (`"pairwise"`) or grade one against a reference (`"grade"`).
  Candidates are shown under the letters A, B, … only, and each item is
  asked in two presentation orders: reversed for candidates, reference
  first and then response first for grading. A verdict that differs
  between the orders, mapped back to the candidate it names, is returned
  as `"unresolved"` with `degradation = "judge_inconsistent"`; a failed
  request or a reply with no allowed verdict is `"failed"`. One order is
  allowed for grading only. With more than two candidates, `orders`
  above 2 shows cyclic rotations. Requests go through the same path as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  so the governor, a cache keyed with `draw_index` and the trace all
  apply, under the labels `judge.<mode>.o<k>`. Given a `trace`, the
  judge is a step of the run that trace records: its requests count
  against the trace’s governor, go out at the trace’s draw index and
  draw scope unless `draw_index` names another, and are folded into the
  trace when the judgement ends, each naming the judge in its `judge`
  field. The note it adds records no tokens, so cost summaries count the
  judge once. A `governor` given with a `trace` is applied with the
  trace’s, the lower of each limit, so a judge inside a benchmark run
  cannot take the run past the benchmark’s `max_calls`. `self_judged` in
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  leaves the judge’s requests out. `$trace` and `$judge_cost` hold the
  judge’s requests alone. A judge called without a trace, and
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
  keep their calls apart.

- **New
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)**
  holds what decides a judge’s answers (model, mode, rubric, the
  package’s instructions for the mode, reply schema, orders, how
  verdicts are combined, the positive grade) with a SHA-256 hash of
  them.

- **New
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md).**
  From blind human labels on a judge’s decisions, the record gives
  Cohen’s kappa with a bootstrap interval and the full
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  set, sensitivity and specificity with Wilson intervals (and the
  sensitivity half-width), and the swap-inconsistency rate. Items the
  judge left unresolved or failed on count as not called positive, the
  rule
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  applies, so the figures describe the judge as the scorer uses it.
  Fewer than 50 human-positive or 50 human-negative items are refused
  with `hr_judge_too_few_labels`, and the minimums cannot be lowered.
  Text labels such as `"pass"` and `"fail"` default to the
  configuration’s positive grade. A `judge` column that shares no value
  with `human` (logical calls beside `"pass"`/`"fail"` labels) is
  refused with `gr_bad_setting` rather than counted as all negative. The
  optional columns `consistent`, `outcome` and `config_hash` are read by
  exact name, so an extra column such as `consistently_long` is ignored.
  The record is keyed by the configuration hash;
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  is `FALSE`, naming what changed, when the model, rubric, prompt,
  schema, orders, aggregation or positive grade differ, or when the
  record was edited.

- **New
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)**,
  a benchmark scorer that grades each output against its label with a
  grade-mode judge. It refuses to be built without a valid record
  (`hr_judge_unvalidated`). Unresolved judgements count as wrong and
  failed ones as errors, and the judge’s requests stay in the scorer’s
  own trace, out of the benchmark’s cost columns. A `draw_index`
  argument sets the cache draw for the judge’s requests.

- **New
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)**
  corrects judge-scored accuracy with human labels on a sample through
  [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md):
  prediction-powered inference, and the inverse-probability weighted DSL
  form when the labelling probabilities vary. It also reports the
  uncorrected judge mean. Its normal interval needs enough labelled
  items in every inclusion stratum; with few labels at small inclusion
  probabilities it is too narrow.

#### Baselines without a model

- **New
  [`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md)**
  turns texts into an l2-normalised tf-idf matrix: lower-cased runs of
  letters and digits, terms in at least `min_df` texts (at most
  `max_features`, the most frequent), raw counts times the smoothed idf
  log((1 + n) / (1 + df)) + 1. It is a dense base R matrix, which suits
  a reference or screening set of a few thousand texts.

- **New
  [`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md)**,
  a ridge-penalised logistic regression on tf-idf features fitted by
  iteratively reweighted least squares and cross-fitted by fold, so each
  item is predicted by a model that never saw it. Folds are stratified
  by label, or keep each `cluster` whole. The vocabulary and idf are
  fitted on each training fold only. More than two labels are fitted one
  against the rest. It returns the out-of-fold probabilities and labels,
  the training size of each fold, and accuracy with a Wilson interval
  from
  [`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md).

- **New
  [`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)**
  simulates prioritised screening over a fully labelled set, as ASReview
  does: it starts from `seed_n` relevant and irrelevant records, refits
  after each `batch`, and screens the record with the highest predicted
  relevance next. The model is the same ridge logistic regression or
  multinomial naive Bayes. It returns the screening order, the recall
  curve, the records screened to reach 95% recall, <WSS@95> and the
  number a random order would need on average.

- **New
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)**,
  the hypergeometric stopping test of Callaghan and Muller-Hansen (2020,
  <doi:10.1186/s13643-020-01521-4>) for prioritised screening. After
  each screened record it gives the p-value for recall still being below
  `target` given the records left unscreened, and the first point where
  screening may stop at `alpha`. It takes a vector of relevance in
  screening order, with unscreened records as trailing `NA`, or an
  [`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
  result.

#### Drift checks

- **New
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)**
  reruns an arm live on the items of a frozen
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  and reports, item by item, which items were lost, gained or moved,
  with their most common output before and after. Two tests are fixed in
  the call, with `alpha` and an optional `alert` threshold. (a) The
  accuracy change, live minus frozen, by a BCa cluster bootstrap over
  documents on paired item accuracy, with the clustered McNemar test of
  Obuchowski (1998,
  `doi:10.1002/(SICI)1097-0258(19980715)17:13<1495::AID-SIM863>3.0.CO;2-I`)
  beside it as a cross-check. (b) Excess instability: the flips between
  frozen and live runs against the flips among replicate runs, frozen
  and live, one-sided, on the same cluster resamples. Per item it
  estimates the squared change in accuracy, so it sees losses and gains
  that cancel in accuracy and noisy items that turn deterministic; it
  needs at least 2 live runs. The alert is crossed when the whole
  accuracy interval lies beyond the threshold, and `alert_not_ruled_out`
  reports the weaker reading, an interval that reaches beyond it. Moved
  items whose runs disagreed are counted apart in the printout, since
  their moves can be run-to-run variation. Fewer than 5 frozen runs is
  refused (`hr_drift_few_runs`), as are a changed arm, another reference
  or scorer (`hr_drift_mismatch`) and a live rerun answered from a cache
  or a recording (`hr_drift_not_live`). The live rerun is returned as an
  `hr_bench`.

#### Validation of the intervals and the MDD

- **A nightly validation job checks the report’s statistics on simulated
  benchmarks.** `dev/sim-coverage.R` simulates clustered corpora with a
  known effect, document ICC and run variance, reports each with
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  and gives the coverage of the accuracy and paired difference intervals
  over 2000 replicates with its Wilson 95% interval, in a large design
  (386 items in 40 clusters, studentised cluster bootstrap) and a small
  one (50 items in 10 clusters, cluster-robust t on the logit scale,
  with the Korn-Graubard interval beside it). An interval passes when
  that Monte Carlo interval contains 95% and its lower end is at least
  93%. `dev/sim-power.R` sets
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  against a power simulation of the report’s cluster-robust t
  non-inferiority bound and passes when the simulated MDD is within 1
  point. Both exit with status 1 on a failure. The workflow
  `.github/workflows/validation.yaml` runs them every night and by hand,
  never on pull requests, and keeps the printed tables as an artifact.
  The power table’s `power_check` column also marks a design whose
  simulated power at the formula’s MDD lies below or above the target
  beyond Monte Carlo error (“below target” or “above target”), without
  failing the run.

- The
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  help gives the power simulation’s result (2000 replicates, seed 1):
  the MDD was 0.16 and 0.17 points below the simulated one at 80 equal
  clusters (simulated power at the formula’s MDD 78.55% and 78.30%) and
  0.25 points above it at 40 unequal clusters (81.60%). With normal
  quantiles it was 0.26 and 0.41 points below at 80 clusters (power
  77.20% and 76.05%, short of 80% beyond Monte Carlo error), which is
  why the formula takes t quantiles.

#### Signals, calibration records and gate thresholds

- **New
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md).**
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  records a value the package produced about its own work (a
  self-signal) into a trace, as a local step labelled `"signal"`; it
  sends no request, so requests and cache keys are unchanged.
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  reads every recorded signal back from a trace, an answer or a list of
  them as one table, a row per value, with the value as text and as a
  number. A trace object reached twice in the list is read once; two
  separate traces are both read even when they share a `run_id` (two
  traces made with `hr_trace(run_id = "pilot")` give 2 rows, not 1).

- **Three readers record a signal.** `iterative` records
  `gr.iterative.can_answer` for each step whose reply parsed, `preview`
  records `gr.preview.skip` for each section of a usable plan (the
  plan’s own decision, before any section is demoted to skim), and
  `ensemble` records `gr.ensemble.adjudicate` as `"model"`,
  `"concatenated"` or `"single member"`. No reader behaves differently:
  each answer, each request and each cache key is as before, and a trace
  from these readers has one more local step per signal.

- **New
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)**
  measures a signal against a graded set that must include unanswerable
  items, on the half of each cluster’s items not used to fit the map:
  the Brier score with its reliability, resolution and uncertainty
  decomposition (and the two within-bin terms that make it exact over
  binned forecasts), type-2 AUROC, the area under the risk-coverage
  curve with the selective risk at 50, 80 and 90 percent coverage, and
  the debiased equal-mass calibration error over 5 to 10 bins, each with
  a cluster bootstrap interval (`NA` when the calibration half has one
  cluster, with a note below 20 clusters). AUROC and the risk-coverage
  curve are taken on the signal itself, so a signal that is higher when
  the item is wrong shows an AUROC below 0.5 even after the map turns it
  round. The map is Platt scaling, isotonic regression (only from 1000
  graded items, counted before the split) or none. A map that does not
  increase with the signal keeps the record advisory. The record is
  keyed by served model, model version, task, format, prompt hash,
  effort, module and contract version, starts `advisory`, says why, and
  has [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  methods.

  The ECE and the Brier decomposition use the same bins, and items with
  the same `p` always share one, so the ECE does not depend on row
  order. `bins` is the number of bins formed: 2 for a logical signal,
  which therefore stays advisory under the 5-bin rule. A graded set with
  a `split` column is calibrated on its `calibration` rows alone, with
  the rows left out counted in `notes` and a message, and one with no
  calibration row stops with `hr_bad_calibration`. Columns are read by
  exact name, so a `cluster_size` column is not taken for `cluster`.

- **New
  [`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md)**
  is `FALSE` when any key field of a record differs from the run’s, and
  names the fields.

- **New
  [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)**
  picks a threshold by Learn-then-Test: the thresholds are tested from
  strict to loose with a one-sided Clopper-Pearson bound on the error
  among accepted items, or on the miss rate for exclusions, and the
  loosest one before the first failure is kept. The bound is taken on an
  effective sample, `n / deff` items with `k / deff` errors, where the
  design effect `deff` is the cluster variance of the error rate over
  the variance with each item its own cluster, never below 1. Items from
  one document are not independent: with 30 documents of 20 items, a
  true error rate of 0.12 and an intraclass correlation of 0.3, a gate
  at `alpha = 0.10` and `delta = 0.05` that took the items at face value
  passed in 8.7 percent of draws, and with the design effect it passes
  in 2.4 percent. Unclustered items give `deff = 1` and the exact
  Clopper-Pearson bound. `$gate` reports `deff` and `n_eff`, and
  `$gate$path` the `deff` of every threshold. It starts where enough
  items are acted on for the bound to reach `alpha`, and reports
  `"none passed"` or `"too few items"` when nothing qualifies. A record
  becomes `"gating"` only with a passing threshold, at least 100 wrong
  items in the graded set, a map that increases with the signal and an
  ECE over at least 5 bins.

- **New
  [`hr_signal_policy()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
  and
  [`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md).**
  A signal gates its action only with a gating record for the same
  signal and action whose key matches the run; otherwise it stays
  advisory (`gated = FALSE`), the item is routed to a check, a person or
  nowhere, and `reason` says why. Nothing in the package calls
  [`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
  yet, so nothing gates by default.

#### Splits and label sheets

- **New
  [`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)**
  assigns reference items to the `dev`, `exploratory`, `calibration`,
  `test` and `final` splits by cluster, so every item of a document
  lands in the same split. The default shares are 10% dev, 10%
  exploratory, 30% calibration and 50% test. Each cluster’s place comes
  from the SHA-256 digest of the seed and its id, so the assignment does
  not depend on row order or the session’s random state. With
  `method = "stable"` (the default) adding or dropping documents never
  moves another one; `method = "balanced"` gives each split its share of
  clusters by largest remainders. The result reports clusters and items
  per split beside the target shares, and warns with `hr_empty_split`
  when a split given a share receives nothing. A whole-number cluster id
  is hashed written in full, so document 300000 gets the same split
  stored as a double or as an integer. Columns are matched by exact
  name: a frame with no `item_id`, `id` or `cluster` column does not
  take `ideal_answer` for its ids or `cluster_size` for its clusters.

- **New
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)**
  writes a CSV for people to label, with an instructions file beside it,
  for five kinds of set: QA answers, a screening reference, extraction
  fields, a calibration graded set and judge validation verdicts. Each
  row has an `item_id` and empty decision columns. A blind sheet (the
  default) copies only the columns a person needs to judge the item, so
  no model output or sampling detail reaches it. With several reviewers
  each gets a sheet of their own. The help page gives the number of
  items each set needs for the package’s own evaluation. Ids come from a
  column named exactly `item_id` or `id`; a frame with neither gets
  `qa-0001`, `qa-0002` and so on, so a column such as `ideal_answer`
  never reaches the `item_id` column of a blind sheet.

- **New
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)**
  reads filled sheets back, checks every value and id, and stops with
  `gr_bad_labels` naming the sheet, row and item of each value it cannot
  read. It returns a screening reference that
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  and
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  take, an extraction table for
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md),
  and calibration labels with clusters, with the items’ own columns
  joined back by id (an item column named like a decision, such as the
  model’s `answer` or a judge’s `verdict`, comes back as
  `model_<name>`). Only a calibration sheet written with `blind = FALSE`
  has the `correct` column
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  needs; a blind one gives reference answers, and the model’s answers
  are scored against them to make `correct`. A `blind = FALSE`
  calibration sheet read back without `items` turns its `model_score`
  column back into the number `score`, so it is a graded set either way.
  A blind screening sheet carries the reference’s frame as an opaque
  key, so it reads back as a usable reference without `items`.

- **`gr_label_sheet("pairwise")`** writes two texts per row as `text_1`
  and `text_2`, in an order drawn for each row from a SHA-256 digest of
  its id and texts, with the order kept in an opaque `order_key` tied to
  the row.
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  gives the person’s choice back in candidate order as `"A"`, `"B"` or
  `"tie"`, ready for `hr_judge_validate(positive = "A")`, where a tie
  counts as negative. A key edited or moved to another row is an error
  of class `gr_bad_labels`.

#### Segmentation metrics

- **New
  [`gr_seg_pk()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)
  and
  [`gr_seg_windowdiff()`](https://elkronos.github.io/harnessr/reference/gr_seg_pk.md)**
  measure how far a segmentation’s boundaries fall from a reference’s
  (Beeferman, Berger and Lafferty 1999, <doi:10.1023/A:1007506220214>;
  Pevzner and Hearst 2002, <doi:10.1162/089120102317341756>), with
  NLTK’s windows and default `k`, so values match NLTK’s on the same
  strings.
  **[`gr_seg_boundaries()`](https://elkronos.github.io/harnessr/reference/gr_seg_boundaries.md)**
  turns chunks, or a reference segmentation given as text, into the
  sentence-by-sentence boundaries they compare. It locates segments and
  sentences in the document, so a sentence the document repeats, such as
  “See note 3.” at the start of two sections, stays in the section it
  occurs in.
  **[`gr_seg_recall()`](https://elkronos.github.io/harnessr/reference/gr_seg_recall.md)**
  ranks each segmentation’s chunks for each question as the `retrieve`
  reader does and reports recall at k per segmenter, with no model call
  under the lexical embedder.

### Steps and chains

Steps and chains are opt-in and add no setting, so a default run sends
the requests it sent before, with the same cache keys.
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
shows them at work.

- `hr_step(name, fn)` builds a step: a function of `(input, ctx)` with
  the settings it was built with recorded beside it. With a `schema`,
  its settings are checked and resolved by
  [`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md);
  with `build`, the function is built from the settings when the step
  is, so a bad setting fails there. `input` and `output` declare what
  the step takes and returns.
- `hr_chain(..., name)` runs steps in order as one
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
  which
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  takes as it takes any arm, and
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  sweeps by path (see
  [`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md)
  below). Inside a chain each step gets `ctx$step` and
  `ctx$step_params`, and `ctx$params` is the arm’s.
  `hr_chain(old, judge = NULL, name = "nojudge")` derives a chain
  without one step; `x = step` replaces a step and a new name adds one.
  The arm records each step’s settings as `"step.setting"`, and its
  configuration is a hash of the steps’ code, the values it reads and
  their resolved settings. A step that takes chunks no earlier step
  returns warns (`hr_chain_gap`), and a step that cannot follow an
  answer is an error (`hr_bad_chain`). A step that takes a document no
  earlier step returns does not warn, since most chains start at the
  segment step, which ingests at the default settings.
- `hr_settings(x)` lists every setting of a step or a chain: one row per
  setting of each step’s schema, with the step, the setting, its
  resolved value, whether it was given, and the schema’s default, range,
  type, tier and evidence. A chain’s settings are named by path,
  `"step.setting"`. An arm from
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  or
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  is an error (`hr_bad_arm`) that points to
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md).
- `hr_set(x, ...)` builds a step or a chain again with some settings
  changed: `hr_set(chain, retrieve.top_k = 8)`, or
  `hr_set(step, top_k = 8)` for a single step. A path that is not a
  setting of a step’s schema, including a fixed extra setting, is an
  error (`hr_unknown_setting`). The values are checked as when the step
  was built, so an out-of-range number is clamped with a warning, each
  changed step keeps its class, and the chain’s configuration is that of
  the new settings: a setting set to its default gives the configuration
  of leaving it out.
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
  uses it to sweep a chain by path, as in
  `hr_sweep(chain, data.frame(retrieve.top_k = c(2, 8)))`, which gives
  `param.retrieve.top_k` columns in the benchmark.
- New
  [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  builds one stage of a run (`"ingest"`, `"segment"` or `"read"`) as an
  `hr_step` (class `c("gr_step", "hr_step", "function")`), with its
  settings checked against the ingest, segment or read schema when the
  step is built and its input and output declared, and
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  returns the chunks `retrieve` would send, ranked and scored, without
  the answer request. Inside an
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  run function or an
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  they use the run’s `ctx$client` and `ctx$trace`, so a benchmark counts
  and limits their requests.

### Command steps

[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
is opt-in: no command runs unless you build a step with one, so every
default run sends the requests it sent before, with the same cache keys.
Its three settings are declared with their evidence (`untested`), are
listed by
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
under the evaluate stage, and have walkthroughs in
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
that test each with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md).

- `hr_step_command(name, argv, parse, timeout, held, wd)` builds a chain
  step that runs a program you name, through
  [`system2()`](https://rdrr.io/r/base/system2.html), and reads its
  result as `"passed"`, `"failed"`, `"error"` or `"timeout"`. Each
  element of `argv` is one argument, quoted for the shell and never
  split; there is no default command, and `argv` is never taken from a
  model’s reply. `argv` may be a function of `(input, ctx)`, for a
  command that names a file an earlier step wrote. `OPENAI_API_KEY` is
  unset for the call and put back after it; the rest of the environment
  is inherited. `parse = "testthat"` reads the last testthat summary
  line, and gives `"error"` when there is none. A program stopped at
  `timeout` seconds carries the degradation `"command_timeout"`. The run
  is noted in the trace as `"step.command"`, with hashes of the command
  and the output, never the output.
- With `held = FALSE` the step adds its result to its input as `$check`.
  With `held = TRUE` it passes its input on, records the signal
  `"command.<step>"` and attaches the result as
  `attr(output, "hr_held")`, for a scorer.
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  refuses a step that is not held after one that is, with class
  `hr_held_not_last`.
- [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  reads its `"judge_inconsistent"` degradation from the same list of
  codes as the command step. Nothing it returns changes.
- [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  builds a coding sub-agent: a draft step, a visible check, a revise
  step that reads it, and a held check last that only the scorer sees,
  compared with the first draft alone. It also runs the two goals the
  steps were written for, a recipe swept over a grid next to an arm of
  your own and a chain with a judge step derived and swept, and says why
  a stand-in model’s handler must be stateless. A test builds the same
  loop from exported names only, on four small tasks, and checks it with
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md).

### Skills

Skills are opt-in: a step has one only when you give it
[`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md),
so every default run sends the requests it sent before, with the same
cache keys. A skill adds no setting to
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md):
its limits are fixed, and whether a skill helps is tested by comparing a
chain with and without it, as the “Skills” section of
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
does with
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
and an
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
over a function.

- `hr_skill(path)` reads a skill folder you choose: `SKILL.md`, whose
  header (`name`, `description`, `version`, between two `---` lines) is
  read without a YAML parser, and whose body is the instructions; text
  files under `references/`; and scripts under `scripts/`, which are
  listed and never run. A nested or multi-line header value, a missing
  name or closing line, a nul byte, a file linked from outside the
  folder, more than 50 files in either subfolder or more than 200,000
  bytes in all is an error of class `hr_bad_skill`; an unknown header
  key warns (`hr_skill_unknown_key`). Its `hash` covers the header, the
  instructions, the references and every byte of the scripts. The
  package never looks for skills and never lets a model choose one, and
  a skill’s text goes into the prompt as it is, so it can carry prompt
  injection.
- `hr_step(skill = )` takes a skill. Inside
  [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
  the step’s `ctx$call()` and `ctx$call_json()` send the instructions
  and references as a system message before the step’s messages, and
  `ctx$skill` holds the skill. The hash is a fixed setting of the step
  and part of its fingerprint, so a chain with a skill has its own
  configuration and records the setting `"<step>.skill"` (a
  `param.<step>.skill` column in a benchmark). The skill’s version, when
  it has one, is the step’s version.
  [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  and
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  refuse a skill with class `hr_bad_skill`, since their requests are not
  sent through `ctx$call()`.

### Registering modules and the module contract

Nothing here changes a default or adds a setting, and no request or
cache key changes: each `gr_register_*()` function keeps its arguments
and checks, and the built-in cleaners and extractors keep their
registration stamps, so ingest cache keys do not change. Each `gr_*()`
listing keeps its columns and adds `version` and `contract` at the end,
so code that picks a column by name, or by its position counted from the
first column, reads what it read before. The module contract is version
0.2, and CONTRACT.md lists its fields. The “Registering any kind with
hr_register()” section of
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
shows the new functions.

- `hr_register(kind, name, fn, ..., description = "", calls = NULL, version = NULL)`
  registers a module of any kind through that kind’s own function, so it
  runs the same checks: `hr_register("reader", ...)` refuses what
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  refuses. The kinds are `"extractor"`, `"cleaner"`, `"segmenter"`,
  `"reader"`, `"embedder"`, `"protocol"` and `"step"`; any other is an
  error of class `hr_unknown_kind`, and `calls` for a kind that declares
  no calls is an error of class `gr_bad_setting`. A module you register
  with
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  records the `version` you give and contract 0.2 in its entry. An entry
  registered with a `gr_register_*()` function has neither field, and
  each listing shows `NA` for it.
- `hr_register("protocol", name, fn = protocol)` registers a protocol
  from
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  through
  [`gr_register_protocol()`](https://elkronos.github.io/harnessr/reference/gr_register_protocol.md).
  `hr_register("step", name, fn)` registers a step from
  [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
  or builds one from a function of `(input, ctx)` and the arguments you
  pass. It refuses call stems that are blank or contain whitespace, with
  class `gr_bad_setting`, and keeps each stem once, as the reader and
  segmenter kinds do. The package registers no step at load. Parallel
  workers receive the steps you registered, so `hr_modules("step")` on a
  worker lists them.
- `hr_modules(kind = NULL)` lists the modules of every kind in one
  table: `kind`, `name`, `description` and `calls`, a list column of the
  call stems each module declares, then `version` and `contract`. With
  `kind`, it adds that kind’s own columns, such as a reader’s
  `signature` or an extractor’s `extensions`.
- [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
  [`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md),
  [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
  [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
  [`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md)
  and
  [`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
  end with the columns `version` and `contract`. The built-in segmenters
  register through
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
  so they show contract 0.2.
- `hr_register("segmenter", ...)` also takes `effort_label`, a function
  of the segment spec that returns the label the segmenter’s requests
  carry. The built-in segmenters register this way, so a run’s `effort`
  map reaches each one as the effort for its own label, as before. A
  function you register under a built-in’s name with
  [`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
  still gets the whole map.
- Reads that look up a module by name, such as running a reader,
  choosing a segmenter’s effort or picking an embedder, go through the
  kind’s accessor, and
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  looks embedders up the same way. The core calls no document layer
  function.
- When an embeddings request fails,
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  falls back on the embedder registered as `"lexical"`, so if you
  replace `"lexical"` with
  [`gr_register_embedder()`](https://elkronos.github.io/harnessr/reference/gr_register_embedder.md)
  your function also serves as the fallback. If your function fails
  there,
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
  warns with its error and uses the built-in hashed lexical vectors.
- Signal calibrations have a contract version of their own, 0.1, apart
  from the module contract, so a calibration record stays valid under
  [`hr_calibration_valid()`](https://elkronos.github.io/harnessr/reference/hr_calibration_valid.md)
  when the module contract moves.

### Conformance checks

Nothing here changes a default or adds a setting.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
without `mode` keeps the fields and replies it had, and no request or
cache key changes. “Checking a module against the contract” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
shows a mode in use.

- [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  gains `mode`, which breaks each chat reply the way a provider can:
  `"bad_json"` sends a JSON object cut off part way, `"refuse"` sends an
  empty reply that
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  reports as failed, `"at_cap"` marks the handler’s reply as cut off at
  the output cap and bills the cap (a failed result from the handler
  comes back as it is), and a vector of HTTP status codes such as
  `c(429, 500, 200)` gives call `i` the `i`-th status, marked retryable
  for the statuses the HTTP transport retries. Embeddings are left as
  they are. Pass such a client to
  [`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md)
  or
  [`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md)
  to check a module against replies that fail.

- The package’s own tests check every registered module that
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  lists, and every protocol, against the rules for its kind. An
  extractor is checked where its packages are installed and the tests
  have a sample file in its format. Extractors are checked for blocks
  with text and typed columns, cleaners for one string per block, some
  text left and the same result twice, embedders for finite unit-length
  rows under their own name, and protocols for a question, criteria, an
  outline and a save and read that gives the same protocol back. Every
  built-in reader and segmenter passes its rules under each mock mode,
  and every reader keeps to a call cap of 0, 1 and 3. These checks are
  internal.

- **New
  [`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md)
  and
  [`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md)**
  run one registered reader or segmenter on
  [`gr_example()`](https://elkronos.github.io/harnessr/reference/gr_example.md)
  through an offline mock client and report which rules of its contract
  it breaks. A reader is checked for finishing without an error,
  returning a `gr_answer` with the fields
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  documents and a single string as its answer, evidence and
  `chunks_used` that name only chunks of the input, call labels covered
  by the stems it declared in `calls`, and no more requests than its
  `cost` function’s worst case for that input. A segmenter is checked
  for finishing without an error, returning a `gr_chunks` with the
  documented columns, text in every chunk, unique chunk ids, no chunk
  over `max_tokens` that
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  had to split, and call labels covered by its declared stems. Every
  built-in reader and segmenter passes them.

- **New
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)**
  is the core helper both use: it runs a closure that calls a module in
  a temporary working directory, catches its error and warnings, asks a
  named list of rule functions about what came back, and returns an
  `hr_conformance` data frame with a `rule`, `ok` and `detail` for each.
  `ok` is `NA` for a rule that could not be checked.
  [`print()`](https://rdrr.io/r/base/print.html) lists the broken rules
  first, says “passes all N rules” when every rule passes, and says
  “passes all N rules checked; M not checked” when some rules could not
  be checked.

- The checks are reports only.
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  and
  [`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
  still check only that `fn` is a function, and register a module that
  breaks a rule as before.

### Changes and fixes

- **BM25 scoring is faster on many chunks.** Document frequency is
  counted once per query term instead of once per term for every chunk,
  so the `rerank` prefilter and the offline `retrieve` path no longer
  slow down with the square of the number of chunks. Scores are
  unchanged.

- [`print()`](https://rdrr.io/r/base/print.html) of a `gr_calibration`
  no longer shows “NA” for the frame size. A reference given as a plain
  data frame does not record how large its frame was, and the example in
  [`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  printed `sampled from: all (NA of 8 screened)`. For `of = "all"` the
  frame is every screened record, so
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  now fills `$frame$frame_n` with the screened count and the line reads
  `all (8 of 8 screened)`. For any other frame with no recorded size it
  reads `excluded (8 screened; frame size not recorded)`. Estimates,
  intervals and the exclusions projection do not change.

- [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  counts `$frame$screened_n` from the records the screener decided when
  the reference does not record it, the count
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  writes. It used every row of the screening table, so a plain data
  frame from a run with undecided rows printed `all (58 of 60 screened)`
  where the same rows from
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  printed `all (58 of 58 screened)`.

- A worker in a parallel batch sets `OPENAI_API_KEY` for each item and
  puts back the value it had when the item ends. A key passed as `key`
  or through the `harnessr.api_key` option no longer stays in the worker
  process after its item. A worker started from a session with
  `OPENAI_API_KEY` set has that key from the start and keeps it. A
  backend handler or
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  that reads the key from the environment still gets it. A batch through
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  sets no key. Requests and cache keys do not change.

- A `gr_claims`, `gr_synthesis` or `gr_calibration` you saved with an
  earlier version gets the fields added since filled with their defaults
  when
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  or
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  reads it, or [`print()`](https://rdrr.io/r/base/print.html) reads a
  `gr_claims` or `gr_synthesis`. Each one gives the output it gave for
  that object before.
  [`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
  returns the filled object, and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  stores the filled claims table in `$claims`. A hand-built object such
  as `structure(list(table = tab), class = "gr_screening")` passes
  through unchanged. Requests and cache keys do not change.

- A download refused for size no longer breaks the downloads after it.
  httr shares one curl handle per host, and a stream stopped at the size
  limit could leave that handle attached to its connection, so every
  later download from the same host in the session failed with “Handle
  is already in use elsewhere”. Each request now gets its own handle.

- Every block of a document says which table it is a row of, if any:
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  adds `table_id` and `table_rows` to `$blocks` (each unbroken run of
  `"table"` blocks is one table; `table_rows` is `"3"` for a row from
  Word or HTML, `"1-12"` for a Markdown table read as one block), and
  `paragraph` chunks of a document with a table carry `table_id` and
  `table_rows` for the rows they hold. This is provenance only: no text
  and no request changes, and a document with no table gets no new chunk
  columns.

- An embedded image in a Word file whose OCR fails now raises a
  `gr_ocr_failed` warning naming the image, as a PDF page does; before,
  its text was lost with nothing said.

- `semantic` run on lexical vectors now reports its method as
  `"semantic->lexical"`, as it reports `"semantic->paragraph"` when it
  falls back. This is a label fix: the chunks and the requests are
  unchanged.

### Documentation

- New guide,
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  (“The core: calls, clients and results”), in a new Core group on the
  site and in the README. It covers calls made with no document:
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with each kind of client, every field of a result, the trace and how
  to read it, structured replies, a check that runs a program on a
  reply, signals, and the classes of the core’s errors and warnings. Its
  settings walkthroughs cover `model`, `api`, `api_base`, `api_headers`,
  `embedding_model`, `max_retries`, `retry_pause_base`,
  `request_timeout`, `temperature` and `actor`, and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  links those options to them.
- New guide,
  [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
  (“Models, prices and tokens”), in the Core group. It covers what the
  registry knows about a model and how sure it is
  ([`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
  [`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md)),
  adding a model and setting prices
  ([`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)),
  cost estimates
  ([`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)),
  models with no price and old prices, and token counting
  ([`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md),
  [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md),
  [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)).
  Its settings walkthroughs cover `unknown_model_action`,
  `allow_unpriced`, `price_max_age_days` and `tokenizer`, and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  links those options to them.
- New guide,
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  (“Context: budgets, fitting and cutting”), in the Core group. It
  covers how much room a prompt has
  ([`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  and its guarantees), fitting named pieces into it
  ([`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)),
  cutting one piece with each keep rule
  ([`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
  [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)),
  and the cuts the trace records, with one overflowing report under five
  policies. It says that harnessr does not summarise a conversation, and
  shows a summary built as a step. Its settings walkthroughs cover
  `safety_margin`, `output_reserve_share` and `min_output_tokens`, and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  links those options to them.
- [`?hr_budget`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  gives the default reply reserve as `output_reserve_share` of the
  usable window rather than a fixed quarter, and says that a reserve
  leaving no input room, an explicit one included, drops to
  `min_output_tokens` before the error.
  [`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  says that `output_reserve_share` does not change how much of a
  document a reader fits, since the readers give `max_answer_tokens` as
  the reserve.
- New guide,
  [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
  (“Effort: how hard the model reasons”), in the Core group. It covers
  which models take a reasoning effort and what a model that does not
  reason is sent, the levels, the request field and a client’s
  `extra_body` default, an effort per call label, what reasoning costs,
  what effort does to the response cache, a replay and the trace, effort
  raised for the next stage
  ([`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md),
  [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)),
  and
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  on a benchmark of fixed and raised efforts. Its settings walkthrough
  covers `reasoning_floor`, and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  links that option to it.
- The site and the README group the guides in two parts after Get
  started. Core holds `core`, `models`, `context`, `effort`, `runs`,
  `compose`, `evaluate`, `compare` and `settings`; Documents holds
  `ingest`, `segment`, `readers`, `review` and `extending`. The
  reference index lists the core functions first, by topic in the order
  of the core guides, then the document layer.
- The README and
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  introduce harnessr as a harness for model calls with a document layer
  built on it. The get started guide shows a call, its trace, prices and
  limits, context and effort before the first question about a document.
- The README is a short front page, and each topic has a guide of its
  own. Beside the guides described here,
  [`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
  (“Cutting documents into chunks”),
  [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
  (“Many documents and literature reviews”),
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
  (“Limits, caching and replay”),
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  (“Composing steps into chains”),
  [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
  (“Extending harnessr”) and
  [`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
  (“Upgrading from older versions”) are new.
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  replaces `vignette("readgpt")` as Get started, and `vignette("tour")`
  is gone: each of its topics is in one of the guides.
- Each document guide (`ingest`, `segment`, `readers`, `review`,
  `extending`) opens by naming the core pieces it builds on, and links
  to the core section where it mentions a budget, the trace, a refusal,
  the cache, effort or a price.
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  and
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  open as core guides.
  [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
  lists the core settings before the document settings.
- [`?gr_result`](https://elkronos.github.io/harnessr/reference/gr_result.md)
  lists every field a result carries, including `cached`,
  `served_model`, `response_id`, `fingerprint`, `attempts` and, for a
  request the limits did not send, `refused` and `refusal`.
- [`?hr_cache`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  no longer says that every structured reply that does not parse is kept
  out of the cache. That holds for the package’s own structured calls;
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  does not parse a reply, so it caches one like any other.
- New guide,
  [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
  (“Comparing methods and settings”), works through five comparisons
  offline, each ending in an
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md):
  three readers on 32 test questions in 8 reports, a grid of three
  segmenters at two chunk sizes, `top_k` swept over 1, 2 and 4, two
  values of `screen_tokens`, and a pairwise judge validated against 180
  labelled pairs. Settings are tuned on the dev split and one chosen
  contrast is run on test, with 10 runs where the report’s notes ask for
  them and simultaneous intervals where three arms are compared. A last
  section shows the same steps on your own documents, writing results to
  a directory you name.
- **A settings reference.**
  [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
  prints every setting of every stage from
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  when it is built, each important one linked to its walkthrough, and
  the extractors, cleaners and presets, segmenters, readers, embedders
  and recipes from their registries.
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  gains a “What you can change” section: one row per stage with its
  count of settings, the most used, and links to the walkthroughs; Get
  started also gives the basic settings of each stage with when to
  change each.
- **Settings walkthroughs.** Nine guides end with a “Choosing the
  settings” section, one walkthrough per important setting or group:
  what it controls and trades off, the signs in your results that point
  to changing it, where its default came from (measured, cited or
  untested), and how to test it with
  [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md).
  Besides the core guides above,
  [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
  covers cleaning presets with `references_after`, and OCR;
  [`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
  the segmenter, chunk size, overlap, packing, semantic boundaries,
  tables, and `contextual` and `proposition`;
  [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
  the reader, `top_k`, `mmr`, word matching, placement, `verify` with
  `cite`, outcomes, premise checks, `effort`, merges, `context_policy`
  with `refine_state`, and the preview and rerank safeguards;
  [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
  screening calibration and replies, extraction and synthesis;
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
  the global limits and the governor. The offline examples run on the
  stand-in models and report what each value sent: on the example
  report, `"scan"` cleaning sent the same requests as `"standard"`, a
  merge cap of 6 the same as a cap of 1, `mmr = 0.7` the same as plain
  top-k, and `verify` the same as no check.
- New guide,
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  (“Measuring and comparing configurations”), covers reference sets and
  label sheets, benchmarks and their reports, non-inferiority, judges,
  baselines, drift and signals;
  [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
  gains recall against a target, the stopping test, several reviewers
  and agreement on extracted fields.

## Version 0.6.0 (readgpt)

### New

- **Reasoning effort, set stage by stage.** The default models reason
  before they answer, and that reasoning is billed as output and counted
  inside the reply’s cap. Nothing in a read, a corpus run or a write-up
  said how much of it to do, so every call went out at the provider’s
  default: the hundreds of per-chunk extraction calls of a corpus
  reasoned as long as the one call that drew its claims. The only lever
  was a client’s `extra_body`, which set one effort for every request
  and was invisible to recipes, store keys, comparisons and traces.

  `effort` sets it. One string applies to every call. A character vector
  named by call label sets it per stage, such as
  `c(extract = "low", "synthesise.section" = "high")`: a name covers a
  label equal to it or starting with it and a dot, the longest matching
  name wins, and an unnamed or `"default"` element covers the rest. It
  is a
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  setting, so it reaches
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and the segmenters that call a model.
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  take it as a new argument at the end, and `gr_call()` takes it after
  `...`. The help for
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  lists every label and suggests a profile: low for the many mechanical
  stages, high for the few that judge.

  It is sent as `reasoning = {effort}` on the Responses API and as
  `reasoning_effort` on Chat Completions (replacing an effort a client’s
  own `reasoning` object carries), and only to a model the registry
  lists as a reasoning model, since others refuse the field. A mock or
  backend handler sees it as `params$effort`. An ellmer chat cannot take
  it per call, so it is not sent there, and a warning says so once
  (`gr_effort_unsupported`); its trace steps keep the effort asked for
  as `params$unsent_effort`, so the trace and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  do not count it as sent. Unset, nothing changes: no body field, no
  handler parameter, no key part, so every cache, recording and corpus
  store made before still answers. Set, it is part of the response-cache
  key, the corpus store key, what
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  counts as a different recipe (recipes whose segmenter is sent the same
  effort still share their chunks), and the key a replay matches on; a
  replay under another effort misses and says it was recorded at a
  different one, and one under the same effort matches even in a session
  that has not registered the recording’s model as a reasoning model.
  Each request’s effort is on its trace step and in an `effort` column
  of `as.data.frame(trace)`, and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  shows it beside what each stage cost.

- **A question the document contradicts gets a correction, not an
  answer.** Asked “Why did revenue fall in 2023?” of a report in which
  revenue rose, a reader either answered on the question’s terms,
  offering a cause for a fall that did not happen, or replied
  `NOT_IN_DOCUMENT` because the report gives no reason for a fall.
  Either way the one thing the document does say about the question was
  lost, and the second reported silence where the document contradicted
  the question.

  `gr_read_spec(premise = TRUE)` adds a third outcome. The prompts that
  answer the question tell the model that when the excerpts state the
  contrary of an assumption in it, it is to say so in one sentence
  giving what they state instead. That sentence is `$answer` and
  `$premise`, and
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  is `FALSE` for it. Excerpts that are merely silent are still
  `NOT_IN_DOCUMENT`. `map_reduce` drops a chunk that lacked the answer,
  as before, but passes a chunk that contradicts the question to its
  merge as a finding, and the merge may report the premise false itself;
  `notes$premise_chunks` keeps which chunks said so whatever it decides.
  Every answering reader handles the outcome, `iterative` through its
  schema.
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  gain a `premise` column, and
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report
  say the model reported it, because the verdict is the model’s reading
  of the excerpts and nothing checks it against the document. It is off
  by default because it changes what is sent: a run without it sends
  exactly what it sent before, so caches, recorded replays and corpus
  stores still answer it. Screening and extraction ignore it.

- **The figures in a review are checked against the rows they cite.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  checked that every `[study N]` pointed at a row the section was given,
  and nothing checked what the sentence said that row found. “d = 0.61
  \[study 3\]” over a row reporting 0.41, or “1,240 participants” over a
  row of 1,204, was a clean, fully cited sentence. A revision pass could
  also change 0.41 to 0.61 after the fact with every guard passing it,
  because the markers, the hedges and the claims were all where they had
  been.

  Every number in every sentence is now looked for in what the writer
  was shown for that sentence: the rows it cites as the prompt showed
  them, the question and the brief, and with claims the claims resting
  on those rows. This runs on the draft and again on a kept revision
  that changed it. A figure found nowhere is listed in `$figures`,
  counted in `$sections$n_unbacked`, shown by
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report,
  and warned about (`gr_synth_unbacked_figures`). It does not mark a
  section partial, which is about citations. The check sends nothing, so
  it is always on.

  It is forgiving about form and strict about precision. `.61`, `1204`,
  `12 450`, `45.2 million` and `45%` are found as 0.61, 1,204, 12,450,
  45,200,000 and 0.45, and a field the writer was shown as `1e+05` backs
  “100,000”, but a figure is compared at the places it was written to,
  so “30%” is not a row’s 0.32 rounded. Totals of a numeric field over
  the cited rows, arithmetic shown in the sentence (“120 of 1,020
  (11.8%)”, or “HR 0.78, a 22% lower hazard”), differences in points
  between two figures of one finding, years, counts of studies (“10 of
  the 12 were randomised trials”) and qualified figures (“about 1,200”,
  “c. 1,200”) are allowed. Ids written bare in prose (“studies 12 to
  15”), significance thresholds (“p value below 0.05”, “at the 5%
  level”) and age decades (“in their 60s”) are not read as figures. A
  revision pass that writes a figure its draft did not have, in any
  form, is now discarded (`gr_revision_new_figure`), because the passes
  may not add anything.

- **`gr_outline(alternatives =)`: more than one way to organise the
  review, compared by counting and chosen by you.**
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  made one call and handed back one grouping of the claims into
  sections. The grouping is the review’s argument, and a single proposal
  gave nothing to weigh it against. Asking again could not help: the
  default model takes no temperature, and the response cache answers an
  identical request with the reply it stored, so the second outline was
  the first.

  With `alternatives = 3`, each further outline is a request of its own,
  shown the groupings kept so far and asked to group the claims by a
  different organising principle. The first request is unchanged, so a
  run without alternatives sends the same request, caches the same way
  and still replays. Each alternative is verified as the first is. How
  far apart two outlines are is counted, not asked: the share of pairs
  of claims grouped together in one and apart in the other. One that
  groups the claims exactly as an earlier one did is dropped, as is one
  whose call failed or was cut off or none of whose sections held a
  claim once verified, and a warning (`gr_outline_alternatives_short`)
  says why. The first proposal comes back as before, with
  `attr(, "comparison")` laying the outlines side by side: sections,
  claims and contested claims per section, and distance from the first.
  No model picks the winner.
  [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
  hands back the one you choose with its own claim assignment, and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  its print method, its trace and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  say which outline the review was written from, unless you have since
  moved claims between its sections, which makes it an outline of your
  own (renaming its headings does not).

- **A `cut` pass that cut nothing is no longer kept as a cut.** Every
  check `gr_synthesise(coherence = )` made on a revision asked whether
  it was safe: the same studies cited, as often, on the same sentences,
  claiming no more than the draft did. None asked whether the pass had
  done its job, so a `cut` handed back as long as it went out (polished
  instead, returned as it was, or longer) passed them all and was
  reported as a kept cut. The `cut` pass must now return strictly fewer
  words of prose than the text it was given, or it is discarded with a
  `gr_revision_uncut` warning and a reason such as “the cut pass did not
  shorten the review: 812 words before, 815 after”. Headings, list
  markers and citation markers are not counted, so deleting a heading,
  turning a numbered list into bullets or writing three markers as a
  range is not a cut. The count is in words rather than tokens because a
  token count follows whichever tokenizer the session has set and moves
  with markup a reader never sees. There is no minimum: a tight draft
  may have nothing to lose but a filler phrase.

  The `structure` and `register` passes are not held to a length. A
  sentence-by-sentence polish of padded prose removed half its words
  while keeping every claim and hedge, more than a reply that dropped a
  whole section removed, so no bound could tell their job from cutting.
  Instead `$coherence` gains integer `words_before` and `words_after`
  columns, shown in the audit report’s table of revision passes, so a
  pass that halved the review can be seen.

- **`.csv` and `.tsv` are readable.** An extractor claims them, so a
  folder of exported tables is read rather than skipped.

- **`headers`: reaching an endpoint that does not authenticate with a
  bearer token.** `base_url` was enough only for a gateway that speaks
  the OpenAI shape and takes `Authorization: Bearer`, because that
  header was hardcoded. Most gateways standing in front of a company’s
  OpenAI and Anthropic tokens are somewhere else: Azure OpenAI
  authenticates with `api-key`, API Management adds a subscription key,
  and many want a cost-centre or correlation id. There was no way to
  express any of it.

  `gr_client(headers = )` takes a named character vector, and
  `gr_options(api_headers = )` sets one for every client, the form that
  belongs in a project’s `.Rprofile`. Two rules make it predictable. A
  header you name replaces the automatic `Authorization` rather than
  joining it, matched without regard to case, because HTTP field names
  are case-insensitive and curl is not: given both spellings it sends
  two headers and leaves the gateway to pick. And naming any header
  makes the API key optional, because nothing here can tell which of a
  stranger’s headers is the credential. `NA` as a value suppresses a
  header instead of sending it, which is how an `OPENAI_API_KEY` left
  set for another client in the same session is kept off the company
  gateway.

  The embeddings endpoint takes the same headers as the chat endpoint.
  They were two copies of the same three lines, which is how one of them
  ends up a release behind the other.

  Three things are refused rather than repaired. A name that is not a
  legal HTTP field name is a typo, not a header. A value carrying a
  control character is request splitting: CR/LF ends the header and
  starts one the caller never wrote, and these values come from
  environment variables and config files, which is exactly where a stray
  line ending comes from. And an empty value is refused because curl
  drops the header entirely, so
  `c("api-key" = Sys.getenv("GATEWAY_KEY"))` with that variable unset
  would otherwise leave without the credential and come back a 401 that
  looks like a wrong key rather than a missing one.

  Headers are excluded from the cache key, for the same reason the API
  key is: a rotating token or a per-request correlation id would make
  every lookup a miss. A header that changes *which* model answers
  belongs in `base_url` or `model`, where the cache can see it.

  `gr_client()` also prints now. It had no print method, so a client
  echoed at the console printed as a plain list with `api_key` in it, in
  full. Header values would have joined it there. Names are shown;
  values never are.

- **The `claims` protocol: a schema coded so studies can be compared,
  not only read.** The first step of a claims-level synthesis, and the
  constraint it removes is the one everything downstream was capped by:
  a synthesis can only relate studies on dimensions the extraction table
  holds.

  `evidence_table` records the design “in the paper’s own words”, which
  is right for a table a person reads and wrong for one that gets
  crosstabbed: “RCT”, “randomised trial” and “randomized controlled
  trial” become three designs, so a gap analysis reports a design as
  absent while three of them sit in the table. So `claims` codes
  `design` and `finding` as enums and pairs each with the paper’s own
  wording (`design_note`, `effect`), which is the same bargain the
  evidence quotes already make for values: the coding can be checked
  rather than trusted. `effect` stays a string deliberately, because
  effect metrics are not commensurable across studies, and coercing “d =
  0.42 (0.11, 0.73)” to a number is the shape of fault that turned “120
  (60 per arm)” into 12060.

  Two fields the other templates lack, because they are what a synthesis
  argues from. `measure` is how the construct was measured, which is
  what surfaces the strongest thing a review can say: that a
  disagreement about effect size is a disagreement about measurement.
  `limitation` is the one the *authors* state, in their words, so it is
  quotable and therefore checkable, unlike a limitation a model infers.

  `finding` is coded relative to **your** question rather than to an
  intervention (`supports` / `contradicts` / `mixed` /
  `no clear finding` / `not applicable`), which is what lets a
  non-interventional literature have contradictions at all, and it is
  why an unedited template is now refused. A run could previously screen
  a whole corpus against “REPLACE: the population the review is about”
  and extract against “REPLACE THIS with your review question”, paying
  in full for a table framed by an instruction to supply the framing.
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  now refuse a protocol whose question or criteria still begin with
  `REPLACE`, before anything is spent. The check is anchored on the
  whole word: there are real trials called REPLACE, and a review of one
  is not a template.

- **[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  and
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md):
  a review written from an argument instead of from rows.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)’s
  unit was the section, and sections came from an `outline` fixed before
  the reading; each was then drafted independently from the whole study
  table. Three things followed that no downstream editing could repair.
  The structure was the author’s hypothesis rather than a finding, and
  the strongest sentence a review contains is often structural. Studies
  arrived as rows, so the model wrote row by row: “Smith

  2019. found X. Garcia (2022) found Y.” And nothing computed relations
        between studies, which is what synthesis *is*.

  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  turns the extraction table into statements about the literature, each
  naming the studies that support it, the studies that contradict it,
  and the field that distinguishes them. Every number is verified
  against the table, the check `cited_ids()` already makes on finished
  prose, moved one link earlier: an id that is not there is dropped and
  counted, a claim left with no supporting study is dropped entirely,
  and a `moderator` naming a column the table does not have is cleared,
  because an invented explanation for a real disagreement is the most
  convincing error this layer can make. `$dropped` records all of it, so
  a claims table that looks thin can be told from a literature that is.

  The study numbers are the ones
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  cites, because both derive them from one function, and passing claims
  drawn from a different table is refused rather than trusted. Nothing
  downstream could detect that on its own: the numbers would all be
  valid and all mean other studies.

  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  derives the sections from the claims and hands them back as an
  ordinary `outline` you can accept or replace, verifying that every
  claim lands in exactly one section. `gr_synthesise(claims = )` then
  gives each section its own claims and only the studies those claims
  rest on, ordered by breadth so a twelve-person pilot stops getting the
  same space as a two-thousand-person trial, and marks a section partial
  if it was handed a claim and did not write it up.
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  computes what the corpus does not contain (a declared category nobody
  studied, a dimension with no variation, an unreplicated claim, a
  disagreement nothing explains) in R, with no model call, so the gap
  list is a fact that can be checked by counting rather than an
  impression.

  The `claims` protocol from earlier in this release is the schema this
  wants as input, and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  gained a claims section so one document reads claim → studies → quotes
  → pages. Its new `claims` and `records` arguments come after all of
  0.5.0’s, so a positional call written against 0.5.0 binds as it did.

  Ordering studies for emphasis deliberately does **not** rank designs.
  That would assert a cohort study beats a qualitative one, which is a
  methodological claim this package has no standing to make, and adding
  per-item scores into a total is what Cochrane says plainly is
  discouraged. Design is a grouping variable: what distinguishes the
  sides of a disagreement, and what
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  crosstabs. A principled weighting waits on an appraisal instrument.

- **Three revision passes, and a guard the citation check cannot make.**
  A revision must not change the citations and must not arrive
  truncated. Both checks are necessary and neither is sufficient,
  because the most damaging thing an editing pass does leaves the
  citations exactly where they were. Editing for impact means deleting
  hedges, and the hedges are where the uncertainty lives: “three small
  trials suggest a modest benefit” comes back as “trials show a
  benefit”, same markers, same studies, a claim the evidence does not
  carry.

  So revision is three passes (`"structure"`, `"cut"`, `"register"`),
  each forbidden from doing the others’ job, each run on what survived
  the last, and each measured for escalation. A revision is discarded if
  it introduces a universal quantifier that was not there, uses a
  booster stem more often than the draft did, or carries fewer hedges
  than the draft’s rate implies.

  All three are matched on whole words, so “outcomes improved” is not
  the booster “prove”, and the hedge “unproven” is not a booster at all.
  Boosters are compared by count, not by which stems are present, so
  saying “demonstrates” three times where the draft said it once is
  introducing it.

  The hedge test scales with how much claim-bearing prose survived, so a
  shorter revision may carry fewer hedges, but never none if the draft
  had any. What it does not promise is that every legitimate cut passes:
  removing the most heavily hedged sentence lowers the rate and is
  refused, leaving the draft standing. Hedges and universals are
  measured on sentences carrying a citation; boosters on all the prose
  except headings, because uncited framing between the claims is where
  “the evidence demonstrates a clear benefit” actually gets written.
  `coherence = TRUE` runs all three; name them to run fewer. A draft too
  long to leave room for its own rewrite is skipped rather than sent.

- **`iterative` was cutting the wrong end of what it had gathered, and
  never fitted its final prompt at all.** Two faults in the one reader
  that accumulates context across rounds.

  It pasted everything gathered and called `gr_truncate_tokens()` on the
  result, which keeps the head, so the chunks from the *most recent*
  round were the ones dropped. In a reader whose whole premise is “that
  did not answer it, go and get more”, it discarded the material it had
  just decided it needed. And it cut mid-chunk, which breaks the audit
  chain: a chunk cut in half no longer contains the sentence an answer
  quotes from it, so `verified` comes back false for a reason that has
  nothing to do with the document. Now it keeps whole chunks, ranked by
  the score that justified taking each one, so everything reaching the
  prompt is intact and still checkable.

  Worse, `chunks_used` and the evidence table were built from everything
  *seen*, including chunks truncation had removed from the prompt. The
  answer claimed support from text no model had been shown. Only what
  reached the prompt is reported now, `notes$chunks_dropped` says how
  much did not, and a run that dropped anything is partial.

  And the final answer call was never budgeted. Every other reader sizes
  its prompt to the context window; this one rendered everything
  gathered, so several rounds of `top_k` chunks went out over the window
  and the provider rejected the call after the entire loop had been paid
  for. When no gathered chunk fits one prompt, the loop stops and the
  reader returns `NOT_IN_DOCUMENT` marked partial.

- **The question is repeated at both ends of a long prompt.**
  `answer_messages()` already asked last, which is the position that
  gets followed, but over several thousand tokens of excerpt an
  instruction that appears once at the bottom is a long way from the
  top. It now also appears before the body when the body is long enough
  to bury it, inside the existing message rather than as a new one so
  nothing indexing those positions shifts. The `iterative` step prompt
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)’s
  section prompt asked *first* and then handed over the bulk; both now
  ask again at the far end.

  `restate` is a \[gr_read_spec()\] setting (`"auto"`, `"always"`,
  `"never"`) rather than a rule, because whether repeating the question
  helps is a question about a particular corpus and model.
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  can take two recipes differing only in it and measure the difference,
  which is the honest way to settle it. The same goes for
  `context_order = "edges"`, which has been in the package since 0.4 on
  the strength of a published finding and has never been measured here.

- **Every prompt is now budgeted against the prompt that is actually
  sent.** The readers size their excerpts with
  `gr_budget(overhead = ...)`, and parts of the prompts were not in that
  arithmetic: `cite = TRUE` sends a longer system prompt than
  `cite = FALSE` and every cited read budgeted for the short one, and
  the `iterative` step prompt adds 88 tokens of instruction to the
  answer system prompt and budgeted for the answer prompt alone. The
  prompt then overran the window by exactly the amount nobody counted,
  and the provider refused the call after the run had been paid for.

  The system prompt is now built once and used for both the budget and
  the call wherever the two could drift, and `prompt_overhead()` counts
  the question twice unless restatement is off, because the question is
  restated at the far end of a long prompt (above). Reserving room that
  goes unused costs a little context; under-reserving cost the answer.

- **Six connections between the stages of a review.**

  *The run has its own ceiling.* `gr_options(max_calls =)` is per
  document by design (one enormous document must not starve the rest),
  and on its own that left the run unbounded: five documents under a
  30-call ceiling made 125 calls, and the only corpus ceiling,
  `max_total_usd`, is unenforceable against a model with no registered
  price and is checked only after a document has been paid for.
  `max_total_calls` is checked *before* each document, so the overshoot
  is bounded by one document’s own ceiling. With neither ceiling set,
  the run now says once what its worst case is instead of leaving you to
  multiply.

  *[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  stops when the ceiling says so.* One model call per section, and
  neither it nor the batched path checked `trace_can_call()`, so a run
  that had already spent its ceiling kept writing sections, one call
  each. A section the ceiling stops is marked partial and says why,
  rather than appearing as empty prose.

  *A folder and its file list behave the same.* `gr_read_many(dir)`
  skipped the files no extractor claims; `gr_read_many(list.files(dir))`
  handed each of them to an extractor and recorded a failed row. Every
  pipeline uses the second form (`gr_extract(screened$included)` is a
  character vector), so the stage that reads the most documents was
  getting the worse behaviour. Both forms now skip those files and warn,
  as described above. The filter applies only when every element is a
  file that exists, so raw text, a mixed vector and a
  [`list()`](https://rdrr.io/r/base/list.html) of sources are all
  untouched, and a `gr_records` still produces a failed row per
  unreadable file rather than dropping it. A record that was retrieved
  and could not be read is a fact a PRISMA count needs to keep. When the
  filter removes *everything*, the run aborts and says so.

  *The search travels with the corpus it produced.* `gr_screening` and
  `gr_extraction` carry the
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  they were run over, and
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  picks it up, so the report’s search section and flow diagram do not
  depend on handing the same object over a second time.
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  also takes the screening object itself, which is what carries the
  search across the hand-off: a character vector of paths cannot, so
  `gr_extract(screened)` keeps the search and the bibliographic fields
  while `gr_extract(screened$included)` keeps neither.

  *A review can be one trace.*
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  take a `trace =`, so the stages of one review add up to one figure.
  Each used to start its own, and nothing said what the review cost.

  The argument is a **parent**, not the stage’s own counter, and that
  distinction is the whole design: a `gr_trace` is both the ledger of
  what a run did and the counter `max_calls` is measured against, and
  those want opposite things. Each stage runs on its own trace (so
  `max_calls` limits each stage as it always has, and each stage’s
  `$trace` reports that stage alone) and folds into the parent at the
  end, exactly as each document inside
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  does.

  *How good the screening is reaches the report.*
  `gr_audit_report(calibration = )` writes what
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  measured (sensitivity, specificity, kappa and the list of eligible
  studies the screener threw away) as a section.

  Not done, and said plainly rather than left to look like an oversight:
  the corpus loop still reads documents one at a time. The reason given
  for that, that a trace does not survive being sent to a worker, was
  stale, since the parallel helper already builds a trace per worker and
  absorbs them in order. The real obstacle is that duplicate detection,
  the resume store and both run-level ceilings are order-dependent, and
  a parallel loop would have to serialise on each. Within a document,
  `gr_options(parallel = TRUE)` already applies.

- **[`print()`](https://rdrr.io/r/base/print.html) says why an answer is
  partial, and what it cost.** Printing an answer showed “(PARTIAL)”
  with no reason, and the evidence only as chunk numbers. It now names
  what went wrong (requests that failed, with the first error; chunks
  that did not fit; pages never read; a fallback), shows the cost beside
  the token counts, gives each piece of evidence with its page and
  section, and says “Not found in the document” in words. `print(trace)`
  shows the cost too. `ans$answer` still holds the `NOT_IN_DOCUMENT`
  sentinel for code to test.

- **Warnings stay with the result.** A warning printed at the console is
  gone once a script moves on, and in a run over a folder it cannot be
  tied to a document. The warnings raised while a document is ingested,
  cut and read are now kept in `doc$warnings` and `ans$warnings`, named
  by class. A document served from the ingestion cache still carries
  them,
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes them, and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)’s
  summary has a new last column, `warnings`, filled for failed documents
  too. They still print as before.

- **[`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md)
  says what this installation can read**, in two new columns: `needs`,
  the packages an extractor cannot run without, and `available`, whether
  they are installed.

- **PDFs are read in reading order.**
  [`pdftools::pdf_text()`](https://docs.ropensci.org/pdftools/reference/pdftools.html)
  returns a page as it looks, so a page in two columns came out with
  every line joining the two columns, the running head and foot landed
  in the text at each page break, and a PDF had no sections. The PDF
  extractor now reads two columns one after the other, drops short lines
  repeated at the top or bottom of many pages, and marks headings, taken
  from the PDF’s bookmarks or recognised as a line that is only a
  standard section name (“Introduction”, “2. Methods”). `structural`
  chunking, `preview` and evidence locations now have sections to work
  with. `gr_ingest_spec(layout = "raw")` keeps each page as it is laid
  out. The setting is stored only when it is not the default, so the
  cache and store keys of existing specs do not change.

- **[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  picks a recipe from the document’s length.** The default recipe is now
  `"auto"`. A document of at most 50,000 tokens that fills no more than
  half of the room one request leaves for it is read with `"fast"`,
  which sends the whole document at once; the limit is lower on a model
  with a small context window. A longer document is read with
  `"thorough"`, as every document was before. `"thorough"` sends each
  chunk in a request of its own, so a 60-page report took some 30
  requests where one would do. Both send every chunk, so the choice
  changes the number of requests and the cost, not how much of the
  document is read. The room is measured for the recipe’s model and for
  the client’s, and a model whose limits are a guess always gets
  `"thorough"`. `ans$recipe` names the recipe used,
  `ans$notes$auto_recipe` records that `"auto"` chose it, the trace
  records the token count and the limit, and a replay repeats the
  recorded choice. Pass `"thorough"` to keep the old behaviour.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  and the review functions refuse `"auto"` (class `gr_bad_recipe`): a
  corpus read with a different recipe per document has no one
  configuration to report. `"auto"` is reserved as a reader name for the
  same reason.

- **The spending limit is checked against what a run spends.**
  `max_cost_usd` was checked once, before the first request, against an
  estimate that priced every reply at its maximum length: a run was
  refused at an estimate of \$5.54 that cost \$0.11, and a run that did
  start was never checked again. Now each request is priced as it is
  recorded, and a run stops once what it has spent reaches the limit,
  returning a partial answer with `notes$cost_cap_reached`, which prints
  as “stopped at the \$5 spending limit”. The cost of a request is known
  only once it is made, so a run can pass the limit by one request. This
  applies wherever the call cap is checked: every reader, and the review
  stages that call a model, which now warn when a limit stopped them
  (`gr_claims_capped`).

  A run is refused before it starts only when it cannot finish under the
  limit: when its reader sends every chunk and sending them once already
  costs more, priced at the model that receives them, `skim_model` and
  `summary_model` included. Under a limit of 0, a run whose model has a
  price is refused and a model registered at no cost runs. A parallel
  read that sends batches is the exception: a batch cannot be stopped
  part way, so the read is still held to its worst case before it
  starts, priced at the dearest model it uses, and no batch is sent once
  the run has reached a limit.

  In
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  and so in
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  a document a limit stopped before it was read in full is `"failed"`,
  with the limit in `error` and the partial answer in `$answers`. It is
  not written to `store`, so a resumed run with a higher limit reads it
  again, and an extraction table does not report the fields in its
  unread part as absent.

  `trace$stop_reason` says which limit stopped a run, `"calls"` or
  `"cost"`, and `trace$spent_usd` holds what it has spent. A stop
  belongs to the read it happened in, so a later read on the same trace
  is not marked partial for it. Requests a limit stopped are no longer
  counted in `notes$failed_calls`: a run that spent its budget is not
  reported as having had its requests fail.

- **Word files keep their tables, notes and headings.** The Word
  extractor read every paragraph element in the document, so each table
  cell became a paragraph of its own and footnotes and endnotes were
  never read. It never found a heading either: the style was read
  without its namespace, which always gave nothing, so no Word file had
  sections, and the style ID it meant to match is one Word translates
  (“berschrift1” in a German document). A table row is now one block of
  kind `"table"`, its cells joined by ” \| “, including rows a content
  control wraps; a table inside a cell is read as rows of its own. A
  footnote or endnote is a block of kind `"footnote"` placed after the
  paragraph that cites it and numbered as the text cites them. Headings
  are found by style name, which Word does not translate, or by outline
  level, so a custom heading style based on a built-in one counts too;
  `structural` chunking and `preview` now have sections to work with.
  Text in a text box is read once, where it could appear four times,
  twice glued to the paragraph beside it; text a tracked change moved is
  read once rather than twice; and a non-breaking hyphen or a symbol
  inserted from the Symbol font is kept, so”10-15%” and “p ≤ 0.05” no
  longer lose their hyphen and sign.

- **A web address is a document.**
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
  and so
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  now download an address starting `http://` or `https://` and read it
  with the extractor for what came back: a specific type the server
  declares, else the extension in the address, else the file’s first
  bytes, which settle a PDF, a Word file or an HTML page however they
  were labelled. A download no extractor reads is refused
  (`gr_unsupported_format`) rather than read as text, and a failed
  download is an error of class `gr_url_error`. The document’s `source`
  is the address and a corpus row is labelled with it. An address ending
  in `.pdf` used to be reported as a missing file, and any other address
  was read as a one-line document about itself.

- **Long reads show how far they have got.** In an interactive session
  with `verbose` on, a reader that sends a request per chunk keeps one
  line up to date with how many chunks it has read and what the run has
  spent, and removes the line when it finishes. `refine` does the same.
  A model with no registered price makes the line say the cost is
  unknown rather than show a figure that is too low.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  gives what the run has spent before each document. Scripts and knitted
  documents print nothing new.

- **One row per request.**
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on a
  trace returns a row for each request: the document and recipe it
  belonged to, its stage, model, whether it succeeded and whether it
  came from a cache, tokens in and out, what it cost, how long it took,
  any error, and the prompt and reply. The trace now records each
  request’s time as `seconds`, and the `usd` column adds up to the total
  in `gr_trace_cost()`.

- **The passages behind an answer, on one page.**
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  takes a `gr_answer` from
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  or a `gr_corpus` from
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  as `answer`. The page gives the question, the answer or that it was
  not found, whether it is partial and why, the cost, and the passages
  in document order with page, section and chunk. A quotation is
  highlighted where it stands in its chunk and flagged when it is not
  there; in a chunk sent whole, the answer’s numbers are highlighted; an
  answer written for one chunk is labelled as the model’s words. A long
  passage is cut to the text around what is highlighted. A corpus gets
  one row per document, then each answer. A new argument, `open`, shows
  any report once it is written, in the RStudio viewer or a browser; it
  is on by default in an interactive session.

- **A website.** The README, the guides, the reference for every
  function (grouped by task, with the first version’s entry points under
  “Superseded”) and this changelog are built into
  `elkronos.github.io/readgpt` by a new workflow on every push to main.
  Pull requests build the site without publishing it, so a guide that
  fails to knit is caught before it is merged.

- **Guides that start from the beginning.** `vignette("readgpt")` is now
  a getting-started guide that assumes no experience with language
  models: tokens, context windows and chunks explained, installing,
  connecting to a provider, and a first question checked from start to
  finish.
  [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
  covers every file format, OCR, each cleaner and preset, and surveying
  a folder with
  [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md);
  [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
  explains every reading strategy, compares them on one document, and
  gives a way to choose. The previous vignette continues as
  `vignette("tour")`, and all of them run offline.

- **The README describes what the package now does.** The revision
  passes and the claim-strength guard, the claims layer, `restate`, and
  a short section on the registries you can query without spending
  anything (`gr_models()`,
  [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
  [`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)
  and the rest; fourteen exported functions appeared in neither the
  README nor the vignette) are documented there for the first time, and
  the detail on ingestion and reading strategies has moved into the
  guides.

- **Plain punctuation in the help pages and messages.** The help pages,
  and the errors, warnings and printed summaries, no longer use a double
  hyphen as a dash. The prompts sent to models are unchanged, so
  recorded runs still replay.

### Fixed

- **A reply is only ever parsed, never fetched or opened.** When a
  model’s reply was a web address or a file path instead of JSON,
  [`jsonlite::fromJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html)
  treated it as a location: it downloaded the address or read the file,
  and the package used what came back as the model’s answer. A document
  could steer a model into this, which leaked the question in the
  request, let a server decide a screening, or hung the run on a special
  file. Replies now go through
  [`jsonlite::parse_json()`](https://rdrr.io/pkg/jsonlite/man/read_json.html),
  and one that is not JSON counts as a reply that could not be read. The
  same applies when
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  rebuilds a table from a stored answer.

- **Spending limits hold in parallel, in segmentation, and across a
  comparison.**

  - A parallel batch now goes to workers only when the run has room for
    all of it under `max_calls` and, where the most one request can cost
    is known, under `max_cost_usd`; otherwise it runs one request at a
    time, each checked. Each worker used to count from zero, so a
    parallel `proposition` or `contextual` segmentation sent its whole
    batch whatever the limits were (40 calls under a limit of 20), and
    later levels of a parallel read went past the cap. Every reader’s
    batches (map, summary, scoring, skim, merge, extraction) now carry
    that per-request price. A batch that passes a limit anyway sets
    `budget_stop`.
  - The worst case a parallel read is held to counts every level:
    `hierarchical` up to `max_levels`, and the merge trees of
    `map_reduce` and `skim`. A parallel read whose worst case passes
    `max_calls` is refused before it starts, as one passing
    `max_cost_usd` already was. A model without a price no longer
    switches the check off for the models that have one.
  - [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
    makes its own trace when none is passed, so an LLM segmenter’s calls
    are limited and recorded, and returns it as `$trace`. The Shiny
    chunking preview applies the cost field to segmenters that call a
    model, says so, and no longer calls itself free.
  - [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
    holds the whole comparison to `max_cost_usd`. Each recipe started
    from zero, so four recipes could spend four times the limit.
  - Requests to an embeddings endpoint count toward `max_calls`,
    `max_cost_usd` and
    [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)‘s
    `max_total_calls`, are priced in the trace and `gr_trace_cost()`,
    and are included in the pre-flight estimate. They used to be sent
    outside every limit, even `max_calls = 0`. Their tokens are counted
    apart, in `embed_tokens` (and `embed_calls` in
    `gr_trace_summary()`), so `tokens_in` and `tokens_out` stay the
    model calls’ own. `text-embedding-ada-002` is now in the model
    registry with its price. An embedding model with no price leaves
    `gr_read_many(max_total_usd =)` checked against the priced spend,
    with a `gr_corpus_cost_floor` warning naming the model, instead of
    switching the ceiling off.
  - An ellmer chat is priced as the model it answers with, and a chat
    whose model has no price raises `gr_cost_uncheckable`. The recipe’s
    model was priced instead, so the chat’s calls were never counted.

- **A client’s model is the model a read uses.** Every reader ignored
  `gr_client(model = "gpt-4o-mini")`, `gr_backend_client(model = )` and
  an ellmer chat’s model, and sent, sized and billed each request as
  `gr_options("model")`.
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  now leaves `model` unset unless you name one, and
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  and
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
  take it from the client. A model named in the spec, the recipe or
  `model =` still wins.

- **Calls the mock accepted and real providers refused now go through.**

  - With `api = "chat"`, reasoning models, the default model included,
    are sent `max_completion_tokens`; OpenAI rejected `max_tokens` for
    them on every call. A limit field you set in `extra_body` is used
    instead of the automatic one.
  - The claims and outline schemas list every property as required, as
    OpenAI’s strict structured outputs demand. Every
    [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
    call on the default client was refused with HTTP 400, and
    [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
    always fell back to one section.
  - With `gr_ellmer_client()`, schemas with optional fields and nested
    lists now translate. Screening, extraction and claims went out
    without their structure, so every document was screened “unclear”
    and extraction filled nothing. Structured replies keep every digit
    and their array nesting, and an optional enum sent to an
    OpenAI-family chat can still be null.

- **A reply cut off at the output cap is reported as cut off,
  everywhere.** Providers say this in different ways (`length`,
  `max_tokens`, `incomplete`, `MAX_TOKENS`, …), and only `length` was
  recognised, so on the default Responses API a truncated answer,
  section or revision passed as whole, and a cut-off coherence revision
  replaced the draft. `finish_reason` is now `"length"` whatever the
  provider’s spelling, ellmer chats report their stop reason (a
  structured reply ellmer rejects as truncated comes back failed with
  `finish_reason = "length"`), and a truncated reply is not saved in the
  response cache. Every reader, including its intermediate map, summary,
  extraction and merge steps, marks the answer partial, counts
  `notes$truncated_calls` and prints the reason. A write-up section is
  marked partial and counted in `$sections$n_truncated`;
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
  results carry `$partial` and `$lost`, and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  warns (`gr_claims_partial`) when written from them;
  [`print()`](https://rdrr.io/r/base/print.html),
  [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  and the audit report count the studies lost. ellmer chats also receive
  the per-call output cap (ellmer 0.5.0 or later; older versions warn
  once).

- **A failed request is never recorded as a finding.**

  - A screening request that failed is status `"failed"` with no
    decision and the error in `error`. It used to be the decision
    “unclear” with status “ok”, so
    [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
    counted an outage as the model deferring to a person and
    [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
    counted it as screener behaviour.
  - An extraction whose requests partly failed has status
    `"incomplete"`: its values are real, an empty cell is unknown, and
    `error` says how many requests failed. All failed is `"failed"`.
    Fields lost to a failed request used to read “not reported” with
    status “ok”.
    [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
    and the audit report give these documents their own “read in part”
    row. Both kinds of row keep their `document_id`.
  - With a `store`, a document whose requests failed is kept out of the
    store and read again next run. It used to be saved and “restored” on
    every later run, long after the provider had recovered. A failure
    the pipeline recovered from without losing input does not count: an
    embeddings request replaced by the lexical fallback, or a failed
    conflict adjudication that kept the first value, leaves the document
    “ok” (partial where the fallback degrades it) and stored, as before.

- **Quotations and citations are checked more strictly.**

  - Quotes match whole words and whole numbers: “5%” no longer verifies
    as a quotation of “25%”, nor “82” of “482”, nor “200” of “1 200”
    grouped with a thin or no-break space. Chinese, Japanese and Thai
    put no spaces between words, so a quoted clause may start and end
    anywhere in them. An em dash, a superscript reference glued to a
    word, a footnote number after a year, a decimal without its leading
    zero (“.45”), combining accents, full-width digits, guillemets and
    corner brackets do not make a faithful quote fail. A number or word
    that continues a range or compound broken at a line end (“aged 18-”
    then “65 years”) is not a quotation of “65 years”.
  - An extracted value is verified only when its quote states it, in
    digits or in words and in the notations papers use (“Twenty-four”,
    “two and a half”, “1 204”, “0,45”, “0·84”, “3.2 x 10^-5”, “1.2
    million”, “\$1.2 bn”), with the number words of Spanish, Portuguese,
    French, Italian, German and Dutch read too; a count word verifies a
    value only where it counts something. A quote in a script whose
    number words are not read, and that states no readable number, is
    only checked for being in the chunk.
    [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
    agrees with the extract reader, and a placeholder such as “N/A” is
    never taken over a real value.
  - Quotes are checked against a chunk’s new `source_text` column when a
    segmenter recorded one, so text a model wrote (a `contextual`
    header, a `proposition` rewrite) no longer verifies as the
    document’s.
  - A quotation made of several passages (paragraphs, a list, separate
    quote marks, or passages joined by “…”) is checked passage by
    passage, in
    [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
    too; faithful extractions like these used to fail. A line break
    inside a sentence is a line wrap, even before a capital; passages
    the quotation separates may not leave words out of one source
    sentence; the parts either side of an elision must come in order;
    and an elision may not drop a negation, in the major European
    languages, Russian, Greek, Turkish, Arabic, Hebrew, Hindi and
    Bengali, or in Chinese, Japanese, Korean and Thai by the characters
    and endings that negate. An elision within a sentence in a script
    none of these cover is refused. Markdown bold is not text, in the
    quotation or the document.
  - Citation checks read lists and ranges as models write them
    (`[studies 1, 2, and 7]`, `[studies 1-7]`), so a made-up id in those
    forms no longer passes. A citation bracket that cannot be read makes
    an answer or section partial (`notes$cited_unparsed`,
    `$sections$n_unparsed`).
  - With `claims =`, and in a section drafted in batches, a citation to
    a study the call that wrote it was never shown makes the section
    partial. It is counted in `$sections$n_unsupplied`, flagged in the
    audit report, left as a `[study N]` marker (in revised text too) and
    kept out of the reference list, while an honest citation of the same
    study elsewhere is still rendered. Where a revision makes the two
    impossible to tell apart, the honest one is left too, listed in
    `$unrendered` and warned about (`gr_synth_unrendered`).
  - When several chunks give the same extracted value, the best quote
    any of them gave is used, so `require_quote = TRUE` no longer
    deletes a supported value.

- **Cleaning and extraction keep the text.**

  - The default hyphenation cleaner no longer joins a number range
    broken at a line end (“aged 18-” then “65”) into one number
    (“1865”); it rejoins only letters, including in text set in capitals
    and at Windows line ends.
  - Document-wide cleaners (the `scan` and `academic` presets) remove
    only the lines they target, not every block they touch. A cleaner of
    your own that removes lines and cuts the text short, even inside a
    line, keeps the rest of each block.
  - Running-foot removal no longer deletes the edge rows of a table that
    runs across pages, nor a source or note line set under two tables or
    charts of a short paper, and still removes page numbers and
    section-page feet (“Page 2-3”).
  - HTML is read in full: text directly in `<div>` or `<span>`, table
    headers, `<h5>`/`<h6>`, one block per row of a data table (even when
    its cells hold headings or paragraphs), and no doubled nested
    blocks. A table used to lay out a page (the page in one cell, or a
    banner row, a navigation-and-content row and a footer row) is read
    as the page, headings and paragraphs included; a grid layout with no
    heading cell is still read row by row.
  - Two-column PDFs: most full-width tables are read row by row, rows
    set one space apart are split, columns are found when their rows do
    not line up, and more running heads are removed, while reference
    lists, most code listings and two tables set side by side are no
    longer glued across the gutter, and full-width abstracts, author
    blocks and headings keep their place. A full-width table of two
    plain text columns, two blocks of code with no figures set on the
    same rows of both columns, and pages where pdftotext moves the right
    column within the page, are still read imperfectly.
  - OCR works with `parallel = TRUE`, and a page whose OCR fails keeps
    its text layer.
  - `structural` groups blocks by unbroken runs of a section, so two
    sections with the same heading are no longer merged out of order,
    and a heading it finds keeps its leading number (“2023 Results”).

- **Caches and stores return the right answer, and only their own
  files.**

  - `gr_cache_clear()` removes only cache entries. It deleted every
    `.rds` file under the cache directory, including a store and your
    own files.
  - Cache and store entries are used only when they hold plain data, and
    are rebuilt from it; an entry planted in a shared directory could
    run code when read.
  - Re-registering a fixed cleaner or extractor takes effect at once,
    even when the fix is in a helper it calls; every function hashed the
    same, so the document cache kept the old output.
  - The ellmer cache identity covers temperature, output limit, other
    settings and the system prompt; the store key covers `extra_body`,
    the embedding model and the embedder.
  - Replay works for ellmer runs, and a replay under `parallel = TRUE`
    hands out its recording in order and reports its misses.
  - [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
    extraction answer text and values extracted through
    `gr_ellmer_client()` keep full numeric precision; a p-value of
    0.00003 was written as 0.
  - A replay asks for the model the recorded read asked for, so a run
    that used `skim_model` or `summary_model` replays, including one
    recorded by 0.5.0.

- **Word matching works in every script.** The `rerank` prefilter, BM25
  and the `lexical` embedder dropped every letter outside A-Z, so a
  Russian, Greek, Arabic or Chinese document scored zero everywhere.
  Chinese, Japanese and Thai are matched on character pairs. When no
  chunk shares a word with the question, `rerank` ranks by embeddings,
  or scores an evenly spread sample and marks the answer partial, and
  warns `gr_rerank_prefilter`.

- **Reference records are matched and de-duplicated correctly.**

  - The title fallback keeps letters in every script, never merges
    titles under 12 letters on title alone, and requires the first
    authors’ surnames to agree as whole names (“Li” is not “Lin”) and
    their first initials not to differ (“Wang, L.” is not “Wang, H.”),
    read from the first author alone so a group author later in the list
    does not hide it. An organisation agrees with its acronym (WHO and
    World Health Organization). “PPARα” and “PPARγ” merged, and
    different Chinese titles reduced to “2”.
  - A record without a DOI is recognised as a duplicate of the same
    paper exported with one, and the kept record takes the DOI, journal
    and other fields it lacks from its copies.
  - BibTeX fields are read at the right brace depth, so accented authors
    (`M{\"{u}}ller`) no longer truncate the author list; LaTeX accents
    are decoded, and a bare value keeps all its words.
  - Files are matched across the whole export, strongest route first,
    with surnames as whole words (McKay2019.pdf is not Kay’s); a file
    two works match goes to the one whose title or author list the
    filename shows, and otherwise to neither. A document attached only
    to a duplicate counts for the kept record, and a record and its
    duplicate that each carry a copy keep theirs.
  - [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
    refuses samples stacked with
    [`rbind()`](https://rdrr.io/r/base/cbind.html) as mixed frames, and
    samples whose rows the run did not exclude (or keep).

- **Results are the same on every machine.** Folders, record exports and
  inventories are listed in byte order, so `[study N]` numbering no
  longer depends on the locale and a shipped trace replays, under a C
  locale too. The reference list and the names inside a citation follow
  one fixed alphabetical rule that files an accented Latin letter with
  its base letter; same-author, same-year papers are lettered by title.

- **Author names are cited correctly, or the review falls back to
  markers.** Vancouver/PubMed lists (“Smith JA, Okafor AB”), APA lists
  with “, &” and short first names are cited by the right surnames; a
  list ending “et al.” (however spelt) or cut off with an ellipsis is
  cited as et al.; one organisation or several by acronym (“WHO and
  UNICEF”) are cited by name; degrees in a byline are dropped; and a
  list that cannot be read with confidence falls back to `[study N]`
  markers instead of printing “(JA & AB, 2019)”. A few shapes cannot be
  told apart without a list of given names: “Smith, Okafor” reads as one
  author, as “Chen, Wei” must.

- **Workspace functions work in parallel workers.** A backend or mock
  handler, or a tokenizer, that calls your own helpers used to fail on
  every chunk with “could not find function”. What they need is now sent
  along, once. A batch larger than `options(future.globals.maxSize =)`
  runs sequentially with a `gr_parallel_unavailable` warning instead of
  aborting the run.

- **Readers say when they read less than all of it.**

  - `ensemble` is partial when a member it adjudicated was, and names
    the member; `hierarchical` counts a failed summary at every level
    and carries that group’s text up instead of dropping it;
    `map_reduce` counts a merge request that failed below the final
    level; `skim` is partial when its consolidation fails or is cut
    short, and checks citations against the labels that survived it.
  - `iterative` no longer returns an empty answer, or a confident
    `NOT_IN_DOCUMENT`, when the model says it can answer and gives none;
    it ranks a query whose embedding fell back in the same space as the
    chunks; and it asks for citations on the step that usually writes
    the answer.
  - `rerank` is partial when relevant chunks did not fit, `retrieve`
    over no chunks returns `NOT_IN_DOCUMENT` without asking the model,
    and `preview` fits its whole prompt, skimmed evidence included, and
    flags citations of sections its plan skipped. `preview` also plans a
    document with no headings by blocks rather than as one section, and
    a skimmed section whose excerpt had to be cut reports
    `tokens_truncated` and marks the answer partial.
  - [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
    recognises the sentinel followed by an explanation or decorated with
    another script’s punctuation, and `skim` and `preview` do the same
    for NONE.
  - `mmr` below 1 picks the same chunks whatever the length of the
    vectors an embed function returns.
  - [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
    keeps the spend of a recipe that failed after making requests,
    counts each recipe’s segmentation against that recipe alone, and its
    summary names a recipe’s first failure.
  - The v1 `gpt_read_*()` shims read chunk text as given, never as a
    source to open or fetch.

- **An answer, a trace and a report describe their own run.**
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  [`print()`](https://rdrr.io/r/base/print.html) and the audit report on
  an answer count only that answer’s requests when a trace is shared,
  `answer_document(trace = )` records its whole run, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes list fields as arrays at every length and works on every result
  class. A saved trace records whether a limit cut the run short, and a
  replay of a run the spending limit stopped stops at the same call,
  including in
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  and
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
  `gr_replay_client()` accepts JSON text and says how to read a file
  jsonlite simplified.

- **The client, models and prices.**

  - Malformed or cut-off structured replies are not saved in the
    response cache. A key with a trailing newline works; one with a line
    break inside is refused. Chat content sent as a list of parts is
    read. A broken character in a reply no longer crashes the run.
  - Short internal calls to a reasoning model are sent with room for its
    reasoning, and spending bounds price them at the cap they are sent
    with.
  - A model registered with one price but not the other is refused, and
    `unknown_model_action = "error"` also stops on an id that only
    matches a family pattern. Aliases use your registered correction of
    their target. Backend and ellmer calls that fail after reaching the
    provider are billed.
  - Out-of-quota errors are not retried. `gr_call(max_output = NA)`
    warns and uses the model’s limit instead of capping the reply at one
    token. `gr_cache(dir = "")` stops instead of pointing at the
    filesystem root.

- **Text in any encoding and locale.** Questions, criteria, field
  descriptions, headings and prompts reach the model and the saved trace
  intact under a C locale; CP1252 questions and token counts no longer
  fail with “invalid UTF-8”; UTF-16 text files, Windows-1252 web pages,
  record exports and inventories, and Arabic-Indic, Persian and
  full-width digits are read.

- **Embeddings.** Requests are retried after a rate limit or server
  error, matched to their texts by the index the API returns, and a
  degenerate reply (missing, empty or zero vectors) falls back instead
  of being used. An error in one item of a parallel batch no longer
  discards the others’ records, and `parallel = TRUE` no longer moves
  the session’s random number stream.

- **Segmentation and cleaning.**

  - The token cap always holds, overlap works for text without spaces
    and no longer repeats sentences after a runt merge, and chunks that
    run across a page break report no single page. `fixed` keeps its
    last window and is fast with large caps, `recursive` no longer glues
    words together, `page` keeps blocks without a page number,
    `contextual` holds room for its header and warns when chunks were
    left without one, and `structural` finds headings written in any
    script.
  - Sentence splitting recognises sentence ends in Cyrillic, Greek,
    Arabic, Chinese and Japanese text and before accented capitals.
  - The `page_numbers` cleaner keeps a number that ends a sentence on a
    line of its own; `captions` removes caption lines only, not
    sentences that begin “Table 2 shows”; `headers_footers` finds
    running heads by where they stand on the page; `hyphenation` keeps
    the hyphen of a compound the document writes whole elsewhere;
    `ligatures` keeps en and em dashes. A line of no-break or
    ideographic spaces separates paragraphs.

- **Extraction and corpora.** An empty array for a field no longer fails
  the document; booleans and numbers that could be read more than one
  way are left empty and counted in `n_unverified`; conflicts that
  differ only in case or a trailing full stop cost nothing; a rejected
  or failed adjudication is marked as such; `reader =` is refused. A
  store is found when a run resumes in another time zone, a file
  rewritten in the same second is read again, documents already stored
  are restored after a ceiling is reached, and a restored row is never a
  duplicate of a document outside the run.

- **Screening and calibration.** An exclusion that names a criterion
  outside the protocol is “unclear” for a person to decide (new
  `criterion_valid` column), a quote is attributed to the chunk that
  holds it, and a tiny `screen_tokens` screens the first chunk cut to
  fit.
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  writes a blind sheet whose frame is an opaque key, as UTF-8 with a
  byte-order mark, reads `n` as a number and no longer needs withr;
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
  reads decisions case-insensitively, treats unread rows as unread,
  validates `of`, judges a one-stratum sample by its interval, and
  refuses a document judged twice with different decisions.

- **Claims, synthesis and the audit report.**

  - [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
    gains `bib`, reports batches it could not reconcile (`$unmerged`),
    keeps distinct claims apart when a reconcile reply is flat, clears a
    moderator that does not separate the two sides, and notes the
    wordings a merged claim absorbed.
    [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
    gains `max_outline_tokens` and records the claims it was drawn from.
  - [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
    stops with a clear message when claims or an outline do not match
    its table, writes a section whose claims do not fit a few at a time,
    marks batched sections partial when a draft was cut or a batch lost,
    records `$claim_sections`, and writes the closing section from the
    gaps alone. A coherence pass is discarded if it cites a study more
    often or takes a citation off a claim, and a draft not in English is
    not revised (`gr_revision_unguarded`). Columns named date, source,
    url, published or publication are findings unless `bib` names them,
    a `citation` key starts its reference entry, and keys that do not
    end in a year are lettered.
  - [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
    gains `bib` and no longer reports bibliographic columns as gaps.
  - The audit report checks the protocol against what the run recorded,
    shows the published text of a kept revision and its draft, flags
    partial sections and why, redacts credentials in web addresses,
    counts claims and outline calls in its cost, and no longer calls a
    failed request “not found” or a duplicate’s evidence twice.

- **Records, protocols and inventories.**
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  reads PubMed’s .nbib export and Windows-1252 files, keeps a wrapped
  abstract line that looks like a RIS tag, keeps a double-braced
  corporate author whole, reads a folder among export paths, is fast on
  large BibTeX libraries, and gives a numbered download such as `2.pdf`
  to no record.
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  gains `search`, and protocols are saved and read as UTF-8.
  [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
  samples PDF pages across the document, extracts only the pages it
  samples, labels files relative to their common folder and adds a
  `path` column.

- **Web addresses and Word files are handled safely.** A download is
  limited to 512 MB, and addresses on this machine or a private network
  are refused, including after a redirect
  (`options(readgpt.allow_local_urls = TRUE)` allows an intranet
  server). A presigned address keeps its credentials out of `source`,
  messages, errors, traces, labels and the audit report, shown as
  `[query hidden 1a2b3c]`. A Word file unpacks only the parts it reads
  and is refused past 512 MB; its equations are read. Markdown headings
  followed by text are found, and `#` comments in code chunks are not
  headings.

- **Caches in memory are bounded.** The document cache (about 256 MB)
  and the embedding cache (128 MB) drop what was used least recently,
  and the new
  [`gr_flush_caches()`](https://elkronos.github.io/harnessr/reference/gr_flush_caches.md)
  clears both. Two clients made in the same millisecond no longer share
  an identity.

- **The Shiny app, the demo and the tooling.** The app ignores a second
  click on Ask while a run is going, keeps the session’s spending limit
  when the cost field is cleared, applies no cleaning when every step is
  unticked, says why an answer is partial, refuses a crafted path before
  touching the filesystem and no longer offers the extract and screen
  readers. The offline demo runs to the end, `run-tests.sh` installs
  everything it needs, and CI’s vignette check fails when a vignette’s
  chunks error.

- **A missing API key no longer looks like an answer.** Without a key
  every request failed on its own, and the answer came back as
  `NOT_IN_DOCUMENT` marked partial, which reads as “the document does
  not say”. The reason was only in the trace.
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  now check for a credential before reading the document and stop with a
  `gr_auth_error` that says how to set `OPENAI_API_KEY`. Anything else
  stops at its first request, including the embeddings path, which used
  to fall back to lexical vectors. A client that authenticates through
  `headers`, mock, backend and replay clients, and a client with a
  response cache attached are not stopped up front.

- **Text that never reached a model makes the answer partial.** A PDF
  page that needed OCR and did not get it (the OCR packages missing, or
  OCR failing on that page) only raised a warning, once, and not at all
  when the document came from the cache, so the answer was not partial.
  Those pages are now listed in `doc$stats$unread_pages` and
  `ans$notes$unread_pages` and make the answer partial, and
  `stats$pages` counts them. `hierarchical` cutting its summaries to
  fit, and `refine` cutting an excerpt or its draft, now mark the answer
  partial too, as `preview` already did for a cut skim. A custom
  extractor can report its own unread pages in
  `attr(result, "gr_unread_pages")`.

- **A path with a mistyped extension is flagged.**
  `"reports/2024/annual-report.pfd"` is read as text, because the
  extension is not one readgpt reads, and the answer that followed was
  about a file name with nothing to say so. A one-line string with a
  directory separator and an unknown extension now raises
  `gr_path_as_text`.

- **A segmenter’s fallback gives one warning.**
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  decided before a segmenter ran whether to add its own
  `gr_segment_fallback` warning, from a list of built-in names. A
  registered segmenter that warned about its own fallback, as
  [`?gr_register_segmenter`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
  advises, got a second warning, and a silent one registered under a
  built-in’s name got none. The generic warning now comes after the
  segmenter has run, and only when it raised no warning of that class
  itself.

- **[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  answers carry what
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  answers carry.** They had no `$document` and did not resolve evidence
  to pages. All three entry points now finish an answer the same way.

- **A reader reports no evidence for an answer it did not get.**
  `stuff`, `retrieve`, `skim`, `rerank`, `iterative` and `preview`
  listed the chunks they had gathered as the evidence even when the
  answer request failed, so a failed run printed “Evidence: chunk 1”
  under “Not found”.

- **`hierarchical` keeps the summaries it has paid for.** When a level
  of summarising produced nothing, because every request in it failed,
  the reader answered from nothing. It now answers from the previous
  level’s summaries, cut to fit if they must be.

- **`rerank` could answer with no document in front of it.** The
  relevance score was coerced with
  [`as.numeric()`](https://rdrr.io/r/base/numeric.html), and
  `as.numeric("high")` is `NA`. An `NA` comparison used as a subscript
  selects rather than drops, so the “nothing scored high enough” guard
  did not fire, `[chunk NA]` reached the prompt, and the model answered
  from its own prior with `partial = FALSE`. A failed scoring call, or a
  reply with no score, counted as a score of 0, which passes
  `rerank_min_score = 0` as if a model had judged the chunk. Now a
  failed call, or a score that is missing or unusable, judges nothing:
  if no candidate was judged, the reader falls back to the BM25 ranking
  and warns `gr_rerank_degraded`, as it already did when every call
  failed; if only some were, the answer (`NOT_IN_DOCUMENT` included) is
  marked partial.

- **A ceiling that cannot be compared no longer means no ceiling.**
  `gr_options()` checked names only, and each consumer made up its own
  mind about a bad value. `is.finite(max_cost_usd)` as a guard meant
  that `NA`, or `"5"` read from a config file, removed the cost cap
  entirely, and `max_calls = "400"` was enforced by the pre-flight
  estimate and ignored by the per-call check. Values are now checked
  where they are set. `max_cost_usd` and `max_calls` refuse anything
  that is not a single non-negative number (`NULL` and `Inf` still mean
  no limit). The tuning settings (`safety_margin`, `min_output_tokens`,
  `max_retries`, `retry_pause_base`, `request_timeout`, `workers` and
  `temperature`) read a number written as text as that number, warn and
  keep their current value for one they cannot read, and clamp one
  outside the range the package can use, with a warning. The Shiny app
  checks its cost-cap field before setting it.

- **A missing setting falls back to its default, not to the end of its
  range that does harm.** `clamp()` maps `NA` to the bottom of a range,
  and for several settings the bottom is what the setting exists to
  prevent: `gr_budget(safety_margin = NA)` budgeted with no headroom at
  all, an `overhead` of `NA` counted the system prompt as free and
  pushed the input budget up, and `semantic_percentile`,
  `semantic_window` and `proposition_batch_tokens` fell to their
  minimums. A missing percentile cut at the median boundary rather than
  the 90th, multiplying the chunks and the calls, and
  `gr_budget(reserve_output = NA)` left the answer one token. These now
  take their default, with a warning; `gr_budget()` takes the session’s
  `safety_margin`, and refuses an overhead it cannot read as a single
  number, since no default is safe there.
  `gr_segment_spec(max_tokens = NA)` and
  `gr_synthesise(max_section_tokens = NA)` fall back to their documented
  default of 1200, rather than 800 and 1500.
  `gr_ingest_spec(min_chars = NA)` failed every document with “missing
  value where TRUE/FALSE needed”. And `as_int1()` tested its range after
  the coercion that creates the `NA`, so
  `gr_screen(screen_tokens = 3e9)` marked every document failed.

- **A model’s reply is read by its exact keys.** The readers read parsed
  replies with `$`, which partial-matches: a reply carrying `decisions`
  satisfied a read of `decision` and the screener recorded an “include”
  from a key the schema never defined, `can_answer_now` ended the
  `iterative` loop with its answer taken as final, and `choices`
  answered for the conflict resolver’s `choice`. Replies are now read
  through one accessor that matches exactly and copes with the shapes
  `jsonlite` gives the same JSON on different days: a two-element score
  crashed `rerank`, and an array of arrays of propositions was flattened
  column by column and so written into the document transposed.

- **Proposition segmentation no longer loses text.** A batch whose call
  failed, or whose reply held nothing usable, was dropped: one bad batch
  in ten silently removed a tenth of the document from everything
  downstream, and only a run in which every batch failed noticed. Such a
  batch is now kept as written, with a `gr_segment_fallback` warning,
  and counted in `$extra$batches_kept_as_written`. A reply shaped as a
  list of objects was written into the document as the literal R
  expression `c("A.", "B.")`. Each object is now read through its text
  key when it has one and through every string when it has none, so an
  `id` or a page label beside a proposition does not become one.

- **Two values that differ past the seventh digit are two values.**
  Conflicts between parts of one document were found by comparing
  [`format()`](https://rdrr.io/r/base/format.html)ed values, which keep
  seven significant digits, so 3000000001 and 3000000002, or 0.123456789
  and 0.123456781, were one value and the conflict went unreported.
  Values are compared, and shown to the model that adjudicates a
  conflict, in full.

- **An integer above 2^31 is stored, not lost.** An `integer` field
  holding a value above `.Machine$integer.max` (a count of person-days,
  say) became `NA`, so the table said the document had not reported a
  figure it stated plainly. Such a value is stored as a double.

- **A `NULL` override is refused rather than silently replaced.**
  `answer_document(f, q, "fast", max_tokens = NULL)` deleted the
  recipe’s value, so the constructor’s default replaced it (segmenting
  at 1200 tokens instead of the recipe’s 4000) with no warning, and the
  trace’s `settings` no longer recorded which value was used. `NULL` is
  accepted only for a setting whose default is `NULL` (`model`,
  `temperature`, `skim_model` and the like) and is otherwise refused
  with `gr_bad_override` before anything is read.

- **The citation check did not recognise the form the prompt asks for.**
  The synthesis prompt asks the model to “cite more than one where more
  than one supports it”, and the check matched only `[study 1]`. So a
  section citing studies as `[studies 1 and 2]` was reported as citing
  nothing (an audit report printed its prose above the line “This
  section cites nothing.”), and `[studies 1 and 99]` over three studies
  passed as clean, where `[study 99]` is correctly flagged. A fabricated
  citation slipping past the fabrication check is the exact failure this
  pipeline exists to prevent. The check and the new citation renderer
  share one grammar, `cite_pattern()`, and a drift test asserts that
  anything the renderer rewrites, the check has seen.

- **A number that appears in no paper could pass the evidence check.**
  Coercing a value to `integer` or `number` stripped every character
  that was not a digit, which deleted the separators along with the
  words: “120 (60 per arm)” became **12060**, “482 (Table 1)” became
  4821, and “1,204 randomised; 1,180 analysed” became 12041180. The
  quote these arrived with was verbatim, so the evidence check passed,
  `n_unverified` stayed 0, and the audit report certified the figure. A
  value carrying more than one number is now a miss, which is counted
  and reported; there is no reading of “120 (60 per arm)” under which
  12060 is better than nothing.

- **Three cache keys could return another request’s answer.**
  `gr_hash()` was blind to any list name nested below the third level:
  `str(max.level = 3L)` stops printing there, and
  [`as.character()`](https://rdrr.io/r/base/character.html) drops names,
  so `use.names = TRUE` was inert. Two JSON schemas differing only in a
  leaf’s name hashed identically, and the schema is part of the
  response-cache key: asking for `{result:{headcount}}` after
  `{result:{revenue}}` returned the revenue figure, marked
  `cached = TRUE`. `temperature` was hashed before it was resolved from
  `gr_options()`, so a temperature sweep through one cache directory
  explored nothing and reported the first sample’s answer for every
  setting. And `embed_cache_key()` omitted the endpoint, so two clients
  with different `base_url` and the same model id shared one vector
  space, the failure the embedder name was added to prevent, one field
  over. The corpus store gained the tokenizer, which is what turns
  `max_tokens` into an actual chunk boundary. All four keys are
  versioned, so old entries are not mixed with new ones.

- **A replay reports the `finish_reason` the live call returned.** The
  trace did not record it, and `gr_replay_client()` hard-coded it to
  `NA`, so anything that decides on it decided differently on replay:
  `gr_synthesise(coherence = TRUE)`, which discards a revision that
  stopped for “length”, would keep it on replay, produce a different
  review, and report 0 misses, certifying itself as an exact
  reproduction of a run it had not reproduced.

- **The “running sequentially instead” fallback aborted one line
  later.** `gr_lapply()` called `fn(item)` without the trace on that
  branch, and lazy evaluation hid it until the worker’s first line, so
  `parallel = TRUE` without the `future` packages, which is a default
  install, died after ingestion, segmentation and any calls already paid
  for. Workers also now receive the registries: `future.packages`
  re-runs `.onLoad()`, which registers the built-ins only, so a model
  registered with `gr_register_model()` was unknown in the worker and
  the parallel run used a different output ceiling from the sequential
  one.

- **A failed batch was dropped from a section that then reported itself
  complete.** With more studies than fit one prompt,
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  drafts in batches and merges; `tree_merge()` strips empty pieces, so a
  merge over the survivors read exactly like a merge over everything,
  and with one survivor it returned that piece unchanged with
  `ok = TRUE`. The studies in the failed batch were simply absent. The
  section is marked partial now and says so.

- **Three constructs that did not mean what they said.**
  `sprintf("%d", median(tokens))`:
  [`median()`](https://rdrr.io/r/stats/median.html) returns a double on
  an even-length vector, and
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  auto-prints, so the canonical interactive call failed on about one
  document in four. `clamp()`’s `length(x) == 0L || is.na(x)` reached a
  vectorised [`is.na()`](https://rdrr.io/r/base/NA.html) for any setting
  that was not one number, stopping every read in the session with a
  message naming neither the setting nor the function. And
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  gated [`file.exists()`](https://rdrr.io/r/base/files.html) behind a
  no-newlines test, so a file whose name contains a newline was never
  looked for and the path string itself became the document: status
  “ok”, `partial = FALSE`, the model answering about a filename.

- **Six tests were passing without testing anything.** Each is now
  written so that deleting what it names makes it fail:
  `on_error = "stop"` asserted only that *an* error was raised, against
  a fixture that always fails, and survived the feature being replaced
  by an unconditional [`stop()`](https://rdrr.io/r/base/stop.html); the
  ingest cache-key test used inputs with different content, so it would
  have passed with the key collision restored;
  `expect_error(class = "gr_error")` passes on every condition this
  package raises, because that is the base class; the `as_json`
  round-trip survived both methods being replaced by the string `"{}"`;
  “writing leaves no temporary files” was satisfied by an empty
  directory; and the v1 compatibility shims were checked only for
  returning a string, so pointing all four at one reader left the suite
  green.

### Behaviour

- With `coherence` on, a `cut` pass that did not shorten the review and
  a revision pass that wrote a figure its draft did not have are now
  discarded. Neither check sends anything, but a refused pass means the
  next pass is sent the text before it, so a strict replay of a run
  recorded before this change, in which such a pass was kept, misses at
  that next pass.

- [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)’s
  settings column shows a named setting with its names
  (`effort=map:low+high`) rather than its values alone.

- Stored results written by earlier versions are read again once: the
  store key now covers the client’s `extra_body`, embedding model and
  embedder. Response cache entries made through an ellmer chat are not
  reused either, since the chat’s settings are now part of its identity.

- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)’s
  `model` defaults to `NULL`, meaning the client’s model. Code that
  relied on the default model being used with a client set to another
  model will now use the client’s.

- Screening and extraction tables can hold the new statuses `"failed"`
  (for a screening request that failed) and `"incomplete"` (for a partly
  read extraction). Neither is used by
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  or
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md).

- Answers that were cut off at the output cap, or that quote text a
  model wrote, are now partial where they were not before.

- URL ingestion refuses addresses on this machine or a private network,
  and downloads over 512 MB; set
  `options(readgpt.allow_local_urls = TRUE)` for an intranet server. A
  corpus read from presigned addresses labels its documents without
  their credentials, so store entries for such sources are read again
  once.

- A screening exclusion that names a criterion outside the protocol is
  now “unclear”, and screening tables gain a `criterion_valid` column.

- In
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  columns named date, source, url, published or publication are no
  longer taken as bibliographic by name, so a table that relied on them
  for author-year citations falls back to markers unless `bib` names
  them. A draft not in English is no longer revised.

- The `ligatures` cleaner keeps en and em dashes, and the
  `headers_footers` and `captions` cleaners remove less, so the text of
  documents cleaned with them changes and the document cache is refilled
  once.

- Extracted numbers and booleans that could be read more than one way
  are now left empty and counted in `n_unverified` rather than stored.

- A chat model registered with only one of its two prices is refused.

## Version 0.5.1 (readgpt)

### New

- **A review that reads like a review: citations by name, a reference
  list, and a coherence pass.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  produced prose citing `[study 3]`, with no reference list and no
  connective tissue between sections. It is now capable of the thing
  people need to publish.

  `cite_style` renders the markers as `(Smith & Okafor, 2019)`, merging
  adjacent markers into one citation, disambiguating a shared
  author-year as 2019a and 2019b, and handling the author-list shapes
  that turn up, including the lowercase particles (`van der Berg`,
  `de la Cruz`) that a requires-a-capital rule drops silently.
  `references = TRUE` appends a list built from the studies the finished
  text actually cites, alphabetical under author-year and numbered by
  study otherwise, because the list has to be labelled by whatever the
  prose uses to point into it.

  The writing model is never shown who wrote a study. Adding
  bibliographic fields to a schema put “authors: Smith, J., Okafor, A.”
  in front of a model asked to cite `[study 1]`, and a model that can
  see a name will write “Smith and Okafor (2019) found…” instead of the
  marker: a citation checked by nothing and rendered by nothing, which
  is the model asserting an attribution and the one thing this design
  exists to prevent. The document filename went the same way and for the
  same reason: academic PDFs are routinely called
  `Smith2019_CognitiveLoad.pdf`, which leaks an author and a year
  through the one field nobody thinks of as bibliographic. Both are
  withheld from the writing prompt and applied afterwards, so a model
  cannot misattribute a study whose authors it was never told. If a
  bibliographic value is also a finding, extract it a second time under
  a name of its own.

  The model still writes `[study 3]`, always, and rendering happens
  afterwards from the table. A marker can be checked exactly against the
  rows that exist; verifying “Smith & Okafor (2019)” would mean matching
  a name the model wrote against a name in the table, and near-misses
  (Smith for Smyth, 2019 for

  2018. are both the errors that matter and the ones fuzzy matching
        forgives. A rendered citation is therefore a fact about the
        extraction, and `$text_marked` keeps the marker form so the
        check can be re-run on what was published. A study that cannot
        be named makes the whole run fall back to markers rather than
        mixing names and numbers or inventing “n.d.”.

  `coherence = TRUE` runs one further call over the assembled draft, so
  the independently-written sections read as one argument. Its output is
  checked rather than trusted, because this is the one step that could
  quietly undo the guarantee the rest of the pipeline exists to give: a
  revision that added a citation, dropped one, or ran into the model’s
  output limit is discarded with a warning and `$draft` is what you get.
  It is budgeted for the whole document, which is what it rewrites,
  rather than for a section.

  `style` carries a register
  (`"formal academic; hedge claims; past tense for findings"`) into both
  the section and coherence prompts, appended rather than substituted,
  so the rules about citing every claim and inventing nothing hold
  whatever voice is asked for.

- **[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md):
  what is in a folder, before you read any of it.** Every other pre-run
  check here is per document and happens once the run is already going:
  `preflight()` estimates a document’s cost as
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  is called, and `extract_pdf()` decides a page needs OCR while
  extracting that page. Both are the right check in the wrong place for
  a corpus. Point
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  at four hundred PDFs and you learn that a hundred and eighty are
  scans, and that tesseract is not installed, after paying for the two
  hundred and twenty that were not. This is the same discipline one
  level up, and deliberately not an LLM step: whether a page carries a
  text layer is a character count, whether a file has an extractor is a
  lookup, and asking a model either would be slower, cost money and be
  less accurate than the answer already on disk.

  One row per file **including** the ones that will not be read, because
  “180 of your files were skipped” is the finding and a table of
  survivors cannot report it. A file whose extractor’s package is absent
  is `needs_package`, not `ready`, and is left out of the token total
  and the cost floor, because sizing a run that cannot happen is worse
  than not sizing it. A file reachable by two paths (a `latest -> v3`
  symlink beside the versions it points at) is surveyed once. No file
  can stop the survey either: a corrupt PDF, a binary file wearing a
  `.txt` extension, a broken symlink or anything unforeseen becomes a
  row saying so, which is the contract
  \[[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)\]
  has always given a corpus run.

  It chooses nothing for you: no automatic routing of files to recipes,
  because a router that reads one document with `retrieve` and another
  with `stuff` returns a plausible answer built on part of a file with
  nothing saying so, and it makes
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  meaningless: the corpus no longer had *a* configuration.

- **Three ways a directory could quietly read as less than you gave
  it.** Found while writing the above, all in `corpus_sources()` and all
  silent.

  Files whose extension no extractor claims were **dropped without a
  word**, so a folder of `.doc` files (not `.docx`) read as an empty
  corpus and a mixed folder read as however much of it happened to be
  supported. It now warns, counts them by extension, and carries the
  list on the result.

  A document **lost the folder it came from**:
  [`basename()`](https://rdrr.io/r/base/basename.html) turned
  `2019/report.txt` and `2020/report.txt` into one name, and
  [`make.unique()`](https://rdrr.io/r/base/make.unique.html) then
  separated them as `report.txt` and `report.txt#1`, discarding the
  meaningful half and replacing it with an index that depends on sort
  order. Somebody who had filed by year could not tell their own rows
  apart. Labels are now relative to the directory, so the folder
  survives into `$summary` and into the extraction table.

  And the empty-directory error **never mentioned `recursive`**, which
  is the commonest cause by far: the default does not descend, so a
  folder of subfolders looks empty. It now counts the readable files
  sitting below and says so.

- **`preview`: the reader that decides how to read before reading.**
  Every other reader treats all chunks alike: `stuff` sends them all,
  `map_reduce` answers from each in turn, `retrieve` ranks them by
  similarity. None of them plans. `preview` builds an outline from
  section labels, sizes and short excerpts, asks once which sections
  must be read in full, which are worth scanning, and which cannot bear
  on the question, then reads accordingly and answers. Its traversal
  signature is `planned|1+s+1|none` (`planned` is a selection mode no
  other reader has), and the plan comes back in `ans$notes$plan`, so
  “sections 3 and 5 were not read” is a finding you can see rather than
  a silent economy.

  Three things keep the planner honest, because it is itself an LLM call
  about a long document and so prone to exactly the degradation this
  package exists to manage. Its outline is built from metadata and
  excerpts, never the full text, and is capped by the new
  `preview_tokens` setting; per-section excerpts shrink until the whole
  outline fits, so no section is hidden from it by truncation. Its
  output is a fixed schema. And a section the plan does not mention
  defaults to **read**, never to skip, because silence must not be able
  to lose a document’s contents. When no usable plan comes back at all,
  the reader reads everything, warns `gr_preview_degraded`, and marks
  the answer partial.

  A plan that marks every section skip reads nothing, rather than the
  whole document, which is what an empty plan used to read.

  It is called `preview` and not `survey` because a recipe already owns
  `survey`, and `as_recipe()` resolves recipes before readers, so a
  reader of that name would have been silently unreachable by string. A
  name owned by both now warns (`gr_ambiguous_name`) instead of quietly
  resolving to one of its two meanings.

- **A trace records the configuration that produced it.** Trace meta
  carried the recipe’s *name* and nothing about how it was set up, so
  two runs of `"thorough"` with `top_k = 3` and `top_k = 8` produced
  traces (and a
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  summary) that could not be told apart. For a package whose point is
  comparing configurations, the configuration has to be in the record.
  The preflight and segment steps now carry whatever differs from the
  defaults, `gr_compare()$summary` gains a `settings` column naming it,
  and every trace stamps the readgpt version that wrote it. A run that
  changed nothing reports nothing: the record says what the run did, not
  thirty defaults.

- **[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  and
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md):
  the review starts at the search, not at a folder.** Reads RIS and
  BibTeX exports from any number of databases, deduplicates by DOI,
  matches the surviving records to documents on disk, and reports the
  counts PRISMA item 16 asks for: identified, duplicates removed,
  screened, sought, retrieved, not retrieved.
  [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  and the audit report now begin at identification rather than at
  “sources given”, which was already past the step that decides whether
  a review can be repeated.
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  carries the databases, queries, dates, limits and registration (items
  6, 7 and 24), so what was searched travels with the run instead of
  living in a lab notebook.

  The records also supply the author and year that `cite_style` renders.
  From an export they are data, joined onto the extraction table by file
  path, rather than values a model read off a title page, which is the
  loosest guarantee in the pipeline, for the one part of a citation that
  must be exactly right. The writing model is still never shown them.

  No model is called. Which paper a record is, and whether two records
  are one paper, are questions a DOI answers exactly. Everything is base
  R: the parsing is not the hard part, the dialect drift between
  databases is, and a dependency would only move that somewhere this
  package cannot see it. `DP` alone is “database provider” in the RIS
  specification and “date of publication” in what PubMed exports; read
  as the former, every PubMed record loses its year.

  Two judgements can attribute one paper’s findings to another, and both
  refuse rather than guess. Two records that both carry DOIs are never
  merged on a title match. And a document is matched by the path the
  export gave, the DOI in the filename, the title, or
  first-author-and-year, but an author and year shared by two records
  matches nothing, so two Smith 2019 papers and one `smith2019.pdf`
  claim nothing at all.

- **[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md):
  how often the screener is wrong, measured rather than assumed.** Draw
  a sample of a screening run for a person to judge blind, read the
  completed CSV back, and get the rates that sample supports, each with
  a Wilson interval and each refused when the sample is too small. It is
  what turns “we used an LLM” into a claim with a number attached, and
  it is the number a methods section needs.

  Agreement between two model passes is not a substitute. Two passes
  share weights, priors and blind spots, so their errors are correlated:
  they agree most confidently where they are both wrong, and the figure
  would read as reliability while meaning self-consistency.

  **Which rows the sample came from decides which questions it can
  answer**, and computing the rest anyway is worse than computing
  nothing. A sample of exclusions contains no kept records, so
  sensitivity comes out 0% and specificity 100%, artifacts of the frame
  that look exactly like findings. That frame reports the false omission
  rate instead, projected across the whole discarded pile: “about 17
  eligible studies lost, 6 to 47”. The frame is written as a column in
  the CSV, because an attribute does not survive
  [`write.csv()`](https://rdrr.io/r/utils/write.table.html), Excel and a
  fortnight.

  `"unclear"` counts as kept, not as a miss. A deferral goes to a
  person, and penalising it would punish the behaviour that makes the
  screener safe. Two sensitivities are reported where the frame allows,
  as deployed and strict, and the gap is the human reading left.
  Accuracy is not reported at all: at a realistic inclusion rate a
  screener that excluded everything would score ~95%, so Cohen’s kappa
  is given instead. Intervals are Wilson rather than normal, because
  screening proportions sit at the ends of the scale where the textbook
  interval returns \[1, 1\] from five observations.

### Fixed

- **A provider that omits its usage block no longer makes the call
  free.** `parse_response()` collapsed a missing, null or non-numeric
  `usage` (several OpenAI-compatible local servers omit it, and a
  gateway can strip it) to 0 tokens in and 0 out, so a real call was
  recorded and costed as nothing. That is the same fault 0.5.0 fixed in
  `ellmer_usage()` and `gr_estimate_cost()`, still alive on the path
  every HTTP user takes. The parser now reports NA and the call settles
  NA against the local count, as the ellmer adapter already did: the
  prompt was measured before it was sent and the reply is in hand, and
  the local tokenizer is biased to over-count, so the substitute errs
  towards charging too much. A figure the provider did report is kept as
  reported, including a genuine zero.

  Two neighbours of the same shape: a handler-built `gr_result` that
  left `usage` out took `list(0, 0)` where a bare-string reply from the
  same handler was counted locally, and `gr_trace_cost()` turned an
  unknown step count into 0 before summing, so a trace read back from a
  file with one unknown step reported a confident, too-small dollar
  figure beside an NA token total. Both now say unknown; the report
  renders that as a dash, where zero rendered as a price.

- **The two readers whose distinctness is a loop were never tested
  looping.** Line coverage over the whole suite found every line after
  `iterative`’s retrieve-assess loop dead, and `hierarchical`’s
  reduction body never executed once. The cause was the shared test
  client: it answers the iterative prompt with `can_answer: true` on
  round one, so the loop always stopped immediately, and every fixture
  document was small enough that one summarise pass always fit. Under
  those conditions the two readers claiming the most in their registered
  signatures (`topk|rounds*2|forward` and `all|N+tree+1|tree`) behaved
  as `retrieve` and `map_reduce`. The existing call-count assertion for
  `hierarchical` was `n + 1`, which is the arithmetic of the
  non-recursive case: the expectation had been written around what the
  fixtures happened to produce.

  Driven by hand both paths were correct, so nothing shipped broken. But
  a signature is a claim about behaviour, and nothing was checking that
  the behaviour happened. Two steering clients now do: one that refuses
  to answer so the loop runs, one whose summaries stay over a small
  context window so the tree has to fan in. The new tests assert rounds,
  distinct queries, accumulated chunks, tree depth, the `max_levels` cap
  and its warning. Each was confirmed to fail against a deliberately
  broken build before being kept.

  Sweeping the same way found three settings that no test ever set to a
  non-default value: `skim_model` and `summary_model` (the routing that
  sends the cheap per-chunk pass to a cheaper model, which is a headline
  cost feature) and `rerank_min_score`. All three are now checked, and
  reader coverage rose from 75.1% to 82.5%.

## Version 0.5.0 (readgpt)

### New

- **[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md):
  the run, written out so somebody else can check it.** One
  self-contained HTML file: the protocol as fixed in advance, what
  happened to every document, every extracted value with the sentence
  and page it came from and whether that sentence is really there, what
  was written and which rows each claim rests on, and what the whole
  thing cost. No new dependencies; pass whichever stages you ran.

  Everything in it was already recorded, across four objects and half a
  dozen data frames, which is why in practice nobody looked at it. This
  is not for the person who ran the review, who can index into
  `$evidence`. It is for the reviewer, co-author or regulator who did
  not, and whose question is “how do you know?”

  **It does not flatter the run.** Unverified quotes, documents that
  could not be read, screening calls the model declined to make, fields
  nothing supported and citations pointing at rows that do not exist are
  all counted near the top. An audit that showed only what worked would
  look like diligence and be the opposite of it.

  **And it says what the checking does not establish.** That a quoted
  sentence occurs in the chunk it was credited to is not evidence that
  it supports the value taken from it, nor that the value is right. What
  the check rules out is the quote having been invented, which is the
  failure that is otherwise invisible. A verification column a reader
  over-reads is worse than no column.

### Fixed

- **An unknown token count is no longer costed as a free one.**
  `gr_estimate_cost()` summed with `na.rm = TRUE`, so
  `gr_estimate_cost(model, NA, NA)` returned `0`: a run whose size
  nobody knew, reported as having cost nothing. That is the defect
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  was fixed for in 0.3.0, in a different function. Unknown now comes
  back `NA`, so a total cannot quietly omit it; `NULL` still means none,
  because a length-zero sum really is zero.

- **A provider that reports no usable token count falls back instead of
  reporting zero.** `gr_ellmer_client()` reads `chat$get_tokens()`,
  whose shape varies by provider. A column that was present but held
  `NA` (or text, which some providers give) summed with `na.rm = TRUE`
  to `0`, which is finite, so the fallback to the local estimate never
  fired and a real call went into the trace as having spent no tokens.

  Its two tests were also the only ones in the suite that always
  skipped, because CI never installed `ellmer`. It does now, and the
  first time they ran, one failed: its stub carried three of the five
  methods the adapter requires and its own comment said “the three
  methods”, a drift nothing could catch while the test skipped
  everywhere. The stub is now built against the requirement list, and a
  new test asks the real
  [`ellmer::Chat`](https://ellmer.tidyverse.org/reference/Chat.html)
  whether it has those methods rather than asking a stub written to
  match.

  Running it then surfaced a second fault in the same stub: its
  `clone()` copied the bindings but not the closures, so the copied
  methods still wrote to the *original*. `clone$set_turns()` emptied the
  caller’s turns and left the clone’s untouched. That is exactly
  backwards, and it made the adapter look as though it mutates a chat it
  does not. The stub is a factory now, so a clone is a new object whose
  methods close over itself, and it checks that isolation as it is built
  rather than leaving it to surface as a confusing expectation later.

- **Two more fixtures that could drift from the source, now guarded.**
  Sweeping for the same shape found the shared test mock branching on
  phrases lifted from three real prompts. Reword one and the mock
  silently stops matching, returns its generic answer, and the `rerank`
  and `iterative` tests keep passing against the *degraded* path,
  because both fall back gracefully on output they cannot parse. A test
  that quietly changes what it tests is worse than one that fails. The
  guard reads the phrases out of the fixture rather than repeating them,
  so it cannot fall behind what it guards.

  And `.gr_evidence_kind`, which decides whether a reader’s quotes are
  checked at all: a reader missing from it falls back to “verbatim”,
  meaning text copied out of the document and so never verified. Every
  reader was present, but nothing said so; now something does. A stale
  entry for `page`, which is a segmenter rather than a reader, is gone.

- **[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)**
  returns the same counts as a data frame: sources given, duplicates
  removed, screened, included, excluded, unclear, unreadable, extracted,
  and values with no verbatim span. Every source is accounted for at
  every stage it reached, so the arithmetic closes.

## Version 0.4.2 (readgpt)

### Fixed

- **A misspelt reader or segmenter setting is no longer swallowed in
  silence.**
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  and
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  keep a `...` so a custom reader has somewhere for its own settings:
  `fields`, `include`, `screen_tokens` and the rest all arrive that way.
  A typo landed there too: `gr_read_spec("retrieve", topk = 8)` was
  accepted in full, stored a `topk` nothing reads, and left `top_k` at
  its default of 6. The run then worked perfectly and answered a
  different question.

  A `...` name one edit from a real setting, or the same name in
  different case or punctuation, now warns and says which setting it
  looks like. It still goes through, because the escape hatch has to
  stay open for a field that is new, and `gr_options()` continues to
  refuse an unknown name outright, since it has no such escape hatch to
  keep. R’s own partial matching already resolved the prefix cases
  (`cit` finds `cite`); this covers the rest.

## Version 0.4.1 (readgpt)

### Fixed

- **`parallel = TRUE` no longer under-reports the run it speeds up.** A
  worker is a separate process, so the trace it was handed was a copy
  and every call it recorded was thrown away with it. A six-chunk
  `map_reduce` reported one call instead of seven; `gr_trace_cost()`
  under-reported the bill in proportion to how parallel the run was. The
  answers were correct throughout, which is what made it hard to notice.

  Each worker now keeps its own trace and the parent absorbs them, in
  input order rather than completion order, so a parallel run reports
  exactly what the same run made sequentially reports: the same calls,
  steps, tokens and cost.

  Two things still do not cross the process boundary, and both are now
  documented: `gr_options(max_calls =)` is checked per worker while a
  fan-out is in flight, so the pre-flight estimate is what bounds a
  parallel run; and a client that keeps its own log in a closure, such
  as `gr_mock_client()`, only sees the calls made in this process. Ask
  the trace.

  There were no tests for `parallel = TRUE` in the suite at all, and CI
  did not install `future`, so any that had existed would have skipped.
  Both fixed.

## Version 0.4.0 (readgpt)

Reading a corpus for an answer and reading it for a *table* are
different jobs. This release is the second one.

### New

- **Extraction schemas.**
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  describes what you want out of a document as typed fields rather than
  as a sentence
  (`gr_field("Number of participants randomised, not the number analysed", type = "integer")`),
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  applies one schema to a whole corpus, returning one tidy row per
  document and one column per field, of that field’s type.

  The point is joinability. A paragraph about one paper cannot be
  compared with a paragraph about two hundred others; a table can be
  sorted, counted, filtered and published.

- **A new reader, `extract`.** Traversal signature
  `all|N+conflicts|none`: every chunk is asked to fill what it can and
  to leave the rest null, and the per-chunk answers are then reconciled.
  Reconciliation is arithmetic when the chunks agree, so it costs a call
  only where a document contradicts itself. `resolve = "model"`
  adjudicates those, `resolve = "first"` (the default) takes the earlier
  value and records the disagreement.

- **Every filled cell carries its provenance.** Each value is asked for
  the sentence it came from, and that sentence is checked against the
  chunk it was attributed to. `$evidence` is the long form of that (one
  row per supported cell, with `verified` and `match`), and
  `n_unverified` in the table counts the values that could not be tied
  to a verbatim span, whether because no quote was given or because the
  quote is not in the document. Nothing is discarded for failing;
  `require_quote = TRUE` makes it a policy for a protocol that needs
  one.

- **Protocols.**
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  writes down the three decisions a review must not make while it reads:
  which documents count (`include`/`exclude`), what to collect from them
  (a
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  schema), and what the write-up has to cover (`outline`). Not because a
  model cannot infer them, but because a criterion invented while
  reading is a criterion fitted to what was found.

  It is the seventh registry:
  [`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
  lists what is available,
  [`gr_register_protocol()`](https://elkronos.github.io/harnessr/reference/gr_register_protocol.md)
  adds your own, and
  [`gr_protocol_save()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  /
  [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  round-trip one through a JSON file so it can be shared, diffed and
  cited alongside the results. Three templates ship (`bibliography`,
  `evidence_table` and `systematic_review`) as starting points, not
  standards: the package knows the shape a protocol has, not what your
  criteria should be.

  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  takes a protocol wherever it takes a schema, using its question and
  recipe unless you say otherwise.

- **Screening.**
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  is the stage before extraction: one model call per document, a
  decision and a reason for every one, and nothing dropped on the way.
  Two hundred candidate papers extracted in full is two hundred times
  twenty calls; screened, it is two hundred calls, and most of them end
  the document’s involvement.

  Three properties it is built around. Every document gets a decision:
  there is no retrieval step or relevance prefilter that could quietly
  remove a source before one is recorded, and a document that could not
  be read is `status = "failed"` with no decision rather than a silent
  absence. `"unclear"` is an answer, not a failure: forcing a binary
  decision out of an excerpt that does not settle the question is how
  automated screening loses studies, and those documents are for a
  person. And every decision names the criterion that produced it,
  because `table(x$table$criterion)` is what a flow diagram asks for.

  `screen_tokens =` caps what the model is shown, counted from the start
  of the document, so title-and-abstract screening is available
  deliberately rather than by accident; `truncated` and `seen_tokens`
  always say what was actually read. `x$included` is the argument to
  hand to
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).

  The reader behind it is `screen`, traversal `head|1|none`.

- **Synthesis.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  writes the review up from the extraction table, one section per call,
  against the outline the protocol fixed in advance, so the structure is
  not shaped by whatever happened to be found, and a section can be
  rewritten without redoing the rest.

  Every section is written with `[study 3]` markers, and the markers are
  parsed back out and checked against the rows that exist. A citation to
  a row that is not there is reported and marks the section partial. It
  is the same check
  [`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
  runs on `[chunk 3]`, for the same reason. `$citations` resolves every
  marker to its `document` and `document_id`.

  Duplicates and unread rows never reach the write-up: a study counted
  twice is the error the rest of this release exists to prevent, and it
  is easiest to make here, where the rows all look alike. A table too
  large for one prompt is written in batches and merged rather than
  truncated.

  That completes the chain: a sentence cites a study, the study’s row
  cites a quote, and the quote was checked against the page it is
  attributed to. None of it proves the sentence is true. It makes every
  step of the way back to the document short enough to walk.

- **The same document is read once.** A source whose cleaned text
  repeats one already read this run is not read again: its row is filled
  in from the first copy, `status` is `"duplicate"` and the new
  `duplicate_of` column names the row it repeats. Nothing is dropped
  (every source you passed still has a row), so
  `subset(x$summary, is.na(duplicate_of))` is the deduplicated set and
  `sum(!is.na(x$summary$duplicate_of))` is the number to report as
  removed.

  A response cache already made the second copy’s calls free. What it
  could not do was stop the duplicate appearing in the results as a
  second, independent document, which is how one study gets counted
  twice in a synthesis. The hash travels in the `store`, so a resumed
  run does not pay to rediscover it.

- **A citable document id.** `document_id` is the hash of a document’s
  cleaned text, in the corpus summary, the extraction table and the
  evidence table. `document` is a filename: it changes when the file is
  renamed, collides between folders, and does not exist for a document
  passed as text. The id is the same string for the same document in
  every run and on every machine, and identical for two copies of it,
  which is the same fact as the duplicate detection above.

### Fixed

- **A quote now cites the page it is on.** A chunk is packed from
  several units, and a chunk packed from two pages reported the *first*
  one: right for its opening sentence, wrong for everything after it,
  and wrong in the most expensive way, because a citation that names a
  page is checked by turning to that page. Two changes: a chunk whose
  units disagree about the page (or the section) now reports `NA` rather
  than picking one, and an evidence span is located in the document’s
  own blocks, so it gets the page of the block that contains it rather
  than the page of the chunk that carried it. A span found on several
  pages, or not found at all, is left alone, since the first hit would
  be a guess dressed as a fact.

  Same for a runt paragraph absorbed into the previous chunk, which used
  to keep only the host’s page.

### Behaviour

- `gr_call_json()` gains `allow_empty`, used only by `extract`, where a
  JSON object with no keys is a real answer (this excerpt supports none
  of the fields) rather than a broken one.

- A field cannot be named `document`, `document_id`, `status`,
  `duplicate_of`, `error`, `n_filled`, `n_unverified`, `conflicts`,
  `field`, `chunk_id`, `page`, `section`, `quote`, `verified` or
  `match`: those are the extraction table’s own columns, and a field
  with one of those names would be silently overwritten. Nor may a name
  end in `__quote`, which collides with the companion span every field
  gets.

- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  returns `$sources`: the sources as they were read, aligned row for row
  with `summary`. `summary$document` is a display label (a basename,
  made unique with a suffix when two folders hold the same filename),
  and there is no way back from it to a file, which is what any caller
  feeding part of a corpus into the next stage needs.

- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)’s
  summary gains `document_id` and `duplicate_of`. A `store` written by
  0.3.0 still resumes; its rows have neither, and both are filled with
  `NA` rather than being invented.

- A field a document does not report comes back `NA` with `status`
  `"ok"`, not `"failed"`. “Not reported” is a finding; the `status`
  column is what separates it from a document that was never read.

## Version 0.3.0 (readgpt)

Two additions, one theme: the model call is the only part of this
package that costs money or fails to repeat itself, and neither of those
had to be true twice.

### New

- **A response cache.** `gr_cache()` stores each successful model
  response, keyed on the exact request, and `gr_cache_client()` attaches
  it to any client. A repeated request is free and byte-identical, so
  iterating on a prompt, resuming after a crash, or re-running an
  analysis whose last step changed no longer re-bills every earlier
  call. The key covers the messages, model, output cap, temperature,
  JSON schema, API shape and base URL, and nothing else, because nothing
  else reaches the model. Failures are never cached: a rate limit or a
  refusal is a property of the moment, and storing one would make a blip
  permanent. `gr_cache_stats()` and `gr_cache_clear()` report on and
  empty a cache.

  The default directory is under
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html), so a cache costs
  nothing and disappears with the session; set
  `gr_options(cache_dir = ...)` to keep entries across sessions and make
  a long run resumable.

- **Quoted evidence is checked against the document.** `ans$evidence` is
  what an answer rests on, and for most readers those spans are verbatim
  chunk text, true because the package put them there. For `skim` they
  are what the model wrote when asked to extract the relevant passages:
  *presented* as quotations, with nothing checking that they were.

  Now they are checked, on every run. A span that is not in the chunk it
  is attributed to sets `notes$unverified_evidence` and makes the answer
  `partial`, like any other degradation.
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  reports the detail: `chunk_id`, `kind`, `verified`, `match` and the
  span.

  The comparison is forgiving about typography and unforgiving about
  content. Whitespace, curly quotes, dashes, case and the punctuation a
  model wraps a quotation in are folded away, because none of that is
  fabrication and flagging it would make `partial` mean nothing. A
  changed number is not folded away. Below an exact match, `match` is
  the fraction of the span carried by its longest consecutive run in the
  source. It is a run measure rather than word overlap, because overlap
  cannot tell a quotation from a paraphrase built out of the same
  vocabulary, which is the whole distinction.

  Citations are checked too, for every reader: an answer citing a chunk
  that was never sent to it sets `notes$cited_unknown` and is `partial`.
  A fabricated citation is more convincing than a fabricated answer,
  because it looks like the thing that would let you check.

  Both checks are local string operations on text already in hand. They
  cost nothing, so there is no option to turn them off.

- **A vignette**, `vignette("readgpt")`. It walks through the three axes
  and the decision each one represents, then through comparing recipes,
  the cost rails, caching, replay and reading a corpus. It builds
  against `gr_mock_client()` with `gr_options(embedder = "lexical")`, so
  it compiles offline, deterministically and with no API key, on your
  machine and on CRAN’s alike.

- **`mmr` and `context_order` on the read spec**, both off by default.

  `mmr` below 1 selects chunks by maximal marginal relevance (relevance
  traded against redundancy with what is already selected), so three
  paragraphs saying the same thing do not take all three top-k slots and
  pay for each other. It costs nothing, the vectors are already
  computed, and it applies to `retrieve` and `iterative`. `mmr = 1` is
  exactly top-k, bit for bit.

  `context_order` decides where the selected chunks sit in the prompt:
  `"relevance"` (default), `"document"`, or `"edges"`, which puts the
  strongest first and second-strongest last and buries the weakest in
  the middle, because transformers attend measurably better to the
  beginning and end of a long context than to its middle. Selection is
  unaffected: this is placement only, for `retrieve` and `rerank`. It is
  not the primacy/recency effect it resembles: those come from rehearsal
  and interference in human memory, which a transformer does not have.

- **An embedder registry.**
  [`gr_register_embedder()`](https://elkronos.github.io/harnessr/reference/gr_register_embedder.md)
  and
  [`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md)
  make embedding the sixth registry, alongside extractors, cleaners,
  segmenters, readers and models. It was the one axis that was a chain
  of [`inherits()`](https://rdrr.io/r/base/class.html) branches, so
  adding a local model meant editing the package and there was no way to
  ask what was available. `gr_options(embedder = )` switches every part
  of the package that embeds; two built-ins are registered, `"api"` and
  `"lexical"`.

  The registry carries something a branch cannot: whether an embedder is
  **deterministic**. That closes the replay gap. A replay now reproduces
  a run’s chunk ranking exactly when the recording used a deterministic
  embedder *and* the replay uses the same one. Both conditions are
  checked against the embedder the trace recorded. Determinism alone is
  not enough: replaying an API-embedded run with a deterministic local
  embedder would compute vectors the original never saw while reporting
  itself exact.

  The embedding cache key now includes the embedder. Without it,
  switching embedders returned the previous one’s vectors for the same
  text and model: two vector spaces silently mixed in one matrix, and a
  cosine similarity across them means nothing.

- **One question, many documents.**
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  runs one recipe over a vector of files, or a directory expanded by the
  extractor registry, and returns one row per document: `answer`,
  `not_found`, `partial`, `chunks_used`, `calls`, `cached`, tokens,
  `cost_usd`, `seconds`, `status` and `error`. It is the counterpart to
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
  which runs several recipes over one document.

  It does four things a loop does not. One unreadable document costs one
  row rather than the run. Budgets are per document (each gets its own
  trace, so `max_calls` applies as if it had been read alone and one
  enormous file cannot starve the rest), under an optional corpus-wide
  `max_total_usd` ceiling, past which documents are marked `"skipped"`
  rather than quietly dropped. A `store =` directory makes a run
  resumable: each result is written as it completes and restored later,
  keyed on the document’s path, size and mtime, the question, the whole
  pipeline and the model, so an edited document is a new job and not a
  stale hit. And every document’s cost is recorded.

- **`gr_trace_cost()`** prices a run using each step’s own model and
  counts only the calls that were issued. A call served from a cache or
  a replay spent nothing however large its prompt was. One row per
  model; an unpriced model contributes `NA` rather than zero, so a total
  cannot quietly omit it. This is the missing half of the `cached`
  accounting added alongside the cache: token totals describe a run’s
  shape, and this describes its bill.

- **A swappable transport.** `gr_backend_client()` makes any function of
  `(messages, params)` the model transport, and `gr_ellmer_client()`
  plugs in an `ellmer` chat, so Anthropic, Google, Bedrock, Azure,
  Ollama and Hugging Face work with every reading strategy here. Nothing
  about ingesting, segmenting or reading a document depends on one HTTP
  dialect, and the package should not be reimplementing a transport
  layer R already has. Everything built around the call is unchanged:
  context budgeting, cost and call rails, provenance, traces, caching,
  replay and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md).

  Backends may also supply an embedding function; without one, readers
  that embed fall back to lexical vectors and warn
  (`gr_backend_no_embeddings`). A supplied embedder is checked for one
  row per input before its output reaches the ranking maths. A
  wrong-shaped matrix would associate every chunk with another chunk’s
  vector and the answer would look fine.

  Two ellmer limits are documented rather than papered over: sampling
  parameters belong to the chat object, so a per-call `temperature` is
  ignored and warned about once (`gr_ellmer_temperature`); and each call
  runs against a fresh deep clone with its turns cleared, so no history
  leaks between chunks and the caller’s chat is never mutated.

- **Reproducible replay.** `gr_trace_save()` writes a run’s trace to a
  file and `gr_replay_client()` answers from it, so a recorded run can
  be re-run exactly by someone with no API key and no budget. A trace
  already held every prompt and every response; it was write-only. Now a
  published result is something a reader can check rather than trust,
  and a bug report can be a re-runnable recording instead of a
  description.

  A prompt with no recorded response raises `gr_replay_miss` rather than
  inventing an answer. Silent divergence would produce a result that
  looks like the original and is not. Embeddings are not model calls and
  are not recorded, so `retrieve` and the `semantic` segmenter fall back
  to lexical vectors under replay and warn (`gr_replay_no_embeddings`).

- **Cached calls are accounted separately.** `gr_trace` gains a `cached`
  counter, and `gr_trace_summary()` a `cached` column, so
  `calls - cached` is what a run actually paid for. `gr_result` gains
  `$cached`. Without this a fully cached run reported the same token
  totals as a fully paid one and `gr_estimate_cost()` quietly overstated
  the bill.

### Fixes

- `gr_cache_clear()` was two different functions. An internal helper of
  that name in `R/core-state.R` cleared the in-memory document and
  embedding caches, and R collates that file after `R/core-cache.R`, so
  the internal definition silently replaced the exported one. The
  package would have shipped the wrong implementation under the right
  documentation. The internal helper is now
  [`gr_flush_caches()`](https://elkronos.github.io/harnessr/reference/gr_flush_caches.md),
  and a test asserts the shadowing has not returned.

- **A trace could not survive being written to a file.** `jsonlite`
  escapes bytes it cannot interpret in the *current locale*, so an
  unmarked string holding UTF-8 bytes came out of
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  as the literal text `"caf<c3><a9>"` on any machine whose locale is not
  UTF-8. The bytes were always right; nothing had told R what they were.
  `trace_record()` now labels prompt, response and error text with
  `mark_utf8()`, which labels and converts nothing, never
  [`enc2utf8()`](https://rdrr.io/r/base/Encoding.html), which corrupts
  valid UTF-8 in exactly this situation. This was present in 0.2.0 and
  is the same defect class as the locale-dependent tokenizer fixed
  there: correct bytes, absent label, one locale in the test matrix.

- **`gr_result$text` is now always labelled.** An unlabelled response
  was at the mercy of the session locale the moment anything serialised,
  compared or counted characters in it, so two runs that produced
  identical bytes could compare unequal. Both cache and replay keys
  normalise text the same way, which is what lets a saved trace replay
  on a different machine.

- **A missing or unusable setting falls back to its documented
  default**, rather than to whichever end of its range happens to be the
  lower bound. `gr_read_spec(max_answer_tokens = NA)` used to give 16,
  truncating every answer, and `top_k = NA` gave 1, because `clamp()`
  maps an unusable value to `lo`. That is right for a bound and wrong
  for a setting. Applies to `mmr`, `top_k`, the three token caps,
  `rerank_candidates`, `rerank_min_score`, `fan_in`, `max_levels`,
  `max_rounds` and the segmenter’s `max_tokens`, and to anything
  unusable, not only `NA`.

- **An embedding that *fell back* now sets `partial`.** The
  documentation says to check `partial` before trusting an answer and
  lists a lexical fallback as a degradation; it was recorded in `$notes`
  but not in the one flag readers are told to look at. A fallback is a
  degradation, and `gr_options(embedder = "lexical")` is a choice. The
  two are now distinguished, and only the first sets the flag.

- **A citation of a chunk that was sent but did not contribute is no
  longer reported as a fabrication.** `notes$cited_unknown` compared
  citations against `chunks_used`, which for a per-chunk reader holds
  only the chunks that *answered*, so a model faithfully citing a chunk
  that had replied “not in this excerpt” was flagged as inventing it,
  and the answer was silently downgraded to `partial`. A false positive
  in a hallucination check is the one place a false positive is least
  affordable.

- **`context_order = "document"` was a silent no-op below three
  chunks**, the common case for a top-k reader. Only `"edges"` needs a
  middle to bury the weakest chunk in.

- **Warnings raised while evaluating a setting were silently
  swallowed.** `clamp()` did `x <- suppressWarnings(as.numeric(x))`, and
  `x` arrives as a promise, so forcing it inside
  [`suppressWarnings()`](https://rdrr.io/r/base/warning.html) discarded
  everything raised while *evaluating the argument*, not merely the
  coercion warning that call exists to quiet. Every `clamp(f(...))` in
  the package lost `f()`’s warnings, across
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  and
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md).
  The argument is now forced first. Present in 0.2.0.

- **`gr_options()` did not compose with
  [`on.exit()`](https://rdrr.io/r/base/on.exit.html), which is the one
  thing its documentation promised.** The “old” value it returns was
  built with [`modifyList()`](https://rdrr.io/r/utils/modifyList.html),
  which deletes a key whose value is `NULL`, so once an option had been
  *stored* as `NULL`, which is exactly what restoring a saved list does
  for `temperature`, `max_cost_usd`, `cache_dir` and `embedder`, the
  returned name came back as `NA` and the next `gr_options(old)` failed
  with “Unknown option(s): NA”. The second use of the documented
  pattern, in a function already fixed once for this same `NULL` trap in
  its setter.

- `ensemble` combined its members’ evidence with a plain
  [`rbind()`](https://rdrr.io/r/base/cbind.html), which requires every
  member to produce the same columns. It does not (only readers whose
  evidence is model-written carry verification columns), so an ensemble
  of `skim` and `map_reduce` failed with “numbers of columns of
  arguments do not match” the moment verification was added. Evidence
  tables are now unioned.

- `gr_call()` had two exits, each recording its own trace entry.
  Anything that needed to sit between a request and its response had to
  be written twice and kept in step by hand. It now dispatches once and
  records once, and the normalisation that enforces the `gr_result`
  invariants on whatever a handler returned is shared by the mock and
  backend paths rather than duplicated.

### Behaviour changes

- `gr_trace_summary()` returns an extra `cached` column, between `calls`
  and `steps`. Code that indexes its result by position rather than by
  name will need updating.

- `min_score` is applied to `retrieve` *before* selection rather than
  after. Applied after, a chunk below the floor could displace one above
  it in the top-k and then be dropped, quietly returning fewer chunks
  than `top_k` asked for and giving no way to see why. A run with a
  finite `min_score` may now use more chunks than it did.

## Version 0.2.0 (readgpt)

A rewrite. The package is now a proper R package with three independent,
registry-based axes (**ingest**, **segment**, **read**) instead of five
entangled “modes”. Old entry points still work and warn once.

### Why the rewrite

The five reading modes were not five methodologies. `Chunked` and
`Semantic` called the same function with the same arguments on the same
chunk object and returned byte-identical answers while billing twice;
`MultiPass` re-ran two of the others verbatim; `Hierarchical` was
single-level map-reduce that overflowed the context window past roughly
32 chunks. The “semantic” ordering came from
`set.seed(nchar(text)); runif(768)`, so the embedding was a function of
string length alone and two 48-character strings scored a cosine
similarity of 1.0.

Distinctness is now a property the package can **check**. Every reader
declares a traversal signature (`select|calls|state`), and
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
refuses to bill you twice for two recipes that resolve to the same work.

### New

- **Three axes, each a registry.** 6 extractors, 14 individually
  toggleable cleaners, 9 segmenters and 9 readers, in any combination.
  [`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
  binds one of each;
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  runs one;
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  runs several over one document and reports how they differ.
- **A public extension API.**
  [`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md),
  [`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
  [`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md),
  [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  and `gr_register_model()`, with
  [`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)
  and
  [`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
  to build what a custom segmenter or reader must return. Additions get
  the same token-cap enforcement, provenance handling, cost caps and
  reporting as the built-ins.
- **Overlap and minimum chunk size**, on every segmenter. The previous
  release had neither, so an answer straddling a boundary was lost by
  both chunks.
- **Provenance.** Extraction returns blocks carrying page, section and
  block id, and that survives cleaning and chunking, so `ans$evidence`
  can point back at where an answer came from.
- **A run trace.** One trace per run records every prompt, response,
  token count and local step, so the trace always explains the answer
  next to it. The previous Shiny app ran the pipeline twice per question
  and displayed the reasoning of a *different* generation.
- **Pre-flight cost and call caps**, checked before the first request:
  `gr_options(max_cost_usd =, max_calls =)`.
- **A pluggable, script-aware tokenizer**, biased to over-count, with an
  exact `tiktoken` backend when reticulate and Python `tiktoken` are
  available.
- **A data-driven model registry** with explicit match precedence and an
  `as_of` stamp, extensible with `gr_register_model()` for compatible
  endpoints.
- **[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md)**,
  so you can compare chunkings for free before spending anything on
  reading.

### Behaviour changes that will alter results

Three are deliberate. If you need the old behaviour for comparison, the
`"legacy"` recipe reproduces it.

- `mode` no longer defaults to running all five modes.
  `answer_question(f, q)` ran 41 API calls; it now runs one pipeline.
- Modes no longer share a chunk object, so selecting a second one cannot
  change the first one’s answer.
- **Digits are no longer stripped from documents by default.**
  `remove_numbers` was `TRUE` and unreachable from the public entry
  point, so every figure, date and percentage was deleted before the
  model saw the document.

### Deprecated

`answer_question()`, `parse_text()`, `gpt_read_chunked()`,
`gpt_read_retrieval()`, `gpt_read_hierarchical()` and
`gpt_read_multipass()` still work and warn once per session. Each help
page names its replacement.

### Fixes

Too many to list individually; `REVIEW.md` documents each with a
reproduction. The ones most likely to have affected real runs:

- An unrecognised model id produced a **negative** token budget, which
  turned a 10,000-word document into roughly 10,001 API calls and fed it
  to the model backwards. `gr_budget()` is now the single arithmetic
  chokepoint and cannot return a non-positive value; it raises an
  actionable error instead.
- `grepl("gpt-4", model)` matched `gpt-4o`, treating a 128k-context
  model as 8k and over-chunking by ~26x.
- The boilerplate filters were dead code: digit removal ran before the
  page/figure patterns that need digits to match. Cleaning steps are now
  staged so structure-aware steps always precede destructive ones.
- The reference-section cleaner deleted a body sentence and kept the
  whole bibliography.
- The ingestion cache key was the file path alone, so the first settings
  used in a session won for the rest of it, which made fine-grained
  control, the point of the package, unreachable.
- A failed API call was spliced into the next prompt as the literal
  string `"NULL"`; an empty completion crashed every mode.
- `refine = TRUE` could never work: it called a function that was not
  defined anywhere in the repository.
- The Shiny app stored the API key process-wide, so two browser sessions
  in one R process billed each other, and exposed the entire filesystem
  to the browser.
- **The same document produced different results on different
  machines.** [`enc2utf8()`](https://rdrr.io/r/base/Encoding.html)
  treats an *unmarked* string as native, so in a non-UTF-8 locale it
  re-encoded bytes that were already valid UTF-8. Downstream, the
  ligature and smart-quote cleaners stopped matching and
  [`utf8ToInt()`](https://rdrr.io/r/base/utf8Conversion.html) fell back
  to counting bytes, charging a one-codepoint character as three, a 50%
  token swing on the affected line. Token counts, chunk boundaries,
  budgets and cost estimates all varied with the locale R happened to
  start in. Text is now labelled before any conversion, and a test
  asserts that ingestion and segmentation are byte-identical under a C
  locale.
- [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  and
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  called [`basename()`](https://rdrr.io/r/base/basename.html) on
  whatever was passed as `source`. Raw document text is a length-1
  character vector, so the whole document went to
  [`basename()`](https://rdrr.io/r/base/basename.html), which is bounded
  by `PATH_MAX` and warns past it on macOS (1024 bytes, so most
  documents), and which put a mangled fragment of the document into the
  trace where the filename belongs.

### Testing

627 tests, all offline against a recording mock client, plus GitHub
Actions running `R CMD check` on three platforms and a fast suite that
also executes every README code block and diffs its documented output
against real output.
