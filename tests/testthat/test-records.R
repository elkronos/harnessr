# test-records.R -- the search export, and the numbers a review reports from it.
#
# The parsing is the easy half. What these test is the dialect drift between
# what Scopus, PubMed, Web of Science and Mendeley each call the same field, and
# the two judgements that can attribute one paper's findings to another: whether
# two records are one work, and which document on disk a record refers to.
# Nothing here calls a model.

ris_file <- function(lines, env = parent.frame()) {
  p <- withr::local_tempfile(fileext = ".ris", .local_envir = env)
  writeLines(lines, p); p
}

test_that("RIS parses across the dialects databases actually emit", {
  p <- ris_file(c(
    "TY  - JOUR", "AU  - Smith, J.", "AU  - Okafor, A.",
    "TI  - Cognitive load and retention", "JO  - Journal of Educational Psychology",
    "PY  - 2019", "DO  - https://doi.org/10.1037/EDU0000123",
    "AB  - We conducted a randomised trial of spaced practice",
    "against massed practice in 482 adult learners.",
    "L1  - files/smith2019.pdf", "DB  - Scopus", "ER  - "))
  r <- harnessr:::records_from_ris(readLines(p, warn = FALSE), "scopus.ris")

  expect_equal(nrow(r), 1L)
  # Repeated AU tags are one author list.
  expect_identical(r$authors, "Smith, J.; Okafor, A.")
  expect_identical(r$year, "2019")
  # A DOI arrives bare, as a URL and with a "doi:" prefix; one shape, or two
  # exports of one paper cannot be recognised as one paper.
  expect_identical(r$doi, "10.1037/edu0000123")
  # A wrapped abstract is joined to the tag it continues, not dropped. Half an
  # abstract is worse than none, because nothing looks wrong.
  expect_match(r$abstract, "482 adult learners", fixed = TRUE)
  expect_identical(r$file, "files/smith2019.pdf")
  expect_identical(r$database, "Scopus")
})

test_that("PubMed's DP is a date, not a database", {
  # DP is "database provider" in the RIS specification and "date of publication"
  # in what PubMed exports. Read as a provider, every PubMed record loses its
  # year -- and a citation with no year is not one anybody can follow up.
  p <- ris_file(c("TY  - JOUR", "AU  - Smith J", "TI  - A trial", "JF  - J Educ Psychol",
                  "DP  - 2019 Mar", "AN  - 30987654", "ER  -"))
  r <- harnessr:::records_from_ris(readLines(p, warn = FALSE), "pubmed.ris")
  expect_identical(r$year, "2019")
  expect_identical(r$venue, "J Educ Psychol")
  expect_identical(r$accession, "30987654")
  expect_true(is.na(r$database))

  # Dates come in several shapes and a year is whatever four digits are there.
  for (d in c("2019", "2019/03/12", "2019 Mar", "c2019", "12 March 2019")) {
    p2 <- ris_file(c("TY  - JOUR", "TI  - x", paste("PY  -", d), "ER  -"))
    expect_identical(harnessr:::records_from_ris(readLines(p2, warn = FALSE), "x")$year, "2019",
                     info = d)
  }
  # And something that is not a date does not become one.
  p3 <- ris_file(c("TY  - JOUR", "TI  - x", "PY  - in press", "ER  -"))
  expect_true(is.na(harnessr:::records_from_ris(readLines(p3, warn = FALSE), "x")$year))
})

test_that("a missing final ER does not lose the last record", {
  # Real exports truncate. Losing the last record silently is the worst way to
  # be wrong here: the count is off by one and nothing says so.
  p <- ris_file(c("TY  - JOUR", "TI  - First", "PY  - 2019", "ER  - ",
                  "TY  - JOUR", "TI  - Second", "PY  - 2020"))
  r <- harnessr:::records_from_ris(readLines(p, warn = FALSE), "x")
  expect_equal(nrow(r), 2L)
  expect_identical(r$title, c("First", "Second"))
})

test_that("BibTeX survives braces, escapes and multi-word surnames", {
  p <- withr::local_tempfile(fileext = ".bib")
  writeLines(c(
    "@article{Chen2020,",
    "  author = {Chen, W. and Dubois, M.-C. and van der Berg, P.},",
    "  title = {Spacing and {DNA} sequence recall},",
    "  journal = {Memory {\\&} Cognition},",
    "  year = {2020},",
    "  doi = {10.3758/s13421-020-01099-1}",
    "}"), p)
  r <- harnessr:::records_from_bib(readLines(p, warn = FALSE), "mendeley.bib")

  expect_equal(nrow(r), 1L)
  # Capitalisation-protecting braces are not part of the value, and a regex that
  # stops at the first "}" would cut the title at {DNA}.
  expect_identical(r$title, "Spacing and DNA sequence recall")
  # An escaped ampersand is an ampersand, not a backslash and an ampersand.
  expect_identical(r$venue, "Memory & Cognition")
  # " and " becomes the same separator RIS produces, so downstream sees one
  # convention rather than two.
  expect_identical(r$authors, "Chen, W.; Dubois, M.-C.; van der Berg, P.")
  expect_identical(harnessr:::bib_surnames(r$authors), c("Chen", "Dubois", "van der Berg"))
})

test_that("the parser is chosen by content, not by extension", {
  # Web of Science writes RIS into a .txt and Scholar writes BibTeX into one.
  p <- withr::local_tempfile(fileext = ".txt")
  writeLines(c("TY  - JOUR", "TI  - In a txt file", "PY  - 2019", "ER  -"), p)
  expect_identical(harnessr:::read_export(p)$title, "In a txt file")

  b <- withr::local_tempfile(fileext = ".txt")
  writeLines(c("@article{x, title = {Also a txt file}, year = {2020}}"), b)
  expect_identical(harnessr:::read_export(b)$title, "Also a txt file")

  # And something that is neither says so rather than contributing silently.
  junk <- withr::local_tempfile(fileext = ".ris")
  writeLines(c("just some prose", "with no tags at all"), junk)
  expect_warning(out <- harnessr:::read_export(junk), class = "gr_unknown_export")
  expect_equal(nrow(out), 0L)
})

test_that("the same work from three databases is one record", {
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Cognitive load and retention",
               "PY  - 2019", "DO  - 10.1037/edu0000123", "DB  - Scopus", "ER  -"),
             file.path(d, "scopus.ris"))
  writeLines(c("TY  - JOUR", "AU  - Smith J", "TI  - Cognitive Load and Retention.",
               "DP  - 2019 Mar", "DO  - 10.1037/EDU0000123", "ER  -"),
             file.path(d, "pubmed.ris"))
  writeLines(c("@article{s, author = {Smith, J.}, title = {Cognitive load and retention},",
               "year = {2019}, doi = {10.1037/edu0000123}}"), file.path(d, "m.bib"))

  r <- gr_records(d)
  expect_equal(nrow(r$records), 3L)
  expect_equal(sum(is.na(r$records$duplicate_of)), 1L)
  expect_equal(r$counts$n[r$counts$stage == "records identified"], 3L)
  expect_equal(r$counts$n[r$counts$stage == "duplicates removed"], 2L)
  expect_equal(r$counts$n[r$counts$stage == "records screened"], 1L)
  # Every duplicate points at the row it repeats, so the drop is auditable.
  expect_true(all(r$records$duplicate_of[!is.na(r$records$duplicate_of)] == 1L))
})

test_that("a title match cannot merge two papers that have different DOIs", {
  # Similar titles happen. Merging two studies is the error the whole pipeline
  # exists to avoid, and a DOI is the thing that settles it.
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "TI  - Spacing and retention", "PY  - 2019",
               "DO  - 10.1000/aaa", "ER  -",
               "TY  - JOUR", "TI  - Spacing and retention", "PY  - 2019",
               "DO  - 10.1000/bbb", "ER  -"), file.path(d, "a.ris"))
  r <- gr_records(d)
  expect_equal(sum(is.na(r$records$duplicate_of)), 2L)

  # With no DOI on either, the title-and-year fallback does merge them.
  d2 <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "TI  - Spacing and retention", "PY  - 2019", "ER  -",
               "TY  - JOUR", "TI  - Spacing and Retention.", "PY  - 2019", "ER  -"),
             file.path(d2, "a.ris"))
  expect_equal(sum(is.na(gr_records(d2)$records$duplicate_of)), 1L)
  # Unless you say not to.
  expect_equal(sum(is.na(gr_records(d2, dedupe = "doi")$records$duplicate_of)), 2L)
  expect_equal(sum(is.na(gr_records(d2, dedupe = "none")$records$duplicate_of)), 2L)
})

test_that("records are matched to documents, and unmatched ones are a finding", {
  files <- withr::local_tempdir()
  for (f in c("smith2019.pdf", "garcia2022.pdf")) writeLines("x", file.path(files, f))
  writeLines("x", file.path(files, "unrelated.pdf"))
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Cognitive load", "PY  - 2019", "ER  -",
               "TY  - JOUR", "AU  - Garcia, R.", "TI  - No effect", "PY  - 2022", "ER  -",
               "TY  - JOUR", "AU  - Nobody, N.", "TI  - Never obtained", "PY  - 2020", "ER  -"),
             file.path(d, "a.ris"))
  r <- gr_records(d, files = files)

  # Author-surname-and-year is how people name downloaded PDFs, and without it
  # the stricter routes match almost nothing in a real folder.
  expect_identical(basename(r$records$file), c("smith2019.pdf", "garcia2022.pdf", NA))
  expect_identical(r$records$retrieved, c(TRUE, TRUE, FALSE))
  # A record with no document is part of the review -- "sought but not
  # retrieved" -- not something a folder listing can even represent.
  expect_equal(r$counts$n[r$counts$stage == "reports not retrieved"], 1L)
  expect_equal(r$counts$n[r$counts$stage == "reports retrieved"], 2L)
  expect_identical(basename(r$unmatched_files), "unrelated.pdf")
  expect_output(print(r), "match no record")
})

test_that("an ambiguous author and year matches nothing rather than guessing", {
  # Two Smith 2019 papers and one smith2019.pdf. Letting the first claim it is a
  # coin flip presented as a match, and is how one paper's findings end up
  # attributed to another.
  files <- withr::local_tempdir()
  writeLines("x", file.path(files, "smith2019.pdf"))
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - First paper", "PY  - 2019", "ER  -",
               "TY  - JOUR", "AU  - Smith, J.", "TI  - Second paper", "PY  - 2019", "ER  -"),
             file.path(d, "a.ris"))
  r <- gr_records(d, files = files)
  expect_identical(r$records$retrieved, c(FALSE, FALSE))
  expect_length(r$unmatched_files, 1L)

  # An explicit path in the export is not ambiguous, and still wins.
  d2 <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - First paper", "PY  - 2019",
               "L1  - smith2019.pdf", "ER  -",
               "TY  - JOUR", "AU  - Smith, J.", "TI  - Second paper", "PY  - 2019", "ER  -"),
             file.path(d2, "a.ris"))
  r2 <- gr_records(d2, files = files)
  expect_identical(r2$records$retrieved, c(TRUE, FALSE))
})

test_that("gr_search refuses to record a source without its query", {
  # "We searched PubMed" is not a search strategy. PRISMA item 7 asks for the
  # full strategy for at least one database so that it could be repeated.
  expect_error(gr_search(c("PubMed", "Scopus")), class = "gr_bad_search")
  expect_error(gr_search(c(PubMed = "")), class = "gr_bad_search")
  expect_error(gr_search(c(PubMed = "q"), dates = c("2026-01-01", "2026-01-02")),
               class = "gr_bad_search")
  expect_warning(gr_search(c(PubMed = "q"), dates = "last Tuesday"),
                 class = "gr_bad_search_date")

  s <- gr_search(c(PubMed = "spaced practice[tiab]", Scopus = "TITLE-ABS-KEY(spacing)"),
                 dates = "2026-02-14", registration = "PROSPERO CRD1")
  expect_length(s$databases, 2L)
  expect_identical(unname(s$dates), c("2026-02-14", "2026-02-14"))
  expect_output(print(s), "PROSPERO CRD1")
  # Not registering is a legitimate answer; not saying so is not.
  expect_output(print(gr_search(c(PubMed = "q"))), "NOT REGISTERED")
})

test_that("a record set is a corpus source, and its counts reach the flow diagram", {
  files <- withr::local_tempdir()
  writeLines(c("A randomised trial of spacing with 482 participants."),
             file.path(files, "smith2019.txt"))
  writeLines(c("A cohort study of spacing with 611 participants."),
             file.path(files, "lee2021.txt"))
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Cognitive load", "PY  - 2019",
               "DO  - 10.1000/aaa", "ER  -",
               "TY  - JOUR", "AU  - Smith, J.", "TI  - Cognitive load", "PY  - 2019",
               "DO  - 10.1000/aaa", "ER  -",
               "TY  - JOUR", "AU  - Lee, M.", "TI  - A replication", "PY  - 2021", "ER  -",
               "TY  - JOUR", "AU  - Gone, G.", "TI  - Never obtained", "PY  - 2020", "ER  -"),
             file.path(d, "a.ris"))
  recs <- gr_records(d, files = files,
                     search = gr_search(c(Scopus = "q"), dates = "2026-02-14"))

  out <- quiet(gr_read_many(recs, "How many participants?", "fast", client = mock_echo("AN ANSWER")))
  # The duplicate and the unretrieved record are not read; the two documents are.
  expect_equal(nrow(out$summary), 2L)
  expect_setequal(out$summary$document, c("smith2019.txt", "lee2021.txt"))

  fl <- gr_flow(records = recs)
  expect_identical(fl$stage[1], "records identified")
  expect_equal(fl$n[fl$stage == "records identified"], 4L)
  expect_equal(fl$n[fl$stage == "duplicates removed"], 1L)
  expect_equal(fl$n[fl$stage == "reports not retrieved"], 1L)
})

test_that("bibliographic identity comes from the export, not from a model", {
  # The one part of a citation that must be exactly right had, until the export
  # existed, the loosest guarantee in the pipeline: a model reading a title page.
  files <- withr::local_tempdir()
  writeLines("A randomised trial of spacing with 482 participants.",
             file.path(files, "smith2019.txt"))
  d <- withr::local_tempdir()
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "AU  - Okafor, A.",
               "TI  - Cognitive load and retention", "JO  - J Educ Psychol",
               "PY  - 2019", "DO  - 10.1000/aaa", "ER  -"), file.path(d, "a.ris"))
  recs <- gr_records(d, files = files)

  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("fill a data-extraction form", sys, fixed = TRUE)) {
      return('{"design":"randomised trial","design__quote":"A randomised trial of spacing"}')
    }
    "The trial reported a benefit [study 1]."
  })
  ext <- quiet(gr_extract(recs, gr_fields(design = gr_field("study design")), client = cl))
  expect_identical(ext$table$authors, "Smith, J.; Okafor, A.")
  expect_identical(ext$table$year, "2019")

  syn <- quiet(gr_synthesise(ext, question = "Q?", outline = c(Findings = "what"), client = cl))
  expect_identical(syn$cite_style, "author-year")
  expect_match(syn$text, "(Smith & Okafor, 2019)", fixed = TRUE)
  # The separator records.R uses internally is not a citation convention.
  expect_match(syn$references[1], "Smith, J., Okafor, A.", fixed = TRUE)
  expect_false(grepl(";", syn$references[1], fixed = TRUE))

  # And the model was still never shown any of it.
  shown <- paste(vapply(cl$calls(), function(x)
    paste(vapply(x$messages, function(m) as.character(m$content), character(1)), collapse = " "),
    character(1)), collapse = " ")
  writing <- Filter(function(x) grepl("<studies>", paste(vapply(x$messages,
    function(m) as.character(m$content), character(1)), collapse = " "), fixed = TRUE), cl$calls())
  wrote <- paste(vapply(writing, function(x)
    paste(vapply(x$messages, function(m) as.character(m$content), character(1)), collapse = " "),
    character(1)), collapse = " ")
  expect_false(grepl("Okafor", wrote, fixed = TRUE))
})

test_that("gr_records rejects what it cannot read, clearly", {
  expect_error(gr_records(withr::local_tempdir()), class = "gr_no_exports")
  expect_error(gr_records("no-such-file.ris"), class = "gr_no_exports")
  empty <- withr::local_tempdir()
  writeLines("nothing useful", file.path(empty, "a.ris"))
  expect_error(suppressWarnings(gr_records(empty)), class = "gr_no_exports")
  expect_error(gr_records(ris_file(c("TY  - JOUR", "TI  - x", "ER  -")), search = "not a search"),
               class = "gr_bad_search")
})

test_that("a record that lost its first line is kept, and said", {
  rec <- function(title, author, ty = "TY  - JOUR", er = "ER  - ") {
    c(ty, paste0("AU  - ", author), paste0("TI  - ", title), "PY  - 2020", er, "")
  }
  read <- function(...) {
    f <- withr::local_tempfile(fileext = ".ris")
    writeLines(c(...), f)
    said <- NULL
    r <- withCallingHandlers(gr_records(f), gr_export_mended = function(w) {
      said <<- c(said, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
    list(titles = r$records$title, authors = r$records$authors, n = r$counts$n[1], said = said,
         records = r$records)
  }
  titles <- c("Alpha trial of spacing", "Beta trial of spacing", "Gamma trial of spacing")
  who <- c("A, B.", "C, D.", "E, F.")
  whole <- read(rec(titles[1], who[1]), rec(titles[2], who[2]), rec(titles[3], who[3]))
  expect_null(whole$said)
  for (k in 1:3) {
    ty <- replace(rep("TY  - JOUR", 3), k, "")
    r <- read(rec(titles[1], who[1], ty[1]), rec(titles[2], who[2], ty[2]),
              rec(titles[3], who[3], ty[3]))
    expect_setequal(r$titles, titles)
    expect_equal(r$n, 3)
    expect_length(r$said, 1L)
  }
  # Written otherwise, it is still the start of a record, with or without ER.
  for (l in c(" TY  - JOUR", "ty  - JOUR", "TY- JOUR", "\u200bTY  - JOUR")) for (er in c("ER  - ", "")) {
    r <- read(rec(titles[1], who[1], er = er), rec(titles[2], who[2], l))
    expect_equal(r$titles, titles[1:2])
    expect_null(r$said)
  }
  # Fields written before TY belong to the record that has no title without them.
  r <- read("ID  - 1", "TI  - Alpha trial of spacing", "TY  - JOUR", "AU  - A, B.", "ER  - ")
  expect_equal(r$titles, titles[1])
  expect_equal(r$authors, "A, B.")
  # Neither a doubled ER nor a stray field is a record.
  r <- read(rec(titles[1], who[1]), "ER  - ", "", "some header", rec(titles[2], who[2]))
  expect_equal(r$n, 2)
  expect_null(r$said)
  r <- read(rec(titles[1], who[1]), "DB  - Scopus", "ER  - ")
  expect_equal(r$n, 1)
  expect_length(r$said, 1L)
  # Both lines lost: nothing marks where one ends, so it is said.
  r <- read(rec(titles[1], who[1], er = ""), rec(titles[2], who[2], ""))
  expect_match(r$said, "more than one title")

  # Fields left after an ER never join the next record, which would give one
  # paper another's abstract.
  r <- read(rec(titles[1], who[1]), "AB  - Abstract of the Smith paper.", "ER  - ",
            rec(titles[2], who[2]))
  expect_equal(r$n, 2)
  expect_equal(r$records$abstract, c(NA_character_, NA_character_))
  expect_match(r$said, "left out")
  # A line of an abstract that opens "ER - " ends no record.
  r <- read("TY  - JOUR", paste0("TI  - ", titles[1]), "AB  - Tumours were",
            "ER - positive in most patients.", "PY  - 2020", "ER  - ", "EF  - ")
  expect_equal(r$n, 1)
  expect_equal(as.integer(r$records$year), 2020L)
  expect_match(r$records$abstract, "positive in most")
  expect_null(r$said)

  f <- withr::local_tempfile(fileext = ".nbib")
  # A chapter with blank lines between its fields is one record.
  writeLines(c("PMID- 1", "", "TI  - Alpha chapter on spacing", "", "BTI - The book of spacing", "",
               "DP  - 2020"), f)
  expect_no_warning(r <- gr_records(f))
  expect_equal(nrow(r$records), 1)
  writeLines(c("PMID- 1", "TI  - Alpha trial of spacing", "AU  - Smith J", "DP  - 2020", "",
               "TI  - Beta trial of spacing", "AU  - Lee K", "DP  - 2020", "",
               "PMID- 3", "TI  - Gamma trial of spacing", "", "AU  - Kim S", "DP  - 2020"), f)
  expect_warning(r <- gr_records(f), "PMID", class = "gr_export_mended")
  expect_equal(r$records$title, titles)
  expect_equal(r$records$authors, c("Smith J", "Lee K", "Kim S"))
})

test_that("works that share a DOI are not merged when title and author both differ", {
  rec <- function(title, author, doi, ab = NULL) {
    c("TY  - ABST", if (!is.null(author)) paste0("AU  - ", author), paste0("TI  - ", title),
      "PY  - 2020", paste0("DO  - ", doi), if (!is.null(ab)) paste0("AB  - ", ab), "ER  - ")
  }
  f <- withr::local_tempfile(fileext = ".ris")
  supp <- "10.1111/suppl.123"
  writeLines(c(rec("Sleep and memory in older adults: a cohort", "Smith, J.", supp),
               rec("Exercise reduces falls: a randomised trial", "Jones, K.", supp, "Falls fell."),
               rec("Exercise reduces falls", "Jones K", supp),
               rec("Sleep & memory in older adults", "Smith J", supp, "Memory held.")), f)
  for (how in c("doi", "doi+title")) {
    expect_warning(r <- gr_records(f, dedupe = how), "works of their own", class = "gr_shared_doi")
    expect_identical(r$records$duplicate_of, c(NA, NA, 2L, 1L))
    expect_equal(r$records$abstract[1:2], c("Memory held.", "Falls fell."))
  }

  # A swapped word is another work, however much of the title is the same.
  writeLines(c(rec("Prevalence of depression among nursing students", "Smith, J.", supp),
               rec("Prevalence of anxiety among nursing students", "Jones, K.", supp, "Anxiety.")), f)
  expect_warning(r <- gr_records(f), "works of their own", class = "gr_shared_doi")
  expect_identical(r$records$duplicate_of, c(NA_integer_, NA_integer_))
  # The authors do not settle it (one team's two abstracts, say): said, not silent.
  for (who in list(c("Smith, J.", "Smith, J."), c("Smith, J.", "Smith, B."), c("Smith, J.", NA))) {
    writeLines(c(rec("Prevalence of depression among nursing students", who[1], supp),
                 rec("Prevalence of anxiety among nursing students", if (!is.na(who[2])) who[2],
                     supp, "Anxiety.")), f)
    expect_warning(r <- gr_records(f), "titles differ", class = "gr_shared_doi")
    expect_identical(r$records$duplicate_of, c(NA, 1L))
  }
  # A longer title by another author may be either, so it is said.
  writeLines(c(rec("Postpartum depression and sleep", "Smith, J.", supp),
               rec("Postpartum depression and sleep in fathers of twins", "Jones, K.", supp)), f)
  expect_warning(r <- gr_records(f), "the authors do", class = "gr_shared_doi")
  # One surname, two spellings.
  writeLines(c(rec("Sleep and memory in older adults", "O'Brien, J.", supp),
               rec("Sommeil et souvenirs chez des personnes", "OBrien J", supp),
               rec("Sueno y recuerdos de personas mayores", "Anonymous", supp)), f)
  expect_warning(r <- gr_records(f), "titles differ", class = "gr_shared_doi")
  expect_identical(r$records$duplicate_of, c(NA, 1L, 1L))

  # One paper, written otherwise: still merged, and without a word where the
  # titles share their words.
  one <- "10.1000/x12345"
  writeLines(c(rec("Sleep and memory in older adults: a cohort study", "Smith, J.", one),
               rec("SLEEP AND MEMORY IN OLDER ADULTS", "Jane Smith", one),
               rec("Memory and sleep in older adults", "Smith JA", one)), f)
  expect_no_warning(r <- gr_records(f))
  expect_identical(r$records$duplicate_of, c(NA, 1L, 1L))
  # A translated title keeps its author, and an unknown author settles nothing.
  writeLines(c(rec("Sleep and memory in older adults", "Garcia, M.", one),
               rec("Sue\u00f1o y rendimiento en personas mayores", "Garcia M", one),
               rec("Schlaf bei \u00e4lteren Menschen", NULL, one)), f)
  expect_warning(r <- gr_records(f), "titles differ", class = "gr_shared_doi")
  expect_identical(r$records$duplicate_of, c(NA, 1L, 1L))
})

test_that("named search dates go to the databases by name", {
  db <- c(PubMed = "a", Scopus = "b")
  s <- gr_search(db, dates = c(Scopus = "2026-01-01", PubMed = "2025-05-05"))
  expect_identical(s$dates, c("2025-05-05", "2026-01-01"))
  dates <- as.Date(c(Scopus = "2026-01-01", PubMed = "2025-05-05"))
  names(dates) <- c("Scopus", "PubMed")
  expect_identical(gr_search(db, dates = dates)$dates, c("2025-05-05", "2026-01-01"))
  expect_error(gr_search(db, dates = c(Scopus = "2026-01-01", Embase = "2025-05-05")),
               "Embase", class = "gr_bad_search")
  expect_error(gr_search(db, dates = c(PubMed = "2026-01-01", PubMed = "2025-05-05")),
               class = "gr_bad_search")
  # No names, or one date for all, as before.
  expect_identical(gr_search(db, dates = c("2026-01-01", "2025-05-05"))$dates,
                   c("2026-01-01", "2025-05-05"))
  expect_identical(gr_search(db, dates = c(PubMed = "2026-01-01"))$dates, rep("2026-01-01", 2))
  # One source searched twice: names that repeat in the same order still fit.
  twice <- c("2026-01-01", "2025-05-05", "2025-06-06")
  expect_identical(gr_search(c(PubMed = "a", PubMed = "b", Scopus = "c"),
                             dates = stats::setNames(twice, c("PubMed", "PubMed", "Scopus")))$dates,
                   twice)
})

test_that("HTML markup in a title hides neither a duplicate nor its file", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "x.ris")
  rec <- function(title, doi = NULL) {
    c("TY  - JOUR", "AU  - Smith, J.", paste0("TI  - ", title), "PY  - 2020",
      if (!is.null(doi)) paste0("DO  - ", doi), "ER  - ")
  }
  tagged <- "<i>Escherichia coli</i> in <b>drinking</b> water"
  writeLines(c(rec(tagged, "10.1000/ec1"), rec("Escherichia coli in drinking water")), ris)
  r <- gr_records(ris)
  expect_identical(r$records$duplicate_of, c(NA, 1L))
  # The title itself is kept as the export wrote it.
  expect_identical(r$records$title[1], tagged)

  writeLines(rec(tagged), ris)
  pdfs <- file.path(dir, "files")
  dir.create(pdfs)
  file.create(file.path(pdfs, "Escherichia coli in drinking water.txt"))
  m <- gr_records(ris, files = pdfs)
  expect_identical(basename(m$records$file), "Escherichia coli in drinking water.txt")
  # A search is measured with the same key.
  seed <- data.frame(title = "Escherichia coli in drinking water", year = "2020",
                     authors = "Smith, J.", stringsAsFactors = FALSE)
  expect_true(gr_search_recall(m, seed)$seeds$found)
  # One DOI, one title with markup: nothing to warn about.
  writeLines(c(rec("<strong>Sleep</strong> &quot;quality&quot; in shift workers", "10.1000/s1"),
               rec("Sleep \"quality\" in shift workers", "10.1000/s1")), ris)
  expect_no_warning(d <- gr_records(ris))
  expect_identical(d$records$duplicate_of, c(NA, 1L))
  expect_identical(harnessr:::plain_title(c("<i>a</i> &amp; b", NA, "p < 0.05")),
                   c("a & b", NA, "p < 0.05"))
})

test_that("'&', '&amp;' and 'and' in a title are one word", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "x.ris")
  rec <- function(title) {
    c("TY  - JOUR", "AU  - Smith, J.", paste0("TI  - ", title), "PY  - 2020", "ER  - ")
  }
  rest <- "exercise in older adults with type 2 diabetes"
  writeLines(c(rec(paste("Diet &", rest)), rec(paste("Diet and", rest)),
               rec(paste("Diet &amp;", rest))), ris)
  expect_identical(gr_records(ris)$records$duplicate_of, c(NA, 1L, 1L))
  # A file is found however its name writes the word, or leaves it out.
  pdfs <- file.path(dir, "files")
  dir.create(pdfs)
  for (title in c("Diet &", "Diet and")) {
    for (name in c("Diet &", "Diet and", if (title == "Diet &") "Diet _")) {
      f <- file.path(pdfs, paste0(name, " ", rest, ".txt"))
      file.create(f)
      writeLines(rec(paste(title, rest)), ris)
      expect_identical(basename(gr_records(ris, files = pdfs)$records$file), basename(f))
      unlink(f, expand = FALSE)
    }
  }
  # The check of a document against its record.
  id <- function(text, title) harnessr:::record_identity(text, title)
  expect_true(id(paste("Diet and", rest), paste("Diet &", rest)))
  expect_true(id(paste("Diet &", rest), paste("Diet and", rest)))
  expect_true(id(paste("Diet", rest), paste("Diet &", rest)))
  expect_false(id(paste("Sleep and", rest), paste("Diet &", rest)))
})

test_that("a duplicate without a DOI is merged whatever the order of the exports", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "x.ris")
  rec <- function(year, doi = NULL, author = "Smith, J.") {
    c("TY  - JOUR", paste0("AU  - ", author), "TI  - Sleep quality in hospital shift workers",
      paste0("PY  - ", year), "JO  - Journal of Sleep", if (!is.null(doi)) paste0("DO  - ", doi),
      "ER  - ")
  }
  # One paper: no DOI, and its DOI with the print and the online year.
  copies <- list(A = rec(2019), B = rec(2020, "10.1000/xyz"), C = rec(2019, "10.1000/xyz"))
  for (o in list(1:3, c(1, 3, 2), c(2, 1, 3), c(2, 3, 1), c(3, 1, 2), 3:1)) {
    writeLines(unlist(copies[o]), ris)
    r <- gr_records(ris)
    # The first row is the one kept, with the DOI the others gave it.
    expect_identical(r$records$duplicate_of, c(NA, 1L, 1L), label = paste(o, collapse = " "))
    expect_identical(r$records$doi[1], "10.1000/xyz")
  }
  # Two DOIs with one title and year are still two papers, and the record
  # without one could be either.
  for (o in list(1:3, c(2, 1, 3), c(2, 3, 1))) {
    writeLines(unlist(list(rec(2019), rec(2019, "10.1000/one"), rec(2019, "10.1000/two"))[o]), ris)
    expect_true(all(is.na(gr_records(ris)$records$duplicate_of)))
  }
  # Another author's paper of that title stays apart, first or last.
  other <- rec(2019, author = "Okafor, A.")
  writeLines(c(other, unlist(copies)), ris)
  expect_identical(gr_records(ris)$records$duplicate_of, c(NA, NA, 2L, 2L))
  # Two copies that each lack something the DOI copy confirms.
  bare <- list(setdiff(rec(2019), "JO  - Journal of Sleep"), setdiff(rec(2019), "AU  - Smith, J."),
               rec(2019, "10.1000/xyz"))
  for (o in list(1:3, c(1, 3, 2), c(2, 1, 3), c(2, 3, 1), c(3, 1, 2), 3:1)) {
    writeLines(unlist(bare[o]), ris)
    expect_identical(gr_records(ris)$records$duplicate_of, c(NA, 1L, 1L))
  }
})

test_that("reading '&' as 'and' loses no file and no duplicate that the title as written finds", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "x.ris")
  pdfs <- file.path(dir, "files")
  dir.create(pdfs)
  rec <- function(title, author = "Smith, J.") {
    c("TY  - JOUR", paste0("AU  - ", author), paste0("TI  - ", title), "PY  - 2020", "ER  - ")
  }
  matched <- function(titles, names) {
    f <- file.path(pdfs, paste0(names, ".txt"))
    file.create(f)
    on.exit(unlink(f, expand = FALSE))
    writeLines(unlist(Map(rec, titles, c("Smith, J.", "Jones, A.")[seq_along(titles)])), ris)
    sub("\\.txt$", "", basename(gr_records(ris, files = pdfs)$records$file))
  }
  # Two titles that part ways only just inside the letters a filename is
  # compared on, which "and" for "&" would push out of them.
  amp <- paste("Diet & exercise in older", c("adults", "adolescents"), "with diabetes")
  word <- sub("&", "and", amp, fixed = TRUE)
  gone <- sub("&", "_", amp, fixed = TRUE)
  expect_identical(matched(amp, amp), amp)
  expect_identical(matched(amp, gone), gone)
  expect_identical(matched(amp, word), word)
  expect_identical(matched(word, amp), amp)
  # One of them does not take the other's file.
  expect_identical(matched(amp[1], amp[2]), NA_character_)
  expect_identical(matched(amp[1], word[2]), NA_character_)
  # A file that spells one title is not contested by a title near it.
  near <- c("Sleeping and health in night nurses", "Sleeping & health")
  expect_identical(matched(near, near[1]), c(near[1], NA))
  # Two works that differ in nothing else each keep the file that spells theirs.
  expect_identical(matched(c(amp[1], word[1]), c(amp[1], word[1])), c(amp[1], word[1]))
  # An export that dropped the "&", or the word, still has the same title.
  dups <- function(titles) {
    writeLines(unlist(lapply(titles, rec)), ris)
    gr_records(ris)$records$duplicate_of
  }
  expect_identical(dups(c("Diet & exercise in older adults", "Diet exercise in older adults",
                          "Diet and exercise in older adults", "Diet AND exercise in older adults")),
                   c(NA, 1L, 1L, 1L))
  # The word counts towards the length a title needs, and only a whole word is one.
  expect_identical(dups(c("Diet and sleep", "Diet & sleep")), c(NA, 1L))
  expect_identical(dups(c("Sandwich eating in Andorra", "Swich eating in orra")), c(NA_integer_, NA))
  id <- function(text, title) harnessr:::record_identity(text, title)
  expect_true(id("Diet exercise in older adults", "Diet and exercise in older adults"))
  expect_true(id("Diet and sleep: a trial", "Diet & sleep"))
  # A title too short to be missed is still not reported missing.
  expect_identical(id("Diet sleep: a trial", "Diet & sleep"), NA)
  expect_false(id("Another paper", "Diet and sleep"))
})

test_that("a DOI goes to no record when it could be either of two works, in any order", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "x.ris")
  rec <- function(author = NULL, doi = NULL, venue = "Journal of Sleep") {
    c("TY  - JOUR", if (!is.null(author)) paste0("AU  - ", author), "TI  - Letter to the editor",
      "PY  - 2019", if (!is.null(venue)) paste0("JO  - ", venue),
      if (!is.null(doi)) paste0("DO  - ", doi), "ER  - ")
  }
  # The works found, as the numbers of the records in each, for every order.
  works <- function(recs) {
    orders <- unique(as.matrix(expand.grid(rep(list(seq_along(recs)), length(recs)))))
    orders <- orders[apply(orders, 1, function(o) !anyDuplicated(o)), , drop = FALSE]
    unique(apply(orders, 1, function(o) {
      writeLines(unlist(recs[o]), ris)
      dup <- gr_records(ris)$records$duplicate_of
      first <- ifelse(is.na(dup), seq_along(o), dup)
      paste(sort(vapply(split(o, first), function(g) paste(sort(g), collapse = "+"), "")),
            collapse = " ")
    }))
  }
  doi <- "10.1000/xyz"
  # Smith's letter and Jones's, and a DOI with no authors.
  expect_identical(works(list(rec("Smith, J."), rec("Jones, B."), rec(doi = doi))), "1 2 3")
  # Two people of one surname, and a DOI that gives no initial.
  expect_identical(works(list(rec("Smith, J."), rec("Smith, K."), rec("Smith", doi))), "1 2 3")
  # Each work's own copies are still found.
  expect_identical(works(list(rec("Smith, J."), rec("Smith, J."), rec("Jones, B."),
                              rec(doi = doi))), "1+2 3 4")
  # The other way round: the record without a DOI could be the DOI's or Jones's.
  expect_identical(works(list(rec(), rec("Jones, B."), rec("Smith, J.", doi))), "1 2 3")
  # With nothing against it, it is the DOI's paper, and so are several copies.
  expect_identical(works(list(rec("Smith, J."), rec("Smith, J.", venue = NULL), rec(),
                              rec("Smith, J.", doi))), "1+2+3+4")
  expect_identical(works(list(rec("Smith, J."), rec("Jones, B."), rec("Smith, J.", doi))), "1+3 2")
  # A preprint or a conference abstract by the same author is a worse fit than
  # the DOI's own journal, and takes no copy from it.
  for (other in c("European Respiratory Congress Abstracts", "medRxiv", "Journal of Sleep Medicine")) {
    expect_identical(works(list(rec("Smith, J.", doi), rec("Smith, J."), rec("Smith, J."),
                                rec("Smith, J.", venue = other))), "1+2+3 4")
    expect_identical(works(list(rec("Smith, J.", doi), rec("Smith, J."),
                                rec("Smith, J.", venue = other))), "1+2 3")
  }
  # Copies of each other that could be either work's are still copies.
  expect_identical(works(list(rec("Smith, J.", doi), rec(), rec(), rec("Jones, B."))), "1 2+3 4")
  expect_identical(works(list(rec("Smith, J."), rec("Smith, J.", venue = NULL), rec("Jones, B."),
                              rec(doi = doi))), "1+2 3 4")
  # One that names no journal could be the DOI's paper or the abstract.
  expect_identical(works(list(rec("Smith, J.", doi), rec("Smith, J.", venue = NULL),
                              rec("Smith, J.", venue = "medRxiv"))), "1 2 3")
  # Without any DOI too.
  expect_identical(works(list(rec("Smith, J."), rec(), rec("Jones, B."))), "1 2 3")
  expect_identical(works(list(rec("Smith, J."), rec("Smith, J.", venue = NULL), rec())), "1+2+3")
})

# One BibTeX article and the same paper from an RIS export that has no DOI.
bib_and_ris <- function(bib, ris = character(0), env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  writeLines(bib, file.path(dir, "a.bib"))
  if (length(ris)) writeLines(c(ris, "ER  - "), file.path(dir, "b.ris"))
  gr_records(dir)$records
}

test_that("a BibTeX @string macro is replaced by its text", {
  r <- bib_and_ris(c(
    "@string{ann = \"Annals\"}",
    "@STRING(JCP = ann # \" of Medicine\")",
    "@article{a, title = {Sleep and memory in older adults}, author = {Smith, J.},",
    "  journal = jcp, year = 2019, doi = {10.1000/abc123}}",
    "@article{b, title = {Diet and mood in younger adults}, author = {Jones, K.},",
    "  journal = {jcp}, year = 2020}",
    "@article{c, title = {Work and rest in nursing staff}, author = {Brown, L.},",
    "  journal = \"The \" # ANN # \" of Care\", year = 2021}",
    "@article{d, title = {Noise and hearing in factories}, author = {Green, P.},",
    "  journal = Nature Medicine, year = 2021}"),
    c("TY  - JOUR", "TI  - Sleep and memory in older adults", "AU  - Smith, J.", "PY  - 2019",
      "JO  - Annals of Medicine"))
  expect_identical(r$venue, c("Annals of Medicine", "jcp", "The Annals of Care", "Nature Medicine",
                              "Annals of Medicine"))
  expect_identical(r$duplicate_of, c(NA, NA, NA, NA, 1L))
})

test_that("a file that defines a BibTeX macro twice uses the definition above each entry", {
  r <- bib_and_ris(c("@string{j = {First Journal}}", "@article{a, title = {One}, journal = j}",
                     "@string{j = {Second Journal}}", "@article{b, title = {Two}, journal = j}"))
  expect_identical(r$venue, c("First Journal", "Second Journal"))
})

test_that("an @word{...} inside a BibTeX field is text, not a record", {
  r <- bib_and_ris(c(
    "@article{a, title = {Tweets about sleep}, author = {Smith, J.}, year = 2019,",
    "  abstract = {Tweets were found by @mention{user} tags, simulated in @RISK {Palisade}.",
    "  @string{b = {c}}}}",
    "@article{b, title = {Another}, year = 2020} @article{c, title = {A third}, year = 2021}"))
  expect_identical(r$title, c("Tweets about sleep", "Another", "A third"))
  # An entry whose closing brace is lost encloses the ones after it when a
  # brace too many follows. They are still entries.
  expect_length(suppressWarnings(harnessr:::bib_entries(c(
    "@article{a, title = {One},", "@article{b, title = {Two}}",
    "@article{", "  c, title = {Three}}", "}"))), 3L)
})

test_that("LaTeX formatting commands are taken out of BibTeX fields", {
  r <- bib_and_ris(c(
    "@article{a, title = {Effects of \\emph{in vivo} dosing on cells: a trial},",
    "  author = {Smith, J.}, year = 2019}"),
    c("TY  - JOUR", "TI  - Effects of in vivo dosing on cells: a trial", "AU  - Smith, J.",
      "PY  - 2019"))
  expect_identical(r$title[1], "Effects of in vivo dosing on cells: a trial")
  expect_identical(r$duplicate_of, c(NA, 1L))
  r <- bib_and_ris(c(
    "@article{a, title = {{\\em In vivo} CO\\textsubscript{2} and \\textbf{\\textit{E. coli}}}}",
    "@article{b, title = {Na\\textsuperscript{+} in {\\bf Stra\\ss e} \\item \\emphasis}}",
    "@article{c, title = {Paths}, url = {http://x.org/\\it/a}}"))
  expect_identical(r$title[1:2], c("In vivo CO2 and E. coli", "Na+ in Stra\u00dfe \\item \\emphasis"))
  expect_identical(r$url[3], "http://x.org/\\it/a")
})

test_that("\"and others\" in a BibTeX author list is et al., not a person", {
  r <- bib_and_ris(c(
    "@article{a, title = {One}, author = {Smith, J. and others}, year = 2019}",
    "@article{b, title = {Two}, author = {Smith, J. and Jones, K. and Others}, year = 2019}",
    "@article{c, title = {Three}, author = {Smith, J. and {Others}}, year = 2019}",
    "@article{d, title = {Four}, author = {others}, year = 2019}"))
  expect_identical(r$authors, c("Smith, J.; et al.", "Smith, J.; Jones, K.; et al.",
                                "Smith, J.; Others", "others"))
  expect_identical(harnessr:::bib_key(r[1, ], list(authors = "authors", year = "year")),
                   "Smith et al., 2019")
})
