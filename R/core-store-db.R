# core-store-db.R: a run store copied into a database through DBI, and read
# back from it.
#
# The directory is the record (hr_store()). hr_store_import() copies it
# through a DBI connection (tested on SQLite, written for PostgreSQL too),
# one transaction per run, benchmark or record, so SQL
# can query it; hr_store_db() hands that database to the same readers. The
# database never takes writes from a run, and hr_store_put() refuses a
# database store: import is the only way in.
#
# Each table row keeps the text of the store file it came from, and the
# readers read that text with the same checks as a file on disk
# (store_read_bytes(), core-store-file.R), so a reader gives the same data
# frame from either. The typed columns beside it copy values out for SQL.
#
# The schema is inst/store/sql/NNN.sql, run forward only, each file inside
# DBI::dbWithTransaction(). Every statement that carries a value passes it
# as a parameter. DBI and RSQLite are suggested packages: nothing here runs
# unless the caller hands over a connection.

#' The newest database schema this version reads and writes.
#' @noRd
.hr_store_db_version <- 1L

#' How long a SQLite connection waits for a lock before it fails, in
#' milliseconds.
#' @noRd
.hr_store_db_busy_ms <- 10000L

#' Copy a run store into a database
#'
#' `hr_store_import()` copies the runs, benchmarks and records of a store
#' made with [hr_store()] into a database you reach through DBI, so you can
#' query them with SQL. [hr_store_db()] reads the database back with the
#' store's readers. The directory stays the record: import again after you
#' put more objects into it.
#'
#' @section What it copies:
#' Each object goes in one transaction: a run with its steps and signals, a
#' benchmark with its runs, arms and score rows, a record with its file. An
#' object the database already holds is skipped, since a uid names one
#' content, so importing twice adds no rows. When an object fails, its
#' transaction is rolled back: the database keeps every object imported
#' before it and no part of the one that failed, and the error has class
#' `hr_store_import_failed`. Import again to carry on. Every file is read
#' with its hash checked first, as the readers check it, so a changed file is
#' refused with `hr_store_corrupt` before anything of it is written.
#'
#' The database takes the store's side, `content` and `mask` from the first
#' import, in its `schema_meta` table. Importing a store with other settings
#' into it is refused with an error of class `hr_store_settings_differ`, so
#' one database holds one side, as one directory does. A store created with
#' `content = "none"` writes no text into its files, so its import holds
#' none either.
#'
#' A kind added with [hr_register_store_kind()], such as a corpus summary or
#' a label sheet, is copied as the store's own records are, and
#' [hr_store_db()] reads it back as the directory does. The session must
#' have the kind registered: load the package that registers it. A store
#' holding a kind no one registered is refused with an error of class
#' `hr_store_unknown_kind` before anything is written.
#'
#' @section The tables:
#' The first import creates schema version 1 from the package's
#' `store/sql/001.sql`, inside a transaction; a later version of harnessr adds
#' numbered files that run once each, in order. A database whose
#' `schema_meta` names a newer version is refused with an error of class
#' `hr_store_newer`.
#' \describe{
#'   \item{`schema_meta`}{One row: `hr_schema_version`, `harnessr_version`,
#'     `created_utc`, and the store's `content`, `mask` and `holds`.}
#'   \item{`runs`}{One row per stored snapshot, keyed by `uid`, as
#'     `hr_store_runs(all = TRUE)` returns them: a run put again after more
#'     calls has a row for each put, and the later row names the earlier one
#'     in `supersedes`. It has the columns of [hr_store_runs()], `container`
#'     (0; a benchmark's own trace is in `benches`), `prices_as_of` (NULL),
#'     `config_json` and `meta_json`. To sum over runs, keep the latest
#'     snapshot of each:
#'     `WHERE uid NOT IN (SELECT supersedes FROM runs WHERE supersedes IS NOT NULL)`.}
#'   \item{`steps`}{One row per step of each snapshot, keyed by `uid` and
#'     `seq` (its position in the run), so an earlier snapshot's steps appear
#'     again under the later snapshot's `uid`. It has the columns of
#'     [hr_store_steps()]; `prompt_json`,
#'     `response_text` and `detail_json` hold the prompt, reply and detail,
#'     and `tokens_json` and `params_sent_json` the step's token record and
#'     request settings.}
#'   \item{`benches`, `arms` and `scores`}{A benchmark's attributes, its arms,
#'     and its score rows with the columns of [hr_store_scores()], keyed by
#'     `bench_uid` and `row_index` (the row's position in the benchmark).}
#'   \item{`objects`}{One row per record, with the columns of
#'     [hr_store_objects()]. A kind registered with
#'     [hr_register_store_kind()] has its row here too, its rows in `json`
#'     as the store file holds them, with the type of every column.}
#'   \item{`signals`}{The [hr_signals()] rows of each run, with the run's
#'     `uid`; `index` is `signal_index`.}
#'   \item{`human_score_rows` and the view `human_scores`}{The rows of each
#'     [hr_scores()] table in a heldout store: `item_id`, `rater_id`, `value`
#'     (as text), `value_num` (a number, or NULL for a text scale), `status`,
#'     `started_utc`, `completed_utc`, `seconds`, `rubric_sha256`,
#'     `source_sha256`, `object_uid` and `source_row`.}
#'   \item{`doc_rows`}{Empty in this version. The rows of a registered
#'     kind stay in the `json` of its `objects` row, the one copy the
#'     readers check by its hash.}
#' }
#' The keys of `steps`, `scores`, `doc_rows` and `human_score_rows` are
#' positions in the file: `seq`, `row_index` and `source_row`. The store's
#' readers do not check that step numbers, or a score row's
#' `cluster`, `item`, `arm` and `run`, are unique, so a key on those values
#' could refuse a file the readers accept. SQL does not enforce them either.
#' `signals` is keyed on the step number, the signal and its index, so an
#' edited trace that has signals and whose step numbers are missing or
#' repeated can be refused here, though the store's readers accept it.
#'
#' The `file_json` and `steps_file_json` columns of `runs`, `file_json` of
#' `benches` and `json` of `objects` hold each store file's text as it was
#' written. Times are UTC text, flags are 0 or 1, and JSON is text.
#'
#' @section SQLite:
#' On a SQLite connection the import sets `PRAGMA synchronous = NORMAL` and
#' a busy timeout of 10 seconds, so a second process waits for a lock rather
#' than failing. With `local = TRUE` it also turns on write-ahead logging
#' (`PRAGMA journal_mode = WAL`), which lets readers work while an import
#' writes. Write-ahead logging needs every process on one machine, so leave
#' `local = FALSE` for a file on a network drive.
#'
#' @param store An [hr_store()], or the path of one: the directory to copy.
#' @param con A DBI connection to SQLite or PostgreSQL, such as
#'   `DBI::dbConnect(RSQLite::SQLite(), "store.sqlite")`. It stays open. The
#'   tests use SQLite, and the schema also runs on PostgreSQL. MySQL,
#'   MariaDB and SQL Server refuse its keys on `TEXT` columns, so they need
#'   a schema of their own.
#' @param uids `NULL` to import everything the store holds, or the uids of
#'   runs, benchmarks and records to import. A benchmark brings its runs.
#' @param local For a SQLite connection, `TRUE` when the database file is on
#'   a local disk, to turn on write-ahead logging. Ignored for other
#'   databases.
#' @return A data frame, invisibly, with one row per object it looked at:
#'   `uid`, `kind` (`"run"`, `"bench"` or a record kind) and `imported`
#'   (`TRUE` when this call wrote it, `FALSE` when the database already held
#'   it).
#' @seealso [hr_store_db()], [hr_store()], [hr_store_put()],
#'   `vignette("sharing")`, section "Querying a store with SQL"
#' @family store
#' @export
#' @examples
#' if (requireNamespace("RSQLite", quietly = TRUE)) {
#'   s <- hr_store(file.path(tempdir(), "store-import"))
#'   cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#'   tr <- hr_trace()
#'   invisible(hr_call(cl, "What was revenue?", trace = tr))
#'   hr_store_put(s, tr, tags = "example")
#'
#'   con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
#'   hr_store_import(s, con)
#'   print(DBI::dbGetQuery(con, "SELECT run_id, calls, tokens_in, spent_usd FROM runs"))
#'
#'   # A second import finds everything there and adds nothing.
#'   print(hr_store_import(s, con)$imported)
#'   DBI::dbDisconnect(con)
#'   unlink(s$path, recursive = TRUE)
#' }
hr_store_import <- function(store, con, uids = NULL, local = FALSE) {
  store_guard("hr_store_import()")
  store_db_need()
  if (inherits(store, "hr_store_db")) {
    gr_abort("`store` must be a directory store from hr_store(), not a database.",
             class = "gr_bad_setting")
  }
  store <- store_open(store)
  store_db_check_con(con)
  if (!is.null(uids) && (!is.character(uids) || anyNA(uids) ||
                         !all(grepl("^[0-9a-f]{64}$", uids)))) {
    gr_abort("`uids` must be NULL or uids: 64 lowercase hex digits each.",
             class = "gr_bad_setting")
  }
  if (!is.logical(local) || length(local) != 1L || is.na(local)) {
    gr_abort("`local` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  # A kind registered with hr_register_store_kind() is imported as the
  # store's own records are. One no one registered in this session stops the
  # import before anything is written, tables included, since its rows
  # cannot be checked.
  kinds <- store_object_kinds(store)
  odd <- setdiff(kinds, setdiff(names(store_kinds()), c("run", "bench")))
  if (length(odd)) store_unknown_kind(odd[1])

  store_db_sqlite(con, write = TRUE, local = local)
  store_db_migrate(con)
  store_db_bind(con, store)
  benches <- store_uids(store, "bench")
  runs <- store_uids(store, "run")
  records <- lapply(kinds, function(k) store_uids(store, "object", k))
  names(records) <- kinds
  if (!is.null(uids)) {
    held <- c(benches, runs, unlist(records, use.names = FALSE))
    missing_u <- setdiff(uids, held)
    if (length(missing_u)) {
      gr_abort(sprintf("The store at %s holds no object with uid %s.", store$path, missing_u[1]),
               class = "hr_store_missing")
    }
    benches <- intersect(benches, uids)
    runs <- intersect(runs, uids)
    records <- lapply(records, intersect, uids)
  }

  done <- list()
  add <- function(uid, kind, imported) {
    done[[length(done) + 1L]] <<- list(uid = uid, kind = kind, imported = imported)
  }
  for (b in benches) {
    out <- store_db_import_one(con, sprintf("benchmark %s", b), store_db_put_bench(con, store, b))
    for (u in out$runs) add(u, "run", TRUE)
    add(b, "bench", out$imported)
  }
  seen <- vapply(done, function(d) d$uid, character(1))
  for (r in setdiff(runs, seen)) {
    add(r, "run", store_db_import_one(con, sprintf("run %s", r), store_db_put_run(con, store, r)))
  }
  for (k in names(records)) {
    for (u in records[[k]]) {
      add(u, k, store_db_import_one(con, sprintf("%s %s", gsub("_", " ", k), u),
                                    store_db_put_object(con, store, u, k)))
    }
  }
  out <- data.frame(uid = vapply(done, function(d) d$uid, character(1)),
                    kind = vapply(done, function(d) d$kind, character(1)),
                    imported = vapply(done, function(d) d$imported, logical(1)),
                    stringsAsFactors = FALSE)
  invisible(out)
}

#' Read a store from a database
#'
#' `hr_store_db()` opens a database that [hr_store_import()] filled as a
#' store the readers take: [hr_store_runs()], [hr_store_steps()],
#' [hr_store_scores()], [hr_store_objects()], [hr_store_get()] and
#' [hr_store_bench()] return from it the same columns, types and values they
#' return from the directory, and check each object's hash as they do there.
#' It only reads: [hr_store_put()] refuses it with an error of class
#' `hr_store_read_only`, since the directory is the record.
#'
#' A database with no harnessr schema, or with the schema but no store
#' imported yet, is an error of class `hr_store_not_found`, and one whose
#' schema is newer than this version reads is an error of class
#' `hr_store_newer`. On a SQLite connection it sets a busy timeout of 10
#' seconds, so a read waits while an import holds a lock.
#'
#' @section Two sides in one server:
#' A database holds one side, as a directory does. To keep the heldout side
#' from the runs in PostgreSQL, import each store into its own schema and
#' give each role access to one: the role a run uses reads the runs schema,
#' and the scoring step uses a role that reads both. The roles cover only
#' the database: the heldout store's directory still needs file permissions
#' that keep it from a run. `vignette("sharing")`, in "Querying a store
#' with SQL", shows the statements.
#'
#' @param con A DBI connection to a database [hr_store_import()] wrote. It
#'   stays open; the store reads through it until you disconnect.
#' @return An `hr_store_db`, which is also an `hr_store`: a list of `con`,
#'   `holds`, `content`, `mask`, `created_utc` (when the schema was made),
#'   `harnessr` (the version that made it) and `hr_schema_version`.
#' @seealso [hr_store_import()], [hr_store_runs()], [hr_store_get()],
#'   `vignette("sharing")`, section "Querying a store with SQL"
#' @family store
#' @export
#' @examples
#' if (requireNamespace("RSQLite", quietly = TRUE)) {
#'   s <- hr_store(file.path(tempdir(), "store-db"))
#'   cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#'   for (q in c("What was revenue?", "What were costs?")) {
#'     tr <- hr_trace()
#'     invisible(hr_call(cl, q, trace = tr))
#'     hr_store_put(s, tr)
#'   }
#'   con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
#'   hr_store_import(s, con)
#'
#'   db <- hr_store_db(con)
#'   print(db)
#'   print(identical(hr_store_runs(db), hr_store_runs(s)))
#'   back <- hr_store_get(db, hr_store_runs(db)$uid[1])
#'   print(hr_trace_summary(back)[, c("calls", "tokens_in")])
#'   DBI::dbDisconnect(con)
#'   unlink(s$path, recursive = TRUE)
#' }
hr_store_db <- function(con) {
  store_db_need()
  store_db_check_con(con)
  store_db_sqlite(con, write = FALSE, local = FALSE)
  store_db_open(con)
}

#' @rdname hr_store_db
#' @param x An `hr_store_db`.
#' @param ... Ignored.
#' @export
print.hr_store_db <- function(x, ...) {
  cat(sprintf("<hr_store_db> %s side, content %s, %s\n", x$holds, x$content,
              if (isTRUE(x$mask)) "masked" else "not masked"))
  cat(sprintf("  %s, schema version %d\n", class(x$con)[1], x$hr_schema_version))
  n <- vapply(c("runs", "benches", "objects"), function(t) {
    as.integer(store_db_query(x$con, sprintf("SELECT COUNT(*) AS n FROM %s", t))$n)
  }, integer(1))
  cat(sprintf("  %d run(s), %d benchmark(s), %d other object(s)\n", n[["runs"]], n[["benches"]],
              n[["objects"]]))
  invisible(x)
}

# ---- connection, schema and settings -------------------------------------------

#' Stop unless DBI is installed.
#' @noRd
store_db_need <- function() {
  if (!requireNamespace("DBI", quietly = TRUE)) {
    gr_abort(paste0("A store in a database needs the 'DBI' package and a driver such as ",
                    "'RSQLite'. Install them with install.packages(c('DBI', 'RSQLite'))."),
             class = "gr_missing_dep")
  }
  invisible(TRUE)
}

#' @noRd
store_db_check_con <- function(con) {
  if (!inherits(con, "DBIConnection") || !DBI::dbIsValid(con)) {
    gr_abort("`con` must be an open DBI connection.", class = "gr_bad_setting")
  }
  invisible(TRUE)
}

#' The SQLite settings: a busy timeout always, `synchronous = NORMAL` for a
#' writer, and write-ahead logging only when the caller says the file is
#' local. Other databases are left as they are.
#' @noRd
store_db_sqlite <- function(con, write, local) {
  if (!inherits(con, "SQLiteConnection")) return(invisible(FALSE))
  DBI::dbGetQuery(con, sprintf("PRAGMA busy_timeout = %d", .hr_store_db_busy_ms))
  if (write) DBI::dbExecute(con, "PRAGMA synchronous = NORMAL")
  if (write && local) DBI::dbGetQuery(con, "PRAGMA journal_mode = WAL")
  invisible(TRUE)
}

#' A query with its values passed as parameters. `?` marks each value; for
#' PostgreSQL through RPostgres, whose placeholders are numbered, the marks
#' become `$1`, `$2` and so on. No statement here holds a `?` of its own.
#' @noRd
store_db_query <- function(con, sql, params = list()) {
  if (!length(params)) return(DBI::dbGetQuery(con, sql))
  DBI::dbGetQuery(con, store_db_placeholders(con, sql), params = unname(params))
}

#' @noRd
store_db_execute <- function(con, sql, params = list()) {
  if (!length(params)) return(DBI::dbExecute(con, sql))
  DBI::dbExecute(con, store_db_placeholders(con, sql), params = unname(params))
}

#' @noRd
store_db_placeholders <- function(con, sql) {
  if (!inherits(con, "PqConnection")) return(sql)
  parts <- strsplit(sql, "?", fixed = TRUE)[[1]]
  n <- length(parts) - !endsWith(sql, "?")
  out <- parts[1L]
  for (i in seq_len(n)) out <- paste0(out, "$", i, if (i + 1L <= length(parts)) parts[i + 1L] else "")
  out
}

#' Rows appended to a table, through DBI::dbAppendTable(), which passes
#' every value as a parameter. Logical columns go in as 0 and 1.
#' @noRd
store_db_append <- function(con, table, df) {
  if (!nrow(df)) return(invisible(0L))
  for (n in names(df)) if (is.logical(df[[n]])) df[[n]] <- as.integer(df[[n]])
  DBI::dbAppendTable(con, table, df)
}

#' The schema version a database holds: 0 when it has no schema_meta.
#' @noRd
store_db_version <- function(con) {
  if (!DBI::dbExistsTable(con, "schema_meta")) return(0L)
  v <- store_db_query(con, "SELECT hr_schema_version FROM schema_meta")
  if (nrow(v) != 1L || is.na(v[[1]][1])) {
    gr_abort("The database's schema_meta table does not hold one row with a schema version.",
             class = "hr_store_corrupt")
  }
  as.integer(v[[1]][1])
}

#' Stop when a database's schema is newer than this version reads.
#' @noRd
store_db_check_version <- function(found) {
  if (found > .hr_store_db_version) {
    gr_abort(sprintf(paste0("The database holds a harnessr store schema of version %d, newer than ",
                            "this harnessr reads (%d). Update harnessr to use it."),
                     found, .hr_store_db_version),
             class = c("hr_store_newer", "hr_file_newer", "hr_file_error"),
             found = found, known = .hr_store_db_version)
  }
  invisible(found)
}

#' The numbered migration files this version ships, named by their number.
#' @noRd
store_db_migrations <- function() {
  dir <- system.file("store", "sql", package = "harnessr")
  files <- list_files(dir, pattern = "^[0-9]{3}\\.sql$", full.names = TRUE)
  names(files) <- as.integer(sub("\\.sql$", "", basename(files)))
  files[order(as.integer(names(files)))]
}

#' The statements of a migration file: comment lines dropped, split on the
#' semicolons that end them.
#' @noRd
store_db_statements <- function(path) {
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  lines <- lines[!grepl("^\\s*--", lines)]
  parts <- trimws(strsplit(paste(lines, collapse = "\n"), ";", fixed = TRUE)[[1]])
  parts[nzchar(parts)]
}

#' Bring a database's schema up to this version: each migration newer than
#' the database runs once, inside a transaction, and records its number.
#' @noRd
store_db_migrate <- function(con) {
  found <- store_db_check_version(store_db_version(con))
  files <- store_db_migrations()
  for (n in names(files)) {
    v <- as.integer(n)
    if (v <= found || v > .hr_store_db_version) next
    DBI::dbWithTransaction(con, {
      for (sql in store_db_statements(files[[n]])) DBI::dbExecute(con, sql)
      if (v == 1L) {
        store_db_execute(con, paste0("INSERT INTO schema_meta (hr_schema_version, ",
                                     "harnessr_version, created_utc) VALUES (?, ?, ?)"),
                         list(v, as.character(utils::packageVersion("harnessr")),
                              utc_stamp(Sys.time())))
      } else {
        store_db_execute(con, "UPDATE schema_meta SET hr_schema_version = ?", list(v))
      }
    })
  }
  invisible(TRUE)
}

#' Record the store's side, content and mask in a new database, or check
#' them against the ones it holds.
#' @noRd
store_db_bind <- function(con, store) {
  meta <- store_db_query(con, "SELECT holds, content, mask FROM schema_meta")
  if (is.na(meta$holds[1])) {
    DBI::dbWithTransaction(con, {
      store_db_execute(con, "UPDATE schema_meta SET holds = ?, content = ?, mask = ?",
                       list(store$holds, store$content, as.integer(isTRUE(store$mask))))
    })
    return(invisible(TRUE))
  }
  have <- list(holds = meta$holds[1], content = meta$content[1],
               mask = isTRUE(as.logical(meta$mask[1])))
  for (f in names(have)) {
    if (!identical(have[[f]], if (f == "mask") isTRUE(store$mask) else store[[f]])) {
      gr_abort(sprintf(paste0("The database holds a store with %s = %s, and this store has %s. ",
                              "Import it into another database."),
                       f, format(have[[f]]), format(store[[f]])),
               class = "hr_store_settings_differ")
    }
  }
  invisible(TRUE)
}

#' A database store, its schema and settings read and checked.
#' @noRd
store_db_open <- function(con) {
  if (!DBI::dbExistsTable(con, "schema_meta")) {
    gr_abort("The database holds no harnessr store. Copy one into it with hr_store_import().",
             class = "hr_store_not_found")
  }
  version <- store_db_check_version(store_db_version(con))
  meta <- store_db_query(con, paste0("SELECT harnessr_version, created_utc, content, mask, ",
                                     "holds FROM schema_meta"))
  if (is.na(meta$holds[1])) {
    gr_abort(paste0("The database has a harnessr schema but no store imported yet. Copy one ",
                    "into it with hr_store_import()."),
             class = "hr_store_not_found")
  }
  structure(list(con = con, holds = meta$holds[1], content = meta$content[1],
                 mask = isTRUE(as.logical(meta$mask[1])),
                 created_utc = as_chr1(meta$created_utc[1], NA_character_),
                 harnessr = as_chr1(meta$harnessr_version[1], NA_character_),
                 hr_schema_version = version),
            class = c("hr_store_db", "hr_store"))
}

# ---- reading files back ---------------------------------------------------------

#' The table and column that hold each file type's text.
#' @noRd
store_db_column <- function(type) {
  switch(type, run = c("runs", "file_json"), steps = c("runs", "steps_file_json"),
         bench = c("benches", "file_json"), object = c("objects", "json"))
}

#' The uids a database holds of one file type, sorted; only `uid` when given.
#' @noRd
store_db_uids <- function(store, type, kind = NULL, uid = NULL) {
  tc <- store_db_column(type)
  where <- character(0)
  params <- list()
  if (type == "object") {
    where <- c(where, "kind = ?")
    params <- c(params, list(kind))
  }
  if (!is.null(uid)) {
    where <- c(where, "uid = ?")
    params <- c(params, list(uid))
  }
  sql <- sprintf("SELECT uid FROM %s%s", tc[1],
                 if (length(where)) paste0(" WHERE ", paste(where, collapse = " AND ")) else "")
  sort(as.character(store_db_query(store$con, sql, params)$uid), method = "radix")
}

#' Files of one type read back from a database and checked as files are: one
#' uid, or every one when `uid` is NULL, in uid order.
#' @noRd
store_db_fetch <- function(store, type, uid = NULL, kind = NULL) {
  tc <- store_db_column(type)
  where <- character(0)
  params <- list()
  if (type == "object") {
    where <- c(where, "kind = ?")
    params <- c(params, list(kind))
  }
  if (!is.null(uid)) {
    where <- c(where, "uid = ?")
    params <- c(params, list(uid))
  }
  sql <- sprintf("SELECT uid, %s AS text FROM %s%s", tc[2], tc[1],
                 if (length(where)) paste0(" WHERE ", paste(where, collapse = " AND ")) else "")
  rows <- store_db_query(store$con, sql, params)
  if (!is.null(uid) && !nrow(rows)) {
    w <- store_where(type, uid, kind)
    store_corrupt(w, "it is missing", w)
  }
  rows <- rows[order(rows$uid, method = "radix"), , drop = FALSE]
  lapply(seq_len(nrow(rows)), function(i) {
    u <- as.character(rows$uid[i])
    w <- store_where(type, u, kind)
    text <- rows$text[i]
    if (!is.character(text) || is.na(text)) store_corrupt(w, "its text is missing", w)
    store_read_bytes(charToRaw(enc2utf8(text)), u, type, kind, w)
  })
}

#' The record kinds a database holds.
#' @noRd
store_db_kinds <- function(store) {
  sort(as.character(store_db_query(store$con, "SELECT DISTINCT kind FROM objects")$kind))
}

# ---- importing ------------------------------------------------------------------

#' Run one object's import, turning an error that is not harnessr's own (a
#' database error, say) into hr_store_import_failed. The object's
#' transaction has been rolled back by then.
#' @noRd
store_db_import_one <- function(con, what, expr) {
  tryCatch(expr, error = function(e) {
    if (inherits(e, "gr_error")) stop(e)
    gr_abort(sprintf(paste0("Importing %s failed: %s Nothing of it was written; the objects ",
                            "imported before it stay. Run hr_store_import() again to carry on."),
                     what, sub("([^.])$", "\\1.", conditionMessage(e))),
             class = "hr_store_import_failed", parent = e)
  })
}

#' A store file read from the directory: the checked object and its text.
#' @noRd
store_db_file <- function(store, type, uid, kind = NULL) {
  path <- file.path(store$path, store_dir_of(type, kind), paste0(uid, ".json"))
  where <- store_where(type, uid, kind)
  size <- file.size(path)
  if (is.na(size)) store_corrupt(where, "it is missing", path)
  bytes <- readBin(path, "raw", n = min(size, .hr_store_max_bytes[[type]] + 1))
  obj <- store_read_bytes(bytes, uid, type, kind, where, path)
  text <- rawToChar(bytes)
  Encoding(text) <- "UTF-8"
  list(obj = obj, text = text)
}

#' Does the database hold this uid in this table?
#' @noRd
store_db_holds <- function(con, table, uid) {
  nrow(store_db_query(con, sprintf("SELECT uid FROM %s WHERE uid = ?", table), list(uid))) > 0L
}

#' @noRd
store_db_json <- function(x) if (is.null(x)) NA_character_ else store_canonical(x)

#' Import one run in its own transaction. TRUE when written, FALSE when the
#' database held it.
#' @noRd
store_db_put_run <- function(con, store, uid) {
  if (store_db_holds(con, "runs", uid)) return(FALSE)
  parts <- store_db_run_parts(store, uid)
  DBI::dbWithTransaction(con, store_db_write_run(con, parts))
  TRUE
}

#' A run's two files from the directory, checked against each other.
#' @noRd
store_db_run_parts <- function(store, uid) {
  store_side_check(store, "run")
  head <- store_db_file(store, "run", uid)
  steps <- store_db_file(store, "steps", uid)
  if (!identical(head$obj$steps_sha256, steps$obj$steps_sha256)) {
    store_corrupt(store_where("steps", uid), "its steps are not the ones its run header names",
                  file.path(store$path, "steps", paste0(uid, ".json")))
  }
  list(uid = uid, head = head, steps = steps)
}

#' The rows of one run: `runs`, `steps` and `signals`. Called inside a
#' transaction.
#' @noRd
store_db_write_run <- function(con, parts) {
  uid <- parts$uid
  h <- parts$head$obj
  steps <- parts$steps$obj$steps %||% list()
  row <- store_run_row(h)
  # PostgreSQL's INTEGER columns end at 2147483647 and refuse a larger total, so
  # there these columns hold that; the file's text beside them has the total.
  if (!inherits(con, "SQLiteConnection")) {
    for (k in c("tokens_in", "tokens_out", "embed_tokens")) row[[k]] <- as.integer(min(row[[k]], .Machine$integer.max))
  }
  tr <- if (is.list(h$trace)) h$trace else list()
  run <- as.data.frame(row[c("uid", "run_id", "parent_uid", "supersedes")],
                       stringsAsFactors = FALSE)
  run$container <- 0L
  rest <- row[setdiff(names(row), names(run))]
  run <- cbind(run, as.data.frame(rest, stringsAsFactors = FALSE))
  run$prices_as_of <- NA_character_
  run$config_json <- store_db_json(tr$config)
  run$meta_json <- store_db_json(tr$meta)
  run$file_json <- parts$head$text
  run$steps_file_json <- parts$steps$text
  store_db_append(con, "runs", run)

  if (length(steps)) {
    rows <- lapply(seq_along(steps), function(i) {
      st <- steps[[i]]
      r <- store_step_row(uid, st)
      names(r)[names(r) == "prompt"] <- "prompt_json"
      names(r)[names(r) == "response"] <- "response_text"
      names(r)[names(r) == "detail"] <- "detail_json"
      c(r[1L], list(seq = i), r[-1L],
        list(tokens_json = store_db_json(st$tokens), params_sent_json = store_db_json(st$params_sent)))
    })
    store_db_append(con, "steps", do.call(rbind, lapply(rows, as.data.frame,
                                                        stringsAsFactors = FALSE)))
  }

  sig <- hr_signals(store_trace(h, steps, uid))
  if (nrow(sig)) {
    names(sig)[names(sig) == "index"] <- "signal_index"
    store_db_append(con, "signals", cbind(data.frame(uid = rep(uid, nrow(sig)),
                                                     stringsAsFactors = FALSE), sig))
  }
  invisible(TRUE)
}

#' Import one benchmark and its runs in one transaction. Returns `imported`
#' and the uids of the runs written.
#' @noRd
store_db_put_bench <- function(con, store, uid) {
  if (store_db_holds(con, "benches", uid)) return(list(imported = FALSE, runs = character(0)))
  # Rebuilding it checks every link between the benchmark and its runs.
  bench <- hr_store_bench(store, uid)
  file <- store_db_file(store, "bench", uid)
  obj <- file$obj
  kids <- as.character(unlist(obj$child_uids, use.names = FALSE))
  kids <- kids[!vapply(kids, store_db_holds, logical(1), con = con, table = "runs")]
  run_parts <- lapply(kids, store_db_run_parts, store = store)
  DBI::dbWithTransaction(con, {
    for (p in run_parts) store_db_write_run(con, p)
    store_db_write_bench(con, uid, bench, file)
  })
  list(imported = TRUE, runs = kids)
}

#' The rows of one benchmark: `benches`, `arms` and `scores`.
#' @noRd
store_db_write_bench <- function(con, uid, bench, file) {
  obj <- file$obj
  at <- function(n) attr(bench, n, exact = TRUE)
  num1 <- function(v) suppressWarnings(as_num1(v, NA_real_))
  types <- lapply(names(bench), function(n) list(name = n, type = class(bench[[n]])[1L]))
  b <- data.frame(uid = uid, name = as_chr1(obj$name, NA_character_), tags = store_tags(obj$tags),
                  parent_container_json = store_db_json(obj$container),
                  reference_hash = as_chr1(at("reference_hash"), NA_character_),
                  runs = as_int1(at("runs"), NA_integer_),
                  split = paste(as.character(at("split") %||% NA_character_), collapse = ", "),
                  seed = num1(at("seed")), scorer = as_chr1(at("scorer"), NA_character_),
                  column_types_json = store_canonical(types), n_rows = nrow(bench),
                  content = as_chr1(obj$content, NA_character_), mask = isTRUE(obj$mask),
                  masked = as_int1(obj$masked, 0L),
                  stored_utc = as_chr1(obj$stored_utc, NA_character_), file_json = file$text,
                  stringsAsFactors = FALSE)
  if (identical(b$split, "NA")) b$split <- NA_character_
  store_db_append(con, "benches", b)

  arms <- at("arms")
  if (is.data.frame(arms) && nrow(arms) && "arm" %in% names(arms)) {
    col <- function(n) if (n %in% names(arms)) as.character(arms[[n]]) else rep(NA_character_, nrow(arms))
    params <- grep("^param\\.", names(bench), value = TRUE)
    df <- as.data.frame(bench)
    a <- data.frame(bench_uid = uid, arm = as.character(arms$arm), version = col("version"),
                    hash = col("hash"), derived_from = col("derived_from"),
                    params_json = vapply(as.character(arms$arm), store_db_arm_params,
                                         character(1), df = df, params = params,
                                         USE.NAMES = FALSE),
                    stringsAsFactors = FALSE)
    store_db_append(con, "arms", a)
  }

  sc <- store_score_rows(list(obj))
  if (nrow(sc)) {
    sc <- cbind(sc[, "bench_uid", drop = FALSE], data.frame(row_index = seq_len(nrow(sc))),
                sc[, setdiff(names(sc), "bench_uid"), drop = FALSE])
    store_db_append(con, "scores", sc)
  }
  invisible(TRUE)
}

#' An arm's settings columns (`param.*`) on its first row, as a JSON
#' object, or NA when the benchmark has none.
#' @noRd
store_db_arm_params <- function(arm, df, params) {
  if (!length(params) || !"arm" %in% names(df)) return(NA_character_)
  i <- which(as.character(df$arm) == arm)[1L]
  if (is.na(i)) return(NA_character_)
  vals <- lapply(params, function(p) {
    v <- df[[p]][[i]]
    if (is.object(v)) v <- as.character(v)
    if (!is.atomic(v) || length(v) != 1L || is.na(v)) return(NULL)
    unname(v)
  })
  names(vals) <- params
  tryCatch(store_canonical(vals), error = function(e) NA_character_)
}

#' Import one record in its own transaction, with its human score rows
#' when it is an hr_scores table.
#' @noRd
store_db_put_object <- function(con, store, uid, kind) {
  if (store_db_holds(con, "objects", uid)) return(FALSE)
  store_side_check(store, kind)
  file <- store_db_file(store, "object", uid, kind)
  # Rebuilding it checks what the hash of the file does not: a portable
  # record's own hash and a reference's hash.
  x <- store_get_object(store, uid, kind)
  obj <- file$obj
  o <- data.frame(uid = uid, kind = kind, name = as_chr1(obj$name, NA_character_),
                  tags = store_tags(obj$tags),
                  portable_sha256 = as_chr1(obj$portable_sha256, NA_character_),
                  rubric_sha256 = as_chr1(obj$rubric_sha256, NA_character_),
                  stored_utc = as_chr1(obj$stored_utc, NA_character_), json = file$text,
                  stringsAsFactors = FALSE)
  DBI::dbWithTransaction(con, {
    store_db_append(con, "objects", o)
    if (identical(kind, "scores")) store_db_append(con, "human_score_rows", store_db_scores(uid, x))
  })
  TRUE
}

#' The rows of an hr_scores table for `human_score_rows`.
#' @noRd
store_db_scores <- function(uid, x) {
  n <- nrow(x)
  value <- x$value
  num <- is.numeric(value)
  time <- function(v) if (inherits(v, "POSIXct")) utc_stamp(v) else rep(NA_character_, n)
  data.frame(uid = rep(uid, n), source_row = as.integer(x$row),
             item_id = as.character(x$item_id), rater_id = as.character(x$rater_id),
             value = if (num) store_json_numbers(as.numeric(value)) else as.character(value),
             value_num = if (num) as.numeric(value) else rep(NA_real_, n),
             status = as.character(x$status), started_utc = time(x$started_utc),
             completed_utc = time(x$completed_utc), seconds = as.numeric(x$seconds),
             rubric_sha256 = rep(as_chr1(attr(x, "rubric_sha256"), NA_character_), n),
             source_sha256 = rep(as_chr1(attr(x, "source_sha256"), NA_character_), n),
             stringsAsFactors = FALSE)
}
