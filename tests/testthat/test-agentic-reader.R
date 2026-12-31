# test-agentic-reader.R: the agentic reader. Offline: every reply is
# scripted.

agentic_doc <- function() {
  txt <- paste(
    "# Results",
    "Revenue rose to 45.2 million dollars in 2024, after a year of steady growth.",
    "# Staff",
    "The company hired 120 engineers in Leipzig, where it opened a second office.",
    "Headcount reached 1,204 at year end, counting full-time staff in all offices.",
    sep = "\n\n")
  path <- tempfile(fileext = ".md")
  writeLines(txt, path)
  gr_segment(gr_ingest(path), list(method = "paragraph", max_tokens = 32))
}
tc <- function(id, name, args) {
  list(reply = "", tool_calls = list(list(id = id, name = name, arguments = args)))
}

test_that("the reader searches, reads and answers with checked citations", {
  ch <- agentic_doc()
  rev_id <- ch$chunks$chunk_id[grepl("Revenue rose", ch$chunks$text)]
  prompts <- list()
  cl <- hr_script_client(list(
    tc("c1", "search_document", '{"query": "revenue 2024"}'),
    tc("c2", "read_chunk", sprintf('{"chunk_id": %d}', rev_id)),
    sprintf("Revenue was 45.2 million dollars [chunk %d].", rev_id)))
  ans <- quiet(gr_read(ch, "What was revenue in 2024?", cl, "agentic"))
  expect_s3_class(ans, "gr_answer")
  expect_match(ans$answer, "45.2 million")
  expect_identical(ans$chunks_used, rev_id)
  expect_false(isTRUE(ans$partial))
  expect_identical(ans$notes$tool_stop, "answered")
  expect_identical(ans$notes$searches, 1L)
  expect_identical(ans$notes$chunks_read, rev_id)
  expect_null(ans$notes$cited_unknown)
  v <- gr_verify_evidence(ans, ch)
  expect_true(all(v$verified))
  labels <- as.data.frame(ans$trace)$stage
  expect_true(all(grepl("^agentic\\.step", labels[!is.na(labels)])))
})

test_that("the document is not in the prompt, only its outline", {
  ch <- agentic_doc()
  first <- NULL
  cl <- hr_mock_client(function(messages, params) {
    if (is.null(first)) first <<- messages
    "NOT_IN_DOCUMENT"
  })
  ans <- quiet(gr_read(ch, "Who is the chair?", cl, "agentic"))
  expect_true(is_not_found(ans$answer))
  user <- first[[2]]$content
  expect_false(grepl("45.2 million", user, fixed = TRUE))
  expect_match(user, "Results")
  expect_match(user, "Staff")
})

test_that("read_section reads a section, and a bad request is reported to the model", {
  ch <- agentic_doc()
  tool_msgs <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    last <- messages[[length(messages)]]
    if (identical(last$role, "tool")) tool_msgs <<- c(tool_msgs, last$content)
    n <- length(tool_msgs)
    if (n == 0L && !identical(last$role, "tool")) {
      return(harnessr:::gr_result(TRUE, text = "", tool_calls = list(list(
        id = "a", name = "read_section", arguments = '{"section": "staff"}'))))
    }
    if (n == 1L) {
      return(harnessr:::gr_result(TRUE, text = "", tool_calls = list(list(
        id = "b", name = "read_chunk", arguments = '{"chunk_id": 999}'))))
    }
    "Headcount was 1,204."
  })
  ans <- quiet(gr_read(ch, "What was headcount?", cl, "agentic"))
  expect_match(tool_msgs[1], "Headcount reached 1,204")
  expect_match(tool_msgs[2], "there is no chunk 999")
  expect_identical(ans$notes$failed_tool_calls, 1L)
  staff <- ch$chunks$chunk_id[grepl("Staff|Leipzig|Headcount", ch$chunks$text) |
                                ch$chunks$section %in% "Staff"]
  expect_true(all(ans$chunks_used %in% staff))
})

test_that("the step cap gives a partial NOT_IN_DOCUMENT", {
  ch <- agentic_doc()
  cl <- hr_script_client(lapply(1:20, function(i) tc(paste0("s", i), "search_document",
                                                    '{"query": "revenue"}')))
  ans <- quiet(gr_read(ch, "What was revenue?", cl,
                       gr_read_spec("agentic", max_tool_steps = 3)))
  expect_true(is_not_found(ans$answer))
  expect_true(ans$partial)
  expect_identical(ans$notes$tool_stop, "steps")
  expect_identical(ans$notes$tool_steps, 3L)
  expect_match(ans$notes$reason, "step limit")
})

test_that("a citation of a chunk the model never saw is caught", {
  ch <- agentic_doc()
  cl <- hr_script_client(list(
    tc("c1", "read_chunk", '{"chunk_id": 1}'),
    "Revenue was 45.2 million dollars [chunk 1] and staff 1,204 [chunk 4]."))
  ans <- quiet(gr_read(ch, "What happened?", cl, "agentic"))
  expect_true(4L %in% ans$notes$cited_unknown)
  expect_true(ans$partial)
})

test_that("the reader is registered and passes its conformance check", {
  expect_true("agentic" %in% gr_readers()$name)
  expect_null(gr_read_spec("stuff")$max_tool_steps)
  res <- quiet(harnessr:::check_kind("reader", "agentic"))
  expect_identical(attr(res, "name"), "agentic")
  bad <- res[!is.na(res$ok) & !res$ok, , drop = FALSE]
  expect_identical(nrow(bad), 0L, label = paste(bad$rule, bad$detail, collapse = "; "))
})

test_that("a read stopped at the tool loop's own limit is refused, not a not-found", {
  ch <- agentic_doc()
  search <- lapply(1:20, function(i) tc(paste0("s", i), "search_document",
                                        '{"query": "revenue"}'))
  ans <- quiet(gr_read(ch, "What was revenue?", hr_script_client(search),
                       gr_read_spec("agentic", max_tool_steps = 2)))
  expect_identical(ans$notes$tool_stop, "steps")
  expect_identical(ans$outcome, "refused")
  expect_false(is_not_found(ans))
  # The loop's limits on money and tokens are limits too.
  for (stop in c("cost", "tokens")) {
    x <- list(answer = "NOT_IN_DOCUMENT", partial = TRUE, notes = list(tool_stop = stop))
    expect_identical(harnessr:::answer_outcome(x), "refused", label = stop)
  }
  # A loop that ended by itself with nothing found did read what it meant to.
  done <- quiet(gr_read(ch, "What was revenue?", hr_script_client(c(search[1], "NOT_IN_DOCUMENT")),
                        gr_read_spec("agentic", max_tool_steps = 5)))
  expect_identical(done$outcome, "not_found")
  bad <- list(answer = "NOT_IN_DOCUMENT", partial = TRUE,
              notes = list(tool_stop = "error", error = "HTTP 500"))
  expect_identical(harnessr:::answer_outcome(bad), "failed")
})
