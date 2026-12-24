# Quotations: an elision that ends at an abbreviation, and one that starts at
# the dash of a range or a name.

found <- function(quote, text) isTRUE(harnessr:::span_match(quote, text)$verified)

test_that("an elision that ends at an abbreviation cannot hide a negation", {
  refused <- list(
    c("The drug did ... reduce mortality.", "The drug did not in the U.S. reduce mortality."),
    c("The drug did ... reduce mortality.", "The drug did not in the USA reduce mortality."),
    c("Pain was ... placebo at week 12.",
      "Pain was not lower with the drug vs. placebo at week 12."),
    c("Pain was ... Placebo Forte at week 12.",
      "Pain was not lower with the drug vs. Placebo Forte at week 12."),
    c("The gain was ... Smith in 2019.", "The gain was not seen by Dr. Smith in 2019."),
    c("The dose was ... patients kept 5 mg.", "The dose was not changed, i.e. patients kept 5 mg."),
    c("Benefit was seen ... in women.",
      "Benefit was seen in men but was not found by Smith et al. in women."),
    c("Deaths ... 45 of them in men.", "Deaths were not counted in the U.S. 45 of them in men."),
    c("Revenue ... rose 30%.", "Revenue fell. Sales at Beta Inc. rose 30%."),
    c("Revenue ... rose 30%.", "Revenue fell 12%. Costs rose 30%."),
    c("Revenue ... rose 30%.", "Revenue fell in the U.S. Costs rose 30%."),
    # A digit may start the next sentence, so no elision crosses the stop.
    c("Costs rose ... went bankrupt.", "Costs rose for Acme Inc. 45 rivals went bankrupt."),
    c("The arm was ... in men.", "The arm was not given vitamin C. The p53 level fell in men."))
  for (r in refused) expect_false(found(r[1], r[2]), info = paste(r, collapse = " <- "))
})

test_that("faithful elisions around abbreviations verify", {
  kept <- list(
    c("Mortality in the U.S. ... fell by 12% in one year.",
      "Mortality in the U.S. cohort of adults fell by 12% in one year."),
    c("Pain vs. ... was lower by 2 points.",
      "Pain vs. the control group on day 3 was lower by 2 points."),
    c("Smith et al. ... found lower mortality.",
      "Smith et al. in their large trial found lower mortality."),
    c("Sales fell ... The rest of the world grew by 4%.",
      "Sales fell in the U.S. The rest of the world grew by 4%."),
    c("The drug worked ... The rest of the world bought it.",
      "The drug worked. It was not sold in the U.S. The rest of the world bought it."),
    c("We met ... Patients were then seen daily.",
      "We met at 5 p.m. Patients were then seen daily."),
    c("The drug worked ... Costs rose.", "The drug worked. It was not cheap. Costs rose."),
    c("The drug did not in the U.S. reduce mortality.",
      "The drug did not in the U.S. reduce mortality."))
  for (r in kept) expect_true(found(r[1], r[2]), info = paste(r, collapse = " <- "))
})

test_that("two passages with no elision mark are held to the same rule", {
  join <- function(a, b, text) harnessr:::unmarked_join_ok(a, b, harnessr:::match_source(text))
  expect_false(join("the drug did", "reduce mortality",
                    "The drug did not in the U.S. reduce mortality by 5 points."))
  expect_false(join("the drug did", "reduce mortality",
                    "The drug did not in the USA reduce mortality by 5 points."))
  expect_true(join("the trial enrolled", "240 patients were randomised",
                   "The trial enrolled no children. In total, 240 patients were randomised."))
  expect_true(join("sales fell", "world grew",
                   "Sales fell, and not in the U.S. The rest of the world grew."))
})

test_that("a quotation does not start at the dash of a range or a name", {
  refused <- list(c("-12% of", "It fell in 3-12% of patients"),
                  c("-12% of", "It fell in 3%-12% of patients"),
                  c("-30 mg", "a 20\u201330 mg dose"),
                  c("-19 patients rose sharply", "COVID-19 patients rose sharply"))
  for (r in refused) expect_false(found(r[1], r[2]), info = paste(r, collapse = " <- "))
  kept <- list(c("-12% of", "It fell in 3 -12% of patients"), c("-12% of", "change was -12% of"),
               c("-12 of", "a list\n-12 of"), c("-12 of", "change=-12 of"), c("-12 of", "(-12 of)"),
               c("-12 of", "-12 of"), c("-12 of", "a change of \u221212 of"),
               c("3-12% of", "It fell in 3-12% of patients"),
               c("COVID-19 patients", "All COVID-19 patients rose"))
  for (r in kept) expect_true(found(r[1], r[2]), info = paste(r, collapse = " <- "))
})
