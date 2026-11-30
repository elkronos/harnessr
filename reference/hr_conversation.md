# Start a multi-turn conversation

A conversation keeps every turn of a chat with a model and sends each
new user turn with the history before it.
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
adds a turn, sends the request through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and records the reply. The history is always kept whole; what a request
sends is a view of it, built anew for each request. By default that view
is the whole history in order, the same messages you would send by
building the list by hand, so the request, its cache key and its replay
key are the same as for that list. With `condense = "mask"`, old turns
go out as ID stubs; see "Masking old turns" below.

## Usage

``` r
hr_conversation(
  client,
  system = NULL,
  model = NULL,
  governor = NULL,
  trace = NULL,
  label = "conversation",
  condense = "none",
  mask_trigger = 0.85,
  mask_keep = 0.5,
  mask_recent = 4L,
  mask_tags = "refetchable",
  budget = NULL
)

# S3 method for class 'hr_conversation'
as.data.frame(x, row.names = NULL, optional = FALSE, ...)

# S3 method for class 'hr_conversation'
print(x, ...)
```

## Arguments

- client:

  A client from
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  or another client constructor.

- system:

  `NULL` (the default) for no system prompt, or one string, sent first
  in every request as a `"system"` message. It is turn 0 and pinned.

- model:

  `NULL` (the default) for the client's model, or a model id every
  request of the conversation uses.

- governor:

  `NULL` (the default), or an
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  whose limits hold for the whole conversation.

- trace:

  `NULL` (the default) to start a new trace, or a trace from
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  to record the conversation's requests in.

- label:

  The label of each request in the trace; `"conversation"` by default.

- condense:

  How a request is built from the history: `"none"` (the default) sends
  the whole history, `"mask"` replaces old turns with ID stubs once the
  history passes `mask_trigger`. See "Masking old turns".

- mask_trigger:

  The share of the budget, above 0 and at most 1, that the history must
  pass before turns are masked; 0.85 by default.

- mask_keep:

  The share of the budget, above 0 and at most `mask_trigger`, that
  masking brings the history down to; 0.5 by default.

- mask_recent:

  How many of the newest turns are never masked, a whole number of 0 or
  more; 4 by default. The turns added since the last reply are never
  masked whatever its value.

- mask_tags:

  The tags of the turns masking may replace: `"refetchable"` (the
  default), or `c("refetchable", "verbatim")` to also leave out verbatim
  turns, each as a whole. Refetchable turns go first. Pinned turns are
  never masked.

- budget:

  `NULL` (the default) for the input room
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  gives the conversation's model, or a positive number of tokens. Read
  only when `condense = "mask"`.

- x:

  An `hr_conversation`.

- row.names:

  Optional row names for the result.

- optional, ...:

  Ignored.

## Value

`hr_conversation()` returns an environment of class `hr_conversation`.
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) returns
one row per turn, oldest first, with `id` (0 for the system prompt, then
1, 2, ... in the order the turns were added), `role`, `origin`, `tag`,
`tokens` (counted with the session's tokenizer for the conversation's
model), `sent` (whether the turn was in the last request that went out,
whole or as a stub), `masked` (whether it is masked, so the next request
carries its stub) and `text` (the stored text, never the stub).

## Details

Every turn carries a tag that says what a condensing step may do to it:

- `"pinned"`:

  Always sent whole and never condensed. The default for the user's
  turns, which carry the requirements and instructions. The system
  prompt is always pinned.

- `"verbatim"`:

  Never reworded. A condensing step may leave it out only as a whole.
  The default for the model's replies, which carry the figures, quotes
  and IDs a later turn may rely on.

- `"refetchable"`:

  Content you could supply again, such as tool output or a document
  excerpt. The first candidate for condensing. The default for a turn
  added with
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md).

Each turn also records its origin: `"system"`, `"user"`, `"assistant"`,
`"tool"` or `"harness"`. The tag says how a turn may be condensed; the
origin says who wrote it.

## Masking old turns

With `condense = "mask"`, a request whose history passes `mask_trigger`
of the input budget replaces the oldest turns with a tag in `mask_tags`
by a stub, oldest first, until the history is at or under `mask_keep` of
the budget. The budget is `budget` tokens, or with `budget = NULL` the
`input` of
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
for the conversation's model, reserving the request's `max_output` when
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) is
given one. A stub reads

    [turn 7 omitted: "<title>" (1200 tokens from a tool). Ask for turn 7 by id to see it again.]

It keeps the turn's role, so the messages alternate as before. The title
is the one given to
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
or the start of the turn's first line.

These turns are never masked: pinned turns (the system prompt included),
turns tagged outside `mask_tags`, the turns added since the last request
that got a reply (the newest batch: the reply to it, turns added with
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
and the user's new turn), the newest `mask_recent` turns, and any turn
the new user turn names as "turn 7" or in a list such as "turns 3 and
7". A masked turn the new user turn names is sent whole again from that
request on. A turn is masked only when its stub is shorter. No model
takes part in any of this: the numbers you set and the tags decide.

Masking changes a request only at two points: when the history passes
the trigger, and when a turn is unmasked. A masked turn stays masked in
the requests after it, so between those points each request starts with
the messages of the one before, byte for byte, and a provider's prompt
cache keeps matching. Each change starts a new epoch and is recorded in
the trace as a `"conversation.mask"` or `"conversation.unmask"` step,
with the turns, the epoch and the tokens saved or added. A change a
request brings counts once that request gets a reply, and its step comes
after the request's own. A history still over the budget after masking
raises a warning of class `hr_pins_overflow`, a subclass of
`hr_conversation_unfit`, and is sent as it is: nothing the rules keep is
dropped or condensed to make it fit.

The stored turns never change:
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
returns a masked turn's text, and
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
sends it whole again from the next request on. An unmasked turn, by
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
or by name, is sent whole in the next request whatever the trigger says,
and is masked again only after the turns that were never unmasked.

A conversation has one trace and one governor. Every request is an
ordinary
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
recorded in `trace` under `label`, so the governor's limits and
reserves, an
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
and an
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
apply to each turn as to any other call. With `trace = NULL` the
conversation starts its own, as `hr_trace(governor = governor)`. Given a
trace with no governor and a `governor`, the governor is attached to
that trace. A trace that already has a different governor is an error.

The conversation is an environment:
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
and
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
change it in place.
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) lists its
turns, and `$trace` is its trace.

## See also

[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) {
  paste("Reply to:", messages[[length(messages)]]$content)
})
conv <- hr_conversation(cl, system = "Answer in one sentence.")
hr_say(conv, "Use metric units throughout.")$text
#> [1] "Reply to: Use metric units throughout."
hr_say(conv, "How far is it from Paris to Lyon?")$text
#> [1] "Reply to: How far is it from Paris to Lyon?"
conv
#> <hr_conversation> 5 turn(s), 2 request(s), model mock-model
#>   tags:         pinned 3, verbatim 2, refetchable 0
#>   history:      58 tokens
#>   last request: 43 tokens in 4 turn(s)
#>   condensing:   none; each request sends the whole history
#>     0 system    pinned      Answer in one sentence.
#>     1 user      pinned      Use metric units throughout.
#>     2 assistant verbatim    Reply to: Use metric units throughout.
#>     3 user      pinned      How far is it from Paris to Lyon?
#>     4 assistant verbatim    Reply to: How far is it from Paris to Lyon?
as.data.frame(conv)[, c("id", "role", "tag", "tokens", "sent")]
#>   id      role      tag tokens  sent
#> 1  0    system   pinned      9  TRUE
#> 2  1      user   pinned     10  TRUE
#> 3  2 assistant verbatim     12  TRUE
#> 4  3      user   pinned     12  TRUE
#> 5  4 assistant verbatim     15 FALSE

# The second request carried the whole history.
length(cl$calls()[[2]]$messages)
#> [1] 4

# Masking: past 85% of a 140-token budget, old tool output becomes a stub.
small <- hr_conversation(cl, condense = "mask", budget = 140, mask_recent = 0)
hr_add_turn(small, paste("Tool log:", strrep("row ok; ", 30)), origin = "tool",
            title = "tool log")
hr_say(small, "Summarise the log.")$ok
#> [1] TRUE
hr_say(small, "Anything else?")$ok
#> [1] TRUE
cl$calls()[[4]]$messages[[1]]$content
#> [1] "[turn 1 omitted: \"tool log\" (97 tokens from a tool). Ask for turn 1 by id to see it again.]"
as.data.frame(small)[, c("id", "tag", "tokens", "masked")]
#>   id         tag tokens masked
#> 1  1 refetchable     97   TRUE
#> 2  2      pinned      8  FALSE
#> 3  3    verbatim     11  FALSE
#> 4  4      pinned      7  FALSE
#> 5  5    verbatim     10  FALSE
```
