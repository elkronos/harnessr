# Which sentence a citation belongs to, numbered lists, and what
# gr_repair() does with a list item.

test_that("each placement of a citation goes to the right sentence", {
  # A label, the text, and its sentences with "|" at each cut.
  rows <- list(
    c("before stop",
      "A fell [study 1]. B rose [study 2].",
      "A fell [study 1].|B rose [study 2]."),
    c("after stop",
      "A fell. [study 1] B rose. [study 2]",
      "A fell. [study 1]|B rose. [study 2]"),
    c("no space",
      "A fell.[study 1] B rose.[study 2]",
      "A fell.[study 1]|B rose.[study 2]"),
    c("several",
      "A fell. [study 1] [study 2]; [study 3] B rose.",
      "A fell. [study 1] [study 2]; [study 3]|B rose."),
    c("own stop",
      "A fell. [study 1]. B rose.",
      "A fell. [study 1].|B rose."),
    c("both sides",
      "A fell [study 1]. [study 2] B rose.",
      "A fell [study 1]. [study 2]|B rose."),
    c("list opens",
      "1. [study 1] Smith enrolled 120.\n2. [study 2] Jones enrolled 300.",
      "1. [study 1] Smith enrolled 120.|2. [study 2] Jones enrolled 300."),
    c("list end",
      "1. Smith enrolled 120 [study 1].\n2. Jones enrolled 300. [study 2]",
      "1. Smith enrolled 120 [study 1].|2. Jones enrolled 300. [study 2]"),
    c("list lower",
      "1. [study 1] lost 4.\n2. [study 2] lost 5.",
      "1. [study 1] lost 4.|2. [study 2] lost 5."),
    c("list 1.2.",
      "1.2. [study 1] Smith left.",
      "1.2. [study 1] Smith left."),
    c("list, bold number",
      "**1. Smith** left [study 1].",
      "**1. Smith** left [study 1]."),
    c("wrapped number",
      "The total was\n10. [study 1] Then it rose.",
      "The total was 10. [study 1]|Then it rose."),
    c("wrapped year",
      "It began in\n2019. Then it rose [study 1].",
      "It began in 2019.|Then it rose [study 1]."),
    c("number ends",
      "The total was 10. [study 1] Then it rose.",
      "The total was 10. [study 1]|Then it rose."),
    c("et al.",
      "Smith et al. [study 1] found harm. B rose.",
      "Smith et al. [study 1] found harm.|B rose."),
    c("vs.",
      "Drug vs. [study 2] placebo fell. B rose.",
      "Drug vs. [study 2] placebo fell.|B rose."),
    c("e.g.",
      "Some fell, e.g. [study 1] Smith's. B rose.",
      "Some fell, e.g. [study 1] Smith's.|B rose."),
    c("U.S. ends",
      "It fell in the U.S. [study 1] The rest rose.",
      "It fell in the U.S. [study 1]|The rest rose."),
    c("decimal",
      "It fell by 0.5. [study 1] B rose by 1.5 [study 2].",
      "It fell by 0.5. [study 1]|B rose by 1.5 [study 2]."),
    c("heading",
      "## Size\n[study 1] Smith left. B rose.",
      "[study 1] Smith left.|B rose."),
    c("heading ?",
      "## Does it work?\n[study 1] Smith left.",
      "[study 1] Smith left."),
    c("numbered heading",
      "## 1. Size\nA fell. [study 1]",
      "A fell. [study 1]"),
    c("bullet opens",
      "- A fell.\n- [study 2] Jones left.",
      "- A fell.|- [study 2] Jones left."),
    c("bullet end",
      "- A fell. [study 1]\n- B rose. [study 2]",
      "- A fell. [study 1]|- B rose. [study 2]"),
    c("line, own",
      "A fell.\n[study 1]\nB rose.",
      "A fell. [study 1]|B rose."),
    c("line, opens",
      "A fell.\n[study 1] B rose.",
      "A fell.|[study 1] B rose."),
    c("para, opens",
      "A fell. [study 1]\n\n[Study 2] Jones left.",
      "A fell. [study 1]|[Study 2] Jones left."),
    c("wrapped lower",
      "A fell. [Study 2]\nlost 41.",
      "A fell.|[Study 2] lost 41."),
    c("lettered items",
      "a) A fell. [study 1]\nb) B rose. [study 2]",
      "a) A fell. [study 1]|b) B rose. [study 2]"),
    c("roman items",
      "i) A fell. [study 1]\nii) B rose. [study 2]",
      "i) A fell. [study 1]|ii) B rose. [study 2]"),
    c("first in text",
      "[study 1] A fell. B rose.",
      "[study 1] A fell.|B rose."),
    c("bracket sentence",
      "A fell. [study 1] (Jones did not say.)",
      "A fell. [study 1]|(Jones did not say.)"),
    c("bracket + cap",
      "A fell. [study 1] (see Table 2) B rose.",
      "A fell. [study 1]|(see Table 2) B rose."),
    c("bracket own cite",
      "A fell. [study 1] (Jones left.) [study 2]",
      "A fell. [study 1]|(Jones left.) [study 2]"),
    c("square bracket",
      "A fell. [study 1] [Jones did not say.]",
      "A fell. [study 1]|[Jones did not say.]"),
    c("subject (year)",
      "A fell. [Study 2] (2019) lost 41.",
      "A fell.|[Study 2] (2019) lost 41."),
    c("subject (name)",
      "A fell. [Study 2] (Jones, 2020) lost 41.",
      "A fell.|[Study 2] (Jones, 2020) lost 41."),
    c("subject (et al.)",
      "A fell. [Study 2] (Jones et al.) lost 41.",
      "A fell.|[Study 2] (Jones et al.) lost 41."),
    c("quote",
      "A fell. [study 1] \"Costs rose,\" they said.",
      "A fell. [study 1]|\"Costs rose,\" they said."),
    c("dash",
      "A fell. [study 1] - Jones left. [study 2]",
      "A fell. [study 1]|- Jones left. [study 2]"),
    c("en dash",
      "A fell. [study 1] \u2013 Jones left.",
      "A fell. [study 1]|\u2013 Jones left."),
    c("digit",
      "A fell. [study 1] 9 left.",
      "A fell. [study 1]|9 left."),
    c("lower case",
      "A fell. [Study 2] lost 41.",
      "A fell.|[Study 2] lost 41."),
    c("comma",
      "A fell. [Study 2], a small trial, lost 41.",
      "A fell.|[Study 2], a small trial, lost 41."),
    c("no marker bracket",
      "A fell. (Jones did not say.) B rose.",
      "A fell.|(Jones did not say.) B rose."))
  expect_length(rows, 45L)
  for (r in rows) {
    got <- gsub("[[:space:]]+", " ", harnessr:::measured_sentences(r[2]))
    expect_identical(paste(got, collapse = "|"), r[3], info = r[1])
    expect_identical(paste(harnessr:::sentence_spans(r[2]), collapse = ""), r[2], info = r[1])
  }
})

test_that("list numbers and headings do not cut a line in two", {
  spans <- harnessr:::sentence_spans
  expect_identical(spans("1. A fell.\n2. B rose. C held.\n10. D left."),
                   c("1. A fell.\n", "2. B rose. ", "C held.\n", "10. D left."))
  expect_identical(spans("## 1. Size of it\n\nA fell."), c("## 1. Size of it\n\n", "A fell."))
  expect_identical(spans("## Why? And how\n\nA fell."), c("## Why? And how\n\n", "A fell."))
  # A number that a wrapped line starts with still ends its sentence.
  expect_identical(harnessr:::split_sentences("It took\n10. Then it rose."),
                   c("It took\n10.", "Then it rose."))
  # Not a list number: no space after it, or more than three digits.
  expect_identical(harnessr:::split_sentences("1.5 mg helped. 2019. Then none."),
                   c("1.5 mg helped.", "2019.", "Then none."))
})

synth5_write <- function(text, ...) {
  tab <- data.frame(document = c("p.pdf", "q.pdf", "r.pdf"), status = "ok", n_filled = 2L,
                    n_unverified = 0L, authors = c("Abe, J.", "Bell, K.", "Cole, P."),
                    year = c(2011L, 2012L, 2013L), n = c(48L, 210L, 77L))
  suppressWarnings(suppressMessages(gr_synthesise(
    tab, question = "How large?", outline = c(F = "Sizes"), client = hr_mock_client(text), ...)))
}

test_that("a figure in a numbered item is checked against the study it cites", {
  s <- synth5_write("1. [study 2] Bell enrolled 48 people.\n2. Abe enrolled 48 [study 1].")
  expect_identical(s$sentences$studies, c("2", "1"))
  expect_true(all(is.na(s$sentences$flag)))
  expect_identical(s$figures$studies, c("2", "1"))
  expect_identical(s$figures$backed, c(FALSE, TRUE))
  # With no stops, each item is still a sentence of its own.
  s <- synth5_write("Sizes:\n\n1. Bell enrolled 48 [study 2]\n2. Abe enrolled 48 [study 1]\n3. None left")
  expect_identical(s$sentences$sentence,
                   c("Sizes:", "1. Bell enrolled 48 [study 2]", "2. Abe enrolled 48 [study 1]",
                     "3. None left"))
  expect_identical(s$sentences$studies, c(NA, "2", "1", NA))
  expect_identical(s$figures$backed, c(FALSE, TRUE))
})

test_that("a list number is not checked as a figure", {
  s <- synth5_write(paste0(9:12, c(". ", ". ", ") ", ". "), "Abe enrolled 48 [study 1].",
                           collapse = "\n"))
  expect_identical(s$figures$number, rep("48", 4L))
  expect_true(all(s$figures$backed))
  expect_match(s$figures$sentence[2], "^10[.] Abe")
  # Nor used to work a figure out: 48 - 10 is 38.
  s <- synth5_write("10. Abe enrolled 48 and 38 stayed [study 1].")
  expect_identical(s$figures$backed, c(TRUE, FALSE))
  # A number that a wrapped line starts with is no list number, and is kept.
  drop <- harnessr:::drop_list_numbers
  wrapped <- "The number lost was\n19. [study 1]"
  expect_identical(drop(wrapped), wrapped)
  expect_identical(drop("1.5 mg helped 12."), "1.5 mg helped 12.")
  expect_identical(drop("## A\n\n1. B fell.\n12) C rose."), "## A\n\n B fell.\n C rose.")
  # An answer that is a number alone is a figure.
  s <- synth5_write("How many enrolled? 999. [study 1] Then it closed [study 1].")
  expect_identical(s$figures$number, "999")
  expect_false(s$figures$backed)
  # A revision may number its points, and may not add a figure.
  before <- "Abe enrolled 48 [study 1]."
  expect_true(harnessr:::figure_guard(before, "10. Abe enrolled 48 [study 1].")$ok)
  expect_false(harnessr:::figure_guard(before, "Abe enrolled 48 in 10 towns [study 1].")$ok)
})

test_that("a figure that starts a wrapped line is checked", {
  s <- synth5_write("The first trial enrolled\n999 people [study 1]. Bell had\n210 [study 2].")
  expect_identical(s$figures$number, c("999", "210"))
  expect_identical(s$figures$backed, c(FALSE, TRUE))
  before <- "Abe enrolled 48 [study 1]."
  expect_false(harnessr:::figure_guard(before, "Abe enrolled 48 in\n55 towns [study 1].")$ok)
  # Glued to a word on its own line, it is still a name.
  expect_length(harnessr:::figure_find("They had COVID-19, HbA1c and\nIL-16.")$value, 0L)
})

test_that("citations on two lines are not joined into one", {
  text <- paste0("Sizes differed. [study 2]\n\n[Study 3] enrolled 77 people.\n\n",
                 "Both agreed [study 1] [study 2], [study 3].")
  out <- synth5_write(text)$text
  expect_match(out, "Sizes differed. (Bell, 2012)\n\n(Cole, 2013) enrolled 77 people.",
               fixed = TRUE)
  expect_match(out, "Both agreed (Abe, 2011; Bell, 2012; Cole, 2013).", fixed = TRUE)
  out <- synth5_write(text, cite_style = "numeric")$text
  expect_match(out, "Sizes differed. (2)\n\n(3) enrolled 77 people.", fixed = TRUE)
  expect_match(out, "Both agreed (1, 2, 3).", fixed = TRUE)
  out <- synth5_write("* Sizes differed [study 2]\n[Study 3] enrolled 77 people.",
                      cite_style = "numeric")$text
  expect_match(out, "differed (2)\n(3) enrolled", fixed = TRUE)
})

synth5_quote <- "Northwind Instruments reported revenue of 45.2 million dollars in fiscal 2024"
synth5_new <- "Revenue was 45.2 million dollars [study 1]."

# One edit to the sentence holding `at`. Returns the text after it, with the
# change's row and the request the model saw.
synth5_edit <- function(draft, op, at, mode = "verbatim", ...) {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  sy <- suppressWarnings(suppressMessages(gr_recheck(sy, text_marked = draft)))
  place <- function(p) which(grepl(p, harnessr:::sentence_spans(draft), fixed = TRUE))[1]
  edit <- c(list(op = op, sentence = place(at), reason = "r"), list(...))
  if (is.character(edit$after)) edit$after <- place(edit$after)
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) {
    seen <<- messages[[2]]$content
    jsonlite::toJSON(list(edits = list(edit)), auto_unbox = TRUE)
  })
  r <- suppressWarnings(suppressMessages(gr_repair(sy, cl, mode = mode, max_rounds = 1)))
  list(text = r$synthesis$text_marked, changes = r$changes, seen = seen,
       flagged = r$flagged_before)
}

test_that("a list item keeps its bullet or number through an edit", {
  for (b in c("* ", "- ", "1. ", "1.2. ", "2) ")) {
    lines <- paste0(b, c("Sales were odd. It was good [study 1].", "Rents fell.",
                         "Pay rose [study 1]."))
    text <- function(l) paste0("## A\n\n", paste(l, collapse = "\n"), "\n")
    first <- paste0(b, "It was good [study 1].")

    r <- synth5_edit(text(lines), "delete", "Sales")
    expect_identical(r$text, text(c(first, lines[2:3])), info = b)
    # The only sentence of an item takes its bullet with it.
    r <- synth5_edit(text(lines), "delete", "Rents")
    expect_identical(r$text, text(lines[c(1, 3)]), info = b)
    for (new in c(synth5_new, paste0(b, synth5_new))) {
      r <- synth5_edit(text(lines), "rewrite", "Rents", text = new)
      expect_identical(r$text, text(c(lines[1], paste0(b, synth5_new), lines[3])), info = b)
      expect_identical(r$changes$after, paste0(b, synth5_new), info = b)
    }
    r <- synth5_edit(text(lines), "move", "Sales", mode = "second_pass", after = "Pay")
    expect_identical(r$text, text(c(first, lines[2:3], paste0(b, "Sales were odd."))), info = b)
    r <- synth5_edit(text(lines), "insert_quote", "Rents", study = 1, quote = synth5_quote)
    expect_identical(r$text, text(c(lines[1], sprintf(
      "%sRents fell. Study 1 reports: \"%s\" [study 1].", b, synth5_quote), lines[3])), info = b)
  }
})

test_that("an item's number does not back a figure of its rewrite", {
  text <- "## A\n\n9. Pay rose [study 1].\n10. Rents fell.\n"
  r <- synth5_edit(text, "rewrite", "Rents", text = "Rents fell by 10 percent [study 1].")
  expect_identical(r$changes$status, "reverted")
  expect_match(r$changes$check, "number its sources lack: 10")
  # Outside a list a rewrite's leading number is a figure.
  r <- synth5_edit("## A\n\nPay rose [study 1]. Rents fell.\n", "rewrite", "Rents",
                   text = "12. Rents fell [study 1].")
  expect_identical(r$changes$status, "reverted")
})

test_that("an edit outside a list adds no bullet", {
  text <- "## A\n\nRents fell. Pay rose [study 1].\n"
  expect_identical(synth5_edit(text, "delete", "Rents")$text, "## A\n\nPay rose [study 1].\n")
  expect_identical(synth5_edit(text, "rewrite", "Rents", text = synth5_new)$text,
                   paste0("## A\n\n", synth5_new, " Pay rose [study 1].\n"))
  # A dash in the middle of a line is no bullet.
  text <- "## A\n\nPay rose. [study 1] - Rents fell. It was good [study 1].\n"
  expect_identical(synth5_edit(text, "delete", "Rents")$text,
                   "## A\n\nPay rose. [study 1] It was good [study 1].\n")
})

test_that("an inserted quotation stays in the paragraph of its sentence", {
  put <- function(before, after) {
    r <- synth5_edit(paste0(before, after), "insert_quote", "Rents", study = 1,
                     quote = synth5_quote)
    expect_identical(r$changes$status, "applied")
    r$text
  }
  said <- sprintf(" Study 1 reports: \"%s\" [study 1].", synth5_quote)
  for (after in c("\n\nNext came [study 1].\n", " Pay rose [study 1].\n", "", "\n")) {
    before <- "## A\n\nRents fell."
    expect_identical(put(before, after), paste0(before, said, after))
  }
})

test_that("a flagged sentence is offered when its citation is on the next line", {
  text <- "## A\n\nPay rose [study 1]. Rents fell.\n[study 8]\n"
  r <- synth5_edit(text, "delete", "Rents")
  expect_identical(r$changes$status, "applied")
  expect_identical(r$text, "## A\n\nPay rose [study 1].\n")
  r <- synth5_edit("## A\n\nPay rose [study 1]. Sales fell. Rents fell.\n[study 8]\n",
                   "delete", "Rents")
  expect_identical(r$flagged, 2L)
  expect_identical(lengths(regmatches(r$seen, gregexpr("[FLAGGED]", r$seen, fixed = TRUE))), 2L)
})

test_that("a range in words after 'between' is two numbers", {
  num <- harnessr:::word_numbers
  expect_identical(num("between six hundred and two thousand adults"), c(600, 2000))
  expect_identical(num("between one thousand and fifteen hundred adults"), c(1000, 1500))
  expect_identical(num("between a hundred and ten thousand"), c(100, 10000))
  # One number, or already read as two.
  expect_identical(num("between one hundred and fifty patients"), 150)
  expect_identical(num("between two thousand and five hundred patients"), 2500)
  expect_identical(num("between one hundred and fifty thousand and two hundred thousand"),
                   c(150000, 200000))
  expect_identical(num("between one hundred and fifty thousand and a million"), c(150000, 1e6))
  expect_identical(num("between two hundred and fifty and one thousand"), c(250, 1000))
  expect_identical(num("between twenty and thirty"), c(20, 30))
  expect_identical(num("six hundred and two thousand adults"), 602000)
})

test_that("a quote's range in words verifies its ends and not their sum", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f))
  writeLines("Sites enrolled between six hundred and two thousand adults.", f)
  unverified <- vapply(c(600L, 2000L, 602000L), function(n) {
    cl <- hr_mock_client(sprintf(
      '{"n":%d,"n__quote":"between six hundred and two thousand adults"}', n))
    x <- suppressWarnings(suppressMessages(
      gr_extract(f, gr_fields(n = gr_field("N", type = "integer")), client = cl)))
    x$table$n_unverified
  }, integer(1))
  expect_identical(unverified, c(0L, 0L, 1L))
})
