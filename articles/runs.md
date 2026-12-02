# Limits, caching and replay

Every stage of harnessr except one is a pure function of its input.
Extraction, cleaning, segmentation, ranking and merging give the same
result every time. The model call is the exception. It is the only step
that costs money and the only one that can die halfway through a long
run. Above a temperature of zero, it is also the only step whose reply
can differ from one call to the next.

This guide covers how harnessr handles that step: the record each run
keeps, the limits every request is checked against before it is sent, a
cache that makes a repeat free, and a replay that reproduces a run from
its trace with no key and no spend. “Saving and sharing runs” keeps many
runs in a store you can list, replay and query with SQL. “Files harnessr
writes” gives the rules that harnessr’s newer file formats follow.
harnessr ships no model prices: “Prices” in
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
shows how to set the prices you pay and keep them current, with the
model registry and token counts. How much a reasoning model reasons, and
effort that rises only when a stage needs it (`effort_mode`), are in
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md).
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
introduces the package and its ideas.

## Setting up

The examples run offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
plays the part of the model, and `embedder = "lexical"` gives free,
deterministic word-overlap vectors in place of an embeddings endpoint.

A mock costs nothing, so the spending limits below would have nothing to
count. The examples give it a price instead.
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
registers the model id `"priced-mock"` at \$2 per million input tokens
and \$8 per million output tokens. Runs that name that model are priced
at those rates, and most runs below do.

``` r

library(harnessr)

# Illustrative prices for a stand-in model. For a real model, use your
# provider's current prices.
hr_register_model("priced-mock", context_window = 128000, max_output = 4096,
                  input_usd = 2, output_usd = 8)
old <- hr_options(verbose = FALSE, embedder = "lexical")

cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
```

## What a run records

The answer carries everything in this section, and `print(ans)` sums it
up: the cost, where the evidence came from and, for a partial answer,
why.

``` r

ans <- answer_document(gr_example(), "What was revenue?", "thorough",
                       client = cl, model = "priced-mock", max_tokens = 150)
ans
#> <gr_answer> reader=map_reduce
#>   Q: What was revenue?
#>   11 model call(s), 2444 in / 143 out tokens, 0 error(s), $0.0060 across priced-mock, prices as of 2026-12
#>   ---
#> Revenue was 45.2 million dollars. 
#>   ---
#>   Evidence: chunk 1, chunk 2, chunk 3 ("Operations"), chunk 4, chunk 5, chunk 6, and 4 more
```

Check `ans$partial` first. `TRUE` means something degraded, and
`ans$notes` lists what: `dropped_chunks`, `failed_calls`,
`unread_pages`, `call_cap_reached`, `cost_cap_reached` and so on.
`ans$warnings` holds every warning raised while the document was read.

The trace holds every request the run made.
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
gives the totals,
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
the bill by model, and
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) one row
per request with its stage, tokens, cost, time, prompt and reply:

``` r

hr_trace_summary(ans$trace)[, c("calls", "cached", "tokens_in", "tokens_out", "errors")]
#>   calls cached tokens_in tokens_out errors
#> 1    11      0      2444        143      0
hr_trace_cost(ans$trace)[, c("model", "calls", "paid_calls", "usd", "priced", "as_of")]
#>         model calls paid_calls      usd priced   as_of
#> 1 priced-mock    11         11 0.006032   TRUE 2026-12
as.data.frame(ans$trace)[, c("step", "stage", "tokens_in", "tokens_out", "usd")]
#>    step      stage tokens_in tokens_out      usd
#> 1     4 map.answer       204         13 0.000512
#> 2     5 map.answer       210         13 0.000524
#> 3     6 map.answer       227         13 0.000558
#> 4     7 map.answer       179         13 0.000462
#> 5     8 map.answer       221         13 0.000546
#> 6     9 map.answer       221         13 0.000546
#> 7    10 map.answer       228         13 0.000560
#> 8    11 map.answer       226         13 0.000556
#> 9    12 map.answer       205         13 0.000514
#> 10   13 map.answer       227         13 0.000558
#> 11   14     reduce       296         13 0.000696
```

The token totals measure the prompts and replies, so they show the size
of a run. The bill comes from
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
which counts only the calls that were issued. A call answered from a
cache or a recording spent nothing, however long its prompt. A model
with no registered price contributes `NA`, never 0, so no total can
leave one out unnoticed.

Each row also says where its price came from: `priced` (whether the
model has a price), `as_of` (the month of that price) and `certain`
(`FALSE` when the registry only guessed the model from its name). Every
report of a cost in dollars carries the same three columns, and a
printed cost gives the month, as in “prices as of 2026-11”. For a model
with no price it prints “no price set for” the model and names
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
and
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md).
A total over several models, some without a price, says it covers the
priced models only.

[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
prices a run before you make it:

``` r

hr_estimate_cost("priced-mock", input_tokens = 120000, output_tokens = 4000)
#> [1] 0.272
```

With `detail = TRUE` it returns the figure with the same three columns:

``` r

hr_estimate_cost("priced-mock", 120000, 4000, detail = TRUE)
#>         model   usd priced   as_of certain
#> 1 priced-mock 0.272   TRUE 2026-12    TRUE
```

### What each request records

Each request is one entry in `trace$steps`. Besides its label, prompt,
reply and the model requested, a step records:

- `params`, what the call asked for, and `params_sent`, the request as
  it went out with every default resolved: the model, `api`, `base_url`,
  the output cap sent, the temperature (`NA` when none was sent), the
  effort, the schema name, and SHA-256 hashes of the JSON schema and of
  any extra body fields. A small cap sent to a reasoning model is raised
  to 2048, and `params_sent` shows the raised cap.
- `served_model`, `response_id` and `fingerprint`, where the provider
  returns them. `model` keeps the model requested, and the step is
  priced and replayed by that model.
- `attempts`, the number of requests sent, retries included (0 for a
  reply from a cache or a recording), and `started_utc` and `ended_utc`
  in ISO 8601 UTC.
- `tokens`, with `provenance`: `"reported"` by the provider, `"counted"`
  here with the `"tiktoken"` tokenizer, or `"estimated"` with another
  one. Reasoning and cached input tokens the provider reports are kept
  as `tokens$reasoning` and `tokens$cached_input`, as parts of `output`
  and `input` rather than additions.

``` r

step <- ans$trace$steps[[length(ans$trace$steps)]]
str(step[c("label", "attempts", "started_utc", "tokens")])
#> List of 4
#>  $ label      : chr "reduce"
#>  $ attempts   : int 1
#>  $ started_utc: chr "2026-12-02T14:07:17.549Z"
#>  $ tokens     :List of 3
#>   ..$ input     : int 296
#>   ..$ output    : int 13
#>   ..$ provenance: chr "estimated"
str(step$params_sent)
#> List of 9
#>  $ model          : chr "priced-mock"
#>  $ api            : chr "mock"
#>  $ base_url       : chr "mock://"
#>  $ max_output     : int 1500
#>  $ temperature    : num NA
#>  $ effort         : chr NA
#>  $ schema_name    : chr NA
#>  $ schema_hash    : chr NA
#>  $ extra_body_hash: chr NA
```

A mock reports no usage, so its counts are estimated.
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
gives the share of requests whose counts were estimated as
`usage_estimated`, and [`print()`](https://rdrr.io/r/base/print.html) on
a trace reports that share when it is above zero.

`refine` and `hierarchical` also record the length of the state they
carry forward:

- Each `refine.draft` and `refine.revise` step has `state$tokens_in`,
  the length of the draft the request carried, and `state$tokens_out`,
  the length of the draft carried on from it (the old draft when the
  reply was unusable).
- Each `hier.summarise.L<k>` step has the length of the text it
  summarised and of the summary it returned.
- Each level adds a local `hier.state.L<k>` step with the number of
  summaries handed on and their combined length.

A draft that shrinks sharply in one revision shows up in these fields.

Each cut made to fit a limit writes a local `truncate` step. It holds
where the cut was made (`detail$where`), the token limit, and the tokens
before, kept and dropped. A `refine` or `hierarchical` answer also adds
up the tokens cut in `notes$tokens_truncated`, and printing the answer
reports how many tokens were cut to fit. Here a model with a 1,000-token
window makes `refine` cut its growing draft:

``` r

hr_register_model("small-window", context_window = 1000, max_output = 500,
                  input_usd = 2, output_usd = 8)
long_draft <- paste(rep("Revenue was 45.2 million dollars, and the draft says so.", 30),
                    collapse = " ")
cut <- answer_document(gr_example(), "What was revenue?", "fast",
                       client = hr_mock_client(function(messages, params) long_draft),
                       reader = "refine", model = "small-window",
                       max_tokens = 120, max_answer_tokens = 200)
cuts <- Filter(function(s) identical(s$label, "truncate"), cut$trace$steps)
str(cuts[[1]]$detail)
#> List of 6
#>  $ where         : chr "refine.draft"
#>  $ limit         : int 280
#>  $ tokens_before : int 453
#>  $ tokens_kept   : int 271
#>  $ tokens_dropped: int 182
#>  $ chunk_id      : int 2
cut$notes$tokens_truncated
#> [1] 910
```

A cut can also be made at `refine.excerpt`, `refine.ledger`,
`hier.summaries`, `preview.skim`, `preview.outline`, `<label>.input` for
a finding cut to fit a merge, `<label>.giveup` for the capped findings a
failed merge returns, `segment.contextual.header`,
`segment.contextual.document`, `screen.opening`, `synthesise.gaps` and
`embed.input`.

A trace also records who the run is for and the settings it ran under.
[`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
takes `system`, `owner`, `run_by`, `purpose` and `approved_by`.
`hr_options(actor = list(...))` sets them for every trace, and a field
you set in neither place is `NA`. `trace$config` is a snapshot of the
options in force when the trace was made, plus the R version. It leaves
out the values of `api_headers`, since they can hold credentials.

``` r

tr <- hr_trace(owner = "finance team", run_by = "ana", purpose = "Q3 check")
tr
#> <gr_trace run_20261202140717.967_03f2c4>  0 steps, 0 model calls, 0 in / 0 out tokens, 0 error(s)
#>   cost: no cost recorded
#>   actor: owner = finance team, run_by = ana, purpose = Q3 check 
#>   started: 2026-12-02T14:07:17.967Z
names(tr$config)
#> [1] "options"   "r_version"
```

`as_json(ans)` writes the answer with every prompt and response of its
run.
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes the trace alone, and a replay reads that file.
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads it back as a trace you can print, summarise and price but not
record on (see “Reading a saved trace” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).

### Errors and warnings by class

Errors are classed, so you can catch a specific failure:

- `gr_auth_error`, `gr_file_not_found`, `gr_empty_document`,
  `gr_unsupported_format`, `gr_overflow`, `gr_call_cap`, `gr_cost_cap`,
  `gr_budget_error`, `gr_unknown_model`, `gr_unknown_override`,
  `gr_no_recipes`, `gr_bad_ensemble` and `gr_missing_dep`.
- `gr_bad_setting` for a setting outside its choices
  ([`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
- `hr_unknown_effort_key`
  ([`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)),
  and `hr_unpriced_model` when `allow_unpriced = FALSE` refuses a model
  with no price.
- `hr_dim_mismatch` when two vectors of different lengths are compared,
  such as a lexical fallback vector against an API embedding.

Degradations are classed warnings:

- `gr_segment_fallback`, `gr_embed_fallback`, `gr_rerank_degraded`,
  `gr_iterative_degraded`, `gr_ensemble_degenerate`,
  `gr_duplicate_recipe` and `gr_ocr_unavailable`.
- `gr_clamped` with `hr_param_clamped` for a parameter moved to its
  nearest bound
  ([`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
- `gr_parallel_share` for a parallel item whose share refused a later
  request (below).
- `gr_bad_correct` for a
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  `correct` function that fails (below).
- `gr_unclear_dropped` when
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  leaves unclear screening records out
  ([`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)).
- `hr_unpriced_model` for a request sent to a model with no price under
  a spending limit, and `hr_stale_price` for a cost computed from old
  prices, each once per model per session (below).

In an interactive session, a long read keeps one progress line up to
date with the number of chunks read and the spend so far.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
also reports the spend so far before each document.

## Limits

Two limits are on by default: a run may spend \$5 and make 400 calls.

``` r

unlist(hr_options()[c("max_cost_usd", "max_calls")])
#> max_cost_usd    max_calls 
#>            5          400
```

They are checked at two points. Before the first request, a run is
refused, with a classed error that names the option to change, when:

- it would need more calls than `max_calls`, or
- its reader sends every chunk, and sending them would already cost more
  than `max_cost_usd`.

Here `map_reduce` over five chunks needs six calls:

``` r

chunks <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 150))
spec <- gr_read_spec(reader = "map_reduce", model = "priced-mock")

tryCatch(
  gr_read(chunks, "What was revenue?", cl, spec,
          trace = hr_trace(governor = hr_governor(max_calls = 3))),
  gr_call_cap = function(e) conditionMessage(e))
#> [1] "Reader 'map_reduce' over 5 chunks would need about 6 more model calls (0 already made this run), above the 3-call cap. Use a larger `max_tokens` when segmenting (fewer chunks), pick a top-k reader, or raise hr_options(max_calls = ...)."
```

### Every request is checked before it is sent

The second check runs on every request before it goes out. It compares
the limit with what the run has spent plus the most the request could
cost: its prompt at the input price and its output cap at the output
price. The prompt count includes the JSON schema and extra body fields
the request carries and a few tokens of framing per message, since the
provider bills for all of that. That count is then raised by
`safety_margin`. A request that could take the run past a limit is not
sent, so a run ends at or under its limit rather than one request over
it.

Under a limit of one cent, the five chunk requests below go out and the
merge does not. The merge’s reply cap is 1500 tokens, which at \$8 per
million could cost more than the run has left, so the answer comes back
partial:

``` r

tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.01))
capped <- gr_read(chunks, "What was revenue?", cl, spec, trace = tr)
capped$partial
#> [1] TRUE
data.frame(calls = tr$calls, spent_usd = tr$spent_usd, stop_reason = tr$stop_reason)
#>   calls spent_usd stop_reason
#> 1     5  0.002428        cost
tr$refusals[[1]]$message
#> [1] "spending limit reached: the 'reduce' request could cost up to $0.01 (up to 232 prompt tokens, and 1500 reply tokens at its cap), and the run has spent $0.0024 of its $0.01 limit, so it was not sent; raise hr_options(max_cost_usd =) or ask for a smaller max_output"
```

The bound assumes two things harnessr cannot see. The provider must stop
each reply at its cap, and its count of the prompt must fall within
`safety_margin` of the local tokenizer’s.

A run that leaves its output caps at the model’s limit stops while it
still has headroom that a smaller cap would have used. With the merge’s
reply held to 500 tokens, the same run fits:

``` r

tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.01))
fits <- gr_read(chunks, "What was revenue?", cl,
                gr_read_spec(reader = "map_reduce", model = "priced-mock",
                             max_answer_tokens = 500),
                trace = tr)
fits$partial
#> [1] FALSE
data.frame(calls = tr$calls, spent_usd = tr$spent_usd)
#>   calls spent_usd
#> 1     6  0.002922
```

A refused request is not a call, and it adds nothing to the trace’s
calls, steps or spend.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
first signals a condition of class `hr_budget_refused`, which you can
catch to stop the run there. Otherwise it returns the request as a
failed result with `refused = TRUE` and an error naming the limit. The
trace lists the request in `refusals`, sets `budget_stop` and names the
limit in `stop_reason`: `"calls"`, `"cost"`, `"tokens"`, `"output"`,
`"model"` or `"unpriced"`. Readers and review stages mark the answer or
section partial and do not count the refused request as failed.

The check sits on the call path itself, so it covers every request:
readers, judges, the ensemble’s adjudication, conflict resolution in
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
context and proposition segmentation, claims, outlines, screening,
synthesis, embeddings, and any request a custom reader or a script makes
with
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md).

### A governor for one run

[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
holds a run’s six limits. Attach one with `hr_trace(governor = )`. A
trace without a governor reads the limits from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
at each check.

| limit | what it holds | default |
|----|----|----|
| `max_calls` | requests the run may make, cache hits and embeddings included | 400 |
| `max_cost_usd` | what the run may spend, in USD | 5 |
| `max_tokens_total` | tokens of every prompt, reply and embedded text | off |
| `max_output_tokens` | the largest output cap one request may carry; a request with a larger one is refused, not cut down | off |
| `allowed_models` | the model ids the run may call, text and embedding models alike | any |
| `allow_unpriced` | whether a model with no registered price may be called under a spending limit | `TRUE` |

Each limit is also an option of the same name:
`hr_options(max_tokens_total = 50000)` sets it for every run, and each
trace’s config snapshot lists all six. `NULL` or `Inf` removes a limit.
A limit that cannot be compared is refused as soon as you set it:

``` r

tryCatch(hr_options(max_cost_usd = NA), error = function(e) conditionMessage(e))
#> [1] "hr_options(max_cost_usd = ) must be a single number or NULL, not NA. A limit that cannot be compared is not a limit, so this is refused here rather than ignored later."
```

A request to a model the run may not call is refused the same way as one
over budget:

``` r

tr <- hr_trace(governor = hr_governor(allowed_models = "gpt-4o"))
res <- hr_call(cl, "What was revenue?", model = "priced-mock", trace = tr)
data.frame(refused = res$refused, stop_reason = tr$stop_reason)
#>   refused stop_reason
#> 1    TRUE       model
```

[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
keep a trace of their own and fold it into the trace you pass them.
Their requests are held to that trace’s governor, less what it has
already spent and the tokens it has used. `max_calls` stays a limit per
document and per stage.
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
holds the whole comparison to `max_cost_usd` and `max_tokens_total`.

### A reserve for the closing request

A reader that works in rounds answers in one last request. When the
rounds use up the limit, that request is refused, and the rounds already
paid for end with no answer. `reserve_calls` and `reserve_usd` hold part
of `max_calls` and `max_cost_usd` back for such a request. An ordinary
request is refused once it would reach into the reserve; a request sent
with `hr_call(closing = TRUE)` may spend it. The readers mark their
final request this way, such as the `iterative` reader’s final answer
and the `map_reduce` reader’s last merge.

``` r

tr <- hr_trace(governor = hr_governor(max_calls = 3, reserve_calls = 1))
rounds <- vapply(1:3, function(i) hr_call(cl, "Read on.", trace = tr)$ok, logical(1))
answer <- hr_call(cl, "Answer now.", trace = tr, closing = TRUE)
c(rounds = rounds, answer = answer$ok)
#> rounds1 rounds2 rounds3  answer 
#>    TRUE    TRUE   FALSE    TRUE
tr$refusals[[1]]$message
#> [1] "call cap reached: the run has made 2 of the 3 calls it may make, with 1 kept for closing requests, so the 'call' request was not sent; raise hr_options(max_calls =) or lower reserve_calls"
```

The third round was refused, so the answer had its call. Both reserves
default to 0, which holds nothing back and leaves every request as it
was. A reserve larger than its limit is refused with class
`hr_bad_reserve`.

### Models with no price

harnessr ships no prices, so a model has none until you set it. A
language model with no price adds nothing to the spend, so the spending
limit cannot hold it. Under `max_cost_usd`, a request to such a model is
still sent: the trace prices it `NA`, never 0, and the first request to
each such model in a session warns with class `hr_unpriced_model`.
`max_calls` and `max_tokens_total` still count the request.
`allow_unpriced = FALSE`, in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
or
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
refuses it instead, with `stop_reason` `"unpriced"`.

[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
shows how to set prices for one model or many, runs both cases, and
covers the warning harnessr gives when the prices you set grow old.

### Parallel batches

With `parallel = TRUE`, per-chunk requests go out in batches that cannot
be stopped part way. The limits apply to them like this:

- Each worker’s items are held to an equal share of the calls and
  dollars the run has left.
- An item that its worker’s share refuses before it is sent runs again
  in the calling process, against the run’s own limits.
- A batch the run’s limits cannot cover runs in the calling process
  instead of being split across workers.
- Batch items make one request each. An item that made more, and had a
  later one refused by its share, warns with class `gr_parallel_share`,
  and the run is not marked as stopped.

## Paying once

[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
stores each successful response, keyed on the exact request. A repeat is
free and identical:

``` r

cache  <- hr_cache(file.path(tempdir(), "harnessr-runs-cache"))
cached <- hr_cache_client(cl, cache)

first  <- answer_document(gr_example(), "What was revenue?", "thorough",
                          client = cached, model = "priced-mock")
second <- answer_document(gr_example(), "What was revenue?", "thorough",
                          client = cached, model = "priced-mock")

hr_trace_summary(second$trace)[, c("calls", "cached", "tokens_in")]
#>   calls cached tokens_in
#> 1     1      1       607
hr_trace_cost(second$trace)[, c("calls", "paid_calls", "usd")]
#>   calls paid_calls usd
#> 1     1          0   0
```

`cached` counts the calls answered from the cache instead of the
network, so `calls - cached` is what the run paid for. The token counts
stay, since they show how big the prompts were. A run with
`cached == calls` cost nothing, though, so do not pass its totals to
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
and call the result a bill.

The key covers everything that can change the reply: the messages, the
model, the resolved output cap, the temperature, the reasoning effort,
the JSON schema, any extra body fields, the API shape and the base URL.
It leaves out the API key, the headers, the timeout and the retry
policy, since the model sees none of them. If a header changes which
model answers, give that client its own `base_url` or `model` so the
cache can tell the two apart.

These replies are never cached, so running again asks again:

- failures: a rate limit or a refusal belongs to the moment, and storing
  one would make a blip permanent;
- a reply cut off at its output cap;
- a structured reply that does not fit its schema, when the readers or
  `ctx$call_json()` in a benchmark arm make the request.
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  does not parse a reply, so it caches a reply to a schema call like any
  other (see
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).

The default directory is under
[`tempdir()`](https://rdrr.io/r/base/tempfile.html), so a cache costs
nothing and vanishes with the session. For a long run, point it at a
lasting directory to make the run resumable. After a crash, a restart
gets every completed call from the cache instead of paying for it again:

``` r

hr_options(cache_dir = tools::R_user_dir("harnessr", "cache"))
```

[`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md)
reports entries, bytes, hits, misses and writes, and
[`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md)
empties a cache. Set `write = FALSE` to run against a frozen cache, or
`read = FALSE` to refresh entries already stored.

### Repeated draws

At a temperature above zero, a cache hit replays one sample instead of
drawing a new one. That makes a run reproducible. It also turns N
identical calls into one draw repeated N times, so any check that
compares them sees perfect agreement. To keep N draws, give each call
its own `draw_index`. An index above 0 is part of the key, so draws 1 to
N are N entries, and a rerun gets the same N replies back in the same
order:

``` r

n <- 0
sampler <- hr_mock_client(function(messages, params) { n <<- n + 1; paste("draw", n) })
sampler <- hr_cache_client(sampler, hr_cache(file.path(tempdir(), "harnessr-runs-draws")))

vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")
#> [1] "draw 1" "draw 2" "draw 3"
vapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k)$text, "")
#> [1] "draw 1" "draw 2" "draw 3"
```

The cache answers the second line. A call with the default
`draw_index = 0` keys as an ordinary call always has. For new replies to
draws already stored, use a fresh directory or `read = FALSE`.

### Older caches

Entries are keyed by a SHA-256 hash under `harnessr-cache-v3`. Calls
with no draw index still read entries written under the old key,
`readgpt-cache-v2`, by readgpt 0.6.0 and earlier builds of harnessr. The
first reply found that way in a session warns once, with class
`hr_legacy_key`, and
[`hr_cache_stats()`](https://elkronos.github.io/harnessr/reference/hr_cache_stats.md)
counts these replies as `legacy_hits`. Old entries are never rewritten,
and
[`hr_cache_clear()`](https://elkronos.github.io/harnessr/reference/hr_cache_clear.md)
removes both kinds. With `tools::R_user_dir("harnessr", "cache")` set,
entries readgpt kept in `tools::R_user_dir("readgpt", "cache")` are read
too, after it.

## Replaying a run

A trace records every prompt and every response, which makes it a
complete transcript of the only non-deterministic part of the pipeline.
A trace plus the source document reproduces a run exactly, with no key
and no spend:

``` r

f <- file.path(tempdir(), "run.json")
hr_trace_save(first$trace, f)

replayed <- answer_document(gr_example(), "What was revenue?", "thorough",
                            client = hr_replay_client(f), model = "priced-mock")
identical(replayed$answer, first$answer)
#> [1] TRUE
```

Publish the trace with the paper, and a reader can reproduce the run
instead of paying to approximate it. A trace file also makes a bug
report you can run again, since it records exactly what went wrong.

A replay matches each reply on the key `harnessr-replay-v2`, which each
step records as `replay_key`. The key covers:

- the prompt messages;
- the model the call asked for, and its effort;
- its temperature, once the session default is filled in;
- the output cap asked for, and its JSON schema.

A prompt with no recorded reply raises `gr_replay_miss` rather than
getting an invented answer. A miss means the replay has diverged from
the recording, and a result that looks like the original but differs
from it is worse than no replay at all. If the prompt was recorded under
other settings, the error message names the recorded temperature, cap or
schema next to the ones asked for. Pass `strict = FALSE` to run a
partial recording anyway.

Asking a replay for more replies than were recorded is an error too, of
class `hr_replay_exhausted`. Draw k of a request gets the reply recorded
for that draw:

``` r

tr <- hr_trace()
n <- 0
sampler <- hr_mock_client(function(messages, params) { n <<- n + 1; paste("draw", n) })
invisible(lapply(1:3, function(k) hr_call(sampler, "Pick one.", draw_index = k, trace = tr)))

rp <- hr_replay_client(tr)
vapply(1:3, function(k) hr_call(rp, "Pick one.", draw_index = k)$text, "")
#> [1] "draw 1" "draw 2" "draw 3"
tryCatch(hr_call(rp, "Pick one.", draw_index = 4),
         hr_replay_exhausted = function(e) conditionMessage(e))
#> [1] "The recording holds no reply for draw 4 of this request; it holds 3 draw(s) of it. The replay is making more calls than the recorded run did, so it is not reproducing that run. Pass on_exhausted = \"flag\" to hr_replay_client() to repeat the last recorded reply instead, counted in $stats()$repeats."
```

`hr_replay_client(on_exhausted = "flag")` repeats the last recorded
reply instead, as every replay did before, and counts each repeat in
`$stats()$repeats`. A step recorded before `replay_key` existed is
looked up by the old key, `readgpt-replay-v1`, which covers messages,
model and effort only. Such a lookup warns with `hr_legacy_key` once per
recording in a session.

### Embeddings in a replay

A trace records each embeddings request and its cost. It does not keep
the vectors that came back. A replay reproduces a run’s chunk ranking
exactly only when the recording used a deterministic embedder and the
replay uses the same one. Both conditions must hold: a replay of an
API-embedded run with a deterministic local embedder would compute
vectors the original never saw, and the result would look exact.

In any other case the replay warns (`gr_replay_no_embeddings`) and falls
back to lexical vectors. Lexical vectors place semantic cuts and rank
chunks differently, so a replay of a run that used embeddings (the
`needle` recipe, the `retrieve` and `iterative` readers, the `semantic`
segmenter) usually sends prompts the recording does not hold. A strict
replay then stops with `gr_replay_miss`, and the error message names
this cause.

Record a run you intend to publish with
`hr_options(embedder = "lexical")`, as this guide does, or with your own
embedder registered as `deterministic = TRUE`:

``` r

run <- answer_document(gr_example(), "What was revenue?", "needle",
                       client = cl, model = "priced-mock")
again <- answer_document(gr_example(), "What was revenue?", "needle",
                         client = hr_replay_client(run$trace), model = "priced-mock")
identical(again$chunks_used, run$chunks_used)
#> [1] TRUE
```

### Limits in a replay

A saved trace records whether a limit cut the run short, in
`budget_stop` and `stop_reason`. A replay under the limits the run was
recorded with stops at the same point. Replayed calls count against
`max_calls` as they did when recorded.

Spend depends on how the recorded run ended. If the spending limit
stopped it, each replayed call counts its recorded cost against
`max_cost_usd`, in the trace’s `replayed_usd`, though nothing is spent.
For any other run, replayed calls count nothing against it, so the
replaying session’s limit does not stop a replay of an expensive run. A
replay under a higher limit that asks for a call past the recorded stop
gets a `gr_replay_miss` that says so.

A trace keeps only a hash of the JSON schema a call requested, in the
step’s key. In a recording made before `replay_key` existed, two calls
that differ only by schema, temperature or output cap share a reply.

## Comparing what recipes cost

[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
runs several recipes over one document on one trace. Its `summary` has a
row per recipe with what the recipe cost:

- `calls`, `tokens_in` and `tokens_out`;
- `usd`, priced at each model’s registered price;
- `usd_estimated`, the share of those dollars spent on requests whose
  token counts were estimated locally.

Pass `correct`, either strings a right answer contains or a function of
each answer, and the summary gains `correct` and `usd_per_correct`, the
cost of a right answer:

``` r

cmp <- gr_compare(gr_example(), "What was revenue?", c("fast", "precise", "thorough"),
                  client = cl, model = "priced-mock", correct = "45.2 million")
cmp$summary[, c("recipe", "reader", "calls", "usd", "usd_estimated",
                "correct", "usd_per_correct")]
#>     recipe     reader calls      usd usd_estimated correct usd_per_correct
#> 1     fast      stuff     1 0.001318             1    TRUE        0.001318
#> 2  precise       skim     3 0.001998             1    TRUE        0.001998
#> 3 thorough map_reduce     1 0.001318             1    TRUE        0.001318
```

`usd_per_correct` is `usd` for a right answer, `Inf` for a wrong one
that cost something, and `NA` when correctness is not known. A recipe
that a limit stopped before it found anything is `NA`, not wrong. Each
recipe is charged for a segmentation it shares with an earlier recipe,
as if it ran alone, so the `usd` column can add up to more than
`hr_trace_cost(cmp$trace)`.

## Saving and sharing runs

A trace file keeps one run. A run store keeps many: a directory of JSON
files that you list as tables, read back, and replay in a later session
or on another machine. Nothing writes to a store until you call
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
and no run function takes a store, so a store cannot change a request.

``` r

store <- hr_store(file.path(tempdir(), "harnessr-runs-store"))
uid <- hr_store_put(store, first$trace, name = "revenue, thorough")
hr_store_runs(store)[, c("run_id", "name", "calls", "cached", "spent_usd")]
#>                          run_id              name calls cached spent_usd
#> 1 run_20261202140718.460_a24b80 revenue, thorough     1      0  0.001318
```

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
returns the run’s uid, the SHA-256 of what it wrote. Put the same trace
again and nothing is written: you get the same uid back. A trace put
again after more requests were recorded on it is a new snapshot, and its
row names the one it continues in `supersedes`.
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
lists the latest snapshot of each run; `all = TRUE` lists every one.
Filter with column values and a start time, for example
`hr_store_runs(store, name = "revenue, thorough", since = "2026-11-30")`.
A `tags` filter matches each tag on its own, so `tags = "nightly"` finds
a run put with `tags = c("nightly", "gpt-4o")`.

### Reading a run back

[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
rebuilds a run as a trace that takes no new requests, as
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads a trace file. It replays with no client and no key:

``` r

back <- hr_store_get(store, uid)
again <- answer_document(gr_example(), "What was revenue?", "thorough",
                         client = hr_replay_client(back), model = "priced-mock")
identical(again$answer, first$answer)
#> [1] TRUE
head(hr_store_steps(store, uid)[, c("step", "label", "cached", "tokens_in")], 3)
#>   step      label cached tokens_in
#> 1    4 map.answer  FALSE       607
```

`spent_usd` and each step’s `budget_usd` are what the run counted when
it ran. The store never prices a run again, so a price you register
later leaves them as they were.
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
on the trace read back prices it at today’s registered prices.

### Benchmarks

A benchmark goes in whole. Each run becomes a row with `parent_uid` set
to the benchmark’s uid, and
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
rebuilds the benchmark for
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md):

``` r

capitals <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva"),
  cluster = c("a", "a", "b", "b"), split = "test")
answers <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
atlas <- hr_mock_client(function(messages, params) {
  answers[[sub("Capital of ", "", messages[[1]]$content)]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
quiz <- hr_benchmark(ask, capitals, runs = 5, client = atlas)

bench_uid <- hr_store_put(store, quiz)
nrow(hr_store_runs(store, parent_uid = bench_uid))
#> [1] 20
rebuilt <- hr_store_bench(store, bench_uid)
identical(rebuilt$correct, quiz$correct)
#> [1] TRUE
hr_report(rebuilt)$accuracy[, c("arm", "estimate")]
#>   arm estimate
#> 1 ask     0.75
```

The benchmark’s own trace is not a row: its counters are its runs’
counters added up, so `sum(hr_store_runs(store)$spent_usd)` counts each
run once.
[`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
lists the score rows of every stored benchmark with the benchmark’s uid
and scorer. It returns rows, never accuracy: accuracy comes from
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
on one benchmark at a time.

### Two sides

A store holds one of two sides, chosen when you create it. The runs side
holds traces, benchmarks, rubrics, contrast registrations, reports and
agreement results. The heldout side holds what a run is scored against:
judge validation records, judge registrations and admissions, human
scores, review samples, references and signal calibrations. Each side
refuses the other’s objects:

``` r

heldout <- hr_store(file.path(tempdir(), "harnessr-heldout-store"), holds = "heldout")
ref_uid <- hr_store_put(heldout, capitals)
hr_store_objects(heldout)[, c("kind", "stored_utc")]
#>        kind          stored_utc
#> 1 reference 2026-12-02 14:07:20
tryCatch(hr_store_put(store, capitals),
         hr_store_wrong_side = function(e) "refused: a reference belongs on the heldout side")
#> [1] "refused: a reference belongs on the heldout side"
```

Keep the two directories apart and give the step that scores the paths
of both. A rubric that carries judge validation records is split: put it
in a runs store and the rubric is written without them, with a warning;
put it in a heldout store and each record is written there, linked to
the rubric by `rubric_sha256`. A validation record, a judge
registration, an admission or a contrast registration read back has
`origin = "file"` and the `record_sha256` it was put with. A judge
registration read back goes to
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
and
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
as `registration`. A validation record read back is checked by
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
by its `record_sha256`, and
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
refuses it unless you pass `trust = TRUE` or run the judge again with
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
as for a record shared as a file.

### Document objects

Objects from the document layer go into a store the same way. A
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
result belongs on the runs side, and the store keeps its summary rows,
one per document. Each row carries the document’s name, the answer text
(and the premise, when the recipe checks premises), the status, counts
and cost, so a store you share holds the model’s answers. The answer
objects with their sources, the traces and the document text stay out,
and the corpus store the run wrote keeps its own files and keys. A label
sheet from
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
or
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
belongs on the heldout side and is kept whole, with its attributes.
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
gives back the summary rows or the sheet:

``` r

sheet <- gr_label_sheet("qa", data.frame(question = "What was revenue?",
                                         answer = "45.2 million dollars",
                                         document = "report.txt"))
sheet_uid <- hr_store_put(heldout, sheet)
identical(hr_store_get(heldout, sheet_uid), sheet)
#> [1] TRUE
```

A package adds its own objects to the store with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md).

### Masking

`hr_store(mask = TRUE)` masks key-shaped strings in every run and
benchmark the store writes, as
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
does under `hr_options(mask_secrets = TRUE)`, and records the count in
`masked`. The default is `hr_options("mask_secrets")`, which is `FALSE`.
Each step keeps the replay key it recorded from the prompt as it was
sent, so a masked run still replays. A step recorded before replay keys
existed is looked up by its prompt; when masking changed such a prompt,
the run is stored with `replayable = FALSE` and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
refuses it. A record such as a validation record is written unchanged,
since masking would change what its hash covers, and a masked store
refuses one that holds a key.

A store with `content = "full"`, the default, keeps every prompt and
reply. A store of runs over personal data is personal data too. To erase
a run, delete `runs/<uid>.json` and `steps/<uid>.json` for every
snapshot and every copy of it. Each snapshot is a full copy, and so is
the same trace put under another `name` or `tags`, which is a run of its
own with no `supersedes`. All of them share the run’s `run_id`, so
`hr_store_runs(store, all = TRUE, run_id = id)` lists them. A benchmark
cannot lose one run:
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
then refuses it as corrupt. Erase the whole benchmark instead, its
`benches/<uid>.json` and every run whose `parent_uid` is its uid.

### Sharing statistics without text

A store created with `content = "none"` keeps the numbers of each run
and drops its text. It writes a field only when the field is on a fixed
list: counts, tokens, times, models, `ok`, `finish_reason`, the request
settings that are numbers or names of a model, an API or an effort
level, and costs. Prompts and replies, error messages, the run’s `meta`,
document paths, actor names, step labels, conversation notes, replay
keys and every hash of content stay out.
[`?hr_store`](https://elkronos.github.io/harnessr/reference/hr_store.md)
lists what it keeps and drops.

``` r

counts_only <- hr_store(file.path(tempdir(), "harnessr-counts-store"), content = "none")
quiz_uid <- hr_store_put(counts_only, quiz)
hr_store_runs(counts_only)[1:3, c("calls", "tokens_in", "spent_usd", "replayable")]
#>   calls tokens_in spent_usd replayable
#> 1     1         8         0      FALSE
#> 2     1         8         0      FALSE
#> 3     1         8         0      FALSE
hr_report(hr_store_bench(counts_only, quiz_uid))$accuracy[, c("arm", "estimate")]
#>   arm estimate
#> 1 ask     0.75
tryCatch(hr_bench_outputs(hr_store_bench(counts_only, quiz_uid)),
         hr_trace_no_content = function(e) "refused: the store keeps no replies")
#> [1] "refused: the store keeps no replies"
```

The readers give the counts, tokens, costs and times a full store gives,
and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
works on a benchmark rebuilt from it. A run from it cannot be replayed:
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
refuses it, and so does
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md).
Item, cluster and arm names, run ids, and the `name` and `tags` you pass
to
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
are written as you give them, so keep personal data out of them. An
arm’s version, the scorer’s name and row names you set are dropped.
Records (rubrics, registrations, reports and every heldout record) are
refused, since each holds text, ids or a hash of its content. The
numbers are kept exactly, so the store is not anonymous: a token count
can still tell someone who knows the prompts which run is which.

### What the writer guard does

[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
refuses to run inside a module’s or step’s function: an arm or a chain
in
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
a reader, segmenter, extractor, cleaner or embedder, or a module
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
runs. It looks for a marker those places leave on the call stack, and
for a registered module’s function there. The guard catches code that
writes to the heldout side from inside a run by accident.

It is not a security boundary. Work sent to a parallel worker and a
callback run after the module returned have no marker above them, and
nothing in R stops a process from opening both directories. To keep the
heldout side from a run, give the two stores to different users with
file permissions, and run the scoring step as a user who can read both.

### The store’s files

`store.json` holds the store’s side, content mode and mask setting in
the envelope “Files harnessr writes” describes, with `format`
`"harnessr-store"`. Each object is one canonical JSON file named by its
uid: `runs/<uid>.json` (a run’s fields, actor, settings, counters and
cost), `steps/<uid>.json` (its steps), `benches/<uid>.json` and
`objects/<kind>/<uid>.json`, each with `format`
`"harnessr-store-object"`. A uid is the SHA-256 of the file without
`uid`, `stored_utc` and `harnessr`. A run header holds `steps_sha256`,
the hash of its steps file, so a run’s uid covers its steps. A steps
file’s hash leaves out that field, and a benchmark’s uid leaves out
`child_uids`, its runs’ uids. Every reader computes it again, so a file
changed after it was written is refused with an error of class
`hr_store_corrupt`. A file from a newer harnessr is refused with
`hr_store_newer`. Every write goes to a temporary file that is then
renamed, so several processes can write to one store at once and a
reader never sees half a file.

### Querying a store with SQL

The directory stays the record. To query it with SQL, copy it into a
database with
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
which takes a DBI connection. The tests use SQLite, and the schema also
runs on PostgreSQL; MySQL, MariaDB and SQL Server refuse its keys on
text columns. The first import creates the tables. Each run, benchmark
or record then goes in its own transaction, so an import that fails
partway keeps the objects before the failure and nothing of the one that
failed. An object the database already holds is skipped: import again
after each
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
and only the new objects go in. harnessr’s tests use SQLite through the
RSQLite package.

``` r

con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
added <- hr_store_import(store, con)
table(added$kind)
#> 
#> bench   run 
#>     1    21
DBI::dbGetQuery(con, "
  SELECT parent_uid IS NULL AS standalone, COUNT(*) AS runs,
         SUM(calls) AS calls, SUM(tokens_in) AS tokens_in
  FROM runs
  WHERE uid NOT IN (SELECT supersedes FROM runs WHERE supersedes IS NOT NULL)
  GROUP BY parent_uid IS NULL")
#>   standalone runs calls tokens_in
#> 1          0   20    20       145
#> 2          1    1     1       607
DBI::dbGetQuery(con, "
  SELECT arm, COUNT(*) AS score_rows, SUM(tokens_out) AS tokens_out
  FROM scores WHERE reportable = 1 GROUP BY arm")
#>   arm score_rows tokens_out
#> 1 ask         20         90
```

`runs`, `steps`, `scores` and `objects` have the columns of the matching
readers. A corpus summary or a label sheet, and any kind a package adds
with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
is an `objects` row whose `json` holds its rows;
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
on the
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
returns it as the directory does. `runs` holds every snapshot, as
`hr_store_runs(all = TRUE)` returns them: a trace you put again after
more calls has a row for each put, and `steps` repeats the earlier steps
under the later uid. A `SUM()` over all of `runs` counts that run once
per put. The query above keeps the latest snapshot of each run, as
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
does, and a month’s spend needs the same filter:

``` sql
SELECT SUM(calls) AS calls, SUM(spent_usd) AS spent_usd
FROM runs
WHERE uid NOT IN (SELECT supersedes FROM runs WHERE supersedes IS NOT NULL)
  AND started_utc >= '2026-11-01' AND started_utc < '2026-12-01'
```

`benches`, `arms` and `signals` hold a benchmark’s attributes, its arms
and the signals of each run. Times are UTC text and flags are 0 or 1. A
heldout store’s human scores fill the view `human_scores`, one row per
item and rater.
[`?hr_store_import`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
lists every table.

[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
hands the database back to the readers. They give the data frames they
give from the directory and check each file’s hash as they do there, so
a row changed in the database is refused as corrupt:

``` r

db <- hr_store_db(con)
identical(hr_store_runs(db), hr_store_runs(store))
#> [1] TRUE
hr_report(hr_store_bench(db, bench_uid))$accuracy[, c("arm", "estimate")]
#>   arm estimate
#> 1 ask     0.75
tryCatch(hr_store_put(db, first$trace),
         hr_store_read_only = function(e) "refused: put into the directory, then import")
#> [1] "refused: put into the directory, then import"
DBI::dbDisconnect(con)
```

A database holds one side, as a directory does: an import into a
database that holds the other side, or another `content` or `mask`
setting, is refused. A database whose schema is newer than your harnessr
is refused with `hr_store_newer`.

On a SQLite connection the import sets `synchronous = NORMAL` and a busy
timeout of 10 seconds, so a second process waits for a lock. Pass
`local = TRUE` when the file is on a local disk to turn on write-ahead
logging, which lets you read while an import writes. Leave it off for a
file on a network drive, where SQLite’s locks are not reliable.

In PostgreSQL, roles can keep the database copy of the heldout side from
a run. They protect only that copy: the import reads the heldout store’s
directory, which stays the record, so it still needs the file
permissions “What the writer guard does” describes. Put each side in its
own schema, let one role import each, and let the scoring step read
both:

``` sql
CREATE SCHEMA runs_side;
CREATE SCHEMA heldout_side;
CREATE ROLE runs_import LOGIN;
CREATE ROLE heldout_import LOGIN;
CREATE ROLE scoring LOGIN;
GRANT USAGE, CREATE ON SCHEMA runs_side TO runs_import;
GRANT USAGE, CREATE ON SCHEMA heldout_side TO heldout_import;
GRANT USAGE ON SCHEMA runs_side, heldout_side TO scoring;
ALTER DEFAULT PRIVILEGES FOR ROLE runs_import IN SCHEMA runs_side
  GRANT SELECT ON TABLES TO scoring;
ALTER DEFAULT PRIVILEGES FOR ROLE heldout_import IN SCHEMA heldout_side
  GRANT SELECT ON TABLES TO scoring;
```

Run each import as its role, with the schema first on the search path.
The runs import can run where the benchmarks run. Run the heldout import
as `heldout_import` on the machine that holds the heldout directory, and
the scoring step as `scoring`, with one connection per side:

``` r

# Where the benchmarks run:
runs_con <- DBI::dbConnect(RPostgres::Postgres(), dbname = "evals", user = "runs_import")
DBI::dbExecute(runs_con, "SET search_path TO runs_side")
hr_store_import("runs-store", runs_con)

# On the machine that holds the heldout directory:
held_import_con <- DBI::dbConnect(RPostgres::Postgres(), dbname = "evals",
                                  user = "heldout_import")
DBI::dbExecute(held_import_con, "SET search_path TO heldout_side")
hr_store_import("heldout-store", held_import_con)

# The scoring step:
score_con <- DBI::dbConnect(RPostgres::Postgres(), dbname = "evals", user = "scoring")
DBI::dbExecute(score_con, "SET search_path TO heldout_side")
heldout_db <- hr_store_db(score_con)
```

Machines that run benchmarks get the `runs_import` login only, so
nothing they run can read `heldout_side` in the database. Keep the
heldout directory off those machines, or behind file permissions their
user lacks. harnessr does not install RPostgres; its PostgreSQL test
runs only when the environment variable `HARNESSR_TEST_POSTGRES` names a
test database.

## Files harnessr writes

A trace saved with
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
and a cache entry keep the formats this guide has shown so far. File
formats added after 0.7.0 share two things instead: one way of writing
JSON, and one envelope around the content. This section gives the rules
and a set of test vectors, so a program in another language can write
the same bytes and check a file’s SHA-256. The rubric file
(`"harnessr-rubric"`) is the first of these formats.
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
describes it under “Rubrics”, with a test vector of its own. The
benchmark file (`"harnessr-bench"`), the judge validation file
(`"harnessr-judge-validation"`) and the judge registration file
(`"harnessr-judge-registration"`) are described below.

### Canonical JSON

Every portable hash is the SHA-256 of a value written as canonical JSON:

- Object keys are sorted by their UTF-8 bytes, the C locale order, at
  every level: `"B"` before `"Z"` before `"a"` before `"a b"` before
  `"é"`.
- A field that a format declares as an array stays an array at every
  length, `["only"]` for one element and `[]` for none. Any other single
  value is a scalar.
- No whitespace outside strings.
- A number is written by its value, whatever type your language gives
  it: as C’s `printf("%.15g")` writes it, or with `%.16g` or `%.17g`
  when 15 significant digits do not read back as the same double, as
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes numbers. So `3`, `0.1`, `0.3333333333333333`, `1e+15` and
  `1e-07`. A whole number below 1e15 in size comes out in full, with no
  decimal point. From 1e15 up it can take an exponent: Python’s integer
  `10**15` is written `1e+15`, and `10**15 + 1` is written
  `1000000000000001`. Minus zero is `0`. `NaN` and infinite numbers have
  no canonical form.
- Strings are UTF-8, with each CRLF changed to LF. `"` is written `\"`,
  `\` is `\\`, backspace, form feed, line feed, carriage return and tab
  are `\b`, `\f`, `\n`, `\r` and `\t`, and the other control characters
  below U+0020 are `\u00XX` with lowercase hex. Every other character,
  `/` and non-ASCII text included, is written as its UTF-8 bytes,
  unescaped.
- `true`, `false` and `null`. A missing value is `null`, unless a format
  says a missing string is written as `""`.

A format that trims text, such as the outer whitespace of a rubric’s
descriptions, trims it before the value is written.

A `*_sha256` field holds that SHA-256 as 64 lowercase hex digits with no
prefix, over canonical JSON or over a file’s bytes. A `*_hash` field,
such as a trace’s `config_hash`, holds harnessr’s own hash of an R
value: it is the same in every R session, but another language cannot
rebuild it.

### The envelope

Each file of a new format is one JSON object, written as canonical JSON
with a final newline. Beside the format’s own fields it carries:

- `format`, the format’s name, such as `"harnessr-rubric"`;
- `hr_schema_version`, a whole number from 1 to 2147483647 that rises
  when the format changes;
- `harnessr`, the version of the package that wrote the file.

Fields of your own go under a top-level `"extra"` object, which harnessr
keeps and does not read. A stored SHA-256 leaves out the `harnessr`
field, so a file written by another version of the package keeps its
hash.

harnessr reads these files as plain JSON data and nothing else. It
refuses, each with an error class you can catch:

- a file over the format’s size limit (5 MB unless the format says
  otherwise), with `hr_file_too_large`;
- an R serialisation, such as an `.rds` or `.RData` file, with
  `hr_file_rds`;
- a URL, with `hr_file_url`, since it reads only local files and fetches
  nothing;
- text that is not UTF-8 JSON, or holds a NUL byte, with
  `hr_file_unreadable`;
- a value that is not plain data, such as a function, with
  `hr_file_not_plain`;
- a file that is not one JSON object, an object that holds one key
  twice, an `hr_schema_version` that is not a whole number from 1 to
  2147483647, a `harnessr` field that is not one string, an `"extra"`
  that is not an object, a stored SHA-256 that is missing or not 64
  lowercase hex digits, or a value under that SHA-256 with no canonical
  form, such as `1e400` or an empty key, with `hr_file_invalid`;
- another format’s file, with `hr_file_wrong_format`;
- an `hr_schema_version` newer than the installed harnessr knows, with
  `hr_file_newer`: update harnessr to read it;
- a field the format does not define outside `"extra"`, with
  `hr_file_unknown_field`;
- a stored SHA-256 that no longer matches the content, with
  `hr_file_corrupt`.

Each of these classes also has the class `hr_file_error`. harnessr never
runs code from a file and never follows a path written inside one.

### The benchmark file

[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
writes a benchmark in the envelope with `format` `"harnessr-bench"` and
`hr_schema_version` 1, and
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
reads it back. Its size limit is 256 MB, since the file holds every
run’s trace. The fields beside the envelope’s:

- `class`: the benchmark’s class, `["hr_bench","data.frame"]`.
- `attribute_order`: the names of its attributes in their order.
- `rows`: `n`, `row_names` (`null` for 1 to `n`) and `columns`, one
  entry per column in order. Each entry has `name`, `type` and `values`;
  `type` is `"logical"`, `"integer"`, `"double"`, `"character"` or
  `"factor"`, and a factor adds its `levels`. `NA` is `null`, and a
  double that is not finite is the string `"NaN"`, `"Inf"` or `"-Inf"`.
- `attributes`: each other attribute as `name` and `value`, the value
  typed as a column is, or as `"list"`, `"data.frame"` or `"null"`.
- `trace`: the benchmark’s trace, and `traces`: the run ids in `names`
  and each run’s trace in `values`. Each trace is one string holding the
  JSON text
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes, so a reader in another language parses it as a second
  document.

A file for one run of one arm on one item, with three of its columns and
the trace text cut short:

``` json
{"attribute_order":["names","row.names","class","arms","reference_hash","runs","split","seed","scorer","trace","traces"],
 "attributes":[{"name":"runs","value":{"type":"integer","values":[1]}},
               {"name":"seed","value":{"type":"double","values":[1]}}],
 "class":["hr_bench","data.frame"],"format":"harnessr-bench","harnessr":"0.7.0.9000",
 "hr_schema_version":1,
 "rows":{"columns":[{"name":"run","type":"integer","values":[1]},
                    {"name":"failure_kind","type":"character","values":[null]},
                    {"name":"usd","type":"double","values":[0]}],
         "n":1,"row_names":null},
 "trace":"{\"run_id\":\"run_20261130...\",...}",
 "traces":{"names":["run_20261130...:1"],"values":["{\"run_id\":...}"]}}
```

The file itself is written as canonical JSON on one line; the line
breaks here are for reading, and the other attributes (`arms`,
`reference_hash`, `split`, `scorer`) are left out.

### The judge validation file

[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
writes a judge validation record in the envelope with `format`
`"harnessr-judge-validation"` and `hr_schema_version` 1, and
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
reads it back as a record with `origin = "file"`. Its size limit is 5
MB. The fields beside the envelope’s:

- `config_hash` and `hash`: harnessr’s hashes of the configuration and
  of the record, as strings. The reader does not compute them again.
- `config`: the configuration’s keyed parts (`model`, `mode`, `rubric`,
  `prompt`, `schema`, `orders`, `aggregation`, `positive` and, with a
  rubric object, `rubric_sha256` and the `pass_levels` array).
- `n`, `n_pos`, `n_neg`, `n_unresolved` and `n_dropped`: counts.
- `kappa` (`estimate`, `lower`, `upper`), `sensitivity` and
  `specificity` (those and `n`), `swap_inconsistency` (`x`, `n`,
  `estimate`, `lower`, `upper`) and `sens_halfwidth`.
- `agreement`: `kappa`, `lower`, `upper`, `n` and `paradox_flag`, in
  place of the whole agreement object.
- `conf`, `validated_at`, `B`, `seed`, `n_pos_min` and `n_neg_min`.
- `positive`: an array of the values counted as positive.
- `labels_sha256`: the SHA-256 of the label table, below.
- `task`: the task the labels came from, when given.
- `sensitivity_weighted` and `specificity_weighted` (`estimate`,
  `lower`, `upper`, `n`): only when the validation had varying inclusion
  probabilities.
- `ceiling_design` (`"fixed pair"` or `"rotating"`), `n_ceiling`,
  `ceiling_raters` (an array) and `human_kappa` or `human_alpha`
  (`estimate`, `lower`, `upper`): only when the validation had a human
  ceiling.
- `registration_sha256`: only when the validation named a registration.
- `labels_imported_utc`: only when the validation named a registration
  and the labels came from imported scores.
- `record_sha256`: the SHA-256 of the whole object without
  `record_sha256` and `harnessr`.

A missing value is `null`. A field marked “only when” is left out
otherwise, so a record made with the default settings has the file it
had before those fields existed. A rubric file’s `validations` array
holds records in the same form, each with its own envelope fields and
`record_sha256`.

The label table is an object with one array per column the validation
read, from `judge`, `human`, `consistent`, `outcome` and `config_hash`,
each holding the column’s values in row order. Other columns are left
out, and a factor is written as its text. This table, as
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
gets it,

``` r

data.frame(judge = c(TRUE, NA, FALSE, TRUE), human = c(TRUE, FALSE, FALSE, FALSE),
           outcome = c("answered", "unresolved", "answered", "answered"),
           note = "left out")
```

is written

``` json
{"human":[true,false,false,false],"judge":[true,null,false,true],"outcome":["answered","unresolved","answered","answered"]}
```

and its `labels_sha256` is
`fe8b3b7640b16bbdda6961daabb16844f1f9eb290a7d818c68334e7b07cf7fff`. The
hash was computed apart from harnessr, with `sha256sum` on the text and
with Python’s `json.dumps(table, sort_keys=True, separators=(",", ":"))`
and `hashlib.sha256`, and the package’s tests check the same vector.

### The judge registration file

[`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
writes a judge registration in the envelope with `format`
`"harnessr-judge-registration"` and `hr_schema_version` 1, and
[`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
reads it back with `origin = "file"`. Its size limit is 1 MB. The fields
beside the envelope’s:

- `sens_min`, `spec_min`, `swap_max` and `kappa_margin`: numbers from 0
  to 1.
- `claim`: `"scoring"` or `"replacement"`.
- `route`: `"ceiling"` or `"alt_test"`, for a replacement claim only.
- `task`: when given.
- `created_utc`: when the registration was made, UTC.
- `record_sha256`: the SHA-256 of the whole object without
  `record_sha256` and `harnessr`. A validation made under the
  registration stores this value as `registration_sha256`.

### Test vectors

Each vector gives an R value, its canonical JSON and the SHA-256 of that
text. The hashes were computed apart from harnessr, with `sha256sum` on
the text, and the package’s tests check the same vectors.

Nested objects:

``` r

list(b = list(z = TRUE, y = list(1L, "two")), a = "x")
```

``` json
{"a":"x","b":{"y":[1,"two"],"z":true}}
```

SHA-256:
`2f9f93ece8a24b44224a0c7a4bc55a52b17c6f9469d44051fc2e4b7c5bf0f364`

One-element arrays, marked with
[`I()`](https://rdrr.io/r/base/AsIs.html) in R:

``` r

list(tags = I("only"), ids = I(7L), none = character(0), scalar = "only")
```

``` json
{"ids":[7],"none":[],"scalar":"only","tags":["only"]}
```

SHA-256:
`e41a830c6f955e535d8021d30aa533013aef0ba5a847325271489efe258502e4`

Integers, whole doubles and minus zero:

``` r

list(count = 42L, neg = -7L, whole = 3, zero = -0, big = 2^53)
```

``` json
{"big":9007199254740992,"count":42,"neg":-7,"whole":3,"zero":0}
```

SHA-256:
`4722b928eb89c377055a75d02d098584a2ffa5b735bebd3ec52eb94515d4e3f9`

Numbers that are not whole, and an exponent:

``` r

list(p = 0.1, third = 1/3, small = 1e-7, mean = 2.5, large = 1e15)
```

``` json
{"large":1e+15,"mean":2.5,"p":0.1,"small":1e-07,"third":0.3333333333333333}
```

SHA-256:
`c7e572cd9cb67b1e812a32f6d0ca1135b031e9b477aa85f2828380e47001d931`

Non-ASCII text, escaped characters and a CRLF:

``` r

list(text = "café 日本", quote = "say \"hi\" \\ /", ctl = "tab\there\r\nline\u0001")
```

``` json
{"ctl":"tab\there\nline\u0001","quote":"say \"hi\" \\ /","text":"café 日本"}
```

SHA-256:
`ed70aa8f526b44eb9c6a5777bff14b157341b21c74d42d7e68f58da0a8b85116`

Key order by bytes:

``` r

list(b = 1L, a = 2L, B = 3L, "é" = 4L, Z = 5L, "a b" = 6L)
```

``` json
{"B":3,"Z":5,"a":2,"a b":6,"b":1,"é":4}
```

SHA-256:
`c3ea39e19a92cc01c94c5ed1bf004ee41c38cb4878225082d5c87988364e19e7`

Missing values and empty containers:

``` r

list(missing = NA, none = NULL, empty = list(), obj = setNames(list(), character(0)))
```

``` json
{"empty":[],"missing":null,"none":null,"obj":{}}
```

SHA-256:
`c1aacb504100f4547f348a663b1908dd8736f1464c4c4e2a9da52d8e220d6682`

Whole numbers by value. An integer and a double of the same value are
written alike, and a JSON integer such as `1000000000000000` from
another writer is written `1e+15`:

``` r

list(int = 7L, dbl = 7, max_int = 2147483647L, e15 = 1000000000000000, e15_plus_1 = 1000000000000001)
```

``` json
{"dbl":7,"e15":1e+15,"e15_plus_1":1000000000000001,"int":7,"max_int":2147483647}
```

SHA-256:
`9878408c5aa86562a27ec9c63c5e0fac2172466e9ccb731478e2e24c685763a9`

## Choosing the settings

Two walkthroughs cover the settings that hold a run in: the limits every
run has, and the governor a benchmark or a batch shares. Each gives what
the setting controls and what it trades off, the signs in your results
that point to changing it, where its default came from, and how to test
a change. `effort_mode`, effort that rises only when a stage needs it,
has its walkthrough in
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md).
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
lists every option with its default.

### The global limits

**What they control.** `max_cost_usd` and `max_calls` hold every run,
and `max_tokens_total`, `max_output_tokens`, `allowed_models` and
`allow_unpriced` hold it further when set (see “Limits” above).
`reserve_calls` and `reserve_usd` keep part of the first two for a run’s
closing request (see “A reserve for the closing request”). A limit set
too low ends runs early, with partial answers. One set too high lets a
mistake run up its full cost, such as a reader that sends every chunk of
a long document at a small chunk size.

**Signs they need changing.** Any of these means a limit stopped the
run:

- an answer with `partial = TRUE` and `cost_cap_reached` or
  `call_cap_reached` in its notes;
- a trace whose `stop_reason` is set;
- an error of class `gr_call_cap` or `gr_cost_cap` before the first
  request.

Raise the limit only after checking that the run should cost that much.
[`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
and
[`gr_chunk_stats()`](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md)
tell you before anything is sent. If a run spends far less than its
limit every time, you can lower the limit to catch the run that does
not. A refusal with `stop_reason = "output"` means a request’s output
cap was larger than `max_output_tokens` allows. Lower the reader’s caps
(`max_answer_tokens`, `max_chunk_tokens`) to fit it.

**Where the defaults came from.** \$5 and 400 calls are limits for one
read, chosen so a mistake costs little. No measurement backs them, and
`gr_settings_table("options")` declares no evidence for them. The other
limits are off by default. `allow_unpriced` is `TRUE` because harnessr
ships no prices: `FALSE` would refuse every request to a built-in model
until you set its prices. Set it to `FALSE` when every request must
count against the spending limit. The reserves are 0, so nothing is held
back unless you ask; untested, a choice rather than a tuned value. Set
`reserve_calls = 1` when a run that works in rounds ends with no answer
and `stop_reason` set.

**How to test them.** A limit belongs to the run, not to an arm, so a
sweep can only test which settings fit under it. A reader’s output caps
decide how much of the limit each request reserves, so sweep the merge’s
cap and hold each arm’s five runs to the same \$0.02:

``` r

qa <- gr_qa_reference(questions = c(revenue = "What was revenue in 2024?"),
                      documents = gr_example(), answers = list("45.2 million"),
                      split = "dev")
arms <- hr_sweep(gr_arm("thorough", list(method = "sentence", max_tokens = 150,
                                         overlap_tokens = 0, model = "priced-mock")),
                 list(max_answer_tokens = c(1500, 500)))
vapply(arms, function(arm) {
  b <- suppressWarnings(hr_benchmark(arm, qa, runs = 5, client = cl, split = "dev",
                                     scorer = gr_scorer_answer(),
                                     governor = hr_governor(max_cost_usd = 0.02)))
  c(stopped = sum(b$failure_kind %in% "budget_stop"), usd = sum(b$usd))
}, numeric(2))
#>         thorough:max_answer_tokens=1500 thorough:max_answer_tokens=500
#> stopped                        3.000000                        0.00000
#> usd                            0.013344                        0.01485
```

With the merge’s reply capped at 1500 tokens, each merge reserves
\$0.012 of output, so 3 of the 5 runs were stopped before their merge.
Capped at 500, all five finished within the same limit.
[`suppressWarnings()`](https://rdrr.io/r/base/warning.html) hides the
`hr_budget_stopped` warning each benchmark gives; read it in your own
runs.

### The governor of a benchmark or a batch

**What it controls.**
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
holds limits for more than one run. `hr_benchmark(governor = )` holds
the whole benchmark to it, and each run to what the runs before it left.
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
and the review stages hold their documents to the governor of the trace
you pass them. A governor sized too small refuses the last arms or
documents. One sized too large lets a mistake in one arm spend the
budget meant for all of them.

**Signs it needs changing.**
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
warns with class `hr_budget_stopped`, naming how many runs were stopped
and by which limit, and the stopped runs have
`failure_kind = "budget_stop"`. If arms late in the list stopped more
than early ones, suspect a governor too small for the whole benchmark
rather than an arm that costs too much.

**Where the default came from.** `governor = NULL` takes the limits from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
when the benchmark starts. Those are set for one read (400 calls), and a
benchmark of two arms on 300 items for 5 runs needs several thousand.
Size the governor for the benchmark: arms x items x runs x requests per
run.

**How to test it.** Count the requests one run makes, multiply, and
check how much of the governor was used:

``` r

per_run <- 6  # map_reduce over five chunks: five chunk requests and a merge
needed <- length(arms) * 1 * 5 * per_run
bench <- hr_benchmark(arms, qa, runs = 5, client = cl, split = "dev",
                      scorer = gr_scorer_answer(),
                      governor = hr_governor(max_calls = needed, max_cost_usd = 1))
c(allowed = needed, used = attr(bench, "trace")$calls,
  stopped = sum(bench$failure_kind %in% "budget_stop"))
#> allowed    used stopped 
#>      60      60       0
```

[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
sizes a governor this way for every benchmark it runs.

## Next

- [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md):
  the model registry, setting the prices the limits count, and token
  counts.
- [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md):
  how much a reasoning model reasons, and effort that rises only when a
  stage needs it.
- [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md):
  how each reader spends its calls, and choosing one.
- [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md):
  limits and caching across many documents and a literature review.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md):
  declaring a reader’s calls and its `cost` function, so the check
  before the first request counts it correctly.
- [`?hr_governor`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
  [`?hr_cache`](https://elkronos.github.io/harnessr/reference/hr_cache.md),
  [`?hr_replay_client`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  and
  [`?hr_store_put`](https://elkronos.github.io/harnessr/reference/hr_store_put.md):
  the full rules.
