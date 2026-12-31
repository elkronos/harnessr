# Building workflows

A workflow is a set of steps and the rules for which one runs next. A
step is an R function: it can ask a model, check a reply, look something
up or send a message. In harnessr you build a workflow with
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
and the help pages call it a flow. Start with two steps, and add a
check, a loop, a limit or a person’s approval where the work needs one.
Agents can be steps too, and a model can design a workflow for you. The
examples need no key: a stand-in plays the model.

If you have built nothing with harnessr yet, start with
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md),
which builds one small chain, changes it and tests it.

## Which one do you need?

Take the first row that fits. The rows further down usually cost more
requests and leave you more to check.

| Your work | Use | More in |
|----|----|----|
| one question, one reply | [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) | [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md) |
| the same steps in the same order each time | [`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md) | [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md) |
| steps that depend on a result, repeat, wait for a person or must go on after a stop | [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md) | this guide |
| agents that need each other’s answers | [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md) | “Ways to arrange agents” below |
| several separate changes to one repository | [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) | [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) |
| steps you cannot name before you see the task | [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md) | “Let a model design it” below |

You can start with a chain and turn it into a workflow later:
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
accepts the same steps, and accepts a chain as its first argument.

## A first workflow: two steps

The job is to answer a customer. One step drafts the reply and one sends
it.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)

# The stand-in forgets the order number until it is asked to correct the reply.
cl <- hr_mock_client(function(messages, params) {
  text <- messages[[length(messages)]]$content
  if (grepl("Correct", text)) "Order 118 ships on Monday." else "It ships on Monday."
})

ask <- function(prompt, ctx) {
  reply <- hr_call(ctx$client, prompt, trace = ctx$trace)
  if (!reply$ok) stop(reply$error)
  reply$text
}
draft <- hr_step("draft", function(input, ctx) {
  list(question = input, text = ask(paste("Answer this customer:", input), ctx))
})
send <- hr_step("send", function(input, ctx) {
  if (isFALSE(ctx$online)) stop("the mail server does not answer")
  paste("Sent:", input$text)
})

two <- hr_flow(draft, send, name = "two-steps")
two$run("Where is order 118?", list(client = cl, trace = hr_trace()))
#> [1] "Sent: It ships on Monday."
```

A step is a function of `(input, ctx)`. `input` is what the step before
it returned, and the first step gets what you gave `run()`. `ctx` is the
list you gave `run()`, with a few things added by the workflow. Two
habits in this code matter later:

- `ask()` sends each request with `trace = ctx$trace`. The trace records
  it, and the workflow’s spending limit counts it.
- `ask()` stops when the request failed. Otherwise the next step would
  send an empty reply.

For a real model, put a client from
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
in place of `cl`. “Clients” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
shows how.

## Add a check and a loop

The reply above does not name the order. Add a step that checks for the
number and one that corrects the reply.
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md)
says where a step stands:

``` r

number <- function(text) regmatches(text, regexpr("[0-9]+", text))
check <- hr_step("check", function(input, ctx) {
  input$passed <- grepl(number(input$question), input$text, fixed = TRUE)
  input
})
revise <- hr_step("revise", function(input, ctx) {
  input$text <- ask(paste("Correct this reply. Name the order:", input$text), ctx)
  input
})

checked <- hr_flow(draft, check,
                   revise = hr_node(revise, back_to = "check",
                                    when = function(x) !x$passed, max_times = 2),
                   send, name = "checked", max_usd = 0.10)
trace <- hr_trace()
checked$run("Where is order 118?", list(client = cl, trace = trace))
#> [1] "Sent: Order 118 ships on Monday."
hr_trace_events(trace)$detail
#> [1] "flow=checked; step=draft; pass=1; outcome=ran"     
#> [2] "flow=checked; step=check; pass=1; outcome=ran"     
#> [3] "flow=checked; step=revise; pass=1; outcome=ran"    
#> [4] "flow=checked; step=check; pass=2; outcome=ran"     
#> [5] "flow=checked; step=revise; pass=1; outcome=skipped"
#> [6] "flow=checked; step=send; pass=1; outcome=ran"
```

The last lines show each step in the order it ran. `check` ran twice,
and the second time `revise` was skipped because the reply had passed.

- `when` is a function of the step’s input. When it returns `FALSE`, the
  workflow skips the step, and any step that follows only skipped ones.
- `back_to` sends what the step returned to an earlier step. The steps
  after the loop wait until it is over.
- `after`, not needed here, names the steps a step follows. A step
  without it follows the one before it in the list, passing over a step
  that goes back.

For a branch without a loop, give two steps the same `after` and
opposite `when` functions. When they are the last steps, the workflow
returns what the one that ran returned.

## See it and replay it

[`hr_graph()`](https://elkronos.github.io/harnessr/reference/hr_graph.md)
draws a workflow. Put a log in `ctx` as `flow_log`, and the drawing
replays that run:

``` r

log <- hr_flow_log()
answered <- checked$run("Where is order 118?", list(client = cl, trace = hr_trace(), flow_log = log))
hr_graph(checked, run = log)
```

checked

- draft to check
- check to revise (if !x\$passed)
- revise to check (at most 2 times)
- check to send

Play the run, or go through it with “Next”. Select a box to read what
that step was given and what it returned. In your own R session the
graph opens in the viewer or the browser, and drawing it asks no model.
`hr_graph(checked)` draws the wiring alone, so you can look at a
workflow before you spend anything.

- **To keep or send it**, give `path = "checked.html"`. The file needs
  nothing else. It holds what the steps were given and returned, so read
  it before you share it.
- **To read the run as a table**, use `as.data.frame(log)`.

## Limit it

A loop needs two limits, and harnessr refuses one without them.
`max_times` is how often it may go back. `max_usd` is the most one run
may spend, in US dollars. This stand-in does not learn, so the loop
reaches `max_times`:

``` r

stubborn <- hr_mock_client("It ships on Monday.")
try(checked$run("Where is order 118?", list(client = stubborn, trace = hr_trace())))
#> Error : Flow 'checked' went back from 'revise' to 'check' 2 time(s), its limit, and was not done.
```

Nothing was sent. If a reply that failed its check is still of use to
you, set `at_limit = "go_on"` in
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md):
the workflow then goes on to `send` with the last version.

`max_usd` holds the requests made through `ctx`, as `ask()` makes them.
The workflow cannot see a request that a step sends in some other way.

## Ask a person first

You may want to read each reply before it leaves. Derive a new workflow
from `checked`: name the step to change and give a folder.

``` r

folder <- tempfile("replies-")
approved <- hr_flow(checked, send = hr_node(send, wait_for = "person"),
                    name = "approved", save_dir = folder)
try(approved$run("Where is order 118?", list(client = cl, trace = hr_trace())))
#> Error : Flow 'approved' waits for a person at step 'send'. See hr_flow_waiting(), answer with hr_flow_answer(), then run the flow on the same item again.
```

The run has ended, and no process waits. The question is in the folder.
Read it today or next week, then answer:

``` r

waiting <- hr_flow_waiting(folder)
waiting[, c("flow", "step")]
#>       flow step
#> 1 approved send
reply <- waiting$input[[1]]
reply$text
#> [1] "Order 118 ships on Monday."
reply$text <- "Dear Ada, order 118 ships on Monday."
hr_flow_answer(folder, "send", value = reply)
```

`value` replaces what the step would have been given. Leave it out to
approve the reply as it is. `approve = FALSE` ends the run. An answer
holds only for what you were shown: for another draft, the workflow asks
again. Whoever can write to the folder can answer, so keep it from
agents.

## Go on after a stop

With `save_dir`, the workflow saves what each step returned. Run it
again on the same item, and it takes up the work where it stopped. Here
the approved reply meets a mail server that is down, and then one that
works:

``` r

try(approved$run("Where is order 118?", list(client = cl, trace = hr_trace(), online = FALSE)))
#> Error : Flow 'approved', step 'send': the mail server does not answer
trace <- hr_trace()
approved$run("Where is order 118?", list(client = cl, trace = trace))
#> [1] "Sent: Dear Ada, order 118 ships on Monday."
trace$calls
#> [1] 0
```

The last run made no request: the draft, the correction and your answer
were saved. The same holds after a crash or an interrupt. In your own
work use a fixed folder such as `"runs/replies"`, since
[`tempfile()`](https://rdrr.io/r/base/tempfile.html) names a new one
each time.

- **A saved step runs again** when its code, its settings, its input or
  the client’s model changed. A change in a file or a web page that the
  step reads is not noticed. Give such a step `hr_node(save = FALSE)`,
  and it runs each time.
- **A finished item stays finished.** While nothing changed, running it
  once more returns the saved result and sends no second message. After
  a change to a step or to the model of the client, the steps it touches
  run again, and one that sends does send again.
- **`max_usd` covers all attempts at one item together.**
- **The files hold what the steps returned.** Keep the folder as private
  as that.

## Run steps at once

Steps that do not need each other can run at the same time.
`after = character(0)` starts a step from the item. A step that follows
several gets a named list:

``` r

lookup <- hr_flow(
  order = hr_node(hr_step("order", function(input, ctx) "It left on Friday."),
                  after = character(0)),
  policy = hr_node(hr_step("policy", function(input, ctx) "Delivery takes 3 days."),
                   after = character(0)),
  answer = hr_node(hr_step("answer", function(input, ctx) paste(input$order, input$policy)),
                   after = c("order", "policy")),
  name = "lookup", max_usd = 0.10)
lookup$run("Where is order 118?", list())
#> [1] "It left on Friday. Delivery takes 3 days."
```

As written, the steps run one after another. Add `workers = 2` to
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
to run `order` and `policy` together, each in an R process of its own.
This needs the future and future.apply packages; without them the steps
run in turn. Steps that run together each get an equal share of the
money left, so one of them can run out while the workflow still has
some.

## Start from a ready-made shape

Four functions do the wiring for you. You give the steps:

| Function | Shape |
|----|----|
| [`hr_flow_revise()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | draft, check, revise until it is good enough |
| [`hr_flow_route()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | one step chooses which step does the work |
| [`hr_flow_split()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | parts of a job, then a merge |
| [`hr_flow_vote()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md) | several answers, the most frequent wins |

The result is a workflow like the ones above: you can change its steps,
save it and limit it. In
[`hr_flow_revise()`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
the input of `revise` is only what `check` returned, so have `check`
pass the draft on, as ours does. In a vote, give the voters different
jobs or models: one model asked the same thing may repeat its own
mistake. Here three agents vote:

``` r

voters <- hr_mock_client(function(messages, params) {
  if (grepl("lawyer", messages[[1]]$content)) "No" else "Yes"
})
vote <- hr_flow_vote(list(engineer = ag_step("engineer", "Answer as an engineer."),
                          tester = ag_step("tester", "Answer as a tester."),
                          lawyer = ag_step("lawyer", "Answer as a lawyer.")),
                     name = "vote", max_usd = 1)
vote$run("Can we ship it?", list(client = voters, trace = hr_trace()))
#> $answer
#> [1] "Yes"
#> 
#> $votes
#> Yes  No 
#>   2   1 
#> 
#> $share
#> [1] 0.6666667
```

## Use agents as steps

[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
makes a step from a name and a job in words. It sends the request, so
you write no `ask()`. The agent gets what the steps it follows returned,
as text marked as data. It sees nothing else of the workflow, except
that a coding agent also has its task. An agent that must know more
needs a step that hands it over. In this workflow `both` puts the
sentence and the review together, so that `rewrite` sees the two:

``` r

team_cl <- hr_mock_client(function(messages, params) {
  job <- messages[[1]]$content
  if (grepl("Review", job)) {
    return(if (grepl("2024", messages[[2]]$content)) "APPROVED" else "Name the year.")
  }
  if (grepl("Correct", job)) "Revenue rose to 45.2 million in 2024." else "Revenue rose."
})
reviewed <- hr_flow(
  writer = ag_step("writer", "Write one sentence about revenue."),
  reviewer = ag_step("reviewer", "Review the sentence. Say only APPROVED, or what is wrong."),
  both = hr_step("both", function(input, ctx) {
    latest <- ctx$results[["rewrite"]]
    if (is.null(latest)) latest <- ctx$results[["writer"]]
    list(sentence = latest$text, review = input$text)
  }),
  rewrite = hr_node(ag_step("rewrite", "Correct the sentence as the review asks."),
                    back_to = "reviewer", max_times = 2,
                    when = function(x) x$review != "APPROVED"),
  final = hr_step("final", function(input, ctx) input$sentence),
  name = "write-and-review", max_usd = 1)
reviewed$run("Revenue for the annual report", list(client = team_cl, trace = hr_trace()))
#> [1] "Revenue rose to 45.2 million in 2024."
```

`ctx$results` holds the latest output of the steps before this one, and
of the step that goes back over it. There are three kinds of agent:

| You give [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md) | The agent |
|----|----|
| a name and a job | answers once |
| `tools`, read-only | looks things up, then answers |
| `config`, an [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) | is a coding agent, with a sandbox of its own for an [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md) |

Each can have its own `model`, `client` and `max_usd`. A workflow with
an agent needs `max_usd` too, which covers all of them, and each model
needs a registered price
([`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)).

A coding agent starts from its task’s commit and reads an earlier
agent’s patch. With `start = "patch"` it starts with that patch applied.
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
explains tasks, tests and sandboxes.

### A coding agent, then your approval

This workflow has a coding agent change a repository, reads its patch
and waits for you before it keeps the patch. First a repository with one
function, and a task:

``` r

repo <- tempfile("toy-")
dir.create(file.path(repo, "R"), recursive = TRUE)
writeLines("f <- function(x) x + 0", file.path(repo, "R", "a.R"))
git <- function(...) invisible(system2("git", c("-C", shQuote(repo), ...), stdout = TRUE))
git("init", "-q")
git("add", ".")
git("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")

rscript <- file.path(R.home("bin"), "Rscript")
task <- ag_task(repo, "Make f() add one to its argument.", id = "add-one", test_parse = "exit",
                test = c(rscript, "-e", "source('R/a.R'); stopifnot(f(1) == 2)"))
```

`review` takes the patch from `ctx$results$fix$patch`. `take` runs only
after you have said yes:

``` r

patches <- tempfile("patches-")
dir.create(patches)
fix_and_take <- hr_flow(
  fix = ag_step("fix", "Make the change the task asks for.", config = hr_config("automated")),
  review = hr_step("review", function(input, ctx) {
    list(passed = ctx$results$fix$passed, patch = ctx$results$fix$patch)
  }),
  take = hr_node(hr_step("take", function(input, ctx) {
    if (!isTRUE(input$passed)) stop("the tests did not pass")
    cat(input$patch, file = file.path(ctx$out, "accepted.diff"))
    "accepted.diff"
  }), wait_for = "person"),
  name = "fix-and-take", max_usd = 2, save_dir = file.path(patches, "saved"))
```

The task is the input of `run()`. A script plays the model here, with
one edit and a closing line:

``` r

edit <- list(path = "R/a.R", old_text = "x + 0", new_text = "x + 1")
coder <- hr_script_client(list(
  list(reply = "", tool_calls = list(list(id = "c1", name = "edit",
    arguments = jsonlite::toJSON(edit, auto_unbox = TRUE)))),
  "f() now adds one."))
try(fix_and_take$run(task, list(client = coder, trace = hr_trace(), out = patches)))
#> Error : Flow 'fix-and-take' waits for a person at step 'take'. See hr_flow_waiting(), answer with hr_flow_answer(), then run the flow on the same item again.
```

Read the patch, answer, and run the same task again. The agent does not
work twice:

``` r

cat(hr_flow_waiting(file.path(patches, "saved"))$input[[1]]$patch)
#> diff --git a/R/a.R b/R/a.R
#> index a2a3ff6..93a350e 100644
#> --- a/R/a.R
#> +++ b/R/a.R
#> @@ -1 +1 @@
#> -f <- function(x) x + 0
#> +f <- function(x) x + 1
hr_flow_answer(file.path(patches, "saved"), "take")
fix_and_take$run(task, list(client = coder, trace = hr_trace(), out = patches))
#> [1] "accepted.diff"
```

Your repository has not changed. Give the path of `accepted.diff` to
`git apply` there to make the change. A real model also needs a price
and the container sandbox (“Running with a real model” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)).
The tests then run in the container, where the path of Rscript on your
machine may not exist: write `"Rscript"` in `test` and build the task
again.

## Ways to arrange agents

The graphs of runs below can be played and explored: see “See it and
replay it” above. Take the plainest arrangement that does your work.
“Does it pay?” below shows how to compare it with one agent.

| You want | Arrangement | Example |
|----|----|----|
| a fixed order, with checks and loops | agents as steps | “Use agents as steps” above |
| one agent to give out jobs and use the answers | [a lead with subagents](#teams) | below |
| agents that weigh each other’s points | [peers](#peers) | below |
| messages only between those you link | [a network](#network) | below |
| a manager between the lead and the workers | [layers](#layers) | below |
| one team to go on from what another found | [several teams](#several-teams) | below |
| a workflow you have, as a part of a larger one | [a workflow in a step](#nested) | below |
| a cheaper model for some of the agents | [a model for each agent](#model-each) | below |
| several separate changes to one repository | a swarm, divided by you or by a model | “Dividing the work” in [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) |
| other settings for some of those changes | a configuration for each task | “Settings for each task” in [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) |
| a swarm, and then a review of its work | a swarm in a step | “A swarm in a step” in [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md) |

### Agents that work together

In a workflow you decide what each agent is given. In a team, from
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
agents send each other messages, in rounds. In a round, each agent with
something new to read works once. `shape` says who may write to whom.
With `"subagents"`, a lead gives jobs and the others answer it.

In the examples each agent has a stand-in of its own as `client`.
`reply()` makes one that changes its answer once it has read a certain
text. For real work leave `client` out, and each agent uses the one you
give `run()`.

``` r

reply <- function(first, then, after = "<message") {
  hr_mock_client(function(messages, params) {
    if (grepl(after, messages[[2]]$content, fixed = TRUE)) then else first
  })
}
research <- ag_team(
  lead = ag_step("lead", "Plan the work and answer.", client = reply(
    first = "TO: revenue\nFind the revenue for 2024.\nTO: costs\nFind the costs for 2024.",
    then = "The profit was 5 million.\nDONE")),
  revenue = ag_step("revenue", "Look up revenue.", client = hr_mock_client("It was 45 million.")),
  costs = ag_step("costs", "Look up costs.", client = hr_mock_client("They were 40 million.")),
  shape = "subagents", rounds = 3, max_usd = 1)
got <- hr_flow(team = research, name = "ask-a-team", max_usd = 1)$run(
  "What was the profit in 2024?", list(trace = hr_trace()))
got
#> <ag_step_result> team: done, 0 US dollars
#> The profit was 5 million.
#>   subagents, 2 round(s), 4 message(s); worked: lead 2, revenue 1, costs 1
hr_graph(research, run = got)
```

team

- lead to revenue
- lead to costs
- revenue to lead
- costs to lead

A team is a step, so run it in a workflow, as here. `got$status` says
why the team stopped, `got$messages` what was sent, and `got$log` who
worked when and what it cost. For coding agents in a team, see “How a
team differs” in
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md).

### Peers

Everyone works in the first round, and everyone writes to everyone:

``` r

review <- ag_team(
  tester = ag_step("tester", "Say what could fail.",
                   client = reply("The year is missing.", "Name the year first.\nDONE")),
  user = ag_step("user", "Say what is hard to read.",
                 client = reply("Whose profit?", "Name the company, then the year.\nDONE")),
  shape = "peers", rounds = 2, max_usd = 1)
got <- hr_flow(review = review, name = "peers", max_usd = 1)$run(
  "The profit was 5 million.", list(trace = hr_trace()))
got
#> <ag_step_result> review: done, 0 US dollars
#> ## tester
#> 
#> Name the year first.
#> 
#> ## user
#> 
#> Name the company, then the year.
#>   peers, 2 round(s), 4 message(s); worked: tester 2, user 2
hr_graph(review, run = got)
```

team

- tester to user
- user to tester

A team without a lead returns the last reply of each agent. To get one
answer, add a step after the team that joins them.

### A network

`links` says who writes to whom. Here the tester can send work back to
the builder:

``` r

links <- data.frame(from = c("designer", "builder", "tester"),
                    to = c("builder", "tester", "builder"))
network <- ag_team(
  designer = ag_step("designer", "Design it.", client = hr_mock_client("One total a month.")),
  builder = ag_step("builder", "Write the formula.",
                    client = reply("sum(x)", "sum(x, na.rm = TRUE)", after = "from=\"tester\"")),
  tester = ag_step("tester", "Look for faults.",
                   client = reply("It fails on a missing value.", "DONE", after = "na.rm")),
  shape = "network", links = links, rounds = 5, max_usd = 1)
got <- hr_flow(team = network, name = "network", max_usd = 1)$run(
  "Add up the sales.", list(trace = hr_trace()))
got$replies$builder$text
#> [1] "sum(x, na.rm = TRUE)"
hr_graph(network, run = got)
```

team

- designer to builder
- builder to tester
- tester to builder

The designer starts, since no link leads to it. An agent cannot choose
among its links: what it writes goes to all of them.

### Layers

A manager between a lead and the workers is a network too, with links
both ways:

``` r

links <- data.frame(from = c("lead", "manager", "manager", "manager", "text", "table"),
                    to = c("manager", "text", "table", "lead", "manager", "manager"))
layers <- ag_team(
  lead = ag_step("lead", "Say what the report needs.",
                 client = reply("A summary and a table.", "The report is ready.",
                                after = "both parts are ready")),
  manager = ag_step("manager", "Divide the work, then say when it is ready.",
                    client = reply("Text: write the summary. Table: list the figures.",
                                   "Lead: both parts are ready.", after = "from=\"table\"")),
  text = ag_step("text", "Write.", client = hr_mock_client("Profit rose in 2024.")),
  table = ag_step("table", "Make tables.", client = hr_mock_client("2023: 4. 2024: 5.")),
  shape = "network", links = links, rounds = 5, max_usd = 1)
got <- hr_flow(team = layers, name = "layers", max_usd = 1)$run(
  "Write the report on profit.", list(trace = hr_trace()))
hr_graph(layers, run = got)
```

team

- lead to manager
- manager to text
- manager to table
- manager to lead
- text to manager
- table to manager

Name first the agent that is to start: in a circle of links such as this
one, the first in the call does. The manager’s words reach the lead and
both workers, so have it say whom each part is for. A network has no
lead of its own, whatever its agents are called: it returns the last
reply of each. Here `got$replies$lead$text` is the answer of `lead`.

### Draw a team of your own

With `edit = TRUE` you can change a team in the drawing. Add an agent,
link it, give it a job, and copy the code below the graph into your
script:

``` r

hr_graph(layers, edit = TRUE)
```

team

- lead to manager
- manager to text
- manager to table
- manager to lead
- text to manager
- table to manager

The code has the names, the jobs and the links, and always makes a team
of the shape `"network"`. Add what else your agents need, such as a
model or tools.

### Several teams in one workflow

A team can follow another. It is given what the first one answered:

``` r

teams <- hr_flow(research = research, review = review, name = "two-teams", max_usd = 2)
log <- hr_flow_log()
teams$run("What was the profit in 2024?", list(trace = hr_trace(), flow_log = log))
#> <ag_step_result> review: done, 0 US dollars
#> ## tester
#> 
#> Name the year first.
#> 
#> ## user
#> 
#> Name the company, then the year.
#>   peers, 2 round(s), 4 message(s); worked: tester 2, user 2
hr_graph(teams, run = log)
```

two-teams

- research to review

Each team keeps its own `max_usd`, and that of the workflow covers both.

### A workflow in a step

A step can run a workflow you have already. This one runs `checked`,
from “Add a check and a loop”, once for each question in a list:

``` r

split <- hr_step("split", function(input, ctx) strsplit(input, "\n")[[1]])
answer <- hr_step("answer", function(input, ctx) {
  vapply(input, function(question) checked$run(question, ctx), "", USE.NAMES = FALSE)
})
each <- hr_flow(split, answer, name = "each-question", max_usd = 0.50)
log <- hr_flow_log()
each$run("Where is order 118?\nWhen does order 118 ship?",
         list(client = cl, trace = hr_trace(), flow_log = log))
#> [1] "Sent: Order 118 ships on Monday." "Sent: Order 118 ships on Monday."
hr_graph(each, run = log)
```

each-question

- split to answer

Give the inner workflow `ctx`, as here. Its requests then count toward
the `max_usd` of the outer one as well as its own. The log holds its
runs too, and `hr_graph(checked, run = log)` replays the last one.

### A model for each agent

`model` in
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
sets the model of one agent, in a workflow or in a team:

``` r

# Made-up names and prices, in US dollars per million tokens.
hr_register_model("small-model", context_window = 1e5, max_output = 4000,
                  input_usd = 1, output_usd = 2)
hr_register_model("large-model", context_window = 1e5, max_output = 4000,
                  input_usd = 5, output_usd = 20)
names_model <- hr_mock_client(function(messages, params) paste("Written by", params$model))
two_models <- hr_flow(
  writer = ag_step("writer", "Write a draft.", model = "small-model"),
  editor = ag_step("editor", "Improve the draft.", model = "large-model"),
  both = hr_step("both", function(input, ctx) c(ctx$results$writer$text, input$text)),
  name = "two-models", max_usd = 1)
log <- hr_flow_log()
two_models$run("Profit in 2024", list(client = names_model, trace = hr_trace(), flow_log = log))
#> [1] "Written by small-model" "Written by large-model"
hr_graph(two_models, run = log)
```

two-models

- writer to editor
- editor to both

When the models are at different providers, give each agent its own
`client` too.

### What is not possible

- **A team cannot be a member of a team.** Each member must come from
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
  and
  [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  refuses anything else. Use layers, or let one team follow another.
- **An agent cannot start new agents while it works.** harnessr has no
  tool for it. A lead gives jobs only to the agents you named. A model
  can choose the agents before the work begins, from parts and limits
  you give: see the next section.

``` r

try(ag_team(inner = review, extra = ag_step("extra", "Look."), shape = "peers", max_usd = 2))
#> Error in ag_team_agents(list(...)) : 
#>   Agent 'inner' of the team must come from ag_step().
```

## Let a model design it

When you cannot name the steps in advance, a model can choose them. You
give the task and the parts. It answers with a plan as data, and
[`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
turns the plan into a workflow. Nothing in it runs until you run it.

``` r

designer <- hr_mock_client(function(messages, params) {
  job <- messages[[1]]$content
  if (!grepl("You design a workflow", job)) {
    return(if (grepl("APPROVED", job)) "APPROVED" else "45.2 million")
  }
  '{"why": "One look, then an answer.", "result": ["answer"], "steps": [
    {"name": "look", "part": "reader", "job": "Find the revenue for 2024."},
    {"name": "answer", "part": "writer", "job": "Answer in one line.", "after": ["look"]}]}'
})
parts <- list(reader = ag_step("reader", "Look things up."),
              writer = ag_step("writer", "Write clearly."))
x <- ag_flow_design("What was the revenue in 2024?", parts, max_agents = 3, max_usd = 1,
                    client = designer)
x
#> <ag_flow_design> 2 step(s), for 0 US dollars
#>   why: One look, then an answer.
#>   look (reader), takes the task
#>       Find the revenue for 2024.
#>   answer (writer), after look
#>       Answer in one line.
#>   The result is that of answer.
#>   Nothing has run. To run it: x$flow$run(x$task, list(client = , trace = hr_trace()))
```

### The parts and limits you give

A part is an agent or a step of your own. An agent is described to the
model by its job. Describe any other step in `about`. The model may use
a part more than once and add to an agent’s job. It cannot change a
part’s tools, model or limits.

| Argument | What it limits | Default |
|----|----|----|
| `max_usd` | the design request and the workflow together | none: you must give it |
| `max_agents` | agents, with those in teams and those that check | 4 |
| `max_steps` | steps | 10 |
| `max_times` | how often a step may be done again | 3 |
| `shapes` | the kinds of team it may make | no teams |
| `max_rounds` | rounds of a team | 3 |

For a branch or a loop the model can name only conditions that you know:
`passed` and `approved`, their opposites, and functions you add in
`conditions`.

### Read it, edit it, then run it

Read the printed plan as you would a colleague’s: does each job say all
its agent needs, and is each step worth its cost? To change it, edit the
list `x$design` and give it back. No model is asked this time. Here you
have the answer checked:

``` r

plan <- x$design
plan$steps[[2]]$check_part <- "reader"
plan$steps[[2]]$check_job <- "Say only APPROVED when the line gives a figure, or what is missing."
plan$steps[[2]]$until <- "approved"
plan$steps[[2]]$max_times <- 1
edited <- ag_flow_design(x$task, parts, max_agents = 3, max_usd = 1, design = plan)
edited
#> <ag_flow_design> 2 step(s), for 0 US dollars
#>   why: One look, then an answer.
#>   look (reader), takes the task
#>       Find the revenue for 2024.
#>   answer (writer), after look, done again until approved, at most 1 time(s)
#>       Answer in one line.
#>       checked by reader: Say only APPROVED when the line gives a figure, or what is missing.
#>   The result is that of answer.
#>   Nothing has run. To run it: x$flow$run(x$task, list(client = , trace = hr_trace()))
edited$flow$run(edited$task, list(client = designer, trace = hr_trace()))
#> <ag_step_result> answer: answered, 0 US dollars
#> 45.2 million
```

`save_to = "plan.json"` writes the plan to a file, and
`design = "plan.json"` reads it back. To design and run in one call,
without a look in between, set `approve = FALSE`.

A designed workflow saves nothing by itself. To let it go on after a
stop, derive one with a folder, as in “Go on after a stop”:

``` r

designs <- tempfile("designs-")
kept <- hr_flow(edited$flow, save_dir = designs, name = "designed")
kept$run(edited$task, list(client = designer, trace = hr_trace()))$text
#> [1] "45.2 million"
trace <- hr_trace()
kept$run(edited$task, list(client = designer, trace = trace))$text
#> [1] "45.2 million"
trace$calls
#> [1] 0
```

The second run made no request. With a folder you can also have the
workflow wait for you at its end. Add a step such as
`approve = hr_node(hr_step("approve", function(input, ctx) input), wait_for = "person")`
to the same call, and answer it as under “Ask a person first”.

### What is refused

harnessr refuses a plan whole when it goes above a limit, names a part
or a condition you did not give, has steps that wait for each other, or
could end with no result. It does not cut the plan down. The task then
goes to `fallback`, or without one to the first agent in `parts`, and
the print says why:

``` r

refused <- ag_flow_design(x$task, parts, max_agents = 1, max_usd = 1, client = designer)
refused
#> <ag_flow_design> no design was used, for 0 US dollars: it uses 2 agents, above the 1 allowed
#>   $flow is the fallback.
refused$used
#> [1] "fallback"
```

`refused$flow` still runs, so look at `used` first. A plan that you give
in `design` gets no fallback: it is an error of class `ag_bad_design`,
for you to correct.

## What goes wrong

The first column has the class of the error, where there is one. An
error in the code of your own step names the workflow and the step, then
gives R’s message. `hr_trace_events(trace)$detail` shows which steps had
finished before it.

| You see | The cause | What to do |
|----|----|----|
| `hr_bad_flow` when you build it | the wiring cannot run, such as a name that is not a step, or a limit is missing | correct what the message names |
| `hr_flow_limit` | the loop reached `max_times` | read what the check wants; make the job clearer, raise `max_times` or use `at_limit = "go_on"` |
| `hr_flow_no_result` | each last step was skipped | add a step for the other case |
| `hr_flow_waits` | a step waits for a person | [`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md), then [`hr_flow_answer()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md) |
| `hr_flow_refused` | a person said no | change the draft, or answer again |
| `hr_flow_busy` | another R process works on the same item in the same folder | wait for it |
| `ag_step_failed` | an agent’s request failed or did not fit its limit | fix the cause the message gives and run it again |
| the money ran out | a limit in US dollars was reached: of the workflow, a team, an agent or the session (a team returns the status `"budget"` in place of an error) | raise the limit the message names and run again; with `save_dir`, finished steps are not paid for twice |
| an old result comes back | the step is saved, and what it reads has changed | `save = FALSE` for that step |
| a message is sent twice | R died after the step sent it and before the result was saved, or its input changed | have the step look for the message before it sends |
| an agent ignores something | it was not given it | add the step that knows it to `after`, or join the two as `both` does |

## Does it pay?

A workflow makes more requests than one call, so compare the two before
you rely on it. No study of harnessr shows yet that several agents, or a
designed workflow, do better than one. A workflow is an arm like any
other: give both to
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
with questions whose right answer you know and the same `max_usd`.

``` r

one <- hr_flow(two, name = "one-draft", max_usd = 0.10)
loop <- hr_flow(checked, name = "with-check")
questions <- c(a = "Where is order 118?", b = "When does order 118 ship?")
ref <- hr_reference(questions, labels = c("118", "118"), cluster = names(questions),
                    split = "test")
names_order <- hr_scorer(function(item, output, label) {
  ok <- grepl(label, output, fixed = TRUE)
  list(correct = ok, outcome = if (ok) "named" else "not named", failure_kind = NA)
}, name = "names_order")
bench <- hr_benchmark(list(one, loop), ref, runs = 5, client = cl, scorer = names_order)
aggregate(cbind(correct, tokens_out) ~ arm, bench, mean)
#>          arm correct tokens_out
#> 1  one-draft       0          8
#> 2 with-check       1         19
```

The stand-in was written to fail first, so these numbers show only how
to do it. For a fair test of your own:

- **Leave out the person and the folder.** A step that waits ends each
  run, and with a folder that already holds results a workflow looks
  cheaper than it is.
- **Score with something the workflow does not see.** If `check` and the
  scorer look for the same thing, as here, the loop can hardly lose. An
  agent returns a list, so a scorer reads `output$text`.
- **Add an arm that spends the extra money in a simpler way**, such as a
  second draft or a better model.
- **Try it without one step at a time.**
  `hr_flow(checked, revise = NULL, name = "no-loop")` drops the loop.
  Leave out each step that does not raise the score.

To compare designs, put
[`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
in a chain: it designs a workflow for each item.
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
explains how many questions you need and how to read the report.

A workflow with a coding agent needs repositories and tests in place of
questions, so test it with
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md).
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
does not take a workflow: its arms are an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
an
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
or an
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md).
Write a short runner of your own instead, as “A runner for any arm” in
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
shows. Give it `task` as the input of the workflow, leave out the step
that waits and the folder, as in
`hr_flow(fix_and_take, take = NULL, save_dir = NULL, name = "fix")`, and
return `correct = isTRUE(out$passed)`, where `out` is what the workflow
returned.

## Next

- [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md):
  settings, sweeps, skills and steps that run a program. They work in a
  workflow as in a chain.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md):
  registering a step, a reader, a tool or a verifier of your own.
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  and
  [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  finding out which design suits your work.
- [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md):
  several coding agents on one repository.
- [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md):
  which decisions to leave to a rule or a model.
- [`?hr_flow`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  and
  [`?hr_node`](https://elkronos.github.io/harnessr/reference/hr_node.md):
  every argument, loops within loops, and what is saved.
- [`?ag_step`](https://elkronos.github.io/harnessr/reference/ag_step.md),
  [`?ag_team`](https://elkronos.github.io/harnessr/reference/ag_team.md)
  and
  [`?ag_flow_design`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md):
  agents, teams and designs in full.
