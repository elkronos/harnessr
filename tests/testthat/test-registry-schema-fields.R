# test-registry-schema-fields.R: the evidence basis, confidence, `who` and
# `tighten_only` fields of hr_param(), and hr_validate(loosen = FALSE).

test_that("old parameters keep working, with who = 'user' and no tighten_only", {
  p <- hr_param("top_k", "integer", default = 6L, min = 1, max = 100,
                evidence = list(status = "untested", source = "chosen by hand"))
  expect_identical(p$who, "user")
  expect_null(p$tighten_only)
  expect_identical(hr_validate(hr_schema(p), list(top_k = 8))$top_k, 8L)
})

test_that("evidence takes an optional basis and confidence, and reads one from the status", {
  ev <- list(status = "cited", source = "common practice",
             basis = "inferred", confidence = "low")
  p <- hr_param("x", "number", default = 0.5, evidence = ev)
  expect_identical(p$evidence$basis, "inferred")
  expect_identical(harnessr:::evidence_basis(p$evidence), "inferred")
  expect_identical(harnessr:::evidence_basis(list(status = "measured", source = "a")), "tested")
  expect_identical(harnessr:::evidence_basis(list(status = "cited", source = "a")), "inferred")
  expect_identical(harnessr:::evidence_basis(list(status = "untested", source = "a")), "guess")
  expect_identical(harnessr:::evidence_basis(NULL), NA_character_)
  expect_error(hr_param("x", "number", evidence = list(status = "cited", source = "a",
                                                        basis = "proven")),
               class = "gr_bad_setting")
  expect_error(hr_param("x", "number", evidence = list(status = "cited", source = "a",
                                                        confidence = "certain")),
               class = "gr_bad_setting")
})

test_that("who and tighten_only are checked", {
  expect_identical(hr_param("x", "integer", who = "locked")$who, "locked")
  expect_error(hr_param("x", "integer", who = "anyone"), class = "gr_bad_setting")
  expect_error(hr_param("x", "integer", tighten_only = "down"), class = "gr_bad_setting")
  expect_error(hr_param("x", "string", default = "a", tighten_only = "lower"),
               class = "gr_bad_setting")
})

test_that("with loosen = FALSE a tighten-only value may move only the safe way", {
  s <- hr_schema(
    hr_param("max_usd", "number", default = 3, min = 0, tighten_only = "lower"),
    hr_param("mask", "boolean", default = TRUE, tighten_only = "higher"),
    hr_param("steps", "integer", default = 100L, min = 1))
  expect_identical(hr_validate(s, list(max_usd = 1), loosen = FALSE)$max_usd, 1)
  expect_error(hr_validate(s, list(max_usd = 5), loosen = FALSE), class = "hr_loosened")
  expect_error(hr_validate(s, list(mask = FALSE), loosen = FALSE), class = "hr_loosened")
  # A parameter without tighten_only, and the default itself, are fine.
  expect_identical(hr_validate(s, list(steps = 500L, max_usd = 3), loosen = FALSE)$steps, 500L)
  # The default rule lets a user loosen.
  expect_identical(hr_validate(s, list(max_usd = 5))$max_usd, 5)
})
