# Run from the source root. Each platform must report its own check.
read_ci <- function(path) yaml::read_yaml(file.path(".github", path), eval.expr = FALSE)
linux <- read_ci("workflows/R-CMD-check.yaml")
mac <- read_ci("workflows/R-CMD-check-macos.yaml")
shared <- read_ci("actions/check-r-package/action.yaml")
stopifnot(identical(linux$name, "R-CMD-check"), identical(mac$name, "R-CMD-check-macos"),
          identical(mac$concurrency, linux$concurrency),
          identical(mac$concurrency$group,
                    "${{ github.workflow }}-${{ github.event.pull_request.number || github.sha }}"),
          identical(mac$concurrency[["cancel-in-progress"]],
                    "${{ github.event_name == 'pull_request' }}"))

check_job <- function(workflow, runs_on = "${{ matrix.config.os }}", os = runs_on) {
  # yaml reads the unquoted key 'on' as TRUE.
  triggers <- workflow[["on"]]
  if (is.null(triggers)) triggers <- workflow[["TRUE"]]
  branches <- list(branches = c("main", "master"))
  stopifnot(identical(triggers$push, branches), identical(triggers$pull_request, branches),
            setequal(names(triggers), c("push", "pull_request", "workflow_dispatch")),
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
check <- job$steps[[5L]]
retry_ci <- read_ci("workflows/retry-macos.yaml")
retry_job <- retry_ci$jobs$retry
triggers <- function(x) if (is.null(x[["on"]])) x[["TRUE"]] else x[["on"]]
stopifnot(identical(cran$name, "cran-check"),
          identical(triggers(cran)$schedule, list(list(cron = "17 5 * * 1"))),
          identical(job$strategy[["fail-fast"]], FALSE),
          identical(job$strategy$matrix, list(
            os = c("ubuntu-latest", "windows-latest", "macos-26-intel"),
            r = c("release", "devel"))),
          identical(job[["runs-on"]], paste0(
            "${{ matrix.os == 'macos-26-intel' && contains(fromJSON('[\"2\", \"4\", \"6\", \"8\", \"10\"]'), ",
            "github.run_attempt) && 'macos-latest' || matrix.os }}")),
          identical(job[["timeout-minutes"]], "${{ matrix.os == 'macos-26-intel' && 150 || 120 }}"),
          identical(job$name, "as CRAN, ${{ matrix.os }} (R ${{ matrix.r }})"),
          identical(check$env$NOT_CRAN, "false"),
          identical(check$with$args, 'c("--no-manual", "--as-cran")'),
          identical(check$with[["error-on"]], '"warning"'),
          identical(triggers(retry_ci)$workflow_run,
                    list(workflows = c(mac$name, cran$name), types = "completed")),
          identical(triggers(retry_ci)$schedule, list(list(cron = "37 */3 * * *"))),
          identical(retry_job[["if"]], paste0("github.event_name == 'schedule' || ",
                    "(github.event.workflow_run.conclusion == 'failure' && ",
                    "github.event.workflow_run.run_attempt < 5)")),
          length(retry_job$steps) == 1L, is.null(retry_job$steps[[1L]]$uses))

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
    '  */R-CMD-check-macos.yaml/runs*) exit 0 ;;',
    '  */jobs) jq -r "$4" "$FIXTURE" ;;',
    '  */1/annotations|*/2/annotations) echo "The job was not acquired by Runner" ;;',
    '  */5/annotations) echo "The hosted runner lost communication with the server." ;;',
    '  */annotations) echo "Cancelled by user" ;;',
    '  */logs) echo "Failed to download action ENOTFOUND"',
    '    if [[ "$2" == */4/logs ]]; then echo "end-action id=r-lib_actions_4;outcome=failure"; fi ;;',
    '  rerun) [[ "$*" == "run rerun 42 --failed" ]] && echo "retried" ;;',
    '  *) exit 1 ;;',
    'esac'), stub)
  Sys.chmod(stub, "0755")
  mac_job <- function(id, steps = 0, result = "cancelled", os = "macos-26-intel") {
    if (is.numeric(steps)) steps <- rep("{}", steps)
    sprintf('{"id":%d,"steps":[%s],"conclusion":"%s","labels":["%s"]}',
            id, paste(steps, collapse = ","), result, os)
  }
  replay <- function(..., workflow = cran$name, expected = FALSE, scheduled = NULL,
                     event = "schedule", conclusion = "failure") {
    fixture <- file.path(path, "jobs.json")
    runs <- sprintf('{"id":42,"run_attempt":%d,"event":"%s","conclusion":"%s"}',
                    if (is.null(scheduled)) 1L else scheduled, event, conclusion)
    writeLines(paste0('{"jobs":[', paste(c(...), collapse = ","), '],"workflow_runs":[', runs, ']}'), fixture)
    trigger <- if (is.null(scheduled)) "workflow_run" else "schedule"
    out <- system2("bash", c("-eo", "pipefail", shQuote(script)), stdout = TRUE, stderr = TRUE,
                   env = c(paste0("PATH=", shQuote(paste(path, Sys.getenv("PATH"), sep = ":"))),
                           paste0("FIXTURE=", shQuote(fixture)), paste0("WORKFLOW=", workflow),
                           "GITHUB_REF_NAME=main", "GITHUB_SHA=abc", paste0("GITHUB_EVENT_NAME=", trigger),
                           "GH_REPO=test/test", "RUN_ID=42", "ATTEMPT=1", "GH_TOKEN="))
    stopifnot(is.null(attr(out, "status")), sum(out == "retried") == as.integer(expected))
  }
  replay(mac_job(1), mac_job(2, result = "failure"), mac_job(3, 9, "success"), expected = TRUE)
  replay(mac_job(1), mac_job(2, os = "windows-latest"))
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
  replay(mac_job(5, lost, "cancelled"))
  replay(mac_job(5, c(lost, '{"conclusion":"failure"}'), "failure"))
  replay(mac_job(5, 3, "failure"))
  replay(mac_job(1), scheduled = 5, expected = TRUE)
  replay(mac_job(1), scheduled = 9, expected = TRUE)
  replay(mac_job(1), scheduled = 10)
  replay(mac_job(1), scheduled = 4)
  replay(mac_job(1), scheduled = 5, event = "pull_request")
  replay(mac_job(1), scheduled = 5, conclusion = "cancelled")
  replay(mac_job(5, lost, "failure"), scheduled = 5)
})
cat("Monday CRAN checks and Mac retry decisions verified.\n")
