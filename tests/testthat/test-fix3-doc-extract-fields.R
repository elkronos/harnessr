# A bound is not the value, a worded minus is a sign, and an array of
# different values is not one value.

test_that("a bound before or after a number is a miss, not the bare number", {
  cf <- harnessr:::coerce_field
  int <- gr_field("n", type = "integer")
  num <- gr_field("p", type = "number")
  for (s in c("<5", "< 5", ">100", ">=5", "≥5", "≤ 5", "±5", "+/-5",
              "at least 30", "At most 30", "up to 12", "more than 5", "fewer than 5",
              "less than 5", "over 100", "under 5", "5+", "5 or more", "5 or fewer")) {
    expect_null(cf(s, int), info = s)
    expect_null(cf(s, num), info = s)
    expect_true(harnessr:::unreadable_value(s), info = s)
  }
  expect_null(cf("< 0.001", num))
  # Still values: a plain number, a sign, an approximation, a word that only
  # ends like a comparison word.
  expect_identical(cf("n = 5", int), 5L)
  expect_identical(cf("+5", int), 5L)
  expect_identical(cf("about 1,200 people", int), 1200L)
  expect_identical(cf("~50", int), 50L)
  expect_identical(cf("turnover 5", int), 5L)
  expect_identical(cf("1.2e+3", num), 1200)
  expect_identical(unname(harnessr:::n_column(c("<5", "900 participants"))), c(NA, 900))
})

test_that("minus or negative before a number is its sign", {
  cf <- harnessr:::coerce_field
  int <- gr_field("n", type = "integer")
  expect_identical(cf("minus 5", int), -5L)
  expect_identical(cf("Negative 5 points", int), -5L)
  expect_identical(cf("a change of minus 0.4", gr_field("d", type = "number")), -0.4)
  expect_null(cf("minus -5", int))
  expect_null(cf("less than minus 5", int))
})

test_that("an array of different values is a miss that is reported", {
  cf <- harnessr:::coerce_field
  ur <- harnessr:::unreadable_value
  int <- gr_field("n", type = "integer")
  for (v in list(c(120, 118), list(120, 118), list(a = 120, b = 118), list(list(120, 118)))) {
    expect_null(cf(v, int))
    expect_true(ur(v))
  }
  expect_null(cf(list("a", "b"), gr_field("s", type = "string")))
  expect_true(ur(list("a", "b")))
  # One value given twice, or beside a missing one, is one value.
  expect_identical(cf(list(120, 120), int), 120L)
  expect_identical(cf(list(120, NA), int), 120L)
  expect_identical(cf(120, int), 120L)
  # Nothing at all is still not a value that could not be read.
  expect_false(ur(list()))
  expect_false(ur(list(list())))
})

test_that("gr_extract() reports a field given as an array instead of taking element one", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f))
  writeLines("We enrolled 120 in arm A and 118 in arm B.", f)
  fl <- gr_fields(n = gr_field("Participants", type = "integer"))
  cl <- hr_mock_client(function(messages, params) {
    '{"n":[120,118],"n__quote":"We enrolled 120 in arm A and 118 in arm B."}'
  })
  x <- suppressMessages(gr_extract(f, fl, client = cl))
  expect_true(is.na(x$table$n))
  expect_identical(x$table$unknown_fields, "n")
})

test_that("the categories of an enum given as 64-bit integers are their values", {
  dose <- gr_field("Dose arm", type = "enum", values = as_int64(c("10", "100000", "9007199254740993")))
  expect_identical(dose$values, c("10", "100000", "9007199254740993"))
  expect_identical(harnessr:::number_cells(as_int64(c(10, NA))), c("10", NA))
  cl <- hr_mock_client(function(m, p) '{"dose": "10", "dose__quote": "The dose was 10 mg daily."}')
  out <- quiet(gr_extract("The dose was 10 mg daily.", gr_fields(dose = dose), client = cl))
  expect_identical(out$table$dose, "10")
})
