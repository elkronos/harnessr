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

test_that("the report of a run shows its settings in plain digits, and the saved text stays", {
  skip_if_no_agent()
  for (usd in c(100000, 0.00005)) {
    told <- format(usd, scientific = FALSE)
    saved <- format(usd)
    res <- ag_toy_run(ag_fix_script(), config = hr_config("automated", budget.max_usd = usd))
    withr::defer(unlink(res$run_dir, recursive = TRUE, expand = FALSE))
    changed <- res$settings_changed
    # The trace keeps the text it always held.
    kept <- Filter(function(s) identical(s$detail$key, "budget.max_usd"), res$trace$steps)
    expect_identical(kept[[1]]$detail$value, saved)
    expect_identical(changed$value[changed$setting == "budget.max_usd"], saved)
    # From the live result, and from the folder alone.
    for (x in list(res, res$run_dir)) {
      html <- paste(readLines(ag_report(x, withr::local_tempfile(fileext = ".html")), warn = FALSE), collapse = "\n")
      expect_match(html, sprintf("<td>budget.max_usd</td><td>%s</td>", told), fixed = TRUE)
      # The setting is in the trace's section of the run's setup too.
      expect_match(html, sprintf("budget.max_usd = %s<", told), fixed = TRUE)
      expect_match(html, sprintf("budget.max_usd = %s (config)<", told), fixed = TRUE)
      expect_false(grepl(sprintf("%s[ <]", saved), html))
      expect_false(grepl("[0-9]e[+]0[0-9]", html))
    }
  }
})

test_that("only a number by itself is put in plain digits", {
  plain <- function(x) {
    out <- harnessr:::ag_plain_digits(x)
    expect_identical(harnessr:::plain_digits(x), out)
    out
  }
  expect_identical(plain(c("1e+05", "0.25,1.5e-05", "a=1 1e+05, b=-2e+06", NA, "", "none")),
                   c("100000", "0.25,0.000015", "a=1 100000, b=-2000000", NA, "", "none"))
  same <- c("gpt-1e+05", "v1e+05", "1e+05x", "1e+05.txt", "1e5", "m_1e-05", "1e+308", "1e-20")
  expect_identical(plain(same), same)
  withr::local_options(OutDec = ",", scipen = -9)
  expect_identical(plain("1.5e-05"), "0.000015")
})

test_that("a calibration, a swarm arm and an edits arm print their settings in plain digits", {
  cal <- structure(list(experiment = data.frame(arm = "a"), spent_usd = 0.1, dir = "d", proposals = data.frame(
    setting = "budget.max_usd", current = "5e-05", proposed = "1e+05", change = TRUE, label = "x",
    selected_from = 1L)), class = "ag_calibration")
  expect_match(paste(utils::capture.output(print(cal)), collapse = "\n"), "0.00005 -> 100000", fixed = TRUE)
  cfg <- hr_config("automated", budget.max_usd = 1e5, budget.max_calls = 1e5)
  for (arm in list(ag_edits_arm(cfg), ag_swarm_arm(cfg, ag_swarm_planner()))) {
    expect_match(paste(utils::capture.output(print(arm)), collapse = "\n"),
                 "held to 100000 US dollars and 100000 calls", fixed = TRUE)
  }
})
