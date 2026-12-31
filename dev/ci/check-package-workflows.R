# Run from the source root. Each platform must report its own check.
read_ci <- function(path) yaml::read_yaml(file.path(".github", path), eval.expr = FALSE)
# yaml reads the unquoted key 'on' as TRUE.
triggers <- function(x) if (is.null(x[["on"]])) x[["TRUE"]] else x[["on"]]
linux <- read_ci("workflows/R-CMD-check.yaml")
mac <- read_ci("workflows/R-CMD-check-macos.yaml")
wider <- read_ci("workflows/wider-checks.yaml")
parts <- read_ci("workflows/package-check.yaml")
shared <- read_ci("actions/check-r-package/action.yaml")

# The jobs take about 35 minutes at most. A higher limit here is not the way
# to let one grow: divide it (CONTRIBUTING.md, "How long the checks may take").
longest <- 60L

# Every second attempt asks for the other kind of Mac.
even <- "contains(fromJSON('[\"2\", \"4\", \"6\", \"8\", \"10\"]'), github.run_attempt)"
runs_on <- paste0("${{ ", even, " && inputs.second-os || inputs.os }}")
checkout <- function(step) identical(step, list(uses = "actions/checkout@v5"))
check_step <- function(...) list(uses = "./.github/actions/check-r-package",
                                 with = list("r-version" = "${{ inputs.r-version }}", ...))
complete <- function(line) list(name = "Record completion", id = "complete", run = line, shell = "bash")
artifact <- "package-${{ inputs.os }}-${{ inputs.r-version }}"

# package-check.yaml holds the whole check of one platform between its three
# jobs. Compare them in full: a flag, a condition or a step more or less
# changes what is checked.
stopifnot(identical(parts$name, "package-check"),
          identical(names(triggers(parts)), "workflow_call"),
          identical(parts$permissions, list(contents = "read")), is.null(parts$concurrency),
          setequal(names(parts), c("name", if (is.null(parts[["on"]])) "TRUE" else "on",
                                   "permissions", "env", "jobs")),
          identical(parts$env, list(
            GITHUB_PAT = "${{ secrets.GITHUB_TOKEN }}", R_KEEP_PKG_SOURCE = TRUE,
            HARNESSR_TEST_JOBS = "${{ inputs.test-jobs }}", "_R_CHECK_FORCE_SUGGESTS_" = FALSE,
            OPENAI_API_KEY = "")),
          identical(names(parts$jobs), c("package", "guides", "tests")))
call <- triggers(parts)$workflow_call
tests_keys <- paste0("tests_", 1:3)
stopifnot(identical(call$outputs, c(
            list(package = list(value = "${{ jobs.package.outputs.passed }}"),
                 guides = list(value = "${{ jobs.guides.outputs.passed }}")),
            stats::setNames(lapply(tests_keys, function(k) list(value = paste0("${{ jobs.tests.outputs.", k, " }}"))),
                            tests_keys))),
          all(vapply(call$inputs[c("os", "r-version", "tests")], function(x) isTRUE(x$required), logical(1))),
          identical(call$inputs[["second-os"]]$default, ""), identical(call$inputs[["test-jobs"]]$default, ""))
passed <- list(passed = "${{ steps.complete.outputs.passed }}")
done <- complete("echo \"passed=passed\" >> \"$GITHUB_OUTPUT\"")
stopifnot(
  identical(parts$jobs$package, list(
    "runs-on" = runs_on, "timeout-minutes" = parts$jobs$package[["timeout-minutes"]], outputs = passed,
    steps = list(
      list(uses = "actions/checkout@v5"),
      check_step(part = "package", "build-args" = '"--no-manual"',
                 args = 'c("--no-manual", "--no-tests", "--no-vignettes")'),
      list(name = "Keep the source package for the guides", uses = "actions/upload-artifact@v4",
           with = list(name = artifact, path = "check/harnessr_*.tar.gz",
                       "if-no-files-found" = "error", overwrite = TRUE, "retention-days" = 7L)),
      done))),
  identical(parts$jobs$guides, list(
    needs = "package", "runs-on" = runs_on,
    "timeout-minutes" = parts$jobs$guides[["timeout-minutes"]], outputs = passed,
    steps = list(
      list(uses = "actions/checkout@v5"),
      list(uses = "actions/download-artifact@v4", with = list(name = artifact, path = "built")),
      list(name = "Unpack the source package", run = "tar -xzf built/harnessr_*.tar.gz -C built",
           shell = "bash"),
      check_step(part = "guides", folder = "built/harnessr",
                 "build-args" = 'c("--no-manual", "--no-build-vignettes")',
                 args = 'c("--no-manual", "--no-examples")'),
      done))),
  identical(parts$jobs$tests, list(
    name = "tests (${{ matrix.part }})",
    strategy = list("fail-fast" = FALSE, "max-parallel" = "${{ inputs.tests-at-once }}",
                    matrix = list(part = "${{ fromJSON(inputs.tests) }}")),
    "runs-on" = runs_on, "timeout-minutes" = parts$jobs$tests[["timeout-minutes"]],
    outputs = stats::setNames(as.list(paste0("${{ steps.complete.outputs.", tests_keys, " }}")), tests_keys),
    env = list(PART = "${{ matrix.part }}"),
    steps = list(
      list(uses = "actions/checkout@v5"),
      check_step(part = "${{ matrix.part }}",
                 "build-args" = 'c("--no-manual", "--no-build-vignettes")',
                 args = 'c("--no-manual", "--no-examples", "--ignore-vignettes")'),
      complete("echo \"tests_${PART%% *}=passed\" >> \"$GITHUB_OUTPUT\"")))))
for (j in parts$jobs) stopifnot(is.integer(j[["timeout-minutes"]]), j[["timeout-minutes"]] <= longest)

# One platform: the call that runs its parts, and the job with the required
# name. Run that job's own script with each part missing and each result.
check_platform <- function(workflow, id, title, shares, with) {
  call_id <- paste0(id, "-parts")
  tests <- paste0("[", paste0('"', seq_len(shares), " of ", shares, '"', collapse = ", "), "]")
  got <- workflow$jobs[[call_id]]
  stopifnot(identical(got[names(got) != "with"], list(
              name = paste(title, "parts"), uses = "./.github/workflows/package-check.yaml")),
            setequal(names(got$with), c(names(with), "tests")),
            identical(got$with[names(with)], with), identical(got$with$tests, tests))
  gate <- workflow$jobs[[id]]
  vars <- c("PACKAGE", "GUIDES", paste0("TESTS_", seq_len(shares)))
  need <- paste0("${{ needs.", call_id, ".")
  stopifnot(identical(gate[names(gate) != "steps"], list(
              name = title, needs = call_id, "if" = "${{ always() }}", "runs-on" = "ubuntu-latest",
              "timeout-minutes" = 5L)),
            length(gate$steps) == 1L,
            setequal(names(gate$steps[[1L]]), c("name", "env", "run", "shell")),
            identical(gate$steps[[1L]]$shell, "bash"),
            identical(gate$steps[[1L]]$env, stats::setNames(
              as.list(c(paste0(need, "result }}"), paste0(need, "outputs.", tolower(vars), " }}"))),
              c("RESULT", vars))))
  script <- tempfile(fileext = ".sh")
  on.exit(unlink(script))
  writeLines(gate$steps[[1L]]$run, script)
  passes <- function(result, without = NULL) {
    env <- c(paste0("RESULT=", result), paste0(vars, "=", ifelse(vars %in% without, "", "passed")))
    system2("bash", c("-eo", "pipefail", shQuote(script)), env = env, stdout = FALSE, stderr = FALSE) == 0L
  }
  stopifnot(passes("success"))
  for (v in vars) stopifnot(!passes("success", v))
  for (state in c("failure", "cancelled", "skipped", "")) stopifnot(!passes(state))
  title
}
check_caller <- function(workflow, name, jobs) {
  branches <- list(branches = c("main", "master"))
  stopifnot(identical(workflow$name, name), identical(triggers(workflow)$pull_request, branches),
            setequal(names(triggers(workflow)), c("workflow_call", "pull_request", "workflow_dispatch")),
            identical(workflow$permissions, list(contents = "read")),
            identical(workflow$concurrency[["cancel-in-progress"]], "${{ github.event_name == 'pull_request' }}"),
            is.null(workflow$env), setequal(names(workflow$jobs), jobs))
}
check_caller(linux, "R-CMD-check", c("release-parts", "release", "oldrel-parts", "oldrel"))
check_caller(mac, "R-CMD-check-macos", c("macos-parts", "macos"))
check_caller(wider, "wider-checks", c("minimum-parts", "minimum", "windows-parts", "windows", "optional"))
stopifnot(is.null(wider$jobs$optional[["if"]]), is.null(wider$jobs$optional[["needs"]]),
          is.null(wider$jobs$optional[["continue-on-error"]]),
          identical(wider$jobs$optional$name, "SQLite and PDF tests"),
          identical(wider$jobs$optional$env$OPENAI_API_KEY, ""))
# The Mac jobs here must leave two of five Macs to the CRAN checks: two
# shares of the tests at once, beside the package or then its guides.
titles <- c(
  check_platform(linux, "release", "ubuntu-latest (R release)", 1L,
                 list(os = "ubuntu-latest", "r-version" = "release")),
  check_platform(linux, "oldrel", "ubuntu-latest (R oldrel-1)", 1L,
                 list(os = "ubuntu-latest", "r-version" = "oldrel-1")),
  check_platform(mac, "macos", "macOS (R release)", 3L,
                 list(os = "macos-26-intel", "second-os" = "macos-latest", "r-version" = "release",
                      "tests-at-once" = 2L, "test-jobs" = "2")),
  check_platform(wider, "minimum", "ubuntu-latest (R 4.1)", 1L,
                 list(os = "ubuntu-latest", "r-version" = "4.1")),
  check_platform(wider, "windows", "windows-latest (R release)", 2L,
                 list(os = "windows-latest", "r-version" = "release")))
# The merge evidence asks for those same names.
evidence <- readLines("dev/ci/verify-merge.py")
for (title in titles) stopifnot(sum(grepl(paste0('"', title, '"'), evidence, fixed = TRUE)) == 1L)

steps <- shared$runs$steps
stopifnot(identical(shared$runs$using, "composite"),
          setequal(names(shared$inputs), c("r-version", "part", "folder", "build-args", "args")),
          all(vapply(shared$inputs[c("r-version", "part", "build-args", "args")],
                     function(x) isTRUE(x$required) && is.null(x$default), logical(1))),
          identical(shared$inputs$folder$default, "."),
          identical(steps[[1L]]$with[["r-version"]], "${{ inputs.r-version }}"),
          identical(sub("@.*", "", vapply(steps, "[[", "", "uses")),
                    paste0("r-lib/actions/", c("setup-r", "setup-pandoc",
                                               "setup-r-dependencies", "check-r-package"))),
          identical(steps[[3L]]$with$dependencies, '"hard"'),
          identical(strsplit(trimws(steps[[3L]]$with[["extra-packages"]]), "\n")[[1L]],
                    paste0("any::", c("testthat", "withr", "rcmdcheck", "knitr", "rmarkdown"))),
          isTRUE(steps[[4L]]$with[["upload-snapshots"]]),
          identical(steps[[4L]]$with[["working-directory"]], "${{ inputs.folder }}"),
          identical(steps[[4L]]$with$build_args, "${{ inputs.build-args }}"),
          identical(steps[[4L]]$with$args, "${{ inputs.args }}"),
          identical(steps[[4L]]$with[["error-on"]], '"warning"'),
          identical(steps[[4L]]$env, list(
            HARNESSR_TEST_RUNNER = "${{ github.workspace }}/dev/ci/parallel-tests.R",
            HARNESSR_TEST_PART = "${{ inputs.part }}",
            "_R_CHECK_USE_CODETOOLS_" = "${{ inputs.part == 'package' }}")),
          file.exists("dev/ci/parallel-tests.R"),
          any(grepl('Sys.getenv("HARNESSR_TEST_RUNNER")', readLines("tests/testthat.R"), fixed = TRUE)),
          any(grepl('Sys.getenv("HARNESSR_TEST_PART")', readLines("dev/ci/parallel-tests.R"), fixed = TRUE)))
for (name in c("artifact-name", "snapshot-artifact-name")) {
  # Two parts, or two attempts of one, must not upload under the same name.
  for (key in c("runner.os", "inputs.r-version", "inputs.part", "github.run_attempt")) {
    stopifnot(grepl(paste0("${{ ", key, " }}"), steps[[4L]]$with[[name]], fixed = TRUE))
  }
}
# retry-macos.yaml reads the fourth step of the action as the check itself.
retry <- readLines(".github/workflows/retry-macos.yaml")
stopifnot(length(steps) == 4L, any(grepl("r-lib_actions_4;outcome=", retry, fixed = TRUE)))
for (step in steps) stopifnot(is.null(step[["if"]]), is.null(step[["continue-on-error"]]))
cat("Every platform runs all parts of the same package check.\n")

cran <- read_ci("workflows/cran-check.yaml")
job <- cran$jobs[["as-cran"]]
cran_steps <- read_ci("actions/check-as-cran/action.yaml")$runs$steps
headers <- cran_steps[[3L]]
stopifnot(identical(headers[["if"]], "runner.os == 'macOS' && runner.arch == 'ARM64'"),
          is.null(headers[["continue-on-error"]]), identical(headers$shell, "bash"),
          grepl("libintl.h", headers$run, fixed = TRUE),
          grepl("CPATH=", headers$run, fixed = TRUE))
cran_steps <- cran_steps[-3L]
check <- cran_steps[[4L]]
retry_ci <- read_ci("workflows/retry-macos.yaml")
retry_job <- retry_ci$jobs$retry
stopifnot(identical(cran$name, "cran-check"),
          identical(triggers(cran)$schedule, list(list(cron = "17 5 * * 1"))),
          identical(job$strategy[["fail-fast"]], FALSE),
          identical(job$strategy$matrix, list(
            os = c("ubuntu-latest", "windows-latest"), r = c("release", "devel"))),
          identical(job[["runs-on"]], "${{ matrix.os }}"),
          identical(job[["timeout-minutes"]], 120L),
          identical(job$name, "as CRAN, ${{ matrix.os }} (R ${{ matrix.r }})"),
          identical(job$steps[[2L]]$uses, "./.github/actions/check-as-cran"),
          identical(job$steps[[2L]]$with[["r-version"]], "${{ matrix.r }}"),
          identical(sub("@.*", "", vapply(cran_steps, "[[", "", "uses")),
                    paste0("r-lib/actions/", c("setup-r", "setup-pandoc",
                                               "setup-r-dependencies", "check-r-package"))),
          identical(cran_steps[[1L]]$with[["r-version"]], "${{ inputs.r-version }}"),
          identical(check$env$NOT_CRAN, "false"),
          identical(check$with$args, 'c("--no-manual", "--as-cran")'),
          identical(check$with[["error-on"]], '"warning"'),
          identical(triggers(retry_ci)$workflow_run,
                    list(workflows = c(mac$name, "cran-macos-release", "cran-macos-devel",
                                       cran$name, linux$name, "wider-checks", "verify-main"), types = "completed")),
          identical(triggers(retry_ci)$schedule, list(list(cron = "17,47 * * * *"))),
          identical(retry_job[["if"]], paste0("github.event_name == 'schedule' || ",
                    "(contains(fromJSON('[\"failure\",\"cancelled\"]'), github.event.workflow_run.conclusion) && ",
                    "github.event.workflow_run.run_attempt < 5)")),
          length(retry_job$steps) == 1L, is.null(retry_job$steps[[1L]]$uses))
for (ver in c("release", "devel")) {
  name <- paste0("cran-macos-", ver)
  single <- read_ci(paste0("workflows/", name, ".yaml"))
  expected <- job
  expected$strategy$matrix <- list(os = "macos-26-intel", r = ver)
  expected[["timeout-minutes"]] <- 150L
  expected[["runs-on"]] <- paste0("${{ ", even, " && 'macos-latest' || matrix.os }}")
  stopifnot(identical(single$name, name), identical(triggers(single), triggers(cran)),

            identical(single$jobs, list("as-cran" = expected)))
}
for (step in c(job$steps, cran_steps)) {
  stopifnot(is.null(step[["if"]]), is.null(step[["continue-on-error"]]))
}

# Only the evidence job may decide to reuse the PR matrix. All seven
# fallback workflows must run at the caller's SHA with distinct groups.
main <- read_ci("workflows/verify-main.yaml")
targets <- c(linux$name, mac$name, "cran-check", "cran-macos-release",
             "cran-macos-devel", "wider-checks", "tests")
stopifnot(identical(triggers(main)$push$branches, c("main", "master")),
          identical(main$jobs$evidence$outputs$reuse, "${{ steps.verify.outputs.reuse }}"),
          identical(main$jobs$evidence$steps[[2L]]$run, "python3 dev/ci/verify-merge.py"),
          length(main$jobs) == length(targets) + 1L)
for (target in targets) {
  file <- paste0("workflows/", target, ".yaml")
  wf <- read_ci(file)
  run <- main$jobs[[tolower(target)]]
  stopifnot(identical(wf$name, target),
            all(c("workflow_call", "pull_request", "workflow_dispatch") %in% names(triggers(wf))),
            !"push" %in% names(triggers(wf)),
            identical(wf$concurrency$group,
                      paste0(target, "-${{ github.event.pull_request.number || github.sha }}")),
            identical(wf$concurrency[["cancel-in-progress"]], "${{ github.event_name == 'pull_request' }}"),
            identical(run$uses, paste0("./.github/", file)),
            identical(run$needs, "evidence"),
            identical(run[["if"]], "${{ !cancelled() && needs.evidence.outputs.reuse != 'true' }}"))
}

# Replay the workflow script offline. The stub runs its actual jq filters.
local({
  path <- tempfile()
  dir.create(path)
  on.exit(unlink(path, recursive = TRUE))
  script <- file.path(path, "retry.sh")
  writeLines(retry_job$steps[[1L]]$run, script)
  stub <- file.path(path, "gh")
  writeLines(c(
    "#!/bin/bash",
    'case "$2" in',
    '  */cran-check.yaml/runs"?branch=main&head_sha=abc&per_page=1") jq -r "$4" "$FIXTURE" ;;',
    '  */workflows/*.yaml/runs*) exit 0 ;;',
    '  */pulls/7) echo abc ;;',
    '  */runs/42) if [[ "$4" == ".run_attempt" ]]; then echo "$AFTER"; else jq -r "$4" "$FIXTURE"; fi ;;',
    '  */jobs"?per_page=100") [[ "$5" == --paginate ]] && jq -r "$4" "$FIXTURE" ;;',
    '  */1/annotations|*/2/annotations) echo "The job was not acquired by Runner" ;;',
    '  */5/annotations) echo "The hosted runner lost communication with the server." ;;',
    '  */annotations) echo "Cancelled by user" ;;',
    '  */7/logs) echo "::error::PACKAGE did not finish successfully." ;;',
    '  */logs) echo "Failed to download action ENOTFOUND"',
    '    if [[ "$2" == */4/logs ]]; then echo "end-action id=r-lib_actions_4;outcome=failure"; fi ;;',
    '  rerun) [[ "$AFTER" == 0 && "$*" == "run rerun 42 --failed" ]] && echo "retried" ;;',
    '  *) exit 1 ;;',
    'esac'), stub)
  Sys.chmod(stub, "0755")
  mac_job <- function(id, steps = 0, result = "cancelled", os = "macos-26-intel",
                      name = paste("job", id)) {
    if (is.numeric(steps)) steps <- rep("{}", steps)
    sprintf('{"id":%d,"name":"%s","steps":[%s],"conclusion":"%s","labels":["%s"]}',
            id, name, paste(steps, collapse = ","), result, os)
  }
  replay <- function(..., workflow = cran$name, expected = FALSE, scheduled = NULL,
                     event = "schedule", conclusion = "failure", active = FALSE, head = "abc",
                     after = 0L) {
    fixture <- file.path(path, "jobs.json")
    runs <- sprintf('{"id":42,"run_attempt":%d,"event":"%s","conclusion":"%s"}',
                    if (is.null(scheduled)) 1L else scheduled, event, conclusion)
    state <- if (active) "in_progress" else "completed"
    writeLines(paste0('{"status":"', state, '","run_attempt":', if (is.null(scheduled)) 1L else scheduled,
                      ',"jobs":[', paste(c(...), collapse = ","), '],"workflow_runs":[', runs, ']}'), fixture)
    trigger <- if (is.null(scheduled)) "workflow_run" else "schedule"
    out <- suppressWarnings(system2("bash", c("-eo", "pipefail", shQuote(script)), stdout = TRUE, stderr = TRUE,
                   env = c(paste0("PATH=", shQuote(paste(path, Sys.getenv("PATH"), sep = ":"))),
                           paste0("FIXTURE=", shQuote(fixture)), paste0("WORKFLOW=", workflow),
                           "GITHUB_REF_NAME=main", "GITHUB_SHA=abc", paste0("GITHUB_EVENT_NAME=", trigger),
                           paste0("SOURCE_EVENT=", event), paste0("SOURCE_SHA=", head), "SOURCE_PR=7",
                           paste0("AFTER=", after), "GH_REPO=test/test", "RUN_ID=42", "ATTEMPT=1", "GH_TOKEN=")))
    stopifnot(identical(is.null(attr(out, "status")), after != 1L),
              any(grepl("Recovery already started", out, fixed = TRUE)) == (after == 2L),
              sum(out == "retried") == as.integer(expected))
  }
  replay(mac_job(1), mac_job(2, result = "failure"), mac_job(3, 9, "success"), expected = TRUE)
  replay(mac_job(1), mac_job(2, os = "windows-latest"), expected = TRUE)
  replay(mac_job(1, os = "self-hosted"))
  replay(mac_job(1), active = TRUE)
  replay(mac_job(1), after = 2L)
  replay(mac_job(1), after = 1L)
  replay(mac_job(1), event = "pull_request", expected = TRUE)
  replay(mac_job(1), event = "pull_request", head = "superseded")
  replay(mac_job(1), mac_job(2, 9, "failure"))
  replay(mac_job(3))
  replay(mac_job(1, 9, "success"))
  replay(mac_job(1), workflow = mac$name, expected = TRUE)
  replay(mac_job(3, 2, "failure"), workflow = mac$name, expected = TRUE)
  replay(mac_job(4, 6, "failure"), workflow = mac$name)

  # Run 51393377228 lost the Mac with the package step still in progress.
  lost <- c(rep('{"status":"completed","conclusion":"success"}', 2),
            '{"status":"in_progress","conclusion":null}', rep('{"status":"pending"}', 2))
  replay(mac_job(5, lost, "failure"), workflow = mac$name, expected = TRUE)
  replay(mac_job(5, lost, "failure", "macos-latest"), mac_job(1), expected = TRUE)
  replay(mac_job(5, lost, "failure"), mac_job(3, 5, "failure", "windows-latest"))
  replay(mac_job(5, lost, "cancelled"), expected = TRUE)
  # On main run 51646406544 lost the R-devel Mac after setup, while
  # the release Mac was still running. Preserve the exact step states.
  devel <- c(rep(lost[1L], 5L), lost[3:5])
  replay(mac_job(5, devel, "failure"), workflow = "cran-macos-devel", expected = TRUE)
  replay(mac_job(5, lost, "failure", "ubuntu-latest"), workflow = linux$name, expected = TRUE)
  replay(mac_job(3, lost, "cancelled"))
  replay(mac_job(5, c(lost, '{"conclusion":"failure"}'), "failure"))
  replay(mac_job(5, 3, "failure"))
  replay(mac_job(1), scheduled = 5, expected = TRUE)
  replay(mac_job(1), scheduled = 9, expected = TRUE)
  replay(mac_job(1), scheduled = 10)
  replay(mac_job(1), scheduled = 4, expected = TRUE)
  replay(mac_job(1), scheduled = 5, event = "pull_request")
  replay(mac_job(1), scheduled = 5, conclusion = "cancelled", expected = TRUE)
  replay(mac_job(3), scheduled = 5, conclusion = "cancelled")
  replay(mac_job(5, lost, "failure"), scheduled = 5, expected = TRUE)

  # The job that requires every part fails with the part. It is looked past
  # when each part that failed was lost, and never otherwise.
  ended <- c('{"status":"completed","conclusion":"success"}', '{"status":"completed","conclusion":"failure"}')
  for (title in titles) for (prefix in c("", "r-cmd-check-macos / ")) {
    whole <- paste0(prefix, title)
    gate <- function(result = "failure") mac_job(7, ended, result, "ubuntu-latest", whole)
    part <- function(name, id, ...) mac_job(id, ..., name = paste0(whole, " parts / ", name))
    retried <- function(...) replay(..., workflow = mac$name, expected = TRUE)
    refused <- function(...) replay(..., workflow = mac$name)
    retried(part("tests (2 of 3)", 5, lost, "failure"), gate())
    retried(gate(), part("tests (2 of 3)", 5, lost, "failure"))
    retried(part("package", 5, lost, "failure"), part("guides", 6, 0, "skipped"), gate())
    retried(part("package", 1), part("tests (1 of 3)", 5, lost, "failure"), gate())
    # A real failure, alone or beside a lost part, and in either order.
    refused(part("tests (2 of 3)", 4, ended, "failure"), gate())
    refused(gate(), part("tests (2 of 3)", 4, ended, "failure"))
    refused(part("package", 5, lost, "failure"), part("tests (1 of 3)", 4, ended, "failure"), gate())
    refused(part("tests (1 of 3)", 4, ended, "failure"), part("package", 5, lost, "failure"), gate())
    # A part someone cancelled, and a run someone cancelled.
    refused(part("package", 3, ended[1L], "cancelled"), gate())
    refused(part("package", 5, lost, "failure"), gate("cancelled"))
    # The last job failed with every part passed, or with parts of another check.
    refused(gate())
    refused(part("package", 6, ended[1L], "success"), gate())
    refused(gate(), mac_job(5, lost, "failure", name = "another check parts / package"))
    refused(gate(), mac_job(5, lost, "failure", name = paste(whole, "extra")))
  }

  # The parts of tests.yaml are its job "source", one for each group, and "tests"
  # requires them all. Read from the workflow, so that a new name shows here.
  suite <- read_ci("workflows/tests.yaml")$jobs
  part_name <- sub("${{ matrix.part }}", "2", suite$source$name, fixed = TRUE)
  stopifnot(identical(suite$tests$needs, "source"), is.null(suite$tests$name))
  for (prefix in c("", "tests / ")) {
    linux_job <- function(id, steps, result, name) mac_job(id, steps, result, "ubuntu-latest", paste0(prefix, name))
    gate <- linux_job(7, ended, "failure", "tests")
    on_main <- function(...) replay(..., workflow = main$name)
    replay(linux_job(5, lost, "failure", part_name), gate, workflow = main$name, expected = TRUE)
    replay(gate, linux_job(5, lost, "failure", part_name), workflow = main$name, expected = TRUE)
    on_main(gate)
    on_main(linux_job(4, ended, "failure", part_name), gate)
    on_main(linux_job(5, lost, "failure", "container"), gate)
    on_main(linux_job(5, lost, "failure", part_name), linux_job(7, ended, "failure", "more tests"))
  }
})
cat("Monday CRAN checks and Mac retry decisions verified.\n")
