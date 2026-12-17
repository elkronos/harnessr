# Three points the last verifiers left open, each outside the files of the
# group that raised it.

test_that("a read of zero chunks is partial in every built-in reader", {
  txt <- paste("# Results", "Revenue rose to 45.2 million dollars in 2024.", "# Staff",
               "The company hired 120 engineers in Leipzig.", sep = "\n\n")
  p <- tempfile(fileext = ".md")
  writeLines(txt, p)
  ch <- suppressMessages(gr_segment(gr_ingest(p), list(method = "paragraph", max_tokens = 32)))
  ch$chunks <- ch$chunks[0, , drop = FALSE]
  cl <- hr_mock_client(function(m, p) "x")
  for (r in c("stuff", "retrieve", "hierarchical", "iterative", "map_reduce", "refine", "skim",
              "rerank", "agentic")) {
    a <- suppressWarnings(suppressMessages(gr_read(ch, "q?", cl, r)))
    expect_true(isTRUE(a$partial), info = r)
    expect_true(nzchar(a$notes$reason), info = r)
  }
})

test_that("a turn or a ledger entry with a byte that is not UTF-8 is taken", {
  bad <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xe9, 0x20, 0x61, 0x75)))
  conv <- hr_conversation(hr_mock_client(), ledger = TRUE)
  expect_no_error(hr_say(conv, bad))
  expect_no_error(hr_chat_turn(conv, bad))
  expect_no_error(hr_ledger_add(conv, bad, turns = 1))
  expect_true(is_one_text(bad))
  expect_false(is_one_text("  "))
})

test_that("an escaped CRLF inside a style string does not hide a later declaration", {
  expect_identical(html_style_hides("content:'a\\\r\n'; display:none"), "display:none")
  expect_identical(html_style_hides("content:\"a\\\r\n;display:block\"; display:none"), "display:none")
  expect_true(is.na(html_style_hides("content:'display:none'")))
})
