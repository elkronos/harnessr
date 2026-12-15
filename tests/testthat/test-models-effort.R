# test-models-effort.R: which models are sent a reasoning effort, the levels
# a model takes, how it turns thinking off, and the built-in Claude entries.

forget_model <- function(id) {
  st <- harnessr:::hr_state
  reg <- st$models
  reg[[id]] <- NULL
  st$models <- reg
}

seen_effort <- function() {
  hr_mock_client(function(m, p) if (is.null(p$effort)) "none" else p$effort)
}

test_that("built-in Claude models reason and are sent an effort", {
  for (id in c("claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5", "claude-fable-5-2")) {
    info <- hr_model_info(id)
    expect_true(info$reasoning, info = id)
    expect_identical(info$source, "builtin", info = id)
    expect_identical(info$max_output, 128000L, info = id)
    expect_identical(info$family, "anthropic", info = id)
  }
  expect_identical(hr_call(seen_effort(), "hi", model = "claude-opus-5-5", effort = "max")$text,
                   "max")
  expect_identical(hr_call(seen_effort(), "hi", model = "claude-sonnet-5-5", effort = "low")$text,
                   "low")
})

test_that("an effort the model's entry does not list stops before the request", {
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "x" })
  expect_error(hr_call(cl, "hi", model = "claude-opus-5-5", effort = "minimal"),
               class = "gr_bad_setting")
  expect_error(hr_call(cl, "hi", model = "claude-opus-4-6", effort = "xhigh"),
               class = "gr_bad_setting")
  expect_identical(sent, 0L)
  # A model with no list sends any effort as given.
  expect_identical(hr_call(seen_effort(), "hi", model = "gpt-5.6-terra", effort = "xhigh")$text,
                   "xhigh")
})

test_that("an effort dropped for a guessed model warns once per model", {
  ws <- character()
  withCallingHandlers({
    hr_call(seen_effort(), "hi", model = "mystery-model-effort-1", effort = "high")
    hr_call(seen_effort(), "hi", model = "mystery-model-effort-1", effort = "high")
  }, warning = function(w) {
    ws <<- c(ws, class(w)[1])
    invokeRestart("muffleWarning")
  })
  expect_identical(sum(ws == "hr_effort_unsent"), 1L)
  # A known non-reasoning model drops it without a word, as before.
  expect_no_warning(res <- hr_call(seen_effort(), "hi", model = "gpt-4o", effort = "high"))
  expect_identical(res$text, "none")
})

test_that("an unlisted Claude id is matched by its family's pattern", {
  info <- suppressWarnings(hr_model_info("claude-opus-6-1"))
  expect_true(info$reasoning)
  expect_identical(info$context_window, 1000000L)
  expect_false(info$certain)
  old <- suppressWarnings(hr_model_info("claude-3-haiku-20240307"))
  expect_false(old$reasoning)
  expect_identical(old$family, "anthropic")
})

test_that("effort_levels and thinking_off register, list and check", {
  on.exit(forget_model("effort-test-model"),
          add = TRUE)
  hr_register_model("effort-test-model", context_window = 64000, max_output = 4000,
                    reasoning = TRUE, effort_levels = c("low", "high"),
                    thinking_off = "between_tools")
  m <- hr_models()
  row <- m[m$id == "effort-test-model", ]
  expect_identical(row$effort_levels, "low|high")
  expect_identical(row$thinking_off, "between_tools")
  expect_error(hr_register_model("effort-test-model", thinking_off = "off"),
               class = "gr_bad_setting")
  expect_error(hr_register_model("effort-test-model", effort_levels = c("Low!")),
               class = "gr_bad_setting")
})

test_that("a models file reads the new columns and refuses bad cells", {
  f <- tempfile(fileext = ".csv")
  writeLines(c("id,context_window,max_output,reasoning,effort_levels,thinking_off",
               "file-effort-model,64000,4000,TRUE,low|medium,none"), f)
  on.exit(forget_model("file-effort-model"),
          add = TRUE)
  hr_load_models(f)
  info <- hr_model_info("file-effort-model")
  expect_identical(info$effort_levels, "low|medium")
  expect_identical(info$thinking_off, "none")
  writeLines(c("id,context_window,max_output,thinking_off", "bad-model,64000,4000,sometimes"), f)
  expect_error(hr_load_models(f), class = "hr_bad_models_file")
})

test_that("model.thinking = 'off' follows the model's thinking_off", {
  body <- harnessr:::ag_thinking_body
  msgs <- list(api = "messages")
  expect_identical(body("off", msgs, "claude-sonnet-5-5"),
                   list(thinking = list(type = "between_tools")))
  expect_identical(body("off", msgs, "claude-opus-5"), list(thinking = list(type = "disabled")))
  expect_error(body("off", msgs, "claude-opus-5-5"), class = "ag_thinking_unsupported")
  expect_identical(body("off", list(api = "responses"), "claude-opus-5-5"), list())
})

test_that("model.effort takes every level harnessr knows", {
  for (lv in c("none", "minimal", "low", "medium", "high", "xhigh", "max")) {
    expect_identical(hr_config("automated", model.effort = lv)$values$model.effort, lv)
  }
  # The default is unchanged, so existing configuration hashes are too.
  expect_identical(hr_config()$values$model.effort, "provider_default")
})

test_that("a tool loop, and the agentic reader on it, send the effort", {
  seen <- character()
  cl <- hr_mock_client(function(m, p) {
    seen <<- c(seen, if (is.null(p$effort)) "none" else p$effort)
    "The answer is 4."
  })
  f <- hr_tool_fn(hr_tool("noop", "Does nothing."), function(args) "ok")
  hr_tool_loop(cl, list(list(role = "user", content = "q")), f, model = "claude-sonnet-5-5",
               effort = "low")
  expect_identical(seen, "low")
  expect_error(hr_tool_loop(cl, list(list(role = "user", content = "q")), f, effort = 3),
               class = "gr_bad_setting")
})
