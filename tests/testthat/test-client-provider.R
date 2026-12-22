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
