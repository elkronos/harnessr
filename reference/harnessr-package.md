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
and a trace of every call
([`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)).

The document layer, built on that core, controls how a model reads a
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

The coding-agent layer, also built on the core, runs a model on a task
in a copy of a repository, with tools, a policy, a sandbox and hard
limits, and checks the change with the repository's tests: see
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
and
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
The core never calls either layer, and the two meet only through the
core's registry, where tools pass between them.

## Getting started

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

## Choosing a strategy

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

## Extending it

Each axis is a registry, so additions behave exactly like built-ins:
[`gr_register_extractor()`](https://elkronos.github.io/harnessr/reference/gr_register_extractor.md),
[`gr_register_cleaner()`](https://elkronos.github.io/harnessr/reference/gr_register_cleaner.md),
[`gr_register_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_register_segmenter.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).

## See also

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
[`gr_recipes()`](https://elkronos.github.io/harnessr/reference/gr_recipes.md),
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)

## Author

**Maintainer**: Justin Chase <jchase.msu@gmail.com> \[copyright holder\]
