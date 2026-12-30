# The sign of a money value, and what follows a number that is part of it.

fix4_num <- function(x) harnessr:::numeric_token(x, exponent = TRUE)

test_that("a sign before a currency mark is the number's sign", {
  neg <- c("-$3,400", "-\u20ac3,400", "\u2212$3,400", "-USD 3,400", "-US$ 3,400", "$-3,400",
           "- 3,400", "\u2212 3,400", "- $3,400", "(- 3,400", "loss = - 3,400", "Change: -$3,400",
           "about -$3,400", "minus $3,400", "negative USD 3,400")
  for (x in neg) expect_identical(fix4_num(x), -3400, info = x)
  for (x in c("$3,400", "+$3,400", "US$3,400", "about \u00a33,400", "(3,400)", "3,400 USD")) {
    expect_identical(fix4_num(x), 3400, info = x)
  }
})

test_that("a dash that may only separate is a miss, and so is a bound on an amount", {
  for (x in c("Net change - $45", "sample size - 45", "profit \u2013 $45", "loss-$45", "<$5",
              "at least $30", "\u2265 \u00a35", "+/- 5", "+/-$5")) {
    expect_null(fix4_num(x), info = x)
  }
})

test_that("a fraction or superscript after a number is not dropped", {
  for (x in c("5\u00bd", "5 \u00bd", "7\u00b2", "10\u00b3", "10\u207b\u00b3", "3\u2153")) {
    expect_null(fix4_num(x), info = x)
  }
  expect_identical(fix4_num("45 m\u00b2"), 45)
})

test_that("gr_extract() gives a loss as a loss and counts what it cannot read", {
  run <- function(v) {
    s <- paste0("Operating result moved by ", v, " in the second quarter of trading.")
    js <- jsonlite::toJSON(list(chg = v, chg__quote = s), auto_unbox = TRUE)
    cl <- hr_mock_client(function(m, p) as.character(js))
    suppressMessages(gr_extract(list(s), gr_fields(chg = gr_field("Change", type = "number")),
                                client = cl))$table
  }
  expect_no_warning(got <- run("-$3,400"))
  expect_identical(got$chg, -3400)
  expect_identical(got$n_unverified, 0L)
  got <- run("5\u00bd")
  expect_identical(got$chg, NA_real_)
  expect_identical(got$unknown_fields, "chg")
})

test_that("a minus set apart from its number is not reported as the other sign", {
  turned <- function(v, q) harnessr:::sign_mismatch(v, q, list(type = "number"))
  for (q in c("- 45", "-45", "- $45", "\u2013 45 mg", "\u2212 45", "(- 45)", "d = - 45",
              "The difference was large, d = - 45, in both arms.")) {
    expect_false(turned(-45, q), info = q)
    expect_true(turned(45, q) || q %in% c("- 45", "- $45", "\u2013 45 mg"), info = q)
  }
  # In running text the dash may open a list item or join two parts.
  for (q in c("- 45 patients were enrolled", "Patients enrolled - 45", "45", "$45")) {
    expect_true(turned(-45, q), info = q)
    expect_false(turned(45, q), info = q)
  }
})

test_that("a full stop after 'not reported' or a placeholder does not make it a value", {
  fields <- gr_fields(design = gr_field("Design", type = "string"),
                      n = gr_field("Sample size", type = "integer"))
  run <- function(design, n) {
    js <- jsonlite::toJSON(list(design = design, n = n), auto_unbox = TRUE)
    cl <- hr_mock_client(function(m, p) as.character(js))
    suppressMessages(gr_extract(list("A study of adults in two towns."), fields, client = cl))$table
  }
  got <- run("Not reported.", "Not reported.")
  expect_identical(got$design, NA_character_)
  expect_identical(got$n_filled, 0L)
  expect_identical(got$n_unverified, 0L)
  expect_identical(got$unknown_fields, NA_character_)
  expect_identical(got, run("Not reported", "Not reported"))
  expect_identical(run("N/A.", "Not stated. ")$unknown_fields, NA_character_)
  yes <- list(type = "boolean")
  expect_true(harnessr:::coerce_field("Yes.", yes))
  expect_false(harnessr:::coerce_field("no .", yes))
  expect_null(harnessr:::coerce_field("None.", yes))
  # Words after it are still an answer.
  expect_identical(harnessr:::coerce_field("Not reported. Said to be open label.", list(type = "string")),
                   "Not reported. Said to be open label.")
})

test_that("a number followed by B, T or tn is not stored without its scale", {
  read <- function(x) harnessr:::coerce_field(x, list(type = "number"))
  for (s in c("$1.2B", "$1.2 B", "1.2b", "1.2B USD", "1.2 B USD", "$2.5T", "$2.5 T", "$2.5tn", "2.5tn",
              "$1.2 M", "$5 K", "US$ 1.2 B", "\u20ac1.2 B", "-$1.2 B", "2.5 T EUR", "1.2 m dollars")) {
    expect_null(read(s), info = s)
  }
  # Without a currency these are units: tesla, metres, potassium.
  expect_identical(read("1.5 T"), 1.5)
  expect_identical(read("3T"), 3)
  expect_identical(read("1.2 m"), 1.2)
  expect_identical(read("2.5 K"), 2.5)
  expect_identical(read("$1.2 before tax"), 1.2)
  expect_identical(read("$12 to begin"), 12)

  said <- function(s) harnessr:::quote_numbers(s)
  for (s in c("Revenue was $1.2B in 2023.", "Revenue was $1.2 B.", "It made 1.2b.", "It made 1.2 B USD.")) {
    expect_true(1.2e9 %in% said(s), info = s)
  }
  for (s in c("Debt was $2.5T.", "Debt was $2.5 T.", "Debt was 2.5tn.", "Debt was \u20ac2.5 tn.")) {
    expect_true(2.5e12 %in% said(s), info = s)
  }
  expect_true(1.2e6 %in% said("It cost $1.2 M."))
  expect_false(1.5e12 %in% said("A 1.5 T scanner was used."))
  expect_false(1.2e6 %in% said("It was 1.2 m high."))

  run <- function(value, quote, ...) {
    js <- jsonlite::toJSON(list(revenue = value, revenue__quote = quote), auto_unbox = TRUE, digits = NA)
    cl <- hr_mock_client(function(m, p) as.character(js))
    suppressMessages(suppressWarnings(gr_extract(list("Revenue was $1.2B in 2023, up from 2022."),
      gr_fields(revenue = gr_field("Revenue in US dollars", type = "number")), client = cl, ...)))$table
  }
  got <- run("$1.2B", "Revenue was $1.2B in 2023")
  expect_true(is.na(got$revenue))
  expect_identical(got$n_unverified, 1L)
  got <- run(1.2e9, "Revenue was $1.2B in 2023, up from 2022.", require_quote = TRUE)
  expect_equal(got$revenue, 1.2e9)
  expect_identical(got$n_unverified, 0L)
})

test_that("a quotation cut before a money figure's B or T does not back the figure", {
  backs <- function(q, s) harnessr:::found_at(harnessr:::normalise_for_match(q),
                                              harnessr:::normalise_for_match(s), scale = TRUE)
  expect_true(is.na(backs("Revenue was $1.2", "Revenue was $1.2 B in 2023.")))
  expect_true(is.na(backs("Debt was $2.5", "Debt was $2.5 T in 2023.")))
  expect_false(is.na(backs("The field was 1.5", "The field was 1.5 T throughout.")))
  expect_false(is.na(backs("It cost $1.2", "It cost $1.2 before tax.")))
})

test_that("a no-break or thin space before a number's scale, sign or unit is read as a space", {
  read <- function(x) harnessr:::coerce_field(x, list(type = "number"))
  said <- function(s) harnessr:::quote_numbers(s)
  for (sp in c("\u00a0", "\u2007", "\u2009", "\u202f")) {
    at <- function(...) paste(..., sep = sp)
    for (s in c(at("$1.2", "B"), at("$", "1.2", "B"), at("1.2", "B", "USD"), at("1.2B", "USD"), at("$2.5", "T"),
                at("$1.2", "million"), at("1.2", "million"), at("1.2", "bn"), at("1,200", "Mio."))) {
      expect_null(read(s), info = s)
    }
    expect_true(1.2e9 %in% said(paste0("Revenue was ", at("$1.2", "B"), " in 2023.")))
    expect_true(1.2e9 %in% said(paste0("Revenue was ", at("1.2", "B", "USD"), " in 2023.")))
    # A unit is still a unit, and a sign or a bound before the number is kept.
    expect_identical(read(at("1.5", "T")), 1.5)
    expect_identical(read(at("1.2", "m")), 1.2)
    expect_identical(read(at("minus", "5")), -5)
    expect_identical(read(at("-\u20ac", "45")), -45)
    expect_null(read(at("<", "5")))

    f <- function(s) harnessr:::figure_find(s)
    expect_identical(f(paste0("It made ", at("$1.2", "B"), "."))$scale, 9L)
    expect_identical(f(paste0("It made ", at("$1.2", "million"), "."))$scale, 6L)
    expect_true(f(paste0("It rose in ", at("45", "%"), " of them."))$pct)
    g <- function(s) harnessr:::repair_figures(s, readings = TRUE)$mult
    expect_equal(g(paste0("Debt was ", at("$2.5", "B"), ".")), 1e9)
    expect_equal(g(paste0("Debt was ", at("$2.5", "million"), ".")), 1e6)
    expect_equal(g(paste0("It rose in ", at("45", "%"), " of them.")), 0.01)

    backs <- function(q, s) harnessr:::found_at(harnessr:::normalise_for_match(q),
                                                harnessr:::match_source(s), scale = TRUE)
    expect_true(is.na(backs("Revenue was $1.2", paste0("Revenue was ", at("$1.2", "B"), " in 2023."))))
    expect_true(is.na(backs("Revenue was $ 1.2", paste0("Revenue was ", at("$", "1.2", "B"), " in 2023."))))

    text <- paste0("Revenue was ", at("$1.2", "B"), " in 2023, up from 2022.")
    run <- function(value) {
      js <- jsonlite::toJSON(list(revenue = value, revenue__quote = text), auto_unbox = TRUE, digits = NA)
      suppressMessages(suppressWarnings(gr_extract(list(text),
        gr_fields(revenue = gr_field("Revenue in US dollars", type = "number")),
        client = hr_mock_client(function(m, p) as.character(js)), require_quote = TRUE)))$table
    }
    got <- run(at("$1.2", "B"))
    expect_true(is.na(got$revenue))
    expect_identical(got$n_unverified, 1L)
    got <- run(1.2e9)
    expect_equal(got$revenue, 1.2e9)
    expect_identical(got$n_unverified, 0L)
  }
})

test_that("tn after a space is trillions without a currency too, and TN is not", {
  read <- function(x) harnessr:::coerce_field(x, list(type = "number"))
  expect_null(read("2.5 tn"))
  expect_null(read("2.5\u00a0tn"))
  expect_identical(read("45 TN"), 45)
  expect_true(2.5e12 %in% harnessr:::quote_numbers("Debt was 2.5 tn."))
  expect_true(45 %in% harnessr:::quote_numbers("There were 45 TN and 3 FN."))
  expect_identical(harnessr:::figure_find("Debt was 2.5 tn.")$scale, 12L)
  expect_identical(harnessr:::figure_find("There were 45 TN.")$scale, 0L)
  expect_equal(harnessr:::repair_figures("Debt was 2.5 tn.", readings = TRUE)$mult, 1e12)
  backs <- function(q, s) harnessr:::found_at(harnessr:::normalise_for_match(q),
                                              harnessr:::match_source(s), scale = TRUE)
  expect_true(is.na(backs("Debt was 2.5", "Debt was 2.5 tn in 2023.")))
  expect_false(is.na(backs("There were 45", "There were 45 TN and 3 FN.")))
})

test_that("an amount of money is scaled by its letter whatever currency is named and however many spaces part them", {
  read <- function(x) harnessr:::coerce_field(x, list(type = "number"))
  said <- function(s) harnessr:::quote_numbers(s)
  backs <- function(q, s) harnessr:::found_at(harnessr:::normalise_for_match(q),
                                              harnessr:::match_source(s), scale = TRUE)
  run <- function(value, text) {
    js <- jsonlite::toJSON(list(revenue = value, revenue__quote = text), auto_unbox = TRUE, digits = NA)
    suppressMessages(suppressWarnings(gr_extract(list(text),
      gr_fields(revenue = gr_field("Revenue", type = "number")),
      client = hr_mock_client(function(m, p) as.character(js)), require_quote = TRUE)))$table
  }
  amounts <- c("1.2 B pounds", "1.2 B pounds sterling", "1.2 B yen", "1.2 B yuan", "1.2 B rupees", "1.2 B won",
               "1.2 B Swiss\u00a0francs", "1.2 B HK$", "1.2 B US dollars", "1.2 B U.S. dollars", "1.2 B Hong Kong dollars",
               "1.2 B South African rand", "1.2 B-dollar", "1.2 B (USD)", "1.2 B SGD", "SGD 1.2 B", "HKD 1.2 B",
               "KRW 1.2 B", "BRL 1.2 B", "MXN 1.2 B", "ZAR 1.2 B", "RMB 1.2 B", "Rs. 1.2 B", "RM 1.2 B",
               "$1.2  B", "$  1.2   B", "$1.2\u00a0 B", "$1.2 \nB", "1.2  B  USD", "$1.2  bn", "1.2  bn")
  for (s in amounts) {
    text <- paste0("Revenue was ", s, " in 2023, up from 2022.")
    expect_null(read(s), info = s)
    expect_true(1.2e9 %in% said(text), info = s)
    expect_true(is.na(backs(sub("1[.]2.*", "1.2", text), text)), info = s)
    got <- run(s, text)
    expect_true(is.na(got$revenue), info = s)
    expect_identical(got$n_unverified, 1L, info = s)
    got <- run(1.2e9, gsub("\\s+", " ", text))
    expect_equal(got$revenue, 1.2e9, info = s)
    expect_identical(got$n_unverified, 0L, info = s)
  }
  expect_null(read("2.5  tn"))
  expect_true(2.5e12 %in% said("Debt was 2.5  tn."))
  expect_identical(harnessr:::figure_find("Revenue was 1.2  B pounds.")$scale, 9L)
  expect_equal(harnessr:::repair_figures("Revenue was 1.2  B yen.", readings = TRUE)$mult, 1e9)
  # The answer may leave the currency to its quotation.
  for (s in c("Revenue was $1.2 B in 2023.", "Revenue was 1.2\u00a0B yen in 2023.")) {
    got <- run("1.2 B", s)
    expect_true(is.na(got$revenue), info = s)
    expect_identical(got$n_unverified, 1L, info = s)
  }
  expect_identical(run("1.5 T", "The scan at 1.5 T cost $300 for each patient.")$revenue, 1.5)
  # A sign or a bound before a code is still read.
  expect_identical(read("-SGD 45"), -45)
  expect_null(read("<SGD 45"))
  # Without a currency the letter is still a unit, and a new paragraph is no scale.
  expect_identical(read("1.5  T"), 1.5)
  expect_identical(read("1.2 m"), 1.2)
  expect_identical(read("40 B cells"), 40)
  expect_identical(read("$20  T-shirts"), 20)
  expect_false(20e9 %in% said("It cost $20\n\nB. Methods"))
  expect_false(is.na(backs("The field was 1.5", "The field was 1.5 T, and pounds were lost.")))
})
