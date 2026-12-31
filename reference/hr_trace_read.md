# Read a saved trace

`hr_trace_read()` reads a trace written by
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
(or the JSON
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes for a trace or an answer) back into a trace.
[`print()`](https://rdrr.io/r/base/print.html),
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
work on it as on the trace of a run in your session.

## Usage

``` r
hr_trace_read(source)
```

## Arguments

- source:

  A path to a file written by
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  the JSON text of a trace, a trace parsed with
  `jsonlite::fromJSON(path, simplifyVector = FALSE)`, an answer holding
  a trace, or a `gr_trace`.

## Value

A `gr_trace` with class `c("hr_trace_saved", "gr_trace")`. A path that
does not exist raises `gr_file_not_found`. A file or text that is not a
trace, steps read as a data frame (what
[`jsonlite::fromJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html)
makes of them by default), a list holding something other than plain
data, and a field of the wrong type raise `gr_replay_unreadable`. A file
with a format version raises `hr_file_newer`, since no version of the
trace format exists yet.

## Details

The trace read back is a record of a run that has ended, so you cannot
add to it:
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
and
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md)
refuse it with an error of class `gr_trace_readonly` before they send or
record anything, and so does every function that records into a trace.
Record new requests on a trace from
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md).
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
can save it again, to mask a copy for example; the copy keeps the run's
`run_id`.

`hr_trace_read()` reads JSON only, not a `gr_trace` saved with
[`saveRDS()`](https://rdrr.io/r/base/readRDS.html): reading an `.rds`
file safely needs a reader that rebuilds the trace from plain fields,
which a later version will add. Until 1.0.0,
[`print()`](https://rdrr.io/r/base/print.html) and
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) keep
working on such a trace once you have loaded it with
[`readRDS()`](https://rdrr.io/r/base/readRDS.html) yourself, from a file
you trust.

## What is read

Each top-level field of the file is checked against the type it must
have (a string, a number, a list of fields, a list of entries), and a
field of the wrong type raises `gr_replay_unreadable` naming it. Each
entry of `steps`, `errors` and `refusals` must be a set of named fields,
and so must a step's `tokens`; an entry that is not raises
`gr_replay_unreadable` naming it, `steps[[2]]` for example. A field that
is missing is `NULL` or `NA` in the trace, never an error. `started` is
read back as a date-time from its UTC stamp. `calls`, `cached`,
`tokens_in`, `tokens_out` and `embed_tokens` are taken from the file's
`summary`, which holds the values the run counted; a file without one,
or whose entry is not a whole number from 0 to 2147483647, has that
counter counted from its steps, where a request whose step was lost is
not counted. A count summed from the steps stops at 2147483647. Past
those checks, the steps, errors and refusals are kept as the file has
them.

The run's governor, when the file has one, is read back as an
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
with the limits the file holds, so the trace prints it and
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes it again. It limits nothing, since the trace takes no new
requests. A limit the file holds as `null` (no limit, or `Inf`) is
`NULL`.

The state of an
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
policy, which
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes as `effort_state` when a policy sent a request on the trace, is
read back too, and so are the raises of traces folded into it
(`effort_folded`), so
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
lists the raises of the run. A file without them, from a run with no
policy or from an older harnessr, gives an empty log.

A whole number no double holds, such as a long 64-bit id in the run's
`meta`, is read as text with every digit.

## Fields only a trace read back has

- `source`:

  The file's name (its
  [`basename()`](https://rdrr.io/r/base/basename.html)), `"<text>"` for
  JSON text, or `"<object>"` for a parsed list or a trace.

- `masked_at_save`:

  The file's top-level `masked` count, from a save under
  `hr_options(mask_secrets = TRUE)`, else `NA`.

- `legacy_version`:

  The trace files
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes carry no format version yet, so the version of the package that
  wrote the file stands in for one: `meta$harnessr`, else `meta$readgpt`
  (where every version so far writes it), else `NA`.

- `usage_provenance`:

  `"recorded"` when every request's step says where its token counts
  came from, and `"unknown_legacy"` when some step does not (a reply
  cached or recorded before that was kept).

- `params_kind`:

  `"sent"` when every model call's step holds the request as it was sent
  (`params_sent`), and `"requested"` when some step holds only what the
  call asked for.

- `tz`:

  How local step times are placed: `"saved"` when the file holds
  `utc_offset`, `"inferred"` when the offset is read from the steps that
  hold their time in UTC, and `"unknown"` when neither is there. Then
  local steps cannot be placed in time, and `elapsed_s` in
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  is the measured parts, which can differ from what the live trace
  showed.

## See also

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Reading a saved trace"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
f <- tempfile(fileext = ".json")
hr_trace_save(tr, f)

back <- hr_trace_read(f)
hr_trace_summary(back)[, c("calls", "tokens_in", "tokens_out")]
#>   calls tokens_in tokens_out
#> 1     1         7         13
back$source
#> [1] "file1b261d3b5f76.json"

# A record: nothing more can be recorded on it.
tryCatch(hr_call(cl, "And costs?", trace = back),
         gr_trace_readonly = function(e) "refused")
#> [1] "refused"
```
