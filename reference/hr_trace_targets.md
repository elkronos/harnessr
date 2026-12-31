# Compare each reply with an output token target

Start with `hr_trace_targets(trace)` to see the request labels. Supply
targets to see where replies ran long or ended early. This reads the
trace without sending a request, editing a prompt or changing any limit.
A target applies to each reply separately, even when several requests
share a label. One coding turn can make more than one request.

## Usage

``` r
hr_trace_targets(trace, targets = NULL)
```

## Arguments

- trace:

  A trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).

- targets:

  A named numeric vector of positive whole token counts. Match a label
  exactly or up to a dot. For example, `agent.step` covers
  `agent.step.1` and `agent.step.10`. The longest match wins. A target
  for `agent.step.1` alone leaves `agent.step.10` unmatched. With `NULL`
  (the default), show the recorded counts without comparisons.

## Value

A data frame in trace order. Local and embedding steps are omitted.
Governor refusals follow the steps because older traces can lack their
positions. A refusal can apply to a loop step, an embedding request or a
model call.

- `step` and `label` identify the request. Choose labels safe to share.
  With `mask_secrets` on, the report masks recognized patterns in labels
  and matched names after matching. It omits prompts, replies, tool
  contents and error messages.

- `status` is `"ok"`, `"failed"`, `"unknown"` (no clear success flag) or
  `"refused"`. For refusals, `step` is missing and `after_step` gives
  the preceding step number when known (zero before the first step).
  `limit` names a recognized blocking rule.

- `tokens_out` includes reasoning already in the recorded count.
  `provenance` says whether usage was reported, counted or estimated
  when known. `cached` flags reused replies. Counts describe replies,
  including reused ones. Use
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  for paid usage.

- `cut_off` flags a finish reason that suggests truncation. An absent
  reason gives `NA`. A reply may be cut off even below its target.

- `matched` names the rule that supplied `target`. For successful
  replies with a count and a target, `excess` is the number of tokens
  over target, zero at or below it. Otherwise `excess` is `NA`.

## See also

[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
for enforceable limits. See
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "Which replies ran over target?".

## Examples

``` r
tr <- hr_trace()
reply <- hr_call(hr_mock_client("Two pages."), "How long is it?",
                 trace = tr, label = "read.one")
hr_trace_targets(tr, c(read = 30))
#>   step    label status cached tokens_out provenance cut_off matched target
#> 1    1 read.one     ok  FALSE          6  estimated      NA    read     30
#>   excess after_step limit
#> 1      0         NA  <NA>
```
