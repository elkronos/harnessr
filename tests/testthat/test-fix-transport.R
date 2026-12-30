# test-fix-transport.R: the transport layer's request and usage handling.
#
# Covers four fixes in R/core-transport-ellmer.R, R/core-transport-http.R and
# R/core-transport-models.R:
#   - ellmer_usage() counts the input tokens ellmer reports as cached;
#   - a request that may have been billed (a timeout, a 200 that cannot be
#     read) is not recorded as zero tokens;
#   - a JSON Schema's array keywords are sent as arrays whatever their length;
#   - `supports_temperature` alone decides whether a request carries one.
# and their completion in R/core-transport-call.R and
# R/core-transport-models-file.R: hr_call() charges every attempt that may
# have been billed, follows `supports_temperature` alone and warns when it
# drops a temperature the caller gave, and a models file row gets the same
# default for a reasoning model as hr_register_model() gives.
# Everything here is offline: httr::POST is replaced, no model is called.

fix_resp <- function(body, type = "application/json; charset=utf-8", status = 200L) {
  structure(list(content = charToRaw(body), status_code = status,
                 headers = structure(list(`content-type` = type),
                                     class = c("insensitive", "list")),
                 all_headers = list(), url = "mock://"), class = "response")
}

fix_client <- function(api = "chat", max_retries = 2L) {
  hr_client(api_key = "sk-not-real", model = "fix-model", api = api,
            base_url = "https://x.invalid", max_retries = max_retries,
            retry_pause_base = 0)
}

fix_model <- function(env = parent.frame()) {
  local_registries(env)
  hr_register_model("fix-model", context_window = 128000, max_output = 4096,
                    input_usd = 1, output_usd = 2)
}

# ---------------------------------------------------------------------------
# ellmer usage: cached input tokens
# ---------------------------------------------------------------------------

test_that("ellmer_usage() counts cached input tokens into the input", {
  usage <- harnessr:::ellmer_usage
  params <- list(prompt_tokens = 10000L)
  chat <- list(get_tokens = function() data.frame(input = 200, output = 50,
                                                  cached_input = 9800))
  u <- usage(chat, params, "a reply")
  expect_identical(u$input, 10000L)
  expect_identical(u$output, 50L)
  expect_identical(u$cached_input, 9800L)
  # Settled as hr_call() settles it: still the provider's figures.
  s <- harnessr:::settle_usage(u, 10000L, "a reply")
  expect_identical(s$input, 10000L)
  expect_identical(s$cached_input, 9800L)
  expect_identical(s$provenance, "reported")
})

test_that("ellmer_usage() sums cached input over the rows of a chat", {
  chat <- list(get_tokens = function() data.frame(role = c("user", "assistant"),
                                                  input = c(100, 0), output = c(0, 20),
                                                  cached_input = c(900, 0)))
  u <- harnessr:::ellmer_usage(chat, list(prompt_tokens = 1000L), "x")
  expect_identical(u$input, 1000L)
  expect_identical(u$cached_input, 900L)
})

test_that("ellmer_usage() without a usable cached column reads as it did", {
  usage <- harnessr:::ellmer_usage
  params <- list(prompt_tokens = 9L)
  plain <- usage(list(get_tokens = function() data.frame(input = 7, output = 11)), params, "x")
  expect_identical(plain$input, 7L)
  expect_identical(plain$output, 11L)
  expect_null(plain$cached_input)
  blank <- usage(list(get_tokens = function() data.frame(input = 7, output = 11,
                                                         cached_input = NA_real_)), params, "x")
  expect_identical(blank$input, 7L)
  expect_null(blank$cached_input)
  zero <- usage(list(get_tokens = function() data.frame(input = 7, output = 11,
                                                        cached_input = 0)), params, "x")
  expect_identical(zero$input, 7L)
  expect_identical(zero$cached_input, 0L)
})

test_that("ellmer_usage() keeps the cached count when the input is counted locally", {
  chat <- list(get_tokens = function() data.frame(output = 11, cached_input = 40))
  u <- harnessr:::ellmer_usage(chat, list(prompt_tokens = 100L), "x")
  # The local count is of the whole prompt, so the cached part is inside it.
  expect_identical(u$input, 100L)
  expect_identical(u$cached_input, 40L)
  expect_true(u$provenance %in% c("counted", "estimated"))
})

# ---------------------------------------------------------------------------
# requests that may have been billed
# ---------------------------------------------------------------------------

test_that("a timeout after the request was sent is charged the prompt and the output cap", {
  fix_model()
  posts <- 0L
  testthat::local_mocked_bindings(POST = function(...) {
    posts <<- posts + 1L
    stop("Timeout was reached: Operation timed out after 120001 milliseconds with 0 bytes received")
  }, .package = "httr")
  prompt <- paste(rep("alpha beta gamma delta", 200), collapse = " ")
  r <- hr_call(fix_client(), prompt, max_output = 50L)
  expect_false(r$ok)
  expect_identical(posts, 3L)
  expect_identical(r$attempts, 3L)
  expect_match(r$error, "Transport error")
  expect_gt(r$usage$input, 500L)
  expect_identical(r$usage$output, 150L)
  expect_true(r$usage$provenance %in% c("counted", "estimated"))
})

test_that("a transport error of an unknown kind is charged the prompt", {
  fix_model()
  testthat::local_mocked_bindings(POST = function(...) stop("something odd happened"),
                                  .package = "httr")
  r <- hr_call(fix_client(max_retries = 0L), "alpha beta gamma delta", max_output = 50L)
  expect_false(r$ok)
  expect_gt(r$usage$input, 0L)
})

test_that("a request that never reached the provider is still counted as zero", {
  fix_model()
  for (msg in c("Could not resolve host: x.invalid",
                "Couldn't resolve host name",
                "Failed to connect to x.invalid port 443 after 3 ms: Connection refused",
                "Timeout was reached: Connection timed out after 10001 milliseconds",
                "Timeout was reached: Resolving timed out after 10000 milliseconds")) {
    testthat::local_mocked_bindings(POST = function(...) stop(msg), .package = "httr")
    r <- hr_call(fix_client(max_retries = 0L), "alpha beta gamma delta", max_output = 50L)
    expect_false(r$ok, info = msg)
    expect_identical(r$usage$input, 0L, info = msg)
    expect_identical(r$usage$output, 0L, info = msg)
    expect_identical(r$usage$provenance, "counted", info = msg)
  }
})

test_that("one attempt that may have been billed is enough to charge the prompt", {
  fix_model()
  n <- 0L
  testthat::local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    if (n == 1L) stop("Operation timed out after 120001 milliseconds with 0 bytes received")
    stop("Could not resolve host: x.invalid")
  }, .package = "httr")
  r <- hr_call(fix_client(max_retries = 1L), "alpha beta gamma delta", max_output = 50L)
  expect_false(r$ok)
  expect_identical(r$attempts, 2L)
  expect_gt(r$usage$input, 0L)
})

test_that("a 200 whose body is not JSON is charged the prompt, not zero", {
  fix_model()
  testthat::local_mocked_bindings(
    POST = function(...) fix_resp("<html><body>Gateway page</body></html>", type = "text/html"),
    .package = "httr")
  r <- hr_call(fix_client(), "alpha beta gamma delta epsilon", max_output = 50L)
  expect_false(r$ok)
  expect_match(r$error, "Could not parse API response as JSON")
  expect_gt(r$usage$input, 0L)
  expect_true(r$usage$provenance %in% c("counted", "estimated"))
  # The parser itself says unknown, which is what hr_call() settles.
  p <- harnessr:::parse_response(fix_resp("<html></html>", type = "text/html"), "chat")
  expect_true(is.na(p$usage$input))
  expect_true(is.na(p$usage$output))
})

test_that("an HTTP error the provider answered with is still counted as zero", {
  fix_model()
  testthat::local_mocked_bindings(
    POST = function(...) fix_resp('{"error":{"message":"bad request"}}', status = 400L),
    .package = "httr")
  r <- hr_call(fix_client(), "alpha beta gamma delta", max_output = 50L)
  expect_false(r$ok)
  expect_identical(r$usage$input, 0L)
  expect_identical(r$usage$provenance, "counted")
})

# ---------------------------------------------------------------------------
# JSON Schema array keywords
# ---------------------------------------------------------------------------

fix_body_json <- function(body) {
  as.character(jsonlite::toJSON(body, auto_unbox = TRUE, digits = 22))
}

test_that("a one-name `required` and a one-value `enum` are sent as arrays", {
  fix_model()
  info <- hr_model_info("fix-model")
  schema <- list(type = "object",
                 properties = list(answer = list(type = "string", enum = "yes"),
                                   note = list(type = c("string", "null")),
                                   items = list(type = "array",
                                                items = list(type = "object",
                                                             properties = list(k = list(type = "integer")),
                                                             required = "k"))),
                 required = "answer", additionalProperties = FALSE)
  tool <- hr_tool("read", "Read a file",
                  list(type = "object", properties = list(path = list(type = "string")),
                       required = "path"))
  for (api in c("chat", "responses", "messages")) {
    body <- harnessr:::build_request_body(fix_client(api), list(list(role = "user", content = "q")),
                                          "fix-model", 100L, NULL, schema, "out", info, NULL,
                                          tools = list(tool))
    js <- if (api == "messages") as.character(harnessr:::messages_json(body)) else fix_body_json(body)
    expect_true(grepl('"required":["answer"]', js, fixed = TRUE), info = api)
    expect_true(grepl('"required":["k"]', js, fixed = TRUE), info = api)
    expect_true(grepl('"required":["path"]', js, fixed = TRUE), info = api)
    expect_true(grepl('"enum":["yes"]', js, fixed = TRUE), info = api)
    expect_true(grepl('"type":["string","null"]', js, fixed = TRUE), info = api)
    # A single type stays a string.
    expect_true(grepl('"type":"object"', js, fixed = TRUE), info = api)
    expect_false(grepl('"required":"', js, fixed = TRUE), info = api)
    expect_false(grepl('"enum":"', js, fixed = TRUE), info = api)
  }
})

test_that("schema_arrays() leaves a well-formed schema and property names alone", {
  f <- harnessr:::schema_arrays
  good <- list(type = "object",
               properties = list(a = list(type = "string", enum = list("x", "y")),
                                 b = list(type = list("integer", "null"))),
               required = list("a", "b"))
  expect_identical(f(good), good)
  expect_null(f(NULL))
  # Properties named like keywords are schemas, not keywords.
  odd <- list(type = "object",
              properties = list(required = list(type = "boolean"),
                                enum = list(type = "string", enum = c("p", "q")),
                                type = list(type = "string")),
              required = c("required", "enum"))
  out <- f(odd)
  expect_identical(out$properties$required, list(type = "boolean"))
  expect_identical(out$properties$type, list(type = "string"))
  expect_identical(out$properties$enum$enum, list("p", "q"))
  expect_identical(out$required, list("required", "enum"))
  # Values are data: an enum or default holding a list is not walked.
  data <- list(type = "object", default = list(required = "x"), const = list(enum = "y"))
  expect_identical(f(data), data)
  # Schemas inside anyOf and items are walked.
  nested <- list(anyOf = list(list(type = "object", required = "a"), list(type = "null")),
                 items = list(enum = 1L))
  expect_identical(f(nested)$anyOf[[1]]$required, list("a"))
  expect_identical(f(nested)$items$enum, list(1L))
})

test_that("an HTTP call sends a one-name `required` as an array", {
  fix_model()
  sent <- NULL
  testthat::local_mocked_bindings(POST = function(url, ..., body, encode) {
    sent <<- if (identical(encode, "json")) fix_body_json(body) else as.character(body)
    fix_resp('{"choices":[{"message":{"content":"{\\"answer\\":\\"yes\\"}"},"finish_reason":"stop"}],"usage":{"prompt_tokens":3,"completion_tokens":2}}')
  }, .package = "httr")
  r <- hr_call(fix_client(), "q", max_output = 50L,
               schema = list(type = "object", properties = list(answer = list(type = "string")),
                             required = "answer", additionalProperties = FALSE))
  expect_true(r$ok)
  expect_true(grepl('"required":["answer"]', sent, fixed = TRUE))
})

# ---------------------------------------------------------------------------
# supports_temperature decides
# ---------------------------------------------------------------------------

test_that("a request body carries a temperature when the model takes one", {
  local_registries()
  hr_register_model("fix-think", context_window = 1e6, max_output = 8000,
                    reasoning = TRUE, supports_temperature = TRUE)
  info <- hr_model_info("fix-think")
  expect_true(info$reasoning)
  expect_true(info$supports_temperature)
  msgs <- list(list(role = "user", content = "q"))
  for (api in c("chat", "responses")) {
    body <- harnessr:::build_request_body(fix_client(api), msgs, "fix-think", 4096L, 0.2,
                                          NULL, NULL, info, NULL)
    expect_identical(body$temperature, 0.2, info = api)
  }
  # Still a reasoning model in every other way.
  chat <- harnessr:::build_request_body(fix_client("chat"), msgs, "fix-think", 4096L, 0.2,
                                        NULL, NULL, info, NULL)
  expect_identical(chat$max_completion_tokens, 4096L)
  expect_null(chat$max_tokens)
})

test_that("a model that takes no temperature is sent none", {
  local_registries()
  hr_register_model("fix-plain-no", context_window = 1e5, max_output = 8000,
                    supports_temperature = FALSE)
  info <- hr_model_info("fix-plain-no")
  body <- harnessr:::build_request_body(fix_client("chat"), list(list(role = "user", content = "q")),
                                        "fix-plain-no", 100L, 0.2, NULL, NULL, info, NULL)
  expect_null(body$temperature)
  expect_false(harnessr:::model_takes_temperature(info))
  expect_false(harnessr:::model_takes_temperature(list()))
  expect_true(harnessr:::model_takes_temperature(list(reasoning = TRUE,
                                                      supports_temperature = TRUE)))
})

test_that("registering a reasoning model without the flag still sends no temperature", {
  local_registries()
  hr_register_model("fix-reason", context_window = 1e5, max_output = 8000, reasoning = TRUE)
  expect_false(hr_model_info("fix-reason")$supports_temperature)
  hr_register_model("fix-plain", context_window = 1e5, max_output = 8000)
  expect_true(hr_model_info("fix-plain")$supports_temperature)
  # The flag given beside `reasoning` is kept, either way.
  hr_register_model("fix-reason-t", context_window = 1e5, max_output = 8000, reasoning = TRUE,
                    supports_temperature = TRUE)
  expect_true(hr_model_info("fix-reason-t")$supports_temperature)
  # Changing another field of an entry leaves its flag as it was.
  hr_register_model("fix-reason-t", input_usd = 1, output_usd = 2)
  expect_true(hr_model_info("fix-reason-t")$supports_temperature)
  # So does a change that repeats `reasoning = TRUE`: the entry is already a
  # reasoning model, so the default for a new one does not apply again.
  hr_register_model("fix-reason-t", reasoning = TRUE, input_usd = 1, output_usd = 2)
  expect_true(hr_model_info("fix-reason-t")$reasoning)
  expect_true(hr_model_info("fix-reason-t")$supports_temperature)
  hr_register_model("fix-reason", reasoning = TRUE, input_usd = 1, output_usd = 2)
  expect_false(hr_model_info("fix-reason")$supports_temperature)
  # A model that was not a reasoning model and is now made one, with nothing
  # said about its temperature, takes none from then on.
  hr_register_model("fix-plain", reasoning = TRUE)
  expect_true(hr_model_info("fix-plain")$reasoning)
  expect_false(hr_model_info("fix-plain")$supports_temperature)
  # Unless the same call says it takes one.
  hr_register_model("fix-plain-2", context_window = 1e5, max_output = 8000)
  hr_register_model("fix-plain-2", reasoning = TRUE, supports_temperature = TRUE)
  expect_true(hr_model_info("fix-plain-2")$supports_temperature)
})

test_that("no built-in reasoning model is marked as taking a temperature", {
  # The rule used to be 'reasoning, or no temperature support'. With the flag
  # alone deciding, a built-in reasoning row marked TRUE would start being
  # sent a temperature its provider refuses.
  seeds <- harnessr:::.gr_seed_models()
  both <- vapply(seeds, function(m) isTRUE(m$reasoning) && isTRUE(m$supports_temperature),
                 logical(1))
  expect_identical(sum(both), 0L)
  pats <- harnessr:::.gr_seed_patterns()
  both <- vapply(pats, function(m) isTRUE(m$reasoning) && !identical(m$supports_temperature, FALSE),
                 logical(1))
  expect_identical(sum(both), 0L)
})

# ---------------------------------------------------------------------------
# second round: wordings after the request was sent, attempts counted
# ---------------------------------------------------------------------------

test_that("an error while sending or receiving is not taken for one before sending", {
  unsent <- harnessr:::transport_error_unsent
  # After the request left: the system's timeout text in the receive phase.
  for (msg in c("Recv failure: Connection timed out",
                "OpenSSL SSL_read: Connection timed out, errno 110",
                "Recv failure: Connection reset by peer",
                "Send failure: Broken pipe",
                "OpenSSL SSL_write: Connection refused, errno 111",
                "Peer certificate checked: later read failed",
                "Empty reply from server",
                "Failure when receiving data from the peer",
                "Operation timed out after 120001 milliseconds with 0 bytes received",
                "Connection refused",
                "Connection timed out",
                "something odd happened", "")) {
    expect_false(unsent(msg), info = msg)
  }
  expect_false(unsent(NULL))
  # Before it left.
  for (msg in c("Could not resolve host: x.invalid",
                "Could not resolve proxy: p.invalid",
                "Resolving timed out after 10000 milliseconds",
                "Failed to connect to x.invalid port 443 after 3 ms: Connection refused",
                "Failed to connect to x.invalid port 443: Connection timed out",
                "Timeout was reached: Connection timed out after 10001 milliseconds",
                "SSL connect error",
                "SSL certificate problem: unable to get local issuer certificate",
                "SSL: certificate verify failed",
                "Peer certificate cannot be authenticated with given CA certificates")) {
    expect_true(unsent(msg), info = msg)
  }
})

test_that("a connection dropped while waiting for the reply is charged the prompt", {
  fix_model()
  for (msg in c("Recv failure: Connection timed out",
                "OpenSSL SSL_read: Connection timed out, errno 110")) {
    testthat::local_mocked_bindings(POST = function(...) stop(msg), .package = "httr")
    r <- hr_call(fix_client(max_retries = 0L), "alpha beta gamma delta", max_output = 50L)
    expect_false(r$ok, info = msg)
    expect_gt(r$usage$input, 0L)
    expect_true(r$usage$provenance %in% c("counted", "estimated"), info = msg)
  }
})

fix_ok_body <- paste0('{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}],',
                      '"usage":{"prompt_tokens":3,"completion_tokens":2}}')
fix_timeout <- "Operation timed out after 120001 milliseconds with 0 bytes received"

# One scripted httr::POST: each element of `script` is an error message (a
# transport error) or a response.
fix_script_post <- function(script, env = parent.frame()) {
  n <- 0L
  testthat::local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    step <- script[[min(n, length(script))]]
    if (is.character(step)) stop(step)
    step
  }, .package = "httr", .env = env)
}

test_that("http_call() counts every attempt that may have been billed", {
  fix_model()
  call <- function(max_retries) {
    harnessr:::http_call(fix_client(max_retries = max_retries), "https://x.invalid/v1",
                         list(model = "fix-model"))
  }
  # Three timeouts: three possibly billed requests. The unknown usage stands
  # for one of them, two more prompts are owed.
  fix_script_post(list(fix_timeout))
  r <- call(2L)
  expect_false(r$ok)
  expect_identical(r$attempts, 3L)
  expect_identical(r$maybe_billed_attempts, 3L)
  expect_identical(r$prompts_owed, 2L)
  expect_true(is.na(r$usage$input))
  # A timeout, then a good reply: the reply's usage is its own, one is owed.
  fix_script_post(list(fix_timeout, fix_resp(fix_ok_body)))
  r <- call(2L)
  expect_true(r$ok)
  expect_identical(r$attempts, 2L)
  expect_identical(r$maybe_billed_attempts, 1L)
  expect_identical(r$prompts_owed, 1L)
  expect_identical(as.integer(r$usage$input), 3L)
  # A timeout, then a refusal the provider answered: the unknown usage
  # stands for the timeout, nothing more is owed.
  fix_script_post(list(fix_timeout, fix_resp('{"error":{"message":"bad"}}', status = 400L)))
  r <- call(2L)
  expect_false(r$ok)
  expect_identical(r$maybe_billed_attempts, 1L)
  expect_identical(r$prompts_owed, 0L)
  expect_true(is.na(r$usage$input))
  # A timeout, then a 200 that cannot be read: its own usage is unknown
  # already (one prompt), so the timeout is owed.
  fix_script_post(list(fix_timeout, fix_resp("<html></html>", type = "text/html")))
  r <- call(2L)
  expect_false(r$ok)
  expect_identical(r$maybe_billed_attempts, 1L)
  expect_identical(r$prompts_owed, 1L)
  expect_true(is.na(r$usage$input))
  # Never sent: nothing counted, nothing owed, zero as before.
  fix_script_post(list("Could not resolve host: x.invalid"))
  r <- call(2L)
  expect_identical(r$attempts, 3L)
  expect_identical(r$maybe_billed_attempts, 0L)
  expect_identical(r$prompts_owed, 0L)
  expect_identical(r$usage$input, 0L)
  expect_identical(r$usage$provenance, "counted")
  # A plain good reply owes nothing.
  fix_script_post(list(fix_resp(fix_ok_body)))
  r <- call(2L)
  expect_true(r$ok)
  expect_identical(r$maybe_billed_attempts, 0L)
  expect_identical(r$prompts_owed, 0L)
})

# client_send.gr_client() adds one prompt for each `prompts_owed`.
test_that("three timeouts are charged three prompts", {
  fix_model()
  prompt <- paste(rep("alpha beta gamma delta", 50), collapse = " ")
  fix_script_post(list(fix_timeout))
  one <- hr_call(fix_client(max_retries = 0L), prompt, max_output = 50L)
  three <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_gt(one$usage$input, 0L)
  expect_identical(three$attempts, 3L)
  expect_gte(three$usage$input, 3L * one$usage$input)
  expect_true(three$usage$provenance %in% c("counted", "estimated"))
})

test_that("a timeout and then a good reply is charged the reply and one prompt", {
  fix_model()
  prompt <- paste(rep("alpha beta gamma delta", 50), collapse = " ")
  fix_script_post(list(fix_timeout))
  one <- hr_call(fix_client(max_retries = 0L), prompt, max_output = 50L)
  fix_script_post(list(fix_timeout, fix_resp(fix_ok_body)))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_true(r$ok)
  expect_identical(r$usage$input, 3L + one$usage$input)
  expect_identical(r$usage$output, 2L + 50L)
  # Part of the figure is a local count now, and the record says so.
  expect_true(r$usage$provenance %in% c("counted", "estimated"))
})

# ---------------------------------------------------------------------------
# second round: the smaller points
# ---------------------------------------------------------------------------

test_that("ellmer_usage() does not let a negative cached count lower the input", {
  chat <- list(get_tokens = function() data.frame(input = 5, output = 3, cached_input = -2))
  u <- harnessr:::ellmer_usage(chat, list(prompt_tokens = 5L), "x")
  expect_identical(u$input, 5L)
  expect_identical(u$output, 3L)
  expect_null(u$cached_input)
  # With the input counted locally, a negative count is not recorded either.
  chat <- list(get_tokens = function() data.frame(output = 3, cached_input = -2))
  u <- harnessr:::ellmer_usage(chat, list(prompt_tokens = 5L), "x")
  expect_identical(u$input, 5L)
  expect_true(is.null(u$cached_input) || is.na(u$cached_input))
})

test_that("schema_arrays() makes each value of `dependentRequired` an array", {
  f <- harnessr:::schema_arrays
  s <- list(type = "object",
            properties = list(a = list(type = "string"), b = list(type = "string"),
                              c = list(type = "string")),
            dependentRequired = list(a = "b", c = c("a", "b")))
  out <- f(s)
  expect_identical(out$dependentRequired, list(a = list("b"), c = list("a", "b")))
  expect_true(grepl('"dependentRequired":{"a":["b"],"c":["a","b"]}', fix_body_json(out),
                    fixed = TRUE))
  # Already lists: as it was. A property with that name is a schema.
  good <- list(dependentRequired = list(a = list("b")))
  expect_identical(f(good), good)
  prop <- list(properties = list(dependentRequired = list(type = "string")))
  expect_identical(f(prop), prop)
})

test_that("hr_call() hands a reasoning model that takes a temperature its temperature", {
  local_registries()
  hr_register_model("fix-think", context_window = 1e6, max_output = 8000,
                    reasoning = TRUE, supports_temperature = TRUE)
  seen <- "unset"
  cl <- hr_mock_client(function(messages, params) {
    seen <<- params$temperature
    "ok"
  })
  r <- hr_call(cl, "hi", model = "fix-think", temperature = 0.2)
  expect_true(r$ok)
  expect_identical(seen, 0.2)
})

# ---------------------------------------------------------------------------
# third round: hr_call() itself
# ---------------------------------------------------------------------------

test_that("hr_call() charges one prompt for every attempt that may have been billed", {
  fix_model()
  prompt <- paste(rep("alpha beta gamma delta", 50), collapse = " ")
  fix_script_post(list(fix_timeout))
  one <- hr_call(fix_client(max_retries = 0L), prompt, max_output = 50L)
  p <- one$usage$input
  expect_gt(p, 100L)
  expect_identical(one$maybe_billed_attempts, 1L)
  # Three timeouts: exactly three prompts, not one.
  three <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_identical(three$usage$input, 3L * p)
  expect_identical(three$maybe_billed_attempts, 3L)
  # Two timeouts and then a good reply: the reply's 3 and two prompts.
  fix_script_post(list(fix_timeout, fix_timeout, fix_resp(fix_ok_body)))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_true(r$ok)
  expect_identical(r$usage$input, 3L + 2L * p)
  expect_identical(r$usage$output, 2L + 100L)
  expect_true(r$usage$provenance %in% c("counted", "estimated"))
  # A timeout and then a 200 that cannot be read: both may have been billed.
  fix_script_post(list(fix_timeout, fix_resp("<html></html>", type = "text/html")))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_false(r$ok)
  expect_identical(r$usage$input, 2L * p)
  # What is owed has been charged, so the result does not say it is owed.
  expect_null(r$prompts_owed)
  expect_null(three$prompts_owed)
})

test_that("hr_call() adds no prompt where none is owed", {
  fix_model()
  prompt <- paste(rep("alpha beta gamma delta", 50), collapse = " ")
  fix_script_post(list(fix_timeout))
  p <- hr_call(fix_client(max_retries = 0L), prompt, max_output = 50L)$usage$input
  # A timeout the provider then answered with a refusal: one prompt.
  fix_script_post(list(fix_timeout, fix_resp('{"error":{"message":"bad"}}', status = 400L)))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_false(r$ok)
  expect_identical(r$usage$input, p)
  # Never sent: zero, counted, as before.
  fix_script_post(list("Could not resolve host: x.invalid"))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_identical(r$usage$input, 0L)
  expect_identical(r$usage$provenance, "counted")
  expect_identical(r$maybe_billed_attempts, 0L)
  # A plain good reply keeps the provider's figures and their provenance.
  fix_script_post(list(fix_resp(fix_ok_body)))
  r <- hr_call(fix_client(max_retries = 2L), prompt, max_output = 50L)
  expect_true(r$ok)
  expect_identical(r$usage$input, 3L)
  expect_identical(r$usage$provenance, "reported")
  expect_null(r$prompts_owed)
})

# The record of which models were warned about is per session; a test starts
# from none and puts back what was there.
fix_fresh_temperature_warnings <- function(env = parent.frame()) {
  st <- harnessr:::hr_state
  old <- st$temperature_dropped_warned
  st$temperature_dropped_warned <- NULL
  withr::defer(st$temperature_dropped_warned <- old, envir = env)
}

test_that("call_temperature() follows `supports_temperature` alone", {
  f <- harnessr:::call_temperature
  expect_identical(f(0.2, list(reasoning = TRUE, supports_temperature = TRUE)), 0.2)
  expect_null(f(0.2, list(reasoning = TRUE, supports_temperature = FALSE)))
  expect_null(f(0.2, list(reasoning = FALSE, supports_temperature = FALSE)))
  expect_identical(f(0.2, list(reasoning = FALSE, supports_temperature = TRUE)), 0.2)
  # A profile with no flag takes none.
  expect_null(f(0.2, list(reasoning = FALSE)))
})

test_that("hr_call() warns once per model when it drops a temperature the caller gave", {
  local_registries()
  fix_fresh_temperature_warnings()
  hr_register_model("fix-cold", context_window = 1e5, max_output = 8000, reasoning = TRUE)
  hr_register_model("fix-cold-2", context_window = 1e5, max_output = 8000,
                    supports_temperature = FALSE)
  hr_register_model("fix-warm", context_window = 1e5, max_output = 8000, reasoning = TRUE,
                    supports_temperature = TRUE)
  seen <- "unset"
  cl <- hr_mock_client(function(messages, params) {
    seen <<- params$temperature
    "ok"
  })
  w <- expect_warning(r <- hr_call(cl, "hi", model = "fix-cold", temperature = 0),
                      class = "hr_temperature_dropped")
  expect_match(conditionMessage(w), "fix-cold", fixed = TRUE)
  expect_match(conditionMessage(w), "supports_temperature", fixed = TRUE)
  expect_true(r$ok)
  expect_null(seen)
  # Once per model: the second call is quiet, another model warns again.
  expect_no_warning(hr_call(cl, "hi", model = "fix-cold", temperature = 0.5))
  expect_warning(hr_call(cl, "hi", model = "fix-cold-2", temperature = 0.5),
                 class = "hr_temperature_dropped")
  # A model that takes one is sent it, with no warning.
  expect_no_warning(hr_call(cl, "hi", model = "fix-warm", temperature = 0.3))
  expect_identical(seen, 0.3)
})

test_that("a session temperature dropped for a model is not warned about", {
  local_registries()
  fix_fresh_temperature_warnings()
  hr_register_model("fix-cold", context_window = 1e5, max_output = 8000, reasoning = TRUE)
  hr_options(temperature = 0.4)
  seen <- "unset"
  cl <- hr_mock_client(function(messages, params) {
    seen <<- params$temperature
    "ok"
  })
  expect_no_warning(hr_call(cl, "hi", model = "fix-cold"))
  expect_null(seen)
  # No temperature at all: nothing to warn about.
  hr_options(temperature = NULL)
  expect_no_warning(hr_call(cl, "hi", model = "fix-cold"))
})

test_that("a models file row for a reasoning model takes no temperature unless it says so", {
  local_registries()
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  # No supports_temperature column at all.
  writeLines(c("id,context_window,max_output,reasoning",
               "fix-file-reason,100000,8000,TRUE",
               "fix-file-plain,100000,8000,FALSE"), f)
  hr_load_models(f)
  expect_true(hr_model_info("fix-file-reason")$reasoning)
  expect_false(hr_model_info("fix-file-reason")$supports_temperature)
  expect_true(hr_model_info("fix-file-plain")$supports_temperature)
  # So a request to it carries none.
  expect_null(harnessr:::call_temperature(0.2, hr_model_info("fix-file-reason")))
  # The column present: a blank cell is the default, TRUE is kept.
  writeLines(c("id,context_window,max_output,reasoning,supports_temperature",
               "fix-file-blank,100000,8000,TRUE,",
               "fix-file-warm,100000,8000,TRUE,TRUE"), f)
  hr_load_models(f)
  expect_false(hr_model_info("fix-file-blank")$supports_temperature)
  expect_true(hr_model_info("fix-file-warm")$supports_temperature)
  expect_identical(harnessr:::call_temperature(0.2, hr_model_info("fix-file-warm")), 0.2)
  # A later file that repeats reasoning TRUE for a price keeps the flag.
  writeLines(c("id,reasoning,input_usd,output_usd",
               "fix-file-warm,TRUE,1,2",
               "fix-file-blank,TRUE,1,2"), f)
  hr_load_models(f)
  expect_true(hr_model_info("fix-file-warm")$supports_temperature)
  expect_false(hr_model_info("fix-file-blank")$supports_temperature)
})

# ---------------------------------------------------------------------------
# third round: a reasoning model registered again in full keeps its flag
# ---------------------------------------------------------------------------

test_that("registering a reasoning model twice with its limits sends no temperature", {
  local_registries()
  for (i in 1:2) {
    hr_register_model("fix-twice", context_window = 1e5, max_output = 1000, reasoning = TRUE)
    expect_false(hr_model_info("fix-twice")$supports_temperature)
  }
  expect_null(harnessr:::call_temperature(0.2, hr_model_info("fix-twice")))
  # The flag said once is kept by a later full registration that repeats
  # `reasoning = TRUE` and says nothing about the temperature.
  hr_register_model("fix-twice-t", context_window = 1e5, max_output = 1000, reasoning = TRUE,
                    supports_temperature = TRUE)
  hr_register_model("fix-twice-t", context_window = 1e5, max_output = 1000, reasoning = TRUE)
  expect_true(hr_model_info("fix-twice-t")$supports_temperature)
  # And an explicit FALSE turns it off again.
  hr_register_model("fix-twice-t", context_window = 1e5, max_output = 1000, reasoning = TRUE,
                    supports_temperature = FALSE)
  expect_false(hr_model_info("fix-twice-t")$supports_temperature)
  # A plain model made a reasoning model in a full registration takes none.
  hr_register_model("fix-twice-p", context_window = 1e5, max_output = 1000)
  expect_true(hr_model_info("fix-twice-p")$supports_temperature)
  hr_register_model("fix-twice-p", context_window = 1e5, max_output = 1000, reasoning = TRUE)
  expect_false(hr_model_info("fix-twice-p")$supports_temperature)
})

test_that("a built-in reasoning model registered again with its limits sends no temperature", {
  local_registries()
  i <- hr_model_info("gpt-5.6-terra")
  expect_true(i$reasoning)
  expect_false(i$supports_temperature)
  hr_register_model("gpt-5.6-terra", context_window = i$context_window,
                    max_output = i$max_output, reasoning = TRUE, input_usd = 1, output_usd = 2)
  info <- hr_model_info("gpt-5.6-terra")
  expect_false(info$supports_temperature)
  for (api in c("chat", "responses")) {
    body <- harnessr:::build_request_body(fix_client(api),
                                          list(list(role = "user", content = "q")),
                                          "gpt-5.6-terra", 100L, 0.2, NULL, NULL, info, NULL)
    expect_null(body$temperature)
  }
})

test_that("every built-in reasoning model keeps taking no temperature however it is registered again", {
  seeds <- harnessr:::.gr_seed_models()
  ids <- names(seeds)[vapply(seeds, function(m) isTRUE(m$reasoning), logical(1))]
  expect_gt(length(ids), 0L)
  flag <- function(id) hr_model_info(id)$supports_temperature
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  for (id in ids) {
    local({
      local_registries()
      i <- hr_model_info(id)
      # With its limits, twice.
      for (k in 1:2) {
        hr_register_model(id, context_window = i$context_window, max_output = i$max_output,
                          reasoning = TRUE, input_usd = 1, output_usd = 2)
        expect_false(flag(id), info = id)
      }
      # Without its limits.
      hr_register_model(id, reasoning = TRUE, input_usd = 3, output_usd = 4)
      expect_false(flag(id), info = id)
    })
    local({
      local_registries()
      i <- hr_model_info(id)
      # From a models file, a full row with a blank flag, loaded twice.
      writeLines(c("id,context_window,max_output,reasoning,supports_temperature",
                   sprintf("%s,%d,%d,TRUE,", id, i$context_window, i$max_output)), f)
      for (k in 1:2) {
        hr_load_models(f)
        expect_false(flag(id), info = id)
      }
      # And a row without limits.
      writeLines(c("id,reasoning,input_usd,output_usd", sprintf("%s,TRUE,1,2", id)), f)
      hr_load_models(f)
      expect_false(flag(id), info = id)
    })
  }
})

test_that("a full models file row for a reasoning model loaded twice takes no temperature", {
  local_registries()
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  writeLines(c("id,context_window,max_output,reasoning,supports_temperature",
               "fix-file-twice,100000,1000,TRUE,",
               "fix-file-twice-t,100000,1000,TRUE,TRUE"), f)
  for (i in 1:2) {
    hr_load_models(f)
    expect_false(hr_model_info("fix-file-twice")$supports_temperature)
    expect_true(hr_model_info("fix-file-twice-t")$supports_temperature)
  }
  # The same rows with the flag left blank: each entry keeps what it has.
  writeLines(c("id,context_window,max_output,reasoning,supports_temperature",
               "fix-file-twice,100000,1000,TRUE,",
               "fix-file-twice-t,100000,1000,TRUE,"), f)
  hr_load_models(f)
  expect_false(hr_model_info("fix-file-twice")$supports_temperature)
  expect_true(hr_model_info("fix-file-twice-t")$supports_temperature)
})

test_that("reasoning given as something other than TRUE takes no temperature away", {
  local_registries()
  # The entry stores `reasoning = isTRUE(...)`, so 1 and "TRUE" make no
  # reasoning model; the guard reads the value the same way.
  hr_register_model("fix-loose-num", 100000, 1000, reasoning = 1)
  hr_register_model("fix-loose-chr", 100000, 1000, reasoning = "TRUE")
  for (id in c("fix-loose-num", "fix-loose-chr")) {
    info <- hr_model_info(id)
    expect_false(info$reasoning, info = id)
    expect_true(info$supports_temperature, info = id)
    expect_identical(harnessr:::call_temperature(0.2, info), 0.2, info = id)
  }
  hr_register_model("fix-loose-true", 100000, 1000, reasoning = TRUE)
  expect_true(hr_model_info("fix-loose-true")$reasoning)
  expect_false(hr_model_info("fix-loose-true")$supports_temperature)
})

test_that("the package's own temperature 0 raises no warning; the caller's own still does, once", {
  local_registries()
  state <- harnessr:::hr_state
  seen <- state$temperature_dropped_warned
  on.exit(state$temperature_dropped_warned <- seen, add = TRUE)
  state$temperature_dropped_warned <- NULL
  hr_register_model("fix-quiet", 100000, 1000, reasoning = TRUE)
  cl <- hr_mock_client(function(m, p) {
    '{"verdict":"entailed","quote":"net income rose by 4%"}'
  })
  # An internal step that fixes temperature = 0: the entailment check.
  candidate <- list(claim = "Net income rose.", source = "In 2024 net income rose by 4%.")
  expect_no_warning(
    v <- harnessr:::verifier_entailment(candidate, list(client = cl, model = "fix-quiet")))
  expect_s3_class(v, "hr_verdict")
  # The once per model record is not used up by it.
  expect_false("fix-quiet" %in% state$temperature_dropped_warned)
  # A temperature the caller gives is warned about, once.
  expect_warning(hr_call(cl, "hi", model = "fix-quiet", temperature = 0.2),
                 class = "hr_temperature_dropped")
  expect_no_warning(hr_call(cl, "hi", model = "fix-quiet", temperature = 0.2))
  # After that warning an internal call leaves the record as it is.
  expect_no_warning(
    harnessr:::verifier_entailment(candidate, list(client = cl, model = "fix-quiet")))
  expect_true("fix-quiet" %in% state$temperature_dropped_warned)
})

test_that("quiet_temperature_drop() muffles that class alone and returns the value", {
  quiet <- harnessr:::quiet_temperature_drop
  expect_identical(quiet(1 + 1), 2)
  expect_warning(quiet(warning("another warning")), "another warning")
  expect_warning(quiet(harnessr:::gr_warn("kept", class = "gr_other")), class = "gr_other")
  expect_no_warning(quiet(harnessr:::gr_warn("gone", class = "hr_temperature_dropped")))
})

test_that("an empty list where a schema wants an object is sent as an object", {
  wire <- function(...) {
    tool <- hr_tool("n", "No arguments.", list(type = "object", ...))
    as.character(harnessr:::wire_json(harnessr:::schema_arrays(tool$parameters)))
  }
  expect_identical(wire(properties = list()), '{"type":"object","properties":{}}')
  expect_identical(wire(properties = structure(list(), names = character(0))),
                   '{"type":"object","properties":{}}')
  # At any depth, and for a schema that allows anything.
  expect_identical(wire(properties = list(a = list(type = "object", properties = list()), b = list())),
                   '{"type":"object","properties":{"a":{"type":"object","properties":{}},"b":{}}}')
  expect_identical(wire(items = list(), anyOf = list(list())), '{"type":"object","items":{},"anyOf":[{}]}')
  # What is an array stays one, and so does data.
  expect_identical(wire(required = list(), default = list()), '{"type":"object","required":[],"default":[]}')
})

test_that("an empty output_text does not hide the text of the output", {
  body <- function(ot) sprintf(paste0(
    '{"output_text":%s,"output":[{"type":"message","content":[{"type":"output_text","text":"hey"}]}]}'), ot)
  for (ot in c('""', '" "', "[]", '[""]', "null")) {
    r <- harnessr:::parse_response(fix_resp(body(ot)), "responses")
    expect_true(r$ok, info = ot)
    expect_identical(r$text, "hey", info = ot)
  }
  expect_identical(harnessr:::parse_response(fix_resp(body('"first"')), "responses")$text, "first")
})

test_that("an empty refusal field is not a refusal", {
  body <- function(ref) sprintf(
    '{"choices":[{"message":{"content":"hello","refusal":%s},"finish_reason":"stop"}]}', ref)
  for (ref in c('""', '"  "', "null")) {
    r <- harnessr:::parse_response(fix_resp(body(ref)), "chat")
    expect_true(r$ok, info = ref)
    expect_identical(r$text, "hello", info = ref)
  }
  r <- harnessr:::parse_response(fix_resp(body('"I cannot."')), "chat")
  expect_false(r$ok)
  expect_identical(r$finish_reason, "refusal")
  expect_match(r$error, "I cannot.", fixed = TRUE)
})
