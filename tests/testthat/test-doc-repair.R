# test-doc-repair.R: editorial repair of flagged sentences.
# Offline: every proposal is scripted.

flagged_synthesis <- function() {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  txt <- paste0(sy$text_marked, " Most firms grew quickly. Costs fell by 9 percent.\n")
  suppressWarnings(gr_recheck(sy, text_marked = txt))
}
# A client that proposes `edits` in its first round and none after.
edits_client <- function(...) {
  rounds <- list(list(edits = list(...)))
  n <- 0L
  hr_mock_client(function(messages, params) {
    n <<- n + 1L
    out <- if (n <= length(rounds)) rounds[[n]] else list(edits = list())
    jsonlite::toJSON(out, auto_unbox = TRUE)
  })
}
# The number each sentence has in the round's list.
sentence_no <- function(sy, pattern) {
  pieces <- harnessr:::sentence_spans(sy$text_marked)
  which(grepl(pattern, pieces, fixed = TRUE))[1]
}
quote_1 <- "Northwind Instruments reported revenue of 45.2 million dollars in fiscal 2024"

test_that("a guarded delete and a verbatim quote repair the flagged sentences", {
  sy <- flagged_synthesis()
  expect_identical(harnessr:::repair_flag_count(sy), 2L)
  cl <- edits_client(
    list(op = "delete", sentence = sentence_no(sy, "Most firms"), reason = "No study says it."),
    list(op = "insert_quote", sentence = sentence_no(sy, "Costs fell"), study = 1, quote = quote_1,
         reason = "The record's own words."))
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_s3_class(out, "gr_repair")
  expect_identical(out$changes$status, c("applied", "applied"))
  txt <- out$synthesis$text_marked
  expect_false(grepl("Most firms", txt, fixed = TRUE))
  expect_match(txt, sprintf("Study 1 reports: \"%s\" [study 1].", quote_1), fixed = TRUE)
  # Everything else is the draft's own text.
  expect_match(txt, "Revenue rose to 45.2 million dollars [study 1].", fixed = TRUE)
  expect_identical(out$flagged_before, 2L)
  expect_identical(out$flagged_after, 1L)
  expect_output(print(out), "2 applied, 0 reverted")
})

test_that("an edit that fails a check is put back and says why", {
  sy <- flagged_synthesis()
  revenue <- sentence_no(sy, "Revenue rose")
  costs <- sentence_no(sy, "Costs fell")
  cl <- edits_client(
    list(op = "delete", sentence = revenue, reason = "x"),
    list(op = "insert_quote", sentence = costs, study = 1, quote = "revenue doubled",
         reason = "x"),
    list(op = "rewrite", sentence = costs, text = "Costs fell by 12 percent [study 1].",
         reason = "x"),
    list(op = "rewrite", sentence = costs, text = "Costs fell by 9 percent.", reason = "x"),
    list(op = "delete", sentence = costs, reason = ""),
    list(op = "delete", sentence = 999, reason = "x"))
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_true(all(out$changes$status == "reverted"))
  expect_match(out$changes$check[1], "not flagged")
  expect_match(out$changes$check[2], "not in that study's verified evidence")
  expect_match(out$changes$check[3], "number its sources lack: 12")
  expect_match(out$changes$check[4], "verified records only")
  expect_match(out$changes$check[5], "needs a reason")
  expect_match(out$changes$check[6], "no such sentence")
  expect_identical(out$synthesis$text_marked, sy$text_marked)
})

test_that("a rewrite that holds to its sources is applied", {
  sy <- flagged_synthesis()
  cl <- edits_client(list(op = "rewrite", sentence = sentence_no(sy, "Most firms"),
                          text = "Revenue may have reached 45.2 million dollars [study 1].",
                          reason = "Tie it to the record."))
  out <- quiet(gr_repair(sy, cl, mode = "rewrite_flagged", max_rounds = 1))
  expect_identical(out$changes$status, "applied")
  expect_match(out$synthesis$text_marked, "may have reached 45.2", fixed = TRUE)
  # rewrite_flagged offers rewrite only: the request's schema refuses a
  # delete, so nothing is proposed and nothing changes.
  cl <- edits_client(list(op = "delete", sentence = sentence_no(sy, "Most firms"), reason = "x"))
  out <- quiet(gr_repair(sy, cl, mode = "rewrite_flagged", max_rounds = 1))
  expect_identical(nrow(out$changes), 0L)
  expect_identical(out$synthesis$text_marked, sy$text_marked)
  # And a delete that reached the check would be refused there too.
  res <- harnessr:::repair_apply(list(op = "delete", sentence = 1, reason = "x"),
                                 harnessr:::sentence_spans(sy$text_marked), rep(TRUE, 3), sy,
                                 "rewrite_flagged")
  expect_match(res$check, "not an edit of this mode")
})

test_that("rewrites cannot take part of a number, change its sign or reuse a study id", {
  sy <- flagged_synthesis()
  # Study 1 reports 45.2 million in 2024. None of these amounts is in the
  # flagged sentence or the verified quote.
  for (amount in c("5.2", "45", "24", "1", "-45.2", "\u221245.2", "45.2e-1",
                   "- 45.2", "-$45.2", "minus 45.2", "\u2212\u00a045.2",
                   "\u2212\u200945.2", "\u2212\u202f45.2", "minus\u00a045.2",
                   "-US$45.2", "\u2212USD 45.2", "in fiscal 2024 \u221245.2",
                   "in fiscal 2024 \u2212USD 45.2", "in 2024\u00a0-$45.2",
                   "in 2024 \u2212\u00a045.2")) {
    cl <- edits_client(list(op = "rewrite", sentence = sentence_no(sy, "Most firms"),
                            text = paste("Revenue may have reached", amount,
                                         "million dollars [study 1]."),
                            reason = "Tie it to the record."))
    out <- quiet(gr_repair(sy, cl, max_rounds = 1))
    expect_identical(out$changes$status, "reverted", info = amount)
    expect_match(out$changes$check, "number its sources lack")
    expect_identical(out$synthesis$text_marked, sy$text_marked)
  }
})

test_that("rewrites distinguish complete figures from fragments and citation metadata", {
  sy <- flagged_synthesis()
  rewrite <- function(old, new) {
    text <- sub("Most firms grew quickly.", paste0("It was ", old, "."), sy$text_marked,
                fixed = TRUE)
    draft <- quiet(gr_recheck(sy, text_marked = text))
    cl <- edits_client(list(op = "rewrite", sentence = sentence_no(draft, "It was"),
                            text = paste0("It was ", new, "."), reason = "Cite the figure."))
    quiet(gr_repair(draft, cl, max_rounds = 1))$changes$status
  }
  expect_identical(rewrite("1 200 patients", "200 patients [study 1]"), "reverted")
  expect_identical(rewrite("2023 120 patients", "2023120 patients [study 1]"), "reverted")
  expect_identical(rewrite("2023 120 patients", "120 patients [study 1]"), "applied")
  expect_identical(rewrite("1 200 000 patients", "1200000 patients [study 1]"), "applied")
  expect_identical(rewrite("12\u00b77 percent", "7 percent [study 1]"), "reverted")
  expect_identical(rewrite("COVID-19", "-19 [study 1]"), "reverted")
  expect_identical(rewrite("2024\u2009\u22123.5", "3.5 [study 1]"), "reverted")
  expect_identical(rewrite("2024 -USD 3.5", "-3.5 [study 1]"), "applied")
  expect_identical(rewrite("2024 -3.5", "3.5 [study 1]"), "reverted")
  expect_identical(rewrite("small", "\u0e58 [study 1]"), "reverted")
  expect_identical(rewrite("small", "45.2 [chunk 9] [study 1]"), "reverted")
  expect_identical(rewrite("small", "45.2 [study 1 p. 6, 30 per year]"), "reverted")
  expect_identical(rewrite("1 200 patients", "1 200 patients [study 1]"), "applied")
  expect_identical(rewrite("12\u00b77 percent", "12.7 percent [study 1]"), "applied")
  expect_identical(rewrite("COVID-19", "COVID-19 [study 1]"), "applied")
  expect_identical(rewrite("\u0e58", "\u0e58 [study 1]"), "applied")
  expect_identical(rewrite("3e-5", "3E-5 [study 1]"), "applied")
})

test_that("a rewrite can retain whole figures from the draft and the cited quote", {
  sy <- flagged_synthesis()
  check <- function(old, new) {
    op <- list(op = "rewrite", sentence = 1, text = paste0(new, " [study 1]."))
    harnessr:::repair_apply(op, old, TRUE, sy, "rewrite_flagged")$check
  }
  expect_true(is.na(check("It fell by -3.5.", "It fell by \u22123.5 in 2024")))
  expect_true(is.na(check("It rose by 1.", "It rose by 1")))
  expect_true(is.na(check("It was 1,200.", "It was 1,200")))
  expect_true(is.na(check("It was -$8.", "It was minus 8")))
  expect_true(is.na(check("It was 3e-5.", "It was 3e-5")))
  expect_true(is.na(check("It was 3e\u22125.", "It was 3e-5")))
  expect_match(check("It fell by -3.5.", "It fell by 3.5"), "number its sources lack")
  expect_match(check("It was 1,200.", "It was 200"), "number its sources lack")
  expect_match(check("It was 1\u202f200.", "It was 200"), "number its sources lack")
  expect_match(check("It was 3e-5.", "It was 3"), "number its sources lack")
  expect_match(check("It grew [study 1].", "It grew by 1"), "number its sources lack")
  expect_match(check("It grew [chunk 9].", "It grew by 9"), "number its sources lack")
  expect_match(check("It grew [study 1 p. 6].", "It grew by 6"), "number its sources lack")
  for (sign in c("\u2212\u00a0", "\u2212\u2009", "\u2212\u202f", "minus\u00a0",
                 "-US$", "\u2212USD ")) {
    negative <- paste0("It was ", sign, "3.5.")
    expect_true(is.na(check(negative, "It was -3.5")))
    expect_true(is.na(check("It was -3.5.", negative)))
    expect_match(check(negative, "It was 3.5"), "number its sources lack")
  }
  for (range in c("12-15", "12\u201315", "12 - 15", "12 \u2013 15", "12\u2009\u2013\u202f15",
                  "12% - 15%", "12 minus 15", "12 \u201315", "12- 15", "12% \u201315%")) {
    expect_true(is.na(check(range, "15")), info = range)
    expect_true(is.na(check("12 and 15", range)), info = range)
    expect_match(check(range, "-15"), "number its sources lack")
    expect_match(check("12 and -15", range), "number its sources lack")
  }
  expect_true(is.na(check("12 - -15", "-15")))
  expect_match(check("12 - -15", "15"), "number its sources lack")
})

test_that("an edit that strengthens a claim is reverted", {
  sy <- flagged_synthesis()
  cl <- edits_client(list(op = "rewrite", sentence = sentence_no(sy, "Most firms"),
                          text = "Revenue always reached 45.2 million dollars [study 1].",
                          reason = "x"))
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_identical(out$changes$status, "reverted")
  expect_match(out$changes$check, "always")
})

test_that("suggest mode returns tracked changes and changes nothing", {
  sy <- flagged_synthesis()
  cl <- edits_client(list(op = "delete", sentence = sentence_no(sy, "Most firms"),
                          reason = "No study says it."))
  out <- quiet(gr_repair(sy, cl, mode = "suggest"))
  expect_identical(out$changes$status, "suggested")
  expect_identical(out$changes$before, "Most firms grew quickly.")
  expect_identical(out$synthesis$text_marked, sy$text_marked)
  expect_identical(out$flagged_after, 2L)
  expect_identical(out$rounds, 1L)
})

test_that("rounds are capped at two, and a clean draft is left alone", {
  sy <- flagged_synthesis()
  calls <- 0L
  cl <- hr_mock_client(function(messages, params) {
    calls <<- calls + 1L
    jsonlite::toJSON(list(edits = list(list(op = "copy", sentence = 1, after = 1,
                                            reason = "x"))), auto_unbox = TRUE)
  })
  out <- quiet(gr_repair(sy, cl, mode = "second_pass"))
  expect_lte(calls, 2L)
  expect_lte(out$rounds, 2L)
  clean <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  calls <- 0L
  out <- quiet(gr_repair(clean, cl))
  expect_identical(calls, 0L)
  expect_identical(out$rounds, 0L)
  expect_identical(out$synthesis$text_marked, clean$text_marked)
  expect_error(gr_repair(clean, cl, max_rounds = 3), class = "gr_bad_setting")
  expect_error(gr_repair(list(), cl), class = "gr_invalid_stage")
})

test_that("an unreadable proposal ends the repair without changes", {
  sy <- flagged_synthesis()
  prose <- hr_mock_client(function(m, p) "Delete the second sentence.")
  out <- quiet(gr_repair(sy, prose))
  expect_identical(nrow(out$changes), 0L)
  expect_identical(out$synthesis$text_marked, sy$text_marked)
})

test_that("a sentence that ends a paragraph or a section can be deleted and moved", {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  edit <- function(txt, ..., mode = "second_pass") {
    s <- suppressWarnings(gr_recheck(sy, text_marked = txt))
    n <- function(p) sentence_no(s, p)
    op <- lapply(list(...), function(o) {
      o$sentence <- n(o$sentence)
      if (is.character(o$after)) o$after <- n(o$after)
      c(o, reason = "x")
    })
    out <- quiet(gr_repair(s, do.call(edits_client, op), mode = mode, max_rounds = 1))
    expect_identical(out$changes$status, rep("applied", length(op)))
    out$synthesis$text_marked
  }
  del <- function(s) list(op = "delete", sentence = s)
  move <- function(s, after) list(op = "move", sentence = s, after = after)
  copy <- function(s, after) list(op = "copy", sentence = s, after = after)
  end <- "\n\n## B\n\nFive is so."
  txt <- "## A\n\nOne is so. Two is so.\n\nThree is so. Four is so.\n\n## B\n\nFive is so."
  expect_identical(edit(txt, del("Two"), mode = "verbatim"),
                   sub(" Two is so.", "", txt, fixed = TRUE))
  expect_identical(edit(txt, del("Four")), sub(" Four is so.", "", txt, fixed = TRUE))
  expect_identical(edit(txt, move("Four", "One")),
                   paste0("## A\n\nOne is so. Four is so. Two is so.\n\nThree is so.", end))
  expect_identical(edit(txt, move("One", "Four")),
                   paste0("## A\n\nTwo is so.\n\nThree is so. Four is so. One is so.", end))
  expect_identical(edit(txt, move("Four", "## A")),
                   paste0("## A\n\nFour is so. One is so. Two is so.\n\nThree is so.", end))
  # After the last sentence of the text, which has no space after it.
  expect_identical(edit(txt, move("Four", "Five")),
                   "## A\n\nOne is so. Two is so.\n\nThree is so.\n\n## B\n\nFive is so. Four is so.")
  expect_identical(edit(txt, copy("Four", "One")),
                   sub("One is so.", "One is so. Four is so.", txt, fixed = TRUE))
  expect_identical(edit(txt, move("Two", "One")), txt)
  # The only sentence of a paragraph, and an item of a list.
  one <- "## A\n\nOne is so.\n\nTwo is so.\n\n## B\n\nFive is so."
  expect_identical(edit(one, del("One")), sub("One is so.\n\n", "", one, fixed = TRUE))
  items <- "## A\n\n- One is so.\n- Two is so.\n\n## B\n\nFive is so."
  expect_identical(edit(items, move("One", "Two")),
                   paste0("## A\n\n- Two is so.\n- One is so.", end))
})

test_that("the published figures and contradictions identify repair targets", {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  wrong <- quiet(gr_recheck(sy, sub("45.2", "91.7", sy$text_marked, fixed = TRUE)))
  cl <- edits_client(list(op = "rewrite", sentence = sentence_no(wrong, "91.7"),
                          text = "Revenue rose to 45.2 million dollars [study 1].",
                          reason = "Match the report."))
  fixed <- quiet(gr_repair(wrong, cl))
  expect_identical(fixed$flagged_before, 1L)
  expect_identical(fixed$flagged_after, 0L)
  expect_identical(fixed$synthesis$text_marked, sy$text_marked)
  sy$claims$support$role <- "contradicts"
  conflict <- quiet(gr_recheck(sy, "## Findings\n\nRevenue rose in fiscal 2024 [study 1]."))
  expect_equal(nrow(conflict$contradictions), 1L)
  out <- quiet(gr_repair(conflict, hr_mock_client('{"edits":[]}')))
  expect_identical(out$flagged_before, 1L)
  expect_identical(out$rounds, 1L)
})

test_that("a comparison takes one unmarked pass and a bad reply has a recorded cost", {
  sy <- flagged_synthesis()
  shown <- NULL
  cl <- hr_mock_client(function(m, p) {
    shown <<- m[[2]]$content
    '{"edits":[{"op":"copy","sentence":2,"after":3,"reason":"Repeat."}]}'
  })
  out <- quiet(gr_repair(sy, cl, mode = "second_pass"))
  expect_identical(out$rounds, 1L)
  expect_false(grepl("[FLAGGED]", shown, fixed = TRUE))
  tr <- hr_trace()
  quiet(hr_call(hr_mock_client("Earlier"), list(list(role = "user", content = "Earlier")),
                trace = tr))
  expect_warning(bad <- gr_repair(sy, hr_mock_client("This is not JSON."), trace = tr),
                        class = "gr_repair_unreadable")
  expect_equal(sum(bad$cost$calls), 1L)
  expect_equal(tr$calls, 2L)
  expect_identical(bad$problem, "unreadable")
  expect_identical(bad$synthesis$text_marked, sy$text_marked)
  expect_null(quiet(gr_repair(sy, hr_mock_client('{"edits":[]}')))$problem)
})

test_that("only chosen suggestions are applied to the reviewed text and evidence", {
  sy <- flagged_synthesis()
  cl <- edits_client(
    list(op = "delete", sentence = sentence_no(sy, "Most firms"), reason = "First."),
    list(op = "delete", sentence = sentence_no(sy, "Costs fell"), reason = "<b>Second</b>"))
  offer <- quiet(gr_repair(sy, cl, mode = "suggest"))
  expect_identical(offer$synthesis, sy)
  expect_identical(quiet(gr_accept_repairs(offer, sy, integer())), sy)
  file <- tempfile()
  saveRDS(offer, file)
  revised <- quiet(gr_accept_repairs(readRDS(file), sy, 2))
  expect_match(revised$text_marked, "Most firms")
  expect_false(grepl("Costs fell", revised$text_marked))
  expect_identical(revised$repair_history[[1]]$changes$status, c("suggested", "applied"))
  expect_error(gr_accept_repairs(offer, revised, 1), class = "gr_repair_stale")
  newer <- sy
  newer$values$quote[1] <- "A revised source."
  expect_error(gr_accept_repairs(offer, newer, 1), class = "gr_repair_stale")
  expect_error(gr_accept_repairs(offer, sy, c(1, 1)), class = "gr_bad_setting")
  expect_error(gr_accept_repairs(offer, sy, 1.5), class = "gr_bad_setting")
  audit <- tempfile(fileext = ".html")
  quiet(gr_audit_report(audit, synthesis = revised, open = FALSE))
  html <- paste(readLines(audit, warn = FALSE), collapse = "\n")
  expect_match(html, "Editorial repair")
  expect_match(html, "&lt;b&gt;Second&lt;/b&gt;")
  expect_false(grepl("<b>Second</b>", html, fixed = TRUE))
  expect_match(html, "Repair requests")
})

test_that("a missing destination never matches an insertion and a quote is exact", {
  sy <- flagged_synthesis()
  first <- sentence_no(sy, "Most firms")
  last <- sentence_no(sy, "Costs fell")
  cl <- edits_client(
    list(op = "copy", sentence = first, after = last, reason = "Repeat."),
    list(op = "move", sentence = last, reason = "No destination."),
    list(op = "insert_quote", sentence = first, study = 1,
         quote = "NORTHWIND INSTRUMENTS", reason = "Changed the case."))
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_identical(out$changes$status, c("applied", "reverted", "reverted"))
  expect_match(out$changes$check[2], "no such place")
  expect_match(out$changes$check[3], "verified evidence")
  expect_false(grepl("NORTHWIND", out$synthesis$text_marked))
})

test_that("a conflict cancels the entire selection and a modified preview is refused", {
  sy <- flagged_synthesis()
  first <- sentence_no(sy, "Most firms")
  cl <- edits_client(list(op = "delete", sentence = first, reason = "Remove."),
                     list(op = "move", sentence = sentence_no(sy, "Costs fell"),
                          after = first, reason = "Use that position."))
  out <- quiet(gr_repair(sy, cl, "suggest"))
  expect_identical(out$changes$status, c("suggested", "suggested"))
  expect_error(gr_accept_repairs(out, sy, 2:1), class = "gr_repair_conflict")
  expect_identical(out$synthesis, sy)
  altered <- out
  altered$operations[[1]]$sentence <- first + 1L
  expect_error(gr_accept_repairs(altered, sy, 1), class = "gr_repair_stale")
  altered <- out
  altered$changes$before[1] <- "An earlier sentence."
  expect_error(gr_accept_repairs(altered, sy, 1), class = "gr_repair_stale")
  changed <- sy
  changed$studies$document_id <- "new edition"
  expect_error(gr_accept_repairs(out, changed, 1), class = "gr_repair_stale")
  changed <- sy
  changed$claims$support$role <- "contradicts"
  expect_error(gr_accept_repairs(out, changed, 1), class = "gr_repair_stale")
})

test_that("an editor cannot add a contradiction or replace the whole paragraph", {
  sy <- flagged_synthesis()
  sy$claims$support$role <- "contradicts"
  sy <- quiet(gr_recheck(sy))
  n <- sentence_no(sy, "Most firms")
  cl <- edits_client(
    list(op = "rewrite", sentence = n, text = "Revenue rose in fiscal 2024 [study 1].",
         reason = "Introduces a contradiction."),
    list(op = "rewrite", sentence = n, text = "First [study 1]. Another claim [study 1].",
         reason = "Two sentences."))
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_identical(out$changes$status, rep("reverted", 2))
  expect_match(out$changes$check[1], "contradiction")
  expect_match(out$changes$check[2], "one sentence")
  expect_identical(out$synthesis$text_marked, sy$text_marked)
})

test_that("repair pricing isolates previous calls, effort and budget refusals", {
  sy <- flagged_synthesis()
  seen <- character()
  cl <- hr_mock_client(function(m, p) {
    seen <<- c(seen, p$effort)
    '{"edits":[]}'
  })
  tr <- hr_trace(governor = hr_governor(max_calls = 1L))
  one <- quiet(gr_repair(sy, cl, model = "gpt-5.6-luna", effort = "high", trace = tr))
  expect_identical(seen, "high")
  expect_match(one$effort, "high on 1")
  expect_identical(one$cost, hr_trace_cost(tr))
  two <- quiet(gr_repair(sy, cl, model = "gpt-5.6-luna", effort = "high", trace = tr))
  expect_identical(two$problem, "request_failed")
  expect_equal(sum(two$cost$calls), 0)
  expect_identical(seen, "high")
  expect_equal(sum(hr_trace_cost(tr)$calls), 1)
})

test_that("previous successful repairs survive a malformed second round", {
  sy <- flagged_synthesis()
  cl <- hr_script_client(list(sprintf(
    '{"edits":[{"op":"delete","sentence":%d,"reason":"Uncited."}]}',
    sentence_no(sy, "Most firms")), "broken"))
  result <- quiet(gr_repair(sy, cl))
  expect_identical(result$rounds, 2L)
  expect_identical(result$problem, "unreadable")
  expect_equal(sum(result$cost$calls), 2)
  expect_false(grepl("Most firms", result$synthesis$text_marked))
  expect_identical(result$flagged_after, 1L)
  expect_identical(result$synthesis$repair_history[[1]]$problem, "unreadable")
})

test_that("a shared synthesis trace is counted once and a cut-off proposal is refused", {
  sy <- flagged_synthesis()
  calls <- sy$trace$calls
  cl <- hr_mock_client(function(m, p) harnessr:::gr_result(
    TRUE, '{"edits":[{"op":"delete","sentence":3,"reason":"Incomplete."}]}',
    finish_reason = "length"))
  out <- quiet(gr_repair(sy, cl, trace = sy$trace))
  expect_identical(out$problem, "unreadable")
  expect_identical(out$synthesis$text_marked, sy$text_marked)
  expect_equal(out$synthesis$trace$calls, calls)
  expect_equal(sum(out$cost$calls), 1)
  expect_equal(sy$trace$calls, calls + 1L)
})

test_that("accepting saved proposals leaves each call in just one reporting window", {
  sy <- flagged_synthesis()
  original <- sy$trace$calls
  cl <- edits_client(list(op = "delete", sentence = sentence_no(sy, "Most firms"),
                          reason = "Uncited."))
  offer <- quiet(gr_repair(sy, cl, mode = "suggest", trace = sy$trace))
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
  saveRDS(offer, path)
  saved <- readRDS(path)
  accepted <- quiet(gr_accept_repairs(saved, sy, 1))
  expect_equal(accepted$trace$calls, original)
  expect_equal(sum(accepted$repair_history[[1]]$cost$calls), 1)
  expect_equal(sy$trace$calls, original + 1L)
  # An already separated trace must stay intact.
  again <- quiet(gr_accept_repairs(saved, offer$synthesis, 1))
  expect_equal(again$trace$calls, original)
  # The accounting window excludes only this proposal, even after another call.
  quiet(gr_repair(sy, hr_mock_client('{"edits":[]}'), trace = sy$trace))
  later <- quiet(gr_accept_repairs(saved, sy, 1))
  expect_equal(later$trace$calls, original + 1L)
  expect_equal(sy$trace$calls, original + 2L)
  saved$flagged_before <- 100L
  expect_error(gr_accept_repairs(saved, sy, 1), class = "gr_repair_stale")
})

test_that("an inserted quotation is whole words, whole numbers and their signs", {
  ev <- paste("The standardised mean difference was -0.41 in 1204 participants with irritable",
              "bowel disease. The cost was \u2212 5 million dollars.")
  whole <- function(q) harnessr:::quote_is_whole(q, ev)
  for (q in c(ev, "was -0.41 in 1204 participants", "in 1204 participants", "irritable bowel disease.",
              "The cost was \u2212 5 million dollars.", "\u2212 5 million dollars")) {
    expect_true(whole(q), info = q)
  }
  for (q in c("0.41 in 1204 participants", "was -0.41 in 120", "The standardised mean difference was -0",
              "The standardised mean difference was -0.", "204 participants", "table bowel disease",
              "with irritable bow", "5 million dollars", "The cost was \u2212 5")) {
    expect_true(grepl(q, ev, fixed = TRUE), info = q)
    expect_false(whole(q), info = q)
  }
  sy <- flagged_synthesis()
  costs <- sentence_no(sy, "Costs fell")
  for (q in c("revenue of 45", "45.2", "strument")) {
    edit <- list(op = "insert_quote", sentence = costs, study = 1, quote = q, reason = "x")
    out <- quiet(gr_repair(sy, edits_client(edit), max_rounds = 1))
    expect_identical(out$changes$status, "reverted", info = q)
    expect_match(out$changes$check, "cuts a word or a number", info = q)
  }
})

test_that("a rewrite may not change the scale of a number", {
  moved <- function(rewrite, source) {
    read <- function(x, ...) harnessr:::repair_figures(x, ..., readings = TRUE)
    harnessr:::figures_rescaled(read(rewrite), read(source, source = TRUE))
  }
  expect_identical(moved("was 45.2 billion", "was 45.2 million"), 45.2)
  expect_identical(moved("in 12 people", "in 12% of people"), 12)
  for (p in list(c("40.1 and 45.2 million", "40.1 million and 45.2 million"),
                 c("40.1 million and 45.2 million", "40.1 and 45.2 million"),
                 c("12-15%", "from 12% to 15%"), c("$45.2m", "$45.2 million"),
                 c("12 per cent", "12%"), c("in 14 people", "in 12% of people"))) {
    expect_length(moved(p[1], p[2]), 0L)
  }
  sy <- flagged_synthesis()
  text <- "Revenue may have been 45.2 billion dollars [study 1]."
  edit <- list(op = "rewrite", sentence = sentence_no(sy, "Costs fell"), text = text, reason = "x")
  out <- quiet(gr_repair(sy, edits_client(edit), max_rounds = 1))
  expect_identical(out$changes$status, "reverted")
  expect_match(out$changes$check, "another scale")
})

test_that("a bad citation already in the draft does not revert an edit that adds none", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L), stringsAsFactors = FALSE)
  text <- "One trial had 120 people [study 1]. Another agreed [study 9]. Most people improved."
  sy <- suppressWarnings(gr_synthesise(tab, question = "Q?", outline = c(Findings = "What"),
                                       client = hr_mock_client(function(m, p) text)))
  expect_null(sy$recheck)
  edit <- list(op = "delete", sentence = sentence_no(sy, "Most people"), reason = "No study says it.")
  out <- quiet(gr_repair(sy, edits_client(edit), max_rounds = 1))
  expect_identical(out$changes$status, "applied")
  expect_false(grepl("Most people", out$synthesis$text_marked, fixed = TRUE))
  expect_match(out$synthesis$text_marked, "[study 9]", fixed = TRUE)
  offer <- quiet(gr_repair(sy, edits_client(edit), mode = "suggest"))
  expect_identical(offer$changes$status, "suggested")
  accepted <- quiet(gr_accept_repairs(offer, sy, 1))
  expect_identical(accepted$text_marked, out$synthesis$text_marked)
  # With no edit applied the write-up comes back as it was.
  none <- quiet(gr_repair(sy, edits_client(list(op = "delete", sentence = 999, reason = "x"))))
  expect_identical(none$synthesis$text, sy$text)
  expect_null(none$synthesis$recheck)
})

test_that("an edit may not cite again what the draft already cites wrongly", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L), stringsAsFactors = FALSE)
  sy <- suppressWarnings(gr_synthesise(tab, question = "Q?", outline = c(Size = "What", Harm = "Which"),
                                       client = hr_mock_client(function(m, p) "Text [study 1].")))
  sy$values <- data.frame(study = 1:2, field = "n", status = "verified",
                          quote = c("We enrolled 120 people.", "Harm was seen in some people."),
                          stringsAsFactors = FALSE)
  sy$section_studies <- data.frame(section = c("Size", "Harm", "Harm"), study = c(1L, 1L, 2L))
  sy$text_marked <- paste0(
    "## Size\n\nMost people improved. Harm was seen [study 2]. Others left. It was so [study 9].",
    " It held [study nine].\n\n## Harm\n\nSome were harmed [study 2]. Many were not.\n")
  sy$recheck <- NULL
  checked <- suppressWarnings(gr_recheck(sy))
  sy$sentences <- checked$sentences
  expect_identical(checked$recheck$unsupplied, 2L)
  at <- function(p) sentence_no(sy, p)
  why <- "the edit adds a citation that cannot be verified in this section"
  run <- function(x, mode, ...) quiet(gr_repair(x, edits_client(list(..., reason = "x")), mode = mode,
                                                max_rounds = 1))$changes
  bad <- "Most people improved with harm [study 2]."
  for (x in list(sy, checked)) {
    for (mode in c("rewrite_flagged", "second_pass", "suggest")) {
      got <- run(x, mode, op = "rewrite", sentence = at("Most people"), text = bad)
      expect_identical(got$check, why, info = mode)
      expect_identical(got$status, "reverted", info = mode)
    }
    # A second copy, by copying, by moving in from another section, or by quoting.
    expect_identical(run(x, "second_pass", op = "copy", sentence = at("Harm was seen"),
                         after = at("Others left"))$check, why)
    expect_identical(run(x, "second_pass", op = "copy", sentence = at("It was so"),
                         after = at("Others left"))$check, why)
    expect_identical(run(x, "second_pass", op = "copy", sentence = at("It held"),
                         after = at("Others left"))$check, why)
    expect_identical(run(x, "second_pass", op = "move", sentence = at("Some were harmed"),
                         after = at("Others left"))$check, why)
    expect_identical(run(x, "verbatim", op = "insert_quote", sentence = at("Most people"), study = 2,
                         quote = "Harm was seen in some people.")$check, why)
    # What adds none is made: the same rewrite where the study was shown, a
    # sound one beside the bad citations, and a move within the section.
    expect_identical(run(x, "rewrite_flagged", op = "rewrite", sentence = at("Many were not"),
                         text = "Many were not harmed [study 2].")$status, "applied")
    expect_identical(run(x, "rewrite_flagged", op = "rewrite", sentence = at("Most people"),
                         text = "Most people improved [study 1].")$status, "applied")
    expect_identical(run(x, "second_pass", op = "move", sentence = at("Harm was seen"),
                         after = at("Others left"))$status, "applied")
  }
})

test_that("a bad citation in one section does not excuse the same one in another", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L,
                    n_unverified = 0L, n = c(120L, 300L), stringsAsFactors = FALSE)
  sy <- suppressWarnings(gr_synthesise(tab, question = "Q?", outline = c(Size = "What", Harm = "Which"),
                                       client = hr_mock_client(function(m, p) "Text [study 1].")))
  sy$section_studies <- data.frame(section = c("Size", "Harm"), study = 1L)
  sy$text_marked <- "## Size\n\nHarm was seen [study 2]. It ended.\n\n## Harm\n\nMany were not. All left.\n"
  sy$recheck <- NULL
  edit <- list(op = "move", sentence = sentence_no(sy, "Harm was seen"),
               after = sentence_no(sy, "Many were not"), reason = "x")
  out <- quiet(gr_repair(sy, edits_client(edit), mode = "second_pass"))
  expect_identical(out$changes$check, "the edit adds a citation that cannot be verified in this section")
  expect_identical(out$synthesis$text_marked, sy$text_marked)
})

test_that("a flagged sentence that runs over a line break is offered for repair", {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  draft <- paste0("## Findings\n\nRevenue rose to 45.2 million dollars\n[study 1]. Most firms\n",
                  "grew quickly. Costs\nwere flat [study 1].\n- One item\n- Another item\n\nLast words\n")
  sy <- suppressWarnings(gr_recheck(sy, text_marked = draft))
  expect_identical(harnessr:::repair_flag_count(sy), sum(!is.na(sy$sentences$flag)))
  spans <- harnessr:::sentence_spans(draft, wrapped = TRUE)
  expect_identical(paste(spans, collapse = ""), draft)
  expect_identical(trimws(spans)[-1], harnessr:::split_sentences(draft))
  at <- which(grepl("Most firms", spans, fixed = TRUE))
  seen <- NULL
  edit <- jsonlite::toJSON(list(edits = list(list(op = "delete", sentence = at, reason = "x"))),
                           auto_unbox = TRUE)
  cl <- hr_mock_client(function(messages, params) {
    seen <<- messages[[2]]$content
    edit
  })
  out <- quiet(gr_repair(sy, cl, max_rounds = 1))
  expect_match(seen, "[FLAGGED]: Most firms grew quickly.", fixed = TRUE)
  expect_identical(out$changes$status, "applied")
  expect_match(out$synthesis$text_marked, "[study 1]. Costs\nwere flat", fixed = TRUE)
  expect_identical(out$flagged_after, out$flagged_before - 1L)
  # A suggestion is accepted on the same pieces.
  hint <- quiet(gr_repair(sy, cl, mode = "suggest"))
  expect_identical(quiet(gr_accept_repairs(hint, sy, 1))$text_marked, out$synthesis$text_marked)
})

test_that("an inserted quotation names no study number the reader cannot look up", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f, expand = FALSE))
  writeLines("We ran a randomised trial. We enrolled 120 people.", f)
  text <- "One trial enrolled 120 people [study 1]. Most people improved."
  cl <- hr_mock_client(function(messages, params) {
    seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)), collapse = " ")
    if (grepl("<studies>", seen, fixed = TRUE)) text else
      '{"authors":"Smith, J.","year":2019,"n":120,"n__quote":"We enrolled 120 people."}'
  })
  tab <- quiet(gr_extract(f, gr_fields(authors = "Authors", year = gr_field("Year", type = "integer"),
                                       n = gr_field("People", type = "integer")), client = cl))
  repaired <- function(style) {
    sy <- quiet(gr_synthesise(tab, question = "How many?", outline = c(Findings = "Size"),
                              client = cl, cite_style = style))
    edit <- list(op = "insert_quote", sentence = sentence_no(sy, "Most people"), study = 1,
                 quote = "We enrolled 120 people.", reason = "x")
    out <- quiet(gr_repair(sy, edits_client(edit), max_rounds = 1))
    expect_identical(out$changes$status, "applied")
    out$synthesis$text
  }
  expect_match(repaired("author-year"),
               "The study reports: \"We enrolled 120 people.\" (Smith, 2019).", fixed = TRUE)
  expect_match(repaired("numeric"), "Study 1 reports: \"We enrolled 120 people.\" (1).", fixed = TRUE)
  expect_match(repaired("marker"), "Study 1 reports: \"We enrolled 120 people.\" [study 1].", fixed = TRUE)
})

test_that("a flagged sentence that opens with a less-than sign is offered for repair", {
  sy <- readRDS(test_path("fixtures", "stages", "synthesis.rds"))
  sy <- suppressWarnings(gr_recheck(sy, text_marked = paste0(
    "## Findings\n\n<5% of people dropped out. Revenue rose to 45.2 million dollars [study 1].\n")))
  expect_identical(sum(!is.na(sy$sentences$flag)), 1L)
  expect_identical(harnessr:::repair_flag_count(sy), 1L)
  editable <- harnessr:::repair_editable
  expect_true(all(editable(c("<5% left.", "< 5% left.", "<= 5% left."))))
  expect_false(any(editable(c("<b>Bold</b>", "</div>", "<!-- note -->", "<https://example.org>"))))
})

test_that("a quotation of two sentences is not inserted, since its first would cite no study", {
  sy <- flagged_synthesis()
  sy$values$quote[sy$values$study == 1L] <- "We ran a trial. It was a randomised trial."
  at <- sentence_no(sy, "Most firms")
  run <- function(quote) quiet(gr_repair(sy, edits_client(
    list(op = "insert_quote", sentence = at, study = 1, quote = quote, reason = "x")),
    max_rounds = 1))
  both <- run("We ran a trial. It was a randomised trial.")
  expect_identical(both$changes$status, "reverted")
  expect_match(both$changes$check, "one sentence at a time", fixed = TRUE)
  expect_identical(both$flagged_after, both$flagged_before)
  for (q in c("We ran a trial.", "It was a randomised trial.", "It was a randomised trial")) {
    one <- run(q)
    expect_identical(one$changes$status, "applied", info = q)
    expect_identical(one$flagged_after, one$flagged_before, info = q)
  }
})
