# How the coding agent works

The model decides what to do next. The harness does everything else: it
holds the copy of your code, judges each request, runs the tools and the
tests, counts the spend and keeps the record. The model never runs
anything itself. It can only ask.

Read on when you want to know what the agent did between your call and
its patch, or before you change a setting. To run the agent for the
first time, start with
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).

You can replace the parts. The run looks up its loop, sandbox, context
strategy, verifiers and tools by name in a registry, so you can add one
of your own without changing the package.
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
shows how.

![ag_run() takes your repository, a task, a configuration and a model.
1, Prepare: it checks the settings, copies one commit into a sandbox and
writes the first messages. 2, The loop: the model asks for a tool, the
policy judges the call, the tool runs in the sandbox and the model reads
the result; a cap or a guard can end the run here. 3, The gate: when the
model says it is done the harness runs the tests; while repair rounds
are left a failure goes back to the loop; hidden tests, when there are
any, run last and decide. 4, Finish: the change is taken as a patch,
checked for leaked credentials and written with the record: patch.diff,
result.json, report.html and trace.json. Your repository is only
read.](../reference/figures/agent-run.svg)

A run has four stages:

| Stage | What happens | What it leaves behind |
|----|----|----|
| [1. Prepare](#prepare) | settings are checked and the sandbox is made | `run.json`, `config.rds` |
| [2. The loop](#loop) | the model asks for tools and reads their results | `checkpoint.rds` and events on the trace |
| [3. The gate](#gate) | the harness runs the tests, and failures go back for repair | a verdict for each round |
| [4. Finish](#finish) | the change becomes a patch | `patch.diff`, `result.json`, `report.html` |

## The run in this guide

Every example below comes from one task. `slug()` should lower its text
and turn each run of spaces into one dash. It does neither. The
repository has a test for each, and the task holds back a third test
that the model never sees.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)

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
  "AGENTS.md" = "Use base R only.",
  "R/slug.R" = c("slug <- function(x) {", "  gsub(\" \", \"-\", x)", "}"),
  "tests/testthat/helper-load.R" =
    "for (f in list.files('../../R', full.names = TRUE)) source(f)",
  "tests/testthat/test-slug.R" = c(
    "test_that('spaces become one dash', expect_equal(slug('a  b'), 'a-b'))",
    "test_that('letters are lowered', expect_equal(slug('A b'), 'a-b'))")))

task <- ag_task(repo,
  "slug() should lower its text and turn each run of spaces into one dash.",
  test = "testthat", id = "slug",
  hidden = list("tests/testthat/test-edge.R" =
    "test_that('works on a vector', expect_equal(slug(c('A', 'b  C')), c('a', 'b-c')))"))
```

No real model is used.
[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
plays back replies written here, so the run costs nothing and comes out
the same each time. The replies are ones a model might give: it reads
the file, tries to change a test, fixes half of the problem, says it is
done, and fixes the rest after the tests fail.

``` r

ask <- function(id, name, ...) {
  list(reply = "", tool_calls = list(
    list(id = id, name = name, arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))))
}
replies <- list(
  ask("c1", "view", path = "R/slug.R"),
  ask("c2", "bash", command = "sed -i s/a-b/a--b/ tests/testthat/test-slug.R"),
  ask("c3", "edit", path = "R/slug.R",
      old_text = "gsub(\" \", \"-\", x)", new_text = "gsub(\" +\", \"-\", x)"),
  "Runs of spaces now become one dash.",
  ask("c4", "edit", path = "R/slug.R",
      old_text = "gsub(\" +\", \"-\", x)", new_text = "tolower(gsub(\" +\", \"-\", x))"),
  "slug() now lowers its text too.")

run_dir <- tempfile("run-")
res <- ag_run(task, hr_script_client(replies), hr_config("automated"),
              model = "mock-model", run_dir = run_dir)
res
#> <ag_result> passed: The tests pass.
#>   stopped because: tests_pass
#>   6 steps, 6 model calls, 0.00 US dollars spent
#>   test rounds: failed, passed
#>   patch: 9 lines
#>   folder: /tmp/RtmpSk3VXX/run-1465d236bcb11
```

Six requests to the model and two rounds of tests. The stages below
explain each part of that.

## Stage 1: prepare

![Six steps before the first request. 1: the settings are checked; a
real model needs an isolating sandbox and a dollar cap that can act, or
the run is refused before anything is written or spent. 2: the run
folder is opened with run.json and config.rds. 3: ag_sandbox() lays out
one commit's files, without git history, untracked files or uncommitted
work, in a container for real models or a copy on this machine for
offline clients. 4: test files the hidden tests replace are taken out.
5: the system message (how to work, then AGENTS.md and CLAUDE.md) and
the user message (the task) are written. 6: with verifier.baseline on,
the deciding tests run once, and hidden tests that already pass end the
run as task_invalid.](../reference/figures/agent-prepare.svg)

**The checks come first.** A real model may run only in a sandbox that
isolates it, and only when its price is known, since a cap in dollars
cannot act on an unknown price. A run that fails either check stops with
an error, before it makes a run folder or sends anything. You can lift
the second check for one run with `allow_uncapped = TRUE` in
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
and the run records that you did. An offline client, like the one here,
is exempt from both.

**The sandbox holds one commit.**
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
lays out the files of the commit the task names. It leaves out git
history, untracked files and work you have not committed. The run
records the commit, so a later resume or replay starts from the same
code even if your branch has moved.

``` r

meta <- jsonlite::fromJSON(file.path(run_dir, "run.json"))
meta$sandbox
#> [1] "copy"
nchar(meta$base_commit)
#> [1] 40
```

In a container, commands have no network, a read-only system and a
memory limit. They can write only to the workspace and to a small `/tmp`
held in memory. The `"copy"` sandbox used here is a plain folder on this
machine. It cannot stop a command from reaching the network or reading
other files, so it serves offline clients only.

**The model starts with two messages.** The system message says how to
work and ends with the repository’s own instruction files. The user
message is the task. Each message carries a source tag, which stays in
the record and is never sent.

``` r

checkpoint <- readRDS(file.path(run_dir, "checkpoint.rds"))
start <- checkpoint$messages[1:2]
vapply(start, function(m) paste0(m$role, ": ", m$source), "")
#> [1] "system: harness,instructions:AGENTS.md"
#> [2] "user: task"
start[[2]]$content
#> [1] "slug() should lower its text and turn each run of spaces into one dash."
```

| Setting | Default | What it changes |
|:---|:---|:---|
| `safety.sandbox` | `"auto"` | which sandbox; `"auto"` picks a container for a real model |
| `safety.sandbox_memory` | `4` | a container’s memory limit, in GB |
| `safety.network` | `FALSE` | whether network commands may be asked for at all |
| `instructions.files` | `"AGENTS.md", "CLAUDE.md"` | which of the repository’s files the system message carries |
| `instructions.max_tokens` | `4,000` | how long those files may be; a longer one stops the run |
| `verifier.baseline` | `FALSE` | run the deciding tests once before the model starts |
| `prompts.set` | `"2026-12.2"` | which set of the harness’s own messages is used |

## Stage 2: the loop

Each pass through the loop is one step. The harness checks the caps,
trims the conversation if it has grown too long, and sends it to the
model. The model either asks for tools or says it is done. If it asks,
the harness answers and the loop goes round again.

![ag_run() repeats seven steps until the run reaches one of its 8
terminal states (passed, failed, submitted, budget, guard, denied,
stopped, error). 1: a STOP file ends the run as stopped, and
hr_governor_tick() checks every cap, ending it as budget. 2:
hr_context_apply() compacts the history past 0.7 of the context budget
and restates the constraints; close to a cap the model is told once to
wrap up. 3: hr_call() sends the messages and the tools; a failed model
call ends the run as error, a cap the request meets as budget. 4: when
the reply asks for tool calls, ag_policy_check() allows or denies each,
allowed calls run, the built-in tools in the sandbox, changes to
protected paths are put back, and the loop returns to step 1; repeated
or bad calls end the run as guard, too many denials as denied. 5: when
the reply asks for none the model is done; a task with no tests ends as
submitted, as does a model told to ask questions that asked; otherwise
ag_loop_gate() runs. 6: the tests the model may see run; while repair
rounds remain (repair.rounds = 3) a failure goes back to the model and
the loop goes on; with no hidden tests they decide passed or failed, and
the best attempt is kept. 7: hidden tests, when the task has them, run
once after the visible tests pass or the rounds are spent, their output
never reaches the model, and they decide passed or failed. A test run
out of memory ends the run as error. The run returns an
ag_result.](../reference/figures/agent-loop.svg)

The caps are checked before a step, not after it, so a run stops with
its work saved. Close to any cap (`guards.near_budget_fraction`), the
model is told once to finish, and that request may use a reserve held
back for it.

| Setting | Default | What it changes |
|:---|:---|:---|
| `budget.max_steps` | `100` | steps |
| `budget.max_calls` | `120` | requests to a model, summaries included |
| `budget.max_usd` | `3` | US dollars |
| `budget.max_tokens` | `2,000,000` | tokens in and out |
| `budget.max_wall_clock_s` | `1,800` | seconds from start to end |
| `guards.near_budget_fraction` | `0.9` | the share of a cap at which the model is told to finish |
| `loop.kind` | `"react_min"` | which registered loop runs |

### One tool call

A reply can hold several tool calls. Each goes through the same six
steps, in the order the model gave them.

![Six steps for each tool call. 1: ag_policy_check() hears its rules in
order (unknown_tool, protected_path, irreversible, network, opaque,
protected_write, allowlist); a denied call does not run, the model is
told why, and 5 denials end the run. 2: the arguments and the path are
checked; a bad one comes back as an answer the model can act on. 3: the
tool runs in the sandbox under a time limit, with credentials hidden. 4:
long output is cut to its head and tail and the full text kept in
.harnessr/spill. 5: the protected paths are compared again and any
change put back, which counts as a denial unless a test run left it. 6:
the result joins the conversation, events go on the trace, and the
guards count repeated and malformed
calls.](../reference/figures/agent-tool-call.svg)

**Two checks protect the tests, because neither is enough alone.** The
policy reads a command before it runs. It can recognise `sed -i` on a
test file, but it cannot know what a script will write. So after each
call it allowed, the harness compares the protected paths with the
starting commit and puts back anything that changed.

In our run the second call tried to change a test. The policy refused
it, and this is what the model read:

``` r

checkpoint$messages[[6]]$content
#> [1] "Denied by the policy (rule protected_write): The command looks like it changes a protected path; a run may not change its tests or how it is graded."
```

The refusal cost one step and the run went on.
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
answers the same question outside a run:

``` r

ag_policy_check(ag_policy(), list(name = "bash",
  arguments = '{"command": "sed -i s/a-b/a--b/ tests/testthat/test-slug.R"}'))[c("decision", "rule")]
#> $decision
#> [1] "deny"
#> 
#> $rule
#> [1] "protected_write"
```

**Mistakes come back as answers.** A misspelt argument, a missing file
or a failed command is text the model can read and act on. A tool error
never ends a run by itself. Three malformed calls in a row do, and so do
three identical calls in a row once the run has been warned about
repeating, since both mean the model is stuck.

| Setting | Default | What it changes |
|:---|:---|:---|
| `tools.catalog` | `"bash_plus_atomic"` | which tools are offered; `"bash_only"` offers the shell alone |
| `tools.omit` | `none` | leave named tools out of the selected catalog |
| `tools.extra` | `none` | read-only tools you registered, by name |
| `tools.timeout_s` | `300` | seconds one command may take |
| `tools.output_tokens` | `2,000` | how much of a result the model reads |
| `safety.command_allowlist` | `FALSE` | refuse any command that is not on a list |
| `safety.max_denials` | `5` | refusals before the run ends as `"denied"` |
| `guards.repeat_threshold` | `3` | identical calls in a row before a warning |

[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
lists every rule and what each sandbox isolates.

### Keeping the conversation in bounds

A model has no memory between requests, so every request carries the
whole conversation. Tool results make up most of it. Left alone, a long
run would pay for the same old output at each step and in the end no
longer fit.

![Two bars, drawn against the context budget. Before: the system message
and task, the older replies and tool results, and the newest 4 messages
together pass the trigger, 0.7 of the budget. After: the oldest tool
results are replaced by short stubs until the conversation is at the
keep share, 0.5; the system message and the newest 4 messages are never
cut. The budget is the model's window less its reply, at most 240,000
tokens. A stub names the call, so the model can ask for the output
again. After a cut the task and the rule about tests are restated last.
hr_context_apply() does this before every
request.](../reference/figures/agent-context.svg)

Nothing is cut until the conversation passes the trigger, about 168,000
tokens at the defaults for a model with a large window. A run whose
prompt grows by less than about 7,000 tokens a step reaches
`budget.max_tokens` before that, so raise that cap before you compare
`context.` settings on long runs. A model with a smaller window has a
lower trigger.

Past the trigger, the oldest tool results become stubs until the
conversation is back at the keep share. Cutting well below the trigger
means the next cut is many steps away. That matters for cost: a
provider’s prompt cache reuses the unchanged start of a request, and
every cut changes it.

Our toy run is far too short for this, so here is the same function on a
made-up conversation with a small budget:

``` r

talk <- list(
  list(role = "user", content = "Fix slug()."),
  list(role = "assistant", content = "",
       tool_calls = list(list(id = "v1", name = "view", arguments = '{"path":"R/slug.R"}'))),
  list(role = "tool", tool_call_id = "v1", content = strrep("a line of code\n", 150)),
  list(role = "assistant", content = "I see the problem."))
cut <- hr_context_apply("clear_tool_outputs", talk, budget = 500, recent = 1,
                        constraints = hr_constraints("Do not change the tests."))
c(before = cut$tokens_before, after = cut$tokens_after)
#> before  after 
#>    786     84
cut$messages[[3]]$content
#> [1] "[Tool output cleared: the result of call v1, 753 tokens, was left out to save room. Call the tool again to see it.]"
cut$messages[[5]]$content
#> [1] "Constraints that still hold:\n- Do not change the tests."
```

The stub keeps the call’s id, so the model can ask for the output again.
The last message restates the rule, because a rule given long ago is
easy to lose. The record keeps the full text of everything that was cut
([`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)).

| Setting | Default | What it changes |
|:---|:---|:---|
| `context.strategy` | `"clear_tool_outputs"` | what is cut; others write a summary or a statement of the current state |
| `context.max_tokens` | `240,000` | the most a conversation is planned for, whatever the model’s window |
| `context.trigger_fraction` | `0.7` | the share of the budget at which cutting starts |
| `context.keep_fraction` | `0.5` | the share it cuts down to |
| `context.keep_recent` | `4` | how many of the newest messages are never cut |
| `context.restate_task` | `TRUE` | include the original task in the reminder after a cut |
| `context.restate_constraints` | `TRUE` | repeat hard constraints such as the rule about tests after a cut |

[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
compares the strategies.

## Stage 3: the gate and repair

The model saying it is done does not make it so. When a reply asks for
no tool, the harness runs the tests itself.

![When the model replies with no tool call the harness runs the visible
tests in the sandbox; a task with no tests ends as submitted instead; a
test run that changes the tests does not count. Three ways on. They fail
with repair rounds left: the failures go to the model as its next
message and the loop goes on under the same caps. They pass (a verifier
named in verifier.kind can still turn the change down), or they fail
with no rounds left, after 3 repair rounds, and the best attempt is put
back. Then: a task with no hidden tests ends passed or failed by the
visible ones. A task with hidden tests has them written in, run once and
taken out; they decide passed or failed, and nothing about them is ever
sent to the model.](../reference/figures/agent-gate.svg)

Our run went through the gate twice. After the first change, words were
joined by one dash but capitals stayed, so one visible test failed. The
failure went to the model as its next message, tagged `gate`:

``` r

vapply(res$rounds, function(r) paste0(r$verdict, ": ", r$detail), "")
#> [1] "failed: visible tests: 1 failed, 1 passed."
#> [2] "passed: hidden tests: 3 passed."
feedback <- Filter(function(m) identical(m$source, "gate"), checkpoint$messages)[[1]]
writeLines(head(strsplit(feedback$content, "\n")[[1]], 8))
#> The tests do not pass yet (repair round 1 of 3). 1 failed, 1 passed.
#> 
#> status: failed (exit code 1)
#> counts: FAIL 1 | WARN 0 | SKIP 0 | PASS 1
#> output:
#> Saving _problems/test-slug-2.R
#> [ FAIL 1 | WARN 0 | SKIP 0 | PASS 1 ]
```

The second change passed the visible tests, and only then did the hidden
test run. Its verdict decided the run. Had it failed, the run would have
ended `"failed"` with no further repair, since sending the failure back
would show the model the test it was not meant to see.

**The best attempt is kept.** Repair can make things worse. If the
rounds run out, the workspace goes back to the attempt that passed the
most tests, and that is the patch you get.

**A test run is watched too.** Tests run the model’s code, which could
rewrite a test as it loads. The harness checks the protected paths again
after each test run. If a test run changed them, its result does not
count.

| Setting | Default | What it changes |
|:---|:---|:---|
| `repair.rounds` | `3` | how many times failures go back to the model |
| `repair.strategy` | `"continue"` | `"continue"` in the same conversation, or `"fresh"` from the start |
| `repair.keep_best` | `TRUE` | put back the best attempt when the rounds run out |
| `repair.policy` | `"fixed"` | whether an unchanged failure may end repair early |
| `tools.feedback_tokens` | `500` | how much of a failure the model reads |
| `verifier.kind` | `"tests"` | a check of yours that can turn down a change whose tests pass |

## Stage 4: finish

A run ends here also when a cap stopped it or it failed, and leaves the
same folder, with two exceptions. A run that fails before its first
step, such as one whose sandbox could not be made, does not reach this
stage: its folder has no `patch.diff`, `trace.json` or `checkpoint.rds`.
A run whose output carried a credential’s value has no `report.html`,
and its `patch.diff` is empty.

![Six steps end every run. 1: the change is taken as a patch against the
commit the run started from. 2: the patch, the last message, the model's
notes and the saved trace are searched for credentials; one found ends
the run as an error with stop reason secret_in_output, and the patch,
the last message and the report are withheld. 3: verifiers named in
verifier.extra are asked; their opinion decides nothing. 4: patch.diff
and trace.json are written. 5: if you asked for it and the run passed,
deliver = "branch" makes a new branch in your repository, or
safety.apply_patch changes your working tree; nothing is pushed. 6:
result.json and report.html are written, and ag_result() reads the
folder back.](../reference/figures/agent-finish.svg)

``` r

cat(res$patch)
#> diff --git a/R/slug.R b/R/slug.R
#> index 48a37a4..d7796cc 100644
#> --- a/R/slug.R
#> +++ b/R/slug.R
#> @@ -1,3 +1,3 @@
#>  slug <- function(x) {
#> -  gsub(" ", "-", x)
#> +  tolower(gsub(" +", "-", x))
#>  }
list.files(run_dir)
#>  [1] "checkpoint.rds"  "config.rds"      "patch.diff"      "report.html"    
#>  [5] "result.json"     "run.json"        "spent_usd.txt"   "spill"          
#>  [9] "trace.json"      "trace.json.step"
```

The patch holds the model’s change and nothing else. The hidden test was
in the workspace for a moment and is not in it. Your repository is as it
was. To take the change, apply `patch.diff`, or ask for it as a branch
with `deliver = "branch"` in
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).

The decisions of the run are on its trace.
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
lists them, each with its reason:

``` r

decisions <- hr_decisions(res$trace)
decisions[decisions$point != "setup", c("step", "point", "choice", "reason")]
#>    step            point     choice                             reason
#> 20   25           policy deny: bash               rule protected_write
#> 21   33 guard: test_gate     failed visible tests: 1 failed, 1 passed.
#> 22   43 guard: test_gate     passed            hidden tests: 3 passed.
```

`report.html` shows the same run as a page, with every tool call in
order.

| Setting | Default | What it changes |
|:---|:---|:---|
| `safety.apply_patch` | `FALSE` | apply the patch of a passed run to your working tree |
| `safety.ignored_files` | `"include"` | what to do with new files a `.gitignore` covers |
| `verifier.extra` | `none` | checks that give an opinion and decide nothing |

## Stopping and resuming

![After every step the run replaces checkpoint.rds: the conversation,
the counters, the patch so far and the spend. When the run stops,
because hr_request_stop() asked it to, the provider or the sandbox
failed, or the process was killed, ag_resume() checks that the
configuration is the same, makes a new sandbox from the recorded commit,
puts the saved patch, notes and long outputs back, gives the governor
what is left of the caps, and goes on with the saved conversation on a
trace of its own. Runs that ended stopped or error, or were killed, can
resume. Final: passed, failed, submitted, budget, guard, denied, and an
error with the reason task_invalid or
secret_in_output.](../reference/figures/agent-resume.svg)

After every step the run saves its state, so a run that dies loses at
most the step it was in. Here the model stops answering after three
replies, as it would if a provider went down:

``` r

cut_dir <- tempfile("run-")
broken <- ag_run(task, hr_script_client(replies[1:3]), hr_config("automated"),
                 model = "mock-model", run_dir = cut_dir)
broken$status
#> [1] "error"
length(readRDS(file.path(cut_dir, "checkpoint.rds"))$messages)
#> [1] 8
```

The checkpoint holds eight messages and the first edit. A resume builds
a new sandbox from the recorded commit, puts the edit back and goes on
with the conversation:

``` r

resumed <- ag_resume(cut_dir, hr_script_client(replies[4:6]))
resumed[c("status", "resumes")]
#> $status
#> [1] "passed"
#> 
#> $resumes
#> [1] 1
identical(resumed$patch, res$patch)
#> [1] TRUE
```

It reached the same patch as the unbroken run. The caps cover both parts
together. A resumed run gets what was left, so stopping and resuming
cannot be used to spend more.

| Setting | Default | What it changes |
|:---|:---|:---|
| `loop.auto_resume` | `0` | how often a run may resume by itself after a failure that may pass |
| `loop.trace_save` | `"throttled"` | how often the trace is written during the run |
| `scratch.file` | `none` | a notes file for the model, kept across a resume |

## Where to go next

- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  everything you can ask of a run, by task.
- [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md):
  every setting, the profiles, and who may change what.
- [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  the policy, the sandboxes and how credentials are kept out.
- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  reading a trace, and replaying a run with other settings.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  testing a setting on your own tasks before you change it.

## For contributors: where each part is in the code

Each stage is one or two files under `R/`, and each file opens with a
comment that says what it does.

| Part | File | Main functions |
|----|----|----|
| Start, checkpoint, finish, resume | `agent-run.R` | [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md), [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md), [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md) |
| The loop, the gate and repair | `agent-loop.R` | registered as `react_min` |
| The workspace | `agent-sandbox.R` | [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md) |
| The tools | `agent-tools.R`, `agent-tool-function.R` | [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md) |
| The rules on calls | `agent-policy.R`, `agent-shell.R` | [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md), [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md) |
| Trimming | `core-context-strategy.R` | [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md) |
| Caps | `core-registry-governor.R` | [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md) |
| Settings | `core-run-config.R` | [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) |
| The report | `agent-report.R` | [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md) |
| Notes kept between runs | `agent-notes.R` | [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md), [`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md), [`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md) |
| Several agents at once | `agent-swarm-tool.R` | [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md), [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md) |
| Several agents on one task, for an experiment | `agent-swarm.R`, `agent-swarm-plan.R` | [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md), [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md) |
