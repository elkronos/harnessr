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

test_that("tagged tasks are recorded and reported apart", {
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE))
  tasks <- list(t1 = list(answer = 1), t2 = list(answer = 2, tags = "unstated_names"),
                t3 = list(answer = 3, tags = c("unstated_names", "exact_wording")))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = is.null(task$tags) || arm$all, spent_usd = 0)
  }
  exp <- quiet(hr_experiment(list(some = list(all = FALSE), all = list(all = TRUE)), tasks,
                             runner, dir = dir, seeds = 1:2))
  expect_setequal(unique(hr_experiment_read(dir)$tags),
                  c(NA, "unstated_names", "exact_wording;unstated_names"))
  f <- hr_findings(dir)
  b <- f$by_tag
  expect_identical(unique(b$tag), c("exact_wording", "unstated_names", "untagged"))
  some <- b[b$arm == "some", ]
  expect_identical(some$tasks, c(1L, 2L, 1L))
  expect_identical(some$passed, c(0L, 0L, 2L))
  expect_identical(some$pass_rate[some$tag == "untagged"], 1)
  expect_true(any(grepl("2 task(s) carry tags (exact_wording: 1, unstated_names: 2)",
                        f$findings, fixed = TRUE)))
  expect_true(any(grepl("Without the tagged tasks, arm some passed 2 of 2 scored runs (100%).",
                        f$findings, fixed = TRUE)))
  # The arms table still counts every task.
  expect_identical(f$arms$scored[f$arms$arm == "some"], 6L)
})

test_that("an experiment without tags has an empty by_tag and no tag findings", {
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE))
  f <- hr_findings(toy_experiment(dir))
  expect_identical(nrow(f$by_tag), 0L)
  expect_false(any(grepl("tag", f$findings, fixed = TRUE)))
})
