# Run an experiment: arms x tasks x seeds, resumable

Runs every arm on every task once per seed, through `runner`, and writes
each finished run as one line of `results.jsonl` in `dir`. Run it again
with the same `dir` and it skips the runs already written, so an
interrupted experiment picks up where it stopped and no run is recorded
twice.

## Usage

``` r
hr_experiment(
  arms,
  tasks,
  runner,
  dir,
  seeds = 1:5,
  max_usd = NULL,
  run_usd = NULL,
  workers = 1L,
  worker_setup = NULL,
  reruns = NULL,
  tasks_changed = c("error", "warning", "ignore"),
  interrupted = c("count", "ignore"),
  changed = c("error", "warning", "allow"),
  arm_order = c("given", "rotate"),
  contrasts = NULL
)

# S3 method for class 'hr_experiment'
print(x, ...)
```

## Arguments

- arms:

  A named list of arm configurations, each passed to `runner` as it is:
  an
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  (hashed with
  [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md),
  and with the code of any tool its `tools.extra` names and the texts of
  a prompt set of your own), an
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  (by its own `hash`) or any other value (hashed with its content).
  Names that differ only in case are refused, for arms and for tasks,
  since macOS and Windows would give them one run folder; an experiment
  that already has both warns instead (class `hr_experiment_case`). An
  arm or a task that is a plain list may name each of its fields once:
  `c(base, list(effort = "high"))` holds `effort` twice when `base` has
  it, and only the first would be read. Use
  [`utils::modifyList()`](https://rdrr.io/r/utils/modifyList.html). In a
  folder that already has an experiment it warns instead (class
  `hr_experiment_repeats`).

- tasks:

  A list of tasks, each passed to `runner` as it is. Their ids are the
  list's names or each task's `id`; a task's `cluster`, when it has one,
  groups related tasks for the report, and defaults to its id. It is one
  string, or a number or factor, which is recorded as text; its `tags`,
  a character vector, label it for
  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
  which reports tagged tasks apart. A tag with a `;` in it is refused,
  since the results join a task's tags with one; in a folder that
  already has an experiment it warns instead (class
  `hr_experiment_tags`). Its `family`, `size` and `split`, one value
  each, are recorded too. An earlier version left out any of these
  fields that was not text; when such a folder is resumed,
  `experiment.json` keeps the value and the earlier runs of the task are
  read with it.

- runner:

  A function `(arm, task, seed, run_dir)` that does one run and returns
  a list with at least `correct`. Each single value in it becomes a
  column by its name; one without a name is left out, with a warning
  (class `hr_experiment_unnamed`).

- dir:

  The experiment's folder, created when missing.

- seeds:

  The seeds: whole numbers, one run of each arm on each task per seed. A
  seed is passed to the runner and recorded, and it labels a repeat; it
  does not make a model's reply the same twice. Providers sample, so
  repeats of a run can differ, and that spread is what several seeds
  measure.

- max_usd:

  The budget for the whole experiment in US dollars, or `NULL` for none.

- run_usd:

  The most one run may cost in US dollars, or `NULL`. Give several,
  named by task id with one for every task, when the runs of some tasks
  may cost more than those of others: each run is then held at the
  figure of its task. It may change on a restart, for the runs made from
  then on: earlier runs of unknown cost keep the figure they were made
  under; see above.

- workers:

  Runs at a time, 1 to 4.

- worker_setup:

  A function with no arguments run once on each worker before its first
  run, or `NULL`. Used only when `workers` is above 1. It cannot turn
  off `offline_only` when this session has it on.

- reruns:

  Names of arms meant to repeat an earlier arm with the same hash, to
  measure rerun noise, or `NULL`.

- tasks_changed:

  What to do when a task has other content than the task of the same id
  had when the experiment first ran it: `"error"` (the default) refuses
  with class `hr_experiment_changed`, `"warning"` warns with class
  `hr_experiment_task_changed` and goes on, `"ignore"` does not check.
  The hash first recorded is kept in each case.

- interrupted:

  What to do with the spend of a run an earlier call left unfinished:
  `"count"` (the default) counts it toward the budget, `"ignore"` does
  not. See above.

- changed:

  What to do when the runner's details, the harnessr version or a
  session option differs from what the runs already written used:
  `"error"` (the default) refuses with class `hr_experiment_changed`,
  `"warning"` warns with class `hr_experiment_setup_changed` and goes
  on, `"allow"` goes on. The change is written to `experiment.json` in
  each case that goes on, and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  notes it.

- arm_order:

  `"given"` (the default) runs the arms in the order they are listed on
  every task; `"rotate"` starts each task and seed with the next arm, so
  that a provider that slows down or changes during the study does not
  always meet the same arm first.

- contrasts:

  An
  [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  or a list of them: the comparisons the study is run for. They are
  written to `experiment.json` with the time, and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  says which comparisons were registered, and which only after results
  existed. A registered contrast does not change: another `margin`,
  `confirmatory` or `cost_test` for it is refused, with class
  `hr_experiment_changed`.

- x:

  An `hr_experiment`.

- ...:

  Ignored.

## Value

An object of class `hr_experiment`: the data frame
[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
returns, with the attributes `dir`, `stopped` (`"done"` or `"budget"`),
`not_started` (the runs the budget left out, as `arm`, `task` and
`seed`), `spent_usd` (what the budget counted), `spend_unknown` (how
many runs did not say what they cost) and `interrupted` (the interrupted
attempts the budget counted, as `arm`, `task`, `seed` and `spent_usd`).

## Details

**Order.** Runs go seed by seed, task by task, and within a task arm by
arm, so at any moment every arm has had the same tasks, give or take
one. A budget that runs out therefore stops all arms at the same place,
and
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
keeps only the task and seed pairs every arm finished: the arms are
compared on the same work.

**Budget.** `max_usd` caps the whole experiment, runs already written
included. A run starts only while the spend so far plus `run_usd` (the
most one run may cost, such as the per-run cap of its configuration)
stays within `max_usd`; without `run_usd` a run starts while anything is
left. When the budget stops the experiment, the result says so and lists
the runs not started. The runs themselves are held to their own caps by
the runner.

**A run that does not say what it cost.** A run whose `spent_usd` is
`NA` or negative (an unpriced model, say), or more than one value, has
an unknown cost. It is written with `spent_usd` `NA`, and the budget
counts it as `run_usd`, the most it can have cost. With `max_usd` set
and no `run_usd` there is no such bound, so the experiment stops there,
as it does when the budget runs out, and starts no run until `run_usd`
is given. Without `max_usd` it counts as 0. Each case warns (class
`hr_experiment_unknown_spend`), the `spend_unknown` attribute counts
such runs, and a restart counts the runs already written by the same
rule. Each counts as the `run_usd` of the call that made it, which
`experiment.json` keeps, so a lower or higher `run_usd` on a restart
holds for the new runs alone. A run made without a `run_usd` counts as
the first one given later, or as the largest given before when that is
more. In a folder an earlier version of harnessr wrote, the runs already
there count as the largest `run_usd` it recorded or is given at the
restart. An interrupted run follows the same rule; one that does not say
its `run_usd` counts as the largest the folder was ever given. A run
that returns no `spent_usd` at all is taken to have cost nothing.

**Workers.** With `workers` above 1, runs go to that many worker R
sessions at a time, and this process writes each finished batch. A batch
holds as many runs, up to `workers`, as fit the budget at `run_usd`
each. When not even one fits, the experiment stops. Without `run_usd`, a
budgeted experiment runs one at a time. A run that goes alone goes to a
worker too. On a laptop use 2; more than 4 is refused.

The workers are new R sessions (a socket cluster), not forks of this
one: on macOS a forked R process that makes an HTTPS request aborts, so
forked runs could not reach a model there. Each worker loads the
installed harnessr, and `runner` and everything it refers to are sent to
it, and it looks for packages where this session does
([`.libPaths()`](https://rdrr.io/r/base/libPaths.html)); what this
session set up some other way (a model registered with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
most
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md))
is not. Give `worker_setup`, a function with no arguments, to set that
up: it runs once on each worker before its first run. A worker that dies
has its runs recorded as errors and is replaced.

The functions and values of your workspace that `runner`, the arms, the
tasks and `worker_setup` name are sent too, with those their own code
names, and the attached packages they use are attached there. They are
found by name, so an object of the workspace that shares its name with a
variable of theirs goes along. They are in place before `worker_setup`,
which may put something else there. A helper that is only named in text,
as in `get("helper")`, is not found: define it in `worker_setup`.

Two kinds of
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
do reach the workers. When `offline_only` is on in this session, it is
on in each worker, during `worker_setup` and after it, so the setup
cannot turn it off. A spending limit stricter here than its default is
set before `worker_setup` runs: a lower `max_cost_usd` or `max_calls`,
any `max_tokens_total`, `max_output_tokens` or `allowed_models`, and
`allow_unpriced = FALSE`. `worker_setup` may still set another limit on
purpose. A limit raised or removed here is not sent, so a worker keeps
the default; raise it in `worker_setup`.

**What a run records.** `runner(arm, task, seed, run_dir)` does one run
in its own empty folder `run_dir` and returns a list. `correct` (`TRUE`,
`FALSE`, or `NA` when the task cannot be scored) is required, and a
`correct` that is none of these (several values, or a string such as
`"pass"`) records the run as an error; numbers and strings among
`status`, `stop_reason`, `spent_usd`, `steps`, `calls`, `tokens_in`,
`tokens_out`, `tokens_cached`, `tokens_reasoning`, `rounds`, `denials`,
`patch_lines`, `compactions`, `refusals` and `cap_hit` are kept, and so
is any other single value whose name is not one of the fields each line
holds. A time difference is kept in seconds, and a value of a class of
your own without its class. A field given twice with different values
records the run as an error, at the largest `spent_usd` given. `seconds`
is one of those: it is the time the call of `runner` took by the clock,
whatever the runner returns under that name. Return a time of your own
under another name, such as `model_seconds`. A runner that raises an
error records the run as `status = "error"`, `correct = FALSE`, with the
message. Each line also holds the arm, its hash, the task, its cluster,
the seed, the run folder and the times, and the task's tags when it has
any.

**A run that ended in an error is finished.** Like a run a cap stopped,
it is written to `results.jsonl` and kept, and calling the experiment
again in the same folder does not repeat it. Only runs that were
interrupted or never started are made then. To make such runs again, run
the experiment in a new `dir`, which makes, and pays for, every run
again.

**Spend of a run that fails.** A run that raises an error, or whose
worker dies, has no result to report its cost. A runner that writes its
running spend in US dollars, one number, to `spent_usd.txt` in `run_dir`
as it goes has that amount counted. A missing file counts as zero for a
caught error, and means unknown spend for a worker that died: nobody
knows what its run did. An existing file that reports `NA` or has no
usable amount means unknown spend. The same budget rules apply as when
the runner returns an unknown cost.

**An interrupted run.** Each attempt gets an ID in `.experiment-pending`
before the runner starts. On restart, the experiment counts unfinished
attempts even when you select different arms, tasks or seeds. A saved
worker record takes priority over `spent_usd.txt`. A missing or unusable
amount means unknown cost. The experiment writes each interruption once
to `interrupted.jsonl` before removing its run folder. The `interrupted`
attribute lists the counted attempts. `interrupted = "ignore"` excludes
their costs on this call. Retrying a run in that mode discards its
pending attempt.

Older versions left only the run folder. For an older interrupted
experiment, resume once with the original arms, tasks and seeds to count
those folders before changing the selection.

Use one coordinator per experiment directory. A second call stops while
the first holds `.experiment-writer`. This does not limit the number of
workers in that call. After a process exits unexpectedly, the package
can check a previous owner's process ID on the same Unix host. Otherwise
verify that the earlier process and its workers have stopped before
removing the stale writer claim. Recovery of an unfinished parallel
attempt requires a worker exit check on the original Unix host.
Reconcile those attempts there before moving the experiment. Where
worker exit cannot be verified, recovery stops with `hr_experiment_busy`
and keeps the attempt files.

**A worker that dies.** The runs of the other workers of its batch go on
to their end and are written with their own results; only the run of the
worker that died is recorded as an error. Elsewhere than on Unix the
runs still going when the worker died are recorded as errors too.

**File inputs.** A task may carry an `hr_input_md5` attribute, one named
character string. Its name identifies the task field holding a file path
and its value is the file's MD5 checksum at task creation. Before
writing the manifest or running any tasks, the experiment checks each
distinct path once. A missing or changed input raises
`hr_experiment_changed`. Rebuild the tasks first. `tasks_changed`
controls comparison with the earlier manifest. The automatic task hash
includes this checksum. If you supply a hash, include the checksum in
it. Custom runners that read a file later must account for edits during
the experiment.

**What may not change.** The first run writes `experiment.json` with
each arm's hash, the tasks and each task's hash. A restart whose arm of
the same name has another hash is refused (class
`hr_experiment_changed`): its runs would mix two configurations under
one name. A restart whose task of the same id has other content is
refused the same way: arms run before and after the change would be
paired as if they had done the same work. `tasks_changed` turns that
refusal into a warning or switches the check off, for tasks that hold
something that differs from one session to the next without changing the
work, such as a temporary path. A task is hashed by its content, with a
function in it as its code; a task that has a `hash`, one non-blank
string, is recorded under that instead, so a task can say for itself
what makes it the same task. Values a function in a task has captured,
the contents of an environment, and other attributes are not part of the
hash. Give the task a `hash` when those matter. The hash goes by R's
types, so `1L` and `1` are different content. An experiment started
before task hashes were kept has them recorded at its next call and
checked from then on. Adding arms, tasks or seeds is allowed.

An arm that is neither an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
nor an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md) is
hashed with its content. A function in it that another function made is
hashed as its code and the values that code reads, so it is the same arm
in another session. Of a function or an environment among those values
only the code, or nothing, counts: use
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
with a `version`, when that matters.

**What ran.** `experiment.json` also holds what else a result rests on:
the settings of each
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
arm that differ from its profile, the runner's details, the budget, the
reruns, the harnessr and R versions, and the session options that are
not at their defaults. No key or header value is written: in the
runner's details an entry named as headers is recorded by their names,
and `<masked>` stands for text whose name ends in key, token, secret,
password, authorization or credential, and for what
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)'s
`mask_secrets` would mask. A change of a masked value is therefore not
seen. A restart with other runner details, another harnessr version or
another such option is refused, since its runs would mix two setups
under one name; `changed` relaxes this. Limits of the session and the
experiment's own budget are recorded and may change. A folder with no
finished run, or one an earlier version started, takes the setup of the
next call.

A runner says what it runs in a `details` attribute, a named list; those
of
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
and the coding agent carry one. A client in it is recorded by its model,
API and host, and by a hash of its `extra_body` when it has one. A
runner without details is not checked.

**Arms that repeat another.** Two arms with the same hash run the same
configuration, so a difference between them is rerun noise. That is
refused (class `hr_experiment_duplicate_arm`) unless the later arm is
named in `reruns`, and an arm named in `reruns` must repeat an earlier
one.

## See also

[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Running an experiment"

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
tasks <- list(t1 = list(answer = 2), t2 = list(answer = 3), t3 = list(answer = 4))
arms <- list(plain = list(bonus = 0), bonus = list(bonus = 1))
runner <- function(arm, task, seed, run_dir) {
  guess <- task$answer + arm$bonus * (seed %% 2)
  list(correct = guess == task$answer, spent_usd = 0.01, steps = 3L)
}
dir <- tempfile("exp-")
ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:2)
ex[, c("arm", "task", "seed", "correct")]
#>      arm task seed correct
#> 1  plain   t1    1    TRUE
#> 2  bonus   t1    1   FALSE
#> 3  plain   t2    1    TRUE
#> 4  bonus   t2    1   FALSE
#> 5  plain   t3    1    TRUE
#> 6  bonus   t3    1   FALSE
#> 7  plain   t1    2    TRUE
#> 8  bonus   t1    2    TRUE
#> 9  plain   t2    2    TRUE
#> 10 bonus   t2    2    TRUE
#> 11 plain   t3    2    TRUE
#> 12 bonus   t3    2    TRUE
# A second call skips what is written.
nrow(hr_experiment(arms, tasks, runner, dir, seeds = 1:2))
#> [1] 12
```
