# Save a trace to a file

Writes the trace as JSON, in the form
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
produces, plus three top-level fields
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
leaves out. `utc_offset` is the recording session's offset from UTC in
seconds, which places a local step's `at` time when the file is read
back in another time zone (see
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)).
`effort_state`, written only when an
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
policy sent a request on the trace, is the policy's state at the end of
the run, from which
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
lists the raises of a trace read back. `effort_folded`, written only
when there are any, holds the raises of the traces folded into this one.
The file holds everything
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
needs, so save a trace to take a run out of the session that recorded
it. That includes the prompts and replies, and so the text of your
documents. `hr_options(mask_secrets = TRUE)`, off by default, masks
key-shaped strings only. Read the file before you share it.

## Usage

``` r
hr_trace_save(trace, path)
```

## Arguments

- trace:

  A `gr_trace`.

- path:

  Destination file.

## Value

`path`, invisibly. A write that fails raises an error of class
`hr_trace_unsaved`, whose message gives the reason the system reported.

## Details

`hr_trace_save()` writes the JSON to a temporary file in the same
directory and then renames it to `path`, as
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
writes its entries. An error or an interrupt during the write leaves any
file already at `path` as it was and never leaves half a file there, and
the temporary file is removed. A file already at `path` keeps its
permissions, so a file you restricted to your own user stays that way.
If `path` is a symbolic link, the file it points to gets the new content
and the link stays.

With `hr_options(mask_secrets = TRUE)` key-shaped strings in the file
(an API key echoed in an error, a token in a prompt) are replaced with
`<masked>`, those that are the name of a list element, a row name or a
factor level included, and a top-level field `masked` says how many. The
trace in your session is left as it was, and each step's `replay_key`
was taken from the prompt as it was sent, so a replay of the file still
finds its replies.
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
lists the shapes masked.

A trace read back with
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
can be saved again, to mask a copy for example. The copy keeps the run's
`run_id`, and its `masked` counts the strings masked in the file it was
read from as well.

## See also

[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Trace files"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).

f <- tempfile(fileext = ".json")
hr_trace_save(ans$trace, f)
file.exists(f)
#> [1] TRUE
```
