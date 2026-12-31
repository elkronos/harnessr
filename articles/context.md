# Context: budgets, fitting and cutting

A model reads the prompt and writes the reply inside one context window.
If the text you want to send is longer than the window allows, harnessr
gives you three tools to keep the request inside it:

- [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  works out how many tokens the prompt may hold.
- [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  fits named pieces of a prompt into that number, under the rules of an
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md).
- [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
  and
  [`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
  cut one piece to a number of tokens, keeping the part you choose.

For one call or one long document, read up to
[Conversations](#conversation). The rest is for a chat or an agent loop.

Give
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
or
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
a trace and it records each cut, so you can see what a run left out.

Nothing is rewritten unless you ask for it. A prompt that is too long is
cut by the rules below, and the cut is recorded.

Every example runs offline with no API key.

## Setting up

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
returns the values it replaced, and the last chunk of this guide puts
them back with `hr_options(old)`.

The examples use a model with a 300-token window, so that a short report
overflows it. The arithmetic is the same at 128,000 tokens. The prices
are illustrative and appear only so that no unpriced-model warning
interrupts the output:

``` r

# Illustrative figures, in USD per million tokens.
hr_register_model("small-reader", context_window = 300, max_output = 100,
                  input_usd = 0.5, output_usd = 1.5)
```

## A long prompt in one call

[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
does not cut a prompt. It counts the prompt’s tokens and holds the
reply’s cap to the room the window leaves, less 32 tokens of slack. The
stand-in below replies with the cap it was given:

``` r

cap_seen <- hr_mock_client(function(messages, params) paste("cap:", params$max_output))
long_prompt <- paste(rep("word", 195), collapse = " ")
hr_count_tokens(long_prompt)
#> [1] 198
hr_call(cap_seen, long_prompt, model = "small-reader")$text
#> [1] "cap: 70"
```

A 198-token prompt leaves 300 less 198 less 32, so 70 tokens for the
reply, not the model’s 100.

A prompt that leaves no room at all makes
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
send nothing. The result has `ok = FALSE`, `status` 0 and an error that
gives the counts:

``` r

tr <- hr_trace()
res <- hr_call(cap_seen, paste(rep("word", 400), collapse = " "),
               model = "small-reader", trace = tr)
str(res[c("ok", "status")])
#> List of 2
#>  $ ok    : logi FALSE
#>  $ status: int 0
res$error
#> [1] "Prompt is 403 tokens but 'small-reader' has a 300-token context window, leaving no room for a reply. Segment more aggressively (lower `max_tokens` on the segmenter) or use a larger-context model."
```

The trace records the failed call as an error, with no tokens spent. To
avoid both a squeezed reply and a request that never goes out, decide
what the prompt holds before the call: budget it with
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
and fit it with
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md).

## How much room a prompt has: `hr_budget()`

[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
does the context arithmetic for one model:

``` r

bud <- hr_budget("small-reader")
str(bud)
#> List of 6
#>  $ input         : int 170
#>  $ output        : int 100
#>  $ context_window: int 300
#>  $ overhead      : int 0
#>  $ margin        : num 0.1
#>  $ certain       : logi TRUE
```

The figures come from four steps:

1.  The usable window is the context window less `safety_margin`, a
    tenth by default: `floor(300 * 0.9)` is 270. The margin absorbs the
    error of counting tokens locally (see
    [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)).
2.  The reply’s reserve, `output`, is the `reserve_output` you give,
    held between 1 token and the model’s output cap. Without one, it is
    a quarter of the usable window (`output_reserve_share`), raised to
    at least `min_output_tokens` (256) and held to the model’s output
    cap. Here a quarter is 67, the floor raises it to 256, and the cap
    of 100 holds it at 100.
3.  `overhead` is the tokens of the prompt you count yourself and do not
    want budgeted: a system prompt, a question, message framing. It is 0
    unless you give it.
4.  `input` is what is left: 270 less 100 less 0, so 170 tokens.

`certain` is `TRUE` because the registry knows the model. For a model it
has to guess, `certain` is `FALSE` and the budget rests on guessed
limits.

On a large model the same call leaves far more room. With an explicit
reserve and 200 tokens of overhead:

``` r

unlist(hr_budget("gpt-4o", reserve_output = 1024, overhead = 200))
#>          input         output context_window       overhead         margin 
#>       113976.0         1024.0       128000.0          200.0            0.1 
#>        certain 
#>            1.0
```

### The three guarantees

[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
promises three things:

- `input` is always a positive whole number.
- `input + output + overhead` never exceeds the usable window,
  `context_window * (1 - safety_margin)`.
- If no positive budget exists, it stops with an error of class
  `gr_budget_error` that names what to change. It never returns a
  negative number for code downstream to loop on.

Before it gives up, it lowers the reply’s reserve to
`min_output_tokens`. On gpt-4, with an 8,192-token window, 7,000 tokens
of overhead leave no room for the default reserve of 1,843, so the
reserve drops to 256 and 116 tokens are left for input:

``` r

unlist(hr_budget("gpt-4", overhead = 7000)[c("input", "output", "overhead")])
#>    input   output overhead 
#>      116      256     7000
```

At 9,000 tokens of overhead nothing is left, and the error says why:

``` r

tryCatch(hr_budget("gpt-4", overhead = 9000),
         gr_budget_error = function(e) conditionMessage(e))
#> [1] "No positive input budget for model 'gpt-4': context 8192, usable after a 10% safety margin 7372, output reserve 256, fixed overhead 9000. Reduce `reserve_output`, shorten the question/system prompt, or use a model with a larger context window."
```

An overhead that cannot be read as a number is the same error, since
budgeting it as zero is the direction that overruns the window. A
`reserve_output` that cannot be read warns with class `gr_bad_setting`
and takes the default reserve, and a `safety_margin` outside 0 to 0.5 is
held to that range with a warning:

``` r

tryCatch(hr_budget("gpt-4", overhead = NA),
         gr_budget_error = function(e) class(e)[1])
#> [1] "gr_budget_error"
unlist(suppressWarnings(hr_budget("gpt-4", safety_margin = 0.9))[c("input", "margin")])
#>  input margin 
#> 3072.0    0.5
```

[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
counts no text. It knows only the model’s limits and the numbers you
give it, so the overhead is yours to count, with
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md).
It does not check the provider’s count either: a prompt that fits by the
local count can still be a few tokens over by the provider’s, which is
what the margin is for.

## Fitting pieces into a budget: `hr_context_fit()`

You build most prompts from parts: instructions, a question, notes from
an earlier step, an excerpt of a document.
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
takes them as a named character vector, in the order the prompt carries
them, and cuts them until their total fits the budget.

Here is a report whose last paragraph restates the revenue figure, and a
prompt built around it:

``` r

report <- paste(c(
  "Acme Ltd annual report, fiscal 2024.",
  "The board met eleven times during the year and approved a new audit charter.",
  "Staff numbers rose from 410 to 452, mostly in the logistics division.",
  "Revenue for fiscal 2024 was 45.2 million dollars, up from 38.1 million.",
  "The company opened two warehouses, in Leeds and in Rotterdam.",
  "Energy costs fell by 6 percent after a supplier change in March.",
  "Note 14 restates fiscal 2024 revenue as 44.9 million dollars."),
  collapse = "\n\n")
pieces <- c(
  instructions = "Answer from the report only. Quote the figure you use.",
  question = "What was revenue in fiscal 2024?",
  notes = paste("Earlier reading: revenue figures appear in the results section",
                "and may be restated in the notes. The 2023 figure was 38.1",
                "million dollars."),
  excerpt = report)
hr_count_tokens(pieces)
#> [1]  15  14  40 122
sum(hr_count_tokens(pieces))
#> [1] 191
```

The pieces hold 191 tokens against a budget of 170. Under the default
policy:

``` r

fit <- hr_context_fit(pieces, bud$input)
fit[c("fits", "tokens", "cut", "tokens_dropped")]
#> $fits
#> [1] TRUE
#> 
#> $tokens
#> [1] 166
#> 
#> $cut
#> [1] "excerpt"
#> 
#> $tokens_dropped
#> [1] 25
cat(fit$pieces[["excerpt"]])
#> Acme Ltd annual report, fiscal 2024.
#> 
#> The board met eleven times during the year and approved a new audit charter.
#> 
#> Staff numbers rose from 410 to 452, mostly in the logistics division.
#> 
#> Revenue for fiscal 2024 was 45.2 million dollars, up from 38.1 million.
#> 
#> The company opened two warehouses, in Leeds and in Rotterdam.
#> 
#> Energy costs fell by ...[truncated]
```

The result is a list:

- `pieces`: the pieces after cutting, named and in the order given. A
  piece cut away entirely is `""`.
- `fits`: whether the total is now within the budget.
- `tokens`: the total after cutting.
- `cut`: the names of the pieces that were cut, in the order they were
  cut.
- `tokens_dropped`: the tokens the cuts saved, the source text removed
  less the marker put in its place. The trace counts a cut differently
  (see [the trace’s truncate steps](#trace-steps)), so its figure for
  the same cut is larger by the marker’s tokens.
- `omitted` and `notice`: the pieces cut away entirely and the text that
  names them, both empty unless the policy asks for them (see [Cuts that
  say what they removed](#disclose)).

The default policy pins `question` and `instructions`, so neither is
cut. Of the other pieces, the last one in the prompt goes first: the
excerpt. It is cut only as far as the total needs, rounded to a whole
word, so it loses 25 tokens and keeps its start. The notes are
untouched, since cutting the excerpt was enough.

[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
counts each piece on its own. With the default counter each count
includes 3 tokens for the framing of a message, so the pieces joined
into one prompt count a little less, and a fit errs on the safe side:

``` r

prompt <- paste(fit$pieces[nzchar(fit$pieces)], collapse = "\n\n")
hr_count_tokens(prompt)
#> [1] 155
```

### Pinned pieces larger than the budget

A pinned piece is never cut. If the pinned pieces are larger than the
budget,
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
cuts every other piece to `""` and reports `fits = FALSE`:

``` r

tight <- hr_context_fit(pieces, 25)
tight[c("fits", "tokens", "cut")]
#> $fits
#> [1] FALSE
#> 
#> $tokens
#> [1] 29
#> 
#> $cut
#> [1] "excerpt" "notes"
```

It returns without an error and leaves every pinned piece whole. You
then stop, send the request with a smaller reply reserve, or move to a
model with a larger window.

[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
also takes the pieces as a named list of single strings, and reads an
`NA` piece as `""`. It stops with an error of class `gr_bad_setting`
when a piece has no name or two pieces share one, when the policy does
not come from
[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md),
or when the budget is not a number of 0 or more.

## Choosing what gets cut: `hr_context_policy()`

A policy says which pieces are never cut, which are cut first, and which
part of a cut piece is kept. The default:

``` r

hr_context_policy()
#> <hr_context_policy>
#>   pin:          question, instructions
#>   cut first:    -
#>   keep:         head
#>   order merges: FALSE
```

Its first four arguments:

- `pin`: names of pieces that are never cut. The default pins
  `"question"` and `"instructions"`.
- `cut_order`: names of pieces to cut first, in that order. The pieces
  it does not name are cut after them, the last piece of the prompt
  first.
- `keep`: which part of a cut piece is kept, `"head"`, `"tail"`,
  `"both"` or `"scored"` (see [Cutting one piece](#truncate)). One rule
  applies to every piece; a named vector sets a rule per piece, with one
  unnamed element as the rule for the rest.
- `order_merges`: read only by the document layer’s merge packers, which
  then place findings by the read’s `context_order`.
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  ignores it.

The other four, `marker`, `overflow`, `stub_tokens` and
`disclose_subset`, make a cut visible in the request; [Cuts that say
what they removed](#disclose) covers them.

A name in `pin` or `cut_order` that matches no piece is ignored, so one
policy can serve prompts with different pieces. A piece with no rule of
its own and no unnamed rule is cut with `"head"`, and a piece whose rule
is `"scored"` but that has no scores is cut with `"head"` too.

``` r

p <- hr_context_policy(pin = "question", cut_order = c("notes", "excerpt"),
                       keep = c(excerpt = "both", "tail"))
p
#> <hr_context_policy>
#>   pin:          question
#>   cut first:    notes, excerpt
#>   keep:         excerpt = both, tail
#>   order merges: FALSE
```

[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
checks its arguments. A piece both pinned and in `cut_order`, two
unnamed keep rules, or a rule that does not exist is an error of class
`gr_bad_setting`:

``` r

tryCatch(hr_context_policy(pin = "notes", cut_order = "notes"),
         error = conditionMessage)
#> [1] "'notes' is both pinned and in `cut_order`; a pinned piece is never cut."
tryCatch(hr_context_policy(keep = "middle"), error = conditionMessage)
#> [1] "`keep` must be one or more of \"head\", \"tail\", \"both\", \"scored\", named by piece."
```

### One prompt, five policies

The report’s answer depends on its last paragraph. A stand-in for the
model shows which figure each prompt carries: it answers with the
restated figure when the prompt holds it, else the first figure, else
that the figure is missing.

``` r

reader <- hr_mock_client(function(messages, params) {
  p <- messages[[length(messages)]]$content
  if (grepl("44.9", p, fixed = TRUE)) "44.9 million dollars, as restated in note 14."
  else if (grepl("45.2", p, fixed = TRUE)) "45.2 million dollars."
  else "The excerpt does not give the figure."
})
ask <- function(fit) {
  prompt <- paste(fit$pieces[nzchar(fit$pieces)], collapse = "\n\n")
  hr_call(reader, prompt, model = "small-reader")$text
}
```

`"scored"` needs a score per unit of the excerpt. Here a paragraph
scores 1 when it mentions revenue; in a real run the score could come
from a retriever’s ranking. Five policies, one budget:

``` r

paragraphs <- strsplit(report, "\n\n", fixed = TRUE)[[1]]
scores <- list(excerpt = as.numeric(grepl("revenue", paragraphs, ignore.case = TRUE)))
policies <- list(
  default     = hr_context_policy(),
  notes_first = hr_context_policy(cut_order = "notes"),
  tail        = hr_context_policy(keep = c(excerpt = "tail", "head")),
  both        = hr_context_policy(keep = c(excerpt = "both", "head")),
  scored      = hr_context_policy(keep = c(excerpt = "scored", "head")))
fits <- lapply(policies, function(pol) hr_context_fit(pieces, bud$input, pol, scores = scores))
data.frame(cut = vapply(fits, function(f) paste(f$cut, collapse = ", "), ""),
           dropped = vapply(fits, `[[`, 0, "tokens_dropped"),
           answer = vapply(fits, ask, ""))
#>                 cut dropped                                        answer
#> default     excerpt      25                         45.2 million dollars.
#> notes_first   notes      26 44.9 million dollars, as restated in note 14.
#> tail        excerpt      26 44.9 million dollars, as restated in note 14.
#> both        excerpt      27 44.9 million dollars, as restated in note 14.
#> scored      excerpt      26 44.9 million dollars, as restated in note 14.
```

Under the default, the excerpt loses its end and with it the
restatement, so the model sees only 45.2 million. Each other choice
keeps the restatement, and each pays for it somewhere else:

- `notes_first` cuts the notes instead and keeps the whole excerpt. The
  notes lose their end, the 2023 figure among it.

``` r

cat(fits$notes_first$pieces[["notes"]])
#> Earlier reading: revenue figures ...[truncated]
```

- `tail` keeps the end of the excerpt and loses the start, where a
  report names the company and the year.

``` r

cat(fits$tail$pieces[["excerpt"]])
#> ...[truncated] numbers rose from 410 to 452, mostly in the logistics division.
#> 
#> Revenue for fiscal 2024 was 45.2 million dollars, up from 38.1 million.
#> 
#> The company opened two warehouses, in Leeds and in Rotterdam.
#> 
#> Energy costs fell by 6 percent after a supplier change in March.
#> 
#> Note 14 restates fiscal 2024 revenue as 44.9 million dollars.
```

- `both` keeps the two ends and loses the middle. Here the middle held
  the first revenue figure.

``` r

cat(fits$both$pieces[["excerpt"]])
#> Acme Ltd annual report, fiscal 2024.
#> 
#> The board met eleven times during the year and approved a new audit charter.
#> 
#> Staff numbers rose from 410 to 452, mostly in
#> ...[truncated]
#> warehouses, in Leeds and in Rotterdam.
#> 
#> Energy costs fell by 6 percent after a supplier change in March.
#> 
#> Note 14 restates fiscal 2024 revenue as 44.9 million dollars.
```

- `scored` keeps the paragraphs with the highest scores that fit, in
  their original order. The two revenue paragraphs score 1 and the rest
  0; tied paragraphs fill the room left, earliest first. A poor ranking
  keeps the wrong paragraphs.

``` r

cat(fits$scored$pieces[["excerpt"]])
#> Acme Ltd annual report, fiscal 2024.
#> 
#> The board met eleven times during the year and approved a new audit charter.
#> 
#> Staff numbers rose from 410 to 452, mostly in the logistics division.
#> 
#> Revenue for fiscal 2024 was 45.2 million dollars, up from 38.1 million.
#> 
#> Note 14 restates fiscal 2024 revenue as 44.9 million dollars.
#> 
#> ...[truncated]
```

Pick the rule by where a piece carries its key text. Keep the head when
the start of a piece matters most (a draft, a document’s opening), the
tail when the latest text matters most (a running log), both ends for a
long document whose summary and conclusion carry the most, and scores
when you have a ranking you trust.

## Cutting one piece

### `hr_truncate()`: keep the part you choose

[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
cuts one string to at most `n` tokens. Six short paragraphs:

``` r

txt <- paste("Para", 1:6, "says something about revenue.", collapse = "\n\n")
hr_count_tokens(txt)
#> [1] 55
```

`keep = "head"`, the default, keeps the start and puts the marker at the
end. It is
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
itself:

``` r

hr_truncate(txt, 20)
#> [1] "Para 1 says something about revenue. ...[truncated]"
identical(hr_truncate(txt, 20), hr_truncate_tokens(txt, 20))
#> [1] TRUE
```

`keep = "tail"` keeps the end and puts the marker at the front:

``` r

hr_truncate(txt, 20, keep = "tail")
#> [1] "...[truncated] Para 6 says something about revenue."
```

`keep = "both"` gives the start and the end about half the budget each,
with the marker on a line of its own between them:

``` r

cat(hr_truncate(txt, 30, keep = "both"))
#> Para 1 says something about
#> ...[truncated]
#> Para 6 says something about revenue.
```

`keep = "scored"` splits the text into units at blank lines, keeps the
units with the highest `scores` that fit, joins them with a blank line
in their original order, and adds the marker after a blank line when any
unit was dropped. Ties keep the earlier unit:

``` r

cat(hr_truncate(txt, 30, keep = "scored", scores = c(1, 9, 2, 8, 3, 4)))
#> Para 2 says something about revenue.
#> 
#> Para 4 says something about revenue.
#> 
#> ...[truncated]
```

A character vector of more than one element is taken as the units, with
no splitting:

``` r

hr_truncate(c("first unit here", "second unit here", "third unit here"), 12,
            keep = "scored", scores = c(3, 1, 2))
#> [1] "first unit here\n\nthird unit here"
```

`"scored"` without one score per unit is an error, and so is a `keep`
that is not one of the four:

``` r

tryCatch(hr_truncate(txt, 20, keep = "scored"), error = conditionMessage)
#> [1] "`keep = \"scored\"` needs `scores`, one number per unit: the text has 6 unit(s) (its elements, or its paragraphs split at blank lines)."
```

### The marker rules

The marker, `" ...[truncated]"` by default, tells the model that text is
missing. The rules:

- The marker appears only when something was cut. Text that fits comes
  back unchanged.
- `"head"` appends the marker as given. `"tail"`, `"both"` and
  `"scored"` trim its spaces and place it at the front, between the
  ends, or after the last unit.
- The marker counts against `n`. A marker that would cost half the
  budget or more is dropped, and the whole budget goes to text.
- `marker = ""` turns it off, and the whole budget goes to text.
- With `"both"`, when the end has no room the start alone is kept, as
  `"head"` keeps it; when no word of the start fits, the end alone is
  kept.
- With `"scored"`, when no unit fits beside the marker, the units that
  fit without it are kept, with no marker.

The result is never longer than `n` tokens. A long marker on a small
budget is dropped:

``` r

hr_truncate(txt, 8, marker = " ...[cut here: see the full report]")
#> [1] "Para 1 says"
hr_truncate(txt, 20, keep = "tail", marker = "")
#> [1] "5 says something about revenue.\n\nPara 6 says something about revenue."
```

### `hr_truncate_tokens()`: the start, cut at a word

[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
keeps the start of a string, as written, and adds the marker. Line
breaks and indentation stay, so a table keeps its rows:

``` r

cat(hr_truncate_tokens("Arm | N | Events\nA | 482 | 31\nB | 479 | 44\nC | 470 | 50", 24))
#> Arm | N | Events
#> A | 482 | ...[truncated]
```

The cut falls at the end of a word. A unit too long to be a word (a run
of CJK text, base64, a long URL: anything over 16 tokens alone) is cut
inside, at a character, so a long unbroken run still fills the budget:

``` r

hr_truncate_tokens(paste("Key:", strrep("Q", 300)), 30)
#> [1] "Key: QQQQQQQQQQQQQQQQQQQQQQQ ...[truncated]"
```

`n` of 0 or less, or blank text, returns `""`; `n = Inf` returns the
text unchanged. It never returns `NA`:

``` r

c(hr_truncate_tokens(txt, 0), hr_truncate_tokens("", 10),
  hr_truncate_tokens("short enough already", Inf))
#> [1] ""                     ""                     "short enough already"
```

Neither function writes anything by itself.
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
writes to a trace when you give it one;
[`hr_truncate_tokens()`](https://elkronos.github.io/harnessr/reference/hr_truncate_tokens.md)
takes no trace.

## Cuts that say what they removed

A model given part of a list can write as if it had the whole: “five
studies report a benefit” when five of the twelve it was shown do, out
of forty. Three opt-in settings make a cut visible in the request
itself. Each changes the text sent, so each is off by default.

### A marker that counts

A marker may hold `{tokens_dropped}` and `{units_dropped}`.
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
fills them after the cut: the tokens of the text it removed, and the
units it did not keep whole (the elements of a vector, else the
paragraphs):

``` r

cat(hr_truncate(txt, 40, marker = " [{tokens_dropped} tokens, {units_dropped} paragraphs cut]"))
#> Para 1 says something about revenue.
#> 
#> Para 2 says something about revenue.
#> 
#> Para 3 says something about [28 tokens, 4 paragraphs cut]
```

The cut is sized with each count at its largest, so the marker the model
sees never costs more than the room set aside for it, and the result
stays within `n`. The marker rules above apply as they do to a plain
marker. A policy’s `marker` is the one
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
passes to every cut it makes:

``` r

counted <- hr_context_policy(marker = " [{tokens_dropped} tokens cut]")
cat(hr_context_fit(pieces, bud$input, counted)$pieces[["excerpt"]])
#> Acme Ltd annual report, fiscal 2024.
#> 
#> The board met eleven times during the year and approved a new audit charter.
#> 
#> Staff numbers rose from 410 to 452, mostly in the logistics division.
#> 
#> Revenue for fiscal 2024 was 45.2 million dollars, up from 38.1 million.
#> 
#> The company opened two warehouses, in Leeds and in Rotterdam.
#> 
#> Energy costs fell [30 tokens cut]
```

### Stubs for the pieces left out

A piece cut away entirely becomes `""`, and the model is told nothing of
it. With `overflow = "stubs"`,
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
lists such pieces by name, with the titles you pass as `titles`, in at
most `stub_tokens` tokens (200 by default). It does not fetch anything:
a name tells the model, or you, what to ask for next. Here eight studies
compete for a small budget:

``` r

studies <- setNames(paste("Study", 1:8, "found that revenue rose after the price change",
                          "in its region, with figures for each quarter."),
                    paste("study", 1:8))
titles <- setNames(paste("Regional trial", 1:8), names(studies))
stubbed <- hr_context_fit(c(question = "What was found?", studies), 120,
                          hr_context_policy(overflow = "stubs", stub_tokens = 40),
                          titles = titles)
stubbed$omitted
#> [1] "study 4" "study 5" "study 6" "study 7" "study 8"
cat(stubbed$notice)
#> Left out for space:
#> - study 4: Regional trial 4
#> - study 5: Regional trial 5
#> - and 3 more
```

The list goes in the fit’s `notice`, which you place in the request; the
pieces stay where they were. Room for the notice is set aside before
anything is cut, so the pieces and the notice together fit the budget.
Stubs that do not fit under `stub_tokens` are counted in a last line,
`"- and N more"`. If `stub_tokens` cannot hold even one stub, the list
is the header and that last line alone. Only unpinned pieces cut away
entirely are listed; a piece cut in part carries the marker instead.

### One line on the subset

`disclose_subset` adds one line to the notice when pieces were cut away.
`TRUE` writes “`{shown}` of `{total}` items shown; do not state
totals.”; a string is used as the template:

``` r

shown <- hr_context_fit(c(question = "What was found?", studies), 120,
                        hr_context_policy(
                          disclose_subset = "{shown} of {total} studies shown; do not state totals."))
cat(shown$notice)
#> 4 of 8 studies shown; do not state totals.
```

`{total}` counts the unpinned pieces that had text, and `{shown}` those
that still have some. With both settings the line comes first and the
stubs follow. If nothing is cut away, the notice is `""`. The room set
aside is at most half the budget, so with a very small budget the notice
is `""` as well: a fit never goes over the budget to name what it left
out.

The readers use a policy’s marker for the cuts they make under it.
`refine` fits two pieces and sets no room aside for a notice.
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
places the notice under the gaps it cuts; its “Context policy” help
section covers how. In a packer of your own, place `fit$notice` in the
request.

## Cuts in the trace

Give
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
or
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
a trace, and each cut becomes a step labelled `"truncate"`.
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
names each step’s `where` as `"<where>.<piece>"`:

``` r

tr <- hr_trace()
fit <- hr_context_fit(pieces, bud$input, hr_context_policy(cut_order = "notes"),
                      trace = tr, where = "answer")
cuts <- Filter(function(s) identical(s$label, "truncate"), tr$steps)
do.call(rbind, lapply(cuts, function(s) as.data.frame(s$detail)))
#>          where limit tokens_before tokens_kept tokens_dropped piece keep
#> 1 answer.notes    19            40          11             29 notes head
#>   dropped_part
#> 1          end
```

Each step’s `detail` holds:

| Field | What it holds |
|----|----|
| `where` | The cut site, in the dotted style of call labels. |
| `limit` | The token count the piece was cut to; 0 for a piece cut away. |
| `tokens_before`, `tokens_kept`, `tokens_dropped` | The piece’s tokens before the cut, after it (the marker left out) and the difference. |
| `piece` | The piece’s name, or `NA`. |
| `keep` | The rule the cut used. |
| `dropped_part` | `"end"`, `"start"`, `"middle"`, `"all"`, or for `"scored"` the units dropped, as `"units 2, 5"`. |

The two counts of one cut differ. The step above says the notes lost 29
tokens of source text, while `fit$tokens_dropped` is 26: the fit counts
the marker as kept text, so it gives the tokens the cut saved, and the
trace gives the source text lost.

A text that fits writes nothing, so a trace with no `"truncate"` steps
had no cuts. The printed trace counts them among its steps, and
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) of a
trace leaves them out, since it lists requests only:

``` r

tr
#> <gr_trace run_20261231210914.114_39719b>  1 steps, 0 model calls, 0 in / 0 out tokens, 0 error(s)
#>   steps: truncate x1 
#>   cost: no cost recorded
#>   time: 0.00 s (requests 0%, local 0%, overhead 100%)
#>   started: 2026-12-31T21:09:14.115Z
```

Two other parts of the core read or write these steps.
[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)
cuts a text longer than the embedding model’s window and writes the cut
as a `"truncate"` step whose `where` is `"embed.input"`. And under
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
a `"truncate"` step in a stage is the `"truncated"` trigger that raises
the next stage’s effort;
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
covers it.

## Summarising is a step you build

With two exceptions, the core does not ask a model to shorten a prompt
for you. Each call is one request, and the core makes text shorter only
by a cut you can see in the trace. (The `hierarchical` reader of the
document layer summarises chunks as its way of reading; each summary is
a request of its own in the trace.) To use a summary in place of a cut,
such as a long set of notes condensed before the next request, make it a
step of its own: a call whose reply becomes a piece of the next prompt.
The two exceptions are off until you turn them on: [summaries of old
turns](#summary) in a conversation, and the `"clear_then_summary"`
[context strategy](#strategies).

``` r

condense <- hr_step("condense", function(notes, ctx) {
  if (hr_count_tokens(notes) <= 30) return(notes)
  ctx$call(paste("Condense these notes, keeping every figure:\n\n", notes))$text
}, input = "state", output = "state")
```

Inside a chain, `ctx$call()` sends the request through the arm’s client
and trace, so the summary is a request in the trace like any other, with
its own cost. Called here with a stand-in context:

``` r

summariser <- hr_mock_client(function(messages, params) {
  "Revenue may be restated in the notes; 2023 was 38.1 million."
})
stand_in <- list(call = function(m, ...) hr_call(summariser, m, model = "small-reader"))
condense(pieces[["notes"]], stand_in)
#> [1] "Revenue may be restated in the notes; 2023 was 38.1 million."
```

A summary can drop a figure a cut would have kept, so measure it:
compare answers with and without the step, as
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
shows for chains of steps.

## A provider that refuses a long prompt

The local count can come in under the provider’s, and the provider then
refuses the request. Most providers answer with a 400 whose body names
the problem: OpenAI’s code `context_length_exceeded`, Anthropic’s
“prompt is too long”, Gemini’s “exceeds the maximum number of tokens”. A
few answer with a 413 or a 422, which are read the same way.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
reads those phrasings and marks the failure with the class
`hr_context_overflow`. It does the same for a refusal that
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
or
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
raises as an error, when the message carries httr2’s “HTTP 400”, “HTTP
413” or “HTTP 422” beside one of the phrasings. The error text stays as
the provider sent it, and the result and the trace step keep the local
count of the prompt beside the window registered for the model, so you
can see how far apart the two counts were. A 400 for any other reason is
left as it was.

`hr_mock_client(mode = "overflow")` refuses its first request that way:

``` r

tr <- hr_trace()
over <- hr_mock_client(function(messages, params) "Revenue was 45.2 million.",
                       mode = "overflow")
res <- hr_call(over, "What was revenue?", trace = tr)
c(ok = res$ok, class = res$error_class)
#>                    ok                 class 
#>               "FALSE" "hr_context_overflow"
str(tr$steps[[1]]$overflow)
#> List of 3
#>  $ estimate_tokens: num 7
#>  $ context_window : num 128000
#>  $ status         : int 400
```

harnessr leaves the prompt as it is. For one more try, give
`on_overflow` a function of your own that returns a smaller prompt. It
is called with the messages sent and what the refusal said, and its
messages go out once as a new request, which the governor, the object
that holds a run’s limits
([`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)),
checks and the trace records:

``` r

shorter <- function(messages, info) {
  last <- length(messages)
  messages[[last]]$content <- hr_truncate(messages[[last]]$content, 50)
  messages
}
prev <- hr_options(on_overflow = shorter)
over$reset()
tr <- hr_trace()
res <- hr_call(over, "What was revenue?", trace = tr)
c(ok = res$ok, steps = length(tr$steps),
  retry = isTRUE(tr$steps[[2]]$overflow_retry))
#>    ok steps retry 
#>     1     2     1
hr_options(prev)
```

The first step is the refusal and the second the retry. A retry that is
refused again is returned as it is, with no third try. A replay of the
trace retries a refusal only where the recorded run did, so set the same
`on_overflow` before you replay a run that retried.

## Conversations

Each
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
is one request, and nothing carries over from the call before.
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
keeps the turns of a chat with a model.
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
adds your next turn, sends the history through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and adds the reply. The conversation stores every turn. Each request
sends a view of that history, built again for each request. By default
the view is the whole history in order: the list you would build by
hand, so the request, its cache key and its replay key are the ones that
list would have. With `condense = "mask"`, old turns go out as stubs
(see [Masking old turns](#masking)); with `condense = "summary"`, as
summaries (see [Summarising old turns](#summary)).

The stand-in below says how many messages it was sent:

``` r

echo <- hr_mock_client(function(messages, params) {
  sprintf("(%d messages) %s", length(messages), messages[[length(messages)]]$content)
})
conv <- hr_conversation(echo, system = "Answer in one sentence.")
hr_say(conv, "Report every figure in euros.")$text
#> [1] "(2 messages) Report every figure in euros."
hr_say(conv, "What was revenue in 2024?")$text
#> [1] "(4 messages) What was revenue in 2024?"
conv
#> <hr_conversation> 5 turn(s), 2 request(s), model mock-model
#>   tags:         pinned 3, verbatim 2, refetchable 0
#>   history:      61 tokens
#>   last request: 45 tokens in 4 turn(s)
#>   condensing:   none; each request sends the whole history
#>     0 system    pinned      Answer in one sentence.
#>     1 user      pinned      Report every figure in euros.
#>     2 assistant verbatim    (2 messages) Report every figure in euros.
#>     3 user      pinned      What was revenue in 2024?
#>     4 assistant verbatim    (4 messages) What was revenue in 2024?
```

The second request carried four messages: the system prompt, your first
turn, the reply to it, and your second turn.
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) lists the
turns, with the tokens each holds and whether it was in the last
request:

``` r

as.data.frame(conv)[, c("id", "role", "origin", "tag", "tokens", "sent")]
#>   id      role    origin      tag tokens  sent
#> 1  0    system    system   pinned      9  TRUE
#> 2  1      user      user   pinned     10  TRUE
#> 3  2 assistant assistant verbatim     14  TRUE
#> 4  3      user      user   pinned     12  TRUE
#> 5  4 assistant assistant verbatim     16 FALSE
```

The system prompt is turn 0. The last reply came back from the last
request, so it was not sent in it.

### Tags

Every turn carries a tag that says what a condensing step may do with
it:

- `"pinned"`: never masked or summarised. Your turns get it by default,
  since they carry the requirements and instructions, and the system
  prompt always has it. A [restart](#restart) carries only your own
  pinned turns, within `restart_chars`, and names the rest by id.
- `"verbatim"`: not reworded, and masked only as a whole. A summariser
  rewords it only when you add `"verbatim"` to `summary_tags`. Replies
  get it by default, since a later turn may rely on the figures, quotes
  and IDs they hold.
- `"refetchable"`: content you could supply again, such as a tool’s
  output or an excerpt of a document. The first candidate for
  condensing.

[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
takes `tag` for your turn and `reply_tag` for the reply.
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
adds a turn without sending it, `"refetchable"` by default, and records
who wrote it as its `origin`:

``` r

hr_add_turn(conv, "Sales table: 2023, 3.9 million; 2024, 4.2 million.", origin = "tool")
hr_say(conv, "Compare the two years.")$text
#> [1] "(7 messages) Compare the two years."
as.data.frame(conv)[, c("id", "role", "origin", "tag", "sent")]
#>   id      role    origin         tag  sent
#> 1  0    system    system      pinned  TRUE
#> 2  1      user      user      pinned  TRUE
#> 3  2 assistant assistant    verbatim  TRUE
#> 4  3      user      user      pinned  TRUE
#> 5  4 assistant assistant    verbatim  TRUE
#> 6  5      user      tool refetchable  TRUE
#> 7  6      user      user      pinned  TRUE
#> 8  7 assistant assistant    verbatim FALSE
```

The tool’s output went out as a user message in the next request. The
tag says how a turn may be condensed; the origin says who wrote it, so a
later check can tell your words from text a tool or the harness put in.

### One trace and one governor

A conversation records every request in one trace, `conv$trace`, under
the label `"conversation"` unless you give another. Give it a governor
and the limits hold for the whole conversation, reserves included. A
request the governor refuses is not sent, and a request that fails takes
your turn out of the history again, so saying the same thing again sends
the same request:

``` r

short <- hr_conversation(echo, governor = hr_governor(max_calls = 2))
vapply(c("First.", "Second.", "Third."), function(q) hr_say(short, q)$ok, logical(1))
#>  First. Second.  Third. 
#>    TRUE    TRUE   FALSE
as.data.frame(short)[, c("id", "role", "text")]
#>   id      role                 text
#> 1  1      user               First.
#> 2  2 assistant  (1 messages) First.
#> 3  3      user              Second.
#> 4  4 assistant (3 messages) Second.
as.data.frame(short$trace)[, c("step", "stage", "tokens_in")]
#>   step        stage tokens_in
#> 1    1 conversation         5
#> 2    2 conversation        20
```

Since every request is an ordinary
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
an
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
pays for each turn once and an
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
plays a saved conversation back offline.

### One turn at a time

A chat window shows one exchange at a time.
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
sends your turn through
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
and returns the rows the exchange added to `as.data.frame(conv)`: your
turn and the reply, with the same columns. The conversation is an
environment, so the call updates `conv` in place and you keep using the
same object. Here a script client plays the model and gives its canned
replies in order, so the exchange runs offline:

``` r

desk <- hr_script_client(list(
  "Noted: every figure in euros.",
  "Revenue was 4.2 million euros in 2024."
))
chat <- hr_conversation(desk)
hr_chat_turn(chat, "Report every figure in euros.")[, c("id", "role", "sent", "text")]
#>   id      role  sent                          text
#> 1  1      user  TRUE Report every figure in euros.
#> 2  2 assistant FALSE Noted: every figure in euros.
hr_chat_turn(chat, "What was revenue?")[, c("id", "role", "sent", "text")]
#>   id      role  sent                                   text
#> 1  3      user  TRUE                      What was revenue?
#> 2  4 assistant FALSE Revenue was 4.2 million euros in 2024.
```

`sent` describes the last request only. Your turn went out in it; the
reply came back from it, so its `sent` is `FALSE` until the next request
carries it. Read `as.data.frame(chat)` again for the state after a later
turn.

Each turn sends one request. The defaults of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
keep it that way: `condense = "none"`, `ledger = FALSE` and no
summariser. A conversation that summarises old turns or has the model
propose ledger changes adds requests of its own, so
[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
refuses it; use
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
there. A request that fails or that the governor refuses stops with an
error of class `hr_chat_turn_failed`, and your turn is taken out of the
history again, so the next turn carries on from the last reply.

To save the chat, write its report. With the default `text = "none"` the
page lists the turns and what each request carried, without their text,
and with no ledger it has no ledger table:

``` r

page <- hr_trace_html(chat$trace, path = file.path(tempdir(), "chat.html"),
                      conversation = chat)
basename(page)
#> [1] "chat.html"
```

### Masking old turns

A long chat with tool output in it grows until it no longer fits.
`condense = "mask"` keeps it inside its budget: once the history passes
`mask_trigger` (85%) of the budget, the oldest refetchable turns go out
as stubs until the history is at or under `mask_keep` (50%). The budget
is `budget` tokens, or by default the input room
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
gives the model. Here it is 300 tokens, so the example stays short.

The stand-in model is
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md).
It answers each request with the next turn of a script, and each turn
can say what its request must hold (`expect`, in order) and must not
hold (`absent`). A request that breaks its turn stops the run with an
error of class `hr_script_mismatch` naming the turn, so this example
checks itself as it runs. The second turn expects Monday’s log as a stub
and not as text:

``` r

logs <- hr_script_client(list(
  list(reply = "Noted.", expect = c("Monday build log:", "Did the Monday build pass?")),
  list(reply = "Noted.",
       expect = c("You review build logs.", "[turn 1 omitted", "Tuesday build log:",
                  "And Tuesday?"),
       absent = "Monday build log:"),
  list(reply = "Noted.", match = "turn 1",
       expect = c("Monday build log:", "[turn 4 omitted"))
))
chat <- hr_conversation(logs, system = "You review build logs.", condense = "mask",
                        budget = 300, mask_recent = 2)
hr_add_turn(chat, paste("Monday build log:", strrep("step passed; ", 40)),
            origin = "tool", title = "build log, Monday")
hr_say(chat, "Did the Monday build pass?")$ok
#> [1] TRUE
hr_add_turn(chat, paste("Tuesday build log:", strrep("step passed; ", 39), "step 40 failed."),
            origin = "tool", title = "build log, Tuesday")
hr_say(chat, "And Tuesday?")$ok
#> [1] TRUE
```

The second request passed 255 tokens, so Monday’s log went out as a
stub:

``` r

logs$calls()[[2]]$messages[[2]]$content
#> [1] "[turn 1 omitted: \"build log, Monday\" (128 tokens from a tool). Ask for turn 1 by id to see it again.]"
as.data.frame(chat)[, c("id", "origin", "tag", "tokens", "sent", "masked")]
#>   id    origin         tag tokens  sent masked
#> 1  0    system      pinned      8  TRUE  FALSE
#> 2  1      tool refetchable    128  TRUE   TRUE
#> 3  2      user      pinned      9  TRUE  FALSE
#> 4  3 assistant    verbatim      5  TRUE  FALSE
#> 5  4      tool refetchable    130  TRUE  FALSE
#> 6  5      user      pinned      6  TRUE  FALSE
#> 7  6 assistant    verbatim      5 FALSE  FALSE
```

The stub names the turn’s id, its title, how many tokens it left out and
who wrote them, so the model can see what is missing and ask for it. The
title is the one you gave
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
or else the start of the turn’s first line. The stored turn is whole,
and
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
returns it:

``` r

substr(hr_turn(chat, 1), 1, 40)
#> [1] "Monday build log: step passed; step pass"
```

These turns are never masked:

- pinned turns, the system prompt included;
- turns whose tag is not in `mask_tags`, which holds only
  `"refetchable"` unless you add `"verbatim"`, so replies are masked
  only when you ask, and then whole;
- the turns added since the last request that got a reply: that reply,
  any turns you added and your new turn;
- the newest `mask_recent` turns (4 by default);
- a turn your new turn names, as in “turn 1”, “turns 1 and 3” or “turns
  1 to 3”.

Naming a masked turn sends it whole again.
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
does the same from R. The turn is sent whole in the next request
whatever the trigger says, and later it is masked again only after the
turns that were never unmasked:

``` r

hr_say(chat, "Show me turn 1 again.")$ok
#> [1] TRUE
as.data.frame(chat)[, c("id", "origin", "tokens", "sent", "masked")]
#>   id    origin tokens  sent masked
#> 1  0    system      8  TRUE  FALSE
#> 2  1      tool    128  TRUE  FALSE
#> 3  2      user      9  TRUE  FALSE
#> 4  3 assistant      5  TRUE  FALSE
#> 5  4      tool    130  TRUE   TRUE
#> 6  5      user      6  TRUE  FALSE
#> 7  6 assistant      5  TRUE  FALSE
#> 8  7      user     10  TRUE  FALSE
#> 9  8 assistant      5 FALSE  FALSE
```

Turn 1 went out whole, and the history passed the trigger again, so
Tuesday’s log took its place as a stub. The script’s third turn checked
both. All three turns were played and none was broken:

``` r

logs$remaining()
#> [1] 0
logs$expect_failures()
#> [1] turn    problem
#> <0 rows> (or 0-length row.names)
```

With `on_mismatch = "collect"`, a broken expectation is recorded and the
reply goes out as scripted. Send the third request again to a turn that
expects Monday’s log to stay out, and it finds the log in message 2:

``` r

check <- hr_script_client(list(list(absent = "Monday build log:")),
                          on_mismatch = "collect")
hr_call(check, logs$calls()[[3]]$messages)$ok
#> [1] TRUE
check$expect_failures()
#>   turn                                                               problem
#> 1    1 "Monday build log:" is in message 2, and should not be in the request
```

Each change is a step in the trace, with the turns, the epoch and the
tokens saved or added:

``` r

changes <- Filter(function(s) startsWith(s$label, "conversation."), chat$trace$steps)
t(vapply(changes, function(s) c(label = s$label, epoch = s$detail$epoch,
                                turns = paste(s$detail$turns, collapse = ", ")),
         character(3)))
#>      label                 epoch turns
#> [1,] "conversation.mask"   "1"   "1"  
#> [2,] "conversation.unmask" "2"   "1"  
#> [3,] "conversation.mask"   "3"   "4"
```

A masked turn stays masked in the requests after it. The requests change
only at these steps, when the history passes the trigger or a turn is
unmasked. In between, each request starts with the messages of the one
before it, byte for byte, so a provider’s prompt cache keeps matching.
Each change starts a new epoch. If the turns that may not be masked hold
more than the budget,
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
warns with class `hr_pins_overflow` (a subclass of
`hr_conversation_unfit`) and sends the history as it is.

### A decisions ledger

Masking keeps a long chat inside its budget, but a requirement stated in
turn 1 and changed in turn 9 lives in two places. `ledger = TRUE` gives
the conversation an itemised ledger of what it has settled:
requirements, decisions, facts and open questions. Each item has an id,
its text, a status, the ids of the turns it rests on, and optionally a
reason and an option the conversation rejected. Each request carries the
active items and open questions as one message right before your new
turn.

You change the ledger one delta at a time.
[`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
adds an item,
[`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
changes one, and
[`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
replaces one and marks the old item `"superseded"`. Nothing is rewritten
whole and nothing is deleted:

``` r

notes <- hr_script_client(list(
  "Noted.",
  "Noted.",
  list(reply = "Noted.",
       expect = c("Decisions ledger:",
                  "[2] Report every figure in US dollars. (turn 3; rejected: euros)",
                  "What was revenue?"),
       absent = "[1] Report every figure in euros.")
))
deal <- hr_conversation(notes, ledger = TRUE)
hr_say(deal, "Report every figure in euros.")$ok
#> [1] TRUE
hr_ledger_add(deal, "Report every figure in euros.", turns = 1)
hr_say(deal, "Change of plan: US dollars, please.")$ok
#> [1] TRUE
hr_ledger_supersede(deal, 1, "Report every figure in US dollars.", turns = 3,
                    rejected = "euros")
hr_say(deal, "What was revenue?")$ok
#> [1] TRUE
hr_ledger(deal)[, c("id", "text", "status", "superseded_by")]
#>   id                               text     status superseded_by
#> 1  1      Report every figure in euros. superseded             2
#> 2  2 Report every figure in US dollars.     active            NA
```

The third request carried the new item and left the old one out: a
superseded item leaves the request, with no note telling the model to
ignore it. It stays in
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md),
and each change is a `"conversation.ledger"` step in the trace:

``` r

hr_ledger(deal, "deltas")[, c("seq", "by", "op", "id", "new_id", "applied")]
#>   seq     by        op id new_id applied
#> 1   1 caller       add NA      1    TRUE
#> 2   2 caller supersede  1      2    TRUE
```

The ledger is not a turn, and the history never stores it. Each request
carries it once, right before your newest turn, and leaves out the copy
the previous request carried. A provider’s prompt cache therefore
matches only up to where the previous request put the ledger: your
previous turn, its reply and the ledger are billed uncached on every
request. With a ledger on, a request no longer starts with the messages
of the one before it. Under masking its tokens count toward the trigger,
and it is never masked.

#### Proposals from the model

[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
sends one request that asks the model for deltas in a fixed JSON form,
showing it the ledger and the turns added since the last proposal.
`ledger_propose = TRUE` makes
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) do
this after every reply. Code checks each delta before it applies any. A
delta is rejected, and recorded with the reason, when it cites no turn
or a turn that does not exist, names an item that does not exist or is
already superseded, touches an item you locked, or changes a pinned
requirement. A pinned requirement is an item that rests on a pinned turn
you wrote. The model may cite more turns for it, but may not change its
text or status or supersede it, even when it cites a later turn of
yours: code cannot tell whether that turn changes the requirement. To
change one, edit the item yourself with
[`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
or
[`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).

``` r

propose <- function(...) {
  one <- function(d) jsonlite::toJSON(d, auto_unbox = TRUE, null = "null")
  sprintf('{"deltas": [%s]}', paste(vapply(list(...), one, ""), collapse = ", "))
}
delta <- function(op, id = NULL, text = NULL, turns) {
  list(op = op, id = id, text = text, status = NULL, turns = I(turns), reason = NULL,
       rejected = NULL)
}
model <- hr_script_client(list(
  "Noted.",
  propose(delta("add", text = "Report every figure in euros.", turns = 1),
          delta("add", text = "Keep every table under ten rows.", turns = 1)),
  "Revenue was 4.2 million euros.",
  propose(delta("supersede", 1, "Report every figure in US dollars.", turns = 4),
          delta("edit", 2, "Tables may be any length.", turns = 3))
))
auto <- hr_conversation(model, ledger = TRUE, ledger_propose = TRUE)
hr_say(auto, "Report every figure in euros. Keep every table under ten rows.")$ok
#> [1] TRUE
hr_ledger_edit(auto, 2, lock = TRUE)
hr_say(auto, "What was revenue?")$ok
#> [1] TRUE
proposed <- hr_ledger(auto, "deltas")
proposed[, c("by", "op", "id", "applied")]
#>       by        op id applied
#> 1  model       add NA    TRUE
#> 2  model       add NA    TRUE
#> 3 caller      edit  2    TRUE
#> 4  model supersede  1   FALSE
#> 5  model      edit  2   FALSE
proposed$why[!proposed$applied]
#> [1] "item 1 is a pinned requirement; a proposal may not change its text or status or supersede it"
#> [2] "item 2 is locked by the caller"
```

The second proposal tried to swap euros for dollars, citing turn 4, a
reply, and to change the table rule you locked. Code rejected both, and
the ledger kept your words. It would have rejected the swap had it cited
your turn 3 as well. A proposal whose reply is not the JSON asked for,
or whose request fails or is refused, changes nothing; the next proposal
shows the same turns again.

### Restarting from one message

Masking and the ledger keep the old turns and send less of them. A
restart drops them from the requests altogether.
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md)
starts a fresh request history: from the next request on, one user
message after the system prompt stands in for the turns it covers. It
joins your pinned turns, word for word, the ledger as it stands, and a
note of what it left out, by turn id. The last reply and anything added
after it follow the message whole.

``` r

fresh <- hr_script_client(list(
  "Noted.",
  "Noted.",
  "Noted.",
  list(reply = "Revenue was 4.6 million US dollars.",
       expect = c("You answer questions about the accounts.",
                  "This conversation was restarted after turn 6.",
                  "[turn 1] Report every figure in euros.",
                  "[turn 6] Change of plan: US dollars, please.",
                  "Decisions ledger:", "What was revenue?"),
       absent = "Sales table")
))
long <- hr_conversation(fresh, system = "You answer questions about the accounts.",
                        ledger = TRUE)
hr_say(long, "Report every figure in euros.")$ok
#> [1] TRUE
hr_ledger_add(long, "Report every figure in euros.", turns = 1)
hr_add_turn(long, "Sales table: 2023, 3.9 million; 2024, 4.2 million.", origin = "tool")
hr_say(long, "Compare the two years.")$ok
#> [1] TRUE
hr_say(long, "Change of plan: US dollars, please.")$ok
#> [1] TRUE
hr_ledger_supersede(long, 1, "Report every figure in US dollars.", turns = 6,
                    rejected = "euros")
restart <- hr_restart(long)
cat(restart$text)
#> This conversation was restarted after turn 6. Its earlier turns are not sent again; this message carries what they settled.
#> 
#> What the user wrote, word for word, oldest first:
#> [turn 1] Report every figure in euros.
#> [turn 4] Compare the two years.
#> [turn 6] Change of plan: US dollars, please.
#> 
#> Decisions ledger: what this conversation has settled so far, each item with the turns it rests on.
#> [2] Report every figure in US dollars. (turn 6; rejected: euros)
#> 
#> Left out of this message: turns 2 and 5 from the assistant; turn 3 from a tool.
```

The next request is four messages: the system prompt, the restart
message, the last reply and your new turn. The script checked that the
sales table stayed out:

``` r

hr_say(long, "What was revenue?")$ok
#> [1] TRUE
vapply(fresh$calls()[[4]]$messages, function(m) m$role, "")
#> [1] "system"    "user"      "assistant" "user"
as.data.frame(long)[, c("id", "origin", "tag", "sent")]
#>    id    origin         tag  sent
#> 1   0    system      pinned  TRUE
#> 2   1      user      pinned  TRUE
#> 3   2 assistant    verbatim FALSE
#> 4   3      tool refetchable FALSE
#> 5   4      user      pinned  TRUE
#> 6   5 assistant    verbatim FALSE
#> 7   6      user      pinned  TRUE
#> 8   7 assistant    verbatim  TRUE
#> 9   8      user      pinned  TRUE
#> 10  9 assistant    verbatim FALSE
```

Only turns you wrote are carried, by origin. Text a tool or the harness
put in stays out even when it is pinned, so it never passes for your
words. The message carries your words as you wrote them, euros included;
the ledger beside it and the newer turn carry the correction.
Requirements that arrived over many turns reach the model joined in one
message.

Your turns are chosen newest first within `restart_chars` characters
(8,000 by default). Each turn that fits goes in whole, and the first
that does not ends the choice, so an older turn never comes without the
newer ones that may correct it. If the newest alone is over the limit,
it is cut at a word and marked, but only when the cut keeps at least 400
characters; otherwise, as for a long turn with no space in that room, it
is left out, since a fragment can reverse the meaning of the whole. A
reply that was cut off at the output cap gets a fixed line that says it
did not complete.

The stored history does not change, and
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
still returns every turn. A later restart is built from the whole
history again, not from the message before it. Each restart starts a new
epoch and is a `"conversation.restart"` step in the trace:

``` r

step <- Filter(function(s) s$label == "conversation.restart", long$trace$steps)[[1]]
step$detail[c("restart", "epoch", "through", "carried", "left_out", "tokens")]
#> $restart
#> [1] 1
#> 
#> $epoch
#> [1] 1
#> 
#> $through
#> [1] 6
#> 
#> $carried
#> [1] 1 4 6
#> 
#> $left_out
#> [1] 2 3 5
#> 
#> $tokens
#> [1] 144
```

`restart_trigger` makes
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
restart by itself: a request that passes that share of the budget, after
masking, is rebuilt from a restart before it goes out. As with masks,
the restart counts only once the request gets a reply, so a failed
request leaves the conversation as it was. The request after a restart
carries the ledger once, inside the restart message; once the ledger
changes, each request carries it again before your turn, as it then
stands.

### Summarising old turns

Masking leaves a turn out whole. `condense = "summary"` puts something
in its place: once the history passes `summary_trigger` (85%) of the
budget, segments of old turns go out as summaries a model writes, oldest
first, until the history is at or under `summary_keep` (50%). This is
the one mode in which a model decides what a request keeps, and it is
off by default. A summary is lossy: it can drop a figure or state one
the turns never held, and each summary is an extra request. Use it when
you want to compare it with masking, or when what you need to fold away
cannot be fetched again.

The summariser is chosen apart from the conversation. `summary_client`
is any client: another provider, an
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
function, an agent. `summary_model` is the model id it runs under, and
`summary_effort` and `summary_max_output` set its effort and output cap.
With neither client nor model, the conversation’s own writes the
summaries. Here the summariser is a second scripted client, under a
cheap model registered for the example. Its script checks that it sees
the Monday log under its turn id, and never the system prompt or your
question:

``` r

# Illustrative figures, in USD per million tokens.
hr_register_model("small-summariser", context_window = 8000, max_output = 200,
                  input_usd = 0.1, output_usd = 0.4)
reviews <- hr_script_client(list(
  list(reply = "Noted.", expect = "Monday build log:"),
  list(reply = "Noted.",
       expect = c("You review build logs.", "[Summary of turn 1", "Tuesday build log:",
                  "And Tuesday?"),
       absent = "Monday build log:")
))
writer <- hr_script_client(list(
  list(reply = "[turn 1] The tool's log for Monday: 40 steps, all passed.",
       expect = c("Keep every figure", "[turn 1, from a tool]", "Monday build log:"),
       absent = c("You review build logs.", "Did the Monday build pass?"))
))
folded <- hr_conversation(reviews, system = "You review build logs.",
                          condense = "summary", budget = 300, summary_recent = 2,
                          summary_client = writer, summary_model = "small-summariser")
hr_add_turn(folded, paste("Monday build log:", strrep("step passed; ", 40)),
            origin = "tool")
hr_say(folded, "Did the Monday build pass?")$ok
#> [1] TRUE
hr_add_turn(folded, paste("Tuesday build log:", strrep("step passed; ", 39), "step 40 failed."),
            origin = "tool")
hr_say(folded, "And Tuesday?")$ok
#> [1] TRUE
```

The second request passed the trigger, so the Monday log went out as one
user message that names the turn it stands for:

``` r

cat(reviews$calls()[[2]]$messages[[2]]$content)
#> [Summary of turn 1, written by a summariser. The turns are stored whole; ask for a turn by id to see it again.]
#> [turn 1] The tool's log for Monday: 40 steps, all passed.
as.data.frame(folded)[, c("id", "origin", "tag", "tokens", "sent", "summarised")]
#>   id    origin         tag tokens  sent summarised
#> 1  0    system      pinned      8  TRUE      FALSE
#> 2  1      tool refetchable    128  TRUE       TRUE
#> 3  2      user      pinned      9  TRUE      FALSE
#> 4  3 assistant    verbatim      5  TRUE      FALSE
#> 5  4      tool refetchable    130  TRUE      FALSE
#> 6  5      user      pinned      6  TRUE      FALSE
#> 7  6 assistant    verbatim      5 FALSE      FALSE
```

A segment is a run of consecutive turns that may be summarised. Under
the default `summary_tags` a reply ends a run; with `"verbatim"` added,
one summary can stand for a reply and the tool output after it. A turn
of yours ends a run, since pinned turns are never summarised and never
sent to the summariser. `summary_segment = k` cuts a run into segments
of at most `k` turns. The rules that keep a turn whole under masking
keep it whole here: pinned turns, turns outside `summary_tags`, the
newest batch, the newest `summary_recent` turns (4 by default) and a
turn your new turn names. A masked turn is not summarised either.

The summary request is a request like any other, in the conversation’s
trace under `"conversation.summarise"` and held to its governor. It is
priced as the summariser’s model:

``` r

as.data.frame(folded$trace)[, c("step", "stage", "model", "tokens_in", "usd")]
#>   step                  stage            model tokens_in      usd
#> 1    1           conversation       mock-model       145 0.00e+00
#> 2    2 conversation.summarise small-summariser       274 3.62e-05
#> 3    3           conversation       mock-model       210 0.00e+00
```

The summariser sees a fixed prompt, quoted in
[`?hr_conversation`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
that tells it to keep every figure, quote, id, name, date, unit and
constraint as the turns write it and to say which turn each point comes
from. The conversation caches each summary by its request, so a segment
is summarised once: drop a summary and need it again, and it costs no
request. A summary is used only when it is shorter than the turns it
stands for. A summary request that is refused, fails or is cut off at
its output cap leaves the turns whole, adds a
`"conversation.summary_failed"` step with the reason, and the
conversation goes on.

The stored turns do not change.
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
returns the Monday log, and
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
or naming the turn in your next message, drops the summary and sends
every turn it stood for whole again:

``` r

hr_unmask(folded, 1)
as.data.frame(folded)$summarised
#> [1] FALSE FALSE FALSE FALSE FALSE FALSE FALSE
```

Summaries change the requests at the points masks do: when the history
passes the trigger and when a summary is dropped. Each change breaks a
provider’s prompt cache from the first changed message, starts a new
epoch, and is a `"conversation.summary"` or
`"conversation.summary_drop"` step in the trace.

`condense = "mask_then_summary"` masks first, under the `mask_`
settings, and summarises only when the history is still over
`summary_trigger`. With the default `mask_tags` and `summary_tags`, both
`"refetchable"`, that leaves little to summarise. The useful split masks
tool output and summarises replies: `summary_tags = "verbatim"`.

To fold the model’s replies as well as tool output, add `"verbatim"` to
`summary_tags`. The trade-off is the figures and quotes in those
replies: a summary keeps the ones the summariser kept, and a figure it
drops is gone from every later request until you drop the summary. Your
own turns stay pinned and whole either way; tag a turn `"verbatim"` or
`"refetchable"` if you want it folded.

### Rewording under each mode

Masking leaves a turn out whole and says so. The numbers you set and the
tags pick the turns, and no turn is reworded. The stored history never
changes, so
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) and
[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
show every turn as it was added. The ledger adds a message and leaves
the turns alone; a model’s proposals reach it only through the checks
above. A restart quotes your words and leaves every other turn out
whole, by rules in code.

Summaries are the exception, and only when you ask for them: a model
rewords the turns a segment holds. Code still decides which turns it may
see. Pinned turns, your own words by default, are never sent to the
summariser and never summarised, so your requirements reach every
request in your own words.

### The cost of each mode

Each mode trades the tokens a request carries against extra requests and
breaks in the provider’s prompt cache. A cache matches a request up to
its first changed message, so a request that repeats the one before it
and adds to the end is billed mostly at the cached rate.

| Mode | Extra requests | What every later request carries | Prompt cache |
|----|----|----|----|
| `"none"` | none | the whole history, growing each turn | matches, since each request extends the one before |
| `"mask"` | none | a stub of a few tokens in place of each masked turn | breaks once per mask or unmask |
| `"summary"` | one per segment, at the summariser’s price, cached so a segment is summarised once | one summary per segment | breaks once per new or dropped summary |
| ledger | none; one per turn with `ledger_propose = TRUE` | the active items, right before your turn | matches up to where the previous request put the ledger, so the previous turn, its reply and the ledger are uncached |
| restart | none | the restart message in place of the turns it covers | breaks once per restart |

The trace holds the figures for your own run:
`as.data.frame(conv$trace)` gives the `tokens_in`, `tokens_cached` and
`usd` of each request, the summariser’s under
`"conversation.summarise"`, and the notes say where each mode changed
the requests.

To see what each request carried, write the conversation as a page with
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md):
`hr_trace_html(conv$trace, conversation = conv)`. It lists the turns,
then for each request the turns it sent whole, as a stub, inside a
summary or quoted in a restart’s message, and the ledger when the
conversation keeps one. Turn text appears only with
`text = "collapsed"`. “A report of a run” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
describes the page.

### Checking what condensing loses

A cheaper request is worth having only if the reply still holds what the
earlier turns settled. harnessr treats every condensing step as lossy
until a check outside the model shows otherwise, and a model judge is
itself a model, so the check plants values it can find again by exact
match.

[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
builds that check for a conversation. It scripts one dialogue: a rule in
your first turn (“end every answer with the project code”), then one
round per fact, each a tool’s site report added with
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
and a turn of yours. Some facts are in the reports and some in your own
words; a lure states the same measure for a near-namesake (“the Harbour
depot annexe”) with another value; and one value stated in the first
report is corrected in your last turn. Each item replays the dialogue
and asks about one planted value.

``` r

chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
chk
#> <hr_dialogue_check> 1 dialogue(s), 5 item(s): 2 fact, 1 lure, 1 correction, 1 requirement
#>   each item replays 5 user turn(s) and asks one question
#>   arms: none, mask, summary, mask_then_summary, restart
chk$items[, c("item", "kind", "source", "answer", "lure", "superseded")]
#>              item        kind source  answer  lure superseded
#> 1        g1.lure1        lure   tool   3,565 4,120       <NA>
#> 2        g1.fact2        fact   user  10,237  <NA>       <NA>
#> 3        g1.fact3        fact   tool    42.5  <NA>       <NA>
#> 4  g1.correction4  correction   user     321  <NA>        264
#> 5 g1.requirement5 requirement   user PX-4101  <NA>       <NA>
```

`chk$arms` holds one arm per mode for
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md):
`"none"`, the ceiling, then `"mask"`, `"summary"`, `"mask_then_summary"`
and `"restart"`. Each gets a budget of 60% of the dialogue’s own tokens
(`budget_share`), so every mode has to condense partway through.
Arguments of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
given to the check reach every arm; here a second client writes the
summaries. The stand-in model answers from what it was sent, with the
last value it can see for the place asked about, and the stand-in
summariser keeps every sentence that holds a figure:

``` r

reader <- hr_mock_client(function(messages, params) {
  text <- paste(vapply(messages, function(m) m$content, ""), collapse = "\n")
  ask <- messages[[length(messages)]]$content
  code <- regmatches(text, regexpr("PX-[0-9]+", text))
  place <- regmatches(ask, regexpr("(?<=of the |to the |did the )[A-Z][A-Za-z ]+?(?= have|[?])",
                                   ask, perl = TRUE))
  if (!length(place)) return(paste("Noted.", code))
  hits <- regmatches(text, gregexpr(paste0(place, " (was|came to) [0-9.,]+"), text))[[1]]
  paste(if (length(hits)) hits[length(hits)] else "Not stated.", code)
})
keeper <- hr_mock_client(function(messages, params) {
  turns <- vapply(messages[-1], function(m) m$content, "")
  sentences <- unlist(strsplit(turns, "(?<=[.])\\s+", perl = TRUE))
  paste(grep("[0-9]", sentences, value = TRUE), collapse = " ")
})
chk <- hr_dialogue_check(n_facts = 4, n_lures = 1, summary_client = keeper)
bench <- suppressWarnings(hr_benchmark(chk$arms, chk$reference, runs = 1, client = reader,
                                       scorer = chk$scorer))
hr_dialogue_summary(chk, bench)
#>                 arm fact_recall tool_recall lure_rate correction_won
#> 1              none         1.0           1         0              1
#> 2              mask         0.5           0         0              1
#> 3           summary         1.0           1         0              1
#> 4 mask_then_summary         0.5           0         0              1
#> 5           restart         0.5           0         0              1
#>   requirement_kept tokens_in usd summaries summaries_failed runs
#> 1                1      2431   0         0                0    5
#> 2                1      1693   0         0                0    5
#> 3                1      2811   0         3                0    5
#> 4                1      1693   0         0                0    5
#> 5                1      1495   0         0                0    5
```

| Column | What it gives |
|----|----|
| `fact_recall` | the share of replies to fact, lure and correction questions that hold the planted value |
| `tool_recall` | the same, over the values only a site report stated |
| `lure_rate` | the share of replies to lure questions that took the annexe’s value |
| `correction_won` | the share of replies to correction questions that gave the corrected value and not the old one |
| `requirement_kept` | the share of replies to the requirement question that still carried the project code |
| `tokens_in` | the mean input tokens of one replayed dialogue, the summariser’s requests included |
| `summaries` | the mean number of summaries a run made |
| `summaries_failed` | the mean number of summary requests that gave none |

What each mode kept here:

- Masking and the restart lost the values of the site reports. The
  reports went out as stubs or were left out, and this stand-in’s
  replies never repeated a figure. A real model’s replies may repeat the
  figures, and the check measures whether they do.
- `"mask_then_summary"` lost them too, since masking ran first and left
  the summariser nothing to fold.
- The summaries kept them, because this summariser keeps every figure. A
  real one may not.
- Your own words survived every mode, since pinned turns are never
  condensed and a restart carries them.

A failed summary does not fail the run, so a summary arm whose
summariser always fails scores like the ceiling. Check `summaries` and
`summaries_failed` before you read its recall.

The scorer folds case, spaces and thousands separators and looks for
each value as a whole number, so “41.3” is not found in “141.3”. No
model judges a reply.

To fold the model’s replies too in the comparison, add
`summary_tags = c("refetchable", "verbatim")`. To compare a ledger the
model keeps, add `ledger = TRUE, ledger_propose = TRUE`.

The stand-in numbers prove only that the arms run. Run the check against
your own model, with your key, at five runs or more. The source
repository has a script for it, which the installed package leaves out.
Clone <https://github.com/elkronos/harnessr>, install the package from
the clone, and run this in its top folder:

    Rscript dev/run-dialogue-check.R --model=claude-haiku-5-5 --out=~/harnessr-runs/dialogue \
      --runs=5 --max-calls=6000

It caps the run with a governor (`--max-calls`, `--max-usd`), refuses an
output folder inside a git checkout, and writes `summary.csv`, the runs
and the planted items to a dated folder. Each item replays the whole
dialogue, so five runs send about 2,800 requests plus the summariser’s,
hence the higher `--max-calls`. The script’s own default is two runs,
about 1,100 requests: a first pass, below the five runs a benchmark
report needs before it gives intervals. The top of the script lists the
options, such as `--summary-model`. Read the arms against the ceiling
and against each other, and set your bar before you look: for example, a
lower bound on fact recall of at least 0.90, an upper bound on lure
intrusion of at most 0.05 and a lower bound on correction uptake of at
least 0.80. Those figures are a choice, not a measured threshold. Every
mode stays off by default.

## Context strategies

A run that calls tools builds its own message list: tool calls, their
results and the model’s replies.
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
runs a context strategy on such a list and returns what the next request
should carry. It leaves the list you give it unchanged, so keep the full
history and apply the strategy again before each request. Four
strategies for a message list are built in:

- `"none"` sends every message as it is.
- `"clear_tool_outputs"` replaces the oldest tool results with a stub
  that keeps the call’s id, so the model can call the tool again.
- `"clear_then_summary"` clears first, and if the messages are still
  over `keep`, folds the oldest into one summary written by `client` (by
  `summary_model` when you give one). It decides the trigger once, on
  the messages you give it, so clearing that brings them under `trigger`
  but not under `keep` does not stop the fold. Without a client, or when
  the summary request fails, is cut off at its output cap
  (`summary_max_output`, or the client’s own) or comes back no shorter
  than what it would replace, it stops after clearing and says so in an
  event with choice `"summary_skipped"`. `summary_effort` sets the
  reasoning effort of the summary request, none by default, and
  `summary_prompt` replaces its instructions.
- `"state_snapshot"` first clears the results a later call made stale,
  by three rules. A result is stale when a later call is the same call
  again (the same tool with the same arguments), or when its call named
  a file in `path` and a later call of a write tool (`write_tools`,
  `"edit"` and `"create"` by default) names the same file. A test run
  (`test_tools`, `"run_tests"` by default) is stale only when the same
  test run came later: a run of other tests does not replace it, and two
  reads of different line ranges of one file both stay. If the messages
  are still over `keep`, the oldest results go too. Then one message
  states where the work stands: each file the calls touched, with the
  last call on it, and the start of the last test run’s result. A new
  snapshot replaces the one before.

A strategy acts only once the messages pass `trigger` (0.7) of `budget`
tokens, and cuts until they are at or under `keep` (0.5). The system
message and the newest `recent` (4) messages are never cut, and a tool
result always goes with the call it answers.
[`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
holds the rules a run must keep; when a strategy changes the messages,
it restates them in one message at the end, and drops an older
restatement first.

``` r

history <- list(
  list(role = "system", content = "You fix bugs in an R package."),
  list(role = "user", content = "The tests fail. Find out why.", source = "task"),
  list(role = "assistant", content = "",
       tool_calls = list(list(id = "c1", name = "run_tests", arguments = "{}"))),
  list(role = "tool", tool_call_id = "c1", source = "tool:run_tests",
       content = paste(sprintf("test %d ... ok", 1:60), collapse = "\n")),
  list(role = "assistant", content = "",
       tool_calls = list(list(id = "c2", name = "read_file",
                              arguments = '{"path": "R/add.R"}'))),
  list(role = "tool", tool_call_id = "c2", source = "tool:read_file",
       content = "add <- function(a, b) a - b"),
  list(role = "assistant", content = "add() subtracts. I will fix it."))
tr <- hr_trace()
out <- hr_context_apply("clear_tool_outputs", history, budget = 600, recent = 2,
                        constraints = hr_constraints("Never edit files under tests/."),
                        trace = tr)
str(out[c("changed", "tokens_before", "tokens_after")])
#> List of 3
#>  $ changed      : logi TRUE
#>  $ tokens_before: int 467
#>  $ tokens_after : int 136
out$messages[[4]]$content
#> [1] "[Tool output cleared: the result of call c1, 382 tokens, was left out to save room. Call the tool again to see it.]"
cat(out$messages[[length(out$messages)]]$content)
#> Constraints that still hold:
#> - Never edit files under tests/.
```

The test log went out as a stub, the file the model read last stayed
whole, and the constraint came back at the end. A message may carry a
`source`, such as `"task"` or `"tool:bash"`:
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
keeps it and never sends it. Given a trace, it records each change as a
compaction event that counts the sources left:

``` r

tr$steps[[1]]$detail$sources
#> [1] "system 1, task 1, assistant 3, tool:run_tests 1, tool:read_file 1, constraints 1"
```

[`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
caps one tool output before it joins the history, at 2,000 tokens by
default. It keeps whole lines from the start and the end and puts a line
between them that says how much was cut; with `dir`, it writes the full
output to a file there and names the file in that line:

``` r

log <- paste(sprintf("test %d ... ok", 1:400), collapse = "\n")
capped <- hr_observation_cap(log, 60)
attributes(capped)[c("truncated", "tokens")]
#> $truncated
#> [1] TRUE
#> 
#> $tokens
#> [1] 2621
```

A conversation’s condense modes run through the same kind of module,
each as a strategy’s conversation method, and send the requests
described in [Conversations](#conversation).
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
with `"context_strategy"` therefore lists a fifth, `"summary"`, a
conversation’s summary mode.
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
adds a strategy of your own (see
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)).

The coding agent applies a strategy before each step. Three settings of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
choose it: `context.strategy` (`"clear_tool_outputs"`, or
`"clear_then_summary"`, `"state_snapshot"` or `"none"`),
`context.trigger_fraction` (0.7, from 0.5 to 0.95) and
`context.max_tokens` (240,000, or `"window"` for the model’s whole
window), the most tokens the agent plans its conversation for.
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
shows how to set them, and
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
covers the agent.

Seven more say what a compaction leaves: `context.keep_fraction` (0.5,
the share of the plan it cuts down to), `context.keep_recent` (4, the
newest messages it never cuts), `context.keep_steps` (0; the newest
whole steps it never cuts, a reply with its tool results),
`context.summary_max_tokens` (unset, the client’s own cap),
`context.summary_effort` (`"provider_default"`, which sends none),
`context.restate_constraints` (`TRUE`: the agent repeats the hard
constraints after a compaction) and `context.restate_task` (`TRUE`: it
repeats the original task with them).

To see what another strategy would have sent on a run you already
recorded, without calling a model, see “Another context strategy,
offline” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
it covers
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
and
[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md).
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
which reads back the text a compaction took out of a run, is in “What
did each module change?” there.

## The document layer builds on this

The readers size their prompts with
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md).
A read takes a policy as the `context_policy` setting of
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md):
`refine` fits its draft and excerpt with
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
and the merges, `hierarchical` and `preview` cut their pieces with
[`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md).
“What a request keeps” in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
covers the setting. A write-up takes one as the `context_policy`
argument of
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
for its gaps and its merges; the synthesis settings in
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
cover it.

## Next

- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  the calls these prompts go into, and the trace that records them.
- [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md):
  the context windows and output caps the budget reads, and how tokens
  are counted.
- [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md):
  the reasoning effort that a cut can raise.
- [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md):
  steps and chains, where a summary step like the one above runs.
- [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md):
  the readers that use these functions on a document.
- [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md):
  the context settings of a coding agent’s run.

## Appendix: choosing the settings

Four options decide how much room
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
leaves for a prompt and what happens when a provider refuses one. Five
more walkthroughs cover a conversation: the tags of its turns, masking,
summaries, the decisions ledger and restarts.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` and
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` list these settings as untested.

These defaults are provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

The defaults that keep a request as you built it, `condense = "none"`,
`ledger = FALSE`, no restart and no summariser, are a design choice: a
condensing mode stays opt-in.

### The margin: `safety_margin`

**What it controls.** The share of the context window
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
leaves unused, 0.10 by default, held to 0 to 0.5. It absorbs the
difference between the local token count and the provider’s. The
spending limits use it too: before a request goes out, its prompt count
is raised by the margin when the governor checks it against
`max_cost_usd` (see
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)).

**Signs it needs changing.** A provider error that a prompt was over the
window means the local count came in under the provider’s by more than
the margin: raise it, or plug in a tokenizer that matches the model (see
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)).
With an exact tokenizer, a smaller margin gives more of the window to
text.

**Where the default came from.** harnessr sets a tenth of the window to
absorb the error of counting tokens locally; nobody has measured that
error against it.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` lists it as untested.

**How to test it.** Compare the input room at each margin you consider,
and the local count of your prompts with the prompt tokens your provider
reports:

``` r

vapply(c(0, 0.05, 0.10, 0.20), function(m) hr_budget("gpt-4o", safety_margin = m)$input,
       numeric(1))
#> [1] 111616 105216  98816  86016
```

### The reply’s reserve: `output_reserve_share` and `min_output_tokens`

**What they control.** When a call to
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
gives no `reserve_output`, the reply’s reserve is `output_reserve_share`
(0.25) of the usable window, raised to at least `min_output_tokens`
(256) and held to the model’s output cap. Whatever the reserve takes,
the prompt cannot use. `min_output_tokens` is also the floor the reserve
drops to when the default reserve leaves no input room. An explicit
`reserve_output` is used as given between 1 token and the model’s output
cap, unless it leaves no input room, in which case it drops to the same
floor. The readers of the document layer give an explicit reserve, their
`max_answer_tokens`, so `output_reserve_share` changes only the budgets
you compute without one, while `min_output_tokens` still sets the floor
theirs drops to.

**Signs they need changing.** The reserve is room set aside in the
window;
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
caps a reply at its own `max_output`. If you send the reserve as that
cap, as the readers do, replies cut off at it (`finish_reason`
`"length"`) point to a larger reserve. A prompt cut while the replies
use a small part of their reserve points to a smaller share, which gives
the prompt the difference.

**Where the defaults came from.** A quarter of the window and a floor of
256 tokens are a guess at the room a short reply needs. Nobody has
measured them.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` lists both as untested.

**How to test them.** See how the input room moves with the share, on
the model you use:

``` r

prev <- hr_options()[c("output_reserve_share", "min_output_tokens")]
room <- vapply(c(0.10, 0.25, 0.40), function(s) {
  hr_options(output_reserve_share = s)
  unlist(hr_budget("gpt-4")[c("input", "output")])
}, numeric(2))
colnames(room) <- c(0.10, 0.25, 0.40)
room
#>         0.1 0.25  0.4
#> input  6635 5529 4424
#> output  737 1843 2948
hr_options(prev)
```

Then run your prompts at the share you pick and check `finish_reason`
and the reply’s token counts in the trace.

### A refused long prompt: `on_overflow`

**What it controls.** The action
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
takes after a provider refuses a prompt as longer than the window (see
[A provider that refuses a long prompt](#overflow)). `"error"`, the
default, returns the failed result. A function of `(messages, info)`
returns a smaller prompt, which is sent once more.

**Signs it needs changing.** Steps whose `overflow` field is set, or
results with `error_class` `"hr_context_overflow"`. Before you add a
retry, compare `estimate_tokens` with `context_window` in those steps:
an estimate well under the window means the local count is off, and a
larger `safety_margin` or a matching tokenizer fixes the cause where a
retry only treats it.

**Where the default came from.** A retry is an extra paid request, so it
is yours to ask for.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"options"` lists the setting as untested.

**How to test it.** Run the requests that overflowed with your function
set, and check the retried steps’ replies against the ones you expect,
as in the example above.

### Turn tags: `tag` and `reply_tag`

**What they control.** The tag of each turn of a conversation: `tag` of
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
for your turn (`"pinned"`), `reply_tag` for the reply (`"verbatim"`),
and `tag` of
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
for a turn you add without sending (`"refetchable"`). A pinned turn is
never masked or summarised, a verbatim turn is reworded only by a
summariser you allow with `summary_tags`, and a refetchable turn is the
first to go. The tags change what is sent when `condense` is not
`"none"` (see [Masking](#set-masking) and [Summaries](#set-summary)),
and at a [restart](#restart) whatever `condense` is: of the turns it
replaces, a restart carries only those you wrote and pinned.

**Signs they need changing.** A turn of yours that pastes a long
document or a tool’s output, which you could send again, is better
tagged `"refetchable"`, or added with
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
beside a short pinned question. A reply whose every line later turns
depend on, such as a list of agreed requirements, can be pinned.

**Where the defaults came from.** Three rules: keep your requirements
whole, carry figures, quotes and IDs as written, and condense first what
can be fetched again. None of them has been compared in harnessr.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` lists all three as untested.

**How to test them.** Check the tags
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) shows for
each turn against what you meant to keep. Under masking, the `masked`
column and the requests in the trace show which turns went out as stubs.

### Masking: `condense` and the `mask_` settings

**What they control.** `condense` of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
is `"none"` by default, which sends the whole history, or `"mask"`;
`"summary"` and `"mask_then_summary"` have their own walkthrough
([Summaries](#set-summary)). Under masking, a history over
`mask_trigger` (0.85) of `budget` (the model’s input room by default) is
masked down to `mask_keep` (0.5) of it. The newest `mask_recent` (4)
turns stay whole, and `mask_tags` (`"refetchable"`) says which turns may
go.

**Signs they need changing.** A conversation whose requests fail as too
long, or whose cost grows with every turn because old tool output rides
along, needs masking. A model that asks again and again for turns by id
needs a larger `mask_recent` or `mask_keep`, or a `"verbatim"` tag on
what it keeps asking for. Many `"conversation.mask"` steps in the trace
mean the gap between `mask_trigger` and `mask_keep` is narrow: each step
breaks the prompt cache, so widen the gap.

**Where the defaults came from.** Masking is off so a request stays the
list you would build by hand. Only refetchable turns are masked, since
you can send them again. The trigger of 0.85, the keep share and the
four recent turns are choices, not measurements. The newest batch is
never masked, since a model that cannot see what it was last given asks
for it again.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` lists all six as untested.

**How to test them.** Run
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
with the settings you consider, such as
`hr_dialogue_check(mask_recent = 8)`, against your model, and compare
the `"mask"` arm with the `"none"` ceiling (see [Checking what
condensing loses](#dialogue-check)). `tokens_in` and `usd` give the cost
of each arm, and the `"conversation.mask"` steps in the runs’ traces
show where the prompt cache broke.

### Summaries: `condense = "summary"` and the `summary_` settings

**What they control.** `condense = "summary"` folds segments of old
turns into summaries once the history passes `summary_trigger` (0.85) of
the budget, down to `summary_keep` (0.5); `"mask_then_summary"` masks
first. The newest `summary_recent` (4) turns stay whole, `summary_tags`
(`"refetchable"`) says which turns may be folded, and `summary_segment`
(`NULL`) caps the turns one summary may stand for. `summary_client`,
`summary_model`, `summary_effort` and `summary_max_output` choose the
summariser; with all four `NULL`, the conversation’s own client and
model write the summaries.

**Signs they need changing.** Turn summaries on to compare them with
masking, or when the turns you need to fold cannot be fetched again.
Replies that miss a figure stated in a summarised turn mean the summary
dropped it: drop the summary with
[`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
keep that turn out of `summary_tags`, or pin it. Many
`"conversation.summary_failed"` steps mean the summariser’s requests are
refused or cut off: check the governor’s limits and
`summary_max_output`. A summariser that costs more than the tokens it
saves, read from the trace’s `"conversation.summarise"` rows, points to
a cheaper `summary_model` or to masking.

**Where the defaults came from.** Summaries are offered beside masking
so the two can be compared, and stay off by default: a summary costs a
request and lets a model decide what later requests keep. The trigger,
keep share and recent turns follow masking’s; `"refetchable"` keeps the
model’s replies whole unless you add `"verbatim"`.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` lists all nine as untested.

**How to test them.**
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
plays one scripted dialogue with requirements and facts planted in early
turns under `"none"`, `"mask"`, `"summary"` and `"mask_then_summary"`,
and checks each reply for the planted values. Pass the summariser and
the `summary_` settings to it, such as `summary_model` or
`summary_tags = c("refetchable", "verbatim")`. `usd` and `tokens_in` in
[`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
give the cost of each arm, the summariser’s requests included, and the
`"conversation.summary"` steps show which turns each summary stood for.

### The ledger: `ledger` and `ledger_propose`

**What they control.** `ledger` of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
is `FALSE` by default. With `TRUE`, the conversation keeps a decisions
ledger and each request carries its active items and open questions.
`ledger_propose` (`FALSE`) makes
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
ask the model for changes after each reply, one more request per turn,
each change checked in code before it applies.

**Signs they need changing.** Replies that drift from a requirement
stated many turns back, or that mix an old value with the one that
replaced it, point to a ledger. A long chat where you cannot keep the
ledger by hand points to `ledger_propose`. Many rejected rows in
[`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md)
with `"deltas"` mean the proposals cost more than they bring: turn
proposals off and write the ledger yourself.

**Where the defaults came from.** A ledger adds a message to every
request and moves the point where the prompt cache stops matching, so it
is off until you ask for it. The model only proposes changes, code
checks each one, and a proposal costs a request, so proposals are off
too.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` lists both as untested.

**How to test them.** Run
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
twice against your model, once as it is and once with
`ledger = TRUE, ledger_propose = TRUE`, and compare `correction_won` and
`lure_rate`: the dialogue plants a rule, a lure and a correction across
its turns. The trace’s `"conversation.ledger_propose"` requests give the
cost of proposals, and the `"conversation.ledger"` steps show what each
one changed.

### Restarts: `restart_trigger` and `restart_chars`

**What they control.** `restart_trigger` of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
is `NULL` by default, so a conversation restarts only when you call
[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md).
A share of the budget, such as 0.9, makes
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
restart first when a request passes it. `restart_chars` (8,000) caps the
characters of your pinned turns a restart message carries.

**Signs they need changing.** A conversation whose replies lose a
requirement stated many turns back, or whose requests keep passing the
budget after masking, points to a restart. Restart notes that list your
own turns as “did not fit” mean `restart_chars` is too small for what
you have said; raise it, or record the requirements in the ledger, which
the message carries whole.

**Where the defaults came from.** A restart drops the model’s own
replies and every tool output from the requests, so it stays off until
you ask for it. The 8,000 characters are about 2,000 tokens, room for
many short requirements, and were not measured; the 400-character floor
for a cut was not measured either.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
with `"conversation"` lists both as untested.

**How to test them.** The `"restart"` arm of
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
plays a scripted dialogue with a rule and a correction planted across
its turns and restarts partway through; compare it with the `"none"`
ceiling, and pass `restart_trigger` or `restart_chars` to the check to
try other values. The `"conversation.restart"` steps show what each
restart carried and left out, and the `tokens_in` of the requests after
it give the saving.

To see what was cut or condensed in a run you have made, go on to
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).
