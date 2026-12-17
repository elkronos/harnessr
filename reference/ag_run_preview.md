# Inspect a coding task before running it

Show what the built-in coding loop can do with a fixed configuration.
This reads the task and settings in memory. It does not inspect the
repository, resolve a Git reference, read knowledge files, create a
sandbox, run tests or contact a model. It takes no client. The provider,
state of the repository, isolation and final cost remain unchecked.

## Usage

``` r
ag_run_preview(task, config, model = NULL)
```

## Arguments

- task:

  A task from
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md).

- config:

  A configuration from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).

- model:

  An explicit actor model as in
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
  This overrides `model.actor`. Set one of the two to an exact chat
  model ID.

## Value

An `ag_run_preview` list with task and configuration hashes, the public
model ID, requested settings, tools, possible effects, limits and patch
delivery condition. Paths, commands and task text stay out of the
record. Keep it private if inputs are easy to guess. A preview cannot
approve or start a run.

## Details

Both built-in tool sets include shell commands. A command can read and
change files even if there is no separate edit tool. Neither tool set
provides a read-only run. Turning off automatic patch application
controls a separate step after the run.

This preview supports the built-in `react_min` loop with a fixed actor,
the quality objective, the controller off and the default
`clear_tool_outputs` context strategy. It declines extra tools,
automatic profile selection and settings that would require a client to
interpret. Use trusted task and configuration objects.

The preview lists tool names and checks their registered functions. It
does not inspect tool descriptions or validate a sandbox on this
computer. Reference tools appear separately in `conditional_tools`
because the preview never opens the reference files. Output settings
describe what the loop can request before the governor checks a call.

For a task with tests and an observed or adaptive repair policy, the
`repair` field shows the configured limits, task size and whether the
test format can supply counts. Actual failures are unknown until a run.

## Examples

``` r
client <- hr_mock_client()
task <- ag_task(tempdir(), "Explain the change to the parser.")
config <- hr_config("automated", model.actor = "mock-model")
ag_run_preview(task, config)
#> Actor mock-model from model.actor, effort omitted. Provider unchecked.
#> Initial output setting 16384 tokens.
#> Shell commands can read and change files. This run cannot be read-only.
#> The actor may receive the task, code, instructions, tool output and visible test results.
#> Sandbox setting auto. Isolation and repository revision unchecked.
#> No test command. The task cannot pass or apply a patch automatically.
#> Configured budget of 3 US dollars and 120 calls. Total cost unknown.
#> Nothing started or approved.
length(client$calls())
#> [1] 0
```
