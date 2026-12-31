# List every known model

List every known model

## Usage

``` r
hr_models()
```

## Value

A data frame with `id`, `kind`, `context_window`, `max_output`,
`reasoning`, `input_usd_per_1m`, `output_usd_per_1m`, `as_of`,
`cached_input_usd_per_1m`, `cache_write_usd_per_1m`, `effective_window`
(`NA` unless measured with
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)),
`family`, `effort_levels` and `thinking_off` (see
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)).
Built-in models have no prices, so their price columns are `NA` until
you set them. `as_of` is the month a built-in model's limits were last
checked, or the month a registered entry was recorded; check an entry
with an old date against the provider's figures.

## See also

[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md),
section "The registry's entry for a model"

Other cost and token functions:
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md),
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
[`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md),
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md),
[`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md),
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)

## Examples

``` r
subset(hr_models(), kind == "chat")[, c("id", "context_window", "as_of")]
#>                   id context_window   as_of
#> 1     claude-fable-5        1000000 2026-11
#> 2   claude-fable-5-1        1000000 2026-11
#> 3   claude-fable-5-2        1000000 2026-11
#> 4   claude-haiku-4-5         200000 2026-11
#> 5   claude-haiku-5-5        1000000 2026-11
#> 6    claude-opus-4-6        1000000 2026-11
#> 7    claude-opus-4-7        1000000 2026-11
#> 8    claude-opus-4-8        1000000 2026-11
#> 9      claude-opus-5        1000000 2026-11
#> 10   claude-opus-5-5        1000000 2026-11
#> 11 claude-sonnet-4-6        1000000 2026-11
#> 12   claude-sonnet-5        1000000 2026-11
#> 13 claude-sonnet-5-5        1000000 2026-11
#> 14     gpt-3.5-turbo          16385 2026-08
#> 15             gpt-4           8192 2026-08
#> 16       gpt-4-turbo         128000 2026-08
#> 17           gpt-4.1        1047576 2026-08
#> 18      gpt-4.1-mini        1047576 2026-08
#> 19      gpt-4.1-nano        1047576 2026-08
#> 20            gpt-4o         128000 2026-12
#> 21       gpt-4o-mini         128000 2026-12
#> 22             gpt-5         400000 2026-08
#> 23        gpt-5-mini         400000 2026-08
#> 24        gpt-5-nano         400000 2026-08
#> 25           gpt-5.4         400000 2026-08
#> 26      gpt-5.4-mini         400000 2026-08
#> 27           gpt-5.5         400000 2026-08
#> 28      gpt-5.6-luna        1050000 2026-08
#> 29       gpt-5.6-sol        1050000 2026-08
#> 30     gpt-5.6-terra        1050000 2026-08
#> 31        mock-model         128000 2026-12
#> 32        my-backend           8000 2026-12
#> 33   my-priced-model         128000 2026-12
#> 34       priced-mock         128000 2026-12
```
