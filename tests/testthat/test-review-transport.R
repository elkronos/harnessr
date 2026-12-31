# Charges, records and messages of the transport and the ledger.
# Nothing here reaches the network: httr::POST is replaced where a client
# would send.

review_timeout <- paste0("Timeout was reached: Operation timed out after 5000 ",
                         "milliseconds with 0 bytes received")

review_response <- function(body, status = 200L) {
  structure(list(url = "https://x.invalid", status_code = status,
                 headers = structure(list(`content-type` = "application/json"),
                                     class = c("insensitive", "list")),
                 content = charToRaw(body)), class = "response")
}

review_reply <- function(text = "Seven.", input = 11L, output = 2L, error = "null") {
  sprintf(paste0('{"id":"x","model":"review-m","choices":[{"index":0,"message":{"role":',
                 '"assistant","content":"%s"},"finish_reason":"stop"}],"error":%s,',
                 '"usage":{"prompt_tokens":%d,"completion_tokens":%d}}'),
          text, error, input, output)
}

review_client <- function(retries = 0L, ..., env = parent.frame()) {
  local_registries(env)
  hr_register_model("review-m", context_window = 100000, max_output = 20000, input_usd = 1,
                    output_usd = 20)
  hr_register_model("review-embed", context_window = 8000, max_output = 1, input_usd = 10,
                    kind = "embedding")
  hr_client(api_key = "sk-local-test-not-a-key", api = "chat", base_url = "https://x.invalid",
            model = "review-m", embedding_model = "review-embed", max_retries = retries,
            retry_pause_base = 0, ...)
}

review_interrupt <- function() {
  signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  stop("the interrupt was not caught")
}

test_that("a lost reply is charged at the output limit that was sent", {
  cl <- review_client(extra_body = list(max_completion_tokens = 4000))
  local_mocked_bindings(POST = function(...) simpleError(review_timeout), .package = "httr")
  tr <- hr_trace()
  hr_call(cl, "Hi.", max_output = 60, trace = tr)
  expect_identical(tr$steps[[1]]$params_sent$max_output, 4000L)
  expect_identical(tr$steps[[1]]$tokens$output, 4000L)
  # The other way round too: a lower limit in the extra fields.
  tr <- hr_trace()
  hr_call(review_client(), "Hi.", max_output = 4000, trace = tr, max_tokens = 60)
  expect_identical(tr$steps[[1]]$tokens$output, 60L)
  # And a request with no limit field of its own is charged as before.
  tr <- hr_trace()
  hr_call(review_client(), "Hi.", max_output = 70, trace = tr)
  expect_identical(tr$steps[[1]]$tokens$output, 70L)
})

test_that("an interrupted request is charged at the output limit that was sent", {
  cl <- review_client(extra_body = list(max_completion_tokens = 4000))
  local_mocked_bindings(POST = function(...) review_interrupt(), .package = "httr")
  tr <- hr_trace()
  tryCatch(hr_call(cl, "Hi.", max_output = 60, trace = tr), interrupt = function(e) NULL)
  expect_length(tr$steps, 1L)
  expect_identical(tr$steps[[1]]$tokens$output, 4000L)
})

test_that("a 200 reply that carries an error keeps the tokens it reports", {
  cl <- review_client()
  ask <- function(body) {
    local_mocked_bindings(POST = function(...) review_response(body), .package = "httr")
    tr <- hr_trace()
    res <- hr_call(cl, "Hi.", max_output = 5000, trace = tr)
    expect_false(res$ok)
    expect_identical(res$error, "it broke")
    tr$steps[[1]]$tokens
  }
  err <- '{"message":"it broke"}'
  tok <- ask(review_reply(input = 2000L, output = 900L, error = err))
  expect_identical(c(tok$input, tok$output), c(2000L, 900L))
  expect_identical(tok$provenance, "reported")
  # With no figures it stays at nothing, not at a full reply.
  for (usage in c("", ',"usage":null', ',"usage":{}')) {
    tok <- ask(sprintf('{"error":%s%s}', err, usage))
    expect_identical(c(tok$input, tok$output), c(0L, 0L))
  }
})

test_that("a cached reply keeps its own size after an attempt was lost", {
  cl <- hr_cache_client(review_client(1L), hr_cache(withr::local_tempdir()))
  n <- 0L
  local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    if (n == 1L) simpleError(review_timeout) else review_response(review_reply())
  }, .package = "httr")
  tr <- hr_trace()
  hr_call(cl, "Hi.", max_output = 700, trace = tr)
  hr_call(cl, "Hi.", max_output = 700, trace = tr)
  expect_identical(n, 2L)
  expect_identical(tr$steps[[1]]$tokens$output, 702L)
  expect_true(tr$steps[[2]]$cached)
  expect_identical(c(tr$steps[[2]]$tokens$input, tr$steps[[2]]$tokens$output), c(11L, 2L))
  # Nothing of the bookkeeping is left on a result.
  expect_null(hr_call(cl, "Hi.", max_output = 700)[["reply_usage"]])
})

test_that("an interrupted embeddings request is recorded with its spend", {
  cl <- review_client(1L)
  texts <- c("some words to embed", "some other words")
  local <- sum(hr_count_tokens(texts))
  n <- 0L
  local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    if (n == 1L) simpleError(review_timeout) else review_interrupt()
  }, .package = "httr")
  tr <- hr_trace()
  tryCatch(hr_embed(cl, texts, trace = tr, cache = FALSE), interrupt = function(e) NULL)
  expect_identical(n, 2L)
  expect_length(tr$steps, 1L)
  # The attempt that timed out and the one that was interrupted.
  expect_identical(tr$steps[[1]]$tokens$input, as.integer(2 * local))
  expect_gt(tr$spent_usd, 0)
  # A client's own embed function is handed the texts before the interrupt.
  own <- hr_backend_client(function(m, p) "x", embed = function(t, p) review_interrupt(),
                           model = "review-m", embedding_model = "review-embed")
  tr <- hr_trace()
  tryCatch(hr_embed(own, texts, trace = tr, cache = FALSE), interrupt = function(e) NULL)
  expect_identical(vapply(tr$steps, function(s) s$tokens$input, 1L), as.integer(local))
})

test_that("hr_embed() repairs text that is not valid UTF-8, as hr_call() does", {
  cl <- review_client()
  sent <- NULL
  local_mocked_bindings(POST = function(url, ..., body = NULL, encode = NULL) {
    sent <<- body$input
    review_response('{"data":[{"index":0,"embedding":[1,2]},{"index":1,"embedding":[1,3]}]}')
  }, .package = "httr")
  quiet(hr_embed(cl, c("na\xefve", "plain \u00e9"), cache = FALSE))
  expect_identical(lapply(sent, charToRaw), lapply(list("na\u00efve", "plain \u00e9"), charToRaw))
})

test_that("a cache folder whose name is a pattern clears only itself", {
  top <- withr::local_tempdir()
  handler <- hr_mock_client("ok")
  one <- hr_cache(file.path(top, "batch[2]"))
  two <- hr_cache(file.path(top, "batch2"))
  for (ch in list(one, two)) hr_call(hr_cache_client(handler, ch), "Hi.")
  expect_identical(hr_cache_clear(one), 1L)
  expect_identical(hr_cache_stats(one)$entries, 0L)
  expect_identical(hr_cache_stats(two)$entries, 1L)
})

test_that("a models file with a byte order mark loads in any locale", {
  local_registries()
  f <- withr::local_tempfile(fileext = ".csv")
  csv <- 'id,context_window,max_output,input_usd,output_usd\nbom-m,1000,100,1,2\n'
  quoted <- sub("id", '"id"', csv, fixed = TRUE)
  for (text in c(csv, quoted)) for (loc in c(Sys.getlocale("LC_CTYPE"), "C")) {
    writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(text)), f)
    withr::with_locale(c(LC_CTYPE = loc), expect_no_error(quiet(hr_load_models(f))))
    expect_identical(hr_model_info("bom-m")$context_window, 1000L)
  }
})

test_that("a replay miss caused by the tools says so", {
  local_registries()
  tool <- function(name, description = "d") hr_tool(name, description)
  tr <- hr_trace()
  ask <- function(client, tools = NULL, max_output = 250, trace = NULL) {
    msg <- list(list(role = "user", content = "Hi."))
    tryCatch(harnessr:::model_call(client, harnessr:::normalise_messages(msg), model = "mock-model",
                                   max_output = max_output, trace = trace, tools = tools),
             gr_replay_miss = conditionMessage)
  }
  ask(hr_mock_client("ok"), list(tool("look")), trace = tr)
  replay <- function(...) ask(hr_replay_client(tr), ...)
  expect_true(replay(list(tool("look")))$ok)
  other <- replay(list(tool("find")))
  expect_match(other, "They differ in the tools offered.", fixed = TRUE)
  expect_match(other, "'look'", fixed = TRUE)
  expect_match(replay(), "They differ in the tools offered.", fixed = TRUE)
  expect_match(replay(list(tool("look", "another"))),
               "differ in the descriptions or parameters of the tools offered.", fixed = TRUE)
  expect_match(replay(list(tool("look")), max_output = 90),
               "They differ in the output cap asked for.", fixed = TRUE)
  # Recorded with none, asked with some.
  bare <- hr_trace()
  ask(hr_mock_client("ok"), trace = bare)
  expect_match(ask(hr_replay_client(bare), list(tool("look"))),
               "They differ in the tools offered.", fixed = TRUE)
  expect_match(ask(hr_replay_client(bare), max_output = 90),
               "output cap or JSON schema.", fixed = TRUE)
})

test_that("a long string does not stop numbers being written in short form", {
  x <- list(text = paste0("a \"quoted\" 0.10000000000000001 ", strrep("x", 6e6)),
            q = 0.1 + 0.2, p = 0.1)
  expect_no_warning(json <- as.character(as_json(x)))
  expect_match(substr(json, nchar(json) - 20L, nchar(json)), "0.1}|0.1\n}", perl = TRUE)
  expect_identical(jsonlite::fromJSON(json)$text, x$text)
})

test_that("the simulated prompt cache leaves out a refused request", {
  local_registries()
  cl <- hr_mock_client(function(m, p) {
    if (grepl("bad", m[[2]]$content)) {
      gr_result(FALSE, error = "HTTP 400", usage = list(input = 0L, output = 0L,
                                                        provenance = "counted"))
    } else "ok"
  })
  sys <- list(role = "system", content = strrep("You fix bugs. ", 600))
  ask <- function(text, trace) hr_call(cl, list(sys, list(role = "user", content = text)),
                                       trace = trace)
  prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3, cache_write_usd = 3.75)
  both <- hr_trace(); ask("bad", both); ask("good", both)
  alone <- hr_trace(); ask("good", alone)
  req <- hr_trace_requests(both)
  expect_identical(req$ok, c(FALSE, TRUE))
  expect_identical(req$cached, c(FALSE, FALSE))
  sim <- hr_cache_sim(req, prices)
  want <- hr_cache_sim(hr_trace_requests(alone), prices)
  expect_identical(sim$step, 2L)
  expect_identical(attr(sim, "summary")$total_usd, attr(want, "summary")$total_usd)
  expect_identical(sim$hit_tokens, 0)
  expect_identical(hr_cache_sim_check(both, prices)$step, 2L)
  # A request a cache or a replay answered is simulated, and marked.
  again <- hr_trace()
  hr_call(hr_replay_client(alone), list(sys, list(role = "user", content = "good")),
          trace = again)
  req <- hr_trace_requests(again)
  expect_true(req$cached)
  expect_identical(nrow(hr_cache_sim(req, prices)), 1L)
})

test_that("a limit that did not hold as set is in the decision log", {
  tr <- hr_trace()
  for (v in c("not enforced", "raised", "loosened", "off")) {
    hr_trace_event(tr, "cap", limit = "budget.max_usd", value = v, actor = "user",
                   reason = paste("because", v))
  }
  hr_trace_event(tr, "cap", limit = "steps", value = 12L)
  d <- hr_decisions(tr)
  expect_identical(d$choice, c("not enforced", "raised", "loosened", "off"))
  expect_identical(d$config_key, rep("budget.max_usd", 4L))
  expect_identical(d$reason[3], "because loosened")
  note <- hr_trace_events(tr)$note
  expect_identical(note, c("budget.max_usd not enforced", "budget.max_usd raised",
                           "budget.max_usd loosened", "budget.max_usd off",
                           "steps reached at 12"))
})

test_that("nothing is run again once an item of a batch has failed", {
  gov <- hr_governor(max_calls = 10)
  refused <- hr_trace(governor = gov)
  refused$refusals <- list(list(limit = "tokens", message = "share"))
  item <- function(trace, error = NULL) list(value = NULL, error = error, trace = trace,
                                             pid = Sys.getpid())
  ran <- integer(0)
  rerun <- function(i) { ran <<- c(ran, i); "again" }
  collect <- function(out) harnessr:::batch_collect(out, hr_trace(governor = gov), NULL, rerun)
  expect_error(collect(list(item(refused), item(hr_trace(), simpleError("item 2 broke")))),
               "item 2 broke")
  expect_identical(ran, integer(0))
  expect_identical(collect(list(item(refused), item(hr_trace())))[[1]], "again")
  expect_identical(ran, 1L)
})

# An ellmer chat stands in for one, as in test-cache-round1.R; its turns are
# ellmer's own objects.
review_chat <- function(seen, fail = FALSE) {
  make <- function(turns = list()) {
    self <- new.env(parent = emptyenv())
    self$turns <- turns
    self$chat <- function(user, echo = "none") {
      seen$user <- user
      seen$turns <- self$turns
      if (fail) stop("HTTP 500")
      self$turns <- c(self$turns, list(ellmer::UserTurn(list(ellmer::ContentText(user))),
                                       ellmer::AssistantTurn(list(ellmer::ContentText("Blue.")))))
      "Blue."
    }
    self$chat_structured <- function(user, type = NULL, echo = "none") list()
    self$clone <- function(deep = FALSE) make(self$turns)
    self$set_turns <- function(value) self$turns <- value
    self$get_turns <- function() self$turns
    self$last_turn <- function() if (length(self$turns)) self$turns[[length(self$turns)]]
    self$set_system_prompt <- function(value) seen$system <- value
    self$get_model <- function() "review-m"
    self
  }
  make()
}

test_that("a conversation through ellmer keeps who said what", {
  skip_if_not_installed("ellmer", "0.4.0")
  local_registries()
  hr_register_model("review-m", context_window = 100000, max_output = 20000)
  seen <- new.env()
  cl <- quiet(hr_ellmer_client(review_chat(seen)))
  msg <- function(...) {
    x <- c(...)
    lapply(seq_along(x), function(i) list(role = names(x)[i], content = x[[i]]))
  }
  res <- quiet(hr_call(cl, msg(system = "Be brief.", user = "Pick a colour.", user = "Any.",
                               assistant = "Red.", user = "A different one?")))
  expect_identical(res$text, "Blue.")
  expect_identical(seen$user, "A different one?")
  expect_identical(seen$system, "Be brief.")
  expect_length(seen$turns, 2L)
  expect_true(inherits(seen$turns[[1]], "ellmer::UserTurn"))
  expect_true(inherits(seen$turns[[2]], "ellmer::AssistantTurn"))
  expect_identical(vapply(seen$turns, function(t) t@contents[[1]]@text, ""),
                   c("Pick a colour.\n\nAny.", "Red."))
  # The next call starts clean, and one without a reply in it goes as before.
  quiet(hr_call(cl, msg(user = "A", user = "B")))
  expect_identical(seen$user, "A\n\nB")
  expect_length(seen$turns, 0L)
  # Nothing left to ask: one user message, and a warning.
  expect_warning(hr_call(cl, msg(user = "A", assistant = "B"), max_output = 50),
                 class = "gr_ellmer_roles")
  expect_identical(seen$user, "A\n\nB")
})

test_that("a request ellmer could not make is not read as an earlier reply", {
  skip_if_not_installed("ellmer", "0.4.0")
  local_registries()
  cl <- quiet(hr_ellmer_client(review_chat(new.env(), fail = TRUE)))
  msgs <- list(list(role = "user", content = "A"), list(role = "assistant", content = "B"),
               list(role = "user", content = "C"))
  tr <- hr_trace()
  res <- quiet(hr_call(cl, msgs, trace = tr))
  expect_false(res$ok)
  expect_match(res$error, "HTTP 500", fixed = TRUE)
  # Charged its prompt, as a request that raised always was.
  expect_identical(tr$steps[[1]]$tokens$input, tr$steps[[1]]$params$prompt_tokens)
})

test_that("the tokens of a reply are read when the history opens with the assistant", {
  skip_if_not_installed("ellmer", "0.4.0")
  skip_if_not_installed("httr2")
  local_registries()
  # ellmer's own chat, with the request answered here.
  chat <- quiet(ellmer::chat_openai_compatible("http://localhost:1/v1", model = "review-m",
                                               credentials = function() "k", echo = "none"))
  cl <- quiet(hr_ellmer_client(chat))
  httr2::local_mocked_responses(function(req) httr2::response_json(body = list(
    id = "c", model = "review-m",
    choices = list(list(index = 0, finish_reason = "stop",
                        message = list(role = "assistant", content = "Blue."))),
    usage = list(prompt_tokens = 900, completion_tokens = 30, total_tokens = 930))))
  msgs <- list(list(role = "assistant", content = "Hello."), list(role = "user", content = "A"),
               list(role = "assistant", content = "B"), list(role = "user", content = "C"))
  res <- quiet(hr_call(cl, msgs, max_output = 50))
  expect_identical(res$text, "Blue.")
  expect_identical(c(res$usage$input, res$usage$output), c(900L, 30L))
  expect_identical(res$usage$provenance, "reported")
})

# ---------------------------------------------------------------------------
# An escaped NUL in a reply
# ---------------------------------------------------------------------------

test_that("an escaped NUL in a provider's reply does not cut the text short", {
  whole <- "Dose 12\ufffd.5 mg. No benefit."
  bodies <- list(
    chat = paste0('{"choices":[{"finish_reason":"stop","message":{"content":',
                  '"Dose 12\\u0000.5 mg. No benefit."}}]}'),
    responses = paste0('{"status":"completed","output":[{"type":"message","content":[{"type":',
                       '"output_text","text":"Dose 12\\u0000.5 mg. No benefit."}]}]}'),
    messages = paste0('{"content":[{"type":"text","text":"Dose 12\\u0000.5 mg. No benefit."}],',
                      '"stop_reason":"end_turn"}'))
  for (api in names(bodies)) {
    r <- harnessr:::parse_response(review_response(bodies[[api]]), api)
    expect_true(r$ok, info = api)
    expect_identical(r$text, whole, info = api)
  }
})

test_that("only a real NUL escape is replaced, and several in a row all are", {
  f <- harnessr:::json_nul_marked
  read <- function(txt) jsonlite::parse_json(f(txt))$a
  expect_identical(read('{"a":"12\\u000065"}'), "12\ufffd65")
  expect_identical(read('{"a":"x\\u0000\\u0000\u00e9"}'), "x\ufffd\ufffd\u00e9")
  # An escaped backslash before it: the text spells the escape out.
  expect_identical(read('{"a":"12\\\\u0000.5"}'), "12\\u0000.5")
  expect_identical(read('{"a":"12\\\\\\u0000.5"}'), "12\\\ufffd.5")
  expect_identical(f(c("plain", NA)), c("plain", NA))
})

test_that("a value cut at an escaped NUL is not verified", {
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("Participants were aged 12-65 years.", f)
  cl <- hr_mock_client(function(m, p) paste0(
    '{"decision":"include","reason":"Not \\u0000 eligible","criterion":"A trial",',
    '"quote":"aged 12\\u000065 years"}'))
  s <- suppressWarnings(gr_screen(f, question = "Q?", include = "A trial", client = cl))
  expect_identical(s$table$quote, "aged 12\ufffd65 years")
  expect_false(isTRUE(s$table$verified))
  expect_identical(s$table$reason, "Not \ufffd eligible")
  cl <- hr_mock_client(function(m, p) paste0(
    '{"age":"12\\u000065","age__quote":"Participants were aged 12\\u000065 years."}'))
  x <- suppressWarnings(gr_extract(f, gr_fields(age = gr_field("Age", type = "string")),
                                   client = cl, recipe = "fast", require_quote = TRUE))
  expect_false(x$table$age %in% "12")
})

test_that("tool arguments and an agent's JSON replies keep what follows an escaped NUL", {
  calls <- harnessr:::tool_call_records(list(list(id = "a", name = "f",
                                                  arguments = '{"path":"x\\u0000y"}')))
  expect_identical(jsonlite::parse_json(calls[[1]]$arguments)$path, "x\ufffdy")
  expect_identical(harnessr:::ag_parse_reply('{"reason":"no\\u0000t"}')$reason, "no\ufffdt")
  expect_null(harnessr:::ag_parse_reply(NULL))
  expect_null(harnessr:::ag_parse_reply("not json"))
})

test_that("cache counts beside prompt_tokens are part of it, and beside input_tokens are not", {
  use <- function(json) harnessr:::usage_from_reply(jsonlite::parse_json(json))
  u <- use(paste0('{"prompt_tokens":1000,"completion_tokens":10,"prompt_tokens_details":',
                  '{"cached_tokens":900},"cache_read_input_tokens":900,',
                  '"cache_creation_input_tokens":0}'))
  expect_identical(u[c("input", "cached_input", "cache_write")],
                   list(input = 1000L, cached_input = 900L, cache_write = 0L))
  u <- use('{"prompt_tokens":1000,"completion_tokens":10,"cache_creation_input_tokens":900}')
  expect_identical(u[c("input", "cache_write")], list(input = 1000L, cache_write = 900L))
  # Both names for the input: the total, once.
  u <- use(paste0('{"input_tokens":100,"prompt_tokens":1000,"output_tokens":1,',
                  '"cache_read_input_tokens":900}'))
  expect_identical(u$input, 1000L)
  # The Messages API's own shape, and a total its parts do not fit in.
  u <- use('{"input_tokens":100,"output_tokens":10,"cache_read_input_tokens":900}')
  expect_identical(u[c("input", "cached_input", "convention")],
                   list(input = 1000L, cached_input = 900L, convention = "cache_apart"))
  u <- use('{"prompt_tokens":100,"completion_tokens":10,"cache_read_input_tokens":900}')
  expect_identical(u$input, 1000L)
})

# ---------------------------------------------------------------------------
# Redirects
# ---------------------------------------------------------------------------

test_that("a redirect that would take the key to another host is not followed", {
  cl <- review_client(headers = c("api-key" = "SENTINEL"))
  sent <- character(0)
  follows <- list()
  answer <- function(status, to) function(url, ..., body) {
    sent <<- c(sent, url)
    follows <<- c(follows, list(list(...)))
    if (length(sent) > 1L) return(review_response(review_reply()))
    r <- review_response("{}", status)
    r$url <- url
    r$headers$location <- to
    r
  }
  for (status in c(301L, 302L, 307L, 308L)) {
    for (to in c("https://evil.invalid/steal?key=SECRETQ", "//evil.invalid/x",
                 "https://x.invalid:8443/chat", "https://x.invalid.evil.invalid/",
                 "https://u:SECRETQ@x.invalid/", "http://x.invalid/chat")) {
      sent <- character(0)
      local_mocked_bindings(POST = answer(status, to), .package = "httr")
      r <- hr_call(cl, "Hi.")
      expect_length(sent, 1L)
      expect_false(r$ok)
      expect_match(r$error, sprintf("^HTTP %d: the server redirects the request to ", status))
      expect_no_match(r$error, "SECRETQ|SENTINEL")
      expect_identical(r$usage$output, 0L)
    }
  }
  # libcurl is told to follow none itself, which is where the key left.
  opts <- unlist(lapply(follows, function(a) {
    vapply(a, function(x) is.list(x) && isTRUE(x$options$followlocation == 0L), logical(1))
  }))
  expect_identical(sum(opts), length(follows))

  sent <- character(0)
  local_mocked_bindings(POST = answer(307L, "https://evil.invalid/steal"), .package = "httr")
  expect_error(hr_embed(cl, "a text", embedder = "api", fallback = "error", cache = FALSE),
               "redirects the request to https://evil.invalid/steal")
  expect_length(sent, 1L)
})

test_that("a 307 on the same server is followed with the request", {
  cl <- review_client(headers = c("api-key" = "SENTINEL"))
  bodies <- list()
  for (to in c("https://x.invalid/v2/chat", "/v2/chat", "https://X.invalid:443/v2/chat")) {
    sent <- character(0)
    local_mocked_bindings(POST = function(url, ..., body) {
      sent <<- c(sent, url)
      bodies <<- c(bodies, list(body))
      if (length(sent) > 1L) return(review_response(review_reply()))
      r <- review_response("{}", 307L)
      r$headers$location <- to
      r
    }, .package = "httr")
    r <- hr_call(cl, "Hi.")
    expect_true(r$ok)
    expect_length(sent, 2L)
    expect_match(sent[2], "^https://x.invalid(:443)?/v2/chat$", ignore.case = TRUE)
  }
  expect_length(unique(bodies), 1L)
  ok <- harnessr:::redirect_followed
  expect_true(ok("http://gw.invalid/v1", "https://gw.invalid/v1"))
  expect_true(ok("https://u:p@gw.invalid/v1", "https://gw.invalid/v2"))
  expect_false(ok("https://gw.invalid/v1", "http://gw.invalid/v1"))
  expect_false(ok("http://gw.invalid:8080/v1", "https://gw.invalid/v1"))
  expect_false(ok("https://gw.invalid/v1", "https://gw.invalid\\@evil.invalid/"))
  expect_false(ok("https://gw.invalid/v1", "file:///etc/passwd"))
})

# ---------------------------------------------------------------------------
# A reply the provider ended early
# ---------------------------------------------------------------------------

local_unfinished <- function(env = parent.frame()) {
  st <- harnessr:::hr_state
  old <- st$unfinished_warned
  st$unfinished_warned <- NULL
  withr::defer(st$unfinished_warned <- old, envir = env)
}

test_that("a reply the provider ended early is marked, warned about once and not cached", {
  local_registries()
  local_unfinished()
  for (fr in c("content_filter", "error", "failed", "cancelled", "in_progress", "pause_turn",
               "SAFETY")) {
    n <- 0L
    cl <- hr_cache_client(hr_mock_client(function(m, p) {
      n <<- n + 1L
      harnessr:::gr_result(TRUE, "The trial enrolled 482 part", finish_reason = fr)
    }), hr_cache(withr::local_tempdir()))
    expect_warning(r <- hr_call(cl, "q"), fr, class = "hr_reply_incomplete")
    expect_true(r$ok, info = fr)
    expect_true(r$incomplete, info = fr)
    expect_identical(r$finish_reason, fr)
    expect_no_warning(r <- hr_call(cl, "q"))
    expect_false(r$cached, info = fr)
    expect_identical(n, 2L, info = fr)
  }
  # A finished reply, and one with a stop reason not known here, as before.
  for (fr in c("stop", "end_turn", "completed", "stop_sequence", "eos", NA)) {
    cl <- hr_cache_client(hr_mock_client(function(m, p) {
      harnessr:::gr_result(TRUE, "done", finish_reason = fr)
    }), hr_cache(withr::local_tempdir()))
    expect_no_warning(r <- hr_call(cl, "q"))
    expect_null(r$incomplete)
    expect_true(hr_call(cl, "q")$cached, info = fr)
  }
  # Cut off at the cap: marked, with no warning.
  expect_no_warning(r <- hr_call(hr_mock_client("Reven", mode = "at_cap"), "q"))
  expect_true(r$incomplete)
  # A failed call is a failure, not half an answer.
  expect_null(harnessr:::gr_result(FALSE, finish_reason = "content_filter")$incomplete)
})

test_that("a reply that is not whole and is already in a cache is asked again", {
  local_registries()
  local_unfinished()
  cache <- hr_cache(withr::local_tempdir())
  cl <- hr_cache_client(hr_mock_client("Whole."), cache)
  hr_call(cl, "q")
  f <- list.files(cache$dir, "[.]rds$", recursive = TRUE, full.names = TRUE)
  expect_length(f, 1L)
  # As an earlier version stored it.
  old <- readRDS(f)
  old$result$text <- "The trial enrolled 482 part"
  old$result$finish_reason <- "content_filter"
  saveRDS(old, f)
  r <- hr_call(cl, "q")
  expect_false(r$cached)
  expect_identical(r$text, "Whole.")
  expect_true(hr_call(cl, "q")$cached)
})

test_that("an answer from a reply the provider ended early is partial in every reader", {
  local_registries()
  local_unfinished()
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("The trial enrolled 482 participants in two sites.", f)
  doc <- gr_segment(gr_ingest(f))
  cl <- hr_mock_client(function(m, p) {
    harnessr:::gr_result(TRUE, "The trial enrolled 482 part", finish_reason = "content_filter")
  })
  for (reader in c("stuff", "map_reduce", "refine", "skim", "hierarchical", "retrieve")) {
    a <- suppressWarnings(gr_read(doc, "How many?", cl, gr_read_spec(reader = reader)))
    expect_true(a$partial, info = reader)
    expect_gt(a$notes$truncated_calls, 0)
    expect_true(any(grepl("ended early by the provider", harnessr:::partial_reasons(a))),
                info = reader)
  }
  # A replay of the run says the same.
  b <- suppressWarnings(gr_read(doc, "How many?", hr_replay_client(a$trace),
                                gr_read_spec(reader = "retrieve")))
  expect_true(b$partial)
})

test_that("a structured reply the provider ended early is not blamed on the reply limit", {
  r <- harnessr:::gr_result(TRUE, '{"claims":[', finish_reason = "content_filter")
  expect_match(harnessr:::call_failure(r, list(list(role = "user", content = "x")), "gpt-4o",
                                       500L, "`x`", "not JSON"),
               "ended early by the provider (finish reason 'content_filter')", fixed = TRUE)
})

test_that("a tool loop does not call a filtered reply answered", {
  local_registries()
  local_unfinished()
  cl <- hr_mock_client(function(m, p) {
    harnessr:::gr_result(TRUE, "Half an ans", finish_reason = "content_filter")
  })
  out <- suppressWarnings(hr_tool_loop(cl, list(list(role = "user", content = "q")),
                                       hr_tool_fn(hr_tool("look", "d"), function(args) "x"),
                                       model = "gpt-4o"))
  expect_identical(out$stop, "cut_off")
  expect_identical(out$text, "Half an ans")
})

# ---------------------------------------------------------------------------
# A replay of calls with fields in `...`
# ---------------------------------------------------------------------------

# A trace of hr_call()s that differ only in what they pass in `...`. `old`
# gives the steps the key they had before it covered those fields.
extra_trace <- function(client, asked, old = FALSE) {
  tr <- hr_trace()
  n <- 0L
  local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    review_response(review_reply(paste("reply", n)))
  }, .package = "httr")
  for (a in asked) do.call(hr_call, c(list(client, "q", trace = tr), a))
  if (old) {
    plain <- hr_trace()
    hr_call(client, "q", trace = plain)
    for (i in seq_along(tr$steps)) tr$steps[[i]]$replay_key <- plain$steps[[1]]$replay_key
  }
  tr
}

test_that("a replay does not answer a call with the reply to other fields in `...`", {
  cl <- review_client()
  tr <- extra_trace(cl, list(list(seed = 1), list(seed = 2, top_p = 0.5), list()))
  keys <- vapply(tr$steps, function(s) s$replay_key, "")
  expect_length(unique(keys), 3L)
  rp <- hr_replay_client(tr)
  # In any order, and with the fields in any order.
  expect_identical(hr_call(rp, "q")$text, "reply 3")
  expect_identical(hr_call(rp, "q", top_p = 0.5, seed = 2)$text, "reply 2")
  expect_identical(hr_call(rp, "q", seed = 1L)$text, "reply 1")
  expect_identical(rp$stats()$legacy_hits, 0L)
  expect_error(hr_call(hr_replay_client(tr), "q", seed = 3), "passes in `...` (seed)",
               class = "gr_replay_miss", fixed = TRUE)
  # And no fields where only a call with some was recorded.
  one <- extra_trace(cl, list(list(seed = 1)))
  expect_error(hr_call(hr_replay_client(one), "q"), "They differ in the fields passed in `...`.",
               class = "gr_replay_miss", fixed = TRUE)
  # A field given as NULL is not sent, and is no part of the key.
  expect_identical(harnessr:::replay_key(list(), "m", extra = list(seed = NULL)),
                   harnessr:::replay_key(list(), "m"))
})

test_that("a recording from before the key covered `...` replays or misses, never mixes", {
  cl <- review_client()
  tr <- extra_trace(cl, list(list(seed = 1), list(seed = 2), list()), old = TRUE)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  rp <- hr_replay_client(f)
  expect_no_warning(b <- hr_call(rp, "q", seed = 2))
  expect_identical(b$text, "reply 2")
  expect_error(hr_call(rp, "q", seed = 3), class = "gr_replay_miss")
  # The recording cannot say whether the fields were the calls' or their
  # clients' own, so calls without fields take the replies in the order they
  # were recorded, and each says it is unsure from the first.
  rp <- hr_replay_client(f)
  expect_warning(b <- hr_call(rp, "q"), "passed in `...`", class = "hr_legacy_key", fixed = TRUE)
  expect_identical(b$text, "reply 1")
  expect_identical(c(hr_call(rp, "q")$text, hr_call(rp, "q")$text), c("reply 2", "reply 3"))
  expect_identical(rp$stats()$legacy_hits, 3L)
  # The whole run, in its order.
  rp <- hr_replay_client(f)
  expect_identical(c(hr_call(rp, "q", seed = 1)$text, hr_call(rp, "q", seed = 2)$text,
                     hr_call(rp, "q")$text), paste("reply", 1:3))
  # The same fields beside a client's own cannot be told from others.
  own <- extra_trace(review_client(extra_body = list(top_p = 0.1)), list(list(seed = 1)),
                     old = TRUE)
  expect_error(hr_call(hr_replay_client(own), "q", seed = 1), "extra_body",
               class = "gr_replay_miss")
  # Without fields of the call, a run recorded with an extra_body replays.
  own <- extra_trace(review_client(extra_body = list(top_p = 0.1)), list(list()))
  expect_identical(hr_call(hr_replay_client(own), "q")$text, "reply 1")
})

test_that("an older recording through a mock client replays its fields with a warning", {
  local_registries()
  n <- 0L
  cl <- hr_mock_client(function(m, p) paste("reply", n <<- n + 1L))
  tr <- extra_trace(cl, list(list(seed = 1), list(seed = 2)), old = TRUE)
  rp <- hr_replay_client(tr)
  expect_warning(a <- hr_call(rp, "q", seed = 1), "passed in `...`", class = "hr_legacy_key",
                 fixed = TRUE)
  expect_identical(a$text, "reply 1")
  expect_no_warning(b <- hr_call(rp, "q", seed = 2))
  expect_identical(b$text, "reply 2")
  expect_identical(rp$stats()$legacy_hits, 2L)
})

test_that("a replay of a Messages run with thinking set asks for what was recorded", {
  body <- harnessr:::ag_thinking_body("on", list(api = "messages"))
  tr <- hr_trace()
  local_mocked_bindings(POST = function(...) {
    review_response(paste0('{"content":[{"type":"text","text":"done"}],"stop_reason":"end_turn",',
                           '"usage":{"input_tokens":5,"output_tokens":1}}'))
  }, .package = "httr")
  client <- hr_client(api_key = "sk-local-test-not-a-key", api = "messages",
                      base_url = "https://x.invalid", model = "review-m", max_retries = 0)
  do.call(hr_call, c(list(client, "q", trace = tr), body))
  rp <- hr_replay_client(tr)
  expect_identical(harnessr:::ag_thinking_body("on", rp), body)
  expect_identical(harnessr:::ag_thinking_body("auto", rp), list())
  expect_identical(do.call(hr_call, c(list(rp, "q"), harnessr:::ag_thinking_body("on", rp)))$text,
                   "done")
})

test_that("the total a gateway sends settles whether prompt_tokens holds the cache", {
  usage <- function(all) {
    harnessr:::usage_from_reply(list(prompt_tokens = 1000, completion_tokens = 10,
                                     total_tokens = all, cache_read_input_tokens = 900))$input
  }
  expect_equal(usage(1010), 1000)
  expect_equal(usage(1910), 1900)
})

test_that("a person's message that opens like a restatement of constraints is kept", {
  own <- "Constraints that still hold: no new packages.\nNow fix the parser."
  listed <- "Constraints that still hold:\n- no new packages\nNow fix the parser."
  for (text in c(own, listed)) for (keep in list(NULL, hr_constraints("Stay in R."))) {
    msgs <- list(list(role = "system", content = "s"), list(role = "user", content = text))
    out <- hr_context_apply("none", msgs, budget = 1000, constraints = keep)
    expect_true(text %in% vapply(out$messages, function(m) m$content, ""))
  }
  # Tagged by a caller as its own, in the very form of a restatement.
  form <- "Constraints that still hold:\n- Stay in R."
  msgs <- list(list(role = "user", content = form, source = "task"))
  out <- hr_context_apply("none", msgs, budget = 1000, constraints = hr_constraints("Stay in R."))
  expect_identical(out$messages[[1]]$source, "task")
  # The package's own is still written once, at the end, tagged or not.
  for (src in list("constraints", NULL)) {
    stale <- list(role = "user", content = "Constraints that still hold:\n- Old.")
    stale$source <- src
    msgs <- list(list(role = "user", content = "Fix it."), stale,
                 list(role = "assistant", content = "ok"))
    out <- hr_context_apply("none", msgs, budget = 1000, constraints = hr_constraints("New."))
    got <- vapply(out$messages, function(m) m$content, "")
    expect_identical(got, c("Fix it.", "ok", "Constraints that still hold:\n- New."))
  }
})

test_that("a replay leaves out a restatement of a constraint of several lines, not a person's message", {
  opening <- "Constraints that still hold:"
  own <- list(role = "user", content = paste0(opening, "\n- no new packages\nNow fix the parser."))
  restated <- list(role = "user", content = paste0(opening, "\n- Stay in R.\nNever edit tests/."))
  reply <- list(role = "assistant", content = "ok")
  added <- harnessr:::ctx_replay_new_messages(list(list(own), list(own, reply, restated),
                                                   list(own, reply, restated, reply)))
  expect_identical(lapply(added, function(x) vapply(x, function(m) m$content, "")),
                   list(own$content, "ok", "ok"))
})

test_that("everything that can change a reply changes the cache key", {
  key <- function(client = hr_client(api = "chat", base_url = "https://a.example/v1", api_key = "k"),
                  messages = list(list(role = "user", content = "Q?")), model = "m", max_output = 100L,
                  temperature = 0, extra = list(), effort = NULL) {
    harnessr:::cache_key(client, messages, model, max_output, temperature, NULL, "result", extra, effort)
  }
  host <- function(url, ...) hr_client(api = "chat", base_url = url, api_key = "k", ...)
  keys <- list(
    base = key(),
    host = key(host("https://b.example/v1")),
    extra_body = key(host("https://a.example/v1", extra_body = list(seed = 7L))),
    other_body = key(host("https://a.example/v1", extra_body = list(seed = 8L))),
    extra = key(extra = list(seed = 7L)),
    model = key(model = "n"),
    cap = key(max_output = 101L),
    temperature = key(temperature = 1),
    effort = key(effort = "low"),
    text = key(messages = list(list(role = "user", content = "Q"))))
  was <- hr_options("reasoning_floor")
  withr::defer(hr_options(reasoning_floor = was))
  hr_options(reasoning_floor = 512)
  keys$floor <- key()
  hr_options(reasoning_floor = was)
  expect_identical(key(), keys$base)
  expect_identical(anyDuplicated(unlist(keys)), 0L)
})

test_that("a limit counts a cache write nobody priced, for a client that may write one", {
  local_registries()
  hr_register_model("write-m", context_window = 100000, max_output = 20000, input_usd = 10,
                    output_usd = 20)
  plain <- harnessr:::worst_case_usd("write-m", 1000, 0)
  expect_equal(plain, 0.01)
  expect_equal(harnessr:::worst_case_usd("write-m", 1000, 0, TRUE), 0.0125)
  sent <- 0L
  local_mocked_bindings(POST = function(...) {
    sent <<- sent + 1L
    structure(list(url = "https://x.invalid", status_code = 500L, headers = list(),
                   content = charToRaw("{}")), class = "response")
  }, .package = "httr")
  ask <- function(limit, ...) {
    tr <- hr_trace()
    old <- hr_options("max_cost_usd")
    on.exit(hr_options(max_cost_usd = old))
    hr_options(max_cost_usd = limit)
    hr_call(hr_client(api_key = "sk-local-test-not-a-key", model = "write-m", max_retries = 0L,
                      base_url = "https://x.invalid", ...),
            paste(rep("word", 4000), collapse = " "), max_output = 1L, trace = tr)
    tr
  }
  worst <- ask(0.0001, api = "messages")$refusals[[1]]
  expect_true(worst$cache_writes)
  none <- ask(0.0001, api = "messages", prompt_cache = "none")$refusals[[1]]
  chat <- ask(0.0001, api = "chat")$refusals[[1]]
  expect_null(none$cache_writes)
  expect_null(chat$cache_writes)
  expect_equal(worst$worst_usd / none$worst_usd, 1.25, tolerance = 0.01)
  expect_identical(sent, 0L)
  # A limit between the two lets through only the client that writes no cache.
  between <- (worst$worst_usd + none$worst_usd) / 2
  expect_length(ask(between, api = "messages")$refusals, 1L)
  expect_identical(sent, 0L)
  ask(between, api = "messages", prompt_cache = "none")
  expect_identical(sent, 1L)
})

test_that("a replay keeps the order of calls made with and without a client's own fields", {
  n <- 0L
  local_mocked_bindings(POST = function(...) {
    n <<- n + 1L
    structure(list(url = "https://x.invalid", status_code = 200L,
                   headers = structure(list(`content-type` = "application/json"),
                                       class = c("insensitive", "list")),
                   content = charToRaw(sprintf(
                     '{"choices":[{"message":{"content":"reply %d"},"finish_reason":"stop"}]}', n))),
              class = "response")
  }, .package = "httr")
  own <- review_client(extra_body = list(seed = 1))
  tr <- hr_trace()
  hr_call(own, "Q?", trace = tr)
  hr_call(review_client(), "Q?", trace = tr)
  expect_identical(tr$steps[[1]]$params_sent$extra_body_from, "client")
  expect_null(tr$steps[[2]]$params_sent$extra_body_from)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  for (src in list(tr, f)) {
    rp <- hr_replay_client(src)
    expect_no_warning(got <- c(hr_call(rp, "Q?")$text, hr_call(rp, "Q?")$text))
    expect_identical(got, c("reply 1", "reply 2"))
  }
})

test_that("a replay knows the API of each model of a recording that used several", {
  step <- function(id, model, api) list(id = id, params_sent = list(model = model, api = api))
  steps <- list(step(1L, "actor", "messages"), step(2L, "judge", "chat"), step(3L, "actor", "messages"))
  expect_identical(harnessr:::replay_recorded_apis(steps), c(actor = "messages", judge = "chat"))
  rp <- list(api = "replay", recorded_api = harnessr:::replay_recorded_api(steps),
             recorded_apis = harnessr:::replay_recorded_apis(steps))
  expect_identical(harnessr:::ag_thinking_body("on", rp, "actor"),
                   list(thinking = list(type = "adaptive")))
  expect_identical(harnessr:::ag_thinking_body("on", rp, "judge"), list())
})

test_that("a replay of a stopped run stops there when only some clients wrote a cache", {
  local_registries()
  hr_register_model("write-m", context_window = 100000, max_output = 20000, input_usd = 10,
                    output_usd = 20)
  local_mocked_bindings(POST = function(url, ...) {
    text <- if (grepl("messages", url)) {
      '{"content":[{"type":"text","text":"ok"}],"stop_reason":"end_turn","usage":{"input_tokens":4000,"output_tokens":1}}'
    } else {
      '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}],"usage":{"prompt_tokens":4000,"completion_tokens":1}}'
    }
    structure(list(url = url, status_code = 200L,
                   headers = structure(list(`content-type` = "application/json"),
                                       class = c("insensitive", "list")),
                   content = charToRaw(text)), class = "response")
  }, .package = "httr")
  client <- function(...) {
    hr_client(api_key = "sk-local-test-not-a-key", model = "write-m", max_retries = 0L,
              base_url = "https://x.invalid", ...)
  }
  ask <- function(cl, i, tr) {
    hr_call(cl, paste(i, paste(rep("word", 4000), collapse = " ")), max_output = 1L, trace = tr)$ok
  }
  old <- hr_options("max_cost_usd")
  withr::defer(hr_options(max_cost_usd = old))
  # Room for the first request at the plain rate only, and none for a second.
  hr_options(max_cost_usd = 0.047)
  tr <- hr_trace()
  expect_identical(c(ask(client(api = "chat"), 1, tr), ask(client(api = "messages"), 2, tr)),
                   c(TRUE, FALSE))
  expect_true(tr$refusals[[1]]$cache_writes)
  rp <- hr_replay_client(tr)
  again <- hr_trace()
  expect_identical(c(ask(rp, 1, again), ask(rp, 2, again)), c(TRUE, FALSE))
  expect_identical(rp$stats()$misses, 0L)
  rp <- hr_replay_client(tr, strict = FALSE)
  again <- hr_trace()
  expect_identical(c(ask(rp, 1, again), ask(rp, 2, again)), c(TRUE, FALSE))
  expect_true(again$budget_stop)
  expect_identical(rp$stats()$misses, 0L)
  # A mark given in the call counts as the client's does.
  tr <- hr_trace()
  hr_options(max_cost_usd = 0.0001)
  hr_call(client(api = "messages", prompt_cache = "none"), "Q", max_output = 1L, trace = tr,
          cache_control = list(type = "ephemeral"))
  expect_true(tr$refusals[[1]]$cache_writes)
})

test_that("a request field given twice is refused, in a call and in a client", {
  cl <- review_client()
  expect_error(hr_call(cl, "x", seed = 1, seed = 2), "'seed'", class = "gr_bad_setting")
  expect_error(hr_call(hr_mock_client("ok"), "x", seed = 1, seed = 2), "'seed'",
               class = "gr_bad_setting")
  expect_error(harnessr:::gr_call_json(cl, "x", list(type = "object"), seed = 1, seed = 2),
               "'seed'", class = "gr_bad_setting")
  expect_error(hr_client(extra_body = list(seed = 1, seed = 2)), "'seed'", class = "gr_bad_setting")
  # A field of an object, which is merged field by field, and of one in an array.
  expect_error(hr_client(extra_body = list(reasoning = list(effort = "low", effort = "high"))),
               "'reasoning.effort'", class = "gr_bad_setting")
  expect_error(hr_call(cl, "x", tools = NULL, stop = list(list(a = 1, a = 2))), "'stop.a'",
               class = "gr_bad_setting")
  # The entries of an array have no names, and two objects may share a field.
  ok <- list(seed = 1, tools = list(list(type = "a"), list(type = "b")), stop = c("x", "y"))
  expect_identical(hr_client(extra_body = ok)$extra_body, ok)
  expect_true(hr_call(hr_mock_client("ok"), "x", seed = 1, top_p = 0.5)$ok)
})

test_that("a field given twice in a message, a schema or a tool is refused", {
  cl <- hr_mock_client("ok")
  expect_error(hr_call(cl, list(list(role = "user", content = "a", content = "b"))), "'content'",
               class = "gr_bad_setting")
  twice <- list(type = "object", properties = list(a = list(type = "string"), a = list(type = "number")))
  expect_error(hr_call(cl, "x", schema = twice), "'properties.a'", class = "gr_bad_setting")
  expect_error(hr_tool("t", "d", twice), "'properties.a'", class = "gr_bad_setting")
  # Two properties may have a field of the same name.
  once <- list(type = "object", properties = list(a = list(type = "string"), b = list(type = "string")))
  expect_identical(hr_tool("t", "d", once)$parameters, once)
})

test_that("the entries of an array are added to the client's however the array is written", {
  sent <- function(client, call) {
    body <- harnessr:::merge_body(harnessr:::merge_body(list(model = "m"), client), call)
    as.character(jsonlite::toJSON(body$stop, auto_unbox = TRUE))
  }
  for (x in list(list("X", "W"), c("X", "W"), I(c("X", "W")))) {
    for (y in list(list("Y", "Z"), c("Y", "Z"), I(c("Y", "Z")))) {
      expect_identical(sent(list(stop = x), list(stop = y)), "[\"X\",\"W\",\"Y\",\"Z\"]")
    }
    expect_identical(sent(list(stop = x), list(stop = I("Y"))), "[\"X\",\"W\",\"Y\"]")
    expect_identical(sent(list(stop = x), list(stop = character(0))), "[\"X\",\"W\"]")
    # One bare value is not an array, so it replaces.
    expect_identical(sent(list(stop = x), list(stop = "Y")), "\"Y\"")
  }
  expect_identical(sent(list(stop = "X"), list(stop = c("Y", "Z"))), "[\"Y\",\"Z\"]")
  expect_identical(sent(list(stop = I("X")), list(stop = I("Y"))), "[\"X\",\"Y\"]")
  expect_identical(sent(list(stop = list(a = 1)), list(stop = c("Y", "Z"))), "[\"Y\",\"Z\"]")
})

test_that("the rows of a matrix or a data frame are added to the client's array as list() of them is", {
  sent <- function(client, call) {
    body <- harnessr:::merge_body(harnessr:::merge_body(list(model = "m"), list(at = client)), list(at = call))
    as.character(jsonlite::toJSON(body$at, auto_unbox = TRUE))
  }
  m <- matrix(1:4, 2, byrow = TRUE)
  rows <- list(c(1L, 2L), c(3L, 4L))
  for (x in list(m, rows)) for (y in list(m, rows)) {
    expect_identical(sent(x, y), "[[1,2],[3,4],[1,2],[3,4]]")
  }
  # A row of one entry is still an array, and a matrix alone is sent as before.
  expect_identical(sent(rows, matrix(5:6, 2)), "[[1,2],[3,4],[5],[6]]")
  expect_identical(sent(NULL, m), "[[1,2],[3,4]]")
  cube <- array(1:8, c(2, 2, 2))
  one <- as.character(jsonlite::toJSON(cube))
  expect_identical(sent(list(0L), cube), sub("^\\[", "[0,", one))
  tools <- data.frame(name = c("a", "b"), n = 1:2)
  listed <- list(list(name = "a", n = 1L), list(name = "b", n = 2L))
  twice <- "[{\"name\":\"a\",\"n\":1},{\"name\":\"b\",\"n\":2},{\"name\":\"a\",\"n\":1},{\"name\":\"b\",\"n\":2}]"
  for (x in list(tools, listed)) for (y in list(tools, listed)) expect_identical(sent(x, y), twice)
  expect_identical(sent(list(a = 1), tools), sent(NULL, tools))
})

test_that("each row of a table added to an array is written as the table alone writes it", {
  wire <- function(...) harnessr:::wire_json(harnessr:::merge_body(...)$at)
  added <- function(v) {
    alone <- wire(list(), list(at = v))
    inner <- substr(alone, 2L, nchar(alone) - 1L)
    expect_identical(wire(list(at = list("c")), list(at = v)), paste0("[\"c\",", inner, "]"))
    expect_identical(wire(list(at = v), list(at = list("c"))), paste0("[", inner, ",\"c\"]"))
    expect_identical(wire(list(at = v), list(at = v)), paste0("[", inner, ",", inner, "]"))
    # A chat body is written by httr, with the defaults of toJSON() for NA.
    plain <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = 22))
    expect_identical(plain(harnessr:::merge_body(list(at = list("c")), list(at = v))$at),
                     sub("[", "[\"c\",", substr(plain(list(v)), 2L, nchar(plain(list(v))) - 1L), fixed = TRUE))
  }
  # What fromJSON() gives for an array of objects that hold an object.
  json <- paste0("[{\"type\":\"function\",\"function\":{\"name\":\"a\",\"description\":\"A\"}},",
                 "{\"type\":\"function\",\"function\":{\"name\":\"b\",\"description\":\"B\"}}]")
  tools <- jsonlite::fromJSON(json)
  expect_identical(wire(list(at = list(list(type = "x"))), list(at = tools)),
                   sub("[", "[{\"type\":\"x\"},", json, fixed = TRUE))
  added(tools)
  # More rows than the inner table has columns, and a table two levels down.
  deep <- data.frame(id = 1:3)
  deep$a <- data.frame(b = c("x", NA, "z"))
  deep$a$c <- data.frame(d = c(TRUE, FALSE, NA), e = c(0.1, 1 / 3, 2))
  added(deep)
  held <- data.frame(id = 1:2)
  held$m <- matrix(1:4, 2)
  held$one <- matrix(5:6, 2)
  held$cube <- array(1:8, c(2, 2, 2))
  held$tags <- list("a", c("b", "c"))
  held$mixed <- list(NULL, list(k = 1))
  held$at <- as.Date(c("2024-01-02", NA))
  held$f <- factor(c("u", "v"))
  added(held)
  added(data.frame(n = 1:2, row.names = c("1", "b")))
  # Matrices, one of them of a list, which is not a flat array of its cells.
  added(matrix(1:4, 2))
  added(matrix(c("p", NA), 2))
  added(array(1:12, c(2, 3, 2)))
  added(matrix(list(1, "a", 2, "b"), 2))
  added(matrix(0, 2, 0))
  counts <- table(c("a", "b", "b"), c("u", "v", "v"))
  expect_identical(wire(list(at = list("c")), list(at = counts)), "[\"c\",[1,0],[0,2]]")
  # Written by their class, as one flat array.
  added(structure(factor(c("a", "b", "c", "d")), dim = c(2L, 2L)))
  added(structure(as.Date(c("2024-01-02", "2024-01-03")), dim = c(1L, 2L)))
})

test_that("a nested table given to a call is sent row by row after the client's entries", {
  seen <- NULL
  local_mocked_bindings(POST = function(url, body, ...) {
    seen <<- body
    stop("no network in tests")
  }, .package = "httr")
  cl <- hr_client("gpt-4o", api_key = "k", api = "chat", extra_body = list(plugins = list(list(id = "c"))))
  plugins <- data.frame(id = c("a", "b"))
  plugins$opt <- data.frame(x = 1:2, y = 3:4)
  try(hr_call(cl, "q", plugins = plugins, max_tries = 1), silent = TRUE)
  # Written as httr writes a body given as a list.
  expect_match(as.character(jsonlite::toJSON(seen, auto_unbox = TRUE, digits = 22)), fixed = TRUE,
               paste0("\"plugins\":[{\"id\":\"c\"},{\"id\":\"a\",\"opt\":{\"x\":1,\"y\":3}},",
                      "{\"id\":\"b\",\"opt\":{\"x\":2,\"y\":4}}]"))
})

# A table with a column of 64-bit integers.
int64_table <- function(x) {
  out <- data.frame(k = letters[seq_along(x)])
  out$n <- as_int64(x)
  out
}

test_that("a long 64-bit integer in extra body fields is sent as its digits by chat and Responses", {
  sent <- NULL
  # The text httr puts on the wire, from its own encoder.
  local_mocked_bindings(POST = function(url, ..., body, encode) {
    config <- utils::getFromNamespace("body_config", "httr")
    sent <<- rawToChar(config(body, encode)$options$postfields)
    review_response(review_reply())
  }, .package = "httr")
  long <- "9007199254740993"
  rows <- as_int64(c(long, "2", "3", "4"))
  dim(rows) <- c(2L, 2L)
  held <- int64_table(c(long, "5"))
  shapes <- list(list(as_int64(long), "9007199254740993"),
                 list(as_int64(c(long, "5")), "[9007199254740993,5]"),
                 list(rows, "[[9007199254740993,3],[2,4]]"),
                 list(held, "[{\"k\":\"a\",\"n\":9007199254740993},{\"k\":\"b\",\"n\":5}]"),
                 # A missing cell of a column is left out, as in a table of ordinary numbers.
                 list(int64_table(c(long, NA)), "[{\"k\":\"a\",\"n\":9007199254740993},{\"k\":\"b\"}]"),
                 list(int64_table(c("7", NA)), "[{\"k\":\"a\",\"n\":7},{\"k\":\"b\"}]"),
                 # Digits, not an exponent, also where a double holds the number.
                 list(as_int64("1152921504606846976"), "1152921504606846976"),
                 list(as_int64(c("-1000000000000000000", long)), "[-1000000000000000000,9007199254740993]"),
                 list(int64_table(c("123456789012345680", "3")),
                      "[{\"k\":\"a\",\"n\":123456789012345680},{\"k\":\"b\",\"n\":3}]"),
                 list(list(z = as_int64(long), e = NULL), "{\"z\":9007199254740993,\"e\":{}}"))
  for (api in c("chat", "responses")) {
    client <- function(...) hr_client("gpt-4o", api_key = "k", api = api, max_retries = 0, extra_body = list(...))
    # The fields around the number are written as in a body without one.
    hr_call(client(), "q", at = 0L, p = 0.1, none = character())
    plain <- sent
    expect_match(plain, "\"at\":0,\"p\":", fixed = TRUE)
    for (s in shapes) {
      want <- sub("\"at\":0", paste0("\"at\":", s[[2]]), plain, fixed = TRUE)
      sent <- NULL
      hr_call(client(), "q", at = s[[1]], p = 0.1, none = character())
      expect_identical(sent, want)
      sent <- NULL
      hr_call(client(at = s[[1]]), "q", p = 0.1, none = character())
      expect_identical(sent, want)
    }
    # Added to the client's own array.
    hr_call(client(at = list("c")), "q", at = shapes[[2]][[1]])
    expect_match(sent, "\"at\":[\"c\",9007199254740993,5]", fixed = TRUE)
  }
})

test_that("a table's 64-bit integers are sent as numbers when its rows are added to an array", {
  sent <- NULL
  local_mocked_bindings(POST = function(url, ..., body, encode) {
    config <- utils::getFromNamespace("body_config", "httr")
    sent <<- rawToChar(config(body, encode)$options$postfields)
    stop("no network in tests")
  }, .package = "httr")
  field <- function(api, client, call) {
    model <- if (api == "messages") "claude-opus-4-1" else "gpt-4o"
    cl <- hr_client(model, api_key = "k", api = api, max_retries = 0, extra_body = list(at = client))
    sent <<- NULL
    suppressWarnings(hr_call(cl, "q", at = call, max_output = 100))
    sub("^\"at\":", "", regmatches(sent, regexpr("\"at\":.*(?=\\}$)", sent, perl = TRUE)))
  }
  long <- "9007199254740993"
  nested <- function(x) {
    out <- data.frame(id = letters[seq_along(x)])
    out$opt <- int64_table(x)
    out
  }
  # A column that is a matrix.
  grid <- data.frame(k = "a")
  grid$n <- structure(as_int64(c(long, "3")), dim = c(1L, 2L))
  one <- "{\"k\":\"a\",\"n\":9007199254740993}"
  for (api in c("chat", "responses", "messages")) {
    gone <- if (api == "messages") "{\"k\":\"b\",\"n\":null}" else "{\"k\":\"b\"}"
    tables <- list(list(int64_table(long), one),
                   list(int64_table(c(long, NA)), paste0(one, ",", gone)),
                   list(int64_table("1152921504606846976"), "{\"k\":\"a\",\"n\":1152921504606846976}"),
                   list(grid, "{\"k\":\"a\",\"n\":[9007199254740993,3]}"),
                   list(nested(long), paste0("{\"id\":\"a\",\"opt\":", one, "}")),
                   list(nested(c(long, NA)),
                        paste0("{\"id\":\"a\",\"opt\":", one, "},{\"id\":\"b\",\"opt\":", gone, "}")))
    for (t in tables) {
      expect_identical(field(api, NULL, t[[1]]), paste0("[", t[[2]], "]"))
      expect_identical(field(api, list("c"), t[[1]]), paste0("[\"c\",", t[[2]], "]"))
      expect_identical(field(api, t[[1]], list("c")), paste0("[", t[[2]], ",\"c\"]"))
      expect_identical(field(api, t[[1]], t[[1]]), paste0("[", t[[2]], ",", t[[2]], "]"))
    }
  }
})

test_that("a long 64-bit integer in a schema or a tool's parameters is sent as a number", {
  sent <- NULL
  local_mocked_bindings(POST = function(url, ..., body, encode) {
    config <- utils::getFromNamespace("body_config", "httr")
    sent <<- rawToChar(config(body, encode)$options$postfields)
    stop("no network in tests")
  }, .package = "httr")
  field <- list(type = "integer", minimum = as_int64(2), maximum = as_int64("9007199254740993"),
                enum = as_int64(c("9007199254740993", "5")), default = as_int64("1152921504606846976"),
                anyOf = list(list(const = as_int64("-1234567890123456"))))
  schema <- list(type = "object", properties = list(n = field), required = "n")
  want <- paste0("{\"type\":\"object\",\"properties\":{\"n\":{\"type\":\"integer\",\"minimum\":2,",
                 "\"maximum\":9007199254740993,\"enum\":[9007199254740993,5],\"default\":1152921504606846976,",
                 "\"anyOf\":[{\"const\":-1234567890123456}]}},\"required\":[\"n\"]}")
  for (api in c("chat", "responses", "messages")) {
    cl <- hr_client(if (api == "messages") "claude-opus-4-1" else "gpt-4o", api_key = "k", api = api, max_retries = 0)
    calls <- list(function() hr_call(cl, "q", schema = schema, max_output = 100),
                  function() harnessr:::gr_call_json(cl, "q", schema = schema, max_output = 100),
                  function() hr_call(cl, "q", tools = hr_tool("t", "A tool.", schema), max_output = 100))
    for (ask in calls) {
      sent <- NULL
      suppressWarnings(ask())
      expect_match(sent, want, fixed = TRUE, info = api)
    }
  }
})
