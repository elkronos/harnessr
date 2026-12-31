# Send the next user turn of a conversation

`hr_say()` adds `text` to the conversation as a user turn, sends the
history through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and adds the reply as an assistant turn. The request goes out under the
conversation's model, trace and label, so the trace's governor, a cache
and a replay apply to it as to any call.

## Usage

``` r
hr_say(conv, text, tag = "pinned", reply_tag = "verbatim", ...)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- text:

  The user's turn, one string.

- tag:

  The user turn's tag: `"pinned"` (the default), `"verbatim"` or
  `"refetchable"`. See
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- reply_tag:

  The reply's tag: `"verbatim"` (the default), `"pinned"` or
  `"refetchable"`.

- ...:

  Other arguments of
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  such as `max_output`, `temperature`, `effort` or `closing`. The
  conversation sets `client`, `messages`, `model`, `trace` and `label`
  itself.

## Value

The
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
of the request, as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
returns it.

## Details

When the request fails or the governor refuses it (`ok = FALSE`), or
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
throws an error, `hr_say()` takes the user's turn out of the history
again and adds no reply. The masks, the epoch and the trace steps
masking would have made are left out too, so calling `hr_say()` again
with the same text sends the same request. A reply cut off at the output
cap has `ok = TRUE` and is kept, with `finish_reason = "length"` on the
result.

With `hr_conversation(restart_trigger = )`, `hr_say()` first rebuilds a
request over that share of the budget from a restart (see
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md)),
which counts only once the request gets a reply.

In a conversation that condenses (`condense` in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)),
a history still over the budget after condensing is sent as it is, with
a warning of class `hr_pins_overflow`. With `condense = "none"`, the
default, there is no such warning.

In a conversation that keeps a ledger, the request carries it just
before the user's turn. With `ledger_propose = TRUE`, a reply is
followed by
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
one more request; see "Decisions ledger" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## See also

[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Conversations"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) {
  sprintf("I have seen %d message(s).", length(messages))
})
conv <- hr_conversation(cl)
hr_say(conv, "Report every figure in euros.")$text
#> [1] "I have seen 1 message(s)."
hr_say(conv, "What was revenue in 2024?")$text
#> [1] "I have seen 3 message(s)."

# A refused request leaves the history as it was.
tight <- hr_conversation(cl, governor = hr_governor(max_calls = 1))
hr_say(tight, "First question.")$ok
#> [1] TRUE
hr_say(tight, "Second question.")$ok
#> [1] FALSE
nrow(as.data.frame(tight))
#> [1] 2
```
