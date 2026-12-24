test_that("a format change preserves the sign of a measurement", {
  sentence <- function(x) paste("The change was", x, "units.")
  for (pair in list(c("\u22123,5", "3.5"), c("-25%", "0.25"),
                    c("-20 thousand", "20000"), c("- 33.7", "33.7"),
                    c("-0.25", "25%"), c("-20000", "20 thousand"),
                    c("-1.345,75", "1345.75"), c("-1.2 \u00d7 10^-3", "0.0012"),
                    c("-\u200f\u0662\u0664\u066a", "0.24"))) {
    source <- sentence(pair[1])
    flipped <- sentence(pair[2])
    same <- sentence(paste0("-", pair[2]))
    expect_false(proposition_supported(flipped, source), info = source)
    expect_true(proposition_supported(same, source), info = source)
    expect_false(figure_guard(source, flipped)$ok, info = source)
    expect_true(figure_guard(source, same)$ok, info = source)
  }
  assay <- sentence("2.3\u22c510\u207b\u2074")
  expect_true(proposition_supported(assay, assay))
  expect_true(proposition_supported("Patients enrolled 45.", "Patients enrolled - 45."))
  expect_false(proposition_supported(sentence("36"), sentence("-36,8")))
  expect_true(proposition_supported(sentence("12 pc"), sentence("12 pc")))
})

test_that("proposition batches check decimal digits across scripts", {
  path <- tempfile(fileext = ".txt")
  on.exit(unlink(path))
  writeLines("The change was 3.4 units.", path)
  good <- "The change was \u0663\u066b\u0664 units."
  bad <- "The change was \u0663\u066b\u0665 units."
  reply <- as.character(jsonlite::toJSON(list(propositions = c(good, bad))))
  client <- hr_mock_client(function(messages, params) reply)
  spec <- gr_segment_spec("proposition", proposition_check = "drop")
  out <- suppressWarnings(gr_segment(path, spec, client = client))
  expect_equal(out$extra$propositions_dropped, 1)
  expect_true(any(grepl(good, out$chunks$text, fixed = TRUE)))
  expect_false(any(grepl(bad, out$chunks$text, fixed = TRUE)))
  expect_equal(fold_decimal_digits("\u0e53\U0001d7d2"), "34")
})

test_that("strict extraction checks the sign after percentage conversion", {
  path <- tempfile(fileext = ".txt")
  on.exit(unlink(path))
  writeLines("The change was -24%.", path)
  extract <- function(value) {
    reply <- sprintf('{"delta":%s,"delta__quote":"The change was -24%%."}', value)
    client <- hr_mock_client(function(messages, params) reply)
    fields <- gr_fields(delta = gr_field("Change", type = "number"))
    out <- suppressWarnings(gr_extract(path, fields, client = client,
                                       require_quote = TRUE, require_sign = TRUE))
    out$table$delta[1]
  }
  expect_equal(extract("-0.24"), -0.24)
  expect_true(is.na(extract("0.24")))
})
