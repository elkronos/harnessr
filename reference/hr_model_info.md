# Look up a model's capabilities

Resolution order: user-registered exact id, built-in exact id, alias,
the same three for the id without a gateway's prefix, family regex (on
the id, then on the id without the prefix), then a conservative default.
The returned list always carries `certain`, which is `FALSE` when the
answer came from a regex or the default. Verify such an entry before you
rely on it for cost control.

## Usage

``` r
hr_model_info(model = NULL)
```

## Arguments

- model:

  Model id, or `NULL` (the default) for the session's,
  `hr_options("model")`.

## Value

A named list: `id`, `context_window`, `max_output`, `input_usd`,
`output_usd` and `cached_input_usd` (per 1M tokens, used by
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)),
`reasoning`, `supports_temperature`, `kind`, `dimensions`, `as_of`,
`effective_window` (`NA` unless measured), `certain`, `source`
(`"registered"`, `"builtin"`, `"alias"`, `"pattern:..."` or
`"default"`), and `lookup_id`, the id the entry was found under: `id`
itself, or `id` without a gateway's prefix. The list also has
`cache_write_usd`, `family`, `effort_levels` and `thinking_off`.

The prices are `NA` for a built-in model until you set them with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
or
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
also when `certain` is `TRUE`. A spending limit does not hold for a
model without them.

## Details

A gateway's prefix is what LiteLLM, OpenRouter or a cloud adds to a
provider's id: everything up to the last `/` (`"openai/gpt-5"`,
`"azure/gpt-5"`, `"anthropic/claude-opus-5-5"`), Amazon Bedrock's
`"anthropic."` with or without a region in front (`"us."`, `"eu."`,
`"global."`) and its version suffix (`"-v1:0"`), and Vertex AI's `@`
date. The entry found under the bare id is returned with `id` the id as
given, and `lookup_id` the bare id; the request still sends the id as
given. A built-in entry found this way is `certain`. A registered one is
not, and warns with class `gr_unknown_model`, because a gateway can
charge another price than the one registered for the bare id: register
the gateway's id to be sure.

An alias (`"chatgpt-4o-latest"`, say) takes the entry of the model it
names, a registered override of that model included, and reports the
alias as its `id`. A family-regex match and the default both warn with
class `gr_unknown_model`; under
`hr_options(unknown_model_action = "error")` both stop instead, because
neither id is in the registry.

## See also

[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md),
section "One model: `hr_model_info()`"

Other cost and token functions:
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md),
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
[`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md),
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md),
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md),
[`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md),
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)

## Examples

``` r
hr_model_info("gpt-4o")[c("context_window", "max_output", "certain")]
#> $context_window
#> [1] 128000
#> 
#> $max_output
#> [1] 16384
#> 
#> $certain
#> [1] TRUE
#> 

# A gateway's spelling of a known model finds the model's entry.
hr_model_info("openai/gpt-5")[c("id", "lookup_id", "context_window", "certain")]
#> $id
#> [1] "openai/gpt-5"
#> 
#> $lookup_id
#> [1] "gpt-5"
#> 
#> $context_window
#> [1] 400000
#> 
#> $certain
#> [1] TRUE
#> 

# An unrecognised id warns and falls back to conservative limits.
suppressWarnings(hr_model_info("some-model-from-next-year")$certain)
#> [1] FALSE
```
