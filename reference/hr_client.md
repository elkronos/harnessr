# Construct a model client

Each client is a value you pass to
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
so a Shiny app can serve two users with two keys in one R process.
`Sys.setenv(OPENAI_API_KEY = ...)` sets the key for the whole process,
so one user's requests would be billed to the other user's key.

## Usage

``` r
hr_client(
  model = NULL,
  api = NULL,
  api_key = NULL,
  base_url = NULL,
  embedding_model = NULL,
  max_retries = NULL,
  retry_pause_base = NULL,
  timeout = NULL,
  extra_body = list(),
  headers = NULL,
  prompt_cache = c("5m", "1h", "none"),
  cache_marks = c("both", "prefix")
)
```

## Arguments

- model:

  Default chat model id. Left out, it is the `model` option, which
  starts as an OpenAI model: with `api = "messages"` name a Claude model
  here or in each call. A request for a model of the other provider is
  refused before it is sent.

- api:

  `"responses"` (default), `"chat"`, or `"messages"` for Anthropic's
  Messages API (see the section below).

- api_key:

  Optional key; resolved lazily at call time if omitted. An empty string
  is no key and is not replaced by the option or the environment
  variable: the run stops with a `gr_auth_error`, unless `headers`
  carries the credential.

- base_url:

  API base, for proxies and compatible endpoints.

- embedding_model:

  Default embedding model id.

- max_retries, retry_pause_base:

  How many times to try a transient failure again (0 to 10), and the
  base of the pause between tries in seconds (0 to 60). The longest
  pause doubles with each try, up to 60 seconds, and each pause is a
  random time between half of it and all of it. A wait the server asks
  for replaces the pause. `NULL` takes
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md):
  4 and 2 unless you changed them. A value outside the range is moved to
  its nearest end without a warning.

- timeout:

  Seconds one request may take, 1 to 3600. `NULL` takes
  `hr_options("request_timeout")`, 120 unless you changed it. A value
  outside the range is moved to its nearest end without a warning.

- extra_body:

  Named list merged into every request body: an object is merged field
  by field, the entries of an array (such as `tools`) are added after
  those the request already has, and any other value replaces the one
  there. An array is a list without names, a vector of any length but
  one, a vector in [`I()`](https://rdrr.io/r/base/AsIs.html), or the
  rows of a matrix or a data frame, so `stop = c("X", "Y")` is added to
  and `stop = "X"` replaces. A field given twice is refused. A reasoning
  effort set here (`list(reasoning = list(effort = "low"))`) is the
  client's default; the `effort` setting of
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  replaces it for the calls it covers. Extra fields cannot replace or
  remove the selected model. Use the client's `model` argument or pass
  `model` to
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md).
  If you override the output limit, the final request must contain one
  positive whole number in the field for that API. Chat accepts either
  `max_tokens` or `max_completion_tokens`. Responses uses
  `max_output_tokens` and Messages uses `max_tokens`. The governor
  checks the final limit.

- headers:

  Named character vector of extra HTTP headers, for endpoints that do
  not authenticate with a bearer token. Defaults to the `api_headers`
  option. `NA` as a value suppresses a header, which is how you drop the
  automatic `Authorization`.

- prompt_cache:

  For `api = "messages"`: how long the provider keeps the prompt cache,
  `"5m"` (default), `"1h"`, or `"none"` to mark nothing. Ignored by the
  other APIs, whose providers cache without being asked.

- cache_marks:

  For `api = "messages"`: `"both"` (default) asks the cache to hold the
  tools and system prompt and the conversation so far; `"prefix"` the
  tools and system prompt alone, for requests whose conversation does
  not come back.

## Value

An object of class `gr_client`: a list of the settings above.
Constructing one makes no request and does not require a key. harnessr
looks the key up when it sends a request: `api_key`, then the
`harnessr.api_key` option, then `OPENAI_API_KEY`, or `ANTHROPIC_API_KEY`
for `api = "messages"`.

## Details

**One provider's key never goes to another.** With no `base_url`, a
Claude model needs `api = "messages"`, and an OpenAI model one of the
other two. A client whose `model` and `api` disagree is refused with
class `hr_provider_mismatch`. A client with its own `base_url` (a
gateway), or a session whose `api_base` option names one, is not
checked.

## Anthropic's Messages API

`api = "messages"` sends requests to Anthropic's own API
(`https://api.anthropic.com/v1/messages` unless `base_url` says
otherwise), with the key in `x-api-key` (from `api_key`, the
`harnessr.api_key` option or `ANTHROPIC_API_KEY`) and the API version in
`anthropic-version`. Use it for Claude, rather than Anthropic's
OpenAI-compatible endpoint, because only this API caches prompts: each
request marks the end of its system prompt and tools and the end of its
conversation, so a request that repeats an earlier one's beginning pays
a tenth of the input price or less for it. In a coding agent, where
every step resends the whole conversation, that is most of the cost. The
tokens read from and written to the cache are reported in each step's
usage and priced with `cached_input_usd` and `cache_write_usd`
([`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)).
Without a `cache_write_usd` the tokens written are priced at 1.25 times
the input price, the five-minute rate, and the first request that writes
some warns (class `hr_cache_write_price`). Register the rate of a
one-hour cache, which is higher. An account whose key is not tied to a
workspace also needs `headers = c("anthropic-workspace-id" = ...)`. The
API version used refuses `temperature`, so none is sent.

## Endpoints behind a company gateway

`base_url` alone is enough when the gateway uses the OpenAI request
shape and takes `Authorization: Bearer`. Most corporate gateways need
more, and `headers` supplies it: Azure OpenAI authenticates with
`api-key`, API Management adds a subscription key, and many gateways
require a cost-centre or correlation id.

Two rules apply. A header you name replaces the automatic
`Authorization` rather than joining it, matched without regard to case;
and naming any header at all makes the API key optional, because
harnessr cannot tell which of your headers is the credential. A gateway
with its own scheme therefore needs no `OPENAI_API_KEY`:

    hr_client(
      base_url = "https://gateway.example.com/openai/v1", api = "chat",
      headers  = c("api-key" = Sys.getenv("GATEWAY_KEY"), Authorization = NA))

Headers carry credentials and routing metadata, so harnessr leaves them
out of the
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
key, as it leaves out `api_key`. A rotating bearer or a per-request
correlation id would otherwise make every cache lookup miss. If a header
changes *which* model answers, give that client its own `base_url` or
`model` so the cache can tell them apart.

A redirect to another host is not followed, since the request would take
its key header and its text there: the call fails and names the address.
A 307 or 308 within the same scheme, host and port is followed, and so
is one from `http` to `https` on the same host.

## See also

[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
to use it,
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
to work offline,
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
to make repeat calls free,
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
to re-run a recorded run,
[`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md)
to look up an OpenAI-style key,
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
for the defaults,
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
for what a call returns,
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "An HTTP provider: `hr_client()`"

## Examples

``` r
# Two clients with two keys in one R process, as a Shiny app serving two
# users needs.
a <- hr_client(model = "gpt-4o",  api_key = "sk-user-a")
b <- hr_client(model = "gpt-4.1", api_key = "sk-user-b", timeout = 30)
vapply(list(a = a, b = b), function(cl) cl$model, character(1))
#>         a         b 
#>  "gpt-4o" "gpt-4.1" 

# The model's context window and output cap.
unlist(hr_model_info(a$model)[c("context_window", "max_output")])
#> context_window     max_output 
#>         128000          16384 

# A mock client needs no key.
hr_call(hr_mock_client(function(m, p) "hi there"), "hello")$text
#> [1] "hi there"

if (FALSE) { # \dontrun{
# Not run: it calls a paid API and needs a key.
cl <- hr_client(model = "gpt-5.6-terra")
hr_call(cl, list(list(role = "user", content = "Say hi.")), max_output = 20)
} # }
```
