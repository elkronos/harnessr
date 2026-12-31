# Restart a conversation from one message

`hr_restart()` starts a fresh request history. From the next request on,
the turns it covers are not sent; one user message, right after the
system prompt, takes their place. It joins three things:

- the pinned turns you wrote, word for word, each with its turn id;

- the decisions ledger as it stands, when the conversation keeps one
  (see "Decisions ledger" in
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md));

- a note of the turns left out, by id and by who wrote them, and a fixed
  line for each reply cut off at the output cap or ended early by the
  provider.

The restart covers every turn but the system prompt and the turns added
since the last reply, that reply included, which follow the restart
message and are sent whole. With `hr_conversation(restart_trigger = )`,
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
restarts by itself when a request passes that share of the budget.

## Usage

``` r
hr_restart(conv, chars = NULL)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- chars:

  `NULL` (the default) for the conversation's `restart_chars`, or the
  number of characters of your words the message may carry, a whole
  number of 0 or more.

## Value

A list, invisibly: `n` (the restart's number), `through` (the id of the
newest turn it covers), `text` (the restart message), `quotes` (a data
frame of the carried turns, oldest first: `id`, `text` as carried, and
`cut`) and `left_out` (the ids of the covered turns it does not carry).
`NULL`, invisibly, when there is no turn to cover beyond the last
restart; nothing changes then.

## Details

Only turns whose origin is `"user"` and whose tag is `"pinned"` are
carried. Text a tool or the harness put in is never carried as the
user's words, even when pinned. The turns are chosen newest first within
`chars` characters: each turn that fits is carried whole, and the first
that does not ends the choice, so an older turn is never carried without
the newer ones. When the newest alone is over `chars`, it is cut at a
word and marked, but only when the cut keeps at least 400 characters;
otherwise, as for a long turn with no space in the room, it is left out,
since a fragment can reverse the meaning of the whole. The carried turns
are shown oldest first. The message the example below sends reads:

    This conversation was restarted after turn 4. Its earlier turns are
    not sent again; this message carries what they settled.

    What the user wrote, word for word, oldest first:
    [turn 1] Report every figure in euros.
    [turn 4] Change of plan: US dollars.

    Left out of this message: turn 2 from the assistant; turn 3 from a tool.

A turn cut to fit ends with a marker in square brackets that gives the
characters of that turn left out. The ledger follows the user's words
under its own heading, and each reply cut off at the output cap adds the
line "Did not complete: turn K, a reply cut off at the output cap." One
the provider ended early gets a line that says so.

The stored history never changes: `as.data.frame(conv)` lists every turn
and
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
returns any of them. Each later restart is built again from the whole
stored history. Each restart starts a new epoch and is recorded in the
trace as a `"conversation.restart"` step with the turns it carried, cut
and left out. In a conversation that keeps a ledger, the request after a
restart does not repeat the ledger before the new turn; once the ledger
changes, each request carries it there again, as it then stands, while
the restart message keeps the ledger of its time until the next restart.
When the ledger has been emptied, each request says there that the
restart message's items no longer hold.

## See also

[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Restarting from one message"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) "Noted.")
conv <- hr_conversation(cl, system = "Answer briefly.")
hr_say(conv, "Report every figure in euros.")$ok
#> [1] TRUE
hr_add_turn(conv, "Sales table: 2024, 4.2 million.", origin = "tool")
hr_say(conv, "Change of plan: US dollars.")$ok
#> [1] TRUE
r <- hr_restart(conv)
r$quotes
#>   id                          text   cut
#> 1  1 Report every figure in euros. FALSE
#> 2  4   Change of plan: US dollars. FALSE
hr_say(conv, "What was revenue?")$ok
#> [1] TRUE

# The request: the system prompt, the restart message, the last reply
# and the new turn.
msgs <- cl$calls()[[3]]$messages
vapply(msgs, function(m) m$role, "")
#> [1] "system"    "user"      "assistant" "user"     
cat(msgs[[2]]$content)
#> This conversation was restarted after turn 4. Its earlier turns are not sent again; this message carries what they settled.
#> 
#> What the user wrote, word for word, oldest first:
#> [turn 1] Report every figure in euros.
#> [turn 4] Change of plan: US dollars.
#> 
#> Left out of this message: turn 2 from the assistant; turn 3 from a tool.
```
