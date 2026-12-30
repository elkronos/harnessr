# hr_error_correlation(): the work grows with the items, not their square,
# and an arm named "item" keeps the item column of the hand-check sample.

errcorr_rows <- function(items, arms, runs, seed = 1) {
  set.seed(seed)
  b <- expand.grid(run = seq_len(runs), item = sprintf("q%05d", seq_len(items)),
                   arm = arms, stringsAsFactors = FALSE)
  hard <- stats::setNames(stats::runif(items), sprintf("q%05d", seq_len(items)))
  b$correct <- stats::runif(nrow(b)) > hard[b$item]
  b$outcome <- sample(c("x", "Y", "y ", "zed", NA), nrow(b), replace = TRUE)
  b <- b[sample(nrow(b)), ]
  rownames(b) <- NULL
  class(b) <- c("hr_bench", "data.frame")
  b
}

test_that("each arm's result per item is what its rows say, read row by row", {
  b <- errcorr_rows(40, sprintf("arm%d", 1:4), 3)
  b$correct[c(3, 50, 77)] <- NA
  b <- b[-(1:25), ]
  ec <- hr_error_correlation(b, n_check = 100)
  d <- as.data.frame(b)
  d <- d[!is.na(d$correct), ]
  # The slow way: one subset per arm and item.
  cell <- function(a, it) d[d$arm == a & d$item == it, ]
  wrong <- function(a, it) { r <- cell(a, it); if (nrow(r)) mean(!r$correct) > 0.5 else NA }
  items <- unique(d$item)
  arms <- unique(d$arm)
  w <- vapply(arms, function(a) vapply(items, function(it) wrong(a, it), NA), logical(length(items)))
  p <- ec$pairs[1, ]
  pair <- c(p$arm_a, p$arm_b)
  expect_identical(p$items, sum(!is.na(w[, pair[1]]) & !is.na(w[, pair[2]])))
  expect_identical(p$both_wrong, sum(w[, pair[1]] %in% TRUE & w[, pair[2]] %in% TRUE))
  all_wrong <- items[rowSums(w, na.rm = TRUE) == length(arms)]
  expect_identical(ec$all_wrong, length(all_wrong))
  expect_setequal(ec$check$item, all_wrong)
  # The most frequent wrong outcome; a tie goes to the one that sorts first.
  for (it in ec$check$item) {
    r <- cell("arm3", it)
    o <- r$outcome[!r$correct]
    o <- o[!is.na(o)]
    want <- if (length(o)) names(sort(table(o), decreasing = TRUE))[1] else NA_character_
    expect_identical(ec$check$arm3[ec$check$item == it], want)
  }
  # Difficulty for a pair: the share of the other arms' runs that were wrong.
  rest <- d[!(d$arm %in% pair), ]
  difficulty <- vapply(items, function(it) mean(!rest$correct[rest$item == it]), numeric(1))
  expect_identical(unname(ec$pair_strata[, paste(pair, collapse = "|")]),
                   unname(difficulty_strata(difficulty, 3L)))
})

test_that("many items do not make the work grow with their square", {
  skip_on_cran()
  # Row by row subsetting took minutes at this size; the count tables take
  # well under a second.
  b <- errcorr_rows(6000, sprintf("arm%d", 1:8), 3)
  took <- system.time(ec <- hr_error_correlation(b))[["elapsed"]]
  expect_lt(took, 20)
  expect_identical(nrow(ec$pairs), 28L)
  expect_identical(nrow(ec$pair_strata), 6000L)
})

test_that("an arm named item keeps the item column of the hand-check sample", {
  b <- errcorr_rows(6, c("item", "other"), 1)
  b$correct <- FALSE
  b$outcome <- ifelse(b$arm == "item", "from_item", "from_other")
  ec <- hr_error_correlation(b, n_strata = 1)
  expect_identical(names(ec$check), c("item", "item.1", "other"))
  expect_setequal(ec$check$item, sprintf("q%05d", 1:6))
  expect_true(all(ec$check$item.1 == "from_item"))
  expect_true(all(ec$check$other == "from_other"))
  # Other arm names keep their own column name.
  b$arm[b$arm == "item"] <- "first"
  expect_identical(names(hr_error_correlation(b, n_strata = 1)$check),
                   c("item", "first", "other"))
})

test_that("the same wrong answer in another case counts as the same in a C locale", {
  b <- expand.grid(run = 1:2, item = sprintf("q%d", 1:6), arm = c("a", "b"), stringsAsFactors = FALSE)
  b$correct <- FALSE
  b$outcome <- ifelse(b$arm == "a", "\u00c9TUDE", "\u00e9tude")
  class(b) <- c("hr_bench", "data.frame")
  same <- function() hr_error_correlation(b)$pairs$same_wrong_rate
  expect_identical(same(), 1)
  expect_identical(withr::with_locale(c(LC_CTYPE = "C"), same()), 1)
})

test_that("an item given two strata is refused, and one given the same twice is not", {
  b <- errcorr_rows(6, c("a", "b", "c"), 1)
  items <- unique(b$item)
  st <- stats::setNames(rep(c("x", "y"), 3), items)
  expect_error(hr_error_correlation(b, strata = c(st, stats::setNames("y", items[1]))), items[1],
               class = "gr_bad_setting")
  expect_identical(hr_error_correlation(b, strata = c(st, st[1]))$strata,
                   hr_error_correlation(b, strata = st)$strata)
})
