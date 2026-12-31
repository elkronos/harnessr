# Put a run, a benchmark or a record into a store

`hr_store_put()` writes `x` to the store and returns its uid. Putting
the same object again writes nothing and returns the same uid. Call it
after a run returns: a store takes no part in a run, and
`hr_store_put()` refuses to run inside a module's or step's function
(see "The writer guard").

## Usage

``` r
hr_store_put(store, x, name = NULL, tags = NULL)
```

## Arguments

- store:

  An
  [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  or the path of one.

- x:

  What to put: a trace, a benchmark, or one of the records above.

- name:

  `NULL`, or one string naming the object, written in its file.

- tags:

  `NULL`, or a character vector of labels, written in its file.

## Value

The uid, invisibly: 64 lowercase hex digits. For a rubric put into a
heldout store, the uids of its validation records.

## What can be put

- A trace:

  From
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md),
  a run, or
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).
  Written as `runs/<uid>.json`, a header with the run's fields, actor,
  settings, counters and run-time cost, and `steps/<uid>.json`, its
  steps with every prompt and reply.

- A benchmark:

  From
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  or
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).
  Each run's trace is stored as a run whose `parent_uid` is the
  benchmark's uid. The benchmark's file, `benches/<uid>.json`, holds its
  rows with the type of every column, its attributes, the uids of its
  runs in order and the benchmark's own trace as a container: its fields
  and counters, without the steps it took from its runs.
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  rebuilds it.

- Records:

  An
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
  a judge validation record, an
  [`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
  an
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  admission, an
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  registration,
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
  an
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
  an
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  calibration, an
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and an
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  result, each as `objects/<kind>/<uid>.json`. A rubric, a validation
  record, a judge registration, an admission and a contrast registration
  are written in their portable form, so their `rubric_sha256` and
  `record_sha256` survive the store. The others are written with the
  type of every value and come back
  [`identical()`](https://rdrr.io/r/base/identical.html).

- Registered kinds:

  An object of a kind added with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
  written as the rows its `to_record()` returns, in
  `objects/<kind>/<uid>.json`. For a
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  result that is its summary rows: each document's name, answer text
  (and premise, when the recipe checks premises), status, counts and
  cost. The answer objects, their sources, the traces and the document
  text stay out. A label sheet is written whole, with its attributes.

In a store created with `content = "none"`, a trace and a benchmark are
written without their text, and records are refused with an error of
class `hr_store_content_none`: see
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
for what such a store keeps.

Anything else is refused with an error of class `hr_store_unknown_kind`,
and an object that holds a function, an environment or another value a
file has no type for with `hr_store_unsupported`.

A rubric belongs on the runs side and its validation records on the
heldout side. Put a rubric that carries records into a runs store and
the rubric is written without them, with a warning of class
`hr_store_split`; put it into a heldout store and each record is written
as its own object, linked to the rubric by `rubric_sha256`, and the uids
of the records are returned. A rubric with no records put into a heldout
store is refused with `hr_store_wrong_side`, as is any other object of
the other side.

## uids and snapshots

A uid is the SHA-256 of the file's canonical JSON without `uid`,
`stored_utc` and `harnessr` (the package version), so it covers
everything else the file holds, `name`, `tags` and the mask setting
included. A run header holds `steps_sha256`, the hash of its steps file,
so the run's uid covers its steps. Two files leave out one more field. A
steps file is named by its run's uid and checked by its own
`steps_sha256`, the hash of the file without that field. A benchmark's
uid leaves out `child_uids`, the uids of its runs, which are made from
the benchmark's uid; each run's entry in `children` holds a hash of the
run that the benchmark's uid does cover. Every reader computes the hash
again and refuses a file that no longer matches with an error of class
`hr_store_corrupt`. A uid uses no random numbers, so a put leaves
`.Random.seed` as it was.

A trace put again after more requests were recorded on it is a new
snapshot with a new uid. When an earlier snapshot has the same `run_id`
and start time, the same mask setting, and steps that begin the new
steps, the new header names it in `supersedes`;
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
then lists the latest snapshot only, unless `all = TRUE`. A trace put
under another mask setting, or one that is not a continuation, is a run
of its own, and so is a trace put again with no new requests under
another `name` or `tags`: both entries stay in the default listing. The
same trace put by another harnessr version has the same uid, since the
version is not hashed, and is not written again. A run read back with
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
and put into the same store with the same `name` and `tags` returns its
own uid, and so does a benchmark read back with
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
and put back unchanged: its runs are not written again.

## Every file

Each file is one JSON object in canonical form with a final newline:
`format` (`"harnessr-store-object"`), `hr_schema_version` (1),
`harnessr`, `uid`, `kind`, `stored_utc`, `content`, `mask`, `masked`
(how many strings masking replaced; in a run header, for the whole run),
`name`, `tags`, and the fields of its kind. A file is written to
`<file>.tmp-<pid>-<uid>` and renamed, steps before their header and runs
before their benchmark; readers skip temporary files. There is no shared
index and no lock.

## Erasing a run

A run is two files, `runs/<uid>.json` and `steps/<uid>.json`, and each
snapshot of it is a full copy: deleting the latest snapshot leaves every
prompt and reply in the earlier ones. The same trace put under another
`name` or `tags` is a run of its own with no `supersedes`, and holds the
same prompts too. Every snapshot and every such copy has the run's
`run_id`, so `hr_store_runs(store, all = TRUE, run_id = id)` lists them
all. To erase a run, delete both files of each run it lists.

A benchmark's runs are read with it, so
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
refuses a benchmark with one of its runs deleted with an error of class
`hr_store_corrupt`. To erase a benchmark's run, erase the whole
benchmark: delete `benches/<uid>.json` and both files of every run whose
`parent_uid` is its uid.

## Masking and replay

In a store created with `mask = TRUE`, each string of a run and a
benchmark, its `name` and `tags` included, is masked as
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
masks a trace, and `masked` records how many parts were replaced. A step
keeps the `replay_key` it recorded from the prompt as it was sent, so a
masked run replays. A step recorded before replay keys existed (readgpt
0.6.0) is looked up by its prompt at replay; when masking changed such a
prompt, the run is stored with `replayable = FALSE` and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
refuses it with an error of class `hr_store_unreplayable`. A record (a
rubric, a judge validation, a registration and the other objects) is
written unchanged: masking would change what its hash covers. In a
masked store, a record that holds a key-shaped string, in its `name` or
`tags` too, is refused with `hr_store_unmaskable`.

## The writer guard

`hr_store_put()` refuses, with an error of class `hr_store_inside_run`,
a call made while a module's or step's function runs: an arm or a chain
in
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
a step, a reader, segmenter, extractor, cleaner or embedder, or a module
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
runs. It looks for a marker those places leave on the call stack, and
for a registered module's function on the stack. The guard catches code
that couples a run, by accident, to the records it is scored against. It
is not a security boundary: work sent to a parallel worker and a
callback run later have no marker above them, and nothing in R stops a
process from opening both directories. To keep the heldout side from a
run, give the two stores to different users with file permissions, and
run the scoring step as a user who can read both.

## See also

[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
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
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
s <- hr_store(file.path(tempdir(), "store-put"))
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
uid <- hr_store_put(s, tr, name = "revenue", tags = "example")
identical(hr_store_put(s, tr, name = "revenue", tags = "example"), uid)
#> [1] TRUE

# The run replays from the store, with no client.
back <- hr_store_get(s, uid)
hr_call(hr_replay_client(back), "What was revenue?")$text
#> [1] "Revenue was 45.2 million dollars."

# A heldout record is refused by a runs store.
ref <- hr_reference(items = list(q1 = "France"), labels = "Paris", cluster = "a")
try(hr_store_put(s, ref))
#> Error in hr_store_put(s, ref) : 
#>   A reference belongs in a heldout store, and this store holds the runs side. Keep what a run is scored against apart from the runs: open a store with holds = "heldout" for it.
unlink(s$path, recursive = TRUE)
```
