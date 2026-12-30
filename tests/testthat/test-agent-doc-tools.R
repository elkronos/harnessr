# test-agent-doc-tools.R: the document layer's search_docs and read_document
# tools for the coding agent. Offline: no model is called.

doc_repo <- function() {
  harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 1\n",
    "README.md" = "# Toy\n\nThe package adds one. See the conventions vignette.\n",
    "vignettes/conventions.Rmd" = paste(
      "---\ntitle: Conventions\n---\n",
      "Every exported function starts with the prefix tq_ and returns a tibble.",
      "Errors are raised with abort_tq(), never stop().", sep = "\n"),
    "man/f.Rd" = "\\name{f}\n\\title{Add one}\n\\description{Adds \\code{1} to its argument.}\n",
    "data/raw.csv" = "a,b\n1,2\n"))
}
run_tool <- function(sb, name, args) {
  call <- list(id = "t", name = name, arguments = as.character(jsonlite::toJSON(args, auto_unbox = TRUE)))
  defs <- harnessr:::ag_tool_defs("bash_plus_atomic", extra = c("search_docs", "read_document"))
  harnessr:::ag_tool_run(call, list(sandbox = sb, root = sb$root, tools = defs, timeout = 30,
                                    observation_cap = 4000L, spill_dir = tempfile()))
}

test_that("the tools are registered read-only and offered only through tools.extra", {
  mods <- hr_modules("tool")
  expect_true(all(c("search_docs", "read_document") %in% mods$name))
  plain <- vapply(harnessr:::ag_tool_defs("bash_plus_atomic"), function(t) t$name, "")
  expect_false(any(c("search_docs", "read_document") %in% plain))
  extra <- vapply(harnessr:::ag_tool_defs("bash_plus_atomic",
                                          extra = c("search_docs", "read_document")),
                  function(t) t$name, "")
  expect_true(all(c("search_docs", "read_document") %in% extra))
})

test_that("search_docs finds the passage that documents a convention", {
  sb <- harnessr:::ag_sandbox(doc_repo())
  on.exit(sb$dispose())
  obs <- run_tool(sb, "search_docs", list(query = "exported function prefix"))
  expect_true(obs$ok)
  expect_match(obs$text, "^vignettes/conventions.Rmd:1:")
  expect_match(obs$text, "prefix tq_", fixed = TRUE)
  # Rd markup is read as its words.
  obs <- run_tool(sb, "search_docs", list(query = "adds argument", k = 1))
  expect_match(obs$text, "man/f.Rd")
  expect_false(grepl("\\code", obs$text, fixed = TRUE))
  # Code and data are not documentation.
  expect_match(run_tool(sb, "search_docs", list(query = "function x"))$text,
               "No documentation matches|README|vignettes|man")
  expect_false(grepl("R/a.R", run_tool(sb, "search_docs", list(query = "function x"))$text,
                     fixed = TRUE))
  expect_false(run_tool(sb, "search_docs", list(query = " "))$ok)
})

test_that("read_document reads documentation by lines and nothing else", {
  sb <- harnessr:::ag_sandbox(doc_repo())
  on.exit(sb$dispose())
  obs <- run_tool(sb, "read_document", list(path = "vignettes/conventions.Rmd", from = 5, lines = 1))
  expect_true(obs$ok)
  expect_match(obs$text, "    5  Every exported function", fixed = TRUE)
  expect_match(obs$text, "give from = 6", fixed = TRUE)
  expect_false(run_tool(sb, "read_document", list(path = "R/a.R"))$ok)
  expect_false(run_tool(sb, "read_document", list(path = "data/raw.csv"))$ok)
  expect_false(run_tool(sb, "read_document", list(path = "nope.md"))$ok)
  esc <- run_tool(sb, "read_document", list(path = "../outside.md"))
  expect_false(esc$ok)
  # Neither tool changed the workspace.
  expect_identical(sb$diff(), "")
})

test_that("a run that offers them names them in its prompt, and one that does not is unchanged", {
  sb <- harnessr:::ag_sandbox(doc_repo())
  on.exit(sb$dispose())
  task <- list(prompt = "Add a function.", test = NULL)
  with <- harnessr:::ag_run_messages(task, sb, list(tools.extra = c("search_docs", "read_document")),
                                     "mock-model")
  without <- harnessr:::ag_run_messages(task, sb, list(), "mock-model")
  expect_match(with[[1]]$content, "search_docs (Word search", fixed = TRUE)
  expect_match(with[[1]]$content, "read_document (Read lines", fixed = TRUE)
  expect_false(grepl("search_docs", without[[1]]$content, fixed = TRUE))
  expect_false(grepl("You also have", without[[1]]$content, fixed = TRUE))
})

test_that("both tools pass their conformance checks", {
  for (n in c("search_docs", "read_document")) {
    res <- quiet(harnessr:::check_kind("tool", n))
    expect_true(all(res$ok %in% c(TRUE, NA)), label = n)
  }
})

test_that("a Latin-1 file is searched and shown with its accented letters", {
  repo <- doc_repo()
  write <- function(path, ...) writeBin(c(..., as.raw(0x0a)), file.path(repo, path))
  write("README.md", charToRaw("The caf"), as.raw(0xe9), charToRaw(" menu \nlists "), as.raw(0x80),
        charToRaw("5 prices"))
  # A UTF-8 file with one damaged byte stays UTF-8.
  write("vignettes/conventions.Rmd", charToRaw("The na\u00efve r"), as.raw(0xe9), charToRaw("sum"))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "commit", "--quiet", "-m", "bytes"))
  sb <- harnessr:::ag_sandbox(repo)
  on.exit(sb$dispose())
  found <- run_tool(sb, "search_docs", list(query = "caf\u00e9"))$text
  expect_match(found, "README.md:1: The caf\u00e9 menu", fixed = TRUE)
  shown <- run_tool(sb, "read_document", list(path = "README.md"))$text
  expect_match(shown, "The caf\u00e9 menu", fixed = TRUE)
  expect_match(shown, "lists \u20ac5 prices", fixed = TRUE)
  expect_match(run_tool(sb, "read_document", list(path = "vignettes/conventions.Rmd"))$text,
               "The na\u00efve r?sum", fixed = TRUE)
})
