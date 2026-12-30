# test-stage-constructors.R: the checks each stage runs on what the stage
# before it handed on, and the pointers claims and sentences carry.

stage_fixture <- function(name) readRDS(test_path("fixtures", "stages", paste0(name, ".rds")))

expect_field <- function(expr, field) {
  e <- tryCatch(expr, gr_invalid_stage = function(e) e)
  expect_s3_class(e, "gr_invalid_stage")
  expect_identical(e$field, field)
  expect_match(conditionMessage(e), paste0("`", field, "`"), fixed = TRUE)
  invisible(e)
}

test_that("objects saved by earlier versions still pass", {
  for (nm in c("screening", "extraction", "claims", "synthesis")) {
    x <- stage_fixture(nm)
    expect_silent(y <- gr_validate_stage(x))
    expect_s3_class(y, class(x)[1])
  }
  # The upgraded object comes back: an old claims table gains its defaults.
  cl <- stage_fixture("claims")
  cl$lost <- NULL
  expect_identical(gr_validate_claims(cl)$lost, integer(0))
})

test_that("each stage round-trips through saveRDS and passes its check", {
  ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 400))
  f <- tempfile(fileext = ".rds")
  on.exit(unlink(f))
  saveRDS(ch, f)
  expect_silent(gr_validate_chunks(readRDS(f)))
  ans <- gr_read(ch, "What was revenue?", hr_mock_client(function(m, p) "4.2 million"), "stuff")
  saveRDS(ans, f)
  expect_silent(gr_validate_answer(readRDS(f)))
  for (nm in c("screening", "extraction", "claims", "synthesis")) {
    saveRDS(stage_fixture(nm), f)
    expect_silent(gr_validate_stage(readRDS(f)))
  }
})

test_that("a malformed object fails with the field named", {
  ex <- stage_fixture("extraction")
  bad <- ex
  bad$evidence$chunk_id <- NULL
  expect_field(gr_validate_extraction(bad), "evidence$chunk_id")
  bad <- ex
  bad$table <- "not a table"
  expect_field(gr_validate_extraction(bad), "table")
  bad <- ex
  bad$fields <- list(1, 2)
  expect_field(gr_validate_extraction(bad), "fields")

  sc <- stage_fixture("screening")
  sc$table$decision[1] <- "maybe"
  e <- expect_field(gr_validate_screening(sc), "table$decision")
  expect_match(conditionMessage(e), "\"maybe\"", fixed = TRUE)

  cl <- stage_fixture("claims")
  bad <- cl
  bad$support$study[1] <- 999L
  e <- expect_field(gr_validate_claims(bad), "support$study")
  expect_match(conditionMessage(e), "999", fixed = TRUE)
  bad <- cl
  bad$support$role[1] <- "mentions"
  expect_field(gr_validate_claims(bad), "support$role")
  bad <- cl
  if (nrow(bad$claims) >= 1L) {
    bad$claims <- rbind(bad$claims, bad$claims[1, ])
    expect_field(gr_validate_claims(bad), "claims$claim_id")
  }

  sy <- stage_fixture("synthesis")
  bad <- sy
  bad$text <- c("one", "two")
  expect_field(gr_validate_synthesis(bad), "text")
  bad <- sy
  if (nrow(bad$citations)) {
    bad$citations$study[1] <- 999L
    expect_field(gr_validate_synthesis(bad), "citations$study")
  }
  bad <- sy
  if (!is.null(bad$claims)) {
    bad$claims$support$role[1] <- "mentions"
    expect_field(gr_validate_synthesis(bad), "claims$support$role")
  }

  ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 400))
  ch$chunks$chunk_id[2] <- ch$chunks$chunk_id[1]
  expect_field(gr_validate_chunks(ch), "chunks$chunk_id")
  a <- structure(list(answer = c("a", "b"), partial = FALSE, chunks_used = 1L),
                 class = "gr_answer")
  expect_field(gr_validate_answer(a), "answer")
  a$answer <- "a"
  a$partial <- NA
  expect_field(gr_validate_answer(a), "partial")

  expect_error(gr_validate_claims(list()), class = "gr_invalid_stage")
  expect_error(gr_validate_stage(data.frame()), class = "gr_bad_setting")
})

test_that("the stages check what they are handed", {
  cl <- stage_fixture("claims")
  cl$support$study[1] <- 999L
  expect_error(gr_gaps(cl), class = "gr_invalid_stage")
  expect_error(gr_outline(cl, client = hr_mock_client()), class = "gr_invalid_stage")
  ex <- stage_fixture("extraction")
  ex$evidence$quote <- NULL
  expect_error(gr_claims(ex, question = "Does it work?", client = hr_mock_client()),
               class = "gr_invalid_stage")
  sy <- stage_fixture("synthesis")
  sy$text <- NA_character_
  expect_error(gr_recheck(sy, text_marked = stage_fixture("synthesis")$text_marked),
               class = "gr_invalid_stage")
  ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 400))
  ch$chunks$text <- NULL
  expect_error(gr_read(ch, "What was revenue?", hr_mock_client(), "stuff"),
               class = "gr_invalid_stage")
})

test_that("values, claim support and sentences point at chunks and pages", {
  ex <- stage_fixture("extraction")
  used <- ex$table
  used$study <- seq_len(nrow(used))
  fields <- intersect(names(ex$fields), names(used))
  v <- harnessr:::value_status(ex, used, fields)
  expect_true(all(c("document_id", "chunk_id", "page") %in% names(v)))
  ver <- v[v$status == "verified", , drop = FALSE]
  skip_if(!nrow(ver), "the fixture has no verified value")
  # Each verified value points at the evidence row its quote came from.
  for (i in seq_len(nrow(ver))) {
    hit <- ex$evidence[ex$evidence$quote %in% ver$quote[i] & ex$evidence$field == ver$field[i] &
                         isTRUE(TRUE), , drop = FALSE]
    expect_true(ver$chunk_id[i] %in% hit$chunk_id, info = ver$field[i])
  }
  p <- harnessr:::study_pointers(v)
  expect_identical(names(p), c("study", "document_id", "chunk_ids", "pages"))

  sup <- data.frame(claim_id = 1L, study = ver$study[1], role = "supports")
  s2 <- harnessr:::claim_support_pointers(sup, v)
  expect_identical(s2$chunk_ids, p$chunk_ids[p$study == ver$study[1]])
  # A values table made before the pointers existed leaves support as it was.
  old <- v[, c("study", "document", "field", "value", "status", "quote")]
  expect_identical(harnessr:::claim_support_pointers(sup, old), sup)

  marked <- sprintf("Revenue grew [study %d]. Nothing cited here.", ver$study[1])
  sl <- harnessr:::sentence_links(marked, used, harnessr:::study_verified(used, v),
                                  pointers = p)
  expect_true(all(c("document_ids", "chunk_ids", "pages") %in% names(sl)))
  expect_match(sl$chunk_ids[1], paste0("^", ver$study[1], ":"))
  expect_true(is.na(sl$chunk_ids[2]))
  plain <- harnessr:::sentence_links(marked, used, harnessr:::study_verified(used, v))
  expect_false("chunk_ids" %in% names(plain))
})

test_that("settings are recorded as plain text, with prompts by id and nothing secret", {
  cl <- hr_mock_client(function(m, p) "x")
  s <- harnessr:::stage_settings(list(a = 1:2, b = NULL, f = mean, k = c(x = 0.5)),
                                 client = cl, prompts = "screen_system")
  expect_identical(s$a, "1, 2")
  expect_false("b" %in% names(s))
  expect_identical(s$f, "<function>")
  expect_identical(s$k, "x=0.5")
  expect_match(s[["prompt screen"]], "^[0-9a-f]{12}$")
  # A later value of the same name wins: what the caller overrode is what ran.
  expect_identical(harnessr:::stage_settings(list(a = 1), list(a = 2))$a, "2")
})

test_that("a screening and an extraction record what they ran with", {
  f <- withr::local_tempfile(fileext = ".txt", lines = "A randomised trial of 40 adults.")
  scr <- hr_mock_client(function(m, p) paste0(
    '{"decision":"include","reason":"r","criterion":null,"quote":null}'))
  s <- gr_screen(f, question = "Q?", include = "Adults", client = scr, samples = 3,
                 sample_rule = "majority")
  expect_identical(attr(s, "settings")$samples, "3")
  expect_identical(attr(s, "settings")$sample_rule, "majority")
  expect_true(nzchar(attr(s, "settings")[["prompt screen"]]))
  ext <- hr_mock_client(function(m, p) '{"n":"40","n__quote":"40 adults"}')
  e <- gr_extract(f, gr_fields(n = "Sample size"), client = ext, require_quote = TRUE)
  expect_identical(attr(e, "settings")$require_quote, "TRUE")
  expect_identical(attr(e, "settings")$resolve, "first")
  html <- withr::local_tempfile(fileext = ".html")
  gr_audit_report(html, screening = s, extraction = e)
  txt <- paste(readLines(html, encoding = "UTF-8"), collapse = "\n")
  expect_match(txt, "How each stage was run", fixed = TRUE)
  # Three draws are three calls, and the note says so.
  expect_match(txt, "3 model call(s) in this run for 1 document(s), 3 draws each", fixed = TRUE)
  # An object from before settings were kept says that, and does not fail.
  attr(s, "settings") <- NULL
  gr_audit_report(html, screening = s)
  expect_match(paste(readLines(html), collapse = "\n"), "not recorded: the object was made")
})

test_that("a support row with no claim or no study is refused before any call", {
  cl <- stage_fixture("claims")
  for (col in c("claim_id", "study")) {
    bad <- cl
    bad$support[[col]][1] <- NA
    e <- expect_field(gr_validate_claims(bad), paste0("support$", col))
    expect_match(conditionMessage(e), "must not be NA", fixed = TRUE)
  }
  client <- hr_mock_client(function(m, p) "A benefit [study 1].")
  bad <- cl
  bad$support$study[] <- NA
  expect_error(quiet(gr_synthesise(bad$studies, outline = c(Findings = "f"), question = "Q?",
                                   client = client, claims = bad)), class = "gr_invalid_stage")
  expect_length(client$calls(), 0L)
})

test_that("a write-up and its claims record the style, the references and the bibliographic columns", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L, n_unverified = 0L,
                    n = c(120L, 300L), lead = c("Smith, J.", "Lee, K."), year = c(2019L, 2020L))
  cl <- hr_mock_client(function(m, p) {
    if (grepl("turn a table of studies", m[[1]]$content, fixed = TRUE)) {
      '{"claims":[{"claim":"First.","kind":"finding","supported_by":[1],"contradicted_by":[],
        "moderator":null,"scope":null}]}'
    } else "A benefit [study 1]."
  })
  s <- quiet(gr_synthesise(tab, outline = c(F = "f"), question = "Q?", client = cl,
                           style = "Plain words", references = FALSE, bib = list(authors = "lead")))
  set <- attr(s, "settings")
  expect_identical(set$style, "Plain words")
  expect_identical(set$references, "FALSE")
  expect_identical(set$bib, "authors=lead, year=year")
  cm <- quiet(gr_claims(tab, question = "Q?", client = cl, bib = list(authors = "lead")))
  expect_identical(attr(cm, "settings")$bib, "authors=lead, year=year")
})

test_that("each revision pass is recorded by an id of the prompt it sent", {
  tab <- data.frame(document = c("a.pdf", "b.pdf"), status = "ok", n_filled = 1L, n_unverified = 0L,
                    n = c(120L, 300L))
  sent <- character(0)
  cl <- hr_mock_client(function(m, p) {
    sent <<- c(sent, m[[1]]$content)
    "A benefit [study 1]."
  })
  s <- quiet(gr_synthesise(tab, outline = c(F = "f"), question = "Q?", client = cl,
                           coherence = c("cut", "register")))
  set <- attr(s, "settings")
  id <- function(text) substr(harnessr:::hr_hash(text), 1L, 12L)
  expect_identical(set[["prompt cut"]], id(sent[2]))
  expect_identical(set[["prompt register"]], id(sent[3]))
  expect_identical(grep("^prompt ", names(set), value = TRUE),
                   c("prompt synthesise", "prompt cut", "prompt register"))
})
