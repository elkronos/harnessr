# harnessr: compose, budget, cache, record and check model calls

harnessr has a core and two layers on it.

## Details

The general core sends model calls and limits what they spend: clients
for an API, a local backend or [ellmer](https://ellmer.tidyverse.org)
(see
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md),
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md),
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md),
and
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
for offline work), spending and call limits checked before each request
([`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)),
a response cache
([`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)),
recordings that replay offline
([`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)),
a trace of every call
([`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)),
one validated configuration for a run
([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md))
and a registry of modules, some with a card that says when they act and
what they record
([`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)).
See
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md).

The coding-agent layer, built on that core, runs a model on a task in a
copy of a repository, with tools, a policy, a sandbox and hard limits,
and checks the change with the repository's tests: see
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
and
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
The core never calls either layer, and the two meet only through the
core's registry, where tools pass between them.

The document layer, also built on the core, controls how a model reads a
document. It splits the three decisions that most affect answer quality
into separate axes you can swap:

- **ingest**:

  bytes to clean text: which extractor, which cleaning steps. See
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
  [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md);
  it returns a
  [gr_document](https://elkronos.github.io/harnessr/reference/gr_document.md).

- **segment**:

  text to chunks: where the boundaries fall, how big, how much overlap.
  See
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md),
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md),
  [`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md);
  it returns
  [gr_chunks](https://elkronos.github.io/harnessr/reference/gr_chunks.md).

- **read**:

  chunks to an answer: which chunks reach the model, in what call
  pattern. See
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
  [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md);
  it returns a
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md).

Over a set of documents it also screens
([`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)),
extracts fields
([`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md))
and synthesises what was found
([`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)).

harnessr was called readgpt up to version 0.6.0. The rename changed no
request, cache key or recording.

Any ingest x any segmenter x any reader composes.
[`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
binds one of each into a named pipeline;
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
runs one;
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
runs several over one document and reports how they differ.

## Getting started

One call, with a record of it. A mock client answers offline; swap in
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
and a key for a real model.

    client <- hr_mock_client(function(model, prompt) "Paris.")
    tr <- hr_trace()
    hr_call(client, "What is the capital of France?", trace = tr)$text
    hr_trace_summary(tr)   # calls, tokens, errors and time, in one row

A coding task in a repository, checked with its tests. This one asks a
real model, so it needs a key, the container sandbox and the model's
prices. harnessr ships no prices, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses a real model without them, because its dollar cap could not act.
The examples of
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
run one offline with a scripted client.

    # Illustrative prices per 1M tokens: use your provider's current ones.
    hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
    task <- ag_task(".", "Fix the failing test.", test = "testthat")
    model <- hr_client(model = "claude-sonnet-5-5", api = "messages")
    res <- ag_run(task, model, hr_config("automated"),
                  model = "claude-sonnet-5-5", sandbox = "container",
                  run_dir = "runs/fix-test")
    res                    # the terminal state, why it stopped, the patch

A question of one document.

    Sys.setenv(OPENAI_API_KEY = "sk-...")

    # Without a key, everything below works offline against hr_mock_client() and the
    # bundled document at gr_example().

    # One question, one pipeline.
    ans <- answer_document("report.pdf", "What was Q3 revenue?", recipe = "needle")
    ans$answer
    ans$partial          # TRUE means something degraded; check this first

    # Compare pipelines on this document before you choose one.
    cmp <- gr_compare("report.pdf", "What was Q3 revenue?",
                      c("fast", "needle", "thorough"))
    cmp$summary

## Choosing a reading strategy

|                                            |                |
|--------------------------------------------|----------------|
| **your document**                          | **start with** |
| fits in one context window                 | `"fast"`       |
| one fact buried in a long report           | `"needle"`     |
| needs every mention found                  | `"thorough"`   |
| long, with headings, needs a synthesis     | `"survey"`     |
| scanned PDF, forms, invoices               | `"scanned"`    |
| an argument that develops across the text  | `"narrative"`  |
| multi-hop question over a paper            | `"research"`   |
| high stakes, want cross-checking           | `"consensus"`  |
| short, and you want every sentence weighed | `"precise"`    |

`"legacy"` is the tenth: it reproduces the previous release's ingestion
and chunking, so you can measure a change in behaviour against old
results.

See
[`gr_recipes()`](https://elkronos.github.io/harnessr/reference/gr_recipes.md)
for what each one configures. If you are unsure,
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
two or three on your own document and read `cmp$summary`.

## Cost control

Two limits are on by default, both
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md):
`max_cost_usd` (5) and `max_calls` (400). Before the first request, a
run is refused with a classed error naming the option to change when it
would need more calls than `max_calls`, or when its reader sends every
chunk and sending them would cost more than `max_cost_usd`. Both are
checked again before every request, so a run that reaches either one
stops and returns a `partial` answer rather than continuing to spend. A
batch cannot stop part way, so harnessr holds a parallel read that sends
batches to its worst case instead; see
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).

The dollar limit needs prices, and harnessr ships none. Until you set a
model's prices with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
or
[`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
harnessr sends its requests with a warning and records their cost as
`NA`. Then `max_calls` limits the run, and `max_tokens_total` when you
set it. `hr_options(allow_unpriced = FALSE)` refuses such requests.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses a real model without prices unless you pass
`allow_uncapped = TRUE`. Prices last for the R session, so set them in
each one.

A coding-agent run takes its caps from its run configuration instead
([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)):
100 steps, 120 calls, 3 US dollars, 1800 seconds and 2 million tokens by
default. The run stops at the first one reached and ends `"budget"`. A
cap switched off is listed in the configuration's `$caps_off`, in
run.json and in the run's report.

Preview segmentation for free before committing to a reader:

    doc <- gr_ingest("report.pdf")
    gr_chunk_stats(gr_segment(doc, list(method = "sentence", max_tokens = 400)))

## Diagnosing an answer

harnessr records every degradation in the answer. See
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)
for the full object:

    ans$partial     # whether anything degraded
    ans$notes       # the reasons: dropped_chunks, failed_calls, error, degraded_to_bm25
    print(ans$trace)          # calls, tokens, first error
    as_json(ans)              # every prompt and response from this one run

An answer taken from a
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
carries its own recipe's segmentation and read only; the comparison's
`cmp$trace` has the ingestion and every recipe.

## Seeing what a run did

Every run records into a trace.
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
and
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
give its numbers,
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
its events in order, and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
one HTML page, with a timeline under `timeline = TRUE`. A harness
records typed events with
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md):
tool calls, policy decisions, compactions, caps, guards, run setup and
repair rounds.
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
counts them by module card, and printing an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
lists the modules it switches on in its "Modules on:" line. For
coding-agent runs,
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
writes the page of one run,
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
reads a folder of runs for what went wrong, and
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
and
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
replay a recorded run offline. See
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).

## Extending it

Each axis is a registry, so additions behave exactly like built-ins:
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
registers a module of any kind, and
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
offers an R function of your own to the coding agent as a read-only
tool. See
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md).

## See also

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)

## Author

**Maintainer**: Justin Chase <jchase.msu@gmail.com> \[copyright holder\]
