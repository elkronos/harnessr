# Prepare a sandbox for a run

`ag_sandbox()` makes a fresh workspace from a git repository at a commit
and returns a sandbox the agent's tools run in. Your repository is read
with `git archive`; nothing in it is changed, and untracked files are
not copied. `git archive` leaves out files marked `export-ignore` in
`.gitattributes` and fills in those marked `export-subst`; a warning of
class `ag_altered_workspace` names them.

## Usage

``` r
ag_sandbox(repo, ref = "HEAD", kind = "copy", dir = NULL, ...)
```

## Arguments

- repo:

  A folder inside a git repository.

- ref:

  The commit to start from. `"HEAD"` by default.

- kind:

  `"copy"`, `"container"` or, on macOS, `"seatbelt"`, or the name of a
  sandbox you registered with `hr_register("sandbox", ...)`.
  `"seatbelt"` is the copy workspace with each command run under macOS's
  `sandbox-exec` (see
  [`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md)):
  no network, no writes outside the workspace, and no reads of the files
  that usually hold credentials. It does not hide the rest of the
  machine, so like `"copy"` it is for offline clients only. A plain
  `mktemp` fails there, since on macOS it does not use `TMPDIR`: write
  `mktemp "$TMPDIR/x.XXXXXX"`.

- dir:

  Where to make the sandbox. A new temporary folder by default.

- ...:

  Passed to the sandbox's own function. For `"container"`: `image`;
  `memory`, the memory limit (`"4g"` by default); `cpus`, a CPU limit
  (none by default); and `measure`, whether each command reports the
  most memory it used (see
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)).
  A command the container kills for running out of memory has status
  `"error"` and `oom = TRUE` in its result.

## Value

An object of class `ag_sandbox`. Its fields: `root` (the workspace),
`base` (the commit), `kind` and `isolates`; its functions:
`exec(argv, timeout, parse)`, `read(path)`, `write(path, text)`,
`exists(path)`, `files()`, [`diff()`](https://rdrr.io/r/base/diff.html),
`reset(patch)`, `rebase(message)` (make the workspace as it stands the
base later diffs are taken against), `ignored(paths, leftovers)` and
`dispose()`. [`diff()`](https://rdrr.io/r/base/diff.html) is built with
`git add -A`, so a new file that a `.gitignore` in the workspace covers
is in the workspace but not in the diff, and `reset()` leaves it where
it is: `ignored()` lists those files (all of them, or those under
`paths`), so a caller can tell when the patch and the workspace differ
([`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
records them as `ignored_files`). A folder in the workspace that is a
git repository of its own (a command ran `git init` there) is taken as
plain files: its files are in the diff and under the protected-path
check like any others, and its `.git` folder is left out. `read()`
returns a file's bytes as they are, and
[`write()`](https://rdrr.io/r/base/write.html) takes text or a raw
vector, so a file that is not UTF-8 comes back from a read and a write
unchanged. A file with a NUL byte cannot be one string: `read()` stops
with an error of class `ag_not_text`, and `read_raw(path)` returns any
file's bytes as a raw vector. The user's own git ignore file
(`core.excludesFile`, by default `~/.config/git/ignore`) is never read,
so it hides nothing. With `leftovers = TRUE` `ignored()` also lists what
the harness itself keeps out of a patch: the files a test run leaves
behind at the root of the workspace (`.RData`, `.Rhistory`, an `.Rcheck`
folder, testthat's `_problems/` and `testthat-problems.rds` under
`tests/testthat/`) and its own `.harnessr/` folder. Those names are left
out at the root only: a file of the same name deeper in the workspace is
in the diff. A container sandbox also has `resources`: its limits and
its machine's CPUs and memory, which
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
keeps in `run.json`.

## Details

`"copy"` runs commands on this machine, with the credential variables
hidden (see
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md))
and `HOME` pointed at an empty folder. It does not stop network use or
reads by absolute path, so
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
allows it only with an offline client. `"container"` runs each command
in a container with no network and a read-only root, the workspace its
only writable mount; it needs a running Docker daemon, such as colima,
and the image
[`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
builds.

## See also

[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md),
section "Sandboxes"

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
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
sb <- ag_sandbox(repo)
sb$files()
#> [1] "DESCRIPTION"                  "NAMESPACE"                   
#> [3] "R/a.R"                        "tests/testthat/helper-load.R"
#> [5] "tests/testthat/test-a.R"     
sb$write("NOTES.txt", "a note")
cat(sb$diff())
#> diff --git a/NOTES.txt b/NOTES.txt
#> new file mode 100644
#> index 0000000..4fb6e84
#> --- /dev/null
#> +++ b/NOTES.txt
#> @@ -0,0 +1 @@
#> +a note
#> \ No newline at end of file
sb$dispose()
```
