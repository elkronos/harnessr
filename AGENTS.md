# Notes for coding agents

harnessr is an R package (R 4.1 or later, S3 and environments, no R6,
rlang or cli). CONTRIBUTING.md is the full guide; this file is the short
version. Where they differ, CONTRIBUTING.md wins.

## Layout

- `R/core-*.R`: the core layer, exported names start with `hr_`.
- `R/doc-*.R`: the document layer, `gr_`. It uses only core exports.
- `R/agent-*.R`: the coding-agent layer, `ag_`. It uses only core
  exports, never the document layer, and nothing else reaches into it.
  Layers meet only through core registries: any layer may register a
  read-only tool with `hr_register("tool", ...)`, offered when
  `tools.extra` names it.
- The design rules in CONTRIBUTING.md may change when evidence supports
  it: propose with citations, keep the change off by default until
  measured.
- Files collate alphabetically. An object built when the package loads
  must not call a function defined in a later file.
- `tests/testthat/`: one test file per area; fixtures under `fixtures/`.

## Commands

- Install and test: `bash run-tests.sh` (asks before installing
  packages).
- One file, against the installed package:
  `R CMD INSTALL --no-test-load .`, then
  `Rscript -e 'testthat::test_file("tests/testthat/test-x.R", package = "harnessr", load_package = "installed")'`.
- Before every push: follow `dev/skills/before-push/SKILL.md`. It runs
  `Rscript dev/ci/before-push.R origin/main HEAD`, and a hook
  (`git config core.hooksPath dev/hooks`) refuses a commit that has not
  passed. A new kind of CI failure is added to its list with the fix.
- Stack the next pull request on one still being checked; do not wait.
  Its base is the lower one’s branch, and `dev/ci/stack-update.sh`
  brings main in once that has merged. The skill has the steps. Set up
  the machine before the first run (“Before the long run” there): old
  packages or another linear algebra library make good code fail.
- After every merge to main, and before any other guess about a check
  that failed or did not start: `sh dev/ci/open-prs.sh <owner/repo>`,
  then update each pull request it lists. GitHub does not check one that
  conflicts with main.
- Keep every job on GitHub to about 35 minutes: divide a slower one, and
  never raise its limit or drop a check. CONTRIBUTING.md, “How long the
  checks may take”.
- Help pages: roxygen2 7.3.2, the version in DESCRIPTION. A newer
  roxygen rewrites every page; use 7.3.2.
- After an export changes: `Rscript dev/record-golden.R` (the API
  record) and `Rscript dev/record-layers.R` (the layer map). Read the
  diff: an existing export’s record may only gain, never lose.

## Rules

- Every exported function is on a help page listed in `_pkgdown.yml`,
  and every exported `hr_` and `ag_` function has a row in
  NOTES-primitives.md whose test files use it (the tests check both).
- No unescaped dollar sign before a digit in NEWS.md prose: pkgdown
  reads it as TeX (a test checks). Write “3 US dollars”.
- No em dashes in added lines (the `dashes` CI step checks).
- New behaviour gets a NEWS.md entry under the development version.

## Safety

- Tests run offline. Use
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md);
  never call a real model from a test.
- Never print a secret. Command steps hide credential variables from
  child processes; keep it that way.
- A run that spends money has caps by default:
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  or a run configuration from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
  whose caps are on by default. A person may switch a cap off on
  purpose, with an explicit argument; no profile, overlay, model or
  default may do it for them, and a run with a cap off says so in
  run.json and its report. Tests still never spend money.
- [`ag_swarm()`](https://elkronos.github.io/harnessr/reference/ag_swarm.md)
  requires a finite budget for the whole swarm, on top of each run’s
  caps. An experiment arm that makes several runs of a task
  ([`ag_edits_arm()`](https://elkronos.github.io/harnessr/reference/ag_edits_arm.md),
  [`ag_swarm_arm()`](https://elkronos.github.io/harnessr/reference/ag_swarm_arm.md))
  holds them all together to one configuration’s caps. A team of agents
  that send messages
  ([`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md))
  needs `max_usd` for all of them. A model that divides a task
  ([`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md))
  cannot raise them, or go above the number of agents a person set.
- Safety settings marked tighten-only may be made stricter by an
  automated run, never looser.

## Writing and commits

Use the [Stop Slop notes](https://github.com/hardikpandya/stop-slop) for
prose. Name pull requests for the change. Keep AI and model names out of
titles. Use the contributor’s configured Git identity, never an AI
identity.

Follow the commit rules in CONTRIBUTING.md. No `Co-Authored-By`, session
links or “Generated with” lines.
