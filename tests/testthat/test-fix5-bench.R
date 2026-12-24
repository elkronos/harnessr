# Faults of the experiment, error correlation and study design code: folders
# written by an earlier version, registered margins, blank clusters, unnamed
# strata and small setting values.

f5_quiet <- function(expr) suppressMessages(suppressWarnings(expr))
f5_arms <- list(base = list(k = 1), alt = list(k = 2))
f5_tasks <- stats::setNames(lapply(1:6, function(i) list(q = i)), letters[1:6])
f5_run <- function(arm, task, seed, run_dir) {
  list(correct = (task$q * seed + arm$k) %% 3 > 0, spent_usd = 0.01)
}

# Rewrite text in a folder as a session with other number options wrote it.
f5_rewrite <- function(file, from, to) {
  txt <- readLines(file, warn = FALSE)
  expect_true(any(grepl(from, txt, fixed = TRUE)))
  writeLines(gsub(from, to, txt, fixed = TRUE), file)
}

test_that("a folder that holds amounts with a comma goes on, and its budget holds", {
  unknown <- structure(function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = NA_real_),
                       details = list(temperature = 0.2, n = 100000))
  go <- function(d, n, ...) {
    f5_quiet(hr_experiment(f5_arms, f5_tasks[seq_len(n)], unknown, d, seeds = 1L, max_usd = 2, ...))
  }
  d <- withr::local_tempdir()
  go(d, 1L, run_usd = 0.35)
  f <- file.path(d, "experiment.json")
  f5_rewrite(f, "\"0.35\"", "\"0,35\"")
  f5_rewrite(f, "\"0.2\"", "\"0,2\"")
  f5_rewrite(f, "\"1e+05\"", "\"100000\"")
  expect_identical(attr(hr_experiment_read(d), "manifest")$budget$run_usd, "0.35")
  ex <- go(d, 6L, run_usd = 0.35)
  expect_identical(nrow(ex), 5L)
  expect_equal(attr(ex, "spent_usd"), 1.75)
  expect_null(attr(hr_experiment_read(d), "manifest")$changes)
  # A lower figure now does not lower what the earlier runs count as.
  expect_equal(attr(go(d, 6L, run_usd = 0.1), "spent_usd"), 1.95)
})

test_that("an interrupted attempt recorded with a comma counts in full", {
  d <- withr::local_tempdir()
  line <- function(usd) {
    sprintf("{\"arm\":\"base\",\"task\":\"a\",\"seed\":1,\"spent_usd\":null,\"run_usd\":\"%s\"}", usd)
  }
  writeLines(c(line("0,35"), line("0.35")), file.path(d, "interrupted.jsonl"))
  expect_identical(harnessr:::exp_interrupted_read(d)$run_usd, c(0.35, 0.35))
})

test_that("only another spelling of the same number is taken as unchanged", {
  same <- harnessr:::exp_same_setting
  expect_true(same("0,5", "0.5"))
  expect_true(same("100000", "1e+05"))
  expect_true(same("5e+00", "5"))
  expect_true(same("0,5, 100000,0", "5e-01, 1e+05"))
  expect_false(same("0,5", "0.6"))
  expect_false(same("100000", "2e+05"))
  expect_false(same("1.10", "1.1"))
  expect_false(same("1", "1.0"))
  expect_false(same("not set", "0.5"))
  # A runner whose details did change is still refused.
  runner <- function(n) structure(f5_run, details = list(n = n))
  d <- withr::local_tempdir()
  f5_quiet(hr_experiment(f5_arms, f5_tasks[1L], runner(100000), d, seeds = 1L))
  expect_error(f5_quiet(hr_experiment(f5_arms, f5_tasks, runner(200000), d, seeds = 1L)),
               class = "hr_experiment_changed")
})

test_that("a margin with more than four decimals is registered as given", {
  for (m in c(0.05, 0.0125, 1 / 30, 0.12345, 0.00004)) {
    d <- withr::local_tempdir()
    go <- function(margin) {
      f5_quiet(hr_experiment(f5_arms, f5_tasks, f5_run, d, seeds = 1:3,
                             contrasts = hr_contrast("alt", "base", margin = margin)))
    }
    go(m)
    ex <- go(m)
    expect_equal(attr(ex, "manifest")$contrasts[[1L]]$margin, m, tolerance = 1e-12)
    rep <- f5_quiet(hr_experiment_report(ex, "base", margin = m, B = 100))
    expect_true(rep$comparisons$registered)
    expect_error(go(m * 1.001), class = "hr_experiment_changed")
  }
  d <- withr::local_tempdir()
  f5_quiet(hr_experiment(f5_arms, f5_tasks, f5_run, d, seeds = 1L,
                         contrasts = hr_contrast("alt", "base", margin = 0.05)))
  expect_true(any(grepl("\"margin\": 0.05,", readLines(file.path(d, "experiment.json")),
                        fixed = TRUE)))
})

test_that("`seconds` is the time of the call, and a runner's own time keeps its own name", {
  timed <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = 0, seconds = 77777, model_seconds = 77777, steps = 4)
  }
  ex <- f5_quiet(hr_experiment(f5_arms[1L], f5_tasks[1L], timed, withr::local_tempdir(), seeds = 1L))
  expect_lt(ex$seconds, 77777)
  expect_equal(ex$model_seconds, 77777)
  expect_equal(ex$steps, 4)
})

test_that("a blank cluster stands for the task, as a missing one does", {
  ex <- f5_quiet(hr_experiment(f5_arms, f5_tasks, f5_run, withr::local_tempdir(), seeds = 1:2))
  clusters <- function(values) {
    x <- ex
    x$cluster <- values[match(x$task, names(f5_tasks))]
    f5_quiet(hr_experiment_bench(x))$cluster
  }
  given <- c("u", "u", "v")
  want <- clusters(c(given, NA, NA, NA))
  expect_setequal(want, c("u", "v", "d", "e", "f"))
  expect_identical(clusters(c(given, "", " ", "")), want)
  expect_setequal(clusters(rep("", 6)), names(f5_tasks))
  # The other tables, and the preview, count the same clusters.
  helper <- harnessr:::exp_cluster_or_task
  expect_identical(helper(c("u", "", NA, " "), letters[1:4]), c("u", "b", "c", "d"))
  expect_identical(helper(NULL, letters[1:2]), c("a", "b"))
  blank <- lapply(f5_tasks, function(t) c(t, list(cluster = "")))
  expect_identical(f5_quiet(hr_experiment_preview(f5_arms, blank, seeds = 1L))$clusters, 6L)
  expect_identical(f5_quiet(hr_experiment_preview(f5_arms, f5_tasks, seeds = 1L))$clusters, 6L)
})

test_that("unnamed strata go by the benchmark's items when some are left out", {
  ids <- sprintf("k%d", 1:10)
  ref <- hr_reference(ids, labels = rep("yes", 10), cluster = ids,
                      split = c("dev", "dev", rep("test", 8)))
  arm <- function(name, wrong) hr_arm(name, function(item, ctx) if (item %in% wrong) "no" else "yes")
  b <- f5_quiet(hr_benchmark(list(arm("a", ids[4:5]), arm("b", ids[5:6])), ref, runs = 1,
                             client = NULL, split = c("dev", "test")))
  s <- c("d", "d", "u", "u", "u", "v", "v", "v", "u", "v")
  named <- hr_error_correlation(b, strata = stats::setNames(s, ids))
  expect_equal(hr_error_correlation(b, strata = s), named)
  expect_equal(hr_error_correlation(b, strata = factor(s)), named)
  # One value per item read still works, and any other length is refused.
  expect_equal(hr_error_correlation(b, strata = s[3:10]), named)
  expect_error(hr_error_correlation(b, strata = s[1:9]), class = "gr_bad_setting")
  expect_equal(hr_error_correlation(b, strata = s, held_out = FALSE),
               hr_error_correlation(b, strata = stats::setNames(s, ids), held_out = FALSE))
})

test_that("a study design shows small setting values so that they can be chosen", {
  shown <- function(settings, pick = c(1L, 2L)) {
    said <- NULL
    cl <- hr_mock_client(function(messages, params) {
      said <<- sub("(?s).*allowed values:\n", "", messages[[2L]]$content, perl = TRUE)
      v <- jsonlite::fromJSON(said)$lr
      jsonlite::toJSON(list(hypothesis = "h", new = list(name = "n", settings = list(lr = v[pick[1L]])),
                            reference = list(name = "r", settings = list(lr = v[pick[2L]])),
                            margin = 0.1, rationale = "x"), auto_unbox = TRUE, digits = NA)
    })
    d <- hr_design_study(cl, "g", settings, p_disc = 0.2, tasks_available = 1000, run_usd = 0.01,
                         max_usd = 1000)
    expect_s3_class(d, "hr_study_design")
    said
  }
  expect_identical(shown(list(lr = list(0.00002, 0.123456))), "{\"lr\":[2e-05,0.123456]}")
  # A request whose values could be chosen before is sent as it was.
  before <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE))
  for (s in list(list(lr = list(0.1, 0.0125)), list(lr = c(0.25, 1e15)),
                 list(lr = list(1L, 2L), prompt = list("short", "long"), on = list(TRUE, FALSE)),
                 list(lr = list(12345.678912, 1)))) {
    expect_identical(shown(s), before(s))
  }
})
