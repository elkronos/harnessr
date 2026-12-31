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

## Before you spend

[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
takes the arms, tasks and seeds of a study and says what it would cost,
with no model call and nothing written:

``` r

hr_experiment_preview(
  list(reference = hr_config("automated"),
       short = hr_config("automated", budget.max_steps = 20)),
  tasks = list(a = list(), b = list(), c = list()), seeds = 1:3)
#> <hr_experiment_preview> 18 run(s): 2 arm(s), 3 task(s), 3 seed(s)
#>   At most:   54.00 US dollars
#>   Expected:  not known
#>   Time:      not known
#>   Smallest difference it can detect: not known
#>   No pilot, so the expected cost and time are not known;
#>     hr_experiment_pilot() measures them. 
#>   The detectable difference needs a pilot or `p_disc`.
```

The worst case is every run at its cap. What to expect, and how small a
difference the study can detect, need numbers only runs give:
[`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
runs a few tasks in a folder of its own, under its own `max_usd`, and
the preview reads the result as `pilot =`.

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
  # A check of the runner's own, which misses the wrong answers of even seeds.
  list(correct = ok, spent_usd = arm$usd, status = if (ok) "passed" else "failed",
       looked_ok = ok || seed %% 2 == 0)
}
arms <- list(reference = list(usd = 0.02), reference_rerun = list(usd = 0.02),
             cheaper = list(usd = 0.01))
dir <- tempfile("exp-")
ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:5, reruns = "reference_rerun")
ex
#> <hr_experiment> 180 run(s) in /tmp/RtmpKsRKjT/exp-7fce33820f58
#>   reference             60 run(s), 30 of 60 scored solved (50%), 1.2 US dollars
#>   reference_rerun       60 run(s), 37 of 60 scored solved (62%), 1.2 US dollars
#>   cheaper               60 run(s), 33 of 60 scored solved (55%), 0.6 US dollars
```

The rules the driver keeps:

- **Order.** Runs go seed by seed, task by task, every arm in turn, so
  at any moment the arms have done the same work, give or take one run.
  `arm_order = "rotate"` starts each task and seed with the next arm, so
  a slow spell at the provider does not always meet the same arm first.
- **Resuming.** Call it again with the same folder and it skips the runs
  already written. The first call writes `experiment.json` with a hash
  of each arm and of each task (`task_hashes`). An arm whose
  configuration changed under the same name is refused
  (`hr_experiment_changed`), and so is a task whose content changed
  under the same id, since arms run before and after the change would be
  paired as if they had done the same work; `tasks_changed = "warning"`
  or `"ignore"` relaxes the task check. The file also records the
  runner’s details, such as its model and host, the harnessr version and
  the session options that are not at their defaults. If one of these
  differs when you resume, the call stops with the same class.
  `changed = "warning"` or `"allow"` goes on, and the report then notes
  the change. A runner of your own is checked only if it has a `details`
  attribute. New arms, tasks and seeds are allowed.
- **What makes an arm or a task the same.** A plain list is hashed by
  its content and an
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  by its configuration. An
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  is hashed by its code and the values that code reads, in the
  environments around it and through helper functions of yours, so an
  arm that reads a global prompt has a new hash when the prompt changes.
  A task with a `hash` field of its own is recorded under that:
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  sets one that leaves out where the repository sits, so an experiment
  resumes after the repository moved.
- **Reruns.** Two arms with the same content run the same configuration,
  so
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses the second (`hr_experiment_duplicate_arm`) unless `reruns`
  names it, as here.
- **Budget.** `max_usd` caps the whole experiment. With `run_usd`, the
  most one run may cost, a run starts only while the spend so far plus
  `run_usd` fits; the result then lists the runs not started. A run
  whose `spent_usd` is `NA`, not a finite number or negative has an
  unknown cost: the budget counts it as `run_usd`, the most it can have
  cost, and with `max_usd` and no `run_usd` the experiment stops there
  until you give `run_usd`. Resuming with another `run_usd` changes
  nothing for earlier runs of unknown cost: each counts as the `run_usd`
  of the call that made it. Without `max_usd` it counts as 0. Each case
  warns (`hr_experiment_unknown_spend`), and the result’s
  `spend_unknown` attribute counts such runs.
- **Workers.** `workers` (1 to 4) runs that many at a time in new R
  sessions. The functions and values of your workspace that the runner
  names go with it. `worker_setup` runs once in each to set up what a
  new session lacks, such as a model registered with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).
  A session with `hr_options(offline_only = TRUE)` keeps its workers
  offline too, and spending limits stricter than the defaults reach
  them.

[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
reads the folder back, and
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
gives the table
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
reads, on the task and seed pairs every arm finished.

## Reading an experiment

[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
sums each arm: runs, solved share, terminal states, steps, tokens,
dollars, cap hits and the cost per solved task. A run of unknown cost is
left out of the cost columns and counted in `usd_unknown`;
`unknown_usd = "zero"` counts it as free.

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
difference no larger than that as noise. If you leave `rerun` out, an
arm with the same hash as the reference is read as the rerun, and a
warning names it. An experiment with no such arm warns too (both
`hr_no_rerun`).

With two or more arms besides the rerun, the “detected” and “equivalent”
labels are read from a family interval that allows for every one of
those arms (`adjust = "bonferroni"`, the default), which is the level
the MDD beside them (the minimum detectable difference, the smallest one
this design can detect) is computed at.
[`print()`](https://rdrr.io/r/base/print.html) shows that interval, the
one each label was read from, and the comparisons keep it in
`lower_family` and `upper_family`. `adjust = "none"` reads each arm on
its own. The defaults of `margin` and `adjust` are provisional (“Where
defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)).
Here one arm is compared besides the rerun, so the two intervals are the
same.

``` r

rpt <- hr_experiment_report(ex, "reference", rerun = "reference_rerun", margin = 0.1,
                            B = 200)
rpt
#> <hr_experiment_report> 2 arm(s) against 'reference', 12 task(s), 5 seed(s)
#>   reference_rerun    +11.7 points [ -8.9, +32.3]  MDD 29.5  not detected (rerun)
#>   cheaper             +5.0 points [ -9.5, +19.5]  MDD 28.8  not detected
#>   At 12 task(s) the smallest difference the design detects is 28.8
#>     points, above the 10-point margin, so no comparison is called
#>     equivalent: "not detected" there means the experiment is too small
#>     to tell, not that the arms are alike. 
#>   The rerun flipped 45% of task and seed pairs; a difference no larger
#>     than the rerun's (+11.7 points) is noise. 
#>   Run-to-run variance is 77% of the total, above 10%: use runs = 10. 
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
runs disagree. When the arms mostly agree, so that a run with no
discordant task is likely, both are held to the bound the report gives
such a run (`zero_floor = FALSE` gives the closed form alone), and a
note says when fewer than 5 discordant tasks are expected, as here:

``` r

hr_mdd(12, p_disc = 0.3)
#> <hr_mdd> 48.6 points at 80% power, one-sided alpha 0.025
#>   12 items in 12 clusters (m = 1, 1 after cv 0), ICC_D 0: DE 1, n_eff 12
#>   p_disc 0.3
#>   Note: about 3.6 discordant items are expected, fewer than 5, so the normal closed form is not reliable here; check the power by simulation.
hr_n_needed(0.1, p_disc = 0.3)
#> <hr_n_needed> 10.0 points at 80% power, one-sided alpha 0.025
#>   n_eff 238 effective items; DE 1, so 238 items
```

[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
explains these statistics in full.

### Did the setting do anything?

“Not detected” can also mean that the changed setting never came into
play. When the arms are
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
configurations, the report reads the runs’ traces and says, for each
setting an arm changed, in how many runs it acted, under the arm and
under the reference (`$acted`). A setting that acted in no run of either
is “never acted”, and an arm with nothing else to show is marked so
beside its result: that comparison says nothing about the setting. Some
settings, such as a model’s effort, leave no event of their own, and are
listed as “cannot tell”. The arms above are plain lists, so the report
has no such table. `acted = FALSE` skips reading the traces.

### At equal spend

A method that makes three attempts should be held against three attempts
of the simpler one, not one. `compare_at = "usd"` or `"tokens"` adds
that comparison. On each task both arms get the same budget (what one
run of the dearer arm costs, or `at`). An arm makes as many of its
recorded runs as fit at their mean cost, and stops at the first it
accepts. Runs differ in cost, so on some tasks an arm goes over the
budget; a note says on how many.

A run should be accepted on what it could see itself. The coding agent’s
results say which runs failed only the hidden tests, so there the hidden
tests score a run and choose nothing. For a runner of your own, or one
that reads documents, `correct` is the comparison with the right answer,
which no run sees. Name a column that holds the run’s own check:

``` r

hr_experiment_report(ex, "reference", rerun = "reference_rerun", B = 200,
                     compare_at = "usd", accept = "looked_ok")$matched
#>               arm reference unit tasks budget runs reference_runs    solved
#> 1 reference_rerun reference  usd    12   0.02    1              1 0.6166667
#> 2         cheaper reference  usd    12   0.02    2              1 0.7500000
#>   reference_solved  estimate       lower     upper      spent reference_spent
#> 1              0.5 0.1166667 -0.14798180 0.3813151 0.02000000            0.02
#> 2              0.5 0.2500000 -0.01464847 0.5146485 0.01541667            0.02
#>   gold_picked
#> 1       FALSE
#> 2       FALSE
```

Without `accept`, such an arm stops at its first right answer, so the
arm with more runs is scored on the best of them and looks better than
it is. When that changed a score, the report warns
(`hr_accept_correct`), marks the row `gold_picked` and gives it no
interval. `accept = "correct"` is the choice for a run that can see its
own result.

`outcome = "steps"` compares another logged column, `by = "family"`
breaks the result down by a field of the tasks, and `capped` says what
to do with runs a cap stopped. `hr_experiment(contrasts = )` registers
the comparisons a study is run for, and the report marks those that were
not. A registered comparison is read at its registered margin unless you
give another `margin`; the report then says that the row is not the
registered test.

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
as.data.frame(agent_ex)[, c("arm", "task", "seed", "status", "rounds", "failure_kind")]
#>                arm      task seed status rounds         failure_kind
#> 1        reference add-one-a    1 passed      1                 <NA>
#> 2  reference_rerun add-one-a    1 passed      1                 <NA>
#> 3         repair-0 add-one-a    1 passed      1                 <NA>
#> 4        reference add-one-b    1 passed      1                 <NA>
#> 5  reference_rerun add-one-b    1 passed      1                 <NA>
#> 6         repair-0 add-one-b    1 passed      1                 <NA>
#> 7        reference add-one-a    2 passed      2                 <NA>
#> 8  reference_rerun add-one-a    2 passed      2                 <NA>
#> 9         repair-0 add-one-a    2 failed      1 tests_failed:visible
#> 10       reference add-one-b    2 passed      2                 <NA>
#> 11 reference_rerun add-one-b    2 passed      2                 <NA>
#> 12        repair-0 add-one-b    2 failed      1 tests_failed:visible
```

`status` says how a run ended and `failure_kind` says why it did not
pass; it is `NA` for a run that passed. “Why a run did not pass” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
lists the kinds.

With a real model, give one client, a model and the container sandbox.
`...` reaches every run’s sandbox, such as `memory` and `cpus`. Register
the model’s prices first: harnessr ships none, and a run under a dollar
cap is refused (`ag_unsafe`) for a model with no price, since the cap
cannot hold what cannot be priced.

``` r

# Illustrative prices, in US dollars per million tokens: use your provider's.
hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
runner <- ag_experiment_runner(client, model = "claude-sonnet-5-5", sandbox = "container",
                               memory = "8g")
ex <- hr_experiment(agent_arms, tasks, runner, "runs/repair", seeds = 1:5,
                    max_usd = 20, run_usd = 3, reruns = "reference_rerun")
hr_experiment_report(ex, "reference", rerun = "reference_rerun")
```

## An arm that edits its harness for each task

[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md)
makes an arm that adjusts what the agent is told to each task, to
measure whether that is worth its cost. It runs the task, asks a model
for two edits (one on how to work, one on what this kind of task needs),
tries each on its own, and answers with a run that combines those the
runs support. Whether it helps has not been measured here.

``` r

edited <- ag_edits_arm(ref)
edited
#> <ag_edits_arm> automated profile, edited for each task by the model that runs it
#>   the whole arm is held to 3 US dollars and 120 calls a task
```

The same runner takes it beside an ordinary arm:

``` r

ex <- hr_experiment(list(reference = ref, reference_rerun = ref, edited = ag_edits_arm(ref)),
                    tasks, runner, "runs/edits", seeds = 1:5, max_usd = 20, run_usd = 3,
                    reruns = "reference_rerun")
```

An edit is text for the prompt or for a reference note. One that names
any other setting is refused, so no edit reaches a safety setting, a cap
or the tests. The editor reads what the agent did and the visible tests;
it is not told how the hidden tests went. The caps of the configuration
hold for all the arm’s runs and the editor’s requests together, so at
most it spends what the plain arm may. `edits.json` in the run folder
says what each edit was and why it was kept or dropped.

## A swarm as an arm

[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md)
makes an arm in which several agents share a task, to measure whether
that beats one agent. You divide the task into parts. Each part goes to
a separate agent that starts from the same commit, and the agents do not
talk to each other. Their patches are merged, and the task’s own tests
judge the result. Whether this helps has not been measured here.

Give the parts by task id. A part is a prompt, or a prompt with a test
of its own:

``` r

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
that takes the task and returns its parts. The rest is as for any arm:

``` r

ex <- hr_experiment(list(one = ref, one_rerun = ref, swarm = ag_swarm_arm(ref, parts)),
                    tasks, runner, "runs/swarm", seeds = 1:5, max_usd = 60, run_usd = 3,
                    reruns = "one_rerun")
hr_experiment_report(ex, "one", rerun = "one_rerun")
```

Three rules keep the comparison fair:

- The caps of the configuration hold for the whole swarm. Each part gets
  an equal share of what is left, and what it does not use passes on.
- A part never sees the hidden tests, and a part without a test of its
  own is not given the task’s: that can fail until the other parts are
  done.
- The task’s tests alone decide the score. A part that failed, or whose
  patch conflicts with an earlier one, is left out and recorded.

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

### Let a model divide the task

A model can decide instead of you. Give an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
as the parts, with the most agents a task may have:

``` r

planned <- ag_swarm_arm(ref, ag_swarm_planner(max_agents = 4))
planned
#> <ag_swarm_arm> automated profile, divided by the model that runs the task among up to 4 agents
#>   the whole arm is held to 3 US dollars and 120 calls a task
```

For each task the planner makes one request. It reads the task and the
names of the files, then chooses one agent or several, and says what
each does. Each agent is told its own part, what the others do and the
whole task.

You keep the limits. The planner’s request and all the agents share the
caps of the configuration. A plan with more agents than you allow, or
one that cannot be read, is refused, and one agent does the whole task.
The planner cannot give an agent a test, a tool, a setting or a budget.

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
takes the same planner for work of your own: see “Several tasks at once”
in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
To see whether the model divides tasks well, compare three arms: one
agent, your own parts, and the planner’s.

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
in the sandbox, and says why it dropped each of the others. A task whose
test run takes longer than a run allows (`run_timeout`, 300 seconds by
default, the reference `tools.timeout_s`) is dropped too, since no run
could pass it. Both read your repository and change nothing in it.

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
checked against the code; a person reads them. Hidden tests too long for
the model’s window are cut, and `tests_cut` marks those rows: a review
of cut tests that found nothing is not a clean review.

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
    so an interrupted calibration resumes; `tasks_changed` is passed on
    to it.
3.  **Proposals.** One per setting, resting only on arms that change
    that setting away from the base value. A setting is proposed as
    “detected: better” when an arm that changes it alone was “detected:
    better” and its estimate is larger than the size of the rerun’s
    difference from the reference. The label allows for every arm of the
    grid (`adjust`, passed to
    [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
    so a larger grid does not propose more often by chance. An arm
    detected better whose estimate is no larger than the rerun’s
    difference is noise by the report’s own reading: the base value is
    kept, with the label “detected: better, but no larger than the
    rerun’s difference: keep”. When only an arm that changes several
    settings at once was better, each is proposed as “detected: better
    together with … (not separable)”, with `separable = FALSE`, unless
    the same arm without that setting’s change was better too. Otherwise
    the base value is kept, and the label says why, including “not
    varied from the base” and “not compared (no runs)”. The proposals go
    to `proposals.json` in its folder. Nothing is applied: no default
    and no configuration changes.

The numbers of a proposal are those of one arm, and `lower` and `upper`
are the family interval. `selected_from` counts the compared arms that
change the setting: above 1, a proposed change rests on the best of
several arms, its estimate is optimistic, and
[`print()`](https://rdrr.io/r/base/print.html) says so. Intervals need
`min_runs` seeds, 3 by default, as many as the default `seeds`; a
calibration with fewer warns (`ag_too_few_seeds`) before any run, since
every comparison will be “descriptive only” and every value kept.

Offline, with the scripted client from above and a small base budget so
the runs fit `max_usd`:

``` r

cal <- ag_calibrate(client_for, "mock-model", agent_tasks,
                    grid = list(repair.rounds = 0), dir = tempfile("cal-"),
                    max_usd = 1, base = hr_config("automated", budget.max_usd = 0.01),
                    seeds = 1:2, pairing_tasks = 1)
#> Warning in ag_calibrate(client_for, "mock-model", agent_tasks, grid =
#> list(repair.rounds = 0), : 2 seed(s) are fewer than `min_runs` = 3: every
#> comparison will be descriptive only, so this calibration can estimate but
#> cannot propose a change. Give 3 seeds or more, or lower `min_runs`.
cal
#> <ag_calibration> 3 arm(s), 0 US dollars spent, in /tmp/RtmpKsRKjT/cal-7fce216acf5
#>   repair.rounds                3 -> keep  (too few seeds to tell: keep)
#>   Nothing was changed; see proposals.json.
```

Two seeds are fewer than `min_runs`, so the calibration warns, as shown,
and the base value stays: it can estimate but not propose. When no arm
is detected better, read `cap_hit` and `failure_kind` of the runs in the
calibration’s folder before you widen the grid: a base budget that is
too small shows as `cap:max_usd` in every arm. With a real model:

``` r

set <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
cal <- ag_calibrate(client, "claude-sonnet-5-5", set,
                    grid = list(tools.catalog = "bash_only", repair.rounds = c(1, 5)),
                    dir = "calibration", max_usd = 30, sandbox = "container")
cal$proposals
```

## From runs to a change

A change found by looking at runs goes through four steps, and a person
adopts it, or a rule that person registered beforehand:

1.  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
    describes what runs show, and proposes nothing.
2.  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
    registers a change before it is tested.
3.  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
    decides it on tasks it was not found on.
4.  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
    records who accepts a passed gate.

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

Findings count outcomes. For why coding-agent runs failed, look in three
places, cheapest first:

1.  The `failure_kind` column of
    [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) on
    the experiment, which `f$failures` counts per arm. It separates
    visible-test failures, failures on hidden tests only, runs that
    never ran a test, and cap or guard stops. “Why a run did not pass”
    in
    [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
    lists the kinds.
2.  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
    on the experiment’s folder: tool errors, denied calls, test runs
    that found no tests, and where the time and tokens went.
3.  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
    on the same folder: leaked credentials and followed canaries (see
    [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)).

``` r

hr_findings(agent_ex)$failures
#>        arm         failure_kind Freq
#> 1 repair-0 tests_failed:visible    2
```

`f$failures` is empty for `ex`, whose runner returns no `failure_kind`.
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
reads one run in full: its timeline, its cost and what each module did.
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
covers the HTML report of a run and saved traces.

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
#>   registered 2026-12-31T06:36:33.020Z, at most 5 US dollars, 12 search task(s) held out
```

### The gate

[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
decides a proposal on an experiment with both arms. Per task it takes
each arm’s mean result over the seeds both arms were scored on, and the
difference, new minus reference, with an interval that allows for
related tasks. A cluster is a group of tasks that are alike, such as
tasks from one repository; a task with no cluster given is a cluster of
its own. The proposal passes when the lower end of the interval is above
minus the margin and, when the contrast asks for it, the new arm cost
less per run.

It refuses, each with its own error class:

- a proposal whose content changed since it was registered
  (`hr_proposal_changed`);
- an experiment with a run that started before the proposal was
  registered (`hr_registration_after_scoring`): runs from
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  record when each started, in local time with its UTC offset, which the
  gate reads (a stamp with no offset is read as UTC, and a number as
  seconds since 1970). A stamp with no fraction of a second says only
  which second the run started in, so it is compared with the second of
  registration, and a run started in that same second is accepted;
- runs whose `started` is present but cannot be read
  (`hr_gate_started_unreadable`), since the check cannot be made on
  them;
- an experiment that uses a task the change was found on
  (`hr_gate_not_heldout`);
- an experiment that spent more than the proposal allowed
  (`hr_gate_over_budget`);
- a table that gives an arm, task and seed twice
  (`hr_gate_duplicate_runs`) or puts one task in two clusters
  (`hr_gate_cluster_conflict`).

Runs with no start time, or a table without a `started` column, cannot
be checked against the registration. The gate still decides, and says
what it could not check: `registration_checked` is `FALSE`,
`runs_unstamped` counts the runs,
[`print()`](https://rdrr.io/r/base/print.html) shows a note, and
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries `registration_checked` into the signature.

A run whose `spent_usd` is missing, not a number or negative does not
say what it cost: the gate still decides and notes it, with
`budget_checked` `FALSE` and the count in `spend_unknown`.
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries `budget_checked` into the signature. The gate fails a contrast
with `cost_test = TRUE` when either arm has such a run, since the arms’
costs cannot then be compared. A `spent_usd` of `Inf` is refused as over
budget.

The arms are compared on the same work, so by default the gate fails,
still giving its estimate, when a run of either arm has no score
(`unscored = "fail"`) or ended in an error or a budget stop
(`errors = "fail"`). Given an
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
result or its folder, a run the experiment was meant to make and never
started counts as unscored. `"drop"` for either argument decides on the
task and seed pairs that are left. `capped` treats runs a cap stopped
apart from errors: `"as_scored"` keeps their score, `"drop"` leaves them
out and `"wrong"` counts them as failed. The result counts what was left
out (`runs_unscored`, `runs_errored`, `runs_not_started`,
`pairs_dropped`, `tasks_dropped`), and `coverage_checked` says whether
every run of both arms was made, scored and used;
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
carries it into the signature.

A few clusters cannot support a narrow interval, so the half-width of
the t interval is never less than an exact bound that depends only on
the confidence level and the number of clusters C,
`1 - ((1 - conf) / 2)^(1 / C)` (`min_width = "exact"`, the default).
When the difference between the arms does not vary between clusters, as
when both pass every task, a t interval has no width and the gate uses
that exact bound instead. At the default 95%, a result whose estimate is
not above zero therefore needs 36 clusters for a margin of 0.10 and 72
for a margin of 0.05. `min_width = "none"` keeps the plain t interval
and notes when the floor would have been wider. The result’s `interval`
says which was used: `"t"`, `"t, widened"` or `"exact"`.

Decide a proposal once, at a number of tasks you fixed beforehand.
Adding tasks to the same experiment and gating it again until it passes
gives a worse arm more chances. The gate cannot see earlier looks, so
set `max_usd` to the cost of the one study you plan. A proposal from
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
records its planned size: at any other size the gate adds a note and a
sign-off rule refuses. After a fail, register a new proposal and test it
on new tasks.

Read a narrow pass with care when the reference passes nearly every task
and almost every difference is a loss. The interval is then too narrow,
and an arm worse by exactly the margin can pass 5% to 9% of the time
instead of 2.5%.
[`?hr_gate`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
gives the measured rates.

The held-out runs here are a table of 30 tasks the search never used:

``` r

set.seed(4)
p_task <- stats::runif(30, 0.5, 0.95)
held <- expand.grid(arm = c("reference", "cheaper"), task = paste0("h", 1:30), seed = 1:5,
                    stringsAsFactors = FALSE)
held$correct <- stats::runif(nrow(held)) < p_task[as.integer(sub("h", "", held$task))]
held$spent_usd <- ifelse(held$arm == "cheaper", 0.01, 0.02)
g <- hr_gate(p, held)
g
#> <hr_gate> cheaper: PASS
#>   new minus reference -0.020, 95% interval [-0.136, +0.096], margin 0.15; 30 task(s), 30 cluster(s)
#>   note: the t interval is narrower than the exact bound for no variation on 30 cluster(s), so its half-width is that bound, 0.1157
#>   note: 300 of 300 run(s) carry no start time, so the gate could not check that they were made after the proposal was registered
g$interval
#> [1] "t, widened"
```

The gate passes. The first note says the t interval was narrower than
the exact bound for 30 clusters and was widened to it. With 20 tasks
that bound is 0.168, wider than the margin of 0.15, so a table that
small passes only when the new arm scores better than the reference. The
second note is there because this hand-built table has no `started`
column.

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
altered since it was decided, cannot be signed. `by` is a person’s name.
If a rule or a model decided, say so with
[`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md);
the signature keeps which in `decided_by`
([`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md)).

``` r

s <- hr_signoff(g, by = "A. Reviewer", note = "Read the held-out runs.")
s$by
#> [1] "A. Reviewer"
s$registration_checked
#> [1] FALSE
```

To adopt the change, you set it yourself in your configuration.

A person can also decide beforehand when a gate may be signed without
them.
[`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md)
states it, and `hr_propose(signoff_rule = )` registers it with the
proposal, before any run. `hr_signoff(rule = )` then signs only if the
gate checked everything: tasks the change was not found on, when each
run started, what each cost, that every run was made and scored, that
the arms differ by the proposed change alone, that no cap was off or
stopped a run, and that the study has its planned size when the proposal
records one. Give the gate the experiment and its `arms` so that it can.
A rule that does not hold lists each reason, and you can still read the
gate and sign it yourself.

``` r

rule <- hr_signoff_rule("no-worse-by-10", by = "A. Reviewer", max_margin = 0.1)
rule
#> <hr_signoff_rule> no-worse-by-10, set by A. Reviewer
#>   margin up to 0.1, 30 or more clusters, confidence 0.95 or more
# This gate was not registered with a rule, so none may sign it.
tryCatch(hr_signoff(g, rule = rule), error = function(e) class(e)[1])
#> [1] "hr_signoff_rule_failed"
```

`hr_register_profile("name", signoff)` turns such a signature into a
profile for the session, marked as a rule’s. A rule never covers caps,
safety, acceptance, code, tests or graders. A change to a package
default always needs a person, and its NEWS entry, which names the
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
and `"off"` does nothing. The outcome column, `passed` or `correct`,
must be logical, 0 and 1, or the text `TRUE` and `FALSE`; other text or
a partial score is refused. Runs over time are not randomised between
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
settings and values you list. The code then sizes the study by the
gate’s own rule, from the margin and your measured `p_disc` (such as the
rerun’s flip rate): it starts at the larger of the closed form of
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
and the tasks the gate needs when no task differs, and adds tasks until
the gate’s accuracy test passes equal arms with probability `power`
(0.8). `size_by = "formula"` keeps the closed form alone. It prices the
study at `run_usd` a run, and checks it against the held-out tasks you
have and the budget you fixed. The model chooses what to test, never the
size or the budget. It runs nothing.

By default the registered comparison also needs the new arm to cost less
than the reference, which `power` does not cover. Give
`cost_test = FALSE` when the goal is accuracy alone: the comparison
cannot be changed once there are results.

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
#>   Size set by the closed form of hr_n_needed(); the gate passes equal arms 80% of the time
#>   Not runnable: it needs 159 held-out tasks and 150 are available.
```

The design needs more held-out tasks than there are, so it is not marked
runnable. Given `base`, an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
a runnable design also carries `$spec`: its proposal, registered, and
the arguments of
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md).
Add your tasks, a runner and a folder to run it, inside the `max_usd`
you set.
