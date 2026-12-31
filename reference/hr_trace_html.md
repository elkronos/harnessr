# Write traces as an HTML report

Writes one or more traces as one HTML file that opens in any browser,
with no JavaScript, no remote fonts, styles or images, and nothing to
install. Use it to look over a run or a benchmark, or to hand one to
someone who does not use R.

## Usage

``` r
hr_trace_html(
  x,
  path = NULL,
  text = c("none", "collapsed"),
  conversation = NULL,
  title = NULL,
  timeline = FALSE
)
```

## Arguments

- x:

  What to report. One trace: a `gr_trace`, from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
  or anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  accepts for one trace (the path of a file written by
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  the JSON text of a trace, a parsed trace or an answer holding a
  trace). A parsed trace is a named list, so it is one trace. Several
  traces: a character vector of paths, an unnamed list whose entries are
  each one trace, or a list of `gr_trace` objects or paths, named or
  not, such as `attr(bench, "traces")`. A benchmark: an `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  or
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).

- path:

  The file to write. The default is a new file in
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html).

- text:

  What the report holds of the run's text. `"none"`, the default, leaves
  out prompts, replies, raw local step details, the actor names
  (`owner`, `run_by`, `approved_by`), the `cache_dir` and `api_base` the
  run was configured with, the `base_url` each request was sent to, the
  host of either address and the folder of the source file; it keeps
  numbers, labels, models, errors, refusal reasons and notes. For an
  automatic reading choice you see the recipe and the recorded token
  count and limit when available, or a note that this was a replay.
  Errors and refusal reasons are shown as recorded, with only those
  names, paths and addresses replaced by `[withheld]`. A value is
  replaced whatever its length, and only as a whole word: an owner
  `"Ann"` is replaced in "Ann could not" and left alone in "Annual". A
  value with no letter or digit in it, such as a folder `"/"`, is not
  replaced. The kind and model of each step are kept as recorded even
  when one equals a withheld value, so the counts, the cost and the
  event sections are the run's own. A label is kept when the whole of it
  equals a withheld value, and has the value replaced when it only
  contains it: with an owner `"Annabel"`, a label `"draft for Annabel"`
  shows as `"draft for [withheld]"`. The type of a typed event is kept,
  and so is the status of a tool call that equals a withheld value; an
  event's other fields are withheld. A provider's error can quote the
  request, so it can hold part of a prompt. `"collapsed"` adds each
  prompt and reply inside a closed disclosure, and the detail of each
  event as a column, so the file then holds every prompt and reply of
  the run. Share a collapsed report as you would the prompts themselves.

- conversation:

  `NULL` (the default), or an
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  to report as described in "Conversation" below. The report reads it
  and sends nothing.

- title:

  The page's title and heading. The default is
  `"harnessr trace <run_id>"`.

- timeline:

  `FALSE` (the default), or `TRUE` to add a timeline to each trace's
  section: a static drawing of the run's steps from left to right, with
  a bar for each request (taller for more tokens), a row of marks for
  each type of typed event recorded (tool calls, compaction, guards, run
  setup and repair rounds) and the cost so far as a line. It is inline
  SVG with no script; each mark names its step when hovered, and the
  tables below it hold the same facts.

## Value

`path`, invisibly. The file is UTF-8 whatever the session's locale.

## Details

The page of one trace lists, in order: a header with the run's id, start
time (UTC), models, the version of harnessr that recorded it, the name
of the file it was read from and two masking counts; a summary table;
the cost by model; the refusals, budget stop and errors, when the run
had any; automatic reading choices when the trace records them (see
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md));
the requests another model answered than the one asked for, when there
are any; each request in a disclosure you open with a click; the events
of
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md);
a section for each type of event recorded with
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
such as tool calls and policy decisions, when there are any; and a
conversation section when there is one (see "Conversation" below). The
report prices costs with the prices registered in your session when you
write it, as
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
does. A signal is listed only as an event, with its advisory note: the
page holds no accuracy figure and no judge column.

Every report masks key-shaped strings, whatever
`hr_options("mask_secrets")` says, and masks them before it escapes the
text for HTML, so a key next to a character such as `&` is still found.
The header of each trace gives two counts: the strings masked when the
file was saved, and the strings masked in this report. The conversation
section gives its own count.

The function returns the path and never opens a browser. Open the file
with `utils::browseURL(path)` when you want to look at it.

## Several traces

A report of several traces starts with a table of runs, one row per
trace, grouped by the arm each trace recorded in `meta$recipe`, with the
status of each run in words, its calls, errors, tokens and cost. One
section per trace follows, with the sections above under its own
heading. A benchmark from
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
or
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
gives the trace of each run, `attr(x, "traces")`, in that table and
those sections, and its own trace, `attr(x, "trace")`, which holds the
requests of every run, as a header, summary and cost of the whole
benchmark. The page holds no score.

Each heading names the trace's number and the arm, item and run it
recorded (`meta$recipe`, `meta$item`, `meta$run`). The report ignores
the names of a list: a trace that recorded no arm goes under "No arm
recorded" whatever its name in the list. A run that used a model with no
price registered shows a dash for its cost in the table of runs, with a
note under the table; that run's own cost section names the model.

An input that is not a trace, such as an empty vector, a number, a
missing value or a list inside the list, raises an error of class
`hr_report_unsupported`. So does a path or an entry that
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
cannot read; that error also has the class `gr_replay_unreadable`, as
from
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
itself, and `gr_file_not_found` when there is no such file.

## Conversation

With `conversation`, the page gets a conversation section after the
events of the trace the conversation was recorded in, or last when that
trace is not among `x`. It lists the turns as they stand now, with role,
origin, tag, tokens, a column "in the last request" (the `sent` column
of `as.data.frame(conversation)`, which describes the last request only)
and whether the next request would send each turn whole, masked or
inside a summary. Then comes what each request carried:
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
records in each request's trace step the turns it sent and how, so a
request sent before a restart or an unmask shows the turns it masked
then. Then the `"conversation.*"` steps of the trace, and, when the
conversation keeps a ledger, a count of items by status, the items and
the log of changes. The text of each turn and of the ledger is shown
only with `text = "collapsed"`. Building the section makes no request:
token counts are local and the ledger is read as it is.

Without `conversation`, a trace that holds `"conversation.*"` steps gets
a conversation section that lists those steps alone.

## See also

[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
and
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
for the events the report lists,
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
for the same trace read by module,
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
for the page of a coding-agent run, which contains this report,
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
for a folder of runs,
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "The report and the timeline"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr, label = "ask"))
hr_signal("demo.sure", TRUE, tr, item_id = "q1")

f <- hr_trace_html(tr, path = tempfile(fileext = ".html"))
file.exists(f)
#> [1] TRUE
# No prompt or reply by default.
any(grepl("What was revenue", readLines(f, encoding = "UTF-8"), fixed = TRUE))
#> [1] FALSE

# With text = "collapsed" each prompt and reply sits in a closed disclosure.
g <- hr_trace_html(tr, path = tempfile(fileext = ".html"), text = "collapsed")
any(grepl("What was revenue", readLines(g, encoding = "UTF-8"), fixed = TRUE))
#> [1] TRUE

# Several traces: a table of runs, then a section per trace.
tr2 <- hr_trace()
invisible(hr_call(cl, "And costs?", trace = tr2, label = "ask"))
h <- hr_trace_html(list(tr, tr2), path = tempfile(fileext = ".html"))

# A conversation: its turns, and what each request carried.
conv <- hr_conversation(cl, system = "Answer in one line.")
invisible(hr_say(conv, "What was revenue?"))
invisible(hr_say(conv, "In euros?"))
k <- hr_trace_html(conv$trace, path = tempfile(fileext = ".html"),
                   conversation = conv)
any(grepl("Turns carried by request 2", readLines(k, encoding = "UTF-8"),
          fixed = TRUE))
#> [1] TRUE

# A timeline of the run's steps.
hr_trace_event(tr, "tool", name = "search", call_id = "c1", status = "ok")
tl <- hr_trace_html(tr, path = tempfile(fileext = ".html"), timeline = TRUE)
sum(grepl("<svg", readLines(tl, encoding = "UTF-8"), fixed = TRUE))
#> [1] 1
unlink(c(f, g, h, k, tl))
```
