# Read a store from a database

`hr_store_db()` opens a database that
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
filled as a store the readers take:
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
and
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
return from it the same columns, types and values they return from the
directory, and check each object's hash as they do there. It only reads:
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
refuses it with an error of class `hr_store_read_only`, since the
directory is the record.

## Usage

``` r
hr_store_db(con)

# S3 method for class 'hr_store_db'
print(x, ...)
```

## Arguments

- con:

  A DBI connection to a database
  [`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  wrote. It stays open; the store reads through it until you disconnect.

- x:

  An `hr_store_db`.

- ...:

  Ignored.

## Value

An `hr_store_db`, which is also an `hr_store`: a list of `con`, `holds`,
`content`, `mask`, `created_utc` (when the schema was made), `harnessr`
(the version that made it) and `hr_schema_version`.

## Details

A database with no harnessr schema, or with the schema but no store
imported yet, is an error of class `hr_store_not_found`, and one whose
schema is newer than this version reads is an error of class
`hr_store_newer`. On a SQLite connection it sets a busy timeout of 10
seconds, so a read waits while an import holds a lock.

## Two sides in one server

A database holds one side, as a directory does. To keep the heldout side
from the runs in PostgreSQL, import each store into its own schema and
give each role access to one: the role a run uses reads the runs schema,
and the scoring step uses a role that reads both. The roles cover only
the database: the heldout store's directory still needs file permissions
that keep it from a run.
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
in "Querying a store with SQL", shows the statements.

## See also

[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
section "Querying a store with SQL"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
if (requireNamespace("RSQLite", quietly = TRUE)) {
  s <- hr_store(file.path(tempdir(), "store-db"))
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  for (q in c("What was revenue?", "What were costs?")) {
    tr <- hr_trace()
    invisible(hr_call(cl, q, trace = tr))
    hr_store_put(s, tr)
  }
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  hr_store_import(s, con)

  db <- hr_store_db(con)
  print(db)
  print(identical(hr_store_runs(db), hr_store_runs(s)))
  back <- hr_store_get(db, hr_store_runs(db)$uid[1])
  print(hr_trace_summary(back)[, c("calls", "tokens_in")])
  DBI::dbDisconnect(con)
  unlink(s$path, recursive = TRUE)
}
#> <hr_store_db> runs side, content full, not masked
#>   SQLiteConnection, schema version 1
#>   2 run(s), 0 benchmark(s), 0 other object(s)
#> [1] TRUE
#>   calls tokens_in
#> 1     1         7
```
