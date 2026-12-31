# test-instructions.R: instruction files are read in the order given, an
# oversize file is refused with a classed error, nothing outside the root is
# read, and the rule bullets become constraints.

local_repo <- function(env = parent.frame()) withr::local_tempdir(.local_envir = env)

test_that("files are read in the order given, and a missing one is skipped", {
  root <- local_repo()
  writeLines("Use base R only.", file.path(root, "AGENTS.md"))
  writeLines("Prefer short functions.", file.path(root, "CLAUDE.md"))
  a <- hr_instructions(root)
  expect_identical(a$files$file, c("AGENTS.md", "CLAUDE.md"))
  expect_lt(regexpr("AGENTS.md", a$text), regexpr("CLAUDE.md", a$text))
  b <- hr_instructions(root, files = c("CLAUDE.md", "AGENTS.md"))
  expect_identical(b$files$file, c("CLAUDE.md", "AGENTS.md"))
  expect_lt(regexpr("Prefer short", b$text), regexpr("Use base R", b$text))
  c <- hr_instructions(root, files = c("GEMINI.md", "AGENTS.md"))
  expect_identical(c$files$file, "AGENTS.md")
  none <- hr_instructions(root, files = "NOPE.md")
  expect_identical(none$text, "")
  expect_identical(nrow(none$files), 0L)
  expect_output(print(none), "no instruction files")
  expect_output(print(a), "2 file\\(s\\)")
})

test_that("an oversize file is refused, not cut", {
  root <- local_repo()
  writeLines(strrep("word ", 3000), file.path(root, "AGENTS.md"))
  err <- tryCatch(hr_instructions(root, max_tokens = 100), error = function(e) e)
  expect_s3_class(err, "hr_instructions_too_large")
  expect_s3_class(err, "hr_bad_instructions")
  expect_match(conditionMessage(err), "AGENTS.md", fixed = TRUE)
  expect_identical(hr_instructions(root, max_tokens = 1e5)$files$file, "AGENTS.md")
})

test_that("nothing outside the root is read", {
  skip_if_no_links()
  root <- local_repo()
  outside <- withr::local_tempfile(fileext = ".md")
  writeLines("Secret plans.", outside)
  file.symlink(outside, file.path(root, "AGENTS.md"))
  expect_error(hr_instructions(root), "outside the root", class = "hr_bad_instructions")
  expect_error(hr_instructions(root, files = "../AGENTS.md"), class = "hr_bad_instructions")
  expect_error(hr_instructions(root, files = "/etc/passwd"), class = "hr_bad_instructions")
  expect_error(hr_instructions(root, files = "docs/../../x.md"), class = "hr_bad_instructions")
  file.symlink(file.path(root, "gone.md"), file.path(root, "CLAUDE.md"))
  expect_error(hr_instructions(root, files = "CLAUDE.md"), "broken link",
               class = "hr_bad_instructions")
})

test_that("a file that is not UTF-8 is refused", {
  root <- local_repo()
  writeBin(as.raw(c(0x52, 0xe9, 0x73, 0x75, 0x6d, 0xe9, 0x0a)), file.path(root, "AGENTS.md"))
  expect_error(hr_instructions(root), "UTF-8", class = "hr_bad_instructions")
})

test_that("the bullets under rule headings become constraints", {
  root <- local_repo()
  writeLines(c("# Notes", "", "Some prose.", "", "## Layout", "", "- R/ holds the code.",
               "", "## Rules", "", "- Every export has a row in NOTES.",
               "- No em dashes in added", "  lines.", "", "## Safety", "",
               "* Tests run offline.", "", "## Commits", "", "- Follow CONTRIBUTING."),
             file.path(root, "AGENTS.md"))
  ins <- hr_instructions(root)
  expect_s3_class(ins$constraints, "hr_constraints")
  expect_identical(unclass(ins$constraints),
                   c("Every export has a row in NOTES.", "No em dashes in added lines.",
                     "Tests run offline."))
})

test_that("this repository's own AGENTS.md reads, when the tests run from source", {
  root <- test_path("..", "..")
  skip_if_not(file.exists(file.path(root, "AGENTS.md")))
  ins <- hr_instructions(root, files = "AGENTS.md")
  expect_identical(ins$files$file, "AGENTS.md")
  expect_gt(length(ins$constraints), 3L)
})

test_that("paths inside the root and patterns name instruction files from other tools", {
  root <- local_repo()
  dir.create(file.path(root, ".cursor", "rules"), recursive = TRUE)
  dir.create(file.path(root, ".github"))
  writeLines("Use base R.", file.path(root, ".cursor", "rules", "b.mdc"))
  writeLines("Name things plainly.", file.path(root, ".cursor", "rules", "a.mdc"))
  writeLines("Run the tests.", file.path(root, ".github", "copilot-instructions.md"))
  ins <- hr_instructions(root, files = c(".github/copilot-instructions.md", ".cursor/rules/*",
                                         "docs/missing.md"))
  expect_identical(ins$files$file, c(".github/copilot-instructions.md", ".cursor/rules/a.mdc",
                                     ".cursor/rules/b.mdc"))
  expect_match(ins$text, "Instructions from .cursor/rules/a.mdc", fixed = TRUE)
})

test_that("a comment in a fenced code block does not end the rules", {
  rules <- function(...) {
    root <- withr::local_tempdir()
    writeLines(c("## Rules", "", ...), file.path(root, "AGENTS.md"))
    as.character(unlist(hr_instructions(root)$constraints))
  }
  expect_identical(rules("- Use the script:", "```sh", "# install first", "- not a rule", "```",
                         "- Never edit tests/."),
                   c("Use the script:", "Never edit tests/."))
  # A longer fence holds a shorter one, and the marks must be the same.
  expect_identical(rules("- One.", "~~~~", "~~~", "```", "# x", "~~~~", "- Two.", "## Other", "- Three."),
                   c("One.", "Two."))
  # A fence nobody closed is plain text, so nothing after it is lost.
  expect_identical(rules("- One.", "```", "- Two.", "## Other", "- Three."), c("One.", "Two."))
  # An opening mark with a backtick after it is code within a line.
  expect_identical(rules("- One.", "```x``` is code", "- Two.", "```", "# y", "```"), c("One.", "Two."))
  # A fence inside a bullet, and the lines that wrap round it.
  expect_identical(rules("- Run it", "  as shown:", "  ```sh", "  # first", "  ```", "  each time.", "- Two."),
                   c("Run it as shown: ```sh # first ``` each time.", "Two."))
})

test_that("a pattern finds its files under a root with pattern characters in its name", {
  root <- file.path(withr::local_tempdir(), "repo[1] {a}")
  dir.create(file.path(root, ".cursor", "rules"), recursive = TRUE)
  writeLines("- A rule.", file.path(root, ".cursor", "rules", "a.md"))
  ins <- hr_instructions(root, c(".cursor/rules/*", ".cursor/rules/[a].md"))
  expect_identical(ins$files$file, ".cursor/rules/a.md")
  expect_match(ins$text, "A rule.", fixed = TRUE)
})

instruction_rules_of <- function(...) harnessr:::instruction_rules(paste(c(...), collapse = "\n"))

test_that("a rules heading may have a colon, closing marks, emphasis or a number", {
  for (h in c("## Rules:", "## Rules ##", "## **Rules**", "## 2. Rules", "### 1.2 __Hard rules:__ ###",
              "# 3) *Safety*:", "## **4. Constraints**", "## Rules")) {
    expect_identical(instruction_rules_of(h, "- a", "## Other", "- b"), "a", info = h)
  }
  for (h in c("## Rules of thumb", "## Rules: a history", "## Rules#", "## Our rules")) {
    expect_identical(instruction_rules_of(h, "- a"), character(), info = h)
  }
})

test_that("a horizontal rule is not a constraint", {
  expect_identical(instruction_rules_of("## Rules", "- Never a", "* * *", "- yes,", "  it is", "- - -", " ---",
                                        "***", "  * *\t*  ", "- * is a star"),
                   c("Never a", "yes, it is", "* is a star"))
})

test_that("an instruction file with a NUL byte is refused by name", {
  root <- withr::local_tempdir()
  file <- file.path(root, "CLAUDE.md")
  writeBin(as.raw(c(0xff, 0xfe, 0x61, 0x00, 0x62, 0x00)), file)
  expect_error(hr_instructions(root), "'CLAUDE.md' is not valid UTF-8", class = "hr_bad_instructions")
  writeBin(as.raw(c(0x61, 0x00, 0x62)), file)
  expect_error(hr_instructions(root), "'CLAUDE.md' is not valid UTF-8", class = "hr_bad_instructions")
  # NUL bytes at the end only are padding, and an empty file is one.
  writeBin(as.raw(c(0x61, 0x62, 0x00, 0x00)), file)
  expect_match(hr_instructions(root)$text, "ab$")
  writeBin(raw(), file)
  expect_identical(nrow(hr_instructions(root)$files), 1L)
})

test_that("a heading underlined with = or - opens and ends a section", {
  expect_identical(instruction_rules_of("Safety", "------", "- Never delete data."), "Never delete data.")
  expect_identical(instruction_rules_of("**Hard rules:**", "===  ", "", "- a"), "a")
  expect_identical(instruction_rules_of("## Rules", "- Never push.", "", "Layout", "------", "- R/ holds the code."),
                   "Never push.")
  expect_identical(instruction_rules_of("Rules", "=====", "- a", "", "Other", "-", "- b", "", "Safety", "---", "- c"),
                   c("a", "c"))
  # The whole paragraph is the heading, and code holds none.
  expect_identical(instruction_rules_of("About", "Safety", "------", "- a"), character())
  expect_identical(instruction_rules_of("## Rules", "- a", "```", "Layout", "------", "```", "- b"), c("a", "b"))
})

test_that("a line of dashes under a bullet, a quotation or nothing stays a horizontal rule", {
  expect_identical(instruction_rules_of("## Rules", "- a", "---", "- b", "  goes on", "---", "- c", "", "---", "- d"),
                   c("a", "b goes on", "c", "d"))
  expect_identical(instruction_rules_of("## Rules", "- a", "more", "---", "- b", "", "  its second part", "---", "- c",
                                        "", "> Said", "---", "- d"), c("a", "b", "c", "d"))
  # Between the two lines of a front matter.
  expect_identical(instruction_rules_of("---", "globs: x", "---", "## Rules", "- a"), "a")
})
