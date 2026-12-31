# Offer an R function to the agent as a tool

`ag_tool()` registers `fn` as a read-only tool. Name it in the run's
`tools.extra` setting (see
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md))
and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
offers it to the model beside the built-in tools; the model may call it,
and never sees or edits its code.

## Usage

``` r
ag_tool(name, fn, description, args = NULL, version = NULL, example = NULL)
```

## Arguments

- name:

  The tool's name, as in
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md).
  The name of a built-in tool (`bash`, `search`, `view`, `edit`,
  `create`, `run_tests`, `set_parameter`, `search_knowledge`,
  `read_knowledge`) is refused, with an error of class `gr_bad_setting`:
  a tool of yours is offered beside the built-in ones, never in place of
  one.

- fn:

  The function. A whole number above 2^53, which R's numbers may round,
  reaches it as text with every digit the model wrote.

- description:

  What the tool does, for the model.

- args:

  Optional, by argument name: a type (`"string"`, `"number"`,
  `"integer"`, `"boolean"`, or `"array"` of strings), or a full JSON
  schema as a list. A schema may carry a `description` of the argument.

- version:

  The tool's version; a hash of `fn`'s code by default.

- example:

  Arguments the tool's conformance check calls it with, on a small
  repository made for the check, as a named list; optional.

## Value

The tool's name, invisibly.

## Details

Each argument of `fn` becomes an argument of the tool. Its type comes
from its default: `TRUE` or `FALSE` a boolean, a whole number an
integer, another number a number, a string a string, and a character
vector of several values a choice among them (the first is the default).
An argument with no default is required, and is a string unless `args`
says otherwise. `...` is left out. An argument named `.ctx` is not
offered: it receives the workspace, as a list of `root` (its folder),
`path(p)` (the full path of `p` inside it, refusing one that leaves it)
and `timeout` (seconds).

What `fn` returns goes back to the model as text: a string as it is, any
other value as it prints. An error goes back as a failed call with its
message, and the run goes on. A `list(text = , ok = FALSE)` reports a
failure without an error.

The tool's version is a hash of `fn`'s code, unless `version` is given.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
keeps it in `run.json`, and
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
refuses to go on with a tool whose code changed.

## Where it runs

`fn` runs in your R session, not in the sandbox, also when the run uses
`"container"`. It can reach your files, your network and your
environment variables, keys included, and the model chooses its
arguments. A run ends `"error"` when a tool changes the workspace.
Nothing checks what `fn` does outside it. So open files only through
`.ctx$path()`, which refuses a path outside the workspace. Do not pass
an argument to a shell, to [`eval()`](https://rdrr.io/r/base/eval.html)
or into a URL unchecked, and do not return what the model should not
see.

## See also

[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "A read-only tool for the coding agent"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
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
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
count_lines <- function(path, .ctx) {
  sprintf("%s has %d lines.", path, length(readLines(.ctx$path(path))))
}
ag_tool("count_lines", count_lines, "Count the lines of a file in the repository.",
        args = list(path = list(type = "string", description = "A file, relative to the root.")))
# Then: hr_config("automated", tools.extra = "count_lines")
```
