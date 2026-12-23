# The guides cover every run setting and every automatic option. vignettes/ is
# not in an installed package, so these tests run from the source tree.

guides_dir <- function() {
  dir <- test_path("..", "..", "vignettes")
  skip_if_not(file.exists(file.path(dir, "automate.Rmd")),
              "the package source tree is not available")
  dir
}

guide_text <- function(file) paste(readLines(file, warn = FALSE, encoding = "UTF-8"), collapse = "\n")

test_that("every run setting is described in a guide besides the reference", {
  files <- list.files(guides_dir(), pattern = "[.]Rmd$", full.names = TRUE)
  text <- vapply(files[basename(files) != "settings.Rmd"], guide_text, "")
  keys <- names(hr_config("automated")$values)
  found <- vapply(keys, function(k) any(grepl(k, text, fixed = TRUE)), NA)
  expect_identical(keys[!found], character(0))
})

test_that("the automation guide names every option as the code has it", {
  text <- guide_text(file.path(guides_dir(), "automate.Rmd"))
  has <- function(what) expect_true(grepl(what, text, fixed = TRUE), label = what)
  options <- list(
    list(ag_run, "deliver", "branch"),
    list(gr_screen, "unclear", c("redraw", "second_model")),
    list(gr_screen, "stop_rule", "act"),
    list(gr_outline, "choice", "most_distinct"),
    list(gr_synthesise, "revision_check", "judge"))
  for (o in options) {
    choices <- eval(formals(o[[1]])[[o[[2]]]])
    expect_true(all(o[[3]] %in% choices), label = o[[2]])
    # Off until someone asks for it.
    expect_false(choices[[1]] %in% o[[3]], label = paste(o[[2]], "is on by default"))
    for (value in o[[3]]) has(sprintf("%s = \"%s\"", o[[2]], value))
  }
  expect_null(eval(formals(ag_run)$approve_rules))
  expect_null(eval(formals(hr_signoff)$rule))
  expect_identical(hr_config("automated")$values$loop.auto_resume, 0L)
  for (what in c("approve_rules = ", "loop.auto_resume", "hr_signoff(rule = )")) has(what)
})
