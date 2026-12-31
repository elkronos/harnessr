# Swarms and teams of agents

A swarm is several
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)s
at once, on one repository, from one commit, under one budget. The
agents do not talk to each other. git merges their patches, and a test
you write judges the result. Read
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
first: it explains tasks, runs, patches and sandboxes.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

## When to use several agents: a swarm or a team

Start with one agent. Divide the work when it holds pieces that are each
complete without the others and touch different functions. Give one
agent any work on the same function, and any work that needs the result
of other work. A swarm may finish sooner. Each agent reads the code
again, so do not expect a lower cost. harnessr has no measurement that
shows a swarm beats one agent.

| You want | Use | Do the agents talk? | What limits the cost |
|----|----|----|----|
| one change | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) | one agent only | the caps of its configuration |
| several separate changes | [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) | no | `max_usd`, and each run’s own caps |
| to compare one agent with several | [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md) in [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md) | no | one configuration’s caps, shared by all parts |
| steps in an order you fix, such as write then review | [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md) in [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md) | each reads what the step before it returned | `max_usd` of the flow |
| agents that answer each other | [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md) | yes, in rounds | `max_usd` of the team |

This guide is about swarms.
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
covers the last two rows. Its section “Ways to arrange agents” lists the
arrangements side by side, among them layers of agents and several
teams, with a small example of each.

## A first swarm, offline

You divide the work, and each agent gets one part. Their patches are
merged at the end, and one test runs on the result.

This repository has two functions. The three tasks are a fee, a shipping
rate and a check on negative prices:

``` r

repo <- tempfile("shop-")
dir.create(file.path(repo, "R"), recursive = TRUE)
writeLines("price <- function(x) x + 0", file.path(repo, "R", "price.R"))
writeLines("ship <- function(kg) kg * 1", file.path(repo, "R", "ship.R"))
git <- function(...) invisible(system2("git", c("-C", shQuote(repo), ...), stdout = TRUE))
git("init", "-q")
git("add", ".")
git("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")

# A test is a command. It passes when R ends without an error: `test_parse = "exit"`
# below tells harnessr to judge it by that alone.
check <- function(code) {
  load <- "source('R/price.R'); source('R/ship.R');"
  c(file.path(R.home("bin"), "Rscript"), "-e", paste(load, code))
}
fee_ok <- "stopifnot(price(1) == 2);"
ship_ok <- "stopifnot(ship(2) == 4);"
negative_ok <- "stopifnot(inherits(try(price(-1), silent = TRUE), 'try-error'));"

job <- function(id, prompt, code) {
  ag_task(repo, prompt, id = id, test = check(code), test_parse = "exit")
}
tasks <- list(
  job("fee", "Make price() add a fee of 1.", fee_ok),
  job("shipping", "Make ship() charge 2 per kg.", ship_ok),
  job("negative", "Make price() refuse a negative price.", negative_ok))
```

A stand-in plays the model, so you need no key and spend nothing. It
makes one edit for each task, written out here:

``` r

edits <- list(
  fee = list(path = "R/price.R", old_text = "x + 0", new_text = "x + 1"),
  shipping = list(path = "R/ship.R", old_text = "kg * 1", new_text = "kg * 2"),
  negative = list(path = "R/price.R", old_text = "x + 0", new_text = "{ stopifnot(x >= 0); x + 0 }"))
play <- function(edit) {
  hr_script_client(list(
    list(reply = "", tool_calls = list(list(id = "c1", name = "edit",
      arguments = jsonlite::toJSON(edit, auto_unbox = TRUE)))),
    "Done."))
}
# With a planner, this function also gets the undivided task, which has no edit.
stand_in <- function(task) {
  if (is.null(edits[[task$id]])) hr_mock_client("Done.") else play(edits[[task$id]])
}
```

Give
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
the tasks, the client, a new folder and the most the whole swarm may
cost:

``` r

config <- hr_config("automated", budget.max_usd = 1)
s <- ag_swarm(tasks, stand_in, config, dir = tempfile("swarm-"), max_usd = 3, workers = 1)
s
#> <ag_swarm> 3 of 3 task(s) finished, 0 US dollars spent
#>   passed       fee: R/price.R (also changed by negative)
#>   passed       shipping: R/ship.R
#>   passed       negative: R/price.R (also changed by fee)
#>   folder: /tmp/RtmpJY75LE/swarm-1c821282aca3c
```

Each agent passed the test of its own task. Two of them changed
`R/price.R`, so the three patches may not fit together. “Putting the
patches together” tests that.

## Dividing the work

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
holds you to three rules: the tasks are in one repository, they start
from one commit, and each has an `id` of its own. Two more are up to
you:

- **Give each task a test**, one that passes without the others’ work.
  An agent whose test fails gets the failure back and tries again, as in
  any run. A task with no test ends `"submitted"`, which means that
  nothing checked it.
- **Say in each prompt what is left to others**, when two tasks are
  close. The agents are not told of each other.

### Let a model divide it

A model can divide the work instead. Give one task and an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
with the most agents you allow:

``` r

planner <- ag_swarm_planner(max_agents = 2, client = hr_mock_client(
  '{"why": "Two files, and neither needs the other.", "parts": [
    {"name": "fee", "prompt": "Make price() add a fee of 1."},
    {"name": "shipping", "prompt": "Make ship() charge 2 per kg."}]}'))
both <- job("both", "Add a fee of 1 to price() and make ship() charge 2 per kg.",
            paste(fee_ok, ship_ok))
p <- ag_swarm(both, stand_in, config, dir = tempfile("planned-"), max_usd = 3, workers = 1,
              planner = planner)
p
#> <ag_swarm> 2 of 2 task(s) finished, 0 US dollars spent
#>   planner: divided the task
#>   submitted    fee: R/price.R
#>   submitted    shipping: R/ship.R
#>   folder: /tmp/RtmpJY75LE/planned-1c8211f26dd43
```

The planner makes one request. It reads the task and the names of the
files, not what is in them, then chooses one agent or several and says
what each does. Each agent is told its own part, what the others do and
the whole task.

You keep the limits. The planner cannot give a part a test, a tool, a
setting or a budget, so each part above ended `"submitted"`. The test of
the whole task judges them together:

``` r

whole <- ag_swarm_combine(p)
whole
#> <ag_swarm_combined> passed: 2 patch(es) merged (fee, shipping)
#>   folder: /tmp/RtmpJY75LE/planned-1c8211f26dd43/combined/try-1
hr_graph(p, combined = whole)
```

Swarm

- planner to fee
- planner to shipping
- fee to merge and test
- shipping to merge and test

Play it to see the parts go out and the patches come together. The box
of a part holds what its agent was asked, what it changed and what it
cost.

A plan with more agents than you allow, or one that cannot be read, is
refused. One agent then does the whole task, and the printed swarm says
why.

## What the agents share

| Shared by all | Each agent’s own |
|----|----|
| the commit they start from | a sandbox with its own copy of the files |
| `max_usd` | the caps of its run: dollars, steps, calls, tokens and time |
| the client and the configuration, unless you give one for each task | the conversation with the model |
| the settings of your R session | the patch, the test results and the run folder |

A change you have not committed is not in their copies. No agent sees
another’s edits, so none can build on them or work around them.

For a client of its own for each task, give a function of the task, as
`stand_in` is.

### Settings for each task

Give `config` a list of configurations, named by task id. Here the
second task may take more steps, 30 instead of 10, and cost more:

``` r

each <- list(fee = hr_config("automated", budget.max_usd = 1, budget.max_steps = 10),
             shipping = hr_config("automated", budget.max_usd = 2, budget.max_steps = 30))
e <- ag_swarm(tasks[1:2], stand_in, each, dir = tempfile("each-"), max_usd = 3, workers = 1)
e
#> <ag_swarm> 2 of 2 task(s) finished, 0 US dollars spent
#>   passed       fee: R/price.R
#>   passed       shipping: R/ship.R
#>   folder: /tmp/RtmpJY75LE/each-1c82181afa8a
```

For another model, set `model.actor` in that task’s configuration and
leave `model` out of
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
since `model` holds for all.

## What it may cost

You must give `max_usd`, and every configuration needs a dollar cap
(`budget.max_usd`, 3 US dollars by default). A run starts only when what
is spent plus the run’s full cap fits `max_usd`. So a swarm can stop
with money left: with a cap of 1 and a `max_usd` of 1.1, a swarm that
has spent 0.12 starts no further run.

- **To be sure that every task can start**, give `max_usd` the number of
  tasks times the cap. With a planner, count its most agents and one cap
  more: its request counts too.
- **To have several at work together**, set `workers`, up to 4. Agents
  start in batches of at most `workers`. A batch holds only as many as
  have their full cap free in `max_usd`, and the next batch waits for
  all of it to end. For four at once under the default cap, `max_usd`
  must be at least 12.

Every further try of a task counts toward `max_usd` as well.

## Putting the patches together

Patches that are right alone can break each other.
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
merges them in order on the starting commit, runs one test on the result
and asks no model. A patch that conflicts with those before it is left
out whole. Nothing is edited to fit.

``` r

first_try <- ag_swarm_combine(s, test = check(paste(fee_ok, ship_ok)), test_parse = "exit",
                              deliver = "branch")
first_try
#> <ag_swarm_combined> passed: 2 patch(es) merged (fee, shipping)
#>   left out negative: it conflicts in R/price.R
#>   folder: /tmp/RtmpJY75LE/swarm-1c821282aca3c/combined/try-1
hr_graph(s, combined = first_try)
```

Swarm

- fee to merge and test
- shipping to merge and test
- negative to merge and test (left out)

`passed` is the verdict of the test on what was merged. Read `left_out`
before you call the work done, and write a test that covers all the
tasks. The test above skips negative prices, so it could not tell that
they were missing.

`deliver = "branch"` makes a branch only when every task finished, every
patch merged and the test passed. Here it made none. To accept a part of
the work, name the tasks:

``` r

two <- ag_swarm_combine(s, tasks = c("fee", "shipping"), test = check(paste(fee_ok, ship_ok)),
                        test_parse = "exit", deliver = "branch")
two$delivered$branch
#> [1] "harnessr/combined-20261231-211437-1c82151dc313a"
```

You still merge the branch into yours. The task that was left out can
now start from it, with a test for all three:

``` r

again <- ag_task(repo, "Make price() refuse a negative price.", id = "negative",
                 ref = two$delivered$branch, test = check(paste(fee_ok, ship_ok, negative_ok)),
                 test_parse = "exit")
edit <- list(path = "R/price.R", old_text = "x + 1", new_text = "{ stopifnot(x >= 0); x + 1 }")
last <- ag_run(again, play(edit), config, run_dir = tempfile("run-"))
last$status
#> [1] "passed"
```

### A swarm in a step

A step of a workflow can run a swarm, combine it and hand the patch on.
Here an agent reviews it:

``` r

swarm_step <- hr_step("swarm", function(input, ctx) {
  s <- ag_swarm(input, stand_in, config, dir = tempfile("step-"), max_usd = 2, workers = 1)
  merged <- ag_swarm_combine(s, test = check(paste(fee_ok, ship_ok)), test_parse = "exit")
  list(passed = identical(merged$status, "passed"), left_out = merged$left_out, patch = merged$patch)
})
reviewer <- ag_step("reviewer", "Review the patch.", client = hr_mock_client(
  function(messages, params) {
    given <- messages[[2]]$content
    if (grepl("x + 1", given, fixed = TRUE) && grepl("kg * 2", given, fixed = TRUE)) {
      "The patch has both changes."
    } else "A change is missing."
  }))
reviewed <- hr_flow(swarm = swarm_step, reviewer = reviewer, name = "swarm-then-review", max_usd = 1)
log <- hr_flow_log()
reviewed$run(tasks[1:2], list(trace = hr_trace(), flow_log = log))
#> <ag_step_result> reviewer: answered, 0 US dollars
#> The patch has both changes.
hr_graph(reviewed, run = log)
```

swarm-then-review

- swarm to reviewer

The `max_usd` of the workflow does not count what the swarm spends, so
the swarm’s own limit adds to it: 3 US dollars at most here.
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
explains steps.

## Reading what happened

The swarm is a data frame with a row for each task. Printed, it puts
first what failed or did not start.

``` r

as.data.frame(s)[, c("task", "status", "changed", "overlaps", "tries", "spent_usd")]
#>       task status changed overlaps tries spent_usd
#> 1      fee passed    TRUE negative     1         0
#> 2 shipping passed    TRUE              1         0
#> 3 negative passed    TRUE      fee     1         0
```

| Column | What it says |
|----|----|
| `status` | how the run ended, or `"not_started"` |
| `failure_kind`, `error` | why it did not pass |
| `changed`, `files` | whether the patch holds a change, and in which files |
| `overlaps` | the other tasks that changed one of those files |
| `branch` | the task’s own branch, with `ag_swarm(deliver = "branch")` |
| `spent_usd`, `tries` | the cost over every try, and how many there were |
| `run_dir` | the folder of the latest try |

An overlap is a warning. git can merge two changes to one file when they
are far enough apart in it.

For one agent, read its folder: `ag_result(s$run_dir[1])` in R, or
`report.html` there in a browser. The merged result has a folder and a
report too: `first_try$run_dir`. For all the runs together, give
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
the folder `runs` inside the swarm’s folder:

``` r

ag_diagnose(file.path(attr(s, "dir"), "runs"))
#> <ag_diagnosis> 3 run(s), 0 issue(s)
#>   status: passed 3
#> - Of 2 second(s) in all, 0% went waiting on the model, 0% on tools (0% on test runs the model asked for) and 100% elsewhere (3 of the harness's own test runs, which these traces do not time, setup and the harness).
```

To follow a swarm while it works, wrap the call:
`hr_watch(ag_swarm(...), dir = "watch")`, with a folder outside the
swarm’s. With `workers = 1` this shows each request as it is made. With
more, it shows the requests and tool calls of a batch when the batch has
ended. Until then, look at the `trace.json` that each agent keeps in its
folder under `runs`.

## What goes wrong

The same call in the same `dir` goes on where the swarm stopped. It runs
what never started or was interrupted, and leaves alone what ended. Give
a fixed folder for this, such as `"runs/shop"`:
[`tempfile()`](https://rdrr.io/r/base/tempfile.html), used above, names
a new one each time, and a swarm in a new folder runs and pays for all
its tasks again.

| You see | The cause | What to do |
|----|----|----|
| `not_started` | the next run’s full cap did not fit `max_usd` | raise `max_usd` and make the call again; with the same `max_usd` nothing more starts |
| you interrupted R | agents stop before their next step | make the same call again; an interrupted task starts over |
| `error` | the provider or the sandbox failed, for example | fix the cause, then add `retry = "error"` |
| `failed` | the task’s test still failed after the repair rounds | read the run’s report, then add `retry = "failed"` or write a clearer task |
| `budget` | the run reached a cap of its own | a higher cap is another configuration, so give a new `dir` |
| `submitted`, `no change was made` | the agent did nothing | read the run’s report and write a clearer task |
| `left out`, a conflict | two agents changed the same lines, or lines next to each other | run that task again from the merged branch, as above; next time give both to one agent |
| all merged, then `failed` | right alone, wrong together | combine fewer tasks to find which, then give one agent the repair |
| an error of class `ag_swarm_changed` | the tasks or settings differ from those the folder began with | give the first ones, or a new `dir` |

`retry` tries each task once more for each call. Every try is kept.

## With a real model

A real model needs a dollar cap, a registered price and the container
sandbox. “Running with a real model” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
explains them. Give the client itself. The `workers` run in R sessions
of their own.

The tests run in the container, where the path of Rscript on your
machine may not exist. Change `check()` to name `"Rscript"`, then build
the tasks again. The two changes to `price()` conflicted above, so here
one agent makes both:

``` r

# Not run: it costs money.
check <- function(code) {
  load <- "source('R/price.R'); source('R/ship.R');"
  c("Rscript", "-e", paste(load, code))
}
tasks <- list(
  job("price", "Make price() add a fee of 1 and refuse a negative price.",
      paste(fee_ok, negative_ok)),
  job("shipping", "Make ship() charge 2 per kg.", ship_ok))

# Illustrative prices, in US dollars per million tokens.
hr_register_model("claude-sonnet-5-5", input_usd = 2, output_usd = 10)
client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
s <- ag_swarm(tasks, client, hr_config("automated"), dir = "runs/shop", max_usd = 6,
              workers = 2, model = "claude-sonnet-5-5", sandbox = "container")
ag_swarm_combine(s, test = check(paste(fee_ok, ship_ok, negative_ok)), test_parse = "exit",
                 deliver = "branch")
```

harnessr sends the workers your options, your key and the model’s
prices. A verifier or a sandbox you registered yourself goes in
`worker_setup`, a function that each worker runs first.

## How a team differs

Choose
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)
when agents need each other’s answers: a lead that gives out jobs, or
reviewers who weigh each other’s points. Peers read each other’s
messages in the next round. A lead’s jobs reach the others in the same
round, and their answers come back at its end.

|  | Swarm | Team |
|----|----|----|
| You call | [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) | [`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md), a step you run in [`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md) |
| Who works | coding agents | coding agents, agents that look things up with read-only tools, or agents that only write text |
| The work | a task for each agent | one task for the whole team |
| Patches are merged | once, when you ask | after each round that changed one |
| A conflict or a failed test | is reported to you | goes back to the agents as a message |
| It ends | when each run has ended | when they are done, have nothing new to read, or run out of rounds or money |

A coding agent keeps its sandbox to itself in a team too. “Agents that
work together” in
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)
has an example you can run.

## Is it better than one agent?

Measure it on tasks like yours before you rely on it.
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
makes an arm of an experiment in which several agents share a task and
their patches are merged.
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
explains arms, seeds and margins.

Give the parts by task id. A part is a prompt, or a prompt with a test
of its own. Here you divide in two a task with the id
`fix-and-document`, in another repository of yours that has a script
`check-f.R`:

``` r

ref <- ag_reference_config()
parts <- list(`fix-and-document` = list(
  fix = list(prompt = "Fix f() for negative input.", test = c("Rscript", "check-f.R"),
             test_parse = "exit"),
  document = "Document the return value of g()."))
swarm <- ag_swarm_arm(ref, parts)
swarm
#> <ag_swarm_arm> automated profile, 1 task(s) in 2 parts
#>   the whole arm is held to 3 US dollars and 120 calls a task
```

Every task of the experiment needs its parts in the list, or the
experiment stops before its first run. `parts` can also be a function
that takes the task and returns its parts, or a planner. To see whether
a model divides tasks well, compare three arms: one agent, your own
parts, and the planner’s.

``` r

# Not run. swarm_tasks: your own list of ag_task()s, each with its id in `parts`.
# client: as under "With a real model". A function given here takes (arm, seed).
runner <- ag_experiment_runner(client, model = "claude-sonnet-5-5", sandbox = "container")
arms <- list(one = ref, one_rerun = ref, swarm = swarm,
             planned = ag_swarm_arm(ref, ag_swarm_planner(max_agents = 4)))
ex <- hr_experiment(arms, swarm_tasks, runner, "runs/swarm", seeds = 1:5,
                    max_usd = 60, run_usd = 3, reruns = "one_rerun")
hr_experiment_report(ex, "one", rerun = "one_rerun")
```

A client function for
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
takes `(arm, seed)`. That differs from
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
whose client function takes the task.

Print `ex` before you read the scores. It says how many runs of each arm
ended in an error. Such runs say something about the setup, such as a
missing image, and nothing about the arms. The columns `stop_reason` and
`error` of `as.data.frame(ex)` say why, and
`table(as.data.frame(ex)$status)` counts every status.

Three rules keep the comparison fair:

- The caps of the configuration hold for the whole arm, a planner’s
  request included. Each part gets an equal share of what is left, and
  what it does not use passes on. This differs from
  [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
  where each run has the full caps.
- A part never sees the hidden tests, and a part without a test of its
  own is not given the task’s: that can fail until the other parts are
  done.
- The task’s tests alone decide the score, as for one agent. A part that
  failed, or whose patch conflicts with an earlier one, is left out and
  recorded.

These columns of `as.data.frame(ex)` say what happened. `swarm.json` in
the run folder has the outcome of each part.

| Column | Meaning |
|----|----|
| `swarm_parts`, `swarm_started`, `swarm_finished` | How many parts there were, made a model call, and ended `"passed"` or `"submitted"` |
| `swarm_merged`, `swarm_left_out` | How many patches went in, and the parts whose patch conflicted |
| `swarm_longest_s` | The seconds the longest part took |
| `swarm_note` | Why a part could not start, such as a cap whose share was too small, or why a plan was refused |
| `swarm_plan`, `swarm_plan_usd` | With a planner: `"divided"`, `"one"` or `"refused"`, and what its request cost |

Read `swarm_started` before the scores. A low cap divided among several
parts can be too small for any of them to begin, which says nothing
about swarms. The parts run one after another, so compare
`swarm_longest_s`, not `seconds`, with one agent’s time: with a worker
for each part, that is the least the parts could take.

## Where to go next

- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  what one run does and how to read it.
- [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  the policy, the sandboxes and the caps of each run.
- [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md):
  steps with loops and approval, agents as steps and teams.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  comparing arms and reading the report.
