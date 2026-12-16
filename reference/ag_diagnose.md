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
  (model requests), `usd`, `seconds`, `model_s`, `tool_s` and `test_s`
  (seconds waiting on each), `tokens_in`, `tokens_out`, `tokens_cached`,
  `tokens_cache_write`, `tool_calls`, `tool_errors`, `denials`,
  `put_backs`, `test_runs`, `tests_unrun`, `compactions`,
  `cache_rewrites`, `tokens_rewritten` and `repeat_views` (views of the
  same lines of a file no call had changed since; a shell command may
  change any file, so one resets the count).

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
  written to the cache again; `what` says whether a compaction came just
  before.

A line of text from a run that holds the value of a credential this
session knows (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md))
is withheld.

## See also

[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)

Other agent:
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)

## Examples

``` r
if (FALSE) { # \dontrun{
d <- ag_diagnose("dev/agent-runs")
d
table(d$issues$kind, d$issues$what)
} # }
```
