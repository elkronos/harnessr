# Plan: memory across runs, choosing tools, a workflow engine, a vector index

Status: plan, checked once against the code, the rules in CONTRIBUTING.md and
the sources. Nothing here is built. It covers four things CONTRIBUTING.md keeps
out today, in the order to build them, with the rule change each needs. Each is
off by default and stays off until a measured result supports it.

Decided by a person: notes may be accepted without review when someone turns
that on, and the database is DuckDB.

## The order

| | What | Where | Why here |
|---|---|---|---|
| 1 | Memory across runs | agent layer | Most of it exists: an agent can already search a folder of notes. The missing part is making the notes and keeping them safe |
| 2 | A model choosing its tools | agent layer | A model already chooses among the tools a person offers. What is missing is a long list it can search, which pays only with many tools |
| 3 | A workflow engine | core | The largest change to the core. Nothing else here needs it |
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
notes <- ag_notes("notes/myrepo")            # a folder of small text files
ag_notes_propose(notes, runs, client, max_usd = 1)
ag_notes_review(notes)                       # what waits, with its source
ag_notes_accept(notes, ids, by = "me")
ag_notes_remove(notes, ids)                  # one note, or all from one run
use <- ag_notes_folder(notes, repo, to = "notes/for-this-run")
hr_config("automated", knowledge.sources = use)
```

`ag_notes_folder()` writes the notes that are accepted and still fit the
repository to a folder, as `gr_source_projection()` does for documents. The run
then needs no new setting, tool or prompt, and its record and resume check work
as they are.

A note holds one fact and where it came from: the run, the task, the commit,
and the files it is about, with their hashes. When one of those files changes,
the note is stale and is left out.

**Accepting without review.** `ag_notes(dir, accept = "tests_passed")` accepts a
note when the run it came from passed its tests. It is off unless a person gives
that argument, and is kept in the folder. Such a note names the rule as who
accepted it (`hr_decider("tests_passed", "rule")`), so a report never says a
person did. Passing tests show that the change worked, not that the note is true.
So there is also a limit on how many are kept, the oldest unread going first,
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

## 3. A workflow engine

**What it is for.** `hr_chain()` runs steps in a straight line: draft, then check,
then revise. It cannot do these:

| You want to | Example |
|---|---|
| repeat until something holds | revise until the check passes, 3 times at most |
| choose a path | a short document goes to one reader, a long one to another |
| do steps at once | three reviews of one draft, then merge them |
| go on after a stop | step 4 of 6 failed: start again at step 4 |

A step is an R function, so a loop or an `if` inside one step works today. What
that lacks is a record of each pass, and settings you can compare and sweep.

**What the evidence says.** A fixed line of steps did well against free agents on
SWE-bench Lite in 2024: 32% solved at 0.70 US dollars a task, against 23% at 1.62
for one agent with another model
([Agentless](https://dl.acm.org/doi/10.1145/3715754)). That supports simple
chains. The searches made for this plan found nothing that compares a graph of
steps with a chain. So this is a convenience until measured.

**Step 3a, no new code.** Take a workflow of yours that needs a row of the table.
Try it as a chain with the loop inside a step, or with the R package `targets`
around harnessr, which has the graph, parallel work and restarts. If one is good
enough, write a guide and stop.

**Step 3b.**

```r
flow <- hr_flow(
  draft  = draft_step,
  check  = hr_node(check_step, after = "draft"),
  revise = hr_node(revise_step, after = "check", back_to = "check",
                   when = function(x) !x$passed, max_times = 3L),
  final  = hr_node(final_step, after = "check", when = function(x) x$passed),
  name = "draft-check-revise")
```

It returns an `hr_arm()`, as a chain does, so it can be compared with a chain and
with one request, and `hr_set()` and `hr_sweep()` work on it. That needs the
core's own chain code, which is why it is in the core. Built in this order, each
part useful alone:

1. steps that depend on others. A cycle without `back_to`, or a missing input, is
   an error when the flow is built;
2. `when`, and `back_to` with a required `max_times`. What happens when the limit
   is reached is said in the flow: go on, or stop as failed;
3. each finished step saved, so a restart goes on from there. A step is run again
   when its code, settings or input changed, and one that was cut off counts as
   spent;
4. independent steps at the same time, up to a number you give, under one budget;
5. a guide to an agent run as a step. `hr_step()` can call `ag_run()` already.

A budget for the whole flow is required once it has a loop or parallel steps.

**Optional, later.** `hr_choice()`: a model picks the next step among those a
person listed. The choice and its reason are recorded.

**Not planned.** A scheduler, a server, a queue, triggers or a visual editor.

**Rule change.** "No general workflow engine" becomes: "No scheduler, server or
queue. Steps run as a chain, or as a graph a person wrote whose loops have a
limit." "A person composes the steps" stays. `hr_choice()` would need its own
change.

**Measured by.** The same workflow as a chain and as a flow: score, cost and time.
Restarts are tested by stopping at every step.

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

## Still open

1. **Which workflow needs a row of the table in item 3?** Without one, item 3
   stops at the guide.

## How far the sources go

The figures come from search summaries. The papers could not be opened from where
this was written. The figures given here for MemGovern, RAG-MCP and Evaluating
AGENTS.md were found in more than one place; the 4.7 points were found only in
summaries by others, and the LiveMCPBench, Agentless and grep results in one
search each. Two figures of an earlier draft, on accuracy falling from 15 to 640
tools, could not be found again and were taken out. Read the papers before citing
them in CONTRIBUTING.md.
