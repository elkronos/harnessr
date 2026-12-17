# test-fix3-core-improve-findings.R: hr_findings() refuses a runs table it
# cannot review, and reads columns by their exact names.

fix3_findings_runs <- function() {
  data.frame(arm = rep(c("a", "b"), each = 4), task = rep(c("t1", "t2"), 4),
             seed = rep(c(1L, 1L, 2L, 2L), 2),
             correct = c(TRUE, FALSE, TRUE, TRUE, FALSE, FALSE, TRUE, FALSE),
             stringsAsFactors = FALSE)
}

test_that("a runs table with no rows is refused with a reason", {
  runs <- fix3_findings_runs()
  expect_error(hr_findings(runs[0, ]), "no runs", class = "gr_bad_setting")
  runs$status <- "passed"
  expect_error(hr_findings(runs[0, ]), "no runs", class = "gr_bad_setting")
})

test_that("a `correct` column that is not TRUE, FALSE or NA is refused", {
  runs <- fix3_findings_runs()
  bad <- runs
  bad$correct <- ifelse(runs$correct, "yes", "no")
  err <- expect_error(hr_findings(bad), "`correct`", class = "gr_bad_setting")
  expect_match(conditionMessage(err), "yes", fixed = TRUE)
  bad$correct <- 2
  expect_error(hr_findings(bad), "`correct`", class = "gr_bad_setting")
  bad$correct <- I(as.list(runs$correct))
  expect_error(hr_findings(bad), "`correct`", class = "gr_bad_setting")
})

test_that("`correct` as 0 and 1, as text or as a factor reads like a logical", {
  runs <- fix3_findings_runs()
  want <- hr_findings(runs)
  num <- runs
  num$correct <- as.numeric(runs$correct)
  expect_identical(hr_findings(num), want)
  txt <- runs
  txt$correct <- as.character(runs$correct)
  expect_identical(hr_findings(txt), want)
  fac <- runs
  fac$correct <- factor(tolower(as.character(runs$correct)))
  expect_identical(hr_findings(fac), want)
  some <- runs
  some$correct <- c("TRUE", "", NA, "TRUE", "FALSE", "NA", " true ", "F")
  f <- hr_findings(some)
  expect_identical(f$arms$scored, c(2L, 3L))
  expect_identical(f$arms$passed, c(2L, 1L))
})

test_that("a column whose name starts like another is not read in its place", {
  runs <- fix3_findings_runs()
  want <- hr_findings(runs)
  near <- runs
  near$status_code <- "error"
  near$spent_usd_cap <- 5
  near$tags_seen <- "hard"
  near$failure_kind_raw <- "wrong"
  f <- hr_findings(near)
  expect_identical(f$arms$errors, c(0L, 0L))
  expect_identical(f, want)
})

test_that("hr_gate() refuses the same tables with the same reasons", {
  p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1, cost_test = FALSE),
                  change = list(prompt = "short"), hypothesis = "As good.", search_tasks = "s1",
                  max_usd = 50)
  tasks <- paste0("h", 1:60)
  runs <- data.frame(arm = rep(c("long", "short"), each = 60), task = rep(tasks, 2),
                     correct = TRUE, status = "passed", spent_usd = 0.01,
                     stringsAsFactors = FALSE)
  want <- hr_gate(p, runs)
  expect_identical(want$verdict, "pass")
  expect_error(hr_gate(p, runs[0, ]), "no runs", class = "gr_bad_setting")
  bad <- runs
  bad$correct <- "yes"
  expect_error(hr_gate(p, bad), "`correct`", class = "gr_bad_setting")
  num <- runs
  num$correct <- 1
  expect_identical(hr_gate(p, num)$verdict, "pass")
  expect_identical(hr_gate(p, num)$tasks, want$tasks)
})
