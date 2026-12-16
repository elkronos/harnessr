# What a recorded agent run did

`ag_trace_mine()` reads one agent run's trace and reports what it did
and where it went wrong: how often the context was compacted, how much
of what compaction cut was mentioned again later, repeated tool results
and calls, the largest turns, whether the run neared its budget, streaks
of failures, and three surprises. It reads the trace alone and calls no
model. Test results are the visible ones the model was shown; hidden
test results are never read.

## Usage

``` r
ag_trace_mine(trace)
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

## Value

A list:

- `compactions`:

  `count`, and `steps`, the steps they happened at.

- `recall_need`:

  `cut`, the tool results compaction stubbed or removed, `needed`, those
  whose paths or identifiers a later reply or call mentioned, and
  `share`, `needed` over `cut` (`NA` when nothing was cut).

- `duplicates`:

  A data frame with a row for `view` and one for other tools: `results`,
  `duplicates` (results whose text, with white space made one space, an
  earlier result had), `tokens`, `duplicate_tokens` and `share`.

- `repeated_steps`:

  A data frame of successful tool calls that repeat an earlier one with
  the same name and arguments: `step`, `name`, `first_step`, and
  `visible`, whether no compaction had cut the earlier result by then.

- `largest_turn`:

  `tool_result` (its `step`, `name` and `tokens`), `reply` (its `step`
  and output `tokens`), and `after_compaction`, the tokens each
  compaction left.

- `near_budget`:

  Whether the near-budget guard fired.

- `failure_streaks`:

  A data frame of 2 or more consecutive failed tool calls or visible
  test runs: `from_step`, `to_step` and `length`.

- `has_visible_tests`:

  Whether the run had visible tests: a `run_tests` call or a visible
  repair round.

- `surprises`:

  A data frame of `kind`, `step` and `detail`. `regression`: a visible
  repair round passed fewer tests than an earlier one. `repeat_failure`:
  the same call, by name and arguments, failed twice in a row.
  `claimed_success`: the final reply claims success and the last visible
  test result did not pass.

## Details

`recall_need` is an upper bound. A cut result counts as needed when a
file path or identifier in it (a word of 6 or more characters with an
underscore or an inner capital letter) appears in a later reply or tool
call. Mentioning a name is not proof the cut text was needed: the model
may have known it from elsewhere.

## See also

[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for a folder of runs,
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)

## Examples

``` r
tr <- hr_trace()
hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
               observation = "Tests: fail. 2 of 5 failed.")
hr_trace_event(tr, "tool", name = "run_tests", call_id = "c2", status = "ok",
               observation = "Tests: fail. 2 of 5 failed.")
m <- ag_trace_mine(tr)
m$failure_streaks
#>   from_step to_step length
#> 1         1       2      2
m$has_visible_tests
#> [1] TRUE
```
