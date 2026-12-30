# test-contract-files.R: CONTRACT.md and NOTES-primitives.md match the code.
#
# Both files are at the repository root and are not part of the built
# package, so these tests run from the source tree (run-tests.sh, the tests
# workflow) and skip under R CMD check.

root_file <- function(name) {
  path <- test_path("..", "..", name)
  skip_if_not(file.exists(path), sprintf("%s is not in an installed package", name))
  readLines(path, warn = FALSE, encoding = "UTF-8")
}

test_that("CONTRACT.md names the version hr_contract_version() returns", {
  txt <- root_file("CONTRACT.md")
  line <- grep("^\\*\\*Current version: [0-9]+[.][0-9]+\\*\\*$", txt, value = TRUE)
  expect_length(line, 1L)
  expect_identical(sub("^\\*\\*Current version: ([0-9.]+)\\*\\*$", "\\1", line),
                   harnessr:::hr_contract_version())
  # The changelog has an entry for the current version.
  expect_true(any(grepl(sprintf("^### %s ", harnessr:::hr_contract_version()), txt)))
})

test_that("CONTRACT.md names the signal contract version calibrations keep", {
  txt <- paste(root_file("CONTRACT.md"), collapse = "\n")
  expect_match(txt, sprintf("at \\*\\*%s\\*\\*", harnessr:::.hr_signal_contract))
  expect_match(txt, ".hr_signal_contract", fixed = TRUE)
})

test_that("NOTES-primitives.md lists every exported hr_ and ag_ function, and only those", {
  txt <- root_file("NOTES-primitives.md")
  rows <- grep("^\\| `(hr|ag)_[A-Za-z0-9_.]+\\(\\)` \\|", txt, value = TRUE)
  listed <- sub("^\\| `([A-Za-z0-9_.]+)\\(\\)`.*$", "\\1", rows)
  exported <- grep("^(hr|ag)_", getNamespaceExports("harnessr"), value = TRUE)
  expect_identical(anyDuplicated(listed), 0L)
  missing <- setdiff(exported, listed)
  extra <- setdiff(listed, exported)
  expect(length(missing) == 0,
         sprintf("Exported but not in NOTES-primitives.md: %s. Name a caller for each.",
                 paste(missing, collapse = ", ")))
  expect(length(extra) == 0,
         sprintf("In NOTES-primitives.md but not exported: %s.", paste(extra, collapse = ", ")))
})

test_that("a NOTES-primitives.md row names test files that use the function", {
  txt <- root_file("NOTES-primitives.md")
  wrong <- unlist(lapply(grep("^\\| `[A-Za-z0-9_.]+\\(\\)` \\|", txt, value = TRUE), function(row) {
    fn <- sub("^\\| `([A-Za-z0-9_.]+)\\(\\)`.*$", "\\1", row)
    caller <- strsplit(row, "|", fixed = TRUE)[[1]][3]
    files <- regmatches(caller, gregexpr("test-[A-Za-z0-9_.-]+[.]R", caller))[[1]]
    uses <- vapply(files, function(f) {
      file.exists(test_path(f)) &&
        any(grepl(paste0("\\b", fn, "\\b"), readLines(test_path(f), warn = FALSE), perl = TRUE))
    }, logical(1))
    if (!all(uses)) paste(fn, "in", files[!uses])
  }))
  expect_identical(as.character(wrong), character(0))
})

test_that("every export is on a help page the reference index lists", {
  index <- unique(trimws(sub("^ *- ", "", root_file("_pkgdown.yml"))))
  pages <- lapply(list.files(test_path("..", "..", "man"), pattern = "[.]Rd$", full.names = TRUE),
                  function(p) sub("^\\\\alias\\{(.*)\\}$", "\\1",
                                  grep("^\\\\alias", readLines(p, warn = FALSE), value = TRUE)))
  listed <- unlist(Filter(function(a) any(a %in% index), pages))
  expect_identical(sort(setdiff(getNamespaceExports("harnessr"), listed)), character(0))
})

test_that("CONTRACT.md and the configuration guide name what the code has", {
  contract <- paste(root_file("CONTRACT.md"), collapse = "\n")
  for (nm in hr_modules("context_strategy")$name) {
    expect_match(contract, paste0("`", nm, "`"), fixed = TRUE)
  }
  guide <- root_file(file.path("vignettes", "configuration.Rmd"))
  schema <- harnessr:::config_schema()
  named <- function(lines) {
    hits <- unlist(regmatches(lines, gregexpr("`[a-z_]+[.][a-z_]+`", lines)))
    sort(unique(intersect(gsub("`", "", hits), names(schema))))
  }
  at <- grep("^- `\"locked\"`", guide)
  end <- grep("^- `\"llm_within_bounds\"`", guide)
  locked <- names(schema)[vapply(schema, function(p) identical(p$who, "locked"), logical(1))]
  expect_identical(named(guide[at:(end - 1L)]), sort(locked))
  at <- grep("^tighten-only settings:", guide)
  end <- grep("^Under `\"laptop\"` you may set", guide)
  tight <- names(schema)[!vapply(schema, function(p) is.null(p$tighten_only), logical(1))]
  expect_identical(named(guide[at:end]), sort(tight))
})

test_that("NOTES-primitives.md says a chain takes a coding step in a benchmark only", {
  rows <- grep("^\\| `ag_[a-z_]+\\(\\)` \\|.*`hr_chain\\(\\)`", root_file("NOTES-primitives.md"), value = TRUE)
  expect_true(any(startsWith(rows, "| `ag_step()` |")))
  expect_identical(grep("`hr_chain()` in a benchmark", rows, fixed = TRUE, value = TRUE), rows)
})
