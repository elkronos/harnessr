# The guide to how the coding agent works names only what exists, and shows
# every diagram made for it. vignettes/ and man/figures are not in an installed
# package, so these tests run from the source tree.

internals_root <- function() {
  root <- test_path("..", "..")
  skip_if_not(file.exists(file.path(root, "vignettes", "agent-internals.Rmd")) &&
                file.exists(file.path(root, "dev", "build-diagrams.R")),
              "the package source tree is not available")
  root
}

internals_text <- function() {
  readLines(file.path(internals_root(), "vignettes", "agent-internals.Rmd"), warn = FALSE,
            encoding = "UTF-8")
}

internals_diagrams <- c("agent-run", "agent-prepare", "agent-tool-call", "agent-context",
                        "agent-gate", "agent-finish", "agent-resume")

in_backticks <- function(x) {
  gsub("`", "", unlist(regmatches(x, gregexpr("`[^`]+`", x))), fixed = TRUE)
}

test_that("every function, setting, guide and file the guide names exists", {
  txt <- internals_text()
  root <- internals_root()
  code <- in_backticks(txt)
  fns <- unique(sub("[(].*$", "", grep("^(hr|ag|gr)_[a-z_]+[(]", code, value = TRUE)))
  expect_gt(length(fns), 10)
  expect_setequal(setdiff(fns, getNamespaceExports("harnessr")), character(0))
  # In the prose, and as the names given to settings_table().
  key <- paste0("^(safety|instructions|verifier|prompts|budget|guards|loop|tools|context|",
                "repair|scratch)[.][a-z_]+$")
  quoted <- unlist(regmatches(txt, gregexpr("(?<=^  \")[a-z_.]+(?=\" = )", txt, perl = TRUE)))
  keys <- unique(c(grep(key, code, value = TRUE), grep(key, quoted, value = TRUE)))
  expect_gt(length(keys), 30)
  expect_setequal(setdiff(keys, names(hr_config("automated")$values)), character(0))
  guides <- unique(unlist(regmatches(txt, gregexpr("(?<=vignette\\(\")[a-z-]+", txt, perl = TRUE))))
  expect_true(all(file.exists(file.path(root, "vignettes", paste0(guides, ".Rmd")))))
  files <- grep("^(agent|core)-[a-z-]+[.]R$", code, value = TRUE)
  expect_gt(length(files), 8)
  expect_true(all(file.exists(file.path(root, "R", files))))
})

test_that("each stage's diagram is shown once, described by its own text", {
  txt <- internals_text()
  for (d in c("agent-loop", internals_diagrams)) {
    at <- which(txt == sprintf('knitr::include_graphics("../man/figures/%s.svg")', d))
    expect_length(at, 1)
    header <- txt[at - 1L]
    for (part in c("echo = FALSE", "purl = FALSE", sprintf('fig.alt = alt("%s")', d))) {
      expect_match(header, part, fixed = TRUE, info = d)
    }
    svg <- paste(readLines(file.path(internals_root(), "man", "figures", paste0(d, ".svg")),
                           warn = FALSE), collapse = " ")
    expect_gt(nchar(sub("</desc>.*$", "", sub("^.*?<desc[^>]*>", "", svg, perl = TRUE))), 100)
  }
})

test_that("the links inside the guide go to its own headings", {
  txt <- internals_text()
  to <- unique(unlist(regmatches(txt, gregexpr("(?<=\\]\\(#)[a-z-]+", txt, perl = TRUE))))
  at <- unlist(regmatches(txt, gregexpr("(?<=\\{#)[a-z-]+(?=\\}$)", txt, perl = TRUE)))
  expect_gt(length(to), 3)
  expect_setequal(setdiff(to, at), character(0))
})
