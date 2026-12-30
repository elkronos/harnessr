# test-entailment-verifier.R: the advisory "entailment" verifier and the
# column gr_verify_evidence() adds with it. Offline: every reply is
# scripted.

ent_client <- function(verdict, quote = "", reason = "Because.") {
  hr_mock_client(function(messages, params) {
    jsonlite::toJSON(list(verdict = verdict, quote = quote, reason = reason), auto_unbox = TRUE)
  })
}

src <- "In 2024 net income rose by 4% to 12.1 million dollars, while revenue was flat."

test_that("an entailed verdict backed by the passage's words passes", {
  v <- hr_verify("entailment", list(claim = "Net income rose in 2024.", source = src),
                 ctx = list(client = ent_client("entailed", "net income rose by 4%")))
  expect_identical(v$status, "passed")
  expect_identical(v$evidence$entailment, "entailed")
  expect_true(v$evidence$quote_verified)
})

test_that("a verdict without a verbatim quote is downgraded to not entailed", {
  v <- hr_verify("entailment", list(claim = "Net income rose in 2024.", source = src),
                 ctx = list(client = ent_client("entailed", "net income climbed sharply")))
  expect_identical(v$status, "failed")
  expect_identical(v$evidence$entailment, "not_entailed")
  expect_identical(v$evidence$model_verdict, "entailed")
  expect_false(v$evidence$quote_verified)
  expect_match(v$detail, "not in the passage")
  v <- hr_verify("entailment", list(claim = "Net income fell.", source = src),
                 ctx = list(client = ent_client("contradicted", "")))
  expect_identical(v$evidence$entailment, "not_entailed")
})

test_that("a contradiction backed by a quote fails and says so", {
  v <- hr_verify("entailment", list(claim = "Net income fell in 2024.", source = src),
                 ctx = list(client = ent_client("contradicted", "net income rose by 4%")))
  expect_identical(v$status, "failed")
  expect_identical(v$evidence$entailment, "contradicted")
  v <- hr_verify("entailment", list(claim = "Costs fell.", source = src),
                 ctx = list(client = ent_client("not_entailed", "")))
  expect_identical(v$evidence$entailment, "not_entailed")
})

test_that("what cannot be checked is an error, not a pass", {
  claim <- list(claim = "Net income rose.", source = src)
  expect_identical(hr_verify("entailment", claim)$status, "error")
  expect_identical(hr_verify("entailment", list(claim = "", source = src),
                             ctx = list(client = ent_client("entailed")))$status, "error")
  expect_identical(hr_verify("entailment", list(claim = "x", source = " "),
                             ctx = list(client = ent_client("entailed")))$status, "error")
  prose <- hr_mock_client(function(m, p) "Yes, it is supported.")
  expect_identical(hr_verify("entailment", claim, ctx = list(client = prose))$status, "error")
  odd <- ent_client("maybe", "net income rose")
  expect_identical(hr_verify("entailment", claim, ctx = list(client = odd))$status, "error")
})

test_that("the check is one fresh call holding only the claim and the passage", {
  seen <- list()
  cl <- hr_mock_client(function(messages, params) {
    seen[[length(seen) + 1L]] <<- messages
    jsonlite::toJSON(list(verdict = "entailed", quote = "net income rose by 4%",
                          reason = "r"), auto_unbox = TRUE)
  })
  tr <- hr_trace()
  hr_verify("entailment", list(claim = "Net income rose.", source = src),
            ctx = list(client = cl, trace = tr))
  expect_length(seen, 1L)
  expect_length(seen[[1]], 2L)
  expect_match(seen[[1]][[2]]$content, "Net income rose.", fixed = TRUE)
  expect_match(seen[[1]][[2]]$content, src, fixed = TRUE)
  labels <- vapply(Filter(function(s) !is.null(s$model) || !is.null(s$label), tr$steps),
                   function(s) as.character(s$label %||% ""), character(1))
  expect_true("verify.entailment" %in% labels)
})

test_that("the verifier passes its conformance check", {
  res <- quiet(harnessr:::check_kind("verifier", "entailment"))
  expect_s3_class(res, "hr_conformance")
  expect_true(all(res$ok %in% c(TRUE, NA)))
  expect_true("entailment" %in% hr_modules("verifier")$name)
})

test_that("gr_verify_evidence adds the advisory column only when asked", {
  doc <- "Revenue rose to 45.2 million dollars.\n\nHeadcount grew to 1,204."
  ch <- gr_segment(gr_ingest(doc), list(method = "paragraph", max_tokens = 40))
  reader <- hr_mock_client(function(messages, params) {
    if (grepl("You extract evidence", messages[[1]]$content, fixed = TRUE)) {
      return("Revenue rose to 45.2 million dollars.")
    }
    "Revenue was 45.2 million dollars."
  })
  ans <- quiet(gr_read(ch, "What was revenue?", reader, "skim"))
  plain <- gr_verify_evidence(ans, ch)
  expect_false("entailment" %in% names(plain))
  expect_error(gr_verify_evidence(ans, ch, entailment = TRUE), class = "gr_bad_setting")
  with <- gr_verify_evidence(ans, ch, entailment = TRUE,
                             client = ent_client("entailed", "Revenue rose to 45.2 million dollars"))
  expect_identical(names(with)[seq_along(plain)], names(plain))
  expect_identical(with[, names(plain)], plain)
  expect_true(all(with$entailment[with$kind != "answer"] == "entailed"))
  invented <- gr_verify_evidence(ans, ch, entailment = TRUE,
                                 client = ent_client("entailed", "Revenue doubled"))
  expect_true(all(invented$entailment[invented$kind != "answer"] == "not_entailed"))
  absent <- ans
  absent$answer <- "NOT_IN_DOCUMENT"
  expect_true(all(is.na(gr_verify_evidence(absent, ch, entailment = TRUE,
                                           client = ent_client("entailed"))$entailment)))
})

test_that("a missing passage is an error and costs no call", {
  sent <- 0L
  cl <- hr_mock_client(function(m, p) {
    sent <<- sent + 1L
    '{"verdict":"entailed","quote":"NA","reason":"r"}'
  })
  got <- quiet(hr_verify("entailment", list(claim = "It rose.", source = NA_character_),
                         ctx = list(client = cl)))
  expect_identical(got$status, "error")
  expect_identical(sent, 0L)
})

test_that("gr_verify_evidence(entailment = TRUE) has its column for an answer with no evidence", {
  ch <- gr_segment(gr_ingest("Revenue rose to 45.2 million dollars."),
                   list(method = "paragraph", max_tokens = 40))
  cl <- hr_mock_client(function(m, p) "Revenue rose to 45.2 million dollars.")
  ans <- quiet(gr_read(ch, "What was revenue?", cl, "skim"))
  some <- gr_verify_evidence(ans, entailment = TRUE, client = cl)
  ans$evidence <- ans$evidence[0L, , drop = FALSE]
  none <- gr_verify_evidence(ans, entailment = TRUE, client = cl)
  expect_identical(names(none), names(some))
  expect_identical(vapply(none, typeof, ""), vapply(some, typeof, ""))
  expect_identical(nrow(rbind(some, none)), nrow(some))
  expect_false("entailment" %in% names(gr_verify_evidence(ans)))
})
