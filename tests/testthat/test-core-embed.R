# test-core-embed.R: vector comparison refuses mixed spaces, and BM25 scores
# are what the textbook formula gives.

test_that("cosine_similarity() errors on vectors of different lengths", {
  a <- rep(1, 64); b <- rep(1, 1536)
  expect_error(harnessr:::cosine_similarity(a, b), class = "hr_dim_mismatch")
  err <- tryCatch(harnessr:::cosine_similarity(a, b), error = identity)
  expect_identical(err$dims, c(64L, 1536L))
  expect_match(conditionMessage(err), "64 and 1536 dimensions", fixed = TRUE)
  expect_error(harnessr:::cosine_similarity(numeric(0), 1), class = "hr_dim_mismatch")
  # Equal lengths behave as before.
  expect_equal(harnessr:::cosine_similarity(c(1, 0, 0), c(1, 1, 0)), 1 / sqrt(2))
  expect_equal(harnessr:::cosine_similarity(c(0, 0), c(1, 1)), 0)
  expect_equal(harnessr:::cosine_similarity(NULL, 1), 0)
})

test_that("cosine_against() errors when the vector is not as wide as the matrix", {
  m <- matrix(runif(3 * 1536), nrow = 3)
  expect_error(harnessr:::cosine_against(m, rep(1, 512)), class = "hr_dim_mismatch")
  m2 <- rbind(c(1, 0), c(0, 1), c(0, 0))
  expect_equal(harnessr:::cosine_against(m2, c(1, 1)), c(1, 1, 0) / c(sqrt(2), sqrt(2), 1))
  expect_identical(harnessr:::cosine_against(m2[0, , drop = FALSE], c(1, 1)), numeric(0))
})

test_that("bm25_scores() matches the formula worked by hand", {
  docs <- c("revenue rose revenue", "costs fell", "revenue and costs", "")
  q <- "revenue costs"
  k1 <- 1.5; b <- 0.75
  terms <- lapply(docs, function(d) harnessr:::lexical_terms(d, min_chars = 2L))
  lens <- lengths(terms)
  avg <- mean(lens[lens > 0])
  N <- length(docs)
  idf <- function(t) {
    n <- sum(vapply(terms, function(d) t %in% d, logical(1)))
    log(1 + (N - n + 0.5) / (n + 0.5))
  }
  expected <- vapply(seq_along(docs), function(i) {
    if (!lens[i]) return(0)
    sum(vapply(c("revenue", "costs"), function(t) {
      f <- sum(terms[[i]] == t)
      if (!f) return(0)
      idf(t) * f * (k1 + 1) / (f + k1 * (1 - b + b * lens[i] / avg))
    }, numeric(1)))
  }, numeric(1))
  expect_equal(harnessr:::bm25_scores(docs, q), expected)
  expect_identical(harnessr:::bm25_scores(docs, ""), rep(0, 4))
  # A repeated query word counts once.
  expect_identical(harnessr:::bm25_scores(docs, "revenue revenue costs"),
                   harnessr:::bm25_scores(docs, q))
})

test_that("bm25_scores() counts each term's document frequency once", {
  # Counted inside the loop over documents, the membership tests grew with the
  # square of the number of documents; counted once per term they grow with
  # it. Doubling the documents should about double the calls, not quadruple
  # them. A ratio rather than a fixed bound, so other calls to `%in%` made per
  # document (in lexical_terms(), say) do not matter.
  calls <- function(n) {
    docs <- rep(c("alpha beta", "gamma delta", "alpha gamma"), length.out = n)
    ctr <- new.env()
    ctr$n <- 0L
    suppressMessages(trace("%in%", bquote(assign("n", get("n", .(ctr)) + 1L, envir = .(ctr))),
                           print = FALSE))
    s <- tryCatch(harnessr:::bm25_scores(docs, "alpha gamma zeta"),
                  finally = suppressMessages(untrace("%in%")))
    expect_length(s, n)
    ctr$n
  }
  small <- calls(400L)
  large <- calls(800L)
  expect_gt(small, 0L)
  expect_lt(large / small, 3)
})

test_that("offline_only refuses a client's own embed function", {
  old <- hr_options(offline_only = TRUE)
  withr::defer(hr_options(old))
  calls <- 0L
  embed <- function(texts, params) {
    calls <<- calls + 1L
    matrix(as.numeric(nchar(texts)), ncol = 1)
  }
  cl <- hr_backend_client(function(m, p) "x", embed = embed)
  tr <- hr_trace()
  expect_warning(e <- hr_embed(cl, c("some text", "more"), trace = tr), "offline_only",
                 class = "gr_embed_fallback")
  expect_identical(attr(e, "embedding_source"), "lexical")
  expect_error(hr_embed(cl, "some text", fallback = "error"), "offline_only")
  expect_identical(calls, 0L)
  expect_identical(tr$calls, 0L)
  # A mock sends nothing and still answers.
  m <- hr_mock_client(embed_handler = embed)
  expect_no_warning(e <- hr_embed(m, c("some text", "more")))
  expect_identical(attr(e, "embedding_source"), "api")
  expect_identical(calls, 1L)
})

# Rows come back scaled to length 1, so the vector a function gave is told by
# the ratio of its two columns.
embed_ratio <- function(e) e[, 1] / e[, 2]

test_that("a client's own embed function is called in batches and its vectors are kept", {
  seen <- list()
  embed <- function(k) {
    force(k)
    function(texts, params) {
      seen[[length(seen) + 1L]] <<- texts
      cbind(as.numeric(nchar(texts)), k)
    }
  }
  texts <- vapply(seq_len(12), function(i) strrep("a", i), character(1))
  cl <- hr_backend_client(function(m, p) "x", embed = embed(1), id = "embed-batch-test")
  tr <- hr_trace()
  e <- hr_embed(cl, texts, batch_size = 5, trace = tr)
  expect_identical(lengths(seen), c(5L, 5L, 2L))
  expect_identical(unlist(seen), texts)
  expect_identical(tr$calls, 3L)
  expect_length(cl$embeds(), 3L)
  expect_equal(embed_ratio(e), as.numeric(1:12))
  # Again: nothing is sent. With two new texts, only those are.
  expect_equal(hr_embed(cl, texts, trace = tr), e)
  expect_identical(tr$calls, 3L)
  mixed <- hr_embed(cl, c("new one", texts[3:4], "another new"))
  expect_identical(seen[[4]], c("new one", "another new"))
  expect_equal(embed_ratio(mixed), c(7, 3, 4, 11))
  expect_length(seen, 4L)
  # Not with the cache off, for another model, or for another client, even
  # one with the same id.
  hr_embed(cl, texts[1:2], cache = FALSE)
  hr_embed(cl, texts[1:2], model = "other")
  twin <- hr_backend_client(function(m, p) "x", embed = embed(2), id = "embed-batch-test")
  expect_equal(embed_ratio(hr_embed(twin, texts[1:2])), c(1, 2) / 2)
  expect_length(seen, 7L)
  # Vectors hr_embed() refuses are not kept.
  bad <- TRUE
  shaky <- hr_backend_client(function(m, p) "x", embed = function(texts, params) {
    matrix(if (bad) NA_real_ else 1, nrow = length(texts), ncol = 2)
  })
  expect_warning(hr_embed(shaky, texts), "non-finite", class = "gr_embed_fallback")
  bad <- FALSE
  expect_no_warning(good <- hr_embed(shaky, texts))
  expect_identical(attr(good, "embedding_source"), "api")
  # The call cap stops between batches.
  capped <- hr_trace(governor = hr_governor(max_calls = 2))
  expect_warning(hr_embed(cl, texts, batch_size = 5, cache = FALSE, trace = capped),
                 "request 3 of 3", class = "gr_embed_fallback")
  expect_identical(capped$calls, 2L)
})

test_that("a client whose embed function was replaced gets the new function's vectors", {
  calls <- 0L
  cl <- hr_backend_client(function(m, p) "x", embed = function(texts, params) {
    matrix(1, nrow = length(texts), ncol = 2)
  })
  expect_equal(embed_ratio(hr_embed(cl, "a")), 1)
  first <- cl$embed_handler
  cl$embed_handler <- function(texts, params) {
    calls <<- calls + 1L
    cbind(rep(7, length(texts)), 1)
  }
  expect_equal(embed_ratio(hr_embed(cl, "a")), 7)
  expect_equal(embed_ratio(hr_embed(cl, c("a", "b")))[2], 7)
  expect_identical(calls, 2L)
  # Nothing of the new function was kept under the first one's name.
  cl$embed_handler <- first
  expect_equal(embed_ratio(hr_embed(cl, c("a", "b")))[2], 1)
})
