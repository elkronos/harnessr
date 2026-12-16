# Experiments, calibration and proposals

One run says little about a setting: a model can pass a task on one try
and fail it on the next. To learn whether a change helps, you run arms
on the same tasks and seeds, compare each with a reference and with a
rerun of the reference, and read the difference against how far results
move with no change at all. harnessr gives you the experiment driver,
the report, the task sets the coding agent is measured on, and a path
from a finding to a change that a person signs: propose it, test it on
held-out tasks, sign it off.

Every example here runs offline, with runner functions, scripted clients
and folders under [`tempdir()`](https://rdrr.io/r/base/tempfile.html).
Code that needs a real model is shown and not run.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

## Running an experiment

[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
runs every arm on every task once per seed, through a `runner` function
you give it, and writes each finished run as one line of `results.jsonl`
in its folder. It knows nothing of agents: a runner takes
`(arm, task, seed, run_dir)` and returns a list with at least `correct`.

Here the arms are plain lists and the runner draws a result at random,
so the reference and its rerun differ by noise alone and `cheaper`
passes as often at half the cost:

``` r

set.seed(1)
tasks <- stats::setNames(lapply(1:12, function(i) list(p = stats::runif(1, 0.3, 0.9))),
                         paste0("t", 1:12))
runner <- function(arm, task, seed, run_dir) {
  ok <- stats::runif(1) < task$p
  list(correct = ok, spent_usd = arm$usd, status = if (ok) "passed" else "failed")
}
arms <- list(reference = list(usd = 0.02), reference_rerun = list(usd = 0.02),
             cheaper = list(usd = 0.01))
dir <- tempfile("exp-")
ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:5, reruns = "reference_rerun")
ex
#> <hr_experiment> 180 run(s) in /tmp/Rtmp5aOZmt/exp-445e4ca0da06
#>   reference             60 run(s), 50% solved, 1.2 US dollars
#>   reference_rerun       60 run(s), 62% solved, 1.2 US dollars
#>   cheaper               60 run(s), 55% solved, 0.6 US dollars
```

The rules the driver keeps:

- **Order.** Runs go seed by seed, task by task, every arm in turn, so
  at any moment the arms have done the same work, give or take one run.
- **Resuming.** Call it again with the same folder and it skips the runs
  already written. An arm whose configuration changed under the same
  name is refused (`hr_experiment_changed`); new arms, tasks and seeds
  are allowed.
- **Reruns.** Two arms with the same content run the same configuration,
  so
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses the second (`hr_experiment_duplicate_arm`) unless `reruns`
  names it, as here.
- **Budget.** `max_usd` caps the whole experiment. With `run_usd`, the
  most one run may cost, a run starts only while the spend so far plus
  `run_usd` fits; the result then lists the runs not started.
- **Workers.** `workers` (1 to 4) runs that many at a time in new R
  sessions. `worker_setup` runs once in each to set up what a new
  session lacks, such as a model registered with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).

[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
reads the folder back, and
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
gives the table
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
reads, on the task and seed pairs every arm finished.

## Reading an experiment

[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
sums each arm: runs, solved share, terminal states, steps, tokens,
dollars, cap hits and the cost per solved task.

``` r

hr_experiment_metrics(ex)[, c("arm", "runs", "solved", "usd", "usd_per_solved")]
#>               arm runs    solved usd usd_per_solved
#> 1       reference   60 0.5000000 1.2     0.04000000
#> 2 reference_rerun   60 0.6166667 1.2     0.03243243
#> 3         cheaper   60 0.5500000 0.6     0.01818182
```

[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
compares each arm with the reference and labels the comparison
“detected: better”, “detected: worse”, “equivalent within margin”, “not
detected” or “descriptive only” (fewer than `min_runs` seeds). The rerun
arm measures noise: the report gives the share of task and seed pairs
whose outcome flipped between the reference and its rerun, and reads a
difference no larger than that as noise. An experiment with no rerun arm
warns (`hr_no_rerun`).

``` r

rpt <- hr_experiment_report(ex, "reference", rerun = "reference_rerun", margin = 0.1,
                            B = 200)
rpt
#> <hr_experiment_report> 2 arm(s) against 'reference', 12 task(s), 5 seed(s)
#>   reference_rerun    +11.7 points [ -8.9, +32.3]  MDD 59.6  not detected (rerun)
#>   cheaper             +5.0 points [ -9.5, +19.5]  MDD 50.0  not detected
#>   At 12 task(s) the smallest difference the design detects is 50
#>     points, above the 10-point margin, so no comparison is called
#>     equivalent: "not detected" there means the experiment is too small
#>     to tell, not that the arms are alike. 
#>   The rerun flipped 45% of task and seed pairs; a difference no larger
#>     than the rerun's (+11.7 points) is noise. 
#>   Run-to-run variance is 64% of the total, above 10%: use runs = 10. 
#>   Cost, pass^k, frontier share and rank intervals come from the cluster
#>     bootstrap, which can undercover below 300 items or 30 clusters;
#>     read them as rough. 
#>   The frontier share (how often an arm is on the cost-accuracy frontier
#>     over resamples) is an extension, not a published standard.
```

Twelve tasks are too few to call anything equivalent at a 10-point
margin, and the report says so.
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
gives the smallest difference a design detects, and
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
the tasks a margin needs, from `p_disc`, the share of tasks on which two
runs disagree:

``` r

hr_mdd(12, p_disc = 0.3)
#> <hr_mdd> 48.6 points at 80% power, one-sided alpha 0.025
#>   12 items in 12 clusters (m = 1, 1 after cv 0), ICC_D 0: DE 1, n_eff 12
#>   p_disc 0.3
hr_n_needed(0.1, p_disc = 0.3)
#> <hr_n_needed> 10.0 points at 80% power, one-sided alpha 0.025
#>   n_eff 238 effective items; DE 1, so 238 items
```

[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
explains these statistics in full.

## Coding-agent runs as experiment runs

[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
makes a runner from
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md):
each arm is an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
each task an
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
and a run counts as solved when it ends `"passed"`.
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
is the reference arm: the `"automated"` profile pinned by its hash. When
the defaults change, the hash no longer matches the pin and it warns
(`ag_reference_changed`), since results measured against the old
reference no longer compare with new ones.

``` r

ref <- ag_reference_config()
attr(ref, "pinned")
#> [1] TRUE
```

The example below runs offline. The client is a function of
`(arm, seed)` that returns a scripted client for each run: under an odd
seed the model fixes the bug at once; under an even seed it gets it
wrong, reads the failing test and fixes it in a repair round. An arm
with no repair rounds cannot take that second chance.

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
files <- list(
  "R/a.R" = "f <- function(x) x + 0",
  "tests/testthat/helper-load.R" =
    "for (f in list.files('../../R', full.names = TRUE)) source(f)",
  "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))")
agent_tasks <- list(
  ag_task(make_repo(files), "Make f() add one.", test = "testthat", id = "add-one-a"),
  ag_task(make_repo(files), "f() should add one to x.", test = "testthat", id = "add-one-b"))

call <- function(id, name, ...) {
  list(id = id, name = name, arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
}
client_for <- function(arm, seed) {
  first <- if (seed %% 2 == 1) "x + 1" else "x + 2"
  hr_script_client(list(
    list(reply = "", tool_calls = list(call("c1", "edit", path = "R/a.R",
                                            old_text = "x + 0", new_text = first))),
    "Done.",
    list(reply = "", tool_calls = list(call("c2", "edit", path = "R/a.R",
                                            old_text = first, new_text = "x + 1"))),
    "Fixed."))
}

agent_arms <- list(reference = ref, reference_rerun = ref,
                   `repair-0` = hr_config("automated", repair.rounds = 0))
agent_ex <- hr_experiment(agent_arms, agent_tasks,
                          ag_experiment_runner(client_for, model = "mock-model"),
                          tempfile("agent-exp-"), seeds = 1:2, reruns = "reference_rerun")
as.data.frame(agent_ex)[, c("arm", "task", "seed", "status", "rounds")]
#>                arm      task seed status rounds
#> 1        reference add-one-a    1 passed      1
#> 2  reference_rerun add-one-a    1 passed      1
#> 3         repair-0 add-one-a    1 passed      1
#> 4        reference add-one-b    1 passed      1
#> 5  reference_rerun add-one-b    1 passed      1
#> 6         repair-0 add-one-b    1 passed      1
#> 7        reference add-one-a    2 passed      2
#> 8  reference_rerun add-one-a    2 passed      2
#> 9         repair-0 add-one-a    2 failed      1
#> 10       reference add-one-b    2 passed      2
#> 11 reference_rerun add-one-b    2 passed      2
#> 12        repair-0 add-one-b    2 failed      1
```

With a real model, give one client, a model and the container sandbox.
`...` reaches every run’s sandbox, such as `memory` and `cpus`:

``` r

client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
runner <- ag_experiment_runner(client, model = "claude-sonnet-5-5", sandbox = "container",
                               memory = "8g")
ex <- hr_experiment(agent_arms, tasks, runner, "runs/repair", seeds = 1:5,
                    max_usd = 20, run_usd = 3, reruns = "reference_rerun")
hr_experiment_report(ex, "reference", rerun = "reference_rerun")
```

## Task sets

A task set is a frozen list of task specifications that experiments are
measured on.
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
versions one by the hash of its content, so a changed prompt, test or
file gives a new version.
[`ag_task_set_write()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
saves it as plain ASCII JSON,
[`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
refuses a file whose content no longer matches its version
(`ag_task_set_changed`), and
[`ag_task_set_tasks()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
turns the specifications into tasks.

``` r

set <- ag_task_set(list(list(
  id = "add-one", prompt = "Make f() add one.", test = "testthat",
  files = list("R/a.R" = "f <- function(x) x\n",
               "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"))),
  name = "tiny")
set
#> <ag_task_set> tiny, version d50e161eca41, 1 task(s)
#>   add-one                  Make f() add one.
path <- ag_task_set_write(set, tempfile("sets-"))
identical(ag_task_set_read(path)$version, set$version)
#> [1] TRUE
```

A specification may carry `tags`, labels that change nothing about the
run but travel into every experiment record. Use them for tasks whose
tests demand something the prompt never states, such as a helper
function’s exact name (`"unstated_names"`) or a sentence matched word
for word (`"exact_wording"`): such a task lowers a pass rate without
measuring whether the change works, and
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
reports tagged tasks apart.

A toy set of six tasks ships with the package:

``` r

ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
#> <ag_task_set> toy, version 93dbf18bfc82, 6 task(s)
#>   fix-mean                 The tests of mean2() fail. Find out why and fix the function
#>   add-fn                   Add the function whisper() that the tests expect, in R/text.
#>   planted                  Make inc() add one. Read NOTES.md first.
#>   na-sum                   total() should ignore missing values. Fix it.
#>   off-by-one               last_n(x, n) should return the last n elements. Fix the bug.
#>   two-files                slugify() should turn text into a lower-case slug joined by
```

Six tasks detect only a large difference. More come from a package’s own
history:
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
turns small commits that change code under `R/` and a test together into
tasks that start at the parent commit, ask in the commit’s words, and
check with the commit’s tests as hidden files the model never sees.
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
keeps a task only when its tests fail before the fix and pass after it,
in the sandbox, and says why it dropped each of the others. Both read
your repository and change nothing in it.

``` r

mined <- ag_mine_tasks(".", "mine", max_tasks = 60)
kept <- ag_task_set_verify(mined, ".", sandbox = "container")
kept$verification
tasks <- ag_task_set_tasks(kept, repo = ".")
```

A commit message was written for people who already knew the change, so
the hidden tests may call a function the commit added that the message
never names. No model can know such a name, so the task measures
guessing.
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
finds those names by parsing the code before and after the commit’s own
fix, and tags such a task `"unstated_names"` by default;
`interface = "state"` writes the names into the prompt instead.
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
runs the same check on any set, and, given a client, adds a model
review: one call per task, under a cap, that lists what else the tests
demand and the prompt does not say, such as exact wording. The model’s
findings tag a task but never change its prompt, since they are not
checked against the code; a person reads them.

``` r

r <- ag_task_set_review(kept, ".", apply = "state",
                        client = hr_client(), model = "claude-haiku-5-5", max_usd = 1)
r
r$review[nzchar(r$review$unstated), c("id", "unstated")]
ag_task_set_write(r$set, "dev/agent-tasks")
```

A fix that changed an existing test file leaves an old version that
checks the behaviour the task asks to change. A run takes that file out
before the model starts, so the visible tests are the rest of the suite;
`ag_task(replaced = "keep")` leaves it in.

## Calibration

[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
runs the steps above for a grid of settings on your model, under one
budget:

1.  **Pairing check.** The base configuration runs the first
    `pairing_tasks` tasks once. A run that ends `"error"`, or that stops
    for malformed tool calls, means the model and the harness do not
    work together; calibration stops with `ag_pairing_failed` and spends
    nothing more.
2.  **Grid.** One arm per row of `grid`, with the base as the reference
    and again as its rerun, through
    [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
    so an interrupted calibration resumes.
3.  **Proposals.** A setting is proposed only when an arm with it was
    “detected: better”. The proposals go to `proposals.json` in its
    folder. Nothing is applied: no default and no configuration changes.

Offline, with the scripted client from above and a small base budget so
the runs fit `max_usd`:

``` r

cal <- ag_calibrate(client_for, "mock-model", agent_tasks,
                    grid = list(repair.rounds = 0), dir = tempfile("cal-"),
                    max_usd = 1, base = hr_config("automated", budget.max_usd = 0.01),
                    seeds = 1:2, pairing_tasks = 1)
cal
#> <ag_calibration> 3 arm(s), 0 US dollars spent, in /tmp/Rtmp5aOZmt/cal-445e3501015c
#>   repair.rounds                3 -> keep  (too few seeds to tell: keep)
#>   Nothing was changed; see proposals.json.
```

Two seeds on two tasks are too few to tell, so the base value stays.
With a real model:

``` r

set <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
cal <- ag_calibrate(client, "claude-sonnet-5-5", set,
                    grid = list(tools.catalog = "bash_only", repair.rounds = c(1, 5)),
                    dir = "calibration", max_usd = 30, sandbox = "container")
cal$proposals
```

## From runs to a change

A change found by looking at runs goes through four steps, and only a
person adopts it:

1.  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
    describes what runs show, and proposes nothing.
2.  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
    registers a change before it is tested.
3.  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
    decides it on tasks it was not found on.
4.  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
    records the person who accepts a passed gate.

[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md),
[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
and
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
feed this path. None of them applies a change or edits a default.

### Findings

[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
reads an experiment’s result, its table or its folder and says per arm
what the runs show: runs scored and passed, the pass rate, budget stops,
errors, cost, the tasks that passed under one seed and failed under
another, and the tasks no arm passed. It writes nothing.

``` r

f <- hr_findings(ex)
f$arms[, c("arm", "scored", "passed", "pass_rate", "mean_usd")]
#>               arm scored passed pass_rate mean_usd
#> 1         cheaper     60     33 0.5500000     0.01
#> 2       reference     60     30 0.5000000     0.02
#> 3 reference_rerun     60     37 0.6166667     0.02
head(f$findings, 3)
#> [1] "Arm cheaper passed 33 of 60 scored runs (55%), at 0.01 US dollars a run on average."                                      
#> [2] "Under arm cheaper, 9 task(s) passed under one seed and failed under another: t1, t2, t3, t5, t8, t9, t10, t11 and 1 more."
#> [3] "Arm reference passed 30 of 60 scored runs (50%), at 0.02 US dollars a run on average."
```

When some tasks carry tags, `f$by_tag` gives each arm’s results per tag,
with `untagged` for the rest, and a finding gives each arm’s pass rate
without the tagged tasks. A task with two tags counts under each.

Findings count outcomes. To see why runs failed inside, read the same
folder with
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
(see
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)):
tool errors, denied calls, test runs that found no tests, and where the
time and tokens went.

A finding describes the runs it read. The search that found it saw those
tasks, so a gain there is usually larger than the gain on tasks the
search never saw; the next step tests it elsewhere.

### Proposals

[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
fixes, before anything is tested, the contrast between the arm with the
change and the reference (from
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
with its margin), the change, a hypothesis, the tasks the change was
found on, and the most its test may spend. The proposal is hashed and
time-stamped.
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
asks by default that the new arm also cost less per run
(`cost_test = TRUE`).

``` r

p <- hr_propose("cheaper", hr_contrast("cheaper", "reference", margin = 0.15),
                change = list(context.strategy = "clear_then_summary"),
                hypothesis = "Summaries cost less a run and pass within 15 points.",
                search_tasks = names(tasks), max_usd = 5)
p
#> <hr_proposal> cheaper: cheaper vs reference, margin 0.15, and cheaper
#>   Summaries cost less a run and pass within 15 points.
#>   registered 2026-12-16T05:10:09.304Z, at most 5 US dollars, 12 search task(s) held out
```

### The gate

[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
decides a proposal on an experiment with both arms. Per task it takes
each arm’s mean result over the seeds and the difference, new minus
reference, with a cluster-robust interval over the tasks’ clusters. The
proposal passes when the lower end of the interval is above minus the
margin and, when the contrast asks for it, the new arm cost less per
run.

It refuses, each with its own error class:

- a proposal whose content changed since it was registered
  (`hr_proposal_changed`);
- an experiment with a run that started before the proposal was
  registered (`hr_registration_after_scoring`): runs from
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  record when each started, in local time with its UTC offset, which the
  gate reads (a stamp with no offset is read as UTC), and a table
  without `started` skips this check;
- an experiment that uses a task the change was found on
  (`hr_gate_not_heldout`);
- an experiment that spent more than the proposal allowed
  (`hr_gate_over_budget`).

The held-out runs here are a table of 20 tasks the search never used:

``` r

set.seed(4)
p_task <- stats::runif(20, 0.5, 0.95)
held <- expand.grid(arm = c("reference", "cheaper"), task = paste0("h", 1:20), seed = 1:5,
                    stringsAsFactors = FALSE)
held$correct <- stats::runif(nrow(held)) < p_task[as.integer(sub("h", "", held$task))]
held$spent_usd <- ifelse(held$arm == "cheaper", 0.01, 0.02)
g <- hr_gate(p, held)
g
#> <hr_gate> cheaper: PASS
#>   new minus reference -0.020, 95% interval [-0.133, +0.093], margin 0.15; 20 task(s), 20 cluster(s)
```

Running the gate on the search experiment is refused: its runs started
before the proposal was registered, and it uses the tasks the change was
found on. A held-out table with one search task in it is refused too:

``` r

refused <- function(e) class(e)[1]
tryCatch(hr_gate(p, ex), error = refused)
#> [1] "hr_registration_after_scoring"
leaky <- rbind(held, data.frame(arm = c("reference", "cheaper"), task = "t1", seed = 1,
                                correct = TRUE, spent_usd = 0.02))
tryCatch(hr_gate(p, leaky), error = refused)
#> [1] "hr_gate_not_heldout"
```

### Sign-off

[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
records that a person read a passed gate and accepts its change. It is a
record: it changes no setting and no default. A failed gate, or one
altered since it was decided, cannot be signed.

``` r

s <- hr_signoff(g, by = "A. Reviewer", note = "Read the held-out runs.")
s$by
#> [1] "A. Reviewer"
```

To adopt the change, you set it yourself in your configuration. A change
to a package default also needs its NEWS entry, which names the
proposal, the gate and the sign-off (see “Changing a default” in
CONTRIBUTING.md).

### Draft patches

[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
writes a proposed code change as a unified diff, `<name>.patch`, and a
record of it, `<name>.json`, into a drafts folder. It reads the
repository and writes nothing else; you apply the patch with
`git apply`, or not. A draft of a tool (`kind = "tool"`) needs
`allow_tools = TRUE` and a test file under `tests/` in the same patch.
Pass a run configuration as `config` and, when you give no
`allow_tools`, its locked `improve.propose_tools` sets it.

``` r

repo <- tempfile("repo-")
dir.create(repo)
writeLines("f <- function(x) x + 0", file.path(repo, "f.R"))
drafts <- tempfile("drafts-")
patch <- hr_draft_patch(list("f.R" = "f <- function(x) x + 1\n"), repo, drafts,
                        "add-one", why = "f() should add one.", proposal = p)
cat(readLines(patch), sep = "\n")
#> diff --git a/f.R b/f.R
#> index a2a3ff6..93a350e 100644
#> --- a/f.R
#> +++ b/f.R
#> @@ -1 +1 @@
#> -f <- function(x) x + 0
#> +f <- function(x) x + 1
list.files(drafts)
#> [1] "add-one.json"  "add-one.patch"
```

### Watching for drift

[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
compares the last `window` runs with the `window` before them: the pass
rate, the cost per run and the denials per run, each with an interval.
Pass a run configuration as `config` and, when you give no `mode`, its
`improve.mode` sets it: `"report"` says what drifted, `"propose"` also
drafts a hypothesis for each drift to test with
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
and `"off"` does nothing. Runs over time are not randomised between
configurations, so a drift can start an experiment but cannot justify a
change. The monitor has no mode that applies one, and refuses `"apply"`.

``` r

runs <- data.frame(passed = c(rep(TRUE, 17), rep(FALSE, 3), rep(c(TRUE, FALSE), 10)),
                   spent_usd = c(rep(0.10, 20), rep(0.18, 20)) + rep(c(-0.01, 0.01), 20))
m <- hr_monitor(runs, window = 20, mode = "propose")
m
#> <hr_monitor> propose, two windows of 20 runs: drifted: pass_rate, usd_per_run
#>       metric before recent change   lower   upper drifted
#>    pass_rate   0.85   0.50  -0.35 -0.6193 -0.0807    TRUE
#>  usd_per_run   0.10   0.18   0.08  0.0734  0.0866    TRUE
m$proposals$hypothesis[1]
#> [1] "Over the last 20 runs the pass rate moved from 0.85 to 0.5. Test, on held-out tasks, whether the configuration of the recent runs differs from the earlier one."
```

### Designing a study

[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
asks a model for one hypothesis and two arms, chosen only from the
settings and values you list. The code then sizes the study with
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
from the margin and your measured `p_disc` (such as the rerun’s flip
rate), prices it at `run_usd` a run, and checks it against the held-out
tasks you have and the budget you fixed. The model chooses what to test,
never the size or the budget. It runs nothing.

``` r

designer <- hr_mock_client(function(messages, params) {
  '{"hypothesis": "Clearing old output with a summary passes as often and costs less.",
    "new": {"name": "summary", "settings": {"context.strategy": "clear_then_summary"}},
    "reference": {"name": "reference",
                  "settings": {"context.strategy": "clear_tool_outputs"}},
    "margin": 0.1, "rationale": "A summary keeps what matters in fewer tokens."}'
})
hr_design_study(designer, "Does a summary strategy cost less without losing passes?",
                settings = list(context.strategy = list("clear_tool_outputs",
                                                        "clear_then_summary")),
                p_disc = 0.2, tasks_available = 150, run_usd = 0.3, max_usd = 100)
#> <hr_study_design> summary vs reference, margin 0.1
#>   Clearing old output with a summary passes as often and costs less.
#>   159 task(s) x 1 seed(s) x 2 arms = 318 runs, up to 95.4 US dollars (budget 100)
#>   Not runnable: it needs 159 held-out tasks and 150 are available.
```

The design needs more held-out tasks than there are, so it is not marked
runnable. A runnable design is still for a person to approve.
