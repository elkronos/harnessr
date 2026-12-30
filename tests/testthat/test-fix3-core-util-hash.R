# hr_hash(): values that differ hash apart, and a value that needed no marker
# keeps the hash it had.

differ <- function(a, b) expect_false(identical(hr_hash(a), hr_hash(b)))

test_that("hr_hash() tells a missing string from the text NA", {
  differ(NA_character_, "NA")
  differ(c("a", NA), c("a", "NA"))
  differ(list(a = NA_character_), list(a = "NA"))
  differ(factor(NA_character_), factor("NA"))
  differ("\u0003NA", NA_character_)
  # Names too.
  differ(stats::setNames(1, NA_character_), c("NA" = 1))
  differ(stats::setNames(list(1), NA_character_), list("NA" = 1))
})

test_that("hr_hash() tells apart doubles that 15 digits do not", {
  differ(1e15, 1e15 + 1)
  differ(0.1 + 0.2, 0.3)
  differ(list(a = 0.30000000000000004), list(a = 0.3))
  differ(c(1, 2 / 3), c(1, 0.666666666666667))
  differ(complex(real = 0.1 + 0.2, imaginary = 1), complex(real = 0.3, imaginary = 1))
  expect_identical(hr_hash(0.1 + 0.2), hr_hash(0.30000000000000004))
  # Not finite, and missing, still hash, each apart.
  h <- vapply(list(NA_real_, NaN, Inf, -Inf), hr_hash, character(1))
  expect_false(anyDuplicated(h) > 0L)
})

test_that("hr_hash() tells an empty vector from an empty string", {
  differ(character(0), "")
  differ(list(a = character(0)), list(a = ""))
  differ(factor(character(0)), factor(""))
})

test_that("hr_hash() counts names, and no value can spell them", {
  differ(c(a = "x"), "[a]x")
  differ(c("a]x" = ""), c(a = "x]"))
  differ(c("a,b" = "x"), c("a" = "x", "b" = "x")[1])
  differ(stats::setNames(c("x", "y"), c("a,b", "c")), stats::setNames(c("x", "y"), c("a", "b,c")))
  differ(list("x", "y"), list(`1` = "x", `2` = "y"))
  differ(list(5), list(`1` = 5))
  differ(list("a=character:b" = "c"), list(a = "b=character:c"))
})

test_that("hr_hash() counts dimensions and factor levels", {
  differ(matrix(1:4, 2), matrix(1:4, 1))
  differ(matrix(1:6, 2), matrix(1:6, 3))
  differ(matrix(1:4, 2), 1:4)
  differ(array(1:8, c(2, 2, 2)), array(1:8, c(2, 4)))
  differ(factor(c("a", "b")), factor(c("a", "b"), levels = c("b", "a")))
  differ(factor("a", levels = c("a", "b")), factor("a"))
})

test_that("a value that needed no marker keeps its hash", {
  plain <- list(
    "x", c("a", "b"), 1L, 1:3, 1, 0.3, 0.05, 1e15, 1e-8, 2^53, -1.5, TRUE, NA, NA_real_,
    NA_integer_, NaN, Inf, integer(0), numeric(0), logical(0), NULL, list(), c(a = 1, b = 2),
    c(a = "x"), list(a = 1, b = list(c = "d", "e")), list("x", "y"),
    list(model = "m", temperature = 0.7, tools = list(list(name = "t", n = 2L))),
    "a\u0002b", function(x) x + 1
  )
  for (x in plain) expect_identical(hr_hash(x), hr_hash(x, exact = FALSE))
})

test_that("exact = FALSE gives the earlier serialisation, and gr_hash() is as it was", {
  expect_identical(hr_hash(NA_character_, exact = FALSE), hr_hash("NA", exact = FALSE))
  expect_identical(hr_hash(1e15, exact = FALSE), hr_hash(1e15 + 1, exact = FALSE))
  expect_identical(hr_hash(character(0), exact = FALSE), hr_hash("", exact = FALSE))
  expect_identical(hr_hash(matrix(1:4, 2), exact = FALSE), hr_hash(matrix(1:4, 1), exact = FALSE))
  expect_identical(hr_hash(list(5), exact = FALSE), hr_hash(list(`1` = 5), exact = FALSE))
  expect_identical(hr_hash(c(a = "x"), exact = FALSE), hr_hash("[a]x", exact = FALSE))
  expect_error(hr_hash(1, exact = NA), class = "gr_bad_setting")
  # The frozen key: these are the hashes it gave before the change.
  gr <- asNamespace("harnessr")$gr_hash
  expect_identical(gr(NA_character_), gr("NA"))
  expect_identical(gr(1e15), gr(1e15 + 1))
  expect_identical(gr(matrix(1:4, 2)), gr(matrix(1:4, 1)))
  expect_identical(gr(list(a = 1, b = "x")), "5085449168594c86")
})

test_that("hr_hash() is the same hash in every session for marked values", {
  expect_identical(hr_hash(list(a = NA_character_, b = 0.1 + 0.2, c = character(0))), "b764d4158ff16d7036f3a57e855fc2b7032e8662d6ef059ddd99e66c501888d9")
  expect_identical(hr_hash(list(a = 1, b = "x")), "b3fd7dc6a2430b1c04ea9130b7b95fada01f741dd5d6ba376a3c1dc2ce784eef")
})

test_that("hr_hash() counts the dimensions of a list", {
  shaped <- function(...) {
    x <- list(1, 2, 3, 4)
    dim(x) <- c(...)
    x
  }
  differ(shaped(2, 2), shaped(1, 4))
  differ(shaped(2, 2), shaped(4, 1))
  differ(matrix(list(), 0, 2), matrix(list(), 2, 0))
  expect_identical(hr_hash(shaped(2, 2)), hr_hash(shaped(2, 2)))
  # The earlier serialisation is as it was, and so is a data frame's.
  expect_identical(hr_hash(shaped(2, 2), exact = FALSE), hr_hash(shaped(1, 4), exact = FALSE))
  expect_identical(harnessr:::hash_parts(data.frame(x = 1:2))[1], "=<data.frame:1>")
})
