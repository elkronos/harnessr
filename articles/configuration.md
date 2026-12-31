# Run configuration: profiles, caps and who sets what

A coding-agent run reads every setting from one object, the run
configuration that
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
builds. It holds each setting’s value, the evidence behind its default
and who may change it.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
takes it as `config`, records its hash in `run.json`, and the run’s
caps, policy and options all come from it. A configuration wins over
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
for the run it is handed to.

[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
shows a run, and
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
covers the policy and sandboxes these settings control.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

## Your first configuration

Name a profile, then the settings you want to change. Everything else
keeps its default:

``` r

config <- hr_config("automated", repair.rounds = 2, caps = list(usd = 1, minutes = 10))
config$values[c("repair.rounds", "budget.max_usd", "budget.max_wall_clock_s")]
#> $repair.rounds
#> [1] 2
#> 
#> $budget.max_usd
#> [1] 1
#> 
#> $budget.max_wall_clock_s
#> [1] 600
```

Pass it to
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md).
`"automated"` is the profile for a run you do not watch. These are the
settings to look at first:

| Setting | Default | Change it when |
|----|----|----|
| the caps, by short name in `caps` | 3 US dollars, 30 minutes, 100 steps, 120 calls, 2 million tokens | a task needs more, or you want to risk less ([Caps](#caps)) |
| `repair.rounds` | 3 | failed tests should go back to the model more often, or less |
| `safety.sandbox_memory` | 4 | your tests need more memory than 4 GB, or you want several runs at once. An automated run may only lower it: to raise it, use `ag_run(memory = "8g")` |
| `tools.extra` | none | the model should call a read-only function of yours (“A read-only tool for the coding agent” in [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)) |
| `verifier.extra` | none | you want a second opinion on a change that passed (“A verifier of your own” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)) |

To learn whether a change helps on your tasks, compare the two
configurations as arms of an experiment
([`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)).

## Profiles

A configuration starts from one of three profiles:

- `"laptop"`, the default: a person runs the agent and watches it. The
  policy may ask that person about a call (through
  `ag_run(approve = )`), and you may loosen a safety setting on purpose.
- `"automated"`: nobody watches. The policy asks nobody, so a call that
  would need a person is denied, and a setting marked tighten-only may
  only be made stricter.
- `"scale"`: automated too, and it sets `safety.sandbox` to
  `"container"`. That is a starting value, not a floor: `safety.sandbox`
  is not tighten-only, so `hr_config("scale", safety.sandbox = "copy")`
  is accepted.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  refuses the copy sandbox for a real model under every profile, so the
  copy runs offline clients only.

[`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md)
lists what a profile changes from the defaults:

``` r

hr_config_profile("laptop")
#> list()
hr_config_profile("automated")
#> list()
hr_config_profile("scale")
#> $safety.sandbox
#> [1] "container"
```

The `"automated"` profile changes no value. Its caps are the same as the
laptop’s, because every cap is on by default under every profile. What
it changes is how the values are checked and how the run behaves: the
object records `automated = TRUE`, validation refuses a looser value,
and the policy runs with nobody to ask.

``` r

hr_config_diff(hr_config("laptop"), hr_config("automated"))
#>     setting     a    b
#> 1 automated FALSE TRUE
hr_config("automated")$automated
#> [1] TRUE
```

## Building a configuration

[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
lays its sources in order, each winning over the one before:

1.  the profile;
2.  `overlay`, a named list of settings for a model;
3.  `caps`, several budget caps by short name;
4.  your own settings, by name in `...`.

``` r

cfg <- hr_config("automated", repair.rounds = 2L, tools.catalog = "bash_only")
cfg$values$repair.rounds
#> [1] 2
cfg$set
#> [1] "repair.rounds" "tools.catalog"
```

[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
keeps the overlay in `$overlay`, so a measured profile applied later
lays it on again (see “Objectives and measured profiles” below).

Every value is checked against its setting’s type and range, and a name
the schema does not know is an error. `$set` names the settings the
profile, the overlay or you gave.

One setting was renamed: `safety.auto_approve` is now
`safety.unattended`. The old name still works and warns with class
`hr_setting_renamed`.

A setting that is inactive still counts in the configuration hash. An
example is `repair.patience` under the default
`repair.policy = "fixed"`, which ignores it (“When to stop retrying” in
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)).
Leave inactive settings at their defaults when you compare runs.

## Who may change a setting

Each setting declares who may change it:

- `"user"`: you, in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  or in an overlay. Most settings are this.
- `"locked"`: only you, by name in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).
  An overlay that sets one is an error of class `hr_locked_setting`, so
  a model’s overlay file cannot turn it on. A registered profile that
  holds one is refused when it is registered. The locked settings are
  `context.restate_task`, `tools.omit`, `repair.policy`,
  `repair.patience`, `repair.proposals`, `improve.propose_tools`,
  `params.model_may_set`, `params.model_bounds`, `safety.sandbox_image`
  and `safety.allowlist_only`.
- `"llm_within_bounds"`: you, and the model during a run, inside bounds
  you give (see “Settings a model may change” below). Only
  `context.trigger_fraction` is marked this way.

``` r

tryCatch(hr_config("automated", overlay = list(params.model_may_set = TRUE)),
         hr_locked_setting = function(e) conditionMessage(e))
#> [1] "params.model_may_set is locked: a model's overlay may not set it; set it in hr_config() yourself."
```

Some settings also declare which direction is safer. These are the
tighten-only settings:

| Setting                       | Default | Safer direction |
|-------------------------------|---------|-----------------|
| `safety.network`              | `FALSE` | lower (off)     |
| `safety.apply_patch`          | `FALSE` | lower (off)     |
| `safety.new_tests`            | `FALSE` | lower (off)     |
| `safety.max_denials`          | 5       | lower           |
| `safety.sandbox_memory`       | 4       | lower           |
| `safety.sandbox_cpus`         | `Inf`   | lower           |
| `safety.command_allowlist`    | `FALSE` | higher (on)     |
| `safety.unattended`           | `FALSE` | higher (on)     |
| `safety.mask_secrets`         | `TRUE`  | higher (on)     |
| `safety.secret_guard`         | `TRUE`  | higher (on)     |
| `context.restate_constraints` | `TRUE`  | higher (on)     |

Under `"laptop"` you may set any of them either way. Under `"automated"`
and `"scale"`, a value on the loose side of the default is an error of
class `hr_loosened`, and so is a value looser than one the profile
itself sets:

``` r

tryCatch(hr_config("automated", safety.network = TRUE),
         hr_loosened = function(e) conditionMessage(e))
#> [1] "`safety.network` may only be made lower than its default (FALSE) here."
hr_config("automated", safety.max_denials = 2L)$values$safety.max_denials
#> [1] 2
hr_config("laptop", safety.network = TRUE)$values$safety.network
#> [1] TRUE
```

An automated run is always treated as unattended, whatever
`safety.unattended` says. Under `"laptop"`, `safety.unattended = TRUE`
removes the person: every call the policy would ask about is denied, and
nothing approves a call on its own.

harnessr keeps caps on, the network off and the tighten-only rule
whatever a measurement shows: they are design choices.

`safety.network = TRUE` makes a network command ask a person instead of
being denied. It never opens the sandbox (“Only stricter when automated”
in
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)).
`safety.apply_patch = TRUE` applies the patch to your own tree only when
the run ends `"passed"`.

## Caps

Five caps bound every run, and all five are on by default:

| Setting                   | Short name in `caps` | Default          |
|---------------------------|----------------------|------------------|
| `budget.max_steps`        | `steps`              | 100 loop steps   |
| `budget.max_usd`          | `usd`                | 3 US dollars     |
| `budget.max_wall_clock_s` | `minutes`            | 1800 seconds     |
| `budget.max_calls`        | `calls`              | 120 model calls  |
| `budget.max_tokens`       | `tokens`             | 2 million tokens |

[`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md)
turns them into the
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
the run counts every step on, so whichever cap comes first stops the
run, as `"budget"`:

``` r

cfg <- hr_config("automated", caps = list(usd = 1, minutes = 10))
hr_config_governor(cfg)
#> <hr_governor>
#>   max_calls:         120
#>   max_cost_usd:      $1
#>   max_tokens_total:  2000000
#>   max_output_tokens: none
#>   allowed_models:    any
#>   allow_unpriced:    TRUE
#>   max_steps:         100
#>   max_wall_clock_s:  600
```

`caps` takes short names, and `minutes` is turned into seconds. Setting
a cap both in `caps` and by name is an error.

### Switching a cap off

A cap goes off only when you set it to `Inf` (or `"off"` in `caps`) in
the call. `caps = "off"` switches all five off. The configuration lists
what is off in `$caps_off`, and its print says so on the second line:

``` r

uncapped <- hr_config("laptop", budget.max_steps = Inf)
uncapped$caps_off
#> [1] "budget.max_steps"
cat(format(uncapped)[1:2], sep = "\n")
#> <hr_config 0.3> profile laptop, hash 19c9bdfefb1e
#> Caps switched off: budget.max_steps
hr_config("laptop", caps = "off")$caps_off
#> [1] "budget.max_steps"        "budget.max_usd"         
#> [3] "budget.max_wall_clock_s" "budget.max_calls"       
#> [5] "budget.max_tokens"
```

No profile switches a cap off. A run with a real model also needs a
dollar cap:
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
refuses to start with `budget.max_usd = Inf`, with an error of class
`ag_unsafe`, unless you pass `allow_uncapped = TRUE` yourself
([`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
takes the same argument). The run file that
[`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
reads has no field for it. Offline clients spend nothing, so the check
does not apply to them.

``` r

real <- hr_client(model = "gpt-4o", api = "chat")
task <- ag_task(tempdir(), "Anything.", id = "never-starts")
tryCatch(ag_run(task, real, hr_config("automated", budget.max_usd = Inf)),
         ag_unsafe = function(e) conditionMessage(e))
#> [1] "A run with a real model needs a dollar cap: set budget.max_usd in the configuration, or pass allow_uncapped = TRUE to run without one."
```

The check runs before the run starts, so nothing was sent.

A real model with no registered price is refused in the same way, since
the dollar cap cannot hold a cost nobody can work out. Register the
price with
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
or pass `allow_uncapped = TRUE`. The run then records
`usd_cap_unenforced`, its `spent_usd` is `NA`, and `spent_known_usd`
holds what is known.

A run with a cap off says so in three places: `run.json` and
`result.json` list it under `caps_off` (and `run.json` sets `uncapped`
when a real-model run had no dollar cap), the trace holds a cap event
that
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
shows as a choice the person made, and the run’s report prints “Caps
switched off” above its table.
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
also lists a cap that a model’s overlay raised, a dollar cap that could
not be enforced because the model has no price, and a safety setting
that was loosened.

## Settings for requests, search and instructions

These settings rarely need a change. This is the one guide that
describes them:

| Setting | Default | What it does |
|----|----|----|
| `model.summarizer` | none | the model that writes summaries when `context.strategy` asks for them; none means the coding model |
| `loop.max_tool_retries` | 3 | malformed tool calls in a row before the run ends as `"guard"`; 0 and 1 both end it at the first |
| `tools.search_max_hits` | 100 | matching lines `search` returns before it says there are more |
| `knowledge.max_tokens` | 4000 | the most tokens one `read_knowledge` call returns |
| `instructions.precedence` | `"none"` | what the model is told wins when the task and the repository’s instruction files disagree: `"task_first"`, `"project_first"`, or no line about it |
| `safety.data_framing` | `FALSE` | adds a line to the system prompt that says content is data, not instructions ([`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md)) |
| `transport.max_retries` | the client’s | how often a failed request is sent again |
| `transport.timeout_s` | the client’s | seconds one request may take |
| `transport.cache_ttl` | `"client"` | how long the provider keeps the prompt cache: `"5m"`, `"1h"` or `"none"` |
| `transport.cache_marks` | `"client"` | what the prompt cache holds: `"both"` the opening and the conversation, or the opening alone with `"prefix"` |

The four `transport.` settings change the client for the length of a
run. Left alone, they keep what you gave
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md).
The two for the prompt cache act on the Messages API only.

`safety.data_framing` has not been measured here. The line may help a
model ignore instructions planted in a file. It is a request to the
model and stops nothing by itself; the policy and the sandbox do that.

## Settings a model may change

By default a model changes no setting. You may allow it, for testing,
with two locked settings: `params.model_may_set = TRUE` and
`params.model_bounds`, which names each setting the model may change and
its bounds. A number gets `c(low, high)`; a choice gets the values
allowed. Each setting must be marked `llm_within_bounds`, and the bounds
must sit inside the setting’s own range:

``` r

cfg <- hr_config("automated", params.model_may_set = TRUE,
                 params.model_bounds = list(context.trigger_fraction = c(0.6, 0.8)))
cfg$values$params.model_bounds
#> $context.trigger_fraction
#> [1] 0.6 0.8
tryCatch(hr_config("automated", params.model_may_set = TRUE,
                   params.model_bounds = list(repair.rounds = c(0, 2))),
         error = function(e) conditionMessage(e))
#> [1] "params.model_bounds names repair.rounds, which a model may not set. It may: context.trigger_fraction."
```

With both set, the model gets a `set_parameter` tool. It names a
setting, a value and a reason; a value outside the bounds comes back as
text and changes nothing. Each change is a `"parameter"` event that
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
shows, with the model as the actor. Safety, budget, verifier, repair,
guard and `params` settings are never offered, whatever the bounds say,
and `run.json` records `model_may_set`.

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
task <- ag_task(repo, "Make f() add one.", test = "testthat", id = "add-one")
call <- function(id, name, ...) {
  list(id = id, name = name, arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
}
model <- hr_script_client(list(
  list(reply = "", tool_calls = list(call("p1", "set_parameter",
    setting = "context.trigger_fraction", value = 0.8, reason = "The task is small."))),
  list(reply = "", tool_calls = list(call("c1", "edit", path = "R/a.R",
                                          old_text = "x + 0", new_text = "x + 1"))),
  "Done."))
res <- ag_run(task, model, cfg, model = "mock-model", run_dir = tempfile("run-"))
res$status
#> [1] "passed"
hr_decisions(res$trace)[, c("point", "choice", "actor", "reason")]
#>               point                                   choice   actor
#> 1             setup                 model.actor = mock-model    user
#> 2             setup          model.effort = provider_default harness
#> 3             setup                    model.thinking = auto harness
#> 4             setup            model.thinking_history = keep harness
#> 5             setup                    loop.kind = react_min harness
#> 6             setup         tools.catalog = bash_plus_atomic harness
#> 7             setup                       tools.extra = none harness
#> 8             setup             tools.view_unchanged = FALSE harness
#> 9             setup    context.strategy = clear_tool_outputs harness
#> 10            setup           context.trigger_fraction = 0.7 harness
#> 11            setup                    verifier.kind = tests harness
#> 12            setup                        repair.rounds = 3 harness
#> 13            setup                    safety.sandbox = copy harness
#> 14            setup                   budget.max_steps = 100 harness
#> 15            setup                       budget.max_usd = 3 harness
#> 16            setup           budget.max_wall_clock_s = 1800 harness
#> 17            setup                   budget.max_calls = 120 harness
#> 18            setup              budget.max_tokens = 2000000 harness
#> 19            setup        oversight.self_confidence = FALSE harness
#> 20        parameter context.trigger_fraction from 0.7 to 0.8   model
#> 21 guard: test_gate                                   passed harness
#>                reason
#> 1   from the argument
#> 2    from the default
#> 3    from the default
#> 4    from the default
#> 5    from the default
#> 6    from the default
#> 7    from the default
#> 8    from the default
#> 9    from the default
#> 10   from the default
#> 11   from the default
#> 12   from the default
#> 13   from the default
#> 14   from the default
#> 15   from the default
#> 16   from the default
#> 17   from the default
#> 18   from the default
#> 19   from the default
#> 20 The task is small.
#> 21          1 passed.
```

## Objectives and measured profiles

`objective.goal` says what a run optimises. `"quality"`, the default, is
the reference configuration and uses no profile. `"balanced"`, `"cost"`
and `"speed"` use a measured profile: a set of settings registered with
[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
with the quality loss measured against the reference, or with a gate
that a rule signed
([`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)).
[`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md)
says in `decided_by` whether a person, a rule or a model registered
each. A run uses the most specific profile for its model and task family
whose measured loss is at most `objective.max_quality_loss` (0.02 by
default). No profile ships with the package.

Choose the coding model first. The profile lookup uses that model and
the task family to select settings at the start of the run. A cost goal
alone won’t switch providers or shop for a cheaper model. For a record
of the settings the run used, check the setup rows in
[`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md).

``` r

hr_register_profile("lean-context", list(context.strategy = "clear_then_summary"),
                    objective = "cost",
                    evidence = list(quality_loss = 0.01, source = "an example"))
hr_profiles()[, c("name", "objective", "quality_loss", "settings")]
#>           name objective quality_loss         settings
#> 1 lean-context      cost         0.01 context.strategy
hr_profile_choose("any-model", "bugfix", "cost", max_quality_loss = 0.02)
#> [1] "lean-context"
```

[`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md)
lays a profile’s settings under the ones you gave by name, so your own
settings stay. The configuration’s overlay goes on again over the
profile’s settings, so what it tightened stays tightened, and no
tighten-only setting may end looser than it was (an error of class
`hr_loosened`). The result records the profile in `$applied_profile`,
and the hash includes it:

``` r

cfg <- hr_config_profile_apply(hr_config("automated", context.trigger_fraction = 0.6),
                               "lean-context")
cfg$values[c("context.strategy", "context.trigger_fraction")]
#> $context.strategy
#> [1] "clear_then_summary"
#> 
#> $context.trigger_fraction
#> [1] 0.6
cfg$applied_profile
#> [1] "lean-context"
```

A profile may not change caps, safety, acceptance, repair, the
objective, the controller or who may set what:

``` r

tryCatch(hr_register_profile("rich", list(budget.max_usd = 10), objective = "speed"),
         error = function(e) conditionMessage(e))
#> [1] "A profile may not change budget.max_usd: objectives never trade caps, safety, acceptance, repair or who may set what."
hr_unregister_profile("lean-context")
```

`controller.mode = "rules"` chooses the profile instead from
`controller.rules`, a table keyed by the task’s `family` and `size`
(`"family:size"`, then `"family"`, then `"*"`).
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
makes the choice once, before the run starts, and logs it as a
`"profile"` event.

When `objective.goal` is not `"quality"` and no registered profile
qualifies, the run uses the reference settings.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
logs that as a `"profile"` event named `"none"`, with the reason, and
warns with class `ag_profile_fallback` once per session for each
objective, model and task family. A run with no `model` and no
`model.actor` chooses its profile, and sizes its context and replies,
for the client’s own model.

## Self-improvement settings

Two settings, both off by default, govern the functions that look at
runs and suggest changes
([`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)):

- `improve.mode` (`"off"`, `"report"` or `"propose"`) sets the mode of
  `hr_monitor(config = cfg)` when you give no `mode`. No value applies a
  change, and the monitor refuses `"apply"`.
- `improve.propose_tools` (locked) sets `allow_tools` of
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  when you give no `allow_tools`; it drafts a new tool only with it on.
  A model’s overlay cannot turn it on.

A run does not read them: they take effect when you hand the
configuration to those functions. An argument you give wins.

``` r

cfg <- hr_config("automated", improve.mode = "report")
cfg$values[c("improve.mode", "improve.propose_tools")]
#> $improve.mode
#> [1] "report"
#> 
#> $improve.propose_tools
#> [1] FALSE
runs <- data.frame(passed = rep(c(TRUE, FALSE), 20))
hr_monitor(runs, window = 20, config = cfg)$mode
#> [1] "report"
```

A configuration hash leaves both out while they are at their defaults,
so a configuration made before they existed keeps its hash.

## Hashes, differences and options

[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
is a SHA-256 of the schema version and the resolved values, so the same
settings give the same hash in any order. It also covers whether the run
is automated and any registered profile applied to it. A setting added
in a later release is left out while it is at its default, so an older
configuration keeps its hash. A run records it in `run.json`, and
[`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
refuses a different configuration.

``` r

identical(hr_config_hash(hr_config(budget.max_usd = 1, repair.rounds = 2L)),
          hr_config_hash(hr_config(repair.rounds = 2L, budget.max_usd = 1)))
#> [1] TRUE
```

The same values behave differently in an automated run, so the
`"laptop"` and `"automated"` profiles hash apart although no value
differs:

``` r

identical(hr_config_hash(hr_config("laptop")), hr_config_hash(hr_config("automated")))
#> [1] FALSE
```

[`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
lists the settings two configurations differ on:

``` r

hr_config_diff(hr_config("automated"),
               hr_config("automated", repair.rounds = 1L, caps = list(usd = 1)))
#>          setting a b
#> 1  repair.rounds 3 1
#> 2 budget.max_usd 3 1
```

[`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)
gives the two session options a configuration sets, `mask_secrets` and
`secret_guard`, both on by default.
[`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
sets them for the length of the run; pass them to
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
yourself to do the same around other code:

``` r

hr_config_options(hr_config("automated"))
#> $mask_secrets
#> [1] TRUE
#> 
#> $secret_guard
#> [1] TRUE
```

[`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
is the `"automated"` profile pinned by its hash, the configuration
experiments compare against
([`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)).

## Defaults

Printing a configuration lists every run setting with its current value
and the basis of its default (`tested`, `practice`, `inferred` or
`guess`). Settings with evidence come first, then the guesses; `(set)`
marks a value the profile or you gave. Above them, the “Modules on:”
line names every module with a card that these settings switch on: the
tools the model is offered, the context strategy, the verifier and the
loop.
[`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
draws the same thing, with the modules that are off beside them.
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
shows what one of them may do, and after a run
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
says how often each fired; see “What did each module change?” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md).

``` r

hr_config()
#> <hr_config 0.3> profile laptop, hash b48b755a34b8
#> Modules on: tests (verifier); clear_tool_outputs (context_strategy); bash, create, edit, run_tests, search, view (tool); react_min (loop)
#> Settings with evidence:
#>   model.actor                    NULL                   inferred
#>   model.summarizer               NULL                   inferred
#>   model.effort                   provider_default       inferred
#>   model.thinking                 auto                   inferred
#>   model.thinking_history         keep                   inferred
#>   model.initial_output_tokens    NULL                   practice
#>   loop.kind                      react_min              inferred
#>   loop.max_tool_retries          3                      inferred
#>   tools.catalog                  bash_plus_atomic       inferred
#>   tools.output_tokens            2000                   tested
#>   context.strategy               clear_tool_outputs     inferred
#>   context.restate_constraints    TRUE                   inferred
#>   verifier.kind                  tests                  inferred
#>   verifier.extra                                        inferred
#>   verifier.baseline              FALSE                  inferred
#>   repair.rounds                  3                      inferred
#>   repair.keep_best               TRUE                   inferred
#>   guards.near_budget_fraction    0.9                    practice
#>   guards.continue_truncated      TRUE                   inferred
#>   guards.max_continuations       2                      practice
#>   guards.empty_patch             TRUE                   practice
#>   safety.sandbox                 auto                   inferred
#>   safety.command_allowlist       FALSE                  inferred
#>   safety.network                 FALSE                  inferred
#>   safety.unattended              FALSE                  inferred
#>   safety.mask_secrets            TRUE                   inferred
#>   safety.secret_guard            TRUE                   inferred
#>   safety.apply_patch             FALSE                  practice
#>   objective.goal                 quality                inferred
#>   controller.mode                off                    inferred
#>   oversight.on_underspecified    none                   inferred
#>   oversight.self_confidence      FALSE                  inferred
#>   instructions.files             AGENTS.md, CLAUDE.md   inferred
#>   knowledge.sources                                     inferred
#>   scratch.file                   NULL                   inferred
#>   instructions.precedence        none                   inferred
#>   params.model_may_set           FALSE                  inferred
#> Settings that are guesses, to calibrate:
#>   loop.trace_save                throttled              guess
#>   loop.auto_resume               0                      guess
#>   tools.omit                                            guess
#>   tools.extra                                           guess
#>   tools.test_filter              FALSE                  guess
#>   tools.view_unchanged           FALSE                  guess
#>   tools.feedback_tokens          500                    guess
#>   tools.search_max_hits          100                    guess
#>   tools.timeout_s                300                    guess
#>   context.trigger_fraction       0.7                    guess
#>   context.max_tokens             240000                 guess
#>   context.keep_fraction          0.5                    guess
#>   context.keep_recent            4                      guess
#>   context.keep_steps             0                      guess
#>   context.summary_max_tokens     NULL                   guess
#>   context.summary_effort         provider_default       guess
#>   context.restate_task           TRUE                   guess
#>   prompts.set                    2026-12.2              guess
#>   repair.policy                  fixed                  guess
#>   repair.patience                0                      guess
#>   repair.proposals               FALSE                  guess
#>   repair.strategy                continue               guess
#>   repair.best_by                 passed                 guess
#>   guards.repeat_threshold        3                      guess
#>   budget.max_steps               100                    guess
#>   budget.max_usd                 3                      guess
#>   budget.max_wall_clock_s        1800                   guess
#>   budget.max_calls               120                    guess
#>   budget.max_tokens              2000000                guess
#>   transport.max_retries          NULL                   guess
#>   transport.timeout_s            NULL                   guess
#>   transport.cache_ttl            client                 guess
#>   transport.cache_marks          client                 guess
#>   safety.sandbox_image           NULL                   guess
#>   safety.sandbox_memory          4                      guess
#>   safety.sandbox_cpus            Inf                    guess
#>   safety.allowlist_only                                 guess
#>   safety.new_tests               FALSE                  guess
#>   safety.ignored_files           include                guess
#>   safety.data_framing            FALSE                  guess
#>   safety.max_denials             5                      guess
#>   objective.max_quality_loss     0.02                   guess
#>   controller.rules                                      guess
#>   knowledge.max_tokens           4000                   guess
#>   improve.mode                   off                    guess
#>   improve.propose_tools          FALSE                  guess
#>   instructions.max_tokens        4000                   guess
#>   params.model_bounds                                   guess
```

These defaults are provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).
That holds where the print marks them as guesses and where they depend
on the model. The caps being on, the network being off and the
tighten-only rule are design choices, and stay. “Coding-agent run
settings” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
lists the same settings beside the session options.

## Next

- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  a run that uses these settings.
- [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  what the policy and the sandboxes stop.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  comparing configurations on your tasks.
- [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md):
  every setting in one table, with the evidence for each default.
