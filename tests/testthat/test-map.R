# test-map.R: the website's map of harnessr (vignettes/articles/map.Rmd) and
# the table that says what it shows (map.csv). Both are left out of the built
# package, so these tests read the source tree and skip when it is absent.

map_source <- function(...) {
  f <- testthat::test_path("..", "..", ...)
  if (file.exists(f)) normalizePath(f) else NULL
}

map_rows <- function() {
  f <- map_source("vignettes", "articles", "map.csv")
  if (is.null(f)) return(NULL)
  utils::read.csv(f, stringsAsFactors = FALSE, na.strings = character(0))
}

# The headings of a guide, without any explicit id.
map_headings <- function(guide) {
  lines <- readLines(map_source("vignettes", paste0(guide, ".Rmd")), warn = FALSE,
                     encoding = "UTF-8")
  heads <- sub("^#{2,3}\\s+", "", grep("^#{2,3}\\s", lines, value = TRUE))
  trimws(sub("\\s*\\{#[^}]+\\}\\s*$", "", heads))
}

test_that("every row of the map names an exported function once, in its own layer", {
  map <- map_rows()
  skip_if(is.null(map), "the package source tree is not available")
  expect_named(map, c("layer", "group", "fn", "guide", "section"))
  expect_gt(nrow(map), 30L)
  expect_false(anyDuplicated(map$fn) > 0L, info = paste(map$fn[duplicated(map$fn)], collapse = ", "))
  missing <- setdiff(map$fn, getNamespaceExports("harnessr"))
  expect(length(missing) == 0L, paste("not exported:", paste(missing, collapse = ", ")))
  # The three layers, each function in the layer its prefix says.
  expect_setequal(unique(map$layer), c("Core", "Documents", "Coding agent"))
  prefix <- c(Core = "hr_", Documents = "gr_", `Coding agent` = "ag_")
  own <- startsWith(map$fn, prefix[map$layer]) | map$fn == "answer_document"
  expect(all(own), paste("in another layer:", paste(map$fn[!own], collapse = ", ")))
  # A map, not an index: it stays a small share of the exports.
  expect_lt(nrow(map), length(getNamespaceExports("harnessr")) / 3)
  # Each has one help page.
  db <- tools::Rd_db("harnessr")
  aliases <- unlist(lapply(db, function(rd) {
    vapply(Filter(function(p) identical(attr(p, "Rd_tag"), "\\alias"), rd),
           function(p) paste(unlist(p), collapse = ""), character(1))
  }))
  expect_true(all(map$fn %in% aliases))
})

test_that("every row of the map links to a guide and a section that exist", {
  map <- map_rows()
  skip_if(is.null(map), "the package source tree is not available")
  for (g in unique(map$guide)) {
    expect_false(is.null(map_source("vignettes", paste0(g, ".Rmd"))), info = g)
  }
  for (i in which(nzchar(map$section))) {
    expect(map$section[i] %in% map_headings(map$guide[i]),
           sprintf("%s: the %s guide has no heading '%s'", map$fn[i], map$guide[i], map$section[i]))
  }
})

test_that("the map is a page of the site only, and the README points to it", {
  ignore <- map_source(".Rbuildignore")
  skip_if(is.null(ignore), "the package source tree is not available")
  expect_true("^vignettes/articles$" %in% readLines(ignore, warn = FALSE))
  readme <- paste(readLines(map_source("README.md"), warn = FALSE), collapse = "\n")
  expect_match(readme, "https://elkronos.github.io/harnessr/articles/map.html", fixed = TRUE)
})

test_that("the map page builds: a box and a panel for every row, and nothing remote", {
  rmd <- map_source("vignettes", "articles", "map.Rmd")
  skip_if(is.null(rmd), "the package source tree is not available")
  skip_if_not_installed("rmarkdown")
  skip_if_not_installed("xml2")
  skip_if_not(rmarkdown::pandoc_available(), "pandoc is not available")
  skip_on_cran()
  map <- map_rows()
  # Knit a copy beside copies of the guides it reads the headings of.
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "articles"))
  file.copy(list.files(dirname(dirname(rmd)), pattern = "[.]Rmd$", full.names = TRUE), dir)
  file.copy(c(rmd, file.path(dirname(rmd), "map.csv")), file.path(dir, "articles"))
  out <- rmarkdown::render(file.path(dir, "articles", "map.Rmd"), output_format = "html_fragment",
                           quiet = TRUE)
  doc <- xml2::read_html(out, encoding = "UTF-8")
  boxes <- xml2::xml_attr(xml2::xml_find_all(doc, "//a[@class='map-box']"), "href")
  panels <- xml2::xml_attr(xml2::xml_find_all(doc, "//article[@class='map-panel']"), "id")
  expect_identical(boxes, paste0("#fn-", map$fn))
  expect_identical(panels, paste0("fn-", map$fn))
  # Every panel has its two links, to pages of this site only.
  links <- xml2::xml_attr(xml2::xml_find_all(doc, "//p[@class='map-links']/a"), "href")
  expect_length(links, 2L * nrow(map))
  all_links <- xml2::xml_attr(xml2::xml_find_all(doc, "//a"), "href")
  expect_false(any(grepl("^(https?:)?//", all_links)))
  expect_true(all(grepl("^[.][.]/reference/[A-Za-z0-9_.-]+[.]html$", links[c(TRUE, FALSE)])))
  expect_true(all(grepl("^[a-z-]+[.]html(#[A-Za-z0-9_.-]+)?$", links[c(FALSE, TRUE)])))
  # The arguments shown are the function's own.
  args <- xml2::xml_text(xml2::xml_find_all(
    doc, "//article[@id='fn-hr_cache_client']//table//tbody/tr/td[1]"))
  expect_identical(args, names(formals(hr_cache_client)))
  # No script loads anything: the one script is inline.
  expect_length(xml2::xml_find_all(doc, "//script[@src]|//img|//iframe|//link"), 0L)
})
