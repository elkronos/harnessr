# Design: coding-agent swarms, as a tool and as a testable arm

Status: draft for review, second version. Nothing here is implemented.

## Summary

Three opt-in functions in the agent layer:

| Function | What it is for |
|---|---|
| `ag_swarm_arm()` | Test a swarm: an arm for `hr_experiment()`, beside any other arm |
| `ag_swarm()` | Use a swarm: run a list of tasks at once under one budget |
| `ag_swarm_combine()` | Check that separate patches work together |

A swarm here is several ordinary `ag_run()`s on work a person divided. The
agents do not talk to each other. No model plans the work, starts another run
or merges anything.

The functions reuse `hr_experiment()` for workers, budget, records and
restarts, and `ag_run()` for everything inside a run.

## What changed from the first version

The first version proposed `ag_swarm()` alone. Testing it showed these gaps:

| Gap | Now |
|---|---|
| A swarm could not be an arm in an experiment, so it could not be compared with one agent | `ag_swarm_arm()` |
| `hr_experiment()` runs seeds 1 to 5 by default, so each task would run, and be paid for, five times | One seed, set by the wrapper |
| `offline_only`, registered prices and registered tools do not reach worker sessions | The wrapper carries what it can and checks the rest before spending |
| Two compatible edits near each other were rejected as a conflict | Three-way apply |
| One configuration for every task | One, or one per task |
| A task that ended in an error could not be tried again in the same folder | `retry` |

## Using it as an arm

```r
ref <- ag_reference_config()
parts <- list(`fix-and-doc` = list(
  fix = list(prompt = "Fix f() for negative input.", test = c("Rscript", "check-f.R"),
             test_parse = "exit"),
  doc = "Document the return value of g()."))

arms <- list(one = ref, one_rerun = ref, swarm = ag_swarm_arm(ref, parts))
runner <- ag_experiment_runner(client, model = "claude-sonnet-5-5", sandbox = "container")
ex <- hr_experiment(arms, tasks, runner, "runs/swarm", seeds = 1:5,
                    max_usd = 60, run_usd = 3, reruns = "one_rerun")
hr_experiment_report(ex, "one", rerun = "one_rerun")
```

Nothing else changes for the user: the runner, tasks, preview and report are
the ones they already use.

```r
ag_swarm_arm(config, parts)
```

`parts` is a list by task id, or a function of the task that returns that
task's parts. A part is a prompt, or a list with `prompt`, `test` and
`test_parse`. A part without a test ends `"submitted"`. It does not inherit
the whole task's test, because that can fail until the other parts are done,
and the agent would spend its repair rounds on work that is not its own.

For each task and seed the arm:

1. pins the task's `ref` to a commit;
2. runs each part from that commit, one after another;
3. applies the patches of the parts that ended `"passed"` or `"submitted"`,
   in order;
4. runs the task's visible and hidden tests once on the result.

**The task's own tests alone decide `correct`,** as they do for one agent. A
part that failed or conflicted is recorded and does not settle the score.

**The caps of `config` hold for the whole arm.** Each part gets an equal share
of what is left, so an unused share passes to later parts. One agent and a
swarm with the same configuration can therefore spend the same at most. This
is the rule `ag_edits_arm()` follows, and its code for lowering caps should be
shared, not copied.

**Parts run one after another inside the arm.** `hr_experiment()` may already
run four arms at once, and nesting would multiply containers. The record says
how long the longest part took, as a lower bound on the time with enough
workers.

The record has the fields of `ag_experiment_runner()`, with totals over the
parts, plus `swarm_parts`, `swarm_passed`, `swarm_left_out`,
`swarm_combined` and `swarm_longest_s`. `swarm.json` in the run folder has the
detail. The hash covers the configuration and the parts, with a function
hashed as its code. The object keeps its configuration in `config`, which is
where `hr_experiment_preview()` looks for the cap.

Hidden tests are never given to a part. Files they replace are removed from
every part's workspace, as `ag_run()` does. A task with no parts is an error
for that run and sends nothing.

## Using it for work

```r
ag_swarm(tasks, client, config = hr_config("automated"), dir, max_usd,
         workers = 2L, model = NULL, sandbox = NULL,
         deliver = c("patch", "branch"), approve_rules = NULL,
         retry = character(), worker_setup = NULL, ...)
```

| Argument | Meaning |
|---|---|
| `tasks` | A list of `ag_task()`s with distinct ids, in one repository |
| `client` | A client, or a function that returns one, as `ag_experiment_runner()` takes |
| `config` | One `hr_config()`, or a list of them by task id |
| `dir` | The swarm's folder. No default, as with `run_dir` |
| `max_usd` | The budget for the whole swarm. Required and finite |
| `workers` | Runs at a time, 1 to 4 |
| `deliver`, `approve_rules` | As in `ag_run()` |
| `retry` | Statuses to try again, such as `"error"` |
| `worker_setup` | As in `hr_experiment()`, for what cannot be carried over |
| `...` | Passed to every run's sandbox, such as `image` or `memory` |

The smallest call is `ag_swarm(tasks, client, dir = "runs/a", max_usd = 5)`.

It returns a data frame of class `ag_swarm`, one row per task given,
including tasks that did not start:

| Column | Meaning |
|---|---|
| `task`, `status`, `failure_kind`, `error` | How the run ended |
| `changed` | Whether the patch holds any change |
| `files`, `overlaps` | The files it touches, and the other tasks that touch them |
| `branch`, `run_dir` | Where the change and its record are |
| `spent_usd` | `NA` when unknown |

Printing puts first what needs attention: failures, passes with no change,
overlaps and tasks not started.

### Before it spends

It refuses, with nothing sent:

- duplicate ids, or tasks from different repositories or commits;
- a dollar cap that is off, a real model with no registered price, or
  `max_usd` below the largest cap of any one run;
- a configuration with `safety.apply_patch` on, since parallel runs would
  write to one working tree;
- a name in `tools.extra` or `verifier.kind` that a worker does not have.

It pins every task to a commit and keeps it in `dir`, so a commit made while
the swarm runs, or before a restart, does not move the starting point.

### What reaches the workers

Workers are new R sessions. The wrapper passes on the options that differ
from their defaults, `offline_only` above all, and the price and limits of the
models in use. A registered tool or verifier is a function the wrapper cannot
rebuild, so `worker_setup` must register it. The check above names what is
missing.

A client function that reads a variable from the global environment also fails
in a worker. The help page should say to pass values in through the function's
own environment.

### Budget, failure and restart

- A run starts only when the amount spent plus its full cap fits `max_usd`. A
  batch starts in parallel only when all of it fits. A run of unknown cost
  counts at its cap.
- One failed task does not stop the others.
- The same call again runs only what never started or was interrupted. An
  interrupted task starts over from the pinned commit, and its spending
  counts.
- `retry = "error"` runs again the tasks whose latest try ended that way, once
  per call. Each try is recorded under the next seed, so the first stays on
  record and both count toward the budget.
- Workers take tasks in batches, so a slow task leaves the others idle. Put
  tasks of similar size together. Changing this belongs in the core.

## Checking patches together

```r
ag_swarm_combine(swarm, tasks = NULL, test, test_parse = c("testthat", "exit"),
                 deliver = c("patch", "branch"), sandbox = NULL, ...)
```

It applies the patches of passed tasks, in order, to a sandbox at the pinned
commit, runs `test`, and returns the verdict, the combined patch and what was
left out. It makes no model call and never edits a patch.

- It applies with `git apply --3way`. A patch that conflicts is left out and
  named, and the workspace goes back to its state before that patch.
- With `deliver = "branch"` it makes a branch only when every patch went in
  and the tests passed.
- A real model's code runs in the container sandbox, by the rule `ag_run()`
  uses.

The arm uses the same internal function, with the hidden tests. It should go
through the existing test gate, so protected files and the model's own test
files are treated as in any run.

## What was checked

Everything ran offline on 0.9.0.9001 with stand-in clients and the `copy`
sandbox, using `hr_experiment()` and throwaway prototypes of the arm and of
the combine step.

One agent against a two-part swarm, scored on the same hidden tests:

| Task | One agent | Swarm |
|---|---|---|
| Two edits far apart in one file | passed | passed |
| Two edits two lines apart | passed | passed with three-way apply, conflict without |
| Two parts that edit the same line | passed | second patch left out |
| Two parts that pass alone and break together | failed | both parts passed, the combined test failed |

These show that the arm runs and the checks work. The clients were scripted,
so they say nothing about which arm is better.

| Also checked | Result |
|---|---|
| Preview and report with the arm in place | Both work; the preview takes the arm's cap from `config` |
| Four tasks, two workers, `deliver = "branch"` | Four branches, which merged cleanly |
| Budget below one run's cap | No run started |
| Runs costing 0.40 under a 1.00 cap, budget 2.00 | Three ran, 1.20 spent |
| Runs of unknown cost, cap 1.00, budget 2.00 | Two ran |
| Same call again | Nothing ran twice, errors included |
| Retry of one error under seed 2 | Only that task ran; both tries counted |
| Interrupted, then restarted | The interrupted task ran again; its spending counted |
| One configuration per task | Each run had its own cap |
| A tool missing in the workers | Only the task that named it failed |
| Options and prices passed through `worker_setup` | Both reached the workers |
| A commit made between two tasks | They started from different commits, hence the pin |
| Tests that already pass, and no edit | `passed` with an empty patch, hence `changed` |

**Not checked:** a real model, real spending, the container sandbox, Windows,
Ctrl+C while workers are running, and the prototype under step, token and time
caps (it shared only calls and dollars).

## Known limits

- Dividing the work is the person's job, and a poor division will lose to one
  agent.
- A conflict is reported, not resolved.
- Under `automated`, the default, any call the policy would ask about is
  denied. `approve_rules` is the way to allow exact commands.
- A `STOP` file ends one run as `"stopped"`, and a restart does not repeat it.
  To pause a swarm, interrupt the call instead.

## Left out

| Idea | Why not now |
|---|---|
| A model that divides the work | `parts` can be a function, so an experiment can try this later without a new interface |
| Messages between agents | Adds cost and a route for untrusted text, with little evidence of benefit for coding |
| A model that resolves conflicts | It would write code no part's tests cover |
| Racing several agents on one task | It needs a rule for choosing a winner without the hidden tests |
| More than four workers | The core refuses it |

## Rule change

CONTRIBUTING.md bars multi-agent orchestration from the core and the document
layer, and that stays. Its list of what the agent layer may do does not
mention it. Add there:

> - Several runs on work a person divided, each in its own sandbox, under one
>   budget that no model may change. No run starts another, and no model
>   passes messages between runs or merges their patches.

If a later study lets a model divide the work, that needs its own proposal.

## Documentation changes

| File | Change |
|---|---|
| `CONTRIBUTING.md` | The rule above |
| `AGENTS.md` | Under Safety: a swarm has one required budget, and an arm holds its parts to one configuration's caps |
| `NEWS.md` | One entry under the development version, saying the benefit is not measured |
| `README.md` | The descriptions of the `agent` and `experiments` guides |
| `NOTES-primitives.md` | A row per function, naming its test file |
| `_pkgdown.yml` | The three functions in the reference |
| `vignettes/agent.Rmd` | New section "Several tasks at once" before "Comparing settings": a swarm, reading its table, combining, retrying |
| `vignettes/experiments.Rmd` | New section "A swarm as an arm" after "An arm that edits its harness for each task": parts, the shared caps, reading `swarm_*` |
| `vignettes/agent-safety.Rmd` | "Caps and denials": the swarm budget. "Unattended runs": what reaches the workers |
| `vignettes/agent-internals.Rmd` | A row for `agent-swarm.R` in "Where each part is in the code" |
| `vignettes/automate.Rmd` | A row for combining patches; merging a branch stays with a person |
| `vignettes/compose.Rmd` | "harnessr has no multi-agent orchestration" becomes a statement about chains, with a pointer to `vignette("agent")` |
| `vignettes/articles.Rmd` | The descriptions of the agent and experiments guides |
| `vignettes/articles/map.csv` | A row for `ag_swarm` and one for `ag_swarm_arm` |
| Help of `ag_experiment_runner()` | That it takes the arm, and the `swarm_*` fields |
| Help of `hr_experiment_preview()` | Name the arm beside `ag_edits_arm()` |
| Help of `ag_run()` | See also `ag_swarm()` |
| `man/` | Rebuilt with roxygen2 7.3.2 |

No change is needed in `CONTRACT.md` (no module contract changes), the
diagrams (the loop does not change), the settings guides (no new setting) or
`migrate.Rmd` (no existing behaviour changes).

Every guide example must run offline. `test-map.R` and the reference and
NOTES-primitives tests will fail until their files are updated.

## Work

Two pull requests, the testable part first:

1. **The arm.** `R/agent-swarm.R` with the internal combine step and
   `ag_swarm_arm()`, the branch in `ag_experiment_runner()`, the shared cap
   code, the rule change, and their documentation.
2. **The tool.** `ag_swarm()` and `ag_swarm_combine()`, and theirs.

Tests, all offline, in `tests/testthat/test-agent-swarm.R`: every row of the
tables above, each refusal, every cap shared across parts, no hidden test
text in a part's requests, a worker that dies, a part whose output holds a
credential, and unchanged hashes and records for existing arms. The container
job gets one combine test. The API and layer records are then rerun.

## Measuring it

Both functions are opt-in, and no guide recommends them until a study
supports it. The study compares one agent, its rerun and a swarm on tasks
that each hold two to four pieces of work, at equal caps. Tag tasks whose
parts share files, so `hr_findings()` reports them apart. Use
`hr_experiment_pilot()` to size it. It needs a real model and a budget a
person approves.

## Evidence

The evidence supports testing this, not promising it.

- Anthropic reports a multi-agent research system 90.2% better than one agent
  on its internal research evaluation, at about 15 times the tokens of a
  chat. It adds that "most coding tasks involve fewer truly parallelizable
  tasks than research" [1].
- CooperBench gives two coding agents compatible features in overlapping
  code. Success was about 25%, roughly half that of one agent doing both.
  Messages reduced conflicts without significantly improving success [2].
- A comparison at matched token budgets found results from +80.8% on
  decomposable financial reasoning to -70.0% on sequential planning [3].

Source 1 was read directly. **Sources 2 and 3 were read only as search
summaries**, because arxiv.org was not reachable. Check their figures before
citing them elsewhere.

## Decisions needed

1. **The rule change**, which is the maintainer's call.
2. **The name.** `ag_swarm` is easy to find and suggests agents that
   cooperate. This draft keeps it and says in the first sentence of each help
   page that they work independently.
3. **The order.** This draft builds the arm first, so the idea can be measured
   before it is offered as a tool.

## Sources

1. Anthropic, "How we built our multi-agent research system", 2025.
   <https://www.anthropic.com/engineering/multi-agent-research-system>
2. "CooperBench: Why Coding Agents Cannot be Your Teammates Yet", 2026.
   <https://arxiv.org/abs/2601.13295>
3. Kim and others, "Towards a Science of Scaling Agent Systems", 2025.
   <https://arxiv.org/abs/2512.08296>
