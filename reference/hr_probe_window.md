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
  that fit the model's window with room for the reply. Lengths you give
  that do not fit are left out with a warning of class
  `hr_probe_lengths_skipped` that names them.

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
length already fell short, or when a limit refused a request before any
length ran in full; when no length fell short, the longest one that ran
in full, a lower bound; lowered to the provider's own count of those
prompts when that is smaller), `results` (one row per request: `length`,
`depth`, `correct` (`NA` for a request a limit refused),
`prompt_tokens`, the count of the text sent, `input_tokens`, the
provider's count or `NA` when it reported none, and `ok`),
`estimate_usd`, `spent_usd`, `stopped_at` (the first length that fell
short, or `NA`), `stop_reason` (`"recall"` when a length fell short,
`"budget"` when the spending limit refused a request, `"limit"` when
another limit of the governor did, `"complete"` when every length that
fits the model's window ran), `refused_at` (the length at which a limit
refused a request, or `NA`), `refused_by` (the limit that refused it, as
the governor names it: `"cost"` for the spending limit, or `"model"`,
`"tokens"`, `"output"`, `"calls"`; `NA` when no request was refused),
`refusal` (the governor's message for that request, or `NA`) and
`registered_as` (the id of the registry entry the effective window was
stored in, or `NA` when it was not stored).

## Details

Each prompt is built to its length as
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
counts the text that is sent: never shorter than the length, and at most
one filler sentence longer. That count is the `prompt_tokens` column. A
provider counts with its own tokenizer, and where it reports the input
of a request the figure is kept in `input_tokens`; when it counted fewer
tokens than the length, the effective window is that lower figure, so
the window reported is never above what the model was shown; the printed
result then carries a line naming the provider's count and the length it
was counted at, since the figure in its first line is none of the
lengths listed. With a tokenizer that counts less than one token per
filler sentence no prompt of a set length can be built, and the probe
stops with an error of class `hr_probe_unsized`.

Before any request, the probe estimates its cost: every length and
depth, each prompt priced as the governor prices its request, and a
short reply. That is the count of the text that will be sent, with
message framing and `hr_options("safety_margin")` on top. Each prompt
uses the highest registered rate for ordinary input, cache reads or
cache writes. The estimate is the sum, so it is an upper bound and never
below what the governor holds any request to; the money spent is usually
less. The reply is priced at the output cap a request can be billed up
to: 32 tokens, or for a model registered with `reasoning = TRUE` the
larger cap such a request is sent with (`hr_options("reasoning_floor")`,
2048 unless set, within the model's output limit), which is also what
the governor counts. A model with no price is refused (class
`hr_probe_unpriced`), and so is an estimate above `max_usd`, less any
session `reserve_usd` (class `hr_probe_over_budget`, with the estimate
in the message). Every request is also held to `max_usd` by a governor.
A request that fails (a refused key, a bad request) stops the probe with
an error of class `hr_probe_failed`, since a failure says nothing about
recall.

The estimate is not a promise: a provider that counts more tokens than
the local tokenizer can still bring a request up against `max_usd`. The
governor then refuses that request (the `hr_budget_refused` condition is
signalled, as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
signals it) and the probe ends there and returns what it measured. A
refusal says nothing about recall, so the length it interrupted is not
scored: `stop_reason` is `"budget"`, `refused_at` is that length,
`stopped_at` stays `NA`, and the effective window is the longest length
that ran in full, a lower bound.

The governor is made with
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
so besides `max_usd` it holds the limits set for the session with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md):
`allowed_models`, `max_tokens_total`, `max_output_tokens`,
`reserve_calls` and `reserve_usd`. When one of those refuses a request
the probe ends in the same way, with `stop_reason` `"limit"` in place of
`"budget"`: `refused_by` names the limit as the governor names it
(`"model"`, `"tokens"`, `"output"`, `"calls"`), `refusal` holds the
governor's message, and the printed result gives both and does not
advise raising `max_usd`, which was not the cause. A session
`reserve_usd` is held back from `max_usd`; a refusal it causes is a
spending refusal, `"budget"`.

With `register = TRUE` the effective window is stored in the model's
registry entry
([`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
with `effective_window`), where
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
and
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
report it for this session. Save it in a models file
([`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md))
to keep it. The entry is the one the model's limits and prices were read
from: for a gateway's spelling of a registered model
(`"openrouter/my-model"` with `"my-model"` registered) that is the entry
of the bare id, and for an alias the entry of the model it names.
`registered_as` in the result is the id of that entry, and the printed
result names it when it is not `model`. A model with no entry that can
take the figure is refused before any request (class `gr_bad_setting`).
Should storing fail after the requests, the probe warns (class
`hr_probe_not_registered`) and still returns what it measured.

## See also

[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md),
section "The window a model uses: `hr_probe_window()`"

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
#>   Spent 0.0422 US dollars (estimate 0.0999).
```
