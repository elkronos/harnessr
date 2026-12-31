# Check that task prompts state what their hidden tests need

`ag_task_set_review()` reads each task of a set and finds what its
hidden tests need that its prompt never states, in two ways:

- interface check:

  Always, and free: the functions and arguments the task's solution adds
  (found by parsing the code under `R/` at the task's start and after
  the solution) that the hidden tests use and the prompt does not name.
  Code is parsed, never run.

- model review:

  Only when `client` is given: a model reads the prompt and the hidden
  tests and lists what the tests require that a careful developer could
  not tell from the prompt, as names, exact wording or behaviour. One
  call per task, under a cap of `max_usd`.

## Usage

``` r
ag_task_set_review(
  set,
  repo,
  apply = c("none", "tag", "state"),
  client = NULL,
  model = NULL,
  max_usd = 1,
  name = set$name,
  max_test_tokens = NULL,
  max_output = 4000L
)
```

## Arguments

- set:

  An
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
  usually from
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md).

- repo:

  The repository its tasks run on.

- apply:

  `"none"` (the default) to report only, `"tag"` or `"state"`.

- client:

  A client for the model review, or `NULL` (the default) for none.
  Nothing is sent to a model without one.

- model:

  The model for the review.

- max_usd:

  The most the review may spend, in US dollars.

- name:

  The name of the returned set.

- max_test_tokens:

  The most tokens of a task's hidden tests the model review sends,
  counted with
  [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md).
  `NULL` (the default) sends what the model's window leaves, from
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md).
  A number sends at most that many, and never more than the window
  leaves. Earlier versions cut at 40,000 characters, about 10,000
  tokens.

- max_output:

  The most tokens a review's reply may have. The default is 4000.

## Value

A list of class `ag_task_review` with `review`, a data frame with one
row per task (`id`, `interface_checked`, whether the repository and
solution were available to compare, `unstated`, the names the interface
check found unstated, joined with `"; "`, `model_findings`, the model's
items as `kind: detail` joined with `"; "`, `""` when the review found
nothing, and `NA` when there was no review; `review_error`, `NA` or why
a review is missing, such as a failed call or a request the secret guard
(`hr_options(secret_guard = TRUE)`) held back; `tags`, the tags given;
`tests_cut`, `TRUE` when the model read only part of the hidden tests,
`FALSE` when it read them all and `NA` when no review was read; and
`tests_chars` and `tests_chars_sent`, the characters of hidden tests the
task has and the model was sent, `NA` when nothing was sent), `set`, the
set with `apply` applied, `spent_usd` (`NA` when the model has no
registered price, so the cost is not known) and `stopped`, `TRUE` when
the cap or another limit stopped the review early (`review_error` says
which). `decided_by` names what judged the prompts: the rule
`ag_task_interface`, and the model when one was asked.

## Details

With `apply = "tag"`, a task with an unstated name is tagged
`"unstated_names"`, and model findings tag `"unstated_names"`,
`"exact_wording"` or `"unstated_behaviour"`. With `apply = "state"`, the
names the interface check found are written into the prompt instead (a
sentence before the closing one), and the tag stays only for names the
model found and the check did not. A tag the task already had, such as
one from
[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
is taken off when its names are written in, or when neither the check
nor the model finds an unstated name. A model's findings never change a
prompt: they are not checked against the code, so a person reads them.
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
reports tagged tasks apart.

A task without `source$solution` (a toy task) is not checked.

The model review sends a task's hidden tests whole when they fit the
model's context window, after the prompt and `max_output` tokens for the
reply. Tests that do not fit are cut, and the row says so: `tests_cut`
is `TRUE`, and `tests_chars_sent` of `tests_chars` characters were read.
A review of cut tests that found nothing is not a clean review: the part
the model never saw was not checked.
[`print()`](https://rdrr.io/r/base/print.html) counts those reviews.

## See also

[`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md),
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md),
section "Task sets"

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
[`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md),
[`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md),
[`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md),
[`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md),
[`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md),
[`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md),
[`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
[`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md),
[`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md),
[`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md),
[`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md),
[`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)

## Examples

``` r
# A small repository, a task and an offline scripted model.
source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
writeLines("test_that('g doubles', expect_equal(g(2), 4))",
           file.path(repo, "tests", "testthat", "test-b.R"))
git("add", "-A")
git("commit", "--quiet", "--no-verify", "-m", "Add a function that doubles")
set <- ag_mine_tasks(repo, "mine")

# The tests call g(), a name the task never states.
ag_task_set_review(set, repo)$review[, c("id", "unstated")]
#>            id unstated
#> 1 c2123d4e2cd      g()
fixed <- ag_task_set_review(set, repo, apply = "state")$set
```
