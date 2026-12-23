# An arm's output can hold bytes that are not UTF-8 (a tool or a file gave
# them). Scoring must not stop on them, and a scorer that does stop must say
# where.

bad_bytes <- function() rawToChar(as.raw(c(0x72, 0xe9, 0x73, 0x75, 0x6d, 0xe9)))

test_that("the exact scorer scores bytes that are not UTF-8 as a wrong answer", {
  for (normalise in c(TRUE, FALSE)) {
    res <- hr_scorer_exact(normalise = normalise)$fn("q", bad_bytes(), "a")
    expect_false(res$correct)
    expect_identical(res$failure_kind, "wrong")
    expect_true(validUTF8(res$outcome))
    # One mark per bad byte in a UTF-8 session, an escape such as <e9> in C.
    expect_match(res$outcome, "^r.+sum.+$")
  }
  res <- hr_scorer_exact()$fn("q", list(answer = bad_bytes()), "a")
  expect_false(res$correct)
  expect_true(validUTF8(res$outcome))
})

test_that("a string declared Latin-1 is converted, so it can match its label", {
  x <- bad_bytes()
  Encoding(x) <- "latin1"
  res <- hr_scorer_exact()$fn("q", x, "Résumé")
  expect_true(res$correct)
  expect_identical(res$outcome, "résumé")
})

test_that("a label with bytes that are not UTF-8 does not stop the exact scorer", {
  for (normalise in c(TRUE, FALSE)) {
    res <- hr_scorer_exact(normalise = normalise)$fn("q", "resume", list(bad_bytes(), "Resume "))
    expect_identical(res$correct, normalise)
  }
  expect_false(hr_scorer_exact()$fn("q", "a", bad_bytes())$correct)
})

test_that("valid text is scored as before", {
  exact <- hr_scorer_exact()
  expect_true(exact$fn("q", "  PARIS \n", "Paris")$correct)
  expect_identical(exact$fn("q", "  Café  au lait", "x")$outcome, "café au lait")
  expect_identical(exact$fn("q", NA_character_, "x")$failure_kind, "parse_failure")
  expect_identical(exact$fn("q", "not_in_document", "x")$failure_kind, "not_in_document")
  expect_identical(output_text(list(text = NA_character_)), NA_character_)
  expect_identical(label_text(list("a", NA, 100000)), c("a", NA, "100000"))
})

test_that("hr_benchmark() finishes when one output has bytes that are not UTF-8", {
  ref <- hr_reference(items = c("q1", "q2", "q3", "q4"), labels = c("a", "b", "a", "b"),
                      cluster = c("c1", "c1", "c2", "c2"), split = "test")
  n <- 0
  arm <- hr_arm("tool", function(item, ctx) {
    n <<- n + 1
    if (item == "q4") bad_bytes() else "a"
  })
  res <- hr_benchmark(list(arm), ref, runs = 5, client = NULL)
  expect_identical(n, 20)
  rows <- res[res$item == "q4", ]
  expect_identical(nrow(rows), 5L)
  expect_true(all(rows$correct == FALSE))
  expect_true(all(rows$failure_kind == "wrong"))
  expect_true(all(validUTF8(rows$outcome)))
})

test_that("a scorer that stops is reported with its name, item, arm and run", {
  # The scorer here stops only where a regex reads bytes as UTF-8.
  skip_if_not(isTRUE(l10n_info()[["UTF-8"]]), "needs a UTF-8 session")
  ref <- hr_reference(items = c("q1", "q2"), labels = c("a", "b"), cluster = c("c1", "c2"),
                      split = "test")
  arm <- hr_arm("tool", function(item, ctx) if (item == "q2") bad_bytes() else "a")
  fragile <- hr_scorer(function(item, output, label) {
    # As a Perl pattern does in R 4.2 and later; R 4.1 rewrites the bytes.
    if (!validUTF8(output)) stop("input string 1 is invalid UTF-8")
    list(correct = identical(output, label))
  }, name = "fragile")
  err <- tryCatch(hr_benchmark(list(arm), ref, runs = 5, scorer = fragile, client = NULL),
                  error = function(e) e)
  expect_s3_class(err, "hr_bad_scorer")
  msg <- conditionMessage(err)
  expect_match(msg, "Scorer 'fragile' stopped", fixed = TRUE)
  expect_match(msg, "item 'q2', arm 'tool', run 1", fixed = TRUE)
  expect_match(msg, "invalid UTF-8", fixed = TRUE)
  expect_s3_class(err$parent, "simpleError")
})

test_that("a scorer's own classed error passes through unchanged", {
  sc <- hr_scorer(function(item, output, label) {
    gr_abort("The judge is not set up.", class = "hr_bad_judge")
  }, name = "typed")
  err <- tryCatch(score_output(sc, "q", "a", "a", "item 'q', arm 'x', run 1"),
                  error = function(e) e)
  expect_s3_class(err, "hr_bad_judge")
  expect_identical(conditionMessage(err), "The judge is not set up.")
})

test_that("an outcome a scorer echoes with bad bytes is recorded as UTF-8", {
  echo <- hr_scorer(function(item, output, label) list(correct = FALSE, outcome = output),
                    name = "echo")
  res <- score_output(echo, "q", bad_bytes(), "a", "item 'q', arm 'x', run 1")
  expect_true(validUTF8(res$outcome))
  expect_identical(res$failure_kind, "wrong")
})

test_that("a scorer whose error message holds bad bytes still gives hr_bad_scorer", {
  sc <- hr_scorer(function(item, output, label) stop("cannot read: ", output), name = "c")
  err <- tryCatch(score_output(sc, "q", bad_bytes(), "a", "item 'q', arm 'x', run 1"),
                  error = function(e) e)
  expect_s3_class(err, "hr_bad_scorer")
  msg <- conditionMessage(err)
  expect_true(validUTF8(msg))
  expect_match(msg, "Scorer 'c' stopped on item 'q', arm 'x', run 1: cannot read: r", fixed = TRUE)
  expect_s3_class(err$parent, "simpleError")
  # The first error is kept as it was raised, bad bytes and all.
  expect_false(validUTF8(conditionMessage(err$parent)))
})

test_that("bad bytes in the scorer's name or the place do not hide the error", {
  sc <- hr_scorer(function(item, output, label) stop("no."), name = "c")
  sc$name <- bad_bytes()
  where <- paste0("item '", bad_bytes(), "', arm 'x', run 1")
  err <- tryCatch(score_output(sc, "q", "a", "a", where), error = function(e) e)
  expect_s3_class(err, "hr_bad_scorer")
  expect_true(validUTF8(conditionMessage(err)))
  expect_match(conditionMessage(err), "arm 'x', run 1: no. A scorer must", fixed = TRUE)
  # The contract message names the same place.
  sc$fn <- function(item, output, label) "not a list"
  err <- tryCatch(score_output(sc, "q", "a", "a", where), error = function(e) e)
  expect_s3_class(err, "hr_bad_scorer")
  expect_true(validUTF8(conditionMessage(err)))
  expect_match(conditionMessage(err), "broke its contract", fixed = TRUE)
})
