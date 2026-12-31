# Get a turn of a conversation by id

`hr_turn()` returns the stored text of one turn. A turn that masking or
a summary left out of the requests is stored whole, and `hr_turn()`
returns the text a stub or a summary stands for. See "Masking old turns"
and "Summarising old turns" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## Usage

``` r
hr_turn(conv, id)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- id:

  The turn's id, as `as.data.frame(conv)$id` and the stubs show it: 0
  for the system prompt, then 1, 2, ... in the order the turns were
  added.

## Value

The turn's text, one string, as it was added.

## See also

[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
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
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_mock_client(function(messages, params) "Noted.")
conv <- hr_conversation(cl, condense = "mask", budget = 120, mask_recent = 0)
hr_add_turn(conv, paste("Log:", strrep("all rows passed; ", 24)), origin = "tool")
hr_say(conv, "Read the log.")$ok
#> [1] TRUE
hr_say(conv, "Next step?")$ok
#> [1] TRUE
# Turn 1 went out as a stub, and is stored whole.
cl$calls()[[2]]$messages[[1]]$content
#> [1] "[turn 1 omitted: \"Log: all rows passed; all rows passed; all rows passed;...\" (102 tokens from a tool). Ask for turn 1 by id to see it again.]"
hr_turn(conv, 1)
#> [1] "Log: all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; all rows passed; "
```
