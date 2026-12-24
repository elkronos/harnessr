# Label sheets as a spreadsheet leaves them, and what the audit report marks
# and prints.

qa_items <- function(id = c("a", "b")) {
  data.frame(id = id, document = c("d1", "d2"), question = "How many?")
}
sheet_lines <- function(kind, items) {
  p <- tempfile(fileext = ".csv")
  on.exit(unlink(c(p, sub("[.]csv$", "_instructions.txt", p))))
  gr_label_sheet(kind, items, path = p)
  readLines(p)
}
read_lines <- function(lines, kind = "qa", ...) {
  p <- tempfile(fileext = ".csv")
  on.exit(unlink(p))
  writeLines(lines, p)
  gr_read_labels(p, kind, ...)
}

test_that("an empty column with no name is left out", {
  pairs <- data.frame(item_id = c("a", "b"), candidate_a = "x", candidate_b = "y")
  for (kind in c("qa", "pairwise")) {
    lines <- sheet_lines(kind, if (kind == "qa") qa_items() else pairs)
    plain <- read_lines(lines, kind)
    for (extra in c(",", ",,")) {
      got <- read_lines(paste0(lines, extra), kind)
      expect_identical(names(got), names(plain))
      expect_identical(got$item_id, plain$item_id)
    }
  }
  # As a data frame too.
  d <- gr_label_sheet("qa", qa_items())
  d[["blank"]] <- NA_character_
  names(d)[ncol(d)] <- ""
  expect_identical(gr_read_labels(d, "qa")$item_id, c("a", "b"))
})

test_that("a column with text and no name is an error that names it", {
  lines <- sheet_lines("qa", qa_items())
  n <- ncol(utils::read.csv(text = lines))
  expect_error(read_lines(paste0(lines, c(",", ",checked twice", ","))),
               sprintf("Column %d of", n + 1L), class = "gr_bad_labels")
  got <- read_lines(paste0(lines, c(",second_look", ",checked twice", ",")))
  expect_true("second_look" %in% names(got))
})

test_that("a sheet separated by semicolons says so", {
  lines <- gsub(",", ";", sheet_lines("qa", qa_items()), fixed = TRUE)
  expect_error(read_lines(lines), "semicolons", class = "gr_bad_labels")
  err <- expect_error(read_lines(c("a,b", "1,2")), class = "gr_bad_labels")
  expect_no_match(conditionMessage(err), "semicolon")
})

test_that("a numeric item id is written in full", {
  ids <- function(v) gr_label_sheet("qa", qa_items(v))$item_id
  expect_identical(ids(c(99999, 100000)), c("99999", "100000"))
  expect_identical(ids(c(1e15, 1)), c("1000000000000000", "1"))
  expect_identical(ids(c(3L, 100000L)), c("3", "100000"))
  expect_identical(ids(c("1e+05", "x")), c("1e+05", "x"))

  items <- qa_items(c(100000, 200000))
  lines <- sheet_lines("qa", items)
  expect_identical(read_lines(lines, items = items)$item_id, c("100000", "200000"))
  # Typed as integers, or read into R as numbers first.
  expect_identical(read_lines(lines, items = qa_items(c(100000L, 200000L)))$item_id,
                   c("100000", "200000"))
  d <- utils::read.csv(text = lines)
  expect_type(d$item_id, "integer")
  d$item_id <- as.numeric(d$item_id)
  expect_identical(gr_read_labels(d, "qa", items = items)$item_id, c("100000", "200000"))
})

report_page <- function(...) {
  p <- tempfile(fileext = ".html")
  on.exit(unlink(p))
  suppressMessages(gr_audit_report(p, open = FALSE, ...))
  paste(readLines(p, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

# The text just before the mark, and what is marked, for a quote of a text.
marked <- function(text, quote) {
  chunks <- suppressMessages(gr_segment(gr_ingest(text),
                                        list(method = "paragraph", max_tokens = 600)))
  cl <- hr_mock_client(function(m, p) {
    if (grepl("You extract evidence", m[[1]]$content, fixed = TRUE)) quote else "An answer."
  })
  a <- suppressWarnings(suppressMessages(gr_read(chunks, "Q?", cl, "skim")))
  expect_true(all(a$evidence$verified), info = quote)
  html <- report_page(answer = a)
  m <- regmatches(html, gregexpr("(?s)[^<>]{0,9}<mark>.*?</mark>", html, perl = TRUE))[[1]]
  m
}

test_that("the report marks the passage the check found", {
  expect_identical(marked("Fever rose by 14% in adults. Later, fever rose by 4% in adults.",
                          "4% in adults"), " rose by <mark>4% in adults</mark>")
  expect_identical(marked("Reported by covid19 units. The 19 units closed.", "19 units"),
                   "its. The <mark>19 units</mark>")
  expect_identical(marked("Noninferior results came first. Inferior results came next.",
                          "inferior results"), "e first. <mark>Inferior results</mark>")
  # Where the first place it stands is the right one, as before.
  expect_identical(marked("We saw 9 cases here. We saw 9 cases there.", "9 cases"),
                   "We saw <mark>9 cases</mark>")
  expect_match(marked("Spaced\n\n   text   with a\nwrapped line and 12\u2009500 people.",
                      "wrapped line and 12 500 people"),
               "<mark>wrapped line and 12.500 people</mark>", perl = TRUE)
  span <- function(quote, text) harnessr:::quote_span(quote, harnessr:::normalised_with_map(text))
  expect_identical(span("two  words", "  \n one two\n  words "), c(9L, 19L))
  expect_null(span("9 cases", "19 cases"))
  expect_null(span("a", ""))
  expect_null(span("a", "  "))
})

test_that("a report table prints a number in full", {
  cells <- function(v) {
    h <- harnessr:::html_table(data.frame(x = v))
    gsub("<[^>]+>", "", regmatches(h, gregexpr("<td>.*?</td>", h, perl = TRUE)) |> unlist())
  }
  expect_identical(cells(c(100000, 0.00001, 2500000, 0.5, -100000, 0, 0.1 + 0.2)),
                   c("100000", "0.00001", "2500000", "0.5", "-100000", "0", "0.3"))
  expect_identical(cells(c(1e20, 3e-9)), c("1e+20", "3e-09"))
  expect_identical(cells(c(100000L, 7L)), c("100000", "7"))
  expect_identical(cells(c("1e+05", "a")), c("1e+05", "a"))
  expect_identical(cells(c(1, NA)), c("1", "&mdash;"))
  old <- options(OutDec = ",")
  on.exit(options(old))
  expect_identical(cells(0.5), "0.5")
})

test_that("a failed request's address is masked before its error is cut short", {
  chunks <- suppressMessages(gr_segment(
    gr_ingest(strrep("We enrolled 120 people here. ", 3)),
    list(method = "paragraph", max_tokens = 600)))
  # At 158 the cut at 200 characters falls inside the password, before the "@".
  for (pad in c(100, 158)) {
    cl <- hr_mock_client(function(m, p) stop(paste0(
      strrep("x", pad), " could not reach https://user:not-a-real-pass@proxy.example.org/v1")))
    a <- suppressWarnings(suppressMessages(gr_read(chunks, "Q?", cl, "skim")))
    a$partial <- FALSE
    page <- report_page(answer = a)
    expect_match(page, "first error: xxx", fixed = TRUE)
    expect_no_match(page, "not-a-real", fixed = TRUE)
    expect_no_match(page, "user:", fixed = TRUE)
  }
})
