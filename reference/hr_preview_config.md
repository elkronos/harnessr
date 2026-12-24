# Inspect a fixed actor and the limits on a fresh run

Read the effective values of a configuration without choosing a profile,
opening files, running a tool or calling a client. This supports a fixed
actor and the built-in `clear_tool_outputs` context strategy. The
session can restrict the model and output, even when the run sets all
five budget limits. The governor checks the output of each assembled
request. A smaller session ceiling does not resize the request. A
reasoning model is sent at least `hr_options("reasoning_floor")` output
tokens, so `sent_output` can be above `initial_output`. The ceiling is
checked against what is sent.

## Usage

``` r
hr_preview_config(config, model = NULL)
```

## Arguments

- config:

  A trusted
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  with all caps on, the controller off, the quality objective and
  automatic thinking settings.

- model:

  Optional actor override. Otherwise set `model.actor`.

## Value

A list with the configuration hash, actor settings, limits from
[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md),
the session model decision and output ceiling, and the amounts held for
a closing request. The model ID is visible. This checks declarations
only. It makes no reservation or admission decision. The actual prompt
may leave less room for a reply.

## See also

[`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md)

## Examples

``` r
client <- hr_mock_client()
settings <- hr_preview_config(hr_config("automated"), model = "mock-model")
settings$limits
#> $max_steps
#> [1] 100
#> 
#> $max_calls
#> [1] 120
#> 
#> $max_tokens_total
#> [1] 2e+06
#> 
#> $max_cost_usd
#> [1] 3
#> 
#> $max_wall_clock_s
#> [1] 1800
#> 
```
