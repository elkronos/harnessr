# test-core-bench.R: arms, references, scorers and hr_benchmark() against
# mock clients.

# Four items in two clusters, every item on the test split.
bench_ref <- function(split = "test") {
  hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
               labels = c("Paris", "Lima", "N'Djamena", "Suva"),
               cluster = c("a", "a", "b", "b"), split = split)
}

# Answers every country right except Chad, which it spells without the
# apostrophe.
capital_client <- function() {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
  hr_mock_client(function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  })
}

ask_arm <- function(name = "ask") {
  hr_arm(name, function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
}

# ---- hr_arm ------------------------------------------------------------------

test_that("hr_arm validates its arguments and hashes what makes the arm", {
  a <- hr_arm("a", function(item, ctx) "x", params = list(k = 1))
  expect_s3_class(a, "hr_arm")
  expect_identical(nchar(a$hash), 64L)
  b <- hr_arm("a", function(item, ctx) "x", params = list(k = 2))
  expect_false(identical(a$hash, b$hash))
  expect_error(hr_arm("", function(item, ctx) 1), class = "hr_bad_arm")
  expect_error(hr_arm("a", "not a function"), class = "hr_bad_arm")
  expect_error(hr_arm("a", function(item) 1), class = "hr_bad_arm")
  expect_error(hr_arm("a", function(item, ctx) 1, params = list(1)), class = "hr_bad_arm")
  expect_error(hr_arm("a", function(item, ctx) 1, derived_from = "a"), class = "hr_bad_arm")
  expect_identical(hr_arm("b", function(...) 1, derived_from = a)$derived_from, "a")
  expect_output(print(a), "<hr_arm a> version 0.0.1")
  # `run` has no default: an arm that answers nothing is a mistake.
  expect_error(hr_arm("x"), class = "hr_bad_arm")
})

test_that("an arm from a factory keeps its hash through saveRDS and is accepted", {
  make <- function(p) hr_arm(paste0("arm_", p), function(item, ctx) paste(p, item))
  x <- make("x")
  # The hash rests on the code and the value of `p`, not on where the
  # closure lives, so a second build of the same arm matches it.
  expect_identical(make("x")$hash, x$hash)
  expect_false(identical(make("y")$hash, x$hash))
  f <- tempfile(fileext = ".rds")
  on.exit(unlink(f), add = TRUE)
  saveRDS(x, f)
  back <- readRDS(f)
  expect_identical(back$hash, x$hash)
  ref <- hr_reference(list(q1 = "France"), "x France", "a", split = "test")
  b <- hr_benchmark(back, ref, runs = 5, client = NULL)
  expect_identical(b$correct, rep(TRUE, 5))
  expect_identical(attr(b, "arms")$hash, x$hash)
})

test_that("an arm derived from one outside the benchmark warns", {
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  child <- hr_arm("child", function(item, ctx) "Paris", derived_from = "parent")
  expect_warning(hr_benchmark(child, ref, runs = 5, client = NULL),
                 class = "hr_unknown_parent_arm")
})

test_that("hr_benchmark refuses repeated arm names and arms changed after they were built", {
  ref <- bench_ref()
  cl <- capital_client()
  expect_error(hr_benchmark(list(ask_arm(), ask_arm()), ref, client = cl),
               class = "hr_bad_arm")
  a <- ask_arm()
  a$version <- "9"
  expect_error(hr_benchmark(a, ref, client = cl), class = "hr_bad_arm")
})

# ---- hr_reference ------------------------------------------------------------

test_that("hr_reference checks lengths, ids, splits and inclusion probabilities", {
  ref <- bench_ref()
  expect_s3_class(ref, "hr_reference")
  expect_identical(ref$ids, c("q1", "q2", "q3", "q4"))
  expect_identical(ref$split, rep("test", 4))
  expect_identical(ref$inclusion_prob, rep(1, 4))
  expect_identical(nchar(ref$hash), 64L)
  expect_identical(ref$items$q3, "Chad")
  # Left as the default, every item is on dev.
  expect_identical(hr_reference(c("x", "y"), c(1, 2), "c")$split, c("dev", "dev"))
  # Ids as their own payloads; a named character vector maps ids to payloads.
  expect_identical(hr_reference(c("x", "y"), c(1, 2), "c")$items, list(x = "x", y = "y"))
  expect_identical(hr_reference(c(x = "p", y = "q"), c(1, 2), "c")$items,
                   list(x = "p", y = "q"))
  expect_error(hr_reference(list("a", "b"), 1:2, "c"), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "x"), 1:2, "c"), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:3, "c"), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, c("c", "d", "e")), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, c("c", NA)), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", split = "train"),
               class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", split = c("dev", "test", "test")),
               class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", inclusion_prob = 0),
               class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", inclusion_prob = c(0.5, 1.2)),
               class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", strata = "s"), class = "hr_bad_reference")
  expect_error(hr_reference(c("x", "y"), 1:2, "c", coders = matrix(1, 3, 2)),
               class = "hr_bad_reference")
  ok <- hr_reference(c("x", "y"), 1:2, "c", split = c("dev", "test"),
                     inclusion_prob = c(0.5, 1), strata = c("s1", "s2"),
                     coders = cbind(ann = 1:2, bo = c(1L, 1L)))
  expect_identical(ok$inclusion_prob, c(0.5, 1))
  expect_identical(names(ok$coders), c("ann", "bo"))
  expect_output(print(ok), "2 item\\(s\\) in 1 cluster\\(s\\)")
})

test_that("the content hash follows the content, and a changed reference is refused", {
  a <- bench_ref()
  expect_identical(a$hash, bench_ref()$hash)
  expect_false(identical(a$hash, bench_ref(split = "dev")$hash))
  a$labels$q1 <- "Lyon"
  expect_error(hr_benchmark(ask_arm(), a, runs = 5, client = capital_client()),
               class = "hr_bad_reference")
})

test_that("a scored reference is locked, with every copy and every reference grown from it", {
  ref <- bench_ref()
  grown <- hr_reference_add(ref, list(q5 = "Chile"), "Santiago", "c", split = "test")
  expect_identical(grown$ids, c("q1", "q2", "q3", "q4", "q5"))
  expect_false(identical(grown$hash, ref$hash))
  expect_error(hr_reference_add(ref, list(q1 = "Chile"), "Santiago", "c"),
               class = "hr_bad_reference")
  copy <- ref
  hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client())
  expect_error(hr_reference_add(ref, list(q6 = "Peru"), "Lima", "a"),
               class = "hr_reference_locked")
  expect_error(hr_reference_add(copy, list(q6 = "Peru"), "Lima", "a"),
               class = "hr_reference_locked")
  expect_error(hr_reference_add(grown, list(q6 = "Peru"), "Lima", "a"),
               class = "hr_reference_locked")
  expect_output(print(ref), "locked")
})

# ---- scorers -----------------------------------------------------------------

test_that("the exact scorer folds case and white space and sorts out non-answers", {
  s <- hr_scorer_exact()
  expect_identical(s$name, "exact_normalised")
  expect_identical(s$fn(NULL, "  PARIS\n", "Paris"),
                   list(correct = TRUE, outcome = "paris", failure_kind = NA_character_))
  expect_identical(s$fn(NULL, "New  York", "new york")$correct, TRUE)
  expect_identical(s$fn(NULL, "Lyon", "Paris")$failure_kind, "wrong")
  # Several accepted answers.
  expect_true(s$fn(NULL, "NYC", list(c("New York", "NYC")))$correct)
  expect_identical(s$fn(NULL, "", "Paris")$failure_kind, "parse_failure")
  expect_identical(s$fn(NULL, NULL, "Paris")$failure_kind, "parse_failure")
  expect_identical(s$fn(NULL, c(4, 2), "Paris")$failure_kind, "parse_failure")
  expect_identical(s$fn(NULL, "not_in_document", "Paris")$failure_kind, "not_in_document")
  expect_true(s$fn(NULL, "NOT_IN_DOCUMENT", "NOT_IN_DOCUMENT")$correct)
  expect_identical(s$fn(NULL, list(answer = "x", failure_kind = "refusal"), "x")$failure_kind,
                   "refusal")
  expect_true(s$fn(NULL, list(answer = "Paris"), "Paris")$correct)
  failed <- structure(list(ok = FALSE, text = "Paris"), class = "gr_result")
  expect_identical(s$fn(NULL, failed, "Paris")$failure_kind, "error")
  expect_true(is.na(s$fn(NULL, "Paris", NA)$correct))
  # Without folding, case counts.
  strict <- hr_scorer_exact(normalise = FALSE)
  expect_identical(strict$name, "exact")
  expect_false(strict$fn(NULL, "paris", "Paris")$correct)
  expect_error(hr_scorer_exact(normalise = NA), class = "hr_bad_scorer")
})

test_that("hr_scorer checks its function and the benchmark holds scorers to the contract", {
  expect_error(hr_scorer("x", "s"), class = "hr_bad_scorer")
  expect_error(hr_scorer(function(item, output) TRUE, "s"), class = "hr_bad_scorer")
  expect_error(hr_scorer(function(item, output, label) TRUE, ""), class = "hr_bad_scorer")
  ref <- bench_ref()
  cl <- capital_client()
  run <- function(fn) hr_benchmark(ask_arm(), ref, runs = 5, client = cl,
                                   scorer = hr_scorer(fn, "custom"))
  expect_error(run(function(item, output, label) TRUE), class = "hr_bad_scorer")
  expect_error(run(function(item, output, label) list(correct = "yes")),
               class = "hr_bad_scorer")
  expect_error(run(function(item, output, label) list(correct = FALSE, failure_kind = "odd")),
               class = "hr_bad_scorer")
  expect_error(run(function(item, output, label) list(correct = TRUE, failure_kind = "wrong")),
               class = "hr_bad_scorer")
  # A wrong output with no reason is "wrong"; a reason beside NA counts wrong.
  b <- run(function(item, output, label) {
    if (identical(item, "Peru")) list(correct = NA, outcome = "x", failure_kind = "refusal")
    else list(correct = FALSE)
  })
  expect_identical(unique(b$failure_kind[b$item == "q1"]), "wrong")
  expect_identical(unique(b$failure_kind[b$item == "q2"]), "refusal")
  expect_false(any(b$correct))
  expect_identical(unique(b$outcome[b$item == "q2"]), "x")
})

# ---- hr_benchmark ------------------------------------------------------------

test_that("hr_benchmark returns one row per cluster x item x arm x run", {
  ref <- bench_ref()
  # The two arms differ only in name, which hr_benchmark() says.
  expect_warning(b <- hr_benchmark(list(ask_arm("one"), ask_arm("two")), ref, runs = 5,
                                   client = capital_client()), class = "hr_same_config")
  expect_s3_class(b, "hr_bench")
  expect_identical(nrow(b), 4L * 2L * 5L)
  expect_identical(names(b), c(
    "cluster", "item", "arm", "run", "split", "correct", "outcome", "failure_kind",
    "tokens_in", "tokens_out", "tokens_reasoning", "tokens_cached", "usd", "usd_provenance",
    "seconds", "draw_index", "ledger_id", "self_judged", "reportable", "priced", "as_of",
    "certain"))
  expect_identical(b$cluster, rep(c("a", "b"), each = 20))
  expect_identical(b$item, rep(c("q1", "q2", "q3", "q4"), each = 10))
  expect_identical(b$arm, rep(rep(c("one", "two"), each = 5), 4))
  expect_identical(b$run, rep(1:5, 8))
  expect_identical(b$correct, b$item != "q3")
  expect_identical(b$failure_kind, ifelse(b$item == "q3", "wrong", NA_character_))
  expect_identical(unique(b$outcome[b$item == "q3"]), "ndjamena")
  expect_true(all(b$tokens_in > 0L & b$tokens_out > 0L))
  expect_identical(b$usd, rep(0, 40))
  expect_true(all(b$usd_provenance %in% c("counted", "estimated")))
  expect_true(all(b$reportable))
  expect_false(anyDuplicated(b$ledger_id) > 0)
  # Every row's trace is kept under its ledger id, and its steps carry it in
  # the benchmark's trace.
  traces <- attr(b, "traces")
  expect_identical(names(traces), b$ledger_id)
  expect_identical(traces[[7]]$calls, 1L)
  tr <- attr(b, "trace")
  expect_identical(tr$calls, 40L)
  expect_identical(vapply(tr$steps, function(s) s$ledger_id, ""), b$ledger_id)
  expect_identical(attr(b, "arms")$arm, c("one", "two"))
  expect_identical(attr(b, "reference_hash"), ref$hash)
  out <- capture.output(print(b))
  expect_true(any(grepl("2 arm\\(s\\) x 4 item\\(s\\) in 2 cluster\\(s\\) x 5 run\\(s\\)", out)))
  expect_true(any(grepl("^ one +0\\.750 +20 +5", out)))
  expect_true(any(grepl("Descriptive only", out)))
  # A column subset prints as a plain table.
  expect_output(print(b[1:2, c("item", "run")]), "q1")
})

test_that("each run is its own draw, numbered 1 to runs, and reaches the request", {
  seen <- integer(0)
  cl <- hr_mock_client(function(messages, params) {
    seen[length(seen) + 1L] <<- params$draw_index
    "Paris"
  })
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  b <- hr_benchmark(ask_arm(), ref, runs = 7, client = cl)
  expect_identical(b$draw_index, 1:7)
  expect_identical(seen, 1:7)
  # Under a cache the seven draws are seven entries, and a second benchmark
  # reads them back as the same seven distinct draws.
  n <- 0
  counting <- hr_mock_client(function(messages, params) {
    n <<- n + 1
    paste("Paris", n)
  })
  d <- tempfile("bench-cache-")
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  cached <- hr_cache_client(counting, hr_cache(d))
  first <- hr_benchmark(ask_arm(), ref, runs = 5, client = cached)
  again <- hr_benchmark(ask_arm(), ref, runs = 5, client = cached)
  expect_identical(first$outcome, paste("paris", 1:5))
  expect_identical(again$outcome, first$outcome)
  expect_identical(again$usd_provenance, rep("none", 5))
})

test_that("an arm whose runs are copies of one stored reply is refused", {
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  d <- tempfile("bench-cache-")
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  cached <- hr_cache_client(hr_mock_client(function(m, p) "Paris"), hr_cache(d))
  # The same draw index on every run: run 2 is the cache entry run 1 wrote.
  fixed <- hr_arm("fixed", function(item, ctx) {
    hr_call(ctx$client, paste0("Capital of ", item), trace = ctx$trace, draw_index = 1)$text
  })
  expect_error(hr_benchmark(fixed, ref, runs = 5, client = cached),
               class = "hr_duplicate_draw")
  # One run cannot repeat an earlier one.
  expect_silent(suppressWarnings(hr_benchmark(fixed, ref, runs = 1, client = cached)))
  # A request that names no draw index takes the run's from ctx$trace.
  undrawn <- hr_arm("undrawn", function(item, ctx) {
    hr_call(ctx$client, paste0("Capital of ", item), trace = ctx$trace)$text
  })
  expect_identical(hr_benchmark(undrawn, ref, runs = 5, client = cached)$draw_index, 1:5)
})

test_that("a reply whose response id repeats across runs is refused", {
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  same_id <- hr_mock_client(function(m, p) {
    harnessr:::gr_result(TRUE, text = "Paris", response_id = "resp_1")
  })
  expect_error(hr_benchmark(ask_arm(), ref, runs = 5, client = same_id),
               class = "hr_duplicate_draw")
  fresh_id <- hr_mock_client(function(m, p) {
    harnessr:::gr_result(TRUE, text = "Paris",
                         response_id = paste0("resp_", p$draw_index))
  })
  fresh <- hr_benchmark(ask_arm(), ref, runs = 5, client = fresh_id)
  expect_identical(fresh$correct, rep(TRUE, 5))
})

test_that("a replay that runs out of draws and repeats one is refused", {
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  recorded <- suppressWarnings(hr_benchmark(ask_arm(), ref, runs = 2,
                                            client = capital_client()))
  rec <- attr(recorded, "trace")
  # The recording holds draws 1 and 2; draws 3 to 5 would repeat draw 2.
  replay <- hr_replay_client(rec, on_exhausted = "flag")
  expect_error(hr_benchmark(ask_arm(), ref, runs = 5, client = replay),
               class = "hr_duplicate_draw")
  # Within what was recorded, the replay gives the recorded draws.
  again <- suppressWarnings(hr_benchmark(ask_arm(), ref, runs = 2,
                                         client = hr_replay_client(rec)))
  expect_identical(again$outcome, c("paris", "paris"))
  expect_identical(again$usd_provenance, c("none", "none"))
})

test_that("an item with no label is NA on every run and left out of accuracy", {
  ref <- hr_reference(list(q1 = "France", q2 = "Peru"), c("Paris", NA), "a", split = "test")
  # Draws 1 and 2 come back empty (parse failures), the rest answer Paris.
  cl <- hr_mock_client(function(messages, params) {
    if (params$draw_index <= 2) "" else "Paris"
  })
  b <- hr_benchmark(ask_arm(), ref, runs = 5, client = cl)
  q2 <- b[b$item == "q2", ]
  expect_identical(q2$correct, rep(NA, 5))
  expect_identical(q2$failure_kind, c("parse_failure", "parse_failure", NA, NA, NA))
  expect_identical(b$correct[b$item == "q1"], c(FALSE, FALSE, TRUE, TRUE, TRUE))
  out <- capture.output(print(b))
  expect_true(any(grepl("^ ask +0\\.600 ", out)))
  # A budget stop or an error on an unlabelled item is NA as well.
  broken <- hr_arm("broken", function(item, ctx) stop("no route"))
  e <- hr_benchmark(broken, ref, runs = 5, client = NULL)
  expect_identical(e$correct, rep(c(FALSE, NA), each = 5))
  expect_identical(e$failure_kind, rep("error", 10))
})

test_that("rows on the dev split are not reportable", {
  ref <- hr_reference(list(q1 = "France", q2 = "Peru", q3 = "Chad"),
                      c("Paris", "Lima", "N'Djamena"), c("a", "a", "b"),
                      split = c("dev", "test", "calibration"))
  b <- hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                    split = c("dev", "test"))
  expect_identical(unique(b$item), c("q1", "q2"))
  expect_identical(b$reportable, rep(c(FALSE, TRUE), each = 5))
  expect_identical(b$split, rep(c("dev", "test"), each = 5))
  expect_output(print(b), "5 row\\(s\\) on the dev split are not reportable")
  # q1 (dev) is right every run and q2 (test) too, but only q2 is accuracy:
  # make the dev item wrong to see that it stays out.
  wrong_dev <- hr_mock_client(function(messages, params) {
    if (grepl("France", messages[[1]]$content)) "Lyon" else "Lima"
  })
  w <- hr_benchmark(ask_arm(), ref, runs = 5, client = wrong_dev, split = c("dev", "test"))
  out <- capture.output(print(w))
  expect_true(any(grepl("^ arm +accuracy +dev ", out)))
  expect_true(any(grepl("^ ask +1\\.000 +0\\.000 ", out)))
  # The default is the test split alone.
  expect_identical(unique(hr_benchmark(ask_arm(), ref, runs = 5,
                                       client = capital_client())$item), "q2")
  expect_error(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                            split = "final"), class = "hr_bad_reference")
  expect_error(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                            split = "train"), class = "gr_bad_setting")
})

test_that("the governor holds the whole benchmark, and refused runs are budget stops", {
  ref <- bench_ref()
  expect_warning(b <- hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                                   governor = hr_governor(max_calls = 7)),
                 class = "hr_budget_stopped")
  expect_identical(nrow(b), 20L)
  expect_identical(attr(b, "trace")$calls, 7L)
  expect_identical(b$failure_kind[8:20], rep("budget_stop", 13))
  expect_false(any(b$correct[8:20]))
  expect_true(all(b$correct[1:7]))
  expect_true(all(is.na(b$outcome[8:20])))
  expect_identical(b$tokens_in[8:20], rep(0L, 13))
  expect_true(attr(b, "trace")$budget_stop)
  expect_identical(attr(b, "trace")$stop_reason, "calls")
  expect_output(print(b), "budget_stop")
  # An arm that turns a refusal into an error is a budget stop too.
  stopping <- hr_arm("stopping", function(item, ctx) {
    withCallingHandlers(ctx$call(paste0("Capital of ", item))$text,
                        hr_budget_refused = function(cnd) stop(cnd))
  })
  expect_warning(b <- hr_benchmark(stopping, ref, runs = 5, client = capital_client(),
                                   governor = hr_governor(max_calls = 2)),
                 class = "hr_budget_stopped")
  expect_identical(b$failure_kind[3:20], rep("budget_stop", 18))
})

test_that("a benchmark warns when its limits stop runs, and says which", {
  ref <- bench_ref()
  catch <- function(expr) tryCatch(expr, hr_budget_stopped = function(w) conditionMessage(w))
  # A governor passed in: the count, the limit and the first stopped run are
  # named, and nothing is said about hr_options().
  w <- catch(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                          governor = hr_governor(max_calls = 7)))
  b <- suppressWarnings(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                                     governor = hr_governor(max_calls = 7)))
  first <- which(b$failure_kind == "budget_stop")[1]
  expect_match(w, "^13 of 20 runs were stopped by the benchmark's limits \\(calls: 13\\)\\. All of them are counted wrong")
  expect_match(w, sprintf("The first was item '%s', arm 'ask', run %d.", b$item[first], b$run[first]),
               fixed = TRUE)
  expect_false(grepl("hr_options", w, fixed = TRUE))

  # No governor: the limits are hr_options()'s, and the warning gives the
  # option that stopped the runs and how to set limits for the benchmark.
  old <- hr_options(max_calls = 7L, max_cost_usd = 5, max_output_tokens = NULL,
                    max_tokens_total = NULL)
  on.exit(hr_options(old), add = TRUE)
  w <- catch(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client()))
  expect_match(w, "The limits came from hr_options() (max_calls 7).", fixed = TRUE)
  expect_match(w, "governor = hr_governor(...)", fixed = TRUE)
  # Large limits are written out, not as 1e+05.
  hr_options(max_calls = 100000L, max_output_tokens = 5L)
  out_arm <- hr_arm("out", function(item, ctx) {
    ctx$call(paste0("Capital of ", item), max_output = 50)$text
  })
  w <- catch(hr_benchmark(out_arm, ref, runs = 5, client = capital_client()))
  # A limit on each request is named with its own option, and the advice
  # about limits for the whole benchmark, which would not help, is left out.
  expect_match(w, "(output: 20)", fixed = TRUE)
  expect_match(w, "The limits came from hr_options() (max_output_tokens 5).", fixed = TRUE)
  expect_false(grepl("whole benchmark", w, fixed = TRUE))
  hr_options(max_output_tokens = NULL, max_tokens_total = 1)
  w <- catch(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client()))
  expect_match(w, "(tokens: 20)", fixed = TRUE)
  expect_match(w, "(max_tokens_total 1)", fixed = TRUE)
  hr_options(old)
  expect_null(hr_options("max_tokens_total"))

  # Runs on the dev split or on unlabelled items are not counted wrong, and
  # the warning says how many of the stopped runs are.
  mixed <- hr_reference(items = list(q1 = "France", q2 = "Peru"), labels = list(NA, "Lima"),
                        cluster = c("a", "b"), split = "test")
  w <- catch(hr_benchmark(ask_arm(), mixed, runs = 5, client = capital_client(),
                          governor = hr_governor(max_calls = 2)))
  expect_match(w, "8 of 10 runs were stopped", fixed = TRUE)
  expect_match(w, paste0("5 of them are counted wrong in the accuracy, intervals and comparisons; ",
                         "the others are on the dev split or on items with no label."), fixed = TRUE)
  dev <- catch(hr_benchmark(ask_arm(), bench_ref("dev"), runs = 5, client = capital_client(),
                            split = "dev", governor = hr_governor(max_calls = 2)))
  expect_match(dev, "18 of 20 runs were stopped", fixed = TRUE)
  expect_match(dev, "0 of them are counted wrong", fixed = TRUE)

  # Runs stopped by different limits are counted by limit, in the order
  # they first stopped a run.
  rows <- data.frame(item = c("q1", "q2", "q3", "q4"), arm = "a", run = 1:4,
                     failure_kind = c(NA, "budget_stop", "budget_stop", "budget_stop"),
                     correct = c(TRUE, FALSE, FALSE, FALSE), reportable = TRUE)
  w <- catch(harnessr:::warn_budget_stops(rows, c(NA, "cost", "tokens", "cost"),
                                          hr_governor(), FALSE))
  expect_match(w, "3 of 4 runs were stopped by the benchmark's limits (cost: 2, tokens: 1).",
               fixed = TRUE)
  expect_match(w, "The first was item 'q2', arm 'a', run 2.", fixed = TRUE)

  # Within the limits there is no warning.
  expect_no_warning(hr_benchmark(ask_arm(), ref, runs = 5, client = capital_client(),
                                 governor = hr_governor(max_calls = 100)))
})

test_that("an arm that fails is recorded as an error with its message in the run's trace", {
  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  broken <- hr_arm("broken", function(item, ctx) stop("no route"))
  b <- hr_benchmark(broken, ref, runs = 5, client = NULL)
  expect_identical(b$failure_kind, rep("error", 5))
  expect_identical(b$correct, rep(FALSE, 5))
  st <- attr(b, "traces")[[1]]$steps[[1]]
  expect_identical(st$label, "bench.error")
  expect_identical(st$detail$message, "no route")
})

test_that("fewer than five runs warns, and the arms' random stream is private and seeded", {
  ref <- hr_reference(list(q1 = "x", q2 = "y"), c("1", "2"), "a", split = "test")
  dice <- hr_arm("dice", function(item, ctx) as.character(sample(1:2, 1)))
  expect_warning(hr_benchmark(dice, ref, runs = 2, client = NULL), class = "hr_few_runs")
  set.seed(99)
  before <- stats::runif(1)
  set.seed(99)
  a <- hr_benchmark(dice, ref, runs = 5, client = NULL, seed = 3)
  expect_identical(stats::runif(1), before)
  b <- hr_benchmark(dice, ref, runs = 5, client = NULL, seed = 3)
  expect_identical(a$outcome, b$outcome)
  expect_error(hr_benchmark(dice, ref, runs = 0, client = NULL), class = "gr_bad_setting")
  expect_error(hr_benchmark(dice, ref, runs = 2.5, client = NULL), class = "gr_bad_setting")
  expect_error(hr_benchmark(dice, ref, client = "x"), class = "gr_bad_setting")
  expect_error(hr_benchmark(dice, ref, client = NULL, scorer = function(...) TRUE),
               class = "hr_bad_scorer")
})

test_that("an arm is given its context", {
  got <- NULL
  spy <- hr_arm("spy", function(item, ctx) {
    got <<- ctx
    "x"
  }, params = list(temperature = 0))
  ref <- hr_reference(list(q1 = "x"), "x", "a", split = "test")
  gov <- hr_governor(max_calls = 50)
  b <- hr_benchmark(spy, ref, runs = 5, client = capital_client(), governor = gov)
  expect_identical(got$draw_index, 5L)
  expect_identical(got$run, 5L)
  expect_identical(got$item_id, "q1")
  expect_identical(got$arm, "spy")
  expect_identical(got$params, list(temperature = 0))
  expect_s3_class(got$trace, "gr_trace")
  expect_s3_class(got$governor, "hr_governor")
  expect_identical(got$governor$max_calls, 50)
  expect_identical(got$trace$run_id, b$ledger_id[5])
  expect_s3_class(got$client, "gr_mock_client")
})

# ---- review fixes ------------------------------------------------------------

test_that("a numeric label is compared as plain digits, not as 1e+05", {
  # as.character(100000) is "1e+05"; format(100000, scientific = FALSE) is
  # "100000", which is what the answer says.
  exact <- hr_scorer_exact()
  expect_identical(exact$fn(NULL, "100000", 100000),
                   list(correct = TRUE, outcome = "100000", failure_kind = NA_character_))
  expect_true(exact$fn(NULL, "0.0001", 1e-04)$correct)
  expect_true(exact$fn(NULL, "100000", list(c(100000, 5)))$correct)
  expect_true(exact$fn(NULL, "5", list(c(100000, 5)))$correct)
  # A list holding a number and a string: unlist() alone would give "1e+05".
  expect_true(exact$fn(NULL, "100000", list(list(100000, "a hundred thousand")))$correct)
  expect_identical(exact$fn(NULL, "1e+05", 100000)$failure_kind, "wrong")
  ref <- hr_reference(list(q1 = "x"), 100000, "a", split = "test")
  b <- hr_benchmark(hr_arm("n", function(item, ctx) "100000"), ref, runs = 5, client = NULL)
  expect_identical(b$correct, rep(TRUE, 5))
  expect_identical(b$failure_kind, rep(NA_character_, 5))
})

test_that("named labels and clusters are matched to the items by name", {
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"),
                      labels = c(q2 = "Lima", q1 = "Paris"),
                      cluster = c(q2 = "b", q1 = "a"),
                      split = c(q2 = "dev", q1 = "test"),
                      inclusion_prob = c(q2 = 0.5, q1 = 1),
                      strata = c(q2 = "s2", q1 = "s1"))
  expect_identical(ref$labels, list(q1 = "Paris", q2 = "Lima"))
  expect_identical(ref$cluster, c("a", "b"))
  expect_identical(ref$split, c("test", "dev"))
  expect_identical(ref$inclusion_prob, c(1, 0.5))
  expect_identical(ref$strata, c("s1", "s2"))
  # The same reference as one given in item order.
  same <- hr_reference(items = list(q1 = "France", q2 = "Peru"), labels = c("Paris", "Lima"),
                       cluster = c("a", "b"), split = c("test", "dev"),
                       inclusion_prob = c(1, 0.5), strata = c("s1", "s2"))
  expect_identical(ref$hash, same$hash)
  # A named list of labels too.
  lst <- hr_reference(list(q1 = "France", q2 = "Peru"), list(q2 = c("Lima", "Lima, Peru"),
                                                             q1 = "Paris"), "a")
  expect_identical(lst$labels, list(q1 = "Paris", q2 = c("Lima", "Lima, Peru")))
  # Names that are not the item ids are an error, not a match by position.
  expect_error(hr_reference(list(q1 = "France", q2 = "Peru"), c(q1 = "Paris", q3 = "Lima"), "a"),
               class = "hr_bad_reference")
  expect_error(hr_reference(list(q1 = "France", q2 = "Peru"), c("Paris", "Lima"),
                            c(a = "x", b = "y")), class = "hr_bad_reference")
  expect_error(hr_reference(list(q1 = "France", q2 = "Peru"), c(q1 = "Paris", q1 = "Lima"), "a"),
               class = "hr_bad_reference")
  # hr_reference_add() matches by name as well.
  grown <- hr_reference_add(same, list(q3 = "Chad", q4 = "Fiji"),
                            c(q4 = "Suva", q3 = "N'Djamena"), "c", split = "test",
                            strata = c("s3", "s4"))
  expect_identical(grown$labels$q3, "N'Djamena")
  expect_identical(grown$labels$q4, "Suva")
})

test_that("a replay gives each arm its own draws, for a subset of the arms or another order", {
  # Calls are made item by item, arm by arm, run by run: q1 a1 runs 1-5 are
  # calls 1-5, q1 a2 calls 6-10, q2 a1 calls 11-15, q2 a2 calls 16-20. The
  # mock answers "Lyon" on calls 3, 6, 9, 12, 15 and 18, so the folded
  # outcomes recorded are
  #   q1 a1: paris paris lyon paris paris   q1 a2: lyon paris paris lyon paris
  #   q2 a1: lima lyon lima lima lyon       q2 a2: lima lima lyon lima lima
  ref <- hr_reference(list(q1 = "France", q2 = "Peru"), c("Paris", "Lima"), "a", split = "test")
  n <- 0
  cl <- hr_mock_client(function(messages, params) {
    n <<- n + 1
    if (n %% 3 == 0) "Lyon" else if (grepl("France", messages[[1]]$content)) "Paris" else "Lima"
  })
  a1 <- hr_arm("a1", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
  a2 <- hr_arm("a2", function(item, ctx) toupper(ctx$call(paste0("Capital of ", item))$text))
  b <- hr_benchmark(list(a1, a2), ref, runs = 5, client = cl)
  want_a1 <- c("paris", "paris", "lyon", "paris", "paris", "lima", "lyon", "lima", "lima", "lyon")
  want_a2 <- c("lyon", "paris", "paris", "lyon", "paris", "lima", "lima", "lyon", "lima", "lima")
  expect_identical(b$outcome[b$arm == "a1"], want_a1)
  expect_identical(b$outcome[b$arm == "a2"], want_a2)
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path), add = TRUE)
  hr_trace_save(attr(b, "trace"), path)
  for (rec in list(attr(b, "trace"), path)) {
    # Before the fix, a2 alone got a1's replies: paris paris lyon paris
    # paris for q1.
    alone <- hr_benchmark(list(a2), ref, runs = 5, client = hr_replay_client(rec))
    expect_identical(alone$outcome, want_a2)
    swapped <- hr_benchmark(list(a2, a1), ref, runs = 5, client = hr_replay_client(rec))
    expect_identical(swapped$outcome[swapped$arm == "a1"], want_a1)
    expect_identical(swapped$outcome[swapped$arm == "a2"], want_a2)
  }
  # Each sampled step names the arm that made it.
  steps <- attr(b, "trace")$steps
  expect_identical(vapply(steps, `[[`, character(1), "draw_scope"),
                   rep(rep(c("a1", "a2"), each = 5), 2))
})

test_that("an arm written at top level hashes the globals it reads", {
  g <- globalenv()
  had <- exists("hr_test_prompt", envir = g, inherits = FALSE)
  old_item <- if (exists("item", envir = g, inherits = FALSE)) get("item", envir = g)
  had_item <- exists("item", envir = g, inherits = FALSE)
  on.exit({
    if (!had) rm("hr_test_prompt", envir = g)
    if (had_item) assign("item", old_item, envir = g) else rm("item", envir = g)
  }, add = TRUE)
  run <- eval(quote(function(item, ctx) paste(hr_test_prompt, item)), g)
  assign("hr_test_prompt", "Answer in one word:", envir = g)
  assign("item", "left over", envir = g)
  a <- hr_arm("short", run)
  assign("hr_test_prompt", "Answer in full sentences, explaining your reasoning:", envir = g)
  b <- hr_arm("short", run)
  # Before the fix both were hashed by code and "R_GlobalEnv" alone: TRUE.
  expect_false(identical(a$hash, b$hash))
  # The same prompt again gives the first hash back.
  assign("hr_test_prompt", "Answer in one word:", envir = g)
  expect_identical(hr_arm("short", run)$hash, a$hash)
  # `item` is an argument, not a global the arm reads.
  assign("item", "something else", envir = g)
  expect_identical(hr_arm("short", run)$hash, a$hash)
  # An arm whose global changed after it was built is still accepted.
  assign("hr_test_prompt", "Changed:", envir = g)
  out <- hr_benchmark(a, hr_reference(list(q1 = "x"), "y", "c", split = "test"), runs = 5,
                      client = NULL)
  expect_identical(out$outcome, rep("changed: x", 5))
})

# An arm whose `run` is `code`, made in a fresh environment that holds `with`.
arm_with <- function(code, with = list(), params = list()) {
  env <- list2env(with, new.env(parent = globalenv()))
  hr_arm("a", eval(code, env), params = params)
}

test_that("a value the code reads before it assigns the name is still in the arm's hash", {
  differs <- function(code, name = "prompt") {
    one <- arm_with(code, stats::setNames(list("A"), name))
    two <- arm_with(code, stats::setNames(list("B"), name))
    expect_false(identical(one$hash, two$hash), info = deparse(code)[2])
  }
  differs(quote(function(item, ctx) {
    prompt <- paste(prompt, item)
    prompt
  }))
  differs(quote(function(item, ctx) {
    if (nchar(item) > 3) prompt <- "long"
    prompt
  }))
  differs(quote(function(item, ctx) {
    for (i in item) {
      prompt <- i
    }
    prompt
  }))
  differs(quote(function(item, ctx) {
    prompt[2] <- item
    prompt
  }))
  differs(quote(function(item, ctx) {
    ask <- function(prompt) prompt
    paste(ask(item), prompt)
  }))
  differs(quote(function(item, ctx) {
    lapply(item, function(x) prompt <- x)
    prompt
  }))
  differs(quote(function(item, ctx, lead = prompt) {
    prompt <- item
    lead
  }))
  differs(quote(function(item, ctx) {
    nchar(item) > 3 && nzchar(prompt <- "x")
    prompt
  }))
})

test_that("functions among an arm's settings are hashed with the values they captured", {
  mk <- function(prompt) function(x) paste(prompt, x)
  run <- function(item, ctx) ctx$params$build(item)
  arm <- function(name, build) hr_arm(name, run, params = list(build = build))
  expect_false(identical(arm("a", mk("A"))$hash, arm("a", mk("B"))$hash))
  expect_identical(arm("a", mk("A"))$hash, arm("a", mk("A"))$hash)
  # In a nested list, and in a list the code reads from where it was made.
  nested <- function(p) hr_arm("a", run, params = list(s = list(build = mk(p))))
  expect_false(identical(nested("A")$hash, nested("B")$hash))
  held <- function(p) arm_with(quote(function(item, ctx) tools$build(item)),
                               list(tools = list(build = mk(p))))
  expect_false(identical(held("A")$hash, held("B")$hash))
  # A chain's step is what its settings are, too.
  step <- function(p) hr_step("s", function(input, ctx) input, params = list(build = mk(p)))
  expect_false(identical(attr(step("A"), "fingerprint"), attr(step("B"), "fingerprint")))

  tasks <- list(t1 = list(q = "i"))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = identical(arm$run(task$q, list(params = arm$params)), "A i"))
  }
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  ex <- hr_experiment(list(a = arm("a", mk("A")), b = arm("b", mk("B"))), tasks, runner, dir,
                      seeds = 1L)
  expect_identical(ex$correct, c(TRUE, FALSE))
  expect_error(hr_experiment(list(a = arm("a", mk("B"))), tasks, runner, dir, seeds = 1:2),
               class = "hr_experiment_changed")
})

test_that("a setting that is a function keeps the arm's hash when only its state changes", {
  counted <- function() {
    n <- 0L
    function(x) {
      n <<- n + 1L
      x
    }
  }
  client <- hr_mock_client(function(messages, params) "x")
  f <- counted()
  mk <- function() hr_arm("a", function(item, ctx) ctx$params$f(item), params = list(f = f, cl = client))
  a <- mk()
  f("used")
  hr_call(client, "hello")
  expect_identical(mk()$hash, a$hash)
  expect_silent(harnessr:::check_arms(list(a)))
  # Settings that hold each other end the walk.
  one <- function(x) two(x)
  two <- function(x) one(x)
  expect_match(hr_arm("a", function(item, ctx) item, params = list(one = one, two = two))$hash,
               "^[0-9a-f]{64}$")
})

test_that("an arm that reads its settings from an environment has a new hash when they change", {
  mk <- function(prompt, code = quote(function(item, ctx) paste(s$prompt, item))) {
    s <- new.env()
    s$prompt <- prompt
    arm_with(code, list(s = s))
  }
  expect_false(identical(mk("OLD")$hash, mk("NEW")$hash))
  expect_identical(mk("OLD")$hash, mk("OLD")$hash)
  by_name <- quote(function(item, ctx) paste(s[["prompt"]], item))
  expect_false(identical(mk("OLD", by_name)$hash, mk("NEW", by_name)$hash))
  inner <- quote(function(item, ctx) vapply(item, function(i) paste(s$prompt, i), ""))
  expect_false(identical(mk("OLD", inner)$hash, mk("NEW", inner)$hash))
  # An argument of the same name, used whole, says nothing about this `s`.
  own <- quote(function(item, ctx) paste(s$prompt, vapply(item, function(s) toupper(s), "")))
  expect_false(identical(mk("OLD", own)$hash, mk("NEW", own)$hash))

  tasks <- list(t1 = list(q = "i"))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  hr_experiment(list(a = mk("OLD")), tasks, runner, dir, seeds = 1L)
  expect_error(hr_experiment(list(a = mk("NEW")), tasks, runner, dir, seeds = 1:2),
               class = "hr_experiment_changed")
})

test_that("an environment the code writes to does not move the arm's hash as it is used", {
  stays <- function(code, with = list()) {
    s <- new.env()
    s$n <- 0L
    s$prompt <- "p"
    env <- list2env(c(with, list(s = s)), new.env(parent = globalenv()))
    for (nm in names(with)) environment(env[[nm]]) <- env
    run <- eval(code, env)
    a <- hr_arm("a", run)
    run("i", list())
    run("j", list())
    expect_identical(hr_arm("a", run)$hash, a$hash, info = deparse(code)[2])
    expect_silent(harnessr:::check_arms(list(a)))
    s$prompt <- "q"
    hr_arm("a", run)$hash != a$hash
  }
  # A counter beside a setting: the setting still counts.
  expect_true(stays(quote(function(item, ctx) {
    s$n <- s$n + 1L
    paste(s$prompt, item, s$n)
  })))
  # The counter is written by a helper, and only read here.
  expect_true(stays(quote(function(item, ctx) {
    bump()
    paste(s$prompt, item, s$n)
  }), list(bump = function() s[["n"]] <- s[["n"]] + 1L)))
  # Handed on as a whole, or written under a name made as it runs: what
  # becomes of it cannot be told from the code, so nothing in it is hashed.
  expect_false(stays(quote(function(item, ctx) {
    bump(s)
    paste(s$prompt, item, s$n)
  }), list(bump = function(e) e$n <- e$n + 1L)))
  expect_false(stays(quote(function(item, ctx) {
    s[[item]] <- 1
    paste(s$prompt, item, s$i, s$j)
  })))
})

test_that("a helper the code calls is in the arm's hash although a local variable has its name", {
  differs <- function(code, name = "score") {
    made <- lapply(1:2, function(by) {
      arm_with(code, stats::setNames(list(eval(bquote(function(x) .(by)), globalenv())), name))
    })
    expect_false(identical(made[[1]]$hash, made[[2]]$hash), info = deparse(code)[2])
    vapply(made, function(a) as.numeric(a$run(1, list())), 1)
  }
  expect_identical(differs(quote(function(item, ctx) {
    score <- 0
    for (w in 1:2) score <- score + score(w)
    score
  })), c(2, 4))
  differs(quote(function(item, ctx) {
    clean <- numeric()
    clean[1] <- item
    clean(clean)
  }), "clean")
  differs(quote(function(item, ctx) {
    score <- 0
    lapply(1:2, function(w) score <<- score + score(w))
    score
  }))
  differs(quote(function(item, ctx) {
    vapply(item, function(score) score(score), 1)
  }))
  # R passes over what is not a function, so this calls the outer one.
  inner <- function(by) {
    outer <- list2env(list(score = eval(bquote(function(x) .(by)), globalenv())), new.env(parent = globalenv()))
    near <- list2env(list(score = "junk"), new.env(parent = outer))
    hr_arm("a", eval(quote(function(item, ctx) score(item)), near))$hash
  }
  expect_false(inner(1) == inner(2))
})

test_that("what one closure of a factory writes is no setting of another", {
  store <- function(prompt = "p") {
    kept <- list()
    list(get = function(k) kept[[k]], set = function(k, v) kept[[k]] <<- v, ask = function(x) paste(prompt, x))
  }
  run <- function(item, ctx) {
    ctx$params$cache$set(item, 1)
    ctx$params$cache$get(item)
  }
  st <- store()
  mk <- function() hr_arm("a", run, params = list(cache = st))
  before <- mk()$hash
  tasks <- list(t1 = list(q = "i"))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = identical(arm$run(task$q, list(params = arm$params)), 1))
  }
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  hr_experiment(list(a = mk()), tasks, runner, dir, seeds = 1L)
  expect_identical(st$get("i"), 1)
  expect_identical(mk()$hash, before)
  expect_identical(nrow(hr_experiment(list(a = mk()), tasks, runner, dir, seeds = 1:2)), 2L)
  # Its settings still count.
  other <- hr_arm("a", run, params = list(cache = store("q")))
  expect_false(other$hash == before)

  # In a list the code reads, split over the code and `params`, and written
  # by a function in an object with a class.
  again <- function(make, use) {
    one <- make()$hash
    use()
    expect_identical(make()$hash, one)
  }
  by_list <- store()
  again(function() arm_with(quote(function(item, ctx) tools$get(item)), list(tools = by_list)),
        function() by_list$set("i", 1))
  split <- store()
  again(function() arm_with(quote(function(item, ctx) find(item)), list(find = split$get), list(put = split$set)),
        function() split$set("i", 1))
  held <- store()
  again(function() {
    arm_with(quote(function(item, ctx) find(item)), list(find = held$get),
             list(client = structure(list(put = held$set), class = "my_client")))
  }, function() held$set("i", 1))
  step_st <- store()
  step <- function() {
    attr(hr_step("s", function(input, ctx) input, params = list(cache = step_st)), "fingerprint")
  }
  one <- step()
  step_st$set("i", 1)
  expect_identical(step(), one)
})

test_that("an environment changed with <<- keeps its settings in the arm's hash", {
  s <- new.env()
  s$n <- 0L
  s$prompt <- "p"
  run <- function(item, ctx) {
    s$n <<- s$n + 1L
    paste(s$prompt, item, s$n)
  }
  one <- hr_arm("a", run)$hash
  run("i", list())
  expect_identical(hr_arm("a", run)$hash, one)
  s$prompt <- "q"
  expect_false(hr_arm("a", run)$hash == one)
})

test_that("a helper is in the hash whatever the code gives a local variable of its name", {
  differs <- function(code) {
    made <- lapply(1:2, function(by) {
      arm_with(code, list(score = eval(bquote(function(...) .(by)), globalenv()), rate = function(x) 10))
    })
    expect_false(identical(made[[1]]$hash, made[[2]]$hash), info = paste(deparse(code), collapse = " "))
    expect_false(identical(made[[1]]$run(1, list(n = 5)), made[[2]]$run(1, list(n = 5))))
  }
  differs(quote(function(item, ctx) { score <- if (item > 5) 1 else NULL; score(item) }))
  differs(quote(function(item, ctx) { zero <- 0; score <- zero; score(item) }))
  differs(quote(function(item, ctx) { score <- ctx$n; score + score(item) }))
  differs(quote(function(item, ctx) { score <- rate(item); score(score) }))
  differs(quote(function(item, ctx) { score <- score(item); paste(item, score(2)) }))
  differs(quote(function(item, ctx) { score <- NULL; score(item) }))
  differs(quote(function(item, ctx) { for (score in 1:2) out <- score(item); out }))
  differs(quote(function(item, ctx) { use <- function(x, score = 0) score(x); use(item) }))
  differs(quote(function(item, ctx) { score <- list(); score$a <- 1; score(item) }))
  differs(quote(function(item, ctx) { score <- item[, drop = TRUE]; score(item) }))
  # What the code calls to make the value does not show what kind it is.
  differs(quote(function(item, ctx) { score <- 0; for (w in 1:2) score <- score + score(w); score }))
  differs(quote(function(item, ctx) { score <- median(item); score(item) }))
  differs(quote(function(item, ctx) { score <- stats::median(item); score(item) }))
  differs(quote(function(item, ctx) { score <- which(item > 1); score(item) }))
  differs(quote(function(item, ctx) { score <- head(item, 1); score(item) }))
  differs(quote(function(item, ctx) { score <- ifelse(item > 1, 1, 0); score(item) }))
  differs(quote(function(item, ctx) { score <- file.path("a", "b"); score(item) }))
  differs(quote(function(item, ctx) { score <- ctx$n; list(score(item), score) }))
  differs(quote(function(item, ctx) { score <- rate(item); score(item) }))
})

test_that("coders are matched to the items by row name", {
  codes <- c(a = "la", b = "lb")
  build <- function(coders) {
    hr_reference(c("b", "a"), labels = c(a = "la", b = "lb"), cluster = c("x", "y"),
                 coders = coders)$coders
  }
  want <- data.frame(ann = c("lb", "la"), row.names = c("b", "a"), stringsAsFactors = FALSE)
  m <- matrix(codes, ncol = 1L, dimnames = list(names(codes), "ann"))
  expect_identical(build(m), want)
  expect_identical(build(as.data.frame(m, stringsAsFactors = FALSE)), want)
  # Names that are not the item ids are refused, as for the labels.
  rownames(m) <- c("a", "z")
  expect_error(build(m), "not the item ids", class = "hr_bad_reference")
  # Without names, or with the row numbers of a data frame, the rows are in order.
  expect_identical(build(matrix(want$ann, dimnames = list(NULL, "ann"))), want)
  numbered <- data.frame(ann = c("x", "la", "lb"), stringsAsFactors = FALSE)[c(3, 2), , drop = FALSE]
  expect_identical(build(numbered), want)
})

test_that("a number, a factor or a logical is an answer to the exact scorer", {
  s <- hr_scorer_exact()
  expect_true(s$fn("q", list(answer = 42L), 42)$correct)
  expect_true(s$fn("q", 42, "42")$correct)
  expect_true(s$fn("q", list(text = 1e5), 100000)$correct)
  expect_true(s$fn("q", list(answer = TRUE), TRUE)$correct)
  expect_true(s$fn("q", factor("Paris"), "Paris")$correct)
  expect_identical(s$fn("q", list(answer = 41), 42)$failure_kind, "wrong")
  # No one value is still no answer.
  for (none in list(NA_real_, NaN, NA, c(1, 2), numeric(0), list(answer = c(1, 2)),
                    list(answer = NA_integer_), factor(NA))) {
    expect_identical(s$fn("q", none, 42)$failure_kind, "parse_failure")
  }
  arm <- hr_arm("json", function(item, ctx) {
    ctx$call_json(item, list(type = "object", required = list("answer"),
                             properties = list(answer = list(type = "number"))))
  })
  ref <- hr_reference(list(q1 = "6 x 7?", q2 = "7 x 6?"), labels = c(42, 42),
                      cluster = c("a", "b"), split = "test")
  b <- hr_benchmark(arm, ref, runs = 5, client = hr_mock_client('{"answer": 42}'))
  expect_identical(b$correct, rep(TRUE, 10))
})

test_that("one cluster, split or inclusion probability for all items may carry a name", {
  lookup <- c(x = "A", y = "B")
  make <- function(...) hr_reference(c("i1", "i2"), c("a", "b"), ...)
  plain <- make(cluster = "A", split = "test", inclusion_prob = 0.5)
  named <- make(cluster = lookup["x"], split = c(split = "test"), inclusion_prob = c(p = 0.5))
  expect_identical(named$hash, plain$hash)
  expect_identical(named$cluster, plain$cluster)
  # One value per item is still matched by name.
  expect_error(make(cluster = lookup), "not the item ids", class = "hr_bad_reference")
})

test_that("a seed set.seed() cannot take is refused before the reference is locked", {
  ref <- hr_reference(list(q1 = "x"), "x", "a", split = "test")
  arm <- hr_arm("same", function(item, ctx) item)
  for (seed in list(Inf, -Inf, NaN, 3e9, -3e9, NA_real_)) {
    expect_error(hr_benchmark(arm, ref, runs = 5, client = NULL, seed = seed), "`seed` must be",
                 class = "gr_bad_setting")
  }
  expect_false(isTRUE(ref$.lock$locked))
  # A fraction and the ends of the range still work.
  for (seed in c(1.5, .Machine$integer.max, -.Machine$integer.max)) {
    expect_identical(attr(hr_benchmark(arm, ref, runs = 5, client = NULL, seed = seed), "seed"), seed)
  }
})

test_that("the budget-stop warning says when the judge's failed admission is why runs do not count", {
  said <- function(split, correct, reportable) {
    rows <- data.frame(item = "q1", arm = "a", run = seq_along(split), split = split,
                       failure_kind = "budget_stop", correct = correct, reportable = reportable)
    tryCatch(harnessr:::warn_budget_stops(rows, rep("cost", nrow(rows)), hr_governor(), FALSE),
             hr_budget_stopped = conditionMessage)
  }
  usual <- "the others are on the dev split or on items with no label."
  judge <- said(c("test", "test"), FALSE, FALSE)
  expect_match(judge, "0 of them are counted wrong", fixed = TRUE)
  expect_match(judge, "the others are not reportable because the judge failed admission.", fixed = TRUE)
  expect_false(grepl("dev split", judge, fixed = TRUE))
  both <- said(c("dev", "test"), FALSE, FALSE)
  expect_match(both, paste0("the others are on the dev split or on items with no label, or not ",
                            "reportable because the judge failed admission."), fixed = TRUE)
  expect_match(said(c("dev", "test"), FALSE, c(FALSE, TRUE)), usual, fixed = TRUE)
  expect_match(said(c("test", "test"), c(NA, FALSE), c(TRUE, TRUE)), usual, fixed = TRUE)
  expect_match(said("test", NA, FALSE), usual, fixed = TRUE)
})

test_that("some rows of a benchmark print the cost as the whole benchmark's", {
  ref <- bench_ref()
  two <- list(ask_arm(), hr_arm("still", function(item, ctx) item))
  b <- suppressWarnings(hr_benchmark(two, ref, runs = 5, client = capital_client()))
  line <- function(x) grep("^  cost", capture.output(print(x)), value = TRUE)
  expect_match(line(b), "^  cost: ")
  some <- line(b[b$arm == "still", ])
  expect_match(some, sprintf("cost of all %d runs of the benchmark, not of these rows alone: ", nrow(b)),
               fixed = TRUE)
  expect_identical(sub("^[^:]*", "", some), sub("^[^:]*", "", line(b)))
  # The header counts the runs of the rows left.
  expect_match(capture.output(print(b))[1], "x 5 run(s)", fixed = TRUE)
  expect_match(capture.output(print(b[b$run <= 2, ]))[1], "x 2 run(s)", fixed = TRUE)
})

test_that("a number of runs past the integer range is refused", {
  ref <- hr_reference(c("a", "b"), list("x", "y"), cluster = c("a", "b"), split = "test")
  arm <- hr_arm("one", function(item, ctx) "x")
  expect_no_warning(expect_error(hr_benchmark(arm, ref, runs = 3e9), "`runs` must be one whole number",
                                 class = "gr_bad_setting"))
})

test_that("a seed past the integer range is refused before any arm runs", {
  cl <- capital_client()
  expect_no_warning(expect_error(hr_benchmark(ask_arm(), bench_ref(), runs = 5, client = cl, seed = 3e9),
                                 "seed", class = "gr_bad_setting"))
  expect_length(cl$calls(), 0L)
})
