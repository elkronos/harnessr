# The events of a trace

Lists everything in a trace that is not a request: local steps, errors,
refusals and the budget stop, one row each, in the order they happened.
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on the
trace lists the requests; the two tables together cover the run.

## Usage

``` r
hr_trace_events(trace)
```

## Arguments

- trace:

  A `gr_trace`, from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
  or anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  accepts: the path of a file written by
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  the JSON text of a trace, a parsed trace, or an answer holding a
  trace.

## Value

A data frame with one row per event and the columns `step`, `at`,
`at_utc`, `kind`, `label`, `detail` and `note` described above. A trace
with no events gives zero rows with the same columns and types.

## Details

Every local step is listed whatever its label: the conversation's
`conversation.mask`, `conversation.ledger` and `conversation.restart`, a
`signal`, `effort.escalate`, `bench.error`, `embed`, or a label the
document layer or your own code wrote, such as `segment` or `preflight`.
`hr_trace_events()` reports each label as written.

An error sits at the step of the request that failed. A refusal has no
time and no step of its own. It records how many steps the trace held
when the request was refused, and its row follows the last of them. The
same holds for a refusal folded in from a benchmark, a batch or another
stage: its count moves with the steps it came with. A trace saved by
harnessr 0.7.0 records only how many requests had been made: the row
then follows that request (or comes first, when it was refused before
any request), a local step recorded between that request and the refusal
is listed after it, and a refusal whose count passes the trace's
requests is listed at the end. The budget stop, when the run had one, is
the last row.

## Columns

- `step`:

  Integer. The step's index in `trace$steps`, for a local step and an
  error; `NA` for a refusal and the budget stop.

- `at`:

  Character. The step's local time as the trace wrote it, with no
  offset; `NA` for a refusal and the budget stop.

- `at_utc`:

  POSIXct in UTC. The step's own UTC time, its `ended_utc`: when a local
  step was recorded, and when the request of an error ended, which can
  be a little before `at`. For a step saved without one, `at` placed
  with the offset from UTC of the session that recorded it: the offset
  the trace's requests show, else the `utc_offset` the trace holds. `NA`
  when neither is known, as for a file saved by harnessr 0.7.0 with no
  request, and when `at` is `NA`.

- `kind`:

  Character. `"local"`, `"error"`, `"refusal"` or `"budget_stop"`.

- `label`:

  Character. The step's label; for a refusal, the label of the request
  that was refused; for the budget stop, the limit that stopped the run
  (`trace$stop_reason`).

- `detail`:

  Character. One line of plain text, at most 200 characters: a local
  step's detail as `name=value` pairs joined by `"; "`, an error's
  message, a refusal's message, or `stop_reason=` and the limit for the
  budget stop. Missing values are left out, and longer text is cut and
  ends in `...`. Under `hr_options(mask_secrets = TRUE)` key-shaped
  strings are masked before the cut. `NA` when a local step has no
  detail.

- `note`:

  Character. Fixed wording the table adds. A `signal` row reads
  `"advisory, uncalibrated"`, since the trace holds no calibration
  record; a signal whose name contains `agreement` adds
  `"; agreement cannot detect shared errors"`, since samples that make
  the same mistake agree on it. An error a fallback recovered from reads
  `"recovered by a fallback"`, and a refusal `"not sent"`. A typed event
  of
  [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  reads what happened, such as `"run_tests c1: ok"` for a tool call.
  Otherwise `NA`.

## See also

[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md),
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "What did it do?"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace(governor = hr_governor(max_calls = 1))
invisible(hr_call(cl, "What was revenue?", trace = tr))
hr_signal("demo.sure", TRUE, tr, item_id = "q1")
invisible(hr_call(cl, "And costs?", trace = tr))
hr_trace_events(tr)[, c("step", "kind", "label", "detail", "note")]
#>   step        kind  label
#> 1    2       local signal
#> 2   NA     refusal   call
#> 3   NA budget_stop  calls
#>                                                                                                                                                                                      detail
#> 1                                                                                                                                    signal=demo.sure; type=logical; value=TRUE; item_id=q1
#> 2 call cap reached: the run has made 1 of the 1 calls it may make, so the 'call' request was not sent; raise max_calls in the run's hr_governor(), whose default is hr_options(max_calls =)
#> 3                                                                                                                                                                         stop_reason=calls
#>                     note
#> 1 advisory, uncalibrated
#> 2               not sent
#> 3                   <NA>

# A saved trace gives the same rows.
f <- tempfile(fileext = ".json")
hr_trace_save(tr, f)
hr_trace_events(f)$kind
#> [1] "local"       "refusal"     "budget_stop"
```
