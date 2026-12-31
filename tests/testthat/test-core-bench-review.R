# test-core-bench-review.R: hr_review_sample() and hr_bench_outputs().

# A benchmark that calls no model: `n_items` items in four clusters, two
# arms, `runs` runs each. Arm "good" is right on items whose number is not a
# multiple of 3, arm "bad" on the even ones.
review_bench <- function(n_items = 24, runs = 5, split = "test") {
  ids <- sprintf("q%02d", seq_len(n_items))
  ref <- hr_reference(items = stats::setNames(as.list(seq_len(n_items)), ids),
                      labels = rep("yes", n_items),
                      cluster = rep(letters[1:4], length.out = n_items), split = split)
  good <- hr_arm("good", function(item, ctx) if (item %% 3 == 0) "no" else "yes")
  bad <- hr_arm("bad", function(item, ctx) if (item %% 2 == 0) "yes" else "no")
  suppressWarnings(hr_benchmark(list(good, bad), ref, runs = runs, client = NULL,
                                split = unique(split)))
}

# Answers with the capital, in the case it was asked for.
review_capitals <- function() {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "N'Djamena", Fiji = "Suva")
  hr_mock_client(function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  })
}

review_call_bench <- function(arm = NULL) {
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
                      labels = c("PARIS", "LIMA", "N'DJAMENA", "SUVA"),
                      cluster = c("a", "a", "b", "b"), split = "test")
  # The arm hands the scorer the reply in capitals, so `outcome` differs from
  # what the model said.
  arm <- arm %||% hr_arm("shout", function(item, ctx) {
    toupper(ctx$call(paste0("Capital of ", item))$text)
  })
  hr_benchmark(arm, ref, runs = 5, client = review_capitals())
}

# ---- estimate samples -----------------------------------------------------------

test_that("inclusion probabilities sum to the stratum's sample size", {
  b <- review_bench()
  for (alloc in c("proportional", "equal")) {
    s <- hr_review_sample(b, 30, strata = "arm", allocation = alloc, unit = "run", seed = 4)
    st <- attr(s, "strata")
    expect_identical(sum(st$n), 30L)
    for (h in st$stratum) {
      pi_h <- s$inclusion_prob[s$stratum == h]
      # Over the stratum's population every unit has pi = n_h / N_h, so the
      # probabilities sum to n_h; the drawn units number n_h, and their
      # weights 1 / pi add up to N_h.
      expect_equal(unique(pi_h), st$n[st$stratum == h] / st$N[st$stratum == h])
      expect_equal(sum(rep(unique(pi_h), sum(b$arm == h))), st$n[st$stratum == h])
      expect_identical(length(pi_h), st$n[st$stratum == h])
      expect_equal(sum(1 / pi_h), st$N[st$stratum == h])
    }
    expect_identical(nrow(s), 30L)
    expect_identical(anyDuplicated(s$row), 0L)
    expect_true(all(s$draw_seed == 4))
  }
  # Items: a drawn item brings every arm and run, each with the item's
  # probability, and the units' probabilities sum to n per stratum.
  s <- hr_review_sample(b, 10, strata = "cluster", unit = "item", seed = 2)
  st <- attr(s, "strata")
  item_pi <- tapply(s$inclusion_prob, s$item, unique)
  item_st <- tapply(s$stratum, s$item, unique)
  for (h in st$stratum) {
    # Every item of the stratum in the population carries the same pi.
    pop_items <- unique(b$item[b$cluster == h])
    expect_equal(length(pop_items) * as.numeric(unique(item_pi[item_st == h])),
                 st$n[st$stratum == h])
    expect_identical(sum(item_st == h), st$n[st$stratum == h])
  }
  expect_identical(nrow(s), 10L * 2L * 5L)
  expect_true(all(table(s$item) == 10L))
})

test_that("allocation follows the documented rounding rules", {
  # Proportional: 10 * c(5, 3, 2) / 10 is whole; 7 * c(5, 3, 2) / 10 is
  # 3.5, 2.1, 1.4: floors 3, 2, 1 and the one left goes to the largest
  # remainder.
  expect_identical(harnessr:::review_alloc_proportional(c(5L, 3L, 2L), 7L), c(4L, 2L, 1L))
  # Remainders tie (2.5 and 2.5): the larger stratum, then the earlier one.
  expect_identical(harnessr:::review_alloc_proportional(c(5L, 5L), 5L), c(3L, 2L))
  expect_identical(harnessr:::review_alloc_proportional(c(4L, 6L), 5L), c(2L, 3L))
  # Equal: a stratum below its share is taken whole and the rest shared again.
  expect_identical(harnessr:::review_alloc_equal(c(2L, 40L, 40L), 20L), c(2L, 9L, 9L))
  expect_identical(harnessr:::review_alloc_equal(c(10L, 30L, 20L), 10L), c(3L, 4L, 3L))
  b <- review_bench()
  s <- hr_review_sample(b, 7, strata = "arm", unit = "run", seed = 1)
  expect_identical(attr(s, "strata")$n, c(4L, 3L))
  # A stratum proportional allocation leaves empty warns.
  strat <- ifelse(seq_len(nrow(b)) <= 2, "tiny", "rest")
  expect_warning(hr_review_sample(b, 5, strata = strat, unit = "run", seed = 1),
                 class = "hr_review_empty_stratum")
  # Equal allocation with fewer units than strata leaves strata empty too,
  # and the warning names the allocation the call used.
  w <- tryCatch(hr_review_sample(b, 2, strata = "cluster", allocation = "equal",
                                 unit = "item", seed = 1),
                hr_review_empty_stratum = function(w) w)
  expect_s3_class(w, "hr_review_empty_stratum")
  expect_match(conditionMessage(w), "under equal allocation (c, d)", fixed = TRUE)
  expect_no_match(conditionMessage(w), "use allocation", fixed = TRUE)
  expect_match(conditionMessage(w), "Raise `n` to 4", fixed = TRUE)
  w <- tryCatch(hr_review_sample(b, 5, strata = strat, unit = "run", seed = 1),
                hr_review_empty_stratum = function(w) w)
  expect_match(conditionMessage(w), "under proportional allocation (tiny)", fixed = TRUE)
  expect_match(conditionMessage(w), "allocation = \"equal\"", fixed = TRUE)
})

test_that("the Horvitz-Thompson accuracy estimate from estimate samples is unbiased", {
  b <- review_bench(n_items = 24, runs = 1)
  truth <- mean(b$correct)
  # Equal allocation over strata of different sizes, so the probabilities
  # differ between strata and an unweighted mean would be biased.
  strat <- ifelse(b$correct, "pass", "fail")
  est <- vapply(seq_len(600), function(k) {
    s <- hr_review_sample(b, 12, strata = strat, allocation = "equal", unit = "run", seed = k)
    hr_ht_estimate(b$correct[s$row], s$inclusion_prob, strata = s$stratum, B = 0)$estimate
  }, numeric(1))
  naive <- vapply(seq_len(200), function(k) {
    s <- hr_review_sample(b, 12, strata = strat, allocation = "equal", unit = "run", seed = k)
    mean(b$correct[s$row])
  }, numeric(1))
  # Within 4 standard errors of the simulation mean; the unweighted mean
  # of the same draws is far off.
  expect_lt(abs(mean(est) - truth), 4 * stats::sd(est) / sqrt(length(est)) + 1e-9)
  expect_gt(abs(mean(naive) - truth), 0.05)
  # A stratified design that varies within strata: proportional by cluster.
  ests <- vapply(seq_len(400), function(k) {
    s <- hr_review_sample(b, 14, strata = "cluster", unit = "run", seed = k)
    hr_ht_estimate(b$correct[s$row], s$inclusion_prob, strata = s$stratum, B = 0)$estimate
  }, numeric(1))
  expect_lt(abs(mean(ests) - truth), 4 * stats::sd(ests) / sqrt(length(ests)) + 1e-9)
})

test_that("the same seed gives the same draw and the caller's random state is kept", {
  b <- review_bench()
  set.seed(99)
  before <- .Random.seed
  s1 <- hr_review_sample(b, 20, strata = "arm", overlap = 0.25, unit = "run", seed = 11)
  expect_identical(.Random.seed, before)
  # Whatever the random state and the generator kinds, the draw is the same.
  runif(3)
  old <- RNGkind()
  on.exit(do.call(RNGkind, as.list(old)), add = TRUE)
  suppressWarnings(RNGkind("L'Ecuyer-CMRG", "Box-Muller", "Rounding"))
  state <- .Random.seed
  s2 <- hr_review_sample(b, 20, strata = "arm", overlap = 0.25, unit = "run", seed = 11)
  expect_identical(.Random.seed, state)
  expect_identical(RNGkind()[1], "L'Ecuyer-CMRG")
  expect_identical(s1, s2)
  s3 <- hr_review_sample(b, 20, strata = "arm", overlap = 0.25, unit = "run", seed = 12)
  expect_false(identical(s1$row, s3$row))
  # With no random state at all, none is left behind.
  rm(".Random.seed", envir = globalenv())
  hr_review_sample(b, 5, unit = "run", seed = 1)
  expect_false(exists(".Random.seed", envir = globalenv(), inherits = FALSE))
})

test_that("the double-labelled subset is drawn at random within the sample", {
  b <- review_bench()
  first <- 0L
  chosen <- integer(0)
  for (k in 1:30) {
    s <- hr_review_sample(b, 20, unit = "run", overlap = 0.25, seed = k)
    expect_identical(sum(s$double_labelled), 5L)
    expect_identical(attr(s, "n_double"), 5L)
    if (all(s$double_labelled[1:5])) first <- first + 1L
    chosen <- c(chosen, which(s$double_labelled))
  }
  # Not the first rows of the sample, and every position gets picked.
  expect_lt(first, 2L)
  expect_setequal(unique(chosen), 1:20)
  # Halves round up; items share their flag across rows.
  expect_identical(attr(hr_review_sample(b, 10, unit = "run", overlap = 0.25, seed = 1),
                        "n_double"), 3L)
  s <- hr_review_sample(b, 8, unit = "item", overlap = 0.5, seed = 3)
  flag <- tapply(s$double_labelled, s$item, unique)
  expect_identical(sum(flag), 4L)
  expect_false(hr_review_sample(b, 8, unit = "run", seed = 3)$double_labelled[1])
})

test_that("the double-labelled subset is spread over the strata at random", {
  b <- review_bench()
  # 40 runs from two arms of 120: 20 from each arm and 10 labelled twice.
  # Each arm holds half the sample, so it gets 5 of the 10 on average.
  arms <- unique(b$arm)
  per <- vapply(1:40, function(k) {
    s <- hr_review_sample(b, 40, strata = "arm", overlap = 0.25, unit = "run", seed = k)
    expect_identical(sum(s$double_labelled), 10L)
    as.numeric(tapply(s$double_labelled, factor(s$stratum, levels = arms), sum))
  }, numeric(2))
  expect_true(all(rowSums(per > 0) >= 38))
  expect_lt(max(abs(rowMeans(per) - 5)), 1)
})

test_that("an estimate sample's probabilities line up with hr_judge_ppi()", {
  b <- review_bench(n_items = 24, runs = 2)
  # Strata that interleave along the rows, with different probabilities.
  strat <- ifelse(b$correct, "pass", "fail")
  s <- hr_review_sample(b, 30, strata = strat, allocation = "equal", unit = "run", seed = 3)
  expect_gt(length(unique(s$inclusion_prob)), 1L)
  expect_false(is.unsorted(s$row))
  human <- as.numeric(b$correct)
  flip <- seq_len(nrow(b)) %% 7 == 0
  human[flip] <- 1 - human[flip]
  labels <- rep(NA_real_, nrow(b))
  labels[s$row] <- human[s$row]
  pi_all <- rep(NA_real_, nrow(b))
  pi_all[s$row] <- s$inclusion_prob
  aligned <- hr_judge_ppi(b$correct, labels, inclusion_prob = pi_all)
  direct <- hr_judge_ppi(b$correct, labels, inclusion_prob = s$inclusion_prob)
  expect_equal(direct, aligned)
  # Items too: every row of the sample in the row order of the benchmark.
  si <- hr_review_sample(b, 6, strata = "cluster", allocation = "equal", unit = "item",
                         seed = 3)
  expect_false(is.unsorted(si$row))
})

test_that("print sends unequal probabilities to hr_judge_validate(inclusion_prob =)", {
  b <- review_bench()
  strat <- ifelse(b$correct, "pass", "fail")
  uneq <- paste(capture.output(print(hr_review_sample(b, 40, strata = strat,
                                                      allocation = "equal", unit = "run",
                                                      seed = 1))), collapse = "\n")
  expect_match(uneq, paste("plain sensitivity and specificity of hr_judge_validate() on this",
                           "sample are biased"), fixed = TRUE)
  expect_match(uneq, "Pass the probabilities to hr_judge_validate(inclusion_prob =)", fixed = TRUE)
  one <- paste(capture.output(print(hr_review_sample(b, 40, unit = "run", seed = 1))),
               collapse = "\n")
  expect_no_match(one, "Pass the probabilities to hr_judge_validate", fixed = TRUE)
})

test_that("print blames rounding for unequal probabilities under proportional allocation", {
  s <- hr_review_sample(review_bench(), 7, strata = "cluster", unit = "run", seed = 2)
  p <- attr(s, "strata")$inclusion_prob
  expect_gt(max(p), 1.1 * min(p))
  out <- paste(capture.output(print(s)), collapse = "\n")
  expect_match(out, "Rounding the stratum sizes left the strata's probabilities unequal",
               fixed = TRUE)
  expect_match(out, "Pass the probabilities to hr_judge_validate(inclusion_prob =)", fixed = TRUE)
  expect_no_match(out, "hold for one stratum or proportional allocation", fixed = TRUE)
})

test_that("rows on the dev split are left out of an estimate sample", {
  b <- review_bench(n_items = 12, split = rep(c("dev", "test"), c(4, 8)))
  s <- hr_review_sample(b, 30, unit = "run", seed = 1)
  expect_false(any(s$row %in% which(!b$reportable)))
  expect_identical(attr(s, "strata")$N, sum(b$reportable))
  expect_output(print(s), "dev-split row")
})

test_that("bad settings are refused", {
  b <- review_bench()
  expect_error(hr_review_sample(b, 5), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, seed = NA), class = "gr_bad_setting")
  # A seed must be a whole number set.seed() takes as it is.
  expect_error(hr_review_sample(b, 5, seed = 1.7), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, unit = "run", seed = 3e9), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, unit = "run", seed = 1e10), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, seed = Inf), class = "gr_bad_setting")
  expect_identical(attr(hr_review_sample(b, 5, unit = "run", seed = -7), "seed"), -7)
  expect_error(hr_review_sample(data.frame(a = 1), 5, seed = 1), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 0, seed = 1), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 25, unit = "item", seed = 1), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 2.5, seed = 1), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, overlap = 1.5, seed = 1), class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, strata = rep(NA, nrow(b)), seed = 1),
               class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, strata = "nope", seed = 1), class = "gr_bad_setting")
  # An item's rows sit in two strata.
  expect_error(hr_review_sample(b, 5, strata = "arm", unit = "item", seed = 1),
               class = "gr_bad_setting")
  # priority is for triage.
  expect_error(hr_review_sample(b, 5, priority = !b$correct, seed = 1),
               class = "gr_bad_setting")
  expect_error(hr_review_sample(b, 5, purpose = "triage", priority = 1:3, seed = 1),
               class = "gr_bad_setting")
})

# ---- triage samples ---------------------------------------------------------------

test_that("triage samples follow the priority, carry NA probabilities and are refused", {
  b <- review_bench()
  wrong <- as.numeric(!b$correct)
  s <- hr_review_sample(b, 30, purpose = "triage", priority = wrong, unit = "run", seed = 5)
  expect_true(all(is.na(s$inclusion_prob)))
  expect_type(s$inclusion_prob, "double")
  expect_false(attr(s, "reportable"))
  expect_true(attr(hr_review_sample(b, 5, unit = "run", seed = 5), "reportable"))
  expect_true(all(b$correct[s$row] == FALSE))
  expect_false(is.unsorted(rev(s$priority)))
  # A column name works as well, and so does an item-level priority.
  b$miss <- wrong
  expect_identical(hr_review_sample(b, 30, purpose = "triage", priority = "miss",
                                    unit = "run", seed = 5)$row, s$row)
  si <- hr_review_sample(b, 4, purpose = "triage", priority = wrong, unit = "item", seed = 5)
  expect_true(all(tapply(si$priority, si$item, max) == 1))
  # No estimator takes the NA probabilities.
  expect_error(hr_ht_estimate(b$correct[s$row], s$inclusion_prob), class = "gr_bad_setting")
  labels <- rep(NA, nrow(b))
  labels[s$row] <- b$correct[s$row]
  pi_all <- rep(NA_real_, nrow(b))
  pi_all[s$row] <- s$inclusion_prob
  expect_error(hr_judge_ppi(b$correct, labels, inclusion_prob = pi_all),
               class = "gr_bad_setting")
  expect_error(hr_judge_ppi(b$correct, labels, inclusion_prob = s$inclusion_prob),
               class = "gr_bad_setting")
  expect_output(print(s), "not for estimates")
})

# ---- print ----------------------------------------------------------------------

test_that("print shows strata, expected positives, double labels and the route", {
  b <- review_bench(n_items = 24, runs = 5)
  s <- hr_review_sample(b, 120, strata = "arm", overlap = 50 / 120, unit = "run", seed = 1)
  out <- paste(capture.output(print(s)), collapse = "\n")
  expect_match(out, "estimate: 120 run(s)", fixed = TRUE)
  expect_match(out, "good +120 +60", perl = TRUE)
  expect_match(out, "Double-labelled: 50 run(s)", fixed = TRUE)
  expect_match(out, "scorer's verdicts (`correct`)", fixed = TRUE)
  # good: 16 of 24 items right, bad: 12; 5 runs each, half the rows drawn.
  expect_match(out, "pass: 70.0 expected (140 in the population)", fixed = TRUE)
  expect_match(out, "fail: 50.0 expected (100 in the population)\n", fixed = TRUE)
  expect_match(out, "ceiling route supported: one fixed pair", fixed = TRUE)
  expect_match(out, "alternative annotator test possible if 3 or more annotators", fixed = TRUE)
  small <- paste(capture.output(print(hr_review_sample(b, 20, unit = "run", overlap = 0.25,
                                                       seed = 1))), collapse = "\n")
  expect_match(small, "below the 50 that hr_judge_validate() needs", fixed = TRUE)
  expect_match(small, "ceiling route not supported: 5 double-labelled runs", fixed = TRUE)
  expect_match(small, "alternative annotator test not supported", fixed = TRUE)
  mid <- paste(capture.output(print(hr_review_sample(b, 80, unit = "run", overlap = 0.5,
                                                     seed = 1))), collapse = "\n")
  expect_match(mid, "under 50, where the kappa interval", fixed = TRUE)
  expect_no_match(mid, "planned", fixed = TRUE)
  none <- paste(capture.output(print(hr_review_sample(b, 20, unit = "run", seed = 1))),
                collapse = "\n")
  expect_match(none, "nothing is double-labelled", fixed = TRUE)
  # With no labels there is nothing to estimate the classes from.
  b$correct <- NA
  nolab <- paste(capture.output(print(hr_review_sample(b, 20, unit = "run", seed = 1))),
                 collapse = "\n")
  expect_match(nolab, "no verdicts to estimate from", fixed = TRUE)
})

# ---- hr_bench_outputs ---------------------------------------------------------------

test_that("hr_bench_outputs() reads the reply text from the run traces", {
  b <- review_call_bench()
  out <- hr_bench_outputs(b)
  expect_named(out, c("row", "item", "arm", "run", "ledger_id", "output"))
  expect_identical(out$output, rep(c("Paris", "Lima", "N'Djamena", "Suva"), each = 5))
  # Not the scorer's outcome, which is in capitals.
  expect_false(any(out$output == b$outcome))
  s <- hr_review_sample(b, 6, unit = "run", seed = 3)
  picked <- hr_bench_outputs(b, s)
  expect_identical(picked$row, s$row)
  expect_identical(picked$ledger_id, b$ledger_id[s$row])
  expect_identical(hr_bench_outputs(b, b$item == "q2")$output, rep("Lima", 5))
  expect_identical(hr_bench_outputs(b, c(1, 6))$output, c("Paris", "Lima"))
  expect_error(hr_bench_outputs(b, 99), class = "gr_bad_setting")
  expect_error(hr_bench_outputs(b, c(TRUE, FALSE)), class = "gr_bad_setting")
  expect_error(hr_bench_outputs(data.frame()), class = "gr_bad_setting")
  # A run that made no model request has no output.
  quiet <- suppressWarnings(hr_benchmark(hr_arm("none", function(item, ctx) "x"),
                                         hr_reference(list(q1 = "a"), "x", "a", split = "test"),
                                         runs = 2, client = NULL))
  expect_identical(hr_bench_outputs(quiet)$output, c(NA_character_, NA_character_))
  # The last reply of the run, not a judge's: a judge step is left out.
  tr <- attr(b, "traces")[[b$ledger_id[1]]]
  st <- tr$steps[[1]]
  st$response <- "a judge's verdict"
  st$judge <- list(mode = "grade")
  tr$steps <- c(tr$steps, list(st))
  expect_identical(hr_bench_outputs(b, 1)$output, "Paris")
})

test_that("hr_bench_outputs() gives NA for a run whose model request failed", {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "N'Djamena", Fiji = "Suva")
  down <- hr_mock_client(function(messages, params) {
    country <- sub("Capital of ", "", messages[[1]]$content)
    if (country == "Peru") stop("server down")
    capitals[[country]]
  })
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"), labels = c("Paris", "Lima"),
                      cluster = c("a", "b"), split = "test")
  ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
  b <- suppressWarnings(hr_benchmark(ask, ref, runs = 2, client = down))
  tr <- attr(b, "traces")[[b$ledger_id[3]]]
  expect_false(tr$steps[[length(tr$steps)]]$ok)
  expect_identical(hr_bench_outputs(b)$output, c("Paris", "Paris", NA, NA))
})

test_that("hr_bench_outputs() aborts on a trace that keeps no content", {
  b <- review_call_bench()
  # A hand-built contentless trace: the request kept no prompt or reply.
  tr <- attr(b, "traces")[[b$ledger_id[3]]]
  tr$steps <- lapply(tr$steps, function(s) {
    s$prompt <- NULL
    s$response <- NULL
    s
  })
  expect_error(hr_bench_outputs(b), class = "hr_trace_no_content")
  expect_error(hr_bench_outputs(b, 3), "keeps no content")
  expect_identical(hr_bench_outputs(b, 1:2)$output, c("Paris", "Paris"))
  # A trace marked content = "none".
  b2 <- review_call_bench()
  assign("content", "none", envir = attr(b2, "traces")[[b2$ledger_id[1]]])
  expect_error(hr_bench_outputs(b2, 1), class = "hr_trace_no_content")
  # A benchmark without its traces, or without the run's trace.
  b3 <- review_call_bench()
  attr(b3, "traces") <- NULL
  expect_error(hr_bench_outputs(b3), class = "hr_trace_no_content")
  b4 <- review_call_bench()
  tl <- attr(b4, "traces")
  tl[[b4$ledger_id[2]]] <- NULL
  attr(b4, "traces") <- tl
  expect_error(hr_bench_outputs(b4, 2), class = "hr_trace_no_content")
})

test_that("hr_bench_outputs() reads a benchmark saved to a file", {
  b <- review_call_bench()
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  hr_bench_save(b, f)
  back <- hr_bench_read(f)
  expect_identical(hr_bench_outputs(back)$output, hr_bench_outputs(b)$output)
})

test_that("strata whose values join to one label are refused", {
  b <- review_bench()
  one <- b$cluster == "a"
  b$site <- ifelse(one, "A", "A / B")
  b$ward <- ifelse(one, "B / C", "C")
  expect_error(hr_review_sample(b, 8, strata = c("site", "ward"), seed = 1), "A / B / C",
               class = "gr_bad_setting")
  # The separator alone is no fault.
  b$ward <- ifelse(one, "B / C", "D")
  s <- hr_review_sample(b, 8, strata = c("site", "ward"), seed = 1)
  expect_setequal(attr(s, "strata")$stratum, c("A / B / C", "A / B / D"))
})

test_that("allocation holds when n times a stratum passes the integer range", {
  expect_identical(harnessr:::review_alloc_proportional(50000L, 42950L), 42950L)
  expect_identical(harnessr:::review_alloc_proportional(c(150000L, 50000L), 20000L),
                   c(15000L, 5000L))
  expect_identical(harnessr:::review_alloc_equal(rep(1000000L, 2200L), 4400L), rep(2L, 2200L))
})

test_that("the documented recipe estimates the reportable rows when dev rows are present", {
  ids <- sprintf("q%03d", 1:80)
  # The scorer calls every dev output wrong, and one in four of the test ones.
  says <- c(rep("no", 40), rep(c("no", "yes", "yes", "yes"), 10))
  ref <- hr_reference(stats::setNames(as.list(says), ids),
                      labels = rep("yes", 80), cluster = ids,
                      split = rep(c("dev", "test"), each = 40))
  b <- suppressWarnings(hr_benchmark(hr_arm("echo", function(item, ctx) item), ref, runs = 5,
                                     client = NULL, split = c("dev", "test")))
  s <- hr_review_sample(b, 20, seed = 4)
  expect_true(all(b$reportable[s$row]))
  # People agree with the scorer, so the truth of the test split is 0.75.
  human <- rep(NA_real_, nrow(b))
  human[s$row] <- as.numeric(b$correct[s$row])
  pi <- rep(NA_real_, nrow(b))
  pi[s$row] <- s$inclusion_prob
  keep <- b$reportable
  e <- hr_judge_ppi(b$correct[keep], human[keep], inclusion_prob = pi[keep])
  expect_equal(e$estimate, 0.75, tolerance = 0.05)
  # With the dev rows left in, the estimate is of another population.
  expect_lt(hr_judge_ppi(b$correct, human, inclusion_prob = pi)$estimate, 0.6)
})

test_that("priorities and strata in 64-bit integers are read as their values", {
  x <- data.frame(p = c(-1, 5, 3))
  x$wide <- as_int64(x$p)
  expect_identical(harnessr:::review_priority(x, "wide"), x$p)
  expect_identical(harnessr:::review_priority(x, x$wide), x$p)
  expect_identical(harnessr:::review_strata(x, "wide"), c("-1", "5", "3"))
  expect_identical(harnessr:::review_strata(x, x$wide), c("-1", "5", "3"))
  expect_identical(harnessr:::exp_outcome(x, "wide"), x$p)
  x$wide <- as_int64(c(1, 0, 1))
  expect_true(harnessr:::exp_is_share(x, "wide"))
})
