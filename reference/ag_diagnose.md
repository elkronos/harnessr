# Diagnose finished runs

`ag_diagnose()` reads every run folder under `path` (each folder holding
a `result.json` and the `trace.json` of
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md))
and reports what went wrong inside them, and where the steps, the time
and the tokens went. It is for finding faults in a task, a tool or the
harness, the kind that stays hidden in a pass rate: a test command that
never ran, a path the tools kept refusing, a rule that denied useful
work. It writes nothing.

## Usage

``` r
ag_diagnose(path)
```

## Arguments

- path:

  A run folder, or a folder of run folders at any depth.

## Value

An object of class `ag_diagnosis`, a list with:

- `runs`:

  One row per run: `run_dir`, `task`, `status`, `stop_reason`, `steps`
  (model requests), `usd`, `seconds`, `model_s` and `tool_s` (seconds
  waiting on the model and on tool calls), `test_s` (the part of
  `tool_s` spent in `run_tests` calls the model made; the test gate's
  own runs are not in it), `tokens_in`, `tokens_out`, `tokens_cached`,
  `tokens_cache_write`, `tool_calls`, `tool_errors`, `denials`,
  `put_backs`, `test_runs`, `tests_unrun`, `compactions`,
  `cache_rewrites`, `tokens_rewritten` and `repeat_views` (views of the
  same lines of a file no call had changed since; a shell command may
  change any file, so one resets the count, as does an edit whose
  request is not on the trace; a view whose request is not there is not
  counted), `gate_runs` (test runs the harness made itself and recorded:
  the baseline, each round of the test gate and the hidden tests; these
  decide the result and are in neither `test_runs` nor `tool_calls`),
  `gate_s` (their seconds; `NA` when the trace did not time them, and
  then that time is in none of the columns above) and `trace_read`
  (`FALSE` when `trace.json` is missing or a trace file could not be
  read; the counts read from the trace are then missing or short, and
  `findings` says so).

- `issues`:

  One row per problem: `run_dir`, `task`, `step`, `tool`, `kind`, `what`
  and `detail`.

- `findings`:

  A character vector: what stands out, in words.

- `modules`:

  [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
  for each run, one row per carded module and trace segment (`segment` 0
  is the first, then each resume), with `run_dir`: how often each module
  fired.

- `fill`:

  One row per run: `requests` (the agent's model requests), `max_tokens`
  (its `context.max_tokens`), `fill_max`, the largest share of it a
  request's prompt filled, and `share_over_half`, the share of requests
  past half. `NA` when the cap is off or no request recorded its tokens.

- `duplicate_share`:

  One row per run: `results` (tool results), their `tokens`,
  `duplicate_tokens` (the tokens of results whose text, white space
  aside, an earlier result in the run had) and `duplicate_share`.

## Details

Each problem is one row of `issues`, with the run, the step, the tool
and the first line of what the run was told:

- `tool_error`:

  A tool call that came back with an error; `what` is its kind, such as
  `path_escape` or `no_match`.

- `denied`:

  A call the policy denied; `what` is the rule.

- `put_back`:

  Protected files a call changed, put back after it; `what` is `counted`
  when the change counted as a denial, `not_counted` when it did not (a
  test run's leftovers), and `unknown` for a trace too old to say.

- `tests_unrun`:

  A test run that could not run the tests, such as one that found no
  test files; the model saw no result.

- `cache_rewrite`:

  A model request whose prompt cache was mostly lost, so the prompt was
  written to the cache again; `what` is `after_compaction` when a
  compaction came since the request before it, and `other` when none
  did.

The prompt cache is followed through the run's own requests only: those
labelled `"agent.step.<n>"` when the trace has any, and otherwise every
request but a summariser's. A request made on the side, such as the one
a summary strategy makes (`"context.summary"`), has a different prompt,
and a request that failed or recorded no cache figures says nothing
about the cache, so none of these is read as a lost cache; all of them
still count in `steps` and in the token totals. `tokens_rewritten` is
what the requests with a lost cache wrote to it, each up to the amount
that request lost. It is 0 for a request whose provider reports no cache
writes; the lost cache is still counted in `cache_rewrites`, listed in
`issues` and named in `findings`.

A merge of several agents' patches
([`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md))
is no run of an agent, so it is left out, unless `path` is its folder.

A line of text from a run that holds the value of a credential this
session knows (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md))
is withheld.

`model_s`, `tool_s` and `gate_s` do not add up to `seconds`: the rest is
setup, the harness's own work and any gate run the trace did not time.
The time sentence of `findings` gives that rest as its own share. A
`result.json` that cannot be read, or that holds no single value for a
field, gives `NA` there and does not stop the diagnosis.

## See also

[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
for one run's compactions, repeats and surprises,
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
for the page of one run,
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "A folder of runs", and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
              run_dir = tempfile("run-"))

# A folder of run folders works the same way.
d <- ag_diagnose(res$run_dir)
d
#> <ag_diagnosis> 1 run(s), 0 issue(s)
#>   status: passed 1
#> - Of 1 second(s) in all, 0% went waiting on the model, 11% on tools (0% on test runs the model asked for) and 89% elsewhere (1 of the harness's own test runs, which these traces do not time, setup and the harness).
d$runs[, c("task", "status", "steps", "tool_calls", "tool_errors")]
#>      task status steps tool_calls tool_errors
#> 1 add-one passed     3          2           0
# The modules that fired.
d$modules[d$modules$fires > 0, c("kind", "name", "fires")]
#>    kind      name fires
#> 11 tool      edit     1
#> 19 tool      view     1
#> 20 loop react_min     6
```
