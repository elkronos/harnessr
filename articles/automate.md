# Choosing how much to automate

Some steps in harnessr stop and wait for a person: a command to approve,
a document the screener could not decide on, a signature on a tested
change. Each of them has an automatic option, and each option is off
until you switch it on.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

## Who can decide

A decision can be made by a person, a rule or a model.

- A **person** reads the case and answers.
- A **rule** is a condition a person wrote down before the run. It gives
  the same answer to the same case each time.
- A **model** reads the case and answers. Its answer can differ from one
  time to the next, and it can be wrong in ways that look reasonable.

Every decision is recorded with its kind, so no report says that a
person approved something when a rule or a model did. When you record a
decision yourself,
[`hr_decider()`](https://elkronos.github.io/harnessr/reference/hr_decider.md)
says which it was. A plain name is read as a person’s.

``` r

hr_decider("A. Reviewer")
#> <hr_decider> person: A. Reviewer
hr_decider("two-draws-agree", "rule", reason = "Both draws said include.")
#> <hr_decider> rule: two-draws-agree
#>   Both draws said include.
```

[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md),
[`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
and
[`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md)
take one in `by`. It records what you say. It cannot check that a person
was there.

## Every step that can be automated

| Step | Without it | The automatic option | Who then decides |
|----|----|----|----|
| Approve a command a coding run may use | your `approve` function answers, or the call is refused | `approve_rules = rules` in [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md), with `rules` from [`ag_approve_rules()`](https://elkronos.github.io/harnessr/reference/ag_approve_rules.md) | a rule: the exact commands you listed |
| Hand over a passed change | you apply `patch.diff` | `ag_run(deliver = "branch")` | the tests; you still merge the branch |
| Check that several agents’ changes work together | you merge the patches and run the tests | `deliver = "branch"` in [`ag_swarm_combine()`](https://elkronos.github.io/harnessr/reference/ag_swarm_combine.md) | the tests on the merged result; a conflict or a missing task makes no branch |
| Go on after a provider or sandbox error | you call [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md) | `loop.auto_resume` in [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md) | a rule: the kind of error, up to three times |
| Settle an unclear screening | it waits for [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md) | `unclear = "redraw"` in [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | a rule: two more draws agree |
|  |  | `gr_screen(unclear = "second_model")` | a model you name |
| Stop screening a ranked list | you read [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) and stop | `gr_screen(stop_rule = "act")` | a rule: the same test |
| Choose between outlines | you call [`gr_outline_pick()`](https://elkronos.github.io/harnessr/reference/gr_outline_pick.md) | `choice = "most_distinct"` in [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | a rule: the outline that groups the claims most differently |
| Check a revised synthesis | a word-counting check, then you | `revision_check = "judge"` in [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | a model |
| Sign a change that passed its gate (“The gate” in [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)) | you call [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md) with `by` | `hr_signoff(rule = )` | a rule you registered before the runs |
| Put a passed change in your working tree | you apply `patch.diff` | `safety.apply_patch = TRUE` in `hr_config("laptop")`; `"automated"` and `"scale"` refuse it | the tests |
| Accept a note for later runs | you call [`ag_notes_accept()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | `accept = "tests_passed"` in [`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md) | a rule: the run the note came from passed its tests, which does not show that the note is true |
| Divide a task among agents | you write the list of tasks | [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md) with [`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md) as `planner` | a model, up to the number of agents you set |
| Run a workflow a model designed | you read the design, then run it | `approve = FALSE` in [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md) | a model, within the parts and limits you set |

## How to choose

Ask three questions about a step before you automate it.

1.  **What does a wrong answer cost, and can you undo it?** A branch
    nobody merged can be deleted. A study left out of a review changes
    its result, and nobody sees that it is missing.
2.  **Can you measure how often it is wrong?** A sample that a person
    also decided gives you a rate. Without one you have only a guess.
3.  **Is it the wait that costs you, or the work?** If ten cases a week
    need a person, automation saves little. If a run stands still all
    night for one answer, it saves a lot.

Prefer a rule to a model when a rule can say what you mean. You can read
a rule, and it does not change its mind. Use a model when the case needs
reading, and measure it first.

Start with the options that cost least when wrong: going on after an
error, and getting the change as a branch. Leave the options that decide
what counts as evidence until you have measured them on your own
material.

## Commands in a coding run

With an allowlist on, a coding run may use only the commands on it.
Anything else needs a person, and in an unattended run there is none. A
list written beforehand answers for exact command lines, and for the
allowlist only. A command that is unsafe for another reason cannot be
put on the list at all.

``` r

rules <- ag_approve_rules(c(lint = "shellcheck run-tests.sh"))
rules
#> <ag_approve_rules> 1 command(s)
#>   lint: shellcheck run-tests.sh
tryCatch(ag_approve_rules("curl https://example.org"),
         error = function(e) class(e)[1])
#> [1] "ag_unsafe"
```

[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
describes the allowlist and what is checked when a listed command is
used.

## Unclear documents in a screening

The model below is a script. It calls the record unclear, then says
include twice when asked again, so the rule takes that answer:

``` r

answers <- c("unclear", "include", "include")
asked <- 0
screener <- hr_mock_client(function(messages, params) {
  asked <<- asked + 1
  sprintf('{"decision":"%s","reason":"Reply %d.","criterion":null,"quote":null}',
          answers[asked], asked)
})
record <- tempfile(fileext = ".txt")
writeLines("The report covers actual results for fiscal 2025.", record)
screened <- gr_screen(record, question = "Did revenue change?",
                      include = "Reports actuals", client = screener,
                      unclear = "redraw")
screened$table[, c("decision", "screener_decision", "resolved_by", "resolved_kind")]
#>   decision screener_decision       resolved_by resolved_kind
#> 1  include           unclear two-redraws-agree          rule
```

`screener_decision` keeps the first answer and `resolved_kind` says what
settled it. Two draws that agree are not two readers: they come from the
same model and can share a mistake. So measure first.
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
draws a sample for a person to screen, and
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
compares it with what the run decided without a person. “Knowing how
good the screening is” in
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
walks through both.

## A signature on a tested change

A gate compares two sets of runs and says whether a change passed.
Someone still signs before the change is used. You can write down
beforehand when a signature may be given without you:

``` r

rule <- hr_signoff_rule("no-worse-by-10", by = "A. Reviewer", max_margin = 0.1)
rule
#> <hr_signoff_rule> no-worse-by-10, set by A. Reviewer
#>   margin up to 0.1, 30 or more clusters, confidence 0.95 or more
```

The rule must be registered with the proposal, before any run, so nobody
can fit it to the result. It signs only when the gate checked everything
it lists. If one condition fails it says which, and you can still read
the gate and sign. “Sign-off” in
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
shows one such signature from the rule to the signed gate. It works for
a change to a setting of
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
that a profile may hold. A new prompt or chain always needs your own
signature.

## What always needs a person

No option covers these, and no setting adds one:

- switching a cap off. Only an argument you write does that
  ([`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md));
- loosening a safety setting. You may do it in a run you watch; an
  automated run refuses it;
- changing the existing tests or graders that decide whether a change is
  good;
- changing code or a default of the package because of a measured
  result;
- pushing, merging or publishing. A run never does any of them.

An automated run also stays inside its caps. An option that saves you a
step does not give the run more to spend: a run that resumes by itself
has the same caps as one that never stopped.

## Reading back who decided

| Where | What it says |
|----|----|
| [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md) | each decision of a coding run, with an `actor` column |
| `screening$table` | `resolved_by` and `resolved_kind` for each document |
| [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md) and the audit report | how many records a person, a rule and a model settled |
| [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md) | `decided_by` for each registered profile |
| [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md) | the signature, with the rule’s name when a rule signed |

If most of the decisions in a report were made by a rule or a model, say
so when you describe the work.

## Following a run you are not watching

An unattended run can still be followed.
[`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md)
reports each request, tool call and question as it happens, and the
spend so far.
[`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md)
asks a run to stop before its next request, with what it finished kept.
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
shows both.

## Where to go next

- [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md):
  what an unattended coding run may do.
- [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md):
  measuring a screening before you rely on it.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  from a measured change to a signed one.
