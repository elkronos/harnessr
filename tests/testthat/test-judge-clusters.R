# Clustered intervals for judges and PPI, and model families.

drop_model <- function(id) {
  st <- harnessr:::hr_state
  reg <- st$models
  reg[[id]] <- NULL
  st$models <- reg
}

clustered_data <- function(C = 40, m = 25, seed = 11) {
  set.seed(seed)
  cl <- rep(seq_len(C), each = m)
  # A strong cluster effect: each cluster has its own base rate.
  p <- stats::plogis(stats::rnorm(C, 0, 2))[cl]
  truth <- stats::rbinom(C * m, 1, p)
  judge <- ifelse(stats::runif(C * m) < 0.85, truth, 1 - truth)
  list(cl = cl, truth = truth, judge = judge)
}

test_that("hr_ppi with clusters widens the interval on clustered data", {
  d <- clustered_data()
  lab <- seq(1, length(d$truth), by = 4)
  plain <- hr_ppi(d$judge[-lab], d$judge[lab], d$truth[lab])
  clus <- hr_ppi(d$judge[-lab], d$judge[lab], d$truth[lab],
                 cluster = c(d$cl[-lab], d$cl[lab]))
  expect_equal(clus$estimate, plain$estimate)
  expect_gt(clus$se, plain$se * 1.5)
  expect_identical(clus$method, "ppi++ clustered")
  expect_identical(clus$clusters, 40L)
  expect_false("clusters" %in% names(plain))
  expect_equal(clus$upper - clus$estimate, stats::qt(0.975, 39) * clus$se)
})

test_that("clusters of one unit each give about the unclustered standard error", {
  set.seed(5)
  truth <- stats::rbinom(600, 1, 0.4)
  judge <- ifelse(stats::runif(600) < 0.8, truth, 1 - truth)
  lab <- 1:150
  plain <- hr_ppi(judge[-lab], judge[lab], truth[lab], tune = FALSE)
  each <- hr_ppi(judge[-lab], judge[lab], truth[lab], tune = FALSE, cluster = c(151:600, 1:150))
  expect_equal(each$se, plain$se, tolerance = 0.02)
  pi <- rep(c(0.2, 0.6), 75)
  dsl <- hr_ppi(judge[-lab], judge[lab], truth[lab], pi = pi)
  dsl_c <- hr_ppi(judge[-lab], judge[lab], truth[lab], pi = pi, cluster = c(151:600, 1:150))
  expect_identical(dsl_c$method, "dsl tuned clustered")
  expect_equal(dsl_c$se, dsl$se, tolerance = 0.02)
})

test_that("bad clusters are refused", {
  expect_error(hr_ppi(c(1, 0, 1), c(1, 0), c(1, 1), cluster = 1:4), class = "gr_bad_setting")
  expect_error(hr_ppi(c(1, 0, 1), c(1, 0), c(1, 1), cluster = c(1, 1, 1, NA, 2)),
               class = "gr_bad_setting")
  expect_error(hr_ppi(c(1, 0, 1), c(1, 0), c(1, 1), cluster = rep("a", 5)),
               "two clusters", class = "gr_bad_setting")
  expect_error(hr_judge_ppi(c(1, 0, 1, 1), c(1, NA, NA, 0), cluster = 1:3),
               class = "gr_bad_setting")
})

test_that("hr_judge_ppi passes the items' clusters in hr_ppi's order", {
  d <- clustered_data(seed = 3)
  human <- rep(NA, length(d$truth))
  lab <- seq(2, length(d$truth), by = 5)
  human[lab] <- d$truth[lab]
  a <- hr_judge_ppi(d$judge, human, cluster = d$cl)
  b <- hr_ppi(d$judge[-lab], d$judge[lab], d$truth[lab], cluster = c(d$cl[-lab], d$cl[lab]))
  expect_equal(a$se, b$se)
  expect_equal(a$estimate, b$estimate)
  expect_gt(a$se, hr_judge_ppi(d$judge, human)$se)
})

test_that("hr_judge_validate adds clustered intervals and keeps the record's hash", {
  cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                         mode = "grade")
  set.seed(9)
  cl <- rep(1:30, each = 8)
  # Cluster-level agreement: whole clusters where the judge is wrong.
  human <- rep(c(TRUE, FALSE), 120)
  bad_cluster <- cl %in% c(3, 7, 11, 19, 23)
  judge <- ifelse(bad_cluster, !human, human)
  lab <- data.frame(judge = judge, human = human)
  plain <- hr_judge_validate(cfg, lab, B = 400, seed = 2)
  clus <- hr_judge_validate(cfg, lab, B = 400, seed = 2, cluster = cl)
  expect_null(plain$clustered)
  # The hash covers the fields up to validated_at, so `clustered` leaves it
  # as it would be without clusters.
  bare <- clus
  bare$clustered <- NULL
  expect_identical(harnessr:::validation_hash(bare), clus$hash)
  expect_s3_class(clus$clustered, "data.frame")
  expect_identical(clus$clustered$statistic, c("kappa", "sensitivity", "specificity"))
  expect_equal(clus$clustered$estimate[2], plain$sensitivity$estimate)
  expect_equal(clus$clustered$estimate[1], plain$kappa$estimate, tolerance = 1e-8)
  w <- function(r) r$upper - r$lower
  expect_gt(w(clus$clustered[2, ]), w(plain$sensitivity))
  expect_identical(clus$clustered$clusters[1], 30L)
  expect_output(print(clus), "clustered \\(30 clusters")
  again <- hr_judge_validate(cfg, lab, B = 400, seed = 2, cluster = cl)
  expect_identical(again$clustered, clus$clustered)
  expect_error(hr_judge_validate(cfg, lab, B = 400, cluster = cl[-1]), class = "gr_bad_setting")
})

test_that("models carry a family, from the registry or the id's prefix", {
  expect_identical(harnessr:::model_family("gpt-4o"), "openai")
  expect_identical(harnessr:::model_family("chatgpt-4o-latest"), "openai")
  expect_identical(harnessr:::model_family("claude-opus-5-5"), "anthropic")
  expect_identical(harnessr:::model_family("anthropic/claude-sonnet-5-5"), "anthropic")
  expect_identical(harnessr:::model_family("gemini-3-pro"), "google")
  expect_true(is.na(harnessr:::model_family("mystery-model")))
  expect_identical(hr_model_info("gpt-4o")$family, "openai")
  expect_true("family" %in% names(hr_models()))

  hr_register_model("house-model-1", context_window = 32000, max_output = 4000,
                    family = "House")
  on.exit(drop_model("house-model-1"), add = TRUE)
  expect_identical(harnessr:::model_family("house-model-1"), "house")
  expect_identical(hr_model_info("house-model-1")$family, "house")
  hr_register_model("house-model-1", family = "other")
  expect_identical(harnessr:::model_family("house-model-1"), "other")
  expect_error(hr_register_model("house-model-2", context_window = 32000, max_output = 4000,
                                 family = "two words"), class = "gr_bad_setting")
})

test_that("a benchmark warns when the judge shares a family with the judged model", {
  hr_register_model("fam-a-1", context_window = 32000, max_output = 4000, family = "fama")
  hr_register_model("fam-a-2", context_window = 32000, max_output = 4000, family = "fama")
  hr_register_model("fam-b-1", context_window = 32000, max_output = 4000, family = "famb")
  on.exit(for (m in c("fam-a-1", "fam-a-2", "fam-b-1")) drop_model(m), add = TRUE)
  traced <- function(model) {
    tr <- hr_trace()
    hr_call(hr_mock_client(function(m, p) "4"), "2 + 2?", model = model, trace = tr)
    tr
  }
  expect_warning(harnessr:::warn_judge_family(list(traced("fam-a-1")), "fam-a-2"),
                 class = "hr_judge_same_family")
  expect_silent(harnessr:::warn_judge_family(list(traced("fam-b-1")), "fam-a-2"))
  # A run judged by its own model is self-judged, not a family warning.
  expect_silent(harnessr:::warn_judge_family(list(traced("fam-a-2")), "fam-a-2"))
  expect_silent(harnessr:::warn_judge_family(list(traced("fam-a-1")), NULL))
})

test_that("a rate that is the same in every resample of clusters has no interval", {
  cfg <- hr_judge_config("mock-model", "Is the answer right?", mode = "grade")
  human <- rep(c(TRUE, FALSE), each = 60)
  judge <- human
  judge[61:66] <- TRUE
  labels <- data.frame(judge = judge, human = human, consistent = TRUE)
  cl <- c(rep(1:30, each = 2), rep(1:30, each = 2))
  v <- hr_judge_validate(cfg, labels, cluster = cl, B = 200)
  sens <- v$clustered[v$clustered$statistic == "sensitivity", ]
  expect_equal(sens$estimate, 1)
  expect_true(is.na(sens$lower) && is.na(sens$upper))
  spec <- v$clustered[v$clustered$statistic == "specificity", ]
  expect_lt(spec$lower, spec$upper)
  out <- utils::capture.output(print(v))
  at <- grep("  clustered (30 clusters", out, fixed = TRUE)
  expect_match(out[at + 2L], "sensitivity: +1.000, no interval \\(the bootstrap gave no interval\\)")
  # The record's file keeps the missing bounds.
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  hr_judge_validation_save(v, f)
  expect_equal(hr_judge_validation_read(f)$clustered, v$clustered)
  # Admission reads the Wilson bound and says why.
  a <- hr_judge_admit(v, sens_min = 0.9, spec_min = 0.7)
  expect_equal(a$conditions$value[1], v$sensitivity$lower)
  expect_match(a$conditions$reason[1], "cluster bootstrap gave no interval", fixed = TRUE)
})
