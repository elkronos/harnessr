# test-client-provider.R: a client whose key would go to another provider
# than its model's is refused; a gateway is left alone. Nothing is sent.

test_that("a model on the other provider's API is refused with the fix", {
  local_registries()
  e <- expect_error(hr_client(model = "claude-sonnet-5-5", api_key = "k"),
                    class = "hr_provider_mismatch")
  expect_match(conditionMessage(e), 'api = "messages"', fixed = TRUE)
  expect_error(hr_client(model = "claude-sonnet-5-5", api = "chat", api_key = "k"),
               class = "hr_provider_mismatch")
  expect_error(hr_client(model = "gpt-4o-mini", api = "messages", api_key = "k"),
               class = "hr_provider_mismatch")
  # The session's own model counts too.
  hr_options(model = "claude-sonnet-5-5")
  expect_error(hr_client(), class = "hr_provider_mismatch")
})

test_that("a matching client, an unknown model and a gateway are unchanged", {
  local_registries()
  expect_identical(hr_client(model = "claude-sonnet-5-5", api = "messages")$api, "messages")
  expect_identical(hr_client(model = "gpt-4o-mini")$base_url, "https://api.openai.com/v1")
  expect_s3_class(hr_client(model = "my-own-model"), "gr_client")
  # No model named: its calls name their own.
  expect_s3_class(hr_client(api = "messages"), "gr_client")
  gw <- "https://gw.invalid/v1"
  expect_identical(hr_client(model = "claude-sonnet-5-5", base_url = gw)$base_url, gw)
  expect_identical(hr_client(model = "gpt-4o", api = "messages", base_url = gw)$base_url, gw)
  hr_options(api_base = gw)
  expect_identical(hr_client(model = "claude-sonnet-5-5")$base_url, gw)
})

test_that("a request for the other provider's model is refused before it is sent, and a gateway is left alone", {
  local_registries()
  sent <- 0L
  local_mocked_bindings(http_call = function(client, url, body) {
    sent <<- sent + 1L
    gr_result(ok = TRUE, text = "hi")
  })
  call <- function(...) suppressWarnings(hr_call(hr_client(api_key = "k", ...), "hi"))
  # No model named: the session's default is OpenAI's.
  e <- expect_error(call(api = "messages"), class = "hr_provider_mismatch")
  expect_match(conditionMessage(e), hr_options("model"), fixed = TRUE)
  for (api in c("responses", "chat")) {
    expect_error(suppressWarnings(hr_call(hr_client(api = api, api_key = "k"), "hi", model = "claude-sonnet-5-5")),
                 class = "hr_provider_mismatch")
  }
  expect_identical(sent, 0L)
  expect_true(call(api = "messages", model = "claude-sonnet-5-5")$ok)
  expect_true(suppressWarnings(hr_call(hr_client(api = "messages", api_key = "k"), "hi",
                                       model = "claude-sonnet-5-5"))$ok)
  expect_true(call(api = "messages", base_url = "https://gw.invalid/v1")$ok)
  expect_true(call()$ok)
  expect_identical(sent, 4L)
})

test_that("a missing key is named by the variable the client reads", {
  local_registries()
  withr::local_envvar(OPENAI_API_KEY = NA, ANTHROPIC_API_KEY = NA)
  withr::local_options(harnessr.api_key = NULL)
  said <- function(client) {
    e <- expect_error(suppressWarnings(hr_call(client, "hi")), class = "gr_auth_error")
    first <- conditionMessage(e)
    e <- expect_error(stop_if_no_credentials(client), class = "gr_auth_error")
    expect_identical(conditionMessage(e), first)
    first
  }
  claude <- said(hr_client(model = "claude-sonnet-5-5", api = "messages"))
  expect_match(claude, "ANTHROPIC_API_KEY=<your key>", fixed = TRUE)
  expect_no_match(claude, "OPENAI_API_KEY", fixed = TRUE)
  expect_match(said(hr_client()), "OPENAI_API_KEY=<your key>", fixed = TRUE)
})
