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
