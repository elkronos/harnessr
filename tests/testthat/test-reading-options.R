# test-reading-options.R: the opt-in reading options of package 6a. Each is
# off by default, so a default spec sends what it sent before; the golden
# records check that. These tests check what each option does when it is on.

ro_chunks <- function(txt, section = NA_character_) {
  new_chunks(txt, "precomputed", gr_segment_spec(max_tokens = max(hr_count_tokens(txt), 32L)),
             section = section)
}

ro_steps <- function(tr, label) {
  Filter(function(s) identical(s$label, label) && identical(s$kind, "local"), tr$steps)
}

# ---------------------------------------------------------------------------
# P1D-06: preview safeguards
# ---------------------------------------------------------------------------

ro_preview_doc <- function() {
  txt <- c("The board met in spring and approved the plan.",
           "Office moves were finished in the autumn.",
           "Enrolment reached 482 participants across nine sites.",
           "The auditors signed the accounts in March.")
  ro_chunks(txt, section = sprintf("Part %d", 1:4))
}

ro_planner <- function(treatments, answer = function(body) "PLANNED ANSWER") {
  hr_mock_client(function(m, p) {
    sys <- m[[1]]$content
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      return(preview_plan_json(treatments))
    }
    if (grepl("extract evidence, not answers", sys, fixed = TRUE)) return("NONE")
    answer(paste(vapply(m, function(x) x$content, ""), collapse = "\n"))
  })
}

test_that("unskip_k is off by default and leaves the spec as it was", {
  expect_null(gr_read_spec("preview")$unskip_k)
  expect_null(gr_read_spec("preview")$reread_on)
  expect_identical(gr_read_spec("preview", unskip_k = 1)$unskip_k, 1L)
  expect_identical(gr_read_spec("preview", reread_on = "not")$reread_on, "not_found")
  expect_error(gr_read_spec("preview", reread_on = "always"), class = "gr_bad_setting")
})

test_that("each skip is logged with its score, and the plan is followed by default", {
  ch <- ro_preview_doc()
  q <- "How many participants across nine sites?"
  cl <- ro_planner(c("read", "read", "skip", "read"))
  tr <- hr_trace()
  a <- quiet(gr_read(ch, q, cl, "preview", trace = tr))
  skips <- ro_steps(tr, "preview.skip")
  expect_length(skips, 1L)
  expect_identical(skips[[1]]$detail$section, 3L)
  expect_gt(skips[[1]]$detail$score, 0)
  expect_false(skips[[1]]$detail$unskipped)
  expect_identical(a$notes$skipped, 1L)
  expect_null(a$notes$unskipped)
  expect_false(grepl("482", cl$calls()[[length(cl$calls())]]$messages[[3]]$content))
})

test_that("unskip_k = 1 reads the only section holding the question's words", {
  ch <- ro_preview_doc()
  q <- "How many participants across nine sites?"
  cl <- ro_planner(c("read", "read", "skip", "skip"))
  tr <- hr_trace()
  a <- quiet(gr_read(ch, q, cl, gr_read_spec("preview", unskip_k = 1), trace = tr))
  expect_identical(a$notes$unskipped, 3L)
  expect_identical(a$notes$skipped, 1L)
  skips <- ro_steps(tr, "preview.skip")
  expect_identical(vapply(skips, function(s) s$detail$unskipped, logical(1)), c(TRUE, FALSE))
  last <- cl$calls()[[length(cl$calls())]]
  expect_true(any(grepl("482", vapply(last$messages, function(x) x$content, ""))))
  # A section that shares no word with the question is not unskipped.
  cl2 <- ro_planner(c("read", "skip", "read", "read"))
  a2 <- quiet(gr_read(ch, q, cl2, gr_read_spec("preview", unskip_k = 1)))
  expect_identical(a2$notes$unskipped, integer(0))
  expect_identical(a2$notes$skipped, 1L)
})

test_that("reread_on = 'not_found' reads what the plan left out after a not-found", {
  ch <- ro_preview_doc()
  q <- "How many participants across nine sites?"
  answer <- function(body) if (grepl("482", body)) "482 participants." else "NOT_IN_DOCUMENT"
  # Default: the not-found stands and no second answer request is sent.
  cl <- ro_planner(c("read", "read", "skip", "read"), answer)
  a <- quiet(gr_read(ch, q, cl, "preview"))
  expect_true(is_not_found(a$answer))
  expect_false("preview.reread" %in% vapply(cl$calls(), function(x) x$label, ""))
  # Opted in: one more request over the skipped section finds it.
  cl <- ro_planner(c("read", "read", "skip", "read"), answer)
  tr <- hr_trace()
  a <- quiet(gr_read(ch, q, cl, gr_read_spec("preview", reread_on = "not_found"), trace = tr))
  expect_identical(a$answer, "482 participants.")
  expect_identical(vapply(cl$calls(), function(x) x$label, "")[length(cl$calls())],
                   "preview.reread")
  expect_true(a$notes$reread$found)
  expect_identical(a$chunks_used, 3L)
  expect_length(ro_steps(tr, "preview.reread"), 1L)
  # A plan that skipped everything is re-read too.
  cl <- ro_planner(rep("skip", 4), answer)
  a <- quiet(gr_read(ch, q, cl, gr_read_spec("preview", reread_on = "not_found")))
  expect_identical(a$answer, "482 participants.")
  # A re-read that finds nothing leaves the not-found and says so.
  cl <- ro_planner(c("read", "read", "skip", "read"), function(body) "NOT_IN_DOCUMENT")
  a <- quiet(gr_read(ch, q, cl, gr_read_spec("preview", reread_on = "not_found")))
  expect_true(is_not_found(a$answer))
  expect_false(a$notes$reread$found)
})

test_that("reread_on raises the preview's worst case by one request", {
  ch <- ro_preview_doc()
  st <- harnessr:::read_input_stats(ch, gr_read_spec("preview"), hr_mock_client(), "q")
  base <- harnessr:::cost_preview(st, gr_read_spec("preview"))
  more <- harnessr:::cost_preview(st, gr_read_spec("preview", reread_on = "not_found"))
  expect_identical(as.integer(more$calls_max), as.integer(base$calls_max) + 1L)
})

# ---------------------------------------------------------------------------
# P1D-07: rerank when every candidate scores low
# ---------------------------------------------------------------------------

ro_rerank_client <- function(score = 1, answer = "NOT_IN_DOCUMENT") {
  hr_mock_client(function(m, p) {
    if (identical(p$schema_name, "relevance")) {
      return(sprintf('{"score": %d, "reason": "weak"}', as.integer(score)))
    }
    answer
  })
}

ro_rerank_doc <- function() {
  ro_chunks(sprintf("Budget line %d mentions revenue planning for year %d.", 1:8, 2010 + 1:8))
}

test_that("rerank records retrieval_low_score when every candidate scores low", {
  ch <- ro_rerank_doc()
  cl <- ro_rerank_client(score = 1)
  tr <- hr_trace()
  a <- quiet(gr_read(ch, "What was revenue?", cl, "rerank", trace = tr))
  expect_true(is_not_found(a$answer))
  expect_true(a$notes$retrieval_low_score)
  expect_false(a$partial)
  expect_false("rerank.answer" %in% vapply(cl$calls(), function(x) x$label, ""))
  low <- ro_steps(tr, "rerank.low_score")
  expect_length(low, 1L)
  expect_identical(low[[1]]$detail$action, "not_found")
  # A candidate at the cut is not low.
  a2 <- quiet(gr_read(ch, "What was revenue?", ro_rerank_client(score = 4, answer = "x"),
                      "rerank"))
  expect_null(a2$notes$retrieval_low_score)
})

test_that("low_score = 'read_top_k' sends the top 5 and marks a not-found", {
  ch <- ro_rerank_doc()
  spec <- gr_read_spec("rerank", low_score = "read_top_k", top_k = 2)
  expect_identical(spec$low_score, "read_top_k")
  expect_null(gr_read_spec("rerank")$low_score)
  cl <- ro_rerank_client(score = 1)
  a <- quiet(gr_read(ch, "What was revenue?", cl, spec))
  calls <- cl$calls()
  last <- calls[[length(calls)]]
  expect_identical(last$label, "rerank.answer")
  expect_length(regmatches(last$messages[[2]]$content,
                           gregexpr("\\[chunk [0-9]+\\]", last$messages[[2]]$content))[[1]], 5L)
  expect_true(is_not_found(a$answer))
  expect_true(a$notes$retrieval_low_score)
  expect_true(a$notes$read_below_min_score)
  # An answer found below the cut is kept, and says what it read.
  a2 <- quiet(gr_read(ch, "What was revenue?", ro_rerank_client(1, "Revenue was 4."), spec))
  expect_identical(a2$answer, "Revenue was 4.")
  expect_null(a2$notes$retrieval_low_score)
  expect_true(a2$notes$read_below_min_score)
})

# ---------------------------------------------------------------------------
# P1D-10: one fusion function for retrieve and iterative
# ---------------------------------------------------------------------------

ro_rank_doc <- function() {
  ro_chunks(c("Revenue rose to 45.2 million dollars in fiscal 2024.",
              "The margin on revenue was 41 percent, with revenue growth steady.",
              "Staff numbers grew to 310 across two plants.",
              "Currency exposure is the principal risk named.",
              "Revenue guidance for next year is 49 to 52 million.",
              "The auditors signed the accounts without qualification."))
}

ro_order <- function(reader, spec_args, embedder = NULL) {
  local_registries()
  if (!is.null(embedder)) hr_options(embedder = embedder)
  ch <- ro_rank_doc()
  cl <- hr_mock_client(function(m, p) {
    if (identical(p$schema_name, "iterative_step")) {
      return('{"can_answer": true, "answer": "45.2 million", "next_query": ""}')
    }
    "45.2 million"
  })
  spec <- do.call(gr_read_spec, c(list(reader, top_k = 6L), spec_args))
  a <- quiet(gr_read(ch, "What was revenue in 2024?", cl, spec))
  as.integer(a$chunks_used)
}

test_that("fusion is off by default and rrf_k is cited", {
  expect_null(gr_read_spec("retrieve")$fusion)
  expect_null(gr_read_spec("retrieve")$rrf_k)
  expect_identical(gr_read_spec("retrieve", fusion = "rrf")$fusion, "rrf")
  expect_identical(gr_read_spec("retrieve", fusion = "rrf", rrf_k = 10)$rrf_k, 10)
  s <- gr_settings("read")
  expect_identical(s$rrf_k$evidence$status, "cited")
  expect_match(s$rrf_k$evidence$source, "reciprocal rank fusion")
  expect_identical(s$rrf_k$default, 60)
})

test_that("the default fusion keeps the 0.6.0 blend and rrf is rank based", {
  ns <- asNamespace("harnessr")
  texts <- ro_rank_doc()$chunks$text
  dense <- c(0.9, 0.5, 0.1, 0.2, 0.7, 0.3)
  q <- "What was revenue?"
  expect_identical(ns$fuse_scores(dense, texts, q, list()), dense)
  bm <- ns$bm25_scores(texts, q)
  expect_equal(ns$fuse_scores(dense, texts, q, list(), lexical = TRUE),
               0.5 * dense + 0.5 * ns$scale01(bm))
  r <- ns$fuse_scores(dense, texts, q, list(fusion = "rrf"))
  # A chunk BM25 did not match (score 0) gets nothing from the BM25 list.
  hit <- bm > 0
  want <- 1 / (60 + rank(-dense, ties.method = "min"))
  want[hit] <- want[hit] + 1 / (60 + rank(-bm[hit], ties.method = "min"))
  expect_equal(r, want)
  expect_equal(ns$rrf_scores(list(c(3, 2, 1)), k = 1), c(1 / 2, 1 / 3, 1 / 4))
  # A non-finite score ranks last.
  expect_equal(ns$rrf_scores(list(c(NA, 2, 1)), k = 1), c(1 / 4, 1 / 2, 1 / 3))
})

test_that("retrieve and iterative give the same order on the same inputs", {
  # Embeddings that are not lexical: the default ranks alike.
  expect_identical(ro_order("retrieve", list()), ro_order("iterative", list()))
  # Under rrf, on lexical embeddings as well.
  expect_identical(ro_order("retrieve", list(fusion = "rrf")),
                   ro_order("iterative", list(fusion = "rrf")))
  expect_identical(ro_order("retrieve", list(fusion = "rrf"), "lexical"),
                   ro_order("iterative", list(fusion = "rrf"), "lexical"))
  expect_length(ro_order("retrieve", list(fusion = "rrf"), "lexical"), 6L)
})

ro_mmr_client <- function() {
  vec <- function(t) {
    v <- if (grepl("evenue", t)) c(1, 0.3 * (nchar(t) %% 3), 0, 0, 0)
         else c(0, 0, as.numeric(nchar(t) %% 3 == 0:2))
    v / sqrt(sum(v^2))
  }
  hr_mock_client(function(m, p) "45 million", embed_handler = function(texts, params) {
    t(vapply(texts, vec, numeric(5), USE.NAMES = FALSE))
  })
}

test_that("rrf with mmr below 1 weighs relevance on the scale of similarity", {
  # Three chunks on revenue with like embeddings, three off the topic.
  ch <- ro_chunks(c("Revenue rose to 45 million in 2024.", "Revenue in 2024 was 45 million dollars.",
                    "In 2024 revenue reached 45 million.", "Staff grew to 310.",
                    "Currency risk is named.", "The auditors signed."))
  used <- function(...) {
    a <- quiet(gr_read(ch, "What was revenue in 2024?", ro_mmr_client(),
                       gr_read_spec("retrieve", top_k = 3L, ...)))
    sort(a$chunks_used)
  }
  expect_identical(used(mmr = 0.7), 1:3)
  expect_identical(used(mmr = 0.7, fusion = "rrf"), 1:3)
  expect_identical(used(mmr = 1, fusion = "rrf"), 1:3)
  ns <- asNamespace("harnessr")
  # Rescaled only under rrf with mmr below 1, and an ineligible chunk stays so.
  rel <- c(0.03, 0.02, -Inf, 0.016)
  expect_identical(ns$mmr_relevance(rel, list(mmr = 0.7)), rel)
  expect_identical(ns$mmr_relevance(rel, list(fusion = "rrf", mmr = 1)), rel)
  expect_equal(ns$mmr_relevance(rel, list(fusion = "rrf", mmr = 0.7)),
               c(1, (0.02 - 0.016) / (0.03 - 0.016), -Inf, 0))
})

test_that("a min_score no chunk passes is recorded", {
  ch <- ro_rank_doc()
  cl <- hr_mock_client(function(m, p) "Revenue was 45 million.")
  a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("retrieve", top_k = 3L,
                                                                fusion = "rrf", min_score = 0.1)))
  expect_length(a$chunks_used, 1L)
  expect_true(a$notes$below_min_score)
  a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("retrieve", top_k = 3L)))
  expect_false("below_min_score" %in% names(a$notes))
  a <- quiet(gr_read(ch, "What was revenue?", cl, gr_read_spec("retrieve", top_k = 3L,
                                                                min_score = -1)))
  expect_false("below_min_score" %in% names(a$notes))
})

# ---------------------------------------------------------------------------
# P3-09 and DEC-05: the outcome, and answer_format
# ---------------------------------------------------------------------------

ro_doc <- function() {
  ro_chunks(c("The trial enrolled 40 participants.",
              "None of the 40 participants dropped out before the end."))
}

test_that("every answer from gr_read() carries an outcome", {
  ch <- ro_doc()
  a <- quiet(gr_read(ch, "Did anyone drop out?",
                     hr_mock_client(function(m, p) "None of the 40 participants dropped out."),
                     "stuff"))
  expect_identical(a$outcome, "answered")
  expect_false(is_not_found(a))
  a <- quiet(gr_read(ch, "What was revenue?", hr_mock_client(function(m, p) "NOT_IN_DOCUMENT"),
                     "stuff"))
  expect_identical(a$outcome, "not_found")
  expect_true(is_not_found(a))
  # A failed request is not a not-found.
  a <- quiet(gr_read(ch, "What was revenue?", hr_mock_client(function(m, p) stop("down")),
                     "stuff"))
  expect_identical(a$outcome, "failed")
  expect_true(is_not_found(a$answer))
  expect_false(is_not_found(a))
  # A limit that stopped the run is a refusal.
  stopped <- new_answer("NOT_IN_DOCUMENT", "stuff", "q", integer(0), hr_trace(), partial = TRUE,
                        notes = list(call_cap_reached = 1))
  expect_identical(harnessr:::answer_outcome(stopped), "refused")
  # A partial answer.
  ans <- new_answer("x", "stuff", "q", 1L, hr_trace(), partial = TRUE)
  expect_identical(harnessr:::answer_outcome(ans), "partial")
  # Without an outcome, the sentinel decides.
  expect_true(is_not_found(new_answer("NOT_IN_DOCUMENT", "stuff", "q", integer(0), hr_trace())))
  expect_true(is_not_found(list(answer = "NOT_IN_DOCUMENT")))
  expect_false(is_not_found(list(answer = "NOT_IN_DOCUMENT", outcome = "failed")))
  expect_match(harnessr::as_json(a), "\"outcome\"")
})

test_that("a run whose every request failed is failed for every reader", {
  ch <- ro_chunks(c("The trial enrolled 40 participants.",
                    "None of the 40 participants dropped out before the end."))
  for (rd in c("stuff", "retrieve", "map_reduce", "refine", "rerank", "skim", "hierarchical",
               "iterative", "preview", "ensemble")) {
    a <- quiet(gr_read(ch, "Did anyone drop out?", hr_mock_client(function(m, p) stop("down")),
                       gr_read_spec(rd)))
    expect_identical(a$outcome, "failed", info = rd)
    expect_false(is_not_found(a), info = rd)
  }
  # Some reply came back and said not found: that is a not-found.
  n <- 0L
  cl <- hr_mock_client(function(m, p) {
    n <<- n + 1L
    if (n == 1L) stop("down")
    "NOT_IN_DOCUMENT"
  })
  a <- quiet(gr_read(ch, "What was revenue?", cl, "map_reduce"))
  expect_identical(a$outcome, "not_found")
  # The steps decide only for a run with model requests, and embeddings
  # requests are not counted.
  st <- list(list(kind = "embedding", ok = FALSE, tokens = list()))
  expect_false(harnessr:::every_request_failed(st))
  expect_false(harnessr:::every_request_failed(list()))
  expect_true(harnessr:::every_request_failed(c(st, list(list(ok = FALSE, tokens = list())))))
})

test_that("answer_format = 'parsed' is the default and sends no schema", {
  expect_null(gr_read_spec("stuff")$answer_format)
  expect_identical(gr_read_spec("stuff", answer_format = "schema")$answer_format, "schema")
  expect_error(gr_read_spec("stuff", answer_format = "json"), class = "gr_bad_setting")
  cl <- hr_mock_client(function(m, p) "NOT_IN_DOCUMENT")
  quiet(gr_read(ro_doc(), "q?", cl, "stuff"))
  expect_false(identical(cl$calls()[[1]]$params$schema_name, "answer"))
})

test_that("both formats classify the two example sentences", {
  ch <- ro_doc()
  q <- "Did anyone drop out?"
  # Parsed: the reply as free text, the sentinel read from it.
  parsed <- function(reply) quiet(gr_read(ch, q, hr_mock_client(function(m, p) reply), "stuff"))
  expect_identical(parsed("None of the 40 participants dropped out.")$outcome, "answered")
  expect_identical(parsed("NOT_IN_DOCUMENT. The excerpt does not mention revenue.")$outcome,
                   "not_found")
  # Without the sentinel, a free-text "does not mention" is read as an answer:
  # the limit of the parsed path that the schema exists to test.
  expect_identical(parsed("The excerpt does not mention revenue.")$outcome, "answered")
  # Schema: the outcome is a field of the reply.
  spec <- gr_read_spec("stuff", answer_format = "schema")
  schema <- function(answer, outcome) {
    cl <- hr_mock_client(function(m, p) {
      expect_identical(p$schema_name, "answer")
      jsonlite::toJSON(list(answer = answer, outcome = outcome), auto_unbox = TRUE)
    })
    quiet(gr_read(ch, q, cl, spec))
  }
  a <- schema("None of the 40 participants dropped out.", "answered")
  expect_identical(a$outcome, "answered")
  expect_identical(a$answer, "None of the 40 participants dropped out.")
  expect_true(a$notes$structured$parsed)
  b <- schema("The excerpt does not mention revenue.", "not_found")
  expect_identical(b$outcome, "not_found")
  expect_true(is_not_found(b))
  expect_identical(b$answer, "NOT_IN_DOCUMENT")
  expect_identical(b$notes$structured$reply, "The excerpt does not mention revenue.")
  # A reply that does not parse is read as free text.
  c <- quiet(gr_read(ch, q, hr_mock_client(function(m, p) "NOT_IN_DOCUMENT"), spec))
  expect_identical(c$outcome, "not_found")
  expect_false(c$notes$structured$parsed)
})

test_that("answer_format = 'schema' reaches each covered reader's answer request", {
  ch <- ro_chunks(sprintf("Revenue line %d was %d dollars.", 1:4, 100 + 1:4))
  for (r in c("stuff", "retrieve", "map_reduce", "skim", "hierarchical")) {
    cl <- hr_mock_client(function(m, p) {
      if (identical(p$schema_name, "answer")) {
        return('{"answer": "Revenue was 101 dollars.", "outcome": "answered"}')
      }
      if (grepl("extract evidence", m[[1]]$content, fixed = TRUE)) {
        return("Revenue line 1 was 101 dollars.")
      }
      "Revenue was 101 dollars."
    })
    a <- quiet(gr_read(ch, "What was revenue line 1?", cl,
                       gr_read_spec(r, answer_format = "schema")))
    names <- vapply(cl$calls(), function(x) as.character(x$params$schema_name %||% ""), "")
    expect_true("answer" %in% names, info = r)
    expect_true(a$outcome %in% c("answered", "partial"), info = r)
    expect_false(is_not_found(a), info = r)
  }
})

# ---------------------------------------------------------------------------
# P1D-14: a structured premise verdict with its quote checked
# ---------------------------------------------------------------------------

ro_premise_doc <- function() {
  ro_chunks(c("Revenue rose 12% in 2023, to 45.2 million dollars.",
              "The company opened a second plant in Leipzig.",
              "Staff numbers grew to 310."))
}

ro_verdict <- function(status, quote, answer = "Revenue rose 12% in 2023.") {
  function(m, p) {
    if (identical(p$schema_name, "answer")) {
      return(jsonlite::toJSON(list(answer = answer, premise_status = status, quote = quote),
                              auto_unbox = TRUE))
    }
    "Merged: revenue rose."
  }
}

test_that("premise_verdict is opt-in and needs premise = TRUE", {
  expect_null(gr_read_spec("stuff", premise = TRUE)$premise_verdict)
  expect_identical(gr_read_spec("stuff", premise = TRUE,
                                premise_verdict = "structured")$premise_verdict, "structured")
  expect_error(gr_read_spec("stuff", premise_verdict = "structured"), class = "gr_bad_setting")
  # Under premise = TRUE alone, the sentence rule is sent, with no schema.
  cl <- hr_mock_client(function(m, p) "FALSE_PREMISE: Revenue rose.")
  a <- quiet(gr_read(ro_premise_doc(), "Why did revenue fall?", cl,
                     gr_read_spec("stuff", premise = TRUE)))
  expect_false(identical(cl$calls()[[1]]$params$schema_name, "answer"))
  expect_null(a$premise_verdict)
  expect_identical(a$premise, "Revenue rose.")
})

test_that("a structured verdict carries its quote, checked against the excerpts", {
  ch <- ro_premise_doc()
  q <- "Why did revenue fall in 2023?"
  spec <- gr_read_spec("stuff", premise = TRUE, premise_verdict = "structured")
  cl <- hr_mock_client(ro_verdict("contradicted", "Revenue rose 12% in 2023"))
  a <- quiet(gr_read(ch, q, cl, spec))
  expect_identical(cl$calls()[[1]]$params$schema_name, "answer")
  sys <- cl$calls()[[1]]$messages[[1]]$content
  expect_match(sys, "premise_status", fixed = TRUE)
  expect_false(grepl("FALSE_PREMISE:", sys, fixed = TRUE))
  expect_identical(a$premise, "Revenue rose 12% in 2023.")
  expect_identical(a$premise_verdict$premise_status, "contradicted")
  expect_true(a$premise_verdict$quote_verified)
  expect_false(is_not_found(a))
  # A quote that is not in the excerpts is recorded as not verified.
  a <- quiet(gr_read(ch, q, hr_mock_client(ro_verdict("contradicted", "Revenue doubled")), spec))
  expect_false(a$premise_verdict$quote_verified)
  # A premise that holds is an ordinary answer.
  a <- quiet(gr_read(ch, "How much did revenue rise?",
                     hr_mock_client(ro_verdict("holds", "", "It rose 12%.")), spec))
  expect_identical(a$answer, "It rose 12%.")
  expect_true(is.na(a$premise))
  expect_identical(a$premise_verdict$premise_status, "holds")
  expect_true(is.na(a$premise_verdict$quote))
})

test_that("a verdict's quote is checked against what that request was shown", {
  q <- "Why did revenue fall in 2023?"
  spec <- gr_read_spec("preview", premise = TRUE, premise_verdict = "structured")
  doc <- ro_preview_doc()
  doc$chunks$text[1] <- "Revenue rose 12% in 2023, to 45.2 million dollars."
  shown <- NA
  verdict <- ro_verdict("contradicted", "Revenue rose 12% in 2023")
  planner <- function(treatments) {
    hr_mock_client(function(m, p) {
      if (grepl("You plan how to read a document", m[[1]]$content, fixed = TRUE)) {
        return(preview_plan_json(treatments))
      }
      if (identical(p$schema_name, "answer")) {
        shown <<- grepl("Revenue rose 12%", m[[2]]$content, fixed = TRUE)
      }
      verdict(m, p)
    })
  }
  # The plan skips section 1, so the answer request never saw the quote.
  a <- quiet(gr_read(doc, q, planner(c("skip", "read", "read", "read")), spec))
  expect_false(shown)
  expect_identical(a$premise_verdict$premise_status, "contradicted")
  expect_false(a$premise_verdict$quote_verified)
  # Read in full, it did.
  a <- quiet(gr_read(doc, q, planner(c("read", "read", "read", "read")), spec))
  expect_true(shown)
  expect_true(a$premise_verdict$quote_verified)
  # Text a model wrote counts only where the document says it too.
  ns <- asNamespace("harnessr")
  cl <- hr_mock_client(ro_verdict("contradicted", "Revenue doubled in 2023"))
  res <- ns$answer_request(cl, list(list(role = "user", content = "x")), spec, hr_trace(), "t", 50L,
                           sources = "Summary: Revenue doubled in 2023.",
                           document = doc$chunks$text)
  expect_false(res$structured$quote_verified)
  cl <- hr_mock_client(ro_verdict("contradicted", "Revenue rose 12% in 2023"))
  res <- ns$answer_request(cl, list(list(role = "user", content = "x")), spec, hr_trace(), "t", 50L,
                           sources = "Summary: Revenue rose 12% in 2023, it says.",
                           document = doc$chunks$text)
  expect_true(res$structured$quote_verified)
  # skim and hierarchical: shown passages or summaries, and the document.
  for (rd in c("skim", "hierarchical")) {
    cl <- hr_mock_client(function(m, p) {
      if (identical(p$schema_name, "answer")) return(verdict(m, p))
      "Staff numbers grew to 310."
    })
    a <- quiet(gr_read(ro_premise_doc(), q, cl,
                       gr_read_spec(rd, premise = TRUE, premise_verdict = "structured")))
    expect_false(a$premise_verdict$quote_verified, info = rd)
  }
})

test_that("map_reduce drops a premise flag whose quote is absent", {
  ch <- ro_premise_doc()
  q <- "Why did revenue fall in 2023?"
  spec <- gr_read_spec("map_reduce", premise = TRUE, premise_verdict = "structured",
                       parallel = FALSE)
  # Chunk 1 flags with its own words; chunk 2 flags with a quote it does not
  # hold; chunk 3 is silent.
  cl <- hr_mock_client(function(m, p) {
    if (identical(p$schema_name, "answer")) {
      body <- m[[2]]$content
      if (grepl("Revenue rose", body, fixed = TRUE)) {
        return('{"answer": "Revenue rose 12%.", "premise_status": "contradicted", "quote": "Revenue rose 12% in 2023"}')
      }
      if (grepl("Leipzig", body, fixed = TRUE)) {
        return('{"answer": "Revenue did not fall.", "premise_status": "contradicted", "quote": "Revenue never fell"}')
      }
      return('{"answer": "NOT_IN_DOCUMENT", "premise_status": "holds", "quote": ""}')
    }
    "FALSE_PREMISE: Revenue rose 12% in 2023."
  })
  a <- quiet(gr_read(ch, q, cl, spec))
  expect_identical(as.integer(a$notes$premise_chunks), 1L)
  expect_identical(as.integer(a$notes$premise_dropped), 2L)
  expect_identical(a$notes$degradation, "premise_flagged")
  expect_identical(as.integer(a$chunks_used), 1L)
  # The merge saw only the verified finding.
  merge <- Filter(function(x) identical(x$label, "reduce"), cl$calls())
  if (length(merge)) {
    body <- paste(vapply(merge[[1]]$messages, function(x) x$content, ""), collapse = "\n")
    expect_false(grepl("did not fall", body, fixed = TRUE))
  }
  # Without the structured verdict, nothing is dropped.
  cl2 <- hr_mock_client(function(m, p) {
    if (grepl("Leipzig|Revenue rose", m[[2]]$content)) "FALSE_PREMISE: Revenue rose." else
      "NOT_IN_DOCUMENT"
  })
  a2 <- quiet(gr_read(ch, q, cl2, gr_read_spec("map_reduce", premise = TRUE, parallel = FALSE)))
  expect_null(a2$notes$premise_dropped)
  expect_null(a2$notes$degradation)
  expect_identical(sort(as.integer(a2$notes$premise_chunks)), 1:2)
})

# ---------------------------------------------------------------------------
# P1D-04: gr_methods_text()
# ---------------------------------------------------------------------------

test_that("gr_methods_text() describes an answer from its record only", {
  ch <- ro_chunks(sprintf("Revenue line %d was %d dollars.", 1:4, 100 + 1:4))
  cl <- hr_mock_client(function(m, p) "Revenue was 101 dollars.")
  a <- quiet(gr_read(ch, "What was revenue line 1?", cl, gr_read_spec("retrieve", top_k = 2)))
  txt <- gr_methods_text(a)
  expect_s3_class(txt, "gr_methods_text")
  expect_length(txt, 1L)
  expect_match(txt, sprintf("harnessr %s", utils::packageVersion("harnessr")), fixed = TRUE)
  expect_match(txt, "the 'retrieve' reader with these settings changed from their defaults: top_k = 2",
               fixed = TRUE)
  expect_match(txt, "1 model request(s), which asked for 'mock-model'", fixed = TRUE)
  expect_match(txt, "The provider did not report which model answered them.", fixed = TRUE)
  # Only what the trace holds: embeddings requests appear when it has them.
  n_emb <- sum(vapply(harnessr:::answer_trace(a)$steps,
                      function(s) identical(s$kind, "embedding"), logical(1)))
  expect_identical(grepl("embeddings request(s)", txt, fixed = TRUE), n_emb > 0L)
  sys <- cl$calls()[[1]]$messages[[1]]$content
  expect_match(txt, paste("retrieve.answer", substr(harnessr:::hr_hash(sys), 1, 12)), fixed = TRUE)
  expect_match(txt, "makes no claim beyond it", fixed = TRUE)
  expect_false(grepl("—|–| -- ", txt))
  out <- capture.output(print(txt))
  expect_gt(length(out), 1L)
  # A default spec says so.
  a2 <- quiet(gr_read(ch, "What was revenue line 1?", cl, "stuff"))
  expect_match(gr_methods_text(a2), "the 'stuff' reader at its default settings", fixed = TRUE)
  # The served model, when the provider reported one.
  tr <- hr_trace()
  harnessr:::trace_record(tr, "x.answer", list(list(role = "system", content = "S")),
                       list(ok = TRUE, text = "a", model = "m1", served_model = "m1-2026",
                            usage = list(input = 3L, output = 1L)))
  t2 <- gr_methods_text(tr)
  expect_match(t2, "reported that 'm1-2026' answered 1 of them", fixed = TRUE)
  expect_error(gr_methods_text(1), class = "gr_bad_setting")
})

test_that("gr_methods_text() does not count a cached request's tokens as sent", {
  cache <- hr_cache(tempfile())
  cl <- hr_cache_client(hr_mock_client(function(m, p) "Revenue was 45.2 million."), cache)
  ch <- ro_chunks(sprintf("Revenue line %d was %d dollars.", 1:3, 100 + 1:3))
  x1 <- quiet(gr_read(ch, "What was revenue?", cl, "map_reduce"))
  t1 <- gr_methods_text(x1)
  expect_match(t1, "They sent [0-9,]+ prompt token\\(s\\) and received")
  x2 <- quiet(gr_read(ch, "What was revenue?", cl, "map_reduce"))
  t2 <- gr_methods_text(x2)
  expect_false(grepl("They sent", t2, fixed = TRUE))
  expect_false(grepl("sent to the provider", t2, fixed = TRUE))
  expect_match(t2, "It needed [0-9]+ model answer\\(s\\), from [^;]+; all of them came from a cache")
  expect_match(t2, "The answers from a cache or a recording sent nothing.", fixed = TRUE)
  expect_false(grepl("It made", t2, fixed = TRUE))
  # Some sent, some from the cache.
  x3 <- quiet(gr_read(ch, "What was revenue in 2024?", cl, gr_read_spec("map_reduce")))
  tr <- hr_trace()
  tr$steps <- c(harnessr:::answer_trace(x2)$steps, harnessr:::answer_trace(x1)$steps)
  t3 <- gr_methods_text(tr)
  expect_match(t3, "The [0-9]+ sent to the provider carried [0-9,]+ prompt token\\(s\\)")
  expect_match(t3, "; [0-9]+ of them came from a cache or a recording")
  expect_match(t3, "The answers from a cache or a recording sent nothing.", fixed = TRUE)
})

test_that("gr_methods_text() describes a benchmark's design and requests", {
  qa <- gr_qa_reference(questions = c(revenue = "What was revenue in 2024?"),
                        documents = gr_example(), answers = list("45.2 million"), split = "dev")
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  arms <- hr_sweep(gr_arm("needle", list(method = "structural", max_tokens = 120,
                                          overlap_tokens = 0)),
                   list(top_k = c(2, 4)))
  bench <- quiet(hr_benchmark(arms, qa, runs = 2, client = cl, split = "dev",
                              scorer = gr_scorer_answer()))
  txt <- gr_methods_text(bench)
  expect_match(txt, "The benchmark ran 2 arm(s)", fixed = TRUE)
  expect_match(txt, "top_k = 2", fixed = TRUE)
  expect_match(txt, "on 1 item(s), 2 run(s) per item, 4 run(s) in all", fixed = TRUE)
  expect_match(txt, "model request(s)", fixed = TRUE)
})

# ---------------------------------------------------------------------------
# Built-in steps: gr_step() and gr_step_retrieve()
# ---------------------------------------------------------------------------

test_that("a step's spec is checked when the step is built", {
  expect_error(gr_step("read", reader = "no_such_reader"))
  expect_error(gr_step("read", premise = "yes"), class = "gr_bad_setting")
  expect_error(gr_step("segment", method = "nope"))
  expect_error(gr_step("summarise"))
  expect_error(gr_step_retrieve(fusion = "max"), class = "gr_bad_setting")
  expect_warning(gr_step_retrieve(top_k = 0), class = "gr_clamped")
  s <- gr_step("read", reader = "stuff", name = "answer")
  expect_s3_class(s, "gr_step")
  expect_true(is.function(s))
  expect_identical(attr(s, "kind"), "read")
  expect_identical(attr(s, "name"), "answer")
  expect_s3_class(attr(s, "spec"), "gr_read_spec")
  expect_identical(attr(gr_step_retrieve(3), "spec")$top_k, 3L)
  expect_output(print(gr_step_retrieve(3)), "<gr_step> retrieve \\(retrieve\\): top_k=3")
})

test_that("steps chain by hand and record on ctx$trace", {
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  tr <- hr_trace()
  ctx <- list(client = cl, trace = tr)
  steps <- list(gr_step("ingest"),
                gr_step("segment", method = "structural", max_tokens = 120, overlap_tokens = 0),
                gr_step_retrieve(top_k = 2),
                gr_step("read", reader = "stuff"))
  item <- list(question = "What was revenue in 2024?", document = gr_example())
  ans <- quiet(Reduce(function(x, step) step(x, ctx), steps, item))
  expect_s3_class(ans, "gr_answer")
  expect_identical(ans$answer, "Revenue was 45.2 million dollars.")
  expect_length(ans$chunks_used, 2L)
  labels <- vapply(tr$steps, function(s) as_chr1(s$label), "")
  expect_true("step.retrieve" %in% labels)
  expect_true("stuff.answer" %in% labels)
  # The retrieve step made no answer request.
  expect_false("retrieve.answer" %in% labels)
  expect_length(Filter(function(x) identical(x$label, "stuff.answer"), cl$calls()), 1L)
})

test_that("gr_step_retrieve() keeps what the retrieve reader would send", {
  ch <- ro_rank_doc()
  q <- "What was revenue in 2024?"
  cl <- hr_mock_client(function(m, p) "45.2 million")
  st <- quiet(gr_step_retrieve(top_k = 3)(list(question = q, chunks = ch), list(client = cl)))
  a <- quiet(gr_read(ch, q, cl, gr_read_spec("retrieve", top_k = 3)))
  expect_identical(as.integer(st$chunks$chunks$chunk_id), as.integer(a$chunks_used))
  expect_true(all(diff(st$chunks$chunks$score) <= 0))
  expect_s3_class(st$chunks, "gr_chunks")
  expect_identical(st$question, q)
})

test_that("steps run inside an hr_arm() under a benchmark", {
  qa <- gr_qa_reference(questions = c(revenue = "What was revenue in 2024?"),
                        documents = gr_example(), answers = list("45.2 million"), split = "dev")
  steps <- list(gr_step("segment", method = "structural", max_tokens = 120, overlap_tokens = 0),
                gr_step_retrieve(top_k = 2), gr_step("read", reader = "stuff"))
  arm <- hr_arm("steps", function(item, ctx) Reduce(function(x, s) s(x, ctx), steps, item))
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  bench <- quiet(hr_benchmark(list(arm), qa, runs = 2, client = cl, split = "dev",
                              scorer = gr_scorer_answer()))
  expect_true(all(bench$correct))
  expect_true(all(bench$tokens_in > 0))
  expect_true(all(is.na(bench$failure_kind) | bench$failure_kind == ""))
})

test_that("a step needs what it reads", {
  expect_error(gr_step("read", reader = "stuff")(list(document = gr_example()),
                                                 list(client = hr_mock_client())),
               "question", class = "gr_bad_setting")
  expect_error(gr_step("ingest")(list(question = "q"), NULL), "document",
               class = "gr_bad_setting")
  expect_error(gr_step_retrieve()(list(question = "q", chunks = ro_rank_doc()), NULL),
               "ctx\\$client", class = "gr_bad_setting")
})

test_that("an ensemble one member answered keeps that member's structured verdict", {
  verdict <- ro_verdict("contradicted", "Revenue rose 12% in 2023")
  # `retrieve` is sent one chunk, which does not hold the answer.
  cl <- hr_mock_client(function(m, p) {
    said <- paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")
    if (grepl("Staff numbers", said, fixed = TRUE)) return(verdict(m, p))
    "NOT_IN_DOCUMENT"
  })
  ask <- function(...) {
    quiet(gr_read(ro_premise_doc(), "Why did revenue fall in 2023?", cl,
                  gr_read_spec("ensemble", members = c("stuff", "retrieve"), top_k = 1, ...)))
  }
  a <- ask(premise = TRUE, premise_verdict = "structured")
  expect_identical(a$notes$answered_by, "stuff")
  expect_identical(a$premise, "Revenue rose 12% in 2023.")
  expect_identical(a$premise_verdict,
                   list(premise_status = "contradicted", quote = "Revenue rose 12% in 2023",
                        quote_verified = TRUE))
  expect_true(a$notes$structured$parsed)
  # Asked for in a sentence, there is none to keep.
  cl <- hr_mock_client(function(m, p) {
    said <- paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")
    if (grepl("Staff numbers", said, fixed = TRUE)) "FALSE_PREMISE: Revenue rose." else "NOT_IN_DOCUMENT"
  })
  b <- ask(premise = TRUE)
  expect_identical(b$notes$answered_by, "stuff")
  expect_null(b$premise_verdict)
  expect_false("structured" %in% names(b$notes))
})

test_that("a second retrieve step keeps what the first said of its retrieval", {
  cl <- hr_mock_client(function(m, p) "x")
  ctx <- list(client = cl, trace = hr_trace())
  item <- list(question = "What was revenue?", chunks = ro_rank_doc())
  first <- gr_step_retrieve(top_k = 4, min_score = 0.99)(item, ctx)
  expect_true(first$chunks$retrieved$below_min_score)
  second <- gr_step_retrieve(top_k = 2)(first, ctx)$chunks$retrieved
  expect_true(second$below_min_score)
  expect_identical(second$from, 6L)
  first$chunks$retrieved$embedding_fallback <- TRUE
  expect_true(gr_step_retrieve(top_k = 2)(first, ctx)$chunks$retrieved$embedding_fallback)
  # One retrieval that passed says nothing of either.
  only <- gr_step_retrieve(top_k = 2)(item, ctx)$chunks$retrieved
  expect_null(only$below_min_score)
  expect_false(only$embedding_fallback)
})

test_that("print() of an ingest, segment or read step shows what was set", {
  shown <- function(...) capture.output(print(gr_step(...)))
  expect_identical(shown("segment"), "<gr_step> segment (segment)")
  expect_identical(shown("ingest"), "<gr_step> ingest (ingest)")
  expect_identical(shown("read"), "<gr_step> read (read)")
  expect_identical(shown("segment", method = "fixed", max_tokens = 50),
                   "<gr_step> segment (segment): method=fixed, max_tokens=50")
  expect_identical(shown("ingest", clean = "none", layout_opts = list(depth = 3)),
                   "<gr_step> ingest (ingest): clean=none, layout_opts.depth=3")
  expect_identical(shown("read", reader = "stuff", max_answer_tokens = 50),
                   "<gr_step> read (read): reader=stuff, max_answer_tokens=50")
})
