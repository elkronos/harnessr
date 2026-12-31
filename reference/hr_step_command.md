# A step that runs a program

`hr_step_command()` builds a step that runs one program you name, such
as `Rscript` on a test file, and reads its result as `"passed"` or
`"failed"`. Put it in a chain after the step that writes what it checks,
so a benchmark can count how often a draft passes.

## Usage

``` r
hr_step_command(
  name,
  argv,
  parse = c("exit", "testthat"),
  timeout = 60,
  held = FALSE,
  wd = NULL,
  expect_pass = NULL
)
```

## Arguments

- name:

  The step's name, one string.

- argv:

  The command: a character vector whose first element is the program and
  the rest its arguments, or a function of `(input, ctx)` that returns
  one, such as a vector that names a file the step before it wrote.

- parse:

  How the step reads the result: `"exit"` or `"testthat"`.

- timeout:

  Seconds the program may run before it is stopped, from 1 to 86400.

- held:

  Whether the result is kept from the steps after this one and left for
  the scorer.

- wd:

  The folder the program runs in, or `NULL` for the current one. The
  step sets the working directory back afterwards.

- expect_pass:

  The exact `PASS` count a testthat run must report to pass, or `NULL`
  for none. Only with `parse = "testthat"`: under `"exit"` a count is
  refused with an error of class `hr_expect_pass_exit`.

## Value

A step (see
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md))
of class `c("hr_step_command", "hr_step", "function")` with the settings
`parse`, `timeout`, `held` and `expect_pass`, which
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md)
and
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
change by path, as `"check.timeout"`. The result it records is a list of
class `hr_command_result`: `name`, `argv`, `status`, `exit` (the exit
code, or `NA`), `seconds`, `degradation` (`NA` unless timed out),
`counts` (for `"testthat"`: `fail`, `warn`, `skip` and `pass`, else
`NULL`), `failures`, `stdout` and `stderr`, each cut to its last 64 KB,
`stdout_cut` and `stderr_cut` (whether it was), `fingerprint` and
`stderr_hash` (see "Result").

## Details

The command runs through base
[`system2()`](https://rdrr.io/r/base/system2.html) with your own
privileges. Each element of `argv` is one argument: they are quoted for
the shell, never split on spaces, so a `;` or a `$` in an argument
reaches the program as it is written. There is no default command, and a
command is never taken from a model's reply or a skill's text: write
`argv` yourself. Nothing isolates the program: it can read and write
what you can. It inherits the session's environment variables except the
ones that look like credentials (see "Credentials" below); R options
never reach it. The step ends a program at its time limit, but processes
it started in the background, or that ignore the signal, can keep
running on any platform; on Windows, any process it started can.

`parse` sets how the step reads the result:

- `"exit"`:

  `"passed"` when the program exits with 0, else `"failed"`.

- `"testthat"`:

  The last `[ FAIL n | WARN n | SKIP n | PASS n ]` line the program
  printed: `"failed"` when `FAIL` is above 0, `"passed"` when it is 0
  and the program exits with 0. With no such line, or a summary of no
  failures and a non-zero exit, the status is `"error"`. The exit code
  alone is not read, since
  [`testthat::test_file()`](https://testthat.r-lib.org/reference/test_file.html)
  exits with 0 when a test fails unless it is given
  `stop_on_failure = TRUE`. Use a reporter that prints the summary line,
  such as the default, `"progress"` or `"check"`: under `"summary"` no
  such line is printed and the status is `"error"`.
  `stop_on_failure = TRUE` makes the exit code agree with the result.
  With `expect_pass`, `"passed"` also needs `PASS` equal to
  `expect_pass` and `WARN` and `SKIP` both 0; any other count is
  `"failed"`.

A program stopped at `timeout` seconds is `"timeout"`, with the
degradation `"command_timeout"`, and a program that cannot be found is
`"error"`, as is a command too long for the system to start (128 KB on
Linux, 32 KB on Windows); `stderr` then says so. No warning from
[`system2()`](https://rdrr.io/r/base/system2.html) reaches the caller.
Ctrl+C while the program runs is an interrupt of the call, as it is
anywhere else in R, and not a result of the program (on Windows it can
still read as one).

With `held = FALSE` the step returns its input, a list, with the result
in `$check`, so the next step can read it (a revise step, say). With
`held = TRUE` the next step must not see it: the step returns its input
unchanged, records the status as the signal `"command.<step>"` (see
[`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)),
and attaches the result to the output as `attr(output, "hr_held")`, a
list named by step, which a scorer from
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
reads. A held step must come last:
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
refuses a step that is not held after one that is, with class
`hr_held_not_last`.

In a benchmark the step notes the run in the trace as a local step,
`"step.command"`, with hashes of `argv`, of stdout and of stderr, the
result's `fingerprint`, never the output itself, and `hidden_env`, the
number of variables hidden from the program (never their names or
values). It sends no request, so it costs nothing.

## Result

The result is a list of class `hr_command_result` (see Value). Besides
the status and the output it holds:

- `failures`:

  A data frame with the columns `test`, `location` and `message`, one
  row per failure or error header testthat printed on stdout, such as
  `Failure ('test-sum.R:2:3'): adds up`, with the first line after the
  header as the message. The parse reads the headers the default,
  `"progress"` and `"check"` reporters print. Another format gives zero
  rows unless it prints the same headers, as the `"stop"` reporter does;
  the `"summary"` reporter's numbered headers and `parse = "exit"` give
  zero rows.

- `fingerprint`:

  A hash of the status, the counts and the failing tests' names under
  `"testthat"`, or of the status and the exit code under `"exit"`.
  Timings and temporary paths in the output do not change it, so two
  runs that fail the same tests share it.

- `stderr_hash`:

  A hash of stderr as the program printed it, before any masking.

`fingerprint` and `stderr_hash` are hashes of output that can hold a
secret, so keep them out of prompts. To send a result to a model, such
as in a revise step, use
[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md):
it leaves both out, masks secrets whatever `mask_secrets` says, and fits
a limit you set.

## Forging

Both rules read what the program reports, so code the program loads,
such as a draft it runs with
[`source()`](https://rdrr.io/r/base/source.html), can set the result.
Under `"exit"` a draft that calls `quit(status = 0)` reads as
`"passed"`. Under `"testthat"` so does a draft that prints a summary
line with no failures and quits before any test runs, even with
`stop_on_failure = TRUE`. The failure headers come from stdout as well,
so a draft can print false ones or none. A held check keeps its result
from later steps and its tests out of their prompts, and the same
forgery passes it.

`expect_pass` narrows the gap and does not close it. A draft that prints
a summary line with a large `PASS` count fails it, but the count of a
test file can be guessed or read from the file, and a draft that prints
the right count passes. A floor in place of an exact count would add
nothing, since a forger prints a count above any floor. The step keeps
`expect_pass` out of its result, so a revise step that reads `$check`
does not learn it. Treat a `"passed"` from a program that loaded model
code as advisory: see "A check the code under test can forge" in
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md).

## Credentials

The child process inherits the session's environment variables except
the ones that look like credentials, which are unset for the call and
put back after it. A variable is hidden when its name ends in
`_API_KEY`, `_TOKEN`, `_SECRET`, `_PASSWORD`, `_PAT`,
`_SECRET_ACCESS_KEY`, `_SECRET_KEY`, `_PASSWD`, `_CREDENTIAL` or
`_CREDENTIALS` (in any case), when it is one of the provider variables
`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GOOGLE_API_KEY`,
`GEMINI_API_KEY`, `AZURE_OPENAI_API_KEY`, `GITHUB_PAT`, `GITHUB_TOKEN`,
`AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` and `HF_TOKEN`, when its
name matches a regular expression in `hr_options(command_hide_env =)`,
or when its value is 8 characters or longer and is one of the values of
`hr_options(api_headers =)` or the key set with
`options(harnessr.api_key =)`, such as a gateway key read with
[`Sys.getenv()`](https://rdrr.io/r/base/Sys.getenv.html); a shorter
value, such as `"true"`, is no credential and hides nothing. With
`hr_options(command_hide_url_credentials = TRUE)` a variable whose value
is a URL with a user and a password, such as
`DATABASE_URL=postgres://user:pass@host/db`, is hidden too. That switch
is off by default because a program that connects to a database through
such a variable stops working when it is on. The ending `_CREDENTIALS`
also hides `GOOGLE_APPLICATION_CREDENTIALS`, the path to the key file
that gcloud and the Google client libraries need. A program that needs
one of these variables cannot read it; pass what it needs another way,
or name it in `hr_options(command_env_keep =)`.

`hr_options(command_env_keep =)` turns the rule around: the program sees
only the variables the list keeps, and every other one is hidden for the
call and put back after it. Each entry is a regular expression matched
against the whole name, such as `"PATH"` or `"LC_.*"`, with regard to
case except on Windows. The list wins over the name endings above,
`command_hide_env` and `command_hide_url_credentials`: the program sees
a variable the list keeps even when one of those rules would hide it. A
provider variable, or one that holds an `api_headers` value or the
`harnessr.api_key` key, is shown only when an entry is its name itself.
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
gives a starting list.

When any variable is hidden, the program also gets `R_ENVIRON_USER` and
`R_PROFILE_USER` pointing at an empty file, so a child R does not read
`~/.Renviron` or `~/.Rprofile` and set a hidden variable again, and
`R_LIBS` set to this session's library paths, so it still finds the
packages an `R_LIBS_USER` in `~/.Renviron` pointed at. These three are
added even under `command_env_keep`. With `parse = "testthat"` the
variables testthat reads to detect a coding agent (`AGENT`,
`CLAUDECODE`, `GEMINI_CLI`, `CURSOR_AGENT`) are unset for the call,
since under them testthat prints failures without test names.

With `hr_options(command_temp_home = TRUE)` the program gets `HOME` (and
`USERPROFILE` on Windows) set to an empty folder made for the call and
removed after it, whether or not the list keeps them, so it does not
read your configuration files and stored logins.

Hiding goes by name and by value, so it misses a credential named
another way, such as `DB_PASS`; add a pattern to `command_hide_env` for
it. A variable that names a file holding a secret, such as
`DB_PASSWORD_FILE=/home/me/.db-pass`, holds a path, so no rule hides it,
and the program can read the file. `command_temp_home = TRUE` points
`HOME` at an empty folder, so a program that looks in `~` for
configuration or logins, such as `~/.pgpass`, finds nothing, but it can
still read the files under your real home by their full path.

An element of `argv` that equals the value of a credential variable is
replaced with `<masked>` in the result's `argv`, and the trace hashes it
that way, whatever `mask_secrets` says. The program gets the value as
written. A credential inside a longer argument, such as
`--token=<value>`, is not replaced.

With `hr_options(mask_secrets = TRUE)` the `stdout`, `stderr` and
`failures` kept in the result have key-shaped strings replaced with
`<masked>`, and the step records how many it replaced in stdout and
stderr in the trace as `masked`. The values of the credential variables
are masked as well, those `command_env_keep` shows to the program
included, and each line of 8 characters or more of a value that spans
lines, such as a PEM key; a variable hidden only because
`command_env_keep` does not keep it, such as `HOME`, is not. The hashes
of the output, and the fingerprint, are taken before masking. Masking
matches the exact text of a value or a key shape: a key the program
prints changed, such as base64 encoded, URL encoded or split across
lines, is not masked. The masked output is what the step passes on in
`$check`, so a later step that builds a prompt from it sends the masked
text.
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
lists the shapes masked. Neither setting confines the program: it still
runs with your permissions and can read your files. Hiding and masking
are not a security boundary, and a check that loads model code in the
process that reports its result is advisory against a deliberate forger.

## See also

[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
to send a result to a model,
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Checks that run a program"

Other harness:
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md),
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md),
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md),
[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md),
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md),
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md),
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md),
[`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md),
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md),
[`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md),
[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md),
[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md),
[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md),
[`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md),
[`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md),
[`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md),
[`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
[`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md),
[`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md),
[`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md),
[`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md),
[`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md),
[`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md),
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md),
[`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md),
[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md),
[`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md),
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
[`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md),
[`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md),
[`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md),
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
[`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md),
[`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md),
[`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md),
[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md),
[`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md),
[`hr_flow_log()`](https://elkronos.github.io/harnessr/reference/hr_flow_log.md),
[`hr_flow_patterns`](https://elkronos.github.io/harnessr/reference/hr_flow_patterns.md),
[`hr_flow_waiting()`](https://elkronos.github.io/harnessr/reference/hr_flow_waiting.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md),
[`hr_graph.ag_team()`](https://elkronos.github.io/harnessr/reference/hr_graph.md),
[`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md),
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md),
[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md),
[`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md),
[`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md),
[`hr_options_changed()`](https://elkronos.github.io/harnessr/reference/hr_options_changed.md),
[`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md),
[`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md),
[`hr_progress()`](https://elkronos.github.io/harnessr/reference/hr_progress.md),
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md),
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md),
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
[`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md),
[`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md),
[`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md),
[`hr_settings()`](https://elkronos.github.io/harnessr/reference/hr_settings.md),
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
[`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md),
[`hr_skill()`](https://elkronos.github.io/harnessr/reference/hr_skill.md),
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md),
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md),
[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md),
[`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md),
[`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md),
[`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md),
[`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md),
[`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md),
[`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md),
[`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md),
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)

## Examples

``` r
rscript <- file.path(R.home("bin"), "Rscript")
check <- hr_step_command("check", c(rscript, "-e", "quit(status = 0)"))
check(list(draft = "x"), list())$check$status
#> [1] "passed"

# The command can depend on the step's input.
f <- tempfile(fileext = ".R")
writeLines("stopifnot(1 + 1 == 2)", f)
run_file <- hr_step_command("run", function(input, ctx) c(rscript, input$file))
run_file(list(file = f), list())$check$status
#> [1] "passed"

# Held back from later steps, for the scorer.
ref <- hr_reference(list(q1 = "f"), labels = "passed", cluster = "a", split = "test")
chain <- hr_chain(
  draft = hr_step("draft", function(input, ctx) list(item = input)),
  check = hr_step_command("check", c(rscript, "-e", "quit(status = 1)"),
                          held = TRUE),
  name = "held")
passes <- hr_scorer(function(item, output, label) {
  s <- attr(output, "hr_held")$check$status
  list(correct = identical(s, label), outcome = s, failure_kind = NA)
}, name = "passes")
bench <- hr_benchmark(chain, ref, runs = 5, client = NULL, scorer = passes)
table(bench$outcome)
#> 
#> failed 
#>      5 
unlink(f)
```
