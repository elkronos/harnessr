# test-core-store-db.R: a run store copied into a database with
# hr_store_import() and read back with hr_store_db(). The readers must give
# the same data frames from the database as from the directory; a second
# import adds no rows; a failed object leaves nothing of itself; a newer
# schema is refused. SQLite in memory for every test, and PostgreSQL only
# when HARNESSR_TEST_POSTGRES names a test database.

`%||%` <- function(a, b) if (is.null(a)) b else a

db_messages <- function(m) paste(vapply(m, function(x) x$content, character(1)), collapse = " | ")

db_store <- function(holds = "runs", content = "full", mask = FALSE, env = parent.frame()) {
  dir <- withr::local_tempdir("store-db", .local_envir = env)
  hr_store(file.path(dir, "s"), holds = holds, content = content, mask = mask)
}

db_con <- function(env = parent.frame()) {
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  withr::defer(DBI::dbDisconnect(con), envir = env)
  con
}

db_reference <- function() {
  hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
               labels = c("Paris", "Lima", "N'Djamena", "Suva"),
               cluster = c("a", "a", "b", "b"), split = "test")
}

db_bench <- function(runs = 5) {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
  cl <- hr_mock_client(function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  })
  ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
  short <- hr_arm("short", function(item, ctx) {
    ctx$note("short.len", nchar(item))
    ctx$call(paste0("Capital of ", item), max_output = 20)$text
  }, params = list(max_output = 20))
  hr_benchmark(list(ask, short), db_reference(), runs = runs, client = cl)
}

# The runs side of the store the store tests use: two runs, a later
# snapshot of one, a run with a local step and a signal, the same trace under
# a name with a quote in it, a benchmark of two arms, and the records of the
# runs side.
db_fill_runs <- function(s) {
  cl <- hr_mock_client(function(m, p) sprintf("Reply to: %s", db_messages(m)))
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  hr_store_put(s, tr, tags = c("nightly", "gpt"))
  invisible(hr_call(cl, "And costs?", trace = tr))
  hr_store_put(s, tr, tags = c("nightly", "gpt"))
  two <- hr_trace()
  invisible(hr_call(cl, "Where is the office?", trace = two))
  harnessr:::trace_note(two, "local.check", list(found = 2L))
  hr_signal("checked", TRUE, trace = two)
  hr_store_put(s, two, name = "O'Brien; DROP TABLE runs")
  bench <- db_bench()
  hr_store_put(s, bench, name = "capitals")
  hr_store_put(s, hr_agreement(data.frame(a = c(1, 0, 1, 1), b = c(1, 0, 0, 1))))
  hr_store_put(s, hr_report(bench))
  hr_store_put(s, hr_rubric("Does the response give the reference's answer?"))
  invisible(s)
}

db_fill_heldout <- function(h) {
  raw <- data.frame(task = c("q1", "q1", "q2"), annotator = c("ana", "ben", "ana"),
                    grade = c("pass", "fail", "pass"),
                    done = c("2026-12-01T10:00:00Z", "2026-12-01T10:02:00Z", NA))
  hr_store_put(h, hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                            scale = c("pass", "fail"), completed = "done"))
  num <- data.frame(item_id = c("q1", "q2"), rater_id = c("ana", "ana"), value = c(0.25, 0.7))
  hr_store_put(h, hr_scores(num, scale = "numeric"))
  hr_store_put(h, db_reference())
  invisible(h)
}

# Every reader, on every object, as a list to compare. Traces are compared
# as the canonical text of what hr_trace_save() writes, and benchmarks by
# their rows and the attributes that are not traces.
db_trace_text <- function(tr) {
  harnessr:::canonical_json(jsonlite::parse_json(
    harnessr:::as_json.default(harnessr:::trace_save_list(tr), pretty = FALSE),
    simplifyVector = FALSE))
}

db_bench_parts <- function(b) {
  at <- attributes(b)
  list(rows = as.data.frame(b), attrs = at[setdiff(names(at), c("trace", "traces"))],
       trace = db_trace_text(at$trace), traces = lapply(at$traces, db_trace_text))
}

db_readers <- function(s) {
  runs <- hr_store_runs(s, all = TRUE)
  objs <- hr_store_objects(s)
  benches <- unique(stats::na.omit(runs$parent_uid))
  list(
    runs = hr_store_runs(s), runs_all = runs,
    runs_tagged = hr_store_runs(s, tags = "nightly", since = "2000-01-01"),
    steps = hr_store_steps(s, kind = "all"), steps_local = hr_store_steps(s, kind = "local"),
    scores = hr_store_scores(s), scores_all = hr_store_scores(s, reportable_only = FALSE),
    objects = objs, objects_kind = hr_store_objects(s, kind = if (nrow(objs)) objs$kind[1]),
    traces = lapply(runs$uid, function(u) db_trace_text(hr_store_get(s, u))),
    benches = lapply(benches, function(u) db_bench_parts(hr_store_bench(s, u))),
    got_bench = lapply(benches, function(u) db_bench_parts(hr_store_get(s, u))),
    records = lapply(objs$uid, function(u) {
      x <- hr_store_get(s, u)
      if (inherits(x, "hr_reference")) x$.lock <- NULL
      x
    }))
}

db_count <- function(con) {
  tabs <- c("runs", "steps", "benches", "arms", "scores", "objects", "signals",
            "human_score_rows", "doc_rows")
  vapply(tabs, function(t) {
    as.integer(DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) AS n FROM %s", t))$n)
  }, integer(1))
}

# ---- the same output -------------------------------------------------------------

test_that("an imported runs store gives the directory's output from every reader", {
  skip_if_not_installed("RSQLite")
  s <- db_fill_runs(db_store())
  con <- db_con()
  imported <- hr_store_import(s, con)
  expect_true(all(imported$imported))
  expect_setequal(imported$uid, c(hr_store_runs(s, all = TRUE)$uid, hr_store_objects(s)$uid,
                                  unique(stats::na.omit(hr_store_runs(s)$parent_uid))))
  db <- hr_store_db(con)
  expect_s3_class(db, c("hr_store_db", "hr_store"))
  expect_identical(db[c("holds", "content", "mask")], s[c("holds", "content", "mask")])
  want <- db_readers(s)
  got <- db_readers(db)
  for (n in names(want)) expect_identical(got[[n]], want[[n]], label = n)
  expect_gt(nrow(want$steps_local), 0L)
  expect_gt(length(want$benches), 0L)
  expect_identical(nrow(want$runs_all) - nrow(want$runs), 1L)

  # The typed columns hold what the readers list.
  runs <- DBI::dbGetQuery(con, "SELECT uid, calls, tokens_in, spent_usd, name FROM runs ORDER BY uid")
  dir_runs <- want$runs_all[order(want$runs_all$uid), ]
  expect_identical(runs$calls, dir_runs$calls)
  expect_identical(runs$tokens_in, dir_runs$tokens_in)
  expect_identical(runs$name, dir_runs$name)
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM scores")$n, nrow(want$scores_all))
  arms <- DBI::dbGetQuery(con, "SELECT arm, params_json FROM arms ORDER BY arm")
  expect_identical(arms$arm, c("ask", "short"))
  sig <- DBI::dbGetQuery(con, "SELECT signal, value, signal_index FROM signals ORDER BY signal")
  expect_true("checked" %in% sig$signal)
  expect_true("short.len" %in% sig$signal)
})

test_that("a stored run read from the database replays", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  cl <- hr_mock_client(function(m, p) sprintf("Reply to: %s", db_messages(m)))
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  uid <- hr_store_put(s, tr)
  con <- db_con()
  hr_store_import(s, con)
  back <- hr_store_get(hr_store_db(con), uid)
  expect_identical(hr_call(hr_replay_client(back), "What was revenue?")$text,
                   "Reply to: What was revenue?")
})

test_that("an imported heldout store gives the same output and fills human_scores", {
  skip_if_not_installed("RSQLite")
  h <- db_fill_heldout(db_store("heldout"))
  con <- db_con()
  hr_store_import(h, con)
  db <- hr_store_db(con)
  expect_identical(db$holds, "heldout")
  expect_identical(db_readers(db), db_readers(h))
  hs <- DBI::dbGetQuery(con, paste("SELECT item_id, rater_id, value, value_num, completed_utc,",
                                   "object_uid FROM human_scores ORDER BY value_num, item_id, rater_id"))
  expect_identical(nrow(hs), 5L)
  expect_setequal(hs$object_uid, hr_store_objects(h, kind = "scores")$uid)
  text <- hs[is.na(hs$value_num), ]
  expect_identical(text$value, c("pass", "fail", "pass"))
  expect_identical(text$completed_utc[1:2], c("2026-12-01T10:00:00.000Z", "2026-12-01T10:02:00.000Z"))
  expect_identical(hs$value_num[!is.na(hs$value_num)], c(0.25, 0.7))
  # A reference is a record, not a score: it is not in the view.
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM objects")$n, 3L)
})

# The document layer's two kinds, which it registers with
# hr_register_store_kind() when the package loads: a gr_read_many() result
# (corpus summary, runs side) and a filled label sheet (heldout side).
db_corpus <- function(env = parent.frame()) {
  dir <- withr::local_tempdir("store-db-corpus", .local_envir = env)
  a <- file.path(dir, "a.txt")
  b <- file.path(dir, "b.txt")
  writeLines("Revenue was 45.2 million dollars in the year.", a)
  writeLines("Costs fell by a third over the period.", b)
  cl <- hr_mock_client(function(m, p) "A stand-in answer.")
  suppressWarnings(suppressMessages(
    gr_read_many(c(a, b, file.path(dir, "missing.txt")), "Q?", "fast", client = cl)))
}

db_label_sheet <- function(env = parent.frame()) {
  dir <- withr::local_tempdir("store-db-labels", .local_envir = env)
  r <- hr_rubric("Does the summary keep the main finding?",
                 levels = c("kept", "lost"), pass_levels = "kept", id = "finding")
  items <- data.frame(item_id = c("s1", "s2"), candidate = c("Revenue rose.", "Costs fell."))
  path <- file.path(dir, "graded.csv")
  suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r))
  s <- utils::read.csv(path, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- c("kept", "lost")
  utils::write.csv(s, path, row.names = FALSE, na = "")
  suppressMessages(gr_read_labels(path, "judge", rubric = r))
}

db_objects_and_gets <- function(s) {
  objs <- hr_store_objects(s)
  list(objects = objs,
       by_kind = lapply(stats::setNames(nm = sort(unique(objs$kind))),
                        function(k) hr_store_objects(s, kind = k)),
       got = lapply(stats::setNames(nm = objs$uid), function(u) {
         x <- hr_store_get(s, u)
         if (inherits(x, "hr_reference")) x$.lock <- NULL
         x
       }))
}

test_that("a store holding both document kinds reads the same from the database", {
  skip_if_not_installed("RSQLite")
  cx <- db_corpus()
  runs <- db_fill_runs(db_store())
  corpus_uid <- hr_store_put(runs, cx, name = "revenue")
  sheet <- db_label_sheet()
  held <- db_fill_heldout(db_store("heldout"))
  sheet_uid <- hr_store_put(held, sheet, name = "graded")

  for (case in list(list(s = runs, uid = corpus_uid, kind = "corpus_summary"),
                    list(s = held, uid = sheet_uid, kind = "label_sheet"))) {
    con <- db_con()
    imp <- hr_store_import(case$s, con)
    expect_identical(imp$kind[imp$uid == case$uid], case$kind)
    expect_true(imp$imported[imp$uid == case$uid])
    db <- hr_store_db(con)
    expect_identical(db_objects_and_gets(db), db_objects_and_gets(case$s))
    expect_identical(db_readers(db), db_readers(case$s))
    # One objects row, its rows in json as the file holds them; doc_rows
    # stays empty.
    row <- DBI::dbGetQuery(con, "SELECT kind, name, json FROM objects WHERE uid = ?",
                           params = list(case$uid))
    expect_identical(row$kind, case$kind)
    file <- file.path(case$s$path, "objects", case$kind, paste0(case$uid, ".json"))
    expect_identical(row$json, readChar(file, file.size(file), useBytes = TRUE))
    expect_identical(db_count(con)[["doc_rows"]], 0L)
    expect_identical(hr_store_import(case$s, con)$imported, rep(FALSE, nrow(imp)))
  }
  expect_identical(hr_store_get(hr_store_db(con), sheet_uid), sheet)
})

test_that("a registered kind imports, and a kind no one registered is refused", {
  skip_if_not_installed("RSQLite")
  withr::defer(hr_unregister_store_kind("db_tally"))
  hr_register_store_kind(
    "db_tally", to_record = function(x) x$rows,
    from_record = function(rows) structure(list(rows = rows), class = "db_tally"),
    side = "runs", name = "db_tally")
  tally <- structure(list(rows = data.frame(word = c("revenue", "costs"), n = c(3L, 1L),
                                            stringsAsFactors = FALSE)),
                     class = "db_tally")
  s <- db_store()
  uid <- hr_store_put(s, tally)
  ref_uid <- hr_store_put(s, hr_rubric("Is it right?"))
  none <- db_store(content = "none")
  expect_error(hr_store_put(none, tally), class = "hr_store_content_none")

  con <- db_con()
  hr_store_import(s, con)
  db <- hr_store_db(con)
  expect_identical(hr_store_get(db, uid), tally)
  expect_identical(hr_store_objects(db), hr_store_objects(s))

  hr_unregister_store_kind("db_tally")
  # The database answers as the directory does without the registration.
  expect_error(hr_store_get(db, uid), class = "hr_store_unknown_kind")
  expect_error(hr_store_get(s, uid), class = "hr_store_unknown_kind")
  expect_error(hr_store_objects(db), class = "hr_store_unknown_kind")
  expect_identical(hr_store_objects(db, kind = "rubric"), hr_store_objects(s, kind = "rubric"))
  expect_identical(hr_store_objects(db, kind = "rubric")$uid, ref_uid)
  # An import of a store holding it writes nothing.
  con2 <- db_con()
  expect_error(hr_store_import(s, con2), class = "hr_store_unknown_kind")
  # Not even the tables: the store is refused before the schema is made.
  expect_identical(DBI::dbListTables(con2), character(0))
})

test_that("a content = \"none\" store imports no text", {
  skip_if_not_installed("RSQLite")
  s <- db_store(content = "none")
  cl <- hr_mock_client(function(m, p) "The secret answer is 42.")
  tr <- hr_trace()
  invisible(hr_call(cl, "What is the private question?", trace = tr))
  hr_store_put(s, tr)
  hr_store_put(s, db_bench())
  con <- db_con()
  hr_store_import(s, con)
  db <- hr_store_db(con)
  expect_identical(db$content, "none")
  expect_identical(db_readers(db), db_readers(s))
  steps <- DBI::dbGetQuery(con, "SELECT prompt_json, response_text, label FROM steps")
  expect_true(all(is.na(steps$prompt_json)))
  expect_true(all(is.na(steps$response_text)))
  expect_true(all(is.na(steps$label)))
  dump <- unlist(lapply(DBI::dbListTables(con), function(t) {
    unlist(lapply(DBI::dbReadTable(con, t), as.character))
  }))
  for (secret in c("private question", "secret answer", "Capital of", "Paris")) {
    expect_false(any(grepl(secret, dump, fixed = TRUE)), label = secret)
  }
  expect_false(any(DBI::dbGetQuery(con, "SELECT replayable FROM runs")$replayable == 1L))
})

# ---- idempotent and atomic ---------------------------------------------------------

test_that("a second import adds no rows", {
  skip_if_not_installed("RSQLite")
  s <- db_fill_runs(db_store())
  con <- db_con()
  hr_store_import(s, con)
  before <- db_count(con)
  again <- hr_store_import(s, con)
  expect_false(any(again$imported))
  expect_identical(db_count(con), before)
  expect_true(all(before[c("runs", "steps", "benches", "arms", "scores", "objects", "signals")] > 0L))

  # A run put after the first import is the one row the next import adds.
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace()
  invisible(hr_call(cl, "One more?", trace = tr))
  uid <- hr_store_put(s, tr)
  third <- hr_store_import(s, con)
  expect_identical(third$uid[third$imported], uid)
  expect_identical(db_count(con)[["runs"]], before[["runs"]] + 1L)
})

test_that("a failure partway leaves no part of the object that failed", {
  skip_if_not_installed("RSQLite")
  s <- db_fill_runs(db_store())
  failing <- hr_store_runs(s, name = "O'Brien; DROP TABLE runs")$uid
  bench <- unique(stats::na.omit(hr_store_runs(s)$parent_uid))
  con <- db_con()
  real <- harnessr:::store_db_append
  tables <- character(0)
  local({
    testthat::local_mocked_bindings(store_db_append = function(con, table, df) {
      # The run with the "checked" signal fails on its signals, after its
      # runs and steps rows went in.
      if (table == "signals" && "checked" %in% df$signal) stop("disk full")
      if (identical(df$uid[1], failing)) tables <<- c(tables, table)
      real(con, table, df)
    }, .package = "harnessr")
    expect_error(hr_store_import(s, con), class = "hr_store_import_failed")
  })
  expect_identical(tables, c("runs", "steps"))
  for (t in c("runs", "steps", "signals")) {
    n <- DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) AS n FROM %s WHERE uid = ?", t),
                         params = list(failing))$n
    expect_identical(n, 0L, label = t)
  }
  # What went in before it is whole: the benchmark with every run and step.
  expect_identical(DBI::dbGetQuery(con, "SELECT uid FROM benches")$uid, bench)
  steps <- DBI::dbGetQuery(con, "SELECT uid, COUNT(*) AS n FROM steps GROUP BY uid")
  heads <- DBI::dbGetQuery(con, "SELECT uid, n_steps FROM runs")
  expect_setequal(heads$uid, steps$uid)
  m <- merge(heads, steps)
  expect_identical(as.integer(m$n), as.integer(m$n_steps))
  expect_true(all(hr_store_runs(s, parent_uid = bench)$uid %in% heads$uid))

  # Importing again carries on and ends with the directory's output.
  again <- hr_store_import(s, con)
  expect_true(again$imported[again$uid == failing])
  expect_identical(db_readers(hr_store_db(con)), db_readers(s))
})

test_that("a benchmark that fails partway leaves none of its runs or rows", {
  skip_if_not_installed("RSQLite")
  s <- db_fill_runs(db_store())
  bench <- unique(stats::na.omit(hr_store_runs(s)$parent_uid))
  kids <- hr_store_runs(s, parent_uid = bench)$uid
  con <- db_con()
  real <- harnessr:::store_db_append
  tables <- character(0)
  local({
    testthat::local_mocked_bindings(store_db_append = function(con, table, df) {
      # Its runs, steps, signals, benches and arms rows go in first; the
      # score rows come last and fail.
      if (table == "scores") stop("disk full")
      tables <<- c(tables, table)
      real(con, table, df)
    }, .package = "harnessr")
    expect_error(hr_store_import(s, con), class = "hr_store_import_failed")
  })
  expect_true(all(c("runs", "steps", "signals", "benches", "arms") %in% tables))
  counts <- db_count(con)
  expect_identical(unname(counts), rep(0L, length(counts)), label = paste(names(counts), collapse = " "))

  again <- hr_store_import(s, con)
  expect_true(again$imported[again$uid == bench])
  expect_true(all(kids %in% again$uid[again$imported]))
  expect_identical(db_readers(hr_store_db(con)), db_readers(s))
})

test_that("a scores record that fails partway leaves no objects row", {
  skip_if_not_installed("RSQLite")
  h <- db_fill_heldout(db_store("heldout"))
  scores <- hr_store_objects(h, kind = "scores")$uid
  con <- db_con()
  real <- harnessr:::store_db_append
  local({
    testthat::local_mocked_bindings(store_db_append = function(con, table, df) {
      if (table == "human_score_rows") stop("disk full")
      real(con, table, df)
    }, .package = "harnessr")
    expect_error(hr_store_import(h, con), class = "hr_store_import_failed")
  })
  held <- DBI::dbGetQuery(con, "SELECT uid FROM objects")$uid
  expect_false(any(scores %in% held))
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM human_score_rows")$n, 0L)

  # The next import finds no objects row for it, so it writes the record
  # with its score rows.
  again <- hr_store_import(h, con)
  expect_true(all(again$imported[again$uid %in% scores]))
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM human_scores")$n, 5L)
  expect_identical(db_readers(hr_store_db(con)), db_readers(h))
})

test_that("a migration that fails partway leaves no tables", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  hr_store_put(s, tr)
  con <- db_con()
  real <- harnessr:::store_db_execute
  local({
    testthat::local_mocked_bindings(store_db_execute = function(con, sql, params = list()) {
      # The tables of 001.sql are made; recording the version fails.
      if (grepl("^INSERT INTO schema_meta", sql)) stop("disk full")
      real(con, sql, params)
    }, .package = "harnessr")
    expect_error(hr_store_import(s, con), "disk full")
  })
  expect_identical(DBI::dbListTables(con), character(0))

  hr_store_import(s, con)
  expect_identical(as.integer(DBI::dbGetQuery(con, "SELECT hr_schema_version FROM schema_meta")$hr_schema_version), 1L)
  expect_identical(hr_store_runs(hr_store_db(con)), hr_store_runs(s))
})

test_that("a changed file is refused before anything of it is written", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  uid <- hr_store_put(s, tr)
  path <- file.path(s$path, "runs", paste0(uid, ".json"))
  txt <- readLines(path, warn = FALSE)
  writeLines(sub("\"calls\":1", "\"calls\":7", txt, fixed = TRUE), path)
  con <- db_con()
  expect_error(hr_store_import(s, con), class = "hr_store_corrupt")
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM runs")$n, 0L)
})

test_that("a row changed in the database is refused by the readers", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  tr <- hr_trace()
  invisible(hr_call(cl, "What was revenue?", trace = tr))
  uid <- hr_store_put(s, tr)
  con <- db_con()
  hr_store_import(s, con)
  DBI::dbExecute(con, "UPDATE runs SET file_json = REPLACE(file_json, '\"calls\":1', '\"calls\":7')")
  expect_error(hr_store_runs(hr_store_db(con)), class = "hr_store_corrupt")
  DBI::dbExecute(con, "UPDATE runs SET file_json = REPLACE(file_json, '\"calls\":7', '\"calls\":1')")
  expect_identical(hr_store_runs(hr_store_db(con)), hr_store_runs(s))
})

# ---- schema, settings and refusals -------------------------------------------------

test_that("a newer schema is refused, and the schema is made once", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  con <- db_con()
  hr_store_import(s, con)
  meta <- DBI::dbGetQuery(con, "SELECT * FROM schema_meta")
  expect_identical(nrow(meta), 1L)
  expect_identical(as.integer(meta$hr_schema_version), 1L)
  expect_identical(meta$holds, "runs")
  expect_identical(meta$content, "full")
  hr_store_import(s, con)
  expect_identical(nrow(DBI::dbGetQuery(con, "SELECT * FROM schema_meta")), 1L)
  expect_true(all(c("human_scores", "doc_rows", "signals") %in% DBI::dbListTables(con)))

  DBI::dbExecute(con, "UPDATE schema_meta SET hr_schema_version = 2")
  expect_error(hr_store_db(con), class = "hr_store_newer")
  expect_error(hr_store_import(s, con), class = "hr_store_newer")
})

test_that("a database without a store, and a store of other settings, are refused", {
  skip_if_not_installed("RSQLite")
  con <- db_con()
  expect_error(hr_store_db(con), class = "hr_store_not_found")
  s <- db_store()
  hr_store_import(s, con)
  expect_error(hr_store_import(db_store("heldout"), con), class = "hr_store_settings_differ")
  expect_error(hr_store_import(db_store(content = "none"), con),
               class = "hr_store_settings_differ")
  expect_error(hr_store_import(db_store(mask = TRUE), con), class = "hr_store_settings_differ")
  expect_error(hr_store_import(hr_store_db(con), con), class = "gr_bad_setting")
  expect_error(hr_store_import(s, "not a connection"), class = "gr_bad_setting")
  expect_error(hr_store_import(s, con, uids = "abc"), class = "gr_bad_setting")
  expect_error(hr_store_import(s, con, uids = strrep("a", 64)), class = "hr_store_missing")
})

test_that("a database store is read only", {
  skip_if_not_installed("RSQLite")
  s <- db_store()
  con <- db_con()
  hr_store_import(s, con)
  tr <- hr_trace()
  invisible(hr_call(hr_mock_client(function(m, p) "ok"), "Hi?", trace = tr))
  expect_error(hr_store_put(hr_store_db(con), tr), class = "hr_store_read_only")
  expect_identical(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM runs")$n, 0L)
  expect_output(print(hr_store_db(con)), "0 run\\(s\\)")
})

test_that("uids imports the objects named, a benchmark with its runs", {
  skip_if_not_installed("RSQLite")
  s <- db_fill_runs(db_store())
  bench <- unique(stats::na.omit(hr_store_runs(s)$parent_uid))
  con <- db_con()
  out <- hr_store_import(s, con, uids = bench)
  kids <- hr_store_runs(s, parent_uid = bench)$uid
  expect_setequal(out$uid, c(bench, kids))
  expect_setequal(DBI::dbGetQuery(con, "SELECT uid FROM runs")$uid, kids)
  db <- hr_store_db(con)
  expect_identical(db_bench_parts(hr_store_bench(db, bench)),
                   db_bench_parts(hr_store_bench(s, bench)))
})

test_that("SQLite gets synchronous = NORMAL, a busy timeout, and WAL only when local", {
  skip_if_not_installed("RSQLite")
  dir <- withr::local_tempdir("store-db-file")
  s <- db_store()
  pragma <- function(con, p) DBI::dbGetQuery(con, sprintf("PRAGMA %s", p))[[1]]
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(dir, "a.sqlite"))
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  hr_store_import(s, con)
  expect_identical(as.integer(pragma(con, "synchronous")), 1L)
  expect_identical(as.integer(pragma(con, "busy_timeout")), 10000L)
  expect_identical(tolower(pragma(con, "journal_mode")), "delete")

  local <- DBI::dbConnect(RSQLite::SQLite(), file.path(dir, "b.sqlite"))
  on.exit(DBI::dbDisconnect(local), add = TRUE)
  hr_store_import(s, local, local = TRUE)
  expect_identical(tolower(pragma(local, "journal_mode")), "wal")
  expect_error(hr_store_import(s, local, local = NA), class = "gr_bad_setting")
})

test_that("every statement that carries a value passes it as a parameter", {
  # The statements built in R hold no value of their own: each value is a
  # `?` placeholder, or goes through DBI::dbAppendTable().
  fns <- ls(asNamespace("harnessr"), pattern = "^store_db_")
  for (f in fns) {
    body_txt <- paste(deparse(get(f, envir = asNamespace("harnessr"))), collapse = "\n")
    sqls <- regmatches(body_txt, gregexpr("\"(SELECT|INSERT|UPDATE|DELETE)[^\"]*\"", body_txt))[[1]]
    for (q in sqls) {
      expect_false(grepl("'", q, fixed = TRUE), label = paste(f, q))
      expect_false(grepl("%s.*(=|IN)\\s*$", q) && grepl("WHERE", q), label = paste(f, q))
    }
  }
  expect_identical(harnessr:::store_db_placeholders(structure(list(), class = "PqConnection"),
                                                    "SELECT uid FROM runs WHERE kind = ? AND uid = ?"),
                   "SELECT uid FROM runs WHERE kind = $1 AND uid = $2")
  expect_identical(harnessr:::store_db_placeholders(structure(list(), class = "other"),
                                                    "SELECT uid FROM runs WHERE uid = ?"),
                   "SELECT uid FROM runs WHERE uid = ?")
})

# ---- PostgreSQL ------------------------------------------------------------------

test_that("PostgreSQL gives the directory's output, when a test database is named", {
  db_name <- Sys.getenv("HARNESSR_TEST_POSTGRES")
  skip_if(!nzchar(db_name), "HARNESSR_TEST_POSTGRES names no test database")
  skip_if_not_installed("RPostgres")
  con <- DBI::dbConnect(getExportedValue("RPostgres", "Postgres")(), dbname = db_name)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  schema <- sprintf("harnessr_test_%d_%d", Sys.getpid(), as.integer(Sys.time()))
  DBI::dbExecute(con, sprintf("CREATE SCHEMA %s", schema))
  on.exit(DBI::dbExecute(con, sprintf("DROP SCHEMA %s CASCADE", schema)), add = TRUE, after = FALSE)
  DBI::dbExecute(con, sprintf("SET search_path TO %s", schema))
  s <- db_fill_runs(db_store())
  hr_store_import(s, con)
  before <- db_count(con)
  hr_store_import(s, con)
  expect_identical(db_count(con), before)
  expect_identical(db_readers(hr_store_db(con)), db_readers(s))
})
