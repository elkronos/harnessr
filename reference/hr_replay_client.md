# A client that answers from a recorded run

Replays the responses in a trace instead of calling a model. Give it the
trace from a run and the same document and question, and you get that
run back (same answers, same evidence, same merge decisions) with no API
key, no network and no spend.

## Usage

``` r
hr_replay_client(source, strict = TRUE, on_exhausted = c("error", "flag"))
```

## Arguments

- source:

  A `gr_trace`; a path to a file written by
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md);
  the JSON text
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes for a trace or for an answer (whose trace is used); or an
  already-parsed list in that shape. Parse a file yourself with
  `jsonlite::fromJSON(path, simplifyVector = FALSE)`: the default
  simplification turns the steps into a data frame, which loses what a
  replay needs, and is refused with a message that says so.

- strict:

  If `TRUE` (default), a prompt with no recorded response raises a
  `gr_replay_miss` error. A miss means the replay has diverged from the
  recording, and continuing would produce a result that looks like the
  original and differs from it. With `FALSE` a miss returns a failed
  [gr_result](https://elkronos.github.io/harnessr/reference/gr_result.md)
  instead, so a partially recorded trace still runs.

- on_exhausted:

  What a call does when the recording holds fewer replies to its request
  than the replay has asked for. `"error"` (the default) raises an
  `hr_replay_exhausted` error: the replay is making more calls than the
  run it reproduces did. `"flag"` returns the last recorded reply again
  and counts it in `$stats()$repeats`, which is what every replay did
  before this argument existed.

## Value

An object of class `gr_replay_client`, usable anywhere a
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
is. It also carries `$stats()` and `$missed()`. A run read from a masked
store with `replayable = FALSE` (see
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md))
is refused with an error of class `hr_store_unreplayable`, and so is a
run read from a store created with `content = "none"` (see
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)),
whose error also has class `hr_trace_no_content`.

## Details

Publish the trace with a paper and readers can reproduce the run
themselves. A trace file also makes a bug report someone else can
re-run: it records each request and reply of the run that went wrong.

## Matching

A response is matched on the exact prompt messages plus the model id the
call asked for, the reasoning effort it was sent with when it had one
(see `effort` in
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)),
the temperature it was made with once the session default was filled in
(none for a model that takes none), the output cap it asked for, its
JSON schema, and the body fields it passed in the `...` of
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
(`seed`, `top_p`, `stop`). These make up the key `harnessr-replay-v2`,
which each step of a trace records as `replay_key`. A replay under
another effort, temperature, cap or schema therefore misses instead of
passing for the recording. A replay under the same effort matches even
where this session's registry does not list a model as a reasoning model
and the recording session's did (a gateway model registered with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
there and not here), and a call through an ellmer chat, which sends no
effort, is matched on the one it asked for. The model id can differ from
the model the trace records as answering. An
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
answers with its chat's model whatever the recipe asked for, and its
runs still replay.

The key does not cover the `extra_body` of the client the run was
recorded with, which a replay client cannot know: a run through two
clients that differ only in it holds their replies under one key, in the
order they came.

A recording made before the key covered the fields in `...` is still
answered: a call with some takes the replies whose step records the same
fields (as a hash, `extra_body_hash` in its `params_sent`). Where the
step cannot say, as with a mock or backend client, which is sent none of
them, the reply is used with an `hr_legacy_key` warning. Where the step
had other fields, or had the same ones beside the client's own
`extra_body`, the call misses.

A step recorded before `replay_key` existed (readgpt 0.6.0, and harnessr
before this key) is matched on the old key, `readgpt-replay-v1`: the
messages, the model and the effort only. A call that finds nothing under
the new key is looked up there, and a reply found that way is used, with
an `hr_legacy_key` warning once per recording in a session, since the
replay cannot then show that the temperature, cap and schema were the
recorded ones. `$stats()$legacy_hits` counts these replies.

A read that names no model asks for the replay client's own model, which
is the model the recorded reads asked for. One trace can hold reads
through clients built for different models, and a recording made by
readgpt 0.5.0 asked for `hr_options("model")` on a read and for the
client's model everywhere else; a call that asks for the replay client's
model and finds nothing under it is answered from the one other such
model that holds the same prompt. A model the recorded settings named
(`model`, `skim_model`, `summary_model`) is never used that way, so a
replay that leaves one out misses.

## Repeated calls and draws

A run can send the same request more than once, at a temperature above
zero or in a reader that revisits a chunk. The replay returns those
recorded responses in the order the run received them. A call with a
`draw_index` above 0 (see
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md))
is answered with the reply recorded for that draw; in a recording that
holds no draw indexes, draw k is the k-th reply recorded for the
request. In a recording of
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
each draw also names the arm that made it, and an arm's call is answered
only with that arm's replies, so replaying some of the arms, or the arms
in another order, gives each arm what it got. A call past the end of
what was recorded, or for a draw that was never recorded, raises
`hr_replay_exhausted` unless `on_exhausted = "flag"`.

## Embeddings

A trace records each request to an embeddings endpoint (a step labelled
`"embed.request"`, counted in `calls` and priced like any other
request), but not the vectors that came back, so a replay has nothing to
answer those requests with. A run that embedded (the `semantic`
segmenter, the `retrieve` and `iterative` readers, `rerank` when word
overlap finds nothing, and so the `"needle"` recipe) therefore replays
only when the recording used a **deterministic** embedder and the replay
uses the **same** one: the vectors are then computed again, exactly.
Both conditions matter: replaying an API-embedded run with a
deterministic local embedder would compute vectors the original never
saw, and the result would still look exact. Anything else, including a
run recorded with the default `"api"` embedder (or an
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)'s
embed handler), warns with class `gr_replay_no_embeddings` and falls
back to hashed lexical vectors. Those place semantic cuts and rank
chunks differently, so such a replay usually sends prompts the recording
does not hold: a strict replay stops with `gr_replay_miss`, whose
message names this cause, and a non-strict one gets failed calls for
them and does not give the recorded answer. Record a run you intend to
publish or replay with `hr_options(embedder = "lexical")`, or with your
own embedder registered as `deterministic = TRUE`.

## Limits

A saved trace says whether a limit cut the run short (`budget_stop`,
`stop_reason`), and a replay of such a run stops where it stopped when
it runs under the limits it was recorded with. Replayed calls count
against `max_calls` as they did when recorded. If the spending limit
stopped the recorded run, each replayed call also counts what it cost
when recorded against `max_cost_usd` (in the trace's `replayed_usd`;
nothing is spent); for any other run it counts nothing, so a replay of
an expensive run is not stopped by the replaying session's limit. A
replay under a higher limit, or none, that asks for a call past the
recorded stop gets a `gr_replay_miss` saying so, and one under a lower
limit stops sooner, marked partial as the run would have been.

## The recipe "auto" chose

A recording of
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
with `recipe = "auto"` holds the recipe the choice picked for each
document and question, and a replay of the same document and question
repeats that choice rather than making it again. The inputs to the
choice (the token count, the registered models, the client's model) can
differ between the recording session and the replaying one, and a
different choice would send prompts the recording does not have.

## Schemas in a recording

Traces do not store the JSON schema a call requested, only a hash of it
in the step's key. In a recording made before `replay_key` existed, two
calls that differ only by schema, temperature or output cap share a
reply.

## See also

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
for making future runs cheap,
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
for invented answers rather than recorded ones,
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md),
section "Replaying a run"

## Examples

``` r
# A run.
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).

# The same run, from the recording, with no client and no key.
rp <- hr_replay_client(ans$trace)
again <- answer_document(gr_example(), "What was revenue?", "fast", client = rp)
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
identical(again$answer, ans$answer)
#> [1] TRUE

rp$stats()
#>   recorded distinct hits repeats misses legacy_hits
#> 1        1        1    1       0      0           0

# Through a file, which is how a run reaches someone else.
f <- tempfile(fileext = ".json")
hr_trace_save(ans$trace, f)
answer_document(gr_example(), "What was revenue?", "fast",
                client = hr_replay_client(f))$answer
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 4000 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> [1] "Revenue was 45.2 million dollars."
```
