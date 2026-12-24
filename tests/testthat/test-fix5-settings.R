# Fixes in settings and in choices between equals:
# - hr_config() (R/core-run-config.R) given a value with a class;
# - hr_profile_choose() (R/core-run-profiles.R) and hr_error_correlation()
#   (R/core-bench-errcorr.R) on a tie, in any locale;
# - the document menu of the app (inst/shiny/app.R).

fx5_glue <- function(x) structure(x, class = c("glue", "character"))

# The one value `f` gives under each collation this machine has.
fx5_in_locales <- function(f) {
  old <- Sys.getlocale("LC_COLLATE")
  withr::defer(Sys.setlocale("LC_COLLATE", old))
  got <- list()
  for (l in c("C", "en_US.UTF-8", "English_United States.utf8")) {
    if (nzchar(suppressWarnings(Sys.setlocale("LC_COLLATE", l)))) got <- c(got, list(f()))
  }
  unique(unlist(got))
}

test_that("a classed string, flag or number means the plain value", {
  local_registries()
  same <- function(classed, plain) {
    a <- do.call(hr_config, c("laptop", classed))
    b <- do.call(hr_config, c("laptop", plain))
    expect_identical(a$values, b$values)
    expect_identical(hr_config_hash(a), hr_config_hash(b))
    expect_output(print(a))
  }
  same(list(model.actor = fx5_glue("m1")), list(model.actor = "m1"))
  same(list(tools.omit = structure(c(a = "x", b = "y"), class = c("fs_path", "character"))),
       list(tools.omit = c("x", "y")))
  same(list(controller.rules = list("*" = fx5_glue("p"))), list(controller.rules = list("*" = "p")))
  same(list(controller.rules = structure(c("*" = "p"), class = "x")),
       list(controller.rules = list("*" = "p")))
  same(list(budget.max_calls = structure(7, class = "count")), list(budget.max_calls = 7))
})

test_that("classes and names are dropped at any depth, and only from plain values", {
  plain <- function(v) harnessr:::config_plain_values(list(x = v))$x
  expect_identical(plain(list(a = list(b = list(fx5_glue("p"), c(k = 1))))),
                   list(a = list(b = list("p", 1))))
  day <- as.Date("2026-01-02")
  expect_identical(plain(day), day)
  expect_identical(plain(I("p")), I("p"))
  expect_identical(plain(factor("p")), factor("p"))
  expect_null(plain(NULL))
  expect_error(hr_config("laptop", model.actor = factor("m1")), class = "gr_bad_setting")
})

test_that("profiles equal in all else are chosen in one order in every locale", {
  local_registries()
  names <- c("Zeta", "alpha", "_b", "B", "\u00e9lan")
  for (n in names) {
    hr_register_profile(n, list(tools.output_tokens = 500), objective = "cost",
                        evidence = list(quality_loss = 0.01))
  }
  withr::defer(for (n in names) hr_unregister_profile(n))
  pick <- function() hr_profile_choose("m", "t", "cost", 0.05)
  expect_identical(fx5_in_locales(pick), "B")
  # A smaller loss still comes before the name.
  hr_register_profile("zz", list(tools.output_tokens = 500), objective = "cost",
                      evidence = list(quality_loss = 0.001))
  withr::defer(hr_unregister_profile("zz"))
  expect_identical(pick(), "zz")
})

test_that("equally frequent wrong answers are settled in one order in every locale", {
  bench <- expand.grid(run = 1:4, item = paste0("q", 1:6), arm = c("A", "B"),
                       stringsAsFactors = FALSE)
  bench$correct <- FALSE
  bench$outcome <- ifelse(bench$arm == "A" & bench$run > 2, "zed", "\u00e9lan")
  class(bench) <- c("hr_bench", "data.frame")
  same <- function() suppressWarnings(hr_error_correlation(bench, n_strata = 1))$pairs$same_wrong
  # "zed" is first by its bytes, so arm A said "zed" and B never did.
  expect_identical(as.numeric(fx5_in_locales(same)), 0)
  # Without a tie the most frequent answer counts, as before.
  bench$outcome[bench$arm == "A" & bench$run == 3] <- "\u00e9lan"
  expect_identical(as.numeric(fx5_in_locales(same)), 6)
})

test_that("the menu tells files of one name apart and leaves the others as they were", {
  skip_if_not_installed("shiny")
  root <- withr::local_tempdir()
  long <- strrep("n", 60)
  paths <- c("a/r.txt", "b/r.txt", "only.txt", paste0(long, "1.txt"), paste0(long, "2.txt"))
  for (d in c("a", "b")) dir.create(file.path(root, d))
  for (p in paths) writeLines("Revenue was 45.2 million dollars.", file.path(root, p))
  withr::local_envvar(HARNESSR_DOC_ROOTS = root)
  e <- new.env(parent = globalenv())
  e$shinyApp <- function(ui, server, ...) server
  if (!"package:shiny" %in% search()) {
    withr::defer(try(detach("package:shiny", character.only = TRUE), silent = TRUE))
  }
  sys.source(system.file("shiny", "app.R", package = "harnessr", mustWork = TRUE), envir = e,
             keep.source = FALSE)
  files <- e$list_documents(e$ALLOWED_ROOTS[[1]])
  labels <- e$file_labels(files, e$ALLOWED_ROOTS[[1]])
  expect_setequal(labels, paths)
  expect_identical(labels, substring(files, nchar(e$ALLOWED_ROOTS[[1]]) + 2L))
  expect_identical(e$file_labels("/docs/sub/x.txt", "/docs"), "x.txt")
  expect_identical(e$file_labels(c("/a/x.txt", "/b/x.txt"), "/"), c("a/x.txt", "b/x.txt"))
  shiny::testServer(e$server, {
    session$setInputs(root = basename(e$ALLOWED_ROOTS[[1]]))
    menu <- paste(unlist(output$file_ui), collapse = " ")
    expect_match(menu, ">a/r.txt<", fixed = TRUE)
    expect_match(menu, ">b/r.txt<", fixed = TRUE)
    expect_match(menu, ">only.txt<", fixed = TRUE)
  })
})
