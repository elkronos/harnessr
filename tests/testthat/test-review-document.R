# Ordinary text around the signs, lists and powers the document checks read.

numbers <- function(s) harnessr:::quote_numbers(s)
backs <- function(quote, source) isTRUE(harnessr:::span_match(quote, source)$verified)
falls <- function(s) harnessr:::signed_values(s)$fall

test_that("a comma pair with a number after it is read, whatever stands before", {
  for (s in c("Doses were 5,10 and 20 mg.", "Mean scores were 1,2 and 3 in the arms.",
              "Mean stay was 3,5 or 7 nights.", "The mean was 2,5; 40 patients were enrolled.",
              "Mean was 2,5, 40 patients took part.", "The scores were 0,5 and 6 overall.")) {
    expect_false(anyNA(numbers(s)), info = s)
  }
  expect_true(all(c(5, 10, 20) %in% numbers("Doses were 5,10 and 20 mg.")))
  expect_false(5 %in% numbers("The mean was 2,5; 40 patients were enrolled."))
  row <- data.frame(document = "a.pdf", status = "ok", effect = "Doses were 5,10 and 20 mg.")
  client <- hr_mock_client(function(m, p) "Doses were 5,10 and 20 mg [study 1].")
  out <- suppressWarnings(gr_synthesise(row, question = "Q?", outline = c(F = "x"), client = client,
                                        cite_style = "marker"))
  expect_true(all(out$figures$backed))
})

test_that("degrees of freedom are a list, a measurement or a rate is not", {
  expect_true(all(c(1, 48) %in% numbers("The test gave F(1,48) = 7.2.")))
  expect_true(all(c(1, 2) %in% numbers("In phase 1/2 dose finding, 30 enrolled.")))
  expect_false(132 %in% numbers("Mean pressure was 132,6 mmHg."))
  # A rate of people or events is one figure.
  for (s in c("There were 132,6 cases per 1000.", "There were 12,45 deaths per 100 000 people.",
              "There were 12,45 cases in 100 000.", "The rate was 12,45 deaths/1000.",
              "A mean of 12,45 events was seen.", "Duration, days 4,8 (1,2) in all.",
              "There were 1,5 events per patient.")) {
    expect_false(any(c(132, 6, 12, 45, 1, 5, 4, 8) %in% numbers(s)), info = s)
  }
  expect_false(38 %in% numbers("The means were 45,2 and 38,4 respectively."))
})

test_that("a count keeps its figure before a unit that divides, a rate does not", {
  for (s in c("5.6 x 10^9/L", "5.6 \u00d7 10\u2079 cells/L", "5.6 x 10^3 per microlitre",
              "5.6 \u00d7 10\u2079 L\u207b\u00b9", "5.6 x 10^9/L (mean age 4,2)")) {
    expect_true(5.6 %in% numbers(paste("White cells were", s)), info = s)
  }
  for (s in c("3.2 \u00d7 10\u207b\u2075/site/year", "3.2 x 10^-5 per base",
              "3,2 \u00d7 10\u207b\u2075 pro Jahr")) {
    got <- numbers(paste("The rate was", s))
    expect_false(3.2 %in% got, info = s)
    expect_true(any(abs(got - 3.2e-5) < 1e-12), info = s)
  }
  expect_false(5 %in% numbers("There were 5 \u00d7 10^6 copies per ml."))
})

test_that("the dash of a list item, a range or a count is no sign", {
  q <- "18 years or older"
  for (s in c("Inclusion criteria were:\n\n- 18 years or older\n- 6 months of symptoms",
              "The criteria are\n\n- 18 years or older\n- 6 months of symptoms",
              "The age was\n\u2013 18 years or older\n\u2013 any sex")) {
    expect_true(backs(q, s), info = s)
  }
  expect_true(backs("40 mg daily", "Doses ranged from 20 mg \u2212 40 mg daily."))
  expect_true(backs("58 participants", "Drug \u2212 60 participants; control group \u2212 58 participants."))
  expect_true(backs("3 dropouts left 42", "The total minus 3 dropouts left 42."))
  # A sign that wrapped to the next line, or stands after a bracket, is one.
  for (s in c("The mean change was\n- 0.41 points in all.", "Difference (MD) \u2212 0.41 points in all.",
              "Change (%) \u2212 0.41 points in all.", "The change was \u2212 0.41 points in all.")) {
    expect_false(backs("0.41 points in all.", s), info = s)
  }
  # Nor is one before a count of deaths, after a time or a dose, or down a column.
  m <- "\u2212 "
  expect_false(backs("12 deaths per 1000", paste0("The risk difference was ", m, "12 deaths per 1000.")))
  expect_false(backs("1,200 people", "Net migration was minus 1,200 people."))
  expect_false(backs("0.41 points", paste0("The mean change at 12 weeks ", m, "0.41 points.")))
  expect_false(backs("3.2 kg", paste0("Weight change at 10 mg ", m, "3.2 kg.")))
  column <- paste0("Change:\n", m, "0.41 points (drug)\n", m, "0.12 points (placebo)")
  expect_false(backs("0.41 points", column))
  expect_false(backs("0.12 points", column))
  expect_false(backs("15 (5)", paste0("Change:\n", m, "12 (4)\n", m, "15 (5)")))
  expect_false(backs("3.2 kg", paste0("The change at week 12 ", m, "3.2 kg.")))
  expect_false(backs("12 events", paste0("Change in placebo ", m, "12 events per 1000.")))
  expect_true(backs("15 years", paste0("Aged 12 ", m, "15 years.")))
  # A hyphen with a space after it, in the words an estimate is given with.
  for (s in c("It ranged from - 0.41 points up.", "It averaged - 0.41 points.", "Change: - 0.41 points.",
              "Risk difference \u2013 0.41 points.", "Confidence interval - 0.41 points up.",
              "At 12 weeks - 0.41 points.", "It was about - 0.41 points.")) {
    expect_false(backs("0.41 points", s), info = s)
  }
  for (s in c("The saving was -US$1200 each.", "The saving was \u2212EUR 1200 each.",
              "The saving was - US$1200 each.")) {
    expect_false(backs("1200 each", s), info = s)
  }
  expect_false(backs("US$1200 each", "The saving was -US$1200 each."))
  expect_true(backs("US$1200 each", "The cost was US$1200 each."))
  expect_false(backs("0.12", paste0("Mean change\n", m, "0.41\n", m, "0.12\nNext.")))
})

test_that("one verb says the fall of both arms, and other plain wordings are read", {
  expect_identical(falls("Mean reductions were 12.4 in the drug group and 5.1 in the placebo group."),
                   c(TRUE, TRUE))
  expect_identical(falls("Weight loss (kg) was 3.2 in the diet arm and 1.1 in controls."), c(TRUE, TRUE))
  for (s in c("The weight lost was 3.2 kg.", "Lung volume declined at a rate of 45 mL per year.",
              "The group reported less pain (MD 1.2).", "The correlation was inverse (r = 0.34).",
              "A fall in haemoglobin of more than 20 g/L was seen.")) {
    expect_true(all(falls(s)), info = s)
  }
  expect_true(falls("It was reduced from 130 to 92 mg/dL, a change of 38 mg/dL.")[3])
  # Still none of these says the figure is a fall.
  for (s in c("In lower back pain the change was 3.4 units.", "Lower back pain (MD 3.4) was scored.",
              "Weight loss trials reported 3.4 points.", "Less than half (MD 1.2) replied.")) {
    expect_false(any(falls(s)), info = s)
  }
  expect_identical(falls("A fall of 5.1 in the drug group and a rise of 3.2 in the placebo group."),
                   c(TRUE, FALSE))
  expect_identical(falls("Weight fell by 3.2 kg in the diet arm versus +1.1 kg in controls."),
                   c(TRUE, FALSE))
})

test_that("a scaled decimal comma in a row backs its own scale only", {
  flagged <- function(row, text) {
    r <- data.frame(document = "a.pdf", status = "ok", effect = row)
    client <- hr_mock_client(function(m, p) paste(text, "[study 1]."))
    any(!suppressWarnings(gr_synthesise(r, question = "Q?", outline = c(F = "x"), client = client,
                                        cite_style = "marker"))$figures$backed)
  }
  expect_true(flagged("45,2 million", "Revenue was 45,2 billion dollars"))
  expect_false(flagged("45,2 million", "Revenue was 45.2 million dollars"))
  expect_false(flagged("45,2", "Revenue was 45.2 million dollars"))
})
