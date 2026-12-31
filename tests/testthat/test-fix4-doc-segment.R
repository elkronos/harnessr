# Where a chunk says it came from, and the lexical vectors.

fix4_blocks_doc <- function(text, page, section, kind) {
  doc <- suppressMessages(gr_ingest(paste(text, collapse = "\n\n"), cache = FALSE))
  doc$blocks <- data.frame(text = text, page = page, section = section, kind = kind,
                           block_id = seq_along(text), stringsAsFactors = FALSE)
  doc$text <- paste(text, collapse = "\n\n")
  doc
}

fix4_md <- function(...) {
  f <- tempfile(fileext = ".md")
  writeLines(c(...), f)
  suppressMessages(gr_ingest(f, cache = FALSE))
}

test_that("a page chunk has a section only when its blocks agree on one", {
  say <- function(w) paste(sprintf("%s sentence %d says something of its own.", w, 1:8), collapse = " ")
  doc <- fix4_blocks_doc(c("Methods", say("Method"), "Results", say("Result"), "Costs", say("Cost")),
                         c(1L, 1L, 1L, 1L, 2L, 2L), rep(c("Methods", "Results", "Costs"), each = 2),
                         rep(c("heading", "body"), 3))
  seg <- function(cap) suppressMessages(gr_segment(doc, list(method = "page", max_tokens = cap)))$chunks
  whole <- seg(2000)
  expect_identical(whole$section, c(NA, "Costs"))
  expect_identical(whole$block_id, c(1L, 5L))
  parts <- seg(60)
  # Each part by what it holds.
  m <- grepl("Method", parts$text); r <- grepl("Result", parts$text)
  expect_true(any(r & !m))
  expect_identical(unique(parts$section[r & !m]), "Results")
  expect_true(all(parts$block_id[r & !m] >= 3L))
  expect_identical(unique(parts$section[m & !r]), "Methods")
  expect_true(all(is.na(parts$section[m & r])))
})

test_that("a repeated subheading is sent without another study's path", {
  doc <- fix4_md("# Two studies", "", "## Study 1", "", "### Participants", "", "Forty adults.", "",
                 "### Design", "", "Crossover.", "", "## Study 2", "", "### Participants", "",
                 "Ninety children.")
  path <- harnessr:::chunk_section_paths(doc$blocks, c("Participants", "Design", NA))
  expect_identical(path, c("Participants", "Two studies > Study 1 > Design", ""))
})

test_that("structural keeps a body line that differs from its heading by a number", {
  seg <- function(...) suppressMessages(
    gr_segment(fix4_md(...), list(method = "structural", max_tokens = 300)))$chunks$text
  expect_identical(seg("# 2023 Results", "", "2022 Results", "", "Sales rose by ten percent."),
                   "## 2023 Results\n\n2022 Results\n\nSales rose by ten percent.")
  expect_identical(seg("## 3.1 Methods", "", "We counted ships."),
                   "## 3.1 Methods\n\nWe counted ships.")
})

test_that("lexical_embed() gives the vectors it gave when it hashed each term in each text", {
  one <- function(tx, dim) {
    w <- harnessr:::lexical_terms(tx, min_chars = 3L)
    v <- numeric(dim)
    if (!length(w)) return(v)
    tf <- table(w)
    for (i in seq_along(tf)) {
      h <- strtoi(substr(harnessr:::gr_hash(names(tf)[i]), 1, 6), 16L)
      slot <- (h %% dim) + 1L
      v[slot] <- v[slot] + (1 + log(as.numeric(tf[i])))
    }
    n <- sqrt(sum(v^2))
    if (n > 0) v / n else v
  }
  words <- paste0(rep(c("quay", "cargo", "caf\u00e9", "gr\u00f6\u00dfe"), each = 60), 1:60)
  tx <- c(vapply(1:6, function(i) paste(rep(words[seq(i, 240, by = i)], length.out = 300),
                                        collapse = " "), ""),
          "", "a b", "\u4e2d\u6587\u6d4b\u8bd5 text")
  # Few slots, so terms share them and the order of the sum matters.
  for (dim in c(16L, 512L)) {
    expect_identical(harnessr:::lexical_embed(tx, dim),
                     t(vapply(tx, one, numeric(dim), dim = dim, USE.NAMES = FALSE)))
  }
  expect_identical(dim(harnessr:::lexical_embed(character(0))), c(0L, 512L))
})

test_that("siblings below a skipped heading level are not put under each other", {
  path <- function(text, section) harnessr:::chunk_section_paths(
    data.frame(text = text, kind = "heading", stringsAsFactors = FALSE), section)
  expect_identical(path(c("# Title", "### Alpha", "### Beta", "## Gamma", "#### Delta", "### Eps"),
                        c("Alpha", "Beta", "Gamma", "Delta", "Eps")),
                   c("Title > Alpha", "Title > Beta", "Title > Gamma", "Title > Gamma > Delta",
                     "Title > Gamma > Eps"))
  # A document that opens below the top level.
  expect_identical(path(c("### Alpha", "## Beta", "# Title"), c("Alpha", "Beta", "Title")),
                   c("Alpha", "Beta", "Title"))
})
