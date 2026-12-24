# Sentence splitting of synthesised prose: initials, dotted acronyms and
# numbered references do not end a sentence.

test_that("a dotted acronym or an initial does not cut a cited sentence in two", {
  txt <- paste("Mortality fell in the U.S. Army cohort [study 2].",
               "In the trial of J. Smith it rose [study 1].",
               "Doses of approx. 5 mg were used in the U.K. Biobank sample [study 1].")
  expect_identical(harnessr:::split_sentences(txt),
                   c("Mortality fell in the U.S. Army cohort [study 2].",
                     "In the trial of J. Smith it rose [study 1].",
                     "Doses of approx. 5 mg were used in the U.K. Biobank sample [study 1]."))
  links <- harnessr:::sentence_links(txt, data.frame(study = 1:2), c("1" = TRUE, "2" = TRUE))
  expect_identical(nrow(links), 3L)
  expect_false(any(links$flag %in% "cites no study"))
  expect_identical(as.character(links$studies), c("2", "1", "1"))
})

test_that("several initials and a numbered reference stay in their sentence", {
  expect_identical(
    harnessr:::split_sentences("By J. R. Smith and J.A. Jones [study 1]. Then more."),
    c("By J. R. Smith and J.A. Jones [study 1].", "Then more."))
  expect_identical(
    harnessr:::split_sentences("See No. 3, p. 12 and Figs. 2 to 4 [study 1]. Next one."),
    c("See No. 3, p. 12 and Figs. 2 to 4 [study 1].", "Next one."))
})

test_that("an acronym or a letter label still ends its sentence", {
  expect_identical(harnessr:::split_sentences("It fell in the U.S. The trial rose [study 1]."),
                   c("It fell in the U.S.", "The trial rose [study 1]."))
  expect_identical(
    harnessr:::split_sentences("They took vitamin C. Smith reported a rise [study 1]."),
    c("They took vitamin C.", "Smith reported a rise [study 1]."))
  expect_identical(harnessr:::split_sentences("Arm A. Results held. It ended in the U.S."),
                   c("Arm A.", "Results held.", "It ended in the U.S."))
  expect_identical(
    harnessr:::split_sentences("The answer was no. Then 3 left. End of group. Mortality fell."),
    c("The answer was no.", "Then 3 left.", "End of group.", "Mortality fell."))
})

test_that("sentence_spans cuts where split_sentences cuts and drops nothing", {
  for (txt in c("Mortality fell in the U.S. Army cohort [study 2]. It rose for J. Smith.",
                "See No. 3 and p. 12 [study 1]. It fell in the U.K. The rest held.",
                "They took vitamin C. Smith reported a rise [study 1].")) {
    spans <- harnessr:::sentence_spans(txt)
    expect_identical(paste(spans, collapse = ""), txt)
    expect_identical(trimws(spans), harnessr:::split_sentences(txt))
  }
})

test_that("a citation after the full stop stays with the sentence it follows", {
  cut <- function(...) {
    txt <- paste0(...)
    spans <- harnessr:::sentence_spans(txt)
    expect_identical(paste(spans, collapse = ""), txt)
    expect_identical(trimws(spans), harnessr:::split_sentences(txt))
    expect_identical(harnessr:::measured_sentences(txt), harnessr:::split_sentences(txt))
    trimws(spans)
  }
  expect_identical(cut("One fell. [study 1] In two it rose. [study 2, p. 4] [study 3] 9 left."),
                   c("One fell. [study 1]", "In two it rose. [study 2, p. 4] [study 3]", "9 left."))
  # With no space on one side of the marker, or on either.
  expect_identical(cut("One fell.[study 1] Two rose.[study 2]Three held."),
                   c("One fell.[study 1]", "Two rose.[study 2]", "Three held."))
  expect_identical(cut("One fell. [study 1]\n\nTwo rose! [studies 2-3]"),
                   c("One fell. [study 1]", "Two rose! [studies 2-3]"))
  expect_identical(cut("It fell in the U.S. [study 1] The trial rose."),
                   c("It fell in the U.S. [study 1]", "The trial rose."))
  expect_identical(cut("One fell. [study 1]. Two rose."), c("One fell. [study 1].", "Two rose."))
  # A marker that is the subject of its sentence, or opens a paragraph, is not
  # the sentence before's.
  expect_identical(cut("Dropout varied. [Study 2] lost 41 people."),
                   c("Dropout varied.", "[Study 2] lost 41 people."))
  expect_identical(cut("Dropout varied.\n\n[Study 2] Smith lost 41 people."),
                   c("Dropout varied.", "[Study 2] Smith lost 41 people."))
  expect_identical(cut("[study 1] One fell. Two rose."), c("[study 1] One fell.", "Two rose."))
  # On a line of its own it is, and Chinese puts no spaces.
  expect_identical(harnessr:::measured_sentences("One fell.\n[study 1]\nTwo rose."),
                   c("One fell. [study 1]", "Two rose."))
  expect_identical(harnessr:::split_sentences("\u4e00\u3002[study 1]\u4e8c\u3002[study 2]"),
                   c("\u4e00\u3002[study 1]", "\u4e8c\u3002[study 2]"))
})

test_that("the figures, the links and the guard read a citation after the stop", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L))
  s <- suppressWarnings(suppressMessages(gr_synthesise(
    tab, question = "How large?", outline = c(F = "Sizes"),
    client = hr_mock_client(paste("The first trial enrolled 120 people. [study 1]",
                                  "The second trial enrolled 120 people. [study 2]")))))
  expect_identical(s$sentences$studies, c("1", "2"))
  expect_true(all(is.na(s$sentences$flag)))
  expect_identical(s$figures$backed, c(TRUE, FALSE))
  expect_identical(s$figures$studies, c("1", "2"))
  guard <- harnessr:::strength_guard("The drug may help. [study 1] Falls were rare. [study 2]",
                                     "The drug helps. [study 1] Falls were rare. [study 2]")
  expect_false(guard$ok)
  # And gr_repair() no longer offers a cited sentence for deletion.
  r <- gr_repair(s, hr_mock_client('{"edits":[{"op":"delete","sentence":2,"reason":"x"}]}'),
                 mode = "second_pass", max_rounds = 1)
  expect_identical(r$changes$check, "the sentence cites a verified record")
})
