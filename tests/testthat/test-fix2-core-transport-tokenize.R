# A custom tokenizer's unusable count stops the call; it is never 0 tokens.

with_tokenizer <- function(name, fn, code) {
  old <- hr_tokenizer()
  on.exit(hr_set_tokenizer(old), add = TRUE)
  hr_set_tokenizer(name, fn)
  force(code)
}

test_that("an NA count for text with content is an error, not 0", {
  with_tokenizer("fix2_na", function(x) rep(NA_integer_, length(x)), {
    expect_error(hr_count_tokens("some words here"), class = "hr_tokenizer_failed")
    e <- tryCatch(hr_count_tokens(c("ok", "more")), error = function(e) e)
    expect_match(conditionMessage(e), "fix2_na", fixed = TRUE)
    expect_identical(e$tokenizer, "fix2_na")
    expect_s3_class(e, "gr_error")
  })
  with_tokenizer("fix2_na_real", function(x) rep(NA_real_, length(x)), {
    expect_error(hr_count_tokens("some words here"), class = "hr_tokenizer_failed")
  })
})

test_that("negative, over-range, infinite and non-numeric counts are errors", {
  bad <- list(
    neg = function(x) rep(-5, length(x)),
    big = function(x) rep(3e9, length(x)),
    inf = function(x) rep(Inf, length(x)),
    nan = function(x) rep(NaN, length(x)),
    chr = function(x) rep("12", length(x)),
    lgl = function(x) rep(TRUE, length(x)),
    lst = function(x) as.list(rep(4L, length(x))),
    fct = function(x) factor(rep("7", length(x))),
    nul = function(x) NULL
  )
  for (nm in names(bad)) {
    with_tokenizer(paste0("fix2_", nm), bad[[nm]], {
      expect_error(expect_no_warning(hr_count_tokens("some words here")),
                   class = "hr_tokenizer_failed", info = nm)
    })
  }
})

test_that("one unusable count among good ones stops the call and says which", {
  with_tokenizer("fix2_some", function(x) ifelse(grepl("bad", x), NA_integer_, 4L), {
    e <- tryCatch(hr_count_tokens(c("fine", "bad one", "fine", "bad two")), error = function(e) e)
    expect_s3_class(e, "hr_tokenizer_failed")
    expect_match(conditionMessage(e), "text 2 of 4", fixed = TRUE)
    expect_match(conditionMessage(e), "2 unusable", fixed = TRUE)
    expect_identical(hr_count_tokens(c("fine", "also fine")), c(4L, 4L))
  })
})

test_that("NA for an empty, blank or NA text entry still counts as 0", {
  with_tokenizer("fix2_blank", function(x) ifelse(grepl("[^ \t\r\n]", x), 5L, NA_integer_), {
    expect_identical(hr_count_tokens(c("words", "", "  \n", NA)), c(5L, 0L, 0L, 0L))
  })
  # A negative count is unusable even for a blank entry.
  with_tokenizer("fix2_blank_neg", function(x) rep(-1L, length(x)), {
    expect_error(hr_count_tokens(""), class = "hr_tokenizer_failed")
  })
})

test_that("a good custom tokenizer is unchanged, and a fraction rounds up", {
  with_tokenizer("fix2_good", function(x) nchar(x), {
    expect_identical(hr_count_tokens(c("abcd", "", "ab")), c(4L, 0L, 2L))
  })
  with_tokenizer("fix2_double", function(x) nchar(x) / 4, {
    expect_identical(hr_count_tokens(c("abcde", "abcd")), c(2L, 1L))
  })
  with_tokenizer("fix2_max", function(x) rep(.Machine$integer.max, length(x)), {
    expect_identical(hr_count_tokens("x"), .Machine$integer.max)
  })
})

test_that("a tokenizer that is not vectorised is still refused", {
  with_tokenizer("fix2_len", function(x) 3L, {
    expect_error(hr_count_tokens(c("a", "b")), "wrong number of counts")
    expect_identical(hr_count_tokens("a"), 3L)
  })
})

test_that("a prompt past the window is not sent as 0 tokens under a failing tokenizer", {
  cl <- hr_mock_client()
  big <- strrep("word ", 400000)
  with_tokenizer("fix2_flaky", function(x) rep(NA_integer_, length(x)), {
    tr <- hr_trace(governor = hr_governor(max_tokens_total = 20000))
    res <- tryCatch(hr_call(cl, big, trace = tr, max_output = 100), error = function(e) e)
    # Either the call stops, or it comes back refused. It never succeeds.
    sent_ok <- !inherits(res, "error") && isTRUE(res$ok)
    expect_false(sent_ok)
  })
})

test_that("built-in tokenizers still count blank and NA entries as 0", {
  old <- hr_tokenizer()
  on.exit(hr_set_tokenizer(old), add = TRUE)
  for (t in c("heuristic", "words", "chars")) {
    hr_set_tokenizer(t)
    out <- hr_count_tokens(c("the quick brown fox", "", NA))
    expect_true(out[1] > 0L, info = t)
    expect_identical(out[2:3], c(0L, 0L), info = t)
  }
  expect_identical(hr_count_tokens(character(0)), integer(0))
})

test_that("a bare NA for a blank entry counts as 0 when every entry is blank", {
  sap <- function(x) sapply(x, function(s) if (!is.na(s) && nzchar(s)) nchar(s) else NA,
                            USE.NAMES = FALSE)
  with_tokenizer("fix2_sap", sap, {
    expect_identical(hr_count_tokens(c("abc", "")), c(3L, 0L))
    expect_identical(hr_count_tokens(""), 0L)
    expect_identical(hr_count_tokens(c("", NA)), c(0L, 0L))
  })
  with_tokenizer("fix2_allna", function(x) rep(NA, length(x)), {
    expect_identical(hr_count_tokens(""), 0L)
    expect_error(hr_count_tokens("abc"), class = "hr_tokenizer_failed")
    expect_error(hr_count_tokens(c("", "abc")), class = "hr_tokenizer_failed")
  })
  # TRUE and FALSE are not counts.
  with_tokenizer("fix2_lgl", function(x) rep(TRUE, length(x)), {
    expect_error(hr_count_tokens("abc"), class = "hr_tokenizer_failed")
    expect_error(hr_count_tokens(""), class = "hr_tokenizer_failed")
  })
  with_tokenizer("fix2_lgl_mixed", function(x) c(NA, FALSE)[seq_along(x)], {
    expect_error(hr_count_tokens(c("", "")), class = "hr_tokenizer_failed")
  })
})

test_that("a function registered as tiktoken is used without Python", {
  local_registries()
  local_mocked_bindings(tiktoken_available = function() FALSE)
  expect_error(hr_set_tokenizer("tiktoken"), "needs the reticulate package")
  hr_set_tokenizer("tiktoken", function(x) nchar(x))
  expect_identical(hr_tokenizer(details = TRUE), list(name = "tiktoken", custom = TRUE))
  expect_identical(hr_count_tokens("abc"), 3L)
  # Its counts are no longer those of the model's own encoding.
  expect_identical(harnessr:::local_provenance(), "estimated")
})
