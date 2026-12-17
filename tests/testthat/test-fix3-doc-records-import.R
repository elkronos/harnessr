# Third review round, R/doc-records-import.R: the DOI is found wherever it is
# in its field, an import builds its columns once, and a BibTeX entry in
# parentheses is read.

fix3_ris <- function(doi, title = "A title long enough to be a study") {
  f <- tempfile(fileext = ".ris")
  writeLines(unlist(lapply(seq_along(doi), function(i) {
    c("TY  - JOUR", sprintf("TI  - %s number %d", title, i), "AU  - Smith, J.",
      "PY  - 2019", sprintf("DO  - %s", doi[i]), "ER  - ")
  })), f)
  f
}

test_that("a DOI is found in every shape an export writes it", {
  shapes <- c("10.1000/abc", "https://doi.org/10.1000/abc", "doi: 10.1000/abc",
              "https://www.doi.org/10.1000/abc", "10.1000/ABC.", "DOI 10.1000/abc",
              "10.1000/abc [doi]", "http://doi.org/10.1000%2Fabc",
              "https://doi-org.proxy.example.edu/10.1000/abc",
              "https://proxy.example.edu/login?url=https://doi.org/10.1000/abc",
              "(10.1000/abc)", "10.1000/abc.;")
  r <- expect_no_warning(gr_records(fix3_ris(shapes), dedupe = "none"))
  expect_identical(r$records$doi, rep("10.1000/abc", length(shapes)))
})

test_that("a DOI keeps the brackets and marks that belong to it", {
  expect_identical(normalise_doi("10.1016/0022-2836(75)"), "10.1016/0022-2836(75)")
  expect_identical(
    normalise_doi("10.1002/(SICI)1097-4571(199301)44:1<1::AID-ASI1>3.0.CO;2-H."),
    "10.1002/(sici)1097-4571(199301)44:1<1::aid-asi1>3.0.co;2-h")
  expect_identical(normalise_doi(c(NA, "", "110.1000/abc", "10.1000/")),
                   rep(NA_character_, 4))
  # A stray percent sign is not an escape, and does not stop the read.
  expect_identical(normalise_doi("10.1000/a%zz"), "10.1000/a%zz")
})

test_that("two exports of one paper join by DOI however each writes it", {
  f1 <- tempfile(fileext = ".ris"); f2 <- tempfile(fileext = ".ris")
  writeLines(c("TY  - JOUR", "TI  - Effects of sleep on memory in adults", "AU  - Smith, J.",
               "PY  - 2019", "DO  - https://www.doi.org/10.1000/Sleep.1", "ER  - "), f1)
  writeLines(c("TY  - JOUR", "TI  - Sleep and memory: a trial", "AU  - Jones, K.",
               "PY  - 2020", "DO  - 10.1000/sleep.1.", "ER  - "), f2)
  r <- gr_records(c(f1, f2), dedupe = "doi")
  expect_identical(r$counts$n[r$counts$stage == "duplicates removed"], 1L)
})

test_that("a DOI field with text and no DOI is reported, once for the file", {
  f <- fix3_ris(c("10.1000/abc", "not available", "see publisher"))
  w <- list()
  r <- withCallingHandlers(gr_records(f, dedupe = "none"), gr_doi_unread = function(c) {
    w[[length(w) + 1L]] <<- c
    invokeRestart("muffleWarning")
  })
  expect_length(w, 1L)
  expect_match(conditionMessage(w[[1]]), "2 DOI field")
  expect_match(conditionMessage(w[[1]]), basename(f), fixed = TRUE)
  expect_identical(r$records$doi, c("10.1000/abc", NA, NA))
})

test_that("a BibTeX entry in parentheses is read", {
  f <- tempfile(fileext = ".bib")
  writeLines(c(
    "@Article{k0, title = {A first title for a study}, year = 2018}",
    "@Article(key1, title = {A second title (for a) study}, year = 2019)",
    "@comment(ignored = 1)",
    "see @smith (2019) for more",
    "@book (key2,", " title = \"A third (quoted) M\\\"uller title\", author = \"Xu, Y\",",
    " year = 2020", ")",
    "@Article{k3, title = {A fourth title}, abstract = {ask @who (2020), n = 5}, year = 2017}"), f)
  r <- expect_no_warning(gr_records(f, dedupe = "none"))
  expect_identical(r$records$title,
                   c("A first title for a study", "A second title (for a) study",
                     "A third (quoted) Müller title", "A fourth title"))
  expect_identical(r$records$year, c("2018", "2019", "2020", "2017"))
  expect_identical(r$records$authors[3], "Xu, Y")
})

test_that("a parenthesis entry that never closes is reported, not dropped in silence", {
  f <- tempfile(fileext = ".bib")
  writeLines(c("@Article{k0, title = {A first title for a study}, year = 2018}",
               "@misc(k4, title = {Never closed}, year = 2001"), f)
  expect_warning(r <- gr_records(f), "line 2 has no closing parenthesis",
                 class = "gr_bib_unterminated")
  expect_identical(nrow(r$records), 1L)
})

test_that("an import gives the same frame as one record at a time", {
  f <- tempfile(fileext = ".ris")
  writeLines(c("TY  - JOUR", "TI  - First title of a study", "AU  - Smith, J.", "AU  - Lee, K.",
               "PY  - 2019/03/12", "JO  - Journal of Things", "AB  - An abstract that",
               "wraps onto a second line.", "ER  - ",
               "TY  - CHAP", "T1  - Second title of a study", "A1  - Jones, K.", "Y1  - 2020",
               "KW  - one", "KW  - two", "ER  - ",
               "TY  - JOUR", "TI  - Third title, with no end tag", "PY  - 2021"), f)
  r <- gr_records(f, dedupe = "none")$records
  expect_identical(r$record_id, 1:3)
  expect_identical(r$authors, c("Smith, J.; Lee, K.", "Jones, K.", NA))
  expect_identical(r$year, c("2019", "2020", "2021"))
  expect_identical(r$abstract[1], "An abstract that wraps onto a second line.")
  expect_identical(r$keywords, c(NA, "one; two", NA))
  expect_identical(r$type, c("JOUR", "CHAP", "JOUR"))
  expect_true(all(r$source_file == basename(f)))
  cols <- setdiff(.gr_record_cols, "record_id")
  expect_true(all(vapply(r[cols], is.character, logical(1))))
})

test_that("a large RIS export does not take a data frame per record", {
  skip_on_cran()
  n <- 4000L
  f <- tempfile(fileext = ".ris")
  writeLines(unlist(lapply(seq_len(n), function(i) {
    c("TY  - JOUR", sprintf("TI  - Title number %d of a study", i),
      sprintf("AU  - Author%d, A.", i), "PY  - 2019", sprintf("DO  - 10.1000/x%d", i), "ER  - ")
  })), f)
  t <- system.time(df <- read_export(f))[["elapsed"]]
  expect_identical(nrow(df), n)
  expect_identical(df$doi[n], sprintf("10.1000/x%d", n))
  # About 0.25 ms a record; a data frame per record was about 1.2 ms. The
  # limit is loose so a busy machine does not fail it.
  expect_lt(t, 4)
})
