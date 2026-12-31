# Count a loop step against the run's limits

An agent loop calls this before each step. It counts the step on the
trace when the run's governor allows one more, and otherwise records the
refusal as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
does for a request: in `refusals`, with `budget_stop` set and
`stop_reason` naming the limit (`"steps"` for `max_steps`,
`"wall_clock"` for `max_wall_clock_s`). The condition, of class
`hr_budget_refused`, is signalled, not raised, and returned, so the loop
stops when the result is not `NULL`.

## Usage

``` r
hr_governor_tick(trace, label = "step")
```

## Arguments

- trace:

  A `gr_trace`, or `NULL`, which counts nothing.

- label:

  What the step is, for the refusal message.

## Value

`NULL`, invisibly, when the step may run; otherwise the refusal
condition, invisibly.

## See also

[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
for `max_steps` and `max_wall_clock_s`,
[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md)
to set them from a run configuration,
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "Limits and refusals"

## Examples

``` r
tr <- hr_trace(governor = hr_governor(max_steps = 2))
for (i in 1:3) if (!is.null(hr_governor_tick(tr))) break
tr$loop_steps
#> [1] 2
tr$stop_reason
#> [1] "steps"
```
