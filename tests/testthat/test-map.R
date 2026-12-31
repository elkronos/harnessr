# test-map.R: the website's map of harnessr (vignettes/articles/map.Rmd), the
# table of the functions it shows (map.csv), and the goals of "What you can
# build" with their code (build.csv, build.R). All are left out of the built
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

# The built page, knitted once for this file beside copies of the guides it
# reads the headings of.
map_built <- new.env(parent = emptyenv())
map_page <- function() {
  if (is.null(map_built$html)) {
    from <- map_source("vignettes", "articles")
    dir <- withr::local_tempdir()
    dir.create(file.path(dir, "articles"))
    file.copy(list.files(dirname(from), pattern = "[.]Rmd$", full.names = TRUE), dir)
    file.copy(file.path(from, c("map.Rmd", "map.csv", "build.csv", "build.R")),
              file.path(dir, "articles"))
    out <- rmarkdown::render(file.path(dir, "articles", "map.Rmd"), output_format = "html_fragment",
                             quiet = TRUE)
    map_built$html <- paste(readLines(out, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  }
  xml2::read_html(map_built$html, encoding = "UTF-8")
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
  doc <- map_page()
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

build_rows <- function() {
  f <- map_source("vignettes", "articles", "build.csv")
  if (is.null(f)) return(NULL)
  utils::read.csv(f, stringsAsFactors = FALSE, na.strings = character(0))
}

# The labelled pieces of build.R, each as one string.
build_pieces <- function() {
  lines <- readLines(map_source("vignettes", "articles", "build.R"), warn = FALSE, encoding = "UTF-8")
  at <- grep("^## ---- ", lines)
  to <- c(at[-1] - 1L, length(lines))
  text <- vapply(seq_along(at), function(i) {
    sub("\n+$", "", paste(lines[seq(at[i] + 1L, to[i])], collapse = "\n"))
  }, character(1))
  stats::setNames(text, sub("^## ---- ", "", lines[at]))
}

# Run a goal with its stand-in and return what its own function returned.
build_run <- function(goal, code = build_pieces()[[paste0("goal-", goal)]]) {
  env <- new.env(parent = globalenv())
  eval(parse(text = code), env)
  eval(parse(text = build_pieces()[[paste0("run-", goal)]]), env)
  env[[c(document = "answer", check = "sorted", folder = "table", agent = "result",
         compare = "bench")[[goal]]]]
}

# The code with another value for one argument.
build_with <- function(code, argument, value) {
  pattern <- paste0(argument, " = \"[^\"]*\"")
  stopifnot(lengths(regmatches(code, gregexpr(pattern, code))) == 1L)
  sub(pattern, sprintf("%s = \"%s\"", argument, value), code)
}

build_agent_can_run <- function() {
  nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
}

test_that("build.csv names exported functions, known kinds and sections that exist", {
  build <- build_rows()
  skip_if(is.null(build), "the package source tree is not available")
  expect_named(build, c("goal", "position", "step", "fn", "kind", "argument", "guide", "section"))
  expect_identical(unique(build$goal), c("document", "check", "folder", "agent", "compare"))
  expect_setequal(names(build_pieces()), c(outer(c("goal-", "run-"), unique(build$goal), paste0)))
  expect_identical(setdiff(build$fn[nzchar(build$fn)], getNamespaceExports("harnessr")), character(0))
  expect_identical(setdiff(build$kind[nzchar(build$kind)], hr_modules()$kind), character(0))
  for (g in unique(build$guide)) {
    expect_false(is.null(map_source("vignettes", paste0(g, ".Rmd"))), info = g)
  }
  for (i in which(nzchar(build$section))) {
    expect(build$section[i] %in% map_headings(build$guide[i]),
           sprintf("the %s guide has no heading '%s'", build$guide[i], build$section[i]))
  }
  # Each box names a function its goal's code calls.
  for (i in which(nzchar(build$fn))) {
    code <- paste(build_pieces()[paste0(c("goal-", "run-"), build$goal[i])], collapse = "\n")
    expect(build$fn[i] %in% all.names(parse(text = code)),
           sprintf("the code of '%s' does not call %s()", build$goal[i], build$fn[i]))
  }
})

test_that("the code of each goal runs offline and returns what the goal promises", {
  skip_if(is.null(build_rows()), "the package source tree is not available")
  skip_on_cran()
  old <- hr_options(verbose = FALSE)
  withr::defer(hr_options(old))
  answer <- build_run("document")
  expect_s3_class(answer, "gr_answer")
  expect_false(answer$partial)
  sorted <- build_run("check")
  expect_identical(sorted$text, "delivery")
  expect_true(sorted$ok)
  table <- build_run("folder")
  expect_identical(table$document, c("north.txt", "south.txt"))
  expect_equal(table$revenue, c(45.2, 51.8))
  bench <- build_run("compare")
  expect_s3_class(bench, "hr_bench")
  expect_length(unique(bench$arm), 2L)
  skip_if_not(build_agent_can_run(), "git is not available")
  expect_identical(build_run("agent")$status, "passed")
})

test_that("the page prints the code of build.R and offers the choices that run in it", {
  rmd <- map_source("vignettes", "articles", "map.Rmd")
  skip_if(is.null(rmd), "the package source tree is not available")
  skip_if_not_installed("rmarkdown")
  skip_if_not_installed("xml2")
  skip_if_not(rmarkdown::pandoc_available(), "pandoc is not available")
  skip_on_cran()
  build <- build_rows()
  # As a reader without JavaScript has it: nothing below comes from the script.
  doc <- map_page()
  xml2::xml_remove(xml2::xml_find_all(doc, "//script"))
  goals <- unique(build$goal)
  expect_identical(xml2::xml_attr(xml2::xml_find_all(doc, "//a[@class='build-goal']"), "href"),
                   paste0("#build-", goals))
  expect_identical(xml2::xml_attr(xml2::xml_find_all(doc, "//article[@class='build-panel']"), "id"),
                   paste0("build-", goals))
  # pkgdown highlights a <pre> anew and drops the marks the menus write to, and
  # leaves one of the class "downlit" as it is.
  marked <- xml2::xml_find_all(doc, "//pre[.//mark[@data-build-slot]]")
  expect_gt(length(marked), 0L)
  expect_identical(unique(xml2::xml_attr(marked, "class")), "downlit")
  for (g in goals) {
    shown <- xml2::xml_text(xml2::xml_find_all(
      doc, sprintf("//article[@id='build-%s']//div[@class='build-code']/pre", g)))
    expect_identical(shown, unname(build_pieces()[paste0(c("goal-", "run-"), g)]), info = g)
    # The last box leads to the comparison of chains, or for the agent to experiments.
    last <- xml2::xml_attr(xml2::xml_find_all(
      doc, sprintf("//article[@id='build-%s']/ol/li[last()][contains(@class, 'build-next')]//a", g)), "href")
    expect_identical(last, switch(g, compare = character(0), agent = "experiments.html#agent-runner",
                                  "#build-compare"), info = g)
  }
  old <- hr_options(verbose = FALSE)
  withr::defer(hr_options(old))
  for (i in which(nzchar(build$argument))) {
    row <- build[i, ]
    if (row$goal == "agent" && !build_agent_can_run()) next
    code <- build_pieces()[[paste0("goal-", row$goal)]]
    names <- hr_modules(row$kind)$name
    ran <- vapply(names, function(v) {
      tryCatch({
        suppressWarnings(build_run(row$goal, build_with(code, row$argument, v)))
        TRUE
      }, error = function(e) FALSE)
    }, logical(1))
    offered <- xml2::xml_attr(xml2::xml_find_all(doc, sprintf(
      "//div[@data-build-choice='%s.%s']//li[@data-build-value]", row$goal, row$step)), "data-build-value")
    expect_identical(offered, names[ran], info = row$kind)
    # What does not run is still on the page, with the reason.
    all_items <- xml2::xml_find_all(doc, sprintf("//div[@data-build-choice='%s.%s']//li", row$goal, row$step))
    expect_length(all_items, length(names))
  }
})

test_that("the site builder can look for the files of every guide from another folder", {
  articles <- map_source("vignettes", "articles")
  skip_if(is.null(articles), "the package source tree is not available")
  skip_if_not_installed("rmarkdown")
  skip_if_not(rmarkdown::pandoc_available(), "pandoc is not available")
  skip_on_cran()
  # pkgdown asks this of each page, and knitr then runs any read_chunk() there
  # from the folder the build was started in. A copy, since it writes beside the page.
  dir <- withr::local_tempdir()
  file.copy(map_source("vignettes"), dir, recursive = TRUE)
  guides <- list.files(file.path(dir, "vignettes"), "[.]Rmd$", recursive = TRUE, full.names = TRUE)
  expect_gt(length(guides), 30L)
  withr::local_dir(withr::local_tempdir())
  for (g in guides) {
    found <- tryCatch(utils::capture.output(rmarkdown::find_external_resources(g)),
                      error = conditionMessage, warning = conditionMessage)
    expect_true(is.character(found) && !any(grepl("cannot open|connection", found)), info = basename(g))
  }
})

test_that("closing a panel of the map leaves the reader in place", {
  skip_if_not_installed("xml2")
  page <- map_page()
  script <- paste(xml2::xml_text(xml2::xml_find_all(page, "//script")), collapse = "\n")
  # A panel shuts by an address that names nothing, since a browser scrolls to
  # an element that the address does name.
  shut <- regmatches(script, gregexpr("(go\\(|location\\.hash = )\"#[^\"]+\"", script))[[1]]
  ids <- sub(".*\"#([^\"]+)\"", "\\1", shut)
  expect_gt(length(ids), 1L)
  expect_false(any(ids %in% xml2::xml_attr(xml2::xml_find_all(page, "//*[@id]"), "id")))
})
