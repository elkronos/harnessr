# Which file a record is given when exports name files in several ways, and a
# file of notes that starts like BibTeX.

fix5_people <- list(
  A = list("Adams, A.", "Alpha study of spaced practice in adults", 2018),
  B = list("Baker, B.", "Beta trial of sleep and memory in children", 2020),
  C = list("Clark, C.", "Gamma review of attention in older adults", 2019))

fix5_zot <- function(...) paste(sprintf("Full Text PDF:%s:application/pdf", c(...)), collapse = ";")

fix5_bib <- function(who, field) {
  p <- fix5_people[[who]]
  list(ext = ".bib", text = sprintf("@article{%s,\n author={%s},\n title={%s},\n year={%d},\n file={%s}\n}",
                                    who, p[[1]], p[[2]], p[[3]], field))
}

fix5_ris <- function(who, field = NULL) {
  p <- fix5_people[[who]]
  list(ext = ".ris", text = paste(c("TY  - JOUR", paste0("AU  - ", p[[1]]), paste0("TI  - ", p[[2]]),
                                    paste0("PY  - ", p[[3]]), if (!is.null(field)) paste0("L1  - ", field),
                                    "ER  - "), collapse = "\n"))
}

# The file each record got, as "A=x/a.pdf B=-". "@D@" in a path is the folder.
fix5_match <- function(disk, ...) {
  dir <- normalizePath(withr::local_tempdir(), winslash = "/")
  for (f in file.path(dir, disk)) {
    dir.create(dirname(f), showWarnings = FALSE, recursive = TRUE)
    writeLines("x", f)
  }
  out <- withr::local_tempdir()
  exports <- list(...)
  paths <- vapply(seq_along(exports), function(i) {
    p <- file.path(out, paste0("export", i, exports[[i]]$ext))
    writeLines(gsub("@D@", dir, exports[[i]]$text, fixed = TRUE), p)
    p
  }, character(1))
  r <- suppressMessages(gr_records(paths, files = dir))$records
  who <- names(fix5_people)[match(r$authors, vapply(fix5_people, `[[`, character(1), 1L))]
  expect_identical(r$retrieved[is.na(r$duplicate_of)], !is.na(r$file[is.na(r$duplicate_of)]))
  got <- ifelse(is.na(r$file), "-", substring(r$file, nchar(dir) + 2L))
  paste(paste0(who, "=", got), collapse = " ")
}

test_that("a supplement is not taken for the paper when the paper's file name is shared", {
  zotero <- list(fix5_bib("A", fix5_zot("files/1/main.pdf", "files/1/mmc1.pdf")),
                 fix5_bib("B", fix5_zot("files/2/main.pdf")))
  run <- function(disk, recs) do.call(fix5_match, c(list(disk), recs))
  disk <- c("files/1/main.pdf", "files/1/mmc1.pdf", "files/2/main.pdf")
  expect_identical(run(disk, zotero), "A=files/1/main.pdf B=files/2/main.pdf")
  # One flat folder: nothing says whose main.pdf it is.
  expect_identical(run(c("main.pdf", "mmc1.pdf"), zotero), "A=- B=-")
  # Absolute paths from another computer.
  away <- list(fix5_bib("A", fix5_zot("/Users/z/st/AAA/main.pdf", "/Users/z/st/AAA/mmc1.pdf")),
               fix5_bib("B", fix5_zot("/Users/z/st/BBB/main.pdf")))
  expect_identical(run(c("st/AAA/main.pdf", "st/AAA/mmc1.pdf", "st/BBB/main.pdf"), away), "A=- B=-")
  # A stopped record can still be matched by a later route.
  expect_identical(run(c("main.pdf", "mmc1.pdf", "Adams 2018.pdf"), zotero), "A=Adams 2018.pdf B=-")
  # JabRef's list, whose last path is what the field read as one path ends in.
  jabref <- list(fix5_bib("A", ":files/1/main.pdf:PDF;:files/1/mmc1.pdf:PDF"),
                 fix5_bib("B", ":files/2/main.pdf:PDF"))
  expect_identical(run(disk, jabref), "A=files/1/main.pdf B=files/2/main.pdf")
  expect_identical(run(c("main.pdf", "mmc1.pdf"), jabref), "A=- B=-")
  expect_identical(run(c("x/main.pdf", "x/mmc1.pdf"), jabref[1]), "A=x/main.pdf")
})

test_that("a name is shared whichever way each export wrote it", {
  z <- fix5_zot("files/9/report.pdf")
  expect_identical(fix5_match("adams/report.pdf", fix5_ris("A", "@D@/adams/report.pdf"), fix5_bib("B", z)),
                   "A=adams/report.pdf B=-")
  expect_identical(fix5_match("baker/report.pdf", fix5_ris("A", "files/9/report.pdf"),
                              fix5_bib("B", fix5_zot("@D@/baker/report.pdf"))),
                   "A=- B=baker/report.pdf")
  expect_identical(fix5_match("adams/report.pdf", fix5_ris("A", "files/1/report.pdf"),
                              fix5_ris("C", "files/2/report.pdf"), fix5_bib("B", z)), "A=- C=- B=-")
  expect_identical(fix5_match("report.pdf", fix5_ris("A", "files/1/report.pdf"), fix5_bib("B", z)),
                   "A=- B=-")
  expect_identical(fix5_match("a.pdf", fix5_bib("A", ":x/a.pdf:pdf"), fix5_bib("B", fix5_zot("y/a.pdf"))),
                   "A=- B=-")
})

test_that("a relative path finds its own file among files of one name", {
  disk <- c("f/1/main.pdf", "f/2/main.pdf")
  expect_identical(fix5_match(disk, fix5_ris("A", "f/1/main.pdf"), fix5_ris("B", "f/2/main.pdf")),
                   "A=f/1/main.pdf B=f/2/main.pdf")
  expect_identical(fix5_match(disk, fix5_bib("A", fix5_zot("./f/1/main.pdf")),
                              fix5_bib("B", fix5_zot("../f/2/main.pdf"))),
                   "A=f/1/main.pdf B=f/2/main.pdf")
  # f/1 is not f/11, and one path two works give is nobody's.
  expect_identical(fix5_match("f/11/main.pdf", fix5_bib("A", fix5_zot("f/1/main.pdf")),
                              fix5_bib("B", fix5_zot("f/2/main.pdf"))), "A=- B=-")
  expect_identical(fix5_match("f/1/main.pdf", fix5_bib("A", fix5_zot("f/1/main.pdf")),
                              fix5_bib("B", fix5_zot("f/1/main.pdf"))), "A=- B=-")
})

test_that("a semicolon in a file name does not make a list", {
  field <- "files/Adams; Baker 2020.pdf"
  expect_identical(fix5_match("Baker 2020.pdf", fix5_ris("A", field), fix5_ris("B")),
                   "A=- B=Baker 2020.pdf")
  expect_identical(fix5_match("Lee 2020.pdf", fix5_ris("A", "files/Kim; Lee 2020.pdf")), "A=-")
  expect_identical(fix5_match(field, fix5_ris("A", field), fix5_ris("B")),
                   "A=files/Adams; Baker 2020.pdf B=-")
  # A piece without an extension does not undo a list that Zotero wrote.
  expect_identical(fix5_match("x/a.pdf", fix5_bib("A", paste0(
    fix5_zot("files/1/a.pdf"), ";Snapshot:files/3/b.html:text/html;notes"))), "A=x/a.pdf")
  expect_identical(harnessr:::attached_paths("x/a.pdf;x/b.pdf"), c("x/a.pdf", "x/b.pdf"))
  expect_identical(harnessr:::attached_paths(fix5_zot("x/a.pdf", "x/b.pdf")), c("x/a.pdf", "x/b.pdf"))
})

test_that("the matches that were right are unchanged", {
  expect_identical(fix5_match("x/a.pdf", fix5_ris("A", "@D@/x/a.pdf")), "A=x/a.pdf")
  expect_identical(fix5_match("x/a.pdf", fix5_ris("A", "/old/a.pdf")), "A=x/a.pdf")
  expect_identical(fix5_match("x/a.pdf", fix5_ris("A", "/old/zz.pdf")), "A=-")
  expect_identical(fix5_match("files/1/a.pdf", fix5_bib("A", fix5_zot("files/1/a.pdf"))), "A=files/1/a.pdf")
  expect_identical(fix5_match(c("files/1/p.html", "files/2/a.pdf"),
                              fix5_bib("A", paste0("Snapshot:files/1/p.html:text/html;",
                                                   fix5_zot("files/2/a.pdf")))), "A=files/2/a.pdf")
  expect_identical(fix5_match(c("files/1/a.pdf", "files/1/mmc1.pdf", "files/2/b.pdf", "files/2/mmc1.pdf"),
                              fix5_bib("A", fix5_zot("files/1/a.pdf", "files/1/mmc1.pdf")),
                              fix5_bib("B", fix5_zot("files/2/b.pdf", "files/2/mmc1.pdf"))),
                   "A=files/1/a.pdf B=files/2/b.pdf")
  # The first attachment is nowhere on disk: the next is taken, as documented.
  expect_identical(fix5_match("files/1/mmc1.pdf",
                              fix5_bib("A", fix5_zot("files/1/main.pdf", "files/1/mmc1.pdf"))),
                   "A=files/1/mmc1.pdf")
  expect_identical(fix5_match("m/a.pdf", fix5_bib("A", ":@D@/m/a.pdf:pdf")), "A=m/a.pdf")
  expect_identical(fix5_match("a.pdf", fix5_ris("A", "internal-pdf://123/a.pdf")), "A=a.pdf")
  expect_identical(fix5_match("a.pdf", fix5_ris("A", "C:\\Users\\z\\a.pdf")), "A=a.pdf")
  expect_identical(fix5_match("a.pdf", fix5_bib("A", "F:C\\:\\\\Users\\\\z\\\\a.pdf:application/pdf")),
                   "A=a.pdf")
  expect_identical(fix5_match(c("p/a.pdf", "q/a.pdf"), fix5_bib("A", fix5_zot("files/1/a.pdf"))), "A=-")
  expect_identical(fix5_match("files/1/main.pdf", fix5_ris("A", "files/1/main.pdf"),
                              fix5_bib("A", fix5_zot("files/7/main.pdf"))), "A=files/1/main.pdf A=-")
  expect_identical(fix5_match("b.pdf", fix5_bib("A", "x/a.pdf;x/b.pdf")), "A=b.pdf")
})

test_that("notes that start like an entry in parentheses are reported", {
  read <- function(...) {
    f <- withr::local_tempfile(fileext = ".txt")
    writeLines(c(...), f)
    seen <- character(0)
    recs <- withCallingHandlers(harnessr:::read_export(f), warning = function(w) {
      seen <<- c(seen, class(w)[1])
      invokeRestart("muffleWarning")
    })
    list(n = nrow(recs), seen = seen)
  }
  none <- list(n = 0L, seen = "gr_unknown_export")
  expect_identical(read("@jones (2021, pp. 3-4) argue otherwise."), none)
  expect_identical(read("Notes.", "@jones (2021, p. 3)"), none)
  expect_identical(read("@string(x, y)"), none)
  expect_identical(read("Plain notes only."), none)
  expect_identical(read("@article(k1, title={Harbour towns of old}, year=2019)"),
                   list(n = 1L, seen = character(0)))
  # Said once, by the parser.
  expect_identical(read("@article(k1, title={Harbour towns of old}"),
                   list(n = 0L, seen = "gr_bib_unterminated"))
})

test_that("an export or a file named twice is read as one", {
  dir <- withr::local_tempdir()
  ris <- file.path(dir, "one.ris")
  writeLines(fix5_ris("A")$text, ris)
  again <- file.path(dir, ".", "one.ris")
  for (twice in list(c(ris, ris), c(ris, again))) {
    r <- gr_records(twice, dedupe = "none")
    expect_identical(r$counts$n[r$counts$stage == "records identified"], 1L)
    expect_identical(r$exports, ris)
  }
  pdf <- file.path(dir, "adams2018.pdf")
  writeLines("x", pdf)
  for (twice in list(c(pdf, pdf), c(pdf, file.path(dir, ".", "adams2018.pdf")))) {
    r <- gr_records(ris, files = twice)
    expect_identical(r$records$file, pdf)
    expect_length(r$unmatched_files, 0L)
  }
  # Two files of one name in two folders are still two.
  other <- file.path(dir, "other", "adams2018.pdf")
  dir.create(dirname(other))
  writeLines("y", other)
  r <- gr_records(ris, files = c(pdf, other))
  expect_identical(r$records$file, NA_character_)
  expect_length(r$unmatched_files, 2L)
})

test_that("a file a record keeps when files are matched again is not unmatched", {
  dir <- withr::local_tempdir()
  ris <- withr::local_tempfile(fileext = ".ris")
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Spaced practice in adults", "PY  - 2019",
               "ER  - "), ris)
  writeLines("x", file.path(dir, "smith2019.pdf"))
  r <- suppressMessages(gr_records(ris, files = dir))
  expect_identical(basename(r$records$file), "smith2019.pdf")
  # Two files now fit the record, so the new match gives it neither.
  writeLines("x", file.path(dir, "smith2019b.pdf"))
  withr::local_dir(dirname(dir))
  for (folder in c(dir, basename(dir))) {
    again <- suppressMessages(gr_records(r, files = folder))
    expect_identical(basename(again$records$file), "smith2019.pdf")
    expect_identical(basename(again$unmatched_files), "smith2019b.pdf")
  }
})

test_that("a search keeps the names of its limits and other sources", {
  s <- gr_search(databases = c(PubMed = "x"), limits = c(language = "English", "2010-2020"),
                 other = c(register = "ClinicalTrials.gov"))
  expect_identical(s$limits, c("language: English", "2010-2020"))
  expect_identical(s$other, "register: ClinicalTrials.gov")
  expect_output(print(s), "limits : language: English; 2010-2020", fixed = TRUE)
  # Saved and read back, the text is the same.
  p <- gr_protocol("p", question = "Does it work?", include = "Adults", search = s)
  back <- search_from_list(protocol_as_list(p)$search)
  expect_identical(back[c("limits", "other")], s[c("limits", "other")])
  plain <- gr_search(databases = c(PubMed = "x"), limits = c("English", "2010-2020"))
  expect_identical(plain$limits, c("English", "2010-2020"))
  expect_identical(gr_search(c(PubMed = "x"), limits = c(language = NA))$limits, NA_character_)
})

test_that("BibTeX authors are split at 'and' in any case, outside braces", {
  expect_identical(bib_split_names("Smith, J. AND Okafor, A. and Lee, K."),
                   c("Smith, J.", "Okafor, A.", "Lee, K."))
  expect_identical(bib_split_names("{MINISTRY OF HEALTH AND WELFARE} And Lee, K."),
                   c("{MINISTRY OF HEALTH AND WELFARE}", "Lee, K."))
  expect_identical(bib_split_names("Anderson, B. ANDREWS"), "Anderson, B. ANDREWS")
})

test_that("BibTeX ties, page dashes and wrapped lines are read as BibTeX prints them", {
  f <- withr::local_tempfile(fileext = ".bib")
  writeLines(c("@article{k1,", "  author = {van~der~Berg, A. and M{\\\"u}ller,~K.},",
               "  title = {A trial of", "    spaced practice in schools},",
               "  pages = {211--219}, year = {2019},",
               "  abstract = {In ~50 pupils of Class~4, see http://x.org/~berg and 5\\~{}m.},",
               "  url = {http://x.org/a~b--c}", "}"), f)
  r <- suppressMessages(gr_records(f))$records
  expect_identical(r$authors, "van der Berg, A.; M\u00fcller, K.")
  expect_identical(r$title, "A trial of spaced practice in schools")
  expect_identical(r$pages, "211-219")
  expect_identical(r$abstract, "In ~50 pupils of Class 4, see http://x.org/~berg and 5\\~m.")
  expect_identical(r$url, "http://x.org/a~b--c")
})

test_that("a link with percent escapes finds the file it names", {
  disk <- c("My Paper.pdf", "other.pdf")
  link <- "file:///home/z/My%20Paper.pdf"
  expect_identical(fix5_match(disk, fix5_ris("A", link)), "A=My Paper.pdf")
  expect_identical(fix5_match(disk, fix5_bib("A", fix5_zot(link))), "A=My Paper.pdf")
  # A name with "%" in it is that name, in a link and in a plain path.
  expect_identical(fix5_match(c("My%20Paper.pdf", "My Paper.pdf"), fix5_ris("A", link)),
                   "A=My%20Paper.pdf")
  expect_identical(fix5_match(disk, fix5_ris("A", "z/My%20Paper.pdf")), "A=-")
  # An escape that is none stops nothing.
  expect_identical(fix5_match(disk, fix5_ris("A", "file:///z/%00%zz%41.pdf")), "A=-")
})

test_that("a BibTeX tie is a space after any character, and an address keeps its '~'", {
  read <- function(title) {
    f <- withr::local_tempfile(fileext = ".bib")
    writeLines(enc2utf8(c("@article{k1,", paste0("  title = {", title, "},"), "  year = {2019}", "}")),
               f, useBytes = TRUE)
    suppressMessages(gr_records(f))$records$title
  }
  same <- function(title, want) expect_identical(read(title), want, label = title)
  same("Rates of 10\\%~of pupils", "Rates of 10% of pupils")
  same("With $p$~$<$~0.05", "With $p$ $<$ 0.05")
  same("See \"Fig\"~2 and 'Tab'~3", "See \"Fig\" 2 and 'Tab' 3")
  same("Mem.~\\&~Lang. of \u00e9t\u00e9~2", "Mem. & Lang. of \u00e9t\u00e9 2")
  same("Class{~}4 of {Year}~5", "Class 4 of Year 5")
  same("See Table~\n    2 of it", "See Table 2 of it")
  # In an address it is a character, and before one it is a tie.
  same("At http://x.org/a~b and www.x.org/c~d now", "At http://x.org/a~b and www.x.org/c~d now")
  same("At~http://x.org/~a~b, or x.org/~a", "At http://x.org/~a~b, or x.org/~a")
  # Where a word opens it says "about".
  same("~50 pupils (~20 boys), \"~30\" girls", "~50 pupils (~20 boys), \"~30\" girls")
  same("Some 5\\~{}m", "Some 5\\~m")

  f <- withr::local_tempfile(fileext = ".bib")
  writeLines(c("@article{k1,", "  author = {O'~Neil, B. and van~der~Berg, A.},", "  title = {T one},",
               "  journal = {J.~Mem.~\\&~Lang.}, year = {2019}", "}"), f)
  r <- suppressMessages(gr_records(f))$records
  expect_identical(r$authors, "O' Neil, B.; van der Berg, A.")
  expect_identical(r$venue, "J. Mem. & Lang.")
})

test_that("a year field that holds no year leaves the year to the next field that has one", {
  year <- function(ext, lines) {
    f <- withr::local_tempfile(fileext = ext)
    writeLines(lines, f)
    suppressMessages(gr_records(f))$records$year
  }
  bib <- function(...) year(".bib", c("@article{k1,", "  title = {Alpha effects of sleep},", ..., "}"))
  expect_identical(bib("  year = {in press},", "  date = {2020-01-01}"), "2020")
  expect_identical(bib("  year = {forthcoming}"), NA_character_)
  expect_identical(bib("  year = {2019},", "  date = {2020-01-01}"), "2019")
  ris <- function(...) year(".ris", c("TY  - JOUR", "TI  - Alpha effects of sleep", ..., "ER  - "))
  expect_identical(ris("PY  - in press", "DA  - 2020/05/01"), "2020")
  expect_identical(ris("PY  - in press", "DP  - Ovid Technologies"), NA_character_)
  expect_identical(year(".nbib", c("PMID- 1", "TI  - Alpha effects of sleep", "DP  - In Press",
                                   "DEP - 20200501")), "2020")
})

test_that("the query or fragment of a link is not part of its DOI", {
  doi <- harnessr:::normalise_doi
  plain <- "10.1000/ab.1"
  expect_identical(doi(c("https://doi.org/10.1000/ab.1?utm_source=x", "http://dx.doi.org/10.1000/ab.1#s2",
                         "doi.org/10.1000/ab.1?a=b", "https://doi.org/10.1000%2Fab.1?a=b#c",
                         "https://proxy.example.org/login?url=https://doi.org/10.1000/ab.1?a=b",
                         "https://example.org/article?id=10.1000/ab.1&type=printable",
                         "See https://doi.org/10.1000/ab.1?a=b for it")), rep(plain, 7L))
  # In a bare DOI, or escaped in a link, the character belongs to the DOI.
  expect_identical(doi(c("10.1000/ab?1", "doi:10.1000/ab#1", "https://doi.org/10.1000/ab%231",
                         "https://doi.org/10.1000/a&b")),
                   c("10.1000/ab?1", "10.1000/ab#1", "10.1000/ab#1", "10.1000/a&b"))
  f <- withr::local_tempfile(fileext = ".ris")
  writeLines(c("TY  - JOUR", "TI  - Alpha effects of sleep", "PY  - 2019",
               "DO  - https://doi.org/10.1000/ab.1?utm_source=x", "ER  - ",
               "TY  - JOUR", "TI  - Alpha effects of sleep: a trial", "PY  - 2019",
               "DO  - 10.1000/ab.1", "ER  - "), f)
  r <- suppressMessages(gr_records(f))$records
  expect_identical(sum(!is.na(r$duplicate_of)), 1L)
})

test_that("a # that is the check character of an older DOI is kept when the DOI is given as a link", {
  doi <- harnessr:::normalise_doi
  sici <- "10.1002/(SICI)1097-0142(19960915)78:6<1199::AID-CNCR6>3.0.CO;2-#"
  escaped <- "10.1002/(SICI)1097-0142(19960915)78:6%3C1199::AID-CNCR6%3E3.0.CO%3B2-"
  link <- paste0("https://doi.org/", sici)
  expect_identical(doi(c(sici, link, paste0(link, c("?a=b", "#s2", "?a=b#s2", ".")),
                         paste0("https://doi.org/", escaped, c("#", "%23", "#?a=b")),
                         paste0("https://example.org/article?id=", sici, "&type=printable"),
                         paste0("See ", link, " for it"))), rep(tolower(sici), 11L))
  # A "<" written as an entity holds a # that starts no fragment.
  coded <- gsub(">", "&gt;", gsub("<", "&#60;", sici, fixed = TRUE), fixed = TRUE)
  expect_identical(doi(paste0("https://doi.org/", coded, c("", "?a=b"))), rep(tolower(coded), 2L))
  # Any other check character, or none, leaves the # to the link.
  other <- sub("#$", "H", sici)
  none <- sub("-#$", "", sici)
  expect_identical(doi(paste0("https://doi.org/", c(other, none), "#s2")), tolower(c(other, none)))
  expect_identical(doi("https://doi.org/10.1000/ab.1#"), "10.1000/ab.1")
  f <- withr::local_tempfile(fileext = ".ris")
  one <- function(id) c("TY  - JOUR", "TI  - Alpha effects of sleep", "PY  - 1996", paste0("DO  - ", id), "ER  - ")
  writeLines(c(one(link), one(sici), one(paste0(link, "?utm_source=x"))), f)
  r <- suppressMessages(gr_records(f))$records
  expect_identical(r$doi, rep(tolower(sici), 3L))
  expect_identical(sum(!is.na(r$duplicate_of)), 2L)
})
