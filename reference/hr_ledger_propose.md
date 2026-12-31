# Ask the model for changes to the decisions ledger

`hr_ledger_propose()` sends one request that asks the conversation's
model for deltas to its decisions ledger, then checks each delta in code
and applies the ones that pass, in the order the reply lists them. With
`hr_conversation(ledger_propose = TRUE)`,
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
calls it after each reply.

## Usage

``` r
hr_ledger_propose(conv, ...)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  started with `ledger = TRUE`.

- ...:

  Other arguments of
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  such as `max_output` or `effort`. The conversation sets `client`,
  `messages`, `model`, `trace`, `label`, `schema` and `schema_name`
  itself.

## Value

The rows of `hr_ledger(conv, "deltas")` this proposal added, a data
frame with no rows when there were no new turns to show and no request
went out.

## Details

The request is one user message, sent through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
under the conversation's model and trace, with the label
`"<label>.ledger_propose"` and a JSON schema, so the governor, a cache
and a replay apply to it. The message holds these fixed instructions,
the active items and open questions with their ids (a locked item marked
"locked"), and the turns added since the last proposal that got a usable
reply, each with its id, role, origin and tag:

    You keep the decisions ledger of a conversation: the requirements,
    decisions, facts and open questions it has settled. Read the new turns
    below and propose changes to the ledger. Reply with JSON only, in the
    form {"deltas": [...]}. Each delta has the fields op, id, text, status,
    turns, reason and rejected. op "add" adds an item: give its text and
    status ("active" or "open_question"), and id null. op "edit" changes
    item id: give the new text, or the new status ("active",
    "open_question" or "dropped"), and null for what stays. op "supersede"
    replaces item id with a new item: give the new item's text. turns lists
    the ids of the turns the item rests on; every delta cites at least one.
    reason says why; rejected names an option the conversation turned down;
    null when there is none. Copy figures, quotes, ids and constraints
    verbatim. Do not add an item the ledger already holds. Do not change an
    item marked locked. Reply {"deltas": []} when nothing changed.

`hr_ledger_propose()` rejects a delta, and records the reason, when it
cites no turn or a turn the conversation does not have, names an item
that does not exist or is already superseded, touches an item you
locked, sets a status its op may not set, or changes a pinned
requirement. A pinned requirement is an item that rests on a pinned turn
you wrote. The model may cite more turns for it or give a reason, but
may not change its text or status or supersede it, even when it cites a
later turn of yours: code cannot tell whether that turn changes the
requirement. When you change a requirement, change the item with
[`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
or
[`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).

A request that is refused or fails, or a reply that is not the JSON
asked for, changes nothing. `hr_ledger_propose()` records it as one
rejected row with op `"proposal"` and the reason, and the next proposal
shows the same turns again.

## See also

[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "A decisions ledger"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_script_client(list(
  "Noted: every figure in euros.",
  paste0('{"deltas": [{"op": "add", "id": null, "text": "Report every figure ',
         'in euros.", "status": "active", "turns": [1], "reason": null, ',
         '"rejected": null}, {"op": "edit", "id": 7, "text": "Drop it.", ',
         '"status": null, "turns": [1], "reason": null, "rejected": null}]}')
))
conv <- hr_conversation(cl, ledger = TRUE)
hr_say(conv, "Report every figure in euros.")$ok
#> [1] TRUE
hr_ledger_propose(conv)[, c("op", "id", "applied", "why")]
#>     op id applied                   why
#> 1  add NA    TRUE                  <NA>
#> 2 edit  7   FALSE item 7 does not exist
hr_ledger(conv)[, c("id", "text", "by")]
#>   id                          text    by
#> 1  1 Report every figure in euros. model
```
