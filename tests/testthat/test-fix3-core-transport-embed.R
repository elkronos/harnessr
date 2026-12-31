# Embeddings requests: retries held to the run's limits, timed-out attempts
# charged, and texts checked by the secret guard.
# Nothing here reaches the network: httr::POST is replaced in every test.

fix3e_timeout <- paste0("Timeout was reached: Operation timed out after 5000 ",
                        "milliseconds with 0 bytes received")

fix3e_model <- function(id = "fix3e-embed") {
  hr_register_model(id, context_window = 8000, max_output = 1, input_usd = 10,
                    kind = "embedding")
  id
}

fix3e_client <- function(model, max_retries = 2L) {
  hr_client(api_key = "sk-local-test-not-a-key", api = "chat", base_url = "https://x.invalid",
            max_retries = max_retries, retry_pause_base = 0, embedding_model = model)
}

fix3e_texts <- function(n = 3L, words = 2000L) {
  vapply(seq_len(n), function(i) paste(rep(paste0("word", i), words), collapse = " "),
         character(1))
}

fix3e_response <- function(status, body) {
  structure(list(url = "https://x.invalid", status_code = status,
                 headers = structure(list(`content-type` = "application/json"),
                                     class = c("insensitive", "list")),
                 content = charToRaw(body)), class = "response")
}

fix3e_ok_body <- function(n, prompt_tokens = 10L) {
  data <- lapply(seq_len(n), function(i) list(index = i - 1L, embedding = c(1, i, 0.5)))
  as.character(jsonlite::toJSON(list(data = data, model = "served",
                                     usage = list(prompt_tokens = prompt_tokens)),
                                auto_unbox = TRUE))
}

fix3e_requests <- function(tr) {
  Filter(function(s) identical(s$label, "embed.request"), tr$steps)
}

fix3e_options <- function(..., env = parent.frame()) {
  old <- hr_options()
  withr::defer(do.call(hr_options, old), envir = env)
  hr_options(...)
}

test_that("each timed-out embeddings attempt is charged the batch's tokens", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  local <- sum(hr_count_tokens(txt))
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix3e_timeout) },
                        .package = "httr")
  tr <- hr_trace()
  m <- quiet(hr_embed(fix3e_client(model), txt, cache = FALSE, trace = tr, embedder = "api"))
  expect_identical(attr(m, "embedding_source"), "lexical")
  expect_identical(sent, 3L)
  step <- tr$steps[[1]]
  expect_false(step$ok)
  expect_identical(step$attempts, 3L)
  expect_identical(as.integer(step$tokens$input), as.integer(3L * local))
  expect_identical(step$tokens$provenance, harnessr:::local_provenance())
  expect_identical(tr$embed_tokens, as.integer(3L * local))
  expect_gt(tr$spent_usd, 0)
})

test_that("an embeddings request that never left is still recorded with no tokens", {
  model <- fix3e_model()
  local_mocked_bindings(POST = function(...) simpleError("Could not resolve host: x.invalid"),
                        .package = "httr")
  tr <- hr_trace()
  quiet(hr_embed(fix3e_client(model), fix3e_texts(), cache = FALSE, trace = tr,
                 embedder = "api"))
  step <- tr$steps[[1]]
  expect_identical(step$attempts, 3L)
  expect_identical(as.integer(step$tokens$input), 0L)
  expect_identical(step$tokens$provenance, "counted")
  expect_identical(tr$embed_tokens, 0L)
  expect_identical(tr$spent_usd, 0)
})

test_that("a timeout before a good embeddings reply is owed one more batch", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  local <- sum(hr_count_tokens(txt))
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    if (sent == 1L) simpleError(fix3e_timeout) else fix3e_response(200L, fix3e_ok_body(3L, 10L))
  }, .package = "httr")
  tr <- hr_trace()
  m <- hr_embed(fix3e_client(model), txt, cache = FALSE, trace = tr, embedder = "api",
                fallback = "error")
  expect_identical(attr(m, "embedding_source"), "api")
  step <- tr$steps[[1]]
  expect_true(step$ok)
  expect_identical(step$attempts, 2L)
  expect_identical(as.integer(step$tokens$input), as.integer(10L + local))
  expect_identical(step$tokens$provenance, harnessr:::local_provenance())
})

test_that("a good embeddings reply with no failed attempt is charged as reported", {
  model <- fix3e_model()
  local_mocked_bindings(POST = function(...) fix3e_response(200L, fix3e_ok_body(3L, 10L)),
                        .package = "httr")
  tr <- hr_trace()
  hr_embed(fix3e_client(model), fix3e_texts(), cache = FALSE, trace = tr, embedder = "api",
           fallback = "error")
  expect_identical(as.integer(tr$steps[[1]]$tokens$input), 10L)
  expect_identical(tr$steps[[1]]$tokens$provenance, "reported")
})

test_that("a 200 embeddings reply that cannot be read is charged the batch", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  local_mocked_bindings(POST = function(...) fix3e_response(200L, "not json"),
                        .package = "httr")
  tr <- hr_trace()
  quiet(hr_embed(fix3e_client(model), txt, cache = FALSE, trace = tr, embedder = "api"))
  step <- tr$steps[[1]]
  expect_false(step$ok)
  expect_identical(as.integer(step$tokens$input), as.integer(sum(hr_count_tokens(txt))))
})

test_that("an embeddings retry is refused when its tokens would pass the spending limit", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  local <- sum(hr_count_tokens(txt))
  one <- local * 10 / 1e6
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix3e_timeout) },
                        .package = "httr")
  # Room for one attempt with its margin, not for a second.
  tr <- hr_trace(governor = hr_governor(max_cost_usd = one * 1.5))
  seen <- NULL
  m <- withCallingHandlers(
    quiet(hr_embed(fix3e_client(model), txt, cache = FALSE, trace = tr, embedder = "api")),
    hr_budget_refused = function(c) seen <<- c)
  expect_identical(sent, 1L)
  expect_identical(attr(m, "embedding_source"), "lexical")
  expect_length(fix3e_requests(tr), 1L)
  expect_identical(tr$steps[[1]]$attempts, 1L)
  expect_match(tr$errors[[1]]$error, "not retried: spending limit reached", fixed = TRUE)
  expect_lte(tr$spent_usd, one * 1.5)
  expect_gt(tr$spent_usd, 0)
  expect_length(tr$refusals, 1L)
  expect_identical(tr$refusals[[1]]$limit, "cost")
  expect_identical(tr$refusals[[1]]$after_step, 1L)
  expect_true(tr$budget_stop)
  expect_s3_class(seen, "hr_budget_refused")
})

test_that("an embeddings retry after a rate limit is asked of the governor too", {
  model <- fix3e_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    fix3e_response(429L, '{"error":{"message":"slow down"}}')
  }, .package = "httr")
  asked <- 0L
  r <- quiet(harnessr:::embed_post(
    fix3e_client(model), "https://x.invalid/embeddings", c(a = "b"), list(),
    admit = function(owed, wait) {
      asked <<- asked + 1L
      if (asked >= 2L) structure(class = c("hr_budget_refused", "condition"),
                                 list(message = "stop", call = NULL, limit = "calls"))
    }))
  expect_identical(sent, 2L)
  expect_identical(attr(r, "attempts"), 2L)
  expect_identical(attr(r, "maybe_billed"), 0L)
  expect_identical(attr(r, "retry_refusal")$limit, "calls")
})

test_that("embed_post() without an admit function retries as it always did", {
  model <- fix3e_model()
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix3e_timeout) },
                        .package = "httr")
  r <- harnessr:::embed_post(fix3e_client(model), "https://x.invalid/embeddings", c(a = "b"),
                             list())
  expect_identical(sent, 3L)
  expect_identical(attr(r, "attempts"), 3L)
  expect_identical(attr(r, "maybe_billed"), 3L)
  expect_null(attr(r, "retry_refusal"))
})

test_that("a client with gate_retries set to FALSE by hand retries embeddings unchecked", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  one <- sum(hr_count_tokens(txt)) * 10 / 1e6
  sent <- 0L
  local_mocked_bindings(POST = function(...) { sent <<- sent + 1L; simpleError(fix3e_timeout) },
                        .package = "httr")
  cl <- fix3e_client(model)
  cl$gate_retries <- FALSE
  tr <- hr_trace(governor = hr_governor(max_cost_usd = one * 1.5))
  quiet(hr_embed(cl, txt, cache = FALSE, trace = tr, embedder = "api"))
  expect_identical(sent, 3L)
  expect_length(tr$refusals, 0L)
  expect_gt(tr$spent_usd, one * 2.9)
})

test_that("a client's embed function that raises is charged the texts once", {
  model <- fix3e_model()
  txt <- fix3e_texts()
  cl <- hr_backend_client(function(messages, params) "ok",
                          embed = function(texts, params) stop("the gateway timed out"))
  tr <- hr_trace()
  quiet(hr_embed(cl, txt, model = model, trace = tr))
  step <- tr$steps[[1]]
  expect_false(step$ok)
  expect_identical(as.integer(step$tokens$input), as.integer(sum(hr_count_tokens(txt))))
  expect_identical(step$tokens$provenance, harnessr:::local_provenance())
})

test_that("the secret guard keeps a credential's value out of an embeddings request", {
  withr::local_envvar(DEPLOY_TOKEN = "not-a-real-token-0123456789")
  value <- Sys.getenv("DEPLOY_TOKEN")
  fix3e_options(secret_guard = TRUE)
  given <- NULL
  cl <- hr_backend_client(function(messages, params) "ok",
                          embed = function(texts, params) {
                            given <<- texts
                            matrix(1, nrow = length(texts), ncol = 3)
                          })
  txt <- c("a chunk", paste("config: token =", value))
  err <- tryCatch(hr_embed(cl, txt, fallback = "error"), error = function(e) e)
  expect_s3_class(err, "hr_secret_outbound")
  expect_s3_class(err, "gr_embed_error")
  expect_match(conditionMessage(err), "DEPLOY_TOKEN", fixed = TRUE)
  expect_false(grepl(value, conditionMessage(err), fixed = TRUE))
  expect_null(given)

  tr <- hr_trace()
  expect_warning(m <- hr_embed(cl, txt, trace = tr), class = "gr_embed_fallback")
  expect_null(given)
  expect_identical(attr(m, "embedding_source"), "lexical")
  expect_true(attr(m, "embedding_fallback"))
  expect_identical(nrow(m), 2L)
  expect_length(fix3e_requests(tr), 0L)

  expect_identical(dim(hr_embed(cl, txt, fallback = "none")), c(0L, 0L))
  expect_null(given)

  # Text without the value is embedded as before.
  ok <- hr_embed(cl, c("a chunk", "another"), fallback = "error")
  expect_identical(attr(ok, "embedding_source"), "api")
  expect_identical(given, c("a chunk", "another"))
})

test_that("the secret guard checks the HTTP embedder and a function passed as embedder", {
  withr::local_envvar(DEPLOY_TOKEN = "not-a-real-token-0123456789")
  txt <- c("a chunk", paste("token", Sys.getenv("DEPLOY_TOKEN")))
  fix3e_options(secret_guard = TRUE)
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    fix3e_response(200L, fix3e_ok_body(2L))
  }, .package = "httr")
  expect_error(hr_embed(fix3e_client(fix3e_model()), txt, cache = FALSE, embedder = "api",
                        fallback = "error"), class = "hr_secret_outbound")
  expect_identical(sent, 0L)
  called <- FALSE
  own <- function(texts, params) { called <<- TRUE; matrix(1, nrow = length(texts), ncol = 2) }
  expect_error(hr_embed(hr_mock_client(), txt, embedder = own, fallback = "error"),
               class = "hr_secret_outbound")
  expect_false(called)
})

test_that("the built-in lexical embedder is not checked, and the guard off sends as before", {
  withr::local_envvar(DEPLOY_TOKEN = "not-a-real-token-0123456789")
  txt <- c("a chunk", paste("token", Sys.getenv("DEPLOY_TOKEN")))
  fix3e_options(secret_guard = TRUE)
  expect_no_warning(m <- hr_embed(hr_mock_client(), txt, embedder = "lexical",
                                  fallback = "error"))
  expect_identical(attr(m, "embedding_source"), "lexical")
  expect_null(attr(m, "embedding_fallback"))

  hr_options(secret_guard = FALSE)
  given <- NULL
  cl <- hr_backend_client(function(messages, params) "ok",
                          embed = function(texts, params) {
                            given <<- texts
                            matrix(1, nrow = length(texts), ncol = 3)
                          })
  hr_embed(cl, txt, fallback = "error")
  expect_identical(given, txt)
})

test_that("the vectors of a client's own embed function are scaled to length 1", {
  raw <- function(texts, params) rbind(c(3, 4), c(6, 8), c(0, 0))[seq_along(texts), , drop = FALSE]
  want <- rbind(c(0.6, 0.8), c(0.6, 0.8), c(0, 0))
  for (cl in list(hr_backend_client(function(m, p) "ok", embed = raw), hr_mock_client(embed_handler = raw))) {
    for (i in 1:2) {  # the second time from the cache, where there is one
      e <- hr_embed(cl, c("a", "b", "c"), cache = TRUE, fallback = "error")
      expect_identical(attr(e, "embedding_source"), "api")
      expect_equal(unname(e), want, ignore_attr = TRUE)
    }
  }
  # Rows that have length 1 already come back bit for bit.
  unit <- matrix(rep(sqrt(1 / 3), 3), nrow = 1)
  cl <- hr_mock_client(embed_handler = function(texts, params) unit)
  expect_identical(as.vector(hr_embed(cl, "a")), as.vector(unit))
})
