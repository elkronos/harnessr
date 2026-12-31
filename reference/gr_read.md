# Read chunks and answer a question

Reading is the third axis, kept apart from segmentation because the call
pattern (which chunks reach the model, in how many requests, and whether
anything flows between them) sets both the cost and the quality of the
answer. You can read one chunk set many ways;
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
lists the readers and what each costs.

## Usage

``` r
gr_read(chunks, question, client, spec = NULL, trace = NULL)
```

## Arguments

- chunks:

  A `gr_chunks` object from
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md).

- question:

  The question.

- client:

  A `gr_client`.

- spec:

  A `gr_read_spec`, a reader name, or a named list.

- trace:

  Optional `gr_trace`; one is created when omitted.

## Value

A
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md).
Check `$partial` before trusting `$answer`.

## Limits and errors

A paid API bills each request, so harnessr holds a read to a limit on
calls and a limit on spending. They come from the governor of `trace`
(see
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md))
or, when it has none, from `hr_options(max_calls = )` (400 by default)
and `hr_options(max_cost_usd = )` (5 US dollars by default). Everything
already on `trace` counts towards them. The spending limit covers only
models with a registered price (see
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)).

`gr_read()` stops with an error before its first request in these cases:

- `gr_call_cap`: the reader is expected to need more calls than are
  left.

- `gr_cost_cap`: the spending limit is already used up, or the reader
  sends every chunk and that alone costs more than is left.

- `gr_auth_error`: the client has no API key.

- `gr_unknown_method`: no reader has that name.

With `parallel = TRUE`, the most the read could need must fit both
limits, or it stops with `gr_call_cap` or `gr_cost_cap`.

Otherwise harnessr checks each request before it sends it. When a limit
refuses one, you still get an answer, with `$partial` `TRUE` and the
limit in `$notes` (`call_cap_reached` or `cost_cap_reached`). A reader
that picks its chunks, such as `"retrieve"`, can end this way without
having sent anything. A failed request also makes the answer partial.

## See also

[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "The readers"

Other reading functions:
[`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 120))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'sentence' (cap 120 tokens, overlap 0).

# The same chunks read two ways, with different call patterns. Each gets
# its own client and trace, so the call counts are comparable.
run <- function(reader, ...) {
  cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
  tr <- hr_trace()
  a <- gr_read(ch, "What was revenue?", cl, c(list(reader = reader), list(...)), trace = tr)
  data.frame(reader = a$reader, signature = a$signature,
             calls = length(cl$calls()), chunks_used = length(a$chunks_used))
}
rbind(run("retrieve", top_k = 2), run("map_reduce"))
#> Reading with 'retrieve' (topk|1|none) over 6 chunk(s).
#> Reading with 'map_reduce' (all|N+logN|tree) over 6 chunk(s).
#>       reader       signature calls chunks_used
#> 1   retrieve     topk|1|none     1           2
#> 2 map_reduce all|N+logN|tree     7           6
```
