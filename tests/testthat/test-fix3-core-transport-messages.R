# A one-hour prompt cache is billed at twice the input price for the tokens
# written. A model has one cache-write price, so the request warns when that
# price is below the one-hour rate.

local_1h_models <- function(env = parent.frame()) {
  local_registries(env)
  st <- harnessr:::hr_state
  old <- st$price_warned
  st$price_warned <- list()
  withr::defer(st$price_warned <- old, envir = env)
  withr::local_options(harnessr.price_max_age_days = NULL, .local_envir = env)
  reg <- function(id, ...) hr_register_model(id, context_window = 200000, max_output = 8000, ...)
  reg("fix3-1h-five", input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
      cache_write_usd = 3.75)
  reg("fix3-1h-hour", input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
      cache_write_usd = 6)
  reg("fix3-1h-nowrite", input_usd = 3, output_usd = 15)
  reg("fix3-1h-noprice")
}

body_1h <- function(model, ttl = "1h") {
  cl <- hr_client(model = model, api = "messages", api_key = "not-a-key", prompt_cache = ttl)
  harnessr:::messages_request_body(
    cl, list(list(role = "system", content = "S"), list(role = "user", content = "U")),
    model, 100L, NULL, NULL)
}

test_that("a one-hour cache with the five-minute write price warns, once per model", {
  local_1h_models()
  w <- tryCatch(body_1h("fix3-1h-five"), hr_cache_write_price = function(w) w)
  expect_s3_class(w, "hr_cache_write_price")
  expect_identical(w$model, "fix3-1h-five")
  expect_equal(w$cache_write_usd, 3.75)
  expect_equal(w$needed_usd, 6)
  expect_match(conditionMessage(w), "cache_write_usd = 6", fixed = TRUE)
  # Said once: the second request is quiet, and its body still has the mark.
  body <- expect_no_warning(body_1h("fix3-1h-five"))
  expect_identical(body$system[[1]]$cache_control, list(type = "ephemeral", ttl = "1h"))
})

test_that("a one-hour cache with no write price warns that writes are priced as input", {
  local_1h_models()
  expect_warning(body_1h("fix3-1h-nowrite"), "no cache_write_usd",
                 class = "hr_cache_write_price")
})

test_that("the one-hour rate registered, no price, or another cache life is quiet", {
  local_1h_models()
  expect_no_warning(body_1h("fix3-1h-hour"))
  expect_no_warning(body_1h("fix3-1h-noprice"))
  expect_no_warning(body_1h("fix3-1h-five", ttl = "5m"))
  expect_no_warning(body_1h("fix3-1h-five", ttl = "none"))
})

test_that("with the one-hour rate registered the ledger and the worst case are the billed cost", {
  local_1h_models()
  expect_equal(as.numeric(hr_estimate_cost("fix3-1h-hour", 100000, 0,
                                           cache_write_tokens = 100000)), 0.6)
  expect_equal(harnessr:::worst_case_usd("fix3-1h-hour", 100000, 0), 0.6)
})
