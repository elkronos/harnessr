# test-map-findings.R: map_reduce with structured findings.
# Offline: every reply is scripted.

doc_text <- paste(
  "Revenue rose to 45.2 million dollars in 2024, after a year of steady growth.",
  "The company hired 120 engineers in Leipzig, where it opened a second office.",
  "Headcount reached 1,204 at year end, counting full-time staff in all offices.",
  sep = "\n\n")
chunks_of <- function() gr_segment(gr_ingest(doc_text), list(method = "paragraph", max_tokens = 32))

# Replies by what the request shows: a findings request returns `map(excerpt)`
# as JSON, a merge request returns `merge`.
findings_client <- function(map, merge = "Revenue was 45.2 million dollars [chunk 1].") {
  hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    user <- messages[[length(messages)]]$content
    if (grepl("list what in it answers", sys, fixed = TRUE)) {
      return(jsonlite::toJSON(list(findings = map(user)), auto_unbox = TRUE))
    }
    merge
  })
}

f <- function(claim, quote) list(claim = claim, quote = quote)

test_that("the setting is off by default and refused with premise", {
  expect_null(gr_read_spec("map_reduce")$findings)
  expect_identical(gr_read_spec("map_reduce", findings = "structured")$findings, "structured")
  expect_error(gr_read_spec("map_reduce", findings = "structured", premise = TRUE),
               class = "gr_bad_setting")
  # A default spec hashes as before: the setting is stored only when changed.
  expect_identical(names(gr_read_spec("map_reduce")),
                   names(gr_read_spec("map_reduce", findings = "text")))
})

test_that("verified findings go to the reduce step with their chunk markers", {
  seen <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    user <- messages[[length(messages)]]$content
    if (grepl("list what in it answers", sys, fixed = TRUE)) {
      out <- if (grepl("Revenue rose", user)) list(f("Revenue was 45.2m", "Revenue rose to 45.2 million dollars"))
             else if (grepl("Headcount", user)) list(f("Staff were 1,204", "Headcount reached 1,204"))
             else list()
      return(jsonlite::toJSON(list(findings = out), auto_unbox = TRUE))
    }
    seen <<- c(seen, vapply(messages, function(m) m$content, character(1)))
    "Revenue was 45.2 million dollars [chunk 1]; staff were 1,204 [chunk 3]."
  })
  sp <- gr_read_spec("map_reduce", findings = "structured")
  ans <- quiet(gr_read(chunks_of(), "What were revenue and headcount?", cl, sp))
  expect_match(ans$answer, "45.2 million")
  expect_identical(ans$chunks_used, c(1L, 3L))
  expect_true(any(grepl("[chunk 1]", seen, fixed = TRUE)))
  expect_true(any(grepl("Quote: \"Headcount reached 1,204\"", seen, fixed = TRUE)))
  expect_true(any(grepl("Keep that marker", seen, fixed = TRUE)))
  expect_identical(ans$notes$findings, 2L)
  expect_identical(ans$notes$findings_unverified, 0L)
  expect_identical(ans$notes$findings_cited, c(1L, 3L))
  ev <- ans$evidence
  expect_identical(ev$kind, c("extracted", "extracted"))
  expect_true(all(ev$verified))
  expect_identical(ev$claim, c("Revenue was 45.2m", "Staff were 1,204"))
  v <- gr_verify_evidence(ans, chunks_of())
  expect_true(all(v$verified))
  labels <- as.data.frame(ans$trace)$stage
  expect_true("map.findings" %in% labels)
  expect_false("map.answer" %in% labels)
  expect_true("reduce" %in% labels)
})

test_that("a finding whose quote is not in its chunk is dropped", {
  cl <- findings_client(function(user) {
    if (grepl("Revenue rose", user)) list(f("Revenue was 88.9bn", "Revenue rose to 88.9 billion"))
    else if (grepl("Headcount", user)) list(f("Staff were 1,204", "Headcount reached 1,204"))
    else list()
  }, merge = "unused")
  ans <- quiet(gr_read(chunks_of(), "What was headcount?", cl,
                       gr_read_spec("map_reduce", findings = "structured")))
  # One chunk left: its claim is the answer, with no merge call.
  expect_identical(ans$answer, "Staff were 1,204 [chunk 3]")
  expect_identical(ans$notes$findings, 1L)
  expect_identical(ans$notes$findings_unverified, 1L)
  expect_false("reduce" %in% as.data.frame(ans$trace)$stage)
  all_bad <- findings_client(function(user) list(f("Invented", "words nowhere in it")))
  ans <- quiet(gr_read(chunks_of(), "What?", all_bad,
                       gr_read_spec("map_reduce", findings = "structured")))
  expect_true(is_not_found(ans$answer))
  expect_match(ans$notes$reason, "quote was found")
  expect_identical(ans$notes$findings_unverified, 3L)
})

test_that("the evidence keeps the cited chunks, or all when none is cited", {
  map <- function(user) {
    if (grepl("Revenue rose", user)) list(f("Revenue was 45.2m", "Revenue rose to 45.2 million dollars"))
    else if (grepl("Leipzig", user)) list(f("120 hired", "hired 120 engineers"))
    else list()
  }
  ans <- quiet(gr_read(chunks_of(), "What happened?", findings_client(map),
                       gr_read_spec("map_reduce", findings = "structured")))
  expect_identical(unique(ans$evidence$chunk_id), 1L)
  ans <- quiet(gr_read(chunks_of(), "What happened?",
                       findings_client(map, merge = "Revenue grew and staff were hired."),
                       gr_read_spec("map_reduce", findings = "structured")))
  expect_identical(sort(unique(ans$evidence$chunk_id)), c(1L, 2L))
  expect_identical(ans$notes$findings_cited, integer(0))
})

test_that("a reply that is not the schema is a failed request, not a finding", {
  prose <- hr_mock_client(function(messages, params) "Revenue was high.")
  ans <- quiet(gr_read(chunks_of(), "What was revenue?", prose,
                       gr_read_spec("map_reduce", findings = "structured")))
  expect_true(is_not_found(ans$answer))
  expect_true(ans$partial)
  expect_identical(ans$notes$failed_calls, 3L)
})

test_that("the text setting sends the requests it always sent", {
  cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
  ans <- quiet(gr_read(chunks_of(), "What was revenue?", cl, "map_reduce"))
  labels <- as.data.frame(ans$trace)$stage
  expect_true("map.answer" %in% labels)
  expect_false("map.findings" %in% labels)
  expect_identical(unique(ans$evidence$kind), "answer")
})

test_that("a citation of a chunk a limit kept from being sent is caught", {
  ch <- new_chunks(sprintf("Paragraph %d: revenue was %d million dollars in that region.", 1:9, 1:9),
                   "precomputed", gr_segment_spec(max_tokens = 64L))
  for (how in c("text", "structured")) {
    sent <- 0L
    cl <- hr_mock_client(function(m, p) {
      said <- paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")
      n <- regmatches(said, regexpr("Paragraph [0-9]: revenue was [0-9] million", said))
      merging <- grepl("Finding of", said, fixed = TRUE) || lengths(gregexpr("Paragraph [0-9]:", said)) > 1L
      if (merging) return("45 million [chunk 8].")
      sent <<- sent + 1L
      # After the third reply the cap has room for the merge, which may write
      # 100 tokens, and none for another chunk, which may write 1000.
      usage <- list(input = 100L, output = if (sent == 3L) 90000L else 10L, provenance = "provider")
      txt <- if (how == "text") paste("Finding of", n)
             else jsonlite::toJSON(list(findings = list(f(paste("Finding of", n), n))), auto_unbox = TRUE)
      gr_result(TRUE, text = as.character(txt), usage = usage)
    })
    a <- quiet(gr_read(ch, "What was revenue?", cl,
                       gr_read_spec("map_reduce", findings = how, parallel = FALSE, max_chunk_tokens = 1000,
                                    max_answer_tokens = 100),
                       trace = hr_trace(governor = hr_governor(max_tokens_total = 91120))))
    expect_true(sent >= 1L && sent < 8L, info = how)
    expect_match(a$answer, "[chunk 8]", fixed = TRUE, info = how)
    expect_identical(a$notes$cited_unknown, 8L, info = how)
    expect_true(a$partial, info = how)
  }
})
