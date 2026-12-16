# test-fix-verify.R: quotation checks. A quotation that stops in the middle
# of a number (boundaries_ok(), number_goes_on(), found_whole()), an elision that leaves out
# a turn of the sentence (elision_gap_ok(), gap_contrasted()), and the share
# of cited evidence a reading experiment's runner reports
# (reading_evidence_check(), gr_experiment_runner()).

fv_verified <- function(quote, source) isTRUE(span_match(quote, source)$verified)
fv_backs <- function(value, quote, source, type = "number") {
  quote_backs_value(value, quote, source, list(type = type))
}

test_that("a quotation that stops in the middle of a number does not verify", {
  cut <- list(
    list(3, "mean stay was 3", "The mean stay was 3\u00b75 days."),
    list(3, "total was 3", "The total was 3'500 days."),
    list(3, "total was 3", "The total was 3\u2019500 days."),
    list(10, "titre was 10", "The titre was 10^6 copies."),
    list(10, "titre was 10", "The titre was 10^-6 copies."),
    list(10, "titre was 10", "The titre was 10**6 copies."),
    list(5, "dose was 5", "The dose was 5\u00d710 mg."),
    list(5, "dose was 5", "The dose was 5 \u00d7 10 mg."),
    list(5, "dose was 5", "The dose was 5 x 10 mg."),
    list(5, "dose was 5", "The dose was 5*10 mg."),
    list(5, "risk was 5", "The risk was 5/100."),
    list(5, "risk was 5", "The risk was 5 / 100."),
    # Near forms of the same: a spaced or bracketed exponent, the other
    # multiplication dots, the division sign.
    list(10, "titre was 10", "The titre was 10 ^ 6 copies."),
    list(10, "titre was 10", "The titre was 10^(6) copies."),
    list(10, "titre was 10", "The titre was 10^{-6} copies."),
    list(10, "titre was 10", "The titre was 10 ** 6 copies."),
    list(10, "titre was 10", "The titre was 10^6"),
    list(10, "titre was 10", "The titre was 10 ^ {-6"),
    list(5, "dose was 5", "The dose was 5\u22c510 mg."),
    list(5, "dose was 5", "The dose was 5\u221910 mg."),
    list(5, "dose was 5", "The dose was 5 \u22c5 10 mg."),
    list(5, "risk was 5", "The risk was 5\u00f710."),
    list(5, "risk was 5", "The risk was 5 \u00f7 10."))
  for (x in cut) {
    expect_false(fv_backs(x[[1]], x[[2]], x[[3]]), info = x[[3]])
    expect_false(fv_verified(x[[2]], x[[3]]), info = x[[3]])
  }
  # Past the end of the source nothing is read, and nothing is an error.
  for (s in c("5", "5 ", "5 ^", "5^(", "5 ^ {", "5 *", "5 **", "5 ** (")) {
    src <- match_source(paste("The dose was", s))
    expect_true(found_whole("the dose was 5", src), info = s)
  }
})

test_that("a number a scale word follows does not back a cut-off value", {
  # pieces_back_value() (R/doc-extract-read.R) asks for the scale check for a
  # numeric field.
  expect_false(fv_backs(5, "cost was 5", "The cost was 5 million dollars."))
  expect_true(fv_backs(5e6, "cost was 5 million", "The cost was 5 million dollars."))
  expect_true(fv_backs(5, "enrolled 5", "We enrolled 5 men."))
  expect_true(fv_backs("5", "cost was 5", "The cost was 5 million dollars.", "string"))
  for (s in c("The cost was 5 thousand dollars.", "The cost was 5 hundred dollars.",
              "The cost was 5\u00a0million dollars.", "Die cost was 5 Mio. Euro.",
              "The cost was 5 bn dollars.")) {
    expect_false(fv_backs(5, "cost was 5", s), info = s)
    expect_false(fv_backs(5L, "cost was 5", s, "integer"), info = s)
  }
  # A word that only starts like a scale word, and a unit, end the number.
  for (s in c("The cost was 5 mm.", "The cost was 5 billionaires.", "The cost was 5.")) {
    expect_true(fv_backs(5, "cost was 5", s), info = s)
  }
  # The same words where the number is whole elsewhere in the document.
  expect_true(fv_backs(5, "cost was 5",
                       "The cost was 5 million dollars. Later the cost was 5 dollars."))
  # Fails closed: a piece that ends on a cut-off figure refuses the quotation
  # even where the value is another, whole number of it; whole, it backs it.
  src <- "Income was 6.9 million dollars against 4.1 million the year before."
  expect_false(fv_backs(6.9e6, "Income was 6.9 million dollars against 4.1", src))
  expect_true(fv_backs(6.9e6, "Income was 6.9 million dollars against 4.1 million", src))
  # An elided quotation: each piece is checked.
  expect_false(fv_backs(5, "The cost ... was 5", "The cost of it was 5 million dollars."))
  # A field with no type is not a number and is not an error here.
  expect_true(isTRUE(quote_backs_value("5", "the cost was 5", "The cost was 5 million.",
                                       list(type = "string"))))
})

test_that("a caller that certifies a number can refuse one a scale word follows", {
  cut <- list(
    list(5, "cost was 5", "The cost was 5 million dollars."),
    list(5, "cost was 5", "The cost was 5 Million dollars."),
    list(5, "cost was 5", "The cost was 5 bn dollars."),
    list(5, "cost was 5", "The cost was 5 thousands of dollars."),
    list(5, "le co\u00fbt \u00e9tait de 5", "Le co\u00fbt \u00e9tait de 5 millions d'euros."),
    list(5, "kosten waren 5", "Die Kosten waren 5 Mio. Euro."),
    list(3, "\u4eba\u53e3\u306f 3", "\u4eba\u53e3\u306f 3\u4e07 \u4eba\u3067\u3059\u3002"))
  for (x in cut) {
    src <- match_source(x[[3]])
    q <- normalise_for_match(x[[2]])
    expect_false(found_whole(q, src, scale = TRUE), info = x[[3]])
    # Off by default: the words are the document's, and a quotation of them.
    expect_true(found_whole(q, src), info = x[[3]])
    expect_true(fv_verified(x[[2]], x[[3]]), info = x[[3]])
  }
  for (x in list(c("cost was 5 million", "The cost was 5 million dollars."),
                 c("enrolled 5", "We enrolled 5 men and 7 women."),
                 c("enrolled 5", "We enrolled 5 cohorts in 3 months."),
                 c("enrolled 5", "We enrolled 5 billionaires."))) {
    expect_true(found_whole(normalise_for_match(x[1]), match_source(x[2]), scale = TRUE),
                info = x[2])
  }
})

test_that("a quotation that ends where its number ends still verifies", {
  whole <- list(
    list(3, "mean stay was 3", "The mean stay was 3 days."),
    list(3, "mean stay was 3", "The mean stay was 3, and the median 2."),
    list(3, "mean stay was 3", "The mean stay was 3 (IQR 2 to 5)."),
    list(3.5, "mean stay was 3\u00b75", "The mean stay was 3\u00b75 days."),
    list(3500, "total was 3'500", "The total was 3'500 days."),
    list(1e6, "titre was 10^6", "The titre was 10^6 copies."),
    list(10, "dose was 5\u00d710", "The dose was 5\u00d710 mg."),
    list(5e6, "cost was 5 million", "The cost was 5 million dollars."),
    list(5, "enrolled 5", "We enrolled 5 men and 7 women."),
    list(5, "enrolled 5", "We enrolled 5 cohorts."),
    list(5, "enrolled 5", "We enrolled 5 x-ray technicians."),
    list(120, "enrolled 120", "We enrolled 120 patients in 12 centres."))
  for (x in whole) {
    expect_true(fv_verified(x[[2]], x[[3]]), info = x[[3]])
    expect_true(fv_backs(x[[1]], x[[2]], x[[3]]), info = x[[3]])
  }
  # An ASCII space and three digits stays ambiguous, as it is before a number:
  # a table row "120 118" is two numbers.
  expect_true(fv_verified("arm 1", "In arm 1 200 patients were treated."))
})

test_that("an elision may not leave out a turn of the sentence", {
  for (w in c("but", "whereas", "while", "although", "except that", "unlike before,",
              "rather than fall", "and only later", ", yet", "despite the fact that",
              "and, in contrast,", "and on the other hand", "and on the other\nhand", "albeit",
              "as opposed to when", "contrary to how", "and nevertheless", "and nonetheless",
              "and conversely", "and otherwise")) {
    src <- sprintf("Mortality fell in the placebo arm %s it rose in the treatment arm.", w)
    expect_false(fv_verified("Mortality fell ... in the treatment arm", src), info = w)
  }
  src <- "The drug was compared with surgery, and only surgery reduced mortality."
  expect_false(fv_verified("The drug ... reduced mortality", src))
  expect_false(fv_backs(TRUE, "The drug ... reduced mortality", src, "boolean"))
  expect_false(fv_verified("Mortality was 12% ... in the treatment arm",
                           "Mortality was 12% in the placebo arm versus 8% in the treatment arm."))
  # Two passages on their own lines that follow each other in one sentence
  # are an elision without its marker.
  expect_false(fv_backs(TRUE, "- Mortality fell\n- in the treatment arm",
                        "Mortality fell in the placebo arm but it rose in the treatment arm.",
                        "boolean"))
  expect_false(fv_verified(
    "La mortalit\u00e9 a baiss\u00e9 ... dans le groupe trait\u00e9",
    paste("La mortalit\u00e9 a baiss\u00e9 dans le groupe placebo mais a augment\u00e9",
          "dans le groupe trait\u00e9.")))
  expect_true(gap_contrasted(" in the placebo arm but it rose "))
  expect_false(gap_contrasted(" by a third after one year "))
  # A word that only contains one is not one.
  expect_false(gap_contrasted(" in the butter and meanwhile the solvent "))
  expect_false(gap_contrasted(" in the contrasting and yeti and mother handle "))
  expect_true(gap_contrasted(" and on the other  hand "))
  # The cost, pinned so that it is a decision: the gap is read in lower case
  # and every language's words are tried, so the unit "mA" is the Italian
  # "ma" and an honest elision over it is refused (.gr_gap_contrasts).
  expect_false(fv_verified("A current ... was applied", "A current of 5 mA was applied."))
  expect_true(fv_verified("A current ... was applied", "A current of 5 amperes was applied."))
})

test_that("an elision that leaves out no turn of the sentence still verifies", {
  expect_true(fv_verified("Mortality fell ... in the treatment arm",
                          "Mortality fell by a third after one year in the treatment arm."))
  expect_true(fv_verified("Revenue rose ... to 45.2 million dollars",
                          "Revenue rose, after two flat years, to 45.2 million dollars."))
  # Across a sentence end the rule is as it was: the next passage starts a
  # sentence, whatever the one before it holds.
  expect_true(fv_verified("Mortality fell in one arm ... Costs rose 30%.",
                          "Mortality fell in one arm but not the other. Costs rose 30%."))
  expect_false(fv_verified("the drug did ... reduce mortality",
                           "The drug did not reduce mortality."))
})

fv_answer <- function(reader, evidence) {
  structure(list(answer = "12,400 units", reader = reader, partial = FALSE, evidence = evidence,
                 notes = list()), class = "gr_answer")
}

test_that("the runner's evidence share leaves out rows that are not quotations", {
  doc <- tempfile(fileext = ".txt")
  on.exit(unlink(doc))
  writeLines(c("Sheffield produced 12,400 units in 2024.", "",
               "Revenue was 45.2 million dollars."), doc)
  quotes <- c("Sheffield produced 12,400 units in 2024.", "Revenue was 45.2 million dollars.")
  answers <- c("The plant made 12,400 units.", "It does not say.")

  # A reader whose evidence is each chunk's answer: nothing to check, as
  # gr_verify_evidence() reports for the same answer.
  mr <- fv_answer("map_reduce", data.frame(chunk_id = 1:2, text = answers,
                                           stringsAsFactors = FALSE))
  got <- suppressMessages(reading_evidence_check(mr, doc))
  expect_identical(got$n, 2L)
  expect_identical(got$checked, 0L)
  expect_true(is.na(got$share))
  expect_true(all(is.na(gr_verify_evidence(mr)$verified)))

  # The kind a row carries wins over the reader's.
  mixed <- fv_answer("ensemble", data.frame(chunk_id = 1:3, text = c(quotes[1], answers),
                                            kind = c("verbatim", "answer", "answer"),
                                            stringsAsFactors = FALSE))
  got <- suppressMessages(reading_evidence_check(mixed, doc))
  expect_identical(got$n, 3L)
  expect_identical(got$checked, 1L)
  expect_equal(got$share, 1)

  # Quotations are checked as before.
  st <- fv_answer("stuff", data.frame(chunk_id = 1:2,
                                      text = c(quotes[1], "Sheffield made 99 robots."),
                                      stringsAsFactors = FALSE))
  got <- suppressMessages(reading_evidence_check(st, doc))
  expect_identical(got$n, 2L)
  expect_identical(got$checked, 2L)
  expect_equal(got$share, 0.5)
})

test_that("the runner's evidence check reads the text a quotation was taken from", {
  doc <- tempfile(fileext = ".txt")
  on.exit(unlink(doc))
  writeLines("Sheffield produced 12,400 units in 2024.", doc)
  # The arm read text the default ingest does not give (another cleaner, say):
  # a row that carries its source is checked against that.
  ev <- data.frame(chunk_id = 1:2, text = c("Leeds produced 300 units", "Leeds produced 999 units"),
                   kind = "extracted",
                   source_text = "Leeds produced 300 units in 2023.", stringsAsFactors = FALSE)
  got <- suppressMessages(reading_evidence_check(fv_answer("skim", ev), doc))
  expect_identical(got$checked, 2L)
  expect_equal(got$share, 0.5)
  # A quotation the reader refused for an extracted value (it is there, but
  # does not state the value) stays refused, as gr_verify_evidence() has it.
  ex <- data.frame(chunk_id = 1:2, text = "Sheffield produced 12,400 units", kind = "extracted",
                   field = c("units", "robots"), verified = c(TRUE, FALSE),
                   source_text = "Sheffield produced 12,400 units in 2024.",
                   stringsAsFactors = FALSE)
  got <- suppressMessages(reading_evidence_check(fv_answer("extract", ex), doc))
  expect_identical(got$checked, 2L)
  expect_equal(got$share, 0.5)
  expect_identical(gr_verify_evidence(fv_answer("extract", ex))$verified, c(TRUE, FALSE))
  # Only for an extracted value: a stored FALSE on another row is rechecked.
  ex$field <- NULL
  expect_equal(suppressMessages(reading_evidence_check(fv_answer("extract", ex), doc))$share, 1)
  # A row with no source of its own falls back to the document.
  ev$source_text <- c(NA, NA)
  ev$text[1] <- "Sheffield produced 12,400 units"
  got <- suppressMessages(reading_evidence_check(fv_answer("skim", ev), doc))
  expect_equal(got$share, 0.5)
  # The arm's own ingest specification, when the runner is given one.
  got <- suppressMessages(reading_evidence_check(fv_answer("skim", ev), doc,
                                                 ingest = gr_ingest_spec()))
  expect_equal(got$share, 0.5)
})

test_that("gr_experiment_runner() records how many spans it checked", {
  root <- tempfile("docs-")
  dir <- tempfile("exp-")
  dir.create(root)
  dir.create(dir)
  on.exit(unlink(c(root, dir), recursive = TRUE))
  writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
  set <- gr_reading_set(list(list(
    id = "units", document = "report.txt", question = "How many units?", answers = "12,400",
    quote = "Sheffield produced 12,400 units in 2024.")), name = "s", root = root)
  task <- gr_reading_tasks(set, root)$units
  runner <- gr_experiment_runner(hr_mock_client(function(m, p) "unused"))
  arm <- function(reader, text) hr_arm(reader, function(item, ctx) {
    fv_answer(reader, data.frame(chunk_id = 1L, text = text, stringsAsFactors = FALSE))
  })
  a <- suppressMessages(runner(arm("map_reduce", "The plant made 12,400 units."), task, 1L, dir))
  expect_true(a$correct)
  expect_identical(a$evidence_spans, 1L)
  expect_identical(a$evidence_checked, 0L)
  expect_true(is.na(a$evidence_verified))
  expect_identical(jsonlite::fromJSON(file.path(dir, "answer.json"))$evidence_checked, 0L)
  b <- suppressMessages(runner(arm("stuff", "Sheffield produced 12,400 units in 2024."), task, 1L,
                               dir))
  expect_identical(b$evidence_checked, 1L)
  expect_equal(b$evidence_verified, 1)
})
