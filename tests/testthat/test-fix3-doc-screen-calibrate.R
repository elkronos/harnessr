# Third review round: the reference sheet round trip and repeated names.

fix3_screening <- function(document, decision = rep(c("include", "exclude"), length.out = length(document))) {
  tab <- data.frame(document = document, decision = decision, reason = "r",
                    stringsAsFactors = FALSE)
  structure(list(table = tab), class = "gr_screening")
}

fix3_fill <- function(path, value = "include") {
  d <- read_reference_csv(path, na.strings = "", colClasses = "character")
  d$human_decision <- value
  write_reference_csv(d, path)
  d
}

test_that("a reference sheet reads back when document names look like numbers", {
  sc <- fix3_screening(sprintf("%03d", 1:20))
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  suppressMessages(gr_reference(sc, n = 5, seed = 1, path = f))
  d <- fix3_fill(f, "exclude")
  expect_true(all(grepl("^0", d$document)))
  cal <- suppressWarnings(gr_calibrate(sc, f))
  expect_s3_class(cal, "gr_calibration")
  expect_equal(cal$n, 5L)
})

test_that("a document named NA is a name, and a typed NA answer is still unfilled", {
  sc <- fix3_screening(c("NA", "TRUE", "1e3", "b", "c", "d"),
                       decision = rep("exclude", 6))
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  suppressMessages(gr_reference(sc, n = Inf, seed = 1, path = f))
  d <- fix3_fill(f, "exclude")
  cal <- suppressWarnings(gr_calibrate(sc, f))
  expect_equal(cal$n, 6L)
  # "NA" typed as an answer was read as an empty cell before, and still is.
  d$human_decision[d$document == "b"] <- "NA"
  write_reference_csv(d, f)
  expect_warning(cal2 <- gr_calibrate(sc, f), class = "gr_reference_incomplete")
  expect_equal(cal2$n, 5L)
})

test_that("the numeric columns of a sheet are still read as numbers", {
  sc <- fix3_screening(sprintf("%03d", 1:20))
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  suppressMessages(gr_reference(sc, n = 5, seed = 1, path = f, blind = FALSE))
  fix3_fill(f, "exclude")
  ref <- read_reference(f)
  expect_type(ref$document, "character")
  expect_true(is.numeric(ref$frame_n))
  expect_equal(attr(ref, "frame_n"), 10L)
})

test_that("a screening table with a repeated document name is refused", {
  tab <- data.frame(document = c("a", "a", "b", "c"),
                    decision = c("include", "exclude", "exclude", "exclude"),
                    stringsAsFactors = FALSE)
  ref <- data.frame(document = c("a", "a", "b", "c"),
                    human_decision = c("include", "include", "exclude", "exclude"),
                    stringsAsFactors = FALSE)
  err <- expect_error(gr_calibrate(tab, ref), class = "gr_bad_screening")
  expect_match(conditionMessage(err), "'a'", fixed = TRUE)
  expect_error(gr_reference(tab, n = 2, seed = 1), class = "gr_bad_screening")
})

test_that("a repeat marked in duplicate_of is not a repeated name", {
  tab <- data.frame(document = c("a", "a", "b", "c"),
                    decision = c("include", "include", "exclude", "exclude"),
                    duplicate_of = c(NA, "a", NA, NA), stringsAsFactors = FALSE)
  ref <- data.frame(document = c("a", "b", "c"),
                    human_decision = c("include", "exclude", "exclude"),
                    stringsAsFactors = FALSE)
  cal <- suppressWarnings(gr_calibrate(tab, ref))
  expect_equal(cal$n, 3L)
})

test_that("an id shared by two rows is not used to match a reference row", {
  tab <- data.frame(document = c("a", "b", "c"), document_id = c("x", "x", "y"),
                    decision = c("include", "exclude", "exclude"), stringsAsFactors = FALSE)
  ref <- data.frame(document = c("renamed", "c"), document_id = c("x", "y"),
                    human_decision = c("include", "exclude"), stringsAsFactors = FALSE)
  expect_true(is.na(reference_rows(ref, tab)[1]))
  expect_error(gr_calibrate(tab, ref), class = "gr_reference_mismatch")
  ref2 <- data.frame(document = c("renamed"), document_id = "y",
                     human_decision = "exclude", stringsAsFactors = FALSE)
  expect_equal(reference_rows(ref2, tab), 3L)
})

test_that("gr_reference() does not write over a sheet a person has filled", {
  scr <- fix3_screening(paste0("d", 1:6, ".pdf"))
  path <- file.path(withr::local_tempdir(), "reference.csv")
  for (k in 1:2) for (blind in c(TRUE, FALSE)) {
    again <- function(...) {
      quiet(gr_reference(scr, n = 3, seed = 1, path = path, reviewers = k, blind = blind, ...))
    }
    again()
    expect_no_error(again())
    s <- read_reference_csv(path, colClasses = "character")
    s[[if (k == 1L) "human_decision" else "human_decision_2"]][1] <- "include"
    utils::write.csv(s, path, row.names = FALSE, na = "")
    expect_error(again(), "reference.csv", class = "gr_bad_setting")
    again(overwrite = TRUE)
    expect_no_error(again())
  }
})

test_that("reviewer names in a sheet read from a file stay as written", {
  path <- file.path(withr::local_tempdir(), "long.csv")
  for (who in list(c("T", "F"), c("01", "02"))) {
    long <- data.frame(document = rep(c("a.pdf", "b.pdf"), 2), reviewer = rep(who, each = 2),
                       human_decision = c("include", "exclude"), stringsAsFactors = FALSE)
    utils::write.csv(long, path, row.names = FALSE)
    expect_identical(read_reference(path)$reviewer, long$reviewer)
    expect_identical(names(gr_reference_consensus(path)), names(gr_reference_consensus(long)))
  }
})

test_that("the message for a sheet names the columns it has", {
  # The message follows hr_options(verbose), which CI sets off.
  old <- hr_options(verbose = TRUE)
  on.exit(hr_options(old), add = TRUE)
  scr <- data.frame(document = paste0("d", 1:4), decision = "exclude", reason = "r",
                    stringsAsFactors = FALSE)
  dir <- withr::local_tempdir()
  said <- function(k) {
    path <- file.path(dir, paste0("sheet", k, ".csv"))
    text <- paste(testthat::capture_messages(gr_reference(scr, n = 2, seed = 1, of = "excluded",
                                                          path = path, reviewers = k)), collapse = "")
    named <- unique(gsub("`", "", regmatches(text, gregexpr("`[^`]+`", text))[[1]]))
    expect_true(all(named %in% names(read_reference_csv(path))), label = text)
    named
  }
  expect_identical(said(1), "human_decision")
  expect_identical(said(2), c("human_decision_1", "human_decision_2", "consensus"))
})
