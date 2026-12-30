# gr_label_sheet() and gr_read_labels(): sheets written blind, filled by
# hand, and read back strictly.

labels_tmp <- function(name) {
  dir <- tempfile("labels-")
  dir.create(dir)
  file.path(dir, name)
}

# What a person does in a spreadsheet: open the sheet, type into the
# decision columns, save it as CSV.
labels_fill <- function(file, ...) {
  s <- utils::read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character",
                       check.names = FALSE, na.strings = "")
  vals <- list(...)
  for (col in names(vals)) s[[col]] <- vals[[col]]
  utils::write.csv(s, file, row.names = FALSE, na = "", fileEncoding = "UTF-8")
  invisible(s)
}

labels_qa_items <- function() {
  data.frame(document = c("a.pdf", "a.pdf", "b.pdf", "c.pdf"),
             question = c("What was revenue?", "Who audited it?", "When did it start?",
                          "How many sites?"),
             answer = c("45.2 million", "Not stated", "2019", "12"),
             score = c(0.9, 0.2, 0.7, 0.6),
             split = "calibration",
             stringsAsFactors = FALSE)
}

test_that("a QA sheet round-trips, typed, with the items joined back", {
  items <- labels_qa_items()
  path <- labels_tmp("qa.csv")
  sheet <- gr_label_sheet("qa", items, path = path)
  expect_true(file.exists(path))
  guide <- sub("[.]csv$", "_instructions.txt", path)
  expect_true(file.exists(guide))
  expect_true(any(grepl("answerable", readLines(guide))))
  expect_identical(attr(sheet, "paths"), c(path, guide))
  expect_identical(sheet$item_id, c("qa-0001", "qa-0002", "qa-0003", "qa-0004"))

  labels_fill(path, answerable = c("Yes", "no", "y", ""),
              answer = c("45.2 million dollars", "", "March 2019", ""),
              quote = c("Revenue was 45.2 million", "", "", ""))
  lab <- gr_read_labels(path, "qa", items = items)
  expect_identical(lab$item_id, sheet$item_id)
  expect_identical(lab$answerable, c(TRUE, FALSE, TRUE, NA))
  expect_identical(lab$answer, c("45.2 million dollars", NA, "March 2019", NA))
  expect_identical(attr(lab, "unlabelled"), 1L)
  expect_identical(attr(lab, "label_kind"), "qa")
  # The design and model columns come back from `items`, not from the sheet.
  expect_identical(lab$split, rep("calibration", 4))
  expect_identical(lab$score, items$score)
  # The items' `answer` is the model's, kept beside the person's.
  expect_identical(lab$model_answer, items$answer)
})

test_that("a blind sheet has no model output and no sampling details", {
  items <- labels_qa_items()
  items$model_reason <- "because"
  blind <- gr_label_sheet("qa", items)
  expect_identical(names(blind), c("item_id", "document", "question", "answerable", "answer",
                                   "quote", "note"))
  expect_true(all(is.na(blind$answer)))

  open <- gr_label_sheet("qa", items, blind = FALSE)
  expect_true(all(c("model_answer", "model_score", "model_reason") %in% names(open)))
  expect_identical(open$model_answer, items$answer)
  expect_false("split" %in% names(open))
  expect_false("model_split" %in% names(open))
  expect_true(all(is.na(open$answer)))
})

test_that("a screening sheet reads back as a reference gr_calibrate() takes", {
  tab <- data.frame(document = paste0("d", 1:6, ".pdf"),
                    decision = c("include", "exclude", "exclude", "unclear", "exclude",
                                 "include"),
                    reason = "r", stringsAsFactors = FALSE)
  items <- data.frame(document = tab$document, title = paste("Title", 1:6),
                      decision = tab$decision, stringsAsFactors = FALSE)
  path <- labels_tmp("screen.csv")
  sheet <- gr_label_sheet("screening", items, path = path, reviewers = 2)
  files <- paste0(sub("[.]csv$", "", path), c("_r1.csv", "_r2.csv"))
  expect_true(all(file.exists(files)))
  expect_identical(attr(sheet, "paths")[1:2], files)
  # Neither reviewer sees the model's decision or the other's.
  one <- utils::read.csv(files[1], fileEncoding = "UTF-8-BOM", colClasses = "character")
  expect_false(any(c("decision", "model_decision") %in% names(one)))
  expect_identical(unique(one$reviewer), "1")

  labels_fill(files[1], human_decision = c("include", "exclude", "exclude", "include",
                                           "exclude", "include"))
  labels_fill(files[2], human_decision = c("INCLUDE", "exclude", "exclude", "exclude",
                                           "exclude", "include"))
  lab <- gr_read_labels(files, "screening", items = items)
  expect_identical(lab$reviewer, rep(c("1", "2"), each = 6))
  expect_identical(lab$human_decision[1], "include")
  expect_identical(lab$human_decision[7], "include")

  ref <- gr_reference_consensus(lab, rule = "any_include")
  expect_identical(ref$human_decision,
                   c("include", "exclude", "exclude", "include", "exclude", "include"))
  cal <- suppressWarnings(gr_calibrate(structure(list(table = tab), class = "gr_screening"),
                                       ref, min_positives = 1))
  expect_s3_class(cal, "gr_calibration")
  expect_false(is.null(cal$reviewers))
})

test_that("a blind reference key survives a screening sheet", {
  tab <- data.frame(document = paste0("d", 1:6, ".pdf"),
                    decision = c("include", "exclude", "exclude", "unclear", "exclude",
                                 "include"),
                    reason = "r", stringsAsFactors = FALSE)
  ref <- gr_reference(structure(list(table = tab), class = "gr_screening"), n = 2,
                      of = "excluded", seed = 1)
  sheet <- gr_label_sheet("screening", as.data.frame(ref))
  expect_identical(sheet$sampled_from, ref$sampled_from)
  # A plain frame name would say what the model decided, so it goes on the
  # sheet as a key instead.
  plain <- gr_reference(structure(list(table = tab), class = "gr_screening"), n = 2,
                        of = "excluded", seed = 1, blind = FALSE)
  keyed <- gr_label_sheet("screening", as.data.frame(plain))
  expect_false(any(c("frame_n", "screened_n") %in% names(keyed)))
  expect_false(any(keyed$sampled_from == "excluded"))
  key <- harnessr:::frame_unkey(keyed$sampled_from[1])
  expect_identical(key[c("of", "frame_n", "screened_n")],
                   list(of = "excluded", frame_n = 3L, screened_n = 6L))
})

test_that("a blind stacked sheet read back without items keeps its frame", {
  dec <- c(rep("include", 60), rep("unclear", 20), rep("exclude", 320))
  tab <- data.frame(document = sprintf("d%03d.pdf", seq_along(dec)), decision = dec,
                    reason = "r", stringsAsFactors = FALSE)
  scr <- structure(list(table = tab), class = "gr_screening")
  ref <- gr_reference(scr, n = 60, of = "stacked", seed = 2, blind = FALSE)
  kept <- which(ref$stratum == "kept")
  ref$human_decision <- "exclude"
  ref$human_decision[kept[seq(1, length(kept), by = 2)]] <- "include"
  ref$human_decision[which(ref$stratum == "excluded")[1:3]] <- "include"
  items <- as.data.frame(ref)
  items$human_decision <- NULL

  path <- labels_tmp("stacked.csv")
  sheet <- gr_label_sheet("screening", items, path = path)
  expect_false(any(c("stratum", "inclusion_prob", "frame_n") %in% names(sheet)))
  labels_fill(path, human_decision = ref$human_decision)
  lab <- gr_read_labels(path, "screening")
  cal <- gr_calibrate(scr, lab)
  # 40 of the 80 kept are eligible, and 3 of the 60 drawn from 320 excluded,
  # weighted up to 16: recall 40 / 56.
  expect_equal(cal$recall$estimate, 40 / 56)
  expect_equal(cal$recall, gr_calibrate(scr, ref)$recall)
  expect_equal(gr_calibrate(scr, gr_read_labels(path, "screening", items = items))$recall,
               cal$recall)

  # Without what a stacked key needs, the frame is left off with a warning.
  items$inclusion_prob <- NULL
  expect_warning(bare <- gr_label_sheet("screening", items), class = "gr_labels_missing")
  expect_false("sampled_from" %in% names(bare))
})

test_that("an extraction sheet round-trips into gr_extract_agreement()", {
  fields <- gr_fields(
    design = gr_field("Study design", type = "enum", values = c("rct", "cohort")),
    n = gr_field("Number randomised", type = "integer"),
    funded = gr_field("Industry funding declared", type = "boolean")
  )
  items <- data.frame(document = c("a.pdf", "b.pdf", "c.pdf"), stringsAsFactors = FALSE)
  path <- labels_tmp("extract.csv")
  sheet <- gr_label_sheet("extraction", items, path = path, fields = fields)
  expect_identical(names(sheet), c("item_id", "document", "design", "n", "funded", "note"))
  guide <- readLines(sub("[.]csv$", "_instructions.txt", path))
  expect_true(any(grepl("n (integer): Number randomised", guide, fixed = TRUE)))

  labels_fill(path, design = c("RCT", "cohort", ""), n = c("120", "not reported", ""),
              funded = c("yes", "no", ""))
  lab <- gr_read_labels(path, "extraction", fields = fields)
  expect_identical(lab$n, c("120", "not reported", NA))
  expect_identical(attr(lab, "unlabelled"), 1L)

  model <- data.frame(document = c("a.pdf", "b.pdf"), design = c("rct", "cohort"),
                      n = c(120, NA), funded = c(TRUE, FALSE))
  ag <- gr_extract_agreement(model, lab[1:2, ], fields = fields, B = 0)
  expect_identical(ag$table$percent_agreement[ag$table$field == "design"], 1)
  expect_identical(ag$table$percent_agreement[ag$table$field == "funded"], 1)

  # Without a schema, every column that is not the sheet's own is a field.
  lab2 <- gr_read_labels(path, "extraction")
  expect_true(all(c("design", "n", "funded") %in% names(lab2)))
})

test_that("a calibration sheet gives a graded set with clusters", {
  items <- labels_qa_items()
  items$item_id <- c("c1", "c2", "c3", "c4")
  blind <- gr_label_sheet("calibration", items)
  expect_false("correct" %in% names(blind))
  open <- gr_label_sheet("calibration", items, blind = FALSE)
  expect_true(all(c("correct", "model_answer") %in% names(open)))

  open$answerable <- c("yes", "no", "yes", "no")
  open$answer <- c("45.2 million", NA, "2019", NA)
  open$correct <- c("1", "0", "true", "FALSE")
  lab <- gr_read_labels(open, "calibration", items = items)
  expect_identical(lab$correct, c(TRUE, FALSE, TRUE, FALSE))
  expect_identical(lab$cluster, items$document)
  expect_identical(lab$score, items$score)
})

test_that("a judge sheet reads pass and fail and counts them", {
  items <- data.frame(item_id = sprintf("j%d", 1:3), question = "Is it supported?",
                      candidate = c("x", "y", "z"), verdict = c("pass", "pass", "fail"),
                      stringsAsFactors = FALSE)
  sheet <- gr_label_sheet("judge", items)
  expect_true(all(is.na(sheet$verdict)))
  sheet$verdict <- c("Pass", "fail", "")
  old <- hr_options(verbose = TRUE)
  on.exit(hr_options(old), add = TRUE)
  expect_message(lab <- gr_read_labels(sheet, "judge"), "1 pass, 1 fail.*at least 50")
  expect_identical(lab$verdict, c("pass", "fail", NA))
  # With the items, the judge's own verdicts come back beside the person's.
  lab <- suppressMessages(gr_read_labels(sheet, "judge", items = items))
  expect_identical(lab$verdict, c("pass", "fail", NA))
  expect_identical(lab$model_verdict, items$verdict)
})

test_that("invalid values stop with the sheet, row and item named", {
  items <- labels_qa_items()
  path <- labels_tmp("bad.csv")
  gr_label_sheet("qa", items, path = path)
  labels_fill(path, answerable = c("yes", "no", "maybe", "yes"),
              answer = c("45.2 million", "", "", ""))
  err <- tryCatch(gr_read_labels(path, "qa"), gr_bad_labels = function(e) e)
  expect_s3_class(err, "gr_bad_labels")
  expect_match(conditionMessage(err), "bad.csv row 4 \\(item 'qa-0003'\\): `answerable` must be yes or no; found 'maybe'")
  expect_match(conditionMessage(err), "row 5 \\(item 'qa-0004'\\): `answerable` is yes but `answer` is empty")
  expect_identical(err$problems$row, c(4L, 5L))

  ext <- labels_tmp("ext.csv")
  fields <- gr_fields(n = gr_field("Number randomised", type = "integer"),
                      arm = gr_field("Arm", type = "enum", values = c("a", "b")))
  gr_label_sheet("extraction", data.frame(document = c("x.pdf", "y.pdf")), path = ext,
                 fields = fields)
  labels_fill(ext, n = c("about a hundred", "40"), arm = c("a", ""))
  expect_error(gr_read_labels(ext, "extraction", fields = fields),
               "row 2 \\(item 'extraction-0001'\\): `n` must be a whole number", class = "gr_bad_labels")
  expect_error(gr_read_labels(ext, "extraction", fields = fields),
               "row 3 \\(item 'extraction-0002'\\): `arm` is empty", class = "gr_bad_labels")

  contra <- gr_label_sheet("qa", items[1:3, ])
  contra$answerable <- c("no", "no", "no")
  contra$answer <- c("something", NA, NA)
  expect_error(gr_read_labels(contra, "qa"),
               "row 2 \\(item 'qa-0001'\\): `answerable` is no but `answer` is filled",
               class = "gr_bad_labels")

  scr <- gr_label_sheet("screening", data.frame(document = c("p", "q")))
  scr$human_decision <- c("include", "maybe")
  expect_error(gr_read_labels(scr, "screening"),
               "row 3 \\(item 'screening-0002'\\): `human_decision` must be include or exclude",
               class = "gr_bad_labels")
})

test_that("rows are numbered as the spreadsheet numbers them, empty rows skipped", {
  items <- labels_qa_items()
  path <- labels_tmp("gaps.csv")
  # An empty line after the second item, and an all-empty row at the end.
  fill_with_gaps <- function(answerable) {
    gr_label_sheet("qa", items, path = path, overwrite = TRUE)
    labels_fill(path, answerable = answerable, answer = c("45.2 million", "", "", ""))
    lines <- readLines(path, encoding = "UTF-8")
    writeLines(c(lines[1:3], "", lines[4:5], ",,,,,,"), path, useBytes = TRUE)
  }
  fill_with_gaps(c("yes", "no", "maybe", "no"))
  err <- tryCatch(gr_read_labels(path, "qa", items = items), gr_bad_labels = function(e) e)
  expect_identical(nrow(err$problems), 1L)
  expect_match(conditionMessage(err), "gaps.csv row 5 \\(item 'qa-0003'\\)")

  fill_with_gaps(c("yes", "no", "no", "no"))
  lab <- gr_read_labels(path, "qa", items = items)
  expect_identical(lab$item_id, c("qa-0001", "qa-0002", "qa-0003", "qa-0004"))
  expect_identical(lab$answerable, c(TRUE, FALSE, FALSE, FALSE))
})

test_that("ids are checked against each other and against the items", {
  items <- labels_qa_items()
  sheet <- gr_label_sheet("qa", items)
  dup <- sheet
  dup$item_id[2] <- "qa-0001"
  expect_error(gr_read_labels(dup, "qa"), "row 3 .*appears more than once",
               class = "gr_bad_labels")
  stray <- sheet
  stray$item_id[4] <- "qa-0099"
  expect_error(gr_read_labels(stray, "qa", items = items),
               "row 5 \\(item 'qa-0099'\\): item 'qa-0099' is not one of `items`",
               class = "gr_bad_labels")
  blank <- sheet
  blank$item_id[1] <- " "
  expect_error(gr_read_labels(blank, "qa"), "row 2 .*`item_id` is empty",
               class = "gr_bad_labels")
  expect_warning(gr_read_labels(sheet[1:3, ], "qa", items = items), "qa-0004",
                 class = "gr_labels_missing")
  expect_error(gr_read_labels(sheet, "screening"), "not a screening sheet",
               class = "gr_bad_labels")
})

test_that("accented text and leading zeros survive the file", {
  items <- data.frame(item_id = c("007", "010"), document = c("\u00e9vora.pdf", "b.pdf"),
                      question = c("Qu\u00e9?", "Why?"), stringsAsFactors = FALSE)
  path <- labels_tmp("utf.csv")
  gr_label_sheet("qa", items, path = path)
  labels_fill(path, answerable = c("no", "no"))
  lab <- gr_read_labels(path, "qa", items = items)
  expect_identical(lab$item_id, c("007", "010"))
  expect_identical(lab$document[1], "\u00e9vora.pdf")
  expect_identical(lab$question[1], "Qu\u00e9?")
})

test_that("bad settings stop with gr_bad_setting", {
  items <- labels_qa_items()
  expect_error(gr_label_sheet("qa", items[, "question", drop = FALSE]), "`document`",
               class = "gr_bad_setting")
  expect_error(gr_label_sheet("extraction", data.frame(document = "a")), "fields",
               class = "gr_bad_setting")
  expect_error(gr_label_sheet("extraction", data.frame(document = c("a", "a")), fields = "n"),
               "one row per document", class = "gr_bad_setting")
  expect_error(gr_label_sheet("extraction", data.frame(document = "a"), fields = "note"),
               "clash", class = "gr_bad_setting")
  # Another kind's decision column would not read back as a field.
  expect_error(gr_label_sheet("extraction", data.frame(document = "a"),
                              fields = c("answer", "z")),
               "'answer'.*clash", class = "gr_bad_setting")
  expect_error(gr_label_sheet("qa", items, reviewers = 0), class = "gr_bad_setting")
  expect_error(gr_label_sheet("qa", items, blind = NA), class = "gr_bad_setting")
  expect_error(gr_read_labels(labels_tmp("none.csv"), "qa"), "No sheet",
               class = "gr_bad_setting")
  expect_error(gr_read_labels(items, "quiz"), class = "gr_bad_setting")
})

test_that("an id-like column is not taken for the ids, so a blind sheet stays blind", {
  # No item_id or id column: the ids are the kind and the row number, as
  # documented, not the reference answers in `ideal_answer`.
  qa <- data.frame(document = c("a.pdf", "a.pdf", "b.pdf"),
                   question = c("What was revenue?", "Who audited it?",
                                "When did the trial start?"),
                   ideal_answer = c("45.2 million dollars", "KPMG", "March 2019"))
  sheet <- gr_label_sheet("qa", qa)
  expect_identical(sheet$item_id, c("qa-0001", "qa-0002", "qa-0003"))
  expect_false(any(unlist(lapply(sheet, as.character)) %in% qa$ideal_answer, na.rm = TRUE))
})

test_that("a blind = FALSE calibration sheet read without items is a graded set", {
  items <- data.frame(item_id = sprintf("c%d", 1:4), document = c("a", "a", "b", "b"),
                      question = "q?", answer = c("x", "y", "z", "w"),
                      score = c(0.9, 0.2, 0.7, 0.4))
  open <- gr_label_sheet("calibration", items, blind = FALSE)
  path <- labels_tmp("cal.csv")
  suppressMessages(gr_label_sheet("calibration", items, path = path, blind = FALSE))
  labels_fill(path, answerable = c("yes", "no", "yes", "no"), answer = c("x", NA, "z", NA),
              correct = c("yes", "no", "yes", "no"))
  lab <- suppressMessages(gr_read_labels(path, "calibration"))
  # model_score went through the CSV as text; it comes back as the numbers
  # 0.9, 0.2, 0.7 and 0.4 the items had.
  expect_identical(lab$score, c(0.9, 0.2, 0.7, 0.4))
  expect_identical(lab$cluster, c("a", "a", "b", "b"))
  key <- list(served_model = "m", version = "1", task = "qa", format = "pdf",
              prompt_hash = "h", effort = NA, module = "it")
  cal <- hr_calibrate_signal("s", lab, key, seed = 1, B = 0)
  expect_identical(cal$n_items, 4L)
  # A logical score is written TRUE and FALSE and read back as 1 and 0.
  items$score <- c(TRUE, FALSE, TRUE, FALSE)
  open <- gr_label_sheet("calibration", items, blind = FALSE)
  open$answerable <- c("yes", "no", "yes", "no")
  open$answer <- c("x", NA, "z", NA)
  open$correct <- c("yes", "no", "yes", "no")
  expect_identical(suppressMessages(gr_read_labels(open, "calibration"))$score, c(1, 0, 1, 0))
})

# ---- pairwise sheets ---------------------------------------------------------

labels_pairs <- function(n = 40) {
  data.frame(item_id = sprintf("p%02d", seq_len(n)), question = "Which is right?",
             candidate_a = sprintf("Answer A%02d", seq_len(n)),
             candidate_b = sprintf("Answer B%02d", seq_len(n)),
             judge_verdict = "A", stringsAsFactors = FALSE)
}

test_that("a pairwise sheet shows the two texts in a blinded order behind a key", {
  items <- labels_pairs()
  sheet <- gr_label_sheet("pairwise", items)
  expect_identical(names(sheet), c("item_id", "question", "text_1", "text_2", "order_key",
                                   "preferred", "note"))
  # The candidates' own columns, and anything else in `items`, stay off it.
  expect_false(any(c("candidate_a", "candidate_b", "judge_verdict") %in% names(sheet)))
  b_first <- sheet$text_1 == items$candidate_b
  # Every row shows both texts once, in one order or the other.
  expect_true(all(ifelse(b_first, sheet$text_2 == items$candidate_a,
                         sheet$text_1 == items$candidate_a)))
  # Both orders occur, and the order is the same when the sheet is written
  # again: it comes from the row, not from the random state.
  expect_true(any(b_first) && any(!b_first))
  set.seed(99)
  expect_identical(gr_label_sheet("pairwise", items)$text_1, sheet$text_1)
  # The keys are opaque and of one length whichever order a row has.
  expect_true(all(grepl("^pk[0-9a-f]+$", sheet$order_key)))
  expect_length(unique(nchar(sheet$order_key)), 1L)
  # Without blind, other columns are copied as model_ columns, the order
  # is still blinded and the candidates are still not written as they are.
  open <- gr_label_sheet("pairwise", items, blind = FALSE)
  expect_true("model_judge_verdict" %in% names(open))
  expect_false(any(c("candidate_a", "candidate_b", "model_candidate_a") %in% names(open)))
  expect_identical(open$text_1, sheet$text_1)
  expect_error(gr_label_sheet("pairwise", items[, c("item_id", "candidate_a")]),
               class = "gr_bad_setting")
})

test_that("pairwise labels come back as A, B or tie in candidate order", {
  items <- labels_pairs(6)
  path <- labels_tmp("pairs.csv")
  sheet <- suppressMessages(gr_label_sheet("pairwise", items, path = path))
  expect_true(any(grepl("preferred", readLines(sub("[.]csv$", "_instructions.txt", path)))))
  # The person prefers whichever text is shown first on rows 1 to 4 and
  # calls rows 5 and 6 a tie. In candidate order, row i's answer is the
  # candidate its text_1 came from.
  labels_fill(path, preferred = c("1", "1", "1", "1", "tie", "TIE"))
  lab <- suppressMessages(gr_read_labels(path, "pairwise", items = items))
  first <- ifelse(sheet$text_1 == items$candidate_a, "A", "B")
  expect_identical(lab$shown_first, first)
  expect_identical(lab$preferred, c(first[1:4], "tie", "tie"))
  # And text_2 on a row shown B first is candidate A.
  labels_fill(path, preferred = rep("2", 6))
  lab2 <- suppressMessages(gr_read_labels(path, "pairwise"))
  expect_identical(lab2$preferred, ifelse(first == "A", "B", "A"))
  # The items' columns are joined back, so the candidates sit beside the label.
  expect_identical(lab$candidate_a, items$candidate_a)
})

test_that("pairwise labels feed hr_judge_validate with ties counted as negative", {
  # 60 pairs where people prefer A, 30 where they prefer B and 30 ties.
  # The judge agrees on every A and B pair and calls every tie "A".
  # Positive is "A": human positives 60, negatives 60 (B and tie).
  # Judge positives: the 60 A pairs and the 30 ties. Sensitivity 60/60 = 1,
  # specificity 30/60 = 0.5: the ties the judge called A are false positives.
  n <- 120
  items <- labels_pairs(n)
  sheet <- gr_label_sheet("pairwise", items)
  human <- rep(c("A", "B", "tie"), c(60, 30, 30))
  first <- ifelse(sheet$text_1 == items$candidate_a, "A", "B")
  sheet$preferred <- ifelse(human == "tie", "tie", ifelse(human == first, "1", "2"))
  lab <- suppressMessages(gr_read_labels(sheet, "pairwise"))
  expect_identical(lab$preferred, human)
  judge <- ifelse(human == "tie", "A", human)
  cfg <- hr_judge_config("mock-model", "Which answer is right?", mode = "pairwise")
  v <- hr_judge_validate(cfg, data.frame(judge = judge, human = lab$preferred),
                         positive = "A", B = 0)
  expect_identical(v$n_pos, 60L)
  expect_identical(v$n_neg, 60L)
  expect_equal(v$sensitivity$estimate, 1)
  expect_equal(v$specificity$estimate, 0.5)
})

test_that("a pairwise row with a bad value or a key from another row is refused", {
  items <- labels_pairs(4)
  sheet <- gr_label_sheet("pairwise", items)
  sheet$preferred <- c("1", "3", "tie", "2")
  err <- tryCatch(gr_read_labels(sheet, "pairwise"), gr_bad_labels = function(e) e)
  expect_s3_class(err, "gr_bad_labels")
  expect_match(conditionMessage(err), "1, 2 or tie")
  expect_identical(err$problems$item_id, "p02")
  # Keys swapped between rows 1 and 2, and one key typed over, are caught.
  sheet$preferred <- "1"
  sheet$order_key[1:2] <- sheet$order_key[2:1]
  sheet$order_key[4] <- "pk0000000000"
  err <- tryCatch(gr_read_labels(sheet, "pairwise"), gr_bad_labels = function(e) e)
  expect_identical(err$problems$item_id, c("p01", "p02", "p04"))
  expect_match(err$problems$problem[1], "order_key")
  # A sheet with no key column is not a pairwise sheet.
  sheet$order_key <- NULL
  expect_error(gr_read_labels(sheet, "pairwise"), "order_key", class = "gr_bad_labels")
})

test_that("the labels keep each sheet's path, SHA-256 and read time", {
  items <- labels_qa_items()
  path <- labels_tmp("src.csv")
  gr_label_sheet("qa", items, path = path, reviewers = 2)
  files <- paste0(sub("[.]csv$", "", path), c("_r1.csv", "_r2.csv"))
  labels_fill(files[1], answerable = c("yes", "no", "", ""), answer = c("45", "", "", ""))
  before <- Sys.time()
  lab <- suppressMessages(gr_read_labels(files, "qa", items = items))
  src <- attr(lab, "sources")
  expect_s3_class(src, "data.frame")
  expect_identical(names(src), c("path", "sha256", "read_utc"))
  expect_identical(src$path, files)
  bytes <- lapply(files, function(f) readBin(f, "raw", n = file.size(f)))
  expect_identical(src$sha256, vapply(bytes, digest::digest, character(1), algo = "sha256",
                                      serialize = FALSE))
  expect_false(identical(src$sha256[1], src$sha256[2]))
  expect_match(src$read_utc, "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z$")
  read_at <- as.POSIXct(src$read_utc[1], format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  expect_lt(abs(as.numeric(difftime(read_at, before, units = "secs"))), 60)
  # The columns are what they were before the attribute was added.
  expect_identical(names(lab)[1:3], c("item_id", "reviewer", "document"))

  sheet <- gr_label_sheet("qa", items)
  one <- suppressMessages(gr_read_labels(sheet, "qa"))
  expect_identical(attr(one, "sources")$path, NA_character_)
  expect_identical(attr(one, "sources")$sha256, NA_character_)
})

test_that("judge verdicts are checked against a rubric's levels, in its spelling", {
  r <- hr_rubric("Does the answer match the reference?", levels = c("Good", "Partial", "Bad"),
                 pass_levels = "Good")
  items <- data.frame(item_id = sprintf("j%d", 1:4), candidate = c("w", "x", "y", "z"),
                      stringsAsFactors = FALSE)
  sheet <- gr_label_sheet("judge", items)
  sheet$verdict <- c("good", " PARTIAL", "Bad", "")
  old <- hr_options(verbose = TRUE)
  on.exit(hr_options(old), add = TRUE)
  expect_message(lab <- gr_read_labels(sheet, "judge", rubric = r),
                 "'Good' 1, 'Partial' 1, 'Bad' 1\\..*1 in a pass level, 2 not")
  expect_identical(lab$verdict, c("Good", "Partial", "Bad", NA))
  expect_identical(attr(lab, "rubric"), r)
  expect_identical(attr(lab, "levels"), c("Good", "Partial", "Bad"))

  # Without a rubric the sheet is read as before: pass or fail only.
  expect_error(suppressMessages(gr_read_labels(sheet, "judge")), "pass or fail",
               class = "gr_bad_labels")

  # A value outside the levels is reported with its row and item.
  sheet$verdict[4] <- "fine"
  err <- tryCatch(gr_read_labels(sheet, "judge", rubric = r), gr_bad_labels = function(e) e)
  expect_s3_class(err, "gr_bad_labels")
  expect_match(conditionMessage(err),
               "row 5 \\(item 'j4'\\): `verdict` must be one of 'Good', 'Partial', 'Bad'; found 'fine'")
  expect_identical(err$problems$row, 5L)
})

test_that("levels that differ only in case are matched exactly", {
  sheet <- gr_label_sheet("judge", data.frame(candidate = c("x", "y", "z")))
  sheet$verdict <- c("A", "a", "B")
  lab <- suppressMessages(gr_read_labels(sheet, "judge", levels = c("A", "a", "B")))
  expect_identical(lab$verdict, c("A", "a", "B"))
  expect_null(attr(lab, "rubric"))
  sheet$verdict[3] <- "b"
  err <- tryCatch(gr_read_labels(sheet, "judge", levels = c("A", "a", "B")),
                  gr_bad_labels = function(e) e)
  expect_identical(err$problems$row, 4L)
  expect_match(err$problems$problem, "found 'b'")
  # Whole numbers are taken as strings, as hr_rubric() takes them.
  sheet$verdict <- c("5", "3", " 1")
  lab <- suppressMessages(gr_read_labels(sheet, "judge", levels = 5:1))
  expect_identical(lab$verdict, c("5", "3", "1"))
})

test_that("rubric and levels settings are checked", {
  r <- hr_rubric("Is it right?")
  sheet <- gr_label_sheet("judge", data.frame(candidate = "x"))
  expect_error(gr_read_labels(sheet, "judge", rubric = r, levels = c("pass", "fail")),
               "not both", class = "gr_bad_setting")
  expect_error(gr_read_labels(sheet, "judge", rubric = list(levels = "a")),
               "hr_rubric", class = "gr_bad_setting")
  expect_error(gr_read_labels(sheet, "judge", levels = "only"), "two verdicts",
               class = "gr_bad_setting")
  expect_error(gr_read_labels(sheet, "judge", levels = c("a", "a")), "each once",
               class = "gr_bad_setting")
  expect_error(gr_read_labels(sheet, "judge", levels = c("a", NA)), "none blank",
               class = "gr_bad_setting")
  qa <- gr_label_sheet("qa", labels_qa_items())
  expect_error(gr_read_labels(qa, "qa", rubric = r), "judge sheet", class = "gr_bad_setting")
  expect_error(gr_read_labels(qa, "qa", levels = c("a", "b")), "judge sheet",
               class = "gr_bad_setting")
  edited <- r
  edited$levels <- c("pass", "fail", "unsure")
  expect_error(gr_read_labels(sheet, "judge", rubric = edited),
               class = "hr_rubric_hash_mismatch")
})

# The sheets in fixtures/labels were written by the 0.7.0.9000 build at
# bf0e1ff, before `reviewers` took ids, from the items below. A number of
# reviewers must still give the same files, byte for byte.
test_that("a number of reviewers writes the same files as before", {
  qa <- data.frame(document = c("a.pdf", "a.pdf", "b.pdf"),
                   question = c("What was revenue?", "Who audited it, \"exactly\"?",
                                "Quand l'essai a-t-il commencé ?"),
                   model_answer = c("45.2 million", "Not stated", "2019"),
                   stringsAsFactors = FALSE)
  judge <- data.frame(item_id = c("j1", "j2"), question = "Is it supported?",
                      candidate = c("Yes, by table 2.", "No."), stringsAsFactors = FALSE)
  dir <- dirname(labels_tmp("x"))
  suppressMessages({
    gr_label_sheet("qa", qa, path = file.path(dir, "qa.csv"))
    gr_label_sheet("qa", qa, path = file.path(dir, "qa-open.csv"), blind = FALSE,
                   reviewers = 2)
    gr_label_sheet("judge", judge, path = file.path(dir, "judge.csv"), reviewers = 3)
  })
  want <- test_path("fixtures", "labels")
  expect_setequal(list.files(dir), list.files(want))
  probe <- withr::local_tempfile()
  writeLines("", probe)
  crlf <- file.size(probe) == 2
  bytes <- function(f) {
    b <- readBin(f, "raw", n = file.size(f))
    # writeLines() ends lines with CRLF on Windows.
    if (crlf) b <- b[b != as.raw(0x0d)]
    b
  }
  for (f in list.files(want)) {
    expect_identical(bytes(file.path(dir, f)), bytes(file.path(want, f)), label = f)
  }
})

test_that("reviewer ids name the files and fill the reviewer column", {
  items <- labels_qa_items()
  path <- labels_tmp("ids.csv")
  sheet <- suppressMessages(gr_label_sheet("qa", items, path = path,
                                           reviewers = c("r01", "ana-2")))
  files <- paste0(sub("[.]csv$", "", path), c("_r01.csv", "_ana-2.csv"))
  expect_true(all(file.exists(files)))
  expect_false(file.exists(sub("[.]csv$", "_r1.csv", path)))
  expect_identical(attr(sheet, "paths"),
                   c(files, sub("[.]csv$", "_instructions.txt", path)))
  expect_identical(sheet$reviewer, rep(c("r01", "ana-2"), each = 4))
  expect_identical(names(sheet)[1:2], c("item_id", "reviewer"))
  one <- utils::read.csv(files[2], fileEncoding = "UTF-8-BOM", colClasses = "character")
  expect_identical(unique(one$reviewer), "ana-2")
  guide <- readLines(sub("[.]csv$", "_instructions.txt", path))
  expect_true(any(grepl("ids_r01.csv, ids_ana-2.csv", guide, fixed = TRUE)))

  labels_fill(files[1], answerable = c("yes", "no", "", ""), answer = c("45", "", "", ""))
  lab <- suppressMessages(gr_read_labels(files, "qa", items = items))
  expect_identical(lab$reviewer, rep(c("r01", "ana-2"), each = 4))

  # One id still gets its own file and the column.
  solo <- labels_tmp("solo.csv")
  s1 <- suppressMessages(gr_label_sheet("qa", items, path = solo, reviewers = "r07"))
  expect_true(file.exists(sub("[.]csv$", "_r07.csv", solo)))
  expect_false(file.exists(solo))
  expect_identical(unique(s1$reviewer), "r07")
})

test_that("reviewer ids that are unsafe in a file name are refused", {
  items <- labels_qa_items()
  for (bad in list(c("r1", "../r2"), "a/b", "a\\b", "", " r1", "r 1", c("r1", NA), ".hidden",
                   character(0), "a:b")) {
    expect_error(gr_label_sheet("qa", items, reviewers = bad), class = "gr_bad_setting",
                 label = paste(deparse(bad), collapse = ""))
  }
  expect_error(gr_label_sheet("qa", items, reviewers = c("ana", "Ana")),
               "more than once", class = "gr_bad_setting")
  expect_error(gr_label_sheet("qa", items, reviewers = c("r1", "r1")),
               "more than once", class = "gr_bad_setting")
})

labels_rubric3 <- function() {
  hr_rubric("Does the summary keep the source's main finding?",
            levels = c("kept", "blurred", "lost"), pass_levels = "kept",
            anchors = c(kept = "States the finding as the source does.",
                        blurred = "Mentions the finding, but vaguely\nor with a wrong number.",
                        lost = "Leaves the finding out."),
            examples = data.frame(output = "Revenue rose.", grade = "blurred",
                                  why = "No figure."),
            id = "finding-kept", version = 2)
}

test_that("a judge sheet with a rubric shows its levels, text and hash", {
  r <- labels_rubric3()
  items <- data.frame(item_id = c("s1", "s2"), candidate = c("Up 4%.", "Up."),
                      stringsAsFactors = FALSE)
  path <- labels_tmp("graded.csv")
  sheet <- suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r))
  expect_identical(names(sheet), c("item_id", "candidate", "rubric_id", "rubric_sha256",
                                   "verdict", "note"))
  expect_identical(sheet$rubric_sha256, rep(r$rubric_sha256, 2))
  expect_identical(sheet$rubric_id, rep("finding-kept", 2))
  on_disk <- utils::read.csv(path, fileEncoding = "UTF-8-BOM", colClasses = "character")
  expect_identical(on_disk$rubric_sha256, rep(r$rubric_sha256, 2))

  guide <- readLines(sub("[.]csv$", "_instructions.txt", path), encoding = "UTF-8")
  expect_true("  verdict  one of: kept, blurred, lost" %in% guide)
  expect_true(any(grepl(r$rubric_sha256, guide, fixed = TRUE)))
  expect_true(any(grepl("'finding-kept' version 2", guide, fixed = TRUE)))
  expect_true("    Does the summary keep the source's main finding?" %in% guide)
  expect_true(all(c("  blurred", "    Mentions the finding, but vaguely",
                    "    or with a wrong number.") %in% guide))
  expect_true("Verdicts that count as a pass: kept" %in% guide)
  expect_true(all(c("Example 1, verdict blurred", "    Revenue rose.", "    No figure.") %in%
                    guide))
  expect_false(any(grepl("pass or fail", guide)))

  # A rubric without an id leaves rubric_id empty.
  plain <- suppressMessages(gr_label_sheet("judge", items, rubric = hr_rubric("Is it right?")))
  expect_identical(plain$rubric_id, c(NA_character_, NA_character_))
  expect_error(gr_label_sheet("qa", labels_qa_items(), rubric = r), "judge sheet",
               class = "gr_bad_setting")
})

test_that("a three-level sheet is written, filled and read back with its rubric", {
  r <- labels_rubric3()
  items <- data.frame(item_id = sprintf("s%d", 1:4), candidate = c("a", "b", "c", "d"),
                      stringsAsFactors = FALSE)
  path <- labels_tmp("three.csv")
  suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r,
                                  reviewers = c("r01", "r02")))
  files <- paste0(sub("[.]csv$", "", path), c("_r01.csv", "_r02.csv"))
  labels_fill(files[1], verdict = c("kept", "Blurred", "LOST", ""))
  labels_fill(files[2], verdict = c("kept", "kept", "lost", "blurred"))
  lab <- suppressMessages(gr_read_labels(files, "judge", rubric = r, items = items))
  expect_identical(lab$verdict, c("kept", "blurred", "lost", NA,
                                  "kept", "kept", "lost", "blurred"))
  expect_identical(lab$reviewer, rep(c("r01", "r02"), each = 4))
  expect_identical(attr(lab, "unlabelled"), 1L)

  # A value outside the levels is reported.
  labels_fill(files[2], verdict = c("kept", "kept", "pass", "blurred"))
  err <- tryCatch(gr_read_labels(files, "judge", rubric = r), gr_bad_labels = function(e) e)
  expect_s3_class(err, "gr_bad_labels")
  expect_identical(err$problems$sheet, "three_r02.csv")
  expect_identical(err$problems$row, 4L)
  expect_match(err$problems$problem, "one of 'kept', 'blurred', 'lost'; found 'pass'")

  # Read under another rubric, the hash on the sheet does not match.
  labels_fill(files[2], verdict = c("kept", "kept", "lost", "blurred"))
  other <- hr_rubric("Is the finding there?", levels = c("kept", "blurred", "lost"))
  err <- tryCatch(gr_read_labels(files, "judge", rubric = other), gr_bad_labels = function(e) e)
  expect_identical(nrow(err$problems), 8L)
  expect_match(err$problems$problem[1], "`rubric_sha256` is not the rubric's")
})

test_that("gr_labels_scores() turns judge labels into checked hr_scores", {
  r <- labels_rubric3()
  items <- data.frame(item_id = sprintf("s%d", 1:3), candidate = c("a", "b", "c"),
                      stringsAsFactors = FALSE)
  path <- labels_tmp("scored.csv")
  suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r,
                                  reviewers = c("r01", "r02")))
  files <- paste0(sub("[.]csv$", "", path), c("_r01.csv", "_r02.csv"))
  labels_fill(files[1], verdict = c("kept", "blurred", "lost"))
  labels_fill(files[2], verdict = c("Kept", "", "lost"))
  lab <- suppressMessages(gr_read_labels(files, "judge", rubric = r))
  s <- gr_labels_scores(lab)

  expect_s3_class(s, "hr_scores")
  expect_identical(names(s), c("item_id", "rater_id", "value", "status", "started_utc",
                               "completed_utc", "seconds", "row"))
  expect_identical(s$item_id, c("s1", "s2", "s3", "s1", "s3"))
  expect_identical(s$rater_id, c("r01", "r01", "r01", "r02", "r02"))
  expect_identical(s$value, c("kept", "blurred", "lost", "kept", "lost"))
  expect_identical(attr(s, "rubric_sha256"), r$rubric_sha256)
  expect_s3_class(attr(s, "scale"), "hr_rubric")
  expect_identical(attr(s, "dropped"), c(`not labelled` = 1L))
  expect_match(attr(s, "source"), "judge label sheets: scored_r01.csv, scored_r02.csv")
  # Several files: the SHA-256 of their sorted SHA-256 values, one per line.
  sha <- vapply(files, function(f) digest::digest(f, algo = "sha256", file = TRUE),
                character(1), USE.NAMES = FALSE)
  want <- digest::digest(paste0(sort(sha), "\n", collapse = ""), algo = "sha256",
                         serialize = FALSE)
  expect_identical(attr(s, "source_sha256"), want)
  rev_lab <- suppressMessages(gr_read_labels(rev(files), "judge", rubric = r))
  expect_identical(attr(gr_labels_scores(rev_lab), "source_sha256"), want)

  # One file: its own SHA-256, as hr_scores_read() gives for a file.
  one <- suppressMessages(gr_read_labels(files[1], "judge", rubric = r))
  expect_identical(attr(gr_labels_scores(one), "source_sha256"), sha[1])
})

test_that("gr_labels_scores() picks a scale and a column for each kind", {
  items <- labels_qa_items()
  path <- labels_tmp("qa-sc.csv")
  gr_label_sheet("qa", items, path = path)
  labels_fill(path, answerable = c("yes", "no", "yes", ""),
              answer = c("45", "", "2019", ""))
  lab <- suppressMessages(gr_read_labels(path, "qa"))
  s <- gr_labels_scores(lab)
  expect_identical(s$value, c("yes", "no", "yes"))
  expect_identical(s$rater_id, rep("1", 3))
  expect_identical(attr(s, "scale"), c("yes", "no"))
  expect_identical(attr(s, "source_sha256"),
                   digest::digest(path, algo = "sha256", file = TRUE))
  ans <- gr_labels_scores(lab, decision = "answer")
  expect_identical(ans$value, c("45", "2019"))
  expect_null(attr(ans, "scale"))

  judge <- gr_label_sheet("judge", data.frame(candidate = c("x", "y")))
  judge$verdict <- c("pass", "FAIL")
  j <- gr_labels_scores(suppressMessages(gr_read_labels(judge, "judge")))
  expect_identical(j$value, c("pass", "fail"))
  expect_identical(attr(j, "scale"), c("pass", "fail"))
  expect_match(attr(j, "source"), "a data frame")
  expect_match(attr(j, "source_sha256"), "^[0-9a-f]{64}$")
  lv <- gr_labels_scores(suppressMessages(gr_read_labels(judge, "judge",
                                                         levels = c("pass", "fail", "unsure"))))
  expect_identical(attr(lv, "scale"), c("pass", "fail", "unsure"))

  ext <- gr_label_sheet("extraction", data.frame(document = c("x.pdf", "y.pdf")),
                        fields = c("n", "arm"))
  ext$n <- c("12", "40")
  ext$arm <- c("a", "b")
  elab <- suppressMessages(gr_read_labels(ext, "extraction", fields = c("n", "arm")))
  expect_error(gr_labels_scores(elab), "decision = \"n\"", class = "gr_bad_setting")
  expect_identical(gr_labels_scores(elab, decision = "arm")$value, c("a", "b"))

  expect_error(gr_labels_scores(data.frame(item_id = "a", verdict = "pass")),
               "gr_read_labels", class = "gr_bad_setting")
  expect_error(gr_labels_scores(lab, decision = "nope"), class = "gr_bad_setting")
  expect_error(gr_labels_scores(lab, decision = "item_id"), class = "gr_bad_setting")
})

test_that("a reviewer id with a letter outside ASCII is refused, and the error says ASCII", {
  items <- labels_qa_items()
  for (bad in list("é", c("Ä", "ä"), "José", "rø01")) {
    err <- tryCatch(gr_label_sheet("qa", items, reviewers = bad),
                    gr_bad_setting = function(e) e)
    expect_s3_class(err, "gr_bad_setting")
    expect_match(conditionMessage(err), "ASCII letters (a to z, A to Z)", fixed = TRUE)
  }
})

test_that("a judge sheet with a rubric carries the items' reference, blind or not", {
  r <- labels_rubric3()
  items <- data.frame(item_id = c("q1", "q2"), question = "What was revenue?",
                      candidate = c("45.2 million", "52 million"),
                      reference = "Revenue was 45.2 million.", stringsAsFactors = FALSE)
  path <- labels_tmp("ref.csv")
  sheet <- suppressMessages(gr_label_sheet("judge", items, path = path, rubric = r))
  expect_identical(names(sheet), c("item_id", "question", "candidate", "reference",
                                   "rubric_id", "rubric_sha256", "verdict", "note"))
  expect_identical(sheet$reference, rep("Revenue was 45.2 million.", 2))
  on_disk <- utils::read.csv(path, fileEncoding = "UTF-8-BOM", colClasses = "character")
  expect_identical(on_disk$reference, rep("Revenue was 45.2 million.", 2))
  guide <- readLines(sub("[.]csv$", "_instructions.txt", path), encoding = "UTF-8")
  expect_true(any(grepl("reference answer in its", guide, fixed = TRUE)))
  expect_true(any(grepl("`reference` column, by the rubric below", guide, fixed = TRUE)))

  # Not blind: the reference keeps its name, not model_reference.
  open <- suppressMessages(gr_label_sheet("judge", items, rubric = r, blind = FALSE))
  expect_true("reference" %in% names(open))
  expect_false("model_reference" %in% names(open))

  # Read back, the reference is on the labels.
  labels_fill(path, verdict = c("kept", "lost"))
  lab <- suppressMessages(gr_read_labels(path, "judge", rubric = r))
  expect_identical(lab$reference, rep("Revenue was 45.2 million.", 2))

  # Without a reference column the instructions say the sheet lacks one.
  bare <- labels_tmp("bare.csv")
  suppressMessages(gr_label_sheet("judge", items[c("item_id", "candidate")], path = bare,
                                  rubric = r))
  guide <- readLines(sub("[.]csv$", "_instructions.txt", bare), encoding = "UTF-8")
  expect_true(any(grepl("this sheet has no `reference` column", guide, fixed = TRUE)))

  # A judge sheet without a rubric is as before: the reference is model output,
  # left off a blind sheet.
  plain <- gr_label_sheet("judge", items)
  expect_false("reference" %in% names(plain))
})

test_that("scores from a subset of the labels name and hash only the files its rows came from", {
  items <- labels_qa_items()
  path <- labels_tmp("qa-sub.csv")
  suppressMessages(gr_label_sheet("qa", items, path = path, reviewers = c("r01", "r02")))
  files <- paste0(sub("[.]csv$", "", path), c("_r01.csv", "_r02.csv"))
  labels_fill(files[1], answerable = c("yes", "no", "yes", "no"),
              answer = c("45", "", "2019", ""))
  labels_fill(files[2], answerable = c("yes", "yes", "no", "no"),
              answer = c("45", "KPMG", "", ""))
  both <- suppressMessages(gr_read_labels(files, "qa"))
  one <- suppressMessages(gr_read_labels(files[1], "qa"))

  r01 <- both[both$reviewer == "r01", ]
  expect_identical(nrow(attr(r01, "sources")), 2L)
  s <- gr_labels_scores(r01)
  s_one <- gr_labels_scores(one)
  expect_identical(attr(s, "source_sha256"), attr(s_one, "source_sha256"))
  expect_identical(attr(s, "source_sha256"),
                   digest::digest(files[1], algo = "sha256", file = TRUE))
  expect_identical(attr(s, "source"), "qa label sheet: qa-sub_r01.csv")

  # A split by item keeps rows of both files, so both are named.
  q1 <- both[both$item_id %in% both$item_id[1:2], ]
  expect_identical(attr(gr_labels_scores(q1), "source_sha256"),
                   attr(gr_labels_scores(both), "source_sha256"))
  expect_match(attr(gr_labels_scores(q1), "source"), "qa-sub_r01.csv, qa-sub_r02.csv",
               fixed = TRUE)

  # Rows that match no file leave every file in.
  odd <- r01
  odd$item_id[1] <- "added"
  expect_identical(attr(gr_labels_scores(odd), "source_sha256"),
                   attr(gr_labels_scores(both), "source_sha256"))
})

test_that("a label sheet with 64-bit integer columns is read as the numbers it holds", {
  sheet <- function(f) {
    data.frame(item_id = f(c(1, 2, 100000)), reviewer = f(c(1, 1, 1)), verdict = f(c(1, 2, NA)),
               note = NA_character_)
  }
  read <- function(f, ...) {
    out <- suppressWarnings(gr_read_labels(sheet(f), "judge", levels = c("1", "2"), ...))
    attr(out, "sources") <- NULL
    out
  }
  got <- read(as_int64)
  expect_identical(got$item_id[1:2], c("1", "2"))
  expect_identical(got$verdict[1:2], c("1", "2"))
  expect_identical(got$reviewer[1], "1")
  expect_equal(got, read(as.integer))

  # The assignment, and the items joined back.
  given <- data.frame(item_id = as_int64(c(1, 2, 100000)), reviewer = as_int64(c(1, 1, 1)))
  expect_equal(read(as_int64, assignment = given), got)
  items <- function(f) {
    data.frame(item_id = f(c(1, 2, 100000)), question = "q", reference = f(c(7, 8, 9)),
               candidate = f(c(7, 9, NA)), model_score = f(c(1, 0, 1)))
  }
  expect_equal(read(as_int64, items = items(as_int64)), read(as.integer, items = items(as.integer)))
})

test_that("a label sheet written from 64-bit integer columns holds their numbers", {
  items <- function(f, last = 4) {
    data.frame(id = f(c(1, 2, 100000)), document = f(11:13), question = "How many?",
               model_answer = f(c(120, 85, last)))
  }
  sheet <- gr_label_sheet("qa", items(as_int64), blind = FALSE)
  expect_identical(sheet$item_id, c("1", "2", "100000"))
  expect_equal(sheet, gr_label_sheet("qa", items(as.integer), blind = FALSE))
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(c(path, sub("[.]csv$", "_instructions.txt", path)), expand = FALSE))
  quiet(gr_label_sheet("qa", items(as_int64), path = path, blind = FALSE))
  expect_identical(utils::read.csv(path)$document, 11:13)
  # A missing number is a blank cell, not a 0.
  gone <- items(as_int64)
  gone$document <- as_int64(c(11, NA, 13))
  expect_error(gr_label_sheet("qa", gone), "Item 2 has no `document`", fixed = TRUE)
})

test_that("a filled sheet is not written over, and an unfilled one is", {
  items <- labels_qa_items()
  path <- labels_tmp("again.csv")
  write_qa <- function(...) quiet(gr_label_sheet("qa", items, path = path, ...))
  write_qa()
  expect_no_error(write_qa())
  labels_fill(path, answerable = c("yes", "", "", ""), answer = c("45", "", "", ""))
  before <- readLines(path)
  expect_error(write_qa(), "again.csv", class = "gr_bad_setting")
  expect_identical(readLines(path), before)
  expect_error(write_qa(overwrite = NA), class = "gr_bad_setting")
  write_qa(overwrite = TRUE)
  expect_identical(attr(quiet(gr_read_labels(path, "qa")), "unlabelled"), 4L)
  # A note is a person's work too.
  labels_fill(path, note = c("", "ask Ana", "", ""))
  expect_error(write_qa(), class = "gr_bad_setting")
  # So is a file that is no sheet at all. An empty one holds nothing to lose.
  writeLines(c("a;b", "1;2"), path)
  expect_error(write_qa(), class = "gr_bad_setting")
  file.create(path)
  expect_no_error(write_qa())
})

test_that("no sheet is written when one of several reviewers' sheets is filled", {
  items <- labels_qa_items()
  path <- labels_tmp("two.csv")
  files <- sub("[.]csv$", "_r2.csv", path)
  s <- quiet(gr_label_sheet("qa", items, path = path, reviewers = 2))
  labels_fill(files, answerable = c("no", "", "", ""))
  first <- attr(s, "paths")[1]
  unlink(first, expand = FALSE)
  expect_error(quiet(gr_label_sheet("qa", items, path = path, reviewers = 2)), "two_r2.csv",
               class = "gr_bad_setting")
  expect_false(file.exists(first))
})

test_that("a filled extraction sheet is kept when the fields have changed, model columns or not", {
  items <- data.frame(document = c("a.pdf", "b.pdf"), n = c(10, 20))
  path <- labels_tmp("fields.csv")
  write_x <- function(fields) {
    quiet(gr_label_sheet("extraction", items, path = path, fields = fields, blind = FALSE))
  }
  write_x("arm")
  expect_no_error(write_x(c("arm", "size")))
  labels_fill(path, size = c("12", ""))
  expect_error(write_x("arm"), class = "gr_bad_setting")
})

test_that("a field name that reads back as a model column is refused when the sheet is written", {
  items <- data.frame(document = c("a.pdf", "b.pdf"))
  expect_error(gr_label_sheet("extraction", items, fields = c("model_type", "n")), "model_type",
               class = "gr_bad_setting")
  expect_error(gr_label_sheet("extraction", items,
                              fields = gr_fields(model_type = gr_field("Type", type = "string"))),
               class = "gr_bad_setting")
  expect_no_error(gr_label_sheet("extraction", items, fields = c("model", "n")))
  # A sheet already written with one still reads, with `fields`.
  old <- data.frame(item_id = c("x-1", "x-2"), document = items$document,
                    model_type = c("logit", "probit"), n = c("1", "2"))
  lab <- quiet(gr_read_labels(old, "extraction", fields = c("model_type", "n")))
  expect_identical(lab$model_type, c("logit", "probit"))
})

test_that("an item column called reviewer is not taken for the person who graded", {
  items <- labels_qa_items()
  items$reviewer <- c("setA", "setA", "setB", "setB")
  path <- labels_tmp("one.csv")
  quiet(gr_label_sheet("qa", items, path = path))
  labels_fill(path, answerable = c("no", "no", "no", "no"))
  lab <- quiet(gr_read_labels(path, "qa", items = items))
  expect_null(lab[["reviewer"]])
  expect_identical(lab$model_reviewer, items$reviewer)
  expect_identical(unique(quiet(gr_labels_scores(lab))$rater_id), "1")
})

test_that("columns joined from items are not taken for extraction fields", {
  items <- data.frame(document = c("a.pdf", "b.pdf"), year = c(2019, 2020))
  path <- labels_tmp("joined.csv")
  quiet(gr_label_sheet("extraction", items, path = path, fields = "n"))
  labels_fill(path, n = c("12", "30"))
  alone <- quiet(gr_labels_scores(gr_read_labels(path, "extraction")))
  for (fields in list(NULL, "n")) {
    lab <- quiet(gr_read_labels(path, "extraction", items = items, fields = fields))
    expect_identical(lab$year, c(2019, 2020))
    expect_identical(quiet(gr_labels_scores(lab))$value, alone$value)
    # Labels an earlier version read carry no list of their fields.
    attr(lab, "fields") <- NULL
    expect_error(gr_labels_scores(lab), class = "gr_bad_setting")
  }
  quiet(gr_label_sheet("extraction", items, path = path <- labels_tmp("two.csv"), fields = c("n", "arm")))
  labels_fill(path, n = c("12", "30"), arm = c("x", "y"))
  lab <- quiet(gr_read_labels(path, "extraction", items = items))
  expect_error(gr_labels_scores(lab), "decision = \"n\"", fixed = TRUE, class = "gr_bad_setting")
  lab$n <- NULL
  expect_identical(quiet(gr_labels_scores(lab))$value, c("x", "y"))
})

test_that("the advice on how many labels a judge needs counts items, not rows", {
  # The advice is a message, which follows hr_options(verbose). CI sets it off.
  old <- hr_options(verbose = TRUE)
  on.exit(hr_options(old), add = TRUE)
  said <- function(expr) paste(testthat::capture_messages(expr), collapse = "")
  n <- 60L
  items <- data.frame(item_id = sprintf("s%02d", seq_len(n)), candidate = sprintf("Summary %d.", seq_len(n)))
  half <- rep(c("pass", "fail"), n / 2)
  rows <- function(who, verdict) data.frame(item_id = items$item_id, reviewer = who, verdict = verdict)
  two <- rbind(rows("r1", half), rows("r2", half))
  m <- said(gr_read_labels(two, "judge"))
  expect_match(m, "60 pass, 60 fail.", fixed = TRUE)
  expect_match(m, "30 with pass, 30 with fail", fixed = TRUE)
  expect_match(m, "at least 50 of each", fixed = TRUE)
  # One row to an item says what it said.
  m <- said(gr_read_labels(two[seq_len(n), ], "judge"))
  expect_match(m, " 30 pass, 30 fail. Validating a judge needs at least 50 of each.", fixed = TRUE)

  r <- hr_rubric("Is the finding kept?", levels = c("kept", "blurred", "lost"), pass_levels = "kept",
                 id = "kept")
  graded <- rbind(rows("r1", rep(c("kept", "lost"), n / 2)), rows("r2", rep(c("kept", "blurred"), n / 2)))
  graded$rubric_sha256 <- r$rubric_sha256
  m <- said(gr_read_labels(graded, "judge", rubric = r))
  expect_match(m, "60 in a pass level, 60 not.", fixed = TRUE)
  expect_match(m, "at least 50 of each", fixed = TRUE)
  # Enough of both is still enough.
  big <- do.call(rbind, lapply(1:2, function(k) data.frame(item_id = sprintf("i%03d", 1:100),
                                                           reviewer = paste0("r", k),
                                                           verdict = rep(c("pass", "fail"), 50))))
  expect_no_match(said(gr_read_labels(big, "judge")), "at least 50", fixed = TRUE)

  pairs <- data.frame(item_id = sprintf("p%02d", seq_len(n)), question = "Which is better?",
                      candidate_a = sprintf("A %d.", seq_len(n)), candidate_b = sprintf("B %d.", seq_len(n)))
  path <- labels_tmp("pairs.csv")
  files <- paste0(sub("[.]csv$", "", path), c("_r1.csv", "_r2.csv"))
  quiet(gr_label_sheet("pairwise", pairs, path = path, reviewers = 2))
  for (f in files) {
    s <- labels_fill(f)
    a_first <- !vapply(seq_len(n), function(i) harnessr:::pair_unkey(s$order_key[i], s$item_id[i]), NA)
    want_a <- s$item_id %in% pairs$item_id[seq_len(n / 2)]
    labels_fill(f, preferred = ifelse(want_a == a_first, "1", "2"))
  }
  m <- said(gr_read_labels(files, "pairwise"))
  expect_match(m, "60 prefer A, 60 B, 0 tie.", fixed = TRUE)
  expect_match(m, "at least 50 A", fixed = TRUE)
})

test_that("two item columns that would share a name on an open sheet are refused", {
  qa <- data.frame(question = "Who?", document = "a.pdf", answer = "Ann", score = 0.2,
                   model_score = 0.9)
  err <- tryCatch(gr_label_sheet("qa", qa, blind = FALSE), error = identity)
  expect_s3_class(err, "gr_bad_setting")
  expect_match(conditionMessage(err), "`score` and `model_score`", fixed = TRUE)
  # In either order, and never on a blind sheet, which has neither.
  expect_error(gr_label_sheet("qa", qa[c(1:3, 5, 4)], blind = FALSE), class = "gr_bad_setting")
  expect_false(any(grepl("score", names(gr_label_sheet("qa", qa)))))
  # Two copies of one column lose nothing.
  qa$model_score <- qa$score
  expect_identical(gr_label_sheet("qa", qa, blind = FALSE)$model_score, 0.2)
  qa$model_score <- NULL
  expect_identical(gr_label_sheet("qa", qa, blind = FALSE)$model_score, 0.2)
})
