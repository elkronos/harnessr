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
  root <- reading_root()
  on.exit(unlink(root, recursive = TRUE))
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
