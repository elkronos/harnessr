# A numbered heading from an extractor that does not say which blocks are
# headings.

test_that("a numbered heading is printed once when no block is marked a heading", {
  local_registries()
  body <- "Pain fell by a third in the treated arm."
  seg <- function(text, section, ...) {
    out <- data.frame(text = c(text, body), section = section, ..., stringsAsFactors = FALSE)
    gr_register_extractor("fix5_ext", "fix5x", function(path, opts) out)
    f <- withr::local_tempfile(fileext = ".fix5x")
    writeLines("x", f)
    suppressMessages(gr_segment(gr_ingest(f, cache = FALSE), "structural"))$chunks$text
  }
  once <- function(section) paste0("## ", section, "\n\n", body)
  twice <- function(text, section) paste0("## ", section, "\n\n", text, "\n\n", body)
  expect_identical(seg("1. Methods", "Methods"), once("Methods"))
  expect_identical(seg("3.2 Results", "Results"), once("Results"))
  expect_identical(seg("Results", "3.2 Results"), once("3.2 Results"))
  expect_identical(seg("Results", "Results"), once("Results"))
  # A year or another number is text the label does not hold.
  expect_identical(seg("2022 Results", "2023 Results"), twice("2022 Results", "2023 Results"))
  expect_identical(seg("2022 Results", "Results"), twice("2022 Results", "Results"))
  # An extractor that marks headings is taken at its word.
  expect_identical(seg("3.2 Results", "Results", kind = c("heading", "body")), once("Results"))
  marked <- seg(c("Methods", "1. Methods"), "Methods", kind = c("heading", "body", "body"))
  expect_identical(marked, twice("1. Methods", "Methods"))
})
