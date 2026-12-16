# A brief to restart a run from

`ag_restart_brief_from_trace()` builds, from a run's trace, the brief a
fresh start of the run could begin from. Its sections, in order:

- Task:

  The task as the run was given it, word for word.

- Constraints:

  As given, word for word: `constraints` when given, else the latest
  constraints a compaction restated, else none.

- Files changed so far:

  From the workspace's git status when `workspace` is given; else the
  paths of successful `edit` and `create` calls and the workspace files
  shell commands plainly wrote (`>`, `>>` and `tee` to a relative path).
  Other writes by a shell command, such as a script that writes a file,
  are not seen without a workspace.

- Last visible test result:

  The last test output the model was shown, from a `run_tests` call or
  the gate, cut to its head and tail past 1,500 tokens. Hidden test
  output is never read; with none visible the section says "No test
  output is available."

- What was tried:

  One line per test round: its round, outcome and the visible tests that
  failed.

- Open questions:

  Questions the run asked that have no answer.

No model is called.

## Usage

``` r
ag_restart_brief_from_trace(trace, workspace = NULL, constraints = NULL)
```

## Arguments

- trace:

  A trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
  as
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  writes it.

- workspace:

  `NULL`, or the run's workspace folder, a git checkout, whose changed
  files are listed.

- constraints:

  `NULL`, or the constraints to list, word for word.

## Value

The brief, a string of class `"ag_brief"`, in Markdown.

## See also

[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)

## Examples

``` r
tr <- hr_trace()
cl <- hr_mock_client("ok")
invisible(hr_call(cl, list(list(role = "system", content = "You fix bugs."),
                           list(role = "user", content = "Make f() return 1.")),
                  trace = tr, label = "agent.step.1"))
ag_restart_brief_from_trace(tr, constraints = "Change the code, never the tests.")
#> ## Task
#> 
#> Make f() return 1.
#> 
#> ## Constraints
#> 
#> - Change the code, never the tests.
#> 
#> ## Files changed so far
#> 
#> None.
#> 
#> ## Last visible test result
#> 
#> No test output is available.
#> 
#> ## What was tried
#> 
#> No test rounds yet.
#> 
#> ## Open questions
#> 
#> None.
```
