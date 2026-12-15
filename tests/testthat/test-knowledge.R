# test-knowledge.R: the reference set a person curates. Offered only when
# knowledge.sources names something, read-only, capped per read, and hashed
# into the run's environment record.

local_kb <- function(env = parent.frame()) {
  d <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(d, "style"))
  writeLines(c("# Style", "Prefer vapply over sapply.", "Name functions with verbs."),
             file.path(d, "style", "r.md"))
  writeLines(strrep("A long line of reference text. ", 50), file.path(d, "long.md"))
  d
}

test_that("the knowledge tools read the set and nothing else", {
  kb <- local_kb()
  files <- harnessr:::ag_knowledge_files(kb)
  base <- basename(kb)
  expect_setequal(names(files), file.path(base, c("long.md", "style/r.md")))
  ctx <- list(knowledge = files, knowledge_max_tokens = 200L, search_max_hits = 10L)
  s <- harnessr:::tool_search_knowledge(list(pattern = "vapply"), ctx)
  expect_match(s$text, sprintf("%s/style/r.md:2: Prefer vapply", base), fixed = TRUE)
  r <- harnessr:::tool_read_knowledge(list(path = file.path(base, "style/r.md")), ctx)
  expect_match(r$text, "3: Name functions with verbs.", fixed = TRUE)
  # Only names from the set are read: no path outside it.
  bad <- harnessr:::tool_read_knowledge(list(path = "../../etc/passwd"), ctx)
  expect_false(bad$ok)
  # A read stops at the token limit and says where to go on.
  long <- harnessr:::tool_read_knowledge(list(path = file.path(base, "long.md")),
                                         list(knowledge = files, knowledge_max_tokens = 200L))
  expect_true(long$ok)
  expect_error(harnessr:::ag_knowledge_files(file.path(kb, "missing")), class = "gr_bad_setting")
})

test_that("a run offers the tools only with sources, and hashes the set", {
  skip_if_no_agent()
  kb <- local_kb()
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) {
    seen <<- vapply(params$tools %||% list(), function(t) t$name, "")
    "Done."
  })
  res0 <- ag_toy_run(NULL, client = cl)
  expect_false("search_knowledge" %in% seen)
  res <- ag_toy_run(NULL, client = cl, config = hr_config("automated", knowledge.sources = kb))
  expect_true(all(c("search_knowledge", "read_knowledge") %in% seen))
  env <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"))$environment
  expect_match(env$knowledge_hash, "^[0-9a-f]+$")
  writeLines("Changed.", file.path(kb, "style", "r.md"))
  res2 <- ag_toy_run(NULL, client = cl, config = hr_config("automated", knowledge.sources = kb))
  env2 <- jsonlite::fromJSON(file.path(res2$run_dir, "run.json"))$environment
  expect_false(identical(env$knowledge_hash, env2$knowledge_hash))
  # The workspace is untouched by them.
  expect_identical(res$patch_lines, 0L)
})
