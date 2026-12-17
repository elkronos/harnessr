test_that("a hyphen joined to a word is not read as a minus sign", {
  cf <- harnessr:::coerce_field
  int <- gr_field("n", type = "integer")
  num <- gr_field("x", type = "number")
  for (s in c("COVID-19", "Week-12", "pre-2010", "stage-3", "IL-6", "Week\u201312",
              "COVID\u201019", "\u7b2c-3")) {
    expect_null(cf(s, int), info = s)
    expect_null(cf(s, num), info = s)
  }
  # A word that ends in a combining mark is still a word: a decomposed accent,
  # a Thai vowel sign, a Devanagari vowel sign.
  for (s in c("Zoe\u0308-19", "\u0e42\u0e04\u0e27\u0e34-19", "\u0915\u094b\u0935\u093f-19",
              "Zoe\u0308\u201319")) {
    expect_null(cf(s, int), info = s)
    expect_null(cf(s, num), info = s)
  }
  expect_null(cf("HR-0.2", num))
  expect_null(cf("type-2e-3", num))
  expect_null(harnessr:::numeric_token("COVID-19"))
  # A value the model gave and nothing could read, not a field left out.
  expect_true(harnessr:::unreadable_value(list("COVID-19")))
})

test_that("a sign that stands apart from a word is still a sign", {
  cf <- harnessr:::coerce_field
  int <- gr_field("n", type = "integer")
  num <- gr_field("x", type = "number")
  expect_identical(cf("-19", int), -19L)
  expect_identical(cf("about -3 points", int), -3L)
  expect_identical(cf("(-3)", int), -3L)
  expect_identical(cf("change=-3", int), -3L)
  expect_identical(cf("d = -0.35", num), -0.35)
  expect_identical(cf("\u2212120", int), -120L)
  expect_identical(cf("HR \u22120.2", num), -0.2)
  # A true minus sign is never a hyphen, joined to a word or not.
  expect_identical(cf("HR\u22120.2", num), -0.2)
  expect_identical(cf("1.2e-3", num), 1.2e-3)
  # A minus sign that opens an exponent is part of the number.
  expect_identical(cf("1.2e\u22123", num), 1.2e-3)
  expect_identical(cf("3.5E\u221210", num), 3.5e-10)
  expect_identical(cf("\u22121.2e\u22123", num), -1.2e-3)
  expect_identical(cf("Zoe\u0308\u22120.2", num), -0.2)
  expect_null(cf("1.2e\u22123", int))
  expect_identical(cf("COVID 19", int), 19L)
  expect_identical(cf("+5", int), 5L)
  expect_null(cf("10-12", int))
})

test_that("a sample-size column does not read a joined hyphen as a minus", {
  nc <- harnessr:::n_column
  expect_identical(nc(c("COVID-19", "-5", "900 participants")), c(NA, -5, 900))
})

test_that("gr_extract reports a hyphenated name in an integer field as unreadable", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines("Patients with COVID-19 were enrolled. Follow-up was at Week-12.", f)
  fl <- gr_fields(n = gr_field("Participants", type = "integer"),
                  wk = gr_field("Follow-up week", type = "integer"))
  calls <- 0L
  cl <- hr_mock_client(function(messages, params) {
    calls <<- calls + 1L
    paste0('{"n":"COVID-19","wk":"Week-12",',
           '"n__quote":"Patients with COVID-19 were enrolled.",',
           '"wk__quote":"Follow-up was at Week-12."}')
  })
  x <- suppressWarnings(suppressMessages(gr_extract(f, fl, client = cl)))
  expect_true(is.na(x$table$n))
  expect_true(is.na(x$table$wk))
  expect_match(x$table$unknown_fields, "n")
  expect_match(x$table$unknown_fields, "wk")
  expect_false(any(x$evidence$verified %in% TRUE & x$evidence$field %in% c("n", "wk")))
  expect_identical(calls, 1L)
})

test_that("gr_extract reads a number whose exponent has a true minus sign", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines(enc2utf8("The rate constant was 1.2e\u22123 per second."), f, useBytes = TRUE)
  fl <- gr_fields(k = gr_field("Rate constant", type = "number"))
  cl <- hr_mock_client(function(messages, params) {
    enc2utf8(paste0('{"k":"1.2e\u22123",',
                    '"k__quote":"The rate constant was 1.2e\u22123 per second."}'))
  })
  x <- suppressWarnings(suppressMessages(gr_extract(f, fl, client = cl)))
  expect_equal(x$table$k, 1.2e-3)
  expect_false(grepl("k", x$table$unknown_fields %||% "") %in% TRUE)
})
