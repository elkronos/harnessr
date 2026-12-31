# Contributing to harnessr

Bug reports, questions and pull requests are welcome at
<https://github.com/elkronos/harnessr/issues>. For a bug, a short script
that shows it with
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
is the most useful thing you can send: it runs anywhere, with no key and
no cost.

## Working on harnessr

### Running the tests

From the repository root:

``` bash
bash run-tests.sh            # install what is missing, install the package, run the suite
bash run-tests.sh --check    # a full R CMD check instead, with every test
bash run-tests.sh --cran     # only the test files CRAN runs; also with --check
bash run-tests.sh --help     # the other options
```

The suite needs `testthat` and `withr`. Install `future` and
`future.apply` too: without them, the tests of a parallel run’s call and
cost counts are skipped. The tests of a stopped batch need `future`
1.40.0 or later. Every test runs offline: model calls go to a mock
client, an R function or a local fake of the HTTP request, so no key is
needed and no request leaves your machine. The suite is meant for a
UTF-8 locale: where the shell has none, as in some containers and cron
jobs, set `LC_ALL` to one the machine has, such as `C.UTF-8`. The
parallel tests start worker processes, and each worker loads the
installed harnessr, not your source tree. `run-tests.sh` installs the
package first; when you run a test file yourself, reinstall with
`R CMD INSTALL .` before it, or the workers run the old code. The tests
workflow on GitHub runs the same suite, then runs the R blocks of the
README, except those that install a package or need a PDF, a real key or
ellmer, and compares the output each block documents with real output.
It knits every guide with no key and no network, checks the registry
counts the get started guide states against the registries, fails if two
readers share a traversal signature, and fails if any of that left a new
or changed file in the repository that `git status` reports. Files
`.gitignore` names are not reported, so output that matches one of its
patterns (`docs/`, `*.Rout`, `sim-results/`) passes that check unseen.

These scripts rewrite fixtures the tests compare against. Run them from
the repository root, and only when you mean to change what they record:

| Script | What it rewrites |
|----|----|
| `Rscript dev/record-golden.R` | the golden records in `tests/testthat/fixtures/golden/` and `fixtures/golden-heuristics/` |
| `Rscript dev/record-layers.R` | `fixtures/boundary/layers.csv`, the layer of every object in `R/` |
| `Rscript dev/record-doc-internal.R` | `fixtures/boundary/doc-uses-internal.csv`, the core internals the document layer uses |
| `Rscript dev/record-listings.R` | `fixtures/registry/listings.rds`, what each registry holds when the package loads |
| `Rscript dev/build-stage-fixtures.R` | `fixtures/stages/`, one saved object of each review stage |
| `Rscript dev/build-quote-fixture.R` | `fixtures/quotes/`, the labelled quotations the quote matchers are tested on |
| `Rscript dev/build-pdf-fixtures.R` | `fixtures/pdf/`, the PDFs the PDF golden records read; needs pdftools |
| `Rscript dev/record-command-fixtures.R` | `fixtures/command/`, what testthat’s reporters print, which the command step’s parser is tested on; rerun when testthat changes how it prints a failure |
| `dev/record-legacy-keys.R` | `fixtures/legacy-0.6.0/`, a cache and a recording written by an old build; its header says how to rerun it with that build |

`Rscript dev/build-diagrams.R` rewrites the diagrams in `man/figures/`
from the code: the layers, a document run, composition, the registry,
one request through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
the coding-agent loop, and the seven of `vignettes/agent-internals.Rmd`,
one for each stage of a run. Rerun it after changing a stage, a kind of
module, a composition verb, a contract version, a step of a request, or
a step, a default or a terminal state of a coding run, and commit the
new SVGs. `tests/testthat/test-diagrams.R` fails until you do.

`vignettes/articles/map.Rmd` is a page of the website only: the main
functions of each layer, each opening a panel built from its help page.
`vignettes/articles/map.csv` says which functions it shows and the guide
section each links to; add a row when a function becomes one a newcomer
should meet. `tests/testthat/test-map.R` checks every row.

The first part of that page, “What you can build”, reads `build.csv`
(each goal, its steps, the kind of part a step can exchange, and the
guides) and `build.R` (the code of each goal and a run of it with a
stand-in). Edit them when you add a goal or rename a function. A new
segmenter, reader or context strategy appears by itself: the page puts
each one into the code and offers those that run.

`Rscript dev/ci/pr-checks.R <mode> origin/main HEAD` runs a pull request
check locally; the modes are `tests`, `deps`, `lint`, `namespace`,
`commits` and `dashes`.

### Before every push

Each of these has failed a check on GitHub before. Look for every one of
them before a push, and do not push until none is left. With the change
committed, this installs it and runs all it can:

``` bash
Rscript dev/ci/before-push.R origin/main HEAD
```

A pull request may be stacked on one that is still being checked. Give
it that one’s branch as its base, on GitHub and in the command above
(`origin/<that branch>`), so it is judged on its own changes and takes
no failure from the one below. When main moves on, merge main into the
lower branch, push it, then merge the lower branch into the stacked one.
Only `pull request checks`, lint and `tests` run then. When the lower
one merges, GitHub moves the base to main. Run
`sh dev/ci/stack-update.sh <its last commit>` on the stacked branch at
once, then the checks, and push: the push starts every check.

A hook refuses to push a commit that has not passed. Turn it on once in
each clone:

``` bash
git config core.hooksPath dev/hooks
```

`dev/skills/before-push/SKILL.md` has the same steps for a coding agent.

Look for the cause, in any form, not only for the case that failed. The
cases are what has been seen so far.

| Cause | Seen as | How it is looked for |
|----|----|----|
| Another system writes files differently | a test compared the git hash of a file written with [`writeLines()`](https://rdrr.io/r/base/writeLines.html), which ends lines with `\r\n` on Windows | GitHub’s Windows jobs; the script with `full` runs each changed test file with base R acting as on Windows, for the tests and the package; use `writeBin(charToRaw(...))` where bytes matter |
| Another system reads paths differently | [`Sys.glob()`](https://rdrr.io/r/base/Sys.glob.html) on a folder with `[` in its name; a name with `*`, which Windows refuses; `dirname(normalizePath(x))` compared with `normalizePath(y)`, whose slashes differ | the script: with `full` the same Windows run; always a run in a temporary folder with an awkward path, and a scan of the added lines; use [`list.files()`](https://rdrr.io/r/base/list.files.html), and [`normalizePath()`](https://rdrr.io/r/base/normalizePath.html) round the whole of each path you compare |
| Several processes share a file or a folder | two workers’ lines mixed in a log written by a [`cat()`](https://rdrr.io/r/base/cat.html) of several pieces; a folder left behind because a worker still held it | the script scans for the first; by eye: [`paste0()`](https://rdrr.io/r/base/paste.html) a line before writing it, and let a deletion try again for a moment in its own [`on.exit()`](https://rdrr.io/r/base/on.exit.html) |
| A test depends on speed, order, the clock or the time zone | a run given 0.2 seconds, which a busy machine used up before the first request | the script runs the files side by side, once in another time zone, and reads every test for a limit of under 5 real seconds; move `tr$started` in place of waiting, and hold speed to `cpu_time()`; by eye: any other wait or time limit |
| A test leaves something behind for the next file | an [`on.exit()`](https://rdrr.io/r/base/on.exit.html) without `add = TRUE` dropped the clean-up set before it, and a registered extractor then read the documents of 7 later files, each of which passed alone | the script reads every test file for such an [`on.exit()`](https://rdrr.io/r/base/on.exit.html); the whole suite, whose files share a process; by eye: options, registries and environment variables |
| Older packages here than on GitHub | nine failures with `future` 1.33 | the script, against the versions it names |
| `R CMD check --as-cran` | a test that ran `Rscript` by its bare name, which that check answers with one that only refuses | the script runs each changed file of `tests/cran-tests.txt` with such an `R` and `Rscript` first on the path; use `file.path(R.home("bin"), "Rscript")` |
| A newer R on GitHub than here | R 4.5 and 4.6 refused every command with an accented letter in a C locale, which R 4.3 ran | the script runs each changed test file, in the oddly named folder, with the R that `HARNESSR_R_NEWEST` names (the path of its `Rscript`) and stops when neither that nor the R in use is the newest release; the release for Ubuntu unpacks beside the installed one |
| An older R on GitHub than here | R 4.1 made no table from a 64-bit integer column of a test and kept names on dates, which R 4.3 does not | the script runs each changed test file with the R that `HARNESSR_R_OLDEST` names, and stops when that is not the oldest one `DESCRIPTION` allows; conda-forge has R 4.1 built with its packages |
| R for Windows itself | in a C locale it garbled or refused a file name that is not ASCII in [`list.files()`](https://rdrr.io/r/base/list.files.html), `tempfile(tmpdir = )`, [`untar()`](https://rdrr.io/r/utils/untar.html) and [`system2()`](https://rdrr.io/r/base/system2.html); [`unlink()`](https://rdrr.io/r/base/unlink.html) removed no link; the other runs of a batch were lost with a worker that died | GitHub, whose Windows is real; a copy of Windows here took hours and failed for reasons of its own. By eye: a file name that is not ASCII, and what a test does with a link |
| Fewer packages on GitHub than here | tests that needed `future` failed on every machine that leaves optional packages out | GitHub, and the script with `full`, which runs each changed test file with only the packages `check-r-package` installs; test what the package does without one, beside what it does with it |
| A record the change made out of date | `layers.csv` without a new helper; an export no list names | the script: the layer map and the tests of the repository’s rules, before the long runs |
| A test nobody touched | a rule test read [`unlink()`](https://rdrr.io/r/base/unlink.html) calls that a change to other lines of the same function had made look unsafe | the script runs the tests of the rules before the rest; GitHub runs every other file |
| A saved record nobody updated | the description of a reader and of a segmenter was reworded, and `test-registry-snapshot.R` compares each with `listings.rds` | the script runs the tests that compare the package with a record, on every push |
| Main moved on after the branch was made | a merge put another pull request into conflict, so GitHub started no check on it, an added label did nothing, and a rerun used the old labels | the script and the hook fetch main and refuse a branch without its newest commit; after every merge, `sh dev/ci/open-prs.sh <owner/repo>` lists each open pull request in conflict or behind |
| A rule for pull requests | a weakened test, lint, a lost export, an attribution line, a dash | the script runs every mode of `pr-checks.R` |

What runs where: the script is meant to take about a quarter of an hour.
It keeps what is quick and finds a fault before GitHub does: the rules,
their tests, the test files changed since the last push on the oldest
and the newest R, and the tests that need a package GitHub does not
install. The pull request’s own round is the one full test: every file,
on Windows, macOS, Linux and as CRAN runs them. When it fails, wait
until the Linux and Windows jobs have ended, about an hour, fix all they
found, and push once. A new kind of failure gets a quick rule in the
script, not a long run. `before-push.R origin/main HEAD full` still
makes every run here, for a fault GitHub’s log does not explain. Keep a
pull request to about 50 fixes.

For each cause, ask of the diff: does anything here do this in another
way? The script cannot answer that.

The test runs start only when every quick check has passed. A test run
that passed is kept in `.git/before-push-tests` and not made again while
the package, the helpers, the fixtures and the test file are the same,
so a second try after a small fix is short.

Run the whole suite as well when the change reaches past its own test
files. Windows and macOS themselves are only tested on GitHub. When a
check there finds something new, add it to this list, and to the script
when code can find it, in the same change as the fix.

### Checks on GitHub

A pull request runs these workflows:

| Workflow | Check names | What it runs |
|----|----|----|
| `R-CMD-check.yaml` | `ubuntu-latest (R release)`, `ubuntu-latest (R oldrel-1)` | `R CMD check` in parts, with hard dependencies |
| `R-CMD-check-macos.yaml` | `macOS (R release)` | Runs the same package check, in the same parts, on an Intel Mac |
| `tests.yaml` | `tests`, `container` | four source test groups with `future`, `future.apply`, `ellmer` and `xml2`, a separate group for the README and guides, and the Docker sandbox check |
| `pr-checks.yaml` | `pull request checks` | the `tests`, `deps`, `namespace`, `commits` and `dashes` modes, one step each; every step runs even when an earlier one fails, and the step name says which check failed |
| `pr-lint.yaml` | `lint changed R files` | the `lint` mode |
| `pkgdown.yaml` | `pkgdown` | builds the site without publishing it, only when the pull request changes a file the site is built from (the list is in the workflow) |
| `wider-checks.yaml` | `ubuntu-latest (R 4.1)`, `windows-latest (R release)`, `SQLite and PDF tests` | the same package check on the oldest R the package supports and on Windows, and the SQLite, PostgreSQL, PDF and OCR tests |
| `cran-check.yaml`, `cran-macos-release.yaml`, `cran-macos-devel.yaml` | `as CRAN` on Ubuntu, Windows and macOS | Runs `--as-cran` with suggested packages on both R release and R-devel |
| `sandbox-image.yaml` | `image` | builds the coding agent’s container image and runs the container tests in it, only when the pull request changes the image or the sandbox (the list is in the workflow); also weekly and by hand |

The SQLite and PDF job starts a disposable PostgreSQL cluster with
`pg_virtualenv` and installs English OCR data. To run the same checks on
Debian or Ubuntu with PostgreSQL and the listed R packages installed,
use
`NOT_CRAN=true HARNESSR_TEST_POSTGRES=postgres pg_virtualenv Rscript dev/ci/run-tests-no-skip.R --needs=RSQLite,DBI,RPostgres,pdftools,magick,tesseract`.
The database test creates and drops its own schema. Use a test database.

For an early failure, open the failed `source` job. Its log names the
test file or guide. The required `tests` check waits for all four source
groups and the guides. The container check runs independently.

Each package check runs in parts, through `package-check.yaml`:

- `package` builds the source package with its guides, then runs
  `R CMD check` on it without the tests and the second build of the
  guides.
- `guides` takes that source package and runs `R CMD check` with the
  second build of the guides, the tests that read the installed guides
  and, alone, the tests with a time limit.
- `tests (1 of 3)` and so on run `R CMD check` with a share of the other
  test files: three shares on macOS, two on Windows, one on Linux.

Warnings fail every part. The required check, such as
`macOS (R release)`, is a short job after them that fails unless every
part passed. The parts are called `macOS (R release) parts / package`
and so on, and `retry-macos.yaml` relies on those names. `part_files()`
in `dev/ci/test-groups.R` says which part a test file is in; a new file
needs no entry anywhere.

A part runs its test files in one process per core, through
`dev/ci/parallel-tests.R`. Together the parts run the same files as
`test_check()`. Without `HARNESSR_TEST_RUNNER` set, `tests/testthat.R`
runs them in one session, and on CRAN only those in
`tests/cran-tests.txt`, which must fit CRAN’s time limit and use every
exported function. Three guides (`compare`, `evaluate`, `experiments`)
are rebuilt there without running their code; `R CMD build` always runs
it.

The six CRAN checks also run every Monday at 05:17 UTC. Each Mac check
runs in its own workflow so GitHub can retry a lost machine without
waiting for another job. Macs start on Intel and use Apple silicon on
even attempts. The regular Mac check uses two test processes on each
machine. Each part of it allows 60 minutes, and each Mac CRAN check 150.

`retry-macos.yaml` covers the package checks on macOS, Windows and
Linux. It retries failed or cancelled jobs when GitHub reports that it
could not assign a runner or lost contact during an unfinished step. The
regular Mac check also retries network failures during setup. A
completed package failure or a manual cancellation stops recovery. When
a part of a check is lost, the job that requires every part fails too,
and is looked past. The retry workflow reads GitHub metadata and never
checks out pull request code.

GitHub can show a failure until a new attempt succeeds. A completion
event starts recovery for the first four attempts. Twice an hour a
scheduled check also looks for missed events and longer outages on the
current default branch commit. It checks the latest run of each workflow
and stops after ten attempts. A prolonged outage still needs a working
runner to certify the build.

The branch must be up to date with main before merging. Its 21 required
GitHub Actions checks include all six CRAN jobs and all five regular
package checks across Linux, macOS and Windows. Run
`Rscript dev/ci/check-package-workflows.R` with `yaml` installed to
verify the platform settings and shared check.

After installing the current source, run
`Rscript dev/ci/test-groups.R 2 4` from the repository root to repeat
group 2 of 4. Set `NOT_CRAN=true` to include the offline tests that skip
on CRAN. To check the grouping and the final result for a missing or
failed job, run `Rscript dev/ci/check-test-groups.R` with `yaml` and
`testthat` installed.

The runner discovers test files on each run. It uses the durations in
`dev/ci/test-times.csv` to balance the groups. A new file gets the
median duration until someone updates the timings. When the jobs drift
apart, compare the file timestamps in the source job logs and update the
weights in seconds. Keep tests that exercise shared state in the same
group.

#### How long the checks may take

No job should take more than about 35 minutes. When one drifts past
that, divide it further or make its tests faster. Do not raise its
`timeout-minutes`, and do not drop a test or a check to get there. A
merge waits for the slowest job, a push starts all of them again, and
when GitHub loses a machine, as it does with a Mac now and then,
everything that job had done is lost.

| Job | Minutes |
|----|----|
| macOS | tests 29 to 38, guides 39, `package` 28; up to 45 on a slow machine |
| Windows, each part | 26 to 27 |
| Linux and R 4.1, each part | 14 to 25 |
| `source` groups and guides | 6 to 19 |
| `as CRAN` on macOS | 45 to 70: over the limit |
| `as CRAN` on Windows | 30 to 50: over the limit |

Measured in December 2026. The CRAN checks are over because each still
runs in one piece, the way CRAN checks a package: the guides are built
twice in one job, and the tests run in one process.

Plan with these limits:

- GitHub runs about five Macs at once on this plan. One pull request
  uses all five: the two CRAN checks, two shares of the tests, and
  `package` or then `guides`. Another Mac job would wait for one of
  them.
- Main asks for its checks by their exact names, so a job that is
  divided needs a last job with the old name that requires every part.
- `check-package-workflows.R` refuses a part that allows more than 60
  minutes.

For a change, this means:

- Send related changes through one round of checks together, rather than
  as a chain of pull requests that each need a round.
- Run `dev/ci/before-push.R` and the whole suite before the push. When a
  round fails, read every failed job and fix them all in one push.
- Give a slow new test a smaller input. If it must be slow, add a share.

The run’s page on GitHub shows the time of each job. The end of a part’s
log says how long its slowest group and its files with time limits took.
To see one file’s time, compare the timestamps of the file summaries in
a `source` job’s log, and put the seconds in `dev/ci/test-times.csv`.
Shares and groups are balanced by that file.

Two more workflows never run on pull requests. `ellmer-devel.yaml` runs
weekly and by hand: it installs ellmer from its GitHub repository and
runs every test file that exercises
[`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md).
`validation.yaml` runs nightly and by hand: it simulates clustered
benchmarks to check the coverage of
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)’s
intervals (`dev/sim-coverage.R`) and checks
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
against a power simulation (`dev/sim-power.R`), 2000 replicates each,
and keeps the tables as an artifact.

No workflow needs a repository secret. `OPENAI_API_KEY` is empty, or a
dummy value for the README blocks, so a real key cannot change a result.

The `dashes` step fails when a pull request adds a line with an em dash,
an en dash or a double hyphen between spaces. It reads `R/`, `man/`,
`vignettes/`, `inst/` (not `inst/extdata/`), `dev/`, `.github/`, the
top-level Markdown files, `DESCRIPTION` and `_pkgdown.yml`, and leaves
`tests/` alone. It prints each line with its file and line number.
Rewrite the sentence: split it, use a colon before an explanation or a
list, or put a short aside in commas or parentheses. Prompt text sent to
a model keeps its double hyphens, since changing it would change
requests and cache keys; those lines are listed in
`tests/testthat/fixtures/boundary/dash-allowed.csv`. The list also holds
the name of the `dashes` step in `.github/workflows/pr-checks.yaml`,
which quotes the mark it checks for. That list may only shrink, so a row
added to it fails the `tests` step until the pull request carries the
label `tests-reviewed`.

Adding or removing a label reruns `pr-checks.yaml`, so a label added
after review turns its check green without a new push, unless the pull
request conflicts with main: GitHub starts no check then. Lint reads no
label, so a label change does not rerun it; a push or a reopen does. A
new push to a pull request cancels the older runs of the same workflow.

On every push to `main`, `verify-main.yaml` checks the previous tip,
merged pull request and Git tree. Each required result must come from
the expected GitHub Actions workflow for that pull request, base and
head, and must have passed before merge. The run summary links to the
evidence. If any proof is missing, including when the API is
unavailable, all seven source and package workflows run on the pushed
commit. The Monday CRAN runs always use fresh workers. Run
`python3 dev/ci/check-merge.py` to test the decision.

The `pkgdown.yaml` workflow builds and publishes the site from the
newest push to `main`. Only a run on `main` publishes: a release does
not start `pkgdown.yaml`, and a run by hand on another branch builds the
site without publishing it. Each publish replaces everything on
`gh-pages`.

`pr-checks.yaml` used to run five checks: `no weakened tests`,
`no unreviewed dependencies`, `lint changed R files`,
`no unreviewed export removals` and `no attribution in commit messages`.
Four of them are now steps of `pull request checks`, and
`lint changed R files` comes from `pr-lint.yaml`. A branch rule or
ruleset that requires the old names needs updating. Do not require
`pkgdown` or `image`: a pull request that changes none of their files
never starts them, and a required check that never starts stays pending.

### What must stay true

- **Requests and cache keys do not move at the defaults.** With every
  setting at its default, the package sends byte for byte the requests
  it sent before your change and computes the same cache and replay
  keys, so a cache someone has built and a recording they made keep
  working. A new setting is left out of a spec while it is at its
  default for this reason. The golden records check it. Two exceptions
  were made on purpose. Since 0.8.0 the reasoning a model returns on the
  Messages API goes back with the tool results that follow, because the
  API asks for it and dropping it lost the model its own reasoning.
  Since 0.9.0, two sentences of the coding agent’s prompt changed;
  `prompts.set = "2026-12"` sends the old ones. NEWS.md says what moved.
- **The golden fixtures are the record of what the package does.**
  `test-golden.R` and `test-golden-heuristics.R` compare every recipe,
  reader and review stage, the exported API, the numeral parser and the
  PDF layout pass with `fixtures/golden/` and
  `fixtures/golden-heuristics/`. When a change in behaviour is intended,
  rerun `dev/record-golden.R` and say in the commit message what changed
  and why. Never rerun it to make a failure go away that you cannot
  explain.
- **The core does not reach into the document layer.** Files named
  `R/core-*.R` are the general core; `R/doc-*.R` are the document layer.
  A core function may not call or read anything a document file defines,
  except the crossings in `fixtures/boundary/allowed.csv`. The document
  layer should use the core through its exports; the internals it still
  uses are listed in `fixtures/boundary/doc-uses-internal.csv`. Both
  lists may only shrink. `test-boundary.R` and `test-doc-internal.R`
  check this.
- **Layers meet only through the core.** Files named `R/agent-*.R` are
  the coding-agent layer, with the prefix `ag_`. No core or document
  function may call or read anything an agent file defines, and the
  agent layer uses only the core’s exports and its own objects, so it
  could move to its own package without changes. `test-boundary.R`
  checks this. What one layer offers another goes through a core
  registry. Tools are the route both ways: any layer or package may
  register a tool with `hr_register("tool", ...)`, and a run
  configuration offers a registered read-only tool only when
  `tools.extra` names it. Each exported core `hr_` function needs a
  caller in the document layer or the tests, listed in
  `NOTES-primitives.md`. A change to what a module must do changes the
  contract version; see `CONTRACT.md`.
- **Results go outside the package.** Tests, guides and help page
  examples write to [`tempdir()`](https://rdrr.io/r/base/tempfile.html)
  or a directory the user chose, never into the repository. Live runs
  and their results are kept outside the repository too.

### What harnessr does not do

These rules are a starting design, not fixed limits. A rule may change
when research or measured results support the change: propose it with
the evidence cited, and keep the new behaviour off by default until an
experiment shows it helps. A rule changed this way says so here.

These keep the core and the document layer small. A pull request that
adds one of them there will be asked to move it to the agent layer, if
it fits the rules in “The agent layer” below, or to a separate package.

- No domain types in the core: documents, chunks and pages belong to the
  document layer.
- No sandboxing, file editing, patch application, git or process
  isolation. A user-written command step is allowed; the package never
  chooses, generates or isolates commands.
- No multi-agent orchestration or debate, and no model choosing its own
  tools or skills. A person composes the steps.
- No scheduler, server or queue. Steps run as a chain
  ([`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)),
  or as a graph a person wires whose loops have a limit
  ([`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)).
  This was “no general workflow engine” until a person asked for flows;
  the evidence is in `dev/design/memory-tools-flow-index.md`.
- No model may register modules, or change evaluation sets, references,
  gates, budgets or ledgers.
- No confidence from log probabilities, and no early stopping on them.
- No model-controlled condensing or token-level prompt compression in
  the defaults.
- No long-lived memory engine.
- No new default that makes extra calls, samples, stages, judges or
  commands. A new module is opt-in until a benchmark shows it pays at
  the same cost.
- No vector database and no set of provider SDKs: the built-in HTTP
  client, a backend function and the ellmer adapter are the transports.
- No unvalidated model judge as the measure of accuracy or faithfulness.
- No UI framework. A fixed, read-only HTML report, such as
  gr_audit_report() or hr_trace_html(), is not a UI framework.

### The agent layer

The agent layer (`R/agent-*.R`, prefix `ag_`) runs a coding task with a
model that chooses among the tools its configuration offers. It may do
what the list above keeps out of the core and the document layer:

- Sandboxing, file editing, patch application and process isolation,
  inside a workspace that is a copy of the repository, never the user’s
  own tree.
- A model choosing among the tools and settings the configuration
  allows, each choice logged with its reason.
- An agent loop with limits on calls, cost, tokens, steps and time, on
  by default. A person may switch a limit off on purpose, with an
  explicit argument; no profile, overlay, model or default may, and a
  limit switched off is recorded in run.json, the decision log and the
  report.
- Several runs at once, on separate tasks or on parts of one, each in
  its own sandbox, under one budget that no model may change. A person
  divides the work. A model may divide a task, and choose how many
  agents work on it, only when a person turns that on and sets the most
  it may use
  ([`ag_swarm_planner()`](https://elkronos.github.io/harnessr/reference/ag_swarm_planner.md)).
  No run starts another, and no model merges patches. In a flow a person
  wired
  ([`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
  with
  [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md)),
  the harness gives an agent what the steps before it returned, as data,
  within one budget.
- Agents that send each other messages, only in a team a person made
  ([`ag_team()`](https://elkronos.github.io/harnessr/reference/ag_team.md)).
  The person names the agents, who may send to whom, the most rounds and
  the budget. The harness carries each message as data, marked with its
  sender, and withholds one that holds a credential. This was “no model
  passes messages between runs” until a person asked for teams; the
  evidence is in `dev/design/memory-tools-flow-index.md`.
- A model designing a workflow from parts a person listed, only when
  that person calls
  [`ag_flow_design()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md)
  or uses
  [`ag_flow_design_step()`](https://elkronos.github.io/harnessr/reference/ag_flow_design.md).
  It answers with data, which passes the checks of a flow made by hand.
  It cannot change a part, or go above the agents, steps, loops, rounds
  and cost the person set. The person sees the design first unless they
  turn that off.
- Notes kept between runs
  ([`ag_notes()`](https://elkronos.github.io/harnessr/reference/ag_notes.md)),
  one short fact each, which a run looks up through its read-only
  knowledge tools and never has added to its instructions. A person
  turns them on and accepts them, or turns on a rule that does. An
  experiment refuses notes made from a task it scores.

These rules still bind it, as they bind every layer:

- No model may register modules, or change evaluation sets, references,
  gates, budgets, ledgers, tests or graders.
- Requests and cache keys do not move at the defaults.
- Nothing new makes extra calls by default: an agent run happens only
  when someone calls it.
- A patch is delivered for a person to review. In automated runs it is
  never applied to the user’s own working tree.
- Safety settings may only be tightened, never loosened, in automated
  runs.
- Tools may come from other layers or packages, registered through the
  core. A person offers one by naming it in `tools.extra`; the model
  then chooses among the tools offered, as it does among the built-in
  ones. Only read-only tools may be offered this way. Such a tool sees
  the workspace and nothing else of the run (no client, policy or
  sandbox), and a run stops with an error if one changes the workspace.
  Each offered tool’s name, version and description are kept in
  `run.json`, and a run does not resume when one has changed.

### Settings: options and run configuration

[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
holds the session’s settings. A run configuration, when a function takes
one, wins over them for that run: the run sets the options it needs for
its own duration and puts the old values back when it ends.

### Changing a default

A default changes at most once per release, and only with a result
registered before scoring
([`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md))
that shows the new value at least as good on a fixed reference task set.
The NEWS entry names the registration and the result.

A change found by looking at runs, by a person or by
[`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
or
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
goes the same way:
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
registers it before its test,
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
decides it on held-out tasks within the proposal’s budget, and
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
records the person who accepts a passed gate. A person signs every
change to a default of the package. For their own session a person may
let a rule they registered with the proposal
([`hr_signoff_rule()`](https://elkronos.github.io/harnessr/reference/hr_signoff_rule.md))
sign instead. That signature says a rule made it, and can register a
profile for the session and nothing more: never a cap, a safety or
acceptance setting, code, a test, a grader or a package default. Nothing
else in harnessr applies a change by itself; code changes it drafts are
patches
([`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md))
for review. The NEWS entry for a changed default reads:

    * The default of `<setting>` is now `<new>` (was `<old>`). Registered
      <date> as proposal `<name>` (hash `<first 12 characters>`); the gate on
      <n> held-out tasks in <C> clusters gave <estimate> (95% interval
      <lower> to <upper>) against a margin of <margin>; signed off by
      <person> (`<sign-off hash, 12 characters>`).

### Labels on pull requests

The pull request checks fail on some changes until a maintainer has
reviewed them and added a label:

| Label | What it allows |
|----|----|
| `tests-reviewed` | removing an `expect_*()` call, adding a `skip()`, or adding a row to `allowed.csv`, `doc-uses-internal.csv` or `dash-allowed.csv` |
| `deps-reviewed` | adding a package to `DESCRIPTION` (it must be on CRAN either way) |
| `exports-reviewed` | removing an export from `NAMESPACE`; list it under “## Removed” in `NEWS.md` with what to use instead |

No label lets a commit message carry a `Co-Authored-By` trailer, a link
to a chat or session, or a “Generated with” line. Reword the commit
instead. This applies to commit messages only, not to the files.

### When a test disagrees with your change

Report a conflicting test, never edit it to pass. A test that fails
after your change is either a bug your change introduced or a test that
encodes a decision your change reverses. Either way, say which test and
why in the pull request, and let the review decide. Weakening a test,
skipping it or rewriting its expected value to match new output hides
exactly the change the test exists to show.
