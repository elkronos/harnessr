# test-fix2-doc-ingest-run.R: gr_ingest() reads one document. A vector of
# paths is not read as text, and a directory is named as one.

fix2_run_quiet <- function(expr) suppressMessages(expr)

fix2_run_files <- function(n = 2L) {
  d <- tempfile("fix2run")
  dir.create(d)
  f <- file.path(d, sprintf("report_%d.txt", seq_len(n)))
  for (i in seq_len(n)) writeLines(sprintf("Report %d: revenue was %d million.", i, 10L * i), f[i])
  list(dir = d, files = f)
}

test_that("a vector of existing files is refused, not read as the file names", {
  x <- fix2_run_files(2L)
  on.exit(unlink(x$dir, recursive = TRUE))
  e <- tryCatch(fix2_run_quiet(gr_ingest(x$files, cache = FALSE)), error = function(e) e)
  expect_s3_class(e, "gr_many_sources")
  expect_s3_class(e, "gr_error")
  expect_match(conditionMessage(e), "gr_read_many()", fixed = TRUE)
  expect_match(conditionMessage(e), "holds 2 that look like", fixed = TRUE)
  expect_match(conditionMessage(e), basename(x$files[1]), fixed = TRUE)
  # Names, NA and blank elements do not let it through.
  expect_error(fix2_run_quiet(gr_ingest(c(a = x$files[1], b = x$files[2]), cache = FALSE)),
               class = "gr_many_sources")
  expect_error(fix2_run_quiet(gr_ingest(c(x$files, NA, " "), cache = FALSE)),
               class = "gr_many_sources")
})

test_that("the reader refuses a vector of files before any model call", {
  x <- fix2_run_files(2L)
  on.exit(unlink(x$dir, recursive = TRUE))
  calls <- 0L
  cl <- hr_mock_client(function(m, p) { calls <<- calls + 1L; "x" })
  expect_error(fix2_run_quiet(answer_document(x$files, "What was revenue?", client = cl,
                                             recipe = "fast")),
               class = "gr_many_sources")
  expect_identical(calls, 0L)
})

test_that("a long vector of files names three and counts the rest", {
  x <- fix2_run_files(5L)
  on.exit(unlink(x$dir, recursive = TRUE))
  e <- tryCatch(fix2_run_quiet(gr_ingest(x$files, cache = FALSE)), error = function(e) e)
  expect_s3_class(e, "gr_many_sources")
  expect_match(conditionMessage(e), "and 2 more", fixed = TRUE)
  expect_false(grepl("report_4.txt", conditionMessage(e), fixed = TRUE))
})

test_that("path-like names and web addresses in a vector are refused too", {
  expect_error(fix2_run_quiet(gr_ingest(c("no/such/a.pdf", "no/such/b.docx"), cache = FALSE)),
               class = "gr_many_sources")
  e <- tryCatch(fix2_run_quiet(gr_ingest(c("https://example.com/a.pdf?sig=SECRETSIG",
                                           "https://example.com/b.pdf"), cache = FALSE)),
                error = function(e) e)
  expect_s3_class(e, "gr_many_sources")
  expect_false(grepl("SECRETSIG", conditionMessage(e), fixed = TRUE))
})

test_that("a vector of text is still read as text, one block an element", {
  d <- fix2_run_quiet(gr_ingest(c("First paragraph.", "Second paragraph."), cache = FALSE))
  expect_identical(d$source, "<inline text>")
  expect_identical(nrow(d$blocks), 2L)
  expect_length(d$warnings, 0L)
  # A line that only looks like a file name, among prose, raises nothing.
  d <- fix2_run_quiet(gr_ingest(c("The figures are in no/such/annex.pdf", "Revenue rose to 45.2"),
                                cache = FALSE))
  expect_identical(nrow(d$blocks), 2L)
  expect_length(d$warnings, 0L)
  # Bytes that are not UTF-8 do not raise in the new check.
  bad <- c("caf\xe9 one.txt", "plain words")
  expect_identical(ingest_many_sources(bad, "txt")$all, FALSE)
})

test_that("pasting the paths into one string reads them as text, as before", {
  x <- fix2_run_files(2L)
  on.exit(unlink(x$dir, recursive = TRUE))
  d <- fix2_run_quiet(gr_ingest(paste(x$files, collapse = "\n\n"), cache = FALSE))
  expect_identical(d$source, "<inline text>")
  expect_identical(nrow(d$blocks), 2L)
})

test_that("text with some existing files in it is read, with a recorded warning", {
  x <- fix2_run_files(1L)
  on.exit(unlink(x$dir, recursive = TRUE))
  w <- NULL
  d <- withCallingHandlers(
    fix2_run_quiet(gr_ingest(c("Some prose about the year.", x$files), cache = FALSE)),
    gr_path_as_text = function(c) { w <<- c; invokeRestart("muffleWarning") })
  expect_s3_class(w, "gr_path_as_text")
  expect_match(conditionMessage(w), "1 of its 2 elements", fixed = TRUE)
  expect_match(conditionMessage(w), "gr_read_many()", fixed = TRUE)
  expect_identical(d$source, "<inline text>")
  expect_identical(nrow(d$blocks), 2L)
  expect_true(any(grepl("existing files", unlist(d$warnings), fixed = TRUE)))
})

test_that("a directory is named as one, and gr_read_many() is pointed to", {
  x <- fix2_run_files(1L)
  on.exit(unlink(x$dir, recursive = TRUE))
  e <- tryCatch(fix2_run_quiet(gr_ingest(x$dir, cache = FALSE)), error = function(e) e)
  expect_s3_class(e, "gr_is_directory")
  expect_match(conditionMessage(e), "is a directory", fixed = TRUE)
  expect_match(conditionMessage(e), "gr_read_many()", fixed = TRUE)
  expect_false(grepl("No extractor", conditionMessage(e), fixed = TRUE))
})

test_that("a named extractor is still given a directory to read", {
  x <- fix2_run_files(2L)
  on.exit(unlink(x$dir, recursive = TRUE))
  local_registries()
  gr_register_extractor("fix2_folder", extensions = "fix2folder", fn = function(path, opts) {
    data.frame(text = sort(basename(list.files(path))), stringsAsFactors = FALSE)
  })
  d <- fix2_run_quiet(gr_ingest(x$dir, gr_ingest_spec(extractor = "fix2_folder"), cache = FALSE))
  expect_identical(d$blocks$text, c("report_1.txt", "report_2.txt"))
})

test_that("one file and one string are read as they were", {
  x <- fix2_run_files(1L)
  on.exit(unlink(x$dir, recursive = TRUE))
  d <- fix2_run_quiet(gr_ingest(x$files, cache = FALSE))
  expect_match(d$text, "revenue was 10 million", fixed = TRUE)
  expect_error(fix2_run_quiet(gr_ingest("no/such/report.pdf", cache = FALSE)),
               class = "gr_file_not_found")
})

test_that("a vector of prose marked as bytes is still read as text", {
  bp <- c("caf\xe9 prose one that is long enough.", "more prose \xff here")
  Encoding(bp) <- "bytes"
  d <- fix2_run_quiet(gr_ingest(bp, cache = FALSE))
  expect_identical(d$source, "<inline text>")
  expect_identical(nrow(d$blocks), 2L)
  expect_length(d$warnings, 0L)
})

test_that("path-like names that are not valid UTF-8 are refused by class", {
  bad <- c("vp/caf\xe9.txt", "vp/b\xff.txt")
  e <- tryCatch(fix2_run_quiet(gr_ingest(bad, cache = FALSE)), error = function(e) e)
  expect_s3_class(e, "gr_many_sources")
  expect_match(conditionMessage(e), "caf<e9>.txt", fixed = TRUE)
  expect_match(conditionMessage(e), "gr_read_many()", fixed = TRUE)
  # Marked as bytes, the same.
  Encoding(bad) <- "bytes"
  expect_error(fix2_run_quiet(gr_ingest(bad, cache = FALSE)), class = "gr_many_sources")
  # An existing file beside such a name, and an address with such bytes.
  x <- fix2_run_files(1L)
  on.exit(unlink(x$dir, recursive = TRUE))
  expect_error(fix2_run_quiet(gr_ingest(c(x$files, "caf\xe9.txt"), cache = FALSE)),
               class = "gr_many_sources")
  e <- tryCatch(fix2_run_quiet(gr_ingest(c("https://example.com/caf\xe9.pdf?sig=SECRETSIG",
                                           "https://example.com/b.pdf"), cache = FALSE)),
                error = function(e) e)
  expect_s3_class(e, "gr_many_sources")
  expect_false(grepl("SECRETSIG", conditionMessage(e), fixed = TRUE))
})

test_that("an existing file among prose that is not valid UTF-8 still warns", {
  x <- fix2_run_files(1L)
  on.exit(unlink(x$dir, recursive = TRUE))
  w <- NULL
  d <- withCallingHandlers(
    fix2_run_quiet(gr_ingest(c("caf\xe9 prose about the year.", x$files), cache = FALSE)),
    gr_path_as_text = function(c) { w <<- c; invokeRestart("muffleWarning") })
  expect_s3_class(w, "gr_path_as_text")
  expect_identical(nrow(d$blocks), 2L)
})
