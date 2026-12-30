# The exact scorer folds case the same way in every locale. tolower() alone
# lowers A-Z only in a C locale on Linux, so an accented answer scored wrong
# there and right in a UTF-8 session.

# What tolower() does in a C locale on Linux: A-Z and nothing else.
ascii_lower <- function(x) chartr(paste(LETTERS, collapse = ""), paste(letters, collapse = ""), x)

test_that("the case map lowers accented, Greek and Cyrillic letters without tolower()", {
  up <- c("ZÜRICH", "ÉCOLE", "ΑΘΗΝΑ", "ЖУК",
          "ŁÓDŹ", "PLAIN")
  low <- c("zürich", "école", "αθηνα", "жук",
           "łódź", "plain")
  got <- case_map_lower(up)
  expect_identical(got, low)
  expect_identical(ascii_lower(got), low)
  expect_identical(fold_answer_case(up), low)
  expect_identical(nchar(.hr_case_map$upper), nchar(.hr_case_map$lower))
  expect_false(anyDuplicated(utf8ToInt(.hr_case_map$upper)) > 0L)
})

test_that("fold_answer_case keeps NA, empty input, names and unlabelled UTF-8 bytes", {
  expect_identical(fold_answer_case(c("A", NA)), c("a", NA))
  expect_identical(fold_answer_case(character(0)), character(0))
  expect_identical(fold_answer_case(c(k = "ÄB")), c(k = "äb"))
  raw_u <- rawToChar(as.raw(c(0x5a, 0xc3, 0x9c)))   # "ZÜ" with no encoding label
  expect_identical(charToRaw(fold_answer_case(raw_u)), as.raw(c(0x7a, 0xc3, 0xbc)))
  bad <- rawToChar(as.raw(c(0x41, 0xe9)))
  expect_no_error(case_map_lower(bad))
})

test_that("the exact scorer matches an answer that differs only in the case of an accented letter", {
  sc <- hr_scorer_exact()
  res <- sc$fn("q", " ZÜRICH \t HB ", "zürich hb")
  expect_true(res$correct)
  expect_identical(res$outcome, "zürich hb")
  expect_true(sc$fn("q", "МОСКВА", "москва")$correct)
  expect_false(hr_scorer_exact(normalise = FALSE)$fn("q", "ZÜRICH", "zürich")$correct)
  res <- sc$fn("q", " not_in_Document ", "x")
  expect_identical(res$failure_kind, "not_in_document")
})

test_that("the exact scorer gives the same result in a C locale", {
  skip_on_cran()
  skip_on_os("windows")
  # The build under test, which is on disk unless it was only loaded from source.
  path <- getNamespaceInfo("harnessr", "path")
  skip_if(!file.exists(file.path(path, "Meta", "package.rds")), "harnessr is not installed")
  load <- sprintf("suppressMessages(library(harnessr, lib.loc = %s))", deparse(dirname(path)))
  code <- c(load,
    "u <- intToUtf8(c(90, 220, 82, 73, 67, 72)); l <- intToUtf8(c(122, 252, 114, 105, 99, 104))",
    "r <- hr_scorer_exact()$fn('q', u, l)",
    "cat('RESULT', isTRUE(r$correct), paste(as.integer(charToRaw(r$outcome)), collapse = ','), '\\n')")
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines(code, f)
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(f)),
                                  stdout = TRUE, stderr = FALSE, env = c("LC_ALL=C", "LANG=C")))
  line <- grep("^RESULT", out, value = TRUE)
  skip_if(!length(line), "the subprocess could not load the package")
  expect_identical(trimws(line), "RESULT TRUE 122,195,188,114,105,99,104")
})

test_that("a scorer that gives two different values of one field breaks its contract", {
  score <- function(res) {
    harnessr:::score_output(hr_scorer(function(item, output, label) res, "mine"), "i", "o", "l", "item i")
  }
  expect_error(score(list(correct = TRUE, correct = FALSE)), "`correct` more than once",
               class = "hr_bad_scorer")
  expect_error(score(list(correct = FALSE, failure_kind = "wrong", failure_kind = "parse_failure")),
               class = "hr_bad_scorer")
  expect_true(score(list(correct = TRUE, outcome = "a", correct = TRUE))$correct)
})
