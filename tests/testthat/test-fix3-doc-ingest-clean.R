# test-fix3-doc-ingest-clean.R
#
# Seven faults in the built-in cleaners: a hanging hyphen joined to "and", a
# soft hyphen left as a split word, checklist answers and speaker labels
# taken for running heads, "[12]" and "page 14" cut out of the text, an
# ascii_only that depended on the platform, a page lookup that took time in
# proportion to the square of the blocks, and a caption's second line left
# behind.

f3_clean <- function(x, steps, opts = list()) as.character(gr_clean(x, steps, opts))

# ---------------------------------------------------------------------------
# hyphenation
# ---------------------------------------------------------------------------

test_that("a hyphen left hanging before a joining word keeps its hyphen", {
  x <- paste0("Outcomes were measured pre-\nand post-intervention in both arms. Short-\n",
              "and long-term effects differed. First-\nor second-line therapy was allowed.")
  # Before: "preand post-intervention", "Shortand long-term", "Firstor".
  expect_identical(f3_clean(x, "hyphenation"), paste0(
    "Outcomes were measured pre- and post-intervention in both arms. Short- ",
    "and long-term effects differed. First- or second-line therapy was allowed."))
  d <- quiet(gr_ingest("Outcomes were measured pre-\nand post-intervention in both arms."))
  expect_true(span_match("measured pre- and post-intervention", d$text)$verified)

  # "to" counts only before a word with a hyphen of its own.
  expect_identical(rejoin_hyphenated("in low-\nto middle-income countries"),
                   "in low- to middle-income countries")
  expect_identical(rejoin_hyphenated("the pota-\nto crop"), "the potato crop")
  # A split word that only starts like a joining word is still joined.
  expect_identical(rejoin_hyphenated("the hus-\nandry of mito-\nchondria"),
                   "the husandry of mitochondria")
  expect_identical(rejoin_hyphenated("an err-\nor. Next"), "an error. Next")
  expect_identical(rejoin_hyphenated("drug-\nvs. placebo-treated"), "drug- vs. placebo-treated")
  # A compound the document writes whole keeps its hyphen and gains no space.
  expect_identical(rejoin_hyphenated("x-y plots. The x-\ny plane"), "x-y plots. The x-y plane")
  # Text set in capitals.
  expect_identical(rejoin_hyphenated("PRE-\nAND POST-INTERVENTION SCORES WERE TAKEN"),
                   "PRE- AND POST-INTERVENTION SCORES WERE TAKEN")
  expect_identical(rejoin_hyphenated("THE PARTY IS LIA-\nBLE FOR ALL DAMAGES"),
                   "THE PARTY IS LIABLE FOR ALL DAMAGES")
})

test_that("a word broken at a soft hyphen is rejoined", {
  d <- quiet(gr_ingest("The intact mito\u00ad\nchondria were counted in 40 samples."))
  # Before: "The intact mito\nchondria were counted in 40 samples."
  expect_identical(d$text, "The intact mitochondria were counted in 40 samples.")
  expect_true(span_match("The intact mitochondria were counted", d$text)$verified)
  expect_identical(rejoin_hyphenated("Mito\u00ad \r\n  Chondria and soft\u00adhyphen"),
                   "MitoChondria and soft\u00adhyphen")
})

test_that("a soft hyphen beside a number is the hyphen the page shows", {
  sh <- "\u00ad"
  clean <- function(...) f3_clean(paste0(...), "control_chars")
  expect_identical(clean("was ", sh, "0.41 (95% CI ", sh, ".60 to ", sh, "0.22)"),
                   "was -0.41 (95% CI -.60 to -0.22)")
  expect_identical(clean("aged 12", sh, "15 years, a 12", sh, "week trial, COVID", sh, "19"),
                   "aged 12-15 years, a 12-week trial, COVID-19")
  expect_identical(clean("was ", sh, " 0.41, saved ", sh, "$5"), "was - 0.41, saved -$5")
  expect_identical(clean("aged 12", sh, "\n15 years"), "aged 12-\n15 years")
  # Inside a word it is still no part of the word.
  expect_identical(clean("the inter", sh, "vention in 120 people", sh), "the intervention in 120 people")
  expect_identical(clean("the inter", sh, " 5"), "the inter 5")
  d <- quiet(gr_ingest(paste0("The difference was ", sh, "0.41. Aged 12", sh, "15 years.")))
  expect_identical(d$text, "The difference was -0.41. Aged 12-15 years.")
  num <- gr_field("The difference", type = "number")
  expect_false(harnessr:::quote_backs_value(0.41, "was 0.41", d$text, num))
  expect_false(harnessr:::quote_backs_value(1215, "aged 1215 years", d$text, num))
})

# ---------------------------------------------------------------------------
# headers_footers
# ---------------------------------------------------------------------------

test_that("headers_footers without pages keeps checklist answers and speaker labels", {
  qa <- c("Was randomisation described?\nYes", "Was allocation concealed?\nYes",
          "Were participants blinded?\nNo", "Were outcome assessors blinded?\nYes",
          "Was attrition reported?\nNo", "Was the analysis intention to treat?\nYes")
  # Before: the four "Yes" lines went and the two "No" lines stayed.
  expect_identical(f3_clean(qa, "headers_footers"), qa)
  tr <- c("Interviewer:\nHow did you find the programme?", "Participant 3:\nIt was hard at first.",
          "Interviewer:\nWhat changed?", "Participant 3:\nI got support from the nurse.",
          "Interviewer:\nWould you recommend it?", "Participant 3:\nYes, to anyone.")
  # Before: every speaker label went.
  expect_identical(f3_clean(tr, "headers_footers"), tr)

  f <- withr::local_tempfile(fileext = ".txt")
  writeLines(paste(c(qa, tr), collapse = "\n\n"), f)
  d <- quiet(gr_ingest(f, gr_ingest_spec(clean = "scan"), cache = FALSE))
  expect_identical(lengths(regmatches(d$text, gregexpr("\nYes", d$text, fixed = TRUE))), 5L)
  expect_identical(lengths(regmatches(d$text, gregexpr("Interviewer:", d$text, fixed = TRUE))), 3L)

  # Long turns put the labels a page apart; a line that ends in a colon stays.
  long <- vapply(1:4, function(i) paste(c("Participant 3:", sprintf(
    "Line %d of answer %d goes on.", 1:20, i)), collapse = "\n"), "")
  expect_identical(f3_clean(long, "headers_footers"), long)

  # A head that recurs a page apart still goes.
  pages <- vapply(1:4, function(i) paste(c("Journal of Trials 2020", sprintf(
    "Line %d of page %d runs on here.", 1:20, i)), collapse = "\n"), "")
  expect_false(any(grepl("Journal of Trials", f3_clean(pages, "headers_footers"), fixed = TRUE)))
  expect_identical(f3_clean(pages, "headers_footers", list(header_min_gap = 30L)), pages)

  # header_min_gap = 0 is the rule as it was.
  old <- list(header_min_gap = 0L)
  expect_false(any(grepl("Yes", f3_clean(qa, "headers_footers", old), fixed = TRUE)))
  expect_false(any(grepl("Interviewer", f3_clean(tr, "headers_footers", old), fixed = TRUE)))
  expect_warning(out <- f3_clean(qa, "headers_footers", list(header_min_gap = "far")),
                 class = "gr_bad_setting")
  expect_identical(out, qa)
})

# ---------------------------------------------------------------------------
# page_numbers
# ---------------------------------------------------------------------------

test_that("page_numbers keeps a citation, a list label and a wrapped 'page 14'", {
  x <- paste0("Earlier trials found no effect\n[12]\nbut later trials did\n[13]\n",
              "and the details are given on\npage 14\nof the supplement.\n\nReferences\n\n",
              "[12]\nSmith J. A trial. Lancet 2019.\n\n[13]\nJones K. Another trial. BMJ 2020.")
  d <- quiet(gr_ingest(x))
  # Before: no "[12]", no "[13]" and no "page 14" in the text.
  expect_identical(lengths(regmatches(d$text, gregexpr("[12]", d$text, fixed = TRUE))), 2L)
  expect_identical(lengths(regmatches(d$text, gregexpr("[13]", d$text, fixed = TRUE))), 2L)
  expect_match(d$text, "given on\npage 14\nof the supplement", fixed = TRUE)
  expect_identical(attr(gr_clean("a\n[12]\nb", "page_numbers"),
                        "gr_clean_log")$page_numbers$chars_removed, 0L)

  # What is a page number still goes.
  expect_identical(f3_clean(c("Body one.\n\n[12]", "[3]", "Text.\nPage 4", "- 12 -",
                              "Running title\nPage 4 of 9\nBody", "see\nPage 4\nbelow",
                              "Ends here.\np. 7"), "page_numbers"),
                   c("Body one.\n\n", "", "Text.\n", "", "Running title\n\nBody",
                     "see\n\nbelow", "Ends here.\n"))
  # With pages known, "[n]" goes only at the top or bottom of its page.
  expect_identical(f3_clean(c("[1]", "Body", "[2]", "Body", "[3]"), "page_numbers",
                            list(.pages = c(1L, 1L, 1L, 1L, 1L))),
                   c("", "Body", "[2]", "Body", ""))

  # page_number_lines = "always" is the rule as it was.
  old <- list(page_number_lines = "always")
  expect_identical(f3_clean(c("a\n[12]\nb", "on\npage 14\nof", "[2]\nSmith J."),
                            "page_numbers", old), c("a\n\nb", "on\n\nof", "\nSmith J."))
  expect_warning(out <- f3_clean("a\n[12]\nb", "page_numbers", list(page_number_lines = "x")),
                 class = "gr_bad_setting")
  expect_identical(out, "a\n[12]\nb")
})

test_that("page_numbers finds the edges of each page once, not once per block", {
  # The same answers as before the lookup was kept.
  blocks <- c("1.", "Body\n2.", "", "3.", "4.", "Body", "5.", "6.")
  pages <- c(1L, 1L, 1L, 1L, 2L, 2L, NA, 3L)
  expect_identical(f3_clean(blocks, "page_numbers", list(.pages = pages)),
                   c("", "Body\n2.", "", "", "", "Body", "5.", ""))
  expect_null(page_edge_lines("1.", list()))
  expect_null(page_edge_lines("1.", list(.blocks = "1.", .pages = NA, .index = 1L)))
  expect_identical(page_edge_lines(c("a", "", "b"),
                                   list(.blocks = "a\n\nb", .pages = 1L, .index = 1L)),
                   c(1L, 3L))

  skip_on_cran()
  time <- function(n) {
    blk <- rep(paste0("1. First item in a list of findings that the report enumerates.\n2.\n",
                      "Second finding continues here."), n)
    pg <- rep(seq_len(n / 10), each = 10)
    min(vapply(1:2, function(i) {
      system.time(gr_clean(blk, "page_numbers", opts = list(.pages = pg)))[["elapsed"]]
    }, numeric(1)))
  }
  # Before: 4,000 blocks took 2.2 s, eleven times what 1,000 took.
  small <- time(1000)
  expect_lt(time(4000), max(8 * small, 1))
})

# ---------------------------------------------------------------------------
# ascii_only
# ---------------------------------------------------------------------------

test_that("ascii_only drops accents the same way whatever else the block holds", {
  # Before, on macOS: "Caf'e Z\"urich" and "Caf  Z rich (   office)".
  expect_identical(f3_clean(c("Caf\u00e9 Z\u00fcrich",
                              "Caf\u00e9 Z\u00fcrich (\u5317\u4eac office)"), "ascii_only"),
                   c("Cafe Zurich", "Cafe Zurich (   office)"))
  expect_identical(f3_clean(paste0("Stra\u00dfe \u201c\u0153uvre\u201d \u2013 ",
                                   "na\u00efve\u2026 \ufb01ne e\u0301"), "ascii_only"),
                   "Strasse \"oeuvre\" - naive... fine e")
  expect_identical(f3_clean("plain ASCII, 12.5%", "ascii_only"), "plain ASCII, 12.5%")
})

# ---------------------------------------------------------------------------
# captions
# ---------------------------------------------------------------------------

test_that("captions takes the lines a caption wraps onto", {
  cap <- paste0("Results are below.\n\nTable 2. Baseline characteristics of the\n",
                "participants, by treatment arm (n = 240)\n\nAge 54 53")
  # Before: "participants, by treatment arm (n = 240)" stayed as a paragraph.
  expect_identical(f3_clean(cap, "captions"), "Results are below.\n\n\n\n\nAge 54 53")
  expect_identical(f3_clean(cap, "captions", list(caption_wrapped = "keep")),
                   "Results are below.\n\n\nparticipants, by treatment arm (n = 240)\n\nAge 54 53")
  # A row of the table, a new sentence and a finished caption are left.
  expect_identical(f3_clean("Table 2 Baseline characteristics\nAge 54 53\nmale 3 4", "captions"),
                   "\nAge 54 53\nmale 3 4")
  expect_identical(f3_clean("Figure 1. Flow of participants.\nall of them were adults.",
                            "captions"), "\nall of them were adults.")
  # At most three lines after the label's line.
  long <- paste(c("Figure 3: Survival in the", rep("treated and untreated arms and", 4)),
                collapse = "\n")
  expect_identical(f3_clean(long, "captions"), "\n\n\n\ntreated and untreated arms and")
  # A second caption after a wrapped one is still a caption.
  expect_identical(f3_clean("Table 1. Ages of the\nparticipants\nTable 2. Doses", "captions"),
                   "\n\n")
  expect_warning(out <- f3_clean(cap, "captions", list(caption_wrapped = "some")),
                 class = "gr_bad_setting")
  expect_identical(out, "Results are below.\n\n\n\n\nAge 54 53")
})

test_that("captions keeps a sentence about a table or figure numbered by chapter", {
  body <- c("Table 3.2 shows that mortality fell by 40%.", "Figure 4.1 presents the flow of 120 patients.",
            "Table 12.3.1 shows the rest.", "Table 3-2 shows the doses.", "Table 3 shows that it fell.")
  expect_identical(as.character(gr_clean(body, steps = "captions")), body)
  captions <- c("Table 3.2 Baseline characteristics", "Table 3.2. Baseline characteristics",
                "Table 3.2: baseline", "Table 3.2", "Figure 4-1. flow", "Table 2. baseline", "Table 2a. dose")
  expect_identical(as.character(gr_clean(captions, steps = "captions")), rep("", length(captions)))
})

test_that("running-head options past the integer range are read as very large ones", {
  pages <- vapply(1:4, function(i) paste(c("Journal of Trials 2020", sprintf(
    "Line %d of page %d runs on here.", 1:20, i)), collapse = "\n"), "")
  go <- function(...) f3_clean(pages, "headers_footers", list(...))
  expect_no_warning(got <- list(go(header_max_chars = 3e9), go(header_min_repeats = 3e9), go(header_min_gap = 3e9)))
  expect_false(any(grepl("Journal of Trials", got[[1]], fixed = TRUE)))
  expect_identical(got[[2]], pages)
  expect_identical(got[[3]], pages)
  # A number written as text is that number.
  expect_identical(go(header_min_gap = "30", header_max_chars = "80", header_min_repeats = "3"), pages)
})

test_that("urls takes the address and leaves the sentence around it", {
  got <- function(x) f3_clean(x, "urls")
  expect_identical(got("The registry (https://x.org/a) lists 482 patients."),
                   "The registry () lists 482 patients.")
  expect_identical(got("See (https://x.org/a), then go. Visit www.nasa.gov."),
                   "See (), then go. Visit .")
  expect_identical(got("He wrote \"https://x.org/a?b=1&c=2\" and <https://x.org/d>; no more"),
                   "He wrote \"\" and <>; no more")
  # Whole: brackets the address opened, accents, a query, a fragment.
  expect_identical(got("a https://en.x.org/wiki/Speed_(film)_(1994) b"), "a  b")
  expect_identical(got("a (https://x.org/S_(film)). b"), "a (). b")
  expect_identical(got("a https://x.org/caf\u00e9/x.html?q[]=1,2#top b"), "a  b")
  expect_identical(got("a HTTP://X.org/(((( b"), "a (((( b")
  # Chinese, Japanese and Korean put no space after an address.
  ja <- "\u60a3\u8005482\u4eba\u304c\u53c2\u52a0\u3057\u305f\u3002\u6b21\u306e\u6587\u3002"
  expect_identical(got(paste0("\u767b\u9332\u306fhttps://x.org/a\u3002", ja)),
                   paste0("\u767b\u9332\u306f\u3002", ja))
  expect_identical(got(paste0("https://x.org/a", ja)), ja)
  expect_identical(got("\uff08https://x.org/a\uff09\ub4f1\ub85d"), "\uff08\uff09\ub4f1\ub85d")
  # A host in those letters.
  expect_identical(got("a https://\u65e5\u672c\u8a9e.jp/b c"), "a  c")
})

test_that("references, page numbers and captions are found in text with Windows line ends", {
  crlf <- function(x) gsub("\n", "\r\n", x, fixed = TRUE)
  same <- function(x, steps, opts = list()) {
    want <- f3_clean(x, steps, opts)
    expect_false(identical(want, x))
    expect_identical(f3_clean(crlf(x), steps, opts), crlf(want))
  }
  same("Body text of the paper.\nMore of it.\n\n## References ##\n1. Smith 2020.\n", "references")
  same("Body text of the paper.\nMore of it.\n\nReferences\n1. Smith 2020.\n", "references")
  same("It fell.\nPage 4\nNext page.\n- 5 -\nMore.\n[12]\n\nEnd.\npage 3 of 9\nLast.", "page_numbers")
  same("It fell.\n12.\nMore.", "page_numbers", list(page_number_stop = "always"))
  same("It fell.\nTable 2\nMore.\n\nFigure 3: Flow of the\nparticipants\nMore.", "captions")
  # A line the sentence before runs on into is kept, whatever the line ends.
  x <- crlf("the details are given on\npage 14\nof the supplement")
  expect_identical(f3_clean(x, "page_numbers"), x)
})

test_that("a header setting that cannot be read warns and uses its default", {
  body <- unlist(lapply(1:4, function(i) c("Journal X", paste("Text of part", letters[i]), "")))
  x <- paste(body, collapse = "\n")
  run <- function(...) f3_clean(x, "headers_footers", list(header_min_gap = 0, ...))
  want <- run()
  expect_false(grepl("Journal X", want, fixed = TRUE))
  for (bad in list("x", NA)) {
    expect_warning(got <- run(header_max_chars = bad), "header_max_chars", class = "gr_bad_setting")
    expect_identical(got, want)
    expect_warning(got <- run(header_min_repeats = bad), "header_min_repeats", class = "gr_bad_setting")
    expect_identical(got, want)
  }
  # No limit on the length, and a count no line reaches.
  expect_identical(run(header_max_chars = Inf), want)
  expect_identical(run(header_min_repeats = Inf), x)
  expect_identical(f3_clean(x, "headers_footers", list(header_min_gap = Inf)), x)
})

test_that("the cleaning log has a record for each run of a step listed twice", {
  steps <- c("collapse_whitespace", "control_chars", "collapse_whitespace")
  out <- gr_clean("a    b    c\n\n\n\nd", steps = steps)
  log <- attr(out, "gr_clean_log")
  expect_identical(names(log), steps)
  removed <- vapply(log, function(s) s$chars_removed, integer(1), USE.NAMES = FALSE)
  expect_identical(removed, c(8L, 0L, 0L))
  expect_identical(vapply(log, function(s) s$step, "", USE.NAMES = FALSE), steps)
  expect_identical(attr(gr_clean("a", steps = character(0)), "gr_clean_log"), list())
})
