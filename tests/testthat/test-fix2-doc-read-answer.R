# One answer's slice of a shared trace prices cached input and cache writes
# at their own rates, as the live trace and hr_trace_cost() do.

fix2_cache_model <- function(name) {
  hr_register_model(name, context_window = 100000L, max_output = 4000L,
                    input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
                    cache_write_usd = 3.75)
}

fix2_reads <- function(model, usage, n = 2L) {
  h <- function(m, p) gr_result(TRUE, text = "Revenue was 45.2 million dollars.", usage = usage)
  cl <- hr_mock_client(h)
  ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
  tr <- hr_trace()
  ans <- lapply(seq_len(n), function(i) {
    gr_read(ch, sprintf("What was revenue in year %d?", i), cl,
            list(reader = "stuff", model = model), trace = tr)
  })
  list(trace = tr, answers = ans)
}

test_that("a slice prices cached input at the cached rate", {
  fix2_cache_model("fix2-cache-a")
  r <- fix2_reads("fix2-cache-a", list(input = 10000L, output = 100L, cached_input = 9000L,
                                       provenance = "provider"))
  one <- (1000 * 3 + 9000 * 0.3 + 100 * 15) / 1e6
  expect_equal(r$trace$spent_usd, 2 * one)
  for (a in r$answers) {
    s <- answer_trace(a)
    expect_false(identical(s, r$trace))
    expect_equal(s$spent_usd, one)
    expect_equal(s$spent_usd, sum(hr_trace_cost(s)$usd))
    expect_lte(s$spent_usd, r$trace$spent_usd)
    j <- jsonlite::fromJSON(as_json(a), simplifyVector = FALSE)
    expect_equal(j$trace$spent_usd, one)
  }
  parts <- vapply(r$answers, function(a) answer_trace(a)$spent_usd, numeric(1))
  expect_equal(sum(parts), r$trace$spent_usd)
})

test_that("a slice prices cache writes at the write rate", {
  fix2_cache_model("fix2-cache-b")
  r <- fix2_reads("fix2-cache-b", list(input = 10000L, output = 100L, cached_input = 2000L,
                                       cache_write = 6000L, provenance = "provider"))
  s <- answer_trace(r$answers[[2]])
  expect_equal(s$spent_usd, sum(hr_trace_cost(s)$usd))
  expect_equal(2 * s$spent_usd, r$trace$spent_usd)
  # More than the plain input price: a cache write costs more than input.
  expect_gt(s$spent_usd, 0)
  expect_false(isTRUE(all.equal(s$spent_usd, (10000 * 3 + 100 * 15) / 1e6)))
})

test_that("a slice with no cache breakdown is priced as before", {
  fix2_cache_model("fix2-cache-c")
  r <- fix2_reads("fix2-cache-c", list(input = 10000L, output = 100L, provenance = "provider"))
  s <- answer_trace(r$answers[[2]])
  expect_equal(s$spent_usd, (10000 * 3 + 100 * 15) / 1e6)
  expect_equal(s$spent_usd, sum(hr_trace_cost(s)$usd))
})

test_that("evidence placed in no chunk is said to be, and does not hide a chunk's page", {
  where <- harnessr:::evidence_locations
  ev <- data.frame(chunk_id = c(NA, 2L, NA, 3L), text = letters[1:4], page = c(NA, 7L, NA, NA),
                   section = c(NA, "Results", NA, NA))
  expect_identical(where(ev), "chunk 2 (p. 7, \"Results\"), chunk 3, text placed in no chunk")
  expect_identical(where(ev[c(1, 3), ]), "text placed in no chunk")
  expect_identical(where(ev[c(2, 4), ]), "chunk 2 (p. 7, \"Results\"), chunk 3")
  a <- new_answer("Include.", "screen", "Relevant?", 2L, hr_trace(), evidence = ev[1:2, ])
  expect_output(print(a), "Evidence: chunk 2 (p. 7, \"Results\"), text placed in no chunk", fixed = TRUE)
})

test_that("every note that lists things is an array with one element", {
  lists <- list(chunks_read = 2L, chunks_cut = 2L, findings_cited = 1L, clean_members = "stuff",
                answered_by = "skim", unskipped = 3L, sign_mismatch = "n", model_picks = "arm",
                agreement = "3/3", criteria_status = "met")
  a <- new_answer("Yes.", "r", "Q?", 1L, hr_trace(), notes = lists)
  j <- jsonlite::parse_json(as_json(a))$notes
  for (n in names(lists)) expect_identical(j[[n]], list(lists[[n]]), info = n)
})

test_that("map_reduce's count of chunks that answered is a number in JSON", {
  notes_of <- function(notes) {
    jsonlite::parse_json(as_json(new_answer("Yes.", "r", "Q?", 1L, hr_trace(), notes = notes)))$notes
  }
  expect_identical(notes_of(list(chunks = 18L, answered = 18L))$answered, 18L)
  j <- notes_of(list(answered = "map_reduce",
                     member_notes = list(map_reduce = list(answered = 4L), nested = list(answered = "skim"))))
  expect_identical(j$answered, list("map_reduce"))
  expect_identical(j$member_notes$map_reduce$answered, 4L)
  expect_identical(j$member_notes$nested$answered, list("skim"))
})

test_that("one field's agreement and one criterion's status are arrays in an answer's JSON", {
  notes_of <- function(a) jsonlite::parse_json(as_json(a))$notes
  ch <- quiet(gr_segment("We ran a cohort study of adults.", list(method = "paragraph", max_tokens = 100)))
  read <- function(reply, ...) {
    cl <- hr_mock_client(function(messages, params) reply)
    notes_of(quiet(gr_read(ch, "extract", cl, gr_read_spec("extract", fields = gr_fields(...)))))
  }
  one <- '{"design":"cohort study","design__quote":"We ran a cohort study of adults."}'
  expect_identical(read(one, design = "The study design")$agreement, list("1/1"))
  two <- sub("}", ',"who":"adults","who__quote":"We ran a cohort study of adults."}', one, fixed = TRUE)
  expect_identical(read(two, design = "The study design", who = "Who was studied")$agreement,
                   list("1/1", "1/1"))
  expect_identical(read("{}", design = "The study design")$agreement, list())

  cl <- hr_mock_client(function(messages, params) {
    paste0('{"decision":"include","reason":"Adults.","criterion":null,"quote":null,',
           '"criteria":[{"criterion":"Enrols adults","status":"met"}]}')
  })
  x <- quiet(gr_screen("We ran a cohort study of adults.", question = "Does it work?",
                       include = "Enrols adults", client = cl, criteria_schema = "per_criterion",
                       keep_answers = TRUE))
  expect_identical(notes_of(x$answers[[1L]])$criteria_status, list("met"))
})

test_that("an answer's record holds only its own run's refusals and stop", {
  long <- paste(sprintf("Item %d of the plan cost %d pounds in the year.", 1:150, 100 + 1:150),
                collapse = " ")
  ch <- suppressMessages(gr_segment(gr_ingest(long, gr_ingest_spec(min_chars = 1)),
                                    list(method = "fixed", max_tokens = 400)))
  cl <- hr_mock_client(function(m, p) "Item 1 cost 101 pounds.")
  record <- function(a) jsonlite::fromJSON(as_json(a), simplifyVector = FALSE)$trace
  read <- function(tr, how) {
    suppressWarnings(suppressMessages(gr_read(ch, "What did item 1 cost?", cl, how, trace = tr)))
  }
  tr <- hr_trace(governor = hr_governor(max_calls = 50))
  first <- read(tr, "stuff")
  before <- record(first)
  expect_false(before$budget_stop)
  tr$governor <- hr_governor(max_tokens_total = tr$tokens_in + tr$tokens_out + 1500)
  second <- read(tr, "refine")
  expect_true(tr$budget_stop)
  after <- record(first)
  expect_false(after$budget_stop)
  expect_null(after$stop_reason)
  expect_length(after$refusals, 0L)
  own <- record(second)
  expect_true(own$budget_stop)
  expect_identical(own$stop_reason, tr$stop_reason)
  expect_length(own$refusals, length(tr$refusals))
  # A read made after the limit was raised was not stopped either.
  tr$governor <- hr_governor(max_calls = 50)
  third <- record(read(tr, "stuff"))
  expect_false(third$budget_stop)
  expect_length(third$refusals, 0L)

  # A request refused right after the read, with no step between, is not the read's.
  tr <- hr_trace(governor = hr_governor(max_calls = 1))
  clean <- read(tr, "stuff")
  hr_call(cl, "Another question?", trace = tr)
  expect_length(tr$refusals, 1L)
  expect_false(record(clean)$budget_stop)
  expect_length(record(clean)$refusals, 0L)
})

test_that("a slice of a replayed trace counts only its own steps' recorded cost", {
  tr <- hr_trace()
  step <- function(i, usd) list(step = i, label = "x", model = "mock", cached = TRUE, ok = TRUE,
                                tokens = list(input = 1L, output = 1L), budget_usd = usd)
  tr$steps <- list(step(1L, 0.25), step(2L, 0.5))
  tr$replayed_usd <- 0.75
  expect_equal(harnessr:::trace_slice(tr, 2L)$replayed_usd, 0.5)
})

test_that("a refusal in another read does not change what an answer says of its limit", {
  tr <- hr_trace()
  tr$steps <- lapply(1:4, function(i) list(step = i, label = "x", kind = "local", ok = TRUE))
  tr$refusals <- list(list(label = "embed.request", limit = "model", after_step = 1L),
                      list(label = "refine.revise", limit = "tokens", after_step = 4L))
  a <- new_answer("x", "stuff", "q", 1L, tr, partial = TRUE, notes = list(limit_refused = "model"))
  a$trace_steps <- c(first = 1L, last = 2L)
  expect_true(harnessr:::only_embeddings_refused(a))
})

test_that("a document's record keeps the limit that stopped its segmenting, and a later one's does not", {
  long <- paste(sprintf("Item %d of the plan cost %d pounds in the year.", 1:150, 100 + 1:150),
                collapse = " ")
  cl <- hr_mock_client(function(m, p) "Item 1 cost 101 pounds.")
  record <- function(a) jsonlite::fromJSON(as_json(a), simplifyVector = FALSE)$trace
  run <- function(tr, ...) {
    suppressWarnings(suppressMessages(answer_document(long, "What did item 1 cost?", "fast",
                                                      client = cl, trace = tr, ...)))
  }
  tr <- hr_trace(governor = hr_governor(max_tokens_total = 5000))
  a <- run(tr, method = "contextual", context_source = "llm", max_tokens = 400)
  expect_true("segment.context" %in% vapply(tr$refusals, function(r) r$label, ""))
  n <- length(tr$refusals)
  tr$governor <- hr_governor(max_calls = 100)
  b <- run(tr)
  tr$governor <- hr_governor(max_calls = tr$calls)
  hr_call(cl, "Another question?", trace = tr)
  expect_length(tr$refusals, n + 1L)
  expect_length(record(a)$refusals, n)
  expect_true(record(a)$budget_stop)
  expect_identical(record(a)$stop_reason, "tokens")
  expect_length(record(b)$refusals, 0L)
  expect_false(record(b)$budget_stop)
})
