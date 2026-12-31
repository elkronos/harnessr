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
