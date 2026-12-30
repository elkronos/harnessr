# test-synth-references-values.R: the reference list of a rechecked write-up,
# repeated numeric citations, and the table of values. Offline.

rv_synth <- function(reply, ...) {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L), authors = c("Smith, J.", "Lee, K."),
                    year = c(2019, 2020), title = c("First", "Second"))
  suppressWarnings(suppressMessages(gr_synthesise(
    tab, question = "How large?", outline = c(F = "Sizes"), client = hr_mock_client(reply), ...)))
}

test_that("gr_recheck() adds a reference list to a write-up that cited nobody", {
  s <- rv_synth("Trials were large.")
  expect_null(s$references)
  cited <- "## F\n\nTrials were large [study 1]."
  r <- gr_recheck(s, cited)
  expect_length(r$references, 1L)
  expect_match(r$text, "## References", fixed = TRUE)
  # Cited, then not, then cited again.
  none <- gr_recheck(r, "## F\n\nTrials were large.")
  expect_null(none[["references"]])
  expect_identical(gr_recheck(none, cited)$text, r$text)
  # Not wanted, or saved before that was recorded: none is added.
  off <- rv_synth("Trials were large.", references = FALSE)
  expect_length(gr_recheck(off, cited)$references, 0L)
  s$list_if_cited <- NULL
  expect_length(gr_recheck(s, cited)$references, 0L)
  # A write-up that cites someone is the object it always was.
  expect_false("list_if_cited" %in% names(rv_synth("Trials were large [study 1].")))
})

test_that("a numeric citation names a study once", {
  s <- rv_synth("Trials were large [studies 1-2] [study 1].", cite_style = "numeric")
  expect_match(s$text, "large (1, 2).", fixed = TRUE)
})

test_that("value_status() takes the first verified row, else the closest, first on a tie", {
  used <- data.frame(document = c("a", "b", "c"), study = 1:3, x = c(1.5, 2, NA),
                     y = c("p", "q", "r"))
  ev <- data.frame(
    document = c("a", "a", "a", "b", "b", "b", "c", "c"),
    field = c("x", "x", "x", "x", "x", "x", "x", "y"),
    quote = c("near", "first", "second", "low", "tie one", "tie two", "for a blank cell", " "),
    verified = c(FALSE, TRUE, TRUE, NA, FALSE, FALSE, TRUE, FALSE),
    match = c(0.9, 0.2, 1, NA, 0.5, 0.5, 1, 0.1), chunk_id = 1:8)
  ext <- structure(list(evidence = ev, fields = list(x = "X", y = "Y")), class = "gr_extraction")
  v <- harnessr:::value_status(ext, used, c("x", "y"))
  expect_identical(v$study, rep(1:3, each = 2))
  expect_identical(v$field, rep(c("x", "y"), 3))
  expect_identical(v$value, c("1.5", "p", "2", "q", NA, "r"))
  expect_identical(v$status, c("verified", "unverified", "unverified", "unverified",
                               "not reported", "unverified"))
  expect_identical(v$quote, c("first", NA, "tie one", NA, NA, NA))
  expect_identical(v$chunk_id, c(2L, NA, 5L, NA, NA, 8L))
  expect_identical(v$page, rep(NA_integer_, 6))
})

test_that("value_status() does not build a table for every cell", {
  n <- 400L
  fields <- paste0("f", 1:15)
  used <- data.frame(document = paste0("d", seq_len(n)), study = seq_len(n))
  used[fields] <- "v"
  ev <- expand.grid(field = fields, document = used$document, stringsAsFactors = FALSE)
  ev$verified <- TRUE
  ev$quote <- "q"
  ext <- structure(list(evidence = ev, fields = stats::setNames(as.list(fields), fields)),
                   class = "gr_extraction")
  # Memory, not time, which depends on the machine: over 500 MB before, when
  # the evidence was scanned again for each of the 6,000 cells.
  profiled <- capabilities("profmem")
  log <- withr::local_tempfile(lines = character(0))
  if (profiled) utils::Rprofmem(log, threshold = 1000)
  v <- harnessr:::value_status(ext, used, fields)
  if (profiled) utils::Rprofmem(NULL)
  bytes <- suppressWarnings(as.numeric(sub(" :.*", "", readLines(log))))
  expect_identical(nrow(v), n * 15L)
  expect_lt(sum(bytes, na.rm = TRUE), 1e8)
})

test_that("numeric citations need no bibliographic column", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 2L, n_unverified = 0L,
                    design = c("trial", "survey"), n = c(120L, 300L))
  cl <- hr_mock_client("Trials were large [study 1] [study 2].")
  run <- function(...) suppressMessages(gr_synthesise(tab, question = "How large?",
                                                      outline = c(F = "Sizes"), client = cl, ...))
  expect_no_warning(s <- run(cite_style = "numeric"))
  expect_identical(s$cite_style, "numeric")
  expect_match(s$text, "large (1, 2).", fixed = TRUE)
  # The numbers are followed up in a list of the documents.
  expect_identical(s$references, c("1. a.pdf.", "2. b.pdf."))
  r <- gr_recheck(s)
  expect_identical(r$text, s$text)
  expect_identical(r$references, s$references)
  expect_null(run(cite_style = "numeric", references = FALSE)$references)
  # The other styles print what they did.
  expect_null(run(cite_style = "marker")$references)
  expect_identical(suppressWarnings(run(cite_style = "author-year"))$cite_style, "marker")
})

test_that("a reference whose title ends in ? or ! has no full stop after it", {
  used <- data.frame(study = 1:3, document = c("a.pdf", "b.pdf", "c.pdf"),
                     authors = c("Smith, J.", "Lee, K.", "Garcia, R."), year = c(2019, 2020, 2021),
                     title = c("Does it work?", "Yes, it does!", "It may."), venue = c("BMJ", "BMJ", NA))
  cols <- harnessr:::bib_columns(used)
  refs <- function(u, style) harnessr:::reference_list(u, harnessr:::bib_keys(u, cols), 1:3, cols, style)
  expect_identical(refs(used, "numeric"), c("1. Smith, J. (2019). Does it work? BMJ.",
                                            "2. Lee, K. (2020). Yes, it does! BMJ.",
                                            "3. Garcia, R. (2021). It may."))
  used$venue <- NA_character_
  expect_true("- Smith, J. (2019). Does it work?" %in% refs(used, "author-year"))
})
