# Send one user turn and return the rows it added

`hr_chat_turn()` sends `text` as the next user turn of `conv` and
returns the turns the exchange added: your turn and the reply, as rows
of `as.data.frame(conv)`. Use it to build a chat interface on a
conversation: each call gives the rows to append to the transcript, and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
with `conversation = conv` saves a report of the whole exchange.

## Usage

``` r
hr_chat_turn(conv, text)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).
  It is updated in place.

- text:

  Your turn, one non-empty string.

## Value

A data frame with one row per turn the exchange added, oldest first:
your turn, then the reply. Its columns are those of
`as.data.frame(conv)` (see
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)):
`id`, `role`, `origin`, `tag`, `tokens`, `sent`, `masked`, `summarised`
and `text`. `sent` describes the last request only, so it is `TRUE` for
your turn and `FALSE` for the reply, which came back from that request;
read it again from `as.data.frame(conv)` after a later turn. The
[gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
of the request, with its usage and cost, is attached as the attribute
`"result"`. The error of class `hr_chat_turn_failed` carries that result
as `result`.

## Details

The conversation is an environment, so `hr_chat_turn()` updates `conv`
in place, as
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
does. You keep using the same object.

One turn sends one request. The request goes through
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
under the conversation's model, trace, label and governor. A
conversation that would add requests of its own is refused with an error
of class `gr_bad_setting`: one that summarises old turns
(`condense = "summary"` or `"mask_then_summary"`) or asks the model for
ledger changes after each reply (`ledger_propose = TRUE`). Use
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
for those. The defaults of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
(`condense = "none"`, `ledger = FALSE`, no summariser) send each turn as
one request that carries the whole history.

When the request fails or the governor refuses it, `hr_chat_turn()`
stops with an error of class `hr_chat_turn_failed` whose message starts
with "The turn was not answered:" followed by the request's error.
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
has already taken your turn out of the history again, so the turns and
their text are as they were before the call and the next
`hr_chat_turn()` continues from the last reply. A request that went out
and failed still counts: it adds one to `conv$requests`, its step stays
in the trace, and `sent` in `as.data.frame(conv)` marks the turns it
carried. A refused request did not go out, so `conv$requests` and `sent`
stay as they were. An error
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
throws, such as an `hr_script_mismatch` from
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
reaches you as it is, with the same clean-up.

## See also

[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "One turn at a time"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_script_client(list(
  "Noted: every figure in euros.",
  "Revenue was 4.2 million euros."
))
conv <- hr_conversation(cl, system = "Answer in one sentence.")
hr_chat_turn(conv, "Report every figure in euros.")[, c("id", "role", "sent", "text")]
#>   id      role  sent                          text
#> 1  1      user  TRUE Report every figure in euros.
#> 2  2 assistant FALSE Noted: every figure in euros.
hr_chat_turn(conv, "What was revenue?")[, c("id", "role", "sent", "text")]
#>   id      role  sent                           text
#> 1  3      user  TRUE              What was revenue?
#> 2  4 assistant FALSE Revenue was 4.2 million euros.

# The conversation was updated in place: it holds both exchanges.
nrow(as.data.frame(conv))
#> [1] 5

# A failed request is an error, and your turn is taken out of the history.
down <- hr_script_client(list(list(status = 400)))
quiet <- hr_conversation(down)
err <- tryCatch(hr_chat_turn(quiet, "Hello?"), hr_chat_turn_failed = function(e) e)
conditionMessage(err)
#> [1] "The turn was not answered: HTTP 400 from the script client, turn 1"
nrow(as.data.frame(quiet))
#> [1] 0

# Save a report of the exchange.
page <- hr_trace_html(conv$trace, path = tempfile(fileext = ".html"), conversation = conv)
file.exists(page)
#> [1] TRUE
```
