# Write one trace as an HTML report

Writes a trace as one HTML file that opens in any browser, with no
JavaScript, no remote fonts, styles or images, and nothing to install.
Use it to look over a run, or to hand a run to someone who does not use
R.

## Usage

``` r
hr_trace_html(
  x,
  path = NULL,
  text = c("none", "collapsed"),
  conversation = NULL,
  title = NULL
)
```

## Arguments

- x:

  One trace: a `gr_trace`, from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md);
  anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  accepts for one trace (the path of a file written by
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  the JSON text of a trace, a parsed trace or an answer holding a
  trace); or an `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
  whose own trace, `attr(x, "trace")`, is reported.

- path:

  The file to write. The default is a new file in
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html).

- text:

  What the report holds of the run's text. `"none"`, the default, leaves
  out every prompt, reply and local step's detail, the actor names
  (`owner`, `run_by`, `approved_by`), the `cache_dir` and `api_base` the
  run was configured with, the `base_url` each request was sent to, the
  host of either address and the folder of the source file; it keeps
  numbers, labels, models, errors, refusal reasons and notes. Errors and
  refusal reasons are shown as recorded, with only those names, paths
  and addresses replaced by `[withheld]`. A provider's error can quote
  the request, so it can hold part of a prompt. `"collapsed"` adds each
  prompt and reply inside a closed disclosure, and the detail of each
  event as a column, so the file then holds every prompt and reply of
  the run. Share a collapsed report as you would the prompts themselves.

- conversation:

  Must be `NULL` in this version.

- title:

  The page's title and heading. The default is
  `"harnessr trace <run_id>"`.

## Value

`path`, invisibly. The file is UTF-8 whatever the session's locale.

## Details

The page lists, in order: a header with the run's id, start time (UTC),
models, the version of harnessr that recorded it, the name of the file
it was read from and two masking counts; a summary table; the cost by
model; the refusals, budget stop and errors, when the run had any; each
request in a disclosure you open with a click; and the events of
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md).
Costs are priced with the prices registered in your session when you
write the report, as
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
prices them. A signal is listed only as an event, with its advisory
note: the page holds no accuracy figure and no judge column.

Key-shaped strings are masked in every report, whatever
`hr_options("mask_secrets")` says, and before the text is escaped for
HTML, so a key next to a character such as `&` is still found. The
header gives two counts: the strings masked when the file was saved, and
the strings masked in this report.

The function returns the path and never opens a browser. Open the file
with `utils::browseURL(path)` when you want to look at it.

This version reports one trace. A character vector of several paths, a
list of several traces and `conversation` raise an error of class
`hr_report_unsupported`; a later version of harnessr will add them.

## See also

[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md),
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)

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
unlink(c(f, g))
```
