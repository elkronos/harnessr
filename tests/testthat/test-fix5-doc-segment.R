# A numbered heading from an extractor that does not say which blocks are
# headings.

test_that("a numbered heading is printed once when no block is marked a heading", {
  local_registries()
  body <- "Pain fell by a third in the treated arm."
  seg <- function(text, section, ...) {
    out <- data.frame(text = c(text, body), section = section, ..., stringsAsFactors = FALSE)
    gr_register_extractor("fix5_ext", "fix5x", function(path, opts) out)
    f <- withr::local_tempfile(fileext = ".fix5x")
    writeLines("x", f)
    suppressMessages(gr_segment(gr_ingest(f, cache = FALSE), "structural"))$chunks$text
  }
  once <- function(section) paste0("## ", section, "\n\n", body)
  twice <- function(text, section) paste0("## ", section, "\n\n", text, "\n\n", body)
  expect_identical(seg("1. Methods", "Methods"), once("Methods"))
  expect_identical(seg("3.2 Results", "Results"), once("Results"))
  expect_identical(seg("Results", "3.2 Results"), once("3.2 Results"))
  expect_identical(seg("Results", "Results"), once("Results"))
  # A year or another number is text the label does not hold.
  expect_identical(seg("2022 Results", "2023 Results"), twice("2022 Results", "2023 Results"))
  expect_identical(seg("2022 Results", "Results"), twice("2022 Results", "Results"))
  # An extractor that marks headings is taken at its word.
  expect_identical(seg("3.2 Results", "Results", kind = c("heading", "body")), once("Results"))
  marked <- seg(c("Methods", "1. Methods"), "Methods", kind = c("heading", "body", "body"))
  expect_identical(marked, twice("1. Methods", "Methods"))
})

# A table of 13 rows, one block each, whose chunks open with rows of the last.
fix5_drugs <- function(...) {
  rows <- sprintf("drug%d | %d mg", 1:13, 1:13)
  b <- data.frame(text = c("Doses follow.", rows, "All doses were given by mouth."), page = 1L,
                  section = NA_character_, block_id = 1:15,
                  table_id = c(NA, rep(1L, 13), NA), table_rows = c(NA, as.character(1:13), NA),
                  stringsAsFactors = FALSE)
  spec <- gr_segment_spec("paragraph", max_tokens = 50, overlap_tokens = 20, ...)
  list(blocks = b, chunks = paragraph_chunks(b, spec)$chunks)
}

test_that("a chunk's table rows count the rows it opens with as overlap", {
  for (packing in c("greedy", "balanced")) {
    d <- fix5_drugs(packing = packing)$chunks
    expect_gt(nrow(d), 2L)
    held <- lapply(regmatches(d$text, gregexpr("(?<=drug)[0-9]+", d$text, perl = TRUE)), as.integer)
    want <- vapply(held, function(h) if (length(h)) rows_label(min(h), max(h)) else NA_character_, "")
    # At least one chunk opens with a row the chunk before it holds.
    expect_true(any(mapply(function(a, b) length(intersect(a, b)) > 0L, held[-1], held[-length(held)])))
    expect_identical(d$table_rows, want, label = packing)
    expect_identical(d$table_id, ifelse(is.na(want), NA_integer_, 1L))
  }
  # Runts merged into the chunk before, or the first into the second.
  u <- fix5_drugs()$blocks$text
  for (balanced in c(FALSE, TRUE)) {
    span <- pack_units(u, 50, 20, 25, balanced = balanced, runt_forward = TRUE)$span
    expect_identical(span$opens[1], 1L)
    expect_true(all(span$opens <= span$first))
  }
})

test_that("overlap keeps the line breaks of the rows it is taken from", {
  got <- fix5_drugs()
  body <- paste(got$blocks$text, collapse = "\n\n")
  # Each chunk, its overlap included, stands in the document as written.
  for (x in got$chunks$text) expect_true(grepl(x, body, fixed = TRUE), label = x)
  list_text <- "- first item here\n- second item here\n- third item here"
  expect_identical(tail_by_tokens(list_text, 13), "- second item here\n- third item here")
  # Sentences too, with their own spacing, and a letter that is not ASCII.
  text <- "One is here. Two is \u00e9t\u00e9.\n\n  Three is there. "
  tail <- tail_by_tokens(text, hr_count_tokens("Two is \u00e9t\u00e9.\n\n  Three is there."))
  expect_identical(tail, "Two is \u00e9t\u00e9.\n\n  Three is there.")
  # Never over what was asked for, with a tokenizer that counts spaces too.
  withr::defer(hr_set_tokenizer("heuristic"))
  hr_set_tokenizer("chars")
  for (n in 1:12) for (x in c(list_text, text)) expect_lte(hr_count_tokens(tail_by_tokens(x, n)), n)
})

test_that("overlap is cut whole from text that ends in a no-break or ideographic space", {
  en <- "She left early. She wrote \u201cwe met here today.\u201d"
  zh <- paste0(strrep("\u4eca\u5929\u5929\u6c14\u5f88\u597d", 4), "\u3002")
  for (end in c(" \u00a0", " \u3000", "\u00a0", "\u3000", " \u00a0 \u3000 ")) {
    for (x in c(en, zh, paste(zh, zh))) {
      for (n in 1:40) {
        tail <- tail_by_tokens(paste0(x, end), n)
        expect_true(validUTF8(tail))
        expect_true(grepl(tail, paste0(x, end), fixed = TRUE) || !nzchar(tail))
        expect_lte(hr_count_tokens(tail), n)
      }
    }
    # The blank end changes nothing in what is carried.
    n <- hr_count_tokens(en) - 1L
    expect_identical(tail_by_tokens(paste0(en, end), n), "She wrote \u201cwe met here today.\u201d")
  }
  expect_identical(tail_by_tokens(strrep("\u00a0 ", 40), 2), "")

  f <- withr::local_tempfile(fileext = ".txt")
  para <- paste0("Paragraph ", 1:12, " is short. The pupils read it aloud in class and then ",
                 "they wrote \u201cwe met here today.\u201d \u00a0")
  writeLines(enc2utf8(paste(para, collapse = "\n\n")), f, useBytes = TRUE)
  doc <- suppressMessages(gr_ingest(f, gr_ingest_spec(clean = "none"), cache = FALSE))
  over <- list("40" = 10, "60" = 6)
  for (cap in c(40, 60)) {
    spec <- gr_segment_spec("paragraph", max_tokens = cap, overlap_tokens = over[[as.character(cap)]])
    ch <- suppressMessages(gr_segment(doc, spec))$chunks
    expect_true(all(validUTF8(ch$text)))
    expect_false(any(grepl("^[[:space:]\u00a0]*[\"\u201d]", ch$text)))
  }
})

test_that("the recursive segmenter's overlap puts no space inside a word or number", {
  filler <- paste(sprintf("Group %d kept a diary for the whole of the trial period", 1:12), collapse = ". ")
  txt <- paste0(filler, ". The mean score was 45.2 points at follow-up. ", filler, ".")
  cut <- function(txt, ...) {
    suppressMessages(gr_segment(gr_ingest(txt, gr_ingest_spec(min_chars = 1, clean = "")),
                                list(method = "recursive", overlap_tokens = 8, ...)))$chunks$text
  }
  a <- cut(txt, max_tokens = 48, separators = c("\n\n", "\n", ".", " "))
  expect_gt(length(a), 2L)
  expect_true(any(grepl("mean score was 45.2 points at follow-up", a, fixed = TRUE)))
  # Every chunk is text the document holds, the overlap included.
  held <- function(chunks, txt) vapply(chunks, function(x) grepl(trimws(x), txt, fixed = TRUE), logical(1))
  expect_true(all(held(a, txt)))
  url <- paste0("https://example.org/", paste(rep("abcdefghij", 60), collapse = "/"))
  long <- paste(filler, url, filler)
  b <- cut(long, max_tokens = 48, separators = c("\n\n", "\n", " ", ""))
  expect_true(all(held(b, long)))
  d <- cut(long, max_tokens = 48)
  expect_true(all(held(d, long)))
  # The overlap is still there, and still apart from the word after it.
  words <- paste(rep(c("delta", "alpha", "gamma"), 60), collapse = " ")
  w <- cut(words, max_tokens = 32)
  expect_true(all(unlist(strsplit(trimws(w), " ", fixed = TRUE)) %in% c("delta", "alpha", "gamma")))
  expect_gt(sum(lengths(strsplit(trimws(w), " ", fixed = TRUE))), 180L)
  for (packing in c("greedy", "balanced")) {
    e <- cut(txt, max_tokens = 48, packing = packing, separators = c(".", " "))
    expect_true(all(held(e, txt)), label = packing)
  }
})

test_that("a heading too long for the cap is shortened in each chunk and kept whole once", {
  heading <- paste("Results of the second stage of the long running trial of the new treatment in the",
                   "northern and southern regions during the winter and the following spring season")
  body <- paste(sprintf("Site %d enrolled %d people.", 1:20, 30 + 1:20), collapse = " ")
  f <- tempfile(fileext = ".md")
  on.exit(unlink(f, expand = FALSE))
  writeLines(c(paste("#", heading), "", body), f)
  d <- suppressMessages(gr_segment(f, list(method = "structural", max_tokens = 48)))
  tx <- d$chunks$text
  expect_null(d$extra$cap_enforced)
  expect_true(all(d$chunks$tokens <= 48))
  has_body <- grepl("enrolled", tx)
  expect_true(all(startsWith(tx[has_body], "## Results of")))
  expect_identical(sum(!has_body), 1L)
  expect_identical(sum(grepl(heading, tx, fixed = TRUE)), 1L)
  for (i in 1:20) expect_true(any(grepl(sprintf("Site %d enrolled %d people.", i, 30 + i), tx, fixed = TRUE)))
  expect_identical(unique(d$chunks$section), heading)
  # A heading that leaves room is repeated whole, as before.
  wide <- suppressMessages(gr_segment(f, list(method = "structural", max_tokens = 100)))$chunks$text
  expect_true(all(startsWith(wide, paste0("## ", heading, "\n\n"))))
})
