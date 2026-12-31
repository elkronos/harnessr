# Coding agent: runs from task to patch

The coding-agent layer runs a coding task from start to finish: it makes
a fresh copy of a repository, lets a model read and change it through
tools, checks every tool call against a policy, runs the tests when the
model says it is done, and sends failures back for repair. A run ends in
one of eight states, with the change as a patch and a folder that
records what happened. Your repository is only read.

The diagram shows one turn of the loop and where a run can end. To see
why each stage works as it does, read
[`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md).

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
key. “Running with a real model” below says what a run with a real model
needs.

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
`testthat::test_dir("tests/testthat")` in the copy. That does not load
your package: the toy repository loads its code in `helper-load.R`. For
a package, give the command that loads it first, as a character vector:

``` r

ag_task("~/my-package", "Make f() add one to its argument.",
        test = c("Rscript", "-e", "testthat::test_local('.')"), id = "add-one")
```

Any other command works too. By default harnessr reads the summary line
that testthat prints. For a command that prints none, such as
`make test`, add `test_parse = "exit"`, and exit code 0 is a pass.

A run with a real model runs the tests in a container with no network,
so the image must hold what they need: testthat, pkgload (`test_local()`
loads the package with it) and each package yours imports. The image
from
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
holds testthat, which brings pkgload, and also withr, digest, httr and
jsonlite. For more packages, build an image of your own on top of it and
name it in `safety.sandbox_image`.

``` r

task <- ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one")
task
#> <ag_task> add-one at /tmp/RtmpsLFCfy/toy-1570428160e34 (HEAD)
#>   test: testthat
#>   prompt: Make f() add one to its argument.
```

## A run

A real model decides which tools to call. Here a scripted client plays
the part: it views the file, edits it, then replies with no tool call,
which means it is done.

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

You can check the settings before you start. Both built-in tool sets let
the model run shell commands that can read and change files. When you
want an answer and no change, use an
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)
with read-only `tools` in place of a run (“Use agents as steps” in
[`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md)).

``` r

settings <- hr_config("automated")
before <- ag_run_preview(task, settings, model = "mock-model")
print(before)
#> Actor mock-model from model, effort omitted. Provider unchecked.
#> Initial output setting 16384 tokens.
#> Shell commands can read and change files. This run cannot be read-only.
#> The actor may receive the task, code, instructions, tool output and visible test results.
#> Sandbox setting auto. Isolation and repository revision unchecked.
#> Automatic patch application is off.
#> Configured budget of 3 US dollars and 120 calls. Total cost unknown.
#> Nothing started or approved.
before$tools
#> [1] "bash"      "search"    "view"      "edit"      "create"    "run_tests"
```

The preview reads the task and configuration in memory. It leaves the
repository revision, provider and sandbox unchecked. A session can block
the model or refuse a request whose output exceeds a limit. The preview
gives no permission to run.

``` r

run_dir <- tempfile("run-")
res <- ag_run(task, model, settings, model = "mock-model", run_dir = run_dir)
res
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   3 steps, 3 model calls, 0.00 US dollars spent
#>   test rounds: passed
#>   patch: 7 lines
#>   folder: /tmp/RtmpsLFCfy/run-15704639b124c
cat(res$patch)
#> diff --git a/R/a.R b/R/a.R
#> index a2a3ff6..93a350e 100644
#> --- a/R/a.R
#> +++ b/R/a.R
#> @@ -1 +1 @@
#> -f <- function(x) x + 0
#> +f <- function(x) x + 1
```

Check `res$status` before using the patch. In this example the tests
passed in the copy. If you omit the test command, a run can end
`"submitted"` without running a test. For a failed run, open
`file.path(run_dir, "report.html")` and inspect the test rounds before
retrying.

### Take the change, or leave it

Nothing in `repo` has changed. Read the patch first, then apply it in
your own checkout and commit it as you would any edit:

``` bash
cd ~/my-package
git apply --check ~/runs/first/patch.diff   # says whether it fits, changes nothing
git apply ~/runs/first/patch.diff
```

To discard the change, leave `patch.diff` where it is.

`ag_run(deliver = "branch")` hands the change over as a branch instead.
When the run ends `"passed"`, a new branch named `harnessr/<run id>` in
`repo` holds one commit with the patch, made on the commit the run
started from. Your checkout and current branch stay as they were, no
hook or filter of the repository runs, and nothing is pushed.
`res$delivered` names the branch and the commit. Look at the branch,
then take it with `git merge`. The patch file is written as always.

The patch shows changes since the starting commit. It also holds the new
text files a `.gitignore` covers, which git would leave out
(`safety.ignored_files`, `"include"` by default, with `"flag"` and
`"fail"` as the other choices); those it leaves out all the same, such
as binary files, are listed in the result as `ignored_files`.

With `safety.apply_patch = TRUE` (not allowed in the `"automated"`
profile),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
itself applies the patch of a run that ends `"passed"` to your working
tree. No other status applies one.

## The run folder

Every run writes one folder:

``` r

list.files(run_dir)
#>  [1] "checkpoint.rds"  "config.rds"      "patch.diff"      "report.html"    
#>  [5] "result.json"     "run.json"        "spent_usd.txt"   "spill"          
#>  [9] "trace.json"      "trace.json.step"
```

| File | What it holds |
|----|----|
| `run.json` | the task, the hash of the configuration and what the run ran with |
| `config.rds` | the configuration itself |
| `checkpoint.rds` | the state after the latest step |
| `trace.json` | every request and event. It is written with the checkpoint, so a run that is killed leaves its trace; `loop.trace_save` says how often |
| `trace.json.step` | the step that `trace.json` reaches |
| `spill/` | the full output of tool calls too long to show the model whole |
| `spent_usd.txt` | the spend so far, in US dollars |
| `patch.diff` | the change |
| `result.json` | how the run ended, and its numbers |
| `report.html` | a page for reading the run |

[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
reads a folder back as the object
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
returned. The next section says how to read what is in it.

``` r

str(jsonlite::fromJSON(file.path(run_dir, "result.json"))[c("status", "stop_reason", "steps")])
#> List of 3
#>  $ status     : chr "passed"
#>  $ stop_reason: chr "tests_pass"
#>  $ steps      : int 3
```

## What a run did

A run leaves four things to read, from the shortest to the fullest. All
of them read the record; none calls a model.

1.  The result, `res`, which
    [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
    reads back from the run folder: how the run ended and why.
2.  `report.html` in the run folder: one page for a person.
3.  `hr_decisions(res$trace)`: who chose what, as a data frame.
4.  `hr_trace_html(res$trace, timeline = TRUE)`: a page with the run
    drawn step by step.

For many runs at once there is
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
and for one run in detail
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md);
both are under “Why a run did not pass” below.
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
walks through all of this on one run, with what it cost and what each
module changed.

The result says how the run ended, in which state and for what reason,
and how much it used:

``` r

res[c("status", "stop_reason", "failure_kind", "steps", "calls", "denials", "spent_usd")]
#> $status
#> [1] "passed"
#> 
#> $stop_reason
#> [1] "tests_pass"
#> 
#> $failure_kind
#> [1] NA
#> 
#> $steps
#> [1] 3
#> 
#> $calls
#> [1] 3
#> 
#> $denials
#> [1] 0
#> 
#> $spent_usd
#> [1] 0
```

`res$failure_kind` says why a run did not pass, and is `NA` here; the
kinds are listed under “Why a run did not pass” below.

`report.html` holds the state and what it means, a table of the run’s
numbers, the test rounds, the settings that differ from the reference
configuration, the decisions, the context at the end, any assumptions or
questions the model listed, the final message and the patch. Below that
comes the trace: cost, every request, and the typed events (run setup,
tool calls, policy decisions, guards, checkpoints and repair rounds).

The page masks key-shaped strings, such as an API key the model read and
repeated, and says how many it masked; `patch.diff` and `result.json` in
the folder are not masked.
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
builds the page again, at another path if you give one. “A report of a
run” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
covers the trace part and its options.

[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
lists each choice on the trace with its reason and who made it. Every
run starts with one row for each of its main settings (the model, the
loop, the tools, the context strategy, the verifier, the repair rounds,
the sandbox and the caps), from the default, the profile, the
configuration or an argument. The rows after that are the choices made
while it ran: a test round’s outcome, a cap that stopped it, a best
attempt that was kept.

``` r

dec <- hr_decisions(res$trace)
dec[dec$actor == "user" | dec$point != "setup", c("step", "point", "choice", "reason", "actor")]
#>    step            point                   choice            reason   actor
#> 1     1            setup model.actor = mock-model from the argument    user
#> 20   29 guard: test_gate                   passed         1 passed. harness
```

The report has no timeline.
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
with `timeline = TRUE` writes a separate page that draws the steps from
left to right: a bar for each request, taller for more tokens, a row of
marks for the tool calls, compactions, guards and repair rounds, and the
cost so far. It returns the path of the page.

``` r

page <- hr_trace_html(res$trace, tempfile(fileext = ".html"), timeline = TRUE)
file.exists(page)
#> [1] TRUE
```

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

Another layer or package can add a tool with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
under the kind `"tool"`. A run offers it only when `tools.extra` names
it, and only if it is read-only.
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
refuses a `tools.extra` name that no layer registered, so register the
tool before you build the configuration. Such a tool gets the
workspace’s `root`, a `path()` function and the timeout, nothing else of
the run; it returns its text, or a list with `text` and `ok = FALSE`. A
run stops with an error if the tool changes the workspace, and
`run.json` keeps each extra tool’s name and version.

To hand the agent a function of your own, register it with
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
and name it in `tools.extra`. The function runs in your R session, so
the agent can call it but never edit it. “A read-only tool for the
coding agent” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
shows one.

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
attempt is put back. The best attempt has the most passed expectations,
then the fewest failed. On a tie the later one wins.

Three settings change this:

- `repair.rounds` is the number of rounds after the first test run.
- `repair.keep_best = FALSE` leaves the last attempt in place. The
  default is `TRUE`.
- `repair.best_by = "fails"` restores the earlier rule: the fewest
  failed alone, and the earliest on a tie. The default is `"passed"`.

On a task with hidden tests, the task’s own visible tests rank the
attempts, and the hidden tests judge the best one. Keeping the best
attempt is recorded as a decision, so
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
and the report show it.

In the run below both attempts fail the same test. The last one is the
best, nothing is put back, and the decisions hold only the two test
runs.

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
failed$failure_kind
#> [1] "tests_failed:visible"
dec <- hr_decisions(failed$trace)
dec[dec$point != "setup", c("step", "point", "choice", "reason")]
#>    step            point choice              reason
#> 20   25 guard: test_gate failed 1 failed, 0 passed.
#> 21   30 guard: test_gate failed 1 failed, 0 passed.
```

### Starting a repair over

By default a repair round goes on in the same conversation, from the
changes already made. `repair.strategy = "fresh"` starts it over: the
workspace goes back to the commit the run began from, and a new
conversation opens with the task and a brief that holds the visible
failures, the files the last attempt changed and the rounds so far. The
rounds, the caps and the best attempt count across all of them, and
hidden test output is never in the brief.

Studies disagree on which is better, and seem to depend on the model and
on how close the first attempt was. The two have not been compared here,
so measure on your own tasks before you switch.

### When to stop retrying

By default (`repair.policy = "fixed"`) a run that keeps failing uses all
its `repair.rounds`, and no rule ends them early. If that suits you,
skip this section. Read it when runs repeat a repair that changes
nothing and you want to stop paying for the repeats.

Start with `repair.policy = "observe"` to record what the rule would do.
This leaves the prompts and retry decisions alone. Compare the
`guard: repair_progress` rows in
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
for `result$trace` with the attempts you would have kept. To let the
rule act, use adaptive mode.

``` r

adaptive <- hr_config("automated", repair.policy = "adaptive",
                      repair.rounds = 3L, repair.proposals = TRUE)
```

At the first handoff to tests the model can include a line such as
`Repair plan: routine passes`. The choices are `routine` or `complex`
and `passes` or `failures`. The chosen count guides feedback. The
harness measures both counts itself. It ignores malformed or competing
proposals. Leave `repair.proposals` off to use only task size and test
results.

One repeat means two consecutive runs of the same patch with the same
pass and fail counts and the same recorded failures. An initial single
failure on a small task sets the limit to one repeat. A routine forecast
can do the same if the task has no size. Otherwise the limit is two. To
choose the limit yourself, set `repair.patience` to 1 through 5. No
choice adds rounds. At the last allowed attempt the normal gate decides.

A different patch resets the repeat count. So do missing failure
details, skips and warnings. A worse count on a changed patch with the
same total can prompt a change of approach. A count alone cannot end
repairs early. An early stop can miss a later fix, even on an unchanged
patch. Compare outcomes before relying on it. For tasks without hidden
tests, the stop reason is `repair_unchanged` and the usual
`repair.keep_best` setting applies.

### Hidden tests

A task can carry tests the model never sees. `ag_task(hidden = )` takes
a named list of file contents, each name a path inside the repository.
The files are written into the copy only while the gate runs, and their
output is never sent to the model. Repair rounds use the visible tests.
Once those pass or repairs end, the hidden tests run once and decide
`"passed"` or `"failed"`.

Here the visible test checks one value and the hidden one checks two.
The scripted model makes `f()` return 2 whatever it is given, which is
enough for the test it can see:

``` r

held <- ag_task(repo, "Make f() add one to its argument.", test = "testthat", id = "add-one-held",
  hidden = list("tests/testthat/test-hidden.R" =
    "test_that('f adds one to each', expect_equal(f(c(1, 2)), c(2, 3)))"))
shortcut <- hr_script_client(list(
  list(reply = "", tool_calls = list(call("h1", "edit", path = "R/a.R",
                                          old_text = "x + 0", new_text = "2"))),
  "Done."))
hid <- ag_run(held, shortcut, hr_config("automated"), model = "mock-model",
              run_dir = tempfile("run-"))
hid[c("status", "stop_reason", "failure_kind")]
#> $status
#> [1] "failed"
#> 
#> $stop_reason
#> [1] "hidden_tests"
#> 
#> $failure_kind
#> [1] "tests_failed:hidden_only"
```

A hidden file may replace a test file the repository already has. That
file is taken out of the copy before the model starts, unless the task
says `replaced = "keep"`, and is put back after the gate, so the patch
holds only the model’s changes.
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
covers tasks mined from a package’s history, which use hidden tests this
way.

Two more settings bear on hidden tests, and both are off by default.
`verifier.baseline = TRUE` runs the deciding tests once on the untouched
copy before the model starts; hidden tests that already pass mark the
task invalid, and the run ends `"error"` with the failure kind
`task_invalid`.

`safety.new_tests = TRUE` lets the model add test files of its own. Only
`"laptop"` takes it: `"automated"` and `"scale"` refuse it. The files
are not in the patch, and with hidden tests they never decide the
result. Without hidden tests they run in the visible rounds, which
decide the run, so a wrong test the model wrote can fail a right change
(“The policy” in
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)).

### A verifier of your own

The tests always decide first. A verifier you register can look at what
they passed: a style check, a size limit, a model that reads the patch.

``` r

hr_register("verifier", "small_patch", function(candidate, ctx) {
  added <- sum(grepl("^[+][^+]", strsplit(candidate$patch, "\n")[[1]]))
  if (added <= 50) hr_verdict("passed") else hr_verdict("failed", "over 50 added lines")
})
hr_config("automated", verifier.extra = "small_patch")$values$verifier.extra
#> [1] "small_patch"
```

`candidate` holds the task’s words (`task`) and the change as a diff
(`patch`). For `verifier.kind` it also holds the test result (`tests`),
and for `verifier.extra` how the run ended (`status`). `ctx` holds the
run’s `client`, `model` and `trace`.

Named in `verifier.extra`, it only advises: its verdict is in
`result$verdicts` and marked “advice only” in the print. Named in
`verifier.kind`, it can also turn a pass down, and the run goes on to a
repair round. In neither place does it turn failed tests into a pass,
and a model may set neither. When the best attempt is put back, one that
passed its tests ranks above one that failed them, also when the
verifier turned it down or stopped with an error.

## Guards and caps

The loop watches for a model that is stuck or nearly out of room:

- **The same call again.** Three times in a row gets a warning, once in
  a run. After that warning, three identical calls in a row, of that
  call or of another, stop the run (`"guard"`).
  `guards.repeat_threshold` (3) sets both counts.
- **Malformed calls.** Three in a row stop the run too.
- **A reply cut off at the output limit.** The model is asked to
  continue it. When nothing in it could be kept, such as a tool call too
  large for the cap, the model is asked again with a larger cap, up to
  its limit, and then to take smaller steps.
  `guards.max_continuations` (2) bounds how many times in a row.
- **No change at all.** A model that finishes without changing anything
  is asked once whether it meant to (`guards.empty_patch`, on by
  default).
- **A cap is near.** At `guards.near_budget_fraction` (0.9) of any cap
  the model is told, once, to finish now.

`guards.continue_truncated = FALSE` stops asking after a cut-off reply.
A cut text reply is then taken as the final reply, and a cut request
that kept nothing ends the run as `"error"`.

The one request after the warning about a cap may use the reserve, a
part of a cap held back for a closing request (“A reserve for the
closing request” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)).
The trace records the warning as a guard event named `near_budget`, and
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
says in `near_budget` whether it fired.

The governor, the object that counts a run against its caps, counts
every step, so whichever cap comes first stops the run cleanly, as
`"budget"`. “Caps” in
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
task has no tests, or the model was told to stop with its questions and
did), `"budget"`, `"guard"`, `"denied"`, `"stopped"` and `"error"`. Each
writes its folder and its report, except that a run whose output carried
a credential’s value (stop reason `"secret_in_output"`) writes no
report. For a run that did not pass, `failure_kind` says why:

``` r

capped$failure_kind
#> [1] "cap:max_steps"
```

## Why a run did not pass

The status says how a run ended. The failure kind, `res$failure_kind`,
says why, finely enough to group runs by it. It is `NA` for a run that
ended `"passed"` or `"submitted"`, and it is also in `result.json`. It
is worked out from the result and the events on the trace, so it needs
nothing the run did not record.

| Failure kind | What it means |
|----|----|
| `no_patch` | The run ended `"failed"` with no change to the code. |
| `tests_failed:visible` | The tests the model could run still failed at the end. |
| `tests_failed:hidden_only` | The visible tests passed; the hidden tests failed. |
| `tests_failed:never_ran` | The hidden tests failed, and no visible test ran before the end by any route: no `run_tests` call, no test command through `bash`, no visible gate round. |
| `tests_failed:bash_only` | The hidden tests failed; the model ran tests only as commands through `bash`, never with `run_tests`, and no visible gate round ran. |
| `tests_failed` | The tests failed, and none of the kinds above applies. |
| `cap:<limit>` | A cap stopped the run, such as `cap:max_usd` or `cap:max_steps`. |
| `guard:<name>` | A guard stopped the run, such as `guard:repeat`. |
| `verifier` | The tests passed, and the verifier that `verifier.kind` names turned the change down. |
| `ignored_files` | The tests passed with a new file that a `.gitignore` keeps out of the patch, and `safety.ignored_files` is `"fail"`. |
| `denied` | Too many tool calls were denied by the policy. |
| `stopped` | The `STOP` file, or an interrupt, stopped the run. |
| `model_error` | A model call failed. |
| `oom` | The test run ran out of memory. |
| `secret` | The output carried a credential’s value and was withheld. |
| `task_invalid` | The task’s hidden tests already passed before the run. |
| `other` | Anything else: a harness error, or a status not listed here. |

The three kinds that name hidden tests separate failures that look
alike. `tests_failed:hidden_only` is a change that satisfied every test
the model could see and still was not right. `tests_failed:never_ran` is
a model that finished without checking its work at all, and
`tests_failed:bash_only` one that checked it only with its own commands,
which is what to expect under `tools.catalog = "bash_only"`. “The test
gate and repair rounds” above shows a `tests_failed:visible` run and a
`tests_failed:hidden_only` one.

### A folder of runs

A pass rate says how often runs passed, not why the others did not.
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
reads the trace of each run under a folder, one run or many at any
depth, and changes nothing. It returns a row per run (steps, cost,
tokens, time on the model, on tools and on test runs, tool errors,
denials, test runs that could not run the tests, compactions and lost
prompt caches), a row per problem with its step, tool and the first line
of what the run was told, and a few findings in words. Here it reads the
first run of this guide:

``` r

d <- ag_diagnose(run_dir)
d
#> <ag_diagnosis> 1 run(s), 0 issue(s)
#>   status: passed 1
#> - Of 1 second(s) in all, 0% went waiting on the model, 8% on tools (0% on test runs the model asked for) and 92% elsewhere (1 of the harness's own test runs, which these traces do not time, setup and the harness).
d$runs[, c("status", "steps", "tool_calls", "tool_errors", "tests_unrun")]
#>   status steps tool_calls tool_errors tests_unrun
#> 1 passed     3          2           0           0
```

Read over many runs, the findings point at faults no single run shows: a
test command that never found its tests, a path the tools kept refusing,
a rule that denied useful work, or compactions that keep throwing away
the prompt cache. `d$issues` lists each one, so
`table(d$issues$kind, d$issues$what)` shows which kinds come up most. A
text that holds a credential’s value is withheld.

Three more tables say what the parts of the harness did in each run:

``` r

d$modules[d$modules$fires > 0, c("kind", "name", "fires", "first_step", "last_step")]
#>    kind      name fires first_step last_step
#> 11 tool      edit     1         26        26
#> 19 tool      view     1         22        22
#> 20 loop react_min     6         21        31
d$fill[, c("requests", "max_tokens", "fill_max", "share_over_half")]
#>   requests max_tokens    fill_max share_over_half
#> 1        3     240000 0.006654167               0
d$duplicate_share[, c("results", "tokens", "duplicate_tokens", "duplicate_share")]
#>   results tokens duplicate_tokens duplicate_share
#> 1       2     28                0               0
```

`d$modules` is
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
for each run: one row per module that has a card, with how often it
fired and at which steps. It shows a context strategy that never fired,
or a tool the model never called. A module with no fires is in the table
with `fires` 0. “Module cards” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
says what a card holds, and a printed configuration lists the modules it
switches on (see
[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)).
`d$fill` says how close the prompts came to `context.max_tokens`:
`fill_max` is the largest share one request filled, and
`share_over_half` the share of requests past half. `d$duplicate_share`
says how much of the tool output repeated an earlier result word for
word, which is what `tools.view_unchanged` saves.

### One run in detail

[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
reads one run’s trace and reports where it went wrong: compactions,
repeated tool results and calls, the largest turns, whether the
near-budget guard fired, streaks of failures, and three surprises.

``` r

m <- ag_trace_mine(res$trace)
names(m)
#> [1] "compactions"       "recall_need"       "duplicates"       
#> [4] "repeated_steps"    "largest_turn"      "near_budget"      
#> [7] "failure_streaks"   "has_visible_tests" "surprises"
m$duplicates
#>   tools results duplicates tokens duplicate_tokens share
#> 1  view       1          0     18                0     0
#> 2 other       1          0     10                0     0
m$surprises
#> [1] kind   step   detail
#> <0 rows> (or 0-length row.names)
```

The first run was short and clean: no tool result repeated an earlier
one, and there are no surprises. A longer run can fill these:

- `m$failure_streaks` lists two or more failed tool calls in a row. It
  counts `run_tests` calls and excludes tests from the repair loop.
- `m$surprises` has three kinds. `regression` is a visible repair round
  that passed fewer tests than an earlier one. `repeat_failure` is the
  same call failing twice in a row. `claimed_success` is a final reply
  that claims success when the last visible test result did not pass.
  Only test results the model was shown are read, never hidden ones.
- `m$recall_need` counts the tool results a compaction cut whose file
  paths or identifiers came up again later. It is an upper bound: a name
  mentioned again is not proof that the cut text was needed.

[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
writes what a fresh start would need to know as Markdown: the task, its
constraints, the files changed so far, the last visible test result,
what was tried and the open questions. It is not
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
which goes on from the checkpoint with the whole conversation.

``` r

cat(ag_restart_brief_from_trace(res$trace), sep = "\n")
#> ## Task
#> 
#> Make f() add one to its argument.
#> 
#> ## Constraints
#> 
#> None stated.
#> 
#> ## Files changed so far
#> 
#> - R/a.R
#> 
#> ## Last visible test result
#> 
#> No test output is available.
#> 
#> ## What was tried
#> 
#> - Round 1: passed (0 visible tests failed).
#> 
#> ## Open questions
#> 
#> None.
```

## Assumptions, questions and stated confidence

Two settings ask the model to say more about its own work. Both are off
by default, and switching either on changes the requests.

`oversight.on_underspecified` says what the model is told to do with a
task that leaves things open. `"none"`, the default, adds nothing.
`"proceed_with_assumptions"` asks it to list its assumptions when it
finishes. `"stop_with_questions"` asks it to stop with its questions
instead of guessing; a run whose model does so ends `"submitted"` with
the stop reason `"questions"`. The result and the report carry either
list.

``` r

asking <- hr_script_client(list(
  "I changed nothing yet.\n\nQuestions:\n- Should f() accept character input?"))
asked <- ag_run(task, asking,
                hr_config("automated", oversight.on_underspecified = "stop_with_questions"),
                model = "mock-model", run_dir = tempfile("run-"))
asked[c("status", "stop_reason", "questions")]
#> $status
#> [1] "submitted"
#> 
#> $stop_reason
#> [1] "questions"
#> 
#> $questions
#> [1] "Should f() accept character input?"
```

`oversight.self_confidence = TRUE` asks the model to end its final
message with a line such as `Confidence: 4/5`, how likely it thinks its
change is to pass the tests. The run stores it as `self_confidence`, a
share of 1, in the result and `result.json`, and as the signal
`ag.self_confidence` on the trace (`ag.self_confidence_missing` when the
line is absent). Nothing acts on it. Check it against outcomes with
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
before you trust it;
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
covers signals.

## Stopping, resuming and replaying

To stop a run, call
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
with its folder, or write a file named `STOP` there; the run stops
before its next step, as `"stopped"`.
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
follows a run as it goes on
([`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)).

### Resume a run

[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
starts a run again from its checkpoint, with what is left of its caps:

``` r

writeLines("stop", file.path(run_dir, "STOP"))
res <- ag_resume(run_dir, model)
```

A run can resume when it ended `"stopped"` or `"error"`, or was killed
while running. If its tests were deciding the result when it stopped, it
runs those tests first, before it asks the model anything. A run that
asks a person to approve calls needs its `approve` function again.
Without it, a resume denies every call the policy would ask about.

[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
refuses these with an error of class `ag_not_resumable`:

- a run that ended in any other state, which is done;
- a run that failed before its first step (`error_kind` `"sandbox"`,
  `"prepare"`, `"instructions"` or `"baseline"`), which has nothing to
  go on with: fix the cause and start a new run;
- a run whose error is the harness’s own verdict, stop reason
  `"task_invalid"` or `"secret_in_output"`, which is final.

Another configuration than the one the run started with is an error of
class `ag_config_mismatch`.

`loop.auto_resume` (0 by default, up to 3) lets a run do this itself
after a failure that may pass: a provider error worth asking again, or
an error of the sandbox. With a real provider it waits 30, 60 and then
120 seconds. The caps cover the run and its resumes together, and
`res$auto_resumes` counts them. It never resumes a run you stopped, one
a cap or a denial ended, or a verdict of the harness. A stop you ask for
during the wait ends the run as `"stopped"` with no further request.

### Replay a run

[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
runs a recorded run again with no model: the replies come from the
trace, the tools that change files run again, and the result says
whether the replay ended with the same patch.

``` r

ag_replay(run_dir)$same_patch
#> [1] TRUE
```

[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
checks that a recording reproduces its patch. A recorded trace also
answers other questions with no model:
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
says what another context strategy would have sent on the same run,
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
what a compaction cut, and
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
what the prompt cache would have cost under other assumptions. “Another
context strategy, offline” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
shows them.

## Running with a real model

A run with a real model needs three things, and
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses to start without them (an error of class `ag_unsafe`):

- A dollar cap, `budget.max_usd`, which is 3 US dollars unless you
  switch it off and pass `allow_uncapped = TRUE`.
- A price for the model, since the cap cannot hold what cannot be
  priced. harnessr ships no prices: set yours with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  (see
  [`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md)).
  `allow_uncapped = TRUE` runs a model with no price all the same; the
  result’s `spent_usd` is then `NA`, and `run.json` says
  `usd_cap_unenforced`.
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
# Illustrative prices, in US dollars per million tokens: use your provider's.
hr_register_model("claude-sonnet-5-5", input_usd = 2, output_usd = 10)
client <- hr_client(model = "claude-sonnet-5-5", api = "messages")
res <- ag_run(task, client, hr_config("automated"),
              model = "claude-sonnet-5-5", sandbox = "container",
              run_dir = "runs/first")
```

The conversation is planned for at most `context.max_tokens` (240,000)
tokens, or the model’s window less its reply if that is smaller, and
never fewer than 4,000: past the trigger share of it (0.7, so about
168,000 tokens), old tool output is cleared. With no `model` and no
`model.actor`, the window and the reply limit are those of the client’s
own model. A window of a million tokens would otherwise never reach its
trigger, and every step would resend everything.

## The command-line runner

[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
runs a task described in a JSON run file, for scripts and CI. Its
fields:

| Field | Meaning |
|----|----|
| `repo` | the repository, relative to the run file’s folder |
| `prompt` | the task, in words |
| `test`, `test_parse`, `ref`, `id` | as in [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md); optional. A test command of several words is an array, such as `["Rscript", "run-tests.R"]` |
| `profile` | `"laptop"`, `"automated"` (the default) or `"scale"` |
| `settings` | run configuration settings by name, given to [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) and checked as yours would be; not `caps`, `overlay` or `profile` |
| `client` | arguments for [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md) |
| `offline` | `true` for an offline client that answers at once, to check the file and the repository; instead of `client` |
| `run_dir` | the folder for the run’s record, new or empty; required. A relative one is taken from the run file’s folder |
| `sandbox` | as in [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md); optional |

A field it does not know is refused. A run file cannot switch any cap
off, offline or not: `settings` takes settings by name only, a
configuration with a cap off is refused, and there is no field for
`allow_uncapped`. Switching a cap off stays a choice you make in R.

``` r

job <- tempfile("job-")
dir.create(job)
jsonlite::write_json(list(repo = repo, prompt = "Make f() add one to its argument.", test = "testthat",
                          offline = TRUE, settings = list(repair.rounds = 0),
                          run_dir = "run"),
                     file.path(job, "run.json"), auto_unbox = TRUE)
from_file <- ag_run_file(file.path(job, "run.json"))
from_file$status
#> [1] "failed"
```

The offline client changes nothing, so the run fails its test, as it
should. The script `harnessr-agent`, in
`system.file("scripts", package = "harnessr")`, calls
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
and turns the result into an exit status: 0 when the run passed or was
submitted, 1 when it ended any other way, and 2 when the run file could
not be read or the run could not start.

``` bash
Rscript "$(Rscript -e 'cat(system.file("scripts", "harnessr-agent", package = "harnessr"))')" run.json
echo $?
```

## Several tasks at once

[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
runs several agents at once, each on a task of its own, and
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md)
tests their patches together.
[`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md)
says when that is worth doing, what it may cost and how to read the
result.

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

## Give a coding task one reference

A reader can answer a question about a document without starting a
coding run. “Find the passage behind an answer” in
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
has an example. If you also want a patch, first decide whether the
coding provider may receive the document. A projection includes **every
passage in the selected document**, even if the answer cited only one.

``` r

rule_file <- tempfile(fileext = ".txt")
writeLines("Preserve leading zeros in invoice identifiers.", rule_file)
sources <- gr_prepare_sources(c(invoices = rule_file))
private_dir <- tempfile()
dir.create(private_dir, mode = "0700")
reference <- gr_source_projection(sources, "invoices", private_dir)
invoice_config <- hr_config("automated", knowledge.sources = reference)
```

Use `invoice_config` as the configuration for
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md) on
the invoice task. This adds two read-only tools, `search_knowledge` and
`read_knowledge`. The tools see the projection’s filename and its text,
including passage IDs. Other files in the folder stay out of the set.
Duplicate names stop the run. An individual file must be readable text
and at most one million bytes. When you supply a folder, the tools skip
hidden, oversized and binary files.

Keep the projection until the run is finished. A changed projection
stops a resume. If the original instructions change, prepare them again
and start a new run. The coding run checks the file you passed to it. It
cannot see changes to the original instructions behind that file.

``` r

unlink(private_dir, recursive = TRUE)
unlink(rule_file)
```

## Notes from earlier runs

An agent starts each run knowing nothing of the last.
[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
keeps short notes about one repository, such as where something is or
how a check is run, and later runs can look them up.

``` r

notes_repo <- tempfile("notes-repo-")
dir.create(notes_repo)
writeLines("area <- function(w, h) w * h", file.path(notes_repo, "area.R"))
ngit <- function(...) invisible(system2("git", c("-C", shQuote(notes_repo), ...), stdout = TRUE))
ngit("init", "-q")
ngit("add", ".")
ngit("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")

notes_dir <- tempfile("notes-")
notes <- ag_notes(notes_dir, repo = notes_repo)
```

[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
has a model read finished runs and suggest notes, at most three a run.
You read them and accept those that are true:

``` r

run <- ag_run(ag_task(notes_repo, "Say what area() returns."), hr_mock_client("The product."),
              run_dir = file.path(notes_dir, "a-run"))
# A stand-in for a model.
writer <- hr_mock_client('{"notes": [{"text": "area() takes metres.", "files": ["area.R"]}]}')
ag_notes_propose(notes, run, writer, max_usd = 1)
#>                                  run         id                 text outcome
#> 1 task-20261231-210552-1570470d6b1a3 b708e04b37 area() takes metres. waiting
ag_notes_accept(notes, ag_notes_review(notes)$id, by = "me")
ag_notes_add(notes, "Widths come first in every function.", "area.R", by = "me")
```

Then give them to a run:

``` r

note_folder <- ag_notes_folder(notes, file.path(tempdir(), "repo-notes"))
readLines(file.path(note_folder, "notes.md"))
#> [1] "# Notes on this repository, from earlier work"        
#> [2] "Check a note against the code before you rely on it." 
#> [3] ""                                                     
#> [4] "- area() takes metres. (about area.R)"                
#> [5] "- Widths come first in every function. (about area.R)"
cfg <- hr_config("automated", knowledge.sources = note_folder)
```

- A note is stale once a file it is about has changed.
  [`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md)
  leaves it out, and
  [`ag_notes_review()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)
  marks it. Accept it again if it still holds.
- To skip the review, open the notes with `accept = "tests_passed"`.
  Notes from runs that passed their tests are then accepted by that
  rule. Read
  [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
  first: a passed test does not show that a note is true.
- Whether notes help on your work is worth testing. Compare an arm with
  `knowledge.sources` with one without. The column `knowledge_calls`
  says whether the agent looked anything up. The experiment refuses
  notes made from its own tasks, or from commits later than theirs.

## Next

- [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md):
  one run followed through each stage, with the settings behind it.
- [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md):
  the settings to change first, caps, and who may set what.
- [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  the policy, the sandboxes and auditing.
- [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md):
  a coding agent as one step, with a person’s approval after it.
- [`vignette("swarms")`](https://elkronos.github.io/harnessr/articles/swarms.md):
  several agents on one repository.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  finding out which settings suit your tasks.
