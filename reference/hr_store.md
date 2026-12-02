# Open or create a run store

A store is a directory of JSON files that keeps runs, benchmarks and the
records they are scored against, so you can list them, read them back
and replay them in a later session or on another machine. `hr_store()`
opens the store at `path`, creating it when it does not exist. Nothing
is written to a store unless you call
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md);
no run function takes a store.

## Usage

``` r
hr_store(
  path,
  content = c("full", "none"),
  mask = hr_options("mask_secrets"),
  holds = c("runs", "heldout"),
  create = TRUE
)

# S3 method for class 'hr_store'
print(x, ...)
```

## Arguments

- path:

  The store's directory. Required: there is no default place.

- content:

  `"full"`, the only content mode built so far. `"none"` is refused with
  `hr_store_not_yet`.

- mask:

  `TRUE` to mask key-shaped strings in what the store writes. Defaults
  to `hr_options("mask_secrets")`.

- holds:

  `"runs"` or `"heldout"`: which side the store holds.

- create:

  `TRUE` to create the store when `path` holds none.

- x:

  An `hr_store`.

- ...:

  Ignored.

## Value

An `hr_store`: a list of `path`, `holds`, `content`, `mask`,
`created_utc` and `harnessr`. When the store exists, these come from its
`store.json`; giving `content`, `mask` or `holds` that differ from them
is an error of class `hr_store_settings_differ`. A path with no store
and `create = FALSE` is an error of class `hr_store_not_found`, a
directory that holds other files and no `store.json` one of class
`hr_store_not_store`, and a `store.json` written by a newer harnessr one
of class `hr_store_newer`.

## Two sides

A store holds one side, chosen when it is created:

- `"runs"`:

  What a run produces: traces, benchmarks from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
  rubrics, contrast registrations, reports from
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  results.

- `"heldout"`:

  What a run is scored against and must not see: judge validation
  records, judge registrations from
  [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  and admissions from
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
  human scores from
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  review samples, references from
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  and signal calibrations.

Putting an object into a store of the other side, or reading one back
from it, is refused with an error of class `hr_store_wrong_side`. That
holds for runs and benchmarks as for records, and for the readers that
list them. Keep the two directories apart, and give the scoring step,
which reads both, the paths of both. A rubric that carries validation
records is split: see
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md).

## Content and masking

`content = "full"` keeps every prompt and reply, so a stored run replays
through
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md).
`content = "none"`, a store of counts, times and models without text, is
not built yet and is refused with an error of class `hr_store_not_yet`.
A full store over personal data is personal data itself. Erasing a run
means deleting the two files of every snapshot and every copy of it, and
erasing a benchmark's run means erasing the whole benchmark: see
"Erasing a run" in
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md).

With `mask = TRUE`, every string of a run and a benchmark written to the
store has its key-shaped parts replaced with `<masked>`, as
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
masks a trace under `hr_options(mask_secrets = TRUE)`, and each file
records how many it replaced. The trace in your session is left as it
was, and the replay keys a run recorded are never computed again from
masked text.

## The files

`store.json` holds `format` (`"harnessr-store"`), `hr_schema_version`
(1), `harnessr` (the version that created it), `holds`, `content`,
`mask` and `created_utc`. The objects live in `runs/`, `steps/`,
`benches/` and `objects/<kind>/`, one file each, named by its uid;
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
describes them. A store is safe to copy to another machine, and safe for
several processes to write at once: every file is written under a
temporary name and renamed, and two writes of one uid write the same
content.

## See also

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)

Other store:
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)

## Examples

``` r
s <- hr_store(file.path(tempdir(), "store-example"))
s
#> <hr_store> runs side, content full, not masked
#>   /tmp/RtmpacX10R/store-example
#>   0 run(s), 0 benchmark(s), 0 other object(s)

cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
uid <- hr_store_put(s, tr)
hr_store_runs(s)[, c("run_id", "calls", "tokens_in", "spent_usd")]
#>                          run_id calls tokens_in spent_usd
#> 1 run_20261202062459.340_c925a3     1         7         0

# A heldout store holds what the runs are scored against.
held <- hr_store(file.path(tempdir(), "heldout-example"), holds = "heldout")
held$holds
#> [1] "heldout"
unlink(c(s$path, held$path), recursive = TRUE)
```
