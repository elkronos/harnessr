# An offline client that plays a script of replies, turn by turn

`hr_script_client()` answers the requests it is sent with the replies of
`script`, in order: the first request gets the first turn's reply, the
second the second's. Each turn can also say what its request must hold.
A request that breaks a turn's expectations stops the run with an error
of class `hr_script_mismatch` that names the turn, or, with
`on_mismatch = "collect"`, the client records the problem in
`$expect_failures()` and answers as scripted. Use it to test a
multi-turn exchange, such as an
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
offline: that the third request still carries the pinned requirement, or
that a masked turn is not in it.

## Usage

``` r
hr_script_client(script, fallback = NULL, on_mismatch = c("error", "collect"))
```

## Arguments

- script:

  A list with one element per request, in order: a string, the reply, or
  a list of the fields in Details.

- fallback:

  `NULL` (the default), or a function of `(messages, params)` that
  answers the requests past the end of `script`, as an
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  handler does.

- on_mismatch:

  `"error"` (the default) to stop with an error of class
  `hr_script_mismatch` at the first request that breaks its turn's
  expectations, or `"collect"` to record the problem in
  `$expect_failures()` and answer as scripted.

## Value

An object of class `hr_script_client`, a
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
with three more functions: `$expect_failures()` returns a data frame
with one row per problem found, with `turn` (the request's place in the
script) and `problem`; `$remaining()` returns how many turns of the
script have not been played; `$reset()` starts the script again and
clears the calls and the problems. The error of class
`hr_script_mismatch` carries `turn` and `problems`.

## Details

A turn of `script` is one string, the reply, or a list with any of these
fields:

- `reply`:

  The reply, one string; `"mock answer"` by default.

- `status`:

  An HTTP status from 100 to 599; 200 by default. Any status outside 200
  to 299 gives a failed result with that status, marked retryable for
  the statuses the HTTP transport retries, as
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  does with a vector of statuses.

- `tool_calls`:

  Tools the reply asks to have run: a list of calls, each a list with
  `id`, `name` and `arguments` (JSON text or a list), as
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  returns them. With it, `reply` may be `""`.

- `usage`:

  A list with any of `input`, `output` and `cached_input`, the token
  counts the reply reports, as a provider would. A count left out is
  counted locally.

- `match`:

  A regular expression (Perl syntax) the latest user message must match.

- `expect`:

  Strings the request must hold, in this order: each is looked for as
  fixed text in the message that held the one before it, or in a later
  message.

- `absent`:

  Strings no message of the request may hold, as fixed text.

The client checks each request that reaches it. A request answered by an
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
cache never reaches it and takes no turn.

A request past the last turn gets `fallback`'s reply. With
`fallback = NULL` it is a mismatch: an error, or with
`on_mismatch = "collect"` a failed result.

The client registers `"mock-model"` as
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
does, and records every request it answers in `$calls()`.

## See also

[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md),
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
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
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md),
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)

## Examples

``` r
cl <- hr_script_client(list(
  "Noted: every figure in euros.",
  list(reply = "Revenue was 4.2 million euros.",
       expect = c("every figure in euros", "What was revenue?")),
  list(reply = "It rose by 0.3 million euros.", match = "change",
       absent = "dollars")
))
conv <- hr_conversation(cl)
hr_say(conv, "Report every figure in euros.")$text
#> [1] "Noted: every figure in euros."
hr_say(conv, "What was revenue?")$text
#> [1] "Revenue was 4.2 million euros."
hr_say(conv, "And the change from 2023?")$text
#> [1] "It rose by 0.3 million euros."
cl$remaining()
#> [1] 0

# A request that breaks its turn's expectations stops the run.
strict <- hr_script_client(list(list(reply = "Yes.", expect = "euros")))
err <- tryCatch(hr_call(strict, "Is revenue up?"), hr_script_mismatch = function(e) e)
conditionMessage(err)
#> [1] "Turn 1 of the script: \"euros\" is not in the request."

# Or the problems are collected, and the reply goes out as scripted.
loose <- hr_script_client(list(list(reply = "Yes.", expect = "euros")),
                          on_mismatch = "collect")
hr_call(loose, "Is revenue up?")$text
#> [1] "Yes."
loose$expect_failures()
#>   turn                       problem
#> 1    1 "euros" is not in the request
```
