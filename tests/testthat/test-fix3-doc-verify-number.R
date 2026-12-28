# What a comma in a figure may be: a thousands separator, a decimal comma or
# the comma of a list (R/doc-verify-number.R).

fix3_qn <- function(s, lang = NULL) sort(harnessr:::quote_numbers(s, lang))
fix3_backs <- function(value, quote, source, type = "number") {
  harnessr:::quote_backs_value(value, quote, source, list(type = type))
}

test_that("a decimal comma is not read as a thousands separator", {
  expect_false(125 %in% fix3_qn("12,5 mg"))
  expect_true(12.5 %in% fix3_qn("12,5 mg"))
  expect_equal(fix3_qn("HR 0,75 (0,60-0,94)"), c(0.6, 0.75, 0.94))
  expect_equal(fix3_qn("p = 0,045"), 0.045)
  fr <- "La dose était de 12,5 mg par jour."
  expect_equal(fix3_qn(fr), 12.5)
  expect_false(fix3_backs(125, "12,5 mg", fr))
  expect_true(fix3_backs(12.5, "12,5 mg", fr))
  de <- "Der Anteil betrug 1,5 % der Patienten."
  expect_false(fix3_backs(15, "1,5 %", de))
  expect_true(fix3_backs(1.5, "1,5 %", de))
})

test_that("a comma that groups no thousands joins a list in English", {
  src <- "Patients in arms 1,2 and 3 were pooled."
  expect_false(fix3_backs(12, "arms 1,2 and 3", src))
  expect_true(fix3_backs(2, "arms 1,2 and 3", src))
  expect_equal(fix3_qn("arms 1,2,3"), c(1, 2, 3))
  expect_equal(fix3_qn("120, 130"), c(120, 130))
})

test_that("comma thousands are still one number", {
  expect_equal(fix3_qn("1,204"), 1204)
  expect_equal(fix3_qn("12,345,678 participants"), 12345678)
  expect_equal(fix3_qn("1,234.5"), 1234.5)
  expect_equal(fix3_qn("1,20,000 rupees"), 120000)
})

test_that("a thousands group is not a decimal in an English quotation", {
  src <- "The registry enrolled 120,000 participants across the region."
  expect_false(fix3_backs(120, "120,000 participants", src, "integer"))
  expect_true(fix3_backs(120000, "120,000 participants", src, "integer"))
  expect_equal(fix3_qn("1,200 million"), c(1200, 1.2e9))
  expect_equal(fix3_qn("1,500%"), c(15, 1500))
  # Where commas are decimal, both readings stay: another language, or a
  # figure beside it that can only be a decimal.
  expect_true(all(c(1.234, 1234) %in% fix3_qn("1,234", lang = "de")))
  expect_true(all(c(120, 120000) %in% fix3_qn("0,125 und 120,000")))
  expect_true(1.2e6 %in% fix3_qn("1,2 millions d'euros"))
})

test_that("the whole run counts the value a thousand times too small as unverified", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines("The registry enrolled 120,000 participants across the region.", f)
  cl <- hr_mock_client(function(messages, params)
    '{"n":120,"n__quote":"The registry enrolled 120,000 participants"}')
  x <- gr_extract(f, gr_fields(n = gr_field("Participants", type = "integer")), client = cl)
  expect_identical(as.integer(x$table$n_unverified), 1L)
})

test_that("mil, mille and mila after a figure are a thousand", {
  expect_true(5000 %in% fix3_qn("5 mil pacientes"))
  expect_true(5000 %in% fix3_qn("5 mille personnes"))
  expect_true(5000 %in% fix3_qn("5 mila persone"))
  expect_true(harnessr:::scaled_after(" mil"))
  expect_false(identical(harnessr:::coerce_field("5 mil", gr_field("x", type = "integer")), 5L))
})

test_that("\"and\" between two whole numbers in words does not join them", {
  w <- harnessr:::word_numbers
  expect_identical(w("between one hundred and two hundred people"), c(100, 200))
  expect_identical(w("between one hundred thousand and two hundred thousand"), c(1e5, 2e5))
  expect_identical(w("between one thousand and two thousand"), c(1000, 2000))
  expect_identical(w("two dozen and three hundred"), c(24, 300))
  # Still one number each.
  expect_identical(w("two hundred and fifty thousand"), 250000)
  expect_identical(w("one thousand and two hundred"), 1200)
  expect_identical(w("one million and two thousand"), 1002000)
  expect_identical(w("one million and two hundred thousand"), 1200000)
  expect_identical(w("one hundred and twenty"), 120)
})

test_that("\"second\" after a tens word is read as the unit of time too", {
  w <- harnessr:::word_numbers
  expect_setequal(w("a thirty second rest"), c(30, 32))
  expect_setequal(w("a thirty-second hold"), c(30, 32))
  expect_setequal(w("a one hundred and twenty second walk"), c(120, 122))
  expect_identical(w("the twenty-second visit"), 22)
  expect_identical(w("the thirty third visit"), 33)
  expect_false(20 %in% w("on the twenty-second of May"))
})

test_that("a fall word excuses a sign only when it is said of the figure", {
  num <- gr_field("The difference", type = "number")
  turned <- function(v, s) harnessr:::sign_mismatch(v, s, num)
  for (s in c("In adults with lower back pain the mean difference was -0.41 points.",
              "With less than 5% missing data the mean difference was -0.41 points.",
              "In lower-income countries the mean difference was -0.41 points.",
              "Below the age of 65 the mean difference was -0.41 points.",
              "Weight loss trials gave a mean difference of -0.41 points.",
              "The mean difference was -0.41 (lower limit -0.60).",
              "HIV-negative adults had a mean difference of -0.41 points.",
              "In people with worse baseline scores the mean difference was -0.41 points.",
              "In adults with reduced kidney function the mean difference was -0.41.",
              "Loss to follow-up was low and the mean difference was -0.41.",
              "Scores fell to -0.41.", "Pain fell; the mean difference was -0.41.",
              "The mean difference was -0.41 points in lower back pain.",
              "Pain was lower with the drug (mean difference -0.41).")) {
    expect_true(turned(0.41, s), info = s)
    expect_false(turned(-0.41, s), info = s)
  }
  expect_true(turned(-0.41, "In lower back pain the mean difference was 0.41 points."))
  for (s in c("Scores fell by 0.41 points.", "Scores fell significantly, by 0.41 points.",
              "The drug reduced pain scores by an average of 0.41 points.",
              "There was a mean reduction in pain at one year of 0.41 points.",
              "The mean reduction from baseline was 0.41 points.", "Weight loss was 0.41 kg.",
              "Pain was lower in the treated group by 0.41 points.",
              "Pain was 0.41 points lower than with placebo.", "It gave a 0.41-point reduction.",
              "They lost 0.41 kg.", "Costs fell by $0.41 a day.",
              "Pain was lower with the drug (mean difference 0.41 points).",
              "There was a negative correlation with age (r = 0.41).",
              "Pain fell by 0.60 (95% CI 0.41 to 0.80).")) {
    expect_false(turned(-0.41, s), info = s)
    expect_false(turned(0.41, s), info = s)
  }
  expect_false(turned(0.41, "There was a mean reduction of -0.41 points."))
})

test_that("a sign dropped beside an unrelated fall word is caught in every caller", {
  expect_false(harnessr:::figure_guard(
    "In lower back pain the mean difference was -0.41 [study 1].",
    "In lower back pain the mean difference was 0.41 [study 1].")$ok)
  expect_true(harnessr:::figure_guard(
    "In lower back pain scores changed by -0.41 [study 1].",
    "In lower back pain scores fell by 0.41 [study 1].")$ok)
  expect_false(harnessr:::proposition_supported(
    "In lower back pain the mean change was 3.4 units.",
    "In lower back pain the mean change was -3.4 units."))
})
