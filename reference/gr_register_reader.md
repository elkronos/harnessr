# Register a reading strategy

Axis 3 is a registry: you define how the model *reads* a chunk set. A
registered reader appears in
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
can be named in a
[`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
or an `ensemble`, and runs under the same call and spending limits as
the built-ins.

## Usage

``` r
gr_register_reader(
  name,
  fn,
  signature,
  description = "",
  cost_calls = "",
  calls = NULL,
  cost = NULL
)
```

## Arguments

- name:

  Reader name. Re-registering an existing name replaces it. `"auto"` is
  reserved for
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md).

- fn:

  Function of `(chunks, question, client, spec, trace)` returning a
  `gr_answer`. See the section below.

- signature:

  Traversal signature, `"select|calls|state"`. Two readers with the same
  signature are the same methodology under two names, and `ensemble`
  refuses members that share one.
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  still runs both: it drops a recipe only when its ingest, segment and
  read settings all match another's. A `select` of `"all"` says the
  reader sends every chunk, so a run whose chunks alone would cost more
  than `max_cost_usd` is refused before its first request.

- description:

  One-line description, shown by
  [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md).

- cost_calls:

  Human-readable call count in terms of N chunks (`"N + 1"`,
  `"1 + embeddings"`), shown by
  [`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md).
  For people only: the pre-flight check counts with `cost`.

- calls:

  The stems of the trace labels your reader's calls carry, such as
  `c("longest.answer")`. A label is covered by a stem it equals or
  starts with followed by a dot. An `effort` map in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  may only name declared stems, or parts of them up to a dot, so declare
  every label your reader sends. `NULL` (the default) declares the
  reader's name, which covers labels such as `"longest.answer"` for a
  reader called `"longest"`.

- cost:

  `NULL`, or a function of `(input_stats, params)` returning
  [`hr_cost()`](https://elkronos.github.io/harnessr/reference/hr_cost.md):
  how many requests one run of your reader makes, expected and at worst.
  `params` is the
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md);
  `input_stats` has `n_chunks`, `tokens` (of all chunks), `texts`,
  `question`, `out_cap` (the largest reply cap a request to
  `params$model` is sent), `embed_api` (whether embeddings go to the
  endpoint, or to the client's own embed function, at all), and the
  helpers `reply_cap(model, cap)`, `room(system, restate)` and
  `embed_requests(texts)`. The pre-flight check sums these to refuse a
  run that cannot fit the call cap or spending limit before it starts.
  `NULL` counts one request per chunk and, for a signature whose
  `select` is `"all"`, every chunk sent once.

## Value

Invisibly, `name`.

## Writing a reader

Your function receives:

- `chunks`:

  A
  [gr_chunks](https://elkronos.github.io/harnessr/reference/gr_chunks.md).
  `chunks$chunks` is the data frame: `chunk_id`, `text`, `tokens`,
  `chars`, `page`, `section`, `block_id`.

- `question`:

  The question, already validated as non-blank.

- `client`:

  Pass it to
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md);
  never construct your own.

- `spec`:

  A
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md).
  Honour at least `model`, `max_answer_tokens`, `temperature` and
  `effort`.
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  has already filled `model` from the client when the spec named none.
  Pass `effort = spec$effort` to every
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  which resolves a setting by stage against the call's `label`, so give
  each call a label of its own and declare its stem in `calls`; a call
  without a label is sent no effort.

- `trace`:

  Pass it to every
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  so your calls are counted, priced and held to the run's limits: a
  request that would pass `max_calls` or `max_cost_usd` is not sent, and
  comes back with `refused = TRUE` (see
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)).
  Stop or degrade when one does. A reader that still checks
  `harnessr:::trace_can_call(trace)` first, as earlier versions advised,
  keeps working.

Return
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md).
Budget your prompt with
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
rather than assuming the document fits.

## See also

[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
to build the return value,
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Write your own reader"

Other reading functions:
[`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
# A reader that answers from the single longest chunk.
gr_register_reader("longest", signature = "one|1|none", cost_calls = "1",
  description = "answer from the longest chunk only",
  calls = "longest.answer", cost = function(input_stats, params) hr_cost(calls = 1),
  fn = function(chunks, question, client, spec, trace) {
    d <- chunks$chunks
    i <- which.max(d$tokens)
    res <- hr_call(client, list(
      list(role = "user", content = paste0(d$text[i], "\n\nQuestion: ", question))),
      model = spec$model, max_output = spec$max_answer_tokens,
      temperature = spec$temperature, effort = spec$effort, trace = trace,
      label = "longest.answer")
    new_answer(res$text, "longest", question, d$chunk_id[i], trace)
  })

ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'sentence' (cap 120 tokens, overlap 0).
gr_read(ch, "What was revenue?", hr_mock_client(function(m, p) "45.2 million"),
        "longest")$answer
#> Reading with 'longest' (one|1|none) over 6 chunk(s).
#> [1] "45.2 million"
```
