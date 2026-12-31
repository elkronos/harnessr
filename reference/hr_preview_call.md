# Inspect one fixed text request offline

Check the settings of a plain text call against an exact chat model
entry. With messages, count the prompt using the built-in heuristic and
compute the parameters a fresh
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
handler would see. This calls no handler. It has no client, tools,
schema, cache, replay or retries. It does not select a provider, check
an account or approve spending.

## Usage

``` r
hr_preview_call(
  model,
  max_output,
  effort = NULL,
  temperature = NULL,
  messages = NULL
)
```

## Arguments

- model:

  One registered chat model ID. Use a public identifier.

- max_output:

  Positive integer output limit. A limit that would have to change to
  fit the model or prompt is refused.

- effort:

  One fixed reasoning effort supported by the model's listed levels.
  Leave it at `NULL` to omit the field. An explicit `"none"` is a
  separate choice.

- temperature:

  Optional fixed temperature as in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md).

- messages:

  Optional list of plain text messages. Each is a list with `role`
  (system, user or assistant) and `content`.

## Value

A list with `format`, `model`, `effort`, `temperature`, `max_output`,
`context_window`, `tokenizer`, `settings` (a hash), `priced`, `as_of`,
`prompt_tokens`, `estimate_usd`, `request_hash`, `sent_max_output` and
`sent_estimate_usd`. `estimate_usd` is `NA` without `messages`, and for
a model with no registered price. The built-in models have none until
you set one with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).

The list holds the settings, estimated input tokens, cost estimate in US
dollars at the full output limit, and a hash of the messages and handler
parameters. Missing counts, prices and hashes give `NA`. `max_output`
and `estimate_usd` are for the limit you asked for, which is what a mock
handler sees. An HTTP client raises a low limit for a reasoning model to
leave room for its reasoning (`reasoning_floor` in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md))
and the provider can bill all of it. `sent_max_output` is the limit it
sends and `sent_estimate_usd` the cost at that limit. They equal the
other two when nothing is raised. Without messages the prompt's size is
unknown, so `sent_max_output` is the most that can be sent. The estimate
assumes uncached text at the registered rates for one call. It is
neither a spending limit nor a reservation. The model ID is visible.
Keep the result private if a hash could reveal a guessable input. An
HTTP client may use different fields or other defaults.

## Details

A call it cannot preview stops with an error of class
`hr_preview_unsupported`: a model id that is not in the registry, or a
session tokenizer other than `"heuristic"`, for example.

## See also

[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)

## Examples

``` r
client <- hr_mock_client()
hr_preview_call("mock-model", 40L, messages = list(
  list(role = "user", content = "How many days are in a week?")
))
#> $format
#> [1] 1
#> 
#> $model
#> [1] "mock-model"
#> 
#> $effort
#> NULL
#> 
#> $temperature
#> NULL
#> 
#> $max_output
#> [1] 40
#> 
#> $context_window
#> [1] 128000
#> 
#> $tokenizer
#> [1] "heuristic"
#> 
#> $settings
#> [1] "342c06035f16e9ad418b60d6bdfac87203d9b996fcf6da000472dd9ecd782ea0"
#> 
#> $priced
#> [1] TRUE
#> 
#> $as_of
#> [1] "2026-12"
#> 
#> $prompt_tokens
#> [1] 11
#> 
#> $estimate_usd
#> [1] 0
#> 
#> $request_hash
#> [1] "256e2776d1024edf2e903a6c97abb3ac30ad10d1eebb6afec6f0465bcebf064f"
#> 
#> $sent_max_output
#> [1] 40
#> 
#> $sent_estimate_usd
#> [1] 0
#> 
length(client$calls())
#> [1] 0
```
