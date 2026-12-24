# What requests are charged, shown and named as, and how a tie is broken.
# Offline: httr::POST is replaced where a client would send.

f5_response <- function(body) {
  structure(list(url = "https://x.invalid", status_code = 200L,
                 headers = structure(list(`content-type` = "application/json"),
                                     class = c("insensitive", "list")),
                 content = charToRaw(body)), class = "response")
}

f5_client <- function(api = "chat", env = parent.frame()) {
  local_registries(env)
  hr_register_model("f5-m", 100000, 8000, 1, 20)
  hr_client(api_key = "sk-local-test-not-a-key", api = api, base_url = "https://x.invalid",
            model = "f5-m", max_retries = 0L, retry_pause_base = 0)
}

test_that("a tool loop's own cap is not cut by the run's reserve", {
  local_registries()
  hr_register_model("f5-m", 100000, 20000, 1, 20)
  tool <- hr_tool_fn(hr_tool("add", "Add"), function(args) "1")
  loop <- function(reserve, max_usd = 0.3, calls = 0) {
    gov <- hr_governor(max_cost_usd = 5, reserve_usd = reserve, max_calls = 10,
                       reserve_calls = calls)
    tr <- hr_trace(governor = gov)
    out <- hr_tool_loop(hr_mock_client("hi"), list(list(role = "user", content = "x")), tool,
                        model = "f5-m", max_output = 200, max_usd = max_usd, trace = tr)
    expect_identical(tr$governor, gov)
    c(out$stop, tr$calls)
  }
  expect_identical(loop(0.3), c("answered", "1"))
  expect_identical(loop(1), c("answered", "1"))
  expect_identical(loop(0), c("answered", "1"))
  # Still refused: a run with nothing left outside its reserve, a cap too
  # small for the request, and calls held back for closing ones.
  expect_identical(loop(4.9999), c("cost", "0"))
  expect_identical(loop(1, max_usd = 0.00001), c("cost", "0"))
  expect_identical(loop(0, calls = 10), c("calls", "0"))
})

test_that("a second look that is cut off leaves its calls in the caller's trace", {
  local_registries()
  hr_register_model("f5-m", 100000, 2000, 1, 20)
  files <- withr::local_tempfile(pattern = c("a", "b"), fileext = ".txt")
  for (i in 1:2) writeLines(strrep(paste("Mice", i, "were kept in cages. "), 10), files[i])
  screen <- function(how, stop_at = Inf, keep = TRUE) {
    n <- 0L
    cl <- hr_backend_client(function(m, p) {
      n <<- n + 1L
      if (n == stop_at) {
        signalCondition(structure(class = c("interrupt", "condition"),
                                  list(message = "", call = NULL)))
      }
      '{"decision":"unclear","reason":"not stated","criterion":"","quote":""}'
    }, model = "f5-m")
    tr <- if (keep) hr_trace(governor = hr_governor(max_calls = 50))
    res <- tryCatch(quiet(gr_screen(files, question = "Were mice used?", include = "mice",
                                    client = cl, unclear = how, trace = tr,
                                    second_model = if (how == "second_model") list(model = "f5-m"))),
                    interrupt = function(e) "stopped")
    list(res = res, sent = n, trace = tr)
  }
  for (how in c("redraw", "second_model")) {
    cut <- screen(how, 4L)
    expect_identical(cut$res, "stopped")
    expect_identical(cut$trace$calls, cut$sent)
    whole <- screen(how)
    expect_identical(whole$trace$calls, whole$sent)
    own <- whole$res$trace
    expect_identical(own$calls, whole$sent)
    expect_equal(own$spent_usd, whole$trace$spent_usd)
    expect_identical(vapply(own$steps, function(s) as.integer(s$step), 1L), seq_along(own$steps))
    expect_identical(screen(how, keep = FALSE)$res$trace$calls, whole$sent)
  }
})

test_that("the previews of a run show the output limit that is sent", {
  local_registries()
  hr_register_model("f5-r", 100000, 20000, 1, 20, reasoning = TRUE, effort_levels = "low|high")
  hr_register_model("f5-m", 100000, 20000, 1, 20)
  look <- function(model, n) {
    cfg <- hr_config("automated", model.actor = model, model.initial_output_tokens = n,
                     guards.continue_truncated = TRUE, guards.max_continuations = 2L)
    p <- hr_preview_config(cfg)
    c(p$initial_output, p$sent_output,
      grep("output setting|retries", capture.output(print(
        ag_run_preview(ag_task(tempdir(), "Fix it."), cfg))), value = TRUE))
  }
  low <- look("f5-r", 1000L)
  expect_identical(low[1:2], c("1000", "2048"))
  expect_match(low[3], "setting 1000 (sent as 2048) tokens.", fixed = TRUE)
  expect_match(low[4], "request 2000 (sent as 2048), 4000 tokens", fixed = TRUE)
  for (same in list(look("f5-r", 3000L), look("f5-m", 3000L))) {
    expect_identical(same[1:2], c("3000", "3000"))
    expect_identical(same[3], "Initial output setting 3000 tokens.")
    expect_match(same[4], "can request 6000, 12000 tokens, subject", fixed = TRUE)
  }
})

test_that("a replay miss names the setting that differs", {
  chat <- paste0('{"model":"f5-m","choices":[{"message":{"content":"{}"},"finish_reason":"stop"}],',
                 '"usage":{"prompt_tokens":11,"completion_tokens":2}}')
  messages <- paste0('{"model":"f5-m","content":[{"type":"text","text":"ok"}],',
                     '"stop_reason":"end_turn","usage":{"input_tokens":11,"output_tokens":2}}')
  local_mocked_bindings(POST = function(url, ...) {
    f5_response(if (grepl("/messages$", url)) messages else chat)
  }, .package = "httr")
  # `required` as one string: the body holds it as an array.
  one <- list(type = "object", properties = list(k = list(type = "string")), required = "k")
  two <- list(type = "object", properties = list(z = list(type = "string")), required = "z")
  miss <- function(client, recorded, asked) {
    tr <- hr_trace()
    do.call(hr_call, c(list(client, "Hello", trace = tr, model = "f5-m"), recorded))
    msg <- tryCatch({
      do.call(hr_call, c(list(hr_replay_client(tr), "Hello", model = "f5-m"), asked))
      "answered"
    }, gr_replay_miss = conditionMessage)
    sub(".*They differ in (.*)[.] Replay the run.*", "\\1", msg)
  }
  ask <- function(t = 0.2, cap = 300, ...) list(temperature = t, max_output = cap, ...)
  cl <- f5_client()
  expect_identical(miss(cl, ask(schema = one), ask(0.7, schema = one)), "the temperature")
  expect_identical(miss(cl, ask(schema = one), ask(cap = 301, schema = one)),
                   "the output cap asked for")
  expect_identical(miss(cl, ask(schema = one), ask(schema = two)), "the JSON schema")
  expect_identical(miss(cl, ask(schema = one), ask(schema = one)), "answered")
  cl <- f5_client("messages")
  expect_identical(miss(cl, ask(schema = one), ask()), "the JSON schema")
  expect_identical(miss(cl, ask(), ask(cap = 301)), "the output cap asked for")
  expect_identical(miss(cl, ask(), ask(0.7)), "the temperature")
  # Two caps held to the model's limit are sent as one, so either can be why.
  look <- function(about = "d") list(hr_tool("look", about))
  defs <- "the descriptions or parameters of the tools offered"
  cl <- hr_mock_client("ok")
  expect_identical(miss(cl, ask(cap = 9000, tools = look()), ask(cap = 9500, tools = look())),
                   paste("the output cap asked for (both are sent as 8000) or in", defs))
  expect_identical(miss(cl, ask(tools = look()), ask(tools = look("other"))), defs)
})

test_that("an error reply that reports no prompt tokens is charged its prompt", {
  cl <- f5_client("responses")
  prompt <- strrep("alpha beta ", 500)
  tokens <- function(usage) {
    local_mocked_bindings(POST = function(...) {
      f5_response(sprintf('{"error":"overloaded"%s}', usage))
    }, .package = "httr")
    tr <- hr_trace()
    expect_false(hr_call(cl, prompt, max_output = 1000, trace = tr)$ok)
    t <- tr$steps[[1]]$tokens
    list(as.integer(t$input), as.integer(t$output), t$provenance)
  }
  part <- tokens(',"usage":{"output_tokens":400}')
  expect_gt(part[[1]], 500L)
  expect_identical(part[2:3], list(400L, "estimated"))
  expect_identical(tokens(',"usage":{"input_tokens":55}'), list(55L, 0L, "reported"))
  expect_identical(tokens(',"usage":{"input_tokens":55,"output_tokens":7}'),
                   list(55L, 7L, "reported"))
  expect_identical(tokens(',"usage":{"input_tokens":0,"output_tokens":0}'), list(0L, 0L, "counted"))
  expect_identical(tokens(""), list(0L, 0L, "counted"))
})

test_that("a tie between recorded models goes the same way in every locale", {
  local_registries()
  for (m in c("alpha", "Zeta")) hr_register_model(m, 100000, 2000, 1, 2)
  default <- function(models) {
    tr <- hr_trace()
    for (i in seq_along(models)) {
      hr_call(hr_mock_client("ok"), paste("q", i), model = models[i], trace = tr)
    }
    hr_replay_client(tr)$model
  }
  utf8 <- if (.Platform$OS.type == "windows") "English_United States.utf8" else "en_US.UTF-8"
  for (loc in c("C", utf8)) {
    if (!nzchar(suppressWarnings(withr::with_locale(c(LC_COLLATE = "C"),
                                                    Sys.setlocale("LC_COLLATE", loc))))) next
    withr::with_locale(c(LC_COLLATE = loc), {
      expect_identical(default(c("alpha", "Zeta")), "Zeta")
      expect_identical(default(c("alpha", "Zeta", "alpha")), "alpha")
    })
  }
})
