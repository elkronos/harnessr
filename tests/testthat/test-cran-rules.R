# test-cran-rules.R: what CRAN asks of help pages and notes that R CMD check
# does not look for.

rd_pages <- function() {
  db <- tryCatch(tools::Rd_db("harnessr"), error = function(e) list())
  if (!length(db)) skip("the help pages are not installed")
  db
}
rd_tag <- function(x) attr(x, "Rd_tag") %||% ""
rd_text <- function(x) paste(unlist(x), collapse = "")
# Every part of a page with one of `tags`, however deep.
rd_find <- function(x, tags) {
  if (rd_tag(x) %in% tags) return(list(x))
  if (!is.list(x)) return(list())
  unlist(lapply(x, rd_find, tags = tags), recursive = FALSE)
}
# An address that leads to a study.
has_address <- function(x) grepl("doi[:.}{]|https?://", x)

test_that("an example that does not run says why, and none is switched off unseen", {
  for (page in names(db <- rd_pages())) {
    for (block in rd_find(db[[page]], c("\\dontrun", "\\donttest"))) {
      expect_match(trimws(rd_text(block)), "^# (Not run|Slow): ", label = page)
    }
    hidden <- vapply(rd_find(db[[page]], "\\dontshow"), rd_text, "")
    expect_false(any(grepl("if (FALSE)", hidden, fixed = TRUE)), label = page)
  }
})

test_that("every reference on a help page has an address", {
  n <- 0L
  for (page in names(db <- rd_pages())) {
    refs <- rd_find(db[[page]], "\\references")
    if (!length(refs)) next
    # As source text, so the tags that make an address are still in it.
    flat <- paste(as.character(structure(refs, class = "Rd")), collapse = "")
    for (p in strsplit(flat, "\n[ \t]*\n")[[1]]) {
      if (!grepl("[(](19|20)[0-9]{2}[)]", p)) next
      n <- n + 1L
      expect_true(has_address(p), label = paste(page, substr(p, 1, 60)))
    }
  }
  expect_gt(n, 40L)
})

test_that("the page of a published method cites its study", {
  db <- rd_pages()
  cites <- c(hr_report = "Tango", hr_report = "Ward", hr_report = "Efron", hr_report = "Holm",
             hr_mdd = "Tango", hr_drift_check = "Obuchowski", hr_monitor = "Newcombe",
             hr_prop_ci = "Clopper", hr_agreement = "Gwet", hr_judge_validate = "Krippendorff",
             hr_ppi = "Angelopoulos", hr_alt_test = "Calderon", hr_calibrate_signal = "Murphy",
             hr_error_correlation = "Kim", gr_seg_pk = "Pevzner", gr_segment_spec = "Hearst",
             gr_read_spec = "Robertson", gr_claims = "Schandelmaier",
             gr_search_recall = "Sampson", gr_stop_test = "Callaghan")
  for (i in seq_along(cites)) {
    page <- db[[paste0(names(cites)[i], ".Rd")]]
    refs <- paste(vapply(rd_find(page, "\\references"), rd_text, ""), collapse = " ")
    expect_match(refs, cites[[i]], fixed = TRUE, label = names(cites)[i])
  }
})

test_that("a study named in NEWS has an address", {
  news <- system.file("NEWS.md", package = "harnessr")
  skip_if(!nzchar(news), "NEWS.md is not installed")
  paras <- strsplit(paste(readLines(news, encoding = "UTF-8"), collapse = "\n"), "\n[ \t]*\n")[[1]]
  paras <- unlist(strsplit(paras, "\n(?=\\* )", perl = TRUE))
  # An author and a year, as "Hearst 1997", "Kim et al. 2025" or "Dror (2025".
  study <- "([A-Z][a-z]+|et\\s+al[.])\\s+[(]?(19|20)[0-9]{2}\\b"
  # Months, and the invented authors of examples.
  other <- paste0("\\b(January|February|March|April|May|June|July|August|September|October|",
                  "November|December|Since|In|Use|The|Smith|Smyth|Garcia|Okafor|Jones|Lee|Jun|Report|",
                  "Week|Revenue|Sales|FY)\\s+[(]?(19|20)[0-9]{2}\\b")
  named <- grepl(study, gsub(other, "", paras, perl = TRUE), perl = TRUE)
  expect_gt(sum(named), 8L)
  bad <- paras[named & !has_address(paras)]
  expect_identical(substr(bad, 1, 160), character(0))
})

test_that("an agent run asks where to write, and writes nowhere else", {
  skip_if_no_agent()
  home <- withr::local_tempdir()
  withr::local_envvar(R_USER_DATA_DIR = home)
  repo <- ag_toy_fix_repo()
  task <- ag_task(repo, "Make f add one.", test = "testthat")
  cl <- hr_script_client(ag_fix_script())
  expect_error(ag_run(task, cl, hr_config("automated"), model = "mock-model"),
               "Give `run_dir`", class = "gr_bad_setting")
  expect_length(cl$calls(), 0L)
  file <- withr::local_tempfile(fileext = ".json")
  jsonlite::write_json(list(repo = repo, prompt = "Make f add one.", offline = TRUE), file,
                       auto_unbox = TRUE)
  expect_error(ag_run_file(file), "needs `run_dir`", class = "gr_bad_setting")
  expect_length(list.files(home, recursive = TRUE), 0L)
})

test_that("some columns of an experiment print as a table, the whole as a summary", {
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 0.5, stop_reason = "done")
  }
  ex <- hr_experiment(list(a = list(x = 1)), list(t = list(id = "t", cluster = "t")), runner,
                      withr::local_tempdir(), seeds = 1)
  expect_output(print(ex), "1 run(s), 1 of 1 scored solved (100%), 0.5 US dollars", fixed = TRUE)
  out <- paste(capture.output(print(ex[, c("arm", "correct")])), collapse = "\n")
  expect_match(out, "arm correct", fixed = TRUE)
  expect_no_match(out, "unknown cost", fixed = TRUE)
})

test_that("the tests CRAN runs reach every exported function and fit its time limit", {
  listed <- grep("^test-", readLines(test_path("..", "cran-tests.txt")), value = TRUE)
  expect_identical(anyDuplicated(listed), 0L)
  expect_identical(setdiff(listed, list.files(test_path("."))), character(0))
  # Split line by line. Extracting every match from a single multibyte
  # string repeatedly counts characters from the start of the suite.
  text <- unlist(lapply(test_path(listed), readLines, warn = FALSE, encoding = "UTF-8"))
  words <- unique(unlist(strsplit(text, "[^A-Za-z0-9._]+", perl = TRUE), use.names = FALSE))
  expect_identical(setdiff(getNamespaceExports("harnessr"), words), character(0))
  # In a checkout, the recorded durations too: seconds on GitHub's machines.
  times <- test_path("..", "..", "dev", "ci", "test-times.csv")
  skip_if(!file.exists(times), "the recorded durations are not in the package")
  t <- utils::read.csv(times)
  # A file with no recorded time counts at the median, as test-groups.R takes it.
  took <- t$seconds[match(listed, t$file)]
  took[is.na(took)] <- stats::median(t$seconds)
  expect_lt(sum(took), 300)
})

test_that("run-tests.sh runs every test unless --cran asks for CRAN's files", {
  skip_on_cran()
  skip_on_os("windows")
  sh <- test_path("..", "..", "run-tests.sh")
  skip_if(!file.exists(sh), "run-tests.sh is not in the package")
  skip_if(!nzchar(Sys.which("bash")), "bash is not available")
  root <- normalizePath(dirname(sh))
  tmp <- withr::local_tempdir()
  # Stand-ins for R and Rscript, which say what they were asked to run.
  writeLines(c("#!/bin/sh", 'case "$*" in', '  *"CMD build"*) touch x_1.tar.gz ;;',
               '  *"CMD check"*) echo "RAN check NOT_CRAN=[${NOT_CRAN-unset}]" ;;', "esac"),
             file.path(tmp, "R"))
  writeLines(c("#!/bin/sh", 'case "$*" in',
               '  *test_dir*) echo "RAN tests NOT_CRAN=[${NOT_CRAN-unset}]"',
               sprintf('    printf "%%s" "$2" > "%s" ;;', file.path(tmp, "code.R")),
               "  *pandoc_available*) exit 0 ;;",
               sprintf('  *) exec "%s" "$@" ;;', file.path(R.home("bin"), "Rscript")), "esac"),
             file.path(tmp, "Rscript"))
  Sys.chmod(file.path(tmp, c("R", "Rscript")), "755")
  script <- file.path(tmp, "run.sh")
  writeLines(gsub("/tmp/harnessr-install.log", file.path(tmp, "log"), readLines(sh), fixed = TRUE),
             script)
  ran <- function(...) {
    out <- withr::with_dir(root, withr::with_envvar(
      c(NOT_CRAN = NA, R_LIBS_USER = file.path(tmp, "lib"),
        R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep)),
      withr::with_path(tmp, suppressWarnings(
        system2("bash", c(shQuote(script), "--no-install", ...), stdout = TRUE, stderr = TRUE)))))
    sub("^RAN ", "", grep("^RAN ", out, value = TRUE))
  }
  # The files the test_dir() call the script wrote would take.
  files <- function() {
    code <- as.list(parse(file.path(tmp, "code.R")))
    # What it works out before the call, and never the call.
    before <- !cumsum(vapply(code, function(e) "test_dir" %in% all.names(e), NA))
    env <- new.env(parent = globalenv())
    for (e in code[before & vapply(code, function(e) "only" %in% all.names(e), NA)]) eval(e, env)
    all <- list.files(test_path("."), pattern = "^test-.*[.]R$")
    if (is.null(env$only)) return(all)
    all[grepl(env$only, sub("[.]R$", "", sub("^test-", "", all)))]
  }
  every <- list.files(test_path("."), pattern = "^test-.*[.]R$")
  listed <- grep("^test-", readLines(test_path("..", "cran-tests.txt")), value = TRUE)
  expect_identical(ran(), "tests NOT_CRAN=[true]")
  expect_setequal(files(), every)
  expect_identical(ran("--cran"), "tests NOT_CRAN=[false]")
  expect_setequal(files(), listed)
  # tests/testthat.R chooses the files of a check by NOT_CRAN.
  expect_identical(ran("--check"), "check NOT_CRAN=[true]")
  expect_identical(ran("--check", "--cran"), "check NOT_CRAN=[false]")
})

test_that("a configuration's options can be set and put back", {
  opts <- hr_config_options(hr_config("automated"))
  expect_true(opts$mask_secrets && opts$secret_guard)
  before <- hr_options()
  old <- hr_options(opts)
  hr_options(old)
  expect_identical(hr_options(), before)
})
