# Change a conversation's decisions ledger

You write the decisions ledger of a conversation started with
`hr_conversation(ledger = TRUE)` with these functions. Each change is
one delta: `hr_ledger_add()` adds an item, `hr_ledger_edit()` changes
one, and `hr_ledger_supersede()` replaces one with a new item and marks
the old one `"superseded"`. Nothing is deleted. Every item cites the
turns it rests on, by id. Each change is recorded in
`hr_ledger(conv, "deltas")` and as a `"conversation.ledger"` step in the
trace, and the next request carries the ledger as it then stands. See
"Decisions ledger" in
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).

## Usage

``` r
hr_ledger_add(
  conv,
  text,
  turns,
  status = "active",
  reason = NULL,
  rejected = NULL,
  lock = FALSE
)

hr_ledger_edit(
  conv,
  id,
  text = NULL,
  status = NULL,
  turns = NULL,
  reason = NULL,
  rejected = NULL,
  lock = NULL
)

hr_ledger_supersede(
  conv,
  id,
  text,
  turns,
  status = "active",
  reason = NULL,
  rejected = NULL,
  lock = FALSE
)
```

## Arguments

- conv:

  An
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  started with `ledger = TRUE`.

- text:

  The item's text, one string. For `hr_ledger_edit()`, `NULL` (the
  default) keeps the text.

- turns:

  The ids of the turns the item rests on, one or more, as
  `as.data.frame(conv)$id` shows them. For `hr_ledger_edit()`, they are
  added to the turns the item already cites.

- status:

  For `hr_ledger_add()` and `hr_ledger_supersede()`, `"active"` (the
  default) or `"open_question"`. For `hr_ledger_edit()`, `NULL` (the
  default) to keep it, or `"active"`, `"open_question"` or `"dropped"`.

- reason:

  `NULL` (the default), or why the item holds, one string. The request
  carries it with the item, word for word.

- rejected:

  `NULL` (the default), or an option the conversation turned down, one
  string, carried with the item word for word.

- lock:

  For `hr_ledger_add()` and `hr_ledger_supersede()`, `TRUE` to keep a
  model's proposals from changing the item; `FALSE` by default. For
  `hr_ledger_edit()`, `NULL` (the default) to leave it as it is.

- id:

  The id of the item to change, as `hr_ledger(conv)$id` shows it.

## Value

The id of the item added (by `hr_ledger_add()` and
`hr_ledger_supersede()`) or changed (by `hr_ledger_edit()`), invisibly.

## Details

A change the ledger cannot take is an error of class `gr_bad_setting`
that says why: an item that does not exist or is already superseded, a
turn the conversation does not have, no turn cited, or a status the
change may not set. You may change an item you locked; a model's
proposal may not (see
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)).

## See also

[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
section "A decisions ledger"

Other conversation functions:
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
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
hr_ledger_add(conv, "Report every figure in euros.", turns = 1, lock = TRUE)
hr_say(conv, "Which year is the baseline?")$ok
#> [1] TRUE
hr_ledger_add(conv, "Which year is the baseline?", turns = 3,
              status = "open_question")
hr_say(conv, "Use 2023 as the baseline.")$ok
#> [1] TRUE
hr_ledger_supersede(conv, 2, "The baseline year is 2023.", turns = 5,
                    rejected = "2022")
hr_ledger(conv)[, c("id", "text", "status", "superseded_by")]
#>   id                          text     status superseded_by
#> 1  1 Report every figure in euros.     active            NA
#> 2  2   Which year is the baseline? superseded             3
#> 3  3    The baseline year is 2023.     active            NA

# The next request carries the active items just before the new turn.
hr_say(conv, "Go on.")$ok
#> [1] TRUE
cat(cl$calls()[[4]]$messages[[7]]$content)
#> Decisions ledger: what this conversation has settled so far, each item with the turns it rests on.
#> [1] Report every figure in euros. (turn 1)
#> [3] The baseline year is 2023. (turn 5; rejected: 2022)
```
