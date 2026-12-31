# The seatbelt profile for a workspace

`ag_seatbelt_profile()` writes the profile the `"seatbelt"` sandbox runs
each command under: every network operation denied, writes allowed only
in `write`, and reads of `deny_read` denied. It returns the profile as
text, in the form `sandbox-exec -p` takes.

## Usage

``` r
ag_seatbelt_profile(
  write,
  deny_read = file.path(path.expand("~"), .ag_seatbelt_deny_read)
)
```

## Arguments

- write:

  Folders a command may write in.

- deny_read:

  Files and folders a command may not read. By default the files under
  your home folder that usually hold credentials, such as `.Renviron`,
  `.ssh` and `.aws`.

## Value

The profile, one string.

## See also

[`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "The seatbelt sandbox"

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
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md),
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
cat(ag_seatbelt_profile(tempdir()))
#> (version 1)
#> (allow default)
#> (deny network*)
#> (deny file-write*)
#> (allow file-write*
#>   (subpath "/tmp/RtmpDgDZ3q")
#>   (literal "/dev/null") (literal "/dev/tty") (literal "/dev/dtracehelper")
#>   (regex #"^/dev/fd/"))
#> (deny file-read*
#>   (subpath "/home/runner/.Renviron")
#>   (subpath "/home/runner/.Rprofile")
#>   (subpath "/home/runner/.netrc")
#>   (subpath "/home/runner/.git-credentials")
#>   (subpath "/home/runner/.ssh")
#>   (subpath "/home/runner/.aws")
#>   (subpath "/home/runner/.config/gh")
#>   (subpath "/home/runner/.docker")
#>   (subpath "/home/runner/.gnupg")
#>   (subpath "/home/runner/.npmrc")
#>   (subpath "/home/runner/.pypirc")
#>   (subpath "/home/runner/Library/Keychains"))
```
