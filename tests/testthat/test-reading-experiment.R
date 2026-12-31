# The versioned reading set and its experiment runner. Offline:
# every model reply comes from hr_mock_client() or a stub arm.

reading_root <- function() {
  root <- tempfile("docs-")
  dir.create(root)
  writeLines(c("Sheffield produced 12,400 units in 2024.",
               "Revenue was 45.2 million dollars."), file.path(root, "report.txt"))
  root
}

reading_specs <- function() {
  list(
    list(id = "units", document = "report.txt", question = "How many units?",
         answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.", kind = "number"),
    list(id = "ceo", document = "report.txt", question = "Who is the chief executive?",
         answers = "NOT_IN_DOCUMENT"))
}

# An arm that answers with fixed text and cites fixed evidence, so the runner
# is tested without a reader.
stub_arm <- function(text, evidence = NULL, name = "stub") {
  hr_arm(name, function(item, ctx) {
    structure(list(answer = text, partial = FALSE, evidence = evidence, notes = list()),
              class = "gr_answer")
  })
}

test_that("a reading set is versioned by its content and its documents", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  a <- gr_reading_set(reading_specs(), "s", root)
  expect_s3_class(a, "gr_reading_set")
  expect_match(a$version, "^[0-9a-f]{12}$")
  expect_identical(gr_reading_set(reading_specs(), "s", root)$version, a$version)
  expect_named(a$documents, "report.txt")
  expect_identical(a$specs[[2]]$answers, "NOT_IN_DOCUMENT")
  expect_identical(a$specs[[1]]$cluster, "report.txt")

  sp <- reading_specs()
  sp[[1]]$answers <- c("12,400", "12400")
  expect_false(identical(gr_reading_set(sp, "s", root)$version, a$version))
  # A changed document changes the version even with the same questions.
  cat("More text.\n", file = file.path(root, "report.txt"), append = TRUE)
  expect_false(identical(gr_reading_set(reading_specs(), "s", root)$version, a$version))
  expect_output(print(a), "2 question\\(s\\) over 1 document\\(s\\), 1 unanswerable")
})

test_that("numeric reading set answers use the same plain digits as QA references", {
  withr::local_options(list(OutDec = ",", scipen = -9))
  root <- withr::local_tempdir()
  sp <- reading_specs()[1]
  sp[[1]]$answers <- list(100000, 45.2, "Sheffield")
  sp[[1]]$quote <- "Sheffield produced 100,000 units and revenue was 45.2 million dollars."
  writeLines(sp[[1]]$quote, file.path(root, "report.txt"))
  set <- gr_reading_set(sp, "s", root)
  ref <- gr_qa_reference("How many units?", "report.txt", list(sp[[1]]$answers))
  expect_identical(set$specs[[1]]$answers, c("100000", "45.2", "Sheffield"))
  expect_identical(set$specs[[1]]$answers, ref$labels[[1]])
  expect_true(gr_reading_set_verify(set, root)$ok)
  task <- gr_reading_tasks(set, root)[[1]]
  expect_true(gr_scorer_answer()$fn(task, "100,000 units", task$answers)$correct)
  expect_true(gr_scorer_answer()$fn(task, "45.2 million", 45.2)$correct)
  sp[[1]]$answers <- c(100000, NA_real_)
  expect_error(gr_reading_set(sp, "s", root), class = "gr_bad_setting")
})

test_that("bad specifications are refused", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  sp <- reading_specs()
  expect_error(gr_reading_set(sp, "bad name", root), class = "gr_bad_setting")
  expect_error(gr_reading_set(sp, "s", file.path(root, "nope")), class = "gr_bad_setting")
  expect_error(gr_reading_set(list(), "s", root), class = "gr_bad_setting")
  expect_error(gr_reading_set(c(sp, sp[1]), "s", root), "unique", class = "gr_bad_setting")
  no_quote <- sp
  no_quote[[1]]$quote <- NULL
  expect_error(gr_reading_set(no_quote, "s", root), "needs `quote`", class = "gr_bad_setting")
  mixed <- sp
  mixed[[1]]$answers <- c("12,400", "NOT_IN_DOCUMENT")
  expect_error(gr_reading_set(mixed, "s", root), "both", class = "gr_bad_setting")
  for (bad in c("/etc/passwd", "../x.txt", "a/../../x.txt")) {
    out <- sp
    out[[1]]$document <- bad
    expect_error(gr_reading_set(out, "s", root), "inside `root`", class = "gr_bad_setting")
  }
  gone <- sp
  gone[[1]]$document <- "missing.txt"
  expect_error(gr_reading_set(gone, "s", root), class = "gr_file_not_found")
})

test_that("a set round-trips through its file and an edited file is refused", {
  root <- reading_root()
  out <- tempfile("sets-")
  on.exit(unlink(c(root, out), recursive = TRUE))
  a <- gr_reading_set(reading_specs(), "s", root)
  path <- gr_reading_set_write(a, out)
  expect_identical(basename(path), sprintf("s-%s.json", a$version))
  b <- gr_reading_set_read(path)
  expect_identical(b$version, a$version)
  expect_identical(b$specs, a$specs)

  txt <- readLines(path)
  writeLines(sub("How many units?", "How many units were made?", txt, fixed = TRUE), path)
  expect_error(gr_reading_set_read(path), class = "gr_reading_set_changed")
  expect_error(gr_reading_set_read(file.path(out, "none.json")), class = "gr_file_not_found")
  expect_error(gr_reading_set_write(list(), out), class = "gr_bad_setting")
})

test_that("verify checks each quote is in the document and each answer in its quote", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  sp <- reading_specs()
  sp[[3]] <- list(id = "revenue", document = "report.txt", question = "Revenue?",
                  answers = "52.4", quote = "Revenue was 52.4 million dollars.")
  sp[[4]] <- list(id = "wrong_answer", document = "report.txt", question = "Revenue?",
                  answers = "99", quote = "Revenue was 45.2 million dollars.")
  set <- gr_reading_set(sp, "s", root)
  expect_warning(v <- gr_reading_set_verify(set, root), class = "gr_reading_set_unverified")
  expect_identical(v$id, c("units", "ceo", "revenue", "wrong_answer"))
  expect_identical(v$ok, c(TRUE, TRUE, FALSE, FALSE))
  expect_identical(v$quote_verified, c(TRUE, NA, FALSE, TRUE))
  expect_identical(v$answer_in_quote, c(TRUE, NA, TRUE, FALSE))

  good <- gr_reading_set(reading_specs(), "s", root)
  expect_silent(v <- suppressMessages(gr_reading_set_verify(good, root)))
  expect_true(all(v$ok))
  # A document edited after the set was built fails every question on it.
  cat("Edited.\n", file = file.path(root, "report.txt"), append = TRUE)
  expect_warning(v <- gr_reading_set_verify(good, root), class = "gr_reading_set_unverified")
  expect_false(any(v$document_ok))
})

test_that("tasks carry the set's version and point at the documents", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  set <- gr_reading_set(reading_specs(), "s", root)
  tk <- gr_reading_tasks(set, root)
  expect_named(tk, c("units", "ceo"))
  expect_s3_class(tk$units, "gr_reading_task")
  expect_true(file.exists(tk$units$document))
  expect_identical(tk$units$set_version, set$version)
  expect_identical(tk$ceo$answers, "NOT_IN_DOCUMENT")
  expect_error(gr_reading_tasks(list(), root), class = "gr_bad_setting")
})

test_that("the runner scores answers and checks the evidence they cite", {
  root <- reading_root()
  dir <- tempfile("exp-")
  on.exit(unlink(c(root, dir), recursive = TRUE))
  tk <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)
  runner <- gr_experiment_runner(hr_mock_client(function(m, p) "unused"))

  ev <- data.frame(chunk_id = 1L, text = c("Sheffield produced 12,400 units in 2024.",
                                           "Sheffield made 99 robots."),
                   stringsAsFactors = FALSE)
  rd <- file.path(dir, "r1")
  dir.create(rd, recursive = TRUE)
  r <- suppressMessages(runner(stub_arm("12,400 units", ev), tk$units, 1L, rd))
  expect_true(r$correct)
  expect_identical(r$status, "passed")
  expect_identical(r$evidence_spans, 2L)
  expect_equal(r$evidence_verified, 0.5)
  expect_true(file.exists(file.path(rd, "answer.json")))
  expect_true(file.exists(file.path(rd, "spent_usd.txt")))
  expect_identical(jsonlite::fromJSON(file.path(rd, "answer.json"))$answer, "12,400 units")

  r <- runner(stub_arm("NOT_IN_DOCUMENT"), tk$ceo, 1L, rd)
  expect_true(r$correct)
  expect_true(is.na(r$evidence_verified))
  r <- runner(stub_arm("NOT_IN_DOCUMENT"), tk$units, 1L, rd)
  expect_false(r$correct)
  expect_identical(r$status, "failed")
  r <- runner(stub_arm("Jane Smith"), tk$ceo, 1L, rd)
  expect_false(r$correct)

  expect_error(runner(list(name = "x"), tk$units, 1L, rd), class = "gr_bad_setting")
  expect_error(runner(stub_arm("x"), list(id = "t"), 1L, rd), class = "gr_bad_setting")
})

test_that("the runner's caps are on by default and must be positive", {
  expect_error(gr_experiment_runner(hr_mock_client(), max_usd = 0), class = "gr_bad_setting")
  expect_error(gr_experiment_runner(hr_mock_client(), max_calls = NA), class = "gr_bad_setting")
  expect_identical(formals(gr_experiment_runner)$max_usd, 0.5)
  expect_identical(formals(gr_experiment_runner)$max_calls, 50)
  expect_type(gr_experiment_runner(hr_mock_client(), max_usd = Inf), "closure")
})

test_that("a reading experiment runs gr_arm() end to end and restarts where it stopped", {
  root <- reading_root()
  dir <- tempfile("exp-")
  on.exit(unlink(c(root, dir), recursive = TRUE))
  tk <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)
  runner <- gr_experiment_runner(hr_mock_client(function(m, p) "Sheffield produced 12,400 units."))
  ex <- suppressMessages(hr_experiment(list(fast = gr_arm("fast")), tk, runner, dir = dir,
                                       seeds = 1:2))
  expect_identical(nrow(ex), 4L)
  expect_identical(sort(unique(ex$task)), c("ceo", "units"))
  expect_true(all(ex$correct[ex$task == "units"]))
  expect_false(any(ex$correct[ex$task == "ceo"]))
  expect_true("evidence_verified" %in% names(ex))

  # A restart with an arm built again, as a new session would, adds nothing:
  # the arm is recorded under its own hash, which is the same every session.
  calls <- 0L
  counting <- function(arm, task, seed, run_dir) {
    calls <<- calls + 1L
    runner(arm, task, seed, run_dir)
  }
  again <- suppressMessages(hr_experiment(list(fast = gr_arm("fast")), tk, counting, dir = dir,
                                          seeds = 1:2))
  expect_identical(calls, 0L)
  expect_identical(nrow(again), 4L)
  # Another arm under the same name is refused, not mixed in.
  expect_error(suppressMessages(hr_experiment(list(fast = gr_arm("precise", name = "fast")), tk, counting,
                                              dir = dir, seeds = 1:2)),
               class = "hr_experiment_changed")
})

test_that("a reading run with an unpriced request records unknown spend on disk too", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)[[1]]
  cl <- hr_backend_client(function(messages, params) "Sheffield produced 12,400 units.",
                          model = "unpriced-reading-model")
  dir <- withr::local_tempdir()
  result <- suppressWarnings(gr_experiment_runner(cl)(gr_arm("fast"), task, 1L, dir))
  expect_gt(result$calls, 0)
  expect_true(is.na(result$spent_usd))
  expect_identical(readLines(file.path(dir, "spent_usd.txt")), "NA")
})

test_that("an absence score and the prepared text returned by reading tools are recorded separately", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  writeLines(c("The plant reported its revenue for the year.", "",
               "Sheffield produced 12,400 units in 2024."), file.path(root, "report.txt"))
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)
  doc <- quiet(gr_ingest(tasks$ceo$document))
  doc$blocks$page <- seq_len(nrow(doc$blocks))
  chunks <- quiet(gr_segment(doc, list(method = "page")))
  expect_identical(nrow(chunks$chunks), 2L)
  tc <- function(id, tool, args) {
    list(reply = "", tool_calls = list(list(id = id, name = tool, arguments = args)))
  }
  search <- tc("s", "search_document", '{"query":"revenue"}')
  first <- tc("a", "read_chunk", '{"chunk_id":1}')
  second <- tc("b", "read_chunk", '{"chunk_id":2}')
  run <- function(calls, rows = 1:2, task = tasks$ceo, steps = 8L) {
    ch <- chunks
    ch$chunks <- ch$chunks[rows, , drop = FALSE]
    arm <- hr_arm("reader", function(item, ctx) {
      gr_read(ch, item$question, ctx$client,
              list(reader = "agentic", max_tool_steps = steps), trace = ctx$trace)
    })
    client <- hr_script_client(c(calls, list("NOT_IN_DOCUMENT")))
    dir <- withr::local_tempdir()
    result <- quiet(gr_experiment_runner(client)(arm, task, 1L, dir))
    saved <- jsonlite::fromJSON(file.path(dir, "answer.json"))
    fields <- c("partial", "read_coverage", "chunks_prepared", "chunks_whole", "chunks_cut",
                "chunks_snippet_only")
    fields <- c(fields, "delivered_coverage", "delivered_whole", "delivered_cut",
                "delivered_snippet_only")
    expect_identical(saved[fields], result[fields])
    result
  }
  # A tool result needs one more request to reach the reader.
  stopped <- run(list(first), steps = 1L)
  expect_identical(stopped$read_coverage, "incomplete")
  expect_identical(stopped$chunks_whole, 1L)
  expect_identical(stopped$delivered_coverage, "unseen")
  expect_identical(stopped$delivered_whole, 0L)
  expect_true(stopped$partial)
  one <- run(list(first, second), steps = 2L)
  expect_identical(one$chunks_whole, 2L)
  expect_identical(one$read_coverage, "all_prepared_chunks")
  expect_identical(one$delivered_coverage, "incomplete")
  expect_identical(one$delivered_whole, 1L)
  both <- list(reply = "", tool_calls = c(first$tool_calls, second$tool_calls))
  last <- run(list(both), steps = 1L)
  expect_identical(last$chunks_whole, 2L)
  expect_identical(last$delivered_whole, 0L)
  expect_identical(run(list(both))$delivered_whole, 2L)
  empty <- run(list(), integer(0))
  unseen <- run(list())
  snippet <- run(list(search))
  all <- run(list(search, first, second))
  for (r in list(empty, unseen, snippet, all)) {
    expect_true(r$correct)
    expect_identical(r$status, "passed")
  }
  expect_identical(c(empty$chunks_prepared, unseen$chunks_prepared, all$chunks_prepared),
                   c(0L, 2L, 2L))
  expect_identical(c(empty$read_coverage, unseen$read_coverage, snippet$read_coverage,
                     all$read_coverage), c("empty", "unseen", "incomplete", "all_prepared_chunks"))
  expect_identical(empty$delivered_coverage, "empty")
  expect_identical(snippet$delivered_snippet_only, 1L)
  expect_identical(all$delivered_coverage, "all_prepared_chunks")
  expect_identical(c(empty$partial, unseen$partial, all$partial), c(TRUE, TRUE, FALSE))
  expect_identical(c(snippet$chunks_whole, snippet$chunks_snippet_only), c(0L, 1L))
  expect_identical(c(all$chunks_whole, all$chunks_snippet_only), c(2L, 0L))
  no_hit <- run(list(tc("n", "search_document", '{"query":"zzzqqq"}')))
  expect_false(no_hit$partial)
  expect_identical(no_hit$read_coverage, "unseen")
  # The unread second page holds the answer to this question.
  omitted <- run(list(first), task = tasks$units)
  expect_false(omitted$correct)
  expect_false(omitted$partial)
  expect_identical(omitted$read_coverage, "incomplete")
  expect_identical(omitted$chunks_whole, 1L)
})

test_that("missing exposure data stays unknown when experiment rows are restored", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)["ceo"]
  dir <- withr::local_tempdir()
  arm <- hr_arm("reader", function(item, ctx) {
    if (ctx$draw_index == 1L) return("NOT_IN_DOCUMENT")
    gr_read(gr_segment(item$document), item$question, ctx$client, "agentic", trace = ctx$trace)
  })
  runner <- gr_experiment_runner(hr_mock_client(function(m, p) "NOT_IN_DOCUMENT"))
  ex <- quiet(hr_experiment(list(reader = arm), tasks, runner, dir = dir, seeds = 1L))
  expect_true(ex$correct)
  expect_true(is.na(ex$partial))
  expect_true(is.na(ex$chunks_prepared))
  expect_true(is.na(ex$chunks_whole))
  expect_identical(ex$delivered_coverage, "unknown")
  expect_identical(ex$read_coverage, "unknown")
  saved <- jsonlite::fromJSON(file.path(ex$run_dir, "answer.json"))
  expect_true("partial" %in% names(saved))
  expect_null(saved$partial)
  expect_identical(saved$read_coverage, "unknown")
  # A historical row lacking coverage stays in the denominator with missing measurements.
  path <- file.path(dir, "results.jsonl")
  old <- jsonlite::fromJSON(readLines(path), simplifyVector = FALSE)
  old[c("partial", "read_coverage", "chunks_prepared", "chunks_whole",
        "chunks_cut", "chunks_snippet_only", "delivered_coverage", "delivered_whole",
        "delivered_cut", "delivered_snippet_only")] <- NULL
  writeLines(jsonlite::toJSON(old, auto_unbox = TRUE, null = "null"), path)
  calls <- 0L
  counted <- function(arm, task, seed, run_dir) {
    calls <<- calls + 1L
    runner(arm, task, seed, run_dir)
  }
  again <- quiet(hr_experiment(list(reader = arm), tasks, counted, seeds = 1:2, dir = dir))
  expect_identical(calls, 1L)
  by_seed <- order(again$seed)
  expect_identical(again$read_coverage[by_seed], c(NA_character_, "unseen"))
  expect_identical(again$chunks_whole[by_seed], c(NA_real_, 0))
  expect_identical(again$partial[by_seed], c(NA, TRUE))
  expect_true(all(again$correct))
  done <- hr_experiment(list(reader = arm), tasks, counted, seeds = 1:2, dir = dir)
  expect_identical(calls, 1L)
  expect_identical(done$read_coverage, again$read_coverage)
  expect_identical(again$delivered_coverage[by_seed], c(NA_character_, "unseen"))
  expect_identical(again$delivered_whole[by_seed], c(NA_real_, 0))
  expect_identical(done$delivered_coverage, again$delivered_coverage)
})

test_that("a stopped reader keeps its failure kind without disclosing its notes", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)$ceo
  arm <- hr_arm("stopped", function(item, ctx) {
    structure(list(answer = "NOT_IN_DOCUMENT", partial = TRUE, chunks_used = 1L,
                   notes = list(reason = "private path in error", limit_refused = "private path")),
              class = "gr_answer")
  })
  dir <- withr::local_tempdir()
  r <- gr_experiment_runner(hr_mock_client())(arm, task, 1L, dir)
  expect_false(r$correct)
  expect_true(r$partial)
  expect_identical(r$status, "budget")
  expect_identical(r$failure_kind, "budget_stop")
  expect_identical(r$read_coverage, "unknown")
  expect_true(is.na(r$chunks_whole))
  expect_false(any(grepl("private path", readLines(file.path(dir, "answer.json")), fixed = TRUE)))
})

test_that("reusing a reading task checks the file before changing the experiment", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  dir.create(file.path(root, "data"))
  f <- file.path(root, "data", "report.txt")
  file.copy(file.path(root, "report.txt"), f)
  specs <- reading_specs()
  for (i in seq_along(specs)) specs[[i]]$document <- "data/report.txt"
  set <- gr_reading_set(specs, "nested", root)
  tasks <- gr_reading_tasks(set, root)
  # Saved hashes from earlier releases must continue to identify this work.
  old <- unclass(tasks$units)
  old <- old[setdiff(names(old), c("document", "hash"))]
  expect_identical(tasks$units$hash, hr_hash(c(old, list(
    document_name = "data/report.txt", document_md5 = unname(tools::md5sum(f))))))
  calls <- 0L
  run <- function(arm, task, seed, run_dir) {
    calls <<- calls + 1L
    list(correct = TRUE, spent_usd = 0.01)
  }
  dst <- withr::local_tempdir()
  attempt <- function(x, seeds, ...) {
    hr_experiment(list(a = list()), x, run, dir = dst, seeds = seeds, ...)
  }
  first <- attempt(tasks, 1L)
  expect_equal(nrow(first), 2L)
  records <- file.path(dst, c("experiment.json", "results.jsonl"))
  before <- tools::md5sum(records)
  stamp <- file.mtime(f)
  lines <- readLines(f)
  writeLines(sub("12,400", "12,401", lines, fixed = TRUE), f)
  Sys.setFileTime(f, stamp)
  old_tasks <- tasks
  attr(old_tasks$units, "hr_input_md5") <- NULL
  expect_error(attempt(old_tasks, 1L), class = "hr_experiment_changed")
  expect_error(attempt(old_tasks, 1:2), class = "hr_experiment_changed")
  expect_error(attempt(tasks, 1:2), class = "hr_experiment_changed")
  expect_identical(calls, 2L)
  expect_identical(tools::md5sum(records), before)
  expect_error(attempt(gr_reading_tasks(set, root), 1:2), class = "hr_experiment_changed")
  expect_identical(calls, 2L)
  writeLines(lines, f)
  resumed <- attempt(tasks, 1:2)
  expect_identical(calls, 4L)
  expect_equal(sum(resumed$spent_usd), 0.04)
  unlink(f)
  expect_error(attempt(tasks, 1:3), class = "hr_experiment_changed")
  expect_identical(calls, 4L)
})

test_that("the reading runner rejects stale inputs before a client or a saved score", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)$units
  calls <- 0L
  runner <- gr_experiment_runner(function(arm, seed) {
    calls <<- calls + 1L
    hr_mock_client()
  })
  dst <- withr::local_tempdir()
  drift <- hr_arm("edit", function(item, ctx) {
    writeLines("The value changed.", item$document)
    "12,400"
  })
  expect_error(runner(drift, task, 1L, dst), class = "hr_experiment_changed")
  expect_identical(calls, 1L)
  expect_false(file.exists(file.path(dst, "answer.json")))
  expect_equal(as.numeric(readLines(file.path(dst, "spent_usd.txt"))), 0)
  expect_error(runner(stub_arm("12,400"), task, 2L, dst), class = "hr_experiment_changed")
  expect_identical(calls, 1L)
  legacy <- task
  attr(legacy, "hr_input_md5") <- NULL
  expect_error(runner(stub_arm("12,400"), legacy, 3L, dst), "gr_reading_tasks",
               class = "hr_experiment_changed")
  expect_identical(calls, 1L)
})

test_that("saved tasks without checksums cannot reuse or poison experiment rows", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)["units"]
  legacy <- tasks
  attr(legacy$units, "hr_input_md5") <- NULL
  dst <- withr::local_tempdir()
  calls <- 0L
  runner <- gr_experiment_runner(function(arm, seed) {
    calls <<- calls + 1L
    hr_mock_client()
  })
  run <- function(x, seeds) {
    hr_experiment(list(stub = stub_arm("12,400")), x, runner, dir = dst, seeds = seeds)
  }
  expect_true(run(tasks, 1L)$correct)
  files <- file.path(dst, c("experiment.json", "results.jsonl"))
  before <- tools::md5sum(files)
  expect_error(run(legacy, 1L), class = "hr_experiment_changed")
  expect_error(run(legacy, 1:2), class = "hr_experiment_changed")
  expect_identical(tools::md5sum(files), before)
  expect_identical(calls, 1L)
  expect_identical(run(tasks, 1:2)$correct, c(TRUE, TRUE))
  expect_identical(calls, 2L)
})

test_that("a change during reading stops dispatch and keeps the interrupted cost", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)["units"]
  path <- tasks$units$document
  original <- readLines(path)
  d <- withr::local_tempdir()
  arm <- hr_arm("edit", function(item, ctx) {
    ctx$trace$spent_usd <- 0.6
    if (ctx$draw_index == 1L) writeLines("Changed.", item$document)
    "12,400"
  })
  calls <- 0L
  runner <- gr_experiment_runner(function(arm, seed) {
    calls <<- calls + 1L
    hr_mock_client()
  })
  run <- function(seeds) {
    hr_experiment(list(edit = arm), tasks, runner, d, seeds = seeds, max_usd = 1, run_usd = 0.6)
  }
  expect_error(run(1:3), class = "hr_experiment_changed")
  expect_identical(calls, 1L)
  expect_equal(nrow(hr_experiment_read(d)), 0L)
  writeLines(original, path)
  expect_warning(resumed <- run(2L), class = "hr_experiment_budget")
  expect_equal(attr(resumed, "spent_usd"), 0.6)
  expect_equal(attr(resumed, "interrupted")$seed, 1L)
  expect_identical(calls, 1L)
})

test_that("a known reading cost uses a decimal point in its saved marker", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)$units
  d <- withr::local_tempdir()
  arm <- hr_arm("fixture", function(item, ctx) {
    ctx$trace$spent_usd <- 0.75
    "12,400"
  })
  withr::local_options(OutDec = ",")
  result <- gr_experiment_runner(hr_mock_client())(arm, task, 1L, d)
  expect_equal(result$spent_usd, 0.75)
  expect_identical(readLines(file.path(d, "spent_usd.txt")), "0.75")
})

test_that("an arm error after a file edit leaves the affected seed retryable", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)["units"]
  path <- tasks$units$document
  original <- readLines(path)
  dst <- withr::local_tempdir()
  arm <- hr_arm("read", function(item, ctx) {
    ctx$trace$spent_usd <- 0.4
    if (!file.exists(file.path(dirname(item$document), "retry"))) {
      writeLines("Changed.", item$document)
      stop("Could not read the new text.")
    }
    "12,400"
  })
  run <- function() hr_experiment(list(read = arm), tasks, gr_experiment_runner(hr_mock_client()),
                                  dir = dst, seeds = 1L)
  expect_error(run(), class = "hr_experiment_changed")
  expect_equal(nrow(hr_experiment_read(dst)), 0L)
  writeLines(original, path)
  file.create(file.path(root, "retry"))
  retry <- run()
  expect_true(retry$correct)
  expect_equal(attr(retry, "spent_usd"), 0.8)
  expect_equal(attr(retry, "interrupted")$spent_usd, 0.4)
  other <- hr_arm("fail", function(item, ctx) stop("Ordinary error."))
  expect_error(gr_experiment_runner(hr_mock_client())(other, tasks$units, 1L, dst),
               "Ordinary error.", fixed = TRUE)
})

test_that("prepared experiments save visible ranges and reject the wrong revision", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  f <- file.path(root, "report.txt")
  writeBin(charToRaw(enc2utf8(paste("Caf\u00e9", strrep("other words ", 80), "end clause"))), f)
  sources <- gr_prepare_sources(c(a = f), max_tokens = 1000L)
  chunks <- gr_source_chunks(sources, "a")
  arm <- hr_arm("prefix", function(item, ctx) {
    quiet(gr_read(chunks, item$question, ctx$client,
                  list(reader = "agentic", max_tool_result_chars = 300L), trace = ctx$trace))
  })
  run <- function(dir) {
    task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)$ceo
    call <- list(id = "one", name = "read_chunk", arguments = list(chunk_id = 1L))
    reply <- list(reply = "", tool_calls = list(call))
    cl <- hr_script_client(list(reply, "NOT_IN_DOCUMENT"))
    gr_experiment_runner(cl)(arm, task, 1L, dir)
  }
  dir <- withr::local_tempdir()
  expect_identical(run(dir)$chunks_cut, 1L)
  saved <- jsonlite::fromJSON(file.path(dir, "answer.json"), simplifyVector = FALSE)
  first <- saved$source_views$passages[[1L]]
  expect_identical(first$kind, "cut")
  expect_identical(first$passage_id, gr_locate_quote(sources, "a", "end clause")$passage_id)
  expect_identical(first$intervals[[1L]]$first, 1L)
  expect_identical(first$intervals[[1L]]$last, first$bytes)
  expect_lt(first$bytes, file.size(f))
  record <- as.character(jsonlite::toJSON(saved$source_views))
  expect_false(grepl(root, record, fixed = TRUE))
  expect_false(grepl("end clause", record, fixed = TRUE))
  writeLines("Corrected version.", f)
  expect_error(run(withr::local_tempdir()), class = "gr_stale_source")
})

test_that("a set versioned with the earlier hash of the same content loads unchanged", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  doc <- "AUTHOR=Lee__YEAR=2026.txt"
  file.rename(file.path(root, "report.txt"), file.path(root, doc))
  specs <- lapply(reading_specs(), function(s) utils::modifyList(s, list(document = doc)))
  set <- gr_reading_set(specs, "s", root)
  earlier <- harnessr:::reading_set_version(set$documents, set$specs, exact = FALSE)
  expect_false(identical(earlier, set$version))
  old <- set
  old$version <- earlier
  path <- gr_reading_set_write(old, root)
  back <- gr_reading_set_read(path)
  expect_identical(back$version, earlier)
  expect_identical(back$specs, set$specs)
  expect_identical(gr_reading_tasks(back, root)[[1]]$set_version, earlier)
  # An edit under the earlier version is still refused.
  writeLines(sub("How many units", "How many tonnes", readLines(path)), path)
  expect_error(gr_reading_set_read(path), class = "gr_reading_set_changed")
})

test_that("a number is right by its value however its decimals are written", {
  hit <- function(needle, text) harnessr:::contains_answer(needle, text)
  for (text in c("0.600", "0.60", ".6", "0.6", "a rise of 0.600.")) expect_true(hit("0.6", text))
  expect_true(hit("0.600", "about 0.6 points"))
  expect_true(hit("5.0", "5 units"))
  expect_true(hit("45.20", "45.2m"))
  for (text in c("0.65", "-0.600", "0.06", "10.600", "1.0.60", "0.600.1")) {
    expect_false(hit("0.6", text), info = text)
  }
  # Five thousand in many locales, so not read as 5 or 12.5.
  expect_false(hit("5", "5.000"))
  expect_false(hit("12.5", "12.500"))
})

test_that("each seed of a reading run is its own draw, also through a cache", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
  asked <- 0L
  cl <- hr_cache_client(hr_mock_client(function(m, p) {
    asked <<- asked + 1L
    "Sheffield produced 12,400 units."
  }), hr_cache(tempfile("cache-")))
  runner <- gr_experiment_runner(cl)
  task <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)[[1]]
  go <- function(seed) {
    dir <- tempfile("run-")
    dir.create(dir)
    quiet(runner(gr_arm("fast"), task, seed, dir))
  }
  go(1L)
  one <- asked
  expect_gt(one, 0L)
  go(2L)
  expect_identical(asked, 2L * one)
  go(1L)
  expect_identical(asked, 2L * one)
})

test_that("an agentic read is estimated from what its tools can show", {
  stats <- list(tokens = 100000, texts = strrep("x", 400000), n_chunks = 50L)
  cost <- function(...) harnessr:::cost_agentic(stats, list(model = "m", ...))$sends[[1]]$tokens
  expect_identical(cost(max_tool_steps = 5L, max_tool_result_chars = 10000L), 10000)
  expect_identical(cost(max_tool_steps = 5L, max_tool_result_chars = 1e6), 100000)
})

test_that("a reading set with no encoding mark on its text keeps the text in a C locale", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  specs <- reading_specs()
  specs[[1]]$question <- bare
  back <- withr::with_locale(c(LC_CTYPE = "C"), {
    gr_reading_set_read(gr_reading_set_write(gr_reading_set(specs, "s", root), root))
  })
  expect_identical(charToRaw(back$specs[[1]]$question), charToRaw(bare))
})

test_that("a reading run whose cap is below the session's reserve is run", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 2, max_calls = 100, reserve_calls = 60)
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE, expand = FALSE), add = TRUE)
  tasks <- gr_reading_tasks(gr_reading_set(reading_specs(), "s", root), root)
  held <- NULL
  arm <- hr_arm("look", function(item, ctx) {
    held <<- ctx$governor
    structure(list(answer = "12,400", partial = FALSE, evidence = NULL, notes = list()), class = "gr_answer")
  })
  run <- function(...) {
    gr_experiment_runner(hr_mock_client(function(m, p) "unused"), ...)(arm, tasks[[1]], 1L, withr::local_tempdir())
  }
  expect_true(run()$correct)
  expect_null(held$reserve_usd)
  # A reserve the cap can hold is kept.
  run(max_usd = 3, max_calls = 80)
  expect_equal(c(held$reserve_usd, held$reserve_calls), c(2, 60))
})

test_that("a question's field given twice is refused", {
  expect_error(harnessr:::reading_spec_check(list(id = "q", document = "a.txt", question = "one?",
                                                  question = "two?", answers = "a", quote = "a")),
               "'question'", class = "gr_bad_setting")
})

test_that("a reading set keeps a cluster, kind and place given as a number", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  sp <- reading_specs()
  sp[[1]]$cluster <- 1
  sp[[1]]$where <- 3L
  sp[[2]]$cluster <- factor("b")
  set <- gr_reading_set(sp, "s", root)
  expect_identical(vapply(set$specs, function(s) s$cluster, ""), c("1", "b"))
  expect_identical(set$specs[[1]]$where, "3")
  expect_identical(gr_reading_tasks(set, root)$units$cluster, "1")
  text <- sp
  text[[1]]$cluster <- "1"
  text[[1]]$where <- "3"
  text[[2]]$cluster <- "b"
  expect_identical(gr_reading_set(text, "s", root)$version, set$version)
  sp[[1]]$cluster <- 1:2
  expect_error(gr_reading_set(sp, "s", root), "one value", class = "gr_bad_setting")
})

test_that("an experiment on a set whose numeric cluster was left out goes on", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  d <- withr::local_tempdir()
  sp <- reading_specs()
  run <- function(sp, seeds) {
    tasks <- gr_reading_tasks(gr_reading_set(sp, "s", root), root)
    hr_experiment(list(a = list()), tasks, function(arm, task, seed, run_dir) list(correct = TRUE),
                  d, seeds = seeds)
  }
  # Without a cluster is what an earlier version made of a number.
  run(sp, 1L)
  sp[[1]]$cluster <- 1
  expect_equal(nrow(run(sp, 1:2)), 4L)
  # The same cluster as text was never left out, so there it is another task.
  sp[[1]]$cluster <- "1"
  expect_error(run(sp, 1:2), class = "hr_experiment_changed")
})

test_that("a study whose set left out a numeric cluster keeps one cluster per task when it goes on", {
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE, expand = FALSE))
  d <- withr::local_tempdir()
  left_out <- reading_specs()
  document <- left_out[[1]]$document
  runner <- function(arm, task, seed, run_dir) {
    list(correct = identical(arm$arm, "b") || seed == 1L, spent_usd = 0)
  }
  run <- function(sp, seeds) {
    tasks <- gr_reading_tasks(gr_reading_set(sp, "s", root), root)
    hr_experiment(list(a = list(arm = "a"), b = list(arm = "b")), tasks, runner, d, seeds = seeds)
  }
  report <- function(out) suppressWarnings(hr_experiment_report(out, "a", min_runs = 2L, B = 200))
  of_units <- function(out) unique(out$cluster[out$task == left_out[[1]]$id])
  # Without a cluster is what an earlier version made of a number: the document's name.
  expect_identical(of_units(run(left_out, 1:2)), document)
  numbered <- left_out
  numbered[[1]]$cluster <- 1
  out <- run(numbered, 1:3)
  expect_equal(nrow(out), 12L)
  expect_identical(of_units(out), "1")
  expect_identical(of_units(hr_experiment_read(d)), "1")
  expect_identical(unique(out$cluster[out$task == left_out[[2]]$id]), left_out[[2]]$document)
  expect_s3_class(report(out), "hr_experiment_report")
  # Left out again, the runs recorded under the number go back with the others.
  out <- run(left_out, 1:4)
  expect_identical(of_units(out), document)
  expect_s3_class(report(out), "hr_experiment_report")
})
