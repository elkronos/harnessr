# hard_split() packed words on the sum of their own counts. The default
# tokenizer rounds every word up, so a text with no sentence ends came out in
# pieces at under a third of the cap.

no_stop_lines <- function(n = 60L) {
  paste(sprintf("Item %d: total cost of the order was %d dollars and it shipped on day %d",
                seq_len(n), 99L + seq_len(n), rep_len(1:28, n)), collapse = "\n")
}

test_that("hard_split fills pieces of a text with no sentence ends", {
  txt <- no_stop_lines()
  expect_length(harnessr:::sentences_of(txt), 1L)
  for (cap in c(64L, 200L, 1200L)) {
    p <- harnessr:::hard_split(txt, cap)
    tk <- hr_count_tokens(p)
    expect_true(all(tk <= cap))
    # Every piece but the last is close to full.
    expect_true(all(utils::head(tk, -1L) >= 0.8 * cap))
    expect_lte(length(p), ceiling(hr_count_tokens(txt) / (0.8 * cap)))
    # No word is lost, added or moved.
    expect_identical(harnessr:::words_of(paste(p, collapse = " ")), harnessr:::words_of(txt))
  }
})

test_that("hard_split keeps the earlier packing reachable with pack = 'sum'", {
  txt <- no_stop_lines()
  old <- harnessr:::hard_split(txt, 200L, pack = "sum")
  new <- harnessr:::hard_split(txt, 200L)
  expect_gt(length(old), 2L * length(new))
  expect_true(all(hr_count_tokens(old) <= 200L))
  expect_identical(harnessr:::words_of(paste(old, collapse = " ")), harnessr:::words_of(txt))
  expect_error(harnessr:::hard_split(txt, 200L, pack = "other"))
})

test_that("hard_split packs sentences by the joined count and keeps them whole", {
  s <- sprintf("Sentence number %d says a few plain words about the order.", 1:80)
  txt <- paste(s, collapse = " ")
  p <- harnessr:::hard_split(txt, 200L)
  tk <- hr_count_tokens(p)
  expect_true(all(tk <= 200L))
  expect_lte(length(p), length(harnessr:::hard_split(txt, 200L, pack = "sum")))
  # Each piece ends at a sentence end, and no piece could take the next sentence.
  expect_true(all(grepl("[.]$", p)))
  first_next <- vapply(strsplit(p[-1L], "(?<=[.]) ", perl = TRUE), `[`, "", 1L)
  expect_true(all(hr_count_tokens(paste(utils::head(p, -1L), first_next)) > 200L))
  expect_identical(paste(p, collapse = " "), txt)
})

test_that("hard_split still cuts a word over the cap down to characters", {
  blob <- paste(rep("A1b2C3d4", 200L), collapse = "")
  txt <- paste(no_stop_lines(10L), blob, no_stop_lines(10L))
  p <- harnessr:::hard_split(txt, 64L)
  expect_true(all(hr_count_tokens(p) <= 64L))
  expect_identical(gsub("[[:space:]]", "", paste(p, collapse = "")), gsub("[[:space:]]", "", txt))
  s <- paste("See the attached file.", "The attachment was", blob, "and nothing else.")
  q <- harnessr:::hard_split(s, 64L)
  expect_true(all(hr_count_tokens(q) <= 64L))
  expect_identical(gsub("[[:space:]]", "", paste(q, collapse = "")), gsub("[[:space:]]", "", s))
})

test_that("hard_split holds the cap under a tokenizer that counts the joiners", {
  old <- hr_tokenizer()
  on.exit(hr_set_tokenizer(old), add = TRUE)
  hr_set_tokenizer("chars")
  txt <- no_stop_lines(40L)
  p <- harnessr:::hard_split(txt, 100L)
  tk <- hr_count_tokens(p)
  expect_true(all(tk <= 100L))
  expect_true(all(utils::head(tk, -1L) >= 80L))
})

test_that("gr_segment by page makes no more chunks than needed for a page of list lines", {
  txt <- no_stop_lines()
  doc <- gr_ingest(txt)
  doc$blocks$page <- 1L
  ch <- gr_segment(doc, gr_segment_spec(method = "page", max_tokens = 200L))$chunks
  expect_true(all(ch$tokens <= 200L))
  expect_lte(nrow(ch), ceiling(hr_count_tokens(txt) / 160))
  expect_true(all(ch$page == 1L))
  expect_identical(harnessr:::words_of(paste(ch$text, collapse = " ")), harnessr:::words_of(txt))
})

# Pieces that fill the cap left no room for the overlap tail, so the overlap
# asked for was dropped between the pieces of a block over the cap.
shared_words <- function(text) {
  w <- lapply(text, harnessr:::words_of)
  vapply(seq_along(w)[-1L], function(i) {
    a <- w[[i - 1L]]; b <- w[[i]]
    k <- min(length(a), length(b))
    while (k > 0L && !identical(utils::tail(a, k), utils::head(b, k))) k <- k - 1L
    k
  }, integer(1))
}

test_that("a block over the cap keeps the overlap between its pieces", {
  doc <- gr_ingest(no_stop_lines())
  spec <- gr_segment_spec(method = "paragraph", max_tokens = 200L, overlap_tokens = 30L)
  ch <- gr_segment(doc, spec)$chunks
  expect_gt(nrow(ch), 2L)
  expect_true(all(ch$tokens <= 200L))
  # Each chunk after the first opens with the end of the chunk before it.
  sh <- shared_words(ch$text)
  expect_true(all(sh >= 10L))
  expect_true(all(hr_count_tokens(vapply(seq_along(sh), function(i) {
    paste(utils::head(harnessr:::words_of(ch$text[i + 1L]), sh[i]), collapse = " ")
  }, "")) <= 30L))

  # Sentence text: the overlap is one whole sentence at every boundary.
  s <- paste(sprintf("Sentence number %d says a few plain words about the order.", 1:120),
             collapse = " ")
  cs <- gr_segment(gr_ingest(s), spec)$chunks
  expect_true(all(cs$tokens <= 200L))
  expect_true(all(shared_words(cs$text) == 11L))
  expect_true(all(grepl("^Sentence number", cs$text)))
})

test_that("pack_units cuts at the cap with no overlap, and overlap_room = FALSE is the earlier cut", {
  txt <- no_stop_lines()
  p0 <- harnessr:::pack_units(txt, 200L, joiner = " ")$text
  expect_identical(p0, harnessr:::hard_split(txt, 200L))
  old <- harnessr:::pack_units(txt, 200L, overlap_tokens = 30L, joiner = " ",
                               overlap_room = FALSE)$text
  expect_true(all(hr_count_tokens(old) <= 200L))
  expect_true(any(shared_words(old) == 0L))
  new <- harnessr:::pack_units(txt, 200L, overlap_tokens = 30L, joiner = " ")$text
  expect_true(all(hr_count_tokens(new) <= 200L))
  expect_true(all(shared_words(new) >= 10L))
  # An overlap near the cap still leaves pieces of at least half the cap.
  big <- harnessr:::pack_units(txt, 200L, overlap_tokens = 190L, joiner = " ")$text
  expect_true(all(hr_count_tokens(big) <= 200L))
  expect_lte(length(big), 2L * ceiling(hr_count_tokens(txt) / 80))
})

test_that("a block of short table rows keeps its line breaks when the rows fit", {
  rows <- sprintf("record %03d amount %03d", 1:50, 51:100)
  pieces <- hard_split(paste(rows, collapse = "\n"), 100)
  expect_gt(length(pieces), 1L)
  expect_identical(unlist(strsplit(pieces, "\n", fixed = TRUE)), rows)
  expect_true(all(hr_count_tokens(pieces) <= 100))
})

test_that("balanced cuts do not overflow when tokens times chunks pass the integer range", {
  # The share of the total each cut aims at is a product of the two.
  utk <- rep(100000L, 1000L)
  expect_no_warning(ends <- harnessr:::balanced_nearest_ends(utk, 50L))
  expect_identical(ends, 1:50 * 20L)
  expect_identical(harnessr:::balanced_nearest_ends(rep(10L, 1000L), 50L), ends)
  # So does the sum of the units' counts.
  expect_no_warning(ends <- harnessr:::balanced_min_max_ends(rep(1000000000L, 4L), 2L))
  expect_identical(ends, c(2L, 4L))
})
