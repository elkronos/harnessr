# Get started with harnessr

harnessr gives you the parts to build your own harness around a language
model (calls, limits, checks, steps, readers, tools, agents) and the
experiments to find out which version works best for your work. Use the
ready-made functions, exchange a part, or join parts your own way.

A *harness* is the code around the model: what you send, what you do
with the reply, when you ask again and when you stop. This guide is for
people who write R. You need no experience with language models.

harnessr includes no model and no prices: you connect a provider or a
local model and set the prices you pay. It does not claim that one
design works better than another. You test that on your own examples. It
cannot stop a model from making things up; it helps you check.

The parts come in three layers:

- The core (the `hr_` functions) sends each request, checks it against
  your spending limits before it goes, can cache the reply, records it
  in a trace and checks what came back. It also joins your own steps and
  compares versions.
- The document layer (the `gr_` functions) asks a model questions about
  your documents (a report, a contract, a folder of research papers) and
  returns the answer with a record of how it was reached: which parts of
  the document the model saw, what it was asked, what it said, and what
  that cost.
- The coding-agent layer (the `ag_` functions) gives a model a task in a
  git repository, runs it in a sandbox under caps, and returns the
  change as a patch with a record of every step.

The document and agent layers are built on the core and use only its
exported functions, so you can join their parts with your own. This
guide uses the ready-made functions: one call, one question about a
document, a check of the answer and its cost. Then
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
builds a harness of your own.

The examples that run use a stand-in model offline, so they need no
account and cost nothing.

## Installing

harnessr needs R 4.1 or later. Install it from GitHub:

``` r

install.packages("remotes")
remotes::install_github("elkronos/harnessr")
```

You can read every guide on the website,
<https://elkronos.github.io/harnessr/>. To open them in R with
`vignette("name")` as well, build them when you install:

``` r

install.packages(c("knitr", "rmarkdown"))
remotes::install_github("elkronos/harnessr", build_vignettes = TRUE, force = TRUE)
```

That runs each guide and can take a quarter of an hour. It needs
`knitr`, `rmarkdown` and Pandoc. RStudio includes Pandoc; without
RStudio, install it from <https://pandoc.org/installing.html> first.
Without `force = TRUE`, remotes skips the install when you already have
this version.

The package and its repository were called readgpt up to version 0.6.0.
If you have code or files from that time,
[`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
says what to change and what still loads.

The package itself depends only on `digest`, `httr` and `jsonlite`. Some
file types and features need an extra package. Each is optional, so
install only what you use:

| to do this | install |
|----|----|
| read PDFs | `pdftools` |
| read Word documents and web pages | `xml2` (or `readtext`, for Word only) |
| read scanned pages and images (OCR) | `tesseract` and `magick` |
| connect through an ellmer chat object | `ellmer` |
| run many requests at once | `future` (1.40.0 or later, so that Ctrl+C stops a batch) and `future.apply` |
| count tokens with OpenAI’s own tokenizer | `reticulate`, with Python’s `tiktoken` |
| use the point-and-click app | `shiny` |

If you ask for something that needs a package you do not have, harnessr
says which one. It stops, unless it can carry on without it. For
example, it runs requests one at a time when the parallel packages are
missing.

## A few ideas first

**The model runs somewhere else.** A large language model (an *LLM*)
such as GPT is a program run by a *provider*: OpenAI, Google, or a model
on your own computer. harnessr sends it text over the internet and reads
the reply. Commercial providers charge for each request.

**Text is measured in tokens.** Models read text as *tokens*, which are
pieces of words. In English a token is roughly four characters, so a
page of text is several hundred tokens. Providers charge per token, both
for the text you send and, at a higher rate, for the text the model
writes back.

``` r

library(harnessr)
```

``` r

hr_count_tokens("Revenue rose to 45.2 million dollars in fiscal 2024.")
#> [1] 20
```

harnessr estimates token counts itself, without asking the provider, so
it can work out what a request will cost before sending it.

**A model can only take in so much at once.** The most text a model
accepts in a single request is its *context window*. A long report may
not fit, and even when it does, models tend to overlook details in the
middle of a long prompt. harnessr cuts documents into smaller pieces,
called *chunks*, and puts the question to them in the order a reading
strategy sets.

**Models can make things up.** A model may state something the document
never says, and it can do so fluently. harnessr cannot prevent that. It
records which text each answer rests on, checks quotations against the
document, and tells you when anything went wrong. “Checking the answer”
below shows where to look.

## Practising without a key

[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
builds a stand-in model that replies with whatever an R function
returns, and you can use it anywhere a real model goes. This one gives
the same answer to every question, which is all the examples below need:

``` r

cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
old <- hr_options(verbose = FALSE)
```

`verbose = FALSE` stops harnessr printing a line for each stage; leave
it on in your own work while you are learning. In an interactive session
it also keeps a line up to date with how far a long read has got and
what it has spent.
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
returns the settings it replaced, so you can restore them later with
`hr_options(old)`.

## The core in brief

Every chat request harnessr makes goes through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
and every embedding request through
[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
whether a document reader sends it or your own code does. You can use
the core with no document at all. Each part below ends with the core
guide that covers it.

### A call

``` r

tr  <- hr_trace()
res <- hr_call(cl, "What was revenue in fiscal 2024?", trace = tr, label = "ask")
res$ok
#> [1] TRUE
res$text
#> [1] "Revenue was 45.2 million dollars."
```

A failed request does not stop your script.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
returns a result with `ok = FALSE` and the reason in `error`, so check
`ok` before you use `text`.
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
covers what a result holds, every kind of client, structured replies and
checks on a reply.

### Its trace

The trace `tr` now holds one row for the request. Its `label` is the
row’s `stage`:

``` r

as.data.frame(tr)[, c("stage", "model", "tokens_in", "tokens_out", "usd")]
#>   stage      model tokens_in tokens_out usd
#> 1   ask mock-model        14         13   0
```

A trace also records events: things that happened in a run and were not
requests, such as a request refused at a limit or a tool call of a
coding agent.
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
returns one row per event. One plain call that succeeded has none, so
this shows only the columns; “What a run did” below reads the events of
a document run:

``` r

hr_trace_events(tr)
#> [1] step   at     at_utc kind   label  detail note  
#> <0 rows> (or 0-length row.names)
```

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes a trace as one HTML page you can open in a browser or send to
someone. `timeline = TRUE` adds a drawing of the run’s steps from left
to right, with a bar for each request and the cost so far as a line. It
returns the path of the file:

``` r

page <- hr_trace_html(tr, tempfile(fileext = ".html"), timeline = TRUE)
file.exists(page)
#> [1] TRUE
```

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes a trace to a file, and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
answers the same calls from that file later, with no model and no key.
“The trace” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
covers what it records,
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers replay, and
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
reads a run back for what it did, what it cost and why it failed.

### Prices and limits

`usd` comes from the prices in harnessr’s model registry
([`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)).
The mock costs nothing. For a real model, harnessr knows the limits but
ships no prices, because providers change prices between releases. You
set the price you pay, in US dollars per million tokens. Until you do,
the model’s cost is `NA`, never 0.

Set the default model’s price, then estimate before sending anything.
Here is a 120,000-token document with a 4,000-token answer:

``` r

# Illustrative figures: use your provider's current prices.
hr_register_model(hr_options("model"), input_usd = 2, output_usd = 12)
hr_estimate_cost(hr_options("model"), input_tokens = 120000, output_tokens = 4000)
#> [1] 0.288
```

[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
covers the model registry, how to set the prices of many models from a
file and what happens to a model with no price.

Two safety limits are on from the start: 5 US dollars and 400 requests
per run. harnessr checks each request before sending it, against what
the run has spent plus the most that request could cost, and does not
send one that could pass a limit.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
then returns a result with `refused = TRUE`, and its `error` names the
limit.

``` r

unlist(hr_options()[c("max_cost_usd", "max_calls")])
#> max_cost_usd    max_calls 
#>            5          400
```

Change them with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
for example `hr_options(max_cost_usd = 20)`. To hold one question to a
limit of its own, give its trace a *governor*, the object that checks
every request against the limits:

``` r

answer_document("annual-report.pdf", "What was revenue in 2024?",
                trace = hr_trace(governor = hr_governor(max_cost_usd = 0.05)))
```

[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers the other limits, governors, and how to cache a run so you pay
for it once.

### Context

A model’s context window bounds one request, prompt and reply together.
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
works out how much of it a prompt may use:

``` r

unlist(hr_budget(hr_options("model"))[c("context_window", "input", "output")])
#> context_window          input         output 
#>        1050000         817000         128000
```

harnessr holds back a tenth of the window for error in its local token
count and gives the reply a reserve, here the model’s output cap. The
prompt gets the rest.
[`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
fits the pieces of a prompt into that room and records in the trace what
it cut. The document readers size their prompts the same way.
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
covers budgets, fitting and cutting.

### Effort

The default models also *reason* before they answer: they work through
the question in text you never see, and the provider charges for it as
text the model writes back. `effort` sets how much, for example `"low"`
or `"high"`. Unless you set it, harnessr sends no effort and the
provider’s default applies. harnessr sends it only to a model it knows
reasons. The mock is not one, so the call below gives it the default
model’s name to stand in for that model:

``` r

low <- hr_call(cl, "What was revenue in fiscal 2024?", model = hr_options("model"),
               effort = "low", trace = tr, label = "ask.low")
as.data.frame(tr)[, c("stage", "model", "effort")]
#>     stage         model effort
#> 1     ask    mock-model   <NA>
#> 2 ask.low gpt-5.6-terra    low
```

The trace records the effort each request carried; the `effort` column
appears only when a request carried one. Less reasoning costs less.
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
covers the levels, an effort per stage, and effort that rises only when
a stage goes wrong.

## Build your own harness

A *step* is an R function with a name, and a *chain* runs steps in
order. This chain asks a question, then checks in R that the reply holds
a number. If it does not, the check asks once more and says what was
missing. Both steps record their requests in one trace:

``` r

ask <- hr_step("ask", function(input, ctx) {
  list(question = input, text = hr_call(ctx$client, input, trace = ctx$trace)$text)
})
check <- hr_step("check", function(input, ctx) {
  if (!grepl("[0-9]", input$text)) {
    again <- paste(input$question, "Your last reply held no figure. Give the figure.")
    input$text <- hr_call(ctx$client, again, trace = ctx$trace)$text
  }
  input
})
with_check <- hr_chain(ask, check, name = "with-check")

own <- hr_trace()
out <- with_check$run("What was revenue in fiscal 2024?", list(client = cl, trace = own))
out$text
#> [1] "Revenue was 45.2 million dollars."
own$calls
#> [1] 1
```

The reply held a figure, so the check sent nothing and the run made one
request. A step of your own should also stop when a request fails; the
first guide below shows how.

### How do I build my own harness?

Start with the first guide. The others follow from it:

- [`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
  builds such a chain from the start, compares it with the plain call
  and changes one part.
- [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
  adds loops, branches, a person’s approval and agents.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
  replaces parts of the document and agent layers with yours.
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  tests which version works best for your work.

## The document layer

The document layer asks questions of documents. Its requests go through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and
[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
which check them against the same limits and record them in a trace of
the same kind, returned in `ans$trace`.

A long document does not fit in one request, so the document layer cuts
it into chunks. Asking a question of a document takes three decisions,
and harnessr keeps them separate so you can see and change each one:

1.  **Ingest**: get the text out of the file and tidy it.
2.  **Segment**: cut the text into chunks.
3.  **Read**: decide how the model works through the chunks. It can take
    all of them in one request, each one separately, or only the most
    relevant few, among other strategies.

A fourth choice, which model answers, is independent of all three.
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md),
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
and
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
cover one step each.

Each step is a registry you can extend without editing the package
([`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)).
The built-in entries:

- Ingest has 6 extractors and 14 individually toggleable cleaners.
- Segment has 9 segmenters.
- Read has 13 strategies, each with a distinct traversal signature.

One strategy, `agentic`, gives the model read-only tools: it searches
the chunks by words, opens the ones it picks and answers with citations,
under a cap of `max_tool_steps` requests. No recipe uses it; name it in
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
to try it.

Any ingest composes with any segmenter and any reader.
[`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
binds one of each into a named pipeline. Run a recipe alongside others
in
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
and it gives the same `$answer` and `$chunks_used`, byte for byte, as
when you run it alone.

## Your first question

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
does all three steps in one call. harnessr includes a short example
document, an annual report:

``` r

ans <- answer_document(gr_example(), "What was revenue in 2024?", client = cl)
ans$answer
#> [1] "Revenue was 45.2 million dollars."
hr_decisions(ans$trace)[, c("choice", "reason")]
#>   choice                  reason
#> 1   fast 523 tokens, limit 50000
```

With the default settings, you should see `fast`. The report fits in one
request. You can check the recorded token count and limit in the reason.
If you use a hosted client, that request includes the whole report.

That call ran three stages in order.
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
handed a `gr_document` to
[`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
which handed a `gr_chunks` to
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md).
Each request to the model goes through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
where the governor checks the limits and, for a client wrapped in
[`hr_cache_client()`](https://elkronos.github.io/harnessr/reference/hr_cache_client.md),
the cache answers a repeat. One trace records every step:

![answer_document() runs three stages in order: ingest with gr_ingest()
hands a gr_document to segment with gr_segment(), which hands a
gr_chunks to read with gr_read(), which returns a gr_answer. Each model
request goes through hr_call(), where the governor checks the limits,
the cache of a client wrapped in hr_cache_client() answers a repeat and
the client answers a miss. One trace from hr_trace() goes to every
stage, and readers size prompts with
hr_budget().](../reference/figures/document-run.svg)

With a real model you leave out `client =` and give your own file.
“Connecting to a model” below has the whole of a first paid question.

The first argument can be a path to a file, a web address, or the text
itself. A missing file whose name ends in an extension harnessr reads
(`.pdf`, `.docx`, `.md` and so on) is an error. Any other string is read
as the text of the document, including a path with a mistyped extension:
`"reports/2024/annual-report.pfd"` becomes a one-line document about a
file name. harnessr warns when such a string looks like a path (class
`gr_path_as_text`). `ans$document$source` shows which happened: the path
for a file, the address for a download, `<inline text>` for a string.

## Checking the answer

Besides the answer, `ans` holds three things to check before you rely on
it.

**`partial` says whether anything went wrong.** It is `TRUE` if:

- a request failed;
- chunks were left out because they did not fit;
- a limit on requests or spending stopped the run early;
- a reading strategy fell back to a simpler method;
- pages of the document never became text (a scanned page read without
  OCR, for example).

``` r

ans$partial
#> [1] FALSE
```

Printing a partial answer says why, and `ans$notes` holds the details.
Here is a “model” that fails every request, as a network outage would:

``` r

broken <- hr_mock_client(function(messages, params) stop("no connection"))
bad <- answer_document(gr_example(), "What was revenue in 2024?",
                       client = broken)
bad
#> <gr_answer> reader=stuff (PARTIAL)
#>   Q: What was revenue in 2024?
#>   1 model call(s), 611 in / 0 out tokens, 1 error(s), $0.0000 across mock-model, prices as of 2026-12
#>   ---
#> Not found in the part of the document that was read.
#>   ---
#>   Partial because: first error: no connection
```

The run finished and recorded the failure on the result, so check
`partial` after every run. harnessr also keeps any warnings raised along
the way in `ans$warnings` as well as printing them, so you can read them
after the console has scrolled past.

**Use
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
to check whether you got an answer.** harnessr asks the model to reply
`NOT_IN_DOCUMENT` when the text it was given does not hold the answer,
and puts the same marker in `ans$answer` when no answer came back. The
reader may have seen only part of the document. Check `partial` and the
evidence before concluding that the source lacks the information.

``` r

is_not_found(ans$answer)
#> [1] FALSE
is_not_found(bad$answer)
#> [1] TRUE
```

For `bad`, the marker means “no answer came back”, and `partial = TRUE`
marks it as a failure.

[`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
gives you, as a list, the status (`"full"`, `"partial"` or
`"not_found"`), the reasons the answer is partial and the sentence
printing shows in place of the marker. Use it to show the same words in
an app or a report:

``` r

gr_answer_notes(bad)
#> $status
#> [1] "partial"
#> 
#> $partial
#> [1] TRUE
#> 
#> $not_found
#> [1] TRUE
#> 
#> $reasons
#> [1] "first error: no connection"
#> 
#> $not_found_wording
#> [1] "Not found in the part of the document that was read."
```

That sentence misleads when the answer is partial. For `bad` it reads
“Not found in the part of the document that was read”, yet every request
failed and nothing was read. Show the reasons beside it, or in its
place, so nobody takes a failed read as a finding about the document.
Printing also says when the model reports that the document contradicts
the question’s premise; the notes leave that out, so check
`ans$premise`.

A question can also assume something the document contradicts, such as
“Why did revenue fall?” of a report in which revenue rose. Add
`premise = TRUE` to the call to have the model say so. It is off by
default. “Questions that assume something false” in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
shows it.

**`evidence` shows what the answer rests on.** Each row is a chunk the
answer drew on, with where it came from: the page, for a PDF, and the
heading it sits under. This short report fitted in a single chunk
spanning several headings, so there is one row and both are empty:

``` r

ans$evidence[, c("chunk_id", "page", "section")]
#>   chunk_id page section
#> 1        1   NA      NA
```

On a long document there is a row for every chunk used, and `page` and
`section` tell you where to find the passage. The contents of each row’s
`text` depend on the reading strategy. If the model is asked to quote
the document, harnessr checks every quotation against the text and marks
the answer `partial` if one is not there.
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
shows both.

Here that text is the whole report, which tells you where the answer
came from but not which line. You can narrow it down in four ways:

- Search the evidence for the line yourself:

``` r

lines <- strsplit(ans$evidence$text[[1]], "\n")[[1]]
grep("45.2 million", lines, value = TRUE, fixed = TRUE)
#> [1] "Northwind Instruments reported revenue of 45.2 million dollars in fiscal 2024,"
```

- Write the answer out with
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md),
  shown next. It marks the answer’s figures where they occur in the
  text.
- Ask with the recipe `"precise"`. The model copies out quotations
  first, and harnessr checks each one against the document.
- For a long document, add `cite = TRUE`. The answer then names the
  chunk behind each statement.

“Checking what an answer rests on” in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
shows the checks and what each can miss.

To see the passages in place, write the answer out as a page.
[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
shows the answer, whether it is partial, the cost, and each passage with
its page and section, with the quotation or the answer’s numbers
highlighted. In an interactive session it opens the page for you:

``` r

gr_audit_report("answer.html", answer = ans)
```

## What it cost

Every result carries a *trace*: each request sent, each reply, and the
tokens both used.

``` r

hr_trace_summary(ans$trace)[, c("calls", "tokens_in", "tokens_out")]
#>   calls tokens_in tokens_out
#> 1     1       611         13
hr_trace_cost(ans$trace)[, c("model", "calls", "usd")]
#>        model calls usd
#> 1 mock-model     1   0
```

[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) gives one
row per request, with its cost and how long it took. The `prompt` and
`reply` columns hold exactly what was sent and what came back:

``` r

as.data.frame(ans$trace)[, c("stage", "tokens_in", "tokens_out", "usd", "seconds")]
#>          stage tokens_in tokens_out usd seconds
#> 1 stuff.answer       611         13   0   0.001
```

`usd` comes from the prices you set (“Prices and limits” above). The
mock costs nothing.

To estimate a question before you ask it, cut the document and count its
tokens. This is free, because the default way of cutting sends nothing:

``` r

ch <- gr_segment(gr_ingest(gr_example()))
hr_estimate_cost(hr_options("model"), gr_chunk_stats(ch)$total_tokens, 1500)
#> [1] 0.019046
```

The estimate, in US dollars, covers sending each chunk once and a reply
of up to 1,500 tokens. The reader’s own prompts come on top, and so do
the replies to the single chunks and the requests that merge them.
[`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
counts the text you give it. Give it a path, and it counts the letters
of the path, so read the file with
[`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
first.

The limits above hold for a document run as a whole. A run stopped by
one is marked partial, and printing it names the limit that stopped it.

harnessr also refuses, before the first request, a run that could not
finish inside the limits: one that would need more than 400 requests, or
one whose chunks would cost more than 5 US dollars to send once.
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers the pre-flight check and how to cache a run so you pay for it
once.

A document run takes `effort` too, as in “Effort” above:
`effort = "low"` in
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
sends it with every request that goes to a model that reasons, and the
trace’s `effort` column records it. You can also set it by stage: low
for the many routine requests, high for the few that judge.
[`?gr_read_spec`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
lists the stages and suggests a starting point, “Reasoning effort, stage
by stage” in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
runs a read with an effort per stage, and
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
covers effort in full.

## Choosing a recipe

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
made the three decisions using a *recipe*, a named combination of
choices. The default, `"auto"`, picks one of two by the document’s
length: `"fast"`, which sends the whole document in one request, for up
to 50,000 tokens (less on a model with a small context window), and
`"thorough"`, one request per chunk plus the requests that merge the
replies, for anything longer. `ans$recipe` says which it picked:

``` r

ans$recipe
#> [1] "fast"
```

The built-in recipes:

``` r

do.call(rbind, lapply(names(gr_recipes()), function(n) {
  r <- gr_recipes(n)
  data.frame(recipe = n, chunks = r$segment$method, reading = r$read$reader)
}))
#>       recipe     chunks      reading
#> 1       fast  paragraph        stuff
#> 2    precise   sentence         skim
#> 3     needle   semantic     retrieve
#> 4   thorough  paragraph   map_reduce
#> 5     survey structural hierarchical
#> 6  narrative  paragraph       refine
#> 7    scanned       page       rerank
#> 8   research structural    iterative
#> 9  consensus  recursive     ensemble
#> 10    legacy  paragraph   map_reduce
```

A starting point for each kind of job:

| your document and question                   | try           |
|----------------------------------------------|---------------|
| short enough to send whole                   | `"fast"`      |
| the answer must rest on exact quotations     | `"precise"`   |
| one fact somewhere in a long document        | `"needle"`    |
| every mention has to be found                | `"thorough"`  |
| long, with headings, and you want a summary  | `"survey"`    |
| scanned pages, forms or invoices             | `"scanned"`   |
| an argument that builds through the text     | `"narrative"` |
| a question that needs several facts combined | `"research"`  |
| high stakes, and you want a second opinion   | `"consensus"` |

Pass the name as the third argument:

``` r

fast <- answer_document(gr_example(), "What was revenue in 2024?", "fast",
                        client = cl)
fast$reader
#> [1] "stuff"
```

Recipes differ in how many requests they send. `"thorough"` sends every
chunk to the model separately, so a long document means many requests.
`"fast"` makes one, and `"needle"` one plus the embeddings requests that
cut the document into chunks and rank them.
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
explains each reading strategy and when to use it, and how to change a
recipe’s settings or build your own.

[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
asks one question under several recipes. Give it the right answer, and
it also marks each reply:

``` r

cmp <- gr_compare(gr_example(), "What was revenue in 2024?",
                  recipes = list("fast", "thorough"), client = cl,
                  correct = "45.2 million")
cmp$summary[, c("recipe", "calls", "correct", "usd_per_correct")]
#>     recipe calls correct usd_per_correct
#> 1     fast     1    TRUE               0
#> 2 thorough     1    TRUE               0
```

The report fits in one chunk, so both recipes sent one request, and the
stand-in gives both the same reply. Even with a real model, one question
about one document describes these runs and does not show which recipe
is better.
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md)
compares versions on twelve labelled examples and shows how little even
those settle.

To choose a recipe or a model on more than one document,
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
runs each configuration several times over a labelled set of questions
under one spending limit.
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
gives accuracy, paired differences and cost, with intervals that treat
the questions about one document as a cluster. See
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

## Connecting to a model

Everything above ran on a stand-in. To use a real model you need an
account with a provider and an *API key*, a password that identifies
your account to the provider’s servers. For OpenAI, create one at
<https://platform.openai.com>.

Keep the key out of your scripts. The usual place is your `.Renviron`
file, which R reads when it starts:

``` r

file.edit("~/.Renviron")
# add this line, save the file, then restart R:
# OPENAI_API_KEY=sk-...
```

If your project is a git repository, list `.Renviron` and `.Rprofile` in
its `.gitignore`; harnessr’s own repository ignores both.

If the key is missing,
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
and
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
stop before they read your document, with an error that says how to set
it. You learn of a missing key before harnessr spends an OCR pass on a
long scan.

“Clients” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
covers the other ways to give a key, a company gateway, other providers
and local models through ellmer, and a function of your own as the
model.

Your first paid question can look like this.
[`hr_api_key()`](https://elkronos.github.io/harnessr/reference/hr_api_key.md)
stops with an explanation when R cannot see the key. It returns the key,
so [`invisible()`](https://rdrr.io/r/base/invisible.html) keeps it off
your screen. The price lets harnessr hold the run to the limit, and the
estimate tells you what to expect before anything is sent. The question
sends text from your file to the provider, so choose one you may share:

``` r

invisible(hr_api_key())
# Illustrative figures: use your provider's current prices, in US dollars per
# million tokens.
hr_register_model(hr_options("model"), input_usd = 2, output_usd = 12)
hr_options(max_cost_usd = 0.50, verbose = TRUE)

chunks <- gr_segment(gr_ingest("annual-report.pdf"))
hr_estimate_cost(hr_options("model"), gr_chunk_stats(chunks)$total_tokens, 1500)

ans <- answer_document("annual-report.pdf", "What was revenue in 2024?")
ans
ans$partial
hr_trace_cost(ans$trace)
```

Leaving out `client` is what makes the call go to the real model.

## What you can change

A recipe is a set of settings, and you can change every one of them. The
table groups them by the stage of a run they belong to:

``` r

settings <- gr_settings_table()
table(factor(settings$stage, unique(settings$stage)))
#> 
#>       ingest      segment         read       screen      extract   synthesise 
#>           22           20           55           42           11           33 
#>     evaluate conversation      options 
#>           35           25           47
```

| stage | settings | where you set it | guide |
|----|----|----|----|
| ingest | 22 | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md), or by name in [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md) |
| segment | 20 | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md), or by name | [`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md) |
| read | 55 | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md), or by name; [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) for a folder | [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md) |
| screen | 42 | the arguments of [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) and the functions beside it | [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) |
| extract | 11 | the arguments of [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) |
| synthesise | 33 | the arguments of [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) and the functions beside it | [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) |
| evaluate | 35 | the arguments of [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md), [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) and [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md), [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md), [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md) |
| conversation | 25 | the arguments of [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md), [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) and [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md) | [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md) |
| options | 47 | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md), for the whole session | [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md), [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md), [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md), [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md), [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md) |

[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
lists all 290 with their defaults, and “Settings to try first” there
says which to change first and when.
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
returns them in R. To compare the values of a setting,
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
builds one version per value, as
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
shows.

## More than one document

For a folder of documents,
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
asks the same question of each file and returns one row per document.
For a literature review,
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
decides which documents meet your criteria,
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
builds a table of the details you ask for, and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
writes up the findings with each statement citing the study it came
from.
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
covers each of these.

In these runs the limits of 5 US dollars and 400 requests apply to each
document.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
also stop once the whole run has spent 25 US dollars, and keep every
finished answer. Set `max_total_usd` to change that. `Inf` switches it
off, and the result says so. The dollar limit needs a model with a
registered price.

## A coding-agent run

The `ag_` functions point a model at a git repository.
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
says what to change and which tests check it, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
runs the task in a sandbox: a fresh copy of the repository at a commit,
never your working folder. The model works through a small set of tools,
and
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
checks every call before it runs. Caps on money, steps, time, calls and
tokens are on by default. A run ends in one of eight states, such as
`"passed"` or `"budget"`, and returns its change as a patch. Your own
files change only when you turn on applying patches and the tests pass.
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
follows a small run offline from the task to the patch, and
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
puts an agent into a workflow of your own (“Use agents as steps” in
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)).

## What a run did

A trace answers what a run did after it has ended, with no model and no
key. This is the trace of the first question you asked. Its events are
the parts of the run that were not requests:

``` r

hr_trace_events(ans$trace)[, c("kind", "label")]
#>    kind       label
#> 1 local      ingest
#> 2 local auto_recipe
#> 3 local     segment
#> 4 local   preflight
```

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes the same trace as a page, with each request, its tokens and its
cost, and the events:

``` r

page <- hr_trace_html(ans$trace, tempfile(fileext = ".html"))
file.exists(page)
#> [1] TRUE
```

Open it with `utils::browseURL(page)`. The page leaves out the text of
prompts and replies. `hr_trace_html(ans$trace, text = "collapsed")` puts
it in; that page holds text of your document, so keep it as private as
the document.

A coding-agent run also leaves a folder.
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
reads the runs under a folder and says in words what went wrong, and
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
runs one again from its recording, with no model, and checks that the
patch comes out the same.
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
works through both kinds of run: what it did, what it cost, what each
part changed and why it failed.

## Next

Pick the row that matches what you want to do:

| I want to | Start with | Then |
|----|----|----|
| ask a question of one document | this guide (Get started) | [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md), [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md), [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md) |
| build a harness of my own and test it | [`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md) | [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md), [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md), [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md) |
| find out which of my prompts or models is better | [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md) | [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md) |
| review a folder of documents | [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) | [`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md), [`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md), [`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md) |
| call a model with limits and a record | [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md) | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md), [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md) |
| build a workflow with checks, loops or a person’s approval | [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md) | [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md), [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) |
| add a reader, tool or step of my own | [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md) | [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md) |
| run a coding agent on a repository | [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) | [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md), [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md), [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md) |
| have several agents work at once | [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) | [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md), [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md) |
| see what a run did, what it cost and why it failed | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md), [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| see which modules a configuration switches on, and whether they fired | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md), [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md) |
| replay a recorded run offline | [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md), [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| compare settings before changing one | [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md) | [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md), [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md) |
| follow a long run while it goes on, or ask it to stop | [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md) | [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md) |
| let a rule or a model take over a step that waits for me | [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md) | [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md), [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md) |

[`vignette("articles")`](https://elkronos.github.io/harnessr/articles/articles.md)
gives one paragraph per guide, with the functions each one shows.
`browseVignettes("harnessr")` lists the guides you installed, and
[`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md)
lists every option with its default.

## Glossary

**API key**: a password identifying your account to a provider.

**Arm**: one version in a comparison, such as a chain, a recipe or a
prompt.

**Benchmark**: versions run several times over items whose right answer
you know.
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
makes one.

**Cap**: a limit on money, steps, time, calls or tokens that ends a run
when it is reached.

**Chain**: steps that run in order as one arm.
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
makes one.

**Chunk**: a piece of a document small enough to send to the model.

**Configuration**: the settings of one coding-agent run, from
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).

**Context window**: the most text a model accepts in one request.

**Embedding**: a list of numbers standing for a piece of text, used to
find chunks similar to a question.

**Event**: something a trace records that is not a request, such as a
tool call, a policy decision or a refused request.
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
lists them.

**Evidence**: the text an answer rests on, in `ans$evidence`.

**Flow**, or workflow: steps with branches and loops.
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
makes one.

**Gate**: the test of a proposed change on tasks held out for it, with
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md).
It decides about a setting, where the *test gate* below decides about
one run.

**Governor**: the object that holds a run’s limits and checks each
request against them before it is sent.
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
makes one.

**Harness**: the code around a model: what is sent, what is done with
the reply, when to ask again and when to stop.

**LLM**: large language model, the program that reads and writes text.

**Mock client**: a stand-in for a model that runs an R function, for
practising and testing without cost.

**Partial**: `ans$partial` is `TRUE` when a request failed, chunks did
not fit and were left out, the run stopped early, a reading strategy
fell back to a simpler method, or pages of the document never became
text. Printing the answer says which.

**Patch**: the change a coding-agent run returns, as a diff against the
commit it started from.

**Planner**: a model that decides whether to divide a task among the
agents of a swarm, and how.

**Prompt**: the text sent to a model in one request.

**Proposal**: a change and the comparison that will test it, written
down before the test with
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md).

**Provider**: the company or program that runs the model.

**Reader**: a strategy for working through the chunks.

**Recipe**: a named combination of an ingest, a segmentation and a
reader.

**Run folder**: the files one coding-agent run writes, among them
`run.json`, `trace.json`, `patch.diff`, `result.json` and `report.html`.

**Sandbox**: the fresh copy of the repository a coding-agent run works
in.

**Segmenter**: a method of cutting text into chunks.

**Step**: one part of a run, such as a model call or a check.
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
makes one.

**Swarm**: several coding agents at once, each on work of its own, under
one budget. They do not talk to each other.

**Team**: agents that send each other messages, in rounds.

**Terminal state**: how a coding-agent run ended, one of eight, such as
`"passed"` or `"budget"`.

**Test gate**: the tests a coding-agent run must pass before it ends as
`"passed"`.

**Token**: the unit models read and providers charge by, roughly four
characters of English.

**Trace**: the record of every request, reply and event in a run.
