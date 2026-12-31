# The help pages name guides and their sections, and the guides hold code that is
# shown and not run. vignettes/ and man/ are not in an installed package, so these
# tests read the source tree and skip when it is absent.

links_source <- function(...) {
  dir <- test_path("..", "..")
  skip_if_not(file.exists(file.path(dir, "vignettes", "articles.Rmd")) &&
                file.exists(file.path(dir, "man", "hr_call.Rd")),
              "the package source tree is not available")
  file.path(dir, ...)
}

links_lines <- function(file) readLines(file, warn = FALSE, encoding = "UTF-8")

# Whether each line of a guide is in a fenced block, its fences included.
links_fenced <- function(lines) {
  fence <- grepl("^\\s*```", lines)
  fence | cumsum(fence) %% 2 == 1
}

# The headings of a guide as a reader sees them: no code marks and no explicit id.
links_headings <- function(lines) {
  heads <- grep("^#{1,4}\\s", lines[!links_fenced(lines)], value = TRUE)
  gsub("`", "", trimws(sub("\\s*\\{#[^}]+\\}\\s*$", "", sub("^#+\\s+", "", heads))), fixed = TRUE)
}

# The text of a help page on one line, without its markup.
links_page_text <- function(file) {
  rd <- tools::parse_Rd(file, encoding = "UTF-8", warningCalls = FALSE)
  gsub("\\s+", " ", paste(unlist(rd), collapse = ""))
}

links_match <- function(text, pattern) {
  hits <- regmatches(text, gregexpr(pattern, text, perl = TRUE))[[1]]
  lapply(hits, function(h) regmatches(h, regexec(pattern, h, perl = TRUE))[[1]][-1])
}

# The guides, and the guide and section pairs, that a help page's text names.
links_named <- function(text) {
  guide <- "vignette\\(\"([^\"]+)\"\\)"
  after <- links_match(text, paste0(guide, ",? (?:section|in|under|lists under|describes under) \"([^\"]+)\""))
  before <- links_match(text, paste0("\"([^\"]+)\" in ", guide))
  list(guides = unique(vapply(links_match(text, guide), `[[`, "", 1L)),
       sections = unique(c(after, lapply(before, rev))))
}

test_that("each guide and each section a help page names exists", {
  guides <- list.files(links_source("vignettes"), pattern = "[.]Rmd$", full.names = TRUE)
  heads <- lapply(guides, function(f) links_headings(links_lines(f)))
  names(heads) <- sub("[.]Rmd$", "", basename(guides))
  wrong <- character(0)
  seen <- 0L
  for (page in list.files(links_source("man"), pattern = "[.]Rd$", full.names = TRUE)) {
    named <- links_named(links_page_text(page))
    for (g in setdiff(named$guides, names(heads))) {
      wrong <- c(wrong, sprintf("%s: no guide %s", basename(page), g))
    }
    for (s in named$sections) {
      seen <- seen + 1L
      if (s[[1]] %in% names(heads) && !s[[2]] %in% heads[[s[[1]]]]) {
        wrong <- c(wrong, sprintf("%s: no section \"%s\" in %s", basename(page), s[[2]], s[[1]]))
      }
    }
  }
  # Fails when the pattern no longer reads how the pages name a section.
  expect_gt(seen, 200L)
  expect_identical(wrong, character(0))
})

test_that("a help page's See also names one section of a guide at most", {
  several <- character(0)
  for (page in list.files(links_source("man"), pattern = "[.]Rd$", full.names = TRUE)) {
    rd <- tools::parse_Rd(page, encoding = "UTF-8", warningCalls = FALSE)
    tags <- vapply(rd, function(x) attr(x, "Rd_tag"), "")
    also <- gsub("\\s+", " ", paste(unlist(rd[tags == "\\seealso"]), collapse = ""))
    if (length(links_named(also)$sections) > 1L) several <- c(several, basename(page))
  }
  expect_identical(several, character(0))
})

# The code of a guide's blocks that knitting does not run: `eval` set to anything but
# TRUE, or a block marked as R without being a chunk.
links_not_run <- function(lines) {
  at <- grep("^\\s*```", lines)
  if (!length(at)) return(list())
  opens <- at[c(TRUE, FALSE)]
  closes <- at[c(FALSE, TRUE)]
  shown <- grepl("^\\s*```\\s*(r|R)\\s*$", lines[opens]) |
    (grepl("^\\s*```\\{r", lines[opens]) &
       grepl("\\beval\\s*=\\s*(?!TRUE\\b)", lines[opens], perl = TRUE))
  Map(function(from, to) list(line = from, code = lines[seq_len(to - from - 1L) + from]),
      opens[shown], closes[shown])
}

# Every call in a piece of code whose function is named directly or as pkg::name.
links_calls <- function(e) {
  if (is.call(e)) {
    f <- e[[1]]
    ours <- is.call(f) && identical(f[[1]], quote(`::`)) && identical(f[[2]], quote(harnessr))
    here <- if (ours) as.character(f[[3]]) else if (is.name(f)) as.character(f)
    own <- if (length(here)) list(list(fn = here, args = names(e)[-1], ours = ours))
  } else if (is.pairlist(e) || is.expression(e)) {
    own <- NULL
  } else {
    return(list())
  }
  parts <- as.list(e)
  # An argument left empty, as in x[1, ], is not looked at.
  empty <- vapply(parts, function(p) identical(p, quote(expr = )), NA)
  c(own, unlist(lapply(parts[!empty], links_calls), recursive = FALSE))
}

# What is wrong with a call, or NULL. `made` names the functions the guide defines.
links_call_fault <- function(call, exported, made) {
  known <- call$fn %in% exported
  if (!known) {
    if (call$ours || (grepl("^(hr|gr|ag)_", call$fn) && !call$fn %in% made)) return("is not exported")
    return(NULL)
  }
  f <- get(call$fn, envir = asNamespace("harnessr"))
  given <- call$args[nzchar(call$args)]
  takes <- names(formals(f))
  dots <- match("...", takes)
  # An argument before `...` may be shortened; one after it may not.
  short <- if (is.na(dots)) takes else takes[seq_len(dots - 1L)]
  bad <- given[!(given %in% takes | !is.na(pmatch(given, short, duplicates.ok = TRUE)))]
  # Names that go through `...` are free, except where they are settings.
  if (!is.na(dots)) {
    settings <- switch(call$fn, hr_config = names(hr_config("automated")$values),
                       hr_options = names(hr_options()))
    bad <- if (is.null(settings)) character(0) else setdiff(bad, settings)
  }
  if (length(bad)) paste("has no argument", paste(bad, collapse = ", "))
}

test_that("code a guide shows and does not run calls functions and arguments that exist", {
  exported <- getNamespaceExports("harnessr")
  wrong <- character(0)
  seen <- 0L
  dirs <- links_source("vignettes")
  for (file in list.files(dirs, pattern = "[.]Rmd$", full.names = TRUE, recursive = TRUE)) {
    lines <- links_lines(file)
    made <- regmatches(lines, regexpr("^\\s*[A-Za-z][A-Za-z0-9._]*(?=\\s*(<-|=)\\s*function)", lines, perl = TRUE))
    for (block in links_not_run(lines)) {
      # Code for the package as it was once called shows the old names on purpose.
      if (any(grepl("library(readgpt)", block$code, fixed = TRUE))) next
      where <- sprintf("%s:%d", basename(file), block$line)
      code <- tryCatch(parse(text = block$code, keep.source = FALSE), error = function(e) NULL)
      if (is.null(code)) {
        wrong <- c(wrong, paste(where, "cannot be parsed"))
        next
      }
      for (call in links_calls(code)) {
        seen <- seen + call$fn %in% exported
        fault <- links_call_fault(call, exported, trimws(made))
        if (!is.null(fault)) wrong <- c(wrong, sprintf("%s: %s() %s", where, call$fn, fault))
      }
    }
  }
  expect_gt(seen, 20L)
  expect_identical(wrong, character(0))
})

test_that("the check of shown code finds a wrong name and a wrong argument", {
  faults <- function(code) {
    out <- lapply(links_calls(parse(text = code)), links_call_fault,
                  exported = getNamespaceExports("harnessr"), made = "hr_mine")
    unlist(out)
  }
  expect_identical(faults("x <- hr_mine(a = 1); y[1, ]; hr_call(cl, 'Hi', model = 'm')"), NULL)
  expect_identical(faults("hr_cal(cl)"), "is not exported")
  expect_identical(faults("f(harnessr::nope())"), "is not exported")
  expect_identical(faults("hr_store_get(s, i, colour = 1)"), "has no argument colour")
  expect_identical(faults("hr_config('laptop', budget.max_usd = 1, budget.max_euro = 1)"),
                   "has no argument budget.max_euro")
  expect_length(links_not_run(c("```{r}", "a", "```", "```{r, eval = FALSE}", "b", "```")), 1L)
})
