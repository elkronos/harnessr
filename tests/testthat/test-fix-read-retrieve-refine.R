# Fixes in the document readers' shared pieces: reciprocal rank fusion in
# retrieve and iterative (R/doc-read-retrieve.R), the ledger edits of the
# refine reader (R/doc-read-refine.R), and restate = "window"
# (R/doc-read-prompts.R). All offline.

frr_chunks <- function(txt) {
  new_chunks(txt, "precomputed", gr_segment_spec(max_tokens = max(hr_count_tokens(txt), 32L)))
}

# --- reciprocal rank fusion ---------------------------------------------------

test_that("rrf gives nothing for a list that did not retrieve the chunk", {
  dense <- seq(1, 0.01, length.out = 100)
  bm <- numeric(100); bm[10] <- 2.5
  fused <- rrf_scores(list(dense, bm), 60, retrieved = list(NULL, bm > 0))
  # The one chunk both lists retrieved is first, as the method defines it.
  expect_identical(which.max(fused), 10L)
  expect_equal(fused[10], 1 / 70 + 1 / 61)
  # Every other chunk has its cosine term alone.
  expect_equal(fused[-10], 1 / (60 + (1:100)[-10]))
  # Several matches: ranked among themselves, all lifted above the unmatched.
  bm5 <- numeric(100); bm5[c(10, 40, 60, 80, 90)] <- c(5, 4, 3, 2, 1)
  fused5 <- rrf_scores(list(dense, bm5), 60, retrieved = list(NULL, bm5 > 0))
  expect_equal(fused5[40], 1 / 100 + 1 / 62)
  expect_true(all(rank(-fused5)[c(10, 40, 60, 80, 90)] <= 5))
  # Without `retrieved` every item is ranked in every list, as before.
  expect_equal(rrf_scores(list(c(3, 2, 1)), k = 1), c(1 / 2, 1 / 3, 1 / 4))
  # A list that retrieved nothing adds nothing.
  expect_equal(rrf_scores(list(c(3, 2, 1), c(0, 0, 0)), k = 1,
                          retrieved = list(NULL, rep(FALSE, 3))), c(1 / 2, 1 / 3, 1 / 4))
})

test_that("fusion = 'rrf' ranks a lexical match above chunks with no shared word", {
  texts <- c(paste("Filler sentence number", 1:9, "about the weather."),
             "Revenue was 45.2 million dollars.",
             paste("Another sentence number", 11:30, "about the garden."))
  dense <- seq(0.9, 0.1, length.out = 30)
  q <- "What was revenue?"
  bm <- bm25_scores(texts, q)
  expect_identical(which(bm > 0), 10L)
  fused <- fuse_scores(dense, texts, q, list(fusion = "rrf"))
  expect_identical(which.max(fused), 10L)
  expect_equal(fused[-10], 1 / (60 + (1:30)[-10]))
  # The scores stay inside the range the settings document.
  expect_true(all(fused > 0 & fused <= 2 / 61))
  # The default fusion is untouched.
  expect_identical(fuse_scores(dense, texts, q, list()), dense)
})

# --- refine ledger edits ------------------------------------------------------

test_that("ledger edits are read in the forms a model wraps them in", {
  expect_identical(ledger_apply(character(0), "**ADD:** Revenue was 45.2 million."),
                   "Revenue was 45.2 million.")
  expect_identical(ledger_apply(character(0), "**ADD: Revenue was 45.2 million.**"),
                   "Revenue was 45.2 million.")
  expect_identical(ledger_apply(character(0), "1. ADD: Profit doubled.\n2) add: Costs fell."),
                   c("Profit doubled.", "Costs fell."))
  expect_identical(ledger_apply(c("a", "b", "c"),
                                "DROP 1 and 2\nREPLACE 3 - Costs rose.\n1. ADD: Profit doubled."),
                   c("Costs rose.", "Profit doubled."))
  expect_identical(ledger_apply(c("a", "b", "c", "d"), "- DROP 1, 2 & 4"), "c")
  expect_identical(ledger_apply(c("a", "b"), "**REPLACE 2:** B\n* DROP #1"), "B")
  # A finding's own punctuation is kept word for word.
  expect_identical(ledger_apply(character(0), "ADD: `gr_read()` returns 3 * 2."),
                   "`gr_read()` returns 3 * 2.")
  # The plain forms, as before.
  expect_identical(ledger_apply(c("a", "b", "c"),
                                "REPLACE 2: B\nDROP 3\nADD: d\nREPLACE 7: x\nnoise"),
                   c("a", "B", "d"))
})

test_that("ledger_edits() counts what it applied, ignored and could not read", {
  e <- ledger_edits(c("a", "b", "c"), "REPLACE 2: B\nDROP 3\nADD: d\nREPLACE 7: x\nnoise\n\n")
  expect_identical(e$ledger, c("a", "B", "d"))
  expect_identical(e$applied, 3L)
  expect_identical(e$ignored, 1L)
  expect_identical(e$unparsed, 1L)
  none <- ledger_edits(c("a"), "**NONE**")
  expect_identical(none$ledger, "a")
  expect_identical(c(none$none, none$recognised, none$unparsed), c(1L, 1L, 0L))
  prose <- ledger_edits(c("a"), "The excerpt says revenue rose.\n3 findings stand.")
  expect_identical(prose$ledger, "a")
  expect_identical(c(prose$recognised, prose$unparsed), c(0L, 2L))
  # A list number is taken off only before a keyword.
  expect_identical(ledger_edits(character(0), "1. Revenue rose.")$unparsed, 1L)
  expect_identical(ledger_edits(c("a"), "")$unparsed, 0L)
})

test_that("a ledger reply in markdown bold is applied, not lost", {
  ch <- frr_chunks(c("Revenue was 45.2 million dollars in 2023.", "Costs were 12 million."))
  cl <- hr_mock_client(function(m, p) {
    if (grepl("Reply with the edits", m[[length(m)]]$content, fixed = TRUE)) {
      if (grepl("Revenue", m[[4]]$content)) return("**ADD:** Revenue was 45.2 million dollars.")
      return("**NONE**")
    }
    "Revenue was 45.2 million dollars."
  })
  a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("refine", refine_state = "ledger")))
  expect_identical(a$answer, "Revenue was 45.2 million dollars.")
  expect_identical(a$notes$ledger_items, 1L)
  expect_identical(a$notes$ledger_unparsed_lines, 0L)
  expect_identical(a$notes$failed_calls, 0L)
  expect_false(a$partial)
})

test_that("a ledger reply the code cannot read is a failed call, not a clean miss", {
  ch <- frr_chunks(c("Revenue was 45.2 million dollars in 2023.", "Costs were 12 million.",
                     "Staff numbered 300."))
  cl <- hr_mock_client(function(m, p) {
    excerpt <- m[[4]]$content
    if (grepl("Costs", excerpt)) return("NONE")
    "I would note that the excerpt gives a figure.\nIt should go in the ledger."
  })
  a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("refine", refine_state = "ledger")))
  expect_true(is_not_found(a$answer))
  expect_true(a$partial)
  expect_identical(a$notes$failed_calls, 2L)
  expect_identical(a$notes$visited, 1L)
  expect_identical(a$notes$ledger_unparsed_lines, 4L)
  expect_identical(a$notes$ledger_items, 0L)
  # Stray prose beside an edit that was read: noted, and the chunk counts.
  cl2 <- hr_mock_client(function(m, p) {
    if (grepl("Reply with the edits", m[[length(m)]]$content, fixed = TRUE)) {
      return("Here are the edits:\nADD: A finding.\nREPLACE 9: Nothing there.")
    }
    "An answer."
  })
  b <- quiet(gr_read(ch, "What was revenue?", cl2, gr_read_spec("refine", refine_state = "ledger")))
  expect_identical(b$notes$visited, 3L)
  expect_identical(b$notes$failed_calls, 0L)
  expect_identical(b$notes$ledger_unparsed_lines, 3L)
  expect_identical(b$notes$ledger_ignored_edits, 3L)
  expect_identical(b$notes$ledger_items, 3L)
  # The draft state carries no ledger notes.
  cl3 <- hr_mock_client(function(m, p) "A draft.")
  d <- quiet(gr_read(ch, "What was revenue?", cl3, gr_read_spec("refine")))
  expect_null(d$notes$ledger_unparsed_lines)
})

# --- restate = "window" -------------------------------------------------------

test_that("restate = 'window' uses the model's recorded effective window", {
  hr_register_model("frr-win-model", context_window = 200000L, max_output = 4000L,
                    effective_window = 8000L)
  sp <- quiet(gr_read_spec("stuff", model = "frr-win-model", restate = "window"))
  how <- restate_how(sp)
  expect_identical(as.character(how), "auto")
  expect_identical(attr(how, "tokens"), 8000L)
  expect_identical(attr(how, "window"), "effective_window")
  body <- paste(rep("word", 20000), collapse = " ")
  expect_gt(hr_count_tokens(body), 8000)
  expect_lt(hr_count_tokens(body), 50000)
  expect_true(restate_now(body, how))
  expect_false(restate_now(paste(rep("word", 2000), collapse = " "), how))
  msgs <- answer_messages("What was revenue?", body, restate = how)
  expect_match(msgs[[2]]$content, "^Question: What was revenue\\?")
})

test_that("restate = 'window' falls back to 50,000 tokens with no window recorded", {
  hr_register_model("frr-nowin-model", context_window = 200000L, max_output = 4000L)
  sp <- quiet(gr_read_spec("stuff", model = "frr-nowin-model", restate = "window"))
  how <- restate_how(sp)
  expect_identical(attr(how, "tokens"), 50000L)
  expect_match(attr(how, "window"), "no effective window recorded", fixed = TRUE)
  expect_false(restate_now(paste(rep("word", 20000), collapse = " "), how))
  # An unknown model has no window either, and does not warn from here.
  expect_silent(how2 <- restate_how(list(restate = "window", model = "frr-no-such-model")))
  expect_identical(attr(how2, "tokens"), 50000L)
  # The other modes are untouched, restate_tokens included.
  how3 <- restate_how(list(restate = "auto", restate_tokens = 100L, model = "frr-win-model"))
  expect_identical(attr(how3, "tokens"), 100)
  expect_null(attr(how3, "window"))
})

# --- second pass: review of the ledger fixes ----------------------------------

test_that("a finding's own markdown is kept word for word", {
  expect_identical(ledger_apply(character(0), "ADD: **Revenue** rose"), "**Revenue** rose")
  expect_identical(ledger_apply(character(0), "ADD: *p* < 0.05"), "*p* < 0.05")
  expect_identical(ledger_apply(character(0), "ADD: _x_y_"), "_x_y_")
  expect_identical(ledger_apply(character(0), "ADD:**Revenue** rose"), "**Revenue** rose")
  expect_identical(ledger_apply(character(0), "**ADD**: x is *important*"), "x is *important*")
  expect_identical(ledger_apply(character(0), "**ADD:** x is *important*"), "x is *important*")
  expect_identical(ledger_apply(character(0), "**ADD:** **Revenue** rose"), "**Revenue** rose")
  # The whole line in bold: only the markers that opened it are taken off.
  expect_identical(ledger_apply(character(0), "**ADD: x is *important***"), "x is *important*")
  expect_identical(ledger_apply(character(0), "**ADD: x"), "x")
  expect_identical(ledger_apply(c("a"), "REPLACE 1: **A** b"), "**A** b")
  expect_identical(ledger_apply(c("a", "b"), "REPLACE 2: **Revenue** rose"),
                   c("a", "**Revenue** rose"))
  expect_identical(ledger_apply(c("a"), "**REPLACE 1**: A is *big*"), "A is *big*")
  expect_identical(ledger_apply(c("a"), "**REPLACE** 1: A is *big*"), "A is *big*")
  expect_identical(ledger_apply(c("a"), "**REPLACE 1 -** A"), "A")
  expect_identical(ledger_apply(c("a"), "REPLACE 1 - **A** b"), "**A** b")
  # The wrapped forms of the first pass, unchanged.
  expect_identical(ledger_apply(character(0), "**ADD:** x"), "x")
  expect_identical(ledger_apply(character(0), "**ADD: x**"), "x")
  expect_identical(ledger_apply(c("a", "b"), "**REPLACE 2:** B"), c("a", "B"))
})

test_that("a dash after REPLACE's number needs white space on both sides", {
  e <- ledger_edits(c("a", "b"), "REPLACE 2 -5 degrees")
  expect_identical(e$ledger, c("a", "b"))
  expect_identical(c(e$applied, e$ignored, e$unparsed), c(0L, 0L, 1L))
  expect_identical(ledger_edits(c("a", "b"), "REPLACE 2-5 degrees")$unparsed, 1L)
  expect_identical(ledger_apply(c("a", "b"), "REPLACE 2 - -5 degrees"), c("a", "-5 degrees"))
  expect_identical(ledger_apply(c("a", "b"), "REPLACE 2: -5 degrees"), c("a", "-5 degrees"))
  # A separator with no text after it is an edit that carried nothing.
  expect_identical(ledger_edits(c("a", "b"), "REPLACE 2 -")$ignored, 1L)
})

test_that("a range on a DROP line drops every finding in it, and says what it could not", {
  e <- ledger_edits(c("a", "b", "c", "d"), "DROP 1-3")
  expect_identical(e$ledger, "d")
  expect_identical(c(e$applied, e$ignored, e$unparsed), c(3L, 0L, 0L))
  expect_identical(ledger_apply(c("a", "b", "c", "d"), "DROP 2 to 3"), c("a", "d"))
  expect_identical(ledger_apply(c("a", "b", "c", "d"), "DROP #1 - #2, 4"), "c")
  # Past the end of the ledger: the part that exists goes, the rest is counted once.
  over <- ledger_edits(c("a", "b", "c"), "DROP 2-2000000000")
  expect_identical(over$ledger, "a")
  expect_identical(c(over$applied, over$ignored), c(2L, 1L))
  # Backwards, wholly outside, or too large to be a number: nothing dropped.
  for (bad in c("DROP 3-1", "DROP 7-9", "DROP 1-99999999999999999999")) {
    b <- ledger_edits(c("a", "b", "c"), bad)
    expect_identical(b$ledger, c("a", "b", "c"), info = bad)
    expect_identical(c(b$applied, b$ignored), c(0L, 1L), info = bad)
  }
  # Single numbers, as before.
  expect_identical(ledger_apply(c("a", "b", "c", "d"), "DROP 1 and 2"), c("c", "d"))
})

test_that("a ledger reply from which nothing took effect is a failed call", {
  ch <- frr_chunks(c("Revenue was 45.2 million dollars in 2023.", "Costs were 12 million."))
  replies <- c("**ADD:**\nRevenue was 45.2 million dollars.",
               "REPLACE 1: Revenue was 45.2 million.",
               "ADD:",
               "DROP 4")
  for (reply in replies) {
    cl <- hr_mock_client(function(m, p) reply)
    a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("refine", refine_state = "ledger")))
    expect_true(is_not_found(a$answer), info = reply)
    expect_true(a$partial, info = reply)
    expect_identical(a$notes$failed_calls, 2L, info = reply)
    expect_identical(a$notes$visited, 0L, info = reply)
    expect_identical(a$notes$ledger_items, 0L, info = reply)
    expect_gt(a$notes$ledger_unparsed_lines + a$notes$ledger_ignored_edits, 0L)
  }
  # NONE beside a stray line, and an ignored edit beside an applied one: read.
  cl2 <- hr_mock_client(function(m, p) {
    if (grepl("Reply with the edits", m[[length(m)]]$content, fixed = TRUE)) {
      if (grepl("Revenue", m[[4]]$content)) return("ADD: Revenue was 45.2 million.\nDROP 9")
      return("Here are the edits:\nNONE")
    }
    "Revenue was 45.2 million."
  })
  b <- quiet(gr_read(ch, "What was revenue?", cl2, gr_read_spec("refine", refine_state = "ledger")))
  expect_false(b$partial)
  expect_identical(b$notes$visited, 2L)
  expect_identical(b$notes$failed_calls, 0L)
  expect_identical(b$notes$ledger_unparsed_lines, 1L)
  expect_identical(b$notes$ledger_ignored_edits, 1L)
  expect_identical(b$notes$ledger_items, 1L)
})

# --- third pass: what gr_read_spec() says about restate = "window" ------------

test_that("gr_window_unmeasured is given only for a model with no window recorded", {
  hr_register_model("frr-warn-win", context_window = 200000L, max_output = 4000L,
                    effective_window = 8000L)
  hr_register_model("frr-warn-nowin", context_window = 200000L, max_output = 4000L)
  window_warnings <- function(expr) {
    seen <- character()
    withCallingHandlers(expr, gr_window_unmeasured = function(w) {
      seen <<- c(seen, conditionMessage(w))
      invokeRestart("muffleWarning")
    }, warning = function(w) invokeRestart("muffleWarning"))
    seen
  }
  # A recorded window is what the readers use, so nothing is unmeasured.
  expect_length(window_warnings(gr_read_spec("stuff", model = "frr-warn-win",
                                             restate = "window")), 0L)
  # None recorded: the warning, naming the fallback and how to record a window.
  msg <- window_warnings(gr_read_spec("stuff", model = "frr-warn-nowin", restate = "window"))
  expect_length(msg, 1L)
  expect_match(msg, "This model has no effective window recorded", fixed = TRUE)
  expect_match(msg, "hr_register_model(effective_window = )", fixed = TRUE)
  expect_match(msg, "50,000 tokens", fixed = TRUE)
  expect_no_match(msg, "No model's effective window is measured yet", fixed = TRUE)
  # A model the registry does not know has no window either.
  expect_length(window_warnings(gr_read_spec("stuff", model = "frr-warn-unknown",
                                             restate = "window")), 1L)
  # No model in the spec: the `model` option is looked up, as the readers do.
  old <- hr_options(model = "frr-warn-nowin")
  on.exit(hr_options(old), add = TRUE)
  msg <- window_warnings(gr_read_spec("stuff", restate = "window"))
  expect_length(msg, 1L)
  expect_match(msg, "looked up when the request is built", fixed = TRUE)
  expect_match(msg, "50,000 tokens", fixed = TRUE)
  hr_options(model = "frr-warn-win")
  expect_length(window_warnings(gr_read_spec("stuff", restate = "window")), 0L)
  # The other modes never give it.
  expect_length(window_warnings(gr_read_spec("stuff", model = "frr-warn-nowin",
                                             restate = "auto")), 0L)
})

test_that("the fusion and restate help say what the code does", {
  src <- test_path("..", "..", "R", "doc-read-spec.R")
  skip_if_not(file.exists(src), "source tree not available")
  txt <- paste(sub("^#' ?", "", grep("^#'", readLines(src, warn = FALSE), value = TRUE)),
               collapse = " ")
  txt <- gsub("\\s+", " ", txt)
  expect_no_match(txt, "effective window is measured yet", fixed = TRUE)
  expect_match(txt, "effective window recorded for the model", fixed = TRUE)
  expect_no_match(txt, "over the two rankings", fixed = TRUE)
  expect_match(txt, "only when it shares a word with the query", fixed = TRUE)
})

test_that("refine asks for citations in every request that writes the answer or a finding", {
  ch <- frr_chunks(c("Revenue was 45.2 million.", "Costs were 30 million.", "Staff numbered 90."))
  systems <- function(...) {
    cl <- hr_mock_client(function(messages, params) {
      if (grepl("numbered ledger", messages[[1]]$content, fixed = TRUE)) "ADD: A finding [chunk 1]."
      else "Revenue was 45.2 million [chunk 1]."
    })
    quiet(gr_read(ch, "What were the figures?", cl, gr_read_spec("refine", ...)))
    vapply(cl$calls(), function(k) k$messages[[1]]$content, character(1))
  }
  draft <- systems(cite = TRUE)
  expect_length(draft, 3L)
  expect_true(all(grepl("[chunk", draft, fixed = TRUE)))
  led <- systems(cite = TRUE, refine_state = "ledger")
  expect_length(led, 4L)
  expect_true(all(grepl("[chunk", led, fixed = TRUE)))
  # Findings without an id give the last request nothing to cite.
  bare <- hr_mock_client(function(messages, params) {
    if (grepl("numbered ledger", messages[[1]]$content, fixed = TRUE)) "ADD: A finding." else "Yes."
  })
  a <- quiet(gr_read(ch, "What were the figures?", bare,
                     gr_read_spec("refine", cite = TRUE, refine_state = "ledger")))
  expect_true(a$notes$cite_dropped)
  expect_false(grepl("[chunk", bare$calls()[[4]]$messages[[1]]$content, fixed = TRUE))
  # Not asked: the prompts are byte for byte the ones they were.
  pr <- harnessr:::.gr_prompts
  expect_identical(systems(), c(pr$answer_system, pr$refine_system, pr$refine_system))
  expect_identical(systems(refine_state = "ledger"),
                   c(rep(pr$refine_ledger_system, 3L), pr$answer_system))
})

test_that("a DROP line drops every finding it lists, or counts the part it could not read", {
  led <- c("a", "b", "c", "d")
  for (ln in c("DROP 1, 2, and 3", "DROP 1, 2, & 3", "DROP 1; 2; 3", "DROP 1/2/3", "DROP 1, 2; and 3.",
               "DROP 1, finding 2 and finding 3", "DROP 1-2, and 3 (superseded)", "**DROP 1, 2, and 3**",
               "DROP 1, 2, and 3 - superseded", "DROP 1, 2, plus 3", "DROP 1, 2 + 3", "DROP 1, 2, as well as 3",
               "DROP 1, **2**, and **3**", "DROP 1; 2 - 3", "DROP 1, 2, and 3 because they were superseded")) {
    e <- ledger_edits(led, ln)
    expect_identical(e$ledger, "d", label = ln)
    expect_identical(c(e$applied, e$ignored, e$unparsed), c(3L, 0L, 0L), label = ln)
  }
  # A number that opens an explanation is not dropped, and is counted.
  for (ln in c("DROP 2; finding 3 covers it", "DROP 2, and 3 covers it", "DROP 2; 3.5 mg was a typo",
               "DROP 2 (superseded), 3", "DROP 2; DROP 3", "DROP 2, REPLACE 3: x", "DROP 2; ADD: x",
               "DROP 2, or 3", "DROP 2 or 3", "DROP 2; finding 3 (newer) covers it", "DROP 2; 3 - 4 cover it",
               "DROP 2...3")) {
    e <- ledger_edits(led, ln)
    expect_identical(e$ledger, c("a", "c", "d"), label = ln)
    expect_identical(c(e$applied, e$ignored, e$unparsed), c(1L, 1L, 0L), label = ln)
  }
  # An explanation that names no further finding is not counted.
  for (ln in c("DROP 2 (superseded)", "DROP 2, superseded by the new figure", "DROP 2 because it is wrong")) {
    expect_identical(ledger_edits(led, ln)[c("ledger", "applied", "ignored")],
                     list(ledger = c("a", "c", "d"), applied = 1L, ignored = 0L), label = ln)
  }
})

test_that("a range written with spaces on a DROP line is dropped whole, whatever follows it", {
  led <- c("a", "b", "c", "d")
  dash <- c("-", "\u2013", "\u2014", "to")
  after <- c("", " as superseded", ", superseded by the new figures", " were superseded", " - superseded",
             " (superseded)", ": superseded", " covers it")
  for (d in dash) for (w in after) {
    ln <- paste0("DROP 1 ", d, " 3", w)
    e <- ledger_edits(led, ln)
    expect_identical(e$ledger, "d", label = ln)
    expect_identical(c(e$applied, e$ignored, e$unparsed), c(3L, 0L, 0L), label = ln)
  }
  # A list the reader always took, with words after it.
  for (ln in c("DROP 1, 2 and 3 as superseded", "DROP 1 2 3, superseded", "DROP 1 & 2, 3 were superseded")) {
    e <- ledger_edits(led, ln)
    expect_identical(list(e$ledger, e$applied, e$ignored), list("d", 3L, 0L), label = ln)
  }
  # Lists whose last number may open an explanation: counted, never silent.
  for (ln in c("DROP 1, 2, or 3", "DROP 1, 2, and 3 as superseded", "DROP 1 - 2, and 3 covers it")) {
    e <- ledger_edits(led, ln)
    expect_identical(list(e$ledger, e$applied, e$ignored), list(c("c", "d"), 2L, 1L), label = ln)
  }
})
