# Numbers read from a quotation: halves before a scale word, the whole figure
# before a scale word, spaced thousands, and signs after a comparison.

states <- function(x) harnessr:::quote_numbers(x)
has <- function(v, got) any(abs(got - v) <= 1e-9 * max(1, abs(v)))

# Each row: a quotation, what it states, and what it must not be read as.
expect_readings <- function(rows) {
  for (r in rows) {
    got <- states(r[[1]])
    for (v in r[[2]]) expect_true(has(v, got), info = paste(r[[1]], "states", v))
    for (v in r[[3]]) expect_false(has(v, got), info = paste(r[[1]], "does not state", v))
  }
}

test_that("a half before a scale word multiplies it", {
  expect_readings(list(
    list("half a million households", 5e5, 1e6),
    list("Half a dozen centres", 6, 12),
    list("a half million homes", 5e5, 1e6),
    list("a quarter of a million", c(250000, 0.25), 1e6),
    list("three quarters of a million people", 750000, 1e6),
    list("three and a half million", c(3.5e6, 3.5), c(3, 3e6)),
    list("two and a half thousand patients", 2500, c(2, 2000)),
    list("one and one half million", 1.5e6, 1e6),
    list("a million and a half", 1.5e6, c(1e6, 1000000.5)),
    list("2 and a half million", 2.5e6, c(2, 2e6)),
    list("2\u00bd million", 2.5e6, 2),
    list("\u00bd million", 5e5, 1e6),
    list("3/4 million", numeric(0), 4e6),
    # Either reading may be meant.
    list("in the second half a hundred patients left", c(100, 50), 0.5)))
})

test_that("halves and scale words that stand alone read as before", {
  expect_readings(list(
    list("two and a half", c(2, 2.5), 3),
    list("half a day", numeric(0), c(0.5, 1)),
    list("half of the 200 patients", c(0.5, 200), 100),
    list("half of a hundred patients", c(0.5, 100), 50),
    list("a million", 1e6, 5e5),
    list("one in a million", c(1, 1e-6), 5e5),
    list("a hundred and a half", c(100, 100.5), 150),
    list("2.5 million", 2.5e6, 5e6),
    list("5-10 million", c(5, 1e7), 5e6),
    list("2 to 3 million", c(2, 3e6), 2e6),
    list("two million three hundred thousand", 2.3e6, 2e6)))
})

test_that("a half after a scale word is read in the other languages", {
  expect_readings(list(
    list("El programa cost\u00f3 un mill\u00f3n y medio de euros en total.", 1.5e6, 1e6),
    list("Le programme a co\u00fbt\u00e9 deux millions et demi dans les pays.", 2.5e6, 2e6),
    list("2 millions et demi de patients dans les pays", 2.5e6, 2e6),
    list("um milh\u00e3o e meio de pessoas para os dados", 1.5e6, 1e6),
    list("due milioni e mezzo di persone nella regione", 2.5e6, 2e6),
    list("Le programme a co\u00fbt\u00e9 deux millions dans les pays.", 2e6, 2.5e6)))
})

test_that("a scale word, per cent sign or power takes the whole figure", {
  expect_readings(list(
    list("$1,250.5 million", 1250.5e6, 250.5e6),
    list("1,234,567 million", 1234567e6, c(567e6, 234567e6)),
    list(".5 million", 5e5, 5e6),
    list("an error rate of .5%", c(0.5, 0.005), 0.05),
    list(".32 x 10^-4", 3.2e-5, 0.0032),
    list("1'250 million", 1250, 250e6),
    list("1,250 million", 1250e6, 1.25e6),
    list("5.5%", c(5.5, 0.055), 0.05),
    list("arms 1,2 and 3", c(1, 2, 3), 12),
    list("45,2 Mio.", 45.2e6, 2e6),
    list("1.204,5", 1204.5, 12045),
    list("1.234.567", 1234567, 1234.567)))
})

test_that("a group of three zeros after a space is part of its number", {
  for (sp in c(" ", "\u2009", "\u00a0", "\u202f", "'")) {
    expect_readings(list(
      list(paste0("10", sp, "000 patients"), 10000, 0),
      list(paste0("1", sp, "000", sp, "000 patients"), 1e6, 0),
      list(paste0("1", sp, "234", sp, "000 patients"), 1234000, 0),
      list(paste0("10", sp, "000 million"), 1e10, 0),
      list(paste0("10", sp, "000.5 kg"), 10000.5, c(0, 0.5))))
  }
  expect_readings(list(
    list("1 in 10 000", 10000, c(0, 0.1)),
    list("0 patients", 0, 1),
    list("0.00 mg", 0, 1),
    list("agent 007", 7, 0),
    list("10 0 patients", c(10, 0), 100),
    list("1 204", c(1, 204, 1204), 0),
    list("120 118", c(120, 118, 120118), 0)))
})

test_that("one dot group is read both ways, as the help says", {
  expect_readings(list(
    list("The hazard ratio was 1.204 in the treated group", c(1.204, 1204), 204),
    list("1.204 patients", c(1.204, 1204), 204),
    list("The hazard ratio was 1,204 in the treated group", 1204, 1.204)))
})

test_that("a value is verified against the figure its quotation states", {
  verified <- function(text, value) {
    f <- tempfile(fileext = ".txt")
    on.exit(unlink(f))
    writeLines(enc2utf8(text), f, useBytes = TRUE)
    cl <- hr_mock_client(function(m, p) as.character(jsonlite::toJSON(
      list(n = value, n__quote = sub("[.]$", "", text)), auto_unbox = TRUE, digits = NA)))
    x <- suppressMessages(gr_extract(f, gr_fields(n = gr_field("N", type = "number")),
                                     client = cl))
    x$evidence$verified
  }
  text <- "Over the decade half a million households switched supplier."
  expect_true(verified(text, 5e5))
  expect_false(verified(text, 1e6))
  text <- "The trial enrolled 10 000 patients at 12 sites."
  expect_true(verified(text, 10000))
  expect_false(verified(text, 0))
})

test_that("a proposition is compared with the batch without an error", {
  ok <- harnessr:::proposition_supported
  expect_true(ok("The scheme cost 1,234,567 million pounds.",
                 "The scheme cost 1234567 million pounds."))
  expect_true(ok("Half a million homes; 500,000 homes switched.",
                 "Half a million homes switched."))
  expect_false(ok("1,000,000 homes switched.", "Half a million homes switched."))
})

test_that("a spaced minus after any comparison sign is a minus", {
  read <- function(x) harnessr:::signed_values(x)
  for (op in c("=", "<", ">", "<=", ">=", "~", "\u2248", "\u2264", "\u2265", "\u223c", "\u2243",
               "\u2245", "=  ", "\u2264  ")) {
    for (dash in c("-", "\u2212", "\u2013")) {
      v <- read(sprintf("The mean change %s %s 0.5 points", op, dash))
      expect_identical(v$size, 0.5, info = paste(op, dash))
      expect_true(v$negative, info = paste(op, dash))
    }
  }
  # A dash between words, or one that opens a list item, is not.
  expect_false(any(read("Groups differed - 12 kg in one and 14 in the other")$negative))
  expect_false(any(read("Outcomes: weight - 12 kg, height - 3 cm")$negative))
  expect_false(any(read("- 12 kg of drug")$negative))
  expect_false(read("The mean change = 0.5 points")$negative)
  expect_true(read("The change was -0.5 points")$negative)
})
