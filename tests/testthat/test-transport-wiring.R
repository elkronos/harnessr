# test-transport-wiring.R: model ids as gateways spell them, the older
# Claude and GPT-5 chat families, the temperature a handler and the trace
# see, the Messages API's cache key, offline refusals, the observation cap's
# count, the window probe's print and the typed event types.

# Runs `code` with `id` taken out of the registered models (a helper file
# prices some built-in models), and puts it back after.
without_registered <- function(id, code) {
  st <- harnessr:::hr_state
  old <- st$models
  reg <- old
  reg[[id]] <- NULL
  st$models <- reg
  on.exit(st$models <- old, add = TRUE)
  force(code)
}

# Stands in for the HTTP request: `fn` is called in place of http_call().
fake_http <- function(fn, env = parent.frame()) {
  testthat::local_mocked_bindings(http_call = fn, .package = "harnessr", .env = env)
}

test_that("a gateway's prefix is removed to find a built-in model", {
  without_registered("gpt-5", {
    for (id in c("openai/gpt-5", "azure/gpt-5", "openrouter/openai/gpt-5")) {
      info <- expect_no_warning(hr_model_info(id))
      expect_identical(info$id, id, info = id)
      expect_identical(info$lookup_id, "gpt-5", info = id)
      expect_identical(info$source, "builtin", info = id)
      expect_true(info$certain, info = id)
      expect_identical(info$context_window, 400000L, info = id)
      expect_identical(harnessr:::model_family(id), "openai", info = id)
    }
  })
  for (id in c("anthropic/claude-opus-5-5", "us.anthropic.claude-opus-5-5",
               "global.anthropic.claude-opus-5-5", "anthropic.claude-opus-5-5",
               "eu.anthropic.claude-opus-5-5-v1:0", "claude-opus-5-5@20261101")) {
    info <- expect_no_warning(hr_model_info(id))
    expect_identical(info$lookup_id, "claude-opus-5-5", info = id)
    expect_identical(info$max_output, 128000L, info = id)
    expect_true(info$certain, info = id)
    expect_identical(harnessr:::model_family(id), "anthropic", info = id)
  }
  # An id with no prefix looks itself up.
  expect_identical(hr_model_info("claude-opus-5-5")$lookup_id, "claude-opus-5-5")
})

test_that("a prefixed id falls to the patterns of its bare id, and is not certain", {
  expect_warning(info <- hr_model_info("us.anthropic.claude-opus-4-1-20250805-v1:0"),
                 class = "gr_unknown_model")
  expect_false(info$certain)
  expect_identical(info$source, "pattern:^claude-opus-4-1")
  expect_identical(info$lookup_id, "claude-opus-4-1-20250805")
  expect_identical(info$max_output, 32000L)
})

test_that("a registered entry found under the bare id warns and is not certain", {
  hr_register_model("wiring-gw-model", context_window = 50000, max_output = 5000,
                    input_usd = 1, output_usd = 2)
  on.exit(without_registered("wiring-gw-model", NULL), add = TRUE)
  expect_warning(info <- hr_model_info("bedrock/wiring-gw-model"), class = "gr_unknown_model")
  expect_false(info$certain)
  expect_identical(info$input_usd, 1)
  expect_identical(info$id, "bedrock/wiring-gw-model")
  old <- hr_options(unknown_model_action = "error")
  on.exit(hr_options(old), add = TRUE)
  expect_error(hr_model_info("bedrock/wiring-gw-model"), class = "gr_unknown_model")
})

test_that("the request keeps the model id as given", {
  seen <- NULL
  cl <- hr_mock_client(function(m, p) { seen <<- p$model; "ok" })
  res <- hr_call(cl, "hi", model = "anthropic/claude-opus-5-5")
  expect_identical(seen, "anthropic/claude-opus-5-5")
  expect_identical(res$model, "anthropic/claude-opus-5-5")
})

test_that("older Claude ids take their own family's limits", {
  want <- list(
    "claude-opus-4-5-20251101"   = c(200000L, 64000L),
    "claude-sonnet-4-5-20250929" = c(200000L, 64000L),
    "claude-haiku-4-5-20251001"  = c(200000L, 64000L),
    "claude-opus-4-1-20250805"   = c(200000L, 32000L),
    "claude-opus-4-20250514"     = c(200000L, 32000L),
    "claude-sonnet-4-20250514"   = c(200000L, 64000L),
    "claude-3-7-sonnet-20250219" = c(200000L, 64000L),
    "claude-3-5-haiku-20241022"  = c(200000L, 8192L),
    "claude-3-haiku-20240307"    = c(200000L, 4096L),
    "claude-2.1"                 = c(200000L, 4096L))
  for (id in names(want)) {
    info <- suppressWarnings(hr_model_info(id))
    expect_identical(c(info$context_window, info$max_output), want[[id]], info = id)
    expect_identical(info$family, "anthropic", info = id)
  }
  opus45 <- suppressWarnings(hr_model_info("claude-opus-4-5-20251101"))
  expect_true(opus45$reasoning)
  expect_identical(opus45$effort_levels, "low|medium|high")
  expect_false(suppressWarnings(hr_model_info("claude-sonnet-4-5-20250929"))$reasoning)
  expect_false(suppressWarnings(hr_model_info("claude-haiku-4-5-20251001"))$reasoning)
})

test_that("GPT-5 chat snapshots are not reasoning models", {
  for (id in c("gpt-5-chat-latest", "gpt-5.1-chat-latest")) {
    info <- suppressWarnings(hr_model_info(id))
    expect_false(info$reasoning, info = id)
    expect_true(info$supports_temperature, info = id)
  }
  expect_true(suppressWarnings(hr_model_info("gpt-5.2"))$reasoning)
  got <- NULL
  cl <- hr_mock_client(function(m, p) { got <<- p; "ok" })
  suppressWarnings(hr_call(cl, "hi", model = "gpt-5-chat-latest", temperature = 0.3,
                           effort = "high"))
  expect_identical(got$temperature, 0.3)
  expect_null(got$effort)
})

test_that("a handler is given the temperature an HTTP request would carry", {
  got <- list()
  cl <- hr_mock_client(function(m, p) {
    got[[length(got) + 1L]] <<- p["temperature"]
    "ok"
  })
  old <- hr_options(temperature = 0.7)
  on.exit(hr_options(old), add = TRUE)
  tr <- hr_trace()
  hr_call(cl, "hi", model = "gpt-4o", trace = tr)
  hr_call(cl, "hi", model = "gpt-4o", temperature = 0.2, trace = tr)
  # The once per model record is cleared first, so the warning is raised here
  # whatever ran before.
  state <- harnessr:::hr_state
  seen <- state$temperature_dropped_warned
  state$temperature_dropped_warned <- NULL
  on.exit(state$temperature_dropped_warned <- seen, add = TRUE)
  expect_warning(hr_call(cl, "hi", model = "gpt-5", temperature = 0.2, trace = tr),
                 class = "hr_temperature_dropped")
  expect_identical(got[[1]]$temperature, 0.7)
  expect_identical(got[[2]]$temperature, 0.2)
  expect_null(got[[3]]$temperature)
  # The trace keeps what the handler was given.
  expect_identical(tr$steps[[1]]$params$temperature, 0.7)
  expect_identical(tr$steps[[1]]$params_sent$temperature, 0.7)
  expect_null(tr$steps[[3]]$params$temperature)
  expect_true(is.na(tr$steps[[3]]$params_sent$temperature))
})

test_that("a session temperature leaves the cache key as it was", {
  dir <- withr::local_tempdir()
  n <- 0L
  cl <- hr_mock_client(function(m, p) { n <<- n + 1L; "ok" })
  cl1 <- hr_cache_client(cl, hr_cache(dir))
  key_before <- harnessr:::cache_key(cl1, harnessr:::normalise_messages("hi"), "gpt-4o",
                                     hr_model_info("gpt-4o")$max_output, 0.7, NULL, "result",
                                     list())
  old <- hr_options(temperature = 0.7)
  on.exit(hr_options(old), add = TRUE)
  hr_call(cl1, "hi", model = "gpt-4o")
  expect_true(file.exists(harnessr:::cache_path(dir, key_before)))
  hr_call(cl1, "hi", model = "gpt-4o", temperature = 0.7)
  expect_identical(n, 1L)
})

test_that("the Messages API sends no temperature, keys without it and traces it unsent", {
  dir <- withr::local_tempdir()
  hr_register_model("wiring-msg-model", context_window = 100000, max_output = 1000,
                    input_usd = 1, output_usd = 2, supports_temperature = TRUE)
  on.exit(without_registered("wiring-msg-model", NULL), add = TRUE)
  cl <- hr_client(model = "wiring-msg-model", api = "messages", api_key = "test-key-not-real")
  cl <- hr_cache_client(cl, hr_cache(dir))
  bodies <- list()
  fake_http(function(client, url, body) {
    bodies[[length(bodies) + 1L]] <<- body
    harnessr:::gr_result(TRUE, text = "ok",
                        usage = harnessr:::usage_record(5L, 1L, "reported"))
  })
  tr <- hr_trace()
  hr_call(cl, "hi", temperature = 0.2, trace = tr)
  hr_call(cl, "hi", temperature = 0.9, trace = tr)
  expect_length(bodies, 1L)
  expect_null(bodies[[1]]$temperature)
  st <- tr$steps[[1]]
  expect_null(st$params$temperature)
  expect_identical(st$params$unsent_temperature, 0.2)
  expect_true(is.na(st$params_sent$temperature))
  expect_true(tr$steps[[2]]$cached)
})

test_that("other APIs keep the temperature in the cache key", {
  dir <- withr::local_tempdir()
  cl <- hr_client(model = "gpt-4o", api = "chat", api_key = "test-key-not-real")
  cl <- hr_cache_client(cl, hr_cache(dir))
  n <- 0L
  fake_http(function(client, url, body) {
    n <<- n + 1L
    harnessr:::gr_result(TRUE, text = "ok",
                        usage = harnessr:::usage_record(5L, 1L, "reported"))
  })
  hr_call(cl, "hi", temperature = 0.2)
  hr_call(cl, "hi", temperature = 0.9)
  expect_identical(n, 2L)
})

test_that("offline_only refuses before the unpriced-model warning", {
  without_registered("wiring-unpriced", NULL)
  cl <- hr_client(model = "wiring-unpriced", api = "chat", api_key = "test-key-not-real")
  sent <- 0L
  fake_http(function(client, url, body) {
    sent <<- sent + 1L
    harnessr:::gr_result(TRUE, text = "ok")
  })
  old <- hr_options(offline_only = TRUE, allow_unpriced = TRUE)
  on.exit(hr_options(old), add = TRUE)
  tr <- hr_trace(governor = hr_governor(max_cost_usd = 1, allow_unpriced = TRUE))
  warned <- character(0)
  err <- withCallingHandlers(
    tryCatch(hr_call(cl, "hi", trace = tr), hr_offline_only = function(e) e),
    warning = function(w) {
      warned <<- c(warned, class(w)[1])
      invokeRestart("muffleWarning")
    })
  expect_s3_class(err, "hr_offline_only")
  expect_false("hr_unpriced_model" %in% warned)
  expect_identical(sent, 0L)
  msg <- conditionMessage(err)
  expect_match(msg, "hr_options(offline_only = TRUE)", fixed = TRUE)
  expect_match(msg, "wiring-unpriced", fixed = TRUE)
  expect_no_match(msg, "sandbox", fixed = TRUE)
  expect_no_match(msg, "a mock or replay client)", fixed = TRUE)
})

test_that("the observation cap counts the text it cut as one text", {
  log <- paste(sprintf("test %d ... ok", 1:400), collapse = "\n")
  out <- hr_observation_cap(log, 60)
  expect_true(attr(out, "truncated"))
  lines <- strsplit(log, "\n", fixed = TRUE)[[1]]
  kept <- strsplit(out, "\n", fixed = TRUE)[[1]]
  note <- grep("cut here", kept, value = TRUE)
  n_lines <- as.integer(sub("^\\[\\.\\.\\. ([0-9]+) lines.*$", "\\1", note))
  n_tokens <- as.integer(sub("^.* about ([0-9]+) tokens.*$", "\\1", note))
  h <- which(kept == note) - 1L
  cut <- lines[seq.int(h + 1L, length.out = n_lines)]
  expect_identical(n_tokens, hr_count_tokens(paste(cut, collapse = "\n")))
  # Never more than the whole output.
  expect_lte(n_tokens, attr(out, "tokens"))
})

test_that("the window probe's print names the shortest length probed", {
  p <- structure(list(model = "m", context_window = 32000L, effective_window = NA_integer_,
                      results = data.frame(length = 8000L, depth = c(0.1, 0.5),
                                           correct = c(FALSE, TRUE), prompt_tokens = 8000L,
                                           ok = TRUE),
                      estimate_usd = 0.1, spent_usd = 0.05, stopped_at = 8000L),
                 class = "hr_window_probe")
  txt <- capture.output(print(p))
  expect_match(txt[1], "below the shortest length probed, 8,000 tokens", fixed = TRUE)
  expect_match(txt[1], "context window 32,000 tokens", fixed = TRUE)
})

test_that("hr_trace_event documents every event type it takes", {
  # Read from the roxygen source, which the help page is built from.
  path <- testthat::test_path("..", "..", "R", "core-ledger-events.R")
  skip_if_not(file.exists(path), "the package source is not here")
  src <- readLines(path)
  start <- grep("^#' @param type", src)
  text <- paste(src[start:(start + 2L)], collapse = " ")
  for (t in names(harnessr:::.hr_event_fields)) {
    expect_match(text, sprintf("\"%s\"", t), fixed = TRUE, info = t)
  }
})

test_that("offline_only refuses an embeddings request before it is sent", {
  old <- hr_options(offline_only = TRUE)
  on.exit(hr_options(old), add = TRUE)
  cl <- hr_client(model = "text-embedding-3-small", api_key = "sk-test-offline-embed",
                  base_url = "http://127.0.0.1:9")
  expect_error(hr_embed(cl, "a text", model = "text-embedding-3-small", fallback = "error",
                        cache = FALSE),
               regexp = "offline_only", class = "gr_embed_error")
  # The lexical fallback sends nothing, so it still answers.
  expect_warning(v <- hr_embed(cl, "a text", model = "text-embedding-3-small",
                               fallback = "lexical", cache = FALSE),
                 regexp = "offline_only")
  expect_identical(nrow(as.matrix(v)), 1L)
})

test_that("a test run that broke says what it printed", {
  v <- hr_tests_verdict(list(status = "error", stderr = "Error: there is no package called 'testthat'"))
  expect_identical(v$status, "error")
  expect_match(v$detail, "no package called 'testthat'", fixed = TRUE)
  expect_identical(hr_tests_verdict(list(status = "timeout"))$detail,
                   "The test run ended with status 'timeout'.")
})

test_that("a coloured testthat summary is read as a plain one", {
  coloured <- "[ FAIL 0 | WARN 0 | SKIP 0 | \033[32mPASS\033[39m 1 ]"
  counts <- harnessr:::command_testthat_counts(coloured)
  expect_identical(counts$pass, 1L)
  expect_identical(counts$fail, 0L)
  failures <- harnessr:::command_testthat_failures(paste0(
    "\033[31m── Failure ('test-a.R:2:3'): adds up ──\033[39m\nExpected 2, got 3.\n"))
  expect_identical(nrow(failures), 1L)
  expect_identical(failures$location, "test-a.R:2:3")
})

test_that("extra fields cannot change the model after pricing", {
  msgs <- list(list(role = "user", content = "q"))
  for (api in c("chat", "responses", "messages")) {
    model <- if (api == "messages") "claude-sonnet-5-5" else "gpt-4o"
    assemble <- function(defaults, fields = list()) {
      client <- hr_client(model = model, api = api, extra_body = defaults)
      harnessr:::build_request_body(client, msgs, model, 20L, NULL, NULL, "answer",
                                    hr_model_info(model), fields)
    }
    same <- list(model = model, user = "example")
    conflict <- list(model = "other-model")
    expect_identical(assemble(same)$model, model)
    expect_identical(assemble(same)$user, "example")
    expect_identical(assemble(conflict, same)$model, model)
    for (bad in list(conflict, list(model = NULL), list(model = c(model, "other-model")))) {
      expect_error(assemble(bad), class = "gr_bad_setting")
      expect_error(assemble(same, bad), class = "gr_bad_setting")
    }
  }
})

test_that("HTTP admission can read one numeric output cap from the final body", {
  msgs <- list(list(role = "user", content = "q"))
  field <- function(name, value) stats::setNames(list(value), name)
  for (api in c("chat", "responses", "messages")) {
    model <- if (api == "messages") "claude-sonnet-5-5" else "gpt-4o"
    assemble <- function(defaults = list(), fields = list()) {
      cl <- hr_client(model = model, api = api, extra_body = defaults)
      harnessr:::build_request_body(cl, msgs, model, 20L, NULL, NULL, "answer",
                                    hr_model_info(model), fields)
    }
    allowed <- switch(api, responses = "max_output_tokens", messages = "max_tokens",
                      chat = c("max_tokens", "max_completion_tokens"))
    for (name in allowed) {
      good <- field(name, 27)
      expect_identical(assemble(good)[[name]], 27)
      expect_identical(assemble(field(name, NULL), good)[[name]], 27)
      expect_equal(as.integer(assemble(field(name, jsonlite::unbox(8L)))[[name]]), 8L)
      for (value in list(NULL, 0L, -1, 1.5, NA_real_, Inf, "8", TRUE, c(1, 2),
                         list(8), matrix(8), I(8), .Machine$integer.max + 1)) {
        expect_error(assemble(field(name, value)), class = "gr_bad_setting")
        expect_error(assemble(good, field(name, value)), class = "gr_bad_setting")
      }
    }
    foreign <- if (api == "responses") "max_tokens" else "max_output_tokens"
    expect_error(assemble(field(foreign, 1L)), class = "gr_bad_setting")
    expect_error(assemble(field(allowed[1], NULL), field(foreign, 1L)), class = "gr_bad_setting")
  }
  api <- "chat"
  model <- "gpt-4o"
  expect_error(assemble(list(max_tokens = 4L), list(max_completion_tokens = 40L)),
               class = "gr_bad_setting")
  keep <- assemble(list(max_tokens = 4L), list(max_tokens = NULL, max_completion_tokens = 40L))
  expect_identical(keep$max_completion_tokens, 40L)
  expect_null(keep$max_tokens)
})

test_that("a chat gateway's final output cap reaches the governor before dispatch", {
  fake_http(function(...) stop("Unexpected HTTP dispatch."))
  cl <- hr_client(model = "gpt-4o", api = "chat", extra_body = list(max_completion_tokens = 30))
  tr <- hr_trace(governor = hr_governor(max_output_tokens = 20))
  res <- quiet(hr_call(cl, "q", max_output = 8, trace = tr))
  expect_true(res$refused)
  expect_identical(tr$stop_reason, "output")
  expect_identical(tr$calls, 0L)
})

test_that("a blank api_key given to a client is not replaced by the variable's key", {
  withr::local_envvar(OPENAI_API_KEY = "sk-variable-not-real", ANTHROPIC_API_KEY = "sk-ant-not-real")
  withr::local_options(harnessr.api_key = NULL)
  # Nothing may be sent, whatever the key resolves to.
  testthat::local_mocked_bindings(client_post = function(...) stop("a request was sent"),
                                  .package = "harnessr")
  expect_error(hr_api_key(""), class = "gr_auth_error")
  expect_identical(hr_api_key(), "sk-variable-not-real")
  headers <- harnessr:::request_headers
  for (api in c("chat", "responses", "messages")) {
    gateway <- function(...) hr_client(api = api, base_url = "https://gateway.invalid/v1", ...)
    expect_null(headers(gateway(api_key = "")), info = api)
    expect_null(headers(gateway(api_key = "  ")), info = api)
    expect_error(hr_call(gateway(api_key = ""), "q"), "empty `api_key`", class = "gr_auth_error")
    # Headers of its own: sent with those, and with no key.
    own <- headers(gateway(api_key = "", headers = c(`api-key` = "gateway-not-real")))
    expect_identical(own[["api-key"]], "gateway-not-real", info = api)
    expect_false(any(grepl("variable-not-real|ant-not-real", own)), info = api)
    # Left out, the option and then the variable still hold.
    expect_true(any(grepl("not-real", headers(gateway()))), info = api)
    withr::with_options(list(harnessr.api_key = "sk-option-not-real"), {
      expect_true(any(grepl("sk-option-not-real", headers(gateway()))), info = api)
      expect_null(headers(gateway(api_key = "")), info = api)
    })
  }
})

test_that("an extra array joins the one the request already has", {
  body <- function(api, extra_body = list(), extra = list(), system = NULL, tools = NULL) {
    msgs <- c(if (!is.null(system)) list(list(role = "system", content = system)),
              list(list(role = "user", content = "q")))
    harnessr:::build_request_body(hr_client(api = api, extra_body = extra_body), msgs, "gpt-4o",
                                  100L, NULL, NULL, "result", hr_model_info("gpt-4o"), extra,
                                  tools = tools)
  }
  tool <- list(hr_tool("t", "d"))
  web <- list(list(type = "web"))
  for (api in c("chat", "responses", "messages")) {
    b <- body(api, extra_body = list(tools = web), extra = list(tools = list(list(type = "x"))),
              tools = tool)
    expect_null(names(b$tools), info = api)
    expect_length(b$tools, 3L)
    expect_identical(b$tools[[2]], list(type = "web"), info = api)
    expect_identical(b$tools[[3]], list(type = "x"), info = api)
    # An empty array adds nothing, and NULL still removes the field.
    expect_length(body(api, extra = list(tools = list()), tools = tool)$tools, 1L)
    expect_null(body(api, extra = list(tools = NULL), tools = tool)$tools, info = api)
  }
  b <- body("messages", extra_body = list(system = list(list(type = "text", text = "EXTRA"))),
            system = "Be brief.")
  expect_identical(vapply(b$system, function(s) s$text, ""), c("Be brief.", "EXTRA"))
  # Objects are merged as before, at any depth, and a value of another kind
  # replaces the one there.
  b <- body("chat", extra_body = list(a = list(b = 1, c = list(d = 1, e = list(1)))),
            extra = list(a = list(c = list(d = 2, e = list(2)), b = NULL)))
  expect_identical(b$a, list(c = list(d = 2, e = list(1, 2))))
  expect_identical(body("chat", list(a = list(b = 1)), list(a = list(1, 2)))$a, list(1, 2))
  expect_identical(body("chat", list(a = list(b = 1)), list(a = "x"))$a, "x")
  # Both arrays are counted by the governor and are in the recorded hash.
  cl <- hr_client(api = "chat", extra_body = list(tools = web))
  req <- list(messages = list(list(role = "user", content = "q")), model = "gpt-4o",
              params = list(prompt_tokens = 1))
  tokens <- function(extra) harnessr:::governor_input_tokens(cl, c(req, list(extra = extra)))
  long <- list(tools = list(list(type = paste(rep("word", 200), collapse = " "))))
  expect_gt(tokens(long), tokens(list()) + 100)
})
