test_that("the value in the source is required at both ends of the scale", {
  read_value <- function(source, answer) {
    path <- tempfile(fileext = ".txt")
    on.exit(unlink(path), add = TRUE)
    sentence <- paste("The measurement was", source, "units.")
    writeLines(sentence, path)
    client <- hr_mock_client(function(messages, params)
      sprintf('{"reading":%s,"reading__quote":"%s"}', answer, sentence))
    x <- gr_extract(path, gr_fields(reading = gr_field("Measurement", type = "number")),
                    client = client, require_quote = TRUE)
    x$table$reading
  }
  expect_true(is.na(read_value("1e-12", "0")))
  expect_true(is.na(read_value("1e-12", "5e-10")))
  expect_true(is.na(read_value("1000000000", "1000000001")))
  expect_identical(read_value("1e-12", "1e-12"), 1e-12)
  expect_equal(read_value("1,200", "1200"), 1200)
})

test_that("a rewrite cannot change an exact count or a small measurement", {
  guard <- harnessr:::figure_guard
  expect_false(guard("There were 1000000000 units.", "There were 1000000001 units.")$ok)
  expect_false(guard("Dose was 0.000000000001 mg.", "Dose was 0.000000000005 mg.")$ok)
  expect_true(guard("There were 1,200 units.", "There were 1200 units.")$ok)
})

test_that("proposition checks compare whole numbers and signs", {
  ok <- harnessr:::proposition_supported
  expect_false(ok("Enrollment was 120 adults.", "Enrollment was 120,000 adults."))
  expect_false(ok("Dose was 5.12 mg.", "Dose was 12.5 mg."))
  expect_false(ok("Change was 45 units.", "Change was -45 units."))
  expect_true(ok("Enrollment was 120000 adults.", "Enrollment was 120,000 adults."))
  expect_true(ok("Follow-up lasted 12 weeks.", "Follow-up lasted twelve weeks."))
})

test_that("interval agreement is invariant to the choice of units", {
  x <- cbind(rep(1:6, 10), rep(c(1, 2, 3, 4, 6, 5), 10))
  run <- function(z) hr_agreement(coders = z, level = "interval", B = 100, seed = 7)
  # For two coders each observed pair is counted twice. Expected pairs
  # are all ordered draws without replacement from the pooled labels.
  obs <- mean((x[, 1] - x[, 2])^2)
  expected <- 2 * var(as.vector(x))
  expect_equal(run(x * 1e-9)$alpha, 1 - obs / expected)
  expect_equal(run(x * 1e-9)$stats, run(x)$stats)
  expect_true(is.na(run(x * 0)$alpha))
})

test_that("a nonzero standard error scales with the observations", {
  for (k in c(1e-13, 1)) {
    p <- hr_ppi(c(0, 0), c(0, 0), c(0, k))
    expect_equal(p$se / k, 0.5)
    h <- hr_ht_estimate(c(0, k), c(0.5, 0.5), B = 100, seed = 11)
    expect_equal(h$lower / k, (1 - sqrt(0.5)) / 2)
    expect_equal(h$upper / k, (1 + sqrt(0.5)) / 2)
  }
  expect_true(is.na(hr_ht_estimate(c(1, 1), c(0.5, 0.5), B = 100)$se))
})

test_that("registering a tool leaves dynamic defaults unevaluated", {
  withr::local_seed(992)
  before <- .Random.seed
  ag_tool("review_lazy", function(i = sample.int(100, 1)) i, "Draw an index.")
  state <- harnessr:::ag_state
  on.exit(state$tools$review_lazy <- NULL, add = TRUE)
  expect_identical(.Random.seed, before)
  entry <- harnessr:::ag_state$tools$review_lazy
  expect_null(entry$tool$parameters$properties$i$default)
})

test_that("an omitted choice uses the advertised first value", {
  ag_tool("review_choice", function(how = c("fast", "full")) how, "Choose a mode.")
  state <- harnessr:::ag_state
  on.exit(state$tools$review_choice <- NULL, add = TRUE)
  entry <- harnessr:::ag_state$tools$review_choice
  expect_identical(entry$fn(list(), list())$text, entry$tool$parameters$properties$how$default)
  expect_identical(entry$fn(list(how = "full"), list())$text, "full")
})

test_that("a full fallback preserves the source and counts rejected propositions", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines("Enrollment was 120,000 adults. The trial took place in London.", f)
  for (n in c(999, 120)) {
    client <- hr_mock_client(function(messages, params)
      sprintf('{"propositions":["Enrollment was %d adults."]}', n))
    spec <- gr_segment_spec("proposition", proposition_check = "drop")
    warned <- FALSE
    z <- withCallingHandlers(gr_segment(f, spec, client = client), warning = function(w) {
      if (inherits(w, "gr_proposition_dropped")) warned <<- TRUE
      invokeRestart("muffleWarning")
    })
    expect_true(warned)
    expect_match(z$chunks$text[1], "120,000", fixed = TRUE)
    expect_equal(z$extra$propositions_dropped, 1)
    expect_equal(z$extra$propositions_unsupported, 1)
  }
})

test_that("RMSE comparisons handle large integer differences", {
  a <- rep(-1500000000L, 60)
  b <- -a
  check <- function(h) hr_alt_test(a, h, "expert", metric = "neg_rmse")
  ref <- check(data.frame(a = as.double(a), b = as.double(b), c = as.double(a)))
  expect_equal(suppressWarnings(check(data.frame(a, b, c = a)))$per_annotator, ref$per_annotator)
})

test_that("RMSE skips an empty character reviewer", {
  a <- rep(-1500000000L, 60)
  b <- -a
  check <- function(h) hr_alt_test(a, h, "expert", metric = "neg_rmse")
  ref <- check(data.frame(a = as.double(a), b = as.double(b), c = as.double(a)))
  x <- data.frame(a = as.double(a), b = as.double(b), c = as.double(a), d = NA_character_)
  expect_equal(check(x)$per_annotator, ref$per_annotator)
  expect_identical(check(x)$skipped, "d")
})

test_that("weighted estimation rejects infinite outcomes", {
  expect_error(hr_ht_estimate(c(0, Inf), c(0.5, 0.5), B = 20), class = "gr_bad_setting")
})

test_that("PPI rejects infinite labels", {
  expect_error(hr_ppi(c(0, 1), c(0, 1), c(0, Inf)), class = "gr_bad_setting")
})

test_that("agreement needs input", {
  expect_error(hr_agreement(), class = "gr_bad_setting")
})

test_that("agreement rejects infinite measurements", {
  expect_error(hr_agreement(coders = cbind(1:40, c(1:39, Inf)), level = "interval"),
               class = "gr_bad_setting")
})

test_that("cluster standard errors do not vanish after rescaling", {
  v <- c(0, 1, 2, 3) * 1e-13
  r <- harnessr:::cluster_ratio_se(v, rep(1, length(v)))
  expect_equal(unname(r$se) / 1e-13, sd(0:3) / 2)
})

test_that("an empty text column does not change numeric category order", {
  x <- rep(c(2, 10, 30), 20)
  y <- rep(c(10, 10, 30), 20)
  raters <- data.frame(x, y, blank = NA_character_)
  res <- hr_agreement(coders = raters, level = "interval", B = 0)
  expect_equal(res$categories, c(2, 10, 30))
  expect_equal(res$alpha, hr_agreement(x, y, level = "interval", B = 0)$alpha)
})

test_that("distinct inclusion probabilities select the documented estimator", {
  pi <- c(0.5, 0.5 + 5e-13)
  p <- hr_ppi(rep(0, 8), c(0, 0), c(1, 1), pi = pi, tune = FALSE)
  expect_identical(p$method, "dsl")
  expect_equal(p$estimate, sum(1 / pi) / 10)
  expect_equal(p$se, sd(c(rep(0, 8), 1 / pi)) / sqrt(10))
  equal <- hr_ppi(rep(0, 8), c(0, 0), c(1, 1), pi = c(0.5, 0.5), tune = FALSE)
  expect_identical(equal$method, "ppi")
})

test_that("a decimal middle dot keeps its value in a proposition", {
  ok <- harnessr:::proposition_supported
  text <- "The dose was 0\u00b775 mg."
  expect_true(ok(text, text))
  expect_true(ok(text, "The dose was 0.75 mg."))
  expect_false(ok(text, "The dose was 0\u00b776 mg."))
})

test_that("roundoff alone does not imply observable variation", {
  z <- rep(0.1, 30)
  ag <- hr_agreement(c(0, z), c(NA, z), level = "interval", B = 0)
  expect_true(is.na(ag$alpha))
  x <- c(0.1, 0.1, -0.1, -0.1)
  for (method in c("mean", "total", "ratio")) {
    den <- if (method == "ratio") rep(1, 4)
    h <- hr_ht_estimate(x, rep(0.3, 4), strata = sign(x), estimand = method, den = den, B = 40)
    expect_true(is.na(h$se))
  }
  same <- rep(0.1, 3)
  weighted <- hr_ppi(same, same, same, pi = c(0.1, 0.3, 0.5), tune = FALSE)
  expect_true(is.na(weighted$se))
  fixed <- hr_ppi(rep(0, 3), c(0.1, 0.2, 0.3), c(0.2, 0.3, 0.4), tune = FALSE)
  expect_true(is.na(fixed$se))
})

test_that("qualified and parenthesized choices retain their first default", {
  state <- harnessr:::ag_state
  on.exit(state$tools$review_modes <- NULL, add = TRUE)
  ag_tool("review_modes", function(a = base::c("x", "y"), b = (c("one", "two")),
                                    mode = c("slow", "fast")) paste(a, b, mode),
          "Show defaults.", args = list(mode = list(type = "string",
            enum = list("slow", "fast"), default = "fast")))
  fn <- state$tools$review_modes$fn
  expect_identical(fn(list(), list())$text, "x one fast")
  expect_false(fn(list(a = "invalid"), list())$ok)
  expect_false(fn(list(b = "invalid"), list())$ok)
  expect_identical(fn(list(mode = "slow"), list())$text, "x one slow")
})

test_that("a short proposition reads decimal commas in the language of its batch", {
  ok <- harnessr:::proposition_supported
  batch <- "Dose: 12,5 mg. La dose est en fonction du poids."
  expect_true(ok("Dose: 12,5 mg.", batch))
  expect_false(ok("Dose: 125 mg.", batch))
})

test_that("cancellation in clustered and weighted corrections preserves a zero variance", {
  clustered <- hr_ppi(rep(0, 3), rep(0, 12), rep(c(0.1, 0.2, -0.2, -0.1), 3),
                      cluster = c(1:3, rep(1:3, each = 4)))
  expect_true(is.na(clustered$se))
  pi <- c(0.25, 0.5, 0.125)
  yl <- rep(0.3, 3)
  weighted <- hr_ppi(rep(0, 3), yl, yl * (1 - pi), pi = pi, tune = FALSE)
  expect_true(is.na(weighted$se))
  small <- hr_ppi(rep(0, 4), rep(0, 4), c(-1, -1, 1, 1) * 1e-18,
                  cluster = rep(c(1, 1, 2, 2), 2))
  expect_equal(small$se / 1e-18, 1)
})
