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
