# Statistics that must not depend on rounding noise, blanks or how a number
# is stored.

grade_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?", mode = "grade")
}

test_that("a blank human label is missing, not a negative", {
  cfg <- grade_config()
  human <- rep(c("pass", "fail", NA), c(60, 60, 40))
  judge <- rep(c("pass", "fail", "fail"), c(60, 60, 40))
  judge[61:80] <- "pass"
  blank <- replace(human, is.na(human), "")
  with_na <- hr_judge_validate(cfg, data.frame(judge, human), B = 0)
  with_blank <- hr_judge_validate(cfg, data.frame(judge, human = blank), B = 0)
  expect_equal(with_blank$n_neg, 60L)
  expect_equal(with_blank$n_dropped, 40L)
  expect_equal(with_blank$specificity, with_na$specificity)
  spaces <- hr_judge_validate(cfg, data.frame(judge, human = factor(sub("^$", " ", blank))), B = 0)
  expect_equal(spaces$n_neg, 60L)
  # Twenty real negatives do not become sixty.
  few <- data.frame(judge = rep(c("pass", "fail"), c(60, 60)),
                    human = rep(c("pass", "fail", ""), c(60, 20, 40)))
  expect_error(hr_judge_validate(cfg, few, B = 0), class = "hr_judge_too_few_labels")
})

test_that("a human label outside the judge's grades is said to count as negative", {
  cfg <- grade_config()
  d <- data.frame(judge = rep(c("pass", "fail"), c(60, 60)),
                  human = rep(c("Pass", "pass", "fail"), c(3, 57, 60)))
  expect_warning(v <- hr_judge_validate(cfg, d, B = 0), "\"Pass\"", class = "hr_label_off_scale")
  expect_equal(v$n_pos, 57L)
  expect_warning(hr_judge_validate(cfg, d, B = 0, positive = "pass"),
                 class = "hr_label_off_scale")
  d$human <- rep(c("pass", "fail"), c(60, 60))
  expect_no_warning(hr_judge_validate(cfg, d, B = 0))
  pair <- hr_judge_config("mock-model", "Which is better?", mode = "pairwise")
  tie <- data.frame(judge = rep(c("A", "B"), c(60, 60)),
                    human = rep(c("A", "B", "tie"), c(60, 40, 20)))
  expect_no_warning(hr_judge_validate(pair, tie, B = 0, positive = "A"))
})

test_that("agreement and the alternative annotator test treat a blank as missing", {
  x <- rep(c("in", "out", ""), c(20, 20, 60))
  y <- x
  y[1:6] <- "out"
  y[41:42] <- "in"
  xn <- replace(x, x == "", NA)
  yn <- replace(y, y == "", NA)
  expect_equal(hr_agreement(x, y, B = 0)$kappa, hr_agreement(xn, yn, B = 0)$kappa)
  expect_equal(hr_agreement(coders = cbind(x, y), B = 0)$alpha,
               hr_agreement(coders = cbind(xn, yn), B = 0)$alpha)
  set.seed(1)
  g <- sample(c("a", "b"), 80, TRUE)
  H <- cbind(p1 = g, p2 = g, p3 = g)
  H[1:40, ] <- ""
  expect_equal(hr_alt_test(g, H, "skilled")$n_items, 40)
})

test_that("a blank benchmark label leaves the item unlabelled", {
  ref <- hr_reference(list(q1 = "Q1", q2 = "Q2"), labels = c("Paris", ""), cluster = c("a", "b"),
                      split = "test")
  b <- hr_benchmark(hr_arm("a", function(item, ctx) "Paris"), ref, runs = 1,
                    client = hr_mock_client(function(messages, params) "x"))
  expect_identical(b$correct, c(TRUE, NA))
})

# Runs right out of 5 for 3 items in each of 8 clusters. Both arms have the
# same total in every cluster, on other items, so the shares sum in another
# order and differ in their last bit.
tied_bench <- function(a, b) {
  g <- expand.grid(run = 1:5, i = 1:24, arm = c("a", "b"), stringsAsFactors = FALSE)
  k <- ifelse(g$arm == "a", a[g$i], b[g$i])
  data.frame(cluster = paste0("c", (g$i - 1) %/% 3 + 1), item = paste0("q", g$i), arm = g$arm,
             run = g$run, correct = g$run <= k, usd = ifelse(g$arm == "a", 0.001, 0.004))
}
noisy_a <- c(rep(c(1, 1, 4), 2), rep(c(5, 4, 5), 6))
noisy_b <- c(rep(c(1, 4, 1), 2), rep(c(4, 5, 5), 6))

test_that("arms tied in every cluster do not get a zero-width interval from rounding", {
  r <- suppressWarnings(hr_report(tied_bench(noisy_a, noisy_b), B = 200))
  expect_equal(r$contrasts$method, "tango_items")
  expect_gt(r$contrasts$upper - r$contrasts$lower, 0.01)
  # The same difference in every cluster, not zero.
  a <- c(rep(c(1, 3, 4), 4), rep(c(4, 3, 1), 4))
  b <- c(rep(c(1, 4, 1), 4), rep(c(1, 1, 4), 4))
  r <- suppressWarnings(hr_report(tied_bench(a, b), B = 200))
  expect_equal(r$contrasts$method, "tango_items")
})

test_that("drift is not detected between sessions tied in every cluster", {
  ids <- paste0("q", 1:24)
  ref <- hr_reference(stats::setNames(as.list(ids), ids), labels = rep("yes", 24),
                      cluster = rep(paste0("d", 1:8), each = 3), split = "test")
  session <- function(k) {
    seen <- stats::setNames(numeric(24), ids)
    hr_mock_client(function(messages, params) {
      q <- messages[[length(messages)]]$content
      seen[[q]] <<- seen[[q]] + 1
      if (seen[[q]] <= k[[match(q, ids)]]) "yes" else "no"
    })
  }
  arm <- hr_arm("ask", function(item, ctx) ctx$call(item)$text)
  frozen <- c(rep(c(3, 1, 5), 7), 5, 4, 5)
  live <- c(rep(c(1, 5, 3), 7), 4, 5, 5)
  fz <- suppressWarnings(hr_benchmark(arm, ref, runs = 5, client = session(frozen)))
  for (m in c("cluster_t", "bca")) {
    d <- suppressWarnings(hr_drift_check(fz, arm, client = session(live), reference = ref,
                                         method = m))$accuracy
    expect_identical(d$change, 0)
    expect_false(isTRUE(d$detected))
    expect_gt(d$upper - d$lower, 0.01)
  }
})

test_that("neg_rmse win rates do not depend on the unit of the scores", {
  for (s in 1:20) {
    set.seed(s)
    truth <- sample(1:5, 50, TRUE)
    rate <- function() pmin(5, pmax(1, truth + sample(-1:1, 50, TRUE, c(0.2, 0.6, 0.2))))
    H <- cbind(a = rate(), b = rate(), c = rate())
    m <- rate()
    whole <- hr_alt_test(m, H, "expert", metric = "neg_rmse")
    tenth <- hr_alt_test(m * 0.1, H * 0.1, "expert", metric = "neg_rmse")
    expect_equal(tenth$per_annotator$rho_model, whole$per_annotator$rho_model)
    expect_identical(tenth$passed, whole$passed)
  }
})

test_that("cost per correct is unbounded when too many resamples have no correct run", {
  bench <- function(k) {
    g <- expand.grid(run = 1:5, i = 1:30, arm = c("rare", "good"), stringsAsFactors = FALSE)
    data.frame(cluster = paste0("c", (g$i - 1) %/% 3 + 1), item = paste0("q", g$i), arm = g$arm,
               run = g$run, correct = g$run <= ifelse(g$arm == "rare", k[g$i], 4), usd = 0.01,
               tokens_in = 100, tokens_out = 10)
  }
  r <- hr_report(bench(replace(numeric(30), 1, 1)), B = 500)
  co <- r$cost[r$cost$arm == "rare", ]
  expect_equal(co$usd_per_correct_upper, Inf)
  expect_equal(co$tokens_per_correct_upper, Inf)
  expect_true(any(grepl("nothing correct", r$notes)))
  expect_lt(co$usd_per_correct_lower, co$usd_per_correct)
  good <- r$cost[r$cost$arm == "good", ]
  expect_true(is.finite(good$usd_per_correct_upper))
})

test_that("a fractional `correct` is refused, not counted as right", {
  d <- tied_bench(noisy_a, noisy_b)
  d$correct <- 0.4
  expect_error(suppressWarnings(hr_report(d, B = 100)), "correct", class = "hr_bad_bench")
  d$correct <- 2
  expect_error(suppressWarnings(hr_report(d, B = 100)), class = "hr_bad_bench")
})

test_that("64-bit integer columns are read as their values", {
  # Built without bit64: the class stores the integer's bits in a double.
  i64 <- function(x) {
    bits <- lapply(x, function(v) writeBin(c(as.integer(v), if (v < 0) -1L else 0L), raw(),
                                           endian = "little"))
    structure(readBin(unlist(bits), "double", n = length(x), endian = "little"),
              class = "integer64")
  }
  expect_identical(harnessr:::plain_int64(i64(c(1, 0, -7, 42))), c(1, 0, -7, 42))
  y <- rep(c(1, 0, 0, 1, 1), 20)
  expect_equal(hr_ht_estimate(i64(y), rep(0.25, 100), estimand = "total", B = 0)$estimate,
               hr_ht_estimate(y, rep(0.25, 100), estimand = "total", B = 0)$estimate)
  x <- rep(1:4, 25)
  z <- rep(c(1:4, 2, 1, 3, 4), length.out = 100)
  expect_equal(hr_agreement(i64(x), z, B = 0)$kappa, hr_agreement(x, z, B = 0)$kappa)
  ref <- hr_reference(list(q1 = "a", q2 = "b"), labels = i64(c(42, 7)), cluster = c("a", "b"))
  expect_equal(unlist(ref$labels, use.names = FALSE), c(42, 7))
  # A matrix keeps its shape, and a benchmark read back without bit64 its values.
  coders <- cbind(a = x, b = z)
  wide <- i64(coders)
  attributes(wide) <- list(class = "integer64", dim = dim(coders), dimnames = dimnames(coders))
  expect_equal(hr_agreement(coders = wide, B = 0)$alpha, hr_agreement(coders = coders, B = 0)$alpha)
  d <- tied_bench(noisy_a, noisy_b)
  right <- suppressWarnings(hr_report(d, B = 100))$accuracy$estimate
  d$correct <- i64(as.integer(d$correct))
  expect_equal(suppressWarnings(hr_report(d, B = 100))$accuracy$estimate, right)
})

test_that("a blank cluster is refused, as NA is", {
  items <- as.list(stats::setNames(letters[1:4], letters[1:4]))
  for (gap in c("", " ", NA)) {
    cl <- c("d1", "d2", gap, gap)
    expect_error(hr_reference(items, 1:4, cluster = cl), "blank", class = "hr_bad_reference")
    expect_error(hr_reference(items, 1:4, cluster = factor(cl)), class = "hr_bad_reference")
    y <- rep(c(0, 1), 20)
    expect_error(hr_ppi(y, y[1:4], y[1:4], cluster = c(rep(c("a", "b"), 20), cl)), "blank",
                 class = "gr_bad_setting")
    d <- tied_bench(noisy_a, noisy_b)
    d$cluster[d$item %in% c("q1", "q2")] <- gap
    expect_error(suppressWarnings(hr_report(d, B = 100)), class = "hr_bad_bench")
    lab <- data.frame(judge = rep(c("pass", "fail"), 60), human = rep(c("pass", "fail"), 60))
    expect_error(hr_judge_validate(grade_config(), lab, B = 0, cluster = rep(cl, 30)), "blank",
                 class = "gr_bad_setting")
  }
  expect_no_error(hr_reference(items, 1:4, cluster = 0:3))
  expect_no_error(hr_reference(items, 1:4, cluster = "one"))
})

test_that("arms with as many right runs in all share one estimate", {
  for (s in 1:40) {
    set.seed(s)
    k <- sample(0:5, 24, TRUE)
    r <- suppressWarnings(hr_report(tied_bench(k, sample(k)), B = 100))
    expect_identical(r$accuracy$estimate[1], r$accuracy$estimate[2])
    expect_false(r$frontier$on_frontier[r$frontier$arm == "b"])
  }
})

test_that("the lower bound of the cost per correct item is not raised by its inverse", {
  # Small samples of an arm right one time in ten: the true cost, 0.1, has to
  # lie above the lower bound about as often as the bootstrap's own says.
  below <- 0
  for (s in 1:60) {
    set.seed(s)
    k <- stats::rbinom(30, 5, 0.1)
    if (!sum(k)) next
    g <- expand.grid(run = 1:5, i = 1:30)
    d <- data.frame(cluster = paste0("c", (g$i - 1) %/% 3 + 1), item = paste0("q", g$i),
                    arm = "a", run = g$run, correct = g$run <= k[g$i], usd = 0.01)
    co <- suppressWarnings(hr_report(d, B = 200, k = 1, seed = s))$cost
    below <- below + (co$usd_per_correct_lower > 0.1)
  }
  expect_lte(below, 12)
})

test_that("a seed gives one draw under every RNGkind(), and the session keeps its own", {
  old <- RNGkind()
  withr::defer(suppressWarnings(do.call(RNGkind, as.list(old))))
  screen <- list(table = data.frame(document = sprintf("d%03d", 1:200),
                                    decision = rep(c("include", "exclude"), 100)))
  class(screen) <- "gr_screening"
  x <- rep(c("i", "e", "i", "e"), c(20, 6, 5, 40))
  y <- rep(c("i", "i", "e", "e"), c(20, 6, 5, 40))
  draw <- function() list(hr_agreement(x, y, seed = 1)$stats,
                          suppressWarnings(gr_reference(screen, n = 20, of = "all", seed = 3))$document)
  suppressWarnings(RNGkind("Mersenne-Twister", "Inversion", "Rejection"))
  want <- draw()
  suppressWarnings(RNGkind("L'Ecuyer-CMRG", "Box-Muller", "Rounding"))
  set.seed(9)
  before <- .Random.seed
  expect_identical(draw(), want)
  expect_identical(.Random.seed, before)
  # A session with no random state yet keeps its kinds and has none after.
  rm(".Random.seed", envir = globalenv())
  expect_identical(draw(), want)
  expect_false(exists(".Random.seed", globalenv(), inherits = FALSE))
  expect_identical(RNGkind(), c("L'Ecuyer-CMRG", "Box-Muller", "Rounding"))
})

test_that("the tuned weight and the clustered error of hr_ppi() are the formulas by hand", {
  yu <- c(1, 0, 1, 1, 0, 1, 1, 0); yl <- c(1, 0, 1, 0, 1); y <- c(1, 1, 1, 0, 0)
  lam <- cov(y, yl) / ((1 + 5 / 8) * var(yl))
  r <- hr_ppi(yu, yl, y)
  expect_equal(r$lambda, lam)
  expect_equal(r$se, sqrt(lam^2 * var(yu) / 8 + var(y - lam * yl) / 5))
  # Clusters over the unlabelled units, then the labelled ones.
  cl <- c("a", "a", "b", "b", "c", "c", "d", "d", "a", "b", "c", "d", "d")
  rect <- y - yl
  infl <- c((yu - mean(yu)) / 8, (rect - mean(rect)) / 5)
  se <- sqrt(4 / 3 * sum(tapply(infl, cl, sum)^2))
  r <- hr_ppi(yu, yl, y, tune = FALSE, cluster = cl)
  expect_equal(r$se, se)
  expect_equal(r$upper - r$estimate, qt(0.975, 3) * se)
})

test_that("the bootstrap error of a stratified total is the textbook one", {
  x <- c(2, 4, 7, 11, 16)
  r <- hr_ht_estimate(x, rep(5 / 20, 5), strata = rep("a", 5), estimand = "total", B = 4000, seed = 1)
  expect_equal(r$estimate, 4 * sum(x))
  expect_equal(r$se, sqrt(20^2 * (1 - 5 / 20) * var(x) / 5), tolerance = 0.05)
})

test_that("clusters, strata and coders of a reference in 64-bit integers are read as their values", {
  items <- list(q1 = "a", q2 = "b")
  codes <- data.frame(x = 1:2, y = 2:3)
  make <- function(f) {
    codes[] <- lapply(codes, f)
    hr_reference(items, 1:2, cluster = f(c(100000L, -3L)), strata = f(c(5L, 6L)), coders = codes)
  }
  got <- make(as_int64)
  want <- make(as.integer)
  expect_identical(got$cluster, c("100000", "-3"))
  expect_identical(got$strata, want$strata)
  expect_equal(got$coders, want$coders)
})
