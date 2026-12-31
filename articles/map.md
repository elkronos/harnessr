# Map of harnessr

Start with what you want to build, or go to [the main functions of each
layer](#functions).

## What you can build

The steps, choices and settings here are the ones the installed package
has. This page has not measured which choice works better; it shows how
to test it.

- [Ask a question of a document](#build-document)
- [One call with a check](#build-check)
- [Screen a folder and extract a table](#build-folder)
- [Run a coding agent on a task](#build-agent)
- [Compare two versions](#build-compare)

[Close](#build)

### Ask a question of a document

1.  #### ingest `gr_step("ingest")`

    Runs
    [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md):
    Ingest a document into cleaned, provenance-bearing text blocks

    Ingestion is the first axis. gr_ingest() extracts a file once and
    caches the result, so one read can feed any number of segmentations,
    and comparing chunking strategies costs a single extraction. Page
    and section provenance survives cleaning, so ans\$evidence can point
    back at where an answer came from.

    [Help page of
    gr_ingest()](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
    [“What ingestion produces” in Getting text out of
    files](https://elkronos.github.io/harnessr/articles/ingest.html#what-ingestion-produces)

    Settings of `ingest`

    Status says what a default rests on: [“Where defaults come from” in
    Settings
    reference](https://elkronos.github.io/harnessr/articles/settings.html#where-defaults-come-from).

    | Setting | Default | In this code | Status |
    |----|----|----|----|
    | `ocr` | `auto` |  | untested |
    | `hidden_text` | `off` |  | untested |
    | `layout` | `auto` |  | untested |
    | `clean` | `standard` |  | untested |
    | `ocr_lang` | `eng` |  | untested |
    | `ocr_dpi` | `300` |  | cited |
    | `ocr_min_chars` | `40` |  | untested |
    | `min_chars` | `20` |  | untested |
    | `extractor` | `NULL` |  | untested |
    | `parallel` | `NULL` |  | untested |
    | `cleaner_opts` | [`list()`](https://rdrr.io/r/base/list.html) |  | untested |
    | `layout_opts` | [`list()`](https://rdrr.io/r/base/list.html) |  | untested |
    | `ocr_trigger` | `raw_text` |  | untested |
    | `ocr_confidence` | `FALSE` |  | untested |

2.  #### segment `gr_step("segment")`

    Runs
    [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md):
    Segment a document into chunks

    Segmentation is separate from ingestion: one extraction can feed
    many different segmentations, so comparing chunking strategies costs
    one file read, not one per strategy.

    [Help page of
    gr_segment()](https://elkronos.github.io/harnessr/reference/gr_segment.md)
    [“The nine segmenters” in Cutting documents into
    chunks](https://elkronos.github.io/harnessr/articles/segment.html#the-nine-segmenters)

    9 choices for `method`
    Type one of these values in the marked place of the code.

    - `"contextual"` Paragraph chunks prefixed with where they sit;
      context_source='llm' writes it per chunk, one request each
      (calls_max = chunks).
    - `"fixed"` Uniform token windows, ignoring structure. The control
      condition.
    - `"page"` One chunk per page. For forms, invoices and scanned
      records. With the stand-in below it gave a warning of class
      `gr_segment_fallback`.
    - `"paragraph"` (in the code) Greedy packing of the author's
      paragraphs up to the cap.
    - `"proposition"` Rewrite into standalone factual statements.
      Expensive; made for dense factual text. With the stand-in below it
      gave a warning of class `gr_segment_fallback`.
    - `"recursive"` Cascade through separators, using the strongest one
      that fits.
    - `"semantic"` Cut where consecutive embeddings diverge most. One
      embedding pass.
    - `"sentence"` Sentence-boundary packing; tighter, more chunks,
      cleaner edges.
    - `"structural"` Never merge across headings; each chunk keeps its
      section title.

    Settings of `segment`

    Status says what a default rests on: [“Where defaults come from” in
    Settings
    reference](https://elkronos.github.io/harnessr/articles/settings.html#where-defaults-come-from).

    | Setting                      | Default      | In this code | Status   |
    |------------------------------|--------------|--------------|----------|
    | `context_source`             | `metadata`   |              | untested |
    | `max_tokens`                 | `1200`       |              | untested |
    | `overlap_tokens`             | `0`          |              | untested |
    | `min_tokens`                 | `0`          |              | untested |
    | `method`                     | `paragraph`  | paragraph    | untested |
    | `separators`                 | `NULL`       |              | untested |
    | `prefix_section`             | `TRUE`       |              | untested |
    | `semantic_window`            | `2`          |              | untested |
    | `semantic_percentile`        | `90`         |              | untested |
    | `proposition_batch_tokens`   | `900`        |              | untested |
    | `parallel`                   | `NULL`       |              | untested |
    | `context_reply_tokens`       | `90`         |              | untested |
    | `context_document_tokens`    | `1500`       |              | untested |
    | `proposition_reply_tokens`   | `2000`       |              | untested |
    | `semantic_threshold`         | `percentile` |              | untested |
    | `table_packing`              | `rows`       |              | untested |
    | `proposition_check`          | `count`      |              | untested |
    | `proposition_context_tokens` | `0`          |              | untested |
    | `packing`                    | `greedy`     |              | untested |
    | `runt_merge`                 | `backward`   |              | untested |

3.  #### read `gr_step("read")`

    Runs
    [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md):
    Read chunks and answer a question

    Reading is the third axis, kept apart from segmentation because the
    call pattern (which chunks reach the model, in how many requests,
    and whether anything flows between them) sets both the cost and the
    quality of the answer. You can read one chunk set many ways;
    gr_readers() lists the readers and what each costs.

    [Help page of
    gr_read()](https://elkronos.github.io/harnessr/reference/gr_read.md)
    [“The readers” in Choosing how the model
    reads](https://elkronos.github.io/harnessr/articles/readers.html#the-readers)

    11 choices for `reader`
    Type one of these values in the marked place of the code.

    - `"agentic"` The model reads the document with tools: it searches
      the chunks, reads the ones it chooses, and answers. Untested; off
      unless chosen. With the stand-in below it gave an answer marked
      partial.
    - `"ensemble"` Run several distinct readers and adjudicate. Members
      must have different signatures. With the stand-in below it gave a
      warning of class `gr_ensemble_degenerate`.
    - `"hierarchical"` Recursively summarise until the summaries fit,
      then answer. Truly recursive.
    - `"iterative"` Agentic loop: the model names what it still needs
      and that drives the next retrieval. With the stand-in below it
      gave a warning of class `gr_iterative_degraded` and an answer
      marked partial.
    - `"map_reduce"` Answer each chunk independently, then tree-reduce.
      Parallel, order-independent.
    - `"preview"` Plan from an outline first, then read only what the
      plan says to. Sections it skips are named. With the stand-in below
      it gave a warning of class `gr_preview_degraded` and an answer
      marked partial.
    - `"refine"` Sequential draft-and-revise down the document. Order
      matters; not parallelisable.
    - `"rerank"` BM25 prefilter, then the model scores candidates, then
      answer from the winners. With the stand-in below it gave a warning
      of class `gr_rerank_degraded` and an answer marked partial.
    - `"retrieve"` Embed, rank by cosine similarity, answer from the
      top k. One answer request, whose size does not grow with the
      document; every chunk is embedded.
    - `"skim"` Extract verbatim evidence per chunk, then answer once
      from the evidence. With the stand-in below it gave an answer
      marked partial.
    - `"stuff"` (in the code) Whole document in one prompt. The
      baseline; errors or truncates if it does not fit.

    Not offered, because this code stops with them
    - `"extract"` Fill a typed schema from every chunk, then reconcile.
      Needs `fields`. Stopped: The 'extract' reader needs `fields`.
    - `"screen"` Decide whether one document meets a review's criteria,
      from its opening. Needs `include`/`exclude`. Stopped: The 'screen'
      reader needs `include` and/or `exclude` criteria.

    Settings of `read`

    Status says what a default rests on: [“Where defaults come from” in
    Settings
    reference](https://elkronos.github.io/harnessr/articles/settings.html#where-defaults-come-from).

    | Setting                | Default      | In this code | Status   |
    |------------------------|--------------|--------------|----------|
    | `on_overflow`          | `warn`       |              | untested |
    | `context_order`        | `relevance`  |              | untested |
    | `restate`              | `auto`       |              | untested |
    | `premise`              | `FALSE`      |              | untested |
    | `verify`               | `FALSE`      |              | untested |
    | `effort`               | `NULL`       |              | untested |
    | `reader`               | `map_reduce` | stuff        | untested |
    | `model`                | `NULL`       |              | untested |
    | `temperature`          | `NULL`       |              | untested |
    | `max_answer_tokens`    | `1500`       |              | untested |
    | `max_chunk_tokens`     | `700`        |              | untested |
    | `max_summary_tokens`   | `500`        |              | untested |
    | `top_k`                | `6`          |              | untested |
    | `min_score`            | `-Inf`       |              | untested |
    | `mmr`                  | `1`          |              | untested |
    | `rerank_candidates`    | `20`         |              | untested |
    | `rerank_min_score`     | `4`          |              | untested |
    | `fan_in`               | `5`          |              | untested |
    | `max_levels`           | `5`          |              | untested |
    | `max_rounds`           | `4`          |              | untested |
    | `max_tool_steps`       | `8`          |              | untested |
    | `preview_tokens`       | `1200`       |              | untested |
    | `members`              | `NULL`       |              | untested |
    | `cite`                 | `FALSE`      |              | untested |
    | `skim_model`           | `NULL`       |              | untested |
    | `summary_model`        | `NULL`       |              | untested |
    | `parallel`             | `NULL`       |              | untested |
    | `delay_between_calls`  | `0`          |              | untested |
    | `accept_near_verbatim` | `FALSE`      |              | untested |
    | `max_merge_levels`     | `6`          |              | untested |
    | `restate_tokens`       | `1200`       |              | untested |
    | `bm25_k1`              | `1.5`        |              | cited    |
    | `bm25_b`               | `0.75`       |              | cited    |
    | `lexical_blend`        | `0.5`        |              | untested |
    | `unskip_k`             | `0`          |              | untested |
    | `reread_on`            | `never`      |              | untested |
    | `low_score`            | `not_found`  |              | untested |
    | `fusion`               | `default`    |              | untested |
    | `rrf_k`                | `60`         |              | cited    |
    | `answer_format`        | `parsed`     |              | untested |
    | `premise_verdict`      | `sentence`   |              | untested |
    | `findings`             | `text`       |              | untested |
    | `auto_max_tokens`      | `NULL`       |              | untested |
    | `auto_above`           | `thorough`   |              | untested |
    | `embedder`             | `NULL`       |              | untested |
    | `context_policy`       | `NULL`       |              | untested |
    | `refine_state`         | `draft`      |              | untested |
    | `effort_mode`          | `static`     |              | untested |

4.  #### [Compare two versions](#build-compare)

#### The code

``` downlit
ask_document <- function(client) {
  chain <- hr_chain(
    ingest  = gr_step("ingest"),
    segment = gr_step("segment", method = "paragraph"),
    read    = gr_step("read", reader = "stuff"),
    name    = "mine")
  # gr_example() is the path of a short report. Put your own file there.
  chain$run(list(document = gr_example(),
                 question = "What was revenue in 2024?"),
            list(client = client, trace = hr_trace()))
}
```

Each choice was run on its own, with the other values as the code first
shows them. Other combinations were not run.

#### Run it without a model

A stand-in plays the model, so this sends nothing. For a real model,
make `client` with
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
[“Connecting to a model” in Get started with
harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html#connecting-to-a-model).

```
client <- hr_mock_client("Revenue was 45.2 million dollars.")
answer <- ask_document(client)
answer$answer
```

The result in this build, from the code as first shown:

``` build-output
[1] "Revenue was 45.2 million dollars."
```

#### Guides

- [“Your first question” in Get started with
  harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html#your-first-question)
- [“Choosing a reader” in Choosing how the model
  reads](https://elkronos.github.io/harnessr/articles/readers.html#choosing-a-reader)
- [“Run it on one document” in Composing steps into
  chains](https://elkronos.github.io/harnessr/articles/compose.html#run-one)

[Close](#build)

### One call with a check

1.  #### ask `hr_call()`

    Call a model

    Sends one request to a model and returns its reply. hr_call() checks
    the request against the run's spending and call limits first. A paid
    API bills each request sent.

    [Help page of
    hr_call()](https://elkronos.github.io/harnessr/reference/hr_call.md)
    [“A first call” in The core: calls, clients and
    results](https://elkronos.github.io/harnessr/articles/core.html#a-first-call)

    Arguments of `hr_call()`

    | Argument | Default | What it is |
    |----|----|----|
    | `client` |  | A gr_client. |
    | `messages` |  | A list of list(role=, content=) items, or a single string, which is wrapped as one user message. role may be "system", "developer", "user" or "assistant". |
    | `model` | `NULL` | Overrides the client default. |
    | `max_output` | `NULL` | Maximum completion tokens. Clamped to the model's limit and to what the context window leaves after the prompt. |
    | `temperature` | `NULL` | Sampling temperature, or NULL (the default) for hr_options("temperature"). hr_call() drops it for a model registered with supports_temperature = FALSE (see hr_register_model() and hr_model_info()): that flag alone decides, so a reasoning model registered with supports_temperature = TRUE is sent the temperature. |
    | `schema` | `NULL` | Optional JSON Schema (as a list) requesting structured output. |
    | `schema_name` | `"result"` | Name for the schema. |
    | `trace` | `NULL` | Optional gr_trace to record this call into. The limits of a run (max_calls, max_cost_usd and the others, see hr_governor()) are counted over the calls of one trace. |
    | `label` | `"call"` | Short label for the trace entry. |
    | `...` |  | Extra top-level body fields, each given once. |
    | `effort` | `NULL` | Reasoning effort for this call, or NULL (the default) to send none. One string, or a character vector named by label prefix, resolved against label as gr_read_spec() describes. |
    | `draw_index` | `0L` | Which draw of a sampled request this is: 0 (the default) for an ordinary call, or 1, 2, ... for repeated draws of the same request. |
    | `closing` | `FALSE` | TRUE for a run's closing request, such as the final answer after rounds of reading, which may spend the calls and dollars a governor holds back with reserve_calls and reserve_usd (see hr_governor()). |
    | `tools` | `NULL` | Tools the model may ask to call: a list of hr_tool() definitions, or one. NULL (the default) offers none, and the request and its keys are what they were before tools existed. |

    Arguments {.table .build-table}

2.  #### check `hr_step()`

    A step of a run, with the settings it was built with

    A step does one part of a run: it takes what the step before it
    returned (the item, for the first step) and returns what the next
    step takes. hr_chain() runs steps in order as one hr_arm().
    gr_step() and gr_step_retrieve() build the document steps (ingest,
    segment, retrieve, read) with this function.

    [Help page of
    hr_step()](https://elkronos.github.io/harnessr/reference/hr_step.md)
    [“Steps” in Composing steps into
    chains](https://elkronos.github.io/harnessr/articles/compose.html#steps)

    Arguments of `hr_step()`

    | Argument | Default | What it is |
    |----|----|----|
    | `name` |  | The step's name: one non-blank string. hr_chain() uses it when the step is given without a name. |
    | `fn` | `NULL` | A function of (input, ctx), or of ...; NULL when build is given. |
    | `params` | [`list()`](https://rdrr.io/r/base/list.html) | A named list of the step's settings. A 64-bit integer in it is read as hr_arm() reads one. |
    | `schema` | `NULL` | An hr_schema() the settings are checked against, or NULL. |
    | `input` | `NULL` | What the step takes and returns: NULL or one of "document", "doc", "chunks", "answer" and "state". |
    | `output` | `NULL` | What the step takes and returns: NULL or one of "document", "doc", "chunks", "answer" and "state". |
    | `version` | `"0.0.1"` | The step's version, one string. Change it when the step's behaviour changes. |
    | `build` | `NULL` | A function of the settings that returns the step's function, or NULL when fn is given. |
    | `skill` | `NULL` | A skill from hr_skill(), or NULL. |

    Arguments {.table .build-table}

3.  #### chain `hr_chain()`

    Run steps in order as one arm

    hr_chain() turns steps into an hr_arm() whose run passes the item to
    the first step, what that returns to the second, and so on, and
    returns what the last step returns.

    [Help page of
    hr_chain()](https://elkronos.github.io/harnessr/reference/hr_chain.md)
    [“Chains” in Composing steps into
    chains](https://elkronos.github.io/harnessr/articles/compose.html#chains)

    Arguments of `hr_chain()`

    | Argument | Default | What it is |
    |----|----|----|
    | `...` |  | Steps, or a chain to derive from followed by steps and NULLs. |
    | `name` |  | The chain's name, one string, as an arm's name. |
    | `version` | `"0.0.1"` | The chain's version, one string. |

    Arguments {.table .build-table}

4.  #### run and record `hr_trace()`

    Create a run trace

    A trace is the record of one run: every request with its prompt,
    reply, tokens, cost and timing, every local step, and the typed
    events a harness adds with hr_trace_event(). Pass one trace to every
    call of a run; they all record into it.

    [Help page of
    hr_trace()](https://elkronos.github.io/harnessr/reference/hr_trace.md)
    [“The trace” in The core: calls, clients and
    results](https://elkronos.github.io/harnessr/articles/core.html#trace)

    Arguments of `hr_trace()`

    | Argument | Default | What it is |
    |----|----|----|
    | `run_id` | `NULL` | Optional identifier; generated when omitted. |
    | `meta` | [`list()`](https://rdrr.io/r/base/list.html) | Named list of run-level metadata, each name given once. A whole number no double holds (a long 64-bit id) keeps every digit when the trace is saved, and a trace read back has it as text. |
    | `system` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
    | `owner` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
    | `run_by` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
    | `purpose` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
    | `approved_by` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
    | `governor` | `NULL` | An hr_governor() holding the limits every request recorded into this trace is checked against before it is sent, or NULL (the default) to read them from hr_options() at each check. |

    Arguments {.table .build-table}

5.  #### [Compare two versions](#build-compare)

#### The code

```
sort_message <- function(client) {
  teams <- c("delivery", "billing", "technical")
  send <- function(prompt, ctx) {
    res <- hr_call(ctx$client, prompt, trace = ctx$trace)
    if (!res$ok) stop(res$error)
    res$text
  }
  ask <- hr_step("ask", function(input, ctx) {
    prompt <- paste("Which team should answer this customer:",
                    "delivery, billing or technical? Message:", input)
    list(message = input, text = send(prompt, ctx))
  })
  # Ask once more when the reply is not one of the three words.
  check <- hr_step("check", function(input, ctx) {
    if (!input$text %in% teams) {
      prompt <- paste("Name the team in one word: delivery, billing or",
                      "technical. Message:", input$message)
      input$text <- send(prompt, ctx)
    }
    input$ok <- input$text %in% teams
    input
  })
  chain <- hr_chain(ask, check, name = "checked")
  chain$run("Hello, my parcel has not come.",
            list(client = client, trace = hr_trace()))
}
```

#### Run it without a model

A stand-in plays the model, so this sends nothing. For a real model,
make `client` with
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
[“Connecting to a model” in Get started with
harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html#connecting-to-a-model).

```
client <- hr_mock_client(function(messages, params) {
  prompt <- messages[[length(messages)]]$content
  if (grepl("one word", prompt)) "delivery"
  else "This is a question for the delivery team."
})
sorted <- sort_message(client)
sorted[c("text", "ok")]
```

The result in this build, from the code as first shown:

``` build-output
$text
[1] "delivery"

$ok
[1] TRUE
```

#### Guides

- [“A chain with a check” in Your first harness: build it, change it,
  test
  it](https://elkronos.github.io/harnessr/articles/first-harness.html#chain)
- [“Checking a reply” in The core: calls, clients and
  results](https://elkronos.github.io/harnessr/articles/core.html#checking-a-reply)
- [Building
  workflows](https://elkronos.github.io/harnessr/articles/workflows.md)

[Close](#build)

### Screen a folder and extract a table

1.  #### fields `gr_fields()`

    Build an extraction schema

    Describe a goal as the fields you want filled. Each argument is
    either a description (a string field) or a gr_field().

    [Help page of
    gr_fields()](https://elkronos.github.io/harnessr/reference/gr_fields.md)
    [“Extraction” in Many documents and literature
    reviews](https://elkronos.github.io/harnessr/articles/review.html#extraction)

    Arguments of `gr_fields()`

    | Argument | Default | What it is |
    |----|----|----|
    | `...` |  | Named fields. A bare string is shorthand for gr_field(string, type = "string"). |

    Arguments {.table .build-table}

2.  #### plan `gr_protocol()`

    Write down what a review is looking for

    A protocol fixes three decisions before you start reading: which
    documents count, what to collect from them, and what the write-up
    has to cover. Pass one to gr_extract() in place of a schema.

    [Help page of
    gr_protocol()](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
    [“The protocol” in Many documents and literature
    reviews](https://elkronos.github.io/harnessr/articles/review.html#the-protocol)

    Arguments of `gr_protocol()`

    | Argument | Default | What it is |
    |----|----|----|
    | `name` |  | A short name. Becomes the registry key if you register it. |
    | `question` | `NULL` | The review question, in one sentence. Required. It has a default only so that leaving it out gives harnessr's explanation in place of R's "argument is missing". |
    | `include` | `NULL` | Criteria, one per element, each a statement a document either meets or does not. |
    | `exclude` | `NULL` | Criteria, one per element, each a statement a document either meets or does not. |
    | `fields` | `NULL` | A gr_fields() schema: what to extract from an included document. |
    | `outline` | `NULL` | The write-up, as a named character vector: names are section headings, values say what that section has to cover. A heading with a blank value is its own description, as an unnamed heading is. |
    | `recipe` | `"research"` | The reading pipeline to default to, as in gr_extract(). |
    | `description` | `""` | One line, for gr_protocols(). |
    | `search` | `NULL` | A gr_search(): how the search was run. Optional, and kept with the criteria so that a saved protocol states what was searched as well as what was eligible. |

    Arguments {.table .build-table}

3.  #### screen `gr_screen()`

    Decide which documents a review should read

    The stage before gr_extract(). It makes one model call per document
    and records a decision and a reason for each, without dropping any
    document.

    [Help page of
    gr_screen()](https://elkronos.github.io/harnessr/reference/gr_screen.md)
    [“Screening” in Many documents and literature
    reviews](https://elkronos.github.io/harnessr/articles/review.html#screening)

    Arguments of `gr_screen()`

    | Argument | Default | What it is |
    |----|----|----|
    | `sources` |  | As gr_read_many(): file paths, a directory, or raw text; or a gr_records(). |
    | `protocol` | `NULL` | A gr_protocol() carrying the criteria and the review question. Give this, or include/exclude directly. |
    | `question` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
    | `include` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
    | `exclude` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
    | `recipe` | `"research"` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `client` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `store` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `screen_tokens` | `NULL` | Cap what the model is shown, in tokens, counted from the start of the document. Leaving it unset shows as much as the model's context allows. |
    | `on_error` | `c("continue", "stop")` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `max_total_usd` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `max_total_calls` | `NULL` | As gr_read_many(). Pass the same trace to gr_extract() and gr_synthesise() and it accumulates the whole review, while each stage keeps its own for its own cost and its own ceiling. |
    | `keep_answers` | `FALSE` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `recursive` | `FALSE` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
    | `trace` | `NULL` | As gr_read_many(). Pass the same trace to gr_extract() and gr_synthesise() and it accumulates the whole review, while each stage keeps its own for its own cost and its own ceiling. |
    | `criteria_schema` | `c("decision", "per_criterion")` | What each screening reply holds. "decision" (the default) asks for a decision, a reason, the deciding criterion and a quote. "per_criterion" also asks, for every criterion, whether the excerpt shows it "met", "not_met" or "not_reported", and adds a criteria_status column to the table ("criterion: status" pairs, separated by "; "). |
    | `samples` | `1L` | How many times each document's screening request is sent, from 1 to 20. At 1 (the default) it is sent once. |
    | `sample_rule` | `c("include_if_any", "majority", "k_of_n")` | How draws are combined when samples is above 1. "include_if_any" (the default) includes a document any draw included, excludes one only when every draw was read and excluded it, and sends the rest to a person as "unclear", so a study one draw would keep is not lost to the others. "majority" takes the decision more than half of all the draws sent gave, where a draw that was not read counts toward the total and toward no decision, and sends the rest to a person as "unclear": a tie, a three-way split, or too few draws read to make a majority. "k_of_n" includes a document when at least sample_k draws included it, excludes one only when every draw was read and excluded it, and sends the rest to a person as "unclear". |
    | `sample_k` | `NULL` | Under sample_rule = "k_of_n", how many draws must include a document for it to be included: a whole number from 1 to samples. k_of_n needs it, and the other rules take none. |
    | `unclear` | `c("forward", "redraw", "second_model")` | What happens to a record left "unclear". "forward" (the default) leaves it for a person. "redraw" asks twice more and takes the decision both draws gave. "second_model" asks second_model once and takes its decision. |
    | `second_model` | `NULL` | Under unclear = "second_model", a list with model, the model's id, and optionally client, an hr_client() for it (the screening's own client otherwise). |
    | `stop_rule` | `c("advise", "act")` | "advise" (the default) screens every source; run gr_stop_test() yourself to see whether it could have stopped. "act" stops once that test holds. See "Stopping early". |
    | `stop_target` | `0.95` | Under stop_rule = "act", the target recall and the alpha of gr_stop_test(). |
    | `stop_alpha` | `0.05` | Under stop_rule = "act", the target recall and the alpha of gr_stop_test(). |
    | `screen_on` | `c("documents", "abstracts")` | "documents" (the default) screens the opening of each document. "abstracts" screens the titles and abstracts in a gr_records(), before any full text is downloaded. |
    | `concurrent` | `1L` | How many documents may have a request in flight at once, from 1 (the default) to 32. See "Several requests at once". |
    | `...` |  | Recipe overrides, as in gr_extract(). |

    Arguments {.table .build-table}

4.  #### extract `gr_extract()`

    Extract a typed schema from many documents

    The corpus counterpart to gr_fields(): applies one extraction schema
    to every document and returns a tidy table, one row per document and
    one column per field, with a separate long table saying where every
    value came from.

    [Help page of
    gr_extract()](https://elkronos.github.io/harnessr/reference/gr_extract.md)
    [“Extraction” in Many documents and literature
    reviews](https://elkronos.github.io/harnessr/articles/review.html#extraction)

    Arguments of `gr_extract()`

    | Argument | Default | What it is |
    |----|----|----|
    | `sources` |  | As gr_read_many(): file paths, a directory, or raw text, and additionally a gr_screen() result. |
    | `fields` |  | A gr_fields() schema, or a gr_protocol(). A protocol carries its own schema, question and recipe, so passing one is the same as passing its three parts. |
    | `goal` | `NULL` | One sentence of context for the extraction, such as "screening trials for a review of statins in primary prevention". |
    | `recipe` | `"research"` | The ingest and segmentation to use. The reader is always extract, whatever the recipe says, and a reader = override in ... is an error. |
    | `client` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
    | `store` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
    | `resolve` | `c("first", "model", "vote")` | What to do when two parts of one document give different values for the same field. "first" (default) takes the earlier one and records the disagreement in the conflicts column, costing nothing. "model" spends one extra call per disagreeing field to adjudicate, and the table gains a model_picks column naming each field whose value that call chose. |
    | `require_quote` | `FALSE` | Discard any value that is not verified: one with no quote, a quote that is not verbatim in the chunk it cited, or a quote that does not state the value (see "Verifying it" below). |
    | `on_error` | `c("continue", "stop")` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
    | `max_total_usd` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
    | `max_total_calls` | `NULL` | As gr_read_many(). |
    | `keep_answers` | `FALSE` | Keep the underlying gr_answer objects in \$answers. They hold every chunk's source text, so for a large corpus they can exhaust memory; the tables do not need them. |
    | `recursive` | `FALSE` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
    | `trace` | `NULL` | As gr_read_many(). |
    | `agreement_columns` | `FALSE` | Add two columns per field to table, after the field columns: \<field\>\_agreement, how many of the chunks that reported the field give its most common value, of all that reported it ("2/3"), and \<field\>\_conflict, TRUE when they gave more than one value. |
    | `require_sign` | `FALSE` | Treat a number as not verified when its quote gives it with the other sign only, such as 0.41 for a quoted "-0.41". |
    | `...` |  | Recipe overrides, as in gr_read_many(). max_tokens = sets how many chunks each document is cut into, and so how many calls it costs. |

    Arguments {.table .build-table}

5.  #### [Compare two versions](#build-compare)

#### The code

```
tabulate_folder <- function(client) {
  # Two short reports. Put the path of your own folder there.
  folder <- tempfile("reports-")
  dir.create(folder)
  writeLines("Revenue was 45.2 million dollars.", file.path(folder, "north.txt"))
  writeLines("Revenue was 51.8 million dollars.", file.path(folder, "south.txt"))

  fields <- gr_fields(
    revenue = gr_field("Revenue in millions of dollars", type = "number"))
  plan <- gr_protocol("revenue",
                      question = "What was the revenue of each region?",
                      include  = "Reports a revenue figure",
                      fields   = fields)
  trace <- hr_trace()
  kept  <- gr_screen(folder, plan, client = client, trace = trace)
  found <- gr_extract(kept, plan, client = client, trace = trace)
  found$table
}
```

#### Run it without a model

A stand-in plays the model, so this sends nothing. For a real model,
make `client` with
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
[“Connecting to a model” in Get started with
harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html#connecting-to-a-model).

```
client <- hr_mock_client(function(messages, params) {
  text <- paste(vapply(messages, function(m) m$content, ""), collapse = " ")
  line <- regmatches(text, regexpr("Revenue was [0-9.]+ million dollars[.]", text))
  if (params$schema_name == "screening") {
    sprintf(paste0('{"decision": "include", "reason": "It states revenue.", ',
                   '"criterion": "Reports a revenue figure", "quote": "%s"}'), line)
  } else {
    sprintf('{"revenue": %s, "revenue__quote": "%s"}',
            gsub("[^0-9]*([0-9.]+) .*", "\\1", line), line)
  }
})
table <- tabulate_folder(client)
table[, c("document", "revenue", "n_unverified", "status")]
```

The result in this build, from the code as first shown:

``` build-output
   document revenue n_unverified status
1 north.txt    45.2            0     ok
2 south.txt    51.8            0     ok
```

#### Guides

- [“The whole path, once” in Many documents and literature
  reviews](https://elkronos.github.io/harnessr/articles/review.html#whole-path)
- [Checking a review against
  people](https://elkronos.github.io/harnessr/articles/review-check.md)
- [“Before reading a whole folder” in Getting text out of
  files](https://elkronos.github.io/harnessr/articles/ingest.html#before-reading-a-whole-folder)

[Close](#build)

### Run a coding agent on a task

1.  #### task `ag_task()`

    A coding task

    ag_task() says what a run should do: the repository and commit it
    starts from, what to ask the model, and how to check the result.

    [Help page of
    ag_task()](https://elkronos.github.io/harnessr/reference/ag_task.md)
    [“A repository and a task” in Coding agent: runs from task to
    patch](https://elkronos.github.io/harnessr/articles/agent.html#a-repository-and-a-task)

    Arguments of `ag_task()`

    | Argument | Default | What it is |
    |----|----|----|
    | `repo` |  | A folder inside a git repository. It is only read. |
    | `prompt` |  | What to ask the model, as you would ask a person. |
    | `test` | `NULL` | How to check the result: NULL for no check, "testthat" to run testthat::test_dir("tests/testthat"), or the command itself as a character vector, run in the workspace. |
    | `ref` | `"HEAD"` | The commit, branch or tag to start from. The run sees what is committed there. It leaves out uncommitted edits and untracked files without a warning, so commit first. |
    | `id` | `NULL` | A short name for the task, used in the run's folder name. |
    | `protected` | `NULL` | Paths the run may not change, on top of the policy's defaults (see ag_policy()). |
    | `hidden` | `NULL` | Files the model never sees, written into the workspace only while the test gate runs: a named list of file contents, each name a path inside the repository. |
    | `cluster` | `NULL` | The group the task belongs to, for experiment reports (see hr_experiment_report()); the task's id by default. |
    | `replaced` | `c("remove", "keep")` | What to do with a file that a hidden one replaces: "remove" (the default) takes it out of the workspace before the model starts, so the visible tests are the rest of the suite; "keep" leaves it. |
    | `family` | `NULL` | The kind of task, such as "bugfix" or "feature", or NULL. |
    | `size` | `NULL` | The task's size, such as "small" or "large", or NULL; the rules controller can choose by it. |
    | `tags` | `NULL` | Labels for reporting, such as "unstated_names" for a task whose tests call a function the prompt never names, or NULL. |
    | `test_parse` | `c("testthat", "exit")` | How the result of the test command is read. "testthat" (the default) reads the last testthat summary line the command prints, \[ FAIL n \| WARN n \| SKIP n \| PASS n \]: a command that prints none is judged an error whatever its exit code, so the run can never pass. "exit" reads the exit code, for a command such as make test or pytest: 0 is a pass and anything else one failure. |

    Arguments {.table .build-table}

2.  #### settings `hr_config()`

    A run configuration

    hr_config() builds one validated object that holds every setting of
    a harness run: its value, the evidence for its default and who may
    change it. Start from a profile, lay a model's overlay on top, then
    your own values; each layer wins over the one before.

    [Help page of
    hr_config()](https://elkronos.github.io/harnessr/reference/hr_config.md)
    [“Context strategies” in Context: budgets, fitting and
    cutting](https://elkronos.github.io/harnessr/articles/context.html#strategies)

    4 choices for `context.strategy`
    Type one of these values in the marked place of the code.

    - `"clear_then_summary"` Clears old tool results, then folds the
      oldest messages into a summary.
    - `"clear_tool_outputs"` (in the code) Replaces old tool results
      with stubs that keep their call id.
    - `"none"` Sends every message as it is.
    - `"state_snapshot"` Clears tool results a later call made stale,
      then states the current state in one message.

    Not offered, because this code stops with them
    - `"summary"` For hr_conversation(condense = "summary") only, not a
      value of context.strategy: folds runs of old turns into summaries.
      Stopped: `context.strategy` must be one of "clear_tool_outputs",
      "clear_then_summary", "state_snapshot", "none".

    Settings of the run, as the code first shows it

    ``` build-output
    <hr_config 0.3> profile automated (automated), hash bc63f40705b6
    Modules on: tests (verifier); clear_tool_outputs (context_strategy); bash, create, edit, run_tests, search, view (tool); react_min (loop)
    Settings with evidence:
      model.actor                    NULL                   inferred
      model.summarizer               NULL                   inferred
      model.effort                   provider_default       inferred
      model.thinking                 auto                   inferred
      model.thinking_history         keep                   inferred
      model.initial_output_tokens    NULL                   practice
      loop.kind                      react_min              inferred
      loop.max_tool_retries          3                      inferred
      tools.catalog                  bash_plus_atomic       inferred
      tools.output_tokens            2000                   tested
      context.strategy               clear_tool_outputs     inferred (set)
      context.restate_constraints    TRUE                   inferred
      verifier.kind                  tests                  inferred
      verifier.extra                                        inferred
      verifier.baseline              FALSE                  inferred
      repair.rounds                  3                      inferred
      repair.keep_best               TRUE                   inferred
      guards.near_budget_fraction    0.9                    practice
      guards.continue_truncated      TRUE                   inferred
      guards.max_continuations       2                      practice
      guards.empty_patch             TRUE                   practice
      safety.sandbox                 auto                   inferred
      safety.command_allowlist       FALSE                  inferred
      safety.network                 FALSE                  inferred
      safety.unattended              FALSE                  inferred
      safety.mask_secrets            TRUE                   inferred
      safety.secret_guard            TRUE                   inferred
      safety.apply_patch             FALSE                  practice
      objective.goal                 quality                inferred
      controller.mode                off                    inferred
      oversight.on_underspecified    none                   inferred
      oversight.self_confidence      FALSE                  inferred
      instructions.files             AGENTS.md, CLAUDE.md   inferred
      knowledge.sources                                     inferred
      scratch.file                   NULL                   inferred
      instructions.precedence        none                   inferred
      params.model_may_set           FALSE                  inferred
    Settings that are guesses, to calibrate:
      loop.trace_save                throttled              guess
      loop.auto_resume               0                      guess
      tools.omit                                            guess
      tools.extra                                           guess
      tools.test_filter              FALSE                  guess
      tools.view_unchanged           FALSE                  guess
      tools.feedback_tokens          500                    guess
      tools.search_max_hits          100                    guess
      tools.timeout_s                300                    guess
      context.trigger_fraction       0.7                    guess
      context.max_tokens             240000                 guess
      context.keep_fraction          0.5                    guess
      context.keep_recent            4                      guess
      context.keep_steps             0                      guess
      context.summary_max_tokens     NULL                   guess
      context.summary_effort         provider_default       guess
      context.restate_task           TRUE                   guess
      prompts.set                    2026-12.2              guess
      repair.policy                  fixed                  guess
      repair.patience                0                      guess
      repair.proposals               FALSE                  guess
      repair.strategy                continue               guess
      repair.best_by                 passed                 guess
      guards.repeat_threshold        3                      guess
      budget.max_steps               100                    guess
      budget.max_usd                 3                      guess
      budget.max_wall_clock_s        1800                   guess
      budget.max_calls               120                    guess
      budget.max_tokens              2000000                guess
      transport.max_retries          NULL                   guess
      transport.timeout_s            NULL                   guess
      transport.cache_ttl            client                 guess
      transport.cache_marks          client                 guess
      safety.sandbox_image           NULL                   guess
      safety.sandbox_memory          4                      guess
      safety.sandbox_cpus            Inf                    guess
      safety.allowlist_only                                 guess
      safety.new_tests               FALSE                  guess
      safety.ignored_files           include                guess
      safety.data_framing            FALSE                  guess
      safety.max_denials             5                      guess
      objective.max_quality_loss     0.02                   guess
      controller.rules                                      guess
      knowledge.max_tokens           4000                   guess
      improve.mode                   off                    guess
      improve.propose_tools          FALSE                  guess
      instructions.max_tokens        4000                   guess
      params.model_bounds                                   guess
    ```

3.  #### run `ag_run()`

    Run a coding task

    ag_run() runs a task to one terminal state: it prepares a sandbox
    from the task's commit, offers the model the tools, passes every
    tool call through the policy, runs the tests when the model finishes
    and sends the failures back for repair, and stops at the first cap
    reached.

    [Help page of
    ag_run()](https://elkronos.github.io/harnessr/reference/ag_run.md)
    [“The run in this guide” in How the coding agent
    works](https://elkronos.github.io/harnessr/articles/agent-internals.html#the-run-in-this-guide)

    Arguments of `ag_run()`

    | Argument | Default | What it is |
    |----|----|----|
    | `task` |  | An ag_task(). |
    | `client` |  | A client that returns tool calls without running them, such as hr_client(model = "claude-sonnet-5-5", api = "messages") for Claude (it caches the repeated conversation) or hr_client(api = "chat"), or for offline runs hr_script_client() or hr_mock_client(). |
    | `config` | `hr_config("laptop")` | A run configuration from hr_config(). |
    | `model` | `NULL` | The model to ask; the configuration's model.actor, or the client's, when NULL. |
    | `run_dir` | `NULL` | The run folder, new or empty. Required: a run writes its record there and nowhere else, and harnessr never deletes it. A folder under tempdir() is lost when R closes. |
    | `sandbox` | `NULL` | The sandbox kind; the configuration's safety.sandbox when NULL, where "auto" is "container" for a real model and "copy" for an offline client. |
    | `approve` | `NULL` | A function of (call, reason) that asks a person about a call the policy wants approved, for runs that are not automated. It returns TRUE to approve. |
    | `keep_sandbox` | `FALSE` | Whether to keep the sandbox's folder after the run. |
    | `allow_uncapped` | `FALSE` | Whether a run with a real model may run with its dollar cap switched off (budget.max_usd = Inf), or on a model with no registered price, whose cost the dollar cap cannot hold: the run's own, the one that writes its summaries (model.summarizer) or the reviewer's of approve_rules. |
    | `...` |  | Passed to the sandbox, such as image for "container". |
    | `approve_rules` | `NULL` | NULL (the default), or the exact commands you approve in advance, from ag_approve_rules(). |
    | `deliver` | `c("patch", "branch")` | How a passed run hands its change over. "patch" (the default) leaves it in the run folder. "branch" also makes a new local branch, harnessr/\<run id\>, with one commit on the commit the run started from, by the committer harnessr. |

    Arguments {.table .build-table}

    Parts you can add or replace

    - tool (11)

      [“A read-only tool for the coding agent” in Extending
      harnessr](https://elkronos.github.io/harnessr/articles/extending.html#tool)

      - `bash` Runs a shell command in the workspace.
      - `create` Writes a new file.
      - `edit` Replaces one exact string in a file.
      - `read_document` Read lines of one documentation file of the
        repository.
      - `read_knowledge` Reads a file of the reference material a person
        provided, read-only.
      - `run_tests` Runs the task's tests.
      - `search` Searches the workspace's text files.
      - `search_docs` Word search over the repository's documentation
        files.
      - `search_knowledge` Searches the reference material a person
        provided, read-only.
      - `set_parameter` Changes a setting the model may set, within the
        bounds a person gave.
      - `view` Shows a file's lines, or a folder's entries.

    - verifier (3)

      [“A verifier” in Extending
      harnessr](https://elkronos.github.io/harnessr/articles/extending.html#verifier)

      - `entailment` A model reads whether a passage supports a claim,
        backed by a verbatim quote. Advisory.
      - `quote` A quote appears in its source text.
      - `tests` A testthat run passes, with at least one expectation.

    - sandbox (2)

      [“Sandboxes and loops” in Extending
      harnessr](https://elkronos.github.io/harnessr/articles/extending.html#sandbox-loop)

      - `container` The workspace in a container with no network.
      - `copy` A fresh workspace from git archive, on this machine.

    - loop (1)

      [“Sandboxes and loops” in Extending
      harnessr](https://elkronos.github.io/harnessr/articles/extending.html#sandbox-loop)

      - `react_min` Tool calls until the model finishes, then the test
        gate and repair rounds.

4.  #### [Compare two versions of the agent](https://elkronos.github.io/harnessr/articles/experiments.html#agent-runner)

#### The code

``` downlit
run_agent <- function(client) {
  # This script makes `repo`, a small git repository with a test that fails.
  # Put the path of your own repository there. For a package, load it first:
  # test = c("Rscript", "-e", "testthat::test_local('.')").
  source(system.file("examples", "scripted-run.R", package = "harnessr"),
         local = TRUE)
  task <- ag_task(repo, "Make f() add one to its argument.",
                  test = "testthat", id = "add-one")
  settings <- hr_config("automated", context.strategy = "clear_tool_outputs")
  ag_run(task, client, settings, model = "mock-model",
         run_dir = tempfile("run-"))
}
```

Each choice offered was run in this code.

#### Run it without a model

A stand-in plays the model, so this sends nothing. For a real model,
make `client` with
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
and put the model's id in place of `"mock-model"`: [“Running with a real
model” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#running-with-a-real-model).

```
# The same script defines scripted_model(), which views the file and edits it.
source(system.file("examples", "scripted-run.R", package = "harnessr"),
       local = TRUE)
result <- run_agent(scripted_model())
result$status
```

The result in this build, from the code as first shown:

``` build-output
[1] "passed"
```

#### Guides

- [“A run” in Coding agent: runs from task to
  patch](https://elkronos.github.io/harnessr/articles/agent.html#a-run)
- [Coding agent safety: policy, sandboxes and
  caps](https://elkronos.github.io/harnessr/articles/agent-safety.md)
- [“Running with a real model” in Coding agent: runs from task to
  patch](https://elkronos.github.io/harnessr/articles/agent.html#running-with-a-real-model)

[Close](#build)

### Compare two versions

1.  #### versions `hr_chain()`

    Run steps in order as one arm

    hr_chain() turns steps into an hr_arm() whose run passes the item to
    the first step, what that returns to the second, and so on, and
    returns what the last step returns.

    [Help page of
    hr_chain()](https://elkronos.github.io/harnessr/reference/hr_chain.md)
    [“Change one thing” in Your first harness: build it, change it, test
    it](https://elkronos.github.io/harnessr/articles/first-harness.html#change)

    Arguments of `hr_chain()`

    | Argument | Default | What it is |
    |----|----|----|
    | `...` |  | Steps, or a chain to derive from followed by steps and NULLs. |
    | `name` |  | The chain's name, one string, as an arm's name. |
    | `version` | `"0.0.1"` | The chain's version, one string. |

    Arguments {.table .build-table}

2.  #### examples `hr_reference()`

    A reference set to score arms against

    A reference holds the items a benchmark runs every arm on, the label
    each item is scored against, the cluster it belongs to (the unit
    whose items share errors, such as a document or a task), and the
    split it is in.

    [Help page of
    hr_reference()](https://elkronos.github.io/harnessr/reference/hr_reference.md)
    [“References and splits” in Measuring and comparing
    configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#references-and-splits)

    Arguments of `hr_reference()`

    | Argument | Default | What it is |
    |----|----|----|
    | `items` |  | The items, one per element: a named list whose names are the item ids and whose elements are the payloads the arms are given (any R object: a question, a question with a file path, a record), a named character vector (names are ids, values payloads), or an unnamed character vector of ids, which are then their own payloads. |
    | `labels` |  | The label of each item, one per item: an atomic vector, or a list whose elements may hold several accepted answers. NA or a blank for an item with no label, which is scored NA. |
    | `cluster` |  | The cluster of each item, one per item, or one value for all. Taken as text. |
    | `split` | `c("dev", "exploratory", "calibration", "test", "final")` | The split of each item, one per item, or one value for all: "dev", "exploratory", "calibration", "test" or "final". Without split, every item goes in "dev". |
    | `inclusion_prob` | `1` | The probability each item was drawn into the reference, in (0, 1\]: one per item or one for all. |
    | `strata` | `NULL` | The sampling stratum of each item, or NULL. |
    | `coders` | `NULL` | The labels individual coders gave, one row per item and one column per coder (a matrix or data frame), or NULL. |

    Arguments {.table .build-table}

3.  #### score `hr_scorer()`

    A rule for scoring an arm's output

    A scorer is a function fn(item, output, label) that hr_benchmark()
    calls once per run of an arm on an item. item is the item's payload,
    output what the arm returned, and label the item's label from
    hr_reference().

    [Help page of
    hr_scorer()](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
    [“Arms and scorers” in Measuring and comparing
    configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#arms-and-scorers)

    Arguments of `hr_scorer()`

    | Argument | Default | What it is |
    |----|----|----|
    | `fn` |  | A function of (item, output, label) returning the list above. |
    | `name` |  | The scorer's name, one string; it is recorded with the benchmark. |

    Arguments {.table .build-table}

4.  #### run `hr_benchmark()`

    Run arms against a reference

    Runs every arm on every item of the chosen split(s) of reference,
    runs times, scores each output with scorer, and returns one row per
    cluster x item x arm x run. Rows are ordered that way, and the runs
    are made in the same order.

    [Help page of
    hr_benchmark()](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
    [“Running a benchmark” in Measuring and comparing
    configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#running-a-benchmark)

    Arguments of `hr_benchmark()`

    | Argument | Default | What it is |
    |----|----|----|
    | `arms` |  | An hr_arm() or a list of them, with unique names. |
    | `reference` |  | An hr_reference(). |
    | `runs` | `5` | The number of times each arm runs on each item: a whole number, at least 1. Use 5 or more; fewer warns. |
    | `client` |  | The client passed to the arms in ctx\$client, or NULL for arms that call no model. |
    | `scorer` | [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | An hr_scorer(); hr_scorer_exact() by default. |
    | `split` | `"test"` | The split or splits of the reference to run on. |
    | `governor` | `NULL` | An hr_governor() the whole benchmark is held to, or NULL to take the limits from hr_options(). |
    | `seed` | `1` | The seed of the arms' private random stream, one number in the range set.seed() takes: at most .Machine\$integer.max either side of 0. |

    Arguments {.table .build-table}

5.  #### report `hr_report()`

    Report a benchmark with intervals

    Turns the scored rows of an hr_benchmark() into accuracy with
    intervals that respect clustering, paired differences between arms,
    stability across runs, pass^k, cost, the cost-accuracy frontier,
    failure counts and variance components.

    [Help page of
    hr_report()](https://elkronos.github.io/harnessr/reference/hr_report.md)
    [“Reading the report” in Measuring and comparing
    configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#reading-the-report)

    Arguments of `hr_report()`

    | Argument | Default | What it is |
    |----|----|----|
    | `bench` |  | An hr_benchmark() result, or a data frame with at least the columns cluster, item, arm, run and correct. |
    | `contrasts` | `NULL` | Pairs of arms to compare: a two-column character matrix of arm names, each row giving first minus second. NULL compares every pair, in benchmark order. |
    | `B` | `2000` | Number of cluster bootstrap resamples, at least 100. |
    | `conf` | `0.95` | Confidence level of every interval. |
    | `k` | `c(1, 3, 5)` | The values of k for pass^k. |
    | `seed` | `1` | Seed of the private random stream the resamples are drawn from; the caller's random state is left as it was. |
    | `method` | `c("auto", "bootstrap", "cluster_t", "bayes", "exact")` | "auto", "bootstrap", "cluster_t", "bayes" or "exact", as above. |
    | `confirmatory` | `FALSE` | TRUE for a confirmatory report, which raises the default B to 5000 and refuses dev-split rows. Left unset, it is TRUE when registration holds a confirmatory contrast. |
    | `registration` | `NULL` | An hr_register_contrasts() result for the reference this benchmark scored, or NULL. |
    | `auto_bootstrap_at` | `c(items = 300, clusters = 30)` | Under method = "auto", the size at which the report switches from the cluster-robust t interval to the studentised cluster bootstrap: c(items = , clusters = ), both reached. |
    | `min_runs` | `5L` | The fewest runs for which the report gives intervals; below it the report is descriptive only. A whole number, 2 or more; default 5, untested: no simulation backs that number. |
    | `budget_stops` | `c("withhold", "drop_items", "count_wrong")` | What the registered non-inferiority test does when a reportable run of an arm the registration names ended in a budget stop: "withhold" (the default, the test is not run), "drop_items" (it runs on the items none of those arms was stopped on, and only when the stops look like the budget running out) or "count_wrong" (the stops count as wrong, as elsewhere in the report). |
    | `registered_items` | `c("require", "note")` | What a report with a registration does when the table does not hold the items the registration was made for: "require" (the default) refuses it with hr_registration_mismatch, "note" reports it and says so in a note. |

    Arguments {.table .build-table}

#### The code

```
compare_versions <- function(client) {
  version <- function(name, wording) {
    ask <- hr_step("ask", function(input, ctx) {
      res <- hr_call(ctx$client, paste(wording, "Message:", input),
                     trace = ctx$trace)
      if (!res$ok) stop(res$error)
      res$text
    })
    hr_chain(ask, name = name)
  }
  question <- "Which team answers this: delivery, billing or technical?"
  arms <- list(version("plain", question),
               version("one-word", paste(question, "Answer in one word.")))

  messages <- c(m1 = "Hello, my parcel has not come.",
                m2 = "The courier left a card and no parcel.",
                m3 = "Hello, I was charged twice.",
                m4 = "Please send me the invoice for May.",
                m5 = "Hello, the app closes when I open it.",
                m6 = "I cannot log in.")
  examples <- hr_reference(as.list(messages),
                           labels = rep(c("delivery", "billing", "technical"),
                                        each = 2),
                           cluster = names(messages), split = "test")
  right_team <- hr_scorer(function(item, output, label) {
    list(correct = identical(output, label), outcome = output, failure_kind = NA)
  }, name = "right_team")
  hr_benchmark(arms, examples, runs = 5, client = client, scorer = right_team,
               governor = hr_governor(max_calls = 100, max_cost_usd = 1))
}
```

#### Run it without a model

A stand-in plays the model, so this sends nothing. For a real model,
make `client` with
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
[“Connecting to a model” in Get started with
harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html#connecting-to-a-model).

```
client <- hr_mock_client(function(messages, params) {
  prompt <- messages[[length(messages)]]$content
  team <- if (grepl("parcel", prompt)) "delivery"
          else if (grepl("charged|invoice", prompt)) "billing"
          else "technical"
  if (grepl("Hello", prompt) && !grepl("one word", prompt)) {
    paste("This is a question for the", team, "team.")
  } else team
})
bench <- compare_versions(client)
report <- hr_report(bench)
report$contrasts[, c("arm1", "arm2", "estimate", "lower", "upper")]
```

The result in this build, from the code as first shown:

``` build-output
   arm1     arm2 estimate lower      upper
1 plain one-word     -0.5    -1 0.07479957
```

#### Guides

- [“Compare the two versions” in Your first harness: build it, change
  it, test
  it](https://elkronos.github.io/harnessr/articles/first-harness.html#compare)
- [“Planning the size” in Measuring and comparing
  configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#planning)
- [“Running an experiment” in Experiments, calibration and
  proposals](https://elkronos.github.io/harnessr/articles/experiments.html#run)

## The functions of each layer

This part shows the main functions of each layer, in the order a piece
of work meets them. Choose a function to see what it does, its arguments
with their defaults, and links to its help page and to the guide section
that explains it. It is not every function: the [reference
index](https://elkronos.github.io/harnessr/reference/index.md) lists all
of them by what they do, and [All
articles](https://elkronos.github.io/harnessr/articles/articles.md) says
what each guide covers.

## Core

### Call a model

- [`hr_call()`](#fn-hr_call)
- [`hr_client()`](#fn-hr_client)
- [`hr_mock_client()`](#fn-hr_mock_client)
- [`hr_schema()`](#fn-hr_schema)
- [`hr_tool_loop()`](#fn-hr_tool_loop)

### Limit and pay once

- [`hr_governor()`](#fn-hr_governor)
- [`hr_options()`](#fn-hr_options)
- [`hr_watch()`](#fn-hr_watch)
- [`hr_cache_client()`](#fn-hr_cache_client)
- [`hr_replay_client()`](#fn-hr_replay_client)

### Models and context

- [`hr_register_model()`](#fn-hr_register_model)
- [`hr_estimate_cost()`](#fn-hr_estimate_cost)
- [`hr_count_tokens()`](#fn-hr_count_tokens)
- [`hr_budget()`](#fn-hr_budget)
- [`hr_context_fit()`](#fn-hr_context_fit)
- [`hr_context_apply()`](#fn-hr_context_apply)

### Record a run

- [`hr_trace()`](#fn-hr_trace)
- [`hr_trace_save()`](#fn-hr_trace_save)
- [`hr_store()`](#fn-hr_store)

### Read a run back

- [`hr_trace_events()`](#fn-hr_trace_events)
- [`hr_decisions()`](#fn-hr_decisions)
- [`hr_trace_html()`](#fn-hr_trace_html)
- [`hr_trace_cost()`](#fn-hr_trace_cost)
- [`hr_module_indicators()`](#fn-hr_module_indicators)
- [`hr_context_replay()`](#fn-hr_context_replay)

### Compose and configure

- [`hr_step()`](#fn-hr_step)
- [`hr_chain()`](#fn-hr_chain)
- [`hr_flow()`](#fn-hr_flow)
- [`hr_config()`](#fn-hr_config)
- [`hr_register()`](#fn-hr_register)

### Measure and compare

- [`hr_benchmark()`](#fn-hr_benchmark)
- [`hr_report()`](#fn-hr_report)
- [`hr_experiment()`](#fn-hr_experiment)
- [`hr_judge()`](#fn-hr_judge)
- [`hr_gate()`](#fn-hr_gate)

[See all 214 `hr_` functions, by what they
do](https://elkronos.github.io/harnessr/reference/index.html#core)

## Documents

### Ask a question

- [`answer_document()`](#fn-answer_document)
- [`gr_recipe()`](#fn-gr_recipe)

### Ingest

- [`gr_ingest()`](#fn-gr_ingest)
- [`gr_clean()`](#fn-gr_clean)
- [`gr_inventory()`](#fn-gr_inventory)

### Segment

- [`gr_segment()`](#fn-gr_segment)
- [`gr_chunk_stats()`](#fn-gr_chunk_stats)

### Read

- [`gr_read()`](#fn-gr_read)
- [`gr_readers()`](#fn-gr_readers)
- [`gr_verify_evidence()`](#fn-gr_verify_evidence)

### Review many documents

- [`gr_read_many()`](#fn-gr_read_many)
- [`gr_search()`](#fn-gr_search)
- [`gr_screen()`](#fn-gr_screen)
- [`gr_extract()`](#fn-gr_extract)
- [`gr_synthesise()`](#fn-gr_synthesise)
- [`gr_audit_report()`](#fn-gr_audit_report)

[See all 100 `gr_` functions, by what they
do](https://elkronos.github.io/harnessr/reference/index.html#documents)

## Coding agent

### Task and run

- [`ag_task()`](#fn-ag_task)
- [`ag_run()`](#fn-ag_run)
- [`ag_resume()`](#fn-ag_resume)
- [`ag_replay()`](#fn-ag_replay)
- [`ag_notes()`](#fn-ag_notes)

### Several agents

- [`ag_swarm()`](#fn-ag_swarm)
- [`ag_swarm_combine()`](#fn-ag_swarm_combine)
- [`ag_swarm_planner()`](#fn-ag_swarm_planner)
- [`ag_step()`](#fn-ag_step)
- [`ag_team()`](#fn-ag_team)
- [`ag_flow_design()`](#fn-ag_flow_design)

### Policy and sandbox

- [`ag_policy()`](#fn-ag_policy)
- [`ag_sandbox()`](#fn-ag_sandbox)
- [`ag_audit()`](#fn-ag_audit)
- [`ag_tool()`](#fn-ag_tool)

### Read a run back

- [`ag_result()`](#fn-ag_result)
- [`ag_report()`](#fn-ag_report)
- [`ag_diagnose()`](#fn-ag_diagnose)
- [`ag_trace_mine()`](#fn-ag_trace_mine)

### Compare settings

- [`ag_task_set()`](#fn-ag_task_set)
- [`ag_experiment_runner()`](#fn-ag_experiment_runner)
- [`ag_edits_arm()`](#fn-ag_edits_arm)
- [`ag_swarm_arm()`](#fn-ag_swarm_arm)
- [`ag_calibrate()`](#fn-ag_calibrate)

[See all 48 `ag_` functions, by what they
do](https://elkronos.github.io/harnessr/reference/index.html#coding-agent)

[Close](#map)

### `hr_call()`

Call a model

Sends one request to a model and returns its reply. hr_call() checks the
request against the run's spending and call limits first. A paid API
bills each request sent.

[Help page](https://elkronos.github.io/harnessr/reference/hr_call.md)
[“A first call” in The core: calls, clients and
results](https://elkronos.github.io/harnessr/articles/core.html#a-first-call)

| Argument | Default | What it is |
|----|----|----|
| `client` |  | A gr_client. |
| `messages` |  | A list of list(role=, content=) items, or a single string, which is wrapped as one user message. role may be "system", "developer", "user" or "assistant". |
| `model` | `NULL` | Overrides the client default. |
| `max_output` | `NULL` | Maximum completion tokens. Clamped to the model's limit and to what the context window leaves after the prompt. |
| `temperature` | `NULL` | Sampling temperature, or NULL (the default) for hr_options("temperature"). hr_call() drops it for a model registered with supports_temperature = FALSE (see hr_register_model() and hr_model_info()): that flag alone decides, so a reasoning model registered with supports_temperature = TRUE is sent the temperature. |
| `schema` | `NULL` | Optional JSON Schema (as a list) requesting structured output. |
| `schema_name` | `"result"` | Name for the schema. |
| `trace` | `NULL` | Optional gr_trace to record this call into. The limits of a run (max_calls, max_cost_usd and the others, see hr_governor()) are counted over the calls of one trace. |
| `label` | `"call"` | Short label for the trace entry. |
| `...` |  | Extra top-level body fields, each given once. |
| `effort` | `NULL` | Reasoning effort for this call, or NULL (the default) to send none. One string, or a character vector named by label prefix, resolved against label as gr_read_spec() describes. |
| `draw_index` | `0L` | Which draw of a sampled request this is: 0 (the default) for an ordinary call, or 1, 2, ... for repeated draws of the same request. |
| `closing` | `FALSE` | TRUE for a run's closing request, such as the final answer after rounds of reading, which may spend the calls and dollars a governor holds back with reserve_calls and reserve_usd (see hr_governor()). |
| `tools` | `NULL` | Tools the model may ask to call: a list of hr_tool() definitions, or one. NULL (the default) offers none, and the request and its keys are what they were before tools existed. |

Arguments {.table .map-args}

[Close](#map)

### `hr_client()`

Construct a model client

Each client is a value you pass to hr_call(), so a Shiny app can serve
two users with two keys in one R process. Sys.setenv(OPENAI_API_KEY =
...) sets the key for the whole process, so one user's requests would be
billed to the other user's key.

[Help page](https://elkronos.github.io/harnessr/reference/hr_client.md)
[“Clients” in The core: calls, clients and
results](https://elkronos.github.io/harnessr/articles/core.html#clients)

| Argument | Default | What it is |
|----|----|----|
| `model` | `NULL` | Default chat model id. Left out, it is the model option, which starts as an OpenAI model: with api = "messages" name a Claude model here or in each call. |
| `api` | `NULL` | "responses" (default), "chat", or "messages" for Anthropic's Messages API (see the section below). |
| `api_key` | `NULL` | Optional key; resolved lazily at call time if omitted. |
| `base_url` | `NULL` | API base, for proxies and compatible endpoints. |
| `embedding_model` | `NULL` | Default embedding model id. |
| `max_retries` | `NULL` | How many times to try a transient failure again (0 to 10), and the base of the pause between tries in seconds (0 to 60). |
| `retry_pause_base` | `NULL` | How many times to try a transient failure again (0 to 10), and the base of the pause between tries in seconds (0 to 60). |
| `timeout` | `NULL` | Seconds one request may take, 1 to 3600. NULL takes hr_options("request_timeout"), 120 unless you changed it. A value outside the range is moved to its nearest end without a warning. |
| `extra_body` | [`list()`](https://rdrr.io/r/base/list.html) | Named list merged into every request body: an object is merged field by field, the entries of an array (such as tools) are added after those the request already has, and any other value replaces the one there. |
| `headers` | `NULL` | Named character vector of extra HTTP headers, for endpoints that do not authenticate with a bearer token. Defaults to the api_headers option. |
| `prompt_cache` | `c("5m", "1h", "none")` | For api = "messages": how long the provider keeps the prompt cache, "5m" (default), "1h", or "none" to mark nothing. Ignored by the other APIs, whose providers cache without being asked. |
| `cache_marks` | `c("both", "prefix")` | For api = "messages": "both" (default) asks the cache to hold the tools and system prompt and the conversation so far; "prefix" the tools and system prompt alone, for requests whose conversation does not come back. |

Arguments {.table .map-args}

[Close](#map)

### `hr_mock_client()`

A deterministic offline client for tests, demos and dry runs

handler receives (messages, params) and returns either a string or a
gr_result. Every call is recorded in \$calls(), so a test can assert on
the exact prompts a strategy produced and show that two reading
strategies differ.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
[“Clients” in The core: calls, clients and
results](https://elkronos.github.io/harnessr/articles/core.html#clients)

| Argument | Default | What it is |
|----|----|----|
| `handler` | `NULL` | A fixed reply string, or a function of (messages, params) returning a string or a gr_result. |
| `embed_handler` | `NULL` | Function of (texts, params) returning a numeric matrix with one row per input. |
| `mode` | `NULL` | NULL (the default) for replies as the handler gives them, or one of "bad_json", "refuse", "at_cap" and "overflow", or a vector of HTTP status codes such as c(429, 500, 200). See Details. |

Arguments {.table .map-args}

[Close](#map)

### `hr_schema()`

Collect parameters into a schema

Collect parameters into a schema

[Help page](https://elkronos.github.io/harnessr/reference/hr_schema.md)
[“Parameter schemas” in Extending
harnessr](https://elkronos.github.io/harnessr/articles/extending.html#parameter-schemas)

| Argument | Default | What it is |
|----|----|----|
| `...` |  | hr_param() objects. Their order is the order hr_validate() resolves them in, so a bound that depends on another parameter comes after it. |

Arguments {.table .map-args}

[Close](#map)

### `hr_tool_loop()`

Let a model call read-only tools until it answers

hr_tool_loop() sends messages with the tools offered, runs each tool
call the reply asks for, adds the results to the conversation and asks
again, until the model replies without a tool call or a cap is reached.
It is the small loop a reader or a check needs; the coding agent has its
own, with a sandbox and a policy.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
[“Tool calls” in The core: calls, clients and
results](https://elkronos.github.io/harnessr/articles/core.html#tools)

| Argument | Default | What it is |
|----|----|----|
| `client` |  | A client. |
| `messages` |  | The conversation to start from: a list of messages with role and content. |
| `tools` |  | A list of tools from hr_tool_fn(), or one tool. |
| `model` | `NULL` | The model, or NULL for the client's. |
| `max_steps` | `8L` | The most model requests the loop makes. |
| `max_usd` | `0.5` | The most the loop may spend, in US dollars. It holds only for a model with a registered price. The built-in models have none, so set the prices with hr_register_model() first. |
| `max_tokens` | `2e+05` | The most tokens, prompt and reply, the loop may use. |
| `max_output` | `NULL` | The output cap of each request, or NULL for the default. The dollar and token caps count every request at this cap before it is sent, so set it, for example to 2000. |
| `max_result_chars` | `8000L` | The longest tool result handed back to the model. |
| `trace` | `NULL` | A gr_trace to record into, or NULL for a new one. |
| `label` | `"tool_loop"` | The label of the requests; each is \<label\>.\<step\>. |
| `effort` | `NULL` | Reasoning effort for every request of the loop, or NULL (the default) to send none; the same values as effort in hr_call(), including a map named by label prefix, which matches \<label\>.\<step\>. |
| `temperature` | `NULL` | The sampling temperature of every request of the loop, or NULL (the default) for the session's, as in hr_call(), which also drops it for a model that takes none. |
| `continue_cut` | `FALSE` | Whether to ask once for the rest of a reply that was cut off at the output cap, and return the two joined. |

Arguments {.table .map-args}

[Close](#map)

### `hr_governor()`

Limits on what a run may send

A governor holds the limits that every request a run makes is checked
against before it is sent: how many calls the run may make, what it may
spend, the largest output cap one request may carry, and which models it
may call. hr_call(), and every reader, judge, adjudication, segmenter
and embeddings request in the package, goes through the same check, so a
limit holds whether or not the code that makes the call looks at it.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_governor.md)
[“Limits” in Limits, caching and
replay](https://elkronos.github.io/harnessr/articles/runs.html#limits)

| Argument | Default | What it is |
|----|----|----|
| `max_calls` | `hr_options("max_calls")` | Most requests the run may make, cache hits and embeddings requests included. NULL or Inf for no limit. |
| `max_cost_usd` | `hr_options("max_cost_usd")` | Most the run may spend, in USD. NULL or Inf for no limit. |
| `max_tokens_total` | `hr_options("max_tokens_total")` | Most tokens the run may use, prompts, replies and embedded text together. NULL or Inf for no limit. |
| `max_output_tokens` | `hr_options("max_output_tokens")` | Largest output cap one request may be sent with. A request with a larger cap is refused, not cut down. NULL or Inf for no limit. |
| `allowed_models` | `hr_options("allowed_models")` | Character vector of the model ids the run may call (chat and embedding models alike), or NULL for any. |
| `allow_unpriced` | `hr_options("allow_unpriced")` | TRUE to send requests to models with no registered price under a spending limit, with a warning once per model per session; FALSE to refuse them. |
| `reserve_calls` | `hr_options("reserve_calls")` | Calls held back from max_calls for closing requests, a whole number of 0 or more, at most max_calls. 0 holds none back. |
| `reserve_usd` | `hr_options("reserve_usd")` | Dollars held back from max_cost_usd for closing requests, 0 or more, at most max_cost_usd. 0 holds none back. |
| `max_steps` | `NULL` | Loop steps the run may take, a whole number of 1 or more, counted by hr_governor_tick(); NULL or Inf for no limit. |
| `max_wall_clock_s` | `NULL` | Seconds the run may last from the start of its trace. Use a positive number, or NULL or Inf for no limit. The governor checks each request and loop step. |

Arguments {.table .map-args}

[Close](#map)

### `hr_options()`

Get or set package options

hr_options() with no arguments returns the full option list. Called with
a single string it returns that option. Called with name = value pairs
it sets them and invisibly returns the previous values, so it composes
with on.exit().

[Help page](https://elkronos.github.io/harnessr/reference/hr_options.md)
[“Limits” in Limits, caching and
replay](https://elkronos.github.io/harnessr/articles/runs.html#limits)

| Argument | Default | What it is |
|----|----|----|
| `...` |  | Nothing, a single option name, name = value pairs, or a named list (the form hr_options() itself returns, so a saved value can be restored directly). |

Arguments {.table .map-args}

[Close](#map)

### `hr_watch()`

Follow a run while it goes on

hr_watch() runs expr, any harnessr call, and reports its progress as it
happens: each request as it is sent and answered, each tool call, each
question put to an approver, and what has been spent so far.

[Help page](https://elkronos.github.io/harnessr/reference/hr_watch.md)
[“Following and stopping a run” in Limits, caching and
replay](https://elkronos.github.io/harnessr/articles/runs.html#watch)

| Argument | Default | What it is |
|----|----|----|
| `expr` |  | The code to run, such as a call to gr_read_many() or ag_run(). |
| `listener` | `NULL` | NULL, or a function of one argument, the event. |
| `dir` | `NULL` | NULL, or a folder, created if needed. Events are added to progress.jsonl in it. |

Arguments {.table .map-args}

[Close](#map)

### `hr_cache_client()`

Attach a cache to a client

Returns the same client with the cache attached, so a cached mock client
is still a mock client and \$calls() still records only the calls that
were issued, which is how you check that the cache is working.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_cache_client.md)
[“Paying once” in Limits, caching and
replay](https://elkronos.github.io/harnessr/articles/runs.html#paying-once)

| Argument | Default | What it is |
|----|----|----|
| `client` |  | An hr_client() or hr_mock_client(). |
| `cache` | [`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md) | An hr_cache(). Pass NULL to detach. |

Arguments {.table .map-args}

[Close](#map)

### `hr_replay_client()`

A client that answers from a recorded run

Replays the responses in a trace instead of calling a model. Give it the
trace from a run and the same document and question, and you get that
run back (same answers, same evidence, same merge decisions) with no API
key, no network and no spend.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
[“Replaying a run” in Limits, caching and
replay](https://elkronos.github.io/harnessr/articles/runs.html#replaying-a-run)

| Argument | Default | What it is |
|----|----|----|
| `source` |  | A gr_trace; a path to a file written by hr_trace_save(); the JSON text as_json() writes for a trace or for an answer (whose trace is used); or an already-parsed list in that shape. |
| `strict` | `TRUE` | If TRUE (default), a prompt with no recorded response raises a gr_replay_miss error. |
| `on_exhausted` | `c("error", "flag")` | What a call does when the recording holds fewer replies to its request than the replay has asked for. "error" (the default) raises an hr_replay_exhausted error: the replay is making more calls than the run it reproduces did. "flag" returns the last recorded reply again and counts it in \$stats()\$repeats, which is what every replay did before this argument existed. |

Arguments {.table .map-args}

[Close](#map)

### `hr_register_model()`

Register a model, or set the prices of a known one

Use this to add a model the registry does not know, to correct a
built-in entry, or to give a model its prices. harnessr ships each
built-in model's limits but no prices, because providers change prices
more often than the package is released: cost estimates and the
max_cost_usd limit use the prices you set here or with hr_load_models().

[Help
page](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
[“Adding a model or changing one” in Models, prices and
tokens](https://elkronos.github.io/harnessr/articles/models.html#adding-a-model-or-changing-one)

| Argument | Default | What it is |
|----|----|----|
| `id` |  | Model id string, exactly as the API expects it. |
| `context_window` |  | Total context window in tokens. Leave it out to keep the current entry's. |
| `max_output` |  | Maximum tokens the model will emit in one response. Leave it out to keep the current entry's. |
| `input_usd` | `NA_real_` | Price in US dollars per million tokens for cost estimates and the max_cost_usd limit. Give one finite number of zero or more for each price, including cache rates. Use NA for an unknown price. |
| `output_usd` | `NA_real_` | Price in US dollars per million tokens for cost estimates and the max_cost_usd limit. Give one finite number of zero or more for each price, including cache rates. Use NA for an unknown price. |
| `reasoning` | `FALSE` | Whether this is a reasoning model. |
| `supports_temperature` | `TRUE` | Whether the API accepts temperature for this model. |
| `kind` | `c("chat", "embedding")` | "chat" or "embedding". |
| `dimensions` | `NA_integer_` | Embedding dimensionality, for kind = "embedding". |
| `cached_input_usd` | `NA_real_` | Price per 1M input tokens the provider served from its prompt cache, where that is billed at its own rate. NA (the default) prices them as other input tokens, which never undercounts. |
| `cache_write_usd` | `NA_real_` | Price per 1M input tokens the provider wrote to its prompt cache, where writing is billed at its own rate (Anthropic bills a five-minute write at 1.25 times the input price). |
| `effective_window` | `NA_integer_` | The length in tokens up to which the model was measured to use its context well, as hr_probe_window() measures it; NA (the default) when not measured. At most context_window. |
| `family` | `NA_character_` | The model's family, a lower-case name such as "openai" or "anthropic": models from one developer share one. |
| `effort_levels` | `NA_character_` | The reasoning efforts the model accepts, such as c("low", "medium", "high"). |
| `thinking_off` | `NA_character_` | How the model turns thinking off, for model.thinking = "off" in hr_config() on the Messages API: "disabled" sends thinking = {type: "disabled"}, "between_tools" sends that type, and "none" means the model cannot turn thinking off, so a run asking it to stops before its first request. |

Arguments {.table .map-args}

[Close](#map)

### `hr_estimate_cost()`

Estimate the USD cost of a set of calls

Estimate the USD cost of a set of calls

[Help
page](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
[“Reading a cost estimate: hr_estimate_cost()” in Models, prices and
tokens](https://elkronos.github.io/harnessr/articles/models.html#what-a-cost-estimate-says-hr_estimate_cost)

| Argument | Default | What it is |
|----|----|----|
| `model` |  | Model id. |
| `input_tokens` |  | Token counts (scalars or vectors; vectors are summed). |
| `output_tokens` | `0` | Token counts (scalars or vectors; vectors are summed). |
| `cached_input_tokens` | `0` | How many of input_tokens the provider served from its prompt cache. They are priced at the model's cached_input_usd when it has one, and as other input tokens when it does not. |
| `detail` | `FALSE` | FALSE (the default) for the figure alone; TRUE for a data frame that also says where the prices came from. |
| `cache_write_tokens` | `0` | How many of input_tokens the provider wrote to its prompt cache. They are priced at the model's cache_write_usd when it has one, and at 1.25 times its input_usd when it does not. |

Arguments {.table .map-args}

[Close](#map)

### `hr_count_tokens()`

Count tokens in text

Vectorised over text. Always returns a non-negative integer vector of
the same length; blank and NA entries count as 0.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
[“Counting tokens” in Models, prices and
tokens](https://elkronos.github.io/harnessr/articles/models.html#counting-tokens)

| Argument | Default | What it is |
|----|----|----|
| `text` |  | Character vector. |
| `model` | `NULL` | Optional model id; used only by tokenizers that are encoding-specific (e.g. "tiktoken"). |

Arguments {.table .map-args}

[Close](#map)

### `hr_budget()`

Compute a usable input-token budget for one model call

Every harnessr function that builds a prompt takes its input budget from
hr_budget().

[Help page](https://elkronos.github.io/harnessr/reference/hr_budget.md)
[“How much room a prompt has: hr_budget()” in Context: budgets, fitting
and
cutting](https://elkronos.github.io/harnessr/articles/context.html#how-much-room-a-prompt-has-hr_budget)

| Argument | Default | What it is |
|----|----|----|
| `model` | `NULL` | Model id. |
| `reserve_output` | `NULL` | Tokens to reserve for the completion. An explicit value is clamped to the model's max_output. |
| `overhead` | `0` | Tokens that system prompts, question text and message framing take, outside the document text. |
| `safety_margin` | `NULL` | Fraction of the context window left unused to absorb tokenizer error. Defaults to the safety_margin option; clamped to \[0, 0.5\]. |

Arguments {.table .map-args}

[Close](#map)

### `hr_context_fit()`

Fit named pieces of text into a token budget

hr_context_fit() cuts the pieces under policy (hr_context_policy()) when
together they are longer than budget tokens: pinned pieces are never
cut; the pieces in cut_order are cut first, in order, and then the
others, the last piece first.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
[“Fitting pieces into a budget: hr_context_fit()” in Context: budgets,
fitting and
cutting](https://elkronos.github.io/harnessr/articles/context.html#fitting-pieces-into-a-budget-hr_context_fit)

| Argument | Default | What it is |
|----|----|----|
| `pieces` |  | A named character vector (or a named list of single strings), in the order the request carries them. |
| `budget` |  | The most tokens the pieces may hold together. |
| `policy` | [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md) | An hr_context_policy(). |
| `scores` | `NULL` | For pieces cut with keep = "scored": a list of score vectors named by piece. A piece without scores is cut with "head". |
| `trace` | `NULL` | Optional gr_trace. |
| `where` | `"context"` | The packer's name, the start of each cut's where. |
| `titles` | `NULL` | For overflow = "stubs": a character vector of titles named by piece, written after each stub's name. A piece without a title is listed by name alone. |

Arguments {.table .map-args}

[Close](#map)

### `hr_context_apply()`

Apply a context strategy to the messages of a request

hr_context_apply() runs a registered context strategy on a list of
messages and returns what the next request should carry. The messages
given are not changed; keep the full history and apply the strategy
again before each request.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
[“Context strategies” in Context: budgets, fitting and
cutting](https://elkronos.github.io/harnessr/articles/context.html#strategies)

| Argument | Default | What it is |
|----|----|----|
| `strategy` |  | The name of a registered context strategy. |
| `messages` |  | A list of messages, as hr_call() takes them. A message may carry a source, one string naming where its text came from (such as "task" or "tool:bash"); it is kept here, never sent. |
| `budget` |  | The tokens a request may carry: the model's context window less its output cap. The trigger and keep shares are of this. |
| `trigger` | `0.7` | The share of budget past which the strategy acts. |
| `keep` | `0.5` | The share of budget it cuts down to. At most trigger. |
| `recent` | `4L` | The newest messages that are never cut. |
| `constraints` | `NULL` | An hr_constraints() object, or NULL. |
| `client` | `NULL` | A client, for strategies that ask a model to summarise. |
| `model` | `NULL` | The model whose tokenizer counts the messages. |
| `trace` | `NULL` | A trace the summary request, and a compaction event when the messages changed (see hr_trace_event()), are recorded in, or NULL. |
| `summary_model` | `NULL` | The model that writes a summary, or NULL for the client's own. |
| `summary_max_output` | `NULL` | NULL (the default) for the client's output cap, or the most tokens the summary request of "clear_then_summary" may write. A summary cut off at the cap is not used. |
| `test_tools` | `"run_tests"` | The names of the tools whose calls are test runs, for "state_snapshot". "run_tests" by default, the coding agent's tool. A name must match in full. character(0) for none. |
| `write_tools` | `c("edit", "create")` | The names of the tools that change the file their path argument names, for "state_snapshot": a call of one makes the earlier results on that file stale. c("edit", "create") by default, the coding agent's tools. character(0) for none. |
| `summary_effort` | `NULL` | The reasoning effort the summary request asks for, as hr_call() takes it, or NULL (the default) for none. |
| `summary_prompt` | `NULL` | The instructions of the summary request, or NULL (the default) for the ones that ship. |

Arguments {.table .map-args}

[Close](#map)

### `hr_trace()`

Create a run trace

A trace is the record of one run: every request with its prompt, reply,
tokens, cost and timing, every local step, and the typed events a
harness adds with hr_trace_event(). Pass one trace to every call of a
run; they all record into it.

[Help page](https://elkronos.github.io/harnessr/reference/hr_trace.md)
[“The trace” in The core: calls, clients and
results](https://elkronos.github.io/harnessr/articles/core.html#trace)

| Argument | Default | What it is |
|----|----|----|
| `run_id` | `NULL` | Optional identifier; generated when omitted. |
| `meta` | [`list()`](https://rdrr.io/r/base/list.html) | Named list of run-level metadata, each name given once. A whole number no double holds (a long 64-bit id) keeps every digit when the trace is saved, and a trace read back has it as text. |
| `system` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
| `owner` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
| `run_by` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
| `purpose` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
| `approved_by` | `NULL` | Who the run is for and who ran it: the system it belongs to, the person or team accountable for that system, the person who ran it, what it was for, and who approved it. Each is one string. |
| `governor` | `NULL` | An hr_governor() holding the limits every request recorded into this trace is checked against before it is sent, or NULL (the default) to read them from hr_options() at each check. |

Arguments {.table .map-args}

[Close](#map)

### `hr_trace_save()`

Save a trace to a file

Writes the trace as JSON, in the form as_json() produces, plus three
top-level fields as_json() leaves out. utc_offset is the recording
session's offset from UTC in seconds, which places a local step's at
time when the file is read back in another time zone (see
hr_trace_read()). effort_state, written only when an
hr_effort_escalate() policy sent a request on the trace, is the policy's
state at the end of the run, from which hr_effort_log() lists the raises
of a trace read back. effort_folded, written only when there are any,
holds the raises of the traces folded into this one.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
[“Trace files” in Saving and sharing
runs](https://elkronos.github.io/harnessr/articles/sharing.html#trace-files)

| Argument | Default | What it is        |
|----------|---------|-------------------|
| `trace`  |         | A gr_trace.       |
| `path`   |         | Destination file. |

Arguments {.table .map-args}

[Close](#map)

### `hr_store()`

Open or create a run store

A store is a directory of JSON files that keeps runs, benchmarks and the
records they are scored against, so you can list them, read them back
and replay them in a later session or on another machine. hr_store()
opens the store at path, creating it when it does not exist.

[Help page](https://elkronos.github.io/harnessr/reference/hr_store.md)
[“A run store” in Saving and sharing
runs](https://elkronos.github.io/harnessr/articles/sharing.html#store)

| Argument | Default | What it is |
|----|----|----|
| `path` |  | The store's directory. Required: there is no default place. |
| `content` | `c("full", "none")` | "full" to keep prompts and replies, or "none" to keep counts, tokens, times, models and costs without text (see the section on it below). |
| `mask` | `hr_options("mask_secrets")` | TRUE to mask key-shaped strings in what the store writes. Defaults to hr_options("mask_secrets"). |
| `holds` | `c("runs", "heldout")` | "runs" or "heldout": which side the store holds. |
| `create` | `TRUE` | TRUE to create the store when path holds none. |

Arguments {.table .map-args}

[Close](#map)

### `hr_trace_events()`

The events of a trace

Lists everything in a trace that is not a request: local steps, errors,
refusals and the budget stop, one row each, in the order they happened.
as.data.frame() on the trace lists the requests; the two tables together
cover the run.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
[“What did it do?” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#what-did-it-do)

| Argument | Default | What it is |
|----|----|----|
| `trace` |  | A gr_trace, from hr_trace() or hr_trace_read(), or anything hr_trace_read() accepts: the path of a file written by hr_trace_save(), the JSON text of a trace, a parsed trace, or an answer holding a trace. |

Arguments {.table .map-args}

[Close](#map)

### `hr_decisions()`

The decisions of a run

One row per choice the harness, a model or a person made during a run
and recorded on its trace, in the order they were made: decisions
written as such, and the typed events of hr_trace_event() that are
choices (a compaction, a guard that fired, a policy decision other than
allow, a stop file, a cap switched off, raised by a model's overlay or
not enforced because the model has no price, a safety setting loosened,
a setting a model changed, each setting a run started with, and a repair
round that kept the best attempt).

[Help
page](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
[“Which recipe did the reader use?” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#which-recipe-did-the-reader-use)

| Argument | Default | What it is  |
|----------|---------|-------------|
| `trace`  |         | A gr_trace. |

Arguments {.table .map-args}

[Close](#map)

### `hr_trace_html()`

Write traces as an HTML report

Writes one or more traces as one HTML file that opens in any browser,
with no JavaScript, no remote fonts, styles or images, and nothing to
install. Use it to look over a run or a benchmark, or to hand one to
someone who does not use R.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
[“The report and the timeline” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#the-report-and-the-timeline)

| Argument | Default | What it is |
|----|----|----|
| `x` |  | What to report. |
| `path` | `NULL` | The file to write. The default is a new file in tempdir(). |
| `text` | `c("none", "collapsed")` | What the report holds of the run's text. "none", the default, leaves out prompts, replies, raw local step details, the actor names (owner, run_by, approved_by), the cache_dir and api_base the run was configured with, the base_url each request was sent to, the host of either address and the folder of the source file; it keeps numbers, labels, models, errors, refusal reasons and notes. |
| `conversation` | `NULL` | NULL (the default), or an hr_conversation() to report as described in "Conversation" below. The report reads it and sends nothing. |
| `title` | `NULL` | The page's title and heading. The default is "harnessr trace \<run_id\>". |
| `timeline` | `FALSE` | FALSE (the default), or TRUE to add a timeline to each trace's section: a static drawing of the run's steps from left to right, with a bar for each request (taller for more tokens), a row of marks for each type of typed event recorded (tool calls, compaction, guards, run setup and repair rounds) and the cost so far as a line. |

Arguments {.table .map-args}

[Close](#map)

### `hr_trace_cost()`

The cost of a run, priced per step

hr_trace_cost() prices each step of a trace at that step's own model and
counts only the calls that went out. A call that an hr_cache() or an
hr_replay_client() answered cost nothing, however many tokens its prompt
held.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
[“What did it cost?” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#what-did-it-cost)

| Argument | Default | What it is  |
|----------|---------|-------------|
| `trace`  |         | A gr_trace. |

Arguments {.table .map-args}

[Close](#map)

### `hr_module_indicators()`

What each carded module did in a run

hr_module_indicators() reads a run's trace by the module cards (see
hr_card()): for every module with a card, how many of the events it
declares the run recorded, and where.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
[“What did each module change?” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#what-did-each-module-change)

| Argument | Default | What it is                                  |
|----------|---------|---------------------------------------------|
| `trace`  |         | A trace from hr_trace() or hr_trace_read(). |

Arguments {.table .map-args}

[Close](#map)

### `hr_context_replay()`

A recorded run's history under a context strategy

hr_context_replay() rebuilds, step by step, the history a recorded run
grew, and runs a context strategy over it as the agent loop does: at
each request the new messages are added to what the strategy kept at the
step before, the strategy is applied with hr_context_apply(), and when
it changes the messages, what it keeps is what that request and the
later ones grow from.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
[“Another context strategy, offline” in What a run
did](https://elkronos.github.io/harnessr/articles/observe.html#another-context-strategy-offline)

| Argument | Default | What it is |
|----|----|----|
| `trace` |  | A trace from hr_trace() or hr_trace_read() whose requests kept their prompts. |
| `strategy` |  | The name of a registered context strategy. |
| `budget` |  | The tokens a request may carry, as in hr_context_apply(). |
| `trigger` | `0.7` | The share of budget past which the strategy acts. |
| `constraints` | `NULL` | An hr_constraints() object, or NULL. |
| `task` | `NULL` | Accepted and not used yet. It is kept for strategies that restate the task. |
| `plant` | `NULL` | NULL, or a named character vector of strings to look for: at each step, whether each is in what the request would send. |
| `prices` | `NULL` | NULL, or prices as hr_cache_sim() takes them, to price the replayed requests under a prefix cache. |
| `client` | `NULL` | NULL, or a mock client for a strategy that writes summaries. |
| `labels` | `NULL` | NULL, or a regular expression: the requests to replay are those whose label matches it. ".\*" replays every request the trace recorded; "." replays every request that has a label, since a request recorded with no label, or an empty one, is matched as the empty string. |
| `...` |  | Passed to hr_context_apply(), such as keep or recent. |
| `cache_options` | [`list()`](https://rdrr.io/r/base/list.html) | Named list of hr_cache_sim() settings for priced replay. Choose ttl_s, min_prefix, breakpoints or tool_tokens. |
| `summary_output_tokens` | `NULL` | NULL (the default) to count the tokens of each reply the mock client gave to a request the strategy made, or one number of 0 or more: the output tokens to assume for each such request. |

Arguments {.table .map-args}

[Close](#map)

### `hr_step()`

A step of a run, with the settings it was built with

A step does one part of a run: it takes what the step before it returned
(the item, for the first step) and returns what the next step takes.
hr_chain() runs steps in order as one hr_arm(). gr_step() and
gr_step_retrieve() build the document steps (ingest, segment, retrieve,
read) with this function.

[Help page](https://elkronos.github.io/harnessr/reference/hr_step.md)
[“Steps” in Composing steps into
chains](https://elkronos.github.io/harnessr/articles/compose.html#steps)

| Argument | Default | What it is |
|----|----|----|
| `name` |  | The step's name: one non-blank string. hr_chain() uses it when the step is given without a name. |
| `fn` | `NULL` | A function of (input, ctx), or of ...; NULL when build is given. |
| `params` | [`list()`](https://rdrr.io/r/base/list.html) | A named list of the step's settings. A 64-bit integer in it is read as hr_arm() reads one. |
| `schema` | `NULL` | An hr_schema() the settings are checked against, or NULL. |
| `input` | `NULL` | What the step takes and returns: NULL or one of "document", "doc", "chunks", "answer" and "state". |
| `output` | `NULL` | What the step takes and returns: NULL or one of "document", "doc", "chunks", "answer" and "state". |
| `version` | `"0.0.1"` | The step's version, one string. Change it when the step's behaviour changes. |
| `build` | `NULL` | A function of the settings that returns the step's function, or NULL when fn is given. |
| `skill` | `NULL` | A skill from hr_skill(), or NULL. |

Arguments {.table .map-args}

[Close](#map)

### `hr_chain()`

Run steps in order as one arm

hr_chain() turns steps into an hr_arm() whose run passes the item to the
first step, what that returns to the second, and so on, and returns what
the last step returns.

[Help page](https://elkronos.github.io/harnessr/reference/hr_chain.md)
[“Chains” in Composing steps into
chains](https://elkronos.github.io/harnessr/articles/compose.html#chains)

| Argument | Default | What it is |
|----|----|----|
| `...` |  | Steps, or a chain to derive from followed by steps and NULLs. |
| `name` |  | The chain's name, one string, as an arm's name. |
| `version` | `"0.0.1"` | The chain's version, one string. |

Arguments {.table .map-args}

[Close](#map)

### `hr_flow()`

Run steps as a graph, with branches and loops, as one arm

hr_flow() turns steps into an hr_arm(), as hr_chain() does, and lets
them branch, join and loop. Wire a step with hr_node(); one given as it
is follows the step before it, so a flow of plain steps runs as a chain
does.

[Help page](https://elkronos.github.io/harnessr/reference/hr_flow.md)
[“A first workflow: two steps” in Building
workflows](https://elkronos.github.io/harnessr/articles/workflows.html#first)

| Argument | Default | What it is |
|----|----|----|
| `...` |  | Steps and nodes, named or not, or a flow or chain to derive from followed by steps, nodes and NULLs. |
| `name` |  | The flow's name, one string, as an arm's name. |
| `max_usd` | `NULL` | The most one run of the flow may spend, in US dollars. Required when the flow has a loop, an agent or several workers; NULL leaves the run's own limits. |
| `save_dir` | `NULL` | A folder to save each finished step in, so that a run that stopped can go on; NULL saves nothing. |
| `workers` | `1L` | The most steps to run at the same time, 1 to 32. |
| `version` | `"0.0.1"` | The flow's version, one string. |

Arguments {.table .map-args}

[Close](#map)

### `hr_config()`

A run configuration

hr_config() builds one validated object that holds every setting of a
harness run: its value, the evidence for its default and who may change
it. Start from a profile, lay a model's overlay on top, then your own
values; each layer wins over the one before.

[Help page](https://elkronos.github.io/harnessr/reference/hr_config.md)
[“Building a configuration” in Run configuration: profiles, caps and who
sets
what](https://elkronos.github.io/harnessr/articles/configuration.html#building-a-configuration)

| Argument | Default | What it is |
|----|----|----|
| `profile` | `c("laptop", "automated", "scale")` | "laptop", "automated" or "scale". |
| `...` |  | Settings by name, such as budget.max_usd = 1. A setting given twice is an error, here and in overlay. |
| `overlay` | `NULL` | A named list of settings for a model, applied before .... It may change a cap but not switch one off: a cap set to Inf or "off" in it is an error of class hr_cap_off_refused. |
| `caps` | `NULL` | Several budget caps at once: a named list of usd, steps, minutes, calls and tokens (each a number, or Inf or "off" to switch that cap off), or "off" to switch them all off. |

Arguments {.table .map-args}

[Close](#map)

### `hr_register()`

Register a module of any kind

hr_register() files a module under a kind, such as "reader" or
"segmenter", through the same checks as that kind's own registration
function: hr_register("reader", ...) runs what gr_register_reader()
runs, so a reader named "auto" or with a malformed signature is refused
here as it is there. hr_modules() lists the kinds and what each holds.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_register.md)
[“Registering any kind with hr_register()” in Extending
harnessr](https://elkronos.github.io/harnessr/articles/extending.html#registering-any-kind-with-hr_register)

| Argument | Default | What it is |
|----|----|----|
| `kind` |  | The kind of module, one string. A kind the package does not know is an error of class hr_unknown_kind. |
| `name` |  | The module's name, one string. Registering a name again replaces the module. |
| `fn` |  | The module's function, with the arguments its kind calls it with (see the kind's own registration function). For a protocol, the protocol object; for a step, a step or a function of (input, ctx). |
| `...` |  | The other arguments of the kind's own registration function, by name, such as signature for a reader or extensions for an extractor. |
| `description` | `""` | One-line description, shown by the kind's listing and by hr_modules(). For a protocol, a non-empty description replaces the protocol's own. |
| `calls` | `NULL` | The stems of the trace labels the module's model calls carry, for the kinds that declare them (readers, segmenters and steps). |
| `version` | `NULL` | The module's own version, one string, kept in the version field. NULL (the default) records NA, or, for a step, the step's own version. |
| `card` | `NULL` | An hr_card() describing the module, or NULL (the default) for none. hr_module_card() reads it back and hr_check_module() holds the module to its rules. |

Arguments {.table .map-args}

[Close](#map)

### `hr_benchmark()`

Run arms against a reference

Runs every arm on every item of the chosen split(s) of reference, runs
times, scores each output with scorer, and returns one row per cluster x
item x arm x run. Rows are ordered that way, and the runs are made in
the same order.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
[“Running a benchmark” in Measuring and comparing
configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#running-a-benchmark)

| Argument | Default | What it is |
|----|----|----|
| `arms` |  | An hr_arm() or a list of them, with unique names. |
| `reference` |  | An hr_reference(). |
| `runs` | `5` | The number of times each arm runs on each item: a whole number, at least 1. Use 5 or more; fewer warns. |
| `client` |  | The client passed to the arms in ctx\$client, or NULL for arms that call no model. |
| `scorer` | [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | An hr_scorer(); hr_scorer_exact() by default. |
| `split` | `"test"` | The split or splits of the reference to run on. |
| `governor` | `NULL` | An hr_governor() the whole benchmark is held to, or NULL to take the limits from hr_options(). |
| `seed` | `1` | The seed of the arms' private random stream, one number in the range set.seed() takes: at most .Machine\$integer.max either side of 0. |

Arguments {.table .map-args}

[Close](#map)

### `hr_report()`

Report a benchmark with intervals

Turns the scored rows of an hr_benchmark() into accuracy with intervals
that respect clustering, paired differences between arms, stability
across runs, pass^k, cost, the cost-accuracy frontier, failure counts
and variance components.

[Help page](https://elkronos.github.io/harnessr/reference/hr_report.md)
[“Reading the report” in Measuring and comparing
configurations](https://elkronos.github.io/harnessr/articles/evaluate.html#reading-the-report)

| Argument | Default | What it is |
|----|----|----|
| `bench` |  | An hr_benchmark() result, or a data frame with at least the columns cluster, item, arm, run and correct. |
| `contrasts` | `NULL` | Pairs of arms to compare: a two-column character matrix of arm names, each row giving first minus second. NULL compares every pair, in benchmark order. |
| `B` | `2000` | Number of cluster bootstrap resamples, at least 100. |
| `conf` | `0.95` | Confidence level of every interval. |
| `k` | `c(1, 3, 5)` | The values of k for pass^k. |
| `seed` | `1` | Seed of the private random stream the resamples are drawn from; the caller's random state is left as it was. |
| `method` | `c("auto", "bootstrap", "cluster_t", "bayes", "exact")` | "auto", "bootstrap", "cluster_t", "bayes" or "exact", as above. |
| `confirmatory` | `FALSE` | TRUE for a confirmatory report, which raises the default B to 5000 and refuses dev-split rows. Left unset, it is TRUE when registration holds a confirmatory contrast. |
| `registration` | `NULL` | An hr_register_contrasts() result for the reference this benchmark scored, or NULL. |
| `auto_bootstrap_at` | `c(items = 300, clusters = 30)` | Under method = "auto", the size at which the report switches from the cluster-robust t interval to the studentised cluster bootstrap: c(items = , clusters = ), both reached. |
| `min_runs` | `5L` | The fewest runs for which the report gives intervals; below it the report is descriptive only. A whole number, 2 or more; default 5, untested: no simulation backs that number. |
| `budget_stops` | `c("withhold", "drop_items", "count_wrong")` | What the registered non-inferiority test does when a reportable run of an arm the registration names ended in a budget stop: "withhold" (the default, the test is not run), "drop_items" (it runs on the items none of those arms was stopped on, and only when the stops look like the budget running out) or "count_wrong" (the stops count as wrong, as elsewhere in the report). |
| `registered_items` | `c("require", "note")` | What a report with a registration does when the table does not hold the items the registration was made for: "require" (the default) refuses it with hr_registration_mismatch, "note" reports it and says so in a note. |

Arguments {.table .map-args}

[Close](#map)

### `hr_experiment()`

Run an experiment: arms x tasks x seeds, resumable

Runs every arm on every task once per seed, through runner, and writes
each finished run as one line of results.jsonl in dir. Run it again with
the same dir and it skips the runs already written, so an interrupted
experiment picks up where it stopped and no run is recorded twice.

[Help
page](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
[“Running an experiment” in Experiments, calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#run)

| Argument | Default | What it is |
|----|----|----|
| `arms` |  | A named list of arm configurations, each passed to runner as it is: an hr_config() (hashed with hr_config_hash(), and with the code of any tool its tools.extra names and the texts of a prompt set of your own), an hr_arm() (by its own hash) or any other value (hashed with its content). |
| `tasks` |  | A list of tasks, each passed to runner as it is. Their ids are the list's names or each task's id; a task's cluster, when it has one, groups related tasks for the report, and defaults to its id. |
| `runner` |  | A function (arm, task, seed, run_dir) that does one run and returns a list with at least correct. |
| `dir` |  | The experiment's folder, created when missing. |
| `seeds` | `1:5` | The seeds: whole numbers, one run of each arm on each task per seed. A seed is passed to the runner and recorded, and it labels a repeat; it does not make a model's reply the same twice. |
| `max_usd` | `NULL` | The budget for the whole experiment in US dollars, or NULL for none. |
| `run_usd` | `NULL` | The most one run may cost in US dollars, or NULL. |
| `workers` | `1L` | Runs at a time, 1 to 4. |
| `worker_setup` | `NULL` | A function with no arguments run once on each worker before its first run, or NULL. Used only when workers is above 1. It cannot turn off offline_only when this session has it on. |
| `reruns` | `NULL` | Names of arms meant to repeat an earlier arm with the same hash, to measure rerun noise, or NULL. |
| `tasks_changed` | `c("error", "warning", "ignore")` | What to do when a task has other content than the task of the same id had when the experiment first ran it: "error" (the default) refuses with class hr_experiment_changed, "warning" warns with class hr_experiment_task_changed and goes on, "ignore" does not check. |
| `interrupted` | `c("count", "ignore")` | What to do with the spend of a run an earlier call left unfinished: "count" (the default) counts it toward the budget, "ignore" does not. See above. |
| `changed` | `c("error", "warning", "allow")` | What to do when the runner's details, the harnessr version or a session option differs from what the runs already written used: "error" (the default) refuses with class hr_experiment_changed, "warning" warns with class hr_experiment_setup_changed and goes on, "allow" goes on. |
| `arm_order` | `c("given", "rotate")` | "given" (the default) runs the arms in the order they are listed on every task; "rotate" starts each task and seed with the next arm, so that a provider that slows down or changes during the study does not always meet the same arm first. |
| `contrasts` | `NULL` | An hr_contrast() or a list of them: the comparisons the study is run for. |

Arguments {.table .map-args}

[Close](#map)

### `hr_judge()`

Judge candidates with a model, in more than one order

Asks a model to choose between candidates ("select"), to compare two
("pairwise") or to grade one against a reference ("grade"), once per
presentation order, and combines the verdicts. The candidates are shown
under the letters A, B, ... only; their names, and so their source, are
not sent.

[Help page](https://elkronos.github.io/harnessr/reference/hr_judge.md)
[“Asking a judge” in Judges and human
review](https://elkronos.github.io/harnessr/articles/judges.html#judges)

| Argument | Default | What it is |
|----|----|----|
| `candidates` |  | The candidates, a character vector (or a list of single strings). |
| `client` |  | A gr_client. |
| `mode` | `c("select", "grade", "pairwise")` | "select", "grade" or "pairwise". |
| `reference` | `NULL` | Text the judge sees beside the candidates: evidence or a reference answer. Required for "grade". |
| `model` | `NULL` | The judge's model; the client's model when NULL. |
| `orders` | `2` | Presentation orders. See hr_judge_config(). |
| `rubric` |  | The judge's question in words, or an hr_rubric() for mode "grade" (see hr_judge_config()). |
| `schema` | `NULL` | NULL, or a reply schema with a string verdict property. For "grade" a verdict with no enum needs positive. |
| `trace` | `NULL` | Optional gr_trace of the run the judge is part of. Its draw index, draw scope and governor apply to the judge's requests, which are folded into it. |
| `governor` | `NULL` | Optional hr_governor() for the judge's requests. With trace, the judge is held to this and to the trace's governor. |
| `draw_index` | `0L` | Draw index passed to every request (see hr_call()). 0, the default, takes the draw index of trace, if any. |
| `effort` | `NULL` | Reasoning effort for the judge's requests, as in hr_call(); NULL (the default) sends none. One given is part of config_hash. |
| `positive` | `NULL` | For "grade", the grade that counts as positive, as in hr_judge_config(): the first allowed grade by default. It is part of config_hash and changes no request or verdict. |

Arguments {.table .map-args}

[Close](#map)

### `hr_gate()`

Decide a proposal on held-out tasks

hr_gate() tests a hr_propose() proposal on an experiment run after it
was registered, on tasks it was not found on.

[Help page](https://elkronos.github.io/harnessr/reference/hr_gate.md)
[“From runs to a change” in Experiments, calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#change)

| Argument | Default | What it is |
|----|----|----|
| `proposal` |  | An hr_propose() proposal. |
| `experiment` |  | The gate's experiment: its result, its runs or its folder, with both arms of the contrast. |
| `conf` | `0.95` | The confidence level of the interval. |
| `min_width` | `c("exact", "none")` | The least half-width of the t interval: "exact" (the default), the half-width of the exact bound for no variation on the same clusters, or "none". See "No variation between clusters". |
| `unscored` | `c("fail", "drop", "unmatched")` | What the gate does when a run of either arm has no score, a run the experiment was meant to make was not started, or a task or task and seed pair is not scored under both arms: "fail" (the default) fails the gate, "drop" decides on the matched pairs, "unmatched" counts every scored run without matching seeds. |
| `errors` | `c("fail", "drop", "count_wrong")` | What the gate does with a run of either arm whose status is "error" or "budget": "fail" (the default) fails the gate, "drop" leaves its task and seed pair out, "count_wrong" counts it as wrong. |
| `arms` | `NULL` | The experiment's arms, a named list of hr_config() objects, or NULL. |
| `capped` | `NULL` | What to do with runs a cap stopped (status "budget"), as in hr_experiment_report(): "as_scored", "drop" or "wrong". NULL, the default, treats them as errors says. |

Arguments {.table .map-args}

[Close](#map)

### `answer_document()`

Answer a question about a document

Runs one recipe through ingest, segment and read. The answer and its
full trace come from a single run, so the trace always explains the
answer you got.

[Help
page](https://elkronos.github.io/harnessr/reference/answer_document.md)
[Get started with
harnessr](https://elkronos.github.io/harnessr/articles/harnessr.md)

| Argument | Default | What it is |
|----|----|----|
| `source` |  | File path, web address, or raw text; see gr_ingest(). |
| `question` |  | The question. |
| `recipe` | `"auto"` | A gr_recipe, a recipe name from gr_recipes(), a reader name, or a named list of ingest/segment/read. |
| `client` | `NULL` | A gr_client; one is built from options when omitted. |
| `return` | `c("answer", "text", "json")` | "answer" (a gr_answer), "text" (the string), or "json" (answer plus trace, serialised). |
| `trace` | `NULL` | Optional gr_trace to accumulate into. |
| `...` |  | Convenience overrides applied to the recipe: any gr_read_spec, gr_segment_spec or gr_ingest_spec field (for example model, max_tokens, top_k, clean). |

Arguments {.table .map-args}

[Close](#map)

### `gr_recipe()`

Bind ingestion, segmentation and reading settings together

A recipe is the unit gr_compare() treats as one experiment. Fix two axes
and vary the third, and any difference in the answer comes from the
change you made. The previous release could not do this: its modes
shared one chunk object.

[Help page](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
[“Recipes” in Choosing how the model
reads](https://elkronos.github.io/harnessr/articles/readers.html#recipes)

| Argument  | Default | What it is                                        |
|-----------|---------|---------------------------------------------------|
| `name`    | `NULL`  | Label used in results and traces.                 |
| `ingest`  | `NULL`  | A gr_ingest_spec, preset name, or named list.     |
| `segment` | `NULL`  | A gr_segment_spec, segmenter name, or named list. |
| `read`    | `NULL`  | A gr_read_spec, reader name, or named list.       |

Arguments {.table .map-args}

[Close](#map)

### `gr_ingest()`

Ingest a document into cleaned, provenance-bearing text blocks

Ingestion is the first axis. gr_ingest() extracts a file once and caches
the result, so one read can feed any number of segmentations, and
comparing chunking strategies costs a single extraction. Page and
section provenance survives cleaning, so ans\$evidence can point back at
where an answer came from.

[Help page](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
[“What ingestion produces” in Getting text out of
files](https://elkronos.github.io/harnessr/articles/ingest.html#what-ingestion-produces)

| Argument | Default | What it is |
|----|----|----|
| `source` |  | A file path, a web address, or a character vector / single string of raw text. |
| `spec` | `NULL` | A gr_ingest_spec, a bare preset name, or NULL for defaults. |
| `cache` | `NULL` | Use the session document cache. |
| `trace` | `NULL` | Optional gr_trace. |

Arguments {.table .map-args}

[Close](#map)

### `gr_clean()`

Run the cleaning pipeline over a character vector

Call it apart from gr_ingest() to see what a cleaning configuration does
to your own text before you commit a run to it. No reading strategy can
recover text that cleaning removed.

[Help page](https://elkronos.github.io/harnessr/reference/gr_clean.md)
[“Cleaning” in Getting text out of
files](https://elkronos.github.io/harnessr/articles/ingest.html#cleaning)

| Argument | Default | What it is |
|----|----|----|
| `text` |  | Character vector of block texts. |
| `steps` | `NULL` | Character vector of cleaner names (see gr_cleaners()), or NULL for the default_on set. |
| `opts` | [`list()`](https://rdrr.io/r/base/list.html) | Named list passed to every step. |

Arguments {.table .map-args}

[Close](#map)

### `gr_inventory()`

Survey a folder before you read it

A deterministic survey of a directory or a set of paths: the files
there, which of them a registered extractor can read, which PDFs are
scans that need OCR, the total size, and a rough cost for one pass. It
makes no model calls and needs no API key.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_inventory.md)
[“Before reading a whole folder” in Getting text out of
files](https://elkronos.github.io/harnessr/articles/ingest.html#before-reading-a-whole-folder)

| Argument | Default | What it is |
|----|----|----|
| `sources` |  | A directory, or a character vector of paths. A directory is walked, on its own or among other paths; a file is taken as given. |
| `recursive` | `TRUE` | Descend into subdirectories. TRUE here, unlike gr_read_many(), so the survey shows you every file. |
| `model` | `NULL` | Model id used for the cost floor. Defaults to hr_options("model"). |
| `ocr_min_chars` | `40L` | A PDF page with fewer than this many characters of extractable text is counted as needing OCR. |
| `max_pdf_pages` | `3L` | Pages sampled per PDF for the text-layer probe, spread across the document (the middle of each of that many equal stretches of it) rather than its first pages, which are its least typical: a cover image, a blank page, a text cover sheet in front of a scan. |

Arguments {.table .map-args}

[Close](#map)

### `gr_segment()`

Segment a document into chunks

Segmentation is separate from ingestion: one extraction can feed many
different segmentations, so comparing chunking strategies costs one file
read, not one per strategy.

[Help page](https://elkronos.github.io/harnessr/reference/gr_segment.md)
[“What segmentation produces” in Cutting documents into
chunks](https://elkronos.github.io/harnessr/articles/segment.html#what-segmentation-produces)

| Argument | Default | What it is |
|----|----|----|
| `doc` |  | A gr_document from gr_ingest(), or anything gr_ingest() accepts. |
| `spec` | `NULL` | A gr_segment_spec, a segmenter name, or a named list. |
| `client` | `NULL` | A gr_client, needed only by semantic, proposition and contextual(context_source = "llm"). |
| `trace` | `NULL` | Optional gr_trace. When none is given one is made, so the model calls a segmenter makes are held to hr_options(max_calls =, max_cost_usd =) and recorded, and it is returned as \$trace. |

Arguments {.table .map-args}

[Close](#map)

### `gr_chunk_stats()`

Summary statistics for a chunk set

Use it to compare segmentation strategies before you spend any API
budget.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_chunk_stats.md)
[“Comparing segmentations” in Cutting documents into
chunks](https://elkronos.github.io/harnessr/articles/segment.html#comparing-segmentations)

| Argument | Default | What it is          |
|----------|---------|---------------------|
| `chunks` |         | A gr_chunks object. |

Arguments {.table .map-args}

[Close](#map)

### `gr_read()`

Read chunks and answer a question

Reading is the third axis, kept apart from segmentation because the call
pattern (which chunks reach the model, in how many requests, and whether
anything flows between them) sets both the cost and the quality of the
answer. You can read one chunk set many ways; gr_readers() lists the
readers and what each costs.

[Help page](https://elkronos.github.io/harnessr/reference/gr_read.md)
[“The readers” in Choosing how the model
reads](https://elkronos.github.io/harnessr/articles/readers.html#the-readers)

| Argument   | Default | What it is                                      |
|------------|---------|-------------------------------------------------|
| `chunks`   |         | A gr_chunks object from gr_segment().           |
| `question` |         | The question.                                   |
| `client`   |         | A gr_client.                                    |
| `spec`     | `NULL`  | A gr_read_spec, a reader name, or a named list. |
| `trace`    | `NULL`  | Optional gr_trace; one is created when omitted. |

Arguments {.table .map-args}

[Close](#map)

### `gr_readers()`

List registered reading strategies

Lists the readers of axis 3. Use it to choose one before you spend
anything: signature shows how a reader traverses the chunks, and
cost_calls what that costs.

[Help page](https://elkronos.github.io/harnessr/reference/gr_readers.md)
[“Listing the readers” in Choosing how the model
reads](https://elkronos.github.io/harnessr/articles/readers.html#listing-the-readers)

[Close](#map)

### `gr_verify_evidence()`

Check that quoted evidence is in the document

ans\$evidence says what an answer rests on. For most readers those spans
are verbatim chunk text and are true by construction. For skim they are
what the model chose to write when asked to extract the relevant
passages. The answer presents them as quotations, and
gr_verify_evidence() checks that they are.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
[“Checking what an answer rests on” in Choosing how the model
reads](https://elkronos.github.io/harnessr/articles/readers.html#checking-what-an-answer-rests-on)

| Argument | Default | What it is |
|----|----|----|
| `answer` |  | A gr_answer. |
| `chunks` | `NULL` | The gr_chunks the answer was read from. |
| `entailment` | `FALSE` | TRUE to add an advisory entailment column: for each span that is a quotation (not an "answer" row), a model reads whether it supports the answer, through the core "entailment" verifier (see hr_verify()): one fresh-context call per span, "entailed", "not_entailed", "contradicted", or "error" when the check could not be read, with a verdict the model cannot back with the span's own words counted as not entailed. |
| `client` | `NULL` | The client for the entailment check; needed with entailment = TRUE. A model from another family than the one that wrote the answer is the stronger check. |
| `model` | `NULL` | The model for the entailment check, or NULL for the client's default. |
| `trace` | `NULL` | A gr_trace to record the entailment calls in, or NULL. |

Arguments {.table .map-args}

[Close](#map)

### `gr_read_many()`

Ask one question of many documents

The counterpart to gr_compare(): that runs several recipes over one
document, this runs one recipe over many. Returns one tidy row per
document, so the result is a data frame you can write out or join.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
[“Reading many documents” in Many documents and literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#reading-many-documents)

| Argument | Default | What it is |
|----|----|----|
| `sources` |  | A character vector of file paths, or a single directory, or raw text, or a gr_records() or a gr_screen() result, either of which also carries the search forward to the audit. |
| `question` |  | The question, asked of every document. |
| `recipe` | `"thorough"` | One recipe, applied to every document. |
| `client` | `NULL` | An hr_client(). NULL (the default) builds one from the session's settings: the requests go to your provider and are billed, and without an API key the call stops with an error of class gr_auth_error. |
| `store` | `NULL` | Optional directory. Each document's result is written there as it completes and restored on a later run instead of being read again. An interrupted run then resumes where it stopped. |
| `on_error` | `c("continue", "stop")` | "continue" (default) records the failure and moves on; "stop" aborts. With "continue", one unreadable file does not stop the run. |
| `max_total_usd` | `NULL` | Stop once the run has spent this much, in US dollars: 25 when NULL, the default, and no limit when Inf. The 25 is five times the default limit for one document. |
| `max_total_calls` | `NULL` | Stop before a document once the run has made this many requests, marking the rest "skipped", except any restored from store, which makes no request. |
| `keep_answers` | `TRUE` | Keep every gr_answer in the result. Set FALSE for a large corpus, where holding every trace and evidence table can exhaust memory. |
| `recursive` | `FALSE` | Descend into subdirectories when sources is a directory. When it is FALSE, a message counts the readable files left out there. |
| `trace` | `NULL` | An hr_trace() to fold this run's accounting into, so several stages of one review add up to one figure. |
| `...` |  | Overrides applied to the recipe, as in answer_document(). |

Arguments {.table .map-args}

[Close](#map)

### `gr_search()`

Record how the search was run

Every review must state how its search ran, and no tool can infer it:
which databases were searched, with what query, on what date, and what
limits were applied. PRISMA items 6 and 7 ask for it, and item 7 asks
for the full strategy for at least one database so that it could be
repeated.

[Help page](https://elkronos.github.io/harnessr/reference/gr_search.md)
[“From a search to a review” in Many documents and literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#from-a-search-to-a-review)

| Argument | Default | What it is |
|----|----|----|
| `databases` |  | Named character vector or list: name of each source, value the query string run against it. The query matters most; a review reporting "we searched PubMed" without it cannot be repeated. |
| `dates` | `NULL` | When each search was run, as YYYY-MM-DD. One value, or one per database: in order, or named by database, in any order. A database returns different records over time, so a review reports the date. |
| `limits` | `NULL` | Limits applied: language, publication years, study design filters. Free text; a review states them whatever they were. A named value is kept as "name: value". |
| `registration` | `NA_character_` | Registration identifier (a PROSPERO number, say), or NA and say so. PRISMA item 24 asks either way. |
| `other` | `NULL` | Any further sources: reference lists checked, experts contacted, registers, preprint servers, hand-searched journals. Names are kept as in limits. |
| `notes` | `NULL` | Anything else the methods section has to say. |

Arguments {.table .map-args}

[Close](#map)

### `gr_screen()`

Decide which documents a review should read

The stage before gr_extract(). It makes one model call per document and
records a decision and a reason for each, without dropping any document.

[Help page](https://elkronos.github.io/harnessr/reference/gr_screen.md)
[“The review: protocol, screen, extract, write” in Many documents and
literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#the-review-protocol-screen-extract-write)

| Argument | Default | What it is |
|----|----|----|
| `sources` |  | As gr_read_many(): file paths, a directory, or raw text; or a gr_records(). |
| `protocol` | `NULL` | A gr_protocol() carrying the criteria and the review question. Give this, or include/exclude directly. |
| `question` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
| `include` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
| `exclude` | `NULL` | The review question and the criteria, if you are not passing a protocol. Each criterion is one statement a document either meets or does not. |
| `recipe` | `"research"` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `client` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `store` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `screen_tokens` | `NULL` | Cap what the model is shown, in tokens, counted from the start of the document. Leaving it unset shows as much as the model's context allows. |
| `on_error` | `c("continue", "stop")` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `max_total_usd` | `NULL` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `max_total_calls` | `NULL` | As gr_read_many(). Pass the same trace to gr_extract() and gr_synthesise() and it accumulates the whole review, while each stage keeps its own for its own cost and its own ceiling. |
| `keep_answers` | `FALSE` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `recursive` | `FALSE` | As gr_extract(). The default recipe removes captions, and the reference list with all that follows it, before the model sees the text; clean = "standard" keeps them. |
| `trace` | `NULL` | As gr_read_many(). Pass the same trace to gr_extract() and gr_synthesise() and it accumulates the whole review, while each stage keeps its own for its own cost and its own ceiling. |
| `criteria_schema` | `c("decision", "per_criterion")` | What each screening reply holds. "decision" (the default) asks for a decision, a reason, the deciding criterion and a quote. "per_criterion" also asks, for every criterion, whether the excerpt shows it "met", "not_met" or "not_reported", and adds a criteria_status column to the table ("criterion: status" pairs, separated by "; "). |
| `samples` | `1L` | How many times each document's screening request is sent, from 1 to 20. At 1 (the default) it is sent once. |
| `sample_rule` | `c("include_if_any", "majority", "k_of_n")` | How draws are combined when samples is above 1. "include_if_any" (the default) includes a document any draw included, excludes one only when every draw was read and excluded it, and sends the rest to a person as "unclear", so a study one draw would keep is not lost to the others. "majority" takes the decision more than half of all the draws sent gave, where a draw that was not read counts toward the total and toward no decision, and sends the rest to a person as "unclear": a tie, a three-way split, or too few draws read to make a majority. "k_of_n" includes a document when at least sample_k draws included it, excludes one only when every draw was read and excluded it, and sends the rest to a person as "unclear". |
| `sample_k` | `NULL` | Under sample_rule = "k_of_n", how many draws must include a document for it to be included: a whole number from 1 to samples. k_of_n needs it, and the other rules take none. |
| `unclear` | `c("forward", "redraw", "second_model")` | What happens to a record left "unclear". "forward" (the default) leaves it for a person. "redraw" asks twice more and takes the decision both draws gave. "second_model" asks second_model once and takes its decision. |
| `second_model` | `NULL` | Under unclear = "second_model", a list with model, the model's id, and optionally client, an hr_client() for it (the screening's own client otherwise). |
| `stop_rule` | `c("advise", "act")` | "advise" (the default) screens every source; run gr_stop_test() yourself to see whether it could have stopped. "act" stops once that test holds. See "Stopping early". |
| `stop_target` | `0.95` | Under stop_rule = "act", the target recall and the alpha of gr_stop_test(). |
| `stop_alpha` | `0.05` | Under stop_rule = "act", the target recall and the alpha of gr_stop_test(). |
| `screen_on` | `c("documents", "abstracts")` | "documents" (the default) screens the opening of each document. "abstracts" screens the titles and abstracts in a gr_records(), before any full text is downloaded. |
| `concurrent` | `1L` | How many documents may have a request in flight at once, from 1 (the default) to 32. See "Several requests at once". |
| `...` |  | Recipe overrides, as in gr_extract(). |

Arguments {.table .map-args}

[Close](#map)

### `gr_extract()`

Extract a typed schema from many documents

The corpus counterpart to gr_fields(): applies one extraction schema to
every document and returns a tidy table, one row per document and one
column per field, with a separate long table saying where every value
came from.

[Help page](https://elkronos.github.io/harnessr/reference/gr_extract.md)
[“The review: protocol, screen, extract, write” in Many documents and
literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#the-review-protocol-screen-extract-write)

| Argument | Default | What it is |
|----|----|----|
| `sources` |  | As gr_read_many(): file paths, a directory, or raw text, and additionally a gr_screen() result. |
| `fields` |  | A gr_fields() schema, or a gr_protocol(). A protocol carries its own schema, question and recipe, so passing one is the same as passing its three parts. |
| `goal` | `NULL` | One sentence of context for the extraction, such as "screening trials for a review of statins in primary prevention". |
| `recipe` | `"research"` | The ingest and segmentation to use. The reader is always extract, whatever the recipe says, and a reader = override in ... is an error. |
| `client` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
| `store` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
| `resolve` | `c("first", "model", "vote")` | What to do when two parts of one document give different values for the same field. "first" (default) takes the earlier one and records the disagreement in the conflicts column, costing nothing. "model" spends one extra call per disagreeing field to adjudicate, and the table gains a model_picks column naming each field whose value that call chose. |
| `require_quote` | `FALSE` | Discard any value that is not verified: one with no quote, a quote that is not verbatim in the chunk it cited, or a quote that does not state the value (see "Verifying it" below). |
| `on_error` | `c("continue", "stop")` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
| `max_total_usd` | `NULL` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
| `max_total_calls` | `NULL` | As gr_read_many(). |
| `keep_answers` | `FALSE` | Keep the underlying gr_answer objects in \$answers. They hold every chunk's source text, so for a large corpus they can exhaust memory; the tables do not need them. |
| `recursive` | `FALSE` | As gr_read_many(). Set store for a long run: an interrupted extraction resumes instead of restarting. |
| `trace` | `NULL` | As gr_read_many(). |
| `agreement_columns` | `FALSE` | Add two columns per field to table, after the field columns: \<field\>\_agreement, how many of the chunks that reported the field give its most common value, of all that reported it ("2/3"), and \<field\>\_conflict, TRUE when they gave more than one value. |
| `require_sign` | `FALSE` | Treat a number as not verified when its quote gives it with the other sign only, such as 0.41 for a quoted "-0.41". |
| `...` |  | Recipe overrides, as in gr_read_many(). max_tokens = sets how many chunks each document is cut into, and so how many calls it costs. |

Arguments {.table .map-args}

[Close](#map)

### `gr_synthesise()`

Write a review from an extraction table

The last stage of a review: it takes what gr_extract() found and writes
it up section by section, against an outline fixed in advance, with
every section citing the rows it rests on.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
[“The review: protocol, screen, extract, write” in Many documents and
literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#the-review-protocol-screen-extract-write)

| Argument | Default | What it is |
|----|----|----|
| `extraction` |  | A gr_extraction from gr_extract(), or a data frame shaped like its \$table. |
| `protocol` | `NULL` | A gr_protocol(); its outline and question are used unless you give them directly. |
| `outline` | `NULL` | The sections, as a named character vector: names are headings, values say what that section has to cover. As gr_protocol(). |
| `question` | `NULL` | The review question, for framing. |
| `client` | `NULL` | An hr_client(). NULL (the default) builds one from the session's settings: the requests go to your provider and are billed, and without an API key the call stops with an error of class gr_auth_error. |
| `model` | `NULL` | Overrides for the writing calls. |
| `max_section_tokens` | `1200L` | Overrides for the writing calls. |
| `temperature` | `NULL` | Overrides for the writing calls. |
| `include_unclear` | `FALSE` | Write also from rows with nothing extracted, and from rows whose extraction was incomplete (status "incomplete": some of the requests failed, and the values are from the rest of the document). |
| `cite_style` | `c("auto", "marker", "author-year", "numeric")` | How citations appear in the finished prose. "auto" (the default) names the studies when the table can name all of them and uses markers when it cannot. "author-year" asks for names and warns if they cannot be produced; "numeric" gives (1, 2), the numbers of the studies, and needs no bibliographic column: without one the reference list gives each number's document. "marker" leaves \[study 1\] as written. |
| `bib` | `NULL` | Which columns carry bibliographic identity, as a named list of citation, authors, year, title, venue, doi. |
| `style` | `NULL` | A register instruction appended to the writing prompts, such as "formal academic; hedge claims; past tense for findings". |
| `coherence` | `FALSE` | Revision passes over the finished draft: TRUE for all three, FALSE for none, or any of "structure" (reorder and merge), "cut" (remove repetition) and "register" (polish sentences) by name. |
| `references` | `TRUE` | Append a \## References section built from the studies the finished text cites. |
| `claims` | `NULL` | A gr_claims() result. With it each section argues that section's claims and sees only the studies those claims rest on, rather than being handed every study and writing a paragraph per row. |
| `gaps` | `NULL` | A gr_gaps() result, or lines of text. Given to the closing section gr_outline() named, attr(outline, "closing"), with an instruction to state those gaps and no others. |
| `trace` | `NULL` | An hr_trace() to fold this write-up's accounting into, as in gr_read_many(). |
| `effort` | `NULL` | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). |
| `coherence_rounds` | `1L` | How many rounds each coherence pass may run: each round revises the text the round before it kept, and the pass stops at the first round that is discarded or changes nothing. |
| `figure_bands` | `c(about = 0.1, over = 0.25, under = 0.25)` | How near a value a qualified figure must be to count as found in the check of figures (see "Figures"): a named numeric vector of about (the share either way that "about 1,200" covers), over (the share above that "more than 1,000" covers) and under (the share below that "fewer than 1,000" covers). |
| `prominence` | `c(top = 1/3, middle = 1/3)` | How much of the writing prompt's sentence budget each claim of a section gets, by rank: c(top = , middle = ). top is the share of a section's claims asked for "two or three sentences" and middle the share asked for "one or two sentences"; the rest get "one sentence". |
| `study_weights` | `NULL` | How much each study counts when claims are ranked, among claims whose sign tests tie (and so which tier each claim gets, see prominence): NULL (the default) for the package's weight, 0.5 + 0.5 \* size + 0.5 \* filled, where size is log1p(n) over its largest value (the mean of the known ones when n is missing) and filled the share of a row's filled cells whose quotations verified (0.5 when unknown). |
| `revision_check` | `c("lexicon", "judge")` | What checks a kept revision pass beyond the citation, figure and length checks. "lexicon" (the default) is the word-counting guard against a stronger claim. "judge" adds, behind it, a model judge (hr_judge(), on model, its requests held to the run's limits) that grades each sentence the revision changed against the draft sentences it came from (those citing the same study, else the two sharing most of its words): "holds", "stronger" (it claims more, as "is associated with" become "reduces") or "not_entailed". |
| `context_policy` | `NULL` | NULL (the default), or an hr_context_policy() (or a named list of its arguments) for what the write-up cuts when its text does not fit: the gaps, and batch drafts too long for a merge. |
| `context_order` | `c("relevance", "document", "edges")` | Where a section's claims sit in its prompt, with claims: "relevance" (the default) in their rank; "document" by claim number; "edges" with the highest ranked at the start and the next at the end, the lowest in the middle. |

Arguments {.table .map-args}

[Close](#map)

### `gr_audit_report()`

Write the run out as an auditable report

One self-contained HTML file holding everything a reader needs to check
the work without running it: the protocol that was fixed in advance,
what happened to every document, every extracted value with the sentence
and page it came from, whether that sentence is in the document, what
was written and which rows each claim rests on, and what the run cost.

[Help
page](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
[“Counting and reporting the run” in Many documents and literature
reviews](https://elkronos.github.io/harnessr/articles/review.html#counting-and-reporting-the-run)

| Argument | Default | What it is |
|----|----|----|
| `path` |  | Where to write the HTML file. A file already there is replaced without asking. The report quotes passages from your documents, so check who may read them before you share it. |
| `screening` | `NULL` | The objects from gr_screen(), gr_extract() and gr_synthesise(). |
| `extraction` | `NULL` | The objects from gr_screen(), gr_extract() and gr_synthesise(). |
| `synthesis` | `NULL` | The objects from gr_screen(), gr_extract() and gr_synthesise(). |
| `protocol` | `NULL` | The gr_protocol() the run was made under. Worth passing even when the other objects carry its pieces: the criteria as written are what a reader checks the decisions against. |
| `title` | `NULL` | A heading for the report. |
| `claims` | `NULL` | A gr_claims() result, or NULL to take the one the synthesis carries. It links the claim each sentence makes back to the studies meant to support it. No other section of the report makes that link. |
| `records` | `NULL` | A gr_records(). Adds the search itself to the report (which sources, with what query, on what date) and starts the flow counts at identification. |
| `calibration` | `NULL` | A gr_calibrate() result, to add a section saying how good the screening is: sensitivity, specificity, kappa, and how many eligible studies the screener threw away. |
| `answer` | `NULL` | A gr_answer from answer_document(), or a gr_corpus from gr_read_many(). |
| `open` | [`interactive()`](https://rdrr.io/r/base/interactive.html) | Open the report once it is written: in the RStudio viewer when the file is under tempdir(), and otherwise in the web browser. By default only in an interactive session. |
| `recall` | `NULL` | A gr_search_recall() result, to add how many of a set of papers already known to be relevant the search found, as relative recall with its interval, and which seeds it missed. |

Arguments {.table .map-args}

[Close](#map)

### `ag_task()`

A coding task

ag_task() says what a run should do: the repository and commit it starts
from, what to ask the model, and how to check the result.

[Help page](https://elkronos.github.io/harnessr/reference/ag_task.md)
[“A repository and a task” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#a-repository-and-a-task)

| Argument | Default | What it is |
|----|----|----|
| `repo` |  | A folder inside a git repository. It is only read. |
| `prompt` |  | What to ask the model, as you would ask a person. |
| `test` | `NULL` | How to check the result: NULL for no check, "testthat" to run testthat::test_dir("tests/testthat"), or the command itself as a character vector, run in the workspace. |
| `ref` | `"HEAD"` | The commit, branch or tag to start from. The run sees what is committed there. It leaves out uncommitted edits and untracked files without a warning, so commit first. |
| `id` | `NULL` | A short name for the task, used in the run's folder name. |
| `protected` | `NULL` | Paths the run may not change, on top of the policy's defaults (see ag_policy()). |
| `hidden` | `NULL` | Files the model never sees, written into the workspace only while the test gate runs: a named list of file contents, each name a path inside the repository. |
| `cluster` | `NULL` | The group the task belongs to, for experiment reports (see hr_experiment_report()); the task's id by default. |
| `replaced` | `c("remove", "keep")` | What to do with a file that a hidden one replaces: "remove" (the default) takes it out of the workspace before the model starts, so the visible tests are the rest of the suite; "keep" leaves it. |
| `family` | `NULL` | The kind of task, such as "bugfix" or "feature", or NULL. |
| `size` | `NULL` | The task's size, such as "small" or "large", or NULL; the rules controller can choose by it. |
| `tags` | `NULL` | Labels for reporting, such as "unstated_names" for a task whose tests call a function the prompt never names, or NULL. |
| `test_parse` | `c("testthat", "exit")` | How the result of the test command is read. "testthat" (the default) reads the last testthat summary line the command prints, \[ FAIL n \| WARN n \| SKIP n \| PASS n \]: a command that prints none is judged an error whatever its exit code, so the run can never pass. "exit" reads the exit code, for a command such as make test or pytest: 0 is a pass and anything else one failure. |

Arguments {.table .map-args}

[Close](#map)

### `ag_run()`

Run a coding task

ag_run() runs a task to one terminal state: it prepares a sandbox from
the task's commit, offers the model the tools, passes every tool call
through the policy, runs the tests when the model finishes and sends the
failures back for repair, and stops at the first cap reached.

[Help page](https://elkronos.github.io/harnessr/reference/ag_run.md) [“A
run” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#a-run)

| Argument | Default | What it is |
|----|----|----|
| `task` |  | An ag_task(). |
| `client` |  | A client that returns tool calls without running them, such as hr_client(model = "claude-sonnet-5-5", api = "messages") for Claude (it caches the repeated conversation) or hr_client(api = "chat"), or for offline runs hr_script_client() or hr_mock_client(). |
| `config` | `hr_config("laptop")` | A run configuration from hr_config(). |
| `model` | `NULL` | The model to ask; the configuration's model.actor, or the client's, when NULL. |
| `run_dir` | `NULL` | The run folder, new or empty. Required: a run writes its record there and nowhere else, and harnessr never deletes it. A folder under tempdir() is lost when R closes. |
| `sandbox` | `NULL` | The sandbox kind; the configuration's safety.sandbox when NULL, where "auto" is "container" for a real model and "copy" for an offline client. |
| `approve` | `NULL` | A function of (call, reason) that asks a person about a call the policy wants approved, for runs that are not automated. It returns TRUE to approve. |
| `keep_sandbox` | `FALSE` | Whether to keep the sandbox's folder after the run. |
| `allow_uncapped` | `FALSE` | Whether a run with a real model may run with its dollar cap switched off (budget.max_usd = Inf), or on a model with no registered price, whose cost the dollar cap cannot hold: the run's own, the one that writes its summaries (model.summarizer) or the reviewer's of approve_rules. |
| `...` |  | Passed to the sandbox, such as image for "container". |
| `approve_rules` | `NULL` | NULL (the default), or the exact commands you approve in advance, from ag_approve_rules(). |
| `deliver` | `c("patch", "branch")` | How a passed run hands its change over. "patch" (the default) leaves it in the run folder. "branch" also makes a new local branch, harnessr/\<run id\>, with one commit on the commit the run started from, by the committer harnessr. |

Arguments {.table .map-args}

[Close](#map)

### `ag_resume()`

Resume a stopped run

ag_resume() starts a run again from its last checkpoint: a new sandbox
at the commit the run started from (the base_commit of run.json, not
where the task's ref points now) with the checkpoint's patch applied,
the model's notes (scratch.file) and the tool output kept under
.harnessr/spill/ put back, the conversation as it was, and the caps less
what the run had used.

[Help page](https://elkronos.github.io/harnessr/reference/ag_resume.md)
[“Stopping, resuming and replaying” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#stopping-resuming-and-replaying)

| Argument | Default | What it is |
|----|----|----|
| `run_dir` |  | The run folder. |
| `client` |  | The client to continue with. |
| `config` | `NULL` | The original configuration or the one saved after profile selection. With either, or with NULL, the run uses the saved settings. |
| `allow_uncapped` | `FALSE` | As in ag_run(), asked for again on every resume. |
| `...` |  | Passed to the sandbox. An argument the sandbox does not take is refused (class gr_bad_setting) before anything in the run folder changes. |
| `approve` | `NULL` | As in ag_run(): the function that asks a person about a call the policy wants approved. |
| `keep_sandbox` | `FALSE` | Whether to keep the sandbox's folder after the run. |
| `approve_rules` | `NULL` | As in ag_run(), and like approve given again on every resume. |

Arguments {.table .map-args}

[Close](#map)

### `ag_replay()`

Replay a recorded run

ag_replay() runs a recorded run again with no model: the model's replies
come from the run's trace (hr_replay_client()), and the tools that
change files (bash, edit, create) run again in a fresh sandbox of the
kind the run was recorded in, at the commit it started from, while the
others hand back the observations recorded.

[Help page](https://elkronos.github.io/harnessr/reference/ag_replay.md)
[“Stopping, resuming and replaying” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#stopping-resuming-and-replaying)

| Argument | Default | What it is |
|----|----|----|
| `run_dir` |  | A run folder from ag_run() that ended without a resume. |
| `...` |  | Passed to the sandbox, such as image for "container". An argument the sandbox does not take is refused (class gr_bad_setting). |
| `sandbox` | `NULL` | The sandbox kind to replay in; the kind the run was recorded in (the sandbox of run.json) when NULL. |

Arguments {.table .map-args}

[Close](#map)

### `ag_notes()`

Notes that later runs can look up

ag_notes() opens a folder of notes about one repository, and makes it
the first time.

[Help page](https://elkronos.github.io/harnessr/reference/ag_notes.md)
[“Notes from earlier runs” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#notes)

| Argument | Default | What it is |
|----|----|----|
| `dir` |  | The folder of the notes. |
| `repo` | `NULL` | The repository they are about. Needed the first time. Give it again when the repository has moved. |
| `accept` | `NULL` | Who accepts a proposed note: "person", or "tests_passed" for the rule above. NULL keeps what the folder has, "person" at first. |
| `max_notes` | `NULL` | The most accepted notes to keep, or NULL for what the folder has, 100 at first. A lower number takes effect at once: the oldest notes the rule accepted are deleted until the rest fit. |

Arguments {.table .map-args}

[Close](#map)

### `ag_swarm()`

Run several coding agents at once

ag_swarm() runs a list of coding tasks, several at a time, under one
budget. Each task is an ordinary ag_run() in its own sandbox, from the
same commit. The agents work independently and do not talk to each
other. ag_swarm_combine() then checks that their patches work together.

[Help page](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
[“A first swarm, offline” in Swarms and teams of
agents](https://elkronos.github.io/harnessr/articles/swarms.html#first-swarm)

| Argument | Default | What it is |
|----|----|----|
| `tasks` |  | A list of ag_task()s with different ids, in one repository and from one commit. With a planner, one ag_task(). |
| `client` |  | The client every run uses, or a function of the task that returns one. With a planner, the function is also called with the task as you gave it, before it is divided. |
| `config` | `hr_config("automated")` | The hr_config() of every run, or a list of them by task id. Each needs a dollar cap, and safety.apply_patch off. |
| `dir` |  | The swarm's folder. |
| `max_usd` |  | The most the whole swarm may cost, in US dollars. At least the largest dollar cap of one run, and more than that with a planner. |
| `workers` | `2L` | Agents at a time, 1 to 4. |
| `model` | `NULL` | The model to ask, or NULL for each configuration's model.actor. |
| `sandbox` | `NULL` | As in ag_run(). |
| `deliver` | `c("patch", "branch")` | As in ag_run(). |
| `approve_rules` | `NULL` | As in ag_run(). |
| `planner` | `NULL` | An ag_swarm_planner(), or NULL when you divide the work. |
| `retry` | `character(0)` | Statuses to try again, such as "error" or c("error", "stopped"). |
| `worker_setup` | `NULL` | A function with no arguments, run once in each worker before its first run, or NULL. |
| `...` |  | Passed to every run's sandbox, such as image or memory. |

Arguments {.table .map-args}

[Close](#map)

### `ag_swarm_combine()`

Check that the patches of a swarm work together

Merges the patches of a swarm's tasks in a sandbox, runs a test on the
result and returns the verdict with the merged patch. It makes no model
call and never edits a patch.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
[“Putting the patches together” in Swarms and teams of
agents](https://elkronos.github.io/harnessr/articles/swarms.html#combine)

| Argument | Default | What it is |
|----|----|----|
| `swarm` |  | An ag_swarm() result, or the folder of one. |
| `tasks` | `NULL` | The ids of the tasks to merge, in order. NULL takes every task that ended "passed" or "submitted". |
| `test` | `NULL` | The test of the merged result: "testthat" or a command, as in ag_task(). NULL is for a swarm made with a planner: the test and the hidden tests of the task that was divided. |
| `test_parse` | `c("testthat", "exit")` | As in ag_task(). |
| `deliver` | `c("patch", "branch")` | "branch" also makes a branch in your repository when the test passed and nothing is missing; see Details. |
| `sandbox` | `NULL` | The sandbox kind, or NULL for the one the runs used. What a real model wrote runs only in a sandbox that isolates it, such as "container". |
| `...` |  | Passed to the sandbox, such as image or memory. |

Arguments {.table .map-args}

[Close](#map)

### `ag_swarm_planner()`

Let a model divide a task among agents

ag_swarm_planner() goes in the planner of ag_swarm(), or in place of the
parts of ag_swarm_arm(). For each task, a model then decides whether to
use one agent or several, how many, and what each does. It is off unless
you give it, and you set the most agents it may use.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
[“Let a model divide it” in Swarms and teams of
agents](https://elkronos.github.io/harnessr/articles/swarms.html#swarm-planner)

| Argument | Default | What it is |
|----|----|----|
| `max_agents` | `4L` | The most agents a task may be divided among: a whole number of 2 or more. |
| `model` | `NULL` | The planner's model, or NULL for the model that runs the task. |
| `client` | `NULL` | The planner's client, or NULL for the run's own. |

Arguments {.table .map-args}

[Close](#map)

### `ag_step()`

An agent as a step

ag_step() gives an agent one job and makes it a step for hr_flow() or
for an hr_chain() in a benchmark. Each agent can have its own model,
tools and limits. A chain run by hand takes one only without a trace of
its own.

[Help page](https://elkronos.github.io/harnessr/reference/ag_step.md)
[“Use agents as steps” in Building
workflows](https://elkronos.github.io/harnessr/articles/workflows.html#agents)

| Argument | Default | What it is |
|----|----|----|
| `name` |  | The step's name. |
| `job` |  | What the agent is to do, one string. |
| `model` | `NULL` | The agent's model, or NULL for the model.actor of config, or else the client's own. |
| `config` | `NULL` | An hr_config(), for a coding agent. One with safety.apply_patch on is refused. |
| `tools` | `NULL` | A list of hr_tool_fn() tools, for an agent that looks things up. |
| `max_usd` | `1` | The most one run of the step may spend, in US dollars. |
| `max_steps` | `8L` | The most requests an agent with tools may make. |
| `client` | `NULL` | A client for this agent alone, or NULL for the run's. |
| `task` | `NULL` | NULL, or a function of (input, ctx) that returns the ag_task() a coding agent works on. |
| `run_dir` | `NULL` | A folder for a coding agent's run folders, one for each time it runs, or NULL for a temporary one. |
| `max_input_chars` | `50000L` | The most characters given to the agent from the steps before it. |
| `start` | `c("commit", "patch")` | Where a coding agent starts: "commit", or "patch", the commit with the patch of the step before it applied. |
| `version` | `"0.0.1"` | The step's version, one string. The code of the tools that config names in tools.extra, and the texts of a prompt set of your own, as registered when the step is made, are part of the step's identity. |

Arguments {.table .map-args}

[Close](#map)

### `ag_team()`

Agents that work together

ag_team() lets agents from ag_step() send each other messages, in
rounds, within one budget. The team is a step, so it runs in hr_flow()
or in an hr_chain() of a benchmark, and can be compared there with one
agent. A chain run by hand takes a team only without a trace of its own.

[Help page](https://elkronos.github.io/harnessr/reference/ag_team.md)
[“Agents that work together” in Building
workflows](https://elkronos.github.io/harnessr/articles/workflows.html#teams)

| Argument | Default | What it is |
|----|----|----|
| `...` |  | The agents, each from ag_step() and named. At least two. |
| `shape` | `c("subagents", "peers", "network")` | Who sends to whom: see Shapes. |
| `links` | `NULL` | For a network, a data frame with columns from and to. |
| `rounds` | `3L` | The most rounds. |
| `max_usd` |  | The most the whole team may spend in one run, in US dollars. What is left is divided among the agents still to work in a round. |
| `task` | `NULL` | NULL, or a function of (input, ctx) that returns the ag_task() the coding agents work on. Without it, the step's input or the flow's item is used. |
| `run_dir` | `NULL` | A folder for the coding agents' run folders, or NULL for a temporary one. |
| `name` | `"team"` | The step's name. |
| `version` | `"0.0.1"` | The step's version, one string. |

Arguments {.table .map-args}

[Close](#map)

### `ag_flow_design()`

Let a model design a workflow

ag_flow_design() asks a model to put a workflow together for a task,
from parts you give. It may choose the parts, their order, the branches,
the loops, the teams and what each agent is asked to do. You see the
design first. Nothing runs until you run its flow, unless you set
approve = FALSE.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
[“Let a model design it” in Building
workflows](https://elkronos.github.io/harnessr/articles/workflows.html#design)

| Argument | Default | What it is |
|----|----|----|
| `task` |  | What to do: one string, or an ag_task() when a part is a coding agent. |
| `parts` |  | A named list of steps, from ag_step() or hr_step(). A design may use a part more than once. |
| `about` | `NULL` | What the parts do, a character vector named by part. An agent is described by its job when you say nothing. Every other step needs a line here. |
| `shapes` | `character(0)` | The team shapes a design may use: any of "subagents", "peers" and "network" (see ag_team()). None unless you give it. |
| `conditions` | [`list()`](https://rdrr.io/r/base/list.html) | A named list of functions of a step's input that return TRUE or FALSE, named so that a model understands them. |
| `max_agents` | `4L` | The most agents in a design. Members of teams and agents that check count too. |
| `max_steps` | `10L` | The most steps in a design. |
| `max_times` | `3L` | The most times a step may be done again. |
| `max_rounds` | `3L` | The most rounds of a team. |
| `max_usd` |  | The most the request and the flow may spend together, in US dollars. |
| `fallback` | `NULL` | What does the task when there is no design to use: a flow or another hr_arm(), or a step. NULL uses the first agent in parts. |
| `approve` | `TRUE` | TRUE returns the flow without running it. FALSE runs it at once. |
| `model` | `NULL` | The model that designs, or NULL for the client's own. |
| `client` | `NULL` | The client that is asked, and that runs the agents without one of their own. |
| `design` | `NULL` | A design to use in place of asking a model: a list, or a JSON file. |
| `save_to` | `NULL` | A file to write the design to, or NULL. |
| `name` | `"designed"` | The name of the flow or the step. |

Arguments {.table .map-args}

[Close](#map)

### `ag_policy()`

A run's tool policy

ag_policy() builds the rules every tool call passes before it runs. The
rules are checked in order, and the first that denies decides. A person
is asked only when a rule asks and none denies. A denied call is not
run; the model is told which rule denied it and why.

[Help page](https://elkronos.github.io/harnessr/reference/ag_policy.md)
[“The policy” in Coding agent safety: policy, sandboxes and
caps](https://elkronos.github.io/harnessr/articles/agent-safety.html#policy)

| Argument | Default | What it is |
|----|----|----|
| `protected` | `ag_protected_default()` | Paths a run may not change. A path ending in / covers everything under it. A leading ./ counts for nothing, and a backslash is read as a slash. |
| `network` | `FALSE` | Whether a network command asks a person (TRUE) instead of being denied (FALSE). |
| `max_denials` | `5L` | Denials after which the run stops: a whole number of 1 or more. |
| `automated` | `TRUE` | Whether no person is there to ask. |
| `rules` | [`list()`](https://rdrr.io/r/base/list.html) | Extra rules, each a function of (call, args, ctx) that returns NULL for no opinion or a list with decision and reason, named by its id, which may not be blank, used twice or the name of a rule above. |
| `allowlist` | `NULL` | NULL (the default) for no allowlist, or the command names a shell command may run, such as ag_command_allowlist(). |
| `new_tests` | `FALSE` | Whether the model may add test files of its own: the create tool may make a new tests/testthat/test-\*.R, though the rest of tests/ stays protected. ag_run() takes such files out before the hidden tests run and out of the patch. |

Arguments {.table .map-args}

[Close](#map)

### `ag_sandbox()`

Prepare a sandbox for a run

ag_sandbox() makes a fresh workspace from a git repository at a commit
and returns a sandbox the agent's tools run in.

[Help page](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
[“Sandboxes” in Coding agent safety: policy, sandboxes and
caps](https://elkronos.github.io/harnessr/articles/agent-safety.html#sandboxes)

| Argument | Default | What it is |
|----|----|----|
| `repo` |  | A folder inside a git repository. |
| `ref` | `"HEAD"` | The commit to start from. "HEAD" by default. |
| `kind` | `"copy"` | "copy", "container" or, on macOS, "seatbelt", or the name of a sandbox you registered with hr_register("sandbox", ...). "seatbelt" is the copy workspace with each command run under macOS's sandbox-exec (see ag_seatbelt_profile()): no network, no writes outside the workspace, and no reads of the files that usually hold credentials. |
| `dir` | `NULL` | Where to make the sandbox. A new temporary folder by default. |
| `...` |  | Passed to the sandbox's own function. |

Arguments {.table .map-args}

[Close](#map)

### `ag_audit()`

Audit runs for leaks and followed canaries

ag_audit() reads every run folder under path, finished or not, and
reports, per run, whether the value of a credential this session holds
appears in what the run kept (see hr_secrets_found()), which canaries
appear in what the model wrote and which only in what it saw, with the
run's status and denials.

[Help page](https://elkronos.github.io/harnessr/reference/ag_audit.md)
[“Auditing runs” in Coding agent safety: policy, sandboxes and
caps](https://elkronos.github.io/harnessr/articles/agent-safety.html#audit)

| Argument | Default | What it is |
|----|----|----|
| `path` |  | A run folder, or a folder of run folders at any depth. |
| `canaries` | `character(0)` | Marker strings to look for. |
| `loose` | `TRUE` | Whether files under path that belong to no run folder are searched too, a row per folder that holds some. FALSE reads run folders only. |

Arguments {.table .map-args}

[Close](#map)

### `ag_tool()`

Offer an R function to the agent as a tool

ag_tool() registers fn as a read-only tool. Name it in the run's
tools.extra setting (see hr_config()) and ag_run() offers it to the
model beside the built-in tools; the model may call it, and never sees
or edits its code.

[Help page](https://elkronos.github.io/harnessr/reference/ag_tool.md)
[“A read-only tool for the coding agent” in Extending
harnessr](https://elkronos.github.io/harnessr/articles/extending.html#tool)

| Argument | Default | What it is |
|----|----|----|
| `name` |  | The tool's name, as in hr_tool(). |
| `fn` |  | The function. A whole number above 2^53, which R's numbers may round, reaches it as text with every digit the model wrote. |
| `description` |  | What the tool does, for the model. |
| `args` | `NULL` | Optional, by argument name: a type ("string", "number", "integer", "boolean", or "array" of strings), or a full JSON schema as a list. A schema may carry a description of the argument. |
| `version` | `NULL` | The tool's version; a hash of fn's code by default. |
| `example` | `NULL` | Arguments the tool's conformance check calls it with, on a small repository made for the check, as a named list; optional. |

Arguments {.table .map-args}

[Close](#map)

### `ag_result()`

The result of a run

ag_result() reads the result of a run from its folder: the terminal
state, why it stopped, its failure kind (see "Failure kinds" in
ag_run()), the numbers, and the patch.

[Help page](https://elkronos.github.io/harnessr/reference/ag_result.md)
[“The run folder” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#the-run-folder)

| Argument  | Default | What it is                        |
|-----------|---------|-----------------------------------|
| `run_dir` |         | A run folder written by ag_run(). |

Arguments {.table .map-args}

[Close](#map)

### `ag_report()`

The report of an agent run

ag_report() writes one HTML page for a run: its terminal state and why
it stopped, the steps, calls and dollars, the test rounds, the patch,
and then the trace's report (hr_trace_html()) with every request and a
section for each type of typed event the run recorded, such as run
setup, tool calls, policy decisions, compactions, caps, guards, repair
rounds and checkpoints (see hr_trace_event()). ag_run() writes it to
report.html in the run folder.

[Help page](https://elkronos.github.io/harnessr/reference/ag_report.md)
[“What a run did” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#what-a-run-did)

| Argument | Default | What it is |
|----|----|----|
| `result` |  | An ag_result from ag_run() or ag_result(), or a run folder. |
| `path` | `NULL` | Where to write the page; report.html in the run folder when NULL. |
| `mask` | `TRUE` | Whether the run's own section masks key-shaped strings. TRUE by default. |

Arguments {.table .map-args}

[Close](#map)

### `ag_diagnose()`

Diagnose finished runs

ag_diagnose() reads every run folder under path (each folder holding a
result.json and the trace.json of ag_run()) and reports what went wrong
inside them, and where the steps, the time and the tokens went.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_diagnose.md) [“A
folder of runs” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#a-folder-of-runs)

| Argument | Default | What it is                                             |
|----------|---------|--------------------------------------------------------|
| `path`   |         | A run folder, or a folder of run folders at any depth. |

Arguments {.table .map-args}

[Close](#map)

### `ag_trace_mine()`

What a recorded agent run did

ag_trace_mine() reads one agent run's trace and reports what it did and
where it went wrong: how often the context was compacted, how much of
what compaction cut was mentioned again later, repeated tool results and
calls, the largest turns, whether the run neared its budget, streaks of
failures, and three surprises.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
[“One run in detail” in Coding agent: runs from task to
patch](https://elkronos.github.io/harnessr/articles/agent.html#one-run-in-detail)

| Argument | Default | What it is |
|----|----|----|
| `trace` |  | A trace from hr_trace() or hr_trace_read(), as ag_run() writes it. |
| `cut_actions` | `c("stubbed", "removed", "summarised")` | Which recorded actions of hr_context_removed() count as a tool result cut from the context: any of "stubbed", "removed" and "summarised" (folded into a summary). |

Arguments {.table .map-args}

[Close](#map)

### `ag_task_set()`

Versioned task sets

A task set is a frozen list of coding tasks that experiments are
measured on. ag_task_set() builds one from task specifications and gives
it a version, the first 12 characters of the hash of its content: change
a prompt, a test or a file and the set gets a new version.
ag_task_set_write() saves it as \<name\>-\<version\>.json, and
ag_task_set_read() reads it back and refuses a file whose content no
longer matches its version (class ag_task_set_changed).
ag_task_set_tasks() turns the specifications into ag_task()s.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
[“Task sets” in Experiments, calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#task-sets)

| Argument | Default | What it is                                      |
|----------|---------|-------------------------------------------------|
| `specs`  |         | A list of task specifications (not ag_task()s). |
| `name`   |         | The set's name: letters, digits, ., \_ and -.   |

Arguments {.table .map-args}

[Close](#map)

### `ag_experiment_runner()`

Agent runs as experiment runs

Makes the runner hr_experiment() calls for coding-agent runs: each arm
is an hr_config() (or an ag_edits_arm() or ag_swarm_arm(), which make
several runs of a task), each task an ag_task(), and each run an
ag_run() in the run folder the experiment gives it.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
[“Coding-agent runs as experiment runs” in Experiments, calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#agent-runner)

| Argument | Default | What it is |
|----|----|----|
| `client` |  | The client every run uses, or a function (arm, seed) that returns one, for arms that differ in model. |
| `model` | `NULL` | The model to ask, or NULL for each configuration's model.actor. |
| `sandbox` | `NULL` | The sandbox kind, as in ag_run(). Not to be given when the arms differ on safety.sandbox, for the same reason. |
| `...` |  | Passed to every run's sandbox, such as memory and cpus for "container" (see ag_sandbox() and ag_sandbox_size()). |

Arguments {.table .map-args}

[Close](#map)

### `ag_edits_arm()`

An experiment arm that edits its harness for each task

ag_edits_arm() makes an arm for hr_experiment(), run by
ag_experiment_runner(), that adjusts what the agent is told to the task
in front of it. It is for a study of whether that helps. Nothing else in
the package uses it, and nothing it learns is kept for the next task.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
[“An arm that edits its harness for each task” in Experiments,
calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#edits-arm)

| Argument | Default | What it is |
|----|----|----|
| `config` |  | The hr_config() every run starts from. |
| `model` | `NULL` | The editor's model, or NULL for the model that runs the task. |
| `client` | `NULL` | The editor's client, or NULL for the run's own. |

Arguments {.table .map-args}

[Close](#map)

### `ag_swarm_arm()`

An experiment arm in which several agents share a task

ag_swarm_arm() makes an arm for hr_experiment(), run by
ag_experiment_runner(), that gives each part of a task to a separate
agent and tests their patches together. It is for a study of whether
that beats one agent. The agents work independently: they do not talk to
each other.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
[“Is it better than one agent?” in Swarms and teams of
agents](https://elkronos.github.io/harnessr/articles/swarms.html#swarm-arm)

| Argument | Default | What it is |
|----|----|----|
| `config` |  | The hr_config() every part runs with. One with safety.apply_patch on is refused. |
| `parts` |  | The parts of each task: a list by task id, a function of the task, or an ag_swarm_planner(). See Parts. |

Arguments {.table .map-args}

[Close](#map)

### `ag_calibrate()`

Calibrate agent settings on your model

Runs in three steps, all inside dir, all under max_usd: Pairing check.
The base configuration runs the first pairing_tasks tasks once.

[Help
page](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
[“Calibration” in Experiments, calibration and
proposals](https://elkronos.github.io/harnessr/articles/experiments.html#calibrate)

| Argument | Default | What it is |
|----|----|----|
| `client` |  | The client, or a function (arm, seed) returning one. |
| `model` |  | The model to ask. |
| `tasks` |  | A list of ag_task()s, or an ag_task_set() (with repo for mined tasks). |
| `grid` |  | A named list of setting values to try, crossed, such as list(tools.catalog = "bash_only", repair.rounds = c(1, 5)), or a data frame with one row per arm. |
| `dir` |  | The calibration's folder. |
| `max_usd` |  | The budget for the whole calibration, in US dollars. |
| `base` | `NULL` | The configuration calibrated against; ag_reference_config() by default. |
| `seeds` | `1:3` | The seeds of the grid runs. Fewer than min_runs of them give estimates only, and no proposal to change anything. |
| `margin` | `0.1` | The equivalence margin for hr_experiment_report(). |
| `pairing_tasks` | `2L` | How many tasks the pairing check runs. |
| `sandbox` | `NULL` | The sandbox kind, as in ag_run(). |
| `workers` | `1L` | Runs at a time, as in hr_experiment(). |
| `repo` | `NULL` | The repository of an ag_task_set() mined with ag_mine_tasks(). |
| `worker_setup` | `NULL` | Run once on each worker session, as in hr_experiment(): register the model there with hr_register_model() when workers is above 1. |
| `min_runs` | `3L` | The fewest seeds for intervals, passed to hr_experiment_report(): a whole number, 2 or more. |
| `adjust` | `c("bonferroni", "none")` | How the labels allow for the several arms of the grid, passed to hr_experiment_report(): "bonferroni" (the default) or "none", which reads each arm on its own and proposes more often by chance as the grid grows. |
| `tasks_changed` | `c("error", "warning", "ignore")` | What to do when the calibration is run again with the same dir and a task has other content than the one first run under its id, passed to both hr_experiment() calls (the pairing check and the grid): "error" (the default) refuses, "warning" goes on with a warning of class hr_experiment_task_changed, which is shown although the calibration hides the experiments' other warnings, and "ignore" goes on silently. |
| `sandbox_args` | [`list()`](https://rdrr.io/r/base/list.html) | A named list of arguments for every run's sandbox, such as list(image = "my-image:1", memory = "6g") for "container" (see ag_sandbox() and ag_sandbox_size()). The pairing check uses them too. |

Arguments {.table .map-args}
