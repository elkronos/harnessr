# test-fix3-agent-report.R: the report of a resumed run covers every
# segment, a report rebuilt from the folder has the run's decisions, and the
# page names the files a patch left out and the traces that are not whole.

fix3_report_html <- function(path) {
  paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

fix3_report_steps <- function(html) {
  sort(unique(regmatches(html, gregexpr("agent\\.step\\.[0-9]+", html))[[1]]))
}

# A run whose third model call fails, resumed and passed.
fix3_report_resumed <- function() {
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rd <- tempfile("ag-run-")
  c1 <- hr_script_client(list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
                              ag_turn(ag_tc("c2", "bash", command = "echo hello"))),
                         fallback = function(messages, params) stop("connection lost"))
  r1 <- suppressWarnings(ag_run(task, c1, hr_config("automated"), model = "mock-model",
                                run_dir = rd))
  c2 <- hr_script_client(list(ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0",
                                            new_text = "x + 1")), "Fixed f."))
  r2 <- suppressWarnings(ag_resume(rd, c2))
  list(first = r1, last = r2, run_dir = rd)
}

test_that("the report of a resumed run shows the requests of every segment", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- fix3_report_resumed()
  expect_identical(x$first$status, "error")
  expect_identical(x$last$status, "passed")
  expect_identical(as.integer(x$last$resumes), 1L)
  all_steps <- sprintf("agent.step.%d", seq_len(x$last$calls))
  written <- fix3_report_html(file.path(x$run_dir, "report.html"))
  expect_identical(fix3_report_steps(written), all_steps)
  expect_match(written, sprintf("<th>Model calls</th><td>%d</td>", x$last$calls), fixed = TRUE)
  # The page says which section is which segment.
  expect_match(written, "<h2>Segments of the run</h2>", fixed = TRUE)
  expect_match(written, "<td>first segment</td><td>trace.json</td><td>Trace 1</td><td>shown</td>",
               fixed = TRUE)
  expect_match(written,
               "<td>resume 1</td><td>trace-resume-1.json</td><td>Trace 2</td><td>shown</td>",
               fixed = TRUE)
  # Rebuilt from the folder, and from the result read back, it is the same.
  again <- fix3_report_html(ag_report(x$run_dir, tempfile(fileext = ".html")))
  expect_identical(fix3_report_steps(again), all_steps)
  expect_match(again, "<h2>Segments of the run</h2>", fixed = TRUE)
  read <- fix3_report_html(ag_report(ag_result(x$run_dir), tempfile(fileext = ".html")))
  expect_identical(fix3_report_steps(read), all_steps)
  # The decisions are of both segments.
  for (h in list(written, again)) {
    expect_match(h, "<h2>Decisions</h2>", fixed = TRUE)
    expect_match(h, "<th>Segment</th><th>Point</th>", fixed = TRUE)
    expect_match(h, "<tr><td>first segment</td>", fixed = TRUE)
    expect_match(h, "<tr><td>resume 1</td>", fixed = TRUE)
  }
})

test_that("a resumed run with a segment's trace gone says so and shows the rest", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- fix3_report_resumed()
  # A copy of the folder, so the run's own files are left alone.
  d <- withr::local_tempdir()
  for (f in c("result.json", "patch.diff", "trace-resume-1.json")) {
    file.copy(file.path(x$run_dir, f), file.path(d, f))
  }
  html <- fix3_report_html(ag_report(d, tempfile(fileext = ".html")))
  expect_match(html, "<td>first segment</td><td>trace.json</td><td>none</td><td>missing</td>",
               fixed = TRUE)
  expect_match(html, "<td>resume 1</td><td>trace-resume-1.json</td><td>Trace 1</td>",
               fixed = TRUE)
  expect_identical(fix3_report_steps(html), c("agent.step.4", "agent.step.5"))
})

test_that("a report rebuilt from the folder has the decisions of the run's own", {
  skip_if_not(nzchar(Sys.which("git")))
  res <- ag_toy_run(ag_fix_script())
  expect_identical(res$status, "passed")
  own <- fix3_report_html(file.path(res$run_dir, "report.html"))
  expect_match(own, "<h2>Decisions</h2>", fixed = TRUE)
  again <- fix3_report_html(ag_report(res$run_dir, tempfile(fileext = ".html")))
  expect_match(again, "<h2>Decisions</h2>", fixed = TRUE)
  read <- fix3_report_html(ag_report(ag_result(res$run_dir), tempfile(fileext = ".html")))
  expect_match(read, "<h2>Decisions</h2>", fixed = TRUE)
  # A run that was not resumed has one trace section and no segment table.
  for (h in list(own, again)) {
    expect_false(grepl("Segments of the run", h, fixed = TRUE))
    expect_false(grepl("<th>Segment</th>", h, fixed = TRUE))
  }
  section <- function(h) {
    sub("(?s).*(<h2>Decisions</h2>.*?</table>).*", "\\1", h, perl = TRUE)
  }
  expect_identical(section(again), section(own))
})

test_that("the report names files a patch left out or took in, and traces not whole", {
  d <- withr::local_tempdir()
  base <- list(run_id = "r-rows", task = "toy", status = "passed", meaning = "The tests pass.",
               stop_reason = "why", steps = 1L, calls = 1L, spent_usd = 0, rounds = list(),
               denials = 0L, applied = FALSE, resumes = 0L, final_text = "Done.", patch = "",
               run_dir = d, trace = NULL)
  plain <- fix3_report_html(ag_report(structure(base, class = "ag_result"),
                                      tempfile(fileext = ".html")))
  for (label in c("New files not in the patch", "New files in the patch",
                  "Traces missing", "Traces that stop short")) {
    expect_false(grepl(label, plain, fixed = TRUE))
  }
  # As result.json gives them back: lists of strings.
  more <- c(base, list(ignored_files = list("data/big.bin", "out<1>.log"),
                       ignored_included = list("R/gen.R"),
                       traces_missing = list("trace.json"),
                       traces_partial = list("trace-resume-1.json")))
  html <- fix3_report_html(ag_report(structure(more, class = "ag_result"),
                                     tempfile(fileext = ".html")))
  expect_match(html, paste0("<th>New files not in the patch (a .gitignore covers them)</th>",
                            "<td>data/big.bin, out&lt;1&gt;.log</td>"), fixed = TRUE)
  expect_match(html, "<th>New files in the patch that a .gitignore covers</th><td>R/gen.R</td>",
               fixed = TRUE)
  expect_match(html, "<th>Traces missing (the token counts are not known)</th><td>trace.json</td>",
               fixed = TRUE)
  expect_match(html, paste0("<th>Traces that stop short (the token counts are not known)</th>",
                            "<td>trace-resume-1.json</td>"), fixed = TRUE)
})
