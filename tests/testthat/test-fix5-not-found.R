# When "not found" is right: a read whose requests failed did not look
# everywhere, and an ensemble is partial only when one of its members was.

nf_chunks <- function(n = 4L) {
  text <- paste(sprintf("Section %d covers site %s, where staff planted %d trees in the spring.",
                        seq_len(n), LETTERS[seq_len(n)], 100L + seq_len(n)), collapse = "\n\n")
  quiet(gr_segment(text, list(method = "paragraph", max_tokens = 20L)))
}

# Finds nothing; a request about site `fails` gives an error.
nf_client <- function(fails = NULL) {
  hr_mock_client(function(m, p) {
    said <- paste(vapply(m, function(x) paste(unlist(x$content), collapse = ""), ""), collapse = "\n")
    if (!is.null(fails) && grepl(paste0("site ", fails), said, fixed = TRUE)) {
      stop("HTTP 500: server error")
    }
    "NOT_IN_DOCUMENT"
  })
}

nf_read <- function(spec, fails = NULL) {
  quiet(gr_read(nf_chunks(), "Who chairs the board?", nf_client(fails), spec))
}
nf_score <- function(a, label = "NOT_IN_DOCUMENT") gr_scorer_answer()$fn(NULL, a, label)

test_that("\"not found\" is not right when requests of the read failed", {
  for (r in c("map_reduce", "skim", "refine", "hierarchical")) {
    clean <- nf_read(list(reader = r))
    expect_true(nf_score(clean)$correct, info = r)

    cut <- nf_read(list(reader = r), fails = "B")
    expect_match(cut$answer, "NOT_IN_DOCUMENT", fixed = TRUE, info = r)
    # What the read came to is not changed, only what it scores.
    expect_identical(cut$outcome, "not_found", info = r)
    expect_true(cut$partial, info = r)
    got <- nf_score(cut)
    expect_false(got$correct, info = r)
    expect_identical(got$failure_kind, "error", info = r)
    # An answer was expected: the kind stays as it was.
    expect_identical(nf_score(cut, "12400")$failure_kind, "not_in_document", info = r)
  }
  expect_true(nf_score("NOT_IN_DOCUMENT")$correct)
  expect_true(nf_score(list(answer = "NOT_IN_DOCUMENT", note = "x"))$correct)
})

test_that("an ensemble whose members read cleanly and found nothing is not partial", {
  both <- list(reader = "ensemble", members = c("retrieve", "map_reduce"), top_k = 1L)
  a <- nf_read(both)
  expect_identical(a$outcome, "not_found")
  expect_false(a$partial)
  expect_identical(a$notes$clean_members, both$members)
  expect_true(nf_score(a)$correct)
  expect_length(gr_answer_notes(a)$reasons, 0L)

  # One member lost a chunk: partial, and right, since the other looked where
  # it meant to and found nothing.
  first <- nf_read(list(reader = "retrieve", top_k = 1L))$chunks_used
  lost <- setdiff(1:4, first)[1L]
  b <- nf_read(both, fails = LETTERS[lost])
  expect_true(b$partial)
  expect_identical(b$notes$clean_members, "retrieve")
  expect_true(nf_score(b)$correct)

  # No member read cleanly.
  d <- nf_read(list(reader = "ensemble", members = c("skim", "map_reduce")), fails = "B")
  expect_true(d$partial)
  expect_length(d$notes$clean_members, 0L)
  expect_identical(nf_score(d)$failure_kind, "error")
})

test_that("a member that is partial but lost no request still counts in an ensemble", {
  # The first member's answer request is the first without a schema; one of
  # map_reduce's, after it, fails.
  client <- function() {
    k <- 0L
    hr_mock_client(function(m, p) {
      if ("can_answer" %in% names(p$schema$properties)) {
        return('{"can_answer":false,"answer":"","next_query":""}')
      }
      k <<- k + 1L
      if (k == 3L) stop("HTTP 500: server error") else "NOT_IN_DOCUMENT"
    }, embed_handler = function(texts, params) stop("HTTP 404: no embeddings"))
  }
  for (first in c("iterative", "retrieve")) {
    alone <- quiet(gr_read(nf_chunks(), "Who chairs the board?", client(), first))
    expect_true(alone$partial, info = first)
    expect_true(nf_score(alone)$correct, info = first)
    a <- quiet(gr_read(nf_chunks(), "Who chairs the board?", client(),
                       list(reader = "ensemble", members = c(first, "map_reduce"))))
    expect_identical(a$notes$failed_calls, 1, info = first)
    expect_identical(a$notes$clean_members, first)
    expect_true(a$partial, info = first)
    expect_true(nf_score(a)$correct, info = first)
  }
})
