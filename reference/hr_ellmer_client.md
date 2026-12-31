# Read documents through an ellmer chat

Uses an `ellmer` `Chat` object as the transport, so every provider
ellmer supports (Anthropic, Google, Bedrock, Azure, Ollama, Hugging
Face, and the rest) becomes available to every reading strategy here,
with this package's context budgeting, spending limits, traces, caching
and replay unchanged.

## Usage

``` r
hr_ellmer_client(chat, embed = NULL, model = NULL)
```

## Arguments

- chat:

  An ellmer `Chat`, e.g. from
  [`ellmer::chat_anthropic()`](https://ellmer.tidyverse.org/reference/chat_anthropic.html)
  or
  [`ellmer::chat_ollama()`](https://ellmer.tidyverse.org/reference/chat_ollama.html).

- embed:

  Optional function of `(texts, params)` returning one row per input,
  for example a thin wrapper around `ragnar::embed_ollama()`. Without
  it, `retrieve` and the `semantic` segmenter fall back to lexical
  vectors and warn.

- model:

  Model id reported to this package. Defaults to the chat's own model.
  Register it with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  if it is not already known. The registered context window sizes your
  chunks, so a wrong value changes how the document is cut.

## Value

An
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md).

## Details

ellmer is a suggested dependency: this function is the only thing in the
package that needs it. It needs ellmer 0.4.0 or later.

harnessr maintains the adapter on a best-effort basis. ellmer's API
still changes between releases, and the adapter reads parts of it that
are not promised to stay (the slots of its model and turn objects,
`Chat$new()`). A weekly check runs the adapter's tests against ellmer's
development version, but a new ellmer release can still break it before
a harnessr release catches up. The built-in
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
does not depend on ellmer.

## Requirements on the chat

The adapter calls `$chat()`, `$chat_structured()`, `$clone()`,
`$set_turns()` and `$set_system_prompt()`, and refuses a chat missing
any of them (`gr_bad_backend`). Every schema-bearing call (each `rerank`
score and each `iterative` round) uses `$chat_structured()`, so the
adapter checks for it at construction; a chat without it would otherwise
fail mid-run. The adapter needs the last two because this package puts
its instructions in the system prompt and clears turns so that one
chunk's call cannot leak into the next. A chat that dropped either would
answer without those instructions, and nothing in the result would show
it.

## Settings and the ellmer chat

`temperature` belongs to the chat object: ellmer fixes sampling
parameters when the chat is constructed, so a `temperature` in a
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
or an
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
or set with `hr_options(temperature =)`, cannot be honoured per-call;
the adapter ignores it and warns once (`gr_ellmer_temperature`). A model
that takes no temperature (see
[`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md))
is given none, so it is not warned about. Build a second chat if you
need a second temperature.

Reasoning effort is the same. An `effort` in a
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
or given to
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
or
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
is not sent through an ellmer chat; it is warned about once
(`gr_effort_unsupported`) and the chat's own setting applies. Each trace
step keeps the effort its call asked for as `params$unsent_effort`, not
`params$effort`, so the `effort` column of `as.data.frame(trace)` and
[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
do not count it as sent. Like every client, the adapter receives an
effort only for a model the registry lists as a reasoning model, so for
any other model it has nothing to warn about.

The output cap does carry over, with ellmer 0.5.0 or later: each call
runs on a chat rebuilt from yours (same provider, settings, system
prompt and tools) with `max_tokens` set to that call's cap, as the
built-in client sends it. Callbacks registered with
`$on_request_start()` and the like are not carried onto that copy. With
an older ellmer, or a chat that is not ellmer's, the chat's own limit
applies and this is warned about once (`gr_ellmer_max_output`). Either
way the provider's stop reason is reported, so a reply cut off at the
limit comes back with `finish_reason = "length"`. For a schema-bearing
call it also comes back failed (`ok = FALSE`), because ellmer raises an
error for a truncated structured reply and keeps none of it.

A JSON schema ellmer cannot express is sent as an instruction in the
prompt instead of as structured output, and warned about once
(`gr_ellmer_schema`). Every schema this package sends converts. A limit
an ellmer type has no place for (`minimum`, `maxItems`, `pattern`, an
`enum` of numbers) goes into the field's description, where the model
reads it and the provider does not enforce it.

Each call is independent. An ellmer chat accumulates turns, and this
package issues many unrelated calls per run, so every call runs against
a fresh deep clone with its turns cleared. The adapter never mutates
your chat object, and no conversation history leaks from one chunk's
call into the next.

The history a call does carry, from
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
or an
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
whose messages include an assistant reply, is set on that clone as
earlier turns, each with its role, and the last user message is what is
asked. A conversation that ends with an assistant message has nothing to
ask, so it is sent as one user message and warned about once
(`gr_ellmer_roles`). harnessr 0.8.0 and earlier sent every conversation
that way, and a reply cached or recorded then is still found: clear the
cache to ask again.

For
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
and
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)'s
`store`, the client's identity covers the provider, endpoint, model, the
chat's [`params()`](https://ellmer.tidyverse.org/reference/params.html)
and `api_args`, and its system prompt, so two chats that differ in any
of them never share answers. A chat whose settings cannot be read gets
an identity that lasts only for the session.

## Tools

An ellmer chat runs the tools registered on it by itself, inside its own
loop, where no limit, policy or sandbox of this package can see them. So
a request with `tools`, or with tool messages, is refused before
anything is sent, with an error of class `hr_tools_unsupported`; use
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
for tool calls, which returns them unrun. Tools you register on the chat
yourself are carried onto each call's copy as before, and ellmer runs
them.

## See also

[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md),
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
section "Any provider ellmer supports: `hr_ellmer_client()`"

## Examples

``` r
if (FALSE) { # \dontrun{
# Not run: it calls a paid API, and a local model server.
library(ellmer)

# Any provider ellmer speaks to, with any reading strategy here. The chat
# is billed as its own model, which needs a registered price for a
# spending limit to hold; use your provider's current prices.
hr_register_model("claude-sonnet-4-5", context_window = 200000, max_output = 64000,
                  input_usd = 3, output_usd = 15)
cl <- hr_ellmer_client(chat_anthropic(model = "claude-sonnet-4-5"))
ans <- answer_document("report.pdf", "What was revenue?", "thorough", client = cl)

# A local model through Ollama has no price; register it at zero so
# the spending limit counts it without a warning.
hr_register_model("llama3.1", context_window = 128000, max_output = 4096,
                  input_usd = 0, output_usd = 0)
local <- hr_ellmer_client(chat_ollama(model = "llama3.1"))
gr_compare("report.pdf", "What was revenue?",
           c("fast", "thorough"), client = local)$summary
} # }
```
