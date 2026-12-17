# test-fix2-agent-report.R: the run's own section of the report masks
# key-shaped strings, as the trace's section does.

fix2_key <- "sk-abcdefghijklmnopqrstuvwxyz0123456789"

fix2_result <- function(run_dir, trace = NULL, ...) {
  r <- list(run_id = "r-mask", task = "toy", status = "passed", meaning = "The tests pass.",
            stop_reason = "why", steps = 2L, calls = 2L, spent_usd = 0.01,
            rounds = list(list(round = 1L, verdict = "passed", detail = "0 failed.",
                               fails = 0L, step = 2L)),
            verdict = "passed", denials = 0L, patch_lines = 1L, applied = FALSE,
            resumes = 0L, config_hash = "abc", sandbox = "copy", model = "mock-model",
            final_text = "Done.", patch = "+ a <- 1\n", run_dir = run_dir, trace = trace)
  more <- list(...)
  r[names(more)] <- more
  structure(r, class = "ag_result")
}

fix2_html <- function(r, ...) {
  paste(readLines(ag_report(r, ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

fix2_count <- function(pattern, text) {
  hits <- gregexpr(pattern, text, fixed = TRUE)[[1]]
  sum(hits > 0L)
}

test_that("the report of a run masks a key in the final message and the patch", {
  skip_if_not(nzchar(Sys.which("git")))
  repo <- ag_toy_fix_repo()
  script <- list(
    ag_turn(ag_tc("c1", "edit", path = "R/a.R", old_text = "x + 0",
                  new_text = paste0("x + 1 # ", fix2_key))),
    paste("Fixed f. I also saw the key", fix2_key))
  res <- ag_toy_run(script, repo = repo)
  expect_identical(res$status, "passed")
  html <- paste(readLines(file.path(res$run_dir, "report.html"), warn = FALSE), collapse = "\n")
  expect_false(grepl(fix2_key, html, fixed = TRUE))
  expect_match(html, "Fixed f. I also saw the key &lt;masked&gt;", fixed = TRUE)
  expect_match(html, "x + 1 # &lt;masked&gt;", fixed = TRUE)
  expect_match(html, "Key-shaped strings masked in this section: 2.", fixed = TRUE)
  # The patch file is the run's product and stays as written.
  patch <- paste(readLines(file.path(res$run_dir, "patch.diff"), warn = FALSE), collapse = "\n")
  expect_true(grepl(fix2_key, patch, fixed = TRUE))
  # The page is masked whatever the session's option says.
  expect_false(isTRUE(hr_options("mask_secrets")))
  again <- fix2_html(res$run_dir, path = tempfile(fileext = ".html"))
  expect_false(grepl(fix2_key, again, fixed = TRUE))
})

test_that("every free text of the run's section is masked, before it is escaped", {
  d <- withr::local_tempdir()
  r <- fix2_result(d,
    task = paste("task", fix2_key), stop_reason = paste("stop", fix2_key),
    meaning = paste("meaning", fix2_key),
    rounds = list(list(round = 1L, verdict = "failed", detail = paste("detail", fix2_key),
                       fails = 1L, step = 2L)),
    final_text = paste0("a&", fix2_key, "<b>"),
    patch = paste0("+ k <- \"", fix2_key, "\"\n"),
    assumptions = c("plain", paste("assume", fix2_key)),
    questions = list(paste("ask", fix2_key)),
    own_tests = paste0("tests/", fix2_key, ".R"), new_tests = TRUE,
    settings_changed = data.frame(setting = "x.y", value = paste("v", fix2_key),
                                  reference = "1", stringsAsFactors = FALSE),
    decisions = list(list(point = "p", choice = "c", reason = paste("r", fix2_key),
                          config_key = "k")))
  html <- fix2_html(r)
  expect_false(grepl(fix2_key, html, fixed = TRUE))
  expect_match(html, "a&amp;&lt;masked&gt;&lt;b&gt;", fixed = TRUE)
  expect_match(html, "Key-shaped strings masked in this section: 11.", fixed = TRUE)
  expect_identical(fix2_count("&lt;masked&gt;", html), 11L)
  # The table keeps its shape.
  expect_match(html, "<td>x.y</td><td>v &lt;masked&gt;</td><td>1</td>", fixed = TRUE)
  expect_match(html, "<li>plain</li>", fixed = TRUE)
})

test_that("a report with nothing to mask says so and shows the text as it is", {
  d <- withr::local_tempdir()
  r <- fix2_result(d, final_text = "Line one\n\ttab \"q\" \\ café <x> & y",
                   patch = "+ a <- 1 & 2\n")
  html <- fix2_html(r)
  expect_match(html, "Key-shaped strings masked in this section: 0.", fixed = TRUE)
  expect_match(html, "patch.diff and result.json in the run folder are not masked", fixed = TRUE)
  expect_match(html, "<pre>Line one\n\ttab &quot;q&quot; \\ café &lt;x&gt; &amp; y</pre>",
               fixed = TRUE)
  expect_match(html, "+ a &lt;- 1 &amp; 2", fixed = TRUE)
})

test_that("mask = FALSE keeps the run's section as it is", {
  d <- withr::local_tempdir()
  r <- fix2_result(d, final_text = paste("key", fix2_key))
  html <- fix2_html(r, mask = FALSE)
  expect_match(html, paste("<pre>key", fix2_key), fixed = TRUE)
  expect_false(grepl("Key-shaped strings masked in this section", html, fixed = TRUE))
  expect_error(ag_report(r, mask = NA), class = "gr_bad_setting")
  expect_error(ag_report(r, mask = "yes"), class = "gr_bad_setting")
})

test_that("masking leaves the session's option and the result as they were", {
  d <- withr::local_tempdir()
  r <- fix2_result(d, final_text = paste("key", fix2_key))
  for (was in c(FALSE, TRUE)) {
    old <- hr_options(mask_secrets = was)
    ag_report(r)
    expect_identical(isTRUE(hr_options("mask_secrets")), was)
    hr_options(old)
  }
  expect_identical(r$final_text, paste("key", fix2_key))
})

test_that("the masker keeps order, empty strings and NA, and counts", {
  x <- c("plain", "", NA, paste("a", fix2_key, "and", fix2_key), "Bearer abcdefghijklmnopqrstuvwxyz",
         "1", "TRUE", "null", " lead ")
  m <- harnessr:::ag_report_mask(x)
  expect_identical(m$text, c("plain", "", NA, "a <masked> and <masked>", "Bearer <masked>",
                             "1", "TRUE", "null", " lead "))
  expect_identical(m$n, 3L)
  expect_identical(harnessr:::ag_report_mask(character(0)), list(text = character(0), n = 0L))
})

test_that("a text with a byte that is not UTF-8 is still masked", {
  d <- withr::local_tempdir()
  r <- fix2_result(d, final_text = paste0("bad \xff byte ", fix2_key))
  html <- fix2_html(r)
  expect_false(grepl(fix2_key, html, fixed = TRUE))
  expect_match(html, "byte &lt;masked&gt;", fixed = TRUE)
})

test_that("a text that cannot be masked is not shown", {
  d <- withr::local_tempdir()
  r <- fix2_result(d, final_text = paste("key", fix2_key))
  testthat::local_mocked_bindings(
    hr_trace_save = function(...) stop("disk full"), .package = "harnessr")
  html <- fix2_html(r)
  expect_false(grepl(fix2_key, html, fixed = TRUE))
  expect_match(html, "&lt;not shown: this text could not be masked&gt;", fixed = TRUE)
  expect_match(html, "not counted", fixed = TRUE)
})
