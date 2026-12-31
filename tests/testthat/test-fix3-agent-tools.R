# Defects found by the third review in R/agent-tools.R: search said "No
# match" over files it had not read, read_knowledge paged past the
# tool-output cap and counted the text once per line, a line number past
# R's integer range failed the tool, the view_unchanged note pointed at
# output a compaction had removed, and edit could not match across the
# lines of a CRLF file.
# awkward folder: no accent, since a C locale cannot name one

# A tool context on a toy repository.
fix3_tool_ctx <- function(files, ..., env = parent.frame()) {
  sb <- ag_sandbox(harnessr:::ag_toy_repo(files))
  withr::defer(sb$dispose(), envir = env)
  utils::modifyList(list(sandbox = sb, tools = harnessr:::ag_tool_defs("bash_plus_atomic"),
                         timeout = 60, spill_dir = withr::local_tempdir(.local_envir = env)),
                    list(...))
}

fix3_tool <- function(ctx, name, ...) {
  json <- as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE, digits = NA))
  harnessr:::ag_tool_run(list(id = "t1", name = name, arguments = json), ctx)
}

# A reference set of one folder, docs/, holding `files` (name to lines).
fix3_kb <- function(files, env = parent.frame()) {
  kb <- file.path(withr::local_tempdir(.local_envir = env), "docs")
  dir.create(kb)
  # The same bytes everywhere: Windows line endings put a file over 1 MB.
  for (nm in names(files)) {
    writeBin(charToRaw(paste0(paste(files[[nm]], collapse = "\n"), "\n")), file.path(kb, nm))
  }
  harnessr:::ag_knowledge_files(kb)
}

test_that("search names the large files it did not read, and counts the binary ones", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"))
  root <- ctx$sandbox$root
  writeLines(c(sprintf("x%06d <- %d  # padding padding", 1:40000, 1:40000),
               "pin_function <- function() 1"), file.path(root, "R", "tables.R"))
  expect_gt(file.size(file.path(root, "R", "tables.R")), 1e6)
  writeBin(c(charToRaw("a"), as.raw(0L), charToRaw("b pin_function\n")),
           file.path(root, "blob.bin"))

  o <- fix3_tool(ctx, "search", pattern = "pin_function")
  expect_true(o$ok)
  expect_match(o$text, "No match for 'pin_function'.", fixed = TRUE)
  expect_match(o$text, "[Not searched: 1 file over 1 MB (R/tables.R) and 1 binary file.",
               fixed = TRUE)
  expect_match(o$text, "shell command", fixed = TRUE)
  # A result with matches ends with the same line.
  hit <- fix3_tool(ctx, "search", pattern = "function")
  expect_match(hit$text, "R/a.R:1:", fixed = TRUE)
  expect_match(hit$text, "Not searched: 1 file over 1 MB (R/tables.R)", fixed = TRUE)
  # Only what the search covers is named.
  expect_false(grepl("Not searched", fix3_tool(ctx, "search", pattern = "f", path = "R/a.R")$text))
  # The shell is named only when the model has one.
  ctx$tools <- Filter(function(t) t$name != "bash", ctx$tools)
  expect_false(grepl("shell command", fix3_tool(ctx, "search", pattern = "pin_function")$text))

  files <- harnessr:::ag_text_files(ctx$sandbox)
  expect_identical(attr(files, "large"), "R/tables.R")
  expect_identical(attr(files, "binary"), "blob.bin")
  expect_false(any(c("R/tables.R", "blob.bin") %in% files))
})

test_that("a search with nothing left out has no such line, and the tool states the limit", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"))
  expect_identical(fix3_tool(ctx, "search", pattern = "zzz")$text, "No match for 'zzz'.")
  def <- Filter(function(t) t$name == "search", ctx$tools)[[1]]
  expect_match(def$description, "over 1 MB", fixed = TRUE)
})

test_that("search_knowledge names reference files left out for their size", {
  kb <- file.path(withr::local_tempdir(), "docs")
  dir.create(kb)
  writeLines("Prefer vapply.", file.path(kb, "style.md"))
  writeLines(c(sprintf("row %06d of a generated table, padding", 1:30000), "pin_rule"),
             file.path(kb, "big.md"))
  expect_gt(file.size(file.path(kb, "big.md")), 1e6)
  files <- harnessr:::ag_knowledge_files(kb)
  expect_identical(names(files), "docs/style.md")
  expect_identical(attr(files, "large"), "docs/big.md")
  ctx <- list(knowledge = files)
  o <- harnessr:::tool_search_knowledge(list(pattern = "pin_rule"), ctx)
  expect_match(o$text, "No match for 'pin_rule'.", fixed = TRUE)
  expect_match(o$text, "[Not searched: 1 file over 1 MB (docs/big.md).]", fixed = TRUE)
  r <- harnessr:::tool_read_knowledge(list(path = "docs/big.md"), ctx)
  expect_identical(r$kind, "no_file")
  expect_match(r$text, "over 1 MB or binary", fixed = TRUE)
  # A set with nothing left out is the plain named vector it was.
  small <- fix3_kb(list("a.md" = "x"))
  expect_null(attr(small, "large"))
  expect_null(attr(small, "binary"))
})

test_that("read_knowledge pages at the tool-output cap, so no page is cut after it", {
  files <- fix3_kb(list("style.md" = sprintf(
    "Rule %d: prefer vapply over sapply in module number %d of the code base.", 1:2000, 1:2000)))
  # The defaults: knowledge.max_tokens 4000, tools.output_tokens 2000.
  ctx <- list(knowledge = files, knowledge_max_tokens = 4000L, observation_cap = 2000,
              tools = harnessr:::ag_knowledge_tools(), spill_dir = withr::local_tempdir())
  o <- fix3_tool(ctx, "read_knowledge", path = "docs/style.md")
  expect_false(o$truncated)
  expect_lte(hr_count_tokens(o$text), 2000L)
  l <- strsplit(o$text, "\n", fixed = TRUE)[[1]]
  shown <- as.integer(sub(":.*", "", l[grepl("^[0-9]+:", l)]))
  # Every line up to the one the footer names is there.
  expect_identical(shown, seq_len(length(shown)))
  expect_identical(l[length(l)], sprintf(
    "[Stopped at line %d of 2000: the read limit. Read on with start = %d.]",
    length(shown), length(shown) + 1L))
  # The page is close to full, not a small fraction of the cap.
  expect_gt(hr_count_tokens(o$text), 1950L)
  expect_gt(length(shown), 50L)
  nxt <- fix3_tool(ctx, "read_knowledge", path = "docs/style.md", start = length(shown) + 1L)
  expect_match(nxt$text, sprintf("^%d: ", length(shown) + 1L))
  # A cap above the read limit leaves the read limit in charge, as before.
  ctx$observation_cap <- 10000
  big <- fix3_tool(ctx, "read_knowledge", path = "docs/style.md")
  expect_false(big$truncated)
  expect_lte(hr_count_tokens(big$text), 4000L)
  expect_gt(hr_count_tokens(big$text), 3900L)
})

test_that("read_knowledge counts the text a few times, not once per line", {
  files <- fix3_kb(list("big.md" = sprintf("line %d with some words in it", 1:30000)))
  ctx <- list(knowledge = files, knowledge_max_tokens = 60000L, observation_cap = 1e5)
  calls <- 0L
  testthat::local_mocked_bindings(
    hr_count_tokens = function(text, model = NULL) {
      calls <<- calls + 1L
      as.integer(ceiling(nchar(text) / 4))
    }, .package = "harnessr")
  o <- harnessr:::tool_read_knowledge(list(path = "docs/big.md"), ctx)
  expect_lte(calls, 40L)
  expect_match(o$text, "Read on with start = [0-9]+\\.\\]$")
  expect_lte(ceiling(nchar(o$text) / 4), 60000)
  expect_gt(ceiling(nchar(o$text) / 4), 59900)
})

test_that("read_knowledge shows the start of a line longer than the read limit", {
  long <- paste(rep("word", 20000), collapse = " ")
  files <- fix3_kb(list("one.md" = long, "three.md" = c("short", long, "tail")))
  ctx <- list(knowledge = files, knowledge_max_tokens = 500L, observation_cap = 2000)
  o <- harnessr:::tool_read_knowledge(list(path = "docs/one.md"), ctx)
  expect_true(o$ok)
  expect_match(o$text, "^1: word word")
  expect_match(o$text, "[Line 1 of 1 is longer than the read limit: its first", fixed = TRUE)
  expect_false(grepl("Read on", o$text, fixed = TRUE))
  expect_lte(hr_count_tokens(o$text), 500L)
  expect_gt(hr_count_tokens(o$text), 400L)
  # In the middle of a file the note says where to go on, and that call works.
  first <- harnessr:::tool_read_knowledge(list(path = "docs/three.md"), ctx)
  expect_match(first$text, "[Stopped at line 1 of 3: the read limit. Read on with start = 2.]",
               fixed = TRUE)
  mid <- harnessr:::tool_read_knowledge(list(path = "docs/three.md", start = 2), ctx)
  expect_match(mid$text, "^2: word")
  expect_match(mid$text, "Read on with start = 3.]", fixed = TRUE)
  expect_identical(harnessr:::tool_read_knowledge(list(path = "docs/three.md", start = 3),
                                                  ctx)$text, "3: tail")
})

test_that("a line number past R's integer range is a line number, not a failure", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("a.txt" = "one\ntwo\nthree\n"))
  o <- expect_no_warning(fix3_tool(ctx, "view", path = "a.txt", end = 9999999999))
  expect_true(o$ok)
  expect_match(o$text, "3  three", fixed = TRUE)
  past <- expect_no_warning(fix3_tool(ctx, "view", path = "a.txt", start = 1e10))
  expect_identical(past$kind, "bad_args")
  expect_identical(past$text, "The file has 3 lines.")

  ctx$knowledge <- fix3_kb(list("a.md" = c("one", "two", "three")))
  ctx$tools <- c(ctx$tools, harnessr:::ag_knowledge_tools())
  k <- expect_no_warning(fix3_tool(ctx, "read_knowledge", path = "docs/a.md", start = 2,
                                   end = 9999999999))
  expect_identical(k$text, "2: two\n3: three")
  kp <- expect_no_warning(fix3_tool(ctx, "read_knowledge", path = "docs/a.md", start = 4e9))
  expect_identical(kp$kind, "bad_args")
  expect_identical(kp$text, "The file has 3 lines.")
})

test_that("create refuses a path that names a folder", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"))
  o <- fix3_tool(ctx, "create", path = "newdir/", content = "x")
  expect_false(o$ok)
  expect_identical(o$kind, "bad_args")
  expect_match(o$text, "names a folder", fixed = TRUE)
  expect_false(file.exists(file.path(ctx$sandbox$root, "newdir")))
  expect_true(fix3_tool(ctx, "create", path = "newdir/b.R", content = "x\n")$ok)
})

test_that("a failed edit of white space alone gets no 'it occurs if spaces are ignored' hint", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"))
  o <- fix3_tool(ctx, "edit", path = "R/a.R", old_text = "\t\t", new_text = "x")
  expect_identical(o$kind, "no_match")
  expect_false(grepl("It occurs if", o$text, fixed = TRUE))
  # Text that does differ only in spaces still gets it.
  sp <- fix3_tool(ctx, "edit", path = "R/a.R", old_text = "x  +  1", new_text = "x")
  expect_match(sp$text, "It occurs if spaces, tabs or line ends are ignored", fixed = TRUE)
})

test_that("view hides CRLF line ends and says so; edit matches across them and keeps them", {
  skip_if_no_agent()
  crlf <- "f <- function(x) {\r\n  y <- x + 1\r\n  y * 2\r\n}\r\n"
  ctx <- fix3_tool_ctx(list("R/a.R" = crlf, "R/lf.R" = "g <- function(x) {\n  x\n}\n"))
  read <- function(p) rawToChar(readBin(file.path(ctx$sandbox$root, p), "raw", 1e5))
  # The toy repository must hold the file as written, or the test shows nothing.
  skip_if_not(identical(read("R/a.R"), crlf), "git changed the line ends")

  v <- fix3_tool(ctx, "view", path = "R/a.R")
  expect_false(grepl("\r", v$text, fixed = TRUE))
  expect_match(v$text, "CRLF line ends", fixed = TRUE)
  expect_match(v$text, "     2    y <- x + 1\n     3    y * 2\n", fixed = TRUE)
  expect_false(grepl("CRLF", fix3_tool(ctx, "view", path = "R/lf.R")$text, fixed = TRUE))

  # old_text as copied from view: plain line ends.
  e <- fix3_tool(ctx, "edit", path = "R/a.R", old_text = "  y <- x + 1\n  y * 2",
                 new_text = "  z <- x\n  z * 2 + 2")
  expect_true(e$ok)
  expect_identical(read("R/a.R"), "f <- function(x) {\r\n  z <- x\r\n  z * 2 + 2\r\n}\r\n")
  # A one-line match whose new text has two lines does not add a bare line feed.
  expect_true(fix3_tool(ctx, "edit", path = "R/a.R", old_text = "z * 2 + 2",
                        new_text = "w <- z * 2\n  w + 2")$ok)
  expect_identical(read("R/a.R"),
                   "f <- function(x) {\r\n  z <- x\r\n  w <- z * 2\r\n  w + 2\r\n}\r\n")
  # old_text that spells the carriage returns out still matches.
  expect_true(fix3_tool(ctx, "edit", path = "R/a.R", old_text = "  w <- z * 2\r\n  w + 2",
                        new_text = "  z * 2 + 2")$ok)
  expect_identical(read("R/a.R"), "f <- function(x) {\r\n  z <- x\r\n  z * 2 + 2\r\n}\r\n")
  # A file with plain line ends is written as given.
  expect_true(fix3_tool(ctx, "edit", path = "R/lf.R", old_text = "{\n  x", new_text = "{\n  x + 1")$ok)
  expect_identical(read("R/lf.R"), "g <- function(x) {\n  x + 1\n}\n")
})

test_that("a failed edit that differs only in carriage returns says so", {
  skip_if_no_agent()
  # Mixed line ends: the file is left as it is, and the hint names the cause.
  mixed <- "a <- 1\r\nb <- 2\nc <- 3\n"
  ctx <- fix3_tool_ctx(list("R/m.R" = mixed))
  skip_if_not(identical(rawToChar(readBin(file.path(ctx$sandbox$root, "R/m.R"), "raw", 1e5)),
                        mixed), "git changed the line ends")
  o <- fix3_tool(ctx, "edit", path = "R/m.R", old_text = "a <- 1\nb <- 2", new_text = "x")
  expect_identical(o$kind, "no_match")
  expect_match(o$text, "carriage returns are ignored", fixed = TRUE)
  expect_false(grepl("copy them exactly from view", o$text, fixed = TRUE))
})

test_that("the view_unchanged note is not given for a view that a compaction removed", {
  skip_if_no_agent()
  big <- paste0(paste(sprintf("f%d <- function(x) x + %d  # %s", 1:120, 1:120,
                              strrep("pad ", 10)), collapse = "\n"), "\n")
  script <- c(list(ag_turn(ag_tc("c1", "view", path = "R/big.R"))),
              lapply(2:6, function(i) ag_turn(ag_tc(paste0("c", i), "search", pattern = "function"))),
              list(ag_turn(ag_tc("c7", "view", path = "R/big.R")), "Done."))
  seen <- list()
  n <- 0L
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    seen[[n]] <<- messages
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) {
      return(gr_result(TRUE, t, finish_reason = "stop", usage = list(input = 50L, output = 10L)))
    }
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = t$tool_calls,
              usage = list(input = 50L, output = 10L))
  })
  res <- ag_toy_run(NULL, client = cl, repo = ag_toy_fix_repo(list("R/big.R" = big)),
                    config = hr_config("automated", tools.view_unchanged = TRUE,
                                       context.max_tokens = 4000, repair.rounds = 0))
  expect_gte(length(seen), 8L)
  out_of <- function(msgs, id) {
    m <- Filter(function(m) identical(m$tool_call_id, id), msgs)
    if (length(m)) m[[1]]$content else NA_character_
  }
  last <- seen[[8]]
  # The first view was cleared from the conversation before the second.
  expect_match(out_of(last, "c1"), "Tool output cleared", fixed = TRUE)
  second <- out_of(last, "c7")
  expect_false(grepl("has not changed since you last viewed it", second, fixed = TRUE))
  expect_match(second, "f1 <- function(x) x + 1", fixed = TRUE)
})

test_that("the view_unchanged note is still given while the earlier view is in the conversation", {
  skip_if_no_agent()
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"), view_unchanged = TRUE,
                       trace = hr_trace())
  # Each result is kept first: expect_match() reads its argument twice.
  view <- function() fix3_tool(ctx, "view", path = "R/a.R")$text
  seq3 <- c(view(), view(), view())
  expect_match(seq3[[1]], "x + 1", fixed = TRUE)
  expect_match(seq3[[2]], "has not changed", fixed = TRUE)
  expect_match(seq3[[3]], "x + 1", fixed = TRUE)
  expect_identical(harnessr:::ag_compactions(ctx$trace), 0L)
  # A compaction on the run's trace: the output "above" may be gone, so the
  # file is shown, and the note is given again only for a view after it.
  hr_trace_event(ctx$trace, "compaction", strategy = "clear_tool_outputs", tokens_before = 10,
                 tokens_after = 5)
  expect_identical(harnessr:::ag_compactions(ctx$trace), 1L)
  after <- c(view(), view())
  expect_match(after[[1]], "x + 1", fixed = TRUE)
  expect_match(after[[2]], "has not changed", fixed = TRUE)
})

test_that("search shows the match even when it starts past column 200", {
  line <- paste0(strrep("x", 300), "target42", strrep("z", 500))
  expect_match(ag_search_excerpt(line, "target42"), "target42")
  expect_match(ag_search_excerpt(line, "target[0-9]+", TRUE), "target42")
  expect_lte(nchar(ag_search_excerpt(line, "target42")), 200L)
})

test_that("in a C locale the tools show and open a file whose name is not ASCII", {
  skip_if_no_agent()
  name <- "caf\u00e9.R"
  made <- name
  # The bytes alone where the session cannot write the name.
  if (!isTRUE(l10n_info()[["UTF-8"]]) && .Platform$OS.type != "windows") Encoding(made) <- "unknown"
  ctx <- fix3_tool_ctx(list("R/a.R" = "f <- function(x) x + 1\n"))
  writeBin(charToRaw("x <- 1\n"), file.path(ctx$sandbox$root, "R", made))
  writeBin(as.raw(c(0x61, 0x00, 0x62)), file.path(ctx$sandbox$root, "R", sub("[.]R", ".bin", made)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    run <- function(tool, args) get(tool, envir = asNamespace("harnessr"))(args, ctx)$text
    list(view = run("tool_view", list(path = "R")),
         search = run("tool_search", list(pattern = "x <-")),
         under = run("tool_search", list(pattern = "x <-", path = paste0("R/", name))),
         open = run("tool_view", list(path = paste0("R/", name))),
         missing = tryCatch(run("tool_view", list(path = "R/\u00e9\u00e9.R")),
                            error = function(e) conditionMessage(e)),
         write = ctx$sandbox$write(paste0("R/", name), "x <- 3\n"),
         again = run("tool_view", list(path = paste0("R/", name))))
  })
  expect_true(name %in% strsplit(got$view, "\n", fixed = TRUE)[[1]])
  expect_identical(got$search, paste0("R/", name, ":1: x <- 1\n[Not searched: 1 binary file. ",
                                       "Search those with a shell command, such as grep.]"))
  expect_match(got$under, paste0("R/", name, ":1: x <- 1"), fixed = TRUE)
  expect_match(got$open, "x <- 1", fixed = TRUE)
  expect_match(got$missing, "\u00e9\u00e9.R", fixed = TRUE)
  expect_match(got$again, "x <- 3", fixed = TRUE)
  expect_identical(sort(harnessr:::sandbox_files(ctx$sandbox$root)),
                   sort(list.files(ctx$sandbox$root, recursive = TRUE)))
})

test_that("in a C locale hidden files with accented names are taken out and what they replaced is put back", {
  skip_if_no_agent()
  new <- "tests/testthat/test-\u00e9.R"
  kept <- "tests/testthat/donn\u00e9es/x.txt"
  for (locale in unique(c("C", Sys.getlocale("LC_CTYPE")))) {
    sb <- ag_sandbox(ag_toy_fix_repo())
    withr::defer(sb$dispose())
    got <- withr::with_locale(c(LC_CTYPE = locale), {
      sb$write(kept, "old\n")
      hidden <- stats::setNames(list("# hidden\n", "new\n"), c(new, kept))
      during <- expect_no_warning(harnessr:::ag_with_hidden(sb, hidden, {
        seen <- c(sb$read(new), sb$read(kept))
        # A folder left in the place of a hidden file, and a closed one.
        sb$remove(new)
        sb$write(paste0(new, "/left.txt"), "x\n")
        if (.Platform$OS.type != "windows") {
          Sys.chmod(harnessr:::ag_native_names(dirname(sb$path(kept))), "0500", use_umask = FALSE)
        }
        seen
      }))
      list(during = during, new = sb$exists(new), kept = sb$read(kept))
    })
    expect_identical(got$during, c("# hidden\n", "new\n"))
    expect_false(got$new)
    expect_identical(got$kept, "old\n")
  }
})

test_that("in a C locale a sandbox is sized for a task whose hidden file has an accented folder", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  path <- "tests/testthat/donn\u00e9es/x.txt"
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  sb$write(path, "old\n")
  patch <- tempfile()
  withr::defer(unlink(patch))
  writeBin(charToRaw(sb$diff()), patch)
  harnessr:::ag_git(c("-C", repo, "apply", "--index", patch))
  harnessr:::ag_git(c("-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.org",
                      "commit", "-q", "-m", "data"))
  task <- ag_task(repo, "Fix it.", test = "true", test_parse = "exit",
                  hidden = stats::setNames(list("new\n"), path))
  got <- withr::with_locale(c(LC_CTYPE = "C"), ag_sandbox_size(task, sandbox = "copy"))
  expect_identical(nrow(got$runs), 1L)
})

test_that("in a C locale a reference file is found and read under its own name", {
  name <- "caf\u00e9.md"
  made <- name
  if (!isTRUE(l10n_info()[["UTF-8"]]) && .Platform$OS.type != "windows") Encoding(made) <- "unknown"
  kb <- file.path(withr::local_tempdir(), "docs")
  dir.create(kb)
  writeBin(charToRaw("pin the rule\n"), file.path(kb, made))
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    ctx <- list(knowledge = harnessr:::ag_knowledge_files(kb))
    list(search = harnessr:::tool_search_knowledge(list(pattern = "pin"), ctx)$text,
         read = harnessr:::tool_read_knowledge(list(path = paste0("docs/", name)), ctx)$text)
  })
  expect_identical(got$search, paste0("docs/", name, ":1: pin the rule"))
  expect_identical(got$read, "1: pin the rule")
})

test_that("in a C locale a tool keeps text that carries no encoding mark", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::ag_observation(bare)$text)
  expect_identical(charToRaw(got), charToRaw(bare))
})

test_that("in a C locale text with no encoding mark is written as it is, not as codes", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  has <- function(bytes, text = bare) {
    grepl(text, rawToChar(bytes[bytes != as.raw(0L)]), fixed = TRUE, useBytes = TRUE)
  }
  read <- function(f) readBin(f, "raw", file.size(f))
  dir <- withr::local_tempdir()
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    config <- harnessr:::ag_edits_config(hr_config("automated"), list(domain = bare, method = bare),
                                         file.path(dir, "notes"))
    harnessr:::ag_write_json(stats::setNames(list(bare), bare), file.path(dir, "x.json"))
    harnessr:::ag_note_log(list(dir = dir), "add", by = bare)
    list(latin = harnessr:::ag_file_bytes(bare, "latin1"),
         design = harnessr:::ag_design_json(list(steps = list(list(job = bare)), result = "a")))
  })
  expect_true(has(read(file.path(dir, "notes", "task-notes.md"))))
  expect_true(has(read(file.path(dir, "x.json")), paste0("\"", bare, "\": \"", bare, "\"")))
  expect_true(has(read(file.path(dir, "log.jsonl"))))
  expect_identical(got$latin, as.raw(c(0x63, 0x61, 0x66, 0xe9)))
  expect_true(has(charToRaw(got$design)))
})

test_that("in a C locale the commit of a delivered patch names its task as it is", {
  skip_if_no_agent()
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  repo <- ag_toy_fix_repo()
  head <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  sb$write("R/a.R", "f <- function(x) x + 1\n")
  patch <- sb$diff()
  out <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::ag_deliver_branch(repo, head, patch, "r1", bare))
  said <- harnessr:::ag_git(c("-C", repo, "log", "-1", "--format=%B", out$branch))
  expect_true(any(grepl(paste("Task:", bare), said, fixed = TRUE, useBytes = TRUE)))
})

test_that("in a C locale a call's JSON text is read as UTF-8, and a bad byte becomes U+FFFD", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  tool <- list(name = "view", parameters = list(properties = list(path = list(type = "string"))))
  got <- withr::with_locale(c(LC_CTYPE = "C"), {
    list(args = harnessr:::ag_parse_args(paste0("{\"path\":\"", bare, "\"}"), tool),
         text = harnessr:::ag_valid_utf8("x\xff"))
  })
  expect_identical(charToRaw(got$args$path), charToRaw(bare))
  expect_identical(charToRaw(got$text), charToRaw(enc2utf8("x\ufffd")))
})
