# Copy a run store into a database

`hr_store_import()` copies the runs, benchmarks and records of a store
made with
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
into a database you reach through DBI, so you can query them with SQL.
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
reads the database back with the store's readers. The directory stays
the record: import again after you put more objects into it.

## Usage

``` r
hr_store_import(store, con, uids = NULL, local = FALSE)
```

## Arguments

- store:

  An
  [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  or the path of one: the directory to copy.

- con:

  A DBI connection to SQLite or PostgreSQL, such as
  `DBI::dbConnect(RSQLite::SQLite(), "store.sqlite")`. It stays open.
  The tests use SQLite, and the schema also runs on PostgreSQL. MySQL,
  MariaDB and SQL Server refuse its keys on `TEXT` columns, so they need
  a schema of their own.

- uids:

  `NULL` to import everything the store holds, or the uids of runs,
  benchmarks and records to import. A benchmark brings its runs.

- local:

  For a SQLite connection, `TRUE` when the database file is on a local
  disk, to turn on write-ahead logging. Ignored for other databases.

## Value

A data frame, invisibly, with one row per object it looked at: `uid`,
`kind` (`"run"`, `"bench"` or a record kind) and `imported` (`TRUE` when
this call wrote it, `FALSE` when the database already held it).

## What it copies

Each object goes in one transaction: a run with its steps and signals, a
benchmark with its runs, arms and score rows, a record with its file. An
object the database already holds is skipped, since a uid names one
content, so importing twice adds no rows. When an object fails, its
transaction is rolled back: the database keeps every object imported
before it and no part of the one that failed, and the error has class
`hr_store_import_failed`. Import again to carry on. Every file is read
with its hash checked first, as the readers check it, so a changed file
is refused with `hr_store_corrupt` before anything of it is written.

The database takes the store's side, `content` and `mask` from the first
import, in its `schema_meta` table. Importing a store with other
settings into it is refused with an error of class
`hr_store_settings_differ`, so one database holds one side, as one
directory does. A store created with `content = "none"` writes no text
into its files, so its import holds none either.

A kind added with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
such as a corpus summary or a label sheet, is copied as the store's own
records are, and
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
reads it back as the directory does. The session must have the kind
registered: load the package that registers it. A store holding a kind
no one registered is refused with an error of class
`hr_store_unknown_kind` before anything is written.

## The tables

The first import creates schema version 1 from the package's
`store/sql/001.sql`, inside a transaction; a later version of harnessr
adds numbered files that run once each, in order. A database whose
`schema_meta` names a newer version is refused with an error of class
`hr_store_newer`.

- `schema_meta`:

  One row: `hr_schema_version`, `harnessr_version`, `created_utc`, and
  the store's `content`, `mask` and `holds`.

- `runs`:

  One row per stored snapshot, keyed by `uid`, as
  `hr_store_runs(all = TRUE)` returns them: a run put again after more
  calls has a row for each put, and the later row names the earlier one
  in `supersedes`. It has the columns of
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  `container` (0; a benchmark's own trace is in `benches`),
  `prices_as_of` (NULL), `config_json` and `meta_json`. To sum over
  runs, keep the latest snapshot of each:
  `WHERE uid NOT IN (SELECT supersedes FROM runs WHERE supersedes IS NOT NULL)`.

- `steps`:

  One row per step of each snapshot, keyed by `uid` and `seq` (its
  position in the run), so an earlier snapshot's steps appear again
  under the later snapshot's `uid`. It has the columns of
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md);
  `prompt_json`, `response_text` and `detail_json` hold the prompt,
  reply and detail, and `tokens_json` and `params_sent_json` the step's
  token record and request settings.

- `benches`, `arms` and `scores`:

  A benchmark's attributes, its arms, and its score rows with the
  columns of
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  keyed by `bench_uid` and `row_index` (the row's position in the
  benchmark).

- `objects`:

  One row per record, with the columns of
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md).
  A kind registered with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  has its row here too, its rows in `json` as the store file holds them,
  with the type of every column.

- `signals`:

  The
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  rows of each run, with the run's `uid`; `index` is `signal_index`.

- `human_score_rows` and the view `human_scores`:

  The rows of each
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  table in a heldout store: `item_id`, `rater_id`, `value` (as text),
  `value_num` (a number, or NULL for a text scale), `status`,
  `started_utc`, `completed_utc`, `seconds`, `rubric_sha256`,
  `source_sha256`, `object_uid` and `source_row`.

- `doc_rows`:

  Empty in this version. The rows of a registered kind stay in the
  `json` of its `objects` row, the one copy the readers check by its
  hash.

The keys of `steps`, `scores`, `doc_rows` and `human_score_rows` are
positions in the file: `seq`, `row_index` and `source_row`. The store's
readers do not check that step numbers, or a score row's `cluster`,
`item`, `arm` and `run`, are unique, so a key on those values could
refuse a file the readers accept. SQL does not enforce them either.
`signals` is keyed on the step number, the signal and its index, so an
edited trace that has signals and whose step numbers are missing or
repeated can be refused here, though the store's readers accept it.

The `file_json` and `steps_file_json` columns of `runs`, `file_json` of
`benches` and `json` of `objects` hold each store file's text as it was
written. Times are UTC text, flags are 0 or 1, and JSON is text.

## SQLite

On a SQLite connection the import sets `PRAGMA synchronous = NORMAL` and
a busy timeout of 10 seconds, so a second process waits for a lock
rather than failing. With `local = TRUE` it also turns on write-ahead
logging (`PRAGMA journal_mode = WAL`), which lets readers work while an
import writes. Write-ahead logging needs every process on one machine,
so leave `local = FALSE` for a file on a network drive.

## See also

[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Querying a store with SQL"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
if (requireNamespace("RSQLite", quietly = TRUE)) {
  s <- hr_store(file.path(tempdir(), "store-import"))
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  hr_store_put(s, tr, tags = "example")

  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  hr_store_import(s, con)
  print(DBI::dbGetQuery(con, "SELECT run_id, calls, tokens_in, spent_usd FROM runs"))

  # A second import finds everything there and adds nothing.
  print(hr_store_import(s, con)$imported)
  DBI::dbDisconnect(con)
  unlink(s$path, recursive = TRUE)
}
#>                          run_id calls tokens_in spent_usd
#> 1 run_20261231210459.125_135403     1         7         0
#> [1] FALSE
```
