# These byte positions are computed from the fixture, independent of the
# paragraph packer. Keep decomposed accents and supplementary characters.
test_that("prepared locations identify repeated evidence and keep paths private", {
  dir <- withr::local_tempdir()
  paths <- file.path(dir, c("left", "right"), "private-name.txt")
  for (p in paths) dir.create(dirname(p))
  quote <- "cafe\u0301 42"
  prefix <- "\U0001f7e2 R\u00e9sum\u00e9. "
  text <- paste0(prefix, quote, ". ", quote, ". Banana.")
  bytes <- function(x) charToRaw(enc2utf8(x))
  for (p in paths) writeBin(bytes(text), p)
  files <- c(a = paths[1], b = paths[2], remote = "https://example.invalid/file.md",
             missing = file.path(dir, "lost.md"), unknown = file.path(dir, "bad.xyz"))
  x <- gr_prepare_sources(files, work_dir = dir)
  expect_identical(x$manifest, gr_prepare_sources(rev(files))$manifest)
  details <- summary(x)
  expect_identical(details$source, sort(names(files)))
  expect_identical(details$reason[details$source == "unknown"], "unsupported")
  expect_identical(details$passages[details$source == "a"], 1L)
  items <- x$manifest$sources
  expect_identical(names(items), unname(vapply(items, "[[", "", "source_id")))
  skipped <- Filter(function(i) i$state == "excluded", items)
  expect_setequal(unname(vapply(skipped, "[[", "", "reason")), c("missing", "unsupported", "remote"))
  expect_error(gr_source_chunks(x, "remote"), class = "gr_source_unavailable")
  expect_error(gr_prepare_sources(c(a = paths[1], a = paths[2])), class = "gr_bad_setting")
  expect_error(gr_prepare_sources(c(a = paths[1], " " = paths[2])), class = "gr_bad_setting")
  expect_equal(sort(list.files(dir)), c("left", "right"))

  hit <- gr_locate_quote(x, "a", quote)
  expect_identical(attr(hit, "status"), "ambiguous")
  expected <- c(length(bytes(prefix)), length(bytes(paste0(prefix, quote, ". ")))) + 1L
  expect_identical(hit$first, expected)
  expect_identical(hit$last, expected + length(bytes(quote)) - 1L)
  expect_equal(length(unique(hit$chunk_id)), 1L)
  expect_identical(diff(gr_locate_quote(x, "a", "ana")$first), 2L)
  expect_identical(attr(gr_locate_quote(x, "a", "caf\u00e9"), "status"), "not_found")
  ref <- gr_locate_quote(x, "a", quote, first = expected[2])
  expect_identical(attr(ref, "status"), "located")
  expect_identical(gr_locate_quote(x, "a", quote, reference = ref), ref)
  expect_error(gr_locate_quote(x, "a", quote, reference = hit), class = "gr_stale_source")
  expect_error(gr_locate_quote(x, "b", quote, reference = ref), class = "gr_stale_source")
  for (field in names(ref)) {
    altered <- ref
    altered[[field]] <- if (is.logical(ref[[field]])) !ref[[field]]
                        else if (is.numeric(ref[[field]])) ref[[field]] + 1L
                        else paste0(ref[[field]], "!")
    expect_error(gr_locate_quote(x, "a", quote, reference = altered), class = "gr_stale_source")
  }
  other <- gr_prepare_sources(files, max_tokens = 128L)
  expect_error(gr_locate_quote(other, "a", quote, reference = ref), class = "gr_stale_source")
  private <- file.path(dir, "out")
  dir.create(private)
  path <- gr_source_projection(x, "a", private)
  expect_identical(list.files(private), basename(path))
  expect_error(gr_source_projection(x, "a", private), class = "gr_bad_setting")
  projection <- readLines(path, encoding = "UTF-8")
  expect_true(any(grepl(ref$passage_id, projection, fixed = TRUE)))
  second <- gr_locate_quote(x, "b", quote)
  expect_identical(second$revision, hit$revision)
  expect_false(any(second$source_id %in% hit$source_id))
  expect_false(any(grepl(second$source_id[1], projection, fixed = TRUE)))
  public <- c(as.character(jsonlite::toJSON(x$manifest)), basename(path), projection, capture.output(x))
  expect_false(any(grepl("private-name", public, fixed = TRUE)))
  expect_false(any(grepl(dir, public, fixed = TRUE)))

  old <- file.info(paths[1])$mtime
  writeBin(bytes(sub("Banana", "Papaya", text)), paths[1])
  Sys.setFileTime(paths[1], old)
  expect_error(gr_locate_quote(x, "a", quote), class = "gr_stale_source")
  expect_error(gr_source_chunks(x, "a"), class = "gr_stale_source")
  expect_error(gr_source_projection(x, "a", dir), class = "gr_stale_source")
  expect_identical(gr_locate_quote(x, "a", quote, mode = "snapshot")$first, hit$first)
  next_set <- gr_prepare_sources(files)
  new <- gr_locate_quote(next_set, "a", quote)
  expect_identical(new$source_id, hit$source_id)
  expect_false(identical(new$revision, hit$revision))
  expect_identical(gr_locate_quote(next_set, "b", quote), second)
  expect_error(gr_locate_quote(next_set, "a", quote, reference = ref), class = "gr_stale_source")
})

test_that("one occurrence can have two views and a split can leave no exact view", {
  path <- withr::local_tempfile(fileext = ".md")
  quote <- "The note was filed."
  text <- paste("First we counted the entries in a local copy of the draft.", quote,
                "Then we counted the entries in the corrected copy of the draft.", quote,
                "We sent the results back to the editor before lunch.", sep = "\n\n")
  writeLines(text, path)
  x <- gr_prepare_sources(c(a = path), max_tokens = 32L, overlap_tokens = 10L)
  rows <- gr_locate_quote(x, "a", quote)
  expect_gt(nrow(rows), 2L)
  expect_equal(length(unique(rows$first)), 2L)
  expect_true(any(rows$overlap))
  same <- gr_locate_quote(x, "a", quote, first = rows$first[duplicated(rows$first)][1])
  expect_identical(attr(same, "status"), "located")
  expect_equal(length(unique(same$passage_id)), 2L)
  cut <- gr_locate_quote(x, "a", text)
  expect_equal(nrow(cut), 0L)
  expect_identical(attr(cut, "status"), "incomplete")
})

test_that("an answer can locate only bytes it received through read tools", {
  path <- withr::local_tempfile(fileext = ".txt")
  text <- paste("Caf\u00e9 opening clause", strrep("other words ", 80), "closing clause")
  writeBin(charToRaw(enc2utf8(text)), path)
  x <- gr_prepare_sources(c(a = path, b = path), max_tokens = 1000L)
  chunks <- gr_source_chunks(x, "a")
  read <- function(tool, args) {
    call <- list(id = "one", name = tool, arguments = args)
    cl <- hr_script_client(list(list(reply = "", tool_calls = list(call)), "Opening [chunk 1]."))
    quiet(gr_read(chunks, "Which clause?", cl, list(reader = "agentic", max_tool_result_chars = 300L)))
  }
  a <- read("read_chunk", list(chunk_id = 1L))
  expect_true(a$partial)
  expect_identical(a$source_views$kind, "cut")
  opening <- gr_locate_quote(x, "a", "opening", answer = a)
  expect_identical(opening$first, 7L)
  expect_true(attr(opening, "incomplete"))
  hidden <- gr_locate_quote(x, "a", "closing", answer = a)
  expect_equal(nrow(hidden), 0L)
  expect_identical(attr(hidden, "status"), "incomplete")
  expect_error(gr_locate_quote(x, "b", "opening", answer = a), class = "gr_stale_source")
  a$source_views$characters <- 999L
  expect_error(gr_locate_quote(x, "a", "closing", answer = a), class = "gr_stale_source")
  snippet <- read("search_document", list(query = "opening"))
  expect_identical(snippet$source_views$kind, "snippet")
  expect_equal(nrow(gr_locate_quote(x, "a", "opening", answer = snippet)), 0L)
  chunks$chunks$text[1] <- "Edited."
  cl <- hr_mock_client(function(m, p) "Done.")
  expect_error(gr_read(chunks, "Which?", cl, "agentic"), class = "gr_stale_source")
  expect_length(cl$calls(), 0L)
})

test_that("literal lookups preserve overlaps, special bytes and lengthy patterns", {
  bytes <- function(x) charToRaw(enc2utf8(x))
  quote <- "\\E(.+)$["
  expect_identical(harnessr:::source_hits(paste0("a", quote), bytes(quote)), 2L)
  expect_identical(harnessr:::source_hits(strrep("a", 4100L), bytes(strrep("a", 4099L))), 1:2)
})


test_that("a cut cannot distinguish two copies in the same chunk", {
  path <- withr::local_tempfile(fileext = ".txt")
  writeLines(paste("Measured mass.", strrep("other words ", 80L), "Measured mass."), path)
  x <- gr_prepare_sources(c(a = path), max_tokens = 1000L)
  ch <- gr_source_chunks(x, "a")
  one <- list(id = "one", name = "read_chunk", arguments = list(chunk_id = 1L))
  ask <- function(steps) {
    cl <- hr_script_client(list(list(reply = "", tool_calls = list(one)), "Measured mass."))
    quiet(gr_read(ch, "Which?", cl, list(reader = "agentic", max_tool_result_chars = 300L,
                                        max_tool_steps = steps)))
  }
  cut <- gr_locate_quote(x, "a", "Measured mass.", answer = ask(2L), chunk_id = 1L)
  expect_equal(nrow(cut), 1L)
  expect_identical(attr(cut, "status"), "incomplete")
  stopped <- ask(1L)
  expect_identical(stopped$notes$tool_stop, "steps")
  expect_equal(nrow(gr_locate_quote(x, "a", "Measured mass.", answer = stopped)), 0L)
})

test_that("failed and refused follow-ups do not confirm that a reader received text", {
  path <- withr::local_tempfile(fileext = ".txt")
  writeLines("The invoice keeps all zeros.", path)
  x <- gr_prepare_sources(c(a = path))
  ch <- gr_source_chunks(x, "a")
  call <- list(id = "one", name = "read_chunk", arguments = '{"chunk_id":1}')
  for (refuse in c(TRUE, FALSE)) {
    tr <- hr_trace(governor = hr_governor(max_calls = 10L))
    cl <- hr_mock_client(function(m, p) {
      if (identical(m[[length(m)]]$role, "tool")) {
        return(harnessr:::gr_result(FALSE, text = "", error = "test failure"))
      }
      # Tighten the limit after preflight, before the follow-up.
      if (refuse) tr$governor$max_calls <- 1L
      harnessr:::gr_result(TRUE, text = "", tool_calls = list(call), finish_reason = "tool_calls")
    })
    a <- quiet(gr_read(ch, "What happens?", cl, "agentic", trace = tr))
    expect_true(a$partial)
    expect_identical(a$tool_chunk_counts[["whole"]], 1L)
    expect_identical(a$delivered_chunk_counts[["whole"]], 0L)
    expect_identical(a$source_views$kind, "unseen")
    expect_equal(nrow(gr_locate_quote(x, "a", "zeros", answer = a)), 0L)
    expect_identical(a$notes$tool_stop, if (refuse) "calls" else "error")
    expect_identical(length(cl$calls()), if (refuse) 1L else 2L)
  }
})

test_that("a source whose name has no encoding mark has the same id in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::source_key(bare))
  expect_identical(got, harnessr:::source_key("caf\u00e9"))
})

test_that("the private copy of a read-only source is removed where unlink() needs force", {
  # unlink() as it is on Windows: a read-only file stays unless `force`.
  fn <- gr_prepare_sources
  environment(fn) <- list2env(list(unlink = function(x, recursive = FALSE, force = FALSE, ...) {
    files <- list.files(x, recursive = TRUE, all.files = TRUE, full.names = TRUE)
    closed <- bitwAnd(as.integer(file.mode(files)), strtoi("200", 8L)) == 0L
    if (!force && any(closed)) return(1L)
    base::unlink(x, recursive = recursive, force = force, ...)
  }), parent = asNamespace("harnessr"))
  dir <- withr::local_tempdir()
  work <- file.path(dir, "work")
  dir.create(work)
  path <- file.path(dir, "a.txt")
  writeLines("Keep invoice numbers unchanged.", path)
  Sys.chmod(path, "0444", use_umask = FALSE)
  on.exit(Sys.chmod(path, "0644", use_umask = FALSE), add = TRUE)
  x <- fn(c(a = path), work_dir = work)
  expect_identical(summary(x)$passages, 1L)
  expect_identical(list.files(work, all.files = TRUE, no.. = TRUE), character(0))
})
