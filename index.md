# harnessr

[![R CMD check on
Linux](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check.yaml)
[![R CMD check on
macOS](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check-macos.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/R-CMD-check-macos.yaml)
[![tests](https://github.com/elkronos/harnessr/actions/workflows/tests.yaml/badge.svg)](https://github.com/elkronos/harnessr/actions/workflows/tests.yaml)

harnessr gives you the parts to build your own harness around a language
model (calls, limits, checks, steps, readers, tools, agents) and the
experiments to find out which version works best for your work. Use the
ready-made functions, exchange a part, or join parts your own way.

A *harness* is the code around the model: what you send, what you do
with the reply, when you ask again and when you stop. harnessr is an R
package for people who write R. You need no experience with language
models.

harnessr includes no model and no prices: you connect a provider or a
local model, and set the prices you pay. It does not claim that one
design works better than another. You test that on your own examples. It
cannot stop a model from making things up.

Three guides show the way in:

- **Build.** [Your first
  harness](https://elkronos.github.io/harnessr/articles/first-harness.html)
  goes from one call to a chain with a check, and compares the two. It
  runs offline.
- **Exchange a part.** [Extending
  harnessr](https://elkronos.github.io/harnessr/articles/extending.html)
  shows how to add a reader, a tool or a check of your own and use it
  like the built-in ones.
- **Test.** [Measuring and comparing
  configurations](https://elkronos.github.io/harnessr/articles/evaluate.html)
  runs your versions over examples whose right answer you know, and
  reports the difference with its interval.

The core checks spending limits before each request, records each call
in a trace you can save and replay offline, and can cache replies so
that you do not pay twice. It works with OpenAI-compatible endpoints,
the Messages API, any provider ellmer supports, your own R functions and
offline stand-ins. On top of it, the document layer answers questions
about one document
([`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md))
and screens, extracts from and writes up a folder of them
([`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)).
The coding-agent layer gives a model a task in a copy of a repository,
in a sandbox with hard limits, and checks the change with the
repository’s tests
([`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)).

![Three layers. Your R code calls the document layer (gr\_ functions,
which read, screen and extract from documents), the coding-agent layer
(ag\_ functions, which run a model on a coding task in a sandbox) or the
core (hr\_ functions). Both layers call the core, which sends every
model request to a provider over HTTP or through ellmer, your own
function, a mock or a recording. The core never calls the layers above
it, and the two layers meet only through the core’s registry, where
tools pass between them.](reference/figures/layers.svg)

The document functions (`gr_`) and the agent functions (`ag_`) build on
the core functions (`hr_`). The core never calls either, and the two
meet only through the core’s registry: a tool one layer registers, a run
of the other may offer.

## Install

harnessr needs R 4.1 or later. You install it from GitHub; it is not on
CRAN. This gives you the development version, the one the website
documents:

``` r

install.packages("remotes")
remotes::install_github("elkronos/harnessr")
```

The only packages it always needs beyond R’s own are `digest`, `httr`
and `jsonlite`. From a local checkout, use
`remotes::install_local("path/to/harnessr")`.

The last release is 0.9.0. It lacks the guides `first-harness`,
`workflows`, `swarms`, `conditions` and `review-check`, and the
functions for workflows, swarms and teams:

``` r

remotes::install_github("elkronos/harnessr@v0.9.0")
```

Every guide is on the website. To have them in R too, so that
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
and the others work, install with `build_vignettes = TRUE`. That runs
each guide and can take a quarter of an hour. It needs `knitr`,
`rmarkdown` and Pandoc. RStudio includes Pandoc; without RStudio,
install it from <https://pandoc.org/installing.html> first:

``` r

install.packages(c("knitr", "rmarkdown"))
remotes::install_github("elkronos/harnessr", build_vignettes = TRUE, force = TRUE)
```

Without `force = TRUE`, remotes skips the install when you already have
this version.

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

## Connecting a model

Put your OpenAI key in `.Renviron` as `OPENAI_API_KEY=sk-...`, or set it
for the session:

``` r

Sys.setenv(OPENAI_API_KEY = "sk-...")
```

harnessr knows each built-in model’s limits but ships no prices, because
providers change them more often than the package is released. Set the
price you pay for the model you use, so the default limit of 5 US
dollars counts its requests. Without a price,
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and the document functions still send a request, and warn that the limit
does not cover it.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses to start unless you pass `allow_uncapped = TRUE`.

``` r

# Illustrative figures, in USD per million tokens: use your provider's current
# prices.
hr_register_model("gpt-5.6-terra", input_usd = 2, output_usd = 12)
```

Then ask the question from above again, this time of the real model. The
output is not shown here, because the call costs money. It sends the
whole bundled report:

``` r

hr_options(max_cost_usd = 0.50)   # a limit for each run
ans <- answer_document(gr_example(), "What was revenue in fiscal 2024?", client = hr_client())
ans
ans$partial                       # TRUE when anything went wrong
hr_trace_cost(ans$trace)          # what it cost
```

[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
is the default client of
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
so you can leave it out there.
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
need it in place of the stand-in. “Clients” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
covers company gateways, other providers, local models through ellmer
and any other backend.
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)
shows how to set many prices from a file and keep them current.

## A coding-agent run

Start with the [offline coding
example](https://elkronos.github.io/harnessr/articles/agent.html). It
creates a temporary Git repository and uses scripted replies to fix a
function. You can inspect the patch and test result without an API key.

To try your own repository, replace `path/to/repo` below. Set the model
key and prices as in “Connecting a model” above. You’ll need Docker or
Colima for the container. The provider can receive code and tool output
during the run, so choose a repository you have permission to share.

``` r

ag_sandbox_image()   # builds the container image, once
task <- ag_task("path/to/repo", "Make f() add one to its argument.",
                test = c("Rscript", "-e", "testthat::test_local('.')"))
res  <- ag_run(task, hr_client(model = "gpt-5.6-terra", api = "chat"),
               hr_config("automated"), model = "gpt-5.6-terra",
               sandbox = "container", run_dir = "runs/add-one")
res              # how the run ended, its steps, calls and spend
cat(res$patch)   # the change, as a patch
hr_module_indicators(res$trace)  # how often each module fired, and at which steps
                                 # (`tests` reads 0 even when they ran: see report.html)
ag_diagnose("runs")              # a row per agent run, a row per problem, findings in words
```

The `test` command above is for an R package. `test_local()` loads the
package before it runs the tests. The shorter `test = "testthat"` runs
[`testthat::test_dir()`](https://testthat.r-lib.org/reference/test_dir.html),
which does not load it. The tests run in the container without a
network, so its image must hold testthat, pkgload and the packages yours
imports. The image from
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
has the first two; [the agent
guide](https://elkronos.github.io/harnessr/articles/agent.html) says how
to use an image of your own.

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

[reviewr](https://github.com/elkronos/reviewr) is a local Shiny app for
checking evidence, revising a draft and reviewing R code. You can [try
its interactive examples](https://elkronos.github.io/reviewr/) in your
browser without installing either project. For a literature review,
reviewr uses harnessr’s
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

## What is tested and what is not

- The tests and the guides run offline with stand-in models. They show
  that the code does what its pages say. They say nothing about how well
  a real model does.
- Many default settings are starting values that nobody has compared
  with the alternatives yet. The [settings
  reference](https://elkronos.github.io/harnessr/articles/settings.html)
  marks where a default came from when that is declared. A blank status
  means nothing is declared.
- No study of harnessr shows that several agents, or a designed
  workflow, do better than one agent or one call. Compare them on your
  own examples.

[CONTRIBUTING.md](https://github.com/elkronos/harnessr/blob/main/CONTRIBUTING.md)
says how to run the tests, and what evidence a changed default needs.

## Guides

Each guide runs offline, without a key. All are on the website,
<https://elkronos.github.io/harnessr/>, under the same groups as here,
with the reference for every function. If you installed them, each is
also in R as `vignette("name")`. The table says where to start for each
goal; the lists below give every guide. For a picture of the main
functions, see the
[map](https://elkronos.github.io/harnessr/articles/map.html).

| I want to | Start with | Then |
|----|----|----|
| ask a question of one document | [harnessr](https://elkronos.github.io/harnessr/articles/harnessr.html) (Get started) | [readers](https://elkronos.github.io/harnessr/articles/readers.html), [models](https://elkronos.github.io/harnessr/articles/models.html), [runs](https://elkronos.github.io/harnessr/articles/runs.html) |
| build a harness of my own and test it | [first-harness](https://elkronos.github.io/harnessr/articles/first-harness.html) | [workflows](https://elkronos.github.io/harnessr/articles/workflows.html), [extending](https://elkronos.github.io/harnessr/articles/extending.html), [evaluate](https://elkronos.github.io/harnessr/articles/evaluate.html) |
| find out which of my prompts or models is better | [evaluate](https://elkronos.github.io/harnessr/articles/evaluate.html) | [experiments](https://elkronos.github.io/harnessr/articles/experiments.html) |
| review a folder of documents | [review](https://elkronos.github.io/harnessr/articles/review.html) | [ingest](https://elkronos.github.io/harnessr/articles/ingest.html), [segment](https://elkronos.github.io/harnessr/articles/segment.html), [review-check](https://elkronos.github.io/harnessr/articles/review-check.html) |
| call a model with limits and a record | [core](https://elkronos.github.io/harnessr/articles/core.html) | [runs](https://elkronos.github.io/harnessr/articles/runs.html), [models](https://elkronos.github.io/harnessr/articles/models.html) |
| build a workflow with checks, loops or a person’s approval | [workflows](https://elkronos.github.io/harnessr/articles/workflows.html) | [compose](https://elkronos.github.io/harnessr/articles/compose.html), [swarms](https://elkronos.github.io/harnessr/articles/swarms.html) |
| add a reader, tool or step of my own | [extending](https://elkronos.github.io/harnessr/articles/extending.html) | [compose](https://elkronos.github.io/harnessr/articles/compose.html) |
| run a coding agent on a repository | [agent](https://elkronos.github.io/harnessr/articles/agent.html) | [agent-internals](https://elkronos.github.io/harnessr/articles/agent-internals.html), [configuration](https://elkronos.github.io/harnessr/articles/configuration.html), [agent-safety](https://elkronos.github.io/harnessr/articles/agent-safety.html) |
| have several agents work at once | [swarms](https://elkronos.github.io/harnessr/articles/swarms.html) | [agent](https://elkronos.github.io/harnessr/articles/agent.html), [experiments](https://elkronos.github.io/harnessr/articles/experiments.html) |
| see what a run did, what it cost and why it failed | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [sharing](https://elkronos.github.io/harnessr/articles/sharing.html), [agent](https://elkronos.github.io/harnessr/articles/agent.html) |
| see which modules a configuration switches on, and whether they fired | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [configuration](https://elkronos.github.io/harnessr/articles/configuration.html), [extending](https://elkronos.github.io/harnessr/articles/extending.html) |
| replay a recorded run offline | [observe](https://elkronos.github.io/harnessr/articles/observe.html) | [runs](https://elkronos.github.io/harnessr/articles/runs.html), [agent](https://elkronos.github.io/harnessr/articles/agent.html) |
| compare settings before changing one | [evaluate](https://elkronos.github.io/harnessr/articles/evaluate.html) | [compare](https://elkronos.github.io/harnessr/articles/compare.html), [experiments](https://elkronos.github.io/harnessr/articles/experiments.html) |
| follow a long run while it goes on, or ask it to stop | [runs](https://elkronos.github.io/harnessr/articles/runs.html) | [automate](https://elkronos.github.io/harnessr/articles/automate.html) |
| let a rule or a model take over a step that waits for me | [automate](https://elkronos.github.io/harnessr/articles/automate.html) | [agent-safety](https://elkronos.github.io/harnessr/articles/agent-safety.html), [review](https://elkronos.github.io/harnessr/articles/review.html) |

### Get started

- [Get
  started](https://elkronos.github.io/harnessr/articles/harnessr.html)
  (`harnessr`): installing, the ideas, a first call, a first chain and a
  first question about a document.
- [All
  articles](https://elkronos.github.io/harnessr/articles/articles.html)
  (`articles`): one paragraph for each guide, with the functions it
  shows.
- [Map of
  harnessr](https://elkronos.github.io/harnessr/articles/map.html)
  (`map`): on the website only: five things you can build, and the main
  functions of each layer.

### Build your own

- [Your first harness: build it, change it, test
  it](https://elkronos.github.io/harnessr/articles/first-harness.html)
  (`first-harness`): one job from a single call to a chain with a check,
  compared on twelve labelled messages.
- [Building
  workflows](https://elkronos.github.io/harnessr/articles/workflows.html)
  (`workflows`): steps joined with checks, loops, limits, agents and a
  person’s approval.
- [Composing steps into
  chains](https://elkronos.github.io/harnessr/articles/compose.html)
  (`compose`): steps of your own and built-in ones in a chain, and
  versions of it with other settings.
- [Extending
  harnessr](https://elkronos.github.io/harnessr/articles/extending.html)
  (`extending`): a step, reader, tool or other part of your own, used
  like a built-in one.
- [Choosing how much to
  automate](https://elkronos.github.io/harnessr/articles/automate.html)
  (`automate`): which waiting steps a rule or a model may take over from
  you, and which always need a person.

### Test what works

- [Measuring and comparing
  configurations](https://elkronos.github.io/harnessr/articles/evaluate.html)
  (`evaluate`): your versions compared on examples whose right answer
  you know, and what you may claim.
- [Experiments, calibration and
  proposals](https://elkronos.github.io/harnessr/articles/experiments.html)
  (`experiments`): a setting compared over tasks and seeds, and the path
  from a result to a signed change.
- [Judges and human
  review](https://elkronos.github.io/harnessr/articles/judges.html)
  (`judges`): a model that grades answers, checked against people before
  you use it.

### Core

- [The core: calls, clients and
  results](https://elkronos.github.io/harnessr/articles/core.html)
  (`core`): calls, clients, results, the trace, structured replies and
  tool calls.
- [Models, prices and
  tokens](https://elkronos.github.io/harnessr/articles/models.html)
  (`models`): the models harnessr knows, the prices you set, cost
  estimates and token counts.
- [Limits, caching and
  replay](https://elkronos.github.io/harnessr/articles/runs.html)
  (`runs`): spending limits, a cache so you pay once, following a run,
  and replaying it offline.
- [Effort: how hard the model
  reasons](https://elkronos.github.io/harnessr/articles/effort.html)
  (`effort`): how much a model reasons before it replies, what that
  costs and whether it pays.
- [Context: budgets, fitting and
  cutting](https://elkronos.github.io/harnessr/articles/context.html)
  (`context`): making a long prompt or a long conversation fit the
  model’s window.
- [What a run
  did](https://elkronos.github.io/harnessr/articles/observe.html)
  (`observe`): what a run did, what it cost and why it failed, read from
  its trace.
- [Saving and sharing
  runs](https://elkronos.github.io/harnessr/articles/sharing.html)
  (`sharing`): trace files, HTML reports, benchmark files and a store of
  many runs.

### Documents

- [Getting text out of
  files](https://elkronos.github.io/harnessr/articles/ingest.html)
  (`ingest`): text from PDFs, Word files, web pages and scans, and how
  to clean it.
- [Cutting documents into
  chunks](https://elkronos.github.io/harnessr/articles/segment.html)
  (`segment`): the ways to cut a document into chunks, and how to
  compare them.
- [Choosing how the model
  reads](https://elkronos.github.io/harnessr/articles/readers.html)
  (`readers`): the reading strategies and recipes, what each costs and
  how to choose.
- [Comparing document methods and
  settings](https://elkronos.github.io/harnessr/articles/compare.html)
  (`compare`): readers, chunk sizes and screening settings compared on
  labelled questions.
- [Many documents and literature
  reviews](https://elkronos.github.io/harnessr/articles/review.html)
  (`review`): searching, screening, extracting and writing up a folder
  of documents.
- [Checking a review against
  people](https://elkronos.github.io/harnessr/articles/review-check.html)
  (`review-check`): a review’s decisions checked against people, and
  when screening may stop early.

### Coding agent

- [Coding agent: runs from task to
  patch](https://elkronos.github.io/harnessr/articles/agent.html)
  (`agent`): a coding task from start to patch, with tests, limits,
  resuming and replay.
- [How the coding agent
  works](https://elkronos.github.io/harnessr/articles/agent-internals.html)
  (`agent-internals`): one run followed stage by stage, with a diagram
  of each.
- [Run configuration: profiles, caps and who sets
  what](https://elkronos.github.io/harnessr/articles/configuration.html)
  (`configuration`): the run settings, the three profiles and the caps,
  and who may change them.
- [Coding agent safety: policy, sandboxes and
  caps](https://elkronos.github.io/harnessr/articles/agent-safety.html)
  (`agent-safety`): what the policy refuses, what each sandbox isolates,
  and how to audit runs.
- [Swarms and teams of
  agents](https://elkronos.github.io/harnessr/articles/swarms.html)
  (`swarms`): several agents on one task: when to use them, what they
  share and what they cost.

### Appendices

- [Settings
  reference](https://elkronos.github.io/harnessr/articles/settings.html)
  (`settings`): every setting with its default and, where declared,
  where that default came from.
- [Errors and warnings by
  class](https://elkronos.github.io/harnessr/articles/conditions.html)
  (`conditions`): common error and warning classes, and how to catch
  one.
- [Upgrading from older
  versions](https://elkronos.github.io/harnessr/articles/migrate.html)
  (`migrate`): old names and changed behaviour, and what to change in
  your code.

## Getting help

Ask questions and report bugs at
<https://github.com/elkronos/harnessr/issues>.
[CONTRIBUTING.md](https://github.com/elkronos/harnessr/blob/main/CONTRIBUTING.md)
says how to run the tests and what a pull request must keep true.
