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

  `"full"` to keep prompts and replies, or `"none"` to keep counts,
  tokens, times, models and costs without text (see the section on it
  below).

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

Kinds registered with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
join one side or the other. The document layer registers two: the
summary rows of a
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
result on the runs side, and label sheets from
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
and
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
on the heldout side. Putting an object into a store of the other side,
or reading one back from it, is refused with an error of class
`hr_store_wrong_side`. That holds for runs and benchmarks as for
records, and for the readers that list them. Keep the two directories
apart, and give the scoring step, which reads both, the paths of both. A
rubric that carries validation records is split: see
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md).

## Content and masking

`content = "full"` keeps every prompt and reply, so a stored run replays
through
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md).
A full store over personal data is personal data itself. Erasing a run
means deleting the two files of every snapshot and every copy of it, and
erasing a benchmark's run means erasing the whole benchmark: see
"Erasing a run" in
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md).
`content = "hashed"` is reserved for keyed hashes with a key you can
erase, and is refused with an error of class `hr_store_not_yet`.

## A store with content = "none"

`content = "none"` keeps the structure of each run and benchmark and
drops its text, so you can share run statistics over personal data. It
writes a field only when the field is on a fixed list, so a field a
later version adds is dropped until it is listed.

It keeps the run's id, start time and offset from UTC; the counters
(calls, cached calls, tokens in, out, reasoning, cached and embedding,
errors and steps); the run's cost and the cost a replay counted; whether
a limit stopped the run and which; the governor's limits; and a fixed
list of settings: the models, the API name, the token counter, the
limits, retries and timeouts, temperature and the flags. For each step
it keeps the number, kind, times, seconds, attempts, model asked for and
model that answered, `ok`, `cached`, `finish_reason`, the token counts
and their provenance, the cost it counted, the run it came from in a
benchmark, and the request settings that are numbers or names of a
model, an API or an effort level. A local step keeps only the numbers
and flags of its detail, under a fixed list of keys. An error keeps the
number of the step that failed.

It drops prompts and replies, error messages, the run's `meta` (where a
question, a document's name or a path is kept) apart from the harnessr
version, a step's `source` and `recipe`, the five actor fields, step
labels, the text of conversation and ledger notes, every other setting
(`api_base`, `cache_dir` and the header names among them), replay keys,
provider response ids and every hash of content: a request's schema
hash, the reference hash and the arms' hashes of a benchmark.

A benchmark keeps its numeric and logical columns and the columns
`cluster`, `item`, `arm`, `split`, `failure_kind`, `usd_provenance`,
`ledger_id` and `as_of`. Every other text column, `outcome` (what the
scorer saw) among them, is written as NA, and row names you set are
dropped. Its attributes keep `runs`, `split`, `seed` and each arm's
name, and an arm's parent arm when it is another arm of the table;
`reference_hash` is NA. An arm's version and the scorer's name are
dropped. Item, cluster and arm names and run ids are kept as the keys of
the tables, so do not put personal data in them. The `name` and `tags`
you pass to
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
are written as you give them.

A run from such a store is marked `replayable = FALSE`.
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
refuses it with an error of class `hr_store_unreplayable` (and
`hr_trace_no_content`), and
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
refuses a benchmark rebuilt from it with `hr_trace_no_content`.
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
and
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
give the counts, tokens, costs and times a full store gives. A run or
benchmark read from such a store and put into a store with
`content = "full"` is written there as `content = "none"` too.

Records are refused with an error of class `hr_store_content_none`: a
rubric, a contrast registration, a report from
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
and an
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
result each hold text, ids or a hash of their content, and a store
writes a record whole or not at all. A heldout store holds only records
(human scores hold rater ids, validation records hold labels, hashes and
the judge's prompt), so `holds = "heldout"` with `content = "none"` is
refused with the same class.

`content = "none"` does not anonymise the numbers. Token counts, times
and costs are kept exactly, and a count can tell someone who knows the
prompts which run is which.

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
content. When two processes create one store at once, the first to
finish sets its settings, and the other opens it as an existing store.

## See also

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "A run store"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
s <- hr_store(file.path(tempdir(), "store-example"))
s
#> <hr_store> runs side, content full, not masked
#>   /tmp/RtmpDgDZ3q/store-example
#>   0 run(s), 0 benchmark(s), 0 other object(s)

cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
uid <- hr_store_put(s, tr)
hr_store_runs(s)[, c("run_id", "calls", "tokens_in", "spent_usd")]
#>                          run_id calls tokens_in spent_usd
#> 1 run_20261231162723.561_25c9c4     1         7         0

# A heldout store holds what the runs are scored against.
held <- hr_store(file.path(tempdir(), "heldout-example"), holds = "heldout")
held$holds
#> [1] "heldout"
unlink(c(s$path, held$path), recursive = TRUE)
```
