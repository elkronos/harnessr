# test-registry-snapshot.R: the module registries show what they showed when
# fixtures/registry/listings.rds was recorded.
#
# A change to how modules are registered or listed must keep each gr_*()
# listing's columns, column types, row order and row names (the extractor
# listing is named by extractor), with only the contract 0.2 columns
# `version` and `contract` appended after them, the `registered` stamps of the built-in
# cleaners and extractors, and the code an ingestion would run, whose hash is
# part of the ingest cache key. The machinery is in helper-listings.R. When a
# change is intended, rerun `Rscript dev/record-listings.R` from the repository
# root and say why in the commit message.

listings_now <- local({
  cache <- NULL
  function() {
    if (is.null(cache)) cache <<- listings_snapshot()
    cache
  }
})

listings_was <- function() readRDS(listings_path())

# Descriptions reworded on purpose since the recording, by listing and row
# name. Only the text shown changed: the name, stage, scope, default and row
# order of each row are still held to the recording. `page_numbers` now drops
# a "12." line only at the top or bottom of a page the caller knows, and
# `headers_footers` without pages takes edge lines only from blocks of two or
# more lines (cleaner_opts$header_no_pages), so the old text described what
# the steps no longer do. The `retrieve` reader embeds every chunk, so its cost
# does grow with the document, and no measurement says that `proposition` is
# best for anything. Empty this list when listings.rds is next recorded.
listings_reworded <- list(
  gr_cleaners = c(
    page_numbers = paste0(
      "Drop decorated page-number lines ('Page 4', '- 12 -', '[12]', and '12.' ",
      "at the top or bottom of a known page unless the line before runs on ",
      "into it); bare numbers are kept"),
    headers_footers = paste0(
      "Drop running heads and feet: short lines repeated at the top or bottom ",
      "of many pages, or at the edge of blocks of two or more lines where ",
      "pages are not known (cleaner_opts$header_no_pages)")),
  gr_readers = c(
    retrieve = paste(
      "Embed, rank by cosine similarity, answer from the top k. One answer request,",
      "whose size does not grow with the document; every chunk is embedded.")),
  gr_segmenters = c(
    proposition = "Rewrite into standalone factual statements. Expensive; made for dense factual text."))

test_that("the snapshot covers every listing and every built-in cleaner and extractor", {
  was <- listings_was()
  expect_setequal(names(was$listing), listings_functions)
  expect_setequal(names(was$ingest), names(listings_ingest_cases()))
  expect_gt(length(was$stamps$cleaners), 0L)
  expect_gt(length(was$stamps$extractors), 0L)
})

for (f in listings_functions) {
  local({
    f <- f
    test_that(sprintf("%s() keeps its columns, types, row order and row names", f), {
      was <- listings_was()$listing[[f]]
      now <- listings_now()$listing[[f]]
      # Contract 0.2 appends `version` and `contract`, last; the leading
      # columns are the recorded ones. The recording may predate contract 0.2
      # or include the two columns, so they are set aside on both sides.
      added <- c("version", "contract")
      kept <- which(!was$names %in% added)
      lead <- seq_along(kept)
      expect_identical(now$class, was$class)
      expect_identical(now$names, c(was$names[kept], added))
      expect_identical(now$types[lead], was$types[kept])
      expect_identical(unname(now$types[-lead]), c("character", "character"))
      expect_identical(now$rownames, was$rownames)
      recorded <- was$data
      for (row in names(listings_reworded[[f]])) {
        at <- which(recorded$name == row)
        expect_length(at, 1L)
        # The recording must differ here, or the entry above is stale.
        expect_false(identical(recorded$description[at], listings_reworded[[f]][[row]]))
        recorded$description[at] <- listings_reworded[[f]][[row]]
      }
      expect_identical(now$data[, was$names[was$names %in% names(now$data)], drop = FALSE],
                       recorded)
    })
  })
}

test_that("the extractor listing is named by extractor", {
  expect_identical(rownames(gr_extractors())[1:3], c("txt", "md", "html"))
})

test_that("the built-in cleaners and extractors keep their registration stamps", {
  was <- listings_was()$stamps
  now <- listings_now()$stamps
  expect_identical(now$cleaners, was$cleaners)
  expect_identical(now$extractors, was$extractors)
})

test_that("the code an ingestion would run keys the ingest cache as it did", {
  was <- listings_was()$ingest
  now <- listings_now()$ingest
  for (nm in names(was)) {
    # The functions, the stage and scope of each cleaner and the stamps, with
    # each function named by what it is registered as.
    expect_identical(now[[nm]]$named, was[[nm]]$named, info = nm)
    # The key's hash, with each unnamed environment's address left out (it
    # differs between sessions). It takes in each function's deparsed code,
    # which another version of R may print differently; where this R deparses
    # the code as the recording R did, the hash must be the same.
    if (identical(now[[nm]]$fn_text, was[[nm]]$fn_text)) {
      expect_identical(now[[nm]]$hash, was[[nm]]$hash, info = nm)
    }
  }
})
