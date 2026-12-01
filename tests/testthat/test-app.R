# The bundled Shiny app, inst/shiny/app.R: the folders it reads, what it
# shows when a helper fails, its trace tab and its page markup.

# The app's source in a fresh environment, with `fns` replacing functions it
# calls. shinyApp() is replaced so sourcing returns the server; the UI stays
# in the environment as `ui`.
load_app <- function(fns = list(), env = parent.frame()) {
  skip_if_not_installed("shiny")
  app <- system.file("shiny", "app.R", package = "harnessr")
  skip_if(!nzchar(app), "the Shiny app is not available")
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
