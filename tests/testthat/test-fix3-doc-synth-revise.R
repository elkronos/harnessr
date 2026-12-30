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

test_that("a revision that turns a claim round is refused", {
  # Each pair is a draft and its revision.
  pairs <- c(
    "The drug did not reduce mortality in adults [study 1].",
    "The drug did reduce mortality in adults [study 1].",
    "The drug reduced mortality in adults [study 1].",
    "The drug did not reduce mortality in adults [study 1].",
    "Mortality was lower with the drug [study 1].",
    "Mortality was higher with the drug [study 1].",
    "Mortality was lower with the drug than with placebo [study 1].",
    "Mortality was lower with placebo than with the drug [study 1].",
    "There was no difference in pain between groups [study 1].",
    "There was a difference in pain between groups [study 1].",
    "Pain was unchanged at a year with the drug [study 1].",
    "Pain changed at a year with the drug [study 1].",
    "The drug improved sleep in adults [study 1].",
    "The drug worsened sleep in adults [study 1].",
    "The drug was superior to placebo for pain [study 1].",
    "Placebo was superior to the drug for pain [study 1].",
    "The drug did not reduce mortality, and no harms were seen [study 1].",
    "The drug reduced mortality, and no harms were seen [study 1].",
    "The drug failed to reduce mortality [study 1].",
    "The drug reduced mortality [study 1].",
    "Pain improved without added harm in adults [study 1].",
    "Pain improved with added harm in adults [study 1].",
    "The drug reduced pain [study 1]. The drug did not reduce pain [study 2].",
    "The drug did not reduce pain [study 1]. The drug reduced pain [study 2].",
    "The drug reduced pain in adults [study 1], but sleep did not improve in children [study 2].",
    "The drug reduced pain in adults [study 2], but sleep did not improve in children [study 1].",
    "Pain was not reduced in adults given the drug [study 1].",
    "Pain was reduced in adults given the drug [study 1].",
    "Deaths were fewer with the drug than with placebo [study 1].",
    "Deaths were more common with the drug than with placebo [study 1].")
  for (i in seq(1L, length(pairs), 2L)) {
    r <- harnessr:::claim_shift(pairs[i], pairs[i + 1L])
    expect_false(r$ok, info = pairs[i + 1L])
  }
})

test_that("a revision that says the same thing another way is not refused", {
  pairs <- c(
    "Mortality was similar with the drug [study 1].",
    "Mortality did not differ with the drug [study 1].",
    "The drug did not reduce mortality in adults [study 1].",
    "Mortality in adults was not reduced by the drug [study 1].",
    "The drug reduced deaths, and no harms were seen [study 1].",
    "The drug reduced deaths [study 1].",
    "There was no evidence that the drug reduced pain [study 1].",
    "Evidence was insufficient that the drug reduced pain [study 1].",
    "The drug reduced deaths without raising harm [study 1].",
    "The drug reduced deaths and did not raise harm [study 1].",
    "Not only did the drug reduce pain, it improved sleep [study 1].",
    "The drug reduced pain and improved sleep [study 1].",
    "The drug enrolled no fewer than 12 centres [study 1].",
    "The drug enrolled at least 12 centres [study 1].",
    "Mortality was lower with the drug than with placebo [study 1].",
    "Mortality was higher with placebo than with the drug [study 1].",
    "Compared with placebo, the drug reduced mortality [study 1].",
    "The drug reduced mortality compared with placebo [study 1].",
    "The drug reduced mortality [study 1].",
    "Mortality was lower with the drug [study 1].",
    "Pain was lower in the drug group than in the placebo group at one year [study 1].",
    "At one year, pain was lower in the drug group than in the placebo group [study 1].",
    "The trial, which was small, found that pain fell more with the drug [study 1].",
    "In a small trial pain fell further with the drug [study 1].",
    "Neither pain nor sleep improved with the drug [study 1].",
    "Pain and sleep did not improve with the drug [study 1].",
    "The drug didn\u2019t reduce pain [study 1].",
    "The drug did not reduce pain [study 1].",
    "Pain was unchanged at a year [study 1].",
    "Pain stayed the same at a year [study 1].",
    "More than 100 adults had lower pain with the drug [study 1].",
    "Pain was lower with the drug in over 100 adults [study 1].",
    "The effect on pain was not statistically significant [study 1].",
    "The effect on pain was nonsignificant [study 1].",
    "The effect on pain was not statistically significant [study 1].",
    "No significant effect on pain was found [study 1].",
    "The effect remains unclear for pain in adults [study 1].",
    "Whether pain in adults is affected is uncertain [study 1].",
    "The drug reduced pain in adults [study 1]. It did not improve sleep in adults [study 1].",
    "The drug reduced pain in adults but did not improve sleep [study 1].",
    "The drug reduced pain [study 1]. Sleep improved in older adults [study 2].",
    "Sleep improved in older adults [study 2], and the drug reduced pain [study 1].",
    "The drug reduced pain [study 1]. The drug did not reduce pain [study 2].",
    "The drug did not reduce pain [study 2]. The drug reduced pain [study 1].",
    "Smith [study 1] and Lee [study 2] found no effect on pain.",
    "Lee [study 2] and Smith [study 1] found no effect on pain.",
    "Pain fell in adults [study 1]. Sleep improved in children [study 2].",
    "Pain fell in adults and sleep improved in children [studies 1, 2].",
    "The drug reduced pain, but the difference was small [study 1].",
    "The drug reduced pain, though not by much [study 1].",
    "The drug reduced pain in adults with cancer who had no prior surgery [study 1].",
    "The drug reduced pain in adults with cancer [study 1].",
    "The drug was no better than placebo for pain [study 1].",
    "The drug did not improve pain compared with placebo [study 1].",
    "Little is known about the effect on sleep [study 1].",
    "The effect on sleep is not well known [study 1].",
    "Few adults reported less pain with the drug [study 1].",
    "Pain fell in few adults with the drug [study 1].",
    "The increase in dropout was greater with the drug than with placebo [study 1].",
    "Dropout rose more with the drug than with placebo [study 1].",
    "Dropout increased while pain fell with the drug [study 1].",
    "Pain fell and dropout increased with the drug [study 1].",
    "The authors reported a reduction in pain and an improvement in sleep, although the trial was small and lacked blinding [study 1].",
    "The authors of this small unblinded trial reported a reduction in pain and an improvement in sleep [study 1].",
    "The drug improved pain, sleep and mood in adults, and dropout was similar between arms [study 1].",
    "The drug improved pain, sleep and mood in adults [study 1].",
    "The drug improved pain and sleep [study 1].",
    "The drug improved pain and sleep, with similar dropout [study 1].",
    "The benefit of the drug was greater in women than in men [study 1].",
    "Women gained more benefit from the drug than men [study 1].",
    "The benefit was greater in women than in men [study 1].",
    "Men had a smaller benefit than women [study 1].",
    "The benefit was greater in women than in men [study 1].",
    "The benefit was smaller in men than in women [study 1].",
    "Pain scores were lower after a year than at baseline [study 1].",
    "At a year, pain scores were lower than at baseline [study 1].",
    "A significant improvement in pain was not found [study 1].",
    "No significant improvement in pain was found [study 1].",
    "The drug reduced harm in adults [study 1].",
    "The drug reduced harms among adults [study 1].",
    "The study did not report blinding, and pain fell in adults given the drug [study 1].",
    "Pain fell in adults given the drug; blinding was not reported [study 1].",
    "No study of children was found and pain was reduced in adults [study 1].",
    "Pain was reduced in adults, but children were not studied [study 1].")
  for (i in seq(1L, length(pairs), 2L)) {
    r <- harnessr:::claim_shift(pairs[i], pairs[i + 1L])
    expect_true(r$ok, info = paste(pairs[i + 1L], r$reason))
  }
})

test_that("a pass that reverses a claim or exchanges two studies is discarded", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, effect = c("no fall in deaths", "no change"))
  draft <- paste("The drug did not reduce mortality in adults [study 1].",
                 "Pain was unchanged in the larger trial [study 2].")
  run <- function(revision) {
    seen <- character(0)
    client <- hr_mock_client(function(m, p) {
      if (grepl("<draft>", m[[length(m)]]$content, fixed = TRUE)) revision else draft
    })
    s <- withCallingHandlers(
      suppressMessages(gr_synthesise(tab, question = "Does it work?", outline = c(F = "Effects"),
                                     client = client, coherence = "register")),
      warning = function(w) {
        seen <<- c(seen, class(w)[1])
        invokeRestart("muffleWarning")
      })
    list(kept = s$coherence$kept, seen = seen)
  }
  r <- run(sub("did not reduce", "did reduce", draft))
  expect_false(r$kept)
  expect_true("gr_revision_reversed" %in% r$seen)
  r <- run(paste("The drug did not reduce mortality in adults [study 2].",
                 "Pain was unchanged in the larger trial [study 1]."))
  expect_false(r$kept)
  expect_true("gr_coherence_rejected" %in% r$seen)
  expect_true(run(paste("In adults, the drug failed to reduce mortality [study 1].",
                        "In the larger trial, pain was unchanged [study 2]."))$kept)
})

test_that("a bullet, a table row and a paragraph are sentences of their own without a full stop", {
  split <- harnessr:::split_sentences
  bullets <- c("- The first trial enrolled 300 people [study 1]",
               "- The second trial enrolled 120 people [study 2]", "- Most people improved greatly")
  expect_identical(split(paste(bullets, collapse = "\n")), bullets)
  expect_identical(split(paste(c("Sizes were as follows", bullets), collapse = "\n")),
                   c("Sizes were as follows", bullets))
  for (b in c("* ", "+ ", "\u2022 ")) {
    items <- paste0(b, c("A fell", "B rose [study 1]"))
    expect_identical(split(paste(items, collapse = "\n")), items)
  }
  expect_identical(split("Most people improved\n\nOne trial enrolled 120 [study 1]."),
                   c("Most people improved", "One trial enrolled 120 [study 1]."))
  # The header of a table and the line under it go with the first row.
  expect_identical(split("| Trial | n |\n|---|---|\n| A | 120 [study 1] |\n| B | 300 |\nBoth held"),
                   c("| Trial | n |\n|---|---|\n| A | 120 [study 1] |", "| B | 300 |", "Both held"))
  # A header that cites the studies cites them for every row.
  cited <- "| | [study 1] | [study 2] |\n|---|---|---|\n| n | 120 | 300 |"
  expect_identical(split(cited), cited)
  expect_identical(split(paste0("Sizes\n", cited)), c("Sizes", cited))
  expect_identical(split("> A fell.\n>\n> B rose."), c("> A fell.", "> B rose."))
  # A citation alone after a blank line is the paragraph's above, a rule is no
  # sentence, and a wrapped line may start with a dash.
  expect_length(harnessr:::measured_sentences("Most people improved\n\n[study 1]\n\nTwo fell"), 2L)
  expect_identical(split("A fell.\n\n---\n\nB rose."), c("A fell.", "B rose."))
  expect_length(split("The effect was large\n- larger than expected - in adults [study 1]."), 1L)

  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L))
  s <- suppressWarnings(suppressMessages(gr_synthesise(
    tab, question = "How large?", outline = c(F = "Sizes"),
    client = hr_mock_client(paste(bullets, collapse = "\n")))))
  expect_identical(s$sentences$studies, c("1", "2", NA))
  expect_identical(s$sentences$flag, c(NA, NA, "cites no study"))
  expect_identical(s$figures$backed, c(FALSE, FALSE))
})

test_that("a dotted abbreviation in lower case does not cut its sentence", {
  split <- harnessr:::split_sentences
  txt <- c("Doses at 8 a.m. and 8 p.m. were tolerated by 120 people [study 1].",
           "One group had 300 people b.i.d. for a year [study 2].")
  expect_identical(split(paste(txt, collapse = " ")), txt)
  expect_identical(trimws(harnessr:::sentence_spans(paste(txt, collapse = " "))), txt)
  for (one in c("Given at 8a.m. (local time) in 12 homes.", "Given at 8 p.m.\nand at noon.",
                "It rose at 8 a.m. [study 1] and fell [study 2].")) {
    expect_identical(split(one), one)
  }
  # It still ends a sentence before a capital.
  expect_identical(split("It was given at 8 p.m. The trial closed."),
                   c("It was given at 8 p.m.", "The trial closed."))
  expect_identical(split("It was given at 8 p.m. [study 1] The trial closed."),
                   c("It was given at 8 p.m. [study 1]", "The trial closed."))
})

test_that("a full stop inside a quote mark or a bracket ends its sentence", {
  cut <- function(...) {
    want <- c(...)
    txt <- paste(want, collapse = " ")
    expect_identical(harnessr:::split_sentences(txt), want)
    spans <- harnessr:::sentence_spans(txt)
    expect_identical(paste(spans, collapse = ""), txt)
    expect_identical(trimws(spans), want)
  }
  for (end in c("\"completely.\"", "\u201ccompletely.\u201d", "(completely.)", "[completely.]",
                "(\"completely.\")")) {
    cut(paste("Most people improved", end), "One trial enrolled 120 people [study 1].")
  }
  # Citations after it stay with it.
  cut("One called it \"a relief.\" [study 1]", "Most people improved greatly.")
  cut("Study 1 reports: \"We ran a trial.\" [study 1].", "It closed.")
  cut("It was \"a relief.\"", "[Study 2] lost 41 people.")
  # No new sentence opens, or the stop is an abbreviation's.
  cut("They (e.g. in adults.) and \"Did it work?\" asked one trial [study 1].")
  cut("The (U.S.) Army cohort and the \"U.S.\" Navy one held [study 1].")
  # A closing mark with no space before the next sentence is not cut off.
  expect_identical(harnessr:::split_sentences("\u4ed6\u8bf4\u300c\u597d\u3002\u300d\u4e8c\u3002"),
                   c("\u4ed6\u8bf4\u300c\u597d\u3002\u300d", "\u4e8c\u3002"))
})

test_that("words that only begin like a hedge are no hedge", {
  hedges <- function(x) sum(harnessr:::count_marks(tolower(x), harnessr:::.gr_hedges))
  for (x in c("Fewer patients died", "The smallest dose", "Tendon and tender points fell",
              "Evoked potentials rose", "Enrolled in May 2019", "Closed on May 3, 2019",
              "The appearance of the wound")) expect_identical(hedges(x), 0L, info = x)
  for (x in c("Few patients died", "A small trial", "It tends to fall", "It tended to fall",
              "A tendency to fall", "A potential benefit", "It potentially helps", "It may help",
              "Maybe it helps", "It appears to help", "It suggested a fall")) {
    expect_identical(hedges(x), 1L, info = x)
  }
  guard <- function(b, a) harnessr:::strength_guard(b, a)$ok
  expect_false(guard("The drug may reduce deaths [study 1].", "The drug leads to fewer deaths [study 1]."))
  expect_false(guard("Exercise may reduce injury [study 1].", "Exercise reduces tendon injury [study 1]."))
  expect_true(guard("Tendon pain fell [study 1].", "Pain fell [study 1]."))
  expect_true(guard("In May 2019 the pain fell [study 1].", "In 2019 the pain fell [study 1]."))
})

test_that("every form of list mark starts a sentence without a full stop", {
  split <- harnessr:::split_sentences
  text <- c("The first trial enrolled 300 people [study 1]",
            "The second trial enrolled 120 people [study 2]", "Most people improved greatly")
  marks <- list(c("(1)", "(2)", "(3)"), c("(a)", "(b)", "(c)"), c("a)", "b)", "c)"),
                c("A)", "B)", "C)"), c("i)", "ii)", "iii)"), c("(i)", "(ii)", "(iii)"),
                c("a.", "b.", "c."), c("**1.**", "**2.**", "**3.**"), c("1.", "2.", "3."),
                "\u25cf", "\u2023", "\u00b7", "\u25aa", "\u25e6")
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L))
  for (m in marks) {
    items <- paste(m, text)
    txt <- paste(items, collapse = "\n")
    expect_identical(split(txt), items)
    expect_identical(split(paste0("Sizes were as follows\n", txt)), c("Sizes were as follows", items))
    expect_identical(trimws(harnessr:::sentence_spans(txt, wrapped = TRUE)), items)
    s <- suppressWarnings(suppressMessages(gr_synthesise(
      tab, question = "How large?", outline = c(F = "Sizes"), client = hr_mock_client(txt))))
    expect_identical(s$sentences$flag, c(NA, NA, "cites no study"))
    expect_identical(s$figures$backed, c(FALSE, FALSE))
  }
  expect_identical(split("A. Abe enrolled 300 [study 1]\nB. Bell enrolled 120 [study 2]"),
                   c("A. Abe enrolled 300 [study 1]", "B. Bell enrolled 120 [study 2]"))
  # A wrapped line may start with a number, a letter, an initial or a dot.
  for (one in c("The aims were (1) less pain,\n(2) more sleep and\n(3) better mood [study 1].",
                "The trials were led by\nJ. Smith and\nK. Jones [study 1].",
                "One enrolled twelve\n(12) people [study 1].", "It took vitamin\na) daily [study 1].",
                "The count was 3\n\u00b7 10 in adults [study 1].")) {
    expect_length(split(one), 1L)
  }
  # A list number is no figure.
  expect_identical(harnessr:::drop_list_numbers("(10) Abe enrolled 48"), " Abe enrolled 48")
})

test_that("the name of an outcome, all-cause mortality, is no universal claim", {
  guard <- function(b, a) harnessr:::strength_guard(b, a)
  for (dash in c("-", "\u2010", "\u2011", "\u2013")) {
    expect_true(guard("Death from any cause fell [study 1].",
                      paste0("All", dash, "cause mortality fell [study 1]."))$ok)
  }
  g <- guard("Mortality fell in trials [study 1].", "Mortality fell in all trials [study 1].")
  expect_identical(g$reason, "the revision introduced all into a claim")
  expect_false(guard("Mortality fell [study 1].", "An all-trial fall in mortality [study 1].")$ok)
})

test_that("the stop of a species name or an abbreviation in mid-sentence ends no sentence", {
  split <- harnessr:::split_sentences
  one <- c("Infection with E. coli fell in the randomised trial of 120 people [study 1].",
           "In 120 adults with E. coli infection the drug worked [study 1].",
           "L. monocytogenes, C. difficile and H. pylori were grown [study 1].",
           "The strain E. coli O157 was grown [study 1].", "Growth of (S. aureus) fell [study 1].",
           "Nausea, vomiting etc. were rare [study 1].",
           "Nausea, vomiting etc. [study 1] were rare.", "Candida spp. was grown [study 1].",
           "A Ph.D. student ran it [study 1].", "Smith Jr. and Bell ran it [study 1].",
           "It took 5 min. on average [study 1].", "This follows ref. 3 closely [study 1].",
           "It opened on Jan. 5 in Leeds [study 1].", "It grew E.\ncoli in all [study 1].")
  for (x in one) {
    expect_length(split(x), 1L)
    expect_length(harnessr:::sentence_spans(x, wrapped = TRUE), 1L)
  }
  # A stop that ends the sentence still does.
  for (x in c("They took vitamin C. Smith reported it.", "It was given to group A. The rest fell.",
              "They took vitamin C. it rose.", "Pain, nausea etc. The rest fell.",
              "It lasted 5 min. Then it fell.", "Wait... it fell.", "Pain fell. it rose too.",
              "It fell in January. 5 people left.")) {
    expect_length(split(x), 2L)
  }
  guard <- function(b, a) harnessr:::strength_guard(b, a)$ok
  expect_false(guard("The drug may clear infection with E. coli in adults [study 1].",
                     "The drug clears infection with E. coli in adults [study 1]."))
  tab <- data.frame(document = "a.pdf", status = "ok", n_filled = 1L, n_unverified = 0L, n = 120L)
  s <- suppressMessages(gr_synthesise(tab, question = "Does it work?", outline = c(F = "Effect"),
                                      client = hr_mock_client(one[2])))
  expect_identical(s$sentences$sentence, one[2])
  expect_identical(s$sentences$flag, NA_character_)
  expect_identical(s$figures$studies, "1")
})

test_that("a sentence that ends inside bold or italic marks is one of its own", {
  split <- harnessr:::split_sentences
  spans <- function(x) trimws(harnessr:::sentence_spans(x, wrapped = TRUE))
  next_one <- "One trial enrolled 120 people [study 1]."
  for (x in c("**Statins save lives.**", "*Statins save lives.*", "__Statins save lives.__",
              "***Statins save lives.***", "**\"Statins save lives.\"**", "- **Statins save lives.**",
              "1. **Statins save lives.**", "Statins save **lives.**", "**Do statins save lives?**",
              "**Size.**")) {
    expect_identical(split(paste(x, next_one)), c(x, next_one), info = x)
    expect_identical(spans(paste(x, next_one)), c(x, next_one), info = x)
  }
  expect_identical(split("**B rose.** **C fell.** D rose [study 2]."),
                   c("**B rose.**", "**C fell.**", "D rose [study 2]."))
  expect_identical(split("**B rose. C fell.** D rose [study 2]."),
                   c("**B rose.", "C fell.**", "D rose [study 2]."))
  expect_identical(split("**B rose.** [study 1] D rose [study 2]."),
                   c("**B rose.** [study 1]", "D rose [study 2]."))
  # A mark, a label or an abbreviation in bold goes with what follows it.
  for (x in c("**1.** Smith left [study 1].", "**a.** Bell left [study 1].", "**Dr.** Smith left [study 1].",
              "**Fig. 1.** Pain fell [study 1].", "**Table 2.** Pain fell [study 1].",
              "**Note:** one trial fell [study 1].", "**1. Smith** left [study 1].",
              "Growth of *Staphylococcus spp.* Smith saw [study 1].",
              "**Did it work?** asked one trial [study 1].")) {
    expect_length(split(x), 1L)
    expect_length(spans(x), 1L)
  }
})

test_that("bold text with no citation is shown apart, and is no target of a repair", {
  tab <- data.frame(document = "a.pdf", status = "ok", n_filled = 1L, n_unverified = 0L, n = 120L)
  syn <- function(txt) suppressMessages(gr_synthesise(tab, question = "Does it work?",
    outline = c(F = "Effect"), client = hr_mock_client(txt)))
  apart <- "bold or italic text, cites no study"
  s <- syn("**Statins save lives.** One trial enrolled 120 people [study 1].")
  expect_identical(s$sentences$flag, c(apart, NA))
  expect_identical(s$sentences$studies, c(NA, "1"))
  expect_identical(harnessr:::repair_flag_count(s), 0L)
  out <- paste(utils::capture.output(print(s)), collapse = "\n")
  expect_match(out, "1 sentence(s) in bold or italics cite no study", fixed = TRUE)
  expect_no_match(out, "not linked to a verified record", fixed = TRUE)
  audit <- paste(harnessr:::audit_sentences(s), collapse = "\n")
  expect_match(audit, "1 sentence(s) in bold or italics", fixed = TRUE)
  expect_match(audit, "Statins save lives", fixed = TRUE)
  expect_no_match(audit, "1 sentence(s) cite no study, or only", fixed = TRUE)
  expect_identical(syn("One trial enrolled 120 [study 1]. *Most improved.* It rose [study 1].")$sentences$flag,
                   c(NA, apart, NA))
  # Alone in its paragraph or last in it, or bold only in part, it is a sentence like any other.
  for (x in c("**Statins save lives.**\n\nOne trial enrolled 120 people [study 1].",
              "Statins save **lives.** One trial enrolled 120 people [study 1].")) {
    s <- syn(x)
    expect_identical(s$sentences$flag, c("cites no study", NA), info = x)
    expect_identical(harnessr:::repair_flag_count(s), 1L, info = x)
  }
  expect_identical(syn("One trial enrolled 120 [study 1]. **Statins save lives.**")$sentences$flag,
                   c(NA, "cites no study"))
  # A revision that takes a claim out of its citation this way is still refused.
  before <- "The drug helped [study 1]. One trial enrolled 120 people [study 1]."
  after <- "**The drug helped all.** One trial enrolled 120 people [study 1]."
  expect_false(harnessr:::strength_guard(before, after)$ok)
  expect_false(is.na(harnessr:::citation_shift(before, after)))
})
