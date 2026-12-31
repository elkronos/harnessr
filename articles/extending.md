# Extending harnessr

You can replace a part of harnessr with a function of your own. You give
it a name, and use that name where a built-in one would go. The list of
names is called a *registry*. A step of a chain is the simplest case:
you put your function straight into the chain.

## Replace a step with your own

[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
builds a chain that sorts customer messages. It asks a model for the
team, checks that the reply is one of three words, and asks once more
when it is not:

``` r

library(harnessr)
old <- hr_options(verbose = FALSE, embedder = "lexical")

teams <- c("delivery", "billing", "technical")
helper <- hr_mock_client(function(messages, params) {   # plays the model
  prompt <- messages[[length(messages)]]$content
  team <- if (grepl("parcel", prompt)) "delivery" else if (grepl("invoice", prompt)) "billing"
          else "technical"
  if (grepl("Hello", prompt) && !grepl("one word", prompt)) {
    paste("This is for the", team, "team.")
  } else team
})
send <- function(prompt, ctx) {
  res <- hr_call(ctx$client, prompt, trace = ctx$trace)
  if (!res$ok) stop(res$error)
  res$text
}

ask <- hr_step("ask", function(input, ctx) {
  list(message = input, text = send(paste("Which team should answer? Message:", input), ctx))
})
check <- hr_step("check", function(input, ctx) {
  if (!input$text %in% teams) {
    input$text <- send(paste("Name the team in one word. Message:", input$message), ctx)
  }
  input
})
asks_again <- hr_chain(ask, check, name = "asks-again")
```

The second request may not be needed: the reply “This is for the
delivery team.” already names the team. This step finds the name in R.
Given a chain,
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
makes a new one with your step in place of the old one:

``` r

find_team <- hr_step("check", function(input, ctx) {
  named <- teams[vapply(teams, grepl, NA, x = input$text, fixed = TRUE)]
  if (length(named) == 1) input$text <- named
  input
})
finds_it <- hr_chain(asks_again, check = find_team, name = "finds-it")
```

Compare the two on messages whose team you know:

``` r

messages <- c(m1 = "Hello, my parcel has not come.", m2 = "The parcel is damaged.",
              m3 = "Hello, the invoice is wrong.", m4 = "I cannot log in.")
ref <- hr_reference(as.list(messages), labels = c("delivery", "delivery", "billing", "technical"),
                    cluster = names(messages), split = "test")
right <- hr_scorer(function(item, output, label) {
  list(correct = identical(output$text, label), outcome = output$text, failure_kind = NA)
}, name = "right")
bench <- hr_benchmark(list(asks_again, finds_it), ref, runs = 5, client = helper, scorer = right,
                      governor = hr_governor(max_calls = 100, max_cost_usd = 1))
aggregate(cbind(correct, tokens_in, tokens_out) ~ arm, bench, mean)
#>          arm correct tokens_in tokens_out
#> 1 asks-again       1     26.50       10.5
#> 2   finds-it       1     16.75        8.0
```

Both are right on all four messages, and your step uses fewer tokens,
since it never asks again. The stand-in was written to reply this way,
so this shows how to swap a step and compare, and nothing about a real
model.
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
says how many messages you need.

## Which section you need

harnessr has a registry for each of these: extractors, cleaners,
segmenters, readers, embedders, models, steps, verifiers, context
strategies, tools, sandboxes, loops, and the kinds of object in the run
store. It treats your addition as it treats a built-in. A reader of
yours, for example, runs under the same limits, is recorded in the same
trace, and can be compared with a built-in one with
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md).

- A step for a chain or a workflow: the example above, and [Registering
  a step](#registering-a-step) when you want to share it.
- A reader: [Write your own reader](#reading-readers).
- Another document module: “Getting text in: extractors and cleaners” to
  [Using what you registered](#use), which has a table of the functions
  that take each kind.
- A check of what you wrote: [Checking a module against the
  contract](#check).
- A core or coding-agent module: “Registering any kind with
  hr_register()”, then [a tool](#tool), [a verifier](#verifier), [a
  sandbox or a loop](#sandbox-loop), or [a kind of object in the run
  store](#store-kind).
- What a module may do, and whether it fired in a run: [Module
  cards](#cards) and [the contract](#contract).

A part of yours that asks a model has four things to do:

- Send each request with
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  and give it the run’s trace, so that the request is counted and
  recorded (“The trace” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
- Look at `ok` and `refused` in the result, since a limit can refuse a
  request (“Limits and refusals” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
- Ask
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  how long a prompt may be
  ([`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)).
- Pass on the reasoning effort of the run
  ([`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)).

## Setting up

The other examples run offline too.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
returns a client whose handler is an ordinary R function. You can pass
it anywhere a real client goes, and it records every prompt it receives.
Use it to check that your module does what you expect before you pay for
real calls. `embedder = "lexical"`, set above, keeps embedding free and
offline too.

``` r

cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
```

## Getting text in: extractors and cleaners

An extractor turns a file into text blocks. It is a function of
`(path, opts)` that returns a data frame with a `text` column, and
optionally `page`, `section` and `kind`.
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md)
takes the file extensions it claims.

harnessr reads TSV and CSV files already. This one adds JSON Lines, a
file with one JSON record on each line:

``` r

gr_register_extractor("jsonl", "jsonl", description = "JSON Lines, one block per record",
  fn = function(path, opts) {
    records <- lapply(readLines(path, encoding = "UTF-8"), jsonlite::fromJSON)
    text <- vapply(records, function(r) paste(names(r), unlist(r), sep = ": ", collapse = "; "), "")
    data.frame(text = text, kind = "paragraph")
  })

jsonl <- tempfile(fileext = ".jsonl")
writeLines(c('{"region": "north", "revenue": 45.2}', '{"region": "south", "revenue": 51.8}'),
           jsonl)
cat(gr_ingest(jsonl)$text)
#> region: north; revenue: 45.2
#> 
#> region: south; revenue: 51.8
```

When two extractors claim the same extension, the one you registered
last reads the file. So an extractor of yours for `"pdf"` replaces the
built-in one for the session, and no setting is needed.

If your extractor cannot turn some pages into text, list them in
`attr(result, "gr_unread_pages")`. harnessr then marks an answer drawn
from the document as partial, as it does for a PDF page that needed OCR
and did not get it.

A cleaner is a function of `(text, opts)` that returns cleaned text. Its
`stage` sets when it runs:

- `"early"` steps preserve structure, as boilerplate removal does.
- `"late"` steps normalise destructively, as digit stripping does.

Early steps always run before late ones, whatever order you list them
in.

By default a cleaner runs on each text block. A cleaner that looks at
position or repetition across the whole document needs
`scope = "document"`. This one drops everything from an “Appendix”
heading to the end:

``` r

gr_register_cleaner("drop_appendix", stage = "early", scope = "document",
  description = "Cut the text at an Appendix heading",
  fn = function(x, o) sub("(?s)(^|\n)Appendix\\b.*$", "", x, perl = TRUE))

blocks <- c("Revenue rose in 2024.", "Appendix A: methods", "Tables follow here.")
as.character(gr_clean(blocks, steps = c("drop_appendix", "collapse_whitespace")))
#> [1] "Revenue rose in 2024." ""                      ""
```

Run on each block, it would empty the heading’s block and leave the
tables after it.
[`?gr_register_cleaner`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md)
explains how harnessr matches its result back to the blocks.
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
covers the built-in extractors and cleaners.

## Cutting text up: segmenters

A segmenter is a function of `(doc, spec, client, trace)` that returns a
`gr_chunks`. Build that object with
[`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md),
because
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
rejects anything else. The constructor gives your segmenter the same
invariants as the built-ins:

- it drops blank units;
- it assigns `chunk_id` in order;
- it measures tokens and characters;
- it recycles provenance to match.

``` r

gr_register_segmenter("by_bullet", description = "one chunk per bullet",
  fn = function(doc, spec, client, trace) {
    units <- unlist(strsplit(doc$text, "\n(?=[-*])", perl = TRUE))
    new_chunks(units, "by_bullet", spec)
  })

subset(gr_segmenters(), name == "by_bullet")
#>        name cost needs_client          description     calls version contract
#> 1 by_bullet free        FALSE one chunk per bullet by_bullet    <NA>     <NA>
```

[`new_chunks()`](https://elkronos.github.io/harnessr/reference/new_chunks.md)
does not enforce the token cap.
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
checks the cap after your function returns and splits anything
oversized, so the chunks fit even when your segmenter ignores
`spec$max_tokens`. The conformance check later in this guide reports
each chunk that
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
had to split.

Three arguments of
[`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md)
describe what the segmenter spends:

- `cost` is `"free"`, `"embedding"` or `"llm"`, so a UI can warn before
  anything is spent.
- `needs_client = TRUE` marks a segmenter that cannot work without a
  client. Without a client,
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  warns with class `gr_segment_fallback`. Your segmenter should then
  record what it fell back to in its `method` (`"mine->paragraph"`), so
  the downgrade shows in
  [`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md).
- `calls` declares the labels of its model calls, as the next sections
  describe for readers. `character(0)` declares that it makes none.

[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
covers the built-in segmenters.

## Write your own reader

A custom reader is a function of
`(chunks, question, client, spec, trace)` that returns a `gr_answer`,
built with
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md).
This one answers from the longest chunk only. To stay short it does not
budget its prompt, which your own reader should do (the last rule
below):

``` r

gr_register_reader("longest", signature = "one|1|none", cost_calls = "1",
  description = "answer from the longest chunk only",
  calls = "longest.answer",
  cost = function(input_stats, params) hr_cost(calls = 1),
  fn = function(chunks, question, client, spec, trace) {
    d <- chunks$chunks
    i <- which.max(d$tokens)
    res <- hr_call(client, list(list(role = "user",
             content = paste0(d$text[i], "\n\nQuestion: ", question))),
           model = spec$model, max_output = spec$max_answer_tokens,
           temperature = spec$temperature, effort = spec$effort, trace = trace,
           label = "longest.answer")
    new_answer(res$text, "longest", question, d$chunk_id[i], trace,
               partial = !isTRUE(res$ok))
  })

ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
gr_read(ch, "What was revenue?", cl, "longest")$answer
#> [1] "Revenue was 45.2 million dollars."
```

Inside the function, `chunks$chunks` is the data frame of chunks
(`chunk_id`, `text`, `tokens`, `chars`, `page`, `section`, `block_id`).
Your function must follow four rules:

- Send every request through
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with the client you were given, never one you construct, and pass it
  the `trace`. Through the trace,
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  counts, prices and limits your calls (“The trace” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
- Expect refusals. harnessr does not send a request that would pass
  `max_calls` or `max_cost_usd`, and
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  returns a result with `refused = TRUE` instead (“Limits and refusals”
  in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
  Stop or degrade when that happens.
- Honour at least `spec$model`, `spec$max_answer_tokens`,
  `spec$temperature` and `spec$effort`.
- Budget the prompt with
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  instead of assuming the document fits (“How much room a prompt has:
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)”
  in
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)).

The `signature`, `"select|calls|state"`, describes how the reader
traverses the chunks. Two readers with the same signature are the same
method under two names. `ensemble` refuses members that share one.
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
does not go by the signature alone. It drops a recipe as a duplicate
only when its ingest, segment and read settings are all the same as
another’s, so two readers with one signature both run.

A `select` of `"all"` declares that the reader sends every chunk.
harnessr then refuses a run whose chunks alone would cost more than
`max_cost_usd` before its first request.
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)
reports a reader’s signature, so you can check whether two readers that
claim to differ do differ. `cost_calls` is a description for people,
shown by
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md);
the pre-flight check never reads it.

The name `"auto"` is reserved, because
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
uses it to choose a recipe.
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
covers the built-in readers.

## Declaring calls

Every
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
carries a `label`, and the trace records it in its `stage` column. A
module declares the stems of its labels in `calls`. A stem covers a
label that equals it or that starts with it followed by a dot. If you
leave `calls` out, the module declares its own name, which covers labels
such as `"longest.answer"` for a reader called `"longest"`.

[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
checks an `effort` map against these declarations. Each name in
`gr_read_spec(effort =)` must be a declared stem, a part of one up to a
dot, or a label under one. Any other name raises an error of class
`hr_unknown_effort_key` that lists the stems. Without the check, that
setting would silently reach no request:

``` r

spec <- gr_read_spec("longest", effort = c(longest = "low"))
spec$effort
#> longest 
#>   "low"

tryCatch(gr_read_spec("longest", effort = c(longst = "low")),
         hr_unknown_effort_key = function(e) "refused: no call is labelled 'longst'")
#> [1] "refused: no call is labelled 'longst'"
```

To name the calls of your own module in an effort map, register the
module first, with its labels in `calls`. The `calls` column of
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
and
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)
lists every module’s stems.
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
explains what effort does and which models it is sent to.

## Declaring cost

The `cost` argument of
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
is a function of `(input_stats, params)` that returns
[`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md):
how many requests one run makes, expected and at worst. `params` is the
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md).
`input_stats` holds:

- `n_chunks`, `tokens` (of all chunks), `texts` and `question`;
- `out_cap`, the largest reply cap a request to `params$model` is sent;
- `embed_api`, whether embeddings go to the endpoint at all;
- the helpers `reply_cap(model, cap)`, `room(system, restate)` and
  `embed_requests(texts)`.

This reader asks every chunk and then merges the notes, so it makes one
request per chunk plus one:

``` r

gr_register_reader("each", signature = "all|N+1|none", cost_calls = "N + 1",
  description = "ask every chunk, then merge",
  calls = c("each.chunk", "each.merge"),
  cost = function(input_stats, params) hr_cost(calls = input_stats$n_chunks + 1),
  fn = function(chunks, question, client, spec, trace) {
    d <- chunks$chunks
    notes <- vapply(seq_len(nrow(d)), function(i) {
      hr_call(client, list(list(role = "user",
                content = paste0(d$text[i], "\n\nQuestion: ", question))),
              model = spec$model, max_output = spec$max_answer_tokens,
              temperature = spec$temperature, effort = spec$effort, trace = trace,
              label = "each.chunk")$text
    }, character(1))
    res <- hr_call(client, list(list(role = "user",
             content = paste(c(notes, question), collapse = "\n\n"))),
           model = spec$model, max_output = spec$max_answer_tokens,
           temperature = spec$temperature, effort = spec$effort, trace = trace,
           label = "each.merge")
    new_answer(res$text, "each", question, d$chunk_id, trace,
               partial = !isTRUE(res$ok))
  })

a <- gr_read(ch, "What was revenue?", cl, "each")
table(as.data.frame(a$trace)$stage)
#> 
#> each.chunk each.merge 
#>          6          1
```

Before the first request,
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
adds up the cost functions of a run, and the governor checks the sum
against its limits. Under a cap of three calls, the governor refuses the
six chunks above before anything is sent:

``` r

capped <- hr_options(max_calls = 3)
tryCatch(gr_read(ch, "What was revenue?", cl, "each"),
         gr_call_cap = function(e) conditionMessage(e))
#> [1] "Reader 'each' over 6 chunks would need about 7 more model calls (0 already made this run), above the 3-call cap. Use a larger `max_tokens` when segmenting (fewer chunks), pick a top-k reader, or raise hr_options(max_calls =)."
hr_options(capped)
```

For a reader registered without `cost`, the pre-flight check counts one
request per chunk and, for a signature whose `select` is `"all"`, every
chunk sent once. Declare `cost` for any reader that makes a different
number of requests.

[`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md)
has more fields than `calls`:

- `calls_max` is the worst case, never taken as less than `calls`.
- `tokens_in_max` counts prompt tokens sent beyond the input itself,
  such as replies handed on to a merge.
- `tokens_out_max` is for a reader whose replies can be billed beyond
  the reply cap. Without it, the check prices every request at
  `input_stats$out_cap`.
- `embed_max` counts requests to the embeddings endpoint.
- `sends` lists input every run must send, as `list(tokens =, model =)`,
  so the pre-flight check refuses a run that cannot finish under the
  spending limit before it starts.
- `batched`, `TRUE` by default, says the requests can go out in parallel
  batches. A batch cannot stop part way, so under `parallel = TRUE` the
  check holds the run to its worst case. Set `batched = FALSE` for a
  reader that sends its requests one at a time.

``` r

hr_cost(calls = 4, calls_max = 6)$calls_max
#> [1] 6
```

“Limits” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers the governor, its limits and the pre-flight step in the trace.

## Embedders

Embedders are a registry too. With a local embedder, `retrieve` and the
`semantic` segmenter work offline, for free, and reproducibly:

``` r

gr_embedders()
#>      name deterministic
#> 1     api         FALSE
#> 2 lexical          TRUE
#>                                                    description version contract
#> 1                 Embeddings endpoint on the client's base URL    <NA>     <NA>
#> 2 Hashed bag-of-words; free, offline, word overlap not meaning    <NA>     <NA>
```

`hr_options(embedder = "lexical")` switches every part of the package
that embeds.

An embedder is a function of `(texts, params)` that returns a numeric
matrix with one row per text. L2-normalise each row, because harnessr
treats the cross-product as cosine similarity everywhere downstream.
`params` carries `client`, `model`, `batch_size`, `cache` and `trace`.
To signal failure, raise an error; the caller applies its own fallback.

Register your own embedder (a local model, a company service) and select
it with `hr_options(embedder =)`. The `semantic` segmenter and the
`retrieve` and `iterative` readers then all use it, with no change to
any of them.

``` r

gr_register_embedder("first-letters", description = "Toy: letter counts",
  deterministic = TRUE,
  fn = function(texts, params) {
    t(vapply(texts, function(tx) {
      v <- numeric(26)
      ltr <- utf8ToInt(tolower(substr(tx, 1, 40))) - 96L
      for (i in ltr[ltr >= 1 & ltr <= 26]) v[i] <- v[i] + 1
      n <- sqrt(sum(v^2)); if (n == 0) v else v / n
    }, numeric(26), USE.NAMES = FALSE))
  })

toy <- hr_options(embedder = "first-letters")
attr(hr_embed(cl, c("alpha", "beta")), "embedding_source")
#> [1] "first-letters"
hr_options(toy)
```

Set `deterministic = TRUE` only if the same text always gives the same
vector, in any session on any machine. A trace records model calls but
not vectors. The flag lets
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
recompute a run’s chunk ranking instead of degrading to lexical vectors.
If you set it wrongly, a replay ranks chunks from vectors the original
run never saw and still reports an exact match. “Embeddings in a replay”
in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
shows what a replay does with each kind of embedder.

## Models

The model registry belongs to the core.
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
adds a model harnessr does not know, corrects a built-in entry, or gives
a model the prices you pay.
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
covers each of these and what harnessr does with a model that has no
price. “Clients” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
registers a hosted model at its prices and a local one at zero, both
reached through ellmer.

## Using what you registered

You name a registered module as you name a built-in. A recipe binds one
choice from each axis, and
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
runs it:

``` r

mine <- gr_recipe("bullets_longest",
                  segment = list(method = "by_bullet", max_tokens = 400),
                  read = list(reader = "longest"))
answer_document(gr_example(), "What was revenue?", recipe = mine,
                client = cl)$answer
#> [1] "Revenue was 45.2 million dollars."
```

[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
runs several recipes on one document and question, sharing one trace, so
you can measure your addition against a built-in on calls, tokens and
cost:

``` r

cmp <- gr_compare(gr_example(), "What was revenue?",
                  recipes = list(mine, "fast"), client = cl)
cmp$summary[, c("recipe", "segmenter", "chunks", "reader", "calls")]
#>            recipe segmenter chunks  reader calls
#> 1 bullets_longest by_bullet      2 longest     1
#> 2            fast paragraph      1   stuff     1
```

One document describes these runs and does not show which recipe is
better.
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
does that on labelled questions.

Not every function takes every kind of part:

| Function | Extractor, cleaner, segmenter | Reader |
|----|----|----|
| [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md), [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md), [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | yes | yes |
| [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md) in [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | yes | yes |
| [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md) in a chain | yes, in `"ingest"` and `"segment"` | yes, in `"read"` |
| [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md), [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | yes | no |

- **An extractor needs no setting.** harnessr picks it by the file’s
  extension.
- **A cleaner is named in the recipe’s `ingest` list**, as in
  `ingest = list(clean = c("drop_appendix", "collapse_whitespace"))`,
  and a segmenter in its `segment` list.
- **[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  read in their own way**, whatever reader the recipe names. The recipe
  still says how each file is read in and cut. For another way to
  extract, write a step that sends the requests itself, or that calls
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and corrects its table (“A review as your own chain” in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)).
- [`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md),
  which counts a folder before you spend anything, does not run your
  extractor. It lists such a file as readable and leaves its tokens
  uncounted.

## Checking a module against the contract

[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md)
and
[`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md)
run one registered module on the bundled example document, through an
offline client, and report which rules of its contract it breaks. In
this release the checks only report. Registering a module does not run
them, and a module that breaks a rule stays registered and runs as
before. Every built-in reader and segmenter passes.

The `longest` reader above passes all nine reader rules:

``` r

gr_check_reader("longest")
#> <hr_conformance> reader 'longest', contract 0.4
#>   passes all 9 rules
#>   ok    is_function
#>   ok    runs
#>   ok    answer_class
#>   ok    answer_fields
#>   ok    answer_text
#>   ok    evidence: no evidence
#>   ok    chunks_used
#>   ok    calls_declared: 1 call(s), all under declared stems
#>   ok    calls_within_cost: 1 request(s) made, at most 1 expected
```

This one does not. It sends a call under a label it did not declare,
makes two requests where its cost function promised one, and names a
chunk that does not exist:

``` r

gr_register_reader("loose", signature = "one|2|none", calls = "loose.answer",
  cost = function(input_stats, params) hr_cost(calls = 1),
  fn = function(chunks, question, client, spec, trace) {
    hr_call(client, list(list(role = "user", content = question)),
            model = spec$model, trace = trace, label = "other.answer")
    res <- hr_call(client, list(list(role = "user", content = question)),
                   model = spec$model, trace = trace, label = "loose.answer")
    new_answer(res$text, "loose", question, 99L, trace)
  })

gr_check_reader("loose")
#> <hr_conformance> reader 'loose', contract 0.4
#>   fails 3 of 9 rules
#>   FAIL  chunks_used: chunk id(s) 99 are not in the chunks
#>   FAIL  calls_declared: label(s) 'other.answer' not under the declared stems loose.answer
#>   FAIL  calls_within_cost: 2 request(s) made, at most 1 expected
#>   ok    is_function
#>   ok    runs
#>   ok    answer_class
#>   ok    answer_fields
#>   ok    answer_text
#>   ok    evidence: no evidence
```

The broken rules print first, each with what the check found. The nine
reader rules are:

- `is_function`;
- `runs`: it finishes without an error;
- `answer_class` and `answer_fields`: a `gr_answer` with every
  documented field;
- `answer_text`: a single string;
- `evidence` and `chunks_used`: they name only chunks of the input;
- `calls_declared`: every label is under a declared stem;
- `calls_within_cost`: no more requests than the cost function’s worst
  case, or `NA` for a reader registered without `cost`.

The `by_bullet` segmenter from earlier fails one rule. The example
document has no bullets, so `by_bullet` returns it as a single chunk
over the 150-token cap the check cuts with, and
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
has to split it:

``` r

gr_check_segmenter("by_bullet")
#> <hr_conformance> segmenter 'by_bullet', contract 0.4
#>   fails 1 of 8 rules
#>   FAIL  within_cap: 1 chunk(s) over the 150-token cap
#>   ok    is_function
#>   ok    runs
#>   ok    chunks_class
#>   ok    chunk_columns
#>   ok    chunk_text
#>   ok    chunk_ids
#>   ok    calls_declared: no model calls
```

Splitting on blank lines as well as bullets keeps every chunk under the
cap:

``` r

gr_register_segmenter("by_bullet", description = "one chunk per bullet or paragraph",
  fn = function(doc, spec, client, trace) {
    units <- unlist(strsplit(doc$text, "\n(?=[-*])|\n\\s*\n", perl = TRUE))
    new_chunks(trimws(units), "by_bullet", spec)
  })

gr_check_segmenter("by_bullet")
#> <hr_conformance> segmenter 'by_bullet', contract 0.4
#>   passes all 8 rules
#>   ok    is_function
#>   ok    runs
#>   ok    chunks_class
#>   ok    chunk_columns
#>   ok    chunk_text
#>   ok    chunk_ids
#>   ok    within_cap
#>   ok    calls_declared: no model calls
```

The segmenter rules are `is_function`, `runs`, `chunks_class`,
`chunk_columns` (the documented columns), `chunk_text` (no blank chunk),
`chunk_ids` (unique, not `NA`), `within_cap` and `calls_declared`. The
check gives the offline client to a segmenter that needs a client or
declares calls. Pass `client =` to check it against another client.

Both checks return an `hr_conformance` data frame with `rule`, `ok` and
`detail` columns. If you maintain a package of modules, its tests can
assert on that data frame:

``` r

res <- gr_check_reader("loose")
res$rule[!is.na(res$ok) & !res$ok]
#> [1] "chunks_used"       "calls_declared"    "calls_within_cost"
```

To check a module against a provider that misbehaves, give the check a
mock client with a `mode`:

- `"bad_json"` sends JSON cut off part way.
- `"refuse"` sends empty replies.
- `"at_cap"` marks every reply as cut off at the output cap.
- A vector of HTTP status codes gives call `i` the `i`-th status, so
  `c(429, 500, 200)` fails the first two calls and answers every one
  after.

The `longest` reader still finishes, and stays within its cost, when
every request is rate limited:

``` r

gr_check_reader("longest", client = hr_mock_client(mode = 429))
#> <hr_conformance> reader 'longest', contract 0.4
#>   passes all 9 rules
#>   ok    is_function
#>   ok    runs
#>   ok    answer_class
#>   ok    answer_fields
#>   ok    answer_text
#>   ok    evidence: no evidence
#>   ok    chunks_used
#>   ok    calls_declared: 1 call(s), all under declared stems
#>   ok    calls_within_cost: 1 request(s) made, at most 1 expected
```

Both checks use the core helper
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md),
which checks a module of any kind against rules you write ([Checking a
module of any kind](#checking-a-module) below). The checks of the other
kinds are internal, and the package’s conformance tests run them on
every registered module.

## Registering any kind with hr_register()

[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
registers a module of any kind. Name the kind first. The other arguments
are those of that kind’s own function, so `hr_register("reader", ...)`
takes what
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
takes and runs the same checks. This reader answers from the shortest
chunk:

``` r

shortest <- function(chunks, question, client, spec, trace) {
  d <- chunks$chunks
  i <- which.min(d$tokens)
  res <- hr_call(client, list(
    list(role = "user", content = paste0(d$text[i], "\n\nQuestion: ", question))),
    model = spec$model, max_output = spec$max_answer_tokens,
    temperature = spec$temperature, effort = spec$effort, trace = trace,
    label = "shortest.answer")
  new_answer(res$text, "shortest", question, d$chunk_id[i], trace)
}
hr_register("reader", "shortest", signature = "one|1|none", cost_calls = "1",
  description = "answer from the shortest chunk only", calls = "shortest.answer",
  fn = shortest)
```

The kinds are `"extractor"`, `"cleaner"`, `"segmenter"`, `"reader"`,
`"embedder"`, `"protocol"`, `"step"`, `"verifier"`,
`"context_strategy"`, `"tool"`, `"sandbox"` and `"loop"`. A verifier
checks a candidate and returns a verdict
([`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md));
a context strategy decides what a request carries once its history grows
([`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)).
The last three belong to the coding-agent layer: what a model may call,
where it runs, and how a run proceeds
([`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)).
The sections after this one register a tool, a verifier and a kind of
stored object. For a kind that is not registered,
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
raises an error of class `hr_unknown_kind`. It also refuses a module
that the kind’s own function would refuse:

``` r

tryCatch(hr_register("reader", "auto", fn = identity, signature = "one|1|none"),
         gr_reserved_name = function(e) conditionMessage(e))
#> [1] "'auto' is reserved: answer_document() uses it to choose a recipe. Register the reader under another name."
```

The registry holds the modules of every kind.
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
stores an entry with its version and contract, and a lookup such as
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
finds the entry by name and calls its function:

![hr_register(kind, name, fn, ..., version) stores an entry in the
registry under one of twelve kinds: extractor, cleaner, segmenter,
reader, embedder, protocol, step, verifier, context_strategy, tool,
sandbox and loop. The document layer registers the first six, the core
the next three and the coding-agent layer the last three. hr_register()
stamps each entry it stores with its version and module contract 0.4. A
lookup such as gr_read() calls registry_get() with the kind and name and
calls the entry's fn; an unknown name raises gr_unknown_method and an
unknown kind hr_unknown_kind. Signal calibrations keep their own
contract, 0.1.](../reference/figures/registry.svg)

`hr_modules("reader")` lists the readers with the columns of their kind
and the call stems each declares:

``` r

r <- hr_modules("reader")
r[r$name %in% c("longest", "shortest"), c("name", "signature", "calls")]
#>        name  signature           calls
#> 7   longest one|1|none  longest.answer
#> 15 shortest one|1|none shortest.answer
```

Listings such as
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
keep their own columns. A module you register with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
appears in them as one registered with the kind’s own function does.
Each listing ends with two more columns:

- `version`, the version you gave
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md);
- `contract`, the module contract it was registered under.

A module registered with a `gr_register_*()` function has `NA` in both.
Pass `version` when you register, and the listings show which version of
your module is in place:

``` r

hr_register("reader", "shortest", signature = "one|1|none", cost_calls = "1",
  description = "answer from the shortest chunk only", calls = "shortest.answer",
  version = "1.1.0", fn = shortest)
r <- gr_readers()
r[r$name %in% c("longest", "shortest"), c("name", "version", "contract")]
#>        name version contract
#> 7   longest    <NA>     <NA>
#> 15 shortest   1.1.0      0.4
```

Through
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
a segmenter that calls a model can also take `effort_label`. It is a
function of the segment spec that returns the label the segmenter’s
requests carry, or `""` when the spec sends none. With it, your
segmenter receives only the effort for that label from a run’s `effort`
map, as the built-in `contextual` and `proposition` segmenters do.
Without `effort_label`, your segmenter gets the whole map and picks its
own labels from it. When a recipe’s read spec names a `model` or a
`temperature`, the segment spec your function receives carries them as
`spec$model` and `spec$temperature`, unless `effort_label` returns `""`;
pass them to
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
so the recipe’s model answers your segmenter’s requests.

## Registering a step

A step from
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
registers under the kind `"step"`. Its version is the step’s own unless
you give
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
another:

``` r

hr_register("step", "shout", fn = hr_step("shout", function(input, ctx) toupper(input),
                                          input = "answer", output = "state",
                                          version = "0.2.0"))
hr_modules("step")[, c("name", "input", "output", "version", "contract")]
#>    name  input output version contract
#> 1 shout answer  state   0.2.0      0.4
```

[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
with no kind lists the modules of every kind in one table, with the call
stems each declares as a list column. Give it a kind, as above, to add
that kind’s own columns:

``` r

m <- hr_modules()
table(m$kind)
#> 
#>          cleaner context_strategy         embedder        extractor 
#>               15                5                3                7 
#>             loop         protocol           reader          sandbox 
#>                1                4               17                2 
#>        segmenter             step             tool         verifier 
#>               10                1               11                3
```

A chain takes a registered step by its function, so registering is for
steps that you share in a package or want listed.

## A read-only tool for the coding agent

The coding agent
([`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md))
offers its model a catalog of tools. Another layer or package adds a
tool to that registry through the core, with `hr_register("tool", ...)`,
and never calls into the agent layer. The document layer adds
`search_docs` and `read_document` this way.

[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
makes a tool from a plain R function. Each argument of the function
becomes an argument of the tool, typed from its default, and `args`
gives a type or a JSON schema where the default says nothing. An
argument named `.ctx` is not offered to the model; it receives the
workspace:

``` r

count_lines <- function(path, .ctx) {
  sprintf("%s has %d lines.", path, length(readLines(.ctx$path(path))))
}
ag_tool("count_lines", count_lines, "Count the lines of a file in the repository.",
        args = list(path = list(type = "string", description = "A file, relative to the root.")))
```

Registered directly, a tool is a function of `(args, ctx)` with its
definition for the model from
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
`mutates = FALSE`, and an `example` call for its conformance check:

``` r

hr_register("tool", "word_count", description = "Count the words of a file.",
  version = "1.0.0", mutates = FALSE, example = list(path = "R/a.R"),
  tool = hr_tool("word_count", "Count the words of a file in the repository.",
                 list(type = "object", properties = list(path = list(type = "string")),
                      required = list("path"))),
  fn = function(args, ctx) {
    words <- scan(ctx$path(args$path), what = "", quiet = TRUE)
    sprintf("%s has %d words.", args$path, length(words))
  })

t <- hr_modules("tool")
t[t$name %in% c("bash", "count_lines", "word_count"), c("name", "mutates", "version", "contract")]
#>           name mutates      version contract
#> 1         bash    TRUE         <NA>     <NA>
#> 2  count_lines   FALSE 0dc826489f2b      0.4
#> 13  word_count   FALSE        1.0.0      0.4
```

A tool from outside the agent layer works under these rules:

- `ctx` holds only `root` (the workspace folder), `path(p)` (the full
  path of `p` inside it, refusing one that leaves it) and `timeout`, in
  seconds. The tool never sees the client, the policy or the sandbox.
- The tool returns its text as a character vector, or
  `list(text = , ok = FALSE)` to report a failure. An error goes back to
  the model as a failed call with its message, and the run goes on.
- A run offers the tool only when the configuration’s `tools.extra`
  names it, and its prompt then names the tool.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  refuses to offer one registered with `mutates = TRUE` that way. The
  tool runs in your R session, outside the sandbox, so after each call
  the run compares the workspace with what it was. A tool that changed
  it raises an error of class `ag_tool_wrote`, which stops the run.
- `run.json` keeps the name, version and description of each tool
  offered this way, and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuses, with class `ag_config_mismatch`, to go on with a tool whose
  version or description changed.
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  takes a hash of the function’s code as the version unless you give
  one.

``` r

cfg <- hr_config("automated", tools.extra = c("count_lines", "word_count"))
cfg$values[["tools.extra"]]
#> [1] "count_lines" "word_count"
```

No extra tool is offered by default. This default is provisional; see
“Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
covers the run configuration, and
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
what the sandbox and the policy guard against.

## A verifier

A verifier checks one candidate and returns a verdict from
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md):
`"passed"`, `"failed"`, or `"error"` when it could not tell. It is a
function of `(candidate, ctx)`. Give it `controls`, a candidate it must
pass and one it must fail, so its conformance check can catch a verifier
that passes everything:

``` r

in_range <- function(candidate, ctx) {
  v <- candidate$value
  if (!is.numeric(v) || length(v) != 1L || is.na(v)) {
    return(hr_verdict("error", "no number to check"))
  }
  ok <- v >= candidate$lower && v <= candidate$upper
  hr_verdict(if (ok) "passed" else "failed",
             sprintf("%s against [%s, %s]", v, candidate$lower, candidate$upper))
}
hr_register("verifier", "in_range", fn = in_range, version = "1.0.0",
  description = "A number lies within its bounds.",
  controls = list(pass = list(value = 5, lower = 0, upper = 10),
                  fail = list(value = 50, lower = 0, upper = 10)))

hr_verify("in_range", list(value = 45.2, lower = 40, upper = 50))
#> <hr_verdict> passed: 45.2 against [40, 50]
hr_verify("in_range", list(value = "n/a", lower = 40, upper = 50))
#> <hr_verdict> error: no number to check
```

[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md)
never stops its caller for the verifier’s sake: a verifier that raises
an error, or returns something other than a verdict, gives an `"error"`
verdict that says so. A verifier takes no settings beyond `controls`,
`description`, `calls` and `version`; anything else it needs arrives in
`ctx`. The built-in `"tests"`, `"quote"` and `"entailment"` verifiers
are described in
[`?hr_verify`](https://elkronos.github.io/harnessr/reference/hr_verify.md).
`hr_modules("verifier")` lists them with a `has_controls` column:

``` r

hr_modules("verifier")[, c("name", "has_controls", "version", "contract")]
#>         name has_controls version contract
#> 1 entailment         TRUE    <NA>     <NA>
#> 2   in_range         TRUE   1.0.0      0.4
#> 3      quote         TRUE    <NA>     <NA>
#> 4      tests         TRUE    <NA>     <NA>
```

A coding run can use a verifier you registered, beside its tests:
`verifier.kind` lets it turn a pass down, and `verifier.extra` only asks
its opinion. See “A verifier of your own” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).

## Checking a module of any kind

[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
runs a module once and reports which of your rules it breaks. It works
for a module of any kind. Give it three things:

- the module’s function;
- a closure of no arguments that runs the module once;
- a named list of rules, each a function of the value the closure
  returned.

A rule returns `TRUE`, `FALSE`, `NA` (could not be checked), or a list
with `ok` and a `detail` string. The closure runs in a temporary working
directory that
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
removes afterwards, and the `runs` rule reports any error the closure
raises.

``` r

double_it <- function(x) x * 2
hr_check_module(double_it, function() double_it(2),
  rules = list(numeric = function(v) is.numeric(v),
               above_three = function(v) list(ok = v > 3, detail = sprintf("got %s", v))),
  kind = "function", name = "double_it")
#> <hr_conformance> function 'double_it', contract 0.4
#>   passes all 4 rules
#>   ok    is_function
#>   ok    runs
#>   ok    numeric
#>   ok    above_three: got 4
```

The reader and segmenter checks of the document layer use it ([Checking
a module against the contract](#check)). To check a tool, a verifier or
another kind of module in your own package’s tests, run
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
with rules of your own:

``` r

hr_check_module(in_range, function() {
  list(pass = in_range(list(value = 5, lower = 0, upper = 10), list()),
       fail = in_range(list(value = 50, lower = 0, upper = 10), list()))
}, rules = list(passes_control = function(out) out$pass$status == "passed",
                fails_control = function(out) out$fail$status == "failed"),
   kind = "verifier", name = "in_range")
#> <hr_conformance> verifier 'in_range', contract 0.4
#>   passes all 4 rules
#>   ok    is_function
#>   ok    runs
#>   ok    passes_control
#>   ok    fails_control
```

## Sandboxes and loops

The other two kinds of the agent layer register the same way, but a run
uses them under tighter conditions.

A sandbox is a function of `(repo, ref, dir, ...)` that prepares a
workspace and returns an object of class `ag_sandbox`, with the fields
and functions
[`?ag_sandbox`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
lists. Register it with `isolates = TRUE` only when it stops network
use, and both writes and reads outside the workspace:
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
lets a real model run only in a sandbox that isolates. The sandbox’s
conformance rules (`is_sandbox`, `fresh_from_base`, `refuses_escape`,
`write_shows_in_diff`, `exec_runs`) do not test network isolation, so
harnessr takes `isolates` at its word. `ag_sandbox(kind = )` and
`ag_run(sandbox = )` take the name of a registered sandbox; the
configuration’s `safety.sandbox` takes it too, but a run starts in it
only when you also pass `ag_run(sandbox = )`, so a configuration file
alone cannot choose it (`ag_unsafe`).

A loop is a function of `(state, ctx)` that runs a prepared task to a
result. A run takes its loop from the configuration’s `loop.kind`:
`"react_min"`, the default, or a loop you registered before you built
the configuration.
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
with `"loop"` lists the loops, and each has a conformance check
(`returns_result`, `stops_at_cap`, `records_events`).

## A kind of object in the run store

The run store
([`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
“A run store” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md))
holds traces, benchmarks and the records it knows.
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
adds a kind for objects of another class. Give it the class, a
`to_record()` function that returns the object’s rows as a data frame,
an optional `from_record()` that rebuilds the object from them, the side
of the store (`"runs"` or `"heldout"`) and a name. In a package,
register the kind in `.onLoad()` and remove it in `.onUnload()`:

``` r

.onLoad <- function(libname, pkgname) {
  harnessr::hr_register_store_kind("wordtally", to_record = function(x) x$rows,
    from_record = function(rows) structure(list(rows = rows), class = "wordtally"),
    side = "runs", name = "word_tally")
}
.onUnload <- function(libpath) harnessr::hr_unregister_store_kind("word_tally")
```

The store then writes, checks and reads the kind as it does its own
records:

``` r

hr_register_store_kind("wordtally", to_record = function(x) x$rows,
  from_record = function(rows) structure(list(rows = rows), class = "wordtally"),
  side = "runs", name = "word_tally")

tally <- structure(list(rows = data.frame(word = c("revenue", "costs"), n = c(3L, 1L))),
                   class = "wordtally")
s <- hr_store(file.path(tempdir(), "extending-store"))
uid <- hr_store_put(s, tally)
identical(hr_store_get(s, uid), tally)
#> [1] TRUE
hr_store_objects(s)$kind
#> [1] "word_tally"

hr_unregister_store_kind("word_tally")
unlink(s$path, recursive = TRUE)
```

A name or class registered twice, or one of the store’s own kinds, is
refused with an error of class `hr_store_kind_exists`. harnessr keeps a
registration after the package that made it unloads; without
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md),
the next load of that package is refused. The document layer registers
two kinds this way: `"corpus_summary"`, the summary rows of a
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
result, on the runs side, and `"label_sheet"`, a sheet from
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md),
on the heldout side.

## A kind of module of your own

[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
tells the core about a new kind of module. The layer that owns the kind
keeps its registry and gives the core three functions:
[`get()`](https://rdrr.io/r/base/get.html), which returns the entries as
a named list;
`set(name, fn, ..., description, calls, version, contract)`, which
checks and files one module; and `check(name, client, path, input)`,
which runs the kind’s conformance check.
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
and
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
then work for the kind as for the built-in ones. The agent layer
registers its three kinds this way, and
[`?hr_register_kind`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
shows a small kind of your own.

## Parameter schemas

Each spec constructor states its parameters once, as a schema: type,
default, range and choices.
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
and
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
check their arguments against a schema. A module of your own can state
its parameters with the same three core functions.

[`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
declares one setting,
[`hr_schema()`](https://elkronos.github.io/harnessr/reference/hr_schema.md)
collects them, and
[`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
checks a list of values against them. Use it for the settings of your
own steps and modules:

``` r

reply_settings <- hr_schema(
  hr_param("max_words", "integer", default = 50L, min = 1, max = 500,
           help = "Longest reply, in words."),
  hr_param("style", "enum", choices = c("plain", "bullets"),
           help = "How the reply is laid out."))
reply_settings
#> <hr_schema> 2 parameter(s)
#>   max_words                  integer       basic     -         [1, 500]
#>   style                      enum          basic     -         plain|bullets
str(hr_validate(reply_settings, list(style = "bullets")))
#> List of 2
#>  $ max_words: int 50
#>  $ style    : chr "bullets"
```

The print gives one line per setting: its name, its type, its tier
(`"basic"` or `"advanced"`, for grouping the settings in an interface),
the status of the evidence for its default (`-` when none is declared)
and its bounds or choices.

A value left out gets its default. A number out of range moves to the
nearest bound with a `gr_clamped` warning, and a name the schema does
not have is an error of class `hr_unknown_param`:

``` r

tryCatch(hr_validate(reply_settings, list(max_word = 10)),
         hr_unknown_param = function(e) conditionMessage(e))
#> [1] "'max_word' not a parameter of this schema. Parameters: max_words, style."
```

The spec constructors of the document layer,
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
and
[`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
check their arguments against schemas built the same way. A bound can
depend on another setting.
[`hr_validate()`](https://elkronos.github.io/harnessr/reference/hr_validate.md)
resolves the parameters in schema order, so a parameter whose bound
depends on another, such as `overlap_tokens` below, comes after it:

``` r

chunk_settings <- hr_schema(
  hr_param("max_tokens", "integer", default = 1200L, min = 32, max = 1e6,
           help = "Largest chunk, in tokens."),
  hr_param("overlap_tokens", "integer", default = 0L, min = 0,
           max = function(p) p$max_tokens - 1L,
           help = "Tokens repeated between neighbouring chunks."),
  hr_param("order", "enum", choices = c("relevance", "document"),
           help = "How chosen chunks are ordered in the prompt."))
chunk_settings
#> <hr_schema> 3 parameter(s)
#>   max_tokens                 integer       basic     -         [32, 1e+06]
#>   overlap_tokens             integer       basic     -         [0, f()]
#>   order                      enum          basic     -         relevance|document
```

The `gr_clamped` warning also has class `hr_param_clamped`. An `enum` is
matched as [`match.arg()`](https://rdrr.io/r/base/match.arg.html)
matches, so an unambiguous abbreviation is accepted:

``` r

withCallingHandlers(
  str(hr_validate(chunk_settings,
                  list(max_tokens = 100, overlap_tokens = 500, order = "doc"))),
  gr_clamped = function(w) {
    message(conditionMessage(w))
    invokeRestart("muffleWarning")
  })
#> `overlap_tokens` 500 is outside [0, 99]; using 99.
#> List of 3
#>  $ max_tokens    : int 100
#>  $ overlap_tokens: int 99
#>  $ order         : chr "document"
```

A value outside an `enum`’s choices raises an error of class
`gr_bad_setting` that names the choices.

The types are `integer`, `number`, `string`, `boolean`, `enum`,
`string_vector`, `named_map`, `module_ref` and `file`;
[`?hr_param`](https://elkronos.github.io/harnessr/reference/hr_param.md)
gives the rule for each. For a parameter that needs a rule of its own, a
`resolve` function replaces the type’s rule.

The other fields describe the parameter and do not check it:

- `help`: one plain sentence.
- `cost_class`: how it moves the cost of a run, one of `"none"`,
  `"local"`, `"per_call_constant"`, `"per_unit"`, `"per_sample"` or
  `"per_round"`.
- `affects_output`: whether it belongs in cache and store keys.
- `tier`: `"basic"` or `"advanced"`, for grouping in a user interface.
- `evidence`, `depends_on` and `since`.

A later interface or command line can build its controls from these
fields.

Two more fields say who may change a setting and which way is safer.
`who` is `"user"` (the default), `"llm_within_bounds"`, `"both"` or
`"locked"`. `tighten_only` is `"lower"` or `"higher"`, the direction
that makes a number or a switch safer. `hr_validate(loosen = FALSE)`
then refuses a value on the loose side of the default, with an error of
class `hr_loosened`, which is how an automated run keeps a safety
setting from being loosened:

``` r

loop_settings <- hr_schema(
  hr_param("max_steps", "integer", default = 20L, min = 1, max = 200,
           tighten_only = "lower", help = "Most steps a loop may take."))
str(hr_validate(loop_settings, list(max_steps = 10), loosen = FALSE))
#> List of 1
#>  $ max_steps: int 10
tryCatch(hr_validate(loop_settings, list(max_steps = 50), loosen = FALSE),
         hr_loosened = function(e) conditionMessage(e))
#> [1] "`max_steps` may only be made lower than its default (20) here."
```

## Module cards

A card says, in a fixed form, what a module is for and what it may do:
when it acts, whether it changes the requests a run sends or makes extra
model calls, which typed events it records (see
[`?hr_trace_event`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md))
and which setting switches it. Give one to
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
as `card`:

``` r

card <- hr_card(
  purpose = "Passes a candidate whose value lies between its bounds.",
  trigger = "always", effect = "read_only",
  changes_requests = FALSE, extra_calls = FALSE,
  events = character(0), switch = "verifier.kind", default = "off")
hr_register("verifier", "in_range", fn = in_range, card = card,
            description = "value within its bounds")
hr_module_card("verifier", "in_range")
#> <hr_card>
#>   purpose:   Passes a candidate whose value lies between its bounds.
#>   acts:      always
#>   switch:    verifier.kind, off by default
#>   effect:    read_only; against the defaults, changes requests: no; extra calls: no
#>   events:    none
#>   egress:    none; untrusted input: no; hidden tests: no
#>   optimiser: none; measure again on a new model: yes
```

[`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md)
gives a card to a module that is already registered, or takes it away
with `card = NULL`. It is for a module a layer registers through a
function of its own, such as the coding agent’s built-in tools.
Registering the module again drops the card.

With a card, the conformance check adds three rules that read it:
`card_events_known` (each event is a type
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
takes), `card_default_quiet` (a module on by default neither changes
requests nor makes extra calls) and `card_hidden_quiet` (a module that
reads a task’s hidden tests does not change requests). A module without
a card gets no new rows, and still conforms.

[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md)
runs the module’s work twice, on and off, and checks that the events the
card declares are recorded with it on and not with it off. The built-in
context strategies carry cards:

``` r

msgs <- list(
  list(role = "user", content = "Fix the bug."),
  list(role = "assistant", content = "",
       tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
  list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
  list(role = "assistant", content = "Found it."))
run <- function(strategy) function() {
  tr <- hr_trace()
  hr_context_apply(strategy, msgs, budget = 400, recent = 1, trace = tr)
  tr
}
hr_check_card_events("context_strategy", "clear_tool_outputs",
                     run("clear_tool_outputs"), run("none"))
#>               kind               name     events fired_on fired_off missing_on
#> 1 context_strategy clear_tool_outputs compaction        1         0           
#>   present_off   ok
#> 1             TRUE
```

[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
reads a trace by the cards: how often each carded module fired, and at
which steps. A module that never fired has a row with 0, so one switched
on that did nothing shows. It reads any trace, a saved coding-agent run
included.

``` r

tr <- run("clear_tool_outputs")()
hr_module_indicators(tr)[, c("kind", "name", "fires", "first_step")]
#>                kind               name fires first_step
#> 1  context_strategy clear_then_summary     0         NA
#> 2  context_strategy clear_tool_outputs     1          1
#> 3  context_strategy               none     0         NA
#> 4  context_strategy     state_snapshot     0         NA
#> 5  context_strategy            summary     0         NA
#> 6          verifier         entailment     0         NA
#> 7          verifier           in_range     0         NA
#> 8          verifier              quote     0         NA
#> 9          verifier              tests     0         NA
#> 10             tool               bash     0         NA
#> 11             tool             create     0         NA
#> 12             tool               edit     0         NA
#> 13             tool      read_document     0         NA
#> 14             tool     read_knowledge     0         NA
#> 15             tool          run_tests     0         NA
#> 16             tool             search     0         NA
#> 17             tool        search_docs     0         NA
#> 18             tool   search_knowledge     0         NA
#> 19             tool      set_parameter     0         NA
#> 20             tool               view     0         NA
#> 21             loop          react_min     0         NA
```

[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
draws every registered module, kind by kind, as an SVG: which are on,
under a configuration or by each card’s default, and the events each
records. A card whose switch does not simply name its module, such as a
tool offered by a tool set, lists the switch’s values at which it is on
in `switch_values`.

``` r

svg <- hr_module_graph(hr_config(), kind = c("context_strategy", "verifier"))
substr(svg, 1, 4)
#> [1] "<svg"
```

A printed
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
names the modules it switches on in its “Modules on:” line
([`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)).
“What did each module change?” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
reads a coding-agent run by its cards.

## Module contract 0.4

The module contract is what the core requires of a module and what a
conformance report says about it. Its version is 0.4, and it covers five
things:

- the kinds of module, the twelve listed in “Registering any kind with
  hr_register()”;
- the entry fields `version` and `contract`, which every listing shows
  as its last two columns;
- the conformance report: an `hr_conformance` data frame with `rule`,
  `ok` and `detail`, the attributes `kind`, `name`, `contract` and
  `warnings`, and `is_function` and `runs` as its first two rows;
- the rules of each kind;
- module cards and the three rules a carded module is held to.

Version 0.3 added the verifier, context strategy, tool, sandbox and loop
kinds with their rules, and the entry fields only those kinds have, such
as a verifier’s `has_controls`. Version 0.4 added module cards, the
`card` column of
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
and the card rules. Nothing else changed. A module registered with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
records the version in its `contract` field, and every report records it
in its `contract` attribute:

``` r

attr(gr_check_reader("longest"), "contract")
#> [1] "0.4"
```

Any change to the kinds, the entry fields, the report or a rule raises
the minor version. Signal calibrations
([`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md))
keep a contract of their own, at 0.1, so a calibration saved earlier
keeps its key when the module contract moves. `CONTRACT.md` in the
source repository lists every rule of every kind and the changes of each
version.

## Next

- [`?gr_register_reader`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
  and
  [`?gr_register_segmenter`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md):
  the full contract for each, with every argument a module receives.
- [`?new_chunks`](https://elkronos.github.io/harnessr/reference/new_chunks.md)
  and
  [`?new_answer`](https://elkronos.github.io/harnessr/reference/new_answer.md):
  the constructors a segmenter and a reader return.
- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  the trace and refusals, which every module that calls the model uses.
- [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md):
  joining your steps into a chain and sweeping its settings.
- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
  and
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  whether your part does better than the built-in one on your questions.
- [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md):
  budgets, and fitting pieces into one.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  limits, the pre-flight check, and replaying a run.
- [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md):
  effort, by stage or raised when a stage goes wrong.
- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  the coding agent that offers your tools, and
  [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  the sandbox and policy around them.
- [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md):
  the run store your stored kinds go into.
- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  reading a run by its module cards: which modules a configuration
  switched on, and whether they fired.
