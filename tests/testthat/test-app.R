# The bundled Shiny app, inst/shiny/app.R: the folders it reads, what it
# shows when a helper fails, its trace tab and its page markup.

# The app's source in a fresh environment, with `fns` replacing functions it
# calls. shinyApp() is replaced so sourcing returns the server; the UI stays
# in the environment as `ui`.
load_app <- function(fns = list(), env = parent.frame()) {
  skip_if_not_installed("shiny")
  app <- system.file("shiny", "app.R", package = "harnessr", mustWork = TRUE)
  e <- new.env(parent = globalenv())
  e$shinyApp <- function(ui, server, ...) server
  for (nm in names(fns)) assign(nm, fns[[nm]], envir = e)
  # The app attaches shiny; leave the search path as it was found.
  if (!"package:shiny" %in% search()) {
    withr::defer(try(detach("package:shiny", character.only = TRUE), silent = TRUE),
                 envir = env)
  }
  sys.source(app, envir = e, keep.source = FALSE)
  e
}

# The folder the app falls back to: ~/Documents, else the home directory.
default_root <- function() {
  d <- file.path(path.expand("~"), "Documents")
  normalizePath(if (dir.exists(d)) d else path.expand("~"), winslash = "/", mustWork = FALSE)
}

test_that("the app reads HARNESSR_DOC_ROOTS", {
  dir <- withr::local_tempdir()
  withr::local_envvar(HARNESSR_DOC_ROOTS = dir, GPTREAD_DOC_ROOTS = NA)
  expect_no_message(e <- load_app())
  expect_identical(unname(e$ALLOWED_ROOTS), normalizePath(dir, winslash = "/"))
  expect_null(e$ROOTS_NOTICE)
})

test_that("GPTREAD_DOC_ROOTS alone is not read and a notice names the new name", {
  home <- withr::local_tempdir()
  dir.create(file.path(home, "Documents"))
  old <- withr::local_tempdir()
  withr::local_envvar(HOME = home, HARNESSR_DOC_ROOTS = NA, GPTREAD_DOC_ROOTS = old)
  expect_message(e <- load_app(), "set HARNESSR_DOC_ROOTS instead", fixed = TRUE)
  expect_identical(unname(e$ALLOWED_ROOTS), default_root())
  expect_false(normalizePath(old, winslash = "/") %in% e$ALLOWED_ROOTS)
  # One line, shown under the folder menu as well as at start-up.
  expect_length(strsplit(e$ROOTS_NOTICE, "\n", fixed = TRUE)[[1]], 1L)
  expect_match(as.character(e$ui), "GPTREAD_DOC_ROOTS is no longer read", fixed = TRUE)
})

test_that("with both names set the app uses HARNESSR_DOC_ROOTS and says nothing", {
  dir <- withr::local_tempdir()
  old <- withr::local_tempdir()
  withr::local_envvar(HARNESSR_DOC_ROOTS = dir, GPTREAD_DOC_ROOTS = old)
  expect_no_message(e <- load_app())
  expect_identical(unname(e$ALLOWED_ROOTS), normalizePath(dir, winslash = "/"))
  expect_false(grepl("no longer read", as.character(e$ui), fixed = TRUE))
})

test_that("a HARNESSR_DOC_ROOTS that names no folder stops the app", {
  home <- withr::local_tempdir()
  dir.create(file.path(home, "Documents"))
  gone <- file.path(home, "not-mounted")
  withr::local_envvar(HOME = home, HARNESSR_DOC_ROOTS = gone, GPTREAD_DOC_ROOTS = NA)
  # It served ~/Documents, without a word.
  expect_error(load_app(), "names no existing folder")
})

test_that("a missing folder among others is left out and said", {
  dir <- withr::local_tempdir()
  gone <- file.path(dir, "not-mounted")
  withr::local_envvar(HARNESSR_DOC_ROOTS = paste(dir, gone, sep = .Platform$path.sep),
                      GPTREAD_DOC_ROOTS = NA)
  expect_message(e <- load_app(), "not-mounted", fixed = TRUE)
  expect_identical(unname(e$ALLOWED_ROOTS), normalizePath(dir, winslash = "/"))
  html <- as.character(e$ui)
  expect_match(html, "1 folder(s) named in HARNESSR_DOC_ROOTS", fixed = TRUE)
  # A visitor is not shown the server's path.
  expect_false(grepl("not-mounted", html, fixed = TRUE))
})

# The inputs a fresh page sends, for one document.
set_app_inputs <- function(session, file, ...) {
  args <- utils::modifyList(list(
    api_key = "not-a-real-key", model = "gpt-4o-mini", file = file,
    clean_preset = "standard", clean_steps = NULL, ocr = "auto",
    segmenter = "paragraph", max_tokens = 1200, overlap = 0, min_tokens = 0,
    parallel = FALSE, max_cost = 2, readers = "stuff", top_k = 6,
    cite = FALSE, temperature = NA), list(...))
  do.call(session$setInputs, args)
}

# A folder with one short report, set as the app's only root, and the app
# loaded over it with `cl` for the client a typed key builds.
app_over_report <- function(cl, fns = list(), env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  writeLines(c("Revenue was 45.2 million dollars in fiscal 2024.", "",
               "Gross margin improved to 41 percent."), file.path(dir, "report.txt"))
  withr::local_envvar(HARNESSR_DOC_ROOTS = normalizePath(dir), GPTREAD_DOC_ROOTS = NA,
                      .local_envir = env)
  fns$hr_client <- function(model = NULL, api_key = NULL, ...) cl
  e <- load_app(fns, env = env)
  list(app = e, file = normalizePath(file.path(dir, "report.txt"), winslash = "/"))
}

test_that("a failing answer-notes helper is shown, not swallowed", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  # The marker for an answer, so the bubble would show the not-found wording.
  cl <- hr_mock_client(function(m, p) "NOT_IN_DOCUMENT")
  a <- app_over_report(cl, fns = list(gr_answer_notes = function(answer) {
    stop("notes helper broke")
  }))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    session$setInputs(question = "What was revenue?", go = 1)
    expect_length(history(), 1L)
    chat <- paste(unlist(output$chat), collapse = " ")
    # It fell back without a word: the bubble showed no reason at all.
    expect_match(chat, "the answer's notes could not be read: notes helper broke",
                 fixed = TRUE)
  })
})

test_that("a failing notes helper reaches the notification and a partial answer's table row", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  # Every call fails, so the answer comes back partial.
  cl <- hr_mock_client(function(m, p) stop("HTTP 401"))
  shown <- character()
  a <- app_over_report(cl, fns = list(
    gr_answer_notes = function(answer) stop("notes helper broke"),
    showNotification = function(ui, ...) {
      shown <<- c(shown, paste(as.character(ui), collapse = " "))
      invisible("id")
    }))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    session$setInputs(question = "What was revenue?", go = 1)
    expect_length(history(), 1L)
    cmp <- last_cmp()
    expect_true(isTRUE(cmp$partial[cmp$recipe == "stuff"]))
    expect_identical(cmp$partial_because[cmp$recipe == "stuff"],
                     "the answer's notes could not be read: notes helper broke")
    expect_match(output$cmp_table, "notes helper broke", fixed = TRUE)
  })
  expect_true(any(grepl("the answer's notes could not be read: notes helper broke",
                        shown, fixed = TRUE)))
})

test_that("a trace table whose helper fails shows the error in its place", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  a <- app_over_report(cl, fns = list(hr_trace_events = function(trace, ...) {
    stop("events helper broke")
  }))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    session$setInputs(question = "What was revenue?", go = 1)
    expect_match(output$trace_events, "events helper broke", fixed = TRUE)
    # The other tables still read the trace.
    expect_match(output$trace_summary, "run_id", fixed = TRUE)
    expect_match(output$trace_cost, "gpt-4o-mini", fixed = TRUE)
  })
})

test_that("the app takes its wording from gr_answer_notes()", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  cl <- hr_mock_client(function(m, p) "NOT_IN_DOCUMENT")
  seen <- 0L
  a <- app_over_report(cl, fns = list(gr_answer_notes = function(answer) {
    seen <<- seen + 1L
    harnessr::gr_answer_notes(answer)
  }))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    session$setInputs(question = "What was revenue?", go = 1)
    chat <- paste(unlist(output$chat), collapse = " ")
    expect_match(chat, "Not found in the document.", fixed = TRUE)
    expect_false(grepl("NOT_IN_DOCUMENT", chat, fixed = TRUE))
    expect_false(grepl("could not be read", chat, fixed = TRUE))
  })
  expect_gt(seen, 0L)
})

test_that("nothing under inst/ calls an internal function with harnessr:::", {
  # The source tree's inst/ when the tests run from it, as on the tests
  # workflow; else the installed copies of its folders.
  src <- testthat::test_path("..", "..", "inst")
  dirs <- if (dir.exists(src)) src else {
    d <- system.file(c("shiny", "examples", "extdata"), package = "harnessr")
    d[nzchar(d)]
  }
  files <- list.files(dirs, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  expect_true(any(basename(files) == "app.R"))
  hits <- unlist(lapply(files, function(f) {
    lines <- readLines(f, warn = FALSE)
    at <- grep("harnessr:::", lines, fixed = TRUE, useBytes = TRUE)
    if (length(at)) sprintf("%s:%d", basename(f), at)
  }))
  expect_identical(hits, NULL, label = paste(hits, collapse = ", "))
})

test_that("the trace tab shows the summary, cost and events tables and downloads a report", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  a <- app_over_report(cl)
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    # Nothing to show or download before the first answer.
    expect_null(trace_view())
    expect_error(output$dl_report, "no trace yet")
    session$setInputs(question = "What was revenue?", go = 1)
    expect_null(trace_view()$error)
    expect_s3_class(trace_view()$trace, "gr_trace")
    expect_null(output$trace_error)
    expect_match(output$trace_summary, "tokens_in", fixed = TRUE)
    expect_match(output$trace_summary, "run_id", fixed = TRUE)
    expect_match(output$trace_cost, "gpt-4o-mini", fixed = TRUE)
    expect_match(output$trace_events, "segment", fixed = TRUE)
    expect_match(output$trace_events, "preflight", fixed = TRUE)
    # The report: one HTML page from hr_trace_html(), with no prompt in it.
    report <- readLines(output$dl_report, encoding = "UTF-8", warn = FALSE)
    expect_true(any(grepl("<html lang=\"en\">", report, fixed = TRUE)))
    expect_true(any(grepl("harnessr trace run_", report, fixed = TRUE)))
    expect_false(any(grepl("What was revenue", report, fixed = TRUE)))
    # The raw JSON is a download, and it is the trace the tables read.
    json <- jsonlite::read_json(output$dl_trace)
    expect_identical(json$run_id, trace_view()$trace$run_id)
  })
})

test_that("a trace that cannot be read is shown as an error, not left blank", {
  local_registries()
  local_clean_cache()
  hr_options(verbose = FALSE)
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  a <- app_over_report(cl, fns = list(hr_trace_read = function(source) {
    stop("trace read broke")
  }))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, readers = "stuff")
    session$setInputs(question = "What was revenue?", go = 1)
    expect_length(history(), 1L)
    err <- paste(unlist(output$trace_error), collapse = " ")
    expect_match(err, "The trace could not be read: trace read broke", fixed = TRUE)
    expect_match(err, "role=\"alert\"", fixed = TRUE)
    expect_error(output$dl_report, "trace read broke")
  })
})

test_that("the page declares its language, a plain title and a named log for answers", {
  dir <- withr::local_tempdir()
  withr::local_envvar(HARNESSR_DOC_ROOTS = dir, GPTREAD_DOC_ROOTS = NA)
  e <- load_app()
  # fluidPage(lang = ) keeps the language as an attribute, which shiny writes
  # into <html lang> when it serves the page.
  expect_identical(attr(e$ui, "lang", exact = TRUE), "en")
  html <- as.character(e$ui)
  head <- as.character(htmltools::renderTags(e$ui)$head)
  expect_match(head, "<title>harnessr document questions</title>", fixed = TRUE)
  log <- regmatches(html, regexpr("<div[^>]*role=\"log\"[^>]*>", html))
  expect_length(log, 1L)
  expect_match(log, "aria-label=\"Answers\"", fixed = TRUE)
  # The answers are rendered inside the log region.
  expect_match(html, "role=\"log\" aria-label=\"Answers\">\\s*<div id=\"chat\"")
})

test_that("the app asks each model on its own provider's API", {
  local_registries()
  e <- load_app()
  expect_identical(e$api_for_model("claude-sonnet-5-5"), "messages")
  expect_null(e$api_for_model("gpt-4o-mini"))
  hr_options(api = "messages")
  expect_identical(e$api_for_model("gpt-4o-mini"), "responses")
  hr_options(api_base = "https://gw.invalid/v1")
  expect_null(e$api_for_model("claude-sonnet-5-5"))
})

test_that("the app says beside the cap when the model has no price", {
  local_registries()
  a <- app_over_report(hr_mock_client(function(m, p) "ok"))
  hr_register_model("priced-model", context_window = 1000, max_output = 100, input_usd = 1,
                    output_usd = 1)
  expect_null(a$app$no_price_note("priced-model"))
  shiny::testServer(a$app$server, {
    set_app_inputs(session, a$file, model = "some-unpriced-model")
    expect_match(paste(unlist(output$price_note), collapse = " "), "cost cap cannot stop a run", fixed = TRUE)
    set_app_inputs(session, a$file, model = "priced-model")
    expect_no_match(paste(unlist(output$price_note), collapse = " "), "cost cap")
  })
})
