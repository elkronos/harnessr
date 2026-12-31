# Version 0.9

## harnessr 0.9.0

### In short

- New: follow or stop a run from outside
  ([`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md),
  [`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)),
  the cost of a study before you run it
  ([`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)),
  screening by title and abstract, and options that let a rule or a
  model take a step that waits for a person. All of those options are
  off until you turn them on.
- Four defaults changed:
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  reads unclear records too, a batch of documents stops at 25 US
  dollars,
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  needs a `run_dir`, and two sentences of the coding agent’s prompt are
  new. “Changed defaults” below has each with how to get the old
  behaviour.
- When you upgrade: “From harnessr 0.8.0” in
  [`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
  lists what to change in your code.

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
