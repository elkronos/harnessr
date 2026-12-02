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
  headers = NULL
)
```

## Arguments

- model:

  Default chat model id.

- api:

  `"responses"` (default) or `"chat"`.

- api_key:

  Optional key; resolved lazily at call time if omitted.

- base_url:

  API base, for proxies and compatible endpoints.

- embedding_model:

  Default embedding model id.

- max_retries, retry_pause_base:

  Retry policy for transient failures.

- timeout:

  Per-request timeout in seconds.

- extra_body:

  Named list merged into every request body. A reasoning effort set here
  (`list(reasoning = list(effort = "low"))`) is the client's default;
  the `effort` setting of
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  replaces it for the calls it covers.

- headers:

  Named character vector of extra HTTP headers, for endpoints that do
  not authenticate with a bearer token. Defaults to the `api_headers`
  option. `NA` as a value suppresses a header, which is how you drop the
  automatic `Authorization`.

## Value

An object of class `gr_client`: a list of the settings above.
Constructing one makes no request and does not require a key; the key is
resolved at call time by
[`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md).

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
for key resolution,
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
for the defaults,
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
for what a call returns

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
cl <- hr_client(model = "gpt-5.6-terra")
hr_call(cl, list(list(role = "user", content = "Say hi.")), max_output = 20)
} # }
```
