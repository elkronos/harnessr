# What a run did

A run leaves a trace: every request, and every event between the
requests. You can question it long after the run, on a machine with no
API key, because none of the functions below calls a model.
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
turns a saved trace file back into a trace (“Later and elsewhere”), and
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
takes a folder of runs.

| Question | Function | Section |
|----|----|----|
| What did a document run send, cost and decide? | [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md), [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md), [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md) | A document run |
| What happened, in order? | [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md), [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md) | What did it do? |
| What did the harness decide, and what did the run start with? | [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md) | What did it do? |
| Can I see it on a page? | [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md) with `timeline = TRUE` | The report and the timeline |
| What did it cost? | [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md), [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md) | What did it cost? |
| What would a prompt cache have saved? | [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md), [`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md) | What did it cost? |
| Which modules were on, and did they fire? | [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md), [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md), [`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md) | What did each module change? |
| What did a compaction cut? | [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md) | What did each module change? |
| What would another context strategy have sent? | [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md), [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md) | Another context strategy, offline |
| Why did it fail? | `res$failure_kind`, [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md), [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md) | Why did it fail? |

Most examples read a coding-agent run, because one such run records most
types of event: its setup, tool calls, policy decisions, a compaction,
checkpoints, the test gate and its repair rounds. The functions that
start with `hr_` belong to the core and read any trace, whichever code
wrote it. Those that start with `ag_` are for coding-agent runs.

## Setting up

Everything runs offline. A stand-in plays the model, and
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
gives the model id `"priced-mock"` prices, so each run has a cost to
read. The coding-agent chunks need git; where git is missing they are
skipped.

``` r

library(harnessr)

# Illustrative prices for a stand-in model, in US dollars per million tokens.
hr_register_model("priced-mock", context_window = 128000, max_output = 4096,
                  input_usd = 2, output_usd = 8,
                  cached_input_usd = 0.2, cache_write_usd = 2.5)
old <- hr_options(verbose = FALSE)
```

## A document run

Ask one question about the example report and keep the trace that comes
back:

``` r

ans <- answer_document(gr_example(), "What was revenue in 2024?", "thorough",
                       client = hr_mock_client("Revenue was 45.2 million dollars."),
                       model = "priced-mock", max_tokens = 400)
hr_trace_requests(ans$trace)[, c("step", "label", "tokens_in", "tokens_out")]
#>   step      label tokens_in tokens_out
#> 1    4 map.answer       402         13
#> 2    5 map.answer       416         13
#> 3    6     reduce       138         13
```

Each row is one request. The reader sent one for each chunk of the
report, and the last one merged their replies into the answer. What did
they cost, and what else happened between them?

``` r

hr_trace_cost(ans$trace)[, c("model", "calls", "paid_in", "paid_out", "usd")]
#>         model calls paid_in paid_out      usd
#> 1 priced-mock     3     956       39 0.002224
hr_trace_events(ans$trace)[, c("step", "label", "note")]
#>   step     label note
#> 1    1    ingest <NA>
#> 2    2   segment <NA>
#> 3    3 preflight <NA>
```

The events took steps 1 to 3: reading the file, cutting it into chunks,
and the check of the limits before the first request.
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
lists the choices harnessr made for you. This run has none, because you
named the recipe; the next example lets harnessr choose. For a page you
can open in a browser or send to someone, write the trace as HTML:

``` r

page <- hr_trace_html(ans$trace)
basename(page)
#> [1] "file1b8cc366c6ecc.html"
```

### Which recipe did the reader use?

Ask two questions about the same report and keep both decisions on one
trace. This example uses a fixed reply so you can inspect the choices
offline. The reply is wrong for 2023, when revenue was 38.7 million. Use
the trace to check the route and the report itself to check the answer.

``` r

reading <- hr_trace()
client <- hr_mock_client("45.2 million dollars")
questions <- c("What was revenue in 2024?", "What was revenue in 2023?")
for (q in questions) {
  answer_document(gr_example(), q, client = client, trace = reading)
}
choices <- hr_decisions(reading)
choices[choices$point == "auto_recipe", c("step", "choice", "reason")]
#>   step choice                  reason
#> 1    2   fast 523 tokens, limit 50000
#> 2    7   fast 523 tokens, limit 50000
reading_page <- hr_trace_html(reading)
```

Open `reading_page` in a browser and find **Automatic reading choices**.
Both questions use `fast` because the example fits within the token
limit. If the model’s input limit is unknown, the reader chooses
`thorough`. If your tokenizer fails, the run can stop before the reader
chooses a recipe. The report marks missing measurements as unknown. A
replay uses the saved choice. Check the original trace for the
measurements.

### The same readers on a core trace

A trace of your own calls reads the same way. This one holds one
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and one event recorded by hand.

``` r

small <- hr_trace()
ans <- hr_call(hr_mock_client(function(messages, params) "Revenue was 45.2."),
               "What was revenue?",
               model = "priced-mock", trace = small, label = "ask")
hr_trace_event(small, "tool", name = "lookup_revenue", call_id = "call_1",
               status = "ok", observation = "45.2")
hr_trace_events(small)[, c("step", "label", "note")]
#>   step      label                      note
#> 1    2 event.tool lookup_revenue call_1: ok
hr_trace_requests(small)[, c("step", "label", "tokens_in", "tokens_out")]
#>   step label tokens_in tokens_out
#> 1    1   ask         7         10
hr_trace_cost(small)[, c("model", "calls", "paid_in", "paid_out", "usd")]
#>         model calls paid_in paid_out     usd
#> 1 priced-mock     1       7       10 9.4e-05
```

## A coding-agent run

The rest of this guide reads a run of the coding agent. When the model
says it is done, the harness runs the tests: that check is the test
gate. If the tests fail, a repair round sends the failure back to the
model.

``` r

config <- hr_config("automated", context.max_tokens = 4000)
```

The repository is the one from
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
with a long notes file added so that the context fills.
`context.max_tokens = 4000` is far below the default of 240,000, so that
a compaction fires in a run this short.

``` r

make_repo <- function(files) {
  dir <- tempfile("toy-")
  for (f in names(files)) {
    dir.create(dirname(file.path(dir, f)), recursive = TRUE, showWarnings = FALSE)
    writeLines(files[[f]], file.path(dir, f))
  }
  git <- function(...) system2("git", c("-C", dir, ...), stdout = FALSE, stderr = FALSE)
  git("init", "--quiet")
  git("add", "-A")
  git("-c", "user.name=you", "-c", "user.email=you@example.org", "commit", "--quiet",
      "-m", "start")
  dir
}
repo <- make_repo(list(
  "R/a.R" = "f <- function(x) x + 0",
  "NOTES.md" = c("# Notes", paste("Line", 1:150, "of the notes: f() feeds the billing report.")),
  "tests/testthat/helper-load.R" =
    "for (f in list.files('../../R', full.names = TRUE)) source(f)",
  "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))"))
task <- ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one")
```

The script reads the notes, reads the code, reads the notes again, makes
a wrong edit and says it is done. The tests fail, the failure goes back,
and the second edit is right.

``` r

call <- function(id, name, ...) {
  list(id = id, name = name, arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
}
edit <- function(id, old, new) {
  list(reply = "", tool_calls = list(call(id, "edit", path = "R/a.R",
                                          old_text = old, new_text = new)))
}
view <- function(id, path) list(reply = "", tool_calls = list(call(id, "view", path = path)))

model <- hr_script_client(list(
  view("c1", "NOTES.md"), view("c2", "R/a.R"), view("c3", "NOTES.md"),
  edit("c4", "x + 0", "x + 2"), "I changed f().",
  edit("c5", "x + 2", "x + 1"), "Fixed."))

runs <- tempfile("runs-")
dir.create(runs)
res <- ag_run(task, model, config, model = "priced-mock",
              run_dir = file.path(runs, "repaired"))
res
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   7 steps, 7 model calls, 0.044976 US dollars spent
#>   test rounds: failed, passed
#>   patch: 7 lines
#>   folder: /tmp/RtmpcrI2AV/runs-1b8cc260871d/repaired
tr <- res$trace
```

`res$trace` is the trace. The run folder holds the same trace as
`trace.json`; “Later and elsewhere” reads it back.

## What did it do?

Printing the trace gives the counts: requests, tokens, the steps by
label, the cost and where the time went.
[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
returns the same numbers as one row of a data frame, to bind with other
runs.

``` r

tr
#> <gr_trace add-one-20261231-163716-1b8cc3cd2acb2>  49 steps, 7 model calls, 21876 in / 153 out tokens, 0 error(s)
#>   steps: agent.step.1 x1, agent.step.2 x1, agent.step.3 x1, agent.step.4 x1, agent.step.5 x1, agent.step.6 x1, agent.step.7 x1, event.checkpoint x7, event.compaction x1, event.guard x2, event.policy x5, event.repair x3, event.setup x19, event.tool x5 
#>   cost: $0.0450 across priced-mock, prices as of 2026-12
#>   time: 2.88 s (requests 0%, local 8%, overhead 91%)
#>   usage: estimated locally for 100% of requests (the provider reported none)
#>   actor: purpose = agent run 
#>   started: 2026-12-31T16:37:16.203Z
hr_trace_summary(tr)[, c("calls", "steps", "tokens_in", "tokens_out", "errors", "elapsed_s")]
#>   calls steps tokens_in tokens_out errors elapsed_s
#> 1     7    49     21876        153      0      2.88
```

`as.data.frame(tr)` lists the requests (“The trace” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).
[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
lists everything else, one row each, in the order it happened. The first
rows of this run are its setup events, one for each setting the agent
records at its start; here are the rest.

``` r

ev <- hr_trace_events(tr)
ev[ev$label != "event.setup", c("step", "label", "note")]
#>    step            label                                    note
#> 20   21     event.policy             allow: view (default_allow)
#> 21   22       event.tool                             view c1: ok
#> 22   23 event.checkpoint        checkpoint checkpoint.rds#step-1
#> 23   25     event.policy             allow: view (default_allow)
#> 24   26       event.tool                             view c2: ok
#> 25   27 event.checkpoint        checkpoint checkpoint.rds#step-2
#> 26   29     event.policy             allow: view (default_allow)
#> 27   30       event.tool                             view c3: ok
#> 28   31 event.checkpoint        checkpoint checkpoint.rds#step-3
#> 29   32 event.compaction clear_tool_outputs: 3411 to 1865 tokens
#> 30   34     event.policy             allow: edit (default_allow)
#> 31   35       event.tool                             edit c4: ok
#> 32   36 event.checkpoint        checkpoint checkpoint.rds#step-4
#> 33   38      event.guard                       test_gate: failed
#> 34   39     event.repair                         round 1: failed
#> 35   40     event.repair                          round 2: start
#> 36   41 event.checkpoint        checkpoint checkpoint.rds#step-5
#> 37   43     event.policy             allow: edit (default_allow)
#> 38   44       event.tool                             edit c5: ok
#> 39   45 event.checkpoint        checkpoint checkpoint.rds#step-6
#> 40   47      event.guard                       test_gate: passed
#> 41   48     event.repair                         round 2: passed
#> 42   49 event.checkpoint        checkpoint checkpoint.rds#step-7
```

Read down the `note` column: three views, a compaction that cut the
history by almost half, an edit, a test gate that failed, a second edit,
and a gate that passed. The step numbers missing from the list are the
requests.

Each row labelled `event.<type>` is a typed event. There are ten types:

| Type | Recorded when | Main fields |
|----|----|----|
| `setup` | the run starts, one per recorded setting | `key`, `value`, `source` |
| `profile` | a run chooses a registered profile | `name`, `by` |
| `tool` | a tool call returns | `name`, `call_id`, `status`, `observation` |
| `policy` | the policy rules on a tool call | `action`, `decision`, `rule` |
| `compaction` | a context strategy changes the history | `strategy`, `tokens_before`, `tokens_after` |
| `guard` | a guard fires, the test gate included | `guard`, `outcome` |
| `repair` | a round of the test gate starts or ends | `round`, `outcome`, `tests_failed`, `tests_passed`, and `verifier` when the tests passed and that verifier did not |
| `checkpoint` | the run saves its state | `ref` |
| `cap` | a cap is reached | `limit`, `value` |
| `parameter` | a model changes a setting it may change | `key`, `old`, `new`, `bound` |

The coding agent records them for you. A loop of your own records one
with
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md);
[`?hr_trace_event`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
gives every field.

[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
keeps only the events that are choices, and says who made each one and
which setting governs it. Requests refused by the governor, the object
that holds the run’s limits
([`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)),
are listed after them. The setup rows answer “what did this run start
with”: one row for each setting the run records at its start, with where
its value came from. Not every setting is recorded:
`context.max_tokens`, set above, is not. `config.rds` in the run folder
holds the whole configuration.

``` r

dec <- hr_decisions(tr)
some <- c("model.actor", "context.strategy", "budget.max_usd")
dec[dec$point == "setup" & dec$config_key %in% some, c("point", "choice", "reason", "actor")]
#>    point                                choice            reason   actor
#> 1  setup             model.actor = priced-mock from the argument    user
#> 9  setup context.strategy = clear_tool_outputs  from the default harness
#> 15 setup                    budget.max_usd = 3  from the default harness
dec[dec$point != "setup", c("step", "point", "choice", "reason", "config_key")]
#>    step            point             choice
#> 20   32       compaction clear_tool_outputs
#> 21   38 guard: test_gate             failed
#> 22   47 guard: test_gate             passed
#>                                              reason       config_key
#> 20 context reached the trigger: 3411 to 1865 tokens context.strategy
#> 21                              1 failed, 0 passed.    repair.rounds
#> 22                                        1 passed.    repair.rounds
```

A run can also carry signals, advisory numbers such as the model’s
stated confidence when `oversight.self_confidence` is on.
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
lists them; this run recorded none. See “Signals” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md).

## The report and the timeline

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes the run as one HTML file that opens without R. With
`timeline = TRUE` it has a drawing of the run from left to right, under
the summary.

``` r

page <- hr_trace_html(tr, timeline = TRUE, path = tempfile(fileext = ".html"))
file.exists(page)
#> [1] TRUE
html <- paste(readLines(page), collapse = "\n")
regmatches(html, regexpr("<desc id=\"timeline[^<]*", html))
#> [1] "<desc id=\"timeline-1-d\">7 request(s), 5 tool event(s), 1 compaction event(s), 2 guard event(s), 19 setup event(s), 3 repair event(s) over 49 steps."
```

The compaction and the two test gates stand out among the tool calls.
Policy decisions and checkpoints are in the tables only. “A report of a
run” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
explains each row of the drawing. Open the page with
`utils::browseURL(page)`.

The default, `text = "none"`, leaves every prompt and reply out of the
page; `text = "collapsed"` puts them in, folded shut. “A report of a
run” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
covers both, several traces on one page and what is safe to share.

A coding-agent run already has a page: `report.html` in its run folder,
which
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
rebuilds. That page has no timeline. Call
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
as above to get one.

### Which replies ran over target?

Use a saved trace or the trace from the coding example. First look up
the labels. Then try a target of 300 output tokens per request of the
model and 150 for the first request. These numbers illustrate the
comparison. Choose yours by checking what it took to solve similar
tasks.

``` r

unique(hr_trace_targets(tr)$label)
#> [1] "agent.step.1" "agent.step.2" "agent.step.3" "agent.step.4" "agent.step.5"
#> [6] "agent.step.6" "agent.step.7"
targets <- c(agent.step = 300, agent.step.1 = 150)
replies <- hr_trace_targets(tr, targets)
replies[, c("label", "status", "tokens_out", "target", "excess", "cut_off")]
#>          label status tokens_out target excess cut_off
#> 1 agent.step.1     ok         19    150      0   FALSE
#> 2 agent.step.2     ok         17    300      0   FALSE
#> 3 agent.step.3     ok         19    300      0   FALSE
#> 4 agent.step.4     ok         43    300      0   FALSE
#> 5 agent.step.5     ok          7    300      0      NA
#> 6 agent.step.6     ok         43    300      0   FALSE
#> 7 agent.step.7     ok          5    300      0      NA
setdiff(names(targets), replies$matched)
#> character(0)
```

The last line lists targets that matched no row. Check for a typo or a
stage that never ran. A positive `excess` means the reply used more
tokens than you planned. A cutoff can happen even below the target.
Check the answer or rerun the task’s tests before deciding to shorten
future replies. A cached reply keeps its original length. Use
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
to check spending.

For a `map_reduce` reader, try `c(map.answer = 160, reduce = 500)`. Each
chunk gets its own row. Ten chunks can each stay within 160 tokens and
together use 1,600. Neither the model nor the governor sees the targets.
You can change them without rerunning the task.

To set limits for the next run, choose the setting that fits the job.

- [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md):
  in
  `gr_read_spec("map_reduce", max_chunk_tokens = 160, max_answer_tokens = 500)`,
  the reader requests separate limits for chunk replies and the answer.
- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md):
  in
  `hr_config("automated", budget.max_steps = 6, budget.max_calls = 12, model.initial_output_tokens = 500, guards.continue_truncated = FALSE)`,
  the coding loop can take at most six turns. One turn may need several
  requests. Turning off continuation prevents automatic retries for
  truncated replies.
- A reasoning model may require a larger output allowance than you ask
  for. On a trace with `max_output_tokens = 500` in
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
  the governor refuses a request that would carry a larger cap. It does
  not shorten the request. See
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
  for run totals.

## What did it cost?

[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
gives a row per model: the calls, the tokens paid for and the cost at
the prices registered for the model.

``` r

hr_trace_cost(tr)[, c("model", "calls", "paid_in", "paid_out", "usd", "priced")]
#>         model calls paid_in paid_out      usd priced
#> 1 priced-mock     7   21876      153 0.044976   TRUE
```

[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)
gives a row per request, with when it started and the tokens it carried.
The list columns `prompt` and `tools` hold what was sent.

``` r

req <- hr_trace_requests(tr)
req[, c("step", "label", "at_s", "tokens_in", "tokens_out", "cached_in")]
#>   step        label  at_s tokens_in tokens_out cached_in
#> 1   20 agent.step.1 0.000      1509         19        NA
#> 2   24 agent.step.2 0.175      3138         17        NA
#> 3   28 agent.step.3 0.319      3173         19        NA
#> 4   33 agent.step.4 0.490      3256         43        NA
#> 5   37 agent.step.5 0.684      3309          7        NA
#> 6   42 agent.step.6 1.787      3719         43        NA
#> 7   46 agent.step.7 1.882      3772          5        NA
```

The prompt grows from request to request, so most of each prompt repeats
the one before. A provider’s prompt cache charges less for that repeated
prefix.
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
replays the recorded requests against such a cache and prices each one.
`prices` is a model id with registered prices, or a list of four prices
per million tokens. A request that failed with no tokens used is left
out. One answered from a response cache or a replay is priced as if it
had been sent: drop the rows where `cached` is `TRUE` to leave them out.

``` r

sim <- hr_cache_sim(req, "priced-mock")
sim[, c("step", "prompt_tokens", "hit_tokens", "write_tokens", "plain_tokens", "usd")]
#>   step prompt_tokens hit_tokens write_tokens plain_tokens       usd
#> 1   20           120          0            0          120 0.0003920
#> 2   24          1758          0         1758            0 0.0045310
#> 3   28          1803       1758           45            0 0.0006161
#> 4   33          1897          0         1897            0 0.0050865
#> 5   37          1959       1897           62            0 0.0005904
#> 6   42          2375       1959          416            0 0.0017758
#> 7   46          2437       2375           62            0 0.0006700
attr(sim, "summary")[c("total_usd", "hit_share")]
#> $total_usd
#> [1] 0.0136618
#> 
#> $hit_share
#> [1] 0.646935
```

`hit_tokens` were read from the cache, `write_tokens` written to it and
`plain_tokens` neither. Look at the fourth request: it reads nothing.
The compaction just before it rewrote the history, so the cached prefix
no longer matched. That is the price of a compaction under a prompt
cache, and the simulation shows it per request.

The simulation counts tokens locally and knows the tools only by name
(`tool_tokens` gives their size), so it is an estimate. On a run with a
real provider,
[`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md)
sets it beside what the provider reported. Judge the differences before
you use the simulated figures. The scripted client reports no cache
tokens, so `recorded_hit` and `recorded_write` are `NA` here;
`recorded_prompt` is the prompt size counted locally.

``` r

chk <- hr_cache_sim_check(tr, "priced-mock")
chk[1:3, c("step", "recorded_prompt", "simulated_prompt", "recorded_hit", "simulated_hit")]
#>   step recorded_prompt simulated_prompt recorded_hit simulated_hit
#> 1   20            1509              120           NA             0
#> 2   24            3138             1758           NA             0
#> 3   28            3173             1803           NA          1758
```

This prompt cache is the provider’s. harnessr’s own response cache,
which answers a repeated request without sending it, is a different
thing; see “Paying once” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).
“Prices” in
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
covers registering prices.

## What did each module change?

A module is a registered part that a setting switches on: a tool, a
context strategy, a verifier, a loop. Three things tell you what the
modules did: the configuration says which are on, a card says what one
may do, and the trace says how often each fired.

Printing a configuration names the modules it switches on, on its second
line.

``` r

writeLines(utils::capture.output(print(config))[1:2])
#> <hr_config 0.3> profile automated (automated), hash 54996d09a873
#> Modules on: tests (verifier); clear_tool_outputs (context_strategy); bash, create, edit, run_tests, search, view (tool); react_min (loop)
```

[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
shows the card of one of them: when it acts, the setting that switches
it, whether it changes requests or makes calls of its own, and the
events it records.

``` r

hr_module_card("context_strategy", "clear_tool_outputs")
#> <hr_card>
#>   purpose:   Replaces old tool results with stubs that keep their call id, so a long run stays within its context budget.
#>   not for:   Summarising what the cleared results said.
#>   acts:      condition (the messages pass context.trigger_fraction of the context budget)
#>   switch:    context.strategy, on by default
#>   effect:    changes_state; against the defaults, changes requests: no; extra calls: no
#>   events:    compaction
#>   watch:     tokens_before, tokens_after, changed, tokens_changed
#>   egress:    none; untrusted input: no; hidden tests: no
#>   optimiser: none; measure again on a new model: no
#>   evidence:  The default context strategy of the coding agent.
```

[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
reads a trace by those cards. It has a row for every module with a card,
with `fires`, the count of its events in this run, and the steps of the
first and last.

``` r

ind <- hr_module_indicators(tr)
ind[ind$fires > 0 | ind$name %in% c("bash", "search", "run_tests", "tests"),
    c("kind", "name", "fires", "first_step", "last_step")]
#>                kind               name fires first_step last_step
#> 2  context_strategy clear_tool_outputs     1         32        32
#> 8          verifier              tests     0         NA        NA
#> 9              tool               bash     0         NA        NA
#> 11             tool               edit     2         35        44
#> 14             tool          run_tests     0         NA        NA
#> 15             tool             search     0         NA        NA
#> 19             tool               view     3         22        30
#> 20             loop          react_min    15         21        49
```

A row with 0 for a module that was on is the useful one: `bash`,
`search` and `run_tests` were offered and never called. `react_min` is
the loop; its count is the policy, checkpoint and repair events. Tool
and compaction events are counted under the tool or strategy they name,
and the two `test_gate` guard events under no module. Two cautions. The
table also lists modules that were off; compare it with the “Modules
on:” line. And a module is counted only by the events its card declares.
The `tests` verifier declares none, so it reads 0 although the gate ran
twice; the gate’s rounds are the `repair` events, counted under the
loop.

[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
draws every registered module as an SVG and returns it as one string.
The modules a configuration switches on have a heavier outline and the
word “on”. Give `path` to write a file, or `kind` to draw some kinds
only.

``` r

svg <- hr_module_graph(config, kind = "context_strategy")
regmatches(svg, regexpr("<desc[^<]*", svg))
#> [1] "<desc id=\"mg-d\">5 modules of 1 kinds; 1 on under configuration 54996d09a873 (automated). On: context_strategy clear_tool_outputs."
```

For a compaction, the trace can say exactly what was cut.
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
gives a row per message a compaction removed, cut to a stub or folded
into a summary, with its full text read back from the last request that
held it.

``` r

gone <- hr_context_removed(tr)
gone[, c("step", "request_ref", "source", "call_id", "tokens", "action", "found")]
#>   step  request_ref    source call_id tokens  action found
#> 1   32 agent.step.3 tool:view      c1   1610 stubbed  TRUE
substr(gone$text, 1, 60)
#> [1] "     1  # Notes\n     2  Line 1 of the notes: f() feeds the b"
```

The compaction replaced the first view of the notes, the largest message
in the history, with a stub. “Module cards” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
covers writing a card for a module of your own, and “Defaults” in
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
the settings behind the “Modules on:” line.

## Another context strategy, offline

The run used `clear_tool_outputs`. Would another strategy have sent
fewer tokens, or kept something this one cut?
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
answers from the recorded trace. It rebuilds the history the run grew,
undoes the run’s own compaction, and applies the strategy you name at
each request, as the loop would. `plant` names strings to look for in
what each request would have sent.

``` r

rp <- hr_context_replay(tr, "none", budget = 4000,
                        plant = c(notes = "Line 20 of the notes"))
rp
#>   step tokens messages compacted summary_requests summary_tokens
#> 1   20    118        2     FALSE                0              0
#> 2   24   1747        4     FALSE                0              0
#> 3   28   1782        6     FALSE                0              0
#> 4   33   3411        8     FALSE                0              0
#> 5   37   3464       10     FALSE                0              0
#> 6   42   3874       12     FALSE                0              0
#> 7   46   3927       14     FALSE                0              0
#>   summary_output_tokens plant_notes
#> 1                     0       FALSE
#> 2                     0        TRUE
#> 3                     0        TRUE
#> 4                     0        TRUE
#> 5                     0        TRUE
#> 6                     0        TRUE
#> 7                     0        TRUE
```

Compare `tokens` with `prompt_tokens` in the cache simulation above.
Both leave out the tool definitions, which `tokens_in` counts. With no
strategy the last four requests would each have carried about 1,500
tokens more than the run sent. The planted line is in every request from
the first view of the notes on.
[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
puts several strategies side by side, one row each. With `prices`, each
replay is priced under the cache simulation above.

``` r

hr_context_compare(tr, c("none", "clear_tool_outputs", "state_snapshot"),
                   budget = 4000, prices = "priced-mock",
                   plant = c(notes = "Line 20 of the notes", task = "add one"))
#>             strategy total_tokens compactions plant_survival       usd
#> 1               none        18323           0              1 0.0143013
#> 2 clear_tool_outputs        12023           1              1 0.0135657
#> 3     state_snapshot        12247           1              1 0.0137455
#>   summary_requests summary_tokens
#> 1                0              0
#> 2                0              0
#> 3                0              0
```

`plant_survival` is the share of planted strings that every request kept
once they had appeared. Here it is 1 for every strategy: the run viewed
the notes twice, and each strategy kept a copy in every request.
`summary_requests` counts the requests a strategy made of its own, such
as one that asks for a summary, and `summary_tokens` the tokens of their
prompts. `total_tokens` and `usd` include them, so a strategy that buys
shorter prompts with extra calls is compared on equal terms. Here both
are 0: none of the three calls a model.

Three limits. No model is called, so the replies are the recorded ones:
the replay shows what each request would have carried, not what the
model would have done with it. A strategy that writes summaries needs a
model, so it is refused unless you pass
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
as `client` to answer in its place; the mock’s replies are then priced
at their own length, unless `summary_output_tokens` gives the tokens to
assume for each. And a message the run’s own strategy dropped before any
request sent it cannot be restored.

This is not
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
which runs the whole agent again on the recorded replies, tools and
tests included (“Stopping, resuming and replaying” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)).
“Context strategies” in
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
covers the strategies themselves.

## Why did it fail?

Here is a run that fails: one wrong edit, and a model that says “Done.”
twice. One repair round is allowed.

``` r

stubborn <- hr_script_client(list(edit("d1", "x + 0", "x + 2"), "Done.", "Still done."))
res2 <- ag_run(task, stubborn, hr_config("automated", repair.rounds = 1),
               model = "priced-mock", run_dir = file.path(runs, "failed"))
c(status = res2$status, stop_reason = res2$stop_reason, failure_kind = res2$failure_kind)
#>                 status            stop_reason           failure_kind 
#>               "failed"        "repair_rounds" "tests_failed:visible"
res$failure_kind
#> [1] NA
```

`status` is the terminal state and `stop_reason` what ended the loop.
`failure_kind` says why a run that did not pass failed, and is `NA` for
a run that passed. Here the tests the model could see still failed at
the end. Other kinds are `"no_patch"`, `"tests_failed:hidden_only"` and
`"cap:max_usd"`; “Why a run did not pass” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
lists every kind.

[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
reads one run’s trace for the patterns behind a failure: compactions and
how much of what they cut was mentioned again, repeated tool results and
calls, the largest turns, streaks of failed calls, and three kinds of
surprise, such as a final reply that claims success when the last
visible test result did not pass.

``` r

mined <- ag_trace_mine(tr)
names(mined)
#> [1] "compactions"       "recall_need"       "duplicates"       
#> [4] "repeated_steps"    "largest_turn"      "near_budget"      
#> [7] "failure_streaks"   "has_visible_tests" "surprises"
mined$repeated_steps
#>   step name first_step visible
#> 1   30 view         22    TRUE
mined$duplicates[, c("tools", "results", "duplicates", "duplicate_tokens", "share")]
#>   tools results duplicates duplicate_tokens     share
#> 1  view       3          1             1422 0.4968553
#> 2 other       2          1               10 0.5000000
```

The first run viewed the notes twice. The third view repeated the first
while the first result was still in the history (`visible`), and half of
its view tokens were duplicates.

[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
reads every run under a folder, at any depth. Printing it gives the
statuses and the findings in words.

``` r

d <- ag_diagnose(runs)
d
#> <ag_diagnosis> 2 run(s), 0 issue(s)
#>   status: failed 1, passed 1
#> - 1 view(s) repeated the same lines of a file no call had changed.
#> - Of 5 second(s) in all, 0% went waiting on the model, 4% on tools (0% on test runs the model asked for) and 96% elsewhere (4 of the harness's own test runs, which these traces do not time, setup and the harness).
d$runs[, c("status", "stop_reason", "steps", "tool_calls", "compactions", "repeat_views")]
#>   status   stop_reason steps tool_calls compactions repeat_views
#> 1 failed repair_rounds     3          1           0            0
#> 2 passed    tests_pass     7          5           1            1
```

Besides `d$runs`, `d$issues` (a row per problem) and `d$findings`, it
has three tables. `d$modules` is
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
for each run. `d$fill` says how full the requests were against
`context.max_tokens`. `d$duplicate_share` gives the share of tool-result
tokens that repeated an earlier result.

``` r

cbind(run = basename(d$fill$run_dir),
      d$fill[, c("requests", "max_tokens", "fill_max", "share_over_half")])
#>        run requests max_tokens    fill_max share_over_half
#> 1   failed        3     240000 0.008208333       0.0000000
#> 2 repaired        7       4000 0.943000000       0.8571429
cbind(run = basename(d$duplicate_share$run_dir),
      d$duplicate_share[, c("results", "tokens", "duplicate_tokens", "duplicate_share")])
#>        run results tokens duplicate_tokens duplicate_share
#> 1   failed       1     10                0       0.0000000
#> 2 repaired       5   2882             1432       0.4968772
```

To try again after a failure,
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
writes what a fresh run needs to know, in Markdown, from the trace
alone: the task, the constraints, the files changed, the last test
result the model was shown and what was tried. Hidden test output is
never read.

``` r

brief <- ag_restart_brief_from_trace(res2$trace)
writeLines(grep("^## |^- ", strsplit(brief, "\n")[[1]], value = TRUE))
#> ## Task
#> ## Constraints
#> ## Files changed so far
#> - R/a.R
#> ## Last visible test result
#> ## What was tried
#> - Round 1: failed (1 visible tests failed).
#> - Round 2: failed (1 visible tests failed).
#> ## Open questions
```

“A folder of runs” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
says more on reading many runs, “Auditing runs” in
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
looks for credentials and planted markers in what runs kept, and
“Findings” in
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
reads findings over many runs.

## Later and elsewhere

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes a trace to a file and
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads it back; a coding-agent run has already written `trace.json`. The
readers in this guide work the same on a trace read from a file.

``` r

saved <- hr_trace_read(file.path(res$run_dir, "trace.json"))
nrow(hr_trace_events(saved)) == nrow(ev)
#> [1] TRUE
```

“Trace files” and “A run store” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
cover keeping runs, and “Replaying a run” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md),
which answers the same requests again from a saved trace.

To follow a run while it goes on, or stop it, use
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
and
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md):
“Following and stopping a run” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).

## Next

- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  the trace, typed events and signals.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  limits, the response cache and replaying a run.
- [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md):
  trace files, the HTML report and the run store.
- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  the coding agent, its run folder and its terminal states.
- [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md):
  profiles, caps and every setting.
- [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md):
  context strategies.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md):
  modules of your own and their cards.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  from findings to a tested change.
