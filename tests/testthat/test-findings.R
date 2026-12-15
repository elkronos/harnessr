# test-findings.R: hr_findings() reviews an experiment read-only.

toy_experiment <- function(dir) {
  tasks <- list(t1 = list(answer = 2), t2 = list(answer = 3), t3 = list(answer = 4),
                t4 = list(answer = 99))
  arms <- list(plain = list(bonus = 0), flaky = list(bonus = 1))
  runner <- function(arm, task, seed, run_dir) {
    if (task$answer == 99) return(list(correct = FALSE, spent_usd = 0.02, status = "failed",
                                       failure_kind = "wrong"))
    guess <- task$answer + arm$bonus * (seed %% 2)
    list(correct = guess == task$answer, spent_usd = 0.01 * (1 + arm$bonus),
         failure_kind = if (guess == task$answer) NA_character_ else "wrong")
  }
  quiet(hr_experiment(arms, tasks, runner, dir = dir, seeds = 1:2))
}

snapshot <- function(dir) {
  f <- list.files(dir, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  stats::setNames(tools::md5sum(f), f)
}

test_that("findings describe each arm with its numbers", {
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE))
  exp <- toy_experiment(dir)
  f <- hr_findings(exp)
  expect_s3_class(f, "hr_findings")
  plain <- f$arms[f$arms$arm == "plain", ]
  flaky <- f$arms[f$arms$arm == "flaky", ]
  expect_identical(plain$scored, 8L)
  expect_identical(plain$passed, 6L)
  expect_identical(flaky$passed, 3L)
  expect_equal(flaky$mean_usd, (0.02 * 6 + 0.02 * 2) / 8)
  expect_setequal(f$unstable$task[f$unstable$arm == "flaky"], c("t1", "t2", "t3"))
  expect_identical(nrow(f$unstable[f$unstable$arm == "plain", ]), 0L)
  expect_identical(f$all_failed, "t4")
  expect_true(any(grepl("Arm plain passed 6 of 8 scored runs (75%)", f$findings, fixed = TRUE)))
  expect_true(any(grepl("No arm passed 1 task(s) in any run: t4.", f$findings, fixed = TRUE)))
  expect_true(all(c("plain", "flaky") %in% f$failures$arm))
  expect_output(print(f), "Under arm flaky, 3 task")
})

test_that("findings read the folder and write nothing", {
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE))
  toy_experiment(dir)
  before <- snapshot(dir)
  f <- hr_findings(dir)
  expect_identical(snapshot(dir), before)
  expect_identical(sum(f$arms$runs), 16L)
  expect_error(hr_findings(file.path(dir, "nope")), class = "gr_bad_setting")
  expect_error(hr_findings(data.frame(x = 1)), class = "gr_bad_setting")
})
