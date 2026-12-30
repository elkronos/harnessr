# The start of a quoted number, the first number of a range, and citation
# brackets the grammar does not read (R/doc-verify-quote.R).

test_that("a quotation does not start on the rest of a number", {
  cut <- list(
    c("5% of patients", "Only 0\u00b75% of patients died."),
    c("5 days", "The mean stay was 3\u00b75 days."),
    c("500 francs", "It cost 3'500 francs."),
    c("500 francs", "It cost 3\u2019500 francs."),
    c("6 cells", "about 10^6 cells"),
    c("6 cells", "about 10 ^ 6 cells"),
    c("6 cells", "about 10**6 cells"),
    c("6 cells", "about 10^(6 cells"),
    c("5 mg", "a dose of 0\u22195 mg"),
    c("5 mg", "a dose of 0\u066b5 mg"),
    c("5 mg", "a dose of 2/5 mg"),
    c("5 mg", "a dose of 2 x 5 mg"),
    c("5 mg", "a dose of 2 \u00d7 5 mg"),
    c("5 mg", "a dose of 0.5 mg"),
    c("5 mg", "a dose of 0,5 mg"))
  for (p in cut) expect_false(span_match(p[1], p[2])$verified, label = paste(p, collapse = " <- "))
  # The same marks before a number that starts there.
  whole <- list(
    c("5 mg", "a dose of 5 mg"),
    c("5 mg", "the box 5 mg"),
    c("5 mg", "said '5 mg' twice"),
    c("5 mg", "ratio a/5 mg"),
    c("90s were", "the '90s were"),
    c("12 patients", "group x 12 patients"),
    c("12 patients", "Table 2: 12 patients"),
    c("0\u00b75% of patients", "Only 0\u00b75% of patients died."),
    c("3'500 francs", "It cost 3'500 francs."),
    c("10^6 cells", "about 10^6 cells"))
  for (p in whole) expect_true(span_match(p[1], p[2])$verified, label = paste(p, collapse = " <- "))
  # The Arabic decimal mark ends no number either.
  expect_false(span_match("dose of 0", "a dose of 0\u066b5 mg")$verified)
})

test_that("the cut number is not certified as the value", {
  f <- gr_field("x", "number", "d")
  expect_false(quote_backs_value(5, "5% of patients", "Only 0\u00b75% of patients died.", f))
  expect_false(quote_backs_value(5, "5 days", "The mean stay was 3\u00b75 days.", f))
  expect_false(quote_backs_value(500, "500 francs", "It cost 3'500 francs.", f))
  expect_true(quote_backs_value(0.5, "0\u00b75% of patients", "Only 0\u00b75% of patients died.", f))
})

test_that("the first number of a range or a ratio is not certified", {
  f <- gr_field("x", "number", "d")
  no <- list(
    list(12, "The dose was 12", "The dose was 12-15 mg daily."),
    list(12, "The dose was 12", "The dose was 12\u201315 mg daily."),
    list(18, "aged 18", "Participants were aged 18-65 years."),
    list(18, "aged 18", "Participants were aged 18-\n65 years."),
    list(3, "stay was 3", "The mean stay was 3-4 days."),
    list(10, "a ratio of 10", "a ratio of 10:1 was used"),
    list(1, "1 was used", "a ratio of 10:1 was used"))
  for (p in no) expect_false(quote_backs_value(p[[1]], p[[2]], p[[3]], f), label = p[[2]])
  yes <- list(
    list(12, "The dose was 12-15 mg", "The dose was 12-15 mg daily."),
    list(18, "aged 18-65 years", "Participants were aged 18-65 years."),
    list(10, "a 10", "a 10-year follow-up"),
    list(42, "cohort of 42", "the cohort of 42\u2014all adults"),
    list(42, "cohort of 42", "the cohort of 42--all adults"),
    list(42, "cohort of 42", "the cohort of 42: all adults"),
    list(42, "were 42", "There were 42 - 12 of them women"))
  for (p in yes) expect_true(quote_backs_value(p[[1]], p[[2]], p[[3]], f), label = p[[2]])
  # The words are the document's: as a quotation it still verifies, and a
  # string field may quote them.
  expect_true(span_match("The dose was 12", "The dose was 12-15 mg daily.")$verified)
  s <- normalise_for_match("The dose was 12")
  expect_true(found_whole(s, "The dose was 12-15 mg daily."))
  expect_false(found_whole(s, "The dose was 12-15 mg daily.", scale = TRUE))
})

test_that("a bracket that names an id anywhere is reported, not passed as clean", {
  tr <- hr_trace()
  odd <- c("[see chunk 99]", "[e.g. chunk 99]", "[source: chunk 99]", "[chunk: 99]", "[chunk-99]",
           "[Chunk99]", "[chunk_99]", "[**chunk 99**]", "[see chunk no. 99]", "[chunk #99]",
           "\u3010chunk 99\u3011", "\uff3bchunk 99\uff3d", "[chunk nine]")
  for (b in odd) {
    txt <- paste0("Revenue rose 12% ", b, ".")
    expect_identical(unparsed_citations(txt, "chunk"), b, label = b)
    a <- new_answer(txt, "r", "q", chunks_used = 1L, trace = tr)
    expect_true(a$partial, label = b)
    expect_identical(a$notes$cited_unparsed, b, label = b)
  }
  expect_identical(unparsed_citations("as [see studies 2 and 99] and [study 1] show", "study"),
                   "[see studies 2 and 99]")
  # What the grammar reads is still read, and a bracket that cites nothing
  # is still nothing.
  clean <- paste("Up [chunk 1] and [chunks 1 and 2] and [chunk 1 p.2, \u00a7 Methods];",
                 "[a chunk of 12 pages] [12] [note 3] [the chunks, 3 of them] [substudy 2] (chunk 9)")
  expect_length(unparsed_citations(clean, "chunk"), 0L)
  expect_length(unparsed_citations("[substudy 2] and [a study of 40 patients]", "study"), 0L)
  a <- new_answer("Revenue rose [chunk 1].", "r", "q", chunks_used = 1L, trace = tr)
  expect_false(a$partial)
  expect_null(a$notes$cited_unparsed)
})

test_that("a quotation does not start just after the number's sign", {
  verified <- function(source, quote) isTRUE(harnessr:::span_match(quote, source)$verified)
  q <- "0.41 points in the treated group."
  for (sign in c("\u2212 ", "\u2212\u00a0", "\u2212\u2009", "- ", "\u2013 ", "minus ", "Minus ",
                 "negative ", "\u2212 $", "\u2212$", "-$", "- $")) {
    src <- paste0("The mean difference was ", sign, q)
    expect_false(verified(src, q), info = src)
    expect_true(verified(src, src), info = src)
  }
  for (src in c("The change \u2212 0.41 points.", "The change (- 0.41 points).",
                "The effect (95% CI \u2013 0.41 points).", "It gave d = - 0.41 points.",
                "The effect | \u2212 0.41 points | 12")) {
    expect_false(verified(src, "0.41 points"), info = src)
  }
  expect_false(verified("It saved -$0.41 a day.", "$0.41 a day."))
  # A dash that is no sign, and a minus that subtracts.
  ok <- list(c("Patients enrolled \u2013 45 people in all.", "45 people in all."),
             c("Low back pain - 45 patients.", "45 patients"),
             c("It rose from 5 minus 3 points.", "3 points"),
             c("Aged 12 \u2212 15 years.", "15 years"),
             c("A mean of 3, plus or minus 0.41 points.", "0.41 points"),
             c("Of those testing negative 45 patients left.", "45 patients left"),
             c("Each paid $20-$30 a day.", "$30 a day"),
             # The quotation has the sign, or a list's dash.
             c("The change was - 0.41 points.", "- 0.41 points"),
             c("The change was \u2212 0.41 points.", "\u2212 0.41 points"),
             c("\u2022 45 patients enrolled.", "- 45 patients enrolled."))
  for (x in ok) expect_true(verified(x[1], x[2]), info = x[1])
})

test_that("a value is not certified by a quotation cut after its sign", {
  num <- gr_field("The difference", type = "number")
  backs <- function(v, q) harnessr:::quote_backs_value(v, q, "It was \u2212 0.41 points lower.", num)
  expect_false(backs(0.41, "0.41 points"))
  expect_false(backs(0.41, "\u2212 0.41 points"))
  expect_true(backs(-0.41, "\u2212 0.41 points"))
  f <- tempfile(fileext = ".txt")
  writeLines("The mean difference was minus 0.41 points in the treated group.", f)
  cl <- hr_mock_client(function(m, p) '{"d": 0.41, "d__quote": "0.41 points in the treated group."}')
  x <- quiet(gr_extract(f, gr_fields(d = num), client = cl, require_sign = TRUE))
  expect_false(x$evidence$verified[1])
  expect_equal(x$table$n_unverified, 1)
})

test_that("the micro sign and the Greek letter mu are the same unit in a quotation", {
  micro <- "The dose was 5 \u00b5g daily in the treated arm."
  mu <- "The dose was 5 \u03bcg daily in the treated arm."
  for (x in list(c(micro, mu), c(mu, micro))) {
    got <- harnessr:::verify_spans(x[1], x[2])
    expect_true(got$verified)
    expect_equal(got$match, 1)
    expect_identical(got$quote_edits, 0L)
    expect_identical(got$quote_status, harnessr:::verify_spans(mu, mu)$quote_status)
  }
  # Another unit is still another dose.
  expect_false(harnessr:::verify_spans(sub("\u00b5g", "mg", micro), mu)$verified)
})

test_that("words with an initial or a species name in them may be left out of a quotation", {
  ok <- function(q, s) harnessr:::verify_spans(q, s)$verified
  expect_true(ok("Treatment of adults ... reduced mortality.",
                 "Treatment of adults with S. aureus reduced mortality."))
  expect_true(ok("Treatment ... reduced mortality.", "Treatment of E. coli infection reduced mortality."))
  expect_true(ok("Treatment ... reduced mortality.",
                 "Treatment in the trial of Dr. J. Smith reduced mortality."))
  expect_true(ok("Treatment ... reduced mortality.",
                 "Treatment in the trial of Prof. J. R. Smith reduced mortality."))
  expect_true(ok("Treatment ... reduced mortality.", "Treatment for 5 min. on average reduced mortality."))
  # The words left out are still read, and a label's stop still ends a sentence.
  expect_false(ok("Treatment ... reduced mortality.", "Treatment of E. coli infection never reduced mortality."))
  expect_false(ok("Revenue ... rose by a third.", "Revenue fell in group A. Costs rose by a third."))
  expect_false(ok("Treatment ... rose by a third.", "Treatment lowered protein C. Mortality rose by a third."))
  expect_false(ok("Revenue ... rose by a third.", "Revenue fell in the U.S. Costs rose by a third."))
})

test_that("no elision crosses the end of a sentence that closes with an arm or a drug called by one letter", {
  ok <- function(q, s) harnessr:::verify_spans(q, s)$verified
  expect_false(ok("Response ... rose by a third.",
                  "Response to A exceeded that of B. Mortality rose by a third."))
  expect_false(ok("Revenue ... rose by a third.", "Revenue fell at the plant run by A. Costs rose by a third."))
  expect_false(ok("The score ... improved survival.",
                  "The score of A was below that of B. Early surgery improved survival."))
  expect_false(ok("Weight ... fell in adults.", "Weight rose with Aspirin and B. Pain fell in adults."))
  expect_false(ok("Pain ... fell in adults.", "Pain rose after a deficiency of D. Weight fell in adults."))
  expect_false(ok("Response ... rose by a third.",
                  "Response to A exceeded that of B. K. Jones said that it rose by a third."))
  # Nor where the next sentence opens with an aside or a term in mixed case.
  expect_false(ok("Response ... rose by a third.",
                  "Response to A exceeded that of B. (data not shown) Mortality rose by a third."))
  expect_false(ok("Response ... rose by a third.", "Response to A exceeded that of B. mRNA rose by a third."))
  # The same through an extraction: the value is not kept as verified.
  js <- paste0('{"change": "rose", "change__quote": "Response ... rose by a third."}')
  got <- suppressMessages(suppressWarnings(gr_extract(
    list("Response to A exceeded that of B. Mortality rose by a third."),
    gr_fields(change = gr_field("How response changed", type = "string")),
    client = hr_mock_client(function(m, p) js), require_quote = TRUE)))$table
  expect_true(is.na(got$change))
  expect_identical(got$n_unverified, 1L)
})

test_that("an initial or a species name with a no-break or thin space, or after the word strain, may be left out", {
  ok <- function(q, s) harnessr:::verify_spans(q, s)$verified
  for (sp in c(" ", "\u00a0", "\u2007", "\u2009", "\u202f")) {
    src <- function(...) paste(..., sep = sp)
    at <- sprintf("U+%04X", utf8ToInt(sp))
    for (s in c(paste("Treatment of", src("E.", "coli"), "infection reduced mortality."),
                paste("Treatment of", src("strain", "E.", "coli"), "O157 reduced mortality."),
                paste("Treatment in the trial of", src("Dr.", "J.", "R.", "Smith"), "reduced mortality."))) {
      expect_true(ok("Treatment ... reduced mortality.", s), info = paste(at, s))
    }
    # A label, an arm or a drug still ends its sentence.
    for (s in c(paste("Response to", src("vitamin", "C.", "Mortality"), "rose by a third."),
                paste("Response fell in", src("group", "A.", "mRNA"), "rose by a third."),
                paste("Response fell in", src("group", "A.", "however"), "mortality rose by a third."),
                paste("Response to A exceeded that of", src("B.", "Mortality"), "rose by a third."),
                paste("Response to A exceeded that of", src("B.", "pH"), "rose by a third."))) {
      expect_false(ok("Response ... rose by a third.", s), info = paste(at, s))
    }
    expect_false(ok("Treatment ... reduced mortality.",
                    paste("Treatment of", src("E.", "coli"), "infection never reduced mortality.")), info = at)
    # A dash before a count of people is no sign, whatever the space after it.
    expect_true(ok("58 participants completed.",
                   paste("The control group \u2212", src("58", "participants"), "completed.")), info = at)
  }
  js <- paste0('{"change": "fell", "change__quote": "Treatment ... reduced mortality."}')
  got <- suppressMessages(suppressWarnings(gr_extract(
    list("Treatment of E.\u00a0coli infection reduced mortality."),
    gr_fields(change = gr_field("How mortality changed", type = "string")),
    client = hr_mock_client(function(m, p) js), require_quote = TRUE)))$table
  expect_identical(got$change, "fell")
  expect_identical(got$n_unverified, 0L)
})

test_that("a label written with a no-break space ends its sentence in a write-up", {
  for (sp in c("\u00a0", "\u202f")) {
    got <- harnessr:::split_sentences(paste0("They took vitamin", sp, "C. Mortality fell."))
    expect_length(got, 2L)
    expect_identical(got[2L], "Mortality fell.")
  }
})
