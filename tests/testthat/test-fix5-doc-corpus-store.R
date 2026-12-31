# A store that cannot be written, and one written with other custom code.
# awkward folder: no accent, since a C locale cannot name one

fix5_nurses <- function() {
  hr_mock_client(function(m, p) {
    s <- paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")
    hit <- regmatches(s, regexpr("[0-9]+ nurses", s))
    if (length(hit)) hit else "none"
  })
}

fix5_docs <- function(n = 3L, env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  for (i in seq_len(n)) writeLines(sprintf("Site %d had %d nurses.", i, i * 11L),
                                   file.path(dir, paste0(i, ".txt")))
  dir
}

fix5_run <- function(...) {
  seen <- list()
  out <- withCallingHandlers(suppressMessages(gr_read_many(...)), gr_store_unwritable = function(w) {
    seen[[length(seen) + 1L]] <<- w
    invokeRestart("muffleWarning")
  })
  list(status = out$summary$status, answer = out$summary$answer, warned = seen)
}

# A function as a user's script defines it: from the global environment, not
# from the test's own, which is inside the package's namespace.
fix5_user <- function(f, captured = list()) {
  environment(f) <- if (length(captured)) list2env(captured, parent = globalenv()) else globalenv()
  f
}

test_that("a store that cannot be written gives one warning a run", {
  docs <- fix5_docs()
  store <- withr::local_tempdir()
  ok <- fix5_run(docs, "How many nurses?", "fast", client = fix5_nurses(), store = store)
  expect_identical(ok$status, rep("ok", 3))
  expect_length(ok$warned, 0L)
  expect_length(list.files(store), 3L)

  # The folder goes away during the run.
  gone <- file.path(withr::local_tempdir(), "store")
  n <- 0L
  cl <- hr_mock_client(function(m, p) {
    n <<- n + 1L
    if (n == 1L) unlink(gone, recursive = TRUE)
    "11 nurses"
  })
  lost <- fix5_run(docs, "How many nurses?", "fast", client = cl, store = gone)
  expect_identical(lost$status, rep("ok", 3))
  expect_length(lost$warned, 1L)
  expect_match(conditionMessage(lost$warned[[1]]), gone, fixed = TRUE)
})

test_that("a read-only store gives one warning a run, duplicates included", {
  skip_on_os("windows")
  skip_if(identical(unname(Sys.info()[["effective_user"]]), "root"), "root can write anywhere")
  docs <- fix5_docs(2L)
  file.copy(file.path(docs, "1.txt"), file.path(docs, "3.txt"))
  store <- withr::local_tempdir()
  Sys.chmod(store, "0555")
  withr::defer(Sys.chmod(store, "0755"))
  got <- fix5_run(docs, "How many nurses?", "fast", client = fix5_nurses(), store = store)
  expect_identical(got$status, c("ok", "ok", "duplicate"))
  expect_length(got$warned, 1L)
})

test_that("keys made with the package's own modules do not move", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  cl$.client_id <- "fix5-pin"
  key <- function(src, rec) harnessr:::corpus_key(src, "Q?", harnessr:::as_recipe(rec), cl)
  # Keys the version before this change made.
  pinned <- function() {
    expect_identical(key("some text", "fast"), "086dadd186588442")
    expect_identical(key("https://example.org/a.pdf", "fast"), "e2ce51c4fc304ba1")
    expect_identical(key("some text", "thorough"), "2ffba3f94f7d8574")
    expect_identical(key("some text", gr_recipe("fast", read = gr_read_spec(
      "ensemble", members = c("retrieve", "refine")))), "5cae265ec3af1a92")
    # An address with a forced extractor, which is one function and not a list.
    expect_identical(key("https://e.org/a.pdf", gr_recipe("fast", ingest = gr_ingest_spec(
      extractor = "pdf"))), "b31f2040d942fda8")
  }
  pinned()
  # A module the recipe does not use changes nothing.
  gr_register_cleaner("fix5_unused", fix5_user(function(text, opts) text))
  gr_register_reader("fix5_unused", fix5_user(function(chunks, question, client, spec, trace) NULL),
                     signature = "fix5a|1|none")
  pinned()
})

test_that("a corrected cleaner or extractor is not answered from the store", {
  local_registries()
  local_clean_cache()
  f <- file.path(fix5_docs(1L), "1.txt")
  check <- function(register, rec) {
    store <- withr::local_tempdir()
    go <- function() fix5_run(f, "How many nurses?", rec, client = cl, store = store)[c("status", "answer")]
    cl <- fix5_nurses()
    register("11")
    expect_identical(go(), list(status = "ok", answer = "11 nurses"))
    # The same code registered again is the same module.
    register("11")
    expect_identical(go()$status, "restored")
    register("77")
    expect_identical(go(), list(status = "ok", answer = "77 nurses"))
  }
  with_number <- function(fn, k) {
    body(fn) <- do.call(substitute, list(body(fn), list(K = k)))
    fix5_user(fn)
  }
  check(function(k) gr_register_cleaner("fix5_clean", with_number(function(text, opts) sub("11", K, text), k)),
        gr_recipe("fast", ingest = gr_ingest_spec(clean = "fix5_clean")))
  check(function(k) gr_register_extractor("fix5_txt", "txt", with_number(
    function(path, opts) data.frame(text = sub("11", K, readLines(path))), k)), "fast")
})

test_that("the key follows the code of a segmenter, a reader and an ensemble's member", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  key <- function(rec) harnessr:::corpus_key("some text", "Q?", rec, cl)
  a <- function(doc, spec, client, trace) doc
  b <- function(doc, spec, client, trace) identity(doc)
  gr_register_segmenter("fix5_seg", fix5_user(a))
  rec <- gr_recipe("fast", segment = gr_segment_spec("fix5_seg"))
  first <- key(rec)
  gr_register_segmenter("fix5_seg", fix5_user(b))
  expect_false(identical(key(rec), first))
  gr_register_segmenter("fix5_seg", fix5_user(a))
  expect_identical(key(rec), first)

  r <- function(chunks, question, client, spec, trace) NULL
  s <- function(chunks, question, client, spec, trace) invisible(NULL)
  gr_register_reader("fix5_read", fix5_user(r), signature = "fix5b|1|none")
  alone <- gr_recipe("fast", read = gr_read_spec("fix5_read"))
  both <- gr_recipe("fast", read = gr_read_spec("ensemble", members = c("stuff", "fix5_read")))
  first <- c(key(alone), key(both))
  gr_register_reader("fix5_read", fix5_user(s), signature = "fix5b|1|none")
  expect_false(any(c(key(alone), key(both)) == first))
})

test_that("a custom function's key is the same in every session", {
  code <- function(fn) {
    local_registries()
    gr_register_cleaner("fix5_clean", fn)
    harnessr:::corpus_custom_code("some text", gr_recipe("fast", ingest = gr_ingest_spec(clean = "fix5_clean")))
  }
  # Not where a closure lives, nor its source reference. What it captured is
  # not seen, as the help of `store` says.
  text <- "function(text, opts) sub('a', k, text)"
  plain <- eval(parse(text = text, keep.source = FALSE), globalenv())
  kept <- eval(parse(text = text, keep.source = TRUE), globalenv())
  expect_length(code(plain), 1L)
  expect_identical(code(kept), code(plain))
  expect_identical(code(fix5_user(plain, list(k = "1"))), code(fix5_user(plain, list(k = "2"))))
  # How it is applied counts.
  local_registries()
  rec <- gr_recipe("fast", ingest = gr_ingest_spec(clean = "fix5_clean"))
  gr_register_cleaner("fix5_clean", plain, scope = "block")
  block <- harnessr:::corpus_custom_code("some text", rec)
  gr_register_cleaner("fix5_clean", plain, scope = "document")
  expect_false(identical(harnessr:::corpus_custom_code("some text", rec), block))
})

test_that("a corrected embedder moves the key, named in the spec or the options", {
  local_registries()
  withr::defer(hr_options(embedder = NULL))
  cl <- hr_mock_client(function(m, p) "x")
  key <- function(...) harnessr:::corpus_key("some text", "Q?", gr_recipe(
    "fast", read = gr_read_spec("retrieve", ...)), cl)
  one <- fix5_user(function(texts, params) matrix(1, length(texts), 2L))
  two <- fix5_user(function(texts, params) matrix(2, length(texts), 2L))
  gr_register_embedder("fix5_emb", one)
  spec <- key(embedder = "fix5_emb")
  hr_options(embedder = "fix5_emb")
  option <- key()
  gr_register_embedder("fix5_emb", two)
  expect_false(identical(key(), option))
  hr_options(embedder = NULL)
  expect_false(identical(key(embedder = "fix5_emb"), spec))
  gr_register_embedder("fix5_emb", one)
  expect_identical(key(embedder = "fix5_emb"), spec)
})

test_that("a custom module's key ignores number options and registration order", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  gr_register_cleaner("fix5_clean", fix5_user(function(text, opts) substr(text, 1, 100000)))
  rec <- gr_recipe("fast", ingest = gr_ingest_spec(clean = "fix5_clean"))
  key <- function(src, rec) harnessr:::corpus_key(src, "Q?", rec, cl)
  first <- key("some text", rec)
  withr::with_options(list(scipen = 100), expect_identical(key("some text", rec), first))

  a <- fix5_user(function(path, opts) "a")
  b <- fix5_user(function(path, opts) "b")
  url <- "https://example.org/a.pdf"
  in_order <- function(ids) {
    local_registries()
    for (id in ids) gr_register_extractor(id, id, list(fix5a = a, fix5b = b)[[id]])
    c(key(url, gr_recipe("fast")),
      key(url, gr_recipe("fast", ingest = gr_ingest_spec(extractor = "fix5a"))))
  }
  expect_identical(in_order(c("fix5a", "fix5b")), in_order(c("fix5b", "fix5a")))
})

test_that("a corrected tokenizer moves the key, and a built-in one adds nothing to it", {
  local_registries()
  state <- harnessr:::hr_state
  had <- state$tokenizers
  withr::defer(state$tokenizers <- had)
  rec <- gr_recipe("fast")
  cl <- hr_mock_client(function(m, p) "x")
  key <- function() harnessr:::corpus_key("some text", "Q?", rec, cl)
  hr_set_tokenizer("words")
  expect_length(harnessr:::corpus_custom_code("some text", rec), 0L)
  low <- fix5_user(function(x) as.integer(ceiling(nchar(x) / 50)))
  hr_set_tokenizer("fix5_tok", low)
  first <- key()
  hr_set_tokenizer("fix5_tok", fix5_user(function(x) as.integer(ceiling(nchar(x) / 4))))
  expect_false(identical(key(), first))
  hr_set_tokenizer("fix5_tok", low)
  expect_identical(key(), first)

  # The run after the correction reads the document again.
  store <- withr::local_tempdir()
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("The trial enrolled 482 adults.", f)
  calls <- function() {
    quiet(gr_read_many(f, "How many adults?", "fast", client = cl, store = store))$trace$calls
  }
  expect_gt(calls(), 0L)
  expect_identical(calls(), 0L)
  hr_set_tokenizer("fix5_tok", fix5_user(function(x) as.integer(ceiling(nchar(x) / 4))))
  expect_gt(calls(), 0L)
})

test_that("a store's key does not depend on the session's order of text", {
  local_registries()
  for (id in c("Zeta", "alpha")) hr_register_model(id, context_window = 9000, max_output = 900)
  cl <- hr_mock_client(function(m, p) "x")
  rec <- gr_recipe("fast")
  rec$read$model <- "Zeta"
  rec$read$summary_model <- "alpha"
  got <- in_collations(function() harnessr:::corpus_key("some text", "Q?", rec, cl))
  expect_identical(names(harnessr:::corpus_model_limits(rec, cl)), c("Zeta", "alpha"))
  for (k in got) expect_identical(k, got[[1]])
})

test_that("a registered model id that is an unmarked accented letter does not stop the key", {
  local_registries()
  bare <- rawToChar(as.raw(c(0xc3, 0xa9)))
  for (id in c(bare, "alpha")) hr_register_model(id, context_window = 9000, max_output = 900)
  rec <- gr_recipe("fast")
  rec$read$model <- bare
  rec$read$summary_model <- "alpha"
  got <- names(harnessr:::corpus_model_limits(rec, hr_mock_client(function(m, p) "x")))
  expect_identical(got[1L], "alpha")
  expect_length(got, 2L)
})

test_that("a cleaner that differs past the 15th digit of a number is other code to the store", {
  local_registries()
  code <- function(f, captured = list()) {
    gr_register_cleaner("fix5_digits", fix5_user(f, captured))
    harnessr:::corpus_custom_code("Some text.", gr_recipe("fast", ingest = gr_ingest_spec(clean = "fix5_digits")))
  }
  one <- code(function(text, opts) nchar(text) * 0.1234567890123456)
  expect_length(one, 1L)
  expect_false(identical(code(function(text, opts) nchar(text) * 0.1234567890123457), one))
  # In a closure too, whose key is the same in the next session.
  expect_identical(code(function(text, opts) nchar(text) * 0.1234567890123456, list(p = 1)), one)
  # Code that 15 digits give back keeps the key it had.
  plain <- function(text, opts) nchar(text) * 0.1
  expect_identical(code(plain)[[1]][[1]], paste(deparse(plain), collapse = "\n"))
})

# A function of the package that sees `...` in place of what it calls by name.
fix5_seeing <- function(name, ...) {
  f <- get(name, envir = asNamespace("harnessr"))
  environment(f) <- list2env(list(...), parent = asNamespace("harnessr"))
  f
}

test_that("a file's store key is the same in a C locale when its path and the question are not ASCII", {
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("The trial enrolled 482 adults.", f)
  # As normalizePath() gives it: UTF-8 bytes with no mark.
  bare <- "/docs/r\xc3\xa9.txt"
  cl <- hr_mock_client(function(m, p) "x")
  key <- function(path, question, ...) {
    fix5_seeing("corpus_key", normalizePath = function(...) path, ...)(
      f, question, gr_recipe("fast"), cl)
  }
  for (q in c("Caf\u00e9?", "Cafe?")) {
    here <- key(bare, q)
    expect_identical(withr::with_locale(c(LC_CTYPE = "C"), key(bare, q)), here)
  }
  # Keys made before are kept: with an ASCII question the path goes in as it came.
  path_in <- function(q) Encoding(key(bare, q, gr_hash = identity)[[2L]][[2L]])
  expect_identical(path_in("Cafe?"), "unknown")
  expect_identical(path_in("Caf\u00e9?"), "UTF-8")
})

test_that("a file at a path of 1000 bytes or more is a file to the store key and the labels", {
  dir <- withr::local_tempdir()
  long <- paste0(dir, "/")
  while (nchar(long) < 1003L) long <- paste0(long, "./")
  long <- paste0(long, "a.txt")
  yes <- function(...) TRUE
  rec <- gr_recipe("fast")
  cl <- hr_mock_client(function(m, p) "x")
  key <- function(found) fix5_seeing("corpus_key", file.exists = function(...) found)(long, "Q?", rec, cl)
  expect_false(identical(key(TRUE), key(FALSE)))
  expect_identical(fix5_seeing("corpus_label", file.exists = yes)(long), "a.txt")
  expect_identical(fix5_seeing("source_label", file.exists = yes)(long), "a.txt")
  # Text of that length that names no file is still text.
  text <- strrep("mortality/morbidity fell. ", 60)
  expect_identical(harnessr:::corpus_label(text), "<inline text>")
  expect_identical(harnessr:::source_label(text), "<inline text>")

  # Where the system opens such a path, an edited file is read again.
  writeLines("Site 1 had 11 nurses.", file.path(dir, "a.txt"))
  if (file.exists(long)) {
    store <- withr::local_tempdir()
    ask <- function() fix5_run(long, "How many nurses?", "fast", client = fix5_nurses(), store = store)
    expect_identical(ask()$answer, "11 nurses")
    writeLines("Site 1 had 99 nurses.", file.path(dir, "a.txt"))
    expect_identical(ask()$answer, "99 nurses")
  }
})

test_that("an entry with a name that is not ASCII is restored in a C locale, and one written there outside it", {
  # The label of a file with such a name, as basename() gives it: UTF-8 bytes
  # with no mark. The file itself has a plain name, which every system opens.
  label <- "r\xc3\xa9.txt"
  testthat::local_mocked_bindings(corpus_label = function(...) label, .package = "harnessr")
  docs <- file.path(fix5_docs(1L), "1.txt")
  calls <- 0L
  cl <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    "11 nurses"
  })
  run <- function(question, locale, store) {
    withr::local_locale(c(LC_CTYPE = locale))
    calls <<- 0L
    out <- suppressMessages(gr_read_many(docs, question, "fast", client = cl, store = store))$summary
    list(status = out$status, calls = calls, answer = out$answer, label = charToRaw(out$document))
  }
  # The other locale is the session's own. A session in a C locale takes a UTF-8
  # one where the system has it: from C to C there is little to see.
  withr::local_locale(c(LC_CTYPE = Sys.getlocale("LC_CTYPE")))
  for (l in c("C.UTF-8", "en_US.UTF-8", "UTF-8")) {
    if (!Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")) break
    suppressWarnings(Sys.setlocale("LC_CTYPE", l))
  }
  here <- Sys.getlocale("LC_CTYPE")
  # A session in another encoding reads those bytes as its own characters.
  same <- if (isTRUE(l10n_info()[["UTF-8"]])) identity else function(x) x[c("status", "calls", "answer")]
  for (way in list(c(here, "C"), c("C", here))) for (q in c("Caf\u00e9?", "Nurses?")) {
    store <- withr::local_tempdir()
    want <- list(status = "ok", calls = 1L, answer = "11 nurses", label = charToRaw(label))
    expect_identical(same(run(q, way[[1L]], store)), same(want))
    want[c("status", "calls")] <- list("restored", 0L)
    expect_identical(same(run(q, way[[2L]], store)), same(want))
  }
})

test_that("a damaged store entry is read again, not restored", {
  store <- withr::local_tempdir()
  docs <- fix5_docs(1L)
  cl <- fix5_nurses()
  run <- function() fix5_run(docs, "Nurses?", "fast", client = cl, store = store)$status
  expect_identical(run(), "ok")
  expect_identical(run(), "restored")
  f <- list.files(store, full.names = TRUE)
  good <- readBin(f, "raw", file.size(f))
  # The checksum at the end of the file, wrong: the data still decompresses.
  bad <- good
  at <- length(bad) - 7L
  bad[at] <- xor(bad[at], as.raw(0xff))
  for (b in list(bad, good[seq_len(length(good) - 20L)], raw(0))) {
    writeBin(b, f)
    expect_identical(run(), "ok")
    expect_identical(run(), "restored")
  }
})
