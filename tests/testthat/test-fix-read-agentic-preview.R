# test-fix-read-agentic-preview.R: the agentic reader and the preview reader.
#
# Area: R/doc-read-agentic.R and R/doc-read-preview.R. Three defects:
#   1. agentic recorded as read (and used, and as evidence) chunks that the
#      tool loop cut out of the result before the model saw them;
#   2. preview gave a passage a section skim extracted to the section's first
#      chunk, wherever in the section it came from;
#   3. preview sized a skimmed section from the answering model's window while
#      sending it to skim_model, so a smaller skim model was refused the whole
#      section.
# Offline: every reply is scripted.

fx_chunks <- function(texts, section = NA_character_) {
  n <- length(texts)
  d <- data.frame(chunk_id = seq_len(n), text = texts, page = NA_integer_,
                  section = rep(section, length.out = n),
                  tokens = as.integer(vapply(texts, hr_count_tokens, numeric(1))),
                  stringsAsFactors = FALSE)
  structure(list(chunks = d, method = "test", source = "mem", spec = list()),
            class = "gr_chunks")
}
fx_tc <- function(id, name, args) {
  list(reply = "", tool_calls = list(list(id = id, name = name, arguments = args)))
}
fx_filler <- function(i, n = 1100L) {
  paste0(sprintf("Filler paragraph %d says nothing of note. ", i),
         strrep("lorem ipsum dolor sit amet ", n %/% 27L))
}
# A client that records every tool result it is handed.
fx_tool_client <- function(script) {
  seen <- new.env()
  seen$tool <- character(0)
  i <- 0L
  cl <- hr_mock_client(function(messages, params) {
    last <- messages[[length(messages)]]
    if (identical(last$role, "tool")) seen$tool <- c(seen$tool, last$content)
    i <<- i + 1L
    step <- script[[min(i, length(script))]]
    if (is.list(step)) {
      return(harnessr:::gr_result(TRUE, text = "", tool_calls = step$tool_calls))
    }
    step
  })
  list(client = cl, seen = seen)
}

# ---------------------------------------------------------------------------
# 1. agentic: what is recorded as read is what the model was shown
# ---------------------------------------------------------------------------

test_that("agentic records only the chunks of a section that one result showed", {
  texts <- c(vapply(1:15, fx_filler, character(1)),
             "The secret figure is 99 units for the year.")
  ch <- fx_chunks(texts, section = "Results")
  expect_gt(sum(nchar(texts)), 16000)
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           "The section is filler."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "agentic"))
  shown <- m$seen$tool[1]
  # The result is within the loop's cap, so the loop cut nothing off it.
  expect_lte(nchar(shown), 8000L)
  expect_false(grepl("[cut: the result had", shown, fixed = TRUE))
  in_result <- which(vapply(ch$chunks$chunk_id, function(id)
    grepl(sprintf("[chunk %d]\n", id), shown, fixed = TRUE), logical(1)))
  expect_true(length(in_result) >= 1L && length(in_result) < 16L)
  # Every chunk recorded was shown whole. Before: 1..16 for all three.
  expect_identical(ans$notes$chunks_read, in_result)
  expect_identical(ans$chunks_used, in_result)
  expect_identical(ans$evidence$chunk_id, in_result)
  for (id in in_result) expect_true(grepl(texts[id], shown, fixed = TRUE))
  expect_false(grepl("secret figure", shown, fixed = TRUE))
  # The model is told which chunks it was not shown, by id.
  expect_match(shown, sprintf("not shown.*%d-16", max(in_result) + 1L))
})

test_that("agentic catches a citation of a chunk the section read left out", {
  texts <- c(vapply(1:15, fx_filler, character(1)),
             "The secret figure is 99 units for the year.")
  ch <- fx_chunks(texts, section = "Results")
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           "The secret figure is 99 units [chunk 16]."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "agentic"))
  # Before: chunk 16 counted as read, so the citation passed.
  expect_true(16L %in% ans$notes$cited_unknown)
  expect_true(ans$partial)
})

test_that("agentic reads on from the chunks a section read left out", {
  texts <- c(vapply(1:15, fx_filler, character(1)),
             "The secret figure is 99 units for the year.")
  ch <- fx_chunks(texts, section = "Results")
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           fx_tc("b", "read_chunk", '{"chunk_id": 16}'),
                           "The secret figure is 99 units [chunk 16]."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "agentic"))
  expect_identical(ans$chunks_used, 16L)
  expect_null(ans$notes$cited_unknown)
  expect_false(isTRUE(ans$partial))
})

test_that("agentic marks a chunk longer than one result as shown in part", {
  long <- paste0("The opening line names the topic. ", strrep("lorem ipsum dolor sit amet ", 400L),
                 "The secret figure is 99 units for the year.")
  expect_gt(nchar(long), 8000)
  ch <- fx_chunks(c("A short first chunk about nothing.", long), section = "Results")
  m <- fx_tool_client(list(fx_tc("a", "read_chunk", '{"chunk_id": 2}'),
                           "The chunk is filler [chunk 2]."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "agentic"))
  shown <- m$seen$tool[1]
  expect_lte(nchar(shown), 8000L)
  expect_match(shown, "cut: chunk 2 has")
  expect_false(grepl("secret figure", shown, fixed = TRUE))
  # Before: partial FALSE, chunks_read 2, and the whole chunk as evidence.
  expect_true(ans$partial)
  expect_identical(ans$notes$chunks_read, integer(0))
  expect_identical(ans$notes$chunks_cut, 2L)
  expect_identical(ans$tool_chunk_counts, c(whole = 0L, cut = 1L, snippet = 0L))
  expect_match(ans$notes$reason, "shown in part")
  expect_identical(ans$chunks_used, 2L)
  expect_null(ans$notes$cited_unknown)
  # The evidence is the part shown, not the part cut off.
  expect_false(grepl("secret figure", ans$evidence$text, fixed = TRUE))
  expect_true(grepl(ans$evidence$text, shown, fixed = TRUE))
})

test_that("the agentic result length is a setting, and the loop is given the same one", {
  texts <- sprintf("Budget line %d totalled %d dollars in the year, as the board had planned.",
                   1:6, 1000L + 1:6)
  ch <- fx_chunks(texts, section = "Budget")
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "budget"}'),
                           "Budget lines are listed."))
  ans <- quiet(gr_read(ch, "What did line 6 total?", m$client,
                       list(reader = "agentic", max_tool_result_chars = 300L)))
  shown <- m$seen$tool[1]
  expect_lte(nchar(shown), 300L)
  expect_false(grepl("[cut: the result had", shown, fixed = TRUE))
  expect_true(length(ans$notes$chunks_read) >= 1L && length(ans$notes$chunks_read) < 6L)
  for (id in ans$notes$chunks_read) expect_true(grepl(texts[id], shown, fixed = TRUE))
  # The default shows this small section whole, as it always did.
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "budget"}'),
                           "Budget lines are listed."))
  ans <- quiet(gr_read(ch, "What did line 6 total?", m$client, "agentic"))
  expect_identical(ans$notes$chunks_read, 1:6)
  expect_false(grepl("not shown", m$seen$tool[1], fixed = TRUE))
  expect_false(isTRUE(ans$partial))
  # A value that is no length is refused, not read as "no cap".
  expect_error(quiet(gr_read(ch, "Q?", m$client,
                             list(reader = "agentic", max_tool_result_chars = 0))),
               class = "gr_bad_setting")
})

test_that("agentic records only the search matches a short result showed", {
  texts <- sprintf("Budget line %d totalled %d dollars in the year, as the board had planned.",
                   1:6, 1000L + 1:6)
  ch <- fx_chunks(texts)
  m <- fx_tool_client(list(fx_tc("a", "search_document", '{"query": "budget dollars", "k": 6}'),
                           "Lines [chunk 1], [chunk 2], [chunk 3], [chunk 4], [chunk 5], [chunk 6]."))
  ans <- quiet(gr_read(ch, "Q?", m$client,
                       list(reader = "agentic", max_tool_result_chars = 200L)))
  shown <- m$seen$tool[1]
  expect_lte(nchar(shown), 200L)
  in_result <- which(vapply(1:6, function(id) grepl(sprintf("[chunk %d]", id), shown, fixed = TRUE),
                            logical(1)))
  expect_true(length(in_result) >= 1L && length(in_result) < 6L)
  # A match the result had no room for was not shown, so citing it is caught.
  # Before: all six counted as shown.
  expect_identical(sort(ans$notes$cited_unknown), setdiff(1:6, in_result))
})

# ---------------------------------------------------------------------------
# 2. preview: a skimmed passage belongs to the chunk it is found in
# ---------------------------------------------------------------------------

fx_skim_client <- function(treatments, skim_reply, answer = "The figure is 99 units.") {
  seen <- new.env()
  seen$answer <- NULL
  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      return(preview_plan_json(treatments))
    }
    if (grepl("extract evidence, not answers", sys, fixed = TRUE)) return(skim_reply)
    seen$answer <- paste(vapply(messages, function(m) as_chr1(m$content, ""), character(1)),
                         collapse = "\n")
    answer
  })
  list(client = cl, seen = seen)
}
fx_skim_doc <- function() {
  fx_chunks(c("The introduction says what the report is for and who wrote it.",
              "The first results paragraph describes the method of counting used.",
              "The second results paragraph lists the sites that took part in it.",
              "The secret figure is 99 units for the year.",
              "The appendix thanks the staff of every office for their work."),
            section = c("Intro", "Results", "Results", "Results", "Appendix"))
}

test_that("preview gives a skimmed passage to the chunk that holds it", {
  ch <- fx_skim_doc()
  m <- fx_skim_client(c("skip", "skim", "skip"), "The secret figure is 99 units for the year.")
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  # Before: "[chunk 2]", evidence row chunk 2 and chunks_used 2.
  expect_true(grepl("[chunk 4]\nThe secret figure is 99 units for the year.", m$seen$answer,
                    fixed = TRUE))
  expect_false(grepl("[chunk 2]", m$seen$answer, fixed = TRUE))
  expect_identical(ans$evidence$chunk_id, 4L)
  expect_true(ans$evidence$verified)
  expect_identical(ans$evidence$kind, "extracted")
  expect_identical(ans$chunks_used, 4L)
  expect_null(ans$notes$skim_unlocated)
  # The chunk the row names holds the passage.
  expect_true(grepl(ans$evidence$text, ch$chunks$text[ans$evidence$chunk_id], fixed = TRUE))
})

test_that("preview splits a skim reply whose passages are in different chunks", {
  ch <- fx_skim_doc()
  reply <- paste("- The secret figure is 99 units for the year.",
                 "- The first results paragraph describes the method of counting used.",
                 sep = "\n")
  m <- fx_skim_client(c("skip", "skim", "skip"), reply)
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  expect_identical(ans$evidence$chunk_id, c(4L, 2L))
  expect_true(all(ans$evidence$verified))
  expect_identical(sort(ans$chunks_used), c(2L, 4L))
  for (i in seq_len(nrow(ans$evidence))) {
    expect_match(m$seen$answer, sprintf("\\[chunk %d\\]\n[^\n]*%s", ans$evidence$chunk_id[i],
                                        c("secret figure", "method of counting")[i]))
  }
})

test_that("preview does not give a passage no chunk holds to a chunk", {
  ch <- fx_skim_doc()
  m <- fx_skim_client(c("skip", "skim", "skip"),
                      "Roughly a hundred units were reported, give or take.")
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  # Shown under the section's chunks, in the form a citation of them is read.
  expect_true(grepl("[chunks 2-4]\nRoughly a hundred units", m$seen$answer, fixed = TRUE))
  expect_identical(harnessr:::cited_chunks("[chunks 2-4]"), 2:4)
  # Before: chunks_used 2 alone, as if chunk 2 held it.
  expect_identical(sort(ans$chunks_used), 2:4)
  expect_identical(ans$notes$skim_unlocated, 1L)
  expect_false(isTRUE(ans$evidence$verified))
})

# ---------------------------------------------------------------------------
# 3. preview: a skimmed section is cut to the room of the model it is sent to
# ---------------------------------------------------------------------------

test_that("preview cuts a skimmed section to the skim model's window", {
  local_registries()
  hr_register_model("fx-big", context_window = 100000, max_output = 4000)
  hr_register_model("fx-small", context_window = 4000, max_output = 1000)
  body <- vapply(1:8, function(i) fx_filler(i, 4400L), character(1))
  ch <- fx_chunks(c("The introduction says what the report is for.", body,
                    "The appendix thanks the staff."),
                  section = c("Intro", rep("Results", 8), "Appendix"))
  expect_gt(sum(ch$chunks$tokens[2:9]), 5000)
  skims <- list()
  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      return(preview_plan_json(c("read", "skim", "read")))
    }
    if (grepl("extract evidence, not answers", sys, fixed = TRUE)) {
      skims[[length(skims) + 1L]] <<- list(model = params$model, messages = messages)
      return("NONE")
    }
    "The report is for the board."
  })
  ans <- quiet(gr_read(ch, "What is the report for?", cl,
                       list(reader = "preview", model = "fx-big", skim_model = "fx-small")))
  # Before: the request was refused before it was sent (failed_calls 1,
  # tokens_truncated 0) and no part of the section reached a model.
  expect_length(skims, 1L)
  expect_identical(skims[[1]]$model, "fx-small")
  expect_identical(ans$notes$failed_calls, 0L)
  expect_gt(ans$notes$tokens_truncated, 0L)
  expect_true(ans$partial)
  sent <- sum(vapply(skims[[1]]$messages, function(m) as.numeric(hr_count_tokens(m$content)),
                     numeric(1)))
  expect_lt(sent, 4000)
  expect_true(any(grepl("Filler paragraph 1 ", vapply(skims[[1]]$messages, function(m) m$content,
                                                      character(1)), fixed = TRUE)))
})

test_that("preview's skim cap is unchanged when the skim model has the room", {
  local_registries()
  hr_register_model("fx-big", context_window = 100000, max_output = 4000)
  body <- vapply(1:8, function(i) fx_filler(i, 4400L), character(1))
  ch <- fx_chunks(c("The introduction says what the report is for.", body,
                    "The appendix thanks the staff."),
                  section = c("Intro", rep("Results", 8), "Appendix"))
  n_skim <- 0L
  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      return(preview_plan_json(c("read", "skim", "read")))
    }
    if (grepl("extract evidence, not answers", sys, fixed = TRUE)) {
      n_skim <<- n_skim + 1L
      return("NONE")
    }
    "The report is for the board."
  })
  ans <- quiet(gr_read(ch, "What is the report for?", cl,
                       list(reader = "preview", model = "fx-big")))
  expect_identical(n_skim, 1L)
  expect_identical(ans$notes$tokens_truncated, 0L)
  expect_identical(ans$notes$failed_calls, 0L)
})

test_that("preview drops a chunk header a skim reply copied, and keeps the passage", {
  ch <- fx_skim_doc()
  reply <- paste("[chunk 3]", "The second results paragraph lists the sites that took part in it.",
                 "[chunk 4]", "The secret figure is 99 units for the year.", sep = "\n\n")
  m <- fx_skim_client(c("skip", "skim", "skip"), reply)
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  expect_identical(ans$evidence$chunk_id, c(3L, 4L))
  expect_true(all(ans$evidence$verified))
  expect_false(any(grepl("[chunk", ans$evidence$text, fixed = TRUE)))
  expect_null(ans$notes$skim_unlocated)
})

# ---------------------------------------------------------------------------
# 4. Points of the second review
# ---------------------------------------------------------------------------

test_that("an agentic result length above the integer range is refused under its own name", {
  ch <- fx_chunks("One short chunk.", section = "Only")
  for (big in list(2^31, 1e10, "99999999999")) {
    m <- fx_tool_client(list("Nothing."))
    # Before: a coercion warning, then the loop's refusal of `max_result_chars`,
    # a setting the caller never wrote.
    expect_warning(
      expect_error(quiet(gr_read(ch, "Q?", m$client,
                           list(reader = "agentic", max_tool_result_chars = big))),
                   "max_tool_result_chars", class = "gr_bad_setting"),
      NA)
  }
  # The largest integer is a length like any other.
  expect_identical(harnessr:::agentic_result_chars(
    list(max_tool_result_chars = .Machine$integer.max)), .Machine$integer.max)
})

test_that("agentic does not cut a first chunk that fits a result on its own", {
  first <- substr(paste0("The opening chunk is long but fits. ", strrep("lorem ipsum dolor ", 20L)),
                  1L, 280L)
  texts <- c(first, "The secret figure is 99 units for the year.")
  ch <- fx_chunks(texts, section = "Results")
  spec <- list(reader = "agentic", max_tool_result_chars = 300L)
  # Chunk 1 with its header fits 300 characters; with the line naming chunk 2
  # it does not.
  expect_lte(nchar(first) + nchar("[chunk 1]\n"), 300L)
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           "The section is long."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, spec))
  shown <- m$seen$tool[1]
  expect_lte(nchar(shown), 300L)
  # Before: chunk 1 was shown cut, listed in chunks_cut, and the reason said it
  # was longer than one tool result, which read_chunk would have shown whole.
  expect_false(grepl("cut: chunk", shown, fixed = TRUE))
  expect_false(grepl("opening chunk", shown, fixed = TRUE))
  expect_match(shown, "^\\[not shown.*chunk\\(s\\) 1, 2\\. Read each with read_chunk")
  expect_null(ans$notes$chunks_cut)
  expect_identical(ans$notes$chunks_read, integer(0))
  expect_identical(ans$chunks_used, integer(0))
  expect_false(grepl("longer than one tool result", ans$notes$reason %||% "", fixed = TRUE))
  # Reading each as the result says shows both whole, and nothing is partial.
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           fx_tc("b", "read_chunk", '{"chunk_id": 1}'),
                           fx_tc("c", "read_chunk", '{"chunk_id": 2}'),
                           "The secret figure is 99 units [chunk 2]."))
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, spec))
  expect_true(grepl(first, m$seen$tool[2], fixed = TRUE))
  expect_identical(ans$notes$chunks_read, 1:2)
  expect_null(ans$notes$chunks_cut)
  expect_false(isTRUE(ans$partial))
})

test_that("agentic still shows in part a first chunk that no result holds", {
  long <- paste0("The opening line names the topic. ", strrep("lorem ipsum dolor sit amet ", 30L))
  ch <- fx_chunks(c(long, "A short second chunk."), section = "Results")
  m <- fx_tool_client(list(fx_tc("a", "read_section", '{"section": "results"}'),
                           "The section is filler [chunk 1]."))
  ans <- quiet(gr_read(ch, "Q?", m$client,
                       list(reader = "agentic", max_tool_result_chars = 400L)))
  shown <- m$seen$tool[1]
  expect_lte(nchar(shown), 400L)
  expect_match(shown, "cut: chunk 1 has")
  expect_match(shown, "not shown.*chunk\\(s\\) 2\\.")
  expect_identical(ans$notes$chunks_cut, 1L)
  expect_true(ans$partial)
})

test_that("preview's evidence says which chunks hold a skimmed passage", {
  ch <- fx_skim_doc()
  # One passage that runs across chunks 3 and 4: no single chunk holds it.
  across <- paste("The second results paragraph lists the sites that took part in it.",
                  "The secret figure is 99 units for the year.")
  m <- fx_skim_client(c("read", "skim", "skip"), across)
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  skim <- ans$evidence[ans$evidence$kind == "extracted", , drop = FALSE]
  expect_identical(nrow(skim), 1L)
  expect_identical(ans$notes$skim_unlocated, 1L)
  # The row's one id is still the section's first chunk; before, nothing in
  # the row said the passage is not in that chunk.
  expect_identical(skim$chunk_id, 2L)
  expect_identical(skim$chunks, "2-4")
  expect_false(grepl(skim$text, ch$chunks$text[skim$chunk_id], fixed = TRUE))
  # It matches the header the answer prompt shows the passage under.
  expect_true(grepl(sprintf("[chunks %s]\n", skim$chunks), m$seen$answer, fixed = TRUE))
  # Rows of chunks read in full have no range to give.
  expect_true(all(is.na(ans$evidence$chunks[ans$evidence$kind == "verbatim"])))
  # A passage one chunk holds names that chunk in both columns.
  m <- fx_skim_client(c("skip", "skim", "skip"), "The secret figure is 99 units for the year.")
  ans <- quiet(gr_read(ch, "What is the secret figure?", m$client, "preview"))
  expect_identical(ans$evidence$chunk_id, 4L)
  expect_identical(ans$evidence$chunks, "4")
  expect_identical(harnessr:::preview_skim_header(c(2L, 3L, 7L)), "[chunks 2, 3, 7]")
})

test_that("agentic shows the opening of a chunk an answer cites from a search result", {
  fig <- paste0("Revenue was  45 million\nfor the year.", strrep(" Nothing more of note was said.", 20L))
  ch <- fx_chunks(c("Introduction to the firm.", fig, "Sales in Peru were 7 million."))
  ask <- function(...) {
    quiet(gr_read(ch, "What was revenue?", fx_tool_client(list(...))$client, "agentic"))
  }
  look <- fx_tc("b", "search_document", '{"query": "revenue million"}')
  ans <- ask(fx_tc("a", "read_chunk", '{"chunk_id": 1}'), look, "Revenue was 45 million [chunk 2].")
  expect_identical(ans$chunks_used, 2L)
  expect_identical(ans$evidence$chunk_id, 2L)
  # The source as it is written, up to where the search result stopped.
  expect_true(startsWith(fig, ans$evidence$text))
  expect_identical(nchar(gsub("[[:space:]]+", " ", ans$evidence$text)), 200L)
  expect_true(all(gr_verify_evidence(ans, ch)$verified))
  expect_null(ans$notes$cited_unknown)
  expect_true(ans$partial)
  expect_match(ans$notes$reason, "chunk\\(s\\) 2, .*opening")
  # With nothing read whole, the same.
  expect_identical(ask(look, "Revenue was 45 million [chunk 2].")$chunks_used, 2L)
  # A chunk a search result showed to its end was seen whole.
  ans <- ask(look, "Peru had 7 million [chunk 3].")
  expect_identical(ans$evidence$text, "Sales in Peru were 7 million.")
  expect_false(isTRUE(ans$partial))
  # An answer that cites nothing keeps every chunk read as its evidence.
  expect_identical(ask(fx_tc("a", "read_chunk", '{"chunk_id": 1}'), look, "45 million.")$chunks_used, 1L)
})

test_that("preview names the chunks of a subset by their ids, not their rows", {
  ch <- fx_chunks(vapply(1:14, function(i) sprintf("Text of paragraph %d.", i), character(1)))
  ch$chunks$section <- c(rep("A", 7), rep(NA, 7))
  sub <- ch
  sub$chunks <- ch$chunks[c(2, 4, 10, 11, 12, 14), ]
  rownames(sub$chunks) <- NULL
  asked <- NULL
  cl <- hr_mock_client(function(messages, params) {
    if (grepl("You plan how to read a document", messages[[1]]$content, fixed = TRUE)) {
      asked <<- messages[[3]]$content
      return(preview_plan_json(c("read", "skip")))
    }
    "Nothing much."
  })
  tr <- hr_trace()
  ans <- quiet(gr_read(sub, "What is said?", cl, "preview", trace = tr))
  expect_match(asked, "[1] A | chunks 2, 4 |", fixed = TRUE)
  expect_match(asked, "[2] chunks 10-12, 14 | chunks 10-12, 14 |", fixed = TRUE)
  expect_identical(ans$notes$plan$label, c("A", "chunks 10-12, 14"))
  skip <- Filter(function(s) identical(s$label, "preview.skip"), tr$steps)
  expect_identical(skip[[1]]$detail$label, "chunks 10-12, 14")
  # A run of ids is written as it always was, one chunk included.
  expect_identical(harnessr:::preview_label(fx_chunks(letters[1:5])$chunks, 2:4), "chunks 2-4")
  expect_identical(harnessr:::preview_label(fx_chunks(letters[1:5])$chunks, 3L), "chunks 3-3")
  # Many scattered ids do not fill the outline.
  many <- fx_chunks(rep("a", 60)); many$chunks$chunk_id <- seq(1L, 119L, by = 2L)
  expect_identical(harnessr:::preview_label(many$chunks, 1:60), "chunks 1-119 (60 of them)")
})

test_that("preview that skimmed every section and found nothing is a whole not-found", {
  ch <- fx_skim_doc()
  read <- function(treatments, reply, ...) {
    quiet(gr_read(ch, "What is the secret figure?",
                  fx_skim_client(treatments, reply, "NOT_IN_DOCUMENT")$client,
                  gr_read_spec("preview", ...)))
  }
  a <- read(rep("skim", 3), "NONE")
  expect_identical(a$outcome, "not_found")
  expect_identical(c(a$notes$skipped, a$notes$failed_calls), c(0L, 0L))
  expect_false(a$partial)
  expect_identical(a$notes$reason, "no section skimmed held evidence")
  # The same with a re-read that found nothing either.
  expect_false(read(rep("skim", 3), "NONE", reread_on = "not_found")$partial)
  # A section nobody looked at still makes it partial, and the reason says so.
  b <- read(c("skim", "skip", "skim"), "NONE")
  expect_true(b$partial)
  expect_match(b$notes$reason, "skipped 1 of 3 sections", fixed = TRUE)
  # So does a skim that failed.
  cl <- hr_mock_client(function(messages, params) {
    if (grepl("You plan how to read a document", messages[[1]]$content, fixed = TRUE)) {
      return(preview_plan_json(rep("skim", 3)))
    }
    if (any(grepl("appendix", vapply(messages, function(m) m$content, ""), fixed = TRUE))) {
      stop("outage")
    }
    "NONE"
  })
  f <- quiet(gr_read(ch, "What is the secret figure?", cl, "preview"))
  expect_true(f$partial)
  expect_identical(f$notes$failed_calls, 1L)
  expect_match(f$notes$reason, "1 skim(s) failed", fixed = TRUE)
})

test_that("a re-read that covered the skipped sections leaves a whole not-found", {
  ch <- fx_skim_doc()
  read <- function(treatments, reread = "NOT_IN_DOCUMENT", chunks = ch, on = "not_found", ...) {
    cl <- hr_mock_client(function(messages, params) {
      if (grepl("You plan how to read a document", messages[[1]]$content, fixed = TRUE)) {
        return(preview_plan_json(treatments))
      }
      if (grepl("extract evidence, not answers", messages[[1]]$content, fixed = TRUE)) return("NONE")
      said <- paste(vapply(messages, function(m) as.character(m$content), ""), collapse = "\n")
      if (!grepl("thanks the staff", said, fixed = TRUE)) return("NOT_IN_DOCUMENT")
      if (is.function(reread)) reread() else reread
    })
    quiet(gr_read(chunks, "What is the budget?", cl, gr_read_spec("preview", reread_on = on, ...)))
  }
  # One section read and the others sent again, and nothing read before.
  for (plan in list(c("read", "skip", "skip"), rep("skip", 3), c("skim", "skip", "skip"))) {
    a <- read(plan)
    expect_true(is_not_found(a))
    expect_false(a$partial)
    expect_identical(a$outcome, "not_found")
    expect_identical(a$notes$skipped, sum(plan == "skip"))
    expect_no_match(paste(capture.output(print(a)), collapse = "\n"), "skipped by the plan", fixed = TRUE)
    # Without the re-read the skip stands.
    b <- read(plan, on = "never")
    expect_true(b$partial)
    expect_match(gr_answer_notes(b)$reasons, "skipped by the plan", fixed = TRUE, all = FALSE)
    # So it does when the re-read failed, and one cut off is still partial.
    f <- read(plan, function() stop("outage"))
    expect_true(f$partial)
    expect_match(gr_answer_notes(f)$reasons, "skipped by the plan", fixed = TRUE, all = FALSE)
    cut <- read(plan, function() gr_result(TRUE, text = "NOT_IN_DOCUMENT", finish_reason = "length"))
    expect_true(cut$partial)
    expect_match(gr_answer_notes(cut)$reasons, "cut off", fixed = TRUE, all = FALSE)
  }
})

test_that("a re-read that had to leave chunks out is partial, and says so", {
  local_registries()
  hr_register_model("fx-small", context_window = 4000, max_output = 1000)
  long <- c("The introduction says what the report is for.",
            vapply(1:8, function(i) fx_filler(i, 4400L), character(1)), "The appendix thanks the staff.")
  ch <- fx_chunks(long, section = c("Intro", rep("Results", 8), "Appendix"))
  for (plan in list(c("read", "skip", "skip"), rep("skip", 3))) {
    cl <- hr_mock_client(function(messages, params) {
      if (grepl("You plan how to read a document", messages[[1]]$content, fixed = TRUE)) {
        return(preview_plan_json(plan))
      }
      "NOT_IN_DOCUMENT"
    })
    a <- quiet(gr_read(ch, "What is the budget?", cl,
                       gr_read_spec("preview", reread_on = "not_found", model = "fx-small",
                                    max_answer_tokens = 300)))
    expect_gt(a$notes$reread$dropped_chunks, 0L)
    expect_true(a$partial)
    expect_match(gr_answer_notes(a)$reasons, "chunk(s) did not fit", fixed = TRUE, all = FALSE)
  }
})

test_that("evidence from a chunk with a context header ends where the shown text ends", {
  txt <- paste(sprintf("Fact %d is that item %d cost %d pounds.", 1:60, 1:60, 7 * 1:60), collapse = " ")
  f <- file.path(tempfile("ctx-"), "facts.txt")
  dir.create(dirname(f))
  on.exit(unlink(dirname(f), recursive = TRUE, expand = FALSE))
  writeLines(txt, f)
  ch <- suppressMessages(gr_segment(f, list(method = "contextual", max_tokens = 400)))
  expect_false(anyNA(ch$chunks$source_text))
  script <- function(query) {
    hr_script_client(list(
      list(reply = "", tool_calls = list(list(id = "c1", name = "search_document",
                                              arguments = sprintf('{"query": "%s"}', query)))),
      "Item 30 cost 210 pounds [chunk 1]."))
  }
  # The text of every message the model was sent.
  sent <- function(a) {
    paste(unlist(lapply(a$trace$steps, function(s) lapply(s$prompt, `[[`, "content"))), collapse = "\n")
  }
  read <- function(client, ...) {
    suppressWarnings(suppressMessages(gr_read(ch, "What did item 1 cost?", client,
                                              gr_read_spec("agentic", ...))))
  }
  a <- read(script("fact"))
  ev <- a$evidence$text
  expect_length(ev, 1L)
  expect_true(startsWith(ev, "Fact 1 is"))
  expect_true(grepl(ev, sent(a), fixed = TRUE))
})

test_that("evidence from a rewritten chunk seen in part is checked against the document", {
  txt <- paste(sprintf("Fact %d is that item %d cost %d pounds.", 1:60, 1:60, 7 * 1:60), collapse = " ")
  ch <- suppressMessages(gr_segment(gr_ingest(txt, gr_ingest_spec(min_chars = 1)),
                                    list(method = "fixed", max_tokens = 400)))
  facts <- ch$chunks$text
  ch$chunks$source_text <- facts
  expect_gt(length(facts), 1L)
  read <- function(first, reply) {
    ch$chunks$text[1] <- first
    client <- hr_script_client(list(
      list(reply = "", tool_calls = list(list(id = "c1", name = "search_document",
                                              arguments = '{"query": "item cost"}'))), reply))
    a <- suppressWarnings(suppressMessages(gr_read(ch, "What did item 1 cost?", client,
                                                   gr_read_spec("agentic"))))
    list(a = a, sent = paste(unlist(lapply(a$trace$steps, function(s) lapply(s$prompt, `[[`, "content"))),
                             collapse = "\n"), check = gr_verify_evidence(a, ch))
  }
  # A sentence the segmenting model made up is not shown as the document's.
  made_up <- "The director was convicted of fraud in 1999."
  r <- read(paste0(made_up, "\n", facts[1]), "Item 1 cost 7 pounds [chunk 1].")
  r2 <- read(paste(made_up, gsub("Fact", "Statement", facts[1], fixed = TRUE)),
             "Item 1 cost 7 pounds [chunk 1] [chunk 2].")
  ev <- r2$a$evidence
  expect_identical(ev$chunk_id, 1:2)
  expect_identical(ev$kind, c("extracted", "verbatim"))
  expect_identical(ev$source_text, c(facts[1], NA))
  expect_identical(ev$verified, c(FALSE, NA))
  expect_identical(r2$check$verified, c(FALSE, TRUE))
  expect_identical(r2$a$notes$unverified_evidence, 1L)
  expect_true(startsWith(ev$text[1], made_up))
  expect_true(grepl(ev$text[1], r2$sent, fixed = TRUE))
  # Text the segmenter put before the document's is left out of the evidence, as a header is.
  expect_identical(r$a$evidence$kind, "verbatim")
  expect_false(grepl("fraud", r$a$evidence$text, fixed = TRUE))
  # The document's sentences on lines of their own are found there, a number cut in two left out.
  r <- read(gsub(". Fact", ".\nFact", facts[1], fixed = TRUE), "Item 1 cost 7 pounds [chunk 1].")
  expect_identical(r$a$evidence$kind, "extracted")
  expect_true(r$a$evidence$verified)
  expect_true(r$check$verified)
  # A part of the document's text, as written, is the document's.
  r <- read(substr(facts[1], 1, 600), "Item 1 cost 7 pounds [chunk 1].")
  expect_identical(r$a$evidence$kind, "verbatim")
  expect_true(startsWith(facts[1], r$a$evidence$text))
})

test_that("a document without headings has chunk ranges for labels, not a placeholder", {
  txt <- paste(sprintf("The paragraph numbered %d says that item %d cost %d pounds in all.", 1:40, 1:40, 1:40),
               collapse = "\n\n")
  ch <- suppressMessages(gr_segment(gr_ingest(txt), list(method = "structural", max_tokens = 40)))
  expect_identical(unique(ch$chunks$section), harnessr:::.gr_no_section)
  d <- ch$chunks
  units <- harnessr:::preview_units(d)
  labels <- vapply(units, function(r) harnessr:::preview_label(d, r), "")
  expect_true(all(startsWith(labels, "chunks ")))
  expect_identical(anyDuplicated(labels), 0L)
  expect_false(grepl("[no section]", harnessr:::preview_outline(d, units, 2000), fixed = TRUE))
  d$section[1:3] <- "Methods"
  expect_identical(harnessr:::preview_label(d, 1:3), "Methods")
  # The agentic reader does not offer the placeholder as the document's one section.
  said <- harnessr:::agentic_messages(ch$chunks, "q")[[2]]$content
  expect_match(said, "It has no named sections.", fixed = TRUE)
})
