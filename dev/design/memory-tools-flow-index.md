# Plan: memory across runs, choosing tools, workflows and teams, a vector index

Status: plan, checked against the code, the rules in CONTRIBUTING.md and
the sources. Step 1b, making notes, is built (`R/agent-notes.R`), and so are
step 3b, `hr_flow()` with branches and loops
(`R/core-compose-flow.R`) and agents as steps (`R/agent-step.R`), and
saved progress (`R/core-compose-flow-save.R`), steps at the same time, steps that
wait for a person (`R/core-compose-flow-wait.R`) and ready patterns
(`R/core-compose-flow-patterns.R`). Step 3c, agents working together, is built too
(`R/agent-team.R`), and so is step 3d, a model that designs the workflow
(`R/agent-flow-design.R`), without the parts marked "Later". The rest is not, and no benefit is measured yet. It covers four things CONTRIBUTING.md keeps
out today, in the order to build them, with the rule change each needs. Each is
off by default and stays off until a measured result supports it.

Decided by a person: notes may be accepted without review when someone turns
that on; the database is DuckDB; people build workflows by hand, with loops and
agents given to steps, and a model may design one when someone turns that on;
agents can work together as peers, as a network or as subagents.

## The order

| | What | Where | Why here |
|---|---|---|---|
| 1 | Memory across runs | agent layer | Most of it exists: an agent can already search a folder of notes. The missing part is making the notes and keeping them safe |
| 2 | A model choosing its tools | agent layer | A model already chooses among the tools a person offers. What is missing is a long list it can search, which pays only with many tools |
| 3 | Workflows and teams | core for the graph, agent layer for agents and teams | The largest item, in parts that are each useful alone |
| 4 | A vector index in DuckDB | separate package | Needed when notes or documents outgrow what is there. Uses the ways in that exist, so harnessr changes little or not at all |

No item needs code from another, so the order may change. This one puts first
what reuses most and has evidence for coding agents.

## Rules for all four

- A person turns it on, by name. A new setting is `"locked"`: an overlay, a
  profile or a model cannot set it.
- Requests, cache keys and hashes do not move while it is off.
- What it costs counts toward the caps a run already has. No model may raise
  a cap.
- A model may never change tests, graders, evaluation sets, references,
  gates or budgets, whether through a note, a tool or a step.
- What it did is in `run.json`, the report and the experiment's columns.
- It works in the workers of `hr_experiment()` and `ag_swarm()`, or says before
  the first run that it cannot.

## 1. Memory across runs

**What exists.** `knowledge.sources` offers files or a folder read-only through
`search_knowledge` and `read_knowledge`. The run records their hash, and a
resume stops when they changed. `scratch.file` is a notes file for one run.
`ag_diagnose()` and `ag_trace_mine()` say why runs failed.

**What the evidence says.** It is mixed, and it shapes the design.

- Context files written by a model lowered task success a little and raised
  cost by more than 20%; those written by developers helped little or not at
  all ([Evaluating AGENTS.md](https://arxiv.org/abs/2602.11988)).
- Memory of an agent's own earlier work, kept by step, raised the rate of solved
  SWE-bench Verified tasks by 4.7 points on average
  ([subtask-level memory](https://arxiv.org/abs/2602.21611)). A bank made from
  135,000 repairs by people raised it by 4.65%
  ([MemGovern](https://arxiv.org/abs/2601.06789)): that supports curated notes,
  not an agent's own.
- Memory can be poisoned by someone who only sends requests, and checks by a
  model did not stop it ([MINJA](https://arxiv.org/abs/2503.03704)). Notes that
  are harmless one by one can do harm together
  ([Benign Alone, Harmful Together](https://arxiv.org/abs/2608.01759)).

So notes are few, looked up when needed, and never added whole to the
instructions.

**Step 1a, no new code.** Write ten to twenty short notes on one repository by
hand. Compare an arm with `knowledge.sources` set to that folder with one
without. Look first at whether the agent reads the notes at all.

**Step 1b, making notes.**

```r
notes <- ag_notes("notes/myrepo", repo = ".") # a folder of small text files
ag_notes_propose(notes, runs, client, max_usd = 1)
ag_notes_add(notes, "...", "R/a.R", by = "me")   # one you write yourself
ag_notes_review(notes)                       # what waits, with its source
ag_notes_accept(notes, ids, by = "me")
ag_notes_remove(notes, ids)                  # one note, or all from one run
use <- ag_notes_folder(notes, to = "for-runs")
hr_config("automated", knowledge.sources = use)
```

`ag_notes_folder()` writes the notes that are accepted and still fit the
repository to a folder, as `gr_source_projection()` does for documents. The run
then needs no new setting, tool or prompt, and its record and resume check work
as they are.

A note holds one fact and where it came from: the run, the task, the commit,
and the files it is about, with their hashes. When one of those files changes,
the note is stale and is left out. The file as the run's own patch left it counts as
unchanged.

**Accepting without review.** `ag_notes(dir, accept = "tests_passed")` accepts a
note when the run it came from passed its tests. It is off unless a person gives
that argument, and is kept in the folder. Such a note names the rule as who
accepted it (`hr_decider("tests_passed", "rule")`), so a report never says a
person did. Passing tests show that the change worked, not that the note is true.
So there is also a limit on how many are kept (`max_notes`), the oldest going first,
and `ag_notes_remove()` takes back all from a run.

**Safeguards.**

- A note is text a repository can influence, so it can carry instructions to
  later runs. Review is the main guard; the switch above gives it up, and its
  help page says so.
- A note is scanned for secrets before it is written.
- **Leaks into experiments.** A note can give away an answer. The coding-agent
  runner refuses a note made from a task it is about to score, and one from a
  commit that is not an ancestor of the task's. The second matters because
  `ag_mine_tasks()` makes tasks from past commits, and later notes may describe
  the fix.
- Notes stay with one repository.

**Rule change.** The core keeps "No long-lived memory engine". The agent layer
gains: "Notes kept between runs, looked up by the model and never added whole to
its instructions. A person turns them on and accepts them, or turns on a rule
that does."

**Measured by.** Tasks solved and cost per solved task; the share of runs that
read a note; and the solved rate with wrong notes planted. Three arms: no notes,
reviewed notes, and notes accepted by the rule.

## 2. A model choosing its tools

**What exists.** The model chooses freely among the tools offered. `ag_tool()`
makes one from an R function and `tools.extra` offers it. `hr_tool_loop()` does
the same outside a coding run.

**What the evidence says.** It matters with many tools. Searching for tools first
raised the right choice from 13.6% to 43.1% and halved the prompt
([RAG-MCP](https://arxiv.org/abs/2505.03275)). Offering one tool found instead of
five hurt ([LiveMCPBench](https://arxiv.org/abs/2508.01780)). Both tests had far
more tools than most people have. With fewer than about 20, expect no gain: that
number is a guess to test.

**Step 2a, no new code.** Compare `tools.extra` with none, with the few tools that
fit the tasks, and with all you have. With fewer than about 20 tools, and no loss
from offering all, stop: the model can already choose.

**Step 2b.** One new locked setting, `tools.pool`: tools a person allows, whose
definitions are not sent. The model gets two tools instead:

- `find_tools(query)` returns up to five names, descriptions and arguments.
- `use_tool(name, args)` runs one, with its arguments checked as now.

The list of tools in the request stays the same through a run, so a provider's
prompt cache still works. The search is by words.

**Step 2c, only if you use skills.** A coding run takes no `hr_skill()` today, so
this is new work: `find_tools()` also lists the skills a person allowed, and using
one returns its instructions. Its scripts are never run.

**Safeguards.** Every rule for `tools.extra` holds for the pool: read-only tools
only, a run stops when one changes the workspace, each tool's name, version and
description are in `run.json`, and a run does not resume when one changed. The
policy and the caps on a tool's output see the tool's own name, not `use_tool`.
The record holds each search and each choice.

**Rule change.** The core keeps "no model choosing its own tools or skills". The
agent layer's rule on tools adds: "A person may allow a pool the model
searches. It cannot use, or learn of, a tool outside it."

**Measured by.** Tasks solved, right tool chosen, prompt tokens and calls, with
5, 20 and 100 tools.

## 3. Workflows and teams

Two ways to make a workflow, and three ways for agents to work together in one.

- **By hand.** A person writes the steps, loops and branches, and gives an agent
  to any step.
- **By a model**, when a person turns it on: the model designs the workflow from
  parts the person listed.
- **Together**, as peers (all equal), a network (linked as the person says) or
  subagents (a lead and those it directs).

**What exists.** `hr_chain()` runs steps in a straight line. `ag_swarm()` runs
several agents that do not talk, and `ag_swarm_planner()` lets a model divide one
task among them, once. `ag_swarm_combine()` merges their patches and tests the
result. A step is an R function, so a loop, an `if` or an `ag_run()` inside one
works today, without a record of each pass.

### What the evidence says

Marked **read** when the figures were taken from the paper itself, from the
sections that matter here; the rest is from search summaries.

| Finding | Source | What it means here |
|---|---|---|
| One agent playing every role in turn matched teams that use one model on most of 7 benchmarks, at lower cost. On HotpotQA one of the two workflows lost about 4 points | [Strong single agent](https://arxiv.org/abs/2601.12307), read | Every comparison has a one-agent arm. A team is most likely to pay with different models, tools or parallel work |
| Teams gained up to 81% on a task that splits into parts and lost 39% to 70% on tasks done in order. Errors grew 17 times in independent agents and 4 times under a lead | [Scaling agent systems](https://arxiv.org/abs/2512.08296) | Fit the shape to the task. Subagents are built first |
| Two coding agents that could message each other solved about 30% fewer tasks than one agent. Messages cut merge conflicts and did not raise success | [CooperBench](https://cooperbench.com/static/pdfs/main.pdf) | Peers on code are an experiment, not advice |
| With a faulty agent, a hierarchy lost 5.5%, a flat group 10.5% and a line 23.7%. When messages were lost, flat groups did best | [Resilience](https://arxiv.org/abs/2408.00989), [Message faults](https://arxiv.org/abs/2610.15459) | No shape is best at everything, so the shape is a setting |
| Harmful instructions copy themselves from agent to agent through messages. Marking who sent a message helped only together with other defences | [Prompt Infection](https://arxiv.org/abs/2410.07283) | A message is data from another agent, never an instruction with a person's authority |
| Improving workflows by model fell from 55.9% to 47.4% on MATH without a fixed set of operations, and to 49.1% without checking each change | [CE-Graph](https://arxiv.org/abs/2510.10035), read | A model designs only from listed parts, and its design is checked before it runs |
| When outputs of steps were blanked on purpose, changing the workflow as it ran finished 87% to 93%, against 0% to 67%. Five trials a task | [Flow](https://github.com/tmllab/2025_ICLR_FLOW), ICLR 2025, read | Changing a design between steps is worth trying later |
| Workflows made from past runs, with a check around each step, raised success on repeated web tasks from 24.2% to 70.1% | [ReUseIt](https://doi.org/10.1145/3742413.3789083), read | Steps have checks, and a workflow that worked can be saved and used again |
| With ready patterns to start from, 9 people made a first working workflow in 9.9 minutes, against 18.0 | [FlowForge](https://arxiv.org/abs/2507.15559), read | Ship named patterns, not only parts |

Two surveys, read, gave the list of parts and the need for limits on every layer
([2508.01186](https://arxiv.org/abs/2508.01186),
[2612.03811](https://arxiv.org/abs/2612.03811)). Two papers on science workflows,
read, show agents with narrow roles whose results a simulator or a person checks
([MADA](https://arxiv.org/abs/2603.11515), and a chemical process design paper
at AAAI 2026).

### Step 3a, no new code

Take one task of yours that splits into parts and one that must be done in order.
Compare one agent, `ag_swarm()` and a chain with the loop inside a step. This says
whether any of what follows can pay on your work.

### Step 3b: workflows by hand

```r
flow <- hr_flow(
  draft  = draft_step,
  check  = hr_node(check_step, after = "draft"),
  revise = hr_node(ag_step("editor", "Fix what the check found.",
                           config = cfg, model = "small-model"),
                   after = "check", back_to = "check",
                   when = function(x) !x$passed, max_times = 3L),
  final  = hr_node(final_step, after = "check", when = function(x) x$passed),
  name = "draft-check-revise", max_usd = 5)
```

It returns an `hr_arm()`, as a chain does, so it can be compared with a chain and
with one agent, and `hr_set()` and `hr_sweep()` work on it. That needs the core's
own chain code, so `hr_flow()` is in the core. `ag_step()`, an agent given one
job, is in the agent layer. In this order, each part useful alone:

1. steps that depend on others. A cycle without `back_to`, or a missing input, is
   an error when the flow is built;
2. `when`, and `back_to` with a required `max_times`. The flow says what happens at
   the limit: go on, or stop as failed;
3. `ag_step(name, job, ...)`: an agent with its own job, model, tools and caps. It
   may be a coding agent (`ag_run()`) or one that only reads (`hr_tool_loop()`);
4. each finished step saved, so a restart goes on from there. A step runs again
   when its code, settings or input changed, and one that was cut off counts as
   spent;
5. independent steps at the same time, up to a number you give;
6. a step that waits for a person: `hr_node(wait_for = "person")`;
7. patterns to start from: draft and revise, route, split and merge, vote.

### Step 3c: agents working together

One function and one idea: who may send a message to whom.

```r
ag_team(lead = ag_step("lead", ...), tests = ag_step("tests", ...),
        docs = ag_step("docs", ...),
        shape = "subagents",          # or "peers", or "network" with `links`
        links = NULL,                 # network: data.frame(from, to)
        rounds = 3L, max_usd = 10)
```

| Shape | Who talks to whom | Try it for |
|---|---|---|
| `"subagents"` | the lead gives jobs and reads results; the others answer only the lead | work that splits into parts |
| `"peers"` | everyone to everyone, each round | reviewing, weighing options, voting |
| `"network"` | only along the links you give | work with a known flow of information, such as design to build to test |

A team is a step, so it goes in a flow, and a flow can have several. Built in the
order of the table: subagents have the best evidence, and a network is the general
case of both.

How it runs:

- **In rounds.** Each agent works, then messages are delivered, then the next round
  starts. That makes a run repeatable and gives a place to stop, save and restart.
- **Coding agents** each keep their own sandbox. Patches are merged by git and
  tested by the harness, as in `ag_swarm_combine()`. A conflict goes back to the
  lead, or to the agents whose patches conflict, as a message. No model merges.
- **It ends** when the lead or all peers say they are done, at `rounds`, when a
  round changes nothing, or at a cap. The report says which.

The hard part is a coding agent going on with its earlier work after a message. A
run today starts from a commit and ends. It needs to start from a commit and a
patch. That is the first thing to build here, and the least certain.

### Step 3d: a model designs the workflow

```r
ag_flow_design(task, parts = list(read_step, tester, editor),
               shapes = "subagents", max_agents = 4L, max_usd = 10,
               approve = TRUE)
```

- The model gets the task and the names and descriptions of the parts. It returns
  a flow as data, never as code. It may choose the parts, their order, the
  branches, the loops, the shape, the number of agents and each agent's job.
- As built, its loops have one form: an agent's work is checked and done again until
  a condition holds. Free wiring of loops, as `hr_node()` allows, let a design revise
  an old draft or lose the revised one.
- The same checks as for a flow by hand run before anything else does. A design
  that fails them is refused whole, and the person's own flow, or one agent, does
  the task.
- With `approve = TRUE`, the default, a person sees the design first. A person may
  turn that off, to let the model design and run it.
- The design's request counts toward `max_usd`. The design is saved, and a person
  can edit it and use it again.
- **Later:** the model may change the design between steps, a set number of times,
  within the same limits. **Later:** designs made from runs that went well.

`ag_swarm_planner()` stays: it is the smallest case, one division and no messages.

### Limits

- `max_usd` is required for a flow with a loop, parallel steps or an agent, and for
  every team and design. It covers everything inside, and each agent keeps its own
  caps too.
- Agents, rounds, loops and the size of a message have limits a person sets. No
  model may raise one.
- An agent may start another only as a lead in a team, only from the members or
  parts a person listed, and one level deep unless a person allows two.
- A message is scanned for secrets, marked with who sent it, and given as data. An
  agent keeps its own tools and permissions whatever a message says.
- Tests, graders and protected files stay out of reach of every member.
- Every message, choice and design is in the record.

**Not planned.** A scheduler, a server, a queue, triggers or a visual editor.

**Rule changes.** Two, each made when its step is built.

- Core: "No general workflow engine" becomes "No scheduler, server or queue. Steps
  run as a chain, or as a graph whose loops have a limit." The core keeps its rule
  against multi-agent orchestration.
- Agent layer: "No run starts another, and no model passes messages between runs or
  merges their patches" becomes "Runs start others and pass messages only inside a
  team a person set up, with a limit on agents, rounds, depth and cost that no
  model may change. A model may design a workflow from parts a person listed, when
  that person turns it on. No model merges patches."

**Measured by.** One agent, a chain, a flow by hand, each shape and a design by a
model, on the same tasks at the same `max_usd`: tasks solved, cost and time.
Report tasks that split and tasks done in order apart, since the evidence says
they differ. Also: messages sent, rounds used, and the solved rate with one
member made to give wrong answers. Restarts are tested by stopping at every step.

## 4. A vector index in DuckDB

**What exists.** `hr_embed()`, embedders of your own, and document readers that
rank one document's chunks by vectors, or by vectors and words together
(`fusion = "rrf"`). There is no index over a collection. Vectors are kept for the
session only, in a cache of 128 MB: about 10,000 vectors of 1,536 numbers. Past
that, or in a new session, they are asked for and paid for again.

**What the evidence says.** Plain search held up well against vectors for
agents, and which one won depended on how results were delivered
([Is Grep All You Need?](https://arxiv.org/abs/2605.15184); on conversations,
not code). So an index must beat word search on your questions, not only be
faster.

**Measured for this plan.** R searches 20,000 vectors of 1,536 numbers held in
memory in 0.3 seconds, using 246 MB. DuckDB 2.0.1 searched 100,000 on disk,
exactly, in 0.34 seconds on 4 threads, from a file of 875 MB. The reason for
DuckDB is then keeping the vectors and searching a collection, not speed on a
small one.

**Step 4a, no new code.** On one of your collections, compare word search (the
`search_docs` tool) with ranking by vectors. If word search is as good, stop.

**Step 4b, a separate package**, `harnessr.duckdb`. It needs nothing new in
harnessr:

- a function that makes or updates an index from files or chunks. A text whose
  hash is already there is not embedded again;
- a read-only tool, registered with `hr_register("tool", ...)`, which an agent
  gets when `tools.extra` names it;
- a retrieve step for `hr_chain()`, made with `hr_step()`.

It is separate because the R package `duckdb` needs R 4.2 and harnessr supports
4.1. DuckDB's own vector function is enough: no extension is downloaded.

**Step 4c, only with a second database.** A shared contract in the core,
`hr_register("index", ...)`. One adapter does not need it.

**Safeguards.**

- An index records the model and the length of its vectors and refuses others.
  `hr_embed()` replaces a failed request with word-overlap vectors by default, and
  those must never be stored among real ones: the package asks for
  `fallback = "error"`.
- DuckDB lets one process write, and others open the file only when none does. An
  index is made first; runs and workers open it read-only.
- Text sent to an embedding service leaves your machine: the help page says so,
  and `offline_only` stops it. Making an index takes `max_usd`.
- Removing a document removes its text and vectors.
- A run records the index's hash, and a resume stops when it changed.

**Rule change.** None is needed: the rule already sends such things to a separate
package. For clarity it would read "No vector database in this package; a
separate package may connect one."

**Measured by.** Whether the right passage is in the top five, the answer's score,
cost and time, for word search, vectors in memory and DuckDB.

## How each result is judged

Register the comparison before scoring it (`hr_register_contrasts()`), and use
tasks nobody tuned on. A default changes only through the steps CONTRIBUTING.md
gives.

The number of tasks decides what a comparison can show. A simulation, with tasks
of mixed difficulty, 3 repeats an arm and arms paired by task, gives the chance of
finding a real gain:

| Real gain | 20 tasks | 50 | 100 | 200 | 400 |
|---|---|---|---|---|---|
| 5 points | 10% | 17% | 33% | 58% | 86% |
| 10 points | 24% | 54% | 83% | 99% | 100% |
| 20 points | 64% | 97% | 100% | 100% | 100% |

The papers on memory report about 5 points. So 20 tasks cannot show that notes do
not help. They show whether the feature is used, what it costs and whether it does
clear harm.

- **Stop** when it is not used, costs more than you would pay, or its interval
  rules out a gain you care about.
- **Go on** when it is used and does no clear harm.
- **Turn it on by default** only after a comparison large enough for the gain
  claimed.

Every such run needs a real model, so a person starts it. Two arms, 20 tasks and 3
repeats are 120 runs: at a cap of 1 US dollar a run, at most 120 US dollars. With
400 tasks it is at most 2,400. `max_usd` can hold it lower.

## How far the sources go

Where item 3 says "read", the figures come from the paper itself. All the others
come from search summaries, since the papers could not be opened from where this
was written. Those for MemGovern, RAG-MCP, Evaluating AGENTS.md, CooperBench and
Scaling agent systems were found in more than one place; the 4.7 points for
memory were found only in summaries by others, and the rest in one search each.
Two figures of an earlier draft, on accuracy falling from 15 to 640 tools, could
not be found again and were taken out. Read a paper before citing it in
CONTRIBUTING.md.
