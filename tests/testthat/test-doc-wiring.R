# test-doc-wiring.R: settings that must reach the requests they describe, and
# the records and conditions the document layer hands back.

params_by_label <- function(client, field) {
  calls <- client$calls()
  stats::setNames(lapply(calls, function(x) x$params[[field]]),
                  vapply(calls, function(x) x$label, character(1)))
}

tool_script <- function() hr_script_client(list(
  list(reply = "", tool_calls = list(list(id = "c1", name = "search_document",
                                          arguments = list(query = "revenue")))),
  "Revenue was 45.2 million dollars [chunk 1]."))

test_that("hr_tool_loop() sends its temperature with every request", {
  add <- hr_tool_fn(hr_tool("add", "Add.", list(type = "object",
                                               properties = list(a = list(type = "number")))),
                    function(args) "1")
  cl <- hr_script_client(list(
    list(reply = "", tool_calls = list(list(id = "c1", name = "add", arguments = '{"a": 1}'))),
    "Done."))
  out <- hr_tool_loop(cl, list(list(role = "user", content = "Add.")), add, temperature = 0.3)
  expect_identical(out$stop, "answered")
  temps <- params_by_label(cl, "temperature")
  expect_length(temps, 2L)
  expect_true(all(vapply(temps, identical, logical(1), 0.3)))
})

test_that("the agentic reader sends the spec's temperature", {
  chunks <- suppressMessages(gr_segment(gr_example(), list(method = "paragraph", max_tokens = 200)))
  cl <- tool_script()
  ans <- suppressMessages(gr_read(chunks, "What was revenue?", cl,
                                  gr_read_spec("agentic", temperature = 0.2)))
  temps <- params_by_label(cl, "temperature")
  expect_true(length(temps) >= 2L)
  expect_true(all(grepl("^agentic\\.step", names(temps))))
  expect_true(all(vapply(temps, identical, logical(1), 0.2)))
})

test_that("premise = TRUE on the agentic reader warns that it has no effect", {
  expect_warning(gr_read_spec("agentic", premise = TRUE), class = "gr_read_premise_ignored")
  expect_no_warning(gr_read_spec("stuff", premise = TRUE))
})

test_that("a recipe's model and temperature reach the segmenters that call a model", {
  ctx <- gr_segment_spec("contextual", max_tokens = 200, context_source = "llm")
  cl <- hr_backend_client(function(m, p) "An excerpt about revenue.", model = "gpt-4o-mini")
  suppressWarnings(suppressMessages(answer_document(
    gr_example(), "What was revenue?",
    gr_recipe("ctx", segment = ctx,
              read = gr_read_spec("stuff", model = "gpt-4.1-mini", temperature = 0.4)),
    client = cl)))
  models <- params_by_label(cl, "model")
  temps <- params_by_label(cl, "temperature")
  seg <- names(models) == "segment.context"
  expect_true(any(seg))
  expect_true(all(unlist(models[seg]) == "gpt-4.1-mini"))
  expect_true(all(vapply(temps[seg], identical, logical(1), 0.4)))
  expect_true(all(unlist(models[names(models) == "stuff.answer"]) == "gpt-4.1-mini"))

  # Without a model in the recipe, the segmenter asks the client's.
  cl2 <- hr_backend_client(function(m, p) "An excerpt about revenue.", model = "gpt-4o-mini")
  suppressWarnings(suppressMessages(answer_document(
    gr_example(), "What was revenue?", gr_recipe("ctx", segment = ctx, read = "stuff"),
    client = cl2)))
  m2 <- params_by_label(cl2, "model")
  expect_true(all(unlist(m2[names(m2) == "segment.context"]) == "gpt-4o-mini"))
})

test_that("the proposition segmenter is sent the recipe's model too", {
  seg <- gr_segment_spec("proposition")
  read <- gr_read_spec("stuff", model = "gpt-4.1-mini", temperature = 0.1)
  spec <- segment_for_read(seg, read)
  expect_identical(spec$model, "gpt-4.1-mini")
  expect_identical(spec$temperature, 0.1)
  cl <- hr_backend_client(function(m, p) '{"propositions": ["Revenue rose."]}',
                          model = "gpt-4o-mini")
  suppressWarnings(suppressMessages(gr_segment(gr_example(), spec, client = cl)))
  models <- params_by_label(cl, "model")
  expect_true(any(names(models) == "segment.proposition"))
  expect_true(all(unlist(models[names(models) == "segment.proposition"]) == "gpt-4.1-mini"))
})

test_that("a segmenter that sends no request is not handed the model", {
  read <- gr_read_spec("stuff", model = "gpt-4.1-mini", temperature = 0.1)
  for (m in c("paragraph", "semantic", "contextual")) {
    seg <- gr_segment_spec(m)
    expect_identical(segment_for_read(seg, read), seg)
  }
  seg <- gr_segment_spec("proposition")
  expect_identical(segment_for_read(seg, gr_read_spec("stuff")), seg)
})

test_that("a clustered validation is saved with its file and changes record_sha256 only", {
  cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                         mode = "grade")
  set.seed(3)
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- ifelse(runif(120) < 0.9, human, !human)
  labels <- data.frame(judge = judge, human = human)
  a <- hr_judge_validate(cfg, labels, B = 100)
  b <- hr_judge_validate(cfg, labels, B = 100, cluster = rep(1:20, 6))
  b$validated_at <- a$validated_at
  b$hash <- validation_hash(b)
  expect_identical(a$hash, b$hash)
  expect_false(identical(validation_record_sha256(a), validation_record_sha256(b)))

  path <- tempfile(fileext = ".json")
  on.exit(unlink(path))
  hr_judge_validation_save(b, path)
  back <- hr_judge_validation_read(path)
  expect_equal(back$clustered, b$clustered)
  expect_true(isTRUE(hr_judge_valid(back, cfg)))
})

test_that("hidden-text warnings and stage errors name no internal function", {
  w <- tryCatch(hidden_warn(data.frame(kind = "white text", removed = FALSE), "flag", "doc.pdf"),
                warning = function(w) w)
  expect_s3_class(w, "gr_hidden_text")
  expect_null(conditionCall(w))

  ch <- suppressMessages(gr_segment(gr_example(), list(method = "paragraph", max_tokens = 200)))
  ch$chunks$text <- seq_len(nrow(ch$chunks))
  e <- tryCatch(gr_validate_chunks(ch), error = function(e) e)
  expect_s3_class(e, "gr_invalid_stage")
  expect_null(conditionCall(e))
  e <- tryCatch(gr_validate_chunks(list()), error = function(e) e)
  expect_s3_class(e, "gr_invalid_stage")
  expect_null(conditionCall(e))
})

test_that("stage checks refuse an NA id, as documented", {
  ch <- suppressMessages(gr_segment(gr_example(), list(method = "paragraph", max_tokens = 200)))
  ch$chunks$chunk_id[1] <- NA
  expect_error(gr_validate_chunks(ch), class = "gr_invalid_stage")
  claims <- structure(list(
    claims = data.frame(claim_id = c(1L, NA), claim = c("a", "b"), kind = "finding"),
    support = data.frame(claim_id = 1L, study = 1L, role = "supports"),
    studies = data.frame(study = 1:2, document = c("a.txt", "b.txt"))),
    class = "gr_claims")
  e <- tryCatch(gr_validate_claims(claims), gr_invalid_stage = function(e) e)
  expect_identical(e$field, "claims$claim_id")
  # chunks_used may be NULL.
  ans <- suppressMessages(gr_read(
    suppressMessages(gr_segment(gr_example(), list(method = "paragraph", max_tokens = 200))),
    "What was revenue?", hr_mock_client(), "stuff"))
  ans$chunks_used <- NULL
  expect_invisible(gr_validate_answer(ans))
})

test_that("evidence sources name no author, paper or citation key", {
  schemas <- list(.gr_read_schema, .gr_segment_schema, .gr_ingest_schema)
  sources <- c(unlist(lapply(schemas, function(s) {
    vapply(s, function(p) as.character(p$evidence$source %||% ""), character(1))
  })), vapply(.gr_stage_evidence, function(e) as.character(e$source), character(1)))
  expect_true(any(grepl("BM25", sources)))
  expect_false(any(grepl("et al\\.|\\(\\d{4}\\)|\\b(19|20)\\d\\d\\b", sources)))
})

test_that("an error names the exported function called, not an internal helper", {
  e <- tryCatch(gr_read_spec("no-such-reader"), error = function(e) e)
  expect_s3_class(e, "gr_error")
  call <- conditionCall(e)
  if (!is.null(call)) expect_true(as.character(call[[1]]) %in% getNamespaceExports("harnessr"))
  inner <- function() harnessr:::gr_abort("inside", class = "gr_test")
  expect_null(conditionCall(tryCatch(inner(), error = function(e) e)))
})
