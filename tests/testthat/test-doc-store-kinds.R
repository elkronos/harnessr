# test-doc-store-kinds.R: the document layer's objects in a run store. A
# gr_read_many() result is stored as its summary rows on the runs side, a
# label sheet whole on the heldout side, and the corpus store a run writes
# keeps its files and keys.

`%||%` <- function(a, b) if (is.null(a)) b else a

doc_kinds_store <- function(holds = "runs", env = parent.frame()) {
  dir <- withr::local_tempdir("doc-kinds", .local_envir = env)
  hr_store(file.path(dir, "s"), holds = holds)
}

doc_kinds_corpus <- function(store = NULL, dir = NULL, cl = NULL, env = parent.frame()) {
  dir <- dir %||% withr::local_tempdir("doc-kinds-src", .local_envir = env)
  a <- file.path(dir, "a.txt")
  b <- file.path(dir, "b.txt")
  writeLines("Revenue was 45.2 million dollars in the year.", a)
  writeLines("Costs fell by a third over the period.", b)
  cl <- cl %||% hr_mock_client(function(m, p) "A stand-in answer.")
  out <- suppressWarnings(suppressMessages(
    gr_read_many(c(a, b, file.path(dir, "missing.txt")), "Q?", "fast", client = cl,
                 store = store)))
  list(out = out, files = c(a, b), client = cl, dir = dir)
}

doc_kinds_labels <- function(env = parent.frame()) {
  dir <- withr::local_tempdir("doc-kinds-labels", .local_envir = env)
  r <- hr_rubric("Does the summary keep the main finding?",
                 levels = c("kept", "lost"), pass_levels = "kept", id = "finding")
  items <- data.frame(item_id = c("s1", "s2"), candidate = c("Revenue rose.", "Costs fell."))
  path <- file.path(dir, "graded.csv")
  blank <- suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r))
  s <- utils::read.csv(path, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- c("kept", "lost")
  utils::write.csv(s, path, row.names = FALSE, na = "")
  filled <- suppressMessages(gr_read_labels(path, "judge", rubric = r))
  list(blank = blank, filled = filled)
}

test_that("the document layer registers its two kinds when the package loads", {
  kinds <- harnessr:::hr_state$store_kinds
  expect_true(all(c("corpus_summary", "label_sheet") %in% names(kinds)))
  expect_identical(kinds$corpus_summary$side, "runs")
  expect_identical(kinds$corpus_summary$class, "gr_corpus")
  expect_identical(kinds$label_sheet$side, "heldout")
})

test_that("a label sheet put into a runs store is refused", {
  labs <- doc_kinds_labels()
  runs <- doc_kinds_store()
  expect_error(hr_store_put(runs, labs$filled), class = "hr_store_wrong_side")
  expect_error(hr_store_put(runs, labs$blank), class = "hr_store_wrong_side")
  expect_length(list.files(runs$path, recursive = TRUE), 1L)
})

test_that("a label sheet round trips through a heldout store whole", {
  labs <- doc_kinds_labels()
  held <- doc_kinds_store("heldout")
  uid <- hr_store_put(held, labs$filled, name = "graded")
  expect_identical(hr_store_get(held, uid), labs$filled)
  expect_identical(attr(hr_store_get(held, uid), "rubric")$rubric_sha256,
                   attr(labs$filled, "rubric")$rubric_sha256)
  blank_uid <- hr_store_put(held, labs$blank)
  expect_identical(hr_store_get(held, blank_uid), labs$blank)
  objs <- hr_store_objects(held, kind = "label_sheet")
  expect_setequal(objs$uid, c(uid, blank_uid))
  # A data frame that is no label sheet is not taken for one.
  expect_error(hr_store_put(held, data.frame(item_id = "s1")), class = "hr_store_unknown_kind")
})

test_that("corpus summary rows round trip through a runs store", {
  cx <- doc_kinds_corpus()
  runs <- doc_kinds_store()
  uid <- hr_store_put(runs, cx$out, name = "revenue")
  back <- hr_store_get(runs, uid)
  expect_identical(back, cx$out$summary)
  expect_identical(back$status, c("ok", "ok", "failed"))
  expect_identical(hr_store_objects(runs)$kind, "corpus_summary")
  expect_identical(hr_store_put(runs, cx$out, name = "revenue"), uid)
  # Summary rows only: no answer objects, traces or document text.
  txt <- readLines(file.path(runs$path, "objects", "corpus_summary", paste0(uid, ".json")),
                   encoding = "UTF-8")
  expect_false(any(grepl("Costs fell by a third", txt, fixed = TRUE)))
  expect_false(any(grepl("\"answers\"", txt, fixed = TRUE)))
  expect_false(any(grepl("\"steps\"", txt, fixed = TRUE)))
  # The runs side only.
  held <- doc_kinds_store("heldout")
  expect_error(hr_store_put(held, cx$out), class = "hr_store_wrong_side")
})

test_that("the corpus store keeps its format and keys when a corpus is put in a run store", {
  dir <- withr::local_tempdir("doc-kinds-corpus")
  st <- file.path(dir, "corpus")
  dir.create(st)
  cx <- doc_kinds_corpus(store = st)
  rec <- harnessr:::as_recipe("fast")
  keys <- vapply(cx$files, function(f) harnessr:::corpus_key(f, "Q?", rec, cx$client),
                 character(1), USE.NAMES = FALSE)
  # One .rds file per document read, named by its corpus key.
  expect_setequal(list.files(st), paste0(keys, ".rds"))
  entry <- readRDS(file.path(st, paste0(keys[1], ".rds")))
  expect_identical(names(entry),
                   c("format", "key", "created", "row", "answer", "doc_hash", "identity_of"))
  expect_identical(entry$format, 2L)
  expect_identical(attr(entry, "text_policy", exact = TRUE), 1L)
  expect_identical(entry$key, keys[1])
  before <- tools::md5sum(file.path(st, list.files(st)))

  runs <- doc_kinds_store()
  hr_store_put(runs, cx$out)
  expect_identical(tools::md5sum(file.path(st, list.files(st))), before)
  expect_identical(cx$out$store, st)

  # A second run finds every entry under the same keys.
  again <- doc_kinds_corpus(store = st, dir = cx$dir, cl = cx$client)
  expect_identical(again$out$summary$status[1:2], c("restored", "restored"))
})

test_that("a corpus key is the one the corpus store has always written", {
  # The keys above are checked against corpus_key() itself, so a change to how
  # it derives them would pass there. These literals were computed at 639ff20,
  # before the run store held corpus summaries. The inputs are strings and
  # integers only, and a text source, so no temp path or number printed as
  # text goes into the key. Another key here means every corpus store written
  # before misses on its next run.
  rec <- list(ingest = list(engine = "text"),
              segment = list(method = "fixed", max_tokens = 300L),
              read = list(reader = "extract", k = 4L))
  cl <- list(model = "test-model", api = "chat", base_url = "http://localhost:1",
             .client_id = "test-client", embedding_model = "test-embed")
  key <- function(client) {
    harnessr:::corpus_key("Revenue was 45.2 million dollars.", "What was revenue?", rec, client)
  }
  expect_identical(key(cl), "ab4d80a93c780582")
  cl$model <- "other"
  expect_identical(key(cl), "23bc2b8fff270d26")
})

test_that("a store that keeps no content refuses corpus summaries and writes nothing", {
  cx <- doc_kinds_corpus()
  none <- hr_store(file.path(withr::local_tempdir(), "none"), content = "none")
  expect_error(hr_store_put(none, cx$out), class = "hr_store_content_none")
  expect_identical(nrow(hr_store_objects(none)), 0L)
  expect_length(list.files(file.path(none$path, "objects"), recursive = TRUE), 0L)
})
