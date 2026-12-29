# Plan: memory across runs, choosing tools, a workflow engine, a vector index

Status: plan. Nothing here is built. It covers four things CONTRIBUTING.md
keeps out today, in the order to build them, with the rule change each needs.
Each is off by default and stays off until a measured result supports it.

## The order

| | What | Where | Why here |
|---|---|---|---|
| 1 | Memory across runs | agent layer | Half of it exists: an agent can already search a folder of notes. The missing half is making the notes |
| 2 | A model choosing its tools | agent layer | Small. A model already chooses among the tools a person offers. What is missing is a long list it can search |
| 3 | A workflow engine | core | The largest change to the core, and nothing above needs it. A model choosing the next step reuses the allowlist of item 2 |
| 4 | A vector index | separate package | Needed only when notes or documents outgrow what is there. Item 1 shows whether they do |

Each item starts with an experiment that needs little or no new code, and
goes on only if that says so. Items 1 and 2 can be built at the same time.
Items 3 and 4 do not depend on each other.

## Rules for all four

- A person turns it on, by name, in the configuration. No profile, overlay
  or model does.
- Requests, cache keys and hashes do not move while it is off.
- What it costs counts toward the caps a run already has. No model may raise
  a cap.
- A model may never change tests, graders, evaluation sets, references,
  gates or budgets, whether through a note, a tool or a step.
- What it did is in `run.json`, the report and the experiment's columns.

## 1. Memory across runs

**What exists.** `knowledge.sources` offers a folder read-only through
`search_knowledge` and `read_knowledge`. `scratch.file` is a notes file for one
run. `ag_diagnose()` and `ag_trace_mine()` say why runs failed.

**What the evidence says.** It is mixed, and it shapes the design.

- Context files written by a model lowered task success a little and raised
  cost by more than 20%; those written by developers helped little or not at
  all ([Evaluating AGENTS.md](https://arxiv.org/abs/2602.11988)).
- Banks of past experience that an agent looks things up in raised the rate of
  solved SWE-bench Verified tasks by 4.65%
  ([MemGovern](https://arxiv.org/abs/2601.06789)) and by 4.7 points on average
  ([subtask-level memory](https://arxiv.org/abs/2602.21611)).

So notes are looked up when needed, never added whole to the instructions.

**Step 1a, no new code.** Write ten to twenty short notes on one repository by
hand. Compare an arm with `knowledge.sources` set to that folder with one
without. If good notes written by a person do not help, stop here.

**Step 1b, making notes.**

```r
notes <- ag_notes("notes/myrepo")            # a folder of small text files
ag_notes_propose(notes, runs, client)        # one capped request a run
ag_notes_review(notes)                       # what waits, with its source
ag_notes_accept(notes, ids, by = "me")     # only accepted notes are offered
hr_config("automated", memory.notes = "notes/myrepo")
```

A note holds one fact and where it came from: the run, the task, the commit,
and the files it is about, with their hashes. It is marked stale when one of
those files changes, and is then no longer offered.

**Safeguards.**

- A note comes from text a repository can influence, so an unreviewed one is a
  way to instruct later runs. A person accepts notes. An automated run cannot.
- A note is scanned for secrets before it is written.
- A note from a run on a task with hidden tests says so, and an experiment
  refuses notes made from any task it scores. Otherwise memory would leak
  answers.
- A run records the notes it was offered and those it read, by hash. A resume
  stops when they changed.

**Optional, later.** `accept = "rule"`: a note is accepted without a person when
the run it came from passed its tests. It needs your decision (below).

**Rule change.** The core keeps "No long-lived memory engine". The agent layer
gains: "Notes kept between runs, which a person turned on and accepted, looked
up by the model and never added whole to its instructions."

**Measured by.** Tasks solved and cost per solved task, on tasks later than the
runs the notes came from. Also: share of runs that read a note, and solved rate
with stale or wrong notes planted.

## 2. A model choosing its tools

**What exists.** The model chooses freely among the tools offered. `ag_tool()`
makes one from an R function and `tools.extra` offers it.

**What the evidence says.** It matters with many tools. Selection accuracy
fell from 92.4% with 15 tools to 78.2% with 640
([2607.15593](https://arxiv.org/abs/2607.15593)). Searching for tools first
raised it from 13.6% to 43.1% and halved the prompt
([RAG-MCP](https://arxiv.org/abs/2505.03275)). Offering too few of those found
hurt ([LiveMCPBench](https://arxiv.org/abs/2508.01780)). With a handful of
extra tools, expect no gain.

**Step 2a, no new code.** Compare `tools.extra` with none, with the three tools
that fit the tasks, and with all you have. If all is as good as three, stop.

**Step 2b.** One new setting, `tools.pool`: tools a person allows, whose
definitions are not sent. The model gets two tools instead:

- `find_tools(query)` returns up to five names, descriptions and arguments.
- `use_tool(name, args)` runs one, with its arguments checked as now.

The list of tools in the request stays the same throughout a run, so the
provider's prompt cache still works. The search is by words, as in
`search_knowledge`.

**Step 2c.** Skills through the same pool: `find_tools()` also lists the
`hr_skill()`s a person allowed, and using one returns its instructions.

**Safeguards.** The rule for `tools.extra` holds: read-only tools only, named by
a person, a run that sees one change the workspace stops. The policy sees the
tool's own name, not `use_tool`. The run records each search and each choice.

**Rule change.** The core keeps "no model choosing its own tools or skills". The
agent layer's rule on tools adds: "A person may allow a pool the model
searches. It cannot use, or learn of, a tool outside it."

**Measured by.** Tasks solved, right tool chosen, prompt tokens and calls, at 5,
20 and 100 tools.

## 3. A workflow engine

**What exists.** `hr_chain()` runs steps in a line, as an arm you can compare.
Steps can be functions, commands or registered ones. A chain has no branch, no
loop, no parallel steps and no restart in the middle.

**What the evidence says.** I found no result that a graph of steps scores
better than a chain. This is a convenience, so it needs a use of yours that a
chain cannot do. For pipelines around harnessr, the R package `targets` already
gives a graph, parallel work and restarts. A guide on using the two together may
be all you need.

**Step 3a, no new code.** Write down two or three workflows you want. Try each
as a chain, or as `targets` around harnessr. If both work, write the guide and
stop.

**Step 3b.**

```r
flow <- hr_flow(
  draft  = draft_step,
  check  = hr_node(check_step, after = "draft"),
  revise = hr_node(revise_step, after = "check", when = failed, max_times = 3L),
  final  = hr_node(final_step, after = c("draft", "revise")),
  name = "draft-check-revise")
```

It returns an `hr_arm()`, as a chain does, so it can be compared with a chain and
with one request. The parts, each useful alone and built in this order:

1. steps that depend on others, checked for cycles and missing inputs when the
   flow is built;
2. `when`, and loops with a required `max_times`;
3. each finished step saved, so a restart goes on from there. A step is run again
   when its code, settings or input changed;
4. independent steps at the same time, up to a number you give;
5. an agent run as a step, `ag_step()`, from the agent layer.

**Optional, later.** `hr_choice()`: a model picks the next step among those a
person listed. The choice and its reason are recorded, and every path has an
end.

**Not planned.** A scheduler, a server, a queue, triggers or a visual editor.

**Rule change.** "No general workflow engine" becomes: "No scheduler, server or
queue. Steps run as a chain, or as a graph a person wrote whose loops have a
limit." The part of the multi-agent rule that says "A person composes the steps"
stays.

**Measured by.** The same workflow as a chain and as a flow: score, cost and time.
Restarts are tested by stopping at every step.

## 4. A vector index

**What exists.** `hr_embed()`, embedders of your own, and search by cosine
similarity, by words, or both. The vectors are kept in memory for the session,
so a new session asks and pays for them again.

**What the evidence says.** Plain search held up well against vectors for
agents, and which one won depended on how results were delivered
([Is Grep All You Need?](https://arxiv.org/abs/2605.15184); on conversations,
not code). Speed is not the reason either: measured here, searching 20,000
vectors of 1,536 numbers in plain R takes 0.3 seconds and 246 MB. By size alone,
100,000 would need about 1.2 GB and 1.5 seconds. Above that, or when
several people share an index, a database pays.

**Step 4a, no new code.** On your own questions, compare word search, vectors and
both, with what exists. If word search is as good, stop.

**Step 4b, in the core: a small contract.** `hr_register("index", ...)` with four
functions: add, search, delete and describe. It holds ids, text, vectors and
simple fields, and knows nothing of documents. The built-in one keeps a folder of
files. An index records the model that made its vectors and refuses a search
with another.

**Step 4c, separate packages.** One adapter for a database you name, such as
DuckDB (a file on your machine) or PostgreSQL with pgvector (shared). It passes a
test that harnessr supplies. harnessr itself gains no dependency.

**Safeguards.** Text sent to an embedding service leaves your machine: the
adapter says so, and `offline_only` stops it. Deleting a document deletes its
vectors. Access to the database uses the same credential hiding as a client.

**Rule change.** "No vector database" becomes: "No vector database in this
package. The core has a contract for an index, and a separate package may
connect one."

**Measured by.** Whether the right passage is in the top five, the answer's score,
cost and time, for word search, vectors in memory and the database.

## What an experiment costs

Every first step needs a real model, so a person starts it. Two arms, 20 tasks
and 3 repeats are 120 runs. At a cap of 1 US dollar a run, that is at most 120 US
dollars, and `max_usd` can hold it lower. 20 tasks show only a large effect; a
small one needs more.

## Decisions for a person

1. **May notes ever be accepted without you?** Recommended: no, until step 1b has
   a result.
2. **Which workflows can a chain not do for you?** Without one, item 3 stops at
   the guide.
3. **Which database, if any?** Recommended: DuckDB, unless an index must be
   shared.

## How far the sources go

The figures are from search summaries of the papers. The papers could not be
opened from where this was written. Read them before citing them in
CONTRIBUTING.md.
