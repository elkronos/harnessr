# test-fix6-agent-runs.R: runs that were killed, and files a patch does not
# hold. A kill is stood in for by a copy of the run folder, taken while a
# tool, a test or a verifier runs: what is on disk then is what a kill
# leaves. Every run is offline, on toy repositories.

# non-ASCII names that sort first -------------------------------------------------------------

test_that("a name that is not ASCII and sorts first stops no sort", {
  u <- "caf\u00e9"
  Encoding(u) <- "unknown"
  bad <- rawToChar(as.raw(c(0x66, 0xe9)))
  sorted <- harnessr:::sort_radix(c(u, "b", NA, "a", bad))
  expect_identical(lapply(sorted, charToRaw), lapply(c("a", "b", u, bad), charToRaw))
  # The names keep the bytes and the mark they came with.
  expect_identical(Encoding(sorted), rep("unknown", 4L))
  expect_identical(harnessr:::sort_radix(c("b", "a", "B")), c("B", "a", "b"))
  expect_identical(harnessr:::claim_sort(c(u, "a", NA, "a")), c("a", u))
  expect_identical(harnessr:::scores_counts(c(u, "a", u)), stats::setNames(1:2, c("a", u)))
})

test_that("a run on a repository whose first file is not ASCII passes", {
  skip_if_no_agent()
  skip_if_not(isTRUE(l10n_info()[["UTF-8"]]), "the locale is not UTF-8")
  first <- "\u00c4nderungen.md"
  res <- ag_toy_run(c(list(ag_turn(ag_tc("v", "view", path = "inst"))), ag_fix_script()),
                    repo = ag_toy_fix_repo(stats::setNames(
                      list("x\n", "y\n"), c(first, "inst/\u65e5\u672c.txt"))))
  expect_identical(res$status, "passed")
  tools <- Filter(function(s) identical(s$label, "event.tool"), res$trace$steps)
  expect_identical(tools[[1L]]$detail$status, "ok")
  expect_match(tools[[1L]]$detail$observation, "\u65e5\u672c.txt", fixed = TRUE)
  # Readers of the folder, wherever it is.
  home <- file.path(withr::local_tempdir(), "Jos\u00e9")
  dir.create(home)
  file.copy(res$run_dir, home, recursive = TRUE)
  expect_identical(ag_diagnose(home)$runs$status, "passed")
  docs <- withr::local_tempdir()
  writeLines("Be brief.", file.path(docs, first))
  expect_no_error(harnessr:::doc_tool_files(docs))
  expect_match(hr_instructions(docs, files = "*.md")$text, "Be brief", fixed = TRUE)
  expect_identical(names(harnessr:::ag_knowledge_files(docs)),
                   file.path(basename(docs), first))
})
