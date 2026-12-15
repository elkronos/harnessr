# Measure a model's effective context window

Asks the model, at each length in `lengths` (tokens) and each depth in
`depths`, to recall an access code placed at that depth of filler text,
and finds the longest length up to which every shorter length also
recalled at least `threshold` of the codes. That is the effective
window. Lengths run shortest first, and the probe stops after the first
length that falls short, so a model that degrades early costs little.

## Usage

``` r
hr_probe_window(
  client,
  model,
  max_usd,
  lengths = NULL,
  depths = c(0.1, 0.5, 0.9),
  threshold = 1,
  register = FALSE
)

# S3 method for class 'hr_window_probe'
print(x, ...)
```

## Arguments

- client:

  The client to ask.

- model:

  The model, which must be in the registry with prices.

- max_usd:

  The most the probe may spend, in US dollars. Required.

- lengths:

  Prompt lengths in tokens; by default 8k, 16k, 32k, 64k and 128k, those
  that fit the model's window with room for the reply.

- depths:

  Where the fact goes, as shares of the prompt.

- threshold:

  The share of depths a length must recall to count.

- register:

  Whether to store the result in the model's entry.

- x:

  An `hr_window_probe`.

- ...:

  Ignored.

## Value

An object of class `hr_window_probe`, a list with `model`,
`context_window` (nominal), `effective_window` (`NA` when the shortest
length already fell short; when no length fell short, the longest one
tried, a lower bound), `results` (one row per request: `length`,
`depth`, `correct`, `prompt_tokens`, `ok`), `estimate_usd`, `spent_usd`
and `stopped_at` (the first length that fell short, or `NA`).

## Details

Before any request, the probe estimates its cost (every length and
depth, the prompt at its full length and a short reply) with
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md).
A model with no price is refused (class `hr_probe_unpriced`), and so is
an estimate above `max_usd` (class `hr_probe_over_budget`, with the
estimate in the message). Every request is also held to `max_usd` by a
governor. A request that fails (a refused key, a bad request) stops the
probe with an error of class `hr_probe_failed`, since a failure says
nothing about recall.

With `register = TRUE` the effective window is stored in the model's
registry entry
([`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
with `effective_window`), where
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
and
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
report it for this session. Save it in a models file
([`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md))
to keep it.

## See also

[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)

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
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md),
[`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md),
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)

## Examples

``` r
hr_register_model("probe-demo", context_window = 64000, max_output = 1000,
                  input_usd = 1, output_usd = 2)
# A stand-in model that reads only the first 20,000 characters.
cl <- hr_mock_client(function(messages, params) {
  seen <- substr(messages[[1]]$content, 1, 20000)
  q <- regmatches(seen, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", seen))
  if (length(q)) sub(".* is ", "", q) else "I do not know."
})
p <- hr_probe_window(cl, "probe-demo", max_usd = 1, lengths = c(2000, 4000, 8000, 16000))
p
#> <hr_window_probe> probe-demo: effective window 4,000 of 64,000 tokens
#>      2,000 tokens  100% recalled
#>      4,000 tokens  100% recalled
#>      8,000 tokens   67% recalled
#>   Spent 0.0328 US dollars (estimate 0.0953).
```
