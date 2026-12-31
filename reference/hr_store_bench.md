# Rebuild a stored benchmark

`hr_store_bench()` reads a benchmark
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
wrote and rebuilds it as an `hr_bench` that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
and, with its reference,
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
use as they use the original. The rows, with the type of every column,
and the attributes come back
[`identical()`](https://rdrr.io/r/base/identical.html) to what was put,
as from
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).
Each run's trace is read from the store as
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
reads a run, and the benchmark's own trace is rebuilt by folding its
runs' steps in order, as
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
folded them; its counters are the ones it had. The traces are records of
class `c("hr_trace_saved", "gr_trace")`.

## Usage

``` r
hr_store_bench(store, uid)
```

## Arguments

- store:

  An
  [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  or the path of one.

- uid:

  A benchmark's uid.

## Value

An `hr_bench`. A file changed after it was written raises
`hr_store_corrupt`, and a uid the store does not hold as a benchmark
`hr_store_missing`.

## See also

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Benchmarks"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
ref <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva"),
  cluster = c("a", "a", "b", "b"), split = "test")
capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
cl <- hr_mock_client(function(messages, params) {
  capitals[[sub("Capital of ", "", messages[[1]]$content)]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
bench <- hr_benchmark(ask, ref, runs = 5, client = cl)

s <- hr_store(file.path(tempdir(), "store-bench"))
uid <- hr_store_put(s, bench)
back <- hr_store_bench(s, uid)
identical(back$correct, bench$correct)
#> [1] TRUE
nrow(hr_store_runs(s, parent_uid = uid))
#> [1] 20
unlink(s$path, recursive = TRUE)
```
