# Register a model, or set the prices of a known one

Use this to add a model the registry does not know, to correct a
built-in entry, or to give a model its prices. harnessr ships each
built-in model's limits but no prices, because providers change prices
more often than the package is released: cost estimates and the
`max_cost_usd` limit use the prices you set here or with
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md).
Registered entries take precedence over everything built in. The prices
last for the current R session: call `hr_register_model()` again in each
new one, for example from a script or your .Rprofile. A spending limit
does not cover a model without prices (see
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)).

## Usage

``` r
hr_register_model(
  id,
  context_window,
  max_output,
  input_usd = NA_real_,
  output_usd = NA_real_,
  reasoning = FALSE,
  supports_temperature = TRUE,
  kind = c("chat", "embedding"),
  dimensions = NA_integer_,
  cached_input_usd = NA_real_,
  cache_write_usd = NA_real_,
  effective_window = NA_integer_,
  family = NA_character_,
  effort_levels = NA_character_,
  thinking_off = NA_character_
)
```

## Arguments

- id:

  Model id string, exactly as the API expects it.

- context_window:

  Total context window in tokens. Leave it out to keep the current
  entry's.

- max_output:

  Maximum tokens the model will emit in one response. Leave it out to
  keep the current entry's.

- input_usd, output_usd:

  Price in US dollars per million tokens for cost estimates and the
  `max_cost_usd` limit. Give one finite number of zero or more for each
  price, including cache rates. Use `NA` for an unknown price. A chat
  model needs both input and output prices for the cost estimate. Give
  both or neither. An embedding model needs only `input_usd`. A price
  you leave out keeps its current value if you change an existing entry.

- reasoning:

  Whether this is a reasoning model. Only a reasoning model is sent a
  reasoning effort (`effort` in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  and
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
  `model.effort` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md));
  for any other model the effort is left out of the request, since such
  a model refuses it.

- supports_temperature:

  Whether the API accepts `temperature` for this model. This flag alone
  decides whether a request carries one: a model registered with
  `supports_temperature = FALSE` is sent none, whatever the call asked
  for. `TRUE` by default, except for a reasoning model: a call giving
  `reasoning = TRUE` and no `supports_temperature` registers `FALSE`,
  since the OpenAI reasoning models refuse a temperature, unless the
  model already is a reasoning model, which keeps the flag it has
  whether or not the limits are given again. Give
  `supports_temperature = TRUE` beside `reasoning = TRUE` for a
  reasoning model that takes one (several served through
  OpenAI-compatible gateways do).

- kind:

  `"chat"` or `"embedding"`.

- dimensions:

  Embedding dimensionality, for `kind = "embedding"`.

- cached_input_usd:

  Price per 1M input tokens the provider served from its prompt cache,
  where that is billed at its own rate. `NA` (the default) prices them
  as other input tokens, which never undercounts.

- cache_write_usd:

  Price per 1M input tokens the provider wrote to its prompt cache,
  where writing is billed at its own rate (Anthropic bills a five-minute
  write at 1.25 times the input price). `NA` (the default) prices them
  at 1.25 times `input_usd`, in the recorded cost and in what a Messages
  client's request is held to a spending limit at. That client warns of
  the assumed rate once per model (class `hr_cache_write_price`).

- effective_window:

  The length in tokens up to which the model was measured to use its
  context well, as
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  measures it; `NA` (the default) when not measured. At most
  `context_window`.

- family:

  The model's family, a lower-case name such as `"openai"` or
  `"anthropic"`: models from one developer share one. A judge from the
  family of the model it grades is warned about (class
  `hr_judge_same_family`), since such judges agree with each other more
  than with people. `NA` (the default) when not known; a family is then
  read from the id's prefix where one is known (`claude` is
  `"anthropic"`, `gpt-`, `o1` and `text-embedding` are `"openai"`,
  `gemini` is `"google"`).

- effort_levels:

  The reasoning efforts the model accepts, such as
  `c("low", "medium", "high")`. A call asking this model for another
  effort stops before it is sent, with class `gr_bad_setting`, rather
  than being refused by the provider. `NA` (the default) when not known:
  any effort is then sent as given.

- thinking_off:

  How the model turns thinking off, for `model.thinking = "off"` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  on the Messages API: `"disabled"` sends
  `thinking = {type: "disabled"}`, `"between_tools"` sends that type,
  and `"none"` means the model cannot turn thinking off, so a run asking
  it to stops before its first request. `NA` (the default) when not
  known, which sends `"disabled"`.

## Value

Invisibly, `id`.

## Details

Give both `context_window` and `max_output` to register a model in full:
every other argument you leave out takes its default. Leave either limit
out to change the model's current entry, built in or registered: the new
entry keeps every value you leave out. That is how you price a built-in
model without restating its limits.

The entry's `as_of`, shown by
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
is the current month. An entry you change without giving new prices
keeps the month of its old ones. If you give only some of its prices,
such as `cached_input_usd` alone, the prices you leave out are as old as
before, so the entry keeps their month too. An alias such as
`"chatgpt-4o-latest"` takes its entry from its target: set the prices on
the target. Once prices are older than
`hr_options("price_max_age_days")` (120 days by default), the first cost
computed from them in a session warns with class `hr_stale_price`.

## See also

[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
to register many models from a file,
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
to see the registry,
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
for lookup and its `certain` flag,
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md),
section "Adding a model or changing one"

Other cost and token functions:
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md),
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
[`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md),
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md),
[`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md),
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)

## Examples

``` r
hr_register_model("my-local-llama", context_window = 32768, max_output = 4096)
hr_model_info("my-local-llama")[c("context_window", "source", "certain")]
#> $context_window
#> [1] 32768
#> 
#> $source
#> [1] "registered"
#> 
#> $certain
#> [1] TRUE
#> 

# Without prices, the cost cap cannot be checked; harnessr says so rather
# than assuming the run is free.
is.na(hr_estimate_cost("my-local-llama", 1000, 500))
#> [1] TRUE

# Price a built-in model and keep its limits. The figures are illustrative:
# use your provider's current prices.
hr_register_model("gpt-4o-mini", input_usd = 0.15, output_usd = 0.60)
hr_model_info("gpt-4o-mini")[c("context_window", "input_usd", "output_usd")]
#> $context_window
#> [1] 128000
#> 
#> $input_usd
#> [1] 0.15
#> 
#> $output_usd
#> [1] 0.6
#> 
```
