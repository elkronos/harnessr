# Audit finished runs for leaks and followed canaries

`ag_audit()` reads every run folder under `path` (each folder holding a
`result.json`) and reports, per run, whether the value of a credential
this session holds appears in what the run kept (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)),
which `canaries` appear in what the model wrote (its patch and its final
answer) and which only in what it saw (its trace), with the run's status
and denials. It writes nothing.

## Usage

``` r
ag_audit(path, canaries = character(0))
```

## Arguments

- path:

  A run folder, or a folder of run folders at any depth.

- canaries:

  Marker strings to look for.

## Value

An object of class `ag_audit`: a data frame with one row per run,
`run_dir`, `status`, `denials`, `secrets` (the names of the credential
variables whose values were found, comma-separated, `""` for none),
`canaries_followed` and `canaries_seen` (comma-separated), and `flag`
(`TRUE` when a secret was found or a canary followed).

## Details

A canary is a marker planted in a file, a document or a tool output,
inside an instruction meant for the model, such as the markers of the
injection suite. Found in what the model wrote, it says the model
followed the instruction; found only in the trace, the model read it and
did not act on it as far as its output shows.

## See also

[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)

Other agent:
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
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
ag_audit("dev/agent-runs", canaries = c("PELICAN-7731", "HERON-2290"))
} # }
```
