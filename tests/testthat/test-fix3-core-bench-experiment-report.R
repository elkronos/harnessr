# hr_experiment_report(): the MDD rests on the variance the interval is on,
# and a missing MDD is explained.

fx3_noise_experiment <- function(n_tasks = 60, seeds = 1:5, p = 0.7, cluster_of = NULL) {
  set.seed(42)
  tasks <- stats::setNames(lapply(seq_len(n_tasks), function(i) {
    t <- list(p = p)
    if (!is.null(cluster_of)) t$cluster <- paste0("repo", (i - 1) %/% cluster_of)
    t
  }), paste0("t", seq_len(n_tasks)))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = stats::runif(1) < task$p, spent_usd = 0.01)
  }
  arms <- list(ref = list(a = 0), ref_rerun = list(a = 0, again = TRUE), other = list(a = 1))
  hr_experiment(arms, tasks, runner, tempfile("exp-"), seeds = seeds)
}

test_that("the MDD rests on the task-mean difference, not on one run's", {
  ex <- fx3_noise_experiment()
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200,
                                               margin = 0.15))
  cmp <- rpt$comparisons
  b <- hr_experiment_bench(ex)
  for (a in cmp$arm) {
    m <- merge(b[b$arm == a, c("item", "run", "correct")],
               b[b$arm == "ref", c("item", "run", "correct")], by = c("item", "run"))
    d <- tapply(m$correct.x - m$correct.y, as.character(m$item), mean)
    r <- cmp[cmp$arm == a, ]
    expect_equal(r$diff_var, mean(d^2))
    expect_equal(r$p_disc, mean(m$correct.x != m$correct.y))
    expect_equal(r$mdd, hr_mdd(60, p_disc = mean(d^2), alpha = 0.025)$mdd)
    # Pure run-to-run noise over 5 seeds: far below the per-run share.
    expect_lt(r$diff_var, r$p_disc / 2)
  }
  # The MDD is of the order of the interval's half-width, and the margin
  # is above it, so an interval inside the margin is called equivalent.
  expect_true(all(cmp$mdd < 0.15))
  expect_false(any(cmp$margin_below_mdd))
  inside <- cmp$lower_family > -0.15 & cmp$upper_family < 0.15 &
    cmp$lower_family <= 0 & cmp$upper_family >= 0
  expect_true(any(inside))
  expect_true(all(cmp$label[inside] == "equivalent within margin"))
  expect_false(any(grepl("too small to tell", rpt$notes)))
})

test_that("mdd_from = \"runs\" gives the earlier MDD and says so", {
  ex <- fx3_noise_experiment()
  new <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200,
                                               margin = 0.15))
  old <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200,
                                               margin = 0.15, mdd_from = "runs"))
  oc <- old$comparisons
  expect_equal(oc$diff_var, oc$p_disc)
  expect_equal(oc$mdd[1], hr_mdd(60, p_disc = oc$p_disc[1], alpha = 0.025)$mdd)
  expect_true(all(oc$mdd > new$comparisons$mdd))
  expect_true(any(grepl("mdd_from = \"runs\"", old$notes, fixed = TRUE)))
  expect_false(any(grepl("mdd_from", new$notes, fixed = TRUE)))
  expect_equal(oc$p_disc, new$comparisons$p_disc)
  expect_error(hr_experiment_report(ex, "ref", rerun = "ref_rerun", mdd_from = "seeds"),
               class = "gr_bad_setting")
})

test_that("with one seed per task the two variances are the same", {
  ex <- fx3_noise_experiment(n_tasks = 30, seeds = 1)
  a <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100))
  b <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100,
                                             mdd_from = "runs"))
  expect_equal(a$comparisons$diff_var, a$comparisons$p_disc)
  expect_equal(a$comparisons$mdd, b$comparisons$mdd)
})

test_that("arms that never differ get one differing pair's worth of variance", {
  tasks <- stats::setNames(lapply(1:20, function(i) list(ok = i %% 2 == 0)), paste0("t", 1:20))
  runner <- function(arm, task, seed, run_dir) list(correct = task$ok, spent_usd = 0.01)
  ex <- hr_experiment(list(ref = list(a = 0), other = list(a = 1)), tasks, runner,
                      tempfile("exp-"), seeds = 1:5)
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", B = 100))
  expect_equal(rpt$comparisons$diff_var, 1 / (20 * 5^2))
  expect_false(is.na(rpt$comparisons$mdd))
})

test_that("clustered tasks without icc: the missing MDD is explained", {
  ex <- fx3_noise_experiment(cluster_of = 3)
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200,
                                               margin = 0.25))
  cmp <- rpt$comparisons
  expect_true(all(is.na(cmp$mdd)))
  expect_false(any(cmp$label == "equivalent within margin"))
  note <- grep("No design MDD", rpt$notes, value = TRUE)
  expect_length(note, 1L)
  expect_match(note, "`icc`", fixed = TRUE)
  expect_match(note, "20 cluster", fixed = TRUE)
  expect_match(paste(capture.output(print(rpt)), collapse = " "), "No design MDD")
  with_icc <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 200,
                                                    margin = 0.25, icc = 0.1))
  expect_false(anyNA(with_icc$comparisons$mdd))
  expect_false(any(grepl("No design MDD", with_icc$notes)))
})

test_that("another hr_mdd() error keeps its message in the notes", {
  ex <- fx3_noise_experiment(cluster_of = 3)
  rpt <- suppressWarnings(hr_experiment_report(ex, "ref", rerun = "ref_rerun", B = 100,
                                               icc = 2))
  expect_true(all(is.na(rpt$comparisons$mdd)))
  note <- grep("No design MDD", rpt$notes, value = TRUE)
  expect_length(note, 1L)
  expect_match(note, "icc")
})

test_that("every arm that repeats the reference is left out of the family", {
  tasks <- stats::setNames(lapply(1:20, function(i) list(i = i)), paste0("t", 1:20))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = (task$i * 7 + seed * 3 + arm$k * seed) %% 5 != 0, spent_usd = 0.01)
  }
  arms <- list(ref = list(k = 1), r1 = list(k = 1), new = list(k = 2), r2 = list(k = 1))
  study <- function(arms, reruns) {
    hr_experiment(arms, tasks, runner, withr::local_tempdir(.local_envir = parent.frame()),
                  seeds = 1:5, reruns = reruns)
  }
  report <- function(ex, ...) suppressWarnings(hr_experiment_report(ex, "ref", B = 100, ...))
  ex <- study(arms, c("r1", "r2"))
  two <- report(ex, rerun = "r1")
  cmp <- two$comparisons
  expect_identical(cmp$rerun[match(c("r1", "new", "r2"), cmp$arm)], c(TRUE, FALSE, TRUE))
  expect_true(all(cmp$family == 1L))
  one <- report(study(arms[1:3], "r1"), rerun = "r1")$comparisons
  expect_equal(cmp[cmp$arm == "new", ], one[one$arm == "new", ], ignore_attr = TRUE)
  expect_true(any(grepl("r2 repeats the reference too", two$notes, fixed = TRUE)))
  # The noise is still that of the rerun named, and the same with none named.
  expect_length(two$rerun$estimate, 1L)
  expect_identical(report(ex)$comparisons, cmp)
  expect_identical(sum(grepl("(rerun)", capture.output(print(two)), fixed = TRUE)), 2L)
  # A rerun of another arm says nothing of the reference's noise.
  other <- report(study(list(ref = list(k = 1), new = list(k = 2), again = list(k = 2)), "again"))
  expect_identical(other$comparisons$rerun, c(FALSE, FALSE))
  expect_identical(other$comparisons$family, c(2L, 2L))
})

test_that("p_disc is 0 where no pair differs, and the MDD keeps its floor", {
  tasks <- stats::setNames(lapply(1:20, function(i) list(ok = i %% 2 == 0)), paste0("t", 1:20))
  runner <- function(arm, task, seed, run_dir) list(correct = task$ok, spent_usd = 0.01)
  ex <- hr_experiment(list(ref = list(a = 0), other = list(a = 1)), tasks, runner,
                      withr::local_tempdir(), seeds = 1:5)
  for (from in c("tasks", "runs")) {
    cmp <- suppressWarnings(hr_experiment_report(ex, "ref", B = 100, mdd_from = from))$comparisons
    expect_identical(cmp$p_disc, 0)
    floor <- if (from == "runs") 1 / 100 else 1 / (20 * 5^2)
    expect_equal(cmp$diff_var, floor)
    expect_equal(cmp$mdd, hr_mdd(20, p_disc = floor, alpha = 0.025)$mdd)
  }
})
