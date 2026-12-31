# Experiments, calibration and proposals

One run says little about a setting: a model can pass a task on one try
and fail it on the next. To learn whether a change helps, you run arms
on the same tasks and seeds, compare each with a reference and with a
rerun of the reference, and read the difference against how far results
move with no change at all. When a finding suggests a change, you
propose it, test it on held-out tasks and sign it off.

You can test anything this way: a prompt, a chain, a workflow or a
coding agent. Use
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
([`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md))
when each item has an answer to compare with. Use an experiment when a
run works in a folder, when a study has to go on after a stop, or when a
gate is to decide on its result.

If you do not use the coding agent, skip the part from [Coding-agent
runs as experiment runs](#agent-runner) to the end of
[Calibration](#calibrate), and [Draft patches](#draft-patches).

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
in its folder. It knows nothing of prompts or agents: a runner takes
`(arm, task, seed, run_dir)` and returns a list with at least `correct`.

### A runner for any arm

This runner takes everything that has a function `run(item, ctx)`: an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
an
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
or an
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md).
It gives the run a trace of its own, scores the output against the
task’s label and reads the cost from the trace:

``` r

any_arm_runner <- function(client) {
  force(client)
  function(arm, task, seed, run_dir) {
    trace <- hr_trace()
    ctx <- list(client = client, trace = trace, params = arm$params, draw_index = seed,
                call = function(messages, ...) {
                  hr_call(client, messages, ..., trace = trace, draw_index = seed)
                })
    out <- arm$run(task$text, ctx)
    list(status = "ok", correct = identical(out, task$label),
         spent_usd = sum(hr_trace_cost(trace)$usd),
         # A column of our own: does the answer have a form we can use?
         looked_ok = out %in% c("fault", "routine"))
  }
}
```

Change it to fit your work:

- A chain or a workflow needs only `client` and `trace` in `ctx`. An
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  that calls `ctx$call()` or reads `ctx$params` needs the other three.
  [`?hr_arm`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  lists the rest of what
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  puts in `ctx`; add what your arm uses.
- `draw_index = seed` makes each seed a request of its own, so a
  response cache does not answer the second seed with the reply to the
  first.
- Replace [`identical()`](https://rdrr.io/r/base/identical.html) with
  your own check, such as a test that runs on the files in `run_dir`.
- Every further value in the list becomes a column of the results.

The arms here are two prompts that sort the notes of a workshop, and the
reference once more as its own rerun:

``` r

hr_register_model("mock-sorter", context_window = 128000, max_output = 4096,
                  input_usd = 2, output_usd = 8)   # made-up prices
notes <- c("Belt on line 2 slipped twice and stopped the oven.",
           "Changed the oil in the mixer, as planned.",
           "The freezer door does not close.",
           "Cleaned the filters on line 1.",
           "Smoke from the motor of the slicer.",
           "Checked the scales against the test weight.",
           "The label printer skips every third label.",
           "Sharpened the blades of the slicer.",
           "Water under the dishwasher again.",
           "Replaced the lamp in the cold store, as planned.",
           "The alarm of the oven will not switch off.",
           "Tightened the belt on line 2.")
tasks <- stats::setNames(
  Map(function(text, label) list(text = text, label = label),
      notes, rep(c("fault", "routine"), 6)),
  paste0("t", 1:12))

sort_with <- function(name, prompt) {
  hr_arm(name, function(item, ctx) {
    ctx$call(paste0(ctx$params$prompt, "\n\nNote: ", item), model = "mock-sorter")$text
  }, params = list(prompt = prompt))
}
long <- sort_with("long", paste(
  "You sort the notes that people write in a workshop.",
  "A note is a fault when something does not work, does damage or stops the work.",
  "A note is routine when it reports work that was planned and is done.",
  "If a note fits both, call it a fault.",
  "Answer with one word and nothing else: fault or routine."))
short <- sort_with("short", "Is this note a fault or routine? Answer with one word.")
arms <- list(reference = long, reference_rerun = long, cheaper = short)
```

The names in `arms` and `tasks` may hold only letters, digits, `.`, `_`
and `-`. The arms of an
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
have names such as `sort:prompt=short`, which are refused, so give the
sweep `name =` with one name per row.

The stand-in sorts most notes right, some wrong, and now and then
answers with something else. It does not read the prompt, so the two
prompts differ in cost and by chance, and nothing here says which prompt
suits a real model:

``` r

sorter <- hr_mock_client(function(messages, params) {
  text <- messages[[length(messages)]]$content
  planned <- grepl("(Changed|Cleaned|Checked|Sharpened|Replaced|Tightened)", text)
  right <- if (planned) "routine" else "fault"
  hard <- grepl("belt|blades|alarm|water", text, ignore.case = TRUE)
  if (stats::runif(1) < if (hard) 0.5 else 0.8) return(right)
  sample(c(setdiff(c("fault", "routine"), right), "not sure"), 1)
})
set.seed(1)
dir <- tempfile("exp-")
ex <- hr_experiment(arms, tasks, any_arm_runner(sorter), dir, seeds = 1:5,
                    reruns = "reference_rerun")
ex
#> <hr_experiment> 180 run(s) in /tmp/RtmpgEgJJA/exp-1773a71e03672
#>   reference             60 run(s), 44 of 60 scored solved (73%), 0.0125 US dollars
#>   reference_rerun       60 run(s), 40 of 60 scored solved (67%), 0.0125 US dollars
#>   cheaper               60 run(s), 36 of 60 scored solved (60%), 0.0056 US dollars
```

### The rules the driver keeps

- **Order.** Runs go seed by seed, task by task, every arm in turn, so
  at any moment the arms have done the same work, give or take one run.
  `arm_order = "rotate"` starts each task and seed with the next arm, so
  a slow spell at the provider does not always meet the same arm first.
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
  A session with `offline_only = TRUE` in
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  keeps its workers offline too, and spending limits stricter than the
  defaults reach them.

### Resuming an experiment

After a stop or a crash, call
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
again with the same folder. It skips the runs already written and makes
the others. You can also add arms, tasks and seeds this way. A run that
ended in an error counts as finished and is not made again.

harnessr refuses to go on when something changed under the same name,
because runs from before and after the change would be compared as if
they had done the same work. The error has the class
`hr_experiment_changed`:

| What changed | How to go on |
|----|----|
| an arm | give the new version a name of its own, or use a new folder |
| a task | the same, or set `tasks_changed = "warning"` or `"ignore"` |
| the harnessr version, a session option, or what the runner says about itself, such as its model and host | use a new folder, or set `changed = "warning"` or `"allow"`; the report then notes the change |

An arm from
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
has changed when a setting has. An arm from
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
has changed when its code has, or a value that code reads. So an arm
that reads a global prompt changes when you edit the prompt. An
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
stays the same when you move its repository. A runner of your own is
checked only if it has a `details` attribute.

`experiment.json` in the folder holds the hashes that harnessr compares.
[`?hr_experiment`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
has the rules in full.

### The results as a table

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
#>               arm runs    solved     usd usd_per_solved
#> 1       reference   60 0.7333333 0.01249   0.0002838636
#> 2 reference_rerun   60 0.6666667 0.01249   0.0003122500
#> 3         cheaper   60 0.6000000 0.00565   0.0001569444
```

[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
compares each arm with the reference and labels the comparison
“detected: better”, “detected: worse”, “equivalent within margin”, “not
detected” or “descriptive only” (fewer than `min_runs` seeds). The rerun
arm measures noise: the report gives the share of task and seed pairs
whose outcome flipped between the reference and its rerun, and reads a
difference no larger than the rerun’s own difference from the reference
as noise. If you leave `rerun` out, an arm with the same hash as the
reference is read as the rerun, and a warning names it. An experiment
with no such arm warns too (both `hr_no_rerun`).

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
#>   reference_rerun     -6.7 points [-21.3,  +8.0]  MDD 28.8  not detected (rerun)
#>   cheaper            -13.3 points [-33.8,  +7.2]  MDD 29.9  not detected
#>   At 12 task(s) the smallest difference the design detects is 28.8
#>     points, above the 10-point margin, so no comparison is called
#>     equivalent: "not detected" there means the experiment is too small
#>     to tell, not that the arms are alike. 
#>   The rerun flipped 37% of task and seed pairs; a difference no larger
#>     than the rerun's (-6.7 points) is noise. 
#>   Run-to-run variance is 88% of the total, above 10%: use runs = 10. 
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
listed as “cannot tell”. The arms above are not configurations, so the
report has no such table. `acted = FALSE` skips reading the traces.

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
which no run sees. Name a column that holds the run’s own check. Here
that is `looked_ok`: a reply that is not one of the two words is thrown
away and the next run is taken:

``` r

hr_experiment_report(ex, "reference", rerun = "reference_rerun", B = 200,
                     compare_at = "usd", accept = "looked_ok")$matched
#>               arm reference unit tasks       budget runs reference_runs
#> 1 reference_rerun reference  usd    12 0.0002081667    1              1
#> 2         cheaper reference  usd    12 0.0002081667    2              1
#>      solved reference_solved    estimate      lower     upper        spent
#> 1 0.6666667        0.7333333 -0.06666667 -0.3313151 0.1979818 0.0002081667
#> 2 0.7083333        0.7333333 -0.02500000 -0.2896485 0.2396485 0.0001098333
#>   reference_spent gold_picked
#> 1    0.0002081667       FALSE
#> 2    0.0002081667       FALSE
```

Without `accept`, such an arm stops at its first right answer, so the
arm with more runs is scored on the best of them and looks better than
it is. When that changed a score, the report warns
(`hr_accept_correct`), marks the row `gold_picked` and gives it no
interval. `accept = "correct"` is the choice for a run that can see its
own result.

`outcome = "steps"` compares another logged column, `by = "family"`
breaks the result down by a field of the tasks, and `capped` says what
to do with runs a cap stopped.
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
with `contrasts` registers the comparisons a study is run for, and the
report marks those that were not. A registered comparison is read at its
registered margin unless you give another `margin`; the report then says
that the row is not the registered test.

## Coding-agent runs as experiment runs

[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
makes a runner from
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
It does not take a workflow; for one, change “A runner for any arm”
above. Each arm is an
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
ex <- hr_experiment(agent_arms, agent_tasks, runner, "runs/repair", seeds = 1:5,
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
                    agent_tasks, runner, "runs/edits", seeds = 1:5, max_usd = 20, run_usd = 3,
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
that beats one agent. You give the parts of each task, and the same
runner takes the arm beside an ordinary one. The task’s own tests judge
the merged patches, and the caps of the configuration hold for all the
agents together. “Is it better than one agent?” in
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)
has the code, the rules that keep the comparison fair and the columns to
read before the scores.

### Let a model divide the task

Give an
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)
in place of the parts, and a model divides each task or leaves it to one
agent. “Let a model divide it” in
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)
says what the planner reads and which limits stay yours.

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
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
with `replaced = "keep"` leaves it in.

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
    that setting away from the base value. They go to `proposals.json`
    in the calibration’s folder. Nothing is applied: no default and no
    configuration changes.

An arm counts as better when the report labels it “detected: better” and
its gain is larger than the difference between the two identical arms,
the reference and its rerun. When the gain is no larger than that, the
base value stays. The label of a proposal says what was found:

| Label | When | The setting |
|----|----|----|
| “detected: better” | an arm that changes this setting alone was better | changes |
| “detected: better together with … (not separable)” | only an arm that changes several settings at once was better | changes, with `separable = FALSE` |
| “better only in arms that are also better without this change: keep” | no arm changes this setting alone, and each better arm that changes it is better without this change too | stays |
| “detected: better, but no larger than the rerun’s difference: keep” | the report labels an arm better, and its gain is no larger than the rerun’s difference | stays |
| any other, such as “not varied from the base: keep” or “not compared (no runs): keep” | none of the above | stays |

The report’s labels allow for every arm of the grid (`adjust`, passed to
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
so a larger grid does not propose more often by chance.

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
#> <ag_calibration> 3 arm(s), 0 US dollars spent, in /tmp/RtmpgEgJJA/cal-1773a7fe4b7ca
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
#>               arm scored passed pass_rate     mean_usd
#> 1         cheaper     60     36 0.6000000 9.416667e-05
#> 2       reference     60     44 0.7333333 2.081667e-04
#> 3 reference_rerun     60     40 0.6666667 2.081667e-04
head(f$findings, 3)
#> [1] "Arm cheaper passed 36 of 60 scored runs (60%), at 0.0000942 US dollars a run on average."                                 
#> [2] "Under arm cheaper, 10 task(s) passed under one seed and failed under another: t1, t3, t4, t6, t7, t8, t9, t10 and 2 more."
#> [3] "Arm reference passed 44 of 60 scored runs (73%), at 0.000208 US dollars a run on average."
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

The arms and results in the rest of this section are placeholders that
show the form. `"cheaper"` is now an arm with one setting of the agent
changed, and the runs of the gate are drawn at random:

``` r

p <- hr_propose("cheaper", hr_contrast("cheaper", "reference", margin = 0.15),
                change = list(context.strategy = "clear_then_summary"),
                hypothesis = "Summaries cost less a run and pass within 15 points.",
                search_tasks = names(tasks), max_usd = 5)
p
#> <hr_proposal> cheaper: cheaper vs reference, margin 0.15, and cheaper
#>   Summaries cost less a run and pass within 15 points.
#>   registered 2026-12-31T16:35:29.959Z, at most 5 US dollars, found on 12 search task(s), which its test may not use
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

Here is one signature by a rule, from the start. The rule comes first,
then the proposal that names it, and only then the runs:

``` r

rule_15 <- hr_signoff_rule("no-worse-by-15", by = "A. Reviewer", max_margin = 0.15)
p_rule <- hr_propose("summary", hr_contrast("summary", "reference", margin = 0.15),
                     change = list(context.strategy = "clear_then_summary"),
                     hypothesis = "Summaries cost less a run and pass within 15 points.",
                     search_tasks = names(tasks), max_usd = 5, signoff_rule = rule_15)

rule_arms <- list(reference = hr_config("automated"),
                  summary = hr_config("automated", context.strategy = "clear_then_summary"))
new_tasks <- stats::setNames(lapply(1:40, function(i) list(n = i)), paste0("new", 1:40))
# A placeholder for ag_experiment_runner(): every run passes, the new arm for less.
pretend <- function(arm, task, seed, run_dir) {
  summary <- identical(arm$values$context.strategy, "clear_then_summary")
  list(status = "passed", correct = TRUE, spent_usd = if (summary) 0.01 else 0.02)
}
ex_rule <- hr_experiment(rule_arms, new_tasks, pretend, tempfile("rule-"), seeds = 1)
g_rule <- hr_gate(p_rule, ex_rule, arms = rule_arms)
g_rule
#> <hr_gate> summary: PASS
#>   new minus reference +0.000, 95% interval [-0.088, +0.088], margin 0.15; 40 task(s), 40 cluster(s)
#>   note: the difference does not vary between clusters, so the interval is an exact bound on 40 cluster(s), not a t interval
#>   note: the proposal has a sign-off rule and records no planned number of tasks, so nothing shows whether this study was gated before at another size
hr_signoff(g_rule, rule = rule_15)
#> <hr_signoff> summary, signed by the rule no-worse-by-15 at 2026-12-31T16:35:30.500Z
#>   gate 1c27c36c3cfd
```

A rule can sign only a change to a setting of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
that a profile may hold. A prompt or a chain of your own is not such a
setting, and `hr_propose(signoff_rule = )` refuses it. A person signs
those.

[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)
turns such a signature into a profile for the session, marked as a
rule’s. A rule never covers caps, safety, acceptance, code, tests or
graders. A change to a package default always needs a person, and its
NEWS entry, which names the proposal, the gate and the sign-off (see
“Changing a default” in CONTRIBUTING.md).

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
asks a model for one hypothesis and two arms. The code then works out
how many tasks the study needs and what it costs. It runs no part of the
study.

The model chooses what to test, only from the settings and values you
list, and the margin. It never chooses the size or the budget. Your
`margin` argument is used only when the model’s is not between 0 and 1.
A wide margin gives a small study with a weak claim, so read the margin
before you run a design.

The code sizes the study by the gate’s own rule, from the margin and
your measured `p_disc` (such as the rerun’s flip rate):

1.  It starts at the larger of two numbers: the closed form of
    [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
    and the tasks the gate needs when no task differs.
2.  It adds tasks until the gate’s accuracy test passes equal arms with
    probability `power` (0.8).

`size_by = "formula"` keeps the closed form alone.

The code then prices the study at `run_usd` a run, and checks it against
the held-out tasks you have and the budget you fixed. With a
`signoff_rule`, a design whose margin is wider than the rule’s
`max_margin` is not marked runnable.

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

## Next

- [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md):
  when no rule can say whether an output is right, a model grades it and
  you check the grades against people.
- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  why a run failed, and which modules did anything in it.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md):
  a part of your own to test here.
- [`vignette("automate")`](https://elkronos.github.io/harnessr/articles/automate.md):
  which steps between a result and a change a rule may take over from
  you.
