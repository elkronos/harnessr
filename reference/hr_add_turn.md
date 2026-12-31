# Add a turn to a conversation without sending it

`hr_add_turn()` puts a turn into the history without a request. Use it
for content the next
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
should see: a tool's output, a document excerpt, or an earlier exchange
you want the conversation to start from. The turn is sent with the
history from the next request on.

## Usage

``` r
hr_add_turn(
  conv,
  text,
  role = c("user", "assistant"),
  tag = "refetchable",
  origin = NULL,
  title = NULL
)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- text:

  The turn's text, one string.

- role:

  `"user"` (the default) or `"assistant"`.

- tag:

  The turn's tag: `"refetchable"` (the default), `"verbatim"` or
  `"pinned"`. See
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

- origin:

  Who wrote the turn: `NULL` (the default) for the role's own origin
  (`"user"` or `"assistant"`), or `"tool"` or `"harness"`.

- title:

  `NULL` (the default), or a short string a stub shows in the turn's
  place when masking leaves it out. With `NULL` the stub shows the start
  of the turn's first line.

## Value

The new turn's id, invisibly.

## See also

[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "Tags"

Other conversation functions:
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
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
cl <- hr_mock_client(function(messages, params) "Revenue was 4.2 million.")
conv <- hr_conversation(cl)
hr_add_turn(conv, "Annual report excerpt: revenue was 4.2 million euros.",
            origin = "tool")
hr_say(conv, "What was revenue?")$text
#> [1] "Revenue was 4.2 million."
as.data.frame(conv)[, c("id", "role", "origin", "tag")]
#>   id      role    origin         tag
#> 1  1      user      tool refetchable
#> 2  2      user      user      pinned
#> 3  3 assistant assistant    verbatim
```
