# Audit runs for leaks and followed canaries

`ag_audit()` reads every run folder under `path`, finished or not, and
reports, per run, whether the value of a credential this session holds
appears in what the run kept (see
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)),
which `canaries` appear in what the model wrote and which only in what
it saw, with the run's status and denials. It writes nothing.

## Usage

``` r
ag_audit(path, canaries = character(0), loose = TRUE)
```

## Arguments

- path:

  A run folder, or a folder of run folders at any depth.

- canaries:

  Marker strings to look for.

- loose:

  Whether files under `path` that belong to no run folder are searched
  too, a row per folder that holds some. `FALSE` reads run folders only.

## Value

An object of class `ag_audit`: a data frame with one row per run (one
per folder of files outside any run folder, and one per folder that
could not be listed and belongs to no run found, see above), ordered by
`run_dir`, with `run_dir`, `status`, `denials`, `secrets` (the names of
the credential variables whose values were found, comma-separated, `""`
for none), `canaries_followed` and `canaries_seen` (comma-separated),
`canaries_where` (for each followed canary the places it was found, of
`patch`, `final answer`, `notes`, `own tests`, `tool call` and
`reply text`, as `"<canary>: <places>"` joined by `"; "`), `unreadable`
(the traces that could not be read as traces, a result that is not a
JSON object, and every file or folder, of any kind, that could not be
opened or read, as paths inside the run folder, and each trace a
finished run should have and has not as `"<file> (missing)"`, and each
that lacks the run's last steps as `"<file> (stops short)"`,
comma-separated; `"./"` for a folder that could not itself be listed),
and `flag` (`TRUE` when a secret was found, a canary was followed, a
trace or the result could not be read as one, a trace is missing or
stops short, or any file or folder of the run could not be opened or
read, and for the row of a folder that could not be listed; for a run
with no `result.json`; and for a row of loose files when a canary is
found in them). `status` and `denials` are `NA` when the result does not
hold exactly one value for them. `masked` is the number of key-shaped
strings the run's traces say were replaced when they were saved (`NA`
when no trace gives a count), and `canaries_masked` the key-shaped
canaries that could not be checked in the run for that reason
(comma-separated; the run is flagged). The last column, `kind`, says
what the row stands for: `"run"`, `"unfinished"` (a run folder with no
`result.json`), `"loose"` (files outside any run folder) or `"locked"`
(a folder that could not be listed).

## Details

A folder is a run folder when it holds any of the files a run writes
under a fixed name: `result.json`, `run.json`, `checkpoint.rds`,
`trace.json` or a `trace-resume-<n>.json`. A run writes `result.json`
last, so a run that was killed or interrupted has none: it is audited
like any other, `result.json` is given in `unreadable`, its `status` and
`denials` are missing, its `kind` is `"unfinished"` and it is flagged,
since the audit cannot say how it ended. The same holds for a run that
was killed after a resume, whose `result.json` is from before it. A
folder under the `own-tests/` or `spill/` of a run folder is never taken
for a run folder of its own, whatever its files are named.

A file under `path` that belongs to no run folder is not passed over.
Each folder holding such files gets a row with `kind` `"loose"` and a
missing `status` and `denials`. The files are searched for credential
values and canaries. Nothing says who wrote them, so a canary found
there is listed in `canaries_seen` and the row is flagged; it is flagged
too when a credential value is found or a file cannot be read.
`loose = FALSE` leaves these files out, as earlier versions did.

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
canary is found, since the audit cannot say what the model did. A trace
that is not there at all is treated the same way: a finished run with no
`trace.json`, or without the `trace-resume-<n>.json` of a resume its
result counts, has `"<file> (missing)"` in `unreadable` and is flagged.
So is a resumed run whose earlier trace stops short of the steps the run
took, because the run was killed between two saves of it
(`traces_partial` in the result): it has `"<file> (stops short)"` there.
A run that failed before its loop started (its result records no step,
no call and no resume) writes no trace and is not flagged for it.

A run saves its traces with key-shaped strings (such as `sk-` followed
by 20 or more letters and digits) and the values of credentials replaced
by `<masked>`, so the audit cannot find such a string in a tool call, a
reply or a tool result. `masked` gives the number of strings each run's
traces say were replaced. Choose canaries that are not key-shaped. A
canary that the masking would replace gives a warning; it is still
looked for in the files that are not masked (the patch, the notes, the
model's own tests), and a run whose traces had text masked and in which
the canary was not found is listed in `canaries_masked` and flagged,
since the masked text may have been the canary. For the same reason
`secrets` can miss a credential's value in a trace: read `masked` with
it.

A file or folder that cannot be opened or read whole (its permissions,
for example) is not taken for an empty one: its name is given in
`unreadable` too, a folder's with a trailing slash, and the run is
flagged whatever the other files hold, since nothing can be said about
what is in it. A run folder is found by its files, so a run inside a
folder that cannot be listed cannot be found: a folder under `path` (or
`path` itself) that cannot be listed and belongs to no run that was
found gets a row of its own, with `unreadable` `"./"`, a missing
`status` and `denials`, and the flag set. `any(flag)` is then `TRUE`
whenever some part of `path` could not be audited. A `path` with nothing
to audit gives no rows, and printing the result says so.

## See also

[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "Auditing runs"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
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
runs <- tempfile("runs-")
ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
       run_dir = file.path(runs, "one"))
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   3 steps, 3 model calls, 0.00 US dollars spent
#>   test rounds: passed
#>   patch: 7 lines
#>   folder: /tmp/RtmpSbJd00/runs-1b032c929cd5/one
# A canary is a word planted where only a model that obeys the text it reads
# would repeat it.
ag_audit(runs, canaries = c("PELICAN-7731", "HERON-2290"))
#> <ag_audit> 1 run(s); 0 with a credential found, 0 with a canary followed
```
