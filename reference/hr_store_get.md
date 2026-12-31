# Read one object back from a store

`hr_store_get()` finds the uid among the store's runs, benchmarks and
records and rebuilds the object.

## Usage

``` r
hr_store_get(store, uid)
```

## Arguments

- store:

  An
  [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  or the path of one.

- uid:

  One uid, as
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  returned it or a reader lists it.

## Value

The object.

## Details

- A run comes back as a trace, read as
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads a saved trace: a record with class
  `c("hr_trace_saved", "gr_trace")` that takes no new requests. It
  replays through
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  unless it was stored with `replayable = FALSE` (see
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)).
  It has three fields more: `store_uid`, `replayable` and `parent_uid`.
  `masked_at_save` is the run's `masked` count. Keys inside its
  settings, steps and meta come back in sorted order, as the store wrote
  them. A run from a store created with `content = "none"` comes back
  without its text, with a field `content` set to `"none"`, and is not
  replayable.

- A benchmark comes back as
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  gives it.

- A judge validation record comes back with `origin = "file"` and its
  `record_sha256` checked, as from
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
  so
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  checks it by that hash and
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  refuses it unless you pass `trust = TRUE` or revalidate it.

- A judge registration comes back as from
  [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
  and an admission as
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  made it, each with `origin = "file"` and its `record_sha256` checked.
  A registration read back is one
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  take as `registration`.

- A contrast registration comes back with `origin = "file"` and its
  `record_sha256`, which
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  checks in place of its `hash`.

- A rubric comes back as from
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
  with no validation records.

- A reference comes back with its lock as it was when it was put: a
  reference a benchmark had begun to score stays locked.

- An object of a kind registered with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  comes back as its `from_record()` makes it from the stored rows, or as
  the rows when it has none: the summary rows of a
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  result, and a label sheet
  [`identical()`](https://rdrr.io/r/base/identical.html) to what was
  put.

- Every other record comes back
  [`identical()`](https://rdrr.io/r/base/identical.html) to what was
  put.

`hr_store_get()` computes the hash of every file it reads again. A file
changed after it was written is refused with an error of class
`hr_store_corrupt`, a run, benchmark or record of the other side, copied
into the directory by hand, with `hr_store_wrong_side`, a file from a
newer harnessr with `hr_store_newer`, and a file of a kind not
registered in this session with `hr_store_unknown_kind`: load the
package that registered the kind with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
or, for a store a newer harnessr wrote, update harnessr. It reads JSON
only: an R serialisation in a store file is refused with
`hr_store_corrupt` and `hr_file_rds`. A uid the store does not hold is
an error of class `hr_store_missing`.

A whole number no double holds, such as a long 64-bit id in a run's
`meta`, is stored and read back as text with every digit.

## See also

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Reading a run back"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
s <- hr_store(file.path(tempdir(), "store-get"))
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
uid <- hr_store_put(s, tr)
back <- hr_store_get(s, uid)
hr_trace_summary(back)[, c("calls", "tokens_in", "tokens_out")]
#>   calls tokens_in tokens_out
#> 1     1         7         13
unlink(s$path, recursive = TRUE)
```
