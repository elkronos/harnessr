# Saving and sharing runs

When you close R, the trace of a run and the table of a benchmark are
gone unless you save them. Pick the row that says what you want:

| You want to | You get | Function | Section |
|----|----|----|----|
| keep a run and replay it later | a JSON file | [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md) | [Trace files](#trace-files) |
| show a run to someone who has no R | an HTML page | [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md) | [A report of a run](#report) |
| keep a benchmark with the trace of each run | a JSON file | [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md) | [Keeping a benchmark](#keeping-a-benchmark) |
| list, find and compare many runs | a folder of JSON files | [`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md), [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md) | [A run store](#store) |
| query many runs with SQL | tables in a database | [`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md) | [Querying a store with SQL](#querying-a-store-with-sql) |

A trace file, and a page with the text of prompts and replies, hold what
you sent to the model. Share them as you would share the documents.

A coding-agent run writes a folder of its own (“The run folder” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)).
Its `trace.json` is a trace file like the ones here, so
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
and
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
take it.

If you read these files from another language, “Files harnessr writes”
has the rules of each format, with test values.

## Setting up

The examples run offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
plays the part of the model, and
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
gives the model id `"priced-mock"` a price, so the runs below have a
cost to record. `first` is one run of the `thorough` recipe on the
example report.

``` r

library(harnessr)

# Illustrative prices for a stand-in model. For a real model, use your
# provider's current prices.
hr_register_model("priced-mock", context_window = 128000, max_output = 4096,
                  input_usd = 2, output_usd = 8)
old <- hr_options(verbose = FALSE, embedder = "lexical")

cl <- hr_mock_client(function(messages, params) "Revenue was 45.2 million dollars.")
first <- answer_document(gr_example(), "What was revenue?", "thorough",
                         client = cl, model = "priced-mock")
```

## Trace files

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes the trace as JSON, the form
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
returns, and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
reads that file. The file holds every prompt and reply, so treat it as
you would the documents the run read. It also holds `utc_offset`, the
offset from UTC of the session that recorded the run, which
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
leaves out. The write goes to a temporary file that is then renamed, so
an interrupted save never leaves half a file. “Replaying a run” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
replays a run from its file with no key and no spend.

### Reading a saved trace

[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
turns the file back into a trace.
[`print()`](https://rdrr.io/r/base/print.html),
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
work on it as on the trace of a run in your session:

``` r

saved <- hr_trace()
invisible(hr_call(cl, "What was revenue in 2024?", trace = saved))
f <- tempfile(fileext = ".json")
hr_trace_save(saved, f)

back <- hr_trace_read(f)
class(back)
#> [1] "hr_trace_saved" "gr_trace"
hr_trace_summary(back)[, c("calls", "tokens_in", "tokens_out")]
#>   calls tokens_in tokens_out
#> 1     1        12         13
```

The counters come from the summary the file holds, so they match the
live trace, and `elapsed_s` matches it to 0.01 seconds. A trace read
back is the record of a run that has ended. Anything that would record
on it, such as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
or
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
stops with an error of class `gr_trace_readonly` before it sends a
request:

``` r

tryCatch(hr_call(cl, "And costs?", trace = back),
         gr_trace_readonly = function(e) "refused")
#> [1] "refused"
```

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
can save it again, to mask a copy with `mask_secrets = TRUE` in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md);
the copy keeps its `run_id`. When an
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
policy sent a request on the trace, the file also keeps the policy’s
state as `effort_state`, so
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
on the trace read back lists the raises the run made
([`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)).
A file written before `utc_offset` was saved has its local steps placed
by the offset its requests show; with no request, they cannot be placed,
and `elapsed_s` is the time the requests and local steps measured.
`back$tz` says which applies.

[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads only JSON. It does not read a trace saved with
[`saveRDS()`](https://rdrr.io/r/base/readRDS.html), since reading an
`.rds` file safely needs a reader that rebuilds the trace from plain
fields, which a later version will add. Until 1.0.0,
[`print()`](https://rdrr.io/r/base/print.html) and
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) keep
working on such a trace once you have loaded it with
[`readRDS()`](https://rdrr.io/r/base/readRDS.html) from a file you
trust.

## A report of a run

The examples here use a run held to one call. Its second request was
refused, and it recorded a signal, so the page has a refusal, a budget
stop and an event to show:

``` r

small <- hr_trace(governor = hr_governor(max_calls = 1))
one <- hr_call(cl, "What was revenue in 2024?", trace = small)
two <- hr_call(cl, "What was profit in 2024?", trace = small)
hr_signal("demo.sure", TRUE, small, item_id = "q1")
c(ok = two$ok, refused = two$refused)
#>      ok refused 
#>   FALSE    TRUE
```

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes a trace as one HTML file that any browser opens, with no R,
server or key needed to read it:

``` r

report <- hr_trace_html(small, path = tempfile(fileext = ".html"))
file.exists(report)
#> [1] TRUE
```

The page starts with the run’s id, start time, models, the version that
recorded it and the counts of masked strings, then the summary, the cost
by model, any refusals, budget stop and errors, one closed disclosure
per request and the events table
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
gives (“Events of a run” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).

Each type of typed event the run recorded with
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
such as tool calls, compactions and caps reached, gets a section of its
own. A reply from a model other than the one asked for adds a section
that names both; a dated snapshot of the same model, such as
`gpt-4o-2024-08-06`, counts as the same.

The file holds no JavaScript, images or remote resources. Key-shaped
strings are masked in every report, whatever `mask_secrets` in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
says.

If you let
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
choose the recipe, look for **Automatic reading choices**. Each row
shows the step, the recipe and the estimated token count and limit when
available. On replay you see a note that the reader reused the saved
choice. Open the original trace for the measurements.

By default the report leaves out prompts, replies, raw event details,
the actor names, and the paths and addresses the run was configured
with. The report keeps errors and refusal reasons as recorded, with
those names, paths and addresses replaced, and a provider’s error body
can quote the request: read the errors before you hand the file on. With
`text = "collapsed"` each prompt and reply sits in a closed disclosure,
and the file then holds all of them; share it as you would the prompts.
The function returns the path and opens nothing; open the file with
`utils::browseURL(report)`. `title` sets the page’s title and heading;
the default is `"harnessr trace <run_id>"`.

With `timeline = TRUE` each trace’s section gets a timeline under its
summary: a drawing of the run’s steps from left to right, with a bar for
each request (taller for more tokens), a row of marks for each type of
typed event it draws (tool calls, compactions, guards, run setup and
repair rounds) and the cost so far as a line. The drawing is inline SVG
with no script, each mark names its step when you hover over it, and the
tables below it hold the same facts. This run made two requests with a
tool call between them:

``` r

tooled <- hr_trace()
invisible(hr_call(cl, "Look up revenue in 2024.", trace = tooled))
hr_trace_event(tooled, "tool", name = "lookup_revenue", call_id = "call_1",
               status = "ok", observation = "45.2")
invisible(hr_call(cl, "What was revenue in 2024?", trace = tooled))
timed <- hr_trace_html(tooled, path = tempfile(fileext = ".html"),
                       title = "Revenue lookup", timeline = TRUE)
page <- readLines(timed, encoding = "UTF-8")
trimws(gsub("<[^>]+>", "", grep("<desc", page, value = TRUE, fixed = TRUE)))
#> [1] "2 request(s), 1 tool event(s) over 3 steps."
```

“The report and the timeline” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
reads the timeline of a coding-agent run.

Give it several traces and the page starts with a table of runs, one row
per trace, grouped by the arm each trace recorded in `meta$recipe`, then
a section for each trace. `x` can be a vector of paths, an unnamed list
of traces or paths, or a benchmark from
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
or
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
whose runs’ traces it reads. A parsed trace is a named list, so it
counts as one trace:

``` r

other <- hr_trace()
invisible(hr_call(cl, "What were costs?", trace = other, label = "ask"))
both <- hr_trace_html(list(small, other), path = tempfile(fileext = ".html"))
sum(grepl("<section>", readLines(both, encoding = "UTF-8"), fixed = TRUE))
#> [1] 2
```

A conversation gets a section of its own when you pass it as
`conversation`. The section lists the turns with their tags and tokens,
a column “in the last request”, and what each request carried: whole, as
a masked stub, inside a summary or quoted in a restart’s message. A
request sent before a restart keeps the masks it had then. A
conversation that keeps a ledger adds its items, with every status
written out. Turn and ledger text appear only with `text = "collapsed"`,
and writing the section sends nothing:

``` r

chat <- hr_conversation(cl, system = "Answer in one line.")
invisible(hr_say(chat, "What was revenue?"))
invisible(hr_say(chat, "And in 2023?"))
chat_page <- hr_trace_html(chat$trace, path = tempfile(fileext = ".html"),
                           conversation = chat)
any(grepl("Turns carried by request 2", readLines(chat_page, encoding = "UTF-8"),
          fixed = TRUE))
#> [1] TRUE
```

For the methods section of a paper,
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md)
writes what a run’s record says about how it was made as one paragraph:
the harnessr version, the models asked for and the models that answered,
the requests and tokens, the settings changed from their defaults and a
hash of each system prompt. Every statement in it comes from the record.

## Keeping a benchmark

The benchmark below, `quiz`, asks a stand-in model for four capitals,
five runs each. The stand-in spells one of them wrong:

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
```

Besides its rows, a benchmark holds the type of each column, the arms
and their hashes, the reference hash, the seed, and every run’s trace.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes the rows only.
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
writes all of it to one JSON file, and
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
reads the file back as an `hr_bench` that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
and
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
take as they take the original:

``` r

kept <- tempfile(fileext = ".json")
hr_bench_save(quiz, kept)
back <- hr_bench_read(kept)
identical(attr(back, "arms"), attr(quiz, "arms"))
#> [1] TRUE
identical(back$usd, quiz$usd)
#> [1] TRUE
class(attr(back, "traces")[[1]])
#> [1] "hr_trace_saved" "gr_trace"
```

Each column comes back with its type and its `NA`s, `param.` columns
included. The traces come back as
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads a saved trace, as records that take no new requests. The reader
parses JSON and refuses an `.rds` file, so opening a benchmark file
someone sent you runs none of its content.
[`?hr_bench_save`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
and “The benchmark file” below give the format.

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes a benchmark, saved or not, as one HTML page for a reader without
R: a table of runs grouped by arm, with each run’s status, calls, tokens
and cost, then each run’s trace. The page holds no score. “A report of a
run” above describes the rest of it:

``` r

page <- hr_trace_html(back, path = tempfile(fileext = ".html"))
file.exists(page)
#> [1] TRUE
```

## Rubric, validation and registration files

A judge leaves three kinds of file you can send to someone else. Each is
canonical JSON in the envelope “Files harnessr writes” describes, and
each reader computes the file’s SHA-256 again and refuses a file changed
since it was written.

| File | `format` | Written by | Read by | Described in |
|:---|:---|:---|:---|:---|
| A rubric, with any validation records attached | `"harnessr-rubric"` | [`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md) | [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md) | “Rubrics” in [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md) |
| A judge validation record | `"harnessr-judge-validation"` | [`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md) | [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md) | “Sharing a validation record” in [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md), and “The judge validation file” below |
| A judge registration | `"harnessr-judge-registration"` | [`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md) | [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md) | “Registering the claim” in [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md), and “The judge registration file” below |

A hash shows that a file has not changed since someone wrote it; it does
not show who wrote it.
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
therefore refuses a validation record read from a file unless you pass
`trust = TRUE` or run the judge again with
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md).
“Sharing a validation record” in
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
shows each way. A store keeps these records too, on its heldout side
(“Two sides” below).

## A run store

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
#> 1 run_20261231163910.618_e4a1af revenue, thorough     1      0  0.001318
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
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).
Here it is `quiz`, the benchmark from “Keeping a benchmark” above:

``` r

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

The store keeps no row for the benchmark’s own trace: its counters are
its runs’ counters added up, so `sum(hr_store_runs(store)$spent_usd)`
counts each run once.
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
#> 1 reference 2026-12-31 16:39:13
tryCatch(hr_store_put(store, capitals),
         hr_store_wrong_side = function(e) "refused: a reference belongs on the heldout side")
#> [1] "refused: a reference belongs on the heldout side"
```

Keep the two directories apart and give the step that scores the paths
of both. A rubric that carries judge validation records is split: put it
in a runs store and the rubric is written without them, with a warning;
put it in a heldout store and each record is written there, linked to
the rubric by `rubric_sha256`.

A validation record, a judge registration, an admission or a contrast
registration read back has `origin = "file"` and the `record_sha256` it
was put with. A judge registration read back goes to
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

Two objects of the document layer go into a store the same way. Others,
such as a
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
result, are refused with `hr_store_unknown_kind`.

- A
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  result belongs on the runs side. The store keeps its summary rows, one
  per document, each with the document’s name, the answer text (and the
  premise, when the recipe checks premises), the status, counts and
  cost. A store you share therefore holds the model’s answers. The
  answer objects with their sources, the traces and the document text
  stay out, and the corpus store the run wrote keeps its own files and
  keys.
- A label sheet from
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

### Kinds of your own

A package adds its own objects to the store with
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
called from its `.onLoad()`. Give it the class, a `to_record()` function
that turns an object into a data frame of rows, an optional
`from_record()` that rebuilds the object from them, the side and a name.
The store writes the rows under `objects/<name>/`, with the type of
every column, and checks their hash like any record:

``` r

hr_register_store_kind(
  "wordtally",
  to_record = function(x) x$rows,
  from_record = function(rows) structure(list(rows = rows), class = "wordtally"),
  side = "runs", name = "word_tally")
tally <- structure(list(rows = data.frame(word = c("revenue", "costs"), n = c(3L, 1L))),
                   class = "wordtally")
kinds <- hr_store(file.path(tempdir(), "harnessr-kinds-store"))
tally_uid <- hr_store_put(kinds, tally)
identical(hr_store_get(kinds, tally_uid), tally)
#> [1] TRUE
hr_unregister_store_kind("word_tally")
```

Call
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
from the package’s `.onUnload()`. harnessr keeps a registration after
the package that made it unloads, so without it the next load, or a
`devtools::load_all()`, is refused with `hr_store_kind_exists`. A name
or class registered twice, or one of the store’s own kinds, is refused
the same way. The files of an unregistered kind stay in the store, and
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
refuses them with `hr_store_unknown_kind` until the package that
registers the kind is loaded again.
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
with `kind` still lists the kinds you name.

### Masking

[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
with `mask = TRUE` masks key-shaped strings in every run and benchmark
the store writes, as
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
does under `mask_secrets = TRUE` in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
and records the count in `masked`. The default is
`hr_options("mask_secrets")`, which is `FALSE`. Each step keeps the
replay key it recorded from the prompt as it was sent, so a masked run
still replays. A step recorded before replay keys existed is looked up
by its prompt; when masking changed such a prompt, the run is stored
with `replayable = FALSE` and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
refuses it. A record such as a validation record is written unchanged,
since masking would change what its hash covers, and a masked store
refuses one that holds a key.

A store with `content = "full"`, the default, keeps every prompt and
reply. If the runs read personal data, the store holds personal data. To
erase a run, delete `runs/<uid>.json` and `steps/<uid>.json` for every
snapshot and every copy of it. Each snapshot is a full copy, and so is
the same trace put under another `name` or `tags`, which is a run of its
own with no `supersedes`. All of them share the run’s `run_id`, so
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
with `all = TRUE` and `run_id = id` lists them. A benchmark cannot lose
one run:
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
The store refuses records (rubrics, registrations, reports and every
heldout record), since each holds text, ids or a hash of its content.

The store is not anonymous. Item, cluster and arm names, run ids, and
the `name` and `tags` you pass to
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
are written as you give them, so keep personal data out of them. An
arm’s version, the scorer’s name and row names you set are dropped. The
numbers are kept exactly, and a token count can still tell someone who
knows the prompts which run is which.

`content = "hashed"` is reserved for a later version and refused with
`hr_store_not_yet`.

### The writer guard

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
the envelope “Files harnessr writes” below describes, with `format`
`"harnessr-store"`. Each object is one canonical JSON file named by its
uid, with `format` `"harnessr-store-object"`:

| File | What it holds |
|----|----|
| `runs/<uid>.json` | a run’s fields, actor, settings, counters and cost |
| `steps/<uid>.json` | the steps of a run |
| `benches/<uid>.json` | a benchmark |
| `objects/<kind>/<uid>.json` | a record or another object |

A uid is the SHA-256 of the file without `uid`, `stored_utc` and
`harnessr`:

- In these files, and so in what a uid covers, every `/` is written as
  it is, one after a `<` too.
- A run header holds `steps_sha256`, the hash of its steps file, so a
  run’s uid covers its steps. The hash of the steps file leaves out that
  field.
- A benchmark’s uid leaves out `child_uids`, its runs’ uids.

Every reader computes the uid again, so a file changed after it was
written is refused with an error of class `hr_store_corrupt`. A file
from a newer harnessr is refused with `hr_store_newer`. Every write goes
to a temporary file that is then renamed, so several processes can write
to one store at once and a reader never sees half a file.

## Querying a store with SQL

The directory stays the record. To query it with SQL, copy it into a
database with
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
which takes a DBI connection. harnessr’s tests use SQLite through the
RSQLite package, and the schema also runs on PostgreSQL; MySQL, MariaDB
and SQL Server refuse its keys on text columns. The first import creates
the tables. Each run, benchmark or record then goes in its own
transaction, so an import that fails partway keeps the objects before
the failure and nothing of the one that failed. An object the database
already holds is skipped: import again after each
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
and only the new objects go in.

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
returns it as the directory does. Importing or reading a package’s kind
needs that kind registered.

`runs` holds every snapshot, as `hr_store_runs(all = TRUE)` returns
them: a trace you put again after more calls has a row for each put, and
`steps` repeats the earlier steps under the later uid. A `SUM()` over
all of `runs` counts that run once per put. The query above keeps the
latest snapshot of each run, as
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
permissions “The writer guard” above describes. Put each side in its own
schema, let one role import each, and let the scoring step read both:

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

## Next

- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  reading a run back: what it did, the report and its timeline, what it
  cost and why it failed.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  limits, the cache and replaying a run from its trace.
- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  what a trace records, and the events of a run.
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  benchmarks, the report and drift.
- [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md):
  rubrics, validation records, human scores and admitting a judge.
- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  the folder a coding-agent run writes, with its trace.
- [`?hr_store`](https://elkronos.github.io/harnessr/reference/hr_store.md),
  [`?hr_store_import`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
  [`?hr_register_store_kind`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
  [`?hr_bench_save`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  and
  [`?hr_trace_html`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md):
  the full rules.

## Files harnessr writes

The files you save to share, added after 0.7.0, have two things in
common: one way of writing JSON, and one envelope around the content.
With the rules and test vectors below, a program in another language can
write the same bytes and check a file’s SHA-256.

| File | `format` | Described in |
|----|----|----|
| rubric, the first of these formats | `"harnessr-rubric"` | “Rubrics” in [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md), with a test vector of its own |
| benchmark | `"harnessr-bench"` | below |
| judge validation | `"harnessr-judge-validation"` | below |
| judge registration | `"harnessr-judge-registration"` | below |
| the files of a store | `"harnessr-store"`, `"harnessr-store-object"` | “The store’s files” above |

A trace saved with
[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
and a cache entry keep their older formats. The working files of a run
are plain JSON without the envelope: `run.json` of a coding run,
`experiment.json` of an experiment and the `progress.jsonl` of
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md).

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
  writes numbers: `3`, `0.1`, `0.3333333333333333`, `1e+15` and `1e-07`.
  A whole number below 1e15 in size comes out in full, with no decimal
  point. From 1e15 up it can take an exponent: Python’s integer `10**15`
  is written `1e+15`, and `10**15 + 1` is written `1000000000000001`.
  Minus zero is `0`. `NaN` and infinite numbers have no canonical form.
- Strings are UTF-8, with each CRLF changed to LF. `"` is written `\"`,
  `\` is `\\`, backspace, form feed, line feed, carriage return and tab
  are `\b`, `\f`, `\n`, `\r` and `\t`, and the other control characters
  below U+0020 are `\u00XX` with lowercase hex. A `/` straight after a
  `<` is written `\/`, so `</b>` is `<\/b>`. Every other character, any
  other `/` and non-ASCII text included, is written as its UTF-8 bytes,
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
 "class":["hr_bench","data.frame"],"format":"harnessr-bench","harnessr":"0.8.0",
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
`reference_hash`, `split`, `scorer`) are left out. A benchmark whose
reference or arms had another hash in an earlier version also has the
attribute `hashes_before`, with those hashes.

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
- `clustered`: written only when the validation was given `cluster`. An
  array of objects with `statistic`, `estimate`, `lower`, `upper` and
  `clusters`. It is part of `record_sha256`, not of `hash`.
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
`fe8b3b7640b16bbdda6961daabb16844f1f9eb290a7d818c68334e7b07cf7fff`.
Outside harnessr, `sha256sum` on the text gives the same hash, and so do
Python’s `json.dumps(table, sort_keys=True, separators=(",", ":"))` and
`hashlib.sha256`; the package’s tests check the same vector.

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
text. Outside harnessr, `sha256sum` on the text gives each hash, and the
package’s tests check the same vectors.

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

A slash after a `<`, and other slashes:

``` r

list(tag = "<b>x</b>", end = "a / b <br/>")
```

``` json
{"end":"a / b <br/>","tag":"<b>x<\/b>"}
```

SHA-256:
`3893fe72e141ed58a44d872c4d7bc4e86d55be5d2653a3dab8b168cb1d180e5b`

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
