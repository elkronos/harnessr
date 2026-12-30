# harnessr

[![R CMD check on
Linux](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check.yaml)
[![R CMD check on
macOS](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check-macos.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check-macos.yaml)
[![tests](https://github.com/elkronos/harnessr/actions/workflows/tests.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/tests.yaml)

harnessr is an R package for building and running workflows with large
language models. Its core groups calls into steps and chains, checks
spending limits before each request and validates replies. It records
every call in a trace you can save and replay offline. Caching replies
lets you repeat a request without paying twice. The package works with
OpenAI-compatible endpoints, the Messages API, any provider ellmer
supports, your own R functions and offline stand-ins.

You can use harnessr on its own in R or pair it with
[reviewr](#how-reviewr-uses-harnessr), a local Shiny app for checking
evidence, revising a draft and reviewing R code. [Try the interactive
examples](https://elkronos.github.io/reviewr/) in your browser without
installing either project.

The document layer builds on the core. For one document,
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
picks an ingest, a segmentation and a reading strategy, and returns an
answer with the trace of everything it did. For a folder,
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
decides which documents count,
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
fills a typed schema across all of them, and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
writes the result up, citing the rows each section rests on and flagging
any sentence that cites none.

The coding-agent layer sits on the core too.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
gives a model a task in a copy of a repository, with tools, a policy, a
sandbox and hard limits, and checks the change with the repository’s
tests.
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
and the task-set functions measure which settings help.

Every run leaves a record. The trace holds each request, its tokens and
its cost, and each step that was not a request. From it harnessr draws a
report with a timeline, counts how often each module (an optional part
of a run, such as repair rounds or a context strategy) acted, replays
the run offline and, for agent runs, says in words what went wrong.

![Three layers. Your R code calls the document layer (gr\_ functions,
which read, screen and extract from documents), the coding-agent layer
(ag\_ functions, which run a model on a coding task in a sandbox) or the
core (hr\_ functions). Both layers call the core, which sends every
model request to a provider over HTTP or through ellmer, your own
function, a mock or a recording. The core never calls the layers above
it, and the two layers meet only through the core’s registry, where
tools pass between them.](reference/figures/layers.svg)

Three layers. Your R code calls the document layer (gr\_ functions,
which read, screen and extract from documents), the coding-agent layer
(ag\_ functions, which run a model on a coding task in a sandbox) or the
core (hr\_ functions). Both layers call the core, which sends every
model request to a provider over HTTP or through ellmer, your own
function, a mock or a recording. The core never calls the layers above
it, and the two layers meet only through the core’s registry, where
tools pass between them.

The document functions (`gr_`) and the agent functions (`ag_`) build on
the core functions (`hr_`). The core never calls either, and the two
meet only through the core’s registry: a tool one layer registers, a run
of the other may offer.

## Install

Requires R 4.1 or later. The only non-base hard dependencies are
`digest`, `httr` and `jsonlite`. Install the 0.9.0 release, or the
development version:

``` r

install.packages(c("remotes", "knitr", "rmarkdown"))
# The 0.9.0 release
remotes::install_github("elkronos/harnessr@v0.9.0", build_vignettes = TRUE)
# The development version, which the website documents
remotes::install_github("elkronos/harnessr", build_vignettes = TRUE)
```

`build_vignettes = TRUE` installs the guides, so
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
works. Building them needs `knitr`, `rmarkdown` and Pandoc. Pandoc comes
with RStudio; without RStudio, install it from
<https://pandoc.org/installing.html> first, or leave out
`build_vignettes = TRUE`. From a local checkout,
`remotes::install_local("path/to/harnessr")` does the same.

Some features need an optional package: `pdftools` to read PDFs,
`ellmer` for providers
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
does not reach itself (it covers OpenAI-compatible endpoints and the
Messages API), and a few more. harnessr checks for one when a feature
needs it and stops with an error that names a missing one, unless it can
carry on without it.
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
lists each package with the feature that needs it.

harnessr was called readgpt up to version 0.6.0. If you have code
written for readgpt,
[`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
lists the old names and what replaced them.

## A first call

This call goes through the core, with
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
standing in for a model so it runs without a key. The trace records the
request, its tokens and its cost:

``` r

library(harnessr)

cl  <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr  <- hr_trace()
res <- hr_call(cl, "What was revenue in fiscal 2024?", trace = tr, label = "ask")
as.data.frame(tr)[, c("stage", "model", "tokens_in", "tokens_out", "usd")]
#>   stage      model tokens_in tokens_out usd
#> 1   ask mock-model        14         13   0
```

`res$text` holds the reply and `res$ok` says whether the call succeeded.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
checked the request against the run’s limits before sending it: by
default 400 calls and 5 US dollars, set with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
or
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md).
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
covers every kind of client, what a result holds, the trace, structured
replies and checks on a reply.

## A question about a document

Try the bundled annual report with the same offline client. You supply
the reply in this example. You can check the reading steps without
sending the report to a provider.

``` r

ans <- answer_document(gr_example(), "What was revenue in fiscal 2024?", client = cl)
decisions <- hr_decisions(ans$trace)
page <- hr_trace_html(ans$trace)
list(answer = ans$answer, recipe = decisions$choice, partial = ans$partial)
#> $answer
#> [1] "Revenue was 45.2 million dollars."
#>
#> $recipe
#> [1] "fast"
#>
#> $partial
#> [1] FALSE
```

The `fast` reader includes the whole report as evidence. Find the line
with the amount and check which year it describes.

``` r

lines <- strsplit(ans$evidence$text[[1]], "\n")[[1]]
grep("reported revenue", lines, value = TRUE)
```

The report gives 45.2 million dollars for 2024 and 38.7 million for
2023. Changing the year in the question won’t change the mock reply.

Run `utils::browseURL(page)` to open the report. Under **Automatic
reading choices**, look for `fast` and the size limit it used. With a
real client, `fast` sends the whole document in one request. Check what
you may share before switching clients. If `ans$partial` is true, read
`gr_answer_notes(ans)` before using the result.

To pick a recipe yourself, pass `recipe = "needle"` to
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md).
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
explains how to choose one, and
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
runs several recipes over one document and reports what each cost and
answered. For a folder of documents,
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
covers screening, extraction and synthesis.

## A coding-agent run

Start with the [offline coding
example](https://elkronos.github.io/harnessr/articles/agent.html). It
creates a temporary Git repository and uses scripted replies to fix a
function. You can inspect the patch and test result without an API key.

To try your own repository, replace `path/to/repo` below. Set the model
key and prices as in “Connecting a model”. You’ll need Docker or Colima
for the container. The provider can receive code and tool output during
the run, so choose a repository you have permission to share.

``` r

ag_sandbox_image()   # builds the container image, once
task <- ag_task("path/to/repo", "Make f() add one to its argument.", test = "testthat")
res  <- ag_run(task, hr_client(model = "gpt-5.6-terra", api = "chat"),
               hr_config("automated"), model = "gpt-5.6-terra",
               sandbox = "container", run_dir = "runs/add-one")
res              # how the run ended, its steps, calls and spend
cat(res$patch)   # the change, as a patch
hr_module_indicators(res$trace)  # how often each module fired, and at which steps
ag_diagnose("runs")              # a row per agent run, a row per problem, findings in words
```

The run works in a fresh copy of the repository at a commit and leaves
your working tree alone. Check `res$status` and the test rounds in
`runs/add-one/report.html` before using `runs/add-one/patch.diff`. A run
with no test command can end `"submitted"` without passing any tests.

Five caps are on under every profile: 100 steps, 120 calls, 3 US
dollars, 1800 seconds and 2 million tokens. With a real model,
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses to start without the container, and without the dollar cap
unless you pass `allow_uncapped = TRUE`.

## What a run did

Every call above left a record: a trace you passed in, `ans$trace` and
`res$trace` are traces, and an agent run also writes a folder
(`run_dir`) with the trace, the patch, the result and a `report.html`
page. The last two lines of the agent example read such a run back;
these read the others:

``` r

tr <- hr_trace()
hr_call(cl, "What was revenue in fiscal 2024?", trace = tr, label = "ask")
page <- file.path(tempdir(), "run.html")
hr_trace_html(tr, page, timeline = TRUE)  # one page: requests, events, cost, a timeline
hr_trace_events(ans$trace)   # a row for each step that was not a request
hr_config("automated")       # its "Modules on:" line names the modules it switches on
```

[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
writes a trace to a file, and
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
answers the same requests from that file with no key and no network.
`ag_replay("runs/add-one")` runs a recorded agent run again with no
model and says whether it ended with the same patch. [What a run
did](https://elkronos.github.io/harnessr/articles/observe.html) works
through each of these offline: what a run did, what it cost, what each
module changed, and why it failed.

## How reviewr uses harnessr

For a literature review, [reviewr](https://github.com/elkronos/reviewr)
uses harnessr’s
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
and
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
with an offline client to screen excerpts and extract findings. You can
read the cited page beside your draft, mark a claim as verified or
incorrect and save your notes and revisions in the local project.

For the coding example above, open `runs/add-one/result.json` in [Coding
replay](https://github.com/elkronos/reviewr/blob/main/docs/GUIDE.md#coding-replay)
to see the status and recorded counts from
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
without running the code again.

| Interactive example | Question to answer |
|----|----|
| [Check a claim](https://elkronos.github.io/reviewr/#evidence) | Did the library count visits or visitors? |
| [Review an edit](https://elkronos.github.io/reviewr/#edits) | Does the new wording match the cited page? |
| [Inspect a run](https://elkronos.github.io/reviewr/#workflow) | Why did one report need manual review? |
| [Review R code](https://elkronos.github.io/reviewr/#code) | Which change fixes `f()` without breaking `g()`? |
| [Edit source metadata](https://elkronos.github.io/reviewr/#metadata) | How does a corrected title affect both citations? |

The examples use sample data and reset when you reload the page. [Run
reviewr locally](https://github.com/elkronos/reviewr#run-reviewr) to
work with your own files and keep your decisions between sessions.

## Connecting a model

Put your OpenAI key in `.Renviron` as `OPENAI_API_KEY=sk-...`, or set it
for the session:

``` r

Sys.setenv(OPENAI_API_KEY = "sk-...")
```

harnessr knows each built-in model’s limits but ships no prices, because
providers change them more often than the package is released. Set the
price you pay for the model you use, so the default limit of 5 US
dollars counts its requests. Without a price, a request is still sent,
with a warning that the limit does not cover it.

``` r

# Illustrative figures, in USD per million tokens: use your provider's current
# prices.
hr_register_model("gpt-5.6-terra", input_usd = 2, output_usd = 12)
```

Then
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
runs against the real model when you leave out `client`, and
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) do
when you give them
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
in place of the stand-in.
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
covers the other ways to give a key, company gateways, other providers
and local models through ellmer, and any other backend.
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
shows how to set many prices from a file and keep them current.

## Guides

Each guide runs offline, without a key. All are on the website,
<https://elkronos.github.io/harnessr/>, under the same groups as here,
with the reference for every function. Once installed, each is also in R
as `vignette("name")`. The table says where to start for each goal; the
lists below give every guide. For a picture of the main functions, see
the [map](https://elkronos.github.io/harnessr/articles/map.html).

| I want to | Start with | Then |
|----|----|----|
| call a model with limits and a record | [core](https://elkronos.github.io/harnessr/articles/core.html) | [runs](https://elkronos.github.io/harnessr/articles/runs.html), [models](https://elkronos.github.io/harnessr/articles/models.html) |
| ask a question of one document | [harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html) (Get started) | [readers](https://elkronos.github.io/harnessr/articles/readers.html) |
| review a folder of documents | [review](https://elkronos.github.io/harnessr/articles/review.html) | [ingest](https://elkronos.github.io/harnessr/articles/ingest.html) |
| run a coding agent on a repository | [agent](https://elkronos.github.io/harnessr/articles/agent.html) | [agent-internals](https://elkronos.github.io/harnessr/articles/agent-internals.html), [configuration](https://elkronos.github.io/harnessr/articles/configuration.html), [agent-safety](https://elkronos.github.io/harnessr/articles/agent-safety.html) |
| see what a run did, what it cost and why it failed | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [sharing](https://elkronos.github.io/harnessr/articles/sharing.html), [agent](https://elkronos.github.io/harnessr/articles/agent.html) |
| see which modules a configuration switches on, and whether they fired | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [configuration](https://elkronos.github.io/harnessr/articles/configuration.html), [extending](https://elkronos.github.io/harnessr/articles/extending.html) |
| replay a recorded run offline | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [runs](https://elkronos.github.io/harnessr/articles/runs.html), [agent](https://elkronos.github.io/harnessr/articles/agent.html) |
| compare settings before changing one | [evaluate](https://elkronos.github.io/harnessr/articles/evaluate.html) | [compare](https://elkronos.github.io/harnessr/articles/compare.html), [experiments](https://elkronos.github.io/harnessr/articles/experiments.html) |
| follow a long run while it goes on, or ask it to stop | [runs](https://elkronos.github.io/harnessr/articles/runs.html) | [automate](https://elkronos.github.io/harnessr/articles/automate.html) |
| let a rule or a model take over a step that waits for me | [automate](https://elkronos.github.io/harnessr/articles/automate.html) | [agent-safety](https://elkronos.github.io/harnessr/articles/agent-safety.html), [review](https://elkronos.github.io/harnessr/articles/review.html) |
| add a reader, tool or step of my own | [extending](https://elkronos.github.io/harnessr/articles/extending.html) | [compose](https://elkronos.github.io/harnessr/articles/compose.html) |

### Get started

- [Get
  started](https://elkronos.github.io/harnessr/articles/harnessr.html)
  (`harnessr`): the ideas, installing, connecting, the core in brief (a
  call, its trace, prices and limits, context, effort), then a first
  question about a document checked from start to finish, cost, a
  glossary.
- [All
  articles](https://elkronos.github.io/harnessr/articles/articles.html)
  (`articles`): one paragraph per guide saying what it covers and which
  functions it shows.
- [Map of
  harnessr](https://elkronos.github.io/harnessr/articles/map.html)
  (`map`): on the website only. The main functions of each layer,
  grouped by what they do; choose one for what it does, its arguments
  and the guide section that explains it.

### Core

- [The core: calls, clients and
  results](https://elkronos.github.io/harnessr/articles/core.html)
  (`core`): calls without a document, every kind of client, what a
  result holds, the trace, structured replies, checks, signals, errors
  by class.
- [Models, prices and
  tokens](https://elkronos.github.io/harnessr/articles/models.html)
  (`models`): what harnessr knows about a model, adding one, setting the
  prices you pay, cost estimates, models with no price or old prices,
  and counting tokens.
- [Context: budgets, fitting and
  cutting](https://elkronos.github.io/harnessr/articles/context.html)
  (`context`): how much room a prompt has, fitting its pieces into that
  room, which part of a cut piece is kept, and the cuts the trace
  records.
- [Effort: how hard the model
  reasons](https://elkronos.github.io/harnessr/articles/effort.html)
  (`effort`): which models take a reasoning effort, setting it per call
  or per stage, what it costs and does to the cache, raising it only
  when a stage goes wrong, and measuring whether that pays.
- [Limits, caching and
  replay](https://elkronos.github.io/harnessr/articles/runs.html)
  (`runs`): what a document run records, spending limits and the
  governor, parallel batches, paying once with a cache, repeated draws,
  following and stopping a run, replaying a run, and what recipes cost.
- [What a run
  did](https://elkronos.github.io/harnessr/articles/observe.html)
  (`observe`): the trace and its events, the HTML report and its
  timeline, what a run cost, which modules a configuration switches on
  and what each one did, another context strategy tried offline on a
  recorded run, and why an agent run failed.
- [Saving and sharing
  runs](https://elkronos.github.io/harnessr/articles/sharing.html)
  (`sharing`): trace files, the HTML report of a run, benchmark, rubric,
  validation and registration files, a run store and its two sides, a
  store without text, copying a store into a database, and the rules
  every newer file format follows.
- [Composing steps into
  chains](https://elkronos.github.io/harnessr/articles/compose.html)
  (`compose`): steps of your own and the built-in ones, chains run as
  one arm, registering a step and checking a module, deriving a chain by
  dropping or replacing a step, settings and sweeps by path, skills, and
  a draft, check and revise chain for code.
- [Measuring and comparing
  configurations](https://elkronos.github.io/harnessr/articles/evaluate.html)
  (`evaluate`): reference sets and label sheets, benchmarks and their
  intervals, non-inferiority, checks that run a program, baselines,
  drift, signals.
- [Judges and human
  review](https://elkronos.github.io/harnessr/articles/judges.html)
  (`judges`): a model judge and its validation against people, scoring
  with a judge and correcting its accuracy, review samples, rubrics,
  sharing a validation record, human scores and Label Studio, review
  sheets, and admitting a judge.
- [Comparing methods and
  settings](https://elkronos.github.io/harnessr/articles/compare.html)
  (`compare`): worked comparisons of readers, segmenters and chunk
  sizes, one setting over its values, screening settings and a judge
  against labels, and how to read each report.
- [Choosing how much to
  automate](https://elkronos.github.io/harnessr/articles/automate.html)
  (`automate`): every step that waits for a person, the option that lets
  a rule or a model take it, how to choose, what always needs a person,
  and where a run records who decided.
- [Settings
  reference](https://elkronos.github.io/harnessr/articles/settings.html)
  (`settings`): every setting of every stage and every run setting of
  the coding agent, with its default, where it came from and whether it
  is provisional, and the extractors, cleaners, segmenters, readers,
  embedders and recipes.

### Documents

- [Getting text out of
  files](https://elkronos.github.io/harnessr/articles/ingest.html)
  (`ingest`): PDFs, Word files, web pages and scans, every cleaner, and
  surveying a folder.
- [Cutting documents into
  chunks](https://elkronos.github.io/harnessr/articles/segment.html)
  (`segment`): the segmenters, overlap, minimum size, context, and
  comparing chunkings.
- [Choosing how the model
  reads](https://elkronos.github.io/harnessr/articles/readers.html)
  (`readers`): the reading strategies, recipes, what each costs, and how
  to choose.
- [Many documents and literature
  reviews](https://elkronos.github.io/harnessr/articles/review.html)
  (`review`): search, screening, calibration and recall, several
  reviewers, extraction, claims, synthesis, the audit report.
- [Extending
  harnessr](https://elkronos.github.io/harnessr/articles/extending.html)
  (`extending`): registering your own extractors, cleaners, segmenters,
  readers and embedders, declaring their calls and cost, checking them
  against the contract, and module cards.

### Coding agent

- [Coding agent: runs from task to
  patch](https://elkronos.github.io/harnessr/articles/agent.html)
  (`agent`): a task, the sandbox, the tools and the policy, the test
  gate and repair rounds, caps, stopping, resuming and replaying a run,
  the run folder, the report, a timeline of the run from its trace,
  diagnosing finished runs, several agents at once, and what a
  real-model run needs.
- [How the coding agent
  works](https://elkronos.github.io/harnessr/articles/agent-internals.html)
  (`agent-internals`): one run followed from start to end with a diagram
  of each stage: the sandbox, a tool call, trimming the conversation,
  the test gate and repair, the patch, and resuming, each with the
  settings that change it.
- [Run configuration: profiles, caps and who sets
  what](https://elkronos.github.io/harnessr/articles/configuration.html)
  (`configuration`): the run settings and their defaults, the modules a
  configuration switches on, the three profiles, the caps and how to
  switch one off on purpose, settings that may only be tightened, and
  settings a model may set.
- [Coding agent safety: policy, sandboxes and
  caps](https://elkronos.github.io/harnessr/articles/agent-safety.html)
  (`agent-safety`): the policy rules, the protected-path check, what
  each sandbox isolates, secrets kept from commands, auditing runs with
  canaries, and running the agent from a script.
- [Experiments, calibration and
  proposals](https://elkronos.github.io/harnessr/articles/experiments.html)
  (`experiments`): what a study would cost, comparing settings over
  tasks and seeds and at equal spend, an arm that adjusts what the agent
  is told to each task, an arm in which several agents share a task that
  you or a model divided, task sets, calibration, and the path from runs
  to a change: findings, a proposal registered before scoring, a
  held-out gate, sign-off, a drafted patch, and monitoring.

### Upgrade

- [Upgrading from older
  versions](https://elkronos.github.io/harnessr/articles/migrate.html)
  (`migrate`): the old names from readgpt and v1, their replacements and
  the behaviour that changed.

## Getting help

Ask questions and report bugs at
<https://github.com/elkronos/harnessr/issues>.
[CONTRIBUTING.md](https://github.com/elkronos/harnessr/blob/main/CONTRIBUTING.md)
says how to run the tests and what a pull request must keep true.
