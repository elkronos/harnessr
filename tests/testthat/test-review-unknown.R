# What is not known must not read as what the document does not say.

outage <- function() hr_backend_client(function(m, p) stop("HTTP 500"), model = "mock-model")
hush <- function(e) suppressWarnings(suppressMessages(e))

test_that("a read whose every request failed is failed, whatever is on the trace", {
  withr::defer(hr_options(max_retries = old))
  old <- hr_options("max_retries")
  hr_options(max_retries = 0)
  txt <- paste(sprintf("Paragraph %d. Revenue in region %d was %d dollars last year.", 1:8, 1:8,
                       101:108), collapse = "\n\n")
  ch <- hush(gr_segment(gr_ingest(txt), list(method = "paragraph", max_tokens = 60)))
  for (r in c("skim", "refine", "hierarchical")) {
    tr <- hr_trace()
    hush(gr_read(ch, "Q?", hr_mock_client("101 dollars"), list(reader = "stuff"), trace = tr))
    a <- hush(gr_read(ch, "Revenue?", outage(), list(reader = r), trace = tr))
    expect_identical(a$outcome, "failed")
    expect_false(is_not_found(a))
    # A document that does not say is still not found on a shared trace.
    none <- hr_mock_client(function(m, p) "NOT_IN_DOCUMENT")
    expect_identical(hush(gr_read(ch, "Q?", none, list(reader = r), trace = tr))$outcome,
                     "not_found")
  }
  step <- gr_step_retrieve(top_k = 2)
  kept <- hush(step(list(chunks = ch, question = "Revenue?"),
                    list(client = outage(), trace = hr_trace())))$chunks
  a <- hush(gr_read(kept, "Revenue?", outage(), list(reader = "skim")))
  expect_identical(a$outcome, "failed")
  expect_identical(a$notes$retrieved_from, nrow(ch$chunks))
  # A segmenter's own requests went through; the read's did not.
  tr <- hr_trace()
  how <- list(method = "contextual", max_tokens = 60, context_source = "llm")
  seg <- hush(gr_segment(gr_ingest(txt), how, client = hr_mock_client("Context."), trace = tr))
  a <- hush(gr_read(seg, "Revenue?", outage(), list(reader = "refine"), trace = tr))
  expect_identical(a$outcome, "failed")
})
