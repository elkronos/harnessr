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

  # A resume must check the same files before a request or consuming STOP.
  path <- withr::local_tempfile(fileext = ".txt")
  writeLines("Keep zeros.", path)
  time <- file.info(path)$mtime
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("knowledge-")
  on.exit(unlink(rd, recursive = TRUE), add = TRUE)
  stop_file <- file.path(rd, "STOP")
  first <- ag_hook_client(list(ag_turn(ag_tc("one", "view", path = "R/a.R"))),
                          function(n) writeLines("stop", stop_file))
  stopped <- ag_run(task, first, hr_config("automated", knowledge.sources = path),
                    model = "mock-model", run_dir = rd)
  expect_identical(stopped$status, "stopped")
  rest <- hr_script_client(ag_fix_script())
  writeLines("Drop zeros.", path)
  Sys.setFileTime(path, time)
  expect_error(ag_resume(rd, rest), class = "ag_config_mismatch")
  expect_length(rest$calls(), 0L)
  expect_true(file.exists(stop_file))
  unlink(path)
  expect_error(ag_resume(rd, rest), class = "ag_config_mismatch")
  expect_length(rest$calls(), 0L)
  writeLines("Keep zeros.", path)
  expect_identical(ag_resume(rd, rest)$status, "passed")
})

test_that("two sources cannot shadow the same name even if only one is readable", {
  dir <- withr::local_tempdir()
  paths <- file.path(dir, c("a", "b"), "rule.txt")
  for (p in paths) {
    dir.create(dirname(p))
    writeLines("Preserve the zeros.", p)
  }
  expect_error(harnessr:::ag_knowledge_files(paths), class = "gr_bad_setting")
  writeBin(as.raw(0:2), paths[1])
  expect_error(harnessr:::ag_knowledge_files(paths), "same visible name")
  expect_error(harnessr:::ag_knowledge_files(rev(paths)), "same visible name")
  expect_error(harnessr:::ag_knowledge_files(paths[1]), class = "gr_bad_setting")
  writeBin(c(charToRaw(strrep("x", 8000L)), as.raw(0)), paths[1])
  expect_error(harnessr:::ag_knowledge_files(paths[1]), class = "gr_bad_setting")
  mixed <- harnessr:::ag_knowledge_files(dirname(paths), pin = TRUE)
  expect_identical(attr(mixed, "binary"), "a/rule.txt")
  expect_identical(names(mixed), "b/rule.txt")
  writeBin(raw(1000001L), paths[1])
  expect_error(harnessr:::ag_knowledge_files(paths[1]), class = "gr_bad_setting")
  expect_identical(attr(harnessr:::ag_knowledge_files(dirname(paths[1])), "large"), "a/rule.txt")
})

test_that("reference tools use only the bytes verified at the start", {
  dir <- local_kb()
  path <- file.path(dir, "style", "r.md")
  files <- harnessr:::ag_knowledge_files(dir, pin = TRUE)
  name <- file.path(basename(dir), "style/r.md")
  ctx <- list(knowledge = files)
  expect_match(harnessr:::tool_read_knowledge(list(path = name), ctx)$text, "Prefer vapply")
  writeLines("Changed reference.", path)
  expect_error(harnessr:::tool_read_knowledge(list(path = name), ctx), class = "ag_config_mismatch")
  expect_error(harnessr:::tool_search_knowledge(list(pattern = "Changed"), ctx),
               class = "ag_config_mismatch")
  empty <- withr::local_tempdir()
  env <- list(knowledge_format = 2L,
              knowledge_hash = harnessr:::ag_knowledge_hash(harnessr:::ag_knowledge_files(empty, pin = TRUE)))
  expect_length(harnessr:::ag_resume_knowledge(empty, env), 0L)
  writeBin(as.raw(0:2), file.path(empty, "skip"))
  expect_error(harnessr:::ag_resume_knowledge(empty, env), class = "ag_config_mismatch")
})

test_that("a link in a knowledge folder gives no file from outside it", {
  dir <- withr::local_tempdir()
  docs <- file.path(dir, "docs")
  dir.create(file.path(docs, "sub"), recursive = TRUE)
  dir.create(file.path(dir, "private"))
  writeLines("Public.", file.path(docs, "a.md"))
  writeLines("Deeper.", file.path(docs, "sub", "b.md"))
  writeLines("token 1", file.path(dir, "private", "creds"))
  before <- harnessr:::ag_knowledge_hash(harnessr:::ag_knowledge_files(docs, pin = TRUE))
  link <- function(to, at) isTRUE(suppressWarnings(file.symlink(to, at)))
  if (!link(file.path(dir, "private", "creds"), file.path(docs, "notes.md"))) return(expect_true(TRUE))
  link(file.path(dir, "private"), file.path(docs, "more"))
  files <- harnessr:::ag_knowledge_files(docs, pin = TRUE)
  expect_identical(names(files), c("docs/a.md", "docs/sub/b.md"))
  # Only the links are named, not what lies behind them.
  expect_identical(attr(files, "outside"), c("docs/more", "docs/notes.md"))
  expect_false(identical(harnessr:::ag_knowledge_hash(files), before))
  ctx <- list(knowledge = files)
  for (p in c("docs/notes.md", "docs/more/creds")) {
    r <- harnessr:::tool_read_knowledge(list(path = p), ctx)
    expect_false(r$ok)
    expect_no_match(r$text, "token 1", fixed = TRUE)
  }
  expect_match(harnessr:::tool_read_knowledge(list(path = "docs/notes.md"), ctx)$text,
               "outside", fixed = TRUE)
  s <- paste(harnessr:::tool_search_knowledge(list(pattern = "token"), ctx)$text, collapse = "\n")
  expect_match(s, "No match", fixed = TRUE)
  expect_match(s, "docs/more, docs/notes.md", fixed = TRUE)
  # A link within the folder, a source that is a link and a linked file a
  # person names are all read.
  # Another folder: R on Windows removes no link to a folder.
  docs <- file.path(withr::local_tempdir(), "docs")
  dir.create(file.path(docs, "sub"), recursive = TRUE)
  writeLines("Public.", file.path(docs, "a.md"))
  writeLines("Deeper.", file.path(docs, "sub", "b.md"))
  link(file.path(docs, "a.md"), file.path(docs, "c.md"))
  link(docs, file.path(dir, "way"))
  files <- harnessr:::ag_knowledge_files(file.path(dir, "way"))
  expect_identical(names(files), c("docs/a.md", "docs/c.md", "docs/sub/b.md"))
  expect_null(attr(files, "outside"))
  expect_null(attr(files, "binary"))
  link(file.path(dir, "private", "creds"), file.path(docs, "named.md"))
  expect_length(harnessr:::ag_knowledge_files(file.path(docs, "named.md")), 1L)
})
