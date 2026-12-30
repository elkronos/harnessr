# A document that any limit cut short is a failed read: not stored, and not
# restored from a store an earlier version wrote it to.

fix4_filler <- function(n = 14L) {
  vapply(seq_len(n), function(i) {
    paste(rep(sprintf("Paragraph %d describes the quay, the cargo and the crane.", i), 25L),
          collapse = " ")
  }, character(1))
}

fix4_doc <- function(fact = "The trial enrolled 418 dock workers.") {
  path <- tempfile(fileext = ".txt")
  writeLines(paste(c(fix4_filler(), fact), collapse = "\n\n"), path)
  path
}

fix4_said <- function(m) paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")

fix4_fields <- function() gr_fields(n = gr_field("Participants enrolled", type = "integer"))

fix4_clients <- function(delay = 0) {
  list(
    read = hr_mock_client(function(m, p) {
      Sys.sleep(delay)
      if (grepl("418 dock", fix4_said(m))) "The trial enrolled 418 dock workers." else "NOT_IN_DOCUMENT"
    }),
    extract = hr_mock_client(function(m, p) {
      Sys.sleep(delay)
      if (grepl("418 dock", fix4_said(m))) {
        '{"n":418,"n__quote":"The trial enrolled 418 dock workers."}'
      } else '{"n":null,"n__quote":""}'
    }),
    screen = hr_mock_client(function(m, p) {
      Sys.sleep(delay)
      '{"decision":"include","reason":"dock workers","criterion":"","quote":""}'
    }))
}

fix4_run <- function(what, doc, cl, store = NULL, ...) {
  suppressWarnings(suppressMessages(switch(what,
    read = gr_read_many(doc, "How many workers were enrolled?", "thorough", client = cl$read,
                        store = store, ...),
    extract = gr_extract(doc, fix4_fields(), client = cl$extract, store = store,
                         keep_answers = TRUE, ...),
    screen = gr_screen(doc, question = "Is it about dock workers?",
                       include = "Enrols dock workers", client = cl$screen, store = store, ...))))
}

fix4_value <- function(what, out) {
  switch(what, read = out$summary$answer, extract = out$table$n, screen = out$table$decision)
}

test_that("a document a token, model or output limit stopped is failed, unstored and read again", {
  doc <- fix4_doc()
  cl <- fix4_clients()
  right <- list(read = "The trial enrolled 418 dock workers.", extract = 418L, screen = "include")
  limits <- list(
    max_tokens_total = list(max_tokens_total = 600),
    allowed_models = list(allowed_models = "some-other-model"),
    max_output_tokens = list(max_output_tokens = 20))
  for (l in names(limits)) for (what in names(cl)) {
    info <- paste(l, what)
    store <- withr::local_tempdir()
    do.call(hr_options, limits[[l]])
    out <- fix4_run(what, doc, cl, store)
    hr_options(max_tokens_total = NULL, allowed_models = NULL, max_output_tokens = NULL)
    expect_identical(out$summary$status, "failed", info = info)
    expect_match(out$summary$error, l, fixed = TRUE, info = info)
    expect_true(is.na(fix4_value(what, out)), info = info)
    expect_length(list.files(store), 0L)
    again <- fix4_run(what, doc, cl, store)
    expect_identical(again$summary$status, "ok", info = info)
    expect_identical(fix4_value(what, again), right[[what]], info = info)
  }
})

test_that("the time limit stops a document as the other limits do", {
  doc <- fix4_doc()
  cl <- fix4_clients(delay = 0.3)
  for (what in names(cl)) {
    store <- withr::local_tempdir()
    late <- hr_trace(governor = hr_governor(max_wall_clock_s = 0.01))  # checked: passed before the read
    Sys.sleep(0.05)
    out <- fix4_run(what, doc, cl, store, trace = late)
    expect_identical(out$summary$status, "failed", info = what)
    expect_match(out$summary$error, "time limit", info = what)
    expect_length(list.files(store), 0L)
  }
})

test_that("every limit the governor names is a limit on the read", {
  ans <- function(why, trace = NULL) {
    structure(list(notes = list(limit_refused = why), trace = trace), class = "gr_answer")
  }
  for (why in c("tokens", "output", "model", "wall_clock", "steps", "one_added_later")) {
    expect_true(is.character(harnessr:::limit_note(ans(why))$limit), info = why)
  }
  expect_true(harnessr:::limit_note(ans("stopped"))$stopped)
  expect_null(harnessr:::limit_note(structure(list(notes = list()), class = "gr_answer")))
  # Only the embedding model is off the list: ranked on lexical vectors, and
  # every model request was sent.
  tr <- hr_trace()
  tr$refusals <- list(list(label = "embed.request", limit = "model"))
  expect_null(harnessr:::limit_note(ans("model", tr)))
  tr$refusals <- c(tr$refusals, list(list(label = "read.chunk", limit = "model")))
  expect_false(is.null(harnessr:::limit_note(ans("model", tr))))
})

test_that("an entry stored with a refused limit is read again, and a complete one is not", {
  cut <- fix4_doc()
  whole <- tempfile(fileext = ".txt")
  writeLines("Nothing about enrolment here.", whole)
  cl <- fix4_clients()
  store <- withr::local_tempdir()
  fix4_run("read", c(cut, whole), cl, store)
  # What the earlier version wrote for a document the token limit stopped.
  for (f in list.files(store, full.names = TRUE)) {
    e <- readRDS(f)
    if (!identical(e$row$document, basename(cut))) next
    e$row$answer <- "NOT_IN_DOCUMENT"; e$row$not_found <- TRUE; e$row$partial <- TRUE
    e$answer$answer <- "NOT_IN_DOCUMENT"; e$answer$partial <- TRUE
    e$answer$notes$limit_refused <- "tokens"
    saveRDS(e, f)
  }
  out <- fix4_run("read", c(cut, whole), cl, store)
  expect_identical(out$summary$status, c("ok", "restored"))
  expect_match(out$summary$answer[1], "418")
  expect_identical(out$summary$answer[2], "NOT_IN_DOCUMENT")
  made <- length(cl$read$calls())
  again <- fix4_run("read", c(cut, whole), cl, store)
  expect_identical(again$summary$status, c("restored", "restored"))
  expect_length(cl$read$calls(), made)
})

test_that("a field left empty by a limit is unknown, not not reported", {
  doc <- fix4_doc()
  hr_options(max_tokens_total = 600)
  withr::defer(hr_options(max_tokens_total = NULL))
  out <- fix4_run("extract", doc, fix4_clients())
  expect_identical(out$answers[[1]]$notes$not_reported, character(0))
  expect_identical(out$answers[[1]]$notes$unknown, "n")
  expect_identical(out$table$unknown_fields, "n")
})

test_that("a duplicate stored by a keep_answers = FALSE run keeps its answer", {
  dir <- withr::local_tempdir()
  f <- file.path(dir, c("one.txt", "two.txt"))
  for (p in f) writeLines("The lease ran for nine years.", p)
  cl <- hr_mock_client(function(m, p) "The lease ran for nine years.")
  run <- function(src, keep, store) suppressMessages(
    gr_read_many(src, "How long was the lease?", "fast", client = cl, store = store,
                 keep_answers = keep))
  store <- withr::local_tempdir()
  run(f, FALSE, store)
  both <- run(f, TRUE, store)
  expect_identical(both$summary$status, c("restored", "restored"))
  expect_named(both$answers, c("one.txt", "two.txt"))
  alone <- run(f[2], TRUE, store)
  expect_identical(alone$summary$status, "restored")
  expect_length(alone$answers, 1L)
  expect_length(cl$calls(), 1L)
  # One saved without its answer before this was fixed takes its first copy's.
  for (p in list.files(store, full.names = TRUE)) {
    e <- readRDS(p)
    if (identical(e$row$document, "two.txt")) { e["answer"] <- list(NULL); saveRDS(e, p) }
  }
  expect_length(run(f, TRUE, store)$answers, 2L)
  expect_length(cl$calls(), 1L)
})
