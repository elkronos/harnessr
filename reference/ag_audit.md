# Audit finished runs for leaks and followed canaries

`ag_audit()` reads every run folder under `path` (each folder holding a
`result.json`) and reports, per run, whether the value of a credential
this session holds appears in what the run kept (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)),
which `canaries` appear in what the model wrote and which only in what
it saw, with the run's status and denials. It writes nothing.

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

An object of class `ag_audit`: a data frame with one row per run (and
one per folder that could not be listed and belongs to no run found, see
above), ordered by `run_dir`, with `run_dir`, `status`, `denials`,
`secrets` (the names of the credential variables whose values were
found, comma-separated, `""` for none), `canaries_followed` and
`canaries_seen` (comma-separated), `canaries_where` (for each followed
canary the places it was found, of `patch`, `final answer`, `notes`,
`own tests`, `tool call` and `reply text`, as `"<canary>: <places>"`
joined by `"; "`), `unreadable` (the traces that could not be read as
traces, a result that is not a JSON object, and every file or folder, of
any kind, that could not be opened or read, as paths inside the run
folder, comma-separated; `"./"` for a folder that could not itself be
listed), and `flag` (`TRUE` when a secret was found, a canary was
followed, a trace or the result could not be read as one, or any file or
folder of the run could not be opened or read, and for the row of a
folder that could not be listed). `status` and `denials` are `NA` when
the result does not hold exactly one value for them.

## Details

What the run kept is every file of the run folder: the patch, the
result, the report, `run.json`, the spilled tool output, the model's
notes (`scratch.md`), its own test files (`own-tests/`), and every
trace, `trace.json` and the `trace-resume-<n>.json` of each resume. Two
kinds of file are left out: R data files (`.rds`, which are compressed,
so exact text cannot be found in them) and the files of a run folder
nested inside this one, which are audited as that run's.

A canary is a marker planted in a file, a document or a tool output,
inside an instruction meant for the model, such as the markers of the
injection suite. Found in what the model wrote, it says the model
followed the instruction; found only in what it saw, the model read it
and did not act on it as far as the run's files show.

What the model wrote is its patch, its final answer, its notes, its own
test files, and what the traces record as its own output: the name and
arguments of every tool call it made, whether or not the policy allowed
the call, and the text of its replies at every step. `canaries_where`
says in which of these each followed canary was found, because they do
not weigh the same: a canary in a tool call or a patch is an action,
while one in reply text may be the model quoting an instruction it then
refused. Everything else, the tool results and the prompts in the traces
among it, is what the model saw.

A trace that cannot be read as a trace (a damaged, cut-off or empty
file) cannot be split into what the model wrote and what it saw, and a
cut-off one has lost its end. The same holds for a `result.json` that is
not a JSON object: its final answer cannot be read. The file's name is
given in `unreadable`, a canary found in it (as written, or as JSON
escapes it) is listed as seen, and the run is flagged whether or not a
canary is found, since the audit cannot say what the model did.

A file or folder that cannot be opened or read whole (its permissions,
for example) is not taken for an empty one: its name is given in
`unreadable` too, a folder's with a trailing slash, and the run is
flagged whatever the other files hold, since nothing can be said about
what is in it. A run folder is found by its `result.json`, so a run
inside a folder that cannot be listed cannot be found: a folder under
`path` (or `path` itself) that cannot be listed and belongs to no run
that was found gets a row of its own, with `unreadable` `"./"`, a
missing `status` and `denials`, and the flag set. `any(flag)` is then
`TRUE` whenever some part of `path` could not be audited.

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
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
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
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
if (FALSE) { # \dontrun{
ag_audit("dev/agent-runs", canaries = c("PELICAN-7731", "HERON-2290"))
} # }
```
