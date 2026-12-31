# The cost of a run, priced per step

`hr_trace_cost()` prices each step of a trace at that step's own model
and counts only the calls that went out. A call that an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
or an
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
answered cost nothing, however many tokens its prompt held.

## Usage

``` r
hr_trace_cost(trace)
```

## Arguments

- trace:

  A `gr_trace`.

## Value

A data frame with one row per model: `model`, `calls`, `paid_calls`,
`paid_in`, `paid_out`, `usd`, `paid_reasoning`, `paid_cached_in`.
`sum(x$usd)` is the run's cost. `paid_reasoning` and `paid_cached_in`
are the reasoning and cached input tokens the provider reported among
`paid_out` and `paid_in`; cached input is priced at the model's cached
input rate where
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
gave it one. A model with no registered price contributes `NA`, so a
total never leaves out an unpriced model. The exception is a model whose
every request failed without sending a token (an embeddings request to
an endpoint that has none, say): that cost nothing, priced or not, so it
contributes 0.

Three more columns say where each row's prices came from: `priced`
(whether the model has a price), `as_of` (the month of its prices, `NA`
without one) and `certain` (`FALSE` when the model's registry entry is a
family guess or the default; see
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)).
They describe the registry when you call this, which is also what `usd`
is priced at. Printed, a trace shows the cost with the month of its
prices, and names each model with no price; a total over models of which
some have no price says it covers only the priced ones.

## Details

The token totals of
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
measure how large the prompts and replies were. A fully cached re-run
has the same totals as the run that filled the cache and costs nothing,
so read the bill from this function.

## See also

[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md),
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md),
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "What did it cost?"

## Examples

``` r
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
hr_trace_cost(ans$trace)
#>        model calls paid_calls paid_in paid_out usd paid_reasoning
#> 1 mock-model     1          1     607       13   0              0
#>   paid_cached_in priced   as_of certain
#> 1              0   TRUE 2026-12    TRUE

# Priced by the model each step records: a mock's own model, at no cost.
# A cached re-run costs nothing for a different reason: paid_calls falls
# to zero while calls does not.
cache <- hr_cache(file.path(tempdir(), "harnessr-cost-example"))
again <- answer_document(gr_example(), "What was revenue?", "fast",
                         client = hr_cache_client(cl, cache))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
twice <- answer_document(gr_example(), "What was revenue?", "fast",
                         client = hr_cache_client(cl, cache))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
hr_trace_cost(twice$trace)[c("calls", "paid_calls", "usd")]
#>   calls paid_calls usd
#> 1     1          0   0
```
