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
  # A field strength is no revenue; a field of another kind keeps it (below).
  expect_true(is.na(run("1.5 T", "The scan at 1.5 T cost $300 for each patient.")$revenue))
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

# What gr_extract(require_quote = TRUE) stores for one number field, and how
# many values it could not verify. The quotation is the whole source unless
# `source` is given.
fix4_stored <- function(value, quote, source = quote, field = "The value", name = "value") {
  js <- jsonlite::toJSON(stats::setNames(list(value, quote), c(name, paste0(name, "__quote"))),
                         auto_unbox = TRUE, digits = NA)
  fields <- do.call(gr_fields, stats::setNames(list(gr_field(field, type = "number")), name))
  got <- suppressMessages(suppressWarnings(gr_extract(list(source), fields,
    client = hr_mock_client(function(m, p) as.character(js)), require_quote = TRUE)))$table
  c(got[[name]], got$n_unverified)
}
fix4_missed <- function(value, quote, ...) {
  expect_identical(fix4_stored(value, quote, ...), c(NA, 1), info = paste(value, "|", quote, "|", ...))
}
fix4_kept <- function(want, value, quote, ...) {
  expect_equal(fix4_stored(value, quote, ...), c(want, 0), info = paste(value, "|", quote, "|", ...))
}

test_that("an amount of money is never stored without its scale, in any currency or spelling", {
  amounts <- c(
    "$1.2B", "$1.2 B", "1.2b", "1.2 B USD", "$2.5T", "$2.5 T", "$2.5tn", "2.5 tn", "$1.2 M", "$5 K", "2.5 T EUR",
    "1.2 m dollars", "$1.2bn", "1.2 billion", "$1.2\u00a0B", "$1.2\u202fB", "$1.2  B", "$1.2\nB", "$2.5\u00a0T",
    "2.5 \u202ftn", "1.2\u00a0m dollars", "1.2 B pounds", "SGD 1.2 B", "RM 1.2 B", "1.2 B (USD)", "1.2 B-dollar",
    "1.2 B HK$", "1.2 B Thai baht", "1.2 B Czech koruna", "1.2 B Polish zloty", "1.2 B Israeli shekels",
    "1.2 B Indonesian rupiah", "1.2 B Nigerian naira", "1.2 B Kenyan shillings", "1.2 B New Taiwan dollars",
    # No list has this currency.
    "1.2 B quetzals", "1.2 B people",
    "1.2 T Thai baht", "3 T Japanese yen", "300 T won", "4 m Danish kroner", "250 K Ghanaian cedis", "SAR 3 T",
    "CHF 1.2 m", "CAD 300 K", "COP 300 K", "kr 5 m", "5 m kr", "4 k kr", "GBP 3 m", "about SAR 3 T", "3 m AUD",
    "$3 trn", "$3 bln", "$3 mln", "3 mln", "$3 MM", "$3MM", "3 MM USD", "$3 bil", "$3 mil", "3 MEUR", "5 kEUR",
    "5 TEUR", "3 MSEK", "3 M\u20ac", "$US5 m", "$A5 m", "AUD5 m", "USD ~3 m", "$5-million", "$5-M", "$1.2-B")
  for (s in amounts) fix4_missed(s, paste0("The figure was ", s, " in 2023, up from 2022."))
  fix4_missed("$1.2 B cell therapy market", "The $1.2 B cell therapy market grew.")
  fix4_missed("3 m", "A 5 t truck (EUR 3 m) was bought.")
  fix4_missed("3 m", "It cost EUR 3 m in all.")
  fix4_missed("5 T", "It was IDR 5 T in 2023.")
})

test_that("an answer that leaves out the currency is judged by its quotation, its source and its field", {
  for (a in c("1.2 B", "1.2 B.", "(1.2 B)", "1.2 B total", "1.20 B", "1.2 b")) {
    fix4_missed(a, "It was $1.2 B in 2023.")
  }
  fix4_missed("1200 M", "It was $1,200 M in 2023.")
  fix4_missed("120 M", "It made in 2023 120 M yen.")
  fix4_missed("2.50 T total", "It was $2.5 T in 2023.")
  fix4_missed("1.2 M", "It was 1.2 M Thai baht.")
  fix4_missed("3 T", "It was 3 T yen in 2023.")
  fix4_missed("4 m", "It rose from $3 to 4 m in 2023.")
  fix4_missed("4 m", "It was $3-4 m in 2023.")
  fix4_missed("3 T", "Assets of $**3** T were held.")
  fix4_missed("1.2 B", "Revenue was 1.2 B in 2023.")
  # A quotation cut after or before what says that it is money.
  fix4_missed("2.5 T", "2.5 T in 2023", "It was $2.5 T in 2023.")
  fix4_missed(5, "The grant won in all was $5", "The grant won in all was $5-million in 2023.")
  fix4_missed(5, "The grant won in all was $5", "The grant won in all was $5-M in 2023.")
  fix4_missed(3, "The grant won in all was 3", "The grant won in all was 3 MEUR in 2023.")
  fix4_missed(1.2, "The grant won in all was $1.2", "The grant won in all was $1.2 B in 2023.")
  fix4_missed(4, "It paid $3 m and then $4", "It paid $3 m and then $4 m in 2023.")
  fix4_kept(5, 5, "The grant won in all was for 5", "The grant won in all was for 5-year work.")
  fix4_kept(3, 3, "The scan was made in all at 3", "The scan was made in all at 3 T field.")
  fix4_kept(3, 3, "The scan was made in all at 3", "The scan was made in all at 3-T field.")
  # A field that asks for money.
  money <- list(
    c("1.2 T", "The total was 1.2 T in 2023.", "Revenue in US dollars"),
    c("3 T", "It was SAR 3 T in 2023.", "Annual budget"),
    c("3 T", "The total was 3 T in 2023.", "Revenue over time"),
    c("5 M", "The fund held 5 M in cash.", "Cash held at year end"),
    c("5 M", "It had 5 M at year end.", "Total assets"),
    c("5 M", "The figure was 5 M in 2023 there.", "Market capitalisation"),
    c("5 M", "The figure was 5 M in 2023 there.", "Grant size"),
    c("5 M", "The figure was 5 M in 2023 there.", "Investment in 2023"),
    c("5 M", "The figure was 5 M in 2023 there.", "Tax paid"),
    c("5 M", "The figure was 5 M in 2023 there.", "Price per tonne in USD"),
    c("1.2 M", "The unit was 1.2 M in all.", "Total cost of the 3 tesla scanner in US dollars"),
    c("2 T", "It was 2 T CFA francs in 2023.", "Public debt"),
    c("2.1 M", "Respondents earned 2.1 M on average.", "Household income"))
  for (x in money) fix4_missed(x[1], x[2], field = x[3])
  fix4_missed("5 m", "It was COP 5 m in 2023.", name = "total_cost")
  fix4_missed("5 M", "The figure was 5 M in 2023 there.", name = "totalCost")
  # And one that does not, although it names a cost or a loan.
  fix4_kept(12, "12 m", "The loan ran for 12 m.", field = "Duration of the loan in months")
  fix4_kept(3, "3 T", "Low income sites had 3 T scanners.", field = "Magnet strength at low income sites")
  fix4_kept(6, "6 m", "Costs were taken at 6 m.", field = "Time point of the cost survey")
  fix4_kept(5, "5 m", "Plots were 5 m wide in all.", field = "Plot width in the pricey area")
  # A k counts what follows it.
  fix4_missed("25 k", "The panel had 25 k members.", field = "Panel size")
  fix4_kept(3, "3 T", "The scanner cost $2 M and ran at 3 T.",
            field = "Field strength of the scanner, whatever its cost")
})

test_that("the full value of an amount of money is backed by its letter", {
  backed <- list(
    list(1.2e9, c("$1.2B", "$1.2 B", "$1.2  B", "1.2 B yen", "SGD 1.2 B", "1.2 B Thai baht", "RM 1.2 B",
                  "1.2 B Swiss francs")),
    list(2.5e12, c("$2.5T", "2.5 tn")), list(1.2e6, c("1.2 m dollars", "GBP 1.2 m")),
    list(5000, c("$5 K", "5 TEUR")), list(3e6, "3 MEUR"), list(5e6, "$US5 m"), list(4e6, "$3 to 4 m"))
  for (x in backed) for (s in x[[2]]) {
    fix4_kept(x[[1]], x[[1]], paste0("The figure was ", s, " in 2023, up from 2022."))
  }
  fix4_kept(1.2e9, 1.2e9, "The $1.2 B cell therapy market grew.")
  fix4_kept(5e6, 5e6, "A $5-million grant was won.")
  fix4_kept(3e6, 3e6, "SEK 3 m was paid in all.")
  fix4_kept(-1.2e9, -1.2e9, "The net loss was -$1.2 B in 2023.")
  # In a field that asks for money the letter needs no currency beside it.
  fix4_kept(1.2e6, 1.2e6, "Costs were CHF 1.2 m in 2023.", field = "Total cost")
  fix4_kept(1.2e12, 1.2e12, "Debt was 1.2 T in 2023.", field = "Total debt")
  fix4_kept(1.2e12, 1.2e12, "The total was 1.2 T in 2023.", name = "total_debt")
  # A letter nothing explains may be the scale the model read, but not where the field names a unit.
  fix4_kept(1.2e12, 1.2e12, "The peak was 1.2 T in 2023.")
  fix4_missed(1.2e12, "The peak was 1.2 T in 2023.", field = "Peak field strength")
  # Only a field that asks for billions is given them.
  fix4_kept(1.2, 1.2, "The figure was $1.2 B in 2023.", field = "The value, in billions of dollars")
  fix4_missed(1.2, "The figure was $1.2 B in 2023.")
})

test_that("a letter that is a unit or a name keeps its number, beside a word that is also a currency's code", {
  # The field names the unit, and without one that does the letter could be a scale.
  asked <- list(
    list(3, "3 T", "At 3 T SAR was four times higher than at 1.5 T.", "Field strength"),
    list(3, "3T", "At 3T SAR was four times higher than at 1.5T.", "Field strength"),
    list(10, "10 m", "Participants were asked to try 10 m of walking.", "Distance"),
    list(300, "300 K", "At 300 K Kr adsorption was measured.", "Temperature"),
    list(300, "300 K", "Samples at 300 K try to relax quickly.", "Temperature"),
    list(1.5, "Mean SAR 1.5 T", "Mean SAR 1.5 T was recorded there.", "Field strength"),
    list(5, "5 m", "COP 5 m from the line was marked.", "Distance"),
    list(5, "COP 5 m from the line", "COP 5 m from the line was marked.", "Distance"),
    list(3, "3 T", "At 3 T CAD detection was better than before.", "Field strength"),
    list(3, "3 T", "In patients with CAD 3 T imaging was better.", "Field strength"),
    list(6, "6 m", "At 6 m CHF patients had walked less.", "Time point"),
    list(6, "6 m", "At 6 m INR was stable in all.", "Time point"),
    list(1.5, "1.5 T", "The field was 1.5 T, and pounds were lost.", "Field strength"),
    list(2.5, "2.5 K", "The gap was 2.5 K in the sample.", "Temperature gap"),
    list(4, "4 K", "It was held at 4 K under helium.", "Temperature"),
    list(7, "7 t", "The load was 7 t on the bridge.", "Load"),
    list(300, "300 K", "At 300 K ILs show low viscosity.", "Temperature"),
    list(300, "300 K", "At 300 K IDR chains stayed compact.", "Temperature"),
    list(300, "300 K", "At 300 K THB was stable in air.", "Temperature"),
    list(6, "6 m", "At 6 m AUD patients had relapsed.", "Time point"),
    list(6, "6 m", "At 6 m GBP patients had lost weight.", "Time point"),
    list(77, "77 K", "At 77 K Rs fell by half.", "Temperature"),
    list(4, "4 K", "At 4 K SEK binding was lost.", "Temperature"),
    list(5, "5 m", "Apply over 5 m rub strips.", "Distance"),
    list(10, "10 m", "A 10 m sterling silver wire was drawn.", "Length of the wire"),
    list(7, "7 T", "At 7 T (pound for pound) gains fell.", "Field strength"),
    list(3, "3 T", "The 3 T Siemens unit cost $2 M.", "Field strength"),
    list(300, "300 K", "Films grown at 300 K (USD 40 each) cracked.", "Temperature"))
  for (x in asked) {
    fix4_kept(x[[1]], x[[2]], x[[3]], field = x[[4]])
    fix4_missed(x[[2]], x[[3]])
  }
  # The quotation does, or shows a name.
  units <- list(
    list(3, "3 T", "The scan at 3 T won approval in 2019."),
    list(1.5, "1.5 T", "The scan at 1.5 T cost $300 for each patient."),
    list(5, "5 M NaCl", "Lysis used 5 M NaCl for an hour."),
    list(5, "5 M", "Lysis used 5 M NaCl for an hour."),
    list(2, "2 M", "A 2 M urea wash was used here."),
    list(5, "5 mM", "A 5 mM buffer was used here."),
    list(5, "5 mm", "The gap was 5 mm in the plate."),
    list(5, "5 kN", "A load of 5 kN was applied in all."),
    list(40, "40 B cells", "We counted 40 B cells per field."),
    list(40, "40 B lymphocytes", "We counted 40 B lymphocytes per field."),
    list(45, "45 TN", "There were 45 TN and 3 FN overall."),
    list(1.2, "1.2 m", "The wall was 1.2 m high there."),
    list(10, "10 m/s", "The wind was 10 m/s at noon."),
    list(20, "$20 T-shirts", "They sold $20 T-shirts at the door."),
    list(300, "300 msek", "The delay was 300 msek in all."),
    list(128, "128 B-scans", "Each volume had 128 B-scans."),
    list(12, "12 B scans", "We took 12 B scans per eye."),
    list(3, "3 B-lines", "We saw 3 B-lines per zone."),
    list(3, "3 B readers", "The films went to 3 B readers."),
    list(6, "6 B-splines", "The fit used 6 B-splines."),
    list(3, "3 B subunits", "The toxin has 3 B subunits."),
    list(31, "31 B-ALL patients", "We enrolled 31 B-ALL patients."),
    list(5, "5 MLN", "We removed 5 MLN per mouse."),
    list(5, "5 MLN samples", "We took 5 MLN samples per mouse."),
    list(37, "37 T cells", "We saw 37 T cells per field."),
    list(37, "37 T-cell clones", "We saw 37 T-cell clones."),
    list(5, "5 t", "A 5 t truck (EUR 3 m) was bought."),
    list(1.5, "1.5 T", "MRI 1.5 T (US$ 300) was used."))
  for (x in units) do.call(fix4_kept, x)
  # The quotation says what a B alone is.
  fix4_kept(40, "40 B", "There were 40 B cells per field.")
  fix4_missed("4.1 b", "Mean yield was 4.1 b in plot two.")
  fix4_kept(40, 40, "There were 40 B cells per field.")

  said <- function(x, s) x %in% harnessr:::quote_numbers(s)
  expect_false(said(3e12, "At 3 T SAR was four times higher."))
  expect_false(said(3e12, "The scan at 3 T won approval."))
  expect_false(said(3e5, "At 300 K Kr adsorption was measured."))
  expect_false(said(3e5, "At 300 K ILs show low viscosity."))
  expect_false(said(6e6, "At 6 m AUD patients relapsed."))
  expect_false(said(77000, "At 77 K Rs fell by half."))
  expect_false(12L %in% harnessr:::figure_find("At 3 T SAR was four times higher.")$scale)
})

test_that("the letter after a number is refused unless the field or the quotation makes it a unit or a name", {
  # The value kept (NA where it is refused), the answer, the quotation and the field.
  cases <- list(
    # Scales, by a currency, a field that asks for money or a count, or what is counted.
    list(NA, "$1.2B", "Revenue was $1.2B in 2023.", "Annual figure"),
    list(NA, "50K", "Pay runs from $50K to 100K a year.", "Lower end of the range"),
    list(NA, "100K", "Pay runs from $50K to 100K a year.", "Upper end of the range"),
    list(NA, "1.1T", "Assets were $1.2 trillion, up from 1.1T.", "Total assets a year before"),
    list(NA, "1.2B", "It cost 1.2B Thai baht.", "Size of the scheme"),
    list(NA, "3MEUR", "The grant was 3MEUR.", "Size of the award"),
    list(NA, "$3trln", "The deficit was $3trln.", "Size of the deficit"),
    list(NA, "(18.7)M", "A charge of $(18.7)M was booked.", "Size of the charge"),
    list(NA, "85k", "It has 85k members.", "Size of the union"),
    list(NA, "1.4T", "It was trained on 1.4T tokens.", "Size of the training set"),
    list(NA, "7B", "A 7B model was used.", "Number of parameters"),
    list(NA, "2.1M", "It fell to 2.1M in 2023.", "Population of the city"),
    list(NA, "22kb", "The segment spans 22kb.", "Length of the deletion in base pairs"),
    # A currency overrules a unit.
    list(NA, "3M", "The magnet cost EUR 3M in all.", "Concentration"),
    # Units, by the field.
    list(3, "3T", "At 3T SAR was higher.", "Field strength of the scanner"),
    list(180, "180m", "It is a 180m tower.", "Height of the tower"),
    list(12, "12M", "Relapse was assessed at 12M.", "Duration of follow-up"),
    list(300, "300K", "Films were grown at 300K.", "Growth temperature"),
    list(7, "7t", "The bridge bears 7t.", "Maximum load"),
    list(64, "64B", "The header takes 64B.", "Header size in bytes"),
    list(72, "72b", "The pulse was 72b at rest.", "Heart rate"),
    list(5, "5M", "The stock was 5M.", "Concentration of the stock"),
    list(45, "45M", "A 45M presented with chest pain.", "Age of the patient"),
    # Units and names, by the quotation.
    list(5, "5M NaCl", "Lysis used 5M NaCl.", "What was used"),
    list(180, "180m", "The tower is 180m tall.", "Size of the tower"),
    list(2.1, "2.1t/ha", "Maize gave 2.1t/ha.", "Maize output"),
    list(72, "72 b.p.m.", "The rate was 72 b.p.m. at rest.", "Rate at rest"),
    list(850, "850 b.p.", "The band ran at 850 b.p. on the gel.", "Size of the band"),
    list(4, "4 b.i.d.", "The dose was 4 b.i.d. for a week.", "Dose"),
    list(500, "500 B.C.", "It was built in 500 B.C. or so.", "When it was built"),
    list(40, "40B cells", "We saw 40B cells per field.", "Number of B cells"),
    list(2, "Zone 2B", "Rents rose in Zone 2B.", "Survey zone"),
    # Nothing says which.
    list(NA, "1.2T", "The peak was 1.2T.", "Peak value"),
    list(NA, "5M", "About 5M US adults smoke.", "Extent of smoking"),
    # A known limit: the field says "men", and the letter could be a million of them.
    list(NA, "41M", "The sex split was 41M, 37F.", "Number of men"))
  letter <- "(?<=[0-9)])( ?)(?=(?:trln|MEUR|kb|[kKmMbBtT])(?![\\p{L}\\p{N}]))"
  for (x in cases) for (sp in c("", " ", "\u00a0")) {
    a <- gsub(letter, sp, x[[2]], perl = TRUE)
    q <- gsub(letter, sp, x[[3]], perl = TRUE)
    text <- paste(q, "The report says no more of it.")
    if (is.na(x[[1]])) fix4_missed(a, q, text, field = x[[4]]) else fix4_kept(x[[1]], a, q, text, field = x[[4]])
  }
  # A bare JSON number is judged by the letter beside it in the quotation.
  fix4_missed(1.2, "Revenue was $1.2B in 2023.", field = "Revenue in US dollars")
  fix4_kept(18, 18, "The sample was 18 M and 28 F.", field = "Male respondents, by the code M")
})

test_that("the letters of amounts are written out wherever they stand in a long text", {
  scales <- harnessr:::money_scales
  expect_identical(scales("Sales were $3 bil and 3 MNOK, or 2 T Swiss francs."),
                   "Sales were $3 billion and 3 million NOK, or 2 trillion Swiss francs.")
  same <- "At 3 T SAR and 6 m AUD patients, 40 B cells, a $20 load of 5 kN."
  expect_identical(scales(same), same)
  # A full stop ends the amount.
  expect_identical(scales("It cost $5. T cells were seen."), "It cost $5. T cells were seen.")
  expect_match(scales("It paid $1.2 B \xe9 now"), "$1.2 billion", fixed = TRUE)
  expect_identical(scales(character(0)), character(0))
  expect_identical(scales(c("$1 B", NA, "none")), c("$1 billion", NA, "none"))
  expect_identical(scales("A charge of $(18.7)M, and a fee ($5) M Smith paid."),
                   "A charge of $(18.7) million, and a fee ($5) M Smith paid.")
  # One line, longer than any window it is read in, so amounts lie on every edge.
  for (mark in c("$", "\u20ac")) {
    long <- strrep(paste0("It paid ", mark, "1.2 B, then 3 T yen at 3 T. "), 400)
    want <- strrep(paste0("It paid ", mark, "1.2 billion, then 3 trillion yen at 3 T. "), 400)
    expect_identical(scales(long), want)
  }
})
