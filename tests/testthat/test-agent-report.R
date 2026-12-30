# test-agent-report.R: the per-run report renders for every terminal state,
# from a live result or from a run folder, and escapes what the model wrote.

fake_result <- function(status, run_dir, trace = NULL) {
  structure(list(run_id = paste0("r-", status), task = "toy", status = status,
                 meaning = unname(harnessr:::ag_terminal_states()[status]),
                 stop_reason = "why", steps = 2L, calls = 2L, spent_usd = 0.0123,
                 rounds = list(list(round = 1L, verdict = "failed", detail = "1 failed, 0 passed.",
                                    fails = 1L, step = 2L)),
                 verdict = "failed", denials = 0L, patch_lines = 1L, applied = FALSE,
                 resumes = 0L, config_hash = "abc", sandbox = "copy", model = "mock-model",
                 final_text = "<script>alert(1)</script>", patch = "+ a <- 1 & 2\n",
                 run_dir = run_dir, trace = trace),
            class = "ag_result")
}

test_that("the report renders for every terminal state", {
  for (status in names(harnessr:::ag_terminal_states())) {
    d <- withr::local_tempdir()
    tr <- hr_trace()
    hr_trace_event(tr, "tool", name = "view", call_id = "c1", status = "ok")
    path <- ag_report(fake_result(status, d, tr))
    expect_identical(path, file.path(d, "report.html"))
    html <- paste(readLines(path, warn = FALSE), collapse = "\n")
    expect_match(html, sprintf("<h1>Agent run r-%s: %s</h1>", status, status), fixed = TRUE)
    expect_match(html, "<h2>Test rounds</h2>", fixed = TRUE)
    expect_match(html, "0.0123 US dollars", fixed = TRUE)
    # What the model wrote is shown, never run.
    expect_false(grepl("<script>alert", html, fixed = TRUE))
    expect_match(html, "&lt;script&gt;alert(1)&lt;/script&gt;", fixed = TRUE)
    expect_match(html, "+ a &lt;- 1 &amp; 2", fixed = TRUE)
    # The trace's own report follows.
    expect_match(html, "<h2>Events</h2>", fixed = TRUE)
  }
})

test_that("a result with no trace and no patch still renders", {
  d <- withr::local_tempdir()
  r <- fake_result("error", d)
  r$patch <- ""
  r$rounds <- list()
  html <- paste(readLines(ag_report(r)), collapse = "\n")
  expect_match(html, "The run left no trace.", fixed = TRUE)
  expect_match(html, "<p>No change.</p>", fixed = TRUE)
  expect_error(ag_report(list()), class = "gr_bad_setting")
})

test_that("the report can be rebuilt from a run folder", {
  skip_if_no_agent()
  res <- ag_toy_run(ag_fix_script())
  out <- tempfile(fileext = ".html")
  ag_report(res$run_dir, out)
  html <- paste(readLines(out), collapse = "\n")
  expect_match(html, "<h1>Agent run [^<]*: passed</h1>")
  expect_match(html, "Fixed f.", fixed = TRUE)
})

test_that("an unmasked report shows a patch with bytes that are not UTF-8", {
  d <- withr::local_tempdir()
  r <- fake_result("passed", d)
  r$patch <- "+# caf\xe9 <b>\n+x <- 1\n"
  r$final_text <- "caf\xe9 & co"
  for (mask in c(TRUE, FALSE)) {
    out <- ag_report(r, tempfile(fileext = ".html"), mask = mask)
    html <- paste(readLines(out, encoding = "UTF-8"), collapse = "\n")
    expect_true(validUTF8(html))
    expect_true(grepl(" &lt;b&gt;\n+x &lt;- 1", html, fixed = TRUE))
  }
  # The last of the two is the page that is not masked.
  expect_true(grepl("caf\ufffd &lt;b&gt;\n+x &lt;- 1", html, fixed = TRUE))
  expect_true(grepl("caf\ufffd &amp; co", html, fixed = TRUE))
})

test_that("small and large amounts of money are shown in plain digits", {
  d <- withr::local_tempdir()
  r <- fake_result("passed", d)
  r$spent_usd <- 0.00004
  expect_match(paste(utils::capture.output(print(r)), collapse = "\n"), ", 0.00004 US dollars spent", fixed = TRUE)
  out <- ag_report(r, file.path(d, "r.html"))
  expect_match(paste(readLines(out), collapse = "\n"), "<td>0.00004 US dollars</td>", fixed = TRUE)
  r$spent_usd <- NA_real_
  r$spent_known_usd <- 0.00002
  expect_match(paste(utils::capture.output(print(r)), collapse = "\n"), "at least 0.00002 US dollars", fixed = TRUE)
  # As before for other amounts.
  r$spent_usd <- 1.5
  expect_match(paste(utils::capture.output(print(r)), collapse = "\n"), ", 1.50 US dollars spent", fixed = TRUE)
  cal <- structure(list(experiment = data.frame(arm = "a"), spent_usd = 0.0001, dir = d,
                        proposals = data.frame()), class = "ag_calibration")
  expect_match(utils::capture.output(print(cal))[1], "1 arm(s), 0.0001 US dollars spent", fixed = TRUE)
})
