# The source in these tests is the extracted document, including its block breaks.
interval_doc <- function(text, ext = ".txt") {
  path <- tempfile(fileext = ext)
  on.exit(unlink(path), add = TRUE)
  writeBin(charToRaw(enc2utf8(text)), path)
  gr_ingest(path, gr_ingest_spec(clean = "none", min_chars = 1L, ocr = "never"), cache = FALSE)
}

interval_run <- function(doc, cap, overlap) {
  old <- hr_options(tokenizer = "heuristic")
  on.exit(hr_options(old), add = TRUE)
  spec <- gr_segment_spec("paragraph", max_tokens = cap, overlap_tokens = overlap)
  result <- harnessr:::source_chunks(doc, spec)
  expect_s3_class(result$chunks, "gr_chunks")
  expect_identical(result$chunks$chunks, gr_segment(doc, spec)$chunks)
  expect_identical(result$chunks$spec, spec)
  expect_length(result$intervals, nrow(result$chunks$chunks))
  original <- charToRaw(enc2utf8(doc$text))
  last <- 0L
  for (i in seq_along(result$intervals)) {
    ranges <- result$intervals[[i]]
    view <- charToRaw(enc2utf8(result$chunks$chunks$text[i]))
    stopifnot(is.data.frame(ranges), nrow(ranges) > 0L,
              identical(names(ranges), c("view_first", "view_last", "first", "last", "overlap")),
              all(vapply(ranges[1:4], is.integer, logical(1))), is.logical(ranges$overlap),
              !anyNA(ranges), all(ranges$view_first <= ranges$view_last),
              all(ranges$view_first > c(0L, head(ranges$view_last, -1L))),
              all(ranges$first > c(0L, head(ranges$last, -1L))),
              all(ranges$overlap == (ranges$last <= last)),
              all(ranges$overlap | ranges$first > last))
    for (j in seq_len(nrow(ranges))) {
      pos <- ranges$first[j]:ranges$last[j]
      stopifnot(identical(view[ranges$view_first[j]:ranges$view_last[j]], original[pos]))
      if (ranges$overlap[j]) {
        prior <- result$intervals[[i - 1L]]
        from <- findInterval(pos, prior$first)
        stopifnot(all(from > 0L), all(pos <= prior$last[from]))
      }
    }
    last <- max(ranges$last)
  }
  result
}

# Project the start of every literal occurrence in a view using only its map.
interval_hits <- function(result, literal) {
  do.call(rbind, lapply(seq_along(result$intervals), function(i) {
    text <- result$chunks$chunks$text[i]
    m <- gregexpr(literal, text, fixed = TRUE, useBytes = TRUE)[[1L]]
    pos <- as.integer(m[m > 0L])
    if (!length(pos)) return(NULL)
    spans <- result$intervals[[i]]
    k <- findInterval(pos, spans$view_first)
    stopifnot(all(k > 0L), all(pos + nchar(literal, "bytes") - 1L <= spans$view_last[k]))
    data.frame(chunk = i, first = spans$first[k] + pos - spans$view_first[k],
               overlap = spans$overlap[k])
  }))
}

test_that("two equal quotes after different accents keep distinct UTF-8 byte offsets", {
  quote <- "The total was 42."
  doc <- interval_doc(paste("Caf\u00e9.", quote, "Cafe\u0301.", quote, sep = "\n\n"))
  x <- interval_run(doc, 256L, 0L)
  hits <- interval_hits(x, quote)
  expect_identical(hits, data.frame(chunk = c(1L, 1L), first = c(9L, 37L), overlap = FALSE))
  expect_identical(x$intervals, interval_run(doc, 256L, 0L)$intervals)
})

test_that("an exact paragraph break survives the boundary between overlap and new text", {
  quote <- "The total was 42."
  doc <- interval_doc(paste("First we counted the entries in a local copy of the draft.", quote,
                            "Then we counted the entries in the corrected copy of the draft.", quote,
                            "We sent the results back to the editor before lunch.", sep = "\n\n"), ".md")
  x <- interval_run(doc, 32L, 10L)
  expect_identical(interval_hits(x, quote),
                   data.frame(chunk = 1:4, first = c(61L, 61L, 145L, 145L),
                              overlap = c(FALSE, TRUE, FALSE, TRUE)))
  covered <- vapply(x$intervals, function(s) sum(s$view_last - s$view_first + 1L), integer(1))
  expect_identical(covered, nchar(x$chunks$chunks$text, "bytes"))
})

test_that("repeated long blocks and normalized spaces never move a number", {
  for (sep in c("  ", "\n\n", "\u2003", "\u2009")) {
    doc <- interval_doc(paste(rep("Caf\u00e9 alpha   beta revenue  45.2    aabb", 75L),
                              collapse = sep), ".md")
    expected <- as.integer(gregexpr("45.2", doc$text, fixed = TRUE, useBytes = TRUE)[[1L]])
    for (overlap in c(0L, 8L, 20L)) {
      x <- interval_run(doc, 32L, overlap)
      hits <- interval_hits(x, "45.2")
      expect_identical(hits$first[!hits$overlap], expected)
      expect_true(all(hits$first %in% expected))
    }
  }
})

test_that("a separator the packer changes or invents has no source location", {
  doc <- interval_doc(strrep("city\tname  ", 100L))
  x <- interval_run(doc, 32L, 8L)
  spaces <- gregexpr(" ", x$chunks$chunks$text[1], fixed = TRUE)[[1L]]
  rows <- x$intervals[[1L]]
  expect_gt(spaces[1L], 0L)
  expect_true(all(spaces > rows$view_last[findInterval(spaces, rows$view_first)]))
  # Sentences without intervening whitespace acquire a space when joined.
  doc <- interval_doc(strrep("\u5929\u6c14\u3002", 80L))
  x <- interval_run(doc, 32L, 8L)
  hits <- interval_hits(x, "\u5929")
  expect_identical(hits$first[!hits$overlap],
                   seq.int(1L, by = 9L, length.out = 80L))
})

test_that("word splits, line packing and Markdown tables keep the original provenance", {
  cases <- c(strrep("\u4eba\U0001f600", 120L),
             paste(sprintf("Row %d with a value", 1:60), collapse = "\n"),
             paste("# Title", "", "| City | Count |", "|------|-------|",
                   "| Perth | 42 |", "| York | 15 |", sep = "\n"))
  for (text in cases) {
    doc <- interval_doc(text, ".md")
    x <- interval_run(doc, 32L, 12L)
    expect_true(all(x$chunks$chunks$tokens <= 32L))
  }
  expect_true(any(!is.na(x$chunks$chunks$table_rows)))
})

test_that("unsupported packing and inconsistent extracted text do not produce locations", {
  old <- hr_options(tokenizer = "heuristic")
  on.exit(hr_options(old), add = TRUE)
  doc <- interval_doc("One passage.\n\nAnother.")
  for (spec in list(gr_segment_spec("sentence"), gr_segment_spec(packing = "balanced"),
                    gr_segment_spec(min_tokens = 10L), gr_segment_spec(table_packing = "grouped"))) {
    expect_error(harnessr:::source_chunks(doc, spec), class = "gr_bad_setting")
  }
  doc$text <- sub("One", "New", doc$text)
  expect_error(harnessr:::source_chunks(doc, gr_segment_spec()), class = "gr_source_unmapped")
})

test_that("an unchanged view retains indentation and trailing Unicode whitespace", {
  doc <- interval_doc("    Some indented text\n    and more.\u2003")
  x <- interval_run(doc, 64L, 0L)
  expect_identical(x$chunks$chunks$text, doc$text)
  size <- nchar(doc$text, "bytes")
  expect_identical(x$intervals[[1L]], data.frame(view_first = 1L, view_last = size,
                                                first = 1L, last = size, overlap = FALSE))
})

test_that("reformatting a carried separator cannot give it a source location", {
  doc <- interval_doc(paste0(strrep("a", 100L), " B", strrep(" c", 6L), " ", strrep("d", 150L)))
  x <- interval_run(doc, 32L, 21L)
  # The space at byte 101 becomes a paragraph break, then a space again
  # when the tail is copied. The latter space came from the packer.
  expect_match(x$chunks$chunks$text[3L], "a\n\nB", fixed = TRUE)
  expect_match(x$chunks$chunks$text[4L], "a B", fixed = TRUE)
  for (j in 3:4) {
    s <- x$intervals[[j]]
    expect_false(any(s$first <= 101L & s$last >= 101L))
  }
})

test_that("source packing uses the local heuristic and never dispatches a replacement segmenter", {
  local_registries()
  hr_options(tokenizer = "heuristic")
  doc <- interval_doc("One paragraph.\n\nAnother paragraph.")
  spec <- gr_segment_spec()
  mock <- hr_mock_client(function(...) "unused")
  gr_register_segmenter("paragraph", function(doc, spec, client, trace) {
    hr_call(mock, "Replacement invoked.")
    stop("Unexpected segmenter")
  })
  result <- harnessr:::source_chunks(doc, spec)
  expect_identical(result$chunks$chunks$text, doc$text)
  expect_length(mock$calls(), 0L)
  hr_options(tokenizer = "words")
  expect_error(harnessr:::source_chunks(doc, spec), class = "gr_bad_setting")
})
