# Design: `ag_swarm()`, several coding agents under one budget

Status: draft for review. Nothing here is implemented.

## Summary

Add one opt-in function to the agent layer. A person gives it a list of
independent coding tasks. It runs each task as an ordinary `ag_run()`, several
at a time, under one dollar budget, and returns one table with a patch and a
branch per task.

It is a thin wrapper: `hr_experiment()` already supplies the workers, the
shared budget, the results file and the restart. The new work is a safe
interface, a clear result, and later a check that the patches work together.

No model plans the tasks, talks to another agent, or merges anything.

## What was checked

These ran offline with scripted clients on 0.9.0.9001, with the `copy`
sandbox, using `hr_experiment()` with
`ag_experiment_runner(..., deliver = "branch")`:

| Check | Result |
|---|---|
| Four tasks on two workers, one configuration, one seed | All passed, one branch each |
| `max_usd` below the cost of one run (`run_usd`) | No run started; the result said `"budget"` |
| The same call again in the same folder | No task ran twice |
| Merging the four branches, which touched different files | Merged cleanly |
| A worker that changed nothing, on a repository whose tests already pass | Reported `passed` with an empty patch and no branch |

Not checked: a real model, the container sandbox, real spending, and tasks
that touch the same files.

## Why wrap it

Using `hr_experiment()` directly works, but it is easy to get wrong:

- It speaks of arms, seeds and correctness, not of tasks and branches.
- `max_usd` and `run_usd` are optional, so a person can leave the total
  uncapped.
- The branch names are in each run's `result.json`, not in the table.
- A task's `ref` defaults to `HEAD`. A commit made while the swarm runs would
  give later tasks another starting point.
- `deliver` reaches `ag_run()` only through the runner's `...`, which is
  documented for sandbox arguments. It works today, but nothing promises it.
- An empty patch can read as a pass, as the last check shows.

## Interface

```r
ag_swarm(tasks, client, config = hr_config("automated"), dir,
         max_usd, workers = 2L, model = NULL, sandbox = NULL,
         deliver = c("patch", "branch"), worker_setup = NULL, ...)
```

| Argument | Meaning |
|---|---|
| `tasks` | A list of `ag_task()`s with distinct ids, all in one repository |
| `client` | A client, or a function that returns one, as `ag_experiment_runner()` takes |
| `config` | One `hr_config()` for every task |
| `dir` | The swarm's folder. No default, as with `run_dir` |
| `max_usd` | The budget for the whole swarm. Required and finite |
| `workers` | Runs at a time, 1 to 4, the limit `hr_experiment()` sets |
| `deliver` | As in `ag_run()` |
| `worker_setup` | As in `hr_experiment()` |
| `...` | Passed to every run's sandbox, such as `image` or `memory` |

It returns an `ag_swarm`: a data frame with one row per task given, including
tasks that did not start.

| Column | Meaning |
|---|---|
| `task`, `status`, `failure_kind` | As in `ag_result` |
| `changed` | Whether the patch holds any change |
| `files` | The files the patch touches |
| `overlaps` | The other tasks whose patches touch one of those files |
| `branch`, `run_dir` | Where the change and its record are |
| `spent_usd` | `NA` when unknown |

The attributes hold the base commit, the total spent and why the swarm
stopped. Printing it puts what needs attention first: failures, passes with no
change, overlaps, and tasks not started.

## Behaviour

1. **Check.** Refuse duplicate ids, tasks from different repositories, a
   configuration with its dollar cap off, a model with no registered price, or
   `max_usd` below one run's cap. Nothing has been sent or written yet.
2. **Pin the base.** Resolve every task's `ref` to a commit and store it in
   the swarm's folder. A restart uses the stored commit. Tasks with different
   base commits are refused, since their patches could not be compared.
3. **Run.** Call `hr_experiment()` with one arm, one seed, and
   `run_usd = budget.max_usd`.
4. **Collect.** Read each run with `ag_result()` and build the table.

### Budget

A run starts only while the amount spent plus one full run cap fits in
`max_usd`. A batch of parallel runs starts only when all of it fits. A run of
unknown cost counts as its full cap. These are `hr_experiment()`'s rules.

With `max_usd = 5` and a 1 dollar cap per run, any five tasks can run. More
can run when earlier ones cost less than their cap. No run's cap is raised or
lowered to use what is left.

### Failure and restart

A task that fails does not stop the others. A second call with the same
folder runs only tasks that never started or were interrupted. An interrupted
task starts again from the base commit, and what it spent still counts.

### Limits

- `hr_experiment()` sends runs in batches, so a slow task holds up the next
  batch. This is acceptable for up to four workers. Changing it belongs in
  the core, as a separate proposal.
- Approval functions cannot ask a person from a worker process, so calls the
  policy would ask about are denied. The `automated` profile is the default
  for that reason.
- Each worker may start its own container. The help page should point to
  `ag_sandbox_size()` for choosing `workers`.

## Safety

- Every run keeps its own sandbox, policy and caps. The swarm adds a limit and
  removes none.
- There is no `allow_uncapped`. Someone who needs an uncapped run can call
  `ag_run()`.
- No patch is applied to the user's working tree. A configuration with
  `safety.apply_patch` on is refused, since parallel runs would write to the
  same tree.
- Agents cannot see each other's work, messages or run folders.
- Requests and cache keys do not change for anything that exists today.

## Phase 2: check the patches together

Patches that pass alone can conflict, or merge cleanly and still break each
other. A second function would test that, with no model calls:

```r
ag_swarm_combine(swarm, tasks = NULL, test, deliver = c("patch", "branch"))
```

It applies the passed patches in the order given to a sandbox copy at the base
commit, then runs `test` on the result. When a patch does not apply, it leaves
that patch out, names it and goes on. When the combined tests fail, it reports
the failure and makes no branch. It never edits a patch to make it fit.

Phase 1 is useful alone, since a person can merge the branches. Until phase 2
exists, the help page must say that passing separately does not mean passing
together.

## Left out

| Idea | Why not now |
|---|---|
| A model that splits a goal into tasks | A wrong split wastes every run after it, and nothing here measures split quality yet |
| Messages between agents | Adds cost and a new route for untrusted text, with little evidence of benefit for coding |
| A model that resolves conflicts | It would write code no task's tests cover |
| Racing several agents on one task | A different feature: it needs a rule for picking a winner without the hidden tests |
| More than four workers | The core refuses it |

## Evidence

The evidence supports a narrow first version. It does not show that swarms
beat one agent on code.

- Anthropic reports that a multi-agent research system beat a single agent by
  90.2% on its internal research evaluation. It also reports about 15 times
  the tokens of a chat, and that "most coding tasks involve fewer truly
  parallelizable tasks than research" [1].
- CooperBench gives two coding agents compatible features that touch
  overlapping code. Success was about 25%, roughly half that of one agent
  doing both. Messages reduced conflicts and did not significantly improve
  success [2].
- A comparison at matched token budgets found results from +80.8% on
  decomposable financial reasoning to -70.0% on sequential planning [3].

Source 1 was read in full. **Sources 2 and 3 were read only as search
summaries**, because arxiv.org was not reachable. Check their figures against
the papers before citing them in CONTRIBUTING.md.

Together they suggest independent tasks, no messaging, a warning on overlap,
and a combined test.

## Rule change

CONTRIBUTING.md bars multi-agent orchestration from the core and the document
layer. The agent layer's list of what it may do does not mention it. Add
there:

> - Several runs at once on tasks a person wrote, each in its own sandbox,
>   under one budget that is on by default and that no model may change. No
>   run starts another, and no model plans tasks, passes messages between
>   runs or merges their patches.

The core and document-layer rule stays. The sentence in
`vignettes/compose.Rmd` that says harnessr has no multi-agent orchestration
needs a pointer to the new function.

## Work

Phase 1:

- `R/agent-swarm.R`, using core exports and agent-layer objects only.
- `tests/testthat/test-agent-swarm.R`, offline: the budget stop, a restart, the
  pinned base after a new commit, an empty patch, overlapping files, one
  failing task among several, a worker that dies, and each refusal.
- Help page, `_pkgdown.yml`, a row in `NOTES-primitives.md`, NEWS.md, a
  section in `vignettes/agent.Rmd`, the rule change, and the golden and layer
  records.

Phase 2 adds `ag_swarm_combine()` with tests for a conflict and for patches
that merge cleanly but fail together.

## Measuring it

Before any guide recommends a swarm over one agent, run a study with
`hr_experiment()`. Build each item from two to four independent tasks in one
repository, and compare:

- one agent given all of them, with a cap of B dollars;
- a swarm with `max_usd = B`, then `ag_swarm_combine()`.

Score both on the same hidden tests, run on the combined result. Report
success, dollars spent and elapsed time. Include items whose tasks touch the
same files, reported apart. This needs phase 2, a real model and a budget a
person approves.

## Decisions needed

1. **Name.** `ag_swarm()` is easy to find but suggests agents that cooperate.
   `ag_run_many()` says what it does. This draft recommends `ag_swarm()`, with
   a first help sentence that says the agents work independently.
2. **Scope of the first release.** Phase 1 alone, or both phases. This draft
   recommends phase 1 first.
3. **The rule change** above, which is the maintainer's call.

## Sources

1. Anthropic, "How we built our multi-agent research system", 2025.
   <https://www.anthropic.com/engineering/multi-agent-research-system>
2. "CooperBench: Why Coding Agents Cannot be Your Teammates Yet", 2026.
   <https://arxiv.org/abs/2601.13295>
3. Kim and others, "Towards a Science of Scaling Agent Systems", 2025.
   <https://arxiv.org/abs/2512.08296>
