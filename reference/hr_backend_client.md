# Use any function as the model transport

Wraps an arbitrary R function as a client. `handler` receives
`(messages, params)` and returns a string or a
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md);
everything else the package does (context budgeting, cost and call caps,
provenance, the run trace,
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md),
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md))
works as it does for the built-in HTTP client.

## Usage

``` r
hr_backend_client(
  handler,
  embed = NULL,
  model = "backend-model",
  embedding_model = "backend-embed",
  id = NULL,
  max_retries = 0L,
  timeout = NULL
)
```

## Arguments

- handler:

  Function of `(messages, params)`. `messages` is a list of
  `list(role=, content=)` with roles `"system"`, `"developer"`, `"user"`
  or `"assistant"`. `params` carries `model`, `max_output`,
  `temperature`, `schema`, `schema_name` and `prompt_tokens`, and
  `effort` when the call has a reasoning effort to send (see `effort` in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md));
  passing it on is the handler's business. Return a single string, or a
  [gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
  for full control over token usage and failure reporting.

- embed:

  Optional function of `(texts, params)` returning a numeric matrix with
  one row per input. Without it, readers that embed (`retrieve`, and the
  `semantic` segmenter) fall back to hashed lexical vectors and warn.

- model, embedding_model:

  Model ids reported to the rest of the package. If `model` is not in
  the model registry you will get the usual unknown-model warning and a
  conservative context window. Under the default spending limit
  (`hr_options(max_cost_usd =)`), a call to a `model` with no registered
  price is sent with a warning that the limit does not cover it, and its
  cost is recorded as `NA`. Register the model with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
  giving `input_usd` and `output_usd` as well as its limits, so the
  limit counts it. The context window you register is what sizes your
  chunks.

- id:

  Stable identity for this backend, used by
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  and by
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)'s
  `store`.

  For
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  a cache key can be built from the API shape, base URL and model,
  because those completely describe what will answer: two clients with
  the same three give the same answers today and next month, which is
  what makes a cache safe to keep on disk. A backend has none of that
  (every one of them is `api = "backend"`, `base_url = "backend://"`),
  and the answer comes from an R closure, whose behaviour this package
  cannot inspect.

  The default is therefore a fresh id per client object, which is safe:
  two different handlers can never trade answers. It is also
  session-scoped, so a later session will not reuse the cache or store.
  Pass a stable `id` to get cross-session reuse. Pass one only when the
  handler answers the same way every time: a stable `id` asserts that it
  does. Hashing the closure would not do: two handlers can share a body
  and differ in what they captured.

- max_retries, timeout:

  Recorded on the client for completeness. Retrying is the backend's
  business: this package does not retry a handler, because it cannot
  know whether the failure was transient.

## Value

An object of class `gr_backend_client`, usable anywhere a
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
is, with `$calls()` recording every request made through it.

## Details

Use it to reach a provider this package does not speak to, a company
proxy, a local model, or another R package's client.
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
is this function with an `ellmer` chat object plugged in.

## Failures come back as results

A handler that raises is caught and reported as a failed
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md),
the same as an HTTP error, so one bad chunk does not abort a run. A
handler that returns `""`, or a successful
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
with no text and no tool calls, is treated as an empty completion, which
this package reports as `ok = FALSE` rather than passing `""` downstream
as evidence.

## See also

[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md),
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md),
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "A function of your own: `hr_backend_client()`"

## Examples

``` r
# Register the model first: its limits size the calls, and a price (zero
# here) lets the default spending limit count them.
hr_register_model("my-backend", context_window = 8000, max_output = 1000,
                  input_usd = 0, output_usd = 0)

# Any function will do. This one is deterministic so the example is too.
cl <- hr_backend_client(function(messages, params) {
  user <- Filter(function(m) m$role == "user", messages)
  sprintf("I was asked %d thing(s) with a %d-token cap.",
          length(user), params$max_output)
}, model = "my-backend")

hr_call(cl, "What was revenue?", max_output = 128L)$text
#> [1] "I was asked 1 thing(s) with a 128-token cap."

# Tracing and cost accounting work on it as on any client.
tr <- hr_trace()
invisible(hr_call(cl, "again", trace = tr))
hr_trace_summary(tr)[c("calls", "tokens_in", "tokens_out")]
#>   calls tokens_in tokens_out
#> 1     1         5         24
```
