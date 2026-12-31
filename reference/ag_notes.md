# Notes that later runs can look up

`ag_notes()` opens a folder of notes about one repository, and makes it
the first time. A note is one short fact, with the files it is about and
where it came from.
[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md)
has a model draw notes from finished runs, and `ag_notes_add()` keeps
one you write. `ag_notes_review()` lists them, `ag_notes_accept()`
accepts those you agree with, and `ag_notes_remove()` deletes notes.
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md)
gives the accepted ones to a run.

## Usage

``` r
ag_notes(dir, repo = NULL, accept = NULL, max_notes = NULL)

ag_notes_add(notes, text, files = character(0), by)

ag_notes_review(notes)

ag_notes_accept(notes, ids, by)

ag_notes_remove(notes, ids = NULL, run = NULL)

# S3 method for class 'ag_notes'
print(x, ...)
```

## Arguments

- dir:

  The folder of the notes.

- repo:

  The repository they are about. Needed the first time. Give it again
  when the repository has moved.

- accept:

  Who accepts a proposed note: `"person"`, or `"tests_passed"` for the
  rule above. `NULL` keeps what the folder has, `"person"` at first.

- max_notes:

  The most accepted notes to keep, or `NULL` for what the folder has,
  100 at first. A lower number takes effect at once: the oldest notes
  the rule accepted are deleted until the rest fit. Notes a person
  accepted stay, and a message says that they are above the limit.

- notes:

  What `ag_notes()` returned.

- text:

  The note: one fact, at most 300 characters.

- files:

  The files it is about, as paths in the repository. When one changes,
  the note is stale. A note without files is never stale. For a note
  that depends on a package's version, name the file that sets it, such
  as `DESCRIPTION` or `renv.lock`.

- by:

  Who decided: a name, or an
  [`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md).

- ids:

  The ids of notes, from `ag_notes_review()`.

- run:

  The id of a run. Every note from it is removed.

- x:

  An `ag_notes`.

- ...:

  Ignored.

## Value

`ag_notes()`: an object of class `ag_notes`. `ag_notes_review()`: a data
frame with a row for each note: `id`, `text`, `files`, `status`
(`"waiting"` or `"accepted"`), `stale` (whether a file it is about has
changed at the repository's `HEAD`), `accepted_by`, `run`, `task`,
`run_status`, `commit` and `added`. The others: `notes`, invisibly.
Accepting a stale note says that it still holds, and it is then compared
with the files as they are now.

## Details

Nothing reads the notes until you put that folder in a configuration. A
model looks notes up when it needs them. They are never added to its
instructions.

## Accepting without review

Text from a repository can influence a note, and a note is read by later
runs, so a bad one can mislead them all. Your review is the main guard.
`accept = "tests_passed"` gives it up: a note is then accepted when the
run it came from passed its tests. That shows the change worked, not
that the note is true. Such a note names the rule, not you, as who
accepted it. At most `max_notes` are kept, and the oldest the rule
accepted go first. `ag_notes_remove(run = )` takes back all that came
from one run.

## See also

[`ag_notes_propose()`](https://elkronos.github.io/harnessr/reference/ag_notes_propose.md),
[`ag_notes_folder()`](https://elkronos.github.io/harnessr/reference/ag_notes_folder.md),
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md),
section "Notes from earlier runs"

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
repo <- tempfile("repo-")
dir.create(repo)
writeLines("f <- function(x) x", file.path(repo, "f.R"))
git <- function(...) system2("git", c("-C", shQuote(repo), ...), stdout = TRUE)
git("init", "-q")
#> character(0)
git("add", ".")
#> character(0)
git("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")
#> character(0)
notes <- ag_notes(tempfile("notes-"), repo)
ag_notes_add(notes, "f() is called with numbers only.", "f.R", by = "me")
ag_notes_review(notes)[, c("text", "files", "status", "stale")]
#>                               text files   status stale
#> 1 f() is called with numbers only.   f.R accepted FALSE
# Then: hr_config("automated", knowledge.sources = folder)
folder <- ag_notes_folder(notes, tempfile("for-runs-"))
unlink(repo, recursive = TRUE)
```
