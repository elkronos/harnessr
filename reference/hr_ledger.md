# The decisions ledger of a conversation

`hr_ledger()` returns the items of a conversation's decisions ledger, or
the log of every change proposed to it. A conversation keeps a ledger
when it is started with `hr_conversation(ledger = TRUE)`; see "Decisions
ledger" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## Usage

``` r
hr_ledger(conv, what = c("items", "deltas"))
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  started with `ledger = TRUE`.

- what:

  `"items"` (the default) for the items, or `"deltas"` for the log of
  changes.

## Value

With `what = "items"`, a data frame with one row per item in id order,
superseded and dropped items included: `id`, `text`, `status`
(`"active"`, `"open_question"`, `"superseded"` or `"dropped"`), `turns`
(a list column of the turn ids the item rests on), `superseded_by` (the
id of the item that replaced it, or `NA`), `reason`, `rejected`,
`locked` and `by` (`"caller"` or `"model"`, who added it). With
`what = "deltas"`, one row per change in the order it came: `seq`, `by`,
`op` (`"add"`, `"edit"`, `"supersede"`, or `"proposal"` for a proposal
request that brought no deltas to check), `id` (the item it names),
`new_id` (the item it added), `applied`, `why` (the reason it was
rejected, or `NA`), `turns` (the turn ids it cites, comma separated) and
`text`.

## See also

[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "A decisions ledger"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) "Noted.")
conv <- hr_conversation(cl, ledger = TRUE)
hr_say(conv, "Report every figure in euros.")$ok
#> [1] TRUE
hr_ledger_add(conv, "Report every figure in euros.", turns = 1)
hr_ledger(conv)[, c("id", "text", "status", "by")]
#>   id                          text status     by
#> 1  1 Report every figure in euros. active caller
hr_ledger(conv, "deltas")[, c("seq", "op", "applied")]
#>   seq  op applied
#> 1   1 add    TRUE
```
