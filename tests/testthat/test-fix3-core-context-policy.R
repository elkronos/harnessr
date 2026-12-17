# Fixes from the third review: core-context-policy.R.

test_that("{units_dropped} counts a dropped unit whose text is inside a kept one", {
  units <- c("Revenue rose.",
             "Revenue rose. Costs fell too, by a wide margin over the whole of the year in question.",
             "Headcount was flat and the outlook is unchanged for the next four quarters at least.")
  mk <- "[{units_dropped} units dropped]"
  out <- hr_truncate(units, 34, keep = "scored", scores = c(1, 3, 2), marker = mk)
  expect_identical(out, paste0(units[2], "\n\n[2 units dropped]"))
  # The same units as paragraphs of one string.
  out <- hr_truncate(paste(units, collapse = "\n\n"), 34, keep = "scored", scores = c(1, 3, 2),
                     marker = mk)
  expect_match(out, "[2 units dropped]", fixed = TRUE)
})

test_that("{units_dropped} counts repeated units by position", {
  long <- "the build failed in step four with a long error message that goes on and on"
  mk <- "[{units_dropped} units dropped]"
  # Scored: the first of two equal units is kept; the other is not.
  other <- "headcount was flat and the outlook is unchanged for the next four quarters"
  u <- c(long, other, long)
  n <- hr_count_tokens(long) + hr_count_tokens(fill_marker(mk, 999, 3)) + 3
  out <- hr_truncate(u, n, keep = "scored", scores = c(3, 1, 2), marker = mk)
  expect_identical(out, paste0(long, "\n\n[2 units dropped]"))
  # Head, tail and both: a paragraph that is cut away but equal to a kept one.
  para <- "alpha beta gamma delta epsilon zeta eta theta"
  text <- paste(c(para, long, long, para), collapse = "\n\n")
  budget <- hr_count_tokens(para) + hr_count_tokens(fill_marker(mk, 999, 4)) + 3
  head <- hr_truncate(text, budget, keep = "head", marker = mk)
  expect_true(startsWith(head, para))
  expect_match(head, "[3 units dropped]", fixed = TRUE)
  tail <- hr_truncate(text, budget, keep = "tail", marker = mk)
  expect_true(endsWith(tail, para))
  expect_match(tail, "[3 units dropped]", fixed = TRUE)
  both <- hr_truncate(text, 2 * budget, keep = "both", marker = mk)
  expect_true(startsWith(both, para) && endsWith(both, para))
  expect_match(both, "[2 units dropped]", fixed = TRUE)
})

test_that("units_kept_whole() matches units in order from each end", {
  u <- c("a b", "a b", "c d", "a b")
  expect_identical(units_kept_whole(u, "a b", ""), 1L)
  expect_identical(units_kept_whole(u, "a b\n\na", ""), 1L)
  expect_identical(units_kept_whole(u, "a b\n\na b\n\nc", " d\n\na b"), 3L)
  expect_identical(units_kept_whole(u, "", "b"), 0L)
  expect_identical(units_kept_whole(u, "", "c d\n \na b"), 2L)
  # A unit is counted once, however the two kept parts overlap it.
  expect_identical(units_kept_whole("a b", "a b", "a b"), 1L)
  expect_identical(units_kept_whole(character(0), "x", "y"), 0L)
})

test_that("hr_context_fit() counts each piece once and again only when it is cut", {
  pieces <- vapply(1:60, function(i) paste("study", i, strrep("reported a positive result ", 25)),
                   "")
  names(pieces) <- paste0("s", 1:60)
  budget <- sum(hr_count_tokens(pieces)) * 0.3
  ref <- hr_context_fit(pieces, budget)
  old <- hr_tokenizer()
  on.exit(hr_set_tokenizer(old), add = TRUE)
  seen <- 0
  hr_set_tokenizer("fix3_counting", function(x) {
    seen <<- seen + length(x)
    tok_heuristic(x)
  })
  budget <- sum(hr_count_tokens(pieces)) * 0.3
  seen <- 0
  fit <- hr_context_fit(pieces, budget)
  hr_set_tokenizer(old)
  expect_true(fit$fits)
  expect_gt(length(fit$cut), 30L)
  # The result is what a full recount gives.
  expect_identical(fit$pieces, ref$pieces)
  expect_equal(fit$tokens, sum(hr_count_tokens(fit$pieces)) + hr_count_tokens(fit$notice))
  expect_equal(fit$tokens_dropped,
               sum(hr_count_tokens(pieces)) - sum(hr_count_tokens(fit$pieces)))
  # A recount of every piece after every cut was 60 strings per cut.
  expect_lt(seen, 60 + length(fit$cut) * 30)
})
