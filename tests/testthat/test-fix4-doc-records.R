# Zotero's file field, DOIs that end in a bracket, parenthesised BibTeX and
# RIS page ranges.

fix4_import <- function(lines, ext = ".bib", files = NULL) {
  f <- tempfile(fileext = ext)
  writeLines(lines, f)
  suppressMessages(gr_records(f, files = files))
}

fix4_library <- function(field) {
  # Same author and year, and names that say nothing: only the path can match.
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  files <- file.path(dir, c("1-s2.0-S01.txt", "1-s2.0-S02.txt"))
  for (f in files) writeLines("Text.", f)
  titles <- c("Tides in the northern harbour towns", "Winds over the southern grain ports")
  bib <- sprintf("@article{k%d,\n author = {Hale, Ann},\n title = {%s},\n year = {2019},\n file = {%s}\n}",
                 1:2, titles, field(files))
  list(recs = fix4_import(bib, files = files), files = files)
}

test_that("Zotero's file field names the file, alone or among attachments", {
  forms <- list(
    one = function(p) sprintf("Full Text:%s:application/pdf", p),
    relative = function(p) sprintf("Full Text:files/%d/%s:application/pdf", 1:2, basename(p)),
    snapshot = function(p) sprintf("Snapshot:files/9/page%d.html:text/html;Full Text:%s:application/pdf",
                                   1:2, p),
    escaped = function(p) sprintf("Hale\\: tides\\; winds:%s:application/pdf", p),
    mendeley = function(p) sprintf(":%s:txt", p))
  for (nm in names(forms)) {
    got <- fix4_library(forms[[nm]])
    expect_identical(got$recs$records$file, got$files, info = nm)
    expect_length(got$recs$unmatched_files, 0L)
  }
})

test_that("a listed name two works share goes to neither, and a plain path is read as before", {
  got <- fix4_library(function(p) sprintf("Full Text:files/%d/1-s2.0-S01.txt:application/pdf", 1:2))
  expect_true(all(is.na(got$recs$records$file)))
  dir <- withr::local_tempdir()
  f <- file.path(dir, c("a; b.txt", "b.txt"))
  for (p in f) writeLines("Text.", p)
  recs <- fix4_import(sprintf("@article{k, title = {Q}, file = {%s}}", f[1]), files = f)
  expect_identical(recs$records$file, f[1])
  expect_identical(harnessr:::attached_paths("A:C\\:\\\\d\\\\a\\;b.pdf:application/pdf"),
                   "C:/d/a;b.pdf")
})

test_that("a DOI keeps a closing square bracket that it opened", {
  expect_identical(
    harnessr:::normalise_doi(c("10.1002/abc[2]", "[10.1000/xyz123]", "10.1000/abc]", "10.1/x [doi]",
                               "10.1000/abc [doi]", "see [10.1000/abc[1]].", "10.1000/a(1)", NA)),
    c("10.1002/abc[2]", "10.1000/xyz123", "10.1000/abc", NA, "10.1000/abc", "10.1000/abc[1]",
      "10.1000/a(1)", NA))
})

test_that("a file of parenthesised BibTeX entries is read", {
  recs <- fix4_import(c("@book(hale2019,", "  title = {Harbour towns},", "  year = 2019", ")"))
  expect_identical(recs$records$title, "Harbour towns")
  # A wrapped line of a RIS file is not an entry.
  ris <- fix4_import(c("TY  - JOUR", "TI  - Harbour towns", "AB  - Contact", "@name (text, more)",
                       "PY  - 2019", "ER  - "), ".ris")
  expect_identical(ris$records$title, "Harbour towns")
})

test_that("RIS pages run from the first page to the last", {
  pages <- function(...) fix4_import(c("TY  - JOUR", "TI  - Harbour towns", ..., "ER  - "),
                                     ".ris")$records$pages
  expect_identical(pages("SP  - 211", "EP  - 219"), "211-219")
  expect_identical(pages("SP  - 211-219", "EP  - 219"), "211-219")
  expect_identical(pages("SP  - 211", "EP  - 211"), "211")
  expect_identical(pages("SP  - e0123"), "e0123")
  expect_identical(pages("EP  - 219"), NA_character_)
})
