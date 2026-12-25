# Run from the source root. Each platform must report its own check.
read_ci <- function(path) yaml::read_yaml(file.path(".github", path), eval.expr = FALSE)
linux <- read_ci("workflows/R-CMD-check.yaml")
mac <- read_ci("workflows/R-CMD-check-macos.yaml")
shared <- read_ci("actions/check-r-package/action.yaml")
stopifnot(identical(linux$name, "R-CMD-check"), identical(mac$name, "R-CMD-check-macos"),
          identical(mac$concurrency[["cancel-in-progress"]],
                    "${{ github.event_name == 'pull_request' }}"))

check_job <- function(workflow, runs_on = "${{ matrix.config.os }}", os = runs_on) {
  # yaml reads the unquoted key 'on' as TRUE.
  triggers <- workflow[["on"]]
  if (is.null(triggers)) triggers <- workflow[["TRUE"]]
  branches <- list(branches = c("main", "master"))
  stopifnot(identical(triggers$pull_request, branches),
            setequal(names(triggers), c("workflow_call", "pull_request", "workflow_dispatch")),
            identical(workflow$permissions, list(contents = "read")),
            length(workflow$jobs) == 1L)
  j <- workflow$jobs[[1L]]
  stopifnot(is.null(j[["if"]]), is.null(j[["permissions"]]), is.null(j[["continue-on-error"]]),
            identical(j$env$OPENAI_API_KEY, ""),
            length(j$steps) == 2L, startsWith(j$steps[[1L]]$uses, "actions/checkout@"),
            identical(j$steps[[2L]]$uses, "./.github/actions/check-r-package"))
  stopifnot(identical(j[["runs-on"]], runs_on),
            identical(j$name, paste0(os, " (R ${{ matrix.config.r }})")),
            identical(j[["timeout-minutes"]], "${{ matrix.config.timeout }}"),
            identical(j$steps[[2L]]$with[["r-version"]], "${{ matrix.config.r }}"),
            identical(j$strategy[["fail-fast"]], FALSE))
  j
}
# The macOS check asks for an Intel Mac, and every second attempt for an
# Apple silicon one.
m <- check_job(mac, paste0("${{ contains(fromJSON('[\"2\", \"4\", \"6\", \"8\", \"10\"]'), github.run_attempt) && ",
                           "'macos-latest' || matrix.config.os }}"), os = "macOS")
l <- check_job(linux)
stopifnot(identical(m$env$HARNESSR_TEST_JOBS, "2"),
          identical(m$env[names(m$env) != "HARNESSR_TEST_JOBS"], l$env),
          identical(m$strategy$matrix$config, list(
            list(os = "macos-26-intel", r = "release", timeout = 180L, id = "0"))),
          identical(l$strategy$matrix$config, list(
            list(os = "ubuntu-latest", r = "release", timeout = 75L, id = "1"),
            list(os = "ubuntu-latest", r = "oldrel-1", timeout = 75L, id = "2"))))

steps <- shared$runs$steps
stopifnot(identical(shared$runs$using, "composite"),
          isTRUE(shared$inputs[["r-version"]]$required),
          identical(steps[[1L]]$with[["r-version"]], "${{ inputs.r-version }}"),
          identical(sub("@.*", "", vapply(steps, "[[", "", "uses")),
                    paste0("r-lib/actions/", c("setup-r", "setup-pandoc",
                                               "setup-r-dependencies", "check-r-package"))),
          identical(steps[[3L]]$with$dependencies, '"hard"'),
          identical(strsplit(trimws(steps[[3L]]$with[["extra-packages"]]), "\n")[[1L]],
                    paste0("any::", c("testthat", "withr", "rcmdcheck", "knitr", "rmarkdown"))),
          isTRUE(steps[[4L]]$with[["upload-snapshots"]]),
          identical(steps[[4L]]$with$args, 'c("--no-manual")'),
          identical(steps[[4L]]$with[["error-on"]], '"warning"'),
          identical(steps[[4L]]$env, list(
            HARNESSR_TEST_RUNNER = "${{ github.workspace }}/dev/ci/parallel-tests.R")),
          file.exists("dev/ci/parallel-tests.R"),
          any(grepl('Sys.getenv("HARNESSR_TEST_RUNNER")', readLines("tests/testthat.R"), fixed = TRUE)))
# retry-macos.yaml reads the fourth step of the action as the check itself.
retry <- readLines(".github/workflows/retry-macos.yaml")
stopifnot(length(steps) == 4L, any(grepl("r-lib_actions_4;outcome=", retry, fixed = TRUE)))
for (step in c(m$steps, l$steps, steps)) {
  stopifnot(is.null(step[["if"]]), is.null(step[["continue-on-error"]]))
}
cat("Linux and macOS run the same package check in separate workflows.\n")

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
triggers <- function(x) if (is.null(x[["on"]])) x[["TRUE"]] else x[["on"]]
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
  expected[["runs-on"]] <- sub("matrix.config.os", "matrix.os", m[["runs-on"]], fixed = TRUE)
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
    '  */jobs) jq -r "$4" "$FIXTURE" ;;',
    '  */1/annotations|*/2/annotations) echo "The job was not acquired by Runner" ;;',
    '  */5/annotations) echo "The hosted runner lost communication with the server." ;;',
    '  */annotations) echo "Cancelled by user" ;;',
    '  */logs) echo "Failed to download action ENOTFOUND"',
    '    if [[ "$2" == */4/logs ]]; then echo "end-action id=r-lib_actions_4;outcome=failure"; fi ;;',
    '  rerun) [[ "$AFTER" == 0 && "$*" == "run rerun 42 --failed" ]] && echo "retried" ;;',
    '  *) exit 1 ;;',
    'esac'), stub)
  Sys.chmod(stub, "0755")
  mac_job <- function(id, steps = 0, result = "cancelled", os = "macos-26-intel") {
    if (is.numeric(steps)) steps <- rep("{}", steps)
    sprintf('{"id":%d,"steps":[%s],"conclusion":"%s","labels":["%s"]}',
            id, paste(steps, collapse = ","), result, os)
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
})
cat("Monday CRAN checks and Mac retry decisions verified.\n")
