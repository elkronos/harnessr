# Call a model

Sends one request to a model and returns its reply. `hr_call()` checks
the request against the run's spending and call limits first. A paid API
bills each request sent.

## Usage

``` r
hr_call(
  client,
  messages,
  model = NULL,
  max_output = NULL,
  temperature = NULL,
  schema = NULL,
  schema_name = "result",
  trace = NULL,
  label = "call",
  ...,
  effort = NULL,
  draw_index = 0L,
  closing = FALSE,
  tools = NULL
)
```

## Arguments

- client:

  A `gr_client`.

- messages:

  A list of `list(role=, content=)` items, or a single string, which is
  wrapped as one user message. `role` may be `"system"`, `"developer"`,
  `"user"` or `"assistant"`.

- model:

  Overrides the client default.

- max_output:

  Maximum completion tokens. Clamped to the model's limit and to what
  the context window leaves after the prompt. A value that is not a
  single number (`NA`, text) warns and uses the model's limit, as `NULL`
  does. For a reasoning model (see
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md))
  the cap an API request carries also bounds the model's hidden
  reasoning, so a small cap is sent as at least 2048 tokens (within the
  model's limit and the context window); otherwise the reasoning can use
  all of it and the reply come back empty. The API then no longer holds
  the reply to the smaller cap, and the provider bills the extra tokens
  if the model uses them.

- temperature:

  Sampling temperature, or `NULL` (the default) for
  `hr_options("temperature")`. `hr_call()` drops it for a model
  registered with `supports_temperature = FALSE` (see
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)):
  that flag alone decides, so a reasoning model registered with
  `supports_temperature = TRUE` is sent the temperature. A temperature
  given here and dropped for that reason is warned about once per model
  in a session (class `hr_temperature_dropped`); the session default is
  dropped without a warning. On the Messages API (`api = "messages"` in
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)),
  which takes none, the trace records it as `unsent_temperature` in the
  step's `params`, and `params_sent` has no temperature. An
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md),
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  or
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  handler finds in `params$temperature` the temperature an HTTP request
  would carry, so `NULL` when it would carry none. On the Messages API
  the temperature is left out of the
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  key, so requests that differ only by it share an entry; the
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  key keeps it.

- schema:

  Optional JSON Schema (as a list) requesting structured output.

- schema_name:

  Name for the schema.

- trace:

  Optional `gr_trace` to record this call into. The limits of a run
  (`max_calls`, `max_cost_usd` and the others, see
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md))
  are counted over the calls of one trace. With `NULL`, the default,
  each call is checked by itself, so a loop of calls has no total limit:
  make one
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  before the loop and pass it to every call.

- label:

  Short label for the trace entry.

- ...:

  Extra top-level body fields, each given once. They are merged into the
  request as the client's `extra_body` is (see
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)):
  the entries of an array are added after those there, whether you write
  it as `list("X")`, `c("X", "Y")` or `I("X")`, and one bare value
  replaces.

- effort:

  Reasoning effort for this call, or `NULL` (the default) to send none.
  One string, or a character vector named by label prefix, resolved
  against `label` as
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  describes. Sent only when `model` is a reasoning model (see
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)),
  as `reasoning = {effort}` on the Responses API, `reasoning_effort` on
  Chat Completions and `output_config = {effort}` on the Messages API;
  an
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  or
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  handler finds it in `params$effort`. Must be named in full, since it
  follows `...`. It may also be an
  [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  policy, which sends the call at its base effort, or raised when a
  trigger fired in the stage before this call's; the trace carries the
  policy's state, so pass `trace` as well.

- draw_index:

  Which draw of a sampled request this is: 0 (the default) for an
  ordinary call, or 1, 2, ... for repeated draws of the same request.
  Above 0 it is part of the
  [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
  key, so N identical calls with draw indexes 1 to N are N cached
  replies rather than one reply N times, and an
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  answers draw k with the k-th recorded reply to the request. An
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  or
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  handler finds it in `params$draw_index`, and the trace records it in
  the step's `params`; at 0 neither carries it, so an unsampled call is
  unchanged. Must be named in full, since it follows `...`.

- closing:

  `TRUE` for a run's closing request, such as the final answer after
  rounds of reading, which may spend the calls and dollars a governor
  holds back with `reserve_calls` and `reserve_usd` (see
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)).
  `FALSE` (the default) for any other request, which is refused once it
  would reach into them. The request, the trace and the cache and replay
  keys stay as they are. Must be named in full, since it follows `...`.

- tools:

  Tools the model may ask to call: a list of
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  definitions, or one. `NULL` (the default) offers none, and the request
  and its keys are what they were before tools existed. A model that
  asks for tools returns them in the result's `tool_calls`, each with
  `id`, `name` and `arguments` (the JSON text it wrote). `hr_call()`
  does not run them;
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  does, for tools made with
  [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md).
  To answer yourself, send the conversation back with the assistant
  message carrying `tool_calls` and one message per call with role
  `"tool"`, its `tool_call_id` and the result as `content`. When the
  result also has `thinking` (a Messages API reply from a model that
  reasoned first), copy it unchanged to the assistant message, or the
  model loses that reasoning. Drop it from every message after one you
  edit. A client that cannot send tools refuses such a request with an
  error of class `hr_tools_unsupported`. Must be named in full, since it
  follows `...`.

## Value

A
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md).
**Never** `NULL`; `$text` is always a single string, `""` on failure. A
successful HTTP call that returned no text (a refusal, a content filter)
is reported as `ok = FALSE`, so an empty completion is never passed
downstream as evidence. `$cached` is `TRUE` when the response came from
an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
or an
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
instead of the network. A reply cut off at the output cap keeps
`ok = TRUE`, since its text is what the model wrote, but always carries
`finish_reason = "length"`, whatever the provider called it
(`"max_tokens"`, `"MAX_TOKENS"`, a Responses API status of
`"incomplete"`). A reply the provider ended early for another reason (a
content filter, an error part way, a turn it paused) is `ok = TRUE` too
and keeps the provider's `finish_reason`, with a warning of class
`hr_reply_incomplete` once for each model and reason in a session. Both
carry `incomplete = TRUE`: check for it wherever a complete reply
matters. Such a reply is not written to an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md).
`$served_model`, `$response_id` and `$fingerprint` are what the provider
said about its reply (`NA` where it said nothing; `$model` stays the
model asked for), and `$attempts` is how many requests were sent for it,
retries included, 0 for a reply from a cache or a recording. From
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
`$maybe_billed_attempts` is how many of those requests ended in a
transport error after the request may have reached the provider (a
timeout, a dropped connection), and so may have been billed with no
usage reported. `$usage$input` holds one prompt, counted locally, for
each of them that no reported usage stands for, so a spending limit sees
them; the usage is then marked counted or estimated. `hr_call()` does
not send a request that would pass one of the run's limits (see
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)).
It signals a condition of class `hr_budget_refused` and returns
`ok = FALSE`, `$refused = TRUE`, an `$error` naming the limit and the
condition in `$refusal`. The trace gets no step for it.

A request the provider refuses because its prompt is longer than the
model's context window (a 400, 413 or 422 whose error body says so in
one of the phrasings providers use, such as `context_length_exceeded`,
"maximum context length" or "prompt is too long") comes back as a failed
result with the same error text and
`$error_class = "hr_context_overflow"`, and `$overflow` holds
`estimate_tokens`, the local count of the prompt, `context_window`, the
window registered for the model, and the HTTP `status`. The trace step
records the same in its `overflow` field, and a condition of class
`hr_context_overflow` is signalled. `hr_call()` names a refusal the same
way when it arrives as an error from
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
or
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
whose message carries httr2's "HTTP 400" or "HTTP 413" and one of those
phrasings. A 400 with any other body is left as it was.
`hr_options(on_overflow =)` can retry such a request once with a smaller
prompt your own function makes; see
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).
A replay retries a recorded refusal only where the recorded run did.

## See also

[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md),
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md),
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md),
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "A first call"

## Examples

``` r
cl <- hr_mock_client(function(messages, params) "The answer is 42.")
res <- hr_call(cl, "What is the answer?")
c(ok = res$ok, text = res$text)
#>                  ok                text 
#>              "TRUE" "The answer is 42." 

# A failed call still returns a usable object.
bad <- hr_call(hr_mock_client(function(m, p) stop("network down")), "hi")
c(ok = bad$ok, text = sprintf("<%s>", bad$text), error = bad$error)
#>             ok           text          error 
#>        "FALSE"           "<>" "network down" 

# A reasoning effort reaches a reasoning model, and the handler sees it.
seen <- hr_mock_client(function(m, p) {
  paste("effort:", if (is.null(p$effort)) "none" else p$effort)
})
hr_call(seen, "hi", model = "gpt-5.6-luna", effort = "low")$text
#> [1] "effort: low"
hr_call(seen, "hi", model = "gpt-4o", effort = "low")$text   # not a reasoning model
#> [1] "effort: none"

# Draws of one request, each cached under its own key.
n <- 0
sampler <- hr_mock_client(function(m, p) { n <<- n + 1; paste("draw", n) })
sampler <- hr_cache_client(sampler, hr_cache(file.path(tempdir(), "harnessr-draws")))
vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")
#> [1] "draw 1" "draw 2" "draw 3"
vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")  # cached
#> [1] "draw 1" "draw 2" "draw 3"
```
