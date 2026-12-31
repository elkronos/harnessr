# Send masked or summarised turns whole again

`hr_unmask()` takes turns out of the mask, so the next request sends
them whole. Naming a turn in the text of
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
as "turn 7", in a list such as "turns 3 and 7" or in a range such as
"turns 3 to 7", unmasks it the same way. Either changes the request at
that turn, so it starts a new epoch and is recorded in the trace as a
`"conversation.unmask"` step. The next request sends an unmasked turn
whole, whatever the trigger. After that, when the history passes the
trigger, it is masked again only after the turns that were never
unmasked. See "Masking old turns" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## Usage

``` r
hr_unmask(conv, id)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- id:

  One or more turn ids. Turns that are neither masked nor in a summary
  are left as they are.

## Value

The ids of the turns that were masked or summarised and now are not,
invisibly, in order.

## Details

A turn that a summary stands for is restored the same way: the summary
is dropped and every turn it stood for is sent whole again, recorded as
a `"conversation.summary_drop"` step. See "Summarising old turns" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## See also

[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Masking old turns"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) "Noted.")
conv <- hr_conversation(cl, condense = "mask", budget = 120, mask_recent = 0)
hr_add_turn(conv, paste("Log:", strrep("all rows passed; ", 24)), origin = "tool")
hr_say(conv, "Read the log.")$ok
#> [1] TRUE
hr_say(conv, "Next step?")$ok
#> [1] TRUE
as.data.frame(conv)$masked
#> [1]  TRUE FALSE FALSE FALSE FALSE
hr_unmask(conv, 1)
as.data.frame(conv)$masked
#> [1] FALSE FALSE FALSE FALSE FALSE
```
