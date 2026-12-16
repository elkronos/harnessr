# Coding agent: runs from task to patch

The coding-agent layer runs a coding task from start to finish: it makes
a fresh copy of a repository, lets a model read and change it through
tools, checks every tool call against a policy, runs the tests when the
model says it is done, and sends failures back for repair. A run ends in
one of eight states, with the change as a patch and a folder that
records what happened. Your repository is only read.

The diagram shows one turn of the loop and where a run can end. Each
part has a section below.

![ag_run() repeats seven steps until the run reaches one of its eight
terminal states. 1, the STOP file and the caps: a STOP file ends the run
as stopped, and hr_governor_tick() checks every cap, ending it as
budget. 2, context: hr_context_apply() compacts the history past the
trigger share of the context budget and restates the constraints; close
to a cap the model is told once to wrap up. 3, request: hr_call() sends
the messages and the tools; a failed model call ends the run as error, a
cap the request meets as budget. 4, the reply asks for tool calls:
ag_policy_check() allows or denies each, allowed calls run, the built-in
tools in the sandbox, changes to protected paths are put back, and the
loop returns to step 1; repeated or bad calls end the run as guard, too
many denials as denied. 5, the reply asks for none: the model is done; a
task with no tests ends as submitted, as does a model told to ask
questions that asked; otherwise the gate runs. 6, the gate: the tests
the model may see run, and while repair rounds remain a failure goes
back to the model; with no hidden tests they decide passed or failed. 7,
hidden tests, when the task has them, run once, their output never
reaches the model, and they decide passed or failed. A test run out of
memory ends the run as error. The run returns an
ag_result.](../reference/figures/agent-loop.svg)

The layer is built on the core and uses only its exported functions.
Other layers and packages can add read-only tools to it through the core
(see “Tools and the policy”). Its functions start with `ag_`. Everything
in this guide runs offline: the model is a scripted client that plays
back replies you write, so you can see each part work without an API
key. The last section says what a run with a real model needs.

``` r

library(harnessr)
```

## A repository and a task

A run starts from a commit of a git repository. Here is a small one: a
function `f()` that should add one, and a test that says so.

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
repo <- make_repo(list(
  "R/a.R" = "f <- function(x) x + 0",
  "tests/testthat/helper-load.R" =
    "for (f in list.files('../../R', full.names = TRUE)) source(f)",
  "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))"))
```

[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
says what to do and how to check it. `test = "testthat"` runs
`testthat::test_dir("tests/testthat")` in the copy; you can also give
any command as a character vector.

``` r

task <- ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one")
task
#> <ag_task> add-one at /tmp/RtmpCSaAic/toy-36051b12ece0 (HEAD)
#>   test: testthat
#>   prompt: Make f() add one to its argument.
```

## A run

A real model decides which tools to call. Here a scripted client plays
the part: it views the file, edits it, then replies with no tool call,
which means it thinks it is done.

``` r

call <- function(id, name, ...) {
  list(id = id, name = name, arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
}
model <- hr_script_client(list(
  list(reply = "", tool_calls = list(call("c1", "view", path = "R/a.R"))),
  list(reply = "", tool_calls = list(call("c2", "edit", path = "R/a.R",
                                          old_text = "x + 0", new_text = "x + 1"))),
  "I changed f() to add one."))
```

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
runs the task under a run configuration
([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)).
The `"automated"` profile is the one for runs nobody watches: nobody is
asked to approve a call, and its safety settings can only be made
stricter. The caps (100 steps, 120 calls, 3 US dollars, 1800 seconds and
2 million tokens) are on under every profile.
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
covers the profiles and settings.

``` r

run_dir <- tempfile("run-")
res <- ag_run(task, model, hr_config("automated"), model = "mock-model", run_dir = run_dir)
res
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   3 steps, 3 model calls, 0.00 US dollars spent
#>   test rounds: passed
#>   patch: 7 lines
#>   folder: /tmp/RtmpCSaAic/run-36051f679250
cat(res$patch)
#> diff --git a/R/a.R b/R/a.R
#> index a2a3ff6..93a350e 100644
#> --- a/R/a.R
#> +++ b/R/a.R
#> @@ -1 +1 @@
#> -f <- function(x) x + 0
#> +f <- function(x) x + 1
```

The run passed: after the model finished, the tests ran in the copy and
passed. The patch is the change against the commit the run started from.
Nothing was written to `repo`; with `safety.apply_patch = TRUE` (not
allowed in the `"automated"` profile) the patch of a run that ends
`"passed"` is applied to your working tree, and no other status applies
one.

## The run folder

Every run writes one folder:

``` r

list.files(run_dir)
#> [1] "checkpoint.rds" "config.rds"     "patch.diff"     "report.html"   
#> [5] "result.json"    "run.json"       "spent_usd.txt"  "spill"         
#> [9] "trace.json"
```

`run.json` holds the task, the hash of the configuration and what the
run ran with; `config.rds` the configuration itself; `checkpoint.rds`
the state after the latest step; `trace.json` every request and event;
`spill/` the full output of tool calls too long to show the model whole;
`spent_usd.txt` the running spend; `patch.diff` the change;
`result.json` the terminal state and the numbers; and `report.html` a
page for reading the run.
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
reads a folder back, and
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
rebuilds its page.

``` r

str(jsonlite::fromJSON(file.path(run_dir, "result.json"))[c("status", "stop_reason", "steps")])
#> List of 3
#>  $ status     : chr "passed"
#>  $ stop_reason: chr "tests_pass"
#>  $ steps      : int 3
```

## Diagnosing runs

A pass rate says how often runs passed, not why the others did not.
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
reads the trace of each run under a folder, one run or many at any
depth, and changes nothing. It returns a row per run (steps, cost,
tokens, time on the model, on tools and on test runs, tool errors,
denials, test runs that could not run the tests, compactions and lost
prompt caches), a row per problem with its step, tool and the first line
of what the run was told, and a few findings in words:

``` r

d <- ag_diagnose(run_dir)
d
#> <ag_diagnosis> 1 run(s), 0 issue(s)
#>   status: passed 1
#> - Of 1 second(s) in all, 0% went waiting on the model, 0% on tools (0% on test runs).
d$runs[, c("status", "steps", "tool_calls", "tool_errors", "tests_unrun")]
#>   status steps tool_calls tool_errors tests_unrun
#> 1 passed     3          2           0           0
```

For one run, `hr_trace_html(trace, timeline = TRUE)` draws its steps
from left to right: a bar for each request, taller for more tokens, a
row of marks for the tool calls, compactions, guards and repair rounds,
and the cost so far.

Read over many runs, the findings point at faults no single run shows: a
test command that never found its tests, a path the tools kept refusing,
a rule that denied useful work, or compactions that keep throwing away
the prompt cache. `d$issues` lists each one, so
`table(d$issues$kind, d$issues$what)` shows which kinds come up most. A
text that holds a credential’s value is withheld.

## Tools and the policy

The model is offered six tools: `bash` (a shell command in the copy),
`search`, `view`, `edit` (replace text that occurs exactly once),
`create` (a new file) and `run_tests`. The `tools.catalog` setting
`"bash_only"` offers `bash` alone. With `tools.test_filter` on,
`run_tests` takes an optional `filter`, a regular expression for the
test files to run, and the system prompt suggests running only the tests
that cover a change.

Without a filter, `run_tests` runs the task’s test command; for a task
with hidden tests it runs the visible tests instead, since the hidden
ones are not in the workspace until the end. The file tools take paths
relative to the root, or an absolute path that names the workspace, such
as `/work/R/a.R` inside the container. With `tools.view_unchanged` on
(it is off by default), `view` asked again for the same lines of a file
that has not changed answers in one line, and shows the lines if asked
once more.

Another layer or package can add a tool with `hr_register("tool", ...)`.
A run offers it only when `tools.extra` names it, and only if it is
read-only.
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
refuses a `tools.extra` name that no layer registered, so register the
tool before you build the configuration. Such a tool gets the
workspace’s `root`, a `path()` function and the timeout, nothing else of
the run; it returns its text, or a list with `text` and `ok = FALSE`. A
run stops with an error if the tool changes the workspace, and
`run.json` keeps each extra tool’s name and version.

To hand the agent a function of your own,
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
registers it as such a tool. Its arguments and their defaults become the
tool’s arguments, its code’s hash its version, and what it returns the
text the model reads; an argument named `.ctx` receives the workspace.
The function runs in your R session, so the agent can call it but never
edit it:

``` r

count_lines <- function(path, .ctx) {
  sprintf("%s has %d lines.", path, length(readLines(.ctx$path(path))))
}
ag_tool("count_lines", count_lines, "Count the lines of a file in the repository.")
cfg <- hr_config("automated", tools.extra = "count_lines")
```

A tool never stops the run with an error: bad arguments, a path outside
the copy or a failed command come back to the model as text that says
what to fix.

Before a call runs it passes the policy,
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
whose rules are checked in order. A run may not change its tests or the
files that say how it is graded, push, reach the network, or run
commands that cannot be undone:

``` r

pol <- ag_policy()
ag_policy_check(pol, list(name = "bash", arguments = '{"command": "git push"}'))$rule
#> [1] "irreversible"
ag_policy_check(pol, list(name = "edit",
  arguments = '{"path": "tests/testthat/test-a.R", "old_text": "2", "new_text": "1"}'))$rule
#> [1] "protected_path"
```

A denied call is not run; the model is told which rule denied it, and
after five denials the run stops. After every allowed call the run also
puts back any change under the protected paths, such as one made by R
code the rules cannot read, and counts it as a denial.
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
covers every rule, the check after each call, the sandboxes, how
credentials are kept out, and auditing runs.

## The test gate and repair rounds

The tests run once the model finishes. If they fail, the failures go
back to the model and the loop goes on, up to `repair.rounds` (3) more
times. If the rounds run out, the run ends `"failed"` and the best
attempt, the one with the fewest failures, is put back.

``` r

stubborn <- hr_script_client(list(
  list(reply = "", tool_calls = list(call("e1", "edit", path = "R/a.R",
                                          old_text = "x + 0", new_text = "x + 3"))),
  "Done.", "Still done."))
failed <- ag_run(task, stubborn, hr_config("automated", repair.rounds = 1),
                 model = "mock-model", run_dir = tempfile("run-"))
failed$status
#> [1] "failed"
vapply(failed$rounds, function(r) r$detail, "")
#> [1] "1 failed, 0 passed." "1 failed, 0 passed."
```

## Guards and caps

The loop watches for a model that is stuck. The same call three times in
a row gets one warning, and three more in a row stop the run
(`"guard"`); three malformed calls in a row stop it too. A reply cut off
at the output limit is continued; one cut off before anything in it
could be kept, such as a tool call too large for the cap, is asked again
with a larger cap, up to the model’s limit, and then the model is asked
to take smaller steps. `guards.max_continuations` (2) bounds how many
times in a row, and `guards.continue_truncated = FALSE` turns both off:
a cut text reply is taken as the final reply, and a cut request that
kept nothing ends the run as `"error"`. A model that finishes without
changing anything is asked once whether it meant to. Near its budget the
model is told to finish.

The governor counts every step, so whichever cap comes first stops the
run cleanly, as `"budget"`. “Caps” in
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
says how to switch one off on purpose and how a run records it.

``` r

searching <- hr_script_client(lapply(1:10, function(i) {
  list(reply = "", tool_calls = list(call(paste0("s", i), "search", pattern = paste0("x", i))))
}))
capped <- ag_run(task, searching, hr_config("automated", budget.max_steps = 3),
                 model = "mock-model", run_dir = tempfile("run-"))
capped[c("status", "stop_reason", "steps")]
#> $status
#> [1] "budget"
#> 
#> $stop_reason
#> [1] "steps"
#> 
#> $steps
#> [1] 3
```

The eight terminal states are `"passed"`, `"failed"`, `"submitted"` (the
task has no tests), `"budget"`, `"guard"`, `"denied"`, `"stopped"` and
`"error"`. Each writes its folder and its report.

## Stopping, resuming and replaying

To stop a run, write a file named `STOP` into its folder; the run stops
before its next step, as `"stopped"`.
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
starts it again from its checkpoint, with what is left of its caps. It
refuses a configuration other than the one the run started with.

``` r

writeLines("stop", file.path(run_dir, "STOP"))
res <- ag_resume(run_dir, model)
```

[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
runs a recorded run again with no model: the replies come from the
trace, the tools that change files run again, and the result says
whether the replay ended with the same patch.

``` r

ag_replay(run_dir)$same_patch
#> [1] TRUE
```

## Running with a real model

A run with a real model needs two things, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses to start without them (an error of class `ag_unsafe`):

- A dollar cap, `budget.max_usd`, which is 3 US dollars unless you
  switch it off and pass `allow_uncapped = TRUE`.
- The container sandbox. The copy sandbox used above runs commands on
  your machine with your credentials hidden, but it cannot stop network
  use or reads outside the copy, so it runs offline clients only. The
  container needs Docker, or colima on a Mac (`colima start`), and an
  image built once with
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md).

“Sandboxes” in
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
says what each sandbox isolates and how to size the container’s memory
with
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md).

The client must hand tool calls back unrun, so the policy and the
sandbox see them: use `hr_client(api = "messages")` for Claude, or
`hr_client(api = "chat")` for an OpenAI-compatible endpoint. Every step
resends the whole conversation, and Anthropic caches it only on its own
Messages API, which `api = "messages"` speaks; cached input costs a
tenth of the full price or less. An
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
runs tools itself and is refused for tool calls.

``` r

ag_sandbox_image()
client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
res <- ag_run(task, client, hr_config("automated"),
              model = "claude-sonnet-5-5", sandbox = "container")
```

The conversation is planned for at most `context.max_tokens` (240,000)
tokens, or the model’s window less its reply if that is smaller, and
never fewer than 4,000: past the trigger share of it (0.7, so about
168,000 tokens), old tool output is cleared. With no `model` and no
`model.actor`, the window and the reply limit are those of the client’s
own model. A window of a million tokens would otherwise never reach its
trigger, and every step would resend everything.

## Comparing settings

One run says little: a model can pass a task on one try and fail it on
the next. To learn whether a setting helps, run several arms on the same
tasks and seeds with
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
and
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
and compare each arm with a reference and a rerun of the reference with
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md).
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
does this for a grid of settings on your model and writes what it found
as proposals; it changes nothing.

``` r

ref <- ag_reference_config()
arms <- list(reference = ref, reference_rerun = ref,
             `repair-0` = hr_config("automated", repair.rounds = 0))
runner <- ag_experiment_runner(client, model = "claude-sonnet-5-5", sandbox = "container")
set <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
ex <- hr_experiment(arms, ag_task_set_tasks(set), runner, "runs/repair",
                    seeds = 1:5, max_usd = 20, reruns = "reference_rerun")
hr_experiment_report(ex, "reference", rerun = "reference_rerun")
```

[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
covers experiments, task sets mined from a package’s history,
calibration, and the path from a finding to a change: a proposal
registered before it is tested, a gate on held-out tasks, and a person’s
sign-off.
