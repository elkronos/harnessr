# gr_seg_recall() under a limit on requests, and gr_seg_boundaries() on long
# and non-ASCII documents.

# A document of `n` records, a question per record, and an embedder that
# knows "alphaNNN" in a question is "betaNNN" in the document. Word overlap
# cannot know that, so the lexical fallback ranks differently.
recall_fixture <- function(n) {
  paras <- sprintf("Record beta%03d. The reading taken at this station was %d units in the period.",
                   seq_len(n), 1000L + seq_len(n) * 7L)
  qs <- stats::setNames(sprintf("What was the reading for alpha%03d?", seq_len(n)),
                        sprintf("q%03d", seq_len(n)))
  ref <- gr_qa_reference(qs, documents = paste(paras, collapse = "\n\n"),
                         answers = as.list(as.character(1000L + seq_len(n) * 7L)), split = "test")
  embed <- function(texts, params) {
    id <- as.integer(sub(".*(alpha|beta)([0-9]{3}).*", "\\2", texts))
    m <- matrix(0, length(texts), n)
    m[cbind(seq_along(texts), id)] <- 1
    m
  }
  list(ref = ref, client = hr_backend_client(function(messages, params) "x", embed = embed),
       seg = list(method = "paragraph", max_tokens = 32))
}

# Runs `expr`, muffling warnings, and returns its value with their classes.
with_warning_classes <- function(expr) {
  seen <- character(0)
  value <- withCallingHandlers(expr, warning = function(w) {
    seen <<- c(seen, class(w)[1])
    invokeRestart("muffleWarning")
  })
  list(value = value, classes = seen)
}

test_that("gr_seg_recall marks the questions a request limit sent to the lexical fallback", {
  old <- hr_options(verbose = FALSE, cache_embeddings = FALSE)
  on.exit(hr_options(old))
  fx <- recall_fixture(6L)
  # 12 embedding requests against a limit of 9: the last 3 questions of the
  # second segmenter are ranked on the fallback. The cache is off, or the
  # second segmenter would find every vector of the first there.
  got <- with_warning_classes(
    gr_seg_recall(fx$ref, list(first = fx$seg, second = fx$seg), k = 1, client = fx$client,
                  governor = hr_governor(max_calls = 9, reserve_calls = 0)))
  r <- got$value
  expect_identical(r$fallback, c(0L, 3L))
  expect_identical(sum(got$classes == "gr_seg_recall_mixed"), 1L)
  ranks <- attr(r, "ranks")
  expect_identical(ranks$fallback, rep(c(FALSE, TRUE), c(9L, 3L)))
  expect_equal(r$recall[1], 1)
  expect_lt(r$recall[2], 1)
  # The session's limit does the same when no governor is given.
  limits <- hr_options(max_calls = 9, reserve_calls = 0)
  on.exit(hr_options(limits), add = TRUE)
  session <- with_warning_classes(
    gr_seg_recall(fx$ref, list(first = fx$seg, second = fx$seg), k = 1, client = fx$client))
  expect_identical(session$value$fallback, c(0L, 3L))
  expect_true("gr_seg_recall_mixed" %in% session$classes)
})

test_that("gr_seg_recall's governor gives a comparison room the session limit does not", {
  old <- hr_options(verbose = FALSE, max_calls = 9, reserve_calls = 0,
                    cache_embeddings = FALSE)
  on.exit(hr_options(old))
  fx <- recall_fixture(6L)
  got <- with_warning_classes(
    gr_seg_recall(fx$ref, list(first = fx$seg, second = fx$seg), k = 1, client = fx$client,
                  governor = hr_governor(max_calls = 50, reserve_calls = 0)))
  expect_identical(got$value$fallback, c(0L, 0L))
  expect_equal(got$value$recall, c(1, 1))
  expect_false(any(got$classes %in% c("gr_seg_recall_mixed", "gr_embed_fallback")))
  expect_false(any(attr(got$value, "ranks")$fallback))
  expect_error(gr_seg_recall(fx$ref, list(fx$seg), client = fx$client, governor = list()),
               class = "gr_bad_setting")
})

test_that("gr_seg_recall folds its requests into a given trace and keeps to its governor", {
  old <- hr_options(verbose = FALSE, cache_embeddings = FALSE)
  on.exit(hr_options(old))
  fx <- recall_fixture(6L)
  parent <- hr_trace(governor = hr_governor(max_calls = 9, reserve_calls = 0))
  got <- with_warning_classes(
    gr_seg_recall(fx$ref, list(first = fx$seg, second = fx$seg), k = 1, client = fx$client,
                  trace = parent))
  expect_identical(got$value$fallback, c(0L, 3L))
  expect_identical(as.integer(hr_trace_summary(parent)$embed_calls), 9L)
  expect_error(gr_seg_recall(fx$ref, list(fx$seg), client = fx$client, trace = "x"),
               class = "gr_bad_trace")
})

test_that("gr_seg_recall counts no fallback when the lexical embedder was asked for", {
  old <- hr_options(verbose = FALSE, embedder = "lexical")
  on.exit(hr_options(old))
  doc <- paste("Revenue was 45.2 million dollars in fiscal 2024.",
               "The plant in Leeds made 12,400 units.", sep = "\n\n")
  ref <- gr_qa_reference(c(rev = "What was revenue?", cut = "What was missing?"),
                         documents = doc, answers = list("45.2 million", "not in the text"),
                         split = "test")
  r <- expect_no_warning(gr_seg_recall(ref, list(one = list(method = "sentence", max_tokens = 32)),
                                       k = 1))
  expect_identical(r$fallback, 0L)
  # A question whose answer is in no chunk is not ranked at all.
  expect_identical(attr(r, "ranks")$fallback, c(FALSE, NA))
})

test_that("gr_seg_boundaries places segments the same on non-ASCII, overlapped and repeated text", {
  s <- c("Le café était fermé.", "See note 3.", "Naïve Bayes gagne à Zürich.", "See note 3.",
         "日本語の文です.", "The end came.")
  doc <- paste(s, collapse = " ")
  # A repeated sentence stays in the segment it occurs in.
  b <- gr_seg_boundaries(c(paste(s[1:2], collapse = " "), paste(s[3:4], collapse = " "),
                           paste(s[5:6], collapse = " ")), doc)
  expect_identical(as.integer(b), c(0L, 1L, 0L, 1L, 0L))
  expect_identical(attr(b, "unplaced"), 0L)
  # Overlap: the second segment starts inside the first and adds no boundary.
  over <- gr_seg_boundaries(c(paste(s[1:3], collapse = " "), paste(s[3:6], collapse = " ")), doc)
  expect_identical(as.integer(over), c(0L, 0L, 1L, 0L, 0L))
  # A cut inside a word of accented letters counts at the end of its sentence.
  cut <- gr_seg_boundaries(c("Le café était fermé. See note 3. Naïve Bayes gagne à Zü",
                             "rich. See note 3. 日本語の文です. The end came."), doc)
  expect_identical(as.integer(cut), c(0L, 0L, 1L, 0L, 0L))
  # A segment that is the text of an earlier one is placed after it: the
  # second "See note 3." is the occurrence after the first segment's start.
  rep2 <- gr_seg_boundaries(c(s[1], s[2], s[3], s[4], paste(s[5:6], collapse = " ")), doc)
  expect_identical(as.integer(rep2), c(1L, 1L, 1L, 1L, 0L))
  expect_identical(attr(rep2, "unplaced"), 0L)
})

test_that("gr_seg_boundaries does not slow with the square of the document's length", {
  skip_on_cran()
  n <- 16000L
  s <- sprintf("Sentence number %d says somé thing about item %d here.", seq_len(n), seq_len(n))
  segs <- vapply(split(s, (seq_len(n) - 1L) %/% 10L), paste, "", collapse = " ")
  doc <- paste(s, collapse = " ")
  took <- system.time(b <- gr_seg_boundaries(segs, doc))[["elapsed"]]
  expect_identical(sum(b), length(segs) - 1L)
  expect_identical(attr(b, "unplaced"), 0L)
  # About a second. Copying the rest of the document for every sentence took
  # more than half a minute.
  expect_lt(took, 15)
})

test_that("a k past the integer range counts every ranked chunk", {
  fx <- recall_fixture(4L)
  go <- function(k) suppressWarnings(suppressMessages(gr_seg_recall(fx$ref, list(one = fx$seg), k = k)))
  got <- go(c(1, 3e9))
  expect_identical(got$k, c(1L, .Machine$integer.max))
  expect_identical(got$hits[2], go(100)$hits)
})
