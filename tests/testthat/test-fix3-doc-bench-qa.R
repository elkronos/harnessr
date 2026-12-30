# Fixes to the answer scorer, gr_scorer_answer(): citation markers, dates,
# decimal zeros and typeset minus signs.

fix3_qa_score <- function(reply, accepted) {
  item <- list(question = "How many?", document = "x")
  gr_scorer_answer()$fn(item, reply, accepted)
}

test_that("a citation marker is not read as the answer", {
  expect_false(fix3_qa_score("The trial ran at 9 sites [chunk 3].", "3")$correct)
  expect_false(fix3_qa_score("Nine sites [chunks 3, 7 and 12].", "12")$correct)
  expect_false(fix3_qa_score("Nine sites [study 3; study 4].", "4")$correct)
  expect_false(fix3_qa_score("Nine sites [chunk 1 p.2, \u00a7 Methods].", "2")$correct)
  expect_false(fix3_qa_score("Nine sites [chunk 1 p.2, \u00a7 Methods].", "methods")$correct)
  # The answer beside a marker still counts, and the outcome keeps the reply.
  got <- fix3_qa_score("The trial ran at 3 sites [chunk 3].", "3")
  expect_true(got$correct)
  expect_match(got$outcome, "[chunk 3]", fixed = TRUE)
  expect_true(fix3_qa_score("It ran at 9 sites [chunk 3].", "9")$correct)
  # Brackets that are not a citation are left alone.
  expect_true(fix3_qa_score("The count [3] was reported.", "3")$correct)
})

test_that("the middle of a date is not read as the answer", {
  expect_false(fix3_qa_score("It happened on 2023-12-05.", "12")$correct)
  expect_true(fix3_qa_score("It happened on 2023-12-05.", "2023-12-05")$correct)
  expect_true(fix3_qa_score("It happened on 2023-12-05.", "2023")$correct)
  # A range is still read.
  expect_true(fix3_qa_score("Between 12-15 patients.", "15")$correct)
  expect_true(fix3_qa_score("Between 12-15 patients.", "12")$correct)
})

test_that("a decimal part of zeros only is the same number", {
  expect_true(fix3_qa_score("The dose was 5.0 mg.", "5")$correct)
  expect_true(fix3_qa_score("The dose was 5,00 mg.", "5")$correct)
  expect_true(fix3_qa_score("The dose was 5.0.", "5")$correct)
  expect_false(fix3_qa_score("The dose was 5.05 mg.", "5")$correct)
  expect_false(fix3_qa_score("The dose was 5.5 mg.", "5")$correct)
  # Three zeros after a point may be a thousands group.
  expect_false(fix3_qa_score("There were 5.000 patients.", "5")$correct)
  expect_false(fix3_qa_score("There were 5,000 patients.", "5")$correct)
})

test_that("a typeset minus sign is read as a minus", {
  for (minus in c("\u2212", "\ufe63", "\uff0d", "\u2013", "-")) {
    reply <- paste0("a change of ", minus, "5 points")
    expect_true(fix3_qa_score(reply, "-5")$correct, info = minus)
    expect_false(fix3_qa_score(reply, "5")$correct, info = minus)
  }
  expect_true(fix3_qa_score("a change of -5 points", "\u22125")$correct)
  # An en dash between two numbers is a range, as a hyphen is.
  expect_true(fix3_qa_score("scores of 3\u20135 points", "5")$correct)
  expect_true(fix3_qa_score("scores of 3\u20135 points", "3-5")$correct)
  expect_true(fix3_qa_score("scores of 3 \u2013 5 points", "5")$correct)
})

test_that("numeric labels match whole signed, decimal and exponential forms", {
  expect_false(fix3_qa_score("Range 3-5", "-5")$correct)
  expect_false(fix3_qa_score("Date 2023-12-05", "-12")$correct)
  expect_false(fix3_qa_score("Dose 25.6mg", ".6")$correct)
  expect_false(fix3_qa_score("Rate 25.6%", ".6%")$correct)
  expect_true(fix3_qa_score("Dose .6mg", ".6")$correct)
  expect_false(fix3_qa_score("Dose 25,6mg", ",6")$correct)
  expect_false(fix3_qa_score("Dose -.6mg", ".6")$correct)
  expect_true(fix3_qa_score("Dose -.6mg", "-.6")$correct)
  for (exponent in c("1e5", "1E+05", "1e-05", "1.e+05", "1.00e+05")) {
    expect_false(fix3_qa_score(exponent, "1")$correct, info = exponent)
    expect_true(fix3_qa_score(exponent, exponent)$correct, info = exponent)
  }
  expect_false(fix3_qa_score("Value 1E+05", "05")$correct)
  expect_false(fix3_qa_score("Value 1E-05", "-05")$correct)
  expect_true(fix3_qa_score("Value 1eV", "1")$correct)
  expect_true(fix3_qa_score("Dose 0.600", "0.6")$correct)
  expect_true(fix3_qa_score("Dose .6", "0.6")$correct)
})

test_that("a power of ten is part of its number", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  for (r in c("5 \u00d7 10^3", "5 x 10^3 cells", "5 \u00d7 10\u00b3", "5*10^3", "5.0 x 10**3",
              "5 \\times 10^{3}", "5 x 10<sup>3</sup>")) {
    expect_false(right("5", r), info = r)
    expect_false(right("3", r), info = r)
    expect_false(right("10", r), info = r)
  }
  expect_false(right("4.2", "4.2 \u00d7 10^-4"))
  expect_true(right("5 \u00d7 10^3", "about 5 \u00d7 10^3 cells"))
  expect_true(right("5", "between 5 x 10^3 and 5"))
  for (r in c("5 x 10 cm", "5 \u00d7 10", "**5** x 10")) expect_true(right("5", r), info = r)
  for (r in c("It is **10**", "**10** 5 sites", "10\u00b3 in all", "5 x **10**")) {
    expect_true(right("10", r), info = r)
  }
})

test_that("a minus sign set apart from its number is still its sign", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  for (r in c("\u2212 12", "The change was \u2212 12 points.", "(\u2212\u00a012)")) {
    expect_false(right("12", r), info = r)
    expect_true(right("-12", r), info = r)
  }
  for (r in c("5 \u2212 12", "(a) \u2212 12", "Arm A \u2212 12 patients", "Arm A - 12 patients",
              "\u2212 12 withdrew\n\u2212 3 died")) {
    expect_true(right("12", r), info = r)
  }
})

test_that("a label is found where it overlaps an earlier partial match", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  expect_true(right("very very", "avery very very"))
  expect_true(right("12 12", "112 12 12"))
  expect_false(right("no no", "xno no"))
  expect_true(right("\\E x", "see \\E x now"))
})

test_that("curly and straight quotation marks are the same", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  expect_true(right("Crohn\u2019s disease", "It was Crohn's disease."))
  expect_true(right("Crohn's disease", "It was Crohn\u2019s disease."))
  expect_true(right("\u201cblue\u201d", "the \"blue\" one"))
  expect_false(right("Crohn's", "Crohns"))
})

test_that("a question specification is read by exact name", {
  root <- withr::local_tempdir()
  writeLines("Sheffield produced 12,400 units.", file.path(root, "r.txt"))
  spec <- list(id = "u", document = "r.txt", question = "How many?", answers = "12,400",
               quote_page = "3")
  expect_error(gr_reading_set(list(spec), "s", root), "needs `quote`", class = "gr_bad_setting")
})

test_that("an answer with no encoding mark is matched the same in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    list(harnessr:::fold_answer(bare), harnessr:::document_cluster(paste0(bare, "\n")))
  })
  expect_identical(charToRaw(got[[1]]), charToRaw(bare))
  expect_identical(got[[2]], harnessr:::document_cluster(paste0(bare, "\n")))
  expect_identical(harnessr:::fold_answer(character(0)), character(0))
})
