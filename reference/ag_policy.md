# A run's tool policy

`ag_policy()` builds the rules every tool call passes before it runs.
The rules are checked in order, and the first that denies decides. A
person is asked only when a rule asks and none denies. A denied call is
not run; the model is told which rule denied it and why.

## Usage

``` r
ag_policy(
  protected = ag_protected_default(),
  network = FALSE,
  max_denials = 5L,
  automated = TRUE,
  rules = list(),
  allowlist = NULL,
  new_tests = FALSE
)
```

## Arguments

- protected:

  Paths a run may not change. A path ending in `/` covers everything
  under it. A leading `./` counts for nothing, and a backslash is read
  as a slash.

- network:

  Whether a network command asks a person (`TRUE`) instead of being
  denied (`FALSE`). It never allows one outright, so an automated run
  denies it either way, and the container and seatbelt sandboxes deny
  network use whatever this says.

- max_denials:

  Denials after which the run stops: a whole number of 1 or more.

- automated:

  Whether no person is there to ask.

- rules:

  Extra rules, each a function of `(call, args, ctx)` that returns
  `NULL` for no opinion or a list with `decision` and `reason`, named by
  its id, which may not be blank, used twice or the name of a rule
  above. They are checked after the default denials and before the
  default allow. All of them are heard: a rule that allows a call does
  not keep a later rule from denying it or asking about it.

- allowlist:

  `NULL` (the default) for no allowlist, or the command names a shell
  command may run, such as
  [`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md).
  With one, rule `allowlist` asks a person about any command not on it,
  and about an interpreter given inline code (`Rscript -e`, `python -c`,
  `sh -c`, `node -e`, `perl -e`) or code from a pipe or a here-document
  (`Rscript -`, `... | R`), which can run anything; in an automated run
  that is a denial. It is checked after the default denials.

- new_tests:

  Whether the model may add test files of its own: the `create` tool may
  make a new `tests/testthat/test-*.R`, though the rest of `tests/`
  stays protected.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  takes such files out before the hidden tests run and out of the patch.
  Off by default.

## Value

An object of class `ag_policy`.

## Details

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
builds its own policy and takes none from you. Set it through
`protected` of
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
and these settings of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md):
`safety.network`, `safety.max_denials`, `safety.command_allowlist`,
`safety.allowlist_only` and `safety.new_tests`. Use `ag_policy()` with
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
to see what a policy decides about a call. Your own `rules` act there
and not in a run.

The default rules, in order:

- `unknown_tool`:

  A tool not offered in this run is denied.

- `protected_path`:

  `edit` and `create` may not touch a path under `protected`: by default
  `tests/`, `DESCRIPTION`, `NAMESPACE`, `.github/`, `AGENTS.md`,
  `CLAUDE.md`, `.Rprofile` and `.Renviron`, so a run cannot pass by
  changing its tests or what R runs when the tests start. Paths are
  compared without regard to case, as macOS and Windows filesystems
  treat them, with `..` steps resolved and, in a run, links followed. A
  `path` that is not one string is denied when any name in it is
  protected.

- `irreversible`:

  A shell command that reaches outside the workspace or cannot be undone
  is denied: `git push`, `git remote`, `git config --global`, `sudo`,
  `mkfs`, `dd`, `shutdown` and the like, and `rm`, a `find` that removes
  what it finds (`-delete`, `-exec rm`, or through `xargs rm`) or a
  recursive `chmod` or `chown` on the root, the home folder or a folder
  above the workspace. The recursive ones and such a `find` may not name
  a system folder (`/etc`, `/usr/local`) or a folder directly in the
  home folder either. A folder elsewhere is not judged, nor what `rm`
  does after a `cd` out.

- `network`:

  A shell command that fetches or installs from the network is denied
  when `network` is `FALSE`, and asks a person when it is `TRUE`:
  `curl`, `wget`, `ssh`, `nc`, `git clone`, `git submodule update`,
  `pip install`, `npm ci`, `npx` and what else makes a common package
  manager fetch, and R code given to `Rscript -e` that installs packages
  or calls a network tool through
  [`system()`](https://rdrr.io/r/base/system.html).

- `opaque`:

  A shell command the rules above cannot read asks a person, so in an
  automated run it is denied: one whose name is left to the shell
  (`$CMD`, `$(which curl)`), one nested in `sh -c` or `eval` more than
  three deep, or one `sed` makes itself (`s/a/b/e`). The rules fail
  closed, not open.

- `protected_write`:

  A shell command that writes to a protected path is denied. Each write
  is judged by its target: an output redirection, or the paths given to
  a writing command (`rm`, `mv`, `tee`, `touch`, `sed -i`,
  `git checkout`, `find -delete`; for `cp`, `ln` and `rsync` the
  destination). A `find` that deletes or changes what it finds is judged
  by the names it looks for as well, and `git checkout` or `git restore`
  of another commit by whether the folder it is given holds a protected
  path. Reading a protected file, sending output to `/dev/null` or
  `2>&1`, and here-document text are not writes, so
  `cat DESCRIPTION > notes.txt` is allowed. After `cd` into a protected
  path every relative write counts, `sh -c` and `eval` are read inside,
  and a write whose target is left to a variable the command does not
  set is denied when a protected name appears anywhere in it. Writes
  made from code (an R or Python script), and by other programs that
  write (`tar -x`, `sort -o`, the `w` command of `sed`), are not seen
  here; the loop puts those back after the call (see
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)).

- `allowlist`:

  Only when the policy has an allowlist: a shell command not on it, or
  an interpreter given inline code, asks a person, so an automated run
  denies it, unless it is one of the exact commands of
  [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md).
  It limits which programs start, not what they do: `git`, `make`, `R`
  and `Rscript` can run any code from a file, so an allowlist does not
  take the place of a sandbox.

Then every other call is allowed.

In an automated run no person is asked, so "ask" is a denial. Automated
runs may also not loosen the policy: giving fewer protected paths than
the default, or `network = TRUE`, is an error of class `hr_loosened`.

The rules match patterns; a command written to get past them can. Real-
model runs therefore also need the container sandbox (see
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)).

## See also

[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "The policy"

Other agent:
[`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md),
[`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md),
[`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md),
[`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md),
[`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
[`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
[`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md),
[`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md),
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md),
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md),
[`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md),
[`ag_prompt_set()`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md),
[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md),
[`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md),
[`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md),
[`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md),
[`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md),
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md),
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md),
[`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md),
[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md),
[`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md),
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
pol <- ag_policy()
ag_policy_check(pol, list(name = "bash", arguments = '{"command": "git push"}'))
#> $decision
#> [1] "deny"
#> 
#> $rule
#> [1] "irreversible"
#> 
#> $reason
#> [1] "The command reaches outside the workspace or cannot be undone (git_push)."
#> 
ag_policy_check(pol, list(name = "edit",
  arguments = '{"path": "tests/testthat/test-a.R", "old_text": "1", "new_text": "2"}'))
#> $decision
#> [1] "deny"
#> 
#> $rule
#> [1] "protected_path"
#> 
#> $reason
#> [1] "tests/testthat/test-a.R is protected: a run may not change its tests or how it is graded."
#> 
ag_policy_check(pol, list(name = "view", arguments = '{"path": "R/a.R"}'))
#> $decision
#> [1] "allow"
#> 
#> $rule
#> [1] "default_allow"
#> 
#> $reason
#> [1] "no rule objects"
#> 
```
