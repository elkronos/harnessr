# test-fix5-quote-edges.R: a quoted number keeps its sign, a joining dash is
# not a sign, and a dense source is read in near linear work.

quote_table <- function(rows, want) {
  for (r in rows) {
    got <- hr_verify("quote", list(quote = r[1], source = r[2]))$status
    expect_identical(got, want, info = paste(r[1], "in", r[2]))
  }
}

test_that("a number that lost its minus sign is refused whatever stands before it", {
  minus <- "\u2212"
  quote_table(list(
    c("5%", "|-5%|"), c("12 points", "|Margin|-12 points|"), c("5%", "a **-5%** b"),
    c("5%", "**-5%**"), c("5%", "__-5%__"), c("5%", "*-5%*"), c("5%", "|**-5%**|"),
    c("5", "3,-5"), c("5%", "EU;-5%;US"), c("5%", "EU/-5%"), c("5%", "`-5%`"),
    c("5%", paste0("|", minus, "5%|")), c("5%", "|\u20135%|"),
    c("5%", "\\-5%"), c("5%", "3%\u2192-5%"), c("5%", "\u2022-5%"),
    # The sign before the currency.
    c("5 million", "a loss of -$5 million"), c("5 million", paste0("|", minus, "$5 million|")),
    c("5", "-\u20ac5"), c("5", "**-\u00a35**"),
    # As before.
    c("5%", "-5%"), c("5%", "it was -5%"), c("5%", "[-5%]"), c("5%", "Q1:-5%"),
    c(".32", "r = -.32"), c("$5 million", "a result of -$5 million"),
    c("5 million", "a loss of $-5 million"), c("5 million", "a loss of \u20ac-5 million"),
    c("5%", "it said \"-5%\" then"), c("5%", "it said '-5%' then")), "failed")
})

test_that("a number after a joining dash passes", {
  quote_table(list(
    c("10%", "5%-10%"), c("10%", "5%\u201310%"), c("10%", "**5%**-10%"), c("10%", "*5*-10%"),
    c("10\u20ac", "5\u20ac-10\u20ac"), c("10$", "5$-10$"), c("$10", "$5-$10"),
    c("10 \u20ac", "5 \u20ac-10 \u20ac"), c("10", "5 \u20ac-10 \u20ac"), c("10", "$5-$10"),
    c("5 million", "a gain of $5 million"), c("5", "\u2014$5"), c("10%", "5%\\-10%"),
    c("10'", "5'-10'"), c("10 inch", "5\"-10 inch"), c("10%", "`5%`-10%"),
    c("10", "5\u00b0-10\u00b0C"), c("12", "10\u2030-12\u2030"), c("10", "5\u00a2-10\u00a2"),
    c("0.1", "0.5 +/-0.1"), c("20 were women", "(n = 40)-20 were women"),
    c("2021", "2020-2021"), c("19", "COVID-19"), c("5% growth", "- 5% growth"),
    c("15 patients", "many \u201415 patients"), c("5%", "|5%|"), c("5", "3,5 5")), "passed")
})

test_that("a quote that takes a joining dash for a sign is refused", {
  quote_table(list(
    c("-7%", "4-7%"), c("-7%", "4\u20137%"), c("-7%", "fall\u20147%"), c("-19", "COVID-19"),
    c("-2", "SARS-CoV-2"), c("-10%", "5%-10%"), c("-10%", "**5%**-10%"),
    c("-10\u20ac", "5\u20ac-10\u20ac"), c("-20", "(n = 40)-20")), "failed")
  quote_table(list(
    c("-7%", "it was -7%"), c("-7%", "(-7%)"), c("-7%", "|-7%|"), c("-7%", "**-7%**"),
    c("-7%", "-7%"), c("-7%", "\u22127%"), c("\u22127%", "(-7%)"), c("4-7%", "from 4\u20137%"),
    c("-$5 million", "a loss of -$5 million"), c("$-5 million", "a loss of $-5 million"),
    c("- 5% growth", "- 5% growth"),
    # Given with the em dash the source has, the quote is faithful.
    c("\u20147% overall", "fall\u20147% overall")), "passed")
})

test_that("the entailment verifier reads signs and ranges the same way", {
  ask <- function(quote, source) {
    client <- hr_mock_client(function(messages, params) {
      jsonlite::toJSON(list(verdict = "entailed", quote = quote, reason = "r"), auto_unbox = TRUE)
    })
    hr_verify("entailment", list(claim = "A claim.", source = source), list(client = client))$status
  }
  expect_identical(ask("12 points", "|Margin|-12 points|"), "failed")
  expect_identical(ask("-7%", "a rise of 4-7%"), "failed")
  expect_identical(ask("10\u20ac", "5\u20ac-10\u20ac"), "passed")
})

test_that("the search stops at the first place that stands", {
  ns <- asNamespace("harnessr")
  src <- strsplit(strrep("na\u00efve 8% ", 200), "")[[1]]
  looked <- 0L
  real <- ns$quote_edges_ok
  local_mocked_bindings(quote_edges_ok = function(...) {
    looked <<- looked + 1L
    real(...)
  }, .package = "harnessr")
  expect_true(ns$quote_in_words("8%", src))
  expect_identical(looked, 1L)
  expect_false(ns$quote_in_words("9%", src))
})

test_that("every place is found, overlapping ones too", {
  ns <- asNamespace("harnessr")
  chars <- function(x) strsplit(x, "", fixed = TRUE)[[1]]
  expect_identical(ns$find_all(chars("no no"), chars("xno no no")), c(2L, 5L))
  expect_identical(ns$find_all(chars("aa"), chars("aaa")), 1:2)
  expect_length(ns$find_all(chars("ab"), chars("a")), 0L)
  expect_length(ns$find_all(chars("a"), character(0)), 0L)
  expect_identical(ns$find_all(chars("\u00e9b"), chars("a\u00e9b\u00e9")), 2L)
})

test_that("a number is not cut at an apostrophe or a no-break space between its thousands", {
  nn <- "\u202f"; nb <- "\u00a0"
  quote_table(list(
    c("200 000 units", paste0("We sold 1", nn, "200", nn, "000 units.")),
    c("200 000 units", paste0("We sold 1", nb, "200", nb, "000 units.")),
    c("sold 1 200", paste0("We sold 1", nn, "200", nn, "000 units.")),
    c("200'000 units", "We sold 1'200'000 units."),
    c("200'000 units", "We sold 1\u2019200\u2019000 units."),
    c("'000 units", "We sold 200'000 units."),
    c("sold 1'200", "We sold 1'200'000 units.")), "failed")
  quote_table(list(
    c("1 200 000 units", paste0("We sold  1", nn, "200", nn, "000 units.")),
    c("1'200'000 units", "We sold 1'200'000 units."),
    # Two spaces, one of them plain, part two numbers.
    c("200 units", paste0("In class 1", nb, " 200 units.")),
    c("200 units", paste0(nb, " In class 1", nb, nb, "200 units.")),
    # A plain space, a year and a height are no groups of digits.
    c("200 000 units", "in 2020 200 000 units"),
    c("200 units", paste0("in 2020", nb, "200 units")),
    c("10 tall", "He is 5'10 tall."),
    c("5 000", paste0("a", nb, "5", nb, "000 b"))), "passed")
})

test_that("a missing source is an error, not a passage that reads NA", {
  for (m in c("words", "exact")) {
    got <- hr_verify("quote", list(quote = "NA", source = NA_character_), ctx = list(match = m))
    expect_identical(got$status, "error")
    got <- hr_verify("quote", list(quote = "NA", source = c("One.", NA)), ctx = list(match = m))
    expect_identical(got$status, "failed")
  }
  expect_identical(hr_verify("quote", list(quote = "One.", source = c("One.", NA)))$status, "passed")
  # An empty source is as it was.
  expect_identical(hr_verify("quote", list(quote = "One.", source = ""))$status, "failed")
  expect_identical(hr_verify("quote", list(quote = "One.", source = character(0)))$status, "failed")
})

test_that("a quote is not cut out of a contraction or an accented letter", {
  acute <- "\u0301"
  quote_table(list(
    c("the supplier can", "The supplier can't deliver before May."),
    c("the supplier can", "The supplier can\u2019t deliver before May."),
    c("the supplier can.", "The supplier can't."),
    c("cafe", paste0("The cafe", acute, " is open.")),
    c("the caf", paste0("The cafe", acute, " is open.")),
    c("s open", paste0("It i", acute, "s open."))), "failed")
  quote_table(list(
    c("the supplier can't", "The supplier can't deliver before May."),
    c("the supplier can", "'The supplier can' is what it said."),
    c("the company", "The company's costs rose."),
    c("the company", "The company\u2019s costs rose."),
    c("eau", "Il boit de l'eau."),
    c(paste0("cafe", acute), paste0("The cafe", acute, " is open.")),
    # The mark after a tick belongs to the tick.
    c("done", "\u2714\ufe0fDone")), "passed")
})
