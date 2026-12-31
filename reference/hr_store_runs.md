# Tables of what a store holds

`hr_store_runs()` lists the runs, one row each. `hr_store_steps()` lists
their steps, `hr_store_scores()` the score rows of the stored
benchmarks, and `hr_store_objects()` the stored records. Each reads the
files it needs, computes their hashes again and refuses a changed file
with an error of class `hr_store_corrupt`. None prices a run again:
`spent_usd` is what the run counted when it ran, whatever prices are
registered now.

## Usage

``` r
hr_store_runs(store, ..., since = NULL, all = FALSE)

hr_store_steps(store, uid = NULL, kind = c("request", "local", "all"))

hr_store_scores(store, bench = NULL, reportable_only = TRUE)

hr_store_objects(store, kind = NULL)
```

## Arguments

- store:

  An
  [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  or the path of one.

- ...:

  For `hr_store_runs()`, filters as `column = value`: a row is kept when
  its value is one of `value`. Every name must be a column. A `tags`
  filter matches each tag a run was put with, not the joined column:
  `tags = "nightly"` keeps a run tagged `c("nightly", "gpt")`, and
  `tags = NA` keeps runs with no tags.

- since:

  `NULL`, or a time: keep runs that started then or later. A POSIXct, a
  Date, or a string read in UTC: a date such as `"2026-11-30"`, or a
  date and time such as `"2026-11-30 10:00"` or, in the form the store
  writes, `"2026-11-30T10:00:00Z"`. A numeric offset such as `+02:00`
  after the time is applied. A string that is not a time in full is
  refused with `gr_bad_setting`.

- all:

  `TRUE` to list every snapshot of a run, not only the latest.

- uid:

  `NULL` for the steps of every run `hr_store_runs()` lists, or the uids
  of runs.

- kind:

  For `hr_store_steps()`, `"request"` (model and embedding requests),
  `"local"` (steps that sent nothing) or `"all"`. For
  `hr_store_objects()`, `NULL` for every kind, or kind names, those
  added with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  included. With `NULL`, a store that holds a kind not registered in
  this session is refused with `hr_store_unknown_kind`; naming kinds
  lists those and skips the others.

- bench:

  `NULL` for every stored benchmark, or benchmark uids.

- reportable_only:

  `TRUE` to keep only rows with `reportable = TRUE`.

## Value

A data frame with the columns above, one row per run, step, score row or
record; zero rows with the same columns when there are none.

## hr_store_runs() columns

- `uid`, `run_id`:

  character. `run_id` is the trace's own id, which need not be unique
  across stores or machines; `uid` is.

- `parent_uid`:

  character: the benchmark a run belongs to, else NA.

- `supersedes`:

  character: the earlier snapshot this one continues, else NA.

- `name`, `tags`:

  character: as given to
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
  tags joined with `", "`; NA when none.

- `started_utc`, `stored_utc`:

  POSIXct in UTC.

- `utc_offset`:

  double: the recording session's offset from UTC in seconds.

- `system`, `owner`, `run_by`, `purpose`, `approved_by`:

  character: the run's actor.

- `calls`, `cached`, `tokens_in`, `tokens_out`, `embed_tokens`,
  `errors`, `n_steps`, `masked`:

  integer. A column of tokens with a total past 2,147,483,647 is double.

- `budget_stop`, `mask`, `replayable`:

  logical.

- `stop_reason`, `content`:

  character.

- `spent_usd`, `replayed_usd`:

  double: the run's own figures.

A benchmark's runs are rows with `parent_uid` set. The benchmark's own
trace is not a row: its counters are its runs' counters added up, so the
rows add up to the benchmark once.

## hr_store_steps() columns

`uid` and `step` (integer), `label`, `kind` (`"request"`, `"embedding"`
or `"local"`), `ok` and `cached` (logical), `model`, `served_model`,
`response_id`, `finish_reason`, `started_utc` and `ended_utc` (POSIXct),
`seconds` (double), `attempts`, `tokens_in` and `tokens_out` (integer),
`budget_usd` (double), `draw_scope`, `ledger_id`, `replay_key`, `prompt`
(the messages as JSON text), `response`, `error` and `detail` (a local
step's detail as JSON text). Missing values are NA.

## hr_store_scores() columns

`bench_uid` and `scorer` (character), then the score columns of
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md):
`cluster`, `item`, `arm` (character), `run` and `draw_index` (integer),
`split`, `correct` (logical), `outcome`, `failure_kind`, `tokens_in`,
`tokens_out`, `tokens_reasoning`, `tokens_cached` (integer), `usd`
(double), `usd_provenance`, `seconds` (double), `ledger_id`,
`self_judged`, `reportable`, `priced` and `certain` (logical) and
`as_of` (character). The settings columns (`param.*`) stay with each
benchmark; read it with
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md).
To estimate accuracy from these rows, rebuild one benchmark and pass it
to
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).

## hr_store_objects() columns

`uid`, `kind`, `name`, `tags` (character), `stored_utc` (POSIXct),
`portable_sha256` (a rubric's `rubric_sha256`; the `record_sha256` of a
validation record, a judge registration, an admission or a contrast
registration; else NA) and `rubric_sha256` (the rubric a rubric or
validation record belongs to, else NA). Kinds are `"rubric"`,
`"contrast_registration"`, `"bench_report"`, `"agreement"`,
`"judge_validation"`, `"judge_registration"`, `"judge_admission"`,
`"scores"`, `"review_sample"`, `"reference"` and `"calibration"`, and
the kinds added with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md):
the document layer adds `"corpus_summary"` and `"label_sheet"`.

## See also

[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "A run store"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
s <- hr_store(file.path(tempdir(), "store-tables"))
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
for (q in c("What was revenue?", "What were costs?")) {
  tr <- hr_trace()
  invisible(hr_call(cl, q, trace = tr))
  hr_store_put(s, tr, tags = "example")
}
runs <- hr_store_runs(s)
runs[, c("calls", "tokens_in", "spent_usd", "tags")]
#>   calls tokens_in spent_usd    tags
#> 1     1         7         0 example
#> 2     1         7         0 example
hr_store_steps(s, runs$uid[1])[, c("step", "label", "model", "tokens_in")]
#>   step label      model tokens_in
#> 1    1  call mock-model         7
hr_store_runs(s, since = "2000-01-01", tags = "example")$calls
#> [1] 1 1
unlink(s$path, recursive = TRUE)
```
