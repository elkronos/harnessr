# Fixes in screening and extraction measurement: the "majority" rule for
# several screening draws (gr_screen), forming a reviewer consensus again
# under another rule (gr_reference_consensus), unreadable cells of an
# extraction that kept no answers (gr_extract_agreement), and held-out seeds
# with copies (gr_search_recall).

fse_quiet <- function(expr) suppressWarnings(suppressMessages(expr))
fse_draw <- function(decision, ok = TRUE) {
  list(ok = ok, decision = if (ok) decision else NA_character_,
       reason = paste("Said", decision), criterion = NA_character_)
}

# --- gr_screen(sample_rule = "majority") ------------------------------------

test_that("a majority is of every draw sent, not of the draws that were read", {
  unread <- fse_draw(NA, ok = FALSE)
  one <- combine_draws(list(fse_draw("exclude"), unread, unread), "majority")
  expect_identical(one$decision, "unclear")
  expect_match(one$reason, "did not settle it")
  # Two of five is the largest group and still no majority.
  two <- combine_draws(list(fse_draw("exclude"), fse_draw("exclude"), fse_draw("include"),
                            fse_draw("unclear"), unread), "majority")
  expect_identical(two$decision, "unclear")
  # The same for an inclusion: a plurality is not a majority.
  inc <- combine_draws(list(fse_draw("include"), fse_draw("include"), fse_draw("exclude"),
                            fse_draw("unclear"), fse_draw("unclear")), "majority")
  expect_identical(inc$decision, "unclear")
  # More than half of all draws still decides, read or not.
  expect_identical(combine_draws(list(fse_draw("exclude"), fse_draw("exclude"), unread),
                                 "majority")$decision, "exclude")
  expect_identical(combine_draws(list(fse_draw("exclude"), fse_draw("exclude"),
                                      fse_draw("unclear")), "majority")$decision, "exclude")
  expect_identical(combine_draws(list(fse_draw("include"), fse_draw("exclude"),
                                      fse_draw("include")), "majority")$decision, "include")
  # Half is not more than half.
  expect_identical(combine_draws(list(fse_draw("exclude"), fse_draw("exclude"),
                                      fse_draw("include"), fse_draw("include")),
                                 "majority")$decision, "unclear")
})

test_that("gr_screen does not exclude on one readable draw in three under majority", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines(paste("We randomly assigned 120 adults to two groups and report",
                   "the primary outcome at twelve weeks."), f)
  cl <- hr_mock_client(function(messages, params) {
    k <- max(1L, as.integer(params$draw_index %||% 0L))
    if (k == 1L) '{"decision":"exclude","reason":"Draw 1.","criterion":"Animal study","quote":null}'
    else "this reply is not JSON"
  })
  x <- fse_quiet(gr_screen(f, question = "Does it work?",
                           include = c("Randomised comparison", "Enrols adults"),
                           exclude = "Animal study", client = cl,
                           samples = 3, sample_rule = "majority"))
  expect_identical(x$table$sample_decisions, "exclude, none, none")
  expect_identical(x$table$decision, "unclear")
})

# --- gr_reference_consensus() -----------------------------------------------

test_that("a formed consensus can be formed again under another rule", {
  sheet <- data.frame(document = paste0("d", 1:5, ".pdf"),
                      human_decision_1 = c("include", "include", "exclude", "exclude", "include"),
                      human_decision_2 = c("include", "exclude", "exclude", "include", "exclude"),
                      human_decision_3 = c("include", "exclude", "exclude", "exclude", NA),
                      stringsAsFactors = FALSE)
  maj <- gr_reference_consensus(sheet, "majority")
  expect_null(maj[["consensus"]])
  any1 <- gr_reference_consensus(sheet, "any_include")
  any2 <- gr_reference_consensus(maj, "any_include")
  expect_identical(any2$human_decision, any1$human_decision)
  expect_identical(any2$consensus_from, any1$consensus_from)
  # And back: the first consensus is not read as an adjudicator's rulings.
  maj2 <- gr_reference_consensus(any1, "majority")
  expect_identical(maj2$human_decision, maj$human_decision)
  expect_identical(maj2$consensus_from, maj$consensus_from)
  expect_error(gr_reference_consensus(maj, "adjudicated"), class = "gr_reference_conflict")
})

test_that("an adjudicator's rulings survive forming the sheet again", {
  sheet <- data.frame(document = c("a", "b", "c"),
                      human_decision_1 = c("include", "include", "exclude"),
                      human_decision_2 = c("include", "exclude", "exclude"),
                      human_decision = c(NA, "exclude", NA),
                      stringsAsFactors = FALSE)
  adj <- gr_reference_consensus(sheet, "adjudicated")
  expect_identical(adj$consensus_from, c("unanimous", "adjudicated", "unanimous"))
  again <- gr_reference_consensus(adj, "adjudicated")
  expect_identical(again$human_decision, c("include", "exclude", "exclude"))
  expect_identical(again$consensus_from, adj$consensus_from)
})

test_that("rulings in human_decision are not lost to a rule that did not use them", {
  sheet <- data.frame(document = c("a", "b", "c"),
                      human_decision_1 = c("include", "include", "exclude"),
                      human_decision_2 = c("exclude", "include", "exclude"),
                      human_decision = c("exclude", NA, NA),
                      stringsAsFactors = FALSE)
  maj <- gr_reference_consensus(sheet, "majority")
  expect_identical(maj$human_decision[1], "exclude")
  expect_identical(maj$consensus_from[1], "adjudicated")
  # any_include does not use the ruling; it is kept in `consensus`.
  any1 <- gr_reference_consensus(sheet, "any_include")
  expect_identical(any1$human_decision[1], "include")
  expect_identical(any1[["consensus"]], c("exclude", NA, NA))
  for (rule in c("majority", "adjudicated", "any_include")) {
    direct <- gr_reference_consensus(sheet, rule)
    again <- gr_reference_consensus(any1, rule)
    expect_identical(again$human_decision, direct$human_decision)
    expect_identical(again$consensus_from, direct$consensus_from)
  }
  # A sheet with no ruling gains no column.
  sheet$human_decision <- NULL
  expect_null(gr_reference_consensus(sheet, "any_include")[["consensus"]])
})

# --- gr_extract_agreement() -------------------------------------------------

fse_fields <- function() {
  gr_fields(design = gr_field("Study design"),
            n = gr_field("Number randomised", type = "integer"))
}
fse_extraction <- function(table, answers = list()) {
  structure(list(table = table, fields = fse_fields(), answers = answers),
            class = "gr_extraction")
}

test_that("an extraction without answers says its empty cells may be unreadable", {
  tab <- data.frame(document = c("a", "b", "c"), design = c("rct", "rct", "cohort"),
                    n = c(NA, NA, 40L), n_filled = c(1L, 1L, 2L),
                    n_unverified = c(2L, 0L, 1L), status = "ok", stringsAsFactors = FALSE)
  person <- data.frame(document = c("a", "b", "c"), design = c("rct", "rct", "cohort"),
                       n = c(NA, NA, 40))
  ag <- gr_extract_agreement(fse_extraction(tab), person, B = 0)
  # Only "a" can hide an unreadable value: "b" has nothing unverified and "c"
  # has no empty cell.
  hit <- grep("could not be read", ag$notes, value = TRUE)
  expect_length(hit, 1L)
  expect_match(hit, "`x` is a gr_extract() result without its answers", fixed = TRUE)
  expect_match(hit, "1 empty cell(s) in 1 document(s)", fixed = TRUE)
  expect_match(hit, "starting with 'a'", fixed = TRUE)
  expect_match(hit, "keep_answers = TRUE", fixed = TRUE)
  expect_true(any(grepl("could not be read", capture.output(print(ag)))))
  # With the answers kept the cell is unknown and nothing is left to say.
  kept <- gr_extract_agreement(
    fse_extraction(tab, list(a = list(notes = list(unknown = "n")))), person, B = 0)
  expect_false(any(grepl("could not be read", kept$notes)))
  expect_identical(kept$pairs$x_state[kept$pairs$field == "n"],
                   c("unknown", "not reported", "value"))
  # Nothing unverified anywhere: no note, as before.
  tab$n_unverified <- 0L
  expect_false(any(grepl("could not be read",
                         gr_extract_agreement(fse_extraction(tab), person, B = 0)$notes)))
  # A plain data frame makes no such claim about its cells.
  tab$n_unverified <- 2L
  expect_false(any(grepl("could not be read",
                         gr_extract_agreement(tab, person, fields = fse_fields(),
                                              B = 0)$notes)))
})

test_that("only a known zero in n_unverified rules an unreadable cell out", {
  person <- data.frame(document = c("a", "b"), design = c("rct", "rct"), n = c(NA, NA))
  tab <- data.frame(document = c("a", "b"), design = c("rct", "rct"), n = c(NA, NA),
                    status = "ok", stringsAsFactors = FALSE)
  noted <- function(t) {
    grep("could not be read", gr_extract_agreement(fse_extraction(t), person, B = 0)$notes,
         value = TRUE)
  }
  # No n_unverified column at all.
  expect_match(noted(tab), "2 empty cell(s) in 2 document(s)", fixed = TRUE)
  # A missing count, and one that is not a number.
  tab$n_unverified <- c(NA, 0L)
  expect_match(noted(tab), "1 empty cell(s) in 1 document(s)", fixed = TRUE)
  tab$n_unverified <- c("0", "?")
  expect_match(noted(tab), "starting with 'b'", fixed = TRUE)
  tab$n_unverified <- c(0L, 0L)
  expect_length(noted(tab), 0L)
  # A row that failed is unknown throughout and adds nothing to the count.
  tab$n_unverified <- c(NA, NA); tab$status <- c("failed", "ok")
  expect_match(noted(tab), "1 empty cell(s) in 1 document(s)", fixed = TRUE)
  # A plain data frame without the column still makes no such claim.
  tab$n_unverified <- NULL
  expect_false(any(grepl("could not be read",
                         gr_extract_agreement(tab, person, fields = fse_fields(),
                                              B = 0)$notes)))
})

test_that("an unknown_fields column marks unreadable cells without the answers", {
  tab <- data.frame(document = c("a", "b"), design = c("rct", "rct"), n = c(NA, NA),
                    n_unverified = c(2L, 1L), unknown_fields = c("n", NA),
                    stringsAsFactors = FALSE)
  person <- data.frame(document = c("a", "b"), design = c("rct", "rct"), n = c(NA, NA))
  ag <- gr_extract_agreement(fse_extraction(tab), person, B = 0)
  expect_identical(ag$pairs$x_state[ag$pairs$field == "n"], c("unknown", "not reported"))
  rep <- ag$table[ag$table$field == "n" & ag$table$part == "reported", ]
  expect_identical(c(rep$n, rep$unknown), c(1L, 1L))
  expect_false(any(grepl("could not be read", ag$notes)))
  # The column is bookkeeping, never a field, and a data frame may carry it.
  plain <- gr_extract_agreement(tab, person, B = 0)
  expect_identical(unique(plain$table$field), c("design", "n"))
  expect_identical(plain$pairs$x_state[plain$pairs$field == "n"], c("unknown", "not reported"))
})

fse_paper <- function(env = parent.frame()) {
  f <- tempfile(fileext = ".txt")
  withr::defer(unlink(f), envir = env)
  writeLines("We randomly assigned 120 adults (60 per arm) to two groups. The design was an RCT.",
             f)
  f
}

test_that("a default gr_extract() names its unreadable cell, so it is left out as unknown", {
  f <- fse_paper()
  cl <- hr_mock_client(function(messages, params) '{"design":"RCT","n":"120 (60 per arm)"}')
  dflt <- fse_quiet(gr_extract(f, fse_fields(), client = cl))
  expect_length(dflt$answers, 0L)
  expect_true(is.na(dflt$table$n))
  # The table says which empty cell was a value that could not be read.
  expect_identical(dflt$table[["unknown_fields"]], "n")
  expect_identical(names(dflt$table),
                   c("document", "document_id", "design", "n", "n_filled", "n_unverified",
                     "unknown_fields", "conflicts", "status", "duplicate_of", "error"))
  # Whatever the person has, the cell is unknown: no agreement the model did
  # not earn, no "not reported" disagreement, and nothing left to warn about.
  for (theirs in list(NA, 120)) {
    person <- data.frame(document = basename(f), design = "RCT", n = theirs)
    ag <- gr_extract_agreement(dflt, person, B = 0)
    expect_identical(ag$pairs$x_state[ag$pairs$field == "n"], "unknown")
    rep <- ag$table[ag$table$field == "n" & ag$table$part == "reported", ]
    expect_identical(c(rep$n, rep$unknown), c(0L, 1L))
    expect_false(any(grepl("could not be read", ag$notes)))
    expect_identical(unique(ag$table$field), c("design", "n"))
  }
  # The same figures as with the answers kept.
  person <- data.frame(document = basename(f), design = "RCT", n = NA)
  kept <- fse_quiet(gr_extract(f, fse_fields(), client = cl, keep_answers = TRUE))
  expect_identical(kept$table[["unknown_fields"]], "n")
  ag2 <- gr_extract_agreement(kept, person, B = 0)
  expect_identical(ag2$pairs$x_state[ag2$pairs$field == "n"], "unknown")
  expect_false(any(grepl("could not be read", ag2$notes)))
  expect_identical(ag2$table, gr_extract_agreement(dflt, person, B = 0)$table)
  # The table alone, saved and read back, carries it too.
  csv <- tempfile(fileext = ".csv")
  on.exit(unlink(csv), add = TRUE)
  utils::write.csv(dflt$table, csv, row.names = FALSE, na = "")
  back <- utils::read.csv(csv, stringsAsFactors = FALSE)
  ag3 <- gr_extract_agreement(back, person, fields = fse_fields(), B = 0)
  expect_identical(ag3$pairs$x_state[ag3$pairs$field == "n"], "unknown")
})

test_that("unknown_fields is empty for a cell the document does not report", {
  f <- fse_paper()
  # Every value readable: nothing is unknown.
  full <- fse_quiet(gr_extract(f, fse_fields(), client = hr_mock_client(
    function(messages, params) '{"design":"RCT","n":120}')))
  expect_identical(full$table[["unknown_fields"]], NA_character_)
  # A field left empty by the model is a finding, not an unknown.
  none <- fse_quiet(gr_extract(f, fse_fields(), client = hr_mock_client(
    function(messages, params) '{"design":"RCT","n":null}')))
  expect_true(is.na(none$table$n))
  expect_identical(none$table[["unknown_fields"]], NA_character_)
  person <- data.frame(document = basename(f), design = "RCT", n = NA)
  ag <- gr_extract_agreement(none, person, B = 0)
  expect_identical(ag$pairs$x_state[ag$pairs$field == "n"], "not reported")
})

test_that("the unknown_fields column is built from either note, and holds field names only", {
  f <- fse_paper()
  cl <- hr_mock_client(function(messages, params) '{"design":"RCT","n":"120 (60 per arm)"}')
  kept <- fse_quiet(gr_extract(f, fse_fields(), client = cl, keep_answers = TRUE))
  docs <- kept$table$document
  build <- function(notes) {
    ans <- kept$answers
    for (nm in names(notes)) ans[[docs]]$notes[nm] <- list(notes[[nm]])
    extraction_table(docs, ans, fse_fields(), kept$summary)[["unknown_fields"]]
  }
  # An answer restored from a store that recorded only `unreadable`.
  expect_identical(build(list(unknown = NULL, unreadable = "n")), "n")
  expect_identical(build(list(unknown = "n", unreadable = NULL)), "n")
  # Both fields, in the schema's order, whatever order the note has.
  expect_identical(build(list(unknown = c("n", "design"))), "design, n")
  # Something that is no field of the schema is not passed on as one.
  expect_identical(build(list(unknown = "zzz", unreadable = NULL)), NA_character_)
  # No answer at all: nothing to name, and the status says why.
  expect_identical(extraction_table(docs, list(), fse_fields(), kept$summary)[["unknown_fields"]],
                   NA_character_)
})

# --- gr_search_recall() -----------------------------------------------------

fse_found <- function() {
  data.frame(title = "Spaced practice and long-term retention in adults", year = "2019",
             doi = "10.1000/sp1", authors = "Smith, J.", stringsAsFactors = FALSE)
}
fse_known <- function() {
  data.frame(record_id = c("r1", "r2", "r3"),
             title = c("Spaced practice and long-term retention in adults",
                       "Spaced practice and long-term retention in adults",
                       "Sleep and memory consolidation in students"),
             year = c("2019", "2019", "2020"),
             doi = c("10.1000/sp1", "10.1000/sp1", "10.1000/sl9"),
             authors = c("Smith, J.", "Smith, J.", "Diaz, M."),
             duplicate_of = c(NA, "r1", NA), stringsAsFactors = FALSE)
}

test_that("a held-out seed is not dropped because its copy was left off the list", {
  r <- gr_search_recall(fse_found(), fse_known(), held_out = c(1, 3))
  all_row <- r$recall[r$recall$tier == "all", ]
  expect_identical(c(as.integer(all_row$found), as.integer(all_row$n)), c(1L, 2L))
  expect_identical(nrow(r$excluded), 0L)
  expect_identical(r$copies$seed, 2L)
  # Naming the copy, or every row, or a logical vector says the same thing.
  for (h in list(c(2, 3), c(1, 2, 3), c(TRUE, FALSE, TRUE))) {
    rr <- gr_search_recall(fse_found(), fse_known(), held_out = h)
    expect_identical(rr$recall, r$recall)
  }
  # A paper none of whose rows is held out is still left out.
  out <- gr_search_recall(fse_found(), fse_known(), held_out = 3)
  expect_identical(as.integer(out$recall$n[out$recall$tier == "all"]), 1L)
  expect_identical(out$excluded$seed, 1L)
})

test_that("held out in one copy and used to build in another is refused", {
  known <- fse_known()
  known$used_to_build <- c(FALSE, TRUE, FALSE)
  expect_error(gr_search_recall(fse_found(), known, held_out = c(1, 3)),
               "both held out and used to build", class = "gr_bad_seeds")
  # Without held_out the column alone decides, as before: any copy used.
  r <- gr_search_recall(fse_found(), known)
  expect_identical(r$excluded$seed, 1L)
})
