# Models, prices and tokens

Before harnessr sends a request, it looks the model up in its registry.
The entry gives the model’s context window and output cap, which size
every prompt, and the prices you set, which turn the tokens a request
used into dollars and let `max_cost_usd` hold. The tokens come from a
token counter, the same one that measures a prompt before it goes out.

harnessr ships no prices. Until you set the ones you pay, a request to a
real chat model has the cost `NA`, and `max_cost_usd` cannot hold it.

Every example runs offline with no API key. The prices in them are
illustrative: use your provider’s current prices, in US dollars per
million tokens.

## Setting up

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
returns the values it replaced, and the last chunk of this guide puts
them back with `hr_options(old)`. Every registration below lasts for the
R session and changes nothing on disk.

## The registry’s entry for a model

[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
lists the registry, one row per model, chat models first:

``` r

m <- hr_models()
nrow(m)
#> [1] 33
table(m$kind)
#> 
#>      chat embedding 
#>        30         3
m[m$id %in% c("gpt-5.6-terra", "gpt-4o", "gpt-4", "text-embedding-3-small"), ]
#>                        id      kind context_window max_output reasoning
#> 15                  gpt-4      chat           8192       8192     FALSE
#> 20                 gpt-4o      chat         128000      16384     FALSE
#> 30          gpt-5.6-terra      chat        1050000     128000      TRUE
#> 32 text-embedding-3-small embedding           8191          0     FALSE
#>    input_usd_per_1m output_usd_per_1m   as_of cached_input_usd_per_1m
#> 15               NA                NA 2026-08                      NA
#> 20               NA                NA 2026-08                      NA
#> 30               NA                NA 2026-08                      NA
#> 32               NA                NA 2026-08                      NA
#>    cache_write_usd_per_1m effective_window family effort_levels thinking_off
#> 15                     NA               NA openai          <NA>         <NA>
#> 20                     NA               NA openai          <NA>         <NA>
#> 30                     NA               NA openai          <NA>         <NA>
#> 32                     NA               NA openai          <NA>         <NA>
```

harnessr ships 33 models, 30 chat models and 3 embedding models, from
OpenAI and Anthropic, read from `inst/extdata/models.csv` when the
package loads. The columns:

- `context_window` is the most tokens the prompt and the reply may have
  together, and `max_output` the most tokens one reply may have.
- `effective_window` is how much of the window the model recalls from.
  It is `NA` until you measure it ([The window a model
  uses](#effective-window)).
- The four price columns are `NA` until you set them.
- `as_of` is the month the limits were last checked. Once you set
  prices, it is the month of the prices.
- `family` names the model’s maker.

The entry also says whether the model is a reasoning model. The table
leaves out `supports_temperature` and `dimensions`, the length of an
embedding model’s vectors;
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
has every field.

gpt-4 lists an output cap equal to its window. A prompt to it still has
room:
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
reserves a quarter of the usable window for the reply, not the whole
cap:

``` r

unlist(hr_budget("gpt-4")[c("context_window", "input", "output")])
#> context_window          input         output 
#>           8192           5529           1843
```

A tenth of the window is left unused, for error in the token count (see
[Counting tokens](#counting-tokens)).

### One model: `hr_model_info()`

[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
returns one model’s entry as a list:

``` r

str(hr_model_info("gpt-5.6-terra"))
#> List of 19
#>  $ context_window      : int 1050000
#>  $ max_output          : int 128000
#>  $ input_usd           : num NA
#>  $ output_usd          : num NA
#>  $ reasoning           : logi TRUE
#>  $ supports_temperature: logi FALSE
#>  $ kind                : chr "chat"
#>  $ dimensions          : int NA
#>  $ certain             : logi TRUE
#>  $ as_of               : chr "2026-08"
#>  $ cached_input_usd    : num NA
#>  $ cache_write_usd     : num NA
#>  $ effective_window    : int NA
#>  $ family              : chr "openai"
#>  $ effort_levels       : chr NA
#>  $ thinking_off        : chr NA
#>  $ id                  : chr "gpt-5.6-terra"
#>  $ source              : chr "builtin"
#>  $ lookup_id           : chr "gpt-5.6-terra"
```

Three fields here change how an
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
request is built. A model with `reasoning = TRUE` has its output cap
raised to at least the `reasoning_floor` option (2,048 tokens) where the
window has room, because its reasoning is billed as output inside the
same cap.

A model with `supports_temperature = FALSE` gets no `temperature`, and
neither does any model under `api = "messages"`; the trace records a
temperature the Messages API was not sent as `unsent_temperature`. A
mock or backend handler is given the temperature an
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
request would carry (the call’s, else `hr_options("temperature")`, and
`NULL` for a model that takes none) and the cap the call asked for, and
passing them on is its business.

`kind` says whether the model answers prompts or returns embeddings.

`family` groups models by maker.
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
reads it, and warns with class `hr_judge_same_family` when a judge is of
the same family as a model it judges
([`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)).

`source` says where the entry came from, and `certain` says whether
harnessr knows the model or guessed. harnessr tries five places in order
and stops at the first that has the id. Between the alias and the
patterns it tries the first three again with the id a gateway’s prefix
removed (see [Gateway ids](#gateway-ids)):

| `source` | where the entry came from | `certain` |
|----|----|----|
| `"registered"` | [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md) or [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md) in this session | `TRUE` |
| `"builtin"` | the shipped file | `TRUE` |
| `"alias"` | a dated or alternative name for a model above, such as `"chatgpt-4o-latest"` for gpt-4o | `TRUE` |
| `"pattern:..."` | a family pattern that matches the id, such as `^gpt-4o` | `FALSE` |
| `"default"` | nothing matched: a 128,000-token window and a 4,096-token output cap | `FALSE` |

A registered entry wins over a built-in one. An alias takes its target’s
entry, a registered one first, and keeps its own name as `id`:

``` r

str(hr_model_info("chatgpt-4o-latest")[c("id", "context_window", "max_output",
                                         "source", "certain")])
#> List of 5
#>  $ id            : chr "chatgpt-4o-latest"
#>  $ context_window: int 128000
#>  $ max_output    : int 16384
#>  $ source        : chr "alias"
#>  $ certain       : logi TRUE
```

An id the registry does not hold gets a guess, with a warning of class
`gr_unknown_model`. A dated gpt-4o name the registry has not heard of
matches the `^gpt-4o` pattern:

``` r

str(hr_model_info("gpt-4o-2027-01-15")[c("context_window", "max_output",
                                         "source", "certain")])
#> Warning in model_unknown(sprintf(paste0("Model '%s' is not in the registry;
#> matched family pattern '%s' ", : Model 'gpt-4o-2027-01-15' is not in the
#> registry; matched family pattern '^gpt-4o' -> 128000-token context, 16384-token
#> output. Verify with hr_model_info('gpt-4o-2027-01-15'), and correct it with
#> hr_register_model() if that is wrong.
#> List of 4
#>  $ context_window: int 128000
#>  $ max_output    : int 16384
#>  $ source        : chr "pattern:^gpt-4o"
#>  $ certain       : logi FALSE
```

An id that matches no pattern gets the default profile:

``` r

str(hr_model_info("acme-chat-7")[c("context_window", "max_output", "source",
                                   "certain")])
#> Warning in model_unknown(sprintf(paste0("Model '%s' is not in the registry.
#> Falling back to a conservative ", : Model 'acme-chat-7' is not in the registry.
#> Falling back to a conservative 128000-token context with a 4096-token output
#> reserve. Register the real limits with hr_register_model('acme-chat-7',
#> context_window = ..., max_output = ...) so budgets and cost estimates are
#> correct.
#> List of 4
#>  $ context_window: int 128000
#>  $ max_output    : int 4096
#>  $ source        : chr "default"
#>  $ certain       : logi FALSE
```

A Claude id harnessr does not list, such as a newer model or a dated id
of an older one (`"claude-opus-4-1-20250805"`), is matched by its
family’s pattern, with a warning that the limits are a guess. The
patterns hold Anthropic’s published limits for each family back to
Claude 3: Opus 4.5, Sonnet 4.5 and Haiku 4.5 have a 64,000-token output
cap, Opus 4.1 and Opus 4 one of 32,000, Claude 3.5 one of 8,192 and
Claude 3 one of 4,096, all with a 200,000-token window. Of these only
Opus 4.5 is a reasoning model, taking the efforts `low`, `medium` and
`high`.

An id that matches none of them gets the smallest cap, 4,096 tokens.
Register a model with its real limits to make them certain.

The `gpt-5-chat` snapshots (`"gpt-5-chat-latest"`,
`"gpt-5.1-chat-latest"`) match a pattern of their own before the
`^gpt-5` one: they are not reasoning models, so they are sent a
temperature and no reasoning effort.

The `gr_unknown_model` warning repeats on every call that names the
model, so a run that uses an unknown id says so for each request. Read
it as “check this before you trust a budget or a cost”: a guessed window
can be far from the real one, and a guessed entry has no price. A typo
shows up the same way, and its guess can look right. `"gpt-5.6-tera"`
matches the `^gpt-5\.6` family and gets gpt-5.6-terra’s window, but no
price you set for gpt-5.6-terra reaches it.

To stop instead of guessing, set `unknown_model_action` to `"error"`. A
lookup of an unknown id then raises an error of class
`gr_unknown_model`, and so does
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
before it sends anything:

``` r

prev <- hr_options(unknown_model_action = "error")
tryCatch(hr_model_info("gpt-5.6-tera"),
         gr_unknown_model = function(e) class(e))
#> [1] "gr_unknown_model" "gr_error"         "error"            "condition"
hr_options(prev)
```

### Gateway ids

A gateway or cloud often adds to a provider’s id: LiteLLM and OpenRouter
put the provider in front (`"openai/gpt-5"`, `"azure/gpt-5"`,
`"anthropic/claude-opus-5-5"`), Amazon Bedrock adds `"anthropic."`,
often with a region in front and a version at the end
(`"us.anthropic.claude-opus-5-5-v1:0"`), and Vertex AI adds a date after
`@`.
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
looks such an id up without those parts. The entry keeps the id as given
in `id`, names the bare id in `lookup_id`, and the request sends the id
as given:

``` r

str(hr_model_info("us.anthropic.claude-opus-5-5")[c("id", "lookup_id",
                                                     "context_window", "source",
                                                     "certain")])
#> List of 5
#>  $ id            : chr "us.anthropic.claude-opus-5-5"
#>  $ lookup_id     : chr "claude-opus-5-5"
#>  $ context_window: int 1000000
#>  $ source        : chr "builtin"
#>  $ certain       : logi TRUE
```

A built-in entry found this way is certain: a gateway serves the model
with its limits. A registered entry is not, and warns with class
`gr_unknown_model`, because a gateway can charge another price than the
one you registered for the bare id. Register the gateway’s id with its
prices to be sure. A bare id the registry does not hold goes on to the
patterns.

### Two limits: `hr_model_limits()`

[`hr_model_limits()`](https://elkronos.github.io/harnessr/reference/hr_model_limits.md)
returns the window and the output cap alone:

``` r

hr_model_limits("gpt-4o")
#> $context_window
#> [1] 128000
#> 
#> $output_tokens
#> [1] 16384
```

The second element is named `output_tokens`, not `max_output` as in
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md).
It goes through the same lookup, so an unknown id warns here too.

### The window a model uses: `hr_probe_window()`

A model can accept a prompt as long as its window and still miss what
sits in the middle of it.
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
measures how much of the window a model recalls from. At each prompt
length it hides an access code at several depths of filler text and asks
for it back. It starts with the shortest length and stops after the
first one that falls short. The effective window is the longest length
up to which every length recalled the codes.

The probe prices itself before it sends anything. It refuses a model
with no price, or an estimate above `max_usd`. For a model registered
with `reasoning = TRUE` the estimate prices each reply at the larger
output cap such a request is sent with
(`hr_options("reasoning_floor")`).

When `max_usd` or a session limit refuses a request part-way, the probe
returns what it measured:

- `stop_reason` is `"budget"` or `"limit"`;
- `refused_at` is the length it interrupted;
- the window is printed as “at least” the longest length that ran in
  full.

This mock stands in for a model that loses track past about 6,000
tokens:

``` r

# Illustrative prices for a stand-in model.
hr_register_model("probe-mock", context_window = 32000, max_output = 1000,
                  input_usd = 0.1, output_usd = 0.4)
forgetful <- hr_mock_client(function(messages, params) {
  if (params$prompt_tokens > 6000) return("I cannot find it.")
  question <- messages[[length(messages)]]$content
  regmatches(question, regexpr("[A-Z]{4}-[0-9]{4}", question))
})
probe <- hr_probe_window(forgetful, "probe-mock", max_usd = 0.05,
                         lengths = c(2000, 4000, 8000, 16000), register = TRUE)
probe
#> <hr_window_probe> probe-mock: effective window 4,000 of 32,000 tokens
#>      2,000 tokens  100% recalled
#>      4,000 tokens  100% recalled
#>      8,000 tokens    0% recalled
#>   Spent 0.0042 US dollars (estimate 0.0101).
hr_model_info("probe-mock")$effective_window
#> [1] 4000
```

`register = TRUE` stores the result in the model’s entry for the
session; put it in a models file to keep it. For a gateway id or an
alias, that is the entry its limits and prices were read from, and
`registered_as` in the result names it.
`hr_options(auto_threshold = "effective_window")` routes a document by
it
([`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md)),
and the coding agent plans its conversation for no more than it
(`context.max_tokens`, under “Context strategies” in
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)).
A real probe sends one request per length and depth, with prompts up to
128,000 tokens by default, so set `max_usd` before you run it.

## Adding a model or changing one

[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
adds an entry or changes one. harnessr uses the figures you give as they
stand and does not check them with the provider.

### A model harnessr does not know

A model behind a company gateway, or a local one, needs both limits.
`reasoning`, `supports_temperature`, `kind` and `dimensions` default to
a chat model that takes a temperature, and `family` to none; with
`reasoning = TRUE`, `supports_temperature` defaults to `FALSE`, so set
it to `TRUE` for a reasoning model that takes one:

``` r

hr_register_model("gateway-chat", context_window = 200000, max_output = 8192)
str(hr_model_info("gateway-chat")[c("context_window", "max_output", "reasoning",
                                    "supports_temperature", "source", "certain")])
#> List of 6
#>  $ context_window      : int 200000
#>  $ max_output          : int 8192
#>  $ reasoning           : logi FALSE
#>  $ supports_temperature: logi TRUE
#>  $ source              : chr "registered"
#>  $ certain             : logi TRUE
```

A reasoning model behind the gateway says so, and an embedding model
gives its kind and dimensions:

``` r

hr_register_model("gateway-reasoner", context_window = 128000, max_output = 16000,
                  reasoning = TRUE, supports_temperature = FALSE)
hr_register_model("gateway-embed", context_window = 8192, max_output = 0,
                  kind = "embedding", dimensions = 1024)
```

harnessr refuses a chat model whose output cap is as large as its
window, because then no room would be left for a prompt:

``` r

tryCatch(hr_register_model("too-small", context_window = 4096, max_output = 4096),
         error = conditionMessage)
#> [1] "`max_output` (4096) must be smaller than `context_window` (4096): a model cannot emit its entire context. Set a smaller `max_output` to leave room for a prompt."
```

### A change to one field of a known model

Leave out either limit, and
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
changes the current entry, built in or registered, keeping every value
you leave out. To hold gpt-4o’s replies to 8,000 tokens:

``` r

hr_register_model("gpt-4o", max_output = 8000)
str(hr_model_info("gpt-4o")[c("context_window", "max_output", "source")])
#> List of 3
#>  $ context_window: int 128000
#>  $ max_output    : int 8000
#>  $ source        : chr "registered"
```

The entry is now registered, and it wins over the built-in one until the
session ends. A model with no entry to change is an error that says what
to give:

``` r

tryCatch(hr_register_model("never-seen", max_output = 8000), error = conditionMessage)
#> [1] "Model 'never-seen' is not in the registry, so it has no limits to keep: give both `context_window` and `max_output` to register it."
```

An alias has no entry of its own, so a change to it is refused with its
target named:

``` r

tryCatch(hr_register_model("chatgpt-4o-latest", input_usd = 2.5, output_usd = 10),
         error = conditionMessage)
#> [1] "'chatgpt-4o-latest' is an alias of 'gpt-4o'; set the prices on 'gpt-4o'. The alias uses the target's entry."
```

## Prices

### No shipped prices

Providers change prices more often than harnessr is released. A price
list in the package would be wrong for most of its life, and a wrong
price moves the point where `max_cost_usd` stops a run. A missing price
makes the cost `NA`, which you notice. A wrong price gives a figure that
looks right, which you do not. harnessr therefore ships limits, which
change rarely, and you set the prices you pay.

### Setting one model’s prices

`input_usd` and `output_usd` are US dollars per million tokens. For a
known model, the prices are all you give:

``` r

# Illustrative figures: use your provider's current prices.
hr_register_model("gpt-4o-mini", input_usd = 0.15, output_usd = 0.60)
str(hr_model_info("gpt-4o-mini")[c("context_window", "max_output", "input_usd",
                                   "output_usd", "as_of", "source")])
#> List of 6
#>  $ context_window: int 128000
#>  $ max_output    : int 16384
#>  $ input_usd     : num 0.15
#>  $ output_usd    : num 0.6
#>  $ as_of         : chr "2026-12"
#>  $ source        : chr "registered"
```

The model keeps its limits, and the entry is stamped with the current
month. Four rules hold for every price:

- A chat model needs both prices, or neither. Half a price is an error,
  because a cost with half its price missing cannot be estimated. An
  embedding model needs only `input_usd`, since it returns no output
  tokens.
- Set `cached_input_usd` for input read from the provider’s prompt cache
  and `cache_write_usd` for input written to it. A missing cached rate
  defaults to the ordinary input price, and a missing write rate to 1.25
  times it, the rate of the five-minute cache. With
  `prompt_cache = "1h"` in
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
  set `cache_write_usd` to the one-hour rate, 2 times the input price. A
  lower or missing rate makes the recorded cost too low, and harnessr
  warns with class `hr_cache_write_price`. Before a request, the
  governor uses the highest of the three rates for the whole prompt. The
  trace uses each rate for the tokens the provider reports in that
  category.
- A local model costs nothing: give it `input_usd = 0` and
  `output_usd = 0`. Its cost is then 0, not `NA`, and the spending limit
  counts it at zero with no warning.
- If you change a priced entry, a price you leave out keeps its value.
  If the change sets only some of the prices, the entry keeps the older
  month, because the prices you left out are as old as before.

``` r

tryCatch(hr_register_model("gpt-4.1-mini", input_usd = 0.40), error = conditionMessage)
#> [1] "Model 'gpt-4.1-mini' has `input_usd` but no `output_usd`. Give both prices (USD per 1M tokens), or neither to register it unpriced, in which case harnessr reports the cost as unknown rather than guessing."
hr_register_model("local-llama", context_window = 32768, max_output = 4096,
                  input_usd = 0, output_usd = 0)
# Illustrative figure.
hr_register_model("gateway-embed", input_usd = 0.05)
```

harnessr knows the current Claude models: their limits, their family,
the reasoning efforts each takes and how each turns thinking off. It
ships no prices for them either. One you reach with
`hr_client(api = "messages")` needs all four, since that API reads from
and writes to the prompt cache on every request:

``` r

hr_model_info("claude-opus-5-5")[c("context_window", "max_output", "effort_levels",
                                   "thinking_off")]
#> $context_window
#> [1] 1000000
#> 
#> $max_output
#> [1] 128000
#> 
#> $effort_levels
#> [1] "low|medium|high|xhigh|max"
#> 
#> $thinking_off
#> [1] "none"
# Illustrative figures: use your provider's current prices.
hr_register_model("claude-opus-5-5", input_usd = 4, output_usd = 20,
                  cached_input_usd = 0.20, cache_write_usd = 5)
```

### Efforts and thinking per model

Two fields say what a reasoning model accepts. `effort_levels` lists the
reasoning efforts it takes: a call asking it for another stops before it
is sent, with class `gr_bad_setting`, so a typo or a level from another
provider costs nothing. Blank means harnessr does not know, and any
effort is sent as given; that is the case for the built-in OpenAI
models. `thinking_off` says how the model turns thinking off for
`model.thinking = "off"` in
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md):
`"disabled"`, `"between_tools"`, or `"none"` for a model that cannot,
where a run asking for it stops before its first request.

Only a model whose entry says `reasoning = TRUE` is sent an effort. A
model the registry knows to be a non-reasoning one is never sent it,
without a word. A model it only guessed at is not sent it either, and
the first such call for each model warns with class `hr_effort_unsent`,
naming the registration that fixes it:

``` r

hr_register_model("my-reasoner", context_window = 128000, max_output = 16000,
                  reasoning = TRUE, effort_levels = c("low", "medium", "high"),
                  thinking_off = "disabled")
hr_models()[hr_models()$id == "my-reasoner", c("id", "reasoning", "effort_levels",
                                               "thinking_off")]
#>             id reasoning   effort_levels thinking_off
#> 35 my-reasoner      TRUE low|medium|high     disabled
```

### Setting many prices from a file: `hr_load_models()`

[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
reads a CSV file with a header row and registers each row as
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
would. `id` is the only column every file needs, and a blank cell, or
`NA`, means the value is not given:

| column | what it holds |
|----|----|
| `id` | the model id, exactly as the API expects it; each id once |
| `input_usd`, `output_usd` | price per million tokens, in USD; both for a chat model, or neither |
| `cached_input_usd` | price per million input tokens served from the provider’s prompt cache |
| `cache_write_usd` | price per million input tokens written to the provider’s prompt cache |
| `as_of` | the month you checked the prices, as `YYYY-MM`; blank stamps the current month, and a later month is an error |
| `context_window`, `max_output` | limits in tokens; both for a model harnessr does not know |
| `reasoning`, `supports_temperature` | `TRUE` or `FALSE` |
| `kind` | `chat` or `embedding` |
| `dimensions` | how many dimensions an embedding model’s vectors have |
| `effective_window` | the tokens of the window the model recalls from, no more than `context_window` |
| `family` | the model’s maker, one lower-case name |
| `effort_levels` | the reasoning efforts the model takes, joined by a bar, such as `low|medium|high` |
| `thinking_off` | how the model turns thinking off: `disabled`, `between_tools` or `none` |

[`?hr_load_models`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
documents the format in full. A row that leaves a limit blank changes
the model’s current entry, as
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
does without one. A row that gives both limits registers the model in
full. This file prices two built-in chat models, with a cached input
rate for one, and adds a gateway model with its limits:

``` r

prices <- file.path(tempdir(), "models-guide-prices.csv")
# Illustrative figures: use your provider's current prices.
writeLines(c(
  "id,input_usd,output_usd,cached_input_usd,context_window,max_output,as_of",
  "gpt-4o,2.50,10.00,1.25,,,",
  "gpt-5.6-terra,2,12,,,,",
  "partner-model,3,15,,200000,8192,2026-10"
), prices)
loaded <- hr_load_models(prices)
loaded
#> [1] "gpt-4o"        "gpt-5.6-terra" "partner-model"
m <- hr_models()
m[m$id %in% loaded, c("id", "context_window", "max_output", "input_usd_per_1m",
                      "output_usd_per_1m", "cached_input_usd_per_1m", "as_of")]
#>               id context_window max_output input_usd_per_1m output_usd_per_1m
#> 22        gpt-4o         128000       8000              2.5                10
#> 32 gpt-5.6-terra        1050000     128000              2.0                12
#> 36 partner-model         200000       8192              3.0                15
#>    cached_input_usd_per_1m   as_of
#> 22                    1.25 2026-12
#> 32                      NA 2026-12
#> 36                      NA 2026-10
```

[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
returns, invisibly, the ids it registered, in file order. gpt-4o kept
the 8,000-token output cap set earlier, because its row left the limits
blank. `subset(hr_models(), !is.na(input_usd_per_1m))` lists every model
with a price. Check the ids against the ones your runs name: a price set
under a misspelt id prices nothing.

harnessr checks the whole file before it registers anything. A file it
cannot use stops with an error of class `hr_bad_models_file` that names
the row and column at fault, with row 1 the first row after the header.
The registry is left as it was:

``` r

bad <- file.path(tempdir(), "models-guide-bad.csv")
writeLines(c("id,input_usd,output_usd", "gpt-4.1,2,8", "gpt-4.1-mini,two,1.6"), bad)
err <- tryCatch(hr_load_models(bad), hr_bad_models_file = function(e) e)
conditionMessage(err)
#> [1] "Models file '/tmp/RtmpvYw6ch/models-guide-bad.csv', row 2, column 'input_usd': 'two' is not a price; give USD per 1M tokens as a number of 0 or more, such as 2.5."
c(row = err$row, column = err$column)
#>         row      column 
#>         "2" "input_usd"
is.na(hr_model_info("gpt-4.1")$input_usd)
#> [1] TRUE
```

gpt-4.1, on the good first row, has no price: nothing in the file was
registered. Loading a file again changes the entries of the models it
names as
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
does, and leaves the others as they are: a value a row leaves blank
keeps its current value. Removing a cached rate from the file therefore
does not remove it from the registry; register the model in full, with
both limits, or start a new session.

### Keeping your prices current

A registration lasts for the R session. One file of prices per project
keeps every session and script on the same prices and puts a date on
each:

1.  Keep `prices.csv` beside your scripts, under version control, with
    an `as_of` column holding the month you checked each row.
2.  Load it at the top of each script, or in the project’s `.Rprofile`,
    before anything reports a cost.
3.  After your provider changes a price, or once the stale warning
    (below) appears, look up the current prices, change the row and its
    `as_of`, and load the file again.

``` r

harnessr::hr_load_models("prices.csv")
```

The file’s commit history records when each price changed, and the
`as_of` column of a cost report says which month’s prices the cost used.

## Reading a cost estimate: `hr_estimate_cost()`

[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
turns token counts into dollars at the model’s prices:

``` r

hr_estimate_cost("gpt-4o", input_tokens = 120000, output_tokens = 4000)
#> [1] 0.34
```

That is 120,000 input tokens at 2.50 US dollars per million plus 4,000
output tokens at 10. Vectors of counts are summed, so one call prices a
whole run of requests:

``` r

hr_estimate_cost("gpt-4o", input_tokens = c(60000, 60000), output_tokens = c(2000, 2000))
#> [1] 0.34
```

`cached_input_tokens` says how many of the input tokens the provider
served from its prompt cache. gpt-4o has a cached rate here, so 100,000
of the 120,000 are charged at 1.25 US dollars per million:

``` r

hr_estimate_cost("gpt-4o", 120000, 4000, cached_input_tokens = 100000)
#> [1] 0.215
```

A model with no cached rate charges them as other input.

`cache_write_tokens` says how many of the input tokens were written to
the cache. Here 100,000 were read from it, 15,000 written to it, and the
other 5,000 sent plain:

``` r

# Illustrative prices for a stand-in model.
hr_register_model("claude-example", context_window = 200000, max_output = 4096,
                  input_usd = 3, output_usd = 15, cached_input_usd = 0.30,
                  cache_write_usd = 3.75)
hr_estimate_cost("claude-example", 120000, 4000, cached_input_tokens = 100000,
                 cache_write_tokens = 15000)
#> [1] 0.16125
```

That is 100,000 tokens at 0.30 US dollars per million, 15,000 at 3.75,
5,000 at 3 and 4,000 output tokens at 15. The estimate is `NA`, never 0,
when the model has no price, when a token count is `NA`, or when a chat
model has no output price and the call has output tokens. A local model
at zero prices costs 0:

``` r

hr_estimate_cost("gpt-4.1", 120000, 4000)
#> [1] NA
hr_estimate_cost("gpt-4o", NA, 4000)
#> [1] NA
hr_estimate_cost("local-llama", 120000, 4000)
#> [1] 0
hr_estimate_cost("gateway-embed", 1e6)
#> [1] 0.05
```

These estimates take the cached tokens you give them. For a run you have
already recorded,
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
replays its requests against a prompt cache and prices each one with the
same four rates, without calling a model: “What did it cost?” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).

`detail = TRUE` returns a data frame that also says where the figure’s
prices came from: `priced` (whether the model has a price), `as_of` (the
month of the price) and `certain` (`FALSE` when the entry was guessed
from a pattern or the default):

``` r

hr_estimate_cost("gpt-4o", 120000, 4000, detail = TRUE)
#>    model  usd priced   as_of certain
#> 1 gpt-4o 0.34   TRUE 2026-12    TRUE
hr_estimate_cost("acme-chat-7", 120000, 4000, detail = TRUE)
#> Warning in model_unknown(sprintf(paste0("Model '%s' is not in the registry.
#> Falling back to a conservative ", : Model 'acme-chat-7' is not in the registry.
#> Falling back to a conservative 128000-token context with a 4096-token output
#> reserve. Register the real limits with hr_register_model('acme-chat-7',
#> context_window = ..., max_output = ...) so budgets and cost estimates are
#> correct.
#>         model usd priced as_of certain
#> 1 acme-chat-7  NA  FALSE  <NA>   FALSE
```

The second call warned that `acme-chat-7` is not in the registry, and
its row says why the figure is missing: no price, and an entry that is a
guess. Every report of a cost in dollars, such as
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
carries the same `priced`, `as_of` and `certain` columns, as “What a
document run records” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
shows for a document run. The figure is an estimate: it uses the token
counts you give and the prices you set, and it does not know about a
provider’s discounts, minimum charges or taxes.

### The cost of a file

To price one file, cut it into chunks and give their tokens to
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md).
With the default way of cutting this sends nothing. Here the reply may
have 1,000 tokens:

``` r

chunks <- gr_segment(gr_ingest(gr_example()))
hr_estimate_cost("gpt-4o", gr_chunk_stats(chunks)$total_tokens, 1000)
#> [1] 0.0113075
```

That covers the text of the file sent once. A reader’s own instructions
come on top, and some readers send the text in several requests. For a
folder,
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
counts every file and adds up the same kind of figure (“Before reading a
whole folder” in
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)).

## A model with no price

A request to a chat model with no price is sent. The first request to
each such model in a session warns with class `hr_unpriced_model`,
because `max_cost_usd` cannot hold a cost it cannot compute. The mock
client is exempt, so this example uses
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md),
which wraps an R function as a client that counts as paying:

``` r

hr_register_model("unpriced-model", context_window = 128000, max_output = 4096)
backend <- hr_backend_client(function(messages, params) "Revenue was 45.2 million dollars.")

tr <- hr_trace()
res <- hr_call(backend, "What was revenue?", model = "unpriced-model", trace = tr)
#> Warning: Model 'unpriced-model' has no price set, so the $5 spending limit
#> (max_cost_usd) does not cover its requests: they are sent, and the trace
#> records their cost as NA. Set its prices with hr_register_model(input_usd =,
#> output_usd =) or hr_load_models(). Token and call limits still apply.
#> hr_options(allow_unpriced = FALSE) refuses such requests instead. Shown once
#> per model per session.
res <- hr_call(backend, "What was revenue?", model = "unpriced-model", trace = tr)
hr_trace_cost(tr)[, c("model", "calls", "paid_in", "paid_out", "usd", "priced")]
#>            model calls paid_in paid_out usd priced
#> 1 unpriced-model     2      14       26  NA  FALSE
```

The two requests gave one warning. The trace counts their tokens and
records their cost as `NA`. `max_calls` and `max_tokens_total` still
hold such requests, and then `max_tokens_total` is the limit that bounds
what a run spends.

`allow_unpriced = FALSE` refuses them instead.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
then sends nothing and returns a failed result whose `refusal` is a
condition of class `hr_unpriced_model`:

``` r

prev <- hr_options(allow_unpriced = FALSE)
res <- hr_call(backend, "What was revenue?", model = "unpriced-model",
               trace = hr_trace())
res$refused
#> [1] TRUE
class(res$refusal)
#> [1] "hr_unpriced_model" "hr_budget_refused" "condition"
hr_options(prev)
```

[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
with `allow_unpriced = FALSE` does the same for one run. Under either,
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
stops before its first request, with an error of the same class.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
and replays are never refused or warned about for this, and neither is
an embedding model with no price.

An
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
is priced as the model its ellmer object was built with, whatever a
recipe names, so set the price of that model. One built on a model with
no price runs outside the spending limit. “Clients” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
registers a hosted model at its prices and a local one at zero.

## Stale prices

The prices you set go out of date too. A cost computed from prices older
than `price_max_age_days` (120 days by default) warns with class
`hr_stale_price`, once per model per session. The age counts from the
first day of the `as_of` month. A file whose prices were checked in
January 2025 shows it:

``` r

old_prices <- file.path(tempdir(), "models-guide-old.csv")
# Illustrative figures.
writeLines(c("id,input_usd,output_usd,as_of", "gpt-4.1,2,8,2025-01"), old_prices)
hr_load_models(old_prices)
hr_estimate_cost("gpt-4.1", 120000, 4000)
#> Warning: The prices of model 'gpt-4.1' are as of 2025-01, 729 days ago, more
#> than the 120 days of hr_options(price_max_age_days =). Check your provider's
#> current prices and set them with hr_register_model(input_usd =, output_usd =)
#> or hr_load_models(). Shown once per model per session.
#> [1] 0.272
hr_estimate_cost("gpt-4.1", 120000, 4000)
#> [1] 0.272
```

harnessr still returns the figure, and the second estimate does not warn
again. To clear the warning, check your provider’s current prices and
set every price the entry has again, `cached_input_usd` and
`cache_write_usd` included when it has them:
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
then stamps the current month, and so does a row of
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
with a blank `as_of`. A change that leaves one of the entry’s prices out
keeps the older month, and the warning stays, even when the row gives a
newer `as_of`. A model with no price is never stale, and its `as_of`,
the month its limits were checked, does not count.

## Counting tokens

harnessr counts tokens in three places: to size a prompt before it is
sent, to cut text to a number of tokens, and to fill in a usage figure
the provider did not report. All three use
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md):

``` r

txt <- c(prose = "The quick brown fox jumps over the lazy dog.",
         table = "| 2024 | 45.2 | 38.1 |",
         japanese = "東京は日本の首都です。",
         long_word = "pneumonoultramicroscopicsilicovolcanoconiosis",
         blank = "")
hr_count_tokens(txt)
#> [1] 13 18 16 17  0
```

It returns one whole number per string, with blank and `NA` strings at
0.

### Accuracy of the default count

[`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md)
names the counter in use:

``` r

hr_tokenizer()
#> [1] "heuristic"
```

The default, `"heuristic"`, needs nothing installed. It does not
tokenize: it estimates, and it is built to come out high, because a
count that comes out low lets a prompt past the window and the provider
rejects the request after it has been paid for.

It charges an ordinary English word at least one token, a dense string
(an id, a number, code) one token per 1.3 characters, each character
outside ASCII, such as Japanese or Cyrillic, 1.15 tokens, and an emoji
6.5. For tables, digit lists and short lines it also counts the pieces a
byte-pair tokenizer splits text into first (digit groups, punctuation
runs, line breaks) and keeps the larger figure, line by line. Each
string that is not blank then gets 3 more tokens for the framing a chat
message carries.

Measured against OpenAI’s `cl100k_base` and `o200k_base` encodings, it
comes in at or above the real count on tables, digit lists,
tab-separated text and short punctuated lines. Rare long words are where
it can fall short: on a table of medical terms it came in about a tenth
under. The `safety_margin` option, a tenth of the window by default, is
the room
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
leaves for that error. That default and `reasoning_floor` (2,048 tokens,
above) are provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

The two other built-in counters are cruder. `"words"` counts words, and
`"chars"` divides the characters by 4:

``` r

prev_tok <- hr_tokenizer()
counts <- sapply(c("heuristic", "words", "chars"), function(t) {
  hr_set_tokenizer(t)
  hr_count_tokens(txt[1:4])
})
rownames(counts) <- names(txt)[1:4]
counts
#>           heuristic words chars
#> prose            13     9    11
#> table            18     7     6
#> japanese         16     1     3
#> long_word        17     1    12
hr_set_tokenizer(prev_tok)
```

Both count below the heuristic on every row, and `"chars"` counts 11
Japanese characters as 3 tokens. A low count is the direction that
overruns a window, so keep the heuristic unless you have a counter that
matches your model.

### Plugging in a real tokenizer

`hr_set_tokenizer("tiktoken")` switches to OpenAI’s tokenizer, through
the reticulate package and Python’s `tiktoken`:

``` r

hr_set_tokenizer("tiktoken")
hr_count_tokens("The quick brown fox jumps over the lazy dog.", model = "gpt-4o")
```

Given a `model` that `tiktoken` knows, it counts in that model’s
encoding. Without one, which is how harnessr’s own budgets call it, it
counts in both encodings current OpenAI models use (`cl100k_base` and
`o200k_base`) and keeps the larger. For a model from another provider
the count is an estimate with none of the heuristic’s padding. Without
reticulate or `tiktoken`, `hr_set_tokenizer("tiktoken")` stops with an
error and the tokenizer stays as it was, because a silent fallback would
change every budget unannounced.

For any other model, register a counter of your own: a function that
takes a character vector and returns one count per element. A provider’s
tokenizer wrapped in R goes here. This one stands in for it with a rule
of thumb of 3 characters per token:

``` r

hr_set_tokenizer("three_chars", function(x) ceiling(nchar(x) / 3))
hr_tokenizer()
#> [1] "three_chars"
hr_count_tokens(txt)
#> [1] 15  8  4 15  0
```

[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)
registers the function under the name and makes it the active counter;
from then on, `hr_set_tokenizer("three_chars")` switches back to it by
name. The counter gets the text alone, not the model. A count must be a
whole number from 0 up: harnessr rounds a fraction up, and stops with an
error of class `hr_tokenizer_failed` on a count that is negative, not a
number, or `NA` for text that is not blank, since a count read as 0
would pass every budget check. It also stops if the function returns the
wrong number of counts. A counter you register is copied to the workers
of a parallel run, with the models you registered.

Switch back to the counter in use before, the default heuristic, for the
rest of the guide:

``` r

hr_set_tokenizer(prev_tok)
hr_tokenizer()
#> [1] "heuristic"
```

### Places a count shows up

A result’s `usage` says where its token counts came from. A backend that
returns plain text reports none, so harnessr counted the prompt and the
reply itself:

``` r

res <- hr_call(backend, "What was revenue?", model = "gpt-4o-mini")
str(res$usage)
#> List of 3
#>  $ input     : int 7
#>  $ output    : int 13
#>  $ provenance: chr "estimated"
```

`provenance` is `"reported"` when the provider gave the figures,
`"counted"` when harnessr counted them with `tiktoken`, and
`"estimated"` with any other counter, such as the heuristic that counted
the prompt here as 7 tokens and the reply as 13. A crude counter can
undercount a request’s cost, so check an estimated usage against the
provider’s bill on a real run.

## Where the layers build on this

The segmenters size chunks with
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md),
the readers fit each prompt to the model’s window from
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md),
and every cost the document layer reports comes from these prices.
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
shows the costs a whole document run reports.

The coding agent reads the same entry. It plans its conversation for the
model’s `context_window` less its `max_output`, for no more than its
`effective_window` when the entry has one, and for no more than
`context.max_tokens`. Its cap in US dollars, `budget.max_usd`, counts
with these prices, so
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses a real model with no price under that cap, with class
`ag_unsafe`, unless you pass `allow_uncapped = TRUE`
([`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)).

## Next

- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  the calls these limits and prices apply to, and the trace that records
  their tokens and cost.
- [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md):
  the budgets these limits set, and how a prompt is cut to fit them.
- [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md):
  the reasoning effort sent to the models that reason.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  spending limits, the governor, caching and replay.
- [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md):
  every setting with its default.

## Appendix: choosing the settings

Four options decide how the registry and the counter behave. The
defaults of `allow_unpriced` and `price_max_age_days` are provisional;
see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

### Unknown models: `unknown_model_action`

**What it controls.** A lookup’s action if the registry does not hold
the id: `"warn"` (the default) guesses from a family pattern or the
default profile and warns with class `gr_unknown_model`; `"error"` stops
with an error of that class, so no request goes out with guessed limits.

**Signs it needs changing.** A `gr_unknown_model` warning in a run you
meant to send to a known model is a typo or a new model. On a scheduled
or unattended run, set `"error"`, since nobody reads the warning before
the run spends.

**Where the default came from.** `"warn"` lets a first run with a new
model work.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` declares no evidence for it.

**How to test it.** Look up every id a script uses under `"error"`
before the run:

``` r

prev <- hr_options(unknown_model_action = "error")
ids <- c("gpt-4o", "chatgpt-4o-latest", "gpt-5.6-tera")
vapply(ids, function(id) {
  tryCatch(hr_model_info(id)$source, gr_unknown_model = function(e) "unknown")
}, "")
#>            gpt-4o chatgpt-4o-latest      gpt-5.6-tera 
#>      "registered"           "alias"         "unknown"
hr_options(prev)
```

### Models with no price: `allow_unpriced`

**What it controls.** Whether a request to a chat model with no price is
sent while `max_cost_usd` is set. `TRUE`, the default, sends it, records
its cost as `NA` and warns once per model with class
`hr_unpriced_model`. `FALSE` refuses it with a condition of that class.

**Signs it needs changing.** An `hr_unpriced_model` warning, or `NA` in
the `usd` column of
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
on a run whose cost has to stay under a limit. Set the model’s prices;
set `allow_unpriced = FALSE` when a run must never spend outside the
limit.

**Where the default came from.** harnessr ships no prices, so `FALSE`
would refuse every request to a built-in model until you set its prices.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` lists it as untested.

**How to test it.** Check which models a run names have a price before
you send anything:

``` r

run_models <- c("gpt-4o", "gpt-4o-mini", "unpriced-model")
do.call(rbind, lapply(run_models, hr_estimate_cost, input_tokens = 0, detail = TRUE))
#>            model usd priced   as_of certain
#> 1         gpt-4o   0   TRUE 2026-12    TRUE
#> 2    gpt-4o-mini   0   TRUE 2026-12    TRUE
#> 3 unpriced-model  NA  FALSE    <NA>    TRUE
```

### The oldest price allowed: `price_max_age_days`

**What it controls.** The age in days, counted from the first day of a
price’s `as_of` month, past which a cost computed from the price warns
with class `hr_stale_price`. `NULL` turns the warning off. The warning
changes no figure and stops nothing.

**Signs it needs changing.** A stale warning on prices you checked
recently means the `as_of` in your file is behind; update it rather than
the option. Raise the limit for a provider whose prices you know have
not moved, such as a contract price.

**Where the default came from.** 120 days, about four months, so prices
set once are checked again a few times a year.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` lists it as untested.

**How to test it.**
[`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
shows the month of every price, and the age in days follows from it:

``` r

m <- hr_models()
p <- m[!is.na(m$input_usd_per_1m), c("id", "as_of")]
p$age_days <- as.numeric(Sys.Date() - as.Date(paste0(p$as_of, "-01")))
p
#>                 id   as_of age_days
#> 1   claude-example 2026-12       30
#> 11 claude-opus-5-5 2026-12       30
#> 20         gpt-4.1 2025-01      729
#> 23          gpt-4o 2026-12       30
#> 24     gpt-4o-mini 2026-12       30
#> 33   gpt-5.6-terra 2026-12       30
#> 34     local-llama 2026-12       30
#> 35      mock-model 2026-12       30
#> 37   partner-model 2026-10       91
#> 38      probe-mock 2026-12       30
#> 40   gateway-embed 2026-12       30
#> 41      mock-embed 2026-12       30
```

To see the option at work, load a price checked in January 2025 for a
model no estimate has used yet, and estimate its cost under a higher
limit and then under the default:

``` r

contract <- file.path(tempdir(), "models-guide-contract.csv")
# Illustrative figures.
writeLines(c("id,context_window,max_output,input_usd,output_usd,as_of",
             "contract-model,128000,4096,1,4,2025-01"), contract)
hr_load_models(contract)
prev_age <- hr_options(price_max_age_days = 3650)
hr_estimate_cost("contract-model", 100000, 2000)
#> [1] 0.108
hr_options(prev_age)
hr_estimate_cost("contract-model", 100000, 2000)
#> Warning: The prices of model 'contract-model' are as of 2025-01, 729 days ago,
#> more than the 120 days of hr_options(price_max_age_days =). Check your
#> provider's current prices and set them with hr_register_model(input_usd =,
#> output_usd =) or hr_load_models(). Shown once per model per session.
#> [1] 0.108
```

Under a limit of 3650 days the price is not stale and the first estimate
gives no warning. Back at 120 days, the second warns. The figure is the
same both times. `hr_options(price_max_age_days = NULL)` turns the check
off.

### The token counter: `tokenizer`

**What it controls.** The counter
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
uses, and so every budget, every cut to a number of tokens and every
usage figure the provider did not report. Set it with
[`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md),
which checks the name and, for `"tiktoken"`, that Python’s package is
there.

**Signs it needs changing.** A provider error that a prompt was too long
means the counter came in under. Usage marked `"estimated"` that differs
much from the provider’s bill is the other sign. With OpenAI models and
Python at hand, `"tiktoken"` gives exact counts.

**Where the default came from.** The heuristic needs nothing installed
and is built to come out high; its calibration is described above.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` declares no evidence for it.

**How to test it.** Count a sample of your own text with each counter
you consider, and compare the counts with the prompt tokens your
provider reports for the same text:

``` r

sample_text <- c("Net revenue rose 12% to 45.2 million US dollars in fiscal 2024.",
                 "| segment | 2023 | 2024 |\n| retail | 38.1 | 45.2 |")
sapply(c("heuristic", "words", "chars"), function(t) {
  hr_set_tokenizer(t)
  hr_count_tokens(sample_text)
})
#>      heuristic words chars
#> [1,]        25    12    16
#> [2,]        27    14    13
hr_set_tokenizer(prev_tok)
```

The heuristic counts both texts highest, 25 and 27, since it is built to
come out high; `"words"` and `"chars"` give 12 to 16. Keep the counter
whose figures sit closest above your provider’s reported prompt tokens.

With a price set,
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
holds a run to a limit in dollars.
